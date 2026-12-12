import SwiftUI
import Kingfisher

/// The one way the app loads a remote image. Kingfisher caches it in memory
/// and on disk, retries network failures, and starts a failed load again when
/// the view comes back on screen. A missing URL or a failed load shows
/// `fallback`; a load in progress shows the plain loading fill.
///
/// Size and clip it from outside (`.frame`, `.clipShape`): the fallback and
/// loading fill take the whole slot, and `contentMode` only applies to the
/// loaded image.
struct RemoteImage<Fallback: View>: View {
    let url: String?
    var contentMode: SwiftUI.ContentMode = .fill
    @ViewBuilder var fallback: () -> Fallback

    var body: some View {
        if let url = url.flatMap(URL.init(string:)) {
            KFImage(url)
                .placeholder { Rectangle().fill(CabinetLoadingView.fill) }
                .onFailureView(fallback)
                .retry(RemoteImageRetry())
                .resizable()
                .contentConfigure { $0.aspectRatio(contentMode: contentMode) }
        } else {
            fallback()
        }
    }
}

/// Retries network failures and server errors (3 times, waiting 2, 4 and 6
/// seconds), but not a 4xx: a dead link won't come back, so it shows the
/// fallback right away instead of after about 12 seconds of retries.
struct RemoteImageRetry: RetryStrategy {
    private let base = DelayRetryStrategy(maxRetryCount: 3, retryInterval: .accumulated(2))

    func retry(context: RetryContext, retryHandler: @escaping @Sendable (RetryDecision) -> Void) {
        if case .responseError(reason: .invalidHTTPStatusCode(let response)) = context.error,
           (400..<500).contains(response.statusCode) {
            retryHandler(.stop)
            return
        }
        base.retry(context: context, retryHandler: retryHandler)
    }
}

extension RemoteImage where Fallback == ImagePlaceholder {
    /// Falls back to the standard grey slot with `icon` (none when nil).
    init(url: String?, contentMode: SwiftUI.ContentMode = .fill, icon: String? = "gamecontroller") {
        self.init(url: url, contentMode: contentMode) { ImagePlaceholder(icon: icon) }
    }
}

/// What an image slot shows with no URL or after a failed load. Set `.font`
/// from outside to size the icon.
struct ImagePlaceholder: View {
    var icon: String? = "gamecontroller"

    var body: some View {
        Rectangle()
            .fill(Color.gray.opacity(0.3))
            .overlay {
                if let icon {
                    Image(systemName: icon)
                        .foregroundStyle(.gray)
                }
            }
    }
}

#Preview("No URL") {
    RemoteImage(url: nil)
        .frame(width: 60, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 8))
}

#Preview("Bad host") {
    RemoteImage(url: "https://invalid.example/cover.jpg", icon: "puzzlepiece.extension")
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 8))
}
