import CheckCore
import SwiftUI

// 그룹 개편 M4(맥 화면 2) — 그룹 대화방 쪽(그룹 화면 `.chat`). 판정 · 흐름 · 문구는 `WorkTimerStoreGroupChat.swift`, 여기는 그리기만.
//  · 글 목록(오래된 것 위 · 새 것 아래, 바닥에 붙음) — 남의 글은 얼굴 · 이름 · 시각, 내 글은 오른쪽 말풍선. 읽음 표시는 없다(MS-06).
//  · 작성기(200자 · 코드포인트) + [보내기] + 거절 한 줄. 높이는 고정이다 — 그룹 화면의 다른 쪽과 같은 예산(팝오버 700pt 상한).
// ★ 렌더: ImageRenderer 는 NSScrollView 안을 못 그린다 — 미리보기는 바닥에 붙여 잘라 그리고(`clips`) · 통째 미리보기는 다 그린다(`full`).

enum GroupChatLayout {
    /// 작성기 칸 높이(두 줄 자리) · 아래 한 줄(글자 수 · 거절) · 간격.
    static let fieldHeight: CGFloat = 40
    static let footerHeight: CGFloat = 14
    static let composerHeight: CGFloat = fieldHeight + 6 + footerHeight
    /// 글 목록과 작성기 사이 간격.
    static let spacing: CGFloat = 8

    static func listHeight(extraChromeHeight: CGFloat) -> CGFloat {
        max(120, GroupScreenBudget.scrollHeight(extraChromeHeight: extraChromeHeight) - composerHeight - spacing)
    }
}

/// 그룹 고르기 줄의 [대화방] 단추(안 읽은 수 배지). 대화방 문이 닫혀 있으면 부르는 쪽이 세우지 않는다.
struct GroupChatBarButton: View {
    let store: WorkTimerStore

    @State private var hovering = false

    var body: some View {
        let unread = store.selectedGroupChatUnread
        Button {
            store.openGroupChat()
        } label: {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hovering ? CheckTheme.primaryText : CheckTheme.secondaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.14 : 0.06)))
                .overlay(alignment: .topTrailing) {
                    if unread > 0 { GroupCountBadge(count: unread).offset(x: 5, y: -4) }
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .checkTooltip(GroupChatCopy.buttonHelp)
        .accessibilityLabel(unread > 0 ? "\(GroupChatCopy.buttonHelp), 안 읽은 글 \(unread)개" : GroupChatCopy.buttonHelp)
    }
}

/// 대화방 본문(그룹 화면 머리 아래). 글 목록 + 작성기.
struct GroupChatContent: View {
    let store: WorkTimerStore
    var extraChromeHeight: CGFloat = 0
    var clips: Bool = false
    var full: Bool = false

    private static let bottomID = "group-chat-bottom"

    var body: some View {
        let chat = store.groupChat
        VStack(spacing: GroupChatLayout.spacing) {
            list(chat)
            GroupChatComposer(store: store)
        }
    }

    @ViewBuilder
    private func list(_ chat: GroupChatState) -> some View {
        let height = GroupChatLayout.listHeight(extraChromeHeight: extraChromeHeight)
        if full {
            messages(chat).frame(maxWidth: .infinity, alignment: .top)
        } else if clips {
            // 바닥에 붙여 잘라 그린다(앱 갈래의 `.defaultScrollAnchor(.bottom)` 과 같은 그림).
            Color.clear
                .frame(height: height)
                .overlay(alignment: .bottom) { messages(chat).fixedSize(horizontal: false, vertical: true) }
                .clipped()
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 0) {
                        messages(chat)
                        Color.clear.frame(height: 1).id(Self.bottomID)
                    }
                }
                .defaultScrollAnchor(.bottom)
                .frame(height: height)
                .onAppear { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
                .onChange(of: chat.messages.last?.messageId) { _, _ in
                    proxy.scrollTo(Self.bottomID, anchor: .bottom)
                }
            }
        }
    }

    @ViewBuilder
    private func messages(_ chat: GroupChatState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if chat.olderCursor != nil, !chat.messages.isEmpty {
                HStack {
                    Spacer(minLength: 0)
                    GroupSmallButton(title: chat.loadingOlder ? GroupChatCopy.loading : GroupChatCopy.older,
                                     enabled: !chat.loadingOlder) {
                        Task { @MainActor in await store.loadOlderGroupChat() }
                    }
                    Spacer(minLength: 0)
                }
            }
            if chat.messages.isEmpty {
                emptyState(chat)
            } else {
                ForEach(Array(chat.messages.enumerated()), id: \.element.messageId) { index, message in
                    let previous = index > 0 ? chat.messages[index - 1] : nil
                    GroupChatMessageRow(
                        message: message,
                        isMine: store.isMyGroupChatMessage(message),
                        senderName: store.groupChatSenderName(message),
                        showsSender: previous.map { !Self.sameSender($0, message) } ?? true,
                        onReport: Self.reportAction(store: store, chat: chat, message: message)
                    )
                }
            }
            Text(GroupChatCopy.footnote)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText.opacity(0.8))
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func emptyState(_ chat: GroupChatState) -> some View {
        VStack(spacing: 8) {
            if chat.loadFailed {
                Text(GroupChatCopy.failed)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.danger)
                GroupSmallButton(title: GroupChatCopy.retry) {
                    Task { @MainActor in await store.loadGroupChat() }
                }
            } else {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText.opacity(0.7))
                Text(chat.loaded ? GroupChatCopy.empty : GroupChatCopy.loading)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    /// 남의 글 우클릭 [이 글 신고하기 ▸ 사유](SF-06 — 운영자에게만 간다). 입구가 없으면 nil(메뉴를 달지 않는다).
    static func reportAction(store: WorkTimerStore, chat: GroupChatState,
                             message: GroupChatMessage) -> ((ContentReportReason) -> Void)? {
        guard store.offersGroupChatReport(message), let teamID = chat.teamID, let sender = message.from?.userId else { return nil }
        let messageID = message.messageId
        return { reason in
            store.sendGroupReport(.chatMessage(teamID: teamID, messageID: messageID, senderID: sender), reason: reason)
        }
    }

    /// 앞 글과 같은 사람이면 얼굴 · 이름을 다시 그리지 않는다(탈퇴한 사람 글은 언제나 따로).
    static func sameSender(_ lhs: GroupChatMessage, _ rhs: GroupChatMessage) -> Bool {
        guard lhs.fromDeleted != true, rhs.fromDeleted != true,
              let a = lhs.from?.userId, let b = rhs.from?.userId else { return false }
        return a.lowercased() == b.lowercased()
    }
}

/// 글 한 줄.
struct GroupChatMessageRow: View {
    let message: GroupChatMessage
    let isMine: Bool
    let senderName: String
    var showsSender: Bool = true
    /// 우클릭 [이 글 신고하기 ▸ 사유]. nil 이면 메뉴가 없다(내 글 · 가린 글 · 문이 닫힘 · 서버에 함수 없음).
    var onReport: ((ContentReportReason) -> Void)? = nil

    private var clockText: String {
        guard let date = message.createdAt?.date else { return "" }
        return MessageThreadBuilder.clockText(date)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            if isMine {
                Spacer(minLength: 46)
                time
                bubble
            } else {
                VStack {
                    if showsSender {
                        CheckAvatarView(name: senderName, userID: message.from?.userId,
                                        avatarURL: message.from?.avatarUrl.flatMap(URL.init(string:)), size: 22,
                                        characterHint: message.from?.character)
                    } else {
                        Color.clear.frame(width: 22, height: 1)
                    }
                }
                .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    if showsSender {
                        Text(senderName)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(message.fromDeleted == true ? CheckTheme.secondaryText.opacity(0.7) : CheckTheme.secondaryText)
                            .lineLimit(1)
                    }
                    bubble
                }
                time
                Spacer(minLength: 30)
            }
        }
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
        .modifier(GroupReportContextMenu(title: GroupReportCopy.chatAction, onPick: onReport))
    }

    private var time: some View {
        Text(clockText)
            .font(.system(size: 9).monospacedDigit())
            .foregroundStyle(CheckTheme.secondaryText.opacity(0.8))
            .fixedSize()
    }

    @ViewBuilder
    private var bubble: some View {
        Group {
            if message.hidden == true {
                Text(GroupChatCopy.hidden)
                    .italic()
                    .foregroundStyle(CheckTheme.secondaryText)
            } else if message.photo != nil {
                VStack(alignment: .leading, spacing: 3) {
                    Label(GroupChatCopy.photo, systemImage: "photo")
                        .foregroundStyle(CheckTheme.secondaryText)
                    if let body = message.body, !body.isEmpty {
                        Text(body).foregroundStyle(isMine ? Color.white : CheckTheme.primaryText)
                    }
                }
            } else {
                Text(message.body ?? "")
                    .foregroundStyle(isMine ? Color.white : CheckTheme.primaryText)
            }
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isMine ? CheckTheme.accent.opacity(0.85) : Color.white.opacity(0.08))
        )
    }
}

/// 작성기 — 글자 칸 + [보내기] + 아래 한 줄(거절 문구가 있으면 그것, 없으면 글자 수).
struct GroupChatComposer: View {
    let store: WorkTimerStore
    @Environment(\.groupPlainFieldPreview) private var plainPreview

    var body: some View {
        let chat = store.groupChat
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                field(chat)
                Button {
                    FeedbackReplySend.commitThenSend(slot: .authForm) {
                        Task { @MainActor in await store.sendGroupChatDraft() }
                    }
                } label: {
                    Text(chat.sending ? "…" : GroupChatCopy.send)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(CheckTheme.accent.opacity(store.canSendGroupChat ? 0.9 : 0.35)))
                }
                .buttonStyle(.plain)
                .disabled(!store.canSendGroupChat)
            }
            .frame(height: GroupChatLayout.fieldHeight)
            HStack(spacing: 6) {
                if let notice = chat.notice {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(notice)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                } else if store.selectedGroupChatMuted {
                    Image(systemName: "bell.slash.fill")
                        .font(.system(size: 9, weight: .semibold))
                    Text(GroupChatCopy.mutedNote)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                let length = GroupChatRules.length(GroupChatRules.trimmed(chat.draft))
                Text("\(length)/\(GroupChatRules.maxLength)")
                    .monospacedDigit()
                    .foregroundStyle(length > GroupChatRules.maxLength ? CheckTheme.danger : CheckTheme.secondaryText)
            }
            .font(.caption2)
            .foregroundStyle(chat.notice != nil ? CheckTheme.danger : CheckTheme.secondaryText)
            .frame(height: GroupChatLayout.footerHeight)
        }
        .frame(height: GroupChatLayout.composerHeight)
    }

    @ViewBuilder
    private func field(_ chat: GroupChatState) -> some View {
        if plainPreview {
            Text(chat.draft.isEmpty ? GroupChatCopy.placeholder : chat.draft)
                .font(.caption)
                .foregroundStyle(chat.draft.isEmpty ? CheckTheme.secondaryText : CheckTheme.primaryText)
                .lineLimit(2)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
        } else {
            TextField(GroupChatCopy.placeholder,
                      text: Binding(get: { chat.draft }, set: { chat.draft = $0; chat.notice = nil }),
                      axis: .vertical)
                .textFieldStyle(.plain)
                .font(.caption)
                .foregroundStyle(CheckTheme.primaryText)
                .tint(CheckTheme.accent)
                .lineLimit(1...2)
                .disabled(chat.sending)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
                .background(FeedbackReplyWindowAnchor(slot: .authForm).frame(width: 0, height: 0))
                // Return = 보내기(한 줄 글이 대부분 — 줄바꿈은 ⌥Return).
                .onSubmit {
                    FeedbackReplySend.commitThenSend(slot: .authForm) {
                        Task { @MainActor in await store.sendGroupChatDraft() }
                    }
                }
                .accessibilityLabel(GroupChatCopy.placeholder)
        }
    }
}
