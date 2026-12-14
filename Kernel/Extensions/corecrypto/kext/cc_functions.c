#include <libkern/crypto/register_crypto.h>
#include "cc_kernel_api.h"
#include <corecrypto/cc_abort.h>
#include <corecrypto/ccmd5.h>
#include <corecrypto/ccsha1.h>
#include "../algorithms/hmac.h"
#include "../algorithms/unsupported.h"

extern void pdcdigest_init(const struct ccdigest_info *di, ccdigest_ctx_t ctx);
extern void pdcdigest_update(const struct ccdigest_info *di, ccdigest_ctx_t ctx, unsigned long len, const void *data);
extern void pdcdigest_final_fn(const struct ccdigest_info *di, ccdigest_ctx_t ctx, void *digest);
extern void pdcdigest_fn(const struct ccdigest_info *di, unsigned long len, const void *data, void *digest);

extern const struct ccdigest_info pdcmd5_di;
extern const struct ccmode_ecb pdcaes_ecb_encrypt;
extern const struct ccmode_ecb pdcaes_ecb_decrypt;
extern const struct ccmode_cbc pdcaes_cbc_encrypt;
extern const struct ccmode_cbc pdcaes_cbc_decrypt;
extern const struct ccmode_xts pdcaes_xts_encrypt;
extern const struct ccmode_xts pdcaes_xts_decrypt;
extern const struct ccdigest_info ccsha256_ltc_di;

const struct crypto_functions pdcrypto_internal_functions = {
	.ccdigest_init_fn = ccdigest_init,
	.ccdigest_update_fn = ccdigest_update,
	.ccmd5_di = &pdcmd5_di,
	.ccsha1_di = &ccsha1_ltc_di,

	.ccdigest_final_fn = pdcdigest_final_fn,
	.ccdigest_fn = pdcdigest_fn,
	.ccsha256_di = &ccsha256_ltc_di,
	.ccsha384_di = &ccsha384_ltc_di,
	.ccsha512_di = &ccsha512_ltc_di,
	.cchmac_init_fn = pdchmac_init_fn,
	.cchmac_update_fn = pdchmac_update_fn,
	.cchmac_final_fn = pdchmac_final_fn,
	.cchmac_fn = pdchmac_fn,
	.ccaes_ecb_encrypt = &pdcaes_ecb_encrypt,
	.ccaes_ecb_decrypt = &pdcaes_ecb_decrypt,
	.ccaes_cbc_encrypt = &pdcaes_cbc_encrypt,
	.ccaes_cbc_decrypt = &pdcaes_cbc_decrypt,
	.ccaes_xts_encrypt = &pdcaes_xts_encrypt,
	.ccaes_xts_decrypt = &pdcaes_xts_decrypt,
	.ccaes_gcm_encrypt = &pdcaes_gcm_encrypt_dummy,
	.ccaes_gcm_decrypt = &pdcaes_gcm_decrypt_dummy,
	.ccdes_ecb_encrypt = &pdcdes_ecb_encrypt_dummy,
	.ccdes_ecb_decrypt = &pdcdes_ecb_decrypt_dummy,
	.ccdes_cbc_encrypt = &pdcdes_cbc_encrypt_dummy,
	.ccdes_cbc_decrypt = &pdcdes_cbc_decrypt_dummy,
	.cctdes_ecb_encrypt = &pdctdes_ecb_encrypt_dummy,
	.cctdes_ecb_decrypt = &pdctdes_ecb_decrypt_dummy,
	.cctdes_cbc_encrypt = &pdctdes_cbc_encrypt_dummy,
	.cctdes_cbc_decrypt = &pdctdes_cbc_decrypt_dummy,
	.ccdes_key_is_weak_fn = pdcdes_key_is_weak_fn_dummy,
	.ccdes_key_set_odd_parity_fn = pdcdes_key_set_odd_parity_fn_dummy,

	.ccrng_fn = ccrng,

	/* Darwin 25's (cc_kernel_api.c) */
	.random_generate_fn = cc_random_generate,
	.random_uniform_fn = cc_random_uniform,
	.random_kmem_ctx_size_fn = cc_random_kmem_ctx_size,
	.random_kmem_init_fn = cc_random_kmem_init,
	.digest_ctx_size_fn = cc_digest_ctx_size,
	.digest_init_fn = cc_digest_init,
	.digest_update_fn = cc_digest_update,
	.digest_final_fn = cc_digest_final,
	.digest_fn = cc_digest,
	.hmac_ctx_size_fn = cc_hmac_ctx_size,
	.hmac_init_fn = cc_hmac_init,
	.hmac_update_fn = cc_hmac_update,
	.hmac_final_generate_fn = cc_hmac_final_generate,
	.hmac_final_verify_fn = cc_hmac_final_verify,
	.hmac_generate_fn = cc_hmac_generate,
	.hmac_verify_fn = cc_hmac_verify,
};

