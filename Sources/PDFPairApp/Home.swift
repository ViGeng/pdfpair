import AppKit
import PairCore
import PairTransport
import SwiftUI
import UniformTypeIdentifiers

struct Home: View {
  @Bindable var workspace: Workspace
  @State private var hovering = false
  @State private var settings = false
  @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

  private var language: InterfaceLanguage { workspace.language }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      header
      document
      exportOptions

      if workspace.source != nil {
        HStack {
          Label(language.text("Save to", "保存到"), systemImage: "folder").foregroundStyle(.secondary)
          Text(
            workspace.directory?.path(percentEncoded: false)
              ?? language.text("Choose a folder", "请选择文件夹")
          )
          .lineLimit(1).truncationMode(.middle)
          .help(
            workspace.directory?.path
              ?? language.text("Choose where to save the example", "选择示例的保存位置"))
          Spacer()
          Button(language.text("Change…", "更改…")) { workspace.chooseDestination(chooseFolder) }
        }.disabled(workspace.busy)
      }

      disclosure
      Spacer(minLength: 0)
      VStack(alignment: .leading, spacing: 4) { status }
      Divider()
      actions
    }
    .padding(.horizontal, 26).padding(.vertical, 20)
    .frame(minWidth: 540, idealWidth: 580, minHeight: 475, idealHeight: 485)
    .background(Color(nsColor: .windowBackgroundColor))
    .sheet(
      isPresented: $settings, onDismiss: { workspace.settingsClosed() },
      content: { ConnectionSheet(model: Connection(workspace)) })
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(language.text("PDF Translation", "PDF 翻译")).font(.title2.bold())
        Spacer()
        Picker(language.text("App language", "界面语言"), selection: $workspace.language) {
          ForEach(InterfaceLanguage.allCases, id: \.self) { option in
            Text(option.nativeName).tag(option)
          }
        }.pickerStyle(.menu).fixedSize()
        Button(language.text("Connection", "连接设置"), systemImage: "slider.horizontal.3") {
          settings = true
        }.disabled(workspace.busy)
      }
      Text(
        workspace.layout == .sideBySide
          ? language.text(
            "Compare each page with its translation. Your original PDF stays unchanged.",
            "左侧是原页，右侧是译文。原文件保持不变。")
          : language.text(
            "PDFPair saves only the translated pages. Your original PDF stays unchanged.",
            "PDFPair 只将译文页保存到新 PDF 中。原文件保持不变。")
      ).foregroundStyle(.secondary)
    }
  }

  private var exportOptions: some View {
    HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text(language.text("Translate to", "翻译为")).fontWeight(.medium)
        Picker(language.text("Translate to", "翻译为"), selection: $workspace.target) {
          ForEach(TargetLanguage.allCases, id: \.self) { target in
            Text(language.targetName(target)).tag(target)
          }
        }
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(language.text("Layout", "版式")).fontWeight(.medium)
        Picker(language.text("Layout", "版式"), selection: $workspace.layout) {
          ForEach(ExportLayout.allCases, id: \.self) { layout in
            Text(language.layoutName(layout)).tag(layout)
          }
        }
      }
    }
    .labelsHidden().pickerStyle(.segmented).controlSize(.small)
    .disabled(workspace.busy)
  }

  private var actions: some View {
    HStack {
      if workspace.result != nil {
        Button(language.text("Translate Another PDF", "再翻译一份")) { workspace.reset() }
      } else if workspace.source != .example {
        Button(language.text("Offline Example", "离线示例 · 无需密钥"), systemImage: "doc.badge.gearshape")
        { workspace.choose(.example) }
        .buttonStyle(.link).disabled(workspace.busy)
        .help(language.text("Try an example without an API key.", "无需密钥即可试用离线示例。"))
      }
      Spacer()
      if workspace.busy {
        Button(language.text("Cancel", "取消")) { workspace.cancel() }
          .disabled(workspace.isCancelling).keyboardShortcut(.cancelAction)
      } else if let result = workspace.result {
        Button(language.text("Show in Finder", "在访达中显示")) {
          NSWorkspace.shared.activateFileViewerSelecting([result])
        }
        Button(language.text("Open Translation", "打开译本")) { NSWorkspace.shared.open(result) }
          .buttonStyle(PrimaryAction()).keyboardShortcut(.defaultAction)
      } else if workspace.source != nil && workspace.source != .example
        && (!workspace.remoteAllowed || workspace.needsCredential)
      {
        Button(language.text("Open Connection…", "打开连接设置…")) { settings = true }
          .buttonStyle(PrimaryAction()).keyboardShortcut(.defaultAction)
      } else {
        Button(primaryTitle, action: start)
          .buttonStyle(PrimaryAction())
          .disabled(
            workspace.source == nil
              || (workspace.source != .example && workspace.directory == nil)
          )
          .keyboardShortcut(.defaultAction)
      }
    }
  }

  private var primaryTitle: String {
    if workspace.source == .example { return language.text("Create Offline Example", "生成离线示例") }
    return workspace.failure == nil || workspace.source == nil
      ? language.text("Translate", "开始翻译") : language.text("Retry", "重试")
  }

  private var documentHint: String {
    if let version = workspace.version {
      return version.size.formatted(.byteCount(style: .file).locale(language.locale))
    }
    if workspace.source == .example {
      return language.text("This example needs no API key.", "本机示例 · 无需密钥")
    }
    return workspace.target == .chinese
      ? language.text("Use selectable German or English text.", "请使用能选中文字的德语或英语 PDF。")
      : language.text("Use selectable Chinese or German text.", "请使用能选中文字的中文或德语 PDF。")
  }

  private var document: some View {
    HStack(spacing: 17) {
      Image(systemName: workspace.source == nil ? "doc.badge.plus" : "doc.richtext.fill")
        .font(.system(size: 32, weight: .medium)).foregroundStyle(Color.accentColor)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 6) {
        Text(
          workspace.source?.name(in: language) ?? language.text("Drop a PDF here", "将一个 PDF 拖到这里")
        )
        .font(.headline).lineLimit(2).truncationMode(.middle)
        Text(documentHint)
          .foregroundStyle(.secondary).font(.callout).lineLimit(1).truncationMode(.middle)
      }
      .help(
        workspace.source?.path(in: language) ?? language.text("Choose or drop a PDF", "选择或拖入 PDF"))
      Spacer()
      Button(
        workspace.source == nil
          ? language.text("Choose PDF…", "选择 PDF…") : language.text("Change PDF…", "换一个…")
      ) {
        let panel = NSOpenPanel()
        panel.prompt = language.text("Open", "打开")
        panel.allowedContentTypes = [.pdf]
        panel.canChooseDirectories = false
        if panel.runModal() == .OK { workspace.select(panel.urls) }
      }.keyboardShortcut("o")
    }
    .padding(.horizontal, 20).padding(.vertical, 14)
    .frame(maxWidth: .infinity, minHeight: 90)
    .background(Color.accentColor.opacity(hovering ? 0.16 : 0.06), in: .rect(cornerRadius: 14))
    .overlay {
      RoundedRectangle(cornerRadius: 14)
        .stroke(
          Color.accentColor.opacity(hovering || differentiate ? 1 : 0.55),
          style: StrokeStyle(lineWidth: hovering ? 2 : 1, dash: hovering ? [] : [5, 4]))
    }
    .dropDestination(for: URL.self) { urls, _ in
      guard !workspace.busy else { return false }
      workspace.select(urls)
      return workspace.source != nil
    } isTargeted: {
      hovering = $0
    }
    .disabled(workspace.busy)
  }

  @ViewBuilder private var disclosure: some View {
    if workspace.result != nil {
      Label(
        language.text(
          "Use the translation for reference. Check who pays whom, the deadline and the conditions in the original.",
          "译文仅供阅读。请对照原文核实收款人、付款方向、截止日期和生效条件。"), systemImage: "book"
      )
      .font(.callout).fixedSize(horizontal: false, vertical: true)
    } else if workspace.source == .example {
      Label(
        language.text(
          "PDFPair uses a pretranslated example on this Mac. It stays offline and does not read your API key.",
          "此示例仅在本机排版，使用预先翻译的测试内容。它不会联网，也不会读取密钥。"), systemImage: "desktopcomputer"
      )
      .fixedSize(horizontal: false, vertical: true)
    } else {
      VStack(alignment: .leading, spacing: 6) {
        Label(
          language.text(
            "Remote translation sends extracted text and your saved API key to TUM’s \(TUMClient.model) service.",
            "远程翻译会将提取的文字和已保存的 API 密钥发送给 TUM 的 \(TUMClient.model) 服务。"),
          systemImage: "exclamationmark.shield"
        )
        .fontWeight(.medium)
        Text(language.httpWarning).foregroundStyle(.secondary)
        if workspace.source == nil {
          Text(
            language.text(
              "Install the two Finder Quick Actions to translate into Chinese or English in the background using the selected layout.",
              "安装两个访达快速操作后，你可以用当前版式在后台将 PDF 翻译为中文或英语。")
          ).foregroundStyle(.secondary)
        } else if !workspace.remoteAllowed {
          Text(language.text("Allow remote translation in Connection.", "请先在连接设置中允许远程翻译。"))
        }
      }.font(.callout).fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder private var status: some View {
    if workspace.busy {
      if workspace.isCancelling {
        Text(language.text("Cancelling…", "正在取消…"))
      } else if let progress = workspace.progress {
        switch progress {
        case .extracting(let done, let total):
          meter(language.text("Extracting text", "正在提取文字"), done, total)
        case .translating(let done, let total):
          meter(
            workspace.source == .example
              ? language.text("Matching example text", "正在匹配预译内容")
              : language.text("Translating", "正在翻译"), done, total)
        case .rendering(let done, let total):
          meter(language.text("Laying out pages", "正在排版"), done, total)
        }
      } else {
        ProgressView(language.text("Preparing…", "正在准备…")).controlSize(.small)
      }
      if let notice = workspace.intakeNotice {
        Text(notice).font(.callout)
      }
    } else if let result = workspace.result {
      Label(
        language.text("Saved · ", "已保存 · ") + result.lastPathComponent,
        systemImage: "checkmark.circle.fill"
      )
      .fontWeight(.medium).lineLimit(2).truncationMode(.middle).help(result.path)
      .accessibilityHint(result.path)
      if !workspace.warnings.isEmpty {
        ScrollView {
          Text(workspace.warnings.joined(separator: "\n"))
            .frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minHeight: 34, idealHeight: 50, maxHeight: 50)
      }
    } else if let failure = workspace.failure {
      Label(failure, systemImage: "exclamationmark.triangle.fill")
        .foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
    } else if let notice = workspace.notice {
      Text(notice)
    }
  }

  private func meter(_ stage: String, _ done: Int, _ total: Int) -> some View {
    ProgressView("\(stage) · \(done) / \(total)", value: Double(done), total: Double(max(1, total)))
  }

  private func chooseFolder() -> URL? {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = language.text("Choose", "选择")
    return panel.runModal() == .OK ? panel.url : nil
  }

  private func start() {
    if workspace.source == .example {
      workspace.startExample(chooseFolder: chooseFolder)
    } else {
      workspace.startTranslation()
    }
  }
}

struct ConnectionSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var model: Connection
  @State private var removing = false
  @State private var testing = false
  @State private var operation: Task<Void, Never>?

  init(model: Connection) { _model = State(initialValue: model) }

  private var language: InterfaceLanguage { model.workspace.language }

  var body: some View {
    @Bindable var workspace = model.workspace
    VStack(alignment: .leading, spacing: 12) {
      Text(language.text("TUM Connection", "连接 TUM") + " · " + TUMClient.model).font(.title2.bold())
      Text(host).font(.system(.callout, design: .monospaced))
      Toggle(language.text("Allow remote translation", "允许远程翻译"), isOn: $workspace.remoteAllowed)
        .toggleStyle(.switch).disabled(model.working || workspace.busy)
      VStack(alignment: .leading, spacing: 5) {
        Text(
          language.text(
            "Once allowed, Translate, Retry and Finder Quick Actions send extracted text and your saved API key to this service over unencrypted HTTP without asking again.",
            "允许后，点击「开始翻译」「重试」或使用访达快速操作时，应用会通过明文 HTTP 将提取的文字和已保存的 API 密钥发送给此服务，不再逐次询问。"))
        Text(
          language.text(
            "Others could read or change the data. Use a trusted TUM network or VPN and only translate documents you may share.",
            "数据可能被截取或篡改。请仅在可信的 TUM 内网或 VPN 中翻译你有权分享的文档。")
        ).foregroundStyle(.secondary)
      }.fixedSize(horizontal: false, vertical: true)
      Divider()
      SecureField(language.text("Enter a new API key", "输入新的 API 密钥"), text: $model.draft)
        .textFieldStyle(.roundedBorder)
        .accessibilityLabel(language.text("TUM API key", "TUM API 密钥")).disabled(model.working)
      Text(
        language.text(
          "Saving replaces the key in this Mac’s Keychain and enables remote translation. The key does not sync.",
          "保存会替换本机钥匙串中的密钥并允许远程翻译。密钥不会同步。")
      ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      HStack {
        Button(language.text("Save and Allow", "保存并允许")) { run(.save) }.disabled(
          model.draft.isEmpty)
        Button(language.text("Remove…", "移除…"), role: .destructive) { removing = true }
        Spacer()
        Button(language.text("Test Connection…", "测试连接…")) { testing = true }.disabled(
          !model.draft.isEmpty)
      }.disabled(model.working || workspace.busy)
      HStack {
        if model.working {
          ProgressView().controlSize(.small)
          if model.currentAction == .test {
            Button(language.text("Cancel Test", "取消测试")) { operation?.cancel() }
          }
        } else {
          Text(model.status).fixedSize(horizontal: false, vertical: true)
        }
        Spacer()
        Button(language.text("Done", "完成")) { dismiss() }.keyboardShortcut(.cancelAction).disabled(
          model.working)
      }
    }
    .padding(24).frame(width: 495)
    .interactiveDismissDisabled(model.working)
    .onDisappear { model.draft = "" }
    .alert(
      language.text("Remove PDFPair’s API key from this Mac?", "移除本机上的 PDFPair 密钥？"),
      isPresented: $removing
    ) {
      Button(language.text("Cancel", "取消"), role: .cancel) {}
      Button(language.text("Remove", "移除"), role: .destructive) { run(.remove) }
    }
    .sheet(isPresented: $testing) {
      ConsentSheet(target: model.workspace.target, language: language) { run(.test) }
    }
  }

  private func run(_ action: Connection.Action) {
    operation = Task { await model.perform(action) }
  }
}
