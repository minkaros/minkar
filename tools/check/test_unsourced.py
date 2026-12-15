#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Host tests for unsourced.py: python3 -B tools/check/test_unsourced.py

Each test builds a small git repository with synthetic files."""

import os
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import unsourced  # noqa: E402

# Split so that this file is not counted as marking anything.
OPEN = "MINKAR-INTERFACE-" "UNSOURCED"
WAIT = OPEN + "-WAITING"
OWN = "MINKAR-OWN-" "INTERFACE"


class Count(unittest.TestCase):
    def setUp(self):
        self.top = tempfile.mkdtemp()
        subprocess.run(["git", "init", "-q", self.top], check=True)

    def tearDown(self):
        shutil.rmtree(self.top)

    def put(self, path, text):
        full = os.path.join(self.top, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as f:
            f.write(text)
        subprocess.run(["git", "-C", self.top, "add", path], check=True)

    def test_kinds_copies_and_legends(self):
        same = f"/* {OPEN}: the value of X. */\n#define X\n"
        self.put("a/sys/acl.h", same)
        self.put("b/sys/acl.h", same)
        self.put("k.c", f"/* {WAIT}: a key */\n/* {OWN}: a layout */\n")
        self.put("l.d", f" * the value is marked {WAIT} and waits.\n")
        self.put("Docs/x.md", f"{OPEN} {OWN}\n")
        self.put("untracked-not.c", "")
        c = unsourced.count(self.top)
        self.assertEqual((c["total"], c["own"], c["waiting"], c["open"]), (4, 1, 1, 2))
        self.assertEqual(c["open_distinct"], 1)
        self.assertEqual(c["files"], 3)

    def test_untracked_is_not_counted(self):
        with open(os.path.join(self.top, "u.c"), "w") as f:
            f.write(f"/* {OPEN} */\n")
        self.assertEqual(unsourced.count(self.top)["total"], 0)


if __name__ == "__main__":
    unittest.main()
