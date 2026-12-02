"""Генератор уровней для игры «Собери слова».

Берёт словарь существительных, выбирает набор букв (3-6),
находит все слова, которые из них собираются, и укладывает их
в кроссворд с пересечениями.

Запуск:  python tools/gen_levels.py
Результат: levels.gd (константа LEVELS для Godot).
"""

import collections
import random
import re
import sys
from itertools import combinations

sys.stdout.reconfigure(encoding="utf-8")

WORDS_DIR = r"E:\Temp\Temp\opencode\words"
# Можно передать путь первым аргументом, чтобы собрать уровни «на пробу».
OUT_GD = sys.argv[1] if len(sys.argv) > 1 else r"C:\Users\Prog\Documents\Проект по умолчанию\word-game\levels.gd"

MIN_FREQ = 250       # насколько часто слово встречается в текстах
BASE_MIN_FREQ = 500  # частота слова, из букв которого собирается уровень

# Совсем странные/заимствованные/грубые слова, которые не хочется видеть в игре.
# Часть добавлена по результатам аудита levels.gd (аудит: E:\Temp\Temp\opencode\audit_report.md).
BLACKLIST = {
    "хер", "шнапс", "донг", "пси", "тау", "эрос", "вона", "маман",
    "гетто", "миссис", "сэр", "мистер", "счет", "дон", "дура", "ама",
    "смс", "тако", "вест", "рэп", "интернет",
    # аудит: редкое/неугадываемое
    "рута",
    # аудит: технические слова
    "тор", "урод", "сан", "пак",
    # «морг», «скот», «дурак», «водка», «девка» — нормальные существительные,
    # остаются в уровнях 9, 11, 17, 19, 20: замены из тех же букв нет.
}

# Сколько уровней каждого размера и сколько слов в них.
SCHEDULE = {
    3: [2, 2, 2],
    4: [3, 3, 3, 4, 4, 4, 4, 5, 5],
    5: [3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 6, 6, 6],
    6: [4, 4, 4, 4, 4, 5, 5, 5, 5, 5, 6, 6, 6, 6],
}


def norm(w: str) -> str:
    return w.strip().lower().replace("ё", "е")


def is_word(w: str) -> bool:
    return re.fullmatch(r"[а-я]{3,6}", w) is not None


def load_words():
    """Приводит частотный список к начальной форме и оставляет только
    нарицательные существительные: без глаголов, прилагательных и имён."""
    import pymorphy3

    raw = {}
    with open(WORDS_DIR + r"\freq.txt", encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                raw[norm(parts[0])] = int(parts[1])

    morph = pymorphy3.MorphAnalyzer()
    freq = collections.Counter()
    for w, count in raw.items():
        if not re.fullmatch(r"[а-я]+", w):
            continue
        tag = morph.parse(w)[0].tag
        if tag.POS != "NOUN":
            continue
        if {"Name", "Surn", "Patr", "Geox", "Orgn", "Trad"} & set(tag.grammemes):
            continue
        lemma = norm(morph.parse(w)[0].normal_form)
        if is_word(lemma) and lemma not in BLACKLIST:
            freq[lemma] += count

    words = [w for w in freq if freq[w] >= MIN_FREQ]
    return words, freq


def build_index(words):
    idx = collections.defaultdict(list)
    for w in words:
        idx[frozenset(w)].append(w)
    return idx


def compatible_words(pool: str, index, freq):
    """Слова, которые можно собрать из букв pool (каждая буква не чаще, чем в pool)."""
    pool_cnt = collections.Counter(pool)
    found = set()
    letters = list(set(pool))
    for size in range(1, len(letters) + 1):
        for combo in combinations(letters, size):
            for w in index.get(frozenset(combo), ()):
                found.add(w)

    result = []
    for w in found:
        if w in BLACKLIST:
            continue
        if collections.Counter(w) <= pool_cnt:
            result.append(w)
    result.sort(key=lambda w: (-freq.get(w, 0), w))
    return result


DIRS = ((0, 1), (1, 0))  # h, v


def can_place(grid, word, r, c, dr, dc):
    crossings = 0
    for i, ch in enumerate(word):
        rr, cc = r + dr * i, c + dc * i
        cur = grid.get((rr, cc))
        if cur is not None:
            if cur != ch:
                return None
            crossings += 1
        else:
            # Параллельные клетки должны быть пустыми, иначе слова
            # встанут вплотную и кроссворд будет нечитаемым.
            for pr, pc in ((dc, dr), (-dc, -dr)):
                if (rr + pr, cc + pc) in grid:
                    return None

    if crossings == 0:
        return None
    if crossings == len(word):
        return None  # слово полностью совпало с уже стоящим

    # Торцы не должны упираться в другие слова.
    if (r - dr, c - dc) in grid:
        return None
    if (r + dr * len(word), c + dc * len(word)) in grid:
        return None

    return crossings


def place(words, freq):
    """Укладывает слова в кроссворд. Возвращает список размещений."""
    words = sorted(words, key=lambda w: (-len(w), -freq.get(w, 0)))
    if not words:
        return []

    grid = {}
    placed = []
    first = words[0]
    for i, ch in enumerate(first):
        grid[(0, i)] = ch
    placed.append({"w": first, "r": 0, "c": 0, "d": 0})

    for word in words[1:]:
        best = None
        for (r, c), ch in grid.items():
            for i, wch in enumerate(word):
                if wch != ch:
                    continue
                for d, (dr, dc) in enumerate(DIRS):
                    sr, sc = r - dr * i, c - dc * i
                    cross = can_place(grid, word, sr, sc, dr, dc)
                    if cross is None:
                        continue
                    # Больше пересечений и компактнее — лучше.
                    rows = abs(dr) * (len(word) - 1)
                    cols = abs(dc) * (len(word) - 1)
                    score = cross * 100 - (rows + cols)
                    if best is None or score > best[0]:
                        best = (score, sr, sc, d, dr, dc)

        if best is None:
            continue

        _, sr, sc, d, dr, dc = best
        for i, ch in enumerate(word):
            grid[(sr + dr * i, sc + dc * i)] = ch
        placed.append({"w": word, "r": sr, "c": sc, "d": d})

    min_r = min(p["r"] for p in placed)
    min_c = min(p["c"] for p in placed)
    for p in placed:
        p["r"] -= min_r
        p["c"] -= min_c

    return placed


def layout_text(placed):
    cells = {}
    for p in placed:
        for i, ch in enumerate(p["w"]):
            r = p["r"] + (i if p["d"] == 1 else 0)
            c = p["c"] + (i if p["d"] == 0 else 0)
            cells[(r, c)] = ch
    h = max(r for r, _ in cells) + 1
    w = max(c for _, c in cells) + 1
    return "\n".join(" ".join(cells.get((r, c), "·") for c in range(w)) for r in range(h))


def build_levels(words, index, freq):
    levels = []
    seen = set()

    for base in sorted(words, key=lambda w: -freq.get(w, 0)):
        if len(base) < 3 or freq.get(base, 0) < BASE_MIN_FREQ:
            continue

        key = "".join(sorted(base))
        if key in seen:
            continue

        comp = compatible_words(base, index, freq)
        if len(comp) < 2:
            continue

        max_words = {3: 4, 4: 5, 5: 6, 6: 6}[len(base)]
        chosen = comp[:max_words]
        if base not in chosen:
            chosen.append(base)

        placed = place(chosen, freq)
        if len(placed) < 2:
            continue

        seen.add(key)
        levels.append({
            "letters": list(base),
            "words": placed,
            "size": len(base),
            "count": len(placed),
            "quality": min(freq.get(p["w"], 0) for p in placed),
        })

    return levels


def pick(group, target, used):
    pool = [lv for lv in group if id(lv) not in used]
    if not pool:
        return None
    pool.sort(key=lambda lv: (abs(lv["count"] - target), -lv["quality"]))
    return pool[0]


def main():
    words, freq = load_words()
    index = build_index(words)
    print(f"слов в словаре: {len(words)}")

    levels = build_levels(words, index, freq)
    by_size = collections.defaultdict(list)
    for lv in levels:
        by_size[lv["size"]].append(lv)
    print("пулов по размерам:", {k: len(v) for k, v in sorted(by_size.items())})

    used = set()
    result = []
    for size in (3, 4, 5, 6):
        for target in SCHEDULE[size]:
            lv = pick(by_size[size], target, used)
            if lv is None:
                print(f"!! не хватило уровней на {size} букв / {target} слов")
                continue
            used.add(id(lv))
            result.append(lv)

    rng = random.Random(2026)
    out = []
    for i, lv in enumerate(result, 1):
        letters = list(lv["letters"])
        # Кружки перемешиваем, но не даём случайно выложить ответ:
        # порядок не должен совпадать ни с одним словом уровня.
        answer_words = {p["w"] for p in lv["words"]}
        for _ in range(60):
            rng.shuffle(letters)
            if "".join(letters) not in answer_words:
                break

        words_gd = []
        for p in sorted(lv["words"], key=lambda p: (p["r"], p["c"])):
            words_gd.append(
                '{"w": %s, "r": %d, "c": %d, "d": %d}'
                % ('"' + p["w"] + '"', p["r"], p["c"], p["d"])
            )

        out.append(
            '\t{\n\t\t"letters": [%s],\n\t\t"words": [%s],\n\t},'
            % (", ".join('"' + ch + '"' for ch in letters), ", ".join(words_gd))
        )

        print(f"\n--- уровень {i}: {''.join(lv['letters'])}  слов={len(lv['words'])}")
        print("  " + ", ".join(p["w"] for p in lv["words"]))
        print(layout_text(lv["words"]))

    with open(OUT_GD, "w", encoding="utf-8") as f:
        f.write("extends RefCounted\n")
        f.write("## Уровни генерируются tools/gen_levels.py. Не редактировать вручную.\n\n")
        f.write("const LEVELS := [\n")
        f.write("\n".join(out))
        f.write("\n]\n")

    print(f"\nготово: {len(result)} уровней -> {OUT_GD}")


if __name__ == "__main__":
    main()
