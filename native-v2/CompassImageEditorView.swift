import SwiftUI
import UIKit
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins
import UniformTypeIdentifiers

struct CompassImageFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents,
              contents.count <= 20 * 1024 * 1024 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct CompassImageEditorView: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var originalImage: UIImage?
    @State private var editedImage: UIImage?
    @State private var filter = "Original"
    @State private var brightness = 0.0
    @State private var saturation = 1.0
    @State private var rotation = 0
    @State private var exporting = false
    @State private var status = "Choose an image. Editing runs locally on this iPhone."
    @State private var exportDocument = CompassImageFileDocument(data: Data())
    private let context = CIContext(options: [.cacheIntermediates: false])

    var body: some View {
        List {
            Section("Image") {
                PhotosPicker(selection: $selectedItem, matching: .images, photoLibrary: .shared()) {
                    Label("Choose photo", systemImage: "photo")
                }
                if let editedImage {
                    Image(uiImage: editedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 360)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Edited image preview")
                } else {
                    ContentUnavailableView("No image selected", systemImage: "photo",
                                           description: Text("Choose a photo to begin editing."))
                }
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
            if originalImage != nil {
                Section("Adjustments") {
                    Picker("Filter", selection: $filter) {
                        ForEach(["Original", "Mono", "Noir", "Chrome"], id: \.self) { Text($0) }
                    }
                    Slider(value: $brightness, in: -0.5...0.5) {
                        Text("Brightness")
                    } minimumValueLabel: {
                        Image(systemName: "sun.min")
                    } maximumValueLabel: {
                        Image(systemName: "sun.max")
                    }
                    Slider(value: $saturation, in: 0...2) {
                        Text("Saturation")
                    } minimumValueLabel: {
                        Text("0")
                    } maximumValueLabel: {
                        Text("2")
                    }
                    Picker("Rotation", selection: $rotation) {
                        Text("0°").tag(0)
                        Text("90°").tag(90)
                        Text("180°").tag(180)
                        Text("270°").tag(270)
                    }.pickerStyle(.segmented)
                    Button("Reset adjustments") {
                        filter = "Original"
                        brightness = 0
                        saturation = 1
                        rotation = 0
                    }
                    Button("Export edited PNG") {
                        guard let data = editedImage?.pngData(), data.count <= 20 * 1024 * 1024 else {
                            status = "Image export exceeded the 20 MB limit."
                            return
                        }
                        exportDocument = CompassImageFileDocument(data: data)
                        exporting = true
                    }
                    .disabled(editedImage == nil)
                }
            }
            Section("Privacy and limits") {
                Text("The selected photo is processed on-device. Compass does not upload it. Export creates a new PNG and leaves the original photo unchanged. Maximum source and export size: 20 MB.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Image editor")
        .onChange(of: selectedItem) { _, item in
            Task { await load(item) }
        }
        .onChange(of: filter) { _, _ in render() }
        .onChange(of: brightness) { _, _ in render() }
        .onChange(of: saturation) { _, _ in render() }
        .onChange(of: rotation) { _, _ in render() }
        .fileExporter(isPresented: $exporting, document: exportDocument,
                      contentType: .png, defaultFilename: "Compass-edited-image") { result in
            switch result {
            case .success: status = "Edited PNG exported as a separate file."
            case .failure: status = "Image export failed or was cancelled."
            }
        }
    }

    @MainActor
    private func load(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  data.count <= 20 * 1024 * 1024,
                  let image = UIImage(data: data) else {
                status = "Image is oversized or unsupported. Choose an image under 20 MB."
                return
            }
            originalImage = image
            filter = "Original"
            brightness = 0
            saturation = 1
            rotation = 0
            render()
            status = "Image loaded. Adjustments are processed locally."
        } catch {
            status = "Photo selection failed or was cancelled."
        }
    }

    @MainActor
    private func render() {
        guard let originalImage, var input = CIImage(image: originalImage) else { return }
        switch filter {
        case "Mono": input = input.applyingFilter("CIPhotoEffectMono")
        case "Noir": input = input.applyingFilter("CIPhotoEffectNoir")
        case "Chrome": input = input.applyingFilter("CIPhotoEffectChrome")
        default: break
        }
        input = input.applyingFilter("CIColorControls", parameters: [
            kCIInputBrightnessKey: brightness,
            kCIInputSaturationKey: saturation
        ])
        if rotation != 0 {
            let radians = CGFloat(rotation) * .pi / 180
            input = input.transformed(by: CGAffineTransform(rotationAngle: radians))
            let bounds = input.extent
            input = input.transformed(by: CGAffineTransform(translationX: -bounds.minX, y: -bounds.minY))
        }
        guard let cgImage = context.createCGImage(input, from: input.extent) else {
            status = "Image processing failed. The original image is unchanged."
            return
        }
        editedImage = UIImage(cgImage: cgImage, scale: originalImage.scale, orientation: .up)
    }
}
