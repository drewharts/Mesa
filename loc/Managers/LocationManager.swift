//
//  LocationManager.swift
//  loc
//
//  Created by Andrew Hartsfield II on 8/7/24.
//

import CoreLocation
import Combine

class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let locationManager = CLLocationManager()
    @Published var currentLocation: CLLocation?
    #if DEBUG
    private let testLocationMode: String = ProcessInfo.processInfo.environment["UITEST_LOCATION"] ?? ""
    #endif

    override init() {
        super.init()
        #if DEBUG
        if testLocationMode == "delayed" {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(deliverTestLocation),
                name: Notification.Name("mesa.uitest.location"),
                object: nil
            )
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque(),
                { _, _, _, _, _ in
                    NotificationCenter.default.post(name: Notification.Name("mesa.uitest.location"), object: nil)
                },
                "mesa.uitest.location" as CFString,
                nil,
                .deliverImmediately
            )
        }
        #endif
        locationManager.delegate = self
        locationManager.requestWhenInUseAuthorization() // Request permission during initialization
        locationManager.startUpdatingLocation()
    }

    func requestLocationPermission() {
        // Ensure location services are enabled and request permission if needed
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        }
        locationManager.startUpdatingLocation()
    }

    // Delegate method called when location updates
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        #if DEBUG
        if testLocationMode == "delayed" || testLocationMode == "unavailable" { return }
        #endif
        if let location = locations.last {
            #if DEBUG
            print("[MapCenter] LocationManager.didUpdateLocations: \(location.coordinate)")
            #endif
            currentLocation = location
        }
    }

    #if DEBUG
    /// Delivers the location requested by the travel-time UI test.
    @objc private func deliverTestLocation() {
        Task { @MainActor in
            self.currentLocation = CLLocation(latitude: 40.7240, longitude: -73.9570)
        }
    }

    deinit {
        if testLocationMode == "delayed" {
            CFNotificationCenterRemoveEveryObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque()
            )
        }
    }
    #endif

    // New method for handling authorization changes
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        #if DEBUG
        print("[MapCenter] LocationManager.didChangeAuthorization: \(manager.authorizationStatus.rawValue)")
        #endif
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.startUpdatingLocation()
        case .denied, .restricted:
            print("Location access denied or restricted.")
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        @unknown default:
            print("Unknown authorization status.")
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location update failed: \(error.localizedDescription)")
    }
}
