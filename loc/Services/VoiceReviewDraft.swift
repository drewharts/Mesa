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
        let collapsed = transcript.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let last = collapsed.last else { return "" }
        // Keep the punctuation of the spoken language (Japanese, Chinese, Hindi, Arabic).
        if "。！？．…।؟".contains(last) { return collapsed }
        if last.unicodeScalars.contains(where: { scalar in
            (0x3040...0x30FF).contains(scalar.value) || (0x4E00...0x9FFF).contains(scalar.value)
        }) {
            return collapsed + "。"
        }
        return ReviewSummarizer.cleaned(transcript)
    }

    /// True when the press was too short or nothing intelligible was heard.
    static func isTooShort(duration: TimeInterval, transcript: String) -> Bool {
        duration < minimumDuration || reviewText(from: transcript).isEmpty
    }

    /// Infers the optional would-return sentiment from explicit phrases only.
    /// Returns nil when nothing explicit was said or the signals conflict, so a wrong guess is never posted silently.
    static func inferredWouldReturn(from transcript: String) -> Bool? {
        let words = tokens(transcript)
        let negative = negativePhrases.contains { contains(words, $0) }
        let positive = positivePhrases.contains { phrase in
            occurrences(words, phrase).contains { start in
                start == 0 || !negators.contains(words[start - 1])
            }
        }
        switch (positive, negative) {
        case (true, false): return true
        case (false, true): return false
        default: return nil
        }
    }

    /// Lowercased words, apostrophes normalized, common contractions expanded ("we'll" -> "we will").
    static func tokens(_ transcript: String) -> [String] {
        let normalized = transcript.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        let raw = normalized
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
        return raw.flatMap { word -> [String] in
            contractions[word] ?? [word]
        }
    }

    private static let contractions: [String: [String]] = [
        "we'll": ["we", "will"], "i'll": ["i", "will"], "you'll": ["you", "will"],
        "they'll": ["they", "will"], "won't": ["will", "not"], "wouldn't": ["would", "not"],
        "can't": ["can", "not"], "don't": ["do", "not"]
    ]

    private static func occurrences(_ words: [String], _ phrase: [String]) -> [Int] {
        guard !phrase.isEmpty, words.count >= phrase.count else { return [] }
        return (0...(words.count - phrase.count)).filter { Array(words[$0..<($0 + phrase.count)]) == phrase }
    }

    private static func contains(_ words: [String], _ phrase: [String]) -> Bool {
        !occurrences(words, phrase).isEmpty
    }

    private static let negators: Set<String> = ["not", "never", "no"]

    private static func phrases(_ list: [String]) -> [[String]] { list.map { $0.split(separator: " ").map(String.init) } }

    private static let positivePhrases = phrases([
        "would come back", "would go back", "would definitely come back", "would definitely go back",
        "will come back", "will go back", "will be back", "coming back", "going back",
        "would return", "will return", "definitely return", "can not wait to go back",
        "volveria", "volveré", "volvere", "je reviendrai"
    ])

    private static let negativePhrases = phrases([
        "would not come back", "would not go back", "will not come back", "will not go back",
        "would not return", "will not return",
        "never coming back", "never going back", "never go back", "never come back",
        "not coming back", "not going back", "no volveria", "no volveré", "ne reviendrai pas"
    ])
}
