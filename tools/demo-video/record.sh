#!/bin/bash
# Records the three takes (staff setup, patient, event day) with timelines for the narrated cut.
set -e
export CAPTIONS=${CAPTIONS:-0}
cd "$(dirname "$0")"
node cleanup.js
rm -rf rec-staffA rec-patient rec-staffB event.json patient.json x-err.png timeline-*.json
node staffA.js
node patient.js
node register3.js
node staffB.js
echo RECORDED
