#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Host tests for bc-gate.py's --resume and --retry, with a boottest that
only writes the log a VM would: python3 -B tools/check/test_bc_resume.py"""

import contextlib
import importlib.util
import io
import json
import os
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    "bc_gate", os.path.join(HERE, "..", "compat", "bc-gate.py"))
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)

NAMES = ["One", "Two", "Three"]


class Gate(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory()
        self.addCleanup(self.d.cleanup)
        self.log = self.at("bc.log")
        with open(self.at("image"), "w") as f:
            f.write("an image")
        with open(self.at("last.tsv"), "w") as f:
            f.write("\t".join(gate.COLUMNS) + "\n")
            for n in NAMES:
                f.write("\t".join([n, "1", "10.15", "x86_64", "?", "works", "7", "yes", ""]) + "\n")
        self.boots = []
        self.plays = []

    def at(self, name):
        return os.path.join(self.d.name, name)

    def run_command(self, command, **_):
        """The fetch does nothing; a boot plays the next of self.plays: the
        stage each app reaches (none: cut before its end)."""
        if gate.BOOTTEST not in command:
            return mock.Mock(returncode=0, stdout="")
        with open(command[command.index("--bc-plan") + 1]) as f:
            asked = [s["expect"].split()[1] for s in json.load(f) if "expect" in s]
        self.boots.append(asked)
        play, cut = self.plays.pop(0), False
        with open(command[command.index("--log") + 1], "w") as f:
            f.write("ssh| bc: product-version 26.0\n")
            for n in asked:
                stage = play.get(n, 7)
                if stage is None:
                    cut = True
                    break
                f.write("ssh| bc: %s stage=%d result=%s menus=yes reason=said\nssh| bc: %s end\n" % (
                    n, stage, gate.STAGES[stage], n))
        return mock.Mock(returncode=1 if cut else 0)

    def gate(self, *options):
        described = {"bundle": "X.app", "exe": "X", "arch": "x86_64", "sdk": "?"}
        manifest = [{"name": n, "version": "1", "minimum": "10.15"} for n in NAMES]
        out = io.StringIO()
        with mock.patch.object(gate.subprocess, "run", self.run_command), \
                mock.patch.object(gate, "read_manifest", lambda _: [dict(a) for a in manifest]), \
                mock.patch.object(gate, "archive_path", lambda *_: self.at("image")), \
                mock.patch.object(gate, "describe", lambda *_: described), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            rc = gate.main(["--image", self.at("image"), "--apps", self.d.name, "--no-apps-disk",
                            "--results", self.at("last.tsv"), "--log", self.log, "--passes", "1",
                            *options])
        return rc, out.getvalue()

    def test_all_work(self):
        self.plays = [{}]
        rc, said = self.gate("--retry")
        self.assertEqual((rc, self.boots), (0, [NAMES]))
        self.assertIn("image %s on " % gate.sha256(self.at("image")), said)

    def test_cut_then_resumed(self):
        self.plays = [{"Two": None}, {}]
        self.assertEqual(self.gate()[0], 1)
        rc, said = self.gate("--resume")
        self.assertEqual((rc, self.boots), (0, [NAMES, ["Two", "Three"]]))
        self.assertIn("3 working", said)

    def test_failed_then_resumed(self):
        self.plays = [{"Two": 4}, {"Two": 4}]
        self.assertEqual(self.gate()[0], 1)
        rc, said = self.gate("--resume")
        self.assertEqual((rc, self.boots), (1, [NAMES, ["Two"]]))
        self.assertIn("REGRESSION Two", said)

    def test_other_image_starts_again(self):
        self.plays = [{"Two": None}, {}]
        self.gate()
        with open(self.at("image"), "w") as f:
            f.write("another image")
        rc, said = self.gate("--resume")
        self.assertEqual((rc, self.boots), (0, [NAMES, NAMES]))
        self.assertIn("not the same image", said)

    def test_retry_works_alone(self):
        self.plays = [{"Two": 6}, {}]
        rc, said = self.gate("--retry")
        self.assertEqual((rc, self.boots), (0, [NAMES, ["Two"]]))
        self.assertIn("UNSTABLE Two", said)
        self.assertNotIn("REGRESSION", said)
        self.assertIn("2 working", said)    # the pass's result is not changed

    def test_retry_fails_alone(self):
        self.plays = [{"Two": 6, "One": 5}, {}, {"Two": 6}]
        rc, said = self.gate("--retry")
        self.assertEqual((rc, self.boots), (1, [NAMES, ["One"], ["Two"]]))
        self.assertIn("REGRESSION Two", said)
        self.assertIn("UNSTABLE One", said)

    def test_retry_not_for_the_matrix(self):
        with self.assertRaises(SystemExit):
            self.gate("--retry", "--update")


if __name__ == "__main__":
    unittest.main()
