import Foundation
import Testing

@Test func finderAndNetworkDeclarations() throws {
  let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  let data = try Data(contentsOf: source.appendingPathComponent("Packaging/Info.plist"))
  typealias Fields = [String: Any]
  let info = try #require(
    PropertyListSerialization.propertyList(from: data, format: nil) as? Fields)
  let service = try #require((info["NSServices"] as? [Fields])?.first)
  #expect(service["NSMessage"] as? String == "translatePDF")
  #expect(service["NSPortName"] as? String == info["CFBundleExecutable"] as? String)
  #expect(service["NSSendTypes"] as? [String] == ["public.file-url"])
  #expect(service["NSSendFileTypes"] as? [String] == ["com.adobe.pdf"])
  let document = try #require((info["CFBundleDocumentTypes"] as? [Fields])?.first)
  #expect(document["LSHandlerRank"] as? String == "Alternate")
  #expect(document["LSItemContentTypes"] as? [String] == ["com.adobe.pdf"])
  #expect(info["NSAppTransportSecurity"] == nil)
}
