import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ImageIO

private struct GraphicFile: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    let bytes: Data
    init(_ data: Data) { bytes = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:bytes) }
}

struct CreativeTools: View {
    @State private var title = "Today’s focus"
    @State private var caption = "Make time for what matters."
    @AppStorage("saved.CreativeTools.theme") private var theme = 0
    @State private var wide = false
    @State private var export = false
    @State private var file: GraphicFile?
    @State private var message = ""
    private var design: some View {
        let tint: Color = [Color.yellow,.mint,.orange,.pink][theme]
        return ZStack(alignment:.bottomLeading) {
            LinearGradient(colors:[tint.opacity(0.56),Color.black],startPoint:.topTrailing,endPoint:.bottomLeading)
            ForEach(1...7,id:\.self) { i in
                Circle().stroke(tint.opacity(0.38),lineWidth:1)
                    .frame(width:CGFloat(50*i),height:CGFloat(50*i)).position(x:284,y:22)
            }
            VStack(alignment:.leading,spacing:10) {
                Text(verbatim:title).font(.system(size:32,weight:.black,design:.rounded)).foregroundStyle(tint)
                Text(verbatim:caption).font(.system(size:16,weight:.medium)).foregroundStyle(.white)
            }.minimumScaleFactor(0.5).padding(20)
        }.frame(width:320,height:wide ? 180 : 320).background(.black).clipped()
            .environment(\.layoutDirection,.leftToRight)
    }
    var body: some View {
        ScrollView {
            VStack(spacing:14) {
                design
                TextField("Headline",text:$title).guideField("Headline",empty:title.isEmpty)
                TextField("Caption",text:$caption,axis:.vertical)
                Picker("Theme",selection:$theme) {
                    Text("Gold").tag(0); Text("Mint").tag(1); Text("Copper").tag(2); Text("Rose").tag(3)
                }.pickerStyle(.segmented)
                Toggle("Widescreen",isOn:$wide)
                Button("Export PNG") {
                    let renderer = ImageRenderer(content:design)
                    renderer.scale = 4
                    guard let data = renderer.uiImage?.pngData() else { message = "Could not render graphic."; return }
                    file = GraphicFile(data)
                    export = true
                }
                Text(message)
                NavigationLink("Review a photo with a private model") { PhotoReview() }
            }.textFieldStyle(.roundedBorder).padding()
        }.pageIdentity("CreativeTools").navigationTitle("Graphics")
        .fileExporter(isPresented:$export,document:file,contentType:.png,defaultFilename:"Compass") { result in
            do { message = "Saved " + (try result.get()).lastPathComponent }
            catch { message = error.localizedDescription }
        }
    }
}

struct PhotoReview: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var photo: PhotosPickerItem?
    @State private var jpeg: Data?
    @State private var prompt = "Review composition and lighting."
    @State private var answer = ""
    @State private var job: Task<Void,Never>?
    @State private var approve = false
    @State private var ticket = UUID()
    private struct Reply: Decodable { let answer: String }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
            Label("Visual question",systemImage:"eye").font(.title2.bold())
            PhotosPicker(selection:$photo,matching:.images) {
                Label(jpeg == nil ? "Choose photo" : "Change photo",systemImage:"photo.on.rectangle")
                    .frame(maxWidth:.infinity,minHeight:44)
            }.buttonStyle(.bordered)
            if let jpeg, let image = UIImage(data:jpeg) {
                Image(uiImage:image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:16))
                    .accessibilityLabel("Reduced image for review")
                Text(ByteCountFormatter.string(fromByteCount:Int64(jpeg.count),countStyle:.file)).font(.caption)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(["Describe this image","Read visible text","Suggest edits"],id:\.self) { idea in
                            Button(idea) { prompt = idea }.disabled(job != nil)
                        }
                    }.buttonStyle(.bordered)
                }
                TextField("Question",text:$prompt,axis:.vertical)
                Text("This reduced JPEG and question will go to \(api.baseURL) for processing by the server’s vision model. Check for private details.")
                Button("Review and send") { approve = true }.compassAction()
                    .disabled(!api.isConfigured || job != nil || prompt.isEmpty || prompt.utf16.count > 1200)
            }
            if job != nil { Button("Cancel request") { stop(); answer = "Stopped waiting. Processing may continue on the server." } }
            if !answer.isEmpty { Text(answer).textSelection(.enabled).padding().compassCard() }
            Button("Clear photo and result") { stop(); photo = nil; jpeg = nil; answer = "" }
        }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("PhotoReview").navigationTitle("Photo review")
        .confirmationDialog("Send the displayed photo and question?",isPresented:$approve,titleVisibility:.visible) {
            Button("Send once") { send() }
        }
        .task(id:photo) {
            stop(); jpeg = nil; answer = ""
            guard let photo else { return }
            do {
                guard let bytes = try await photo.loadTransferable(type:Data.self),
                      let source = CGImageSourceCreateWithData(bytes as CFData,nil),
                      let small = CGImageSourceCreateThumbnailAtIndex(source,0,
                        [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,
                         kCGImageSourceThumbnailMaxPixelSize:640] as CFDictionary) else { throw URLError(.cannotDecodeContentData) }
                try Task.checkCancellation()
                for quality in [0.8,0.55,0.32,0.15] {
                    if let data = UIImage(cgImage:small).jpegData(compressionQuality:CGFloat(quality)), data.count <= 115000 {
                        jpeg = data; return
                    }
                }
                answer = "Choose a smaller image."
            } catch { if !Task.isCancelled { answer = error.localizedDescription } }
        }.onDisappear { stop() }
        .onChange(of:api.baseURL) { _,_ in stop(); answer = "" }
    }
    private func stop() { ticket = UUID(); job?.cancel(); job = nil; approve = false }
    private func send() {
        guard let jpeg, job == nil else { return }
        let id = ticket, question = prompt
        answer = "Reviewing…"
        job = Task {
            defer { if ticket == id { job = nil } }
            do {
                let reply: Reply = try await api.post("/model/vision",body:["confirm":"ANALYZE SELECTED DATA LOCALLY","question":question,"image":jpeg.base64EncodedString()])
                if ticket == id { answer = reply.answer }
            } catch { if ticket == id { answer = error.localizedDescription } }
        }
    }
}

struct SavedShortcuts: View {
    @Environment(\.openURL) private var open
    @AppStorage("compass.shortcut.names") private var data = Data()
    @State private var name = ""
    @State private var pending = ""
    @State private var status = ""
    private var names: [String] { (try? JSONDecoder().decode([String].self,from:data)) ?? [] }
    private func save(_ list:[String]) {
        do { data = try JSONEncoder().encode(list) } catch { status = error.localizedDescription }
    }
    var body: some View {
        CompassForm {
            Text("Enter an existing Apple Shortcut’s exact name. Names are saved on this device. No input or Compass data is passed.")
            TextField("Shortcut name",text:$name).guideField("Shortcut name",empty:name.isEmpty)
            Button("Add shortcut") {
                let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
                guard !title.isEmpty, title.count <= 120, !names.contains(title) else { status = "Use a unique name up to 120 characters."; return }
                save(names + [title]); name = ""; status = ""
            }
            ForEach(names,id:\.self) { item in Button(item) { pending = item } }
                .onDelete { offsets in var list = names; list.remove(atOffsets:offsets); save(list) }
            Text(status)
        }.pageIdentity("SavedShortcuts").navigationTitle("Saved shortcuts")
        .confirmationDialog("Run \(pending) in Shortcuts? It can perform actions outside Compass.",isPresented:Binding(get:{!pending.isEmpty},set:{if !$0 {pending = ""}}),titleVisibility:.visible) {
            Button("Open Shortcuts and run") {
                var url = URLComponents(string:"shortcuts://run-shortcut")
                url?.queryItems = [URLQueryItem(name:"name",value:pending)]
                if let target = url?.url { open(target) { ok in if !ok { status = "Could not open Shortcuts." } } }
            }
        }
    }
}
