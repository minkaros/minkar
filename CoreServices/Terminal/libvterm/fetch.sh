#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# fetch.sh CACHE: the release MANIFEST names, into CACHE (kept: fetched
# once), checked against its SHA-256 every time, and unpacked next to it;
# prints the unpacked directory. Exit status 1 if it is missing or differs.
set -eu
manifest=$(dirname "$0")/MANIFEST
cache=$1
url=$(awk '$1 == "url" { print $2 }' "$manifest")
sum=$(awk '$1 == "sha256" { print $2 }' "$manifest")
file=$cache/$(basename "$url")
dir=${file%.tar.gz}
mkdir -p "$cache"
if [ ! -f "$file" ]; then
	part=$file.part.$$
	curl -sfL --retry 5 --retry-delay 3 --retry-all-errors -o "$part" "$url" ||
	    { rm -f "$part"; echo "fetch.sh: cannot fetch $url" >&2; exit 1; }
	mv -f "$part" "$file"
fi
got=$(sha256sum "$file" | awk '{ print $1 }')
[ "$got" = "$sum" ] || { echo "fetch.sh: $file: SHA-256 $got, MANIFEST wants $sum" >&2; exit 1; }
if [ ! -d "$dir" ]; then
	part=$dir.part.$$
	rm -rf "$part" && mkdir -p "$part"
	tar -C "$part" --strip-components=1 -xf "$file" || { rm -rf "$part"; exit 1; }
	mv -T "$part" "$dir" 2>/dev/null || rm -rf "$part"
fi
echo "$dir"
