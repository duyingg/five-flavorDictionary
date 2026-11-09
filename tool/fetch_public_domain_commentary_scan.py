"""Fetch a named Commons public-domain scan, retaining official provenance."""
import argparse
import hashlib
import json
import urllib.parse
import urllib.request
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--title', required=True)
    parser.add_argument('--directory', type=Path, required=True)
    parser.add_argument('--filename', required=True)
    parser.add_argument('--record', type=Path, required=True)
    args = parser.parse_args()
    assert Path(args.filename).name == args.filename
    headers = {'User-Agent': 'WuweiDictionary/1.0 (public-domain source verification)'}
    params = urllib.parse.urlencode(dict(action='query', titles=args.title,
        prop='imageinfo', iiprop='url|extmetadata|size|mime|sha1|timestamp', format='json'))
    request = urllib.request.Request('https://commons.wikimedia.org/w/api.php?'+params, headers=headers)
    with urllib.request.urlopen(request, timeout=30) as response:
        data = json.load(response)
    page = next(iter(data['query']['pages'].values()))
    info = page['imageinfo'][0]
    assert info['extmetadata']['LicenseShortName']['value'] == 'Public domain', 'Unapproved source license'
    assert info['mime'] == 'application/pdf'
    args.directory.mkdir(parents=True, exist_ok=True)
    target = args.directory / args.filename
    if not target.exists():
        partial = target.with_suffix('.partial')
        assert not partial.exists(), 'Inspect existing partial download before retry'
        with urllib.request.urlopen(urllib.request.Request(info['url'], headers=headers), timeout=40) as response, partial.open('xb') as stream:
            while block := response.read(1024*1024):
                stream.write(block)
        partial.rename(target)
    raw = target.read_bytes()
    assert raw.startswith(b'%PDF-') and len(raw) == info['size']
    assert hashlib.sha1(raw).hexdigest() == info['sha1']
    record = dict(date='2026-10-26', file=str(target), bytes=len(raw),
        sha256=hashlib.sha256(raw).hexdigest(), commons=page,
        use='Historical scan for transcription and collation; not installed application text')
    for path in (args.directory / '来源.json', args.record):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(record, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    print(json.dumps({k:v for k,v in record.items() if k!='commons'}, ensure_ascii=False))


if __name__ == '__main__':
    main()
