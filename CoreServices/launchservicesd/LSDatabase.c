/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * launchservicesd's database (LaunchServices interface version 3). The
 * applications are the bundles in a few folders (and any registered);
 * each one's Info.plist gives its identifier, its document types
 * (CFBundleDocumentTypes: LSItemContentTypes, CFBundleTypeExtensions,
 * CFBundleTypeRole, LSHandlerRank) and the types it declares
 * (UTExportedTypeDeclarations, UTImportedTypeDeclarations). The folders
 * are read again when their modification time changes; an application
 * changed in place is read again when registered (LSRegisterURL).
 *
 * A file's type comes from its extension, else from what it is (a
 * folder, text, an executable). The applications that open it are those
 * whose document types name that type or one it conforms to (the closer
 * the better), then by rank, then the system's own before the others,
 * then by folder.
 *
 * Since interface version 6 it also keeps the services each application
 * offers (NSServices in its Info.plist; LSDBCopyServices), for AppKit's
 * Services menu and NSPerformService.
 */

#include <CoreFoundation/CoreFoundation.h>
#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include "LSDatabase.h"

/* The roles (LSRolesMask) and ranks. */
enum { kRoleNone = 1, kRoleViewer = 2, kRoleEditor = 4, kRoleShell = 8 };
enum { kRankNone = 0, kRankAlternate = 1, kRankDefault = 2, kRankOwner = 3 };

#define MAX_LIST	32	/* types or extensions in one declaration */

/* A type identifier: what it conforms to, its tags and its description. */
typedef struct {
	char	*uti;
	char	*conforms[MAX_LIST];
	char	*extensions[MAX_LIST];
	char	*mimeTypes[MAX_LIST];
	char	*description;
} Type;

typedef struct {
	unsigned roles;
	int	rank;
	char	*types[MAX_LIST];
	char	*extensions[MAX_LIST];
} DocType;

typedef struct {
	char	path[1024];
	char	*bundleID;
	int	folder;		/* the order of its folder: lower is preferred */
	DocType	*docTypes;
	unsigned docTypeCount;
	Type	*declared;	/* exported, then imported */
	unsigned declaredCount;
	char	*schemes[MAX_LIST];	/* CFBundleURLTypes' schemes, lower case */
	CFArrayRef services;	/* NSServices' entries, completed (readServices) */
} App;

/* The folders, in the order their applications are preferred. */
static const char *const kFolders[] = {
	"/Applications",
	"/Applications/Utilities",
	"/System/Applications",
	"/System/Applications/Utilities",
	"/System/Library/CoreServices",
	/* The system's utilities opened by their documents (Archive Manager),
	 * as the reference keeps them. */
	"/System/Library/CoreServices/Applications",
};
#define FOLDER_COUNT	(sizeof(kFolders) / sizeof(kFolders[0]))
#define REGISTERED	FOLDER_COUNT	/* the folder order of one registered */

static App *apps;
static unsigned appCount;
static struct timespec folderTimes[FOLDER_COUNT];
static int loaded;
/* Applications registered from elsewhere: kept across rescans. */
static char **registered;
static unsigned registeredCount;

/* The types it knows by itself: identifier, what it conforms to, its
 * extensions, its MIME types and its description. Applications may
 * declare more. */
static const struct {
	const char *uti, *conforms, *extensions, *mimeTypes, *description;
} kTypes[] = {
	{ "public.item", "", "", "", "item" },
	{ "public.content", "", "", "", "content" },
	{ "public.data", "public.item", "", "application/octet-stream", "data" },
	{ "public.directory", "public.item", "", "", "directory" },
	{ "public.folder", "public.directory", "", "inode/directory", "folder" },
	{ "public.volume", "public.folder", "", "", "volume" },
	{ "public.symlink", "public.item", "", "inode/symlink", "symbolic link" },
	{ "com.apple.alias-file", "public.data", "", "", "alias" },
	{ "public.url", "public.data", "", "", "URL" },
	{ "public.file-url", "public.url", "", "", "file URL" },
	{ "com.apple.package", "public.directory", "", "", "package" },
	{ "com.apple.bundle", "public.directory", "", "", "bundle" },
	{ "com.apple.application", "public.data", "", "", "application" },
	{ "com.apple.application-bundle", "com.apple.application com.apple.bundle com.apple.package", "app", "", "application" },
	{ "public.executable", "public.item", "", "", "executable" },
	{ "public.unix-executable", "public.data public.executable", "", "application/x-executable", "Unix executable" },
	{ "public.text", "public.data public.content", "", "text/plain", "text" },
	{ "public.plain-text", "public.text", "txt text", "text/plain", "plain text document" },
	{ "public.utf8-plain-text", "public.plain-text", "", "", "Unicode text document" },
	{ "public.source-code", "public.plain-text", "", "", "source code" },
	{ "public.c-source", "public.source-code", "c", "text/x-csrc", "C source" },
	{ "public.c-header", "public.source-code", "h", "text/x-chdr", "C header" },
	{ "public.objective-c-source", "public.source-code", "m", "text/x-objcsrc", "Objective-C source" },
	{ "public.c-plus-plus-source", "public.source-code", "cpp cc cxx c++", "text/x-c++src", "C++ source" },
	{ "public.c-plus-plus-header", "public.source-code", "hpp hh hxx", "text/x-c++hdr", "C++ header" },
	{ "public.objective-c-plus-plus-source", "public.source-code", "mm", "text/x-objc++src", "Objective-C++ source" },
	{ "public.swift-source", "public.source-code", "swift", "text/x-swift", "Swift source" },
	{ "public.assembly-source", "public.source-code", "s", "text/x-asm", "assembly source" },
	{ "public.script", "public.source-code", "", "", "script" },
	{ "public.shell-script", "public.script", "sh bash zsh csh ksh command", "application/x-sh", "shell script" },
	{ "public.python-script", "public.script", "py", "text/x-python", "Python script" },
	{ "public.perl-script", "public.script", "pl pm", "text/x-perl", "Perl script" },
	{ "public.php-script", "public.script", "php phtml", "text/x-php application/x-php", "PHP script" },
	{ "public.ruby-script", "public.script", "rb", "text/x-ruby", "Ruby script" },
	{ "com.netscape.javascript-source", "public.script", "js mjs", "text/javascript", "JavaScript script" },
	{ "public.log", "public.plain-text", "log", "text/x-log", "log file" },
	{ "public.comma-separated-values-text", "public.plain-text", "csv", "text/csv", "comma-separated values" },
	{ "public.tab-separated-values-text", "public.plain-text", "tsv", "text/tab-separated-values", "tab-separated values" },
	{ "public.json", "public.text", "json", "application/json", "JSON document" },
	{ "public.yaml", "public.plain-text", "yaml yml", "application/x-yaml", "YAML document" },
	{ "net.daringfireball.markdown", "public.plain-text", "md markdown", "text/markdown", "Markdown document" },
	{ "public.xml", "public.text", "xml", "application/xml", "XML document" },
	{ "com.apple.property-list", "public.data", "plist", "application/x-plist", "property list" },
	{ "public.html", "public.text", "html htm", "text/html", "HTML document" },
	{ "public.css", "public.plain-text", "css", "text/css", "CSS style sheet" },
	{ "public.rtf", "public.text", "rtf", "text/rtf", "RTF document" },
	{ "public.image", "public.data public.content", "", "", "image" },
	{ "public.png", "public.image", "png", "image/png", "PNG image" },
	{ "public.jpeg", "public.image", "jpg jpeg", "image/jpeg", "JPEG image" },
	{ "com.compuserve.gif", "public.image", "gif", "image/gif", "GIF image" },
	{ "public.tiff", "public.image", "tif tiff", "image/tiff", "TIFF image" },
	{ "com.microsoft.bmp", "public.image", "bmp", "image/bmp", "BMP image" },
	{ "org.webmproject.webp", "public.image", "webp", "image/webp", "WebP image" },
	{ "public.svg-image", "public.image public.xml", "svg", "image/svg+xml", "SVG image" },
	{ "com.adobe.pdf", "public.data public.content", "pdf", "application/pdf", "PDF document" },
	{ "public.font", "public.data", "", "", "font" },
	{ "public.truetype-ttf-font", "public.font", "ttf", "font/ttf", "TrueType font" },
	{ "public.opentype-font", "public.font", "otf", "font/otf", "OpenType font" },
	{ "org.w3.woff", "public.font", "woff", "font/woff", "WOFF font" },
	{ "org.w3.woff2", "public.font", "woff2", "font/woff2", "WOFF2 font" },
	{ "public.audiovisual-content", "public.data public.content", "", "", "audiovisual content" },
	{ "public.audio", "public.audiovisual-content", "", "", "audio" },
	{ "public.mp3", "public.audio", "mp3", "audio/mpeg audio/mp3 audio/mpeg3 audio/x-mpeg-3", "MP3 audio" },
	{ "public.mpeg-4-audio", "public.mpeg-4 public.audio", "m4a m4b", "audio/mp4 audio/x-m4a audio/m4a", "MPEG-4 audio" },
	{ "public.aac-audio", "public.audio", "aac adts", "audio/aac audio/x-aac", "AAC audio" },
	{ "com.microsoft.waveform-audio", "public.audio", "wav wave", "audio/wav audio/x-wav audio/wave audio/vnd.wave", "Waveform audio" },
	{ "public.aiff-audio", "public.audio", "aif aiff", "audio/aiff audio/x-aiff", "AIFF audio" },
	{ "public.aifc-audio", "public.aiff-audio", "aifc", "audio/x-aifc", "AIFF-C audio" },
	{ "com.apple.coreaudio-format", "public.audio", "caf", "audio/x-caf", "CAF audio" },
	{ "org.xiph.ogg-audio", "public.audio", "ogg oga", "audio/ogg application/ogg", "Ogg audio" },
	{ "org.xiph.flac", "public.audio", "flac", "audio/flac audio/x-flac", "FLAC audio" },
	{ "org.xiph.opus", "public.audio", "opus", "audio/opus", "Opus audio" },
	{ "public.ac3-audio", "public.audio", "ac3", "audio/ac3", "AC-3 audio" },
	{ "public.enhanced-ac3-audio", "public.audio", "eac3 ec3", "audio/eac3", "Enhanced AC-3 audio" },
	{ "public.midi-audio", "public.audio", "mid midi smf kar", "audio/midi audio/x-midi", "MIDI audio" },
	{ "org.matroska.mka", "public.audio", "mka", "audio/x-matroska", "Matroska audio" },
	{ "com.microsoft.windows-media-wma", "public.audio", "wma", "audio/x-ms-wma", "Windows Media audio" },
	{ "com.apple.protected-mpeg-4-audio", "public.audio", "m4p", "", "protected MPEG-4 audio" },
	{ "public.movie", "public.audiovisual-content", "", "", "movie" },
	{ "public.video", "public.movie", "", "", "video" },
	{ "public.mpeg-4", "public.movie", "mp4 mpg4", "video/mp4 video/mp4v-es", "MPEG-4 movie" },
	{ "com.apple.m4v-video", "public.mpeg-4", "m4v", "video/x-m4v", "MPEG-4 video" },
	{ "com.apple.protected-mpeg-4-video", "com.apple.m4v-video", "", "", "protected MPEG-4 video" },
	{ "com.apple.quicktime-movie", "public.movie", "mov qt", "video/quicktime", "QuickTime movie" },
	{ "public.mpeg", "public.movie", "mpg mpeg mpe m1v", "video/mpeg video/mpg video/x-mpeg video/x-mpg", "MPEG movie" },
	{ "public.mpeg-2-video", "public.video", "m2v", "video/mpeg2", "MPEG-2 video" },
	{ "public.mpeg-2-transport-stream", "public.movie", "ts mts m2ts", "video/mp2t", "MPEG-2 transport stream" },
	{ "public.3gpp", "public.movie", "3gp 3gpp", "video/3gpp audio/3gpp", "3GPP movie" },
	{ "public.3gpp2", "public.movie", "3g2 3gp2", "video/3gpp2 audio/3gpp2", "3GPP2 movie" },
	{ "public.avi", "public.movie", "avi", "video/avi video/msvideo video/x-msvideo", "AVI movie" },
	{ "org.matroska.mkv", "public.movie", "mkv", "video/x-matroska video/matroska", "Matroska movie" },
	{ "org.webmproject.webm", "public.movie", "webm", "video/webm audio/webm", "WebM movie" },
	{ "org.xiph.ogv", "public.movie", "ogv", "video/ogg", "Ogg video" },
	{ "public.dv-movie", "public.movie", "dv dif", "video/x-dv", "DV movie" },
	{ "com.adobe.flash.video", "public.movie", "flv", "video/x-flv", "Flash video" },
	{ "com.microsoft.windows-media-wmv", "public.movie", "wmv", "video/x-ms-wmv", "Windows Media video" },
	{ "com.microsoft.advanced-systems-format", "public.movie", "asf", "video/x-ms-asf", "ASF movie" },
	{ "public.playlist", "public.data public.content", "", "", "playlist" },
	{ "public.m3u-playlist", "public.playlist public.plain-text", "m3u m3u8",
	    "audio/mpegurl audio/x-mpegurl application/x-mpegurl application/vnd.apple.mpegurl", "M3U playlist" },
	{ "public.archive", "public.data", "", "", "archive" },
	{ "public.zip-archive", "public.archive", "zip", "application/zip", "ZIP archive" },
	{ "org.gnu.gnu-zip-archive", "public.archive", "gz tgz", "application/gzip", "gzip archive" },
	{ "public.tar-archive", "public.archive", "tar", "application/x-tar", "tar archive" },
	{ "public.bzip2-archive", "public.archive", "bz2", "application/x-bzip2", "bzip2 archive" },
	{ "org.tukaani.xz-archive", "public.archive", "xz", "application/x-xz", "xz archive" },
	{ "com.apple.disk-image", "public.data", "dmg", "application/x-apple-diskimage", "disk image" },
	{ "public.iso-image", "public.data", "iso", "application/x-iso9660-image", "disc image" },
	{ "org.7-zip.7-zip-archive", "public.archive", "7z", "application/x-7z-compressed", "7-Zip archive" },
	{ "com.winace.ace-archive", "public.archive", "ace", "application/x-ace-compressed application/x-ace", "ACE archive" },
	{ "com.rarlab.rar-archive", "public.archive", "rar", "application/x-rar application/vnd.rar", "RAR archive" },
	{ "com.microsoft.ico", "public.image", "ico", "image/x-icon image/vnd.microsoft.icon", "Windows icon image" },
	{ "org.tug.tex", "public.plain-text", "tex", "text/x-tex", "TeX document" },
	{ "org.openpgp.key", "public.data", "asc", "application/pgp-keys", "PGP key" },
	{ "org.openpgp.encrypted", "public.data", "gpg pgp", "application/pgp-encrypted", "PGP encrypted file" },
	{ "public.rss", "public.xml", "rss", "application/rss+xml", "RSS feed" },
	{ "org.oasis-open.opendocument.formula", "public.data public.content", "odf",
	    "application/vnd.oasis.opendocument.formula", "OpenDocument formula" },
	{ "org.minkar.cue-sheet", "public.plain-text", "cue", "application/x-cue", "cue sheet" },
	{ "org.gnome.glade", "public.xml", "glade", "application/x-glade", "Glade interface" },
	{ "org.gimp.xcf", "public.image", "xcf", "image/x-xcf", "XCF image" },
	{ "com.apple.mail.email", "public.data public.content", "eml", "message/rfc822", "email message" },
	{ "org.minkar.backup", "public.data", "bak old", "application/x-backup", "backup file" },
	{ "org.tug.bibtex", "public.plain-text", "bib", "text/x-bibtex", "BibTeX bibliography" },
	{ "org.iso.sql", "public.plain-text", "sql", "application/sql", "SQL script" },
	{ "public.xhtml", "public.html public.xml", "xhtml xht", "application/xhtml+xml", "XHTML document" },
	{ "com.apple.ical.ics", "public.data public.content", "ics", "text/calendar", "calendar" },
	{ "org.gnome.dia", "public.data public.content", "dia", "application/x-dia-diagram", "Dia diagram" },
	{ "public.vcard", "public.data public.content", "vcf vcard", "text/vcard text/x-vcard", "contact card" },
	/* Office documents (their icons by kind: document, spreadsheet,
	   presentation). */
	{ "public.composite-content", "public.content", "", "", "document" },
	{ "public.presentation", "public.composite-content", "", "", "presentation" },
	{ "public.spreadsheet", "public.content", "", "", "spreadsheet" },
	{ "com.microsoft.word.doc", "public.data public.composite-content", "doc", "application/msword", "DOC document" },
	{ "org.openxmlformats.wordprocessingml.document", "public.data public.composite-content", "docx",
	    "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "DOCX document" },
	{ "com.microsoft.excel.xls", "public.data public.spreadsheet", "xls", "application/vnd.ms-excel", "XLS spreadsheet" },
	{ "org.openxmlformats.spreadsheetml.sheet", "public.data public.spreadsheet", "xlsx",
	    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", "XLSX spreadsheet" },
	{ "com.microsoft.powerpoint.ppt", "public.data public.presentation", "ppt", "application/vnd.ms-powerpoint",
	    "PPT presentation" },
	{ "org.openxmlformats.presentationml.presentation", "public.data public.presentation", "pptx",
	    "application/vnd.openxmlformats-officedocument.presentationml.presentation", "PPTX presentation" },
	{ "org.oasis-open.opendocument.text", "public.data public.composite-content", "odt",
	    "application/vnd.oasis.opendocument.text", "OpenDocument text" },
	{ "org.oasis-open.opendocument.spreadsheet", "public.data public.spreadsheet", "ods",
	    "application/vnd.oasis.opendocument.spreadsheet", "OpenDocument spreadsheet" },
	{ "org.oasis-open.opendocument.presentation", "public.data public.presentation", "odp",
	    "application/vnd.oasis.opendocument.presentation", "OpenDocument presentation" },
};
#define TYPE_COUNT	(sizeof(kTypes) / sizeof(kTypes[0]))

static Type builtin[TYPE_COUNT];

/* Space-separated words into a NULL-ended list. */
static void
splitWords(const char *words, char **list)
{
	char *copy = strdup(words), *word, *rest = copy;
	unsigned n = 0;

	while ((word = strsep(&rest, " ")) != NULL)
		if (*word != '\0' && n < MAX_LIST - 1)
			list[n++] = strdup(word);
	list[n] = NULL;
	free(copy);
}

static void
loadBuiltin(void)
{
	for (unsigned i = 0; i < TYPE_COUNT; i++) {
		builtin[i].uti = (char *)kTypes[i].uti;
		splitWords(kTypes[i].conforms, builtin[i].conforms);
		splitWords(kTypes[i].extensions, builtin[i].extensions);
		splitWords(kTypes[i].mimeTypes, builtin[i].mimeTypes);
		builtin[i].description = (char *)kTypes[i].description;
	}
}

/* -- Info.plist -- */

static char *
copyCString(CFTypeRef value)
{
	char buffer[1024];

	if (value == NULL || CFGetTypeID(value) != CFStringGetTypeID() ||
	    !CFStringGetCString(value, buffer, sizeof(buffer), kCFStringEncodingUTF8))
		return NULL;
	return strdup(buffer);
}

/* A string or an array of strings into a NULL-ended list (lower case
 * when asked: extensions). */
static void
copyList(CFTypeRef value, char **list, int lower)
{
	unsigned n = 0;

	list[0] = NULL;
	if (value == NULL)
		return;
	if (CFGetTypeID(value) == CFStringGetTypeID()) {
		list[n] = copyCString(value);
		if (list[n] != NULL)
			n++;
	} else if (CFGetTypeID(value) == CFArrayGetTypeID()) {
		CFIndex count = CFArrayGetCount(value);
		for (CFIndex i = 0; i < count && n < MAX_LIST - 1; i++) {
			list[n] = copyCString(CFArrayGetValueAtIndex(value, i));
			if (list[n] != NULL)
				n++;
		}
	}
	list[n] = NULL;
	for (unsigned i = 0; lower && i < n; i++)
		for (char *c = list[i]; *c; c++)
			if (*c >= 'A' && *c <= 'Z')
				*c += 'a' - 'A';
}

static void
freeList(char **list)
{
	for (unsigned i = 0; list[i] != NULL; i++)
		free(list[i]);
}

static CFDictionaryRef
copyInfo(const char *bundle)
{
	char path[1100];
	struct stat st;
	FILE *f;

	snprintf(path, sizeof(path), "%s/Contents/Info.plist", bundle);
	if (stat(path, &st) != 0 || st.st_size <= 0 || st.st_size > 4 * 1024 * 1024 ||
	    (f = fopen(path, "r")) == NULL)
		return NULL;
	UInt8 *bytes = malloc((size_t)st.st_size);
	size_t n = bytes ? fread(bytes, 1, (size_t)st.st_size, f) : 0;
	fclose(f);
	if (n != (size_t)st.st_size) {
		free(bytes);
		return NULL;
	}
	CFDataRef data = CFDataCreate(NULL, bytes, (CFIndex)n);
	free(bytes);
	CFPropertyListRef plist = data ? CFPropertyListCreateWithData(NULL, data,
	    kCFPropertyListImmutable, NULL, NULL) : NULL;
	if (data != NULL)
		CFRelease(data);
	if (plist != NULL && CFGetTypeID(plist) != CFDictionaryGetTypeID()) {
		CFRelease(plist);
		plist = NULL;
	}
	return plist;
}

static unsigned
rolesFor(CFTypeRef value)
{
	char *role = copyCString(value);
	unsigned roles = kRoleViewer;

	if (role != NULL) {
		if (strcmp(role, "Editor") == 0)
			roles = kRoleEditor | kRoleViewer;	/* an editor views too */
		else if (strcmp(role, "Shell") == 0)
			roles = kRoleShell;
		else if (strcmp(role, "None") == 0)
			roles = kRoleNone;
		free(role);
	}
	return roles;
}

static int
rankFor(CFTypeRef value)
{
	char *rank = copyCString(value);
	int r = kRankDefault;

	if (rank != NULL) {
		if (strcmp(rank, "Owner") == 0)
			r = kRankOwner;
		else if (strcmp(rank, "Alternate") == 0)
			r = kRankAlternate;
		else if (strcmp(rank, "None") == 0)
			r = kRankNone;
		free(rank);
	}
	return r;
}

static void
readDeclarations(App *app, CFTypeRef list)
{
	if (list == NULL || CFGetTypeID(list) != CFArrayGetTypeID())
		return;
	CFIndex count = CFArrayGetCount(list);
	app->declared = realloc(app->declared, (app->declaredCount + (unsigned)count) * sizeof(Type));
	for (CFIndex i = 0; i < count; i++) {
		CFDictionaryRef d = CFArrayGetValueAtIndex(list, i);
		if (CFGetTypeID(d) != CFDictionaryGetTypeID())
			continue;
		char *uti = copyCString(CFDictionaryGetValue(d, CFSTR("UTTypeIdentifier")));
		if (uti == NULL)
			continue;
		Type *t = &app->declared[app->declaredCount++];
		t->uti = uti;
		copyList(CFDictionaryGetValue(d, CFSTR("UTTypeConformsTo")), t->conforms, 0);
		CFDictionaryRef tags = CFDictionaryGetValue(d, CFSTR("UTTypeTagSpecification"));
		int hasTags = tags != NULL && CFGetTypeID(tags) == CFDictionaryGetTypeID();
		copyList(hasTags ? CFDictionaryGetValue(tags, CFSTR("public.filename-extension")) : NULL,
		    t->extensions, 1);
		copyList(hasTags ? CFDictionaryGetValue(tags, CFSTR("public.mime-type")) : NULL,
		    t->mimeTypes, 1);
		t->description = copyCString(CFDictionaryGetValue(d, CFSTR("UTTypeDescription")));
	}
}

/* -- Services -- */

/* The name an application's services are asked for by when an entry
 * gives no NSPortName: the application's name (the Information Property
 * List Key Reference: NSPortName is usually the application's name), as
 * its bundle names it, else its folder's name without ".app". */
static CFStringRef
copyAppName(CFDictionaryRef info, const char *path)
{
	CFTypeRef name = CFDictionaryGetValue(info, CFSTR("CFBundleName"));
	if (name == NULL || CFGetTypeID(name) != CFStringGetTypeID() || CFStringGetLength(name) == 0)
		name = CFDictionaryGetValue(info, CFSTR("CFBundleExecutable"));
	if (name != NULL && CFGetTypeID(name) == CFStringGetTypeID() && CFStringGetLength(name) > 0)
		return CFRetain(name);
	const char *base = strrchr(path, '/');
	base = base != NULL ? base + 1 : path;
	size_t n = strlen(base);
	if (n > 4 && strcasecmp(base + n - 4, ".app") == 0)
		n -= 4;
	return CFStringCreateWithBytes(NULL, (const UInt8 *)base, (CFIndex)n,
	    kCFStringEncodingUTF8, false);
}

static int
isString(CFTypeRef v)
{
	return v != NULL && CFGetTypeID(v) == CFStringGetTypeID() && CFStringGetLength(v) > 0;
}

/* NSServices: each entry that names a message (NSMessage) and a menu item
 * (NSMenuItem's "default") is kept as written, with what the reader needs
 * added: NSPortName when it is left out, and the application's path and
 * identifier (NSBundlePath, NSBundleIdentifier, keys of this daemon's own
 * that no Info.plist uses). Types, user data, timeouts, key equivalents
 * and contexts are read by AppKit. */
static CFArrayRef
readServices(CFDictionaryRef info, const char *path)
{
	CFArrayRef list = CFDictionaryGetValue(info, CFSTR("NSServices"));

	if (list == NULL || CFGetTypeID(list) != CFArrayGetTypeID() || CFArrayGetCount(list) == 0)
		return NULL;
	CFMutableArrayRef services = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	CFStringRef appName = copyAppName(info, path);
	CFStringRef bundlePath = CFStringCreateWithCString(NULL, path, kCFStringEncodingUTF8);
	CFTypeRef bundleID = CFDictionaryGetValue(info, CFSTR("CFBundleIdentifier"));

	for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
		CFDictionaryRef d = CFArrayGetValueAtIndex(list, i);
		if (CFGetTypeID(d) != CFDictionaryGetTypeID() ||
		    !isString(CFDictionaryGetValue(d, CFSTR("NSMessage"))))
			continue;
		CFDictionaryRef item = CFDictionaryGetValue(d, CFSTR("NSMenuItem"));
		if (item == NULL || CFGetTypeID(item) != CFDictionaryGetTypeID() ||
		    !isString(CFDictionaryGetValue(item, CFSTR("default"))))
			continue;
		CFMutableDictionaryRef s = CFDictionaryCreateMutableCopy(NULL, 0, d);
		if (!isString(CFDictionaryGetValue(s, CFSTR("NSPortName"))) && appName != NULL)
			CFDictionarySetValue(s, CFSTR("NSPortName"), appName);
		if (bundlePath != NULL)
			CFDictionarySetValue(s, CFSTR("NSBundlePath"), bundlePath);
		if (isString(bundleID))
			CFDictionarySetValue(s, CFSTR("NSBundleIdentifier"), bundleID);
		CFArrayAppendValue(services, s);
		CFRelease(s);
	}
	if (appName != NULL)
		CFRelease(appName);
	if (bundlePath != NULL)
		CFRelease(bundlePath);
	if (CFArrayGetCount(services) == 0) {
		CFRelease(services);
		return NULL;
	}
	return services;
}

/* An application bundle into a record; 0 when it is one. */
static int
readApp(App *app, const char *path, int folder)
{
	CFDictionaryRef info = copyInfo(path);

	memset(app, 0, sizeof(*app));
	if (info == NULL)
		return -1;
	strlcpy(app->path, path, sizeof(app->path));
	app->folder = folder;
	app->bundleID = copyCString(CFDictionaryGetValue(info, CFSTR("CFBundleIdentifier")));
	CFArrayRef docs = CFDictionaryGetValue(info, CFSTR("CFBundleDocumentTypes"));
	if (docs != NULL && CFGetTypeID(docs) == CFArrayGetTypeID()) {
		CFIndex count = CFArrayGetCount(docs);
		app->docTypes = calloc((size_t)count ? (size_t)count : 1, sizeof(DocType));
		for (CFIndex i = 0; i < count; i++) {
			CFDictionaryRef d = CFArrayGetValueAtIndex(docs, i);
			if (CFGetTypeID(d) != CFDictionaryGetTypeID())
				continue;
			DocType *t = &app->docTypes[app->docTypeCount++];
			t->roles = rolesFor(CFDictionaryGetValue(d, CFSTR("CFBundleTypeRole")));
			t->rank = rankFor(CFDictionaryGetValue(d, CFSTR("LSHandlerRank")));
			copyList(CFDictionaryGetValue(d, CFSTR("LSItemContentTypes")), t->types, 0);
			copyList(CFDictionaryGetValue(d, CFSTR("CFBundleTypeExtensions")), t->extensions, 1);
		}
	}
	CFArrayRef urlTypes = CFDictionaryGetValue(info, CFSTR("CFBundleURLTypes"));
	unsigned schemes = 0;
	if (urlTypes != NULL && CFGetTypeID(urlTypes) == CFArrayGetTypeID())
		for (CFIndex i = 0; i < CFArrayGetCount(urlTypes); i++) {
			CFDictionaryRef u = CFArrayGetValueAtIndex(urlTypes, i);
			char *list[MAX_LIST];
			if (CFGetTypeID(u) != CFDictionaryGetTypeID())
				continue;
			copyList(CFDictionaryGetValue(u, CFSTR("CFBundleURLSchemes")), list, 1);
			for (unsigned j = 0; list[j] != NULL; j++)
				if (schemes < MAX_LIST - 1)
					app->schemes[schemes++] = list[j];
				else
					free(list[j]);
		}
	app->schemes[schemes] = NULL;
	readDeclarations(app, CFDictionaryGetValue(info, CFSTR("UTExportedTypeDeclarations")));
	readDeclarations(app, CFDictionaryGetValue(info, CFSTR("UTImportedTypeDeclarations")));
	app->services = readServices(info, path);
	CFRelease(info);
	return 0;
}

static void
freeApp(App *app)
{
	free(app->bundleID);
	for (unsigned i = 0; i < app->docTypeCount; i++) {
		freeList(app->docTypes[i].types);
		freeList(app->docTypes[i].extensions);
	}
	free(app->docTypes);
	freeList(app->schemes);
	for (unsigned i = 0; i < app->declaredCount; i++) {
		free(app->declared[i].uti);
		freeList(app->declared[i].conforms);
		freeList(app->declared[i].extensions);
		freeList(app->declared[i].mimeTypes);
		free(app->declared[i].description);
	}
	free(app->declared);
	if (app->services != NULL)
		CFRelease(app->services);
}

static int
hasSuffix(const char *s, const char *suffix)
{
	size_t n = strlen(s), m = strlen(suffix);

	return n > m && strcasecmp(s + n - m, suffix) == 0;
}

static void
addApp(const char *path, int folder)
{
	App app;

	for (unsigned i = 0; i < appCount; i++)
		if (strcmp(apps[i].path, path) == 0)
			return;
	if (readApp(&app, path, folder) != 0)
		return;
	apps = realloc(apps, (appCount + 1) * sizeof(App));
	apps[appCount++] = app;
}

static void
scan(void)
{
	for (unsigned i = 0; i < appCount; i++)
		freeApp(&apps[i]);
	appCount = 0;
	for (unsigned f = 0; f < FOLDER_COUNT; f++) {
		struct stat st;
		DIR *dir;
		struct dirent *e;

		memset(&folderTimes[f], 0, sizeof(folderTimes[f]));
		if (stat(kFolders[f], &st) == 0)
			folderTimes[f] = st.st_mtimespec;
		if ((dir = opendir(kFolders[f])) == NULL)
			continue;
		while ((e = readdir(dir)) != NULL) {
			char path[1024];
			if (e->d_name[0] == '.' || !hasSuffix(e->d_name, ".app"))
				continue;
			snprintf(path, sizeof(path), "%s/%s", kFolders[f], e->d_name);
			addApp(path, (int)f);
		}
		closedir(dir);
	}
	for (unsigned i = 0; i < registeredCount; i++)
		addApp(registered[i], REGISTERED);
	loaded = 1;
	fprintf(stderr, "launchservicesd: %u applications\n", appCount);
}

void
LSDBRefresh(void)
{
	static int builtinLoaded;

	if (!builtinLoaded) {
		loadBuiltin();
		builtinLoaded = 1;
	}
	for (unsigned f = 0; loaded && f < FOLDER_COUNT; f++) {
		struct stat st;
		struct timespec t = { 0, 0 };
		if (stat(kFolders[f], &st) == 0)
			t = st.st_mtimespec;
		if (t.tv_sec != folderTimes[f].tv_sec || t.tv_nsec != folderTimes[f].tv_nsec) {
			loaded = 0;
			break;
		}
	}
	if (!loaded)
		scan();
}

/* -- Types -- */

/* A type's declaration: the built-in one, else the first application's. */
static const Type *
findType(const char *uti)
{
	for (unsigned i = 0; i < TYPE_COUNT; i++)
		if (strcmp(builtin[i].uti, uti) == 0)
			return &builtin[i];
	for (unsigned a = 0; a < appCount; a++)
		for (unsigned i = 0; i < apps[a].declaredCount; i++)
			if (strcmp(apps[a].declared[i].uti, uti) == 0)
				return &apps[a].declared[i];
	return NULL;
}

static int
listHas(char *const *list, const char *word)
{
	for (unsigned i = 0; list[i] != NULL; i++)
		if (strcmp(list[i], word) == 0)
			return 1;
	return 0;
}

static const char *
typeForExtension(const char *extension)
{
	if (*extension == '\0')
		return NULL;
	for (unsigned i = 0; i < TYPE_COUNT; i++)
		if (listHas(builtin[i].extensions, extension))
			return builtin[i].uti;
	for (unsigned a = 0; a < appCount; a++)
		for (unsigned i = 0; i < apps[a].declaredCount; i++)
			if (listHas(apps[a].declared[i].extensions, extension))
				return apps[a].declared[i].uti;
	return NULL;
}

static const char *
typeForFile(const LSSessionFile *file)
{
	const char *uti;

	if (file->flags & kLSSessionFileIsDirectory) {
		uti = typeForExtension(file->extension);
		return uti != NULL ? uti : "public.folder";
	}
	if ((uti = typeForExtension(file->extension)) != NULL)
		return uti;
	if (file->flags & kLSSessionFileIsText)
		return "public.plain-text";
	if (file->flags & kLSSessionFileIsExecutable)
		return "public.unix-executable";
	return "public.data";
}

/* What a type conforms to, nearest first: chain[i] at distance[i]. */
#define MAX_CHAIN	48
static unsigned
conformance(const char *uti, const char **chain, int *distance)
{
	unsigned n = 0;

	chain[n] = uti;
	distance[n++] = 0;
	for (unsigned i = 0; i < n; i++) {
		const Type *t = findType(chain[i]);
		for (unsigned c = 0; t != NULL && t->conforms[c] != NULL && n < MAX_CHAIN; c++) {
			int seen = 0;
			for (unsigned j = 0; j < n && !seen; j++)
				seen = strcmp(chain[j], t->conforms[c]) == 0;
			if (!seen) {
				chain[n] = t->conforms[c];
				distance[n++] = distance[i] + 1;
			}
		}
	}
	return n;
}

/* -- Handlers -- */

typedef struct {
	unsigned app;
	int distance, rank;
} Candidate;

/* /System/Applications and the folders after it. */
static int
systemFolder(unsigned folder)
{
	return folder < FOLDER_COUNT && strncmp(kFolders[folder], "/System/", 8) == 0;
}

static int
better(const Candidate *a, const Candidate *b)
{
	if (a->distance != b->distance)
		return a->distance < b->distance;
	if (a->rank != b->rank)
		return a->rank > b->rank;
	/* As on the reference, the system's own applications keep their
	 * documents at the same rank (an installed browser that also opens
	 * images and PDFs does not take them from the viewers); the user's
	 * choice (LSHandlers) comes before all of this. */
	if (systemFolder(apps[a->app].folder) != systemFolder(apps[b->app].folder))
		return systemFolder(apps[a->app].folder);
	if (apps[a->app].folder != apps[b->app].folder)
		return apps[a->app].folder < apps[b->app].folder;
	return strcmp(apps[a->app].path, apps[b->app].path) < 0;
}

/* The applications for a type (and the extension and flags of the file,
 * if there is one), best first. */
static unsigned
handlersFor(const char *type, const char *extension, uint32_t flags, unsigned roles,
    LSSessionPath *out, unsigned max)
{
	const char *chain[MAX_CHAIN];
	int distance[MAX_CHAIN];
	Candidate found[64];
	unsigned n = 0;
	unsigned links = conformance(type, chain, distance);

	for (unsigned a = 0; a < appCount && n < 64; a++) {
		Candidate best = { a, 1000, 0 };
		for (unsigned d = 0; d < apps[a].docTypeCount; d++) {
			DocType *t = &apps[a].docTypes[d];
			if (t->rank == kRankNone || (t->roles & roles) == 0)
				continue;
			Candidate c = { a, 1000, t->rank };
			for (unsigned i = 0; i < links; i++)
				if (listHas(t->types, chain[i]) && distance[i] < c.distance)
					c.distance = distance[i];
			/* An extension named outright is as close as it gets;
			 * "*" (any file) is the farthest. */
			if (extension[0] != '\0' && listHas(t->extensions, extension))
				c.distance = 0;
			else if (c.distance == 1000 && listHas(t->extensions, "*") &&
			    !(flags & kLSSessionFileIsDirectory))
				c.distance = 100;
			if (c.distance < 1000 && better(&c, &best))
				best = c;
		}
		if (best.distance < 1000)
			found[n++] = best;
	}
	/* Best first (a handful: insertion sort). */
	for (unsigned i = 1; i < n; i++)
		for (unsigned j = i; j > 0 && better(&found[j], &found[j - 1]); j--) {
			Candidate t = found[j];
			found[j] = found[j - 1];
			found[j - 1] = t;
		}
	if (n > max)
		n = max;
	for (unsigned i = 0; i < n; i++) {
		memset(&out[i], 0, sizeof(out[i]));
		strlcpy(out[i].path, apps[found[i].app].path, sizeof(out[i].path));
	}
	return n;
}

unsigned
LSDBCopyHandlers(const LSSessionFile *file, char uti[128], LSSessionPath *out, unsigned max)
{
	const char *type = typeForFile(file);

	strlcpy(uti, type, 128);
	return handlersFor(type, file->extension, file->flags, file->roles ? file->roles : ~0u,
	    out, max);
}

unsigned
LSDBCopyHandlersForType(const char *uti, unsigned roles, LSSessionPath *out, unsigned max)
{
	uint32_t flags = LSDBConformsTo(uti, "public.directory") ? kLSSessionFileIsDirectory : 0;

	return handlersFor(uti, "", flags, roles ? roles : ~0u, out, max);
}

/* The applications whose CFBundleURLTypes name a scheme: by folder, then
 * by path. */
unsigned
LSDBCopyHandlersForScheme(const char *scheme, LSSessionPath *out, unsigned max)
{
	unsigned found[64], n = 0;
	char lower[256];

	strlcpy(lower, scheme, sizeof(lower));
	for (char *c = lower; *c; c++)
		if (*c >= 'A' && *c <= 'Z')
			*c += 'a' - 'A';
	for (unsigned a = 0; a < appCount && n < 64; a++)
		if (listHas(apps[a].schemes, lower))
			found[n++] = a;
	for (unsigned i = 1; i < n; i++)
		for (unsigned j = i; j > 0; j--) {
			const App *x = &apps[found[j]], *y = &apps[found[j - 1]];
			if (x->folder > y->folder || (x->folder == y->folder && strcmp(x->path, y->path) >= 0))
				break;
			unsigned t = found[j];
			found[j] = found[j - 1];
			found[j - 1] = t;
		}
	if (n > max)
		n = max;
	for (unsigned i = 0; i < n; i++) {
		memset(&out[i], 0, sizeof(out[i]));
		strlcpy(out[i].path, apps[found[i]].path, sizeof(out[i].path));
	}
	return n;
}

int
LSDBConformsTo(const char *uti, const char *other)
{
	const char *chain[MAX_CHAIN];
	int distance[MAX_CHAIN];
	unsigned links = conformance(uti, chain, distance);

	for (unsigned i = 0; i < links; i++)
		if (strcasecmp(chain[i], other) == 0)
			return 1;
	return 0;
}

static void
appendList(char *buffer, size_t size, char *const *list)
{
	for (unsigned i = 0; list[i] != NULL; i++) {
		if (i > 0)
			strlcat(buffer, " ", size);
		strlcat(buffer, list[i], size);
	}
	strlcat(buffer, "\n", size);
}

int
LSDBCopyDeclaration(const char *uti, char *buffer, size_t size)
{
	const Type *t = findType(uti);

	if (t == NULL)
		return -1;
	buffer[0] = '\0';
	appendList(buffer, size, t->conforms);
	appendList(buffer, size, t->extensions);
	appendList(buffer, size, t->mimeTypes);
	strlcat(buffer, t->description ? t->description : "", size);
	strlcat(buffer, "\n", size);
	return 0;
}

/* One type's tags of a class: extensions (0) or MIME types (1). */
static char *const *
tagsOf(const Type *t, unsigned tagClass)
{
	return tagClass == 0 ? t->extensions : t->mimeTypes;
}

static void
addTypeForTag(const Type *t, unsigned tagClass, const char *tag, const char *conforming,
    char *buffer, size_t size)
{
	char line[160];

	if (!listHas(tagsOf(t, tagClass), tag))
		return;
	if (conforming[0] != '\0' && !LSDBConformsTo(t->uti, conforming))
		return;
	snprintf(line, sizeof(line), "%s\n", t->uti);
	if (strstr(buffer, line) == NULL)
		strlcat(buffer, line, size);
}

int
LSDBCopyTypesForTag(unsigned tagClass, const char *tag, const char *conforming, char *buffer,
    size_t size)
{
	char lower[256];

	strlcpy(lower, tag, sizeof(lower));
	for (char *c = lower; *c; c++)
		if (*c >= 'A' && *c <= 'Z')
			*c += 'a' - 'A';
	buffer[0] = '\0';
	for (unsigned i = 0; i < TYPE_COUNT; i++)
		addTypeForTag(&builtin[i], tagClass, lower, conforming, buffer, size);
	for (unsigned a = 0; a < appCount; a++)
		for (unsigned i = 0; i < apps[a].declaredCount; i++)
			addTypeForTag(&apps[a].declared[i], tagClass, lower, conforming, buffer, size);
	return buffer[0] != '\0' ? 0 : -1;
}

int
LSDBAppForBundleIdentifier(const char *bundleIdentifier, char path[1024])
{
	const App *best = NULL;

	for (unsigned a = 0; a < appCount; a++)
		if (apps[a].bundleID != NULL && strcasecmp(apps[a].bundleID, bundleIdentifier) == 0 &&
		    (best == NULL || apps[a].folder < best->folder))
			best = &apps[a];
	if (best == NULL)
		return -1;
	strlcpy(path, best->path, 1024);
	return 0;
}

int
LSDBRegister(const char *path)
{
	char real[1024];
	App app;

	if (realpath(path, real) == NULL || readApp(&app, real, REGISTERED) != 0)
		return -1;
	freeApp(&app);
	/* In one of the folders: read with them. Elsewhere: kept. */
	int inFolder = 0;
	for (unsigned f = 0; f < FOLDER_COUNT && !inFolder; f++) {
		size_t n = strlen(kFolders[f]);
		inFolder = strncmp(real, kFolders[f], n) == 0 && real[n] == '/' &&
		    strchr(real + n + 1, '/') == NULL;
	}
	if (!inFolder) {
		int known = 0;
		for (unsigned i = 0; i < registeredCount && !known; i++)
			known = strcmp(registered[i], real) == 0;
		if (!known) {
			registered = realloc(registered, (registeredCount + 1) * sizeof(char *));
			registered[registeredCount++] = strdup(real);
		}
	}
	scan();
	return 0;
}

/* Reads every application again (NSUpdateDynamicServices). */
void
LSDBRescan(void)
{
	LSDBRefresh();
	scan();
}

/* The services of every application, as a binary property list: an array
 * of NSServices entries (readServices), in the applications' order. */
CFDataRef
LSDBCopyServices(void)
{
	CFMutableArrayRef all = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);

	for (unsigned a = 0; a < appCount; a++)
		if (apps[a].services != NULL)
			CFArrayAppendArray(all, apps[a].services,
			    CFRangeMake(0, CFArrayGetCount(apps[a].services)));
	CFDataRef data = CFPropertyListCreateData(NULL, all, kCFPropertyListBinaryFormat_v1_0, 0,
	    NULL);
	CFRelease(all);
	return data;
}
