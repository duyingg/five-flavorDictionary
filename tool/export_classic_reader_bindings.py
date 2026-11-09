"""Export explicit lexical selections for the reader; never infer passage senses."""
import hashlib
import json
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / 'data/classic_annotations'
OUT = ROOT / 'assets/data/culture_annotations'


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def utf16(text, offset):
    return len(text[:offset].encode('utf-16-le')) // 2


def passage_notes(original, references, entries, senses, textual_notes):
    candidates = []
    for ref in references:
        assert ref['originalSha256'] == hashlib.sha256(original.encode()).hexdigest()
        for occurrence in ref['occurrences']:
            start, end = occurrence['start'], occurrence['end']
            assert original[start:end] == occurrence['surface']
            candidates.append((start, end, ref))
    # A selected compound owns its characters. Retain a short headword only at
    # independent occurrences; never attach its sense inside a longer word.
    accepted = []
    for start, end, ref in sorted(candidates, key=lambda c: (-(c[1]-c[0]), c[0], c[2]['referenceId'])):
        if any(start < b and a < end and (a, b) != (start, end)
               for a, b, _ in accepted):
            continue
        accepted.append((start, end, ref))
    result, seen = [], set()
    for start, end, ref in sorted(accepted, key=lambda c: (c[0], c[1], c[2]['referenceId'])):
        # One marker per selected sense per passage; repeated passages get
        # independent notes. Distinct explicit senses never collapse together.
        if ref['referenceId'] in seen:
            continue
        seen.add(ref['referenceId'])
        entry, sense = entries[ref['entryId']], senses[ref['senseId']]
        assert sense.get('active', True)
        result.append(dict(start=utf16(original, start), end=utf16(original, end),
            term=original[start:end], referenceId=ref['referenceId'],
            senseId=sense['senseId'], senseNumber=sense['senseNumber'],
            text=f'“{entry["headword"]}”〔义项{sense["senseNumber"]}〕：{sense["definition"]}'))
    for index, note in enumerate(textual_notes):
        result.append(dict(start=utf16(original, len(original)), end=utf16(original, len(original)),
                           text='【文献校记】' + note, referenceId=f'textual-{index}'))
    return result


def export():
    library = read(BASE / 'lexicon.json')
    entries = {e['entryId']: e for e in library['entries']}
    senses = {s['senseId']: s for e in entries.values() for s in e['senses']}
    catalog = read(ROOT / 'assets/data/culture_items_v2.json')
    OUT.mkdir(exist_ok=True)
    total = 0
    for item in catalog:
        refs_path = BASE / 'references' / (item['id'] + '.json')
        if not refs_path.exists():
            continue
        by_passage = defaultdict(list)
        for ref in read(refs_path):
            by_passage[ref['passageIndex']].append(ref)
        textual = {r['passageIndex']: r['notes'] for r in read(BASE / 'textual_notes' / (item['id'] + '.json'))}
        passages = read(ROOT / item['passagesAsset'])
        payload = []
        for index, passage in enumerate(passages):
            original = passage['original']
            notes = passage_notes(original, by_passage[index], entries, senses, textual.get(index, []))
            payload.append(dict(original=original, annotations=notes))
            total += len(notes)
        (OUT / (item['id'] + '.json')).write_text(json.dumps(payload, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Exported {total} passage-specific reader notes.')


if __name__ == '__main__':
    export()
