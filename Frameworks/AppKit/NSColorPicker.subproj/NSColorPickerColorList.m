/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

// Original - David Young <daver@geeks.org>
#import <AppKit/AppKit.h>
#import <AppKit/NSColorPickerColorList.h>
#import <AppKit/NSBrowserCellColorList.h>
#import <objc/runtime.h>

@implementation NSColorPickerColorList

-initWithPickerMask:(NSUInteger)mask colorPanel:(NSColorPanel *)colorPanel {
    NSEnumerator *colorListsEnumerator = [[NSColorList availableColorLists] objectEnumerator];
    NSColorList *colorList;

    [super initWithPickerMask:mask colorPanel:colorPanel];
    [colorBrowser setCellClass:[NSBrowserCellColorList class]];

    /* Minkar: the nib's box kept its default title, drawn over the
       pop-up of lists. */
    for (NSView *view = [colorListPopUp superview]; view != nil; view = [view superview])
        if ([view isKindOfClass:[NSBox class]]) {
            [(NSBox *)view setTitlePosition:NSNoTitle];
            break;
        }

    [colorListPopUp removeAllItems];
    while ((colorList = [colorListsEnumerator nextObject])!=nil)
        [self attachColorList:colorList];

    [self colorListPopUpClicked:colorListPopUp];

    return self;
}

/* Minkar: the lists attached, in the pop-up's order, so that one an app
   attaches without saving it (NSColorPanel's attachColorList:) is found by
   its name; kept by an associated object. */
static char attachedListsKey;

static NSMutableArray *attachedLists(NSColorPickerColorList *picker) {
    NSMutableArray *lists=objc_getAssociatedObject(picker,&attachedListsKey);

    if(lists==nil){
        lists=[NSMutableArray array];
        objc_setAssociatedObject(picker,&attachedListsKey,lists,OBJC_ASSOCIATION_RETAIN);
    }
    return lists;
}

- (void)attachColorList:(NSColorList *)colorList
{
    if(colorList==nil || [attachedLists(self) indexOfObjectIdenticalTo:colorList]!=NSNotFound)
        return;
    [attachedLists(self) addObject:colorList];
    [colorListPopUp addItemWithTitle:[colorList name]];
}

- (void)detachColorList:(NSColorList *)colorList
{
    NSMutableArray *lists=attachedLists(self);
    NSUInteger      index=[lists indexOfObjectIdenticalTo:colorList];

    if(index==NSNotFound)
        return;
    [lists removeObjectAtIndex:index];
    if(index<(NSUInteger)[colorListPopUp numberOfItems])
        [colorListPopUp removeItemAtIndex:index];
    if(_pickedColorList==colorList)
        [self colorListPopUpClicked:colorListPopUp];
}

- (void)colorListPopUpClicked:(id)sender
{
    NSInteger   selected=[sender indexOfSelectedItem];
    NSArray    *lists=attachedLists(self);
    NSColorList *list=nil;

    if(selected>=0 && selected<(NSInteger)[lists count])
        list=[lists objectAtIndex:selected];
    else if(selected>=0)
        list=[NSColorList colorListNamed:[[sender itemAtIndex:selected] title]];
    [_pickedColorList release];
    _pickedColorList = [list retain];

    [colorBrowser reloadColumn:0];
}

/* The list the browser shows (the panel's tests read it). */
- (NSColorList *)_pickedColorList
{
    return _pickedColorList;
}

- (void)colorListBrowserClicked:(id)sender
{
    [[NSColorPanel sharedColorPanel] setColor:[_pickedColorList colorWithKey:[[sender selectedCell] stringValue]]];
}

- (NSInteger)browser:(NSBrowser *)sender numberOfRowsInColumn:(NSInteger)column
{
    return [[_pickedColorList allKeys] count];
}

/* Minkar: the panel's color changed elsewhere; a list shows its own
   colors whatever the panel's is, so nothing changes here (the picker's
   abstract setColor:, setMode: and viewSizeChanged: raised). */
- (void)setColor:(NSColor *)color
{
}

- (void)setMode:(NSColorPanelMode)mode
{
}

- (BOOL)supportsMode:(NSColorPanelMode)mode
{
    return mode == NSColorListModeColorPanel;
}

- (void)viewSizeChanged:(id)sender
{
}

- (NSImage *)provideNewButtonImage
{
    return [NSImage imageNamed:@"NSColorPickerListIcon"];
}

- (void)browser:(NSBrowser *)sender willDisplayCell:(id)cell atRow:(NSInteger)row column:(NSInteger)column
{
    [cell setStringValue:[[_pickedColorList allKeys] objectAtIndex:row]];
    [cell setLeaf:YES];
    [cell setLoaded:YES];
    [cell setColor:[_pickedColorList colorWithKey:[[_pickedColorList allKeys] objectAtIndex:row]]];
}

@end
