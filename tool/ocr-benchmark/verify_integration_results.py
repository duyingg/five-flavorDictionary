"""Verify selected production-source regression evidence and package it without binaries."""
import hashlib
import json
from pathlib import Path
import statistics
import zipfile

ROOT = Path('output/ocr-benchmark')
SOURCE = Path('android/app/src/main/kotlin/com/duyingg/fiveflavordictionary')
RUNS = ['selected_validation_20261026', 'arena_off_real_20261026', 'selected_fresh_20261026']


def read(name):
    rows = [json.loads(line) for line in (ROOT / f'{name}.jsonl').read_text(encoding='utf-8-sig').splitlines()]
    summary = json.loads((ROOT / f'{name}.summary.json').read_text(encoding='utf-8-sig'))
    assert summary['valid_run'] and summary['complete']
    assert summary['overall']['inference_errors'] == summary['overall']['harness_errors'] == 0
    return rows


def metrics(rows):
    timings = sorted(r['optimizedMs'] for r in rows)
    errors = [r for r in rows if not r['optimized'] or r['optimized'][0]['text'] != r['expected']]
    return dict(samples=len(rows), top1_correct=len(rows)-len(errors),
                top1_accuracy=(len(rows)-len(errors))/len(rows),
                candidate_hits=sum(any(v['text']==r['expected'] for v in r['optimized']) for r in rows),
                automatic_queries=sum(r['automatic'] is not None for r in rows),
                automatic_wrong=sum(r['automatic'] is not None and r['automatic']!=r['expected'] for r in rows),
                first_response_ms=rows[0]['optimizedMs'], median_ms=statistics.median(timings),
                p95_ms=timings[int((len(timings)-1)*.95)], max_ms=max(timings),
                over_300ms=[dict(index=r['index'],expected=r['expected'],ms=r['optimizedMs'])
                            for r in rows if r['optimizedMs']>300],
                failures=[dict(index=r['index'],expected=r['expected'],candidates=r['optimized'],
                               automatic=r['automatic'],font=r['font'],style=r['style']) for r in errors])


if __name__ == '__main__':
    loaded = {name: read(name) for name in RUNS}
    report = dict(scope='Production OCR sources in a standalone offline Android 17 x86_64 16KB emulator. No physical device or main APK acceptance.',
                  selection='Full width320, exact single-label CTC, v5+v6 review, 2 warmup passes, CPU arena and memory pattern disabled, private optimized graph cache.',
                  timing='Recognition includes preprocessing and both models; excludes user consent, capture, drag/resize and dictionary Flutter rendering.',
                  protocol='Existing datasets reused as regression sets, not unseen validation; font fallback samples remain in scores.',
                  results={name: metrics(rows) for name, rows in loaded.items()},
                  combined=metrics([r for rows in loaded.values() for r in rows]), equivalence={},
                  coverage=json.loads((ROOT/'app-dictionary-coverage.json').read_text(encoding='utf-8')),
                  cold_and_warm={}, memory={}, source_compile='selected-build-20261026.log',
                  remaining=['Native source type check uses fixtures for the unchanged host Activity/resource identifier; no whole-app link or runtime acceptance is implied.',
                             'Both models cannot emit 5342 of the app dictionary entries; label coverage is not measured recognition accuracy.',
                             'No automatic learning/import of other apps custom fonts. System and bundled test fonts are inference inputs, not training.',
                             'Consent and manufacturer overlay behavior still require Android 13+ physical phones.',
                             'Canonical model weights total 37865689 bytes. Optimized graph caches consume additional private disk space; no quantization or ABI removal selected.',
                             'No main APK was built, so actual main APK size and whole-app memory were not measured.'])
    fields = ['expected','font','style','size','background','foreground','padding','image','crop']
    for before, after in [('integrated_validation_20261026',RUNS[0]),
                          ('integrated_real_20261026',RUNS[1]),
                          ('integrated_fresh_20261026',RUNS[2])]:
        left, right = read(before), loaded[after]
        assert len(left)==len(right)
        assert all(all(a.get(k)==b.get(k) for k in fields) for a,b in zip(left,right))
        assert all([v['text'] for v in a['optimized']]==[v['text'] for v in b['optimized']]
                   and a['automatic']==b['automatic'] for a,b in zip(left,right))
        delta=max(abs(x['confidence']-y['confidence']) for a,b in zip(left,right)
                  for x,y in zip(a['optimized'],b['optimized']))
        assert delta<1e-5
        report['equivalence'][after]=dict(paired_samples=len(left),same_candidates_and_automatic=True,max_confidence_delta=delta)
    for name in ['cold_cached_20261026','cold_uncached_20261026','warm3_cached_20261026',
                 'cache_create_20261026','cache_reopen_20261026',*RUNS]:
        done=json.loads((ROOT/f'{name}.done.json').read_text(encoding='utf-8'))
        rows=read(name)
        report['cold_and_warm'][name]=dict(warmup_ms=done['warmupMs'],first_response_ms=rows[0]['optimizedMs'],
                                         model_loads=done['modelLoads'],
                                         warmup_passes=0 if name.startswith('cold_') else 3 if name.startswith('warm3_') else 2 if name in RUNS else 1,
                                         cpu_arena=name not in RUNS,
                                         cache_enabled=name!='cold_uncached_20261026')
    for name in ['integrated_real_20261026',*RUNS]:
        path=ROOT/f'{name}.memory.jsonl'
        report['memory'][name]=[json.loads(line) for line in path.read_text().splitlines()]
    report['interaction']=json.loads((ROOT/'integration-selected-final-20261026.json').read_text())
    assert all(c['passed'] for c in report['interaction']['checks'])
    recovered=json.loads((ROOT/'cache_recovery_20261026.done.json').read_text())
    recovery_metrics=metrics(read('cache_recovery_20261026'))
    repaired=(ROOT/'repaired-model-sha256.txt').read_text(encoding='utf-8-sig')
    expected=['5825fc7ebf84ae7a412be049820b4d86d77620f204a041697b0494669b1742c5',
              '6f327246b50388f3c176ae304bd95767ea6dc0c9ae92153ef8cbe210b3c14884']
    recovery=dict(passed=(not recovered['modelLoads'][0]['optimizedCache'] and
                         recovered['modelLoads'][1]['optimizedCache'] and
                         recovery_metrics['top1_correct']==54 and all(s in repaired for s in expected)),
                  corrupted_graph_fell_back_to_canonical=True,model_loads=recovered['modelLoads'],
                  repaired_private_copy_sha256=repaired.splitlines())
    (ROOT/'cache-recovery-20261026.json').write_text(json.dumps(recovery,indent=2),encoding='utf-8')
    report['cache_recovery']=recovery
    assert report['cache_recovery']['passed']
    report['lifecycle']=json.loads((ROOT/'cache_recovery_20261026.lifecycle.json').read_text())
    assert report['lifecycle']['passed']
    destination=ROOT/'integration-verification-20261026.json'
    destination.write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
    files=[destination,ROOT/'integration-selected-20261026.json',ROOT/'integration-selected-final-20261026.json',ROOT/'cache-recovery-20261026.json',
           ROOT/'cache_recovery_20261026.lifecycle.json',ROOT/'app-dictionary-coverage.json',
           ROOT/'selected-build-20261026.log',ROOT/'picker-magnifier-true.png',ROOT/'picker-magnifier-false.png']
    for name in set(RUNS+['integrated_validation_20261026','integrated_real_20261026','integrated_fresh_20261026',
                          'cold_cached_20261026','cold_uncached_20261026','warm3_cached_20261026',
                          'cache_create_20261026','cache_reopen_20261026','cache_recovery_20261026']):
        files += [p for p in ROOT.glob(f'{name}.*') if p.suffix in {'.json','.jsonl'}]
        files += list((ROOT/'failure-samples').glob(f'{name}_*.png'))
    files += [p for p in Path('tool/ocr-benchmark').rglob('*') if p.is_file() and
              not any(part.startswith('.') or part=='__pycache__' for part in p.parts)]
    files += list((SOURCE/'ocr').glob('*.kt')) + list(SOURCE.glob('ScreenOcr*.kt'))
    files += [SOURCE/'FloatingSearchService.kt',SOURCE/'FloatingDictionaryPanel.kt']
    files += list(Path('android/app/src/main/assets/ocr').glob('*'))
    files += [Path('android/build.gradle.kts'),Path('android/app/build.gradle.kts'),Path('android/app/src/main/AndroidManifest.xml'),
              ROOT/'runtime-alignment-20261026.json',ROOT/'native-typecheck-20261026.log',ROOT/'standalone-build-20261026.log']
    files += [Path('lib/features/floating_search')/name for name in ['floating_dictionary_app.dart',
              'floating_preferences.dart','floating_search_platform.dart','floating_settings_page.dart']]
    files=list(dict.fromkeys(files))
    manifest=ROOT/'integration-sha256-20261026.json'
    manifest.write_text(json.dumps({p.as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files},indent=2),encoding='utf-8')
    archive_path=ROOT/'ocr-integration-evidence-20261026.zip'
    with zipfile.ZipFile(archive_path,'x',zipfile.ZIP_DEFLATED) as archive:
        for path in [*files,manifest]: archive.write(path,path.as_posix())
    with zipfile.ZipFile(archive_path) as archive:
        assert archive.testzip() is None
        assert not any(p.lower().endswith(('.apk','.onnx','.aar','.ttf','.ttc')) for p in archive.namelist())
    print(json.dumps({name:{k:v for k,v in report['results'][name].items() if k!='failures'} for name in RUNS},ensure_ascii=False,indent=2))
    print('Verified evidence archive:',archive_path,archive_path.stat().st_size,hashlib.sha256(archive_path.read_bytes()).hexdigest())
