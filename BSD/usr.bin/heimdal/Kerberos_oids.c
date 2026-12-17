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
 */

/*
 * The two name-type constants of Kerberos.framework.
 *
 * RFC 2744 (the GSS-API v2 C bindings) declares each name type as an
 * external variable of type gss_OID, "initialized to point to" a static
 * gss_OID_desc (RFC 2744, its description of the name types and the
 * gssapi.h of its appendix: "extern gss_OID GSS_C_NT_USER_NAME;").
 * Programs built against those bindings load the pointer from the symbol.
 *
 * Heimdal 7.8.0 keeps the descriptors (__gss_c_nt_*_oid_desc, its
 * lib/gssapi/gssapi/gssapi.h, whose comments quote the RFC's sentence) and
 * makes each name a macro for the descriptor's address, so it defines no
 * symbol of that name. These two variables give the names the RFC
 * declares, pointing at Heimdal's own descriptors: an OID compared by
 * Heimdal's mechanisms is the one they already know.
 */

#include <gssapi/gssapi.h>

#undef GSS_C_NT_USER_NAME
#undef GSS_C_NT_HOSTBASED_SERVICE

/* {iso(1) member-body(2) US(840) mit(113554) infosys(1) gssapi(2)
 *  generic(1) user_name(1)} */
gss_OID GSS_C_NT_USER_NAME = &__gss_c_nt_user_name_oid_desc;

/* {iso(1) member-body(2) US(840) mit(113554) infosys(1) gssapi(2)
 *  generic(1) service_name(4)} */
gss_OID GSS_C_NT_HOSTBASED_SERVICE = &__gss_c_nt_hostbased_service_oid_desc;
