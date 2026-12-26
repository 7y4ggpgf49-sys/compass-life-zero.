import SwiftUI
import PhotosUI
import CoreTransferable
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct MediaDesk: View {
    var body: some View {
        List {
            Section {
                NavigationLink { PhotoAdjustments() } label: {
                    Label("Edit a photo", systemImage: "slider.horizontal.3")
                }
                NavigationLink { PDFMarkupDesk() } label: {
                    Label("Annotate a PDF", systemImage: "highlighter")
                }
            } footer: {
                Text("Edits stay on this device until you export or share. Save a copy before leaving the editor.")
            }
        }.navigationTitle("Photos and PDFs")
    }
}

struct MediaCopy: FileDocument {
    static var readableContentTypes: [UTType] { [.jpeg, .pdf] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct SharedJPEG: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { item in item.data }
            .suggestedFileName("Compass-photo.jpg")
    }
}

private struct PhotoRecipe: Equatable, Sendable {
    var brightness = 0.0
    var contrast = 1.0
    var saturation = 1.0
    var turns = 0

    func render(source: CGImage, context: CIContext) throws -> Data {
        let orientation: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        let adjusted = CIImage(cgImage: source)
            .oriented(orientation[turns])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: brightness,
                kCIInputContrastKey: contrast,
                kCIInputSaturationKey: saturation
            ])
        let white = CIImage(color: .white).cropped(to: adjusted.extent)
        let buffer = NSMutableData()
        guard let pixels = context.createCGImage(adjusted.composited(over: white), from: adjusted.extent),
              let writer = CGImageDestinationCreateWithData(buffer as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        // Re-encode pixels only. Never copy the original image properties or auxiliary data.
        CGImageDestinationAddImage(writer, pixels, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        guard CGImageDestinationFinalize(writer),
              let check = CGImageSourceCreateWithData(buffer as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(check, 0, nil) as? [String: Any],
              properties[kCGImagePropertyGPSDictionary as String] == nil,
              CGImageSourceCreateImageAtIndex(check, 0, nil) != nil else { throw CocoaError(.fileWriteUnknown) }
        return buffer as Data
    }
}

private actor PhotoRenderer {
    private let context = CIContext(options: [.cacheIntermediates: false])
    private var original: Data?
    private var thumbnail: CGImage?

    func load(_ data: Data) throws {
        guard data.count <= 40_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let image = try decode(data, maxSide: 960)
        try Task.checkCancellation()
        original = data
        thumbnail = image
    }

    private func decode(_ data: Data, maxSide: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw CocoaError(.fileReadCorruptFile) }
        return image
    }

    func render(_ recipe: PhotoRecipe, full: Bool) throws -> Data {
        try Task.checkCancellation()
        guard let original, let thumbnail else { throw CocoaError(.fileReadCorruptFile) }
        let pixels = full ? try decode(original, maxSide: 4096) : thumbnail
        return try recipe.render(source: pixels, context: context)
    }
}

private struct PhotoAdjustments: View {
    @State private var item: PhotosPickerItem?
    @State private var renderer = PhotoRenderer()
    @State private var preview: UIImage?
    @State private var recipe = PhotoRecipe()
    @State private var output: MediaCopy?
    @State private var exporting = false
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        Form {
            Section {
                PhotosPicker(selection: $item, matching: .images) {
                    Label(preview == nil ? "Choose a photo" : "Replace photo and edits", systemImage: "photo")
                }.disabled(busy)
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: 320)
                        .accessibilityLabel("Edited photo preview")
                }
                if busy { ProgressView() }
                if !status.isEmpty { Text(status).font(.caption) }
            } footer: {
                Text("Choose a photo up to 40 MB. JPEG copies are limited to 4096 pixels per side. Original metadata is omitted. Check for sensitive details visible in the image.")
            }
            if preview != nil {
                Section("Adjust") {
                    control("Brightness", $recipe.brightness, -0.4...0.4)
                    control("Contrast", $recipe.contrast, 0.5...1.5)
                    control("Saturation", $recipe.saturation, 0...2)
                    Button("Rotate clockwise") { recipe.turns = (recipe.turns + 1) % 4 }
                    Button("Reset edits") { recipe = PhotoRecipe() }
                }.disabled(busy)
                Section {
                    if let output {
                        Button("Save JPEG to Files") { exporting = true }
                        ShareLink(item: SharedJPEG(data: output.data), preview: SharePreview("Compass photo", image: Image(systemName: "photo")))
                    } else {
                        Button("Prepare JPEG copy") { Task { await render(full: true) } }.disabled(busy)
                    }
                }
            }
        }
        .navigationTitle("Photo editor")
        .task(id: item) {
            guard let item else { return }
            busy = true
            defer { busy = false }
            do {
                guard let bytes = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadCorruptFile) }
                try await renderer.load(bytes)
                output = nil
                recipe = PhotoRecipe()
                await render(full: false)
            } catch { status = error.localizedDescription }
        }
        .onChange(of: recipe) { _, _ in output = nil }
        .task(id: recipe) {
            guard preview != nil, !busy else { return }
            do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
            await render(full: false)
        }
        .fileExporter(isPresented: $exporting, document: output, contentType: .jpeg, defaultFilename: "Compass-photo") { result in
            do { _ = try result.get(); status = "JPEG saved." }
            catch { status = error.localizedDescription }
        }
    }

    private func control(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading) {
            Text(title)
            Slider(value: value, in: range, step: 0.05) { Text(title) }
        }
    }

    private func render(full: Bool) async {
        let snapshot = recipe
        if full { busy = true }
        defer { if full { busy = false } }
        do {
            let data = try await renderer.render(snapshot, full: full)
            guard !Task.isCancelled, snapshot == recipe else { return }
            if full { output = MediaCopy(data) }
            else { preview = UIImage(data: data) }
            status = ""
        } catch {
            if !Task.isCancelled { status = error.localizedDescription }
        }
    }
}
