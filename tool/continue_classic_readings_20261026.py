"""Add dictionary-proven single-reading evidence; never infer polyphonic readings."""
import collections
import json
import zipfile

from expand_classic_readings_20261026 import ASSETS, CONTEXT, ROOT, RUNTIME_MAP

OUT = ROOT / 'docs/读音续补与译文资源_2026-10-26'
BACKUP = ROOT / 'output/culture_pinyin_continuation_20261026/before_supplement.zip'


def main():
    assert not BACKUP.exists(), 'Already applied; preserve the review snapshot'
    evidence = json.loads((OUT / '本轮完整字书证据.json').read_text(encoding='utf-8'))
    inventory = json.loads((ASSETS / 'pinyin_readings.json').read_text(encoding='utf-8'))
    facts = {}
    for row in evidence:
        options = inventory.get(row['character'], [])
        if row.get('pinyin') and len(options) == 1 and row['pinyin'] == options[0]:
            facts[row['character']] = row
    gaps = json.loads((ROOT / 'docs/注音扩展检索_2026-10-26/仍缺证据字位.json').read_text(encoding='utf-8'))
    additions, remaining, lines = [], [], set()
    for row in gaps:
        if row['character'] not in facts:
            remaining.append(row); continue
        fact = facts[row['character']]
        passages = json.loads((ASSETS / 'culture_passages' / (row['id'] + '.json')).read_text(encoding='utf-8'))
        text = ''.join(c for c in passages[row['passage'] - 1]['original'] if 0x3400 <= ord(c) <= 0x9fff or 0x20000 <= ord(c) <= 0x323af)
        assert text[row['characterOffset'] - 1] == fact['character']
        row.update({'reading': fact['pinyin'], 'ruleText': text, 'ruleOffset': row['characterOffset'] - 1,
                    'sources': {fact['pinyin']: [fact['url']]},
                    'evidenceType': 'dictionary_verified_single_reading_not_full_sentence_annotation'})
        row.pop('dictionaryCandidates', None)
        additions.append(row)
        for variant in {text, text.translate(RUNTIME_MAP)}:
            lines.add(variant + '\t' + str(row['ruleOffset']) + '\t' + fact['pinyin'])
    BACKUP.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(BACKUP, 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(CONTEXT, CONTEXT.relative_to(ROOT).as_posix())
    with CONTEXT.open('a', encoding='utf-8') as f:
        f.write('\n'.join(sorted(lines)) + '\n')
    for name, value in [('新增读音及证据.json', additions), ('仍缺证据字位.json', remaining)]:
        (OUT / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    summary = {'evidenceCharactersQueried': len(evidence), 'singleReadingsAccepted': len(facts),
               'supplementedPositions': len(additions), 'remainingPositions': len(remaining),
               'books': dict(collections.Counter(r['book'] for r in additions))}
    (OUT / '补音统计.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(summary, ensure_ascii=False))


if __name__ == '__main__':
    main()
