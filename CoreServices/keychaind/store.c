/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A keychain's file as bytes (store.h), with libcrypto.
 */

#include "store.h"
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>

#define VERSION 1

static void put32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)v;
}

static uint32_t get32(const uint8_t *p) {
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}

void kc_clear(void *bytes, size_t size) {
    if (bytes != NULL)
        OPENSSL_cleanse(bytes, size);
}

void kc_forget(kc_open_t *kc) {
    kc_clear(kc, sizeof(*kc));
}

/* AES-256-GCM: out gets size bytes, tag KC_TAG more. */
static int encrypt(const uint8_t key[KC_KEY], const uint8_t nonce[KC_NONCE], const uint8_t *aad, size_t aadSize,
                   const uint8_t *in, size_t size, uint8_t *out, uint8_t tag[KC_TAG]) {
    EVP_CIPHER_CTX *c = EVP_CIPHER_CTX_new();
    int n, ok = c != NULL && size <= KC_MAX_BODY && aadSize <= INT_MAX &&
        EVP_EncryptInit_ex(c, EVP_aes_256_gcm(), NULL, NULL, NULL) == 1 &&
        EVP_CIPHER_CTX_ctrl(c, EVP_CTRL_GCM_SET_IVLEN, KC_NONCE, NULL) == 1 &&
        EVP_EncryptInit_ex(c, NULL, NULL, key, nonce) == 1 &&
        EVP_EncryptUpdate(c, NULL, &n, aad, (int)aadSize) == 1 &&
        (size == 0 || EVP_EncryptUpdate(c, out, &n, in, (int)size) == 1) &&
        EVP_EncryptFinal_ex(c, out + size, &n) == 1 &&
        EVP_CIPHER_CTX_ctrl(c, EVP_CTRL_GCM_GET_TAG, KC_TAG, tag) == 1;
    EVP_CIPHER_CTX_free(c);
    return ok ? KC_OK : KC_FAILED;
}

/* KC_DAMAGED, with out cleared, when the tag does not match. */
static int decrypt(const uint8_t key[KC_KEY], const uint8_t nonce[KC_NONCE], const uint8_t *aad, size_t aadSize,
                   const uint8_t *in, size_t size, uint8_t *out, const uint8_t tag[KC_TAG]) {
    EVP_CIPHER_CTX *c = EVP_CIPHER_CTX_new();
    uint8_t expected[KC_TAG];
    int n, status = KC_FAILED;

    memcpy(expected, tag, KC_TAG);
    if (c != NULL && size <= KC_MAX_BODY && aadSize <= INT_MAX &&
        EVP_DecryptInit_ex(c, EVP_aes_256_gcm(), NULL, NULL, NULL) == 1 &&
        EVP_CIPHER_CTX_ctrl(c, EVP_CTRL_GCM_SET_IVLEN, KC_NONCE, NULL) == 1 &&
        EVP_DecryptInit_ex(c, NULL, NULL, key, nonce) == 1 &&
        EVP_DecryptUpdate(c, NULL, &n, aad, (int)aadSize) == 1 &&
        (size == 0 || EVP_DecryptUpdate(c, out, &n, in, (int)size) == 1) &&
        EVP_CIPHER_CTX_ctrl(c, EVP_CTRL_GCM_SET_TAG, KC_TAG, expected) == 1)
        status = EVP_DecryptFinal_ex(c, out + size, &n) == 1 ? KC_OK : KC_DAMAGED;
    if (status != KC_OK)
        kc_clear(out, size);
    EVP_CIPHER_CTX_free(c);
    return status;
}

/* The password's key, from the head's salt and iterations. */
static int derive(const uint8_t head[KC_HEAD], const char *password, size_t length, uint8_t key[KC_KEY]) {
    if (password == NULL || length > 4096)
        return KC_FAILED;
    return PKCS5_PBKDF2_HMAC(password, (int)length, head + 16, KC_SALT, (int)get32(head + 8), EVP_sha512(), KC_KEY,
                             key) == 1 ? KC_OK : KC_FAILED;
}

int kc_set_password(kc_open_t *kc, const char *password, size_t length, uint32_t iterations) {
    uint8_t head[KC_HEAD], key[KC_KEY];
    uint8_t *nonce = head + KC_CLEAR, *wrapped = nonce + KC_NONCE;
    int status = KC_FAILED;

    if (iterations < KC_ITERATIONS_MIN || iterations > KC_ITERATIONS_MAX)
        return KC_FAILED;
    memcpy(head, kc->head, 16);
    put32(head + 8, iterations);
    if (RAND_bytes(head + 16, KC_SALT) == 1 && RAND_bytes(nonce, KC_NONCE) == 1)
        status = derive(head, password, length, key);
    if (status == KC_OK)
        status = encrypt(key, nonce, head, KC_CLEAR, kc->key, KC_KEY, wrapped, wrapped + KC_KEY);
    if (status == KC_OK)
        memcpy(kc->head, head, KC_HEAD);
    kc_clear(key, sizeof(key));
    return status;
}

int kc_create(kc_open_t *kc, uint32_t uid, const char *password, size_t length, uint32_t iterations) {
    int status = KC_FAILED;

    memset(kc, 0, sizeof(*kc));
    memcpy(kc->head, "MKKC", 4);
    put32(kc->head + 4, VERSION);
    put32(kc->head + 12, uid);
    if (RAND_priv_bytes(kc->key, KC_KEY) == 1)
        status = kc_set_password(kc, password, length, iterations);
    if (status != KC_OK)
        kc_forget(kc);
    return status;
}

/* A file that says it is this user's keychain. */
static int checkHead(uint32_t uid, const uint8_t *file, size_t size) {
    if (file == NULL || size < KC_HEAD + KC_NONCE + KC_TAG || size > KC_HEAD + KC_NONCE + KC_TAG + (size_t)KC_MAX_BODY ||
        memcmp(file, "MKKC", 4) != 0 || get32(file + 4) != VERSION || get32(file + 12) != uid ||
        get32(file + 8) < KC_ITERATIONS_MIN || get32(file + 8) > KC_ITERATIONS_MAX)
        return KC_DAMAGED;
    return KC_OK;
}

int kc_unlock(kc_open_t *kc, uint32_t uid, const uint8_t *file, size_t size, const char *password, size_t length) {
    uint8_t key[KC_KEY];
    const uint8_t *nonce = file + KC_CLEAR, *wrapped = nonce + KC_NONCE;
    int status = checkHead(uid, file, size);

    memset(kc, 0, sizeof(*kc));
    if (status != KC_OK)
        return status;
    status = derive(file, password, length, key);
    if (status == KC_OK)
        status = decrypt(key, nonce, file, KC_CLEAR, wrapped, KC_KEY, kc->key, wrapped + KC_KEY);
    kc_clear(key, sizeof(key));
    if (status == KC_OK)
        memcpy(kc->head, file, KC_HEAD);
    else
        kc_forget(kc);
    return status == KC_DAMAGED ? KC_WRONG_PASSWORD : status;
}

int kc_seal(const kc_open_t *kc, const uint8_t *items, size_t size, uint8_t **file, size_t *fileSize) {
    size_t total = KC_HEAD + KC_NONCE + size + KC_TAG;
    uint8_t *p;
    int status = KC_FAILED;

    *file = NULL;
    *fileSize = 0;
    if (size > KC_MAX_BODY || (p = malloc(total)) == NULL)
        return KC_FAILED;
    memcpy(p, kc->head, KC_HEAD);
    /* A new random nonce each time: 2^32 files under one key are far away. */
    if (RAND_bytes(p + KC_HEAD, KC_NONCE) == 1)
        status = encrypt(kc->key, p + KC_HEAD, kc->head, KC_HEAD, items, size, p + KC_HEAD + KC_NONCE,
                         p + KC_HEAD + KC_NONCE + size);
    if (status != KC_OK) {
        free(p);
        return status;
    }
    *file = p;
    *fileSize = total;
    return KC_OK;
}

int kc_unseal(const kc_open_t *kc, const uint8_t *file, size_t fileSize, uint8_t **items, size_t *size) {
    const uint8_t *nonce = file + KC_HEAD, *in = nonce + KC_NONCE;
    size_t n;
    uint8_t *p;
    int status;

    *items = NULL;
    *size = 0;
    status = checkHead(get32(kc->head + 12), file, fileSize);
    if (status != KC_OK)
        return status;
    /* Another head than the one opened: another password since, or changed. */
    if (CRYPTO_memcmp(file, kc->head, KC_HEAD) != 0)
        return KC_DAMAGED;
    n = fileSize - KC_HEAD - KC_NONCE - KC_TAG;
    if ((p = malloc(n + 1)) == NULL)
        return KC_FAILED;
    status = decrypt(kc->key, nonce, file, KC_HEAD, in, n, p, in + n);
    if (status != KC_OK) {
        free(p);
        return status;
    }
    *items = p;
    *size = n;
    return KC_OK;
}
