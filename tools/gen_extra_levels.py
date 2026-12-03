"""Генератор дополнительных уровней 41-80 для игры «Собери слова».

Берёт частотный словарь существительных (ru_50k.txt) и список
нарицательных существительных (russian_nouns.txt), исключает всё,
что уже встречается в уровнях 1-40, и собирает 40 новых уровней
так, чтобы слова не повторялись.

Запуск:
    python tools/gen_extra_levels.py --freq ru_50k.txt --dict russian_nouns.txt
"""

from __future__ import annotations

import argparse
import collections
import random
import re
import sys
from pathlib import Path

import pymorphy3

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_levels as G  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
LEVELS_PATH = ROOT / "levels.gd"
BONUS_PATH = ROOT / "bonus_words.gd"

MIN_FREQ = 500        # частота слов, из которых собирается уровень
BASE_MIN_FREQ = 700   # частота слова-основы (набор букв)
MIN_BONUS_FREQ = 400  # частота бонусных слов
MAX_BONUS = 14        # максимум бонусных слов на уровень

# Дополнительно к чёрному списку gen_levels.py: грубое, заимствованное,
# имена/транслитерации и редкие слова, которые не хочется видеть в игре.
EXTRA_BLACKLIST = {
    "секс", "хрен", "фиг", "член", "зад", "поп", "сра", "бля", "мат",
    "еврей", "чувак", "чува", "баба", "мужик", "пацан", "мент",
    "крид", "хештег", "инет", "комп",
    "жопа", "сука", "сучка", "пенис", "хуй", "пизда", "блядь", "мразь",
    "гнида", "шлюха", "проститутка", "порно", "оргазм", "клитор",
    "сперма", "анус", "задница", "ссать", "срать", "какать", "гей",
    "пидор", "педик", "минет", "онанизм", "мастурбация", "дроч",
    "фрау", "мсье", "тат", "рей", "марь", "сант", "сми", "сити",
    "коул", "диаз", "рено", "нло", "биг", "асдер", "узи", "чел",
    "тан", "мэн", "бам", "кина", "логан", "рен", "снимка", "итам",
    "вика", "гуд", "дурь", "зеро", "копа", "ласа", "лан", "око", "рожа",
    "сливка", "торн", "трусик", "рвота", "худо", "унитаз", "купа", "куш",
    "чета", "вранье", "бон", "манер",
}

BLACKLIST = set(G.BLACKLIST) | EXTRA_BLACKLIST

# Сколько слов должно быть в уровне каждого размера.
SCHEDULE = {4: [4], 5: [5] * 15, 6: [5] * 24}
MAX_WORDS = {4: 5, 5: 6, 6: 6}
MIN_WORDS = {4: 3, 5: 4, 6: 4}


def load_freq(freq_file: str) -> collections.Counter:
    raw = {}
    with open(freq_file, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                raw[G.norm(parts[0])] = int(parts[1])

    morph = pymorphy3.MorphAnalyzer()
    freq = collections.Counter()
    for word, count in raw.items():
        if not re.fullmatch(r"[а-я]+", word):
            continue
        parse = morph.parse(word)[0]
        if parse.tag.POS != "NOUN":
            continue
        if {"Name", "Surn", "Patr", "Geox", "Orgn", "Trad"} & set(parse.tag.grammemes):
            continue
        lemma = G.norm(parse.normal_form)
        if G.is_word(lemma) and lemma not in BLACKLIST:
            freq[lemma] += count
    return freq


def load_levels() -> list[tuple[list[str], list[str]]]:
    text = LEVELS_PATH.read_text(encoding="utf-8")
    levels = []
    for letters_raw, words_raw in re.findall(
        r'"letters":\s*\[([^\]]*)\],\s*"words":\s*\[(.*?)\]\s*,?\s*\}', text, re.S
    ):
        letters = [w.lower() for w in re.findall(r'"([^"]+)"', letters_raw)]
        words = [w.lower() for w in re.findall(r'"w":\s*"([^"]+)"', words_raw)]
        levels.append((letters, words))
    return levels


def load_bonus() -> dict[int, list[str]]:
    text = BONUS_PATH.read_text(encoding="utf-8")
    result = {}
    for level, words_raw in re.findall(r"(\d+):\s*\[([^\]]*)\]", text):
        result[int(level)] = re.findall(r'"([^"]+)"', words_raw)
    return result


def make_candidate(base: str, index, freq, banned: set[str], used_sets: set[str]):
    if len(base) < 4 or freq.get(base, 0) < BASE_MIN_FREQ:
        return None
    if "".join(sorted(base)) in used_sets:
        return None

    compatible = G.compatible_words(base, index, freq)
    compatible = [w for w in compatible if w not in banned]
    if base not in compatible:
        compatible.insert(0, base)
    # Перевёртыши в одном уровне только путают игрока.
    pool_set = set(compatible)
    compatible = [w for w in compatible if w[::-1] not in pool_set or w == w[::-1]]

    chosen = compatible[: MAX_WORDS[len(base)]]
    if base not in chosen:
        chosen.append(base)
        chosen = chosen[: MAX_WORDS[len(base)]]
        if base not in chosen:
            chosen[-1] = base

    placed = G.place(chosen, freq)
    if len(placed) < MIN_WORDS[len(base)]:
        return None
    if len({p["w"] for p in placed}) < MIN_WORDS[len(base)]:
        return None
    quality = min(freq.get(p["w"], 0) for p in placed)
    return {
        "letters": list(base),
        "words": placed,
        "size": len(base),
        "count": len(placed),
        "quality": quality,
    }


def select_levels(levels, bonus, freq, index) -> list[dict]:
    old_grid = {w for _, words in levels for w in words}
    old_bonus = {w for words in bonus.values() for w in words}
    banned = old_grid | old_bonus
    used_sets = {"".join(sorted(letters)) for letters, _ in levels}

    groups: dict[int, list[dict]] = collections.defaultdict(list)
    for base in sorted(freq, key=lambda w: -freq[w]):
        candidate = make_candidate(base, index, freq, banned, used_sets)
        if candidate is not None:
            groups[candidate["size"]].append(candidate)

    selected: list[dict] = []
    used_words = set(banned)

    def pick(group: list[dict], target: int) -> dict | None:
        taken = {id(x) for x in selected}
        pool = [c for c in group if id(c) not in taken]
        pool.sort(key=lambda c: (abs(c["count"] - target), -c["quality"]))
        for c in pool:
            if {p["w"] for p in c["words"]} & used_words:
                continue
            return c
        return None

    for size in sorted(SCHEDULE):
        for target in SCHEDULE[size]:
            candidate = pick(groups[size], target)
            if candidate is None:
                raise SystemExit(f"не хватило уровней на {size} букв / {target} слов")
            selected.append(candidate)
            used_words |= {p["w"] for p in candidate["words"]}

    return selected


def bonus_words(level: dict, freq: collections.Counter) -> list[str]:
    wheel = collections.Counter("".join(level["letters"]))
    grid = {p["w"] for p in level["words"]}
    found = []
    for word, count in freq.items():
        if count < MIN_BONUS_FREQ or word in grid or word in BLACKLIST:
            continue
        if collections.Counter(word) <= wheel and word[::-1] not in grid:
            found.append((count, word))
    found.sort(key=lambda item: (-item[0], item[1]))
    return [word for _, word in found[:MAX_BONUS]]


def format_level(level: dict, rng: random.Random) -> str:
    words = sorted(level["words"], key=lambda p: (p["r"], p["c"]))
    words_gd = ", ".join(
        '{"w": "%s", "r": %d, "c": %d, "d": %d}'
        % (p["w"], p["r"], p["c"], p["d"])
        for p in words
    )
    # Кружки перемешиваем, но не даём случайно выложить ответ:
    # порядок не должен совпадать ни с одним словом уровня.
    answers = {p["w"] for p in level["words"]}
    letters = list(level["letters"])
    for _ in range(60):
        rng.shuffle(letters)
        if "".join(letters) not in answers:
            break
    letters_gd = ", ".join('"%s"' % ch for ch in letters)
    return '\t{\n\t\t"letters": [%s],\n\t\t"words": [%s],\n\t},' % (letters_gd, words_gd)


def format_bonus(number: int, words: list[str]) -> str:
    return '\t%d: [%s],' % (number, ", ".join('"%s"' % w for w in words))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--freq", required=True, help="частотный словарь (слово частота)")
    parser.add_argument("--dict", required=True, help="список существительных (по одному на строку)")
    parser.add_argument("--dry-run", action="store_true", help="только показать уровни")
    args = parser.parse_args()

    dict_words = {G.norm(w) for w in open(args.dict, encoding="utf-8") if G.norm(w)}
    freq = load_freq(args.freq)
    vocab = {w: c for w, c in freq.items() if w in dict_words}

    levels = load_levels()
    bonus = load_bonus()
    if len(levels) != 40:
        raise SystemExit(f"ожидались 40 уровней в levels.gd, найдено {len(levels)}")
    index = G.build_index([w for w in vocab if vocab[w] >= MIN_FREQ])

    selected = select_levels(levels, bonus, vocab, index)
    start = len(levels) + 1

    for number, level in enumerate(selected, start):
        words = ", ".join(p["w"] for p in level["words"])
        print(f"--- уровень {number}: {''.join(level['letters'])} ({words})")
        print(G.layout_text(level["words"]))
        print()

    if args.dry_run:
        return

    levels_text = LEVELS_PATH.read_text(encoding="utf-8").rstrip()
    assert levels_text.endswith("]")
    levels_text = levels_text[:-1].rstrip()
    rng = random.Random(2027)
    additions = "\n".join(format_level(level, rng) for level in selected)
    LEVELS_PATH.write_text(levels_text + "\n" + additions + "\n]\n", encoding="utf-8", newline="\n")

    bonus_text = BONUS_PATH.read_text(encoding="utf-8").rstrip()
    assert bonus_text.endswith("}")
    bonus_text = bonus_text[:-1].rstrip()
    bonus_rows = "\n".join(
        format_bonus(number, bonus_words(level, vocab))
        for number, level in enumerate(selected, start)
    )
    BONUS_PATH.write_text(bonus_text + "\n" + bonus_rows + "\n}\n", encoding="utf-8", newline="\n")

    print(f"готово: добавлено {len(selected)} уровней -> {LEVELS_PATH.name}, {BONUS_PATH.name}")


if __name__ == "__main__":
    main()
