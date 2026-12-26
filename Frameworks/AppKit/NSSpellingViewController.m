/* Copyright (c) 2011 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */
#import "NSSpellingViewController.h"
#import <Foundation/NSSpellEngine.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSPopUpButton.h>
#import <AppKit/NSTableView.h>
#import <AppKit/NSSpellChecker.h>
#import <AppKit/NSWindow.h>

#import <AppKit/NSButton.h>
#import <AppKit/NSTextField.h>
#import <AppKit/NSScrollView.h>
#import <AppKit/NSTableColumn.h>
#import <AppKit/NSFont.h>
#import <AppKit/NSGraphics.h>

/* Minkar: the panel's controls are made here, in code, when there is no
   compiled NSSpellingViewController nib (the tree has it only as a .xib,
   which nothing compiles). Its texts are in the Spelling table
   (en.lproj and es.lproj). With no spell engine installed (none is yet),
   what needs one is disabled: finding the next word, guesses, the
   languages; the panel says so. Changing, ignoring and learning act on the
   word shown, so they are enabled when there is one. */

@interface NSSpellChecker (NSSpellingPanelEngine)
+(NSSpellEngine *)_currentSpellEngine;
@end

static NSString *panelText(NSString *key) {
    return NSLocalizedStringFromTableInBundle(key, @"Spelling", [NSBundle bundleForClass:[NSSpellingViewController class]], @"The spelling panel");
}

@implementation NSSpellingViewController

- (void)awakeFromNib
{
	// Look for the first mis-spelled word
	[self findNext: nil];
}

static NSButton *panelButton(NSString *title, NSRect frame, SEL action, id target) {
    NSButton *button = [[[NSButton alloc] initWithFrame:frame] autorelease];

    [button setTitle:panelText(title)];
    [button setBezelStyle:NSRoundedBezelStyle];
    [button setTarget:target];
    [button setAction:action];
    return button;
}

static NSTextField *panelLabel(NSRect frame, CGFloat size) {
    NSTextField *label = [[[NSTextField alloc] initWithFrame:frame] autorelease];

    [label setEditable:NO];
    [label setSelectable:NO];
    [label setBordered:NO];
    [label setDrawsBackground:NO];
    [label setFont:[NSFont systemFontOfSize:size]];
    return label;
}

/* The controls, laid out as the documentation's description of the panel
   lists them: the word and Change, the guesses, Find Next, Ignore, Learn,
   Guess, and the language. The sizes and places are Minkar's own. */
- (void)loadView
{
    NSBundle *bundle = [self nibBundle];

    if (bundle == nil)
        bundle = [NSBundle bundleForClass:[NSSpellingViewController class]];
    if ([self nibName] != nil && [bundle pathForResource:[self nibName] ofType:@"nib"] != nil) {
        [super loadView];
        return;
    }

    NSView *view = [[[NSView alloc] initWithFrame:NSMakeRect(0, 0, 360, 290)] autorelease];

    _infoLabel = panelLabel(NSMakeRect(20, 258, 320, 17), 11);
    [view addSubview:_infoLabel];

    _currentWord = [[[NSTextField alloc] initWithFrame:NSMakeRect(20, 226, 220, 22)] autorelease];
    [_currentWord setStringValue:@""];
    [_currentWord setTarget:self];
    [_currentWord setAction:@selector(change:)];
    [_currentWord setDelegate:(id)self];
    [view addSubview:_currentWord];
    _changeButton = panelButton(@"Change", NSMakeRect(248, 222, 96, 30), @selector(change:), self);
    [view addSubview:_changeButton];

    _spellingHint = panelLabel(NSMakeRect(20, 204, 220, 17), 10);
    [_spellingHint setStringValue:panelText(@"Select a guess, or type the correction.")];
    [view addSubview:_spellingHint];

    NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(20, 64, 220, 134)] autorelease];
    [scroll setHasVerticalScroller:YES];
    [scroll setBorderType:NSBezelBorder];
    _suggestionTable = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 200, 134)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier:@"guess"] autorelease];
    [column setWidth:196];
    [column setEditable:NO];
    [_suggestionTable addTableColumn:column];
    [_suggestionTable setHeaderView:nil];
    [_suggestionTable setDataSource:(id)self];
    [_suggestionTable setDelegate:(id)self];
    [scroll setDocumentView:_suggestionTable];
    [view addSubview:scroll];

    _findNextButton = panelButton(@"Find Next", NSMakeRect(248, 168, 96, 30), @selector(findNext:), self);
    _ignoreButton = panelButton(@"Ignore", NSMakeRect(248, 136, 96, 30), @selector(ignore:), self);
    _learnButton = panelButton(@"Learn", NSMakeRect(248, 104, 96, 30), @selector(learn:), self);
    _guessButton = panelButton(@"Guess", NSMakeRect(248, 72, 96, 30), @selector(guess:), self);
    [view addSubview:_findNextButton];
    [view addSubview:_ignoreButton];
    [view addSubview:_learnButton];
    [view addSubview:_guessButton];

    NSTextField *languageLabel = panelLabel(NSMakeRect(20, 32, 80, 17), 11);
    [languageLabel setStringValue:panelText(@"Language:")];
    [view addSubview:languageLabel];
    _languagesPopUp = [[[NSPopUpButton alloc] initWithFrame:NSMakeRect(100, 26, 240, 26) pullsDown:NO] autorelease];
    [_languagesPopUp setTarget:self];
    [_languagesPopUp setAction:@selector(selectLanguage:)];
    [view addSubview:_languagesPopUp];

    [self setView:view];
    /* A word given before the view was made shows now. */
    if (_misspelledWord != nil)
        [_currentWord setStringValue:_misspelledWord];
    [self _reloadLanguages];
    [self _updateControls];
    if ([NSSpellChecker _currentSpellEngine] != nil)
        [self findNext:nil];
}

-(void)_reloadLanguages {
    NSSpellChecker *checker = [NSSpellChecker sharedSpellChecker];
    NSArray *languages = [checker availableLanguages];
    NSString *current = [checker language] ?: [[NSLocale currentLocale] localeIdentifier];

    [_languagesPopUp removeAllItems];
    if ([languages count] == 0) {
        [_languagesPopUp addItemWithTitle:panelText(@"No Languages")];
        return;
    }
    [_languagesPopUp addItemsWithTitles:languages];
    if ([languages containsObject:current])
        [_languagesPopUp selectItemWithTitle:current];
}

/* What can be done now: with no engine, nothing that checks or guesses;
   with no word shown, nothing that acts on one. */
-(void)_updateControls {
    BOOL engine = ([NSSpellChecker _currentSpellEngine] != nil);
    BOOL word = ([_misspelledWord length] > 0 || [[_currentWord stringValue] length] > 0);

    [_infoLabel setStringValue:engine ? @"" : panelText(@"No spelling dictionary is installed.")];
    [_findNextButton setEnabled:engine];
    [_guessButton setEnabled:engine && word];
    [_suggestionTable setEnabled:engine];
    [_languagesPopUp setEnabled:engine && [[[NSSpellChecker sharedSpellChecker] availableLanguages] count] > 0];
    [_changeButton setEnabled:word];
    [_ignoreButton setEnabled:[_misspelledWord length] > 0];
    [_learnButton setEnabled:word];
    [_defineButton setEnabled:NO];
}

-(void)setWordFieldStringValue:(NSString *)string {
    [self view];
    [_currentWord setStringValue:string ?: @""];
    [self _updateControls];
}

-(void)selectLanguage:sender {
    [[NSSpellChecker sharedSpellChecker] setLanguage:[sender titleOfSelectedItem]];
    [self reloadGuessesForCurrentWord];
}

-(NSString *)_currentLanguage {
    NSString *language = [[NSSpellChecker sharedSpellChecker] language];

    return language ?: [[NSLocale currentLocale] localeIdentifier];
}

/* Minkar: nil with no engine installed, where indexing the empty list
   raised. */
-(NSSpellEngine *)currentSpellEngine {
    return [NSSpellChecker _currentSpellEngine];
}

-(NSString *)currentWord {
    return _misspelledWord;
}

-(NSArray *)currentGuesses
{
	NSString* currentWord = [self currentWord];
	NSString* currentLanguage = [self _currentLanguage];
	NSSpellEngine *engine = [self currentSpellEngine];

	if (engine == nil || [currentWord length] == 0)
		return [NSArray array];
    NSArray* currentGuesses = [engine suggestGuessesForWord: currentWord inLanguage: currentLanguage];
	
	return currentGuesses ?: [NSArray array];
}

-(NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return [[self currentGuesses] count];
}

-tableView:(NSTableView *)tableView objectValueForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    return [[self currentGuesses] objectAtIndex:row];
}

-(BOOL)tableView:(NSTableView *)tableView shouldSelectRow:(NSInteger)row
{
	NSString* selectedGuess = [[self currentGuesses] objectAtIndex: row];
	[_currentWord setStringValue: selectedGuess];
	[_spellingHint setHidden: YES];
	return YES;
}

-(void)reloadGuessesForCurrentWord {
    [_suggestionTable reloadData];
}

-(void)updateSpellingPanelWithMisspelledWord:(NSString *)word
{
	[_misspelledWord autorelease];
	_misspelledWord = [word copy];
    [_currentWord setStringValue: _misspelledWord];
	[_suggestionTable deselectAll: nil];
    [self reloadGuessesForCurrentWord];
	[_spellingHint setHidden: [word isEqualToString: @""]];
	[self _updateControls];
}

-(void)change:sender {
    [[[NSApp mainWindow] firstResponder] tryToPerform:@selector(changeSpelling:) with: _currentWord];
	// And automatically move to the next word - this matches Cocoa Spelling panel behaviour
    [[[NSApp mainWindow] firstResponder] tryToPerform:@selector(checkSpelling:) with:[NSSpellChecker sharedSpellChecker]];
}

-(void)findNext:sender {
    [[[NSApp mainWindow] firstResponder] tryToPerform:@selector(checkSpelling:) with:[NSSpellChecker sharedSpellChecker]];
}

-(void)ignore:sender {
    [[[NSApp mainWindow] firstResponder] tryToPerform:@selector(ignoreSpelling:) with:_currentWord];
	// And automatically move to the next word - this matches Cocoa Spelling panel behaviour
    [[[NSApp mainWindow] firstResponder] tryToPerform:@selector(checkSpelling:) with:[NSSpellChecker sharedSpellChecker]];
}

-(void)learn:sender {
    [[NSSpellChecker sharedSpellChecker] learnWord:[_currentWord stringValue]];
	// And automatically move to the next word - this matches Cocoa Spelling panel behaviour
    [[[NSApp mainWindow] firstResponder] tryToPerform:@selector(checkSpelling:) with:[NSSpellChecker sharedSpellChecker]];
}

-(void)guess:sender {
    [self reloadGuessesForCurrentWord];
}

-(void)controlTextDidChange:(NSNotification *)note {
    [self _updateControls];
}

@end
