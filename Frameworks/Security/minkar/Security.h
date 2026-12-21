/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Security.framework: Minkar's own subset of the API, for what
 * applications use (authorization, keychain passwords, keys and
 * certificates, digest and verify transforms, code signing queries). It
 * is to be replaced by the APSL Security sources in Frameworks/Security.
 */

#ifndef _SECURITY_SECURITY_H_
#define _SECURITY_SECURITY_H_

#include "SecBase.h"
#include <Security/Authorization.h>
#include <Security/AuthorizationTags.h>
#include <Security/AuthorizationDB.h>
#include "SecItem.h"
#include "SecAccessControl.h"
#include "SecAccess.h"
#include "SecKeychain.h"
#include "SecCertificate.h"
#include "SecKey.h"
#include "SecImportExport.h"
#include "SecTransform.h"
#include <Security/CSCommon.h>
#include <Security/SecCode.h>
#include <Security/SecStaticCode.h>
#include <Security/SecRequirement.h>
#include "SecPolicy.h"
#include "SecTrust.h"
#include "SecTrustSettings.h"
#include "SecIdentity.h"
#include "SecIdentitySearch.h"
#include "SecPolicySearch.h"
#include "AuthSession.h"
#include "SecTask.h"
#include <Security/SecureTransport.h>
#include <Security/SecRandom.h>

#endif
