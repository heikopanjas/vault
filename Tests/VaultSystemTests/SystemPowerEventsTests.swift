import Foundation
import IOKit.pwr_mgt
import TestSupport
import Testing
import VaultKit

@testable import VaultSystem

@Suite struct SystemPowerEventsTests {
    @Test func registersForSystemPower() {
        #expect(SystemPowerEvents().isRegistered == true)
    }

    @Test func failedRegistrationIsReported() {
        let events = SystemPowerEvents(fallbackDelay: .seconds(20), register: { _, _, _, _ in 0 })
        #expect(events.isRegistered == false)
    }

    @Test func canSleepIsAllowedWithoutAnEvent() async throws {
        let events = SystemPowerEvents(fallbackDelay: .seconds(20), register: IORegisterForSystemPower)
        let recorder = EventRecorder(events.events)
        events.handle(messageType: SystemPowerEvents.canSystemSleep, argument: nil)
        events.handle(messageType: SystemPowerEvents.systemHasPoweredOn, argument: nil)
        try await recorder.wait(within: .seconds(2)) { $0.count == 1 }
        guard case .hasPoweredOn = try #require(recorder.elements.first) else {
            Issue.record("expected only hasPoweredOn")
            return
        }
    }

    @Test func willSleepIsAllowedByTheFallbackAndOnlyOnce() async throws {
        let events = SystemPowerEvents(fallbackDelay: .milliseconds(50), register: IORegisterForSystemPower)
        let recorder = EventRecorder(events.events)
        events.handle(messageType: SystemPowerEvents.systemWillSleep, argument: UnsafeMutableRawPointer(bitPattern: 1))
        try await recorder.wait(within: .seconds(2)) { $0.isEmpty == false }
        guard case .willSleep(let acknowledging) = try #require(recorder.elements.first) else {
            Issue.record("expected willSleep")
            return
        }
        let acknowledgement = try #require(acknowledging as? PowerChangeAcknowledgement)
        let deadline = ContinuousClock.now + .seconds(2)
        while acknowledgement.isAllowed == false, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(acknowledgement.isAllowed == true)
        acknowledgement.allow()
        acknowledgement.allow()
        #expect(acknowledgement.isAllowed == true)
    }

    @Test func unknownMessagesAreIgnored() async throws {
        let events = SystemPowerEvents(fallbackDelay: .seconds(20), register: IORegisterForSystemPower)
        let recorder = EventRecorder(events.events)
        events.handle(messageType: 0xE000_0999, argument: nil)
        try await Task.sleep(for: .milliseconds(50))
        #expect(recorder.elements.isEmpty == true)
    }

    @Test func callbackForwardsToTheHandler() async throws {
        let events = SystemPowerEvents(fallbackDelay: .seconds(20), register: IORegisterForSystemPower)
        let recorder = EventRecorder(events.events)
        SystemPowerEvents.callback(Unmanaged.passUnretained(events).toOpaque(), 0, SystemPowerEvents.systemHasPoweredOn, nil)
        try await recorder.wait(within: .seconds(2)) { $0.count == 1 }
    }
}
