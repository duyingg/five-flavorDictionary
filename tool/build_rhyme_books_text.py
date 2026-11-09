"""Build text-only rhyme books. Standard library; sources remain unchanged."""
from pathlib import Path
import hashlib
import json
import re
import zipfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'transolute/韵书资源_2026-10-28'
DEST = ROOT / 'assets/data/rhyme_books'
EXPORT = ROOT / 'transolute/韵书整理文本_2026-10-29'
HAN = r'[\u3400-\u9fff\uf900-\ufaff\U00020000-\U0003347f]'
books, documents, generated = [], {}, set()


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')


def read(path):
    return (SOURCE / path).read_text(encoding='utf-8-sig')


def book(key, title, summary, url, version, license):
    value = dict(id=key, title=title, summary=summary, source=url, version=version,
                 license=license, sections=[])
    books.append(value)
    documents[key] = []
    return value


def textblock(kind, text):
    if kind == 'heading': text = re.sub(r'\s+', ' ', text)
    return dict(type=kind, text=text.strip())


def add_entries(blocks, entries):
    for i in range(0, len(entries), 24):
        blocks.append(dict(type='entries', items=entries[i:i+24]))


def char_entries(text):
    result = []
    for token in re.findall(HAN + r'|[〈（(][^〉）)]*[〉）)]', text):
        if re.fullmatch(HAN, token):
            result.append(dict(term=token, note=''))
        elif result:
            result[-1]['note'] += token.strip('〈〉（）()')
    return result


def section(b, title, blocks, group='', lookup=False):
    assert blocks and all(x.get('text') or x.get('items') or x.get('term') for x in blocks), title
    asset = f"assets/data/rhyme_books/{b['id']}/{len(b['sections']):03}.json"
    doc = dict(title=title, group=group, blocks=blocks)
    save(ROOT / asset, doc)
    generated.add((ROOT / asset).resolve())
    entry = dict(title=title, group=group, asset=asset,
                 count=sum(len(x.get('items', [])) + (1 if x['type'] in ('definition','gloss') else 0) for x in blocks))
    if lookup:
        entry['lookup'] = '\n'.join(x.get('term','')+' '+x.get('text', '') if x['type'] != 'entries' else
                                  ' '.join(e['term'] + ' ' + e['note'] for e in x['items']) for x in blocks)
    b['sections'].append(entry)
    documents[b['id']].append(doc)


def markdown_blocks(raw):
    raw = re.sub(r'<!--.*?-->', '', raw, flags=re.S)
    blocks, entries = [], []
    for line in raw.splitlines():
        line = line.strip()
        if not line or re.fullmatch(r'[-*]{3,}', line):
            continue
        if line == '[增補]':
            add_entries(blocks, entries)
            entries = []
            blocks.append(textblock('heading', '原转录增补字'))
            continue
        if line.startswith(('#', '>')):
            add_entries(blocks, entries)
            entries = []
            kind = 'heading' if line.startswith('#') else 'editorNote'
            blocks.append(textblock(kind, re.sub(r'^[#>]+\s*', '', line)))
        else:
            for cell in line.split('\t'):
                cell = cell.strip()
                if not cell:
                    continue
                if cell == '[增補]':
                    add_entries(blocks, entries)
                    entries = []
                    blocks.append(textblock('heading','原转录增补字'))
                    continue
                m = re.match(r'^([^（(]+)[（(](.*)[）)]$', cell)
                entry = dict(term=m[1].strip(), note=m[2].strip().replace('︒','。')) if m else dict(term=cell, note='')
                if '※' in entry['term']:
                    entry['term'] = entry['term'].replace('※','')
                    entry['note'] += '〔原转录标记，详校记〕'
                entries.append(entry)
    add_entries(blocks, entries)
    return blocks


wiki = ('署名原书作者及中文维基文库相关页贡献者；古籍原作公有领域；整理文本依 CC BY-SA 4.0 共享：'
        'https://creativecommons.org/licenses/by-sa/4.0/ 。本次去除网页导航，按韵部声调分节，未逐字校改。')
hantang = ('署名原书作者及 hantang/rhyme 整理者，CC BY-NC-SA 4.0：'
           'https://creativecommons.org/licenses/by-nc-sa/4.0/ 。字头与原注分列，转录校记另列，不擅自采纳校改。')
commit = '915d2895c0d615eff5f82ffb57a2b26169c5b924'
b = book('pingshui', '平水韵', '106 部 · 传统诗韵', 'https://zh.wikisource.org/wiki/平水韻',
         '维基文库修订 8264804；106 部完整韵字表，非历史刻本影印。', wiki)
for s in json.loads(read('机读字表_辅助/平水韵_106部_原文分部.json'))['rhymes']:
    blocks = []
    for part in re.split(r'(【詞】)', s['source_text']):
        if part == '【詞】': blocks.append(textblock('heading', '原表附列词韵字'))
        else: add_entries(blocks, char_entries(part))
    section(b, s['rhyme'], blocks, s['tone_section'], True)
assert len(b['sections']) == 106

b = book('cilin', '词林正韵', '三卷十九部 · 分声调列字与反切', 'https://github.com/hantang/rhyme',
         f'清戈载辑，翠薇花馆藏版三卷韵字正文；hantang/rhyme {commit}。', hantang)
volumes = re.split(r'^# 詞林正韻(卷[上中下])\s*$', read('02_词林正韵/戈载_词林正韵_整理文本.txt'), flags=re.M)
for v in range(1, len(volumes), 2):
    parts = re.split(r'^## (第[^\n]+部)\s*$', volumes[v+1], flags=re.M)
    for i in range(1, len(parts), 2):
        section(b, parts[i], markdown_blocks(parts[i+1]), volumes[v], True)
assert len(b['sections']) == 19

b = book('zhongyuan', '中原音韵', '全二卷 · 十九韵部及序例',
         'https://zh.wikisource.org/wiki/中原音韻_(四庫全書本)',
         '元周德清撰，四库全书本；来源页修订号见下载清单。', wiki)


def zy_raw(title):
    raw = read(f'03_中原音韵/中原音韵_四库全书本_{title}.txt')
    return raw[raw.index('\u200b'):].replace('\u200b', '').split('此作品在全世界都属于公有领域')[0].strip()


def prose(raw):
    return [textblock('body', ''.join(line.strip() for line in p.splitlines()))
            for p in re.split(r'\n\s*\n', raw) if p.strip()]


for title in ['提要', '中原音韻原序', '中原音韻起例']:
    section(b, title, prose(zy_raw(title)), '序例')
rhymes = '東鐘 江陽 支思 齊微 魚模 皆來 真文 寒山 桓歡 先天 蕭豪 歌戈 家麻 車遮 庚青 尤侯 侵尋 監咸 廉纎'.split()
parts = re.split(r'^((?:' + '|'.join(rhymes) + r')(?:〈[^〉]+〉)?)\s*$', zy_raw('卷上'), flags=re.M)
assert len(parts) == 39
for i in range(1, len(parts), 2):
    blocks, current = [], []
    for line in parts[i+1].splitlines():
        line = line.strip()
        if line in ('平聲', '隂', '陰', '陽', '上聲', '去聲') or line.startswith('入聲作'):
            add_entries(blocks, char_entries(''.join(current)))
            current = []
            blocks.append(textblock('heading', {'隂':'阴平', '陰':'阴平', '陽':'阳平'}.get(line, line)))
        elif line and line != '中原音韻巻上': current.append(line)
    add_entries(blocks, char_entries(''.join(current)))
    section(b, parts[i], blocks, '卷上', True)
section(b, '正语作词起例', prose(zy_raw('卷下')), '卷下')
section(b, '中原音韻後序', prose(zy_raw('中原音韻後序')), '后序')

b = book('shiyun', '佩文诗韵释要', '五卷一百零六韵 · 字头与原注', 'https://github.com/hantang/rhyme',
         f'1936 年上海中华书局四部备要本；hantang/rhyme {commit}。', hantang)
parts = re.split(r'^### ([^\n]+)\s*$', read('04_佩文诗韵释要/佩文诗韵释要_整理文本.txt'), flags=re.M)
for i in range(1, len(parts), 2):
    n = (i-1)//2
    tone = next(t for limit,t in zip([15,30,59,89,106], ['上平声','下平声','上声','去声','入声']) if n < limit)
    body = re.sub(r'^#{1,2} .+卷[一二三四五]|^## .+', '', parts[i+1], flags=re.M)
    blocks = []
    for x in markdown_blocks(body):
        if x['type']=='entries':
            blocks.extend(dict(type='gloss',term=e['term'],text=e['note']) for e in x['items'])
        else: blocks.append(x)
    section(b, re.sub(r'（.*?）', '', parts[i]).strip(), blocks, tone, True)
assert len(b['sections']) == 106

def yunfu_blocks(raw):
    lines = [l.rstrip() for l in raw.splitlines() if l.strip()]
    lines = [l for l in lines if not re.match(r'^\s*(欽定四庫全書|御定佩文韻府卷)', l)]
    headers = [l.strip() for l in lines if re.match(r'^\s*(?:上平聲|下平聲|上聲|去聲|入聲)\s+[一二三四五六七八九十]+\S*韻', l)]
    lines = [l for l in lines if l.strip() not in headers]
    text = ''.join(l.strip() for l in lines).replace('/','')
    blocks = [textblock('heading',headers[0])] if headers else []
    cursor = 0
    while cursor < len(text):
        start = text.find('(',cursor)
        if start < 0:
            if text[cursor:].strip(): blocks.append(textblock('body',text[cursor:]))
            break
        depth, end = 1, start+1
        while end < len(text) and depth:
            if text[end]=='(': depth += 1
            elif text[end]==')': depth -= 1
            end += 1
        if depth:
            blocks.append(textblock('body',text[cursor:]))
            break
        label = text[cursor:start].strip()
        category = re.match(r'^(韻藻|增韻|增對|對語|摘句|補藻)',label)
        if category:
            blocks.append(textblock('heading',category[1]))
            label = label[len(category[1]):]
        if label and len(label)<=24:
            blocks.append(dict(type='definition',term=label,text=text[start+1:end-1]))
        else:
            blocks.append(textblock('body',text[cursor:end]))
        cursor = end
    return blocks


b = book('yunfu', '御定佩文韵府', '一百零六卷 · 韵字、词藻与典故', 'https://github.com/kanripo/KR3k0059',
         '文渊阁四库全书本；c1beb4face831f092bb20d5e4a1abb20ea2d891e。',
         '古籍原作公有领域；来源仓库未见单独 LICENSE，数字整理文本单独授权未确认。')
with zipfile.ZipFile(SOURCE/'05_御定佩文韵府/御定佩文韵府_KR3k0059_原始仓库.zip') as z:
    names = sorted(n for n in z.namelist() if re.search(r'/KR3k0059_\d{3}\.txt$', n))
    assert len(names) == 889
    for name in names:
        raw = z.read(name).decode('utf-8-sig')
        title = re.search(r'^#\+PROPERTY: JUAN (.+)$', raw, re.M)[1].strip()
        m = re.match(r'卷[一二三四五六七八九十百]+', title)
        group = m[0] if m else '卷首'
        raw = re.sub(r'^#.*\n?', '', raw, flags=re.M).replace('¶','')
        blocks = []
        pages = re.split(r'<pb:[^>]+>', raw)
        for page in pages if ('目録' in title or group=='卷首') else []:
            lines = [l.rstrip() for l in page.splitlines() if l.strip()]
            lines = [l for l in lines if not re.match(r'^\s*(欽定四庫全書|御定佩文韻府卷)', l)]
            if lines: blocks.append(textblock('body', ''.join(l.strip() for l in lines).replace('/','')))
        if not blocks:
            blocks = yunfu_blocks(''.join(pages))
        section(b, title, blocks, group)

docx = SOURCE/'06_中华通韵/中华通韵_试行稿_原始.docx'
with zipfile.ZipFile(docx) as z: root = ET.fromstring(z.read('word/document.xml'))
ns = {'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
rows = [''.join(t.text or '' for t in p.findall('.//w:t',ns)).strip() for p in root.findall('.//w:body//w:p',ns)]
text = '\n'.join(s for s in rows if s)
rhymetext, notetext = text.split('7．韵字表',1)[1].split('注 释',1)
notes = {}
for line in notetext.splitlines():
    m = re.match(r'^(.)(\d+)\s*[：:]\s*(.+)$', line.strip())
    if m: notes[m[2]] = m[3]
assert len(notes) == 41
b = book('tongyun', '中华通韵', '试行稿文本 · 十五主韵及附韵“儿”', 'https://github.com/hantang/rhyme',
         f'中华诗词学会起草；Word 试行稿，封面 GF 0000－2019、日期占位符；hantang/rhyme {commit}。'
         '不冒充 GF 0022—2019 扫描本的逐字校定版。', '公开试行稿转录，署名起草单位，未宣称额外再发布授权。')
intro = text[text.index('前  言'):text.index('6．韵部表')]
section(b, '前言与使用规则', [textblock('heading' if re.match(r'^(前  言|[1-5]．|3\.[123])',l) else 'body',l)
                             for l in intro.splitlines() if l.strip()], '说明')
table = root.find('.//w:body/w:tbl',ns)
cells = [re.sub(r'\s+', ' ', ''.join(t.text or '' for t in c.findall('.//w:t',ns))).strip()
         for c in table.findall('.//w:tc',ns)]
ordered = ['一啊','二喔','三鹅','四衣','五乌','六迂','七哀','八欸','九熬','十欧','十一安','十二恩','十三昂','十四英','十五雍']
table_rows = {}
for cell in cells:
    for title in ordered:
        if cell.startswith(title):
            table_rows[title] = cell[len(title):].strip().replace('iaua','ia ua')
table_blocks = [dict(type='definition',term=title,text=table_rows[title]) for title in ordered]
table_blocks.append(dict(type='definition',term='附：儿',text='er（儿韵）'))
section(b,'韵部总表',table_blocks,'说明')
parts = re.split(r'^((?:[一二三四五六七八九十]+[啊喔鹅衣乌迂哀欸熬欧安恩昂英雍]|附：儿)[^\n]+)\s*$', rhymetext, flags=re.M)
assert len(parts) == 33
unique = set()
for i in range(1,len(parts),2):
    title = parts[i].split()[0]
    blocks, pending = [textblock('note',parts[i][len(title):])], []
    for line in parts[i+1].splitlines():
        m = re.match(r'^(阴平|阳平|上声|去声)\s*(.*)$',line.strip())
        if m:
            add_entries(blocks,pending)
            pending = []
            blocks.append(textblock('heading',m[1]))
            line = m[2]
        for glyph,ref in re.findall('('+HAN+r')(\d*)',line):
            pending.append(dict(term=glyph,note=notes[ref] if ref else ''))
            unique.add(glyph)
    add_entries(blocks,pending)
    section(b,title,blocks,'附韵' if title=='附：儿' else '主韵',True)
assert len(unique) == 7730
section(b,'字形注释',[textblock('body',re.sub(r'^(.)\d+\s*[：:]\s*',r'\1：',l)) for l in notetext.splitlines() if l.strip()],'附注')

save(DEST/'catalog.json',dict(schema=2,books=books))
generated.add((DEST/'catalog.json').resolve())
EXPORT.mkdir(parents=True,exist_ok=True)
for b in books:
    save(EXPORT/(b['title']+'.json'),dict(b,sections=documents[b['id']]))
    lines = [b['title'],b['version'],'来源：'+b['source'],b['license'],'']
    for s in documents[b['id']]:
        lines += ['', '【'+s['group']+' · '+s['title']+'】']
        for x in s['blocks']:
            if x['type']=='entries': lines.append('　'.join(e['term']+('（'+e['note']+'）' if e['note'] else '') for e in x['items']))
            elif x['type'] in ('definition','gloss'): lines.append(x['term']+('：'+x['text'] if x['text'] else ''))
            else: lines.append(('〔转录者校记〕' if x['type']=='editorNote' else '')+x['text'])
    (EXPORT/(b['title']+'.txt')).write_text('\n'.join(lines)+'\n',encoding='utf-8')

manifest = ROOT/'docs/韵书资源实装_2026-10-29_文件清单.json'
if manifest.exists():
    for old in json.loads(manifest.read_text(encoding='utf-8')):
        path = (ROOT/old['path']).resolve()
        assert path.is_relative_to(DEST.resolve()),path
        if path not in generated and path.is_file(): path.unlink()
save(manifest,[dict(path=p.relative_to(ROOT).as_posix(),bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest()) for p in sorted(generated)])
print([(b['id'],len(b['sections'])) for b in books])
print('Tongyun:',len(unique),'unique glyphs;',len(notes),'notes')
