import PDFKit
import PairCore

// Flattening only the translated background keeps the original text out of search and copy.
struct Backdrop {
    let bitmap: CGContext
    let crop: CGRect
    let scale: CGFloat

    init(crop: CGRect, draw: (CGContext) -> Void) throws {
        self.crop = crop
        scale = min(2.5, sqrt(4_000_000 / (crop.width * crop.height)))
        let width = Int(ceil(crop.width * scale))
        let height = Int(ceil(crop.height * scale))
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ), context.data != nil
        else { throw PairError.renderFailed }
        bitmap = context
        context.setFillColor(CGColor.white)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -crop.minX, y: -crop.minY)
        draw(context)
        context.flush()
    }

    private func pixel(_ x: CGFloat, _ y: CGFloat) -> UInt32 {
        let column = max(0, min(bitmap.width - 1, Int((x - crop.minX) * scale)))
        let row = max(0, min(bitmap.height - 1, bitmap.height - 1 - Int((y - crop.minY) * scale)))
        let offset = row * bitmap.bytesPerRow + 4 * column
        return bitmap.data!.load(fromByteOffset: offset, as: UInt32.self) & 0xFFFFFF
    }

    // Use the most frequent perimeter color to retain flat tinted headers and alternating rows.
    func background(at box: CGRect) -> UInt32? {
        var colors = [UInt32: Int]()
        var samples = 0
        for x in stride(from: box.minX, through: box.maxX, by: 1) {
            for y in [box.minY, box.maxY] {
                colors[pixel(x, y), default: 0] += 1
                samples += 1
            }
        }
        guard let mode = colors.max(by: { $0.value < $1.value }), mode.value * 2 > samples else { return nil }
        return mode.key
    }

    // Stop before vertical rules, nearby text, form controls and changes of fill color.
    func rightEdge(of box: CGRect, limit: CGFloat, background: UInt32) -> CGFloat {
        for x in stride(from: box.maxX + 1, to: limit, by: 1 / scale) {
            for y in stride(from: box.minY, through: box.maxY, by: 1) {
                if pixel(x, y) != background { return max(box.maxX, x - 2) }
            }
        }
        return limit
    }

    func isClear(_ area: CGRect, outside box: CGRect, color: UInt32) -> Bool {
        guard crop.contains(area) else { return false }
        for x in stride(from: area.minX, through: area.maxX, by: 1 / scale) {
            for y in stride(from: area.minY, through: area.maxY, by: 1 / scale) {
                if !box.contains(CGPoint(x: x, y: y)) && pixel(x, y) != color { return false }
            }
        }
        return true
    }

    func headerFrame(_ box: CGRect, left: CGFloat, right: CGFloat, color: UInt32) -> CGRect {
        var frame = box
        for x in stride(from: box.minX - 1, through: left, by: -1 / scale) {
            guard stride(from: box.minY, through: box.maxY, by: 1).allSatisfy({ pixel(x, $0) == color })
            else { break }
            frame.origin.x = x
        }
        frame.size.width = rightEdge(of: box, limit: right, background: color) - frame.minX
        // Grow symmetrically only over the same flat fill, stopping before rules.
        for dy in stride(from: CGFloat(1), through: box.height * 0.8, by: 1 / scale) {
            let low = box.minY - dy
            let high = box.maxY + dy
            guard low > crop.minY, high < crop.maxY,
                stride(from: frame.minX, through: frame.maxX, by: 1).allSatisfy({
                    pixel($0, low) == color && pixel($0, high) == color
                })
            else { break }
            frame.origin.y = low
            frame.size.height = high - low
        }
        return frame
    }

    func erase(_ box: CGRect, with color: UInt32) {
        bitmap.setFillColor(
            red: CGFloat(color & 255) / 255, green: CGFloat((color >> 8) & 255) / 255,
            blue: CGFloat(color >> 16) / 255, alpha: 1)
        // Font metrics can omit umlauts and descenders. Stop at horizontal rules.
        func padding(from edge: CGFloat, direction: CGFloat) -> CGFloat {
            var distance: CGFloat = 0
            let step = 0.5 / scale
            while distance < max(1, box.height * 0.2) {
                let y = edge + direction * distance
                let samples = stride(from: box.minX, through: box.maxX, by: 1)
                if samples.allSatisfy({ pixel($0, y) != color }) { break }
                distance += step
            }
            return distance
        }
        let above = padding(from: box.maxY, direction: 1)
        let below = padding(from: box.minY, direction: -1)
        bitmap.setShouldAntialias(false)
        bitmap.fill(
            CGRect(
                x: box.minX - 0.8, y: box.minY - below,
                width: box.width + 1.6, height: box.height + above + below))
    }

    func paint(in context: CGContext) throws {
        guard let image = bitmap.makeImage() else { throw PairError.renderFailed }
        let size = CGSize(width: CGFloat(bitmap.width) / scale, height: CGFloat(bitmap.height) / scale)
        context.draw(image, in: CGRect(origin: crop.origin, size: size))
    }
}
