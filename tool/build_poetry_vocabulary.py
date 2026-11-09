"""Build the offline poetry vocabulary and poem-specific selections."""

import argparse
import gzip
import json
import re
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path

from export_translation_bundle import DATA, ROOT, poetry_records


WORK = ROOT / "transolute"
OUTPUT = DATA / "poetry_vocabulary"
APPROVED = {"通过", "修订后通过", "修訂後通過"}
UNRESOLVED = re.compile(r"待考|待核|未詳|未详|未能確定|未能确定|無法確認|无法确认|不作確定|不作确定")
NOTE_HEAD = re.compile(r"(?:^|(?<=[。！？\n]))\s*([^\s：:。！？；;，、]{1,24})[：:]")
READING_SUFFIX = re.compile(r"[（(][^（）()]*[）)]$")


def rows(path):
    with path.open(encoding="utf-8-sig") as source:
        for line in source:
            if line.strip():
                yield json.loads(line)


def load_lexicon(path):
    lexicon = {}
    for row in rows(path):
        key = (row["term"], row["sense"])
        definition = row["def"].strip()
        if not key[0] or not definition or key in lexicon:
            raise ValueError(f"{path}: empty or duplicate entry {key}")
        lexicon[key] = definition
    return lexicon


def write_asset(name, value):
    payload = json.dumps(value, ensure_ascii=False, separators=(",", ":"))
    with (OUTPUT / name).open("wb") as output:
        with gzip.GzipFile(filename="", fileobj=output, mode="wb", mtime=0) as compressed:
            compressed.write(payload.encode("utf-8"))


def simplified_table():
    mapping = {}
    for line in (DATA / "opencc/TSCharacters.txt").read_text(encoding="utf-8").splitlines():
        columns = line.split("\t")
        if len(columns) >= 2 and len(columns[0]) == 1 and columns[1].strip():
            mapping[ord(columns[0])] = columns[1].split()[0]
    return mapping


def matching_lines(term, title, original, table):
    normalized = READING_SUFFIX.sub("", term).translate(table)
    return {
        line for raw in [title, *original.splitlines()]
        if normalized and normalized in (line := raw.translate(table))
    }


def pinyin_index(table):
    inventory = json.loads((DATA / "pinyin_readings.json").read_text(encoding="utf-8"))
    phrases = defaultdict(set)
    for line in (DATA / "phrase_pinyin.txt").read_text(encoding="utf-8").splitlines():
        if not line or line.startswith("#") or ": " not in line:
            continue
        term, spelling = line.rsplit(": ", 1)
        syllables = spelling.split()
        if len(term) == len(syllables):
            phrases[term.translate(table)].add(" ".join(syllables))

    def readings(term):
        han = "".join(char for char in term if unicodedata.name(char, "").startswith(
            ("CJK UNIFIED IDEOGRAPH", "CJK COMPATIBILITY IDEOGRAPH")
        ) or char == "〇")
        normalized = han.translate(table)
        if normalized in phrases:
            return sorted(phrases[normalized])
        options = [inventory.get(char) or inventory.get(simple) or []
                   for char, simple in zip(han, normalized)]
        if len(options) == 1:
            return options[0]
        return [" ".join(values[0] for values in options)] if options and all(options) else []

    return readings


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("volume_one", type=Path, help="Folder containing vol1_译注_v2.jsonl and its 注释库.jsonl")
    args = parser.parse_args()

    main_lexicon = load_lexicon(WORK / "注释库.jsonl")
    volume_one_lexicon = load_lexicon(args.volume_one / "注释库.jsonl")
    table = simplified_table()
    readings_for = pinyin_index(table)
    library = defaultdict(list)
    for (term, sense), definition in sorted(main_lexicon.items()):
        library[term].append([sense, definition])

    drafts = {}
    selected = defaultdict(dict)
    stats = Counter()

    def register(row):
        number = row["number"]
        drafts.setdefault(number, row)
        return number

    def select(number, term, definition):
        if term and definition:
            definitions = selected[number].setdefault(term, [])
            if definition not in definitions:
                definitions.append(definition)

    for row in rows(args.volume_one / "vol1_译注_v2.jsonl"):
        number = register(row)
        for ref in row["note_refs"]:
            key = (ref["term"], ref["sense"])
            select(number, key[0], volume_one_lexicon[key])
            stats["volume one references"] += 1

    review_dir = WORK / "工作記錄/校对"
    reviewed = {}
    for path in sorted(review_dir.glob("*注释审核稿.jsonl")):
        for row in rows(path):
            reviewed[register(row)] = row
    for path in sorted((WORK / "工作記錄/编写").glob("*注释编写稿.jsonl")):
        for row in rows(path):
            register(row)
    for path in sorted(WORK.glob("*注释编写稿.jsonl")):
        for row in rows(path):
            register(row)

    for number in reviewed:
        selected.pop(number, None)  # Newer per-term dispositions supersede older drafts.
    for path in sorted(review_dir.glob("*词条审定.jsonl")):
        for row in rows(path):
            number = row["number"]
            if number not in reviewed:
                raise ValueError(f"Review without source: {path} #{number}")
            if row["status"] in APPROVED:
                select(number, row["term"].strip(), (row.get("def") or row["definition"]).strip())
                stats["approved ledger rows"] += 1

    for volume in (3, 4):
        for row in rows(WORK / f"第{volume:04d}册_注释审核.jsonl"):
            number = register(row)
            if number in reviewed:
                continue
            # The legacy finished review stores all terms in a single field.
            notes = row["notes"]
            heads = list(NOTE_HEAD.finditer(notes))
            for index, head in enumerate(heads):
                end = heads[index + 1].start() if index + 1 < len(heads) else len(notes)
                definition = notes[head.end():end].strip()
                if UNRESOLVED.search(definition):
                    stats["unresolved legacy rows skipped"] += 1
                    continue
                if not matching_lines(head[1], row["title"], row["original"], table):
                    stats["legacy rows without a matching keyword skipped"] += 1
                    continue
                select(number, head[1], definition)
                stats["legacy selections"] += 1

    subset = (DATA / "poetry_standard_index.wvi").read_bytes()
    sources = {
        number: record
        for number, (record, _, _) in enumerate(
            poetry_records(DATA / "poetry_items_full.wvp", subset), 1
        )
        if number in drafts
    }
    source_export = WORK / "诗词原文/诗词原文"
    exported = {
        row["number"]: row
        for volume in sorted({(number - 1) // 1000 + 1 for number in drafts})
        for row in rows(source_export / f"第{volume:04d}册.jsonl")
    }
    mismatches = []
    bindings = {}
    for number, draft in sorted(drafts.items()):
        poem = sources[number]
        export = exported[number]
        if (poem["id"], poem["title"], poem["content"]) != (
            export["id"], export["title"], export["original"]
        ):
            raise ValueError(f"Bundled corpus differs from source export at #{number}")
        source = reviewed.get(number, draft)
        if source["dynasty"] != poem["dynasty"]:
            raise ValueError(f"Review dynasty differs from bundled corpus at #{number}")
        if source["title"] != poem["title"] or source["original"] != poem["content"]:
            mismatches.append(number)
            # Preserve selections on unchanged text and hold those on changed
            # or missing lines until the bundled edition can be reconciled.
            for term in list(selected[number]):
                before = matching_lines(term, source["title"], source["original"], table)
                after = matching_lines(term, poem["title"], poem["content"], table)
                if not before or before != after:
                    del selected[number][term]
                    stats["version-sensitive selections skipped"] += 1
        if source["author"] != poem["author"]:
            stats["author attribution differences"] += 1
        bindings[poem["id"]] = [poem["title"], poem["content"], list(selected[number].items())]

    OUTPUT.mkdir(exist_ok=True)
    write_asset("lexicon.json.gz", {
        "version": 2,
        "entries": [
            {"term": term, "senses": senses, "pinyin": readings_for(term)}
            for term, senses in library.items()
        ],
    })
    write_asset("selections.json.gz", bindings)
    print(f"{len(library)} terms, {len(main_lexicon)} senses, {len(bindings)} curated poems")
    print(dict(stats))
    print(f"{sum(bool(row[2]) for row in bindings.values())} poems with selections")
    print(f"Poems with title or text differences: {mismatches}")


if __name__ == "__main__":
    main()
