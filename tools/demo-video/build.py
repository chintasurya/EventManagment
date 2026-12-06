"""
Builds one narrated video from the three takes (staff setup, patient, event day):
  1. Voiceover: every caption and title card is spoken by a natural female voice (Kokoro, af_heart, local).
  2. Timing: each scene is sped up (or held) so it lasts as long as its line, so voice and picture stay in sync.
     Zoom-ins play at close to normal speed so they stay smooth.
  3. Music: a soft original track (composed here as MIDI, rendered with FluidSynth), ducked under the voice.
Run with the TTS venv: ../tts/venv/bin/python build.py
"""
import glob, json, math, os, random, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

import mido
import numpy as np
import soundfile as sf

HERE = os.path.dirname(os.path.abspath(__file__))
TTS = os.path.join(HERE, '..', 'tts')
WORK = os.path.join(HERE, 'build')
EDIT = os.environ.get('EDIT', 'short')  # 'short' = the 2-minute cut below, 'full' = every scene
OUT = os.path.join(HERE, 'out', 'Assemvo-AI-event-management-2min-4K.mp4' if EDIT == 'short' else 'Assemvo-end-to-end-narrated-4K.mp4')
TAKES = ['staffA', 'patient', 'staffB']
FPS = 30
SR = 24000
VOICE, VOICE_SPEED = 'af_heart', 1.06
MAX_SPEED, MIN_SPEED, TR_SPEED = (7.0 if EDIT == 'short' else 4.5), 1.0, 2.5  # zoom transitions are recorded at 2.5 s and play in 1 s
VW, VH = 3840, 2160
STATIC_GAP, STATIC_OUT = 3.0, 0.6
# Zooms to drop from the cut: (take, approximate start second). The theme zoom hid the Lightning dialog.
CUT_ZOOMS = []  # an unchanged screen for over 3 s plays in 0.6 s

# The 2-minute cut. Each recorded line (matched by how it starts) is kept with a shorter spoken line,
# merged (its picture plays fast, no voice) or dropped. Lines not listed are dropped.
K, M = 'keep', 'merge'
SHORT = [
    ('Meet Assemvo', K, 'Meet Assemvo, the AI-powered event management app, built on Salesforce.'),
    ('Event 360 opens on a live dashboard', K, 'Event 360 shows every event, with attendance, no-shows and revenue at a glance.'),
    ('Assemvo is AI-powered', K, "AI Studio writes a daily briefing with Salesforce Prompt Builder,"),
    ('The demand radar flags', K, 'flags sold-out events and expected no-shows,'),
    ('The health awareness calendar', K, 'suggests new events for upcoming awareness days,'),
    ('Write copy asks the AI copywriter', K, 'and writes the event page, email and social post in seconds.'),
    ("Let's create a new event", K, 'Setting up a class takes a minute: date, venue and seats.'),
    ('We save it as a draft', M, None),
    ('First, a free community ticket', K, 'Add a free ticket and a paid one,'),
    ('Then a $35 ticket', M, None),
    ('Now add the instructor', K, 'then pick the instructor from an existing speaker profile.'),
    ("She's the instructor for the whole class", M, None),
    ('Her credentials and qualifications', K, 'Her credentials show on the website and in emails.'),
    ('One click on Publish', K, "Publish, and it's live on the website."),
    ('Open on website takes us', M, None),
    ('Here it is, with the CPR artwork', M, None),
    ('This is what people receive', K, 'Email invitations go out straight from Salesforce.'),
    ('Patients can search, filter', K, 'Patients find the class on the website,'),
    ('Searching for CPR shows', M, None),
    ('Ana opens the new CPR class', M, None),
    ('Ana picks the $35 ticket', K, 'pick a ticket and enter their details. No account needed.'),
    ('She enters her details', M, None),
    ('Her seat is held', M, None),
    ('This secure payment page', K, 'They pay on a secure payment page,'),
    ("She's booked!", M, None),
    ('It shows how to get there, and the check-in QR', K, 'and get a check-in QR code right away, on screen and by email.'),
    ('Ana arrives and shows the QR code', K, 'On event day, staff scan the QR code with any phone camera,'),
    ('Staff scan it with any phone camera', M, None),
    ('The link opens Event 360 and checks Ana in', K, 'and Ana is checked in. No app to install.'),
    ('Or check people in from the attendee list', K, 'Staff can also check people in with one click,'),
    ('Attendance updates live', K, 'and attendance updates live.'),
    ('Once the end time passes', K, "After the class, anyone who didn't come is marked a no-show,"),
    ('Send a friendly follow-up', K, 'and gets a friendly follow-up to book another date.'),
    ('The follow-up is recorded', M, None),
    ('The dashboard picks it all up', K, 'The dashboard tracks attendance across every event.'),
    ('Assemvo, the AI-powered', K, 'Assemvo. AI-powered event management, from planning to follow-up, right inside Salesforce.'),
]


def apply_edit(scenes):
    if EDIT != 'short':
        return scenes
    out, used = [], set()
    for sc in scenes:
        hit = next((r for r in SHORT if sc['text'].startswith(r[0])), None)
        if not hit:
            continue
        used.add(hit[0])
        sc['text'] = hit[2] if hit[1] == K else None
        out.append(sc)
    missing = [r[0] for r in SHORT if r[0] not in used]
    if missing:
        print('WARNING: lines not found in the recording:', missing)
    return out


SAY = [  # spoken forms
    (r'Event 360', 'Event three-sixty'),
    (r'\$35 ticket', 'thirty-five dollar ticket'),
    (r'Priya', 'Preeya'),
    (r'\b20 seats', 'twenty seats'),
    (r'\b10 minutes', 'ten minutes'),
]


def sh(cmd):
    r = subprocess.run(cmd, shell=True, capture_output=True, text=True)
    if r.returncode:
        sys.exit(f'FAILED: {cmd}\n{r.stderr[-3000:]}')
    return r.stdout


def spoken(t):
    for a, b in SAY:
        t = re.sub(a, b, t)
    return t


# ---------- 1. timeline and scenes ----------
def scenes_for(take):
    tl = json.load(open(os.path.join(HERE, f'timeline-{take}.json')))
    end = next(e['t'] for e in tl if e['type'] == 'end')
    lines = [e for e in tl if e['type'] in ('cap', 'title')]
    zooms, st, full, zs = [], None, [], None  # zoom transitions (in and out), and whole zooms
    cut, skipping = [], False
    for e in tl:
        if e['type'] == 'zin':
            skipping = any(t == take and abs(e['t'] - z) < 1.0 for t, z in CUT_ZOOMS)
        if skipping:
            if e['type'] == 'zin':
                zs = e['t']
            elif e['type'] == 'zout':
                cut.append((zs, e['t'])); zs = None; skipping = False
            continue
        if e['type'] == 'zin':
            zs = e['t']
        if e['type'] == 'zout' and zs is not None:
            full.append((zs, e['t'])); zs = None
        if e['type'] in ('zin', 'zouts'):
            st = e['t']
        elif e['type'] in ('zind', 'zout') and st is not None:
            zooms.append((st, e['t'])); st = None
    out = []
    for i, e in enumerate(lines):
        s = e['t'] + 0.04
        en = lines[i + 1]['t'] + 0.04 if i + 1 < len(lines) else end
        out.append({'take': take, 'start': s, 'end': en, 'kind': e['type'],
                    'text': e.get('say') or e.get('text'),
                    'zooms': [(max(a, s), min(b, en)) for a, b in zooms if b > s and a < en],
                    'zfull': [(a, b) for a, b in full if b > s and a < en],
                    'cut': [(max(a, s), min(b, en)) for a, b in cut if b > s and a < en]})
    return out


# ---------- 2. voice ----------
def trim_silence(a, thr=0.008):
    idx = np.where(np.abs(a) > thr)[0]
    if not len(idx):
        return a
    a = a[max(0, idx[0] - int(0.03 * SR)): idx[-1] + int(0.08 * SR)]
    f = int(0.015 * SR)
    a[:f] *= np.linspace(0, 1, f); a[-f:] *= np.linspace(1, 0, f)
    return a


def synth(scenes):
    from kokoro_onnx import Kokoro
    k = Kokoro(os.path.join(TTS, 'model.onnx'), os.path.join(TTS, 'voices.npz'))
    for i, sc in enumerate(scenes):
        if not sc['text']:
            sc['audio'], sc['dur'] = np.zeros(0, dtype=np.float32), 0.0
            continue
        a, sr = k.create(spoken(sc['text']), voice=VOICE, speed=VOICE_SPEED, lang='en-us')
        assert sr == SR
        sc['audio'] = trim_silence(np.asarray(a, dtype=np.float32))
        sc['dur'] = len(sc['audio']) / SR
        print(f'  voice {i + 1}/{len(scenes)} {sc["dur"]:.1f}s  {sc["text"][:70]}', flush=True)


# ---------- 3. retiming ----------
def plan(sc, last):
    lead = 0.45 if sc['kind'] == 'title' else 0.22
    tail = 0.9 if sc['kind'] == 'title' else 0.45
    if last:
        tail = 3.2
    if not sc['text']:
        lead = tail = 0.0
    T = lead + sc['dur'] + tail
    s, e = sc['start'], sc['end']
    cuts = [(a, b, 'tr') for a, b in sc['zooms']] + [(a, b, 'cut') for a, b in sc['cut']]
    if sc['kind'] != 'title':
        # long waits on an unchanged screen (outside zooms) shrink to STATIC_OUT seconds
        ts = [t for t, _ in frames(sc['take']) if s <= t < e] + [e]
        prev = s
        for t in ts:
            a, b = prev + 0.3, t - 0.3
            if t - prev > STATIC_GAP and not any(za < b and zb > a for za, zb in sc['zfull'] + sc['cut']):
                cuts.append((a, b, 'static'))
            prev = t
    cuts.sort()
    pieces, t = [], s
    for a, b, k in cuts:
        if a > t:
            pieces.append([t, a, 'free'])
        pieces.append([a, b, k]); t = b
    if e > t:
        pieces.append([t, e, 'free'])
    pieces = [p for p in pieces if p[1] - p[0] > 0.02]
    F = sum(b - a for a, b, k in pieces if k == 'free')
    P = sum(b - a for a, b, k in pieces if k == 'tr')
    S = sum(b - a for a, b, k in pieces if k == 'static')
    n_static = sum(1 for a, b, k in pieces if k == 'static')
    room = T - P / TR_SPEED
    need = (F + S) / room if room > 0.3 else 99
    if need <= MAX_SPEED or not n_static:
        # normal case: one speed for everything except zoom transitions, so the picture follows the voice
        fs = ss = min(MAX_SPEED, max(MIN_SPEED, need))
    else:
        # the scene is long even at top speed (a slow load or wait): squeeze the unchanged-screen stretches
        fs = MAX_SPEED
        ss = max(MAX_SPEED, S / max(n_static * STATIC_OUT, room - F / MAX_SPEED))
    speed = lambda a, b, k: TR_SPEED if k == 'tr' else ss if k == 'static' else fs
    out = [(a - s, b - s, speed(a, b, k)) for a, b, k in pieces if k != 'cut']
    length = sum((b - a) / sp for a, b, sp in out)
    sc['pieces'], sc['pad'], sc['lead'] = out, max(0.0, T - length), lead


FRAMES = {}


def frames(take):
    if take not in FRAMES:
        d = json.load(open(os.path.join(HERE, f'rec-{take}', 'frames.json')))
        FRAMES[take] = [(ts - d['t0'], os.path.join(HERE, f'rec-{take}', name)) for ts, name in d['frames']]
    return FRAMES[take]


def frame_list(sc, path):
    """ffconcat of the captured frames covering the scene, each shown until the next one arrived."""
    fr, s, e = frames(sc['take']), sc['start'], sc['end']
    first = max([k for k, (t, _) in enumerate(fr) if t <= s] or [0])
    sel = [(max(t, s), f) for t, f in fr[first:] if t < e]
    sel[0] = (s, sel[0][1])
    with open(path, 'w') as out:
        out.write('ffconcat version 1.0\n')
        for k, (t, f) in enumerate(sel):
            nxt = sel[k + 1][0] if k + 1 < len(sel) else e
            out.write(f"file '{f}'\nduration {max(0.001, nxt - t):.4f}\n")
        out.write(f"file '{sel[-1][1]}'\nduration 0.001\n")


def render(i, sc, total):
    src = os.path.join(WORK, f'seg-{i:03d}.txt')
    frame_list(sc, src)
    dst = os.path.join(WORK, f'seg-{i:03d}.mp4')
    chains, labels = [], []
    n = len(sc['pieces'])
    base = f'[0:v]fps={FPS},scale={VW}:{VH}:flags=lanczos,setsar=1'
    chains.append(base + (f',split={n}' + ''.join(f'[s{j}]' for j in range(n)) if n > 1 else '[s0]'))
    for j, (a, b, sp) in enumerate(sc['pieces']):
        chains.append(f'[s{j}]trim=start={a:.3f}:end={b:.3f},setpts=(PTS-STARTPTS)/{sp:.4f}[p{j}]')
        labels.append(f'[p{j}]')
    post = f'concat=n={n}:v=1:a=0' if n > 1 else 'null'
    post += f',tpad=stop_mode=clone:stop_duration={sc["pad"]:.3f},fps={FPS}'
    if i == 0:
        post += ',fade=t=in:st=0:d=0.6'
    if i == total - 1:
        d = sum((b - a) / sp for a, b, sp in sc['pieces']) + sc['pad']
        post += f',fade=t=out:st={max(0, d - 1.4):.3f}:d=1.4'
    cap = sc.get('cap')
    chains.append(''.join(labels) + post + (',format=yuv420p[b];[b][1:v]overlay=0:0,format=yuv420p[v]' if cap else ',format=yuv420p[v]'))
    capin = f' -i "{cap}"' if cap else ''
    sh(f'ffmpeg -loglevel error -y -f concat -safe 0 -i "{src}"{capin} -filter_complex "{";".join(chains)}" '
       f'-map "[v]" -c:v libx264 -preset fast -crf 19 -r {FPS} -threads 2 "{dst}"')
    frames = int(sh(f'ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 "{dst}"').strip())
    sc['file'], sc['out_dur'] = dst, frames / FPS


# ---------- 4. music ----------
def compose(seconds, path):
    """An original, gentle, upbeat background track: pads, electric piano arpeggios, bass, light drums, bells."""
    random.seed(7)
    bpm, tpb = 100, 480
    bar_s = 4 * 60 / bpm
    bars = math.ceil((seconds + 2) / bar_s) + 1
    mid = mido.MidiFile(ticks_per_beat=tpb)
    prog = [(60, 'maj'), (67, 'maj'), (69, 'min'), (65, 'maj'), (60, 'maj'), (67, 'maj'), (65, 'maj'), (67, 'sus')]

    def chord(root, q):
        return [root, root + (3 if q == 'min' else 5 if q == 'sus' else 4), root + 7]

    events = {c: [] for c in range(5)}  # channel -> (tick, msg)

    def note(ch, tick, n, dur, vel):
        vel = max(1, min(127, int(vel + random.uniform(-6, 6))))
        events[ch].append((int(tick), mido.Message('note_on', channel=ch, note=n, velocity=vel)))
        events[ch].append((int(tick + dur), mido.Message('note_off', channel=ch, note=n, velocity=0)))

    B = 4 * tpb
    for bar in range(bars):
        root, q = prog[bar % 8]
        c = chord(root, q)
        t0 = bar * B
        section = (bar // 8)
        drums = bar >= 4 and (bar % 32) not in (28, 29, 30, 31) and bar < bars - 2
        bells = section % 2 == 1 and bar < bars - 2
        fin = bar >= bars - 2
        # pad (warm pad + strings feel)
        for n in c:
            note(0, t0, n - 12, B - 10, 42 if not fin else 36)
        # electric piano arpeggio
        if not fin:
            arp = [c[0], c[2], c[0] + 12, c[1] + 12, c[2] + 12, c[1] + 12, c[0] + 12, c[2]]
            for k, n in enumerate(arp):
                note(1, t0 + k * tpb // 2, n, tpb // 2 - 20, 58 if k % 2 == 0 else 48)
        else:
            for n in [c[0], c[1] + 12, c[2] + 12]:
                note(1, t0, n, B * 2 if bar == bars - 2 else B, 50)
        # bass
        if bar >= 2 and not fin:
            r = root - 24
            for off, ln, n in [(0, 1.4, r), (1.5, 0.45, r), (2, 1.4, r), (3.5, 0.45, r + 7)]:
                note(2, t0 + off * tpb, n, ln * tpb, 70)
        elif bar == bars - 2:
            note(2, t0, root - 24, B * 2, 60)
        # bells melody on alternate sections
        if bells:
            tones = [c[1] + 12, c[2] + 12, c[0] + 24, c[2] + 12] if bar % 2 == 0 else [c[2] + 12, c[1] + 12, c[0] + 12, c[1] + 12]
            for off, ln, n in zip([0, 1, 1.5, 3], [0.9, 0.45, 1.4, 0.9], tones):
                note(3, t0 + off * tpb, n, ln * tpb, 46)
        # drums (GM channel 10 = index 9 -> stored under key 4)
        if drums:
            for beat in range(4):
                if beat in (0, 2):
                    events[4].append((t0 + beat * tpb, mido.Message('note_on', channel=9, note=36, velocity=random.randint(62, 72))))
                if beat in (1, 3):
                    events[4].append((t0 + beat * tpb, mido.Message('note_on', channel=9, note=37, velocity=random.randint(38, 48))))
                for h in range(2):
                    events[4].append((t0 + beat * tpb + h * tpb // 2, mido.Message('note_on', channel=9, note=42 if h == 0 else 44, velocity=random.randint(24, 36))))
                events[4].append((t0 + beat * tpb + 3 * tpb // 4, mido.Message('note_on', channel=9, note=82, velocity=random.randint(18, 28))))
    programs = {0: 89, 1: 4, 2: 33, 3: 11}
    meta = mido.MidiTrack()
    meta.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(bpm), time=0))
    mid.tracks.append(meta)
    for ch, evs in events.items():
        tr = mido.MidiTrack()
        if ch in programs:
            tr.append(mido.Message('program_change', channel=ch, program=programs[ch], time=0))
            tr.append(mido.Message('control_change', channel=ch, control=91, value=70, time=0))  # reverb
        evs.sort(key=lambda x: (x[0], x[1].type == 'note_on'))
        last = 0
        for tick, msg in evs:
            tr.append(msg.copy(time=tick - last)); last = tick
        mid.tracks.append(tr)
    mid.save(path)


def loudness(path):
    out = subprocess.run(f'ffmpeg -hide_banner -i "{path}" -af loudnorm=print_format=json -f null -', shell=True, capture_output=True, text=True).stderr
    return float(json.loads(out[out.rindex('{'):])['input_i'])


def main():
    os.makedirs(WORK, exist_ok=True)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    scenes = apply_edit([s for t in TAKES for s in scenes_for(t)])
    print(f'{len(scenes)} scenes ({EDIT})')
    caps = []
    for i, sc in enumerate(scenes):
        if sc['text'] and sc['kind'] != 'title':
            sc['cap'] = os.path.join(WORK, f'cap-{i:03d}.png')
            caps.append({'file': sc['cap'], 'text': sc['text']})
    json.dump(caps, open(os.path.join(WORK, 'caps.json'), 'w'))
    sh(f'cd "{HERE}" && node caps.js "{os.path.join(WORK, "caps.json")}"')
    print('Voice...')
    synth(scenes)
    for i, sc in enumerate(scenes):
        plan(sc, i == len(scenes) - 1)

    print('Scenes...')
    with ThreadPoolExecutor(3) as ex:
        list(ex.map(lambda a: render(a[0], a[1], len(scenes)), enumerate(scenes)))
    with open(os.path.join(WORK, 'list.txt'), 'w') as f:
        for sc in scenes:
            f.write(f"file '{sc['file']}'\n")
    video = os.path.join(WORK, 'video.mp4')
    sh(f'ffmpeg -loglevel error -y -f concat -safe 0 -i "{os.path.join(WORK, "list.txt")}" -c copy "{video}"')
    total = sum(sc['out_dur'] for sc in scenes)

    print('Voice track...')
    voice = np.zeros(int((total + 1) * SR), dtype=np.float32)
    t = 0.0
    for sc in scenes:
        at = int((t + sc['lead']) * SR)
        voice[at: at + len(sc['audio'])] += sc['audio'][: len(voice) - at]
        sc['at'] = t
        t += sc['out_dur']
    vpath = os.path.join(WORK, 'voice.wav')
    sf.write(vpath, voice[: int(total * SR)], SR)

    print('Music...')
    midp, mpath = os.path.join(WORK, 'music.mid'), os.path.join(WORK, 'music.wav')
    compose(total, midp)
    sh(f'fluidsynth -ni -q -g 0.7 -r 48000 -F "{mpath}" /usr/share/sounds/sf2/FluidR3_GM.sf2 "{midp}"')

    print('Mix...')
    vg = -17.0 - loudness(vpath)
    mg = -27.0 - loudness(mpath)
    mix = os.path.join(WORK, 'mix.wav')
    sh(f'ffmpeg -loglevel error -y -i "{vpath}" -i "{mpath}" -filter_complex '
       f'"[0:a]aresample=48000,volume={vg:.2f}dB,asplit=2[v1][v2];'
       f'[1:a]atrim=0:{total:.3f},volume={mg:.2f}dB,afade=t=in:d=2,afade=t=out:st={total - 3.5:.3f}:d=3.5[m];'
       f'[m][v1]sidechaincompress=threshold=0.015:ratio=6:attack=25:release=450[md];'
       f'[md][v2]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.8:level=0[a]" -map "[a]" -ar 48000 "{mix}"')

    sh(f'ffmpeg -loglevel error -y -i "{video}" -i "{mix}" -map 0:v -map 1:a -c:v copy -c:a aac -b:a 192k -shortest -movflags +faststart "{OUT}"')
    json.dump([{k: v for k, v in sc.items() if k not in ('audio',)} for sc in scenes], open(os.path.join(WORK, 'scenes.json'), 'w'), indent=1, default=float)
    print(f'DONE {OUT} {total:.1f}s')


if __name__ == '__main__':
    main()
