"""Harvest all Chinese string literals from the base game exes (for the localization pack).

Usage:
    python l10n_harvest.py --exe 0.3.18-online "D:\\path\\game.exe" [--exe LABEL PATH ...] [--outdir DIR]

Each --exe gives a label and the game executable to read; the harvest is written to
<outdir>/strings_<label>.tsv. Default outdir is ../data relative to this script.
"""
import argparse
import glob
import json
import os
import re
import struct
from collections import Counter, defaultdict

_HERE = os.path.dirname(os.path.abspath(__file__))
_ap = argparse.ArgumentParser(description="Harvest Chinese string literals from the game executables.")
_ap.add_argument("--exe", nargs=2, action="append", metavar=("LABEL", "PATH"), default=[],
                 help="label + path of a game executable (repeatable), e.g. --exe 0.3.18-online game.exe")
_ap.add_argument("--outdir", default=os.path.join(_HERE, os.pardir, "data"),
                 help="output directory (default: ../data)")
_ARGS = _ap.parse_args()

EXES = [(path, label) for label, path in _ARGS.exe]
if not EXES:
    _ap.error("at least one --exe LABEL PATH is required")
OUTDIR = os.path.abspath(_ARGS.outdir)
SPELLS = sorted(glob.glob(os.path.join(_HERE, os.pardir, os.pardir, os.pardir, "player", "*_spell.tres")))
PLAYER = os.path.join(_HERE, os.pardir, os.pardir, os.pardir, "player", "player.gd")
# Placeholders in items.json notes and the player constant that fills each one.
NOTE_NUMBERS = {"dagger_cooldown": "DAGGER_COOLDOWN", "hit_lock": "HIT_LOCK_SECONDS"}
CJK = re.compile(r"[\u3000-\u303f\u4e00-\u9fff\uff00-\uffef]")
LIT = re.compile(r'"([^"\n\\]{1,120})"')
UI_HINT = ("点击", "按钮", "确定", "取消", "返回", "关闭", "开始", "继续", "退出", "设置",
           "选择", "提示", "失败", "成功", "解锁", "获得", "使用", "装备", "脱下", "穿戴")


def pad4(n):
    return (4 - n % 4) % 4


def walk(path):
    size = os.path.getsize(path)
    with open(path, "rb") as f:
        f.seek(size - 12)
        field = struct.unpack("<Q", f.read(8))[0]
    pck = size - (field + 12)
    with open(path, "rb") as f:
        f.seek(pck + 24)
        fb = struct.unpack("<Q", f.read(8))[0]
    data = pck + fb

    def rd(f, p):
        f.seek(p)
        head = f.read(4)
        if len(head) < 4:
            return None
        plen, = struct.unpack("<I", head)
        if plen < 4 or plen > 1024 or plen % 4:
            return None
        raw = f.read(plen)
        z = raw.find(b"\x00")
        content, pad = (raw, b"") if z < 0 else (raw[:z], raw[z:])
        if not content or any(pad) or len(pad) != pad4(len(content)):
            return None
        if not all(32 <= c < 127 for c in content):
            return None
        rest = f.read(36)
        if len(rest) < 36:
            return None
        ofs, s = struct.unpack("<QQ", rest[:16])
        return {"path": content.decode(), "offset": ofs, "size": s, "start": p, "end": p + 40 + plen}

    ent = {}
    with open(path, "rb") as f:
        last = None
        for cand in range(size - 12 - 4096, size - 12):
            e = rd(f, cand)
            if e and e["end"] == size - 12:
                last = e
                break
        if last is None:
            return {}, 0
        ent[last["path"]] = last
        cur = last
        while True:
            prev = None
            for cand in range(max(0, cur["start"] - 4096), cur["start"]):
                e = rd(f, cand)
                if e and e["end"] == cur["start"]:
                    prev = e
                    break
            if not prev:
                break
            ent[prev["path"]] = prev
            cur = prev
    return ent, data


def note_numbers():
    with open(PLAYER, encoding="utf-8") as f:
        text = f.read()
    return {key: int(float(re.search(r"^const %s := ([\d.]+)" % name, text, re.M).group(1)))
            for key, name in NOTE_NUMBERS.items()}


def table_texts(path, table):
    """Visible Chinese that lives in the JSON tables instead of a script."""
    if path.endswith("factory/rooms.json"):
        for room, info in table.items():
            yield room
            if "summary" in info:
                yield info["summary"]
    elif path.endswith("items/items.json"):
        numbers = note_numbers()
        for row in table["items"].values():
            if "name" in row:
                yield row["name"]
            if row.get("note"):
                yield row["note"].format(**numbers)
    elif path.endswith("player/restraints.json"):
        for row in table.values():
            yield row["name"]
            if "dildo_name" in row:
                yield row["dildo_name"]


os.makedirs(OUTDIR, exist_ok=True)
for exe, label in EXES:
    if not os.path.exists(exe):
        print("=== %s ✗ 找不到 exe" % label)
        continue
    ent, data = walk(exe)
    blob = open(exe, "rb").read()
    gd = [e for e in ent.values() if e["path"].endswith(".gd") and e["size"] < 600000]
    cnt = Counter()
    where = defaultdict(set)
    files_with = 0
    total_bytes = 0
    for e in gd:
        raw = blob[data + e["offset"]:data + e["offset"] + e["size"]]
        if not raw[:1].isascii():
            continue
        txt = raw.decode("utf-8", "replace")
        total_bytes += len(txt)
        found = 0
        for m in LIT.finditer(txt):
            s = m.group(1)
            if CJK.search(s):
                cnt[s] += 1
                where[s].add(os.path.basename(e["path"]))
                found += 1
        if found:
            files_with += 1
    # Room names, item names and notes, and restraint names live in the tables.
    for e in ent.values():
        if not e["path"].endswith(("factory/rooms.json", "items/items.json", "player/restraints.json")):
            continue
        table = json.loads(blob[data + e["offset"]:data + e["offset"] + e["size"]].decode("utf-8"))
        for s in table_texts(e["path"], table):
            if CJK.search(s):
                cnt[s] += 1
                where[s].add(os.path.basename(e["path"]))
    # Exports turn .tres into binary, so read the spell text from this checkout. Use the exported version.
    for path in SPELLS:
        with open(path, encoding="utf-8") as f:
            for s in LIT.findall(f.read()):
                if CJK.search(s):
                    cnt[s] += 1
                    where[s].add(os.path.basename(path))
    lines = ["count\tlen\tfiles\tsource\ttext"]
    for s, n in cnt.most_common():
        lines.append("%d\t%d\t%d\t%s\t%s" % (n, len(s), len(where[s]), ",".join(sorted(where[s])[:3]), s))
    p = os.path.join(OUTDIR, "strings_%s.tsv" % label)
    open(p, "w", encoding="utf-8", newline="\n").write("\n".join(lines))
    print("=== %s" % label)
    print("   .gd 脚本 %d 个（明文 %d 个有中文）｜脚本总字符 %d" % (len(gd), files_with, total_bytes))
    print("   唯一中文串 %d 条｜出现总次数 %d｜总字符 %d" % (len(cnt), sum(cnt.values()), sum(len(s) * n for s, n in cnt.items())))
    buckets = Counter()
    for s in cnt:
        L = len(s)
        if L <= 4:
            buckets["1-4字"] += 1
        elif L <= 8:
            buckets["5-8字"] += 1
        elif L <= 16:
            buckets["9-16字"] += 1
        elif L <= 32:
            buckets["17-32字"] += 1
        else:
            buckets["33字以上"] += 1
    print("   长度分布: " + "  ".join("%s=%d" % (k, buckets[k]) for k in ["1-4字", "5-8字", "9-16字", "17-32字", "33字以上"]))
    print("   产出: %s" % p)
    print("   样本（最长 6 条）:")
    for s in sorted(cnt, key=lambda x: -len(x))[:6]:
        print("     [%3d字] %s" % (len(s), s[:70]))
    print("   样本（最常见 12 条）:")
    for s, n in cnt.most_common(12):
        print("     x%-4d %s" % (n, s[:60]))
    print()
