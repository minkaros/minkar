# BSD: the userland, from ravynOS.
# Modifications Copyright (c) 2026 The Minkar contributors
#
# The programs link BSD/lib's libraries, and only those (the rest comes
# from earlier stages): each one waits for lib (and etc and share's data),
# then they all build at once. WPE WebKit (lib/wpewebkit), the longest
# part of the stage, waits for lib only, and no program waits for it:
# none links WebKit or anything only it needs. ksh links nothing of lib
# (only libSystem and libiconv, from Libraries) and builds in series (its
# mamake has no parallel mode), so it starts with lib. Then the manual
# pages the programs did not install themselves (share/man), once every
# command is in place. glib-networking comes after usr.bin, which builds
# the OpenSSL it uses. The media decoder (CoreServices/mediadecoder)
# links lib's FFmpeg.
SUBDIR_PARALLEL =
SUBDIR = etc lib share/locale share/zoneinfo usr.bin/ksh lib/wpewebkit \
	bin sbin libexec usr.bin usr.sbin ../CoreServices/mediadecoder \
	.WAIT lib/glib-networking share/man
SUBDIR_DEPEND_lib/wpewebkit =	lib
.for d in bin sbin libexec usr.bin usr.sbin ../CoreServices/mediadecoder
SUBDIR_DEPEND_${d} =	etc lib share/locale share/zoneinfo
.endfor

.include <bsd.subdir.mk>
