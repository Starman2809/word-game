"""Аудит уровней на слова-перевёртыши.

Запуск: python tools/check_reverses.py
"""

from __future__ import annotations

import re

LEVELS_PATH = "levels.gd"
BONUS_PATH = "bonus_words.gd"


def load_levels() -> list[tuple[list[str], set[str]]]:
    text = open(LEVELS_PATH, encoding="utf-8").read()
    levels = []
    for letters_raw, words_raw in re.findall(
        r"\{\s*\"letters\":\s*\[([^\]]*)\],\s*\"words\":\s*\[(.*?)\]\s*,?\s*\}", text, re.S
    ):
        words = {w.lower() for w in re.findall(r'"w":\s*"([^"]+)"', words_raw)}
        letters = [w.lower() for w in re.findall(r'"([^"]+)"', letters_raw)]
        levels.append((letters, words))
    return levels


def load_bonus() -> dict[int, set[str]]:
    text = open(BONUS_PATH, encoding="utf-8").read()
    result = {}
    for level, words_raw in re.findall(r"(\d+):\s*\[([^\]]*)\]", text):
        result[int(level)] = {w.lower() for w in re.findall(r'"([^"]+)"', words_raw)}
    return result


def main() -> None:
    levels = load_levels()
    bonus = load_bonus()
    total_pairs = 0
    total_bonus_rev = 0

    for index, (letters, words) in enumerate(levels, start=1):
        with_bonus = words | bonus.get(index, set())
        pairs = set()
        for word in with_bonus:
            rev = word[::-1]
            if rev != word and rev in with_bonus:
                pairs.add(tuple(sorted((word, rev))))
        bonus_rev = sorted(
            b for b in bonus.get(index, set()) if b[::-1] in words and b not in words
        )
        if pairs or bonus_rev:
            print(f"Уровень {index} ({''.join(letters)}): сетка {', '.join(sorted(words))}")
            if pairs:
                total_pairs += len(pairs)
                print("  пары-перевёртыши:", ", ".join(" ↔ ".join(pair) for pair in sorted(pairs)))
            if bonus_rev:
                total_bonus_rev += len(bonus_rev)
                print("  бонус = перевёртыш слова сетки:", ", ".join(bonus_rev))
            print()

    print("Всего пар-перевёртышей:", total_pairs)
    print("Бонусных слов-перевёртышей сетки:", total_bonus_rev)


if __name__ == "__main__":
    main()
