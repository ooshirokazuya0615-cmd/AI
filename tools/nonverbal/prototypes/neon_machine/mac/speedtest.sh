#!/usr/bin/env bash
# Speed test of the finished film (4:58, 7,152 frames) on an Apple-silicon Mac: 1080p, 16 samples, on the GPU (Metal).
# First one Blender renders frames 1-60, then two Blenders render 61-90 and 91-120 side by side; each gives an
# estimate for the whole film. Frames go to ~/nv-speedtest (delete it afterwards).
#   bash mac/speedtest.sh
# Needs uv (https://docs.astral.sh/uv/): it fetches Python 3.11 and Blender as a module (bpy 4.5.14).
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
W=${NV_TEST_DIR:-$HOME/nv-speedtest}
mkdir -p "$W"
command -v uv > /dev/null || { echo "uv is missing: curl -LsSf https://astral.sh/uv/install.sh | sh"; exit 1; }
[ -x "$W/venv/bin/python" ] || uv venv -q -p 3.11 "$W/venv"
uv pip install -q -p "$W/venv/bin/python" bpy==4.5.14 numpy==1.26.4 pillow
PY=$W/venv/bin/python
export NV_FONT_DIR="$HERE/fonts" SONGS_MODULE=songs7
caffeinate -i -w $$ &                     # no sleep while it runs

render() {                                # frames A-B into $W/<name>
  rm -rf "$W/$2" && mkdir -p "$W/$2"
  "$PY" -u "$HERE/film8.py" -- --res 1920x1080 --samples 16 --fps 24 --gpu --out "$W/$2/f_" --frames "$1" \
    > "$W/$2.log" 2>&1
}

echo "one Blender, frames 1-60 ..."
date +%s > "$W/t_single"
render 1-60 single
grep -m1 -E "rendering on|no GPU" "$W/single.log" || true

echo "two Blenders side by side, frames 61-90 and 91-120 ..."
date +%s > "$W/t_pair"
render 61-90 pair_a &
render 91-120 pair_b &
wait

"$PY" - "$W" <<'EOF'
import os, sys, glob
w = sys.argv[1]
def frames(*dirs):
    return sorted(os.stat(p).st_mtime for d in dirs for p in glob.glob(os.path.join(w, d, '*.png')))
def report(name, start_file, *dirs):
    t0 = float(open(os.path.join(w, start_file)).read())
    m = frames(*dirs)
    if len(m) < 2:
        print(name, ': not enough frames, see the logs in', w); return
    build = m[0] - t0                      # building the scene, then the first frame
    per = (m[-1] - m[0]) / (len(m) - 1)    # seconds per frame once it runs
    print(f"{name}: {len(m)} frames, scene build + first frame {build/60:.1f} min, "
          f"{per:.2f} s per frame -> whole film (7,152 frames) about {(build + per * 7152) / 3600:.1f} h")
report('one Blender ', 't_single', 'single')
report('two Blenders', 't_pair', 'pair_a', 'pair_b')
EOF
