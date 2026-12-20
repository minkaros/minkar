/*
 * SPDX-License-Identifier: BSD-2-Clause
 * Copyright (c) 2026 The Minkar contributors
 * Part of Minkar.
 *
 * NSPageController (API 19, 10.8), after AppKit's documentation of the
 * class, written from the session's knowledge of that page, without
 * network access to fetch it; to be checked by the audit. It goes through
 * its arranged objects one page at a time. With a delegate that names a
 * view controller for each object (book mode), it shows that view
 * controller's view in its own; without one (history mode), its own view
 * stays and the delegate is told which object is shown. Minkar's pages
 * change at once: the transition styles do not animate yet, and no swipe
 * starts a live transition.
 */

#import <AppKit/NSViewController.h>

@class NSPageController;

NS_ASSUME_NONNULL_BEGIN

/* The documentation names the styles in this order, not their values;
   these are that order. MINKAR-INTERFACE-UNSOURCED */
typedef NS_ENUM(NSInteger, NSPageControllerTransitionStyle) {
    NSPageControllerTransitionStyleStackHistory = 0,
    NSPageControllerTransitionStyleStackBook = 1,
    NSPageControllerTransitionStyleHorizontalStrip = 2,
};

typedef NSString *NSPageControllerObjectIdentifier NS_SWIFT_NAME(NSPageController.ObjectIdentifier);

@protocol NSPageControllerDelegate <NSObject>
@optional
- (NSPageControllerObjectIdentifier)pageController:(NSPageController *)pageController identifierForObject:(id)object;
- (NSViewController *)pageController:(NSPageController *)pageController viewControllerForIdentifier:(NSPageControllerObjectIdentifier)identifier;
- (NSRect)pageController:(NSPageController *)pageController frameForObject:(nullable id)object;
- (void)pageController:(NSPageController *)pageController prepareViewController:(NSViewController *)viewController withObject:(nullable id)object;
- (void)pageController:(NSPageController *)pageController didTransitionToObject:(id)object;
- (void)pageControllerWillStartLiveTransition:(NSPageController *)pageController;
- (void)pageControllerDidEndLiveTransition:(NSPageController *)pageController;
@end

API_AVAILABLE(macos(10.8))
@interface NSPageController : NSViewController

@property (nullable, assign) IBOutlet id<NSPageControllerDelegate> delegate;
@property (nullable, readonly, strong) NSViewController *selectedViewController;
@property NSPageControllerTransitionStyle transitionStyle;
@property (copy) NSArray *arrangedObjects;
@property NSInteger selectedIndex;

- (void)navigateForwardToObject:(id)object;
- (void)completeTransition;
- (IBAction)navigateBack:(nullable id)sender;
- (IBAction)navigateForward:(nullable id)sender;
- (IBAction)takeSelectedIndexFrom:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
