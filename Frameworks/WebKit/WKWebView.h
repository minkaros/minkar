// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// Web views with the API's classes, on WPE WebKit: WebKit's own processes
// load and draw pages, JavaScript runs. Frames reach the view through
// shared memory (IOSurfaces later).

#import <AppKit/AppKit.h>
#import <Security/Security.h>

NS_ASSUME_NONNULL_BEGIN

@class WKWebView, WKNavigation, WKUserScript, WKScriptMessage, WKUserContentController;

FOUNDATION_EXPORT NSString *const WKErrorDomain;

typedef NS_ENUM(NSInteger, WKErrorCode) {
    WKErrorUnknown = 1,
    WKErrorWebContentProcessTerminated,
    WKErrorWebViewInvalidated,
    WKErrorJavaScriptExceptionOccurred,
    WKErrorJavaScriptResultTypeIsUnsupported,
    WKErrorContentRuleListStoreCompileFailed,
    WKErrorContentRuleListStoreLookUpFailed,
    WKErrorContentRuleListStoreRemoveFailed,
    WKErrorContentRuleListStoreVersionMismatch
};

typedef NS_ENUM(NSInteger, WKUserScriptInjectionTime) {
    WKUserScriptInjectionTimeAtDocumentStart,
    WKUserScriptInjectionTimeAtDocumentEnd
};

typedef NS_ENUM(NSInteger, WKNavigationActionPolicy) {
    WKNavigationActionPolicyCancel,
    WKNavigationActionPolicyAllow
};

typedef NS_ENUM(NSInteger, WKNavigationResponsePolicy) {
    WKNavigationResponsePolicyCancel,
    WKNavigationResponsePolicyAllow
};

typedef NS_ENUM(NSInteger, WKNavigationType) {
    WKNavigationTypeLinkActivated,
    WKNavigationTypeFormSubmitted,
    WKNavigationTypeBackForward,
    WKNavigationTypeReload,
    WKNavigationTypeFormResubmitted,
    WKNavigationTypeOther = -1
};

@interface WKPreferences : NSObject <NSSecureCoding>
@property CGFloat minimumFontSize;
@property BOOL javaScriptEnabled;
@property BOOL javaScriptCanOpenWindowsAutomatically;
@property BOOL javaEnabled;
@property BOOL plugInsEnabled;
@property BOOL tabFocusesLinks;
@end

/* A namespace for scripts (API 20): user scripts and script message
   handlers belong to one, and a page's own scripts run in the page world.
   Each world is a WPE WebKit script world of its own (the page's is WPE's
   default). evaluateJavaScript: in a world other than the page's is not
   there yet. */
API_AVAILABLE(macos(11.0))
@interface WKContentWorld : NSObject
@property (class, readonly) WKContentWorld *pageWorld;
@property (class, readonly) WKContentWorld *defaultClientWorld;
+ (WKContentWorld *)worldWithName:(NSString *)name;
@property (nullable, readonly, copy) NSString *name;
@end

@interface WKUserScript : NSObject <NSCopying>
@property (readonly, copy) NSString *source;
@property (readonly) WKUserScriptInjectionTime injectionTime;
@property (readonly, getter=isForMainFrameOnly) BOOL forMainFrameOnly;
/* In the page world. */
- (instancetype)initWithSource:(NSString *)source injectionTime:(WKUserScriptInjectionTime)injectionTime forMainFrameOnly:(BOOL)forMainFrameOnly;
/* In the content world given. */
- (instancetype)initWithSource:(NSString *)source injectionTime:(WKUserScriptInjectionTime)injectionTime
              forMainFrameOnly:(BOOL)forMainFrameOnly inContentWorld:(WKContentWorld *)contentWorld API_AVAILABLE(macos(11.0));
@end

@interface WKScriptMessage : NSObject
@property (readonly, copy) id body;
@property (nullable, readonly, weak) WKWebView *webView;
@property (readonly, copy) NSString *name;
/* The content world of the script that posted the message. */
@property (readonly) WKContentWorld *world API_AVAILABLE(macos(11.0));
@end

/* Content rules (WebKit's content blocker format, JSON), compiled. */
@interface WKContentRuleList : NSObject
@property (readonly, copy) NSString *identifier;
@end

/* Compiled content rules, kept on disk by identifier: the default store
   in ~/Library/WebKit/<the app's identifier>/ContentRuleLists. */
@interface WKContentRuleListStore : NSObject
+ (instancetype)defaultStore;
+ (instancetype)storeWithURL:(NSURL *)url;
- (void)compileContentRuleListForIdentifier:(NSString *)identifier encodedContentRuleList:(NSString *)encodedContentRuleList
                          completionHandler:(void (^)(WKContentRuleList *_Nullable, NSError *_Nullable))completionHandler;
- (void)lookUpContentRuleListForIdentifier:(NSString *)identifier
                         completionHandler:(void (^)(WKContentRuleList *_Nullable, NSError *_Nullable))completionHandler;
- (void)removeContentRuleListForIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *_Nullable))completionHandler;
- (void)getAvailableContentRuleListIdentifiers:(void (^)(NSArray<NSString *> *_Nullable))completionHandler;
@end

@protocol WKScriptMessageHandler <NSObject>
- (void)userContentController:(WKUserContentController *)userContentController didReceiveScriptMessage:(WKScriptMessage *)message;
@end

@interface WKUserContentController : NSObject <NSSecureCoding>
@property (readonly, copy) NSArray<WKUserScript *> *userScripts;
- (void)addUserScript:(WKUserScript *)userScript;
- (void)removeAllUserScripts;
- (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)scriptMessageHandler name:(NSString *)name;
- (void)removeScriptMessageHandlerForName:(NSString *)name;
/* window.webkit.messageHandlers.<name>.postMessage() for the scripts of
   one content world; one handler a name in each world. */
- (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)scriptMessageHandler contentWorld:(WKContentWorld *)world
                           name:(NSString *)name API_AVAILABLE(macos(11.0));
- (void)removeScriptMessageHandlerForName:(NSString *)name contentWorld:(WKContentWorld *)contentWorld API_AVAILABLE(macos(11.0));
- (void)addContentRuleList:(WKContentRuleList *)contentRuleList;
- (void)removeContentRuleList:(WKContentRuleList *)contentRuleList;
- (void)removeAllContentRuleLists;
@end

@interface WKProcessPool : NSObject <NSSecureCoding>
@end

/* The kinds of data a site keeps. */
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeFetchCache API_AVAILABLE(macos(10.13.4));
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeDiskCache;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeMemoryCache;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeOfflineWebApplicationCache;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeCookies;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeSessionStorage;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeLocalStorage;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeWebSQLDatabases;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeIndexedDBDatabases;
FOUNDATION_EXPORT NSString *const WKWebsiteDataTypeServiceWorkerRegistrations API_AVAILABLE(macos(10.13.4));

/* A site's data: its name (its domain) and what kinds of data it has. */
@interface WKWebsiteDataRecord : NSObject
@property (readonly, copy) NSString *displayName;
@property (readonly, copy) NSSet<NSString *> *dataTypes;
@end

@class WKHTTPCookieStore;

@protocol WKHTTPCookieStoreObserver <NSObject>
@optional
- (void)cookiesDidChangeInCookieStore:(WKHTTPCookieStore *)cookieStore;
@end

/* The cookies of a data store's web views (not the app's
   NSHTTPCookieStorage, as on the reference). Handlers on the main queue. */
API_AVAILABLE(macos(10.13))
@interface WKHTTPCookieStore : NSObject
- (void)getAllCookies:(void (^)(NSArray<NSHTTPCookie *> *))completionHandler;
- (void)setCookie:(NSHTTPCookie *)cookie completionHandler:(nullable void (^)(void))completionHandler;
- (void)deleteCookie:(NSHTTPCookie *)cookie completionHandler:(nullable void (^)(void))completionHandler;
- (void)addObserver:(id<WKHTTPCookieStoreObserver>)observer;
- (void)removeObserver:(id<WKHTTPCookieStoreObserver>)observer;
@end

@interface WKWebsiteDataStore : NSObject <NSSecureCoding>
+ (WKWebsiteDataStore *)defaultDataStore;
+ (WKWebsiteDataStore *)nonPersistentDataStore;
/* A persistent store of its own for the identifier, made the first time
   it is asked for. */
+ (WKWebsiteDataStore *)dataStoreForIdentifier:(NSUUID *)identifier API_AVAILABLE(macos(14.0));
@property (readonly, getter=isPersistent) BOOL persistent;
@property (readonly) WKHTTPCookieStore *httpCookieStore API_AVAILABLE(macos(10.13));
+ (NSSet<NSString *> *)allWebsiteDataTypes;
- (void)fetchDataRecordsOfTypes:(NSSet<NSString *> *)dataTypes
              completionHandler:(void (^)(NSArray<WKWebsiteDataRecord *> *))completionHandler;
- (void)removeDataOfTypes:(NSSet<NSString *> *)dataTypes forDataRecords:(NSArray<WKWebsiteDataRecord *> *)dataRecords
        completionHandler:(void (^)(void))completionHandler;
- (void)removeDataOfTypes:(NSSet<NSString *> *)dataTypes modifiedSince:(NSDate *)date
        completionHandler:(void (^)(void))completionHandler;
@end

/* A load of a URL in a scheme of the app's own: the handler answers it
   with a response, data and an end, or an error. */
@protocol WKURLSchemeTask <NSObject>
@property (readonly, copy) NSURLRequest *request;
- (void)didReceiveResponse:(NSURLResponse *)response;
- (void)didReceiveData:(NSData *)data;
- (void)didFinish;
- (void)didFailWithError:(NSError *)error;
@end

API_AVAILABLE(macos(10.13))
@protocol WKURLSchemeHandler <NSObject>
- (void)webView:(WKWebView *)webView startURLSchemeTask:(id<WKURLSchemeTask>)urlSchemeTask;
- (void)webView:(WKWebView *)webView stopURLSchemeTask:(id<WKURLSchemeTask>)urlSchemeTask;
@end

typedef NS_OPTIONS(NSUInteger, WKAudiovisualMediaTypes) {
    WKAudiovisualMediaTypeNone = 0,
    WKAudiovisualMediaTypeAudio = 1 << 0,
    WKAudiovisualMediaTypeVideo = 1 << 1,
    WKAudiovisualMediaTypeAll = NSUIntegerMax,
};

@interface WKWebViewConfiguration : NSObject <NSCopying, NSSecureCoding>
@property (strong) WKProcessPool *processPool;
@property (strong) WKPreferences *preferences;
@property (strong) WKUserContentController *userContentController;
@property (strong) WKWebsiteDataStore *websiteDataStore;
@property (nullable, copy) NSString *applicationNameForUserAgent;
@property BOOL suppressesIncrementalRendering;
/* Media a page may play only after the user acts (None by default). */
@property WKAudiovisualMediaTypes mediaTypesRequiringUserActionForPlayback;
@property BOOL allowsAirPlayForMediaPlayback;
/* A handler for a scheme WebKit does not handle itself (see +[WKWebView
   handlesURLScheme:]); one a scheme. */
- (void)setURLSchemeHandler:(nullable id<WKURLSchemeHandler>)urlSchemeHandler forURLScheme:(NSString *)urlScheme
    API_AVAILABLE(macos(10.13));
- (nullable id<WKURLSchemeHandler>)urlSchemeHandlerForURLScheme:(NSString *)urlScheme API_AVAILABLE(macos(10.13));
@end

@interface WKNavigation : NSObject
@end

@interface WKFrameInfo : NSObject <NSCopying>
@property (readonly, getter=isMainFrame) BOOL mainFrame;
@property (readonly, copy) NSURLRequest *request;
@end

@interface WKNavigationAction : NSObject
@property (nullable, readonly, copy) WKFrameInfo *sourceFrame;
@property (nullable, readonly, copy) WKFrameInfo *targetFrame;
@property (readonly) WKNavigationType navigationType;
@property (readonly, copy) NSURLRequest *request;
@property (readonly) NSEventModifierFlags modifierFlags;
@property (readonly) NSInteger buttonNumber;
@end

/* A response the delegate decides on before it is shown (or downloaded
   by the app, when the web view cannot show its type). */
@interface WKNavigationResponse : NSObject
@property (readonly, getter=isForMainFrame) BOOL forMainFrame;
@property (readonly, copy) NSURLResponse *response;
@property (readonly) BOOL canShowMIMEType;
@end

@protocol WKNavigationDelegate <NSObject>
@optional
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction
    decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler;
- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(null_unspecified WKNavigation *)navigation;
- (void)webView:(WKWebView *)webView didCommitNavigation:(null_unspecified WKNavigation *)navigation;
- (void)webView:(WKWebView *)webView didFinishNavigation:(null_unspecified WKNavigation *)navigation;
- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(null_unspecified WKNavigation *)navigation withError:(NSError *)error;
- (void)webView:(WKWebView *)webView didFailNavigation:(null_unspecified WKNavigation *)navigation withError:(NSError *)error;
- (void)webView:(WKWebView *)webView decidePolicyForNavigationResponse:(WKNavigationResponse *)navigationResponse
    decisionHandler:(void (^)(WKNavigationResponsePolicy))decisionHandler;
- (void)webView:(WKWebView *)webView didReceiveServerRedirectForProvisionalNavigation:(null_unspecified WKNavigation *)navigation;
- (void)webView:(WKWebView *)webView didReceiveAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge
    completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition disposition, NSURLCredential *_Nullable credential))completionHandler;
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView API_AVAILABLE(macos(10.11));
@end

/* What a page asked of a window it opens; nil where it said nothing. */
@interface WKWindowFeatures : NSObject
@property (nullable, readonly) NSNumber *menuBarVisibility;
@property (nullable, readonly) NSNumber *statusBarVisibility;
@property (nullable, readonly) NSNumber *toolbarsVisibility;
@property (nullable, readonly) NSNumber *allowsResizing;
@property (nullable, readonly) NSNumber *x;
@property (nullable, readonly) NSNumber *y;
@property (nullable, readonly) NSNumber *width;
@property (nullable, readonly) NSNumber *height;
@end

/* What a file input asks of an open panel. */
@interface WKOpenPanelParameters : NSObject
@property (readonly) BOOL allowsMultipleSelection;
@property (readonly) BOOL allowsDirectories API_AVAILABLE(macos(10.13.4));
@end

@protocol WKUIDelegate <NSObject>
@optional
/* The web view must be made with the configuration given. */
- (nullable WKWebView *)webView:(WKWebView *)webView createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
            forNavigationAction:(WKNavigationAction *)navigationAction windowFeatures:(WKWindowFeatures *)windowFeatures;
- (void)webViewDidClose:(WKWebView *)webView;
- (void)webView:(WKWebView *)webView runOpenPanelWithParameters:(WKOpenPanelParameters *)parameters
    initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(NSArray<NSURL *> *_Nullable URLs))completionHandler
    API_AVAILABLE(macos(10.12));
- (void)webView:(WKWebView *)webView runJavaScriptAlertPanelWithMessage:(NSString *)message
    initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(void))completionHandler;
- (void)webView:(WKWebView *)webView runJavaScriptConfirmPanelWithMessage:(NSString *)message
    initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(BOOL result))completionHandler;
- (void)webView:(WKWebView *)webView runJavaScriptTextInputPanelWithPrompt:(NSString *)prompt
    defaultText:(nullable NSString *)defaultText initiatedByFrame:(WKFrameInfo *)frame
    completionHandler:(void (^)(NSString *_Nullable result))completionHandler;
@end

@interface WKBackForwardListItem : NSObject
@property (readonly, copy) NSURL *URL;
@property (nullable, readonly, copy) NSString *title;
@property (readonly, copy) NSURL *initialURL;
@end

@interface WKBackForwardList : NSObject
@property (nullable, readonly, strong) WKBackForwardListItem *currentItem;
@property (nullable, readonly, strong) WKBackForwardListItem *backItem;
@property (nullable, readonly, strong) WKBackForwardListItem *forwardItem;
@property (readonly, copy) NSArray<WKBackForwardListItem *> *backList;
@property (readonly, copy) NSArray<WKBackForwardListItem *> *forwardList;
- (nullable WKBackForwardListItem *)itemAtIndex:(NSInteger)index;
@end

/* What a snapshot takes: a rectangle of the view (null: all of it), and
   the width the image is scaled to (nil: the rectangle's). */
@interface WKSnapshotConfiguration : NSObject <NSCopying>
@property CGRect rect;
@property (nullable, copy) NSNumber *snapshotWidth;
@property BOOL afterScreenUpdates API_AVAILABLE(macos(10.15));
@end

@interface WKWebView : NSView
@property (readonly, copy) WKWebViewConfiguration *configuration;
@property (nullable, weak) id<WKNavigationDelegate> navigationDelegate;
@property (nullable, weak) id<WKUIDelegate> UIDelegate;
@property (readonly, strong) WKBackForwardList *backForwardList;
@property (nullable, readonly, copy) NSString *title;
@property (nullable, readonly, copy) NSURL *URL;
@property (readonly, getter=isLoading) BOOL loading;
@property (readonly) double estimatedProgress;
@property (readonly) BOOL canGoBack;
@property (readonly) BOOL canGoForward;
/* Every resource of the page came over a secure connection. */
@property (readonly) BOOL hasOnlySecureContent;
/* The server's certificates, as a trust: an https page's. */
@property (nullable, readonly) SecTrustRef serverTrust API_AVAILABLE(macos(10.12));
@property (nullable, copy) NSString *customUserAgent;
@property BOOL allowsBackForwardNavigationGestures;
@property BOOL allowsMagnification;
@property CGFloat magnification;
/* An opaque object (data) that brings a web view back to this one's
   history and current page; nil-safe. */
@property (nullable, copy) id interactionState API_AVAILABLE(macos(12.0));
/* Whether the page may be inspected (WebKit's developer extras). */
@property (getter=isInspectable) BOOL inspectable API_AVAILABLE(macos(13.3));

- (instancetype)initWithFrame:(NSRect)frame configuration:(WKWebViewConfiguration *)configuration NS_DESIGNATED_INITIALIZER;
/* The schemes WebKit loads itself (no handler may be set for them). */
+ (BOOL)handlesURLScheme:(NSString *)urlScheme API_AVAILABLE(macos(10.13));
- (nullable WKNavigation *)loadRequest:(NSURLRequest *)request;
- (nullable WKNavigation *)loadFileURL:(NSURL *)URL allowingReadAccessToURL:(NSURL *)readAccessURL;
- (nullable WKNavigation *)loadHTMLString:(NSString *)string baseURL:(nullable NSURL *)baseURL;
- (nullable WKNavigation *)loadData:(NSData *)data MIMEType:(NSString *)MIMEType characterEncodingName:(NSString *)characterEncodingName
                            baseURL:(NSURL *)baseURL;
- (nullable WKNavigation *)goBack;
- (nullable WKNavigation *)goForward;
- (nullable WKNavigation *)reload;
- (nullable WKNavigation *)reloadFromOrigin;
- (nullable WKNavigation *)goToBackForwardListItem:(WKBackForwardListItem *)item;
- (void)takeSnapshotWithConfiguration:(nullable WKSnapshotConfiguration *)snapshotConfiguration
                    completionHandler:(void (^)(NSImage *_Nullable snapshotImage, NSError *_Nullable error))completionHandler
    API_AVAILABLE(macos(10.13));
- (void)stopLoading;
/* Prints the page as the view shows it. */
- (NSPrintOperation *)printOperationWithPrintInfo:(NSPrintInfo *)printInfo API_AVAILABLE(macos(11.0));
- (void)evaluateJavaScript:(NSString *)javaScriptString completionHandler:(void (^_Nullable)(_Nullable id, NSError *_Nullable error))completionHandler;
- (IBAction)goBack:(nullable id)sender;
- (IBAction)goForward:(nullable id)sender;
- (IBAction)reload:(nullable id)sender;
- (IBAction)reloadFromOrigin:(nullable id)sender;
- (IBAction)stopLoading:(nullable id)sender;
/* The page's text, waiting for it (for searches and tests). */
- (NSString *)_text;
/* The last frame drawn, nil before the first (for tests and snapshots). */
- (nullable NSBitmapImageRep *)_lastFrame;
@end

NS_ASSUME_NONNULL_END
