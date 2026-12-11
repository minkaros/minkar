#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# gperf-full-paths.sh ARGS...: gperf, then the #line directives of the
# file it wrote (--output-file) name the .gperf file by its full path.
# WebCore's generators run gperf on a .gperf file in the current
# directory, and its #line directives name it relative to that directory,
# where no compile looks for it; ccache gives up on every file that
# includes such a table ("could not read or parse input file").
# (gperf 3.2 has --no-lines; the build host has 3.1.)
gperf "$@" || exit
for a; do
	case $a in
	--output-file=*)
		out=${a#--output-file=}
		sed "s|^#line \([0-9]*\) \"\([^/\"][^\"]*\)\"|#line \1 \"$PWD/\2\"|" \
		    "$out" > "$out.tmp" && mv "$out.tmp" "$out" || exit
		;;
	esac
done
