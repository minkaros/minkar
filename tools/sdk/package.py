#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
"""The SDK's archive, for building applications outside the tree.

  package.py VERSION SDKROOT TOOLCHAIN OUT
  package.py --directory VERSION SDKROOT TOOLCHAIN OUT

SDKROOT is a build's Minkar.sdk, made from this checkout; TOOLCHAIN the
Default.xctoolchain it was built with; OUT the directory for the archive.
Writes minkar-sdk-VERSION.tar.xz and SHA256SUMS. In the archive:

  Minkar.sdk/  the public interface only: the frameworks' headers and
               module maps, usr/include, Swift's textual interfaces, and
               for each library a text stub (.tbd) in its place
  mk/          the build rules of applications (minkar.app.mk and those
               it includes)
  bin/         codesign.py, which signs ad hoc; it holds no key
  LICENSE-minkar, LICENSE-ravynOS, LICENSE-swift, NOTICE, TRADEMARKS.md
  BUILDINFO    version, commit, deployment target, toolchain, and the
               exact version of Swift the interfaces are for
  MANIFEST     the SHA-256 of every file, and the target of every link

What stays out: PrivateHeaders, PrivateFrameworks, usr/local, programs,
static libraries, the kernel's framework, and the parts of the system
that are not interface (codecs, WebKit's processes, Python, Ruby). A
library that a public one re-exports has its stub, and nothing else.

Swift's modules (Swift, Foundation, AppKit...) come from the toolchain's
resource directory, where the build puts them: their textual interfaces,
never the compiled modules, which only the compiler that made them reads;
and what the interfaces need from there (the shims' headers, the API
notes). minkar.sdk.mk says how the compiler finds them.

With --directory the same content is left in OUT, not archived, from the
checkout as it is: what Minkar's own build makes its apps with (Apps/). A
file that did not change keeps its date.

HEAD must be clean, and the archive depends only on the commit: names
sorted, no owners, the commit's date. tools/check/sdk-check.py reads the
result before it is archived.
"""

import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile

TOP = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CHECK = os.path.join(TOP, 'tools', 'check', 'sdk-check.py')
MACHO = b'\xcf\xfa\xed\xfe'
FRAMEWORKS = 'System/Library/Frameworks'

# Frameworks that are not for applications: the kernel's headers, and the
# drawing library under CoreGraphics (Minkar's own, not an interface).
NO_FRAMEWORK = {'Kernel.framework', 'Onyx2D.framework'}
# Libraries that are parts of the system, not interface.
NO_LIBRARY = re.compile(r'^(libgallium|libpython|libruby|libpmenergy|libpmsample|libauditd|librpcsvc)')
# Under usr/include: other languages' own headers, and the kernel's.
NO_INCLUDE = re.compile(r'^(python[0-9.]*|ruby-[0-9.]*|exclavekit|Private)$')
# Kept of a framework's Modules: textual only.
MODULES = re.compile(r'\.(modulemap|swiftinterface|apinotes)$')


def swift_interface(rel):
    return rel.endswith('.swiftinterface') and '.private.' not in rel and '.package.' not in rel


def fail(message):
    sys.exit('package.py: ' + message)


def git(*args):
    return subprocess.run(['git', '-c', 'safe.directory=*', '-C', TOP, *args], check=True,
                          capture_output=True, text=True).stdout.strip()


def is_macho(path):
    with open(path, 'rb') as f:
        return f.read(4) == MACHO


def copy(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst)
    os.chmod(dst, 0o644)


def link(target, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    os.symlink(target, dst)


def copy_tree(src, dst, keep=lambda rel: True):
    """Files, and links inside the tree; empty directories stay out."""
    for base, dirs, files in os.walk(src):
        dirs.sort()
        for name in sorted(files + [d for d in dirs if os.path.islink(os.path.join(base, d))]):
            path = os.path.join(base, name)
            rel = os.path.relpath(path, src)
            if not keep(rel):
                continue
            if os.path.islink(path):
                link(os.readlink(path), os.path.join(dst, rel))
            else:
                copy(path, os.path.join(dst, rel))


class Stage:
    def __init__(self, sdkroot, toolchain, out):
        self.src, self.out = sdkroot, out
        self.readtapi = os.path.join(toolchain, 'usr/bin/llvm-readtapi')
        self.resources = os.path.join(toolchain, 'usr/lib/swift')

    def stub(self, rel):
        """The stub of the library at rel, beside where it would be."""
        base = rel[:-len('.dylib')] if rel.endswith('.dylib') else rel
        dst = os.path.join(self.out, base + '.tbd')
        if not os.path.exists(dst):
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            subprocess.run([self.readtapi, '-stubify', '--filetype=tbd-v4',
                            os.path.join(self.src, rel), '-o', dst], check=True)
        return dst

    def framework(self, rel):
        src = os.path.join(self.src, rel)
        name = os.path.basename(rel)[:-len('.framework')]
        versions = os.path.join(src, 'Versions')
        if not os.path.isdir(versions):
            fail('%s has no Versions' % rel)
        current = os.path.basename(os.path.realpath(os.path.join(versions, 'Current')))
        here = os.path.join(versions, current)
        out = os.path.join(self.out, rel)
        found = []
        for part in ('Headers', 'Modules'):
            keep = (lambda r: True) if part == 'Headers' else (
                lambda r: MODULES.search(r) and '.private.' not in r and '_private.' not in r)
            if os.path.isdir(os.path.join(here, part)):
                copy_tree(os.path.realpath(os.path.join(here, part)),
                          os.path.join(out, 'Versions', current, part), keep)
                if os.path.isdir(os.path.join(out, 'Versions', current, part)):
                    found.append(part)
        inner = os.path.join(here, 'Frameworks')
        if os.path.isdir(inner):
            for f in sorted(os.listdir(inner)):
                if f.endswith('.framework'):
                    self.framework(os.path.relpath(os.path.join(inner, f), self.src))
            found.append('Frameworks')
        binary = os.path.join(here, name)
        if os.path.exists(binary) and is_macho(os.path.realpath(binary)):
            self.stub(os.path.relpath(os.path.join(os.path.realpath(here), name), self.src))
            found.append(name + '.tbd')
        if not found:
            return
        link(current, os.path.join(out, 'Versions', 'Current'))
        for part in found:
            link('Versions/Current/' + part, os.path.join(out, part))

    def libraries(self):
        lib = os.path.join(self.src, 'usr/lib')
        for name in sorted(os.listdir(lib)):
            path = os.path.join(lib, name)
            if not name.endswith('.dylib') or NO_LIBRARY.match(name):
                continue
            if os.path.islink(path):
                target = os.readlink(path)
                if os.path.exists(path) and target.endswith('.dylib') and '/' not in target:
                    link(target[:-len('.dylib')] + '.tbd',
                         os.path.join(self.out, 'usr/lib', name[:-len('.dylib')] + '.tbd'))
                elif os.path.exists(path):
                    # libm, libpthread... are libSystem by another name.
                    real = os.path.relpath(os.path.realpath(path), os.path.realpath(lib))
                    link(real[:-len('.dylib')] + '.tbd',
                         os.path.join(self.out, 'usr/lib', name[:-len('.dylib')] + '.tbd'))
                    self.stub('usr/lib/' + real)
            elif is_macho(path):
                self.stub('usr/lib/' + name)
        swift = os.path.join(lib, 'swift')
        for name in sorted(os.listdir(swift)):
            if name.endswith('.dylib'):
                self.stub('usr/lib/swift/' + name)

    def swift(self):
        """Swift's modules, as text, and their support files."""
        out = os.path.join(self.out, 'usr/lib/swift')
        found = []
        for name in sorted(os.listdir(os.path.join(self.resources, 'macosx'))):
            if name.endswith('.swiftmodule'):
                src = os.path.join(self.resources, 'macosx', name)
                copy_tree(src, os.path.join(out, name), swift_interface)
                if not os.path.isdir(os.path.join(out, name)):
                    fail('%s has no textual interface' % name)
                found.append(name)
        if 'Swift.swiftmodule' not in found:
            fail("the toolchain does not have Swift's modules: is it the build's?")
        for part in ('shims', 'apinotes'):
            copy_tree(os.path.join(self.resources, part), os.path.join(out, part))
        copy(os.path.join(self.resources, 'module.modulemap'), os.path.join(out, 'module.modulemap'))

    def swift_version(self):
        """The one version of Swift every interface was made by."""
        found = set()
        for base, _, files in os.walk(self.out):
            for name in files:
                if name.endswith('.swiftinterface'):
                    with open(os.path.join(base, name)) as f:
                        m = re.search(r'^// swift-compiler-version: Swift version (\S+ \(\S+\))', f.read(4096), re.M)
                    found.add(m.group(1) if m else '%s has none' % name)
        if len(found) != 1:
            fail("Swift's interfaces are not all of one version: " + ', '.join(sorted(found)))
        return found.pop()

    def reexported(self):
        """Stubs of what the stubs re-export, until there is nothing new."""
        while True:
            missing = set()
            for base, _, files in os.walk(self.out):
                for name in files:
                    path = os.path.join(base, name)
                    if name.endswith('.tbd') and not os.path.islink(path):
                        for lib in reexports(path):
                            rel = lib.lstrip('/')
                            stub = rel[:-len('.dylib')] if rel.endswith('.dylib') else rel
                            if not os.path.exists(os.path.join(self.out, stub + '.tbd')):
                                missing.add(rel)
            if not missing:
                return
            for rel in sorted(missing):
                if not os.path.exists(os.path.join(self.src, rel)):
                    fail('%s is re-exported, and the SDK does not have it' % rel)
                self.stub(rel)

    def sdk(self):
        for name in ('SDKSettings.json', 'SDKSettings.plist', 'Entitlements.plist'):
            copy(os.path.join(self.src, name), os.path.join(self.out, name))
        include = os.path.join(self.src, 'usr/include')
        copy_tree(include, os.path.join(self.out, 'usr/include'),
                  lambda rel: not NO_INCLUDE.match(rel.split('/')[0]))
        for name in sorted(os.listdir(os.path.join(self.src, FRAMEWORKS))):
            if name.endswith('.framework') and name not in NO_FRAMEWORK:
                self.framework(os.path.join(FRAMEWORKS, name))
        self.libraries()
        self.swift()
        self.reexported()


def reexports(stub):
    with open(stub) as f:
        text = f.read()
    m = re.search(r'^reexported-libraries:\n(.*?)(?=^\S)', text, re.M | re.S)
    return re.findall(r"'?(/[^',\s\]]+)'?", m.group(1)) if m else []


def rules(out):
    """minkar.app.mk, sys.mk and what they include, as the tree has them."""
    mk = os.path.join(TOP, 'BSD/share/mk')
    todo, done = ['sys.mk', 'minkar.app.mk', 'minkar.sdk.mk'], set()
    while todo:
        name = todo.pop()
        if name in done or not os.path.exists(os.path.join(mk, name)):
            continue
        done.add(name)
        copy(os.path.join(mk, name), os.path.join(out, name))
        with open(os.path.join(mk, name)) as f:
            todo += re.findall(r'^\.\s*[-sd]?include\s+["<]([\w.-]+\.mk)[">]', f.read(), re.M)


def manifest(root):
    lines = []
    for base, dirs, files in os.walk(root):
        for name in files + [d for d in dirs if os.path.islink(os.path.join(base, d))]:
            path = os.path.join(base, name)
            rel = os.path.relpath(path, root)
            if os.path.islink(path):
                lines.append('link   %s -> %s' % (rel, os.readlink(path)))
            else:
                with open(path, 'rb') as f:
                    lines.append('%s  %s' % (hashlib.sha256(f.read()).hexdigest(), rel))
    return '\n'.join(sorted(lines, key=lambda line: line.split(None, 1)[1])) + '\n'


def fill(root, version, sdkroot, toolchain, commit):
    """The SDK's directory, all of it."""
    with open(os.path.join(TOP, 'tools/toolchain/MANIFEST.bin')) as f:
        pinned = re.search(r'^version\s+(\S+)', f.read(), re.M).group(1)
    with open(os.path.join(sdkroot, 'SDKSettings.json')) as f:
        target = re.search(r'"DefaultDeploymentTarget": "([^"]+)"', f.read()).group(1)
    stage = Stage(sdkroot, toolchain, os.path.join(root, 'Minkar.sdk'))
    stage.sdk()
    rules(os.path.join(root, 'mk'))
    copy(os.path.join(TOP, 'Developer/codesign/codesign.py'), os.path.join(root, 'bin/codesign.py'))
    for f in ('LICENSE-minkar', 'LICENSE-ravynOS', 'NOTICE', 'TRADEMARKS.md'):
        copy(os.path.join(TOP, f), os.path.join(root, f))
    copy(os.path.join(toolchain, 'usr/share/swift/LICENSE.txt'), os.path.join(root, 'LICENSE-swift'))
    with open(os.path.join(root, 'BUILDINFO'), 'w') as f:
        f.write('version %s\ncommit %s\ntarget %s\ntoolchain %s\nswift %s\n'
                % (version, commit, target, pinned, stage.swift_version()))
    text = manifest(root)
    with open(os.path.join(root, 'MANIFEST'), 'w') as f:
        f.write(text)


def directory(version, sdkroot, toolchain, out):
    try:
        commit = git('rev-parse', 'HEAD') + (' with changes' if git('status', '--porcelain', '-uno') else '')
    except (OSError, subprocess.CalledProcessError):
        commit = 'unknown'
    os.makedirs(out, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=os.path.dirname(out)) as work:
        fill(work, version, sdkroot, toolchain, commit)
        os.chmod(work, 0o755)
        subprocess.run(['rsync', '-rlc', '--delete', work + '/', out + '/'], check=True)


def main():
    args = sys.argv[1:]
    unpacked = args[:1] == ['--directory']
    args = args[unpacked:]
    if len(args) != 4:
        sys.exit('usage: package.py [--directory] VERSION SDKROOT TOOLCHAIN OUT')
    version = args[0]
    sdkroot, toolchain, out = (os.path.realpath(p) for p in args[1:])
    if unpacked:
        return directory(version, sdkroot, toolchain, out)
    if git('status', '--porcelain'):
        fail('the checkout has changes')
    os.makedirs(out, exist_ok=True)
    name = 'minkar-sdk-' + version
    with tempfile.TemporaryDirectory() as work:
        root = os.path.join(work, name)
        fill(root, version, sdkroot, toolchain, git('rev-parse', 'HEAD'))
        # The same modes whatever the umask.
        for base, _, files in os.walk(root):
            os.chmod(base, 0o755)
            for f in files:
                if not os.path.islink(os.path.join(base, f)):
                    os.chmod(os.path.join(base, f), 0o644)
        hosts = [sdkroot, toolchain, TOP, out, os.path.expanduser('~') + '/']
        hosts += {'/%s/' % p.split('/')[1] for p in hosts[:4]
                  if p.split('/')[1] not in ('usr', 'home', 'tmp', 'opt', 'var', 'bin', 'lib', 'etc')}
        subprocess.run([sys.executable, '-B', CHECK, '--archive', root, '--toolchain', toolchain,
                        *[a for h in hosts for a in ('--host-path', h)]], check=True)
        archive = os.path.join(out, name + '.tar.xz')
        with open(archive + '.new', 'wb') as f:
            tar = subprocess.Popen(['tar', '-C', work, '--sort=name', '--owner=0', '--group=0',
                                    '--numeric-owner', '--format=gnu',
                                    '--mtime=' + git('log', '-1', '--format=%cI'), '-cf', '-', name],
                                   stdout=subprocess.PIPE)
            # Several threads: the blocks, and so the archive, are the same
            # whatever their number, but not with one.
            subprocess.run(['xz', '-T4', '-9'], stdin=tar.stdout, stdout=f, check=True)
            if tar.wait():
                fail('tar failed')
        os.replace(archive + '.new', archive)
    with open(archive, 'rb') as f:
        line = '%s  %s\n' % (hashlib.sha256(f.read()).hexdigest(), os.path.basename(archive))
    with open(os.path.join(out, 'SHA256SUMS'), 'w') as f:
        f.write(line)
    print(line, end='')


if __name__ == '__main__':
    main()
