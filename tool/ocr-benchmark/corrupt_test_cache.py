"""Fault injection restricted to generated data inside the standalone OCR test app."""
import subprocess

adb=['C:/Users/duyin/AppData/Local/Android/sdk/platform-tools/adb.exe','-s','emulator-5580']
package='com.duyingg.ocrbenchmark'
subprocess.run(adb+['shell','am','force-stop',package],check=True)
paths=['files/graph-cache-v1/x86_64/ch_PP-OCRv5_rec_mobile.onnx.optimized.onnx',
       'no_backup/screen-ocr/weights-v1/ch_PP-OCRv5_rec_mobile.onnx',
       'no_backup/screen-ocr/weights-v1/PP-OCRv6_rec_small.onnx']
for path in paths:
    subprocess.run(adb+['shell','run-as',package,'test','-f',path],check=True)
    subprocess.run(adb+['exec-in','run-as',package,'dd',f'of={path}','bs=64'],input=b'OCR cache fault injection',check=True)
print('Injected corruption only in generated standalone app files; shared models/assets unchanged.')
