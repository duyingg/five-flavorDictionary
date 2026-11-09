"""Collate explicit human-source readings; export conflicts for user review.

No machine-generated pronunciation is used as evidence. Source-only candidates
are saved separately; --apply imports only spans without conflicts.
"""
import argparse
import collections
import difflib
import hashlib
import json
import re
import sys
from pathlib import Path

from audit_classic_pinyin import ASSETS, PINYIN_FILES, conversion_map, is_han
from collect_cngwzj_shijing import parse_page
from replace_classics_from_wikisource import MAP

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs/注音人工校对_2026-10-26'
CACHE = ROOT / 'tool/source_cache'
URL_FILES = {'lunyu': 'lunyu', 'daxue': 'daxue', 'zhongyong': 'zhongyong',
             'yizhuan': 'zhouyi', 'laozi': 'laozi', 'sunzi-bingfa': 'sunzi',
             'guiguzi': 'guiguzi', 'sanzijing': 'sanzijing'}
EXTRAS = {'qianziwen': ['https://www.cngwzj.com/pygushi/NanBeiChao/69820/'],
          'xinjing': ['https://www.cngwzj.com/pygushi/TangDai/69818/'],
          'dizigui': ['https://www.cngwzj.com/pygushi/QingDai/69819/']}


def canonical(s):
    return s.replace('ɡ', 'g').lower()


def old_patterns():
    result = collections.defaultdict(list)
    for p in PINYIN_FILES:
        for line, value in enumerate(p.read_text(encoding='utf-8').splitlines(), 1):
            text, readings = value.split('\t', 1)
            key = text.translate(MAP)
            result[key[0]].append((key, tuple(canonical(x) for x in readings.split()), f'{p.name}:{line}'))
    for k in result:
        result[k].sort(key=lambda x: -len(x[0]))
    return result


def cached_page(url):
    for candidate in (url, url.replace('www.', 'm.'), url.rstrip('/'), url.replace('/pygushi/', '/juyi/')):
        p = CACHE / (hashlib.sha256(candidate.encode()).hexdigest() + '.html')
        if p.exists():
            return p
    return None


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    inventory = json.loads((ASSETS / 'pinyin_readings.json').read_text(encoding='utf-8'))
    patterns = old_patterns()
    candidates, conflicts, missing, report, source_log = {}, [], [], [], []
    items = json.loads((ASSETS / 'culture_items_v2.json').read_text(encoding='utf-8'))
    for item in items:
        if not item.get('passagesAsset'):
            continue
        book = item['id'].removeprefix('classic-')
        passages = json.loads((ROOT / item['passagesAsset']).read_text(encoding='utf-8'))
        texts = [''.join(c for c in p['original'] if is_han(c)) for p in passages]
        joined = ''.join(texts).translate(MAP)
        evidence = [collections.defaultdict(set) for _ in joined]
        previous = [None] * len(joined)
        cursor = 0
        # Preserve the old runtime's greedy, per-passage exact matching priority.
        for text in texts:
            key = text.translate(MAP)
            locked = bytearray(len(key))
            for at, char in enumerate(key):
                if locked[at]:
                    continue
                for pattern, readings, src in patterns.get(char, []):
                    end = at + len(pattern)
                    if key.startswith(pattern, at) and not any(locked[at:end]):
                        for j, reading in enumerate(readings):
                            previous[cursor + at + j] = (reading, src)
                        locked[at:end] = b'\x01' * len(pattern)
                        break
            cursor += len(key)
        urls = []
        if book in URL_FILES:
            urls = (CACHE / f'{URL_FILES[book]}_collection_urls.txt').read_text(encoding='utf-8-sig').splitlines()
        urls += EXTRAS.get(book, [])
        pages = 0
        for url in dict.fromkeys(urls):
            path = cached_page(url)
            if path is None:
                source_log.append({'book': book, 'url': url, 'status': 'not_cached'})
                continue
            try:
                page = path.read_text(encoding='utf-8')
                text, readings = parse_page(page, conversion_map(), inventory, url)
                if not text:
                    raise ValueError('No annotated characters')
                key = text.translate(MAP)
                matcher = difflib.SequenceMatcher(None, key, joined, autojunk=False)
                matched = 0
                for block in matcher.get_matching_blocks():
                    if block.size < 8:
                        continue
                    for j in range(block.size):
                        reading = readings[block.a + j]
                        if reading:
                            evidence[block.b + j][canonical(reading)].add(url)
                            matched += 1
                pages += 1
                source_log.append({'book': book, 'url': url, 'status': 'parsed',
                                   'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                                   'sourceCharacters': len(text), 'matchedCharacters': matched})
            except Exception as e:
                source_log.append({'book': book, 'url': url, 'status': 'parse_error', 'error': str(e)})
        cursor, safe_chars, conflict_count = 0, 0, 0
        for pi, (text, passage) in enumerate(zip(texts, passages), 1):
            accepted = []
            for j, char in enumerate(text):
                offset = cursor + j
                found = evidence[offset]
                prior = previous[offset]
                choices = set(found)
                if prior:
                    choices.add(prior[0])
                context = text[max(0, j - 12):j] + '【' + char + '】' + text[j + 1:j + 13]
                if len(choices) > 1:
                    conflicts.append({'book': item['title'], 'id': item['id'], 'passage': pi,
                                      'characterOffset': j + 1, 'character': char, 'context': context,
                                      'current': prior[0] if prior else '',
                                      'candidates': sorted(choices), 'sources': {k: sorted(v) for k, v in found.items()},
                                      'previousSource': prior[1] if prior else '',
                                      'decision': '', 'note': ''})
                    accepted.append(None)
                    conflict_count += 1
                elif len(choices) == 1:
                    accepted.append(next(iter(choices)))
                    safe_chars += 1
                else:
                    accepted.append(None)
                    missing.append({'book': item['title'], 'id': item['id'], 'passage': pi,
                                    'characterOffset': j + 1, 'character': char, 'context': context,
                                    'dictionaryCandidates': inventory.get(char.translate(conversion_map()), []),
                                    'decision': '', 'note': ''})
            start = 0
            while start < len(text):
                while start < len(text) and accepted[start] is None:
                    start += 1
                end = start
                while end < len(text) and accepted[end] is not None:
                    end += 1
                if end - start >= 4:
                    key = text[start:end]
                    value = ' '.join(accepted[start:end])
                    if key not in candidates:
                        candidates[key] = value
                    elif candidates[key] != value:
                        candidates[key] = None
                start = end + 1
            cursor += len(text)
        report.append({'book': item['title'], 'id': item['id'], 'totalCharacters': len(joined),
                       'nonconflictingEvidenceCharacters': safe_chars, 'disputeCharacters': conflict_count,
                       'noExactEvidenceCharacters': len(joined) - safe_chars - conflict_count,
                       'annotatedPagesParsed': pages})
        print(json.dumps(report[-1], ensure_ascii=False), flush=True)
    candidates = {k: v for k, v in candidates.items() if v is not None}
    for name, value in [('争议项.json', conflicts), ('缺证据字位.json', missing),
                        ('覆盖统计.json', report), ('来源记录.json', source_log)]:
        (OUT / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    (OUT / '无冲突候选.tsv').write_text(''.join(k + '\t' + v + '\n' for k, v in candidates.items()), encoding='utf-8')
    lines = ['# 注音争议项：请用户校对', '',
             '现用底本逐字定位；候选来自已有核定记录及人工注音网页的实际标音。没有采用自动拼音作证据。',
             '“当前”指既有可靠整句记录；没有整句命中时留空，程序可能仍用词组或单字兜底，不代表无读音。',
             '不强行裁决异读，也不将待定候选导入可靠库。请在“定稿/说明”栏填写。旧可靠记录保留。', '',
             '| 编号 | 古籍/段/字位 | 上下文 | 当前 | 候选 | 依据 | 定稿/说明 |',
             '| ---: | --- | --- | --- | --- | --- | --- |']
    for i, row in enumerate(conflicts, 1):
        links = '; '.join(f'{k}: ' + ', '.join(f'[网页]({u})' for u in v) for k, v in row['sources'].items())
        if row['previousSource']:
            links += '; 既有记录 ' + row['previousSource']
        lines.append(f'| {i} | {row["book"]}/{row["passage"]}/{row["characterOffset"]} | {row["context"]} | {row["current"]} | {" / ".join(row["candidates"])} | {links} | 待填写 |')
    lines += ['', '## 查无可靠整句证据的字位', '',
              '另见同目录 `缺证据字位.json`。字典候选仅供查找，不直接当成上下文定音。覆盖统计也在同目录。']
    (OUT / '争议项待校对.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    if args.apply:
        target = ASSETS / 'verified_classic_pinyin_20260929.tsv'
        existing = {}
        for line in target.read_text(encoding='utf-8').splitlines():
            key, value = line.split('\t', 1)
            existing[key] = value
        additions = {k: v for k, v in candidates.items() if k not in existing}
        with target.open('a', encoding='utf-8', newline='\n') as f:
            for k, v in additions.items():
                f.write(k + '\t' + v + '\n')
        print('Imported new explicitly sourced spans:', len(additions))


if __name__ == '__main__':
    main()
