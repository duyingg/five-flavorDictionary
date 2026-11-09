"""Transfer only benchmark input images into the debug application's private files."""
from pathlib import Path
import argparse
import subprocess

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--serial', default='emulator-5580')
    args = parser.parse_args()
    base = ['C:/Users/duyin/AppData/Local/Android/sdk/platform-tools/adb.exe', '-s', args.serial]
    subprocess.run(base+['shell','run-as','com.duyingg.ocrbenchmark','mkdir','-p','files/images'],check=True)
    for image in Path('output/ocr-benchmark/screenshots').glob('*.jpg'):
        with image.open('rb') as source:
            subprocess.run(base+['exec-in','run-as','com.duyingg.ocrbenchmark','dd',
                f'of=files/images/{image.name}','bs=65536'],stdin=source,check=True)
        print('Prepared screenshot:',image.name)
