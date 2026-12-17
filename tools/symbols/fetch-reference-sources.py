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

"""Downloads the reference apps' source code, for reading on the build host.

  fetch-reference-sources.py --dest DIR [--manifest reference-sources.tsv]
                             [--only APP ...]

Each line of the manifest (see its header) becomes DIR/apps/<app>-<version>
(":" in an app's name becomes "-"): a GitHub repository at the pinned
commit (its archive kept in DIR/downloads, so a second run downloads
nothing), a Subversion tag read over HTTP, or a link to a directory the
build host already has. The unpacked tree's hash is checked against the
manifest's (printed when the manifest has "-"); a tree that differs fails
the run. Archives are unpacked without trusting them (tarfile's data
filter: no absolute paths, no "..", no links out of the tree). The
license file at the tree's top is printed next to the manifest's
license, for a person to compare. Nothing here builds or runs the code.

Exit status: 0 when every source is in place and matches, 1 otherwise.
"""

import argparse
import hashlib
import html.parser
import os
import shutil
import sys
import tarfile
import urllib.parse
import urllib.request

AGENT = {"User-Agent": "fetch-reference-sources"}


def read_manifest(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            if not line.strip() or line.startswith("#"):
                continue
            fields = line.rstrip("\n").split("\t")
            if len(fields) != 8:
                raise SystemExit(f"{path}: not 8 columns: {line.strip()}")
            app, version, kind, source, ref, pin, tree, license_ = fields
            rows.append(dict(app=app, version=version, kind=kind, source=source,
                             ref=ref, pin=pin, tree=tree, license=license_))
    return rows


def tree_hash(top):
    lines = []
    for root, dirs, files in os.walk(top):
        dirs.sort()
        for name in sorted(files):
            path = os.path.join(root, name)
            rel = os.path.relpath(path, top)
            if os.path.islink(path):
                lines.append(f"link -> {os.readlink(path)}  {rel}")
                continue
            digest = hashlib.sha256()
            with open(path, "rb") as f:
                for block in iter(lambda: f.read(1 << 20), b""):
                    digest.update(block)
            lines.append(f"{digest.hexdigest()}  {rel}")
        for name in dirs:
            path = os.path.join(root, name)
            if os.path.islink(path):
                lines.append(f"link -> {os.readlink(path)}  {os.path.relpath(path, top)}")
    lines.sort()
    return hashlib.sha256("\n".join(lines).encode()).hexdigest()


def download(url, path):
    if os.path.exists(path):
        return
    tmp = path + ".part"
    request = urllib.request.Request(url, headers=AGENT)
    with urllib.request.urlopen(request, timeout=300) as response, open(tmp, "wb") as out:
        shutil.copyfileobj(response, out, 1 << 20)
    os.replace(tmp, path)


def unpack_github(row, dest, target):
    archive = os.path.join(dest, "downloads", f"{row['source'].replace('/', '-')}-{row['pin']}.tar.gz")
    url = f"https://codeload.github.com/{row['source']}/tar.gz/{row['pin']}"
    download(url, archive)
    staging = target + ".unpack"
    shutil.rmtree(staging, ignore_errors=True)
    os.makedirs(staging)
    with tarfile.open(archive) as tar:
        tar.extractall(staging, filter="data")
    tops = os.listdir(staging)
    if len(tops) != 1:
        raise RuntimeError(f"{archive}: {len(tops)} top directories")
    os.replace(os.path.join(staging, tops[0]), target)
    os.rmdir(staging)


class Links(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = []

    def handle_starttag(self, tag, attrs):
        if tag == "a":
            href = dict(attrs).get("href")
            if href:
                self.links.append(href)


def unpack_svn(row, target):
    """A Subversion directory over HTTP: its index pages, recursively."""
    base = row["source"]
    staging = target + ".unpack"
    shutil.rmtree(staging, ignore_errors=True)
    pending = [""]
    while pending:
        rel = pending.pop()
        request = urllib.request.Request(urllib.parse.urljoin(base, rel), headers=AGENT)
        with urllib.request.urlopen(request, timeout=300) as response:
            page = response.read().decode("utf-8", "replace")
        parser = Links()
        parser.feed(page)
        os.makedirs(os.path.join(staging, urllib.parse.unquote(rel)), exist_ok=True)
        for href in parser.links:
            if href.startswith(("/", "..", "http:", "https:", "?", "#")) or ":" in href.split("/")[0]:
                continue
            child = rel + href
            if ".." in urllib.parse.unquote(child).split("/"):
                continue
            if href.endswith("/"):
                pending.append(child)
            else:
                path = os.path.join(staging, urllib.parse.unquote(child))
                download(urllib.parse.urljoin(base, child), path)
    os.replace(staging, target)


def license_of(target):
    """The license files at the tree's top, each with its first words."""
    found = []
    for name in sorted(os.listdir(target)):
        if name.upper().startswith(("LICENSE", "LICENCE", "COPYING")) and os.path.isfile(os.path.join(target, name)):
            with open(os.path.join(target, name), encoding="utf-8", errors="replace") as f:
                first = " ".join(f.read(400).split())[:70]
            found.append(f"{name}: {first}")
    return " | ".join(found) if found else "no license file at the top"


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--dest", required=True)
    parser.add_argument("--manifest", default=os.path.join(here, "reference-sources.tsv"))
    parser.add_argument("--only", nargs="*")
    args = parser.parse_args()
    os.makedirs(os.path.join(args.dest, "downloads"), exist_ok=True)
    os.makedirs(os.path.join(args.dest, "apps"), exist_ok=True)
    failed = 0
    for row in read_manifest(args.manifest):
        if args.only and row["app"] not in args.only and row["app"].split(":")[0] not in args.only:
            continue
        name = f"{row['app'].replace(':', '-')}-{row['version']}"
        target = os.path.join(args.dest, "apps", name)
        try:
            if row["kind"] == "local":
                if not os.path.isdir(row["source"]):
                    raise RuntimeError(f"{row['source']} is not there")
                if not os.path.lexists(target):
                    os.symlink(row["source"], target)
                tree = "local"
            else:
                if not os.path.isdir(target):
                    if row["kind"] == "github":
                        unpack_github(row, args.dest, target)
                    elif row["kind"] == "svn":
                        unpack_svn(row, target)
                    else:
                        raise RuntimeError(f"unknown kind {row['kind']}")
                tree = tree_hash(target)
                if row["tree"] not in ("-", tree):
                    raise RuntimeError(f"tree {tree} is not the manifest's {row['tree']}")
            print(f"{name}\t{row['ref']}\ttree {tree}\t{row['license']}\t{license_of(target)}")
        except Exception as error:  # one source's failure does not stop the others
            failed += 1
            print(f"{name}\tFAILED: {error}", file=sys.stderr)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
