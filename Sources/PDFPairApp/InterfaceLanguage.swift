import Foundation
import PairCore
import PairTransport

extension APIConfiguration {
  var displayOrigin: String {
    guard let url = URLComponents(string: baseURL), let scheme = url.scheme,
      let host = url.percentEncodedHost
    else { return "" }
    return "\(scheme)://\(host)" + (url.port.map { ":\($0)" } ?? "")
  }
}

enum InterfaceLanguage: String, CaseIterable, Sendable {
  case english
  case chinese

  func text(_ english: String, _ chinese: String) -> String {
    self == .english ? english : chinese
  }

  var nativeName: String { text("English", "简体中文") }
  var locale: Locale { Locale(identifier: text("en", "zh-Hans")) }

  func targetName(_ target: TargetLanguage) -> String {
    switch target {
    case .chinese: text("Simplified Chinese", "简体中文")
    case .english: text("English", "英语")
    }
  }

  func layoutName(_ layout: ExportLayout) -> String {
    switch layout {
    case .sideBySide: text("Side by side", "双语对照")
    case .translationOnly: text("Translation only", "仅译文")
    }
  }

  var httpWarning: String {
    text(
      "HTTP is unencrypted. Others could read your API key or change the text in transit.",
      "HTTP 未加密。传输中的 API 密钥可能被窃取，文字也可能被篡改。")
  }
}
