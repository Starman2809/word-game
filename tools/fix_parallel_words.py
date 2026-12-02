"""Перестановка слов, которые образуют визуальные блоки с соседними словами.

Запуск: python tools/fix_parallel_words.py [--apply]
"""

from __future__ import annotations

import re
import sys
from dataclasses import dataclass, field

LEVELS_PATH = "levels.gd"

# Уровень -> слово, которое нужно переставить.
TARGETS: dict[int, str] = {
    4: "краб",
    32: "узор",
    38: "мор",
}


@dataclass
class Level:
    index: int
    letters: list[str]
    words: list[dict] = field(default_factory=list)


def parse() -> list[Level]:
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
        levels.append(Level(index, letters, words))
    return levels


def cells_of(word: dict) -> list[tuple[int, int]]:
    text = word["w"]
    return [
        (word["r"] + (i if word["d"] == 1 else 0), word["c"] + (i if word["d"] == 0 else 0))
        for i in range(len(text))
    ]


def span(word: dict) -> tuple[int, int]:
    start = word["c"] if word["d"] == 0 else word["r"]
    return start, start + len(word["w"]) - 1


def build_grid(words: list[dict]) -> dict[tuple[int, int], str]:
    grid = {}
    for word in words:
        for i, cell in enumerate(cells_of(word)):
            grid[cell] = word["w"][i]
    return grid


def placement_ok(candidate: dict, others: list[dict], grid: dict) -> bool:
    cells = cells_of(candidate)
    for i, cell in enumerate(cells):
        if cell in grid and grid[cell] != candidate["w"][i]:
            return False
    parallel_overlap = 0
    for other in others:
        if other["d"] != candidate["d"]:
            continue
        line_a = candidate["r"] if candidate["d"] == 0 else candidate["c"]
        line_b = other["r"] if other["d"] == 0 else other["c"]
        sa, ea = span(candidate)
        sb, eb = span(other)
        overlap = min(ea, eb) - max(sa, sb) + 1
        if line_a == line_b and overlap >= 0:
            return False  # на одной линии: склейка
        if abs(line_a - line_b) == 1:
            if overlap >= 3:
                return False  # соседняя линия: визуальный блок
            if overlap > 0:
                parallel_overlap += overlap
    return parallel_overlap <= 2


def find_placement(words: list[dict], word: str) -> dict | None:
    grid = build_grid(words)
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
                candidate = {"w": word, "r": r, "c": c, "d": d}
                cells = cells_of(candidate)
                overlap = sum(1 for cell in cells if cell in grid)
                new_cells = sum(1 for cell in cells if cell not in grid)
                if overlap == 0 or new_cells == 0:
                    continue
                if not placement_ok(candidate, words, grid):
                    continue
                max_r = max([cell[0] for cell in cells] + [cell[0] for cell in grid])
                max_c = max([cell[1] for cell in cells] + [cell[1] for cell in grid])
                score = (-overlap, new_cells, max_r * max_c, max_r + max_c)
                if best is None or score < best[0]:
                    best = (score, candidate, overlap, new_cells)
    return best


def main() -> None:
    apply = "--apply" in sys.argv
    levels = parse()
    plans = []
    failures = 0

    for level in levels:
        word = TARGETS.get(level.index)
        if not word:
            continue
        current = next((w for w in level.words if w["w"] == word), None)
        if current is None:
            print(f"Уровень {level.index}: «{word}» не найден")
            continue
        others = [w for w in level.words if w is not current]
        result = find_placement(others, word)
        if result is None:
            print(f"Уровень {level.index}: НЕ НАЙДЕНО место для «{word}»")
            failures += 1
            continue
        _, placement, overlap, new_cells = result
        plans.append((level.index, current, placement))
        print(
            f"Уровень {level.index}: «{word}» "
            f"({current['r']},{current['c']},d={current['d']}) -> "
            f"({placement['r']},{placement['c']},d={placement['d']}), "
            f"пересечений {overlap}, новых {new_cells}"
        )

    print(f"\nПереставлено: {len(plans)}, без места: {failures}")
    if not apply:
        print("Пробный прогон. Для записи добавьте --apply")
        return

    text = open(LEVELS_PATH, encoding="utf-8").read()
    counter = {"i": 0}
    by_level = {level: placement for level, _, placement in plans}

    def replace(match: re.Match) -> str:
        counter["i"] += 1
        index = counter["i"]
        if index not in by_level:
            return match.group(0)
        body = match.group(2)
        old = next(w for w in levels[index - 1].words if w["w"] == TARGETS[index])
        new = by_level[index]
        old_text = '{"w": "%s", "r": %d, "c": %d, "d": %d}' % (
            old["w"],
            old["r"],
            old["c"],
            old["d"],
        )
        new_text = '{"w": "%s", "r": %d, "c": %d, "d": %d}' % (
            new["w"],
            new["r"],
            new["c"],
            new["d"],
        )
        return (
            '{\n\t\t"letters": [%s],\n\t\t"words": [%s],\n\t}'
            % (match.group(1), body.replace(old_text, new_text))
        )

    text = re.sub(
        r"\{\s*\"letters\":\s*\[([^\]]*)\],\s*\"words\":\s*\[(.*?)\]\s*,?\s*\}",
        replace,
        text,
        flags=re.S,
    )
    open(LEVELS_PATH, "w", encoding="utf-8", newline="\n").write(text)
    print("levels.gd обновлён")


if __name__ == "__main__":
    main()
