//
//  VoiceReviewDraft.swift
//  loc
//
//  Pure mapping from a spoken transcript to the review that gets posted:
//  cleaned text, and the optional would-return sentiment inferred from what was said.
//

import Foundation

enum VoiceReviewDraft {
    /// Recordings shorter than this are treated as accidental presses.
    static let minimumDuration: TimeInterval = 0.7

    /// The review text for a transcript: whitespace collapsed, capitalized, end punctuation added.
    static func reviewText(from transcript: String) -> String {
        ReviewSummarizer.cleaned(transcript)
    }

    /// True when the press was too short or nothing intelligible was heard.
    static func isTooShort(duration: TimeInterval, transcript: String) -> Bool {
        duration < minimumDuration || reviewText(from: transcript).isEmpty
    }

    /// Infers the optional would-return sentiment from explicit phrases only.
    /// Returns nil when nothing explicit was said or the signals conflict, so a wrong guess is never posted silently.
    static func inferredWouldReturn(from transcript: String) -> Bool? {
        let text = " " + transcript.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ") + " "

        let negative = negativePhrases.contains { text.contains(" " + $0 + " ") }
        let positive = positivePhrases.contains { phrase in
            guard let range = text.range(of: " " + phrase + " ") else { return false }
            // "would come back" inside "wouldn't come back" is not positive.
            let before = text[..<range.lowerBound].split(separator: " ").suffix(1).first.map(String.init) ?? ""
            return !negators.contains(before)
        }
        switch (positive, negative) {
        case (true, false): return true
        case (false, true): return false
        default: return nil
        }
    }

    private static let negators: Set<String> = ["not", "never", "no", "don't", "dont", "wouldn't", "won't", "wouldn't"]

    private static let positivePhrases = [
        "would come back", "would go back", "would definitely come back", "would definitely go back",
        "will come back", "will go back", "will be back", "coming back", "going back",
        "would return", "will return", "definitely return", "can't wait to go back", "cant wait to go back",
        "volveria", "volveré", "volvere", "je reviendrai", "reviendrai"
    ]

    private static let negativePhrases = [
        "wouldn't come back", "wouldn't go back", "would not come back", "would not go back",
        "won't come back", "won't go back", "will not come back", "will not go back",
        "wouldn't return", "would not return", "won't return", "will not return",
        "never coming back", "never going back", "never go back", "never come back", "not coming back",
        "not going back", "no volveria", "no volveré", "je ne reviendrai pas"
    ]
}
