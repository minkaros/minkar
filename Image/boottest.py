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

"""Boot a Minkar disk image in QEMU and check the serial console.

The gate passes when every --expect marker shows up, in order, before the
timeout; it fails on a --fail marker (a kernel panic by default) or when
QEMU exits first. The full console goes to --log.

Exit status: 0 pass, 1 failure marker or early exit, 2 timeout.

Gates from the architecture plan:
  M0  the kernel prints its first message     (default markers)
  M1  the root volume mounts, PID 1 runs and starts a shell that answers
      a command typed on the console               (--gate M1)
  M2-login  launchd brings up getty; root logs in on the console with a
      password and the shell answers               (--gate M2-login)
  M2  M2-login, then the network: dhcpclient configures en0 (and tells
      configd, whose DNS configuration scutil shows), root logs
      in over ssh from the host with a key, the guest resolves the
      host's name through DNS, and the code integrity policy marks a
      binary of the trust cache as a platform binary and refuses a copy
      re-signed outside it                         (--gate M2)
  M3-swift  M2, then a Swift program in the image runs on the Swift
      runtime in /usr/lib/swift                    (--gate M3-swift)
  W0  M2, then WebKit's dependencies pass their own tests
      (/usr/local/tests/w0, 'bmake w0-tests')    (--gate W0)
  M4  M2, then the window server (started at boot, as _windowserver),
      the minimal loginwindow and the demo's two overlapping AppKit
      windows: the screen matches reference images, again after a window
      is raised and after one is moved; a click and a key reach a window
      as NSEvents, a window is dragged by its title bar (and AppKit is
      told its new frame), also while its app does not answer, and by its
      background once it is movable by it; wsctl shows no frame while
      nothing changes; LaunchServices' session follows a second app. Then
      the menus in the app (MB0): the front app's menu bar, a menu opened
      (its screen against a reference), an item's action, a disabled item
      that does nothing, a Command key equivalent, a context menu on
      Control-click, the app's tags left alone, a status item and its
      menu, and Log Out, which quits the app and starts the session again
                                                   (--gate M4)

For M1 the kernel prints nothing once PID 1 starts, so PID 1 itself
(launchd, or a temporary init) must print USERLAND_MARKER on the console,
and the shell it starts SHELL_MARKER.
"""

import argparse
import gzip
import json
import os
import re
import selectors
import shutil
import socket
import subprocess
import sys
import tempfile
import time

# Printed by PID 1 (BSD/sbin/minkarinit until launchd runs) and by the
# shell it starts; keep in sync with minkarinit.c.
USERLAND_MARKER = 'Minkar: PID 1 running'
SHELL_MARKER = 'Minkar: shell running'


class Send(str):
    """A gate step that types a line on the console instead of waiting."""


class Act(str):
    """A gate step done on the host through QEMU's QMP: "compare [NAME]"
    (the screen against the reference image: --reference, or
    reference/NAME.ppm.gz), "click X Y [ctrl]" (screen pixels; with
    Control held), "drag X1 Y1 X2 Y2" or "key NAME..." (QEMU key codes,
    pressed together). Its result lines are matched by the markers that
    follow."""


class SSH(str):
    """A gate step that runs a command in the guest over ssh from the host.

    It is retried until the connection works (sshd may still be starting);
    its output is matched by the markers that follow, like the console's.
    """


class Put(str):
    """A gate step that copies a file from the host into the guest (scp),
    as "LOCAL\tREMOTE". It runs when it reaches the head of the steps, and
    is retried while the copy fails (sshd may still be starting)."""


# The shell echoes what it is sent, so the answer, not the command, is
# what the next marker matches: "Minkar: 42" only appears in its output.
SHELL_INPUT = [Send('echo "Minkar: $((6 * 7))"'), 'Minkar: 42']

# Console login through launchd, getty, login and PAM (part of gate M2).
# The image needs launchd as PID 1 (INIT=) and a root password
# (ROOT_PASSWORD=), which the test types: --password or $BOOTTEST_PASSWORD.
PASSWORD = Send('%PASSWORD%')

# Network (rest of gate M2): QEMU's DHCP server gives en0 10.0.2.15 and
# forwards the host's --ssh-port to the guest's port 22. The image needs
# the public half of --ssh-key in root's authorized_keys
# (ROOT_AUTHORIZED_KEYS=). configd must have the DNS configuration that
# dhcpclient published (scutil --dns: IPMonitor's dnsinfo, over XPC).
# Name resolution (IPMonitor's resolv.conf, mDNSResponder, getaddrinfo) is
# checked with the host's own name: QEMU forwards the guest's DNS queries
# to the host's resolver, which answers for it without Internet access.
HOSTNAME = '%HOSTNAME%'
SSH_INPUT = [SSH('echo "Minkar ssh: $((6 * 7))"; ipconfig getifaddr en0; '
                 'scutil --dns | grep "nameserver\\[0\\]" | head -1; '
                 'dscacheutil -q host -a name %HOSTNAME%'),
             'Minkar ssh: 42', '10.0.2.15', 'nameserver[0] : 10.0.2.3',
             'name: %HOSTNAME%', 'ip_address: ']

GATES = {
    'M0': ['Darwin Kernel Version'],
    'M1': ['Darwin Kernel Version', 'BSD root:', 'hfs: mounted', USERLAND_MARKER,
           SHELL_MARKER] + SHELL_INPUT,
    'M2-login': ['Darwin Kernel Version', 'BSD root:', 'hfs: mounted',
                 'launchd[1] has started up', 'login:', Send('root'), 'Password:',
                 PASSWORD, 'Welcome to Minkar.'] + SHELL_INPUT,
}
# Code integrity (Docs/ADR/0001-Kernel-Entitlements.md): cstest in the
# trust cache is a platform binary; a copy re-signed outside it with the
# same restricted entitlement is killed at exec (137: SIGKILL), and an
# ad-hoc copy without it is refused by IOHIDSystem as its server.
CS_OUTSIDE = '/usr/local/tests/codesign/outside'
CODESIGN_INPUT = [SSH('dmesg | grep "MinkarCodeIntegrity: trust cache loaded"; '
                      '/usr/local/bin/cstest status; '
                      '%s/cstest-resigned status; echo "boottest: resigned rc=$?"; '
                      '%s/cstest-adhoc hid' % (CS_OUTSIDE, CS_OUTSIDE)),
                  'MinkarCodeIntegrity: trust cache loaded',
                  'valid=1 adhoc=0 signed=1 platform=1',
                  'boottest: resigned rc=137', 'refused']
GATES['M2'] = GATES['M2-login'] + SSH_INPUT + CODESIGN_INPUT
# Gate M3-swift (Phase 3): a Swift program in the image (swift-hello, built
# with the toolchain's swiftc) runs on /usr/lib/swift's runtime.
GATES['M3-swift'] = GATES['M2'] + [
    SSH('ls /usr/lib/swift/libswiftCore.dylib; /usr/local/bin/swift-hello'),
    '/usr/lib/swift/libswiftCore.dylib',
    'swift-hello: Swift 6.0 on Minkar, 3 checks passed']

# Gate M3 (Phase 3): open source command-line tools written for the
# Cocoa API pass their own tests (Tests/M3, in /usr/local/tests/m3 with
# 'bmake m3-tools' before the image): run.sh runs every suite.
GATES['M3'] = GATES['M2'] + [
    SSH('/usr/local/tests/m3/run.sh 2>&1 | grep "^m3: "'),
    'm3: argument-parser/ArgumentParserUnitTests passed',
    'm3: mogenerator/mogeneratorTests passed',
    'm3: swiftformat/SwiftFormatTests passed',
    'm3: tag/tagTests passed',
    'm3: every suite passed']

# Gate W0 (WebKit, Cocoa coverage): WebKit's dependencies pass their own
# tests (Tests/W0, in /usr/local/tests/w0 with 'bmake w0-tests' before the
# image): run.sh runs every library's, in its directory order, which the
# markers below follow.
GATES['W0'] = GATES['M2'] + [
    SSH('/usr/local/tests/w0/run.sh 2>&1 | grep "^w0: "'),
    'w0: brotli passed',
    'w0: expat passed',
    'w0: fontconfig passed',
    'w0: glib-networking passed',
    'w0: glib passed',
    'w0: harfbuzz passed',
    'w0: libepoxy passed',
    'w0: libffi passed',
    'w0: libgcrypt passed',
    'w0: libgpg-error passed',
    'w0: libjpeg passed',
    'w0: libpng passed',
    'w0: libpsl passed',
    'w0: libsoup passed',
    'w0: libtasn1 passed',
    'w0: libwebp passed',
    'w0: libxkbcommon passed',
    'w0: libxml2 passed',
    'w0: libxslt passed',
    'w0: nghttp2 passed',
    'w0: pcre2 passed',
    'w0: every library passed']

# The window server starts at boot, as _windowserver. The screen is
# compared with reference images (--update-reference writes them from a
# good run).
WS_LOG = '/var/log/WindowServer/WindowServer.log'
WS_STARTED = SSH('for i in $(seq 60); do grep -q "^WindowServer: serving" %s 2>/dev/null && '
                 'break; sleep 1; done; cat %s; ps -ax -o user= -o comm= | '
                 'grep "[W]indowServer$" | sed "s/^/boottest: runs as /"' % (WS_LOG, WS_LOG))
WS_DEMO = '/System/Library/CoreServices/WindowServerDemo.app/Contents/MacOS/WindowServerDemo'
REFERENCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'reference',
                         'M4-1.ppm.gz')
# A pixel differs when a channel differs by more than PIXEL_TOLERANCE; the
# screen matches when at most SCREEN_TOLERANCE of its pixels differ.
PIXEL_TOLERANCE = 32
SCREEN_TOLERANCE = 0.005
# Gate M4 (WindowServer plan, WS2 to WS4b): the window server composites
# the demo's two AppKit windows (WindowServerDemo -two); the demo takes
# commands from a file. M4-draw (WS0) and M4-compose (WS2) are part of it.
# Written whole, then renamed: the demo must not read a half-written file.
DEMO_COMMAND = ('echo "%s" > /tmp/ws-demo.cmd.new; mv /tmp/ws-demo.cmd.new /tmp/ws-demo.cmd; '
                'for i in $(seq 100); do '
                '[ -e /tmp/ws-demo.cmd ] || break; sleep 0.1; done; sleep 1; echo "%s"')
GATES['M4'] = GATES['M2'] + [
    WS_STARTED, 'WindowServer: serving org.minkar.WindowServer',
    'boottest: runs as _windowserver',
    SSH('cd /; (nohup %s -two > /tmp/demo.out 2>&1 < /dev/null &); for i in $(seq 60); do '
        'grep -q "^second frame=" /tmp/demo.out && break; sleep 1; done; sleep 3; '
        'grep "frame=" /tmp/demo.out' % WS_DEMO),
    'window frame=200,200,400,322', 'second frame=450,100,300,272',
    Act('compare M4-1'), 'boottest-draw: the screen matches the reference',
    SSH(DEMO_COMMAND % ('raise-blue', 'boottest: raised')), 'boottest: raised',
    Act('compare M4-2'), 'boottest-draw: the screen matches the reference',
    SSH(DEMO_COMMAND % ('move-red 600 400', 'boottest: moved')), 'boottest: moved',
    Act('compare M4-3'), 'boottest-draw: the screen matches the reference',
    # Input (WS3): a click and a key reach the blue window (the middle of
    # its content), and the red one is dragged by its title bar.
    Act('click 399 405'), Act('key a'),
    SSH('sleep 2; grep event /tmp/demo.out'),
    'event mouseDown x=', 'event mouseUp', 'event keyDown keyCode=0 chars=a',
    Act('drag 700 139 600 339'),
    SSH('sleep 2; grep "second moved" /tmp/demo.out | tail -1'),
    'second moved frame=500,200,300,272',
    Act('compare M4-4'), 'boottest-draw: the screen matches the reference',
    # Drag regions (WS4a): the server moves a window from its title bar by
    # itself, while its app does not answer for 8 s; then by its
    # background, once it is movable by it.
    SSH(DEMO_COMMAND % ('busy 8', 'boottest: busy')), 'boottest: busy',
    Act('drag 700 339 650 289'),
    SSH('/usr/local/bin/wsctl windows | grep " 300x272 "; tail -3 %s; tail -4 /tmp/demo.out; '
        '/usr/local/bin/wsctl windows | grep -q " 450,278 300x272 " && '
        'echo "boottest: moved while busy"' % WS_LOG),
    'boottest: moved while busy',
    SSH('for i in $(seq 20); do grep -q "^busy done" /tmp/demo.out && break; sleep 1; done; '
        'sleep 1; grep "second moved" /tmp/demo.out | tail -1'),
    'second moved frame=450,250,300,272',
    SSH(DEMO_COMMAND % ('movable-red', 'boottest: movable')), 'boottest: movable',
    Act('drag 600 400 550 450'),
    SSH('sleep 2; grep "second moved" /tmp/demo.out | tail -1'),
    'second moved frame=400,200,300,272',
    SSH('a=$(/usr/local/bin/wsctl stats | awk \'/^frames/ { print $2 }\'); sleep 2; '
        'b=$(/usr/local/bin/wsctl stats | awk \'/^frames/ { print $2 }\'); '
        '[ "$a" = "$b" ] && echo "boottest: no frame while idle ($a)"'),
    'boottest: no frame while idle',
    # LaunchServices' session (WS4a): a second demo (B, its commands in
    # its own file) launches and comes to the front; the first (A) hears
    # it through NSWorkspace and resigns active. B asks A to activate, and
    # A hears B terminate.
    SSH('cd /; (nohup %s -cmd /tmp/ws-demo-b.cmd > /tmp/demo-b.out 2>&1 < /dev/null &); '
        'for i in $(seq 60); do grep -q "^window frame=" /tmp/demo-b.out && break; sleep 1; '
        'done; sleep 2; b=$(pgrep -n -x WindowServerDemo); grep "^workspace\\|^app " '
        '/tmp/demo.out; grep -q "^workspace launched pid=$b " /tmp/demo.out && '
        'grep -q "^workspace activated pid=$b " /tmp/demo.out && '
        '[ "$(grep "^app " /tmp/demo.out | tail -1)" = "app inactive" ] && '
        'echo "boottest: A saw B launch and come to the front"' % WS_DEMO),
    'boottest: A saw B launch and come to the front',
    SSH('a=$(pgrep -o -x WindowServerDemo); echo "activate $a" > /tmp/ws-demo-b.cmd.new; '
        'mv /tmp/ws-demo-b.cmd.new /tmp/ws-demo-b.cmd; sleep 3; grep "^activate" '
        '/tmp/demo-b.out; [ "$(grep "^app " /tmp/demo.out | tail -1)" = "app active" ] && '
        'echo "boottest: B activated A"'),
    'boottest: B activated A',
    SSH('b=$(pgrep -n -x WindowServerDemo); kill $b; sleep 2; '
        'grep -q "^workspace terminated pid=$b " /tmp/demo.out && '
        'echo "boottest: A saw B terminate"'),
    'boottest: A saw B terminate',
] + [
    # The menus in the app (Atlas.md, MB0): the front app (A) shows its
    # menu bar, alone at the menu bar level.
    SSH('/usr/local/bin/wsctl windows | awk \'$3 == 24 && $4 == "yes" { print $2 }\' | '
        'tr "\\n" " "; a=$(pgrep -o -x WindowServerDemo); '
        '[ "$(/usr/local/bin/wsctl windows | awk \'$3 == 24 && $4 == "yes" { print $2 }\')" = "$a" ] '
        '&& echo "boottest: the front app shows its menu bar"'),
    'boottest: the front app shows its menu bar',
    SSH(DEMO_COMMAND % ('menus', 'boottest: menus added')), 'boottest: menus added',
    # Its Test menu, opened by a click: Alpha (Command-A), Beta (disabled
    # by validation), More.
    Act('click 247 11'), Act('compare M4-menus'), 'boottest-draw: the screen matches the reference',
    Act('click 275 37'),
    SSH('sleep 1; grep -c "^menu alpha" /tmp/demo.out | sed "s/^/boottest: alpha /"'),
    'boottest: alpha 1',
    Act('click 247 11'), Act('click 275 62'), Act('key esc'),
    SSH('sleep 1; echo "boottest: beta $(grep -c "^menu beta" /tmp/demo.out)"'),
    'boottest: beta 0',
    Act('key meta_l a'),
    SSH('sleep 1; grep -c "^menu alpha" /tmp/demo.out | sed "s/^/boottest: alpha /"'),
    'boottest: alpha 2',
    # A context menu on Control-click in the blue window, closed by Escape.
    SSH(DEMO_COMMAND % ('context', 'boottest: context menu set')), 'boottest: context menu set',
    Act('click 300 450 ctrl'),
    SSH('sleep 1; /usr/local/bin/wsctl windows | grep -q " 101 *yes " && '
        'echo "boottest: Control-click opened the context menu"'),
    'boottest: Control-click opened the context menu',
    Act('key esc'),
    # The app's tags are its own.
    SSH(DEMO_COMMAND % ('tags', 'boottest: tags') + '; grep "^tag Alpha" /tmp/demo.out'),
    'tag Alpha 42',
    # A status item, at the right of the menu bar, opens its menu.
    SSH(DEMO_COMMAND % ('statusitem', 'boottest: status item') +
        '; /usr/local/bin/wsctl windows | grep -Eq " 25 +yes +[0-9]+,0 54x22 " && '
        'echo "boottest: the status item is in the menu bar"'),
    'boottest: the status item is in the menu bar',
    Act('click-window 25 54x22'),
    SSH('sleep 1; a=$(pgrep -o -x WindowServerDemo); /usr/local/bin/wsctl windows | '
        'awk -v p=$a \'$2 == p && $3 == 101 && $4 == "yes" && $5 ~ /,23$/ { f = 1 } END { exit !f }\' && '
        'echo "boottest: the status item opened its menu"'),
    'boottest: the status item opened its menu',
    Act('key esc'),
    # Log Out, from the system menu, confirmed: loginwindow asks the apps
    # to quit, ends the session and starts it again.
    Act('click 14 11'), Act('click 100 284'),
    SSH('sleep 2; /usr/local/bin/wsctl windows | grep -Eq " 8 +yes " && '
        'echo "boottest: Log Out asks for confirmation"'),
    'boottest: Log Out asks for confirmation',
    Act('key ret'),
    SSH('sleep 4; tail -4 /var/log/loginwindow.log; '
        'pgrep -x WindowServerDemo >/dev/null || echo "boottest: the app quit"'),
    'session ended', 'boottest: the app quit',
]
# Gate BC (Docs/ROADMAP.md, lane BC): the designated apps' published
# binaries run in the image's desktop session. The apps are downloaded on
# the host by tools/compat/bc-gate.py, which writes the steps for each one
# (copy its archive in, run Tests/BC's runner, see its end) to a JSON file
# given with --bc-plan; that script, not this one, judges the results.
GATES['BC'] = GATES['M2'] + [
    WS_STARTED, 'WindowServer: serving org.minkar.WindowServer',
    SSH('sw_vers -productVersion | sed "s/^/bc: product-version /"'), 'bc: product-version',
]
PUT_ATTEMPTS = 5


def bc_plan(path):
    """The steps of a gate BC plan: [{"put": [local, remote]} | {"ssh": command} |
    {"expect": marker}, ...]."""
    with open(path) as f:
        plan = json.load(f)
    steps = []
    for step in plan:
        if 'put' in step:
            steps.append(Put('%s\t%s' % tuple(step['put'])))
        elif 'ssh' in step:
            steps.append(SSH(step['ssh']))
        else:
            steps.append(step['expect'])
    return steps


def put(args, step):
    local, remote = step.split('\t')
    cmd = ['scp', '-q', '-i', args.ssh_key, '-P', str(args.ssh_port),
           '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=/dev/null',
           '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', '-o', 'LogLevel=ERROR',
           local, 'root@127.0.0.1:%s' % remote]
    for attempt in range(PUT_ATTEMPTS):
        r = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if r.returncode == 0:
            return 'boottest-put: copied %s' % os.path.basename(local)
        time.sleep(5)
    return 'boottest-put: failed to copy %s: %s' % (
        os.path.basename(local), r.stdout.decode('utf-8', 'replace').strip()[-200:])


GATE_FAIL = {
    'M2-login': ['Login incorrect'],
    'M2': ['Login incorrect'],
    # Tests/M3/runner/run-m3.sh ends with "m3: N suites failed" instead of
    # "m3: every suite passed": fail then, not at the timeout.
    'M3': ['Login incorrect', 'suites failed'],
    'M4': ['Login incorrect', 'boottest-draw: the screen differs'],
    'BC': ['Login incorrect', 'boottest-put: failed'],
}
# How long the shell gets to print its prompt before input is sent.
SEND_DELAY = 3
# The password typed, never echoed in the test's own output.
SECRET = [None]
PANIC_MARKERS = ['panic(cpu', 'Kernel panic', 'Debugger called:']
DEFAULT_FAIL = PANIC_MARKERS + ['load_init_program: failed loading', 'Process 1 exec of']
# After a panic the console is read on for the rest of the report (its
# backtrace comes after the marker), up to this many seconds.
PANIC_DRAIN = 30
PANIC_REPORT_END = (b'panic.apple.com', b'Attempting to commit panic log')
PANIC_REPORT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools',
                            'panic-report.py')
ANSI = re.compile(rb'\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][A-Z0-9]|\r')


def accel(args):
    # KVM when the host has it and we may open it, else TCG (as in CI).
    if args.accel != 'auto':
        return args.accel
    return 'kvm' if os.access('/dev/kvm', os.R_OK | os.W_OK) else 'tcg'


# One VM under KVM gets most of the host, so a gate takes as little time
# as it can: its processors up to 16, and its memory but 6 GiB up to 24
# GiB (at least 8 and 12 GiB as before, on a smaller host). Under TCG (CI)
# more processors only slow the emulation down: 2 and 4 GiB. --smp,
# --memory, $BOOTTEST_SMP and $BOOTTEST_MEMORY override.
def host_memory_mib():
    try:
        with open('/proc/meminfo') as f:
            for line in f:
                if line.startswith('MemTotal:'):
                    return int(line.split()[1]) // 1024
    except OSError:
        pass
    return 0


def vm_smp(args):
    if args.smp:
        return str(args.smp)
    if accel(args) != 'kvm':
        return '2'
    return str(min(16, max(8, os.cpu_count() or 8)))


def vm_memory(args):
    if args.memory:
        return args.memory
    if accel(args) != 'kvm':
        return 4096
    return min(24576, max(12288, host_memory_mib() - 6144))


def qemu_command(args, vars_copy):
    # Disks before the image (--extra-disk) take the first AHCI ports, as
    # other operating systems' disks do on a PC: the firmware finds their
    # EFI partitions first.
    disks = []
    for i, extra in enumerate(args.extra_disk or []):
        disks += ['-drive', 'if=none,id=extra%d,format=raw,snapshot=on,file=%s' % (i, extra),
                  '-device', 'ide-hd,drive=extra%d,bus=ahci.%d' % (i, i)]
    port = len(args.extra_disk or [])
    # Data disks (--data-disk) come after the image, on the next ports: a
    # second disk of the same machine (gate BC's apps disk).
    data = []
    for i, extra in enumerate(args.data_disk or []):
        data += ['-drive', 'if=none,id=data%d,format=raw,snapshot=on,file=%s' % (i, extra),
                 '-device', 'ide-hd,drive=data%d,bus=ahci.%d' % (i, port + 1 + i)]
    return [
        args.qemu, '-machine', 'q35', '-accel', accel(args), '-cpu', args.cpu,
        '-smp', vm_smp(args), '-m', str(vm_memory(args)),
        '-drive', 'if=pflash,format=raw,readonly=on,file=%s' % args.ovmf_code,
        '-drive', 'if=pflash,format=raw,file=%s' % vars_copy,
        '-device', 'ahci,id=ahci',
    ] + disks + [
        # The image is never written: tests start from the same state.
        '-drive', 'if=none,id=disk,format=raw,snapshot=on,file=%s' % args.image,
    ] + (['-device', 'nvme,serial=MINKAR0001,drive=disk'] if args.disk == 'nvme' else
         ['-device', 'ide-hd,drive=disk,bus=ahci.%d' % port]) + data + ([] if args.no_rng else [
        # Firmware RNG for the loader; --no-rng leaves it out, as on PCs
        # whose firmware has none (the loader then uses RDRAND).
        '-device', 'virtio-rng-pci',
    ]) + [
        # User-mode network (DHCP from QEMU at 10.0.2.2); the guest's ssh
        # port is forwarded to the host's --ssh-port.
        '-netdev', 'user,id=net0,hostfwd=tcp:127.0.0.1:%d-:22' % args.ssh_port,
        '-device', '%s,netdev=net0' % args.nic,
    ] + ([] if not args.audio else [
        # A sound card, as every PC has: with none an app that plays
        # sound finds no output device (IINA ended an audio file at once).
        # The "none" backend keeps the card's timing and discards its output.
        '-audiodev', 'none,id=snd0',
        '-device', 'ich9-intel-hda,id=hda', '-device', 'hda-duplex,bus=hda.0,audiodev=snd0',
    ]) + ([] if args.vga == 'std' else [
        # virtio-vga: the firmware keeps a framebuffer for the boot console
        # and MinkarVirtioGPU takes over the device, in its preferred size
        # (1024x768, the size gate M4's positions are given in).
        '-vga', 'none', '-device', 'virtio-vga,xres=1024,yres=768',
    ]) + [
        '-serial', 'stdio', '-monitor', 'none', '-display', 'none',
        '-no-reboot',
    ] + ([] if args.qmp is None else [
        # Gate M4: a USB tablet for absolute pointer positions, and QMP
        # to take the screen and inject input.
        '-device', 'qemu-xhci,id=xhci', '-device', 'usb-tablet,bus=xhci.0',
        '-qmp', 'unix:%s,server,nowait' % args.qmp,
    ])


def send_pending(proc, pending, start):
    """Type the Send steps at the head of pending on the serial console."""
    while pending and isinstance(pending[0], Send):
        time.sleep(SEND_DELAY)
        line = pending.pop(0)
        shown = '(password)' if line == SECRET[0] else line
        print('boottest: [%6.1fs] sent: %s' % (time.monotonic() - start, shown),
              file=sys.stderr)
        # A serial terminal ends lines with a carriage return.
        proc.stdin.write(line.encode() + b'\r')
        proc.stdin.flush()


def ssh_command(args, command):
    return ['ssh', '-i', args.ssh_key, '-p', str(args.ssh_port),
            '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=/dev/null',
            '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=10', '-o', 'LogLevel=ERROR',
            'root@127.0.0.1', command]


def drain_panic(proc, sel, console, log, verbose):
    """Reads the console on until the panic report ends (or PANIC_DRAIN)."""
    end = time.monotonic() + PANIC_DRAIN
    while time.monotonic() < end and proc.poll() is None:
        for key, _ in sel.select(timeout=1):
            if key.data != 'console':
                continue
            chunk = os.read(key.fileobj.fileno(), 4096)
            if not chunk:
                return
            console += chunk
            if log:
                log.write(chunk)
                log.flush()
            if verbose:
                sys.stdout.buffer.write(chunk)
                sys.stdout.flush()
            if any(m in console[-8192:] for m in PANIC_REPORT_END):
                # The rest is a line or two: take them too.
                end = min(end, time.monotonic() + 2)


def print_panic_report(args, console):
    """The panic's backtrace with function names (tools/panic-report.py)."""
    if not args.kernel:
        print('boottest: no --kernel: the panic backtrace is not symbolicated', file=sys.stderr)
        return
    with tempfile.NamedTemporaryFile(prefix='minkar-panic-', suffix='.log') as f:
        f.write(bytes(console))
        f.flush()
        cmd = [sys.executable, PANIC_REPORT, '--kernel', args.kernel]
        if args.kexts:
            cmd += ['--kexts', args.kexts]
        r = subprocess.run(cmd + [f.name], capture_output=True, text=True)
    print('boottest: panic report:', file=sys.stderr)
    for line in (r.stdout + r.stderr).splitlines():
        print('boottest: | ' + line, file=sys.stderr)


def qmp(args, *commands):
    """Runs QMP commands (name, arguments) and returns their results."""
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.connect(args.qmp)
    f = s.makefile('rw')
    f.readline()
    results = []
    for name, arguments in (('qmp_capabilities', None),) + commands:
        msg = {'execute': name}
        if arguments is not None:
            msg['arguments'] = arguments
        f.write(json.dumps(msg) + '\n')
        f.flush()
        while True:
            r = json.loads(f.readline())
            if 'return' in r or 'error' in r:
                if 'error' in r:
                    raise RuntimeError('QMP %s: %s' % (name, r['error']))
                results.append(r['return'])
                break
    s.close()
    return results[1:]


def read_ppm(data):
    """Width, height and RGB bytes of a binary PPM (P6, 8 bits)."""
    parts = data.split(b'\n', 3)
    w, h = map(int, parts[1].split())
    return w, h, parts[3]


def act(args, step, tmp):
    """Does an Act step; returns the lines its markers are matched in."""
    words = step.split()
    if words[0] == 'compare':
        name = words[1] if len(words) > 1 else None
        reference = (os.path.join(os.path.dirname(REFERENCE), name + '.ppm.gz') if name
                     else args.reference)
        shot = os.path.join(tmp, 'screen.ppm')
        qmp(args, ('screendump', {'filename': shot}))
        time.sleep(1)
        with open(shot, 'rb') as f:
            data = f.read()
        if args.log:
            shutil.copyfile(shot, args.log + ('.%s' % name if name else '') + '.screen.ppm')
        if args.update_reference:
            os.makedirs(os.path.dirname(reference), exist_ok=True)
            with gzip.open(reference, 'wb') as f:
                f.write(data)
            return ['boottest-draw: the screen matches the reference (written to %s)'
                    % reference]
        with gzip.open(reference, 'rb') as f:
            rw, rh, ref = read_ppm(f.read())
        w, h, px = read_ppm(data)
        if (w, h) != (rw, rh):
            return ['boottest-draw: the screen differs: %dx%d, the reference %dx%d'
                    % (w, h, rw, rh)]
        differ = sum(1 for i in range(0, len(px), 3)
                     if max(abs(px[i + c] - ref[i + c]) for c in range(3)) > PIXEL_TOLERANCE)
        verdict = 'matches' if differ <= SCREEN_TOLERANCE * w * h else 'differs'
        return ['boottest-draw: the screen %s the reference (%d of %d pixels differ)'
                % (verdict, differ, w * h)]
    if words[0] == 'click-window':
        # A window found by its level and size in the window server's list
        # (where it is depends on the session: a status item's place, on
        # the widths of the menu bar's other items), clicked in its middle.
        level, size = words[1], words[2]
        out = subprocess.run(ssh_command(args, '/usr/local/bin/wsctl windows'),
                             capture_output=True, text=True, timeout=30).stdout
        for line in out.splitlines():
            f = line.split()
            if len(f) >= 6 and f[2] == level and f[3] == 'yes' and f[5] == size:
                x, y = map(int, f[4].split(','))
                w, h = map(int, size.split('x'))
                return act(args, 'click %d %d' % (x + w // 2, y + h // 2), tmp)
        return ['boottest-draw: no window at level %s of %s' % (level, size)]
    if words[0] in ('click', 'drag'):
        # The tablet spans 0..32767 on each axis of the screen.
        shot = os.path.join(tmp, 'size.ppm')
        qmp(args, ('screendump', {'filename': shot}))
        time.sleep(1)
        with open(shot, 'rb') as f:
            w, h, _ = read_ppm(f.read())
        numbers = [x for x in words[1:] if x.isdigit()]
        points = [(int(numbers[i]) * 32767 // w, int(numbers[i + 1]) * 32767 // h)
                  for i in range(0, len(numbers) - 1, 2)]

        def send(x, y, down):
            events = [{'type': 'abs', 'data': {'axis': 'x', 'value': x}},
                      {'type': 'abs', 'data': {'axis': 'y', 'value': y}}]
            if down is not None:
                events.append({'type': 'btn', 'data': {'down': down, 'button': 'left'}})
            qmp(args, ('input-send-event', {'events': events}))
            time.sleep(0.5)

        (x, y), (x2, y2) = points[0], points[-1]
        if words[-1] == 'ctrl':
            # Held through the click (the key comes up after hold-time).
            qmp(args, ('send-key', {'keys': [{'type': 'qcode', 'data': 'ctrl'}],
                                    'hold-time': 2500}))
            time.sleep(0.3)
        send(x, y, None)
        send(x, y, True)
        if words[0] == 'drag':
            # In steps, as a hand moves: the window follows each one.
            for k in range(1, 5):
                send(x + (x2 - x) * k // 4, y + (y2 - y) * k // 4, None)
        send(x2, y2, False)
        return ['boottest-draw: %s at %s' % ('dragged' if words[0] == 'drag' else 'clicked',
                                            ' '.join(words[1:]))]
    if words[0] == 'key':
        qmp(args, ('send-key', {'keys': [{'type': 'qcode', 'data': k} for k in words[1:]]}))
        time.sleep(0.5)
        return ['boottest-draw: typed %s' % '+'.join(words[1:])]
    raise ValueError('unknown step: %s' % step)


def run(args):
    expect = list(args.expect or GATES[args.gate])
    if args.gate == 'BC' and not args.expect:
        if not args.bc_plan:
            print('boottest: gate BC needs --bc-plan (tools/compat/bc-gate.py writes it)',
                  file=sys.stderr)
            return 1
        expect += bc_plan(args.bc_plan)
    if PASSWORD in expect:
        if not args.password:
            print('boottest: gate %s needs --password or $BOOTTEST_PASSWORD' % args.gate,
                  file=sys.stderr)
            return 1
        expect = [Send(args.password) if m is PASSWORD else m for m in expect]
    if any(isinstance(m, (SSH, Put)) for m in expect) and not (
            args.ssh_key and os.path.exists(args.ssh_key)):
        print('boottest: gate %s needs --ssh-key or $BOOTTEST_SSH_KEY' % args.gate,
              file=sys.stderr)
        return 1
    if any(HOSTNAME in m for m in expect):
        host = socket.gethostname().split('.')[0]
        try:
            socket.getaddrinfo(host, None)
        except OSError as e:
            print('boottest: gate %s resolves the host name %r in the guest, but the '
                  'host cannot resolve it either: %s' % (args.gate, host, e), file=sys.stderr)
            return 1
        expect = [type(m)(m.replace(HOSTNAME, host)) for m in expect]
    fail = args.fail if args.fail is not None else DEFAULT_FAIL + GATE_FAIL.get(args.gate, [])
    for path in (args.image, args.ovmf_code, args.ovmf_vars):
        if not os.path.exists(path):
            print('boottest: not found: %s' % path, file=sys.stderr)
            return 1

    tmp = tempfile.mkdtemp(prefix='minkar-boottest-')
    args.qmp = os.path.join(tmp, 'qmp.sock') if any(
        isinstance(m, Act) for m in expect) else None
    vars_copy = os.path.join(tmp, 'OVMF_VARS.fd')
    shutil.copyfile(args.ovmf_vars, vars_copy)
    cmd = qemu_command(args, vars_copy)
    print('boottest: ' + ' '.join(cmd), file=sys.stderr)

    log = open(args.log, 'wb') if args.log else None
    console = bytearray()   # the whole console, for a panic report
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT)
    sel = selectors.DefaultSelector()
    sel.register(proc.stdout, selectors.EVENT_READ, 'console')

    start = time.monotonic()
    pending = list(expect)
    partial = {'console': b'', 'ssh': b''}
    ssh = None              # the running ssh, if any
    ssh_retry = 0.0         # when to start ssh again
    status, reason = 2, 'timed out after %ds' % args.timeout

    def start_ssh():
        print('boottest: [%6.1fs] ssh: %s' % (time.monotonic() - start, pending[0]),
              file=sys.stderr)
        p = subprocess.Popen(ssh_command(args, pending[0]), stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        sel.register(p.stdout, selectors.EVENT_READ, 'ssh')
        return p

    def match(text, complete):
        """Checks a line against the failure and expected markers."""
        nonlocal status, reason
        if complete and any(f in text for f in fail):
            status, reason = 1, 'failure marker: %s' % text.strip()
            return
        while pending and not isinstance(pending[0], SSH) and pending[0] in text:
            elapsed = time.monotonic() - start
            print('boottest: [%6.1fs] %s' % (elapsed, pending.pop(0)), file=sys.stderr)
            send_pending(proc, pending, start)

    try:
        while time.monotonic() - start < args.timeout:
            while pending and isinstance(pending[0], Put) and ssh is None and status != 1:
                step = pending.pop(0)
                print('boottest: [%6.1fs] put: %s' % (time.monotonic() - start,
                      step.replace('\t', ' -> ')), file=sys.stderr)
                text = put(args, step)
                print('boottest: [%6.1fs] %s' % (time.monotonic() - start, text),
                      file=sys.stderr)
                if log:
                    log.write(b'put| ' + text.encode() + b'\n')
                    log.flush()
                match(text, True)
            while pending and isinstance(pending[0], Act) and status != 1:
                step = pending.pop(0)
                print('boottest: [%6.1fs] qmp: %s' % (time.monotonic() - start, step),
                      file=sys.stderr)
                for text in act(args, step, tmp):
                    print('boottest: [%6.1fs] %s' % (time.monotonic() - start, text),
                          file=sys.stderr)
                    if log:
                        log.write(b'qmp| ' + text.encode() + b'\n')
                        log.flush()
                    match(text, True)
            if status == 1 or (not pending and expect):
                if not pending:
                    status, reason = 0, 'all %d markers seen' % sum(
                        not isinstance(m, (Send, SSH, Act, Put)) for m in expect)
                break
            if pending and isinstance(pending[0], SSH) and ssh is None and \
                    time.monotonic() >= ssh_retry:
                ssh = start_ssh()
            events = sel.select(timeout=1)
            if not events and proc.poll() is not None:
                status, reason = 1, 'QEMU exited (status %d)' % proc.returncode
                break
            for key, _ in events:
                stream = key.data
                chunk = os.read(key.fileobj.fileno(), 4096)
                if not chunk:
                    if stream == 'console':
                        status, reason = 1, 'QEMU exited (status %s)' % proc.wait()
                        break
                    # ssh ended: if it worked, match its output; else retry.
                    sel.unregister(key.fileobj)
                    rc = ssh.wait()
                    ssh = None
                    out, partial['ssh'] = partial['ssh'], b''
                    if log:
                        log.write(b''.join(b'ssh| ' + l + b'\n' for l in out.splitlines()))
                        log.flush()
                    if rc != 0:
                        print('boottest: [%6.1fs] ssh failed (%d): %s' % (
                            time.monotonic() - start, rc,
                            out.decode('utf-8', 'replace').strip()[-200:]),
                            file=sys.stderr)
                        ssh_retry = time.monotonic() + 5
                        continue
                    pending.pop(0)
                    for text in ANSI.sub(b'', out).split(b'\n'):
                        match(text.decode('utf-8', 'replace'), True)
                    continue
                if stream == 'ssh':
                    partial['ssh'] += chunk     # matched when ssh exits
                    continue
                console += chunk
                if log:
                    log.write(chunk)
                    log.flush()
                if args.verbose:
                    sys.stdout.buffer.write(chunk)
                    sys.stdout.flush()
                buf = partial[stream] + ANSI.sub(b'', chunk)
                *lines, partial[stream] = buf.split(b'\n')
                for text in lines:
                    match(text.decode('utf-8', 'replace'), True)
                    if status == 1:
                        break
                if status != 1:
                    match(partial[stream].decode('utf-8', 'replace'), False)
                if status == 1 or not pending:
                    break
            if status == 1 or not pending:
                if not pending:
                    status, reason = 0, 'all %d markers seen' % sum(
                        not isinstance(m, (Send, SSH, Act, Put)) for m in expect)
                break
        if status == 1 and any(m in reason for m in PANIC_MARKERS):
            drain_panic(proc, sel, console, log, args.verbose)
    finally:
        if ssh is not None and ssh.poll() is None:
            ssh.kill()
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.kill()
        if log:
            log.close()
        shutil.rmtree(tmp, ignore_errors=True)

    verdict = {0: 'PASS', 1: 'FAIL', 2: 'TIMEOUT'}[status]
    print('boottest: %s: %s' % (verdict, reason), file=sys.stderr)
    if status == 1 and any(m in reason for m in PANIC_MARKERS):
        print_panic_report(args, console)
    if pending and status != 0:
        print('boottest: not seen: %s' % ', '.join(p for p in pending
                                                  if not isinstance(p, (Send, Act, Put))),
              file=sys.stderr)
    return status


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument('--image', required=True)
    p.add_argument('--gate', choices=sorted(GATES), default='M0')
    p.add_argument('--expect', action='append',
                   help='marker that must appear, in order (repeatable; overrides --gate)')
    p.add_argument('--fail', action='append', help='marker that fails the test (repeatable)')
    p.add_argument('--password', default=os.environ.get('BOOTTEST_PASSWORD'),
                   help='root password for login gates (default: $BOOTTEST_PASSWORD)')
    p.add_argument('--timeout', type=int, default=900, help='seconds')
    p.add_argument('--log', help='write the whole console here')
    p.add_argument('--kernel', default=os.environ.get('BOOTTEST_KERNEL'),
                   help='the unstripped kernel of the image: a panic is then printed with '
                        'function names (or $BOOTTEST_KERNEL)')
    p.add_argument('--kexts', default=os.environ.get('BOOTTEST_KEXTS'),
                   help="a directory with the image's kexts, for frames in kexts")
    p.add_argument('--verbose', action='store_true', help='echo the console')
    p.add_argument('--qemu', default='qemu-system-x86_64')
    # Not "max": under TCG it reports an AMD family the kernel panics on.
    # Ivy Bridge: Minkar requires AVX (Docs/Hardware.md); TCG emulates it
    # from QEMU 7.2 on, an older one drops it with a warning. With the
    # TSC deadline timer, as the PCs Minkar runs on have: without it the
    # kernel's local APIC timer fires short timers three times late.
    p.add_argument('--cpu', default='IvyBridge,+tsc-deadline')
    # TCG by default: on CI runners /dev/kvm opens too, and the kernel
    # does not boot under their KVM yet (it does under KVM nested in
    # VMware); ask for kvm or auto where it is known to work.
    p.add_argument('--accel', default=os.environ.get('BOOTTEST_ACCEL', 'tcg'),
                   choices=['auto', 'kvm', 'tcg'],
                   help='kvm, tcg, or auto: kvm when /dev/kvm can be opened '
                        '(default: $BOOTTEST_ACCEL or tcg)')
    p.add_argument('--extra-disk', action='append',
                   help='raw disk attached before the image (repeatable)')
    p.add_argument('--data-disk', action='append',
                   help='raw disk attached after the image, read-only (repeatable)')
    p.add_argument('--disk', choices=['ahci', 'nvme'],
                   default=os.environ.get('BOOTTEST_DISK', 'ahci'),
                   help='how the image is attached: a SATA disk on AHCI, or an '
                        'NVMe SSD (default: $BOOTTEST_DISK or ahci)')
    p.add_argument('--audio', action='store_true',
                   default=os.environ.get('BOOTTEST_AUDIO') == 'yes',
                   help='a sound card (Intel HDA, its output discarded), as a PC has; '
                        'gate BC boots with one (default: $BOOTTEST_AUDIO = yes)')
    p.add_argument('--no-rng', action='store_true',
                   help='no virtio-rng: firmware without EFI_RNG_PROTOCOL')
    # A count, or a QEMU topology (e.g. 24,sockets=1,cores=12,threads=2).
    p.add_argument('--smp', default=os.environ.get('BOOTTEST_SMP'),
                   help='processors (default: $BOOTTEST_SMP, or the host\'s up to 16 under KVM, 2 under TCG)')
    p.add_argument('--memory', type=int, default=int(os.environ.get('BOOTTEST_MEMORY', 0)),
                   help='MiB (default: $BOOTTEST_MEMORY, or the host\'s but 6 GiB up to 24 GiB under KVM, 4096 under TCG)')
    p.add_argument('--ssh-key', default=os.environ.get('BOOTTEST_SSH_KEY'),
                   help='private key ssh steps log in with (default: $BOOTTEST_SSH_KEY)')
    p.add_argument('--vga', choices=['std', 'virtio'],
                   default=os.environ.get('BOOTTEST_VGA', 'std'),
                   help='display device: the standard VGA (the firmware framebuffer '
                        'only) or virtio-vga (default: $BOOTTEST_VGA or std)')
    p.add_argument('--nic', default='e1000e',
                   help='QEMU network device: e1000e (82574L, MSI) or e1000 (82540EM, INTx)')
    p.add_argument('--ssh-port', type=int,
                   default=int(os.environ.get('BOOTTEST_SSH_PORT', '2222')),
                   help='host port forwarded to the guest\'s port 22')
    p.add_argument('--reference', default=REFERENCE,
                   help='reference screen for gate M4\'s first compare (gzip-compressed PPM)')
    p.add_argument('--update-reference', action='store_true',
                   help='gate M4: write the screens to their '
                        'references instead of comparing them (from a run checked by hand)')
    p.add_argument('--bc-plan', help="gate BC: the apps' steps, from tools/compat/bc-gate.py")
    p.add_argument('--ovmf-code', default='/usr/share/OVMF/OVMF_CODE_4M.fd')
    p.add_argument('--ovmf-vars', default='/usr/share/OVMF/OVMF_VARS_4M.fd')
    args = p.parse_args(argv)
    SECRET[0] = args.password
    return run(args)


if __name__ == '__main__':
    sys.exit(main())
