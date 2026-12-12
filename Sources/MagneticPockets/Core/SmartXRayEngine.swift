import AppKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision
import os

/// Instant file & text transformers for the Smart X-Ray card (PRD §5.1).
/// All outputs are written into the app's caches directory.
enum SmartXRayEngine {
    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "SmartXRay")

    // MARK: - Output directory

    static var outputDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("MagneticPockets/XRay", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    // MARK: - OCR & barcodes

    /// What the reader found in a picture: recognized text lines plus any
    /// QR / barcode payloads.
    struct OCRResult: Sendable {
        var text: String
        var barcodes: [String]
    }

    /// Reads text (and QR / barcode payloads) out of an image or screenshot.
    /// Uses Apple's on-device Vision engine: offline, private, no network,
    /// no third-party code.
    static func recognizeText(at url: URL) async -> OCRResult? {
        await Task.detached(priority: .userInitiated) { () -> OCRResult? in
            let handler = VNImageRequestHandler(url: url, options: [:])
            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = .accurate
            textRequest.usesLanguageCorrection = true
            let barcodeRequest = VNDetectBarcodesRequest()
            do {
                try handler.perform([textRequest, barcodeRequest])
            } catch {
                return nil
            }
            let text = (textRequest.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
            let barcodes = (barcodeRequest.results ?? []).compactMap(\.payloadStringValue)
            return OCRResult(text: text, barcodes: barcodes)
        }.value
    }

    /// Shows the system capture overlay (crosshair; Esc cancels; Space grabs
    /// a whole window) and returns the selected region as a PNG, ready for
    /// OCR. Returns nil when the user cancels or permission is missing.
    static func grabScreenRegion() async -> URL? {
        guard CGPreflightScreenCaptureAccess() else { return nil }
        let path = outputDirectory.appendingPathComponent("Screen-Grab-\(UUID().uuidString).png")
        let captured = await runScreenCapture(to: path.path)
        guard captured, FileManager.default.fileExists(atPath: path.path) else {
            try? FileManager.default.removeItem(at: path)
            return nil
        }
        return path
    }

    /// Runs `/usr/sbin/screencapture -i` and reports whether it wrote the
    /// file. The system binary owns the selection UI; the parent app needs
    /// Screen Recording permission, which the caller checks first.
    private static func runScreenCapture(to path: String) async -> Bool {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", path]
            process.terminationHandler = { finished in
                continuation.resume(returning: finished.terminationStatus == 0)
            }
            do {
                try process.run()
            } catch {
                Self.logger.error("Could not start screencapture: \(error.localizedDescription, privacy: .public)")
                continuation.resume(returning: false)
            }
        }
    }

    /// Removes leftover transform outputs (called at launch: outputs are
    /// session-transient).
    static func clearOutputs() {
        try? FileManager.default.removeItem(at: outputDirectory)
    }

    // MARK: - Images

    enum ImageFormat: String, CaseIterable, Identifiable {
        case jpeg
        case png
        case webp

        var id: String { rawValue }

        var label: String {
            switch self {
            case .jpeg: "JPEG"
            case .png: "PNG"
            case .webp: "WebP"
            }
        }

        var fileExtension: String {
            switch self {
            case .jpeg: "jpg"
            case .png: "png"
            case .webp: "webp"
            }
        }

        var utType: UTType {
            switch self {
            case .jpeg: .jpeg
            case .png: .png
            case .webp: .webP
            }
        }
    }

    /// Runtime check: some macOS versions can decode WebP but cannot encode
    /// it. When encoding is unavailable, the UI hides WebP and the engine
    /// silently falls back to JPEG.
    static let webPEncoderAvailable: Bool = {
        guard
            let context = CGContext(
                data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ),
            let image = context.makeImage(),
            let data = CFDataCreateMutable(nil, 0),
            let destination = CGImageDestinationCreateWithData(
                data, UTType.webP.identifier as CFString, 1, nil
            )
        else { return false }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }()

    struct ImageResult {
        var outputURL: URL
        var originalBytes: Int64
        var newBytes: Int64
        var formatLabel: String
    }

    static func transformImage(
        at url: URL,
        format: ImageFormat,
        quality: Double = 0.72
    ) -> ImageResult? {
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            logger.error("Could not read image at path")
            return nil
        }

        var effectiveFormat = format
        if effectiveFormat == .webp && !webPEncoderAvailable {
            effectiveFormat = .jpeg
        }

        let baseName = url.deletingPathExtension().lastPathComponent
        let directory = outputDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            logger.error("Could not create X-Ray output folder: \(error.localizedDescription, privacy: .public)")
            return nil
        }

        let outputURL = directory.appendingPathComponent("\(baseName).\(effectiveFormat.fileExtension)")
        guard let destination = CGImageDestinationCreateWithURL(
            outputURL as CFURL,
            effectiveFormat.utType.identifier as CFString,
            1, nil
        ) else {
            logger.error("Could not create image destination")
            return nil
        }

        // Re-encoding from the in-memory CGImage strips metadata (location,
        // camera info, etc.) as a side effect, the PRD's "metadata strip".
        let options: [CFString: Any] = effectiveFormat == .png
            ? [:]
            : [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            logger.error("Could not finalize image transformation")
            return nil
        }

        return ImageResult(
            outputURL: outputURL,
            originalBytes: fileBytes(at: url),
            newBytes: fileBytes(at: outputURL),
            formatLabel: effectiveFormat.label
        )
    }

    private static func fileBytes(at url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    // MARK: - PDF

    enum PDFRangeMode: String, CaseIterable, Identifiable {
        case all
        case firstPage
        case custom

        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: "All pages"
            case .firstPage: "Page 1"
            case .custom: "Custom"
            }
        }
    }

    struct PDFResult {
        var text: String
        var pageCount: Int
        var wordCount: Int
    }

    /// Parses "2" or "1-3" into a clamped 1-based page range.
    static func parsePageRange(_ raw: String, pageCount: Int) -> ClosedRange<Int>? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: "-", omittingEmptySubsequences: true)
        guard let first = Int(parts.first ?? "") else { return nil }
        let last = parts.count > 1 ? Int(parts[1]) : first
        guard let last else { return nil }
        let lower = max(1, min(first, last))
        let upper = min(pageCount, max(first, last))
        guard lower <= upper else { return nil }
        return lower...upper
    }

    private static func pageIndices(
        for mode: PDFRangeMode,
        custom: String,
        pageCount: Int
    ) -> [Int] {
        switch mode {
        case .all:
            return Array(0..<pageCount)
        case .firstPage:
            return pageCount > 0 ? [0] : []
        case .custom:
            guard let range = parsePageRange(custom, pageCount: pageCount) else { return [] }
            return Array((range.lowerBound - 1)...(range.upperBound - 1))
        }
    }

    static func extractPDFText(at url: URL, mode: PDFRangeMode, custom: String) -> PDFResult? {
        guard let document = PDFDocument(url: url) else {
            logger.error("Could not open PDF")
            return nil
        }
        let indices = pageIndices(for: mode, custom: custom, pageCount: document.pageCount)
        let text = indices
            .compactMap { document.page(at: $0)?.string }
            .joined(separator: "\n\n")
        let words = text.split(whereSeparator: { $0.isWhitespace }).count
        return PDFResult(text: text, pageCount: indices.count, wordCount: words)
    }

    /// Writes just the selected pages as a new PDF (PRD: "saves ... pages as a
    /// new file").
    static func savePDFPages(at url: URL, mode: PDFRangeMode, custom: String, to destination: URL) -> Bool {
        guard let document = PDFDocument(url: url) else { return false }
        let output = PDFDocument()
        let indices = pageIndices(for: mode, custom: custom, pageCount: document.pageCount)
        guard !indices.isEmpty else { return false }
        for index in indices {
            if let page = document.page(at: index) {
                output.insert(page, at: output.pageCount)
            }
        }
        return output.write(to: destination)
    }

    // MARK: - Text

    enum TextMode: String, CaseIterable, Identifiable {
        case clean
        case extract

        var id: String { rawValue }

        var label: String {
            switch self {
            case .clean: "Clean text"
            case .extract: "Extract contacts"
            }
        }
    }

    struct TextResult {
        var cleaned: String
        var emails: [String]
        var urls: [String]
        var phones: [String]

        var extractionSummary: String {
            var sections: [String] = []
            if !emails.isEmpty {
                sections.append("Emails (\(emails.count))\n" + emails.joined(separator: "\n"))
            }
            if !urls.isEmpty {
                sections.append("Links (\(urls.count))\n" + urls.joined(separator: "\n"))
            }
            if !phones.isEmpty {
                sections.append("Phone numbers (\(phones.count))\n" + phones.joined(separator: "\n"))
            }
            return sections.isEmpty ? "No emails, links, or phone numbers found." : sections.joined(separator: "\n\n")
        }
    }

    static func processText(_ raw: String) -> TextResult {
        TextResult(
            cleaned: cleanText(raw),
            emails: uniqueMatches(
                pattern: "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}",
                in: raw
            ),
            urls: detectedLinks(in: raw),
            phones: detectedPhones(in: raw)
        )
    }

    static func cleanText(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { line in
                line.replacingOccurrences(
                    of: "[ \\t]{2,}",
                    with: " ",
                    options: .regularExpression
                )
            }
            .joined(separator: "\n")
    }

    /// Reads a text-bearing file (.txt/.md/.rtf/.html) into plain text.
    static func readTextFile(at url: URL) -> String? {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else {
            return try? String(contentsOf: url, encoding: .utf8)
        }
        if type.conforms(to: .rtf) {
            return (try? NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.rtf],
                documentAttributes: nil
            ))?.string
        }
        if type.conforms(to: .html) {
            return (try? NSAttributedString(
                url: url,
                options: [.documentType: NSAttributedString.DocumentType.html],
                documentAttributes: nil
            ))?.string
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    // MARK: - Helpers

    private static func uniqueMatches(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        var seen = Set<String>()
        var results: [String] = []
        for match in regex.matches(in: text, range: range) {
            guard let matchRange = Range(match.range, in: text) else { continue }
            let value = String(text[matchRange])
            if seen.insert(value.lowercased()).inserted {
                results.append(value)
            }
        }
        return results
    }

    private static func detectedLinks(in text: String) -> [String] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return []
        }
        let range = NSRange(text.startIndex..., in: text)
        var seen = Set<String>()
        var results: [String] = []
        detector.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let url = match?.url?.absoluteString else { return }
            if seen.insert(url.lowercased()).inserted {
                results.append(url)
            }
        }
        return results
    }

    private static func detectedPhones(in text: String) -> [String] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue) else {
            return []
        }
        let range = NSRange(text.startIndex..., in: text)
        var seen = Set<String>()
        var results: [String] = []
        detector.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let phone = match?.phoneNumber else { return }
            if seen.insert(phone).inserted {
                results.append(phone)
            }
        }
        return results
    }
}
