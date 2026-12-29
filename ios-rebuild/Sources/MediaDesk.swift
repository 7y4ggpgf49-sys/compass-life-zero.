import SwiftUI
import PhotosUI
import AVFoundation
import CoreTransferable
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct MediaDesk: View {
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                NavigationLink { PhotoAdjustments() } label: {
                    VStack(alignment:.leading,spacing:18) {
                        LinearGradient(colors:[.indigo,.pink,.orange],startPoint:.leading,endPoint:.trailing)
                            .mask(Image(systemName:"camera.filters").resizable().scaledToFit())
                            .frame(height:108).accessibilityHidden(true)
                        Label("Edit a photo",systemImage:"slider.horizontal.3").font(.title2.bold())
                    }.padding(22).compassCard(28,refract:true).fridayLens()
                }
                NavigationLink { PDFMarkupDesk() } label: {
                    HStack(spacing:18) {
                        Image(systemName:"doc.richtext").font(.largeTitle).foregroundStyle(.red)
                        Text("Annotate a PDF").font(.headline)
                        Spacer()
                        Image(systemName:"highlighter")
                    }.padding(22).compassCard(18).fridayLens()
                }
                Text("Edits stay on this device until you export or share. Save a copy before leaving the editor.")
                    .font(.footnote).foregroundStyle(.secondary)
            }.buttonStyle(.plain).padding()
        }.background { CompassSky() }.pageIdentity("MediaDesk").navigationTitle("Photos and PDFs")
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
    var ratio = "Original"
    var mirrored = false
    var sharpness = 0.0
    var shading = 0.0
    var quality = 0.92
    var maxSide = 4096

    func render(source: CGImage, context: CIContext) throws -> Data {
        let orientation: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        var adjusted = CIImage(cgImage: source)
            .oriented(orientation[turns])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: brightness,
                kCIInputContrastKey: contrast,
                kCIInputSaturationKey: saturation
            ])
        if mirrored { adjusted = adjusted.oriented(.upMirrored) }
        if let aspect = ["Square": CGFloat(1), "Portrait": CGFloat(4.0/5), "Wide": CGFloat(16.0/9)][ratio] {
            let box = adjusted.extent
            let width = max(1, floor(min(box.width, box.height * aspect)))
            let height = max(1, floor(min(box.height, box.width / aspect)))
            adjusted = adjusted.cropped(to: CGRect(x: floor(box.midX - width / 2),
                                                   y: floor(box.midY - height / 2), width: width, height: height))
        }
        let extent = adjusted.extent
        if sharpness > 0 {
            adjusted = adjusted.clampedToExtent()
                .applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: sharpness])
                .cropped(to: extent)
        }
        if shading > 0 {
            adjusted = adjusted.applyingFilter("CIVignetteEffect", parameters: [
                kCIInputIntensityKey: shading,
                kCIInputCenterKey: CIVector(x: extent.midX, y: extent.midY),
                kCIInputRadiusKey: min(extent.width, extent.height) * 0.43
            ]).cropped(to: extent)
        }
        let white = CIImage(color: .white).cropped(to: adjusted.extent)
        let buffer = NSMutableData()
        guard let pixels = context.createCGImage(adjusted.composited(over: white), from: adjusted.extent),
              let writer = CGImageDestinationCreateWithData(buffer as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        // Re-encode pixels only. Never copy the original image properties or auxiliary data.
        CGImageDestinationAddImage(writer, pixels, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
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

    func load(_ data: Data) throws -> [String] {
        guard data.count <= 40_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let image = try decode(data, maxSide: 960)
        try Task.checkCancellation()
        original = data
        thumbnail = image
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] else { return [] }
        var details: [String] = []
        if let aperture = exif[kCGImagePropertyExifFNumber as String] as? NSNumber {
            details.append("Aperture · f/" + aperture.stringValue)
        }
        if let time = exif[kCGImagePropertyExifExposureTime as String] as? NSNumber {
            details.append("Exposure · " + time.stringValue + " s")
        }
        if let length = exif[kCGImagePropertyExifFocalLength as String] as? NSNumber {
            details.append("Focal length · " + length.stringValue + " mm")
        }
        return details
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
        let pixels = full || recipe.maxSide < 960 ? try decode(original, maxSide: recipe.maxSide) : thumbnail
        return try recipe.render(source: pixels, context: context)
    }
}

private struct PhotoAdjustments: View {
    @State private var panel = 0
    @State private var cameraOpen = false
    @State private var item: PhotosPickerItem?
    @State private var renderer = PhotoRenderer()
    @State private var preview: UIImage?
    @State private var recipe = PhotoRecipe()
    @State private var exposure: [String] = []
    @State private var output: MediaCopy?
    @State private var exporting = false
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
            VStack(alignment:.leading,spacing:10) {
                Button(preview == nil ? "Take a photo" : "Capture replacement photo") {
                    Task {
                        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { status = "Camera unavailable."; return }
                        guard await AVCaptureDevice.requestAccess(for: .video) else { status = "Enable Camera access in Settings."; return }
                        cameraOpen = true
                    }
                }.disabled(busy)
                PhotosPicker(selection: $item, matching: .images) {
                    Label(preview == nil ? "Choose a photo" : "Replace photo and edits", systemImage: "photo")
                }.disabled(busy)
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: 320)
                        .accessibilityLabel("Edited photo preview")
                }
                if busy { ProgressView() }
                if !status.isEmpty { Text(status).font(.caption) }
            }
            Group {
                Text("Choose a photo up to 40 MB. JPEG copies are limited to 4096 pixels per side. Original metadata is omitted. Check for sensitive details visible in the image.")
            }
            if preview != nil {
                if !exposure.isEmpty {
                    DisclosureGroup("Original camera settings") {
                        ForEach(exposure, id: \.self) { Text($0) }
                    }
                }
                Picker("Editing tools",selection:$panel) {
                    Text("Light").tag(0)
                    Text("Shape").tag(1)
                    Text("Export").tag(2)
                }.pickerStyle(.segmented)
                VStack(alignment:.leading,spacing:12) {
                    if panel == 0 {
                    control("Brightness", $recipe.brightness, -0.4...0.4)
                    control("Contrast", $recipe.contrast, 0.5...1.5)
                    control("Saturation", $recipe.saturation, 0...2)
                    control("Luminance sharpness", $recipe.sharpness, 0...2)
                    control("Vignette", $recipe.shading, 0...1)
                    } else if panel == 1 {
                    Picker("Center crop", selection: $recipe.ratio) {
                        Text("Original").tag("Original")
                        Text("Square · 1:1").tag("Square")
                        Text("Portrait · 4:5").tag("Portrait")
                        Text("Wide · 16:9").tag("Wide")
                    }
                    Toggle("Mirror horizontally", isOn: $recipe.mirrored)
                    Button("Rotate clockwise") { recipe.turns = (recipe.turns + 1) % 4 }
                    }
                    if panel != 2 { Button("Reset edits") { recipe = PhotoRecipe() } }
                }.disabled(busy)
                if panel == 2 { VStack(alignment:.leading,spacing:12) {
                    Picker("Maximum edge before crop", selection: $recipe.maxSide) {
                        ForEach([640, 1280, 2048, 4096], id: \.self) { Text("\($0) px").tag($0) }
                    }
                    control("JPEG quality · \(Int((recipe.quality * 100).rounded()))%", $recipe.quality, 0.4...1)
                    if let output {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(output.data.count), countStyle: .file))
                        Button("Save JPEG to Files") { exporting = true }
                        ShareLink(item: SharedJPEG(data: output.data), preview: SharePreview("Compass photo", image: Image(systemName: "photo")))
                    } else {
                        Button("Prepare JPEG copy") { Task { await render(full: true) } }.disabled(busy)
                    }
                }.disabled(busy) }
            }
            }.padding()
        }.background { CompassSky() }
        .pageIdentity("PhotoAdjustments").navigationTitle("Photo editor")
        .fullScreenCover(isPresented: $cameraOpen) {
            FieldCamera { image in
                cameraOpen = false
                guard let image else { return }
                guard let bytes = image.jpegData(compressionQuality: 0.98) else { status = "Capture could not be decoded."; return }
                Task {
                    busy = true
                    defer { busy = false }
                    do {
                        exposure = try await renderer.load(bytes)
                        item = nil
                        output = nil
                        recipe = PhotoRecipe()
                        await render(full: false)
                    } catch { status = error.localizedDescription }
                }
            }.ignoresSafeArea()
        }
        .task(id: item) {
            guard let item else { return }
            busy = true
            defer { busy = false }
            do {
                guard let bytes = try await item.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadCorruptFile) }
                exposure = try await renderer.load(bytes)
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
