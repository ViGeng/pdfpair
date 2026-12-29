import Foundation
import Network

package struct APIConfiguration: Equatable, Sendable {
    package let baseURL: String
    package let model: String
    let endpoint: URL

    package var isHTTP: Bool { endpoint.scheme == "http" }

    package init?(baseURL: String, model: String) {
        let address = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty, model.rangeOfCharacter(from: .controlCharacters) == nil,
            !address.contains("%"),
            let parts = URLComponents(string: address, encodingInvalidCharacters: false),
            let scheme = parts.scheme, ["http", "https"].contains(scheme.lowercased()),
            let host = parts.host, Self.validHost(host),
            parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil
        else { return nil }

        // Reconstruct the authority so Foundation and libcurl cannot interpret an ambiguous port differently.
        var authority = host
        if let port = parts.port {
            guard (1...65535).contains(port) else { return nil }
            authority += ":\(port)"
        }
        var path = parts.percentEncodedPath
        guard address == "\(scheme)://\(authority)\(path)", !path.contains("//"),
            !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
        else { return nil }
        if path.hasSuffix("/") { path.removeLast() }
        let suffix = "/chat/completions"
        if path.hasSuffix(suffix) { path.removeLast(suffix.count) }
        guard !path.contains(suffix + "/"), !path.hasSuffix(suffix) else { return nil }
        let base = "\(scheme.lowercased())://\(authority)\(path)"
        guard let endpoint = URL(string: base + suffix, encodingInvalidCharacters: false) else { return nil }
        self.baseURL = base
        self.model = model
        self.endpoint = endpoint
    }

    private static func validHost(_ host: String) -> Bool {
        if host.hasPrefix("[") && host.hasSuffix("]") {
            return IPv6Address(String(host.dropFirst().dropLast())) != nil
        }
        guard host.utf8.count <= 253,
            host.wholeMatch(of: /[a-zA-Z0-9.-]+/) != nil
        else { return false }
        if let address = IPv4Address(host) {
            return address.rawValue.map(String.init).joined(separator: ".") == host
        }
        guard !host.allSatisfy({ $0.isNumber || $0 == "." }) else { return false }
        return host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy {
            (1...63).contains($0.count) && !$0.hasPrefix("-") && !$0.hasSuffix("-")
        }
    }
}
