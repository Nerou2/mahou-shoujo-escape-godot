"""Add the optional progress activity to this project's unsigned Godot export.

Only the unstyled UTF-16 binary manifest used by the 4.7.2 template is
supported. Keep existing string and resource indices, package, version and
providers intact. Alignment and signing remain in build-android.ps1.
"""
import argparse
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from struct import pack, pack_into, unpack_from
from zipfile import ZIP_STORED, ZipFile

ENDPOINT = 'org.junnyhui.progress.RequestActivity'
MANIFEST = 'AndroidManifest.xml'
_NONE = 0xffffffff
_ANDROID = 'http://schemas.android.com/apk/res/android'


def _check(condition, message):
    if not condition:
        raise ValueError('Android progress: ' + message)


def _read_pool(chunk):
    _, head, size, count, styles, flags, start, styled = unpack_from('<HHIIIIII', chunk)
    _check(head == 28 and styles == flags == styled == 0 and start == head + 4 * count,
           'expected plain UTF-16 strings')
    result = []
    for i in range(count):
        pos = start + unpack_from('<I', chunk, head + i * 4)[0]
        length = unpack_from('<H', chunk, pos)[0]
        end = pos + 2 + length * 2
        _check(length < 0x8000 and end + 2 <= size and chunk[end:end+2] == b'\0\0',
               'invalid string pool')
        result.append(chunk[pos+2:end].decode('utf-16le'))
    return result


def _make_pool(strings):
    offsets, chars = bytearray(), bytearray()
    for text in strings:
        offsets += pack('<I', len(chars))
        encoded = text.encode('utf-16le')
        _check(len(encoded) < 0x10000, 'oversize string')
        chars += pack('<H', len(encoded) // 2) + encoded + b'\0\0'
    chars += b'\0' * (-len(chars) % 4)
    start = 28 + len(offsets)
    return pack('<HHIIIIII', 1, 28, start + len(chars), len(strings), 0, 0, start, 0) + offsets + chars


def _activity(names, class_id, exported, line):
    namespace = names.index(_ANDROID)
    tag = names.index('activity')
    def attr(name, kind, value):
        raw = value if kind == 3 else _NONE
        return pack('<IIIHBBI', namespace, names.index(name), raw, 8, 0, kind, value)
    attrs = attr('name', 3, class_id)
    attrs += attr('exported', 0x12, _NONE if exported else 0)
    attrs += attr('screenOrientation', 0x10, 0)  # landscape
    start = pack('<HHIII', 0x102, 16, 36 + len(attrs), line, _NONE)
    start += pack('<IIHHHHHH', _NONE, tag, 20, 20, 3, 0, 0, 0)
    end = pack('<HHIIIII', 0x103, 16, 24, line, _NONE, _NONE, tag)
    return start + attrs + end


def add_activity(data):
    _check(unpack_from('<HHI', data) == (3, 8, len(data)), 'invalid XML header')
    pool, _, size = unpack_from('<HHI', data, 8)
    _check(pool == 1 and 36 <= 8 + size <= len(data), 'no string pool')
    names = _read_pool(data[8:8+size])
    _check(ENDPOINT not in names, 'activity already registered')
    _check('com.godot.game.GodotApp' in names, 'unknown Godot activity')
    names.append(ENDPOINT)
    pos = 8 + size
    insert = None
    mapped = False
    version = None
    while pos < len(data):
        kind, head, length = unpack_from('<HHI', data, pos)
        _check(8 <= head <= length <= len(data) - pos, 'invalid chunk')
        if kind == 0x180:
            for key, attr in [('name', 0x01010003), ('exported', 0x01010010),
                              ('screenOrientation', 0x0101001e)]:
                at = head + 4 * names.index(key)
                _check(at + 4 <= length and unpack_from('<I', data, pos+at)[0] == attr,
                       'unexpected Android resource map')
            mapped = True
        if kind in (0x102, 0x103):
            _check(head == 16 and length >= 24, 'unsupported element')
            tag = names[unpack_from('<I', data, pos+20)[0]]
            if kind == 0x102 and tag == 'manifest':
                offset, width, count = unpack_from('<HHH', data, pos+24)
                _check(offset == width == 20 and length == 36 + count*20, 'unsupported attributes')
                for i in range(count):
                    at = pos + 36 + i*20
                    ns, key = unpack_from('<II', data, at)
                    if ns != _NONE and names[ns] == _ANDROID and names[key] == 'versionName':
                        _check(data[at+15] == 3, 'versionName must be a literal')
                        version = names[unpack_from('<I', data, at+16)[0]]
            if kind == 0x103 and tag == 'application':
                _check(insert is None, 'duplicate application element')
                insert = pos
        pos += length
    _check(mapped and insert and version, 'incomplete manifest')
    line = unpack_from('<I', data, insert+8)[0]
    node = _activity(names, len(names)-1, True, line)
    content = _make_pool(names) + data[8+size:insert] + node + data[insert:]
    return pack('<HHI', 3, 8, len(content)+8) + content, version


def make_dex(args, temp, version):
    source = Path(__file__).resolve().parent / 'java/org/junnyhui/progress'
    wire = source / 'Wire.java'
    _check(f'static final String GAME = "{version}";' in wire.read_text('utf-8'),
           'versionName changed: check the progress format and Wire.GAME before enabling requests')
    platforms = [p for p in (args.sdk / 'platforms').glob('android-*/android.jar')
                 if p.parent.name[8:].isdigit() and int(p.parent.name[8:]) >= 24]
    _check(platforms, 'install an Android SDK platform (API 24 or newer)')
    android = max(platforms, key=lambda p: int(p.parent.name[8:]))
    classes = temp / 'classes'
    classes.mkdir()
    subprocess.run([args.jdk / 'bin/javac.exe', '-encoding', 'UTF-8', '-source', '8',
                    '-target', '8', '-classpath', android, '-d', classes, wire,
                    source / 'RequestActivity.java'], check=True)
    subprocess.run([args.jdk / 'bin/java.exe', '-cp', args.tools / 'lib/d8.jar',
                    'com.android.tools.r8.D8', '--min-api', '24', '--lib', android,
                    '--output', temp, *sorted(classes.rglob('*.class'))], check=True)
    dex = (temp / 'classes.dex').read_bytes()
    _check(b'org/junnyhui/progress/RequestActivity;' in dex, 'missing progress activity')
    return dex


def build(args):
    with tempfile.TemporaryDirectory(dir=args.output.parent) as work, ZipFile(args.source) as src:
        names = src.namelist()
        _check(len(set(names)) == len(names) and 'classes.dex' in names, 'unexpected APK structure')
        _check(not any(re.fullmatch(r'META-INF/[^/]+\.(SF|RSA|DSA|EC)', n, re.I) for n in names),
               'expected an unsigned export')
        dexes = {n for n in names if re.fullmatch(r'classes[0-9]*\.dex', n)}
        _check(dexes == {'classes.dex'}, 'expected the single-dex Godot template')
        manifest, version = add_activity(src.read(MANIFEST))
        dex = make_dex(args, Path(work), version)
        with ZipFile(args.output, 'x') as dst:
            for item in src.infolist():
                if item.filename == MANIFEST:
                    dst.writestr(item, manifest)
                else:
                    with src.open(item) as inp, dst.open(item, 'w') as out:
                        shutil.copyfileobj(inp, out, 1024 * 1024)
            dst.writestr('assets/progress_bridge.enabled', b'1', compress_type=ZIP_STORED)
            dst.writestr('classes2.dex', dex, compress_type=ZIP_STORED)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('sdk', 'jdk', 'tools', 'source', 'output'):
        parser.add_argument('--' + key, type=Path, required=True)
    build(parser.parse_args())
