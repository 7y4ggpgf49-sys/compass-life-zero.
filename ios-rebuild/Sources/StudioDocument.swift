import SwiftUI
import UniformTypeIdentifiers
import CoreText
import CoreGraphics

struct StudioDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText, .pdf, .json, .javaScript] }
    let data: Data

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }

    init(text: String, pdf: Bool) throws {
        guard text.utf8.count <= 500_000 else { throw CocoaError(.fileReadTooLarge) }
        data = pdf ? try Self.render(text) : Data(text.utf8)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    // Core Text reports UTF-16 ranges. Advance by the actual glyph layout so
    // wrapped paragraphs, non-Latin scripts and emoji span pages correctly.
    private static func render(_ text: String) throws -> Data {
        let buffer = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: buffer as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &page, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        let content = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let framesetter = CTFramesetterCreateWithAttributedString(content as CFAttributedString)
        let path = CGPath(rect: page.insetBy(dx: 48, dy: 48), transform: nil)
        var offset = 0
        var pages = 0
        while offset < content.length {
            try Task.checkCancellation()
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0, pages < 500 else { throw CocoaError(.fileWriteUnknown) }
            context.beginPDFPage(nil)
            context.textMatrix = .identity
            CTFrameDraw(frame, context)
            context.endPDFPage()
            pages += 1
            offset += visible.length
        }
        context.closePDF()
        let result = buffer as Data
        guard let provider = CGDataProvider(data: result as CFData),
              let check = CGPDFDocument(provider), pages > 0, check.numberOfPages == pages else {
            throw CocoaError(.fileWriteUnknown)
        }
        return result
    }
}
