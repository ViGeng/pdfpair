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
        && (workspace.configuration == nil || !workspace.remoteAllowed || workspace.needsCredential)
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
        if let service = workspace.configuration {
          HStack(spacing: 6) {
            Label(service.displayOrigin, systemImage: "network")
              .fontWeight(.medium).layoutPriority(1).help(service.displayOrigin)
            Text(service.model).foregroundStyle(.secondary).help(service.model)
          }
          .lineLimit(1).truncationMode(.middle)
          if !workspace.hasKey {
            Text(
              language.text(
                "Save an API key in Connection to use this service.", "请先在「连接设置」中保存 API 密钥。"))
          } else if workspace.remoteAllowed {
            Text(
              language.text(
                "Translation sends extracted text and your API key to this service.",
                "翻译时，PDFPair 会将提取的文字和 API 密钥发送给此服务。"))
          } else {
            Text(
              language.text(
                "Allow remote translation in Connection to use this service.",
                "请先在「连接设置」中允许远程翻译，才能使用此服务。"))
          }
          if service.isHTTP { HTTPWarning(language: language) }
        } else {
          Label(
            language.text(
              "Open Connection to set up an OpenAI-compatible translation service.",
              "请打开「连接设置」，配置兼容 OpenAI 接口的翻译服务。"),
            systemImage: "slider.horizontal.3")
        }
        if workspace.source == nil && workspace.failure == nil {
          Text(
            language.text(
              "Install the two Finder Quick Actions to translate in the background using the selected layout.",
              "安装两个访达快速操作后，你可以用当前版式在后台翻译 PDF。")
          ).foregroundStyle(.secondary)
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
      Text(language.text("Connection", "连接设置")).font(.title2.bold())
      fields.disabled(model.working || workspace.busy)
      Text(
        language.text(
          "PDFPair stores the key in this Mac’s Keychain. Leave this field blank to reuse the key for another model. A new base URL requires a new key.",
          "密钥仅保存在本机钥匙串中。只更换模型时，可留空沿用原密钥。更改基础地址时，请输入新密钥。")
      )
      .font(.callout).foregroundStyle(.secondary)
      Divider()
      VStack(alignment: .leading, spacing: 6) {
        Toggle(language.text("Allow remote translation", "允许远程翻译"), isOn: $workspace.remoteAllowed)
          .toggleStyle(.switch).controlSize(.small)
          .disabled(
            workspace.configuration == nil || !workspace.hasKey || model.hasChanges || model.working
              || workspace.busy)
        Text(
          language.text(
            "Once allowed, Translate, Retry and Finder Quick Actions send extracted text and your API key to the saved service without asking again.",
            "允许后，点击「开始翻译」「重试」或使用访达快速操作时，应用会将提取的文字和 API 密钥发送给已保存的服务，不再逐次询问。")
        )
        .font(.callout)
        if model.isHTTP { HTTPWarning(language: language) }
      }
      HStack {
        Button(language.text("Test Connection…", "测试连接…")) { testing = true }
          .disabled(!model.canTest)
        Spacer()
        Button(language.text("Remove Key…", "移除密钥…"), role: .destructive) { removing = true }
          .disabled(!workspace.hasKey || model.hasChanges)
      }.disabled(model.working || workspace.busy)
      Divider()
      if !model.status.isEmpty {
        Text(model.status).font(.callout)
      } else if model.hasChanges && !model.working {
        Text(editHint).font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        if model.working {
          ProgressView().controlSize(.small)
          if model.currentAction == .test {
            Button(language.text("Cancel Test", "取消测试")) { operation?.cancel() }
          }
        }
        Spacer()
        Button(model.hasChanges ? language.text("Cancel", "取消") : language.text("Done", "完成")) {
          dismiss()
        }.keyboardShortcut(.cancelAction).disabled(model.working)
        Button(language.text("Save and Allow", "保存并允许")) { run(.save) }
          .buttonStyle(.borderedProminent).disabled(
            !model.canSave || model.working || workspace.busy)
      }
    }
    .padding(22).frame(width: 500).fixedSize(horizontal: false, vertical: true)
    .interactiveDismissDisabled(model.working)
    .onDisappear { model.draft = "" }
    .alert(
      language.text("Remove the saved service’s key from this Mac?", "移除本机上为当前服务保存的密钥？"),
      isPresented: $removing
    ) {
      Button(language.text("Cancel", "取消"), role: .cancel) {}
      Button(language.text("Remove", "移除"), role: .destructive) { run(.remove) }
    }
    .sheet(isPresented: $testing) {
      if let configuration = workspace.configuration {
        ConsentSheet(configuration: configuration, target: workspace.target, language: language) {
          run(.test)
        }
      }
    }
  }

  private var editHint: String {
    if model.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return language.text("Enter your provider’s API base URL.", "请输入服务商提供的 API 基础地址。")
    }
    if model.modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return language.text("Enter your provider’s model ID.", "请输入服务商提供的模型 ID。")
    }
    if APIConfiguration(baseURL: model.baseURL, model: model.modelName) == nil {
      return language.text(
        "Check the model and use an HTTP or HTTPS URL without login details, a query or a fragment.",
        "请检查模型名称，并使用不含登录信息、查询参数或片段的 HTTP 或 HTTPS 地址。")
    }
    if !model.canSave {
      return language.text(
        "Enter a valid API key without spaces or line breaks.", "请输入不含空格或换行的有效密钥。")
    }
    return language.text("Save your changes before testing.", "请先保存更改，再测试连接。")
  }

  private var fields: some View {
    let urlLabel = language.text("API base URL", "API 基础地址")
    let modelLabel = language.text("Model", "模型")
    let keyLabel = language.text("API key", "API 密钥")
    return Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
      GridRow {
        Text(urlLabel)
        TextField("https://api.example.com/v1", text: $model.baseURL).accessibilityLabel(urlLabel)
      }
      Text(
        language.text(
          "Use the OpenAI-compatible API URL, including /v1 if required.",
          "请填写兼容 OpenAI 接口的基础地址，按需保留 /v1。")
      )
      .font(.callout).foregroundStyle(.secondary).gridCellColumns(2)
      GridRow {
        Text(modelLabel)
        TextField(
          language.text("Model ID from your provider", "服务商提供的模型 ID"), text: $model.modelName
        )
        .accessibilityLabel(modelLabel)
      }
      GridRow {
        Text(keyLabel)
        SecureField(
          model.requiresKey
            ? language.text("Enter a new API key", "请输入新的 API 密钥")
            : language.text("Leave blank to keep the saved key", "留空以沿用已保存的密钥"),
          text: $model.draft
        ).accessibilityLabel(keyLabel)
      }
    }
    .textFieldStyle(.roundedBorder).autocorrectionDisabled()
  }

  private func run(_ action: Connection.Action) {
    operation = Task { await model.perform(action) }
  }
}
