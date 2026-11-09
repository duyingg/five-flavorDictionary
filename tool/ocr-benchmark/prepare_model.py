"""Fetch the pinned upstream model into shared corpora and verify its published digest."""
import hashlib
from pathlib import Path
import subprocess
import argparse

MODEL = Path('D:/ChatGPT/dependence/corpora/ocr/rapidocr/ch_PP-OCRv5_rec_mobile.onnx')
SHA256 = '5825fc7ebf84ae7a412be049820b4d86d77620f204a041697b0494669b1742c5'
URL = 'https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.9.2/onnx/PP-OCRv5/rec/ch_PP-OCRv5_rec_mobile.onnx'
MODELS = {
    'ppocrv5': (MODEL, SHA256, URL),
    'ppocrv6': (MODEL.parent / 'PP-OCRv6_rec_small.onnx',
        '6f327246b50388f3c176ae304bd95767ea6dc0c9ae92153ef8cbe210b3c14884',
        'https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.10.0/onnx/PP-OCRv6/rec/PP-OCRv6_rec_small.onnx'),
}
if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--backend', choices=MODELS, default='ppocrv5')
    args = parser.parse_args()
    MODEL, SHA256, URL = MODELS[args.backend]
    if not MODEL.is_file():
        MODEL.parent.mkdir(parents=True, exist_ok=True)
        partial = MODEL.with_suffix('.onnx.part')
        subprocess.run(['curl.exe','--ssl-revoke-best-effort','--noproxy','*','--fail','--location',
            '--max-time','120','--silent','--show-error',URL,'-o',str(partial)],check=True)
        assert hashlib.sha256(partial.read_bytes()).hexdigest() == SHA256, 'Downloaded model checksum mismatch'
        partial.replace(MODEL)
    assert hashlib.sha256(MODEL.read_bytes()).hexdigest() == SHA256, 'Cached model checksum mismatch'
    print('Pinned OCR model verified:',MODEL.name)
