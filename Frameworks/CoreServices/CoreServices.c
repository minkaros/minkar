#include "CoreServices.h"
#include <dlfcn.h>
#include <string.h>
#include <unistd.h>

/* Metadata attribute names: the strings NSMetadataItem keeps them under. */
const CFStringRef kMDItemPath = CFSTR("kMDItemPath");
const CFStringRef kMDItemWhereFroms = CFSTR("kMDItemWhereFroms");
const CFStringRef kMDItemFSName = CFSTR("kMDItemFSName");
const CFStringRef kMDItemDisplayName = CFSTR("kMDItemDisplayName");
const CFStringRef kMDItemFSSize = CFSTR("kMDItemFSSize");
const CFStringRef kMDItemFSCreationDate = CFSTR("kMDItemFSCreationDate");
const CFStringRef kMDItemFSContentChangeDate = CFSTR("kMDItemFSContentChangeDate");
const CFStringRef kMDItemContentModificationDate = CFSTR("kMDItemContentModificationDate");
const CFStringRef kMDItemContentType = CFSTR("kMDItemContentType");
const CFStringRef kMDItemContentTypeTree = CFSTR("kMDItemContentTypeTree");
const CFStringRef kMDItemKind = CFSTR("kMDItemKind");
const CFStringRef kMDItemContentCreationDate = CFSTR("kMDItemContentCreationDate");
const CFStringRef kMDItemLastUsedDate = CFSTR("kMDItemLastUsedDate");
const CFStringRef kMDItemFSOwnerUserID = CFSTR("kMDItemFSOwnerUserID");
const CFStringRef kMDItemFSOwnerGroupID = CFSTR("kMDItemFSOwnerGroupID");
const CFStringRef kMDItemFSIsExtensionHidden = CFSTR("kMDItemFSIsExtensionHidden");
const CFStringRef kMDItemFSInvisible = CFSTR("kMDItemFSInvisible");
const CFStringRef kMDItemCFBundleIdentifier = CFSTR("kMDItemCFBundleIdentifier");
const CFStringRef kMDItemVersion = CFSTR("kMDItemVersion");
const CFStringRef kMDItemLogicalSize = CFSTR("kMDItemLogicalSize");
const CFStringRef kMDItemPhysicalSize = CFSTR("kMDItemPhysicalSize");
const CFStringRef kMDItemDateAdded = CFSTR("kMDItemDateAdded");
const CFStringRef kMDItemFSNodeCount = CFSTR("kMDItemFSNodeCount");
const CFStringRef kMDItemFSLabel = CFSTR("kMDItemFSLabel");
const CFStringRef kMDItemFSFinderFlags = CFSTR("kMDItemFSFinderFlags");
const CFStringRef kMDItemFSCreatorCode = CFSTR("kMDItemFSCreatorCode");
const CFStringRef kMDItemFSTypeCode = CFSTR("kMDItemFSTypeCode");
/* Document attributes a Spotlight importer reports (LibreOffice's, 16 Dec
   2026): the names of the public attribute reference. */
const CFStringRef kMDItemTitle = CFSTR("kMDItemTitle");
const CFStringRef kMDItemAuthors = CFSTR("kMDItemAuthors");
const CFStringRef kMDItemDescription = CFSTR("kMDItemDescription");
const CFStringRef kMDItemKeywords = CFSTR("kMDItemKeywords");
const CFStringRef kMDItemTextContent = CFSTR("kMDItemTextContent");
const CFStringRef kMDItemExecutableArchitectures = CFSTR("kMDItemExecutableArchitectures");
const CFStringRef kMDItemCopyright = CFSTR("kMDItemCopyright");
const CFStringRef kMDItemAlternateNames = CFSTR("kMDItemAlternateNames");
const CFStringRef kMDItemDocumentIdentifier = CFSTR("kMDItemDocumentIdentifier");
/* A document's pages, its makers and its protection (Skim's, group
   cr/cyberduck-skim-swift, 19 Dec 2026): the names of the public attribute
   reference, as above. MDItem.c reads them from a PDF. */
const CFStringRef kMDItemNumberOfPages = CFSTR("kMDItemNumberOfPages");
const CFStringRef kMDItemPageWidth = CFSTR("kMDItemPageWidth");
const CFStringRef kMDItemPageHeight = CFSTR("kMDItemPageHeight");
const CFStringRef kMDItemCreator = CFSTR("kMDItemCreator");
const CFStringRef kMDItemEncodingApplications = CFSTR("kMDItemEncodingApplications");
const CFStringRef kMDItemSecurityMethod = CFSTR("kMDItemSecurityMethod");

/*
 * Not in the public interface; VSCodium calls it in its sandboxed helper
 * processes (19 Dec 2026). What it turns off is not documented, and
 * Minkar has nothing by that name to turn off: a noisy stub that does
 * nothing.
 */
#include <minkar/stub.h>

void _CSCheckFixDisable(void);
void _CSCheckFixDisable(void) {
    MINKAR_STUB();
}

/*
 * The computer's name, as the user sees it (group cr/cyberduck-skim-swift,
 * 19 Dec 2026; Cyberduck imports it): SystemConfiguration's computer name,
 * looked up when asked (SystemConfiguration is not linked by this
 * framework), else the host name without its domain. NULL when neither
 * is known.
 */
CFStringRef CSCopyMachineName(void) {
    void *sc = dlopen("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration", RTLD_LAZY | RTLD_LOCAL);
    CFStringRef (*copyComputerName)(CFTypeRef, CFStringEncoding *) =
        sc != NULL ? (CFStringRef (*)(CFTypeRef, CFStringEncoding *))dlsym(sc, "SCDynamicStoreCopyComputerName") : NULL;
    CFStringRef name = copyComputerName != NULL ? copyComputerName(NULL, NULL) : NULL;
    if (name != NULL && CFStringGetLength(name) > 0)
        return name;
    if (name != NULL)
        CFRelease(name);
    char host[256];
    if (gethostname(host, sizeof(host)) != 0 || host[0] == '\0')
        return NULL;
    host[sizeof(host) - 1] = '\0';
    char *dot = strchr(host, '.');
    if (dot != NULL)
        *dot = '\0';
    return CFStringCreateWithCString(NULL, host, kCFStringEncodingUTF8);
}
