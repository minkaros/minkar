/* Copyright (c) 2026 The Minkar contributors
   SPDX-License-Identifier: BSD-2-Clause

   The open panel's browser (Atlas's look): a 39-point bar without the
   window's buttons, holding back and forward, the view's menu (the sidebar
   shown or not; the items as icons, a list or columns), the grouping's
   menu, the folder (and those above it) and a search field; a sidebar of
   the usual folders and the volumes; the folder's items; Cancel and Open.
   The choices are kept in the app's defaults. */

#import "NSOpenPanelBrowser.h"
#import <AppKit/NSOpenPanel.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSWindow.h>
#import <AppKit/NSView.h>
#import <AppKit/NSLayoutConstraint.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSClipView.h>
#import <AppKit/NSButton.h>
#import <AppKit/NSButtonCell.h>
#import <AppKit/NSPopUpButton.h>
#import <AppKit/NSSearchField.h>
#import <AppKit/NSSegmentedControl.h>
#import <AppKit/NSSegmentedCell.h>
#import <AppKit/NSSearchFieldCell.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSColor.h>
#import <AppKit/NSGraphics.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSImageRep.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSWorkspace.h>
#import <AppKit/NSBezierPath.h>
#import <AppKit/NSStringDrawing.h>
#import <AppKit/NSAttributedString.h>
#import <AppKit/NSParagraphStyle.h>
#include <sys/stat.h>
#include <sys/xattr.h>

BOOL _NSSystemAppearanceIsDark(void);
BOOL _NSAppearanceThemeActive(void);

static NSString *text(NSString *english) {
   return NSLocalizedStringFromTableInBundle(english, nil, [NSBundle bundleForClass:[NSOpenPanel class]], nil);
}

enum { ViewIcons, ViewList, ViewColumns };
enum { GroupNone, GroupName, GroupKind, GroupApplication, GroupLastOpened, GroupAdded, GroupModified, GroupCreated, GroupSize, GroupTags };

static NSString * const kViewKey=@"NSOpenPanelMinkarViewMode";
static NSString * const kGroupKey=@"NSOpenPanelMinkarGroupBy";
static NSString * const kSidebarKey=@"NSOpenPanelMinkarHidesSidebar";

static const CGFloat kBar=39, kControl=23, kSidebarWidth=160, kBottom=52;
static const CGFloat kIconCellWidth=112, kIconCellHeight=112, kIconSize=64;
static const CGFloat kRow=20, kSectionHeader=26, kListHeader=22, kColumnWidth=210;

/* -- Colours: the title bar's grey, the sidebar's, the content's, lines. -- */

static BOOL dark(void) { return _NSSystemAppearanceIsDark(); }

/* A folder's name as shown: the system's volume is Minkar, as in Files. */
static NSString *folderTitle(NSString *path) {
   if([path isEqualToString:@"/"])
      return @"Minkar";
   return [path lastPathComponent];
}

/* A name cut in its middle to fit a width. */
static NSString *fitted(NSString *name, NSDictionary *attrs, CGFloat width) {
   if([name sizeWithAttributes:attrs].width<=width || [name length]<4)
      return name;
   NSUInteger keep=[name length];
   while(keep>2) {
      keep--;
      NSUInteger head=(keep+1)/2, tail=keep/2;
      NSString *cut=[NSString stringWithFormat:@"%@…%@",[name substringToIndex:head],[name substringFromIndex:[name length]-tail]];
      if([cut sizeWithAttributes:attrs].width<=width)
         return cut;
   }
   return @"…";
}

static NSColor *grey(CGFloat white) { return [NSColor colorWithDeviceWhite:white alpha:1]; }

static NSColor *barColor(void) {
   if(_NSAppearanceThemeActive())
      return [NSColor windowFrameColor];
   return grey(dark() ? 0.176 : 0.8);
}

NSColor *_NSOpenPanelBarColor(void) {
   return barColor();
}

static NSColor *sidebarColor(void) {
   if(_NSAppearanceThemeActive())
      return [NSColor windowBackgroundColor];
   return grey(dark() ? 0.17 : 0.9);
}

static NSColor *lineColor(void) {
   if(_NSAppearanceThemeActive())
      return [NSColor separatorColor];
   return grey(dark() ? 0.09 : 0.74);
}

/* The accent, lighter on a dark page so that small text reads. */
static NSColor *subtitleColor(void) {
   NSColor *accent=[NSColor controlAccentColor];
   if(dark())
      return [[accent colorUsingColorSpaceName:NSCalibratedRGBColorSpace] blendedColorWithFraction:0.45 ofColor:[NSColor whiteColor]];
   return accent;
}

static NSColor *contentColor(void) {
   return [NSColor controlBackgroundColor];
}

/* -- Small pictures, drawn in the appearance's ink. -- */

static NSImage *picture(NSSize size, void (^draw)(NSColor *ink)) {
   NSColor *ink=dark() ? grey(0.9) : grey(0.2);
   NSImage *image=[[[NSImage alloc] initWithSize:size] autorelease];

   [image lockFocus];
   draw(ink);
   [image unlockFocus];
   return image;
}

static void chevronDown(CGFloat x, CGFloat y, NSColor *ink) {
   NSBezierPath *p=[NSBezierPath bezierPath];
   [p moveToPoint:NSMakePoint(x-3.5,y+1.5)];
   [p lineToPoint:NSMakePoint(x,y-2)];
   [p lineToPoint:NSMakePoint(x+3.5,y+1.5)];
   [p setLineWidth:1.4];
   [p setLineCapStyle:NSRoundLineCapStyle];
   [p setLineJoinStyle:NSRoundLineJoinStyle];
   [ink set];
   [p stroke];
}

/* A folder's ›, in a flipped view. */
static void chevronRight(CGFloat x, CGFloat y, NSColor *ink) {
   NSBezierPath *p=[NSBezierPath bezierPath];
   [p moveToPoint:NSMakePoint(x-1.5,y-4)];
   [p lineToPoint:NSMakePoint(x+2,y)];
   [p lineToPoint:NSMakePoint(x-1.5,y+4)];
   [p setLineWidth:1.4];
   [p setLineCapStyle:NSRoundLineCapStyle];
   [p setLineJoinStyle:NSRoundLineJoinStyle];
   [ink set];
   [p stroke];
}

static NSImage *arrowPicture(BOOL back) {
   return picture(NSMakeSize(14,14),^(NSColor *ink){
      NSBezierPath *p=[NSBezierPath bezierPath];
      CGFloat x=back ? 9 : 5;
      [p moveToPoint:NSMakePoint(x,2.5)];
      [p lineToPoint:NSMakePoint(back ? x-4.5 : x+4.5,7)];
      [p lineToPoint:NSMakePoint(x,11.5)];
      [p setLineWidth:1.5];
      [p setLineCapStyle:NSRoundLineCapStyle];
      [p setLineJoinStyle:NSRoundLineJoinStyle];
      [ink set];
      [p stroke];
   });
}

/* The view's: four squares, and the menu's chevron. */
static NSImage *viewPicture(void) {
   return picture(NSMakeSize(30,14),^(NSColor *ink){
      [ink set];
      for(int r=0;r<2;r++)
         for(int c=0;c<2;c++)
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(2.5+c*6,2.5+r*6,4.5,4.5) xRadius:1 yRadius:1] stroke];
      chevronDown(24,7,ink);
   });
}

/* The grouping's: three rows of small squares, and the chevron. */
static NSImage *groupPicture(void) {
   return picture(NSMakeSize(30,14),^(NSColor *ink){
      [ink set];
      for(int r=0;r<3;r++)
         for(int c=0;c<3;c++)
            NSRectFill(NSMakeRect(2+c*4.5,2.5+r*3.5,3,2));
      chevronDown(24,7,ink);
   });
}

/* -- An entry's facts, read once. -- */

static NSMutableDictionary *facts(NSDictionary *entry) {
   return [entry objectForKey:@"facts"];
}

static struct stat statOf(NSDictionary *entry) {
   struct stat st;
   memset(&st,0,sizeof(st));
   stat([[entry objectForKey:@"path"] fileSystemRepresentation],&st);
   return st;
}

static NSDate *dateOf(NSDictionary *entry, NSInteger group) {
   NSString *key=[NSString stringWithFormat:@"date%ld",(long)group];
   NSDate *date=[facts(entry) objectForKey:key];
   if(date==nil) {
      struct stat st=statOf(entry);
      struct timespec t;
      switch(group) {
         case GroupLastOpened: t=st.st_atimespec; break;
         /* Added: when it was last put there (a move or a rename changes
            its status time). */
         case GroupAdded: t=st.st_ctimespec; break;
         case GroupCreated: t=st.st_birthtimespec; break;
         default: t=st.st_mtimespec; break;
      }
      date=[NSDate dateWithTimeIntervalSince1970:t.tv_sec+t.tv_nsec/1e9];
      [facts(entry) setObject:date forKey:key];
   }
   return date;
}

static unsigned long long sizeOf(NSDictionary *entry) {
   NSNumber *size=[facts(entry) objectForKey:@"size"];
   if(size==nil) {
      size=[NSNumber numberWithUnsignedLongLong:(unsigned long long)statOf(entry).st_size];
      [facts(entry) setObject:size forKey:@"size"];
   }
   return [size unsignedLongLongValue];
}

static NSString *sizeText(unsigned long long bytes) {
   if(bytes==1)
      return text(@"1 byte");
   if(bytes<1000)
      return [NSString stringWithFormat:text(@"%llu bytes"),bytes];
   double v=bytes/1000.0;
   NSArray *units=[NSArray arrayWithObjects:@"KB",@"MB",@"GB",@"TB",nil];
   NSUInteger u=0;
   while(v>=1000 && u+1<[units count]) {
      v/=1000;
      u++;
   }
   return [NSString stringWithFormat:v<10 ? @"%.1f %@" : @"%.0f %@",v,[units objectAtIndex:u]];
}

static NSString *kindOf(NSDictionary *entry) {
   NSString *path=[entry objectForKey:@"path"];
   NSString *ext=[[path pathExtension] lowercaseString];
   BOOL isDir=NO;

   if([[entry objectForKey:@"folder"] boolValue])
      return text(@"Folder");
   [[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&isDir];
   if([ext isEqualToString:@"app"])
      return text(@"Application");
   if(isDir)
      return text(@"Package");
   NSDictionary *kinds=[NSDictionary dictionaryWithObjectsAndKeys:
      @"Image",@"png",@"Image",@"jpg",@"Image",@"jpeg",@"Image",@"gif",@"Image",@"tif",@"Image",@"tiff",@"Image",@"bmp",
      @"Image",@"webp",@"Image",@"heic",@"Image",@"icns",@"Image",@"svg",
      @"PDF Document",@"pdf",@"Text",@"txt",@"Text",@"md",@"Text",@"log",@"Rich Text",@"rtf",
      @"Archive",@"zip",@"Archive",@"7z",@"Archive",@"tar",@"Archive",@"gz",@"Archive",@"tgz",@"Archive",@"xz",@"Archive",@"bz2",
      @"Disk Image",@"dmg",@"Disk Image",@"iso",@"Disk Image",@"img",
      @"Audio",@"mp3",@"Audio",@"m4a",@"Audio",@"wav",@"Audio",@"flac",@"Audio",@"ogg",@"Audio",@"aiff",
      @"Movie",@"mp4",@"Movie",@"mov",@"Movie",@"mkv",@"Movie",@"avi",@"Movie",@"webm",
      @"HTML Document",@"html",@"HTML Document",@"htm",@"Source Code",@"c",@"Source Code",@"h",@"Source Code",@"m",
      @"Source Code",@"swift",@"Source Code",@"py",@"Source Code",@"sh",@"Property List",@"plist",@"JSON",@"json",nil];
   NSString *kind=[kinds objectForKey:ext];
   if(kind!=nil)
      return text(kind);
   return text(@"Document");
}

static BOOL isImagePath(NSString *path) {
   NSString *ext=[[path pathExtension] lowercaseString];
   return [[NSArray arrayWithObjects:@"png",@"jpg",@"jpeg",@"gif",@"tif",@"tiff",@"bmp",@"webp",nil] containsObject:ext];
}

/* The tags set on a file (Files' and the reference's extended attribute:
   a property list of names, each followed by a newline and a colour). */
static NSArray *tagsOf(NSDictionary *entry) {
   NSArray *tags=[facts(entry) objectForKey:@"tags"];
   if(tags==nil) {
      NSMutableArray *names=[NSMutableArray array];
      const char *path=[[entry objectForKey:@"path"] fileSystemRepresentation];
      const char *name="com.apple.metadata:_kMDItemUserTags";
      ssize_t n=getxattr(path,name,NULL,0,0,0);
      if(n>0 && n<65536) {
         NSMutableData *data=[NSMutableData dataWithLength:(NSUInteger)n];
         if(getxattr(path,name,[data mutableBytes],(size_t)n,0,0)==n) {
            id list=[NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
            if([list isKindOfClass:[NSArray class]])
               for(id tag in list)
                  if([tag isKindOfClass:[NSString class]])
                     [names addObject:[[tag componentsSeparatedByString:@"\n"] objectAtIndex:0]];
         }
      }
      tags=names;
      [facts(entry) setObject:tags forKey:@"tags"];
   }
   return tags;
}

static NSString *applicationOf(NSDictionary *entry) {
   NSString *app=[facts(entry) objectForKey:@"app"];
   if(app==nil) {
      NSURL *url=[[NSWorkspace sharedWorkspace] URLForApplicationToOpenURL:[NSURL fileURLWithPath:[entry objectForKey:@"path"]]];
      app=url!=nil ? [[[url path] lastPathComponent] stringByDeletingPathExtension] : text(@"Other");
      [facts(entry) setObject:app forKey:@"app"];
   }
   return app;
}

/* A date's group: today, yesterday, the last 7 and 30 days, then its year. */
static NSString *dateGroup(NSDate *date, NSInteger *order) {
   NSCalendar *calendar=[NSCalendar currentCalendar];
   NSDate *today=[calendar startOfDayForDate:[NSDate date]];
   NSTimeInterval ago=[today timeIntervalSinceDate:date];

   if(ago<=0) { *order=0; return text(@"Today"); }
   if(ago<=86400) { *order=1; return text(@"Yesterday"); }
   if(ago<=7*86400) { *order=2; return text(@"Previous 7 Days"); }
   if(ago<=30*86400) { *order=3; return text(@"Previous 30 Days"); }
   NSInteger year=[calendar component:NSCalendarUnitYear fromDate:date];
   *order=10000-year;
   return [NSString stringWithFormat:@"%ld",(long)year];
}

static NSString *sizeGroup(NSDictionary *entry, NSInteger *order) {
   if([[entry objectForKey:@"folder"] boolValue]) { *order=0; return text(@"Folders"); }
   unsigned long long s=sizeOf(entry);
   if(s==0) { *order=1; return text(@"Zero KB"); }
   if(s<100000) { *order=2; return text(@"Less than 100 KB"); }
   if(s<1000000) { *order=3; return text(@"100 KB to 1 MB"); }
   if(s<100000000) { *order=4; return text(@"1 MB to 100 MB"); }
   if(s<1000000000) { *order=5; return text(@"100 MB to 1 GB"); }
   *order=6;
   return text(@"More than 1 GB");
}

/* The entries in groups (titled, in order), or one group with no title. */
static NSArray *grouped(NSArray *entries, NSInteger group) {
   if(group==GroupNone || [entries count]==0)
      return [NSArray arrayWithObject:[NSDictionary dictionaryWithObjectsAndKeys:@"",@"title",entries,@"entries",nil]];
   NSMutableDictionary *byTitle=[NSMutableDictionary dictionary], *orders=[NSMutableDictionary dictionary];
   for(NSDictionary *entry in entries) {
      NSString *title;
      NSInteger order=0;
      switch(group) {
         case GroupName: {
            NSString *name=[[entry objectForKey:@"name"] uppercaseString];
            unichar c=[name length] ? [name characterAtIndex:0] : '#';
            title=[[NSCharacterSet letterCharacterSet] characterIsMember:c] ? [NSString stringWithCharacters:&c length:1] : @"#";
            order=[title isEqualToString:@"#"] ? 0 : 1;
            break;
         }
         case GroupKind: title=kindOf(entry); order=[title isEqualToString:text(@"Folder")] ? 0 : 1; break;
         case GroupApplication: title=applicationOf(entry); break;
         case GroupSize: title=sizeGroup(entry,&order); break;
         case GroupTags: {
            NSArray *tags=tagsOf(entry);
            title=[tags count] ? [tags objectAtIndex:0] : text(@"No Tags");
            order=[tags count] ? 0 : 1;
            break;
         }
         default: title=dateGroup(dateOf(entry,group),&order); break;
      }
      NSMutableArray *list=[byTitle objectForKey:title];
      if(list==nil) {
         list=[NSMutableArray array];
         [byTitle setObject:list forKey:title];
         [orders setObject:[NSNumber numberWithInteger:order] forKey:title];
      }
      [list addObject:entry];
   }
   NSArray *titles=[[byTitle allKeys] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
      NSComparisonResult r=[[orders objectForKey:a] compare:[orders objectForKey:b]];
      return r!=NSOrderedSame ? r : [a localizedStandardCompare:b];
   }];
   NSMutableArray *sections=[NSMutableArray array];
   for(NSString *title in titles)
      [sections addObject:[NSDictionary dictionaryWithObjectsAndKeys:title,@"title",[byTitle objectForKey:title],@"entries",nil]];
   return sections;
}

@interface NSOpenPanelBrowser ()
-(void)itemsSelectionChanged;
-(void)activate:(NSDictionary *)entry;
-(void)goUp;
-(void)sidebarChose:(NSString *)path;
-(NSString *)subtitleOf:(NSDictionary *)entry;
-(NSImage *)iconOf:(NSDictionary *)entry;
-(NSArray *)entriesOfFolder:(NSString *)folder;
@end

/* -- The bar: its grey, a line under it; the window moves from it. -- */

@interface NSOpenPanelBarView : NSView
@end

@implementation NSOpenPanelBarView
-(BOOL)mouseDownCanMoveWindow { return YES; }
-(void)drawRect:(NSRect)dirty {
   [barColor() set];
   NSRectFill(dirty);
   [lineColor() set];
   NSRectFill(NSMakeRect(0,0,NSWidth([self bounds]),1));
}
@end

/* The save panel's fields above the bar: the bar's grey, no line. */
@interface NSOpenPanelHeaderView : NSView
@end

@implementation NSOpenPanelHeaderView
-(BOOL)mouseDownCanMoveWindow { return YES; }
-(void)drawRect:(NSRect)dirty {
   [barColor() set];
   NSRectFill(dirty);
}
@end

/* The bottom: the content's colour, a line above it. */
@interface NSOpenPanelBottomView : NSView
@end

@implementation NSOpenPanelBottomView
-(void)drawRect:(NSRect)dirty {
   [barColor() set];
   NSRectFill(dirty);
   [lineColor() set];
   NSRectFill(NSMakeRect(0,NSHeight([self bounds])-1,NSWidth([self bounds]),1));
}
@end

/* -- The sidebar: Favorites and Locations. -- */

@interface NSOpenPanelSidebar : NSView {
@public
   NSOpenPanelBrowser *_browser;
   NSArray *_rows;     /* dictionaries: title (a header) or name, path */
   NSString *_chosen;
}
@end

@implementation NSOpenPanelSidebar

-(void)dealloc {
   [_rows release];
   [_chosen release];
   [super dealloc];
}

-(BOOL)isFlipped { return YES; }
-(BOOL)mouseDownCanMoveWindow { return NO; }

-(void)reload {
   NSFileManager *fm=[NSFileManager defaultManager];
   NSString *home=NSHomeDirectory();
   NSMutableArray *rows=[NSMutableArray array];

   [rows addObject:[NSDictionary dictionaryWithObject:text(@"Favorites") forKey:@"title"]];
   NSArray *favorites=[NSArray arrayWithObjects:@"/Applications",[home stringByAppendingPathComponent:@"Desktop"],
      [home stringByAppendingPathComponent:@"Documents"],[home stringByAppendingPathComponent:@"Downloads"],home,nil];
   NSArray *names=[NSArray arrayWithObjects:text(@"Applications"),text(@"Desktop"),text(@"Documents"),text(@"Downloads"),
      [home lastPathComponent],nil];
   for(NSUInteger i=0;i<[favorites count];i++) {
      BOOL isDir=NO;
      if([fm fileExistsAtPath:[favorites objectAtIndex:i] isDirectory:&isDir] && isDir)
         [rows addObject:[NSDictionary dictionaryWithObjectsAndKeys:[names objectAtIndex:i],@"name",[favorites objectAtIndex:i],@"path",nil]];
   }
   [rows addObject:[NSDictionary dictionaryWithObject:text(@"Locations") forKey:@"title"]];
   [rows addObject:[NSDictionary dictionaryWithObjectsAndKeys:folderTitle(@"/"),@"name",@"/",@"path",nil]];
   for(NSString *volume in [[fm contentsOfDirectoryAtPath:@"/Volumes" error:NULL] sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
      NSString *path=[@"/Volumes" stringByAppendingPathComponent:volume];
      NSString *target=[fm destinationOfSymbolicLinkAtPath:path error:NULL];
      if([volume hasPrefix:@"."] || [target isEqualToString:@"/"])
         continue;
      [rows addObject:[NSDictionary dictionaryWithObjectsAndKeys:volume,@"name",path,@"path",nil]];
   }
   [_rows release];
   _rows=[rows copy];
   [self setNeedsDisplay:YES];
}

-(void)setChosen:(NSString *)folder {
   [_chosen release];
   _chosen=[folder copy];
   [self setNeedsDisplay:YES];
}

-(NSRect)rectOfRow:(NSUInteger)i {
   /* From the top (the window has no buttons there). */
   CGFloat y=10;
   for(NSUInteger k=0;k<i;k++)
      y+=[[_rows objectAtIndex:k] objectForKey:@"title"] ? (k ? 30 : 22) : 24;
   BOOL header=[[_rows objectAtIndex:i] objectForKey:@"title"]!=nil;
   if(header && i>0)
      y+=8;
   return NSMakeRect(8,y,NSWidth([self bounds])-16,header ? 22 : 24);
}

-(void)drawRect:(NSRect)dirty {
   NSDictionary *headerAttrs=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont boldSystemFontOfSize:11],NSFontAttributeName,
      [NSColor secondaryLabelColor],NSForegroundColorAttributeName,nil];
   NSMutableParagraphStyle *style=[[[NSMutableParagraphStyle alloc] init] autorelease];
   [style setLineBreakMode:NSLineBreakByTruncatingTail];

   [sidebarColor() set];
   NSRectFill(dirty);
   [lineColor() set];
   NSRectFill(NSMakeRect(NSWidth([self bounds])-1,0,1,NSHeight([self bounds])));
   for(NSUInteger i=0;i<[_rows count];i++) {
      NSDictionary *row=[_rows objectAtIndex:i];
      NSRect r=[self rectOfRow:i];
      if([row objectForKey:@"title"]) {
         [[row objectForKey:@"title"] drawAtPoint:NSMakePoint(NSMinX(r)+4,NSMaxY(r)-16) withAttributes:headerAttrs];
         continue;
      }
      BOOL chosen=[[row objectForKey:@"path"] isEqualToString:_chosen];
      if(chosen) {
         [[[NSColor selectedContentBackgroundColor] colorWithAlphaComponent:dark() ? 0.55 : 0.25] set];
         [[NSBezierPath bezierPathWithRoundedRect:r xRadius:6 yRadius:6] fill];
      }
      NSImage *icon=[[NSWorkspace sharedWorkspace] iconForFile:[row objectForKey:@"path"]];
      [icon drawInRect:NSMakeRect(NSMinX(r)+6,NSMinY(r)+4,16,16) fromRect:NSZeroRect operation:NSCompositeSourceOver
         fraction:1 respectFlipped:YES hints:nil];
      NSDictionary *attrs=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont systemFontOfSize:13],NSFontAttributeName,
         [NSColor controlTextColor],NSForegroundColorAttributeName,style,NSParagraphStyleAttributeName,nil];
      [[row objectForKey:@"name"] drawInRect:NSMakeRect(NSMinX(r)+28,NSMinY(r)+3,NSWidth(r)-32,18) withAttributes:attrs];
   }
}

-(void)mouseDown:(NSEvent *)event {
   NSPoint p=[self convertPoint:[event locationInWindow] fromView:nil];
   for(NSUInteger i=0;i<[_rows count];i++) {
      NSDictionary *row=[_rows objectAtIndex:i];
      if([row objectForKey:@"path"] && NSPointInRect(p,[self rectOfRow:i])) {
         [_browser sidebarChose:[row objectForKey:@"path"]];
         return;
      }
   }
}

@end

/* -- The items, as icons or a list, in groups. -- */

@interface NSOpenPanelItemsView : NSView {
@public
   NSOpenPanelBrowser *_browser;
   NSInteger _mode;
   NSArray *_sections;
   NSArray *_flat;              /* the entries in the order shown */
   NSMutableIndexSet *_selected;   /* indexes in _flat */
   BOOL _multiple;
   NSMutableArray *_frames;     /* each entry's rect */
   NSInteger _columns;          /* icons in a row */
}
@end

@implementation NSOpenPanelItemsView

-(instancetype)initWithFrame:(NSRect)frame {
   self=[super initWithFrame:frame];
   _selected=[NSMutableIndexSet new];
   _flat=[NSArray new];
   _sections=[NSArray new];
   _frames=[NSMutableArray new];
   return self;
}

-(void)dealloc {
   [_selected release];
   [_flat release];
   [_sections release];
   [_frames release];
   [super dealloc];
}

-(BOOL)isFlipped { return YES; }
-(BOOL)isOpaque { return YES; }
-(BOOL)acceptsFirstResponder { return YES; }
-(BOOL)mouseDownCanMoveWindow { return NO; }

/* Where each entry goes, and the view's height. */
-(void)layout {
   NSScrollView *scroll=[self enclosingScrollView];
   CGFloat width=scroll ? NSWidth([[scroll contentView] bounds]) : NSWidth([self frame]);
   CGFloat y=_mode==ViewList ? kListHeader : 6;
   BOOL titled=[_sections count]>1 || [[[_sections firstObject] objectForKey:@"title"] length]>0;

   [_frames removeAllObjects];
   _columns=MAX(1,(NSInteger)floor((width-16)/kIconCellWidth));
   for(NSDictionary *section in _sections) {
      NSArray *entries=[section objectForKey:@"entries"];
      if(titled)
         y+=kSectionHeader;
      for(NSUInteger i=0;i<[entries count];i++) {
         NSRect r;
         if(_mode==ViewIcons) {
            NSInteger col=(NSInteger)i%_columns, row=(NSInteger)i/_columns;
            CGFloat gap=floor((width-16-_columns*kIconCellWidth)/MAX(1,_columns));
            r=NSMakeRect(8+col*(kIconCellWidth+gap)+floor(gap/2),y+row*kIconCellHeight,kIconCellWidth,kIconCellHeight);
         } else
            r=NSMakeRect(0,y+i*kRow,width,kRow);
         [_frames addObject:[NSValue valueWithRect:r]];
      }
      if(_mode==ViewIcons)
         y+=(([entries count]+_columns-1)/_columns)*kIconCellHeight+6;
      else
         y+=[entries count]*kRow+4;
   }
   CGFloat height=MAX(y+8,scroll ? NSHeight([[scroll contentView] bounds]) : 0);
   [self setFrameSize:NSMakeSize(width,height)];
   [self setNeedsDisplay:YES];
}

-(void)setSections:(NSArray *)sections {
   NSMutableArray *flat=[NSMutableArray array];
   for(NSDictionary *s in sections)
      [flat addObjectsFromArray:[s objectForKey:@"entries"]];
   [sections retain];
   [_sections release];
   _sections=sections;
   [_flat release];
   _flat=[flat copy];
   [_selected removeAllIndexes];
   [self layout];
   [self scrollPoint:NSZeroPoint];
}

-(void)resizeWithOldSuperviewSize:(NSSize)size {
   [super resizeWithOldSuperviewSize:size];
   [self layout];
}

-(NSArray *)selectedEntries {
   NSMutableArray *list=[NSMutableArray array];
   for(NSUInteger i=[_selected firstIndex];i!=NSNotFound;i=[_selected indexGreaterThanIndex:i])
      [list addObject:[_flat objectAtIndex:i]];
   return list;
}

-(NSRect)frameOf:(NSUInteger)i {
   return [[_frames objectAtIndex:i] rectValue];
}

-(void)drawIcon:(NSDictionary *)entry in:(NSRect)r selected:(BOOL)selected key:(BOOL)key {
   BOOL enabled=[[entry objectForKey:@"enabled"] boolValue];
   NSRect iconRect=NSMakeRect(NSMidX(r)-kIconSize/2,NSMinY(r)+6,kIconSize,kIconSize);
   NSMutableParagraphStyle *style=[[[NSMutableParagraphStyle alloc] init] autorelease];
   [style setAlignment:NSCenterTextAlignment];
   [style setLineBreakMode:NSLineBreakByTruncatingMiddle];

   if(selected) {
      [[NSColor colorWithDeviceWhite:dark() ? 1 : 0 alpha:0.1] set];
      [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(iconRect,-5,-5) xRadius:6 yRadius:6] fill];
   }
   [[_browser iconOf:entry] drawInRect:iconRect fromRect:NSZeroRect operation:NSCompositeSourceOver
      fraction:enabled ? 1 : 0.4 respectFlipped:YES hints:nil];

   NSDictionary *attrs=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont systemFontOfSize:12],NSFontAttributeName,
      selected && key ? [NSColor whiteColor] : (enabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor]),
      NSForegroundColorAttributeName,style,NSParagraphStyleAttributeName,nil];
   NSString *name=fitted([entry objectForKey:@"name"],attrs,NSWidth(r)-16);
   NSSize size=[name sizeWithAttributes:attrs];
   CGFloat w=MIN(size.width+10,NSWidth(r)-6);
   NSRect nameRect=NSMakeRect(NSMidX(r)-w/2,NSMaxY(iconRect)+6,w,size.height+2);
   if(selected) {
      [(key ? [NSColor selectedContentBackgroundColor] : [NSColor unemphasizedSelectedContentBackgroundColor]) set];
      [[NSBezierPath bezierPathWithRoundedRect:nameRect xRadius:4 yRadius:4] fill];
   }
   [name drawInRect:NSInsetRect(nameRect,4,1) withAttributes:attrs];

   NSString *subtitle=[_browser subtitleOf:entry];
   if([subtitle length]) {
      NSDictionary *small=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont systemFontOfSize:10],NSFontAttributeName,
         subtitleColor(),NSForegroundColorAttributeName,style,NSParagraphStyleAttributeName,nil];
      [subtitle drawInRect:NSMakeRect(NSMinX(r)+2,NSMaxY(nameRect)+1,NSWidth(r)-4,14) withAttributes:small];
   }
}

-(void)drawRow:(NSDictionary *)entry in:(NSRect)r index:(NSUInteger)i selected:(BOOL)selected key:(BOOL)key {
   BOOL enabled=[[entry objectForKey:@"enabled"] boolValue];
   NSMutableParagraphStyle *style=[[[NSMutableParagraphStyle alloc] init] autorelease];
   [style setLineBreakMode:NSLineBreakByTruncatingTail];
   NSColor *ink=selected && key ? [NSColor whiteColor] : (enabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor]);
   NSColor *soft=selected && key ? [NSColor whiteColor] : [NSColor secondaryLabelColor];
   NSDictionary *attrs=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont systemFontOfSize:12],NSFontAttributeName,ink,NSForegroundColorAttributeName,
      style,NSParagraphStyleAttributeName,nil];
   NSDictionary *other=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont systemFontOfSize:12],NSFontAttributeName,soft,NSForegroundColorAttributeName,
      style,NSParagraphStyleAttributeName,nil];
   CGFloat w=NSWidth(r), nameW=MAX(120,w-150-90-130-30);

   if(selected) {
      [(key ? [NSColor selectedContentBackgroundColor] : [NSColor unemphasizedSelectedContentBackgroundColor]) set];
      [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r,6,0) xRadius:4 yRadius:4] fill];
   } else if(i%2) {
      [[NSColor colorWithDeviceWhite:dark() ? 1 : 0 alpha:0.035] set];
      NSRectFillUsingOperation(NSInsetRect(r,6,0),NSCompositeSourceOver);
   }
   [[_browser iconOf:entry] drawInRect:NSMakeRect(14,NSMinY(r)+2,16,16) fromRect:NSZeroRect operation:NSCompositeSourceOver
      fraction:enabled ? 1 : 0.4 respectFlipped:YES hints:nil];
   CGFloat ty=NSMinY(r)+3;
   [[entry objectForKey:@"name"] drawInRect:NSMakeRect(36,ty,nameW-10,16) withAttributes:attrs];
   static NSDateFormatter *formatter;
   if(formatter==nil) {
      formatter=[NSDateFormatter new];
      [formatter setDateStyle:NSDateFormatterMediumStyle];
      [formatter setTimeStyle:NSDateFormatterShortStyle];
   }
   [[formatter stringFromDate:dateOf(entry,GroupModified)] drawInRect:NSMakeRect(36+nameW,ty,150,16) withAttributes:other];
   NSString *size=[[entry objectForKey:@"folder"] boolValue] ? @"--" : sizeText(sizeOf(entry));
   [size drawInRect:NSMakeRect(36+nameW+150,ty,90,16) withAttributes:other];
   [kindOf(entry) drawInRect:NSMakeRect(36+nameW+240,ty,130,16) withAttributes:other];
}

-(void)drawRect:(NSRect)dirty {
   BOOL key=[[self window] firstResponder]==self;
   BOOL titled=[_sections count]>1 || [[[_sections firstObject] objectForKey:@"title"] length]>0;
   NSUInteger index=0;

   [contentColor() set];
   NSRectFill(dirty);
   if(_mode==ViewList) {
      CGFloat w=NSWidth([self bounds]), nameW=MAX(120,w-150-90-130-30);
      NSDictionary *h=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont systemFontOfSize:11],NSFontAttributeName,
         [NSColor secondaryLabelColor],NSForegroundColorAttributeName,nil];
      [text(@"Name") drawAtPoint:NSMakePoint(36,4) withAttributes:h];
      [text(@"Date Modified") drawAtPoint:NSMakePoint(36+nameW,4) withAttributes:h];
      [text(@"Size") drawAtPoint:NSMakePoint(36+nameW+150,4) withAttributes:h];
      [text(@"Kind") drawAtPoint:NSMakePoint(36+nameW+240,4) withAttributes:h];
      [lineColor() set];
      NSRectFill(NSMakeRect(0,kListHeader-1,w,1));
   }
   for(NSDictionary *section in _sections) {
      NSArray *entries=[section objectForKey:@"entries"];
      if(titled && [entries count]) {
         NSRect first=[self frameOf:index];
         NSDictionary *h=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont boldSystemFontOfSize:12],NSFontAttributeName,
            [NSColor controlTextColor],NSForegroundColorAttributeName,nil];
         [[section objectForKey:@"title"] drawAtPoint:NSMakePoint(16,NSMinY(first)-kSectionHeader+5) withAttributes:h];
         [lineColor() set];
         NSRectFill(NSMakeRect(16,NSMinY(first)-4,NSWidth([self bounds])-32,1));
      }
      for(NSUInteger i=0;i<[entries count];i++,index++) {
         NSRect r=[self frameOf:index];
         if(!NSIntersectsRect(r,dirty))
            continue;
         BOOL selected=[_selected containsIndex:index];
         if(_mode==ViewIcons)
            [self drawIcon:[entries objectAtIndex:i] in:r selected:selected key:key];
         else
            [self drawRow:[entries objectAtIndex:i] in:r index:i selected:selected key:key];
      }
   }
}

-(BOOL)becomeFirstResponder { [self setNeedsDisplay:YES]; return YES; }
-(BOOL)resignFirstResponder { [self setNeedsDisplay:YES]; return YES; }

-(NSInteger)indexAt:(NSPoint)p {
   for(NSUInteger i=0;i<[_frames count];i++) {
      NSRect r=[self frameOf:i];
      if(_mode==ViewIcons)
         r=NSInsetRect(r,8,0);
      if(NSPointInRect(p,r))
         return (NSInteger)i;
   }
   return -1;
}

/* The first entry that can be chosen from i on, in the step's direction. */
-(NSInteger)enabledFrom:(NSInteger)i step:(NSInteger)step {
   NSInteger n=(NSInteger)[_flat count];
   while(i>=0 && i<n && ![[[_flat objectAtIndex:(NSUInteger)i] objectForKey:@"enabled"] boolValue])
      i+=step>0 ? 1 : -1;
   return (i>=0 && i<n) ? i : -1;
}

-(void)select:(NSInteger)i extend:(BOOL)extend {
   if(!extend || !_multiple)
      [_selected removeAllIndexes];
   if(i>=0 && (NSUInteger)i<[_flat count] && [[[_flat objectAtIndex:(NSUInteger)i] objectForKey:@"enabled"] boolValue]) {
      [_selected addIndex:(NSUInteger)i];
      [self scrollRectToVisible:NSInsetRect([self frameOf:(NSUInteger)i],0,-6)];
   }
   [self setNeedsDisplay:YES];
   [_browser itemsSelectionChanged];
}

-(void)mouseDown:(NSEvent *)event {
   NSPoint p=[self convertPoint:[event locationInWindow] fromView:nil];
   NSInteger i=[self indexAt:p];
   BOOL extend=([event modifierFlags]&(NSCommandKeyMask|NSShiftKeyMask))!=0;

   [[self window] makeFirstResponder:self];
   if(extend && i>=0 && [_selected containsIndex:(NSUInteger)i] && _multiple) {
      [_selected removeIndex:(NSUInteger)i];
      [self setNeedsDisplay:YES];
      [_browser itemsSelectionChanged];
      return;
   }
   [self select:i extend:extend];
   if([event clickCount]==2 && i>=0)
      [_browser activate:[_flat objectAtIndex:(NSUInteger)i]];
}

-(void)keyDown:(NSEvent *)event {
   NSString *chars=[event charactersIgnoringModifiers];
   unichar c=[chars length] ? [chars characterAtIndex:0] : 0;
   NSInteger count=(NSInteger)[_flat count], current=[_selected count] ? (NSInteger)[_selected lastIndex] : -1;
   BOOL command=([event modifierFlags]&NSCommandKeyMask)!=0;
   NSInteger step=_mode==ViewIcons ? _columns : 1;

   if(c==NSUpArrowFunctionKey && command) {
      [_browser goUp];
      return;
   }
   if(c==NSDownArrowFunctionKey && command) {
      if(current>=0)
         [_browser activate:[_flat objectAtIndex:(NSUInteger)current]];
      return;
   }
   if(count==0) {
      [super keyDown:event];
      return;
   }
   NSInteger to=-2, dir=1;
   if(c==NSDownArrowFunctionKey)
      to=current<0 ? 0 : MIN(current+step,count-1);
   else if(c==NSUpArrowFunctionKey) {
      to=current<0 ? 0 : MAX(current-step,0);
      dir=-1;
   } else if(c==NSRightArrowFunctionKey && _mode==ViewIcons)
      to=current<0 ? 0 : MIN(current+1,count-1);
   else if(c==NSLeftArrowFunctionKey && _mode==ViewIcons) {
      to=current<0 ? 0 : MAX(current-1,0);
      dir=-1;
   }
   if(to==-2) {
      [super keyDown:event];
      return;
   }
   to=[self enabledFrom:to step:dir];
   if(to>=0)
      [self select:to extend:NO];
}

@end

/* -- Columns: the folder and those it was reached through, one column each. -- */

@interface NSOpenPanelColumn : NSView {
@public
   NSOpenPanelBrowser *_browser;
   id _owner;                  /* the columns view */
   NSString *_folder;
   NSArray *_entries;
   NSMutableIndexSet *_selected;
   BOOL _multiple;
}
@end

@interface NSOpenPanelColumnsView : NSView {
@public
   NSOpenPanelBrowser *_browser;
   NSMutableArray *_columns;
   BOOL _multiple;
}
-(void)column:(NSOpenPanelColumn *)column chose:(NSDictionary *)entry;
-(void)moveFrom:(NSOpenPanelColumn *)column by:(NSInteger)step;
@end

@implementation NSOpenPanelColumn

-(void)dealloc {
   [_folder release];
   [_entries release];
   [_selected release];
   [super dealloc];
}

-(BOOL)isFlipped { return YES; }
-(BOOL)isOpaque { return YES; }
-(BOOL)acceptsFirstResponder { return YES; }
-(BOOL)mouseDownCanMoveWindow { return NO; }
-(BOOL)becomeFirstResponder { [self setNeedsDisplay:YES]; return YES; }
-(BOOL)resignFirstResponder { [self setNeedsDisplay:YES]; return YES; }

-(NSDictionary *)selectedEntry {
   return [_selected count] ? [_entries objectAtIndex:[_selected lastIndex]] : nil;
}

-(void)drawRect:(NSRect)dirty {
   BOOL key=[[self window] firstResponder]==self;
   NSMutableParagraphStyle *style=[[[NSMutableParagraphStyle alloc] init] autorelease];
   [style setLineBreakMode:NSLineBreakByTruncatingTail];

   [contentColor() set];
   NSRectFill(dirty);
   [lineColor() set];
   NSRectFill(NSMakeRect(NSWidth([self bounds])-1,0,1,NSHeight([self bounds])));
   for(NSUInteger i=0;i<[_entries count];i++) {
      NSDictionary *entry=[_entries objectAtIndex:i];
      NSRect r=NSMakeRect(0,4+i*kRow,NSWidth([self bounds])-1,kRow);
      if(!NSIntersectsRect(r,dirty))
         continue;
      BOOL selected=[_selected containsIndex:i], enabled=[[entry objectForKey:@"enabled"] boolValue];
      if(selected) {
         [(key ? [NSColor selectedContentBackgroundColor] : [NSColor unemphasizedSelectedContentBackgroundColor]) set];
         [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r,5,0) xRadius:4 yRadius:4] fill];
      }
      [[_browser iconOf:entry] drawInRect:NSMakeRect(12,NSMinY(r)+2,16,16) fromRect:NSZeroRect operation:NSCompositeSourceOver
         fraction:enabled ? 1 : 0.4 respectFlipped:YES hints:nil];
      NSColor *ink=selected && key ? [NSColor whiteColor] : (enabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor]);
      NSDictionary *attrs=[NSDictionary dictionaryWithObjectsAndKeys:[NSFont systemFontOfSize:12],NSFontAttributeName,ink,
         NSForegroundColorAttributeName,style,NSParagraphStyleAttributeName,nil];
      [[entry objectForKey:@"name"] drawInRect:NSMakeRect(34,NSMinY(r)+3,NSWidth(r)-34-22,16) withAttributes:attrs];
      if([[entry objectForKey:@"folder"] boolValue])
         chevronRight(NSWidth(r)-14,NSMidY(r),[ink colorWithAlphaComponent:0.7]);
   }
}

-(void)select:(NSInteger)i extend:(BOOL)extend {
   if(!extend || !_multiple)
      [_selected removeAllIndexes];
   if(i>=0 && (NSUInteger)i<[_entries count] && [[[_entries objectAtIndex:(NSUInteger)i] objectForKey:@"enabled"] boolValue]) {
      [_selected addIndex:(NSUInteger)i];
      [self scrollRectToVisible:NSMakeRect(0,4+i*kRow,1,kRow)];
   }
   [self setNeedsDisplay:YES];
   [_owner column:self chose:[_selected count]==1 ? [self selectedEntry] : nil];
}

-(void)mouseDown:(NSEvent *)event {
   NSPoint p=[self convertPoint:[event locationInWindow] fromView:nil];
   NSInteger i=(NSInteger)floor((p.y-4)/kRow);
   BOOL extend=([event modifierFlags]&(NSCommandKeyMask|NSShiftKeyMask))!=0;

   if(p.y<4 || i>=(NSInteger)[_entries count])
      i=-1;
   [[self window] makeFirstResponder:self];
   [self select:i extend:extend];
   if([event clickCount]==2 && i>=0 && ![[[_entries objectAtIndex:(NSUInteger)i] objectForKey:@"folder"] boolValue])
      [_browser activate:[_entries objectAtIndex:(NSUInteger)i]];
}

-(void)keyDown:(NSEvent *)event {
   NSString *chars=[event charactersIgnoringModifiers];
   unichar c=[chars length] ? [chars characterAtIndex:0] : 0;
   NSInteger count=(NSInteger)[_entries count], current=[_selected count] ? (NSInteger)[_selected lastIndex] : -1;

   if((c==NSDownArrowFunctionKey || c==NSUpArrowFunctionKey) && count) {
      NSInteger dir=c==NSDownArrowFunctionKey ? 1 : -1, to=current<0 ? 0 : current+dir;
      while(to>=0 && to<count && ![[[_entries objectAtIndex:(NSUInteger)to] objectForKey:@"enabled"] boolValue])
         to+=dir;
      if(to>=0 && to<count)
         [self select:to extend:NO];
   }
   else if(c==NSRightArrowFunctionKey)
      [_owner moveFrom:self by:1];
   else if(c==NSLeftArrowFunctionKey)
      [_owner moveFrom:self by:-1];
   else
      [super keyDown:event];
}

@end

@implementation NSOpenPanelColumnsView

-(instancetype)initWithFrame:(NSRect)frame {
   self=[super initWithFrame:frame];
   _columns=[NSMutableArray new];
   return self;
}

-(void)dealloc {
   [_columns release];
   [super dealloc];
}

-(BOOL)isFlipped { return YES; }
-(BOOL)mouseDownCanMoveWindow { return NO; }

-(void)layoutColumns {
   NSScrollView *scroll=[self enclosingScrollView];
   CGFloat height=scroll ? NSHeight([[scroll contentView] bounds]) : NSHeight([self frame]);
   CGFloat width=MAX([_columns count]*kColumnWidth,scroll ? NSWidth([[scroll contentView] bounds]) : 0);

   [self setFrameSize:NSMakeSize(width,height)];
   for(NSUInteger i=0;i<[_columns count];i++) {
      NSScrollView *s=[[_columns objectAtIndex:i] enclosingScrollView];
      NSOpenPanelColumn *c=[_columns objectAtIndex:i];
      [s setFrame:NSMakeRect(i*kColumnWidth,0,kColumnWidth,height)];
      [c setFrameSize:NSMakeSize(kColumnWidth-2,MAX(8+[c->_entries count]*kRow,NSHeight([[s contentView] bounds])))];
   }
   [self setNeedsDisplay:YES];
}

-(void)resizeWithOldSuperviewSize:(NSSize)size {
   [super resizeWithOldSuperviewSize:size];
   [self layoutColumns];
}

-(void)drawRect:(NSRect)dirty {
   [contentColor() set];
   NSRectFill(dirty);
}

-(void)removeColumnsAfter:(NSUInteger)index {
   while([_columns count]>index+1) {
      [[[_columns lastObject] enclosingScrollView] removeFromSuperview];
      [_columns removeLastObject];
   }
}

-(NSOpenPanelColumn *)addColumnFor:(NSString *)folder {
   NSScrollView *s=[[[NSScrollView alloc] initWithFrame:NSMakeRect(0,0,kColumnWidth,100)] autorelease];
   NSOpenPanelColumn *c=[[[NSOpenPanelColumn alloc] initWithFrame:NSMakeRect(0,0,kColumnWidth-2,100)] autorelease];

   [s setHasVerticalScroller:YES];
   [s setBorderType:NSNoBorder];
   c->_browser=_browser;
   c->_owner=self;
   c->_folder=[folder copy];
   c->_entries=[[_browser entriesOfFolder:folder] retain];
   c->_selected=[NSMutableIndexSet new];
   c->_multiple=_multiple;
   [s setDocumentView:c];
   [self addSubview:s];
   [_columns addObject:c];
   return c;
}

/* The folder's column after those of the folders above it (from the
   home folder, or the volume's top). */
-(void)showFolder:(NSString *)folder {
   NSString *home=NSHomeDirectory();
   NSMutableArray *chain=[NSMutableArray array];

   for(NSString *f=folder;;f=[f stringByDeletingLastPathComponent]) {
      [chain insertObject:f atIndex:0];
      if([f isEqualToString:home] || [f isEqualToString:@"/"] || [f length]==0 || [chain count]>=4)
         break;
   }
   while([_columns count]) {
      [[[_columns lastObject] enclosingScrollView] removeFromSuperview];
      [_columns removeLastObject];
   }
   for(NSUInteger i=0;i<[chain count];i++) {
      NSOpenPanelColumn *c=[self addColumnFor:[chain objectAtIndex:i]];
      if(i+1<[chain count]) {
         NSString *next=[[chain objectAtIndex:i+1] lastPathComponent];
         for(NSUInteger k=0;k<[c->_entries count];k++)
            if([[[c->_entries objectAtIndex:k] objectForKey:@"name"] isEqualToString:next])
               [c->_selected addIndex:k];
      }
   }
   [self layoutColumns];
   [self scrollRectToVisible:NSMakeRect(NSWidth([self frame])-1,0,1,1)];
}

-(void)column:(NSOpenPanelColumn *)column chose:(NSDictionary *)entry {
   NSUInteger index=[_columns indexOfObjectIdenticalTo:column];

   [self removeColumnsAfter:index];
   if(entry!=nil && [[entry objectForKey:@"folder"] boolValue]) {
      [self addColumnFor:[entry objectForKey:@"path"]];
      [self layoutColumns];
      [self scrollRectToVisible:NSMakeRect(NSWidth([self frame])-1,0,1,1)];
   } else
      [self layoutColumns];
   [_browser itemsSelectionChanged];
}

-(void)moveFrom:(NSOpenPanelColumn *)column by:(NSInteger)step {
   NSUInteger index=[_columns indexOfObjectIdenticalTo:column];
   NSInteger to=(NSInteger)index+step;

   if(to<0 || to>=(NSInteger)[_columns count])
      return;
   NSOpenPanelColumn *c=[_columns objectAtIndex:(NSUInteger)to];
   [[self window] makeFirstResponder:c];
   if(step>0 && [c->_selected count]==0 && [c->_entries count])
      [c select:0 extend:NO];
   else if(step<0)
      [self column:c chose:[c selectedEntry]];
}

/* The column chosen in last: its selection, or its folder. */
-(NSOpenPanelColumn *)activeColumn {
   NSResponder *r=[[self window] firstResponder];
   if([_columns containsObject:r])
      return (NSOpenPanelColumn *)r;
   return [_columns lastObject];
}

-(NSArray *)selectedEntries {
   NSOpenPanelColumn *c=[self activeColumn];
   NSMutableArray *list=[NSMutableArray array];
   for(NSUInteger i=[c->_selected firstIndex];i!=NSNotFound;i=[c->_selected indexGreaterThanIndex:i])
      [list addObject:[c->_entries objectAtIndex:i]];
   return list;
}

/* The folder shown last (the one a folder chosen opens). */
-(NSString *)folder {
   return ((NSOpenPanelColumn *)[_columns lastObject])->_folder;
}

@end

/* -- The browser itself. -- */

@implementation NSOpenPanelBrowser {
   NSSavePanel *_panel;          /* not retained: the panel keeps the browser */
   NSView *_header, *_accessory;
   NSButton *_barButton, *_leftButton;
   NSString *_folder;
   NSMutableArray *_back, *_forward;
   NSArray *_entries;            /* the folder's, before the search */
   NSInteger _view, _group;
   BOOL _hidesSidebar, _multiple;
   NSView *_content;
   NSOpenPanelBarView *_bar;
   NSOpenPanelSidebar *_sidebar;
   NSScrollView *_itemsScroll, *_columnsScroll;
   NSOpenPanelItemsView *_items;
   NSOpenPanelColumnsView *_columns;
   NSSegmentedControl *_history;
   NSButton *_viewButton, *_groupButton, *_open;
   NSPopUpButton *_where;
   NSArray *_whereFolders;
   NSSearchField *_search;
   NSTextField *_message;
   NSMutableDictionary *_icons, *_subtitles;
}

-(instancetype)initWithPanel:(NSSavePanel *)panel {
   self=[super init];
   NSUserDefaults *defaults=[NSUserDefaults standardUserDefaults];
   _panel=panel;
   _back=[NSMutableArray new];
   _forward=[NSMutableArray new];
   _icons=[NSMutableDictionary new];
   _subtitles=[NSMutableDictionary new];
   _view=MAX(0,MIN(2,[defaults integerForKey:kViewKey]));
   _group=MAX(0,MIN(9,[defaults integerForKey:kGroupKey]));
   _hidesSidebar=[defaults boolForKey:kSidebarKey];
   return self;
}

-(void)dealloc {
   [[NSNotificationCenter defaultCenter] removeObserver:self];
   [_folder release];
   [_back release];
   [_forward release];
   [_entries release];
   [_whereFolders release];
   [_icons release];
   [_subtitles release];
   [_content release];
   [super dealloc];
}

-(NSButton *)menuButton:(NSImage *)image tip:(NSString *)tip action:(SEL)action {
   NSButton *b=[[[NSButton alloc] initWithFrame:NSMakeRect(0,0,52,kControl)] autorelease];
   [b setBezelStyle:NSRoundedBezelStyle];
   [b setImage:image];
   [b setImagePosition:NSImageOnly];
   [b setTitle:@""];
   [b setTarget:self];
   [b setAction:action];
   [b setToolTip:tip];
   [b sendActionOn:NSEventMaskLeftMouseDown];
   return b;
}

-(NSView *)contentViewWithHeader:(NSView *)header barButton:(NSButton *)barButton leftButton:(NSButton *)leftButton
   accessory:(NSView *)accessory message:(NSString *)message prompt:(NSString *)prompt multiple:(BOOL)multiple {
   /* An accessory view laid out by constraints (TextMate's starts with no
      size) gets its fitting size first, so the panel is sized and placed
      for it. */
   if(accessory!=nil && [[accessory constraints] count]>0) {
      NSSize fit=[accessory fittingSize];
      if(fit.width>0 && fit.height>0)
         [accessory setFrameSize:fit];
   }
   CGFloat width=720, height=(header ? 250+NSHeight([header frame]) : 420)+(accessory ? NSHeight([accessory frame])+12 : 0);
   _multiple=multiple;
   _content=[[NSView alloc] initWithFrame:NSMakeRect(0,0,width,height)];
   width=MAX(width,accessory ? NSWidth([accessory frame])+kSidebarWidth+40 : 0);
   [_content setFrameSize:NSMakeSize(width,height)];

   _sidebar=[[[NSOpenPanelSidebar alloc] initWithFrame:NSMakeRect(0,0,kSidebarWidth,height)] autorelease];
   _sidebar->_browser=self;
   [_sidebar setAutoresizingMask:NSViewHeightSizable];
   [_sidebar reload];
   [_content addSubview:_sidebar];

   _bar=[[[NSOpenPanelBarView alloc] initWithFrame:NSMakeRect(kSidebarWidth,height-kBar,width-kSidebarWidth,kBar)] autorelease];
   [_bar setAutoresizingMask:NSViewWidthSizable|NSViewMinYMargin];
   [_content addSubview:_bar];

   _history=[[[NSSegmentedControl alloc] initWithFrame:NSMakeRect(0,0,52,kControl)] autorelease];
   [_history setSegmentCount:2];
   [[_history cell] setTrackingMode:NSSegmentSwitchTrackingMomentary];
   [_history setImage:arrowPicture(YES) forSegment:0];
   [_history setImage:arrowPicture(NO) forSegment:1];
   [_history setWidth:24 forSegment:0];
   [_history setWidth:24 forSegment:1];
   [[_history cell] setToolTip:text(@"Back") forSegment:0];
   [[_history cell] setToolTip:text(@"Forward") forSegment:1];
   [_history setTarget:self];
   [_history setAction:@selector(history:)];
   [_bar addSubview:_history];

   _viewButton=[self menuButton:viewPicture() tip:text(@"View") action:@selector(showViewMenu:)];
   [_bar addSubview:_viewButton];
   _groupButton=[self menuButton:groupPicture() tip:text(@"Group") action:@selector(showGroupMenu:)];
   [_bar addSubview:_groupButton];

   _where=[[[NSPopUpButton alloc] initWithFrame:NSMakeRect(0,0,230,kControl) pullsDown:NO] autorelease];
   [_where setTarget:self];
   [_where setAction:@selector(chooseWhere:)];
   [_bar addSubview:_where];

   _search=[[[NSSearchField alloc] initWithFrame:NSMakeRect(0,0,180,kControl)] autorelease];
   [[_search cell] setPlaceholderString:text(@"Search")];
   [_search setSendsSearchStringImmediately:YES];
   [_search setTarget:self];
   [_search setAction:@selector(search:)];
   [_bar addSubview:_search];
   if(barButton!=nil) {
      _barButton=barButton;
      [_bar addSubview:barButton];
   }
   if(header!=nil) {
      NSOpenPanelHeaderView *band=[[[NSOpenPanelHeaderView alloc] initWithFrame:[header frame]] autorelease];
      [header setFrameOrigin:NSZeroPoint];
      [header setAutoresizingMask:NSViewWidthSizable];
      [band addSubview:header];
      [_content addSubview:band];
      _header=band;
   }
   if(accessory!=nil) {
      [accessory removeFromSuperview];
      [_content addSubview:accessory];
      _accessory=accessory;
   }

   CGFloat top=height-kBar;
   if([message length]) {
      _message=[[[NSTextField alloc] initWithFrame:NSMakeRect(kSidebarWidth+16,top-24,width-kSidebarWidth-32,18)] autorelease];
      [_message setStringValue:message];
      [_message setEditable:NO];
      [_message setBordered:NO];
      [_message setDrawsBackground:NO];
      [_message setAutoresizingMask:NSViewWidthSizable|NSViewMinYMargin];
      [_content addSubview:_message];
      top-=28;
   }

   NSRect area=NSMakeRect(kSidebarWidth,kBottom,width-kSidebarWidth,top-kBottom);
   _itemsScroll=[[[NSScrollView alloc] initWithFrame:area] autorelease];
   [_itemsScroll setHasVerticalScroller:YES];
   [_itemsScroll setBorderType:NSNoBorder];
   [_itemsScroll setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];
   _items=[[[NSOpenPanelItemsView alloc] initWithFrame:[[_itemsScroll contentView] bounds]] autorelease];
   _items->_browser=self;
   _items->_multiple=multiple;
   _items->_mode=_view==ViewList ? ViewList : ViewIcons;
   [_itemsScroll setDocumentView:_items];
   [_content addSubview:_itemsScroll];

   _columnsScroll=[[[NSScrollView alloc] initWithFrame:area] autorelease];
   [_columnsScroll setHasHorizontalScroller:YES];
   [_columnsScroll setBorderType:NSNoBorder];
   [_columnsScroll setAutoresizingMask:NSViewWidthSizable|NSViewHeightSizable];
   _columns=[[[NSOpenPanelColumnsView alloc] initWithFrame:[[_columnsScroll contentView] bounds]] autorelease];
   _columns->_browser=self;
   _columns->_multiple=multiple;
   [_columnsScroll setDocumentView:_columns];
   [_content addSubview:_columnsScroll];

   NSOpenPanelBottomView *bottom=[[[NSOpenPanelBottomView alloc] initWithFrame:NSMakeRect(kSidebarWidth,0,width-kSidebarWidth,kBottom)] autorelease];
   [bottom setAutoresizingMask:NSViewWidthSizable];
   [_content addSubview:bottom];
   _open=[[[NSButton alloc] initWithFrame:NSMakeRect(NSWidth([bottom frame])-104,13,86,26)] autorelease];
   [_open setTitle:[prompt length] ? prompt : text(@"Open")];
   [_open setBezelStyle:NSRoundedBezelStyle];
   [_open setKeyEquivalent:@"\r"];
   [_open setTag:1];
   [_open setTarget:_panel];
   [_open setAction:@selector(_open:)];
   [_open setAutoresizingMask:NSViewMinXMargin];
   [bottom addSubview:_open];
   NSButton *cancel=[[[NSButton alloc] initWithFrame:NSMakeRect(NSWidth([bottom frame])-200,13,86,26)] autorelease];
   [cancel setTitle:text(@"Cancel")];
   [cancel setBezelStyle:NSRoundedBezelStyle];
   [cancel setKeyEquivalent:@"\033"];
   [cancel setTarget:_panel];
   [cancel setAction:@selector(_cancelOpen:)];
   [cancel setAutoresizingMask:NSViewMinXMargin];
   [bottom addSubview:cancel];
   if(leftButton!=nil) {
      [leftButton setFrameOrigin:NSMakePoint(18,13)];
      [bottom addSubview:leftButton];
      _leftButton=leftButton;
   }

   [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(contentResized:)
      name:NSViewFrameDidChangeNotification object:_content];
   [_content setPostsFrameChangedNotifications:YES];
   [self applyLayout];
   return _content;
}

/* The sidebar shown or not; the bar's controls laid out (the search field
   takes what is left); the view chosen shown. */
-(void)applyLayout {
   NSRect b=[_content bounds];
   CGFloat left=_hidesSidebar ? 0 : kSidebarWidth;
   CGFloat y=floor((kBar-kControl)/2), x;

   [_sidebar setHidden:_hidesSidebar];
   CGFloat headerHeight=_header ? NSHeight([_header frame]) : 0;
   [_sidebar setFrame:NSMakeRect(0,0,kSidebarWidth,NSHeight(b))];
   [_header setFrame:NSMakeRect(left,NSHeight(b)-headerHeight,NSWidth(b)-left,headerHeight)];
   [_bar setFrame:NSMakeRect(left,NSHeight(b)-headerHeight-kBar,NSWidth(b)-left,kBar)];
   /* Without the sidebar, the bar starts at the window's edge. */
   x=12;
   [_history setFrame:NSMakeRect(x,y,52,kControl)];
   x+=52+8;
   [_viewButton setFrame:NSMakeRect(x,y,52,kControl)];
   x+=52+6;
   [_groupButton setFrame:NSMakeRect(x,y,52,kControl)];
   x+=52+8;
   CGFloat room=NSWidth([_bar frame])-x-12-(_barButton ? kControl+6 : 0);
   CGFloat whereWidth=MIN(230,MAX(120,room-8-150));
   [_where setFrame:NSMakeRect(x,y,whereWidth,kControl)];
   x+=whereWidth+8;
   if(_barButton!=nil) {
      [_barButton setFrame:NSMakeRect(x-2,y,kControl,kControl)];
      x+=kControl+6;
   }
   [_search setFrame:NSMakeRect(x,y,MAX(60,NSWidth([_bar frame])-x-12),kControl)];

   CGFloat top=NSHeight(b)-headerHeight-kBar-(_message ? 28 : 0);
   CGFloat bottom=kBottom+(_accessory ? NSHeight([_accessory frame])+12 : 0);
   NSRect area=NSMakeRect(left,bottom,NSWidth(b)-left,top-bottom);
   [_message setFrame:NSMakeRect(left+16,NSHeight(b)-headerHeight-kBar-24,NSWidth(b)-left-32,18)];
   [_accessory setFrameOrigin:NSMakePoint(left+floor((NSWidth(b)-left-NSWidth([_accessory frame]))/2),kBottom+6)];
   [_itemsScroll setFrame:area];
   [_columnsScroll setFrame:area];
   for(NSView *v in [_content subviews])
      if([v isKindOfClass:[NSOpenPanelBottomView class]])
         [v setFrame:NSMakeRect(left,0,NSWidth(b)-left,kBottom)];
   [_itemsScroll setHidden:_view==ViewColumns];
   [_columnsScroll setHidden:_view!=ViewColumns];
   [_groupButton setEnabled:_view!=ViewColumns];
   [_items layout];
   [_columns layoutColumns];
   [_content setNeedsDisplay:YES];
}

-(void)contentResized:(NSNotification *)note {
   [self applyLayout];
}

-(NSResponder *)firstResponder {
   return _view==ViewColumns ? (NSResponder *)[_columns activeColumn] : (NSResponder *)_items;
}

-(void)setOpenEnabled:(BOOL)enabled {
   [_open setEnabled:enabled];
}

/* -- The folder's entries. -- */

-(NSArray *)entriesOfFolder:(NSString *)folder {
   NSArray *names=[[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL];
   NSMutableArray *entries=[NSMutableArray array];

   for(NSString *name in [names sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
      if([name hasPrefix:@"."] && ![_panel showsHiddenFiles])
         continue;
      NSString *path=[folder stringByAppendingPathComponent:name];
      BOOL browse=[_panel _isFolderToBrowse:path];
      NSString *shown=[name hasSuffix:@".app"] ? [name stringByDeletingPathExtension] : name;
      [entries addObject:[NSDictionary dictionaryWithObjectsAndKeys:shown,@"name",path,@"path",
         [NSNumber numberWithBool:browse],@"folder",
         [NSNumber numberWithBool:browse || [_panel _canChoosePath:path folder:NO]],@"enabled",
         [NSMutableDictionary dictionary],@"facts",nil]];
   }
   return entries;
}

-(NSImage *)iconOf:(NSDictionary *)entry {
   NSString *path=[entry objectForKey:@"path"];
   NSImage *icon=[_icons objectForKey:path];

   if(icon==nil) {
      /* Pictures show themselves (those of a reasonable size). */
      if(isImagePath(path) && sizeOf(entry)<20000000)
         icon=[[[NSImage alloc] initWithContentsOfFile:path] autorelease];
      if(icon==nil || [icon size].width<1)
         icon=[[NSWorkspace sharedWorkspace] iconForFile:path];
      if(icon!=nil)
         [_icons setObject:icon forKey:path];
   }
   return icon;
}

/* Under an icon: a folder's number of items, a picture's size in pixels,
   else the file's size. */
-(NSString *)subtitleOf:(NSDictionary *)entry {
   NSString *path=[entry objectForKey:@"path"];
   NSString *subtitle=[_subtitles objectForKey:path];

   if(subtitle==nil) {
      if([[entry objectForKey:@"folder"] boolValue]) {
         NSUInteger n=0;
         for(NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:path error:NULL])
            if(![name hasPrefix:@"."])
               n++;
         subtitle=n==1 ? text(@"1 item") : [NSString stringWithFormat:text(@"%lu items"),(unsigned long)n];
      } else if(isImagePath(path)) {
         NSImageRep *rep=[NSImageRep imageRepWithContentsOfFile:path];
         subtitle=rep ? [NSString stringWithFormat:@"%ld×%ld",(long)[rep pixelsWide],(long)[rep pixelsHigh]] : @"";
      } else if([[entry objectForKey:@"path"] hasSuffix:@".app"])
         subtitle=@"";
      else
         subtitle=sizeText(sizeOf(entry));
      [_subtitles setObject:subtitle forKey:path];
   }
   return subtitle;
}

/* The entries shown: the folder's, those whose name has the search's
   text when there is one; grouped. */
-(void)reloadItems {
   NSString *query=[_search stringValue];
   NSArray *shown=_entries;

   if([query length]) {
      NSMutableArray *found=[NSMutableArray array];
      for(NSDictionary *entry in _entries)
         if([[entry objectForKey:@"name"] rangeOfString:query options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch].location!=NSNotFound)
            [found addObject:entry];
      shown=found;
   }
   [_items setSections:grouped(shown,_group)];
   [_panel _selectionChanged];
}

-(void)fillWhere {
   NSMutableArray *folders=[NSMutableArray array];

   [_where removeAllItems];
   for(NSString *f=_folder;;f=[f stringByDeletingLastPathComponent]) {
      [folders addObject:f];
      NSString *title=folderTitle(f);
      [[_where menu] addItemWithTitle:title action:NULL keyEquivalent:@""];
      NSImage *icon=[[[[NSWorkspace sharedWorkspace] iconForFile:f] copy] autorelease];
      [icon setSize:NSMakeSize(16,16)];
      [[[_where menu] itemAtIndex:[[_where menu] numberOfItems]-1] setImage:icon];
      if([f isEqualToString:@"/"] || [f length]==0)
         break;
   }
   [_where selectItemAtIndex:0];
   [_whereFolders release];
   _whereFolders=[folders copy];
}

-(BOOL)showFolder:(NSString *)folder {
   NSArray *entries;
   BOOL isDir=NO;

   folder=[folder stringByStandardizingPath];
   if(![[NSFileManager defaultManager] fileExistsAtPath:folder isDirectory:&isDir] || !isDir ||
      [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:NULL]==nil) {
      NSBeep();
      return NO;
   }
   entries=[self entriesOfFolder:folder];
   [_folder release];
   _folder=[folder copy];
   [_entries release];
   _entries=[entries copy];
   [_panel setDirectory:folder];
   [_search setStringValue:@""];
   [self fillWhere];
   [_sidebar setChosen:folder];
   [_history setEnabled:[_back count]>0 forSegment:0];
   [_history setEnabled:[_forward count]>0 forSegment:1];
   if(_view==ViewColumns)
      [_columns showFolder:folder];
   [self reloadItems];
   return YES;
}

-(BOOL)goToFolder:(NSString *)folder {
   NSString *was=[[_folder retain] autorelease];
   folder=[folder stringByStandardizingPath];
   if(was!=nil && ![was isEqualToString:folder]) {
      [_back addObject:was];
      [_forward removeAllObjects];
   }
   if(![self showFolder:folder]) {
      if(was!=nil && ![was isEqualToString:folder])
         [_back removeLastObject];
      return NO;
   }
   return YES;
}

-(NSString *)folder {
   return _view==ViewColumns ? [_columns folder] : _folder;
}

-(NSArray *)selectedEntries {
   return _view==ViewColumns ? [_columns selectedEntries] : [_items selectedEntries];
}

-(void)itemsSelectionChanged {
   [_panel _selectionChanged];
}

-(void)activate:(NSDictionary *)entry {
   if([[entry objectForKey:@"folder"] boolValue])
      [self goToFolder:[entry objectForKey:@"path"]];
   else
      [_panel _activateEntry:entry];
}

-(void)goUp {
   if(![_folder isEqualToString:@"/"])
      [self goToFolder:[_folder stringByDeletingLastPathComponent]];
}

-(void)sidebarChose:(NSString *)path {
   [self goToFolder:path];
   [[_content window] makeFirstResponder:[self firstResponder]];
}

/* -- The bar's controls. -- */

-(void)history:(id)sender {
   NSInteger segment=[_history selectedSegment];
   NSMutableArray *from=segment==0 ? _back : _forward, *to=segment==0 ? _forward : _back;
   NSString *folder;

   if([from count]==0)
      return;
   folder=[[[from lastObject] retain] autorelease];
   [from removeLastObject];
   [to addObject:_folder];
   if(![self showFolder:folder])
      [to removeLastObject];
}

-(void)chooseWhere:(id)sender {
   NSInteger i=[_where indexOfSelectedItem];
   if(i>0 && (NSUInteger)i<[_whereFolders count])
      [self goToFolder:[_whereFolders objectAtIndex:(NSUInteger)i]];
}

-(void)search:(id)sender {
   [self reloadItems];
}

-(void)popUp:(NSMenu *)menu under:(NSView *)view {
   [menu setAutoenablesItems:NO];
   [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(0,-4) inView:view];
}

-(NSMenuItem *)add:(NSString *)title to:(NSMenu *)menu action:(SEL)action tag:(NSInteger)tag on:(BOOL)on {
   NSMenuItem *item=[menu addItemWithTitle:title action:action keyEquivalent:@""];
   [item setTarget:self];
   [item setTag:tag];
   [item setState:on ? NSOnState : NSOffState];
   return item;
}

-(void)showViewMenu:(id)sender {
   NSMenu *menu=[[[NSMenu alloc] initWithTitle:@""] autorelease];

   [self add:text(@"Show Sidebar") to:menu action:@selector(toggleSidebar:) tag:0 on:!_hidesSidebar];
   [menu addItem:[NSMenuItem separatorItem]];
   [[menu addItemWithTitle:text(@"Show items as:") action:NULL keyEquivalent:@""] setEnabled:NO];
   [self add:text(@"Icons") to:menu action:@selector(chooseView:) tag:ViewIcons on:_view==ViewIcons];
   [self add:text(@"List") to:menu action:@selector(chooseView:) tag:ViewList on:_view==ViewList];
   [self add:text(@"Columns") to:menu action:@selector(chooseView:) tag:ViewColumns on:_view==ViewColumns];
   [self popUp:menu under:_viewButton];
}

-(void)showGroupMenu:(id)sender {
   NSMenu *menu=[[[NSMenu alloc] initWithTitle:@""] autorelease];
   NSArray *titles=[NSArray arrayWithObjects:@"None",@"Name",@"Kind",@"Application",@"Date Last Opened",@"Date Added",
      @"Date Modified",@"Date Created",@"Size",@"Tags",nil];

   [[menu addItemWithTitle:text(@"Group items by:") action:NULL keyEquivalent:@""] setEnabled:NO];
   for(NSUInteger i=0;i<[titles count];i++)
      [self add:text([titles objectAtIndex:i]) to:menu action:@selector(chooseGroup:) tag:(NSInteger)i on:_group==(NSInteger)i];
   [self popUp:menu under:_groupButton];
}

-(void)toggleSidebar:(id)sender {
   _hidesSidebar=!_hidesSidebar;
   [[NSUserDefaults standardUserDefaults] setBool:_hidesSidebar forKey:kSidebarKey];
   [self applyLayout];
}

-(void)chooseView:(id)sender {
   NSInteger was=_view;
   _view=[sender tag];
   [[NSUserDefaults standardUserDefaults] setInteger:_view forKey:kViewKey];
   if(_view!=ViewColumns)
      _items->_mode=_view;
   [self applyLayout];
   if(_view==ViewColumns && was!=ViewColumns)
      [_columns showFolder:_folder];
   else if(was==ViewColumns && _view!=ViewColumns)
      [self showFolder:[_columns folder]];
   [[_content window] makeFirstResponder:[self firstResponder]];
   [_panel _selectionChanged];
}

-(void)chooseGroup:(id)sender {
   _group=[sender tag];
   [[NSUserDefaults standardUserDefaults] setInteger:_group forKey:kGroupKey];
   [self reloadItems];
}

@end
