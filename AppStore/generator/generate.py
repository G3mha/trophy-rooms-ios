#!/usr/bin/env python3
"""App Store cards for Trophy Rooms in the "let the art do it" look.

Near-black ground, a display headline and one plain line, then the device.
The screenshots bring the color. Each card places the device at a different
angle, offset and scale so the set reads as a series rather than one template
repeated.
"""
import subprocess
from pathlib import Path

HERE = Path(__file__).parent
SHOTS = HERE.parent / "shots"
OUT = HERE / "out"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# The app's own cut of Archivo: width 125, weight 560, the web's instance.
ARCHIVO = HERE.parent.parent / "Trophy Rooms" / "ArchivoExpandedDisplay.ttf"


def device(shot, left, top, width, angle=0, dim=False):
    """A screenshot in a plain dark bezel with a hairline ring. dim=True pushes
    a second device back behind the main one."""
    ipad = shot.startswith("ipad-")
    border = round(width * (0.024 if ipad else 0.018))
    radius = round(width * (0.045 if ipad else 0.15))
    style = (f"left:{left}px; top:{top}px; width:{width}px; border-width:{border}px; "
             f"border-radius:{radius}px; transform:rotate({angle}deg);")
    if dim:
        style += " filter:brightness(.6); z-index:10;"
    return f'<div class="device" style="{style}"><img src="file://{SHOTS / shot}"></div>'


SHELL = """<!DOCTYPE html><html><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Hanken+Grotesk:wght@400&display=swap" rel="stylesheet">
<style>
@font-face {{ font-family:'Archivo Display'; src:url('file://{ARCHIVO}'); }}
* {{ margin:0; padding:0; box-sizing:border-box; }}
html, body {{ width:{W}px; height:{H}px; overflow:hidden; }}
body {{ position:relative; background:#0b0b0c; }}
.copy {{ position:absolute; z-index:30; }}
h1 {{ font-family:'Archivo Display',sans-serif; font-weight:normal; color:#edebe7;
  font-size:{HEAD}px; line-height:1.05; letter-spacing:-0.015em; text-wrap:balance; }}
p {{ font-family:'Hanken Grotesk',sans-serif; color:#a19f9a;
  font-size:{SUB}px; line-height:1.35; margin-top:{GAP}px; text-wrap:balance; }}
.device {{ position:absolute; z-index:20; overflow:hidden; border-style:solid;
  border-color:#1c1c1f; box-shadow:0 0 0 3px rgba(255,255,255,.14); }}
.device img {{ width:100%; display:block; }}
</style></head><body>
{BODY}
</body></html>"""


def build(name, w, h, copy_css, head, sub, devices, size=(112, 50)):
    body = (f'<div class="copy" style="{copy_css}"><h1>{head}</h1><p>{sub}</p></div>'
            + "".join(devices))
    html = SHELL.format(W=w, H=h, ARCHIVO=ARCHIVO, HEAD=size[0], SUB=size[1],
                        GAP=round(size[1] * 0.8), BODY=body)
    OUT.mkdir(exist_ok=True)
    hp = OUT / f"src-{name}.html"
    hp.write_text(html)
    out = OUT / f"{name}.png"
    subprocess.run([CHROME, "--headless", "--disable-gpu", "--force-device-scale-factor=1",
                    "--hide-scrollbars", f"--window-size={w},{h}", "--virtual-time-budget=9000",
                    f"--screenshot={out}", f"file://{hp}"], capture_output=True)
    print(f"  {out.name}")


# App Store Connect rejects anything that is not an exact listed size. The
# cards render at the native 6.9"/13" canvas, so the last step downsamples
# them to the 6.5"/12.9" slots the listing actually uses.
UPLOAD_SIZES = {(1320, 2868): (1284, 2778), (2064, 2752): (2048, 2732)}


def make_upload_set():
    dest = HERE / "upload"
    dest.mkdir(exist_ok=True)
    print("resizing for App Store Connect:")
    for src in sorted(OUT.glob("*.png")):
        w = int(subprocess.run(["sips", "-g", "pixelWidth", str(src)],
                               capture_output=True, text=True).stdout.split()[-1])
        h = int(subprocess.run(["sips", "-g", "pixelHeight", str(src)],
                               capture_output=True, text=True).stdout.split()[-1])
        target = UPLOAD_SIZES.get((w, h))
        if target is None:
            print(f"  !! {src.name}: unexpected {w}x{h}, skipped")
            continue
        tw, th = target
        subprocess.run(["sips", "-z", str(th), str(tw), str(src),
                        "--out", str(dest / src.name)], capture_output=True)
        print(f"  {src.name}  {w}x{h} -> {tw}x{th}")


# Start clean, so a renamed or dropped card can't linger into upload/.
for old in [*OUT.glob("*"), *(HERE / "upload").glob("*")]:
    old.unlink()

# ---------------------------------------------------------------- iPhone 6.9"
IW, IH = 1320, 2868
TOP_LEFT = "top:200px; left:96px; width:1128px;"

# 1 - centred, gentle tilt, bleeding off the bottom
build("iphone-1-library", IW, IH, TOP_LEFT,
      "Every game you play, in one place",
      "Mark each one playing, backlog, paused, completed or dropped.",
      [device("ip-library.png", 170, 900, 980, -4)])

# 2 - pushed right and tilted the other way
build("iphone-2-collection", IW, IH, TOP_LEFT,
      "Catalog the shelf you actually own",
      "Region, condition, and whether a copy is complete in box or sealed.",
      [device("ip-collection.png", 300, 940, 1000, 7)])

# 3 - larger, tilted left, bleeding off the right
build("iphone-3-trophies", IW, IH, TOP_LEFT,
      "Tick off trophies as you earn them",
      "Finish a list and the game's Platinum lands in your room.",
      [device("ip-trophies.png", 110, 960, 1080, -7)])

# 4 - two devices: the journal set back, the log sheet in front
build("iphone-4-logplay", IW, IH, TOP_LEFT,
      "Log what you played and for how long",
      "A daily streak, plus totals for the week and all time.",
      [device("ip-journal.png", -90, 1000, 800, -8, dim=True),
       device("ip-logplay.png", 430, 940, 860, 5)])

# 5 - oversized and straight on, cropped by the canvas
build("iphone-5-detail", IW, IH, TOP_LEFT,
      "One page for every game",
      "Its trophy list, your runs and your copies, together.",
      [device("ip-detail.png", 60, 820, 1200)])

# 6 - nearly upright and smaller, the whole screen in view
build("iphone-6-home", IW, IH, TOP_LEFT,
      "See what everyone's playing",
      "This week's popular games and the latest Platinums, on Home.",
      [device("ip-home.png", 230, 900, 860, 2)])

# ------------------------------------------------------------------ iPad 13"
PW, PH = 2064, 2752
PAD_LEFT = "top:170px; left:140px; width:1784px;"
PAD = (120, 52)

build("ipad-1-home", PW, PH, PAD_LEFT,
      "See what everyone's playing",
      "This week's popular games and the latest Platinums, on Home.",
      [device("ipad-home.png", 190, 640, 1680, -2)], PAD)

build("ipad-2-collection", PW, PH, PAD_LEFT,
      "Catalog the shelf you actually own",
      "Region, condition, and whether a copy is complete in box or sealed.",
      [device("ipad-collection.png", 560, 640, 1560, 6)], PAD)

build("ipad-3-library", PW, PH, "top:170px; right:140px; width:1784px; text-align:right;",
      "Every game you play, in one place",
      "Mark each one playing, backlog, paused, completed or dropped.",
      [device("ipad-library.png", 260, 660, 2000, -5)], PAD)

build("ipad-4-trophies", PW, PH, PAD_LEFT,
      "Tick off trophies as you earn them",
      "Finish a list and the game's Platinum lands in your room.",
      [device("ipad-trophies.png", 220, 680, 1740, 3)], PAD)

build("ipad-5-detail", PW, PH, PAD_LEFT,
      "One page for every game",
      "Its trophy list, your runs and your copies, together.",
      [device("ipad-detail.png", 82, 600, 1900)], PAD)

make_upload_set()

print("done")
