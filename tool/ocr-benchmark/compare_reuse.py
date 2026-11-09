"""Measure warmed response latency and verify the memory/preprocessing refactor preserves decisions."""
import hashlib
import json
from pathlib import Path
import statistics
import zipfile
from compare_round2 import compare, read_run

ROOT = Path('output/ocr-benchmark')
PAIRS = [('accuracy_dev_dual', 'reuse_dev'), ('accuracy_real_dual', 'reuse_real'),
         ('accuracy_fresh_dual', 'reuse_fresh')]

def response_latency(values):
    values = sorted(values)
    return dict(samples=len(values), median_ms=statistics.median(values),
                p95_ms=values[int((len(values)-1)*.95)], maximum_ms=max(values),
                over_300ms=sum(v>300 for v in values))

if __name__ == '__main__':
    report = dict(scope='Standalone Android 17 x86_64 emulator; no physical-device latency guarantee.',
        changes=['One shared image preprocessing pass for both models.',
                 'Reuse each model output FloatArray and CTC workspace on its serialized worker.',
                 'Three explicit dummy warmup inferences; startup cost is reported separately.'],
        unchanged=['Model weights, full 320-wide inputs, exact single-character CTC recurrence, fusion rule and auto-query gate.'],
        caveat='Previously tested datasets are reused for equivalence and latency regression; this is not new unseen accuracy validation.',
        comparisons={})
    files = []
    all_new = []
    for before_name, after_name in PAIRS:
        before_summary, before = read_run(before_name)
        after_summary, after = read_run(after_name)
        pairing = compare(before, after)
        same_candidates = all([v['text'] for v in a['optimized']] == [v['text'] for v in b['optimized']]
                              for a,b in zip(before,after))
        same_auto = all(a['automatic'] == b['automatic'] for a,b in zip(before,after))
        delta = max((abs(x['confidence']-y['confidence']) for a,b in zip(before,after)
                    for x,y in zip(a['optimized'],b['optimized'])), default=0)
        assert same_candidates and same_auto, 'Candidate ordering or query policy changed'
        assert delta < 1e-5, 'Unexpected confidence drift'
        done = json.loads((ROOT/f'{after_name}.done.json').read_text(encoding='utf-8'))
        report['comparisons'][after_name] = dict(pairing=pairing, same_candidates=same_candidates,
            same_automatic=same_auto,max_confidence_delta=delta, metrics=after_summary,
            old_warm_latency=response_latency([r['optimizedMs'] for r in before if r['index']>0]),
            new_response_latency=response_latency([r['optimizedMs'] for r in after]),
            warmup_ms=done['warmupMs'],first_response_ms=after[0]['optimizedMs'])
        all_new.extend(after)
        for run in (before_name,after_name):
            files += [ROOT/f'{run}.{suffix}' for suffix in ('jsonl','done.json','summary.json')]
    report['combined'] = dict(response_latency=response_latency([r['optimizedMs'] for r in all_new]),
        top1_correct=sum(bool(r['optimized']) and r['optimized'][0]['text']==r['expected'] for r in all_new),
        automatic_queries=sum(r['automatic'] is not None for r in all_new),
        automatic_wrong=sum(r['automatic'] is not None and r['automatic']!=r['expected'] for r in all_new))
    output=ROOT/'reuse-comparison.json'
    output.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    files += [output] + [ROOT/name for name in ('accuracy-protocol.json','development-cases.json','real-cases.json','accuracy-cases.json')]
    files += list((ROOT/'screenshots').glob('*.jpg'))
    files += [p for p in Path('tool/ocr-benchmark').rglob('*') if p.is_file() and
              not any(part.startswith('.') or part=='__pycache__' for part in p.parts)]
    files += list(Path('android/app/src/main/kotlin/com/duyingg/fiveflavordictionary/ocr').glob('*.kt'))
    hashes={str(p).replace('\\','/'):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    manifest=ROOT/'reuse-sha256.json';manifest.write_text(json.dumps(hashes,indent=2),encoding='utf-8');files.append(manifest)
    destination=ROOT/'ocr-reuse-warmup-20261025.zip'
    with zipfile.ZipFile(destination,'x',zipfile.ZIP_DEFLATED) as archive:
        for path in files:archive.write(path,str(path).replace('\\','/'))
    with zipfile.ZipFile(destination) as archive:
        assert archive.testzip() is None
        assert not any(n.lower().endswith(('.apk','.aar','.ttf','.ttc','.onnx')) for n in archive.namelist())
    print(json.dumps(report,ensure_ascii=False,indent=2))
    print('Verified package',destination,destination.stat().st_size,hashlib.sha256(destination.read_bytes()).hexdigest())
