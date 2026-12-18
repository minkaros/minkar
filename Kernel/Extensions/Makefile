SUBDIR = AppleAPIC IOACPIFamily IOPCIFamily IOStorageFamily \
	 msdosfs exfat apfs ApfsFileSystemDriver hfs AppleFileSystemDriver MinkarAHCIPort \
	 IOGraphics corecrypto pthread IOHIDFamily ApplePS2Controller \
	 AppleI386PCI IONetworkingFamily MinkarE1000 MinkarBGE MinkarVirtio MinkarNVMe \
	 MinkarDRM IOUSBFamily MinkarXHCIPort MinkarUSB MinkarDiskImage MinkarFSCompression MinkarCodeIntegrity MinkarSandbox \
	 IOAudioFamily MinkarHDA

all: kernelcache
.for target_dir in ${MINKAR_SDKROOT}/System/Library/Extensions \
  ${SYSROOT_DIR}/System/Library/Extensions
	mkdir -p ${target_dir}
.for kext in ${SUBDIR}
	rsync -rlc ${.OBJDIR}/${kext}/${kext:S/IOGraphics/IOGOPFramebuffer/}.kext ${target_dir}/
.endfor
	# hfs's encodings go inside it, as on macOS, so a load of hfs finds them.
	mkdir -p ${target_dir}/hfs.kext/Contents/PlugIns
	rsync -rlc ${.OBJDIR}/hfs/hfs_encodings/hfs_encodings.kext \
	    ${target_dir}/hfs.kext/Contents/PlugIns/
.endfor

EXTENSIONS = ${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/Extensions
XNU_OBJDIR = ${ROOT_BINARY_DIR}${ROOT_SOURCE_DIR}/Kernel/xnu

# Made again when the kernel is, not only when a kext is: a kernel built
# alone (ONLY_STAGE=Kernel) would otherwise boot from the old cache.
kernelcache: ${SUBDIR} ${XNU_OBJDIR}/sym/kernel
	@echo Generating prelinked kernel cache
	${TOOLS}/plktool --fileset ${.OBJDIR}/${.TARGET}.tmp \
	${XNU_OBJDIR}/sym/kernel \
	${XNU_OBJDIR}/sym/System.kext \
	${XNU_OBJDIR}/sym/System.kext/PlugIns/* \
	${EXTENSIONS}/IOACPIFamily/IOACPIFamily.kext \
	${EXTENSIONS}/AppleAPIC/AppleAPIC.kext \
	${EXTENSIONS}/ApplePS2Controller/ApplePS2Controller.kext \
	${EXTENSIONS}/IOPCIFamily/IOPCIFamily.kext \
	${EXTENSIONS}/AppleI386PCI/AppleI386PCI.kext \
	${EXTENSIONS}/corecrypto/corecrypto.kext \
	${EXTENSIONS}/pthread/pthread.kext \
	${EXTENSIONS}/MinkarAHCIPort/MinkarAHCIPort.kext \
	${EXTENSIONS}/IOStorageFamily/IOStorageFamily.kext \
	${EXTENSIONS}/AppleFileSystemDriver/AppleFileSystemDriver.kext \
	${EXTENSIONS}/hfs/hfs_encodings/hfs_encodings.kext \
	${EXTENSIONS}/hfs/hfs.kext \
	${EXTENSIONS}/msdosfs/msdosfs.kext \
	${EXTENSIONS}/exfat/exfat.kext \
	${EXTENSIONS}/apfs/apfs.kext \
	${EXTENSIONS}/ApfsFileSystemDriver/ApfsFileSystemDriver.kext \
	${EXTENSIONS}/IOGraphics/IOGOPFramebuffer.kext \
	${EXTENSIONS}/IOHIDFamily/IOHIDFamily.kext \
	${EXTENSIONS}/IONetworkingFamily/IONetworkingFamily.kext \
	${EXTENSIONS}/MinkarE1000/MinkarE1000.kext \
	${EXTENSIONS}/MinkarBGE/MinkarBGE.kext \
	${EXTENSIONS}/MinkarVirtio/MinkarVirtio.kext \
	${EXTENSIONS}/MinkarNVMe/MinkarNVMe.kext \
	${EXTENSIONS}/MinkarDRM/MinkarDRM.kext \
	${EXTENSIONS}/IOUSBFamily/IOUSBFamily.kext \
	${EXTENSIONS}/MinkarXHCIPort/MinkarXHCIPort.kext \
	${EXTENSIONS}/MinkarUSB/MinkarUSB.kext \
	${EXTENSIONS}/MinkarDiskImage/MinkarDiskImage.kext \
	${EXTENSIONS}/MinkarFSCompression/MinkarFSCompression.kext \
	${EXTENSIONS}/MinkarCodeIntegrity/MinkarCodeIntegrity.kext \
	${EXTENSIONS}/MinkarSandbox/MinkarSandbox.kext \
	${EXTENSIONS}/IOAudioFamily/IOAudioFamily.kext \
	${EXTENSIONS}/MinkarHDA/MinkarHDA.kext
	chmod 0644 ${.TARGET}.tmp
	${LIPO} -create -output ${.OBJDIR}/${.TARGET} \
	  -arch x86_64 ${.OBJDIR}/${.TARGET}.tmp
	rsync -cL ${.OBJDIR}/${.TARGET} ${ROOT_BINARY_DIR}

#	${EXTENSIONS}/IOUSBFamily/IOUSBFamily.kext \
	${EXTENSIONS}/MinkarXHCIPort/MinkarXHCIPort.kext \

.include <bsd.subdir.mk>
