/* Modifications Copyright (c) 2026 The Minkar contributors */
#include <stddef.h>
#include <corecrypto/cckprng.h>
#include <corecrypto/cc.h>
#include "kprng.h"
#include <corecrypto/ccrng.h>
#include "yarrow/yarrow.h"
#include <stdbool.h>
#if !KERNEL
#include <stdint.h>
#include <sys/time.h>
#endif
#if KERNEL
#include <kern/locks.h>
#include <kern/debug.h>
#include <sys/time.h>

/*
 * Minkar: Yarrow keeps one state and is not safe from several threads,
 * and the kernel asks for random bytes on every CPU at once. Two calls
 * at once could push its output index past its end; from then on every
 * prngOutput failed, unchecked, and the callers (getentropy,
 * /dev/random, arc4random) got whatever their buffer held. Each use of
 * a state now holds this lock, and a failure stops the system rather
 * than hand out bytes that are not random.
 */
static lck_grp_t *cc_prng_lock_group;
static lck_spin_t *cc_prng_lock;

/* The generator the kernel was given, for ccrng(). */
static struct cckprng_ctx *cc_shared_kprng;

void cckprng_lock_init(void);
void cckprng_lock_init(void) {
	if (cc_prng_lock == NULL) {
		cc_prng_lock_group = lck_grp_alloc_init("corecrypto prng", LCK_GRP_ATTR_NULL);
		cc_prng_lock = lck_spin_alloc_init(cc_prng_lock_group, LCK_ATTR_NULL);
	}
}

#define PRNG_LOCK() do { if (cc_prng_lock != NULL) lck_spin_lock(cc_prng_lock); } while (0)
#define PRNG_UNLOCK() do { if (cc_prng_lock != NULL) lck_spin_unlock(cc_prng_lock); } while (0)
#define PRNG_CHECK(e) do { prng_error_status _e = (e); if (_e != PRNG_SUCCESS) panic("corecrypto: the PRNG failed (%d)", (int)_e); } while (0)
#else
#define PRNG_LOCK() do { } while (0)
#define PRNG_UNLOCK() do { } while (0)
#define PRNG_CHECK(e) ((void)(e))
#endif

void cckprng_init(struct cckprng_ctx *ctx, unsigned max_ngens, size_t entropybuf_nbytes, const void *entropybuf,
				  const uint32_t *entropybuf_nsamples, size_t seed_nbytes, const void *seed, size_t nonce_nbytes,
				  const void *nonce) {
	prngInitialize(&MCC_KPRNG(ctx)->prng);
	MCC_KPRNG(ctx)->bytes_generated = MCC_KPRNG(ctx)->bytes_since_entropy = 0;

	cckprng_reseed(ctx, seed_nbytes, seed);
	cckprng_reseed(ctx, nonce_nbytes, nonce);
	cckprng_reseed(ctx, entropybuf_nbytes, entropybuf);
}

/* One draw of the kernel's entropy, mixed in if it has gathered enough. */
static void cckprng_draw(struct cckprng_ctx *ctx) {
	uint8_t entropy[64];
	size_t entropy_nbytes = sizeof(entropy);
	cckprng_getentropy getentropy = MCC_KPRNG(ctx)->getentropy;

	if (getentropy != NULL && getentropy(&entropy_nbytes, entropy, MCC_KPRNG(ctx)->getentropy_arg) >= 0 &&
	    entropy_nbytes > 0 && entropy_nbytes <= sizeof(entropy)) {
		cckprng_reseed(ctx, entropy_nbytes, entropy);
	}
	cc_clear(sizeof(entropy), entropy);
}

/*
 * Minkar (Darwin 25): the kernel seeds the PRNG with a seed and a nonce and
 * gives it a function to draw entropy from; the generator is seeded with
 * the seed, the nonce and one draw of entropy, if the function gives any.
 */
static void cckprng_seed(struct cckprng_ctx *ctx, size_t seed_nbytes, const void *seed,
				  size_t nonce_nbytes, const void *nonce, cckprng_getentropy getentropy, void *arg) {
	prngInitialize(&MCC_KPRNG(ctx)->prng);
	MCC_KPRNG(ctx)->bytes_generated = MCC_KPRNG(ctx)->bytes_since_entropy = 0;

	MCC_KPRNG(ctx)->getentropy = getentropy;
	MCC_KPRNG(ctx)->getentropy_arg = arg;
	MCC_KPRNG(ctx)->last_refresh = 0;
	MCC_KPRNG(ctx)->seeded = 0;

	cckprng_reseed(ctx, seed_nbytes, seed);
	cckprng_reseed(ctx, nonce_nbytes, nonce);
	cckprng_draw(ctx);
#if KERNEL
	cc_shared_kprng = ctx;
#endif
}

void cckprng_init_v2(struct cckprng_ctx *ctx, size_t seed_nbytes, const void *seed,
				  size_t nonce_nbytes, const void *nonce, cckprng_getentropy getentropy, void *arg) {
	cckprng_seed(ctx, seed_nbytes, seed, nonce_nbytes, nonce, getentropy, arg);
}

void cckprng_init_with_getentropy(struct cckprng_ctx *ctx, unsigned max_ngens, size_t seed_nbytes,
				  const void *seed, size_t nonce_nbytes, const void *nonce,
				  cckprng_getentropy getentropy, void *arg) {
	(void)max_ngens;
	cckprng_seed(ctx, seed_nbytes, seed, nonce_nbytes, nonce, getentropy, arg);
}

void cckprng_initgen(struct cckprng_ctx *ctx, unsigned gen_idx) {
	// Nothing is needed here.
}

void cckprng_reseed(struct cckprng_ctx *ctx, size_t nbytes, const void *seed) {
	if (nbytes == 0 || seed == NULL) {
		return;
	}

	/*
	 * Minkar: at once, whatever Yarrow's own count of the entropy says.
	 * That count is not kept in the kernel's build, so prngAllowReseed
	 * always refused, unchecked, and the output was the same in every
	 * start of every machine. The old state is mixed in too: a seed that
	 * somebody knows (a write to /dev/random) takes nothing away.
	 */
	PRNG_LOCK();
	PRNG_CHECK(prngInput(MCC_KPRNG(ctx)->prng, (BYTE *)seed, (UINT)nbytes, 0, 0));
	PRNG_CHECK(prngForceReseed(MCC_KPRNG(ctx)->prng, 0));
	MCC_KPRNG(ctx)->bytes_since_entropy = 0;
	if (nbytes >= 32) {
		MCC_KPRNG(ctx)->seeded = 1;
	}
	PRNG_UNLOCK();
}

/*
 * Minkar: called by the kernel before each output; once a second at most, the
 * entropy that its interrupts have gathered since goes into the state.
 */
void cckprng_refresh(struct cckprng_ctx *ctx) {
	struct timeval now;
	bool due;

#if KERNEL
	microuptime(&now);
#else
	gettimeofday(&now, NULL);
#endif
	PRNG_LOCK();
	due = now.tv_sec != MCC_KPRNG(ctx)->last_refresh;
	MCC_KPRNG(ctx)->last_refresh = now.tv_sec;
	PRNG_UNLOCK();
	if (due) {
		cckprng_draw(ctx);
	}
}

void cckprng_generate(struct cckprng_ctx *ctx, unsigned gen_idx, size_t nbytes, void *out) {
	BYTE *buffer = (BYTE *)out;
	PRNG_LOCK();
	/* Never a byte from a state without a seed. */
	PRNG_CHECK(MCC_KPRNG(ctx)->seeded ? PRNG_SUCCESS : PRNG_ERR_NOT_READY);
	while (nbytes > UINT32_MAX) {
		PRNG_CHECK(prngOutput(MCC_KPRNG(ctx)->prng, buffer, UINT32_MAX));
		MCC_KPRNG(ctx)->bytes_generated += UINT32_MAX;
		MCC_KPRNG(ctx)->bytes_since_entropy += UINT32_MAX;

		buffer += UINT32_MAX;
		nbytes -= UINT32_MAX;
		nbytes = CC_MAX(nbytes, 0);
	}

	if (nbytes != 0) {
		PRNG_CHECK(prngOutput(MCC_KPRNG(ctx)->prng, buffer, (UINT)nbytes));
		MCC_KPRNG(ctx)->bytes_generated += nbytes;
		MCC_KPRNG(ctx)->bytes_since_entropy += nbytes;
	}
	PRNG_UNLOCK();
}

// MARK: -

/*
 * Minkar: the kernel's generator, seeded. It had a state of its own that
 * nobody seeded.
 */
#if KERNEL
static int ccrng_generate_impl(struct ccrng_state *rng, size_t outlen, void *out) {
	(void)rng;
	if (cc_shared_kprng == NULL) {
		panic("corecrypto: random numbers asked for before the PRNG has a seed");
	}
	cckprng_refresh(cc_shared_kprng);
	cckprng_generate(cc_shared_kprng, 0, outlen, out);
	return 0;
}

struct ccrng_state *ccrng(int *error) {
	static struct ccrng_state state = { ccrng_generate_impl };

	if (error != NULL) {
		*error = 0;
	}
	return &state;
}
#endif
