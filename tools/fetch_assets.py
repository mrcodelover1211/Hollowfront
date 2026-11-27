#!/usr/bin/env python3
"""Download CC0 assets for HOLLOW FRONT into raw_assets/ and copy game-ready 1K textures into the app.

Usage: python3 tools/fetch_assets.py [--res 1k]
Sources: Poly Haven public API (api.polyhaven.com), all CC0. Every download is appended to
HollowFront.swiftpm/Sources/App/Resources/CREDITS.md.
"""
import argparse, json, os, shutil, sys, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "raw_assets")
RES = os.path.join(ROOT, "HollowFront.swiftpm", "Sources", "App", "Resources")
CREDITS = os.path.join(RES, "CREDITS.md")
UA = {"User-Agent": "hollowfront-asset-fetcher/0.1"}

# Milestone 1 starter set. Extend per milestone.
TEXTURES = ["concrete_floor_02", "rusty_metal_02", "brown_mud_leaves_01", "red_brick_03"]
MAPS = {"Diffuse": "diff", "nor_gl": "nor_gl", "Rough": "rough"}

def get_json(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return json.load(r)

def download(url, dest):
    if os.path.exists(dest):
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r, open(dest + ".part", "wb") as f:
        shutil.copyfileobj(r, f)
    os.replace(dest + ".part", dest)

def credit(asset_id, kind):
    line = f"| {asset_id} | {kind} | Poly Haven | https://polyhaven.com/a/{asset_id} | CC0 1.0 |\n"
    existing = open(CREDITS).read() if os.path.exists(CREDITS) else ""
    if line not in existing:
        with open(CREDITS, "a") as f:
            if not existing:
                f.write("# Credits\n\n| Asset | Type | Author/Source | URL | Licence |\n|---|---|---|---|---|\n")
            f.write(line)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--res", default="1k")
    args = ap.parse_args()
    for tid in TEXTURES:
        files = get_json(f"https://api.polyhaven.com/files/{tid}")
        for key, suffix in MAPS.items():
            try:
                url = files[key][args.res]["jpg"]["url"]
            except KeyError:
                print(f"  skip {tid} {key}: not available"); continue
            raw = os.path.join(RAW, "textures", tid, os.path.basename(url))
            download(url, raw)
            # Game name: <short>_<map>_<res>.jpg, e.g. concrete_floor_diff_1k.jpg
            short = tid.rsplit("_", 1)[0] if tid[-1].isdigit() else tid
            out = os.path.join(RES, "Textures", f"{short}_{suffix}_{args.res}.jpg")
            os.makedirs(os.path.dirname(out), exist_ok=True)
            shutil.copyfile(raw, out)
            print("  ok", out)
        credit(tid, "PBR texture")
    return 0

if __name__ == "__main__":
    sys.exit(main())
