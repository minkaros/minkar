#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
#
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Redistribution and use in source and binary forms, with or without
# modification, are permitted provided that the following conditions
# are met:
# 1. Redistributions of source code must retain the above copyright
#    notice, this list of conditions and the following disclaimer.
# 2. Redistributions in binary form must reproduce the above copyright
#    notice, this list of conditions and the following disclaimer in the
#    documentation and/or other materials provided with the distribution.
#
# THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
# ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
# IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
# ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
# FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
# DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
# OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
# HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
# LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
# OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
# SUCH DAMAGE.

"""Where the reference apps' source code uses what Minkar lacks.

  source-usage.py --sources DIR/apps --symbols missing.tsv
                  [--selectors selectors-missing.tsv] --out REPORT_DIR
                  [--per-name N]

For each app, the missing symbols (symbol-inventory.py's missing.tsv: C
functions, variables and Objective-C classes; Swift's mangled names are
left out) and the missing selectors (selector-inventory.py's
selectors-missing.tsv) of that app are looked up in its source code
(fetch-reference-sources.py's trees, "<app>-<version>" and the trees of
the same app, "<app>-<part>-<version>"), in its code files only. A
selector matches its first keyword followed by ":" or "(" (Objective-C or
Swift), and ranks higher when the line has its other keywords too.
Report: source-usage.md (per app and name: up to N places, file:line and
the line) and source-usage.tsv (app, kind, name, library, file, line,
text). Names with no place found are listed too: the binary has them from
a library it carries or from code generated at build time.
"""

import argparse
import collections
import os
import re
import subprocess
import sys

CODE = ("m", "mm", "h", "hh", "hpp", "c", "cc", "cpp", "cxx", "swift", "java",
        "kt", "js", "ts", "py", "rs")


def read_tsv(path):
    with open(path, encoding="utf-8") as f:
        header = f.readline().rstrip("\n").split("\t")
        for line in f:
            yield dict(zip(header, line.rstrip("\n").split("\t")))


def symbol_token(symbol):
    """The name source code uses for a symbol, or None (Swift, C++)."""
    if symbol.startswith("_OBJC_CLASS_$_"):
        return symbol[len("_OBJC_CLASS_$_"):]
    if symbol.startswith(("_OBJC_METACLASS_$_", "_OBJC_IVAR_$_")):
        return None
    if symbol.startswith(("_$s", "$s", "__Z", "_$S")):
        return None
    name = symbol[1:] if symbol.startswith("_") else symbol
    return name if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name) else None


def selector_parts(selector):
    return [p for p in selector.split(":") if p]


def trees_of(sources, app):
    found = []
    for name in sorted(os.listdir(sources)):
        if name == app or name.startswith(app + "-"):
            found.append(os.path.join(sources, name))
    return found


def grep(trees, tokens):
    """file, line number, text of the lines with any of tokens as a word."""
    if not tokens or not trees:
        return
    pattern = "\\b(" + "|".join(re.escape(t) for t in sorted(tokens)) + ")\\b"
    command = ["grep", "-rnIE", "--no-messages", "-e", pattern]
    command += [f"--include=*.{ext}" for ext in CODE]
    command += trees
    with subprocess.Popen(command, stdout=subprocess.PIPE, encoding="utf-8", errors="replace") as process:
        for line in process.stdout:
            path, _, rest = line.partition(":")
            number, _, text = rest.partition(":")
            if number.isdigit():
                yield path, int(number), text.strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--sources", required=True)
    parser.add_argument("--symbols", required=True)
    parser.add_argument("--selectors")
    parser.add_argument("--out", required=True)
    parser.add_argument("--per-name", type=int, default=5)
    args = parser.parse_args()

    wanted = collections.defaultdict(dict)    # app -> name -> (kind, library, token, parts)
    for row in read_tsv(args.symbols):
        token = symbol_token(row["symbol"])
        if token is None:
            continue
        for app in row["apps"].split(","):
            wanted[app.strip()][row["symbol"]] = ("symbol", row["library"], token, [token])
    if args.selectors:
        for row in read_tsv(args.selectors):
            parts = selector_parts(row["selector"])
            if not parts:
                continue
            for app in row["apps"].split(","):
                wanted[app.strip()][row["selector"]] = ("selector", "", parts[0], parts)

    os.makedirs(args.out, exist_ok=True)
    tsv = open(os.path.join(args.out, "source-usage.tsv"), "w", encoding="utf-8")
    md = open(os.path.join(args.out, "source-usage.md"), "w", encoding="utf-8")
    tsv.write("app\tkind\tname\tlibrary\tfile\tline\ttext\n")
    md.write("# Where the reference apps use what Minkar lacks\n")
    for app in sorted(wanted):
        names = wanted[app]
        trees = trees_of(args.sources, app)
        md.write(f"\n## {app}\n\n")
        if not trees:
            md.write("No source tree (fetch-reference-sources.py).\n")
            continue
        by_token = collections.defaultdict(list)
        for name, (kind, library, token, parts) in names.items():
            by_token[token].append(name)
        places = collections.defaultdict(list)
        for path, number, text in grep(trees, by_token.keys()):
            words = set(re.findall(r"[A-Za-z_][A-Za-z0-9_]*", text))
            for token in words & by_token.keys():
                for name in by_token[token]:
                    kind, library, _, parts = names[name]
                    if kind == "selector" and not re.search(r"\b" + re.escape(token) + r"\s*[:(]", text):
                        continue
                    score = sum(1 for p in parts if p in words)
                    places[name].append((-score, path, number, text))
        found = sorted(n for n in names if places[n])
        md.write(f"{len(found)} of {len(names)} names found in "
                 f"{', '.join(os.path.basename(t) for t in trees)}.\n")
        for name in found:
            kind, library, _, _ = names[name]
            md.write(f"\n### `{name}` ({kind}{', ' + library if library else ''})\n\n")
            for score, path, number, text in sorted(places[name])[:args.per_name]:
                rel = os.path.relpath(path, args.sources)
                md.write(f"- `{rel}:{number}`: `{text[:160]}`\n")
                tsv.write(f"{app}\t{kind}\t{name}\t{library}\t{rel}\t{number}\t{text[:300]}\n")
        missing = sorted(n for n in names if not places[n])
        if missing:
            md.write(f"\nNot found in the source ({len(missing)}): " + ", ".join(f"`{n}`" for n in missing[:200]) + "\n")
    tsv.close()
    md.close()
    print(f"source-usage: report in {os.path.join(args.out, 'source-usage.md')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
