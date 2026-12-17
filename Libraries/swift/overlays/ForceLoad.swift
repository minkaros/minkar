// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The whole source of an overlay that apps import only by its force-load
// symbol (__swift_FORCE_LOAD_$_swift<Name>, which -autolink-force-load
// makes the compiler emit for the module's link name): the library exists
// so that their binaries load. Its API, when an app asks for one, goes in
// a directory of its own (Makefile, MINKAR_<Name>).
