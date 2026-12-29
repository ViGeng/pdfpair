import CryptoKit
import Foundation
import PairCore
import PairTransport
import Testing

@testable import PDFPairApp

@MainActor
struct ConnectionUpgradeTests {
  @Test func upgradeAndFinderKeepSavedSettingsWithoutLoadingTheKeyAtLaunch() async throws {
    let suite = "PDFPairUpgrade.\(UUID().uuidString)"
    let prefs = try #require(UserDefaults(suiteName: suite))
    defer { prefs.removePersistentDomain(forName: suite) }
    let f = try Fixture()
    defer { try? f.clean() }

    func launch() throws -> Workspace {
      Workspace(
        engine: StubEngine(), preferences: try #require(UserDefaults(suiteName: suite)),
        credentials: { _ in f.store },
        client: { [client = f.client] key, config in
          #expect(key == "fixture-only")
          #expect(config == testConfiguration)
          return client
        })
    }

    let original = try launch()
    let form = Connection(original)
    #expect(form.baseURL.isEmpty && form.modelName.isEmpty && form.draft.isEmpty)
    #expect(!original.remoteAllowed && !form.canSave && !form.canTest)
    original.remoteAllowed = true
    #expect(!original.remoteAllowed)
    original.layout = .sideBySide
    original.language = .chinese
    form.baseURL = testConfiguration.baseURL + "/chat/completions"
    form.modelName = "  " + testConfiguration.model + " "
    #expect(!form.canSave)
    form.draft = "fixture-only"
    #expect(form.canSave)
    await form.perform(.save)
    #expect(form.draft.isEmpty && form.canTest && !form.hasChanges)
    let values = try #require(prefs.persistentDomain(forName: suite))
    #expect(!String(describing: values).contains("fixture-only"))
    #expect(
      Set(values.keys) == [
        "translationConnection", "exportLayout", "interfaceLanguage", "approvedTranslationService",
      ])

    let upgraded = try launch()
    #expect(upgraded.configuration == testConfiguration)
    #expect(upgraded.remoteAllowed && upgraded.hasKey)
    #expect(upgraded.layout == .sideBySide && upgraded.language == .chinese)
    #expect(Connection(upgraded).draft.isEmpty)
    #expect(await f.store.reads == 0)
    #expect(await f.client.requests == 0)
    let args = ["--quick-translate", "en", f.url.path]
    #expect(await QuickTranslation.run(args, workspace: upgraded) == nil)
    #expect(upgraded.result?.lastPathComponent == "Zahlungshinweis - en.pdf")
    #expect(await f.store.reads == 1)
    original.remoteAllowed = false
    #expect(!upgraded.remoteAllowed)
    let relaunched = try launch()
    #expect(!relaunched.remoteAllowed && relaunched.hasKey)
    #expect(await QuickTranslation.run(args, workspace: relaunched) != nil)
    #expect(await f.store.reads == 1)
  }

  @Test func changedServerCannotReuseThePreviousKey() async throws {
    let suite = "PDFPairServer.\(UUID().uuidString)"
    let prefs = try #require(UserDefaults(suiteName: suite))
    defer { prefs.removePersistentDomain(forName: suite) }
    let old = MemoryStore()
    let new = MemoryStore()
    let client = StubClient()
    let model = Workspace(
      engine: StubEngine(), preferences: prefs,
      credentials: { $0.baseURL == testConfiguration.baseURL ? old : new },
      client: { key, config in
        #expect(key == "fixture-new")
        #expect(config.model == "second" && config.baseURL == "https://other.example.org/v1")
        return client
      })
    let form = Connection(model)
    form.baseURL = testConfiguration.baseURL
    form.modelName = testConfiguration.model
    form.draft = "fixture-old"
    await form.perform(.save)
    #expect(await old.value == "fixture-old")
    let prior = prefs.data(forKey: "approvedTranslationService")
    form.modelName = "second"
    #expect(!form.requiresKey && form.canSave && !form.canTest)
    await form.perform(.save)
    #expect(model.configuration?.model == "second" && model.remoteAllowed)
    #expect(prior != prefs.data(forKey: "approvedTranslationService"))
    #expect(await old.value == "fixture-old")
    form.baseURL = "https://other.example.org/v1"
    #expect(form.requiresKey && !form.canSave && !form.canTest)
    await form.perform(.test)
    await form.perform(.save)
    #expect(model.configuration?.baseURL == testConfiguration.baseURL)
    #expect(await old.reads == 0)
    #expect(await new.value == nil)
    form.draft = "fixture-new"
    #expect(form.canSave)
    await form.perform(.save)
    await form.perform(.test)
    #expect(await client.tests == 1)
    #expect(await new.reads == 1)
    await form.perform(.remove)
    #expect(!model.hasKey && !model.remoteAllowed && !form.canTest)
    #expect(await new.value == nil)
    #expect(await old.value == "fixture-old")
    let later = Workspace(
      engine: StubEngine(), preferences: prefs, credentials: { _ in new },
      client: { _, _ in client })
    #expect(!later.hasKey && !later.remoteAllowed)
    #expect(later.configuration == model.configuration)
  }

  @Test func buildNinePermissionMatchesOnlyItsOriginalServerAndModel() throws {
    let suite = "PDFPairLegacy.\(UUID().uuidString)"
    let prefs = try #require(UserDefaults(suiteName: suite))
    defer { prefs.removePersistentDomain(forName: suite) }
    let address = "http://legacy.example.org/v1"
    let model = "qwen4"
    let prior = Data(SHA256.hash(data: Data((address + "\n" + model).utf8)))
    prefs.set(prior, forKey: "approvedTranslationService")
    func launch() -> Workspace {
      Workspace(
        engine: StubEngine(), preferences: prefs, credentials: { _ in MemoryStore() },
        client: { _, _ in StubClient() })
    }
    #expect(!launch().remoteAllowed)
    prefs.set(
      ["baseURL": address, "model": model, "hasKey": true], forKey: "translationConnection")
    #expect(launch().remoteAllowed)
    prefs.set(
      ["baseURL": "https://other.example.org", "model": model, "hasKey": true],
      forKey: "translationConnection")
    #expect(!launch().remoteAllowed)
    prefs.set(
      ["baseURL": address, "model": "changed", "hasKey": true], forKey: "translationConnection")
    #expect(!launch().remoteAllowed)
    prefs.set(
      ["baseURL": "file:///tmp", "model": model, "hasKey": true], forKey: "translationConnection")
    #expect(launch().configuration == nil && !launch().remoteAllowed)
  }
}
