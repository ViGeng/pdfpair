import Testing

@testable import PairTransport

struct APIConfigurationTests {
    @Test func normalizesAddressesAndPreservesModelIdentifiers() throws {
        for base in [
            "https://Example.invalid", "http://localhost:9000/v1", "https://[::1]:65535/prefix/API",
            "http://127.0.0.1:8000", "https://my-service.invalid:443/tenant_a/v1",
        ] {
            for suffix in ["", "/", "/chat/completions", "/chat/completions/"] {
                let config = try #require(
                    APIConfiguration(baseURL: " \(base)\(suffix)\n", model: "  Org/Model_42:latest\t"))
                #expect(config.baseURL == base)
                #expect(config.model == "Org/Model_42:latest")
                #expect(config.isHTTP == base.hasPrefix("http://"))
                #expect(config.endpoint.absoluteString == base + "/chat/completions")
                #expect(APIConfiguration(baseURL: config.baseURL, model: config.model) == config)
            }
        }
        let http = try #require(APIConfiguration(baseURL: "HTTP://Example.invalid", model: "model"))
        #expect(http.isHTTP)
        #expect(http.baseURL == "http://Example.invalid")
    }

    @Test func rejectsAmbiguousAddresses() {
        for address in [
            "", "  ", "example.invalid/v1", "ftp://example.invalid", "https:///v1", "http://:80",
            "https://user@example.invalid", "https://user:pass@example.invalid", "http://@example.invalid",
            "https://example.invalid/v1?foo=bar", "https://example.invalid?", "https://example.invalid/#",
            "https://example.invalid#fragment", "https://example.invalid:0", "http://example.invalid:65536",
            "http://example.invalid:", "http://example.invalid:abc", "https://bad host", "https://example..invalid",
            "http://[xyz]", "http://127.1", "http://999.1.1.1", "http://0x7f.0.0.1", "http://0177.0.0.1",
            "http://example.invalid/a b", "https://example.invalid/v1//", "http://example.invalid/./v1",
            "https://example.invalid/../v1", "http://example.invalid/%2e%2e", "https://example%2Einvalid",
            "https://example.invalid\\@other.invalid", "http://example.invalid/v1\r\nextra",
            "http://example.invalid/chat/completions/chat/completions", "https://example.invalid/chat/completions/v1",
        ] {
            #expect(APIConfiguration(baseURL: address, model: "model") == nil)
        }
    }

    @Test func rejectsMissingOrMultilineModels() {
        for model in ["", "  \n", "prefix\nnext", "model\0name", "a\tb"] {
            #expect(APIConfiguration(baseURL: "https://example.invalid/v1", model: model) == nil)
        }
    }
}
