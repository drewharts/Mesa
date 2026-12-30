//
//  HoldToReviewButton.swift
//  loc
//
//  The place page's "Write a Review" button: a tap opens the written review composer,
//  a press and hold records a spoken review and confirms it in place.
//

import SwiftUI

struct HoldToReviewButton: View {
    let place: DetailPlace?
    let onTap: () -> Void

    @EnvironmentObject private var profile: ProfileViewModel
    @EnvironmentObject private var userSession: UserSession
    @EnvironmentObject private var selectedPlaceVM: SelectedPlaceViewModel

    @StateObject private var model: HoldVoiceReviewViewModel
    @State private var pressActive = false
    @State private var holdStarted = false
    @State private var movedTooFar = false
    @State private var holdTask: Task<Void, Never>?
    @State private var pulse = false
    @State private var configured = false

    private static let holdThreshold: UInt64 = 300_000_000

    init(place: DetailPlace?, onTap: @escaping () -> Void) {
        self.place = place
        self.onTap = onTap
        // Author is filled in from the environment on first hold; placeholder until then.
        _model = StateObject(wrappedValue: HoldVoiceReviewViewModel(
            place: place ?? DetailPlace(),
            author: .init(userId: "", firstName: "", lastName: "", profilePhotoUrl: ""),
            onPosted: { _ in }
        ))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch model.phase {
            case .confirming, .posting:
                confirmationCard
            case .posted:
                postedRow
            default:
                button
            }

            if model.phase == .recording, !model.liveTranscript.isEmpty {
                Text(model.liveTranscript)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
                    .accessibilityIdentifier("voiceReview.liveTranscript")
            }

            if case .problem(let message) = model.phase {
                problemRow(message)
            }

            if model.phase == .permissionDenied {
                deniedRow
            }

            if let hint = model.hint, model.phase == .idle {
                Text(hint)
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: model.phase)
        .onChange(of: place?.id) { _, _ in
            if let place { model.update(place: place) }
        }
        .onDisappear { model.cancelAll() }
    }

    // MARK: - Button

    private var isRecording: Bool { model.phase == .recording }

    private var button: some View {
        HStack(spacing: 12) {
            if model.phase == .transcribing {
                ProgressView()
                    .frame(width: 22, height: 22)
                Text("Transcribing...")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
            } else if isRecording {
                ZStack {
                    Circle()
                        .fill(Color.red.opacity(0.25))
                        .frame(width: 22, height: 22)
                        .scaleEffect(pulse ? 1.6 + CGFloat(model.level) * 0.6 : 1.0)
                        .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulse)
                    Circle()
                        .fill(Color.red)
                        .frame(width: 12, height: 12)
                }
                .frame(width: 22)
                Text("Recording, release to finish")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.red)
            } else {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.secondary)
                Text("Write a Review")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if isRecording {
                Text(model.elapsedLabel)
                    .font(.system(size: 15, weight: .medium).monospacedDigit())
                    .foregroundColor(.red)
                    .accessibilityIdentifier("voiceReview.timer")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(isRecording ? AnyShapeStyle(Color.red.opacity(0.10)) : AnyShapeStyle(.ultraThinMaterial))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isRecording ? Color.red.opacity(0.5) : Color(.quaternaryLabel), lineWidth: isRecording ? 1 : 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .scaleEffect(pressActive && !isRecording ? 0.98 : 1)
        .simultaneousGesture(pressGesture)
        .onChange(of: isRecording) { _, recording in pulse = recording }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("place.detail.writeReview")
        .accessibilityLabel(isRecording ? "Recording" : "Write a Review")
        .accessibilityHint("Tap to write a review, or touch and hold to record one")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onTap() }
    }

    private var pressGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard model.phase == .idle || isProblemPhase else { return }
                if !pressActive {
                    pressActive = true
                    holdStarted = false
                    movedTooFar = false
                    holdTask?.cancel()
                    holdTask = Task {
                        try? await Task.sleep(nanoseconds: Self.holdThreshold)
                        guard !Task.isCancelled, pressActive, !movedTooFar else { return }
                        holdStarted = true
                        configureModelIfNeeded()
                        model.holdBegan()
                    }
                }
                if abs(value.translation.height) > 12 || abs(value.translation.width) > 12 {
                    movedTooFar = true
                    if !holdStarted { holdTask?.cancel() }
                }
            }
            .onEnded { _ in
                holdTask?.cancel()
                let wasPress = pressActive
                pressActive = false
                guard wasPress else { return }
                if holdStarted {
                    holdStarted = false
                    model.holdEnded()
                } else if !movedTooFar, model.phase == .idle || isProblemPhase {
                    onTap()
                }
            }
    }

    private var isProblemPhase: Bool {
        if case .problem = model.phase { return true }
        return model.phase == .permissionDenied
    }


    private func configureModelIfNeeded() {
        guard !configured else { return }
        configured = true
        let author = HoldVoiceReviewViewModel.Author(
            userId: userSession.currentUserId ?? "",
            firstName: profile.user?.firstName ?? "",
            lastName: profile.user?.lastName ?? "",
            profilePhotoUrl: profile.user?.profilePhotoURL?.absoluteString ?? ""
        )
        let place = self.place
        let selected = selectedPlaceVM
        model.configure(author: author, onPosted: { post in selected.addPost(post) })
        if let place { model.update(place: place) }
    }

    // MARK: - Confirmation

    private var confirmationCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your review")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button {
                    model.discard()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Color(.tertiarySystemFill)))
                }
                .accessibilityLabel("Discard review")
                .accessibilityIdentifier("voiceReview.discard")
                .disabled(model.phase == .posting)
            }

            TextField("Your review", text: $model.draftText, axis: .vertical)
                .font(.body)
                .lineLimit(2...8)
                .disabled(model.phase == .posting)
                .accessibilityIdentifier("voiceReview.draft")

            if let sentiment = model.wouldReturn {
                Button {
                    model.wouldReturn = !sentiment
                } label: {
                    Label(sentiment ? "Would go back" : "Wouldn't go back",
                          systemImage: sentiment ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                        .font(.footnote.weight(.medium))
                        .foregroundColor(sentiment ? .green : .red)
                }
                .accessibilityHint("Tap to change")
                .disabled(model.phase == .posting)
            }

            if let error = model.postError {
                Text(error)
                    .font(.footnote)
                    .foregroundColor(.red)
            }

            HStack(spacing: 12) {
                Button {
                    model.reRecord()
                } label: {
                    Text("Re-record")
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
                .disabled(model.phase == .posting)
                .accessibilityIdentifier("voiceReview.rerecord")

                Spacer()

                Button {
                    model.accept()
                } label: {
                    HStack(spacing: 6) {
                        if model.phase == .posting { ProgressView().tint(.white) }
                        Text("Accept")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.accentColor))
                }
                .disabled(!model.canAccept)
                .accessibilityIdentifier("voiceReview.accept")
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.quaternary, lineWidth: 0.5))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("voiceReview.confirmation")
    }

    private var postedRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundColor(.green)
            Text("Review posted")
                .font(.system(size: 15, weight: .medium))
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial))
        .accessibilityIdentifier("voiceReview.posted")
    }

    private func problemRow(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(message)
                .font(.footnote)
                .foregroundColor(.secondary)
            HStack(spacing: 16) {
                Text("Hold the button to try again")
                    .font(.footnote.weight(.semibold))
                Button("Write instead") {
                    model.discard()
                    onTap()
                }
                .font(.footnote.weight(.semibold))
            }
        }
        .accessibilityIdentifier("voiceReview.problem")
    }

    private var deniedRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Mesa needs microphone and speech recognition access to turn your voice into a review. You can still write one.")
                .font(.footnote)
                .foregroundColor(.secondary)
            HStack(spacing: 16) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: url)
                }
                Button("Write instead") {
                    model.discard()
                    onTap()
                }
            }
            .font(.footnote.weight(.semibold))
        }
        .accessibilityIdentifier("voiceReview.denied")
    }
}
