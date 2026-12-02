"""Поиск параллельных слов в соседних линиях (визуальные блоки).

Запуск: python tools/check_parallel.py [--min-overlap N]
По умолчанию ищет слова одного направления в соседней строке/столбце,
которые перекрываются хотя бы по 2 клеткам.
"""

from __future__ import annotations

import re
import sys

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
    min_overlap = 2
    if "--min-overlap" in sys.argv:
        min_overlap = int(sys.argv[sys.argv.index("--min-overlap") + 1])

    levels = load_levels()
    problems = 0
    for index, (letters, words) in enumerate(levels, start=1):
        found = False
        for i in range(len(words)):
            for j in range(i + 1, len(words)):
                a, b = words[i], words[j]
                if a["d"] != b["d"]:
                    continue
                line_a = a["r"] if a["d"] == 0 else a["c"]
                line_b = b["r"] if b["d"] == 0 else b["c"]
                if abs(line_a - line_b) != 1:
                    continue
                sa, ea = span(a)
                sb, eb = span(b)
                overlap = min(ea, eb) - max(sa, sb) + 1
                if overlap >= min_overlap:
                    problems += 1
                    found = True
                    axis = "строки" if a["d"] == 0 else "столбца"
                    print(
                        f"Уровень {index}: «{a['w']}» и «{b['w']}» "
                        f"в соседних {axis} ({line_a} и {line_b}), пересечение {overlap}"
                    )
        if found:
            print(f"  буквы: {''.join(letters)}")
            print()

    print("Параллельных примыканий:", problems)


if __name__ == "__main__":
    main()
