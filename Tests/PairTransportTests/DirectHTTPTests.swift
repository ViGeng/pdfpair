import Foundation
import Network
import PairCore
import Testing

@testable import PairTransport

struct DirectHTTPTests {
    @Test func configuredClientPostsToTheHTTPService() async throws {
        let server = try await Loopback()
        defer { server.listener.cancel() }
        var requests = server.requests.makeAsyncIterator()
        let configuration = try #require(
            APIConfiguration(baseURL: server.baseURL + "/custom/v1", model: "org/test:latest"))
        let client = TUMClient(apiKey: "synthetic", configuration: configuration)
        try await client.testConnection()
        let request = try #require(await requests.next())
        #expect(request.hasPrefix("POST /custom/v1/chat/completions HTTP/1.1\r\n"))
        #expect(request.lowercased().contains("\r\nauthorization: bearer synthetic\r\n"))
        let body = try #require(request.components(separatedBy: "\r\n\r\n").last)
        let payload = try JSONDecoder().decode(Payload.self, from: Data(body.utf8))
        #expect(payload.model == "org/test:latest")
    }

    @Test func postsJSONWithoutFollowingRedirectsOrReplayingCookies() async throws {
        let server = try await Loopback()
        defer { server.listener.cancel() }
        var requests = server.requests.makeAsyncIterator()

        let redirect = try await DirectHTTP.post(server.request("/v1/chat/completions"))
        #expect(redirect.status == 307)
        let first = try #require(await requests.next())
        let lines = first.components(separatedBy: "\r\n")
        #expect(lines.first == "POST /v1/chat/completions HTTP/1.1")
        #expect(lines.contains { $0.lowercased() == "content-type: application/json" })
        #expect(lines.contains { $0.lowercased() == "content-length: \(Loopback.json.utf8.count)" })
        let authorization = lines.filter { $0.lowercased().hasPrefix("authorization:") }
        #expect(
            authorization.map { String($0.dropFirst("authorization: ".count)) } == ["Bearer synthetic"])
        #expect(lines.last == Loopback.json)

        let denied = try await DirectHTTP.post(server.request("/denied"))
        #expect(denied.status == 401)
        let second = try #require(await requests.next())
        #expect(second.hasPrefix("POST /denied HTTP/1.1\r\n"))
        #expect(!second.lowercased().contains("\r\ncookie:"))
    }

    @Test func acceptsExactly512KiBAndRejectsOneExtraByte() async throws {
        let server = try await Loopback()
        defer { server.listener.cancel() }
        let reply = try await DirectHTTP.post(server.request("/limit"))
        #expect(reply.status == 200)
        #expect(reply.body == Data(repeating: 65, count: 512 * 1024))
        await #expect(throws: PairError.tooLarge) {
            try await DirectHTTP.post(server.request("/oversized"))
        }
    }

    @Test func preservesChunkedModelErrorsForClassification() async throws {
        let server = try await Loopback()
        defer { server.listener.cancel() }
        let reply = try await DirectHTTP.post(server.request("/context"))
        #expect(reply.status == 422)
        #expect(reply.body == Data("context_length_exceeded".utf8))
        #expect(throws: PairError.tooLarge) { try reply.answer() }
    }

    @Test func cancelsWhileWaitingForAReply() async throws {
        let server = try await Loopback()
        defer { server.listener.cancel() }
        var requests = server.requests.makeAsyncIterator()
        let pending = Task { try await DirectHTTP.post(server.request("/stall")) }
        defer { pending.cancel() }
        _ = try #require(await requests.next())
        pending.cancel()
        await #expect(throws: CancellationError.self) { try await pending.value }
    }

    @Test func timesOutWhileWaitingForAReply() async throws {
        let server = try await Loopback()
        defer { server.listener.cancel() }
        var requests = server.requests.makeAsyncIterator()
        await #expect(throws: PairError.timedOut) {
            try await DirectHTTP.post(server.request("/stall", timeout: 0.25))
        }
        _ = try #require(await requests.next())
    }
}

private struct Loopback: Sendable {
    static let json = #"{"text":"Grüße"}"#
    let listener: NWListener
    let requests: AsyncStream<String>
    private let port: UInt16
    var baseURL: String { "http://127.0.0.1:\(port)" }

    init() async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        let queue = DispatchQueue(label: "PDFPair.Loopback")
        let (ports, ready) = AsyncThrowingStream<UInt16, Error>.makeStream()
        let (requests, received) = AsyncStream<String>.makeStream()
        listener.stateUpdateHandler = { [weak listener] state in
            switch state {
            case .ready:
                if let port = listener?.port { ready.yield(port.rawValue) }
                ready.finish()
            case .failed(let error): ready.finish(throwing: error)
            default: break
            }
        }
        listener.newConnectionHandler = { connection in
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 5) { connection.cancel() }
            Self.receive(connection, Data(), received)
        }
        listener.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 5) {
            ready.finish()
            received.finish()
            listener.cancel()
        }
        var iterator = ports.makeAsyncIterator()
        port = try #require(try await iterator.next())
        self.listener = listener
        self.requests = requests
    }

    func request(_ path: String, timeout: TimeInterval = 3) -> URLRequest {
        var request = URLRequest(
            url: URL(string: baseURL + path)!, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer synthetic", forHTTPHeaderField: "Authorization")
        request.httpBody = Data(Self.json.utf8)
        return request
    }

    private static func receive(
        _ connection: NWConnection, _ buffer: Data, _ received: AsyncStream<String>.Continuation
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) {
            data, _, complete, error in
            guard let data, error == nil else { return }
            let bytes = buffer + data
            guard let split = bytes.range(of: Data("\r\n\r\n".utf8)),
                let length = String(decoding: bytes[..<split.lowerBound], as: UTF8.self)
                    .components(separatedBy: "\r\n").first(where: { $0.lowercased().hasPrefix("content-length: ") }),
                let count = Int(length.dropFirst("content-length: ".count)),
                bytes.count >= split.upperBound + count
            else {
                if !complete && bytes.count < 16_384 { receive(connection, bytes, received) }
                return
            }
            let request = String(decoding: bytes, as: UTF8.self)
            received.yield(request)
            let status: String
            var body = Data()
            var chunked = false
            let path = request.split(separator: " ").dropFirst().first
            switch path {
            case "/stall": return
            case "/custom/v1/chat/completions":
                status = "200 OK"
                body = try! success(#"[["r1","请最迟于 [[P1V1]] 转账 [[P1V2]]。"]]"#).body
            case "/v1/chat/completions":
                status = "307 Temporary Redirect\r\nLocation: /unexpected\r\nSet-Cookie: sample=1; Path=/"
            case "/denied": status = "401 Unauthorized"
            case "/context":
                status = "422 Unprocessable Content"
                chunked = true
                body = Data("7\r\ncontext\r\n10\r\n_length_exceeded\r\n0\r\n\r\n".utf8)
            case "/limit", "/oversized":
                status = "200 OK"
                body = Data(repeating: 65, count: 512 * 1024 + (path == "/oversized" ? 1 : 0))
            default: status = "404 Not Found"
            }
            let framing = chunked ? "Transfer-Encoding: chunked" : "Content-Length: \(body.count)"
            let headers = "HTTP/1.1 \(status)\r\nConnection: close\r\n\(framing)\r\n\r\n"
            connection.send(
                content: Data(headers.utf8) + body, contentContext: .finalMessage, isComplete: true,
                completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
