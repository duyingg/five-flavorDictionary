"""Package auditable local test evidence; exclude APKs, runtime libraries and font files."""
import csv
import hashlib
import json
from pathlib import Path
import zipfile

ROOT = Path('output/ocr-benchmark')
RUNS = ['development_v3','development_repeat','development_primary','development_fast',
        'development_ppocr','validation_fast','validation_ppocr','real_mlkit','real_ppocr']

if __name__ == '__main__':
    summaries = {}
    for name in RUNS:
        path = ROOT / f'{name}.summary.json'
        if not path.is_file():
            continue
        data = json.loads(path.read_text(encoding='utf-8'))
        if not data.get('complete') or not data.get('valid_run'):
            raise ValueError(f'Only complete, valid runs may be packaged: {name}')
        summaries[name] = data['overall']
    comparisons = []
    for phase in ('validation','real'):
        left = [json.loads(line) for line in (ROOT/f'{phase}_fast.jsonl' if phase=='validation' else ROOT/'real_mlkit.jsonl').read_text(encoding='utf-8').splitlines()]
        right = [json.loads(line) for line in (ROOT/f'{phase}_ppocr.jsonl').read_text(encoding='utf-8').splitlines()]
        fields = ['expected','font','style','size','background','foreground','padding','image','crop']
        assert len(left)==len(right)
        assert all(all(a.get(k)==b.get(k) for k in fields) for a,b in zip(left,right))
        comparisons.append(dict(dataset=phase,samples=len(left),same_labels_and_conditions=True,
            identical_baseline_outputs=sum(a.get('raw')==b.get('raw') for a,b in zip(left,right))))
    report = dict(scope='Standalone OCR only. Android 17 x86_64 emulator; not physical-phone/end-to-end latency.',
        interpretation='Exact top-1 accuracy, candidate recall and automatic-query precision are separate metrics.',
        dictionary_coverage_is_not_accuracy=True, comparisons=comparisons, results=summaries,
        integration='The PP-OCRv5 candidate remains in the standalone test project; production OCR has not been replaced.',
        known_limits=['Unsupported output-label examples such as U+9F98 remain failures in the primary score.',
            'Rare glyph coverage and high-confidence mistakes require further work before integration.'])
    (ROOT/'comparison.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    columns = ['run','samples','characters','optimized_top1_correct','optimized_top1_accuracy',
        'automatic_queries','automatic_wrong','automatic_precision','optimized_median_ms','optimized_p95_ms']
    with (ROOT/'comparison.csv').open('w',encoding='utf-8-sig',newline='') as stream:
        writer=csv.DictWriter(stream,fieldnames=columns)
        writer.writeheader()
        for name,value in summaries.items():
            writer.writerow({'run':name,**{key:value.get(key) for key in columns[1:]}})
    files = [ROOT/name for name in ['comparison.json','comparison.csv','environment.json','ppocr-environment.json',
        'corpus-split.json','development-cases.json','validation-cases.json','real-cases.json',
        'real-label-exclusions.json','real-label-review.png','invalid-runs.json','model-coverage.json',
        'app-dictionary-coverage.json','unsupported-characters.csv']]
    for name in RUNS:
        for extension in ('jsonl','done.json','summary.json'):
            path=ROOT/f'{name}.{extension}'
            if path.is_file(): files.append(path)
    files += list((ROOT/'screenshots').glob('*.jpg'))
    for path in (ROOT/'failure-samples').glob('*.png'):
        if any(path.name.startswith(name+'_') for name in RUNS): files.append(path)
    manifest = {str(path.relative_to(ROOT)).replace('\\','/'):hashlib.sha256(path.read_bytes()).hexdigest()
                for path in files if path.is_file()}
    (ROOT/'sha256-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf-8')
    files.append(ROOT/'sha256-manifest.json')
    destination=ROOT/'ocr-test-results-20261025.zip'
    if destination.exists(): raise FileExistsError(destination)
    with zipfile.ZipFile(destination,'w',zipfile.ZIP_DEFLATED) as archive:
        for path in files:
            if path.is_file(): archive.write(path,str(path.relative_to(ROOT)))
        for path in Path('tool/ocr-benchmark').rglob('*'):
            if path.is_file() and not any(part.startswith('.') or part=='__pycache__' for part in path.parts):
                archive.write(path,'source/'+str(path.relative_to('tool/ocr-benchmark')))
        for path in Path('android/app/src/main/kotlin/com/duyingg/fiveflavordictionary/ocr').glob('*.kt'):
            archive.write(path,'shared-source/'+path.name)
    with zipfile.ZipFile(destination) as archive:
        assert archive.testzip() is None
        assert not any(name.lower().endswith(('.apk','.aar','.ttf','.ttc','.onnx')) for name in archive.namelist())
        print('Verified result package:',destination,'files:',len(archive.namelist()),'bytes:',destination.stat().st_size)
    print('SHA256:',hashlib.sha256(destination.read_bytes()).hexdigest())
