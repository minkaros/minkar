/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The kernel's random numbers, on the build host: the seed counts, the
 * entropy drawn later counts, and the state before any seed gives a fixed
 * stream that must never come out.
 *
 *   prng-test                 the checks
 *   prng-test find HEX...     whether bytes read from a running system are
 *                             in the first 64 MB of that fixed stream
 *
 * Built without KERNEL, with cckprng.c, cc_clear.c and yarrow's prng.c,
 * sha1mod.c, yarrowUtils.c and comp.c.
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <corecrypto/cckprng.h>
#include "../algorithms/kprng.h"
#include "../algorithms/yarrow/yarrow.h"

static int failed;

static void check(const char *what, int ok) {
	printf("  %s  %s\n", ok ? "ok  " : "FAIL", what);
	failed |= !ok;
}

static int draws;
static uint8_t drawn;

static int32_t entropy(size_t *size, void *buffer, void *arg) {
	draws++;
	if (arg == NULL) {	/* not enough gathered yet */
		*size = 0;
		return 0;
	}
	memset(buffer, drawn, 64);
	*size = 64;
	return 512;
}

static void start(struct cckprng_ctx *ctx, int seed, uint64_t nonce, void *arg) {
	uint8_t bytes[64];

	memset(ctx, 0, sizeof(*ctx));
	memset(bytes, seed, sizeof(bytes));
	cckprng_init_with_getentropy(ctx, 8, sizeof(bytes), bytes, sizeof(nonce), &nonce, entropy, arg);
}

static int find(int count, char **hex) {
	size_t size = 64u << 20, i;
	uint8_t *stream = malloc(size), want[64];
	PrngRef prng;
	int found = 0;

	if (stream == NULL || prngInitialize(&prng) != 0)
		return 2;
	for (i = 0; i < size; i += 4096)
		prngOutput(prng, stream + i, 4096);
	for (int n = 0; n < count; n++) {
		size_t length = 0;
		unsigned byte;
		for (char *p = hex[n]; length < sizeof(want) && sscanf(p, "%2x", &byte) == 1; p += 2)
			want[length++] = (uint8_t)byte;
		if (length < 8)
			return 2;
		for (i = 0; i + length <= size && memcmp(stream + i, want, length) != 0; i++)
			;
		if (i + length <= size) {
			printf("%s is at byte %zu\n", hex[n], i);
			found = 1;
		}
	}
	printf("%s\n", found ? "PREDICTED" : "not predicted");
	return found;
}

int main(int argc, char **argv) {
	static struct cckprng_ctx a, b;
	uint8_t x[32], y[32], fixed[4096];
	PrngRef unseeded;
	int some = 1;

	if (argc > 2 && strcmp(argv[1], "find") == 0)
		return find(argc - 2, argv + 2);

	start(&a, 1, 7, NULL);
	start(&b, 2, 7, NULL);
	cckprng_generate(&a, 0, sizeof(x), x);
	cckprng_generate(&b, 0, sizeof(y), y);
	check("another seed gives other bytes", memcmp(x, y, sizeof(x)) != 0);

	prngInitialize(&unseeded);
	prngOutput(unseeded, fixed, sizeof(fixed));
	check("and not those of no seed", memmem(fixed, sizeof(fixed), x, 8) == NULL && memmem(fixed, sizeof(fixed), y, 8) == NULL);

	start(&b, 1, 8, NULL);
	cckprng_generate(&b, 0, sizeof(y), y);
	check("another nonce gives other bytes", memcmp(x, y, sizeof(x)) != 0);

	start(&b, 1, 7, NULL);
	cckprng_generate(&b, 0, sizeof(y), y);
	check("the same seed and nonce, the same bytes", memcmp(x, y, sizeof(x)) == 0);

	start(&a, 1, 7, NULL);
	start(&b, 1, 7, NULL);
	cckprng_reseed(&b, 3, "abc");
	cckprng_generate(&a, 0, sizeof(x), x);
	cckprng_generate(&b, 0, sizeof(y), y);
	check("a reseed changes what follows", memcmp(x, y, sizeof(x)) != 0);

	drawn = 1;
	start(&a, 1, 7, &some);
	start(&b, 1, 7, &some);
	drawn = 2;
	draws = 0;
	cckprng_refresh(&b);
	cckprng_generate(&a, 0, sizeof(x), x);
	cckprng_generate(&b, 0, sizeof(y), y);
	check("the entropy gathered later changes what follows", draws == 1 && memcmp(x, y, sizeof(x)) != 0);
	for (int i = 0; i < 1000; i++)
		cckprng_refresh(&b);
	check("and is asked for once a second at most", draws <= 3);

	check("the state knows it has a seed", MCC_KPRNG(&a)->seeded == 1);
	memset(&a, 0, sizeof(a));
	prngInitialize(&MCC_KPRNG(&a)->prng);
	cckprng_reseed(&a, 8, "a nonce ");
	check("a few bytes are not a seed", MCC_KPRNG(&a)->seeded == 0);
	return failed;
}
