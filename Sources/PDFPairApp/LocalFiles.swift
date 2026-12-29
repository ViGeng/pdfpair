import Darwin
import Foundation
import PairCore

struct FileVersion: Equatable, Sendable {
  let device: dev_t
  let inode: ino_t
  let size: off_t
  let modified: timespec
  let changed: timespec
  private let writeGeneration: UInt32?

  static func == (lhs: FileVersion, rhs: FileVersion) -> Bool {
    lhs.sameDocument(as: rhs)
      && lhs.changed.tv_sec == rhs.changed.tv_sec && lhs.changed.tv_nsec == rhs.changed.tv_nsec
  }

  private func sameDocument(as other: FileVersion) -> Bool {
    device == other.device && inode == other.inode && size == other.size
      && modified.tv_sec == other.modified.tv_sec && modified.tv_nsec == other.modified.tv_nsec
      && writeGeneration == other.writeGeneration
  }

  func canReview(_ current: FileVersion) -> Bool {
    self == current || (writeGeneration != nil && sameDocument(as: current))
  }

  private init(_ info: stat, generation: UInt32?) throws {
    guard info.st_mode & S_IFMT == S_IFREG else { throw AppFailure.changed }
    device = info.st_dev
    inode = info.st_ino
    size = info.st_size
    modified = info.st_mtimespec
    changed = info.st_ctimespec
    writeGeneration = generation
  }

  // Finder can update the last-used attribute without writing the data fork.
  // Volumes without a write counter must still pass the full timestamp check.
  private static func generation(
    _ read: (UnsafeMutableRawPointer, UnsafeMutableRawPointer, Int, UInt32) -> Int32
  ) -> UInt32? {
    var request = attrlist()
    request.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
    request.commonattr = UInt32(ATTR_CMN_GEN_COUNT)
    var result: (length: UInt32, generation: UInt32) = (0, 0)
    let size = MemoryLayout.size(ofValue: result)
    guard read(&request, &result, size, UInt32(FSOPT_ATTR_CMN_EXTENDED)) == 0,
      result.length == size, result.generation != 0
    else { return nil }
    return result.generation
  }

  static func selected(_ url: URL) throws -> FileVersion {
    let generation = generation { getattrlist(url.path, $0, $1, $2, $3 | UInt32(FSOPT_NOFOLLOW)) }
    var info = stat()
    guard lstat(url.path, &info) == 0 else { throw AppFailure.changed }
    return try FileVersion(info, generation: generation)
  }

  func verify(_ descriptor: Int32) throws {
    let generation = Self.generation { fgetattrlist(descriptor, $0, $1, $2, $3) }
    var info = stat()
    guard fstat(descriptor, &info) == 0, try FileVersion(info, generation: generation) == self
    else {
      throw AppFailure.changed
    }
  }
}

struct Destination: Equatable, Sendable {
  let url: URL
  let device: dev_t
  let inode: ino_t

  init(_ url: URL) throws {
    var info = stat()
    guard url.isFileURL, lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR else {
      throw AppFailure.output
    }
    self.url = url
    device = info.st_dev
    inode = info.st_ino
  }

  func openDirectory() throws -> FileHandle {
    let descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
    guard descriptor >= 0 else { throw AppFailure.output }
    let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    var info = stat()
    guard fstat(descriptor, &info) == 0, device == info.st_dev, inode == info.st_ino else {
      throw AppFailure.output
    }
    return handle
  }
}

enum Source: Equatable, Sendable {
  case file(URL)
  case example

  func name(in language: InterfaceLanguage) -> String {
    switch self {
    case .file(let url): return url.lastPathComponent
    case .example: return language.text("Example · German payment notice", "示例 · 德语付款通知")
    }
  }

  var folder: URL? {
    if case .file(let url) = self { return url.deletingLastPathComponent() }
    return nil
  }

  static let limit = 64 * 1024 * 1024

  func path(in language: InterfaceLanguage) -> String {
    if case .file(let url) = self { return url.path(percentEncoded: false) }
    return name(in: language)
  }

  static func selected(_ urls: [URL]) throws -> Source {
    guard urls.count == 1, let url = urls.first, url.isFileURL,
      (url.host ?? "").isEmpty || url.host == "localhost",
      url.pathExtension.lowercased() == "pdf",
      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    else { throw AppFailure.selection }
    return .file(url)
  }

  func read(version: FileVersion?) async throws -> Data {
    guard case .file(let url) = self else { return try Example.document() }
    try Task.checkCancellation()
    guard let version else { throw AppFailure.changed }
    let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
    guard descriptor >= 0 else { throw AppFailure.changed }
    let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    defer { try? file.close() }
    try version.verify(descriptor)
    var result = Data()
    while true {
      try Task.checkCancellation()
      do {
        guard let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty else { break }
        result.append(chunk)
      } catch { throw AppFailure.source }
      if result.count > Self.limit { throw PairError.tooLarge }
    }
    try version.verify(descriptor)
    guard result.count == version.size, try FileVersion.selected(url) == version else {
      throw AppFailure.changed
    }
    guard !result.isEmpty else { throw PairError.invalidPDF }
    return result
  }
}

enum Output {
  /// Stage privately in the destination directory. Publication is the cancellation cutoff.
  static func publish(
    _ data: Data, in destination: Destination, source: Source, target: TargetLanguage,
    layout: ExportLayout = .sideBySide, language: InterfaceLanguage = .english
  )
    async throws -> URL
  {
    try Task.checkCancellation()
    guard data.starts(with: Data("%PDF-".utf8)) else {
      throw PairError.renderFailed
    }
    let directory = try destination.openDirectory()
    defer { try? directory.close() }
    let fd = directory.fileDescriptor
    let staged = ".pdfpair-\(UUID().uuidString).tmp"
    let descriptor = openat(fd, staged, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
    guard descriptor >= 0 else { throw AppFailure.output }
    defer { unlinkat(fd, staged, 0) }
    let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    do {
      try file.write(contentsOf: data)
      try file.close()
    } catch { throw AppFailure.output }

    let stem = (source.name(in: language) as NSString).deletingPathExtension
    var shortened = ""
    for character in stem {
      if shortened.utf8.count + character.utf8.count > 180 { break }
      shortened.append(character)
    }
    let base =
      (shortened.isEmpty || shortened.hasPrefix(".") ? "PDFPair" : shortened) + " - "
      + target.rawValue + (layout == .translationOnly ? " - translation" : "")
    for number in 1...9999 {
      try Task.checkCancellation()
      let suffix = number == 1 ? "" : " (\(number))"
      let name = base + suffix + ".pdf"
      if renameatx_np(fd, staged, fd, name, UInt32(RENAME_EXCL)) == 0 {
        return destination.url.appendingPathComponent(name)
      }
      guard errno == EEXIST else { throw AppFailure.output }
    }
    throw AppFailure.output
  }
}
