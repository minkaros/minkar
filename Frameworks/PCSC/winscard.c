/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The PC/SC resource manager, in the calling process. Minkar has no
 * smart card reader driver yet (no CCID driver, no reader daemon), so the
 * resource manager knows no reader: a context is real (made, checked,
 * cancelled and released as the documentation describes), listing the
 * readers gives SCARD_E_NO_READERS_AVAILABLE, connecting to a reader
 * gives SCARD_E_UNKNOWN_READER, and since no card can be connected no
 * card handle is valid (SCARD_E_INVALID_HANDLE). Nothing succeeds that
 * would need a reader.
 *
 * Behaviour from pcsc-lite's API documentation (each function's page:
 * its parameters and the results it lists) and Microsoft's WinSCard
 * documentation (SCardGetStatusChange's reader states). See _PROVENANCE.
 */

#include <PCSC/winscard.h>
#include <errno.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>

const SCARD_IO_REQUEST g_rgSCardT0Pci = { SCARD_PROTOCOL_T0, sizeof(SCARD_IO_REQUEST) };
const SCARD_IO_REQUEST g_rgSCardT1Pci = { SCARD_PROTOCOL_T1, sizeof(SCARD_IO_REQUEST) };
const SCARD_IO_REQUEST g_rgSCardRawPci = { SCARD_PROTOCOL_RAW, sizeof(SCARD_IO_REQUEST) };

/* The pseudo-reader whose state changes when readers come or go. */
static const char kPnPNotification[] = "\\\\?PnP?\\Notification";
/* The only reader group. */
static const char kDefaultGroup[] = "SCard$DefaultReaders";

/* ---- Contexts ---- */

struct context {
	struct context *next;
	SCARDCONTEXT id;
	unsigned cancels;	/* SCardCancel calls, so a waiter sees one */
	int released;
	unsigned waiters;
};

static pthread_mutex_t sLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t sChanged = PTHREAD_COND_INITIALIZER;
static struct context *sContexts;

/* Under sLock. */
static struct context *
findContext(SCARDCONTEXT id)
{
	struct context *c;

	for (c = sContexts; c != NULL; c = c->next)
		if (c->id == id && !c->released)
			return c;
	return NULL;
}

/* Under sLock: a context that is gone once nobody waits on it. */
static void
dropReleased(void)
{
	struct context **p = &sContexts;

	while (*p != NULL) {
		struct context *c = *p;
		if (c->released && c->waiters == 0) {
			*p = c->next;
			free(c);
		} else
			p = &c->next;
	}
}

LONG
SCardEstablishContext(DWORD dwScope, LPCVOID pvReserved1, LPCVOID pvReserved2,
    LPSCARDCONTEXT phContext)
{
	struct context *c;

	(void)pvReserved1;
	(void)pvReserved2;
	if (phContext == NULL)
		return SCARD_E_INVALID_PARAMETER;
	*phContext = 0;
	if (dwScope != SCARD_SCOPE_USER && dwScope != SCARD_SCOPE_TERMINAL &&
	    dwScope != SCARD_SCOPE_SYSTEM)
		return SCARD_E_INVALID_VALUE;
	if ((c = calloc(1, sizeof(*c))) == NULL)
		return SCARD_E_NO_MEMORY;
	pthread_mutex_lock(&sLock);
	/* A value that is neither 0 nor a context still in use. */
	do {
		c->id = (SCARDCONTEXT)(arc4random() & 0x7fffffff);
	} while (c->id == 0 || findContext(c->id) != NULL);
	c->next = sContexts;
	sContexts = c;
	*phContext = c->id;
	pthread_mutex_unlock(&sLock);
	return SCARD_S_SUCCESS;
}

LONG
SCardReleaseContext(SCARDCONTEXT hContext)
{
	struct context *c;

	pthread_mutex_lock(&sLock);
	if ((c = findContext(hContext)) == NULL) {
		pthread_mutex_unlock(&sLock);
		return SCARD_E_INVALID_HANDLE;
	}
	/* A wait on it ends, cancelled. */
	c->released = 1;
	pthread_cond_broadcast(&sChanged);
	dropReleased();
	pthread_mutex_unlock(&sLock);
	return SCARD_S_SUCCESS;
}

LONG
SCardIsValidContext(SCARDCONTEXT hContext)
{
	LONG rv;

	pthread_mutex_lock(&sLock);
	rv = findContext(hContext) != NULL ? SCARD_S_SUCCESS : SCARD_E_INVALID_HANDLE;
	pthread_mutex_unlock(&sLock);
	return rv;
}

static int
validContext(SCARDCONTEXT hContext)
{
	return SCardIsValidContext(hContext) == SCARD_S_SUCCESS;
}

LONG
SCardCancel(SCARDCONTEXT hContext)
{
	struct context *c;

	pthread_mutex_lock(&sLock);
	if ((c = findContext(hContext)) == NULL) {
		pthread_mutex_unlock(&sLock);
		return SCARD_E_INVALID_HANDLE;
	}
	c->cancels++;
	pthread_cond_broadcast(&sChanged);
	pthread_mutex_unlock(&sLock);
	return SCARD_S_SUCCESS;
}

/* ---- Readers and groups ---- */

LONG
SCardListReaders(SCARDCONTEXT hContext, LPCSTR mszGroups, LPSTR mszReaders,
    LPDWORD pcchReaders)
{
	(void)mszGroups;
	(void)mszReaders;
	if (pcchReaders == NULL)
		return SCARD_E_INVALID_PARAMETER;
	if (!validContext(hContext))
		return SCARD_E_INVALID_HANDLE;
	/* No reader in any group. */
	return SCARD_E_NO_READERS_AVAILABLE;
}

/*
 * A multi-string (each string ends with a NUL, the list with another)
 * into the caller's buffer, a buffer allocated for it (SCARD_AUTOALLOCATE),
 * or only its length (no buffer).
 */
static LONG
giveMultiString(const char *list, DWORD length, LPSTR out, LPDWORD pcch)
{
	if (out == NULL) {
		*pcch = length;
		return SCARD_S_SUCCESS;
	}
	if (*pcch == SCARD_AUTOALLOCATE) {
		char *buffer = malloc(length);
		if (buffer == NULL)
			return SCARD_E_NO_MEMORY;
		memcpy(buffer, list, length);
		*(char **)(void *)out = buffer;
		*pcch = length;
		return SCARD_S_SUCCESS;
	}
	if (*pcch < length) {
		*pcch = length;
		return SCARD_E_INSUFFICIENT_BUFFER;
	}
	memcpy(out, list, length);
	*pcch = length;
	return SCARD_S_SUCCESS;
}

LONG
SCardListReaderGroups(SCARDCONTEXT hContext, LPSTR mszGroups, LPDWORD pcchGroups)
{
	char list[sizeof(kDefaultGroup) + 1];

	if (pcchGroups == NULL)
		return SCARD_E_INVALID_PARAMETER;
	if (!validContext(hContext))
		return SCARD_E_INVALID_HANDLE;
	memcpy(list, kDefaultGroup, sizeof(kDefaultGroup));
	list[sizeof(kDefaultGroup)] = '\0';
	return giveMultiString(list, (DWORD)sizeof(list), mszGroups, pcchGroups);
}

LONG
SCardFreeMemory(SCARDCONTEXT hContext, LPCVOID pvMem)
{
	if (!validContext(hContext))
		return SCARD_E_INVALID_HANDLE;
	free((void *)(uintptr_t)pvMem);
	return SCARD_S_SUCCESS;
}

/*
 * Waits for a reader's state to differ from what the caller knows. With
 * no reader, only an unknown reader name is a change: its state is
 * SCARD_STATE_UNKNOWN, with SCARD_STATE_CHANGED and SCARD_STATE_IGNORE,
 * unless the caller already knew it so or ignores it. The pseudo-reader
 * of reader arrivals never changes, as no reader comes. Otherwise it waits
 * until the timeout (SCARD_E_TIMEOUT), SCardCancel (SCARD_E_CANCELLED) or
 * the context's release (SCARD_E_CANCELLED).
 */
LONG
SCardGetStatusChange(SCARDCONTEXT hContext, DWORD dwTimeout,
    SCARD_READERSTATE *rgReaderStates, DWORD cReaders)
{
	struct context *c;
	struct timespec until;
	unsigned cancels;
	int changed = 0;
	LONG rv = SCARD_S_SUCCESS;

	if (cReaders > 0 && rgReaderStates == NULL)
		return SCARD_E_INVALID_PARAMETER;
	if (!validContext(hContext))
		return SCARD_E_INVALID_HANDLE;
	for (DWORD i = 0; i < cReaders; i++) {
		SCARD_READERSTATE *r = &rgReaderStates[i];
		DWORD known = r->dwCurrentState & ~SCARD_STATE_CHANGED;

		if (r->szReader == NULL)
			return SCARD_E_INVALID_VALUE;
		if (strcmp(r->szReader, kPnPNotification) == 0) {
			r->dwEventState = known;
			continue;
		}
		if (known & SCARD_STATE_IGNORE) {
			r->dwEventState = known;
			continue;
		}
		r->dwEventState = SCARD_STATE_UNKNOWN | SCARD_STATE_IGNORE;
		r->cbAtr = 0;
		if (!(known & SCARD_STATE_UNKNOWN)) {
			r->dwEventState |= SCARD_STATE_CHANGED;
			changed = 1;
		}
	}
	if (changed || cReaders == 0)
		return SCARD_S_SUCCESS;

	if (dwTimeout != INFINITE) {
		struct timeval now;
		gettimeofday(&now, NULL);
		until.tv_sec = now.tv_sec + dwTimeout / 1000;
		until.tv_nsec = (long)now.tv_usec * 1000 + (long)(dwTimeout % 1000) * 1000000;
		if (until.tv_nsec >= 1000000000) {
			until.tv_sec++;
			until.tv_nsec -= 1000000000;
		}
	}
	pthread_mutex_lock(&sLock);
	if ((c = findContext(hContext)) == NULL) {
		pthread_mutex_unlock(&sLock);
		return SCARD_E_INVALID_HANDLE;
	}
	c->waiters++;
	cancels = c->cancels;
	for (;;) {
		if (c->released || c->cancels != cancels) {
			rv = SCARD_E_CANCELLED;
			break;
		}
		if (dwTimeout == INFINITE)
			pthread_cond_wait(&sChanged, &sLock);
		else if (pthread_cond_timedwait(&sChanged, &sLock, &until) == ETIMEDOUT) {
			rv = SCARD_E_TIMEOUT;
			break;
		}
	}
	c->waiters--;
	dropReleased();
	pthread_mutex_unlock(&sLock);
	return rv;
}

/* ---- Cards ---- */

LONG
SCardConnect(SCARDCONTEXT hContext, LPCSTR szReader, DWORD dwShareMode,
    DWORD dwPreferredProtocols, LPSCARDHANDLE phCard, LPDWORD pdwActiveProtocol)
{
	(void)dwPreferredProtocols;
	if (phCard != NULL)
		*phCard = 0;
	if (szReader == NULL || phCard == NULL || pdwActiveProtocol == NULL)
		return SCARD_E_INVALID_PARAMETER;
	if (!validContext(hContext))
		return SCARD_E_INVALID_HANDLE;
	if (dwShareMode != SCARD_SHARE_EXCLUSIVE && dwShareMode != SCARD_SHARE_SHARED &&
	    dwShareMode != SCARD_SHARE_DIRECT)
		return SCARD_E_INVALID_VALUE;
	/* No reader has this name. */
	return SCARD_E_UNKNOWN_READER;
}

/*
 * No card can be connected, so no card handle is valid. Pointers the
 * documentation says are required are checked first, as for a handle
 * that is.
 */
LONG
SCardReconnect(SCARDHANDLE hCard, DWORD dwShareMode, DWORD dwPreferredProtocols,
    DWORD dwInitialization, LPDWORD pdwActiveProtocol)
{
	(void)hCard;
	(void)dwShareMode;
	(void)dwPreferredProtocols;
	(void)dwInitialization;
	if (pdwActiveProtocol == NULL)
		return SCARD_E_INVALID_PARAMETER;
	return SCARD_E_INVALID_HANDLE;
}

LONG
SCardDisconnect(SCARDHANDLE hCard, DWORD dwDisposition)
{
	(void)hCard;
	(void)dwDisposition;
	return SCARD_E_INVALID_HANDLE;
}

LONG
SCardBeginTransaction(SCARDHANDLE hCard)
{
	(void)hCard;
	return SCARD_E_INVALID_HANDLE;
}

LONG
SCardEndTransaction(SCARDHANDLE hCard, DWORD dwDisposition)
{
	(void)hCard;
	(void)dwDisposition;
	return SCARD_E_INVALID_HANDLE;
}

LONG
SCardStatus(SCARDHANDLE hCard, LPSTR szReaderName, LPDWORD pcchReaderLen,
    LPDWORD pdwState, LPDWORD pdwProtocol, LPBYTE pbAtr, LPDWORD pcbAtrLen)
{
	(void)hCard;
	(void)szReaderName;
	(void)pcchReaderLen;
	(void)pdwState;
	(void)pdwProtocol;
	(void)pbAtr;
	(void)pcbAtrLen;
	return SCARD_E_INVALID_HANDLE;
}

LONG
SCardTransmit(SCARDHANDLE hCard, const SCARD_IO_REQUEST *pioSendPci,
    LPCBYTE pbSendBuffer, DWORD cbSendLength, SCARD_IO_REQUEST *pioRecvPci,
    LPBYTE pbRecvBuffer, LPDWORD pcbRecvLength)
{
	(void)hCard;
	(void)cbSendLength;
	(void)pioRecvPci;
	if (pioSendPci == NULL || pbSendBuffer == NULL || pbRecvBuffer == NULL ||
	    pcbRecvLength == NULL)
		return SCARD_E_INVALID_PARAMETER;
	return SCARD_E_INVALID_HANDLE;
}

/* Only the handle is read: the arguments after it are not. */
LONG
SCardControl(SCARDHANDLE hCard, DWORD dwControlCode, LPCVOID pbSendBuffer,
    DWORD cbSendLength, LPVOID pbRecvBuffer, DWORD cbRecvLength, LPDWORD lpBytesReturned)
{
	(void)hCard;
	(void)dwControlCode;
	(void)pbSendBuffer;
	(void)cbSendLength;
	(void)pbRecvBuffer;
	(void)cbRecvLength;
	(void)lpBytesReturned;
	return SCARD_E_INVALID_HANDLE;
}

LONG
SCardGetAttrib(SCARDHANDLE hCard, DWORD dwAttrId, LPBYTE pbAttr, LPDWORD pcbAttrLen)
{
	(void)hCard;
	(void)dwAttrId;
	(void)pbAttr;
	if (pcbAttrLen == NULL)
		return SCARD_E_INVALID_PARAMETER;
	return SCARD_E_INVALID_HANDLE;
}

LONG
SCardSetAttrib(SCARDHANDLE hCard, DWORD dwAttrId, LPCBYTE pbAttr, DWORD cbAttrLen)
{
	(void)hCard;
	(void)dwAttrId;
	(void)cbAttrLen;
	if (pbAttr == NULL)
		return SCARD_E_INVALID_PARAMETER;
	return SCARD_E_INVALID_HANDLE;
}

/* ---- Results as text ---- */

const char *
pcsc_stringify_error(const LONG pcscError)
{
	static const struct { LONG code; const char *text; } texts[] = {
		{ SCARD_S_SUCCESS, "No error." },
		{ SCARD_F_INTERNAL_ERROR, "An internal check failed." },
		{ SCARD_E_CANCELLED, "The request was cancelled." },
		{ SCARD_E_INVALID_HANDLE, "The handle is not valid." },
		{ SCARD_E_INVALID_PARAMETER, "A parameter is not valid." },
		{ SCARD_E_INVALID_TARGET, "The registry start-up information is not valid." },
		{ SCARD_E_NO_MEMORY, "There is not enough memory for the request." },
		{ SCARD_F_WAITED_TOO_LONG, "An internal wait timed out." },
		{ SCARD_E_INSUFFICIENT_BUFFER, "The buffer for the result is too small." },
		{ SCARD_E_UNKNOWN_READER, "No reader has the name given." },
		{ SCARD_E_TIMEOUT, "The time limit ran out first." },
		{ SCARD_E_SHARING_VIOLATION, "Other connections hold the card." },
		{ SCARD_E_NO_SMARTCARD, "There is no card in the reader." },
		{ SCARD_E_UNKNOWN_CARD, "The card name is not known." },
		{ SCARD_E_CANT_DISPOSE, "The card cannot be disposed of as asked." },
		{ SCARD_E_PROTO_MISMATCH, "The card supports none of the protocols asked for." },
		{ SCARD_E_NOT_READY, "The reader or the card is not ready." },
		{ SCARD_E_INVALID_VALUE, "A value given is not valid." },
		{ SCARD_E_SYSTEM_CANCELLED, "The system cancelled the request." },
		{ SCARD_F_COMM_ERROR, "An internal communication failed." },
		{ SCARD_F_UNKNOWN_ERROR, "An internal error of unknown cause." },
		{ SCARD_E_INVALID_ATR, "The answer to reset is not valid." },
		{ SCARD_E_NOT_TRANSACTED, "No transaction is open on the card." },
		{ SCARD_E_READER_UNAVAILABLE, "The reader is not available." },
		{ SCARD_P_SHUTDOWN, "The request stopped because the service is quitting." },
		{ SCARD_E_PCI_TOO_SMALL, "The protocol control information is too small." },
		{ SCARD_E_READER_UNSUPPORTED, "The reader driver does not meet the requirements." },
		{ SCARD_E_DUPLICATE_READER, "A reader with that name already exists." },
		{ SCARD_E_CARD_UNSUPPORTED, "The card does not meet the requirements." },
		{ SCARD_E_NO_SERVICE, "The smart card service is not running." },
		{ SCARD_E_SERVICE_STOPPED, "The smart card service stopped." },
		{ SCARD_E_UNEXPECTED, "The card gave an unexpected answer." },
		{ SCARD_E_ICC_INSTALLATION, "No primary provider for the card." },
		{ SCARD_E_ICC_CREATEORDER, "That order of object creation is not supported." },
		{ SCARD_E_UNSUPPORTED_FEATURE, "The card does not support that feature." },
		{ SCARD_E_DIR_NOT_FOUND, "The card has no such directory." },
		{ SCARD_E_FILE_NOT_FOUND, "The card has no such file." },
		{ SCARD_E_NO_DIR, "The path is not a directory of the card." },
		{ SCARD_E_NO_FILE, "The path is not a file of the card." },
		{ SCARD_E_NO_ACCESS, "Access to that file is denied." },
		{ SCARD_E_WRITE_TOO_MANY, "The card has no room for the data." },
		{ SCARD_E_BAD_SEEK, "The position in the card file could not be set." },
		{ SCARD_E_INVALID_CHV, "The PIN is not correct." },
		{ SCARD_E_UNKNOWN_RES_MNG, "A component gave an error that is not known." },
		{ SCARD_E_NO_SUCH_CERTIFICATE, "The card has no such certificate." },
		{ SCARD_E_CERTIFICATE_UNAVAILABLE, "The certificate could not be read." },
		{ SCARD_E_NO_READERS_AVAILABLE, "There is no smart card reader." },
		{ SCARD_E_COMM_DATA_LOST, "Data to or from the card was lost." },
		{ SCARD_E_NO_KEY_CONTAINER, "The card has no such key container." },
		{ SCARD_E_SERVER_TOO_BUSY, "The smart card service is too busy." },
		{ SCARD_W_UNSUPPORTED_CARD, "The answer to reset of the card is not supported." },
		{ SCARD_W_UNRESPONSIVE_CARD, "The card does not answer." },
		{ SCARD_W_UNPOWERED_CARD, "The card has no power." },
		{ SCARD_W_RESET_CARD, "The card was reset; shared state is lost." },
		{ SCARD_W_REMOVED_CARD, "The card was taken out." },
		{ SCARD_W_SECURITY_VIOLATION, "Access denied for security reasons." },
		{ SCARD_W_WRONG_CHV, "Access denied: the PIN was wrong." },
		{ SCARD_W_CHV_BLOCKED, "Access denied: too many wrong PINs." },
		{ SCARD_W_EOF, "The end of the card file was reached." },
		{ SCARD_W_CANCELLED_BY_USER, "The user cancelled." },
		{ SCARD_W_CARD_NOT_AUTHENTICATED, "No PIN was given to the card." },
	};

	for (size_t i = 0; i < sizeof(texts) / sizeof(texts[0]); i++)
		if (texts[i].code == pcscError)
			return texts[i].text;
	return "This result is not known.";
}
