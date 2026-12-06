//
//  VideoThumbnailCard.swift
//  loc
//
//  Dumb view: Displays a video thumbnail with author info for selection grids.

import SwiftUI

struct VideoThumbnailCard: View {
    let video: ExternalVideo
    @State private var thumbnailUnavailable = false

    private let imageSize = CGSize(width: 160, height: 200)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if VideoThumbnailURL.parse(video.thumbnailURL) != nil, !thumbnailUnavailable {
                CustomImageLoader(
                    urlString: video.thumbnailURL,
                    contentMode: .fill,
                    frameSize: imageSize,
                    cornerRadius: 10,
                    showsFailureText: false,
                    onFailure: { thumbnailUnavailable = true }
                )
            } else {
                VideoThumbnailPlaceholder(
                    mode: .unavailable,
                    size: imageSize,
                    cornerRadius: 10
                )
            }

            Text("@\(video.author.username)")
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .onChange(of: video.thumbnailURL) { _, newValue in
            thumbnailUnavailable = VideoThumbnailURL.parse(newValue) == nil
        }
    }
}
