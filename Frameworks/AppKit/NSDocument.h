/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/Foundation.h>
#import <AppKit/NSUserInterfaceValidation.h>

@class NSTimer, NSWindow, NSWindowController, NSSavePanel, NSMenuItem, NSFileWrapper, NSPrintOperation, NSPrintInfo, NSPageLayout, NSView;

typedef enum {
    NSChangeDone,
    NSChangeUndone,
    NSChangeCleared,
    NSChangeReadOtherContents,
    NSChangeAutosaved,
    NSChangeRedone = 5,
    NSChangeDiscardable = 256,
} NSDocumentChangeType;

typedef enum {
    NSSaveOperation,
    NSSaveAsOperation,
    NSSaveToOperation,
    NSAutosaveElsewhereOperation = 3,
    NSAutosaveInPlaceOperation = 4,
    NSAutosaveAsOperation = 5,
    NSAutosaveOperation = NSAutosaveElsewhereOperation,
} NSSaveOperationType;

@interface NSDocument : NSObject <NSUserInterfaceValidations> {
    NSMutableArray *_windowControllers;
    NSURL *_fileURL;
    NSString *_fileType;
    NSDate *_fileModificationDate;
    NSString *_lastComponentOfFileName;
    NSURL *_autosavedContentsFileURL;
    NSPrintInfo *_printInfo;
    int _changeCount;
    unsigned _untitledNumber;
    NSUndoManager *_undoManager;
    BOOL _hasUndoManager;
    NSMutableArray *_activeEditors; // registered via NSEditorRegistration
    BOOL _hasUnautosavedChanges;
    NSTimer *_autosaveTimer;
    NSDate *_lastVersionDate;
    NSString *_openedVersionIdentifier;
}

+ (NSArray *)readableTypes;
+ (NSArray *)writableTypes;

+ (BOOL)isNativeType:(NSString *)type;

- init;
- initWithType:(NSString *)type error:(NSError **)error;
- initWithContentsOfURL:(NSURL *)url ofType:(NSString *)type error:(NSError **)error;
- initForURL:(NSURL *)url withContentsOfURL:(NSURL *)contentsURL ofType:(NSString *)type error:(NSError **)error;

@property (strong) NSURL *autosavedContentsFileURL;
@property (strong) NSDate *fileModificationDate;
@property (strong) NSURL *fileURL;
@property (strong) NSPrintInfo *printInfo;
@property (copy) NSString *fileType;
@property BOOL hasUndoManager;
@property (strong) NSUndoManager *undoManager;

- (void)setAutosavedContentsFileURL:(NSURL *)url;
- (void)setFileModificationDate:(NSDate *)value;
- (void)setFileURL:(NSURL *)url;
- (void)setPrintInfo:(NSPrintInfo *)value;
- (void)setFileType:(NSString *)value;
- (void)setHasUndoManager:(BOOL)value;
- (void)setUndoManager:(NSUndoManager *)value;

@property (readonly) BOOL hasUnautosavedChanges;
@property (readonly, strong) NSString *autosavingFileType;

- (void)setLastComponentOfFileName:(NSString *)name;

@property (readonly, strong) NSString *windowNibName;
- (void)setWindow:(NSWindow *)window;
- (void)windowControllerDidLoadNib:(NSWindowController *)controller;
- (void)windowControllerWillLoadNib:(NSWindowController *)controller;

- (void)showWindows;
- (void)makeWindowControllers;
@property (readonly, strong) NSArray *windowControllers;
- (void)addWindowController:(NSWindowController *)controller;
- (void)removeWindowController:(NSWindowController *)controller;

@property (readonly, strong) NSString *displayName;
@property (readonly, strong) NSWindow *windowForSheet;

@property (readonly, getter=isDocumentEdited) BOOL documentEdited;
- (void)updateChangeCount:(NSDocumentChangeType)changeType;

- (BOOL)readFromData:(NSData *)data ofType:(NSString *)type error:(NSError **)error;
- (BOOL)readFromFileWrapper:(NSFileWrapper *)fileWrapper ofType:(NSString *)type error:(NSError **)error;
- (BOOL)readFromURL:(NSURL *)url ofType:(NSString *)type error:(NSError **)error;
- (BOOL)revertToContentsOfURL:(NSURL *)ul ofType:(NSString *)type error:(NSError **)error;

- (NSData *)dataOfType:(NSString *)type error:(NSError **)error;
- (NSFileWrapper *)fileWrapperOfType:(NSString *)type error:(NSError **)error;

- (BOOL)writeToURL:(NSURL *)url ofType:(NSString *)type error:(NSError **)error;
- (BOOL)writeToURL:(NSURL *)url ofType:(NSString *)type forSaveOperation:(NSSaveOperationType)operation originalContentsURL:(NSURL *)contentsURL error:(NSError **)error;
- (BOOL)writeSafelyToURL:(NSURL *)url ofType:(NSString *)type forSaveOperation:(NSSaveOperationType)operation error:(NSError **)error;
- (NSDictionary *)fileAttributesToWriteToURL:(NSURL *)url ofType:(NSString *)type forSaveOperation:(NSSaveOperationType)operation originalContentsURL:(NSURL *)contentsURL error:(NSError **)error;

@property (readonly) BOOL keepBackupFile;

- (void)autosaveDocumentWithDelegate:delegate didAutosaveSelector:(SEL)selector contextInfo:(void *)info;

- (NSError *)willPresentError:(NSError *)error;
- (BOOL)presentError:(NSError *)error;
- (void)presentError:(NSError *)error modalForWindow:(NSWindow *)window delegate:delegate didPresentSelector:(SEL)selector contextInfo:(void *)info;

- (NSArray *)writableTypesForSaveOperation:(NSSaveOperationType)operation;
@property (readonly) BOOL shouldRunSavePanelWithAccessoryView;
- (BOOL)prepareSavePanel:(NSSavePanel *)panel;
@property (readonly) BOOL fileNameExtensionWasHiddenInLastRunSavePanel;
@property (readonly, strong) NSString *fileTypeFromLastRunSavePanel;
- (void)runModalSavePanelForSaveOperation:(NSSaveOperationType)operation delegate:delegate didSaveSelector:(SEL)selector contextInfo:(void *)info;
- (void)saveDocumentWithDelegate:delegate didSaveSelector:(SEL)selector contextInfo:(void *)info;
- (BOOL)saveToURL:(NSURL *)url ofType:(NSString *)type forSaveOperation:(NSSaveOperationType)operation error:(NSError **)error;

/* Autosaving and versions. */
+ (BOOL)autosavesInPlace;
+ (BOOL)preservesVersions;
+ (BOOL)autosavesDrafts;
- (void)scheduleAutosaving;
- (void)autosaveWithImplicitCancellability:(BOOL)autosavingIsImplicitlyCancellable
    completionHandler:(void (^)(NSError *errorOrNil))completionHandler;
- (void)browseDocumentVersions:(id)sender;
- (void)saveToURL:(NSURL *)url ofType:(NSString *)type forSaveOperation:(NSSaveOperationType)operation delegate:delegate didSaveSelector:(SEL)selector contextInfo:(void *)info;

- (BOOL)preparePageLayout:(NSPageLayout *)pageLayout;
- (BOOL)shouldChangePrintInfo:(NSPrintInfo *)printInfo;
- (void)runModalPageLayoutWithPrintInfo:(NSPrintInfo *)printInfo delegate:delegate didRunSelector:(SEL)selector contextInfo:(void *)info;
- (void)runModalPrintOperation:(NSPrintOperation *)printOperation delegate:delegate didRunSelector:(SEL)selector contextInfo:(void *)info;
- (NSPrintOperation *)printOperationWithSettings:(NSDictionary *)settings error:(NSError **)error;
- (void)printDocumentWithSettings:(NSDictionary *)settings showPrintPanel:(BOOL)showPanel delegate:delegate didPrintSelector:(SEL)selector contextInfo:(void *)info;

- (void)close;
- (void)canCloseDocumentWithDelegate:delegate shouldCloseSelector:(SEL)selector contextInfo:(void *)info;
- (void)shouldCloseWindowController:(NSWindowController *)controller delegate:delegate shouldCloseSelector:(SEL)selector contextInfo:(void *)info;

- (void)revertDocumentToSaved:sender;
- (void)saveDocument:sender;
- (void)saveDocumentAs:sender;
- (void)saveDocumentTo:sender;
- (void)printDocument:sender;
- (void)runPageLayout:sender;

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item;

- (void)objectDidBeginEditing:editor;
- (void)objectDidEndEditing:editor;

// deprecated

- (BOOL)validateMenuItem:(NSMenuItem *)item;
@property (readonly) BOOL canCloseDocument;
- (NSData *)dataRepresentationOfType:(NSString *)type;
- (NSDictionary *)fileAttributesToWriteToFile:(NSString *)path ofType:(NSString *)type saveOperation:(NSSaveOperationType)operation;
@property (copy) NSString *fileName;
- (NSString *)fileNameFromRunningSavePanelForSaveOperation:(NSSaveOperationType)operation;
- (NSFileWrapper *)fileWrapperRepresentationOfType:(NSString *)type;
- initWithContentsOfFile:(NSString *)path ofType:(NSString *)type;
- initWithContentsOfURL:(NSURL *)url ofType:(NSString *)type;
- (BOOL)loadDataRepresentation:(NSData *)data ofType:(NSString *)type;
- (BOOL)loadFileWrapperRepresentation:(NSFileWrapper *)wrapper ofType:(NSString *)type;
- (void)printShowingPrintPanel:(BOOL)flag;
- (BOOL)readFromFile:(NSString *)path ofType:(NSString *)type;
- (BOOL)readFromURL:(NSURL *)url ofType:(NSString *)type;
- (BOOL)revertToSavedFromFile:(NSString *)path ofType:(NSString *)type;
- (BOOL)revertToSavedFromURL:(NSURL *)url ofType:(NSString *)type;
- (NSInteger)runModalSavePanel:(NSSavePanel *)savePanel withAccessoryView:(NSView *)accessoryView;
- (NSInteger)runModalPageLayoutWithPrintInfo:(NSPrintInfo *)printInfo;
- (void)setFileName:(NSString *)path;
- (void)saveToFile:(NSString *)path saveOperation:(NSSaveOperationType)operation delegate:delegate didSaveSelector:(SEL)selector contextInfo:(void *)info;
- (BOOL)shouldCloseWindowController:(NSWindowController *)controller;
- (BOOL)writeToFile:(NSString *)path ofType:(NSString *)type;
- (BOOL)writeToFile:(NSString *)path ofType:(NSString *)type originalFile:(NSString *)original saveOperation:(NSSaveOperationType)operation;
- (BOOL)writeToURL:(NSURL *)url ofType:(NSString *)type;
- (BOOL)writeWithBackupToFile:(NSString *)path ofType:(NSString *)type saveOperation:(NSSaveOperationType)operation;

@end
