# Toolchain setup (Linux, re-runnable)

The iOS app cannot be built on Linux. Linux is used to build and `swift test` the pure-Swift
`HollowCore` target and to run the asset pipeline.

## Network
The cloud environment `hollowfront` allows `download.swift.org`, `swift.org`, `api.polyhaven.com`,
`dl.polyhaven.org` and `download.blender.org`. Package registries (pip, npm, apt) are open by default.

## 1. Swift 6.x via swiftly
```bash
curl -fsSL -O https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz
tar zxf swiftly-$(uname -m).tar.gz && ./swiftly init --quiet-shell-followup --assume-yes
. ~/.local/share/swiftly/env.sh
apt-get -y install libcurl4-openssl-dev libxml2-dev libz3-dev
swift --version           # tested: Swift 6.4.3
cd HollowFront.swiftpm && swift test
```

## 2. Blender (headless, LTS)
```bash
mkdir -p /opt/blender && cd /opt/blender
V=$(curl -fsSL https://download.blender.org/release/Blender4.2/ | grep -o 'blender-4\.2\.[0-9]*-linux-x64\.tar\.xz' | sort -V | tail -1)
curl -fsSL -O https://download.blender.org/release/Blender4.2/$V && tar xf $V
ln -sf /opt/blender/${V%.tar.xz}/blender /usr/local/bin/blender
apt-get -y install libxi6 libxxf86vm1 libxfixes3 libxrender1 libgl1 libxkbcommon0 libsm6 xvfb
blender -b --python tools/convert_models.py -- in.glb HollowFront.swiftpm/Sources/App/Resources/Models/props/crate.usdz --tris 3000
# If it complains about a display: xvfb-run -a blender -b --python ...
```

## 3. Python + ffmpeg
```bash
pip install polydown pillow numpy     # polydown is optional; fetch_assets.py uses the API directly
apt-get -y install ffmpeg
python3 tools/fetch_assets.py          # Poly Haven CC0 textures → Resources/Textures + CREDITS.md
tools/convert_audio.sh raw_assets/audio HollowFront.swiftpm/Sources/App/Resources/Audio
```
Audio is written as AAC `.m4a`, not `.caf`: ffmpeg cannot put AAC inside a CAF container.
AVAudioFile reads `.m4a` on iOS.

## 4. Optional
`npm i -g @gltf-transform/cli`, then `gltf-transform optimize in.glb out.glb --texture-size 1024`
to shrink meshes/textures before running them through Blender.

## Asset rules
CC0 or explicitly game-licensed only. Every asset goes in `Resources/CREDITS.md` and `Resources/Content/assets.json`.
Triangle budgets: FP weapon ≤15k, character ≤10k, large prop ≤3k, small prop ≤500, scene ≤~600k.

## 5. Content & variants
```bash
python3 tools/gen_content.py          # regenerate all JSON content (weapons, quests, maps, cutscenes…)
cd HollowFront.swiftpm && swift test  # ContentTests validate every cross-reference; RaidSessionTests run headless raids
python3 tools/make_single_target.py   # refresh HollowFrontSingle.swiftpm after code changes
```
