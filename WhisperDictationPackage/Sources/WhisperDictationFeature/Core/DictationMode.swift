//
//  DictationMode.swift
//  WhisperDictationFeature
//
//  Created by Stephen Parker on 11/12/2026.
//

public enum DictationMode: String, CaseIterable, Identifiable, Sendable {
    case pushToTalk
    case tapToToggle

    public var id: Self { self }

    public var title: String {
        switch self {
        case .pushToTalk: "Push to talk"
        case .tapToToggle: "Tap to toggle"
        }
    }
}

struct HotkeyGesture {
    enum Command: Equatable {
        case begin
        case finish
    }

    private enum State {
        case idle
        case recording
    }

    private let mode: DictationMode
    private let state: State

    init(mode: DictationMode) {
        self.init(mode: mode, state: .idle)
    }

    private init(mode: DictationMode, state: State) {
        self.mode = mode
        self.state = state
    }

    func receiving(_ event: PushToTalkEvent) -> HotkeyGestureStep {
        switch (mode, event) {
        case (.pushToTalk, .pressed):
            return HotkeyGestureStep(gesture: self, command: .begin)
        case (.pushToTalk, .released):
            return HotkeyGestureStep(gesture: self, command: .finish)
        case (.tapToToggle, .released):
            return HotkeyGestureStep(gesture: self, command: nil)
        case (.tapToToggle, .pressed):
            break
        }

        guard state == .idle else {
            let gesture = HotkeyGesture(mode: mode)
            return HotkeyGestureStep(gesture: gesture, command: .finish)
        }
        let gesture = HotkeyGesture(mode: mode, state: .recording)
        return HotkeyGestureStep(gesture: gesture, command: .begin)
    }
}

struct HotkeyGestureStep {
    let gesture: HotkeyGesture
    let command: HotkeyGesture.Command?
}
