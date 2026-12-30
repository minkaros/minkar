#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""status-age.py on repositories made for it."""
import os
import subprocess
import sys
import tempfile
import unittest

TOOL = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'status-age.py')


class StatusAge(unittest.TestCase):
    def run_with(self, updated, tags):
        with tempfile.TemporaryDirectory() as top:
            os.makedirs(os.path.join(top, 'Docs/progress'))
            if updated:
                with open(os.path.join(top, 'Docs/progress/status.toml'), 'w') as f:
                    f.write('updated = "%s"\n' % updated)
            env = dict(os.environ, GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@t', GIT_COMMITTER_NAME='t',
                       GIT_COMMITTER_EMAIL='t@t', GIT_CONFIG_GLOBAL='/dev/null')

            def git(*args, date='2026-01-01'):
                subprocess.run(['git', '-C', top, *args], check=True, capture_output=True,
                               env=dict(env, GIT_COMMITTER_DATE=date + 'T12:00:00Z'))
            git('init', '-q')
            git('commit', '-q', '--allow-empty', '-m', 'x')
            for tag, date in tags:
                git('tag', '-a', '-m', tag, tag, date=date)
            r = subprocess.run([sys.executable, '-B', TOOL, top], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            return r.stdout

    def test_older_warns(self):
        out = self.run_with('2026-12-13', [('v25.5.3', '2026-12-29')])
        self.assertIn('before v25.5.3 (2026-12-29)', out)

    def test_same_day_is_current(self):
        self.assertIn('is not older', self.run_with('2026-12-29', [('v25.5.3', '2026-12-29')]))

    def test_the_newest_version_by_number(self):
        out = self.run_with('2026-12-13', [('v25.5.3', '2026-12-29'), ('v25.10.0', '2026-12-30'), ('v9.9.9', '2026-12-31')])
        self.assertIn('v25.10.0', out)

    def test_other_tags_do_not_count(self):
        self.assertIn('no version tag', self.run_with('2026-12-13', [('local-before', '2026-12-29')]))

    def test_no_file(self):
        self.assertIn('not checked', self.run_with(None, [('v25.5.3', '2026-12-29')]))


if __name__ == '__main__':
    unittest.main()
