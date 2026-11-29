//
//  PlaceInfoSection.swift
//  loc
//
//  Created by Cursor on 1/22/25.
//  Pure display component - no business logic, no ViewModel needed
//

import SwiftUI

struct PlaceInfoSection: View {
    let place: DetailPlace
    var isRefreshing: Bool = false
    var onRefresh: (() -> Void)? = nil
    var onAddPost: (() -> Void)? = nil
    /// When false, the Write a Review field is omitted so the parent can place it later.
    var showsWriteReview: Bool = true
    /// Short AI take (vibe + tips); replaces the generic description when available.
    var takeText: String? = nil
    /// Reservation link (Resy/OpenTable/...) when available; the button is hidden otherwise.
    var reservation: ReservationLink? = nil
    var onReserveTapped: (() -> Void)? = nil
    /// damnlines.com wait-time data for tracked NYC venues; the row is hidden when nil.
    var waitInfo: DamnlinesWaitInfo? = nil

    @Environment(\.openURL) private var openURL

    @State private var showingMenu = false
    @State private var showingWebsite = false

    private var hasActionButtons: Bool {
        let hasMenu = place.menuUrl != nil && !place.menuUrl!.isEmpty
        let hasWebsite = place.websiteUrl != nil && !place.websiteUrl!.isEmpty
        let hasPhone = place.phone != nil && !place.phone!.isEmpty
        return hasMenu || hasWebsite || hasPhone || reservation?.destinationURL != nil
    }

    private func actionButtonLabel(icon: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
            Text(text)
                .font(.system(size: 14, weight: .semibold))
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(.systemGray6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color(.systemGray4), lineWidth: 0.5)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Rating Row (Google/Mapbox)
            if let rating = place.rating, rating > 0 {
                HStack(spacing: 8) {
                    // Google logo
                    Image("GoogleLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 16)

                    HStack(spacing: 4) {
                        Text(String(format: "%.1f", rating))
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundColor(.black)

                        if let count = place.userRatingsTotal, count > 0 {
                            Text("(\(count.formatted()) reviews)")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                        }

                        if let onRefresh {
                            Button(action: onRefresh) {
                                if isRefreshing {
                                    ProgressView()
                                        .scaleEffect(0.6)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.caption)
                                        .foregroundColor(.gray.opacity(0.5))
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(isRefreshing)
                        }
                    }
                }
                .padding(.bottom, 8)
            }

            // Description sourced directly from place data (e.g. Google's editorial summary)
            Text(takeText ?? place.description ?? "No description available")
                .font(.footnote)
                .foregroundColor(.black)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 12)

            // Prominent, always-visible review CTA (not buried in the scrollable row below)
            if showsWriteReview, let onAddPost {
                GlassComposerButton(icon: "square.and.pencil", text: "Write a Review", action: onAddPost)
                    .accessibilityIdentifier("place.detail.writeReview")
                    .padding(.bottom, hasActionButtons ? 10 : 12)
            }

            // Action buttons row - horizontal scroll
            if hasActionButtons {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        // Reservation button
                        if let reservation, let url = reservation.destinationURL {
                            Button {
                                onReserveTapped?()
                                openURL(url)
                            } label: {
                                ReserveActionLabel(link: reservation)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("place.detail.reserve")
                        }

                        // Menu button
                        if let menuUrl = place.menuUrl, !menuUrl.isEmpty, let url = URL(string: menuUrl) {
                            Button {
                                showingMenu = true
                            } label: {
                                actionButtonLabel(icon: "book.pages", text: "Menu")
                            }
                            .buttonStyle(.plain)
                            .sheet(isPresented: $showingMenu) {
                                SafariView(url: url)
                                    .ignoresSafeArea()
                            }
                        }

                        // Website button
                        if let websiteUrl = place.websiteUrl, !websiteUrl.isEmpty, let url = URL(string: websiteUrl) {
                            Button {
                                showingWebsite = true
                            } label: {
                                actionButtonLabel(icon: "globe", text: "Website")
                            }
                            .buttonStyle(.plain)
                            .sheet(isPresented: $showingWebsite) {
                                SafariView(url: url)
                                    .ignoresSafeArea()
                            }
                        }

                        // Call button
                        if let phone = place.phone, !phone.isEmpty {
                            Button {
                                let cleanedPhone = phone.replacingOccurrences(of: " ", with: "")
                                    .replacingOccurrences(of: "-", with: "")
                                    .replacingOccurrences(of: "(", with: "")
                                    .replacingOccurrences(of: ")", with: "")
                                if let url = URL(string: "tel://\(cleanedPhone)") {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                actionButtonLabel(icon: "phone.fill", text: "Call")
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("place.detail.call")
                        }
                    }
                }
                .padding(.bottom, 12)
            }

            if let waitInfo {
                DamnlinesWaitRow(info: waitInfo)
            }
        }
    }
}

// MARK: - Preview (Super Simple!)
#Preview {
    var mockPlace = DetailPlace()
    mockPlace.name = "Sample Restaurant"
    mockPlace.description = "A cozy Italian restaurant serving authentic pasta and pizza in a warm, family-friendly atmosphere."
    mockPlace.rating = 4.5
    mockPlace.userRatingsTotal = 234

    return PlaceInfoSection(place: mockPlace)
        .padding()
}

