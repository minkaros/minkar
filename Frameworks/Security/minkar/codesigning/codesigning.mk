# SPDX-License-Identifier: BSD-2-Clause
# Copyright (c) 2026 The Minkar contributors
# Part of Minkar.
#
# Code signing in Security: the reference's open-source
# libsecurity_codesigning (APSL 2.0), with the parts of
# libsecurity_utilities and libsecurity_cdsa_utilities it uses and its
# requirement-language parser (ANTLR 2, public domain). They are built
# against their own APSL headers only; what they ask of the rest of
# Security is Minkar's (CMS.c, CertFields.c, Crypto.c, Policy.c,
# Trust.c, codesigning/cs_shims.cpp). Signing itself (SecCodeSigner) is
# not built.

CS_OSX = ${.CURDIR}/../OSX
CS_DIR = ${.CURDIR}/codesigning
CS_GEN = cs-gen

.PATH: ${CS_DIR} ${CS_OSX}/libsecurity_codesigning/lib ${CS_OSX}/libsecurity_utilities/lib \
	${CS_OSX}/libsecurity_cdsa_utilities/lib ${CS_OSX}/libsecurity_asn1/lib \
	${CS_OSX}/libsecurity_cssm/lib ${CS_OSX}/utilities ${CS_OSX}/libsecurity_codesigning/antlr2/src

CS_CODESIGNING = \
	antlrplugin.cpp bundlediskrep.cpp Code.cpp codedirectory.cpp \
	cs.cpp cserror.cpp cskernel.cpp csprocess.cpp csutilities.cpp \
	detachedrep.cpp dirscanner.cpp diskrep.cpp drmaker.cpp \
	filediskrep.cpp kerneldiskrep.cpp machorep.cpp piddiskrep.cpp \
	reqdumper.cpp reqinterp.cpp reqmaker.cpp reqparser.cpp reqreader.cpp \
	requirement.cpp RequirementLexer.cpp RequirementParser.cpp \
	Requirements.cpp resources.cpp SecCode.cpp SecRequirement.cpp \
	SecStaticCode.cpp sigblob.cpp singlediskrep.cpp StaticCode.cpp
CS_UTILITIES = \
	alloc.cpp blob.cpp cfclass.cpp cfmunge.cpp cfutilities.cpp \
	debugging_internal.cpp dispatch.cpp endian.cpp errors.cpp \
	globalizer.cpp hashing.cpp logging.cpp macho++.cpp seccfobject.cpp \
	superblob.cpp threading.cpp timeflow.cpp unix++.cpp utilities.cpp
CS_CDSA = cssmdata.cpp cssmerrors.cpp  oidscert.cpp
CS_ANTLR = \
	ANTLRUtil.cpp ASTFactory.cpp ASTNULLType.cpp ASTRefCount.cpp \
	BaseAST.cpp BitSet.cpp CharBuffer.cpp CharScanner.cpp CommonAST.cpp \
	CommonASTWithHiddenTokens.cpp CommonHiddenStreamToken.cpp \
	CommonToken.cpp InputBuffer.cpp LLkParser.cpp \
	MismatchedCharException.cpp MismatchedTokenException.cpp \
	NoViableAltException.cpp NoViableAltForCharException.cpp \
	Parser.cpp RecognitionException.cpp String.cpp TokenBuffer.cpp \
	Token.cpp TokenRefCount.cpp TokenStreamBasicFilter.cpp \
	TokenStreamHiddenTokenFilter.cpp TokenStreamRewriteEngine.cpp \
	TokenStreamSelector.cpp TreeParser.cpp
# The OID tables (APSL; oidsalg.c is libsecurity_asn1's, found before
# libsecurity_cssm's copy) and the vendor's roots (APSL), in C.
CS_C = oidsalg.c oidsattr.c SecAppleAnchor.c
# Minkar's: what the sources above ask of the parts of Security not built,
# and one function of libsecurity_keychain's SecBase.cpp (APSL).
CS_OWN = cs_shims.cpp keychain_errors.cpp

SRCS += ${CS_CODESIGNING} ${CS_UTILITIES} ${CS_CDSA} ${CS_ANTLR} ${CS_C} ${CS_OWN}
# Generated before the sources that include them: the DTrace probes as
# no-ops (Minkar's Security has no USDT providers).
SRCS += ${CS_GEN}/security_utilities/utilities_dtrace.h ${CS_GEN}/codesigning_dtrace.h

${CS_GEN}/security_utilities/utilities_dtrace.h: ${CS_OSX}/libsecurity_utilities/lib/security_utilities.d
	mkdir -p ${.TARGET:H}
	python3 ${CS_DIR}/dtrace-stubs.py ${.ALLSRC} ${.TARGET}

${CS_GEN}/codesigning_dtrace.h: ${CS_OSX}/libsecurity_codesigning/lib/security_codesigning.d
	mkdir -p ${.TARGET:H}
	python3 ${CS_DIR}/dtrace-stubs.py ${.ALLSRC} ${.TARGET}

CS_INCS = -include ${CS_DIR}/shim/cs-prefix.h -I${.OBJDIR}/${CS_GEN} -I${CS_DIR}/include -I${CS_DIR}/shim \
	-I${.CURDIR}/../header_symlinks/macOS -I${.CURDIR}/../header_symlinks \
	-I${CS_OSX}/libsecurity_codesigning/lib -I${CS_OSX}/libsecurity_utilities/lib \
	-I${CS_OSX}/libsecurity_cdsa_utilities/lib -I${CS_OSX}/libsecurity_cssm/lib \
	-I${CS_OSX} -I${CS_OSX}/include -I${CS_OSX}/libsecurity_codesigning/antlr2
CXXSTD = c++17
CXXFLAGS += -D_LIBCPP_ENABLE_CXX17_REMOVED_FEATURES -D_LIBCPP_ENABLE_CXX17_REMOVED_AUTO_PTR \
	-fexceptions -frtti -fblocks -Wno-everything ${CS_INCS}
.for f in ${CS_C}
CFLAGS.${f} = -fblocks -Wno-everything ${CS_INCS}
.endfor
# ANTLR 2 uses std::binary_function, which libc++ drops after C++14.
.for f in ${CS_ANTLR} reqparser.cpp antlrplugin.cpp RequirementLexer.cpp RequirementParser.cpp
CXXFLAGS.${f} = -std=c++14
.endfor

LDFLAGS += -framework IOKit -lbsm -lc++
