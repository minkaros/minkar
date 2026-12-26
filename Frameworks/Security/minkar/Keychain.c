/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The user's password and key items. They are kept, encrypted, by
 * keychaind (ADR 0009, KeychainItem.h), which gives an item's secret only
 * to the applications that may have it; here is the public interface over
 * it: what an item is, and which of them a query means.
 */

#include "Security.h"
#include "SecInternal.h"
#include "KeychainItem.h"
#include <limits.h>
#include <pthread.h>
#include <pwd.h>
#include <unistd.h>
#include <dispatch/dispatch.h>
#include <xpc/xpc.h>
#include <xpc/launchd.h>
#include <CommonCrypto/CommonDigest.h>
#include <minkar/stub.h>

const CFStringRef kSecClass = CFSTR("class");
const CFStringRef kSecClassGenericPassword = CFSTR("genp");
const CFStringRef kSecClassInternetPassword = CFSTR("inet");
const CFStringRef kSecClassCertificate = CFSTR("cert");
const CFStringRef kSecClassKey = CFSTR("keys");
const CFStringRef kSecClassIdentity = CFSTR("idnt");
const CFStringRef kSecAttrAccount = CFSTR("acct");
const CFStringRef kSecAttrService = CFSTR("svce");
const CFStringRef kSecAttrLabel = CFSTR("labl");
const CFStringRef kSecAttrDescription = CFSTR("desc");
const CFStringRef kSecAttrComment = CFSTR("icmt");
const CFStringRef kSecAttrGeneric = CFSTR("gena");
const CFStringRef kSecAttrServer = CFSTR("srvr");
const CFStringRef kSecAttrProtocol = CFSTR("ptcl");
const CFStringRef kSecAttrProtocolFTP = CFSTR("ftp ");
const CFStringRef kSecAttrProtocolFTPAccount = CFSTR("ftpa");
const CFStringRef kSecAttrProtocolHTTP = CFSTR("http");
const CFStringRef kSecAttrProtocolIRC = CFSTR("irc ");
const CFStringRef kSecAttrProtocolNNTP = CFSTR("nntp");
const CFStringRef kSecAttrProtocolPOP3 = CFSTR("pop3");
const CFStringRef kSecAttrProtocolSMTP = CFSTR("smtp");
const CFStringRef kSecAttrProtocolSOCKS = CFSTR("sox ");
const CFStringRef kSecAttrProtocolIMAP = CFSTR("imap");
const CFStringRef kSecAttrProtocolLDAP = CFSTR("ldap");
const CFStringRef kSecAttrProtocolAppleTalk = CFSTR("atlk");
const CFStringRef kSecAttrProtocolAFP = CFSTR("afp ");
const CFStringRef kSecAttrProtocolTelnet = CFSTR("teln");
const CFStringRef kSecAttrProtocolSSH = CFSTR("ssh ");
const CFStringRef kSecAttrProtocolFTPS = CFSTR("ftps");
const CFStringRef kSecAttrProtocolHTTPS = CFSTR("htps");
const CFStringRef kSecAttrProtocolHTTPProxy = CFSTR("htpx");
const CFStringRef kSecAttrProtocolHTTPSProxy = CFSTR("htsx");
const CFStringRef kSecAttrProtocolFTPProxy = CFSTR("ftpx");
const CFStringRef kSecAttrProtocolSMB = CFSTR("smb ");
const CFStringRef kSecAttrProtocolRTSP = CFSTR("rtsp");
const CFStringRef kSecAttrProtocolRTSPProxy = CFSTR("rtsx");
const CFStringRef kSecAttrProtocolDAAP = CFSTR("daap");
const CFStringRef kSecAttrProtocolEPPC = CFSTR("eppc");
const CFStringRef kSecAttrProtocolIPP = CFSTR("ipp ");
const CFStringRef kSecAttrProtocolNNTPS = CFSTR("ntps");
const CFStringRef kSecAttrProtocolLDAPS = CFSTR("ldps");
const CFStringRef kSecAttrProtocolTelnetS = CFSTR("tels");
const CFStringRef kSecAttrProtocolIMAPS = CFSTR("imps");
const CFStringRef kSecAttrProtocolIRCS = CFSTR("ircs");
const CFStringRef kSecAttrProtocolPOP3S = CFSTR("pops");
const CFStringRef kSecAttrPort = CFSTR("port");
const CFStringRef kSecAttrPath = CFSTR("path");
const CFStringRef kSecAttrSecurityDomain = CFSTR("sdmn");
const CFStringRef kSecAttrAuthenticationType = CFSTR("atyp");
const CFStringRef kSecAttrAuthenticationTypeNTLM = CFSTR("ntlm");
const CFStringRef kSecAttrAuthenticationTypeMSN = CFSTR("msna");
const CFStringRef kSecAttrAuthenticationTypeDPA = CFSTR("dpaa");
const CFStringRef kSecAttrAuthenticationTypeRPA = CFSTR("rpaa");
const CFStringRef kSecAttrAuthenticationTypeHTTPBasic = CFSTR("http");
const CFStringRef kSecAttrAuthenticationTypeHTTPDigest = CFSTR("httd");
const CFStringRef kSecAttrAuthenticationTypeHTMLForm = CFSTR("form");
const CFStringRef kSecAttrAuthenticationTypeDefault = CFSTR("dflt");
const CFStringRef kSecAttrCreationDate = CFSTR("cdat");
const CFStringRef kSecAttrModificationDate = CFSTR("mdat");
const CFStringRef kSecAttrCreator = CFSTR("crtr");
const CFStringRef kSecAttrType = CFSTR("type");
const CFStringRef kSecAttrIsInvisible = CFSTR("invi");
const CFStringRef kSecAttrSynchronizable = CFSTR("sync");
const CFStringRef kSecAttrAccessible = CFSTR("pdmn");
const CFStringRef kSecAttrAccessibleWhenUnlocked = CFSTR("ak");
const CFStringRef kSecAttrAccessibleAfterFirstUnlock = CFSTR("ck");
/* The strings of these three, from the tree's Security under the APSL 2.0
   (OSX/sec/Security/SecItemConstants.c). A query whose
   kSecAttrSynchronizable is kSecAttrSynchronizableAny matches items whether
   they synchronize or not, as every query here does (isControlKey). */
const CFStringRef kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly = CFSTR("cku");
const CFStringRef kSecAttrSynchronizableAny = CFSTR("syna");
const CFStringRef kSecAttrSubject = CFSTR("subj");
const CFStringRef kSecAttrAccessGroup = CFSTR("agrp");
const CFStringRef kSecMatchLimit = CFSTR("m_Limit");
const CFStringRef kSecMatchLimitOne = CFSTR("m_LimitOne");
const CFStringRef kSecMatchLimitAll = CFSTR("m_LimitAll");
const CFStringRef kSecMatchSearchList = CFSTR("m_SearchList");
const CFStringRef kSecMatchCaseInsensitive = CFSTR("m_CaseInsensitive");
const CFStringRef kSecReturnData = CFSTR("r_Data");
const CFStringRef kSecReturnAttributes = CFSTR("r_Attributes");
const CFStringRef kSecReturnRef = CFSTR("r_Ref");
const CFStringRef kSecReturnPersistentRef = CFSTR("r_PersistentRef");
const CFStringRef kSecValueData = CFSTR("v_Data");
const CFStringRef kSecValueRef = CFSTR("v_Ref");
const CFStringRef kSecValuePersistentRef = CFSTR("v_PersistentRef");
const CFStringRef kSecUseKeychain = CFSTR("u_Keychain");
const CFStringRef kSecUseDataProtectionKeychain = CFSTR("nleg");
/* The strings of these, from the tree's Security under the APSL 2.0
   (OSX/sec/Security/SecItemConstants.c). */
const CFStringRef kSecAttrAccessControl = CFSTR("accc");
const CFStringRef kSecAttrAccessibleWhenUnlockedThisDeviceOnly = CFSTR("aku");
const CFStringRef kSecAttrIssuer = CFSTR("issr");
const CFStringRef kSecAttrSubjectKeyID = CFSTR("skid");
const CFStringRef kSecAttrPublicKeyHash = CFSTR("pkhh");
const CFStringRef kSecMatchPolicy = CFSTR("m_Policy");
const CFStringRef kSecMatchTrustedOnly = CFSTR("m_TrustedOnly");
const CFStringRef kSecUseOperationPrompt = CFSTR("u_OpPrompt");
const CFStringRef kSecUseAuthenticationUI = CFSTR("u_AuthUI");
const CFStringRef kSecUseAuthenticationUIAllow = CFSTR("u_AuthUIA");
const CFStringRef kSecUseAuthenticationUIFail = CFSTR("u_AuthUIF");
const CFStringRef kSecUseAuthenticationUISkip = CFSTR("u_AuthUIS");

/* The strings of these, from the tree's APSL Security
   (OSX/sec/Security/SecItemConstants.c; kSecAttrAccess from
   OSX/libsecurity_keychain/lib/SecItemConstants.c). */
const CFStringRef kSecAttrAccess = CFSTR("acls");
const CFStringRef kSecMatchIssuers = CFSTR("m_Issuers");
const CFStringRef kSecMatchSubjectContains = CFSTR("m_SubjectContains");
const CFStringRef kSecMatchValidOnDate = CFSTR("m_ValidOnDate");
/* The same sources (group cr/iina-utm-libs, 19 Dec 2026; UTM imports
   them): kSecMatchItemList from OSX/sec/Security/SecItemConstants.c,
   kSecMatchSubjectStartsWith from
   OSX/libsecurity_keychain/lib/SecItemConstants.c. */
const CFStringRef kSecMatchItemList = CFSTR("m_ItemList");
const CFStringRef kSecMatchSubjectStartsWith = CFSTR("m_SubjectStartsWith");
const CFStringRef kSecUseAuthenticationContext = CFSTR("u_AuthCtx");

/* ---- The store: keychaind ---- */

/* The system's service, never one of the same name in the user's own
   session: any program could have put that one there. */
static xpc_pipe_t servicePipe(void) {
    static xpc_pipe_t pipe;
    static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
    pthread_mutex_lock(&lock);
    if (pipe == NULL)
        pipe = xpc_pipe_create(KEYCHAIND_SERVICE, XPC_PIPE_PRIVILEGED);
    pthread_mutex_unlock(&lock);
    return pipe;
}

static OSStatus sendOnce(xpc_object_t request, xpc_object_t *reply) {
    xpc_pipe_t pipe = servicePipe();
    *reply = NULL;
    if (pipe == NULL || xpc_pipe_routine(pipe, request, reply) != 0 || *reply == NULL)
        return errSecNotAvailable;
    if (xpc_dictionary_get_value(*reply, "status") == NULL)
        return errSecInternalComponent;
    return (OSStatus)xpc_dictionary_get_int64(*reply, "status");
}

/* The keychain is locked: the session's agent asks the user for the login
   password and unlocks it. Its answer is not taken as proof: the request
   is sent again. A process without a session has nobody to ask. */
static Boolean askUserToUnlock(void) {
    xpc_pipe_t agent = xpc_pipe_create(KEYCHAIN_AGENT_SERVICE, 0);
    xpc_object_t request, reply = NULL;
    Boolean unlocked = false;
    if (agent == NULL)
        return false;
    request = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(request, "op", "unlock");
    if (xpc_pipe_routine(agent, request, &reply) == 0 && reply != NULL) {
        unlocked = xpc_dictionary_get_bool(reply, "unlocked");
        xpc_release(reply);
    }
    xpc_release(request);
    xpc_release(agent);
    return unlocked;
}

/* What a request about one item carries for the user's say (KeychainItem.h):
   the application's prompt, whether the user may be asked, a ticket. */
typedef struct { CFStringRef prompt; Boolean noask; uint64_t ticket; uint64_t gotTicket; } AskExtra;

/* Sends "op" about the item with this identifier and with these contents
   (either may be NULL); *answer gets the plist under answerKey. */
static OSStatus askWith(const char *op, CFStringRef identifier, CFDictionaryRef item, Boolean mayAsk, const char *answerKey,
                        CFPropertyListRef *answer, AskExtra *extra) {
    xpc_object_t request = xpc_dictionary_create(NULL, NULL, 0), reply = NULL;
    OSStatus status = errSecSuccess;
    if (answer != NULL)
        *answer = NULL;
    xpc_dictionary_set_string(request, "op", op);
    if (extra != NULL) {
        char text[1024];
        extra->gotTicket = 0;
        if (extra->prompt != NULL && CFStringGetCString(extra->prompt, text, sizeof(text), kCFStringEncodingUTF8))
            xpc_dictionary_set_string(request, "prompt", text);
        if (extra->noask)
            xpc_dictionary_set_bool(request, "noask", true);
        if (extra->ticket != 0)
            xpc_dictionary_set_uint64(request, "ticket", extra->ticket);
    }
    if (identifier != NULL) {
        char text[128];
        if (CFStringGetCString(identifier, text, sizeof(text), kCFStringEncodingUTF8))
            xpc_dictionary_set_string(request, "id", text);
    }
    if (item != NULL) {
        CFDataRef data = CFPropertyListCreateData(NULL, item, kCFPropertyListBinaryFormat_v1_0, 0, NULL);
        if (data == NULL)
            status = errSecParam;   /* a value that no property list holds */
        else {
            xpc_dictionary_set_data(request, "item", CFDataGetBytePtr(data), (size_t)CFDataGetLength(data));
            CFRelease(data);
        }
    }
    if (status == errSecSuccess) {
        status = sendOnce(request, &reply);
        if (status == errSecInteractionNotAllowed && mayAsk && askUserToUnlock()) {
            xpc_release(reply);
            status = sendOnce(request, &reply);
        }
    }
    if (status == errSecInteractionRequired && extra != NULL && reply != NULL)
        extra->gotTicket = xpc_dictionary_get_uint64(reply, "ticket");
    if (status == errSecSuccess && answerKey != NULL) {
        size_t size = 0;
        const void *bytes = xpc_dictionary_get_data(reply, answerKey, &size);
        CFDataRef data = bytes != NULL ? CFDataCreateWithBytesNoCopy(NULL, bytes, (CFIndex)size, kCFAllocatorNull) : NULL;
        *answer = data != NULL ? CFPropertyListCreateWithData(NULL, data, kCFPropertyListMutableContainers, NULL, NULL) : NULL;
        if (data != NULL)
            CFRelease(data);
        if (*answer == NULL)
            status = errSecDecode;
    }
    if (reply != NULL)
        xpc_release(reply);
    xpc_release(request);
    return status;
}

static OSStatus ask(const char *op, CFStringRef identifier, CFDictionaryRef item, Boolean mayAsk, const char *answerKey,
                    CFPropertyListRef *answer) {
    return askWith(op, identifier, item, mayAsk, answerKey, answer, NULL);
}

/* The user's items, without their secrets. */
static OSStatus copyItems(Boolean mayAsk, CFMutableArrayRef *items) {
    return ask("list", NULL, NULL, mayAsk, "items", (CFPropertyListRef *)items);
}

typedef enum { kUIAllow, kUIFail, kUISkip } AuthenticationUI;

/* The session's Keychain Agent asks the user about a ticket keychaind gave
   (KeychainItem.h); keychaind keeps the answer, which the agent's reply does
   not give. False: nobody could be asked (no agent: no graphical session). */
static Boolean askUserAbout(uint64_t ticket) {
    xpc_pipe_t agent = xpc_pipe_create(KEYCHAIN_AGENT_SERVICE, 0);
    xpc_object_t request, reply = NULL;
    Boolean asked = false;
    if (agent == NULL)
        return false;
    request = xpc_dictionary_create(NULL, NULL, 0);
    xpc_dictionary_set_string(request, "op", "access");
    xpc_dictionary_set_uint64(request, "ticket", ticket);
    if (xpc_pipe_routine(agent, request, &reply) == 0 && reply != NULL) {
        asked = true;
        xpc_release(reply);
    }
    xpc_release(request);
    xpc_release(agent);
    return asked;
}

/*
 * "item" or "update" about one item, with the user's say when keychaind
 * needs it: another application's item, or an access control that asks for
 * the user (presence, the passcode: the login password). As documented,
 * kSecUseAuthenticationUIFail gives errSecInteractionNotAllowed and
 * kSecUseAuthenticationUISkip errSecInteractionRequired (the caller passes
 * the item over), both without asking; so does a process with nobody to
 * ask (an audit session without graphic access, as one from ssh). The user's no is errSecUserCanceled ("User
 * canceled the operation"). What nothing the user could do would satisfy
 * (biometry, a companion device, an application password, none of which
 * Minkar has) is errSecAuthFailed. The prompt is the application's
 * kSecUseOperationPrompt, shown as its own text.
 */
/* Whether this process's audit session is one the user sees (the desktop's):
   one from ssh has no one to ask. As authd does (OSX/authd/session.c), the
   initial session, where Atlas's desktop runs until loginwindow makes the
   user's own, counts as the console's, with graphic access. */
static Boolean hasGraphicSession(void) {
    SessionAttributeBits bits = 0;
    return SessionGetInfo(callerSecuritySession, NULL, &bits) == errSessionSuccess &&
           (bits & (sessionHasGraphicAccess | sessionIsRoot)) != 0;
}

static OSStatus withUser(const char *op, CFStringRef identifier, CFDictionaryRef item, AuthenticationUI ui,
                         CFStringRef prompt, const char *answerKey, CFPropertyListRef *answer) {
    Boolean noSession = ui == kUIAllow && !hasGraphicSession();
    AskExtra extra = { prompt, ui != kUIAllow || noSession, 0, 0 };
    OSStatus status = askWith(op, identifier, item, ui == kUIAllow, answerKey, answer, &extra);
    if (status != errSecInteractionRequired)
        return status;
    if (ui == kUIFail || noSession)
        return errSecInteractionNotAllowed;
    if (ui == kUISkip)
        return errSecInteractionRequired;
    if (extra.gotTicket == 0)
        return errSecAuthFailed;
    if (!askUserAbout(extra.gotTicket))
        return errSecInteractionNotAllowed;
    extra.ticket = extra.gotTicket;
    status = askWith(op, identifier, item, false, answerKey, answer, &extra);
    return status == errSecInteractionRequired ? errSecUserCanceled : status;
}

/* The item whole, with its secret, when this application may have it. */
static OSStatus copyWholeAsking(CFDictionaryRef item, AuthenticationUI ui, CFStringRef prompt, CFDictionaryRef *whole) {
    if (_SecAccessControlPropertyListNeedsApplicationPassword(CFDictionaryGetValue(item, kItemAccessKey)))
        MINKAR_STUB();      /* an application password (kSecAccessControlApplicationPassword) */
    return withUser("item", CFDictionaryGetValue(item, kItemIDKey), NULL, ui, prompt, "item", (CFPropertyListRef *)whole);
}

/* Without the user: only what this application may have as it is. */
static OSStatus copyWhole(CFDictionaryRef item, CFDictionaryRef *whole) {
    return copyWholeAsking(item, kUISkip, NULL, whole);
}

/* ---- Items as CF objects (SecKeychainItemRef) ---- */

struct __SecKeychainItem {
    CFRuntimeBase base;
    CFDictionaryRef item;
};

static void itemFinalize(CFTypeRef cf) {
    struct __SecKeychainItem *i = (struct __SecKeychainItem *)cf;
    if (i->item != NULL) CFRelease(i->item);
}

SEC_TYPE(SecKeychainItem, "SecKeychainItem", itemFinalize)

static SecKeychainItemRef createItemRef(CFDictionaryRef item) {
    struct __SecKeychainItem *ref = _SecCreateInstance(SecKeychainItemGetTypeID(), sizeof(struct __SecKeychainItem));
    if (ref != NULL)
        ref->item = CFDictionaryCreateCopy(NULL, item);
    return ref;
}

/*
 * A keychain: the user's store, or one SecKeychainOpen named elsewhere.
 * There is one store; a keychain at another path is not one Minkar can
 * read, so adding to it gives errSecNoSuchKeychain and searching it finds
 * nothing. The store is the default keychain under the names it is
 * opened by: ~/Library/Keychains/ and login.keychain, login.keychain-db
 * or items.plist.
 */
struct __SecKeychain {
    CFRuntimeBase base;
    Boolean isStore;
};

SEC_TYPE(SecKeychain, "SecKeychain", NULL)

static SecKeychainRef createKeychain(Boolean isStore) {
    struct __SecKeychain *k = _SecCreateInstance(SecKeychainGetTypeID(), sizeof(struct __SecKeychain));
    if (k != NULL)
        k->isStore = isStore;
    return k;
}

/* The user's domain has the store as its default; there is no system
   keychain, and no removable one in the dynamic domain. */
OSStatus SecKeychainCopyDomainDefault(SecPreferencesDomain domain, SecKeychainRef *keychain) {
    if (keychain == NULL)
        return errSecParam;
    *keychain = NULL;
    switch (domain) {
    case kSecPreferencesDomainUser:
        return SecKeychainCopyDefault(keychain);
    case kSecPreferencesDomainSystem:
    case kSecPreferencesDomainCommon:
    case kSecPreferencesDomainDynamic:
        return errSecNoDefaultKeychain;
    default:
        return errSecParam;
    }
}

OSStatus SecKeychainCopyDefault(SecKeychainRef *keychain) {
    if (keychain == NULL)
        return errSecParam;
    *keychain = createKeychain(true);
    return *keychain != NULL ? errSecSuccess : errSecAllocate;
}

/* Whether a path names the store: its directory is the keychains'
   directory (a bare name is looked for there) and its name one of the
   store's. */
/* Where the user's keychains are: ~/Library/Keychains/items.plist, the name
   the store had before keychaind, still one of those it is opened by. */
static void storePath(char path[PATH_MAX]) {
    const char *home = getenv("HOME");
    if (home == NULL || home[0] == '\0') {
        struct passwd *pw = getpwuid(getuid());
        home = pw != NULL ? pw->pw_dir : "/tmp";
    }
    snprintf(path, PATH_MAX, "%s/Library/Keychains/items.plist", home);
}

static Boolean pathIsStore(const char *pathName) {
    static const char *const names[] = { "login.keychain", "login.keychain-db", "items.plist" };
    char directory[PATH_MAX], given[PATH_MAX], a[PATH_MAX], b[PATH_MAX];
    const char *slash = strrchr(pathName, '/');
    const char *name = slash != NULL ? slash + 1 : pathName;
    Boolean known = false;
    for (size_t i = 0; i < sizeof(names) / sizeof(names[0]); i++)
        if (strcmp(name, names[i]) == 0)
            known = true;
    if (!known)
        return false;
    storePath(directory);
    *strrchr(directory, '/') = 0;
    if (slash == NULL)
        return true;
    if (slash == pathName)
        strlcpy(given, "/", sizeof(given));
    else
        snprintf(given, sizeof(given), "%.*s", (int)(slash - pathName), pathName);
    return realpath(given, a) != NULL && realpath(directory, b) != NULL && strcmp(a, b) == 0;
}

/* As documented, the keychain is not checked to exist here; using it does. */
OSStatus SecKeychainOpen(const char *pathName, SecKeychainRef *keychain) {
    if (keychain != NULL)
        *keychain = NULL;
    if (pathName == NULL || keychain == NULL)
        return errSecParam;
    *keychain = createKeychain(pathIsStore(pathName));
    return *keychain != NULL ? errSecSuccess : errSecAllocate;
}

/* Whether a keychain, a list of them or NULL (the search list) includes
   the store; badRef: something given that is not a keychain. */
static Boolean includesStore(CFTypeRef keychainOrArray, Boolean *badRef) {
    *badRef = false;
    if (keychainOrArray == NULL)
        return true;
    if (CFGetTypeID(keychainOrArray) == SecKeychainGetTypeID())
        return ((struct __SecKeychain *)keychainOrArray)->isStore;
    if (CFGetTypeID(keychainOrArray) != CFArrayGetTypeID()) {
        *badRef = true;
        return false;
    }
    Boolean found = false;
    for (CFIndex i = 0, n = CFArrayGetCount(keychainOrArray); i < n; i++) {
        CFTypeRef k = CFArrayGetValueAtIndex(keychainOrArray, i);
        if (k == NULL || CFGetTypeID(k) != SecKeychainGetTypeID()) {
            *badRef = true;
            return false;
        }
        found |= ((struct __SecKeychain *)k)->isStore;
    }
    return found;
}

/* ---- Matching ---- */

static Boolean isControlKey(CFStringRef key) {
    return CFStringHasPrefix(key, CFSTR("m_")) || CFStringHasPrefix(key, CFSTR("r_")) || CFStringHasPrefix(key, CFSTR("v_")) ||
           CFStringHasPrefix(key, CFSTR("u_")) || CFEqual(key, kSecClass) || CFEqual(key, kSecUseDataProtectionKeychain) ||
           CFEqual(key, kSecAttrSynchronizable) || CFEqual(key, kSecAttrAccessible) || CFEqual(key, kItemIDKey) ||
           CFEqual(key, kSecAttrAccessControl) || CFEqual(key, kItemAccessKey) ||
           CFEqual(key, kSecAttrAccess) || CFEqual(key, kItemACLKey) || CFEqual(key, kItemAllowedKey);
}

static Boolean valuesMatch(CFTypeRef want, CFTypeRef have, Boolean caseInsensitive) {
    if (want == NULL || have == NULL)
        return want == have;
    if (caseInsensitive && CFGetTypeID(want) == CFStringGetTypeID() && CFGetTypeID(have) == CFStringGetTypeID())
        return CFStringCompare(want, have, kCFCompareCaseInsensitive) == kCFCompareEqualTo;
    return CFEqual(want, have);
}

typedef struct { CFDictionaryRef query; Boolean caseInsensitive; Boolean matched; } MatchContext;

static void matchAttribute(const void *key, const void *value, void *context) {
    MatchContext *m = context;
    CFDictionaryRef item = (CFDictionaryRef)m->query;
    if (!m->matched || isControlKey(key))
        return;
    if (!valuesMatch(value, CFDictionaryGetValue(item, key), m->caseInsensitive))
        m->matched = false;
}

static CFTypeRef copyRef(CFDictionaryRef item);

/* kSecMatchItemList: the item must be one of the list's, given as a
   keychain item, a key or a persistent reference. */
static Boolean inItemList(CFDictionaryRef item, CFTypeRef list) {
    if (CFGetTypeID(list) != CFArrayGetTypeID())
        return false;
    CFTypeRef identifier = CFDictionaryGetValue(item, kItemIDKey);
    CFTypeRef ref = NULL;
    Boolean found = false;
    for (CFIndex i = 0, n = CFArrayGetCount(list); i < n && !found; i++) {
        CFTypeRef e = CFArrayGetValueAtIndex(list, i);
        if (CFGetTypeID(e) == SecKeychainItemGetTypeID())
            found = CFEqual(CFDictionaryGetValue(((struct __SecKeychainItem *)e)->item, kItemIDKey), identifier);
        else if (CFGetTypeID(e) == CFDataGetTypeID()) {
            CFStringRef s = CFStringCreateFromExternalRepresentation(NULL, e, kCFStringEncodingUTF8);
            found = s != NULL && CFEqual(s, identifier);
            if (s != NULL)
                CFRelease(s);
        } else if (CFGetTypeID(e) == SecKeyGetTypeID()) {
            if (ref == NULL)
                ref = copyRef(item);
            found = ref != NULL && CFEqual(ref, e);
        }
    }
    if (ref != NULL)
        CFRelease(ref);
    return found;
}

static Boolean itemMatches(CFDictionaryRef item, CFDictionaryRef query) {
    CFTypeRef list = CFDictionaryGetValue(query, kSecMatchItemList);
    if (list != NULL && !inItemList(item, list))
        return false;
    CFTypeRef cls = CFDictionaryGetValue(query, kSecClass);
    CFTypeRef ref = CFDictionaryGetValue(query, kSecValueRef);
    CFTypeRef caseInsensitive = CFDictionaryGetValue(query, kSecMatchCaseInsensitive);
    if (cls != NULL && !CFEqual(cls, CFDictionaryGetValue(item, kItemClassKey)))
        return false;
    if (ref != NULL && CFGetTypeID(ref) == SecKeychainItemGetTypeID() &&
        !CFEqual(CFDictionaryGetValue(((struct __SecKeychainItem *)ref)->item, kItemIDKey), CFDictionaryGetValue(item, kItemIDKey)))
        return false;
    /* A certificate or a key given as kSecValueRef matches only its own
       item (the same DER, the same key). */
    if (ref != NULL && CFGetTypeID(ref) == SecCertificateGetTypeID()) {
        CFDataRef der = SecCertificateCopyData((SecCertificateRef)ref);
        Boolean same = der != NULL && CFEqual(CFDictionaryGetValue(item, kItemClassKey), kSecClassCertificate) &&
                       valuesMatch(der, CFDictionaryGetValue(item, kItemDataKey), false);
        if (der != NULL)
            CFRelease(der);
        if (!same)
            return false;
    }
    if (ref != NULL && CFGetTypeID(ref) == SecKeyGetTypeID()) {
        CFDataRef external = SecKeyCopyExternalRepresentation((SecKeyRef)ref, NULL);
        Boolean same = external != NULL && CFEqual(CFDictionaryGetValue(item, kItemClassKey), kSecClassKey) &&
                       valuesMatch(external, CFDictionaryGetValue(item, kItemDataKey), false);
        if (external != NULL)
            CFRelease(external);
        if (!same)
            return false;
    }
    MatchContext m = { item, caseInsensitive != NULL && CFEqual(caseInsensitive, kCFBooleanTrue), true };
    CFDictionaryApplyFunction(query, matchAttribute, &m);
    return m.matched;
}

static Boolean wants(CFDictionaryRef query, CFStringRef key) {
    CFTypeRef value = CFDictionaryGetValue(query, key);
    return value != NULL && CFEqual(value, kCFBooleanTrue);
}

/* A key item's reference is its key, a certificate item's its
   certificate; any other's, a keychain item. */
static CFTypeRef copyRef(CFDictionaryRef item) {
    CFTypeRef data;
    if (CFEqual(CFDictionaryGetValue(item, kItemClassKey), kSecClassCertificate) &&
        (data = CFDictionaryGetValue(item, kItemDataKey)) != NULL)
        return SecCertificateCreateWithData(NULL, data);
    if (CFEqual(CFDictionaryGetValue(item, kItemClassKey), kSecClassKey) &&
        (data = CFDictionaryGetValue(item, kItemDataKey)) != NULL) {
        const void *keys[] = { kSecAttrKeyType, kSecAttrKeyClass };
        const void *values[] = { CFDictionaryGetValue(item, kSecAttrKeyType), CFDictionaryGetValue(item, kSecAttrKeyClass) };
        if (values[0] == NULL || values[1] == NULL)
            return NULL;
        CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks,
                                                        &kCFTypeDictionaryValueCallBacks);
        SecKeyRef key = SecKeyCreateWithData(data, attributes, NULL);
        CFRelease(attributes);
        return key;
    }
    return createItemRef(item);
}

static CFTypeRef resultFor(CFDictionaryRef item, CFDictionaryRef query) {
    Boolean data = wants(query, kSecReturnData), attributes = wants(query, kSecReturnAttributes);
    Boolean ref = wants(query, kSecReturnRef), persistent = wants(query, kSecReturnPersistentRef);
    int count = data + attributes + ref + persistent;

    if (count == 1 && data) {
        CFTypeRef bytes = CFDictionaryGetValue(item, kItemDataKey);
        return bytes != NULL ? CFRetain(bytes) : CFDataCreate(NULL, NULL, 0);
    }
    if (count == 1 && ref)
        return copyRef(item);
    if (count == 1 && persistent)
        return CFStringCreateExternalRepresentation(NULL, CFDictionaryGetValue(item, kItemIDKey), kCFStringEncodingUTF8, 0);
    CFMutableDictionaryRef result = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (attributes || count == 0) {
        CFIndex n = CFDictionaryGetCount(item);
        const void *keys[n], *values[n];
        CFDictionaryGetKeysAndValues(item, keys, values);
        for (CFIndex i = 0; i < n; i++)
            if (!CFEqual(keys[i], kItemDataKey) && !CFEqual(keys[i], kItemIDKey) && !CFEqual(keys[i], kItemAccessKey) &&
                !CFEqual(keys[i], kItemACLKey) && !CFEqual(keys[i], kItemAllowedKey))
                CFDictionarySetValue(result, keys[i], values[i]);
        /* An item kept before the protection was stored has the default. */
        if (!CFDictionaryContainsKey(result, kSecAttrAccessible))
            CFDictionarySetValue(result, kSecAttrAccessible, kSecAttrAccessibleWhenUnlocked);
        SecAccessControlRef access = _SecAccessControlCreateFromPropertyList(CFDictionaryGetValue(item, kItemAccessKey));
        if (access != NULL) {
            CFDictionarySetValue(result, kSecAttrAccessControl, access);
            CFRelease(access);
        }
    }
    if (data && CFDictionaryGetValue(item, kItemDataKey) != NULL)
        CFDictionarySetValue(result, kSecValueData, CFDictionaryGetValue(item, kItemDataKey));
    if (ref) {
        CFTypeRef r = copyRef(item);
        if (r != NULL) {
            CFDictionarySetValue(result, kSecValueRef, r);
            CFRelease(r);
        }
    }
    return result;
}

/* ---- Items that need the user ---- */

/*
 * An item added with an access control whose flags ask for the user, and
 * an item of another application's, have their secret read only after the
 * user says so: keychaind decides, and the session's Keychain Agent asks
 * (withUser, above). The item's attributes need nobody.
 */
static Boolean needsUser(CFDictionaryRef item) {
    CFTypeRef allowed = CFDictionaryGetValue(item, kItemAllowedKey);
    return _SecAccessControlPropertyListNeedsUser(CFDictionaryGetValue(item, kItemAccessKey)) ||
           (allowed != NULL && !CFEqual(allowed, kCFBooleanTrue));
}

static AuthenticationUI authenticationUI(CFDictionaryRef query) {
    CFTypeRef ui = CFDictionaryGetValue(query, kSecUseAuthenticationUI);
    if (ui != NULL && CFEqual(ui, kSecUseAuthenticationUIFail))
        return kUIFail;
    if (ui != NULL && CFEqual(ui, kSecUseAuthenticationUISkip))
        return kUISkip;
    return kUIAllow;
}

static CFStringRef operationPrompt(CFDictionaryRef query) {
    CFTypeRef prompt = CFDictionaryGetValue(query, kSecUseOperationPrompt);
    return prompt != NULL && CFGetTypeID(prompt) == CFStringGetTypeID() ? prompt : NULL;
}

/* The query's own values that have a type to check. */
static OSStatus checkQuery(CFDictionaryRef query) {
    CFTypeRef v;
    if ((v = CFDictionaryGetValue(query, kSecUseAuthenticationUI)) != NULL &&
        !CFEqual(v, kSecUseAuthenticationUIAllow) && !CFEqual(v, kSecUseAuthenticationUIFail) &&
        !CFEqual(v, kSecUseAuthenticationUISkip))
        return errSecParam;
    if ((v = CFDictionaryGetValue(query, kSecUseOperationPrompt)) != NULL && CFGetTypeID(v) != CFStringGetTypeID())
        return errSecParam;
    if ((v = CFDictionaryGetValue(query, kSecMatchPolicy)) != NULL && CFGetTypeID(v) != SecPolicyGetTypeID())
        return errSecParam;
    if ((v = CFDictionaryGetValue(query, kSecMatchTrustedOnly)) != NULL && CFGetTypeID(v) != CFBooleanGetTypeID())
        return errSecParam;
    if ((v = CFDictionaryGetValue(query, kSecAttrAccessControl)) != NULL && CFGetTypeID(v) != SecAccessControlGetTypeID())
        return errSecParam;
    return errSecSuccess;
}

/* Whether the query's keychains (kSecUseKeychain, kSecMatchSearchList)
   include the store; status: errSecParam for one that is not a keychain. */
static Boolean queryIncludesStore(CFDictionaryRef query, OSStatus *status) {
    Boolean bad = false, store = true;
    CFTypeRef keychain = CFDictionaryGetValue(query, kSecUseKeychain);
    CFTypeRef list = CFDictionaryGetValue(query, kSecMatchSearchList);
    *status = errSecSuccess;
    if (keychain != NULL)
        store = includesStore(keychain, &bad);
    if (!bad && store && list != NULL)
        store = includesStore(list, &bad);
    if (bad)
        *status = errSecParam;
    return store;
}

/* ---- SecItem ---- */

static Boolean supportedClass(CFTypeRef cls) {
    return cls != NULL && (CFEqual(cls, kSecClassGenericPassword) || CFEqual(cls, kSecClassInternetPassword) ||
                           CFEqual(cls, kSecClassKey) || CFEqual(cls, kSecClassCertificate));
}

/* ---- Certificates as items ---- */

/*
 * A certificate item keeps the certificate's DER as its data, with its
 * subject and issuer (their normalized sequences), and as its public key
 * hash (kSecAttrPublicKeyHash) the SHA-1 of its public key, the
 * application label its private key is kept with (a key item's, above),
 * so that the two make an identity (SecIdentitySearch, Identity.c). Its
 * label is the subject's summary unless one is given. From kSecValueRef (a
 * SecCertificate) or kSecValueData (DER). Two certificate items are the
 * same item when their DER is the same. (Group cr/cyberduck-skim-swift,
 * 19 Dec 2026: SecKeychainItemImport and SecIdentitySearch keep and find
 * certificates in the keychain.)
 */
static OSStatus addCertificateAttributes(CFMutableDictionaryRef item, CFDictionaryRef attributes) {
    CFTypeRef ref = CFDictionaryGetValue(attributes, kSecValueRef);
    CFTypeRef data = CFDictionaryGetValue(attributes, kSecValueData);
    SecCertificateRef certificate = NULL;

    if (ref != NULL) {
        if (CFGetTypeID(ref) != SecCertificateGetTypeID())
            return errSecParam;
        certificate = (SecCertificateRef)CFRetain(ref);
    } else if (data != NULL && CFGetTypeID(data) == CFDataGetTypeID())
        certificate = SecCertificateCreateWithData(NULL, data);
    if (certificate == NULL)
        return errSecParam;
    CFDataRef der = SecCertificateCopyData(certificate);
    CFDataRef hash = _SecCertificateCopyPublicKeyHash(certificate);
    CFDataRef subject = SecCertificateCopyNormalizedSubjectSequence(certificate);
    CFDataRef issuer = SecCertificateCopyNormalizedIssuerSequence(certificate);
    OSStatus status = errSecDecode;
    if (der != NULL) {
        CFDictionarySetValue(item, kItemDataKey, der);
        if (hash != NULL)
            CFDictionarySetValue(item, kSecAttrPublicKeyHash, hash);
        if (subject != NULL)
            CFDictionarySetValue(item, kSecAttrSubject, subject);
        if (issuer != NULL)
            CFDictionarySetValue(item, kSecAttrIssuer, issuer);
        if (!CFDictionaryContainsKey(item, kSecAttrLabel)) {
            CFStringRef summary = SecCertificateCopySubjectSummary(certificate);
            if (summary != NULL) {
                CFDictionarySetValue(item, kSecAttrLabel, summary);
                CFRelease(summary);
            }
        }
        status = errSecSuccess;
    }
    if (der != NULL) CFRelease(der);
    if (hash != NULL) CFRelease(hash);
    if (subject != NULL) CFRelease(subject);
    if (issuer != NULL) CFRelease(issuer);
    CFRelease(certificate);
    return status;
}

/* ---- Keys as items ---- */

/*
 * A key item keeps the key's external representation as its data, with
 * its type, class and size; its application label is, as documented for
 * asymmetric keys, the SHA-1 of its public key (the public key's external
 * representation). From kSecValueRef (a SecKey) or kSecValueData with
 * kSecAttrKeyType and kSecAttrKeyClass.
 */
static OSStatus addKeyAttributes(CFMutableDictionaryRef item, CFDictionaryRef attributes) {
    CFTypeRef ref = CFDictionaryGetValue(attributes, kSecValueRef);
    CFDataRef data = NULL;
    SecKeyRef key = NULL;

    if (ref != NULL) {
        if (CFGetTypeID(ref) != SecKeyGetTypeID())
            return errSecParam;
        key = (SecKeyRef)CFRetain(ref);
    } else if ((data = CFDictionaryGetValue(attributes, kSecValueData)) != NULL && CFGetTypeID(data) == CFDataGetTypeID())
        key = SecKeyCreateWithData(data, attributes, NULL);
    if (key == NULL)
        return errSecParam;
    CFDataRef external = SecKeyCopyExternalRepresentation(key, NULL);
    CFDictionaryRef described = SecKeyCopyAttributes(key);
    SecKeyRef publicKey = SecKeyCopyPublicKey(key);
    CFDataRef publicData = publicKey != NULL ? SecKeyCopyExternalRepresentation(publicKey, NULL) : NULL;
    OSStatus status = errSecParam;
    if (external != NULL && described != NULL) {
        CFDictionarySetValue(item, kItemDataKey, external);
        CFDictionarySetValue(item, kSecAttrKeyType, CFDictionaryGetValue(described, kSecAttrKeyType));
        CFDictionarySetValue(item, kSecAttrKeyClass, CFDictionaryGetValue(described, kSecAttrKeyClass));
        CFDictionarySetValue(item, kSecAttrKeySizeInBits, CFDictionaryGetValue(described, kSecAttrKeySizeInBits));
        if (!CFDictionaryContainsKey(item, kSecAttrApplicationLabel) && publicData != NULL) {
            unsigned char hash[CC_SHA1_DIGEST_LENGTH];
            CC_SHA1(CFDataGetBytePtr(publicData), (CC_LONG)CFDataGetLength(publicData), hash);
            CFDataRef label = CFDataCreate(NULL, hash, sizeof(hash));
            CFDictionarySetValue(item, kSecAttrApplicationLabel, label);
            CFRelease(label);
        }
        status = errSecSuccess;
    }
    if (external != NULL) CFRelease(external);
    if (described != NULL) CFRelease(described);
    if (publicData != NULL) CFRelease(publicData);
    if (publicKey != NULL) CFRelease(publicKey);
    CFRelease(key);
    return status;
}

/* ---- Keychain events ---- */

/*
 * The callbacks SecKeychainAddCallback registered hear of the items this
 * process adds, updates and deletes, on the main queue, as events reach
 * a client on the reference platform through its run loop. There is no
 * keychain server, so other processes' changes are not heard of.
 */
typedef struct { SecKeychainCallback function; SecKeychainEventMask mask; void *context; } Callback;

static pthread_mutex_t sCallbackLock = PTHREAD_MUTEX_INITIALIZER;
static Callback *sCallbacks;
static size_t sCallbackCount;

OSStatus SecKeychainAddCallback(SecKeychainCallback callbackFunction, SecKeychainEventMask eventMask, void *userContext) {
    OSStatus status = errSecSuccess;
    if (callbackFunction == NULL)
        return errSecParam;
    pthread_mutex_lock(&sCallbackLock);
    for (size_t i = 0; i < sCallbackCount; i++)
        if (sCallbacks[i].function == callbackFunction)
            status = errSecDuplicateCallback;
    if (status == errSecSuccess) {
        Callback *grown = realloc(sCallbacks, (sCallbackCount + 1) * sizeof(Callback));
        if (grown == NULL)
            status = errSecAllocate;
        else {
            sCallbacks = grown;
            sCallbacks[sCallbackCount++] = (Callback){ callbackFunction, eventMask, userContext };
        }
    }
    pthread_mutex_unlock(&sCallbackLock);
    return status;
}

typedef struct { SecKeychainEvent event; CFDictionaryRef item; } Event;

static void deliver(void *context) {
    Event *e = context;
    SecKeychainCallbackInfo info = { 0, NULL, NULL, getpid() };
    size_t count;
    Callback *copy;

    pthread_mutex_lock(&sCallbackLock);
    count = sCallbackCount;
    copy = count > 0 ? malloc(count * sizeof(Callback)) : NULL;
    if (copy != NULL)
        memcpy(copy, sCallbacks, count * sizeof(Callback));
    pthread_mutex_unlock(&sCallbackLock);
    if (copy != NULL) {
        info.item = createItemRef(e->item);
        info.keychain = createKeychain(true);
        for (size_t i = 0; i < count; i++)
            if (copy[i].mask & (1u << e->event))
                copy[i].function(e->event, &info, copy[i].context);
        if (info.item != NULL) CFRelease(info.item);
        if (info.keychain != NULL) CFRelease(info.keychain);
        free(copy);
    }
    CFRelease(e->item);
    free(e);
}

static void notify(SecKeychainEvent event, CFDictionaryRef item) {
    Event *e;
    pthread_mutex_lock(&sCallbackLock);
    Boolean anyone = sCallbackCount > 0;
    pthread_mutex_unlock(&sCallbackLock);
    if (!anyone || (e = malloc(sizeof(Event))) == NULL)
        return;
    e->event = event;
    e->item = CFDictionaryCreateCopy(NULL, item);
    dispatch_async_f(dispatch_get_main_queue(), e, deliver);
}

OSStatus SecItemAdd(CFDictionaryRef attributes, CFTypeRef *result) {
    CFTypeRef cls;
    if (result != NULL)
        *result = NULL;
    if (attributes == NULL || (cls = CFDictionaryGetValue(attributes, kSecClass)) == NULL)
        return errSecParam;
    if (!supportedClass(cls))
        return errSecUnimplemented;
    OSStatus checked = checkQuery(attributes);
    if (checked != errSecSuccess)
        return checked;
    CFTypeRef access = CFDictionaryGetValue(attributes, kSecAttrAccessControl);
    /* The documentation: an item has an access control or a protection,
       not both. */
    CFTypeRef protection = CFDictionaryGetValue(attributes, kSecAttrAccessible);
    if (access != NULL && protection != NULL)
        return errSecParam;
    if (protection != NULL && !_SecIsAccessibleValue(protection))
        return errSecParam;
    Boolean bad;
    CFTypeRef keychain = CFDictionaryGetValue(attributes, kSecUseKeychain);
    if (keychain != NULL && !includesStore(keychain, &bad))
        return bad ? errSecParam : errSecNoSuchKeychain;
    CFTypeRef acls = CFDictionaryGetValue(attributes, kSecAttrAccess);
    if (acls != NULL && !_SecIsAccess(acls))
        return errSecParam;
    CFMutableDictionaryRef item = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFIndex n = CFDictionaryGetCount(attributes);
    const void *keys[n], *values[n];
    CFDictionaryGetKeysAndValues(attributes, keys, values);
    for (CFIndex i = 0; i < n; i++)
        if (!isControlKey(keys[i]))
            CFDictionarySetValue(item, keys[i], values[i]);
    CFDictionarySetValue(item, kItemClassKey, cls);
    if (acls != NULL) {
        CFArrayRef plist = _SecAccessCopyPropertyList((SecAccessRef)acls);
        CFDictionarySetValue(item, kItemACLKey, plist);
        CFRelease(plist);
    }
    if (CFEqual(cls, kSecClassCertificate)) {
        OSStatus certificateStatus = addCertificateAttributes(item, attributes);
        if (certificateStatus != errSecSuccess) {
            CFRelease(item);
            return certificateStatus;
        }
    }
    if (CFEqual(cls, kSecClassKey)) {
        OSStatus keyStatus = addKeyAttributes(item, attributes);
        if (keyStatus != errSecSuccess) {
            CFRelease(item);
            return keyStatus;
        }
    }
    /* The item's protection is one of its attributes (kSecAttrAccessible,
       returned with kSecReturnAttributes): the one given, the access
       control's, or kSecAttrAccessibleWhenUnlocked, the documented
       default. */
    if (access != NULL)
        protection = _SecAccessControlGetProtection((SecAccessControlRef)access);
    CFDictionarySetValue(item, kSecAttrAccessible, protection != NULL ? protection : kSecAttrAccessibleWhenUnlocked);
    if (access != NULL) {
        CFDictionaryRef plist = _SecAccessControlCopyPropertyList((SecAccessControlRef)access);
        CFDictionarySetValue(item, kItemAccessKey, plist);
        CFRelease(plist);
    }
    CFTypeRef data = CFDictionaryGetValue(attributes, kSecValueData);
    if (data != NULL && CFGetTypeID(data) == CFDataGetTypeID() && !CFEqual(cls, kSecClassKey) &&
        !CFEqual(cls, kSecClassCertificate))
        CFDictionarySetValue(item, kItemDataKey, data);
    CFDateRef now = CFDateCreate(NULL, CFAbsoluteTimeGetCurrent());
    CFDictionarySetValue(item, kSecAttrCreationDate, now);
    CFDictionarySetValue(item, kSecAttrModificationDate, now);
    CFRelease(now);
    CFUUIDRef uuid = CFUUIDCreate(NULL);
    CFStringRef identifier = CFUUIDCreateString(NULL, uuid);
    CFDictionarySetValue(item, kItemIDKey, identifier);
    CFRelease(identifier);
    CFRelease(uuid);

    OSStatus status = ask("add", NULL, item, authenticationUI(attributes) == kUIAllow, NULL, NULL);
    /* The secret is handed back only as reading it would be: with the
       user's say when its access control asks for the user. Without it,
       the item is not kept. */
    CFDictionaryRef whole = NULL;
    if (status == errSecSuccess && result != NULL && wants(attributes, kSecReturnData) &&
        _SecAccessControlPropertyListNeedsUser(CFDictionaryGetValue(item, kItemAccessKey))) {
        status = copyWholeAsking(item, authenticationUI(attributes), operationPrompt(attributes), &whole);
        if (status == errSecInteractionRequired)        /* kSecUseAuthenticationUISkip */
            status = errSecInteractionNotAllowed;
        if (status != errSecSuccess)
            (void)ask("delete", CFDictionaryGetValue(item, kItemIDKey), NULL, false, NULL, NULL);
    }
    if (status == errSecSuccess)
        notify(kSecAddEvent, item);
    if (status == errSecSuccess && result != NULL &&
        (wants(attributes, kSecReturnData) || wants(attributes, kSecReturnAttributes) || wants(attributes, kSecReturnRef)))
        *result = resultFor(whole != NULL ? whole : item, attributes);
    if (whole != NULL)
        CFRelease(whole);
    CFRelease(item);
    return status;
}

/* A query that names a private key by its contents: they are compared here,
   so the keys this application may have are fetched whole first. */
static Boolean matchesByKey(CFDictionaryRef query) {
    CFTypeRef ref = CFDictionaryGetValue(query, kSecValueRef), list = CFDictionaryGetValue(query, kSecMatchItemList);
    if (ref != NULL && CFGetTypeID(ref) == SecKeyGetTypeID())
        return true;
    for (CFIndex i = 0; list != NULL && CFGetTypeID(list) == CFArrayGetTypeID() && i < CFArrayGetCount(list); i++)
        if (CFGetTypeID(CFArrayGetValueAtIndex(list, i)) == SecKeyGetTypeID())
            return true;
    return false;
}

static void fetchKeys(CFMutableArrayRef items) {
    for (CFIndex i = 0; i < CFArrayGetCount(items); i++) {
        CFDictionaryRef item = CFArrayGetValueAtIndex(items, i), whole = NULL;
        if (CFEqual(CFDictionaryGetValue(item, kItemClassKey), kSecClassKey) && CFDictionaryGetValue(item, kItemDataKey) == NULL &&
            !needsUser(item) && copyWhole(item, &whole) == errSecSuccess) {
            CFArraySetValueAtIndex(items, i, whole);
            CFRelease(whole);
        }
    }
}

OSStatus SecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
    CFTypeRef limit;
    Boolean all;
    if (result != NULL)
        *result = NULL;
    if (query == NULL)
        return errSecParam;
    OSStatus status = checkQuery(query);
    if (status != errSecSuccess)
        return status;
    if (!queryIncludesStore(query, &status))
        return status != errSecSuccess ? status : errSecItemNotFound;
    limit = CFDictionaryGetValue(query, kSecMatchLimit);
    all = limit != NULL && CFEqual(limit, kSecMatchLimitAll);
    AuthenticationUI ui = authenticationUI(query);
    Boolean data = wants(query, kSecReturnData), ref = wants(query, kSecReturnRef);
    CFMutableArrayRef items = NULL;
    if ((status = copyItems(ui == kUIAllow, &items)) != errSecSuccess)
        return ui == kUISkip && status == errSecInteractionNotAllowed ? errSecItemNotFound : status;
    if (matchesByKey(query))
        fetchKeys(items);
    CFMutableArrayRef found = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0, count = CFArrayGetCount(items); i < count; i++) {
        CFDictionaryRef item = CFArrayGetValueAtIndex(items, i), whole = NULL;
        if (!itemMatches(item, query))
            continue;
        /* A key's reference holds the key: a secret too. */
        Boolean key = ref && CFEqual(CFDictionaryGetValue(item, kItemClassKey), kSecClassKey) &&
                      CFDictionaryGetValue(item, kItemDataKey) == NULL;
        if (data || key) {
            status = copyWholeAsking(item, ui, operationPrompt(query), &whole);
            if (status == errSecItemNotFound) {     /* deleted meanwhile */
                status = errSecSuccess;
                continue;
            }
            /* kSecUseAuthenticationUISkip: passed over, as documented. */
            if (ui == kUISkip && (status == errSecInteractionRequired || status == errSecAuthFailed)) {
                status = errSecSuccess;
                continue;
            }
            if (status != errSecSuccess)
                break;
        }
        CFTypeRef one = resultFor(whole != NULL ? whole : item, query);
        if (whole != NULL)
            CFRelease(whole);
        if (one == NULL)
            continue;
        CFArrayAppendValue(found, one);
        CFRelease(one);
        if (!all)
            break;
    }
    CFRelease(items);
    if (status == errSecSuccess)
        status = CFArrayGetCount(found) > 0 ? errSecSuccess : errSecItemNotFound;
    if (status == errSecSuccess && result != NULL)
        *result = all ? CFRetain(found) : CFRetain(CFArrayGetValueAtIndex(found, 0));
    CFRelease(found);
    return status;
}

typedef struct { CFMutableDictionaryRef item; } UpdateContext;

static void applyUpdate(const void *key, const void *value, void *context) {
    CFMutableDictionaryRef item = ((UpdateContext *)context)->item;
    if (CFEqual(key, kSecValueData))
        CFDictionarySetValue(item, kItemDataKey, value);
    else if (!isControlKey(key))
        CFDictionarySetValue(item, key, value);
}

OSStatus SecItemUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
    if (query == NULL || attributesToUpdate == NULL)
        return errSecParam;
    OSStatus status = checkQuery(query);
    if (status == errSecSuccess)
        status = checkQuery(attributesToUpdate);
    if (status != errSecSuccess)
        return status;
    if (!queryIncludesStore(query, &status))
        return status != errSecSuccess ? status : errSecItemNotFound;
    /* An access control is set when the item is added, not changed. */
    if (CFDictionaryGetValue(attributesToUpdate, kSecAttrAccessControl) != NULL)
        return errSecParam;
    AuthenticationUI ui = authenticationUI(query);
    CFMutableArrayRef updated = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    CFMutableArrayRef items = NULL;
    if ((status = copyItems(ui == kUIAllow, &items)) != errSecSuccess) {
        CFRelease(updated);
        return status;
    }
    if (matchesByKey(query))
        fetchKeys(items);
    status = errSecItemNotFound;
    for (CFIndex i = 0, count = CFArrayGetCount(items); i < count; i++) {
        CFDictionaryRef item = CFArrayGetValueAtIndex(items, i);
        if (!itemMatches(item, query))
            continue;
        /* Changing a protected item needs the user, as reading it does
           (keychaind asks for it); another application's item is not
           changed. */
        CFTypeRef allowed = CFDictionaryGetValue(item, kItemAllowedKey);
        if (allowed != NULL && !CFEqual(allowed, kCFBooleanTrue)) {
            if (ui == kUISkip)
                continue;
            status = errSecAuthFailed;
            break;
        }
        CFMutableDictionaryRef changed = CFDictionaryCreateMutableCopy(NULL, 0, item);
        UpdateContext u = { changed };
        CFDictionaryApplyFunction(attributesToUpdate, applyUpdate, &u);
        CFDateRef now = CFDateCreate(NULL, CFAbsoluteTimeGetCurrent());
        CFDictionarySetValue(changed, kSecAttrModificationDate, now);
        CFRelease(now);
        /* Its secret goes only when it changes: the kept one stays. */
        if (CFDictionaryGetValue(attributesToUpdate, kSecValueData) == NULL)
            CFDictionaryRemoveValue(changed, kItemDataKey);
        status = withUser("update", CFDictionaryGetValue(item, kItemIDKey), changed, ui, operationPrompt(query), NULL, NULL);
        if ((status == errSecAuthFailed || status == errSecInteractionRequired) && ui == kUISkip) {
            CFRelease(changed);
            status = errSecItemNotFound;
            continue;
        }
        CFArrayAppendValue(updated, changed);
        CFRelease(changed);
        if (status != errSecSuccess)
            break;
    }
    for (CFIndex i = 0, n = CFArrayGetCount(updated); status == errSecSuccess && i < n; i++)
        notify(kSecUpdateEvent, CFArrayGetValueAtIndex(updated, i));
    CFRelease(updated);
    CFRelease(items);
    return status;
}

OSStatus SecItemDelete(CFDictionaryRef query) {
    if (query == NULL)
        return errSecParam;
    OSStatus checked = checkQuery(query);
    if (checked != errSecSuccess)
        return checked;
    if (!queryIncludesStore(query, &checked))
        return checked != errSecSuccess ? checked : errSecItemNotFound;
    AuthenticationUI ui = authenticationUI(query);
    CFMutableArrayRef items = NULL;
    OSStatus status = copyItems(ui == kUIAllow, &items);
    if (status != errSecSuccess)
        return status;
    if (matchesByKey(query))
        fetchKeys(items);
    status = errSecItemNotFound;
    CFMutableArrayRef deleted = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    /* This application's: another's stay, and are the answer only when
       there was nothing else to delete. */
    for (CFIndex i = CFArrayGetCount(items) - 1; i >= 0; i--) {
        CFDictionaryRef item = CFArrayGetValueAtIndex(items, i);
        if (!itemMatches(item, query))
            continue;
        OSStatus one = ask("delete", CFDictionaryGetValue(item, kItemIDKey), NULL, false, NULL, NULL);
        if (one == errSecSuccess)
            CFArrayAppendValue(deleted, item);
        if (one == errSecSuccess || status != errSecSuccess)
            status = one;
    }
    for (CFIndex i = 0, n = CFArrayGetCount(deleted); status == errSecSuccess && i < n; i++)
        notify(kSecDeleteEvent, CFArrayGetValueAtIndex(deleted, i));
    CFRelease(deleted);
    CFRelease(items);
    return status;
}

/* ---- The older calls ---- */

static CFStringRef keyForTag(SecKeychainAttrType tag) {
    char name[5] = { (char)(tag >> 24), (char)(tag >> 16), (char)(tag >> 8), (char)tag, 0 };
    return CFStringCreateWithCString(NULL, name, kCFStringEncodingMacRoman);
}

static CFStringRef classForItemClass(SecItemClass itemClass) {
    if (itemClass == kSecGenericPasswordItemClass) return kSecClassGenericPassword;
    if (itemClass == kSecInternetPasswordItemClass) return kSecClassInternetPassword;
    if (itemClass == kSecCertificateItemClass) return kSecClassCertificate;
    return NULL;
}

static SecItemClass itemClassOf(CFDictionaryRef item) {
    CFTypeRef cls = CFDictionaryGetValue(item, kItemClassKey);
    if (cls != NULL && CFEqual(cls, kSecClassCertificate))
        return kSecCertificateItemClass;
    return (cls != NULL && CFEqual(cls, kSecClassInternetPassword)) ? kSecInternetPasswordItemClass : kSecGenericPasswordItemClass;
}

/* An attribute's value as bytes (strings in UTF-8, numbers as 32 bits). */
static void *bytesOf(CFTypeRef value, UInt32 *length) {
    *length = 0;
    if (value == NULL)
        return NULL;
    if (CFGetTypeID(value) == CFStringGetTypeID()) {
        CFIndex max = CFStringGetMaximumSizeForEncoding(CFStringGetLength(value), kCFStringEncodingUTF8) + 1;
        char *buffer = malloc((size_t)max);
        CFStringGetCString(value, buffer, max, kCFStringEncodingUTF8);
        *length = (UInt32)strlen(buffer);
        return buffer;
    }
    if (CFGetTypeID(value) == CFDataGetTypeID()) {
        *length = (UInt32)CFDataGetLength(value);
        void *buffer = malloc(*length ? *length : 1);
        memcpy(buffer, CFDataGetBytePtr(value), *length);
        return buffer;
    }
    if (CFGetTypeID(value) == CFNumberGetTypeID()) {
        SInt32 *n = malloc(sizeof(SInt32));
        CFNumberGetValue(value, kCFNumberSInt32Type, n);
        *length = sizeof(SInt32);
        return n;
    }
    return NULL;
}

/* An item reference of the older calls, or NULL when it is not one of
   this store's password items (a certificate or a key, which the searches
   also give, is not read or changed through them). */
static struct __SecKeychainItem *passwordItemOf(SecKeychainItemRef itemRef) {
    if (itemRef == NULL || CFGetTypeID(itemRef) != SecKeychainItemGetTypeID())
        return NULL;
    return (struct __SecKeychainItem *)itemRef;
}

struct __SecKeychainSearch {
    CFRuntimeBase base;
    CFArrayRef results;
    CFIndex next;
};

static void searchFinalize(CFTypeRef cf) {
    struct __SecKeychainSearch *s = (struct __SecKeychainSearch *)cf;
    if (s->results != NULL) CFRelease(s->results);
}

SEC_TYPE(SecKeychainSearch, "SecKeychainSearch", searchFinalize)

static CFMutableDictionaryRef queryFromAttributes(SecItemClass itemClass, const SecKeychainAttributeList *attrList) {
    CFMutableDictionaryRef query = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFStringRef cls = classForItemClass(itemClass);
    if (cls != NULL)
        CFDictionarySetValue(query, kSecClass, cls);
    for (UInt32 i = 0; attrList != NULL && i < attrList->count; i++) {
        SecKeychainAttribute *a = &attrList->attr[i];
        CFStringRef key = keyForTag(a->tag);
        CFTypeRef value;
        if (a->tag == kSecPortItemAttr && a->length == 4) {
            SInt32 port;
            memcpy(&port, a->data, 4);
            value = CFNumberCreate(NULL, kCFNumberSInt32Type, &port);
        } else
            value = CFStringCreateWithBytes(NULL, a->data, a->length, kCFStringEncodingUTF8, false);
        if (value != NULL) {
            CFDictionarySetValue(query, key, value);
            CFRelease(value);
        }
        CFRelease(key);
    }
    CFDictionarySetValue(query, kSecMatchLimit, kSecMatchLimitAll);
    CFDictionarySetValue(query, kSecReturnRef, kCFBooleanTrue);
    return query;
}

OSStatus SecKeychainSearchCreateFromAttributes(CFTypeRef keychainOrArray, SecItemClass itemClass,
                                               const SecKeychainAttributeList *attrList, SecKeychainSearchRef *searchRef) {
    if (searchRef == NULL)
        return errSecParam;
    Boolean bad;
    Boolean store = includesStore(keychainOrArray, &bad);
    if (bad)
        return errSecParam;
    CFMutableDictionaryRef query = queryFromAttributes(itemClass, attrList);
    CFTypeRef results = NULL;
    OSStatus status = store ? SecItemCopyMatching(query, &results) : errSecItemNotFound;
    CFRelease(query);
    if (status != errSecSuccess && status != errSecItemNotFound)
        return status;
    struct __SecKeychainSearch *s = _SecCreateInstance(SecKeychainSearchGetTypeID(), sizeof(struct __SecKeychainSearch));
    s->results = results != NULL ? results : CFArrayCreate(NULL, NULL, 0, &kCFTypeArrayCallBacks);
    *searchRef = s;
    return errSecSuccess;
}

OSStatus SecKeychainSearchCopyNext(SecKeychainSearchRef searchRef, SecKeychainItemRef *itemRef) {
    struct __SecKeychainSearch *s = (struct __SecKeychainSearch *)searchRef;
    if (s == NULL || itemRef == NULL)
        return errSecParam;
    if (s->next >= CFArrayGetCount(s->results))
        return errSecItemNotFound;
    *itemRef = (SecKeychainItemRef)CFRetain(CFArrayGetValueAtIndex(s->results, s->next++));
    return errSecSuccess;
}

/* An item's secret as it is now, or only its length. */
static OSStatus copySecret(CFDictionaryRef item, UInt32 *length, void **outData) {
    CFDictionaryRef whole = NULL;
    OSStatus status = copyWholeAsking(item, kUIAllow, NULL, &whole);
    if (status != errSecSuccess)
        return status;
    CFTypeRef data = CFDictionaryGetValue(whole, kItemDataKey);
    if (outData != NULL)
        *outData = bytesOf(data, length);
    else
        *length = data != NULL ? (UInt32)CFDataGetLength(data) : 0;
    CFRelease(whole);
    return errSecSuccess;
}

/* Fills the tags the caller asked for, and the data. */
OSStatus SecKeychainItemCopyContent(SecKeychainItemRef itemRef, SecItemClass *itemClass, SecKeychainAttributeList *attrList,
                                    UInt32 *length, void **outData) {
    struct __SecKeychainItem *i = passwordItemOf(itemRef);
    if (itemRef == NULL)
        return errSecParam;
    if (i == NULL)
        return errSecInvalidItemRef;
    if (itemClass != NULL)
        *itemClass = itemClassOf(i->item);
    for (UInt32 n = 0; attrList != NULL && n < attrList->count; n++) {
        CFStringRef key = keyForTag(attrList->attr[n].tag);
        attrList->attr[n].data = bytesOf(CFDictionaryGetValue(i->item, key), &attrList->attr[n].length);
        CFRelease(key);
    }
    if (outData != NULL || length != NULL)
        return copySecret(i->item, length, outData);
    return errSecSuccess;
}

OSStatus SecKeychainItemFreeContent(SecKeychainAttributeList *attrList, void *data) {
    for (UInt32 n = 0; attrList != NULL && n < attrList->count; n++) {
        free(attrList->attr[n].data);
        attrList->attr[n].data = NULL;
    }
    free(data);
    return errSecSuccess;
}

OSStatus SecKeychainItemCopyAttributesAndData(SecKeychainItemRef itemRef, SecKeychainAttributeInfo *info, SecItemClass *itemClass,
                                              SecKeychainAttributeList **attrList, UInt32 *length, void **outData) {
    struct __SecKeychainItem *i = passwordItemOf(itemRef);
    if (itemRef == NULL)
        return errSecParam;
    if (i == NULL)
        return errSecInvalidItemRef;
    if (itemClass != NULL)
        *itemClass = itemClassOf(i->item);
    if (attrList != NULL) {
        SecKeychainAttributeList *list = calloc(1, sizeof(SecKeychainAttributeList));
        UInt32 count = info != NULL ? info->count : 0;
        list->count = count;
        list->attr = count ? calloc(count, sizeof(SecKeychainAttribute)) : NULL;
        for (UInt32 n = 0; n < count; n++) {
            CFStringRef key = keyForTag(info->tag[n]);
            list->attr[n].tag = info->tag[n];
            list->attr[n].data = bytesOf(CFDictionaryGetValue(i->item, key), &list->attr[n].length);
            CFRelease(key);
        }
        *attrList = list;
    }
    if (outData != NULL)
        return copySecret(i->item, length, outData);
    return errSecSuccess;
}

OSStatus SecKeychainItemFreeAttributesAndData(SecKeychainAttributeList *attrList, void *data) {
    if (attrList != NULL) {
        SecKeychainItemFreeContent(attrList, NULL);
        free(attrList->attr);
        free(attrList);
    }
    free(data);
    return errSecSuccess;
}

static CFDictionaryRef identityQuery(CFDictionaryRef item) {
    const void *keys[] = { kSecClass, kSecValueRef };
    SecKeychainItemRef ref = createItemRef(item);
    const void *values[] = { CFDictionaryGetValue(item, kItemClassKey), ref };
    CFDictionaryRef query = CFDictionaryCreate(NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFRelease(ref);
    return query;
}

OSStatus SecKeychainItemModifyAttributesAndData(SecKeychainItemRef itemRef, const SecKeychainAttributeList *attrList,
                                                UInt32 length, const void *data) {
    struct __SecKeychainItem *i = passwordItemOf(itemRef);
    if (itemRef == NULL)
        return errSecParam;
    if (i == NULL)
        return errSecInvalidItemRef;
    CFMutableDictionaryRef update = queryFromAttributes(0, attrList);
    CFDictionaryRemoveValue(update, kSecMatchLimit);
    CFDictionaryRemoveValue(update, kSecReturnRef);
    if (data != NULL) {
        CFDataRef bytes = CFDataCreate(NULL, data, length);
        CFDictionarySetValue(update, kSecValueData, bytes);
        CFRelease(bytes);
    }
    CFDictionaryRef query = identityQuery(i->item);
    OSStatus status = SecItemUpdate(query, update);
    CFRelease(query);
    CFRelease(update);
    return status;
}

OSStatus SecKeychainItemDelete(SecKeychainItemRef itemRef) {
    struct __SecKeychainItem *i = passwordItemOf(itemRef);
    if (itemRef == NULL)
        return errSecParam;
    /* A certificate or a key: its own item (by kSecValueRef). */
    if (i == NULL && (CFGetTypeID(itemRef) == SecCertificateGetTypeID() || CFGetTypeID(itemRef) == SecKeyGetTypeID())) {
        const void *keys[] = { kSecClass, kSecValueRef };
        const void *values[] = { CFGetTypeID(itemRef) == SecKeyGetTypeID() ? kSecClassKey : kSecClassCertificate, itemRef };
        CFDictionaryRef query = CFDictionaryCreate(NULL, keys, values, 2, &kCFTypeDictionaryKeyCallBacks,
                                                   &kCFTypeDictionaryValueCallBacks);
        OSStatus status = SecItemDelete(query);
        CFRelease(query);
        return status;
    }
    if (i == NULL)
        return errSecInvalidItemRef;
    CFDictionaryRef query = identityQuery(i->item);
    OSStatus status = SecItemDelete(query);
    CFRelease(query);
    return status;
}

/* SecKeychainItemModifyContent (group cr/cyberduck-skim-swift, 19 Dec
   2026; Cyberduck imports it): as documented in the tree's APSL 2.0
   Security (OSX/libsecurity_keychain/lib/SecKeychainItem.h), the item's
   attributes in attrList and its data (when data is not NULL) are
   changed, as SecKeychainItemModifyAttributesAndData does. */
OSStatus SecKeychainItemModifyContent(SecKeychainItemRef itemRef, const SecKeychainAttributeList *attrList, UInt32 length,
                                      const void *data) {
    return SecKeychainItemModifyAttributesAndData(itemRef, attrList, length, data);
}

/* ---- Importing into and exporting from a keychain ---- */

/*
 * SecKeychainItemImport and SecKeychainItemExport (group
 * cr/cyberduck-skim-swift, 19 Dec 2026; Cyberduck imports them), as the
 * tree's APSL 2.0 Security documents them
 * (keychain/headers/SecImportExport.h), on SecItemImport, SecPKCS12Import
 * and SecItemExport (Crypto.c): the items are given back (certificates,
 * keys, and from PKCS #12 identities), and when importKeychain is given
 * each is kept there (an identity as its certificate and its private
 * key). kSecKeyImportOnlyOne refuses more than one private key with
 * errSecMultiplePrivKeys; a key to be kept (CSSM_KEYATTR_PERMANENT)
 * without a keychain is errSecInvalidKeychain. An item already in the
 * keychain is errSecDuplicateItem, and nothing after it is kept. The
 * import is not undone on a failure: the items kept before it stay.
 */
static Boolean isPKCS12(SecExternalFormat *inputFormat, CFStringRef fileNameOrExtension) {
    if (inputFormat != NULL && *inputFormat == kSecFormatPKCS12)
        return true;
    if (fileNameOrExtension == NULL || (inputFormat != NULL && *inputFormat != kSecFormatUnknown))
        return false;
    return CFStringHasSuffix(fileNameOrExtension, CFSTR("p12")) || CFStringHasSuffix(fileNameOrExtension, CFSTR("pfx")) ||
           CFStringHasSuffix(fileNameOrExtension, CFSTR("P12")) || CFStringHasSuffix(fileNameOrExtension, CFSTR("PFX"));
}

static OSStatus keepItem(CFTypeRef value, CFTypeRef keychain) {
    CFMutableDictionaryRef attributes = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks,
                                                                  &kCFTypeDictionaryValueCallBacks);
    OSStatus status;
    if (CFGetTypeID(value) == SecIdentityGetTypeID()) {
        SecCertificateRef certificate = NULL;
        SecKeyRef key = NULL;
        status = SecIdentityCopyCertificate((SecIdentityRef)value, &certificate);
        if (status == errSecSuccess)
            status = SecIdentityCopyPrivateKey((SecIdentityRef)value, &key);
        if (status == errSecSuccess)
            status = keepItem(certificate, keychain);
        if (status == errSecSuccess)
            status = keepItem(key, keychain);
        if (certificate != NULL) CFRelease(certificate);
        if (key != NULL) CFRelease(key);
        CFRelease(attributes);
        return status;
    }
    if (CFGetTypeID(value) == SecCertificateGetTypeID())
        CFDictionarySetValue(attributes, kSecClass, kSecClassCertificate);
    else if (CFGetTypeID(value) == SecKeyGetTypeID())
        CFDictionarySetValue(attributes, kSecClass, kSecClassKey);
    else {
        CFRelease(attributes);
        return errSecUnsupportedFormat;
    }
    CFDictionarySetValue(attributes, kSecValueRef, value);
    CFDictionarySetValue(attributes, kSecUseKeychain, keychain);
    status = SecItemAdd(attributes, NULL);
    CFRelease(attributes);
    return status;
}

static Boolean isPrivateKey(CFTypeRef value) {
    if (CFGetTypeID(value) == SecIdentityGetTypeID())
        return true;
    if (CFGetTypeID(value) != SecKeyGetTypeID())
        return false;
    CFDictionaryRef attributes = SecKeyCopyAttributes((SecKeyRef)value);
    Boolean isPrivate = attributes != NULL &&
                        CFEqual(CFDictionaryGetValue(attributes, kSecAttrKeyClass), kSecAttrKeyClassPrivate);
    if (attributes != NULL)
        CFRelease(attributes);
    return isPrivate;
}

OSStatus SecKeychainItemImport(CFDataRef importedData, CFStringRef fileNameOrExtension, SecExternalFormat *inputFormat,
                               SecExternalItemType *itemType, SecItemImportExportFlags flags,
                               const SecKeyImportExportParameters *keyParams, SecKeychainRef importKeychain,
                               CFArrayRef *outItems) {
    CFArrayRef items = NULL;
    OSStatus status;
    (void)flags;        /* PEM is found by looking at the data, as documented */

    if (outItems != NULL)
        *outItems = NULL;
    if (importedData == NULL || CFGetTypeID(importedData) != CFDataGetTypeID())
        return errSecParam;
    if (importKeychain != NULL && CFGetTypeID(importKeychain) != SecKeychainGetTypeID())
        return errSecParam;
    if (isPKCS12(inputFormat, fileNameOrExtension)) {
        CFTypeRef passphrase = keyParams != NULL ? keyParams->passphrase : NULL;
        if (passphrase == NULL)
            /* Asking the user for it (kSecKeySecurePassphrase) needs a
               secure passphrase panel, which Minkar does not have. */
            return errSecPassphraseRequired;
        const void *keys[] = { kSecImportExportPassphrase };
        CFDictionaryRef options = CFDictionaryCreate(NULL, keys, &passphrase, 1, &kCFTypeDictionaryKeyCallBacks,
                                                     &kCFTypeDictionaryValueCallBacks);
        CFArrayRef found = NULL;
        status = SecPKCS12Import(importedData, options, &found);
        CFRelease(options);
        if (status != errSecSuccess)
            return status;
        /* One identity per entry, and the certificates of its chain that
           are not its own. */
        CFMutableArrayRef all = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        for (CFIndex i = 0, n = CFArrayGetCount(found); i < n; i++) {
            CFDictionaryRef entry = CFArrayGetValueAtIndex(found, i);
            CFTypeRef identity = CFDictionaryGetValue(entry, kSecImportItemIdentity);
            CFTypeRef chain = CFDictionaryGetValue(entry, kSecImportItemCertChain);
            SecCertificateRef own = NULL;
            if (identity != NULL) {
                CFArrayAppendValue(all, identity);
                SecIdentityCopyCertificate((SecIdentityRef)identity, &own);
            }
            for (CFIndex c = 0, m = chain != NULL ? CFArrayGetCount(chain) : 0; c < m; c++) {
                CFTypeRef certificate = CFArrayGetValueAtIndex(chain, c);
                if (own == NULL || !CFEqual(own, certificate))
                    CFArrayAppendValue(all, certificate);
            }
            if (own != NULL)
                CFRelease(own);
        }
        CFRelease(found);
        items = all;
        if (inputFormat != NULL)
            *inputFormat = kSecFormatPKCS12;
        if (itemType != NULL)
            *itemType = CFArrayGetCount(items) > 1 ? kSecItemTypeAggregate : kSecItemTypeCertificate;
    } else {
        status = SecItemImport(importedData, fileNameOrExtension, inputFormat, itemType, 0, NULL, NULL, &items);
        if (status != errSecSuccess)
            return status;
    }

    CFIndex privateKeys = 0;
    for (CFIndex i = 0, n = CFArrayGetCount(items); i < n; i++)
        if (isPrivateKey(CFArrayGetValueAtIndex(items, i)))
            privateKeys++;
    status = errSecSuccess;
    if (importKeychain != NULL && keyParams != NULL && (keyParams->flags & kSecKeyImportOnlyOne) && privateKeys > 1)
        status = errSecMultiplePrivKeys;
    else if (importKeychain == NULL && keyParams != NULL && (keyParams->keyAttributes & CSSM_KEYATTR_PERMANENT) &&
             privateKeys > 0)
        status = errSecInvalidKeychain;
    for (CFIndex i = 0, n = CFArrayGetCount(items); status == errSecSuccess && importKeychain != NULL && i < n; i++)
        status = keepItem(CFArrayGetValueAtIndex(items, i), importKeychain);
    if (status == errSecSuccess && outItems != NULL)
        *outItems = CFRetain(items);
    CFRelease(items);
    return status;
}

/* The items are certificates and keys (identities and password items are
   not exported: errSecUnsupportedFormat, as SecItemExport gives), in the
   formats SecItemExport writes. */
OSStatus SecKeychainItemExport(CFTypeRef keychainItemOrArray, SecExternalFormat outputFormat, SecItemImportExportFlags flags,
                               const SecKeyImportExportParameters *keyParams, CFDataRef *exportedData) {
    (void)keyParams;    /* the formats written are not wrapped: no passphrase */
    return SecItemExport(keychainItemOrArray, outputFormat, flags, NULL, exportedData);
}

static CFStringRef stringOf(const char *bytes, UInt32 length) {
    return CFStringCreateWithBytes(NULL, (const UInt8 *)bytes, length, kCFStringEncodingUTF8, false);
}

OSStatus SecKeychainAddGenericPassword(SecKeychainRef keychain, UInt32 serviceNameLength, const char *serviceName,
                                       UInt32 accountNameLength, const char *accountName, UInt32 passwordLength,
                                       const void *passwordData, SecKeychainItemRef *itemRef) {
    Boolean bad;
    if (keychain != NULL && !includesStore(keychain, &bad))
        return bad ? errSecParam : errSecNoSuchKeychain;
    CFStringRef service = stringOf(serviceName, serviceNameLength), account = stringOf(accountName, accountNameLength);
    CFDataRef password = CFDataCreate(NULL, passwordData, passwordLength);
    const void *keys[] = { kSecClass, kSecAttrService, kSecAttrAccount, kSecValueData, kSecReturnRef };
    const void *values[] = { kSecClassGenericPassword, service, account, password, itemRef != NULL ? kCFBooleanTrue : kCFBooleanFalse };
    CFDictionaryRef attributes = CFDictionaryCreate(NULL, keys, values, 5, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFTypeRef result = NULL;
    OSStatus status = SecItemAdd(attributes, itemRef != NULL ? &result : NULL);
    if (itemRef != NULL)
        *itemRef = (SecKeychainItemRef)result;
    CFRelease(attributes); CFRelease(password); CFRelease(account); CFRelease(service);
    return status;
}

OSStatus SecKeychainFindGenericPassword(CFTypeRef keychainOrArray, UInt32 serviceNameLength, const char *serviceName,
                                        UInt32 accountNameLength, const char *accountName, UInt32 *passwordLength,
                                        void **passwordData, SecKeychainItemRef *itemRef) {
    Boolean bad;
    if (!includesStore(keychainOrArray, &bad))
        return bad ? errSecParam : errSecItemNotFound;
    CFMutableDictionaryRef query = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(query, kSecClass, kSecClassGenericPassword);
    if (serviceName != NULL) {
        CFStringRef s = stringOf(serviceName, serviceNameLength);
        CFDictionarySetValue(query, kSecAttrService, s);
        CFRelease(s);
    }
    if (accountName != NULL) {
        CFStringRef a = stringOf(accountName, accountNameLength);
        CFDictionarySetValue(query, kSecAttrAccount, a);
        CFRelease(a);
    }
    CFDictionarySetValue(query, kSecReturnRef, kCFBooleanTrue);
    CFTypeRef ref = NULL;
    OSStatus status = SecItemCopyMatching(query, &ref);
    CFRelease(query);
    if (status != errSecSuccess)
        return status;
    if (passwordData != NULL || passwordLength != NULL) {
        status = SecKeychainItemCopyContent((SecKeychainItemRef)ref, NULL, NULL, passwordLength, passwordData);
        if (status != errSecSuccess) {
            CFRelease(ref);
            return status;
        }
    }
    if (itemRef != NULL)
        *itemRef = (SecKeychainItemRef)ref;
    else
        CFRelease(ref);
    return errSecSuccess;
}

/* An Internet password's identifying attributes as a query or an item: the
   strings given, the port when not 0, the protocol and the authentication
   type (four-character codes) when not 0, which the older calls use for
   "any". */
static CFMutableDictionaryRef internetAttributes(UInt32 serverNameLength, const char *serverName,
                                                 UInt32 securityDomainLength, const char *securityDomain,
                                                 UInt32 accountNameLength, const char *accountName,
                                                 UInt32 pathLength, const char *path, UInt16 port,
                                                 SecProtocolType protocol, SecAuthenticationType authenticationType) {
    CFMutableDictionaryRef d = CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDictionarySetValue(d, kSecClass, kSecClassInternetPassword);
    struct { CFStringRef key; const char *bytes; UInt32 length; } strings[] = {
        { kSecAttrServer, serverName, serverNameLength },
        { kSecAttrSecurityDomain, securityDomain, securityDomainLength },
        { kSecAttrAccount, accountName, accountNameLength },
        { kSecAttrPath, path, pathLength },
    };
    for (size_t i = 0; i < sizeof strings / sizeof strings[0]; i++) {
        if (strings[i].bytes == NULL)
            continue;
        CFStringRef s = stringOf(strings[i].bytes, strings[i].length);
        if (s != NULL) {
            CFDictionarySetValue(d, strings[i].key, s);
            CFRelease(s);
        }
    }
    if (port != 0) {
        SInt32 p = port;
        CFNumberRef n = CFNumberCreate(NULL, kCFNumberSInt32Type, &p);
        CFDictionarySetValue(d, kSecAttrPort, n);
        CFRelease(n);
    }
    if (protocol != 0) {
        CFStringRef s = keyForTag((SecKeychainAttrType)protocol);
        CFDictionarySetValue(d, kSecAttrProtocol, s);
        CFRelease(s);
    }
    if (authenticationType != 0) {
        /* Its characters are in memory order (see SecKeychain.h). */
        CFStringRef s = keyForTag((SecKeychainAttrType)SEC_AUTH_TYPE_(authenticationType));
        CFDictionarySetValue(d, kSecAttrAuthenticationType, s);
        CFRelease(s);
    }
    return d;
}

OSStatus SecKeychainAddInternetPassword(SecKeychainRef keychain, UInt32 serverNameLength, const char *serverName,
                                        UInt32 securityDomainLength, const char *securityDomain,
                                        UInt32 accountNameLength, const char *accountName, UInt32 pathLength,
                                        const char *path, UInt16 port, SecProtocolType protocol,
                                        SecAuthenticationType authenticationType, UInt32 passwordLength,
                                        const void *passwordData, SecKeychainItemRef *itemRef) {
    Boolean bad;
    if (keychain != NULL && !includesStore(keychain, &bad))
        return bad ? errSecParam : errSecNoSuchKeychain;
    if (serverName == NULL && accountName == NULL)
        return errSecParam;
    CFMutableDictionaryRef attributes = internetAttributes(serverNameLength, serverName, securityDomainLength,
        securityDomain, accountNameLength, accountName, pathLength, path, port, protocol, authenticationType);
    CFDataRef password = CFDataCreate(NULL, passwordData, passwordLength);
    CFDictionarySetValue(attributes, kSecValueData, password);
    CFDictionarySetValue(attributes, kSecReturnRef, itemRef != NULL ? kCFBooleanTrue : kCFBooleanFalse);
    CFTypeRef result = NULL;
    OSStatus status = SecItemAdd(attributes, itemRef != NULL ? &result : NULL);
    if (itemRef != NULL)
        *itemRef = (SecKeychainItemRef)result;
    CFRelease(password); CFRelease(attributes);
    return status;
}

OSStatus SecKeychainFindInternetPassword(CFTypeRef keychainOrArray, UInt32 serverNameLength, const char *serverName,
                                         UInt32 securityDomainLength, const char *securityDomain,
                                         UInt32 accountNameLength, const char *accountName, UInt32 pathLength,
                                         const char *path, UInt16 port, SecProtocolType protocol,
                                         SecAuthenticationType authenticationType, UInt32 *passwordLength,
                                         void **passwordData, SecKeychainItemRef *itemRef) {
    Boolean bad;
    if (!includesStore(keychainOrArray, &bad))
        return bad ? errSecParam : errSecItemNotFound;
    CFMutableDictionaryRef query = internetAttributes(serverNameLength, serverName, securityDomainLength,
        securityDomain, accountNameLength, accountName, pathLength, path, port, protocol, authenticationType);
    CFDictionarySetValue(query, kSecReturnRef, kCFBooleanTrue);
    CFTypeRef ref = NULL;
    OSStatus status = SecItemCopyMatching(query, &ref);
    CFRelease(query);
    if (status != errSecSuccess)
        return status;
    if (passwordData != NULL || passwordLength != NULL) {
        status = SecKeychainItemCopyContent((SecKeychainItemRef)ref, NULL, NULL, passwordLength, passwordData);
        if (status != errSecSuccess) {
            CFRelease(ref);
            return status;
        }
    }
    if (itemRef != NULL)
        *itemRef = (SecKeychainItemRef)ref;
    else
        CFRelease(ref);
    return errSecSuccess;
}
