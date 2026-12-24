/*
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 */

/*
 * pasteboard-test: AppKit's NSPasteboard on the pasteboard server (pboard).
 * One line per check, "ok" or "FAIL", then "pasteboard-test: N passed, M
 * failed"; the exit status is the number of failures. Runs as root (the
 * last check becomes nobody in a child process). "pasteboard-test types"
 * lists the general pasteboard's types instead. Promised data across
 * processes: a child promises a type (an item with a data provider, as
 * Firefox's drags do) and serves it from its run loop.
 *
 * Items (group cr/pasteboard-items): each check of the last part is one
 * use of the group's usage contract, with two processes: a child writes
 * (and exits, or serves what it promised), this process reads.
 */

#import <AppKit/NSPasteboard.h>
#import <AppKit/NSPasteboardItem.h>
#import <Foundation/Foundation.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;
static int passed, failed;

static void
check(BOOL ok, const char *what)
{
	printf("%s %s\n", ok ? "ok  " : "FAIL", what);
	if (ok)
		passed++;
	else
		failed++;
}

/* An owner that writes its data only when asked. */
@interface LazyOwner : NSObject
@property int asked;
@end

@implementation LazyOwner
- (void)pasteboard:(NSPasteboard *)sender provideDataForType:(NSString *)type
{
	self.asked++;
	[sender setString:@"given when asked" forType:type];
}
@end

/* An item's data provider that writes to the pasteboard it is given. */
@interface LaterProvider : NSObject <NSPasteboardItemDataProvider>
@property int asked;
@end

@implementation LaterProvider
- (void)pasteboard:(NSPasteboard *)pasteboard item:(NSPasteboardItem *)item
    provideDataForType:(NSPasteboardType)type
{
	self.asked++;
	[pasteboard setString:@"given by another process" forType:type];
}
@end

/* A note of an app's own (as Skim's notes and bookmarks): written and
   read by its own type, a property list. */
#define kNoteType @"org.minkar.test.note"

@interface Note : NSObject <NSPasteboardWriting, NSPasteboardReading>
@property (copy) NSString *text;
@end

@implementation Note
- (NSArray *)writableTypesForPasteboard:(NSPasteboard *)pasteboard
{
	return @[ kNoteType ];
}
- (id)pasteboardPropertyListForType:(NSString *)type
{
	return [type isEqualToString:kNoteType] ? @{ @"text" : self.text } : nil;
}
+ (NSArray *)readableTypesForPasteboard:(NSPasteboard *)pasteboard
{
	return @[ kNoteType ];
}
+ (NSPasteboardReadingOptions)readingOptionsForType:(NSString *)type pasteboard:(NSPasteboard *)pb
{
	return NSPasteboardReadingAsPropertyList;
}
- (id)initWithPasteboardPropertyList:(id)plist ofType:(NSString *)type
{
	if ((self = [super init]) == nil)
		return nil;
	if (![plist isKindOfClass:[NSDictionary class]] ||
	    ![plist[@"text"] isKindOfClass:[NSString class]])
		return nil;
	self.text = plist[@"text"];
	return self;
}
@end

/* A data provider for several items, which says which item it is asked
   for and writes that item's own data to it. */
@interface ItemProvider : NSObject <NSPasteboardItemDataProvider>
@property (strong) NSArray *items;
@property (strong) NSMutableArray *asked;
@property BOOL wrongPasteboard;
@end

@implementation ItemProvider
- (void)pasteboard:(NSPasteboard *)pasteboard item:(NSPasteboardItem *)item
    provideDataForType:(NSPasteboardType)type
{
	NSUInteger index = [self.items indexOfObjectIdenticalTo:item];
	if (![[pasteboard name] isEqualToString:@"minkar.items"])
		self.wrongPasteboard = YES;
	[self.asked addObject:index == NSNotFound ? @"unknown" : [@(index) stringValue]];
	[item setString:[NSString stringWithFormat:@"given for item %lu", (unsigned long)index]
	    forType:type];
}
@end

/* The items' child: it writes one kind of content on minkar.items. */
static int
writeItems(const char *what)
{
	NSPasteboard *pb = [NSPasteboard pasteboardWithName:@"minkar.items"];
	[pb clearContents];
	if (strcmp(what, "urls") == 0)
		return [pb writeObjects:@[ [NSURL fileURLWithPath:@"/tmp/items-a.txt"],
		    [NSURL fileURLWithPath:@"/tmp/items-b.txt"],
		    [NSURL fileURLWithPath:@"/tmp/items-c.txt"] ]] ? 0 : 1;
	if (strcmp(what, "paths") == 0) {
		[pb declareTypes:@[ NSFilenamesPboardType ] owner:nil];
		return [pb setPropertyList:@[ @"/tmp/items-a.txt", @"/tmp/items-b.txt",
		    @"/tmp/items-c.txt" ] forType:NSFilenamesPboardType] ? 0 : 1;
	}
	if (strcmp(what, "strings") == 0)
		return [pb writeObjects:@[ @"uno", @"dos", @"tres" ]] ? 0 : 1;
	if (strcmp(what, "mixed") == 0) {
		NSPasteboardItem *own = [[[NSPasteboardItem alloc] init] autorelease];
		[own setString:@"propio" forType:@"org.minkar.test.own"];
		Note *n1 = [[[Note alloc] init] autorelease], *n2 = [[[Note alloc] init] autorelease];
		n1.text = @"nota uno";
		n2.text = @"nota dos";
		return [pb writeObjects:@[ [NSURL URLWithString:@"https://example.org/x"],
		    [NSURL fileURLWithPath:@"/tmp/items-a.txt"], @"cadena", own, n1, n2 ]] ? 0 : 1;
	}
	return 9;
}

/* The providers' child: three items, each with a provider for one type
   and a string written at once; it serves them until two were asked for
   (or ten seconds), then prints the items it was asked for, in order. */
static int
serveItemProviders(void)
{
	NSPasteboard *pb = [NSPasteboard pasteboardWithName:@"minkar.items"];
	ItemProvider *provider = [[[ItemProvider alloc] init] autorelease];
	NSMutableArray *items = [NSMutableArray array];
	provider.asked = [NSMutableArray array];
	for (int i = 0; i < 3; i++) {
		NSPasteboardItem *item = [[[NSPasteboardItem alloc] init] autorelease];
		[item setString:[NSString stringWithFormat:@"item %d", i] forType:NSPasteboardTypeString];
		[item setDataProvider:provider forTypes:@[ @"org.minkar.test.later" ]];
		[items addObject:item];
	}
	provider.items = items;
	[pb clearContents];
	[pb writeObjects:items];
	printf("promised %lu\n", (unsigned long)[provider.asked count]);
	fflush(stdout);
	NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
	while ([provider.asked count] < 2 && [limit timeIntervalSinceNow] > 0)
		[[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
		    beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
	[[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
	    beforeDate:[NSDate dateWithTimeIntervalSinceNow:1]];
	printf("asked %s%s\n", [[provider.asked componentsJoinedByString:@","] UTF8String],
	    provider.wrongPasteboard ? " wrong-pasteboard" : "");
	return 0;
}

static NSArray *
pathsOf(NSArray *urls)
{
	NSMutableArray *paths = [NSMutableArray array];
	for (id u in urls)
		[paths addObject:[u isKindOfClass:[NSURL class]] ? ([u isFileURL] ? [u path] :
		    [u absoluteString]) : @"?"];
	return paths;
}

/* A child that prints a line once it has promised, and its pipe. */
static pid_t
spawnPromiser(char *argv0, const char *mode, FILE **out)
{
	int fds[2];
	pid_t pid;
	posix_spawn_file_actions_t actions;
	char *args[] = { argv0, (char *)mode, NULL };

	if (pipe(fds) != 0)
		return -1;
	posix_spawn_file_actions_init(&actions);
	posix_spawn_file_actions_adddup2(&actions, fds[1], 1);
	posix_spawn_file_actions_addclose(&actions, fds[0]);
	if (posix_spawn(&pid, argv0, &actions, NULL, args, environ) != 0)
		pid = -1;
	posix_spawn_file_actions_destroy(&actions);
	close(fds[1]);
	*out = fdopen(fds[0], "r");
	return pid;
}

static int
waitFor(pid_t pid)
{
	int status = -1;

	waitpid(pid, &status, 0);
	return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static int
run(char *const argv[])
{
	pid_t pid;
	int status = -1;

	if (posix_spawn(&pid, argv[0], NULL, NULL, argv, environ) != 0)
		return -1;
	waitpid(pid, &status, 0);
	return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

int
main(int argc, char *argv[])
{
	@autoreleasepool {
		setvbuf(stdout, NULL, _IOLBF, 0);
		/* The other process: 0 if it reads what the first one wrote. */
		if (argc == 3 && strcmp(argv[1], "read") == 0) {
			NSString *s = [[NSPasteboard pasteboardWithName:@"minkar.test"]
			    stringForType:NSPasteboardTypeString];
			return [s isEqualToString:@(argv[2])] ? 0 : 2;
		}
		/* The general pasteboard's types, one a line (for the image tests). */
		if (argc == 2 && strcmp(argv[1], "types") == 0) {
			for (NSString *t in [[NSPasteboard generalPasteboard] types])
				printf("%s\n", [t UTF8String]);
			return 0;
		}
		/* The promising child: an item with a provider on minkar.later,
		   served from the run loop until asked once (or ten seconds);
		   0 if it was asked exactly once. "promise-exit" promises and
		   exits at once. */
		if (argc == 2 && (strcmp(argv[1], "promise") == 0 || strcmp(argv[1], "promise-exit") == 0)) {
			NSPasteboard *later = [NSPasteboard pasteboardWithName:@"minkar.later"];
			NSPasteboardItem *item = [[[NSPasteboardItem alloc] init] autorelease];
			LaterProvider *provider = [[[LaterProvider alloc] init] autorelease];
			[later clearContents];
			[item setString:@"written at once" forType:NSPasteboardTypeString];
			[item setDataProvider:provider forTypes:@[ @"org.minkar.test.later" ]];
			[later writeObjects:@[ item ]];
			printf("promised %d\n", provider.asked);
			fflush(stdout);
			if (strcmp(argv[1], "promise-exit") == 0)
				return 0;
			NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:10];
			while (provider.asked == 0 && [limit timeIntervalSinceNow] > 0)
				[[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
				    beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
			/* A moment more: a second read must not ask again. */
			[[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
			    beforeDate:[NSDate dateWithTimeIntervalSinceNow:1]];
			return provider.asked == 1 ? 0 : 3;
		}
		/* The items' children. */
		if (argc == 3 && strcmp(argv[1], "write-items") == 0)
			return writeItems(argv[2]);
		if (argc == 2 && strcmp(argv[1], "item-providers") == 0)
			return serveItemProviders();
		/* Another user: 0 if it sees nothing of root's. */
		if (argc == 2 && strcmp(argv[1], "stranger") == 0) {
			if (setgid((gid_t)-2) != 0 || setuid((uid_t)-2) != 0)
				return 4;
			NSPasteboard *pb = [NSPasteboard pasteboardWithName:@"minkar.test"];
			return [pb stringForType:NSPasteboardTypeString] == nil && [pb changeCount] == 0 ?
			    0 : 2;
		}

		NSPasteboard *pb = [NSPasteboard pasteboardWithName:@"minkar.test"];
		NSInteger before = [pb changeCount];
		NSInteger count = [pb clearContents];
		check(count > before && [pb changeCount] == count, "clearContents makes a new change count");
		check([pb setString:@"hola" forType:NSPasteboardTypeString] &&
		    [[pb stringForType:NSPasteboardTypeString] isEqualToString:@"hola"],
		    "a string, written and read back");
		check([[pb stringForType:NSStringPboardType] isEqualToString:@"hola"] &&
		    [[pb types] containsObject:NSPasteboardTypeString] &&
		    [[pb types] containsObject:NSStringPboardType],
		    "NSStringPboardType is the same type, and types lists both names");
		check([[pb availableTypeFromArray:@[ NSPasteboardTypeRTF, NSStringPboardType ]]
		    isEqualToString:NSStringPboardType], "availableTypeFromArray: answers in the asker's names");

		/* Objects. */
		[pb clearContents];
		NSURL *url = [NSURL fileURLWithPath:@"/tmp/archivo.txt"];
		check([pb writeObjects:@[ url ]], "writeObjects: takes a file URL");
		NSArray *urls = [pb readObjectsForClasses:@[ [NSURL class] ] options:nil];
		check([urls count] == 1 && [[urls[0] path] isEqualToString:@"/tmp/archivo.txt"],
		    "readObjectsForClasses: gives it back");
		NSArray *strings = [pb readObjectsForClasses:@[ [NSString class] ] options:nil];
		check([strings count] == 1, "and as a string too");

		/* Ownership: a writer after another's clear loses. */
		NSPasteboard *other = [NSPasteboard pasteboardWithUniqueName];
		NSInteger mine = [pb declareTypes:@[ NSPasteboardTypeString ] owner:nil];
		check(mine > 0, "declareTypes:owner: makes a change count");
		[[NSPasteboard pasteboardWithName:@"minkar.test"] clearContents];
		check(![pb setString:@"tarde" forType:NSPasteboardTypeString] ||
		    [pb changeCount] != mine, "after another clear, the old owner's write does not land");
		[other releaseGlobally];

		/* Promised data. */
		LazyOwner *owner = [[LazyOwner alloc] init];
		[pb declareTypes:@[ NSPasteboardTypeString ] owner:owner];
		check([[pb types] containsObject:NSPasteboardTypeString] && owner.asked == 0,
		    "a declared type is listed before its data");
		check([[pb stringForType:NSPasteboardTypeString] isEqualToString:@"given when asked"] &&
		    owner.asked == 1, "its owner gives the data when it is asked for");
		[owner release];

		/* Property lists and size. */
		[pb clearContents];
		NSArray *files = @[ @"/a", @"/b" ];
		check([pb setPropertyList:files forType:NSFilenamesPboardType] &&
		    [[pb propertyListForType:NSFilenamesPboardType] isEqual:files],
		    "a property list, written and read back");
		NSMutableData *big = [NSMutableData dataWithLength:8 << 20];
		((uint8_t *)[big mutableBytes])[(8 << 20) - 1] = 0x5a;
		check([pb setData:big forType:@"org.minkar.test.big"] &&
		    [[pb dataForType:@"org.minkar.test.big"] isEqualToData:big], "8 MB, written and read back");

		/* Other processes. */
		[pb clearContents];
		[pb setString:@"de un proceso a otro" forType:NSPasteboardTypeString];
		char *reader[] = { argv[0], "read", "de un proceso a otro", NULL };
		check(run(reader) == 0, "another process of the same user reads it");
		char *stranger[] = { argv[0], "stranger", NULL };
		check(run(stranger) == 0, "another user sees none of it");

		/* Promised by another process. */
		FILE *out = NULL;
		char line[64] = "";
		pid_t child = spawnPromiser(argv[0], "promise", &out);
		check(child > 0 && out != NULL && fgets(line, sizeof(line), out) != NULL &&
		    strcmp(line, "promised 0\n") == 0, "another process promises a type, asked nothing yet");
		NSPasteboard *later = [NSPasteboard pasteboardWithName:@"minkar.later"];
		check([[later types] containsObject:@"org.minkar.test.later"] &&
		    [[later stringForType:NSPasteboardTypeString] isEqualToString:@"written at once"],
		    "this one sees the promised type, and the item's written one");
		NSArray *items = [later pasteboardItems];
		check([items count] == 1 && [[items[0] types] containsObject:@"org.minkar.test.later"],
		    "pasteboardItems lists it without asking for it");
		NSDate *asked = [NSDate date];
		NSString *given = [items count] == 1 ? [items[0] stringForType:@"org.minkar.test.later"] : nil;
		check([given isEqualToString:@"given by another process"] && [asked timeIntervalSinceNow] > -5,
		    "read, the other process's provider gives it, through the pasteboard it is passed");
		check([[later stringForType:@"org.minkar.test.later"] isEqualToString:@"given by another process"],
		    "read again, it is in the server");
		check(child > 0 && waitFor(child) == 0, "the provider was asked exactly once");
		if (out != NULL)
			fclose(out);

		/* A promiser that is gone: no data, and no wait. */
		child = spawnPromiser(argv[0], "promise-exit", &out);
		if (out != NULL) {
			fgets(line, sizeof(line), out);
			fclose(out);
		}
		if (child > 0)
			waitFor(child);
		asked = [NSDate date];
		check([later stringForType:@"org.minkar.test.later"] == nil && [asked timeIntervalSinceNow] > -2,
		    "a type promised by a process that exited gives nothing, at once");

		/* ---- Items: one check per use of the contract ---- */
		NSPasteboard *itemsPb = [NSPasteboard pasteboardWithName:@"minkar.items"];
		NSArray *abc = @[ @"/tmp/items-a.txt", @"/tmp/items-b.txt", @"/tmp/items-c.txt" ];
		for (NSString *path in abc)
			[[NSData data] writeToFile:path atomically:NO];

		/* Skim and TextMate write a list of URLs; Transmission, TextMate and
		   Hex Fiend read each one; iTerm2, Cyberduck and Firefox walk the
		   items by index. */
		char *urlsWriter[] = { argv[0], "write-items", "urls", NULL };
		check(run(urlsWriter) == 0, "items: another process writes three file URLs");
		NSArray *pbItems = [itemsPb pasteboardItems];
		check([pbItems count] == 3, "items: three items");
		BOOL inOrder = [pbItems count] == 3;
		for (NSUInteger i = 0; inOrder && i < 3; i++) {
			NSString *s = [pbItems[i] stringForType:NSPasteboardTypeFileURL];
			inOrder = [[[NSURL URLWithString:s] path] isEqualToString:abc[i]] &&
			    [[pbItems[i] types] containsObject:NSPasteboardTypeFileURL] &&
			    [itemsPb indexOfPasteboardItem:pbItems[i]] == i;
		}
		check(inOrder, "items: each its own file URL, in order, at its own index");
		check([pathsOf([itemsPb readObjectsForClasses:@[ [NSURL class] ] options:nil])
		    isEqualToArray:abc], "items: readObjectsForClasses: NSURL gives the three, in order");
		check([[itemsPb propertyListForType:NSFilenamesPboardType] isEqual:abc] &&
		    [[itemsPb types] containsObject:NSFilenamesPboardType],
		    "items: NSFilenamesPboardType lists the three paths");
		check([[itemsPb stringForType:NSPasteboardTypeFileURL] isEqualToString:
		    [[NSURL fileURLWithPath:abc[0]] absoluteString]],
		    "items: a call without an item reads the first item");

		/* And back: a list of paths written the old way is read as URLs. */
		char *pathsWriter[] = { argv[0], "write-items", "paths", NULL };
		check(run(pathsWriter) == 0, "items: another process writes three paths (NSFilenamesPboardType)");
		check([pathsOf([itemsPb readObjectsForClasses:@[ [NSURL class] ] options:nil])
		    isEqualToArray:abc] && [[itemsPb pasteboardItems] count] == 3,
		    "items: read as three file URLs, three items");
		check([[itemsPb propertyListForType:NSFilenamesPboardType] isEqual:abc],
		    "items: and as the same list of paths");

		/* TextMate's clipboard history and Transmission read every string. */
		char *stringsWriter[] = { argv[0], "write-items", "strings", NULL };
		check(run(stringsWriter) == 0, "items: another process writes three strings");
		check([[itemsPb readObjectsForClasses:@[ [NSString class] ] options:nil]
		    isEqualToArray:(@[ @"uno", @"dos", @"tres" ])],
		    "items: readObjectsForClasses: NSString gives the three, in order");
		check([[itemsPb stringForType:NSPasteboardTypeString] isEqualToString:@"uno"],
		    "items: stringForType: gives the first");

		/* Items of different types; Skim's own classes and its URL options. */
		char *mixedWriter[] = { argv[0], "write-items", "mixed", NULL };
		check(run(mixedWriter) == 0, "items: another process writes six items of different types");
		pbItems = [itemsPb pasteboardItems];
		check([pbItems count] == 6 && [[pbItems[3] types] isEqualToArray:@[ @"org.minkar.test.own" ]] &&
		    [[pbItems[3] stringForType:@"org.minkar.test.own"] isEqualToString:@"propio"] &&
		    ![[pbItems[2] types] containsObject:@"org.minkar.test.own"],
		    "items: each item has its own types and data");
		check([pathsOf([itemsPb readObjectsForClasses:@[ [NSURL class] ] options:nil])
		    isEqualToArray:(@[ @"https://example.org/x", abc[0] ])],
		    "items: NSURL reads the two URLs");
		check([pathsOf([itemsPb readObjectsForClasses:@[ [NSURL class] ]
		    options:@{ NSPasteboardURLReadingFileURLsOnlyKey : @YES }]) isEqualToArray:@[ abc[0] ]],
		    "items: with NSPasteboardURLReadingFileURLsOnlyKey, only the file URL");
		check([pathsOf([itemsPb readObjectsForClasses:@[ [NSURL class] ]
		    options:@{ NSPasteboardURLReadingContentsConformToTypesKey : @[ @"public.plain-text" ] }])
		    isEqualToArray:@[ abc[0] ]] &&
		    [itemsPb readObjectsForClasses:@[ [NSURL class] ]
		    options:@{ NSPasteboardURLReadingContentsConformToTypesKey : @[ @"public.image" ] }] == nil &&
		    ![itemsPb canReadObjectForClasses:@[ [NSURL class] ]
		    options:@{ NSPasteboardURLReadingContentsConformToTypesKey : @[ @"public.image" ] }],
		    "items: with NSPasteboardURLReadingContentsConformToTypesKey, only files of those types");
		NSArray *notes = [itemsPb readObjectsForClasses:@[ [Note class] ] options:nil];
		check([notes count] == 2 && [[notes[0] text] isEqualToString:@"nota uno"] &&
		    [[notes[1] text] isEqualToString:@"nota dos"],
		    "items: an app's own NSPasteboardReading class reads its two notes, in order");
		NSArray *firsts = [itemsPb readObjectsForClasses:@[ [NSURL class], [NSString class] ] options:nil];
		check([firsts count] == 3 && [firsts[0] isKindOfClass:[NSURL class]] &&
		    [firsts[2] isEqual:@"cadena"],
		    "items: several classes: each item read as the first that can");
		check([[itemsPb readObjectsForClasses:@[ [NSPasteboardItem class] ] options:nil] count] == 6,
		    "items: NSPasteboardItem reads every item");
		check([itemsPb canReadItemWithDataConformingToTypes:@[ @"org.minkar.test.own" ]] &&
		    [itemsPb canReadObjectForClasses:@[ [Note class] ] options:nil],
		    "items: canRead... sees any item's types");

		/* Firefox, Platypus and iTerm2: a data provider per item, asked from
		   another process, gets that item. */
		child = spawnPromiser(argv[0], "item-providers", &out);
		check(child > 0 && out != NULL && fgets(line, sizeof(line), out) != NULL &&
		    strcmp(line, "promised 0\n") == 0, "items: another process promises a type for three items");
		pbItems = [itemsPb pasteboardItems];
		check([pbItems count] == 3 && [[pbItems[1] stringForType:NSPasteboardTypeString]
		    isEqualToString:@"item 1"], "items: their written strings, item by item");
		check([pbItems count] == 3 && [[pbItems[2] stringForType:@"org.minkar.test.later"]
		    isEqualToString:@"given for item 2"] && [[pbItems[0] stringForType:@"org.minkar.test.later"]
		    isEqualToString:@"given for item 0"],
		    "items: each item's promised data comes from that item's provider call");
		line[0] = '\0';
		if (out != NULL) {
			fgets(line, sizeof(line), out);
			fclose(out);
		}
		check(child > 0 && waitFor(child) == 0 && strcmp(line, "asked 2,0\n") == 0,
		    "items: the provider was asked for items 2 and 0, with their own objects, once each");

		/* Unique pasteboards. */
		NSPasteboard *unique = [NSPasteboard pasteboardWithUniqueName];
		[unique clearContents];
		[unique setString:@"x" forType:NSPasteboardTypeString];
		NSString *uniqueName = [[[unique name] copy] autorelease];
		[unique releaseGlobally];
		check(![uniqueName isEqualToString:[pb name]] &&
		    [[NSPasteboard pasteboardWithName:uniqueName] changeCount] == 0,
		    "a unique pasteboard, released, is gone");

		printf("pasteboard-test: %d passed, %d failed\n", passed, failed);
	}
	return failed;
}
