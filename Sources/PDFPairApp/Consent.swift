import PairCore
import PairTransport
import SwiftUI

let host = TUMClient.baseURL
let warning = "HTTP 未加密，数据可能被截取或篡改。请仅在可信的 TUM 内网或 VPN 中使用。"

struct ConsentSheet: View {
  let review: Review?
  let target: TargetLanguage
  let confirm: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Label(review == nil ? "测试翻译连接？" : "发送文档文字？", systemImage: "exclamationmark.shield")
        .font(.title2.bold())
      Text("TUM · qwen4 · " + (target == .chinese ? "简体中文" : "英语")).fontWeight(.medium)
      Text(host).font(.system(.callout, design: .monospaced))
      if let review {
        ScrollView {
          VStack(alignment: .leading, spacing: 6) {
            Text("原件").fontWeight(.medium)
            Text(review.input.path)
            Text("保存到").fontWeight(.medium)
            Text(review.destination.url.path(percentEncoded: false))
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 110)
        Text("应用将通过明文 HTTP 发送 API 密钥和提取的文字。请确认你有权发送此文档。")
      } else {
        Text(ConnectionSample.sentence).italic()
        Text("应用将通过明文 HTTP 发送 API 密钥和这句虚构示例。日期和金额会替换为占位符。测试仅发送一次，不读取文件，也不发送文件名。")
      }
      Text(warning).foregroundStyle(.secondary)
      HStack {
        Spacer()
        Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
        Button(review == nil ? "同意并测试" : "同意并发送") {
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
