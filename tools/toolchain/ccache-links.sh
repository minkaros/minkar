#!/bin/sh
# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# ccache-links.sh TOOLS BIN: links the toolchain's tools beside BIN's clang
# and clang++ (the scripts that run ccache): CMake looks for ar, ranlib,
# install_name_tool and the rest in the compiler's directory, and takes the
# build host's when they are not there. The top Makefile runs it when it is
# read, and Developer/toolchain once the toolchain is fetched, which in an
# empty tree is after that.
tools=$1
bin=$2
for t in "$tools"/*; do
	n=${t##*/}
	case $n in clang|clang++) continue ;; esac
	[ -e "$t" ] && [ ! -e "$bin/$n" ] && ln -sf "$t" "$bin/$n"
done
exit 0
