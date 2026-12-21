#if __has_include(<CFNetwork/CFNetwork.h>)
#import <CFNetwork/CFNetwork.h>
#endif
/* The sub-frameworks: from the SDK, or beside this header when it is
 * read from the source tree (-I.../Frameworks). */
#if __has_include(<FSEvents/FSEvents.h>)
#include <FSEvents/FSEvents.h>
#include <LaunchServices/LaunchServices.h>
#include <AE/AE.h>
#else
#include "FSEvents/FSEvents.h"
#include "LaunchServices/LaunchServices.h"
#include "AE/AE.h"
#endif
/* The classic managers still in use (CarbonCore). */
#include <CoreServices/MacErrors.h>
#include <CoreServices/Debugging.h>
#include <CoreServices/MacMemory.h>
#include <CoreServices/Files.h>
#include <CoreServices/Aliases.h>
#include <CoreServices/Folders.h>
#include <CoreServices/Resources.h>
#include <CoreServices/Gestalt.h>
#include <CoreServices/IconsCore.h>
#include <CoreServices/Finder.h>
#include <CoreServices/LSItemInfo.h>
#include <CoreServices/UnicodeUtilities.h>
#include <CoreServices/DateTimeUtils.h>
#include <CoreServices/BackupCore.h>
#include <CoreServices/TextEncodingConverter.h>
#include <CoreServices/Metadata.h>

CF_EXTERN_C_BEGIN
/* The computer's name, as the user sees it (CoreServices.c). */
CFStringRef CSCopyMachineName(void) CF_RETURNS_RETAINED;
CF_EXTERN_C_END
