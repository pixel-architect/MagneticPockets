import CoreGraphics
import Foundation

/// dlsym wrapper for `CGWindowListCreateImage` — deprecated in the SDK
/// (ScreenCaptureKit is the replacement) but still functional at runtime and
/// uniquely suited to small synchronous captures (own-window debug shots,
/// the live loupe). Resolving the symbol dynamically keeps the build
/// diagnostic-free.
enum LegacyScreenCapture {
    private typealias CreateImageProc = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    private static let createImage: CreateImageProc? = {
        guard
            let handle = dlopen(
                "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
                RTLD_NOW
            ),
            let symbol = dlsym(handle, "CGWindowListCreateImage")
        else { return nil }
        return unsafeBitCast(symbol, to: CreateImageProc.self)
    }()

    static func image(
        _ rect: CGRect,
        options: CGWindowListOption = [.optionOnScreenOnly],
        windowID: CGWindowID = kCGNullWindowID,
        imageOptions: CGWindowImageOption = [.bestResolution, .boundsIgnoreFraming]
    ) -> CGImage? {
        guard let createImage else { return nil }
        return createImage(rect, options.rawValue, UInt32(windowID), imageOptions.rawValue)?
            .takeRetainedValue()
    }
}
