.PATH: ${.CURDIR}
.PATH: ${MAKEOBJDIR}

MK_WERROR = no
FRAMEWORK = AppKit
FMWK_VERSION = C
FMWK_COMPAT_VERSION = 45.0.0
SUBDIR = xkeyboard-config

SRCS = \
    CoreData_/NSPersistentDocument.m \
    CoreData_/_NSManagedProxy.m \
    NSAccessibility.m \
    NSAccessibilityServer.m \
    NSActionCell.m \
    NSAffineTransform.m \
    NSAlert.m \
    NSAlertPanel.m \
    NSAnimation/NSAnimation.m \
    NSAnimation/NSAnimationContext.m \
    NSAnimation/NSAnimator.m \
    NSAnimation/NSViewAnimation.m \
    NSApplication.m \
    NSApplicationScripting.m \
    NSServices.m \
    NSLayoutProfile.m \
    NSAttributedString.m \
    NSAttributedStringDocuments.m \
    NSBezierPath.m \
    NSBitmapImageRep.m \
    NSBox.m \
    NSBrowser.m \
    NSBrowserCell.m \
    NSButton.m \
    NSButtonCell.m \
    NSCIImageRep.m \
    NSCandidateListTouchBarItem.m \
    NSFilePromiseReceiver.m \
    NSFontCollection.m \
    NSTextContentManager.m \
    NSTextLayoutManager.m \
    NSTouch.m \
    NSCachedImageRep.m \
    NSCell.m \
    NSCellUndoManager.m \
    NSClipView.m \
    NSCollectionView/NSCollectionView.m \
    NSCollectionView/NSCollectionViewLayout.m \
    NSCollectionView/NSCollectionViewDataSource.m \
    NSCollectionView/NSCollectionViewItem.m \
    NSCollectionView/NSCollectionViewSelection.m \
    NSColor.subproj/NSColor.m \
    NSColor.subproj/NSColor_CGColor.m \
    NSColor.subproj/NSColor_catalog.m \
    NSColor.subproj/NSColor_dynamic.m \
    NSColor.subproj/NSSystemAccent.m \
    NSColorList.m \
    NSColorPanel.m \
    NSColorSampler.m \
    NSColorPicker.subproj/NSBrowserCellColorList.m \
    NSColorPicker.subproj/NSColorPicker.m \
    NSColorPicker.subproj/NSColorPickerColorList.m \
    NSColorPicker.subproj/NSColorPickerSliders.m \
    NSColorPicker.subproj/NSColorPickerWheel.m \
    NSColorPicker.subproj/NSColorPickerWheelView.m \
    NSColorSpace.m \
    NSColorWell.m \
    NSComboBox.m \
    NSComboBoxCell.m \
    NSComboBoxView.m \
    NSComboBoxWindow.m \
    NSControl.m \
    NSController/NSArrayController.m \
    NSController/NSController.m \
    NSController/NSControllerMarker.m \
    NSController/NSControllerSelectionProxy.m \
    NSController/NSDictionaryController.m \
    NSController/NSObjectController.m \
    NSController/NSObservationProxy.m \
    NSController/NSTreeController.m \
    NSController/NSUserDefaultsController.m \
    NSController/NSUserDefaultsControllerProxy.m \
    NSController/_NSControllerArray.m \
    NSCursor.m \
    NSCursorImage.m \
    NSCursorRect.m \
    NSCustomImageRep.m \
    NSDatePicker.m \
    NSDatePickerCell.m \
    NSDisplay.m \
    NSDockTile.m \
    NSDocument.m \
    NSDocumentController.m \
    NSDraggingManager.m \
    NSDrawer.subproj/NSDrawer.m \
    NSDrawer.subproj/NSDrawerWindow.m \
    NSEPSImageRep.m \
    NSEvent.subproj/NSEvent.m \
    NSEvent.subproj/NSEvent_CoreGraphics.m \
    NSEvent.subproj/NSEvent_keyboard.m \
    NSEvent.subproj/NSEvent_mouse.m \
    NSEvent.subproj/NSEvent_other.m \
    NSEvent.subproj/NSEvent_periodic.m \
    NSFileWrapper.m \
    NSFont.m \
    NSFontDescriptor.m \
    NSFontFamily.m \
    NSFontManager.m \
    NSFontMetric.m \
    NSFontPanel.m \
    NSFontTypeface.m \
    NSForm.m \
    NSFormCell.m \
    NSGlyphGenerator.m \
    NSGlyphInfo.m \
    NSGradient.m \
    NSGraphics.m \
    NSFocusRingStyle.m \
    NSGraphicsContext.m \
    NSHelpManager.m \
    NSAssetCatalog.m \
    NSImage.m \
    NSImageStandardImages.m \
    NSSystemThemes.m \
    NSImageCell.m \
    NSImageRep.m \
    NSImageView.m \
    NSInterfacePart/NSGraphicsStyle.m \
    NSInterfacePart/NSInterfaceGraphics.m \
    NSInterfacePart/NSInterfacePart.m \
    NSInterfacePart/NSInterfacePartAttributedString.m \
    NSInterfacePart/NSInterfacePartDisabledAttributedString.m \
    NSInterfaceStyle.m \
    NSKeyValueBinding/NSBinder.m \
    NSKeyValueBinding/NSCachingBinder.m \
    NSKeyValueBinding/NSKVOBinder.m \
    NSKeyValueBinding/NSMultipleValueBinder.m \
    NSKeyValueBinding/NSObject+BindingSupport.m \
    NSKeyValueBinding/NSTextBinder.m \
    NSKeyValueBinding/NSTextFieldBinder.m \
    NSKeyValueBinding/NSActionBinder.m \
    NSKeyboardBinding/NSKeyboardBinding.m \
    NSKeyboardBinding/NSKeyboardBindingManager.m \
    NSLevelIndicator.m \
    NSLevelIndicatorCell.m \
    NSMatrix.m \
    NSMeasurementUnit.m \
    NSMenu.subproj/NSMenu.m \
    NSMenu.subproj/NSMenuItem.m \
    NSMenu.subproj/NSMenuBarView.m \
    NSMenu.subproj/NSMenuView.m \
    NSMenu.subproj/NSMenuWindow.m \
    NSMenu.subproj/NSMenuBarWindow.m \
    NSModalSessionX.m \
    NSMutableAttributedString.m \
    NSMutableParagraphStyle.m \
    NSOpenGL/NSOpenGLContext.m \
    NSOpenGL/NSOpenGLLayer.m \
    NSOpenGL/NSOpenGLPixelBuffer.m \
    NSOpenGL/NSOpenGLPixelFormat.m \
    NSOpenGL/NSOpenGLView.m \
    NSOpenPanel.m \
    NSOpenPanelBrowser.m \
    NSOutlineView.m \
    NSPDFImageRep.m \
    NSLayout/NSLayoutAnchor.m \
    NSLayout/NSLayoutConstraint.m \
    NSLayout/NSLayoutEngine.m \
    NSLayout/NSLayoutSolver.mm \
    NSLayout/NSLayoutGuide.m \
    NSLayout/NSLayoutVisualFormat.m \
    NSLayout/NSStackView.m \
    NSLayout/NSViewLayout.m \
    NSPageLayout.m \
    NSPanel.m \
    NSPopover.m \
    NSSwitch.m \
    NSParagraphStyle.m \
    NSPasteboard.m \
    PasteboardUser.c \
    PasteboardProviderUser.c \
    PasteboardProviderServer.c \
    NSPathCell.m \
    NSPathComponentCell.m \
    NSPathControl.m \
    NSPoofAnimation.m \
    NSPopUpButton.m \
    NSMenuItemCell.m \
    NSPopUpButtonCell.m \
    NSPredicateEditor.m \
    NSPredicateEditorRowTemplate.m \
    NSPrintInfo.m \
    NSPrintOperation.m \
    NSPrintPanel.m \
    NSPrintProgressPanelController.m \
    NSPrinter.m \
    NSProgressIndicator.m \
    NSResponder.m \
    NSRuleEditor.m \
    NSRuleEditorButtonCell.m \
    NSRuleEditorViewSliceRow.m \
    NSRulerMarker.m \
    NSRulerView.m \
    NSSavePanel.m \
    NSScreen.m \
    NSDisplayLink.m \
    NSScrollView.m \
    NSScroller.m \
    NSSearchField.m \
    NSSearchFieldCell.m \
    NSSecureTextField.m \
    NSSecureTextFieldCell.m \
    NSSegmentedControl/NSSegmentItem.m \
    NSSegmentedControl/NSSegmentedCell.m \
    NSSegmentedControl/NSSegmentedControl.m \
    NSShadow.m \
    NSSheetContext.m \
    NSSlider.m \
    NSSliderCell.m \
    NSSound.m \
    NSSpeechSynthesizer.m \
    NSSpellChecker.m \
    NSSpellCheckerTagData.m \
    NSSpellingViewController.m \
    NSSubstitutionsPanelController.m \
    NSSplitView.m \
    NSStatusBar.m \
    NSStatusItem.m \
    NSStepper.m \
    NSStepperCell.m \
    NSStringDrawer.m \
    NSStringDrawing.m \
    NSAboutPanel.m \
    NSHTMLReader.m \
    NSHelpViewer.m \
    NSDocumentVersionsPanel.m \
    NSTabView.m \
    NSTabViewItem.m \
    NSTableColumn.m \
    NSTableCornerView.m \
    NSTableHeaderCell.m \
    NSTableHeaderView.m \
    NSTableView.m \
    NSTableCellView.m \
    NSTableRowView.m \
    NSText.m \
    NSTextAttachment.m \
    NSTextAttachmentCell.m \
    NSTextField.m \
    NSTextContent.m \
    NSTextFieldCell.m \
    NSTextList.m \
    NSTextTable/NSTextBlock.m \
    NSTextTable/NSTextTable.m \
    NSTextTable/NSTextTableBlock.m \
    NSTextView.subproj/NSBidiHelper.m \
    NSTextView.subproj/NSFindPanel.m \
    NSTextView.subproj/NSLayoutManager.m \
    NSTextView.subproj/NSLayoutManager+TextBlocks.m \
    NSTextView.subproj/NSRangeArray.m \
    NSTextView.subproj/NSRulerMarker+NSTextExtensions.m \
    NSTextView.subproj/NSSecureLayoutManager.m \
    NSTextView.subproj/NSSecureTextView.m \
    NSTextView.subproj/NSTextContainer.m \
    NSTextView.subproj/NSTextStorage.m \
    NSTextView.subproj/NSTextStorage_concrete.m \
    NSTextView.subproj/NSTextTab.m \
    NSTextView.subproj/NSTextView.m \
    NSTextView.subproj/NSTextViewSharedData.m \
    NSTextView.subproj/NSTypesetter.m \
    NSTextView.subproj/NSTypesetter_concrete.m \
    NSTextView.subproj/NSTypesetterTextBlocks.m \
    NSTextView.subproj/NSUndoTextOperation.m \
    NSThemeFrame.m \
    NSTokenAttachmentCell.m \
    NSTokenField.m \
    NSTokenFieldCell.m \
    NSToolTipWindow.m \
    NSToolbar.subproj/NSToolbar.m \
    NSToolbar.subproj/NSToolbarCustomizationPalette.m \
    NSToolbar.subproj/NSToolbarCustomizationView.m \
    NSToolbar.subproj/NSToolbarItem.m \
    NSToolbar.subproj/NSToolbarItemGroup.m \
    NSToolbar.subproj/NSMenuToolbarItem.m \
    NSToolbar.subproj/NSToolbarItemView.m \
    NSToolbar.subproj/NSToolbarView.m \
    NSTrackingArea.m \
    NSTreeNode.m \
    NSView.m \
    NSViewBackingLayer.m \
    NSViewController.m \
    NSTouchBar.m \
    NSGestureRecognizer.m \
    NSPressureConfiguration.m \
    NSSharingService.m \
    NSHapticFeedback.m \
    NSAccessibilityCustomAction.m \
    NSPasteboardSupport.m \
    NSScrubberItemView.m \
    NSScrubberLayout.m \
    NSScrubber.m \
    NSAccessibilityElement.m \
    NSSearchToolbarItem.m \
    NSColorPickerTouchBarItem.m \
    NSSliderTouchBarItem.m \
    NSPrivateClasses.m \
    NSFilePromiseProvider.m \
    NSTableViewRowAction.m \
    NSTextInputContext.m \
    NSTitlebarAccessoryViewController.m \
    NSGridView.m \
    NSDraggingItem.m \
    NSPasteboardItem.m \
    NSAppearance.m \
    NSVisualEffectView.m \
    NSGlassEffectView.m \
    NSMenuItemBadge.m \
    NSImageSymbolConfiguration.m \
    NSPreviewRepresentingActivityItem.m \
    NSSplitViewController.m \
    NSTabViewController.m \
    NSPageController.m \
    NSWindow-Drag.m \
    NSWindow.m \
    RTF.subproj/NSRichTextReader.m \
    RTF.subproj/NSRichTextWriter.m \
    NSWindowAnimationContext.m \
    NSWindowController.m \
    NSWindowTabGroup.m \
    NSWindowRestoration.m \
    NSCharacterPalette.m \
    NSWindowScripting.m \
    NSWorkspace.m \
    NSRunningApplication.m \
    _NSRuleEditorViewSliceHolder.m \
    nib.subproj/NSButtonImageSource.m \
    nib.subproj/NSClassSwapper.m \
    nib.subproj/NSCustomObject.m \
    nib.subproj/NSCustomResource.m \
    nib.subproj/NSCustomView.m \
    nib.subproj/NSIBObjectData.m \
    nib.subproj/NSNib.m \
    nib.subproj/NSNibArchiveUnarchiver.m \
    nib.subproj/NSNibAXRelationshipConnector.m \
    nib.subproj/NSNibBindingConnector.m \
    nib.subproj/NSNibConnector.m \
    nib.subproj/NSNibControlConnector.m \
    nib.subproj/NSIBUserDefinedRuntimeAttributesConnector.m \
    nib.subproj/NSNibHelpConnector.m \
    nib.subproj/NSNibLoading.m \
    nib.subproj/NSNibOutletConnector.m \
    nib.subproj/NSWindowTemplate.m \
    O2Font_FT.m \
    KTFont_FT.m \
    O2Context_builtin_FT.m


HEADERS = \
    AppKit.h \
    AppKitExport.h \
    CoreData_/NSPersistentDocument.h \
    CoreData_/_NSManagedProxy.h \
    ../CoreText/KTFont.h \
    NSAccessibility.h \
    NSAccessibilityProtocols.h \
    NSActionCell.h \
    NSAffineTransform.h \
    NSAlert.h \
    NSAlertPanel.h \
    NSAnimation/NSAnimation.h \
    NSAnimation/NSAnimationContext.h \
    NSAnimation/NSViewAnimation.h \
    NSApplication.h \
    NSAttributedString.h \
    NSBezierPath.h \
    NSBitmapImageRep-Private.h \
    NSBitmapImageRep.h \
    NSBox.h \
    NSBrowser.h \
    NSBrowserCell.h \
    NSButton.h \
    NSButtonCell.h \
    NSCIImageRep.h \
    NSCandidateListTouchBarItem.h \
    NSFilePromiseReceiver.h \
    NSFontCollection.h \
    NSTextContentManager.h \
    NSTextLayoutManager.h \
    NSTouch.h \
    NSCachedImageRep.h \
    NSCell.h \
    NSCellUndoManager.h \
    NSClipView.h \
    NSCollectionView/NSCollectionView.h \
    NSCollectionView/NSCollectionViewLayout.h \
    NSCollectionView/NSCollectionViewItem.h \
    NSColor.subproj/NSColor.h \
    NSColor.subproj/NSColor_CGColor.h \
    NSColor.subproj/NSColor_catalog.h \
    NSColor.subproj/conversions.h \
    NSColorList.h \
    NSColorPanel.h \
    NSColorSampler.h \
    NSColorPicker.subproj/NSBrowserCellColorList.h \
    NSColorPicker.subproj/NSColorPicker.h \
    NSColorPicker.subproj/NSColorPickerColorList.h \
    NSColorPicker.subproj/NSColorPickerSliders.h \
    NSColorPicker.subproj/NSColorPickerWheel.h \
    NSColorPicker.subproj/NSColorPickerWheelView.h \
    NSColorSpace.h \
    NSColorWell.h \
    NSComboBox.h \
    NSComboBoxCell.h \
    NSComboBoxView.h \
    NSComboBoxWindow.h \
    NSControl.h \
    NSController/NSArrayController.h \
    NSController/NSController.h \
    NSController/NSControllerMarker.h \
    NSController/NSControllerSelectionProxy.h \
    NSController/NSDictionaryController.h \
    NSController/NSObjectController.h \
    NSController/NSObservationProxy.h \
    NSController/NSTreeController.h \
    NSController/NSUserDefaultsController.h \
    NSUserInterfaceLayout.h \
    NSController/NSUserDefaultsControllerProxy.h \
    NSController/_NSControllerArray.h \
    NSCursor.h \
    NSCursorRect.h \
    NSCustomImageRep.h \
    NSDatePicker.h \
    NSDatePickerCell.h \
    NSDisplay.h \
    NSDockTile.h \
    NSDocument.h \
    NSDocumentController.h \
    NSDragging.h \
    NSDraggingManager.h \
    NSDrawer.subproj/NSDrawer.h \
    NSDrawer.subproj/NSDrawerWindow.h \
    NSEPSImageRep.h \
    NSErrors.h \
    NSEvent.subproj/NSEvent.h \
    NSEvent.subproj/NSEvent_CoreGraphics.h \
    NSEvent.subproj/NSEvent_keyboard.h \
    NSEvent.subproj/NSEvent_mouse.h \
    NSEvent.subproj/NSEvent_other.h \
    NSEvent.subproj/NSEvent_periodic.h \
    NSFileWrapper.h \
    NSFont.h \
    NSFontDescriptor.h \
    NSFontFamily.h \
    NSFontManager.h \
    NSFontMetric.h \
    NSFontPanel.h \
    NSFontTypeface.h \
    NSForm.h \
    NSFormCell.h \
    NSGlyphGenerator.h \
    NSGlyphInfo.h \
    NSGradient.h \
    NSGraphics.h \
    NSGraphicsContext.h \
    NSGraphicsContextFunctions.h \
    NSHelpManager.h \
    NSImage.h \
    NSImageCell.h \
    NSImageRep.h \
    NSImageView.h \
    NSInterfacePart/NSGraphicsStyle.h \
    NSInterfacePart/NSInterfaceGraphics.h \
    NSInterfacePart/NSInterfacePart.h \
    NSInterfacePart/NSInterfacePartAttributedString.h \
    NSInterfacePart/NSInterfacePartDisabledAttributedString.h \
    NSInterfaceStyle.h \
    NSKeyValueBinding/NSBinder.h \
    NSKeyValueBinding/NSCachingBinder.h \
    NSKeyValueBinding/NSKVOBinder.h \
    NSKeyValueBinding/NSMultipleValueBinder.h \
    NSKeyValueBinding/NSObject+BindingSupport.h \
    NSKeyValueBinding.h \
    NSKeyValueBinding/NSTextBinder.h \
    NSKeyValueBinding/NSTextFieldBinder.h \
    NSKeyboardBinding/NSKeyboardBinding.h \
    NSKeyboardBinding/NSKeyboardBindingManager.h \
    NSLevelIndicator.h \
    NSMatrix.h \
    NSLevelIndicatorCell.h \
    NSMeasurementUnit.h \
    NSMenu.subproj/NSMenu.h \
    NSMenu.subproj/NSMenuItem.h \
    NSModalSessionX.h \
    NSMutableAttributedString.h \
    NSMutableParagraphStyle.h \
    NSOpenGL/NSOpenGL.h \
    NSOpenGL/NSOpenGLContext.h \
    NSOpenGL/NSOpenGLLayer.h \
    NSOpenGL/NSOpenGLPixelBuffer.h \
    NSOpenGL/NSOpenGLPixelFormat.h \
    NSOpenGL/NSOpenGLView.h \
    NSOpenPanel.h \
    NSOutlineView.h \
    NSPDFImageRep.h \
    NSLayoutAnchor.h \
    NSLayoutConstraint.h \
    NSLayoutGuide.h \
    NSPageLayout.h \
    NSPanel.h \
    NSParagraphStyle.h \
    NSPasteboard.h \
    NSPathCell.h \
    NSPathComponentCell.h \
    NSPathControl.h \
    NSPopover.h \
    NSSwitch.h \
    NSPoofAnimation.h \
    NSPopUpButton.h \
    NSMenuItemCell.h \
    NSPopUpButtonCell.h \
    NSPredicateEditor.h \
    NSPredicateEditorRowTemplate.h \
    NSPrinter.h \
    NSPrintInfo.h \
    NSPrintOperation.h \
    NSPrintPanel.h \
    NSPrintProgressPanelController.h \
    NSProgressIndicator.h \
    ../Foundation/Headers/Foundation/NSRaise.h \
    NSResponder.h \
    NSRuleEditor.h \
    NSRuleEditorButtonCell.h \
    NSRuleEditorViewSliceRow.h \
    NSRulerMarker.h \
    NSRulerView.h \
    NSSavePanel.h \
    NSScreen.h \
    NSScrollView.h \
    NSScroller.h \
    NSSearchField.h \
    NSSearchFieldCell.h \
    NSSecureTextField.h \
    NSSecureTextFieldCell.h \
    NSSegmentedControl/NSSegmentItem.h \
    NSSegmentedControl/NSSegmentedCell.h \
    NSSegmentedControl/NSSegmentedControl.h \
    NSShadow.h \
    NSSheetContext.h \
    NSSlider.h \
    NSSliderCell.h \
    NSSound.h \
    NSSpeechSynthesizer.h \
    NSSpellChecker.h \
    NSSpellCheckerTagData.h \
    NSSpellProtocol.h \
    NSSpellingViewController.h \
    NSSplitView.h \
    NSStackView.h \
    NSStatusBar.h \
    NSStatusItem.h \
    NSStatusBarButton.h \
    NSStepper.h \
    NSStepperCell.h \
    NSStringDrawer.h \
    NSStringDrawing.h \
    NSTabView.h \
    NSTabViewItem.h \
    NSTableColumn.h \
    NSTableCornerView.h \
    NSTableHeaderCell.h \
    NSTableHeaderView.h \
    NSTableView.h \
    NSTableCellView.h \
    NSTableRowView.h \
    NSText.h \
    NSTextAttachment.h \
    NSTextAttachmentCell.h \
    NSTextField.h \
    NSTextContent.h \
    NSTextFieldCell.h \
    NSTextList.h \
    NSTextTable/NSTextBlock.h \
    NSTextTable/NSTextTable.h \
    NSTextTable/NSTextTableBlock.h \
    NSTextView.subproj/NSBidiHelper.h \
    NSTextView.subproj/NSLayoutManager.h \
    NSTextView.subproj/NSRangeArray.h \
    NSTextView.subproj/NSRulerMarker+NSTextExtensions.h \
    NSTextView.subproj/NSSecureLayoutManager.h \
    NSTextView.subproj/NSSecureTextView.h \
    NSTextView.subproj/NSTextContainer.h \
    NSTextView.subproj/NSTextInput.h \
    NSTextView.subproj/NSTextStorage.h \
    NSTextView.subproj/NSTextStorage_concrete.h \
    NSTextView.subproj/NSTextTab.h \
    NSTextView.subproj/NSTextView.h \
    NSTextView.subproj/NSTextViewSharedData.h \
    NSTextView.subproj/NSTypesetter.h \
    NSTextView.subproj/NSTypesetter_concrete.h \
    NSTextView.subproj/NSUndoTextOperation.h \
    NSThemeFrame.h \
    NSTokenAttachmentCell.h \
    NSTokenField.h \
    NSTokenFieldCell.h \
    NSToolTipWindow.h \
    NSToolbar.subproj/NSToolbar.h \
    NSToolbar.subproj/NSToolbarCustomizationPalette.h \
    NSToolbar.subproj/NSToolbarCustomizationView.h \
    NSToolbar.subproj/NSToolbarItem.h \
    NSToolbar.subproj/NSToolbarItemGroup.h \
    NSToolbar.subproj/NSMenuToolbarItem.h \
    NSToolbar.subproj/NSToolbarItemView.h \
    NSToolbar.subproj/NSToolbarView.h \
    NSTrackingArea.h \
    NSTreeNode.h \
    NSUserInterfaceValidation.h \
    NSView.h \
    NSViewBackingLayer.h \
    NSViewController.h \
    NSTouchBar.h \
    NSGestureRecognizer.h \
    NSPressureConfiguration.h \
    NSClickGestureRecognizer.h \
    NSPressGestureRecognizer.h \
    NSPanGestureRecognizer.h \
    NSMagnificationGestureRecognizer.h \
    NSRotationGestureRecognizer.h \
    NSSharingService.h \
    NSHapticFeedback.h \
    NSAccessibilityCustomAction.h \
    NSScrubberItemView.h \
    NSScrubberLayout.h \
    NSScrubber.h \
    NSAccessibilityElement.h \
    NSSearchToolbarItem.h \
    NSColorPickerTouchBarItem.h \
    NSSliderTouchBarItem.h \
    NSFilePromiseProvider.h \
    NSTableViewRowAction.h \
    NSTextInputContext.h \
    NSTitlebarAccessoryViewController.h \
    NSGridView.h \
    NSDraggingItem.h \
    NSPasteboardItem.h \
    NSAppearance.h \
    NSVisualEffectView.h \
    NSGlassEffectView.h \
    NSMenuItemBadge.h \
    NSImageSymbolConfiguration.h \
    NSPreviewRepresentingActivityItem.h \
    NSSplitViewController.h \
    NSTabViewController.h \
    NSPageController.h \
    NSWindow-Drag.h \
    NSLayoutProfile.h \
    NSWindow-Private.h \
    NSWindow.h \
    NSWindowAnimationContext.h \
    RTF.subproj/NSRichTextReader.h \
    RTF.subproj/NSRichTextWriter.h \
    NSWindowController.h \
    NSWindowTab.h \
    NSWindowTabGroup.h \
    NSWindowRestoration.h \
    NSWindowScripting.h \
    NSWorkspace.h \
    NSRunningApplication.h \
    _NSRuleEditorViewSliceHolder.h \
    nib.subproj/NSButtonImageSource.h \
    nib.subproj/NSClassSwapper.h \
    nib.subproj/NSCustomObject.h \
    nib.subproj/NSCustomResource.h \
    nib.subproj/NSCustomView.h \
    nib.subproj/NSIBObjectData.h \
    nib.subproj/NSNib.h \
    nib.subproj/NSNibAXRelationshipConnector.h \
    nib.subproj/NSNibBindingConnector.h \
    nib.subproj/NSNibConnector.h \
    nib.subproj/NSNibControlConnector.h \
    nib.subproj/NSNibHelpConnector.h \
    nib.subproj/NSNibLoading.h \
    nib.subproj/NSNibOutletConnector.h \
    nib.subproj/NSWindowTemplate.h \
    KTFont_FT.h \
    O2Context_builtin_FT.h \
    O2Font_FT.h

RESOURCES_DIRS = en.lproj de.lproj fr.lproj es.lproj Symbols
RESOURCES_FILES = Info.plist \
	NSColor.subproj/AtlasAppearance.plist \
	NSMenu.subproj/NSMenuArrow.tiff \
	../../Logo_Assets/Minkar/MenuBar/MinkarMenu-Black-18.png \
	../../Logo_Assets/Minkar/MenuBar/MinkarMenu-Black-36.png \
	../../Logo_Assets/Minkar/MenuBar/MinkarMenu-White-18.png \
	../../Logo_Assets/Minkar/MenuBar/MinkarMenu-White-36.png \
	NSMenu.subproj/NSMenuViewDoubleRightArrow.tiff \
	NSMenu.subproj/NSMenuViewDoubleRightArrowGray.tiff \
	NSColorPicker.subproj/NSColorPickerColorList.tiff \
	NSColorPicker.subproj/NSColorWheel.png \
	NSColorPicker.subproj/NSColorPickerWheelIcon.png \
	NSColorPicker.subproj/NSColorPickerSlidersGray.tiff \
	NSColorPicker.subproj/NSColorPickerSlidersRGB.tiff \
	NSColorPicker.subproj/NSColorPickerSlidersIcon.png \
	NSColorPicker.subproj/NSColorPickerSlidersHSB.tiff \
	NSColorPicker.subproj/NSColorPickerListIcon.png \
	NSColorPicker.subproj/NSColorPickerSlidersCMYK.tiff \
	NSButtonCell_disclosure_selected.tif \
	NSButtonCell_disclosure_normal.tif \
	NSButtonCell_disclosure_highlighted.tif \
	NSApplicationIcon.tiff \
	NSPoof.png \
	NSAlertPanelExclamation.tiff \
	NSBrowserCellArrow.tiff \
	NSComboBoxCellDown.tiff \
	NSHighlightedBrowserCellArrow.tiff \
	NSHighlightedRadioButton.tiff \
	NSHighlightedSwitch.tiff \
	NSPopUpButtonCellPopUp.tiff \
	NSPopUpButtonCellPullDown.tiff \
	NSRadioButton.tiff \
	NSRulerMarkerTab.tiff \
	NSSplitViewHDimple.tiff \
	NSSplitViewVDimple.tiff \
	NSSwitch.tiff \
	NSKeyboardBinding/StandardKeyBindings.keyBindings

# Optimised (approved 2026-11-11): AppKit was built without any -O.
CFLAGS = -O2 --sysroot=${MINKAR_SDKROOT} -mmacos-version-min=${MACOS_VERSION_MIN} \
    -F${.OBJDIR} -I${.CURDIR:H} -I${.CURDIR}/Headers -I${.CURDIR:H}/Foundation/Headers \
    -I${.CURDIR:H}/Foundation/platform_posix \
    -I${.CURDIR} -I${.OBJDIR} -I${.CURDIR}/Pasteboard -I${ROOT_SOURCE_DIR}/CoreServices \
	-I${ROOT_SOURCE_DIR}/Frameworks/Onyx2D/freetype/include \
	-I${ROOT_SOURCE_DIR}/Frameworks/CoreText/fontconfig/include \
	-I${ROOT_SOURCE_DIR}/Frameworks/CoreText/fontconfig/fontconfig \
	-D_BuildingFramework -D_APPKIT_INTERNAL -DFREETYPE_PRESENT -pthread \
	-F${MINKAR_SDKROOT}/System/Library/PrivateFrameworks \
	-F${MINKAR_SDKROOT}/System/Library/Frameworks/CoreServices.framework/Frameworks \
	-I${KIWI_DIR}

# The accessibility server speaks ApplicationServices' private messages (AXWire.h).
CFLAGS.NSAccessibilityServer.m = -I${ROOT_SOURCE_DIR}/Frameworks/ApplicationServices
CFLAGS.NSGestureRecognizer.m = -fobjc-arc
CFLAGS.NSPressureConfiguration.m = -fobjc-arc
# ICU's line breaking, by its plain names as libicucore exports them.
CFLAGS.NSTypesetter_concrete.m = -DU_DISABLE_RENAMING=1 \
	-I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common
CFLAGS.NSCharacterPalette.m = -I${ROOT_SOURCE_DIR}/Libraries/ICU/source/common

LDFLAGS = -lc++ -pthread -lcups -framework ApplicationServices -framework Foundation -framework CoreFoundation \
    -framework CoreGraphics -framework CoreText -framework CoreData \
    -framework QuartzCore -framework OpenGL -framework Onyx2D \
	-F${MINKAR_SDKROOT}/System/Library/PrivateFrameworks -framework SkyLight \
	-framework CoreServices -framework DiskArbitration -framework IOSurface -framework AudioToolbox \
	-lobjc -lSystem -lcompression -lz -licucore \
	-Wl,-reexport_library,${.CURDIR}/libswiftAppKit.tbd

DIRS = \
	NSLayout \
	NSMenu.subproj \
	NSColorPicker.subproj \
	WindowServer.backend \
	NSKeyboardBinding \
	CoreData_ \
	NSOpenGL \
	NSTextView.subproj \
	NSAnimation \
	en.lproj \
	de.lproj \
	fr.lproj \
	es.lproj \
	NSTextTable \
	NSToolbar.subproj \
	NSKeyValueBinding \
	NSInterfacePart \
	NSSegmentedControl \
	NSCollectionView \
	nib.subproj \
	RTF.subproj \
	NSController \
	NSColor.subproj \
	NSDrawer.subproj \
	UNIDATA \
	NSEvent.subproj

# kiwi (MANIFEST.kiwi), the constraint solver's headers, fetched at a
# pinned version and checked.
FETCH =		sh ${ROOT_SOURCE_DIR}/BSD/lib/libdrm/fetch.sh
CACHE ?=	${ROOT_BINARY_DIR:U${.OBJDIR}}/src-cache
KIWI_DIR =	${.OBJDIR}/kiwi
${KIWI_DIR}/kiwi/kiwi.h: ${.CURDIR}/MANIFEST.kiwi
	dir=$$(${FETCH} ${.CURDIR}/MANIFEST.kiwi ${CACHE}) && \
	rm -rf ${KIWI_DIR} && cp -a $$dir ${KIWI_DIR} && touch ${.TARGET}
NSLayout/NSLayoutSolver.o: ${KIWI_DIR}/kiwi/kiwi.h

# The pasteboard server's interface, its client side (NSPasteboard).
CLEANFILES += PasteboardUser.c Pasteboard.h
PasteboardUser.c Pasteboard.h: ${.CURDIR}/Pasteboard/Pasteboard.defs
	${MIG} -cc ${CC} -novouchers -mmacos-version-min=${MACOS_VERSION_MIN} \
	    -isysroot ${MINKAR_SDKROOT} -I${.CURDIR}/Pasteboard \
	    -user PasteboardUser.c -header Pasteboard.h \
	    -server /dev/null -sheader /dev/null ${.ALLSRC}

# A process's pasteboard provider (types it promised): its client and its
# server, both in NSPasteboard.
CLEANFILES += PasteboardProviderUser.c PasteboardProvider.h \
	PasteboardProviderServer.c PasteboardProviderServer.h
PasteboardProviderUser.c PasteboardProvider.h PasteboardProviderServer.c PasteboardProviderServer.h: \
    ${.CURDIR}/Pasteboard/PasteboardProvider.defs
	${MIG} -cc ${CC} -novouchers -mmacos-version-min=${MACOS_VERSION_MIN} \
	    -isysroot ${MINKAR_SDKROOT} -I${.CURDIR}/Pasteboard \
	    -user PasteboardProviderUser.c -header PasteboardProvider.h \
	    -server PasteboardProviderServer.c -sheader PasteboardProviderServer.h ${.ALLSRC}

NSPasteboard.o: Pasteboard.h PasteboardProvider.h PasteboardProviderServer.h

make-obj-dirs: .PHONY
	echo ${FRAMEWORK} ${TARGET} in ${.OBJDIR}
.for subdir in ${DIRS}
	mkdir -pv ${.OBJDIR}/${subdir}
.endfor

fmwkclean:
	rm -rf ${.CURDIR}/Headers

clean-deps:
	rm -f .depend.*


fmwk-install-hook:
.for lproj in en.lproj fr.lproj de.lproj
	rsync -rlc ${.CURDIR}/NSColorPicker.subproj/${lproj}/NSColorPickerWheel.nib \
		${.CURDIR}/NSColorPicker.subproj/${lproj}/NSColorPickerSliders.nib \
		${.CURDIR}/NSColorPicker.subproj/${lproj}/NSColorPickerColorList.nib \
		${RESOURCES_DIR}/${lproj}/
.endfor
.for dir in ${MINKAR_SDKROOT}/System/Library/Frameworks/ ${SYSROOT_DIR}/System/Library/Frameworks/
	mkdir -p ${dir}
	rsync -rlc ${.OBJDIR}/${FRAMEWORK}.framework ${dir}
.endfor
	if [ ! -e ${MINKAR_SDKROOT}/usr/lib/swift/libswiftAppKit.dylib ]; then \
		mkdir -p ${MINKAR_SDKROOT}/usr/lib/swift && \
		install -C -m 0644 ${.CURDIR}/libswiftAppKit.tbd ${MINKAR_SDKROOT}/usr/lib/swift/; \
	fi

.include <minkar.framework.mk>

clean: fmwkclean
post-resources: _install-hook
clean: clean-deps
