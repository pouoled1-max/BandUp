#!/usr/bin/env python3
"""Checks every content file before a build. Fails the build on any real error.

- JSON loads and matches the shapes the app expects
- question numbers run 1-40 for Reading and for Listening, ids are unique
- every answer is a valid option key, or (typed answers) obeys the word limit
- every evidence quote appears word for word in the passage / script
- typed answers can be found in the source text
- writing charts are consistent, pie charts add up to 100
- prints answer balance for multiple choice and T/F/NG (no reliable "longest option" pattern)
"""
import json
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "BandUp" / "Resources" / "Content"
errors: list[str] = []
warnings: list[str] = []


def err(msg):
    errors.append(msg)


def warn(msg):
    warnings.append(msg)


def load(name):
    try:
        return json.loads((ROOT / name).read_text(encoding="utf-8"))
    except Exception as e:  # noqa: BLE001
        err(f"{name}: cannot load ({e})")
        return None


# Same rules as Grader.normalize / countedWords in the app
def normalize(raw: str) -> str:
    s = raw.lower().replace("’", "'").replace("‘", "'").replace("–", "-").replace("—", "-")
    s = re.sub(r"(?<=\d),(?=\d{3})", "", s)
    s = s.replace("-", " ")
    s = "".join(ch if (ch.isalnum() or ch in " ':.") else " " for ch in s)
    s = re.sub(r"\.(?!\d)", " ", s)
    words = s.split()
    while len(words) > 1 and words[0] in ("the", "a", "an"):
        words.pop(0)
    return " ".join(words)


NUMBER_WORDS = set("one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen "
                   "twenty thirty forty fifty sixty seventy eighty ninety hundred thousand million and".split())


def counted_words(raw: str) -> int:
    tokens = raw.replace("\n", " ").replace("-", " ").split(" ") if raw.lower().replace("-", " ").split() and set(raw.lower().replace("-", " ").split()) <= NUMBER_WORDS else raw.replace("\n", " ").split(" ")
    if set(t.lower() for t in tokens if t) <= NUMBER_WORDS:
        return 0  # a number written in words counts as a number
    return len([t for t in tokens if t and not all(c.isdigit() or c in ":.,£$%" for c in t)])


def check_sets(sets, source_text, label, expect_total):
    ids = set()
    numbers = []
    letter_counts = Counter()
    tfng_counts = Counter()
    longest_hits = 0
    mcq_total = 0
    for s in sets:
        text = source_text(s)
        norm_text = normalize(text)
        if not s.get("groups"):
            err(f"{label} {s['id']}: no question groups")
        for g in s.get("groups", []):
            style = g.get("style")
            if style not in ("choice", "select", "text"):
                err(f"{label} {s['id']}: bad style {style}")
                continue
            for key in ("kind", "instructions", "questions"):
                if key not in g:
                    err(f"{label} {s['id']}: group missing {key}")
            shared = g.get("sharedOptions")
            for q in g["questions"]:
                qid = q["id"]
                if qid in ids:
                    err(f"duplicate id {qid}")
                ids.add(qid)
                numbers.append(q["number"])
                answers = q.get("answers") or []
                if not answers:
                    err(f"{qid}: no answers")
                if not q.get("explanation"):
                    err(f"{qid}: no explanation")
                ev = q.get("evidence")
                if ev and ev not in text:
                    err(f"{qid}: evidence not found word for word: {ev!r}")
                if style in ("choice", "select"):
                    opts = q.get("options") or shared
                    if style == "select" and not shared:
                        err(f"{qid}: select group needs sharedOptions")
                    if not opts:
                        err(f"{qid}: no options")
                        continue
                    keys = [o["key"] for o in opts]
                    if len(set(keys)) != len(keys):
                        err(f"{qid}: duplicate option keys")
                    for a in answers:
                        if a not in keys:
                            err(f"{qid}: answer {a!r} is not an option key {keys}")
                    if q.get("options"):  # lettered multiple choice
                        mcq_total += 1
                        letter_counts[answers[0]] += 1
                        lengths = {o["key"]: len(o["text"]) for o in opts}
                        longest = max(lengths.values())
                        if lengths[answers[0]] == longest and list(lengths.values()).count(longest) == 1:
                            longest_hits += 1
                    elif set(keys) <= {"TRUE", "FALSE", "NOT GIVEN", "YES", "NO"}:
                        tfng_counts[answers[0]] += 1
                else:
                    limit = g.get("wordLimit")
                    for a in answers:
                        if not normalize(a):
                            err(f"{qid}: answer {a!r} is empty after normalising")
                        if limit and counted_words(a) > limit:
                            err(f"{qid}: answer {a!r} breaks the word limit {limit}")
                    digits_text = re.sub(r"\D", "", text)
                    def found(a):
                        n = normalize(a)
                        if n and n in norm_text:
                            return True
                        d = re.sub(r"\D", "", a)
                        return len(d) >= 6 and d == re.sub(r"\D", "", a.replace(" ", "")) and d in digits_text
                    if not any(found(a) for a in answers):
                        err(f"{qid}: none of the answers {answers} appear in the source text")
                    if "______" not in q["prompt"]:
                        warn(f"{qid}: typed question has no ______ gap")
    nums = sorted(numbers)
    if expect_total and nums != list(range(1, expect_total + 1)):
        err(f"{label}: question numbers are not 1-{expect_total}: {nums}")
    print(f"{label}: {len(sets)} sets, {len(numbers)} questions")
    if mcq_total:
        print(f"  multiple choice answers: {dict(sorted(letter_counts.items()))}; correct option is the single longest in {longest_hits}/{mcq_total}")
        if longest_hits * 3 > mcq_total:
            err(f"{label}: correct option is the longest too often ({longest_hits}/{mcq_total})")
    if tfng_counts:
        print(f"  T/F/NG and Y/N/NG answers: {dict(tfng_counts)}")


def passage_text(p):
    return "\n\n".join(x["text"] for x in p["paragraphs"])


def script_text(p):
    return "\n".join(line["text"] for line in p["lines"])


MAP_KINDS = {"floor", "room", "desk", "entrance", "grass", "path", "water", "trees", "field", "road", "building", "paved"}


def check_map(m, where):
    if not m.get("summary"):
        err(f"{where}: map needs a spoken summary for VoiceOver")
    for s in m["shapes"]:
        if s["kind"] not in MAP_KINDS:
            err(f"{where}: unknown map shape {s['kind']}")
        if s["x"] < 0 or s["y"] < 0 or s["x"] + s["w"] > 100 or s["y"] + s["h"] > m["height"]:
            err(f"{where}: shape {s} is outside the map")


reading = load("reading.json")
listening = load("listening.json")
writing = load("writing.json")
speaking = load("speaking.json")
vocab = load("vocab.json")

if reading is not None:
    for p in reading:
        for k in ("id", "title", "topic", "minutes", "paragraphs", "groups"):
            if k not in p:
                err(f"reading passage missing {k}")
    for t in sorted({p["test"] for p in reading}):
        check_sets([p for p in reading if p["test"] == t], passage_text, f"Reading test {t}", 40)
    for p in reading:
        words = sum(len(x["text"].split()) for x in p["paragraphs"])
        print(f"  {p['id']} '{p['title']}': {words} words")

if listening is not None:
    for part in listening:
        for line in part["lines"]:
            if line["voice"] not in {"narrator", "gb-f", "gb-m", "gb-m2", "gb-f2", "au-f", "au-m", "us-f", "us-m", "ie-f", "ie-m", "za-f", "in-m", "in-f"}:
                err(f"{part['id']}: unknown voice {line['voice']}")
    for t in sorted({p["test"] for p in listening}):
        group = [p for p in listening if p["test"] == t]
        check_sets(group, script_text, f"Listening test {t}", 40)
        if sorted(p["part"] for p in group) != [1, 2, 3, 4]:
            err(f"listening test {t} does not have parts 1-4")
        for p in group:
            print(f"  {p['id']} '{p['title']}': {len(script_text(p).split())} words")

if writing is not None:
    ids = Counter(t["id"] for t in writing)
    for i, n in ids.items():
        if n > 1:
            err(f"writing: duplicate id {i}")
    for t in writing:
        if t["task"] not in (1, 2):
            err(f"{t['id']}: task must be 1 or 2")
        c = t.get("chart")
        if t["task"] == 1 and not (c or t.get("process") or t.get("maps")):
            err(f"{t['id']}: Task 1 needs a chart, process or maps")
        for m in t.get("maps") or []:
            check_map(m, t["id"])
        if not t.get("model"):
            err(f"{t['id']}: no model answer")
        if c:
            if c["type"] not in ("bar", "line", "pie", "table"):
                err(f"{t['id']}: chart type {c['type']}")
            for s in c["series"]:
                if len(s["values"]) != len(c["categories"]):
                    err(f"{t['id']}: series {s['name']} has {len(s['values'])} values for {len(c['categories'])} categories")
                if c["type"] == "pie" and abs(sum(s["values"]) - 100) > 0.5:
                    err(f"{t['id']}: pie {s['name']} adds up to {sum(s['values'])}")
        if t.get("model"):
            n = len(t["model"].split())
            need = 150 if t["task"] == 1 else 250
            if n < need:
                err(f"{t['id']}: model answer has {n} words (< {need})")
            print(f"  writing model {t['id']}: {n} words")
    print(f"Writing: {sum(1 for t in writing if t['task'] == 1)} Task 1, {sum(1 for t in writing if t['task'] == 2)} Task 2")

if speaking is not None:
    for t in speaking["part1"]:
        if not t["id"].startswith("p1-"):
            err(f"speaking {t['id']}: Part 1 ids must start with p1-")
    for c in speaking["part2"]:
        if not c["id"].startswith("p2-"):
            err(f"speaking {c['id']}: Part 2 ids must start with p2-")
        if len(c["bullets"]) < 3 or not c["discussion"]:
            err(f"speaking {c['id']}: needs 3 bullets and discussion questions")
    print(f"Speaking: {len(speaking['part1'])} Part 1 topics, {len(speaking['part2'])} cue cards")

if vocab is not None:
    seen = Counter(v["word"].lower() for v in vocab)
    for w, n in seen.items():
        if n > 1:
            err(f"vocab: duplicate word {w}")
    for v in vocab:
        for k in ("word", "pos", "definition", "arabic", "example", "topic"):
            if not v.get(k):
                err(f"vocab {v.get('word')}: missing {k}")
    print(f"Vocabulary: {len(vocab)} words")

for part in listening or []:
    for g in part["groups"]:
        if g.get("map"):
            check_map(g["map"], part["id"])
            if {k["key"] for k in g["map"]["markers"]} != {o["key"] for o in g["sharedOptions"]}:
                err(f"{part['id']}: map letters and options differ")

placement = load("placement.json")
if placement is not None:
    check_sets([placement["listening"]], script_text, "Placement listening", 5)
    check_sets([placement["reading"]], passage_text, "Placement reading", 5)

quotes = load("quotes.json")
if quotes is not None:
    for a, b in zip(quotes, quotes[1:]):
        if a["lang"] == b["lang"]:
            err("quotes: Arabic and English should take turns")
    print(f"Quotes: {len(quotes)} days")

LIMITS = {"listening tests": (len({p["test"] for p in listening or []}), 3), "reading passages": (len(reading or []), 3), "writing prompts": (len(writing or []), 10),
          "speaking sets": (len(speaking["part1"]) + len(speaking["part2"]) if speaking else 0, 30), "words": (len(vocab or []), 200)}
for name, (have, need) in LIMITS.items():
    if have < need:
        err(f"only {have} {name}, need {need}")

for w in warnings:
    print("warning:", w)
if errors:
    print(f"\n{len(errors)} error(s):")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print("\nContent OK")
