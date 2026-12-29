import PDFKit

enum Fixture {
    static func pdf(
        _ pages: [[(String, CGFloat, CGFloat)]],
        width: CGFloat = 340, height: CGFloat = 260,
        draw: (CGContext) -> Void = { _ in }
    ) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: width, height: height)
        let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &box, nil)!
        for lines in pages {
            context.beginPDFPage(nil)
            draw(context)
            for (text, x, y) in lines {
                let string = NSAttributedString(
                    string: text, attributes: [.font: NSFont(name: "Helvetica", size: 12)!])
                context.textPosition = CGPoint(x: x, y: y)
                CTLineDraw(CTLineCreateWithAttributedString(string), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    static func mixedPages() -> Data {
        let page: [(String, CGFloat, CGFloat)] = [
            ("Vertragsbedingungen", 40, 190),
            ("Beitrag", 40, 136), ("-12,04 €", 182, 136),
            ("Kundennummer", 40, 106), ("DE-042", 182, 106),
            ("Zustimmung", 61, 58),
        ]
        let data = pdf(Array(repeating: page, count: 4)) { context in
            context.setLineWidth(1)
            context.setStrokeColor(CGColor(gray: 0.3, alpha: 1))
            context.stroke(CGRect(x: 40, y: 57, width: 10, height: 10))
            context.stroke(CGRect(x: 32, y: 95, width: 230, height: 60))
            context.strokeLineSegments(between: [
                CGPoint(x: 32, y: 125), CGPoint(x: 262, y: 125),
                CGPoint(x: 165, y: 95), CGPoint(x: 165, y: 155),
            ])
        }
        let doc = PDFDocument(data: data)!
        for i in 0..<4 {
            let item = doc.page(at: i)!
            item.rotation = i * 90
            item.setBounds(CGRect(x: 15, y: 25, width: 285 + 5 * i, height: 200 + 4 * i), for: .cropBox)
        }
        return doc.dataRepresentation()!
    }
}
