#if os(iOS)
import CheckCore
import SwiftUI

// 〔1.0.25 · F05〕 지금 탭 맨 위 운영자 공지 한 장(안드로이드 판 10 `AppNoticeCard.kt` 와 같은 모양 · 같은 글):
// 확성기 기호 · 제목(2줄) · 본문(4줄) · [링크](서버가 주면 — 브라우저로) · 닫기(X, 누름 영역 44pt).
// 그릴 값은 스토어 판정(`AppNoticeStore.visibleNotice` — 닫은 id · 내 그룹 거르기)만 읽는다. 읽고 닫는 안내라 채운 단추를 쓰지 않는다.
struct AppNoticeCardView: View {
    let card: AppNoticeCard
    let onDismiss: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "megaphone.fill")
                .font(.subheadline)
                .foregroundStyle(MobileTheme.accent)
                .padding(.top, 13)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(card.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(2)
                    Text(card.body)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label2)
                        .lineLimit(AppNoticeRules.bodyLineLimit)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("\(AppNoticeText.accessibilityHeading), \(card.title), \(card.body)"))
                // 링크 단추는 본문 아래에 따로 — 제목 줄에 두면 좁은 폭에서 제목이 먼저 잘린다. 보이스오버가 글과 단추에 따로 닿는다.
                if let link = card.linkURL {
                    AingButton(AppNoticeRules.linkTitle(card), kind: .tinted, size: .sm) {
                        // 채팅 링크와 같은 문으로 한 번 더 본다(두 겹 — 스토어가 이미 걸렀다).
                        _ = MessagesBubbleMarkdown.follow(link) { openURL($0) }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.top, 10)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MobileTheme.label2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(AppNoticeText.dismiss))
        }
        .padding(.leading, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }
}
#endif
