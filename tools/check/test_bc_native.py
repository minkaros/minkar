#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Host tests for bc-gate.py --native's checks of a machine:
python3 -B tools/check/test_bc_native.py"""

import importlib.util
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location(
    "bc_gate", os.path.join(HERE, "..", "compat", "bc-gate.py"))
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)

COMMIT = "0123456789abcdef0123456789abcdef01234567"
SAID = """commit %s
changes no
image 2026-12-25T04:00:00Z
csr 0x3fb
root /dev/disk1s2
    "Device Characteristics" = {"Serial Number"="OTHER1","Product Name"="A"}
        "BSD Name" = "disk0"
            "BSD Name" = "disk0s2"
    "Device Characteristics" = {"Product Name"="B","Serial Number"="  TEST2 "}
        "BSD Name" = "disk1"
            "BSD Name" = "disk1s2"
""" % COMMIT


class Machine(unittest.TestCase):
    def refused(self, text=SAID, disk="TEST2", commit=COMMIT):
        return gate.machine_refused(gate.machine_facts(text), disk, commit)

    def test_right_machine(self):
        self.assertIsNone(self.refused())

    def test_other_disk(self):
        self.assertIn("disk 'TEST2'", self.refused(disk="OTHER1"))
        self.assertIn("disk", self.refused(disk=""))

    def test_no_serial(self):
        self.assertIn("disk ''", self.refused(SAID.replace("Serial Number", "Model")))

    def test_other_commit(self):
        self.assertIn("commit", self.refused(commit="f" * 40))
        self.assertIn("commit", self.refused(commit=""))
        self.assertIn("commit", self.refused(SAID.replace("commit ", "no such file ")))

    def test_changes(self):
        self.assertIn("not committed", self.refused(SAID.replace("changes no", "changes yes")))
        self.assertIn("not committed", self.refused(SAID.replace("changes no\n", "")))

    def test_integrity_protection(self):
        self.assertIsNone(self.refused(SAID.replace("0x3fb", "0x0")))
        self.assertIsNone(self.refused(SAID.replace("0x3fb", "0x3f1")))
        for more in ("0x3ff", "0x7fb", "0x4"):
            self.assertIn("allows", self.refused(SAID.replace("0x3fb", more)))
        self.assertIn("could not be read", self.refused(SAID.replace("csr 0x3fb\n", "")))


if __name__ == "__main__":
    unittest.main()
