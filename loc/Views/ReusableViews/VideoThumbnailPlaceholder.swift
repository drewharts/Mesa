import SwiftUI

/// Loading and unavailable states for a video thumbnail tile.
/// A missing or expired thumbnail still leaves the tile tappable so the video can open.
struct VideoThumbnailPlaceholder: View {
    enum Mode {
        case loading
        case unavailable
    }

    let mode: Mode
    let size: CGSize
    let cornerRadius: CGFloat

    var body: some View {
        Rectangle()
            .fill(Color(.systemGray6))
            .frame(width: size.width, height: size.height)
            .cornerRadius(cornerRadius)
            .overlay(overlay)
            .accessibilityLabel(mode == .unavailable ? "Open video" : "Loading video")
    }

    @ViewBuilder
    private var overlay: some View {
        switch mode {
        case .loading:
            ProgressView()
                .scaleEffect(0.8)
        case .unavailable:
            Image(systemName: "play.circle.fill")
                .font(.system(size: min(size.width, size.height) * 0.28))
                .foregroundColor(.secondary)
        }
    }
}
