/* Copyright (c) 2006-2007 Christopher J. W. Lloyd

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE. */

#include <dispatch/dispatch.h>
#import <AppKit/NSSpellChecker.h>
#import <AppKit/NSPanel.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSMenuItem.h>
#import <AppKit/NSRaise.h>
#import <Foundation/NSNumber.h>
#import <Foundation/NSBundle.h>
#import <Foundation/NSOrthography.h>
#import <Foundation/NSSpellEngine.h>
#import "NSSpellCheckerTagData.h"
#import "NSSpellingViewController.h"

NSString * const NSSpellCheckerDidChangeAutomaticTextReplacementNotification=@"NSSpellCheckerDidChangeAutomaticTextReplacementNotification";
NSString * const NSSpellCheckerDidChangeAutomaticSpellingCorrectionNotification=@"NSSpellCheckerDidChangeAutomaticSpellingCorrectionNotification";

NSString * const NSTextCheckingOrthographyKey=@"NSTextCheckingOrthographyKey";
NSString * const NSTextCheckingQuotesKey=@"NSTextCheckingQuotesKey";
NSString * const NSTextCheckingReplacementsKey=@"NSTextCheckingReplacementsKey";
NSString * const NSTextCheckingReferenceDateKey=@"NSTextCheckingReferenceDateKey";
NSString * const NSTextCheckingReferenceTimeZoneKey=@"NSTextCheckingReferenceTimeZoneKey";
NSString * const NSTextCheckingDocumentURLKey=@"NSTextCheckingDocumentURLKey";
NSString * const NSTextCheckingDocumentTitleKey=@"NSTextCheckingDocumentTitleKey";
NSString * const NSTextCheckingDocumentAuthorKey=@"NSTextCheckingDocumentAuthorKey";

#define SPELLCHECK_DEBUG 0

@interface NSSpellChecker (MinkarAcceptedWords)
-(NSArray *)_resultsWithoutAcceptedWords:(NSArray *)results inString:(NSString *)string tag:(NSInteger)tag;
@end

extern void _NSPanelSetAccessoryView(NSWindow *panel,NSView *view);
#import "NSSubstitutionsPanelController.h"

@implementation NSSpellChecker

-init
{
	_tagToData=[[NSMutableDictionary alloc] init];
	_learnedWords=[[NSMutableSet alloc] init];
	return self;
}

-(void)dealloc
{
	[_tagToData release];
	[_learnedWords release];
	[_language release];
	[super dealloc];
}

#pragma mark -
#pragma mark Getting the Spell Checker

/* Minkar: nil when no spell engine is installed (none is yet): then no
   word is reported as misspelled, where indexing the empty list raised. */
+(NSSpellEngine *)_currentSpellEngine {
	NSArray *engines=[NSSpellEngine allSpellEngines];

	return ([engines count]>0)?[engines objectAtIndex:0]:nil;
}

static NSSpellChecker *shared=nil;

+(NSSpellChecker *)sharedSpellChecker
{
	if(shared==nil) {
		shared=[[NSSpellChecker alloc] init];
	}
	
	return shared;
}

+(BOOL)sharedSpellCheckerExists
{
	return (shared != nil) ? YES : NO;
}

#pragma mark -
#pragma mark Configuring Spell Checkers Languages

-(NSString *)currentLanguage
{
	return [[NSLocale currentLocale] localeIdentifier];
}

-(NSArray *)availableLanguages
{
	static NSMutableArray *availableLanguages = nil;
	if (availableLanguages == nil) {
		availableLanguages = [[NSMutableArray alloc] init];
	
		for(NSSpellEngine *engine in [NSSpellEngine allSpellEngines]){
			[availableLanguages addObjectsFromArray:[engine languages]];
		}
		
		[availableLanguages sortUsingSelector:@selector(caseInsensitiveCompare:)];
	}
	
	return availableLanguages;
}

-(NSArray *)userPreferredLanguages
{
	static NSMutableArray *userPreferredLanguages = nil;
	if (userPreferredLanguages == nil) {
		NSMutableArray* userPreferredLanguages = [[NSMutableArray alloc] init];
		NSArray* availableLanguages = [self availableLanguages];
		NSArray* allPreferredLanguages = [NSLocale preferredLanguages];

		for (NSString* language in allPreferredLanguages) {
			if ([availableLanguages containsObject: language]) {
				[userPreferredLanguages addObject: language];
			}
		}
	}
	return userPreferredLanguages;
}

-(BOOL)automaticallyIdentifiesLanguages
{
	return _automaticallyIdentifiesLanguages;
}

-(void)setAutomaticallyIdentifiesLanguages:(BOOL)flag
{
	_automaticallyIdentifiesLanguages = flag;
}

-(NSString *)language
{
	return _language;
}

-(BOOL)setLanguage:(NSString *)language
{
	BOOL inPopup = [[self availableLanguages] containsObject: language];
	if ([[self userPreferredLanguages] containsObject: language]) {
		[_language autorelease];
		_language=[language copy];
	}
	return inPopup;
}

#pragma mark -
#pragma mark Managing Panels

-(NSSpellingViewController *)_spellingViewController
{
	if(_spellingViewController==nil) {
		/* Minkar: with no compiled nib the controller makes its controls
		   in code (NSSpellingViewController's loadView). */
		NSBundle *bundle=[NSBundle bundleForClass:[NSSpellingViewController class]];
		NSString *nib=([bundle pathForResource:@"NSSpellingViewController" ofType:@"nib"]!=nil)?@"NSSpellingViewController":nil;

		_spellingViewController=[[NSSpellingViewController alloc] initWithNibName:nib bundle:bundle];
	}
	return (NSSpellingViewController *)_spellingViewController;
}

-(NSPanel *)spellingPanel
{
    if(_spellingPanel==nil){
        
        NSView *view=[[self _spellingViewController] view];

		NSRect frame = [view frame];

		frame.size.height+=10; /* the view sits 10 points up, below */
		/* Minkar: titled, as a panel the user moves and closes. */
        _spellingPanel=[[NSPanel alloc] initWithContentRect: frame styleMask:NSUtilityWindowMask | NSTitledWindowMask | NSResizableWindowMask | NSClosableWindowMask backing:NSBackingStoreBuffered defer:YES];
		
		[_spellingPanel setTitle: NSLocalizedStringFromTableInBundle(@"Spelling", nil, [NSBundle bundleForClass: [NSSpellChecker class]], @"The title of the spelling dialog")];
		[view setFrameOrigin: NSMakePoint(0, 10)];
        [[_spellingPanel contentView] addSubview: view];
		[_spellingPanel setMinSize: frame.size];
        [_spellingPanel center];
        if(_accessoryView!=nil)
            _NSPanelSetAccessoryView(_spellingPanel,_accessoryView);
    }
	
    return _spellingPanel;
}

/* Minkar: the substitutions panel, made in code
   (NSSubstitutionsPanelController.m): what the text view in front
   substitutes as one types, and the accessory view controller's view. */
-(NSPanel *)substitutionsPanel {
	if(_substitutionsPanel==nil)
		_substitutionsPanel=[[_NSSubstitutionsPanelController sharedController] panel];
	return _substitutionsPanel;
}

-(void)updateSpellingPanelWithGrammarString:(NSString *)problemString detail:(NSDictionary *)detail {
	NSUnimplementedMethod();
}

/* The panels again from the text view in front and the engine: what can
   be done now. */
-(void)updatePanels {
	if(_spellingViewController!=nil)
		[[self _spellingViewController] _updateControls];
	if(_substitutionsPanel!=nil)
		[[_NSSubstitutionsPanelController sharedController] update];
}

-(NSView *)accessoryView {
	return _accessoryView;
}

/* Minkar: the spelling panel's accessory view, below its controls
   (NSColorPanel.m's _NSPanelSetAccessoryView); a panel made later gets it
   when it is made. */
-(void)setAccessoryView:(NSView *)view {
	view=[view retain];
	[_accessoryView release];
	_accessoryView=view;
	if(_spellingPanel!=nil)
		_NSPanelSetAccessoryView(_spellingPanel,view);
}

-(NSViewController *)substitutionsPanelAccessoryViewController {
	return [[_NSSubstitutionsPanelController sharedController] accessoryViewController];
}

-(void)setSubstitutionsPanelAccessoryViewController:(NSViewController *)viewController {
	[[_NSSubstitutionsPanelController sharedController] setAccessoryViewController:viewController];
}

#pragma mark -
#pragma mark Checking Strings for Spelling and Grammar

-(NSInteger)countWordsInString:(NSString *)string language:(NSString *)language {
	NSUnimplementedMethod();
	return 0;
}

-(NSRange)checkSpellingOfString:(NSString *)string startingAt:(NSInteger)offset {
	return [self checkSpellingOfString:string startingAt:offset language:[[NSLocale currentLocale] localeIdentifier] wrap:NO inSpellDocumentWithTag:0 wordCount:NULL];
}

-(NSRange)checkSpellingOfString:(NSString *)string startingAt:(NSInteger)offset language:(NSString *)language wrap:(BOOL)wrap inSpellDocumentWithTag:(NSInteger)tag wordCount:(NSInteger *)wordCount {
    
	NSMutableDictionary *options=[NSMutableDictionary dictionary];
	
	if(language==nil){
		language=[self currentLanguage];
	}
	
	if(language!=nil){
		NSDictionary  *languageMap=[NSDictionary dictionaryWithObject:[NSArray arrayWithObject:language] forKey:@"Latn"];
		NSOrthography *orthography=[NSOrthography orthographyWithDominantScript:@"Latn" languageMap:languageMap];
		
		[options setObject:orthography forKey:NSTextCheckingOrthographyKey];
	}

	NSArray *checking=[self checkString:string range:NSMakeRange(offset,[string length]-offset) types:NSTextCheckingTypeSpelling options:options inSpellDocumentWithTag:tag orthography:NULL wordCount:wordCount];
    
	if([checking count]==0)
		return NSMakeRange(0,0);
    
	NSTextCheckingResult *first=[checking objectAtIndex:0];
	
	return [first range];
}

-(NSRange)checkGrammarOfString:(NSString *)string startingAt:(NSInteger)start language:(NSString *)language wrap:(BOOL)wrap inSpellDocumentWithTag:(NSInteger)documentTag details:(NSArray **)outDetails {
	NSUnimplementedMethod();
	return NSMakeRange(0,0);
}

-(NSArray *)checkString:(NSString *)string range:(NSRange)range types:(NSTextCheckingTypes)types options:(NSDictionary *)options inSpellDocumentWithTag:(NSInteger)tag orthography:(NSOrthography **)orthography wordCount:(NSInteger *)wordCount {
	NSSpellEngine *spellEngine=[[self class] _currentSpellEngine];
	
	/* NSSpellChecker and NSSpellServer have inconsistent API, we accept a range but the server only takes an offset. */
	/* NSSpellChecker returns by ref an orthography, yet NSSpellServer accepts one as argument. */
	/* I guess this isn't one to one and there is some extra work being done in NSSpellChecker. */

#if SPELLCHECK_DEBUG
    NSLog(@"checkString: %@ range: %@ types: %d options: %@", string, NSStringFromRange(range), types, options);
#define DEBUG_CHECKSTRING 0
#endif
    
	NSString *substring=[string substringToIndex:NSMaxRange(range)];

	NSArray *results = [spellEngine checkString:substring offset:range.location types:types options:options orthography:[options objectForKey:NSTextCheckingOrthographyKey] wordCount:wordCount];

	/* Minkar: a word the user learned (learnWord:), or ignored in this
	   document (ignoreWord:inSpellDocumentWithTag:), is not misspelled. */
	results = [self _resultsWithoutAcceptedWords:results inString:substring tag:tag];

#if DEBUG_CHECKSTRING
    NSLog(@"    substring: %@", substring);
    NSLog(@"    results: %@", results);
    if (wordCount) {
        NSLog(@"    wordCount: %d", *wordCount);
    }
#endif
    
    return results;
}

/* Minkar: as the documentation says, the check is made apart from the
   caller (on a global queue) and its handler called there, on an arbitrary
   thread, with the request's sequence number, the results checkString:...
   gives (none without a spell engine, as when nothing is found), the
   orthography used (the options', else one for the current language) and
   the words counted in the range. The number is returned at once, one more
   than the last. */
static NSInteger countWords(NSString *string,NSRange range) {
	__block NSInteger count=0;

	[string enumerateSubstringsInRange:range options:NSStringEnumerationByWords|NSStringEnumerationSubstringNotRequired usingBlock:^(NSString *word,NSRange wordRange,NSRange enclosing,BOOL *stop){
		count++;
	}];
	return count;
}

-(NSInteger)requestCheckingOfString:(NSString *)stringToCheck range:(NSRange)range types:(NSTextCheckingTypes)checkingTypes options:(NSDictionary *)options inSpellDocumentWithTag:(NSInteger)tag completionHandler:(void (^)(NSInteger sequenceNumber, NSArray *results, NSOrthography *orthography, NSInteger wordCount))completionHandler {
	static NSInteger lastSequenceNumber=0;
	NSInteger        sequenceNumber=__sync_add_and_fetch(&lastSequenceNumber,1);
	NSString        *string=[[stringToCheck copy] autorelease];
	NSDictionary    *given=[[options copy] autorelease];
	NSOrthography   *orthography=[given objectForKey:NSTextCheckingOrthographyKey];
	void (^handler)(NSInteger,NSArray *,NSOrthography *,NSInteger)=[[completionHandler copy] autorelease];

	if(NSMaxRange(range)>[string length])
		[NSException raise:NSRangeException format:@"-[%@ %s]: range %@ beyond the length %lu",[self class],sel_getName(_cmd),NSStringFromRange(range),(unsigned long)[string length]];
	if(orthography==nil){
		NSString *language=[self language];

		if(language==nil)
			language=[self currentLanguage];
		if(language!=nil)
			orthography=[NSOrthography orthographyWithDominantScript:@"Latn" languageMap:[NSDictionary dictionaryWithObject:[NSArray arrayWithObject:language] forKey:@"Latn"]];
	}
	if(handler==nil)
		return sequenceNumber;
	[string retain];
	[given retain];
	[orthography retain];
	[handler retain];
	dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
		NSAutoreleasePool *pool=[NSAutoreleasePool new];
		NSArray           *results=[self checkString:string range:range types:checkingTypes options:given inSpellDocumentWithTag:tag orthography:NULL wordCount:NULL];

		handler(sequenceNumber,(results!=nil)?results:[NSArray array],orthography,countWords(string,range));
		[string release];
		[given release];
		[orthography release];
		[handler release];
		[pool release];
	});
	return sequenceNumber;
}

-(NSArray *)guessesForWordRange:(NSRange)range inString:(NSString *)string language:(NSString *)language inSpellDocumentWithTag:(NSInteger)tag {
    NSSpellEngine *spellEngine=[[self class] _currentSpellEngine];
	
    NSString *word = [string substringWithRange: range];
    
    return [spellEngine suggestGuessesForWord: word inLanguage: language];
}

#pragma mark -
#pragma mark Managing the Spell-Checking Process

+(NSInteger)uniqueSpellDocumentTag {
	/* These start at 1, don't change */
	static NSInteger tag=1;
    
	return tag++;
}

-(NSSpellCheckerTagData *)_dataForDocumentTag:(NSInteger)tagInt {
	NSNumber *tag=[NSNumber numberWithInteger:tagInt];
	NSSpellCheckerTagData *result=[_tagToData objectForKey:tag];
	
	if(result==nil){
		result=[[[NSSpellCheckerTagData alloc] init] autorelease];
		[_tagToData setObject:result forKey:tag];
	}
	
	return result;
}

/* Minkar: the document's data goes (the words ignored in it): a word
   ignored only there is checked again, under any tag. */
-(void)closeSpellDocumentWithTag:(NSInteger)tag {
	[_tagToData removeObjectForKey:[NSNumber numberWithInteger:tag]];
}

/* The results that are not a spelling result for a word accepted here. */
-(NSArray *)_resultsWithoutAcceptedWords:(NSArray *)results inString:(NSString *)string tag:(NSInteger)tag {
	NSSpellCheckerTagData *data=[_tagToData objectForKey:[NSNumber numberWithInteger:tag]];
	NSArray               *ignored=[data ignoredWords];
	NSMutableArray        *kept=nil;
	NSUInteger             i,count=[results count];

	if(count==0 || ([_learnedWords count]==0 && [ignored count]==0))
		return results;
	kept=[NSMutableArray arrayWithCapacity:count];
	for(i=0;i<count;i++){
		NSTextCheckingResult *result=[results objectAtIndex:i];
		NSRange               range=[result range];
		NSString             *word=nil;

		if([result resultType]==NSTextCheckingTypeSpelling && NSMaxRange(range)<=[string length])
			word=[string substringWithRange:range];
		if(word!=nil && ([_learnedWords containsObject:word] || [ignored containsObject:word]))
			continue;
		[kept addObject:result];
	}
	return kept;
}

-(void)ignoreWord:(NSString *)word inSpellDocumentWithTag:(NSInteger)tag {
	[[self _dataForDocumentTag:tag] ignoreWord:word];
}

-(NSArray *)ignoredWordsInSpellDocumentWithTag:(NSInteger)tag {
	return [[self _dataForDocumentTag:tag] ignoredWords];
}

-(void)setIgnoredWords:(NSArray *)ignoredWords inSpellDocumentWithTag:(NSInteger)tag {
	[[self _dataForDocumentTag:tag] setIgnoredWords:ignoredWords];
}

-(void)setWordFieldStringValue:(NSString *)string {
	[[self _spellingViewController] setWordFieldStringValue:string];
}

-(void)updateSpellingPanelWithMisspelledWord:(NSString *)word
{
    NSSpellingViewController *vc=[self _spellingViewController];
    
    [vc updateSpellingPanelWithMisspelledWord:word];
	
	// From the docs: If checkSpellingOfString:startingAt: does not find a misspelled word,
	// you should call updateSpellingPanelWithMisspelledWord: with the empty string.
	// This causes the system to beep, letting the user know that the spell check is complete
	// and no misspelled words were found.
	
	if ([word isEqualToString: @""]) {
		NSBeep();
	}
}

-(NSArray *)completionsForPartialWordRange:(NSRange)partialWordRange inString:(NSString *)string language:(NSString *)language inSpellDocumentWithTag:(NSInteger)tag {
	NSUnimplementedMethod();
	return 0;
}

-(BOOL)hasLearnedWord:(NSString *)word {
	return [_learnedWords containsObject:word];
}

/* Minkar: the word is no longer learned, so it is reported as misspelled
   again when the engine finds it so. */
-(void)unlearnWord:(NSString *)word {
	if(word!=nil)
		[_learnedWords removeObject:word];
}

-(void)learnWord:(NSString *)word {
	[_learnedWords addObject:[[word copy] autorelease]];
}

-(NSArray *)userQuotesArrayForLanguage:(NSString *)language {
	NSUnimplementedMethod();
	return 0;
}

-(NSDictionary *)userReplacementsDictionary {
	NSUnimplementedMethod();
	return 0;
}

#pragma mark -
#pragma mark Data Detector Interaction

-(NSMenu *)menuForResult:(NSTextCheckingResult *)checkingResult string:(NSString *)checkedString options:(NSDictionary *)options atLocation:(NSPoint)location inView:(NSView *)view {
	NSSpellEngine *engine=[[self class] _currentSpellEngine];
	
	NSMenu *result=[[NSMenu alloc] initWithTitle:@""];
    
	NSRange range=[checkingResult range];
	NSString *word=[checkedString substringWithRange:range];
    
	NSArray *guesses=[engine suggestGuessesForWord:word inLanguage:[self currentLanguage]];
    
	if([guesses count]==0){
		NSMenuItem *item=[result addItemWithTitle: NSLocalizedStringFromTableInBundle(@"< No Suggestions >", nil, [NSBundle bundleForClass: [NSSpellChecker class]], @"Shown when there are no selections from the spell checker") action:NULL keyEquivalent:@""];
		[item setEnabled:NO];
	}
	else {
		for(NSString *guess in guesses)
			[result addItemWithTitle:guess action:@selector(changeSpelling:) keyEquivalent:@""];
	}
	
	[result addItem:[NSMenuItem separatorItem]];
	
	return result;
}

#pragma mark -
#pragma mark Automatic Spelling Correction

/* Minkar: the user's setting for automatic correction is off, as Minkar
   corrects nothing automatically (no correction is offered, below). */
+(BOOL)isAutomaticSpellingCorrectionEnabled {
	return NO;
}

/* Automatic correction is off in Minkar (no corrections are offered),
   so no indicator is shown: the handler hears, on the main queue, that
   no string was accepted, as when the user dismisses one. */
-(void)showCorrectionIndicatorOfType:(NSCorrectionIndicatorType)type primaryString:(NSString *)primaryString alternativeStrings:(NSArray *)alternativeStrings forStringInRect:(NSRect)rect view:(NSView *)view completionHandler:(void (^)(NSString *acceptedString))completionBlock {
	if(completionBlock!=nil){
	 void (^handler)(NSString *)=[[completionBlock copy] autorelease];
	 dispatch_async(dispatch_get_main_queue(),^{ handler(nil); });
	}
}

/* Minkar: the one correction the documentation describes, for a word that
   is misspelled: the spell engine's first guess for it; nil for a word
   spelled right, one the user learned or ignored, or with no engine (none
   is installed yet). */
-(NSString *)correctionForWordRange:(NSRange)range inString:(NSString *)string language:(NSString *)language inSpellDocumentWithTag:(NSInteger)tag {
	NSSpellEngine *engine=[[self class] _currentSpellEngine];
	NSString      *word;
	NSArray       *guesses;

	if(engine==nil || range.length==0 || NSMaxRange(range)>[string length])
		return nil;
	word=[string substringWithRange:range];
	if([[self checkString:word range:NSMakeRange(0,[word length]) types:NSTextCheckingTypeSpelling options:nil inSpellDocumentWithTag:tag orthography:NULL wordCount:NULL] count]==0)
		return nil;
	guesses=[engine suggestGuessesForWord:word inLanguage:(language!=nil)?language:[self currentLanguage]];
	return ([guesses count]>0)?[guesses objectAtIndex:0]:nil;
}

/* Minkar: the word is the selection, or, with none, the letters and
   digits that end where the insertion point is. A misspelled word's
   candidates are its corrections, the spell engine's guesses for it
   (as correctionForWordRange: takes them), when types asks for
   corrections or spelling; there are no others, and none without an
   engine (none is installed yet). */
-(NSInteger)requestCandidatesForSelectedRange:(NSRange)selectedRange inString:(NSString *)stringToCheck types:(NSTextCheckingTypes)checkingTypes options:(NSDictionary *)options inSpellDocumentWithTag:(NSInteger)tag completionHandler:(void (^)(NSInteger sequenceNumber, NSArray<NSTextCheckingResult *> *candidates))completionHandler {
	static NSInteger lastCandidatesNumber=0;
	NSInteger        sequenceNumber=__sync_add_and_fetch(&lastCandidatesNumber,1);
	NSString        *string=[[stringToCheck copy] autorelease];
	NSRange          word=selectedRange;
	void (^handler)(NSInteger,NSArray *)=[[completionHandler copy] autorelease];

	if(selectedRange.location>[string length] || selectedRange.length>[string length]-selectedRange.location)
		[NSException raise:NSRangeException format:@"-[%@ %s]: range %@ beyond the length %lu",[self class],sel_getName(_cmd),NSStringFromRange(selectedRange),(unsigned long)[string length]];
	if(word.length==0){
		NSCharacterSet *letters=[NSCharacterSet alphanumericCharacterSet];

		while(word.location>0 && [letters characterIsMember:[string characterAtIndex:word.location-1]]){
			word.location--;
			word.length++;
		}
	}
	if(handler==nil)
		return sequenceNumber;
	[string retain];
	[handler retain];
	dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT,0),^{
		NSAutoreleasePool *pool=[NSAutoreleasePool new];
		NSMutableArray    *candidates=[NSMutableArray array];
		NSSpellEngine     *engine=[[self class] _currentSpellEngine];

		if((checkingTypes&(NSTextCheckingTypeCorrection|NSTextCheckingTypeSpelling)) && engine!=nil && word.length>0){
			NSString *text=[string substringWithRange:word];

			if([[self checkString:text range:NSMakeRange(0,[text length]) types:NSTextCheckingTypeSpelling options:nil inSpellDocumentWithTag:tag orthography:NULL wordCount:NULL] count]>0)
				for(NSString *guess in [engine suggestGuessesForWord:text inLanguage:[self currentLanguage]])
					[candidates addObject:[NSTextCheckingResult correctionCheckingResultWithRange:word replacementString:guess]];
		}
		handler(sequenceNumber,candidates);
		[string release];
		[handler release];
		[pool release];
	});
	return sequenceNumber;
}

/* Minkar corrects nothing automatically (isAutomaticSpellingCorrection-
   Enabled), so nothing typed ever leads to a correction: every string
   prevents one. */
-(BOOL)preventsAutocorrectionBeforeString:(NSString *)string language:(NSString *)language {
	return YES;
}

-(void)recordResponse:(NSCorrectionResponse)response toCorrection:(NSString *)correction forWord:(NSString *)word language :(NSString *)language inSpellDocumentWithTag :(NSInteger)tag {
	NSUnimplementedMethod();
}

/* No indicator is ever shown (above): nothing to dismiss. */
-(void)dismissCorrectionIndicatorForView:(NSView *)view {
}

#pragma mark -
#pragma mark Automatic Text Replacement

/* Minkar: the user's setting for text replacement is off: Minkar keeps no
   replacements of the user's to make (userReplacementsDictionary) and its
   Keyboard pane offers none to turn on. */
+(BOOL)isAutomaticTextReplacementEnabled {
   return NO;
}

/* The same for typographic quotes and dashes: nothing is put in place of
   what the user types. */
+(BOOL)isAutomaticQuoteSubstitutionEnabled {
   return NO;
}

+(BOOL)isAutomaticDashSubstitutionEnabled {
   return NO;
}

@end
