import Foundation

/// Parses a stored or refreshed video thumbnail URL.
/// Empty strings are not usable; place-detail records often arrive that way because
/// get_place_tiktoks historically omitted thumbnail_url.
enum VideoThumbnailURL {
    /// A trimmed http(s) URL, or nil if the string cannot be loaded as an image address.
    static func parse(_ raw: String?) -> URL? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return nil }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return nil
        }
        return url
    }

    /// The trimmed string if it is a usable URL, otherwise empty.
    static func resolvedString(_ raw: String?) -> String {
        parse(raw)?.absoluteString ?? ""
    }
}
