"""Upload only the checksum-verified trial model into the debug app's private files."""
import hashlib
import argparse
from pathlib import Path
import subprocess
from prepare_model import MODELS

MODEL = Path('D:/ChatGPT/dependence/corpora/ocr/rapidocr/ch_PP-OCRv5_rec_mobile.onnx')
EXPECTED = '5825fc7ebf84ae7a412be049820b4d86d77620f204a041697b0494669b1742c5'
if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--serial', default='emulator-5580')
    parser.add_argument('--backend', choices=MODELS, default='ppocrv5')
    args = parser.parse_args()
    MODEL, EXPECTED, _ = MODELS[args.backend]
    assert hashlib.sha256(MODEL.read_bytes()).hexdigest() == EXPECTED, 'Model checksum mismatch'
    with MODEL.open('rb') as source:
        subprocess.run(['C:/Users/duyin/AppData/Local/Android/sdk/platform-tools/adb.exe',
            '-s', args.serial, 'exec-in', 'run-as', 'com.duyingg.ocrbenchmark',
            'dd', f'of=files/{MODEL.name}', 'bs=65536'], stdin=source, check=True)
    print('Verified model uploaded to private benchmark directory')
