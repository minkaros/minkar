/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <AppKit/NSGraphicsStyle.h>
#import <AppKit/NSOpenPanel.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSDisplay.h>
#import <Foundation/NSURL.h>
#import <AppKit/NSView.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSPopUpButton.h>
#import <AppKit/NSButton.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSWorkspace.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSAttributedString.h>

#import "NSOpenPanelBrowser.h"

@interface NSSavePanel (Private) 
-(void)_setFilename:(NSString*)filename;
-(void)_setPanelTitle:(NSString *)title;
@end

@interface NSSavePanel (NSOpenPanelSheet)
-(void)_finishPanelWithCode:(NSInteger)code;
@end

@interface NSWindow (NSOpenPanelTitlebar)
-(void)_setTitlebarHeight:(CGFloat)height;
@end

static NSString *openPanelText(NSString *english) {
   return NSLocalizedStringFromTableInBundle(english, nil, [NSBundle bundleForClass:[NSOpenPanel class]], nil);
}

/*
 * Minkar's open panel (the platform's NSDisplay had none): its browser
 * (NSOpenPanelBrowser.m) shows the folders and files; the panel decides
 * what may be chosen and ends with it. _fileList holds the browser.
 */

@implementation NSOpenPanel

+(NSOpenPanel *)openPanel {
   return [[self new] autorelease];
}

-init {
   [super init];
   _filenames=[NSArray new];
   [_dialogTitle release];
   _dialogTitle= [NSLocalizedStringFromTableInBundle(@"Open", nil, [NSBundle bundleForClass: [NSOpenPanel class]], @"The title of the open panel") copy];
   _allowsMultipleSelection=NO;
   _canChooseDirectories=NO;
   _canChooseFiles=YES;
   _canCreateDirectories=NO;
   _resolvesAliases=YES;
   return self;
}

-(void)dealloc {
   [_filenames release];
   [_fileList release];
   [_types release];
   [super dealloc];
}

-(NSArray *)filenames {
   id ret=nil;
   @synchronized(self)
   {
      ret=[[_filenames copy] autorelease];
   }
   return ret;
}

-(NSArray *)URLs {
   NSArray        *paths=[self filenames];
   NSMutableArray *result=[NSMutableArray arrayWithCapacity:[paths count]];
   int             i,count=[paths count];
   
   for(i=0;i<count;i++)
    [result addObject:[NSURL fileURLWithPath:[paths objectAtIndex:i]]];
    
   return result;
}

-(NSInteger)runModalForDirectory:(NSString *)directory file:(NSString *)file types:(NSArray *)types {
   BOOL isDir=NO;

   if(file!=nil)
      [self _setFilename:file];
   if([directory length])
      [self setDirectory:directory];
   if(![[NSFileManager defaultManager] fileExistsAtPath:[self directory] isDirectory:&isDir] || !isDir)
      [self setDirectory:NSHomeDirectory()];
   [_types release];
   _types=[types copy];
   return [self _runOpenPanel];
}

/* -- The panel -- */

/* An item may be chosen: a folder when folders may, else a file of an
 * allowed type when files may (packages count as files). */
-(BOOL)_canChoosePath:(NSString *)path folder:(BOOL)folder {
   if(folder)
      return _canChooseDirectories;
   if(!_canChooseFiles)
      return NO;
   NSArray *types=[_types count] ? _types : [self allowedFileTypes];
   if([types count]==0)
      return YES;
   for(NSString *type in types)
      if([[path pathExtension] caseInsensitiveCompare:type]==NSOrderedSame)
         return YES;
   return NO;
}

-(NSOpenPanelBrowser *)_browser {
   return (NSOpenPanelBrowser *)_fileList;
}

-(void)_goToFolder:(NSString *)folder {
   [[self _browser] goToFolder:folder];
}

/* Open enabled with something to choose. */
-(void)_selectionChanged {
   NSArray *selected=[[self _browser] selectedEntries];
   BOOL ok=[selected count]==0 ? _canChooseDirectories : YES;

   for(NSDictionary *entry in selected) {
      BOOL folder=[[entry objectForKey:@"folder"] boolValue];
      if(!(folder || [self _canChoosePath:[entry objectForKey:@"path"] folder:NO]))
         ok=NO;
   }
   [[self _browser] setOpenEnabled:ok];
}

/* A double click (or Command-Down) on a file: choose it. */
-(void)_activateEntry:(NSDictionary *)entry {
   if([[entry objectForKey:@"enabled"] boolValue])
      [self _open:nil];
}

-(void)_open:(id)sender {
   NSArray *selected=[[self _browser] selectedEntries];
   NSMutableArray *chosen=[NSMutableArray array];

   if([selected count]==0) {
      if(!_canChooseDirectories)
         return;
      [chosen addObject:[[self _browser] folder]];
   }
   for(NSDictionary *entry in selected) {
      NSString *path=[entry objectForKey:@"path"];
      BOOL folder=[[entry objectForKey:@"folder"] boolValue];
      /* One folder that cannot be chosen: go into it. */
      if(folder && !_canChooseDirectories) {
         if([selected count]==1)
            [self _goToFolder:path];
         else
            NSBeep();
         return;
      }
      if(![self _canChoosePath:path folder:folder]) {
         NSBeep();
         return;
      }
      [chosen addObject:path];
   }
   @synchronized(self) {
      [_filenames release];
      _filenames=[chosen copy];
   }
   [self _setFilename:[chosen firstObject]];
   [self _finishPanelWithCode:NSFileHandlingPanelOKButton];
}

-(void)_cancelOpen:(id)sender {
   [self _finishPanelWithCode:NSFileHandlingPanelCancelButton];
}

-(void)ok:(id)sender {
   [self _open:sender];
}

-(void)cancel:(id)sender {
   [self _cancelOpen:sender];
}

/* As a sheet (NSSavePanel's): the open panel's controls and focus. */
-(void)_preparePanel {
   BOOL isDir=NO;

   if(![[NSFileManager defaultManager] fileExistsAtPath:[self directory] isDirectory:&isDir] || !isDir)
      [self setDirectory:NSHomeDirectory()];
   [self _buildOpenPanel];
}

-(NSResponder *)_panelFirstResponder {
   return [[self _browser] firstResponder];
}

/* Atlas's open panel: a 39-point bar of its own controls, without the
   window's close, minimize and zoom buttons (Escape cancels). */
-(void)_buildOpenPanel {
   NSOpenPanelBrowser *browser=[[NSOpenPanelBrowser alloc] initWithPanel:self];
   NSView *content;

   [_fileList release];
   _fileList=browser;
   [self _setPanelTitle:[_dialogTitle length] ? _dialogTitle : openPanelText(@"Open")];
   [self setStyleMask:NSTitledWindowMask|NSResizableWindowMask|NSWindowStyleMaskFullSizeContentView];
   [self setTitleVisibility:NSWindowTitleHidden];
   [self setTitlebarAppearsTransparent:YES];
   if([self respondsToSelector:@selector(_setTitlebarHeight:)])
      [self _setTitlebarHeight:39];
   for(NSWindowButton b=NSWindowCloseButton;b<=NSWindowZoomButton;b++)
      [[self standardWindowButton:b] setHidden:YES];
   /* The app's accessory view goes above the buttons, as in the save
      panel. */
   content=[browser contentViewWithHeader:nil barButton:nil leftButton:nil accessory:[self accessoryView]
      message:_message prompt:_prompt multiple:_allowsMultipleSelection];
   NSSize size=[content frame].size;
   /* A wide accessory view widens the panel, never past the screen: the
      browser and the bar give up the width. */
   NSScreen *screen=[NSScreen mainScreen];
   if(screen!=nil && size.width>NSWidth([screen visibleFrame])-40)
      size.width=MAX(520,NSWidth([screen visibleFrame])-40);
   [self setContentView:content];
   [self setMinSize:NSMakeSize(520,320)];
   /* Its frame from the size it now has, centred on the screen as
      -center centres: the window's own frame may still be the one it had
      before this content. */
   NSRect frame=[self frameRectForContentRect:NSMakeRect(0,0,size.width,size.height)];
   if(screen!=nil) {
      NSRect whole=[screen frame];
      frame.origin.x=floor(NSMinX(whole)+NSWidth(whole)/2-NSWidth(frame)/2);
      frame.origin.y=floor(NSMinY(whole)+NSHeight(whole)/2-NSHeight(frame)/2);
   }
   [self setFrame:frame display:NO];
   [browser goToFolder:[self directory]];
}

-(NSInteger)_runOpenPanel {
   [self _buildOpenPanel];
   [self makeKeyAndOrderFront:nil];
   [self makeFirstResponder:[self _panelFirstResponder]];
   int result=[NSApp runModalForWindow:self];
   [self orderOut:nil];
   return result;
}

-(NSInteger)runModalForTypes:(NSArray *)types {
   return [self runModalForDirectory:[self directory] file:nil types:types];
}

-(NSInteger)runModalForDirectory:(NSString *)directory file:(NSString *)file {
   return [self runModalForDirectory:directory file:file types:nil];
}

-(NSInteger)runModal {
   return [self runModalForDirectory:nil file:nil types:nil];
}

-(BOOL)allowsMultipleSelection {
   return _allowsMultipleSelection;
}

-(BOOL)canChooseDirectories {
   return _canChooseDirectories;
}

-(BOOL)canChooseFiles {
   return _canChooseFiles;
}

-(BOOL)resolvesAliases {
   return _resolvesAliases;
}

-(void)setAllowsMultipleSelection:(BOOL)flag {
   _allowsMultipleSelection=flag;
}

-(void)setCanChooseDirectories:(BOOL)flag {
   _canChooseDirectories=flag;
}

-(void)setCanChooseFiles:(BOOL)flag {
   _canChooseFiles=flag;
}

-(void)setResolvesAliases:(BOOL)value {
   _resolvesAliases=value;
}

#pragma mark -
#pragma mark Sheet methods
- (void)beginSheetForDirectory:(NSString *)path
                          file:(NSString *)name 
                         types:(NSArray *)fileTypes
                modalForWindow:(NSWindow *)docWindow
                 modalDelegate:(id)modalDelegate 
                didEndSelector:(SEL)didEndSelector 
                   contextInfo:(void *)contextInfo
{
	id inv=[NSInvocation invocationWithMethodSignature:[self methodSignatureForSelector:@selector(_background_beginSheetForDirectory:file:types:modalForWindow:modalDelegate:didEndSelector:contextInfo:)]];
	[inv setTarget:self];
	[inv setSelector:@selector(_background_beginSheetForDirectory:file:types:modalForWindow:modalDelegate:didEndSelector:contextInfo:)];
	[inv setArgument:&path atIndex:2];
	[inv setArgument:&name atIndex:3];
   [inv setArgument:&fileTypes atIndex:4];
	[inv setArgument:&docWindow atIndex:5];
	[inv setArgument:&modalDelegate atIndex:6];
	[inv setArgument:&didEndSelector atIndex:7];
	[inv setArgument:&contextInfo atIndex:8];
	[inv retainArguments];
	[inv performSelectorInBackground:@selector(invoke) withObject:nil];
}

- (void)_background_beginSheetForDirectory:(NSString *)path
                                      file:(NSString *)name 
                                     types:(NSArray *)fileTypes
                            modalForWindow:(NSWindow *)docWindow
                             modalDelegate:(id)modalDelegate 
                            didEndSelector:(SEL)didEndSelector 
                               contextInfo:(void *)contextInfo
{
	id pool=[NSAutoreleasePool new];
	int ret=[self runModalForDirectory:path file:name types:fileTypes];
	
	id inv=[NSInvocation invocationWithMethodSignature:[self methodSignatureForSelector:@selector(_selector_savePanelDidEnd:returnCode:contextInfo:)]];
	
	[inv setTarget:modalDelegate];
	[inv setSelector:didEndSelector];
	[inv setArgument:&self atIndex:2];
	[inv setArgument:&ret atIndex:3];
	[inv setArgument:&contextInfo atIndex:4];
	[inv retainArguments];
	
	[inv performSelectorOnMainThread:@selector(invoke) withObject:nil waitUntilDone:NO];
   [pool release];
}

@end
