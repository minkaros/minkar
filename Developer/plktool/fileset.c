/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A kernel collection in the fileset format (MH_FILESET) around the
 * prelinked kernel plktool makes: Darwin 25's kernel on x86-64 reads its
 * kexts' type information and maps them as part of the boot collection
 * only from a fileset (ADR 0003, KX1 stage 2.4, option B2).
 *
 * The prelinked kernel is kept as it is, after a header of its own:
 *
 *   file offset 0   the collection's mach header and load commands:
 *                   - LC_SEGMENT_64 "__TEXT": the collection header, at
 *                     the first page after the prelinked kernel;
 *                   - a copy of every segment of the prelinked kernel, its
 *                     file offsets moved by the header's size ("__TEXT" is
 *                     named "__TEXT_KERNEL" here, so that "__TEXT" is the
 *                     collection's own);
 *                   - LC_FILESET_ENTRY for the kernel (com.apple.kernel)
 *                     and for every kext linked into __PRELINK_TEXT;
 *                   - the kernel's LC_UNIXTHREAD (its entry) and LC_UUID.
 *   file offset H   the prelinked kernel, unchanged but for MH_DYLIB_IN_CACHE
 *                   in the kernel's and each kext's mach header.
 *
 * The kexts are linked by kxld at their final addresses and the kernel is
 * not slid, so the collection carries no chained fixups: the kernel then
 * leaves its contents as they are (kernel_collection_slide).
 *
 * Written for Minkar from the published xnu (EXTERNAL_HEADERS/mach-o/
 * loader.h: MH_FILESET, LC_FILESET_ENTRY, struct fileset_entry_command;
 * osfmk/i386/i386_init.c, osfmk/mach/dyld_kernel_fixups.h, libsa/
 * bootstrap.cpp and libkern/c++/OSKext.cpp: what the kernel reads).
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mach-o/loader.h>

#include "plktool.h"

#ifndef MH_FILESET
#define MH_FILESET              0xc
#endif
#ifndef LC_FILESET_ENTRY
#define LC_FILESET_ENTRY        (0x35 | LC_REQ_DYLD)
#endif
#ifndef MH_DYLIB_IN_CACHE
#define MH_DYLIB_IN_CACHE       0x80000000
#endif

/* As in the published loader.h. */
struct minkar_fileset_entry_command {
	uint32_t cmd;
	uint32_t cmdsize;
	uint64_t vmaddr;
	uint64_t fileoff;
	uint32_t entry_id;      /* offset of the id string in the command */
	uint32_t reserved;
};

#define FILESET_PAGE            0x1000
#define MAX_ENTRIES             512

struct entry {
	char     id[256];
	uint64_t vmaddr;
	uint64_t fileoff;       /* in the prelinked kernel */
};

static uint64_t
round_up(uint64_t v, uint64_t a)
{
	return (v + a - 1) & ~(a - 1);
}

static uint32_t
entry_cmdsize(const char *id)
{
	return (uint32_t)round_up(sizeof(struct minkar_fileset_entry_command) + strlen(id) + 1, 8);
}

CFDataRef
CreateFilesetKernel(CFDataRef prelinkImage, CFArrayRef kexts)
{
	const uint8_t *p = CFDataGetBytePtr(prelinkImage);
	size_t plen = (size_t)CFDataGetLength(prelinkImage);
	const struct mach_header_64 *mh = (const struct mach_header_64 *)p;
	const struct segment_command_64 *prelinkText = NULL;
	const struct load_command *thread = NULL, *uuid = NULL;
	struct entry *entries = NULL;
	uint64_t maxVM = 0, kernelTextVM = 0;
	uint32_t nentries = 0, sizeofcmds = 0, ncmds = 0;
	CFMutableDataRef out = NULL;

	if (plen < sizeof(*mh) || mh->magic != MH_MAGIC_64 || mh->filetype != MH_EXECUTE) {
		fprintf(stderr, "fileset: the prelinked kernel is not a 64-bit kernel\n");
		return NULL;
	}
	entries = calloc(MAX_ENTRIES, sizeof(*entries));
	if (!entries) {
		return NULL;
	}

	/* The prelinked kernel's segments, entry and UUID. */
	const struct load_command *lc = (const struct load_command *)(mh + 1);
	for (uint32_t i = 0; i < mh->ncmds; i++) {
		if (lc->cmd == LC_SEGMENT_64) {
			const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
			if (seg->vmaddr + seg->vmsize > maxVM) {
				maxVM = seg->vmaddr + seg->vmsize;
			}
			if (strncmp(seg->segname, "__TEXT", 16) == 0) {
				kernelTextVM = seg->vmaddr;
			} else if (strncmp(seg->segname, "__PRELINK_TEXT", 16) == 0) {
				prelinkText = seg;
			}
			sizeofcmds += lc->cmdsize;
			ncmds++;
		} else if (lc->cmd == LC_UNIXTHREAD) {
			thread = lc;
		} else if (lc->cmd == LC_UUID) {
			uuid = lc;
		}
		lc = (const struct load_command *)((const uint8_t *)lc + lc->cmdsize);
	}
	if (!thread || !kernelTextVM) {
		fprintf(stderr, "fileset: the kernel has no LC_UNIXTHREAD or __TEXT\n");
		free(entries);
		return NULL;
	}

	/* The kernel, then each kext whose linked image is in __PRELINK_TEXT. */
	snprintf(entries[0].id, sizeof(entries[0].id), "com.apple.kernel");
	entries[0].vmaddr = kernelTextVM;
	entries[0].fileoff = 0;
	nentries = 1;
	for (CFIndex k = 0; kexts && prelinkText && k < CFArrayGetCount(kexts); k++) {
		__OSKextRef kext = (__OSKextRef)CFArrayGetValueAtIndex(kexts, k);
		uint64_t va;

		if (!kext->loadInfo || !kext->bundleID) {
			continue;
		}
		va = kext->loadInfo->linkInfo.vmaddr_TEXT;
		if (va < prelinkText->vmaddr || va >= prelinkText->vmaddr + prelinkText->vmsize) {
			continue;       /* codeless, or not linked into the collection */
		}
		uint64_t off = prelinkText->fileoff + (va - prelinkText->vmaddr);
		if (off + sizeof(struct mach_header_64) > plen ||
		    ((const struct mach_header_64 *)(p + off))->magic != MH_MAGIC_64) {
			continue;
		}
		if (nentries == MAX_ENTRIES) {
			fprintf(stderr, "fileset: more than %d entries\n", MAX_ENTRIES);
			free(entries);
			return NULL;
		}
		CFStringGetCString(kext->bundleID, entries[nentries].id,
		    sizeof(entries[nentries].id), kCFStringEncodingUTF8);
		entries[nentries].vmaddr = va;
		entries[nentries].fileoff = off;
		nentries++;
	}

	/* The collection header: its own __TEXT, the copies, the entries. */
	sizeofcmds += sizeof(struct segment_command_64);
	ncmds++;
	for (uint32_t e = 0; e < nentries; e++) {
		sizeofcmds += entry_cmdsize(entries[e].id);
		ncmds++;
	}
	sizeofcmds += thread->cmdsize;
	ncmds++;
	if (uuid) {
		sizeofcmds += uuid->cmdsize;
		ncmds++;
	}
	uint64_t H = round_up(sizeof(struct mach_header_64) + sizeofcmds, FILESET_PAGE);
	uint64_t headerVM = round_up(maxVM, FILESET_PAGE);

	out = CFDataCreateMutable(kCFAllocatorDefault, 0);
	if (!out) {
		free(entries);
		return NULL;
	}
	CFDataSetLength(out, (CFIndex)(H + plen));
	uint8_t *o = CFDataGetMutableBytePtr(out);
	memcpy(o + H, p, plen);

	struct mach_header_64 *kc = (struct mach_header_64 *)o;
	kc->magic = MH_MAGIC_64;
	kc->cputype = mh->cputype;
	kc->cpusubtype = mh->cpusubtype;
	kc->filetype = MH_FILESET;
	kc->ncmds = ncmds;
	kc->sizeofcmds = sizeofcmds;
	kc->flags = 0;
	kc->reserved = 0;

	uint8_t *w = (uint8_t *)(kc + 1);

	struct segment_command_64 hdr = { 0 };
	hdr.cmd = LC_SEGMENT_64;
	hdr.cmdsize = sizeof(hdr);
	strncpy(hdr.segname, "__TEXT", sizeof(hdr.segname));
	hdr.vmaddr = headerVM;
	hdr.vmsize = H;
	hdr.fileoff = 0;
	hdr.filesize = H;
	hdr.maxprot = hdr.initprot = 1;         /* VM_PROT_READ */
	memcpy(w, &hdr, sizeof(hdr));
	w += sizeof(hdr);

	lc = (const struct load_command *)(mh + 1);
	for (uint32_t i = 0; i < mh->ncmds; i++) {
		if (lc->cmd == LC_SEGMENT_64) {
			struct segment_command_64 *seg = (struct segment_command_64 *)w;
			memcpy(w, lc, lc->cmdsize);
			if (strncmp(seg->segname, "__TEXT", 16) == 0) {
				memset(seg->segname, 0, sizeof(seg->segname));
				strncpy(seg->segname, "__TEXT_KERNEL", sizeof(seg->segname));
			}
			if (seg->filesize) {
				seg->fileoff += H;
			}
			struct section_64 *sect = (struct section_64 *)(seg + 1);
			for (uint32_t s = 0; s < seg->nsects; s++) {
				if (sect[s].offset) {
					sect[s].offset += (uint32_t)H;
				}
			}
			w += lc->cmdsize;
		}
		lc = (const struct load_command *)((const uint8_t *)lc + lc->cmdsize);
	}

	for (uint32_t e = 0; e < nentries; e++) {
		struct minkar_fileset_entry_command fe = { 0 };
		uint32_t size = entry_cmdsize(entries[e].id);
		fe.cmd = LC_FILESET_ENTRY;
		fe.cmdsize = size;
		fe.vmaddr = entries[e].vmaddr;
		fe.fileoff = H + entries[e].fileoff;
		fe.entry_id = sizeof(fe);
		memset(w, 0, size);
		memcpy(w, &fe, sizeof(fe));
		strcpy((char *)w + sizeof(fe), entries[e].id);
		w += size;

		/* Each entry's own header says it is in a collection. */
		struct mach_header_64 *emh = (struct mach_header_64 *)(o + H + entries[e].fileoff);
		emh->flags |= MH_DYLIB_IN_CACHE;
	}

	memcpy(w, thread, thread->cmdsize);
	w += thread->cmdsize;
	if (uuid) {
		memcpy(w, uuid, uuid->cmdsize);
		w += uuid->cmdsize;
	}

	fprintf(stdout, "Fileset: header at 0x%llx, %u entries (the kernel and %u kexts)\n",
	    (unsigned long long)headerVM, nentries, nentries - 1);
	free(entries);
	return out;
}
