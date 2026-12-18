// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// The WebKit overlay (libswiftWebKit): WKWebView's Swift API for running
// JavaScript in a content world (API 20), and WKWebsiteDataStore's proxy
// configurations (API 25), as far as the designated apps import them
// (~/importados-swift.tsv of the swift-overlays group, 17 Dec 2026).
// Swift 5.4 does not have it in the open; Minkar's own, written from the
// public documentation of WebKit's Swift API
// (evaluateJavaScript(_:in:in:completionHandler:),
// evaluateJavaScript(_:in:contentWorld:), callAsyncJavaScript(_:arguments:
// in:in:completionHandler:), callAsyncJavaScript(_:arguments:in:
// contentWorld:), WKWebsiteDataStore.proxyConfigurations) and of the
// Objective-C methods they stand on (evaluateJavaScript:inFrame:
// inContentWorld:completionHandler:, callAsyncJavaScript:arguments:
// inFrame:inContentWorld:completionHandler:).
//
// WebKit.framework is built after this stage (WPE WebKit, the top
// Makefile), so this overlay cannot import it: each method carries the
// apps' symbol name with @_silgen_name, in an extension of NSObject (the
// same calling convention as a method of WKWebView), behind the
// MinkarABI SPI, and calls the Objective-C method by its selector when
// the web view has it. When it does not, it is a noisy stub, and the call
// fails with CocoaError.featureUnsupported. No WebKit.swiftmodule is
// installed: only the library, for the apps' binaries.

@_exported import Foundation
import Network

private let evaluateSelector =
    Selector(("evaluateJavaScript:inFrame:inContentWorld:completionHandler:"))
private let callAsyncSelector =
    Selector(("callAsyncJavaScript:arguments:inFrame:inContentWorld:completionHandler:"))

private typealias JavaScriptReply = @convention(block) (AnyObject?, NSError?) -> Void
private typealias EvaluateIMP = @convention(c)
    (AnyObject, Selector, NSString, AnyObject?, AnyObject, JavaScriptReply?) -> Void
private typealias CallAsyncIMP = @convention(c)
    (AnyObject, Selector, NSString, NSDictionary, AnyObject?, AnyObject, JavaScriptReply?) -> Void

/// The result a JavaScript reply stands for: the value (NSNull for none,
/// as Swift's Any cannot be nil), or the error.
private func javaScriptResult(_ value: AnyObject?, _ error: NSError?) -> Result<Any, Error> {
    if let error = error {
        return .failure(error)
    }
    return .success(value ?? NSNull())
}

extension NSObject {
    /// WKWebView.evaluateJavaScript(_:in:in:completionHandler:).
    @_spi(MinkarABI)
    @_silgen_name("$sSo9WKWebViewC6WebKitE18evaluateJavaScript_2inAE17completionHandlerySS_So11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF")
    public func _minkarEvaluateJavaScript(_ javaScript: String, in frame: NSObject?,
                                          in contentWorld: NSObject,
                                          completionHandler: ((Result<Any, Error>) -> Void)?) {
        guard responds(to: evaluateSelector) else {
            _minkarStub("WKWebView.evaluateJavaScript(_:in:in:completionHandler:)")
            completionHandler?(.failure(CocoaError(.featureUnsupported)))
            return
        }
        let imp = unsafeBitCast(method(for: evaluateSelector), to: EvaluateIMP.self)
        var reply: JavaScriptReply? = nil
        if let completionHandler = completionHandler {
            reply = { value, error in completionHandler(javaScriptResult(value, error)) }
        }
        imp(self, evaluateSelector, javaScript as NSString, frame, contentWorld, reply)
    }

    /// WKWebView.evaluateJavaScript(_:in:contentWorld:) async.
    @_spi(MinkarABI)
    @_silgen_name("$sSo9WKWebViewC6WebKitE18evaluateJavaScript_2in12contentWorldypSgSS_So11WKFrameInfoCSgSo09WKContentJ0CtYaKF")
    public func _minkarEvaluateJavaScript(_ javaScript: String, in frame: NSObject?,
                                          contentWorld: NSObject) async throws -> Any? {
        return try await withCheckedThrowingContinuation { continuation in
            _minkarEvaluateJavaScript(javaScript, in: frame, in: contentWorld) {
                continuation.resume(with: $0.map { $0 is NSNull ? nil : $0 })
            }
        }
    }

    /// WKWebView.callAsyncJavaScript(_:arguments:in:in:completionHandler:).
    @_spi(MinkarABI)
    @_silgen_name("$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF")
    public func _minkarCallAsyncJavaScript(_ functionBody: String, arguments: [String: Any],
                                           in frame: NSObject?, in contentWorld: NSObject,
                                           completionHandler: ((Result<Any, Error>) -> Void)?) {
        guard responds(to: callAsyncSelector) else {
            _minkarStub("WKWebView.callAsyncJavaScript(_:arguments:in:in:completionHandler:)")
            completionHandler?(.failure(CocoaError(.featureUnsupported)))
            return
        }
        let imp = unsafeBitCast(method(for: callAsyncSelector), to: CallAsyncIMP.self)
        var reply: JavaScriptReply? = nil
        if let completionHandler = completionHandler {
            reply = { value, error in completionHandler(javaScriptResult(value, error)) }
        }
        imp(self, callAsyncSelector, functionBody as NSString, arguments as NSDictionary,
            frame, contentWorld, reply)
    }

    /// WKWebView.callAsyncJavaScript(_:arguments:in:contentWorld:) async.
    @_spi(MinkarABI)
    @_silgen_name("$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2in12contentWorldypSgSS_SDySSypGSo11WKFrameInfoCSgSo09WKContentL0CtYaKF")
    public func _minkarCallAsyncJavaScript(_ functionBody: String, arguments: [String: Any],
                                           in frame: NSObject?,
                                           contentWorld: NSObject) async throws -> Any? {
        return try await withCheckedThrowingContinuation { continuation in
            _minkarCallAsyncJavaScript(functionBody, arguments: arguments, in: frame,
                                       in: contentWorld) {
                continuation.resume(with: $0.map { $0 is NSNull ? nil : $0 })
            }
        }
    }

    /// WKWebsiteDataStore.proxyConfigurations's setter: an array of the
    /// Network overlay's ProxyConfiguration. Minkar's WebKit has no proxy
    /// settings yet, so the configurations are not applied: a noisy stub.
    @_spi(MinkarABI)
    @_silgen_name("$sSo18WKWebsiteDataStoreC6WebKitE19proxyConfigurationsSay7Network18ProxyConfigurationVGvs")
    public func _minkarSetProxyConfigurations(_ newValue: __owned [ProxyConfiguration]) {
        if !newValue.isEmpty {
            _minkarStub("WKWebsiteDataStore.proxyConfigurations (WebKit has no proxy settings)")
        }
    }
}
