"""Writes what the apps' own update reads, next to a release's APKs: version, build number, the APK's name, size and
SHA-256, what is new.

    python make_latest.py <pubspec.yaml> <release folder> [notes.md]          AVET: latest.json
    python make_latest.py --mini <pubspec.yaml> <release folder> [notes.md]   AVET Mini: latest-mini.json, -v7a.json
    python make_latest.py --pc <pubspec.yaml> <release folder> [notes.md]     AVET for Windows: latest-pc.json

The release folder holds AVET-<version>-arm64.apk, for Mini AVET-Mini-<version>-arm64.apk and -v7a.apk. The release must
carry the written files among its own (GitHub serves them at https://github.com/<repo>/releases/latest/download/<name>),
and every later release must carry Mini's too, or Mini finds no update."""
import hashlib
import json
import re
import sys
from pathlib import Path

# Mini is built with --split-per-abi: Flutter adds a thousand per kind of phone to the build number
MINI = (('arm64', 'latest-mini.json', 2000), ('v7a', 'latest-mini-v7a.json', 1000))


def write(release, name, apk, version, build, notes):
    data = {
        'version': version,
        'build': build,
        'apk': apk.name,
        'size': apk.stat().st_size,
        'sha256': hashlib.sha256(apk.read_bytes()).hexdigest(),
        'notes': notes,
    }
    (release / name).write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
    print(f'{name}:', version, build, apk.name, apk.stat().st_size)


def main(args):
    mini = args[:1] == ['--mini']
    pc = args[:1] == ['--pc']
    pubspec, release, *notes_file = args[1:] if mini or pc else args
    release = Path(release)
    text = Path(pubspec).read_text(encoding='utf-8')
    m = re.search(r'^version:\s*([0-9.]+)\+([0-9]+)', text, re.M)
    version, build = m.group(1), int(m.group(2))
    notes = Path(notes_file[0]).read_text(encoding='utf-8').strip() if notes_file else ''
    if pc:
        # (the app reads the installer's name where a phone reads its APK's)
        write(release, 'latest-pc.json', release / f'AVET-Setup-{version}.exe', version, build, notes)
    elif mini:
        for kind, name, offset in MINI:
            apk = release / f'AVET-Mini-{version}-{kind}.apk'
            write(release, name, apk, version, offset + build, notes)
    else:
        apk = next(a for a in release.glob('AVET-*-arm64.apk') if not a.name.startswith('AVET-Mini-'))
        write(release, 'latest.json', apk, version, build, notes)


if __name__ == '__main__':
    main(sys.argv[1:])
