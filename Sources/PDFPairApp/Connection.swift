import Foundation
import Observation
import PairCore
import PairTransport

@MainActor @Observable
final class Connection {
  enum Action { case save, remove, test }
  var baseURL: String { didSet { status = "" } }
  var modelName: String { didSet { status = "" } }
  var draft = "" { didSet { status = "" } }
  private(set) var status = ""
  private(set) var currentAction: Action?
  var working: Bool { currentAction != nil }
  let workspace: Workspace

  init(_ workspace: Workspace) {
    self.workspace = workspace
    baseURL = workspace.configuration?.baseURL ?? ""
    modelName = workspace.configuration?.model ?? ""
  }

  private var proposed: APIConfiguration? {
    APIConfiguration(baseURL: baseURL, model: modelName)
  }

  var requiresKey: Bool {
    !workspace.hasKey || proposed?.baseURL != workspace.configuration?.baseURL
  }

  var hasChanges: Bool {
    !draft.isEmpty || baseURL != (workspace.configuration?.baseURL ?? "")
      || modelName != (workspace.configuration?.model ?? "")
  }

  var canSave: Bool {
    proposed != nil && (hasChanges || !workspace.remoteAllowed)
      && (!requiresKey || !draft.isEmpty)
  }

  var canTest: Bool { !hasChanges && workspace.hasKey && workspace.configuration != nil }

  var isHTTP: Bool {
    baseURL.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("http://")
  }

  func perform(_ action: Action) async {
    guard !working, !workspace.busy else { return }
    let language = workspace.language
    currentAction = action
    status = ""
    defer { currentAction = nil }
    do {
      switch action {
      case .save:
        guard let configuration = proposed else {
          status = language.text(
            "Enter a valid API base URL and model name.", "请输入有效的 API 基础地址和模型名称。")
          return
        }
        let replacing = !draft.isEmpty
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        if replacing || requiresKey {
          guard !value.isEmpty, value.utf8.allSatisfy({ (33...126).contains($0) }) else {
            status = language.text(
              "Enter a valid API key without spaces or line breaks.", "请输入不含空格或换行的有效密钥。")
            return
          }
          try await workspace.credentials(configuration).save(value)
        }
        workspace.update(configuration, hasKey: true)
        baseURL = configuration.baseURL
        modelName = configuration.model
        status = language.text(
          "Settings saved. The connection has not been tested.", "设置已保存。尚未测试连接。")
      case .remove:
        guard let configuration = workspace.configuration else { return }
        draft = ""
        try await workspace.credentials(configuration).remove()
        workspace.update(configuration, hasKey: false)
        status = language.text(
          "The key for this server was removed from Keychain.", "已从本机钥匙串移除该服务器的密钥。")
      case .test:
        guard canTest, let configuration = workspace.configuration else { return }
        let key = try await workspace.credentials(configuration).read()
        let client = try workspace.client(key, configuration)
        try Task.checkCancellation()
        try await client.testConnection(target: workspace.target)
        status = language.text(
          "The example passed the format, date and amount checks. Verify each translation against the original.",
          "示例译文通过了格式、日期和金额检查。实际翻译仍需核对。")
      }
    } catch {
      switch error {
      case is CancellationError: status = language.text("The test was cancelled.", "已取消测试。")
      case PairError.invalidResponse, PairError.incomplete, PairError.tooLarge:
        status = language.text(
          "The service replied, but the example failed validation. Try again later.",
          "已收到回复，但示例译文未通过检查。请稍后重试。")
      default: status = message(for: error, in: language)
      }
    }
  }
}
