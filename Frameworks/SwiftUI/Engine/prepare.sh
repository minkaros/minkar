#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# prepare.sh PRISTINE OUT: makes MinkarViewEngine's sources in OUT from
# SwiftCrossUI's pinned release (MANIFEST), unpacked and checked in
# PRISTINE (BSD/lib/libdrm/fetch.sh):
#   OUT/Core    Sources/SwiftCrossUI: the engine (module MinkarViewEngine);
#   OUT/AppKit  Sources/AppKitBackend: its AppKit backend
#               (module MinkarViewEngineAppKit);
#   OUT/Dummy   Sources/DummyBackend: a backend without a screen, for the
#               engine's tests (module MinkarViewEngineDummy);
#   OUT/LICENSE SwiftCrossUI's license.
# Steps: patches/ are applied in order, the files SwiftUI.framework does
# not use are left out, the packages SwiftCrossUI imports are replaced by
# the runtime's own (Synchronization for swift-mutex, Observation for its
# polyfill) and by Minkar/Core/MinkarLogger.swift (swift-log), the module is
# renamed, and the macros are expanded (expand-macros.py; Minkar builds no
# macro plugins).
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
PRISTINE=$1
OUT=$2

rm -rf "${OUT:?}"
mkdir -p "$OUT/unpacked"
cp -a "$PRISTINE/Sources" "$OUT/unpacked/"
src="$OUT/unpacked"
for p in "$HERE"/patches/*.patch; do
	patch -s -p1 -d "$src" < "$p"
done
cp "$PRISTINE/LICENSE" "$OUT/LICENSE"

# Only what KEEP lists is built (the engine, and the views and modifiers
# iTerm2's imports ask for; _PROVENANCE says what is left out and why):
# Sources/SwiftCrossUI to Core, Sources/AppKitBackend to AppKit and
# Sources/DummyBackend to Dummy.
grep -v '^#' "$HERE/KEEP" | grep . | while read -r path; do
	case $path in
	SwiftCrossUI/*) to=Core/${path#SwiftCrossUI/} ;;
	AppKitBackend/*) to=AppKit/${path#AppKitBackend/} ;;
	DummyBackend/*) to=Dummy/${path#DummyBackend/} ;;
	*) echo "prepare.sh: $path: not a module of the engine" >&2; exit 1 ;;
	esac
	[ -e "$src/Sources/$path" ] || { echo "prepare.sh: $path: not in the release" >&2; exit 1; }
	mkdir -p "$(dirname "$OUT/$to")"
	cp -R "$src/Sources/$path" "$OUT/${to%/}"
done
# Minkar's own files: Minkar/Core goes into the engine, Minkar/AppKit (when
# there is one) into its AppKit backend.
for mod in Core AppKit; do
	for f in "$HERE"/Minkar/$mod/*.swift; do
		[ -e "$f" ] || continue
		mkdir -p "$OUT/$mod/Minkar"
		cp "$f" "$OUT/$mod/Minkar/"
	done
done

find "$OUT/Core" "$OUT/AppKit" "$OUT/Dummy" -name '*.swift' | while read -r f; do
	sed -i \
	    -e '/^import Logging$/d' \
	    -e 's/^import Mutex$/import Synchronization/' \
	    -e 's/^import ObservationPolyfillCore$/import Observation/' \
	    -e 's/^\(@_spi(Backends) \)\{0,1\}import SwiftCrossUI$/\1import MinkarViewEngine/' \
	    -e 's/\bSwiftCrossUI\.\([A-Za-z_]\)/MinkarViewEngine.\1/g' \
	    -e 's/\bObservationPolyfillCore\./Observation./g' \
	    "$f"
done
find "$OUT/Core" "$OUT/AppKit" "$OUT/Dummy" -name '*.swift' -print0 | \
	xargs -0 python3 -I "$HERE/expand-macros.py"
rm -rf "${OUT:?}/unpacked"
