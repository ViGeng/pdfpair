import PairCore

enum ReviewFailure: Error {
  case selectionChanged, folderChanged, metadataChanged
}

func message(for error: Error, in language: InterfaceLanguage = .english) -> String {
  switch error {
  case ReviewFailure.selectionChanged:
    language.text(
      "The selection changed. Review the file, target language and folder, then confirm again.",
      "选择已改变。请核对文件、语言和保存位置，再重新确认。")
  case ReviewFailure.folderChanged:
    language.text(
      "The output folder changed or is unavailable. Choose a folder and confirm again.",
      "保存文件夹已改变或无法访问。请重新选择保存位置并确认。")
  case ReviewFailure.metadataChanged:
    language.text(
      "File details changed after confirmation. Nothing was sent. Click Retry to confirm again.",
      "确认后文件属性有变化，尚未发送。请点「重试」重新确认。")
  case AppFailure.changed:
    language.text(
      "PDFPair could not verify the original version. Select the PDF and confirm again.",
      "无法确认原件仍是所选版本。请重新选择 PDF 并确认。")
  case AppFailure.selection:
    language.text("Select one local PDF at a time.", "请一次选择一个本地 PDF 文件。")
  case AppFailure.source:
    language.text(
      "PDFPair could not read the file. Check that it is downloaded and readable.",
      "无法读取原件。请确认文件已下载，并允许读取。")
  case AppFailure.output:
    language.text(
      "PDFPair could not save the file. Check the free space or choose a writable folder.",
      "无法保存。请检查剩余空间，或换一个有写入权限的文件夹。")
  case AppFailure.example:
    language.text(
      "The example does not match the built-in translation. Check the app version.",
      "示例内容与预译文本不匹配。请检查应用版本。")
  case AppFailure.credentialMissing:
    language.text("Open Connection and save your TUM API key first.", "请先打开「连接设置」，保存 TUM API 密钥。")
  case AppFailure.credentialAccess:
    language.text(
      "Unlock the local keychain and allow PDFPair to access it, then try again.",
      "无法访问钥匙串。请解锁本机钥匙串并允许 PDFPair 访问后重试。")
  case PairError.unauthorized:
    language.text(
      "Authentication failed. Replace the API key in Connection and check your access.",
      "认证失败。请在「连接设置」中替换密钥，确认你有使用权限。")
  case PairError.unreachable:
    language.text(
      "PDFPair could not reach TUM. Check the network or VPN and the service status.",
      "无法连接 TUM 服务。请检查内网或 VPN，并确认服务正在运行。")
  case PairError.timedOut:
    language.text(
      "The connection timed out. Check your network or try again later.", "连接超时。请检查网络或稍后重试。")
  case PairError.rateLimited, PairError.server:
    language.text("The service is temporarily unavailable. Try again later.", "服务暂时不可用。请稍后重试。")
  case PairError.invalidPDF:
    language.text(
      "PDFPair could not open this PDF. Check that the download is complete.",
      "无法打开此 PDF。请检查文件是否完整。")
  case PairError.lockedPDF:
    language.text(
      "This PDF is protected. Choose an unencrypted copy you have permission to read.",
      "文件受保护。请先使用有权读取的未加密副本。")
  case PairError.noText:
    language.text(
      "PDFPair found no extractable text. Choose a PDF with selectable text.",
      "未找到可翻译的文字。请先检查 PDF 是否包含可读文字。")
  case PairError.incomplete:
    language.text(
      "The translation is incomplete. Check that the original text is selectable and try again.",
      "译文不完整。请检查原件中的文字能否选中，再重试。")
  case PairError.invalidResponse:
    language.text(
      "The translation failed a format or content check. Retry or split the document.",
      "译文格式或关键信息未通过检查。请重试，或拆分文档后再试。")
  case PairError.renderFailed:
    language.text(
      "PDFPair could not lay out the entire PDF. Check the file or split it into smaller parts.",
      "无法生成完整 PDF。请检查原件或分成较小的文件重试。")
  case PairError.tooLarge:
    language.text(
      "The file or a text block is too large, or the reply was cut short. Split the PDF and retry (64 MiB and 300 pages maximum).",
      "文件、段落过大或回复被截断。请拆分后重试（最多 64 MiB、300 页）。")
  case PairError.unavailable:
    language.text("This feature is unavailable in this build.", "开发版本尚未接入此功能。")
  default:
    language.text(
      "PDFPair could not finish. Check the file and connection, then try again.",
      "操作未完成。请检查文件和连接后重试。")
  }
}
