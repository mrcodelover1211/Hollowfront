#!/usr/bin/env bash
# Convert raw audio to game-ready AAC .m4a (ffmpeg cannot mux AAC into CAF; AVAudioFile reads .m4a fine) with loudness normalisation.
# Usage: tools/convert_audio.sh <input-dir> <output-dir>
#   - 3D sources (gunshots, footsteps, doors) → mono  <name>.m4a
#   - ambience/music in a folder named "ambience" → stereo <name>.m4a
set -euo pipefail
in="${1:?input dir}"; out="${2:?output dir}"
mkdir -p "$out"
find "$in" -type f \( -iname '*.wav' -o -iname '*.flac' -o -iname '*.ogg' -o -iname '*.mp3' \) -print0 |
while IFS= read -r -d '' f; do
  name="$(basename "${f%.*}" | tr ' A-Z' '_a-z')"
  ch=1; [[ "$f" == *ambience* ]] && ch=2
  ffmpeg -nostdin -loglevel error -y -i "$f" \
    -af "silenceremove=start_periods=1:start_threshold=-60dB,loudnorm=I=-16:TP=-1.5:LRA=11" \
    -ac "$ch" -ar 44100 -c:a aac -b:a 128k -f ipod "$out/$name.m4a"
  echo "ok $out/$name.m4a"
done
