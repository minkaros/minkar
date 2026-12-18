/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * SecRandomCopyBytes: the system's cryptographically secure generator
 * (arc4random_buf, which the kernel's entropy seeds). Its header is the
 * APSL one of base/. Any generator reference means the default one, as
 * the header says.
 */

#include <Security/SecRandom.h>
#include <stdlib.h>

const SecRandomRef kSecRandomDefault = NULL;

int SecRandomCopyBytes(SecRandomRef rnd, size_t count, void *bytes) {
    (void)rnd;
    if (count == 0)
        return 0;
    if (bytes == NULL)
        return -1;
    arc4random_buf(bytes, count);
    return 0;
}
