/*
 * Copyright (c) 2027 The Minkar Project
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * memset, bzero, memset_pattern4/8/16 and memcmp, sixteen bytes at a time
 * (SSE2, which every x86-64 processor has). libplatform's generic ones call
 * memmove for each four bytes set, and compare byte by byte. No byte
 * outside the given range is read or written. Stands for
 * string/generic/{bzero,memset_pattern,memcmp}.c, whose names it keeps.
 */

#include <emmintrin.h>
#include <stdint.h>
#include <platform/string.h>

typedef uint16_t u16 __attribute__((aligned(1), may_alias));
typedef uint32_t u32 __attribute__((aligned(1), may_alias));
typedef uint64_t u64 __attribute__((aligned(1), may_alias));

#define LOAD(p)		_mm_loadu_si128((const __m128i *)(p))
#define STORE(p, v)	_mm_storeu_si128((__m128i *)(p), (v))

void *
_platform_memset(void *b, int c, size_t len)
{
	unsigned char *p = b, *end = p + len;

	if (len < 16) {
		uint64_t v = (unsigned char)c * 0x0101010101010101ull;
		if (len >= 8) {
			*(u64 *)p = v;
			*(u64 *)(end - 8) = v;
		} else if (len >= 4) {
			*(u32 *)p = (uint32_t)v;
			*(u32 *)(end - 4) = (uint32_t)v;
		} else if (len >= 2) {
			*(u16 *)p = (uint16_t)v;
			*(u16 *)(end - 2) = (uint16_t)v;
		} else if (len != 0)
			*p = (unsigned char)c;
		return b;
	}
	__m128i v = _mm_set1_epi8((char)c);
	STORE(p, v);
	STORE(end - 16, v);	/* what the aligned ones below leave */
	p = (unsigned char *)(((uintptr_t)p + 16) & ~(uintptr_t)15);
	for (; (size_t)(end - p) >= 64 && p < end; p += 64) {
		_mm_store_si128((__m128i *)p, v);
		_mm_store_si128((__m128i *)(p + 16), v);
		_mm_store_si128((__m128i *)(p + 32), v);
		_mm_store_si128((__m128i *)(p + 48), v);
	}
	for (; p < end && end - p >= 16; p += 16)
		_mm_store_si128((__m128i *)p, v);
	return b;
}

void
_platform_bzero(void *s, size_t n)
{
	(void)_platform_memset(s, 0, n);
}

/* The sixteen bytes of v again and again, the last time as far as they go. */
static inline void
pattern(unsigned char *p, __m128i v, size_t len)
{
	for (; len >= 64; p += 64, len -= 64) {
		STORE(p, v);
		STORE(p + 16, v);
		STORE(p + 32, v);
		STORE(p + 48, v);
	}
	for (; len >= 16; p += 16, len -= 16)
		STORE(p, v);
	if (len & 8) {
		_mm_storel_epi64((__m128i *)p, v);
		v = _mm_srli_si128(v, 8);
		p += 8;
	}
	uint64_t rest = (uint64_t)_mm_cvtsi128_si64(v);
	if (len & 4) {
		*(u32 *)p = (uint32_t)rest;
		rest >>= 32;
		p += 4;
	}
	if (len & 2) {
		*(u16 *)p = (uint16_t)rest;
		rest >>= 16;
		p += 2;
	}
	if (len & 1)
		*p = (unsigned char)rest;
}

void
_platform_memset_pattern4(void *b, const void *pattern4, size_t len)
{
	pattern(b, _mm_set1_epi32((int)*(const u32 *)pattern4), len);
}

void
_platform_memset_pattern8(void *b, const void *pattern8, size_t len)
{
	pattern(b, _mm_set1_epi64x((long long)*(const u64 *)pattern8), len);
}

void
_platform_memset_pattern16(void *b, const void *pattern16, size_t len)
{
	pattern(b, LOAD(pattern16), len);
}

/* The difference of the first bytes that are not the same, as the generic one. */
int
_platform_memcmp(const void *s1, const void *s2, size_t n)
{
	const unsigned char *a = s1, *b = s2;

	for (; n >= 64; a += 64, b += 64, n -= 64) {
		__m128i same = _mm_and_si128(
		    _mm_and_si128(_mm_cmpeq_epi8(LOAD(a), LOAD(b)), _mm_cmpeq_epi8(LOAD(a + 16), LOAD(b + 16))),
		    _mm_and_si128(_mm_cmpeq_epi8(LOAD(a + 32), LOAD(b + 32)), _mm_cmpeq_epi8(LOAD(a + 48), LOAD(b + 48))));
		if (_mm_movemask_epi8(same) != 0xffff)
			break;
	}
	for (; n >= 16; a += 16, b += 16, n -= 16) {
		unsigned other = (unsigned)_mm_movemask_epi8(_mm_cmpeq_epi8(LOAD(a), LOAD(b))) ^ 0xffff;
		if (other != 0) {
			unsigned i = (unsigned)__builtin_ctz(other);
			return a[i] - b[i];
		}
	}
	if (n >= 8) {
		uint64_t other = *(const u64 *)a ^ *(const u64 *)b;
		if (other != 0) {
			unsigned i = (unsigned)__builtin_ctzll(other) / 8;
			return a[i] - b[i];
		}
		a += 8;
		b += 8;
		n -= 8;
	}
	for (; n != 0; a++, b++, n--)
		if (*a != *b)
			return *a - *b;
	return 0;
}

#if VARIANT_STATIC
void *
memset(void *b, int c, size_t len)
{
	return _platform_memset(b, c, len);
}

void
bzero(void *s, size_t n)
{
	_platform_bzero(s, n);
}

void
__bzero(void *s, size_t n)
{
	_platform_bzero(s, n);
}

void
memset_pattern4(void *b, const void *pattern4, size_t len)
{
	_platform_memset_pattern4(b, pattern4, len);
}

void
memset_pattern8(void *b, const void *pattern8, size_t len)
{
	_platform_memset_pattern8(b, pattern8, len);
}

void
memset_pattern16(void *b, const void *pattern16, size_t len)
{
	_platform_memset_pattern16(b, pattern16, len);
}

int
memcmp(const void *s1, const void *s2, size_t n)
{
	return _platform_memcmp(s1, s2, n);
}

int
bcmp(const void *s1, const void *s2, size_t n)
{
	return _platform_memcmp(s1, s2, n);
}
#else
/* to satisfy compiler-generated memset inside libplatform (e.g. makecontext) */
__attribute__((visibility("hidden")))
void *
memset(void *b, int c, size_t len)
{
	return _platform_memset(b, c, len);
}
#endif
