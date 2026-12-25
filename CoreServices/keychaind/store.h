/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A keychain's file as bytes: what is encrypted with what (ADR 0009). No
 * files, users or messages here, so the host's tests run it as it is.
 *
 *   head   "MKKC", version, PBKDF2 iterations, uid (32-bit, big-endian),
 *          the salt, then the keychain's key encrypted under the password's
 *          (nonce, 32 bytes, tag); what comes before the nonce is
 *          authenticated with it.
 *   body   nonce, the items encrypted under the keychain's key, tag; the
 *          whole head is authenticated with them.
 */

#ifndef _KEYCHAIND_STORE_H_
#define _KEYCHAIND_STORE_H_

#include <stddef.h>
#include <stdint.h>

#define KC_KEY 32
#define KC_SALT 32
#define KC_NONCE 12
#define KC_TAG 16
#define KC_CLEAR (16 + KC_SALT)
#define KC_HEAD (KC_CLEAR + KC_NONCE + KC_KEY + KC_TAG)

/* OWASP's Password Storage Cheat Sheet asks for 210,000 iterations of
   PBKDF2-HMAC-SHA-512 at least; a file with fewer is refused, and one with
   more than KC_ITERATIONS_MAX too (it would hold the service). */
#define KC_ITERATIONS 600000u
#define KC_ITERATIONS_MIN 210000u
#define KC_ITERATIONS_MAX 10000000u
#define KC_MAX_BODY (64u * 1024 * 1024)

enum { KC_OK = 0, KC_WRONG_PASSWORD = 1, KC_DAMAGED = 2, KC_FAILED = 3 };

/* An open keychain: its file's head and its key. */
typedef struct {
    uint8_t head[KC_HEAD];
    uint8_t key[KC_KEY];
} kc_open_t;

/* A new keychain, with a key of its own. */
int kc_create(kc_open_t *kc, uint32_t uid, const char *password, size_t length, uint32_t iterations);
/* The keychain of a file, opened with the password. A changed head cannot be
   told from a wrong password. */
int kc_unlock(kc_open_t *kc, uint32_t uid, const uint8_t *file, size_t size, const char *password, size_t length);
/* The same key under another password (and salt). */
int kc_set_password(kc_open_t *kc, const char *password, size_t length, uint32_t iterations);
/* A file's bytes with these items, and the items of a file; malloc'd. */
int kc_seal(const kc_open_t *kc, const uint8_t *items, size_t size, uint8_t **file, size_t *fileSize);
int kc_unseal(const kc_open_t *kc, const uint8_t *file, size_t fileSize, uint8_t **items, size_t *size);
/* Clears the key, and memory that held a secret. */
void kc_forget(kc_open_t *kc);
void kc_clear(void *bytes, size_t size);

#endif
