"""Makes the mod the way players get it, without the tools and everything else that's only for making it.

    python tools/package.py                     dist/<name of the mod>/ and a .zip of it
    python tools/package.py --install FOLDER    also puts it in a mod folder of the game. Upload it from there.

Only what's in MOD_FILES goes along, so something new that's not on that list can't get out by accident. It stops when a file
that the mod needs isn't there. Files in FOLDER that aren't from the mod, like id.txt, stay there.
"""
import argparse, os, re, shutil, sys, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MOD_FILES = ["info.txt", "preview.jpg", "README.md", "DEVELOPERS.md", "*.lua", "script/**/*.lua", "prefab/**/*.xml", "img/**/*.png", "snd/**/*.ogg", "vox/**/*.vox"]


def mod_files():
    files = sorted({file for pattern in MOD_FILES for file in ROOT.glob(pattern) if file.is_file()})
    names = {file.relative_to(ROOT).as_posix() for file in files}
    problems = []
    for file in files:
        if file.suffix not in (".lua", ".xml"):
            continue
        text = file.read_text(encoding="utf-8")
        name = file.relative_to(ROOT).as_posix()
        for path in re.findall(r'"MOD/([^"]+\.\w+)"', text):
            if path not in names:
                problems.append(f"{name} needs {path}")
        for path in re.findall(r'^#include "([^"]+)"', text, re.M):
            if path not in names and (file.parent / path).relative_to(ROOT).as_posix() not in names:
                problems.append(f"{name} includes {path}")
    if "info.txt" not in names or "main.lua" not in names:
        problems.append("info.txt or main.lua is missing")
    if problems:
        sys.exit("Not packaged:\n  " + "\n  ".join(problems))
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--install", metavar="FOLDER")
    args = parser.parse_args()
    files = mod_files()
    title = re.search(r"^name\s*=\s*(.+?)\s*$", (ROOT / "info.txt").read_text(encoding="utf-8"), re.M).group(1)
    dist = ROOT / "dist"
    if dist.exists():
        shutil.rmtree(dist)
    targets = [dist / title] + ([Path(args.install)] if args.install else [])
    for target in targets:
        for file in files:
            to = target / file.relative_to(ROOT)
            to.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(file, to)
        print(f"{len(files)} files in {target}")
    with zipfile.ZipFile(dist / f"{title}.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        for file in files:
            archive.write(file, f"{title}/{file.relative_to(ROOT).as_posix()}")
    print(f"and {dist / (title + '.zip')}, {os.path.getsize(dist / (title + '.zip')) // 1024} KB")


if __name__ == "__main__":
    main()
