"""Поиск слов, которые можно составить из букв уровня, но их нет в сетке.

Запуск: python tools/find_missing_words.py --freq ru_50k.txt [--all]
Нужен пакет pymorphy3 (pip install pymorphy3).
ru_50k.txt — частотный список (слово + число) для отсева редких слов.
"""

from __future__ import annotations

import itertools
import re
import sys
from collections import Counter

import pymorphy3

LEVELS_PATH = "levels.gd"
BONUS_PATH = "bonus_words.gd"
FREQ_LIMIT = 30000

CYRILLIC = re.compile(r"^[а-яё]+$")
BAD_TAGS = ("Name", "Surn", "Patr", "Geox", "Orgn", "Trad", "Abbr")


def load_levels() -> list[tuple[list[str], set[str]]]:
    text = open(LEVELS_PATH, encoding="utf-8").read()
    blocks = re.findall(r"\{\s*\"letters\":\s*\[([^\]]*)\],\s*\"words\":\s*\[(.*?)\]\s*,?\s*\}", text, re.S)
    levels = []
    for letters_raw, words_raw in blocks:
        letters = re.findall(r'"([^"]+)"', letters_raw)
        words = set(re.findall(r'"w":\s*"([^"]+)"', words_raw))
        levels.append(([w.lower() for w in letters], {w.lower() for w in words}))
    return levels


def load_bonus() -> dict[int, set[str]]:
    text = open(BONUS_PATH, encoding="utf-8").read()
    result = {}
    for level, words_raw in re.findall(r"(\d+):\s*\[([^\]]*)\]", text):
        result[int(level)] = {w.lower() for w in re.findall(r'"([^"]+)"', words_raw)}
    return result


def load_freq(path: str) -> dict[str, int]:
    ranks: dict[str, int] = {}
    with open(path, encoding="utf-8") as handle:
        for index, line in enumerate(handle):
            parts = line.split()
            if not parts:
                continue
            word = parts[0].lower().replace("ё", "е")
            if word not in ranks:
                ranks[word] = index + 1
    return ranks


def signatures(letters: list[str], min_len: int) -> set[str]:
    """Все сигнатуры подмультимножеств букв длиной от min_len."""
    counts = Counter(letters)
    items = sorted(counts.items())
    sigs = set()
    ranges = [range(c + 1) for _, c in items]
    for combo in itertools.product(*ranges):
        total = sum(combo)
        if min_len <= total <= len(letters):
            chars = []
            for (ch, _), amount in zip(items, combo):
                chars.extend(ch * amount)
            sigs.add("".join(sorted(chars)))
    return sigs


def main() -> None:
    show_all = "--all" in sys.argv
    freq_path = None
    if "--freq" in sys.argv:
        freq_path = sys.argv[sys.argv.index("--freq") + 1]
    freq_limit = FREQ_LIMIT
    if "--limit" in sys.argv:
        freq_limit = int(sys.argv[sys.argv.index("--limit") + 1])
    ranks = load_freq(freq_path) if freq_path else {}

    levels = load_levels()
    bonus = load_bonus()
    morph = pymorphy3.MorphAnalyzer()

    forms_by_sig: dict[str, set[str]] = {}
    for word in morph.dictionary.words.keys():
        w = word.lower().replace("ё", "е")
        if not (3 <= len(w) <= 6) or not CYRILLIC.match(w):
            continue
        forms_by_sig.setdefault("".join(sorted(w)), set()).add(w)

    parsed: dict[str, bool] = {}

    def is_common_noun(word: str) -> bool:
        if word in parsed:
            return parsed[word]
        p = morph.parse(word)[0]
        tag = p.tag
        good = (
            "NOUN" in tag
            and p.normal_form == word
            and not any(bad in tag for bad in BAD_TAGS)
            and (not ranks or ranks.get(word, 10**9) <= freq_limit)
        )
        parsed[word] = good
        return good

    total = 0
    for index, (letters, grid_words) in enumerate(levels, start=1):
        have = grid_words | bonus.get(index, set())
        found: set[str] = set()
        for sig in signatures(letters, 3):
            for form in forms_by_sig.get(sig, ()):
                if form in have or form in found:
                    continue
                if is_common_noun(form):
                    found.add(form)

        if not found:
            continue

        full_len = len(letters)
        full = sorted(w for w in found if len(w) == full_len)
        short = sorted(
            (w for w in found if len(w) < full_len),
            key=lambda w: (ranks.get(w, 10**9), w),
        )
        total += len(found)
        print(f"Уровень {index} ({''.join(letters)}), в сетке: {', '.join(sorted(grid_words))}")
        if full:
            print("  на все буквы:", ", ".join(full))
        if show_all and short:
            print("  короче:", ", ".join(short))
        elif short:
            shown = ", ".join(short[:15])
            print(f"  короче: {len(short)} шт. (самые частые: {shown})")
        print()

    print("Всего кандидатов:", total)


if __name__ == "__main__":
    main()
