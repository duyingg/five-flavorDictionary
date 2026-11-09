"""Publish drafts with the reader's existing numbered-note/headword syntax."""
import json
import re
import shutil
from independent_annotation_install import ROOT, write_text


def anchor_for(original, corpus):
    # The existing reader indexes each headword's first occurrence. Only use
    # globally unique literal runs, never assign repeated fragments to row 1.
    runs = re.findall(r'[\u3400-\u9fff]+', original)
    for width in range(8, 1, -1):
        for run in runs:
            for start in range(len(run) - width + 1):
                candidate = run[start:start + width]
                if corpus.count(candidate) == 1:
                    return candidate
    return ''


def main():
    path = ROOT / 'assets/data/culture_items_v2.json'
    catalog = json.loads(path.read_text(encoding='utf-8'))
    docs = ROOT / 'docs/独立译注_2026-10-26'
    backup = ROOT / 'output/independent_classic_annotations_20261026/before_note_format.json'
    if not backup.exists():
        shutil.copyfile(path, backup)
    results = []
    for item in catalog:
        if not item.get('passagesAsset'):
            continue
        records = json.loads((docs / f'{item["title"]}全篇译注与审校记录.json').read_text(encoding='utf-8'))
        corpus = '\n'.join(record['original'] for record in records)
        lines = []
        anchors = []
        for index, record in enumerate(records):
            assert record['passageIndex'] == index
            headword = anchor_for(record['original'], corpus)
            header = f'“{headword}”：' if headword else ''
            original = record['original'].replace('\r', ' ').replace('\n', ' ')
            note = record['notes'].replace('\r', ' ').replace('\n', ' ')
            provenance = '【AI独立译注，待人工审校；未参考商业今译】' if index == 0 else ''
            lines.append(f'({index + 1}) {header}第{index + 1}段｜{original} {provenance}{note}')
            if headword:
                assert headword in record['original'] and corpus.count(headword) == 1
                anchors.append(dict(passageIndex=index, literal=headword))
        item['notes'] = '\n'.join(lines)
        assert len(item['notes'].splitlines()) == len(records)
        results.append(dict(bookId=item['id'], title=item['title'], numberedNotes=len(records),
                            uniqueLiteralAnchors=len(anchors), anchors=anchors))
    assert sum(x['numberedNotes'] for x in results) == 3658
    write_text(path, json.dumps(catalog, ensure_ascii=False, indent=2) + '\n')
    write_text(docs / '现有阅读器注释格式与原文锚点核验.json', json.dumps(dict(
        scope='仅调整资源notes编号和词条格式；程序逻辑不改。每行一个编号条目，使用现有_readingNotes支持的(数字)和“词条”：格式。重复原文短句不强设锚点。',
        totalNumberedNotes=3658, totalUniqueLiteralAnchors=sum(x['uniqueLiteralAnchors'] for x in results),
        books=results), ensure_ascii=False, indent=2) + '\n')
    print(f'Published 3658 separate notes; unique literal anchors={sum(x["uniqueLiteralAnchors"] for x in results)}.')


if __name__ == '__main__':
    main()
