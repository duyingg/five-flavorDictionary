"""Verify data provenance, source preservation and limited local text overlap."""
import gzip
import hashlib
import json
import re
from difflib import SequenceMatcher
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / 'docs/独立译注_2026-10-26'


def normalized(text):
    return ''.join(re.findall(r'[\u3400-\u9fff]', text))


def main():
    catalog = json.loads((ROOT / 'assets/data/culture_items_v2.json').read_text(encoding='utf-8'))
    indexed = json.loads(gzip.decompress((ROOT / 'assets/data/classical_lookup_index.json.gz').read_bytes()))
    expected_rows = []
    counts = []
    total_independent = 0
    for item in catalog:
        if not item.get('passagesAsset'):
            continue
        passages = json.loads((ROOT / item['passagesAsset']).read_text(encoding='utf-8'))
        heading = ''
        for p in passages:
            heading = p.get('heading') or heading
            expected_rows.append([item['id'], item['title'], heading, p['original'].strip(), p.get('translation', '').strip()])
        n = sum(p.get('translationSourceId') == 'project-ai-independent-20261026' for p in passages)
        total_independent += n
        counts.append(dict(id=item['id'], title=item['title'], passages=len(passages), independentDraft=n,
                           otherTranslation=sum(bool(p.get('translation', '').strip()) and p.get('translationSourceId') != 'project-ai-independent-20261026' for p in passages),
                           empty=sum(not p.get('translation', '').strip() for p in passages)))
    assert indexed == expected_rows, 'Rebuild index from current passages.'
    reviews = []
    for label, book, baseline in [
        ('大学', 'classic-daxue', 'daxue/classic-daxue.json'),
        ('弟子规', 'classic-dizigui', 'classic-dizigui/classic-dizigui.json'),
        ('千字文', 'classic-qianziwen', 'classic-qianziwen/classic-qianziwen.json'),
        ('三字经', 'classic-sanzijing', 'classic-sanzijing/classic-sanzijing.json'),
        ('中庸', 'classic-zhongyong', 'classic-zhongyong/classic-zhongyong.json'),
        ('孙子兵法', 'classic-sunzi-bingfa', 'classic-sunzi-bingfa/classic-sunzi-bingfa.json'),
        ('老子', 'classic-laozi', 'classic-laozi/classic-laozi.json'),
        ('鬼谷子', 'classic-guiguzi', 'classic-guiguzi/classic-guiguzi.json'),
        ('论语', 'classic-lunyu', 'classic-lunyu/classic-lunyu.json'),
        ('易传', 'classic-yizhuan', 'classic-yizhuan/classic-yizhuan.json'),
        ('棋经十三篇', 'classic-qijing-shisanpian', 'qijing_before_batch01.json'),
    ]:
        record_path = DOCS / f'{label}全篇译注与审校记录.json'
        if not record_path.exists():
            continue
        records = json.loads(record_path.read_text(encoding='utf-8'))
        current = json.loads((ROOT / f'assets/data/culture_passages/{book}.json').read_text(encoding='utf-8'))
        old = json.loads((ROOT / 'output/independent_classic_annotations_20261026' / baseline).read_text(encoding='utf-8'))
        assert len(records) == len(current) == len(old)
        base = [(i, normalized(p['translation'])) for i, p in enumerate(old) if p.get('translation', '').strip()]
        matches = []
        for i, (a, b, record) in enumerate(zip(old, current, records)):
            assert a['original'] == b['original'] == record['original']
            assert a.get('heading') == b.get('heading')
            protected = set(a) - {'translation', 'translationSourceId', 'translationPreviousPassage'}
            assert all(a[k] == b[k] for k in protected)
            assert b['translation'] == record['translation']
            assert record['notes'].strip() and record['commercialReferences'] == []
            target = normalized(record['translation'])
            longest, at = max((SequenceMatcher(None, target, text, autojunk=False).find_longest_match().size, j) for j, text in base)
            matches.append(dict(passageIndex=i, exactDuplicate=any(target == text for _, text in base),
                                longestContiguousMatchingCharacters=longest, matchingOldPassageIndex=at))
        item = next(x for x in catalog if x['id'] == book)
        assert all(f'第{i + 1}段｜' in item['notes'] for i in range(len(current)))
        report = dict(scope='仅与本书独立撰写前旧译比较；去标点全文相同和最长连续相同汉字。属于写后校验，不将旧译用作写作参考；不是全网或出版库重复率。', results=matches,
                      originalsAndOtherProtectedFieldsUnchanged=True, notesPublished=True, indexConsistent=True,
                      recordSha256=hashlib.sha256(record_path.read_bytes()).hexdigest())
        (DOCS / f'{label}独立稿本地重复及一致性核验.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        reviews.append(dict(book=book, exactDuplicates=sum(x['exactDuplicate'] for x in matches),
                            maximumContiguousMatch=max(x['longestContiguousMatchingCharacters'] for x in matches)))
    for label, book in [('论语', 'classic-lunyu'), ('易传', 'classic-yizhuan')]:
        if (DOCS / f'{label}全篇译注与审校记录.json').exists():
            continue
        record_path = DOCS / f'{label}逐段译注与审校记录.json'
        if not record_path.exists():
            continue
        records = json.loads(record_path.read_text(encoding='utf-8'))
        current = json.loads((ROOT / f'assets/data/culture_passages/{book}.json').read_text(encoding='utf-8'))
        old = json.loads((ROOT / f'output/independent_classic_annotations_20261026/{book}/{book}.json').read_text(encoding='utf-8'))
        assert len(current) == len(old)
        by_index = {x['passageIndex']: x for x in records}
        assert len(by_index) == len(records)
        for i, (a, b) in enumerate(zip(old, current)):
            if i not in by_index:
                assert a == b
                continue
            record = by_index[i]
            assert a['original'] == b['original'] == record['original']
            assert a.get('heading') == b.get('heading')
            assert all(a[k] == b[k] for k in set(a) - {'translation', 'translationSourceId', 'translationPreviousPassage'})
            assert b['translation'] == record['translation'] and record['notes'].strip()
            assert record['commercialReferences'] == []
        base = [(i, normalized(p['translation'])) for i, p in enumerate(old) if p.get('translation', '').strip()]
        results = []
        for record in records:
            target = normalized(record['translation'])
            longest, at = max((SequenceMatcher(None, target, text, autojunk=False).find_longest_match().size, j) for j, text in base)
            results.append(dict(passageIndex=record['passageIndex'], exactDuplicate=any(target == text for _, text in base),
                                longestContiguousMatchingCharacters=longest, matchingOldPassageIndex=at))
        item = next(x for x in catalog if x['id'] == book)
        assert all(f'第{i + 1}段｜' in item['notes'] for i in by_index)
        report = dict(scope='仅与本书独立撰写前旧译作写后文字重合检查，不是全网查重；短承接词、常用译名可能全文相同，不能据此无差别换词。',
                      checked=len(records), originalsAndOtherProtectedFieldsUnchanged=True, untouchedPassagesUnchanged=True,
                      indexConsistent=True, results=results)
        (DOCS / f'{label}独立稿本地重复及一致性核验.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        reviews.append(dict(book=book, exactDuplicates=sum(x['exactDuplicate'] for x in results),
                            maximumContiguousMatch=max(x['longestContiguousMatchingCharacters'] for x in results)))
    status = dict(scope='当前11部古籍；用户已允许AI独立译注、禁止参考商业译注；不以非空数冒充独立改写完成数。',
                  independentDraft=total_independent, totalPassages=len(indexed), humanReviewed=0,
                  notes='所有独立稿仍待人工审校。程序测试仅验证结构兼容，不证明译注语义全部正确。', books=counts, localChecks=reviews)
    (DOCS / '当前独立译注覆盖与校验.json').write_text(json.dumps(status, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps(status, ensure_ascii=False))


if __name__ == '__main__':
    main()
