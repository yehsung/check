import CheckCore
import SwiftUI

// MARK: - 팝오버 아래 줄의 한 번 묻기(맥 셋째 판 §3 · 둘째 판 h4)
//
// 아이콘 자리는 그대로 두고, 누르면 **그 줄**이 묻는 한 줄로 바뀐다(경고창 없음 · 5초 뒤 되돌아감 — `RummyUpdateConfirmRow` 꼴).
// 로그아웃은 늘, 앱 끄기는 근무 중이거나 판 중일 때만 묻는다. 줄 높이는 아이콘 줄(27pt)과 같아 팝오버가 출렁이지 않는다.

struct FooterConfirmRow: View {
    let state: FooterConfirmState
    /// 이 맥의 근무가 돌고 있다(묻는 글이 '근무가 끝나요'로 바뀐다).
    let isWorking: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let onDiscard: () -> Void

    /// 줄 높이 — 아이콘 단추(27pt)와 같다.
    static let rowHeight: CGFloat = 27

    var body: some View {
        HStack(spacing: 8) {
            Text(message)
                .font(.caption.weight(.semibold))
                .foregroundStyle(state == .failed ? CheckTheme.pending : CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if state == .sending {
                ProgressView().controlSize(.small)
            } else {
                pill(FooterConfirmText.cancel, filled: false, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                switch state {
                case .ask(let kind):
                    pill(kind == .signOut ? FooterConfirmText.signOut : FooterConfirmText.quit, filled: true, action: onConfirm)
                case .failed:
                    pill(FooterConfirmText.discardAndSignOut, filled: true, action: onDiscard)
                case .idle, .sending:
                    EmptyView()
                }
            }
        }
        .frame(height: Self.rowHeight)
    }

    private var message: String {
        switch state {
        case .ask(let kind): return FooterConfirmText.ask(kind, isWorking: isWorking)
        case .sending: return FooterConfirmText.sending
        case .failed: return FooterConfirmText.failed
        case .idle: return ""
        }
    }

    private func pill(_ label: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption2.weight(.bold))
                .foregroundStyle(filled ? Color.white : CheckTheme.primaryText)
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(height: 24)
                // 판 중 업데이트 확인 줄(`RummyUpdateConfirmRow`)과 같은 단추 꼴 — 새 색 없음.
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(filled ? CheckTheme.danger : Color.white.opacity(0.06))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(filled ? Color.clear : CheckTheme.border, lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }
}
