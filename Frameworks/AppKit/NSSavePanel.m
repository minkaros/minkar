/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>, 2008 Johannes Fortmann
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import <objc/runtime.h>
#import <AppKit/NSSavePanel.h>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSView.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSDisplay.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSPopUpButton.h>
#import <AppKit/NSButton.h>
#import <AppKit/NSAlert.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSWorkspace.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSScreen.h>
#import <AppKit/NSText.h>
#import "NSOpenPanelBrowser.h"
#include <sys/stat.h>
#include <sys/xattr.h>
#include <dispatch/dispatch.h>

@interface NSWindow (NSSavePanelTitlebar)
-(void)_setTitlebarHeight:(CGFloat)height;
@end

/*
 * Minkar's save panel (the platform's NSDisplay had none), with Atlas's
 * look: no close, minimize or zoom button (Escape cancels), its first row
 * in the 39-point bar, controls 23 points high. Compact: the file's name,
 * its tags, where it goes (the folder given, the usual ones), Cancel and
 * Save. Expanded (the button beside the folder): the open panel's browser
 * (NSOpenPanelBrowser.m) to choose the folder, and New Folder. The choice
 * is kept in the app's defaults. Return saves; a file that exists is
 * replaced only when the user says so; the tags are set on the file once
 * the app has written it.
 */
static NSString *panelText(NSString *english) {
   return NSLocalizedStringFromTableInBundle(english, nil, [NSBundle bundleForClass:[NSSavePanel class]], nil);
}

static NSString * const kExpandedKey=@"NSSavePanelMinkarExpanded";
static char browserKey, tagsFieldKey;
static const CGFloat kSaveBar=39, kSaveControl=23;

/* The button beside the folder: a chevron down (to expand) or up. */
static NSImage *chevronPicture(BOOL up) {
   NSImage *image=[[[NSImage alloc] initWithSize:NSMakeSize(12,12)] autorelease];
   NSBezierPath *p=[NSBezierPath bezierPath];

   [image lockFocus];
   [p moveToPoint:NSMakePoint(2.5,up ? 4 : 8)];
   [p lineToPoint:NSMakePoint(6,up ? 7.5 : 4.5)];
   [p lineToPoint:NSMakePoint(9.5,up ? 4 : 8)];
   [p setLineWidth:1.5];
   [p setLineCapStyle:NSRoundLineCapStyle];
   [p setLineJoinStyle:NSRoundLineJoinStyle];
   [[NSColor controlTextColor] set];
   [p stroke];
   [image unlockFocus];
   return image;
}

/* The compact panel's surface. */
@interface NSSavePanelSurface : NSView
@end

@implementation NSSavePanelSurface
-(BOOL)mouseDownCanMoveWindow { return YES; }
-(void)drawRect:(NSRect)dirty {
   [_NSOpenPanelBarColor() set];
   NSRectFill(dirty);
}
@end

/* The tags typed (separated by commas), set on the file once it has been
   written (it may not exist yet when the panel ends; an app that saves
   by renaming a new file over it replaces it): when its modification
   time is after the panel's end and has not changed for half a second;
   given up after a minute. */
static void tagWhenWritten(NSString *path, NSArray *tags) {
   NSData *data=[NSPropertyListSerialization dataWithPropertyList:tags format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
   struct timespec now;
   char *file=strdup([path fileSystemRepresentation]);

   if(data==nil || file==NULL) {
      free(file);
      return;
   }
   clock_gettime(CLOCK_REALTIME,&now);
   [data retain];
   dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_BACKGROUND,0),^{
      struct timespec last={0,0};
      int stable=0;
      for(int i=0;i<240;i++) {
         struct stat st;
         usleep(250000);
         if(stat(file,&st)!=0 || st.st_mtimespec.tv_sec<now.tv_sec) {
            stable=0;
            continue;
         }
         if(st.st_mtimespec.tv_sec==last.tv_sec && st.st_mtimespec.tv_nsec==last.tv_nsec) {
            if(++stable>=2) {
               setxattr(file,"com.apple.metadata:_kMDItemUserTags",[data bytes],[data length],0,0);
               break;
            }
         } else {
            last=st.st_mtimespec;
            stable=0;
         }
      }
      free(file);
      [data release];
   });
}

@implementation NSSavePanel

+(NSSavePanel *)savePanel {
   return [[self new] autorelease];
}

-init {
   [super initWithContentRect:NSMakeRect(0,0,1,1) styleMask:NSTitledWindowMask|NSResizableWindowMask backing:NSBackingStoreBuffered defer:YES];

   _dialogTitle=@"";
   _filename=@"";
   _directory=[NSHomeDirectory() copy];
   _requiredFileType=@"";
   _treatsFilePackagesAsDirectories=NO;
   _accessoryView=nil;
   _canCreateDirectories=YES;
   return self;
}

-(void)dealloc {
   [_dialogTitle release];
   [_filename release];
   [_directory release];
   [_requiredFileType release];
   [_accessoryView release];
   [_allowedFileTypes release];
   [_nameFieldLabel release];
   [_whereFolders release];
   [super dealloc];
}

-(void)_setFilename:(NSString*)filename {
   @synchronized(self) {
      if(filename!=_filename) {
         [_filename release];
         _filename=[filename copy];
         if(_filename==nil) {
            _filename=@"";
         }
      }
   }
}

-(NSURL *)URL {
   NSString *path=[self filename];

   return [path length] ? [NSURL fileURLWithPath:path] : nil;
}

-(NSString *)filename {
   id ret=nil;
	@synchronized(self)
	{
		ret=[[_filename copy] autorelease];
	}
   return ret;
}

-(NSInteger)runModalForDirectory:(NSString *)directory file:(NSString *)file {
   if([directory length])
      [self setDirectory:directory];
   if(file!=nil)
      [self _setFilename:file];
   return [self _runSavePanel];
}

-(NSInteger)runModal {
   return [self _runSavePanel];
}

/* The name as typed, the type added when it must have one. */
-(NSString *)_chosenName {
   NSString *name=[[_nameField stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
   NSString *type=[_requiredFileType length] ? _requiredFileType : [_allowedFileTypes firstObject];

   if([name length]==0)
      return nil;
   /* No extension: the type's. One not allowed: the type's added. */
   if([type length]) {
      BOOL allowed=[[name pathExtension] caseInsensitiveCompare:type]==NSOrderedSame;
      for(NSString *t in _allowedFileTypes)
         allowed|=[[name pathExtension] caseInsensitiveCompare:t]==NSOrderedSame;
      if([[name pathExtension] length]==0 || (!allowed && !_allowsOtherFileTypes))
         name=[name stringByAppendingPathExtension:type];
   }
   return name;
}

-(void)_save:(id)sender {
   NSString *name=[self _chosenName];
   NSInteger where=[_wherePopUp indexOfSelectedItem];
   NSOpenPanelBrowser *browser=[self _isExpanded] ? objc_getAssociatedObject(self,&browserKey) : nil;
   NSString *folder=browser!=nil ? [browser folder] :
      (where>=0 && (NSUInteger)where<[_whereFolders count]) ? [_whereFolders objectAtIndex:where] : _directory;
   BOOL isDir=NO;

   if(name==nil || [name rangeOfString:@"/"].location!=NSNotFound ||
      ![[NSFileManager defaultManager] fileExistsAtPath:folder isDirectory:&isDir] || !isDir) {
      NSBeep();
      return;
   }
   NSString *path=[folder stringByAppendingPathComponent:name];
   if([[NSFileManager defaultManager] fileExistsAtPath:path]) {
      NSAlert *alert=[[[NSAlert alloc] init] autorelease];
      [alert setMessageText:[NSString stringWithFormat:panelText(@"“%@” already exists. Do you want to replace it?"), name]];
      [alert setInformativeText:panelText(@"Replacing it will overwrite its current contents.")];
      [alert addButtonWithTitle:panelText(@"Replace")];
      [alert addButtonWithTitle:panelText(@"Cancel")];
      if([alert runModal]!=NSAlertFirstButtonReturn)
         return;
   }
   [self setDirectory:folder];
   [self _setFilename:path];
   NSMutableArray *tags=[NSMutableArray array];
   for(NSString *tag in [[objc_getAssociatedObject(self,&tagsFieldKey) stringValue] componentsSeparatedByString:@","]) {
      tag=[tag stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      if([tag length] && ![tags containsObject:tag])
         [tags addObject:tag];
   }
   if([tags count])
      tagWhenWritten(path,tags);
   [self _finishPanelWithCode:NSFileHandlingPanelOKButton];
}

/* -- What the browser asks of the panel (NSOpenPanel answers its own). -- */

-(BOOL)_isFolderToBrowse:(NSString *)path {
   BOOL isDir=NO;

   if(![[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir] || !isDir)
      return NO;
   if(_treatsFilePackagesAsDirectories)
      return YES;
   NSString *ext=[[path pathExtension] lowercaseString];
   return !([ext isEqualToString:@"app"] || [ext isEqualToString:@"bundle"] || [ext isEqualToString:@"framework"] ||
      [ext isEqualToString:@"prefpane"] || [ext isEqualToString:@"plugin"]);
}

/* Files are shown (dimmed), not chosen: only the folder is. */
-(BOOL)_canChoosePath:(NSString *)path folder:(BOOL)folder {
   return folder;
}

-(void)_selectionChanged {
}

-(void)_activateEntry:(NSDictionary *)entry {
}

-(void)_open:(id)sender {
   [self _save:sender];
}

-(void)_cancelOpen:(id)sender {
   [self _cancel:sender];
}

-(BOOL)_isExpanded {
   return [[NSUserDefaults standardUserDefaults] boolForKey:kExpandedKey];
}

-(void)_toggleExpanded:(id)sender {
   NSString *name=[_nameField stringValue];
   NSString *tags=[objc_getAssociatedObject(self,&tagsFieldKey) stringValue];
   NSRect was=[self frame];
   NSOpenPanelBrowser *browser=objc_getAssociatedObject(self,&browserKey);
   NSString *folder=nil;

   /* The folder chosen goes with it: the browser's to the compact
      panel's list, and back. */
   if([self _isExpanded])
      folder=[browser folder];
   else {
      NSInteger where=[_wherePopUp indexOfSelectedItem];
      if(where>=0 && (NSUInteger)where<[_whereFolders count])
         folder=[_whereFolders objectAtIndex:where];
   }
   if(folder!=nil)
      [self setDirectory:folder];
   [[NSUserDefaults standardUserDefaults] setBool:![self _isExpanded] forKey:kExpandedKey];
   [self _buildPanelWithName:name tags:tags];
   NSRect frame=[self frame], visible=[[self screen] ?: [NSScreen mainScreen] visibleFrame];
   frame.origin=NSMakePoint(NSMinX(was)+floor((NSWidth(was)-NSWidth(frame))/2),NSMaxY(was)-NSHeight(frame));
   /* Inside the screen. */
   if(NSWidth(visible)>0) {
      frame.origin.y=MAX(frame.origin.y,NSMinY(visible));
      frame.origin.y=MIN(frame.origin.y,NSMaxY(visible)-NSHeight(frame));
      frame.origin.x=MAX(NSMinX(visible),MIN(frame.origin.x,NSMaxX(visible)-NSWidth(frame)));
   }
   [self setFrame:frame display:YES];
   [self makeFirstResponder:_nameField];
   [self _selectName];
}

/* A folder in the folder shown, gone into. */
-(void)_newFolder:(id)sender {
   NSOpenPanelBrowser *browser=objc_getAssociatedObject(self,&browserKey);
   NSAlert *alert=[[[NSAlert alloc] init] autorelease];
   NSTextField *field=[[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,240,22)] autorelease];

   [field setStringValue:panelText(@"untitled folder")];
   [alert setMessageText:panelText(@"Name of new folder:")];
   [alert setAccessoryView:field];
   [alert addButtonWithTitle:panelText(@"Create")];
   [alert addButtonWithTitle:panelText(@"Cancel")];
   [[alert window] setInitialFirstResponder:field];
   if([alert runModal]!=NSAlertFirstButtonReturn)
      return;
   NSString *name=[[field stringValue] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
   NSString *path=[[browser folder] stringByAppendingPathComponent:name];
   NSError *error=nil;
   if([name length]==0 || [name rangeOfString:@"/"].location!=NSNotFound ||
      ![[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:NO attributes:nil error:&error]) {
      if(error!=nil)
         [[NSAlert alertWithError:error] runModal];
      else
         NSBeep();
      return;
   }
   [browser goToFolder:path];
   [self makeFirstResponder:_nameField];
}

-(void)_cancel:(id)sender {
   [self _finishPanelWithCode:NSFileHandlingPanelCancelButton];
}

/* The panel's own actions (the reference's ok: and cancel:). */
-(void)ok:(id)sender {
   [self _save:sender];
}

-(void)cancel:(id)sender {
   [self _cancel:sender];
}

-(void)_addFolder:(NSString *)path title:(NSString *)title to:(NSMutableArray *)folders {
   path=[path stringByStandardizingPath];
   if([folders containsObject:path])
      return;
   [folders addObject:path];
   [_wherePopUp addItemWithTitle:title];
}

-(NSTextField *)_label:(NSString *)title frame:(NSRect)frame {
   NSTextField *label=[[[NSTextField alloc] initWithFrame:frame] autorelease];
   [label setStringValue:title];
   [label setEditable:NO];
   [label setSelectable:NO];
   [label setBordered:NO];
   [label setDrawsBackground:NO];
   [label setAlignment:NSRightTextAlignment];
   return label;
}

-(NSButton *)_disclosureButton:(BOOL)up {
   NSButton *button=[[[NSButton alloc] initWithFrame:NSMakeRect(0,0,kSaveControl,kSaveControl)] autorelease];
   [button setBezelStyle:NSRoundedBezelStyle];
   [button setTitle:@""];
   [button setImage:chevronPicture(up)];
   [button setImagePosition:NSImageOnly];
   [button setToolTip:panelText(up ? @"Show fewer options" : @"Show more options")];
   [button setTarget:self];
   [button setAction:@selector(_toggleExpanded:)];
   return button;
}

/* The name's and the tags' rows (the name's in the 39-point bar), in a
   view of the width given, the fields centred in it. */
-(NSView *)_fieldsOfWidth:(CGFloat)width name:(NSString *)name tags:(NSString *)tags labels:(CGFloat)labelWidth field:(CGFloat)fieldWidth {
   CGFloat height=kSaveBar+32, x=floor((width-labelWidth-8-fieldWidth)/2);
   NSView *view=[[[NSView alloc] initWithFrame:NSMakeRect(0,0,width,height)] autorelease];
   NSTextField *tagsField;

   [view addSubview:[self _label:[_nameFieldLabel length] ? _nameFieldLabel : panelText(@"Save As:")
      frame:NSMakeRect(x,height-31+3,labelWidth,17)]];
   _nameField=[[[NSTextField alloc] initWithFrame:NSMakeRect(x+labelWidth+8,height-31,fieldWidth,kSaveControl)] autorelease];
   [_nameField setStringValue:name ?: @""];
   [view addSubview:_nameField];
   [view addSubview:[self _label:panelText(@"Tags:") frame:NSMakeRect(x,height-31-32+3,labelWidth,17)]];
   tagsField=[[[NSTextField alloc] initWithFrame:NSMakeRect(x+labelWidth+8,height-31-32,fieldWidth,kSaveControl)] autorelease];
   [tagsField setStringValue:tags ?: @""];
   [view addSubview:tagsField];
   objc_setAssociatedObject(self,&tagsFieldKey,tagsField,OBJC_ASSOCIATION_RETAIN);
   [_nameField setNextKeyView:tagsField];
   [tagsField setNextKeyView:_nameField];
   return view;
}

-(NSButton *)_button:(NSString *)title frame:(NSRect)frame action:(SEL)action key:(NSString *)key {
   NSButton *button=[[[NSButton alloc] initWithFrame:frame] autorelease];
   [button setTitle:title];
   [button setBezelStyle:NSRoundedBezelStyle];
   [button setKeyEquivalent:key];
   [button setTarget:self];
   [button setAction:action];
   return button;
}

/* Compact: the name, the tags, where (and the button that expands),
   the app's accessory view, Cancel and Save. */
-(NSView *)_compactViewWithName:(NSString *)name tags:(NSString *)tags {
   NSString *home=NSHomeDirectory();
   NSMutableArray *folders=[NSMutableArray array];
   /* An accessory view laid out by constraints gets its fitting size
      first, as in the expanded panel. */
   if(_accessoryView!=nil && [[_accessoryView constraints] count]>0) {
      NSSize fit=[_accessoryView fittingSize];
      if(fit.width>0 && fit.height>0)
         [_accessoryView setFrameSize:fit];
   }
   NSSize accessory=_accessoryView ? [_accessoryView frame].size : NSZeroSize;
   CGFloat width=MAX(420,accessory.width+40);
   CGFloat height=kSaveBar+32+([_message length] ? 28 : 0)+36+(_accessoryView ? accessory.height+12 : 0)+56;
   NSSavePanelSurface *content=[[[NSSavePanelSurface alloc] initWithFrame:NSMakeRect(0,0,width,height)] autorelease];
   NSView *fields=[self _fieldsOfWidth:width name:name tags:tags labels:80 field:250];
   CGFloat top=height-NSHeight([fields frame]);

   [fields setFrameOrigin:NSMakePoint(0,top)];
   [content addSubview:fields];
   if([_message length]) {
      NSTextField *message=[self _label:_message frame:NSMakeRect(20,top-24,width-40,18)];
      [message setAlignment:NSCenterTextAlignment];
      [content addSubview:message];
      top-=28;
   }
   CGFloat x=floor((width-80-8-250)/2);
   [content addSubview:[self _label:panelText(@"Where:") frame:NSMakeRect(x,top-31+3,80,17)]];
   _wherePopUp=[[[NSPopUpButton alloc] initWithFrame:NSMakeRect(x+88,top-31,250-kSaveControl-6,kSaveControl) pullsDown:NO] autorelease];
   if([_directory length])
      [self _addFolder:_directory title:[[_directory stringByStandardizingPath] isEqualToString:@"/"] ?
         @"Minkar" : [_directory lastPathComponent] to:folders];
   [self _addFolder:[home stringByAppendingPathComponent:@"Documents"] title:panelText(@"Documents") to:folders];
   [self _addFolder:[home stringByAppendingPathComponent:@"Desktop"] title:panelText(@"Desktop") to:folders];
   [self _addFolder:[home stringByAppendingPathComponent:@"Downloads"] title:panelText(@"Downloads") to:folders];
   [self _addFolder:home title:[home lastPathComponent] to:folders];
   for(NSInteger i=0;i<[_wherePopUp numberOfItems];i++) {
      NSImage *icon=[[[[NSWorkspace sharedWorkspace] iconForFile:[folders objectAtIndex:(NSUInteger)i]] copy] autorelease];
      [icon setSize:NSMakeSize(16,16)];
      [[_wherePopUp itemAtIndex:i] setImage:icon];
   }
   [_wherePopUp selectItemAtIndex:0];
   [content addSubview:_wherePopUp];
   [_whereFolders release];
   _whereFolders=[folders copy];
   NSButton *more=[self _disclosureButton:NO];
   [more setFrameOrigin:NSMakePoint(x+88+250-kSaveControl,top-31)];
   [content addSubview:more];

   if(_accessoryView) {
      [_accessoryView removeFromSuperview];
      [_accessoryView setFrameOrigin:NSMakePoint(floor((width-accessory.width)/2),56)];
      [content addSubview:_accessoryView];
   }
   [content addSubview:[self _button:[_prompt length] ? _prompt : panelText(@"Save") frame:NSMakeRect(width-104,16,86,26)
      action:@selector(_save:) key:@"\r"]];
   [content addSubview:[self _button:panelText(@"Cancel") frame:NSMakeRect(width-200,16,86,26)
      action:@selector(_cancel:) key:@"\033"]];
   return content;
}

/* Expanded: the open panel's browser under the name and the tags, the
   folder chosen in it; New Folder at the bottom's left. */
-(NSView *)_expandedViewWithName:(NSString *)name tags:(NSString *)tags {
   NSOpenPanelBrowser *browser=[[[NSOpenPanelBrowser alloc] initWithPanel:self] autorelease];
   NSView *fields=[self _fieldsOfWidth:720-160 name:name tags:tags labels:80 field:230];
   NSButton *newFolder=nil;
   NSView *content;

   objc_setAssociatedObject(self,&browserKey,browser,OBJC_ASSOCIATION_RETAIN);
   _wherePopUp=nil;
   if(_canCreateDirectories) {
      newFolder=[self _button:panelText(@"New Folder") frame:NSMakeRect(0,0,100,26) action:@selector(_newFolder:) key:@""];
      [newFolder sizeToFit];
      [newFolder setFrameSize:NSMakeSize(MAX(100,NSWidth([newFolder frame])+12),26)];
   }
   content=[browser contentViewWithHeader:fields barButton:[self _disclosureButton:YES] leftButton:newFolder
      accessory:_accessoryView message:_message prompt:[_prompt length] ? _prompt : panelText(@"Save") multiple:NO];
   [browser goToFolder:[_directory length] ? _directory : NSHomeDirectory()];
   return content;
}

-(void)_buildPanelWithName:(NSString *)name tags:(NSString *)tags {
   BOOL expanded=[self _isExpanded];
   NSView *content;

   [self _setPanelTitle:[_dialogTitle length] ? _dialogTitle : panelText(@"Save")];
   objc_setAssociatedObject(self,&browserKey,nil,OBJC_ASSOCIATION_RETAIN);
   if(![self isSheet]) {
      [self setStyleMask:NSTitledWindowMask|(expanded ? NSResizableWindowMask : 0)|NSWindowStyleMaskFullSizeContentView];
      [self setTitleVisibility:NSWindowTitleHidden];
      [self setTitlebarAppearsTransparent:YES];
      if([self respondsToSelector:@selector(_setTitlebarHeight:)])
         [self _setTitlebarHeight:kSaveBar];
      for(NSWindowButton b=NSWindowCloseButton;b<=NSWindowZoomButton;b++)
         [[self standardWindowButton:b] setHidden:YES];
   }
   content=expanded ? [self _expandedViewWithName:name tags:tags] : [self _compactViewWithName:name tags:tags];
   NSSize size=[content frame].size;
   [self setContentView:content];
   [self setContentSize:size];
   [self setMinSize:expanded ? NSMakeSize(560,360) : [self frame].size];
}

/* The panel's content, for this run. */
-(void)_buildSavePanel {
   [self _buildPanelWithName:[_filename lastPathComponent] tags:nil];
   [self center];
}

/* The window's own title (setTitle: keeps the dialog's, as the API has it). */
-(void)_setPanelTitle:(NSString *)title {
   [super setTitle:title];
}

/* The name chosen, without its extension (as the reference's). */
-(void)_selectBaseName {
   NSString *name=[_nameField stringValue];
   NSText *editor=[_nameField currentEditor];
   if(editor!=nil)
      [editor setSelectedRange:NSMakeRange(0,[[name stringByDeletingPathExtension] length])];
}

-(void)_selectName {
   [_nameField selectText:nil];
   [self _selectBaseName];
   /* Again once the panel is key (selecting all as it becomes so). */
   [self performSelector:@selector(_selectBaseName) withObject:nil afterDelay:0];
}

-(NSInteger)_runSavePanel {
   [self _buildSavePanel];
   [self makeKeyAndOrderFront:nil];
   [self makeFirstResponder:_nameField];
   [self _selectName];
   int result=[NSApp runModalForWindow:self];
   [self orderOut:nil];
   return result;
}

-(NSString *)nameFieldStringValue {
   return _nameField ? [_nameField stringValue] : [_filename lastPathComponent];
}

-(void)setNameFieldStringValue:(NSString *)value {
   [self _setFilename:[_directory stringByAppendingPathComponent:value ?: @""]];
   [_nameField setStringValue:value ?: @""];
}

-(NSString *)nameFieldLabel {
   return _nameFieldLabel;
}

-(void)setNameFieldLabel:(NSString *)value {
   value=[value copy];
   [_nameFieldLabel release];
   _nameFieldLabel=value;
}

-(NSURL *)directoryURL {
   return [_directory length] ? [NSURL fileURLWithPath:_directory isDirectory:YES] : nil;
}

-(void)setDirectoryURL:(NSURL *)url {
   if([url isFileURL])
      [self setDirectory:[url path]];
}

-(NSArray *)allowedFileTypes {
   return _allowedFileTypes;
}

/* Content types (API 20): kept beside the panel (an associated object, so
   the class's layout does not change), and the panel filters by their
   preferred filename extensions, as it does by allowedFileTypes.
   UniformTypeIdentifiers is not linked: the types answer by message. */
static char allowedContentTypesKey;

-(NSArray *)allowedContentTypes {
   NSArray *types=objc_getAssociatedObject(self,&allowedContentTypesKey);
   return types!=nil ? types : [NSArray array];
}

-(void)setAllowedContentTypes:(NSArray *)types {
   NSMutableArray *extensions=[NSMutableArray array];

   objc_setAssociatedObject(self,&allowedContentTypesKey,types,OBJC_ASSOCIATION_COPY);
   for(id type in types){
      NSString *extension=[type preferredFilenameExtension];
      if(extension!=nil)
         [extensions addObject:extension];
   }
   [self setAllowedFileTypes:[types count] ? extensions : nil];
}

-(BOOL)canCreateDirectories {
   return _canCreateDirectories;
}

-(BOOL)allowsOtherFileTypes {
   return _allowsOtherFileTypes;
}

/* The panel ready to run (its controls built) and what takes the
   focus in it. */
-(void)_preparePanel {
   [self _buildSavePanel];
}

-(NSResponder *)_panelFirstResponder {
   return _nameField;
}

/* Ends the panel: its sheet, or its modal session. */
-(void)_finishPanelWithCode:(NSInteger)code {
   if([self isSheet])
      [NSApp endSheet:self returnCode:code];
   else
      [NSApp stopModalWithCode:code];
}

static char sheetHandlerKey, sheetStyleKey;

/* A sheet on the window (as the reference's), the handler told when it
   ends; without a window, a modal panel. */
-(void)beginSheetModalForWindow:(NSWindow *)window completionHandler:(void (^)(NSInteger result))handler {
   NSResponder *responder;

   if(window==nil){
      NSInteger result=[self runModal];
      if(handler!=nil)
         handler(result);
      return;
   }
   [self _preparePanel];
   objc_setAssociatedObject(self,&sheetHandlerKey,handler,OBJC_ASSOCIATION_COPY);
   objc_setAssociatedObject(self,&sheetStyleKey,[NSNumber numberWithUnsignedInteger:[self styleMask]],OBJC_ASSOCIATION_RETAIN);
   [self setStyleMask:NSDocModalWindowMask];
   [self retain];
   [NSApp beginSheet:self modalForWindow:window modalDelegate:self didEndSelector:@selector(_panelSheetDidEnd:returnCode:contextInfo:) contextInfo:NULL];
   responder=[self _panelFirstResponder];
   [self makeFirstResponder:responder];
   if(responder==_nameField)
      [self _selectName];
   else if([responder respondsToSelector:@selector(selectText:)])
      [(NSTextField *)responder selectText:nil];
}

-(void)_panelSheetDidEnd:(NSWindow *)sheet returnCode:(NSInteger)code contextInfo:(void *)info {
   void (^handler)(NSInteger)=[objc_getAssociatedObject(self,&sheetHandlerKey) retain];
   NSNumber *style=objc_getAssociatedObject(self,&sheetStyleKey);

   [self orderOut:nil];
   if(style!=nil)
      [self setStyleMask:[style unsignedIntegerValue]];
   objc_setAssociatedObject(self,&sheetHandlerKey,nil,OBJC_ASSOCIATION_COPY);
   if(handler!=nil)
      handler(code);
   [handler release];
   [self autorelease];
}

-(void)beginWithCompletionHandler:(void (^)(NSInteger result))handler {
   [self beginSheetModalForWindow:nil completionHandler:handler];
}

-(NSString *)directory {
   return _directory;
}

-(BOOL)treatsFilePackagesAsDirectories {
   return _treatsFilePackagesAsDirectories;
}

static char disclosedKey;

/* Whether the accessory view shows: it always does here; the value is
   kept as set. */
-(BOOL)isAccessoryViewDisclosed {
   NSNumber *value=objc_getAssociatedObject(self,&disclosedKey);
   return value!=nil?[value boolValue]:YES;
}

-(void)setAccessoryViewDisclosed:(BOOL)disclosed {
   objc_setAssociatedObject(self,&disclosedKey,[NSNumber numberWithBool:disclosed],OBJC_ASSOCIATION_RETAIN);
}

-(NSView *)accessoryView {
   return _accessoryView;
}

-(void)setTitle:(NSString *)title {
   title=[title copy];
   [_dialogTitle release];
   _dialogTitle=title;
}

-(void)setDirectory:(NSString *)directory {
   directory=[directory copy];
   [_directory release];
   _directory=directory;
}

-(void)setRequiredFileType:(NSString *)type {
	@synchronized(self)
	{
		type=[type copy];
		[_requiredFileType release];
		_requiredFileType=type;
	}
}

-(NSString*)requiredFileType
{
   id ret=nil;
	@synchronized(self)
	{
		ret=[[_requiredFileType copy] autorelease];
	}
   return ret;
}

-(void)setMessage:(NSString*)message;
{
	@synchronized(self)
	{
		if(_message!=message)
		{
			[_message release];
			_message=[message copy];
		}
	}
}

-(NSString*)message;
{
   id ret=nil;
	@synchronized(self)
	{
		ret=[[_message copy] autorelease];
	}
   return ret;
}

-(void)setPrompt:(NSString*)prompt;
{
	@synchronized(self)
	{
		if(_prompt!=prompt)
		{
			[_prompt release];
			_prompt=[prompt copy];
		}
	}
}

-(NSString*)prompt;
{
	id ret=nil;
	@synchronized(self)
	{
		ret=[[_prompt copy] autorelease];
	}
	return ret;
}


-(void)setTreatsFilePackagesAsDirectories:(BOOL)flag {
   _treatsFilePackagesAsDirectories=flag;
}

-(void)setAccessoryView:(NSView *)view {
   view=[view retain];
   [_accessoryView release];
   _accessoryView=view;
}

-(void)setCanCreateDirectories:(BOOL)value {
   _canCreateDirectories=value;
}

-(void)setAllowedFileTypes:(NSArray *)value {
   value=[value copy];
   [_allowedFileTypes release];
   _allowedFileTypes=value;
}

-(void)setAllowsOtherFileTypes:(BOOL)value {
   _allowsOtherFileTypes=value;
}

- (void)beginSheetForDirectory:(NSString *)path
						  file:(NSString *)name 
				modalForWindow:(NSWindow *)docWindow
				 modalDelegate:(id)modalDelegate 
				didEndSelector:(SEL)didEndSelector 
				   contextInfo:(void *)contextInfo
{
	id inv=[NSInvocation invocationWithMethodSignature:[self methodSignatureForSelector:@selector(_background_beginSheetForDirectory:file:modalForWindow:modalDelegate:didEndSelector:contextInfo:)]];
	[inv setTarget:self];
	[inv setSelector:@selector(_background_beginSheetForDirectory:file:modalForWindow:modalDelegate:didEndSelector:contextInfo:)];
	[inv setArgument:&path atIndex:2];
	[inv setArgument:&name atIndex:3];
	[inv setArgument:&docWindow atIndex:4];
	[inv setArgument:&modalDelegate atIndex:5];
	[inv setArgument:&didEndSelector atIndex:6];
	[inv setArgument:&contextInfo atIndex:7];
	[inv retainArguments];
	[inv performSelectorInBackground:@selector(invoke) withObject:nil];
}

- (void)_selector_savePanelDidEnd:(NSSavePanel *)sheet returnCode:(NSInteger)returnCode  contextInfo:(void  *)contextInfo;
{
	
}

- (void)_background_beginSheetForDirectory:(NSString *)path
									  file:(NSString *)name 
							modalForWindow:(NSWindow *)docWindow
							 modalDelegate:(id)modalDelegate 
							didEndSelector:(SEL)didEndSelector 
							   contextInfo:(void *)contextInfo
{
	id pool=[NSAutoreleasePool new];
	int ret=[self runModalForDirectory:path file:name];
   
	id inv=[NSInvocation invocationWithMethodSignature:[self methodSignatureForSelector:@selector(_selector_savePanelDidEnd:returnCode:contextInfo:)]];
	
	[inv setTarget:modalDelegate];
	[inv setSelector:didEndSelector];
	[inv setArgument:&self atIndex:2];
	[inv setArgument:&ret atIndex:3];
	[inv setArgument:&contextInfo atIndex:4];
	[inv retainArguments];
	
	[inv performSelectorOnMainThread:@selector(invoke) withObject:nil waitUntilDone:YES];
   [pool release];
}


static char showsHiddenFilesKey;
-(BOOL)showsHiddenFiles {
   id value=objc_getAssociatedObject(self,&showsHiddenFilesKey);
   return (value!=nil)?[value boolValue]:NO;
}
-(void)setShowsHiddenFiles:(BOOL)value {
   objc_setAssociatedObject(self,&showsHiddenFilesKey,[NSNumber numberWithBool:value],OBJC_ASSOCIATION_RETAIN);
}

static char canSelectHiddenExtensionKey, extensionHiddenKey;
-(BOOL)canSelectHiddenExtension {
   return [objc_getAssociatedObject(self,&canSelectHiddenExtensionKey) boolValue];
}
-(void)setCanSelectHiddenExtension:(BOOL)value {
   objc_setAssociatedObject(self,&canSelectHiddenExtensionKey,[NSNumber numberWithBool:value],OBJC_ASSOCIATION_RETAIN);
}
-(BOOL)isExtensionHidden {
   return [objc_getAssociatedObject(self,&extensionHiddenKey) boolValue];
}
-(void)setExtensionHidden:(BOOL)value {
   objc_setAssociatedObject(self,&extensionHiddenKey,[NSNumber numberWithBool:value],OBJC_ASSOCIATION_RETAIN);
}

static char showsTagFieldKey, tagNamesKey;
-(BOOL)showsTagField {
   return [objc_getAssociatedObject(self,&showsTagFieldKey) boolValue];
}
-(void)setShowsTagField:(BOOL)value {
   objc_setAssociatedObject(self,&showsTagFieldKey,[NSNumber numberWithBool:value],OBJC_ASSOCIATION_RETAIN);
}
-(NSArray *)tagNames {
   return objc_getAssociatedObject(self,&tagNamesKey);
}
-(void)setTagNames:(NSArray *)value {
   objc_setAssociatedObject(self,&tagNamesKey,value,OBJC_ASSOCIATION_COPY);
}

@end
