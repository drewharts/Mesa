//
//  HoldVoiceReviewViewModel.swift
//  loc
//
//  Hold-to-record voice review on the place page: hold records, release transcribes,
//  one confirmation, Accept posts through the same path as the written review.
//

import SwiftUI
import UIKit

@MainActor
final class HoldVoiceReviewViewModel: ObservableObject {
    enum Phase: Equatable {
        case idle
        case recording
        case transcribing
        case confirming
        case posting
        case posted
        /// Nothing usable was recorded, or transcription failed. Offers retry / write instead.
        case problem(String)
        case permissionDenied
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var liveTranscript = ""
    @Published private(set) var level: Float = 0
    @Published private(set) var elapsed: TimeInterval = 0
    /// Editable review text shown on the confirmation.
    @Published var draftText = ""
    /// Optional would-return sentiment inferred from speech; the user can change it before Accept.
    @Published var wouldReturn: Bool?

    static let maxDuration: TimeInterval = 120

    /// Who is posting and where the saved review is shown.
    struct Author {
        let userId: String
        let firstName: String
        let lastName: String
        let profilePhotoUrl: String
    }

    private let transcriber = SpeechTranscriber()
    private var place: DetailPlace
    private var author: Author
    private var onPosted: (PlacePost) -> Void
    private var timer: Timer?
    private var holdActive = false
    private var recordedDuration: TimeInterval = 0
    private var permissionTask: Task<Void, Never>?
    /// Transcript delivered if recognition ended (final result or error) before the user released.
    private var earlyTranscript: String?
    private var audioUsed = false

    init(place: DetailPlace, author: Author, onPosted: @escaping (PlacePost) -> Void) {
        self.place = place
        self.author = author
        self.onPosted = onPosted
        transcriber.onTranscript = { [weak self] in self?.liveTranscript = $0 }
        transcriber.onLevel = { [weak self] in self?.level = $0 }
        transcriber.onFinished = { [weak self] in self?.handleFinished(transcript: $0) }
    }

    /// Supplies the signed-in author and the callback that shows the saved review, once the view has its environment.
    func configure(author: Author, onPosted: @escaping (PlacePost) -> Void) {
        self.author = author
        self.onPosted = onPosted
    }

    /// Keeps the place current when the sheet swaps to another place.
    func update(place: DetailPlace) {
        guard place.id != self.place.id || place.name != self.place.name else { return }
        cancelAll()
        self.place = place
    }

    var elapsedLabel: String {
        String(format: "%d:%02d", Int(elapsed) / 60, Int(elapsed) % 60)
    }

    var canAccept: Bool {
        phase == .confirming && !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Hold

    /// Finger has been held long enough: ask for permissions if needed, then record.
    func holdBegan() {
        guard phase == .idle || isProblem else { return }
        holdActive = true
        permissionTask = Task { await begin() }
    }

    /// Finger lifted. Stops recording if it started; otherwise the press was a tap or ended during the permission prompt.
    func holdEnded() {
        holdActive = false
        if phase == .recording {
            stopRecording()
        }
    }

    private var isProblem: Bool {
        if case .problem = phase { return true }
        return phase == .permissionDenied
    }

    private func begin() async {
        liveTranscript = ""
        elapsed = 0
        earlyTranscript = nil
        hint = nil
        if let stub = Self.stubTranscript {
            guard holdActive else { return }
            phase = .recording
            startTimer()
            _ = stub
            return
        }

        let alreadyAuthorized = SpeechTranscriber.permissionsDetermined
        guard await SpeechTranscriber.requestPermissions() == .granted else {
            phase = .permissionDenied
            return
        }
        // The system prompt interrupts the hold; don't start recording after the finger is gone.
        guard holdActive else {
            if !alreadyAuthorized { hint = "Hold the button to record your review." }
            return
        }
        do {
            audioUsed = true
            try transcriber.start()
            phase = .recording
            startTimer()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        } catch {
            phase = .problem("Couldn't start recording. Hold to try again.")
        }
    }

    private func stopRecording() {
        stopTimer()
        recordedDuration = elapsed
        level = 0
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        phase = .transcribing
        if let stub = Self.stubTranscript {
            // Long enough for the UI test to screenshot the Transcribing state.
            let delay: UInt64 = 2_500_000_000
            Task {
                try? await Task.sleep(nanoseconds: delay)
                self.handleFinished(transcript: stub == "<empty>" ? "" : stub)
            }
            return
        }
        if let earlyTranscript {
            self.earlyTranscript = nil
            handleFinished(transcript: earlyTranscript)
            return
        }
        transcriber.stop()
    }

    private func handleFinished(transcript: String) {
        if phase == .recording {
            // Recognition ended while still holding (for example, no speech detected).
            // Keep what was heard and deliver it when the user releases.
            earlyTranscript = transcript
            transcriber.cancel()
            return
        }
        guard phase == .transcribing else { return }
        if VoiceReviewDraft.isTooShort(duration: recordedDuration, transcript: transcript) {
            phase = .problem("Didn't catch that. Hold the button and speak, then let go.")
            return
        }
        draftText = VoiceReviewDraft.reviewText(from: transcript)
        wouldReturn = VoiceReviewDraft.inferredWouldReturn(from: transcript)
        phase = .confirming
    }

    // MARK: - Confirmation actions

    /// Posts the review immediately through the same service and table as a written review.
    func accept() {
        guard canAccept else { return }
        let text = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        phase = .posting
        Task {
            do {
                var target = place
                if target.hasPlaceholderID {
                    target = try await PlaceRepository.shared.ensureResolved(target)
                    place = target
                }
                let post = PlacePost(
                    id: UUID().uuidString,
                    userId: author.userId,
                    profilePhotoUrl: author.profilePhotoUrl,
                    userFirstName: author.firstName,
                    userLastName: author.lastName,
                    placeId: target.id.uuidString,
                    placeName: target.name,
                    text: text,
                    timestamp: Date(),
                    images: [],
                    likes: 0,
                    wouldReturn: wouldReturn
                )
                if Self.stubTranscript == nil {
                    try await save(post, for: target)
                }
                onPosted(post)
                phase = .posted
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                try? await Task.sleep(nanoseconds: 1_600_000_000)
                if phase == .posted {
                    phase = .idle
                    hint = nil
                }
            } catch {
                phase = .confirming
                postError = "Couldn't post your review. Tap Accept to try again."
            }
        }
    }

    @Published private(set) var postError: String?
    /// Short guidance under the button, e.g. after the first-use permission prompt.
    @Published private(set) var hint: String?

    private func save(_ post: PlacePost, for place: DetailPlace) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            PostService.shared.savePost(post, forPlace: place) { result in
                cont.resume(with: result)
            }
        }
    }

    /// Discards the draft and returns to the button.
    func discard() {
        cancelAll()
    }

    /// Drops the draft so the user can hold to record again.
    func reRecord() {
        cancelAll()
    }

    func cancelAll() {
        permissionTask?.cancel()
        stopTimer()
        if audioUsed {
            transcriber.cancel()
            audioUsed = false
        }
        earlyTranscript = nil
        holdActive = false
        level = 0
        postError = nil
        phase = .idle
    }

    // MARK: - Timer

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.phase == .recording else { return }
                self.elapsed += 0.1
                if self.elapsed >= Self.maxDuration { self.stopRecording() }
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    /// DEBUG-only canned transcript for UI tests (simulator has no usable microphone input).
    static var stubTranscript: String? {
        #if DEBUG
        let value = ProcessInfo.processInfo.environment["UITEST_VOICE_REVIEW_TRANSCRIPT"] ?? ""
        return value.isEmpty ? nil : value
        #else
        return nil
        #endif
    }
}
