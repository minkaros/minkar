/* Copyright (c) 2006-2007 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/Foundation.h>

@class NSPrintInfo, NSPrintPanel, NSView, NSGraphicsContext, NSWindow;

@interface NSPrintOperation : NSObject {
    NSView *_view;
    NSPrintInfo *_printInfo;
    NSView *_accessoryView;
    NSPrintPanel *_printPanel;
    BOOL _showsPrintPanel;
    int _currentPage;
    NSGraphicsContext *_context;
    NSRect _insideRect;
    NSMutableData *_mutableData;
    int _type;
    BOOL _showsPrintProgressPanel;
}

@property (class, strong) NSPrintOperation *currentOperation;
+ (void)setCurrentOperation:(NSPrintOperation *)operation;

+ (NSPrintOperation *)printOperationWithView:(NSView *)view;
+ (NSPrintOperation *)printOperationWithView:(NSView *)view printInfo:(NSPrintInfo *)printInfo;
+ (NSPrintOperation *)PDFOperationWithView:(NSView *)view insideRect:(NSRect)rect toData:(NSMutableData *)data;
+ (NSPrintOperation *)PDFOperationWithView:(NSView *)view insideRect:(NSRect)rect toData:(NSMutableData *)data printInfo:(NSPrintInfo *)printInfo;
+ (NSPrintOperation *)EPSOperationWithView:(NSView *)view insideRect:(NSRect)rect toData:(NSMutableData *)data;
+ (NSPrintOperation *)EPSOperationWithView:(NSView *)view insideRect:(NSRect)rect toData:(NSMutableData *)data printInfo:(NSPrintInfo *)printInfo;

@property (readonly, getter=isCopyingOperation) BOOL copyingOperation;

- (void)setAccessoryView:(NSView *)view;

@property (readonly, strong) NSView *view;
@property (readonly, strong) NSPrintInfo *printInfo;
@property (readonly, strong) NSPrintPanel *printPanel;
@property BOOL showsPrintPanel;
- (void)setShowsPrintPanel:(BOOL)flag;

@property BOOL showsProgressPanel;
- (void)setShowsProgressPanel:(BOOL)flag;

@property (readonly) NSInteger currentPage;

- (NSGraphicsContext *)createContext;
- (void)destroyContext;

- (BOOL)runOperation;

@end

/* Minkar: the operation run as a sheet of a window; the delegate's
   selector is called with whether it succeeded (API 10.0). */
@interface NSPrintOperation (NSPrintOperationJobTitle)
/* The print job's title (API 10.5); nil: the view's window's title. */
@property (copy) NSString *jobTitle;
@end

@interface NSPrintOperation (MinkarSheet)
- (void)runOperationModalForWindow:(NSWindow *)docWindow delegate:(id)delegate didRunSelector:(SEL)didRunSelector contextInfo:(void *)contextInfo;
@end
