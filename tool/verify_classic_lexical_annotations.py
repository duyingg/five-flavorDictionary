"""Audit source preservation, lexical references and the live migration boundary."""
from collections import defaultdict
from datetime import datetime, timedelta, timezone
import gzip
import hashlib
import json
import re

from publish_classic_lexical_annotations import ROOT, DOCS, BASE, BACKUP, REVISED, read_json, save
from export_classic_reader_bindings import passage_notes, OUT


def sha(data):
    return hashlib.sha256(data).hexdigest()


def main():
    catalog_path = ROOT / 'assets/data/culture_items_v2.json'
    catalog = read_json(catalog_path)
    before = read_json(BACKUP / catalog_path.name)
    assert len(catalog) == len(before) == 29
    assert [x['id'] for x in before] == [x['id'] for x in catalog]
    library = read_json(BASE / 'lexicon.json')
    ids = set()
    senses = {}
    for e in library['entries']:
        assert e['entryId'] not in ids
        ids.add(e['entryId'])
        numbers = [s['senseNumber'] for s in e['senses']]
        assert len(numbers) == len(set(numbers)) and all(n > 0 for n in numbers)
        for s in e['senses']:
            assert s['senseId'] not in senses
            assert not s['commercialReferences']
            assert not re.search('本句|本段|本篇|此处|承上|本稿|收束全|现代应|不能据此', s['definition'])
            senses[s['senseId']] = e, s
    expected_index = []
    books = []
    revisions = []
    total_refs = 0
    for old, item in zip(before, catalog):
        protected = set(old) - {'notes', 'summary'}
        assert all(old[k] == item[k] for k in protected), item['id']
        if not item.get('passagesAsset'):
            assert old == item
            continue
        passages_path = ROOT / item['passagesAsset']
        passages = read_json(passages_path)
        records = read_json(DOCS / f'{item["title"]}全篇译注与审校记录.json')
        heading = ''
        for p in passages:
            heading = p.get('heading') or heading
            expected_index.append([item['id'], item['title'], heading, p['original'].strip(), p['translation'].strip()])
        ref_path = BASE / 'references' / f'{item["id"]}.json'
        revised = ref_path.exists()
        book = dict(bookId=item['id'], title=item['title'], passages=len(passages), revised=revised)
        if revised:
            refs = read_json(ref_path)
            previous_records = read_json(BACKUP / f'{item["title"]}全篇译注与审校记录.json')
            verification = read_json(REVISED / f'{item["title"]}词条注释实装核验.json')
            assert sha(passages_path.read_bytes()) == verification['originalTranslationAndPinyinAssetSha256']
            by_passage = defaultdict(list)
            reader_refs = defaultdict(list)
            ref_ids = set()
            for ref in refs:
                assert ref['referenceId'] not in ref_ids
                ref_ids.add(ref['referenceId'])
                e, sense = senses[ref['senseId']]
                assert sense.get('active', True)
                assert e['entryId'] == ref['entryId']
                assert sense['senseNumber'] == ref['senseNumber']
                i = ref['passageIndex']
                original = passages[i]['original']
                assert ref['originalSha256'] == sha(original.encode('utf-8'))
                assert ref['offsetUnit'] == 'Unicode code points; half-open interval'
                assert ref['occurrences']
                for span in ref['occurrences']:
                    assert 0 <= span['start'] < span['end'] <= len(original)
                    assert original[span['start']:span['end']] == span['surface']
                    # Suspect variants must not be promoted to globally matching forms.
                    if span['relation'] == 'textualVariant':
                        assert span['surface'] not in e['forms']
                assert sense['definition'] in item['notes']
                assert sense['definition'] in records[i]['notes']
                by_passage[i].append(ref['referenceId'])
                reader_refs[i].append(ref)
            reader_rows = read_json(OUT / f'{item["id"]}.json')
            textual = {r['passageIndex']: r['notes'] for r in
                       read_json(BASE / 'textual_notes' / f'{item["id"]}.json')}
            assert len(reader_rows) == len(passages)
            entry_map = {e['entryId']: e for e in library['entries']}
            sense_map = {sid: pair[1] for sid, pair in senses.items()}
            for i, passage in enumerate(passages):
                expected = passage_notes(passage['original'], reader_refs[i], entry_map, sense_map, textual.get(i, []))
                assert reader_rows[i] == dict(original=passage['original'], annotations=expected), (item['id'], i, 'stale reader binding')
                assert {n['referenceId'] for n in expected if n.get('senseId')} == set(by_passage[i]), (item['id'], i, 'selected sense missing from reader')
            assert set(by_passage) == set(range(len(passages)))
            for i, (a, b) in enumerate(zip(previous_records, records)):
                for k in set(a) - {'notes'}:
                    assert a[k] == b[k], (item['id'], i, k)
                assert b['annotationFormat'] == 'neutral-lexical-senses-v1'
                assert b['original'] == passages[i]['original']
                assert b['translation'] == passages[i]['translation']
                assert b['lexicalReferenceIds'] == by_passage[i]
            lines = item['notes'].splitlines()
            assert all(line.startswith(f'({i}) ') for i, line in enumerate(lines, 1))
            assert all('｜' not in line for line in lines)
            total_refs += len(refs)
            book.update(headwords=verification['headwords'], selectedSenses=verification['selectedSenses'], references=len(refs))
            revisions.append(book)
        else:
            assert old == item
        books.append(book)
    assert json.loads(gzip.decompress((ROOT / 'assets/data/classical_lookup_index.json.gz').read_bytes())) == expected_index
    assert len(expected_index) == 3658 and len(books) == 11
    complete = len(revisions) == len(books)
    generated_at = datetime.now(timezone(timedelta(hours=8))).isoformat(timespec='seconds')
    report = dict(scope='11部3658段古籍；逐段词条注释修订与实装' if complete else '11部3658段古籍；仅已修订书目计入词条完成数；其余旧注释尚未符合新要求',
                  generatedAt=generated_at, draftingAndInstallationComplete=complete,
                  revisedBooks=len(revisions), totalBooks=11,
                  revisedPassages=sum(x['passages'] for x in revisions), totalPassages=3658,
                  activeHeadwords=sum(any(s.get('active', True) for s in e['senses']) for e in library['entries']),
                  activeSenses=sum(s.get('active', True) for e in library['entries'] for s in e['senses']),
                  references=total_refs, humanReviewed=0, programLogicChanged=True,
                  readerBindingsVerified=True,
                  sourceTranslationPinyinAndIndexPreserved=True, catalogSha256=sha(catalog_path.read_bytes()), books=books)
    save(REVISED / '当前词条修订核验.json', report)
    rows = '\n'.join(f'|{x["title"]}|{x["passages"]}|'+('已实装' if x['revised'] else '待修订')+
                     f'|{x.get("headwords", "—")}|{x.get("references", "—")}|' for x in books)
    text = f'''# 古籍词条注释修订进度

编写口径由用户于2026-10-26更正；本次核验时间：{generated_at}。注释应解释字词、典故、名物、通假；内容清晰充分、中立可复用。词条义项与原文语境分存，稳定义项编号与脚注显示顺序分开。

## 当前状态

已完成并实装 **{len(revisions)}/11部、{report['revisedPassages']}/3658段** 的词条注释修订，共{report['activeHeadwords']}个活动词条、{report['activeSenses']}个活动义项，{total_refs}条明确选义引用。{'现有11部书目均已切换为词条注释，写作、发布完成；人工训诂审校仍为独立后续工作。' if complete else '其他书目仍为旧版逐段说明，不能计为新版词条完成。'}

|文献|段数|词条修订|本书词条数|义项引用数|
|---|---:|---|---:|---:|
{rows}

## 数据与实装

- 通用词条：`data/classic_annotations/lexicon.json`。每项有稳定entryId，义项有稳定senseId、senseKey和senseNumber。
- 文献引用：`data/classic_annotations/references/`。逐段明确选择义项，记录原文字面形式、位置及原文哈希；有同段同字异义时指定出现次序。位置按Unicode码点的半开区间记录，后续程序如使用UTF-16需换算。
- 文献校记：`data/classic_annotations/textual_notes/`。疑字、异文等不作为通用义项，不进入自动检索异体表。
- 阅读器使用 `assets/data/culture_annotations/` 的逐段精确绑定，按段落和原文位置编排注释及角标；单字不抢占已注释复词内部位置。显示序号与词条稳定义项号分离；未引入自动语境消歧。原书目notes保留作汇总，不再作为这11部书的定位输入。
- 修订前notes、全文审校记录备份：`output/independent_classic_annotations_20261026/before_lexical_revision/`。

## 核验边界

已核对已修订书目的全部段均有明确义项引用、引用字面和位置与原文相合；原文、独立译文、读音文件及离线译文索引未改；非本次书目字段保持。新稿为AI独立撰写，人工审校数为0；结构核验不证明全部训诂已经定论。未把非空条数当作所有书目已符合新注释要求。

编写要求见 `docs/注释词条库编写与义项编号规范.md`，数据核验见本目录 `当前词条修订核验.json`。此报告替代旧全覆盖报告中的“新版注释已完成”理解；3658段独立译文的原有覆盖状态不变。
'''
    (REVISED / '词条注释修订进度.md').write_text(text, encoding='utf-8')
    print(f'Validated: {len(revisions)}/11 books, {report["revisedPassages"]}/3658 passages; {total_refs} word-sense references. Sources, translations, readings and index preserved.')


if __name__ == '__main__':
    main()
