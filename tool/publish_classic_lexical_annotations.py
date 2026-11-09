"""Publish explicitly authored lexical senses and source bindings without changing app code."""
import argparse
from collections import defaultdict
import hashlib
import json
from pathlib import Path
import re
import shutil

from classic_annotation_books import REFERENCES, REFERENCE_NOTES
from classic_annotation_vocabulary import VOCABULARY
from classic_annotation_qijing import VOCABULARY as QIJING_VOCABULARY, REFERENCES as QIJING_REFERENCES, TEXTUAL_NOTES as QIJING_TEXTUAL_NOTES
from classic_annotation_sunzi import VOCABULARY as SUNZI_VOCABULARY, REFERENCES as SUNZI_REFERENCES, TEXTUAL_NOTES as SUNZI_TEXTUAL_NOTES
from classic_annotation_laozi import VOCABULARY as LAOZI_VOCABULARY, REFERENCES as LAOZI_REFERENCES, TEXTUAL_NOTES as LAOZI_TEXTUAL_NOTES
from classic_annotation_guigu import VOCABULARY as GUIGU_VOCABULARY, REFERENCES as GUIGU_REFERENCES, TEXTUAL_NOTES as GUIGU_TEXTUAL_NOTES
from classic_annotation_yizhuan import VOCABULARY as YIZHUAN_VOCABULARY, REFERENCES as YIZHUAN_REFERENCES, TEXTUAL_NOTES as YIZHUAN_TEXTUAL_NOTES
from classic_annotation_lunyu import VOCABULARY as LUNYU_VOCABULARY, REFERENCES as LUNYU_REFERENCES, TEXTUAL_NOTES as LUNYU_TEXTUAL_NOTES
from independent_annotation_install import ROOT, write_text
from revise_classic_lexical_notes import simp

BASE = ROOT / 'data/classic_annotations'
DOCS = ROOT / 'docs/独立译注_2026-10-26'
REVISED = DOCS / '字词注释修订'
BACKUP = ROOT / 'output/independent_classic_annotations_20261026/before_lexical_revision'
REFERENCES['棋经十三篇'] = QIJING_REFERENCES
REFERENCE_NOTES['棋经十三篇'] = QIJING_TEXTUAL_NOTES
REFERENCES['孙子兵法'] = SUNZI_REFERENCES
REFERENCE_NOTES['孙子兵法'] = SUNZI_TEXTUAL_NOTES
REFERENCES['老子'] = LAOZI_REFERENCES
REFERENCE_NOTES['老子'] = LAOZI_TEXTUAL_NOTES
REFERENCES['鬼谷子'] = GUIGU_REFERENCES
REFERENCE_NOTES['鬼谷子'] = GUIGU_TEXTUAL_NOTES
REFERENCES['易传'] = YIZHUAN_REFERENCES
REFERENCE_NOTES['易传'] = YIZHUAN_TEXTUAL_NOTES
REFERENCES['论语'] = LUNYU_REFERENCES
REFERENCE_NOTES['论语'] = LUNYU_TEXTUAL_NOTES
# Expanded grammatical/allusive expressions, not traditional/simplified aliases.
LOCATING_PHRASES = {
    '慎独#独处自守': ['慎其独'],
    '切磋琢磨#修养学问': ['如切如磋', '如琢如磨'],
    '正心#端正心意': ['正其心'],
    '蛮貊#南北族群旧称': ['蛮貃', '蛮貊'],
    '厚往薄来#厚赠薄受': ['厚往而薄来'],
    '墨悲丝染#素丝染色': ['墨悲丝'],
    '温凊#冬温夏凉': ['温清'],
    '林皋#林野高地': ['林睾'],
    '两疏#疏广疏受': ['两䟽'],
    '操#操守': ['撡', '操'],
    '杜稿#杜度草书': ['杜稾', '杜稿'],
    '钜野#古泽名': ['巨野', '钜野'],
    '绵邈#绵远': ['緜邈', '绵邈'],
    '宋齐梁陈#南朝四朝': ['宋齐', '梁陈'],
    '择邻#孟母迁居': ['择隣', '择邻'],
    '勖#勉励': ['勗', '勖'],
    '芇#和局': ['菳（金改巾）'],
    '众寡#力量多寡': ['众', '寡'],
    '此之谓#宾语前置': ['此之谓', '是之谓'],
    '迂直#曲折径直': ['迂直', '迂', '直'],
    '诸刿#勇士省称': ['诸、刿'],
    '箕壁翼轸#四宿': ['箕、壁、翼、轸'],
    '和光同尘#敛锋合世': ['和其光', '同其尘'],
    '绵绵#连续不绝': ['緜緜', '绵绵'],
    '敝#衰旧': ['敝', '蔽'],
    '唯阿#应声缓急': ['唯', '阿'],
    '窈冥#深远幽暗': ['窈', '冥'],
    '瑕谪#过失可责处': ['瑕讁', '瑕谪'],
    '孤寡不谷#君主谦称': ['孤', '寡', '不谷'],
    '阴阳#相对属性变化': ['阴', '阳'],
    '亭毒#成就养育': ['亭之毒之'],
    '权衡#衡量轻重': ['权衡', '权𢖍'],
    '关#控制出入': ['关', '闗'],
    '德#德行': ['德', '徳'],
    '反覆#往复参验': ['反', '覆'],
    '敛#收束': ['敛', '歛'],
    '微#细小征兆': ['微', '㣲'],
    '圆方#通变定则': ['圆', '方'],
    '去就#离去趋附': ['去', '就'],
    '阴#隐蔽方面': ['阴', '隂'],
    '阴德#隐微恩惠': ['阴德', '隂徳'],
    '朕#征兆': ['朕', '眹'],
    '岨险#险阻地势': ['岨险', '岨嶮'],
    '量权#衡量力量': ['量权', '量天下之权'],
    '揣情#推察情意': ['揣情', '揣诸侯之情'],
    '谄#曲意取悦': ['谄', '謟'],
    '悉听#充分察听': ['悉听', '悉聴'],
    '符验#符合验证': ['符验', '符騐'],
    '众口铄金#众言销金': ['众口铄金', '衆口爍金'],
    '奇#出常变法': ['奇', '竒'],
    '符应#相符回应': ['符应', '符而应之'],
    '阳德#显施恩惠': ['阳德', '阳徳'],
    '阴贼#暗中损害': ['阴贼', '隂贼'],
    '长目飞耳#远察广听': ['长目', '飞耳'],
    '参会#参合会通': ['参会', '參㑹'],
    '神策#精妙谋策': ['神策', '神䇿'],
    '唱和#倡起响应': ['唱', '和'],
    '损兑#审慎决言': ['损兑', '損兊'],
    '仞#古代长度单位': ['仞', '仭'],
    '郄#间隙嫌隙': ['郄', '㕁'],
    '商角徵羽宫#五声音名': ['商', '角', '徵', '羽', '宫'],
    '款款#诚恳': ['款款', '欵欵'],
    '腾#张扬言辞': ['腾', '滕'],
    '先天后天#先后天时': ['先天', '后天'],
    '直内方外#内正外宜': ['直内', '方外'],
    '天数地数#天地数象': ['天', '地'],
    '十八变#十八次变法': ['十有八变'],
    '河图洛书#河洛图书传说': ['河出图', '洛出书'],
    '立象尽意#设象达意': ['立象以尽意'],
    '佑#帮助': ['佑', '祐'],
    '杵臼#舂捣器具': ['杵', '臼'],
    '阳卦#三男卦': ['阳卦', '阳一君'],
    '阴卦#三女卦': ['阴卦', '阴二君'],
    '奇偶#奇数偶数': ['奇', '偶'],
    '蒺藜#有刺植物': ['蒺藜', '蒺蔾'],
    '初上#初爻上爻': ['初', '上'],
    '悔吝#悔恨困憾': ['悔', '吝'],
    '长男长女#三男三女': ['长男', '长女', '中男', '中女', '少男', '少女'],
    '慎终追远#谨丧追祭': ['慎终追远', '愼终追远'],
    '举直错枉#举用正直': ['举直错诸枉', '擧直错诸枉'],
    '輗軏#车辕连接木销': ['輗', '軏'],
    '告朔#告祭月朔': ['告朔', '吿朔'],
    '颠沛#困顿流离': ['颠沛', '顚沛'],
    '缧绁#系囚绳索': ['缧绁', '縲絏'],
    '清#清正': ['清', '淸'],
    '伯夷叔齐#商末周初隐贤': ['伯夷', '叔齐'],
    '卫君#卫出公辄': ['卫君', '衞君'],
    '怪力乱神#非常之事': ['怪、力、乱、神'],
    '意必固我#臆断固执': ['毋意', '毋必', '毋固', '毋我'],
    '饐餲#食物败味': ['饐', '餲'],
    '先进后进#前后辈礼乐': ['先进', '后进'],
    '升堂入室#学问进境': ['升堂', '入于室'],
    '鞟#去毛之皮': ['鞟', '鞹'],
    '君君臣臣#各尽名分': ['君君', '臣臣', '父父', '子子'],
    '卫#卫国': ['卫', '衞'],
    '骈邑#齐国邑名': ['骈邑', '騈邑'],
    '卫灵公#卫君元': ['卫灵公', '衞灵公'],
    '上达下达#向上向下之学': ['上达', '下达'],
    '为己为人#修己求名': ['为己', '为人'],
    '杀身成仁#舍生成仁': ['杀身以成仁'],
    '夏时#夏代历法': ['夏之时'],
    '举#荐用': ['举', '擧'],
    '大受小知#大任小能': ['大受', '小知'],
    '怀宝迷邦#藏才任乱': ['怀其宝而迷其邦'],
    '上知下愚#古代资质分类': ['上知', '下愚'],
    '兴观群怨#诗的作用': ['可以兴', '可以观', '可以群', '可以怨'],
    '患得患失#忧得失': ['患得', '患失'],
    '朱紫#正间色象': ['朱', '紫'],
    '长沮桀溺#古隐者': ['长沮', '桀溺'],
    '虞仲夷逸#古隐者': ['虞仲', '夷逸'],
    '亚饭三饭四饭#乐师职任': ['亚饭', '三饭', '四饭'],
    '文武#周文武王': ['文武', '文、武'],
    '丧祭#丧礼祭礼': ['丧', '祭'],
    '五美四恶#从政分类': ['五美', '四恶'],
}
TEXTUAL_VARIANTS = {'温凊#冬温夏凉', '林皋#林野高地', '芇#和局', '敝#衰旧'}
ORTHOGRAPHIC_VARIANTS = {'两疏#疏广疏受', '操#操守', '杜稿#杜度草书', '钜野#古泽名', '绵邈#绵远', '择邻#孟母迁居', '勖#勉励', '绵绵#连续不绝', '瑕谪#过失可责处'}
ORTHOGRAPHIC_VARIANTS.update({'关#控制出入', '德#德行', '敛#收束', '微#细小征兆', '阴#隐蔽方面', '阴德#隐微恩惠', '朕#征兆', '岨险#险阻地势', '谄#曲意取悦', '悉听#充分察听', '符验#符合验证', '奇#出常变法', '阳德#显施恩惠', '阴贼#暗中损害', '参会#参合会通', '神策#精妙谋策', '损兑#审慎决言', '仞#古代长度单位', '郄#间隙嫌隙', '款款#诚恳'})
TEXTUAL_VARIANTS.update({'权衡#衡量轻重', '众口铄金#众言销金'})
ORTHOGRAPHIC_VARIANTS.update({'腾#张扬言辞', '佑#帮助', '蒺藜#有刺植物'})
ORTHOGRAPHIC_VARIANTS.update({'慎终追远#谨丧追祭', '告朔#告祭月朔', '颠沛#困顿流离', '缧绁#系囚绳索', '清#清正', '卫君#卫出公辄', '鞟#去毛之皮', '卫#卫国', '骈邑#齐国邑名', '卫灵公#卫君元', '举#荐用'})


def read_json(path, default=None):
    return json.loads(path.read_text(encoding='utf-8')) if path.exists() else default


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    write_text(path, json.dumps(value, ensure_ascii=False, indent=2) + '\n')


def digest(text):
    return hashlib.sha256(text.encode('utf-8')).hexdigest()[:16]


def parse_vocabulary():
    result = {}
    for line in (VOCABULARY + '\n' + QIJING_VOCABULARY + '\n' + SUNZI_VOCABULARY + '\n' + LAOZI_VOCABULARY + '\n' + GUIGU_VOCABULARY + '\n' + YIZHUAN_VOCABULARY + '\n' + LUNYU_VOCABULARY).strip().splitlines():
        if not line.strip():
            continue
        key, kind, definition = line.split('|', 2)
        assert key not in result, key
        term, label = key.split('#', 1)
        assert definition.strip() and len(term) <= 12
        assert not re.search('本句|本段|本篇|此处|承上|本稿|作者在这里|收束全|现代应|不能据此', definition), key
        result[key] = dict(headword=term, senseKey=label, kind=kind, definition=definition)
    return result


def refresh_published_views(catalog, library, vocabulary):
    """One definition change refreshes every published quotation, keeping sense IDs fixed."""
    entries = {e['entryId']: e for e in library['entries']}
    senses = {}
    for entry in library['entries']:
        for sense in entry['senses']:
            key = entry['headword'] + '#' + sense['senseKey']
            if key in vocabulary and sense.get('active', True):
                sense['definition'] = vocabulary[key]['definition']
            senses[sense['senseId']] = entry, sense
    for item in catalog:
        path = BASE / 'references' / f'{item["id"]}.json'
        if not path.exists():
            continue
        refs = read_json(path)
        grouped = defaultdict(list)
        used = defaultdict(list)
        for ref in refs:
            grouped[ref['passageIndex']].append(ref)
            if ref['senseId'] not in used[ref['entryId']]:
                used[ref['entryId']].append(ref['senseId'])
        records_path = DOCS / f'{item["title"]}全篇译注与审校记录.json'
        records = read_json(records_path)
        for i, record in enumerate(records):
            record['lexicalReferenceIds'] = [ref['referenceId'] for ref in grouped[i]]
            record['notes'] = '\n'.join(f'“{senses[r["senseId"]][0]["headword"]}”〔义项{senses[r["senseId"]][1]["senseNumber"]}〕：{senses[r["senseId"]][1]["definition"]}' for r in grouped[i])
            for note in record.get('textualNotes', []):
                record['notes'] += '\n【文献校记】' + note
        lines = []
        for entry_id, sense_ids in used.items():
            entry = entries[entry_id]
            native = next((o['surface'] for ref in refs if ref['entryId'] == entry_id
                           for o in ref['occurrences'] if o['relation'] in ('literal', 'orthographicVariant')), entry['headword'])
            meanings = ' '.join(f'〔义项{senses[sid][1]["senseNumber"]}〕{senses[sid][1]["definition"]}'
                                for sid in sorted(sense_ids, key=lambda sid: senses[sid][1]['senseNumber']))
            lines.append(f'({len(lines)+1}) “{native}”：{meanings}')
        for i, record in enumerate(records):
            for note in record.get('textualNotes', []):
                lines.append(f'({len(lines)+1}) 【文献校记·第{i+1}段】：{note}')
        item['notes'] = '\n'.join(lines)
        save(records_path, records)


def reconcile_known_duplicate(library):
    """Keep the earliest number and redirect a duplicated wording of 靡=无."""
    redirects = {}
    for entry in library['entries']:
        if entry['headword'] != '靡':
            continue
        old = next((s for s in entry['senses'] if s['senseKey'] == '无不'), None)
        later = next((s for s in entry['senses'] if s['senseKey'] == '没有'), None)
        if old:
            old['senseKey'] = '没有'
            if later and later is not old:
                later.update(senseKey='没有-已并入旧号', active=False, redirectSenseId=old['senseId'],
                             status='同义重复合并，旧号保留', reason='措辞差别不是新义项')
                redirects[later['senseId']] = old
                for evidence in later['sourceEvidence']:
                    if evidence not in old['sourceEvidence']:
                        old['sourceEvidence'].append(evidence)
    known_merges = {'乐': ('喜爱山水', '乐于'), '校': ('比较衡量', '比较'),
                    '周': ('周全', '周备'), '则': ('尺度', '准则'),
                    '誉': ('称赞', '称赞名誉'), '病': ('困乏', '衰弱不振'),
                    '固': ('固蔽', '固陋'), '重': ('庄重', '稳重')}
    for entry in library['entries']:
        if entry['headword'] not in known_merges:
            continue
        old_key, target_key = known_merges[entry['headword']]
        duplicate = next((s for s in entry['senses'] if s['senseKey'] == old_key and s.get('active', True)), None)
        target = next((s for s in entry['senses'] if s['senseKey'] == target_key and s.get('active', True)), None)
        if duplicate and target:
            duplicate.update(active=False, redirectSenseId=target['senseId'], status='同义重复合并，旧号保留',
                             reason='仅释文措辞或所释宾语不同，不单独成立新义项')
            redirects[duplicate['senseId']] = target
            for evidence in duplicate['sourceEvidence']:
                if evidence not in target['sourceEvidence']:
                    target['sourceEvidence'].append(evidence)
    if redirects:
        for path in (BASE / 'references').glob('*.json'):
            refs = read_json(path)
            for ref in refs:
                if ref['senseId'] in redirects:
                    target = redirects[ref['senseId']]
                    ref['senseId'] = target['senseId']
                    ref['senseNumber'] = target['senseNumber']
                    ref['referenceId'] = 'ref-' + digest(ref['bookId'] + ':' + str(ref['passageIndex']) + ':' + target['senseId'])
            save(path, refs)


def spans_for(key, original):
    key, sep, selected = key.partition('@')
    head = key.split('#', 1)[0]
    text = simp(original)
    result = []
    surfaces = LOCATING_PHRASES.get(key, [head])
    for surface in surfaces:
        for m in re.finditer(re.escape(simp(surface)), text):
            result.append(dict(start=m.start(), end=m.end(), surface=original[m.start():m.end()],
                               relation=('textualVariant' if key in TEXTUAL_VARIANTS else
                                         'orthographicVariant' if key in ORTHOGRAPHIC_VARIANTS else 'locatingExpression') if surface != head else 'literal'))
    assert result, (key, original)
    result = sorted(result, key=lambda x: x['start'])
    if sep:
        indexes = [int(x) - 1 for x in selected.split(',')]
        assert len(indexes) == len(set(indexes)) and all(0 <= i < len(result) for i in indexes), (key, selected, original)
        result = [result[i] for i in indexes]
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--book', required=True)
    args = parser.parse_args()
    vocabulary = parse_vocabulary()
    catalog_path = ROOT / 'assets/data/culture_items_v2.json'
    catalog = read_json(catalog_path)
    item = next(x for x in catalog if x['title'] == args.book and x.get('passagesAsset'))
    asset_path = ROOT / item['passagesAsset']
    asset_before = asset_path.read_bytes()
    asset = read_json(asset_path)
    record_path = DOCS / f'{args.book}全篇译注与审校记录.json'
    records = read_json(record_path)
    selections = {}
    for line in REFERENCES[args.book].strip().splitlines():
        i, keys = line.split('|', 1)
        i = int(i)
        assert i not in selections
        selections[i] = keys.split()
    assert sorted(selections) == list(range(len(asset))), 'A book must be fully authored before publishing.'
    assert len(records) == len(asset)
    for i, keys in selections.items():
        assert keys and len(keys) == len(set(keys)), i
        assert records[i]['original'] == asset[i]['original']
        assert records[i]['translation'] == asset[i]['translation']
        for token in keys:
            key = token.partition('@')[0]
            assert key in vocabulary, key
            spans_for(token, asset[i]['original'])
    BACKUP.mkdir(parents=True, exist_ok=True)
    if not (BACKUP / catalog_path.name).exists():
        shutil.copyfile(catalog_path, BACKUP / catalog_path.name)
    if not (BACKUP / record_path.name).exists():
        shutil.copyfile(record_path, BACKUP / record_path.name)
    registry_path = BASE / 'lexicon.json'
    library = read_json(registry_path, dict(schemaVersion=1, status='AI独立撰写，待人工审校',
                                          numbering='senseNumber按同一词条永久分配；脚注显示顺序另记', entries=[]))
    reconcile_known_duplicate(library)
    entries = {x['headword']: x for x in library['entries']}
    all_senses = {f'{e["headword"]}#{s["senseKey"]}': (e, s)
                  for e in library['entries'] for s in e['senses']}
    # This is a local textual reading, not a general meaning of the character.
    if '命#疑作慢' in all_senses:
        all_senses['命#疑作慢'][1].update(active=False, status='撤出通用义项，编号保留',
                                       reason='改为《大学》第78段文献校记；不得匹配到其他文献')
    references = []
    used = defaultdict(list)
    for i, keys in selections.items():
        local = []
        for token in keys:
            key = token.partition('@')[0]
            v = vocabulary[key]
            if key not in all_senses:
                head = v['headword']
                if head not in entries:
                    e = dict(entryId='entry-' + digest(head), headword=head, forms=[head], senses=[])
                    library['entries'].append(e)
                    entries[head] = e
                e = entries[head]
                s = dict(senseId='sense-' + digest(e['entryId'] + '#' + v['senseKey']),
                         senseKey=v['senseKey'], senseNumber=max((x['senseNumber'] for x in e['senses']), default=0) + 1,
                         kind=v['kind'], definition=v['definition'], status='AI独立撰写，待人工审校',
                         commercialReferences=[], sourceEvidence=[])
                e['senses'].append(s)
                all_senses[key] = e, s
            e, s = all_senses[key]
            s['definition'] = v['definition']
            occurrences = spans_for(token, records[i]['original'])
            for o in occurrences:
                if o['relation'] in ('literal', 'orthographicVariant') and o['surface'] not in e['forms']:
                    e['forms'].append(o['surface'])
            evidence = dict(bookId=item['id'], passageIndex=i, role='词形或表述见用；不等同释义已获外部核验')
            if evidence not in s['sourceEvidence']:
                s['sourceEvidence'].append(evidence)
            ref = dict(referenceId='ref-' + digest(item['id'] + ':' + str(i) + ':' + s['senseId']),
                       bookId=item['id'], passageIndex=i, entryId=e['entryId'], senseId=s['senseId'],
                       senseNumber=s['senseNumber'], occurrences=occurrences,
                       offsetUnit='Unicode code points; half-open interval',
                       originalSha256=hashlib.sha256(records[i]['original'].encode('utf-8')).hexdigest(),
                       selection='逐段明确选义，非词形命中后自动选取', status='AI选义，待人工审校')
            references.append(ref)
            local.append(ref['referenceId'])
            if s['senseId'] not in used[e['entryId']]:
                used[e['entryId']].append(s['senseId'])
        record = records[i]
        record['lexicalReferenceIds'] = local
        record['annotationFormat'] = 'neutral-lexical-senses-v1'
        record['notes'] = '\n'.join('“' + vocabulary[k.partition('@')[0]]['headword'] + '”〔义项' + str(all_senses[k.partition('@')[0]][1]['senseNumber']) + '〕：' +
                                    vocabulary[k.partition('@')[0]]['definition'] for k in keys)
        contextual = REFERENCE_NOTES.get(args.book, {}).get(i, [])
        record['textualNotes'] = contextual
        if contextual:
            record['notes'] += '\n' + '\n'.join('【文献校记】' + s for s in contextual)
    sense_by_id = {s['senseId']: s for e in library['entries'] for s in e['senses']}
    entry_by_id = {e['entryId']: e for e in library['entries']}
    lines = []
    for number, (entry_id, ids) in enumerate(used.items(), 1):
        e = entry_by_id[entry_id]
        # A headword's meanings stay together; no arbitrary source sentence is used as an anchor.
        native = next((o['surface'] for ref in references if ref['entryId'] == entry_id
                       for o in ref['occurrences'] if o['relation'] in ('literal', 'orthographicVariant')), e['headword'])
        meanings = ' '.join(f'〔义项{sense_by_id[sid]["senseNumber"]}〕{sense_by_id[sid]["definition"]}'
                            for sid in sorted(ids, key=lambda sid: sense_by_id[sid]['senseNumber']))
        lines.append(f'({number}) “{native}”：{meanings}')
    for i, notes in sorted(REFERENCE_NOTES.get(args.book, {}).items()):
        for note in notes:
            lines.append(f'({len(lines) + 1}) 【文献校记·第{i + 1}段】：{note}')
    item['notes'] = '\n'.join(lines)
    item['summary'] = f'收录《{args.book}》原文、AI独立译文及字词、典故等词条注释；独立译注待人工审校。'
    save(BASE / 'references' / f'{item["id"]}.json', references)
    save(BASE / 'textual_notes' / f'{item["id"]}.json', [dict(bookId=item['id'], passageIndex=i, notes=notes)
         for i, notes in sorted(REFERENCE_NOTES.get(args.book, {}).items())])
    refresh_published_views(catalog, library, vocabulary)
    save(registry_path, library)
    save(record_path, records)
    save(catalog_path, catalog)
    assert asset_path.read_bytes() == asset_before, 'Passage assets must remain untouched.'
    save(REVISED / f'{args.book}词条注释实装核验.json', dict(bookId=item['id'], title=args.book,
         passages=len(records), annotatedPassages=len(selections), headwords=len(used),
         selectedSenses=sum(len(x) for x in used.values()), references=len(references),
         originalTranslationAndPinyinAssetSha256=hashlib.sha256(asset_before).hexdigest(),
         programLogicChanged=False, humanReviewed=0, annotationFormat='neutral-lexical-senses-v1'))
    print(f'{args.book}: published {len(used)} headwords, {len(references)} explicit word-sense bindings across {len(records)} passages.')


if __name__ == '__main__':
    main()
    from export_classic_reader_bindings import export
    export()
