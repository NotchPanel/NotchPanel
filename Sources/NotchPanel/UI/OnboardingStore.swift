import AppKit
import Combine
import Foundation
import SwiftUI

/// Interactive first-launch tour: highlight a control, wait for the user to click it, then coach the action.
@available(macOS 14.2, *)
@MainActor
final class OnboardingStore: ObservableObject {
    static let shared = OnboardingStore()

    enum Phase: Equatable {
        case idle
        case welcome
        case tour(Int)
    }

    /// `pickTab` = spotlight the tab and wait for a click. `tryAction` = module is open; wait for the real action.
    enum Stage: Equatable {
        case pickTab
        case tryAction
    }

    enum ActionKind {
        /// User must change an app volume or mute.
        case adjustVolume
        /// User must copy something so clipboard history gains an item.
        case copyClipboard
        /// User must drop a file into the tray.
        case dropFile
        /// No reliable signal — user taps Got it after looking.
        case acknowledge
    }

    struct Step: Identifiable {
        let module: IslandModule
        let title: String
        /// Shown while the tab is pulsing and waiting for a click.
        let pickPrompt: String
        /// Shown after the tab opens — what to try.
        let actionPrompt: String
        let action: ActionKind
        var id: String { module.rawValue }
    }

    static let steps: [Step] = [
        Step(
            module: .volume,
            title: "Volume",
            pickPrompt: "Per-app mixers live here",
            actionPrompt: "Adjust a slider, or mute an app with the speaker",
            action: .adjustVolume
        ),
        Step(
            module: .clipboard,
            title: "Clipboard",
            pickPrompt: "History of what you copy",
            actionPrompt: "Copy any text or image — it appears here",
            action: .copyClipboard
        ),
        Step(
            module: .files,
            title: "Files",
            pickPrompt: "A tray that stays on this Mac",
            actionPrompt: "Drop a file from Finder into the tray",
            action: .dropFile
        ),
        Step(
            module: .media,
            title: "Media",
            pickPrompt: "Now Playing from the notch",
            actionPrompt: "Control what’s playing without leaving your window",
            action: .acknowledge
        ),
        Step(
            module: .share,
            title: "Share",
            pickPrompt: "Links for Worldwide or Wi‑Fi",
            actionPrompt: "Drop a file to create a shareable link",
            action: .dropFile
        ),
        Step(
            module: .companion,
            title: "Companion",
            pickPrompt: "Volume from your phone",
            actionPrompt: "Scan the QR code to control this Mac remotely",
            action: .acknowledge
        ),
        Step(
            module: .more,
            title: "More",
            pickPrompt: "License, help, and Quit",
            actionPrompt: "Settings and support for NotchPanel",
            action: .acknowledge
        ),
    ]

    /// Action tip strip under the tabs (Tips-style).
    static let tourTipHeight: CGFloat = 48
    /// Quiet callout under the highlighted tab (title + line + dots).
    static let tourCalloutHeight: CGFloat = 58

    private static let completedKey = "didCompleteOnboarding"
    private static let legacyMixerKey = "didShowMixer"

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var stage: Stage = .pickTab
    @Published private(set) var justCompleted = false

    private weak var engine: MixerEngine?
    private var cancellables = Set<AnyCancellable>()
    private var volumeSnapshot: [String: (Float, Bool)] = [:]
    private var clipboardTickBaseline = 0
    private var pasteboardChangeBaseline = 0
    private var filesBaseline = 0
    private var advanceWork: DispatchWorkItem?
    private var pollTimer: Timer?

    var isActive: Bool { phase != .idle }
    var isWelcome: Bool {
        if case .welcome = phase { return true }
        return false
    }
    var isTouring: Bool {
        if case .tour = phase { return true }
        return false
    }

    var tourStepIndex: Int? {
        if case .tour(let index) = phase { return index }
        return nil
    }

    var currentStep: Step? {
        guard let index = tourStepIndex, Self.steps.indices.contains(index) else { return nil }
        return Self.steps[index]
    }

    var highlightedModule: IslandModule? {
        guard isTouring else { return nil }
        return currentStep?.module
    }

    var isPickingTab: Bool { isTouring && stage == .pickTab }
    var isTryingAction: Bool { isTouring && stage == .tryAction }

    private init() {}

    func attach(engine: MixerEngine) {
        self.engine = engine
    }

    func prepareAtLaunch() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: Self.completedKey) {
            phase = .idle
            return
        }
        if defaults.bool(forKey: Self.legacyMixerKey) {
            defaults.set(true, forKey: Self.completedKey)
            phase = .idle
            return
        }
        phase = .idle
    }

    var shouldShowAtLaunch: Bool {
        !UserDefaults.standard.bool(forKey: Self.completedKey)
            && !UserDefaults.standard.bool(forKey: Self.legacyMixerKey)
    }

    func beginWelcome() {
        phase = .welcome
        stage = .pickTab
    }

    func startTour() {
        beginStep(0)
    }

    func replayTour() {
        beginStep(0)
    }

    /// Tab bar calls this when the user clicks a module during the tour.
    @discardableResult
    func handleTabClick(_ module: IslandModule) -> Bool {
        guard isTouring, let step = currentStep else { return false }
        if stage == .pickTab {
            guard module == step.module else { return true } // swallow other tabs
            enterTryAction()
            return false // allow the normal module switch
        }
        // During try-action, keep them on the current step’s module.
        if module != step.module { return true }
        return false
    }

    func acknowledgeAction() {
        guard isTryingAction, currentStep?.action == .acknowledge else { return }
        completeActionAndAdvance()
    }

    func skip() {
        tearDownObservers()
        finish()
    }

    func finish() {
        tearDownObservers()
        advanceWork?.cancel()
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: Self.completedKey)
        defaults.set(true, forKey: Self.legacyMixerKey)
        justCompleted = false
        stage = .pickTab
        phase = .idle
    }

    private func beginStep(_ index: Int) {
        guard Self.steps.indices.contains(index) else {
            finish()
            return
        }
        tearDownObservers()
        justCompleted = false
        stage = .pickTab
        phase = .tour(index)
        // Do not auto-switch modules — the user must click the highlighted tab.
    }

    private func enterTryAction() {
        guard let step = currentStep else { return }
        stage = .tryAction
        justCompleted = false
        switch step.action {
        case .adjustVolume:
            volumeSnapshot = Dictionary(
                uniqueKeysWithValues: (engine?.apps ?? []).map { ($0.id, ($0.volume, $0.isMuted)) }
            )
            watchVolume()
        case .copyClipboard:
            clipboardTickBaseline = ClipboardStore.shared.ingestTick
            pasteboardChangeBaseline = NSPasteboard.general.changeCount
            watchClipboard()
        case .dropFile:
            filesBaseline = FileTrayStore.shared.items.count
            watchFiles()
        case .acknowledge:
            break
        }
    }

    /// Manual escape for steps that wait on an external action (copy / drop).
    func skipAction() {
        guard isTryingAction, !justCompleted else { return }
        guard let action = currentStep?.action else { return }
        switch action {
        case .copyClipboard, .dropFile, .acknowledge, .adjustVolume:
            completeActionAndAdvance()
        }
    }

    private func completeActionAndAdvance() {
        guard isTryingAction, !justCompleted else { return }
        justCompleted = true
        tearDownObservers()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard case .tour(let index) = self.phase else { return }
            let next = index + 1
            if next >= Self.steps.count {
                self.finish()
            } else {
                self.beginStep(next)
            }
        }
        advanceWork?.cancel()
        advanceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: work)
    }

    private func watchVolume() {
        guard let engine else { return }
        engine.$apps
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.checkVolumeProgress()
            }
            .store(in: &cancellables)
    }

    private func checkVolumeProgress() {
        guard isTryingAction, currentStep?.action == .adjustVolume, let engine else { return }
        for app in engine.apps {
            if let prior = volumeSnapshot[app.id] {
                if abs(prior.0 - app.volume) > 0.02 || prior.1 != app.isMuted {
                    completeActionAndAdvance()
                    return
                }
            } else if app.isMuted || app.volume < 0.98 {
                completeActionAndAdvance()
                return
            }
        }
    }

    private func watchClipboard() {
        ClipboardStore.shared.$ingestTick
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] tick in
                guard let self, self.isTryingAction, self.currentStep?.action == .copyClipboard else { return }
                if tick > self.clipboardTickBaseline {
                    self.completeActionAndAdvance()
                }
            }
            .store(in: &cancellables)

        // Fallback: pasteboard changeCount, in case history filters the capture.
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isTryingAction, self.currentStep?.action == .copyClipboard else { return }
                let count = NSPasteboard.general.changeCount
                if count != self.pasteboardChangeBaseline {
                    self.completeActionAndAdvance()
                }
            }
        }
        pollTimer?.tolerance = 0.15
    }

    private func watchFiles() {
        FileTrayStore.shared.$items
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in
                guard let self, self.isTryingAction, self.currentStep?.action == .dropFile else { return }
                if items.count > self.filesBaseline {
                    self.completeActionAndAdvance()
                }
            }
            .store(in: &cancellables)
    }

    private func tearDownObservers() {
        cancellables.removeAll()
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
