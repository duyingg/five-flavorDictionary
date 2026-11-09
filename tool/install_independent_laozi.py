"""Install the two independently drafted Laozi parts."""
from independent_annotation_install import install
from independent_laozi_part1 import DATA as FIRST
from independent_laozi_part2 import DATA as SECOND

if __name__ == '__main__':
    first = [tuple(line.split('|', 1)) for line in FIRST.strip().splitlines()]
    second = [tuple(line.split('|', 1)) for line in SECOND.strip().splitlines()]
    assert len(first) == 180 and len(second) == 174, (len(first), len(second))
    install('classic-laozi', '老子', first + second)
