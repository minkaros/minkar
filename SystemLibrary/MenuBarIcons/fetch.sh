#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
#
# Downloads the icons pack.txt lists from Bootstrap Icons at the commit
# below (tag v1.13.2), checks them against SHA256SUMS and renders the PNGs
# (36 px: 18 points at 2x; their fill, currentColor, comes out black). Run
# by hand when pack.txt changes; the build only installs svg/ and png/.
# Needs curl and rsvg-convert.
set -e
commit=afbfcbcb9bea79ea9923fa9ef82ea03d7ee6c01f
here=$(cd "$(dirname "$0")" && pwd)
base=https://raw.githubusercontent.com/twbs/icons/$commit/icons
size=36
large=192
rm -rf "$here/svg" "$here/png"
mkdir -p "$here/svg" "$here/png"
grep -v '^#' "$here/pack.txt" | while read -r name icon; do
	[ -n "$name" ] || continue
	curl -sf "$base/$icon.svg" -o "$here/svg/$name.svg"
done
(cd "$here/svg" && sha256sum -c --quiet ../SHA256SUMS)
# Derived here (not downloaded): the speaker with two waves, between
# volume-down's one and volume-up's three: volume-up without its outer
# wave (its first path), for a level between them.
sed '2d' "$here/svg/audio-volume-high.svg" > "$here/svg/audio-volume-mediumhigh.svg"
mkdir -p "$here/png/large"
for f in "$here"/svg/*.svg; do
	n=$(basename "$f" .svg)
	rsvg-convert -w $size -h $size "$f" -o "$here/png/$n.png"
	# Large, for what shows them big (the volume keys' level, 96 points).
	rsvg-convert -w $large -h $large "$f" -o "$here/png/large/$n.png"
done
