/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 */

#import "SIReport.h"

static NSString *const SIProfiler = @"/usr/sbin/system_profiler";

static NSString *run(NSArray *arguments)
{
    NSTask *task = [NSTask new];
    NSPipe *pipe = [NSPipe pipe];

    [task setLaunchPath:SIProfiler];
    [task setArguments:arguments];
    [task setStandardOutput:pipe];
    [task setStandardError:[NSFileHandle fileHandleWithNullDevice]];
    @try {
        [task launch];
    } @catch (NSException *e) {
        return @"";
    }
    NSData *data = [[pipe fileHandleForReading] readDataToEndOfFile];
    [task waitUntilExit];
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
}

static NSUInteger indentOf(NSString *line)
{
    NSUInteger i = 0;
    while (i < [line length] && [line characterAtIndex:i] == ' ')
        i++;
    return i;
}

@implementation SIReportItem
@end

@implementation SIReport

+ (NSArray<NSString *> *)availableDataTypes
{
    NSMutableArray *types = [NSMutableArray new];

    for (NSString *line in [run(@[ @"-listDataTypes" ]) componentsSeparatedByString:@"\n"])
        if ([line hasPrefix:@"SP"] && [line hasSuffix:@"DataType"])
            [types addObject:line];
    return types;
}

+ (instancetype)reportForDataType:(NSString *)dataType
{
    return [[self alloc] initWithDataType:dataType text:run(@[ dataType ])];
}

/* "Title:" at column 0; each item "Name:" at 4; its lines at 6 or more. */
- (instancetype)initWithDataType:(NSString *)dataType text:(NSString *)text
{
    if ((self = [super init])) {
        NSMutableArray *items = [NSMutableArray new];
        SIReportItem *current = nil;
        NSMutableArray *lines = nil;

        _dataType = [dataType copy];
        _text = [text copy];
        for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
            NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSUInteger indent = indentOf(line);
            if ([trimmed length] == 0)
                continue;
            if (indent == 0 && [trimmed hasSuffix:@":"]) {
                _title = [trimmed substringToIndex:[trimmed length] - 1];
                continue;
            }
            if (indent == 4 && [trimmed hasSuffix:@":"]) {
                if (current != nil)
                    [current setLines:lines];
                current = [SIReportItem new];
                [current setName:[trimmed substringToIndex:[trimmed length] - 1]];
                [items addObject:current];
                lines = [NSMutableArray new];
                continue;
            }
            if (current != nil && indent >= 6)
                [lines addObject:[line substringFromIndex:6]];
        }
        if (current != nil)
            [current setLines:lines];
        _items = items;
    }
    return self;
}

@end
