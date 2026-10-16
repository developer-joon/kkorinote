import Observation
import SwiftUI

struct Toast: Identifiable {
    let id = UUID()
    let message: String
    var actions: [Action] = []

    struct Action: Identifiable {
        let id = UUID()
        let title: String
        let handler: () -> Void
    }
}

/// 빠른 기록 후 "되돌리기 · 편집" 안내 (FR-ENT-02). 3초 뒤 사라지고 VoiceOver에는 즉시 읽어준다.
@Observable
final class ToastCenter {
    private(set) var current: Toast?
    @ObservationIgnored private var dismissTask: Task<Void, Never>?

    func show(_ toast: Toast, duration: Duration = .seconds(3)) {
        current = toast
        AccessibilityNotification.Announcement(toast.message).post()
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        withAnimation { current = nil }
    }
}

struct ToastOverlay: ViewModifier {
    let center: ToastCenter

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let toast = center.current {
                HStack(spacing: Spacing.m) {
                    Text(toast.message).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(toast.actions) { action in
                        Button(action.title) {
                            center.dismiss()
                            action.handler()
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: minimumTapTarget)
                    }
                }
                .padding(.horizontal, Spacing.l)
                .background(.regularMaterial, in: .rect(cornerRadius: Radius.card))
                .padding(.horizontal, Spacing.l)
                .padding(.bottom, Spacing.xxl * 2)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(toast.id)
            }
        }
        .animation(.default, value: center.current?.id)
    }
}

extension View {
    func toasts(_ center: ToastCenter) -> some View { modifier(ToastOverlay(center: center)) }
}
