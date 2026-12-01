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

/*
 * hfs.util: the HFS file system's utility for DiskArbitration and diskutil.
 * Written for Minkar, in a clean room, from what its callers ask of it:
 *
 *   hfs.util -p DEVICE removable|fixed readonly|writable
 *	The volume's name on standard output (UTF-8, composed); exits FSUR_RECOGNIZED for an HFS Plus, HFSX or HFS volume,
 *	FSUR_UNRECOGNIZED otherwise (diskarbitrationd's DAFileSystemProbe).
 *   hfs.util -k DEVICE
 *	The volume's UUID (8-4-4-4-12); exits FSUR_IO_SUCCESS
 *	(DAFileSystem.c's "get UUID" command, which DABase.c parses).
 *   hfs.util -J MOUNTPOINT
 *	Makes a mounted HFS Plus volume journaled (diskutil enableJournal).
 *
 * DEVICE is a name such as disk2s2 (its raw node, /dev/rdisk2s2, is read)
 * or a path. The on-disk structures are hfs_format.h's; the UUID is
 * derived as the kernel's hfs_getvoluuid does (hfs_vfsops.c, over the
 * Finder info's bytes as hfs_MountHFSPlusVolume copies them); journaling
 * is turned on through the kernel's HFS_ENABLE_JOURNALING sysctl, with the
 * files and arguments its handler checks (hfs_vfsops.c), and a journal
 * sized as newfs_hfs sizes it.
 */

#include <sys/types.h>
#include <sys/param.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/loadable_fs.h>
#include <sys/disk.h>

#include <CommonCrypto/CommonDigest.h>
#include <CoreFoundation/CoreFoundation.h>
#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <libkern/OSByteOrder.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <hfs/hfs_format.h>
#include <hfs/hfs_mount.h>

#define BE16(x)	OSSwapBigToHostInt16(x)
#define BE32(x)	OSSwapBigToHostInt32(x)
#define BE64(x)	OSSwapBigToHostInt64(x)

/* An HFS or HFS Plus volume as read from its device. */
struct volume {
	int		fd;
	uint64_t	offset;		/* of the HFS Plus volume in the device */
	int		plus;		/* HFS Plus or HFSX (else plain HFS) */
	HFSPlusVolumeHeader vh;		/* when plus */
	HFSMasterDirectoryBlock mdb;	/* when plain HFS */
};

static int
read_at(int fd, uint64_t offset, void *buf, size_t len)
{
	/* The raw device wants whole sectors: read around them. */
	uint32_t sector = 512;
	uint64_t start, end;
	uint8_t *tmp;
	ssize_t n;

	(void) ioctl(fd, DKIOCGETBLOCKSIZE, &sector);
	if (sector == 0)
		sector = 512;
	start = offset / sector * sector;
	end = (offset + len + sector - 1) / sector * sector;
	if ((tmp = malloc(end - start)) == NULL)
		return (-1);
	n = pread(fd, tmp, end - start, (off_t)start);
	if (n < 0 || (uint64_t)n < end - start) {
		free(tmp);
		return (-1);
	}
	memcpy(buf, tmp + (offset - start), len);
	free(tmp);
	return (0);
}

/* Opens DEVICE's raw node and finds its volume header. */
static int
open_volume(const char *device, struct volume *v)
{
	char path[MAXPATHLEN];
	uint16_t sig;

	if (strchr(device, '/') != NULL)
		strlcpy(path, device, sizeof(path));
	else
		snprintf(path, sizeof(path), "/dev/r%s", device);
	memset(v, 0, sizeof(*v));
	if ((v->fd = open(path, O_RDONLY)) < 0)
		return (-1);
	/* Both headers sit 1024 bytes into the volume. */
	if (read_at(v->fd, 1024, &v->mdb, sizeof(v->mdb)) != 0)
		return (-1);
	sig = BE16(v->mdb.drSigWord);
	if (sig == kHFSPlusSigWord || sig == kHFSXSigWord) {
		if (read_at(v->fd, 1024, &v->vh, sizeof(v->vh)) != 0)
			return (-1);
		v->plus = 1;
		return (0);
	}
	if (sig != kHFSSigWord)
		return (-1);
	if (BE16(v->mdb.drEmbedSigWord) != kHFSPlusSigWord)
		return (0);	/* plain HFS */
	/* An HFS wrapper holding an HFS Plus volume. */
	v->offset = (uint64_t)BE16(v->mdb.drAlBlSt) * 512 +
	    (uint64_t)BE16(v->mdb.drEmbedExtent.startBlock) * BE32(v->mdb.drAlBlkSiz);
	if (read_at(v->fd, v->offset + 1024, &v->vh, sizeof(v->vh)) != 0)
		return (-1);
	sig = BE16(v->vh.signature);
	if (sig != kHFSPlusSigWord && sig != kHFSXSigWord)
		return (-1);
	v->plus = 1;
	return (0);
}

/* Reads LEN bytes at OFFSET of the catalog file (its first eight extents). */
static int
read_catalog(struct volume *v, uint64_t offset, void *buf, size_t len)
{
	uint32_t bs = BE32(v->vh.blockSize);
	uint64_t ext_start = 0;

	for (int i = 0; i < kHFSPlusExtentDensity; i++) {
		const HFSPlusExtentDescriptor *e = &v->vh.catalogFile.extents[i];
		uint64_t ext_len = (uint64_t)BE32(e->blockCount) * bs;

		if (ext_len == 0)
			break;
		if (offset >= ext_start && offset + len <= ext_start + ext_len)
			return (read_at(v->fd, v->offset +
			    (uint64_t)BE32(e->startBlock) * bs + (offset - ext_start),
			    buf, len));
		ext_start += ext_len;
	}
	return (-1);	/* in the overflow extents: not needed for the root */
}

/* Record I of a B-tree node: its start and length. */
static int
node_record(const uint8_t *node, uint16_t nodesize, int i,
    const uint8_t **rec, size_t *len)
{
	uint16_t n = BE16(((const BTNodeDescriptor *)node)->numRecords);
	uint16_t start, end;

	if (i >= n)
		return (-1);
	start = BE16(*(const uint16_t *)(node + nodesize - 2 * (i + 1)));
	end = BE16(*(const uint16_t *)(node + nodesize - 2 * (i + 2)));
	if (start < sizeof(BTNodeDescriptor) || end > nodesize || end <= start)
		return (-1);
	*rec = node + start;
	*len = end - start;
	return (0);
}

/*
 * The name of the root folder, which is the volume's: its thread record,
 * keyed by the root's ID and an empty name, the smallest key with that
 * parent ID. Returns the name in UTF-16 (big-endian) and its length.
 */
static int
root_name(struct volume *v, uint16_t *name, int *len)
{
	BTHeaderRec hdr;
	uint8_t first[512];
	uint8_t *node = NULL;
	uint16_t nodesize;
	uint32_t n;
	int depth = 0, ret = -1;

	if (read_catalog(v, 0, first, sizeof(first)) != 0)
		return (-1);
	memcpy(&hdr, first + sizeof(BTNodeDescriptor), sizeof(hdr));
	nodesize = BE16(hdr.nodeSize);
	n = BE32(hdr.rootNode);
	if (nodesize < 512 || (node = malloc(nodesize)) == NULL)
		return (-1);
	while (n != 0 && depth++ < 16) {
		const BTNodeDescriptor *d = (const BTNodeDescriptor *)node;
		uint32_t child = 0;

		if (read_catalog(v, (uint64_t)n * nodesize, node, nodesize) != 0)
			break;
		for (int i = 0; ; i++) {
			const uint8_t *rec;
			size_t rlen;
			const HFSPlusCatalogKey *key;
			uint16_t klen;

			if (node_record(node, nodesize, i, &rec, &rlen) != 0)
				break;
			key = (const HFSPlusCatalogKey *)rec;
			klen = BE16(key->keyLength);
			if (BE32(key->parentID) > kHFSRootFolderID ||
			    (BE32(key->parentID) == kHFSRootFolderID &&
			    BE16(key->nodeName.length) > 0)) {
				if (d->kind == kBTLeafNode)
					goto done;	/* past it: absent */
				break;
			}
			if (d->kind == kBTIndexNode) {
				if (2 + (size_t)klen + 4 <= rlen)
					child = BE32(*(const uint32_t *)(rec + 2 + klen));
				continue;
			}
			if (d->kind == kBTLeafNode &&
			    BE32(key->parentID) == kHFSRootFolderID) {
				const HFSPlusCatalogThread *t =
				    (const HFSPlusCatalogThread *)(rec + 2 + klen);
				int l;

				if (2 + (size_t)klen + sizeof(*t) - sizeof(t->nodeName.unicode) > rlen ||
				    BE16(t->recordType) != kHFSPlusFolderThreadRecord)
					goto done;
				l = BE16(t->nodeName.length);
				if (l > 255)
					goto done;
				memcpy(name, t->nodeName.unicode, (size_t)l * 2);
				*len = l;
				ret = 0;
				goto done;
			}
		}
		if (d->kind != kBTIndexNode)
			break;
		n = child;
	}
done:
	free(node);
	return (ret);
}

/*
 * Prints S as UTF-8 in its composed form (HFS Plus keeps names decomposed;
 * DiskArbitration makes the mount point and the name users see from this,
 * and composed text is what text tools expect: Minkar's choice), '/' shown
 * as ':' (as the kernel shows HFS names).
 */
static void
print_name(CFStringRef s)
{
	char buf[1024];
	CFMutableStringRef m;
	Boolean ok;

	if (s == NULL || (m = CFStringCreateMutableCopy(NULL, 0, s)) == NULL)
		return;
	CFStringNormalize(m, kCFStringNormalizationFormC);
	ok = CFStringGetCString(m, buf, sizeof(buf), kCFStringEncodingUTF8);
	CFRelease(m);
	if (!ok)
		return;
	for (char *p = buf; *p != '\0'; p++)
		if (*p == '/')
			*p = ':';
	printf("%s\n", buf);
}

static int
probe(const char *device)
{
	struct volume v;
	CFStringRef s = NULL;

	if (open_volume(device, &v) != 0)
		return (FSUR_UNRECOGNIZED);
	if (v.plus) {
		uint16_t name[255];
		int len = 0;

		if (root_name(&v, name, &len) == 0)
			s = CFStringCreateWithBytes(NULL, (const UInt8 *)name,
			    (CFIndex)len * 2, kCFStringEncodingUTF16BE, false);
	} else {
		/* Plain HFS: a Pascal string in Mac OS Roman. */
		s = CFStringCreateWithPascalString(NULL, v.mdb.drVN,
		    kCFStringEncodingMacRoman);
	}
	print_name(s);
	if (s != NULL)
		CFRelease(s);
	close(v.fd);
	return (FSUR_RECOGNIZED);
}

/* The volume's UUID: version 3 (MD5) in HFS's name space, as the kernel. */
static int
get_uuid(const char *device)
{
	static const uint8_t ns[16] = {
		0xB3, 0xE2, 0x0F, 0x39, 0xF2, 0x92, 0x11, 0xD6,
		0x97, 0xA4, 0x00, 0x30, 0x65, 0x43, 0xEC, 0xAC
	};	/* HFS_UUID_NAMESPACE_ID, hfs_format.h */
	struct volume v;
	uint32_t fi[2];
	uint8_t raw[8], md[CC_MD5_DIGEST_LENGTH];
	CC_MD5_CTX c;

	if (open_volume(device, &v) != 0)
		return (FSUR_UNRECOGNIZED);
	/* As the kernel copies them: the bytes on disk, not swapped. */
	if (v.plus) {
		/* Words 6 and 7 of the header's 32 bytes of Finder info. */
		memcpy(fi, &v.vh.finderInfo[24], sizeof(fi));
	} else {
		fi[0] = v.mdb.drFndrInfo[6];
		fi[1] = v.mdb.drFndrInfo[7];
	}
	close(v.fd);
	if (fi[0] == 0 && fi[1] == 0) {
		warnx("%s: the volume has no identifier", device);
		return (FSUR_IO_FAIL);
	}
	/* The kernel hashes the two words as its copy holds them. */
	memcpy(raw, fi, sizeof(raw));
	CC_MD5_Init(&c);
	CC_MD5_Update(&c, ns, sizeof(ns));
	CC_MD5_Update(&c, raw, sizeof(raw));
	CC_MD5_Final(md, &c);
	md[6] = 0x30 | (md[6] & 0x0F);
	md[8] = 0x80 | (md[8] & 0x3F);
	printf("%02X%02X%02X%02X-%02X%02X-%02X%02X-%02X%02X-"
	    "%02X%02X%02X%02X%02X%02X\n",
	    md[0], md[1], md[2], md[3], md[4], md[5], md[6], md[7],
	    md[8], md[9], md[10], md[11], md[12], md[13], md[14], md[15]);
	return (FSUR_IO_SUCCESS);
}

/* The journal's size for a volume of SIZE bytes, as newfs_hfs picks it. */
static uint64_t
journal_size(uint64_t size, uint32_t blocksize, uint32_t sectorsize)
{
	uint64_t scale = size / ((uint64_t)100 * 1024 * 1024 * 1024);
	uint64_t min = (uint64_t)sectorsize / 16 * sectorsize;
	uint64_t js;

	if (scale > 64)
		scale = 64;
	js = (uint64_t)8 * 1024 * 1024 * (scale + 1);
	if (js < min)
		js = min;
	if (size < (uint64_t)128 * 1024 * 1024)
		js = (512 * 1024 > min) ? 512 * 1024 : min;
	if (js > (uint64_t)512 * 1024 * 1024)
		js = (uint64_t)512 * 1024 * 1024;
	if (js < blocksize)
		js = blocksize;
	return ((js + blocksize - 1) / blocksize * blocksize);
}

/*
 * Creates a contiguous file NAME of LEN bytes in the current directory
 * (the volume's root) and returns its first allocation block.
 */
static int
make_contiguous(const char *name, uint64_t len, uint32_t blocksize,
    uint32_t *block)
{
	fstore_t fst;
	struct log2phys l2p;
	int fd;

	if ((fd = open(name, O_CREAT | O_EXCL | O_RDWR, 0400)) < 0) {
		warn("%s", name);
		return (-1);
	}
	memset(&fst, 0, sizeof(fst));
	fst.fst_flags = F_ALLOCATECONTIG | F_ALLOCATEALL;
	fst.fst_posmode = F_PEOFPOSMODE;
	fst.fst_length = (off_t)len;
	if (fcntl(fd, F_PREALLOCATE, &fst) != 0 ||
	    ftruncate(fd, (off_t)len) != 0 || fsync(fd) != 0) {
		warn("%s: cannot allocate %llu contiguous bytes", name,
		    (unsigned long long)len);
		goto fail;
	}
	memset(&l2p, 0, sizeof(l2p));
	l2p.l2p_contigbytes = (off_t)len;
	l2p.l2p_devoffset = 0;
	if (fcntl(fd, F_LOG2PHYS_EXT, &l2p) != 0 ||
	    (uint64_t)l2p.l2p_contigbytes < len) {
		warnx("%s: not contiguous", name);
		goto fail;
	}
	*block = (uint32_t)((uint64_t)l2p.l2p_devoffset / blocksize);
	(void) fchflags(fd, UF_NODUMP | UF_HIDDEN);
	close(fd);
	return (0);
fail:
	close(fd);
	(void) unlink(name);
	return (-1);
}

static int
enable_journal(const char *mountpoint)
{
	struct statfs sf;
	struct vfsconf vfc;
	struct volume v;
	char raw[MAXPATHLEN];
	uint32_t bs, sectorsize = 512, jib_block, jnl_block;
	uint64_t jsize;
	int mib[6];

	if (statfs(mountpoint, &sf) != 0)
		err(1, "%s", mountpoint);
	if (strcmp(sf.f_fstypename, "hfs") != 0)
		errx(1, "%s: not an HFS Plus volume", mountpoint);
	/* Its raw node: the block node of a mounted volume may not be read. */
	if (strncmp(sf.f_mntfromname, "/dev/disk", 9) == 0)
		snprintf(raw, sizeof(raw), "/dev/r%s", sf.f_mntfromname + 5);
	else
		strlcpy(raw, sf.f_mntfromname, sizeof(raw));
	if (open_volume(raw, &v) != 0 || !v.plus)
		errx(1, "%s: cannot read its HFS Plus volume header", mountpoint);
	(void) ioctl(v.fd, DKIOCGETBLOCKSIZE, &sectorsize);
	close(v.fd);
	if (BE32(v.vh.attributes) & kHFSVolumeJournaledMask)
		errx(1, "%s: already journaled", mountpoint);
	if (v.offset != 0)
		errx(1, "%s: an HFS Plus volume in an HFS wrapper", mountpoint);
	bs = BE32(v.vh.blockSize);
	jsize = journal_size((uint64_t)BE32(v.vh.totalBlocks) * bs, bs, sectorsize);
	if (getvfsbyname("hfs", &vfc) != 0)
		err(1, "hfs");
	/* The kernel finds the volume from the current directory. */
	if (chdir(mountpoint) != 0)
		err(1, "%s", mountpoint);
	if (make_contiguous(".journal_info_block", bs, bs, &jib_block) != 0)
		return (1);
	if (make_contiguous(".journal", jsize, bs, &jnl_block) != 0) {
		(void) unlink(".journal_info_block");
		return (1);
	}
	mib[0] = CTL_VFS;
	mib[1] = vfc.vfc_typenum;
	mib[2] = HFS_ENABLE_JOURNALING;
	mib[3] = (int)jib_block;
	mib[4] = (int)jnl_block;
	mib[5] = (int)jsize;
	if (sysctl(mib, 6, NULL, NULL, NULL, 0) != 0) {
		warn("%s: the kernel did not enable journaling", mountpoint);
		(void) unlink(".journal");
		(void) unlink(".journal_info_block");
		return (1);
	}
	return (0);
}

static void
usage(void)
{
	fprintf(stderr,
	    "usage: hfs.util -p device removable|fixed readonly|writable\n"
	    "       hfs.util -k device\n"
	    "       hfs.util -J mountpoint\n");
	exit(FSUR_INVAL);
}

int
main(int argc, char *argv[])
{
	if (argc < 3 || argv[1][0] != '-' || argv[1][2] != '\0')
		usage();
	switch (argv[1][1]) {
	case 'p':
		if (argc != 3 && argc != 5)
			usage();
		return (probe(argv[2]));
	case 'k':
		if (argc != 3)
			usage();
		return (get_uuid(argv[2]));
	case 'J':
		if (argc != 3)
			usage();
		return (enable_journal(argv[2]));
	default:
		usage();
	}
	return (FSUR_INVAL);
}
