"""Генератор уровней 41-60 для игры «Собери слова» (6 букв, 6 слов).

Этой версией собраны текущие уровни 41-60. Скрипт рассчитан на файл
с 40 уровнями и пересобирает хвост 41-80 в 6-буквенном виде, поэтому
на актуальном levels.gd его запускать нельзя.
Для уровней 61-80 с 7 буквами используйте tools/gen_levels_61_80.py.

Правила:
- уровни 41-60 — по 6 слов в сетке, 6 букв на колесе;
- слова из сеток уровней 1-40 не повторяются (бонусные слова 1-40
  могут стать ответами — это не повтор ответа);
- внутри 41-80 повторы сведены к минимуму (ILP-выбор).

Нужны частотный словарь и список существительных:
    pip install pymorphy3 "pulp<4"
    python tools/gen_extra_levels.py --freq ru_50k.txt --dict russian_nouns.txt

ru_50k.txt — частотный список (слово и частота), russian_nouns.txt —
список нарицательных существительных (по одному на строке).
"""

from __future__ import annotations

import argparse
import collections
import itertools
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

MIN_FREQ = 300        # частота слов, из которых собирается уровень
BASE_MIN_FREQ = 500   # частота слова-основы (набор букв)
MIN_BONUS_FREQ = 400  # частота бонусных слов
MAX_BONUS = 14        # максимум бонусных слов на уровень
POOL_SIZE = 12        # сколько частых слов перебираем при укладке

COUNT_SIX = 20        # уровней 41-60
COUNT_SEVEN = 20      # уровней 61-80
START = 41
WORDS_PER_LEVEL = {6: 6, 7: 7}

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
    # редкие/неуместные для игры
    "одр", "каре", "скип", "плаз", "уза", "пря", "лет", "маки", "тори",
    "бел", "негр", "героин", "аборт", "киска", "хам", "гад", "отброс",
    "сак", "кал", "риза", "пат", "гран", "пери", "трип", "дора", "порка",
    "сопля", "сопляк", "стукач", "закрой", "поляк", "араб", "разок",
    "перси", "лука", "хон", "вист",
}

BLACKLIST = set(G.BLACKLIST) | EXTRA_BLACKLIST

LEVEL_BLOCK_RE = re.compile(
    r'\t\{\n\t\t"letters": \[([^\]]*)\],\n\t\t"words": \[(.*?)\],\n\t\},',
    re.S,
)
WORD_RE = re.compile(r'\{"w": "([^"]+)", "r": (-?\d+), "c": (-?\d+), "d": (\d+)\}')


def load_vocab(freq_file: str, dict_file: str) -> dict[str, int]:
    raw = {}
    with open(freq_file, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                raw[G.norm(parts[0])] = int(parts[1])

    nouns = {G.norm(w) for w in open(dict_file, encoding="utf-8") if G.norm(w)}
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
        if G.is_word(lemma) and lemma in nouns and lemma not in BLACKLIST:
            freq[lemma] += count
    return {word: count for word, count in freq.items()}


def parse_levels() -> list[tuple[list[str], list[dict]]]:
    text = LEVELS_PATH.read_text(encoding="utf-8")
    levels = []
    for letters_raw, words_raw in LEVEL_BLOCK_RE.findall(text):
        letters = [w.lower() for w in re.findall(r'"([^"]+)"', letters_raw)]
        words = [
            {"w": w, "r": int(r), "c": int(c), "d": int(d)}
            for w, r, c, d in WORD_RE.findall(words_raw)
        ]
        levels.append((letters, words))
    return levels


def format_level(letters: list[str], words: list[dict], rng: random.Random) -> str:
    answers = {p["w"] for p in words}
    shuffled = list(letters)
    for _ in range(60):
        rng.shuffle(shuffled)
        if "".join(shuffled) not in answers:
            break
    letters_gd = ", ".join('"%s"' % ch for ch in shuffled)
    words_gd = ", ".join(
        '{"w": "%s", "r": %d, "c": %d, "d": %d}'
        % (p["w"], p["r"], p["c"], p["d"])
        for p in sorted(words, key=lambda p: (p["r"], p["c"]))
    )
    return '\t{\n\t\t"letters": [%s],\n\t\t"words": [%s],\n\t},' % (letters_gd, words_gd)


def build_candidates(vocab, index, old_grid, old_sets):
    groups: dict[int, list[dict]] = {6: [], 7: []}
    for base in sorted(vocab, key=lambda w: -vocab[w]):
        if len(base) not in (5, 6) or vocab[base] < BASE_MIN_FREQ:
            continue
        if base in BLACKLIST or "".join(sorted(base)) in old_sets:
            continue

        compatible = G.compatible_words(base, index, vocab)
        compatible = [w for w in compatible if w not in old_grid and w not in BLACKLIST]
        if base not in compatible:
            compatible.insert(0, base)
        pool = compatible[:POOL_SIZE]
        if len(pool) < 6:
            continue

        for size in (6, 7):
            if len(base) == 5 and size == 7:
                continue
            variants = []
            for combo in itertools.combinations(pool, size):
                placed = G.place(list(combo), vocab)
                if len(placed) == size:
                    quality = min(vocab.get(p["w"], 0) for p in placed)
                    variants.append({"letters": list(base), "words": placed, "quality": quality})
            variants.sort(key=lambda c: -c["quality"])
            for variant in variants[:3]:
                variant["size"] = size
                groups[size].append(variant)
    return groups


def solve(groups) -> list[dict]:
    try:
        import pulp
    except ImportError:
        raise SystemExit('нужен пакет pulp: pip install "pulp<4"')

    candidates = [(size, idx, cand) for size in (6, 7) for idx, cand in enumerate(groups[size])]

    def attempt(cap: int):
        problem = pulp.LpProblem("levels", pulp.LpMaximize)
        variables = {
            (size, idx): pulp.LpVariable(f"x_{size}_{idx}", cat="Binary")
            for size, idx, _ in candidates
        }
        words = sorted({p["w"] for _, _, cand in candidates for p in cand["words"]})
        used = {word: pulp.LpVariable(f"y_{i}", cat="Binary") for i, word in enumerate(words)}

        problem += 1000000 * pulp.lpSum(used.values()) + pulp.lpSum(
            cand["quality"] * variables[(size, idx)] for size, idx, cand in candidates
        )
        problem += pulp.lpSum(v for (size, _), v in variables.items() if size == 6) == COUNT_SIX
        problem += pulp.lpSum(v for (size, _), v in variables.items() if size == 7) == COUNT_SEVEN

        by_key = collections.defaultdict(list)
        for size, idx, cand in candidates:
            by_key[(size, "".join(sorted(cand["letters"])))].append(variables[(size, idx)])
        for _, vars_ in by_key.items():
            problem += pulp.lpSum(vars_) <= 1
        all_keys = collections.defaultdict(list)
        for size, idx, cand in candidates:
            all_keys["".join(sorted(cand["letters"]))].append(variables[(size, idx)])
        for _, vars_ in all_keys.items():
            problem += pulp.lpSum(vars_) <= 1

        by_word = collections.defaultdict(list)
        for size, idx, cand in candidates:
            for p in cand["words"]:
                by_word[p["w"]].append(variables[(size, idx)])
        for word, vars_ in by_word.items():
            problem += pulp.lpSum(vars_) <= cap
            problem += used[word] <= pulp.lpSum(vars_)

        status = problem.solve(pulp.PULP_CBC_CMD(msg=False, timeLimit=300))
        if pulp.LpStatus[status] != "Optimal":
            return None
        chosen = [cand for size, idx, cand in candidates if pulp.value(variables[(size, idx)]) > 0.5]
        if len(chosen) != COUNT_SIX + COUNT_SEVEN:
            return None
        return chosen

    for cap in (2, 3):
        chosen = attempt(cap)
        if chosen is not None:
            return chosen
    raise SystemExit("не удалось собрать 40 уровней без сильных повторов")


def bonus_words(level: dict, vocab: dict[str, int]) -> list[str]:
    wheel = collections.Counter("".join(level["letters"]))
    grid = {p["w"] for p in level["words"]}
    found = []
    for word, count in vocab.items():
        if count < MIN_BONUS_FREQ or word in grid or word in BLACKLIST:
            continue
        if collections.Counter(word) <= wheel and word[::-1] not in grid:
            found.append((count, word))
    found.sort(key=lambda item: (-item[0], item[1]))
    return [word for _, word in found[:MAX_BONUS]]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--freq", required=True, help="частотный словарь (слово частота)")
    parser.add_argument("--dict", required=True, help="список существительных (по одному на строке)")
    parser.add_argument("--dry-run", action="store_true", help="только показать уровни")
    args = parser.parse_args()

    vocab = load_vocab(args.freq, args.dict)
    index = G.build_index([w for w in vocab if vocab[w] >= MIN_FREQ])

    levels = parse_levels()
    if len(levels) != 40:
        raise SystemExit(
            "gen_extra_levels.py рассчитан на файл с 40 уровнями; "
            "для уровней 61-80 с 7 буквами используйте tools/gen_levels_61_80.py"
        )
    first40 = levels[:40]
    old_grid = {p["w"] for _, words in first40 for p in words}
    old_sets = {"".join(sorted(letters)) for letters, _ in first40}

    groups = build_candidates(vocab, index, old_grid, old_sets)
    print("кандидатов:", {size: len(cands) for size, cands in groups.items()})
    selected = solve(groups)
    selected.sort(key=lambda c: (c["size"], -c["quality"]))
    six = [c for c in selected if c["size"] == 6]
    seven = [c for c in selected if c["size"] == 7]
    selected = six + seven
    all_words = [p["w"] for level in selected for p in level["words"]]
    print("слов:", len(all_words), "уникальных:", len(set(all_words)))

    rng = random.Random(2027)
    for number, level in enumerate(selected, START):
        print(
            "--- уровень %d: %s (%s)"
            % (number, "".join(level["letters"]), ", ".join(p["w"] for p in level["words"]))
        )
        print(G.layout_text(level["words"]))
        print()

    if args.dry_run:
        return

    levels_text = LEVELS_PATH.read_text(encoding="utf-8")
    blocks = list(LEVEL_BLOCK_RE.finditer(levels_text))
    if len(blocks) < 40:
        raise SystemExit("не удалось разобрать уровни в levels.gd")
    head = levels_text[: blocks[39].end()]
    tail = "\n" + "\n".join(format_level(l["letters"], l["words"], rng) for l in selected) + "\n]\n"
    LEVELS_PATH.write_text(head + tail, encoding="utf-8", newline="\n")

    bonus_text = BONUS_PATH.read_text(encoding="utf-8")
    rows = list(re.finditer(r"\t40: \[[^\]]*\],", bonus_text))
    if not rows:
        raise SystemExit("не удалось разобрать bonus_words.gd")
    bonus_head = bonus_text[: rows[0].end()]
    bonus_tail = "\n" + "\n".join(
        '\t%d: [%s],'
        % (number, ", ".join('"%s"' % w for w in bonus_words(level, vocab)))
        for number, level in enumerate(selected, START)
    ) + "\n}\n"
    BONUS_PATH.write_text(bonus_head + bonus_tail, encoding="utf-8", newline="\n")

    print(f"готово: уровней 41-80 — {len(selected)}")


if __name__ == "__main__":
    main()
