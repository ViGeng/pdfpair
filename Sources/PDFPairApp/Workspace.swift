import CryptoKit
import Foundation
import Observation
import PairCore
import PairTransport

struct Review {
  let id: UUID
  let input: Source
  let version: FileVersion?
  let target: TargetLanguage
  let layout: ExportLayout
  let destination: Destination
}

@MainActor @Observable
final class Workspace {
  let engine: any PDFEngine
  let credentials: (APIConfiguration) -> any CredentialStore
  let client: @Sendable (String, APIConfiguration) throws -> any ModelClient
  private let preferences: UserDefaults?
  private static let languageKey = "interfaceLanguage"
  private static let layoutKey = "exportLayout"
  private static let permissionKey = "approvedTranslationService"
  private(set) var configuration: APIConfiguration?
  private(set) var hasKey: Bool

  private var serviceID: Data? {
    guard let configuration else { return nil }
    return Data(SHA256.hash(data: Data((configuration.baseURL + "\n" + configuration.model).utf8)))
  }

  private var sessionAllowed = false
  var remoteAllowed: Bool {
    get {
      // Re-read shared preferences so a running Finder batch sees revocation.
      guard hasKey, let serviceID else { return false }
      let allowed = sessionAllowed
      guard let preferences else { return allowed }
      return preferences.data(forKey: Self.permissionKey) == serviceID
    }
    set {
      guard !busy else { return }
      if newValue {
        guard hasKey, let serviceID else { return }
        preferences?.set(serviceID, forKey: Self.permissionKey)
      } else {
        preferences?.removeObject(forKey: Self.permissionKey)
      }
      sessionAllowed = newValue
      revision = UUID()
      if problem as? ReviewFailure == .permissionRequired { problem = nil }
    }
  }
  @ObservationIgnored var onLanguageChange: ((InterfaceLanguage) -> Void)?
  var language: InterfaceLanguage {
    didSet {
      guard oldValue != language else { return }
      preferences?.set(language.rawValue, forKey: Self.languageKey)
      onLanguageChange?(language)
    }
  }

  private(set) var revision = UUID()
  private(set) var version: FileVersion?
  private(set) var needsCredential = false
  private(set) var source: Source?
  private(set) var directory: URL?
  var target = TargetLanguage.chinese {
    didSet { if oldValue != target { clearResult() } }
  }
  private var selectedLayout: ExportLayout
  var layout: ExportLayout {
    get { selectedLayout }
    set {
      guard !busy, newValue != selectedLayout else { return }
      selectedLayout = newValue
      preferences?.set(
        newValue == .sideBySide ? "sideBySide" : "translationOnly", forKey: Self.layoutKey)
      clearResult()
    }
  }
  private(set) var progress: PairProgress?
  private(set) var result: URL?
  private var renderingWarnings = [ConversionWarning]()
  var warnings: [String] { renderingWarnings.map { $0.message(in: language) } }
  private var problem: Error?
  var failure: String? { problem.map { message(for: $0, in: language) } }
  private var cancelled = false
  var notice: String? {
    cancelled ? language.text("Cancelled. No new file was saved.", "已取消，未保存新文件。") : nil
  }
  private var rejectedWhileBusy = false
  var intakeNotice: String? {
    guard rejectedWhileBusy else { return nil }
    return language.text(
      "PDFPair is busy. Open the other PDF again when this task finishes.",
      "PDFPair 正在处理文件，请稍后重新打开另一份 PDF。")
  }
  private(set) var isCancelling = false
  private(set) var running: Task<Void, Never>?
  private var current = UUID()
  var busy: Bool { running != nil }

  init(
    engine: any PDFEngine, credentials: @escaping (APIConfiguration) -> any CredentialStore,
    preferences: UserDefaults?, configuration: APIConfiguration?, hasKey: Bool = true,
    client: @escaping @Sendable (String, APIConfiguration) throws -> any ModelClient
  ) {
    self.engine = engine
    self.credentials = credentials
    self.client = client
    self.preferences = preferences
    self.configuration = configuration
    self.hasKey = hasKey && configuration != nil
    selectedLayout =
      preferences?.string(forKey: Self.layoutKey) == "sideBySide" ? .sideBySide : .translationOnly
    language =
      preferences?.string(forKey: Self.languageKey)
      .flatMap(InterfaceLanguage.init(rawValue:)) ?? .english
  }

  func update(_ configuration: APIConfiguration, hasKey: Bool) {
    remoteAllowed = false
    self.configuration = configuration
    self.hasKey = hasKey
    preferences?.set(
      ["baseURL": configuration.baseURL, "model": configuration.model, "hasKey": hasKey],
      forKey: "translationConnection")
    clearResult()
    if hasKey { remoteAllowed = true }
  }

  private func clearResult() {
    revision = UUID()
    needsCredential = false
    result = nil
    renderingWarnings = []
    problem = nil
    cancelled = false
    progress = nil
  }

  func select(_ urls: [URL]) {
    guard !busy else {
      rejectedWhileBusy = true
      return
    }
    do { choose(try Source.selected(urls)) } catch {
      reset()
      problem = error
    }
  }

  func reset() {
    guard !busy else { return }
    clearResult()
    directory = nil
    version = nil
    source = nil
  }

  func choose(_ input: Source) {
    guard !busy else { return }
    clearResult()
    version = nil
    if case .file(let url) = input {
      do {
        let selected = try FileVersion.selected(url)
        guard selected.size <= Source.limit else { throw PairError.tooLarge }
        version = selected
      } catch {
        reset()
        problem = error
        return
      }
    }
    source = input
    directory = input.folder
  }

  func saveIn(_ url: URL) {
    guard !busy else { return }
    clearResult()
    directory = url
  }

  func settingsClosed() {
    if needsCredential { clearResult() }
  }

  func cancel() {
    guard let running else { return }
    isCancelling = true
    running.cancel()
  }

  func review() -> Review? {
    guard !busy, let source, let directory else { return nil }
    do {
      if case .file(let url) = source {
        let current = try FileVersion.selected(url)
        guard version?.canReview(current) == true else { throw AppFailure.changed }
        version = current
      }
      return Review(
        id: revision, input: source, version: version, target: target, layout: layout,
        destination: try Destination(directory))
    } catch {
      if case AppFailure.changed = error { reset() }
      problem = error
      return nil
    }
  }

  @discardableResult
  func chooseDestination(_ picker: () -> URL?) -> Bool {
    guard !busy, source != nil else { return false }
    let before = revision
    // A modal panel can dispatch a Finder open before returning to us.
    guard let folder = picker(), !busy, revision == before else { return false }
    saveIn(folder)
    return true
  }

  func startExample(chooseFolder: () -> URL?) {
    guard !busy, source == .example else { return }
    if directory == nil && !chooseDestination(chooseFolder) { return }
    guard let review = review(), review.input == .example else { return }
    perform(review)
  }

  func startTranslation() {
    guard let request = review() else { return }
    confirmed(request)
  }

  func confirmed(_ review: Review) {
    guard case .file = review.input else { return }
    guard remoteAllowed else {
      problem = ReviewFailure.permissionRequired
      return
    }
    perform(review)
  }

  private func perform(_ review: Review) {
    guard !busy else { return }
    guard revision == review.id, source == review.input, version == review.version,
      target == review.target, layout == review.layout, directory == review.destination.url
    else {
      problem = ReviewFailure.selectionChanged
      return
    }
    let input = review.input
    clearResult()
    let id = UUID()
    current = id
    running = Task { [self] in
      defer {
        running = nil
        isCancelling = false
        rejectedWhileBusy = false
      }
      do {
        let data = try await input.read(version: review.version)
        guard (try? Destination(review.destination.url)) == review.destination else {
          problem = ReviewFailure.folderChanged
          directory = nil
          return
        }
        guard self.target == review.target else { throw AppFailure.changed }
        try Task.checkCancellation()
        let translator: any Translator
        switch input {
        case .example: translator = Example()
        case .file:
          guard remoteAllowed, let configuration else { throw ReviewFailure.permissionRequired }
          let remote = try client(try await credentials(configuration).read(), configuration)
          guard remoteAllowed else { throw ReviewFailure.permissionRequired }
          translator = remote
        }
        try Task.checkCancellation()
        let output = try await engine.convert(
          data, target: review.target, layout: review.layout, translator: translator
        ) {
          [weak self] value in
          Task { @MainActor in
            guard let self, self.busy, self.current == id else { return }
            self.progress = value
          }
        }
        result = try await Output.publish(
          output.pdf, in: review.destination, source: input, target: review.target,
          layout: review.layout, language: language)
        renderingWarnings = output.warnings
      } catch {
        if error is CancellationError || Task.isCancelled {
          cancelled = true
        } else {
          if case AppFailure.changed = error {
            if case .file(let url) = input, let original = review.version,
              let current = try? FileVersion.selected(url), original != current,
              original.canReview(current)
            {
              problem = ReviewFailure.metadataChanged
              return
            }
            source = nil
            version = nil
            directory = nil
          }
          if case AppFailure.credentialMissing = error { needsCredential = true }
          problem = error
        }
      }
    }
  }
}
