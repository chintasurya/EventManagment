# Demo videos

Playwright scripts that record the two walkthrough videos against the dev org (alias `eventorg`).
Captions, a visible cursor and email previews are drawn into the page; nothing is edited by hand.

| Script | Records |
|---|---|
| `staffA.js` | Salesforce > App Launcher > Assemvo > Event 360: dashboard, new event, tickets, publish, website, email invitation |
| `patient.js` | Public site: search, event page, register, test payment, thank-you page, confirmation email |
| `staffB.js` | Event day: QR scan check-in, code check-in, one-click check-in; after the end: no-show, mark completed, no-show follow-ups, dashboard |

Run them in that order from this folder (`node staffA.js`, then `node patient.js`, then `node staffB.js`).
`staffA.js` writes `event.json` (the new event's Id), which the other two read. Between the patient and
staff B takes, register a few more people for the event so the attendee list is realistic.
`staffB.js` moves the event's start and end to "now" to show event day, then to the past to show the end;
the title card says so. `resetB.js` clears check-ins and no-show flags for a re-take.

Join and encode (each script writes `trim-*.txt`, the seconds of page loading to cut):

```bash
ffmpeg -ss $(cat trim-patient.txt) -i rec-patient/*.webm -c:v libx264 -crf 22 -pix_fmt yuv420p -movflags +faststart patient.mp4
ffmpeg -ss $(cat trim-staffA.txt) -i rec-staffA/*.webm -ss $(cat trim-staffB.txt) -i rec-staffB/*.webm \
  -filter_complex "[0:v]fps=30,setpts=PTS-STARTPTS[a];[1:v]fps=30,setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1[v]" \
  -map "[v]" -c:v libx264 -crf 22 -pix_fmt yuv420p -movflags +faststart staff.mp4
```

The scripts send real emails from the org to `@example.com` addresses only.
