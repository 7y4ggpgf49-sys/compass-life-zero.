import Foundation

// Preserve the editable model and original import side by side. An unchanged
// export after reopening must still take the byte-preserving path.
struct OfficeCheckpoint: Codable, Equatable {
    var word:Bool
    var rich:[OfficeParagraph]?
    var layout:WordLayout
    var formatTitle:Bool
    var text:String
    var sheets:[OfficeSheet]
    var page:Int
    var selected:Int
    var openedWord:Data?
    var openedSheet:Data?
    var openedBlocks:[OfficeParagraph]
    var openedLayout:WordLayout
    var openedPages:[OfficeSheet]

    var valid:Bool {
        sheets.indices.contains(page) && (0..<OfficeSheet.capacity).contains(selected)
            && sheets.count <= OfficeSheet.maximumSheets
            && (sheets + openedPages).allSatisfy { $0.cells.count == OfficeSheet.capacity }
            && layout.columns > 0 && openedLayout.columns > 0
    }
}
