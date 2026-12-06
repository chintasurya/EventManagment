#!/bin/bash
set -e
cd "$(dirname "$0")"
node cleanup.js
rm -rf rec-staffA rec-patient rec-staffB event.json patient.json x-err.png
node staffA.js
node patient.js
node register3.js
node staffB.js
mkdir -p out
P=$(ls rec-patient/*.webm); A=$(ls rec-staffA/*.webm); B=$(ls rec-staffB/*.webm)
ffmpeg -loglevel error -y -ss $(cat trim-patient.txt) -i "$P" -vf "setpts=PTS/2,fps=30" -c:v libx264 -preset medium -crf 22 -pix_fmt yuv420p -movflags +faststart out/Assemvo-1-patient-registration-2x.mp4
ffmpeg -loglevel error -y -ss $(cat trim-staffA.txt) -i "$A" -ss $(cat trim-staffB.txt) -i "$B" \
  -filter_complex "[0:v]setpts=PTS-STARTPTS[a];[1:v]setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1,setpts=PTS/2,fps=30[v]" \
  -map "[v]" -c:v libx264 -preset medium -crf 22 -pix_fmt yuv420p -movflags +faststart out/Assemvo-2-staff-event-lifecycle-2x.mp4
for f in out/*-2x.mp4; do echo "$f $(ffprobe -v error -show_entries format=duration -of csv=p=0 $f)s $(du -h $f | cut -f1)"; done
