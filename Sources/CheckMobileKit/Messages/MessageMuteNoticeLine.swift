#if os(iOS)
import SwiftUI

/// 〔1.0.24 · A05〕 종을 누른 뒤의 한 줄(2.5초 뒤 걷힌다 · 보이스오버가 읽는다). 실패는 빨간 글.
struct MessageMuteNoticeLine: View {
    let notice: MessageMuteStore.Notice

    var body: some View {
        // 〔새 디자인 §10 · C21〕 검은 알약 → 공용 토스트(떠 있는 작은 유리). 실패는 빨간 글 대신 빨간 기호(글은 label).
        // 자리는 대화방 위 그대로 — 아래는 쓰기 칸 · '새 글' 단추 자리다.
        AingToast(notice.text, systemImage: notice.isError ? "exclamationmark.circle.fill" : nil, symbolTint: MobileTheme.danger)
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, 8)
            .transition(.opacity)
            .onAppear { AccessibilityNotification.Announcement(notice.text).post() }
            .onChange(of: notice.serial) { _, _ in AccessibilityNotification.Announcement(notice.text).post() }
    }
}
#endif
