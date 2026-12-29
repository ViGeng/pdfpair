import PDFKit
import PairCore
import Testing

@testable import PairPDF

private struct Stub: Translator {
    var reply: @Sendable ([TextBlock], TargetLanguage) throws -> [String: String]

    func translate(
        _ blocks: [TextBlock], target: TargetLanguage, progress: @escaping ProgressSink
    ) async throws -> [String: String] {
        try reply(blocks, target)
    }
}

private func convert(
    _ source: Data, to language: TargetLanguage = .english, layout: ExportLayout = .sideBySide,
    progress: @escaping ProgressSink = { _ in },
    reply: @escaping @Sendable ([TextBlock], TargetLanguage) throws -> [String: String]
) async throws -> Conversion {
    try await DocumentEngine().convert(
        source, target: language, layout: layout, translator: Stub(reply: reply), progress: progress)
}

private func halves(_ page: PDFPage) -> (String, String) {
    let box = page.bounds(for: .mediaBox)
    let (a, b) = box.divided(atDistance: box.width / 2, from: .minXEdge)
    return (page.selection(for: a)?.string ?? "", page.selection(for: b)?.string ?? "")
}

@Test(arguments: TargetLanguage.allCases)
func fieldsAndParagraphs(language: TargetLanguage) async throws {
    let source = Fixture.pdf([
        [
            ("Betrag", 25, 205), ("-15,44 €", 190, 205),
            ("Datum", 25, 182), ("22.06.2029", 190, 182),
            ("Belegnummer", 25, 160), ("WF 58319", 190, 160),
            ("Bitte überweisen Sie 1.234,56 €", 25, 120),
            ("bis zum 31.03.2027.", 25, 104),
            ("Betrag", 25, 55), ("-780,00 €", 190, 55),
        ]
    ])
    let output = try await convert(source, to: language) { blocks, requested in
        #expect(language == requested)
        #expect(blocks.map(\.id) == ["p1-b1", "p1-b3", "p1-b5", "p1-b7", "p1-b8"])
        #expect(
            blocks.map(\.text) == [
                "Betrag", "Datum", "Belegnummer", "Bitte überweisen Sie 1.234,56 € bis zum 31.03.2027.", "Betrag",
            ])
        let english = [
            "Amount", "Date", "Reference", "Please transfer 1.234,56 € no later than 31.03.2027.", "Amount",
        ]
        let chinese = ["金额", "日期", "编号", "请最迟于 31.03.2027（含当日）转账 1.234,56 €。", "金额"]
        return Dictionary(
            uniqueKeysWithValues: zip(blocks.map(\.id), requested == .english ? english : chinese).reversed())
    }
    #expect(output.warnings.isEmpty)
    let doc = try #require(PDFDocument(data: output.pdf))
    let (left, right) = halves(try #require(doc.page(at: 0)))
    #expect(left.contains("Betrag"))
    #expect(!right.contains("Betrag"))
    #expect(!right.contains("überweisen"))
    for value in ["-15,44", "-780,00", "22.06.2029", "WF 58319", "31.03.2027", "1.234,56"] {
        #expect(right.contains(value))
    }
    #expect(right.components(separatedBy: language == .english ? "Amount" : "金额").count == 3)
}

@Test func mixedCropAndRotation() async throws {
    let output = try await convert(Fixture.mixedPages(), to: .chinese) { blocks, _ in
        #expect(blocks.count == 16)
        #expect(Set(blocks.map(\.page)) == [1, 2, 3, 4])
        #expect(Set(blocks.map(\.id)).count == blocks.count)
        return Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, "合同") })
    }
    #expect(output.warnings.isEmpty)
    let doc = try #require(PDFDocument(data: output.pdf))
    #expect(doc.pageCount == 4)
    for i in 0..<4 {
        let page = try #require(doc.page(at: i))
        let w = 285 + 5 * i
        let h = 200 + 4 * i
        let size = i.isMultiple(of: 2) ? CGSize(width: 2 * w, height: h) : CGSize(width: 2 * h, height: w)
        #expect(page.bounds(for: .mediaBox).size == size)
        let (left, right) = halves(page)
        #expect(left.contains("Vertragsbedingungen"))
        #expect(!right.contains("Vertragsbedingungen"))
        #expect(right.contains("合同"))
        #expect(right.contains("-12,04"))
        #expect(right.contains("DE-042"))
    }
}

@Test func translationOnlyPreservesCroppedPageOrderAndRotation() async throws {
    let headings = ["合同", "账单", "说明", "付款"]
    let output = try await convert(Fixture.mixedPages(), to: .chinese, layout: .translationOnly) { blocks, _ in
        Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, headings[$0.page - 1]) })
    }
    #expect(output.warnings.isEmpty)
    let doc = try #require(PDFDocument(data: output.pdf))
    #expect(doc.pageCount == headings.count)
    for (index, heading) in headings.enumerated() {
        let page = try #require(doc.page(at: index))
        let width = 285 + 5 * index
        let height = 200 + 4 * index
        let size =
            index.isMultiple(of: 2)
            ? CGSize(width: width, height: height) : CGSize(width: height, height: width)
        let bounds = CGRect(origin: .zero, size: size)
        #expect(page.bounds(for: .mediaBox) == bounds)
        let text = try #require(page.selection(for: bounds)?.string)
        #expect(text.contains(heading))
        #expect(text.contains("-12,04"))
        #expect(text.contains("DE-042"))
        let searchable = try #require(page.string)
        #expect(!searchable.contains("Vertragsbedingungen"))
    }
}

@Test func rejectsBeforeTranslation() async throws {
    let locked = try #require(PDFDocument(data: Fixture.pdf([[("Brief", 10, 10)]])))
    let encrypted = try #require(
        locked.dataRepresentation(options: [
            PDFDocumentWriteOption.userPasswordOption.rawValue: UUID().uuidString,
            PDFDocumentWriteOption.ownerPasswordOption.rawValue: UUID().uuidString,
        ]))
    #expect(PDFDocument(data: encrypted)?.isLocked == true)
    let scan = Fixture.pdf([[]]) { context in
        let bitmap = CGContext(
            data: nil, width: 10, height: 10, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
        context.draw(bitmap.makeImage()!, in: CGRect(x: 0, y: 0, width: 100, height: 100))
    }
    for (source, error) in [
        (Data(), PairError.invalidPDF), (encrypted, .lockedPDF), (scan, .noText),
        (Fixture.pdf([[("-123,00 €", 20, 100)]]), .noText),
        (Fixture.pdf([[("Achtung", 10, 10)]], width: 4000), .tooLarge),
    ] {
        await #expect(throws: error) {
            _ = try await convert(source) { _, _ in
                Issue.record("The engine sent an invalid input for translation.")
                return [:]
            }
        }
    }
}

@Test func validatesIdentityAndContent() async throws {
    let source = Fixture.pdf([[("Vertrag", 25, 100)]])
    for response in [
        [:], ["other": "Contract"], ["p1-b1": "Contract", "extra": "x"], ["p1-b1": " \n\t"], ["p1-b1": "Vertrag"],
    ] {
        await #expect(throws: PairError.incomplete) {
            _ = try await convert(source) { _, _ in response }
        }
    }
}

@Test(arguments: ExportLayout.allCases)
func unsafeAndUntranslatedRegions(layout: ExportLayout) async throws {
    let source = Fixture.pdf([
        [
            ("Zahlung", 25, 205), ("Saldo -123,45 €", 25, 165),
            ("Brief", 25, 120), ("Name", 25, 60),
        ], [],
    ]) { context in
        context.setFillColor(CGColor.black)
        context.fill(CGRect(x: 280, y: 120, width: 20, height: 20))
    }
    let output = try await convert(source, layout: layout) { blocks, _ in
        Dictionary(
            uniqueKeysWithValues: zip(
                blocks.map(\.id),
                ["Payment", "Balance 123,45 €", String(repeating: "overflow", count: 100), "Name"]))
    }
    #expect(output.warnings.contains(.unsafeLayout(page: 1, count: 1)))
    #expect(output.warnings.contains(.fieldMismatch(page: 1, count: 1)))
    #expect(output.warnings.contains(.unchangedText(page: 1, count: 1)))
    #expect(output.warnings.contains(.noExtractableText(page: 2)))
    let doc = try #require(PDFDocument(data: output.pdf))
    let page = try #require(doc.page(at: 0))
    let offset = layout == .sideBySide ? 340 : 0
    let area = CGRect(x: offset, y: 0, width: 340, height: 260)
    let text = try #require(page.selection(for: area)?.string)
    #expect(text.contains("-123,45"))
    #expect(!text.contains("Balance"))
    #expect(!text.contains("overflow"))
    #expect(text.contains("Payment"))
    #expect(!text.contains("Zahlung"))

    // The second page has no text. Its drawing must still appear in the translated area.
    let second = try #require(doc.page(at: 1)?.pageRef)
    #expect(second.getBoxRect(.mediaBox).width == area.maxX)
    let sample = try #require(
        CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
    sample.setFillColor(CGColor.white)
    sample.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
    sample.translateBy(x: -area.minX - 290, y: -130)
    sample.drawPDFPage(second)
    let pixel = try #require(sample.data)
    #expect(pixel.load(as: UInt8.self) < 128)
}

@Test(arguments: ExportLayout.allCases)
func annotationsAndOutsideCropStayLocal(layout: ExportLayout) async throws {
    let doc = try #require(
        PDFDocument(
            data: Fixture.pdf([
                [
                    ("Brief", 30, 95), ("Outside", 260, 100),
                ]
            ])))
    let page = try #require(doc.page(at: 0))
    page.setBounds(CGRect(x: 20, y: 20, width: 180, height: 170), for: .cropBox)
    let annotation = PDFAnnotation(
        bounds: CGRect(x: 130, y: 40, width: 100, height: 25), forType: .freeText, withProperties: nil)
    annotation.contents = "Local annotation"
    page.addAnnotation(annotation)
    let output = try await convert(try #require(doc.dataRepresentation()), layout: layout) { blocks, _ in
        #expect(blocks.map(\.text) == ["Brief"])
        return ["p1-b1": "Letter"]
    }
    #expect(output.warnings.contains(.imagesOrAnnotations(page: 1)))
    #expect(output.warnings.contains(.rasterizedOriginal(page: 1)) == (layout == .sideBySide))
    let result = try #require(PDFDocument(data: output.pdf))
    let text = try #require(result.page(at: 0)?.string)
    #expect(text.contains("Letter"))
    #expect(!text.contains("Outside"))
}

@Test func honorsCancellation() async throws {
    let source = Fixture.pdf([[("Brief", 30, 95)]])
    for stage in [PairProgress.extracting(completed: 1, total: 1), .rendering(completed: 1, total: 1)] {
        let task = Task {
            try await convert(
                source,
                progress: { event in
                    if event == stage { withUnsafeCurrentTask { $0?.cancel() } }
                }
            ) { _, _ in
                #expect(!Task.isCancelled)
                return ["p1-b1": "Letter"]
            }
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }
}

@Test func accentsAndThinRules() throws {
    let area = CGRect(x: 0, y: 0, width: 120, height: 60)
    let background = try Backdrop(crop: area) { canvas in
        canvas.setFillColor(CGColor.black)
        canvas.fill(CGRect(x: 30, y: 33, width: 1.5, height: 1))
        canvas.fill(CGRect(x: 35, y: 33, width: 1.5, height: 1))
        canvas.fill(CGRect(x: 45, y: 19, width: 2, height: 6))
        canvas.fill(CGRect(x: 10, y: 18, width: 100, height: 0.6))
        canvas.fill(CGRect(x: 95, y: 10, width: 0.6, height: 30))
    }
    let line = CGRect(x: 15, y: 20, width: 65, height: 12)
    let fill = try #require(background.background(at: line))
    #expect(background.rightEdge(of: line, limit: 115, background: fill) < 95)
    background.erase(line, with: fill)
    let image = try #require(background.bitmap.makeImage())
    let gray = try #require(
        CGContext(
            data: nil, width: 600, height: 300, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
    gray.interpolationQuality = .none
    gray.draw(image, in: CGRect(x: 0, y: 0, width: 600, height: 300))
    let pixels = try #require(gray.data)
    func intensity(_ x: Int, _ y: Int) -> UInt8 {
        pixels.load(fromByteOffset: (299 - y) * gray.bytesPerRow + x, as: UInt8.self)
    }
    #expect(intensity(155, 167) == 255)
    #expect(intensity(178, 167) == 255)
    #expect(intensity(230, 97) == 255)
    #expect(intensity(230, 91) < 128)
    #expect(intensity(476, 120) < 128)
}

@Test func wrappingPreservesTheLastWord() throws {
    let box = CGRect(x: 0, y: 0, width: 110, height: 49)
    let style = SourceLine(text: "Text", bounds: box, size: 12, bold: false, color: .black)
    for value in [
        "There is no need to transfer any money.", "如银行信息未变，您无需采取任何行动。", "Donaudampfschifffahrtsgesellschaft",
    ] {
        let fit = try #require(Typesetting.fit(value, style: style, box: box))
        #expect(fit.lines.count > 1)
        let range = CTLineGetStringRange(try #require(fit.lines.last).0)
        #expect(range.location + range.length == value.utf16.count)
        for (line, point) in fit.lines {
            let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).offsetBy(dx: point.x, dy: point.y)
            #expect(box.insetBy(dx: -0.1, dy: -0.1).contains(ink))
        }
    }
}

@Test(arguments: TargetLanguage.allCases)
func localizedDeadlinesAndMovableFields(language: TargetLanguage) async throws {
    let source = Fixture.pdf(
        [
            [
                ("Bitte überweisen Sie 1.234,56 € bis zum 15. Mai 2030.", 28, 230),
                ("Die Erklärung muss uns am 18. März 2027 um 16:00 Uhr erreichen.", 28, 190),
                ("Die Leihe gilt vom 1. bis einschließlich 30. Juni 2027.", 28, 150),
                ("Ab dem 15.05.2030 beträgt die Frist 14 Kalendertage.", 28, 110),
                ("Die Kaution wird binnen fünf Werktagen erstattet.", 28, 70),
                ("Am 15. Mai 2030 und am 18. März 2031 ist das Büro zu.", 28, 30),
            ]
        ], width: 580, height: 280)
    let expected =
        language == .chinese
        ? [
            "请最迟于2030 年 5 月 15 日（含当日）转账1.234,56 €。",
            "您的答复须在2027年3月18日16:00送达。",
            "借期为 2027 年 6 月 1 日至 30 日（含首尾两日）。",
            "从15.05.2030起，期限为14个日历日。",
            "押金将在五个工作日内退还。",
            "办公室将于2030年5月15日和2031年3月18日关闭。",
        ]
        : [
            "By 15 May 2030, please transfer 1.234,56 €.",
            "We must receive your response by 16:00 on 18 March 2027.",
            "The loan runs from 1 June to 30 June 2027 inclusive.",
            "The 14-day period starts on 15.05.2030.",
            "We will refund the deposit within five working days.",
            "The office is closed on 15 May 2030 and 18 March 2031.",
        ]
    let output = try await convert(source, to: language) { blocks, _ in
        #expect(blocks.count == expected.count)
        return Dictionary(uniqueKeysWithValues: zip(blocks.map(\.id), expected))
    }
    #expect(output.warnings.isEmpty)
    let doc = try #require(PDFDocument(data: output.pdf))
    let (_, right) = halves(try #require(doc.page(at: 0)))
    let compact = right.filter { !$0.isWhitespace }
    for value in expected {
        #expect(compact.contains(value.filter { !$0.isWhitespace }))
    }
}

@Test func changedDatesAndAmountsStayInGerman() async throws {
    let source = Fixture.pdf(
        [
            [
                ("Brief", 28, 230),
                ("Frist am 18. März 2027 um 16:00 Uhr.", 28, 190),
                ("Vom 1. bis einschließlich 30. Juni 2027.", 28, 150),
                ("Saldo am 15. Mai 2030 ist −6,70 €.", 28, 110),
                ("Frist am 15.05.2030 um 16:00 Uhr.", 28, 70),
                ("Termine am 8. März 2027 und 18. März 2027.", 28, 30),
            ]
        ], width: 520, height: 280)
    for language in TargetLanguage.allCases {
        let answers =
            language == .chinese
            ? [
                "信件", "截止时间为2027年4月18日16:00。", "2027年6月30日至1日（含首尾两日）。",
                "2030年5月15日的余额为+6,70 €。", "截止时间为2030年5月15日16:00。", "日期为2027年3月18日和2027年3月8日。",
            ]
            : [
                "Letter", "Deadline at 16:00 on 18 April 2027.", "From 30 June to 1 June 2027 inclusive.",
                "Balance on 15 May 2030 is −6,71 €.", "Deadline on 15.05.2030 at 16:30.",
                "Dates on 18 March 2027 and 8 March 2027.",
            ]
        let result = try await convert(source, to: language) { blocks, _ in
            Dictionary(uniqueKeysWithValues: zip(blocks.map(\.id), answers))
        }
        #expect(result.warnings == [.fieldMismatch(page: 1, count: 5)])
        let doc = try #require(PDFDocument(data: result.pdf))
        let (_, right) = halves(try #require(doc.page(at: 0)))
        for text in ["18. März 2027", "30. Juni 2027", "−6,70 €", "15.05.2030", "8. März 2027"] {
            #expect(right.contains(text))
        }
    }
}

@Test(arguments: TargetLanguage.allCases)
func signedValuesStayInTheirColumns(language: TargetLanguage) async throws {
    let source = Fixture.pdf(
        [
            [
                ("Artikel", 24, 200), ("2", 140, 200), ("−7,25 €", 190, 200), ("−14,50 €", 285, 200),
                ("Gebühr", 24, 160), ("1", 140, 160), ("−8,00 €", 155, 160), ("−8,00 €", 285, 160),
                ("Saldo", 24, 100), ("−22,50 €", 285, 100),
                ("Beleg DE-042", 24, 50),
            ]
        ], width: 360)
    let result = try await convert(source, to: language) { blocks, target in
        #expect(blocks.map(\.text) == ["Artikel", "Gebühr", "Saldo", "Beleg DE-042"])
        let labels =
            target == .english
            ? ["Item", "Charge", "Closing balance", "Invoice DE-042"] : ["项目", "费用", "结算余额", "单据 DE-042"]
        return Dictionary(uniqueKeysWithValues: zip(blocks.map(\.id), labels))
    }
    #expect(result.warnings.isEmpty)
    let document = try #require(PDFDocument(data: result.pdf))
    let page = try #require(document.page(at: 0))
    let layout = try PageLayout(page: page, number: 1)
    let right = layout.blocks.filter { $0.bounds.minX >= 360 }
    for (text, x, y) in [
        ("2", 140, 200), ("−7,25 €", 190, 200), ("−14,50 €", 285, 200), ("1", 140, 160),
        ("−8,00 €", 155, 160), ("−8,00 €", 285, 160), ("−22,50 €", 285, 100),
    ] {
        #expect(
            right.contains { block in
                block.text == text && abs(block.bounds.minX - CGFloat(360 + x)) < 2
                    && abs(block.bounds.midY - CGFloat(y)) < 6
            })
    }
}

@Test func rightAlignedHeadersCanWrapAboveAmounts() async throws {
    let source = Fixture.pdf([
        [
            ("Bau", 25, 140), ("4", 183, 140), ("30,00 €", 267, 140),
        ]
    ]) { context in
        let font = NSFont(name: "Helvetica-Bold", size: 12)!
        for (text, right) in [("Typ", 46), ("Stück", 190), ("Pfand", 307)] {
            let line = CTLineCreateWithAttributedString(
                NSAttributedString(string: text, attributes: [.font: font]))
            let width = CTLineGetTypographicBounds(line, nil, nil, nil)
            context.textPosition = CGPoint(x: CGFloat(right) - width, y: 180)
            CTLineDraw(line, context)
        }
    }
    let result = try await convert(source) { blocks, _ in
        let labels = [
            "Typ": "Type of equipment", "Stück": "Quantity", "Pfand": "Security deposit", "Bau": "Build",
        ]
        return Dictionary(uniqueKeysWithValues: blocks.map { ($0.id, labels[$0.text] ?? "") })
    }
    #expect(result.warnings.isEmpty)
    let document = try #require(PDFDocument(data: result.pdf))
    let page = try #require(document.page(at: 0))
    let first = try #require(document.findString("equipment", withOptions: []).first)
    #expect(abs(first.bounds(for: page).minX - 365) < 2)
    #expect(first.bounds(for: page).height >= 10)
    for (word, edge) in [("Quantity", 190), ("Security", 307), ("deposit", 307)] {
        let selection = try #require(document.findString(word, withOptions: []).first)
        #expect(abs(selection.bounds(for: page).maxX - CGFloat(edge + 340)) < 2)
        #expect(selection.bounds(for: page).height >= 10)
    }
}

@Test func pageMarkersGrowLeftOnlyInClearFooterSpace() async throws {
    let width: CGFloat = 460
    let markerX: CGFloat = 360
    for (neighborX, rule) in [(26, false), (26, true), (240, false)] {
        let source = Fixture.pdf(
            [[("Hinweise", CGFloat(neighborX), 22), ("Seite 4 von 9", markerX, 22)]],
            width: width, height: 360
        ) { context in
            if rule { context.fill(CGRect(x: markerX - 7, y: 18, width: 1, height: 20)) }
        }
        let result = try await convert(source, to: .chinese) { blocks, _ in
            Dictionary(
                uniqueKeysWithValues: blocks.map {
                    ($0.id, $0.text == "Hinweise" ? "注意事项" : "第 4 页，共 9 页")
                })
        }
        #expect(result.warnings.isEmpty)
        let document = try #require(PDFDocument(data: result.pdf))
        let page = try #require(document.page(at: 0))
        let left = try #require(document.findString("9", withOptions: []).first).bounds(for: page)
        let text = try #require(page.attributedString)
        let index = (text.string as NSString).range(of: "第").location
        try #require(index != NSNotFound)
        let font = try #require(text.attribute(.font, at: index, effectiveRange: nil) as? NSFont)
        if !rule && neighborX == 26 {
            #expect(abs(font.pointSize - 12) < 0.1)
            let end = try #require(document.findString("页", withOptions: []).last)
            #expect(abs(end.bounds(for: page).maxX - width - left.maxX) < 1)
        } else {
            #expect(font.pointSize < 11)
            let start = try #require(document.findString("第", withOptions: []).first)
            #expect(start.bounds(for: page).minX >= width + markerX - 1)
        }
    }
}
