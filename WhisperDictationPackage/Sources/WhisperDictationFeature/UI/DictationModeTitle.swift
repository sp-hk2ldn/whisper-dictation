//
//  DictationModeTitle.swift
//  WhisperDictationFeature
//
//  Created by Stephen Parker on 11/12/2026.
//

extension DictationMode {
    public var title: String {
        switch self {
        case .pushToTalk: "Push to talk"
        case .tapToToggle: "Tap to toggle"
        }
    }
}
