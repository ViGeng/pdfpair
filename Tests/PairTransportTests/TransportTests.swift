import Foundation
import PairCore
import Testing

@testable import PairTransport

func success(_ content: String, finish: String = "stop") throws -> HTTPReply {
    let choice: [String: Any] = [
        "finish_reason": finish,
        "message": ["content": content, "role": "assistant", "reasoning_content": "discard this"],
    ]
    return HTTPReply(status: 200, body: try JSONSerialization.data(withJSONObject: ["choices": [choice]]))
}

struct Payload: Decodable {
    enum CodingKeys: String, CodingKey {
        case model, messages, temperature, stream
        case chatTemplateKwargs = "chat_template_kwargs"
        case maxTokens = "max_tokens"
    }
    struct Message: Decodable {
        let role: String
        let content: String
    }
    let model: String
    let messages: [Message]
    let temperature: Double
    let stream: Bool
    let chatTemplateKwargs: [String: Bool]
    let maxTokens: Int

    init(_ request: URLRequest) throws {
        let data = try #require(request.httpBody)
        self = try JSONDecoder().decode(Self.self, from: data)
        #expect(request.url?.absoluteString == TUMClient.baseURL + "/chat/completions")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic")
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
        #expect(!request.httpShouldHandleCookies)
        #expect(!String(decoding: data, as: UTF8.self).contains("synthetic"))
        #expect(model == "qwen4")
        #expect(temperature == 0)
        #expect(!stream)
        #expect(chatTemplateKwargs["enable_thinking"] == false)
        #expect(messages.map(\.role) == ["system", "user"])
    }

    struct Row: Decodable, Equatable {
        let id: String
        let page: Int
        let text: String
    }

    func rows() throws -> [Row] {
        let user = try #require(messages.last)
        return try JSONDecoder().decode([Row].self, from: Data(user.content.utf8))
    }
}

struct TransportTests {
    @Test func clientDoesNotPrintBearer() {
        let client = TUMClient(apiKey: "synthetic")
        #expect(String(describing: client) == "TUMClient")
        #expect(String(reflecting: client) == "TUMClient")
    }

    @Test func unconfiguredBuildRejectsDeliveryBeforePosting() async throws {
        guard TUMClient.baseURL == "http://pdfpair.invalid/v1" else { return }
        let url = try #require(URL(string: TUMClient.endpoint))
        await #expect(throws: PairError.unreachable) { try await DirectHTTP.send(URLRequest(url: url)) }
    }

    @Test func productionSenderRequiresTheExactLabEndpoint() async throws {
        for address in [
            TUMClient.endpoint.replacingOccurrences(of: "http://", with: "https://"),
            TUMClient.endpoint + "?extra=1",
            "http://127.0.0.1:8080/v1/chat/completions",
            "http://example.invalid:8080/v1/chat/completions",
        ] {
            var request = URLRequest(url: try #require(URL(string: address)))
            request.httpMethod = "POST"
            request.httpBody = Data("{}".utf8)
            await #expect(throws: PairError.invalidResponse) { try await DirectHTTP.send(request) }
        }
    }

    @Test(arguments: TargetLanguage.allCases)
    func probeValidatesOneMaskedSentence(_ target: TargetLanguage) async throws {
        try await confirmation("One request only", expectedCount: 1) { sent in
            let client = TUMClient(apiKey: "synthetic") { request in
                sent()
                let payload = try Payload(request)
                #expect(
                    try payload.rows() == [
                        .init(id: "r1", page: 1, text: "Bitte überweisen Sie bis zum [[P1V1]] genau [[P1V2]].")
                    ])
                return try success(
                    target == .chinese
                        ? #"[["r1","请最迟于 [[P1V1]] 转账 [[P1V2]]。"]]"#
                        : #"[["r1","Please transfer exactly [[P1V2]] by [[P1V1]]."]]"#)
            }
            try await client.testConnection(target: target)
        }
    }

    @Test func probeRejectsMissingFieldsAndPlainOK() async {
        for answer in ["OK", #"[["r1","请最迟于 [[P1V1]] 转账。"]]"#] {
            let client = TUMClient(apiKey: "synthetic") { _ in try success(answer) }
            await #expect(throws: PairError.invalidResponse) {
                try await client.testConnection(target: .chinese)
            }
        }
    }

    @Test func invalidBearerNeverSent() async {
        for input in ["", " ", "line\r\nInjected: test", "bad\tinput", "非ASCII"] {
            let client = TUMClient(apiKey: input) { _ in
                Issue.record("The client tried to send an invalid header.")
                throw PairError.unreachable
            }
            await #expect(throws: PairError.unauthorized) { try await client.testConnection() }
        }
    }

    @Test func statusCodesAreSanitized() async {
        let cases: [(Int, PairError)] = [
            (301, .invalidResponse), (307, .invalidResponse), (400, .tooLarge), (401, .unauthorized),
            (403, .unauthorized), (408, .timedOut), (413, .tooLarge), (422, .tooLarge),
            (429, .rateLimited), (500, .server), (503, .server), (504, .timedOut),
        ]
        for (status, error) in cases {
            let client = TUMClient(apiKey: "synthetic") { _ in
                HTTPReply(status: status, body: Data("context_length_exceeded private marker".utf8))
            }
            await #expect(throws: error) { try await client.testConnection() }
        }
    }

    @Test func networkErrorsAreSanitized() async {
        let cases: [(URLError.Code, PairError)] = [
            (.timedOut, .timedOut), (.cannotFindHost, .unreachable), (.notConnectedToInternet, .unreachable),
            (.userAuthenticationRequired, .unauthorized), (.networkConnectionLost, .unreachable),
        ]
        for (code, error) in cases {
            let client = TUMClient(apiKey: "synthetic") { _ in
                throw URLError(code, userInfo: [NSLocalizedDescriptionKey: "private marker"])
            }
            await #expect(throws: error) { try await client.testConnection() }
        }
        let cancelled = TUMClient(apiKey: "synthetic") { _ in throw URLError(.cancelled) }
        await #expect(throws: CancellationError.self) { try await cancelled.testConnection() }
    }

    @Test func rejectsInvalidChatEnvelopes() async throws {
        let invalid = [
            "not JSON", "{}", #"{"choices":[]}"#,
            #"{"choices":[{"message":{"role":"assistant","content":"OK"}}]}"#,
            #"{"choices":[{"finish_reason":"stop","message":{"role":"system","content":"OK"}}]}"#,
            #"{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":null}}]}"#,
            #"{"choices":[{"finish_reason":"stop","message":{"role":"assistant","content":"OK","refusal":"No"}}]}"#,
        ]
        for body in invalid {
            let client = TUMClient(apiKey: "synthetic") { _ in HTTPReply(status: 200, body: Data(body.utf8)) }
            await #expect(throws: PairError.invalidResponse) { try await client.testConnection() }
        }
        for content in ["", "No", "OK!", "<think>OK", "OK</think>", "<think>OK</think>"] {
            let client = TUMClient(apiKey: "synthetic") { _ in try success(content) }
            await #expect(throws: PairError.invalidResponse) { try await client.testConnection() }
        }
        let truncated = TUMClient(apiKey: "synthetic") { _ in try success("OK", finish: "length") }
        await #expect(throws: PairError.tooLarge) { try await truncated.testConnection() }
        let filtered = TUMClient(apiKey: "synthetic") { _ in try success("OK", finish: "content_filter") }
        await #expect(throws: PairError.invalidResponse) { try await filtered.testConnection() }
    }
}
