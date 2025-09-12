//
//  UIUpdateCoordinator.swift
//  BonjourScanner
//
//  Handles batched UI updates to prevent UI freezing during heavy discovery
//

import Foundation

class UIUpdateCoordinator {
    private let repository: DeviceRepository.Repository
    private let updateHandler: () -> Void

    // Performance optimization: batch UI updates
    private var pendingUpdates: [String: Device] = [:]
    private var updateWorkItem: DispatchWorkItem?
    private var lastUIUpdateTime: Date = Date.distantPast

    init(repository: DeviceRepository.Repository, updateHandler: @escaping () -> Void) {
        self.repository = repository
        self.updateHandler = updateHandler
    }

    /// Schedule a batched UI update
    func scheduleUIUpdate() {
        updateWorkItem?.cancel()

        // Rate limiting: don't update UI more than once per 200ms during heavy discovery
        // Reduced from 500ms to 200ms for more responsive UI updates
        let now = Date()
        let timeSinceLastUpdate = now.timeIntervalSince(lastUIUpdateTime)
        let delay: TimeInterval = lastUIUpdateTime == Date.distantPast ? 0 : (timeSinceLastUpdate < 0.2 ? 0.2 : 0.1)

        let workItem = DispatchWorkItem { [weak self] in
            self?.lastUIUpdateTime = Date()
            self?.updateHandler()
        }

        updateWorkItem = workItem

        // Delay update to batch multiple rapid updates and prevent UI freezing
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    /// Force immediate UI update
    func forceUIUpdate() {
        updateWorkItem?.cancel()
        lastUIUpdateTime = Date()
        updateHandler()
    }

    /// Clear any pending updates
    func clearPendingUpdates() {
        updateWorkItem?.cancel()
        pendingUpdates.removeAll()
    }
}