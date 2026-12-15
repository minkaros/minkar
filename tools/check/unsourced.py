#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""The count of interface values without a source (Docs/Licensing.md,
"Interface values without a source"), from the tree, never by hand.

Three kinds of mark, each a token in the code next to the value:

  MINKAR-INTERFACE-UNSOURCED-WAITING  waiting: nothing designated reads
      it today; reopened when an app, a tool or a script asks for it.
  MINKAR-INTERFACE-UNSOURCED          open: waits for a source, or for a
      designated app that fails on it.
  MINKAR-OWN-INTERFACE                Minkar's own: nothing outside the
      tree reads it (the note next to it says who does); not counted as
      without a source.

The total, the three subtotals and, for the open ones, the number of
distinct values (a header installed in several places carries the same
marks in each copy: copies with the same file name and the same marked
text count once). Only tracked files, without Docs and
Libraries/_PROVENANCE, which only name the marks.

  unsourced.py [--top DIR] ...  DIR: the tree (default: this one)
  unsourced.py            print the counts
  unsourced.py --update   write them into the docs' generated lines
  unsourced.py --check    exit 1 if a doc's generated line is stale
"""
import os
import re
import subprocess
import sys

TOP = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TOKEN = re.compile(r"MINKAR-(?:INTERFACE-UNSOURCED(?:-WAITING)?|OWN-INTERFACE)(?![\w-])")
# A legend that explains the marks ("the value is marked ...") is not one.
LEGEND = re.compile(r"\bmarked\s*$")
SKIP_DIRS = ("Docs/",)
SKIP_FILES = ("Libraries/_PROVENANCE", "tools/check/unsourced.py",
              "tools/check/test_unsourced.py")
DOCS = {
    "Docs/Licensing.md": "en",
    "Docs/ROADMAP.md": "en",
    "Docs/ROADMAP.es.md": "es",
}
BEGIN, END = "<!-- unsourced:count:begin -->", "<!-- unsourced:count:end -->"


def tracked(top):
    out = subprocess.run(["git", "-C", top, "ls-files", "-z"],
                         check=True, capture_output=True).stdout
    for path in out.decode("utf-8", "surrogateescape").split("\0"):
        if not path or path.startswith(SKIP_DIRS) or path in SKIP_FILES:
            continue
        yield path


def marks(top):
    """Yield (path, kind, text): text is the marked line and the next three,
    whitespace and comment leaders folded, to tell copies apart."""
    for path in tracked(top):
        full = os.path.join(top, path)
        if os.path.islink(full) or not os.path.isfile(full):
            continue
        try:
            with open(full, "rb") as f:
                data = f.read()
        except OSError:
            continue
        if b"MINKAR-" not in data:
            continue
        lines = data.decode("utf-8", "replace").splitlines()
        for i, line in enumerate(lines):
            for m in TOKEN.finditer(line):
                token = m.group(0)
                if LEGEND.search(line[:m.start()]):
                    continue
                kind = {"MINKAR-INTERFACE-UNSOURCED-WAITING": "waiting",
                        "MINKAR-INTERFACE-UNSOURCED": "open",
                        "MINKAR-OWN-INTERFACE": "own"}[token]
                text = " ".join(lines[i:i + 4])
                text = re.sub(r"[\s/*#]+", " ", text).strip()
                yield path, kind, text


def count(top):
    c = {"own": 0, "waiting": 0, "open": 0}
    files = {"own": set(), "waiting": set(), "open": set()}
    distinct = set()
    for path, kind, text in marks(top):
        c[kind] += 1
        files[kind].add(path)
        if kind == "open":
            distinct.add((os.path.basename(path), text))
    c["total"] = c["own"] + c["waiting"] + c["open"]
    c["open_distinct"] = len(distinct)
    c["files"] = len(files["own"] | files["waiting"] | files["open"])
    return c


def line(c, lang):
    if lang == "es":
        return (f"{c['total']} marcas en {c['files']} ficheros: {c['own']} propias de Minkar, "
                f"{c['waiting']} en espera y {c['open']} abiertas "
                f"({c['open_distinct']} valores distintos)")
    return (f"{c['total']} marks in {c['files']} files: {c['own']} Minkar's own, "
            f"{c['waiting']} waiting and {c['open']} open "
            f"({c['open_distinct']} distinct values)")


def rewrite(top, c, write):
    stale = []
    for doc, lang in DOCS.items():
        path = os.path.join(top, doc)
        with open(path, encoding="utf-8") as f:
            text = f.read()
        pat = re.compile(re.escape(BEGIN) + ".*?" + re.escape(END), re.S)
        if not pat.search(text):
            raise SystemExit(f"unsourced: {doc} has no {BEGIN} ... {END}")
        new = pat.sub(lambda _: f"{BEGIN}{line(c, lang)}{END}", text)
        if new != text:
            stale.append(doc)
            if write:
                with open(path, "w", encoding="utf-8") as f:
                    f.write(new)
    return stale


def main(argv):
    top = TOP
    if "--top" in argv:
        top = os.path.abspath(argv[argv.index("--top") + 1])
    c = count(top)
    if "--update" in argv:
        for doc in rewrite(top, c, True):
            print(f"unsourced: updated {doc}")
        return 0
    if "--check" in argv:
        stale = rewrite(top, c, False)
        for doc in stale:
            print(f"unsourced: stale count in {doc}", file=sys.stderr)
        return 1 if stale else 0
    print(line(c, "en"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
