/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The descriptions are Minkar's own words.
 */

#include "Debugging.h"
#include "MacErrors.h"

static const struct { OSStatus code; const char *text; } sComments[] = {
    { noErr, "No error." },
    { unimpErr, "The call is not implemented." },
    { ioErr, "An input or output error happened." },
    { nsvErr, "The volume does not exist." },
    { bdNamErr, "The name is not valid." },
    { fnOpnErr, "The file is not open." },
    { eofErr, "The end of the file was reached." },
    { tmfoErr, "Too many files are open." },
    { fnfErr, "The file or folder was not found." },
    { dupFNErr, "A file with that name already exists." },
    { opWrErr, "The file is already open for writing." },
    { paramErr, "A parameter is not valid." },
    { permErr, "Permission denied." },
    { wrPermErr, "Write permission denied." },
    { memFullErr, "Not enough memory." },
    { nilHandleErr, "The handle is NULL." },
    { memWZErr, "The memory block was already freed." },
    { memLockedErr, "The memory block is locked." },
    { dirNFErr, "The folder was not found." },
    { resNotFound, "The resource was not found." },
    { resFNotFound, "The resource file was not found." },
    { addResFailed, "The resource could not be added." },
    { rmvResFailed, "The resource could not be removed." },
    { resAttrErr, "The resource attributes do not allow it." },
    { mapReadErr, "The resource map could not be read." },
    { procNotFound, "The process was not found." },
    { connectionInvalid, "The connection is not valid." },
    { diffVolErr, "The items are on different volumes." },
    { errFSRefsDifferent, "The references are to different items." },
    { afpAccessDenied, "Access denied." },
    { gestaltUnknownErr, "The Gestalt selector is not known." },
    { gestaltUndefSelectorErr, "The Gestalt selector is not defined." },
    { gestaltDupSelectorErr, "The Gestalt selector already exists." },
    { gestaltLocationErr, "The Gestalt function is not in the system heap." },
};

const char *GetMacOSStatusCommentString(OSStatus err) {
    for (size_t i = 0; i < sizeof(sComments) / sizeof(sComments[0]); i++)
        if (sComments[i].code == err)
            return sComments[i].text;
    return "";
}
