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

"""Writes the generated parts of Docs/Compatibility.md and Compatibility.es.md.

  matrix.py RESULTS.tsv FRAMEWORKS.tsv OUT.md OUT.es.md
  matrix.py --frameworks SYMBOLS_DIR FRAMEWORKS.tsv

RESULTS.tsv is Docs/progress/compatibility.tsv, which tools/compat/bc-gate.py
--update writes. FRAMEWORKS.tsv is Docs/progress/frameworks.tsv: for each
framework the designated apps import, how many apps import it, how many
distinct symbols, and how many of those Minkar exports. The second form
writes it from a tools/symbols/symbol-inventory.py report (its imports.tsv
and missing.tsv), run over the designated apps.

Each page keeps its hand-written text; only what lies between the markers
<!-- compat:matrix:begin/end -->, <!-- compat:frameworks:begin/end --> and
<!-- compat:libraries:begin/end --> is replaced. The last comes from
missing-libraries.tsv next to RESULTS.tsv (bc-gate.py --update writes it):
each app that does not work yet with the libraries it requires that the
tree lacks, the fewest first. The frameworks table lists each imported framework Minkar
exports none of the symbols of, and each one the page's own hand-written
list below the markers gives a status ("- **Name**: Status — note"); the
first kind without a status is "Decide". Missing symbols of frameworks
Minkar has are the noisy-stub log's and symbol-inventory's business. Run through "bmake progress"; the output
depends only on the data and the pages, so CI can check they are current.
"""

import collections
import csv
import os
import re
import sys

# The API 19 set (Docs/ROADMAP.md, lane BC, BC4): these apps by name, not
# every app whose minimum is 10.15 or lower.
SET_19 = ('Firefox', 'HexFiend', 'TextMate', 'Platypus', 'KeepingYouAwake',
          'Sloth')
STAGES = ['install', 'signature', 'no-load', 'before-main', 'at-start', 'no-window', 'window',
          'works']
ORDER = STAGES[:6] + ['min-version', 'not-run', 'window', 'works']

TEXT = {
    'en': dict(
        checked='Checked: %s',
        sets=('The API 19 set (BC4)', 'The next designated apps (BC5 on)'),
        head='| App | Version | Minimum | SDK | Architectures | Result | Menus | Reason |',
        summary='%d of %d apps work; %d more show a window.',
        legend='Results, from the least far to the furthest:',
        words={'install': 'the archive could not be installed',
               'signature': 'the kernel refused its signature',
               'no-load': 'dyld could not load it (a library or a symbol is missing)',
               'before-main': "it ended before its libraries' initializers had run",
               'at-start': 'it ended after them, before showing a window',
               'no-window': 'it runs, but showed no window',
               'window': ('it shows a window (the reason says how far the works checks got, '
                          'or "unstable: n of 3" when it worked in only some passes)'),
               'works': ('past its window, its menus work (its About opens and closes), '
                         'an action of its own does what it should, checked by its effect, '
                         'it quits cleanly and starts again, in each of three whole passes '
                         'of the gate on the same commit'),
               'min-version': ('its minimum version is above the one Minkar reports, '
                               'and it did not show a window (the reason says how far it got)'),
               'not-run': 'the gate did not reach it'},
        yes='yes', no='no',
        fw_head='| Framework | Apps | Symbols | Implemented | Noisy stubs | Only return | Missing | Status |',
        fw_total=('Of the %d symbols the designated apps import from the system, %d are '
                  'implemented, %d are noisy stubs, %d are functions whose code only '
                  'returns (nothing, zero, a constant or their argument) and %d are missing. '
                  'The functions that only return are under review: each is justified in '
                  'one line (`tools/symbols/trivial-reviewed.tsv`, counted as implemented), or becomes a noisy stub.'),
        lib_head='| App | Result | Missing | Libraries it requires that Minkar lacks |',
        lib_none='every app that does not work yet has all the libraries it requires'),
    'es': dict(
        checked='Comprobado: %s',
        sets=('El conjunto 19 (BC4)',
              'Las apps designadas siguientes (BC5 en adelante)'),
        head='| App | Versión | Mínima | SDK | Arquitecturas | Resultado | Menús | Motivo |',
        summary='%d de %d apps funcionan; %d más muestran una ventana.',
        legend='Resultados, del que menos llega al que más:',
        words={'install': 'no se pudo instalar el archivo descargado',
               'signature': 'el kernel rechazó su firma',
               'no-load': 'dyld no pudo cargarla (falta una biblioteca o un símbolo)',
               'before-main': 'terminó antes de que corrieran los inicializadores de sus bibliotecas',
               'at-start': 'terminó después, antes de mostrar una ventana',
               'no-window': 'corre, pero no mostró ninguna ventana',
               'window': ('muestra una ventana (el motivo dice hasta dónde llegaron las comprobaciones '
                          'de works, o "unstable: n of 3" si funcionó solo en algunas pasadas)'),
               'works': ('además de la ventana, sus menús funcionan (su About se abre y se cierra), '
                         'una acción propia hace lo que debe, comprobado por su efecto, '
                         'sale limpia y vuelve a arrancar, en cada una de tres pasadas completas '
                         'del gate sobre el mismo commit'),
               'min-version': ('su versión mínima es mayor que la que reporta Minkar y no '
                               'mostró ventana (el motivo dice hasta dónde llegó)'),
               'not-run': 'el gate no llegó a ella'},
        yes='sí', no='no',
        fw_head='| Framework | Apps | Símbolos | Implementados | Stubs ruidosos | Solo retornan | Faltan | Estado |',
        fw_total=('De los %d símbolos que las apps designadas importan del sistema, %d están '
                  'implementados, %d son stubs ruidosos, %d son funciones cuyo código solo '
                  'retorna (nada, cero, una constante o su argumento) y faltan %d. Las '
                  'funciones que solo retornan están en revisión: cada una se justifica en '
                  'una línea (`tools/symbols/trivial-reviewed.tsv`, cuentan como implementadas) o pasa a stub ruidoso.'),
        lib_head='| App | Resultado | Faltan | Bibliotecas que requiere y Minkar no tiene |',
        lib_none='a cada app que aún no funciona no le falta ninguna biblioteca obligatoria'),
}


def version_key(v):
    return [int(x) if x.isdigit() else 0 for x in v.split('.')] + [0, 0, 0]


def read(path):
    notes, rows, header = [], [], None
    with open(path, encoding='utf-8') as f:
        for line in f:
            line = line.rstrip('\n')
            if line.startswith('#'):
                notes.append(line[1:].strip())
            elif line.strip():
                fields = line.split('\t')
                if header is None:
                    header = fields
                else:
                    rows.append(dict(zip(header, fields)))
    return notes, rows


def matrix(notes, rows, lang):
    t = TEXT[lang]
    checked = next((n for n in notes if n.startswith('Checked ')), '')
    out = []
    if checked:
        out += ['_%s_' % (t['checked'] % checked[len('Checked '):]), '']
    out += [t['summary'] % (sum(r['result'] == 'works' for r in rows), len(rows),
                            sum(r['result'] == 'window' for r in rows)), '']
    groups = ([r for r in rows if r['app'] in SET_19], [r for r in rows if r['app'] not in SET_19])
    for title, group in zip(t['sets'], groups):
        out += ['### ' + title, '', t['head'], '| --- | --- | --- | --- | --- | --- | --- | --- |']
        for r in sorted(group, key=lambda r: r['app'].lower()):
            reason = r['reason'].replace('|', '\\|') or '—'
            out.append('| %s | %s | %s | %s | %s | `%s` | %s | %s |' % (
                r['app'], r['version'], r['minimum'], r.get('sdk', '?'), r['arch'].replace('+', ', '),
                r['result'], t['yes'] if r['menus'] == 'yes' else t['no'], reason))
        out.append('')
    out += [t['legend'], '']
    out += ['- `%s`: %s' % (w, t['words'][w]) for w in ORDER]
    return out


# A hand-written status line: "- **Name**: Status (detail) — note".
STATUS = re.compile(r'^- \*\*(?P<name>[^*]+)\*\*: (?P<status>(?:Plan|Partial|Decide|Out)\b[^—]*?)'
                    r'\s*(?:—.*)?$')


def statuses(text):
    found = {}
    for line in text.splitlines():
        m = STATUS.match(line)
        if m:
            found[m.group('name')] = m.group('status').strip()
    return found


def frameworks(table, text, lang):
    """The frameworks the designated apps import that Minkar lacks, or that
    the page gives a status: most apps first."""
    t = TEXT[lang]
    given = statuses(text)
    out = []
    for f in table:
        if f['framework'] == ALL:
            total, have, stubs = int(f['symbols']), int(f['exported']), int(f.get('stubs') or 0)
            only = int(f.get('trivial') or 0)
            out += [t['fw_total'] % (total, have - stubs - only, stubs, only, total - have), '']
    out += [t['fw_head'], '| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |']
    for f in sorted(table, key=lambda f: (-int(f['apps']), f['framework'].lower())):
        if f['framework'] == ALL:
            continue
        apps, total, have = int(f['apps']), int(f['symbols']), int(f['exported'])
        stubs, only = int(f.get('stubs') or 0), int(f.get('trivial') or 0)
        name = f['framework']
        if have == total and not stubs and not only and name not in given:
            continue
        status = given.get(name, 'Partial' if have else 'Decide')
        out.append('| %s | %d | %d | %d | %d | %d | %d | %s |' % (
            name, apps, total, have - stubs - only, stubs, only, total - have, status))
    return out


def libraries(table, lang):
    """Each app that does not work yet with the libraries it requires that
    Minkar lacks: the fewest missing first."""
    t = TEXT[lang]
    if not table:
        return ['_%s_' % t['lib_none']]
    out = [t['lib_head'], '| --- | --- | ---: | --- |']
    for r in sorted(table, key=lambda r: (int(r['missing']), r['app'].lower())):
        out.append('| %s | `%s` | %s | %s |' % (r['app'], r['result'], r['missing'],
                                               r['libraries'] or '—'))
    return out


def splice(text, name, lines, path):
    begin, end = '<!-- compat:%s:begin -->' % name, '<!-- compat:%s:end -->' % name
    if begin not in text or end not in text:
        sys.exit('matrix.py: %s has no %s ... %s' % (path, begin, end))
    head, rest = text.split(begin, 1)
    _, tail = rest.split(end, 1)
    return head + begin + '\n' + '\n'.join(lines) + '\n' + end + tail


def read_frameworks(path):
    with open(path, encoding='utf-8') as f:
        return [r for r in csv.DictReader((l for l in f if not l.startswith('#')),
                                          delimiter='\t')]


# The row of frameworks.tsv that sums every system library the apps import from.
ALL = '*'


def write_frameworks(symbols, path):
    """FRAMEWORKS.tsv from a symbol-inventory report: per framework, the
    symbols the apps import, how many Minkar exports and how many of those
    are noisy stubs (stubs.tsv); the row '*' sums every system library."""
    def framework(library):
        m = re.match(r'/System/Library/(Private)?Frameworks/([^/]+)\.framework/', library)
        return m and m.group(2) + (' (private)' if m.group(1) else '')
    apps, imported, missing = (collections.defaultdict(set) for _ in range(3))
    with open('%s/imports.tsv' % symbols, encoding='utf-8') as f:
        for r in csv.DictReader(f, delimiter='\t'):
            name = framework(r['library'])
            if name:
                apps[name].add(r['app'])
                imported[name].add(r['symbol'])
    every, every_missing, every_stub = set(), set(), set()
    with open('%s/imports.tsv' % symbols, encoding='utf-8') as f:
        for r in csv.DictReader(f, delimiter='\t'):
            if r['library'].startswith(('/System/Library/', '/usr/lib/')):
                every.add((r['library'], r['symbol']))
    with open('%s/missing.tsv' % symbols, encoding='utf-8') as f:
        for r in csv.DictReader(f, delimiter='\t'):
            every_missing.add((r['library'], r['symbol']))
            name = framework(r['library'])
            if name:
                missing[name].add(r['symbol'])
    trivial = set()
    trivial_path = '%s/trivial.tsv' % symbols
    if os.path.exists(trivial_path):
        with open(trivial_path, encoding='utf-8') as f:
            trivial = {r['symbol'] for r in csv.DictReader(f, delimiter='\t')}
    # Reviewed and justified in one line each: counted as implemented.
    reviewed = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'symbols', 'trivial-reviewed.tsv')
    if os.path.exists(reviewed):
        with open(reviewed, encoding='utf-8') as f:
            trivial -= {r['symbol'] for r in csv.DictReader((l for l in f if not l.startswith('#')), delimiter='\t')}
    stubs = collections.defaultdict(set)
    stub_path = '%s/stubs.tsv' % symbols
    if os.path.exists(stub_path):
        with open(stub_path, encoding='utf-8') as f:
            for r in csv.DictReader(f, delimiter='\t'):
                every_stub.add((r['library'], r['symbol']))
                name = framework(r['library'])
                if name:
                    stubs[name].add(r['symbol'])
    lines = ['# Written by tools/compat/matrix.py --frameworks from a symbol-inventory',
             '# report over the designated apps (tools/symbols/reference-apps.tsv).',
             'framework\tapps\tsymbols\texported\tstubs\ttrivial']
    present = every - every_missing
    implemented = present - every_stub
    lines.append('%s\t%d\t%d\t%d\t%d\t%d' % (
        ALL, len({a for s in apps.values() for a in s}), len(every), len(present),
        len(present & every_stub), sum(1 for _, sym in implemented if sym in trivial)))
    for name in sorted(apps, key=str.lower):
        have = imported[name] - missing[name]
        lines.append('%s\t%d\t%d\t%d\t%d\t%d' % (
            name, len(apps[name]), len(imported[name]), len(have), len(have & stubs[name]),
            len((have - stubs[name]) & trivial)))
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines) + '\n')


def main(argv):
    if len(argv) == 4 and argv[1] == '--frameworks':
        write_frameworks(argv[2], argv[3])
        return
    if len(argv) != 5:
        sys.exit('usage: matrix.py RESULTS.tsv FRAMEWORKS.tsv OUT.md OUT.es.md\n'
                 '       matrix.py --frameworks SYMBOLS_DIR FRAMEWORKS.tsv')
    notes, rows = read(argv[1])
    table = read_frameworks(argv[2])
    # Written by bc-gate.py --update next to the results.
    lacking_path = os.path.join(os.path.dirname(os.path.abspath(argv[1])), 'missing-libraries.tsv')
    lacking = read_frameworks(lacking_path) if os.path.exists(lacking_path) else None
    for path, lang in ((argv[3], 'en'), (argv[4], 'es')):
        with open(path, encoding='utf-8') as f:
            old = f.read()
        text = splice(old, 'matrix', matrix(notes, rows, lang), path)
        text = splice(text, 'frameworks', frameworks(table, text, lang), path)
        if lacking is not None:
            text = splice(text, 'libraries', libraries(lacking, lang), path)
        if text != old:
            with open(path, 'w', encoding='utf-8') as f:
                f.write(text)


if __name__ == '__main__':
    main(sys.argv)
