"""Summarize exact top-1 accuracy separately from candidate recall and auto-query precision."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import statistics

def percentile(values, fraction):
    values = sorted(values)
    return values[min(len(values)-1, int((len(values)-1)*fraction))] if values else None

def median(values):
    return statistics.median(values) if values else None

def summarize(rows):
    count = len(rows)
    if not count:
        return {}
    raw_correct = optimized_correct = recall = automatic = auto_correct = enhanced = 0
    for row in rows:
        expected = row['expected']
        raw = row.get('raw', [])
        optimized = row.get('optimized', [])
        raw_correct += bool(raw and raw[0]['text'] == expected)
        optimized_correct += bool(optimized and optimized[0]['text'] == expected)
        recall += any(value['text'] == expected for value in optimized)
        automatic += row.get('automatic') is not None
        auto_correct += row.get('automatic') == expected
        enhanced += bool(row.get('enhanced'))
    return dict(samples=count, characters=len({r['expected'] for r in rows}),
        harness_errors=sum('optimized' not in r or 'raw' not in r for r in rows),
        inference_errors=sum(bool(r.get('error')) or bool(r.get('rawError')) for r in rows),
        font_fallbacks=sum(r.get('font') != 'device-default' and any('/system/' in f for f in r.get('renderedFonts', [])) for r in rows),
        raw_top1_correct=raw_correct, raw_top1_accuracy=raw_correct/count,
        optimized_top1_correct=optimized_correct, optimized_top1_accuracy=optimized_correct/count,
        candidate_recall=recall/count, automatic_queries=automatic,
        automatic_correct=auto_correct, automatic_wrong=automatic-auto_correct,
        automatic_precision=auto_correct/automatic if automatic else None,
        automatic_coverage=automatic/count, enhanced_passes=enhanced,
        raw_median_ms=median([r['rawMs'] for r in rows if r.get('index', 0)>0 and 'rawMs' in r]),
        optimized_median_ms=median([r['optimizedMs'] for r in rows if r.get('index', 0)>0 and 'optimizedMs' in r]),
        optimized_p95_ms=percentile([r['optimizedMs'] for r in rows if r.get('index', 0)>0 and 'optimizedMs' in r], .95))

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('input', type=Path)
    args = parser.parse_args()
    rows = [json.loads(line) for line in args.input.read_text(encoding='utf-8-sig').splitlines() if line.strip()]
    result = dict(overall=summarize(rows), by_font={}, by_style={}, regressions=[], improvements=[], automatic_errors=[])
    done_file = args.input.with_suffix('.done.json')
    result['complete'] = done_file.is_file() and json.loads(done_file.read_text(encoding='utf-8'))['samples'] == len(rows)
    result['valid_run'] = result['complete'] and result['overall']['harness_errors'] == 0
    for field in ('font', 'style'):
        groups = defaultdict(list)
        for row in rows:
            groups[row[field]].append(row)
        result['by_'+field] = {key:summarize(values) for key, values in groups.items()}
    for row in rows:
        expected = row['expected']
        raw = row.get('raw', [])
        optimized = row.get('optimized', [])
        raw_correct = bool(raw and raw[0]['text'] == expected)
        optimized_correct = bool(optimized and optimized[0]['text'] == expected)
        if raw_correct and not optimized_correct:
            result['regressions'].append(row)
        if optimized_correct and not raw_correct:
            result['improvements'].append(row)
        if row.get('automatic') is not None and row['automatic'] != expected:
            result['automatic_errors'].append(row)
    destination = args.input.with_suffix('.summary.json')
    destination.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
    print(json.dumps({key:value for key,value in result.items() if key not in ('regressions','improvements','automatic_errors')}, ensure_ascii=False, indent=2))
    print('regressions', len(result['regressions']), 'improvements', len(result['improvements']), 'automatic_errors',len(result['automatic_errors']))
