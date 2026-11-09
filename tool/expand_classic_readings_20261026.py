"""Supplement only unresolved positions using explicit published annotations.

Does not generate readings. Old review sheets and adjudications are preserved.
"""
import argparse
import collections
import difflib
import hashlib
import json
import re
import zipfile
from html.parser import HTMLParser
from pathlib import Path

from audit_classic_pinyin import ASSETS, PINYIN_FILES, conversion_map, is_han
from collate_classic_readings_20261026 import cached_page
from collect_cngwzj_shijing import canonical_pinyin, decode_reading, page_mask_mapping
from replace_classics_from_wikisource import MAP

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'docs/注音扩展检索_2026-10-26'
SHARED = Path('D:/ChatGPT/dependence/cache/web/wuwei_dictionary/pronunciation_expanded_20261026')
CONTEXT = ASSETS / 'tongjia_context_pinyin.tsv'
RUNTIME_MAP = conversion_map()


class Text(HTMLParser):
    def __init__(self):
        super().__init__()
        self.parts = []

    def handle_data(self, value):
        self.parts.append(value)


def parse_pairs(pairs, inventory):
    mapping = RUNTIME_MAP
    mask = page_mask_mapping(pairs, mapping, inventory)
    chars, readings = [], []
    for raw, char in pairs:
        p = Text(); p.feed(char)
        text = ''.join(c for c in ''.join(p.parts) if is_han(c))
        if not text:
            continue
        chars.extend(text)
        # Dictionary inventories must not silently suppress published异读.
        readings.extend([decode_reading(raw, text.translate(mapping), {}, mask)] if len(text) == 1 else [None] * len(text))
    return ''.join(chars), readings


def transcript_pairs(path):
    raw = path.read_text(encoding='utf-8').split('注：以上', 1)[0]
    return re.findall(r'([a-züɡāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜβγωαι]+)\s*([\u3400-\u9fff])', raw)


def load_sources(inventory):
    log = json.loads((ROOT / 'docs/注音人工校对_2026-10-26/来源记录.json').read_text(encoding='utf-8'))
    sources = collections.defaultdict(list)
    metadata = []
    for row in log:
        if row['status'] != 'parsed':
            continue
        path = cached_page(row['url'])
        page = path.read_text(encoding='utf-8')
        body = re.search(r'<div class="strbox t-l" id="gsbox">\s*<div class="g_box">(.*?)</div>', page, re.S)
        pairs = re.findall(r'<span>(.*?)<br>(.*?)</span>', body[1], re.S)
        text, readings = parse_pairs(pairs, inventory)
        sources[row['book']].append((text, readings, row['url']))
        metadata.append({'book': row['book'], 'url': row['url'], 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(), 'characters': len(text), 'method': 'cached_html_recheck'})
    for book, name, url in [
        ('qianziwen', 'qianziwen_cngwzj_text.txt', 'https://www.cngwzj.com/pygushi/NanBeiChao/69820/'),
        ('dizigui', 'dizigui_cngwzj_text.txt', 'https://www.cngwzj.com/pygushi/QingDai/95932/'),
    ]:
        path = OUT / 'sources' / name
        text, readings = parse_pairs(transcript_pairs(path), inventory)
        sources[book].append((text, readings, url))
        metadata.append({'book': book, 'url': url, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(), 'characters': len(text), 'method': 'web_tool_primary_page_text'})
    url = 'https://www.kba-tx.org/sutras3'
    path = SHARED / (hashlib.sha256(url.encode()).hexdigest() + '.html')
    parser = Text(); parser.feed(path.read_text(encoding='utf-8'))
    parts = [p.strip() for p in parser.parts if p.strip()]
    start = next(i for i, p in enumerate(parts) if p.startswith('般若波罗蜜多心经(全文注音)'))
    paired = []
    for i in range(start + 1, len(parts) - 1):
        pinyin = re.findall(r'[a-züāáǎàēéěèīíǐìōóǒòūúǔùǖǘǚǜ]+', parts[i])
        if len(pinyin) < 3 or any(is_han(c) for c in parts[i]):
            continue
        text = ''.join(c for c in parts[i + 1] if is_han(c))
        if len(text) == len(pinyin):
            paired.extend(zip(pinyin, text))
    text, readings = parse_pairs(paired, inventory)
    sources['xinjing'].append((text, readings, url))
    metadata.append({'book': 'xinjing', 'url': url, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(), 'characters': len(text), 'method': 'publisher_html_alternating_pinyin_chinese'})
    terms_path = OUT / 'sources/辞书定点查证.json'
    terms = json.loads(terms_path.read_text(encoding='utf-8'))
    passages = json.loads((ASSETS / 'culture_passages/classic-qijing-shisanpian.json').read_text(encoding='utf-8'))
    for entry in terms:
        term = entry['term']
        assert len(term) == len(entry['pinyin'])
        for passage in passages:
            text = ''.join(c for c in passage['original'] if is_han(c))
            at = text.find(term)
            if at < 0:
                continue
            readings = [None] * len(text)
            while at >= 0:
                readings[at:at + len(term)] = entry['pinyin']
                at = text.find(term, at + 1)
            sources['qijing-shisanpian'].append((text, readings, entry['url']))
        metadata.append({'book': 'qijing-shisanpian', 'url': entry['url'], 'term': term, 'method': 'manual_published_term_reading', 'basis': entry['basis'], 'sha256': hashlib.sha256(terms_path.read_bytes()).hexdigest()})
    return sources, metadata


def baseline():
    mapping = RUNTIME_MAP
    patterns = collections.defaultdict(list)
    seen = set()
    for path in PINYIN_FILES:
        for line in path.read_text(encoding='utf-8').splitlines():
            text, value = line.split('\t', 1)
            key = text.translate(mapping)
            if key not in seen:
                patterns[key[0]].append((key, value.split()))
                seen.add(key)
    for values in patterns.values():
        values.sort(key=lambda x: -len(x[0]))
    rules = collections.defaultdict(list)
    for line in CONTEXT.read_text(encoding='utf-8').splitlines():
        text, offset, reading = line.split('\t')
        rules[text[0]].append((text, int(offset), reading))
    for values in rules.values():
        values.sort(key=lambda x: -len(x[0]))
    return patterns, rules


def existing(text, patterns, rules):
    key = text.translate(RUNTIME_MAP)
    values = [None] * len(text)
    at = 0
    while at < len(text):
        match = next((x for x in patterns.get(key[at], []) if key.startswith(x[0], at)), None)
        if match:
            values[at:at + len(match[0])] = match[1]
            at += len(match[0])
        else:
            at += 1
    for start in range(len(text)):
        for phrase, offset, reading in rules.get(text[start], []):
            if text.startswith(phrase, start) and values[start + offset] is None:
                values[start + offset] = reading
    return values


def main():
    parser = argparse.ArgumentParser(); parser.add_argument('--apply', action='store_true'); args = parser.parse_args()
    if (ROOT / 'output/culture_pinyin_expanded_20261026/before_supplement.zip').exists():
        raise SystemExit('Installed snapshot exists. Refusing to overwrite reviewed reports; use a new dated output for another round.')
    inventory = json.loads((ASSETS / 'pinyin_readings.json').read_text(encoding='utf-8'))
    sources, metadata = load_sources(inventory)
    patterns, rules = baseline()
    protected = {(r['id'], r['passage'], r['characterOffset']) for r in json.loads((ROOT / 'docs/注音人工校对_2026-10-26/用户校对落实记录.json').read_text(encoding='utf-8'))['decisions']}
    additions, disputes, gaps, stats = [], [], [], []
    for item in json.loads((ASSETS / 'culture_items_v2.json').read_text(encoding='utf-8')):
        if not item.get('passagesAsset'):
            continue
        book = item['id'].removeprefix('classic-')
        parsed = [(t.translate(MAP), r, u) for t, r, u in sources[book]]
        total = covered = supplemented = 0
        for pi, passage in enumerate(json.loads((ROOT / item['passagesAsset']).read_text(encoding='utf-8')), 1):
            text = ''.join(c for c in passage['original'] if is_han(c))
            key = text.translate(MAP)
            before = existing(text, patterns, rules)
            evidence = [collections.defaultdict(set) for _ in text]
            for source, readings, url in parsed:
                at = source.find(key)
                if at >= 0 and len(key) >= 4:
                    blocks = []
                    while at >= 0:
                        blocks.append((at, 0, len(key)))
                        at = source.find(key, at + 1)
                else:
                    blocks = [(b.a, b.b, b.size) for b in difflib.SequenceMatcher(None, source, key, autojunk=False).get_matching_blocks() if b.size >= 6 and source.count(source[b.a:b.a + b.size]) == 1]
                for sa, ta, size in blocks:
                    for j in range(size):
                        if readings[sa + j]:
                            evidence[ta + j][canonical_pinyin(readings[sa + j])].add(url)
            for j, char in enumerate(text):
                total += 1
                covered += before[j] is not None
                choices = set(evidence[j])
                if before[j]:
                    choices.add(canonical_pinyin(before[j]))
                row = {'id': item['id'], 'book': item['title'], 'passage': pi, 'characterOffset': j + 1, 'character': char,
                       'context': text[max(0, j - 10):j] + '【' + char + '】' + text[j + 1:j + 11],
                       'currentExactOrContext': before[j], 'sources': {k: sorted(v) for k, v in evidence[j].items()}}
                if (item['id'], pi, j + 1) in protected:
                    continue
                dictionary_options = {canonical_pinyin(x) for x in [*inventory.get(char, []), *inventory.get(char.translate(RUNTIME_MAP), [])]}
                outside_inventory = bool(dictionary_options and any(r not in dictionary_options for r in evidence[j]))
                if len(choices) > 1 or outside_inventory:
                    row['candidates'] = sorted(choices); row['decision'] = ''
                    row['reason'] = 'source_reading_outside_dictionary_inventory' if outside_inventory else 'source_disagreement'
                    disputes.append(row)
                elif before[j] is None and len(choices) == 1:
                    row['reading'] = next(iter(choices)); row['ruleText'] = text; row['ruleOffset'] = j
                    additions.append(row); supplemented += 1
                elif before[j] is None:
                    row['dictionaryCandidates'] = inventory.get(char.translate(RUNTIME_MAP), [])
                    gaps.append(row)
        stats.append({'id': item['id'], 'book': item['title'], 'totalCharacters': total, 'beforeExactOrContextCharacters': covered,
                      'newSourceConfirmedPositions': supplemented, 'sourcePages': len(parsed)})
        print(json.dumps(stats[-1], ensure_ascii=False), flush=True)
    OUT.mkdir(parents=True, exist_ok=True)
    for name, rows in [('新增读音及证据.json', additions), ('新增争议项.json', disputes), ('仍缺证据字位.json', gaps), ('覆盖统计.json', stats), ('来源记录.json', metadata)]:
        (OUT / name).write_text(json.dumps(rows, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    lines = ['# 扩展检索新增争议项', '', '不包含用户已裁定的25处；现有读音保持。当前栏为整句/上下文命中，空值不代表应用无兜底读音。候选为来源差异，未自动覆盖。', '', '| 编号 | 古籍/段/字位 | 上下文 | 当前整句/上下文 | 候选 | 来源 | 定稿 |', '| ---: | --- | --- | --- | --- | --- | --- |']
    for i, row in enumerate(disputes, 1):
        links = '; '.join(k + ': ' + ', '.join('[来源](' + u + ')' for u in urls) for k, urls in row['sources'].items())
        lines.append(f"| {i} | {row['book']}/{row['passage']}/{row['characterOffset']} | {row['context']} | {row['currentExactOrContext'] or ''} | {' / '.join(row['candidates'])} | {links} | 待填写 |")
    (OUT / '新增争议待校对.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    if args.apply:
        backup = ROOT / 'output/culture_pinyin_expanded_20261026/before_supplement.zip'
        assert not backup.exists(), 'Already applied'
        backup.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(backup, 'w', zipfile.ZIP_DEFLATED) as z:
            z.write(CONTEXT, CONTEXT.relative_to(ROOT).as_posix())
        existing_rows = set(CONTEXT.read_text(encoding='utf-8').splitlines())
        new_rows = set()
        for row in additions:
            for text in {row['ruleText'], row['ruleText'].translate(RUNTIME_MAP)}:
                line = text + '\t' + str(row['ruleOffset']) + '\t' + row['reading']
                if line not in existing_rows:
                    new_rows.add(line)
        with CONTEXT.open('a', encoding='utf-8', newline='\n') as f:
            f.write('\n'.join(sorted(new_rows)) + '\n')
        print('Applied context rows:', len(new_rows))


if __name__ == '__main__':
    main()
