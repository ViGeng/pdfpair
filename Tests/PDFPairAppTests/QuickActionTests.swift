import Foundation
import Testing

@Test(arguments: ["en", "zh"])
func finderQuickAction(_ target: String) throws {
  typealias Fields = [String: Any]
  let name = target == "en" ? "Translate to English" : "Translate to Chinese"
  let chineseName = target == "en" ? "翻译成英语" : "翻译成中文"
  let packaging = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packaging")
  let bundle = packaging.appendingPathComponent("\(name).workflow/Contents")
  func read(_ url: URL) throws -> Fields {
    let data = try Data(contentsOf: url)
    let value = try PropertyListSerialization.propertyList(from: data, format: nil)
    guard let fields = value as? Fields else { throw CocoaError(.propertyListReadCorrupt) }
    return fields
  }

  let info = try read(bundle.appendingPathComponent("Info.plist"))
  #expect(info["CFBundleIdentifier"] as? String == "com.weigeng.pdfpair.translate-\(target)")
  #expect(info["CFBundleName"] as? String == name)
  let service = try #require((info["NSServices"] as? [Fields])?.first)
  #expect(service["NSMessage"] as? String == "runWorkflowAsService")
  #expect((service["NSMenuItem"] as? Fields)?["default"] as? String == name)
  for (locale, title) in [("en", name), ("zh-Hans", chineseName)] {
    let labels = try read(
      bundle.appendingPathComponent("Resources/\(locale).lproj/ServicesMenu.strings"))
    #expect(labels[name] as? String == title)
  }
  #expect(
    (service["NSRequiredContext"] as? Fields)?["NSApplicationIdentifier"] as? String
      == "com.apple.finder")
  #expect(service["NSSendFileTypes"] as? [String] == ["com.adobe.pdf"])
  let workflow = try read(bundle.appendingPathComponent("document.wflow"))
  let metadata = try #require(workflow["workflowMetaData"] as? Fields)
  #expect(metadata["workflowTypeIdentifier"] as? String == "com.apple.Automator.servicesMenu")
  #expect(metadata["presentationMode"] as? Int == 15)
  #expect(metadata["inputTypeIdentifier"] as? String == "com.apple.Automator.fileSystemObject.PDF")
  #expect(metadata["outputTypeIdentifier"] as? String == "com.apple.Automator.nothing")
  let actions = try #require(workflow["actions"] as? [Fields])
  try #require(actions.count == 1)
  let action = try #require(actions[0]["action"] as? Fields)
  #expect(action["BundleIdentifier"] as? String == "com.apple.RunShellScript")
  let parameters = try #require(action["ActionParameters"] as? Fields)
  #expect(parameters["inputMethod"] as? Int == 1)
  try #require(parameters["shell"] as? String == "/bin/bash")
  let script = try #require(parameters["COMMAND_STRING"] as? String)
  let installed = "/Applications/PDFPair.app/Contents/MacOS/PDFPair"
  try #require(script.contains(installed))
  try #require(!script.contains("/usr/bin/open"))
  let isolated = script.replacingOccurrences(of: installed, with: "\"$TEST_BINARY\"")

  let files = FileManager.default
  let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try files.createDirectory(at: folder, withIntermediateDirectories: false)
  defer { try? files.removeItem(at: folder) }
  let pdf = folder.appendingPathComponent("-原件 #1 ' $() \n.PdF")
  let second = folder.appendingPathComponent("Invoice \"two\" [*].pdf")
  let text = folder.appendingPathComponent("other.txt")
  let link = folder.appendingPathComponent("link.pdf")
  for file in [pdf, second, text] { try Data().write(to: file) }
  try files.createSymbolicLink(at: link, withDestinationURL: pdf)

  // Each invocation appends its arguments so the test detects a separate launch per file.
  let stub = folder.appendingPathComponent("PDFPair stub")
  let source = #"""
    #!/bin/bash
    printf '%s\0' "$@" >> "$RECORD"
    if [[ $STATUS != 0 ]]; then
        echo "Translation failed." >&2
    fi
    exit "$STATUS"
    """#
  try Data(source.utf8).write(to: stub)
  try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stub.path)

  func run(_ paths: [String], status: Int = 0) throws -> (
    status: Int32, arguments: String, output: String, error: String
  ) {
    let record = folder.appendingPathComponent(UUID().uuidString)
    try Data().write(to: record)
    let process = Process()
    let output = Pipe()
    let errors = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/bash")
    process.currentDirectoryURL = folder
    process.arguments = ["-c", isolated, "test"] + paths
    process.environment = [
      "TEST_BINARY": stub.path, "RECORD": record.path, "STATUS": String(status),
    ]
    process.standardOutput = output
    process.standardError = errors
    try process.run()
    process.waitUntilExit()
    return (
      process.terminationStatus, try String(contentsOf: record, encoding: .utf8),
      String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
      String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    )
  }

  for paths in [[pdf.path], [pdf.path, second.path]] {
    let result = try run(paths)
    #expect(result.status == 0)
    #expect(
      result.arguments == (["--quick-translate", target] + paths).joined(separator: "\0") + "\0")
    #expect(result.output.isEmpty && result.error.isEmpty)
  }
  for paths in [
    [], [pdf.lastPathComponent], [text.path], ["https://example.org/a.pdf"],
    [text.path + ".pdf"], [pdf.path, text.path], [link.path, pdf.path],
  ] {
    let result = try run(paths)
    #expect(result.status == 64)
    #expect(result.arguments.isEmpty && result.output.isEmpty)
    #expect(result.error.contains("Select one or more"))
    #expect(!result.error.contains(folder.path))
  }

  let failed = try run([pdf.path, second.path], status: 73)
  #expect(failed.status == 73)
  #expect(failed.output.isEmpty)
  #expect(failed.error == "Translation failed.\n")
  try files.removeItem(at: stub)
  let missing = try run([pdf.path])
  #expect(missing.status == 69)
  #expect(missing.arguments.isEmpty && missing.output.isEmpty)
  #expect(missing.error.contains("Install PDFPair"))
  #expect(!missing.error.contains(folder.path))
}
