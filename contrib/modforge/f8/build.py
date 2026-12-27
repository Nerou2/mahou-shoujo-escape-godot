# SPDX-License-Identifier: GPL-3.0-only
"""Build the optional F8 .mfmod outside the game project."""
import argparse
import hashlib
import io
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PRESET = """[preset.0]
name="Windows Desktop"
platform="Windows Desktop"
runnable=true
custom_features="whitebox"
export_filter="all_resources"
include_filter=""
exclude_filter=""
export_path=""

[preset.0.options]
binary_format/architecture="x86_64"
binary_format/embed_pck=false
application/modify_resources=false
"""
PROJECT = """config_version=5
[application]
config/name="F8Builder"
config/features=PackedStringArray("4.7")
"""


def prepare(game, stage):
    """Apply only the listed script changes to a temporary 0.04 source copy."""
    patch = (HERE / "game.patch").read_text(encoding="utf-8")
    files = re.findall(r"^--- a/([A-Za-z0-9_/]+\.gd)$", patch, re.M)
    if not files or files != re.findall(r"^\+\+\+ b/([A-Za-z0-9_/]+\.gd)$", patch, re.M):
        raise ValueError("Invalid overlay paths in game.patch")
    for name in files:
        target = stage / name
        target.parent.mkdir(parents=True, exist_ok=True)
        source = (game / name).read_text(encoding="utf-8-sig")
        target.write_bytes(source.encode())
    subprocess.run(["git", "apply", "--whitespace=nowarn", "-"], cwd=stage,
                   input=patch.encode(), check=True)
    for path in (HERE / "modpanel").glob("*.gd"):
        target = stage / "modpanel" / path.name
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(path.read_text(encoding="utf-8-sig").encode())
    (stage / "project.godot").write_text(PROJECT, encoding="utf-8")
    (stage / "export_presets.cfg").write_text(PRESET, encoding="utf-8")
    return files


def bytecode(engine, stage, out):
    """Keep the exact exported scripts, never the temporary project's settings."""
    subprocess.run([engine, "--headless", "--path", stage, "--export-pack",
                    "Windows Desktop", out], check=True)
    data = out.read_bytes()
    magic, version, major, minor, patch, flags, base, index = struct.unpack_from("<4sIIIIIQQ", data)
    if (magic, version, major, minor, patch, flags) != (b"GDPC", 4, 4, 7, 2, 2):
        raise ValueError("Expected an unencrypted Godot 4.7.2 PCK")
    wanted = {p.relative_to(stage).as_posix() + "c" for p in stage.rglob("*.gd")}
    pos = index + 4
    files = {}
    for _ in range(struct.unpack_from("<I", data, index)[0]):
        size = struct.unpack_from("<I", data, pos)[0]
        pos += 4
        name = data[pos:pos + size].rstrip(b"\0").decode()
        pos += size
        offset, length, checksum, flags = struct.unpack_from("<QQ16sI", data, pos)
        pos += 36
        if name not in wanted:
            continue
        body = data[base + offset:base + offset + length]
        if flags or not body.startswith(b"GDSC") or hashlib.md5(body).digest() != checksum:
            raise ValueError(f"Invalid exported script: {name}")
        files[name] = body
        files[name[:-1] + ".remap"] = f'[remap]\n\npath="res://{name}"\n'.encode()
    if wanted - files.keys():
        raise ValueError(f"Missing scripts: {sorted(wanted - files.keys())}")
    return files


def pack(files):
    """Write a minimal Godot 4.7.2 PCK with a relative file table."""
    data = io.BytesIO()
    data.write(bytes(112))
    entries = []
    for name, contents in sorted(files.items()):
        path = name.encode()
        path += bytes(-len(path) % 4)
        entries.append(struct.pack("<I", len(path)) + path + struct.pack(
            "<QQ16sI", data.tell() - 112, len(contents), hashlib.md5(contents).digest(), 0))
        data.write(contents)
        data.write(bytes(-len(contents) % 16))
    index = data.tell()
    data.write(struct.pack("<I", len(files)) + b"".join(entries))
    data.seek(0)
    data.write(struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 7, 2, 2, 112, index))
    return data.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=HERE.parents[2])
    parser.add_argument("--output", type=Path, default=Path("build/F8.mfmod"))
    args = parser.parse_args()
    game = args.project.resolve()
    output = args.output.resolve()
    if output.suffix.lower() != ".mfmod":
        parser.error("--output must be a .mfmod file")
    if 'config/version="0.04"' not in (game / "project.godot").read_text(encoding="utf-8"):
        parser.error("Expected the 0.04 source tree")
    with tempfile.TemporaryDirectory(prefix="f8-") as tmp:
        stage = Path(tmp) / "scripts"
        stage.mkdir()
        overlays = prepare(game, stage)
        files = bytecode(args.godot, stage, Path(tmp) / "scripts.pck")
        files["modpanel/overrides.txt"] = "".join(f"res://{n}\n" for n in overlays).encode()
        bundle = {"f8.pck": pack(files)}
    for name in ("mod.json", "main.gd"):
        bundle[name] = (HERE / name).read_text(encoding="utf-8-sig").encode()
    output.parent.mkdir(parents=True, exist_ok=True)
    archive = io.BytesIO()
    with zipfile.ZipFile(archive, "w") as z:
        for name, contents in bundle.items():
            z.writestr(zipfile.ZipInfo(name), contents, zipfile.ZIP_DEFLATED)
    output.write_bytes(archive.getvalue())
    print(output, hashlib.sha256(archive.getvalue()).hexdigest())


if __name__ == "__main__":
    main()
