/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * The errors of thumbnail generation.
 *
 * The codes of QLThumbnailError are those the public documentation gives.
 *
 * MINKAR-INTERFACE-UNSOURCED-WAITING: the string QLThumbnailErrorDomain
 * stands for has no allowed input (the documentation names the symbol and
 * not its value), so it is neither declared nor defined: a provisional
 * value is never written (Docs/Licensing.md). No designated app imports
 * it (they import QLThumbnailGenerator and QLThumbnailGenerationRequest,
 * or QLThumbnailProvider and QLThumbnailReply, only).
 * Minkar's generator reports its errors in NSCocoaErrorDomain instead,
 * with Foundation's codes (decided by the maintainer on 16 Dec 2026).
 */

#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, QLThumbnailError) {
    QLThumbnailErrorGenerationFailed = 0,
    QLThumbnailErrorSavingToURLFailed = 1,
    QLThumbnailErrorNoCachedThumbnail = 2,
    QLThumbnailErrorNoCloudThumbnail = 3,
    QLThumbnailErrorRequestInvalid = 4,
    QLThumbnailErrorRequestCancelled = 5,
} API_AVAILABLE(macos(10.15));
