#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Host tests for apsl1x.py: python3 -B tools/check/test_apsl1x.py

Each test builds a small git repository with synthetic files (no license
text of the APSL is needed: only the line that names the version)."""

import contextlib
import io
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import apsl1x  # noqa: E402

APSL11 = 'APPLE PUBLIC SOURCE LICENSE\nVersion 1.1 - April 19, 1999\n'
APSL12 = 'APPLE PUBLIC SOURCE LICENSE\nVersion 1.2 - January 4, 2001\n'
APSL20 = 'APPLE PUBLIC SOURCE LICENSE\nVersion 2.0 - August 6, 2003\n'
HDR20 = ('/*\n * @APPLE_LICENSE_' 'HEADER_START@\n * subject to the Apple Public '
         'Source License Version 2.0 (the License).\n */\nint a;\n')
# The headers are split so that this file itself does not read as one under
# the APSL 1.1 to apsl1x.py.
HDR11 = ('/*\n * Portions Copyright (c) 1999 Apple Computer, Inc.  All Rights '
         'Reserved.\n * This file contains Original Code as defined in the '
         'Apple Public Source Lic'
         'ense Version 1.1 (the "License").\n */\n')
BSD2 = '/* SPDX-License-Identifier: BSD-2-Clause */\nint b;\n'
BARE = '/* Copyright (c) 2007 Apple Inc. All rights reserved. */\nint c;\n'


class Apsl1xTest(unittest.TestCase):

    def setUp(self):
        self.repo = tempfile.mkdtemp(prefix='apsl1x-test-')
        subprocess.run(['git', 'init', '-q', self.repo], check=True)
        self.list = os.path.join(self.repo, 'allowed.txt')
        self.origins = os.path.join(self.repo, 'origins.txt')
        self.write('origins.txt', '# none\n')

    def tearDown(self):
        shutil.rmtree(self.repo)

    def write(self, rel, text):
        path = os.path.join(self.repo, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w') as f:
            f.write(text)
        subprocess.run(['git', '-C', self.repo, 'add', rel], check=True)

    def run_tool(self, *extra):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = apsl1x.main(['--repo', self.repo, '--list', self.list,
                              '--origins', self.origins] + list(extra))
        return rc, out.getvalue()

    def found(self):
        roots, own = apsl1x.read_origins(self.origins)
        return apsl1x.scan(self.repo, roots, own)

    def test_header_and_text(self):
        self.write('c/APPLE_LICENSE', APSL11)
        self.write('c/a.c', HDR11)
        self.write('c/b.c', HDR20)
        found, deps, errors = self.found()
        self.assertEqual(found['c/a.c'], ('APSL-1.1', 'header'))
        self.assertEqual(found['c/APPLE_LICENSE'], ('APSL-1.1', 'header'))
        self.assertNotIn('c/b.c', found)
        self.assertEqual(errors, [])

    def test_headerless_inherits_nearest_text(self):
        self.write('c/APPLE_LICENSE', APSL12)
        self.write('c/tests/t.c', BARE)          # copyright, no license
        self.write('c/tests/data.bin', '\0\1\2')  # binary
        self.write('c/own.c', BSD2)
        self.write('d/APPLE_LICENSE', APSL20)
        self.write('d/x.c', BARE)
        found, deps, errors = self.found()
        self.assertEqual(found['c/tests/t.c'], ('APSL-1.2', 'inherited'))
        self.assertEqual(found['c/tests/data.bin'], ('APSL-1.2', 'inherited'))
        self.assertNotIn('c/own.c', found)
        self.assertNotIn('d/x.c', found)
        self.assertEqual(sorted(deps['c']), ['c/tests/data.bin', 'c/tests/t.c'])

    def test_nearer_license_text_wins(self):
        self.write('c/APPLE_LICENSE', APSL11)
        self.write('c/third/LICENSE', 'MIT License\n')
        self.write('c/third/x.c', 'int x;\n')
        found, _, _ = self.found()
        self.assertNotIn('c/third/x.c', found)

    def test_suffixed_text_does_not_stop_the_walk(self):
        self.write('c/APPLE_LICENSE', APSL11)
        self.write('c/data/LICENSE.unicode', 'Unicode License\n')
        self.write('c/data/x.c', 'int x;\n')
        self.write('c/doc/LICENSE.txt', 'MIT License\n')
        self.write('c/doc/y.c', 'int y;\n')
        found, _, _ = self.found()
        self.assertIn('c/data/x.c', found)
        self.assertNotIn('c/doc/y.c', found)

    def test_replaced_text_does_not_free_its_files(self):
        # The case of 2026-12-11: the text next to the files was replaced
        # by the APSL 2.0's while header-less files still inherited it.
        self.write('origins.txt', 'root\tc\tAPSL-1.2\tc-1\n')
        self.write('c/APPLE_LICENSE', APSL20)
        self.write('c/t.c', BARE)
        found, deps, errors = self.found()
        self.assertEqual(found['c/t.c'], ('APSL-1.2', 'inherited'))
        self.assertEqual(len(errors), 1)
        self.assertIn('put the text back', errors[0])
        rc, out = self.run_tool()
        self.assertEqual(rc, 1)

    def test_text_may_change_once_nothing_inherits(self):
        self.write('origins.txt', 'root\tc\tAPSL-1.2\tc-1\n')
        self.write('c/APPLE_LICENSE', APSL20)
        self.write('c/t.c', BSD2)
        found, deps, errors = self.found()
        self.assertEqual(errors, [])
        self.assertEqual(found, {})

    def test_root_elsewhere_and_single_file(self):
        self.write('origins.txt', 'root\tbsd/notifyd\tAPSL-1.1\tn-1\n'
                   'root\tsys/n.plist\tAPSL-1.1\tn-1\n')
        self.write('bsd/notifyd/notify.conf', '# conf\n')
        self.write('sys/n.plist', '<plist/>\n')
        self.write('sys/m.plist', '<plist/>\n')
        found, _, _ = self.found()
        self.assertEqual(found['bsd/notifyd/notify.conf'],
                         ('APSL-1.1', 'inherited'))
        self.assertEqual(found['sys/n.plist'], ('APSL-1.1', 'inherited'))
        self.assertNotIn('sys/m.plist', found)

    def test_own_files(self):
        self.write('origins.txt', 'own\tc/Makefile\tours\n'
                   'own\tc/gone.c\tours\n')
        self.write('c/APPLE_LICENSE', APSL11)
        self.write('c/Makefile', 'PROG = x\n')
        found, _, errors = self.found()
        self.assertNotIn('c/Makefile', found)
        self.assertEqual(len(errors), 1)
        self.assertIn('c/gone.c', errors[0])

    def test_list_round_trip(self):
        self.write('c/APPLE_LICENSE', APSL11)
        self.write('c/a.c', HDR11)
        self.write('c/t.c', BARE)
        rc, _ = self.run_tool('--update')
        self.assertEqual(rc, 0)
        text = open(self.list).read()
        self.assertIn('c/t.c\tAPSL-1.1\tinherited\n', text)
        self.assertIn('c/a.c\tAPSL-1.1\n', text)
        rc, out = self.run_tool()
        self.assertEqual(rc, 0, out)
        self.assertIn('3 files', out)
        # A new inheriting file is refused.
        self.write('c/u.c', BARE)
        rc, out = self.run_tool()
        self.assertEqual(rc, 1)
        self.assertIn('c/u.c', out)
        rc, out = self.run_tool('--update')
        self.assertEqual(rc, 1)

    def test_list_shrinks(self):
        self.write('c/APPLE_LICENSE', APSL11)
        self.write('c/t.c', BARE)
        self.run_tool('--update')
        self.write('c/t.c', BSD2)
        rc, out = self.run_tool()
        self.assertEqual(rc, 1)
        self.assertIn('no longer under', out)
        rc, _ = self.run_tool('--update')
        self.assertEqual(rc, 0)
        self.assertNotIn('c/t.c', open(self.list).read())


if __name__ == '__main__':
    unittest.main()
