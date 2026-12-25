/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - Christopher Lloyd <cjwl@objc.net>
#import <AppKit/NSTextAttachment.h>
#import <AppKit/NSImage.h>
#import <AppKit/NSFileWrapper.h>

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

@end
