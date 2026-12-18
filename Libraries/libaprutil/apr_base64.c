/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * APR-util's base64 functions (apr_base64.h), written for Minkar from
 * APR-util's public API documentation (the "Base64 Encoding" group of the
 * APR-util reference) and RFC 4648, section 4 (the base64 alphabet and its
 * padding). No APR code was used.
 *
 * What the documentation gives, and how it is read here:
 * - apr_base64_encode_len(len): the length of the encoded string,
 *   including its terminating NUL.
 * - apr_base64_encode_binary(dst, src, len): encodes len bytes into dst,
 *   NUL-terminated; returns the length of the encoded string. Read as the
 *   same count apr_base64_encode_len gives (the NUL included), so a caller
 *   that sized dst with apr_base64_encode_len gets back that size.
 * - apr_base64_decode_len(src): the largest buffer decoding src may need,
 *   its NUL included: an upper bound, never less than what
 *   apr_base64_decode writes.
 * - apr_base64_decode(dst, src): decodes src into dst, NUL-terminated;
 *   returns the number of decoded bytes, the NUL not counted. Decoding
 *   stops at the first character outside the alphabet (the padding '='
 *   included), so trailing padding, a line end or the string's end all end
 *   it; a final group of two or three characters gives one or two bytes.
 */

#include <stddef.h>

int apr_base64_encode_len(int len);
int apr_base64_encode_binary(char *coded_dst, const unsigned char *plain_src, int len_plain_src);
int apr_base64_decode_len(const char *coded_src);
int apr_base64_decode(char *plain_dst, const char *coded_src);

static const char alphabet[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

/* A character's 6-bit value, or -1 outside the alphabet. */
static int
sextet(unsigned char c)
{
	if (c >= 'A' && c <= 'Z')
		return c - 'A';
	if (c >= 'a' && c <= 'z')
		return c - 'a' + 26;
	if (c >= '0' && c <= '9')
		return c - '0' + 52;
	if (c == '+')
		return 62;
	if (c == '/')
		return 63;
	return -1;
}

/* The number of leading characters of s inside the alphabet. */
static size_t
coded_length(const char *s)
{
	size_t n = 0;

	while (sextet((unsigned char)s[n]) >= 0)
		n++;
	return n;
}

int
apr_base64_encode_len(int len)
{
	if (len < 0)
		return 1;
	return ((len + 2) / 3) * 4 + 1;
}

int
apr_base64_encode_binary(char *coded_dst, const unsigned char *plain_src, int len_plain_src)
{
	char *p = coded_dst;
	int i = 0;

	if (len_plain_src < 0)
		len_plain_src = 0;
	for (; len_plain_src - i >= 3; i += 3) {
		unsigned v = (unsigned)plain_src[i] << 16 |
		    (unsigned)plain_src[i + 1] << 8 | plain_src[i + 2];
		*p++ = alphabet[(v >> 18) & 0x3f];
		*p++ = alphabet[(v >> 12) & 0x3f];
		*p++ = alphabet[(v >> 6) & 0x3f];
		*p++ = alphabet[v & 0x3f];
	}
	if (len_plain_src - i == 1) {
		unsigned v = (unsigned)plain_src[i] << 16;
		*p++ = alphabet[(v >> 18) & 0x3f];
		*p++ = alphabet[(v >> 12) & 0x3f];
		*p++ = '=';
		*p++ = '=';
	} else if (len_plain_src - i == 2) {
		unsigned v = (unsigned)plain_src[i] << 16 |
		    (unsigned)plain_src[i + 1] << 8;
		*p++ = alphabet[(v >> 18) & 0x3f];
		*p++ = alphabet[(v >> 12) & 0x3f];
		*p++ = alphabet[(v >> 6) & 0x3f];
		*p++ = '=';
	}
	*p++ = '\0';
	return (int)(p - coded_dst);
}

int
apr_base64_decode_len(const char *coded_src)
{
	size_t n = coded_length(coded_src);

	return (int)(((n + 3) / 4) * 3 + 1);
}

int
apr_base64_decode(char *plain_dst, const char *coded_src)
{
	const unsigned char *s = (const unsigned char *)coded_src;
	unsigned char *d = (unsigned char *)plain_dst;
	size_t n = coded_length(coded_src), i;

	for (i = 0; n - i >= 4; i += 4) {
		unsigned v = (unsigned)sextet(s[i]) << 18 |
		    (unsigned)sextet(s[i + 1]) << 12 |
		    (unsigned)sextet(s[i + 2]) << 6 | (unsigned)sextet(s[i + 3]);
		*d++ = (unsigned char)(v >> 16);
		*d++ = (unsigned char)(v >> 8);
		*d++ = (unsigned char)v;
	}
	if (n - i >= 2) {
		unsigned v = (unsigned)sextet(s[i]) << 18 |
		    (unsigned)sextet(s[i + 1]) << 12;
		if (n - i == 3)
			v |= (unsigned)sextet(s[i + 2]) << 6;
		*d++ = (unsigned char)(v >> 16);
		if (n - i == 3)
			*d++ = (unsigned char)(v >> 8);
	}
	/* A single character left over carries fewer than 8 bits: no byte. */
	*d = '\0';
	return (int)(d - (unsigned char *)plain_dst);
}
