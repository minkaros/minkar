# BSD's libraries, from ravynOS.
# Modifications Copyright (c) 2026 The Minkar contributors

SUBDIR_PARALLEL =
# libcompression is built by Frameworks: Foundation links it.
SUBDIR = bzip2 libsqlite3 libxar ncurses libedit libutil libxo libbsdcompat libmd libarchive libfetch libmagic libpw libdqfile libuv liburcu libdrm libdrm/tests vulkan-loader mesa mesa/tests pcre2 libffi glib pcre2/host glib/host nghttp2 brotli libpsl libsoup expat libpng libjpeg libwebp woff2 freetype fontconfig harfbuzz libgpg-error libgcrypt libtasn1 xkeyboard-config libxkbcommon libepoxy libxml2 libxslt dav1d ffmpeg
SUBDIR_DEPEND_libedit =	ncurses
SUBDIR_DEPEND_libdrm/tests =	libdrm
SUBDIR_DEPEND_mesa =	libdrm
SUBDIR_DEPEND_libepoxy =	mesa
SUBDIR_DEPEND_mesa/tests =	mesa vulkan-loader
SUBDIR_DEPEND_libxar =	bzip2
SUBDIR_DEPEND_libxo =	libutil
SUBDIR_DEPEND_glib =	pcre2 libffi
SUBDIR_DEPEND_glib/host =	pcre2/host
SUBDIR_DEPEND_libsoup =	glib glib/host nghttp2 brotli libpsl
SUBDIR_DEPEND_freetype =	libpng brotli
# fontconfig and libxml2 link the static libraries CoreText built (in the
# Frameworks stage); fontconfig links libxml2 and FreeType's dylibs.
SUBDIR_DEPEND_fontconfig =	freetype libxml2
SUBDIR_DEPEND_harfbuzz =	freetype glib
SUBDIR_DEPEND_woff2 =	brotli
SUBDIR_DEPEND_libgcrypt =	libgpg-error
SUBDIR_DEPEND_libxslt =	libxml2
SUBDIR_DEPEND_ffmpeg =	dav1d
# libarchive's dylib links libbz2's dylib and the static libmd and libbsdcompat.
SUBDIR_DEPEND_libarchive =	bzip2 libmd libbsdcompat
# WPE WebKit is not here: it builds from ../Makefile (lib/wpewebkit) once
# the whole of lib is done (the libraries it uses: glib, libsoup, harfbuzz,
# fontconfig, FreeType, libepoxy, libgcrypt, libtasn1, the image
# libraries, libxml2, libxslt, libxkbcommon, and Expat for Skia), so that
# the programs, which wait for lib, need not wait for it too.

.include <bsd.subdir.mk>

