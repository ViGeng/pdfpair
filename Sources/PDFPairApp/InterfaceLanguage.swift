import Foundation
import PairCore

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
      "HTTP is unencrypted. Others could read or change the data. Use only a trusted TUM network or VPN.",
      "HTTP 未加密，数据可能被截取或篡改。请仅在可信的 TUM 内网或 VPN 中使用。")
  }
}
