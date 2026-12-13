#include <sys/systm.h>
#include <string.h>
#include <mach/mach_types.h>
#include <libkern/crypto/register_crypto.h>
#include "prng_random.h"
#include <corecrypto/cckprng.h>
#include "../algorithms/yarrow/yarrow.h"
#include "../algorithms/kprng.h"

extern struct crypto_functions pdcrypto_internal_functions;

static const struct cckprng_funcs cc_kprng_fns = {
	.init = cckprng_init_v2,
	.initgen = cckprng_initgen,
	.reseed = cckprng_reseed,
	.refresh = cckprng_refresh,
	.generate = cckprng_generate,
	.init_with_getentropy = cckprng_init_with_getentropy
};

static struct cckprng_ctx cc_kprng_ctx;

/*
 * HMAC's known answer at start: RFC 4231's test case 2 with SHA-256, through
 * the entries the kernel calls (the table's cchmac and crypto_hmac_verify).
 * The result goes to the kernel's log; a failure does not stop the boot.
 */
static void
cc_hmac_self_test(void)
{
	static const char key[] = "Jefe";
	static const char data[] = "what do ya want for nothing?";
	static const uint8_t want[32] = {
		0x5b, 0xdc, 0xc1, 0x46, 0xbf, 0x60, 0x75, 0x4e, 0x6a, 0x04, 0x24, 0x26,
		0x08, 0x95, 0x75, 0xc7, 0x5a, 0x00, 0x3f, 0x08, 0x9d, 0x27, 0x39, 0x83,
		0x9d, 0xec, 0x58, 0xb9, 0x64, 0xec, 0x38, 0x43,
	};
	uint8_t mac[32];
	bool table, entry;

	pdcrypto_internal_functions.cchmac_fn(pdcrypto_internal_functions.ccsha256_di,
	    sizeof(key) - 1, key, sizeof(data) - 1, data, mac);
	table = memcmp(mac, want, sizeof(want)) == 0;
	entry = pdcrypto_internal_functions.hmac_verify_fn(CRYPTO_DIGEST_ALG_SHA256,
	    key, sizeof(key) - 1, data, sizeof(data) - 1, want, sizeof(want));
	printf("corecrypto: HMAC-SHA-256 known answer %s\n",
	    table && entry ? "passed" : "FAILED");
}

extern void cckprng_lock_init(void);

kern_return_t cc_kext_start(kmod_info_t * ki, void *d)
{
	cckprng_lock_init();
	int ret = register_crypto_functions(&pdcrypto_internal_functions);
	if (ret == -1) {
		kprintf("warning: corecrypto could not be registered. Did another crypto handler beat us to it?\n");
	} else {
		prng_error_status error = prngInitialize(&MCC_KPRNG(&cc_kprng_ctx)->prng);
		if (error != PRNG_SUCCESS) {
			panic("prngInitialize() failed with code %d", error);
		}

		register_and_init_prng(&cc_kprng_ctx, &cc_kprng_fns);
		kprintf("corecrypto loaded\n");
		cc_hmac_self_test();
	}

    return KERN_SUCCESS;
}

kern_return_t cc_kext_stop(kmod_info_t *ki, void *d)
{
    return KERN_FAILURE;
}
