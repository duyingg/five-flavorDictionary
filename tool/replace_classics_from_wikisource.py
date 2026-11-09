"""Replace twelve existing classics with fetched, revision-recorded source texts.

Dry run by default. Old bilingual resources are backed up before --apply.
Only exact normalized text matches keep their existing translation, never fuzzy matches.
"""
import argparse
import collections
import hashlib
import html
import json
import re
import sys
import urllib.parse
import zipfile
from pathlib import Path

from audit_classic_pinyin import conversion_map, is_han
from wikisource_classics import DOM, Node, cache_path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'output/culture_original_replacement_20261026'
META = ROOT / 'docs/古籍原文替换_2026-10-26'
MAP = conversion_map()
# Graphic variants only, not lexical substitutions (知/智, 說/悅 etc.).
MAP.update(str.maketrans({'脩': '修', '羣': '群', '衞': '卫', '眞': '真', '旣': '既',
                         '逹': '达', '逺': '远', '隂': '阴', '夲': '本', '庻': '庶',
                         '㣲': '微', '𢖍': '衡', '畧': '略', '効': '效', '㱓': '龄'}))


def norm(text):
    return ''.join(c for c in text if is_han(c)).translate(MAP)


def source(title):
    data = json.loads(cache_path(title).read_text(encoding='utf-8'))['parse']
    return data


def templates(text):
    """Remove annotation/header templates; retain only a variant's main reading."""
    def replace(body):
        parts = body.split('|')
        name = parts[0].strip().lower()
        if name in {'另', '參', '参'}:
            return parts[1] if len(parts) > 1 else ''
        if name == 'lang':
            return parts[-1]
        return ''
    previous = None
    while '{{' in text and text != previous:
        previous = text
        text = re.sub(r'\{\{((?:(?!\{\{|\}\}).)*)\}\}', lambda m: replace(m[1]), text, flags=re.S)
    assert '{{' not in text, text[:80]
    return text


def clean(text):
    text = re.sub(r'<!--.*?-->', '', text, flags=re.S)
    text = re.sub(r'<ref\b[^>]*/>|<ref\b[^>]*>.*?</ref>', '', text, flags=re.S | re.I)
    text = re.sub(r'-\{([^{}]*)\}-', lambda m: m[1].split('|')[-1], text)
    text = templates(text)
    text = re.sub(r'\[\[(?:Category|File|Image|分類|文件):.*?\]\]', '', text, flags=re.I)
    while '[[' in text:
        updated = re.sub(r'\[\[([^\[\]]+)\]\]', lambda m: m[1].split('|')[-1], text)
        if updated == text:
            raise ValueError('Unparsed wikilink')
        text = updated
    text = re.sub(r'-\{([^{}]*)\}-', lambda m: m[1].split('|')[-1], text)
    text = re.sub(r'<br\s*/?>', '\n', text, flags=re.I)
    text = re.sub(r'<[^>]+>', '', text)
    text = re.sub(r"'{2,}", '', text)
    text = re.sub(r'__[A-Z]+__', '', text)
    text = html.unescape(text)
    return text


def chapters(title, default='', heading_pattern=r'^={2,4}\s*(.*?)\s*={2,4}$'):
    raw = clean(source(title)['wikitext']['*'])
    result = []
    heading = default
    parts = []
    def flush():
        if parts:
            content = '\n'.join(parts).strip()
            if norm(content):
                result.append((heading, content, title))
            parts.clear()
    for line in raw.splitlines():
        m = re.match(heading_pattern, line.strip())
        if m:
            flush()
            heading = m[1]
        elif re.match(r'^=+.*?=+$', line.strip()):
            flush()
            heading = ''
        else:
            line = re.sub(r'^[*#:;]+', '', line.strip()).strip()
            if re.fullmatch(r'鬼谷子卷[上中下]', line):
                continue
            if norm(line):
                parts.append(line)
    flush()
    return result


def plain_dom(title):
    dom = DOM(source(title)['text']['*'])
    # Variant tooltips and editorial footnotes must never become the base text.
    for n in dom.root.walk():
        if 'variant-tooltip' in n.attrs.get('class', '').split():
            n.children = []
    return dom


def analects():
    title = '論語/全覽'
    result = []
    heading = ''
    skip = False
    for n in plain_dom(title).root.walk():
        if n.tag == 'h2':
            heading, skip = n.text().strip(), False
        elif n.tag in {'h3', 'h4'} and '校勘' in n.text():
            skip = True
        elif n.tag == 'p' and heading and not skip:
            text = n.text().strip()
            if norm(text):
                result.append((heading, text, title))
    assert len(set(x[0] for x in result)) == 20
    return result


def heart():
    title = '般若波羅蜜多心經 (玄奘)'
    result, active = [], False
    for n in plain_dom(title).root.walk():
        if n.tag != 'p':
            continue
        text = n.text().strip()
        if text.startswith('觀自在菩薩'):
            active = True
        if active:
            if text == '般若波羅蜜多心經':
                break
            result.append(('玄奘譯本', text, title))
    assert len(result) == 7
    assert len(norm(''.join(x[1] for x in result))) == 260
    return result


def laozi():
    result = chapters('道德經 (王弼本)')
    result = [(h, t, s) for h, t, s in result if re.fullmatch('[一二三四五六七八九十]+章', h)]
    assert len(result) == 81
    return [(('道經' if i < 37 else '德經') + ' · 第' + h, t, s)
            for i, (h, t, s) in enumerate(result)]


def hexagram_names():
    text = source('易傳')['wikitext']['*']
    titles = list(dict.fromkeys(t for t in re.findall(r'\[\[(周易/[^|\]]+)\|', text)
                               if t.split('/')[-1] not in {'彖', '大象', '小象', '文言'}))
    assert len(titles) == 64
    return titles


def changes():
    tan, big, small, wenyan = [], [], [], []
    for index, title in enumerate(hexagram_names()):
        raw = source(title)['wikitext']['*']
        # Retain only the Wings, not the blue-coloured hexagram/line statements.
        current = None
        buckets = {'彖': [], '大象': [], '小象': [], '文言': []}
        for line in raw.splitlines():
            if re.search(r"彖[曰傳传]", line) and re.match(r'^\*[^*#]', line):
                current = '彖'
                continue
            if re.search(r"象[曰傳传]", line) and re.match(r'^\*[^*#]', line):
                current = '大象'
                continue
            if re.search(r"文言", line) and re.match(r'^\*[^*#]', line):
                current = '文言'
                continue
            if current == '大象' and line.startswith('*#'):
                current = '小象'
            if (current and line.startswith('**')) or (current in {'小象', '文言'} and line.startswith('*#')):
                value = clean(re.sub(r'^[*#:]+', '', line)).strip()
                if norm(value):
                    buckets[current].append(value)
        for key in ('彖', '大象', '小象'):
            assert buckets[key], (title, key)
        half = '上' if index < 30 else '下'
        name = title.split('/')[-1]
        tan.append((f'彖傳{half} · {name}', '\n'.join(buckets['彖']), title))
        big.append((f'大象傳{half} · {name}', '\n'.join(buckets['大象']), title))
        small.append((f'小象傳{half} · {name}', '\n'.join(buckets['小象']), title))
        if buckets['文言']:
            wenyan.append((f'文言傳 · {name}', '\n'.join(buckets['文言']), title))
    result = tan + big + small
    assert len(wenyan) == 2
    result += wenyan
    for title in ['易傳/繫辭上', '易傳/繫辭下', '易傳/說卦', '易傳/序卦', '易傳/雜卦']:
        name = title.split('/')[-1]
        for h, text, s in chapters(title, name):
            result.append((name if h == name else name + ' · ' + h, text, s))
    return result


def primers(title, width):
    text = clean(source(title)['wikitext']['*'])
    # These pages have a single poem, and its edges exclude source notes and footer.
    raw = source(title)['wikitext']['*']
    poem = re.search(r'<poem>(.*?)</poem>', raw, re.S)
    if not poem:
        raise ValueError(title)
    text = ''.join(c for c in clean(poem[1]) if is_han(c))
    assert len(text) % width == 0, (title, len(text))
    lines = [text[i:i + width // 2] + '，' + text[i + width // 2:i + width] + '。'
             for i in range(0, len(text), width)]
    return [(title, '\n'.join(lines), title)]


def grouped_primer_old(old):
    result, pending = [], []
    for p in old:
        if p.get('heading') and pending:
            result.extend(pending)
            pending = []
        pending.append(p)
        if p.get('translation'):
            result.append({'heading': pending[0].get('heading', ''),
                           'original': ''.join(x['original'] for x in pending),
                           'translation': p['translation']})
            pending = []
    result.extend(pending)
    return result


def split_primer_rows(rows, width, title):
    result = []
    for row in rows:
        han = ''.join(c for c in row['original'] if is_han(c))
        assert len(han) % width == 0
        for offset in range(0, len(han), width):
            p = dict(row)
            p['heading'] = title if offset == 0 else ''
            text = han[offset:offset + width]
            p['original'] = text[:width // 2] + '，' + text[width // 2:] + '。'
            p['translation'] = row['translation'] if offset + width == len(han) else ''
            result.append(p)
    return result


def all_books():
    books = {
        'lunyu': analects(),
        'daxue': chapters('禮記/大學', '禮記 · 大學'),
        'zhongyong': chapters('禮記/中庸', '禮記 · 中庸'),
        'yizhuan': changes(),
        'laozi': laozi(),
        'sunzi-bingfa': [(h, t, s) for h, t, s in chapters('孫子兵法') if h != '答話'],
        'guiguzi': sum((chapters('鬼谷子/卷' + str(i).zfill(2)) for i in range(1, 4)), []),
        'qijing-shisanpian': [(h, t, s) for h, t, s in chapters('棋經') if h not in {'序', '跋'}],
        'sanzijing': primers('新刊三字經', 6),
        'qianziwen': primers('千字文', 8),
        'dizigui': chapters('弟子規'),
        'xinjing': heart(),
    }
    for book in ('daxue', 'zhongyong'):
        # Chapter titles preceding the first scripture sentence are not scripture.
        start = '大學之道' if book == 'daxue' else '天命之謂性'
        h, t, s = books[book][0]
        books[book][0] = (h, t[t.index(start):], s)
    return books


def aligned_passages(chapters_, old):
    """Partition source losslessly at exact old text boundaries, with no fuzzy reuse."""
    chapter_norms = [norm(t) for _, t, _ in chapters_]
    hits = collections.defaultdict(list)
    accepted_old = set()
    for old_index, passage in enumerate(old):
        needle = norm(passage['original'])
        if len(needle) < 4:
            continue
        candidates = []
        for chapter_index, haystack in enumerate(chapter_norms):
            at = haystack.find(needle)
            if at >= 0 and haystack.find(needle, at + 1) == -1:
                candidates.append((chapter_index, at, at + len(needle), old_index))
        if len(candidates) == 1:
            ci, begin, end, oi = candidates[0]
            hits[ci].append((begin, end, oi))
    rows = []
    for ci, (heading, text, title) in enumerate(chapters_):
        positions = [i for i, c in enumerate(text) if is_han(c)]
        intervals = []
        for begin, end, oi in sorted(hits[ci], key=lambda x: (x[0], -(x[1] - x[0]))):
            if intervals and begin < intervals[-1][1]:
                continue
            intervals.append((begin, end, oi))
        cursor = 0
        def emit(begin, end, oi=None):
            if begin == end:
                return
            start_pos = 0 if begin == 0 else positions[begin]
            end_pos = len(text) if end == len(positions) else positions[end]
            chunk = text[start_pos:end_pos].strip()
            if not norm(chunk):
                return
            record = {'heading': heading if not rows or rows[-1].get('_chapter') != ci else '',
                      'original': chunk, 'translation': '', '_chapter': ci,
                      'originalSource': title}
            if oi is not None:
                assert norm(chunk) == norm(old[oi]['original'])
                record['translation'] = old[oi].get('translation', '')
                if old[oi].get('notes'):
                    record['notes'] = old[oi]['notes']
                record['translationPreviousPassage'] = oi
                accepted_old.add(oi)
            rows.append(record)
        for begin, end, oi in intervals:
            emit(cursor, begin)
            emit(begin, end, oi)
            cursor = end
        emit(cursor, len(positions))
    assert norm(''.join(r['original'] for r in rows)) == ''.join(chapter_norms)
    for r in rows:
        del r['_chapter']
    return rows, [dict(previousPassage=i, **p) for i, p in enumerate(old) if i not in accepted_old]


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    books = all_books()
    items_path = ROOT / 'assets/data/culture_items_v2.json'
    items = json.loads(items_path.read_text(encoding='utf-8'))
    reports, pending, replacements, manifest = [], {}, {}, {}
    for book, chapter_list in books.items():
        path = ROOT / f'assets/data/culture_passages/classic-{book}.json'
        old = json.loads(path.read_text(encoding='utf-8'))
        match_old = grouped_primer_old(old) if book in {'qianziwen', 'sanzijing'} else old
        rows, unmatched = aligned_passages(chapter_list, match_old)
        if book in {'qianziwen', 'sanzijing'}:
            rows = split_primer_rows(rows, 8 if book == 'qianziwen' else 6,
                                     '千字文' if book == 'qianziwen' else '新刊三字經')
        replacements[path] = rows
        pending[book] = unmatched
        used = list(dict.fromkeys(x[2] for x in chapter_list))
        for title in used:
            s = source(title)
            manifest[title] = {'title': title, 'revision': s['revid'],
                               'url': 'https://zh.wikisource.org/wiki/' + urllib.parse.quote(title.replace(' ', '_')),
                               'revisionUrl': f'https://zh.wikisource.org/w/index.php?oldid={s["revid"]}',
                               'snapshotSha256': hashlib.sha256(cache_path(title).read_bytes()).hexdigest(),
                               'wikitextSha256': hashlib.sha256(s['wikitext']['*'].encode()).hexdigest(),
                               'license': 'Public-domain ancient text; Wikisource editorial contributions CC BY-SA 4.0',
                               'date': '2026-10-26'}
        item = next(i for i in items if i['id'] == 'classic-' + book)
        item['content'] = rows[0]['original']
        item['translation'] = rows[0]['translation']
        item['translationSourceId'] = item.get('translationSourceId', item['sourceId'])
        item['sourceId'] = 'wikisource-classics-20261026'
        item['originalSource'] = {'platform': 'Wikisource', 'pages': used,
                                  'manifest': 'docs/古籍原文替换_2026-10-26/sources.json'}
        item['summary'] = f'收录《{item["title"]}》原文与部分白话译文。'
        reports.append({'id': item['id'], 'title': item['title'], 'oldPassages': len(old),
                        'newPassages': len(rows), 'sourceSections': len(chapter_list),
                        'oldHan': sum(len(norm(p['original'])) for p in old),
                        'newHan': sum(len(norm(p['original'])) for p in rows),
                        'translationsRetained': sum(bool(p['translation']) for p in rows),
                        'translationsPending': sum(bool(p.get('translation')) for p in unmatched),
                        'sourcePages': used})
        print(json.dumps(reports[-1], ensure_ascii=False), flush=True)
    if args.apply:
        OUT.mkdir(parents=True, exist_ok=True)
        backup = OUT / 'before_replacement.zip'
        if backup.exists():
            raise FileExistsError('Backup already exists; refusing an accidental second application')
        with zipfile.ZipFile(backup, 'x', zipfile.ZIP_DEFLATED) as z:
            for path in list(replacements) + [items_path, ROOT / 'assets/data/classical_lookup_index.json.gz']:
                z.write(path, path.relative_to(ROOT).as_posix())
        with zipfile.ZipFile(backup) as z:
            assert z.testzip() is None
        META.mkdir(parents=True, exist_ok=True)
        for name, value in [('sources.json', manifest), ('summary.json', reports), ('unmatched_previous_passages.json', pending)]:
            (META / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        for path, rows in replacements.items():
            path.write_text(json.dumps(rows, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        items_path.write_text(json.dumps(items, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print('Applied; backup:', backup)


if __name__ == '__main__':
    main()
