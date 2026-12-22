#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
#
# Downloads the icons pack.txt lists from Phosphor (phosphor-icons/core)
# at the commit below (version 2.1.1, as the system symbols in
# Frameworks/AppKit/symbols-fetch), regular style, checks them against
# SHA256SUMS and renders the PNGs
# (36 px: 18 points at 2x; their fill, currentColor, comes out black). Run
# by hand when pack.txt changes; the build only installs svg/ and png/.
# Needs curl and rsvg-convert.
set -e
commit=fe23e2534cdb7bec24bd8e6bd99b3676bcf0d54f
here=$(cd "$(dirname "$0")" && pwd)
base=https://raw.githubusercontent.com/phosphor-icons/core/$commit/assets/regular
size=36
large=192
rm -rf "$here/svg" "$here/png"
mkdir -p "$here/svg" "$here/png"
grep -v '^#' "$here/pack.txt" | while read -r name icon; do
	[ -n "$name" ] || continue
	curl -sf "$base/$icon.svg" -o "$here/svg/$name.svg"
done
(cd "$here/svg" && sha256sum -c --quiet ../SHA256SUMS)
mkdir -p "$here/png/large"
for f in "$here"/svg/*.svg; do
	n=$(basename "$f" .svg)
	rsvg-convert -w $size -h $size "$f" -o "$here/png/$n.png"
	# Large, for what shows them big (the volume keys' level, 96 points).
	rsvg-convert -w $large -h $large "$f" -o "$here/png/large/$n.png"
done
