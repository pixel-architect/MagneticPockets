import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Smart X-Ray card (PRD §5.1): drop a file or paste text, transform it, and
/// get a result ready to Copy, Drag Out, or Save As. Every action is a
/// labelled, always-visible button.
///
/// Safety note: the drop target advertises file URLs only — browser/text
/// drags arrive via "Paste Text". Advertising plain-text here made SwiftUI
/// probe text representations on file providers mid-drag, which crashes on
/// providers that cannot answer. Drag-out uses the AppKit-backed
/// `FileDragHandle` for the same reason (see that file).
struct SmartXRayView: View {
    let slot: PocketSlot

    private enum Input {
        case none
        case image(URL)
        case pdf(URL)
        case text(String)
        case failure(String)
    }

    @State private var input: Input = .none
    @State private var isTargeted = false

    @State private var imageFormat: SmartXRayEngine.ImageFormat = .jpeg
    @State private var imageResult: SmartXRayEngine.ImageResult?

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
                    Text("Shrink images · extract PDF text · clean messy text")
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
                    Text("WebP isn't supported on this Mac — JPEG/PNG used instead")
                        .font(.system(size: 8))
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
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
            // AppKit drag session — no SwiftUI provider machinery involved.
            .overlay { FileDragHandle(fileURL: url) }
            .help("Drag this file into any app")
    }

    // MARK: - Actions

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let candidates = providers.filter {
            $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
        }
        guard let provider = candidates.first else { return false }

        // The card transforms one input at a time; say so instead of
        // silently ignoring the rest of a multi-file drop.
        if candidates.count > 1 {
            actionHint = "Dropped \(candidates.count) files — transforming the first."
        } else {
            actionHint = nil
        }

        provider.loadObject(ofClass: NSURL.self) { object, _ in
            guard let url = object as? URL, url.isFileURL else { return }
            Task { @MainActor in
                acceptFile(url)
            }
        }
        return true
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
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        acceptFile(url)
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
            actionHint = "Couldn't save — \(error.localizedDescription)"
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
            actionHint = "Couldn't write the pages PDF — check the destination folder."
        }
    }

    private func byteString(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
