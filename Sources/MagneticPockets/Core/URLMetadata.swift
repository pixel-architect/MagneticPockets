import AppKit
import Observation
import os

/// Lazily fetches page titles and favicons for URL stash slots.
/// One request per URL, cached in memory for the session; any failure falls
/// back gracefully to the host name plus a globe/link symbol in the UI.
@MainActor
@Observable
final class URLMetadata {
    struct Info: Equatable {
        var title: String?
        var favicon: NSImage?
    }

    static let shared = URLMetadata()

    private static let logger = Logger(subsystem: "com.magneticpockets.app", category: "URLMetadata")

    private var cache: [String: Info] = [:]
    private var inFlight: Set<String> = []

    private init() {}

    func info(for urlString: String) -> Info? {
        cache[urlString]
    }

    func prefetch(_ urlString: String) {
        guard
            cache[urlString] == nil,
            !inFlight.contains(urlString),
            let url = URL(string: urlString),
            url.scheme == "http" || url.scheme == "https"
        else { return }

        inFlight.insert(urlString)
        Task {
            var info = Info()

            var pageRequest = URLRequest(url: url)
            pageRequest.timeoutInterval = 6
            if let (data, _) = try? await URLSession.shared.data(for: pageRequest) {
                info.title = Self.parseTitle(from: data)
            }

            if let host = url.host, let faviconURL = URL(string: "https://\(host)/favicon.ico") {
                var faviconRequest = URLRequest(url: faviconURL)
                faviconRequest.timeoutInterval = 6
                if let (data, _) = try? await URLSession.shared.data(for: faviconRequest),
                   data.count < 512_000 {
                    info.favicon = NSImage(data: data)
                }
            }

            cache[urlString] = info
            inFlight.remove(urlString)
            Self.logger.debug("Metadata resolved for host")
        }
    }

    private static func parseTitle(from data: Data) -> String? {
        guard let html = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1) else { return nil }
        guard
            let titleStart = html.range(of: "<title", options: .caseInsensitive),
            let openEnd = html.range(of: ">", range: titleStart.upperBound..<html.endIndex),
            let titleEnd = html.range(of: "</title", options: .caseInsensitive, range: openEnd.upperBound..<html.endIndex)
        else { return nil }
        let title = html[openEnd.upperBound..<titleEnd.lowerBound]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        return String(title.prefix(120))
    }
}
