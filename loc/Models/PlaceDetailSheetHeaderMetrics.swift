//
//  PlaceDetailSheetHeaderMetrics.swift
//  loc
//
//  Spacing for the fixed place-detail title row that sits under the sheet grabber.
//  Grabber plus this row is the drag target that resizes the sheet.
//

import CoreGraphics

enum PlaceDetailSheetHeaderMetrics {
    /// Height of the system sheet grabber and of the Explore tab sheet's grabber-only strip.
    static let typicalGrabberHeight: CGFloat = 22
    /// Space between the grabber and the title, tight enough to keep the drag target compact.
    static let topPadding: CGFloat = 12
    /// Space under the title row, matching the previous title-row padding.
    static let bottomPadding: CGFloat = 3
    /// One line of `.largeTitle` (and the 32 pt action buttons with their 2 pt offset).
    static let minTitleContentHeight: CGFloat = 34
    /// Horizontal inset shared with the scrolling content below.
    static let horizontalPadding: CGFloat = 24

    /// Minimum height of the title row itself, including bottom padding, excluding the grabber.
    static var minRowHeight: CGFloat { minTitleContentHeight + bottomPadding }

    /// Minimum height of the header as a drag target: grabber, top padding, and title row.
    static var minGrabberPlusRowHeight: CGFloat {
        typicalGrabberHeight + topPadding + minRowHeight
    }
}
