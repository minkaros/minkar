/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Symbols.framework: the Symbols Swift module's library
 * (/usr/lib/swift/libswiftSymbols.dylib, Libraries/swift/overlays/Symbols),
 * re-exported, so that binaries that bind its symbols to the framework
 * find them (IINA; group cr/cyberduck-skim-swift, 19 Dec 2026). The
 * framework has no code of its own.
 */

/* The framework's version, as frameworks give it. */
const double SymbolsVersionNumber = 1.0;
const unsigned char SymbolsVersionString[] = "@(#)PROGRAM:Symbols  PROJECT:Symbols-1\n";
