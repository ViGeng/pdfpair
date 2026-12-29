import Darwin
import Foundation
import PairCore

@MainActor
enum QuickTranslation {
  private struct Identity: Hashable {
    let device: dev_t
    let inode: ino_t
  }

  private struct Input {
    let url: URL
    let version: FileVersion
    let destination: Destination
  }

  static func run(_ arguments: [String], workspace: Workspace) async -> String? {
    let language = workspace.language
    let invalid = language.text(
      "Choose English or Chinese and select one or more local PDFs.", "请选择英语或中文，并选择至少一份本地 PDF。")
    guard arguments.count >= 3, arguments[0] == "--quick-translate" else { return invalid }
    let target: TargetLanguage
    switch arguments[1] {
    case "en": target = .english
    case "zh": target = .chinese
    default: return invalid
    }
    let denied = message(for: ReviewFailure.permissionRequired, in: language)
    guard workspace.remoteAllowed else { return denied }
    guard !workspace.busy else {
      return language.text("PDFPair is busy. Try again later.", "PDFPair 正忙，请稍后重试。")
    }

    // Validate the entire selection before opening the first PDF. Pin each source and output folder.
    var paths = Set<String>()
    var identities = Set<Identity>()
    var inputs = [Result<Input, Error>]()
    for (offset, path) in arguments.dropFirst(2).enumerated() {
      let ordinal = offset + 1
      let unsupported = language.text(
        "Select a regular local PDF for item \(ordinal).", "请为第 \(ordinal) 项选择本地 PDF 文件，不能使用链接。")
      let duplicate = language.text(
        "Item \(ordinal) repeats a previous PDF.", "第 \(ordinal) 项与前面选择的 PDF 重复。")
      guard path.hasPrefix("/"), !path.hasSuffix("/"), !path.utf8.contains(0),
        !path.contains("//"), !path.contains("/./"), !path.contains("/../")
      else { return unsupported }
      let url = URL(fileURLWithPath: path, isDirectory: false)
      guard url.pathExtension.lowercased() == "pdf" else { return unsupported }
      guard paths.insert(path).inserted else { return duplicate }
      var info = stat()
      guard lstat(url.path, &info) == 0 else {
        inputs.append(.failure(AppFailure.source))
        continue
      }
      guard info.st_mode & S_IFMT == S_IFREG else { return unsupported }
      let identity = Identity(device: info.st_dev, inode: info.st_ino)
      guard identities.insert(identity).inserted else { return duplicate }
      do {
        guard try url.resourceValues(forKeys: [.volumeIsLocalKey]).volumeIsLocal == true else {
          return unsupported
        }
        let version = try FileVersion.selected(url)
        guard version.device == identity.device, version.inode == identity.inode else {
          throw AppFailure.changed
        }
        guard version.size <= Source.limit else { throw PairError.tooLarge }
        let destination = try Destination(url.deletingLastPathComponent())
        inputs.append(.success(Input(url: url, version: version, destination: destination)))
      } catch {
        inputs.append(.failure(error))
      }
    }

    workspace.target = target
    var failed = 0
    var first: String?
    for (offset, input) in inputs.enumerated() {
      guard workspace.remoteAllowed else { return denied }
      if Task.isCancelled { return language.text("Translation was cancelled.", "已取消翻译。") }
      if let reason = await translate(input, workspace: workspace) {
        failed += 1
        if first == nil {
          first = language.text(
            "PDF \(offset + 1) failed. \(reason)", "第 \(offset + 1) 份 PDF 翻译失败。\(reason)")
        }
      }
    }
    guard let first, failed > 1 else { return first }
    return language.text("\(failed) PDFs failed. \(first)", "共有 \(failed) 份 PDF 翻译失败。\(first)")
  }

  private static func translate(
    _ input: Result<Input, Error>, workspace: Workspace
  ) async -> String? {
    do {
      let file = try input.get()
      workspace.choose(.file(file.url))
      guard let review = workspace.review(), review.version == file.version else {
        throw AppFailure.changed
      }
      guard review.destination == file.destination else { throw ReviewFailure.folderChanged }
      workspace.confirmed(review)
      await workspace.running?.value
      if workspace.result != nil { return nil }
      return workspace.failure ?? workspace.notice
        ?? message(for: PairError.incomplete, in: workspace.language)
    } catch {
      return message(for: error, in: workspace.language)
    }
  }
}
