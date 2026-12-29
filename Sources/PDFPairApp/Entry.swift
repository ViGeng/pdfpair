import AppKit
import PairCore

@main
struct Entry {
  static func main() async {
    let arguments = Array(CommandLine.arguments.dropFirst())
    if arguments.contains(where: { $0.hasPrefix("--demo-pdf") }) {
      guard let target = diagnosticTarget(arguments), isatty(STDOUT_FILENO) == 0 else {
        exit(EX_USAGE)
      }
      do {
        let output = try await liveEngine().convert(
          Example.document(), target: target, translator: Example(), progress: { _ in })
        guard output.warnings.isEmpty, output.pdf.starts(with: Data("%PDF-".utf8)) else {
          exit(EX_DATAERR)
        }
        try FileHandle.standardOutput.write(contentsOf: output.pdf)
        exit(EX_OK)
      } catch { exit(EX_SOFTWARE) }
    }
    runApplication()
  }

  nonisolated static func diagnosticTarget(_ arguments: [String]) -> TargetLanguage? {
    guard arguments.count == 2, arguments.first == "--demo-pdf" else { return nil }
    switch arguments.last {
    case "zh": return .chinese
    case "en": return .english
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
