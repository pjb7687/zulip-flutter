#!/bin/sh
# Puts the sounds make_sounds.py wrote in the current folder (zulip-<name>.wav)
# into the app: Android's res/raw as Ogg Vorbis, the Windows runner's resources
# (Linux installs the same files) and assets/sounds (macOS).  Run from the
# folder holding them; names go from zulip-soft_bell.wav to zulip_soft_bell.
set -eu
repo=$(cd "$(dirname "$0")/../.." && pwd)
for wav in zulip-*.wav; do
  name=zulip_${wav#zulip-}; name=${name%.wav}
  ffmpeg -loglevel error -y -i "$wav" -c:a libvorbis -q:a 5 "$repo/android/app/src/main/res/raw/$name.ogg"
  cp "$wav" "$repo/windows/runner/resources/$name.wav"
  cp "$wav" "$repo/assets/sounds/$name.wav"
done
