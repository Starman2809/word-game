"""Подбор позиций для слов, которых не хватает в уровнях.

Слова подобраны из словаря и частотного списка (только нормальные
существительные; транслит, имена, аббревиатуры и обсценное отброшены).
Каждое слово ставится с пересечением минимум по одной букве и без
конфликтов. Запуск: python tools/add_missing_words.py [--apply]
"""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass

LEVELS_PATH = "levels.gd"

# Уровень -> слова, которые нужно добавить в сетку.
# Только нормальные употребимые существительные: транслит, имена,
# аббревиатуры, обсценное и совсем редкое отброшены.
EXTRA: dict[int, list[str]] = {
    6: ["ров"],
    12: ["торс"],
    14: ["ода"],
    22: ["торс"],
    26: ["табу"],
    31: ["тир"],
    32: ["узор"],
    33: ["скот"],
    34: ["урод"],
    36: ["скот"],
    37: ["табу"],
    38: ["торс", "мор"],
    39: ["ров"],
}


@dataclass
class Level:
    index: int
    letters: list[str]
    words: list[dict]
    raw_words: str


def parse_levels() -> list[Level]:
    text = open(LEVELS_PATH, encoding="utf-8").read()
    levels = []
    for index, match in enumerate(
        re.finditer(
            r"\{\s*\"letters\":\s*\[([^\]]*)\],\s*\"words\":\s*\[(.*?)\]\s*,?\s*\}",
            text,
            re.S,
        ),
        start=1,
    ):
        letters = [w.lower() for w in re.findall(r'"([^"]+)"', match.group(1))]
        words = []
        for item in re.finditer(
            r'\{"w":\s*"([^"]+)",\s*"r":\s*(-?\d+),\s*"c":\s*(-?\d+),\s*"d":\s*(-?\d+)\}',
            match.group(2),
        ):
            words.append(
                {
                    "w": item.group(1).lower(),
                    "r": int(item.group(2)),
                    "c": int(item.group(3)),
                    "d": int(item.group(4)),
                }
            )
        levels.append(Level(index, letters, words, match.group(2)))
    return levels


def cells_of(word: str, r: int, c: int, d: int) -> list[tuple[int, int]]:
    return [(r + (i if d == 1 else 0), c + (i if d == 0 else 0)) for i in range(len(word))]


def grid_of(level: Level) -> dict[tuple[int, int], str]:
    grid: dict[tuple[int, int], str] = {}
    for item in level.words:
        for i, cell in enumerate(cells_of(item["w"], item["r"], item["c"], item["d"])):
            grid[cell] = item["w"][i]
    return grid


def find_placement(
    grid: dict[tuple[int, int], str], word: str
) -> tuple[int, int, int, int, int] | None:
    """Возвращает (r, c, d, overlap, новых клеток) или None."""
    best = None
    for d in (0, 1):
        for i, letter in enumerate(word):
            for (cr, cc), existing in grid.items():
                if existing != letter:
                    continue
                r = cr - (i if d == 1 else 0)
                c = cc - (i if d == 0 else 0)
                if r < 0 or c < 0:
                    continue
                cells = cells_of(word, r, c, d)
                overlap = 0
                new_cells = 0
                ok = True
                for k, cell in enumerate(cells):
                    if cell in grid:
                        if grid[cell] != word[k]:
                            ok = False
                            break
                        overlap += 1
                    else:
                        new_cells += 1
                if not ok or overlap == 0:
                    continue
                if new_cells == 0:
                    # Слово целиком ложится на уже существующие клетки:
                    # это подстрока или перевёртыш, отдельной записи не нужно.
                    continue
                max_r = max([r for r, _ in cells] + [cell[0] for cell in grid])
                max_c = max([c for _, c in cells] + [cell[1] for cell in grid])
                # Больше пересечений, меньше новых клеток, компактнее сетка.
                score = (-overlap, new_cells, max_r * max_c, max_r + max_c)
                if best is None or score < best[0]:
                    best = (score, r, c, d, overlap, new_cells)
    if best is None:
        return None
    return best[1], best[2], best[3], best[4], best[5]


def apply_plan(levels: list[Level], plans: list[tuple[int, str, int, int, int]]) -> None:
    text = open(LEVELS_PATH, encoding="utf-8").read()

    counter = {"i": 0}
    added_by_level: dict[int, list[str]] = {}
    for level_index, word, r, c, d in plans:
        added_by_level.setdefault(level_index, []).append(
            '{"w": "%s", "r": %d, "c": %d, "d": %d}' % (word, r, c, d)
        )

    def replace(match: re.Match) -> str:
        counter["i"] += 1
        index = counter["i"]
        raw = match.group(2)
        additions = added_by_level.get(index)
        if not additions:
            return match.group(0)
        body = raw.strip()
        if body.endswith(","):
            body = body[:-1].rstrip()
        body = body + ", " + ", ".join(additions)
        return '{\n\t\t"letters": [%s],\n\t\t"words": [%s],\n\t}' % (
            match.group(1),
            body,
        )

    text = re.sub(
        r"\{\s*\"letters\":\s*\[([^\]]*)\],\s*\"words\":\s*\[(.*?)\]\s*,?\s*\}",
        replace,
        text,
        flags=re.S,
    )
    open(LEVELS_PATH, "w", encoding="utf-8", newline="\n").write(text)


def main() -> None:
    apply = "--apply" in sys.argv
    levels = parse_levels()
    plans: list[tuple[int, str, int, int, int]] = []
    failures = 0

    for level in levels:
        wanted = EXTRA.get(level.index)
        if not wanted:
            continue
        grid = grid_of(level)
        for word in wanted:
            if any(item["w"] == word for item in level.words):
                print(f"Уровень {level.index}: «{word}» уже есть, пропуск")
                continue
            placement = find_placement(grid, word)
            if placement is None:
                print(f"Уровень {level.index}: НЕ НАЙДЕНО место для «{word}»")
                failures += 1
                continue
            r, c, d, overlap, new_cells = placement
            for i, cell in enumerate(cells_of(word, r, c, d)):
                grid[cell] = word[i]
            plans.append((level.index, word, r, c, d))
            rows = max(r for r, _ in grid) + 1
            cols = max(c for _, c in grid) + 1
            print(
                f"Уровень {level.index}: «{word}» r={r} c={c} d={d} "
                f"(пересечений {overlap}, новых клеток {new_cells}, сетка {rows}x{cols})"
            )

    print(f"\nСлов к добавлению: {len(plans)}, без места: {failures}")
    if apply and plans:
        apply_plan(levels, plans)
        print("levels.gd обновлён")
    elif not apply:
        print("Это пробный прогон. Для записи добавьте --apply")


if __name__ == "__main__":
    main()
