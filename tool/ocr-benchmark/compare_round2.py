"""Compare complete standalone runs without replacing first-round evidence."""
import hashlib
import json
from pathlib import Path
import zipfile

ROOT = Path('output/ocr-benchmark')
RUNS = ['dev_v5w64', 'dev_v6w320', 'dev_v6w96', 'real_v6w96',
        'dev_v6adaptive', 'real_v6adaptive', 'holdout_v5w320', 'holdout_v6adaptive', 'real_ppocr',
        'dev_v5adaptive160', 'real_v5adaptive160', 'holdout_v5adaptive160', 'development_ppocr']

def read_run(name):
    summary = json.loads((ROOT / f'{name}.summary.json').read_text(encoding='utf-8'))
    assert summary['valid_run'] and summary['complete'], name
    assert summary['overall']['inference_errors'] == 0, name
    rows = [json.loads(line) for line in (ROOT / f'{name}.jsonl').read_text(encoding='utf-8').splitlines()]
    return summary['overall'], rows

def compare(left, right):
    keys = ('expected', 'font', 'style', 'size', 'background', 'foreground', 'padding', 'image', 'crop')
    assert len(left) == len(right)
    assert all(all(a.get(k) == b.get(k) for k in keys) for a, b in zip(left, right))
    return dict(samples=len(left), same_labels_and_conditions=True,
                identical_baseline_outputs=sum(a['raw'] == b['raw'] for a, b in zip(left, right)),
                improved=sum(bool(b['optimized']) and b['optimized'][0]['text'] == b['expected'] and
                             (not a['optimized'] or a['optimized'][0]['text'] != a['expected'])
                             for a, b in zip(left, right)),
                regressed=sum(bool(a['optimized']) and a['optimized'][0]['text'] == a['expected'] and
                              (not b['optimized'] or b['optimized'][0]['text'] != b['expected'])
                              for a, b in zip(left, right)))

if __name__ == '__main__':
    loaded = {name: read_run(name) for name in RUNS}
    result = dict(scope='Standalone OCR on Android 17 x86_64 emulator, not physical-device acceptance.',
        timing='Recognition including preprocessing; excludes screen capture consent and crop selection. Warm medians omit sample zero.',
        selection='Development and real screenshots reused for comparison. New holdout has 24 disjoint synthetic labels, 9 fonts, 2 sizes; it was subsequently reused for the conservative v5 follow-up and is not unseen validation of that follow-up.',
        results={name: data[0] for name, data in loaded.items()}, comparisons={
            'v6_width': compare(loaded['dev_v6w320'][1], loaded['dev_v6w96'][1]),
            'v6_wide_to_adaptive': compare(loaded['dev_v6w320'][1], loaded['dev_v6adaptive'][1]),
            'real_v5_to_v6': compare(loaded['real_ppocr'][1], loaded['real_v6adaptive'][1]),
            'v5_only_development': compare(loaded['development_ppocr'][1], loaded['dev_v5adaptive160'][1]),
            'v5_only_real': compare(loaded['real_ppocr'][1], loaded['real_v5adaptive160'][1]),
            'v5_only_holdout': compare(loaded['holdout_v5w320'][1], loaded['holdout_v5adaptive160'][1]),
            'holdout_v5_to_v6': compare(loaded['holdout_v5w320'][1], loaded['holdout_v6adaptive'][1])},
        integration='Candidate model is confined to the standalone benchmark. Main app has not been switched.',
        limitations=['Small synthetic label sample is not whole-dictionary accuracy.',
                    'Some test fonts may fall back to system glyphs; counts remain in results.',
                    'Both models lack output label U+9F98; a newer model does not expand app label coverage.',
                    'The full ONNX runtime and model require a separate production size/compatibility decision.'])
    no_regressions = all(result['comparisons'][key]['regressed'] == 0 for key in
                         ('v5_only_development', 'v5_only_real', 'v5_only_holdout'))
    result['decision'] = dict(v6_universal_replacement=False,
        preferred_trial='ppocrv5 width160 adaptive-to320, auto threshold0.95' if no_regressions else 'retain ppocrv5 width320',
        all_reused_regression_sets_have_no_new_top1_errors=no_regressions,
        caveat='Regression comparison supports this trial only. This is not unseen whole-dictionary or physical-phone validation.')
    path = ROOT / 'round2-comparison.json'
    path.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
    files = [path] + [ROOT / name for name in ('round2-protocol.json', 'round2-models.json', 'round2-environment.json',
        'runtime-size-audit.json', 'round2-real-regressions.json', 'holdout-cases.json', 'development-cases.json', 'real-cases.json')]
    for run in RUNS:
        files.extend(ROOT / f'{run}.{ext}' for ext in ('jsonl', 'done.json', 'summary.json'))
    files += list((ROOT / 'screenshots').glob('*.jpg'))
    files += [p for p in Path('tool/ocr-benchmark').rglob('*') if p.is_file()
              and not any(part.startswith('.') or part == '__pycache__' for part in p.parts)]
    manifest = {str(p).replace('\\', '/'): hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
    manifest_path = ROOT / 'round2-sha256.json'
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    files.append(manifest_path)
    destination = ROOT / 'ocr-test-results-round2-20261025.zip'
    with zipfile.ZipFile(destination, 'x', zipfile.ZIP_DEFLATED) as archive:
        for item in files:
            archive.write(item, str(item).replace('\\', '/'))
    with zipfile.ZipFile(destination) as archive:
        assert archive.testzip() is None
        assert not any(n.lower().endswith(('.apk', '.aar', '.ttf', '.ttc', '.onnx')) for n in archive.namelist())
    print(json.dumps(result['results'], indent=2))
    print('Verified evidence:', destination, destination.stat().st_size, hashlib.sha256(destination.read_bytes()).hexdigest())
