/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <AppKit/NSTextAttachment.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSFileWrapper.h>
#import <Foundation/NSException.h>
#import <Foundation/NSCharacterSet.h>
#import "NSAppKitSecureDecoding.h"

@implementation NSTextAttachment

/* Minkar: the image a file shows in text: its contents when they are an
   image, else its icon (none when it has no icon). */
static NSImage *imageOfFileWrapper(NSFileWrapper *fileWrapper) {
   NSImage *image=nil;

   if([fileWrapper isRegularFile]){
    NSData *contents=[fileWrapper regularFileContents];

    if([contents length]>0)
     image=[[[NSImage alloc] initWithData:contents] autorelease];
   }
   return (image!=nil)?image:[fileWrapper icon];
}

/* As the documentation says, the attachment's cell is an
   NSTextAttachmentCell showing the file's image. */
-initWithFileWrapper:(NSFileWrapper *)fileWrapper {
   NSTextAttachmentCell *cell;

   _fileWrapper=[fileWrapper retain];
   cell=[[NSTextAttachmentCell alloc] initImageCell:imageOfFileWrapper(fileWrapper)];
   [cell setAttachment:self];
   _cell=cell;
   return self;
}

-init {
   return [self initWithFileWrapper:nil];
}

-(void)dealloc {
   [_fileWrapper release];
   [_cell release];
   [super dealloc];
}

-(NSFileWrapper *)fileWrapper {
   return _fileWrapper;
}

-(id <NSTextAttachmentCell>)attachmentCell {
   return _cell;
}

-(void)setFileWrapper:(NSFileWrapper *)fileWrapper {
   fileWrapper=[fileWrapper retain];
   [_fileWrapper release];
   _fileWrapper=fileWrapper;
}

-(void)setAttachmentCell:(id <NSTextAttachmentCell>)cell {
   cell=[cell retain];
   [_cell release];
   _cell=cell;
   [cell setAttachment:self];
}

/* Archiving (the documentation of NSSecureCoding).
   MINKAR-INTERFACE-UNSOURCED: the keys an attachment is archived under;
   the tree did not archive attachments and no public source gives the
   reference's keys, so each holds its own name. What is archived is the
   file of a regular file wrapper: its contents and its name (a file
   wrapper of a directory or a link is not archived; its attachment comes
   back without a file). The contents are data; the name a string that is
   a file's name only (not empty, no "/", no NUL, not "." or ".."), so a
   wrapper written out later stays in its directory. */
+(BOOL)supportsSecureCoding {
   return YES;
}

-(void)encodeWithCoder:(NSCoder *)coder {
   if(![coder allowsKeyedCoding])
    [NSException raise:NSInvalidArgumentException format:@"%@ can not encodeWithCoder:%@",[self class],[coder class]];
   if([_fileWrapper isRegularFile]){
    [coder encodeObject:[_fileWrapper regularFileContents] forKey:@"NSTextAttachmentFileContents"];
    [coder encodeObject:[_fileWrapper preferredFilename] forKey:@"NSTextAttachmentFileName"];
   }
}

static BOOL isFileName(NSString *name){
   return [name length]>0 && [name rangeOfString:@"/"].location==NSNotFound &&
    [name rangeOfCharacterFromSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0,1)]].location==NSNotFound && ![name isEqualToString:@"."] && ![name isEqualToString:@".."];
}

-initWithCoder:(NSCoder *)coder {
   NSData        *contents;
   NSString      *name;
   NSFileWrapper *wrapper=nil;

   if(![coder allowsKeyedCoding]){
    [self release];
    [NSException raise:NSInvalidArgumentException format:@"NSTextAttachment can not initWithCoder:%@",[coder class]];
    return nil;
   }
   contents=[coder decodeObjectOfClass:[NSData class] forKey:@"NSTextAttachmentFileContents"];
   name=[coder decodeObjectOfClass:[NSString class] forKey:@"NSTextAttachmentFileName"];
   if(NSAppKitDecodingHasFailed(coder) || (name!=nil && !isFileName(name)) || (name!=nil && contents==nil)){
    NSAppKitDecodingFailed(coder,@"The text attachment could not be read");
    [self release];
    return nil;
   }
   if(contents!=nil){
    wrapper=[[[NSFileWrapper alloc] initRegularFileWithContents:contents] autorelease];
    if(name!=nil)
     [wrapper setPreferredFilename:name];
   }
   return [self initWithFileWrapper:wrapper];
}

@end
