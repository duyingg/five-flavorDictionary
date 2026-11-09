"""Install prepared ancient commentary through the existing appreciation field."""
import hashlib
import json
import zipfile
from pathlib import Path

from prepare_yizhuan_commentary_20261026 import OUT, ROOT


def main():
    path = ROOT / 'assets/data/culture_items_v2.json'
    backup = ROOT / 'output/culture_yizhuan_commentary_20261026/before_install.zip'
    assert not backup.exists(), 'Already applied; refuse to overwrite backup'
    sections = json.loads((OUT/'易传注疏分节.json').read_text(encoding='utf-8'))
    sources = json.loads((OUT/'易传注疏来源.json').read_text(encoding='utf-8'))
    assert len(sections) == len(sources) == 98
    old = path.read_bytes()
    before = json.loads(old)
    after = json.loads(old)
    item = next(i for i in after if i['id'] == 'classic-yizhuan')
    assert not item.get('appreciation')
    item['appreciation'] = ('《周易正义》：王弼、韩康伯注，孔颖达疏\n\n'
        '以下为历史注疏底本文字，依底本分节保留经、注、疏；包含六十四卦和系辞、说卦、序卦、杂卦。'
        '本书彖、象、文言的解释散见六十四卦各节，供与现用《易传》原文对照。'
        '这是古注赏析，不是现代白话译文；底本编排和字形不据此改写现用原文。\n\n'
        + '\n\n'.join(s['title']+'\n\n'+s['text'] for s in sections)
        + '\n\n来源：中文维基文库《周易正义》各页贡献者。编校贡献按CC BY-SA 4.0保留。\n'
        + '\n'.join(s['fixedUrl'] for s in sources))
    assert '{{' not in item['appreciation'] and '<pages' not in item['appreciation']
    for a, b in zip(before, after):
        if a['id'] == 'classic-yizhuan':
            assert {k:v for k,v in a.items() if k!='appreciation'} == {k:v for k,v in b.items() if k!='appreciation'}
        else:
            assert a == b
    backup.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(backup, 'x', zipfile.ZIP_DEFLATED) as archive:
        archive.writestr(path.relative_to(ROOT).as_posix(), old)
    path.write_text(json.dumps(after, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    report = dict(id=item['id'], sections=98, appreciationCharacters=len(item['appreciation']),
                  changedFields=['classic-yizhuan.appreciation'], backup=str(backup),
                  beforeSha256=hashlib.sha256(old).hexdigest(), afterSha256=hashlib.sha256(path.read_bytes()).hexdigest())
    (OUT/'易传古注实装核验.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(report, ensure_ascii=False))


if __name__ == '__main__':
    main()
