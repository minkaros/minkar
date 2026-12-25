/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A keychain's file (store.c): on the host,
 *   cc -I.. store-test.c ../store.c -lcrypto && ./a.out
 */

#include "store.h"
#include <openssl/evp.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int bad;
static void check(int ok, const char *what) {
    printf("  %s  %s\n", ok ? "ok  " : "FAIL", what);
    bad |= !ok;
}
static int holds(const uint8_t *p, size_t n, const void *s, size_t l) {
    for (size_t i = 0; i + l <= n; i++)
        if (memcmp(p + i, s, l) == 0)
            return 1;
    return 0;
}
static int has(const uint8_t *p, size_t n, const char *s) {
    return holds(p, n, s, strlen(s));
}
#define PW "correct horse", 13
#define NEW "battery staple", 14

int main(void) {
    static const char items[] = "account=me secret=hunter2-hunter2";
    kc_open_t a, b;
    uint8_t *file, *file2, *out;
    size_t size, size2, n;

    /* RFC 6070's shape with SHA-512: a published vector, so the KDF is the
       one it says (password, salt, 1 iteration, first 32 bytes). */
    static const uint8_t vector[32] = { 0x86, 0x7f, 0x70, 0xcf, 0x1a, 0xde, 0x02, 0xcf, 0xf3, 0x75, 0x25, 0x99, 0xa3, 0xa5, 0x3d, 0xc4,
                                        0xaf, 0x34, 0xc7, 0xa6, 0x69, 0x81, 0x5a, 0xe5, 0xd5, 0x13, 0x55, 0x4e, 0x1c, 0x8c, 0xf2, 0x52 };
    uint8_t got[32];
    PKCS5_PBKDF2_HMAC("password", 8, (const unsigned char *)"salt", 4, 1, EVP_sha512(), 32, got);
    check(memcmp(got, vector, 32) == 0, "PBKDF2-HMAC-SHA-512's published vector");

    check(kc_create(&a, 501, PW, KC_ITERATIONS) == KC_OK && kc_seal(&a, (const uint8_t *)items, sizeof(items), &file, &size) == KC_OK,
          "a keychain is made and written");
    check(!has(file, size, "hunter2") && !has(file, size, "account") && !has(file, size, "correct"), "nothing of it is readable");
    check(!holds(file, size, a.key, KC_KEY), "nor its key");
    check(kc_unlock(&b, 501, file, size, PW) == KC_OK && kc_unseal(&b, file, size, &out, &n) == KC_OK && n == sizeof(items) &&
              memcmp(out, items, n) == 0, "the password opens it, whole");
    free(out);
    check(kc_unlock(&b, 501, file, size, "Correct horse", 13) == KC_WRONG_PASSWORD && b.key[0] == 0 && b.key[31] == 0, "another password does not");
    check(kc_unlock(&b, 501, file, size, "", 0) == KC_WRONG_PASSWORD, "nor an empty one");
    check(kc_unlock(&b, 502, file, size, PW) == KC_DAMAGED, "another user's is refused");

    kc_seal(&a, (const uint8_t *)items, sizeof(items), &file2, &size2);
    check(size == size2 && memcmp(file + KC_HEAD, file2 + KC_HEAD, size - KC_HEAD) != 0, "written twice, it is not the same");
    free(file2);

    /* Any byte changed, in the head or the items: never the items. */
    int opened = 0;
    for (size_t i = 0; i < size; i++) {
        file[i] ^= 1;
        if (i >= KC_HEAD) {
            if (kc_unseal(&a, file, size, &out, &n) == KC_OK)
                opened++, free(out);
        } else if (i < 16 || i % 16 == 0) {
            /* The iterations' bytes: refused, or a slow wrong password. */
            if ((i < 8 || i > 11) && kc_unlock(&b, 501, file, size, PW) == KC_OK)
                opened++;
            if (kc_unseal(&a, file, size, &out, &n) == KC_OK)
                opened++, free(out);
        }
        file[i] ^= 1;
    }
    check(opened == 0, "a changed byte never opens");
    check(kc_unseal(&a, file, size - 1, &out, &n) != KC_OK && kc_unlock(&b, 501, file, 20, PW) == KC_DAMAGED, "nor a cut file");
    file[8] = file[9] = file[10] = 0; file[11] = 1;
    check(kc_unlock(&b, 501, file, size, PW) == KC_DAMAGED, "too few iterations are refused");
    free(file);

    check(kc_set_password(&a, NEW, KC_ITERATIONS) == KC_OK && kc_seal(&a, (const uint8_t *)items, sizeof(items), &file, &size) == KC_OK &&
              kc_unlock(&b, 501, file, size, NEW) == KC_OK && kc_unseal(&b, file, size, &out, &n) == KC_OK && memcmp(out, items, n) == 0,
          "a new password opens the same items");
    free(out);
    check(kc_unlock(&b, 501, file, size, PW) == KC_WRONG_PASSWORD, "and the old one no more");
    free(file);
    check(kc_seal(&a, NULL, 0, &file, &size) == KC_OK && kc_unseal(&a, file, size, &out, &n) == KC_OK && n == 0, "an empty keychain");
    free(out);
    free(file);
    kc_forget(&a);
    check(a.key[0] == 0 && a.key[31] == 0, "locked, its key is gone");
    return bad;
}
