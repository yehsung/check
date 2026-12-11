#if os(iOS)
import SwiftUI

/// 〔1.0.24 · A05〕 종을 누른 뒤의 한 줄(2.5초 뒤 걷힌다 · 보이스오버가 읽는다). 실패는 빨간 글.
struct MessageMuteNoticeLine: View {
    let notice: MessageMuteStore.Notice

    var body: some View {
        Text(notice.text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(notice.isError ? Color(red: 1.0, green: 0.45, blue: 0.46) : Color.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(Color.black.opacity(0.78)))
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .transition(.opacity)
            .onAppear { AccessibilityNotification.Announcement(notice.text).post() }
            .onChange(of: notice.serial) { _, _ in AccessibilityNotification.Announcement(notice.text).post() }
    }
}
#endif
