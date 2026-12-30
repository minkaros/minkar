#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Warns when the progress data is older than the latest version.

  status-age.py [TOP]

Compares the date of Docs/progress/status.toml ("updated") with the newest
version's tag that the checkout contains (vX.Y.Z). A version's closing
commit brings that file up to date (Docs/Releases/Publishing.md); if it did
not, this says so. It only warns: it always ends with 0. Part of T0
(Docs/CONTRIBUTING.md).
"""
import os
import re
import subprocess
import sys


def newest_tag(top):
    """(tag, YYYY-MM-DD) of the newest version HEAD contains, or None."""
    out = subprocess.run(['git', '-C', top, 'tag', '--merged', 'HEAD', '--list', 'v*',
                          '--format=%(refname:short) %(creatordate:short)'],
                         capture_output=True, text=True, check=True).stdout
    tags = [line.split() for line in out.splitlines()]
    tags = [(tuple(map(int, t[1:].split('.'))), t, d) for t, d in tags if re.fullmatch(r'v\d+\.\d+\.\d+', t)]
    return max(tags)[1:] if tags else None


def warning(updated, tag, date):
    """What to say, or None. The dates are ISO's, so they compare as text."""
    if updated >= date:
        return None
    return ('status-age: Docs/progress/status.toml is of %s, before %s (%s): bring it up to date '
            'and run "bmake progress"' % (updated, tag, date))


def main():
    top = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    try:
        with open(os.path.join(top, 'Docs/progress/status.toml'), encoding='utf-8') as f:
            updated = re.search(r'^updated\s*=\s*"(\d{4}-\d\d-\d\d)"', f.read(), re.M).group(1)
        tag = newest_tag(top)
    except (OSError, AttributeError, subprocess.CalledProcessError) as e:
        print('status-age: not checked: %s' % e)
        return
    if tag is None:
        print('status-age: not checked: no version tag in this clone')
        return
    print(warning(updated, *tag) or 'status-age: status.toml (%s) is not older than %s (%s)' % (updated, *tag))


if __name__ == '__main__':
    main()
