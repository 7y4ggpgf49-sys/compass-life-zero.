import SwiftUI
import CoreGraphics
import CoreText
import UniformTypeIdentifiers

private enum ReportFormat:String,CaseIterable {
    case text = "TXT", json = "JSON", pdf = "PDF"
    var type:UTType {
        switch self {
        case .text: return .plainText
        case .json: return .json
        case .pdf: return .pdf
        }
    }
}

/// The Studio editor intentionally caps drafts at 500 kB. A complete verification
/// inventory can be larger. Paginate a few sections at a time with Core Text,
/// streaming pages to a protected temporary directory without assembling a bitmap.
private struct ReviewFile:FileDocument {
    static var readableContentTypes:[UTType] { [.plainText,.json,.pdf] }
    let url:URL
    init(configuration:ReadConfiguration) throws { throw CocoaError(.fileReadUnsupportedScheme) }
    init(_ url:URL) { self.url = url }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(url:url,options:.immediate)
    }

    static func pdf(_ content:String,to url:URL) throws {
        var bounds = CGRect(x:0,y:0,width:612,height:792)
        guard let pdf = CGContext(url as CFURL,mediaBox:&bounds,nil) else { throw CocoaError(.fileWriteUnknown) }
        let font = CTFontCreateWithName("Helvetica" as CFString,10.5,nil)
        let path = CGPath(rect:bounds.insetBy(dx:38,dy:46),transform:nil)
        let attributes = [NSAttributedString.Key(kCTFontAttributeName as String):font]
        var page = 0
        var remainder = content[...]
        while !remainder.isEmpty {
            try Task.checkCancellation()
            let chunk = remainder.prefix(28_000)
            let end = chunk.endIndex == remainder.endIndex ? chunk.endIndex : (chunk.lastIndex(of:"\n").map { remainder.index(after:$0) } ?? chunk.endIndex)
            let section = String(remainder[..<end])
            remainder = remainder[end...]
            try autoreleasepool {
                let string = NSAttributedString(string:section,attributes:attributes)
                let setter = CTFramesetterCreateWithAttributedString(string as CFAttributedString)
                var offset = 0
                while offset < string.length {
                    try Task.checkCancellation()
                    let frame = CTFramesetterCreateFrame(setter,CFRange(location:offset,length:0),path,nil)
                    let range = CTFrameGetVisibleStringRange(frame)
                    guard range.length > 0 else { throw CocoaError(.fileWriteUnknown) }
                    pdf.beginPDFPage(nil)
                    pdf.textMatrix = .identity
                    CTFrameDraw(frame,pdf)
                    page += 1
                    let footer = NSAttributedString(string:"Compass   /   Verification     •     \(page)",attributes:attributes)
                    pdf.textPosition = CGPoint(x:38,y:23)
                    CTLineDraw(CTLineCreateWithAttributedString(footer as CFAttributedString),pdf)
                    pdf.endPDFPage()
                    offset += range.length
                }
            }
        }
        pdf.closePDF()
        guard let check = CGPDFDocument(url as CFURL),page > 0,check.numberOfPages == page else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

private struct ReportPreview {
    let text:String
    let ranges:[Range<String.Index>]
    let url:URL
    init(report:VerificationReport,format:ReportFormat,folder:URL,directive:Bool) throws {
        let name = directive ? "Compass-Repairs" : "Compass-Verification"
        let destination = folder.appendingPathComponent(name+"."+format.rawValue.lowercased())
        let value:String
        if format == .json {
            let data = try report.json()
            value = String(decoding:data,as:UTF8.self)
            try data.write(to:destination,options:[.atomic,.completeFileProtection])
        } else {
            value = try report.text()
            if format == .pdf {
                try ReviewFile.pdf(value,to:destination)
            } else {
                try Data(value.utf8).write(to:destination,options:[.atomic,.completeFileProtection])
            }
        }
        var offsets:[Range<String.Index>] = []
        var start = value.startIndex
        while start < value.endIndex {
            try Task.checkCancellation()
            let slice = value[start...].prefix(3000)
            var end = slice.endIndex
            if end < value.endIndex,let newline = slice.lastIndex(of:"\n") { end = value.index(after:newline) }
            offsets.append(start..<end)
            start = end
        }
        ranges = offsets
        text = value
        url = destination
    }
}

struct VerificationExport:View {
    let items:[VerificationItem]
    let book:VerificationLedger
    let directive:Bool
    @Environment(\.dismiss) private var dismiss
    @State private var format = ReportFormat.text
    @State private var preview:ReportPreview?
    @State private var page = 0
    @State private var notice = ""
    @State private var exporting = false
    @State private var retry = UUID()

    @MainActor private func prepare() async {
        notice = ""
        page = 0
        if let preview { try? FileManager.default.removeItem(at:preview.url.deletingLastPathComponent()) }
        preview = nil
        let entries = items, ledger = book, chosen = format, repair = directive
        let store = VerificationStore.shared
        var setup = [String:SetupState]()
        for entry in entries { setup[entry.id] = store.setup(entry) }
        let setupSnapshot = setup
        let crash = Stability.shared
        let metrics = VerificationReport.Snapshot(crashAndHangReports:crash.reports.count,
            completedTestReports:crash.runs.count,thermalState:ProcessInfo.processInfo.thermalState.rawValue,
            availableMemoryMB:crash.point.freeMB > 0 ? crash.point.freeMB : nil,checkpointTime:crash.point.time)
        // Deliberately exclude provider descriptions, account IDs and API payloads.
        let probes = ConnectionEngine.shared.ledger.records.map { record in
            VerificationReport.Probe(id:record.adapter.id,at:record.when,build:VerificationReport.version(record.build),
                automatic:record.automatic,confirmed:record.passed,failed:record.failed,code:record.status)
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        let job = Task.detached(priority:.utility) { () throws -> ReportPreview in
            let report = try VerificationReport(items:entries,book:ledger,setup:setupSnapshot,directive:repair,snapshot:metrics,probes:probes)
            try Task.checkCancellation()
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,
                                                    attributes:[.protectionKey:FileProtectionType.complete])
            return try ReportPreview(report:report,format:chosen,folder:folder,directive:repair)
        }
        do {
            let result = try await withTaskCancellationHandler(operation:{ try await job.value },onCancel:{ job.cancel() })
            try Task.checkCancellation()
            preview = result
        } catch {
            try? FileManager.default.removeItem(at:folder)
            if !Task.isCancelled { notice = "Could not prepare the report. Unlock Compass, check free storage or choose a smaller selection." }
        }
    }

    private func copy(_ value:String) {
        UIPasteboard.general.setItems([[UTType.plainText.identifier:value]],
                                     options:[.localOnly:true,.expirationDate:Date().addingTimeInterval(600)])
        notice = "Copied on this device for 10 minutes."
    }
    @ViewBuilder private func controls(_ value:ReportPreview) -> some View {
        HStack {
            Button("Copy text") { copy(value.text) }
            Spacer()
            Button("Save") { exporting = true }
            Spacer()
            ShareLink(item:value.url)
        }.buttonStyle(.bordered)
        HStack {
            Button("Previous") { page = max(0,page-1) }.disabled(page <= 0)
            Spacer()
            Text("Part \(page+1) of \(value.ranges.count)").font(.caption)
            Spacer()
            Button("Next") { page += 1 }.disabled(page+1 >= value.ranges.count)
        }
        if value.ranges.indices.contains(page) {
            ScrollView {
                Text(verbatim:String(value.text[value.ranges[page]]))
                    .font(.footnote).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
            }.id(page)
        }
    }
    var body:some View {
        NavigationStack {
            VStack(spacing:14) {
                Picker("File format",selection:$format) {
                    ForEach(ReportFormat.allCases,id:\.self) { Text($0.rawValue) }
                }.pickerStyle(.segmented)
                Text("Review the selection before sharing. Comments and raw logs stay on this device. PDF preview shows the text only.")
                    .font(.caption).foregroundStyle(.secondary)
                if !notice.isEmpty { Text(notice).font(.footnote) }
                if let preview,preview.url.pathExtension.uppercased() == format.rawValue {
                    controls(preview)
                } else if !notice.isEmpty {
                    Button("Try again") { retry = UUID() }
                } else { ProgressView("Preparing report") }
                Spacer(minLength:0)
            }
            .padding()
            .navigationTitle(directive ? "Repair directive" : "Verification report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
            .task(id:format.rawValue+retry.uuidString) { await prepare() }
            .fileExporter(isPresented:$exporting,document:preview.map { ReviewFile($0.url) },
                          contentType:format.type,defaultFilename:directive ? "Compass-Repairs" : "Compass-Verification") { result in
                switch result {
                case .success: notice = "Saved."
                case .failure: notice = "Could not save the report. Check access and available storage."
                }
            }
            .onDisappear {
                if let preview { try? FileManager.default.removeItem(at:preview.url.deletingLastPathComponent()) }
            }
        }
    }
}
