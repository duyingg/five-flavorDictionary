"""Export the currently bundled poetry originals for human collaboration."""
import hashlib
import json
import zipfile
from pathlib import Path

from export_translation_bundle import DATA, ROOT, poetry_records, sha256


def main():
    destination = ROOT / '导出/实装诗词原文_2026-10-26.zip'
    destination.parent.mkdir(parents=True, exist_ok=True)
    assert not destination.exists(), 'Refuse to overwrite an existing handoff'
    partial = destination.with_suffix('.zip.partial')
    assert not partial.exists()
    source = DATA / 'poetry_items_full.wvp'
    subset = DATA / 'poetry_standard_index.wvi'
    fingerprints = {str(p.relative_to(ROOT)): sha256(p) for p in (source, subset)}
    ids = set()
    expected_digest = hashlib.sha256()
    count = standard_count = batches = 0
    buffer = []
    def flush(archive):
        nonlocal batches
        batches += 1
        stem = f'诗词原文/第{batches:04d}册'
        jsonl = ''.join(json.dumps(row, ensure_ascii=False) + '\n' for row in buffer)
        text = '\n\n'.join(
            f"【{r['number']:06d}】{r['title']}\n作者：{r['author']}｜朝代：{r['dynasty']}\nID：{r['id']}\n\n{r['original']}"
            for r in buffer) + '\n'
        archive.writestr(stem + '.jsonl', jsonl)
        archive.writestr(stem + '.txt', text)
        buffer.clear()
    with zipfile.ZipFile(partial, 'x', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for record, _, standard in poetry_records(source, subset.read_bytes()):
            assert record['id'] not in ids
            ids.add(record['id'])
            count += 1
            standard_count += standard
            row = dict(number=count, id=record['id'], title=record['title'], author=record['author'],
                       dynasty=record['dynasty'], original=record['content'],
                       originalSha256=hashlib.sha256(record['content'].encode('utf-8')).hexdigest(),
                       inStandardLibrary=standard, sourceId=record['sourceId'])
            expected_digest.update((row['id'] + '\0' + row['originalSha256'] + '\n').encode('utf-8'))
            buffer.append(row)
            if len(buffer) == 1000:
                flush(archive)
        if buffer:
            flush(archive)
        manifest = dict(exportDate='2026-10-26', poems=count, standardSubset=standard_count,
                        batches=batches, encoding='UTF-8', sourceSha256=fingerprints,
                        idAndOriginalDigest=expected_digest.hexdigest())
        archive.writestr('manifest.json', json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
        archive.writestr('交接说明.txt', f'''当前实装诗词原文导出，共{count:,}首／篇；标准库{standard_count:,}首为其中子集，不重复导出。
每册至多1000篇，TXT供阅读，JSONL供处理，二者是同一批内容的两种格式，不是两份独立语料。
原文逐字符保留当前应用资源，不做简繁转换、纠错、去重或段落重排；保留现有ID、题名、作者、朝代、原文SHA-256和来源标记。
本包不含已有译文、注释、赏析、注音、古籍或用户个人数据。这里只导出当前全量诗库，旧诗库不重复导出。
协作成果请使用 id + originalSha256 定位，新增 translation、notes、reviewer、sourceUrl、translator、license 等字段，保持 original 原样；有疑字请另列建议。
禁止用AI生成译文和注释；引用人工材料时逐项记录译者／注者、版本和来源。本次导出不代表所有来源已完成逐篇授权核验。
诗词相关上游声明见随包 THIRD_PARTY_NOTICES.md；来源标记不是逐字段权利证明。仅供本项目协作交接，不作为新的开放授权声明。
''')
        archive.writestr('THIRD_PARTY_NOTICES.md', (ROOT / 'THIRD_PARTY_NOTICES.md').read_bytes())
        for name in ('chinese-poetry-master', 'chinese-ancient-poetry-translation-master'):
            archive.writestr(f'licenses/{name}.LICENSE', (ROOT / 'Aatime' / name / 'LICENSE').read_bytes())
    digest = hashlib.sha256()
    verified = 0
    with zipfile.ZipFile(partial) as archive:
        assert archive.testzip() is None
        for name in sorted(n for n in archive.namelist() if n.endswith('.jsonl')):
            for line in archive.read(name).decode('utf-8').splitlines():
                row = json.loads(line)
                assert hashlib.sha256(row['original'].encode('utf-8')).hexdigest() == row['originalSha256']
                digest.update((row['id'] + '\0' + row['originalSha256'] + '\n').encode('utf-8'))
                verified += 1
    assert verified == count and digest.hexdigest() == expected_digest.hexdigest()
    assert all(sha256(ROOT / p) == h for p, h in fingerprints.items()), 'Source changed during export'
    partial.rename(destination)
    report = dict(manifest, zip=str(destination), bytes=destination.stat().st_size,
                  zipSha256=sha256(destination), verifiedRecords=verified, zipIntegrity='passed')
    destination.with_suffix('.核验.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
    print(json.dumps(report, ensure_ascii=False))


if __name__ == '__main__':
    main()
