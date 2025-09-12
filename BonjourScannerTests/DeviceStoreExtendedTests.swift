// filepath: BonjourScannerTests/DeviceStoreExtendedTests.swift
#if ENABLE_EXTENDED_TESTS
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct DeviceStoreExtendedTests {

    @MainActor
    private func makeDeviceStore() -> DeviceStore {
        let logger = LoggingService.Logger(maxSize: 200)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classificationService = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService, loadFromICloud: false)
        classificationService.updateDeviceStore(store)
        return store
    }

    @MainActor
    @Test func testDeviceStoreSearchByHostname() async throws {
        let deviceStore = makeDeviceStore()

        let device1 = Device(hostname: "MacBook-Pro.local", ips: ["192.168.1.100"], services: [], vendor: "Apple", deviceType: "MacBook Pro")
        let device2 = Device(hostname: "iPhone.local", ips: ["192.168.1.101"], services: [], vendor: "Apple", deviceType: "iPhone")

        deviceStore.updateDevice(key: "MacBook-Pro.local", device: device1)
        deviceStore.updateDevice(key: "iPhone.local", device: device2)

        #expect(deviceStore.devices.count == 2)
        #expect(deviceStore.devices.keys.contains("MacBook-Pro.local"))
        #expect(deviceStore.devices.keys.contains("iPhone.local"))
    }

    @MainActor
    @Test func testDeviceStoreIPStorage() async throws {
        let deviceStore = makeDeviceStore()
        let device = Device(hostname: "TestDevice.local", ips: ["192.168.1.100", "10.0.0.50"], services: [])
        deviceStore.updateDevice(key: "TestDevice.local", device: device)
        #expect(deviceStore.devices.count == 1)
        let storedDevice = deviceStore.devices["TestDevice.local"]
        #expect(storedDevice?.ips.contains("192.168.1.100") == true)
        #expect(storedDevice?.ips.contains("10.0.0.50") == true)
    }

    @MainActor
    @Test func testDeviceStoreMACStorage() async throws {
        let deviceStore = makeDeviceStore()
        let device = Device(hostname: "TestDevice.local", ips: ["192.168.1.100"], services: [], mac: "AA:BB:CC:DD:EE:FF", vendor: "Test Vendor")
        deviceStore.updateDevice(key: "TestDevice.local", device: device)
        let storedDevice = deviceStore.devices["TestDevice.local"]
        #expect(storedDevice?.mac == "AA:BB:CC:DD:EE:FF")
        #expect(storedDevice?.vendor == "Test Vendor")
    }

    @MainActor
    @Test func testDeviceStoreServiceStorage() async throws {
        let deviceStore = makeDeviceStore()
        let device = Device(hostname: "Printer.local", ips: ["192.168.1.100"], services: [
            ServiceInfo(name: "Printer", port: 631, type: "_ipp._tcp"),
            ServiceInfo(name: "Printer", port: 80, type: "_http._tcp")
        ], deviceType: "Network Printer")
        deviceStore.updateDevice(key: "Printer.local", device: device)
        let storedDevice = deviceStore.devices["Printer.local"]
        #expect(storedDevice?.services.count == 2)
        #expect(storedDevice?.deviceType == "Network Printer")
    }

    @MainActor
    @Test func testDeviceStoreDeviceTypeStorage() async throws {
        let deviceStore = makeDeviceStore()
        let macDevice = Device(hostname: "MacBook.local", ips: ["192.168.1.100"], services: [], vendor: "Apple", deviceType: "MacBook Pro")
        let printerDevice = Device(hostname: "Printer.local", ips: ["192.168.1.101"], services: [ServiceInfo(name: "Printer", port: 631, type: "_ipp._tcp")], deviceType: "Network Printer")
        deviceStore.updateDevice(key: "MacBook.local", device: macDevice)
        deviceStore.updateDevice(key: "Printer.local", device: printerDevice)
        #expect(deviceStore.devices.count == 2)
        #expect(deviceStore.devices["MacBook.local"]?.deviceType == "MacBook Pro")
        #expect(deviceStore.devices["Printer.local"]?.deviceType == "Network Printer")
    }

    @MainActor
    @Test func testDeviceStoreVendorStorage() async throws {
        let deviceStore = makeDeviceStore()
        let appleDevice = Device(hostname: "iPhone.local", ips: ["192.168.1.100"], services: [], vendor: "Apple", deviceType: "iPhone")
        let samsungDevice = Device(hostname: "Galaxy.local", ips: ["192.168.1.101"], services: [], vendor: "Samsung", deviceType: "Android Phone")
        deviceStore.updateDevice(key: "iPhone.local", device: appleDevice)
        deviceStore.updateDevice(key: "Galaxy.local", device: samsungDevice)
        #expect(deviceStore.devices.count == 2)
        #expect(deviceStore.devices["iPhone.local"]?.vendor == "Apple")
        #expect(deviceStore.devices["Galaxy.local"]?.vendor == "Samsung")
    }

    @MainActor
    @Test func testDeviceStoreMultipleDevices() async throws {
        let deviceStore = makeDeviceStore()
        let d1 = Device(hostname: "MacBook.local", ips: ["192.168.1.100"], services: [], vendor: "Apple", deviceType: "MacBook Pro")
        let d2 = Device(hostname: "iPhone.local", ips: ["192.168.1.101"], services: [], vendor: "Apple", deviceType: "iPhone")
        let d3 = Device(hostname: "Printer.local", ips: ["192.168.1.102"], services: [ServiceInfo(name: "Printer", port: 631, type: "_ipp._tcp")], vendor: "HP", deviceType: "Network Printer")
        deviceStore.updateDevice(key: "MacBook.local", device: d1)
        deviceStore.updateDevice(key: "iPhone.local", device: d2)
        deviceStore.updateDevice(key: "Printer.local", device: d3)
        #expect(deviceStore.devices.count == 3)
        #expect(deviceStore.devices["MacBook.local"]?.deviceType == "MacBook Pro")
        #expect(deviceStore.devices["iPhone.local"]?.deviceType == "iPhone")
        #expect(deviceStore.devices["Printer.local"]?.deviceType == "Network Printer")
    }

    @MainActor
    @Test func testDeviceStoreDeviceOperations() async throws {
        let deviceStore = makeDeviceStore()
        let d1 = Device(hostname: "Zulu.local", ips: ["192.168.1.100"], services: [], vendor: "Apple", deviceType: "MacBook Pro")
        let d2 = Device(hostname: "Alpha.local", ips: ["192.168.1.101"], services: [], vendor: "Samsung", deviceType: "Android Phone")
        deviceStore.updateDevice(key: "Zulu.local", device: d1)
        deviceStore.updateDevice(key: "Alpha.local", device: d2)
        #expect(deviceStore.devices.count == 2)
        let retrieved = deviceStore.getDevice(key: "Zulu.local")
        #expect(retrieved?.hostname == "Zulu.local")
        deviceStore.removeDevice(key: "Alpha.local")
        #expect(deviceStore.devices.count == 1)
        #expect(deviceStore.devices["Alpha.local"] == nil)
        deviceStore.clear()
        #expect(deviceStore.devices.count == 0)
    }

    @MainActor
    @Test func testDeviceStoreDeviceRetrieval() async throws {
        let deviceStore = makeDeviceStore()
        let device = Device(hostname: "TestDevice.local", ips: ["192.168.1.100"], services: [])
        deviceStore.updateDevice(key: "TestDevice.local", device: device)
        let retrieved = deviceStore.getDevice(key: "TestDevice.local")
        #expect(retrieved?.hostname == "TestDevice.local")
        #expect(retrieved?.ips.contains("192.168.1.100") == true)
        let nonExistent = deviceStore.getDevice(key: "nonexistent")
        #expect(nonExistent == nil)
    }

    @MainActor
    @Test func testDeviceStoreDeviceProperties() async throws {
        let deviceStore = makeDeviceStore()
        let d1 = Device(hostname: "MacBook.local", ips: ["192.168.1.100"], services: [], vendor: "Apple", deviceType: "MacBook Pro")
        let d2 = Device(hostname: "iPhone.local", ips: ["192.168.1.101"], services: [], vendor: "Apple", deviceType: "iPhone")
        deviceStore.updateDevice(key: "MacBook.local", device: d1)
        deviceStore.updateDevice(key: "iPhone.local", device: d2)
        let macBook = deviceStore.devices["MacBook.local"]
        #expect(macBook?.deviceType == "MacBook Pro")
        #expect(macBook?.vendor == "Apple")
        let iPhone = deviceStore.devices["iPhone.local"]
        #expect(iPhone?.deviceType == "iPhone")
        #expect(iPhone?.vendor == "Apple")
    }

    @MainActor
    @Test func testDeviceStoreOfflineDataMerge() async throws {
        let deviceStore = makeDeviceStore()
        let offlineDevices: [String: Device] = [
            "offline1": Device(hostname: "OfflineDevice1.local", ips: ["192.168.1.200"], services: [ServiceInfo(name: "Offline", port: 443, type: "_https._tcp")], firstSeen: Date().addingTimeInterval(-3600), lastSeen: nil)
        ]
        deviceStore.mergeOfflineDevices(offlineDevices)
        #expect(deviceStore.devices.count == 1)
        let mergedDevice = deviceStore.devices["offline1"]
        #expect(mergedDevice?.hostname == "OfflineDevice1.local")
        #expect(mergedDevice?.lastSeen == nil)
    }

    @MainActor
    @Test func testDeviceStoreDeviceUpdate() async throws {
        let deviceStore = makeDeviceStore()
        let initial = Device(hostname: "TestDevice.local", ips: ["192.168.1.100"], services: [])
        deviceStore.updateDevice(key: "TestDevice.local", device: initial)
        let updated = Device(hostname: "TestDevice.local", ips: ["192.168.1.100", "10.0.0.1"], services: [ServiceInfo(name: "Test", port: 80, type: "_http._tcp")], mac: "AA:BB:CC:DD:EE:FF", vendor: "Test Vendor", deviceType: "Test Device", firstSeen: initial.firstSeen, lastSeen: Date())
        deviceStore.updateDevice(key: "TestDevice.local", device: updated)
        let retrieved = deviceStore.getDevice(key: "TestDevice.local")
        #expect(retrieved?.ips.count == 2)
        #expect(retrieved?.mac == "AA:BB:CC:DD:EE:FF")
        #expect(retrieved?.vendor == "Test Vendor")
        #expect(retrieved?.services.count == 1)
    }
}
#endif
