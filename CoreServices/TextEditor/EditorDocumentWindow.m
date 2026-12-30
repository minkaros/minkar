/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * The text editor's document window: the text in a scrolling text view, the file's
 * name as the title (with a mark while there are unsaved changes), and a
 * question before unsaved changes are lost. A file keeps its encoding
 * (UTF-8 or UTF-16 by their byte order mark, UTF-8 when it is valid, else
 * Latin-1), its byte order mark and its line endings (LF, CRLF or CR; LF in
 * the window); Save As chooses both (Atlas.md, A2). An RTF file (by its
 * extension, or its first bytes) is rich text, saved as RTF; Make Rich
 * Text and Make Plain Text change a document's kind (plain text loses its
 * formatting, after a question), as on the reference.
 */

#import "EditorDocumentWindow.h"
#import "EditorFormatBar.h"
#import "EditorTabBar.h"
#import "EditorColors.h"
#include <os/log.h>
#include <string.h>

@interface NSWindow (MinkarTitlebar)
- (void)_setTitlebarHeight:(CGFloat)height;
@end

/* The title bar: 39 points, the documents' tabs in it; under it, the
   formatting bar. */
static const CGFloat kBarHeight = EditorTabBarHeight, kBarsHeight = EditorTabBarHeight + EditorFormatBarHeight;

@interface EditorDocumentWindow () <NSTextViewDelegate, NSWindowDelegate>
@end

@implementation EditorDocumentWindow {
    NSWindow *_window;
    NSTextView *_text;
    EditorFormatBar *_bar;
    EditorTabBar *_tabs;
    NSURL *_fileURL;
    NSString *_untitledName;
    NSStringEncoding _encoding;
    BOOL _byteOrderMark;        /* UTF-8's, kept when the file had it */
    NSString *_lineEnding;      /* @"\n", @"\r\n" or @"\r" */
    NSPopUpButton *_encodingChoice, *_lineEndingChoice;   /* Save As */
    BOOL _rich;                 /* RTF */
    NSString *_pendingDirectory;  /* where Save As starts, after a change of kind */
    BOOL _edited;
}

/* The encodings offered, as Save As lists them. */
static NSArray<NSArray *> *encodings(void)
{
    return @[ @[ @"Unicode (UTF-8)", @(NSUTF8StringEncoding) ],
              @[ @"Unicode (UTF-16)", @(NSUTF16StringEncoding) ],
              @[ @"Western (ISO Latin 1)", @(NSISOLatin1StringEncoding) ],
              @[ @"Western (Windows Latin 1)", @(NSWindowsCP1252StringEncoding) ] ];
}

static NSArray<NSArray *> *lineEndings(void)
{
    return @[ @[ @"LF (Unix)", @"\n" ], @[ @"CRLF (Windows)", @"\r\n" ], @[ @"CR", @"\r" ] ];
}

/* The text of a file's bytes: its encoding by its byte order mark, else
   UTF-8 when valid, else Latin-1 (every byte is one of its characters). */
static NSString *decode(NSData *data, NSStringEncoding *encoding, BOOL *bom)
{
    const unsigned char *b = [data bytes];
    NSUInteger n = [data length];

    *bom = NO;
    if (n >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) {
        *encoding = NSUTF8StringEncoding;
        *bom = YES;
        return [[NSString alloc] initWithData:[data subdataWithRange:NSMakeRange(3, n - 3)]
                                     encoding:NSUTF8StringEncoding];
    }
    if (n >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
        *encoding = NSUTF16StringEncoding;
        return [[NSString alloc] initWithData:data encoding:NSUTF16StringEncoding];
    }
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (text != nil) {
        *encoding = NSUTF8StringEncoding;
        return text;
    }
    *encoding = NSISOLatin1StringEncoding;
    return [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
}

/* The first line ending's kind (LF with none), and the text with LF. */
static NSString *lineEndingOf(NSString *text)
{
    NSRange r = [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\r\n"]];

    if (r.location == NSNotFound || [text characterAtIndex:r.location] == '\n')
        return @"\n";
    if (r.location + 1 < [text length] && [text characterAtIndex:r.location + 1] == '\n')
        return @"\r\n";
    return @"\r";
}

static NSString *withLF(NSString *text)
{
    text = [text stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    return [text stringByReplacingOccurrencesOfString:@"\r" withString:@"\n"];
}

- (void)makeWindowWithText:(id)text
{
    NSRect visible = [[NSScreen mainScreen] visibleFrame];

    /* No display yet (the computer started without one): a screen of the
       usual size to place it on, or the window had a negative size and
       never showed. */
    if (NSIsEmptyRect(visible))
        visible = NSMakeRect(0, 0, 1024, 768);
    /* Wide enough for every formatting control in the bar. */
    NSRect frame = NSMakeRect(0, 0, MIN(780, NSWidth(visible) - 80), MIN(480 + kBarsHeight, NSHeight(visible) - 80));

    _window = [[NSWindow alloc] initWithContentRect:frame
        styleMask:NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask | NSResizableWindowMask
                  | NSWindowStyleMaskFullSizeContentView
          backing:NSBackingStoreBuffered defer:NO];
    [_window setReleasedWhenClosed:NO];
    [_window setMinSize:NSMakeSize(320, 160 + kBarsHeight)];
    [_window setTitleVisibility:NSWindowTitleHidden];
    [_window setTitlebarAppearsTransparent:YES];
    if ([_window respondsToSelector:@selector(_setTitlebarHeight:)])
        [_window _setTitlebarHeight:kBarHeight];
    [_window setDelegate:self];
    /* Centered the first time; then where the last window was left
       (moved, resized or closed), as on the reference; steps down and
       right while another window is there. */
    if (![_window setFrameUsingName:@"Text Editor Window"])
        [_window center];
    for (BOOL moved = YES; moved; ) {
        moved = NO;
        for (NSWindow *other in [NSApp windows])
            if (other != _window && [other isVisible] && NSEqualPoints([other frame].origin, [_window frame].origin)) {
                [_window setFrameTopLeftPoint:[_window cascadeTopLeftFromPoint:NSMakePoint(NSMinX([_window frame]), NSMaxY([_window frame]))]];
                moved = YES;
                break;
            }
    }

    NSView *content = [[NSView alloc] initWithFrame:[[_window contentView] bounds]];
    NSRect bounds = [content bounds];
    NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, NSWidth(bounds), NSHeight(bounds) - kBarsHeight)];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSNoBorder];
    [scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    NSSize size = [scroll contentSize];
    _text = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
    [_text setMinSize:NSMakeSize(0, size.height)];
    [_text setMaxSize:NSMakeSize(FLT_MAX, FLT_MAX)];
    [_text setVerticallyResizable:YES];
    [_text setHorizontallyResizable:NO];
    [_text setAutoresizingMask:NSViewWidthSizable];
    [[_text textContainer] setContainerSize:NSMakeSize(size.width, FLT_MAX)];
    [[_text textContainer] setWidthTracksTextView:YES];
    [_text setRichText:_rich];
    [_text setUsesFontPanel:_rich];
    [_text setUsesRuler:_rich];
    [_text setAllowsUndo:YES];
    /* The appearance's page and ink: dark in the dark appearance (the
       System colours, which change with it). */
    [_text setBackgroundColor:[NSColor textBackgroundColor]];
    [_text setInsertionPointColor:[NSColor textColor]];
    if (!_rich)
        [_text setTextColor:[NSColor textColor]];
    if (_rich && [text isKindOfClass:[NSAttributedString class]]) {
        [[_text textStorage] setAttributedString:(NSAttributedString *)text];
        /* Typing at the start takes the text's formatting there. */
        if ([(NSAttributedString *)text length] > 0)
            [_text setTypingAttributes:[(NSAttributedString *)text attributesAtIndex:0 effectiveRange:NULL]];
    } else {
        /* Plain text in the user's fixed-pitch font (NSFixedPitchFont). */
        [_text setFont:_rich ? [NSFont userFontOfSize:13] : [NSFont userFixedPitchFontOfSize:13]];
        [_text setString:(NSString *)text];
    }
    /* The insertion point at the start, the top shown, as the reference
       opens a document. */
    [_text setSelectedRange:NSMakeRange(0, 0)];
    [_text scrollRangeToVisible:NSMakeRange(0, 0)];
    [_text setDelegate:self];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(systemColorsChanged:)
        name:NSSystemColorsDidChangeNotification object:nil];
    [scroll setDocumentView:_text];
    [content addSubview:scroll];
    _bar = [[EditorFormatBar alloc] initWithFrame:NSMakeRect(0, NSHeight(bounds) - kBarsHeight, NSWidth(bounds), EditorFormatBarHeight)];
    [content addSubview:_bar];
    [_window setContentView:content];
    _tabs = [[EditorTabBar alloc] initWithWindow:_window];
    [content addSubview:_tabs];
    _bar.textView = _text;
    _bar.formattingEnabled = _rich;
    if (!_rich)
        [_text setTextColor:[NSColor textColor]];
    else
        [[_text layoutManager] removeTemporaryAttribute:NSForegroundColorAttributeName
                                     forCharacterRange:NSMakeRange(0, [[_text textStorage] length])];
    [self adaptInk];
    /* Rich text shows its ruler: its tab stops and indents. */
    if (_rich)
        [_text setRulerVisible:YES];
    [_window makeFirstResponder:_text];
    [self adaptInk];
    [self updateTitle];
}

/* Rich text's ink in the dark appearance: text of no colour, or black,
   is shown in the appearance's text colour (on screen only: the document
   keeps its colours); other colours are shown as they are. */
- (void)adaptInk
{
    NSLayoutManager *layout = [_text layoutManager];
    NSTextStorage *storage = [_text textStorage];
    NSRange all = NSMakeRange(0, [storage length]);

    if (!_rich || layout == nil)
        return;
    [layout removeTemporaryAttribute:NSForegroundColorAttributeName forCharacterRange:all];
    if (!EditorDark() || all.length == 0)
        return;
    NSColor *ink = [NSColor textColor];
    [storage enumerateAttribute:NSForegroundColorAttributeName inRange:all options:0
                     usingBlock:^(id value, NSRange range, BOOL *stop) {
        NSColor *c = [value colorUsingColorSpaceName:NSCalibratedRGBColorSpace];
        if (c == nil || ([c redComponent] < 0.01 && [c greenComponent] < 0.01 && [c blueComponent] < 0.01))
            [layout addTemporaryAttribute:NSForegroundColorAttributeName value:ink forCharacterRange:range];
    }];
}

- (void)systemColorsChanged:(NSNotification *)note
{
    [self adaptInk];
    [_text setNeedsDisplay:YES];
}

/* A diff or a patch (opendiff's): added lines green, removed ones red,
   hunk headers blue, on screen only (the text saved is unchanged). */
- (BOOL)isDiff
{
    NSString *extension = [[_fileURL pathExtension] lowercaseString];
    return !_rich && ([extension isEqualToString:@"diff"] || [extension isEqualToString:@"patch"]);
}

- (void)highlightDiff
{
    NSLayoutManager *layout = [_text layoutManager];
    NSString *text = [_text string];
    NSColor *added = [NSColor colorWithCalibratedRed:0.10 green:0.55 blue:0.15 alpha:1];
    NSColor *removed = [NSColor colorWithCalibratedRed:0.80 green:0.15 blue:0.15 alpha:1];
    NSColor *header = [NSColor colorWithCalibratedRed:0.15 green:0.35 blue:0.80 alpha:1];

    if (![self isDiff])
        return;
    [layout removeTemporaryAttribute:NSForegroundColorAttributeName forCharacterRange:NSMakeRange(0, [text length])];
    [text enumerateSubstringsInRange:NSMakeRange(0, [text length]) options:NSStringEnumerationByLines
                          usingBlock:^(NSString *line, NSRange range, NSRange enclosing, BOOL *stop) {
        NSColor *color = nil;
        if ([line hasPrefix:@"+++"] || [line hasPrefix:@"---"] || [line hasPrefix:@"@@"] ||
            [line hasPrefix:@"diff "] || [line hasPrefix:@"Only in "])
            color = header;
        else if ([line hasPrefix:@"+"] || [line hasPrefix:@">"])
            color = added;
        else if ([line hasPrefix:@"-"] || [line hasPrefix:@"<"])
            color = removed;
        if (color != nil && range.length > 0)
            [layout addTemporaryAttribute:NSForegroundColorAttributeName value:color forCharacterRange:range];
    }];
}

- (instancetype)initUntitled:(NSUInteger)number
{
    if ((self = [super init]) == nil)
        return nil;
    _encoding = NSUTF8StringEncoding;
    _lineEnding = @"\n";
    _untitledName = number <= 1 ? NSLocalizedString(@"Untitled", nil)
        : [NSString stringWithFormat:NSLocalizedString(@"Untitled %lu", nil), (unsigned long)number];
    [self makeWindowWithText:@""];
    return self;
}

- (instancetype)initWithURL:(NSURL *)url error:(NSError **)error
{
    if ((self = [super init]) == nil)
        return nil;
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:error];
    if (data == nil)
        return nil;
    /* RTF: by its extension, or its first bytes. */
    static const char rtfStart[] = "{\\rtf";
    if ([[[url pathExtension] lowercaseString] isEqualToString:@"rtf"] ||
        ([data length] >= 5 && memcmp([data bytes], rtfStart, 5) == 0)) {
        NSAttributedString *rich = [[NSAttributedString alloc] initWithRTF:data documentAttributes:NULL];
        if (rich != nil) {
            _rich = YES;
            _encoding = NSUTF8StringEncoding;
            _lineEnding = @"\n";
            _fileURL = [url copy];
            [self makeWindowWithText:rich];
            os_log_info(OS_LOG_DEFAULT, "opened %{public}s (RTF)", [[url path] fileSystemRepresentation]);
            return self;
        }
    }
    NSString *text = decode(data, &_encoding, &_byteOrderMark);
    if (text == nil)
        return nil;
    _lineEnding = lineEndingOf(text);
    text = withLF(text);
    _fileURL = [url copy];
    [self makeWindowWithText:text];
    [self highlightDiff];
    os_log_info(OS_LOG_DEFAULT, "opened %{public}s", [[url path] fileSystemRepresentation]);
    return self;
}

- (NSWindow *)window
{
    return _window;
}

- (NSURL *)fileURL
{
    return _fileURL;
}

- (BOOL)isEdited
{
    return _edited;
}

- (void)show
{
    [_window makeKeyAndOrderFront:nil];
}

- (void)updateTitle
{
    NSString *name = _fileURL ? [[_fileURL path] lastPathComponent] : _untitledName;

    [_window setTitle:_edited ? [NSString stringWithFormat:NSLocalizedString(@"%@ — Edited", nil), name] : name];
    [_window setDocumentEdited:_edited];
}

- (void)setEdited:(BOOL)edited
{
    if (edited == _edited)
        return;
    _edited = edited;
    [self updateTitle];
}

- (void)textDidChange:(NSNotification *)note
{
    [self setEdited:YES];
    [self highlightDiff];
    [self adaptInk];
}

- (void)textViewDidChangeSelection:(NSNotification *)note
{
    [_bar updateFromSelection];
}

/* Return in a list's item continues the list (or ends it). */
- (BOOL)textView:(NSTextView *)view doCommandBySelector:(SEL)selector
{
    if (selector == @selector(insertNewline:) && _rich)
        return [_bar insertNewlineInList];
    return NO;
}

/* -- Saving -- */

- (BOOL)writeTo:(NSURL *)url
{
    NSError *error = nil;
    NSString *text = [_text string];
    if (_rich) {
        NSData *rtf = [_text RTFFromRange:NSMakeRange(0, [text length])];
        if (rtf == nil || ![rtf writeToURL:url options:NSDataWritingAtomic error:&error]) {
            [self cannotSave:url error:error];
            return NO;
        }
        _fileURL = [url copy];
        os_log_info(OS_LOG_DEFAULT, "saved %{public}s (RTF)", [[url path] fileSystemRepresentation]);
        _edited = YES;
        [self setEdited:NO];
        return YES;
    }
    if (![_lineEnding isEqualToString:@"\n"])
        text = [text stringByReplacingOccurrencesOfString:@"\n" withString:_lineEnding];
    NSMutableData *data = [[text dataUsingEncoding:_encoding] mutableCopy];
    if (data == nil) {
        /* Characters the encoding does not have: UTF-8, said so. */
        os_log_info(OS_LOG_DEFAULT, "the text does not fit its encoding: saved as UTF-8");
        _encoding = NSUTF8StringEncoding;
        _byteOrderMark = NO;
        data = [[text dataUsingEncoding:NSUTF8StringEncoding] mutableCopy];
    }
    if (_encoding == NSUTF8StringEncoding && _byteOrderMark)
        [data replaceBytesInRange:NSMakeRange(0, 0) withBytes:"\xEF\xBB\xBF" length:3];

    if (data == nil || ![data writeToURL:url options:NSDataWritingAtomic error:&error]) {
        [self cannotSave:url error:error];
        return NO;
    }
    _fileURL = [url copy];
    os_log_info(OS_LOG_DEFAULT, "saved %{public}s", [[url path] fileSystemRepresentation]);
    _edited = YES;	/* the title follows the new name too */
    [self setEdited:NO];
    return YES;
}

- (void)cannotSave:(NSURL *)url error:(NSError *)error
{
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:[NSString stringWithFormat:NSLocalizedString(@"The document “%@” could not be saved.", nil),
                           [[url path] lastPathComponent]]];
    [alert setInformativeText:[error localizedDescription] ?: @""];
    [alert runModal];
}

- (BOOL)isRichText
{
    return _rich;
}

/* Make Rich Text / Make Plain Text: the document's kind changed, the
   text kept; to plain text, its formatting goes, after a question. The
   file's name takes the kind's extension when it is saved next. */
- (void)toggleRichText
{
    if (_rich) {
        NSAlert *alert = [[NSAlert alloc] init];
        [alert setMessageText:NSLocalizedString(@"Convert this document to plain text?", nil)];
        [alert setInformativeText:NSLocalizedString(@"Making a rich text document plain will lose all text styles (such as fonts and colors) and attachments.", nil)];
        [alert addButtonWithTitle:NSLocalizedString(@"OK", nil)];
        [alert addButtonWithTitle:NSLocalizedString(@"Cancel", nil)];
        if ([alert runModal] != NSAlertFirstButtonReturn)
            return;
    }
    NSString *plain = [[_text string] copy];
    _rich = !_rich;
    [_text setRichText:_rich];
    [_text setUsesFontPanel:_rich];
    [_text setUsesRuler:_rich];
    if (!_rich) {
        [_text setRulerVisible:NO];
        [_text setFont:[NSFont userFixedPitchFontOfSize:13]];
        [_text setString:plain];
    } else {
        [_text setFont:[NSFont userFontOfSize:13]];
        [_text setRulerVisible:YES];
    }
    /* What is typed next is in the kind's font too. */
    NSMutableDictionary *typing = [[_text typingAttributes] mutableCopy];
    typing[NSFontAttributeName] = [_text font] ?: [NSFont userFontOfSize:13];
    [_text setTypingAttributes:typing];
    _bar.formattingEnabled = _rich;
    if (_fileURL != nil) {
        NSString *path = [[[_fileURL path] stringByDeletingPathExtension]
                          stringByAppendingPathExtension:_rich ? @"rtf" : @"txt"];
        _fileURL = nil;
        _untitledName = [[path lastPathComponent] stringByDeletingPathExtension];
        _pendingDirectory = [path stringByDeletingLastPathComponent];
    }
    _edited = NO;
    [self setEdited:YES];
}

/* Print…: the text view printed (AppKit's panel: a printer, or PDF),
   the document's name as the job's. */
- (void)print
{
    NSPrintInfo *info = [[NSPrintInfo sharedPrintInfo] copy];
    NSPrintOperation *operation = [NSPrintOperation printOperationWithView:_text printInfo:info];
    NSString *name = _fileURL ? [[_fileURL path] lastPathComponent] : _untitledName;

    [operation setJobTitle:[name stringByDeletingPathExtension]];
    [operation runOperation];
}

- (BOOL)save
{
    if (_fileURL == nil)
        return [self saveAs];
    return [self writeTo:_fileURL];
}

- (BOOL)saveAs
{
    NSSavePanel *panel = [NSSavePanel savePanel];
    NSString *extension = _rich ? @"rtf" : @"txt";
    [panel setAllowedFileTypes:@[ extension ]];
    [panel setAllowsOtherFileTypes:!_rich];

    [panel setNameFieldStringValue:_fileURL ? [[_fileURL path] lastPathComponent]
                                            : [_untitledName stringByAppendingPathExtension:extension]];
    if (_fileURL != nil)
        [panel setDirectoryURL:[_fileURL URLByDeletingLastPathComponent]];
    else if (_pendingDirectory != nil)
        [panel setDirectoryURL:[NSURL fileURLWithPath:_pendingDirectory isDirectory:YES]];
    /* The encoding and the line endings are plain text's. */
    if (!_rich)
        [panel setAccessoryView:[self saveOptionsView]];
    if ([panel runModal] != NSFileHandlingPanelOKButton || [panel URL] == nil)
        return NO;
    if (_rich)
        return [self writeTo:[panel URL]];
    NSStringEncoding chosen = [encodings()[(NSUInteger)[_encodingChoice indexOfSelectedItem]][1] unsignedIntegerValue];
    if (chosen != _encoding)
        _byteOrderMark = NO;
    _encoding = chosen;
    _lineEnding = lineEndings()[(NSUInteger)[_lineEndingChoice indexOfSelectedItem]][1];
    return [self writeTo:[panel URL]];
}

/* Save As's options: the encoding and the line endings, the document's
   own chosen. */
- (NSView *)saveOptionsView
{
    NSView *view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 420, 70)];
    NSArray *rows = @[ @[ NSLocalizedString(@"Plain Text Encoding:", nil), encodings() ],
                       @[ NSLocalizedString(@"Line Endings:", nil), lineEndings() ] ];

    for (NSUInteger r = 0; r < [rows count]; r++) {
        NSTextField *label = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 40 - r * 32, 170, 20)];
        [label setStringValue:rows[r][0]];
        [label setEditable:NO];
        [label setBordered:NO];
        [label setDrawsBackground:NO];
        [label setAlignment:NSRightTextAlignment];
        [view addSubview:label];
        NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(176, 36 - r * 32, 230, 26) pullsDown:NO];
        NSInteger selected = 0;
        NSArray *choices = rows[r][1];
        for (NSUInteger i = 0; i < [choices count]; i++) {
            [popup addItemWithTitle:NSLocalizedString(choices[i][0], nil)];
            if (r == 0 ? [choices[i][1] unsignedIntegerValue] == _encoding : [choices[i][1] isEqual:_lineEnding])
                selected = (NSInteger)i;
        }
        [popup selectItemAtIndex:selected];
        [view addSubview:popup];
        if (r == 0)
            _encodingChoice = popup;
        else
            _lineEndingChoice = popup;
    }
    return view;
}

/* -- Closing -- */

/* Its file, kept when the app quits keeping its windows (an untitled
   one comes back untitled). */
- (void)window:(NSWindow *)window willEncodeRestorableState:(NSCoder *)state
{
    if (_fileURL != nil)
        [state encodeObject:[_fileURL path] forKey:@"EditorDocumentPath"];
}

- (BOOL)windowShouldClose:(id)sender
{
    if (!_edited)
        return YES;
    NSString *name = _fileURL ? [[_fileURL path] lastPathComponent] : _untitledName;
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:[NSString stringWithFormat:
        NSLocalizedString(@"Do you want to save the changes made to the document “%@”?", nil), name]];
    [alert setInformativeText:NSLocalizedString(@"Your changes will be lost if you don't save them.", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Save", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Cancel", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Don't Save", nil)];
    switch ([alert runModal]) {
    case NSAlertFirstButtonReturn:
        return [self save];
    case NSAlertThirdButtonReturn:
        return YES;
    default:
        return NO;
    }
}

- (void)windowWillClose:(NSNotification *)note
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSSystemColorsDidChangeNotification object:nil];
    [_window saveFrameUsingName:@"Text Editor Window"];
    [self.delegate documentWindowDidClose:self];
}

- (void)windowDidMove:(NSNotification *)note
{
    [_window saveFrameUsingName:@"Text Editor Window"];
}

- (void)windowDidResize:(NSNotification *)note
{
    [_window saveFrameUsingName:@"Text Editor Window"];
}

- (BOOL)close
{
    if (![self windowShouldClose:_window])
        return NO;
    [_window close];
    return YES;
}

@end
