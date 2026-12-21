#if os(iOS)
import CheckCore
import SwiftUI

// 〔답장 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)"〕 1:1 대화 · 그룹 대화방이 같이 쓰는 답장 화면 부품(안 B — 인계 pics-1218 '## 답장').
// - 말풍선 안 윗부분: 라벨(caption bold · 말풍선 글 색) · 원글 한 줄(caption · 글 색 68% · 1줄 …) → 가는 선(1pt · 글 색 22% · 위아래 7) → 답장 글.
//   말풍선 색 · 모서리 19 · 안쪽 8/13/9 · 본문 글꼴은 보통 글 말풍선 그대로 · 폭은 가장 긴 줄(선도 그 폭).
// - 이모티콘 · 사진 답장: 말풍선 바탕이 없으니 같은 머리(라벨 · 원글)를 말풍선 색 작은 판에 얹어 그림 위 4 에 둔다.
// - 원글 부분을 누르면 원글로 올라가 약 1초 밝힌다(원글이 사라졌으면 움직이지 않는다).
// - 쓰기 칸 위 띠: '○○님에게 답장'(footnote 600 · label) / 원글 한 줄(footnote · label2) / ✕(13 600 · label2 · 누름 칸 44×40 · '답장 그만두기').
// 두 모드는 색만 다르다(같은 배치).

/// 말풍선 글 색(안 B — 라벨 · 원글 · 선이 이 색에서 나온다).
enum ChatReplyStyle {
    static func ink(isMine: Bool) -> Color { isMine ? MobileTheme.onChatAccentFill : MobileTheme.label }
    static func fill(isMine: Bool) -> Color { isMine ? MobileTheme.chatAccentFill : MobileTheme.bubbleIn }
    /// 원글 흐림 · 가는 선.
    static let previewOpacity: Double = 0.68
    static let dividerOpacity: Double = 0.22
    /// 가는 선 위아래.
    static let dividerGap: CGFloat = 7
    /// 이모티콘 · 사진 위 원글 판과 그림 사이.
    static let mediaGap: CGFloat = 4
}

/// 말풍선 안 윗부분 — 라벨 · 원글 한 줄. 누르면 원글로(사라진 원글이면 아무것도 안 한다) · 길게 누르면 말풍선 덮개.
struct ChatReplyQuoteHeader: View {
    let reply: ChatReplyTo
    let isMine: Bool
    var onTap: (() -> Void)?
    var onLongPress: (() -> Void)?

    @Environment(ChatPressPresenter.self) private var press: ChatPressPresenter?

    var body: some View {
        let ink = ChatReplyStyle.ink(isMine: isMine)
        VStack(alignment: .leading, spacing: 1) {
            Text(ChatReplyText.label(reply))
                .font(.caption.weight(.bold))
                .foregroundStyle(ink)
                .lineLimit(1)
            Text(ChatReplyText.preview(reply))
                .font(.caption)
                .foregroundStyle(ink.opacity(ChatReplyStyle.previewOpacity))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // 길게 눌러 덮개를 연 손을 떼며 들어온 누름은 올라가기가 아니다.
            guard press?.isPresenting != true, reply.canJump else { return }
            onTap?()
        }
        .chatPressGesture(onLongPress)
    }
}

/// 글 말풍선 안 머리 — 말풍선 안쪽(위 8 · 좌우 13)을 이 부품이 든다(글 칸 `MessagesBubbleText` 는 여백을 두지 않는다 — 여백은 글 칸 엔진 안).
struct ChatReplyBubbleHeader: View {
    let reply: ChatReplyTo
    let isMine: Bool
    var onTap: (() -> Void)?
    var onLongPress: (() -> Void)?

    var body: some View {
        let insets = MessagesBubbleTextLayout.bubbleInsets
        ChatReplyQuoteHeader(reply: reply, isMine: isMine, onTap: onTap, onLongPress: onLongPress)
            .padding(.top, insets.top)
            .padding(.horizontal, insets.horizontal)
    }
}

/// 가는 선 — 말풍선 안쪽 폭(좌우 안쪽 13 뺀 폭) · 위 7. 아래 간격은 답장 글 칸의 위 안쪽(8)이 맡는다.
struct ChatReplyDivider: View {
    let isMine: Bool

    var body: some View {
        Rectangle()
            .fill(ChatReplyStyle.ink(isMine: isMine).opacity(ChatReplyStyle.dividerOpacity))
            .frame(height: 1)
            .padding(.horizontal, MessagesBubbleTextLayout.bubbleInsets.horizontal)
            .padding(.top, ChatReplyStyle.dividerGap)
            .accessibilityHidden(true)
    }
}

/// 안 B 말풍선 안 쌓기 — [머리 · 가는 선 · 답장 글] 셋. 폭은 머리 · 글 가운데 긴 쪽이고 가는 선도 그 폭이다
/// (VStack 은 선이 받은 폭을 다 먹어 말풍선이 화면 끝까지 늘었다 — 선만 재어 놓은 폭으로 세운다).
struct ChatReplyBubbleStack: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let sizes = measure(width: proposal.width, subviews: subviews)
        return CGSize(width: sizes.width, height: sizes.head.height + sizes.line.height + sizes.body.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let sizes = measure(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        subviews[0].place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: sizes.head.height))
        y += sizes.head.height
        subviews[1].place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: sizes.line.height))
        y += sizes.line.height
        subviews[2].place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: sizes.body.height))
    }

    private func measure(width: CGFloat?, subviews: Subviews) -> (width: CGFloat, head: CGSize, line: CGSize, body: CGSize) {
        let head = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let body = subviews[2].sizeThatFits(ProposedViewSize(width: width, height: nil))
        let widest = max(head.width, body.width)
        let line = subviews[1].sizeThatFits(ProposedViewSize(width: widest, height: nil))
        return (widest, head, line, body)
    }
}

/// 이모티콘 · 사진 답장의 원글 판 — 말풍선 색 작은 판(모서리 19 · 안쪽 8/13/9)에 같은 머리. 그림 위 4 에 말풍선 쪽 끝으로 붙는다.
struct ChatReplyMediaQuote: View {
    let reply: ChatReplyTo
    let isMine: Bool
    var onTap: (() -> Void)?
    var onLongPress: (() -> Void)?

    var body: some View {
        let insets = MessagesBubbleTextLayout.bubbleInsets
        ChatReplyQuoteHeader(reply: reply, isMine: isMine, onTap: onTap, onLongPress: onLongPress)
            .padding(.top, insets.top)
            .padding(.horizontal, insets.horizontal)
            .padding(.bottom, insets.bottom)
            .background(
                RoundedRectangle(cornerRadius: MessagesBubbleText.cornerRadius, style: .continuous)
                    .fill(ChatReplyStyle.fill(isMine: isMine))
            )
    }
}

/// 쓰기 칸 바로 위 띠(1:1 · 그룹 같은 모양) — 바탕 · 테두리 없음 · 왼쪽 안쪽 6.
struct ChatReplyStrip: View {
    let reply: ChatReplyTo
    let onCancel: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ChatReplyText.label(reply))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                Text(ChatReplyText.preview(reply))
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MobileTheme.label2)
                    .frame(width: 44, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(ChatReplyText.cancel))
        }
        .padding(.leading, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 원글로 올라가기 부탁 한 번(같은 원글을 두 번 눌러도 다시 간다).
struct ChatReplyJumpRequest: Equatable {
    let serial = UUID()
    let reply: ChatReplyTo
}

extension View {
    /// 원글로 올라온 말풍선 줄을 약 1초 밝힌다(두 모드 같은 배치 — 색만 테마).
    func chatReplyHighlight(_ on: Bool) -> some View {
        background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MobileTheme.chatAccent.opacity(0.16))
                .padding(.horizontal, -6)
                .padding(.vertical, -2)
                .opacity(on ? 1 : 0)
                .allowsHitTesting(false)
        )
        .animation(.easeOut(duration: 0.3), value: on)
    }
}
#endif
