# Demo video

A narrated 4K walkthrough recorded against the dev org (alias `eventorg`): "Assemvo, the AI-powered event
management app". AI Studio (Prompt Builder briefing, demand radar, awareness calendar, AI copywriter),
staff set up a class in Salesforce, a patient registers on the website, staff check people in with QR
codes, track attendance and follow up with no-shows. A natural female voice reads every caption, soft background music plays
under it, and key features are zoomed in.

```bash
./record.sh                       # about 15 minutes: records the three takes (4K frames + timelines)
python build.py                   # about 6 minutes: the 2-minute cut (EDIT=full python build.py for every scene)
```

| Script | Records |
|---|---|
| `staffA.js` | Salesforce > App Launcher > Assemvo > Event 360: dashboard, new event, tickets, instructor, publish, website, email invitation |
| `patient.js` | Public site: search, event page, instructor profile, register, test payment, thank-you page, confirmation email |
| `staffB.js` | Event day: QR, code and one-click check-in; after the end: no-shows, mark completed, follow-ups, dashboard |

`record.sh` first runs `cleanup.js` (deletes the previous demo event), and `register3.js` adds three
registrations between the patient and event-day takes. `staffB.js` moves the class time to "now" and then
to the past to show event day and the end; its title card says so. Scripts send real emails only to
`@example.com` addresses.

How it works:
- **Capture** (`lib.js`): Chrome renders at 2.4x (`--force-device-scale-factor`), so screencast frames are
  3840x2160 with sharp text. Frames land in `rec-<take>/` with timestamps; captions, title cards and
  zooms are logged to `timeline-<take>.json`. Takes are recorded without the caption bar (`CAPTIONS=0`);
  `caps.js` renders 4K subtitles that match the spoken lines of the edit.
- **Zoom** (`L.zoom`): scales the page (or the open dialog or email panel) around the element, holds,
  and zooms back out. Captions and the cursor stay outside the zoom.
- **Build** (`build.py`): each caption is one scene. `SHORT` lists the 2-minute cut: each line is kept with a
  shorter spoken line, fast-forwarded without voice, or dropped. The voice is Kokoro (`af_heart`), run locally.
  Each scene is sped up (up to 7x in the short cut, 4.5x in the full one) or held so it lasts as long as its line; zoom transitions always
  play in 1 second, and long waits on an unchanged screen are squeezed. The music is composed in the
  script (MIDI, rendered with FluidSynth and the GM soundfont), ducked under the voice.

Setup for `build.py`: `apt-get install fluidsynth fluid-soundfont-gm`, a Python venv with
`kokoro-onnx soundfile numpy mido`, and the Kokoro ONNX model and `af_heart` voice from Hugging Face
(`onnx-community/Kokoro-82M-v1.0-ONNX`) in `../tts/` (see `TTS` in `build.py`).
