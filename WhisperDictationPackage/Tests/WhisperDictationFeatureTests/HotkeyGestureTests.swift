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
        var commands: [HotkeyGesture.Command?] = []
        for event in events {
            let step = gesture.receiving(event)
            gesture = step.gesture
            commands.append(step.command)
        }

        #expect(commands == expectedCommands)
    }
}
