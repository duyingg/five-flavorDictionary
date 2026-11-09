"""Finish Qijing using a public-domain historical commentary for two old terms."""
import json
import shutil
from independent_annotation_install import ROOT, write_text


def main():
    docs = ROOT / 'docs/独立译注_2026-10-26'
    path = ROOT / 'assets/data/culture_passages/classic-qijing-shisanpian.json'
    catalog_path = ROOT / 'assets/data/culture_items_v2.json'
    backup = ROOT / 'output/independent_classic_annotations_20261026/qijing_finish'
    assert not backup.exists()
    backup.mkdir(parents=True)
    shutil.copyfile(path, backup / path.name)
    shutil.copyfile(catalog_path, backup / catalog_path.name)
    passages = json.loads(path.read_text(encoding='utf-8'))
    assert passages[111]['translation'] == ''
    translation = '比较筹数，多出而胜的一方，称为“溢”；双方所得路数相等，称为“芇”，也就是和局。'
    note = '“溢”本指满而有余。宋刘仲甫《棋诀》附《论棋诀要杂说》的古注，以棋路有多者为赢解释此句；“停路”是路数相当，“芇”指不胜不负、停局。原文“皆筹”的“皆”字及完整计筹程序仍有校勘问题，本稿依据这条公版古注译其比较有余的大意，不将它等同现代统一贴目制度。底本的“菳（金改巾）”是字形描述，此处释作芇，原文字段不改。古注核词来源：https://zh.wikisource.org/w/index.php?title=棋訣&oldid=519784 ，并非商业今译。'
    passages[111]['translation'] = translation
    passages[111]['translationSourceId'] = 'project-ai-independent-20261026'
    passages[111].pop('translationPreviousPassage', None)
    # Avoid making the victory/defeat silence injunction narrower than its old commentary.
    passages[105]['translation'] = '赢了不多言，输了也不轻语。能够振起廉洁谦让风气的，是君子；显露忿怒神色的，是小人。'
    records = []
    for name in ['棋经第一批译注与审校记录.json', '棋经第二批译注与审校记录.json', '棋经第三批译注与审校记录.json']:
        records.extend(json.loads((docs / name).read_text(encoding='utf-8')))
    record105 = next(x for x in records if x['passageIndex'] == 105)
    record105['translation'] = passages[105]['translation']
    record105['notes'] = '“胜不言，败不语”不只可以理解为胜不夸、败不怨。宋刘仲甫《棋诀》附古注解释为不轻泄胜败原因，使对手难测；本稿将正文译为不多言、不轻语，保留古注的谨言面向。下文另谈廉让与忿怒，是棋品评价。古注固定版本：https://zh.wikisource.org/w/index.php?title=棋訣&oldid=519784 。'
    records.append(dict(bookId='classic-qijing-shisanpian', passageIndex=111, original=passages[111]['original'],
                        translation=translation, notes=note, status='AI独立撰写，待人工审校', commercialReferences=[],
                        publicDomainLexicalReference=dict(author='刘仲甫（宋）', title='棋诀·论棋诀要杂说', oldid=519784)))
    records.sort(key=lambda x: x['passageIndex'])
    assert len(records) == 119 and [x['passageIndex'] for x in records] == list(range(119))
    write_text(path, json.dumps(passages, ensure_ascii=False, indent=2) + '\n')
    write_text(docs / '棋经十三篇全篇译注与审校记录.json', json.dumps(records, ensure_ascii=False, indent=2) + '\n')
    catalog = json.loads(catalog_path.read_text(encoding='utf-8'))
    item = next(x for x in catalog if x['id'] == 'classic-qijing-shisanpian')
    item['translationSourceId'] = 'project-ai-independent-20261026（119段独立译注，待人工审校；个别古词核对宋代公版古注）'
    item['summary'] = '收录《棋经十三篇》原文、AI独立白话译文与逐段注释；独立译注待人工审校。'
    item['notes'] = 'AI独立译注（2026-10-26），119段逐段覆盖，待人工审校。未以商业译注为参考；最后一段计筹词与谨言义核对宋代公版《棋诀》古注。疑字和古棋术语的解释边界随段注明，不把有译文等同于全部校勘问题已解决。\n\n' + '\n\n'.join(
        f'第{x["passageIndex"] + 1}段｜{x["original"]}\n{x["notes"]}' for x in records)
    write_text(catalog_path, json.dumps(catalog, ensure_ascii=False, indent=2) + '\n')
    print('Qijing complete independent draft: 119/119; reviewed silence injunction wording.')


if __name__ == '__main__':
    main()
