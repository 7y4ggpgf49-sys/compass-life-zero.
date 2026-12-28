import Foundation
import PDFKit

@main
struct StudioTest {
    static func main() throws {
        let input = "  Thursday café 🍀\n\n"
        let text = try StudioDocument(text: input, pdf: false)
        precondition(String(data: text.data, encoding: .utf8) == input)
        let contents = "Beginning\n" + String(repeating: "Compass line\n", count: 260) + "Last line"
        let pdf = try StudioDocument(text: contents, pdf: true)
        guard let result = PDFDocument(data: pdf.data), result.pageCount > 1,
              let extracted = result.string else { fatalError("Unreadable PDF") }
        precondition(extracted.contains("Beginning") && extracted.contains("Last line"))
        precondition(extracted.components(separatedBy: "Compass line").count == 261)
        do {
            _ = try StudioDocument(text: String(repeating: "a", count: 500_001), pdf: true)
            fatalError("Oversized document accepted")
        } catch let error as CocoaError { precondition(error.code == .fileReadTooLarge) }
    }
}
