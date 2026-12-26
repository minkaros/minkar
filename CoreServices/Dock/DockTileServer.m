/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <AppKit/AppKit.h>
#import "DockTileServer.h"
#include "DockTileMessage.h"
#include <bsm/libbsm.h>
#include <os/log.h>
#include <pthread.h>
#include <servers/bootstrap.h>
#include <string.h>

typedef struct {
    DockTileMessage message;
    mach_msg_audit_trailer_t trailer;
} DockTileReceived;

static mach_port_t gService = MACH_PORT_NULL;
static DockTileHandler gHandler;

static void *serve(void *unused)
{
    (void)unused;
    for (;;) {
        DockTileReceived received;
        kern_return_t kr;

        memset(&received, 0, sizeof(received));
        kr = mach_msg(&received.message.header,
                      MACH_RCV_MSG | MACH_RCV_TRAILER_TYPE(MACH_MSG_TRAILER_FORMAT_0) |
                      MACH_RCV_TRAILER_ELEMENTS(MACH_RCV_TRAILER_AUDIT),
                      0, sizeof(received), gService, MACH_MSG_TIMEOUT_NONE, MACH_PORT_NULL);
        if (kr != MACH_MSG_SUCCESS) {
            /* Too large (not one of ours): the kernel drops it. */
            continue;
        }

        DockTileMessage *msg = &received.message;
        mach_msg_audit_trailer_t *trailer =
            (mach_msg_audit_trailer_t *)((uint8_t *)msg + round_msg(msg->header.msgh_size));
        BOOL wellFormed = (msg->header.msgh_id == kDockTileMessageID &&
                           msg->header.msgh_size == sizeof(DockTileMessage) &&
                           (msg->header.msgh_bits & MACH_MSGH_BITS_COMPLEX) &&
                           msg->body.msgh_descriptor_count == 1 &&
                           msg->image.type == MACH_MSG_OOL_DESCRIPTOR &&
                           msg->image.size <= kDockTileMaxImageBytes &&
                           trailer->msgh_trailer_size >= sizeof(mach_msg_audit_trailer_t));
        NSData *png = nil;
        NSString *badge = nil;
        pid_t pid = 0;

        if (wellFormed) {
            pid = audit_token_to_pid(trailer->msgh_audit);
            if ((msg->flags & kDockTileHasImage) && msg->image.address != NULL && msg->image.size > 0)
                png = [NSData dataWithBytes:msg->image.address length:msg->image.size];
            if (msg->flags & kDockTileHasBadge) {
                size_t length = strnlen(msg->badge, sizeof(msg->badge));
                badge = [[NSString alloc] initWithBytes:msg->badge length:length encoding:NSUTF8StringEncoding];
                if (badge == nil)
                    badge = @"";     /* not UTF-8: no badge */
            }
        }
        uint32_t window = msg->window;
        /* The picture's pages and any right the message carried. */
        mach_msg_destroy(&msg->header);
        if (!wellFormed || pid <= 0)
            continue;
        dispatch_async(dispatch_get_main_queue(), ^{
            gHandler(pid, window, badge, png);
        });
    }
    return NULL;
}

BOOL DockTileServerStart(DockTileHandler handler)
{
    pthread_t thread;
    kern_return_t kr;

    if (gService != MACH_PORT_NULL)
        return YES;
    gHandler = [handler copy];
    kr = mach_port_allocate(mach_task_self(), MACH_PORT_RIGHT_RECEIVE, &gService);
    if (kr == KERN_SUCCESS)
        kr = mach_port_insert_right(mach_task_self(), gService, gService, MACH_MSG_TYPE_MAKE_SEND);
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    /* The Dock is started by loginwindow, not by launchd, so it registers
       its name in the session itself. */
    if (kr == KERN_SUCCESS)
        kr = bootstrap_register(bootstrap_port, (char *)kDockTileServiceName, gService);
#pragma clang diagnostic pop
    if (kr != KERN_SUCCESS) {
        os_log_error(OS_LOG_DEFAULT, "cannot register %{public}s: 0x%x", kDockTileServiceName, kr);
        return NO;
    }
    if (pthread_create(&thread, NULL, serve, NULL) != 0)
        return NO;
    pthread_detach(thread);
    return YES;
}

NSImage *DockTileImageFromPNG(NSData *png)
{
    static const uint8_t signature[8] = { 0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n' };

    if (png.length < sizeof(signature) || png.length > kDockTileMaxImageBytes ||
        memcmp(png.bytes, signature, sizeof(signature)) != 0)
        return nil;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithData:png];
    if (rep == nil || rep.pixelsWide <= 0 || rep.pixelsHigh <= 0 ||
        rep.pixelsWide > kDockTileMaxImageSide || rep.pixelsHigh > kDockTileMaxImageSide)
        return nil;
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(rep.pixelsWide, rep.pixelsHigh)];
    [image addRepresentation:rep];
    return image;
}

NSString *DockTileCleanBadge(NSString *badge)
{
    NSMutableString *clean = [NSMutableString string];
    NSCharacterSet *control = [NSCharacterSet controlCharacterSet];
    NSCharacterSet *lines = [NSCharacterSet newlineCharacterSet];
    __block NSUInteger characters = 0;

    [badge enumerateSubstringsInRange:NSMakeRange(0, badge.length) options:NSStringEnumerationByComposedCharacterSequences
                           usingBlock:^(NSString *character, NSRange range, NSRange enclosing, BOOL *stop) {
        (void)range; (void)enclosing;
        if ([character rangeOfCharacterFromSet:control].location != NSNotFound ||
            [character rangeOfCharacterFromSet:lines].location != NSNotFound)
            return;
        [clean appendString:character];
        if (++characters == 16)
            *stop = YES;
    }];
    NSString *trimmed = [clean stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    return trimmed.length > 0 ? trimmed : nil;
}
