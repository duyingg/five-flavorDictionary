"""Inspect the pinned runtime's actual ELF load segments, without building the main APK."""
import json
from pathlib import Path
import struct
import zipfile

artifact=Path('D:/ChatGPT/dependence/cache/projects/wuwei_dictionary/ocr-benchmark/maven/com/microsoft/onnxruntime/onnxruntime-android/1.23.2/onnxruntime-android-1.23.2.aar')
libraries=[]
with zipfile.ZipFile(artifact) as archive:
    for name in archive.namelist():
        if not name.startswith('jni/') or not name.endswith('.so'): continue
        data=archive.read(name)
        assert data[:4]==b'\x7fELF' and data[5]==1
        wide=data[4]==2
        phoff=struct.unpack_from('<Q' if wide else '<I',data,32 if wide else 28)[0]
        entry,count=struct.unpack_from('<HH',data,54 if wide else 42)
        segments=[]
        for index in range(count):
            offset=phoff+index*entry
            values=struct.unpack_from('<IIQQQQQQ' if wide else '<IIIIIIII',data,offset)
            if values[0]!=1: continue
            file_offset,virtual,alignment=(values[2],values[3],values[7]) if wide else (values[1],values[2],values[7])
            segments.append(dict(alignment=alignment,offset=file_offset,virtual=virtual))
        valid=all(s['alignment']>=16384 and (s['offset']-s['virtual'])%16384==0 for s in segments)
        assert segments and valid,name
        libraries.append(dict(name=name,bytes=len(data),compatible_load_segments_16kb=valid,segments=segments))
result=dict(artifact=str(artifact),libraries=libraries,
            limitation='ELF segment inspection and x86_64 emulator loading only; not APK zip alignment, OEM overlay permission, or ARM physical-device acceptance.')
Path('output/ocr-benchmark/runtime-alignment-20261026.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
print('Verified native libraries:',len(libraries))
