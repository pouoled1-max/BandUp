#!/usr/bin/env python3
"""Compiles tools/content_src/* into BandUp/Resources/Content/*.json.

Easy-to-edit text sources in, app-ready JSON out. Safe to run again: items are replaced by id.
Run tools/validate_content.py afterwards.
"""
import json
import re
import sys
from pathlib import Path

SRC = Path(__file__).resolve().parent / "content_src"
OUT = Path(__file__).resolve().parent.parent / "BandUp" / "Resources" / "Content"
sys.path.insert(0, str(SRC))
import writing_extra  # noqa: E402

TFNG = [{"key": k, "text": k} for k in ("TRUE", "FALSE", "NOT GIVEN")]
YNNG = [{"key": k, "text": k} for k in ("YES", "NO", "NOT GIVEN")]
LISTENING_TOPICS = {"l1": "Daily life", "l2": "Environment", "l3": "Education", "l4": "Environment"}


def load(name):
    return json.loads((OUT / name).read_text(encoding="utf-8"))


def save(name, data):
    (OUT / name).write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def merge(existing, new, key="id"):
    ids = {x[key] for x in new}
    return [x for x in existing if x[key] not in ids] + new


def parse(path):
    """Returns the sets in a source file, in order. Question numbers are per set until renumber()."""
    sets, cur, group, q = [], None, None, None
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("@part "):
            i, test, part, title, topic, context = [x.strip() for x in line[6:].split("|")]
            cur = {"id": i, "test": int(test), "part": int(part), "title": title, "topic": topic, "context": context, "lines": [], "groups": []}
            sets.append(cur); group = None
        elif line.startswith("@passage "):
            i, test, title, subtitle, topic = [x.strip() for x in line[9:].split("|")]
            cur = {"id": i, "test": int(test), "title": title, "subtitle": subtitle or None, "topic": topic, "minutes": 20, "paragraphs": [], "groups": []}
            sets.append(cur); group = None
        elif line.startswith("@group "):
            kind, style, limit, instructions = [x.strip() for x in line[7:].split("|", 3)]
            group = {"kind": kind, "style": style, "instructions": instructions, "wordLimit": int(limit) if limit else None,
                     "sharedOptions": None, "map": None, "questions": []}
            cur["groups"].append(group)
        elif line == "@tfng":
            group["sharedOptions"] = TFNG
        elif line == "@ynng":
            group["sharedOptions"] = YNNG
        elif line.startswith("@opts "):
            group["sharedOptions"] = [dict(zip(("key", "text"), o.split("=", 1))) for o in line[6:].split(";")]
        elif line.startswith("@map "):
            group["map"] = writing_extra.MAPS[line[5:].strip()]
        elif group is None and "lines" in cur:
            m = re.match(r"^N(\d+): (.*)$", line)
            if m:
                cur["lines"].append({"speaker": None, "voice": "narrator", "text": m[2], "pause": float(m[1])})
            else:
                m = re.match(r"^(\S+) ([^:]+): (.*)$", line)
                cur["lines"].append({"speaker": m[2], "voice": m[1], "text": m[3], "pause": None})
        elif group is None:
            m = re.match(r"^([A-H]) \| (.*)$", line)
            cur["paragraphs"].append({"label": m[1] if m else None, "text": m[2] if m else line})
        elif re.match(r"^[A-D]\) ", line):
            q["options"] = (q["options"] or []) + [{"key": line[0], "text": line[3:]}]
        else:
            f = [x.strip() for x in line.split(" | ")]
            if len(f) != 5:
                sys.exit(f"{path.name}: expected 5 fields: {line}")
            q = {"id": f"{cur['id']}-q{f[0]}", "number": int(f[0]), "prompt": f[1], "options": None,
                 "answers": [a.strip() for a in f[2].split(" / ")], "explanation": f[3], "evidence": f[4]}
            group["questions"].append(q)
    return sets


def renumber(passages):
    offset = 0
    for p in passages:
        qs = [q for g in p["groups"] for q in g["questions"]]
        for q in qs:
            q["number"] += offset
        offset += len(qs)


# Listening
listening = load("listening.json")
for part in listening:
    part.setdefault("test", 1)
    part.setdefault("topic", LISTENING_TOPICS.get(part["id"], "General"))
listening = merge(listening, parse(SRC / "listening_t2.txt") + parse(SRC / "listening_t3.txt"))
save("listening.json", sorted(listening, key=lambda p: (p["test"], p["part"])))

# Reading
reading = load("reading.json")
for p in reading:
    p.setdefault("test", 1)
second = parse(SRC / "reading_t2.txt")
renumber(second)
save("reading.json", merge(reading, second))

# Writing
writing = load("writing.json")
for t in writing:
    if t["id"] in writing_extra.MODELS:
        t["model"] = writing_extra.MODELS[t["id"]]
extra = []
for t in writing_extra.TASKS:
    t = dict(t)
    if "maps" in t:
        t["maps"] = [writing_extra.MAPS[m] for m in t["maps"]]
    extra.append(t)
save("writing.json", merge(writing, extra))

# Speaking
speaking = load("speaking.json")
p1, p2 = [], []
for line in (SRC / "speaking_extra.txt").read_text(encoding="utf-8").splitlines():
    if not line.strip():
        continue
    head, *rest = [x.strip() for x in line.split(" | ")]
    kind, slug = head.split(" ")
    if kind == "P1":
        p1.append({"id": f"p1-{slug}", "topic": rest[0], "questions": [q.strip() for q in rest[1].split(" ; ")]})
    else:
        p2.append({"id": f"p2-{slug}", "topic": rest[0], "prompt": rest[1], "bullets": [b.strip() for b in rest[2].split(" ; ")],
                   "closing": rest[3], "discussion": [d.strip() for d in rest[4].split(" ; ")]})
save("speaking.json", {"part1": merge(speaking["part1"], p1), "part2": merge(speaking["part2"], p2)})

# Words
words = []
for line in (SRC / "vocab_extra.txt").read_text(encoding="utf-8").splitlines():
    if line.strip():
        words.append(dict(zip(("word", "pos", "definition", "arabic", "example", "topic"), [x.strip() for x in line.split("|")])))
save("vocab.json", merge(load("vocab.json"), words, key="word"))

# Quotes: Arabic and English take turns
quotes = [dict(zip(("lang", "text", "author"), l.split("|"))) for l in (SRC / "quotes.txt").read_text(encoding="utf-8").splitlines() if l.strip()]
ar, en = [q for q in quotes if q["lang"] == "ar"], [q for q in quotes if q["lang"] == "en"]
turns = []
for i in range(max(len(ar), len(en))):
    turns += [ar[i % len(ar)], en[i % len(en)]]
save("quotes.json", turns)

# Placement check
save("placement.json", {
    "listening": parse(SRC / "placement.txt")[0],
    "reading": parse(SRC / "placement_reading.txt")[0],
    "writingPrompt": "Some people prefer to study in the morning, while others work better at night. Which do you prefer, and why? Give at least two reasons.",
    "writingMinWords": 80,
    "writingMinutes": 8,
    "speakingPrompt": "Describe a subject you enjoy studying. Say what it is, how you became interested in it, and why it matters to you.",
    "speakingSeconds": 60,
})
print("content built")
