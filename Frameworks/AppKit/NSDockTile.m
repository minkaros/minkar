#include <unistd.h>
#import <AppKit/NSBitmapImageRep.h>
#import <AppKit/NSView.h>
#import <AppKit/NSDockTile.h>
#import <AppKit/NSApplication.h>
#import <Foundation/NSUserNotification.h>
#import <Foundation/NSRaise.h>
#import <AppKit/NSWindow.h>
#include <servers/bootstrap.h>
#include <SkyLight/SkyLight.h>
#include "../../CoreServices/Dock/DockTileMessage.h"

SLSWindowID _NSSLSWindowForWindowNumber(NSInteger number);

/* Foundation's: the app's badge, through the notification center to the
   Dock (Atlas.md, 5.6, N2). */
@interface NSUserNotificationCenter (NSDockTileBadge)
-(BOOL)_setBadgeLabel:(NSString *)label;
@end

@implementation NSDockTile

-initWithOwner:owner {
   _owner=owner;
   _size=NSZeroSize;
   return self;
}

-(void)dealloc {
   [_badgeLabel release];
   [_contentView release];
   [super dealloc];
}

-(NSSize)size {
   return _size;
}

-owner {
   return _owner;
}

-(NSString *)badgeLabel {
   return _badgeLabel;
}

-(NSView *)contentView {
   return _contentView;
}

-(BOOL)showsApplicationBadge {
   return _showsApplicationBadge;
}

/* Minkar: a tile's badge and picture go to the Dock as a message to its
   service (CoreServices/Dock/DockTileMessage.h), without waiting: a
   window's tile (-[NSWindow dockTile]) is shown while the window is
   minimized; the app's tile shows its picture in place of the app's icon
   (its badge goes through the notification center). What is over the
   Dock's limits is not sent: a picture too large stays the window's own,
   a badge too long is cut. */
static void sendTile(uint32_t window,NSString *badge,NSData *png) {
   mach_port_t      service=MACH_PORT_NULL;
   DockTileMessage  msg;

   if(bootstrap_look_up(bootstrap_port,kDockTileServiceName,&service)!=KERN_SUCCESS)
    return;
   memset(&msg,0,sizeof(msg));
   msg.header.msgh_bits=MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND,0)|MACH_MSGH_BITS_COMPLEX;
   msg.header.msgh_size=sizeof(msg);
   msg.header.msgh_remote_port=service;
   msg.header.msgh_id=kDockTileMessageID;
   msg.body.msgh_descriptor_count=1;
   msg.image.type=MACH_MSG_OOL_DESCRIPTOR;
   msg.image.copy=MACH_MSG_VIRTUAL_COPY;
   msg.image.deallocate=FALSE;
   if([png length]>0 && [png length]<=kDockTileMaxImageBytes){
    msg.image.address=(void *)[png bytes];
    msg.image.size=(mach_msg_size_t)[png length];
    msg.flags|=kDockTileHasImage;
   }
   msg.window=window;
   if(window!=0){
    msg.flags|=kDockTileHasBadge;
    if(badge!=nil && ![badge getCString:msg.badge maxLength:sizeof(msg.badge) encoding:NSUTF8StringEncoding]){
     /* Too long: as many whole characters as fit. */
     NSUInteger length=[badge length];

     msg.badge[0]=0;
     while(length>0){
      length=[badge rangeOfComposedCharacterSequenceAtIndex:length-1].location;
      if([[badge substringToIndex:length] getCString:msg.badge maxLength:sizeof(msg.badge) encoding:NSUTF8StringEncoding])
       break;
     }
    }
   }
   mach_msg(&msg.header,MACH_SEND_MSG|MACH_SEND_TIMEOUT,sizeof(msg),0,MACH_PORT_NULL,1000,MACH_PORT_NULL);
   mach_port_deallocate(mach_task_self(),service);
}

/* The content view drawn into a PNG at its size; nil without one. */
static NSData *contentPNG(NSView *view) {
   if(view==nil)
    return nil;
   NSRect            bounds=[view bounds];
   NSBitmapImageRep *rep=[view bitmapImageRepForCachingDisplayInRect:bounds];

   if(rep==nil)
    return nil;
   [view cacheDisplayInRect:bounds toBitmapImageRep:rep];
   return [rep representationUsingType:NSPNGFileType properties:[NSDictionary dictionary]];
}

/* A window's tile: to the Dock when the window has a server window. */
-(void)_sendWindowTile {
   SLSWindowID window=_NSSLSWindowForWindowNumber([(NSWindow *)_owner windowNumber]);

   if(window!=0)
    sendTile(window,_badgeLabel,contentPNG(_contentView));
}

-(void)setBadgeLabel:(NSString *)value {
   BOOL changed=!(value==_badgeLabel || [value isEqualToString:_badgeLabel]);

   value=[value copy];
   [_badgeLabel release];
   _badgeLabel=value;
   if(!changed)
    return;
   /* The application's tile is the Dock's: its badge shows there. */
   if([_owner isKindOfClass:[NSApplication class]])
    [[NSUserNotificationCenter defaultUserNotificationCenter] _setBadgeLabel:value];
   else if([_owner isKindOfClass:[NSWindow class]])
    [self _sendWindowTile];
}

/* Shown when the tile is displayed (as the documentation says); with no
   content view the tile is drawn as before, at once. */
-(void)setContentView:(NSView *)view {
   view=[view retain];
   [_contentView release];
   _contentView=view;
   if(view==nil)
    [self display];
}

-(void)setShowsApplicationBadge:(BOOL)value {
   _showsApplicationBadge=value;
}

/* The tile drawn by its content view (D3): the view drawn into an image
   at its size, sent to the Dock, which shows it in place of the app's
   icon, or of the minimized window's picture; with no content view the
   icon, or the window's picture, is back. */
-(void)display {
   if([_owner isKindOfClass:[NSWindow class]]){
    [self _sendWindowTile];
    return;
   }
   if(![_owner isKindOfClass:[NSApplication class]])
    return;
   sendTile(0,nil,contentPNG(_contentView));
}

@end
