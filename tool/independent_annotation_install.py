"""Shared data installer for independently authored translation/annotation drafts."""
import json
import shutil
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def write_text(path, text):
    # Windows can briefly deny writes while another reader scans a resource.
    for attempt in range(10):
        try:
            path.write_text(text, encoding='utf-8')
            return
        except OSError as error:
            if error.errno not in (13, 22) or attempt == 9:
                raise
            time.sleep(0.1 * (attempt + 1))


def install_partial(book_id, label, start, entries):
    path = ROOT / f'assets/data/culture_passages/{book_id}.json'
    catalog_path = ROOT / 'assets/data/culture_items_v2.json'
    passages = json.loads(path.read_text(encoding='utf-8'))
    assert entries and 0 <= start < start + len(entries) <= len(passages)
    catalog = json.loads(catalog_path.read_text(encoding='utf-8'))
    item = next(item for item in catalog if item['id'] == book_id)
    backup = ROOT / f'output/independent_classic_annotations_20261026/{book_id}'
    docs = ROOT / 'docs/独立译注_2026-10-26'
    records_path = docs / f'{label}逐段译注与审校记录.json'
    if not backup.exists():
        assert not item.get('notes'), 'Inspect existing notes before replacing.'
        assert not records_path.exists()
        backup.mkdir(parents=True)
        shutil.copyfile(path, backup / path.name)
        shutil.copyfile(catalog_path, backup / catalog_path.name)
    records = json.loads(records_path.read_text(encoding='utf-8')) if records_path.exists() else []
    existing = {x['passageIndex'] for x in records}
    for i, (translation, note) in enumerate(entries, start):
        assert i not in existing and translation.strip() and note.strip(), i
        p = passages[i]
        assert p.get('translationSourceId') != 'project-ai-independent-20261026', i
        p['translation'] = translation
        p['translationSourceId'] = 'project-ai-independent-20261026'
        p.pop('translationPreviousPassage', None)
        records.append(dict(bookId=book_id, passageIndex=i, original=p['original'], translation=translation,
                            notes=note, status='AI独立撰写，待人工审校', commercialReferences=[]))
    records.sort(key=lambda x: x['passageIndex'])
    passages_text = json.dumps(passages, ensure_ascii=False, indent=2) + '\n'
    write_text(path, passages_text)
    write_text(records_path, json.dumps(records, ensure_ascii=False, indent=2) + '\n')
    if start == 0:
        item['translation'] = passages[0]['translation']
    remaining = len(passages) - len(records)
    item['translationSourceId'] = f'project-ai-independent-20261026（{len(records)}段独立稿；其余{remaining}段未完成替换，旧译来源仍为NiuTrans/Classical-Modern；独立稿待人工审校）'
    item['notes'] = f'AI独立译注（2026-10-26），待人工审校。当前仅覆盖下列{len(records)}段，尚有{remaining}段未完成；依据原文撰写，未以商业译注为参考。\n\n' + '\n\n'.join(
        f'第{x["passageIndex"] + 1}段｜{x["original"]}\n{x["notes"]}' for x in records)
    write_text(catalog_path, json.dumps(catalog, ensure_ascii=False, indent=2) + '\n')
    if remaining == 0:
        write_text(docs / f'{label}全篇译注与审校记录.json', records_path.read_text(encoding='utf-8'))
    print(f'{label}: installed {len(entries)}, total independent draft {len(records)}/{len(passages)}.')


def install(book_id, label, entries):
    path = ROOT / f'assets/data/culture_passages/{book_id}.json'
    catalog_path = ROOT / 'assets/data/culture_items_v2.json'
    passages = json.loads(path.read_text(encoding='utf-8'))
    assert len(entries) == len(passages), (len(entries), len(passages))
    backup = ROOT / f'output/independent_classic_annotations_20261026/{book_id}'
    assert not backup.exists(), 'Already installed.'
    catalog = json.loads(catalog_path.read_text(encoding='utf-8'))
    item = next(item for item in catalog if item['id'] == book_id)
    assert not item.get('notes'), 'Preserve and inspect previous notes before replacing.'
    backup.mkdir(parents=True)
    shutil.copyfile(path, backup / path.name)
    shutil.copyfile(catalog_path, backup / catalog_path.name)
    records = []
    for i, (p, (translation, note)) in enumerate(zip(passages, entries)):
        assert translation.strip() and note.strip()
        p['translation'] = translation
        p['translationSourceId'] = 'project-ai-independent-20261026'
        p.pop('translationPreviousPassage', None)
        records.append(dict(bookId=book_id, passageIndex=i, original=p['original'], translation=translation,
                            notes=note, status='AI独立撰写，待人工审校', commercialReferences=[]))
    path.write_text(json.dumps(passages, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    docs = ROOT / 'docs/独立译注_2026-10-26'
    (docs / f'{label}全篇译注与审校记录.json').write_text(json.dumps(records, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    item['translation'] = passages[0]['translation']
    item['translationSourceId'] = f'project-ai-independent-20261026（{len(passages)}段独立译注，待人工审校）'
    item['summary'] = f'收录《{label}》原文、AI独立白话译文与逐段注释；独立译注待人工审校。'
    item['notes'] = 'AI独立译注（2026-10-26），待人工审校。依据现用原文撰写，未以商业译注为参考；历史语境、疑字和解释选择随段注明。\n\n' + '\n\n'.join(
        f'第{x["passageIndex"] + 1}段｜{x["original"]}\n{x["notes"]}' for x in records)
    catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'{label}: installed {len(entries)} independent draft translations and notes.')
