// SPDX-License-Identifier: BSD-2-Clause
// Copyright (c) 2026 The Minkar contributors
// Part of Minkar.
//
// API 21 (12.0): URLSession's data loads with async/await, on its data
// tasks; cancelling the calling task cancels the load. download(from:
// delegate:) likewise, on a download task (cr/iterm2-libs, 18 Dec 2026).

@_exported import Foundation

@available(macOS 12.0, *)
extension URLSession {
    public func data(for request: URLRequest,
                     delegate: URLSessionTaskDelegate? = nil) async throws -> (Data, URLResponse) {
        final class Box: @unchecked Sendable { var task: URLSessionDataTask? }
        let box = Box()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                let made: URLSessionDataTask? = self.dataTask(with: request) { data, response, error in
                    if let error = error {
                        done.resume(throwing: error)
                    } else if let response = response {
                        done.resume(returning: (data ?? Data(), response))
                    } else {
                        done.resume(throwing: URLError(.badServerResponse))
                    }
                }
                guard let task = made else {
                    done.resume(throwing: URLError(.unknown))
                    return
                }
                box.task = task
                task.resume()
            }
        } onCancel: {
            box.task?.cancel()
        }
    }

    /// Downloads to a file of its own in the temporary directory, which
    /// the caller moves or removes.
    public func download(from url: URL,
                         delegate: URLSessionTaskDelegate? = nil) async throws -> (URL, URLResponse) {
        final class Box: @unchecked Sendable { var task: URLSessionDownloadTask? }
        let box = Box()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                let made: URLSessionDownloadTask? = self.downloadTask(with: URLRequest(url: url)) { location, response, error in
                    if let error = error {
                        done.resume(throwing: error)
                        return
                    }
                    guard let location = location, let response = response else {
                        done.resume(throwing: URLError(.badServerResponse))
                        return
                    }
                    // The session removes its file when this returns.
                    var kept = FileManager.default.temporaryDirectory
                        .appendingPathComponent("download-" + UUID().uuidString)
                    if !location.pathExtension.isEmpty {
                        kept.appendPathExtension(location.pathExtension)
                    }
                    do {
                        try FileManager.default.moveItem(at: location, to: kept)
                        done.resume(returning: (kept, response))
                    } catch {
                        done.resume(throwing: error)
                    }
                }
                guard let task = made else {
                    done.resume(throwing: URLError(.unknown))
                    return
                }
                box.task = task
                task.resume()
            }
        } onCancel: {
            box.task?.cancel()
        }
    }

    public func data(from url: URL,
                     delegate: URLSessionTaskDelegate? = nil) async throws -> (Data, URLResponse) {
        return try await data(for: URLRequest(url: url), delegate: delegate)
    }
}
