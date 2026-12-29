import Foundation
import Observation
import PairCore

struct Review: Identifiable {
  let id: UUID
  let input: Source
  let version: FileVersion?
  let target: TargetLanguage
  let destination: Destination
}

@MainActor @Observable
final class Workspace {
  let store: any CredentialStore
  let engine: any PDFEngine
  let client: @Sendable (String) throws -> any ModelClient

  private var revision = UUID()
  private(set) var version: FileVersion?
  private(set) var needsCredential = false
  private(set) var source: Source?
  private(set) var directory: URL?
  var target = TargetLanguage.chinese {
    didSet { if oldValue != target { clearResult() } }
  }
  private(set) var progress: PairProgress?
  private(set) var result: URL?
  private(set) var warnings = [String]()
  private(set) var failure: String?
  private(set) var notice: String?
  private(set) var isCancelling = false
  private(set) var running: Task<Void, Never>?
  private var current = UUID()
  var busy: Bool { running != nil }

  init(
    engine: any PDFEngine, store: any CredentialStore,
    client: @escaping @Sendable (String) throws -> any ModelClient
  ) {
    self.engine = engine
    self.store = store
    self.client = client
  }

  private func clearResult() {
    revision = UUID()
    needsCredential = false
    result = nil
    warnings = []
    failure = nil
    notice = nil
    progress = nil
  }

  func select(_ urls: [URL]) {
    guard !busy else { return }
    do { choose(try Source.selected(urls)) } catch {
      reset()
      failure = message(for: error)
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
        failure = message(for: error)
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
        id: revision, input: source, version: version, target: target,
        destination: try Destination(directory))
    } catch {
      if case AppFailure.changed = error { reset() }
      failure = message(for: error)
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

  func confirmed(_ review: Review) {
    guard case .file = review.input else { return }
    perform(review)
  }

  private func perform(_ review: Review) {
    guard !busy else { return }
    guard revision == review.id, source == review.input, version == review.version,
      target == review.target, directory == review.destination.url
    else {
      failure = "选择已改变。请核对文件、语言和保存位置，再重新确认。"
      return
    }
    let input = review.input
    clearResult()
    let id = UUID()
    current = id
    running = Task { [self, target] in
      defer {
        running = nil
        isCancelling = false
      }
      do {
        let data = try await input.read(version: review.version)
        guard (try? Destination(review.destination.url)) == review.destination else {
          failure = "保存文件夹已改变或无法访问。请重新选择保存位置并确认。"
          directory = nil
          return
        }
        guard self.target == review.target else { throw AppFailure.changed }
        try Task.checkCancellation()
        let translator: any Translator
        switch input {
        case .example: translator = Example()
        case .file: translator = try client(try await store.read())
        }
        try Task.checkCancellation()
        let output = try await engine.convert(data, target: target, translator: translator) {
          [weak self] value in
          Task { @MainActor in
            guard let self, self.busy, self.current == id else { return }
            self.progress = value
          }
        }
        result = try await Output.publish(
          output.pdf, in: review.destination, source: input, target: target)
        warnings = output.warnings
      } catch {
        if error is CancellationError || Task.isCancelled {
          notice = "已取消，未保存新文件。"
        } else {
          if case AppFailure.changed = error {
            if case .file(let url) = input, let original = review.version,
              let current = try? FileVersion.selected(url), original != current,
              original.canReview(current)
            {
              failure = "确认后文件属性有变化，尚未发送。请点「重试」重新确认。"
              return
            }
            source = nil
            version = nil
            directory = nil
          }
          if case AppFailure.credentialMissing = error { needsCredential = true }
          failure = message(for: error)
        }
      }
    }
  }
}

func message(for error: Error) -> String {
  switch error {
  case AppFailure.changed: "无法确认原件仍是所选版本。请重新选择 PDF 并确认。"
  case AppFailure.selection: "请一次选择一个本地 PDF 文件。"
  case AppFailure.source: "无法读取原件。请确认文件已下载，并允许读取。"
  case AppFailure.output: "无法保存。请检查剩余空间，或换一个有写入权限的文件夹。"
  case AppFailure.example: "示例内容与预译文本不匹配。请检查应用版本。"
  case AppFailure.credentialMissing: "请先打开「连接设置」，保存 TUM API 密钥。"
  case AppFailure.credentialAccess: "无法访问钥匙串。请解锁本机钥匙串并允许 PDFPair 访问后重试。"
  case PairError.unauthorized: "认证失败。请在「连接设置」中替换密钥，确认你有使用权限。"
  case PairError.unreachable: "无法连接 TUM 服务。请检查内网或 VPN，并确认服务正在运行。"
  case PairError.timedOut: "连接超时。请检查网络或稍后重试。"
  case PairError.rateLimited, PairError.server: "服务暂时不可用。请稍后重试。"
  case PairError.invalidPDF: "无法打开此 PDF。请检查文件是否完整。"
  case PairError.lockedPDF: "文件受保护。请先使用有权读取的未加密副本。"
  case PairError.noText: "未找到可翻译的文字。请先检查 PDF 是否包含可读文字。"
  case PairError.incomplete: "译文不完整。请检查原件中的文字能否选中，再重试。"
  case PairError.invalidResponse: "译文格式或关键信息未通过检查。请重试，或拆分文档后再试。"
  case PairError.renderFailed: "无法生成完整 PDF。请检查原件或分成较小的文件重试。"
  case PairError.tooLarge: "文件、段落过大或回复被截断。请拆分后重试（最多 64 MiB、300 页）。"
  case PairError.unavailable: "开发版本尚未接入此功能。"
  default: "操作未完成。请检查文件和连接后重试。"
  }
}

@MainActor @Observable
final class Connection {
  enum Action { case save, remove, test }
  var draft = ""
  var status = ""
  private(set) var currentAction: Action?
  var working: Bool { currentAction != nil }
  let workspace: Workspace

  init(_ workspace: Workspace) { self.workspace = workspace }

  func perform(_ action: Action) async {
    guard !working else { return }
    currentAction = action
    status = ""
    defer { currentAction = nil }
    do {
      switch action {
      case .save:
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else {
          status = "请输入不含空格或换行的有效密钥。"
          return
        }
        try await workspace.store.save(value)
        status = "已保存到本机钥匙串。尚未测试连接。"
      case .remove:
        draft = ""
        try await workspace.store.remove()
        status = "本机钥匙串中已无 PDFPair 密钥。"
      case .test:
        let client = try workspace.client(try await workspace.store.read())
        try Task.checkCancellation()
        try await client.testConnection(target: workspace.target)
        status = "示例译文通过了格式、日期和金额检查。实际翻译仍需核对。"
      }
    } catch {
      switch error {
      case is CancellationError: status = "已取消测试。"
      case PairError.invalidResponse, PairError.incomplete, PairError.tooLarge:
        status = "已收到回复，但示例译文未通过检查。请稍后重试。"
      default: status = message(for: error)
      }
    }
  }
}
