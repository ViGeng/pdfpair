import CryptoKit
import Foundation
import Security

protocol CredentialStore: Sendable {
  func read() async throws -> String
  func save(_ value: String) async throws
  func remove() async throws
}

enum AppFailure: Error {
  case credentialMissing, credentialAccess, source, output, example, selection, changed
}

/// The app never probes the Keychain on launch. Only explicit user actions reach this actor.
actor LocalCredentials: CredentialStore {
  private let account: String

  static func serverID(_ baseURL: String) -> Data {
    Data(SHA256.hash(data: Data(baseURL.utf8)))
  }

  init(baseURL: String, legacyServer: Data?) {
    let identity = Self.serverID(baseURL)
    // Build 9 stored its only credential under a fixed service and account.
    account = identity == legacyServer ? "qwen4" : identity.base64EncodedString()
  }

  private var item: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.weigeng.pdfpair.tum",
      kSecAttrAccount as String: account,
      kSecAttrSynchronizable as String: false,
    ]
  }

  func read() throws -> String {
    var query = item
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { throw AppFailure.credentialMissing }
    guard status == errSecSuccess, let data = result as? Data,
      let value = String(data: data, encoding: .utf8), !value.isEmpty
    else {
      throw AppFailure.credentialAccess
    }
    return value
  }

  func save(_ value: String) throws {
    let changes = [kSecValueData as String: Data(value.utf8)]
    var status = SecItemUpdate(item as CFDictionary, changes as CFDictionary)
    if status == errSecItemNotFound {
      var addition = item
      addition[kSecAttrLabel as String] = "PDFPair API key"
      addition[kSecValueData as String] = Data(value.utf8)
      status = SecItemAdd(addition as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw AppFailure.credentialAccess }
  }

  func remove() throws {
    let status = SecItemDelete(item as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw AppFailure.credentialAccess
    }
  }
}
