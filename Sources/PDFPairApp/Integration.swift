import Foundation
import PairCore
import PairPDF
import PairTransport

@MainActor
func liveModel() -> Workspace {
  let preferences = UserDefaults.standard
  let legacyServer = preferences.data(forKey: "legacyCredentialServer")
  return Workspace(
    engine: liveEngine(), preferences: preferences,
    credentials: { LocalCredentials(baseURL: $0.baseURL, legacyServer: legacyServer) },
    client: { key, configuration in
      // Only a migrated build 9 connection used this provider-specific request field.
      let legacy =
        configuration.model == "qwen4"
        && LocalCredentials.serverID(configuration.baseURL) == legacyServer
      return TUMClient(apiKey: key, configuration: configuration, legacyTemplate: legacy)
    })
}

extension Workspace {
  convenience init(
    engine: any PDFEngine, preferences: UserDefaults,
    credentials: @escaping (APIConfiguration) -> any CredentialStore,
    client: @escaping @Sendable (String, APIConfiguration) throws -> any ModelClient
  ) {
    let saved = preferences.dictionary(forKey: "translationConnection")
    let configuration = APIConfiguration(
      baseURL: saved?["baseURL"] as? String ?? "", model: saved?["model"] as? String ?? "")
    self.init(
      engine: engine, credentials: credentials, preferences: preferences,
      configuration: configuration, hasKey: saved?["hasKey"] as? Bool == true, client: client)
  }
}

func liveEngine() -> any PDFEngine { DocumentEngine() }
