"""Send local test fonts into the debuggable benchmark app's private directory."""
from pathlib import Path
import argparse
import subprocess

ADB = 'C:/Users/duyin/AppData/Local/Android/sdk/platform-tools/adb.exe'
SERIAL = 'emulator-5580'
PACKAGE = 'com.duyingg.ocrbenchmark'
FONTS = ['simhei.ttf', 'simsun.ttc', 'simkai.ttf', 'msyh.ttc', 'SIMLI.TTF',
         'STXINGKA.TTF', 'STXINWEI.TTF', 'FZYTK.TTF']
if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--serial', default=SERIAL)
    SERIAL = parser.parse_args().serial
    subprocess.run([ADB, '-s', SERIAL, 'shell', 'run-as', PACKAGE, 'mkdir', '-p', 'files/fonts'], check=True)
    for name in FONTS:
        with (Path('C:/Windows/Fonts') / name).open('rb') as source:
            subprocess.run([ADB, '-s', SERIAL, 'exec-in', 'run-as', PACKAGE,
                'dd', f'of=files/fonts/{name}', 'bs=65536'], stdin=source, check=True)
        print('Prepared private test font:', name, flush=True)
