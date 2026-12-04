"""Генератор уровней 81-100 с 7 буквами на колесе.

Уровни 1-80 не меняются: скрипт читает levels.gd, оставляет первые
80 уровней и заменяет только 81-100. В каждом новом уровне 7 букв
и 7 слов, слова не повторяют сетки и бонусы уровней 1-80, а внутри
81-100 повторы сведены к минимуму (ILP).

Нужны частотный словарь и список существительных:
    pip install pymorphy3 "pulp<4"
    python tools/gen_levels_81_100.py --freq ru_50k.txt --dict russian_nouns.txt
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
import gen_extra_levels as E  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
LEVELS_PATH = ROOT / "levels.gd"
BONUS_PATH = ROOT / "bonus_words.gd"

MIN_FREQ = 300
BASE_MIN_FREQ = 500
MIN_BONUS_FREQ = 400
MAX_BONUS = 14
POOL_SIZE = 12
COUNT = 20
START = 81
KEEP = 80
WORDS_PER_LEVEL = 7

EXTRA_BLACKLIST = {
    "стерва", "старое", "моча", "фига",
    "марго", "иуда", "дебил", "росс", "фокс", "попка", "каппа",
    "арча", "чара", "вено", "морфин", "бай",
}
BLACKLIST = set(E.BLACKLIST) | EXTRA_BLACKLIST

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
        if 3 <= len(lemma) <= 7 and lemma in nouns and lemma not in BLACKLIST:
            freq[lemma] += count
    return {word: count for word, count in freq.items()}


def parse_levels():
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


def parse_bonus() -> dict[int, list[str]]:
    text = BONUS_PATH.read_text(encoding="utf-8")
    return {
        int(number): re.findall(r'"([^"]+)"', words_raw)
        for number, words_raw in re.findall(r"(\d+): \[([^\]]*)\]", text)
    }


def build_candidates(vocab, index, used, old_sets):
    def compatible(pool: str) -> list[str]:
        counts = collections.Counter(pool)
        found = set()
        for size in range(1, len(set(pool)) + 1):
            for combo in itertools.combinations(set(pool), size):
                found.update(index.get(frozenset(combo), ()))
        result = [
            w for w in found if collections.Counter(w) <= counts and w not in used
        ]
        result.sort(key=lambda w: (-vocab[w], w))
        return result

    pools = {}
    for base in vocab:
        if vocab[base] < BASE_MIN_FREQ:
            continue
        if len(base) == 7:
            key = "".join(sorted(base))
            if key not in old_sets:
                pools.setdefault(key, base)
        elif len(base) == 6:
            for extra in "оеаинтсрвлкмдпуяыьгзбчйжшюцщэфх":
                key = "".join(sorted(base + extra))
                if key not in old_sets:
                    pools.setdefault(key, base + extra)

    scored = []
    for pool in pools.values():
        comp = compatible(pool)
        if len(comp) >= WORDS_PER_LEVEL:
            scored.append((min(vocab[w] for w in comp[:WORDS_PER_LEVEL]), pool, comp))
    scored.sort(reverse=True)

    candidates = []
    seen = set()
    for score, pool, comp in scored:
        found = None
        first = comp[:POOL_SIZE]
        for size in (WORDS_PER_LEVEL, WORDS_PER_LEVEL + 1, WORDS_PER_LEVEL + 2):
            if len(first) < size:
                break
            for combo in itertools.combinations(first, size):
                placed = G.place(list(combo), vocab)
                if len(placed) == WORDS_PER_LEVEL:
                    quality = min(vocab.get(p["w"], 0) for p in placed)
                    found = {"letters": list(pool), "words": placed, "quality": quality}
                    break
            if found:
                break
        key = "".join(sorted(pool))
        if found and key not in seen:
            seen.add(key)
            candidates.append(found)
    return candidates


def solve(candidates) -> list[dict]:
    try:
        import pulp
    except ImportError:
        raise SystemExit('нужен пакет pulp: pip install "pulp<4"')

    problem = pulp.LpProblem("levels_81_100", pulp.LpMaximize)
    x = [pulp.LpVariable(f"x_{i}", cat="Binary") for i in range(len(candidates))]
    words = sorted({p["w"] for c in candidates for p in c["words"]})
    y = {word: pulp.LpVariable(f"y_{i}", cat="Binary") for i, word in enumerate(words)}

    problem += 1000000 * pulp.lpSum(y.values()) + pulp.lpSum(
        c["quality"] * x[i] for i, c in enumerate(candidates)
    )
    problem += pulp.lpSum(x) == COUNT

    keys = collections.defaultdict(list)
    for i, c in enumerate(candidates):
        keys["".join(sorted(c["letters"]))].append(x[i])
    for group in keys.values():
        problem += pulp.lpSum(group) <= 1

    usage = collections.defaultdict(list)
    for i, c in enumerate(candidates):
        for p in c["words"]:
            usage[p["w"]].append(x[i])
    for word, group in usage.items():
        problem += pulp.lpSum(group) <= 2
        problem += y[word] <= pulp.lpSum(group)

    status = problem.solve(pulp.PULP_CBC_CMD(msg=False, timeLimit=300))
    if pulp.LpStatus[status] != "Optimal":
        raise SystemExit("не удалось подобрать 20 уровней")
    return [c for i, c in enumerate(candidates) if pulp.value(x[i]) > 0.5]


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
    parser.add_argument("--freq", required=True)
    parser.add_argument("--dict", required=True)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    vocab = load_vocab(args.freq, args.dict)
    index = G.build_index([w for w in vocab if vocab[w] >= MIN_FREQ])

    levels = parse_levels()
    if len(levels) < KEEP:
        raise SystemExit(f"в levels.gd меньше {KEEP} уровней: {len(levels)}")
    first = levels[:KEEP]
    used = {p["w"] for _, words in first for p in words}
    used |= {w for number, words in parse_bonus().items() if number <= KEEP for w in words}
    old_sets = {"".join(sorted(letters)) for letters, _ in first}

    candidates = build_candidates(vocab, index, used, old_sets)
    print("кандидатов:", len(candidates))
    selected = solve(candidates)
    all_words = [p["w"] for c in selected for p in c["words"]]
    print("слов:", len(all_words), "уникальных:", len(set(all_words)))

    rng = random.Random(2029)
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
    if len(blocks) < KEEP:
        raise SystemExit("не удалось разобрать уровни в levels.gd")
    head = levels_text[: blocks[KEEP - 1].end()]
    tail = "\n" + "\n".join(format_level(l["letters"], l["words"], rng) for l in selected) + "\n]\n"
    LEVELS_PATH.write_text(head + tail, encoding="utf-8", newline="\n")

    bonus_text = BONUS_PATH.read_text(encoding="utf-8")
    rows = list(re.finditer(r"\t%d: \[[^\]]*\]," % KEEP, bonus_text))
    if not rows:
        raise SystemExit("не удалось разобрать bonus_words.gd")
    bonus_head = bonus_text[: rows[0].end()]
    bonus_tail = "\n" + "\n".join(
        '\t%d: [%s],'
        % (number, ", ".join('"%s"' % w for w in bonus_words(level, vocab)))
        for number, level in enumerate(selected, START)
    ) + "\n}\n"
    BONUS_PATH.write_text(bonus_head + bonus_tail, encoding="utf-8", newline="\n")

    print("готово: уровни 81-100 — %d" % len(selected))


if __name__ == "__main__":
    main()
