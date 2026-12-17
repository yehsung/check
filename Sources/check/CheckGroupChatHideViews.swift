import CheckCore
import SwiftUI

// 〔A46 · 맥 0.4.6〕 그룹 대화방 글 가리기 화면 조각 — 줄 우클릭 메뉴 · 확인 카드. 흐름은 `WorkTimerStoreGroupChatHide.swift`.

/// 글 줄 우클릭 메뉴(사진 · 이모티콘 · 가린 자리표 · 말풍선 여백 — 글 말풍선 안은 `ChatBubbleTextView.bubbleMenu` 가 같은 차례로 받는다).
/// 차례: [반응 달기] · [이 글 신고하기 ▸ 사유] · [가리기] · (가린 자리표) [다시 보이기]. 다 없으면 메뉴를 달지 않는다(지금 그림 그대로).
struct GroupChatRowContextMenu: ViewModifier {
    static let hideSymbol = "eye.slash"
    static let unhideSymbol = "eye"
    static let reactSymbol = "face.smiling"

    /// 답장하기(12-18) — 메뉴 **맨 위** [답장].
    var onReply: (() -> Void)? = nil
    var onReact: (() -> Void)? = nil
    let onReport: ((ContentReportReason) -> Void)?
    let onHide: (() -> Void)?
    let onUnhide: (() -> Void)?

    func body(content: Content) -> some View {
        if onReply == nil, onReact == nil, onReport == nil, onHide == nil, onUnhide == nil {
            content
        } else {
            content.contextMenu {
                if let onReply {
                    Button(ChatReplyText.action, systemImage: ChatReplyText.symbol, action: onReply)
                }
                if let onReact {
                    Button(ChatReactionText.react, systemImage: Self.reactSymbol, action: onReact)
                }
                if let onReport {
                    Menu(GroupReportCopy.chatAction) {
                        ForEach(ContentReportReason.allCases) { reason in
                            Button(reason.label) { onReport(reason) }
                        }
                    }
                }
                if let onHide {
                    Button(GroupChatHideCopy.hideAction, systemImage: Self.hideSymbol, action: onHide)
                }
                if let onUnhide {
                    Button(GroupChatHideCopy.unhideAction, systemImage: Self.unhideSymbol, action: onUnhide)
                }
            }
        }
    }
}

/// [가리기] · [다시 보이기] 확인 카드 — 글 목록 가운데(새 창 · NSAlert 아님 — 언덕 1:1 기권 확인과 같은 창 안 카드).
/// 글자는 세 기기 같다(아이폰 1.0.24 인계 2절). 가리기는 빨간 단추, 다시 보이기는 강조색 단추. ⎋ 는 [취소].
struct GroupChatHideConfirmCard: View {
    let confirm: GroupChatHideConfirm
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            // 흐린 막 — 뒤 목록을 누르지 못하게 받는다(누르면 [취소]와 같다).
            Color.black.opacity(0.32)
                .clipShape(RoundedRectangle(cornerRadius: MessagePanelLayout.corner, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(confirm.title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(confirm.body)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    GroupSmallButton(title: GroupChatHideCopy.cancel, action: onCancel)
                        .keyboardShortcut(.cancelAction)
                    GroupSmallButton(title: confirm.confirmTitle, danger: confirm.hiding, prominent: !confirm.hiding, action: onConfirm)
                }
                .padding(.top, 2)
            }
            .padding(14)
            .frame(maxWidth: 272, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(CheckTheme.background)
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
            )
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}
