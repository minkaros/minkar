/* Copyright (c) 2006-2009 Christopher J. W. Lloyd
   Modifications Copyright (c) 2026 The Minkar contributors

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#import <Foundation/NSObject.h>
#import <Foundation/NSNotification.h>
#import <AppKit/AppKitExport.h>

@class NSString, NSMutableArray, NSArray, NSDictionary, NSNotification, NSMutableDictionary, NSWindow, NSView, NSToolbarItem, NSToolbarView, NSToolbarCustomizationPalette;

/* A toolbar item's identifier (API 10.13's type for it). */
typedef NSString *NSToolbarItemIdentifier;

typedef enum {
    NSToolbarSizeModeDefault,
    NSToolbarSizeModeRegular,
    NSToolbarSizeModeSmall
} NSToolbarSizeMode;

typedef enum {
    NSToolbarDisplayModeDefault,
    NSToolbarDisplayModeIconAndLabel,
    NSToolbarDisplayModeIconOnly,
    NSToolbarDisplayModeLabelOnly
} NSToolbarDisplayMode;

APPKIT_EXPORT NSNotificationName const NSToolbarWillAddItemNotification NS_SWIFT_NAME(NSToolbar.willAddItemNotification);
APPKIT_EXPORT NSNotificationName const NSToolbarDidRemoveItemNotification NS_SWIFT_NAME(NSToolbar.didRemoveItemNotification);

@interface NSToolbar : NSObject {
    NSString *_identifier;
    id _delegate;
    NSMutableArray *_items;
    NSString *_selectedItemIdentifier;
    NSMutableArray *_allowedItems;
    NSMutableArray *_defaultItems;
    NSMutableArray *_selectableItems;
    NSMutableDictionary *_identifiedItems;
    NSWindow *_window;
    NSToolbarView *_view;
    NSToolbarCustomizationPalette *_palette;
    NSToolbarSizeMode _sizeMode;
    NSToolbarDisplayMode _displayMode;
    BOOL _showsBaselineSeparator;
    BOOL _autosavesConfiguration;
    BOOL _visible;
    BOOL _allowsUserCustomization;
    BOOL _isLoadingConfiguration;
    BOOL _loadDefaultItems;
}

- initWithIdentifier:(NSString *)identifier;

@property (readonly, strong) NSString *identifier;
@property (assign) id delegate;
- (BOOL)isVisible;
@property NSToolbarSizeMode sizeMode;
@property NSToolbarDisplayMode displayMode;
@property BOOL showsBaselineSeparator;
@property (readonly, strong) NSArray *items;
@property (readonly, strong) NSArray *visibleItems;
@property (readonly, strong) NSDictionary *configurationDictionary;
@property BOOL autosavesConfiguration;
@property BOOL allowsUserCustomization;
@property (copy) NSString *selectedItemIdentifier;

- (void)setDelegate:delegate;
- (void)setVisible:(BOOL)flag;
- (void)setSizeMode:(NSToolbarSizeMode)mode;
- (void)setDisplayMode:(NSToolbarDisplayMode)mode;
- (void)setShowsBaselineSeparator:(BOOL)value;
- (void)setConfigurationFromDictionary:(NSDictionary *)dictionary;
- (void)setAutosavesConfiguration:(BOOL)flag;
- (void)setAllowsUserCustomization:(BOOL)flag;
- (void)setSelectedItemIdentifier:(NSString *)identifier;

- (void)insertItemWithItemIdentifier:(NSString *)identifier atIndex:(NSInteger)index;
- (void)removeItemAtIndex:(NSInteger)index;

- (void)validateVisibleItems;

@property (readonly) BOOL customizationPaletteIsRunning;
- (void)runCustomizationPalette:sender;

/* Minkar: as properties too, for dot syntax. */
@property (getter=isVisible) BOOL visible;
@end

@interface NSToolbar (NSToolbarCustomization)

@property (readonly) Class toolbarItemClass;

@end

/* The formal delegate protocol of API 19. */
@protocol NSToolbarDelegate <NSObject>
@optional
- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)itemIdentifier willBeInsertedIntoToolbar:(BOOL)flag;
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar;
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar;
- (NSArray *)toolbarSelectableItemIdentifiers:(NSToolbar *)toolbar;
- (void)toolbarWillAddItem:(NSNotification *)notification;
- (void)toolbarDidRemoveItem:(NSNotification *)notification;
@end

#if !defined(__swift__) /* Swift sees the formal protocol */
@interface NSObject (NSToolbar_delegate)

- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)identifier willBeInsertedIntoToolbar:(BOOL)flag;

- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar;
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar;
- (NSArray *)toolbarSelectableItemIdentifiers:(NSToolbar *)toolbar;

- (void)toolbarWillAddItem:(NSNotification *)note;
- (void)toolbarDidRemoveItem:(NSNotification *)note;

@end
#endif
