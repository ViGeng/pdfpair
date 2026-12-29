import CHTTP
import Foundation
import PairCore
import os

struct HTTPReply: Sendable {
    let status: Int
    let body: Data
}

enum DirectHTTP {
    // URLSession upgrades this HTTP-only lab endpoint to HTTPS before sending the request.
    static func send(_ request: URLRequest) async throws -> HTTPReply {
        guard request.url?.absoluteString == TUMClient.endpoint else { throw PairError.invalidResponse }
        guard request.url?.host != "pdfpair.invalid" else { throw PairError.unreachable }
        return try await post(request)
    }

    static func post(_ request: URLRequest) async throws -> HTTPReply {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            let reply: HTTPReply = try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(
                        with: Result {
                            try perform(request, cancelled: { cancelled.withLock { $0 } })
                        })
                }
            }
            try Task.checkCancellation()
            return reply
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private static func perform(_ request: URLRequest, cancelled: @escaping () -> Bool) throws
        -> HTTPReply
    {
        guard let url = request.url, url.scheme == "http", request.httpMethod == "POST",
            let body = request.httpBody, !body.isEmpty, request.timeoutInterval > 0
        else { throw PairError.invalidResponse }
        let header = request.value(forHTTPHeaderField: "Authorization").map { "Authorization: " + $0 }
        let idleMilliseconds = max(1, Int(min(120, request.timeoutInterval) * 1000))
        var buffer = Data(count: 512 * 1024)
        let response = buffer.withUnsafeMutableBytes { output in
            body.withUnsafeBytes { input in
                pp_http_post(
                    url.absoluteString, header, input.baseAddress, input.count, idleMilliseconds,
                    output.baseAddress, output.count, cancelled)
            }
        }
        switch response.result {
        case PPHTTPComplete:
            buffer.count = response.length
            return HTTPReply(status: response.status, body: buffer)
        case PPHTTPCancelled: throw CancellationError()
        case PPHTTPTimedOut: throw PairError.timedOut
        case PPHTTPTooLarge: throw PairError.tooLarge
        default: throw PairError.unreachable
        }
    }
}
