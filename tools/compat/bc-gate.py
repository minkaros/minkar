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

"""Gate BC: the designated apps' published binaries, run in the image.

  bc-gate.py --image IMG --apps DIR [--results TSV] [--update] [boottest options]

Downloads the apps of tools/symbols/reference-apps.tsv into DIR (with
fetch-reference-apps.py: kept, and checked by SHA-256; never put in the
repository or the image), reads each one's bundle, executable, minimum
version and architectures from its unpacked copy, and boots the image
with boottest's gate BC: each app's archive is copied into the VM and
Tests/BC/bc-run.sh installs it as a user would and starts it. The archives
reach the VM on the apps disk (DIR/bc-apps.img, FAT32, made again when they
change and attached as a read-only snapshot), copied inside the VM rather
than over ssh; --no-apps-disk, or a host without mkfs.fat and mcopy, sends
them over ssh. The VM runs under KVM when /dev/kvm is there and neither $CI
nor $GITHUB_ACTIONS is set (TCG otherwise, as in the CI); --accel or
$BOOTTEST_ACCEL chooses. Each app
gets a result, from the furthest it got:

  install, signature, no-load, before-main, at-start, no-window, window,
  works

works: past its window, its menus work (the app menu opened from the
keyboard, its About shows a window that closes), an action of its own
does what it should (checked by its effect: a file on disk, a window's
title, a process's output), Quit ends it cleanly and it starts again
(Tests/BC/bc-run.sh says how each app is checked); the reason says how
far it got when it stops at window.

and min-version when its minimum is above the ProductVersion Minkar
reports and it did not show a window (the reason says how far it got).

Each app runs in --passes whole passes of the gate (3 by default, or
$BC_PASSES), each its own boot of the image, on the same commit: an app is
works only when it works in all of them; one that works in some is window,
its reason "unstable: n of N" (decided 22 Dec 2026). Otherwise it gets the
lowest result of its passes, its reason naming the others when they differ.
--update keeps every pass's result in compatibility-passes.tsv.

The results are compared with the last ones (--results, by default
Docs/progress/compatibility.tsv, the source of Docs/Compatibility.md): an
app that does not start yet does not fail the gate, but one that got
less far than before with the same version does (a regression), as does a
boot that does not reach the end. --update writes the new results there;
otherwise they go to --out.

The log says which image and which machine it was (LOG.about: the image's
SHA-256, the check's, the apps' versions). With --resume, a gate that was
cut short goes on with the same image: an app whose whole check is in the
pass's log, and which got as far as the last results say, is not run
again; the others are. Anything else in LOG.about that is not the same and
the gate starts from the beginning. With --retry, each app that got less
far than before runs once more, alone in a VM of its own: if it gets as
far as before it is unstable, not a regression, which the gate says and
keeps in its reason. Not with --update: the matrix is of whole passes.

On a real machine instead of a VM (--native HOST, its root reached over
ssh with --native-key): the image is already on its disk and running. Each
pass first runs --before-pass, if given (a command here: writing the image
again, restarting the machine), waits for ssh, and then checks, before
anything is changed there, that the machine
  - runs from the disk with the serial number --native-disk,
  - has the image of this tree's commit (or --native-commit), without
    changes (/System/Library/CoreServices/MinkarCommit),
  - allows no more than 0x3FB in System Integrity Protection.
Then --native-user's session starts with an empty home
(Tests/BC/bc-session.sh) and the apps run as in the VM. Its results are not
the VM's (another GPU, screen, sound and network): --update refuses them.

Exit status: 0 with no regression, 1 otherwise.
"""

import argparse
import datetime
import hashlib
import json
import os
import platform
import plistlib
import shlex
import shutil
import struct
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dylib_versions  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.normpath(os.path.join(HERE, '..', '..'))
MANIFEST = os.path.join(TOP, 'tools', 'symbols', 'reference-apps.tsv')
FETCH = os.path.join(TOP, 'tools', 'symbols', 'fetch-reference-apps.py')
BOOTTEST = os.path.join(TOP, 'Image', 'boottest.py')
RESULTS = os.path.join(TOP, 'Docs', 'progress', 'compatibility.tsv')
# Next to the results, written with --update: one line per pass, only ever
# added to; and the libraries each app requires that the tree lacks.
HISTORY = 'compatibility-history.tsv'
PASSES = 'compatibility-passes.tsv'
LIBRARIES = 'missing-libraries.tsv'
REMOTE = '/private/tmp/bc'
RUNNER = '/usr/local/tests/bc/bc-run.sh'

STAGES = ['install', 'signature', 'no-load', 'before-main', 'at-start', 'no-window', 'window',
          'works']
COLUMNS = ['app', 'version', 'minimum', 'arch', 'sdk', 'result', 'stage', 'menus', 'reason']

CPU = {0x01000007: 'x86_64', 0x0100000c: 'arm64', 7: 'i386'}


def read_manifest(path):
    apps = []
    with open(path) as f:
        for line in f:
            line = line.rstrip('\n')
            if line.strip() and not line.startswith('#'):
                name, version, minimum, url, sha = line.split('\t')
                apps.append(dict(name=name, version=version, minimum=minimum, url=url))
    return apps


def archive_path(apps_dir, app):
    # The name fetch-reference-apps.py gives the download.
    ext = '.zip' if app['url'].endswith('.zip') else '.dmg' if app['url'].endswith('.dmg') \
        else '.tar'
    return os.path.join(apps_dir, 'downloads', '%s-%s%s' % (app['name'], app['version'], ext))


def find_bundle(root):
    """The first .app, shallowest first, not inside another bundle."""
    level = [root]
    for _ in range(4):
        nxt = []
        for d in level:
            try:
                names = sorted(os.listdir(d))
            except OSError:
                continue
            for n in names:
                p = os.path.join(d, n)
                if os.path.isdir(p) and not os.path.islink(p):
                    if n.endswith('.app'):
                        return p
                    nxt.append(p)
        level = nxt
    return None


def architectures(path):
    with open(path, 'rb') as f:
        head = f.read(4096)
    magic = struct.unpack('>I', head[:4])[0]
    if magic in (0xcafebabe, 0xcafebabf):
        n = struct.unpack('>I', head[4:8])[0]
        size = 20 if magic == 0xcafebabe else 32
        cpus = [struct.unpack('>I', head[8 + i * size:12 + i * size])[0] for i in range(n)]
    elif magic in (0xcffaedfe, 0xcefaedfe):
        cpus = [struct.unpack('<I', head[4:8])[0]]
    else:
        return '?'
    return '+'.join(sorted(CPU.get(c, hex(c)) for c in cpus))


def x86_64_sdk(path):
    """The SDK the x86-64 half was built with (LC_BUILD_VERSION, or
    LC_VERSION_MIN_MACOSX in older binaries), from its load commands."""
    def ver(v):
        return '%d.%d' % (v >> 16, (v >> 8) & 0xff) + ('.%d' % (v & 0xff) if v & 0xff else '')
    with open(path, 'rb') as f:
        data = f.read()
    magic = struct.unpack('>I', data[:4])[0]
    offset = None
    if magic in (0xcafebabe, 0xcafebabf):
        n = struct.unpack('>I', data[4:8])[0]
        for i in range(n):
            if magic == 0xcafebabe:
                cpu, _, off = struct.unpack('>III', data[8 + i * 20:20 + i * 20])
            else:
                cpu, _, off = struct.unpack('>IIQ', data[8 + i * 32:24 + i * 32])
            if cpu == 0x01000007:
                offset = off
    elif magic == 0xcffaedfe and struct.unpack('<I', data[4:8])[0] == 0x01000007:
        offset = 0
    if offset is None:
        return '?'
    ncmds = struct.unpack('<I', data[offset + 16:offset + 20])[0]
    p = offset + 32
    for _ in range(ncmds):
        cmd, size = struct.unpack('<II', data[p:p + 8])
        if cmd == 0x32:                     # LC_BUILD_VERSION: platform, minos, sdk
            return ver(struct.unpack('<I', data[p + 16:p + 20])[0])
        if cmd == 0x24:                     # LC_VERSION_MIN_MACOSX: version, sdk
            return ver(struct.unpack('<I', data[p + 12:p + 16])[0])
        p += size
    return '?'


def describe(apps_dir, app):
    bundle = find_bundle(os.path.join(apps_dir, 'apps', app['name']))
    if bundle is None:
        return None
    with open(os.path.join(bundle, 'Contents', 'Info.plist'), 'rb') as f:
        info = plistlib.load(f)
    exe = info.get('CFBundleExecutable') or os.path.splitext(os.path.basename(bundle))[0]
    path = os.path.join(bundle, 'Contents', 'MacOS', exe)
    return dict(bundle=os.path.basename(bundle), exe=exe, arch=architectures(path),
                sdk=x86_64_sdk(path))


def version_key(v):
    # Trailing zeros dropped, so that 11.0.0 and 11.0 compare equal.
    key = [int(x) if x.isdigit() else 0 for x in v.split('.')]
    while key and key[-1] == 0:
        key.pop()
    return key


# The apps disk: a FAT32 disk image holding every app's archive, attached
# to the VM read-only (a snapshot), so the archives are copied inside the VM
# instead of over ssh. It is built from the cached downloads, kept next to
# them and never published.
DISK_LABEL = 'BCAPPS'
DISK_MOUNT = '/Volumes/' + DISK_LABEL


def disk_name(app):
    """An archive's name on the apps disk: the app's, with the extension of
    what the download is (some URLs do not say), so Files opens a disk
    image with a double click: a zip by its signature, a disk image by
    UDIF's trailer ("koly" in the last 512 bytes), a tar otherwise."""
    with open(app['archive'], 'rb') as f:
        head = f.read(4)
        f.seek(-512, os.SEEK_END)
        tail = f.read(4)
    ext = '.zip' if head == b'PK\x03\x04' else '.dmg' if tail == b'koly' else '.tar'
    return app['name'] + ext


# On the apps disk too, for whoever boots the image by hand: installs one
# app, or all of them, in /Applications as gate BC's runner does.
INSTALL_SH = r"""#!/bin/sh
# Installs the designated apps of this disk in /Applications, as gate BC
# does (a disk image attached and its app copied, a zip or tar expanded).
#   sh /Volumes/BCAPPS/install.sh [App ...]     (all of them by default)
# Written by tools/compat/bc-gate.py; run it as an administrator (sudo).
here=$(dirname "$0")
[ $# -gt 0 ] || set -- $(ls "$here" | sed -nE 's/\.(dmg|zip|tar)$//p')
for name in "$@"; do
	a=$(ls "$here/$name".* 2>/dev/null | grep -v '\.sh$' | head -1)
	[ -n "$a" ] || { echo "$name: not on this disk"; continue; }
	w=$(mktemp -d /tmp/bcapps.XXXXXX)
	case "$a" in
	*.dmg)	mkdir "$w/mnt"
		hdiutil attach -nobrowse -readonly -mountpoint "$w/mnt" "$a" > /dev/null ||
		    { echo "$name: hdiutil attach failed"; continue; }
		src=$(find "$w/mnt" -maxdepth 2 -name '*.app' -type d | head -1) ;;
	*.zip)	ditto -x -k "$a" "$w/x"
		src=$(find "$w/x" -maxdepth 3 -name '*.app' -type d | head -1) ;;
	*)	mkdir "$w/x"; tar -xf "$a" -C "$w/x"
		src=$(find "$w/x" -maxdepth 3 -name '*.app' -type d | head -1) ;;
	esac
	if [ -n "$src" ]; then
		rm -rf "/Applications/$(basename "$src")"
		ditto "$src" "/Applications/$(basename "$src")" && echo "$name: /Applications/$(basename "$src")"
	else
		echo "$name: no app in $a"
	fi
	[ -d "$w/mnt" ] && hdiutil detach "$w/mnt" > /dev/null 2>&1
	rm -rf "$w"
done
"""


def apps_disk(apps_dir, apps):
    """The apps disk for these apps, made again when they changed; None
    without mkfs.fat and mcopy (the archives then go over ssh)."""
    if not (shutil.which('mkfs.fat') and shutil.which('mcopy')):
        print('bc-gate: no mkfs.fat or mcopy (dosfstools, mtools): archives go over ssh',
              file=sys.stderr)
        return None
    disk = os.path.join(apps_dir, 'bc-apps.img')
    contents = 'apps disk 2\n' + ''.join(
        '%s\t%s\t%d\t%d\n' % (disk_name(a), os.path.basename(a['archive']),
                               os.path.getsize(a['archive']), int(os.path.getmtime(a['archive'])))
        for a in apps)
    listing = disk + '.list'
    try:
        with open(listing) as f:
            if f.read() == contents and os.path.exists(disk):
                return disk
    except OSError:
        pass
    size = sum(os.path.getsize(a['archive']) for a in apps)
    size = (size + size // 20 + (64 << 20)) // (1 << 20) << 20
    with open(disk, 'wb') as f:
        f.truncate(size)
    subprocess.run(['mkfs.fat', '-F', '32', '-n', DISK_LABEL, disk], check=True,
                   stdout=subprocess.DEVNULL)
    for a in apps:
        subprocess.run(['mcopy', '-i', disk, a['archive'], '::/' + disk_name(a)], check=True)
    script = disk + '.install.sh'
    with open(script, 'w') as f:
        f.write(INSTALL_SH)
    subprocess.run(['mcopy', '-i', disk, script, '::/install.sh'], check=True)
    os.unlink(script)
    with open(listing, 'w') as f:
        f.write(contents)
    return disk


# One app's whole check (Tests/BC/bc-run.sh) has no limit of its own: without
# KVM a check that works takes many minutes. Only the pass's (--timeout)
# stops an app that hangs. With --app-timeout, one that reaches it is ended,
# the result says so, and the gate goes on with the next app.
APP_TIMEOUT = int(os.environ.get('BC_APP_TIMEOUT', 0))


def run_step(app, remote, d, wait, limit):
    check = "sh %s '%s' '%s' '%s' '%s' %d" % (
        RUNNER, app['name'], remote, d['bundle'], d['exe'], wait)
    if not limit:
        return check + '; true'     # boottest runs a failed step again
    first = d['bundle'][0]
    pattern = '/Applications/[%s]%s/' % (first, d['bundle'][1:])
    return ("timeout -k 10 %d %s; rc=$?; "
            "if [ $rc -eq 124 ] || [ $rc -eq 137 ]; then "
            "pkill -9 -f '%s'; "
            "echo 'bc: %s stage=4 result=at-start menus=no reason=the check did not end in %d s "
            "(the app hung or left a window waiting)'; echo 'bc: %s end'; fi") % (
               limit, check, pattern, app['name'], limit, app['name'])


def plan(apps, wait, disk=False, limit=APP_TIMEOUT, password=None):
    steps = [{'ssh': 'mkdir -p %s' % REMOTE}]
    # The first user's keychain, open as after a login with its password:
    # the session's is automatic, and nobody is there to be asked.
    if password:
        steps.append({'ssh': "printf '%%s\\n' %s | su -l \"$(id -nu 501)\" -c /usr/local/tests/bc/bcunlock; true"
                      % shlex.quote(password)})
    if disk:
        steps.append({'ssh': 'for i in $(seq 60); do [ -d %s ] && break; sleep 1; done; '
                             'ls %s >/dev/null' % (DISK_MOUNT, DISK_MOUNT)})
    for app in apps:
        d = app['described']
        remote = '%s/%s.archive' % (REMOTE, app['name'])
        if disk:
            steps.append({'ssh': "cp '%s/%s' '%s'" % (DISK_MOUNT, disk_name(app), remote)})
        else:
            steps.append({'put': [app['archive'], remote]})
        steps += [{'ssh': run_step(app, remote, d, wait, limit)},
                  {'expect': 'bc: %s end' % app['name']}]
    return steps


# What System Integrity Protection may allow on a machine that runs the
# gate (Docs/BootArgs.md): the images' own value, or less.
CSR_ALLOWED = 0x3FB
SESSION = '/usr/local/tests/bc/bc-session.sh'
MACHINE = ("cat /System/Library/CoreServices/MinkarCommit; "
           "python3 -c 'import ctypes; v = ctypes.c_uint32(); "
           "ctypes.CDLL(None).csr_get_active_config(ctypes.byref(v)); print(\"csr 0x%x\" % v.value)'; "
           "echo root $(df / | tail -1 | sed 's, .*,,'); "
           "ioreg -r -c IOBlockStorageDevice -l -w0 | grep -E '\"(Serial Number|BSD Name)\"'")


def machine_facts(text):
    """MACHINE's output: commit, changes, csr and the serial number of the
    disk / is on ('' when none is said)."""
    facts = {'commit': '', 'changes': '', 'csr': '', 'root': '', 'serial': ''}
    disks, serial = {}, ''
    for line in text.splitlines():
        word, _, rest = line.strip().partition(' ')
        if word in ('commit', 'changes', 'csr', 'root'):
            facts[word] = rest.strip()
        elif '"Serial Number"="' in line:
            serial = line.split('"Serial Number"="', 1)[1].split('"', 1)[0].strip()
        elif '"BSD Name" = "' in line:
            disks.setdefault(line.split('"BSD Name" = "', 1)[1].split('"', 1)[0], serial)
    facts['serial'] = disks.get(facts['root'].replace('/dev/', ''), '')
    return facts


def machine_refused(facts, disk, commit):
    """Why the gate must not run on the machine, or None."""
    if not disk or facts['serial'] != disk:
        return "it runs from disk '%s', not '%s'" % (facts['serial'], disk)
    if not commit or facts['commit'] != commit:
        return "its image is of commit '%s', not '%s'" % (facts['commit'], commit)
    if facts['changes'] != 'no':
        return 'its image was made from a tree with changes not committed'
    try:
        csr = int(facts['csr'], 16)
    except ValueError:
        return 'its System Integrity Protection could not be read'
    if csr & ~CSR_ALLOWED:
        return 'its System Integrity Protection allows 0x%x, more than 0x%x' % (csr, CSR_ALLOWED)
    return None


class Native:
    """A pass of the gate on a real machine, logged as boottest logs the VM's."""

    def __init__(self, args, commit):
        self.args, self.commit = args, commit
        self.options = ['-i', args.native_key, '-o', 'IdentitiesOnly=yes', '-o', 'BatchMode=yes',
                        '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=/dev/null',
                        '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=15',
                        '-o', 'ServerAliveCountMax=4', '-o', 'LogLevel=ERROR']

    def ssh(self, command, timeout):
        """(exit status, output); None as the status when it took too long."""
        try:
            r = subprocess.run(['ssh', '-p', str(self.args.native_port)] + self.options +
                               ['root@' + self.args.native, command], timeout=timeout,
                               stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT)
            return r.returncode, r.stdout
        except subprocess.TimeoutExpired as e:
            return None, e.stdout or b''

    def put(self, local, remote):
        return subprocess.run(['scp', '-q', '-P', str(self.args.native_port)] + self.options +
                              [local, 'root@%s:%s' % (self.args.native, remote)],
                              stdin=subprocess.DEVNULL).returncode == 0

    def up(self):
        end = time.monotonic() + self.args.native_wait
        while time.monotonic() < end:
            if self.ssh('true', 30)[0] == 0:
                return True
            time.sleep(5)
        return False

    def run(self, steps, log_path):
        """True when the pass got to its end."""
        with open(log_path, 'wb') as log:
            def say(text):
                print('bc-gate: %s: %s' % (self.args.native, text), file=sys.stderr)
                log.write(('native: %s\n' % text).encode())
                log.flush()

            def remote(command, timeout):
                rc, out = self.ssh(command, timeout)
                log.write(b''.join(b'ssh| ' + l + b'\n' for l in out.splitlines()))
                log.flush()
                return rc, out.decode('utf-8', 'replace')

            if self.args.before_pass and subprocess.run(self.args.before_pass, shell=True).returncode:
                say('--before-pass failed')
                return False
            if not self.up():
                say('no ssh in %d s' % self.args.native_wait)
                return False
            rc, out = remote(MACHINE, 60)
            facts = machine_facts(out)
            refused = machine_refused(facts, self.args.native_disk, self.commit)
            if refused:
                say('refused, nothing changed there: ' + refused)
                return False
            say('commit %(commit)s, csr %(csr)s, disk %(serial)s' % facts)
            rc, out = remote("%s --disk '%s' '%s'" % (
                SESSION, self.args.native_disk, self.args.native_user), 180)
            if rc != 0:
                say('the session of %s did not start: %s' % (self.args.native_user, out.strip()[-200:]))
                return False
            remote('sw_vers -productVersion | sed "s/^/bc: product-version /"', 60)
            for step in steps:
                if 'put' in step:
                    if not self.put(*step['put']):
                        say('could not copy ' + os.path.basename(step['put'][0]))
                        return False
                elif 'ssh' in step:
                    rc, out = remote(step['ssh'], self.args.app_timeout + 60 if self.args.app_timeout
                                     else self.args.timeout)
                    # ssh's own failure: the machine went away (a panic, a hang).
                    if rc is None or rc == 255:
                        say('it stopped answering')
                        return False
                elif step['expect'] not in out:
                    say('not seen: ' + step['expect'])
                    return False
            return True


def parse_log(path):
    product, found = None, {}
    with open(path, 'rb') as f:
        for raw in f:
            line = raw.decode('utf-8', 'replace').rstrip('\r\n')
            if not line.startswith('ssh| bc: '):
                continue
            text = line[len('ssh| bc: '):]
            if text.startswith('product-version '):
                product = text.split()[1]
                continue
            name, _, rest = text.partition(' ')
            if not rest.startswith('stage='):
                continue
            fields = {}
            for key in ('stage', 'result', 'menus'):
                value, _, rest = rest.partition(' ')
                fields[key] = value.split('=', 1)[1]
            fields['reason'] = rest.split('=', 1)[1] if '=' in rest else ''
            found[name] = fields
    return product, found


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 22), b''):
            h.update(block)
    return h.hexdigest()


def about(image, apps, args):
    """What a log is a log of: --resume goes on only with the same."""
    return {'image': sha256(image), 'machine': platform.node(),
            'gate': sha256(os.path.abspath(__file__)),
            'runner': sha256(os.path.join(TOP, 'Tests', 'BC', 'bc-run.sh')) if args.put_runner else 'image',
            'wait': args.wait, 'app-timeout': args.app_timeout,
            'apps': {a['name']: a['version'] for a in apps}}


def ended(path):
    """The apps whose check reached its end in a log."""
    with open(path, 'rb') as f:
        return {line.split()[2].decode('utf-8', 'replace') for line in f
                if line.startswith(b'ssh| bc: ') and line.split()[3:] == [b'end']}


def left_to_run(apps, found, done, product, last):
    """The apps --resume runs: those with no whole check in the log, and
    those that got less far than the last results say."""
    return [a for a in apps if a['name'] not in done or
            less_far(judge(a, found.get(a['name']), product), last.get(a['name']))]


def less_far(row, before):
    return bool(before and before['version'] == row['version'] and
                int(row['stage']) < int(before['stage']))


def judge(app, got, product):
    stage = int(got['stage']) if got else -1
    word = got['result'] if got else 'not-run'
    reason = got['reason'] if got else 'the gate did not reach it'
    below = product and version_key(app['minimum']) > version_key(product)
    if below and stage < STAGES.index('window'):
        reason = 'requires %s, Minkar reports %s; run anyway: %s: %s' % (
            app['minimum'], product, word, reason)
        word = 'min-version'
    elif below:
        reason = 'requires %s, Minkar reports %s; %s' % (app['minimum'], product, reason)
    return dict(app=app['name'], version=app['version'], minimum=app['minimum'],
                arch=app['described']['arch'] if app['described'] else '?',
                sdk=app['described']['sdk'] if app['described'] else '?',
                result=word, stage=str(stage), menus=(got or {}).get('menus', 'no'),
                reason=reason)


def combine(rows):
    """One app's result from its passes' (judge's rows, in order): works
    only when every pass worked."""
    n = len(rows)
    worked = [r for r in rows if r['result'] == 'works']
    if len(worked) == n:
        return dict(worked[-1])
    if worked:
        r = dict(worked[-1])
        r['result'], r['stage'] = 'window', str(STAGES.index('window'))
        r['reason'] = 'unstable: %d of %d; %s' % (len(worked), n, '; '.join(
            'pass %d %s: %s' % (i + 1, x['result'], x['reason'])
            for i, x in enumerate(rows) if x['result'] != 'works'))
        return r
    low = min(rows, key=lambda x: int(x['stage']))
    r = dict(low)
    if len({x['result'] for x in rows}) > 1:
        r['reason'] = 'passes: %s; %s' % (
            ', '.join(x['result'] for x in rows), low['reason'])
    return r


def write_passes(path, all_rows, product, commit):
    """Every pass's result, one line per app and pass, only ever added."""
    new = not os.path.exists(path)
    today = datetime.date.today().isoformat()
    with open(path, 'a') as f:
        if new:
            f.write('# Gate BC, every pass of every app (tools/compat/bc-gate.py --update);\n'
                    '# lines are only ever added. works needs all the passes of a run.\n'
                    'date\tcommit\tproduct\tpass\tapp\tresult\tstage\treason\n')
        for i, rows in enumerate(all_rows):
            for r in rows:
                f.write('\t'.join([today, commit, product or '?', '%d/%d' % (i + 1, len(all_rows)),
                                   r['app'], r['result'], r['stage'],
                                   r['reason'].replace('\t', ' ')[:300]]) + '\n')


def read_results(path):
    rows = {}
    header = None
    if os.path.exists(path):
        with open(path) as f:
            for line in f:
                if line.startswith('#') or not line.strip():
                    continue
                fields = line.rstrip('\n').split('\t')
                if fields[0] == 'app':
                    header = fields         # older results have no sdk column
                    continue
                row = dict(zip(header or COLUMNS, fields))
                row.setdefault('sdk', '?')
                rows[fields[0]] = row
    return rows


def tree_commit():
    """The tree's commit (the image's, when it was built from it), with a +
    when it has changes not committed."""
    try:
        head = subprocess.run(['git', '-C', TOP, 'rev-parse', '--short=10', 'HEAD'],
                              capture_output=True, text=True, check=True).stdout.strip()
        dirty = subprocess.run(['git', '-C', TOP, 'status', '--porcelain', '--untracked-files=no'],
                               capture_output=True, text=True).stdout.strip()
        return head + ('+' if dirty else '')
    except (OSError, subprocess.CalledProcessError):
        return '?'


def whole_commit():
    """The tree's commit, whole; '' when git does not say."""
    r = subprocess.run(['git', '-C', TOP, 'rev-parse', 'HEAD'], capture_output=True, text=True)
    return r.stdout.strip()


def write_results(path, rows, product, seconds, commit):
    with open(path, 'w') as f:
        f.write('# Gate BC\'s results (tools/compat/bc-gate.py --update), the source of\n'
                '# Docs/Compatibility.md ("bmake progress"). Stages: %s.\n'
                '# Checked %s on %s; ProductVersion %s; the gate took %d minutes.\n'
                % (', '.join('%d %s' % x for x in enumerate(STAGES)),
                   datetime.date.today().isoformat(), commit, product or '?',
                   round(seconds / 60)))
        f.write('\t'.join(COLUMNS) + '\n')
        for r in rows:
            f.write('\t'.join(r[c].replace('\t', ' ') for c in COLUMNS) + '\n')


def write_history(path, rows, last, product, commit):
    """One line for this pass at the end of PATH, which only grows: the
    date, the commit, ProductVersion, how many apps work and show a window,
    and each app whose result changed since the last pass."""
    changed = []
    for r in rows:
        before = last.get(r['app'])
        if before is None:
            changed.append('%s new: %s' % (r['app'], r['result']))
        elif before['version'] != r['version']:
            changed.append('%s version changed: from %s to %s, %s -> %s' % (
                r['app'], before['version'], r['version'], before['result'], r['result']))
        elif before['result'] != r['result']:
            changed.append('%s %s -> %s' % (r['app'], before['result'], r['result']))
    new = not os.path.exists(path)
    with open(path, 'a') as f:
        if new:
            f.write('# Gate BC, one line a pass with --update (tools/compat/bc-gate.py); lines\n'
                    '# are only ever added. works and window count apps.\n'
                    'date\tcommit\tproduct\tworks\twindow\tchanged\n')
        f.write('\t'.join([datetime.date.today().isoformat(), commit, product or '?',
                           str(sum(r['result'] == 'works' for r in rows)),
                           str(sum(r['result'] in ('window', 'works') for r in rows)),
                           '; '.join(changed) or 'no change']) + '\n')


def write_libraries(path, rows, lacking, commit):
    """Each app that does not work yet, with the system libraries it
    requires that the tree does not have (the source of a section of
    Docs/Compatibility.md)."""
    with open(path, 'w') as f:
        f.write('# The libraries each designated app requires (not only weakly) that the\n'
                '# tree lacks, read from the load commands of its binaries by\n'
                '# tools/compat/bc-gate.py --update on %s. Source of a section of\n'
                '# Docs/Compatibility.md ("bmake progress").\n' % commit)
        f.write('app\tresult\tmissing\tlibraries\n')
        for r in rows:
            if r['result'] == 'works' or r['app'] not in lacking:
                continue
            libs = lacking[r['app']]
            f.write('%s\t%s\t%d\t%s\n' % (r['app'], r['result'], len(libs), ', '.join(libs)))


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument('--image', help='the image to boot (not with --native)')
    p.add_argument('--apps', required=True, help='download and unpack the apps here')
    p.add_argument('--manifest', default=MANIFEST)
    p.add_argument('--results', default=RESULTS, help='the last results, compared against')
    p.add_argument('--out', help='write the results here (default: next to --log)')
    p.add_argument('--update', action='store_true', help='write the results to --results')
    p.add_argument('--log', default='boottest-BC.log')
    p.add_argument('--wait', type=int, default=int(os.environ.get('BC_WAIT', 40)),
                   help='seconds each app gets to show a window (default: $BC_WAIT or 40)')
    p.add_argument('--timeout', type=int, default=int(os.environ.get('BC_TIMEOUT', 7200)))
    p.add_argument('--app-timeout', type=int, default=APP_TIMEOUT,
                   help='seconds one app\'s check may take, 0 for no limit '
                   '(default: $BC_APP_TIMEOUT or 0)')
    p.add_argument('--passes', type=int, default=int(os.environ.get('BC_PASSES', 3)),
                   help='whole passes on the same image; works needs all (default: $BC_PASSES or 3)')
    p.add_argument('--only', action='append', help='only this app (repeatable; for development)')
    p.add_argument('--sysroot', help='the image\'s system, whose libraries\' compatibility versions '
                   'are compared with what the apps ask for (default: sysroot next to --image)')
    p.add_argument('--user-password', default=os.environ.get('BC_USER_PASSWORD'),
                   help='the login password of the image\'s first user, which opens its keychain '
                   '(default: $BC_USER_PASSWORD; without one it stays locked)')
    p.add_argument('--resume', action='store_true',
                   help='go on with a gate cut short, with the same image and the same --log')
    p.add_argument('--retry', action='store_true',
                   help='run an app that got less far than before once more, alone')
    p.add_argument('--put-runner', action='store_true',
                   help='run this tree\'s Tests/BC/bc-run.sh, not the image\'s (for development)')
    p.add_argument('--no-apps-disk', action='store_true',
                   help='copy each archive over ssh, without the apps disk')
    n = p.add_argument_group('on a real machine')
    n.add_argument('--native', metavar='HOST', help='run there, over ssh, not in a VM')
    n.add_argument('--native-key', help='the ssh key of its root')
    n.add_argument('--native-port', type=int, default=22)
    n.add_argument('--native-disk', metavar='SERIAL', help='the disk it must run from')
    n.add_argument('--native-commit', metavar='HASH', help='the commit its image must be of, '
                   'whole (default: this tree\'s)')
    n.add_argument('--native-user', default='minkar',
                   help='whose session runs the apps; its home is emptied (default: %(default)s)')
    n.add_argument('--native-wait', type=int, default=360,
                   help='seconds to wait for its ssh at each pass (default: %(default)s)')
    n.add_argument('--before-pass', metavar='COMMAND', help='run here before each pass')
    args, boottest_args = p.parse_known_args(argv)
    if args.native:
        if not args.native_key or not args.native_disk or not args.sysroot:
            p.error('--native needs --native-key, --native-disk and --sysroot')
        if args.image or args.update or boottest_args:
            p.error('not with --native: %s' % (
                '--image' if args.image else '--update' if args.update else ' '.join(boottest_args)))
    elif not args.image:
        p.error('--image or --native is needed')

    if args.retry and args.update:
        p.error('--retry is not with --update')
    if (args.resume or args.retry) and args.native:
        p.error('--resume and --retry are for a VM')

    # The tree as the gate starts, before the results are written into it
    # (--update), which would mark it as changed.
    commit = tree_commit()
    started = time.monotonic()
    fetch = subprocess.run([sys.executable, '-B', FETCH, '--dest', args.apps,
                            '--manifest', args.manifest])
    apps = [a for a in read_manifest(args.manifest) if not args.only or a['name'] in args.only]
    runnable = []
    for app in apps:
        app['archive'] = archive_path(args.apps, app)
        app['described'] = describe(args.apps, app) if os.path.exists(app['archive']) else None
        if app['described']:
            runnable.append(app)
        else:
            print('bc-gate: %s %s: not downloaded or no app in it' % (app['name'], app['version']),
                  file=sys.stderr)

    # Each app's binaries against the tree's libraries: a compatibility
    # version an app asks for above the tree's is said before the boot
    # (16 Dec 2026: ten libraries were below it unnoticed). Not a failure:
    # dyld may still load them, and the app's result says how far it got.
    sysroot = args.sysroot or os.path.join(os.path.dirname(os.path.abspath(args.image or '')), 'sysroot')
    versions, lacking = [], {}
    if os.path.isdir(sysroot):
        for app in runnable:
            bundle = find_bundle(os.path.join(args.apps, 'apps', app['name']))
            versions += dylib_versions.check(sysroot, app['name'], bundle)
            lacking[app['name']] = dylib_versions.missing_required(sysroot, bundle)
    else:
        print('bc-gate: no %s: compatibility versions not compared' % sysroot, file=sys.stderr)
    for line in versions:
        print('bc-gate: WARNING %s' % line, file=sys.stderr)

    # Locally, under KVM when the host has it: TCG is for the CI's runners
    # (and for whoever asks with --accel or $BOOTTEST_ACCEL).
    if ('--accel' not in boottest_args and not os.environ.get('BOOTTEST_ACCEL') and
            not os.environ.get('CI') and not os.environ.get('GITHUB_ACTIONS') and
            os.access('/dev/kvm', os.R_OK | os.W_OK)):
        boottest_args += ['--accel', 'kvm']
    disk = (None if args.native or args.no_apps_disk or not runnable
            else apps_disk(args.apps, runnable))

    def steps_for(some):
        steps = plan(some, args.wait, disk is not None, args.app_timeout, args.user_password)
        if args.put_runner:
            steps.insert(0, {'put': [os.path.join(TOP, 'Tests/BC/bc-run.sh'), RUNNER]})
        return steps

    native = Native(args, args.native_commit or whole_commit()) if args.native else None
    plan_path = os.path.join(args.apps, 'bc-plan.json')

    def boot(some, log):
        """Boots the image and checks these apps: whether it reached the end."""
        with open(plan_path, 'w') as f:
            json.dump(steps_for(some), f, indent=1)
        return subprocess.run([sys.executable, '-B', BOOTTEST, '--image', args.image,
                               '--gate', 'BC', '--audio', '--bc-plan', plan_path, '--log', log,
                               '--timeout', str(args.timeout)] +
                              (['--data-disk', disk] if disk else []) + boottest_args).returncode == 0

    last = read_results(args.results)
    resume = False
    if not native:
        this, about_path = about(args.image, runnable, args), args.log + '.about'
        if args.resume and os.path.exists(about_path):
            with open(about_path) as f:
                was = json.load(f)
            other = [k for k in this if k != 'machine' and was.get(k) != this[k]]
            resume = not other
            if other:
                print('bc-gate: not resumed, not the same %s' % ', '.join(other), file=sys.stderr)
        with open(about_path, 'w') as f:
            json.dump(this, f, indent=1)
        print('bc-gate: image %s on %s' % (this['image'], this['machine']))
    # Each pass boots the image again: the first pass's log is --log, the
    # others --log with .2, .3 ... A pass's log is its own: a boottest that
    # stops before booting must not leave an earlier run's results to read.
    passes = max(1, args.passes)
    all_rows, product, boot_failed = [], None, False
    for i in range(passes):
        log = args.log if i == 0 else '%s.%d' % (args.log, i + 1)
        kept, k_product, todo = {}, None, runnable
        if resume and os.path.exists(log):
            k_product, kept = parse_log(log)
            todo = left_to_run(runnable, kept, ended(log), k_product, last)
            kept = {n: g for n, g in kept.items() if n not in {a['name'] for a in todo}}
            print('bc-gate: pass %d resumed: %d apps kept, %s to run' % (
                i + 1, len(kept), ', '.join(a['name'] for a in todo) or 'none'))
            log += '.resumed'
        if os.path.exists(log):
            os.remove(log)
        print('bc-gate: pass %d of %d' % (i + 1, passes), file=sys.stderr)
        if native:
            boot_failed = not native.run(steps_for(runnable), log) or boot_failed
        elif todo or not runnable:
            boot_failed = not boot(todo, log) or boot_failed
        p_product, found = parse_log(log) if os.path.exists(log) else (None, {})
        p_product, found = p_product or k_product, dict(kept, **found)
        product = product or p_product
        all_rows.append([judge(app, found.get(app['name']), p_product or product)
                         for app in apps])
    seconds = time.monotonic() - started

    rows, regressions, unstable = [], [], []
    for k, app in enumerate(apps):
        r = combine([pass_rows[k] for pass_rows in all_rows])
        rows.append(r)
        before = last.get(app['name'])
        # Not run because its download failed (the network's doing, not
        # Minkar's; the maintainer's choice, 26 Nov 2026): no regression,
        # and the failed download is still reported below. Told by its
        # stage, not its word: an app above Minkar's version not run reads
        # min-version (LibreOffice in the CI, 28 Nov 2026).
        if before and int(r['stage']) < 0 and fetch.returncode != 0:
            before = None
        if args.retry and less_far(r, before) and app['described']:
            log = '%s.%s-alone' % (args.log, app['name'])
            if os.path.exists(log):
                os.remove(log)
            whole = boot([app], log)
            a_product, found = parse_log(log) if os.path.exists(log) else (None, {})
            alone = judge(app, found.get(app['name']), a_product or product)
            if whole and not less_far(alone, before):
                unstable.append('%s: %s in the pass (%s); alone, %s' % (
                    r['app'], r['result'], r['reason'], alone['result']))
                r['reason'] = 'unstable: alone, %s; %s' % (alone['result'], r['reason'])
                before = None
            else:
                r['reason'] += '; alone, %s: %s' % (alone['result'], alone['reason'])
        if less_far(r, before):
            regressions.append('%s: %s (stage %s) before, %s (stage %s) now: %s' % (
                r['app'], before['result'], before['stage'], r['result'], r['stage'], r['reason']))
        print('bc-gate: %-16s %-12s %s' % (r['app'], r['result'], r['reason'][:110]))

    out = args.results if args.update else (
        args.out or os.path.join(os.path.dirname(os.path.abspath(args.log)), 'bc-results.tsv'))
    write_results(out, rows, product, seconds, commit)
    if args.update:
        here = os.path.dirname(os.path.abspath(args.results))
        write_history(os.path.join(here, HISTORY), rows, last, product, commit)
        write_passes(os.path.join(here, PASSES), all_rows, product, commit)
        if lacking:
            write_libraries(os.path.join(here, LIBRARIES), rows, lacking, commit)
    print('bc-gate: %d apps, %d with a window, %d working (in all %d passes), in %d minutes; '
          'results in %s' % (
              len(rows), sum(r['result'] in ('window', 'works') for r in rows),
              sum(r['result'] == 'works' for r in rows), passes, round(seconds / 60), out))
    for line in unstable:
        print('bc-gate: UNSTABLE %s' % line)
    for line in regressions:
        print('bc-gate: REGRESSION %s' % line, file=sys.stderr)
    if versions:
        print('bc-gate: %d libraries below the compatibility version an app asks for (WARNING '
              'lines above)' % len(versions), file=sys.stderr)
    if fetch.returncode != 0:
        print('bc-gate: some downloads failed (above)', file=sys.stderr)
    if boot_failed:
        print('bc-gate: a boot did not reach the end of the gate', file=sys.stderr)
    return 1 if regressions or boot_failed else 0


if __name__ == '__main__':
    sys.exit(main())
