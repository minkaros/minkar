/*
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

#ifndef MINKAR_CODE_INTEGRITY_H
#define MINKAR_CODE_INTEGRITY_H

#include <IOKit/IOLib.h>
#include <libkern/c++/OSDictionary.h>

extern "C" {
#include <sys/codesign.h>
#include <kern/cs_blobs.h>
}

#define LOG(fmt, ...)	IOLog("MinkarCodeIntegrity: " fmt "\n", ##__VA_ARGS__)

/*
 * The signature's XML entitlements, unserialized. Returns 0 with *dict NULL
 * when the signature has none. When xml is not NULL it also gets a copy of
 * the XML blob (IOMallocData, *xml_len bytes), which the caller frees.
 */
int mci_copy_entitlements(struct cs_blob *blob, OSDictionary **dict,
    CS_GenericBlob **xml, size_t *xml_len);

/*
 * Registers the AMFI and image4 interfaces with the kernel (AMFIInterface.cpp).
 * Called from the kext's start, which runs from mac_policy_initmach, before
 * the kernel initializes its trust cache runtime and before lockdown.
 */
void mci_register_interfaces(void);

/* A new, empty entitlements object for a signature (released by the caller). */
OSObject *mci_entitlements_create(void);

/* dyld's policy for a process (AMFIInterface.cpp). */
uint64_t mci_dyld_policy(struct proc *p, uint64_t input);

/* The provisioning profile service (ProfileService.cpp, ProfileService.h). */
int mci_profile_init(void);
int mci_profile_wait(struct proc *p, user_addr_t arg);
int mci_profile_reply(struct proc *p, user_addr_t arg);
/* 0 when profilecheckd allows p's launch; else EPERM and why, in reason. */
int mci_profile_check(struct proc *p, struct cs_blob *blob, char *reason, size_t reasonlen);

/* mpo_policy_syscall's calls (__mac_syscall("MinkarCodeIntegrity", ...));
   2 and 3 are the profile service's (ProfileService.h). */
#define MCI_SYSCALL_DYLD_POLICY	1
struct mci_dyld_policy_args {
	uint64_t input;		/* dyld's input flags */
	uint64_t output;	/* the answer */
};

#endif /* MINKAR_CODE_INTEGRITY_H */
