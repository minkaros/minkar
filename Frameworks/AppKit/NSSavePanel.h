/* Copyright (c) 2006-2007 Christopher J. W. Lloyd <cjwl@objc.net>
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <AppKit/NSPanel.h>

@class NSView, NSTextField, NSPopUpButton, NSButton;

enum {
    NSFileHandlingPanelCancelButton = NSCancelButton,
    NSFileHandlingPanelOKButton = NSOKButton,
};

@class UTType;

@interface NSSavePanel : NSPanel {
    NSString *_dialogTitle;

    NSString *_filename;
    NSString *_directory;
    NSString *_requiredFileType;
    NSString *_message;
    NSString *_prompt;

    BOOL _treatsFilePackagesAsDirectories;
    NSView *_accessoryView;

    /* Minkar's panel: built when it runs. */
    NSArray *_allowedFileTypes;
    BOOL _canCreateDirectories;
    BOOL _allowsOtherFileTypes;
    NSString *_nameFieldLabel;
    NSTextField *_nameField;
    NSPopUpButton *_wherePopUp;
    NSArray *_whereFolders;
}

+ (NSSavePanel *)savePanel;

@property (readonly, strong) NSURL *URL;
@property (readonly, strong) NSString *filename;

- (NSModalResponse)runModalForDirectory:(NSString *)directory file:(NSString *)file;
- (NSModalResponse)runModal;

@property (copy) NSString *directory;
@property BOOL treatsFilePackagesAsDirectories;
@property (strong) NSView *accessoryView;
@property (getter=isAccessoryViewDisclosed) BOOL accessoryViewDisclosed;

- (void)setTitle:(NSString *)title;

- (void)setDirectory:(NSString *)directory;

- (void)setRequiredFileType:(NSString *)type;
- (void)setTreatsFilePackagesAsDirectories:(BOOL)flag;

- (void)setAccessoryView:(NSView *)view;
- (void)setCanCreateDirectories:(BOOL)value;
- (void)setAllowedFileTypes:(NSArray *)value;
- (void)setAllowsOtherFileTypes:(BOOL)value;

@property (copy) NSString *nameFieldStringValue;
- (void)setNameFieldStringValue:(NSString *)value;
@property (copy) NSString *nameFieldLabel;
- (void)setNameFieldLabel:(NSString *)value;
@property (strong) NSURL *directoryURL;
- (void)setDirectoryURL:(NSURL *)url;
@property (strong) NSArray *allowedFileTypes;
@property (copy) NSArray<UTType *> *allowedContentTypes API_AVAILABLE(macos(11.0));
@property BOOL canCreateDirectories;
@property BOOL allowsOtherFileTypes;

- (void)beginSheetModalForWindow:(NSWindow *)window completionHandler:(void (^)(NSModalResponse result))handler;
- (void)beginWithCompletionHandler:(void (^)(NSInteger result))handler;

- (void)setMessage:(NSString *)message;
@property (copy) NSString *message;

- (void)setPrompt:(NSString *)message;
@property (copy) NSString *prompt;

- (void)beginSheetForDirectory:(NSString *)path
                          file:(NSString *)name
                modalForWindow:(NSWindow *)docWindow
                 modalDelegate:(id)modalDelegate
                didEndSelector:(SEL)didEndSelector
                   contextInfo:(void *)contextInfo;
@property BOOL showsHiddenFiles;
/* Minkar shows every file's extension: these are kept, and change nothing. */
@property BOOL canSelectHiddenExtension;
@property (getter=isExtensionHidden) BOOL extensionHidden;
/* Minkar has no file tags: the tag field is never shown, and these are
   kept and change nothing (API 10.12). */
@property BOOL showsTagField;
@property (copy) NSArray<NSString *> *tagNames;

- (void)ok:(id)sender;
- (void)cancel:(id)sender;

@end

/* Minkar: the formal delegate protocol (API 10.6). */
@protocol NSOpenSavePanelDelegate <NSObject>
@optional
- (BOOL)panel:(id)sender shouldEnableURL:(NSURL *)url;
- (BOOL)panel:(id)sender validateURL:(NSURL *)url error:(NSError **)outError;
- (void)panel:(id)sender didChangeToDirectoryURL:(NSURL *)url;
- (NSString *)panel:(id)sender userEnteredFilename:(NSString *)filename confirmed:(BOOL)okFlag;
- (void)panel:(id)sender willExpand:(BOOL)expanding;
- (void)panelSelectionDidChange:(id)sender;

@end
