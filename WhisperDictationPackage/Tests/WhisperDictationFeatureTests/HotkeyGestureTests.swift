//
//  HotkeyGestureTests.swift
//  WhisperDictationFeatureTests
//
//  Created by Stephen Parker on 11/12/2026.
//

import Testing
@testable import WhisperDictationFeature

struct HotkeyGestureTests {
    private static let commandSequences: [(DictationMode, [HotkeyGesture.Command?])] = [
        (.pushToTalk, [.begin, .finish, .begin, .finish, .begin, .finish]),
        (.tapToToggle, [.begin, nil, .finish, nil, .begin, nil]),
    ]

    @Test(arguments: commandSequences)
    func threeTapsProduceCommandsForMode(
        mode: DictationMode,
        expectedCommands: [HotkeyGesture.Command?]
    ) {
        var gesture = HotkeyGesture(mode: mode)
        let events: [PushToTalkEvent] = [
            .pressed, .released,
            .pressed, .released,
            .pressed, .released,
        ]
        let commands = events.map { gesture.receive($0) }

        #expect(commands == expectedCommands)
    }

    @Test
    func tapBeginsRecordingAfterReset() throws {
        var gesture = HotkeyGesture(mode: .tapToToggle)
        let expectedCommand = HotkeyGesture.Command.begin
        let firstCommand = gesture.receive(.pressed)
        try #require(firstCommand == expectedCommand)
        _ = gesture.receive(.released)

        gesture.reset()
        let nextCommand = gesture.receive(.pressed)

        #expect(nextCommand == expectedCommand)
    }
}
