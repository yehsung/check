#if os(iOS)
import SwiftUI

/// 〔1.0.24〕 '새 글 N개 ↓' 떠 있는 알약 — 1:1 대화 · 그룹 대화방이 같이 쓴다(안드로이드 판 13 `ChatNewMessagesButton` 과 같은 글자).
/// 목록 줄이 아니라 목록 위에 겹친다(줄로 넣으면 바닥 판정 · 저절로 불러오기가 흔들린다). 글자 규칙은 `MessagesScrollFollow`.
struct ChatNewMessagesButton: View {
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
                .foregroundStyle(MobileTheme.accent)
                .padding(.horizontal, 16)
                // 누르는 자리 44pt 이상(예전 세로 여백 8 로는 31.7pt).
                .frame(minHeight: CGFloat(MessagesScrollFollow.newMessageButtonMinHeight))
                // 유리 알약 — 채운 파랑은 이 화면의 보내기 하나뿐이다. 파랑 말풍선 위에 떠도 테두리·그림자로 경계가 보인다.
                .background(GlassBackground(shape: Capsule()))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(MessagesScrollFollow.newMessageButtonAccessibility(count)))
        .padding(.bottom, 8)
    }
}
#endif
