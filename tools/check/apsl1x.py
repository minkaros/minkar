#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Checks that no file under the Apple Public Source License 1.x is added.

  apsl1x.py [--repo R] [--list FILE] [--origins FILE] [--update] [--why]

Versions 1.0, 1.1 and 1.2 of the APSL are not free licenses in the FSF's
view (version 2.0 is). Minkar is replacing the files it still has under
them (Docs/Licensing.md); their list is tools/check/apsl1x-allowed.txt,
and it may only shrink. This reads every file git tracks and exits 1 if a
file under the APSL 1.x is missing from the list (a new one), or if the
list names a file that is gone or no longer under it (take it off the
list: --update rewrites the list from the tree, for that).

A file is under the APSL 1.x in one of two ways:

- by its own header, or, for a component's APPLE_LICENSE, by its text
  ("path<TAB>APSL-1.x" in the list);
- by inheritance: a file with no license statement of its own takes,
  to be distributed, the license of the repository it comes from
  (Docs/Licensing.md). Its license is the one the nearest APPLE_LICENSE
  above it was published with, and the files that came from a release
  whose APPLE_LICENSE is elsewhere (notifyd's, which is Libnotify's) are
  given by tools/check/apsl1x-origins.txt (a directory or a single
  file), which also pins the published version, so that replacing the
  text next to the files does not change their license
  ("path<TAB>APSL-1.x<TAB>inherited" in the list). The files of such a
  directory that did not come from the release (a build file of
  Minkar's) are named there too, with the reason.

A license text under the APSL 1.x may change only once no file inherits
from it: the check fails while one does.
"""

import argparse
import os
import re
import subprocess
import sys

HEAD = 16384
VERSIONS = (
    # A file's header naming the license and a 1.x version.
    re.compile(r'Apple Public Source License,?\s*(?:\(the\s*.License.\)\s*)?'
               r'(?:Version|Ver\.?|v)\s*(1\.[012])\b', re.I),
    # Apple's header template, its version a few lines on.
    re.compile(r'@APPLE_LICENSE_HEADER_START@.{0,700}?Version\s+(1\.[012])\b',
               re.S),
    # The license's own text (a component's APPLE_LICENSE).
    re.compile(r'APPLE PUBLIC SOURCE LICENSE\s*\n\s*Version\s+(1\.[012])\b'),
)
# Any license statement: a file with none of these in its first HEAD
# bytes has no license of its own. A copyright line alone is not one.
LICENSED = re.compile(
    r'SPDX-License-Identifier|APPLE_LICENSE_HEADER_START|Public Source License'
    r'|Redistribution and use|Permission is hereby granted|Permission to use, copy'
    r'|General Public License|Apache License|Mozilla Public|Common Development and'
    r' Distribution|public domain|MIT License|ISC License|Licensed under'
    r'|under the terms of|BSD-[234]-Clause|This file is distributed under'
    r'|licen[cs]ed? (?:to|under)', re.I)
TEXTS = ('APPLE_LICENSE',)
OTHER_TEXTS = ('LICENSE', 'LICENCE', 'COPYING')
# A license text stops the walk up only if it is the directory's own:
# LICENSE, LICENCE or COPYING, bare or as a document (.txt, .md, .rst).
# A text with any other suffix (LICENSE.unicode, LICENSE-docs, COPYING.GPLv2)
# licenses particular files beside it, so the files without a header of
# their own still inherit from the nearest root above.
WHOLE_DIRECTORY = re.compile(r'(LICENSE|LICENCE|COPYING)(\.(txt|md|rst))?$',
                             re.IGNORECASE)


def whole_directory_text(base):
    return bool(WHOLE_DIRECTORY.match(base))


def read_head(path):
    try:
        with open(path, 'rb') as f:
            return f.read(HEAD)
    except OSError:
        return None


def own_version(data):
    """The APSL 1.x version a file's own header or text names, or None."""
    if data is None or b'\0' in data:
        return None
    text = data.decode('latin-1')
    for rx in VERSIONS:
        m = rx.search(text)
        if m:
            return 'APSL-' + m.group(1)
    return None


def has_license(data):
    if data is None or b'\0' in data:
        return False
    return bool(LICENSED.search(data.decode('latin-1')))


def read_origins(path):
    """roots: dir -> (version, release); own: path -> reason."""
    roots, own = {}, {}
    if not os.path.exists(path):
        return roots, own
    for n, line in enumerate(open(path, encoding='utf-8'), 1):
        line = line.rstrip('\n')
        if not line or line.startswith('#'):
            continue
        f = line.split('\t')
        if f[0] == 'root' and len(f) == 4:
            roots[f[1].rstrip('/')] = (f[2], f[3])
        elif f[0] == 'own' and len(f) == 3:
            own[f[1]] = f[2]
        else:
            raise SystemExit('%s:%d: bad line' % (path, n))
    return roots, own


def tracked(repo):
    out = subprocess.run(['git', '-c', 'safe.directory=*', '-C', repo,
                          'ls-files', '-z'], check=True,
                         capture_output=True).stdout.split(b'\0')
    for name in out:
        if name:
            yield name.decode('utf-8', 'surrogateescape')


def scan(repo, roots, own):
    """found: path -> (version, how); deps: root dir -> inheriting files;
    errors: problems with the origins file."""
    files = []
    for rel in tracked(repo):
        path = os.path.join(repo, rel)
        if os.path.islink(path) or not os.path.isfile(path):
            continue
        files.append(rel)

    # Every APPLE_LICENSE is a root: its published version is the
    # origins file's if it names its directory, else its text's.
    texts = {}
    for rel in files:
        if os.path.basename(rel) in TEXTS:
            texts[os.path.dirname(rel)] = rel
    allroots = {}
    for d, rel in texts.items():
        v = own_version(read_head(os.path.join(repo, rel)))
        allroots[d] = (v, None)
    for d, (v, release) in roots.items():
        allroots[d] = (v, release)
    others = set(os.path.dirname(rel) for rel in files
                 if whole_directory_text(os.path.basename(rel)))

    def root_of(rel):
        if rel in allroots:  # a single file whose release is elsewhere
            return rel
        d = os.path.dirname(rel)
        while True:
            if d in allroots:
                return d
            if d in others or not d:
                return None
            d = os.path.dirname(d)

    found, deps, errors = {}, {}, []
    for rel in files:
        data = read_head(os.path.join(repo, rel))
        v = own_version(data)
        if v:
            found[rel] = (v, 'header')
            continue
        base = os.path.basename(rel)
        if base in TEXTS or base.startswith(OTHER_TEXTS):
            continue
        if rel in own:
            if has_license(data):
                errors.append('%s: has a license of its own; take it off '
                              'the origins file' % rel)
            continue
        if has_license(data):
            continue
        r = root_of(rel)
        if r is None:
            continue
        rv = allroots[r][0]
        if rv:
            found[rel] = (rv, 'inherited')
            deps.setdefault(r, []).append(rel)
    for rel in own:
        if rel not in files:
            errors.append('%s: in the origins file, not in the tree' % rel)

    # A pinned root whose text no longer says what it was published as,
    # while files inherit from it.
    for d, (v, release) in roots.items():
        rel = texts.get(d)
        if rel and deps.get(d):
            now = own_version(read_head(os.path.join(repo, rel)))
            if now != v:
                errors.append('%s: %d files inherit the %s it was published '
                              'with (%s), but the text is %s: put the text '
                              'back' % (rel, len(deps[d]), v, release,
                                        now or 'not the APSL 1.x'))
    return found, deps, errors


def read_list(path):
    allowed = {}
    if os.path.exists(path):
        for line in open(path, encoding='utf-8'):
            line = line.rstrip('\n')
            if not line or line.startswith('#'):
                continue
            f = line.split('\t')
            allowed[f[0]] = (f[1], f[2] if len(f) > 2 else 'header')
    return allowed


def write_list(path, found):
    with open(path, 'w', encoding='utf-8') as f:
        f.write('# Files still under the APSL 1.x, to be replaced '
                '(Docs/Licensing.md).\n# Generated by tools/check/apsl1x.py '
                '--update; this list may only shrink.\n# A third column '
                '"inherited": no license of its own, the published\n# license '
                'of its repository (tools/check/apsl1x-origins.txt).\n')
        for rel in sorted(found):
            v, how = found[rel]
            if how == 'inherited':
                f.write('%s\t%s\tinherited\n' % (rel, v))
            else:
                f.write('%s\t%s\n' % (rel, v))


def main(argv=None):
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument('--repo', default=os.path.dirname(os.path.dirname(here)))
    ap.add_argument('--list', default=os.path.join(here, 'apsl1x-allowed.txt'))
    ap.add_argument('--origins',
                    default=os.path.join(here, 'apsl1x-origins.txt'))
    ap.add_argument('--update', action='store_true')
    ap.add_argument('--why', action='store_true',
                    help='print, per license text, the files that inherit it')
    args = ap.parse_args(argv)

    roots, own = read_origins(args.origins)
    found, deps, errors = scan(args.repo, roots, own)
    for e in errors:
        print(e)
    if args.why:
        for d in sorted(deps):
            n = len(deps[d])
            print('%s: %d file%s inherit%s its license'
                  % (d, n, '' if n == 1 else 's', 's' if n == 1 else ''))
    if errors:
        return 1

    if args.update:
        old = read_list(args.list)
        new = sorted(set(found) - set(old))
        if old and new:
            for rel in new:
                print('new file under the APSL 1.x, not listed: %s' % rel)
            print('apsl1x: --update only takes files off the list')
            return 1
        write_list(args.list, found)
        print('apsl1x: %d files listed' % len(found))
        return 0

    allowed = read_list(args.list)
    bad = 0
    for rel in sorted(found):
        v, how = found[rel]
        if rel not in allowed:
            print('%s: under the %s (%s), which Minkar is replacing: use '
                  'other code (Docs/Licensing.md)' % (rel, v, how))
            bad = 1
        elif allowed[rel] != found[rel]:
            print('%s: listed as %s, is %s' % (rel, ' '.join(allowed[rel]),
                                               ' '.join(found[rel])))
            bad = 1
    for rel in sorted(set(allowed) - set(found)):
        print('%s: no longer under the APSL 1.x: take it off %s '
              '(apsl1x.py --update)' % (rel, os.path.relpath(args.list, args.repo)))
        bad = 1
    if not bad:
        h = sum(1 for v, how in found.values() if how == 'header')
        print('apsl1x: %d files still under the APSL 1.x (%d by their own '
              'header or text, %d inherited), none new'
              % (len(found), h, len(found) - h))
    return bad


if __name__ == '__main__':
    sys.exit(main())
