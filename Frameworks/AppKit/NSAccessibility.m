#import <AppKit/NSAccessibility.h>
#import <AppKit/NSRaise.h>
#import <AppKit/NSApplication.h>
#import <AppKit/NSView.h>
#import <AppKit/NSControl.h>
#import <AppKit/NSCell.h>
#import <AppKit/NSButtonCell.h>
#import <AppKit/NSImageCell.h>
#import <AppKit/NSMenu.h>
#import <AppKit/NSPopUpButtonCell.h>
#import <AppKit/NSSecureTextField.h>
#import <AppKit/NSSecureTextFieldCell.h>
#import <AppKit/NSSliderCell.h>
#import <AppKit/NSText.h>
#import <AppKit/NSTextFieldCell.h>
#import <AppKit/NSTextView.h>
#import <AppKit/NSWindow.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <minkar/stub.h>
#import "NSAccessibilityServer.h"
#import "NSWindow-Private.h"

NSString * const NSAccessibilityChildrenAttribute=@"AXChildren";
NSString * const NSAccessibilityContentsAttribute=@"AXContents";
NSString * const NSAccessibilityDescriptionAttribute=@"AXDescription";
NSString * const NSAccessibilityEnabledAttribute=@"AXEnabled";
NSString * const NSAccessibilityFocusedAttribute=@"AXFocused";
NSString * const NSAccessibilityHelpAttribute=@"AXHelp";
NSString * const NSAccessibilityMaxValueAttribute=@"AXMaxValue";
NSString * const NSAccessibilityMinValueAttribute=@"AXMinValue";
NSString * const NSAccessibilityParentAttribute=@"AXParent";
NSString * const NSAccessibilityPositionAttribute=@"AXPosition";
NSString * const NSAccessibilityRoleAttribute=@"AXRole";
/* Chromium (cddef8e1d359, BSD-3-Clause), ui/accessibility/platform/
   ax_platform_node_cocoa.mm: lists NSAccessibilityRequiredAttribute among a
   node's attributes (line 1829), answers an attribute with the method named
   by its string (NSSelectorFromString, line 1993) and answers "required"
   with -AXRequired (line 2364). Firefox 160.0 (MPL-2.0),
   accessible/mac/MOXAccessibleProtocol.h, line 149, names the same getter's
   attribute AXRequired. */
NSString * const NSAccessibilityRequiredAttribute=@"AXRequired";
NSString * const NSAccessibilityRoleDescriptionAttribute=@"AXRoleDescription";
NSString * const NSAccessibilitySelectedChildrenAttribute=@"AXSelectedChildren";
NSString * const NSAccessibilityShownMenuAttribute=@"AXShownMenu";
NSString * const NSAccessibilitySizeAttribute=@"AXSize";
NSString * const NSAccessibilitySubroleAttribute=@"AXSubrole";
NSString * const NSAccessibilityTitleAttribute=@"AXTitle";
/* WebKit's accessibility tests (LayoutTests/accessibility, identifier-expected.txt) name it. */
NSString * const NSAccessibilityIdentifierAttribute=@"AXIdentifier";
NSString * const NSAccessibilityTopLevelUIElementAttribute=@"AXTopLevelUIElement";
NSString * const NSAccessibilityValueAttribute=@"AXValue";
NSString * const NSAccessibilityValueDescriptionAttribute=@"AXValueDescription";
/* Chromium (cddef8e1d359, BSD-3-Clause), ui/accessibility/platform/
   ax_private_attributes_mac.h, line 31, defines the constant as this string,
   in its words to override the SDK's definition; Firefox 160.0 (MPL-2.0),
   accessible/mac/MOXAccessibleProtocol.h, line 363, names it too. */
NSString * const NSAccessibilityLanguageAttribute=@"AXLanguage";
NSString * const NSAccessibilityVisibleChildrenAttribute=@"AXVisibleChildren";
NSString * const NSAccessibilityWindowAttribute=@"AXWindow";

NSString * const NSAccessibilityInsertionPointLineNumberAttribute=@"AXInsertionPointLineNumber";
NSString * const NSAccessibilityNumberOfCharactersAttribute=@"AXNumberOfCharacters";
NSString * const NSAccessibilitySelectedTextAttribute=@"AXSelectedText";
NSString * const NSAccessibilitySelectedTextRangeAttribute=@"AXSelectedTextRange";
NSString * const NSAccessibilitySelectedTextRangesAttribute=@"AXSelectedTextRanges";
NSString * const NSAccessibilitySharedCharacterRangeAttribute=@"AXSharedCharacterRange";
NSString * const NSAccessibilitySharedTextUIElementsAttribute=@"AXSharedTextUIElements";
NSString * const NSAccessibilityVisibleCharacterRangeAttribute=@"AXVisibleCharacterRange";

NSString * const NSAccessibilityAttributedStringForRangeParameterizedAttribute=@"AXAttributedStringForRange";
NSString * const NSAccessibilityBoundsForRangeParameterizedAttribute=@"AXBoundsForRange";
NSString * const NSAccessibilityLineForIndexParameterizedAttribute=@"AXLineForIndex";
NSString * const NSAccessibilityRTFForRangeParameterizedAttribute=@"AXRTFForRange";
NSString * const NSAccessibilityRangeForIndexParameterizedAttribute=@"AXRangeForIndex";
NSString * const NSAccessibilityRangeForLineParameterizedAttribute=@"AXRangeForLine";
NSString * const NSAccessibilityRangeForPositionParameterizedAttribute=@"AXRangeForPosition";
NSString * const NSAccessibilityStringForRangeParameterizedAttribute=@"AXStringForRange";
NSString * const NSAccessibilityStyleRangeForIndexParameterizedAttribute=@"AXStyleRangeForIndex";

NSString * const NSAccessibilityAttachmentTextAttribute=@"AXAttachmentText";
NSString * const NSAccessibilityBackgroundColorTextAttribute=@"AXBackgroundColorText";
NSString * const NSAccessibilityFontFamilyKey=@"NSAccessibilityFontFamilyKey";
NSString * const NSAccessibilityFontNameKey=@"NSAccessibilityFontNameKey";
NSString * const NSAccessibilityFontSizeKey=@"NSAccessibilityFontSizeKey";
NSString * const NSAccessibilityFontTextAttribute=@"AXFontText";
NSString * const NSAccessibilityForegroundColorTextAttribute=@"AXForegroundColorText";
NSString * const NSAccessibilityLinkTextAttribute=@"AXLinkText";
NSString * const NSAccessibilityMisspelledTextAttribute=@"AXMisspelledText";
NSString * const NSAccessibilityShadowTextAttribute=@"AXShadowText";
NSString * const NSAccessibilityStrikethroughColorTextAttribute=@"AXStrikethroughColorText";
NSString * const NSAccessibilityStrikethroughTextAttribute=@"AXStrikethroughText";
NSString * const NSAccessibilitySuperscriptTextAttribute=@"AXSuperscriptText";
NSString * const NSAccessibilityUnderlineColorTextAttribute=@"AXUnderlineColorText";
NSString * const NSAccessibilityUnderlineTextAttribute=@"AXUnderlineText";
NSString * const NSAccessibilityVisibleNameKey=@"NSAccessibilityVisibleNameKey";

NSString * const NSAccessibilityCancelButtonAttribute=@"AXCancelButton";
NSString * const NSAccessibilityCloseButtonAttribute=@"AXCloseButton";
NSString * const NSAccessibilityDefaultButtonAttribute=@"AXDefaultButton";
NSString * const NSAccessibilityGrowAreaAttribute=@"AXGrowArea";
NSString * const NSAccessibilityMainAttribute=@"AXMain";
NSString * const NSAccessibilityMinimizeButtonAttribute=@"AXMinimizeButton";
NSString * const NSAccessibilityFullScreenButtonAttribute=@"AXFullScreenButton";
NSString * const NSAccessibilityMinimizedAttribute=@"AXMinimized";
NSString * const NSAccessibilityModalAttribute=@"AXModal";
NSString * const NSAccessibilityProxyAttribute=@"AXProxy";
NSString * const NSAccessibilityToolbarButtonAttribute=@"AXToolbarButton";
NSString * const NSAccessibilityZoomButtonAttribute=@"AXZoomButton";

NSString * const NSAccessibilityHorizontalOrientationValue=@"NSAccessibilityHorizontalOrientationValue";
NSString * const NSAccessibilityVerticalOrientationValue=@"NSAccessibilityVerticalOrientationValue";
NSString * const NSAccessibilityUnknownOrientationValue=@"NSAccessibilityUnknownOrientationValue";

NSString * const NSAccessibilityClearButtonAttribute=@"AXClearButton";
NSString * const NSAccessibilityColumnTitlesAttribute=@"AXColumnTitles";
NSString * const NSAccessibilityFocusedUIElementAttribute=@"AXFocusedUIElement";
NSString * const NSAccessibilityFocusedWindowAttribute=@"AXFocusedWindow";
NSString * const NSAccessibilityFrontmostAttribute=@"AXFrontmost";
NSString * const NSAccessibilityHiddenAttribute=@"AXHidden";
NSString * const NSAccessibilityMainWindowAttribute=@"AXMainWindow";
NSString * const NSAccessibilityMenuBarAttribute=@"AXMenuBar";
NSString * const NSAccessibilityOrientationAttribute=@"AXOrientation";
NSString * const NSAccessibilitySearchButtonAttribute=@"AXSearchButton";
NSString * const NSAccessibilitySearchMenuAttribute=@"AXSearchMenu";
NSString * const NSAccessibilityWindowsAttribute=@"AXWindows";

NSString * const NSAccessibilityColumnCountAttribute=@"AXColumnCount";
NSString * const NSAccessibilityOrderedByRowAttribute=@"AXOrderedByRow";
NSString * const NSAccessibilityRowCountAttribute=@"AXRowCount";

NSString * const NSAccessibilityColumnHeaderUIElementsAttribute=@"AXColumnHeaderUIElements";
NSString * const NSAccessibilityColumnsAttribute=@"AXColumns";
NSString * const NSAccessibilityRowHeaderUIElementsAttribute=@"AXRowHeaderUIElements";
NSString * const NSAccessibilityRowsAttribute=@"AXRows";
NSString * const NSAccessibilitySelectedColumnsAttribute=@"AXSelectedColumns";
NSString * const NSAccessibilitySelectedRowsAttribute=@"AXSelectedRows";
NSString * const NSAccessibilitySortDirectionAttribute=@"AXSortDirection";
NSString * const NSAccessibilityVisibleColumnsAttribute=@"AXVisibleColumns";
NSString * const NSAccessibilityVisibleRowsAttribute=@"AXVisibleRows";

NSString * const NSAccessibilityDisclosedByRowAttribute=@"AXDisclosedByRow";
NSString * const NSAccessibilityDisclosedRowsAttribute=@"AXDisclosedRows";
NSString * const NSAccessibilityDisclosingAttribute=@"AXDisclosing";
NSString * const NSAccessibilityDisclosureLevelAttribute=@"AXDisclosureLevel";

NSString * const NSAccessibilitySelectedCellsAttribute=@"AXSelectedCells";
NSString * const NSAccessibilityVisibleCellsAttribute=@"AXVisibleCells";

NSString * const NSAccessibilityCellForColumnAndRowParameterizedAttribute=@"AXCellForColumnAndRow";

NSString * const NSAccessibilityRowIndexRangeAttribute=@"AXRowIndexRange";
NSString * const NSAccessibilityColumnIndexRangeAttribute=@"AXColumnIndexRange";

NSString * const NSAccessibilityAscendingSortDirectionValue=@"NSAccessibilityAscendingSortDirectionValue";
NSString * const NSAccessibilityDescendingSortDirectionValue=@"NSAccessibilityDescendingSortDirectionValue";
NSString * const NSAccessibilityUnknownSortDirectionValue=@"NSAccessibilityUnknownSortDirectionValue";

NSString * const NSAccessibilityHorizontalUnitsAttribute=@"AXHorizontalUnits";
NSString * const NSAccessibilityVerticalUnitsAttribute=@"AXVerticalUnits";
NSString * const NSAccessibilityHorizontalUnitDescriptionAttribute=@"AXHorizontalUnitDescription";
NSString * const NSAccessibilityVerticalUnitDescriptionAttribute=@"AXVerticalUnitDescription";

NSString * const NSAccessibilityLayoutPointForScreenPointParameterizedAttribute=@"AXLayoutPointForScreenPoint";
NSString * const NSAccessibilityLayoutSizeForScreenSizeParameterizedAttribute=@"AXLayoutSizeForScreenSize";
NSString * const NSAccessibilityScreenPointForLayoutPointParameterizedAttribute=@"AXScreenPointForLayoutPoint";
NSString * const NSAccessibilityScreenSizeForLayoutSizeParameterizedAttribute=@"AXScreenSizeForLayoutSize";

NSString * const NSAccessibilityHandlesAttribute=@"AXHandles";

NSString * const NSAccessibilityAllowedValuesAttribute=@"AXAllowedValues";
NSString * const NSAccessibilityLabelUIElementsAttribute=@"AXLabelUIElements";
NSString * const NSAccessibilityLabelValueAttribute=@"AXLabelValue";

NSString * const NSAccessibilityMatteContentUIElementAttribute=@"AXMatteContentUIElement";
NSString * const NSAccessibilityMatteHoleAttribute=@"AXMatteHole";

NSString * const NSAccessibilityMarkerGroupUIElementAttribute=@"AXMarkerGroupUIElement";
NSString * const NSAccessibilityMarkerTypeAttribute=@"AXMarkerType";
NSString * const NSAccessibilityMarkerTypeDescriptionAttribute=@"AXMarkerTypeDescription";
NSString * const NSAccessibilityMarkerUIElementsAttribute=@"AXMarkerUIElements";
NSString * const NSAccessibilityMarkerValuesAttribute=@"AXMarkerValues";
NSString * const NSAccessibilityUnitDescriptionAttribute=@"AXUnitDescription";
NSString * const NSAccessibilityUnitsAttribute=@"AXUnits";

NSString * const NSAccessibilityCenterTabStopMarkerTypeValue=@"NSAccessibilityCenterTabStopMarkerTypeValue";
NSString * const NSAccessibilityDecimalTabStopMarkerTypeValue=@"NSAccessibilityDecimalTabStopMarkerTypeValue";
NSString * const NSAccessibilityFirstLineIndentMarkerTypeValue=@"NSAccessibilityFirstLineIndentMarkerTypeValue";
NSString * const NSAccessibilityHeadIndentMarkerTypeValue=@"NSAccessibilityHeadIndentMarkerTypeValue";
NSString * const NSAccessibilityLeftTabStopMarkerTypeValue=@"NSAccessibilityLeftTabStopMarkerTypeValue";
NSString * const NSAccessibilityRightTabStopMarkerTypeValue=@"NSAccessibilityRightTabStopMarkerTypeValue";
NSString * const NSAccessibilityTailIndentMarkerTypeValue=@"NSAccessibilityTailIndentMarkerTypeValue";
NSString * const NSAccessibilityUnknownMarkerTypeValue=@"NSAccessibilityUnknownMarkerTypeValue";

NSString * const NSAccessibilityCentimetersUnitValue=@"NSAccessibilityCentimetersUnitValue";
NSString * const NSAccessibilityInchesUnitValue=@"NSAccessibilityInchesUnitValue";
NSString * const NSAccessibilityPicasUnitValue=@"NSAccessibilityPicasUnitValue";
NSString * const NSAccessibilityPointsUnitValue=@"NSAccessibilityPointsUnitValue";
NSString * const NSAccessibilityUnknownUnitValue=@"NSAccessibilityUnknownUnitValue";

NSString * const NSAccessibilityLinkedUIElementsAttribute=@"AXLinkedUIElements";
NSString * const NSAccessibilityServesAsTitleForUIElementsAttribute=@"AXServesAsTitleForUIElements";
NSString * const NSAccessibilityTitleUIElementAttribute=@"AXTitleUIElement";

NSString * const NSAccessibilityDecrementButtonAttribute=@"AXDecrementButton";
NSString * const NSAccessibilityDocumentAttribute=@"AXDocument";
NSString * const NSAccessibilityEditedAttribute=@"AXEdited";
NSString * const NSAccessibilityExpandedAttribute=@"AXExpanded";
NSString * const NSAccessibilityFilenameAttribute=@"AXFilename";
NSString * const NSAccessibilityHeaderAttribute=@"AXHeader";
NSString * const NSAccessibilityHorizontalScrollBarAttribute=@"AXHorizontalScrollBar";
NSString * const NSAccessibilityIncrementButtonAttribute=@"AXIncrementButton";
NSString * const NSAccessibilityIndexAttribute=@"AXIndex";
NSString * const NSAccessibilityNextContentsAttribute=@"AXNextContents";
NSString * const NSAccessibilityOverflowButtonAttribute=@"AXOverflowButton";
NSString * const NSAccessibilityPreviousContentsAttribute=@"AXPreviousContents";
NSString * const NSAccessibilitySelectedAttribute=@"AXSelected";
NSString * const NSAccessibilitySplittersAttribute=@"AXSplitters";
NSString * const NSAccessibilityTabsAttribute=@"AXTabs";
NSString * const NSAccessibilityURLAttribute=@"AXURL";
NSString * const NSAccessibilityVerticalScrollBarAttribute=@"AXVerticalScrollBar";
NSString * const NSAccessibilityWarningValueAttribute=@"AXWarningValue";
NSString * const NSAccessibilityCriticalValueAttribute=@"AXCriticalValue";
NSString * const NSAccessibilityPlaceholderValueAttribute=@"AXPlaceholderValue";
NSString * const NSAccessibilityMarkedMisspelledTextAttribute=@"AXMarkedMisspelledText";

NSString * const NSAccessibilityApplicationRole=@"AXApplication";
NSString * const NSAccessibilityBrowserRole=@"AXBrowser";
NSString * const NSAccessibilityBusyIndicatorRole=@"AXBusyIndicator";
NSString * const NSAccessibilityButtonRole=@"AXButton";
NSString * const NSAccessibilityLevelIndicatorRole=@"AXLevelIndicator";
NSString * const NSAccessibilityPopoverRole=@"AXPopover";
NSString * const NSAccessibilityCellRole=@"AXCell";
NSString * const NSAccessibilityCheckBoxRole=@"AXCheckBox";
NSString * const NSAccessibilityColorWellRole=@"AXColorWell";
NSString * const NSAccessibilityColumnRole=@"AXColumn";
NSString * const NSAccessibilityComboBoxRole=@"AXComboBox";
NSString * const NSAccessibilityDisclosureTriangleRole=@"AXDisclosureTriangle";
NSString * const NSAccessibilityDrawerRole=@"AXDrawer";
NSString * const NSAccessibilityGridRole=@"AXGrid";
NSString * const NSAccessibilityGroupRole=@"AXGroup";
NSString * const NSAccessibilityGrowAreaRole=@"AXGrowArea";
NSString * const NSAccessibilityHandleRole=@"AXHandle";
NSString * const NSAccessibilityHelpTagRole=@"AXHelpTag";
NSString * const NSAccessibilityImageRole=@"AXImage";
NSString * const NSAccessibilityIncrementorRole=@"AXIncrementor";
NSString * const NSAccessibilityLayoutAreaRole=@"AXLayoutArea";
NSString * const NSAccessibilityLayoutItemRole=@"AXLayoutItem";
NSString * const NSAccessibilityLinkRole=@"AXLink";
NSString * const NSAccessibilityListRole=@"AXList";
NSString * const NSAccessibilityMatteRole=@"AXMatte";
NSString * const NSAccessibilityMenuBarRole=@"AXMenuBar";
NSString * const NSAccessibilityMenuButtonRole=@"AXMenuButton";
NSString * const NSAccessibilityMenuItemRole=@"AXMenuItem";
NSString * const NSAccessibilityMenuRole=@"AXMenu";
NSString * const NSAccessibilityOutlineRole=@"AXOutline";
NSString * const NSAccessibilityPopUpButtonRole=@"AXPopUpButton";
NSString * const NSAccessibilityProgressIndicatorRole=@"AXProgressIndicator";
NSString * const NSAccessibilityRadioButtonRole=@"AXRadioButton";
NSString * const NSAccessibilityRadioGroupRole=@"AXRadioGroup";
NSString * const NSAccessibilityRelevanceIndicatorRole=@"AXRelevanceIndicator";
NSString * const NSAccessibilityRowRole=@"AXRow";
NSString * const NSAccessibilityRulerMarkerRole=@"AXRulerMarker";
NSString * const NSAccessibilityRulerRole=@"AXRuler";
NSString * const NSAccessibilityScrollAreaRole=@"AXScrollArea";
NSString * const NSAccessibilityScrollBarRole=@"AXScrollBar";
NSString * const NSAccessibilitySheetRole=@"AXSheet";
NSString * const NSAccessibilitySliderRole=@"AXSlider";
NSString * const NSAccessibilitySortButtonRole=@"AXSortButton";
NSString * const NSAccessibilitySplitGroupRole=@"AXSplitGroup";
NSString * const NSAccessibilitySplitterRole=@"AXSplitter";
NSString * const NSAccessibilityStaticTextRole=@"AXStaticText";
NSString * const NSAccessibilitySystemWideRole=@"AXSystemWide";
NSString * const NSAccessibilityTabGroupRole=@"AXTabGroup";
NSString * const NSAccessibilityTableRole=@"AXTable";
NSString * const NSAccessibilityTextAreaRole=@"AXTextArea";
NSString * const NSAccessibilityTextFieldRole=@"AXTextField";
NSString * const NSAccessibilityToolbarRole=@"AXToolbar";
NSString * const NSAccessibilityUnknownRole=@"AXUnknown";
NSString * const NSAccessibilityValueIndicatorRole=@"AXValueIndicator";
NSString * const NSAccessibilityWindowRole=@"AXWindow";

NSString * const NSAccessibilityCloseButtonSubrole=@"AXCloseButton";
/* Firefox 160.0 (MPL-2.0), accessible/base/RoleMap.inc, line 363: a page
   tab's subrole is @"AXTabButton", which, in its words, "can be upgraded to
   NSAccessibilityTabButtonSubrole"; Chromium (ax_platform_node_cocoa.mm,
   line 147) and LibreOffice 26.8.3 (vcl/osx/a11yrolehelper.mm, line 225)
   give that constant to the same role. */
NSString * const NSAccessibilityTabButtonSubrole=@"AXTabButton";
NSString * const NSAccessibilityDecrementArrowSubrole=@"AXDecrementArrow";
NSString * const NSAccessibilityDecrementPageSubrole=@"AXDecrementPage";
NSString * const NSAccessibilityDialogSubrole=@"AXDialog";
NSString * const NSAccessibilityFloatingWindowSubrole=@"AXFloatingWindow";
NSString * const NSAccessibilityIncrementArrowSubrole=@"AXIncrementArrow";
NSString * const NSAccessibilityIncrementPageSubrole=@"AXIncrementPage";
NSString * const NSAccessibilityMinimizeButtonSubrole=@"AXMinimizeButton";
NSString * const NSAccessibilityOutlineRowSubrole=@"AXOutlineRow";
NSString * const NSAccessibilitySearchFieldSubrole=@"AXSearchField";
NSString * const NSAccessibilitySecureTextFieldSubrole=@"AXSecureTextField";
NSString * const NSAccessibilityStandardWindowSubrole=@"AXStandardWindow";
NSString * const NSAccessibilitySystemDialogSubrole=@"AXSystemDialog";
NSString * const NSAccessibilitySystemFloatingWindowSubrole=@"AXSystemFloatingWindow";
NSString * const NSAccessibilityTableRowSubrole=@"AXTableRow";
NSString * const NSAccessibilityTextAttachmentSubrole=@"AXTextAttachment";
NSString * const NSAccessibilityTextLinkSubrole=@"AXTextLink";
NSString * const NSAccessibilityTimelineSubrole=@"AXTimeline";
NSString * const NSAccessibilityToolbarButtonSubrole=@"AXToolbarButton";
NSString * const NSAccessibilityUnknownSubrole=@"AXUnknown";
NSString * const NSAccessibilityZoomButtonSubrole=@"AXZoomButton";
NSString * const NSAccessibilitySortButtonSubrole=@"AXSortButton";
NSString * const NSAccessibilityRatingIndicatorSubrole=@"AXRatingIndicator";
NSString * const NSAccessibilityContentListSubrole=@"AXContentList";
NSString * const NSAccessibilityDefinitionListSubrole=@"AXDefinitionList";
NSString * const NSAccessibilitySwitchSubrole=@"AXSwitch";
NSString * const NSAccessibilityToggleSubrole=@"AXToggle";


NSString * const NSAccessibilityCancelAction=@"AXCancel";
NSString * const NSAccessibilityConfirmAction=@"AXConfirm";
NSString * const NSAccessibilityDecrementAction=@"AXDecrement";
NSString * const NSAccessibilityDeleteAction=@"AXDelete";
NSString * const NSAccessibilityIncrementAction=@"AXIncrement";
NSString * const NSAccessibilityPickAction=@"AXPick";
NSString * const NSAccessibilityPressAction=@"AXPress";
NSString * const NSAccessibilityRaiseAction=@"AXRaise";
NSString * const NSAccessibilityShowMenuAction=@"AXShowMenu";

NSString * const NSAccessibilityMainWindowChangedNotification=@"AXMainWindowChanged";
NSString * const NSAccessibilityFocusedWindowChangedNotification=@"AXFocusedWindowChanged";
NSString * const NSAccessibilityFocusedUIElementChangedNotification=@"AXFocusedUIElementChanged";

NSString * const NSAccessibilityWindowCreatedNotification=@"AXWindowCreated";
NSString * const NSAccessibilityWindowDeminiaturizedNotification=@"AXWindowDeminiaturized";
NSString * const NSAccessibilityWindowMiniaturizedNotification=@"AXWindowMiniaturized";
NSString * const NSAccessibilityWindowMovedNotification=@"AXWindowMoved";
NSString * const NSAccessibilityWindowResizedNotification=@"AXWindowResized";

NSString * const NSAccessibilityApplicationActivatedNotification=@"AXApplicationActivated";
NSString * const NSAccessibilityApplicationDeactivatedNotification=@"AXApplicationDeactivated";
NSString * const NSAccessibilityApplicationHiddenNotification=@"AXApplicationHidden";
NSString * const NSAccessibilityApplicationShownNotification=@"AXApplicationShown";

NSString * const NSAccessibilityDrawerCreatedNotification=@"AXDrawerCreated";
NSString * const NSAccessibilitySheetCreatedNotification=@"AXSheetCreated";

NSString * const NSAccessibilityCreatedNotification=@"AXCreated";
NSString * const NSAccessibilityMovedNotification=@"AXMoved";
NSString * const NSAccessibilityResizedNotification=@"AXResized";
NSString * const NSAccessibilityTitleChangedNotification=@"AXTitleChanged";
NSString * const NSAccessibilityUIElementDestroyedNotification=@"AXUIElementDestroyed";
NSString * const NSAccessibilityValueChangedNotification=@"AXValueChanged";

NSString * const NSAccessibilityHelpTagCreatedNotification=@"AXHelpTagCreated";
NSString * const NSAccessibilityRowCountChangedNotification=@"AXRowCountChanged";
NSString * const NSAccessibilitySelectedChildrenChangedNotification=@"AXSelectedChildrenChanged";
NSString * const NSAccessibilitySelectedColumnsChangedNotification=@"AXSelectedColumnsChanged";
NSString * const NSAccessibilitySelectedRowsChangedNotification=@"AXSelectedRowsChanged";
NSString * const NSAccessibilitySelectedTextChangedNotification=@"AXSelectedTextChanged";
NSString * const NSAccessibilityRowExpandedNotification=@"AXRowExpanded";
NSString * const NSAccessibilityRowCollapsedNotification=@"AXRowCollapsed";
NSString * const NSAccessibilitySelectedCellsChangedNotification=@"AXSelectedCellsChanged";
NSString * const NSAccessibilityUnitsChangedNotification=@"AXUnitsChanged";
NSString * const NSAccessibilitySelectedChildrenMovedNotification=@"AXSelectedChildrenMoved";

NSString * const NSAccessibilityErrorCodeExceptionInfo=@"NSAccessibilityErrorCodeExceptionInfo";

NSString * const NSAccessibilityException=@"NSAccessibilityException";
NSString * const NSAccessibilityAnnouncementRequestedNotification=@"AXAnnouncementRequested";
NSString * const NSAccessibilityAnnouncementKey=@"AXAnnouncementKey";
NSString * const NSAccessibilityPriorityKey=@"AXPriorityKey";
NSString * const NSAccessibilityUIElementsKey=@"AXUIElementsKey";
NSString * const NSAccessibilityLayoutChangedNotification=@"AXLayoutChanged";

/* Sent to the observers that other processes (or this one) registered
   for it on that element or on the application (NSAccessibilityServer.m);
   with none registered, nothing is done and no message is sent. */
void NSAccessibilityPostNotification(id element,NSString *notification) {
   if(NSAccessibilityServerListening())
    NSAccessibilityServerPost(element,notification,nil);
}

void NSAccessibilityPostNotificationWithUserInfo(id element,NSString *notification,NSDictionary *userInfo) {
   if(NSAccessibilityServerListening())
    NSAccessibilityServerPost(element,notification,userInfo);
}

/* What a role is called: its name without the AX prefix, in words
   ("AXPopUpButton": "pop up button"), and the subrole's when there is
   one. */
static NSString *wordsOfName(NSString *name) {
   NSMutableString *result=[NSMutableString string];
   NSUInteger       i,length;

   if([name hasPrefix:@"AX"])
    name=[name substringFromIndex:2];
   length=[name length];
   for(i=0;i<length;i++){
    unichar c=[name characterAtIndex:i];

    if(i>0 && c>='A' && c<='Z')
     [result appendString:@" "];
    [result appendFormat:@"%C",(unichar)((c>='A' && c<='Z')?c+('a'-'A'):c)];
   }
   return result;
}

NSString *NSAccessibilityRoleDescription(NSString *role,NSString *subrole) {
   if([subrole length]>0)
    return wordsOfName(subrole);
   return ([role length]>0)?wordsOfName(role):nil;
}

NSString *NSAccessibilityRoleDescriptionForUIElement(id element) {
   NSString *role=[element respondsToSelector:@selector(accessibilityRole)]?[element accessibilityRole]:nil;
   NSString *subrole=[element respondsToSelector:@selector(accessibilitySubrole)]?[element accessibilitySubrole]:nil;

   if(role==nil && [element respondsToSelector:@selector(accessibilityAttributeValue:)])
    role=[element accessibilityAttributeValue:NSAccessibilityRoleAttribute];
   return NSAccessibilityRoleDescription(role,subrole);
}

NSString *NSAccessibilityActionDescription(NSString *action) {
   return ([action length]>0)?wordsOfName(action):nil;
}

/* Whether the object's class has its own method, not NSObject's default
   below. */
static BOOL overridden(id element,SEL selector) {
   return class_getMethodImplementation(object_getClass(element),selector)!=
          class_getMethodImplementation([NSObject class],selector);
}

/* Minkar: an element is ignored when it says it is not an accessibility
   element (an NSView is not, an NSButton is: its cell is), or, with only
   the older protocol, when its own accessibilityIsIgnored says so; as on
   the reference. */
BOOL NSAccessibilityMinkarIsIgnored(id element) {
   if(element==nil)
    return YES;
   if(overridden(element,@selector(isAccessibilityElement)))
    return ![element isAccessibilityElement];
   if(overridden(element,@selector(accessibilityIsIgnored)))
    return [element accessibilityIsIgnored];
   return ![element isAccessibilityElement];
}

static BOOL elementIsIgnored(id element) {
   return NSAccessibilityMinkarIsIgnored(element);
}

/* An element's children as it gives them: through the older protocol's
   attribute when its class answers attributes itself, else the property. */
static NSArray *elementChildren(id element) {
   id children;

   if(overridden(element,@selector(accessibilityAttributeValue:)))
    children=[element accessibilityAttributeValue:NSAccessibilityChildrenAttribute];
   else
    children=[element accessibilityChildren];
   return [children isKindOfClass:[NSArray class]]?children:nil;
}

static id elementParent(id element) {
   id parent;

   if(overridden(element,@selector(accessibilityAttributeValue:)))
    parent=[element accessibilityAttributeValue:NSAccessibilityParentAttribute];
   else
    parent=[element accessibilityParent];
   if(parent==nil && [element isKindOfClass:[NSView class]])
    parent=[(NSView *)element superview];
   return parent;
}

static void addUnignored(NSMutableArray *result,id element,int depth) {
   if(depth>64)
    return;
   if(!elementIsIgnored(element))
    [result addObject:element];
   else {
    for(id child in elementChildren(element))
     addUnignored(result,child,depth+1);
   }
}

/* The children, each ignored one replaced by its unignored children. */
NSArray *NSAccessibilityUnignoredChildren(NSArray *originalChildren) {
   NSMutableArray *result=[NSMutableArray array];

   for(id child in originalChildren)
    addUnignored(result,child,0);
   return result;
}

NSArray *NSAccessibilityUnignoredChildrenForOnlyChild(id originalChild) {
   NSMutableArray *result=[NSMutableArray array];

   if(originalChild!=nil)
    addUnignored(result,originalChild,0);
   return result;
}

NSArray *NSAccessibilityMinkarUnignoredChildren(id element) {
   return NSAccessibilityUnignoredChildren(elementChildren(element));
}

/* The element if it is not ignored, else its only unignored descendant
   (nil when there are none or several). */
id NSAccessibilityUnignoredDescendant(id element) {
   NSArray *unignored;

   if(element==nil || !elementIsIgnored(element))
    return element;
   unignored=NSAccessibilityUnignoredChildren(elementChildren(element));
   return ([unignored count]==1)?[unignored objectAtIndex:0]:nil;
}

/* The first parent that is not ignored (a view's superview when it gives
   no parent), or nil. */
id NSAccessibilityMinkarUnignoredParent(id element) {
   id parent=elementParent(element);
   int depth;

   for(depth=0;parent!=nil && depth<256 && elementIsIgnored(parent);depth++)
    parent=elementParent(parent);
   return (parent!=nil && !elementIsIgnored(parent))?parent:nil;
}

/* The element itself, or the first ancestor that is not ignored. */
id NSAccessibilityUnignoredAncestor(id element) {
   if(element==nil || !elementIsIgnored(element))
    return element;
   return NSAccessibilityMinkarUnignoredParent(element);
}

/* The element of the key window's first responder: a field editor stands
   for the field it edits, a control for its cell, and an element's own
   focused element when it gives one. */
id NSAccessibilityMinkarFocusedElement(void) {
   NSWindow *key=[NSApp keyWindow];
   id responder=[key firstResponder],focused;

   if(key==nil)
    return nil;
   if([responder isKindOfClass:[NSText class]] && [(NSText *)responder isFieldEditor] && [(NSText *)responder delegate]!=nil)
    responder=[(NSText *)responder delegate];
   if(responder==nil || responder==key)
    return key;
   if([responder isKindOfClass:[NSControl class]] && [(NSControl *)responder cell]!=nil)
    responder=[(NSControl *)responder cell];
   if(overridden(responder,@selector(accessibilityFocusedUIElement)) && (focused=[responder accessibilityFocusedUIElement])!=nil)
    responder=focused;
   focused=NSAccessibilityUnignoredAncestor(responder);
   return (focused!=nil)?focused:key;
}

/* A password field, its cell or its field editor, or an element that says
   it is one: it does not give its text to other processes. */
BOOL NSAccessibilityMinkarIsSecure(id element) {
   id subrole=nil;

   if([element isKindOfClass:[NSSecureTextFieldCell class]] || [element isKindOfClass:[NSSecureTextField class]])
    return YES;
   if([element isKindOfClass:[NSText class]] && [(NSText *)element isFieldEditor] &&
      [[(NSText *)element delegate] isKindOfClass:[NSSecureTextField class]])
    return YES;
   @try {
    subrole=[element accessibilityAttributeValue:NSAccessibilitySubroleAttribute];
   } @catch(id exception) {
    return NO;
   }
   return [subrole isKindOfClass:[NSString class]] && [subrole isEqualToString:NSAccessibilitySecureTextFieldSubrole];
}

NSRect NSAccessibilityFrameInView(NSView *parentView,NSRect frame) {
   NSWindow *window=[parentView window];
   NSRect    inWindow=[parentView convertRect:frame toView:nil];

   if(window==nil)
    return inWindow;
   inWindow.origin=[window convertBaseToScreen:inWindow.origin];
   return inWindow;
}

NSPoint NSAccessibilityPointInView(NSView *parentView,NSPoint point) {
   NSWindow *window=[parentView window];
   NSPoint   inWindow=[parentView convertPoint:point toView:nil];

   return (window!=nil)?[window convertBaseToScreen:inWindow]:inWindow;
}

void NSAccessibilityRaiseBadArgumentException(id element,NSString *attribute,id value) {
   [NSException raise:NSAccessibilityException format:@"%@: bad value %@ for %@",element,value,attribute];
}

@implementation NSAccessibilityCustomRotorSearchParameters
-(void)dealloc { [_currentItem release]; [_filterString release]; [super dealloc]; }
-(NSAccessibilityCustomRotorItemResult *)currentItem { return _currentItem; }
-(void)setCurrentItem:(NSAccessibilityCustomRotorItemResult *)item { item=[item retain]; [_currentItem release]; _currentItem=item; }
-(NSAccessibilityCustomRotorSearchDirection)searchDirection { return _searchDirection; }
-(void)setSearchDirection:(NSAccessibilityCustomRotorSearchDirection)value { _searchDirection=value; }
-(NSString *)filterString { return _filterString; }
-(void)setFilterString:(NSString *)value { value=[value copy]; [_filterString release]; _filterString=value; }
@end

@implementation NSAccessibilityCustomRotor
-initWithLabel:(NSString *)label itemSearchDelegate:(id)itemSearchDelegate {
   _label=[label copy];
   _itemSearchDelegate=itemSearchDelegate;
   return self;
}
-initWithRotorType:(NSAccessibilityCustomRotorType)rotorType itemSearchDelegate:(id)itemSearchDelegate {
   _type=rotorType;
   _itemSearchDelegate=itemSearchDelegate;
   return self;
}
-(void)dealloc { [_label release]; [super dealloc]; }
-(NSAccessibilityCustomRotorType)type { return _type; }
-(void)setType:(NSAccessibilityCustomRotorType)value { _type=value; }
-(NSString *)label { return _label; }
-(void)setLabel:(NSString *)value { value=[value copy]; [_label release]; _label=value; }
-(id)itemSearchDelegate { return _itemSearchDelegate; }
-(void)setItemSearchDelegate:(id)value { _itemSearchDelegate=value; }
-(id)itemLoadingDelegate { return _itemLoadingDelegate; }
-(void)setItemLoadingDelegate:(id)value { _itemLoadingDelegate=value; }
@end

@implementation NSAccessibilityCustomRotorItemResult
-initWithTargetElement:(id)targetElement {
   _targetElement=targetElement;
   _targetRange=NSMakeRange(NSNotFound,0);
   return self;
}
-initWithItemLoadingToken:(id)itemLoadingToken customLabel:(NSString *)customLabel {
   _itemLoadingToken=[itemLoadingToken retain];
   _customLabel=[customLabel copy];
   _targetRange=NSMakeRange(NSNotFound,0);
   return self;
}
-(void)dealloc { [_itemLoadingToken release]; [_customLabel release]; [super dealloc]; }
-(id)targetElement { return _targetElement; }
-(id)itemLoadingToken { return _itemLoadingToken; }
-(NSRange)targetRange { return _targetRange; }
-(void)setTargetRange:(NSRange)value { _targetRange=value; }
-(NSString *)customLabel { return _customLabel; }
-(void)setCustomLabel:(NSString *)value { value=[value copy]; [_customLabel release]; _customLabel=value; }
@end

/* The properties are kept with the object, for an assistive application
   to read. */
static char accessibilityKey;

static NSMutableDictionary *accessibilityValues(id object) {
   NSMutableDictionary *values=objc_getAssociatedObject(object,&accessibilityKey);

   if(values==nil){
    values=[NSMutableDictionary dictionary];
    objc_setAssociatedObject(object,&accessibilityKey,values,OBJC_ASSOCIATION_RETAIN);
   }
   return values;
}

static id accessibilityGet(id object,NSString *key) {
   id value=[objc_getAssociatedObject(object,&accessibilityKey) objectForKey:key];

   return (value==[NSNull null])?nil:value;
}

static void accessibilitySet(id object,NSString *key,id value) {
   if(value==nil)
    [accessibilityValues(object) removeObjectForKey:key];
   else
    [accessibilityValues(object) setObject:value forKey:key];
}

#define AX_OBJECT(getter,setter,key) \
-(id)getter { return accessibilityGet(self,key); } \
-(void)setter:(id)value { accessibilitySet(self,key,value); }

#define AX_WEAK(getter,setter,key) \
-(id)getter { return [accessibilityGet(self,key) nonretainedObjectValue]; } \
-(void)setter:(id)value { accessibilitySet(self,key,(value!=nil)?[NSValue valueWithNonretainedObject:value]:nil); }

/* ---- What the standard classes are unless told otherwise (Minkar) ----
   From the documentation of NSAccessibility's roles, subroles, attributes
   and actions: a window is an AXWindow whose children are its content, the
   application an AXApplication whose children are its windows, a control's
   cell the element of its control (a button an AXButton, a check box an
   AXCheckBox, a text field an AXTextField, a label an AXStaticText). */

static BOOL isToggleCell(id object,BOOL *radio) {
   NSString *name;

   *radio=NO;
   if(![object isKindOfClass:[NSButtonCell class]] || [object isKindOfClass:[NSPopUpButtonCell class]])
    return NO;
   name=[[(NSButtonCell *)object image] name];
   *radio=[name isEqualToString:@"NSRadioButton"] || [name isEqualToString:@"NSHighlightedRadioButton"];
   return *radio || [name isEqualToString:@"NSSwitch"] || [name isEqualToString:@"NSHighlightedSwitch"];
}

static BOOL isTextView(id object) {
   return [object isKindOfClass:[NSTextView class]] && ![(NSText *)object isFieldEditor];
}

static BOOL isTextCell(id object) {
   return [object isKindOfClass:[NSTextFieldCell class]];
}

static BOOL isText(id object) {
   return isTextView(object) || isTextCell(object);
}

/* The field editor editing a control's own cell, if it is being edited. */
static NSText *editorOf(id cell) {
   id control=[(NSCell *)cell controlView];

   if([control isKindOfClass:[NSControl class]] && [(NSControl *)control cell]==cell)
    return [(NSControl *)control currentEditor];
   return nil;
}

static NSString *textOf(id object) {
   NSText *editor;

   if(isTextView(object))
    return [(NSText *)object string];
   if(isTextCell(object))
    return ((editor=editorOf(object))!=nil)?[editor string]:[(NSCell *)object stringValue];
   return nil;
}

static NSRange selectionOf(id object) {
   NSText *text=isTextView(object)?(NSText *)object:(isTextCell(object)?editorOf(object):nil);

   if(text!=nil)
    return [text selectedRange];
   return NSMakeRange([textOf(object) length],0);
}

/* The app's windows that show, front to back. */
static NSArray *visibleWindows(void) {
   NSMutableArray *result=[NSMutableArray array];

   for(NSWindow *window in [NSApp orderedWindows])
    if([window isVisible])
     [result addObject:window];
   for(NSWindow *window in [NSApp windows])
    if([window isVisible] && ![result containsObject:window] &&
       !([window respondsToSelector:@selector(_isInternalWindow)] && [window _isInternalWindow]))
     [result addObject:window];
   return result;
}

static NSString *defaultRole(id object) {
   BOOL radio;

   if([object isKindOfClass:[NSApplication class]])
    return NSAccessibilityApplicationRole;
   if([object isKindOfClass:[NSWindow class]])
    return NSAccessibilityWindowRole;
   if([object isKindOfClass:[NSSecureTextFieldCell class]])
    return NSAccessibilityTextFieldRole;
   if([object isKindOfClass:[NSTextFieldCell class]])
    return [(NSCell *)object isEditable]?NSAccessibilityTextFieldRole:NSAccessibilityStaticTextRole;
   if([object isKindOfClass:[NSPopUpButtonCell class]])
    return NSAccessibilityPopUpButtonRole;
   if(isToggleCell(object,&radio))
    return radio?NSAccessibilityRadioButtonRole:NSAccessibilityCheckBoxRole;
   if([object isKindOfClass:[NSButtonCell class]])
    return NSAccessibilityButtonRole;
   if([object isKindOfClass:[NSSliderCell class]])
    return NSAccessibilitySliderRole;
   if([object isKindOfClass:[NSImageCell class]])
    return NSAccessibilityImageRole;
   if(isTextView(object))
    return NSAccessibilityTextAreaRole;
   if([object isKindOfClass:[NSView class]])
    return NSAccessibilityGroupRole;
   return nil;
}

static NSString *defaultSubrole(id object) {
   if([object isKindOfClass:[NSWindow class]])
    return ([(NSWindow *)object styleMask]&NSTitledWindowMask)?NSAccessibilityStandardWindowSubrole:nil;
   if([object isKindOfClass:[NSSecureTextFieldCell class]] || [object isKindOfClass:[NSSecureTextField class]])
    return NSAccessibilitySecureTextFieldSubrole;
   return nil;
}

static NSString *defaultTitle(id object) {
   if([object isKindOfClass:[NSApplication class]]){
    NSString *name=[[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleName"];
    return ([name length]>0)?name:[[NSProcessInfo processInfo] processName];
   }
   if([object isKindOfClass:[NSWindow class]])
    return [(NSWindow *)object title];
   if([object isKindOfClass:[NSButtonCell class]] && ![object isKindOfClass:[NSPopUpButtonCell class]])
    return [(NSButtonCell *)object title];
   return nil;
}

static id defaultValue(id object) {
   BOOL radio;

   if([object isKindOfClass:[NSSecureTextFieldCell class]])
    return nil;
   if(isText(object))
    return textOf(object);
   if(isToggleCell(object,&radio))
    return [NSNumber numberWithInteger:[(NSCell *)object state]];
   if([object isKindOfClass:[NSPopUpButtonCell class]])
    return [(NSPopUpButtonCell *)object titleOfSelectedItem];
   if([object isKindOfClass:[NSSliderCell class]])
    return [NSNumber numberWithDouble:[(NSCell *)object doubleValue]];
   return nil;
}

@implementation NSObject (NSAccessibilityProperties)

/* Minkar: unless set, as on the reference: a cell is an accessibility
   element, and so is a control without one (a color well); a control with
   a cell stands aside for it, and any other view is not one. The
   application, a window and a text view are; so is an object of an app's
   own that answers accessibility itself. */
-(BOOL)isAccessibilityElement {
   NSNumber *own=accessibilityGet(self,@"element");

   if(own!=nil)
    return [own boolValue];
   if([self isKindOfClass:[NSCell class]])
    return YES;
   if([self isKindOfClass:[NSControl class]])
    return [(NSControl *)self cell]==nil;
   if([self isKindOfClass:[NSApplication class]] || [self isKindOfClass:[NSWindow class]] || isTextView(self))
    return YES;
   if(![self isKindOfClass:[NSView class]] && ![self isKindOfClass:[NSMenu class]] &&
      (overridden(self,@selector(accessibilityAttributeValue:)) || overridden(self,@selector(accessibilityRole))))
    return YES;
   return NO;
}
-(void)setAccessibilityElement:(BOOL)flag { accessibilitySet(self,@"element",[NSNumber numberWithBool:flag]); }

AX_OBJECT(accessibilityLabel,setAccessibilityLabel,@"label")
AX_OBJECT(accessibilityHelp,setAccessibilityHelp,@"help")
AX_OBJECT(accessibilityIdentifier,setAccessibilityIdentifier,@"identifier")
AX_OBJECT(accessibilityValueDescription,setAccessibilityValueDescription,@"valueDescription")

/* Each: its own, or the standard class's. */
-(NSString *)accessibilityRole {
   NSString *own=accessibilityGet(self,@"role");
   return (own!=nil)?own:defaultRole(self);
}
-(void)setAccessibilityRole:(NSString *)value { accessibilitySet(self,@"role",value); }

-(NSString *)accessibilitySubrole {
   NSString *own=accessibilityGet(self,@"subrole");
   return (own!=nil)?own:defaultSubrole(self);
}
-(void)setAccessibilitySubrole:(NSString *)value { accessibilitySet(self,@"subrole",value); }

-(NSString *)accessibilityTitle {
   NSString *own=accessibilityGet(self,@"title");
   return (own!=nil)?own:defaultTitle(self);
}
-(void)setAccessibilityTitle:(NSString *)value { accessibilitySet(self,@"title",value); }

-(id)accessibilityValue {
   id own=accessibilityGet(self,@"value");
   return (own!=nil)?own:defaultValue(self);
}
-(void)setAccessibilityValue:(id)value { accessibilitySet(self,@"value",value); }

/* Unless set, a view's children are its subviews (an ignored one stands
   for its own, see NSAccessibilityUnignoredChildren), a window's its
   content view, the application's its windows that show. */
-(NSArray *)accessibilityChildren {
   NSArray *own=accessibilityGet(self,@"children");
   NSView  *content;

   if(own!=nil)
    return own;
   if([self isKindOfClass:[NSApplication class]])
    return visibleWindows();
   if([self isKindOfClass:[NSWindow class]])
    return ((content=[(NSWindow *)self contentView])!=nil)?[NSArray arrayWithObject:content]:[NSArray array];
   /* A control's cell is its child, before its subviews. */
   if([self isKindOfClass:[NSControl class]] && [(NSControl *)self cell]!=nil)
    return [[NSArray arrayWithObject:[(NSControl *)self cell]] arrayByAddingObjectsFromArray:[(NSView *)self subviews]];
   if([self isKindOfClass:[NSView class]])
    return [(NSView *)self subviews];
   return nil;
}
-(void)setAccessibilityChildren:(NSArray *)value { accessibilitySet(self,@"children",value); }
AX_OBJECT(accessibilitySharedFocusElements,setAccessibilitySharedFocusElements,@"sharedFocusElements")
AX_OBJECT(accessibilityCustomRotors,setAccessibilityCustomRotors,@"customRotors")
AX_WEAK(accessibilityTitleUIElement,setAccessibilityTitleUIElement,@"titleUIElement")
/* Unless set, a cell's parent is its control, a window's content view's
   its window, another view's its superview, a window's the application. */
-(id)accessibilityParent {
   NSValue *own=accessibilityGet(self,@"parent");
   NSWindow *window;

   if(own!=nil)
    return [own nonretainedObjectValue];
   if([self isKindOfClass:[NSCell class]])
    return [(NSCell *)self controlView];
   if([self isKindOfClass:[NSWindow class]])
    return NSApp;
   if([self isKindOfClass:[NSView class]]){
    window=[(NSView *)self window];
    if(window!=nil && ([window contentView]==(NSView *)self || [(NSView *)self superview]==nil))
     return window;
    return [(NSView *)self superview];
   }
   return nil;
}
-(void)setAccessibilityParent:(id)value { accessibilitySet(self,@"parent",(value!=nil)?[NSValue valueWithNonretainedObject:value]:nil); }

/* Its own, or the role's description. */
-(NSString *)accessibilityRoleDescription {
   NSString *own=accessibilityGet(self,@"roleDescription");

   return (own!=nil)?own:NSAccessibilityRoleDescription([self accessibilityRole],[self accessibilitySubrole]);
}

-(void)setAccessibilityRoleDescription:(NSString *)value {
   accessibilitySet(self,@"roleDescription",value);
}

/* On screen, unless set: a view's frame, a window's, a cell's control's. */
-(NSRect)accessibilityFrame {
   NSValue *own=accessibilityGet(self,@"frame");
   id control;

   if(own!=nil)
    return [own rectValue];
   if([self isKindOfClass:[NSWindow class]])
    return [(NSWindow *)self frame];
   if([self isKindOfClass:[NSView class]])
    return NSAccessibilityFrameInView((NSView *)self,[(NSView *)self bounds]);
   if([self isKindOfClass:[NSCell class]] && [(control=[(NSCell *)self controlView]) isKindOfClass:[NSView class]])
    return NSAccessibilityFrameInView((NSView *)control,[(NSView *)control bounds]);
   return NSZeroRect;
}

-(void)setAccessibilityFrame:(NSRect)frame {
   accessibilitySet(self,@"frame",[NSValue valueWithRect:frame]);
}

-(BOOL)isAccessibilityEnabled {
   id own=accessibilityGet(self,@"enabled");

   if(own!=nil)
    return [own boolValue];
   if([self isKindOfClass:[NSCell class]])
    return [(NSCell *)self isEnabled];
   if([self isKindOfClass:[NSControl class]])
    return [(NSControl *)self isEnabled];
   return YES;
}

-(void)setAccessibilityEnabled:(BOOL)flag {
   accessibilitySet(self,@"enabled",[NSNumber numberWithBool:flag]);
}

/* Unless set: the key window, the first responder's element. */
-(BOOL)isAccessibilityFocused {
   id own=accessibilityGet(self,@"focused");

   if(own!=nil)
    return [own boolValue];
   if([self isKindOfClass:[NSWindow class]])
    return [(NSWindow *)self isKeyWindow];
   if([self isKindOfClass:[NSCell class]] || [self isKindOfClass:[NSView class]])
    return NSAccessibilityMinkarFocusedElement()==self;
   return NO;
}

-(void)setAccessibilityFocused:(BOOL)flag {
   accessibilitySet(self,@"focused",[NSNumber numberWithBool:flag]);
}

/* The application's own, set by the app, or the focused element of the
   key window (what its AXFocusedUIElement attribute reports). */
-(id)accessibilityApplicationFocusedUIElement {
   NSValue *own=accessibilityGet(self,@"applicationFocusedUIElement");

   if(own!=nil)
    return [own nonretainedObjectValue];
   return [self isKindOfClass:[NSApplication class]]?NSAccessibilityMinkarFocusedElement():nil;
}

-(void)setAccessibilityApplicationFocusedUIElement:(id)value {
   accessibilitySet(self,@"applicationFocusedUIElement",(value!=nil)?[NSValue valueWithNonretainedObject:value]:nil);
}

-(BOOL)isAccessibilityAlternateUIVisible {
   return [accessibilityGet(self,@"alternateUIVisible") boolValue];
}

/* Kept and given back; no attribute of the tree carries it to other
   processes (its attribute's name has no source in the tree yet), so the
   first call says so, as a noisy stub. */
-(void)setAccessibilityAlternateUIVisible:(BOOL)flag {
   _minkar_stub("-[NSObject(NSAccessibility) setAccessibilityAlternateUIVisible:] (kept, not reported to assistive apps)",__builtin_return_address(0));
   accessibilitySet(self,@"alternateUIVisible",flag?[NSNumber numberWithBool:YES]:nil);
}

@end

/* Minkar: the older API, as the reference platform maps it onto the
   properties (it was only declared). */
/* Values an app sets for attributes with accessibilitySetOverrideValue:
   forAttribute:, ahead of what the element says itself. */
static char accessibilityOverridesKey;

static NSDictionary *accessibilityOverrides(id object) {
   return objc_getAssociatedObject(object,&accessibilityOverridesKey);
}

/* The actions and the methods of the newer protocol that do them. */
static const struct {
   NSString * const *action;
   const char *selector;
} actionMethods[]={
   { &NSAccessibilityPressAction, "accessibilityPerformPress" },
   { &NSAccessibilityIncrementAction, "accessibilityPerformIncrement" },
   { &NSAccessibilityDecrementAction, "accessibilityPerformDecrement" },
   { &NSAccessibilityConfirmAction, "accessibilityPerformConfirm" },
   { &NSAccessibilityCancelAction, "accessibilityPerformCancel" },
   { &NSAccessibilityShowMenuAction, "accessibilityPerformShowMenu" },
   { &NSAccessibilityRaiseAction, "accessibilityPerformRaise" },
   { &NSAccessibilityPickAction, "accessibilityPerformPick" },
   { &NSAccessibilityDeleteAction, "accessibilityPerformDelete" },
};

static SEL methodForAction(id object,NSString *action) {
   size_t i;

   for(i=0;i<sizeof(actionMethods)/sizeof(actionMethods[0]);i++)
    if([*actionMethods[i].action isEqualToString:action]){
     SEL selector=sel_registerName(actionMethods[i].selector);
     return overridden(object,selector)?selector:NULL;
    }
   return NULL;
}

@implementation NSObject (NSAccessibility)

-(NSArray *)accessibilityAttributeNames {
   NSMutableArray *names=[NSMutableArray arrayWithObjects:NSAccessibilityRoleAttribute,NSAccessibilityRoleDescriptionAttribute,
      NSAccessibilitySubroleAttribute,NSAccessibilityTitleAttribute,NSAccessibilityDescriptionAttribute,
      NSAccessibilityValueAttribute,NSAccessibilityHelpAttribute,NSAccessibilityParentAttribute,
      NSAccessibilityChildrenAttribute,NSAccessibilityEnabledAttribute,NSAccessibilityFocusedAttribute,
      NSAccessibilityPositionAttribute,NSAccessibilitySizeAttribute,NSAccessibilityIdentifierAttribute,nil];
   NSDictionary *overrides=accessibilityOverrides(self);

   if([self isKindOfClass:[NSApplication class]])
    [names addObjectsFromArray:[NSArray arrayWithObjects:NSAccessibilityWindowsAttribute,NSAccessibilityMainWindowAttribute,
       NSAccessibilityFocusedWindowAttribute,NSAccessibilityFocusedUIElementAttribute,NSAccessibilityFrontmostAttribute,
       NSAccessibilityHiddenAttribute,NSAccessibilityMenuBarAttribute,nil]];
   if([self isKindOfClass:[NSWindow class]])
    [names addObjectsFromArray:[NSArray arrayWithObjects:NSAccessibilityMainAttribute,NSAccessibilityMinimizedAttribute,nil]];
   if([self isKindOfClass:[NSView class]] || [self isKindOfClass:[NSCell class]])
    [names addObjectsFromArray:[NSArray arrayWithObjects:NSAccessibilityWindowAttribute,NSAccessibilityTopLevelUIElementAttribute,nil]];
   if(isText(self))
    [names addObjectsFromArray:[NSArray arrayWithObjects:NSAccessibilityNumberOfCharactersAttribute,
       NSAccessibilitySelectedTextAttribute,NSAccessibilitySelectedTextRangeAttribute,nil]];
   if([self isKindOfClass:[NSSliderCell class]])
    [names addObjectsFromArray:[NSArray arrayWithObjects:NSAccessibilityMinValueAttribute,NSAccessibilityMaxValueAttribute,nil]];
   for(NSString *name in overrides)
    if(![names containsObject:name])
     [names addObject:name];
   return names;
}

-(BOOL)accessibilitySetOverrideValue:(id)value forAttribute:(NSString *)attribute {
   NSMutableDictionary *overrides;

   if(attribute==nil)
    return NO;
   overrides=objc_getAssociatedObject(self,&accessibilityOverridesKey);
   if(overrides==nil){
    overrides=[NSMutableDictionary dictionary];
    objc_setAssociatedObject(self,&accessibilityOverridesKey,overrides,OBJC_ASSOCIATION_RETAIN);
   }
   if(value==nil)
    [overrides removeObjectForKey:attribute];
   else
    [overrides setObject:value forKey:attribute];
   return YES;
}

-accessibilityAttributeValue:(NSString *)attribute {
   id override=[accessibilityOverrides(self) objectForKey:attribute];

   if(override!=nil) return override;
   if([attribute isEqualToString:NSAccessibilityRoleAttribute]) return [self accessibilityRole];
   if([attribute isEqualToString:NSAccessibilityRoleDescriptionAttribute]) return [self accessibilityRoleDescription];
   if([attribute isEqualToString:NSAccessibilitySubroleAttribute]) return [self accessibilitySubrole];
   if([attribute isEqualToString:NSAccessibilityTitleAttribute]) return [self accessibilityTitle];
   if([attribute isEqualToString:NSAccessibilityValueAttribute]) return [self accessibilityValue];
   if([attribute isEqualToString:NSAccessibilityHelpAttribute]) return [self accessibilityHelp];
   if([attribute isEqualToString:NSAccessibilityDescriptionAttribute]) return [self accessibilityLabel];
   if([attribute isEqualToString:NSAccessibilityIdentifierAttribute]) return [self accessibilityIdentifier];
   if([attribute isEqualToString:NSAccessibilityParentAttribute]) return [self accessibilityParent];
   if([attribute isEqualToString:NSAccessibilityChildrenAttribute]) return [self accessibilityChildren];
   if([attribute isEqualToString:NSAccessibilityEnabledAttribute]) return [NSNumber numberWithBool:[self isAccessibilityEnabled]];
   if([attribute isEqualToString:NSAccessibilityFocusedAttribute]) return [NSNumber numberWithBool:[self isAccessibilityFocused]];
   if([attribute isEqualToString:NSAccessibilityPositionAttribute]) return [NSValue valueWithPoint:[self accessibilityFrame].origin];
   if([attribute isEqualToString:NSAccessibilitySizeAttribute]) return [NSValue valueWithSize:[self accessibilityFrame].size];

   if([self isKindOfClass:[NSApplication class]]){
    if([attribute isEqualToString:NSAccessibilityWindowsAttribute]) return visibleWindows();
    if([attribute isEqualToString:NSAccessibilityMainWindowAttribute]) return [NSApp mainWindow];
    if([attribute isEqualToString:NSAccessibilityFocusedWindowAttribute]) return [NSApp keyWindow];
    if([attribute isEqualToString:NSAccessibilityFocusedUIElementAttribute]) return [self accessibilityApplicationFocusedUIElement];
    if([attribute isEqualToString:NSAccessibilityFrontmostAttribute]) return [NSNumber numberWithBool:[NSApp isActive]];
    if([attribute isEqualToString:NSAccessibilityHiddenAttribute]) return [NSNumber numberWithBool:[NSApp isHidden]];
    if([attribute isEqualToString:NSAccessibilityMenuBarAttribute]) return [NSApp mainMenu];
   }
   if([self isKindOfClass:[NSWindow class]]){
    if([attribute isEqualToString:NSAccessibilityMainAttribute]) return [NSNumber numberWithBool:[(NSWindow *)self isMainWindow]];
    if([attribute isEqualToString:NSAccessibilityMinimizedAttribute]) return [NSNumber numberWithBool:[(NSWindow *)self isMiniaturized]];
   }
   if([attribute isEqualToString:NSAccessibilityWindowAttribute] || [attribute isEqualToString:NSAccessibilityTopLevelUIElementAttribute]){
    if([self isKindOfClass:[NSView class]]) return [(NSView *)self window];
    if([self isKindOfClass:[NSCell class]]) return [[(NSCell *)self controlView] window];
   }
   if(isText(self)){
    NSString *text=textOf(self);
    NSRange   selection=selectionOf(self);

    if([attribute isEqualToString:NSAccessibilityNumberOfCharactersAttribute]) return [NSNumber numberWithUnsignedInteger:[text length]];
    if([attribute isEqualToString:NSAccessibilitySelectedTextRangeAttribute]) return [NSValue valueWithRange:selection];
    if([attribute isEqualToString:NSAccessibilitySelectedTextAttribute])
     return (NSMaxRange(selection)<=[text length])?[text substringWithRange:selection]:@"";
   }
   if([self isKindOfClass:[NSSliderCell class]]){
    if([attribute isEqualToString:NSAccessibilityMinValueAttribute]) return [NSNumber numberWithDouble:[(NSSliderCell *)self minValue]];
    if([attribute isEqualToString:NSAccessibilityMaxValueAttribute]) return [NSNumber numberWithDouble:[(NSSliderCell *)self maxValue]];
   }
   return nil;
}

-(BOOL)accessibilityIsAttributeSettable:(NSString *)attribute {
   if([attribute isEqualToString:NSAccessibilityFocusedAttribute])
    return YES;
   if([attribute isEqualToString:NSAccessibilityValueAttribute]){
    if(isTextCell(self))
     return [(NSCell *)self isEditable] && [(NSCell *)self isEnabled];
    if(isTextView(self))
     return [(NSText *)self isEditable];
    if([self isKindOfClass:[NSSliderCell class]])
     return [(NSCell *)self isEnabled];
    return NO;
   }
   if([self isKindOfClass:[NSWindow class]])
    return [attribute isEqualToString:NSAccessibilityMainAttribute] || [attribute isEqualToString:NSAccessibilityPositionAttribute] ||
           [attribute isEqualToString:NSAccessibilitySizeAttribute] || [attribute isEqualToString:NSAccessibilityMinimizedAttribute];
   return NO;
}

-(void)accessibilitySetValue:(id)value forAttribute:(NSString *)attribute {
   if([attribute isEqualToString:NSAccessibilityFocusedAttribute]){
    id control=[self isKindOfClass:[NSCell class]]?[(NSCell *)self controlView]:self;

    if([value boolValue] && [self isKindOfClass:[NSWindow class]])
     [(NSWindow *)self makeKeyAndOrderFront:nil];
    else if([value boolValue] && [control isKindOfClass:[NSView class]] && [(NSView *)control window]!=nil)
     [[(NSView *)control window] makeFirstResponder:(NSView *)control];
    else
     [self setAccessibilityFocused:[value boolValue]];
    return;
   }
   if([attribute isEqualToString:NSAccessibilityValueAttribute] && [self accessibilityIsAttributeSettable:attribute]){
    if(isTextCell(self) && [value isKindOfClass:[NSString class]]){
     id control=[(NSCell *)self controlView];

     if([control isKindOfClass:[NSControl class]] && [(NSControl *)control cell]==self)
      [(NSControl *)control setStringValue:value];
     else
      [(NSCell *)self setStringValue:value];
    } else if(isTextView(self) && [value isKindOfClass:[NSString class]]){
     [(NSText *)self setString:value];
     NSAccessibilityPostNotification(self,NSAccessibilityValueChangedNotification);
    } else if([self isKindOfClass:[NSSliderCell class]] && [value respondsToSelector:@selector(doubleValue)])
     [(NSCell *)self setDoubleValue:[value doubleValue]];
    return;
   }
   if([self isKindOfClass:[NSWindow class]]){
    NSWindow *window=(NSWindow *)self;
    NSRect    frame=[window frame];

    if([attribute isEqualToString:NSAccessibilityMainAttribute] && [value boolValue])
     [window makeKeyAndOrderFront:nil];
    else if([attribute isEqualToString:NSAccessibilityPositionAttribute] && [value isKindOfClass:[NSValue class]])
     [window setFrameOrigin:[value pointValue]];
    else if([attribute isEqualToString:NSAccessibilitySizeAttribute] && [value isKindOfClass:[NSValue class]]){
     NSSize size=[value sizeValue];
     /* The top left corner stays. */
     [window setFrame:NSMakeRect(NSMinX(frame),NSMaxY(frame)-size.height,size.width,size.height) display:YES];
    } else if([attribute isEqualToString:NSAccessibilityMinimizedAttribute])
     [value boolValue]?[window miniaturize:nil]:[window deminiaturize:nil];
   }
}

-(NSArray *)accessibilityParameterizedAttributeNames {
   if(isText(self))
    return [NSArray arrayWithObjects:NSAccessibilityStringForRangeParameterizedAttribute,
       NSAccessibilityAttributedStringForRangeParameterizedAttribute,nil];
   return [NSArray array];
}

-accessibilityAttributeValue:(NSString *)attribute forParameter:(id)parameter {
   if(isText(self) && [parameter isKindOfClass:[NSValue class]] && strcmp([parameter objCType],@encode(NSRange))==0){
    NSString *text=textOf(self);
    NSRange   range=[parameter rangeValue];

    if(NSMaxRange(range)>[text length] || NSMaxRange(range)<range.location)
     return nil;
    if([attribute isEqualToString:NSAccessibilityStringForRangeParameterizedAttribute])
     return [text substringWithRange:range];
    if([attribute isEqualToString:NSAccessibilityAttributedStringForRangeParameterizedAttribute])
     return [[[NSAttributedString alloc] initWithString:[text substringWithRange:range]] autorelease];
   }
   return nil;
}

/* The standard classes' actions, and those an element does with the
   newer protocol's methods. */
-(NSArray *)accessibilityActionNames {
   NSMutableArray *names=[NSMutableArray array];
   size_t i;

   if([self isKindOfClass:[NSButtonCell class]] && [(NSCell *)self isEnabled])
    [names addObject:NSAccessibilityPressAction];
   if([self isKindOfClass:[NSWindow class]])
    [names addObject:NSAccessibilityRaiseAction];
   if([self isKindOfClass:[NSSliderCell class]] && [(NSCell *)self isEnabled])
    [names addObjectsFromArray:[NSArray arrayWithObjects:NSAccessibilityIncrementAction,NSAccessibilityDecrementAction,nil]];
   for(i=0;i<sizeof(actionMethods)/sizeof(actionMethods[0]);i++)
    if(methodForAction(self,*actionMethods[i].action)!=NULL && ![names containsObject:*actionMethods[i].action])
     [names addObject:*actionMethods[i].action];
   return names;
}

-(NSString *)accessibilityActionDescription:(NSString *)action {
   return [[self accessibilityActionNames] containsObject:action]?NSAccessibilityActionDescription(action):nil;
}

-(void)accessibilityPerformAction:(NSString *)action {
   SEL selector=methodForAction(self,action);

   if(selector!=NULL){
    ((BOOL (*)(id,SEL))objc_msgSend)(self,selector);
    return;
   }
   if([action isEqualToString:NSAccessibilityPressAction] && [self isKindOfClass:[NSButtonCell class]]){
    id control=[(NSCell *)self controlView];

    if([control isKindOfClass:[NSControl class]])
     [(NSControl *)control performClick:nil];
   } else if([action isEqualToString:NSAccessibilityRaiseAction] && [self isKindOfClass:[NSWindow class]])
    [(NSWindow *)self makeKeyAndOrderFront:nil];
   else if([self isKindOfClass:[NSSliderCell class]] &&
           ([action isEqualToString:NSAccessibilityIncrementAction] || [action isEqualToString:NSAccessibilityDecrementAction])){
    NSSliderCell *cell=(NSSliderCell *)self;
    double step=([cell maxValue]-[cell minValue])/20;
    double value=[cell doubleValue]+([action isEqualToString:NSAccessibilityIncrementAction]?step:-step);
    id control=[cell controlView];

    [cell setDoubleValue:MAX([cell minValue],MIN([cell maxValue],value))];
    if([control isKindOfClass:[NSControl class]])
     [(NSControl *)control sendAction:[cell action] to:[cell target]];
   }
}

/* Ignored when it is not an element (the older protocol's question). */
-(BOOL)accessibilityIsIgnored { return ![self isAccessibilityElement]; }

-(BOOL)accessibilityPerformPress {
   if(![[self accessibilityActionNames] containsObject:NSAccessibilityPressAction])
      return NO;
   [self accessibilityPerformAction:NSAccessibilityPressAction];
   return YES;
}
-accessibilityHitTest:(NSPoint)point { return self; }
-accessibilityFocusedUIElement {
   return [self isKindOfClass:[NSApplication class]]?[self accessibilityApplicationFocusedUIElement]:self;
}

-(NSUInteger)accessibilityIndexOfChild:(id)child {
   return [[self accessibilityChildren] indexOfObjectIdenticalTo:child];
}

-(NSUInteger)accessibilityArrayAttributeCount:(NSString *)attribute {
   id value=[self accessibilityAttributeValue:attribute];
   return [value isKindOfClass:[NSArray class]]?[value count]:0;
}

-(NSArray *)accessibilityArrayAttributeValues:(NSString *)attribute index:(NSUInteger)index maxCount:(NSUInteger)maxCount {
   id value=[self accessibilityAttributeValue:attribute];
   if(![value isKindOfClass:[NSArray class]] || index>=[value count])
    return [NSArray array];
   return [value subarrayWithRange:NSMakeRange(index,MIN(maxCount,[value count]-index))];
}

@end
