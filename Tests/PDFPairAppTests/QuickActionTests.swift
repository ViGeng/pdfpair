import Foundation
import Testing

@Test func finderQuickAction() throws {
  typealias Fields = [String: Any]
  let packaging = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Packaging")
  let bundle = packaging.appendingPathComponent("Translate PDF.workflow/Contents")
  func read(_ url: URL) throws -> Fields {
    let data = try Data(contentsOf: url)
    let value = try PropertyListSerialization.propertyList(from: data, format: nil)
    guard let fields = value as? Fields else { throw CocoaError(.propertyListReadCorrupt) }
    return fields
  }

  let info = try read(bundle.appendingPathComponent("Info.plist"))
  let service = try #require((info["NSServices"] as? [Fields])?.first)
  #expect(service["NSMessage"] as? String == "runWorkflowAsService")
  #expect((service["NSMenuItem"] as? Fields)?["default"] as? String == "Translate PDF")
  #expect(
    (service["NSRequiredContext"] as? Fields)?["NSApplicationIdentifier"] as? String
      == "com.apple.finder")
  #expect(service["NSSendFileTypes"] as? [String] == ["com.adobe.pdf"])
  let workflow = try read(bundle.appendingPathComponent("document.wflow"))
  let metadata = try #require(workflow["workflowMetaData"] as? Fields)
  #expect(metadata["workflowTypeIdentifier"] as? String == "com.apple.Automator.servicesMenu")
  #expect(metadata["presentationMode"] as? Int == 15)
  #expect(metadata["inputTypeIdentifier"] as? String == "com.apple.Automator.fileSystemObject.PDF")
  let actions = try #require(workflow["actions"] as? [Fields])
  try #require(actions.count == 1)
  let action = try #require(actions[0]["action"] as? Fields)
  #expect(action["BundleIdentifier"] as? String == "com.apple.RunShellScript")
  let parameters = try #require(action["ActionParameters"] as? Fields)
  #expect(parameters["inputMethod"] as? Int == 1)
  try #require(parameters["shell"] as? String == "/bin/bash")
  let script = try #require(parameters["COMMAND_STRING"] as? String)
  try #require(script.contains("/usr/bin/open"))

  // The stub records each argument separately and never opens a real application.
  func run(_ paths: [String], openerStatus: Int = 0) throws -> (Int32, String, String) {
    let process = Process()
    let output = Pipe()
    let errors = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/bash")
    let stub = "record_open() { printf '%s\\0' \"$@\"; return \(openerStatus); }\n"
    process.arguments =
      ["-c", stub + script.replacingOccurrences(of: "/usr/bin/open", with: "record_open"), "test"]
      + paths
    process.environment = [:]
    process.standardOutput = output
    process.standardError = errors
    try process.run()
    process.waitUntilExit()
    return (
      process.terminationStatus,
      String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
      String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    )
  }

  let files = FileManager.default
  let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try files.createDirectory(at: folder, withIntermediateDirectories: false)
  defer { try? files.removeItem(at: folder) }
  let pdf = folder.appendingPathComponent("-原件 #1 ' $() \n.PdF")
  let text = folder.appendingPathComponent("other.txt")
  try Data().write(to: pdf)
  try Data().write(to: text)
  let app = try read(packaging.appendingPathComponent("Info.plist"))
  let identifier = try #require(app["CFBundleIdentifier"] as? String)
  let (status, arguments, error) = try run([pdf.path])
  #expect(status == 0)
  #expect(arguments == "-b\0\(identifier)\0\(pdf.path)\0")
  #expect(error.isEmpty)
  for paths in [
    [], [pdf.path, pdf.path], [text.path], ["https://example.org/a.pdf"], [text.path + ".pdf"],
  ] {
    let (status, arguments, error) = try run(paths)
    #expect(status != 0)
    #expect(arguments.isEmpty)
    #expect(error.contains("Select one"))
  }
  let (failed, _, message) = try run([pdf.path], openerStatus: 1)
  #expect(failed != 0)
  #expect(message.contains("Install and launch PDFPair"))
}
