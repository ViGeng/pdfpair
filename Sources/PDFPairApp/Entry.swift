import AppKit
import PairCore

@main
struct Entry {
  static func main() async {
    let arguments = Array(CommandLine.arguments.dropFirst())
    if arguments.contains("--quick-translate") {
      if let error = await QuickTranslation.run(arguments, workspace: liveModel()) {
        FileHandle.standardError.write(Data((error + "\n").utf8))
        exit(EXIT_FAILURE)
      }
      return
    }
    if arguments.contains(where: { $0.hasPrefix("--demo-pdf") }) {
      guard let demo = diagnosticOptions(arguments), isatty(STDOUT_FILENO) == 0 else {
        exit(EX_USAGE)
      }
      do {
        let output = try await liveEngine().convert(
          Example.document(), target: demo.target, layout: demo.layout, translator: Example(),
          progress: { _ in })
        guard output.warnings.isEmpty, output.pdf.starts(with: Data("%PDF-".utf8)) else {
          exit(EX_DATAERR)
        }
        try FileHandle.standardOutput.write(contentsOf: output.pdf)
        exit(EX_OK)
      } catch { exit(EX_SOFTWARE) }
    }
    runApplication()
  }

  nonisolated static func diagnosticOptions(_ arguments: [String]) -> (
    target: TargetLanguage, layout: ExportLayout
  )? {
    guard arguments.first == "--demo-pdf",
      arguments.count == 2 || (arguments.count == 3 && arguments.last == "--translation-only")
    else { return nil }
    let layout: ExportLayout = arguments.count == 2 ? .sideBySide : .translationOnly
    switch arguments[1] {
    case "zh": return (.chinese, layout)
    case "en": return (.english, layout)
    default: return nil
    }
  }

  @MainActor private static func runApplication() {
    let application = NSApplication.shared
    let delegate = AppDelegate(workspace: liveModel())
    application.delegate = delegate
    application.setActivationPolicy(.regular)
    application.servicesProvider = delegate
    withExtendedLifetime(delegate) { application.run() }
  }
}
