"""Deterministic disjoint development/validation labels. Fonts are local test inputs only."""
import json
from pathlib import Path
import random

OUTPUT = Path('output/ocr-benchmark')
FONTS = ['device-default', 'simhei.ttf', 'simsun.ttc', 'simkai.ttf', 'msyh.ttc', 'SIMLI.TTF',
         'STXINGKA.TTF', 'STXINWEI.TTF', 'FZYTK.TTF']
CHARACTERS = list(dict.fromkeys('天地玄黄宇宙洪荒日月盈昃辰宿列张寒来暑往秋收冬藏闰余成岁律吕调阳云腾致雨露结为霜金生丽水玉出昆冈剑号巨阙珠称夜光果珍李柰菜重芥姜海咸河淡鳞潜羽翔龙师火帝鸟官人皇始制文字乃服衣裳推位让国有虞陶唐吊民伐罪周发殷汤坐朝问道垂拱平章爱育黎首臣伏戎羌遐迩壹体率宾归王鸣凤在竹白驹食场化被草木赖及万方口囗未末土士己已巳目曰田由甲申干千于予余乌鸟學漢語繁體龜鬱齉龘'))
random.Random(20261025).shuffle(CHARACTERS)
STYLES = [('normal32', 32, '#ffffff', '#202020', 6),
          ('small16', 16, '#ffffff', '#202020', 4),
          ('normal24', 24, '#ffffff', '#202020', 4),
          ('large64', 64, '#ffffff', '#202020', 8),
          ('dark32', 32, '#181818', '#eeeeee', 6),
          ('lowcontrast32', 32, '#aaaaaa', '#888888', 6)]

def cases(characters, fonts, styles):
    result = []
    for font in fonts:
        for style, size, background, foreground, padding in styles:
            for character in characters:
                result.append(dict(font=font, expected=character, style=style, size=size,
                    background=background, foreground=foreground, padding=padding))
    return result

if __name__ == '__main__':
    OUTPUT.mkdir(parents=True, exist_ok=True)
    development = cases(CHARACTERS[:12], FONTS[:7], [STYLES[0], STYLES[1], STYLES[4], STYLES[5]])
    validation = cases(CHARACTERS[12:40], FONTS, STYLES)
    for name, values in [('development', development), ('validation', validation)]:
        (OUTPUT / f'{name}-cases.json').write_text(json.dumps(values, ensure_ascii=False, indent=2), encoding='utf-8')
        print(name, len(values))
    (OUTPUT / 'corpus-split.json').write_text(json.dumps(dict(
        seed=20261025, development=CHARACTERS[:12], validation=CHARACTERS[12:40], fonts=FONTS,
        caveat='Synthetic Android Canvas renders of local fonts; not real-device screenshot acceptance.'
    ), ensure_ascii=False, indent=2), encoding='utf-8')
