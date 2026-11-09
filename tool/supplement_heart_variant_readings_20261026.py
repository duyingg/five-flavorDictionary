"""Finish the four Heart Sutra gaps after checking 罣礙 against two dictionaries."""
import json

from expand_classic_readings_20261026 import OUT, CONTEXT, RUNTIME_MAP


def main():
    additions = json.loads((OUT / '新增读音及证据.json').read_text(encoding='utf-8'))
    gaps = json.loads((OUT / '仍缺证据字位.json').read_text(encoding='utf-8'))
    passages = json.loads((CONTEXT.parent / 'culture_passages/classic-xinjing.json').read_text(encoding='utf-8'))
    found, remaining, lines = [], [], set()
    sources = ['https://dict.revised.moe.edu.tw/dictView.jsp?ID=71940&la=1&powerMode=0',
               'https://glossaries.dila.edu.tw/search?commit=Search&locale=zh-TW&term=%E7%BD%A3%E7%A4%99&utf8=%E2%9C%93',
               'https://www.kba-tx.org/sutras3']
    for row in gaps:
        if row['id'] != 'classic-xinjing':
            remaining.append(row); continue
        assert row['character'] in {'罣', '礙', '無'}
        reading = {'罣': 'guà', '礙': 'ài', '無': 'wú'}[row['character']]
        text = ''.join(c for c in passages[row['passage'] - 1]['original'] if 0x3400 <= ord(c) <= 0x9fff or 0x20000 <= ord(c) <= 0x323af)
        row.update({'reading': reading, 'ruleText': text, 'ruleOffset': row['characterOffset'] - 1,
                    'sources': {reading: sources},
                    'basis': 'MOE and DILA explicitly give 罣礙 guà ài; publisher line 心无挂碍、无挂碍故 supplies wú. Graphic form is checked, not a guessed reading.'})
        row.pop('dictionaryCandidates', None)
        found.append(row)
        for variant in {text, text.translate(RUNTIME_MAP)}:
            lines.add(variant + '\t' + str(row['ruleOffset']) + '\t' + reading)
    assert len(found) == 4, 'Already applied or gap set changed'
    with CONTEXT.open('a', encoding='utf-8') as f:
        f.write('\n'.join(sorted(lines)) + '\n')
    additions.extend(found)
    for name, value in [('新增读音及证据.json', additions), ('仍缺证据字位.json', remaining), ('心经异体字定点查证.json', found)]:
        (OUT / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    stats = json.loads((OUT / '覆盖统计.json').read_text(encoding='utf-8'))
    next(r for r in stats if r['id'] == 'classic-xinjing')['newSourceConfirmedPositions'] += 4
    (OUT / '覆盖统计.json').write_text(json.dumps(stats, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('Added four source-checked positions for 罣礙 variant context')


if __name__ == '__main__':
    main()
