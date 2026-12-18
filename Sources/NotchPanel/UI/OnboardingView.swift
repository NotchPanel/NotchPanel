import AppKit
import SwiftUI

/// First-launch welcome — Apple-style “hello.” then a short NotchPanel invite.
@available(macOS 14.2, *)
struct OnboardingWelcomeView: View {
    @ObservedObject private var onboarding = OnboardingStore.shared
    @State private var reveal = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)

            VStack(spacing: 12) {
                helloMark
                    .opacity(reveal ? 1 : 0)
                    .offset(y: reveal ? 0 : 10)
                    .scaleEffect(reveal ? 1 : 0.94)

                VStack(spacing: 5) {
                    Text("Welcome to NotchPanel")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("A quick tour of volume, clipboard, share, and more, right from the notch.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 32)
                .opacity(reveal ? 1 : 0)
                .offset(y: reveal ? 0 : 6)
            }

            Spacer(minLength: 18)

            VStack(spacing: 10) {
                Button {
                    onboarding.startTour()
                } label: {
                    Text("Continue")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(Capsule(style: .continuous).fill(Color.accentColor))
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)

                Button {
                    onboarding.skip()
                } label: {
                    Text("Skip for now")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 48)
            .padding(.bottom, 24)
            .opacity(reveal ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.easeOut(duration: 0.55)) {
                reveal = true
            }
        }
    }

    private var helloMark: some View {
        HelloScriptMark()
    }
}

/// Tips-style instruction strip under the tab bar.
@available(macOS 14.2, *)
struct OnboardingTourTip: View {
    @ObservedObject private var onboarding = OnboardingStore.shared

    var body: some View {
        // Pick-tab uses OnboardingTabCallout only (Skip lives there).
        if onboarding.isPickingTab {
            EmptyView()
        } else if let step = onboarding.currentStep, let index = onboarding.tourStepIndex {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline(for: step, index: index))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(subline(for: step))
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 10) {
                    skipButton

                    if onboarding.isTryingAction, !onboarding.justCompleted {
                        let label: String = {
                            if step.action == .acknowledge {
                                return index + 1 >= OnboardingStore.steps.count ? "Done" : "Continue"
                            }
                            return "Continue"
                        }()
                        Button {
                            if step.action == .acknowledge {
                                onboarding.acknowledgeAction()
                            } else {
                                onboarding.skipAction()
                            }
                        } label: {
                            Text(label)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .frame(height: 26)
                                .background(Capsule(style: .continuous).fill(Color.accentColor.opacity(0.92)))
                                .contentShape(Capsule(style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help(step.action == .acknowledge ? "Continue the tour" : "Continue if the action didn’t register")
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                    )
            }
            .padding(.horizontal, NotchMetrics.contentInset)
            .padding(.top, 4)
            .padding(.bottom, 2)
            .animation(.easeOut(duration: 0.22), value: onboarding.justCompleted)
            .animation(.easeOut(duration: 0.22), value: onboarding.stage)
        }
    }

    private var skipButton: some View {
        Button("Skip") { onboarding.skip() }
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .regular))
            .foregroundStyle(.tertiary)
    }

    private func headline(for step: OnboardingStore.Step, index: Int) -> String {
        if onboarding.justCompleted {
            if index + 1 >= OnboardingStore.steps.count { return "You’re all set" }
            return step.title
        }
        return step.title
    }

    private func subline(for step: OnboardingStore.Step) -> String {
        if onboarding.justCompleted {
            if (onboarding.tourStepIndex ?? 0) + 1 >= OnboardingStore.steps.count {
                return "NotchPanel is ready whenever you need it"
            }
            return "Next…"
        }
        return step.actionPrompt
    }
}

/// Quiet Tips-style callout under the highlighted tab — title + one line, no hand or bounce.
@available(macOS 14.2, *)
struct OnboardingTabCallout: View {
    @ObservedObject private var onboarding = OnboardingStore.shared

    var body: some View {
        if onboarding.isPickingTab, let step = onboarding.currentStep {
            HStack(spacing: 4) {
                ForEach(IslandModule.allCases) { module in
                    Group {
                        if module == step.module {
                            VStack(spacing: 3) {
                                // Hairline caret — static, not animated.
                                Image(systemName: "arrowtriangle.up.fill")
                                    .font(.system(size: 6, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(0.35))

                                VStack(spacing: 2) {
                                    Text(module.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(step.pickPrompt)
                                        .font(.system(size: 10, weight: .regular))
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .frame(minWidth: 120)
                                .background {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(.ultraThinMaterial)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
                                        )
                                }
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: 1)
                        }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Button("Skip") { onboarding.skip() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .padding(.trailing, 2)
                    .padding(.top, 10)
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 4) {
                    ForEach(0..<OnboardingStore.steps.count, id: \.self) { i in
                        Circle()
                            .fill(Color.white.opacity(i == (onboarding.tourStepIndex ?? 0) ? 0.5 : 0.16))
                            .frame(width: 4, height: 4)
                    }
                }
                .padding(.trailing, 2)
                .padding(.bottom, 2)
            }
            .padding(.horizontal, NotchMetrics.contentInset)
            .padding(.top, 2)
            .padding(.bottom, 6)
            .transition(.opacity)
        }
    }
}

/// Soft dim over module content while waiting for a tab tap.
@available(macOS 14.2, *)
struct OnboardingPickOverlay: View {
    @ObservedObject private var onboarding = OnboardingStore.shared

    var body: some View {
        if onboarding.isPickingTab {
            Color.black.opacity(0.38)
                .allowsHitTesting(true)
                .transition(.opacity)
        }
    }
}

/// Steady focus ring for the tour’s target tab — no bounce or scale pulse.
@available(macOS 14.2, *)
struct OnboardingTabPulse: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content
            .overlay {
                if active {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
                }
            }
    }
}
