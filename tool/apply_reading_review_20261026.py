"""Apply the user's edited review sheet without changing application logic."""
import collections
import json
import zipfile
from pathlib import Path

from audit_classic_pinyin import ASSETS, PINYIN_FILES, conversion_map, is_han

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs/注音人工校对_2026-10-26'


def main():
    sheet = (OUT / '争议项待校对.md').read_text(encoding='utf-8')
    rows = []
    for line in sheet.splitlines():
        cells = [x.strip() for x in line.strip('|').split('|')]
        if len(cells) == 7 and cells[0].isdigit():
            rows.append(cells)
    records = json.loads((OUT / '争议项.json').read_text(encoding='utf-8'))
    assert len(rows) == len(records) == 25
    mapping = conversion_map()
    files = {p: p.read_text(encoding='utf-8').splitlines() for p in PINYIN_FILES}
    context_path = ASSETS / 'tongjia_context_pinyin.tsv'
    contexts = context_path.read_text(encoding='utf-8').splitlines()
    patterns = collections.defaultdict(list)
    seen = set()
    for p, lines in files.items():
        for index, line in enumerate(lines):
            text, value = line.split('\t', 1)
            key = text.translate(mapping)
            if key in seen:
                continue
            seen.add(key)
            patterns[key[0]].append((key, p, index))
    for values in patterns.values():
        values.sort(key=lambda x: -len(x[0]))
    changes, decisions = [], []
    for cells, record in zip(rows, records):
        assert int(cells[0]) == len(decisions) + 1
        choice = cells[6] if cells[6] not in {'', '待填写'} else cells[3]
        decisions.append({'number': int(cells[0]), 'id': record['id'],
                          'passage': record['passage'], 'characterOffset': record['characterOffset'],
                          'reviewedReading': choice, 'mode': 'explicit' if cells[6] not in {'', '待填写'} else 'keep_current'})
        if not choice or choice == record['current']:
            continue
        assert choice in record['candidates'], (cells[0], choice)
        passages = json.loads((ASSETS / 'culture_passages' / (record['id'] + '.json')).read_text(encoding='utf-8'))
        text = ''.join(c for c in passages[record['passage'] - 1]['original'] if is_han(c))
        target = record['characterOffset'] - 1
        assert text[target] == record['character']
        key = text.translate(mapping)
        at, selected = 0, None
        while at < len(key):
            match = next((x for x in patterns.get(key[at], []) if key.startswith(x[0], at)), None)
            if match:
                if at <= target < at + len(match[0]):
                    selected = (*match, target - at)
                    break
                at += len(match[0])
            else:
                at += 1
        if selected:
            _, path, index, offset = selected
            original, value = files[path][index].split('\t', 1)
            values = value.split()
            before = values[offset]
            values[offset] = choice
            files[path][index] = original + '\t' + ' '.join(values)
            changes.append({'number': int(cells[0]), 'file': path.name, 'line': index + 1,
                            'rowCharacterOffset': offset + 1, 'before': before, 'after': choice})
        else:
            # Existing context-rule asset can express a user adjudication without
            # inventing pinyin for the surrounding characters.
            contexts.append(text + '\t' + str(target) + '\t' + choice)
            changes.append({'number': int(cells[0]), 'file': context_path.name,
                            'context': text, 'offset': target, 'after': choice})
    backup = ROOT / 'output/culture_pinyin_review_20261026/before_review.zip'
    assert not backup.exists(), 'Review already applied; inspect report before repeating'
    backup.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(backup, 'w', zipfile.ZIP_DEFLATED) as z:
        for path in [*PINYIN_FILES, context_path, OUT / '争议项待校对.md', OUT / '争议项.json']:
            z.write(path, path.relative_to(ROOT).as_posix())
    for path, lines in files.items():
        if lines != path.read_text(encoding='utf-8').splitlines():
            path.write_text('\n'.join(lines) + '\n', encoding='utf-8')
    if contexts != context_path.read_text(encoding='utf-8').splitlines():
        context_path.write_text('\n'.join(contexts) + '\n', encoding='utf-8')
    (OUT / '用户校对落实记录.json').write_text(json.dumps({'decisions': decisions, 'changes': changes}, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(changes, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
