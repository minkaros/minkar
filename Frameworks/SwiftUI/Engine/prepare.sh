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
# polyfill) and by Minkar/MinkarLogger.swift (swift-log), the module is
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

# The engine: everything but the app entry point (SwiftUI.framework's App
# is its own), images in formats read through ImageFormats (NSImage reads
# them), the polyfill's observation (the runtime's Observation) and the
# documentation.
cp -R "$src/Sources/SwiftCrossUI" "$OUT/Core"
rm -rf "$OUT/Core/SwiftCrossUI.docc"
rm -f "$OUT/Core/App.swift" "$OUT/Core/_App.swift" \
	"$OUT/Core/Views/Image.swift" "$OUT/Core/State/Observation.swift"
mkdir -p "$OUT/Core/Minkar"
cp "$HERE/Minkar/MinkarLogger.swift" "$OUT/Core/Minkar/"

# The backend: everything but NSViewRepresentable (SwiftUI.framework has
# its own), the view inspection modifiers (they need the app entry), and
# the two helpers taken from a gist that states no license (Minkar's
# Minkar/ControlActions.swift stands in for them).
cp -R "$src/Sources/AppKitBackend" "$OUT/AppKit"
rm -f "$OUT/AppKit/NSViewRepresentable.swift" \
	"$OUT/AppKit/InspectionModifiers.swift" \
	"$OUT/AppKit/Helpers/ObjectAssociation.swift" \
	"$OUT/AppKit/Helpers/NSControl+ActionClosure.swift"
mkdir -p "$OUT/AppKit/Minkar"
cp "$HERE/Minkar/ControlActions.swift" "$OUT/AppKit/Minkar/"

# DummyBackend (SU0b, decided 21 Dec 2026): a backend with no screen, for
# the engine's own tests (Tests/SwiftUI/Engine); never linked into the
# framework.
cp -R "$src/Sources/DummyBackend" "$OUT/Dummy"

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
