import PairCore

enum ReviewFailure: Error {
  case selectionChanged, folderChanged, metadataChanged, permissionRequired
}

func message(for error: Error, in language: InterfaceLanguage = .english) -> String {
  switch error {
  case ReviewFailure.permissionRequired:
    language.text(
      "Open Connection in PDFPair and allow remote translation for this service.",
      "请打开 PDFPair 的「连接设置」，允许使用当前服务进行远程翻译。")
  case ReviewFailure.selectionChanged:
    language.text(
      "The selection changed. Check the document and export settings, then retry.",
      "选择已改变。请核对文件和导出设置，然后重试。")
  case ReviewFailure.folderChanged:
    language.text(
      "The output folder changed or is unavailable. Choose a folder and retry.",
      "保存文件夹已改变或无法访问。请重新选择保存位置后重试。")
  case ReviewFailure.metadataChanged:
    language.text(
      "The file changed before translation. Nothing was sent. Try again.",
      "翻译前文件属性有变化，尚未发送。请重试。")
  case AppFailure.changed:
    language.text(
      "PDFPair could not verify the original version. Select the PDF again.",
      "无法确认原件仍是所选版本。请重新选择 PDF。")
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
  case PairError.replyFormat(let page):
    language.text(
      "The reply for page \(page) has the wrong format. Retry or split the PDF.",
      "第 \(page) 页的回复格式有误。请重试，或拆分 PDF 后再试。")
  case PairError.replyRows(let page):
    language.text(
      "The reply for page \(page) does not match the requested text blocks. Retry or split the PDF.",
      "第 \(page) 页的回复与待译文本块无法一一对应。请重试，或拆分 PDF 后再试。")
  case PairError.rejectedBlock(let page, let block, let check):
    switch check {
    case .fields:
      language.text(
        "A number, date or code may be missing or changed in text block \(block) on page \(page). Check the original and retry.",
        "第 \(page) 页第 \(block) 个待译文本块中的数字、日期或编号等信息可能缺失或有变。请核对原文后重试。")
    case .content:
      language.text(
        "Text block \(block) on page \(page) may be incomplete or in the wrong language. Check the target language and retry.",
        "第 \(page) 页第 \(block) 个待译文本块的译文可能不完整或语言不符。请核对目标语言后重试。")
    case .meaning:
      language.text(
        "The translation may change the meaning of text block \(block) on page \(page). Check deadlines or payment terms and retry.",
        "第 \(page) 页第 \(block) 个待译文本块的译文可能改变了原意。请核对截止日期、付款条件等关键信息后重试。")
    }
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
