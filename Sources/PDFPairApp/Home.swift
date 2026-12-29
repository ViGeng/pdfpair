import AppKit
import PairCore
import SwiftUI
import UniformTypeIdentifiers

struct Home: View {
  @Bindable var workspace: Workspace
  @State private var hovering = false
  @State private var settings = false
  @State private var confirmation: Review?
  @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

  var body: some View {
    VStack(alignment: .leading, spacing: 17) {
      HStack {
        VStack(alignment: .leading, spacing: 4) {
          Text("双语 PDF").font(.title.bold())
          Text("左侧是德语原页，右侧是译文。原文件保持不变。").foregroundStyle(.secondary)
        }
        Spacer()
        Button("连接设置", systemImage: "slider.horizontal.3") { settings = true }
          .disabled(workspace.busy)
      }

      document
      HStack {
        Text("翻译为").fontWeight(.medium)
        Spacer()
        Picker("翻译为", selection: $workspace.target) {
          Text("简体中文").tag(TargetLanguage.chinese)
          Text("英语").tag(TargetLanguage.english)
        }
        .labelsHidden().pickerStyle(.segmented).accessibilityLabel("翻译为")
      }.disabled(workspace.busy)

      if workspace.source != nil {
        HStack {
          Label("保存到", systemImage: "folder").foregroundStyle(.secondary)
          Text(workspace.directory?.path(percentEncoded: false) ?? "请选择文件夹")
            .lineLimit(1).truncationMode(.middle)
            .help(workspace.directory?.path ?? "选择示例的保存位置")
          Spacer()
          Button("更改…") { workspace.chooseDestination(chooseFolder) }
        }.disabled(workspace.busy)
      }

      disclosure
      Spacer(minLength: 0)
      status
      Divider()
      HStack {
        if workspace.result != nil {
          Button("再翻译一份") { workspace.reset() }
        } else if workspace.source != .example {
          Button("离线示例 · 无需密钥", systemImage: "doc.badge.gearshape") { workspace.choose(.example) }
            .buttonStyle(.link).disabled(workspace.busy)
        }
        Spacer()
        if workspace.busy {
          Button("取消") { workspace.cancel() }
            .disabled(workspace.isCancelling).keyboardShortcut(.cancelAction)
        } else if let result = workspace.result {
          Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([result]) }
          Button("打开译本") { NSWorkspace.shared.open(result) }
            .buttonStyle(PrimaryAction()).keyboardShortcut(.defaultAction)
        } else if workspace.needsCredential {
          Button("设置密钥…") { settings = true }.buttonStyle(PrimaryAction())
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
    .padding(26).frame(minWidth: 540, idealWidth: 580, minHeight: 475, idealHeight: 485)
    .background(Color(nsColor: .windowBackgroundColor))
    .sheet(isPresented: $settings, onDismiss: { workspace.settingsClosed() }) {
      ConnectionSheet(model: Connection(workspace))
    }
    .sheet(item: $confirmation) { review in
      ConsentSheet(review: review, target: review.target) { workspace.confirmed(review) }
    }
  }

  private var primaryTitle: String {
    if workspace.source == .example { return "生成离线示例" }
    return workspace.failure == nil || workspace.source == nil ? "开始翻译…" : "重试…"
  }

  private var document: some View {
    HStack(spacing: 17) {
      Image(systemName: workspace.source == nil ? "doc.badge.plus" : "doc.richtext.fill")
        .font(.system(size: 32, weight: .medium)).foregroundStyle(Color.accentColor)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 6) {
        Text(workspace.source?.name ?? "将一个 PDF 拖到这里")
          .font(.headline).lineLimit(2).truncationMode(.middle)
        Text(
          workspace.version.map {
            ByteCountFormatter.string(fromByteCount: $0.size, countStyle: .file)
          } ?? (workspace.source == .example ? "本机示例 · 无需密钥" : "请使用能选中文字的德语 PDF。")
        )
        .foregroundStyle(.secondary).font(.callout).lineLimit(1).truncationMode(.middle)
      }
      .help(workspace.source?.path ?? "选择或拖入 PDF")
      Spacer()
      Button(workspace.source == nil ? "选择 PDF…" : "换一个…") {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.canChooseDirectories = false
        if panel.runModal() == .OK { workspace.select(panel.urls) }
      }.keyboardShortcut("o")
    }
    .padding(20).frame(maxWidth: .infinity, minHeight: 100)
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
      Label("译文仅供阅读。请对照原文核实收款人、付款方向、截止日期和生效条件。", systemImage: "book")
        .font(.callout).fixedSize(horizontal: false, vertical: true)
    } else if workspace.source == .example {
      Label("此示例仅在本机排版，使用预先翻译的测试内容。它不会联网，也不会读取密钥。", systemImage: "desktopcomputer")
        .fixedSize(horizontal: false, vertical: true)
    } else {
      VStack(alignment: .leading, spacing: 6) {
        Label("确认后，提取的文字和密钥将以明文 HTTP 发送给 TUM 的 qwen4。", systemImage: "exclamationmark.shield")
          .fontWeight(.medium)
        Text(warning).foregroundStyle(.secondary)
        if workspace.source == nil {
          Text("也可以在访达中右键点按 PDF，在「服务」中选择「用 PDFPair 翻译 PDF」。").foregroundStyle(.secondary)
        }
      }.font(.callout).fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder private var status: some View {
    if workspace.busy {
      if workspace.isCancelling {
        Text("正在取消…")
      } else if let progress = workspace.progress {
        switch progress {
        case .extracting(let done, let total): meter("正在提取文字", done, total)
        case .translating(let done, let total):
          meter(workspace.source == .example ? "正在匹配预译内容" : "正在翻译", done, total)
        case .rendering(let done, let total): meter("正在排版", done, total)
        }
      } else {
        ProgressView("正在准备…").controlSize(.small)
      }
    } else if let result = workspace.result {
      Label("已保存 · \(result.lastPathComponent)", systemImage: "checkmark.circle.fill")
        .fontWeight(.medium).lineLimit(2).truncationMode(.middle).help(result.path)
        .accessibilityHint(result.path)
      if !workspace.warnings.isEmpty {
        ScrollView {
          Text(
            workspace.warnings.map {
              $0.replacingOccurrences(of: "译文与原文相同，请核对。", with: "文字未变，可能是姓名或地址。")
            }.joined(separator: "\n")
          )
          .frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: 50)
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
    panel.prompt = "选择"
    return panel.runModal() == .OK ? panel.url : nil
  }

  private func start() {
    if workspace.source == .example {
      workspace.startExample(chooseFolder: chooseFolder)
    } else if let review = workspace.review(), case .file = review.input {
      confirmation = review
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

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text("连接 TUM · qwen4").font(.title2.bold())
      Text(host).font(.system(.callout, design: .monospaced))
      Text(warning).fixedSize(horizontal: false, vertical: true)
      SecureField("输入新的 API 密钥", text: $model.draft).textFieldStyle(.roundedBorder)
        .accessibilityLabel("TUM API 密钥").disabled(model.working)
      Text("保存会替换本机钥匙串中的 PDFPair 密钥，不会同步或联网。").foregroundStyle(.secondary)
      HStack {
        Button("保存或替换") { run(.save) }.disabled(model.draft.isEmpty)
        Button("移除…", role: .destructive) { removing = true }
        Spacer()
        Button("测试连接…") { testing = true }.disabled(!model.draft.isEmpty)
      }.disabled(model.working)
      HStack {
        if model.working {
          ProgressView().controlSize(.small)
          if model.currentAction == .test { Button("取消测试") { operation?.cancel() } }
        } else {
          Text(model.status).fixedSize(horizontal: false, vertical: true)
        }
        Spacer()
        Button("完成") { dismiss() }.keyboardShortcut(.cancelAction).disabled(model.working)
      }
    }
    .padding(24).frame(width: 465)
    .interactiveDismissDisabled(model.working)
    .onDisappear { model.draft = "" }
    .alert("移除本机上的 PDFPair 密钥？", isPresented: $removing) {
      Button("取消", role: .cancel) {}
      Button("移除", role: .destructive) { run(.remove) }
    }
    .sheet(isPresented: $testing) {
      ConsentSheet(review: nil, target: model.workspace.target) { run(.test) }
    }
  }

  private func run(_ action: Connection.Action) {
    operation = Task { await model.perform(action) }
  }
}
