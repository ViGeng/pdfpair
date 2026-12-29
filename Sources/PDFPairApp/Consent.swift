import PairCore
import PairTransport
import SwiftUI

struct HTTPWarning: View {
  let language: InterfaceLanguage

  var body: some View {
    Label {
      Text(language.httpWarning)
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
    }
    .font(.callout).fixedSize(horizontal: false, vertical: true)
  }
}

struct ConsentSheet: View {
  let configuration: APIConfiguration
  let target: TargetLanguage
  let language: InterfaceLanguage
  let confirm: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Label(
        language.text("Test the connection?", "测试翻译连接？"),
        systemImage: "network"
      )
      .font(.title2.bold())
      VStack(alignment: .leading, spacing: 5) {
        Text(configuration.displayOrigin).font(.system(.body, design: .monospaced))
          .lineLimit(2).truncationMode(.middle).help(configuration.displayOrigin)
        HStack {
          Text(configuration.model).fontWeight(.medium)
            .lineLimit(1).truncationMode(.middle).help(configuration.model)
          Text("· " + language.targetName(target)).foregroundStyle(.secondary).fixedSize()
        }
      }
      Text(ConnectionSample.sentence).italic()
      Text(
        language.text(
          "PDFPair will send your API key and this fictional example once. It replaces the date and amount with placeholders. The test reads no files and sends no file names.",
          "PDFPair 将发送一次 API 密钥和这句虚构示例，并用占位符替换日期和金额。测试不会读取文件，也不会发送文件名。"))
      if configuration.isHTTP { HTTPWarning(language: language) }
      HStack {
        Spacer()
        Button(language.text("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(language.text("Agree and Test", "同意并测试")) {
          dismiss()
          confirm()
        }.buttonStyle(PrimaryAction())
      }
    }
    .padding(24).frame(width: 455).fixedSize(horizontal: false, vertical: true)
  }
}

struct PrimaryAction: ButtonStyle {
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label.fontWeight(.semibold)
      .padding(.horizontal, 18).padding(.vertical, 9)
      .foregroundStyle(enabled ? Color.white : Color.secondary)
      .background(
        enabled ? Color(red: 0.05, green: 0.32, blue: 0.72) : Color.secondary.opacity(0.13),
        in: Capsule()
      )
      .opacity(configuration.isPressed ? 0.75 : 1)
  }
}
