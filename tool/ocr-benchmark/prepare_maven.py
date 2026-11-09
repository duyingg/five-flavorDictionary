"""Populate only the OCR dependency graph in the project-specific shared cache."""
import concurrent.futures
import os
from pathlib import Path
import shutil
import subprocess
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path('D:/ChatGPT/dependence/cache/projects/wuwei_dictionary/ocr-benchmark/maven')
CACHE = Path('C:/Users/duyin/.gradle/caches/modules-2/files-2.1')
DOWNLOADS = Path('D:/ChatGPT/dependence/downloads/android/mlkit')
NS = {'m': 'http://maven.apache.org/POM/4.0.0'}

def fetch(group, artifact, version, extension):
    name = f'{artifact}-{version}.{extension}'
    destination = ROOT / group.replace('.', '/') / artifact / version / name
    if destination.is_file():
        if extension in ('jar', 'aar') and not zipfile.is_zipfile(destination):
            raise ValueError(f'Incomplete cached archive: {destination}')
        return destination
    destination.parent.mkdir(parents=True, exist_ok=True)
    sources = list((CACHE / group / artifact / version).glob('*/' + name))
    if (DOWNLOADS / name).is_file():
        sources.insert(0, DOWNLOADS / name)
    if sources:
        try:
            os.link(sources[0], destination)
        except OSError:
            shutil.copy2(sources[0], destination)
        return destination
    repository = ('https://dl.google.com/dl/android/maven2/'
        if group.startswith(('androidx.', 'com.google.android.', 'com.google.firebase', 'com.google.mlkit'))
        else 'https://repo.maven.apache.org/maven2/')
    url = repository + group.replace('.', '/') + f'/{artifact}/{version}/{name}'
    partial = destination.with_name(destination.name + '.part')
    command = ['curl.exe', '--ssl-revoke-best-effort', '--noproxy', '*', '--fail', '--location',
               '--retry', '1', '--max-time', '90', '--silent', '--show-error', url, '-o', str(partial)]
    subprocess.run(command, check=True)
    if extension in ('jar', 'aar'):
        with zipfile.ZipFile(partial) as archive:
            assert archive.testzip() is None, f'Corrupt archive: {partial}'
    partial.replace(destination)
    return destination

def resolve(coordinate):
    group, artifact, version = coordinate
    pom = ET.parse(fetch(group, artifact, version, 'pom')).getroot()
    def value(node, name, default=''):
        return node.findtext('m:' + name, default=default, namespaces=NS)
    packaging = value(pom, 'packaging', 'jar')
    if packaging != 'pom':
        fetch(group, artifact, version, packaging)
    dependencies = []
    for dep in pom.findall('m:dependencyManagement/m:dependencies/m:dependency', NS):
        if value(dep, 'scope') == 'import' and value(dep, 'type') == 'pom':
            dependencies.append((value(dep, 'groupId'), value(dep, 'artifactId'), value(dep, 'version')))
    parent = pom.find('m:parent', NS)
    if parent is not None:
        dependencies.append((value(parent, 'groupId'), value(parent, 'artifactId'), value(parent, 'version')))
    for dep in pom.findall('m:dependencies/m:dependency', NS):
        if value(dep, 'scope', 'compile') not in ('compile', 'runtime') or value(dep, 'optional') == 'true':
            continue
        version_string = value(dep, 'version').strip('[]')
        if not version_string or '${' in version_string or ',' in version_string:
            raise ValueError(f'Unresolved dependency in {coordinate}: {ET.tostring(dep)}')
        dependencies.append((value(dep, 'groupId'), value(dep, 'artifactId'), version_string))
    print(':'.join(coordinate), flush=True)
    return dependencies

if __name__ == '__main__':
    pending = {('com.google.mlkit', 'text-recognition-chinese', '16.0.1'),
               ('com.microsoft.onnxruntime', 'onnxruntime-android', '1.23.2'),
               ('org.jetbrains.kotlin', 'kotlin-stdlib', '2.0.21'),
               ('org.jetbrains.kotlin', 'kotlin-reflect', '2.0.21')}
    visited = set()
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        while pending:
            batch = pending - visited
            if not batch:
                break
            visited.update(batch)
            pending = set()
            for dependencies in pool.map(resolve, sorted(batch)):
                pending.update(dependencies)
    print(f'Prepared {len(visited)} OCR dependencies in {ROOT}', flush=True)
