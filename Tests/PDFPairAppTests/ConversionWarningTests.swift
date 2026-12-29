import PairCore
import Testing

@testable import PDFPairApp

@Test func warningsUseTheInterfaceLanguage() {
  let examples: [(ConversionWarning, String, String)] = [
    (.rasterizedOriginal(page: 7), "crop area", "裁切区域"),
    (.noExtractableText(page: 7), "no extractable text", "没有可提取的正文"),
    (.uncertainPosition(page: 7), "check the original", "对照原文核实"),
    (.imagesOrAnnotations(page: 7), "images or annotations", "图片或批注"),
    (.unsafeLayout(page: 7, count: 1), "1 place on page 7", "1 处文字无法安全排版"),
    (.fieldMismatch(page: 7, count: 2), "2 places on page 7", "2 处译文的日期"),
    (.unchangedText(page: 7, count: 3), "names or addresses", "3 处文字未变，可能是姓名或地址。"),
  ]
  for (warning, english, chinese) in examples {
    let message = warning.message(in: .english)
    #expect(message.lowercased().contains("page 7"))
    #expect(message.contains(english))
    #expect(warning.message(in: .chinese).contains("第 7 页"))
    #expect(warning.message(in: .chinese).contains(chinese))
  }
}
