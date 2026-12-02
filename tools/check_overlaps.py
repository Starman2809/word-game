"""Поиск склеенных слов: одинаковое направление, общие или касающиеся клетки.

Запуск: python tools/check_overlaps.py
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


def span(word: dict) -> tuple[int, int]:
    start = word["c"] if word["d"] == 0 else word["r"]
    return start, start + len(word["w"]) - 1


def main() -> None:
    levels = load_levels()
    problems = 0
    for index, (letters, words) in enumerate(levels, start=1):
        found = False
        for i in range(len(words)):
            for j in range(i + 1, len(words)):
                a, b = words[i], words[j]
                if a["d"] != b["d"]:
                    continue
                if a["d"] == 0 and a["r"] != b["r"]:
                    continue
                if a["d"] == 1 and a["c"] != b["c"]:
                    continue
                sa, ea = span(a)
                sb, eb = span(b)
                if sa <= eb + 1 and sb <= ea + 1:
                    problems += 1
                    found = True
                    print(
                        f"Уровень {index}: «{a['w']}» и «{b['w']}» "
                        f"на одной линии ({a['r']},{a['c']},d={a['d']})"
                    )
        if found:
            print(f"  буквы: {''.join(letters)}")
            print()

    print("Склеенных пар:", problems)


if __name__ == "__main__":
    main()
