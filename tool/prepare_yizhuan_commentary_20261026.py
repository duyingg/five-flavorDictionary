"""Prepare attributed Zhouyi Zhengyi text without touching application assets."""
import collections
import hashlib
import json
import random
import re
from pathlib import Path
from urllib.parse import quote

from replace_classics_from_wikisource import ROOT, clean, source, norm
from wikisource_classics import cache_path

OUT = ROOT / 'docs/古籍译注全覆盖推进_2026-10-26'


def render(raw):
    unknown = set()
    def replace(match):
        parts = match[1].split('|')
        name = parts[0].strip().lower()
        content = '|'.join(parts[1:]).strip()
        if name in {'+', 'yw'}:
            return '\n【经】' + content + '\n'
        if name == '*':
            return '\n【注】' + content + '\n'
        if name == '批':
            return '\n' + content + '\n'
        if name in {'header', 'header2', 'pd-old', '十三經註疏', '周易注'}:
            return ''
        if name in {'另', '參', '参'}:
            return parts[1] if len(parts) > 1 else ''
        if name == 'lang':
            return parts[-1]
        if name == 'right':
            return content
        if name == '!':
            return parts[1] if len(parts) > 1 else '|'
        if name == 'pd/1996':
            return ''
        unknown.add(name)
        return '\n' + content + '\n'
    while '{{' in raw:
        updated = re.sub(r'\{\{((?:(?!\{\{|\}\}).)*)\}\}', replace, raw, flags=re.S)
        assert updated != raw, 'Unbalanced template'
        raw = updated
    assert not unknown, f'Unreviewed templates: {unknown}'
    text = clean(raw)
    text = re.sub(r'^\s*={1,6}\s*(.*?)\s*={1,6}\s*$', r'\n\1\n', text, flags=re.M)
    text = re.sub(r'^[:*]+', '', text, flags=re.M)
    return re.sub(r'\n{3,}', '\n\n', text).strip()


def main():
    top = source('周易正義')['wikitext']['*']
    titles = list(dict.fromkeys('周易正義/' + t for t in re.findall(r'\[\[/([^|\]]+)\|', top)))
    assert len(titles) == 98
    missing = [t for t in titles if not cache_path(t).exists()]
    if missing:
        print(json.dumps({'cached': len(titles)-len(missing), 'missing': missing}, ensure_ascii=False))
        return
    sections = []
    manifest = []
    for title in titles:
        data = source(title)
        raw = data['wikitext']['*']
        text = render(raw)
        # Short Shuo Gua sections are complete paragraphs, not empty pages.
        assert len(norm(text)) > 40, title
        assert '<pages' not in text and '{{' not in text and 'script' not in text.lower(), title
        sections.append({'title': title, 'text': text})
        manifest.append(dict(title=title, revision=data['revid'], url='https://zh.wikisource.org/wiki/'+quote(title),
                             fixedUrl='https://zh.wikisource.org/w/index.php?oldid='+str(data['revid']),
                             wikitextSha256=hashlib.sha256(raw.encode('utf-8')).hexdigest(),
                             textCharacters=len(text), license='CC BY-SA 4.0 for Wikisource editorial contributions; ancient underlying work public domain'))
    OUT.mkdir(exist_ok=True)
    for name, value in [('易传注疏分节.json', sections), ('易传注疏来源.json', manifest)]:
        (OUT/name).write_text(json.dumps(value, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    sample = random.Random(20261026).sample(list(range(len(sections))), 10)
    (OUT/'易传注疏抽检.json').write_text(json.dumps([
        dict(section=i+1, **sections[i], source=manifest[i]) for i in sample
    ], ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    print(json.dumps({'preparedSections': len(sections), 'characters':sum(len(s['text']) for s in sections), 'sampleSections':[i+1 for i in sample]}, ensure_ascii=False))


if __name__ == '__main__':
    main()
