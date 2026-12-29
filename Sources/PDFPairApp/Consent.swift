import PairCore
import PairTransport
import SwiftUI

let host = TUMClient.baseURL

struct ConsentSheet: View {
  let review: Review?
  let target: TargetLanguage
  let language: InterfaceLanguage
  let confirm: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Label(
        review == nil
          ? language.text("Test the connection?", "测试翻译连接？")
          : language.text("Send the document text?", "发送文档文字？"),
        systemImage: "exclamationmark.shield"
      )
      .font(.title2.bold())
      Text("TUM · qwen4 · " + language.targetName(target)).fontWeight(.medium)
      Text(host).font(.system(.callout, design: .monospaced))
      if let review {
        LabeledContent(language.text("Layout", "版式"), value: language.layoutName(review.layout))
        ScrollView {
          VStack(alignment: .leading, spacing: 6) {
            Text(language.text("Original PDF", "原件")).fontWeight(.medium)
            Text(review.input.path(in: language))
            Text(language.text("Save to", "保存到")).fontWeight(.medium)
            Text(review.destination.url.path(percentEncoded: false))
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 110)
        Text(
          language.text(
            "PDFPair will send your API key and the extracted text over unencrypted HTTP. Confirm that you have permission to send this document.",
            "应用将通过明文 HTTP 发送 API 密钥和提取的文字。请确认你有权发送此文档。"))
      } else {
        Text(ConnectionSample.sentence).italic()
        Text(
          language.text(
            "PDFPair will send your API key and this fictional example once over unencrypted HTTP. It replaces the date and amount with placeholders. The test reads no files and sends no file names.",
            "应用将通过明文 HTTP 发送 API 密钥和这句虚构示例。日期和金额会替换为占位符。测试仅发送一次，不读取文件，也不发送文件名。"))
      }
      Text(language.httpWarning).foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button(language.text("Cancel", "取消")) { dismiss() }.keyboardShortcut(.cancelAction)
        Button(
          review == nil
            ? language.text("Agree and Test", "同意并测试")
            : language.text("Agree and Send", "同意并发送")
        ) {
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
