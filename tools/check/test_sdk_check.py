#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""Host tests for sdk-check.py: python3 -B tools/check/test_sdk_check.py

Each test builds a small SDK of synthetic files."""

import importlib.util
import os
import shutil
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('sdk_check', os.path.join(HERE, 'sdk-check.py'))
sdk_check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sdk_check)

FW = 'System/Library/Frameworks/A.framework/Versions/A/'


class Base(unittest.TestCase):
    def setUp(self):
        self.top = tempfile.mkdtemp()
        self.sdk = os.path.join(self.top, 'Minkar.sdk')
        self.put('usr/include/stdio.h')

    def tearDown(self):
        shutil.rmtree(self.top)

    def put(self, rel, data=b'/* */\n'):
        path = os.path.join(self.sdk, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'wb') as f:
            f.write(data)

    def names(self):
        return [line.split(':')[0] for line in sdk_check.private_names(self.sdk)]

    def contents(self, *hosts):
        return sdk_check.contents(self.top, hosts)


class PrivateNames(Base):
    def test_public_ones_pass(self):
        for rel in (FW + 'Headers/A.h', 'usr/include/mach/host_priv.h',
                    'usr/include/AvailabilityInternal.h', 'usr/include/libxml2/libxml/parserInternals.h'):
            self.put(rel)
        self.assertEqual(self.names(), [])

    def test_private_names_in_public_places(self):
        bad = [FW + 'Headers/' + n for n in ('A-Private.h', 'APrivate.h', 'A_private.h', 'ASPI.h')]
        bad += [FW + 'Modules/module.private.modulemap', 'usr/include/dlfcn_private.h',
                'usr/include/mach-o/dyld_priv.h', 'usr/include/xpc/private.h', 'usr/include/Private/x.h']
        for rel in bad:
            self.put(rel)
        self.assertEqual(sorted(self.names()), sorted(bad))

    def test_their_own_places_in_a_build(self):
        self.put(FW + 'PrivateHeaders/A-Private.h')
        self.put('usr/local/include/dlfcn_private.h')
        self.assertEqual(self.names(), [])


class Archive(Base):
    def test_clean(self):
        self.assertEqual(self.contents('/build/'), [])

    def test_private_places(self):
        self.put(FW + 'PrivateHeaders/A.h')
        self.put('usr/local/include/a.h')
        self.assertEqual(len(self.contents()), 2)

    def test_code_keys_and_paths(self):
        self.put('usr/lib/a.dylib', b'\xcf\xfa\xed\xfe....')
        self.put('usr/lib/a.a', b'!<arch>\n')
        self.put('usr/include/k.h', b'-----BEGIN RSA ' b'PRIVATE KEY-----\n')
        self.put('usr/include/p.h', b'/* made in /build/x */\n')
        self.assertEqual(len(self.contents('/build/')), 4)

    def test_links(self):
        os.symlink('nowhere', os.path.join(self.sdk, 'usr/a'))
        os.symlink('/usr', os.path.join(self.sdk, 'usr/b'))
        os.symlink('include', os.path.join(self.sdk, 'usr/c'))
        self.assertEqual(len(self.contents()), 2)

    def test_reexported_library_needs_a_stub(self):
        self.put('usr/lib/a.tbd', b"--- !tapi-tbd\nreexported-libraries:\n"
                 b"  - targets: [ x86_64-macos ]\n    libraries: [ '/usr/lib/b.dylib',\n"
                 b"                 /usr/lib/c.dylib ]\nexports:\n  - x\n")
        self.put('usr/lib/b.tbd', b'--- !tapi-tbd\n')
        self.assertEqual(self.contents(),
                         ['Minkar.sdk/usr/lib/a.tbd: re-exports /usr/lib/c.dylib, which has no stub'])


if __name__ == '__main__':
    unittest.main()
