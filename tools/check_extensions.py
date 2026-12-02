"""Поиск ложных продолжений слов: чужая буква вплотную к концу слова.

Запуск: python tools/check_extensions.py
"""

from __future__ import annotations

import re

LEVELS_PATH = "levels.gd"


def load_levels() -> list[tuple[list[str], list[dict]]]:
    text = open(LEVELS_PATH, encoding="utf-8").read()
    levels = []
    for letters_raw, words_raw in re.findall(
        r"\{\s*\"letters\":\s*\[([^\]]*)\],\s*\"words\":\s*\[(.*?)\]\s*,?\s*\}", text, re.S
    ):
        letters = [w.lower() for w in re.findall(r'"([^"]+)"', letters_raw)]
        words = []
        for item in re.finditer(
            r'\{"w":\s*"([^"]+)",\s*"r":\s*(-?\d+),\s*"c":\s*(-?\d+),\s*"d":\s*(-?\d+)\}',
            words_raw,
        ):
            words.append(
                {
                    "w": item.group(1).lower(),
                    "r": int(item.group(2)),
                    "c": int(item.group(3)),
                    "d": int(item.group(4)),
                }
            )
        levels.append((letters, words))
    return levels


def cells_of(word: dict) -> list[tuple[int, int]]:
    return [
        (word["r"] + (i if word["d"] == 1 else 0), word["c"] + (i if word["d"] == 0 else 0))
        for i in range(len(word["w"]))
    ]


def main() -> None:
    levels = load_levels()
    problems = 0
    for index, (letters, words) in enumerate(levels, start=1):
        owners: dict[tuple[int, int], list[str]] = {}
        for word in words:
            for cell in cells_of(word):
                owners.setdefault(cell, []).append(word["w"])

        found = False
        for word in words:
            step = (1, 0) if word["d"] == 1 else (0, 1)
            cells = cells_of(word)
            before = (cells[0][0] - step[0], cells[0][1] - step[1])
            after = (cells[-1][0] + step[0], cells[-1][1] + step[1])
            for position, label in ((before, "до"), (after, "после")):
                if position in owners and word["w"] not in owners[position]:
                    problems += 1
                    found = True
                    print(
                        f"Уровень {index}: «{word['w']}» продолжается {label} слова "
                        f"буквой от «{', '.join(owners[position])}» в {position}"
                    )
        if found:
            print(f"  буквы: {''.join(letters)}")
            print()

    print("Ложных продолжений:", problems)


if __name__ == "__main__":
    main()
