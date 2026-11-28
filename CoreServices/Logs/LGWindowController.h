/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import <Cocoa/Cocoa.h>
#import "LGLogReader.h"

/* The sidebar's items: this computer's messages, then its reports. */
typedef NS_ENUM(NSInteger, LGSource) {
    LGSourceMessages = 0,      /* os_log's, through log stream (and log show) */
    LGSourceCrashReports,      /* DiagnosticReports' crash reports, the system's and the user's */
    LGSourceSpinReports,       /* DiagnosticReports' spin and hang reports */
    LGSourceLogReports,        /* /var/log, /Library/Logs, ~/Library/Logs */
    LGSourceDiagnosticReports, /* every DiagnosticReports file */
    LGSourceSystemLog,         /* /var/log/system.log */
};

typedef NS_ENUM(NSInteger, LGLevelChoice) {
    LGChoiceDefault = 0,
    LGChoiceInfo,
    LGChoiceDebug,
    LGChoiceErrors,            /* the Errors and Faults tab */
};

/* Logs's window, as the reference's log viewer: the sources on the left;
 * on the right a bar with the source's name and count, Start (or Pause),
 * Now, Clear, Reload, Info and the search field; for the messages, the
 * All Messages and Errors and Faults tabs, the messages (nothing until
 * streaming starts) and, with Info, the selected one in full below; for
 * the reports, their files, newest first, and the selected one's text. */
@interface LGWindowController : NSWindowController <NSTableViewDataSource, NSTableViewDelegate>
@property (readonly) LGLogReader *reader;
@property (nonatomic) LGSource source;
/* Default, Info or Debug: how much is read (Action > Include Info or
   Debug Messages); Errors: the Errors and Faults tab. */
@property (nonatomic) LGLevelChoice level;
@property (nonatomic, copy) NSString *processFilter, *subsystemFilter, *searchString;
@property (readonly, copy) NSArray<LGMessage *> *messages;          /* all read */
@property (readonly, copy) NSArray<LGMessage *> *visibleMessages;   /* after the filters */
@property (readonly, copy) NSArray<NSString *> *files;              /* the source's, newest first */
@property (readonly, copy) NSString *shownText;                     /* the detail or the file's text */
@property (readonly, getter=isStreaming) BOOL streaming;            /* started and not paused */
@property (nonatomic) BOOL includeInfo, includeDebug;
- (void)showFile:(NSString *)path;
- (IBAction)startStreaming:(id)sender;     /* Start, Pause and Resume */
- (IBAction)togglePause:(id)sender;
- (IBAction)showNow:(id)sender;
- (IBAction)clear:(id)sender;
- (IBAction)reload:(id)sender;
- (IBAction)toggleInfo:(id)sender;
- (IBAction)toggleIncludeInfo:(id)sender;
- (IBAction)toggleIncludeDebug:(id)sender;
- (IBAction)showAllMessages:(id)sender;
- (IBAction)showErrorsAndFaults:(id)sender;
- (IBAction)reveal:(id)sender;
@end
