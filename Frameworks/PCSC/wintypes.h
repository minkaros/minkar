/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The Windows-style types of the PC/SC interface. On this platform they
 * are 32 bits wide, whatever the width of long: the callers in the tree
 * (Security's pcsc++.cpp, APSL 2.0) pass uint32_t for every DWORD
 * argument and int32_t for the result and the card handle.
 */

#ifndef _PCSC_WINTYPES_H_
#define _PCSC_WINTYPES_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef uint8_t BYTE;
typedef uint8_t UCHAR;
typedef uint8_t *PUCHAR;
typedef uint16_t USHORT;
typedef uint16_t WORD;
typedef uint32_t DWORD;
typedef uint32_t ULONG;
typedef int32_t LONG;
typedef int32_t RESPONSECODE;

typedef void *LPVOID;
typedef const void *LPCVOID;
typedef DWORD *LPDWORD;
typedef DWORD *PDWORD;
typedef BYTE *LPBYTE;
typedef const BYTE *LPCBYTE;
typedef char *LPSTR;
typedef const char *LPCSTR;
typedef char *LPTSTR;
typedef const char *LPCTSTR;

#ifdef __cplusplus
}
#endif

#endif /* !_PCSC_WINTYPES_H_ */
