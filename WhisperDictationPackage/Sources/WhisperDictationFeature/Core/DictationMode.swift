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
    private var state: State = .idle

    init(mode: DictationMode) {
        self.mode = mode
    }

    mutating func receive(_ event: PushToTalkEvent) -> Command? {
        switch (mode, event) {
        case (.pushToTalk, .pressed):
            return .begin
        case (.pushToTalk, .released):
            return .finish
        case (.tapToToggle, .released):
            return nil
        case (.tapToToggle, .pressed):
            break
        }

        guard state == .idle else {
            reset()
            return .finish
        }
        state = .recording
        return .begin
    }

    mutating func reset() {
        state = .idle
    }
}
