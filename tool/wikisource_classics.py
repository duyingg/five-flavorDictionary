"""Fetch pinned Wikisource revisions; keep downloaded pages in shared cache.

This command only fetches sources. Import decisions are made separately.
"""
import argparse
import concurrent.futures
import hashlib
import json
import re
import sys
import time
import urllib.parse
import urllib.request
import urllib.error
from html.parser import HTMLParser
from pathlib import Path

CACHE = Path('D:/ChatGPT/dependence/cache/web/wuwei_dictionary/wikisource_20261026')
TOPS = ['論語', '大學', '中庸', '易傳', '道德經', '孫子兵法', '鬼谷子',
        '棋經', '三字經', '弟子規', '千字文', '般若波羅蜜多心經 (玄奘)',
        '四書章句集註/論語集注卷一', '四書章句集註/大學章句',
        '四書章句集註/中庸章句', '道德經 (王弼本)', '十一家注孫子']


class Node:
    def __init__(self, tag='', attrs=(), parent=None):
        self.tag, self.attrs, self.parent, self.children = tag, dict(attrs), parent, []

    def text(self):
        if self.tag in ('script', 'style', 'sup'):
            return ''
        if set(self.attrs.get('class', '').split()) & {'mw-editsection', 'noprint', 'reference', 'toc'}:
            return ''
        if self.tag == 'br':
            return '\n'
        return ''.join(c if isinstance(c, str) else c.text() for c in self.children)

    def walk(self):
        yield self
        for child in self.children:
            if isinstance(child, Node):
                yield from child.walk()


class DOM(HTMLParser):
    def __init__(self, html):
        super().__init__(convert_charrefs=True)
        self.root = self.current = Node()
        self.feed(html)

    def handle_starttag(self, tag, attrs):
        n = Node(tag, attrs, self.current)
        self.current.children.append(n)
        if tag not in {'br', 'hr', 'img', 'input', 'meta', 'link', 'wbr', 'source'}:
            self.current = n

    def handle_endtag(self, tag):
        n = self.current
        while n.parent:
            if n.tag == tag:
                self.current = n.parent
                break
            n = n.parent

    def handle_data(self, data):
        self.current.children.append(data)


def cache_path(title):
    return CACHE / (hashlib.sha256(title.encode()).hexdigest()[:16] + '.json')


def fetch(title):
    path = cache_path(title)
    if path.exists():
        return json.loads(path.read_text(encoding='utf-8'))
    params = urllib.parse.urlencode({'action': 'parse', 'page': title,
                                    'prop': 'text|wikitext|links|sections|revid', 'format': 'json'})
    req = urllib.request.Request('https://zh.wikisource.org/w/api.php?' + params,
                                 headers={'User-Agent': 'WuweiDictionary/1.0 (public-domain text collation)'})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=35) as response:
                data = json.load(response)
            if 'error' in data:
                raise ValueError(data['error'])
            CACHE.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
            return data
        except urllib.error.HTTPError as e:
            if e.code == 429:
                delay = max(10, int(e.headers.get('Retry-After', '15')))
                print('Rate limited; waiting', delay, 'seconds', flush=True)
                time.sleep(min(delay, 55))
            if attempt == 2:
                raise
        except Exception:
            if attempt == 2:
                raise
            time.sleep(1 + attempt)


def blocks(data):
    dom = DOM(data['parse']['text']['*'])
    return [(n.tag, n.text().strip()) for n in dom.root.walk()
            if n.tag in {'p', 'h2', 'h3', 'h4', 'li'} and n.text().strip()]


def fetch_hexagrams():
    top = fetch('易傳')['parse']['wikitext']['*']
    titles = list(dict.fromkeys(t for t in re.findall(r'\[\[(周易/[^|\]]+)\|', top)
                               if t.split('/')[-1] not in {'彖', '大象', '小象', '文言'}))
    assert len(titles) == 64, len(titles)
    missing = [t for t in titles if not cache_path(t).exists()]
    for offset in range(0, len(missing), 32):
        batch = missing[offset:offset + 32]
        params = urllib.parse.urlencode({'action': 'query', 'prop': 'revisions',
                                        'titles': '|'.join(batch), 'rvprop': 'ids|timestamp|content',
                                        'rvslots': 'main', 'format': 'json', 'redirects': 1,
                                        'converttitles': 1})
        req = urllib.request.Request('https://zh.wikisource.org/w/api.php?' + params,
                                     headers={'User-Agent': 'WuweiDictionary/1.0 (text verification)'})
        with urllib.request.urlopen(req, timeout=50) as response:
            data = json.load(response)
        aliases = {x['from']: x['to'] for key in ('normalized', 'converted', 'redirects')
                   for x in data['query'].get(key, [])}
        for page in data['query']['pages'].values():
            if 'revisions' not in page:
                raise ValueError(page)
            rev = page['revisions'][0]
            result = {'parse': {'title': page['title'], 'revid': rev['revid'],
                                'wikitext': {'*': rev['slots']['main']['*']},
                                'text': {'*': ''}, 'links': [], 'sections': []},
                      'timestamp': rev['timestamp'], 'query_response': True}
            cache_path(page['title']).write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
            for alias in batch:
                resolved = alias
                while resolved in aliases:
                    resolved = aliases[resolved]
                if resolved == page['title']:
                    cache_path(alias).write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
        print('Fetched hexagrams', offset + len(batch), '/', len(missing), flush=True)
        time.sleep(5)


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    parser = argparse.ArgumentParser()
    parser.add_argument('titles', nargs='*')
    parser.add_argument('--hexagrams', action='store_true')
    args = parser.parse_args()
    if args.hexagrams:
        fetch_hexagrams()
        return
    for title in args.titles or TOPS:
        cached = cache_path(title).exists()
        try:
            data = fetch(title)['parse']
            print(title, 'rev', data['revid'], 'chars', len(data['wikitext']['*']), flush=True)
            print(' LINKS', [l['*'] for l in data['links'] if l['ns'] == 0 and
                             (l['*'].startswith(title + '/') or title in l['*'])][:90], flush=True)
        except Exception as e:
            print('ERROR', title, str(e), flush=True)
        if not cached:
            time.sleep(5)


if __name__ == '__main__':
    main()
