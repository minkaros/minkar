/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * bcunlock: the tests' user opens its keychain with its login password,
 * read from the standard input, as the login window or the window that
 * asks for it would (an automatic login leaves it locked; ADR 0009). In
 * the test image only. Prints keychaind's answer; exits 0 when it is open.
 */

#include <stdio.h>
#include <string.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include "KeychainItem.h"

int main(void) {
    char password[1024] = "";
    xpc_pipe_t pipe = xpc_pipe_create(KEYCHAIND_SERVICE, XPC_PIPE_PRIVILEGED);
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply = NULL;
    int64_t status = -1;

    if (fgets(password, sizeof(password), stdin) != NULL)
        password[strcspn(password, "\n")] = '\0';
    xpc_dictionary_set_string(request, "op", "unlock");
    xpc_dictionary_set_string(request, "password", password);
    if (pipe != NULL && xpc_pipe_routine(pipe, request, &reply) == 0 && reply != NULL)
        status = xpc_dictionary_get_int64(reply, "status");
    printf("bcunlock: %lld\n", status);
    return status != 0;
}
