//
//  PlaceDetailSheetMetrics.swift
//  loc
//
//  Holds the latest measured place detail content metrics for a host (the system sheet or the tab
//  sheet). Reports are debounced so expanding a row does not resize the sheet on every animation frame.
//

import Combine
import CoreGraphics
import Foundation

@MainActor
final class PlaceDetailSheetMetrics: ObservableObject {
    @Published private(set) var metrics: PlaceDetailContentMetrics = .zero

    private let reports = PassthroughSubject<PlaceDetailContentMetrics, Never>()
    private var subscription: AnyCancellable?

    /// Creates the holder; `debounce` is how long a measurement must stay unchanged before it is published.
    init(debounce: DispatchQueue.SchedulerTimeType.Stride = .milliseconds(120)) {
        subscription = reports
            .debounce(for: debounce, scheduler: DispatchQueue.main)
            .removeDuplicates()
            .sink { [weak self] value in self?.metrics = value }
    }

    /// Records a fresh measurement (heights are rounded to whole points).
    func report(_ value: PlaceDetailContentMetrics) {
        reports.send(PlaceDetailContentMetrics(contentHeight: value.contentHeight.rounded(), stripHeight: value.stripHeight.rounded()))
    }

    /// Forgets the measurement (the place sheet closed), so the next place starts from the default detents.
    func reset() {
        metrics = .zero
    }
}
