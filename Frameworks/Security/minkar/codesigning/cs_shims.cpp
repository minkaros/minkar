/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * What the APSL code-signing sources built into Security ask of parts of
 * the reference's Security that Minkar does not build (logging scopes,
 * the internal-release switch, CSSM's error strings, notarization, the
 * signer's digest tags), each with what holds on Minkar.
 */

#include <security_codesigning/notarization.h>
#include <security_codesigning/legacydevid.h>
#include <security_codesigning/signerutils.h>
#include <security_utilities/logging.h>
#include <os/log.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <map>
#include <string>

using namespace Security;
using namespace Security::CodeSigning;

/* Once per process: a feature that Minkar does not offer was asked for. */
static void notImplementedOnce(dispatch_once_t *once, const char *what)
{
	dispatch_once(once, ^{
		Syslog::notice("code signing: %s is not implemented on Minkar", what);
	});
}

extern "C" {

bool SecIsInternalRelease(void)
{
	return false;
}

/* One log object per scope, under the subsystem of Security's own logs. */
os_log_t secLogObjForScope(const char *scope)
{
	static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
	static std::map<std::string, os_log_t> *logs;
	os_log_t log;

	if (scope == NULL)
		return OS_LOG_DEFAULT;
	pthread_mutex_lock(&lock);
	if (logs == NULL)
		logs = new std::map<std::string, os_log_t>;
	auto it = logs->find(scope);
	if (it != logs->end())
		log = it->second;
	else
		log = (*logs)[scope] = os_log_create("com.apple.securityd", scope);
	pthread_mutex_unlock(&lock);
	return log;
}

/* The text of a CSSM error: its number (the reference reads it from its
   error-message tables, which Minkar does not have). */
const char *cssmErrorString(CSSM_RETURN error)
{
	static __thread char text[48];
	snprintf(text, sizeof(text), "CSSM error %d", (int)error);
	return text;
}

} /* extern "C" */

namespace Security {
namespace CodeSigning {

/* No notarization tickets on Minkar: nothing is notarized, so a
   "notarized" requirement holds for no code, and no ticket is looked up
   online. */
bool isNotarized(const Requirement::Context *context)
{
	static dispatch_once_t once;
	notImplementedOnce(&once, "notarization");
	return false;
}

bool checkNotarizationServiceForRevocation(CFDataRef hash, SecCSDigestAlgorithm hashType, double *date)
{
	static dispatch_once_t once;
	notImplementedOnce(&once, "the notarization service's revocation check");
	return false;
}

void registerStapledTicketInPackage(const std::string& path)
{
}

void registerStapledTicketInBundle(const std::string& path)
{
}

void registerStapledTicketInDMG(CFDataRef ticketData)
{
}

/* The legacy Developer ID exception list is the reference's own policy
   data: no code meets it on Minkar. */
bool meetsDeveloperIDLegacyAllowedPolicy(const Requirement::Context *context)
{
	return false;
}

/* The digest of each kind of CodeDirectory, as CMS names it (the hash
   agility v2 attribute is keyed by these tags). */
SECOidTag CodeDirectorySet::SECOidTagForAlgorithm(CodeDirectory::HashAlgorithm algorithm)
{
	switch (algorithm) {
	case kSecCodeSignatureHashSHA1:
		return SEC_OID_SHA1;
	case kSecCodeSignatureHashSHA256:
	case kSecCodeSignatureHashSHA256Truncated:	/* truncated page hashes, not cdhash */
		return SEC_OID_SHA256;
	case kSecCodeSignatureHashSHA384:
		return SEC_OID_SHA384;
	default:
		return SEC_OID_UNKNOWN;
	}
}

} /* namespace CodeSigning */
} /* namespace Security */
