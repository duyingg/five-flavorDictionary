"""Accuracy-first acceptance evidence. Preserve incorrect answers and all measured latencies."""
import hashlib
import json
from pathlib import Path
import statistics
import zipfile
from compare_round2 import compare, read_run

ROOT = Path('output/ocr-benchmark')
RUNS = ['development_ppocr', 'real_ppocr', 'holdout_v5w320',
        'accuracy_dev_glyph', 'accuracy_real_glyph', 'accuracy_holdout_glyph',
        'accuracy_fresh_standard', 'accuracy_fresh_glyph',
        'accuracy_dev_dual', 'accuracy_real_dual', 'accuracy_fresh_dual']

def latency(rows):
    warm = sorted(r['optimizedMs'] for r in rows if r['index'] > 0)
    return dict(first_sample_ms=rows[0]['optimizedMs'], warm_median_ms=statistics.median(warm),
                warm_p95_ms=warm[int((len(warm)-1)*.95)], warm_max_ms=max(warm),
                warm_over_300ms=sum(v > 300 for v in warm), warm_samples=len(warm),
                all_over_300ms=sum(r['optimizedMs'] > 300 for r in rows))

if __name__ == '__main__':
    loaded = {name: read_run(name) for name in RUNS}
    comparisons = {}
    for name, baseline, glyph, dual in [
        ('development', 'development_ppocr', 'accuracy_dev_glyph', 'accuracy_dev_dual'),
        ('real', 'real_ppocr', 'accuracy_real_glyph', 'accuracy_real_dual'),
        ('fresh', 'accuracy_fresh_standard', 'accuracy_fresh_glyph', 'accuracy_fresh_dual')]:
        comparisons[name] = dict(glyph=compare(loaded[baseline][1], loaded[glyph][1]),
                                 dual=compare(loaded[baseline][1], loaded[dual][1]))
    report = dict(scope='Independent OCR; Android 17 x86_64 emulator only, not physical-phone or end-to-end screen-capture acceptance.',
        target='Accuracy first, 300ms recognition target. Cold load and warm outliers retained separately.',
        policy=json.loads((ROOT/'accuracy-protocol.json').read_text(encoding='utf-8')),
        results={name:dict(metrics=data[0],latency=latency(data[1])) for name,data in loaded.items()},
        comparisons=comparisons,
        caveats=['Single-glyph decoder is valid for a selected single Han character, not arbitrary text crops.',
                 'Candidate recall is not top1 accuracy or automatic-query precision.',
                 'Both model dictionaries still lack some app characters; no model training was performed.',
                 'Dual review adds the v6 model (~21 MB) and its loaded runtime memory.',
                 '300ms on physical phones and cold first query is not guaranteed.',
                 'Development, real and old holdout are reused. Fresh synthetic labels were disjoint and policy frozen before inspecting their results.'],
        production='No main-app model switch, main-app build, release, or documentation update.')
    report['rejected_experiment'] = dict(name='single-label probability bound pruning',
        complete=False, reason='Partial warm recognition around 473ms median and 532ms p95; exceeded target and slower than contiguous recurrence. Stopped and reverted. Excluded from acceptance metrics.')
    path = ROOT/'accuracy-comparison.json'
    path.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    files = [path, ROOT/'accuracy-protocol.json']
    files += [ROOT/name for name in ('development-cases.json','real-cases.json','holdout-cases.json','accuracy-cases.json')]
    for name in RUNS:
        files += [ROOT/f'{name}.{suffix}' for suffix in ('jsonl','done.json','summary.json')]
    files += list((ROOT/'screenshots').glob('*.jpg'))
    files += [p for p in Path('tool/ocr-benchmark').rglob('*') if p.is_file() and
              not any(part.startswith('.') or part=='__pycache__' for part in p.parts)]
    manifest={str(p).replace('\\','/'):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    manifest_path=ROOT/'accuracy-sha256.json'
    manifest_path.write_text(json.dumps(manifest,indent=2),encoding='utf-8');files.append(manifest_path)
    destination=ROOT/'ocr-accuracy-first-20261025.zip'
    with zipfile.ZipFile(destination,'x',zipfile.ZIP_DEFLATED) as archive:
        for item in files: archive.write(item,str(item).replace('\\','/'))
    with zipfile.ZipFile(destination) as archive:
        assert archive.testzip() is None
        assert not any(n.lower().endswith(('.apk','.aar','.ttf','.ttc','.onnx')) for n in archive.namelist())
    print(json.dumps({n:dict(top1=d[0]['optimized_top1_correct'],recall=d[0]['candidate_recall'],
        auto_wrong=d[0]['automatic_wrong'],**latency(d[1])) for n,d in loaded.items()},indent=2))
    print('Verified package',destination,destination.stat().st_size,hashlib.sha256(destination.read_bytes()).hexdigest())
