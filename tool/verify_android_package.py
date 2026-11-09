"""Check executable payloads, not just Gradle's exit code. No dependencies."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile


def verify(path, mode, abis):
    required = [
        'AndroidManifest.xml',
        'assets/flutter_assets/AssetManifest.bin',
        'assets/flutter_assets/NativeAssetsManifest.json',
    ]
    for abi in abis:
        required.append(f'lib/{abi}/libflutter.so')
        if mode == 'release':
            required.append(f'lib/{abi}/libapp.so')
    if mode == 'debug':
        required.extend('assets/flutter_assets/' + name for name in (
            'kernel_blob.bin', 'vm_snapshot_data', 'isolate_snapshot_data'))
    with zipfile.ZipFile(path) as archive:
        entries = {entry.filename: entry.file_size for entry in archive.infolist()}
        # Dart 3.13 ships an empty VM snapshot; it must be packaged but cannot
        # be required to contain bytes. The isolate snapshot/kernel are nonempty.
        empty_allowed = {'assets/flutter_assets/vm_snapshot_data'}
        missing = [name for name in required if name not in entries or
                   (entries[name] == 0 and name not in empty_allowed)]
        if missing:
            raise ValueError('Missing executable/package payloads: ' + ', '.join(missing))
        packaged_abis = {name.split('/')[1] for name in entries
                         if name.startswith('lib/') and name.endswith('.so')}
        unexpected = packaged_abis - set(abis)
        if unexpected:
            raise ValueError('Unexpected native ABIs without a requested build: ' +
                             ', '.join(sorted(unexpected)))
        bad = archive.testzip()
        if bad:
            raise ValueError('ZIP checksum failure: ' + bad)
    digest = hashlib.sha256()
    with open(path, 'rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    return {'path': str(Path(path).resolve()), 'mode': mode, 'abis': abis,
            'packaged_abis': sorted(packaged_abis),
            'bytes': Path(path).stat().st_size, 'sha256': digest.hexdigest(),
            'checked_payloads': required}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', type=Path)
    parser.add_argument('--mode', required=True, choices=['debug', 'release'])
    parser.add_argument('--abi', required=True, action='append',
                        choices=['x86_64', 'arm64-v8a', 'armeabi-v7a'])
    args = parser.parse_args()
    try:
        result = verify(args.apk, args.mode, args.abi)
    except (ValueError, OSError, zipfile.BadZipFile) as error:
        parser.exit(1, str(error) + '\n')
    print(json.dumps(result, ensure_ascii=False, indent=2))
