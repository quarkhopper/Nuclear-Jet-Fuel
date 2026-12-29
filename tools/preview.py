"""Pictures of an explosion without the game, seen from the side, in the brightness of the real game.

From the folder of the mod:
    python tools/preview.py out.png
    python tools/preview.py out.png --preset gasoline --times 0.2 0.5 1 2 --set fuel=5000 humidity=100
    python tools/preview.py out.png --compare ../old-copy      two versions below each other
Needs lua5.1, and: pip install numpy opencv-python
"""
import argparse, os, shutil, subprocess, sys
import cv2
import numpy as np

# How bright the game shows a color, measured from pictures of a test grid in the game: what a script asks for, and what it gets
ASKED = np.array([0, .0015, .005, .0105, .035, .05, .1, .15, .3, .35, .5, 1, 1.05, 1.5, 3, 1e5], np.float32)
SHOWN = np.array([0, 2, 4, 5.6, 10, 16, 24, 38, 67, 79, 112.6, 203, 209, 245, 254.4, 255], np.float32)
# How it mixes sprites, fitted to pictures of the game
COLOR_POWER, ALPHA_COLOR, FADE_COLOR, ALPHA_POWER, BRIGHT, GLOW = .8089, .9293, .5451, .4918, .85, .0718
SKIES = {"day": ((205, 204, 200), .6), "blue": ((150, 165, 185), .6), "night": ((52, 54, 58), .05), "haze": ((170, 164, 150), .45)}


def load_picture(folder, name, cache={}):
    key = (folder, name)
    if key not in cache:
        image = cv2.imread(os.path.join(folder, "img", name + ".png"), cv2.IMREAD_UNCHANGED)
        image = cv2.resize(image, (128, 128), interpolation=cv2.INTER_AREA).astype(np.float32) / 255
        alpha = image[..., 3]
        if name == "fog":
            cache[key] = np.dstack([np.ones_like(alpha), alpha])
        else:
            color = image[..., :3].max(2) ** COLOR_POWER * np.clip(np.maximum(alpha, 1e-3) ** (ALPHA_COLOR - 1), 0, 30)
            cache[key] = np.dstack([color, alpha ** ALPHA_POWER])
    return cache[key]


def draw(sprites, folder, width, height, scale, sky):
    picture = np.empty((height, width, 3), np.float32)
    picture[:] = np.interp(sky, SHOWN, ASKED)
    ground = height - 30
    for name, x, y, size, r, g, b, alpha, turn in sprites:
        half = size * scale / 2 * 1.42
        cx, cy = width / 2 + x * scale, ground - y * scale
        x0, x1, y0, y1 = int(max(cx - half, 0)), int(min(cx + half + 1, width)), int(max(cy - half, 0)), int(min(cy + half + 1, height))
        if x0 >= x1 or y0 >= y1:
            continue
        zoom = size * scale / 128
        matrix = cv2.getRotationMatrix2D((64, 64), turn, zoom)
        matrix[:, 2] += (cx - x0 - 64, cy - y0 - 64)
        part = cv2.warpAffine(load_picture(folder, name), matrix, (x1 - x0, y1 - y0), flags=cv2.INTER_AREA if zoom < 1 else cv2.INTER_LINEAR)
        cover = part[..., 1:] * alpha
        color = np.array([r, g, b], np.float32) * BRIGHT * max(alpha, 1e-3) ** (FADE_COLOR - 1)
        area = picture[y0:y1, x0:x1]
        area *= 1 - cover
        area += cover * part[..., :1] * color
    bright = np.clip(picture - 1, 0, 4)
    picture += sum(cv2.GaussianBlur(bright, (0, 0), max(s * scale / 14, .3)) for s in (3, 14)) / 2 * GLOW
    return np.clip(np.interp(picture, ASKED, SHOWN), 0, 255).astype(np.uint8)[..., ::-1].copy()


def explode(folder, args, frames):
    lua = shutil.which("lua5.1") or shutil.which("lua51") or shutil.which("lua") or sys.exit("lua5.1 is not installed")
    command = [lua, "tools/preview.lua", args.world, args.preset, str(SKIES[args.sky][1]), ",".join(map(str, frames))] + args.set
    result = subprocess.run(command, env=dict(os.environ, MOD=folder), capture_output=True, text=True)
    if result.returncode:
        sys.exit(result.stderr)
    found = {frame: [] for frame in frames}
    for line in result.stdout.splitlines():
        part = line.split()
        found[int(part[0])].append((part[1], *map(float, part[2:])))
    return found


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out")
    parser.add_argument("--preset", default="default", help="the id from Presets.lua")
    parser.add_argument("--world", default="ground", help="ground, houses, wood, brick, bunker, hall or space")
    parser.add_argument("--times", type=float, nargs="+", default=[.1, .2, .4, .7, 1.1, 1.6, 2.2, 3, 4], help="seconds")
    parser.add_argument("--set", nargs="+", default=[], metavar="option=value", help="like fuel=5000, humidity=100 or AIR.LIFT=20")
    parser.add_argument("--sky", choices=SKIES, default="blue")
    parser.add_argument("--compare", metavar="FOLDER", help="another copy of the mod")
    parser.add_argument("--size", type=int, nargs=2, default=(300, 420))
    parser.add_argument("--meters", type=float, default=60, help="how high a picture is")
    args = parser.parse_args()
    width, height = args.size
    frames = [max(round(time * 30), 1) for time in args.times]
    rows = []
    for folder in ["."] + ([args.compare] if args.compare else []):
        found, row = explode(folder, args, frames), []
        for time, frame in zip(args.times, frames):
            image = draw(found[frame], folder, width, height, height / args.meters, SKIES[args.sky][0])
            cv2.putText(image, f"{time:g} s", (8, 20), 0, .5, (255, 255, 255), 1, cv2.LINE_AA)
            row.append(image)
        rows.append(np.hstack(row))
    cv2.imwrite(args.out, np.vstack(rows))
    print(args.out)


if __name__ == "__main__":
    main()
