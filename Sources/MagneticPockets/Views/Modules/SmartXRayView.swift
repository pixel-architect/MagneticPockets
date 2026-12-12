import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Smart X-Ray card (PRD §5.1): drop a file or paste text, transform it, and
/// get a result ready to Copy, Drag Out, or Save As. Every action is a
/// labelled, always-visible button.
///
/// Safety note: the drop target advertises file URLs only, browser/text
/// drags arrive via "Paste Text". Advertising plain-text here made SwiftUI
/// probe text representations on file providers mid-drag, which crashes on
/// providers that cannot answer. Drag-out uses the AppKit-backed
/// `FileDragHandle` for the same reason (see that file).
struct SmartXRayView: View {
    let slot: PocketSlot

    private enum Input {
        case none
        case image(URL)
        case batchImages([URL])
        case pdf(URL)
        case text(String)
        case failure(String)
    }

    @State private var input: Input = .none
    @State private var isTargeted = false

    @State private var imageFormat: SmartXRayEngine.ImageFormat = .jpeg
    @State private var imageResult: SmartXRayEngine.ImageResult?

    @State private var batchResults: [SmartXRayEngine.ImageResult] = []

    @State private var pdfRangeMode: SmartXRayEngine.PDFRangeMode = .all
    @State private var pdfCustomRange = "1-3"
    @State private var pdfResult: SmartXRayEngine.PDFResult?

    @State private var textMode: SmartXRayEngine.TextMode = .clean
    @State private var textResult: SmartXRayEngine.TextResult?

    @State private var copiedFlash = false
    @State private var actionHint: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(slot.title.isEmpty ? "Smart X-Ray" : slot.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }

            switch input {
            case .none:
                emptyState
            case .image(let url):
                imageState(url: url)
            case .batchImages(let urls):
                batchState(urls)
            case .pdf(let url):
                pdfState(url: url)
            case .text(let string):
                textState(string)
            case .failure(let message):
                HStack(spacing: 8) {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.primary.opacity(0.75))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Clear") { reset() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }

            if let actionHint {
                Text(actionHint)
                    .font(.system(size: 9))
                    .foregroundStyle(Color.primary.opacity(0.75))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

        }
        .onAppear {
            if let saved = PocketController.shared.settings?.settings.defaultXRayImageFormat,
               let parsed = SmartXRayEngine.ImageFormat(rawValue: saved) {
                imageFormat = parsed
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers)
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isTargeted ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(isTargeted ? "Release to transform" : "Drop an image, PDF, or text file")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Shrink images · read text from pictures · extract PDF text · clean text")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        Color.primary.opacity(isTargeted ? 0.55 : 0.25),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            )

            HStack(spacing: 6) {
                Button("Grab Text from Screen…") {
                    grabScreenText()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button("Paste Text") {
                    if let text = NSPasteboard.general.string(forType: .string) {
                        acceptText(text)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button("Choose File…") {
                    chooseFile()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            Text("Grab Text reads anything on screen: select an area and the words inside it become editable text. QR codes are read too.")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Image state

    private func imageState(url: URL) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            inputSummary(name: url.lastPathComponent, detail: "Image")

            HStack(spacing: 6) {
                ForEach(availableImageFormats) { format in
                    button(format.label, selected: imageFormat == format) {
                        imageFormat = format
                        runImage(url)
                    }
                }
                if !SmartXRayEngine.webPEncoderAvailable {
                    Text("WebP isn't supported on this Mac, JPEG/PNG used instead")
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 6) {
                Button("Read Text in Image") {
                    Task {
                        await runOCR(on: url, sourceName: url.lastPathComponent)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer(minLength: 0)
            }

            if let imageResult {
                HStack(spacing: 8) {
                    Image(nsImage: NSImage(contentsOf: imageResult.outputURL) ?? NSImage())
                        .resizable()
                        .frame(width: 36, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(byteString(imageResult.originalBytes)) → \(byteString(imageResult.newBytes))")
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                        Text("\(imageResult.formatLabel) · metadata stripped")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 6) {
                    dragOutButton(for: imageResult.outputURL)
                    Button("Save As…") { saveCopy(of: imageResult.outputURL) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Spacer(minLength: 0)
                    Button("Clear") { reset() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
    }

    private var availableImageFormats: [SmartXRayEngine.ImageFormat] {
        SmartXRayEngine.webPEncoderAvailable
            ? SmartXRayEngine.ImageFormat.allCases
            : [.jpeg, .png]
    }

    // MARK: - Batch image state

    /// A whole pile of images, compressed in one go: one line per file with
    /// before/after sizes, drag-out handles, and a single Save All.
    private func batchState(_ urls: [URL]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            inputSummary(
                name: "\(batchResults.count) of \(urls.count) images",
                detail: imageFormat.label
            )

            HStack(spacing: 6) {
                ForEach(availableImageFormats) { format in
                    button(format.label, selected: imageFormat == format) {
                        imageFormat = format
                        runBatch(urls)
                    }
                }
                Spacer(minLength: 0)
            }

            ForEach(Array(batchResults.enumerated()), id: \.offset) { _, result in
                HStack(spacing: 8) {
                    Image(nsImage: NSImage(contentsOf: result.outputURL) ?? NSImage())
                        .resizable()
                        .frame(width: 24, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(result.outputURL.lastPathComponent)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(1)
                        Text("\(byteString(result.originalBytes)) → \(byteString(result.newBytes))")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                    dragOutButton(for: result.outputURL)
                }
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.primary.opacity(0.04))
                )
            }

            HStack(spacing: 6) {
                Text(batchSummary)
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .lineLimit(2)
                Spacer(minLength: 0)
                Button("Save All…") { saveBatchAll() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(batchResults.isEmpty)
                Button("Clear") { reset() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }

    private var batchSummary: String {
        let original = batchResults.reduce(Int64(0)) { $0 + $1.originalBytes }
        let new = batchResults.reduce(Int64(0)) { $0 + $1.newBytes }
        guard original > 0 else { return "" }
        let saved = (1 - Double(new) / Double(original)) * 100
        return "\(byteString(original)) → \(byteString(new)), \(Int(saved.rounded()))% smaller"
    }

    // MARK: - PDF state

    private func pdfState(url: URL) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            inputSummary(name: url.lastPathComponent, detail: "PDF")

            HStack(spacing: 6) {
                ForEach(SmartXRayEngine.PDFRangeMode.allCases) { mode in
                    button(mode.label, selected: pdfRangeMode == mode) {
                        pdfRangeMode = mode
                        runPDF(url)
                    }
                }
            }
            if pdfRangeMode == .custom {
                TextField("Pages, e.g. 1-3", text: $pdfCustomRange)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .onSubmit { runPDF(url) }
                Button("Extract Pages") { runPDF(url) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }

            if let pdfResult {
                ScrollView {
                    Text(pdfResult.text.isEmpty ? "No text on those pages." : String(pdfResult.text.prefix(600)))
                        .font(.system(size: 10))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 70)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.primary.opacity(0.05))
                )

                Text("\(pdfResult.pageCount) page(s) · \(pdfResult.wordCount) words")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Button(copiedFlash ? "Copied" : "Copy Text") {
                        Pasteboard.copy(pdfResult.text, label: "x-ray pdf text")
                        flashCopied()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("Save Text…") { saveText(pdfResult.text, suggestedName: url.deletingPathExtension().lastPathComponent + "-text") }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    Button("Save Pages PDF…") {
                        savePDFPages(url: url)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Spacer(minLength: 0)
                    Button("Clear") { reset() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            } else {
                Button("Clear") { reset() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
    }

    // MARK: - Text state

    private func textState(_ string: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            inputSummary(
                name: "Pasted text",
                detail: "\(string.count) characters"
            )

            HStack(spacing: 6) {
                button("Clean text", selected: textMode == .clean) {
                    textMode = .clean
                    runText(string)
                }
                button("Extract contacts", selected: textMode == .extract) {
                    textMode = .extract
                    runText(string)
                }
            }

            if let textResult {
                ScrollView {
                    Text(textMode == .clean ? textResult.cleaned : textResult.extractionSummary)
                        .font(.system(size: 10))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 70)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.primary.opacity(0.05))
                )

                HStack(spacing: 6) {
                    Button(copiedFlash ? "Copied" : "Copy All") {
                        let payload = textMode == .clean ? textResult.cleaned : textResult.extractionSummary
                        Pasteboard.copy(payload, label: "x-ray text")
                        flashCopied()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button("Save Text…") {
                        let payload = textMode == .clean ? textResult.cleaned : textResult.extractionSummary
                        saveText(payload, suggestedName: "x-ray-text")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Spacer(minLength: 0)
                    Button("Clear") { reset() }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Shared UI pieces

    private func inputSummary(name: String, detail: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.fill")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            Text(name)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
            Text("· \(detail)")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
    }

    private func button(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
        .background(Capsule().fill(selected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.06))))
    }

    private func dragOutButton(for url: URL) -> some View {
        Label("Drag Out", systemImage: "hand.draw")
            .font(.system(size: 10, weight: .medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(.primary.opacity(0.08)))
            // AppKit drag session, no SwiftUI provider machinery involved.
            .overlay { FileDragHandle(fileURL: url) }
            .help("Drag this file into any app")
    }

    // MARK: - Actions

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let candidates = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard !candidates.isEmpty else { return false }
        actionHint = nil

        // Load every dropped file, then route: a pile of images compresses
        // in one batch, anything else transforms the first file.
        Task {
            var urls: [URL] = []
            for provider in candidates {
                if let url = await loadFileURL(from: provider) {
                    urls.append(url)
                }
            }
            routeDroppedFiles(urls)
        }
        return true
    }

    private func loadFileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadObject(ofClass: NSURL.self) { object, _ in
                guard let url = object as? URL, url.isFileURL else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: url)
            }
        }
    }

    private func routeDroppedFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        if urls.count > 1, urls.allSatisfy(isImageFile) {
            input = .batchImages(urls)
            batchResults = []
            runBatch(urls)
            return
        }
        if urls.count > 1 {
            actionHint = "Dropped \(urls.count) files, transforming the first."
        }
        acceptFile(urls[0])
    }

    private func isImageFile(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension.lowercased())?.conforms(to: .image) == true
    }

    private func acceptFile(_ url: URL) {
        let type = UTType(filenameExtension: url.pathExtension.lowercased())
        if type?.conforms(to: .image) == true {
            input = .image(url)
            imageResult = nil
            runImage(url)
        } else if type?.conforms(to: .pdf) == true {
            input = .pdf(url)
            pdfResult = nil
            runPDF(url)
        } else if type?.conforms(to: .text) == true
                    || type?.conforms(to: .rtf) == true
                    || type?.conforms(to: .html) == true
                    || type == nil {
            if let text = SmartXRayEngine.readTextFile(at: url) {
                acceptText(text)
            } else {
                input = .failure("Couldn't read that file as text.")
            }
        } else {
            input = .failure("Unsupported file type. Drop an image, PDF, or text file.")
        }
    }

    private func acceptText(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            input = .failure("No text found on the clipboard.")
            return
        }
        actionHint = nil
        input = .text(trimmed)
        textMode = .clean
        runText(trimmed)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        routeDroppedFiles(panel.urls)
    }

    // MARK: - Batch compression

    private func runBatch(_ urls: [URL]) {
        let quality = PocketController.shared.settings?.settings.defaultXRayJPEGQuality ?? 0.72
        // A sane ceiling keeps a 100-file accidental drop from freezing the
        // card; the first 20 still transform.
        batchResults = urls.prefix(20).compactMap {
            SmartXRayEngine.transformImage(at: $0, format: imageFormat, quality: quality)
        }
        if urls.count > 20 {
            actionHint = "Only the first 20 images were transformed."
        } else {
            actionHint = nil
        }
    }

    private func saveBatchAll() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "Save All Here"
        guard panel.runModal() == .OK, let folder = panel.url else { return }

        var saved = 0
        for result in batchResults {
            let destination = uniqueBatchDestination(in: folder, for: result.outputURL.lastPathComponent)
            // Atomic save: never delete a pre-existing file up front.
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    let temporary = folder.appendingPathComponent(".magneticpockets-save-\(UUID().uuidString)")
                    try FileManager.default.copyItem(at: result.outputURL, to: temporary)
                    _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary)
                } else {
                    try FileManager.default.copyItem(at: result.outputURL, to: destination)
                }
                saved += 1
            } catch {
                // Keep going: one failed file must not abort the rest.
                continue
            }
        }
        actionHint = "Saved \(saved) of \(batchResults.count) images to \(folder.lastPathComponent)."
    }

    /// Same-name collisions get a numbered suffix instead of overwriting.
    private func uniqueBatchDestination(in folder: URL, for fileName: String) -> URL {
        let base = folder.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: base.path) else { return base }
        let stem = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        let ext = URL(fileURLWithPath: fileName).pathExtension
        var index = 1
        while true {
            let candidate = folder.appendingPathComponent("\(stem)-\(index).\(ext)")
            guard FileManager.default.fileExists(atPath: candidate.path) else { return candidate }
            index += 1
        }
    }

    // MARK: - Screen grab & OCR

    private func grabScreenText() {
        guard CGPreflightScreenCaptureAccess() else {
            actionHint = "Screen Recording permission is needed. Turn it on in System Settings, Privacy & Security, Screen Recording, then try again."
            return
        }
        actionHint = "Drag to select the text on screen. Esc cancels."
        Task {
            guard let url = await SmartXRayEngine.grabScreenRegion() else {
                actionHint = nil
                return
            }
            actionHint = nil
            await runOCR(on: url, sourceName: "the screen grab")
        }
    }

    /// Reads an image (or the just-captured screen region) and routes the
    /// recognized text into the existing text tools, QR payloads included.
    private func runOCR(on url: URL, sourceName: String) async {
        guard let result = await SmartXRayEngine.recognizeText(at: url) else {
            input = .failure("Couldn't read \(sourceName).")
            return
        }
        var text = result.text
        if !result.barcodes.isEmpty {
            let payloads = result.barcodes.joined(separator: "\n")
            text = text.isEmpty ? "QR: \(payloads)" : text + "\nQR: \(payloads)"
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            input = .failure("No text or codes found in \(sourceName).")
            return
        }
        acceptText(text)
    }

    private func runImage(_ url: URL) {
        let quality = PocketController.shared.settings?.settings.defaultXRayJPEGQuality ?? 0.72
        imageResult = SmartXRayEngine.transformImage(at: url, format: imageFormat, quality: quality)
        if imageResult == nil {
            input = .failure("Couldn't transform that image.")
        }
    }

    private func runPDF(_ url: URL) {
        pdfResult = SmartXRayEngine.extractPDFText(at: url, mode: pdfRangeMode, custom: pdfCustomRange)
        if pdfResult == nil {
            input = .failure("Couldn't read that PDF.")
        }
    }

    private func runText(_ string: String) {
        textResult = SmartXRayEngine.processText(string)
    }

    private func reset() {
        input = .none
        imageResult = nil
        batchResults = []
        pdfResult = nil
        textResult = nil
        actionHint = nil
    }

    private func flashCopied() {
        copiedFlash = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copiedFlash = false
        }
    }

    private func saveCopy(of url: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = url.lastPathComponent
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            // Atomic save: copy to a sibling temp file and let the file
            // system replace the destination in one step. A pre-existing
            // file is never deleted up front, so a failed copy leaves the
            // user's original file untouched (NSSavePanel already asked
            // about replacing it).
            if FileManager.default.fileExists(atPath: destination.path) {
                let temporary = destination.deletingLastPathComponent()
                    .appendingPathComponent(".magneticpockets-save-\(UUID().uuidString)")
                do {
                    try FileManager.default.copyItem(at: url, to: temporary)
                    _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary)
                } catch {
                    // Never leave the helper copy behind on failure.
                    try? FileManager.default.removeItem(at: temporary)
                    throw error
                }
            } else {
                try FileManager.default.copyItem(at: url, to: destination)
            }
            actionHint = "Saved \(destination.lastPathComponent)."
        } catch {
            actionHint = "Couldn't save, \(error.localizedDescription)"
        }
    }

    private func saveText(_ text: String, suggestedName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(suggestedName).txt"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        try? text.write(to: destination, atomically: true, encoding: .utf8)
    }

    private func savePDFPages(url: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + "-pages.pdf"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        if SmartXRayEngine.savePDFPages(
            at: url,
            mode: pdfRangeMode,
            custom: pdfCustomRange,
            to: destination
        ) {
            actionHint = "Saved \(destination.lastPathComponent)."
        } else {
            actionHint = "Couldn't write the pages PDF, check the destination folder."
        }
    }

    private func byteString(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
