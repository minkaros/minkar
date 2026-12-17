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

"""Ad-hoc code signing for 64-bit Mach-O files, with entitlements.

A subset of macOS codesign(1) for the build host:

    codesign -s - [-f] [-i identifier] [--entitlements file.plist]
             [--options runtime,library,kill,hard,restrict] [--timestamp[=none]] file...
    codesign --verify [-v] file...
    codesign -d --entitlements - file

The signature is an embedded SuperBlob with a SHA-256 CodeDirectory
(version 0x20400), an empty requirements set and, when given, the XML
entitlements, which the kernel reads through IOUserClient entitlement
checks. Ad-hoc signatures carry no certificate.

A bundle's main executable (Contents/MacOS/NAME) also seals the bundle's
resources: Contents/_CodeSignature/CodeResources lists every file's
SHA-256 (and, for the legacy list, SHA-1) by the resource rules of the
reference's open-source libsecurity_codesigning (BundleDiskRep's default
rules, APSL), and its hash goes in the CodeDirectory's resource slot.
"""

import hashlib
import os
import plistlib
import re
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
MH_EXECUTE = 0x2
LC_SEGMENT_64 = 0x19
LC_CODE_SIGNATURE = 0x1D

CSMAGIC_REQUIREMENTS = 0xFADE0C01
CSMAGIC_CODEDIRECTORY = 0xFADE0C02
CSMAGIC_EMBEDDED_SIGNATURE = 0xFADE0CC0
CSMAGIC_EMBEDDED_ENTITLEMENTS = 0xFADE7171

CSSLOT_CODEDIRECTORY = 0
CSSLOT_INFOSLOT = 1
CSSLOT_REQUIREMENTS = 2
CSSLOT_RESOURCEDIR = 3
CSSLOT_ENTITLEMENTS = 5
SPECIAL_SLOTS = 5               # slots 1 (Info.plist) to 5 (entitlements)

CS_ADHOC = 0x2
# --options: what the signed code asks of the kernel.
CS_OPTIONS = {'hard': 0x100, 'kill': 0x200, 'restrict': 0x800, 'library': 0x2000, 'runtime': 0x10000}
CS_SUPPORTSEXECSEG = 0x20400
CS_HASHTYPE_SHA256 = 2
CS_EXECSEG_MAIN_BINARY = 0x1
HASH_SIZE = 32
PAGE_SHIFT = 12
PAGE_SIZE = 1 << PAGE_SHIFT
CD_HEADER_SIZE = 88             # CodeDirectory fields through execSegFlags


class SignError(Exception):
    pass


def bundle_info_plist(path):
    """Info.plist of the bundle whose main executable is path, if any."""
    contents = os.path.dirname(os.path.dirname(os.path.abspath(path)))
    if os.path.basename(contents) != 'Contents':
        return None
    info = os.path.join(contents, 'Info.plist')
    return info if os.path.isfile(info) else None


# The default resource rules of a bundle with a Resources directory
# (libsecurity_codesigning's BundleDiskRep::defaultResourceRules, APSL):
# pattern -> True or {weight, optional, omit, nested}.
RESOURCE_RULES = {
    '^version.plist$': True,
    '^Resources/': True,
    '^Resources/.*\\.lproj/': {'optional': True, 'weight': 1000.0},
    '^Resources/Base\\.lproj/': {'weight': 1010.0},
    '^Resources/.*\\.lproj/locversion.plist$': {'omit': True, 'weight': 1100.0},
}
RESOURCE_RULES2 = {
    '^.*': True,
    '^[^/]+$': {'nested': True, 'weight': 10.0},
    '^(Frameworks|SharedFrameworks|PlugIns|Plug-ins|XPCServices|Helpers|MacOS|Library/(Automator|Spotlight|LoginItems))/':
        {'nested': True, 'weight': 10.0},
    '.*\\.dSYM($|/)': {'weight': 11.0},
    '^(.*/)?\\.DS_Store$': {'omit': True, 'weight': 2000.0},
    '^Info\\.plist$': {'omit': True, 'weight': 20.0},
    '^version\\.plist$': {'weight': 20.0},
    '^embedded\\.provisionprofile$': {'weight': 20.0},
    '^PkgInfo$': {'omit': True, 'weight': 20.0},
    '^Resources/': {'weight': 20.0},
    '^Resources/.*\\.lproj/': {'optional': True, 'weight': 1000.0},
    '^Resources/Base\\.lproj/': {'weight': 1010.0},
    '^Resources/.*\\.lproj/locversion.plist$': {'omit': True, 'weight': 1100.0},
}


def best_rule(rules, exclusions, relpath):
    """The rule that applies to relpath (the highest weight among those
    that match), as a dict; 'exclude' for an excluded path; None if none
    matches."""
    for pattern in exclusions:
        if re.search(pattern, relpath):
            return 'exclude'
    best = None
    for pattern, value in rules.items():
        if re.search(pattern, relpath):
            rule = value if isinstance(value, dict) else {}
            weight = rule.get('weight', 1)
            if best is None or weight > best[0]:
                best = (weight, rule)
    return best[1] if best else None


CPU_TYPE_X86_64 = 0x01000007
CS_HASHTYPE_DIGESTS = {1: hashlib.sha1, 2: hashlib.sha256, 3: hashlib.sha256, 4: hashlib.sha384}


def macho_slices(data):
    """[(cputype, bytes)] of a thin Mach-O or of each slice of a universal one."""
    magic = struct.unpack_from('>I', data, 0)[0] if len(data) >= 8 else 0
    if magic in (0xcafebabe, 0xcafebabf):
        count = struct.unpack_from('>I', data, 4)[0]
        slices = []
        for i in range(count):
            if magic == 0xcafebabe:
                cputype, _, offset, size, _ = struct.unpack_from('>iiIII', data, 8 + 20 * i)
            else:
                cputype, _, offset, size, _, _ = struct.unpack_from('>iiQQII', data, 8 + 32 * i)
            slices.append((cputype & 0xffffffff, data[offset:offset + size]))
        return slices
    if len(data) < 8:
        raise SignError('not a Mach-O file')
    return [(struct.unpack_from('<I', data, 4)[0], data)]


def slice_cdhash(data):
    """A thin Mach-O's cdhash: the hash of its strongest CodeDirectory (the
    primary one or an alternate), by that CodeDirectory's own hash type,
    truncated to 20 bytes."""
    _, _, blobs = read_signature_data(data)
    best = None
    for slot in [CSSLOT_CODEDIRECTORY] + list(range(0x1000, 0x1005)):
        cd = blobs.get(slot)
        if cd is None or len(cd) < 38:
            continue
        hash_type = cd[37]
        if hash_type in CS_HASHTYPE_DIGESTS and (best is None or hash_type > best[0]):
            best = (hash_type, cd)
    if best is None:
        raise SignError('no CodeDirectory with a known hash type')
    return CS_HASHTYPE_DIGESTS[best[0]](best[1]).digest()[:20]


def code_signature_cdhash(path):
    """The cdhash of signed code (of its x86_64 slice if it is universal)."""
    return code_seal(path)['cdhash']


def code_seal(path):
    """How a bundle seals nested code (a file, or a bundle's executable):
    the cdhash of its x86_64 slice (the first slice if there is none),
    and a requirement any of its slices satisfies."""
    with open(main_executable(path), 'rb') as f:
        data = f.read()
    hashes = []
    for cputype, piece in macho_slices(data):
        try:
            hashes.append((cputype, slice_cdhash(piece)))
        except SignError:
            raise SignError('%s is not signed code' % path)
    primary = next((h for c, h in hashes if c == CPU_TYPE_X86_64), hashes[0][1])
    requirement = ' or '.join('cdhash H"%s"' % h.hex() for _, h in hashes)
    return {'cdhash': primary, 'requirement': requirement}


def resource_seal(contents, executable):
    """The CodeResources property list of the bundle whose Contents
    directory is contents, its main executable left out."""
    exclusions = ['^_CodeSignature$', '^CodeResources$', '^_MASReceipt$',
                  '^' + re.escape(os.path.relpath(executable, contents)) + '$']
    files, files2 = {}, {}
    for root, dirs, names in os.walk(contents):
        dirs.sort()
        rel_root = os.path.relpath(root, contents)
        rel_root = '' if rel_root == '.' else rel_root + '/'
        for d in list(dirs):
            rule = best_rule(RESOURCE_RULES2, exclusions, rel_root + d)
            full = os.path.join(root, d)
            if rule == 'exclude':
                dirs.remove(d)
            elif os.path.islink(full):
                dirs.remove(d)
                names.append(d)
            elif rule and rule.get('nested') and '.' in d:
                # A nested bundle (a framework, plug-in, helper or XPC
                # service), signed before this one: sealed as code.
                dirs.remove(d)
                seal = code_seal(full)
                if rule.get('optional'):
                    seal['optional'] = True
                files2[rel_root + d] = seal
        for name in sorted(names):
            rel = rel_root + name
            full = os.path.join(root, name)
            rule = best_rule(RESOURCE_RULES2, exclusions, rel)
            if rule is None or rule == 'exclude' or rule.get('omit'):
                continue
            if os.path.islink(full):
                seal = {'symlink': os.readlink(full)}
            elif rule.get('nested'):
                # Code beside the main executable: its cdhash and its
                # (ad-hoc, implicit) designated requirement.
                try:
                    seal = code_seal(full)
                except SignError:
                    raise SignError('%s: %s is not signed code' % (contents, rel))
            else:
                with open(full, 'rb') as f:
                    seal = {'hash2': hashlib.sha256(f.read()).digest()}
            if rule.get('optional'):
                seal['optional'] = True
            files2[rel] = seal
            # The legacy (v1) list: regular files its own rules name.
            rule1 = best_rule(RESOURCE_RULES, exclusions, rel)
            if os.path.islink(full) or not os.path.isfile(full) or rule1 is None or rule1 == 'exclude' \
                    or rule1.get('omit'):
                continue
            with open(full, 'rb') as f:
                sha1 = hashlib.sha1(f.read()).digest()
            files[rel] = {'hash': sha1, 'optional': True} if rule1.get('optional') else sha1
    return {'files': files, 'files2': files2, 'rules': RESOURCE_RULES, 'rules2': RESOURCE_RULES2}


def align(value, to):
    return (value + to - 1) & ~(to - 1)


class MachO:
    """The load commands of a thin 64-bit little-endian Mach-O."""

    def __init__(self, data):
        self.data = data
        if len(data) < 32 or struct.unpack_from('<I', data, 0)[0] != MH_MAGIC_64:
            raise SignError('not a thin 64-bit Mach-O file')
        (_, _, _, self.filetype, self.ncmds, self.sizeofcmds, _, _) = \
            struct.unpack_from('<IiiIIIII', data, 0)
        self.segments = {}
        self.codesig = None     # offset of LC_CODE_SIGNATURE
        self.first_section = len(data)
        off = 32
        for _ in range(self.ncmds):
            cmd, size = struct.unpack_from('<II', data, off)
            if cmd == LC_SEGMENT_64:
                name = data[off + 8:off + 24].rstrip(b'\0').decode()
                vmaddr, vmsize, fileoff, filesize = struct.unpack_from('<QQQQ', data, off + 24)
                nsects = struct.unpack_from('<I', data, off + 64)[0]
                self.segments[name] = (off, fileoff, filesize)
                for i in range(nsects):
                    sect = off + 72 + i * 80
                    sect_off = struct.unpack_from('<I', data, sect + 48)[0]
                    sect_size = struct.unpack_from('<Q', data, sect + 40)[0]
                    if sect_off and sect_size:
                        self.first_section = min(self.first_section, sect_off)
            elif cmd == LC_CODE_SIGNATURE:
                self.codesig = off
            off += size
        self.end_of_cmds = off
        if '__LINKEDIT' not in self.segments:
            raise SignError('no __LINKEDIT segment')

    def signature_range(self):
        if self.codesig is None:
            return None
        return struct.unpack_from('<II', self.data, self.codesig + 8)


def blob(magic, payload):
    return struct.pack('>II', magic, 8 + len(payload)) + payload


def empty_requirements():
    return struct.pack('>III', CSMAGIC_REQUIREMENTS, 12, 0)


def entitlements_blob(xml):
    return blob(CSMAGIC_EMBEDDED_ENTITLEMENTS, xml)


def code_directory(identifier, code, special, exec_seg, main_binary, flags=0):
    """special maps slot number -> blob whose hash goes in that slot."""
    ident = identifier.encode() + b'\0'
    ncode = (len(code) + PAGE_SIZE - 1) // PAGE_SIZE
    hash_offset = CD_HEADER_SIZE + len(ident) + SPECIAL_SLOTS * HASH_SIZE
    length = hash_offset + ncode * HASH_SIZE

    header = struct.pack('>IIIIIIIIIBBBBI', CSMAGIC_CODEDIRECTORY, length,
                         CS_SUPPORTSEXECSEG, CS_ADHOC | flags, hash_offset,
                         CD_HEADER_SIZE, SPECIAL_SLOTS, ncode, len(code),
                         HASH_SIZE, CS_HASHTYPE_SHA256, 0, PAGE_SHIFT, 0)
    header += struct.pack('>IIIQQQQ', 0, 0, 0, 0, exec_seg[0], exec_seg[1],
                          CS_EXECSEG_MAIN_BINARY if main_binary else 0)
    assert len(header) == CD_HEADER_SIZE

    # Special slots are stored before hashOffset, highest slot first.
    specials = b''
    for slot in range(SPECIAL_SLOTS, 0, -1):
        if slot in special:
            specials += hashlib.sha256(special[slot]).digest()
        else:
            specials += b'\0' * HASH_SIZE

    pages = b''.join(hashlib.sha256(code[i:i + PAGE_SIZE]).digest()
                     for i in range(0, len(code), PAGE_SIZE))
    cd = header + ident + specials + pages
    assert len(cd) == length
    return cd


def superblob(entries):
    """entries: list of (slot, blob), sorted by slot."""
    header_size = 12 + 8 * len(entries)
    index = b''
    body = b''
    for slot, data in entries:
        index += struct.pack('>II', slot, header_size + len(body))
        body += data
    return struct.pack('>III', CSMAGIC_EMBEDDED_SIGNATURE,
                       header_size + len(body), len(entries)) + index + body


def sign(path, identifier=None, entitlements=None, force=False, flags=0):
    with open(path, 'rb') as f:
        data = bytearray(f.read())
    macho = MachO(data)

    sig = macho.signature_range()
    if sig is not None:
        if not force:
            raise SignError('%s: is already signed (use -f to replace)' % path)
        dataoff, _ = sig
        del data[dataoff:]
    else:
        # Room for a new LC_CODE_SIGNATURE after the existing commands?
        if macho.end_of_cmds + 16 > macho.first_section:
            raise SignError('%s: no room for LC_CODE_SIGNATURE '
                            '(link with -headerpad)' % path)
        struct.pack_into('<IIII', data, macho.end_of_cmds, LC_CODE_SIGNATURE, 16, 0, 0)
        struct.pack_into('<II', data, 16, macho.ncmds + 1, macho.sizeofcmds + 16)
        macho = MachO(data)

    special = {CSSLOT_REQUIREMENTS: empty_requirements()}

    # Like codesign(1): a bundle's main executable seals its Info.plist
    # and takes its identifier from CFBundleIdentifier.
    info = bundle_info_plist(path)
    if info is not None:
        with open(info, 'rb') as f:
            special[CSSLOT_INFOSLOT] = f.read()
        if identifier is None:
            try:
                identifier = plistlib.loads(special[CSSLOT_INFOSLOT]).get('CFBundleIdentifier')
            except Exception as e:
                raise SignError('%s: cannot read Info.plist: %s' % (path, e))
    if identifier is None:
        identifier = os.path.basename(path)
    # Its resources, sealed before the CodeDirectory is made.
    contents = os.path.dirname(info) if info is not None else None
    if contents is not None and os.path.isdir(os.path.join(contents, 'Resources')):
        seal = plistlib.dumps(resource_seal(contents, os.path.abspath(path)), fmt=plistlib.FMT_XML)
        os.makedirs(os.path.join(contents, '_CodeSignature'), exist_ok=True)
        with open(os.path.join(contents, '_CodeSignature', 'CodeResources'), 'wb') as f:
            f.write(seal)
        special[CSSLOT_RESOURCEDIR] = seal
    entries = [(CSSLOT_REQUIREMENTS, special[CSSLOT_REQUIREMENTS])]
    if entitlements is not None:
        try:
            plistlib.loads(entitlements, fmt=plistlib.FMT_XML)
        except Exception as e:
            raise SignError('entitlements are not an XML property list: %s' % e)
        special[CSSLOT_ENTITLEMENTS] = entitlements_blob(entitlements)
        entries.append((CSSLOT_ENTITLEMENTS, special[CSSLOT_ENTITLEMENTS]))

    # The signature goes at the end of __LINKEDIT, 16-byte aligned.
    code_limit = align(len(data), 16)
    data += b'\0' * (code_limit - len(data))
    ncode = (code_limit + PAGE_SIZE - 1) // PAGE_SIZE
    cd_size = CD_HEADER_SIZE + len(identifier.encode()) + 1 + \
        (SPECIAL_SLOTS + ncode) * HASH_SIZE
    sig_size = 12 + 8 * (len(entries) + 1) + cd_size + \
        sum(len(b) for _, b in entries)
    sig_size = align(sig_size, 16)

    # Fix up the load commands before hashing: they are part of page 0.
    struct.pack_into('<II', data, macho.codesig + 8, code_limit, sig_size)
    seg_off, le_fileoff, _ = macho.segments['__LINKEDIT']
    le_filesize = code_limit + sig_size - le_fileoff
    struct.pack_into('<QQ', data, seg_off + 32, align(le_filesize, PAGE_SIZE), le_fileoff)
    struct.pack_into('<Q', data, seg_off + 48, le_filesize)

    text = macho.segments.get('__TEXT', (0, 0, 0))
    cd = code_directory(identifier, bytes(data[:code_limit]), special,
                        (text[1], text[2]), macho.filetype == MH_EXECUTE, flags)
    signature = superblob([(CSSLOT_CODEDIRECTORY, cd)] + entries)
    assert len(signature) <= sig_size
    data += signature + b'\0' * (sig_size - len(signature))

    write_keeping_identity(path, data)


def write_keeping_identity(path, data):
    """Replace path's contents with data, keeping what identifies the file:
    a file with hard links is rewritten in place, so its links stay one
    file; any other file is replaced whole, with its owner, group and mode
    (setuid and setgid included) carried over."""
    st = os.stat(path)
    if st.st_nlink > 1:
        with open(path, 'r+b') as f:
            f.write(data)
            f.truncate()
        return
    tmp = path + '.cstemp'
    with open(tmp, 'wb') as f:
        f.write(data)
    try:
        os.chown(tmp, st.st_uid, st.st_gid)
    except PermissionError:
        pass    # not root: the file is ours anyway
    # After chown, which clears setuid and setgid.
    os.chmod(tmp, st.st_mode & 0o7777)
    os.replace(tmp, path)


def read_signature(path):
    """Return (data, signature offset, blobs by slot) or raise SignError."""
    with open(path, 'rb') as f:
        data = f.read()
    try:
        return read_signature_data(data)
    except SignError as e:
        raise SignError('%s: %s' % (path, e))


def read_signature_data(data):
    """read_signature of a thin Mach-O's bytes."""
    macho = MachO(data)
    sig = macho.signature_range()
    if sig is None:
        raise SignError('code object is not signed at all')
    dataoff, datasize = sig
    sb = data[dataoff:dataoff + datasize]
    magic, length, count = struct.unpack_from('>III', sb, 0)
    if magic != CSMAGIC_EMBEDDED_SIGNATURE or length > len(sb):
        raise SignError('invalid signature SuperBlob')
    blobs = {}
    for i in range(count):
        slot, off = struct.unpack_from('>II', sb, 12 + 8 * i)
        blen = struct.unpack_from('>I', sb, off + 4)[0]
        blobs[slot] = sb[off:off + blen]
    if CSSLOT_CODEDIRECTORY not in blobs:
        raise SignError('no CodeDirectory')
    return data, dataoff, blobs


def verify(path, verbose=False):
    data, dataoff, blobs = read_signature(path)
    cd = blobs[CSSLOT_CODEDIRECTORY]
    (magic, length, version, flags, hash_offset, ident_offset, nspecial,
     ncode, code_limit, hash_size, hash_type, _, page_shift, _) = \
        struct.unpack_from('>IIIIIIIIIBBBBI', cd, 0)
    if magic != CSMAGIC_CODEDIRECTORY or hash_type != CS_HASHTYPE_SHA256 \
            or hash_size != HASH_SIZE:
        raise SignError('%s: unsupported CodeDirectory' % path)
    if code_limit != dataoff:
        raise SignError('%s: code limit does not match the signature offset' % path)
    page = 1 << page_shift
    for i in range(ncode):
        expect = cd[hash_offset + i * hash_size:hash_offset + (i + 1) * hash_size]
        chunk = data[i * page:min((i + 1) * page, code_limit)]
        if hashlib.sha256(chunk).digest() != expect:
            raise SignError('%s: code page %d was modified' % (path, i))
    for slot, b in blobs.items():
        if slot == CSSLOT_CODEDIRECTORY or slot > nspecial:
            continue
        expect = cd[hash_offset - slot * hash_size:hash_offset - (slot - 1) * hash_size]
        if hashlib.sha256(b).digest() != expect:
            raise SignError('%s: special slot %d does not match' % (path, slot))
    if nspecial >= CSSLOT_INFOSLOT:
        expect = cd[hash_offset - HASH_SIZE:hash_offset]
        info = bundle_info_plist(path)
        if expect != b'\0' * HASH_SIZE:
            if info is None:
                raise SignError('%s: Info.plist is sealed but missing' % path)
            with open(info, 'rb') as f:
                if hashlib.sha256(f.read()).digest() != expect:
                    raise SignError('%s: Info.plist was modified' % path)
    if nspecial >= CSSLOT_RESOURCEDIR:
        expect = cd[hash_offset - CSSLOT_RESOURCEDIR * HASH_SIZE:hash_offset - (CSSLOT_RESOURCEDIR - 1) * HASH_SIZE]
        if expect != b'\0' * HASH_SIZE:
            info = bundle_info_plist(path)
            seal = os.path.join(os.path.dirname(info), '_CodeSignature', 'CodeResources') if info else None
            if seal is None or not os.path.isfile(seal):
                raise SignError('%s: resources are sealed but CodeResources is missing' % path)
            with open(seal, 'rb') as f:
                if hashlib.sha256(f.read()).digest() != expect:
                    raise SignError('%s: CodeResources was modified' % path)
            current = resource_seal(os.path.dirname(info), os.path.abspath(path))
            with open(seal, 'rb') as f:
                if plistlib.load(f) != current:
                    raise SignError('%s: a sealed resource was modified, added or removed' % path)
    if verbose:
        ident = cd[ident_offset:cd.index(b'\0', ident_offset)].decode()
        print('%s: valid on disk (identifier %s, flags 0x%x, %d pages)'
              % (path, ident, flags, ncode), file=sys.stderr)


def display_entitlements(path):
    _, _, blobs = read_signature(path)
    ent = blobs.get(CSSLOT_ENTITLEMENTS)
    if ent is not None:
        sys.stdout.buffer.write(ent[8:])


def main_executable(path):
    """The Mach-O a path names: the file itself, or a bundle's executable
    (a framework's Versions/Current/<name>; an application's or plug-in's
    Contents/MacOS/<CFBundleExecutable>), as codesign signs a bundle."""
    if not os.path.isdir(path):
        return path
    bundle = path.rstrip('/')
    name, ext = os.path.splitext(os.path.basename(bundle))
    if ext == '.framework':
        for candidate in (os.path.join(bundle, 'Versions', 'Current', name), os.path.join(bundle, name)):
            if os.path.isfile(candidate):
                return os.path.realpath(candidate)
        raise SignError('%s: no executable in the framework' % path)
    info = os.path.join(bundle, 'Contents', 'Info.plist')
    try:
        with open(info, 'rb') as f:
            executable = plistlib.load(f).get('CFBundleExecutable') or name
    except (OSError, plistlib.InvalidFileException):
        executable = name
    candidate = os.path.join(bundle, 'Contents', 'MacOS', executable)
    if not os.path.isfile(candidate):
        raise SignError('%s: no executable in the bundle' % path)
    return candidate


def usage():
    print('usage: codesign -s - [-f] [-i identifier] [--entitlements file] [--options list] [--timestamp] file|bundle...\n'
          '       codesign --verify [-v] file...\n'
          '       codesign -d --entitlements - file', file=sys.stderr)
    sys.exit(2)


def main(argv):
    identity = identifier = entitlements = None
    flags = 0
    force = verify_mode = display = verbose = False
    files = []
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ('-s', '--sign'):
            i += 1
            identity = argv[i] if i < len(argv) else usage()
        elif arg in ('-i', '--identifier'):
            i += 1
            identifier = argv[i] if i < len(argv) else usage()
        elif arg == '--entitlements':
            i += 1
            entitlements = argv[i] if i < len(argv) else usage()
        elif arg in ('-f', '--force'):
            force = True
        elif arg == '--options' or arg.startswith('--options='):
            if '=' in arg:
                value = arg.split('=', 1)[1]
            else:
                i += 1
                value = argv[i] if i < len(argv) else usage()
            for name in value.split(','):
                if name.strip() not in CS_OPTIONS:
                    raise SystemExit('codesign: unknown option %s' % name)
                flags |= CS_OPTIONS[name.strip()]
        elif arg == '--timestamp' or arg.startswith('--timestamp='):
            pass    # an ad-hoc signature has no time stamp authority to ask
        elif arg in ('-v', '--verbose'):
            verbose = True
        elif arg == '--verify':
            verify_mode = True
        elif arg in ('-d', '--display'):
            display = True
        elif arg.startswith('-') and len(arg) > 1:
            usage()
        else:
            files.append(arg)
        i += 1
    if not files:
        usage()

    try:
        if display:
            for f in files:
                display_entitlements(main_executable(f))
        elif verify_mode:
            for f in files:
                verify(main_executable(f), verbose)
        elif identity is not None:
            if identity != '-':
                raise SignError('only ad-hoc signing (-s -) is supported')
            ents = None
            if entitlements is not None:
                with open(entitlements, 'rb') as f:
                    ents = f.read()
            for f in files:
                sign(main_executable(f), identifier, ents, force, flags)
                if verbose:
                    print('%s: signed Mach-O thin (x86_64)' % f, file=sys.stderr)
        else:
            usage()
    except (SignError, OSError) as e:
        print('codesign: %s' % e, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
