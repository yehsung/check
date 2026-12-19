import CheckCore
import SwiftUI

// MARK: - 답장하기 화면 조각(12-18 · 안 B — 말풍선 안에 원래 글) — 1:1 대화 · 그룹 대화방이 같이 쓴다
//
// 글은 공용 `ChatReplyText`(아이폰과 같은 글). 맥 배치 · 색은 그대로(맥은 파랑 — 내 말풍선 accent 위 흰 글자, 받은 말풍선은 흐린 판).

enum ChatReplyLayout {
    /// 쓰기 칸 위 띠 높이 — 띠가 서면 대화 목록이 이만큼 깎인다(창 높이 예산 그대로).
    static let stripHeight: CGFloat = 34
    static let stripGap: CGFloat = 5
    /// 말풍선 안 원글 부분(라벨 한 줄 + 원글 한 줄 + 가는 선) 높이 — 대화 높이 추정이 더한다.
    static let quoteHeight: CGFloat = 38
    /// 원글로 올라가 밝힌 말풍선의 빛 테두리.
    static let highlightStroke: CGFloat = 2
}

/// 쓰기 칸 바로 위 띠 — '○○님에게 답장' / 원래 글 한 줄 / ✕('답장 그만두기').
struct ChatReplyStrip: View {
    let quote: ChatReplyTo
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: ChatReplyText.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(CheckTheme.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text(ChatReplyText.label(quote))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CheckTheme.accent)
                    .lineLimit(1)
                Text(ChatReplyText.preview(quote))
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 4)
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ChatReplyText.cancel)
            .checkTooltip(ChatReplyText.cancel)
        }
        .padding(.horizontal, 8)
        .frame(height: ChatReplyLayout.stripHeight)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.06)))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ChatReplyText.spoken(quote))
    }
}

/// 말풍선 **안 위쪽** 원글 부분 — 라벨(작게 · 굵게) + 원글 한 줄(흐리게) + 가는 선. 누르면 원래 글로 올라간다(사라진 원글은 안 움직인다).
struct ChatReplyQuote: View {
    let quote: ChatReplyTo
    let isMine: Bool
    var onJump: (() -> Void)? = nil

    private var ink: Color { isMine ? .white : CheckTheme.primaryText }

    var body: some View {
        // 가는 선은 **덧그림**이다 — 따로 세운 선(Rectangle)은 받은 폭을 다 먹어 말풍선을 창 끝까지 넓힌다.
        VStack(alignment: .leading, spacing: 1) {
            Text(ChatReplyText.label(quote))
                .font(.caption2.weight(.bold))
                .foregroundStyle(ink)
                .lineLimit(1)
            Text(ChatReplyText.preview(quote))
                .font(.caption2)
                .foregroundStyle(ink.opacity(0.68))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.bottom, 5)
        .overlay(alignment: .bottom) {
            // 아이폰과 같은 선(1pt · 22%) — 0.5pt 는 반 픽셀에 걸려 거의 안 보였다(12-18 그림 대조).
            Rectangle().fill(ink.opacity(0.22)).frame(height: 1)
        }
        .contentShape(Rectangle())
        .onTapGesture { if canJump { onJump?() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ChatReplyText.spoken(quote))
        .accessibilityAction(named: Text(ChatReplyText.jumpAction)) { if canJump { onJump?() } }
    }

    private var canJump: Bool { onJump != nil && !quote.gone && quote.messageID != nil }
}

/// 이모티콘 · 사진 답장 — 말풍선이 없어 그림 위에 작은 원글 판을 둔다(아이폰과 같은 모양).
struct ChatReplyQuoteCard: View {
    let quote: ChatReplyTo
    let isMine: Bool
    var onJump: (() -> Void)? = nil

    var body: some View {
        ChatReplyQuote(quote: quote, isMine: false, onJump: onJump)
            .padding(.horizontal, 8)
            .padding(.top, 5)
            .padding(.bottom, 1)
            .frame(maxWidth: 200, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.08)))
    }
}

/// 원래 글로 올라가 약 1초 밝힌 말풍선(밝힘은 대화 뷰가 쥔다 — 말풍선은 받은 값만 그린다).
struct ChatReplyHighlight: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(CheckTheme.accent.opacity(on ? 0.22 : 0))
                    .padding(-3)
            )
            .animation(.easeOut(duration: 0.25), value: on)
    }
}
