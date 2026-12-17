import AppKit
import CheckCore
import SwiftUI

// 그룹 개편 M4(맥 화면 2) — 그룹 대화방 쪽(그룹 화면 `.chat`). 판정 · 흐름 · 문구는 `WorkTimerStoreGroupChat.swift`, 여기는 그리기만.
//  · 글 목록(오래된 것 위 · 새 것 아래, 바닥에 붙음) — 남의 글은 얼굴 · 이름 · 시각, 내 글은 오른쪽 말풍선. 읽음 표시는 없다(MS-06).
//  · 작성기(200자 · 코드포인트) + [사진] + [보내기] + 거절 한 줄. 높이는 고정이다 — 그룹 화면의 다른 쪽과 같은 예산(팝오버 700pt 상한).
//  · 사진(MS-02): 1:1 메시지 사진의 조각을 그대로 쓴다 — 말풍선 크기(`MessagePhotoLayout`) · 그림 조각(`MessagePhotoSurface`) ·
//    [사진] 단추 · 열기 창(`MessagePhotoPanels`) · 미리 보기 · 크게 보기 · 준비 중 덮개(글 목록 자리를 덮는다 — 패널 높이는 그대로).
//    작성 칸은 1:1 과 같은 `CheckTextEditor`(⌘V 로 그림을 붙이면 사진 · ↩ 보내기 · ⇧↩ 줄바꿈 · 한글 조합 확정 문 하나)다.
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
        let callsMe = store.selectedGroupChatCallsMe
        Button {
            store.openGroupChat()
        } label: {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hovering ? CheckTheme.primaryText : CheckTheme.secondaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.14 : 0.06)))
                .overlay(alignment: .topTrailing) {
                    if unread > 0 {
                        HStack(spacing: 1) {
                            if callsMe { GroupChatCallsMeMark() }
                            GroupCountBadge(count: unread)
                        }
                        .offset(x: 5, y: -4)
                    }
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .checkTooltip(GroupChatCopy.buttonHelp)
        .accessibilityLabel((unread > 0 ? "\(GroupChatCopy.buttonHelp), 안 읽은 글 \(unread)개" : GroupChatCopy.buttonHelp)
                            + (callsMe ? GroupChatMentionText.listTail : ""))
    }
}

/// 대화방 본문(그룹 화면 머리 아래). 글 목록 + 작성기.
struct GroupChatContent: View {
    let store: WorkTimerStore
    var extraChromeHeight: CGFloat = 0
    var clips: Bool = false
    var full: Bool = false

    private static let bottomID = "group-chat-bottom"
    private static let scrollSpace = "group-chat-scroll"

    /// 위로 올리면 지난 글을 저절로 받는 판정(2026-12-05 #d_omR2QnNVqnc0 — 1:1 과 같은 `ChatOlderAutoLoad`).
    @State private var olderAuto = ChatOlderAutoLoad()
    /// 글 목록 내용 · 틀의 높이(다 들어가 올릴 수 없는가 — 보통 더미라 실측이 곧 참값이다).
    @State private var contentHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0
    /// 내용 바닥의 y(스크롤 좌표계) — 틀 높이만 바뀐 측정에서도 따라가기 판정을 다시 돌린다.
    @State private var contentMaxY: CGFloat = 0
    /// 바닥 따라가기 / '새 글 N개 ↓'(0.4.5 — 대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게").
    /// 1:1 과 같은 규칙 한 곳(`MessageScrollFollow`). 예전에는 새 글마다 조건 없이 맨 밑으로 갔다.
    @State private var follow = MessageScrollFollow()
    /// 이 방에서 본 가장 큰 글 번호 · 그 방(그룹). 차단으로 맨 아래 글이 걸러지거나 되살아나도 새 글로 세지 않는다(안드로이드 판 13 규칙).
    @State private var seenMaxID: Int64?
    @State private var seenTeamID: String?
    /// 글 목록의 AppKit 스크롤 뷰(맨 밑 보내기 · 지난 글 붙인 뒤 자리 맞추기 — `GroupChatScrollHandle` 머리 주석).
    @State private var scroller = GroupChatScrollHandle()
    /// 답장하기(12-18) — 원글로 올라갈 글 · 약 1초 밝힌 글.
    @State private var replyJumpID: Int64?
    @State private var replyHighlightID: Int64?

    /// 쓰기 칸 위 띠가 선 만큼 목록을 깎는다(창 높이 예산 그대로).
    private var replyStripExtra: CGFloat {
        store.shownGroupChatReply == nil ? 0 : ChatReplyLayout.stripHeight + ChatReplyLayout.stripGap
    }

    /// 원글이 **불러온 목록 안**에 있으면 그리로 올라가 약 1초 밝힌다. 없으면 움직이지 않는다(더 불러오지 않음 · 계약 §2).
    private func requestReplyJump(_ raw: String, in chat: GroupChatState) {
        guard let id = Int64(raw), chat.messages.contains(where: { $0.messageId == id }) else { return }
        replyJumpID = id
        replyHighlightID = id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(ChatReplyRules.highlightSeconds))
            if replyHighlightID == id { replyHighlightID = nil }
        }
    }
    /// 렌더 시험 · 미리 보기 환경 — 글 말풍선을 SwiftUI `Text` 로 그린다(`GroupChatMessageRow.rendersPlainText`).
    @Environment(\.groupPlainFieldPreview) private var plainPreview
    /// 따라가기 상태가 바뀔 때마다 알린다(시험 전용 관찰 문 — 앱은 nil · 1:1 `MessageConversationView.onFollowChange` 와 같다).
    var onFollowChange: ((MessageScrollFollow) -> Void)? = nil

    var body: some View {
        let chat = store.groupChat
        VStack(spacing: GroupChatLayout.spacing) {
            list(chat)
                // 대화 글자 크기(0.4.5 ⌘+ · ⌘−) — 글 말풍선 · 사진 설명이 이 값으로 그린다. 목록 높이는 고정 예산이라 보이는 글 수만 바뀐다.
                .environment(\.chatTextSize, store.chatTextSize.pointSize)
                .overlay(alignment: .top) { ChatTextSizeNoticeView(notice: store.chatTextSizeNotice) }
            // 답장하기(12-18) — 쓰기 칸 **바로 위** 띠(이 방일 때만).
            if let reply = store.shownGroupChatReply {
                ChatReplyStrip(quote: reply.quote, onCancel: { store.cancelGroupChatReply() })
                    .padding(.bottom, ChatReplyLayout.stripGap - GroupChatLayout.spacing)
            }
            GroupChatComposer(store: store)
        }
    }

    @ViewBuilder
    private func list(_ chat: GroupChatState) -> some View {
        let height = GroupChatLayout.listHeight(extraChromeHeight: extraChromeHeight + replyStripExtra)
        let photoOverlayShown = store.groupChatPhotoOverlayShown
        let stickerGridShown = store.groupChatStickerGridShown
        let overlayShown = photoOverlayShown || stickerGridShown
        listBody(chat, height: height, overlayShown: overlayShown)
            // 덮개가 글 목록 자리를 쓰는 동안 밑의 글은 보이스오버에서 내려가고 그림에서도 가린다(덮개의 둥근 모서리 틈으로
            // 밑의 사진이 비치지 않게). 목록은 내리지 않는다 — 덮개를 닫으면 보던 자리 그대로다.
            .opacity(overlayShown ? 0 : 1)
            .accessibilityHidden(overlayShown)
            .overlay {
                if photoOverlayShown {
                    GroupChatPhotoOverlay(store: store, availableHeight: height)
                        .background(MessagePhotoOverlayBackground())
                } else if stickerGridShown {
                    // 아잉이 이모티콘 여섯 칸(12-01) — 1:1 과 같은 그리드 · 같은 판정(칸도 단추와 같은 '보낼 수 있는가'를 본다).
                    AingStickerGridView(
                        availableHeight: height,
                        canSend: store.canSendGroupChatStickerNow,
                        onPick: { store.pickGroupChatSticker($0) },
                        onClose: { store.groupChat.stickerGridOpen = false }
                    )
                    .background(
                        RoundedRectangle(cornerRadius: MessagePanelLayout.corner, style: .continuous)
                            .fill(CheckTheme.background)
                    )
                }
            }
            // 반응 고르개(맥 0.4.6) — 글 목록 아래쪽 여섯 칸. 바깥을 누르거나 ⎋ 면 닫힌다.
            .overlay {
                if let picked = store.groupChatReactionPickerMessage, !overlayShown {
                    ChatReactionPicker(mine: ChatReactionRules.mine(store.groupChatReactionChips(picked)),
                                       onPick: { store.pickGroupChatReaction($0) },
                                       onClose: { store.closeGroupChatReactionPicker() })
                }
            }
            // 누른 사람 카드(그룹만).
            .overlay {
                if let sheet = chat.reactionPeople, !overlayShown {
                    GroupChatReactionPeopleCard(sheet: sheet,
                                                onRetry: { store.retryGroupChatReactionPeople() },
                                                onClose: { store.closeGroupChatReactionPeople() })
                }
            }
            // [가리기] · [다시 보이기] 확인 카드(A46 맥 0.4.6) — 글 목록 가운데. 흐린 막이 뒤 목록을 누르지 못하게 받는다.
            .overlay {
                if let confirm = chat.hideConfirm, !overlayShown {
                    GroupChatHideConfirmCard(confirm: confirm,
                                             onConfirm: { store.confirmGroupChatHide() },
                                             onCancel: { store.cancelGroupChatHide() })
                }
            }
            // '@' 고르기 목록(0.4.5) — 입력줄 바로 위. 사진 미리 보기 · 이모티콘 칸이 떠 있으면 서지 않는다(`groupChatMentionPickerShown`).
            .overlay(alignment: .bottom) {
                if store.groupChatMentionPickerShown {
                    GroupChatMentionPicker(store: store)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 2)
                }
            }
    }

    @ViewBuilder
    private func listBody(_ chat: GroupChatState, height: CGFloat, overlayShown: Bool) -> some View {
        if full && overlayShown {
            // 통째 미리보기도 덮개는 앱과 같은 높이에 선다(글 길이만큼 늘이면 덮개 그림이 앱과 달라진다).
            Color.clear.frame(height: height)
        } else if full {
            messages(chat).frame(maxWidth: .infinity, alignment: .top)
        } else if clips {
            // 바닥에 붙여 잘라 그린다(앱 갈래의 `.defaultScrollAnchor(.bottom)` 과 같은 그림).
            Color.clear
                .frame(height: height)
                .overlay(alignment: .bottom) { messages(chat).fixedSize(horizontal: false, vertical: true) }
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 0) {
                    messages(chat)
                    Color.clear.frame(height: 1).id(Self.bottomID)
                        .background(GroupChatScrollProbe(
                            handle: scroller,
                            pinned: follow.isNearBottom,
                            olderSerial: chat.olderAnchor?.serial
                        ))
                }
                // 글이 틀보다 짧아도 **아래에 붙인다**(메신저의 기본 감각 · 스냅샷 `clips` 갈래와 같은 그림). 예전엔 `.defaultScrollAnchor(.bottom)` 몫.
                .frame(minHeight: viewportHeight, alignment: .bottom)
                // 내용의 틀을 스크롤 좌표계로 잰다 — minY 가 곧 −스크롤 위치(맨 위에 닿았나), 높이는 다 들어가는가.
                .onGeometryChange(for: CGRect.self) { proxy in
                    proxy.frame(in: .named(Self.scrollSpace))
                } action: { frame in
                    contentHeight = frame.height
                    contentMaxY = frame.maxY
                    follow.measured(contentHeight: frame.height, viewportHeight: viewportHeight, contentMaxY: frame.maxY)
                    // 위로 올려 맨 위에 닿았다 → 지난 글 한 쪽(실패도 — 다시 올린 것이 곧 다시 시도다).
                    if olderAuto.scrolled(distanceFromTop: -frame.minY, canLoad: canLoadOlder(chat, afterFailure: true)) {
                        loadOlder()
                    }
                }
            }
            .coordinateSpace(.named(Self.scrollSpace))
            .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { height in
                viewportHeight = height
                follow.measured(contentHeight: contentHeight, viewportHeight: height, contentMaxY: contentMaxY)
            }
            // ★ `.defaultScrollAnchor(.bottom)` · `ScrollViewReader.scrollTo` 를 쓰지 않는다(0.4.5 — `GroupChatScrollHandle` 머리 주석).
            .frame(height: height)
            // 위로 올려 읽는 중에 남의 글이 오면 끌어내리지 않고 이 단추만(1:1 과 같은 자리 · 목록 틀 바닥 위 6pt).
            // 사진 · 이모티콘 덮개가 뜨면 목록이 통째로 투명 · 보이스오버 밖이라 단추도 같이 숨는다(위 `list`).
            .overlay(alignment: .bottom) {
                if follow.showsNewMessageButton {
                    MessageNewMessageJumpButton(count: follow.unseenCount) {
                        follow.jumpedToBottom()
                        scroller.scrollToBottom(animated: true)
                    }
                    .padding(.bottom, 6)
                }
            }
            // 처음 열 때 맨 밑에서(팝업을 닫았다 다시 여는 것도 '처음 열기'다).
            .onAppear {
                follow.jumpedToBottom()
                seenMaxID = chat.messages.last?.messageId
                seenTeamID = chat.teamID
                scroller.scrollToBottom()
            }
            .onChange(of: chat.messages.last?.messageId) { old, new in
                followNewMessages(chat, old: old, new: new)
            }
            .onChange(of: follow) { _, next in onFollowChange?(next) }
            // 글자 크기를 바꿨다(0.4.5 ⌘+ · ⌘−) — 바닥에서 보던 중이면 바닥 붙임이 그대로 맡고, 올려 읽던 중이면 읽던 자리를 지킨다.
            .onChange(of: store.chatTextSize) { _, _ in scroller.keepReadingSpotForResize() }
            .onChange(of: chat.teamID) { _, _ in
                // 대화방이 떠 있는 채 그룹만 바뀜(찌르기에서 열기 등) — 새 방은 맨 밑에서 · 단추 없음.
                follow.jumpedToBottom()
                seenMaxID = nil
                scroller.scrollToBottom()
            }
            // 글이 틀에 다 들어가 올릴 수 없다 → 글 수가 바뀔 때마다 한 쪽(붙은 게 없으면 멈춘다).
            .onChange(of: fitProbe(chat), initial: true) { _, probe in
                guard probe.fits, olderAuto.fits(key: probe.key, canLoad: probe.canLoad) else { return }
                loadOlder()
            }
            // 지난 글이 위에 붙은 뒤 읽던 글을 제자리에 두는 일은 `GroupChatScrollProbe(olderSerial:)` 가 한다(붙기 전 바닥까지 거리를 지킨다).
        }
    }

    /// 마지막 글 번호가 바뀌었다 — 따라갈지 · 단추에 몇 개를 더할지(0.4.5). 판정은 `MessageScrollFollow` 한 곳이다.
    ///  · 방이 비었다(closeRoom) → 처음으로. 첫 쪽 도착 · 그룹이 바뀜 → 맨 밑에서.
    ///  · 그 밖은 '본 가장 큰 번호'보다 큰 글만 새 글이다 — 지난 글(작은 번호)이 위에 붙는 것은 세지 않고, 마지막 글 번호도 안 바꾼다.
    ///  · 새로 붙은 글 가운데 **하나라도 내 것**(내 사용자 번호 · 이 기기가 보낸 번호)이면 맨 밑으로. 마지막 글만 보면 '보낸 직후 남의 글이 같이 붙을 때'를 놓친다.
    ///  · 따라가기 = `follow.isNearBottom` 이 참 → 프로브가 '바닥에 붙임'을 켜고, 새 줄이 배치돼 문서가 자라면 AppKit 알림에서 맨 밑으로 옮긴다
    ///    (`scrollToBottom(expectedHeight:)` — 문서가 아직 옛 높이면 지금은 안 옮긴다).
    private func followNewMessages(_ chat: GroupChatState, old: Int64?, new: Int64?) {
        guard let new else {
            follow.jumpedToBottom()
            seenMaxID = nil
            return
        }
        guard old != nil, let seen = seenMaxID, seenTeamID == chat.teamID else {
            follow.jumpedToBottom()
            seenMaxID = new
            seenTeamID = chat.teamID
            scroller.scrollToBottom(expectedHeight: contentHeight)
            return
        }
        let arrival = MessageScrollFollow.groupArrival(chat.messages, after: seen) { message in
            store.isMyGroupChatMessage(message) || chat.sentMessageIDs.contains(message.messageId)
        }
        guard let maxID = arrival.maxID else { return }  // 걸러졌다 되살아난 글 · 작아진 맨 아래 — 새 글이 아니다
        seenMaxID = max(seen, maxID)
        if follow.lastMessageChanged(isMine: arrival.anyMine, arrived: arrival.count) {
            scroller.scrollToBottom(expectedHeight: contentHeight)
        }
    }

    @ViewBuilder
    private func messages(_ chat: GroupChatState) -> some View {
        let format = store.groupChatFormat
        VStack(alignment: .leading, spacing: 8) {
            // 맨 위 지난 글 줄(2026-12-05 — 단추 없음): 더 있으면 빈자리(닿으면 받는다) · 받는 중 · 실패([다시 시도]).
            if chat.olderCursor != nil, !chat.messages.isEmpty {
                GroupChatOlderRow(loading: chat.loadingOlder, failed: chat.olderFailed, onRetry: loadOlder)
            }
            if chat.messages.isEmpty {
                emptyState(chat)
            } else {
                // 행 재료는 여기서 한 번에 **값으로** 만든다 — 사진 · 별명 · 시각 판정(공용 `GroupChatRuns` — 아이폰과 같다)까지 줄마다 실어서.
                // 행 클로저가 살아 있는 `chat.messages`(@Observable 클래스)나 바깥 배열을 index 로 읽지 않는다(12-01 0.4.0 강제 종료 —
                // 방을 닫는 갱신에서 `closeRoom()` 이 `messages = []` 로 비우면 SwiftUI 가 앞 그림의 옛 index 로 자식을 한 번 더 갱신하다
                // 범위 밖 접근으로 죽었다. 고침 fix/mac-crash-1201 4304ff5d). 묶음 안은 좁게, 묶음 사이는 넓게.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Self.listRows(chat.messages, marks: store.groupChatRunMarks(chat.messages)), id: \.message.messageId) { row in
                        let message = row.message
                        let mark = row.mark
                        let photo = store.groupChatPhoto(for: message)
                        GroupChatMessageRow(
                            message: message,
                            isMine: store.isMyGroupChatMessage(message),
                            senderName: store.groupChatSenderName(message),
                            showsSender: mark.showsSender,
                            showsTime: mark.showsTime,
                            onReport: Self.reportAction(store: store, chat: chat, message: message),
                            photo: photo,
                            photoContext: photo == nil ? nil : store.groupChatPhotoContext,
                            onOpenPhoto: photo.map { photo in { store.openGroupChatPhotoViewer(message, photo: photo) } },
                            onOpenProfile: Self.profileAction(store: store, message: message),
                            format: format,
                            rendersPlainText: full || clips || plainPreview,
                            onOpenMention: Self.mentionAction(store: store, message: message),
                            onHide: store.canHideGroupChatMessage(message) ? { store.askGroupChatHide(message, hiding: true) } : nil,
                            onUnhide: store.canUnhideGroupChatMessage(message) ? { store.askGroupChatHide(message, hiding: false) } : nil,
                            reactionChips: store.groupChatReactionChips(message),
                            onReact: Self.reactAction(store: store, message: message),
                            onOpenReactionPicker: store.canReactGroupChatMessage(message)
                                ? { store.openGroupChatReactionPicker(message) } : nil,
                            onReactionPeople: store.groupChatReactOpen && message.messageId > 0 && message.hidden != true
                                ? { kind in store.openGroupChatReactionPeople(message, focus: kind) } : nil,
                            // 답장하기(12-18) — [답장] 판정 · 띠 세우기는 스토어 한 곳.
                            onReply: store.canReplyToGroupChat(message) ? { store.startGroupChatReply(to: message) } : nil,
                            onJumpToReply: { id in requestReplyJump(id, in: chat) },
                            isHighlighted: replyHighlightID == message.messageId
                        )
                        .padding(.top, row.isFirst ? 0 : (mark.startsRun ? GroupChatRowLayout.runGap : GroupChatRowLayout.inRunGap))
                        .id(message.messageId)   // 지난 글을 붙인 뒤 위에 맞추는 표(`olderAnchor`)
                        // 답장하기(12-18) — 원글로 올라가기: 그 말풍선이 제 위치를 한 번 알려 주고 틀이 그리로 간다(불러온 목록 안에서만).
                        .background {
                            if replyJumpID == message.messageId {
                                GeometryReader { geometry in
                                    Color.clear.onAppear {
                                        let y = geometry.frame(in: .named(Self.scrollSpace)).minY
                                        DispatchQueue.main.async {
                                            scroller.reveal(rowMinY: y, viewportHeight: viewportHeight)
                                            replyJumpID = nil
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // 대화 아래 '들어온 뒤의 글만 보여요 · 30일이 지나면 지워져요'는 셋째 판 4-4-6 ⑥에서 뺐다 — 대화방 이름 말풍선으로(`GroupPanel` 머리).
            // 자리는 같은 높이로 비워 둔다 — 바닥 붙임(글자 크기 · 새 글 따라가기)이 마지막 말풍선 아래 이만큼의 여백을 전제로 잰다.
            Text(verbatim: " ")
                .font(.caption2)
                .padding(.top, 2)
                .hidden()
                .accessibilityHidden(true)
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

    private func canLoadOlder(_ chat: GroupChatState, afterFailure: Bool) -> Bool {
        chat.olderCursor != nil && !chat.messages.isEmpty && !chat.loadingOlder && (afterFailure || !chat.olderFailed)
    }

    private func fitProbe(_ chat: GroupChatState) -> ChatOlderFitProbe {
        ChatOlderFitProbe(
            key: "\(chat.teamID ?? "")#\(chat.messages.count)",
            fits: contentHeight > 0 && viewportHeight > 0 && contentHeight <= viewportHeight + 1,
            canLoad: canLoadOlder(chat, afterFailure: false)
        )
    }

    private func loadOlder() {
        Task { @MainActor in await store.loadOlderGroupChat() }
    }

    /// 보낸 사람 얼굴의 프로필 열기. 탈퇴(`fromDeleted` · `from == nil`) · 빈 id · 내 글이면 nil(단추가 아니다 — 인계 3-3).
    @MainActor
    /// 칩 누르기 — 반응을 달 수 있는 글이면(문 · 날아가는 중 아님) 그 키로 누른다(내 칩 = 뗌).
    static func reactAction(store: WorkTimerStore, message: GroupChatMessage) -> ((ChatReactionKind) -> Void)? {
        guard store.canReactGroupChatMessage(message) else { return nil }
        return { kind in store.tapGroupChatReactionChip(message, kind: kind) }
    }

    static func profileAction(store: WorkTimerStore, message: GroupChatMessage) -> (() -> Void)? {
        guard message.fromDeleted != true, let from = message.from, !from.userId.isEmpty,
              !store.isMyGroupChatMessage(message) else { return nil }
        let seed = PersonProfileSeed(name: from.displayName, avatarURL: from.avatarUrl.flatMap(URL.init(string:)), character: from.character)
        return {
            store.openPersonProfile(userID: from.userId, at: .screen(store.personProfileCurrentGroupReturn), seed: seed)
        }
    }

    /// 칠한 '@이름' 누르기 → 그 사람 프로필(계약 §2 — 그룹을 나간 사람은 프로필 화면이 그룹 밖 카드로 연다). 칠할 자리가 없으면 nil.
    /// 얼굴 · 이름 씨앗은 지금 그룹 보드에서 찾는다(없으면 빈 씨앗 — 프로필 화면이 서버에서 읽는다).
    static func mentionAction(store: WorkTimerStore, message: GroupChatMessage) -> ((String) -> Void)? {
        guard !message.mentionRanges.isEmpty else { return nil }
        return { userID in
            let member = store.groupChatMentionRoster.first { $0.userId.lowercased() == userID }
            let seed = PersonProfileSeed(name: member?.displayName, avatarURL: member?.avatarUrl.flatMap(URL.init(string:)),
                                         character: member?.character)
            store.openPersonProfile(userID: member?.userId ?? userID, at: .screen(store.personProfileCurrentGroupReturn), seed: seed)
        }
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

    /// 글 목록 한 줄의 재료(값) — 글 · 판정 · 맨 첫 줄인가.
    struct ListRow {
        let message: GroupChatMessage
        let mark: GroupChatRunMark
        let isFirst: Bool
    }

    /// 한 번 읽은 글 배열과 그 배열로 만든 판정으로 줄 재료를 만든다 — 행 클로저가 살아 있는 배열을 index 로 읽지 않게(12-01 강제 종료).
    /// 두 배열은 같은 평가에서 같은 글로 만든 것이라 길이가 같다(아니면 짧은 쪽까지만 — 범위 밖 접근을 만들지 않는다).
    static func listRows(_ messages: [GroupChatMessage], marks: [GroupChatRunMark]) -> [ListRow] {
        zip(messages, marks).enumerated().map { index, pair in
            ListRow(message: pair.0, mark: pair.1, isFirst: index == 0)
        }
    }
}

/// 대화방 글 줄의 치수(12-01 카톡처럼 — 대표 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐").
enum GroupChatRowLayout {
    /// 남의 말 왼쪽 둥근 사진. 이어 쓴 말은 이만큼 들여 줄을 맞춘다.
    static let avatarSize: CGFloat = 30
    /// 사진과 별명 · 말풍선 사이.
    static let avatarGap: CGFloat = 7
    /// 별명과 첫 말풍선 사이.
    static let nameGap: CGFloat = 3
    /// 같은 사람 묶음 안의 말풍선 사이 · 묶음 사이.
    static let inRunGap: CGFloat = 3
    static let runGap: CGFloat = 10
    /// 아잉이 이모티콘 그림 한 변(말풍선 없이 그림만) — 맥 1:1(`MessagePanelLayout.stickerSide`) · 아이폰 · 안드로이드와 같은 120.
    static let stickerSide: CGFloat = MessagePanelLayout.stickerSide
    /// 글 말풍선 여백(좌우 9 · 위아래 6) — 예전 그대로. 고를 수 있는 글자 뷰는 안 여백이 8·5(`ChatBubbleTextLayout.inset`)라 바깥에 남는 몫을 더한다.
    static let bubbleInset = CGSize(width: 9, height: 6)
    static let bubbleOuterInset = EdgeInsets(
        top: bubbleInset.height - ChatBubbleTextLayout.inset.height,
        leading: bubbleInset.width - ChatBubbleTextLayout.inset.width,
        bottom: bubbleInset.height - ChatBubbleTextLayout.inset.height,
        trailing: bubbleInset.width - ChatBubbleTextLayout.inset.width
    )
}

/// 글 한 줄.
struct GroupChatMessageRow: View {
    let message: GroupChatMessage
    let isMine: Bool
    let senderName: String
    /// 사진 · 별명(남의 말 묶음의 첫 말만 — `GroupChatRuns`). 거짓이면 사진 자리만큼 들인다.
    var showsSender: Bool = true
    /// 시각(같은 사람 · 같은 분 묶음의 마지막 말만 — `GroupChatRuns`). 거짓이면 시각 자리를 비운다.
    var showsTime: Bool = true
    /// 우클릭 [이 글 신고하기 ▸ 사유]. nil 이면 메뉴가 없다(내 글 · 가린 글 · 문이 닫힘 · 서버에 함수 없음).
    var onReport: ((ContentReportReason) -> Void)? = nil
    /// 그릴 수 있는 사진(서버 모양 · 이 방의 경로). 사진 칸이 있는데 nil 이면 '사진을 볼 수 없어요' 자리표.
    var photo: MessagePhotoAttachment? = nil
    /// 사진 그림 캐시 · 받기 문(1:1 과 같은 묶음).
    var photoContext: MessagePhotoBubbleContext? = nil
    /// 사진을 눌렀다(크게 보기 · 못 받은 사진은 다시 받기).
    var onOpenPhoto: (() -> Void)? = nil
    /// 보낸 사람 얼굴을 누르면 사람 프로필 카드(2026-12-05). nil 이면(탈퇴 · 내 글) 지금처럼 그림만.
    var onOpenProfile: (() -> Void)? = nil
    /// 글 꾸밈 폭(0.4.5 — 서버 스위치 `WorkTimerStore.groupChatFormat`). 기본은 꺼짐과 같은 '링크만'.
    var format: ChatMarkdownFormat = .linksOnly
    /// 렌더 시험 · 스냅샷 갈래: 글 말풍선을 AppKit 글자 뷰 대신 같은 조각의 SwiftUI `Text` 로(`ImageRenderer` 는 NSView 를 못 그린다).
    var rendersPlainText = false
    /// 칠한 '@이름' 을 눌렀다(값 = 소문자 user id) — 그 사람 프로필(0.4.5). nil 이면 칠하기만.
    var onOpenMention: ((String) -> Void)? = nil
    /// 우클릭 [가리기](A46 맥 0.4.6 — 그룹장 · 부그룹장). nil 이면 메뉴에 없다(`WorkTimerStore.canHideGroupChatMessage`).
    var onHide: (() -> Void)? = nil
    /// 그룹장이 가린 자리표의 우클릭 [다시 보이기]. nil 이면 메뉴에 없다(운영자 가림 · 그룹원).
    var onUnhide: (() -> Void)? = nil
    /// 말풍선 밑 반응 칩(맥 0.4.6 — 날아가는 동안은 칠한 칩). 비면 줄이 없다.
    var reactionChips: [ChatReactionChip] = []
    /// 칩 누르기(내 칩 = 뗌 · 남의 칩 = 바꿈). nil 이면 칩은 그리기만(문 닫힘 · 달 수 없는 글 · 날아가는 중).
    var onReact: ((ChatReactionKind) -> Void)? = nil
    /// 우클릭 [반응 달기] → 고르개. nil 이면 메뉴에 없다.
    var onOpenReactionPicker: (() -> Void)? = nil
    /// 칩 우클릭 [누른 사람 보기]. nil 이면 메뉴에 없다.
    var onReactionPeople: ((ChatReactionKind) -> Void)? = nil
    /// 답장하기(12-18) — 메뉴 맨 위 [답장] · 원글 부분 누르면 원래 글로 · 올라가 밝힌 말풍선.
    var onReply: (() -> Void)? = nil
    var onJumpToReply: ((String) -> Void)? = nil
    var isHighlighted: Bool = false
    /// 대화 글자 크기(0.4.5 ⌘+ · ⌘−). 앱 갈래(`ChatBubbleText`)는 같은 환경값을 스스로 읽는다.
    @Environment(\.chatTextSize) private var chatTextSize

    /// 받은 답장의 원글 요약(가린 글이면 없다 — 코어 `reply`).
    private var quote: ChatReplyTo? { message.reply }

    private var jumpToQuote: (() -> Void)? {
        guard let onJumpToReply, let id = quote?.messageID else { return nil }
        return { onJumpToReply(id) }
    }

    private var clockText: String {
        guard let date = message.createdAt?.date else { return "" }
        return MessageThreadBuilder.clockText(date)
    }

    /// 사진 줄인가(가린 글은 글 줄이다). 사진 줄은 시각을 바깥 줄이 아니라 **마지막 조각**(설명 말풍선, 없으면 사진) 옆에 붙인다 —
    /// 사진 폭 기둥 옆에 두면 짧은 설명에서 시각이 말풍선과 멀리 떨어져 뜬다(검토 chat#7).
    private var isPhotoRow: Bool { message.hidden != true && message.photo != nil }

    var body: some View {
        Group {
            if isMine {
                VStack(alignment: .trailing, spacing: ChatReactionLayout.gapAboveChips) {
                    HStack(alignment: .bottom, spacing: 5) {
                        Spacer(minLength: 46)
                        if !isPhotoRow { time }
                        bubble.modifier(ChatReplyHighlight(on: isHighlighted))
                    }
                    reactions
                }
            } else {
                // 카톡처럼: 왼쪽 위에 둥근 사진, 사진 오른쪽 위에 별명, 그 아래 말풍선(시각은 말풍선 오른쪽 바닥).
                // 이어 쓴 말은 사진 자리만큼 들여 첫 말풍선과 줄을 맞춘다.
                HStack(alignment: .top, spacing: GroupChatRowLayout.avatarGap) {
                    if showsSender {
                        avatar
                    } else {
                        Color.clear.frame(width: GroupChatRowLayout.avatarSize, height: 1)
                    }
                    VStack(alignment: .leading, spacing: GroupChatRowLayout.nameGap) {
                        if showsSender {
                            Text(senderName)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(message.fromDeleted == true ? CheckTheme.secondaryText.opacity(0.7) : CheckTheme.secondaryText)
                                .lineLimit(1)
                        }
                        VStack(alignment: .leading, spacing: ChatReactionLayout.gapAboveChips) {
                            HStack(alignment: .bottom, spacing: 5) {
                                bubble.modifier(ChatReplyHighlight(on: isHighlighted))
                                if !isPhotoRow { time }
                            }
                            reactions
                        }
                    }
                    Spacer(minLength: 30)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
        .modifier(GroupChatRowContextMenu(onReply: onReply, onReact: onOpenReactionPicker, onReport: onReport, onHide: onHide, onUnhide: onUnhide))
    }

    /// 말풍선 밑 칩 줄(칩이 없으면 그리지 않는다 — 지금 그림 그대로).
    @ViewBuilder
    private var reactions: some View {
        if !reactionChips.isEmpty {
            ChatReactionChipRow(chips: reactionChips, isMine: isMine, onTap: onReact, onPeople: onReactionPeople)
        }
    }

    /// 글 말풍선 메뉴 맨 앞 [반응 달기](줄 메뉴와 같은 차례).
    private var bubbleLeadingActions: [ChatBubbleMenuAction] {
        var actions: [ChatBubbleMenuAction] = []
        // 답장하기(12-18) — 메뉴 **맨 위** [답장].
        if let onReply { actions.append(ChatBubbleMenuAction(title: ChatReplyText.action, symbol: ChatReplyText.symbol, perform: { onReply() })) }
        if let onOpenReactionPicker {
            actions.append(ChatBubbleMenuAction(title: ChatReactionText.react, symbol: GroupChatRowContextMenu.reactSymbol,
                                                perform: { onOpenReactionPicker() }))
        }
        return actions
    }

    /// 글 말풍선(AppKit 글자 뷰)의 우클릭 메뉴에 신고 뒤로 덧붙일 줄 — [가리기](줄 메뉴 `GroupChatRowContextMenu` 와 같은 차례).
    private var bubbleTrailingActions: [ChatBubbleMenuAction] {
        guard let onHide else { return [] }
        return [ChatBubbleMenuAction(title: GroupChatHideCopy.hideAction, symbol: GroupChatRowContextMenu.hideSymbol, perform: { onHide() })]
    }

    /// 보낸 사람 얼굴 — 앱의 다른 사람 얼굴과 같은 규칙 한 벌(`CheckAvatarView`: 올린 사진 → 착용 캐릭터 → 이니셜).
    /// 탈퇴한 사람은 `from` 이 비어 '탈퇴한 사용자' 이니셜 원이다(1:1 · 확성기와 같은 그림). 사진은 `AvatarImageCache` 가 주소별로
    /// 한 번만 받는다. 누르면 이 방 위에 사람 프로필 카드가 선다(2026-12-05 — 대표 "그룹 목록에서 사람 클릭하면 아무것도 안뜨는게
    /// 이상해"). 탈퇴한 사람은 단추가 아니다(`profileAction` 이 nil). 줄의 우클릭 신고(`GroupReportContextMenu`)는 그대로다.
    @ViewBuilder
    private var avatar: some View {
        let deleted = message.fromDeleted == true
        let face = CheckAvatarView(name: senderName, userID: DeletedPersonFace.lookupUserID(message.from?.userId, deleted: deleted),
                                   avatarURL: DeletedPersonFace.photoURL(message.from?.avatarUrl.flatMap(URL.init(string:)), deleted: deleted),
                                   size: GroupChatRowLayout.avatarSize,
                                   characterHint: deleted ? nil : message.from?.character)
        if let onOpenProfile {
            Button(action: onOpenProfile) { face.contentShape(Circle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(PersonProfileCopy.openProfile(senderName))
        } else {
            face.accessibilityHidden(true)
        }
    }

    /// 시각 — 묶음의 마지막 말이 아니면(`showsTime` 거짓) 그리지 않는다.
    @ViewBuilder
    private var time: some View {
        if showsTime {
            Text(clockText)
                .font(.system(size: 9).monospacedDigit())
                .foregroundStyle(CheckTheme.secondaryText.opacity(0.8))
                .fixedSize()
        }
    }

    @ViewBuilder
    private var bubble: some View {
        if message.hidden == true {
            textBubble {
                // 그룹장 · 부그룹장이 가린 글이면 '그룹장이 가린 글이에요', 그 밖(운영자 · 칸 없음 · 모르는 값)은 '운영자가 가린 글이에요'(A46).
                Text(GroupChatHideRules.placeholder(message))
                    .italic()
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        } else if message.photo != nil {
            // 사진 먼저, 설명이 있으면 그 아래 글 말풍선(1:1 사진 줄과 같은 꼴 · 같은 크기 규칙). 시각은 마지막 조각 옆(`isPhotoRow`).
            VStack(alignment: isMine ? .trailing : .leading, spacing: MessagePhotoLayout.captionSpacing) {
                // 답장하기(12-18) — 사진 답장은 그림 위에 작은 원글 판.
                if let quote { ChatReplyQuoteCard(quote: quote, isMine: isMine, onJump: jumpToQuote) }
                if let body = message.body, !body.isEmpty {
                    photoPiece
                    timed(bodyBubble(body))
                } else {
                    timed(photoPiece)
                }
            }
        } else if let drawn = AingStickerArt.drawable(for: message.body ?? "") {
            // 아잉이 이모티콘(12-01) — 1:1 처럼 말풍선 없이 그림만 크게. 그림을 못 읽는 배포본이면 아래 글 갈래('아잉이 기쁨')로 간다.
            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                // 답장하기(12-18) — 이모티콘 답장은 그림 위에 작은 원글 판.
                if let quote { ChatReplyQuoteCard(quote: quote, isMine: isMine, onJump: jumpToQuote) }
                drawn.art
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: GroupChatRowLayout.stickerSide, height: GroupChatRowLayout.stickerSide)
            }
        } else {
            // 이모티콘 토큰인데 그림을 못 읽으면 날것(`[아잉:기쁨]`) 대신 이름으로 — 평범한 글은 한 글자도 안 바뀐다(`bodyBubble`).
            bodyBubble(message.body ?? "")
        }
    }

    /// 글 말풍선(0.4.5 — 대표 "그리고 이것들도 추가해야할듯": 글 복사 · 맥 마우스로 끌어 고르기 · 링크 열기). 1:1 과 **같은 부품**
    /// (`ChatBubbleText` — 끌어 고르기 · ⌘C · 링크 한 번 누름 · 우클릭 [복사], 남의 글은 그 아래 [이 글 신고하기 ▸ 사유 넷]).
    /// 꾸밈은 서버 스위치(`format`) — 꺼지면 링크만. 바탕 · 모서리 · 크기(여백 9·6)는 예전 글 말풍선 그대로다: 글자 뷰 안 여백이 8·5 라
    /// 바깥에 1pt 를 더한다(여백 띠의 우클릭 · 끌기는 글자 뷰가 받는다 — `ChatBubbleTextView` 머리 주석). 가린 글은 이 갈래가 아니다(복사 안 함).
    @ViewBuilder
    private func bodyBubble(_ body: String) -> some View {
        let shown = AingStickerText.preview(for: body)
        let mentions = message.mentionRanges
        // 답장하기(12-18) — 글 말풍선 **안 위쪽** 원글 부분(사진 설명 말풍선에는 없다 — 원글 판은 사진 위에 섰다).
        let inBubbleQuote = message.photo == nil ? quote : nil
        if rendersPlainText {
            textBubble {
                VStack(alignment: .leading, spacing: 5) {
                    if let inBubbleQuote { ChatReplyQuote(quote: inBubbleQuote, isMine: isMine, onJump: jumpToQuote) }
                    Text(ChatMarkdownText.attributed(shown, isMine: isMine, format: format, raw: body, mentions: mentions,
                                                     textSize: chatTextSize))
                        .foregroundStyle(ChatMarkdownText.bodyColor(isMine: isMine))
                        .tint(ChatMarkdownText.linkColor(isMine: isMine))
                        .environment(\.openURL, OpenURLAction(handler: ChatMarkdownText.openAction))
                        .multilineTextAlignment(.leading)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if let inBubbleQuote {
                    ChatReplyQuote(quote: inBubbleQuote, isMine: isMine, onJump: jumpToQuote)
                        .padding(.horizontal, ChatBubbleTextLayout.inset.width)
                        .padding(.top, ChatBubbleTextLayout.inset.height + 1)
                }
            ChatBubbleText(
                shown: shown,
                raw: body,
                isMine: isMine,
                format: format,
                reportReasonTitle: GroupReportCopy.chatAction,
                onReportReason: onReport,
                leadingActions: bubbleLeadingActions,
                trailingActions: bubbleTrailingActions,
                mentions: mentions,
                onOpenMention: onOpenMention
            )
            .fixedSize(horizontal: false, vertical: true)
            }
            .padding(GroupChatRowLayout.bubbleOuterInset)
            .background(bubbleFill)
            .modifier(GroupChatMentionActions(shown: shown, raw: body, mentions: mentions, isMine: isMine, format: format,
                                              callsMe: callsMe, onOpen: onOpenMention))
        }
    }

    /// 말풍선 바탕. 나를 부른 남의 글(`mentions_me` · 가린 글 아님)은 금색 테두리 1.5(안드로이드와 같은 모양).
    private var bubbleFill: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(isMine ? CheckTheme.accent.opacity(0.85) : Color.white.opacity(0.08))
            .overlay {
                if callsMe {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(GroupChatMentionStyle.gold, lineWidth: GroupChatMentionStyle.borderWidth)
                }
            }
    }

    /// 나를 부른 남의 글인가(내 글 · 가린 글은 아니다).
    private var callsMe: Bool { !isMine && message.callsMe }

    /// 사진 한 장(그릴 수 없으면 '사진을 볼 수 없어요' 자리표).
    @ViewBuilder
    private var photoPiece: some View {
        if let photo {
            Button { onOpenPhoto?() } label: {
                MessagePhotoSurface(path: photo.path, context: photoContext,
                                    size: MessagePhotoLayout.bubbleSize(for: photo, isMine: isMine))
            }
            .buttonStyle(.plain)
            .accessibilityHint(MessagePhotoText.openLabel)
        } else {
            textBubble {
                Label(GroupChatCopy.photoUnavailable, systemImage: "photo")
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        }
    }

    /// 조각 하나 옆에 시각 — 글 줄과 같은 자리(내 글은 왼쪽 · 남의 글은 오른쪽, 바닥 맞춤).
    private func timed(_ piece: some View) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            if isMine { time }
            piece
            if !isMine { time }
        }
    }

    private func textBubble(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, GroupChatRowLayout.bubbleInset.width)
            .padding(.vertical, GroupChatRowLayout.bubbleInset.height)
            .background(bubbleFill)
    }
}

/// 작성기 — 글자 칸 + [사진] + [보내기] + 아래 한 줄(거절 문구가 있으면 그것, 없으면 글자 수).
/// 고른 사진의 미리 보기가 떠 있으면 [보내기] · ↩ 는 **사진**을 보낸다(입력칸의 글은 그 설명으로 같이 간다 — 미리 보기 안내 한 줄).
struct GroupChatComposer: View {
    let store: WorkTimerStore
    @Environment(\.groupPlainFieldPreview) private var plainPreview

    var body: some View {
        let chat = store.groupChat
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                field(chat)
                // [사진] — 1:1 작성기와 같은 26pt 단추 · 같은 열기 창. 대화방 문 · 사진 문이 열렸을 때만 선다.
                if store.showsGroupChatPhotoButton {
                    MessagePhotoButton(enabled: store.canSendGroupChatPhotoNow, help: photoHelp, action: pickPhoto)
                }
                // [이모티콘](12-01) — 1:1 작성기의 아잉이 단추와 같은 모양. 누르면 글 목록 자리에 여섯 칸.
                if store.showsGroupChatStickerButton {
                    GroupChatStickerButton(store: store)
                }
                Button(action: send) {
                    Text(chat.sending ? "…" : GroupChatCopy.send)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(CheckTheme.accent.opacity(canSendNow ? 0.9 : 0.35)))
                }
                .buttonStyle(.plain)
                .disabled(!canSendNow)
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
                    // 그 줄 끝 [켜기](셋째 판 4-4-6 ⑤) — 다시 켜려고 홈 톱니 → 내 설정까지 가지 않게.
                    Button(action: { Task { @MainActor in await store.unmuteSelectedGroupChat() } }) {
                        Text(GroupChatCopy.unmute)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(CheckTheme.accent)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .checkTooltip(GroupChatCopy.unmuteHelp)
                }
                Spacer(minLength: 4)
                // 글자 수는 180자를 넘을 때만(셋째 판 4-4-6 ⑥ · decl-10). 상한(200)은 그대로다.
                let length = GroupChatRules.length(GroupChatRules.trimmed(chat.draft))
                if ChatComposerCounter.shows(length: length) {
                    Text("\(length)/\(GroupChatRules.maxLength)")
                        .monospacedDigit()
                        .foregroundStyle(length > GroupChatRules.maxLength ? CheckTheme.danger : CheckTheme.secondaryText)
                }
            }
            .font(.caption2)
            .foregroundStyle(chat.notice != nil ? CheckTheme.danger : CheckTheme.secondaryText)
            .frame(height: GroupChatLayout.footerHeight)
        }
        .frame(height: GroupChatLayout.composerHeight)
    }

    /// 지금 [보내기] · ↩ 가 무엇을 보내는가 — 미리 보기가 떠 있으면 사진, 아니면 글. 단추와 ↩ 가 같은 판정을 본다.
    private var canSendNow: Bool {
        store.selectedGroupChatPhotoDraft != nil ? store.canSendGroupChatPhotoNow : store.canSendGroupChat
    }

    /// 보내기 문 하나(단추 · ↩ · 미리 보기 [보내기]) — 한글 조합을 먼저 확정하고 스토어를 읽는다(1:1 `CheckEditorSend` 와 같은 문).
    private func send() {
        GroupChatComposer.send(store)
    }

    static func send(_ store: WorkTimerStore) {
        CheckEditorSend.commitThenSend {
            if store.selectedGroupChatPhotoDraft != nil {
                Task { @MainActor in await store.sendGroupChatPhotoDraft() }
            } else {
                Task { @MainActor in await store.sendGroupChatDraft() }
            }
        }
    }

    /// [사진] — 열기 창에서 **사람이 고른 파일**만 받는다(화면을 찍지 않는다).
    private func pickPhoto() {
        guard store.canSendGroupChatPhotoNow else { return }
        // 이모티콘 칸은 접는다(1:1 과 같다 — 사진 덮개와 같은 자리를 쓴다).
        store.groupChat.stickerGridOpen = false
        guard let url = MessagePhotoPanels.pickFile() else { return }
        store.pickGroupChatPhoto(fileURL: url)
    }

    /// [사진] 단추 툴팁 — 못 누르는 사유를 쉬운 말로.
    private var photoHelp: String {
        if store.groupChat.sending { return "보내는 중이에요" }
        if store.groupChat.photoPreparing { return MessagePhotoText.preparing }
        return MessagePhotoText.buttonHelp
    }

    @ViewBuilder
    private func field(_ chat: GroupChatState) -> some View {
        if plainPreview {
            Text(chat.draft.isEmpty ? GroupChatCopy.placeholder : chat.draft)
                .font(.caption)
                .foregroundStyle(chat.draft.isEmpty ? CheckTheme.secondaryText : CheckTheme.primaryText)
                .lineLimit(2)
                .padding(.horizontal, CheckEditorMetrics.inset.width)
                .padding(.vertical, CheckEditorMetrics.inset.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
        } else {
            GroupChatDraftEditor(
                text: Binding(get: { chat.draft }, set: { chat.draft = $0; chat.notice = nil }),
                canSendNow: { canSendNow },
                onSend: send,
                // ⌘V 로 그림 · 그림 파일을 붙이면 사진이 된다(1:1 과 같은 판정 — 글이 함께 실린 판은 글이다).
                onPasteImage: { pasteboard in store.pasteGroupChatPhoto(from: pasteboard) },
                // '@이름' 고르기(0.4.5) — 칸의 글 · 커서로 '@검색어' 를 찾고, 목록이 떠 있는 동안 ↑ ↓ ↩ ⇥ ⎋ 를 목록에 준다.
                onCaretChange: { text, caret in store.groupChatCaretChanged(text: text, caret: caret) },
                onMentionKey: { key in store.groupChatMentionKey(key) },
                handle: chat.mentionEditor
            )
        }
    }
}

/// 작성기 [이모티콘] 단추(12-01) — 1:1 작성기의 아잉이 단추와 같은 26pt 모양 · 같은 규칙: 펼친 동안에는 언제나 눌린다(= 닫기),
/// 접힌 동안에는 보낼 수 있을 때만 눌린다. 툴팁 · 보이스오버 문구는 1:1 과 같은 한 벌(`AingStickerText`).
struct GroupChatStickerButton: View {
    let store: WorkTimerStore

    var body: some View {
        let shown = store.groupChatStickerGridShown
        let enabled = store.groupChatStickerCanToggle
        Button {
            store.toggleGroupChatStickerGrid()
        } label: {
            Image(systemName: "face.smiling")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(shown ? CheckTheme.accent : CheckTheme.secondaryText)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(shown ? 0.12 : 0.06))
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(shown ? AingStickerText.closeGridLabel : AingStickerText.buttonLabel)
        .checkTooltip(help(shown: shown))
    }

    private func help(shown: Bool) -> String {
        if shown { return AingStickerText.closeGridLabel }
        if store.groupChat.sending { return "보내는 중이에요" }
        return AingStickerText.buttonLabel
    }
}

/// 대화방 작성 칸 — 1:1 메시지 칸과 같은 `CheckTextEditor`(한글 조합 · ↩ 보내기 · ⇧↩ 줄바꿈 · 붙여넣기 갈고리)에 대화방 안내 글을 얹는다.
/// 자리(`CheckEditorSlot`)는 이 파일의 호출 자리 하나다 — 1:1 칸과 같은 NSTextView 를 나눠 쓰지 않는다.
struct GroupChatDraftEditor: View {
    @Binding var text: String
    var canSendNow: () -> Bool
    var onSend: () -> Void
    var onPasteImage: ((NSPasteboard) -> Bool)?
    var onCaretChange: ((String, Int) -> Void)? = nil
    var onMentionKey: ((CheckEditorMentionKey) -> Bool)? = nil
    var handle: CheckEditorHandle? = nil

    /// 뷰에 그려진 글자가 비었는가(조합 중 글자도 '그려진 것') — 안내 글을 숨기는 판정의 재료(`CheckEditorPlaceholder`).
    @State private var renderedEmpty: Bool?

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(CheckTheme.fieldFill)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
            if CheckEditorPlaceholder.isVisible(storeText: text, editorRenderedEmpty: renderedEmpty) {
                Text(GroupChatCopy.placeholder)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                    .padding(.horizontal, CheckEditorMetrics.inset.width)
                    .padding(.vertical, CheckEditorMetrics.inset.height)
                    .allowsHitTesting(false)
            }
            CheckTextEditor(
                text: $text,
                sendsOnReturn: true,
                focusesWhenShown: true,
                canSendNow: canSendNow,
                onSend: onSend,
                onRenderedEmptyChange: { renderedEmpty = $0 },
                onPasteImage: onPasteImage,
                onCaretChange: onCaretChange,
                onMentionKey: onMentionKey,
                handle: handle
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // 묶음에 라벨을 달지 않는다 — 1:1 칸과 같다(바깥 라벨이 안의 글자 칸 요소를 덮으면 보이스오버가 칸에 못 들어간다).
    }
}

/// 글 목록 자리 덮개 — 고른 사진 미리 보기 · 크게 보기 · 준비 중(1:1 대화의 덮개 셋을 그대로 쓴다).
struct GroupChatPhotoOverlay: View {
    let store: WorkTimerStore
    let availableHeight: CGFloat

    var body: some View {
        if let draft = store.selectedGroupChatPhotoDraft {
            MessagePhotoPreviewOverlay(
                image: draft.preview.image,
                pixelWidth: draft.encoded.pixelWidth,
                pixelHeight: draft.encoded.pixelHeight,
                availableHeight: availableHeight,
                hasCaption: !GroupChatRules.trimmed(store.groupChat.draft).isEmpty,
                canSend: store.canSendGroupChatPhotoNow,
                isSending: store.groupChat.sending,
                onSend: { GroupChatComposer.send(store) },
                onCancel: { store.cancelGroupChatPhotoDraftFromPreview() }
            )
        } else if let viewer = store.selectedGroupChatPhotoViewer {
            MessagePhotoViewerOverlay(
                item: viewer,
                context: store.groupChatPhotoContext,
                availableHeight: availableHeight,
                canSave: store.messagePhotoImage(for: viewer.photo.path) != nil,
                onSave: { save(viewer.photo.path) },
                onClose: { store.closeGroupChatPhotoViewer() }
            )
        } else if store.groupChat.photoPreparing {
            MessagePhotoPreparingOverlay(availableHeight: availableHeight, onCancel: { store.cancelGroupChatPhotoDraft() })
        }
    }

    private func save(_ path: String) {
        guard let data = store.messagePhotoSaveData(path: path) else { return }
        if !MessagePhotoPanels.save(data) { store.groupChat.notice = MessagePhotoText.viewerSaveFailed }
    }
}

/// 대화방 맨 위 지난 글 줄(2026-12-05 #d_omR2QnNVqnc0 — 1:1 `MessageOlderHistoryRow` 와 같은 모양 · 같은 높이).
/// 더 있으면 같은 높이의 빈자리(맨 위에 닿는 순간 받기 시작한다) · 받는 중 · 실패([다시 시도] — 누르면 다시 받는다).
struct GroupChatOlderRow: View {
    let loading: Bool
    let failed: Bool
    let onRetry: () -> Void

    var body: some View {
        Group {
            if loading {
                Text(GroupChatCopy.olderLoading)
                    .font(.system(size: 10))
                    .foregroundStyle(CheckTheme.secondaryText.opacity(0.85))
                    .lineLimit(1)
                    .fixedSize()
            } else if failed {
                Button(action: onRetry) {
                    HStack(spacing: 4) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 9, weight: .semibold))
                        Text(GroupChatCopy.olderFailed)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .foregroundStyle(CheckTheme.pending)
                    .padding(.horizontal, 10)
                    .frame(height: 20)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(height: MessagePanelLayout.olderRowHeight)
    }
}

// MARK: - 글 목록 스크롤(0.4.5)

/// 대화방 글 목록의 AppKit 스크롤 뷰를 쥐고 **직접** 움직인다 — 바닥에 붙이기 · 지난 글이 위에 붙은 뒤 읽던 자리 지키기.
///
/// ★ 왜 `ScrollViewReader.scrollTo` · `.defaultScrollAnchor(.bottom)` 를 안 쓰나(0.4.5 실측 — 화면 밖 창, 이 맥의 macOS):
///   SwiftUI 는 `scrollTo` 의 목표를 쥐고 있다가 다음 갱신(새 글 · 읽음 처리 · 불러오는 중 깃발)마다 다시 맞췄다
///   (`HostingScrollView.updateAnimationTarget` 이 클립 뷰를 맨 밑으로 옮기는 호출 더미를 잡았다). 한 번이라도 맨 밑으로 보낸 뒤에는
///   위로 올려 읽던 사람이 다음 새 글에 맨 밑으로 끌려갔다 — 고치려던 증상(대표 12-06) 그대로다. 바닥 앵커도 같은 식으로 다시 맞췄다
///   (클립 뷰를 직접 옮겨도, 휠 이벤트를 보내도 풀리지 않았다). 그래서 이 목록은 AppKit 클립 뷰만 옮기고 SwiftUI 에 목표를 남기지 않는다.
///
/// 규칙: `pinned`(= 바닥 근처에서 보는 중)이면 문서 · 틀 크기가 바뀔 때마다 맨 밑으로. 아니면 AppKit 기본(위에서의 거리 그대로 —
/// 아래에 새 글이 붙어도 읽던 글이 그 자리) · 단, 지난 글이 **위에** 붙은 바퀴만 바닥까지 거리를 지켜 읽던 글을 그 자리에 둔다.
/// 바닥으로 보내는 일은 SwiftUI 측정(`onGeometryChange`)보다 늦게 오는 AppKit 문서 크기 알림에서 한다 — 측정 때는 문서가 아직 옛 높이다.
@MainActor
final class GroupChatScrollHandle {
    private(set) weak var scrollView: NSScrollView?
    /// 바닥에 붙임(프로브가 `follow.isNearBottom` 으로 넣는다).
    private(set) var pinned = true
    /// 맨 밑으로 보내라는 말이 왔는데 AppKit 문서가 아직 옛 높이다 — 다음 문서 크기 바뀜에서 보낸다(`scrollToBottom(expectedHeight:)`).
    private var bottomOnNextSize = false
    /// 지난 글이 위에 붙는 바퀴 — 붙기 전 바닥까지 거리. 다음 문서 크기 바뀜에서 쓰고 지운다.
    private var keepDistanceFromBottom: CGFloat?
    /// 글자 크기를 바꾼 바퀴(0.4.5 ⌘+ · ⌘−) — 바뀌기 전 틀 가운데가 문서에서 차지한 비율 · 적은 시각. 모든 말풍선이 한꺼번에 자라므로
    /// 위에서의 거리를 지키면 읽던 글이 밀려난다 — 같은 비율 자리를 틀 가운데에 다시 둔다(추정이지만 글 단위로 크게 어긋나지 않는다).
    private var keepCenterFraction: (fraction: CGFloat, at: Date)?
    private var lastOlderSerial: Int?
    private var updatedOnce = false
    /// 단추로 미끄러져 내려가는 중 — 그 사이 크기 바뀜이 애니메이션을 끊지 않게.
    private var animating = false
    private var observers: [NSObjectProtocol] = []

    /// 맨 위에서 지금 보이는 곳까지의 거리(pt).
    var offsetFromTop: CGFloat {
        guard let (clip, document) = geometry else { return 0 }
        return document.isFlipped ? clip.bounds.minY : document.frame.height - clip.bounds.maxY
    }

    /// 보이는 바닥에서 내용 바닥까지(pt — 0 = 맨 밑).
    var distanceFromBottom: CGFloat {
        guard let (clip, document) = geometry else { return 0 }
        return max(0, document.frame.height - clip.bounds.height - offsetFromTop)
    }

    private var geometry: (clip: NSClipView, document: NSView)? {
        guard let scrollView, let document = scrollView.documentView else { return nil }
        return (scrollView.contentView, document)
    }

    func attach(_ next: NSScrollView) {
        guard next !== scrollView else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        scrollView = next
        var watched: [NSView] = [next.contentView]
        if let document = next.documentView { watched.append(document) }
        for view in watched {
            view.postsFrameChangedNotifications = true
            observers.append(NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification, object: view, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.sizeChanged() }
            })
        }
        if pinned { scrollToBottom() }
    }

    /// 프로브가 갱신마다 넣는다(SwiftUI 갱신 단계 — AppKit 이 문서 크기를 바꾸기 **전**이다). 붙임이 켜지는 것만으로는 옮기지 않는다 —
    /// 코드가 보내는 길(열기 · 따라가기 · 단추 · 그룹 바뀜)이 따로 옮기고, 사람이 스스로 바닥에 닿아 켜진 것이면 이미 바닥이다.
    func update(pinned next: Bool, olderSerial: Int?) {
        if !updatedOnce {
            // 다시 연 방에 앞 바퀴의 번호가 남아 있다 — 처음 본 번호는 '이번 바퀴'가 아니다(처음 열기는 맨 밑).
            updatedOnce = true
            lastOlderSerial = olderSerial
        } else if olderSerial != lastOlderSerial {
            if olderSerial != nil { keepDistanceFromBottom = distanceFromBottom }
            lastOlderSerial = olderSerial
        }
        pinned = next
    }

    /// 글자 크기가 바뀌기 직전(SwiftUI 갱신 단계 — 문서는 아직 옛 높이)에 부른다. 바닥에 붙어 있으면 할 일 없음(바닥 붙임이 맡는다).
    func keepReadingSpotForResize() {
        guard !pinned, let (clip, document) = geometry, document.frame.height > 0 else { return }
        let center = offsetFromTop + clip.bounds.height / 2
        keepCenterFraction = (center / document.frame.height, Date())
    }

    private func sizeChanged() {
        if let keep = keepCenterFraction {
            keepCenterFraction = nil
            // 문서 높이가 안 바뀌어(다 들어가는 짧은 대화) 알림이 늦게 온 것이면 낡은 값이다 — 다른 바뀜(새 글)에 쓰지 않는다.
            if Date().timeIntervalSince(keep.at) < 1, !pinned, let (clip, document) = geometry {
                setOffsetFromTop(keep.fraction * document.frame.height - clip.bounds.height / 2)
                return
            }
        }
        if let keep = keepDistanceFromBottom {
            keepDistanceFromBottom = nil
            guard let (clip, document) = geometry else { return }
            setOffsetFromTop(document.frame.height - clip.bounds.height - keep)
        } else if bottomOnNextSize || pinned, !animating {
            bottomOnNextSize = false
            scrollToBottom()
        }
    }

    /// 새 줄을 따라 맨 밑으로. SwiftUI 가 잰 내용 높이(`expectedHeight`)를 AppKit 문서가 아직 못 따라왔으면 **지금 옮기지 않고**
    /// 문서가 자라는 알림에서 옮긴다. ★ 옛 높이의 바닥으로 먼저 옮기면, 새 높이를 이미 아는 SwiftUI 측정이 그 자리를
    /// '바닥에서 86pt — 사람이 올렸다'로 읽어 따라가기가 꺼졌다(0.4.5 실측 — 내 글 + 남의 글이 함께 붙을 때 새 글 아래에 멈춤).
    func scrollToBottom(expectedHeight: CGFloat) {
        if let document = scrollView?.documentView, abs(document.frame.height - expectedHeight) > 0.5 {
            bottomOnNextSize = true
        } else {
            scrollToBottom()
        }
    }

    func setOffsetFromTop(_ offset: CGFloat, animated: Bool = false) {
        guard let scrollView, let (clip, document) = geometry else { return }
        let maxOffset = max(0, document.frame.height - clip.bounds.height)
        let top = min(max(0, offset), maxOffset)
        let point = NSPoint(x: clip.bounds.minX, y: document.isFlipped ? top : maxOffset - top)
        guard animated else {
            clip.scroll(to: point)
            scrollView.reflectScrolledClipView(clip)
            return
        }
        animating = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            clip.animator().setBoundsOrigin(point)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                scrollView.reflectScrolledClipView(clip)
                self?.animating = false
                if self?.pinned == true { self?.scrollToBottom() }
            }
        }
    }

    /// 답장하기(12-18) — 원글 말풍선을 틀 위쪽 1/3 자리로 올린다. `y` = 그 말풍선의 위 끝(보이는 틀 기준 · 목록 좌표 공간).
    func reveal(rowMinY y: CGFloat, viewportHeight: CGFloat) {
        guard let (clip, document) = geometry else { return }
        let maxOffset = max(0, document.frame.height - clip.bounds.height)
        let current = document.isFlipped ? clip.bounds.minY : maxOffset - clip.bounds.minY
        setOffsetFromTop(current + y - viewportHeight / 3, animated: true)
    }

    func scrollToBottom(animated: Bool = false) {
        setOffsetFromTop(.greatestFiniteMagnitude, animated: animated)
    }
}

/// 글 목록 안에 숨은 1pt 뷰 — 자기를 감싼 스크롤 뷰를 `GroupChatScrollHandle` 에 알리고, 갱신마다 '바닥에 붙임' · 지난 글 바퀴를 넘긴다.
private struct GroupChatScrollProbe: NSViewRepresentable {
    let handle: GroupChatScrollHandle
    let pinned: Bool
    let olderSerial: Int?

    final class ProbeView: NSView {
        var onWindow: ((NSScrollView) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let scrollView = enclosingScrollView { onWindow?(scrollView) }
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateNSView(_ view: ProbeView, context: Context) {
        let handle = handle
        view.onWindow = { handle.attach($0) }
        handle.update(pinned: pinned, olderSerial: olderSerial)
        if let scrollView = view.enclosingScrollView { handle.attach(scrollView) }
    }
}
