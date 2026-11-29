/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * A data type's report, read from system_profiler's text: its items, each
 * with its name and its lines ("Label: value", indented under a group).
 */

#import <Foundation/Foundation.h>

@interface SIReportItem : NSObject
@property (nonatomic, copy) NSString *name;
/* Its lines, without the item's own indentation. */
@property (nonatomic, copy) NSArray<NSString *> *lines;
@end

@interface SIReport : NSObject
@property (nonatomic, copy, readonly) NSString *dataType;
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSArray<SIReportItem *> *items;
/* system_profiler's own text, as it printed it. */
@property (nonatomic, copy, readonly) NSString *text;

/* The data types system_profiler knows (-listDataTypes). */
+ (NSArray<NSString *> *)availableDataTypes;
/* Runs system_profiler for one data type. */
+ (instancetype)reportForDataType:(NSString *)dataType;
/* Its text, parsed (also what the tests give it). */
- (instancetype)initWithDataType:(NSString *)dataType text:(NSString *)text;
@end
