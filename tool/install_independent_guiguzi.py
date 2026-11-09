"""Install independently drafted Guiguzi parts as data only."""
from independent_annotation_install import install
from independent_guiguzi_part1 import DATA as FIRST
from independent_guiguzi_part2 import DATA as SECOND
from independent_guiguzi_part3 import DATA as THIRD

if __name__ == '__main__':
    parts = [[tuple(line.split('|', 1)) for line in text.strip().splitlines()] for text in (FIRST, SECOND, THIRD)]
    assert [len(p) for p in parts] == [75, 101, 118], [len(p) for p in parts]
    install('classic-guiguzi', '鬼谷子', [entry for part in parts for entry in part])
