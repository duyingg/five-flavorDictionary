"""Curate lexical notes; never turn a sentence or an arbitrary anchor into a headword."""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / 'docs/独立译注_2026-10-26'
WORK = DOCS / '字词注释修订'
WORK.mkdir(exist_ok=True)
TABLE = {}
for line in (ROOT / 'assets/data/opencc/TSCharacters.txt').read_text(encoding='utf-8').splitlines():
    if '\t' in line:
        a, b = line.split('\t', 1)
        if len(a) == 1:
            TABLE[ord(a)] = b.split()[0]


def simp(s):
    return s.translate(TABLE)


def literal(term, original):
    simple = simp(original)
    pos = simple.find(simp(term))
    return original[pos:pos + len(term)] if pos >= 0 else ''


def initial_candidates(record):
    result = []
    # These are candidates only. The extraction ledger is reviewed before publication.
    text = record['notes']
    parts = re.split(r'[；。]|[，,](?=[“「])', text)
    for part in parts:
        part = part.strip()
        m = re.match(r'[“「]([^”」]{1,12})[”」](.+)', part)
        if not m:
            m = re.match(r'([\u3400-\u9fff]{1,8}?)(指|是|为|為|通|作|即|取|含|重|在此|在这里|可指|有)(.+)', part)
            if m:
                term, body = m[1], m[2] + m[3]
            else:
                continue
        else:
            term, body = m[1], m[2]
        actual = literal(term, record['original'])
        if not actual:
            continue
        body = re.split(r'[，,](?:不|非|这|此稿|本稿|译文|属于|属|另|不能|但|并非|而非|不是|也是)', body)[0]
        # Interpretive essays and contemporary advice are not lexical definitions.
        if re.search(r'本句|本段|全篇|全书|收束|现代|科学|神学|保证|不应|不能|不可|不作|不要|不是|不等|不只|并非|非|译文|本稿|此稿|难句|有.*(?:异说|读法|释法|解释)|有多解|有异解|待.*校|等解|不必|取重|语境|含义.*讨论', body):
            continue
        if len(body) < 2:
            continue
        body = re.sub(r'^(?:在这里|在此)', '', body)
        result.append({'term': actual, 'definition': body.strip(' ，,：:') + '。', 'kind': '字词'})
    return result


def load_records():
    catalog = json.loads((ROOT / 'assets/data/culture_items_v2.json').read_text(encoding='utf-8'))
    return [(item, json.loads((DOCS / f'{item["title"]}全篇译注与审校记录.json').read_text(encoding='utf-8')))
            for item in catalog if item.get('passagesAsset')]


if __name__ == '__main__':
    for item, records in load_records():
        candidates = [{**r, 'lexicalNotes': initial_candidates(r)} for r in records]
        (WORK / f'{item["title"]}修订工作稿.json').write_text(json.dumps(candidates, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print(item['title'], '有候选词注', sum(bool(r['lexicalNotes']) for r in candidates), '/', len(records))
