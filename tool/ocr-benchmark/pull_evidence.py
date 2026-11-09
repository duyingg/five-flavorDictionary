"""Preserve memory samples and every incorrectly recognized crop for this exact run."""
import argparse
from pathlib import Path
import re
import subprocess

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--run', required=True)
    parser.add_argument('--serial', default='emulator-5580')
    args = parser.parse_args()
    assert re.fullmatch(r'[A-Za-z0-9_-]+', args.run)
    adb = ['C:/Users/duyin/AppData/Local/Android/sdk/platform-tools/adb.exe', '-s', args.serial]
    remote = '/sdcard/Android/data/com.duyingg.ocrbenchmark/files'
    root = Path('output/ocr-benchmark')
    subprocess.run(adb + ['pull', f'{remote}/{args.run}.memory.jsonl', str(root / f'{args.run}.memory.jsonl')], check=True)
    destination = root / 'failure-samples'
    destination.mkdir(exist_ok=True)
    listing = subprocess.check_output(adb + ['shell', 'ls', f'{remote}/failures'], text=True)
    failures = [name.strip() for name in listing.splitlines()
                if re.fullmatch(re.escape(args.run) + r'_\d+\.png', name.strip())]
    for name in failures:
        subprocess.run(adb + ['pull', f'{remote}/failures/{name}', str(destination / name)], check=True)
    print('Preserved failure crops:', len(failures))
