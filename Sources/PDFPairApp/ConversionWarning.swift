import PairCore

extension ConversionWarning {
  func message(in language: InterfaceLanguage) -> String {
    func places(_ count: Int) -> String { count == 1 ? "1 place" : "\(count) places" }

    switch self {
    case .rasterizedOriginal(let page):
      return language.text(
        "Page \(page) has content outside the crop area. The left side is an image.",
        "第 \(page) 页含有裁切区域外的内容，左侧已转为图片。")
    case .noExtractableText(let page):
      return language.text(
        "Page \(page) has no extractable text. The original page appears on the right.",
        "第 \(page) 页没有可提取的正文，右侧保留了原页。")
    case .uncertainPosition(let page):
      return language.text(
        "PDFPair could not reliably locate some text on page \(page). Please check the original.",
        "第 \(page) 页有文字无法可靠定位，请对照原文核实。")
    case .imagesOrAnnotations(let page):
      return language.text(
        "Page \(page) contains images or annotations. Any text in them remains untranslated.",
        "第 \(page) 页含有图片或批注，其中的文字未翻译。")
    case .unsafeLayout(let page, let count):
      return language.text(
        "PDFPair kept the original text in \(places(count)) on page \(page) to avoid layout problems.",
        "第 \(page) 页有 \(count) 处文字无法安全排版，已保留原文。")
    case .fieldMismatch(let page, let count):
      return language.text(
        "PDFPair kept the original text in \(places(count)) on page \(page) because a date, number, or ID changed.",
        "第 \(page) 页有 \(count) 处译文的日期、数字或编号与原文不符，已保留原文。")
    case .unchangedText(let page, let count):
      return language.text(
        "Text stayed the same in \(places(count)) on page \(page). It may include names or addresses.",
        "第 \(page) 页有 \(count) 处文字未变，可能是姓名或地址。")
    }
  }
}
