"""Install attributed source transcriptions into the existing appreciation field.

No application code, original passage, translation or pronunciation is changed.
"""
import argparse
import hashlib
import json
import re
import urllib.parse
import zipfile
from pathlib import Path

from replace_classics_from_wikisource import ROOT, clean, source

OUT = ROOT / 'docs/古注长文本实装_2026-10-26'
CATALOG = ROOT / 'assets/data/culture_items_v2.json'
GROUPS = [
    ('lunyu', '朱熹《论语集注》全十卷（含底本校记）',
     ['四書章句集註/論語集注卷' + n for n in '一二三四五六七八九十']),
    ('daxue', '朱熹《大学章句》（含章句本经文、传文与补传）', ['四書章句集註/大學章句']),
    ('zhongyong', '朱熹《中庸章句》', ['四書章句集註/中庸章句']),
    ('laozi', '王弼《老子道德经注》八十一章', ['道德經 (王弼本)']),
    ('sunzi-bingfa', '《十一家注孙子》十三篇（各家姓名保留于注中）',
     ['十一家注孫子/' + n + '篇' for n in ['計', '作戰', '謀攻', '形', '勢', '虛實', '軍爭', '九變', '行軍', '地形', '九地', '火攻', '用間']]),
    ('guiguzi', '《鬼谷子》三卷旧注及底本校案（旧题陶弘景注）', ['鬼谷子/卷01', '鬼谷子/卷02', '鬼谷子/卷03']),
    ('xinjing', '明宗泐、如玘《般若波罗蜜多心经注解》（含御制序）', ['般若波羅蜜多心經注解']),
]


def render_templates(raw):
    # Resolve innermost templates first; annotation text is retained verbatim.
    def convert(match):
        parts = match[1].split('|')
        name = parts[0].strip().lower()
        if name in {'annotate', '*'}:
            return '\n【注】' + '|'.join(parts[1:]).strip() + '\n【经文续】'
        if name in {'另', '參', '参'}:
            return parts[1] if len(parts) > 1 else ''
        if name == 'lang':
            return parts[-1]
        if name == 'left-right':
            return '\n'.join(parts[1:])
        return ''
    while '{{' in raw:
        updated = re.sub(r'\{\{((?:(?!\{\{|\}\}).)*)\}\}', convert, raw, flags=re.S)
        if updated == raw:
            raise ValueError('Unbalanced source template')
        raw = updated
    return raw


def render(title):
    data = source(title)
    raw = data['wikitext']['*']
    if title == '道德經 (王弼本)':
        raw = raw.split('=跋', 1)[0]
        assert len(re.findall(r'^==[^=\n]+章==', raw, re.M)) == 81
    text = clean(render_templates(raw))
    text = re.sub(r'^\s*={1,6}\s*(.*?)\s*={1,6}\s*$', r'\n\1\n', text, flags=re.M)
    text = re.sub(r'^\s*[*:]\s*', '', text, flags=re.M)
    text = re.sub(r'【经文续】\s*(?=【注】|$)', '', text)
    text = re.sub(r'\n[ \t\u3000]+', '\n', text)
    text = re.sub(r'\n{3,}', '\n\n', text).strip()
    if title.endswith('論語集注卷一'):
        text = text[text.index('學而第一'):]
    assert len(text) > 1000 and '{{' not in text and '<pages' not in text
    return text, data


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    catalog = json.loads(CATALOG.read_text(encoding='utf-8'))
    records = []
    for suffix, label, titles in GROUPS:
        sections, sources = [], []
        for title in titles:
            text, data = render(title)
            url = 'https://zh.wikisource.org/wiki/' + urllib.parse.quote(data.get('title', title).replace(' ', '_'), safe='/')
            sources.append({'title': title, 'revision': data.get('revid'), 'url': url,
                            'wikitextSha256': hashlib.sha256(data['wikitext']['*'].encode()).hexdigest()})
            sections.append(title + '\n\n' + text)
        item = next(x for x in catalog if x['id'] == 'classic-' + suffix)
        item['appreciation'] = label + '\n\n以下为古注底本文字，保留经文以供对照；【注】标示底本注文，【经文续】标示注文后续接的经文。底本校记随文保留。\n\n' + '\n\n'.join(sections) + '\n\n来源：维基文库\n' + '\n'.join(s['url'] for s in sources)
        records.append({'id': item['id'], 'label': label, 'characters': len(item['appreciation']), 'sources': sources})
    OUT.mkdir(parents=True, exist_ok=True)
    if args.apply:
        backup = ROOT / 'output/culture_ancient_appreciation_20261026/before_install.zip'
        if backup.exists():
            raise SystemExit('Backup already exists; refusing repeated apply')
        backup.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(backup, 'w', zipfile.ZIP_DEFLATED) as z:
            z.write(CATALOG, CATALOG.relative_to(ROOT).as_posix())
        CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    (OUT / 'sources.json').write_text(json.dumps(records, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(json.dumps({'applied': args.apply, 'books': len(records), 'characters': sum(x['characters'] for x in records)}, ensure_ascii=False))


if __name__ == '__main__':
    main()
