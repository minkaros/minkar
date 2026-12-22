#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
#
# Downloads the icons pack.txt names from Phosphor (phosphor-icons/core) at
# the commit below (version 2.1.1; the repository has no tag for it), checks them against SHA256SUMS and renders
# ../Symbols/<name>.pdf for each system symbol name (16 points square;
# their fill, currentColor, comes out black, for template images). Run by
# hand when pack.txt changes; the build only installs ../Symbols. Needs
# curl and rsvg-convert.
set -e
commit=fe23e2534cdb7bec24bd8e6bd99b3676bcf0d54f
here=$(cd "$(dirname "$0")" && pwd)
out=$here/../Symbols
base=https://raw.githubusercontent.com/phosphor-icons/core/$commit
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# The SVG file of an icon: regular/<icon>.svg, or fill/<icon>-fill.svg.
file() {
	case "$1" in
	*:fill) echo "${1%:fill}-fill.svg" ;;
	*) echo "$1.svg" ;;
	esac
}
dir() {
	case "$1" in
	*:fill) echo fill ;;
	*) echo regular ;;
	esac
}
rm -rf "$out"
mkdir -p "$out/Sources"
grep -v '^#' "$here/pack.txt" | cut -f2 | sort -u | while read -r icon; do
	[ -n "$icon" ] || continue
	curl -sf "$base/assets/$(dir "$icon")/$(file "$icon")" \
	    -o "$out/Sources/$(file "$icon")"
done
(cd "$out/Sources" && sha256sum -c --quiet "$here/SHA256SUMS")
curl -sf "$base/LICENSE" -o "$tmp/LICENSE"
cmp -s "$tmp/LICENSE" "$here/LICENSE" || { echo "fetch.sh: Phosphor's LICENSE changed" >&2; exit 1; }
cp "$here/LICENSE" "$here/README.md" "$out/"
grep -v '^#' "$here/pack.txt" | while read -r name icon; do
	[ -n "$name" ] || continue
	rsvg-convert -f pdf --dpi-x 72 --dpi-y 72 -w 16 -h 16 \
	    "$out/Sources/$(file "$icon")" -o "$out/$name.pdf"
done
