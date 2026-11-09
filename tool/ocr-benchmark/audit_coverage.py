"""Read ONNX dictionary metadata and audit output-label coverage (not recognition accuracy)."""
import csv
import json
from pathlib import Path
from collections import defaultdict

MODEL = Path('D:/ChatGPT/dependence/corpora/ocr/rapidocr/ch_PP-OCRv5_rec_mobile.onnx')
OUTPUT = Path('output/ocr-benchmark')

def varint(data, index):
    value = shift = 0
    while True:
        byte = data[index]
        index += 1
        value |= (byte & 127) << shift
        if byte < 128:
            return value,index
        shift += 7

def fields(data):
    index = 0
    while index < len(data):
        tag,index = varint(data,index)
        number,wire = tag >> 3,tag & 7
        if wire == 2:
            length,index = varint(data,index)
            yield number,data[index:index+length]
            index += length
        elif wire == 0:
            _,index = varint(data,index)
        elif wire == 1:
            index += 8
        elif wire == 5:
            index += 4
        else:
            raise ValueError(f'Unexpected protobuf wire type {wire}')

def dictionary():
    for number,value in fields(MODEL.read_bytes()):
        if number != 14:
            continue
        entry = dict(fields(value))
        if entry.get(1) == b'character':
            return set(entry[2].decode('utf-8').splitlines())
    raise ValueError('ONNX dictionary metadata unavailable')

if __name__ == '__main__':
    supported = dictionary()
    entries = json.loads(Path('assets/data/chinese_entries_v3.json').read_text(encoding='utf-8'))
    groups = defaultdict(list)
    missing = []
    for entry in entries:
        groups[str(entry['characterLevel'])].append(entry)
        if entry['character'] not in supported:
            missing.append(dict(character=entry['character'],unicode=entry.get('unicode'),level=entry['characterLevel']))
    result = dict(note='Dictionary output-label coverage only; this does not prove recognition accuracy.',
        model=MODEL.name, model_dictionary_entries=len(supported), app_entries=len(entries),
        supported_entries=len(entries)-len(missing), unsupported_entries=len(missing),by_level={})
    for level,values in groups.items():
        count = sum(v['character'] in supported for v in values)
        result['by_level'][level] = dict(total=len(values),supported=count,unsupported=len(values)-count,
            coverage=count/len(values))
    (OUTPUT/'app-dictionary-coverage.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
    with (OUTPUT/'unsupported-characters.csv').open('w',encoding='utf-8-sig',newline='') as stream:
        writer=csv.DictWriter(stream,fieldnames=['character','unicode','level'])
        writer.writeheader()
        writer.writerows(missing)
    print(json.dumps(result,ensure_ascii=True,indent=2))
