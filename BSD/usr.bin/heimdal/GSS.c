/*-
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.

/*
 * What GSS.framework adds to Heimdal's GSS-API, from the public
 * documentation of the GSS framework: iterating over the user's
 * credentials (gss_iter_creds) and three functions on credentials and
 * names (GSSCredentialCopyName, GSSCredentialGetLifetime,
 * GSSNameCreateDisplayString). The rest the framework exports
 * (gss_release_cred, gss_release_name, __gss_krb5_mechanism_oid_desc) is
 * Heimdal's own. Written in a clean room on 19 Dec 2026 (group
 * cr/vscodium-libs) from that documentation's pages for these four
 * functions (their signatures, that the iteration ends with a call
 * whose credential is NULL, and who releases what), from the session's
 * knowledge of them, without network access: the audit is to check each
 * page. Which symbols: VSCodium's imports (~/vscodium-libs-importados.tsv).
 *
 * Credentials are Kerberos 5's, the only mechanism with credentials of
 * their own here: each credential cache of the collection that holds a
 * principal is one credential (gss_krb5_import_cred).
 */

#include <stdlib.h>
#include <string.h>
#include <CoreFoundation/CoreFoundation.h>
#include <gssapi/gssapi.h>
#include <gssapi/gssapi_krb5.h>
#include <krb5.h>

typedef gss_OID gss_iter_OID;

OM_uint32 gss_iter_creds(OM_uint32 *min_stat, OM_uint32 flags, gss_const_OID mech,
                         void (^useriter)(gss_iter_OID, gss_cred_id_t));
gss_name_t GSSCredentialCopyName(gss_cred_id_t cred);
OM_uint32 GSSCredentialGetLifetime(gss_cred_id_t cred);
CFStringRef GSSNameCreateDisplayString(gss_name_t name);

/*
 * Calls useriter with each credential of the mechanism (every mechanism
 * when mech is NULL), which the caller owns and releases with
 * gss_release_cred; then once with a NULL credential, when there are no
 * more. flags is reserved (0).
 */
OM_uint32 gss_iter_creds(OM_uint32 *min_stat, OM_uint32 flags, gss_const_OID mech,
                         void (^useriter)(gss_iter_OID, gss_cred_id_t)) {
    krb5_context context = NULL;
    krb5_cccol_cursor cursor = NULL;
    krb5_ccache id = NULL;
    krb5_error_code ret;

    if (min_stat != NULL)
        *min_stat = 0;
    if (useriter == NULL)
        return GSS_S_CALL_INACCESSIBLE_READ;
    if (mech != GSS_C_NO_OID && !gss_oid_equal(mech, GSS_KRB5_MECHANISM)) {
        useriter(GSS_C_NO_OID, GSS_C_NO_CREDENTIAL);
        return GSS_S_COMPLETE;
    }
    ret = krb5_init_context(&context);
    if (ret == 0)
        ret = krb5_cccol_cursor_new(context, &cursor);
    while (ret == 0 && krb5_cccol_cursor_next(context, cursor, &id) == 0 && id != NULL) {
        krb5_principal principal = NULL;
        gss_cred_id_t cred = GSS_C_NO_CREDENTIAL;
        OM_uint32 minor;

        /* A cache without a principal holds no credential. */
        if (krb5_cc_get_principal(context, id, &principal) == 0) {
            krb5_free_principal(context, principal);
            if (gss_krb5_import_cred(&minor, id, NULL, NULL, &cred) == GSS_S_COMPLETE && cred != GSS_C_NO_CREDENTIAL)
                useriter(GSS_KRB5_MECHANISM, cred);
        }
        krb5_cc_close(context, id);
        id = NULL;
    }
    if (cursor != NULL)
        krb5_cccol_cursor_free(context, &cursor);
    if (context != NULL)
        krb5_free_context(context);
    useriter(GSS_C_NO_OID, GSS_C_NO_CREDENTIAL);
    return GSS_S_COMPLETE;
}

/* The credential's name, which the caller releases with gss_release_name;
   NULL when it has none. */
gss_name_t GSSCredentialCopyName(gss_cred_id_t cred) {
    OM_uint32 minor;
    gss_name_t name = GSS_C_NO_NAME;

    if (cred == GSS_C_NO_CREDENTIAL)
        return GSS_C_NO_NAME;
    if (gss_inquire_cred(&minor, cred, &name, NULL, NULL, NULL) != GSS_S_COMPLETE)
        return GSS_C_NO_NAME;
    return name;
}

/* The seconds the credential has left: 0 when it has expired or cannot
   be asked, GSS_C_INDEFINITE when it does not expire. */
OM_uint32 GSSCredentialGetLifetime(gss_cred_id_t cred) {
    OM_uint32 minor, lifetime = 0;

    if (cred == GSS_C_NO_CREDENTIAL)
        return 0;
    if (gss_inquire_cred(&minor, cred, NULL, &lifetime, NULL, NULL) != GSS_S_COMPLETE)
        return 0;
    return lifetime;
}

/* The name as it is displayed (gss_display_name), as a string the caller
   releases; NULL when it cannot be displayed. */
CFStringRef GSSNameCreateDisplayString(gss_name_t name) {
    OM_uint32 minor;
    gss_buffer_desc buffer = GSS_C_EMPTY_BUFFER;
    CFStringRef string;

    if (name == GSS_C_NO_NAME)
        return NULL;
    if (gss_display_name(&minor, name, &buffer, NULL) != GSS_S_COMPLETE)
        return NULL;
    string = CFStringCreateWithBytes(kCFAllocatorDefault, buffer.value, (CFIndex)buffer.length, kCFStringEncodingUTF8,
                                     false);
    gss_release_buffer(&minor, &buffer);
    return string;
}
