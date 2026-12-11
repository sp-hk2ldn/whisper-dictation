//
//  OverlappingDictationTests.swift
//  WhisperDictationFeatureTests
//
//  Created by Stephen Parker on 11/12/2026.
//

import Foundation
import Testing
@testable import WhisperDictationFeature

@MainActor
struct OverlappingDictationTests {
    private struct CancelledTranscription: Equatable {
        let recordings: [UUID: [String]]
        let insertions: [String]
    }

    private struct QueuedRecording {
        let gesture: HotkeyGesture
        let sessionID: UUID
        let job: Task<DictationSessionCoordinator.SessionTimings?, Never>
    }

    @Test
    func recordsTranscriptReturnedAfterCancellationWithoutInsertingIt() async throws {
        let expectedText = "  Keep this too.\n"
        let recorder = TranscriptRecorderFake()
        let transcriber = GatedTranscriber(stubbedTranscript: FinalTranscript(text: expectedText))
        let inserter = GatedInserter()
        let coordinator = DictationSessionCoordinator(
            audio: OverlapAudio(),
            transcriber: transcriber,
            targets: RetainedTargets(),
            inserter: inserter,
            record: recorder.record
        )

        let startedID = await coordinator.beginDictation()
        let sessionID = try #require(startedID)
        let queued = coordinator.enqueueRecording(sessionID: sessionID)
        let job = try #require(queued)
        await transcriber.entered.wait()
        await coordinator.cancelDictation()
        await inserter.proceed.open()
        await transcriber.proceed.open()
        _ = await job.value

        let insertions = await inserter.texts
        let actual = CancelledTranscription(
            recordings: recorder.transcripts,
            insertions: insertions
        )
        let expected = CancelledTranscription(
            recordings: [sessionID: [expectedText]],
            insertions: []
        )
        #expect(actual == expected)
    }

    @Test func recordsDuringInsertionAndPreservesOrder() async {
        let rig = OverlapRig()
        await rig.coordinator.beginDictation()
        let first = rig.coordinator.enqueueRecording()!
        await rig.inserter.entered.wait()

        let nextID = await rig.coordinator.beginDictation()
        #expect(nextID != nil)
        #expect(rig.coordinator.phase == .recording)
        #expect(await rig.audio.starts == 2)
        let second = rig.coordinator.enqueueRecording(sessionID: nextID)!
        #expect(await rig.transcriber.calls == 1)
        await rig.inserter.proceed.open()
        _ = await first.value
        _ = await second.value

        #expect(await rig.inserter.texts == ["phrase 1", "phrase 2"])
        #expect(rig.coordinator.phase == .idle)
        #expect(rig.coordinator.pendingCount == 0)
        #expect(await rig.targets.retainedCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func tapToToggleRecordsDuringInsertionAndPreservesOrder() async throws {
        let rig = OverlapRig()
        let gesture = HotkeyGesture(mode: .tapToToggle)
        let first = try await recordPhraseViaTwoTaps(gesture, coordinator: rig.coordinator)

        await withTaskCancellationHandler {
            await rig.inserter.entered.wait()
        } onCancel: {
            Task { await rig.inserter.entered.open() }
        }

        let second: QueuedRecording
        do {
            try Task.checkCancellation()
            second = try await recordPhraseViaTwoTaps(first.gesture, coordinator: rig.coordinator)
        } catch {
            await rig.inserter.proceed.open()
            throw error
        }

        await rig.inserter.proceed.open()
        _ = await first.job.value
        _ = await second.job.value

        let actual = (
            await rig.inserter.texts,
            rig.coordinator.lastInsertionID,
            rig.coordinator.phase
        )
        let expected = (
            ["phrase 1", "phrase 2"],
            Optional(second.sessionID),
            DictationSessionCoordinator.Phase.idle
        )
        #expect(actual == expected)
    }

    private func recordPhraseViaTwoTaps(
        _ gesture: HotkeyGesture,
        coordinator: DictationSessionCoordinator
    ) async throws -> QueuedRecording {
        let begin = Self.tap(gesture)
        try #require(begin.command == .begin)
        let sessionID = try #require(await coordinator.beginDictation())
        let expectedPhase = DictationSessionCoordinator.Phase.recording
        try #require(coordinator.phase == expectedPhase)
        let finish = Self.tap(begin.gesture)
        try #require(finish.command == .finish)
        let job = try #require(coordinator.enqueueRecording(sessionID: sessionID))
        return QueuedRecording(
            gesture: finish.gesture,
            sessionID: sessionID,
            job: job
        )
    }

    private static func tap(_ gesture: HotkeyGesture) -> HotkeyGestureStep {
        let press = gesture.receiving(.pressed)
        let release = press.gesture.receiving(.released)
        return HotkeyGestureStep(gesture: release.gesture, command: press.command)
    }

    @Test func cancellationDiscardsQueuedAudioAndAllowsFreshCapture() async {
        let rig = OverlapRig()
        await rig.coordinator.beginDictation()
        let first = rig.coordinator.enqueueRecording()!
        await rig.inserter.entered.wait()
        await rig.coordinator.beginDictation()
        let second = rig.coordinator.enqueueRecording()!
        await rig.coordinator.cancelDictation()
        let freshID = await rig.coordinator.beginDictation()
        #expect(freshID != nil)
        await rig.inserter.proceed.open()
        _ = await first.value
        _ = await second.value
        #expect(rig.coordinator.phase == .recording)
        #expect(await rig.transcriber.calls == 1)
        await rig.coordinator.endDictation(sessionID: freshID)
        #expect(await rig.inserter.texts == ["phrase 1", "phrase 2"])
        #expect(rig.coordinator.phase == .idle)
        #expect(await rig.targets.retainedCount == 0)
    }

    @Test func queueIsBoundedAndChangedTargetRecoversNextTranscript() async throws {
        let rig = OverlapRig()
        await rig.coordinator.beginDictation()
        let first = rig.coordinator.enqueueRecording()!
        await rig.inserter.entered.wait()
        var queued: [Task<DictationSessionCoordinator.SessionTimings?, Never>] = []
        for _ in 0..<3 {
            #expect(await rig.coordinator.beginDictation() != nil)
            let job = try #require(rig.coordinator.enqueueRecording())
            queued.append(job)
        }
        #expect(await rig.coordinator.beginDictation() == nil)
        await rig.targets.invalidate()
        await rig.inserter.proceed.open()
        _ = await first.value
        for task in queued {
            _ = await task.value
        }
        #expect(await rig.inserter.texts == ["phrase 1"])
        #expect(rig.coordinator.recoveryText == "phrase 2\n\nphrase 3\n\nphrase 4")
        #expect(rig.coordinator.phase == .needsRecovery)
        #expect(await rig.targets.retainedCount == 0)
    }
}

private actor GatedTranscriber: Transcribing {
    let entered = Latch()
    let proceed = Latch()
    private let stubbedTranscript: FinalTranscript

    init(stubbedTranscript: FinalTranscript) {
        self.stubbedTranscript = stubbedTranscript
    }

    func transcribeFinal(
        _ utterance: CapturedUtterance,
        sessionID: UUID
    ) async throws -> FinalTranscript {
        await entered.open()
        await proceed.wait()
        return stubbedTranscript
    }

    func cancel(sessionID: UUID) async {}
}

@MainActor
private struct OverlapRig {
    let audio = OverlapAudio()
    let transcriber = NumberedTranscriber()
    let targets = RetainedTargets()
    let inserter = GatedInserter()
    let coordinator: DictationSessionCoordinator

    init() {
        coordinator = DictationSessionCoordinator(audio: audio, transcriber: transcriber,
                                                  targets: targets, inserter: inserter)
    }
}

private actor Latch {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func open() {
        isOpen = true
        for waiter in waiters { waiter.resume() }
        waiters.removeAll()
    }
}

private actor OverlapAudio: AudioCapturing {
    private var active: UUID?
    private(set) var starts = 0
    func start(sessionID: UUID) async throws {
        #expect(active == nil)
        active = sessionID
        starts += 1
    }
    func stop(sessionID: UUID) async throws -> CapturedUtterance {
        guard active == sessionID else { throw AudioCaptureError.notRecording }
        active = nil
        return CapturedUtterance(samples: Array(repeating: 0.1, count: 1600), sampleRate: 16000)
    }
    func cancel(sessionID: UUID) async {
        if active == sessionID { active = nil }
    }
}

private actor NumberedTranscriber: Transcribing {
    private(set) var calls = 0
    func transcribeFinal(_ utterance: CapturedUtterance, sessionID: UUID) async throws -> FinalTranscript {
        calls += 1
        return FinalTranscript(text: "phrase \(calls)")
    }
    func cancel(sessionID: UUID) async {}
}

private actor RetainedTargets: TargetTracking {
    private var retained = Set<UUID>()
    private var valid = true
    var retainedCount: Int { retained.count }
    func captureTarget() async -> TargetToken? {
        let token = TargetToken(kind: .standard)
        retained.insert(token.id)
        return token
    }
    func isStillValid(_ token: TargetToken) async -> Bool { valid && retained.contains(token.id) }
    func releaseTarget(_ token: TargetToken) async { retained.remove(token.id) }
    func invalidate() { valid = false }
}

private actor GatedInserter: TextInserting {
    let entered = Latch()
    let proceed = Latch()
    private(set) var texts: [String] = []
    func insert(_ text: SafeInsertionText, into target: TargetToken, sessionID: UUID) async -> InsertionResult {
        texts.append(text.value)
        if texts.count == 1 {
            await entered.open()
            await proceed.wait()
        }
        return .inserted
    }
}
