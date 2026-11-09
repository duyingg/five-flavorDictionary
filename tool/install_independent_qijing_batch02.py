"""Install independently drafted translations; preserve original text and order."""
import json
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UPDATES = {
    0: ('万物的数目，都是从“一”开始推演的。', '本篇以古代数术观念解释棋盘构造，属于历史性的象征说明。'),
    1: ('棋盘上的交叉点，共有三百六十一个。', '“路”在这里指纵横线的交叉点，不是纵线或横线的条数。'),
    2: ('其中居中的那一点，是数目生发的枢纽：它占据中央，统摄四方。', '“一”在此对应棋盘中央的一点，即天元；“生数”是古代数术用语，译文保留其生发、推演的意思。'),
    3: ('其余三百六十点，用来象征周天的度数。', '这是作者采用的象数对应，不是现代天文学对一周天角度单位来历的考证。'),
    4: ('把它们分成四部分，用来象征四季。', '承接前句三百六十点的象征体系。'),
    5: ('每一部分各有九十点，用来象征一个季节的天数。', '“隅”在此指四个分区；作者按每季九十日作象征性的配合。'),
    6: ('最外一圈共有七十二点，用来象征一年里的七十二候。', '十九路棋盘的外围交叉点为十九乘四再减去重复计算的四角，即七十二点。“候”是古代划分时令的单位。'),
    7: ('棋子共有三百六十颗，白子、黑子各占一半，用来取法阴阳。', '“枯棋”字面及版本有待校勘；这里按后文“白黑相半”理解为棋子。所述子数是本篇记载，不用来限定现代围棋用具。'),
    8: ('棋盘纵横布线的盘面，叫作“枰”；线条之间的格子，叫作“罫”。', '“枰”通常指棋盘；“罫”指棋盘线道围成的格子，和交叉点不可混同。'),
    9: ('棋盘是方的，位置不动；棋子是圆的，可以落在盘上形成变化。', '“动”是与棋盘的静止相对而言，不表示围棋落下的棋子可以任意移动。'),
    10: ('从古至今，下棋所形成的棋局，没有完全相同的。', '这是作者强调棋局变化无穷的说法，并非经过穷举证明的数学结论。底本段末“《”与下一段连读。'),
    11: ('《传》说：“每天都要有所更新。”', '承接上一段末的书名号。本处只解释引语，不据残缺的分段另造完整出处。'),
    12: ('所以，思考应当深入，筹虑应当精细，借此探求一局棋为什么获胜、为什么失败，才能达到自己过去未曾达到的境地。', '“存虑精”强调思虑细密；“所未至”指此前未达到的理解或棋艺境界。'),
    13: ('下棋，要依靠合乎常理的布局建立局势，再根据变化灵活应对对手。因此，谋划先在心中确定，随后才在棋盘上形成相应的态势。', '“正”与“权”相对：前者重常规、正法，后者重因时制宜。“内”“外”在这里分别落在心中筹划与盘上局势。'),
    14: ('尚未交锋便能推算出胜势，是因为已经筹算到的有利条件多。', '“得算”不只是算出手数，也包含比较双方可凭借的条件。'),
    15: ('推算下来不能取胜，是因为筹算所得的有利条件少。', '承接前句，说明胜负判断与事前筹划的关系。'),
    16: ('已经交锋，却仍不知道胜负所趋，就是事先没有作好筹算。', '这是作者对缺少预判的批评，不意味着对局中必须能够确知最终结果。'),
    87: ('落子的手法，有称作冲、斡、绰、约、飞、关、劄、粘、顶、尖、觑、门、打、断、行、捺、立、点、聚、跷、夹、拶、避、刺、勒、扑、征、劫、持、杀、松、槃的。', '本段列举三十二个古代棋术名称，不在原文中逐一定义。部分名称仍沿用，部分古今含义未必一致；斡、绰、约、劄、松、槃等暂保留古称，不能仅据字面编造现代棋形解释。'),
}


def main():
    path = ROOT / 'assets/data/culture_passages/classic-qijing-shisanpian.json'
    catalog_path = ROOT / 'assets/data/culture_items_v2.json'
    backup = ROOT / 'output/independent_classic_annotations_20261026/batch02'
    assert not backup.exists(), 'Batch already installed; inspect instead of rerunning.'
    backup.mkdir(parents=True)
    shutil.copyfile(path, backup / path.name)
    shutil.copyfile(catalog_path, backup / catalog_path.name)
    passages = json.loads(path.read_text(encoding='utf-8'))
    records = []
    for index, (translation, note) in UPDATES.items():
        passage = passages[index]
        passage['translation'] = translation
        passage['translationSourceId'] = 'project-ai-independent-20261026'
        passage.pop('translationPreviousPassage', None)
        records.append(dict(bookId='classic-qijing-shisanpian', passageIndex=index,
                            original=passage['original'], translation=translation,
                            notes=note, status='AI独立撰写，待人工审校', commercialReferences=[]))
    path.write_text(json.dumps(passages, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    docs = ROOT / 'docs/独立译注_2026-10-26'
    (docs / '棋经第二批译注与审校记录.json').write_text(
        json.dumps(records, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    first = json.loads((docs / '棋经第一批译注与审校记录.json').read_text(encoding='utf-8'))
    all_records = sorted(first + records, key=lambda row: row['passageIndex'])
    catalog = json.loads(catalog_path.read_text(encoding='utf-8'))
    item = next(item for item in catalog if item['id'] == 'classic-qijing-shisanpian')
    assert not item.get('notes'), 'Preserve existing notes before appending.'
    item['notes'] = 'AI独立译注（2026-10-26），待人工审校。以下仅涵盖列出的段落；古称及底本疑字保留疑义。\n\n' + '\n\n'.join(
        f'第{row["passageIndex"] + 1}段｜{row["original"]}\n{row["notes"]}' for row in all_records)
    item['translation'] = passages[0]['translation']
    item['translationSourceId'] = '混合来源：24段为project-ai-independent-20261026；其余旧译仍为NiuTrans/Classical-Modern，未完成独立替换'
    catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Installed {len(records)} translations; published {len(all_records)} passage notes.')


if __name__ == '__main__':
    main()
