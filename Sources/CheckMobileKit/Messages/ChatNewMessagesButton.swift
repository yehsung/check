#if os(iOS)
import SwiftUI

/// 〔1.0.24〕 '새 글 N개 ↓' 떠 있는 알약 — 1:1 대화 · 그룹 대화방이 같이 쓴다(안드로이드 판 13 `ChatNewMessagesButton` 과 같은 글자).
/// 목록 줄이 아니라 목록 위에 겹친다(줄로 넣으면 바닥 판정 · 저절로 불러오기가 흔들린다). 글자 규칙은 `MessagesScrollFollow`.
struct ChatNewMessagesButton: View {
    /// 보이는 알약 높이(누르는 자리는 `MessagesScrollFollow.newMessageButtonMinHeight` 44).
    static let visibleHeight: CGFloat = 36

    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(MessagesScrollFollow.newMessageButtonTitle(count))
                .font(.footnote.weight(.bold))
                .lineLimit(1)
                .fixedSize()
                // 떠 있는 작은 버튼이다 — 가장 큰 글자에서 캡슐이 화면 폭을 채우며 말풍선을 덮었다(AX3 실측).
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(MobileTheme.chatAccent)
                .padding(.horizontal, 14)
                // 〔새 디자인 3단계 · SCREENS §3 새 글 단추〕 보이는 알약 36 · 떠 있는 작은 유리(TOKENS §5 — 말풍선이 뒤로 지나간다).
                .frame(minHeight: Self.visibleHeight)
                // 〔1.0.28 맑은 유리 A〕 iOS 26 은 시스템 유리 캡슐 — iOS 18 은 지금 작은 유리.
                .liquidGlass(in: Capsule()) { FloatingGlassBackground(shape: Capsule()) }
                // 누르는 자리 44pt 이상(보이는 알약 위아래로 4씩 넓힌다).
                .frame(minHeight: CGFloat(MessagesScrollFollow.newMessageButtonMinHeight))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(MessagesScrollFollow.newMessageButtonAccessibility(count)))
        .padding(.bottom, 4)
    }
}
#endif
