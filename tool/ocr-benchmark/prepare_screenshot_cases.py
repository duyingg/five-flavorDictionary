"""Annotate character crops from the two screenshots previously supplied by the user."""
import argparse
import json
from pathlib import Path
import shutil

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('poem_image', type=Path)
    parser.add_argument('dictionary_image', type=Path)
    args = parser.parse_args()
    root = Path('output/ocr-benchmark')
    images = root / 'screenshots'
    images.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(args.poem_image, images / 'phone-poem.jpg')
    shutil.copyfile(args.dictionary_image, images / 'phone-dictionary.jpg')
    cases = []
    def row(image, text, x, y, advance, width, height, rendered_width, rendered_height, style):
        sx, sy = 1080/rendered_width, (2408 if image=='phone-poem.jpg' else 2400)/rendered_height
        for index, character in enumerate(text):
            cases.append(dict(image=image, expected=character, font='real-screenshot', style=style,
                crop=[round((x+advance*index)*sx), round(y*sy), round(width*sx), round(height*sy)]))
    for y, first, second, style in [(211,'靡靡秋已夕','凄凄风露交','real-serif'),
                                   (360,'蔓草不复荣','园木空自凋','real-serif'),
                                   (655,'哀蝉无留响','从雁鸣云霄','real-red-highlight'),
                                   (806,'万化相寻绎','人生岂不劳','real-serif')]:
        row('phone-poem.jpg', first,129,y,55,53,60,919,2048,style)
        row('phone-poem.jpg', second,459,y,55,53,60,919,2048,style)
    for y,first,second in [(498,'寒来暑往','秋收冬藏'), (825,'闰余成岁','律吕调阳'),
                           (953,'云腾致雨','露结为霜'), (1411,'金生丽水','玉出昆冈'),
                           (1675,'剑号巨阙','珠称夜光')]:
        row('phone-dictionary.jpg',first,60,y,44,45,54,922,2048,'real-sans')
        row('phone-dictionary.jpg',second,280,y,44,45,54,922,2048,'real-sans')
    row('phone-dictionary.jpg','太阳升起又落下',92,290,36.6,39,49,922,2048,'real-turquoise')
    # Exclude visually ambiguous simplified/traditional shapes before any inference.
    exclusions = {5:'凄/淒 shape is ambiguous',6:'凄/淒 shape is ambiguous',21:'蝉/蟬 shape is ambiguous'}
    for index, sample in enumerate(cases):
        sample['sourceIndex'] = index
    (root/'real-label-exclusions.json').write_text(json.dumps(exclusions,ensure_ascii=False,indent=2),encoding='utf-8')
    cases = [sample for index,sample in enumerate(cases) if index not in exclusions]
    (root/'real-cases.json').write_text(json.dumps(cases,ensure_ascii=False,indent=2),encoding='utf-8')
    print('Real screenshot crops:',len(cases))
