/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * libelf's error codes, written for Minkar from how libelf uses them: a
 * code goes to _elf_seterr (as its Msg) or into a section's s_err, where 0
 * means no error, so every code is nonzero. error.c turns any of them into
 * the same message (its MSG_INTL), and defines EINF_NULLERROR and
 * EBUG_THRDKEY itself.
 */

#ifndef	_LIBELF_MSG_H
#define	_LIBELF_MSG_H

typedef int Msg;

enum {
	EBUG_COOKSTAT = 1,
	EBUG_COOKTYPE,
	EBUG_SCNLIST,
	EBUG_THRDSET,
	EDATA_CLASS,
	EDATA_ELF,
	EDATA_READLOCKS,
	EDATA_READUNLOCKS,
	EDATA_SCN,
	EDF_EHALLOC,
	EDF_PHALLOC,
	EDF_RDKERNTYPE,
	EDF_READ,
	EDF_SHALLOC,
	EDF_WRITE,
	EFMT_DATA,
	EFMT_EHDRSZ,
	EFMT_ENTSZ,
	EFMT_PHDRSZ,
	EFMT_PHTAB,
	EFMT_SHDRSZ,
	EFMT_SHTAB,
	EFMT_VER2,
	EFMT_VM,
	EIO_FBIG,
	EIO_FSZ,
	EIO_VM,
	EMEM_DATA,
	EMEM_EHDR,
	EMEM_ELF,
	EMEM_ERRMSG,
	EMEM_PHDR,
	EMEM_SCN,
	EMEM_SHDR,
	EMEM_SNODE,
	EMEM_VM,
	EREQ_BEGIN,
	EREQ_CLASS,
	EREQ_CNTLCMD,
	EREQ_CNTLWRT,
	EREQ_DATA,
	EREQ_DSZ,
	EREQ_ENCODE,
	EREQ_NDX,
	EREQ_NOFD,
	EREQ_NOTSUP,
	EREQ_RAND,
	EREQ_RDWR,
	EREQ_TYPE,
	EREQ_VER,
	ESEQ_VER
};

#endif /* _LIBELF_MSG_H */
