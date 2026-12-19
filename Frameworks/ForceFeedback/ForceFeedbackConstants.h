/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The result codes, HRESULTs as COM's (CoreFoundation's CFPlugInCOM.h).
 */

#ifndef _FORCEFEEDBACK_FORCEFEEDBACKCONSTANTS_H_
#define _FORCEFEEDBACK_FORCEFEEDBACKCONSTANTS_H_

#include <CoreFoundation/CFPlugInCOM.h>

#define FF_OK S_OK
/* MINKAR-INTERFACE-UNSOURCED: which HRESULT each of these is; they are
   COM's codes with the same meaning. */
#define FFERR_INVALIDPARAM E_INVALIDARG
#define FFERR_NOINTERFACE E_NOINTERFACE

#endif
