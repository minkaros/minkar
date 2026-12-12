SUBDIR = 
MK_WERROR = no

LIB = dfa
SRCS =  BTree.c \
        BTreeAllocate.c \
        BTreeMiscOps.c \
        BTreeNodeOps.c \
        BTreeScanner.c \
        BTreeTreeOps.c \
        BlockCache.c \
        CatalogCheck.c \
        HardLinkCheck.c \
        SAllocate.c \
        SBTree.c \
        SCatalog.c \
        SControl.c \
        SDevice.c \
        SExtents.c \
        SKeyCompare.c \
        SRebuildBTree.c \
        SRepair.c \
        SStubs.c \
        SUtils.c \
        SVerify1.c \
        SVerify2.c \
        VolumeBitmapCheck.c \
        dirhardlink.c \
        fsck_journal.c \
        hfs_endian.c \
        uuid.c \
        DecompData.h \
        DecompDataEnums.h
MAN = 

LIBUTIL = ${ROOT_SOURCE_DIR}/BSD/lib/libutil
IOKIT_STORAGE = ${ROOT_SOURCE_DIR}/Kernel/Extensions/IOStorageFamily
CFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -DBSD -DDEBUG_BUILD \
        -I${.OBJDIR} -I${.CURDIR} -I${.CURDIR}/include -I${.CURDIR:H}/../mount_hfs/include \
        -I${LIBUTIL} -I${IOKIT_STORAGE}
LDFLAGS = --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
        -fuse-ld=${LD} -L${ROOT_BINARY_DIR}${LIBUTIL} -lutil

# CatalogCheck.c's decomposition tables, made by the build from the
# kernel's combining classes and the Unicode data in unicode/ (see
# gen_decompdata.py); they are not kept in the tree.
UTFCONVDATA = ${ROOT_SOURCE_DIR}/Kernel/xnu/bsd/vfs/vfs_utfconvdata.h
DECOMP_INPUTS = ${.CURDIR}/unicode/UnicodeData-2.1.2.txt \
        ${.CURDIR}/unicode/UnicodeData-3.1.0.txt ${UTFCONVDATA}
CLEANFILES += DecompData.h DecompDataEnums.h

# One run writes both; DecompDataEnums.h follows DecompData.h.
DecompData.h: ${.CURDIR}/gen_decompdata.py ${DECOMP_INPUTS}
	python3 -B ${.CURDIR}/gen_decompdata.py ${DECOMP_INPUTS} ${.OBJDIR}
DecompDataEnums.h: DecompData.h
CatalogCheck.o: DecompData.h DecompDataEnums.h

.include <bsd.lib.mk>
