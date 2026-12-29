import AppKit

// The two sheets share a baseline so the mark stays readable at Finder list size.
@MainActor
func draw(_ pixels: Int, to destination: URL) throws {
  let image = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  let graphics = NSGraphicsContext(bitmapImageRep: image)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = graphics
  defer { NSGraphicsContext.restoreGraphicsState() }
  let ctx = graphics.cgContext
  ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

  func panel(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat)
    -> NSBezierPath
  {
    NSBezierPath(
      roundedRect: NSRect(x: x, y: y, width: width, height: height),
      xRadius: radius, yRadius: radius)
  }
  let ink = NSColor(srgbRed: 0.06, green: 0.19, blue: 0.49, alpha: 1)
  let blue = NSColor(srgbRed: 0.10, green: 0.45, blue: 0.95, alpha: 1)
  let aqua = NSColor(srgbRed: 0.38, green: 0.96, blue: 0.88, alpha: 1)
  let base = panel(92, 92, 840, 840, 195)
  ctx.setShadow(
    offset: CGSize(width: 0, height: -12), blur: 20,
    color: NSColor.black.withAlphaComponent(0.22).cgColor)
  ink.setFill()
  base.fill()
  ctx.setShadow(offset: .zero, blur: 0, color: nil)
  NSGradient(starting: blue, ending: ink)!.draw(in: base, angle: -72)
  for (x, y, color, symbol) in [
    (CGFloat(205), CGFloat(325), NSColor.white, "A"), (465, 204, aqua, "文"),
  ] {
    ctx.saveGState()
    ctx.setShadow(
      offset: CGSize(width: -6, height: -13), blur: 19,
      color: ink.withAlphaComponent(0.35).cgColor)
    color.setFill()
    panel(x, y, 352, 492, 52).fill()
    ctx.restoreGState()
    let title = NSAttributedString(
      string: symbol,
      attributes: [
        .font: NSFont.systemFont(ofSize: 198, weight: .bold), .foregroundColor: ink,
      ])
    title.draw(at: NSPoint(x: x + (352 - title.size().width) / 2, y: y + 183))
    ink.withAlphaComponent(0.53).setFill()
    panel(x + 62, y + 134, 228, 24, 12).fill()
    panel(x + 62, y + 74, 152, 24, 12).fill()
  }
  try image.representation(using: .png, properties: [:])!.write(to: destination)
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for side in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let filename = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
    try draw(side * scale, to: folder.appendingPathComponent(filename))
  }
}
