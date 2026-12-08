#if os(iOS)
import CheckCore
import SwiftUI

// MARK: - 〔1.0.25 · A03〕 폰에서 집중 켜고 끄기 — 화면 조각(결재 #d_vkfEbEcxfnMp "지금 하기")
//
// 안드로이드 판 10 WP-17(`MessagesFocusOffRow.kt` · `MessagesFocusModeButton`)과 같은 자리 · 같은 글:
//  ① 지금 탭 오른쪽 위 [집중] — 켜짐이면 채운 '집중 중', 꺼짐이면 옅은 '집중'. 값을 모르면 잠근다(지어내지 않는다) · 왕복 동안 도는 표시.
//  ② 대화 입력줄 위 · 대화 목록 위 '집중을 끄면 보낼 수 있어요 [끄기]'(실패 · 거절이면 그 이유 + [끄기]).
//  ③ 나 → 설정 '안전' 절 맨 위 스위치(`MeSettingsView.focusModeRows`).
// 세울지는 모두 `MessagesStore.canToggleFocusMode` 하나 — 함수 없는 서버면 셋 다 숨고 옛 "맥에서 집중을 끄면…" 한 줄로 돌아간다.
// 켜고 끄는 길은 `set_focus_mode` RPC 하나(profiles PATCH 아님 — `MobileForbiddenCalls`).

/// 지금 탭 오른쪽 위 [집중] 단추.
struct NowFocusModeButton: View {
    let messages: MessagesStore

    var body: some View {
        if messages.canToggleFocusMode {
            let value = messages.myFocusMode
            let on = value == true
            AingButton(on ? MessagesFocusText.buttonOn : MessagesFocusText.buttonOff, systemImage: "moon.fill",
                       kind: on ? .filled : .tinted, size: .sm, isBusy: messages.isSavingFocusMode) {
                Task { await messages.setMyFocusMode(!on) }
            }
            .disabled(value == nil)
            .accessibilityValue(Text(on ? MessagesFocusText.buttonOn : MessagesFocusText.buttonOff))
            .task { messages.focusButtonDidAppear() }
        }
    }
}

/// '집중을 끄면 보낼 수 있어요 [끄기]'(실패 · 거절이면 그 이유 + [끄기]). 글은 두 줄까지 — 입력줄이 자라 마지막 말풍선을 덮지 않게.
struct MessagesFocusOffRow: View {
    let messages: MessagesStore

    var body: some View {
        let failed = messages.focusModeNotice
        HStack(spacing: MobileTheme.space2) {
            Image(systemName: "moon.fill")
                .font(.subheadline)
                .foregroundStyle(failed == nil ? MobileTheme.pending : MobileTheme.danger)
                .accessibilityHidden(true)
            Text(failed ?? MessagesFocusText.offPrompt)
                .font(.footnote)
                .foregroundStyle(failed == nil ? MobileTheme.label : MobileTheme.danger)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, MobileTheme.space2)
            AingButton(MessagesFocusText.offAction, kind: .tinted, size: .sm, isBusy: messages.isSavingFocusMode) {
                Task { await messages.setMyFocusMode(false) }
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 2)
        .background(MobileTheme.pending.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
#endif
