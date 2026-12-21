#if os(iOS)
import CheckCore
import PhotosUI
import SwiftUI

/// 그룹 경로 원소 → 화면(지금·메시지 탭 스택이 같은 것을 등록한다).
struct GroupDestinationView: View {
    let destination: GroupDestination
    let groups: GroupsStore
    let router: MobileRouter
    let now: () -> Date
    /// 사람 시트의 차단(메시지 스토어가 차단 관계를 쥔다).
    var messages: MessagesStore?

    var body: some View {
        content.pushedBarFollowsAppScheme()
    }

    @ViewBuilder private var content: some View {
        switch destination {
        case .chat(let groupID):
            GroupChatRoomView(groups: groups, router: router, groupID: groupID, now: now, messageStore: messages)
                .hidesTabBar(for: .conversation)
                .aingChatAccent()
        case .home(let groupID, let opensInvite):
            GroupHomeView(groups: groups, router: router, groupID: groupID, opensInvite: opensInvite, now: now, messages: messages)
        case .settings(let groupID):
            GroupSettingsView(groups: groups, router: router, groupID: groupID, now: now)
        case .members(let groupID, let picksNewOwner, let leavesAfter):
            GroupMembersView(groups: groups, router: router, groupID: groupID, picksNewOwner: picksNewOwner, leavesAfter: leavesAfter,
                             now: now, messages: messages)
        case .find:
            GroupFindView(groups: groups, router: router, now: now)
        case .megaphoneFeed(let groupID):
            if let messages {
                MessagesMegaphoneFeedView(store: messages, groupID: groupID)
            }
        }
    }
}

/// 메시지 탭 맨 위 '그룹 대화방' 묶음(B안 ④). 줄: 둥근 네모 · 이름 · (빗금 종) · 마지막 글 · 시각 · 안 읽은 수(알림 끈 방은 회색).
struct GroupChatListSection: View {
    let rows: [GroupChatRowState]
    let now: Date
    let onOpen: (String) -> Void

    var body: some View {
        Section {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Button { onOpen(row.id) } label: { GroupChatRow(row: row, now: now) }
                    .buttonStyle(.plain)
                    // 〔1.0.25 · '@이름'〕 읽어 주기 꼬리 — 나를 부른 안 읽은 글이 있으면 줄 끝에 '나를 부른 글이 있어요'.
                    .accessibilityValue(Text(GroupsRules.chatRowMentionValue(row) ?? ""))
                    // 〔1.0.26 · 메시지 탭 새 줄〕 1:1 줄과 한 꼴 — 위아래 12(표지 52 + 24 = 76) · 구분선은 글 시작(16 + 52 + 14 = 82).
                    .cardSegmentRow(CardSegmentPosition.of(index: index, count: rows.count),
                                    padding: EdgeInsets(top: MessagesListRowLayout.verticalPadding, leading: MessagesListRowLayout.sidePadding,
                                                        bottom: MessagesListRowLayout.verticalPadding, trailing: MessagesListRowLayout.sidePadding),
                                    dividerLeading: MessagesListRowLayout.dividerLeading(faceSide: GroupChatRow.coverSide))
            }
        } header: {
            // 머리 자리는 목록 줄과 같은 안쪽(화면 20 — '1:1 대화' 머리와 같은 줄 시작).
            GroupListHeader(title: GroupsText.chatSectionTitle, trailing: GroupsText.chatSectionCount(rows.count))
                .textCase(nil)
                .listRowInsets(EdgeInsets(top: 0, leading: MobileTheme.sideMargin, bottom: 0, trailing: MobileTheme.sideMargin))
        }
    }
}

/// 메시지 탭 묶음 머리 — '그룹 대화방 2개' 와 '1:1 대화' 가 같은 모양이다(〔새 디자인 3단계〕 C10 `SectionHeader` — `type13` 600 `label2` ·
/// 오른쪽 글 `type13` `label3Text` · 위 24 아래 8 · 글 시작 = 화면 20).
struct GroupListHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        SectionHeader(title, trailing: trailing.map { .text($0) } ?? .none, padded: true)
    }
}

/// 그룹 대화방 줄(〔1.0.26 · 메시지 탭 새 줄 — 대표 결재 #d_O5VZQj1ukw0m〕 1:1 줄과 한 꼴 — 줄 76 · 값은 `MessagesListRowLayout`):
/// 표지 52 둥근 네모(모서리는 공용 표지 규칙) · 사이 14 · 이름 `type17`(17/600 늘 · 한 줄 말줄임) + (빗금 종 — 사이 6) · 마지막 글 `type15Plain`(15/400)
/// `label3Text`(안 읽은 방만 `label2`) · 오른쪽 열: 시각 `type13Plain` `label3Text` 늘 + 아래 6 '@' · 숫자 배지 20
/// (알림 끈 방은 1.0.25 처럼 조용한 회색 `fill` + `label2` — 파랑 `accentFill` 은 알림 켠 방만. 모바일 디자인 12-17 바로잡음).
/// 'n명'은 목록에서 뺐다(대화방 머리는 그대로) — 읽는 말은 예전 그대로 인원까지 읽는다(`GroupsRules.chatRowAccessibilityText`).
private struct GroupChatRow: View {
    static let coverSide: CGFloat = MessagesListRowLayout.face

    let row: GroupChatRowState
    let now: Date

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let unread = row.unread > 0
        // 〔1.0.25 · F16〕 1:1 목록 줄과 같은 시각(오늘 13:58 · 어제 · 12월 4일 · 지난해 2025. 12. 4.) — 상대 시각('방금' · 'N분 전') 아님.
        let timeText = row.lastAt.map { at in MessagesListRules.timeText(at, now: now) }
        HStack(alignment: .center, spacing: MessagesListRowLayout.faceTextGap) {
            // 표지 모서리는 공용 표지 규칙 그대로(52 → 아잉이 네모 `radiusSmall` 14 · 사진 변 × 0.28) — 따로 박지 않는다.
            GroupBadgeIcon(name: row.name, url: row.photoURL, size: Self.coverSide).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: MessagesListRowLayout.namePreviewGap) {
                HStack(alignment: .center, spacing: MessagesListRowLayout.nameAccessoryGap) {
                    Text(row.name).font(MobileTheme.type17).foregroundStyle(MobileTheme.label).lineLimit(1)
                    if row.muted {
                        Image(systemName: "bell.slash").font(MobileTheme.type15Plain).foregroundStyle(MobileTheme.label3Text)
                            .fixedSize()
                    }
                }
                Text(row.lastLine ?? GroupsText.roomEmpty)
                    .font(MobileTheme.type15Plain)
                    .foregroundStyle(unread ? MobileTheme.label2 : MobileTheme.label3Text)
                    .lineLimit(MessagesListRowLayout.previewLines(accessibilitySize: dynamicTypeSize.isAccessibilitySize))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: MessagesListRowLayout.timeBadgeGap) {
                if let timeText {
                    Text(timeText)
                        .font(MobileTheme.type13Plain).monospacedDigit()
                        .foregroundStyle(MobileTheme.label3Text)
                        .fixedSize()
                }
                if unread || row.mentionsUnread {
                    // 〔1.0.25 · '@이름'〕 나를 부른 안 읽은 글 — 배지 앞 강조색 굵은 '@'(방 알림을 꺼 둔 방에도 · 안드로이드 · 맥과 같다).
                    HStack(alignment: .center, spacing: 4) {
                        if row.mentionsUnread {
                            Text(verbatim: "@").font(MobileTheme.type15Strong).foregroundStyle(MobileTheme.accent)
                        }
                        // 라벤더 칠 위는 잉크(새 디자인 12-08 — 흰 글은 1.78:1). 조용한 방은 `fill` + `label2`(C07).
                        if unread {
                            MessagesCountBadge(text: CountBadgeRule.text(row.unread), muted: row.muted)
                        }
                    }
                }
            }
        }
        .frame(minHeight: Self.coverSide)
        .contentShape(Rectangle())
        // 화면에서 'n명'을 뺐어도 읽는 말은 예전 순서 그대로(이름 · 인원 · 알림 끔 · 시각 · 마지막 글 · 안 읽은 수 — 인계 "보이스오버 한 마디는 지금 그대로").
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: GroupsRules.chatRowAccessibilityText(row, timeText: timeText)))
    }
}

/// 그룹 대화방(B안 ⑤ · MS-05·MS-06): 머리(아이콘 · 이름 · 인원 · 종) · '읽음 표시가 없는 방이에요' · 글 · 쓰기 칸(200자).
struct GroupChatRoomView: View {
    let groups: GroupsStore
    /// 보이는 방을 적는 곳(`visibleGroupChatID` — 그 방의 team_chat 푸시는 앞에서 띄우지 않는다).
    let router: MobileRouter
    let groupID: String
    let now: () -> Date
    /// 사람 시트의 [메시지 보내기] · 차단(메시지 스토어가 차단 관계를 쥔다 — 그룹 화면 사람 시트와 같은 것).
    var messageStore: MessagesStore?

    @State private var draft = ""
    /// 〔1.0.25 · '@이름'〕 쓰기 칸 커서(고르기 목록의 '@검색어'를 찾는다) · 초안과 함께 쥔 고른 사람.
    @State private var selection: TextSelection?
    @State private var mentionDraft = GroupChatMentionDraft()
    @State private var toast: String?
    /// 〔12-06〕 이 화면 인스턴스의 표식 — 같은 방의 새 화면이 옛 화면보다 먼저 서도 '보이는 방'이 지워지지 않게(`MobileRouter.groupChatDidAppear`).
    @State private var visibilityToken = UUID()
    /// 〔1.0.22〕 아잉이 이모티콘 시트(1:1 과 같은 여섯 칸).
    @State private var stickerSheetShown = false
    /// 〔1.0.22〕 보내는 사람 사진을 눌렀다 → 그룹 화면과 같은 사람 시트.
    /// 〔1.0.23〕 보낸 사람 사진을 눌러 연 프로필.
    @State private var person: PersonProfileKey?
    @State private var pickedPhoto: PhotosPickerItem?
    /// 크게 보는 사진.
    @State private var viewing: MessagePhotoAttachment?
    /// 〔1.0.20〕 신고할 글(길게 누르기 → [이 글 신고하기]).
    @State private var reportMessageID: Int64?
    /// 〔1.0.24〕 차단할 사람(말풍선 편집 메뉴 [차단] → 확인 시트 — 1:1 · 프로필과 같은 시트).
    @State private var blockTarget: GroupChatBlockTarget?
    /// 〔1.0.25 · 이모지 반응〕 칩을 길게 눌러 연 누른 사람 시트(글 · 누른 칩).
    @State private var reactionPeople: GroupChatReactionPeopleTarget?
    /// 〔1.0.24 · A46〕 가리거나 다시 보이게 할 글(메뉴 → 확인 창).
    @State private var hideTarget: GroupChatHideTarget?
    /// 〔1.0.27 · A06〕 [지우기] 확인 시트에 띄운 내 글 id.
    @State private var unsendTarget: GroupChatUnsendTarget?
    /// 〔1.0.23 · `ChatAutoLoadRules` ⑥〕 사람이 한 번이라도 끌어 봤다 — 그 뒤에만 위치로 앞 글을 저절로 부른다.
    @State private var userScrolled = false
    /// 〔1.0.23 ③〕 화면 맨 위에 보이는 글(표적은 글 줄 — `scrollTargetLayout`) · 저절로 부를 때 쥔 글(붙은 뒤 그 글을 다시 맨 위에).
    @State private var topVisibleID: Int64?
    @State private var pinnedID: Int64?
    @State private var lastTopDistance: Double = .infinity
    @State private var lastContainerHeight: Double = 0
    /// 〔1.0.24 · '새 글 N개 ↓'〕 바닥 따라가기(1:1 과 같은 규칙) · 본 가장 큰 서버 글 id(`GroupsRules.chatArrival`).
    @State private var follow = MessagesScrollFollow()
    @State private var seenMaxID: Int64?
    /// 〔1.0.24〕 목록의 보이는 높이(빈 곳 누름 칸).
    @State private var visibleHeight: CGFloat = 0
    /// 〔답장〕 원글로 올라가기 부탁(말풍선 안 원글 부분 누름) · 잠깐 밝힌 원글.
    @State private var replyJump: ChatReplyJumpRequest?
    @State private var highlightedID: Int64?
    /// 〔답장〕 [답장]을 누르면 쓰기 칸에 커서를 둔다.
    @FocusState private var composerFocused: Bool

    // 말풍선 길게 누르기 · 얼굴 누르기의 문(한 식에 다 넣으면 iOS 컴파일러가 타입을 못 잰다 — 1.0.24 시뮬레이터 빌드 실측).
    private func reportAction(_ message: GroupChatMessageState) -> (() -> Void)? {
        GroupsRules.canReportMessage(message, canReport: groups.canReport) ? { reportMessageID = message.id } : nil
    }

    private func blockAction(_ message: GroupChatMessageState) -> (() -> Void)? {
        let blocked = messageStore?.hiddenBlockedPeerIDs ?? []
        guard GroupsRules.canBlockSender(message, blockAvailable: messageStore != nil, alreadyBlocked: blocked) else { return nil }
        return { blockTarget = GroupChatBlockTarget(message) }
    }

    /// 〔1.0.24 · A46〕 그룹장 · 부그룹장 [가리기] · [다시 보이기](확인 창을 거친다).
    private func hideAction(_ message: GroupChatMessageState) -> (() -> Void)? {
        groups.canHide(groupID, message) ? { hideTarget = GroupChatHideTarget(messageID: message.id, hiding: true) } : nil
    }

    private func unhideAction(_ message: GroupChatMessageState) -> (() -> Void)? {
        groups.canUnhide(groupID, message) ? { hideTarget = GroupChatHideTarget(messageID: message.id, hiding: false) } : nil
    }

    /// 〔답장〕 메뉴 맨 위 [답장] — 문 · 서버에 닿은 글 · 지운 · 가린 글 아님(`GroupsStore.canReply`). 띠를 걸고 쓰기 칸에 커서.
    private func replyAction(_ message: GroupChatMessageState) -> (() -> Void)? {
        groups.canReply(message) ? { groups.beginReply(groupID, message) } : nil
    }

    /// 〔1.0.27 · A06〕 내 글 10분 안 [지우기](확인 시트를 거친다). 문 · 내 글 · 서버 글 · 10분은 `GroupsStore.canUnsend`.
    private func unsendAction(_ message: GroupChatMessageState) -> (() -> Void)? {
        groups.canUnsend(message, now: now()) ? { unsendTarget = GroupChatUnsendTarget(messageID: message.id) } : nil
    }

    /// 〔1.0.25 · 이모지 반응〕 칩 · 고르개 누르기 — 달 수 있는 글이고 그 글 왕복이 없을 때만(nil = 칩은 그리되 누를 수 없음 · 메뉴 없음).
    private func reactAction(_ message: GroupChatMessageState) -> ((ChatReactionKind) -> Void)? {
        guard groups.canReact(message), !groups.reactingMessageIDs.contains(message.id) else { return nil }
        return { kind in Task { await groups.react(groupID, messageID: message.id, kind: kind) } }
    }

    /// 〔1.0.25 · 이모지 반응〕 칩 길게 누르기 → 누른 사람(문이 열렸고 서버 글일 때만).
    private func reactionPeopleAction(_ message: GroupChatMessageState) -> ((ChatReactionKind) -> Void)? {
        guard groups.reactOpen, message.id > 0, !message.isPending else { return nil }
        return { kind in reactionPeople = GroupChatReactionPeopleTarget(messageID: message.id, kind: kind) }
    }

    /// 〔1.0.25 · '@이름'〕 칠한 이름 → 그 사람 프로필(얼굴 · 별명 누르기와 같은 시트 — 그룹을 나간 사람은 그룹 밖 카드).
    private var openMentionAction: (String, String) -> Void {
        { userID, name in person = PersonProfileKey(userID: userID, fallbackName: name, groupID: groupID, origin: .groupChat) }
    }

    private func openSenderAction(_ message: GroupChatMessageState) -> (() -> Void)? {
        guard let id = message.senderID else { return nil }
        return { person = PersonProfileKey(userID: id, fallbackName: GroupsRules.senderLabel(message), groupID: groupID, origin: .groupChat) }
    }

    var body: some View {
        let row = groups.chatRow(groupID)
        let messages = groups.roomMessages[groupID] ?? []
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        // 〔1.0.23 · 대표 12-05〕 '앞 글 더 보기' 단추는 없다 — 위로 끌어 올려 멈추면 저절로 받는다(아래 `onScrollPhaseChange`).
                        // 맨 위 줄은 실패([다시 시도]) · 끝일 때만 선다(1:1 과 같은 부품 · 같은 글). 받는 중은 떠 있는 표시(`overlay`).
                        if ChatAutoLoadRules.showsInlineRow(groups.olderRowState(groupID)), let older = groups.olderRowState(groupID) {
                            MessagesOlderRow(state: older) { Task { await groups.loadOlder(groupID) } }
                                .padding(.top, 8)
                        }
                        // 〔새 디자인 3단계 · SCREENS §3 방 맨 위 안내〕 가운데 한 줄 `type12` 500 `label2` — 알약 없음.
                        Text(GroupsText.noReadReceipts)
                            .font(MobileTheme.type12Regular).foregroundStyle(MobileTheme.label2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, MobileTheme.sideMargin)
                            .padding(.top, 8).padding(.bottom, 4)
                        // 〔1.0.24 · F07〕 첫 쪽을 못 받았으면 '아직 글이 없어요'가 아니라 실패 줄 + [다시 시도](받는 중이면 도는 표시).
                        switch groups.roomFirstState(groupID) {
                        case .loading:
                            LoadingRow().padding(.top, 40)
                        case .failed:
                            LoadFailureRow(GroupsText.roomLoadFailed) { Task { await groups.loadRoom(groupID, markRead: true) } }
                                .padding(.horizontal, MobileTheme.sideMargin).padding(.top, 40)
                        case .empty:
                            Text(GroupsText.roomEmpty).font(.subheadline).foregroundStyle(MobileTheme.label2).padding(.top, 40)
                        case .shown:
                            EmptyView()
                        }
                        // 〔1.0.22〕 카톡처럼: 남의 말 묶음의 첫 말에만 사진 · 별명, 같은 분 묶음의 마지막 말에만 시각(공용 `GroupChatRuns` — 맥과 한 벌).
                        let lines = GroupsRules.chatMarks(messages)
                        // 〔1.0.23 ③〕 글 줄만 스크롤 표적이다 — 화면 맨 위 글을 재어, 앞 글이 붙은 뒤 그 글로 돌아간다.
                        LazyVStack(spacing: 0) {
                            ForEach(Array(zip(messages, lines)), id: \.0.id) { message, line in
                                GroupChatBubble(message: message, line: line, now: now(), photos: groups.photoContext,
                                                onOpenPhoto: { viewing = $0 },
                                                onResend: { Task { await groups.resend(groupID, localID: message.id) } },
                                                onReport: reportAction(message),
                                                onOpenSender: openSenderAction(message),
                                                format: groups.chatFormat,
                                                onBlock: blockAction(message),
                                                onHide: hideAction(message),
                                                onUnhide: unhideAction(message),
                                                onOpenMention: openMentionAction,
                                                onPickReaction: reactAction(message),
                                                onShowReactionPeople: reactionPeopleAction(message),
                                                isUnsent: GroupsStore.isUnsentPlaceholder(message),
                                                onUnsend: unsendAction(message),
                                                onStartReply: replyAction(message),
                                                onJumpToReply: { replyJump = ChatReplyJumpRequest(reply: $0) })
                                .chatReplyHighlight(highlightedID == message.id)
                                .padding(.top, line.startsRun ? 12 : 3)
                                .id(message.id)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, 12)
                    // 〔1.0.24 · 대표 #72E864D8〕 빈 곳 누르면 키보드 내림(짧은 방은 지금처럼 위에 붙는다).
                    .chatEmptySpaceDismissesKeyboard(minHeight: visibleHeight, alignment: .top)
                }
                // 처음엔 맨 아래(최근 글)부터.
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                // 〔1.0.24〕 아래로 끌면 키보드가 손을 따라 내려간다(1:1 과 같다).
                .scrollDismissesKeyboard(.interactively)
                .onScrollTargetVisibilityChange(idType: Int64.self, threshold: 0.5) { visible in
                    topVisibleID = visible.first
                }
                .overlay(alignment: .top) {
                    if groups.olderRowState(groupID) == .loading { ChatOlderLoadingBadge() }
                }
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting, !userScrolled { userScrolled = true }
                    // 〔1.0.23 ②〕 멈춘 그 자리가 맨 위에서 한 화면 안이면 그 위 한 쪽을 저절로(1:1 과 같은 규칙 — 멈출 때만 본다).
                    guard phase == .idle,
                          ChatAutoLoadRules.shouldLoad(canLoad: groups.canAutoLoadOlder(groupID), userScrolled: userScrolled, scrollIdle: true,
                                                       distanceToTop: lastTopDistance, containerHeight: lastContainerHeight)
                    else { return }
                    pinnedID = topVisibleID ?? messages.first?.id
                    Task {
                        await groups.loadOlder(groupID)
                        // 실패면 쥔 글을 놓는다(붙은 게 없다) — 붙었으면 아래 `onChange(of: messages.first?.id)` 가 쓴다.
                        if groups.olderRowState(groupID) == .failed { pinnedID = nil }
                    }
                }
                .onScrollGeometryChange(for: GroupChatScrollMeasure.self) { geometry in
                    GroupChatScrollMeasure(distanceToTop: geometry.contentOffset.y + geometry.contentInsets.top,
                                           containerHeight: geometry.containerSize.height,
                                           contentHeight: geometry.contentSize.height,
                                           distanceToBottom: geometry.contentSize.height + geometry.contentInsets.bottom - geometry.visibleRect.maxY,
                                           bottomInset: geometry.contentInsets.bottom,
                                           topInset: geometry.contentInsets.top)
                } action: { old, new in
                    visibleHeight = max(0, new.containerHeight - new.topInset - new.bottomInset)
                    lastTopDistance = new.distanceToTop
                    lastContainerHeight = new.containerHeight
                    // 〔1.0.24〕 1:1 과 같은 바닥 판정 — 키보드 · 쓰기 칸으로 틀이 줄어든 것은 '올림'이 아니다(바닥에서 보던 사람은 바닥에 둔다).
                    let viewportChanged = abs(old.containerHeight - new.containerHeight) > 0.5 || abs(old.bottomInset - new.bottomInset) > 0.5
                    follow.measured(contentHeight: new.contentHeight, distanceToBottom: new.distanceToBottom, viewportChanged: viewportChanged)
                    if viewportChanged, follow.isNearBottom, let last = messages.last {
                        Task { @MainActor in
                            await Task.yield()
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                // 〔1.0.23 ③〕 앞 글이 위에 붙었다 — 부를 때 화면 맨 위에 있던 글을 다시 맨 위에 둔다(1:1 과 같은 방법 · 같은 까닭).
                .onChange(of: messages.first?.id) { _, _ in
                    guard let pinned = pinnedID else { return }
                    pinnedID = nil
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { proxy.scrollTo(pinned, anchor: .top) }
                }
                .onAppear {
                    seenMaxID = GroupChatTail(messages).maxServerID
                    if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
                // 〔1.0.24 · 대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게"〕 끝이 바뀌면(1.0.23 부터 끝 글만 본다)
                // 맨 밑에서 보던 중이거나 내 글이 섞였으면 따라 내려가고, 올려 읽는 중이면 자리를 지키고 '새 글 N개 ↓' 만 띄운다.
                .onChange(of: GroupChatTail(messages)) { old, new in
                    let result = GroupsRules.chatArrival(messages, seenMaxID: seenMaxID, lastChanged: old.lastID != new.lastID)
                    seenMaxID = result.seenMaxID
                    guard let last = messages.last else { return }
                    if result.jumps {
                        follow.jumpedToBottom()
                        proxy.scrollTo(last.id, anchor: .bottom)
                    } else if result.arrival.count > 0 || result.arrival.anyMine,
                              follow.lastItemChanged(isMine: result.arrival.anyMine, arrived: result.arrival.count) {
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                .overlay(alignment: .bottom) {
                    if follow.showsNewMessageButton {
                        ChatNewMessagesButton(count: follow.unseenCount) {
                            follow.jumpedToBottom()
                            if let last = messages.last { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(last.id, anchor: .bottom) } }
                        }
                    }
                }
                // 〔답장〕 원글 부분을 눌렀다 — 불러온 글에 있으면(없으면 앞 쪽을 상한까지 불러 보고) 그 글로 올라가 약 1초 밝힌다.
                // 원글이 사라졌거나 볼 수 없으면 움직이지 않는다.
                .onChange(of: replyJump) { _, request in
                    guard let request else { return }
                    Task { @MainActor in
                        guard let id = await groups.revealReplyOriginal(groupID, reply: request.reply), replyJump == request else { return }
                        await Task.yield()
                        withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
                        highlightedID = id
                        try? await Task.sleep(for: .seconds(ChatReplyRules.highlightSeconds))
                        if highlightedID == id { highlightedID = nil }
                    }
                }
            }
            // 〔1.0.28 맑은 유리 A〕 쓰기 줄 · 부르기 목록을 목록 아래 칸이 아니라 바닥 안쪽 여백(1:1 과 같은 길)에 둔다:
            // iOS 26 은 바닥 띠가 없어 글이 떠 있는 유리 알약 · 부르기 카드 밑으로 지나간다. iOS 18 은 띠가 불투명이라 보이는 것이 지금과 같다.
            // 바닥 판정 · 새 글 단추는 이미 안쪽 여백을 센다(`GroupChatScrollMeasure.bottomInset` · 위 `overlay` 는 여백 안에 선다).
            // iOS 26 은 `safeAreaBar`(알약 밑 틈에 시스템 아래 흐림) · iOS 18 은 `safeAreaInset`(`liquidGlassBottomBar`).
            .liquidGlassBottomBar {
                VStack(spacing: 0) {
                    mentionPicker
                    composer
                }
                // iOS 18: 부르기 목록 둘레도 지금처럼 화면 바탕(글이 비치지 않게).
                .background { if !LiquidGlass.isAvailable { MobileTheme.background.ignoresSafeArea(edges: .bottom) } }
            }
        }
        .background(MobileTheme.background)
        .onAppear {
            router.groupChatDidAppear(groupID, token: visibilityToken)
            #if DEBUG
            if let seed = MobileDemoGroups.roomDraft(isDemo: messageStore?.context.isDemo == true), draft.isEmpty {
                draft = seed
                selection = TextSelection(insertionPoint: seed.endIndex)
            }
            if messageStore?.context.isDemo == true, MobileDemoGroups.reactionsScene() == "people" {
                reactionPeople = GroupChatReactionPeopleTarget(messageID: 1, kind: .heart)
            }
            // 〔1.0.27〕 캡처 전용 — [지우기] 확인 시트 · 답장 띠.
            if messageStore?.context.isDemo == true, let scene = MobileDemoGroups.scene1027() {
                if scene == "unsend-confirm" { unsendTarget = GroupChatUnsendTarget(messageID: 11) }
                if scene == "reply-strip", let original = groups.roomMessages[groupID]?.first(where: { $0.id == 1 }) {
                    groups.beginReply(groupID, original)
                }
            }
            #endif
        }
        // 방을 열면 최근 글을 서버에서 읽고 읽음으로 둔다(데모면 읽기 함수가 대화방 글을 주지 않아 픽스처 그대로).
        .task(id: groupID) { await groups.loadRoom(groupID, markRead: true) }
        .onDisappear {
            router.groupChatDidDisappear(token: visibilityToken)
            groups.mentionRoomLeft(groupID)
            if groups.photoDraft?.groupID == groupID { groups.cancelPhotoDraft() }
        }
        .sheet(item: $person) { key in
            GroupPersonSheet(groups: groups, key: key, messages: messageStore, router: router, now: now)
        }
        .sheet(isPresented: $stickerSheetShown) {
            // 이모티콘은 글 한 통(`[아잉:기쁨]`)으로 나간다 — 1:1 과 같은 전선, 서버는 손대지 않는다. 쓰던 글(초안)은 건드리지 않는다.
            GroupChatStickerSheet { sticker in groups.sendSticker(groupID, sticker, now: now()) }
        }
        .sheet(item: $reactionPeople) { target in
            ChatReactionPeopleSheet(focus: target.kind) {
                await groups.reactionPeople(groupID, messageID: target.messageID, focus: target.kind)
            }
        }
        .sheet(item: $blockTarget) { target in
            MessagesBlockConfirmSheet(
                peerName: target.name,
                onConfirm: {
                    blockTarget = nil
                    messageStore?.blockPeer(target.userID)
                },
                onClose: { blockTarget = nil }
            )
        }
        // 〔새 디자인 §10 · C20〕 가리기 · 다시 보이기 확인 = 아래 확인 시트(가리기 = 빨강 · 다시 보이기 = 주 단추). 문구 · 결과 그대로.
        .sheet(item: $hideTarget) { target in
            AingConfirmSheet(
                title: target.hiding ? GroupsText.hideConfirmTitle : GroupsText.unhideConfirmTitle,
                message: target.hiding ? GroupsText.hideConfirmBody : GroupsText.unhideConfirmBody,
                confirmTitle: target.hiding ? GroupsText.hideAction : GroupsText.unhideAction,
                cancelTitle: GroupsText.cancel,
                destructive: target.hiding,
                onConfirm: {
                    hideTarget = nil
                    Task { await groups.setMessageHidden(groupID, messageID: target.messageID, hidden: target.hiding) }
                },
                onCancel: { hideTarget = nil }
            )
        }
        // 〔1.0.27 · A06〕 [지우기] 확인 — 가리기 확인과 같은 아래 시트(빨강 단추). 결과 한 줄은 방 토스트.
        .sheet(item: $unsendTarget) { target in
            AingConfirmSheet(
                title: ChatUnsendText.confirmTitle,
                message: ChatUnsendText.confirmBodyGroup,
                confirmTitle: ChatUnsendText.action,
                cancelTitle: ChatUnsendText.cancel,
                destructive: true,
                onConfirm: {
                    unsendTarget = nil
                    Task { await groups.unsend(groupID, messageID: target.messageID) }
                },
                onCancel: { unsendTarget = nil }
            )
        }
        .sheet(isPresented: Binding(get: { reportMessageID != nil }, set: { if !$0 { reportMessageID = nil } })) {
            if let id = reportMessageID {
                GroupReportSheet(groups: groups, target: .chatMessage(groupID: groupID, messageID: id))
            }
        }
        // 고른 사진 미리 보기(설명 = 쓰기 칸의 글) · 크게 보기.
        .sheet(item: Binding(get: { groups.photoDraft.flatMap { $0.groupID == groupID ? $0 : nil } },
                             set: { if $0 == nil { groups.cancelPhotoDraft() } })) { photo in
            GroupChatPhotoPreviewSheet(groups: groups, photo: photo, caption: draft) {
                Task {
                    if await groups.sendPhotoDraft(groupID: groupID, caption: draft, now: now()) {
                        draft = ""
                        mentionDraft.clear()
                    }
                }
            }
        }
        .fullScreenCover(item: $viewing) { photo in
            if let context = groups.photoContext {
                MessagesPhotoViewer(photo: photo, context: context) { viewing = nil }
            }
        }
        .groupToast(groups)
        .overlay(alignment: .top) {
            if let toast {
                // 〔새 디자인 §10 · C21〕 검은 알약 → 공용 토스트(1:1 대화방과 같은 위 자리).
                AingToast(toast)
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // 〔새 디자인 3단계 · SCREENS §3 그룹 대화방 머리〕 1:1 머리와 같은 꼴: 표지 32 + 이름 `type15` 600 + 'n명' `type12` `label2` ·
            // 오른쪽 종 · ⋯ 는 `label` 기호(시스템 파랑 · 강조색 금지).
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    GroupBadgeIcon(name: row?.name ?? "", url: row?.photoURL, size: 32).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row?.name ?? "").font(MobileTheme.type15Strong).foregroundStyle(MobileTheme.label).lineLimit(1)
                        Text(GroupsText.roomSubtitle(memberCount: row?.memberCount ?? 0))
                            .font(MobileTheme.type12Regular).foregroundStyle(MobileTheme.label2).lineLimit(1)
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard let muted = groups.toggleRoomMute(groupID) else { return }
                    show(muted ? GroupsText.roomMuted : GroupsText.roomUnmuted)
                } label: {
                    Image(systemName: (row?.muted ?? false) ? "bell.slash" : "bell")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle((row?.muted ?? false) ? MobileTheme.label3 : MobileTheme.label)
                }
                .tint(MobileTheme.label)
                .accessibilityLabel((row?.muted ?? false) ? "이 방 알림 켜기" : "이 방 알림 끄기")
            }
            ToolbarItem(placement: .topBarTrailing) {
                // 대화방 ⋯ — '그룹 화면'(명세 3 들어오는 길 넷째).
                Menu {
                    Button(GroupsText.groupScreen, systemImage: "person.3") {
                        router.push(GroupDestination.home(groupID: groupID), on: router.selectedTab)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(MobileTheme.label)
                }
                .tint(MobileTheme.label)
                .accessibilityLabel("대화방 메뉴")
            }
        }
    }

    /// 〔새 디자인 3단계 · C22〕 1:1 쓰기 줄과 한 꼴: 띠 바탕 = 화면 바탕 · 앞 부속 둘(사진 22 `label2` · 아잉이) · 칸(`surface` + 1pt `stroke` ·
    /// 모서리 18 · 최소 44) 안 오른쪽 보내기 원 32(켜짐 `accentFill` + 잉크 화살표 · 꺼짐 `fill` + `label3`) · 넘치면 칸 테 `danger`.
    /// 보내기 · 되돌리기 · 글자 수 제한(`GroupsText.messageLimit`) 판정은 그대로.
    private var composer: some View {
        let blank = draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let overflowing = draft.count > GroupsText.messageLimit
        let canSend = !blank && !overflowing
        let fieldShape = RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)
        let glass = LiquidGlass.isAvailable
        return VStack(alignment: .leading, spacing: 6) {
            // 〔답장 · 대표 #d_dOJcVk1DWG3P〕 쓰기 칸 바로 위 띠(1:1 과 같은 부품) — ✕ 는 띠만 내린다(쓰던 글은 그대로).
            // 〔1.0.28 맑은 유리 A〕 iOS 26 은 유리 알약 **안** 위쪽(`glassComposerRow`).
            if !glass, let reply = groups.replyDraft(groupID) {
                ChatReplyStrip(reply: reply) { groups.cancelReply(groupID) }
            }
            if glass {
                glassComposerRow(canSend: canSend, blank: blank, overflowing: overflowing)
            } else {
                composerRow(canSend: canSend, blank: blank, overflowing: overflowing, fieldShape: fieldShape)
            }
        }
        .padding(.horizontal, MobileTheme.sideMargin).padding(.top, 6).padding(.bottom, 8)
        // 〔1.0.28 맑은 유리 A〕 iOS 26 은 바닥 바탕 띠를 깔지 않는다(1:1 과 같다).
        .background { if !glass { MobileTheme.background.ignoresSafeArea(edges: .bottom) } }
        // 〔답장〕 [답장]을 누르면 덮개가 닫힌 뒤 쓰기 칸에 커서를 둔다(키보드가 올라온다).
        .task(id: groups.replyFocusSerial) {
            guard groups.replyFocusSerial > 0, groups.replyDraft(groupID) != nil else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            composerFocused = true
        }
    }

    /// 쓰기 줄(사진 · 아잉이 · 칸 + 보내기) — iOS 18(지금 모양).
    private func composerRow(canSend: Bool, blank: Bool, overflowing: Bool, fieldShape: RoundedRectangle) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            photoPicker(glass: false)
            stickerButton
            HStack(alignment: .bottom, spacing: 0) {
                textField(glass: false)
                sendButton(canSend: canSend, blank: blank, overflowing: overflowing)
            }
            .frame(minHeight: AingButtonMetrics.minimumTarget)
            .background(fieldShape.fill(MobileTheme.surface))
            .overlay(fieldShape.strokeBorder(overflowing ? MobileTheme.danger : MobileTheme.stroke, lineWidth: 1))
        }
    }

    /// 〔1.0.28 맑은 유리 A · iOS 26〕 1:1 과 같은 떠 있는 유리 알약 하나: [사진 '+' | 칸 | 아잉이 | 보내기] — 안쪽 좌우 4 · 위아래 2 · 모서리 26.
    /// 단추는 그룹 방에 지금 있는 것 그대로(더하거나 빼지 않는다). 답장 띠는 알약 안 위쪽 · 부르기 목록은 알약 위에 따로 떠 있는 유리 카드.
    private func glassComposerRow(canSend: Bool, blank: Bool, overflowing: Bool) -> some View {
        let pill = RoundedRectangle(cornerRadius: MessagesComposerView.glassPillRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            if let reply = groups.replyDraft(groupID) {
                ChatReplyStrip(reply: reply) { groups.cancelReply(groupID) }
                    .padding(.leading, 8)
                    .padding(.top, 4)
            }
            HStack(alignment: .bottom, spacing: 0) {
                photoPicker(glass: true)
                textField(glass: true)
                stickerButton
                sendButton(canSend: canSend, blank: blank, overflowing: overflowing)
            }
            .frame(minHeight: AingButtonMetrics.minimumTarget)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .liquidGlass(in: pill) { pill.fill(MobileTheme.surface) }
        .overlay { if overflowing { pill.strokeBorder(MobileTheme.danger, lineWidth: 1).allowsHitTesting(false) } }
    }

    /// 사진(두 꼴 같이). 〔1.0.28 맑은 유리 A〕 유리 알약 안에서는 기호 `plus` 20 medium — 동작 · 접근성 이름('사진')은 그대로.
    private func photoPicker(glass: Bool) -> some View {
        // 사진(MS-02 '사진은 누구나'): 시스템 사진 고르기 → 줄인 뒤 미리 보기 시트(사진 권한을 묻지 않는다).
        PhotosPicker(selection: $pickedPhoto, matching: .images) {
            Group {
                if groups.photoPreparing {
                    ProgressView()
                } else {
                    Image(systemName: glass ? "plus" : "photo").font(.system(size: glass ? 20 : 22, weight: glass ? .medium : .regular))
                        .foregroundStyle(groups.isSendingPhoto ? MobileTheme.label3 : MobileTheme.label2)
                }
            }
            .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(groups.isSendingPhoto)
        .accessibilityLabel(Text(MessagePhotoText.buttonHelp))
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task { @MainActor in
                let data = try? await item.loadTransferable(type: Data.self)
                pickedPhoto = nil
                // 못 읽었으면(아이클라우드에서 못 받음 등) 빈 자료로 넘겨 '사진을 읽지 못했어요'를 세운다.
                groups.preparePhoto(data: data ?? Data(), groupID: groupID)
            }
        }
    }

    private var stickerButton: some View {
        // 〔1.0.22 · 대표 #d_BsLT4asPOLPq〕 아잉이 이모티콘 — 1:1 과 같은 단추 그림(못 찾으면 SF 얼굴).
        Button { stickerSheetShown = true } label: {
            Group {
                if let art = AingStickerArt.image(.joy) {
                    art.resizable().interpolation(.high).scaledToFit()
                } else {
                    Image(systemName: "face.smiling").font(.title3).foregroundStyle(MobileTheme.label2)
                }
            }
            .frame(width: 28, height: 28)
            .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(AingStickerText.buttonLabel))
    }

    private func textField(glass: Bool) -> some View {
        TextField(GroupsText.composerPlaceholder, text: $draft, selection: $selection, axis: .vertical)
            .lineLimit(1...4)
            .font(.body)
            .focused($composerFocused)
            .padding(.leading, glass ? 4 : 14).padding(.trailing, 4).padding(.vertical, 11)
            .onChange(of: draft) { _, text in
                if text.isEmpty { mentionDraft.clear() }
            }
            .onChange(of: mentionQuery != nil) { _, active in
                // 방에 들어와 처음 '@' 를 쳤다 — 명단(그룹 현황)을 이번 방문에 한 번 새로 읽고, 차단 목록이 없으면 받는다.
                guard active else { return }
                groups.mentionRosterWanted(groupID)
                messageStore?.loadBlocks()
            }
    }

    private func sendButton(canSend: Bool, blank: Bool, overflowing: Bool) -> some View {
        Button {
            let text = draft
            let picked = mentionDraft.picked
            draft = ""
            mentionDraft.clear()
            Task {
                // 보내지 못했으면(너무 긴 글 · 서버 '10명까지') 글과 고른 사람이 쓰기 칸으로 돌아온다 — 그사이 새로 쓴 글은 덮지 않는다.
                if !(await groups.send(groupID, text: text, mentions: picked, now: now())), draft.isEmpty {
                    draft = text
                    mentionDraft.restore(picked)
                }
            }
        } label: {
            Image(systemName: "arrow.up")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(canSend ? MobileTheme.onChatAccentFill : MobileTheme.label3)
                .frame(width: 32, height: 32)
                .background(Circle().fill(canSend ? MobileTheme.chatAccentFill : MobileTheme.fill))
                .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(blank || overflowing)
        .accessibilityLabel("보내기")
    }

    // MARK: 〔1.0.25 · '@이름'〕 고르기 목록

    /// 쓰기 칸 커서(UTF-16). 고른 구간이면 그 끝. 칸을 아직 안 눌렀으면 nil.
    private var cursorUTF16: Int? {
        guard let selection else { return nil }
        switch selection.indices {
        case .selection(let range):
            // 칸의 자리가 지금 글 밖이면(앞 글의 자리) 목록 없음 — 그대로 세면 앱이 멈춘다(`GroupChatMentionDraft.cursorUTF16`).
            return GroupChatMentionDraft.cursorUTF16(range.upperBound, in: draft)
        case .multiSelection:
            return nil
        @unknown default:
            return nil
        }
    }

    /// 지금 띄울 '@검색어'(nil = 목록 없음).
    private var mentionQuery: GroupChatMentionQuery? {
        mentionDraft.query(text: draft, cursor: cursorUTF16)
    }

    /// 입력줄 바로 위 고르기 상자(안드로이드 판 13 · 맥 0.4.5 와 같은 모양) — 맞는 사람이 없으면 서지 않는다.
    @ViewBuilder private var mentionPicker: some View {
        if let query = mentionQuery {
            let excluded = GroupsRules.mentionExcluded(hidden: messageStore?.hiddenBlockedPeerIDs ?? [], blocked: messageStore?.blockedPeople ?? [])
            let candidates = groups.mentionCandidates(groupID, query: query.text, excluded: excluded)
            if !candidates.isEmpty {
                GroupChatMentionPicker(candidates: candidates, full: mentionDraft.isFull(text: draft),
                                       canPick: { mentionDraft.canPick($0, text: draft) }) { candidate in
                    pickMention(candidate, query: query)
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.bottom, 6)
                .transition(.opacity)
            }
        }
    }

    private func pickMention(_ candidate: GroupChatMentionCandidate, query: GroupChatMentionQuery) {
        guard let result = mentionDraft.pick(candidate, query: query, text: draft) else {
            show(GroupChatMentionText.tooMany)
            return
        }
        draft = result.text
        selection = TextSelection(insertionPoint: String.Index(utf16Offset: result.cursor, in: result.text))
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

/// 〔1.0.25 · '@이름' — 대표 #d_KTgASmLvh9MM〕 쓰기 칸 바로 위 고르기 상자(안드로이드 판 13 · 맥 0.4.5 와 같은 모양):
/// 모서리 18 · 줄 44(얼굴 28 + 별명 15/중간 굵기) · 4줄까지 보이고 넘치면 끌어 본다. 10명이 차면 맨 위 안내 한 줄 + 아직 안 부른 사람 줄은 흐리게(누를 수 없음).
/// 〔새 디자인 SCREENS §3 멘션 · TOKENS §5〕 바탕 = 떠 있는 작은 유리(`FloatingGlassBackground` — 결 테 포함) · 얼굴 28 → 32(C19 계단) ·
/// 별명 `type15` 500 · 안내 `type13` `label2`. 줄 높이 · 보이는 줄 수 · 흐림 규칙은 그대로.
struct GroupChatMentionPicker: View {
    let candidates: [GroupChatMentionCandidate]
    let full: Bool
    let canPick: (String) -> Bool
    let onPick: (GroupChatMentionCandidate) -> Void

    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 44
    static let visibleRows = 4
    static let cornerRadius: CGFloat = 18

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if full {
                Text(GroupChatMentionText.tooMany)
                    .font(MobileTheme.type13).foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 4)
            }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(candidates) { candidate in
                        row(candidate)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: CGFloat(min(candidates.count, Self.visibleRows)) * rowHeight)
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        // 〔1.0.28 맑은 유리 A〕 iOS 26 은 알약 위에 따로 떠 있는 유리 둥근 카드(띠 공지와 같은 유리) — iOS 18 은 지금 작은 유리.
        .liquidGlass(in: RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)) {
            FloatingGlassBackground(shape: RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        }
    }

    private func row(_ candidate: GroupChatMentionCandidate) -> some View {
        let enabled = canPick(candidate.userID)
        return Button { onPick(candidate) } label: {
            HStack(spacing: 10) {
                PersonAvatar(name: candidate.name, colorSeed: candidate.userID, url: GroupsServerMapping.avatarURL(candidate.avatarURL),
                             userID: candidate.userID, size: 32, scalesWithText: false, characterHint: candidate.character, cachesPhoto: true)
                    .accessibilityHidden(true)
                Text(candidate.name).font(MobileTheme.type15).foregroundStyle(MobileTheme.label).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(height: rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// 〔1.0.25 · 이모지 반응〕 누른 사람 시트의 대상(글 · 길게 누른 칩).
private struct GroupChatReactionPeopleTarget: Identifiable {
    let messageID: Int64
    let kind: ChatReactionKind
    var id: String { "\(messageID)#\(kind.rawValue)" }
}

/// 〔1.0.24 · A46〕 [가리기] · [다시 보이기] 확인 창이 다룰 글.
/// 〔1.0.27 · A06〕 [지우기] 확인 시트 표적.
private struct GroupChatUnsendTarget: Equatable, Identifiable {
    var id: Int64 { messageID }
    let messageID: Int64
}

private struct GroupChatHideTarget: Equatable, Identifiable {
    var id: Int64 { messageID }
    let messageID: Int64
    /// true 가리기 · false 다시 보이기.
    let hiding: Bool
}

/// 〔1.0.24〕 말풍선 [차단]이 고른 사람(확인 시트의 이름 · 차단할 id).
private struct GroupChatBlockTarget: Identifiable {
    let userID: String
    let name: String
    var id: String { userID }

    init?(_ message: GroupChatMessageState) {
        guard let sender = message.senderID else { return nil }
        userID = sender
        name = GroupsRules.senderLabel(message)
    }
}

private struct GroupChatBubble: View {
    /// 보내는 사람 사진 한 변(pt). 이어진 말은 이만큼 들여 줄을 맞춘다 — 글자 크기를 따라 키우지 않는다(들여쓰기와 어긋나지 않게).
    static let avatarSide: CGFloat = 36

    let message: GroupChatMessageState
    let line: GroupChatRunMark
    let now: Date
    var photos: MessagesPhotoBubbleContext?
    var onOpenPhoto: (MessagePhotoAttachment) -> Void = { _ in }
    var onResend: () -> Void = {}
    /// 남의 글 길게 누르기 [이 글 신고하기](nil = 세우지 않음 — 내 글 · 보내는 중 · 가린 글 · 신고 문 닫힘).
    var onReport: (() -> Void)? = nil
    /// 사진을 누르면 사람 시트(nil = 탈퇴 · 모름 — 누를 수 없음).
    var onOpenSender: (() -> Void)? = nil
    /// 〔1.0.24〕 꾸밈 폭(서버 스위치 — `GroupsStore.chatFormat`). 링크 · 고르기 · 복사는 폭과 상관없다.
    var format: ChatMarkdownFormat = .linksOnly
    /// 〔1.0.24〕 남의 글 편집 메뉴 [차단](nil = 세우지 않음).
    var onBlock: (() -> Void)? = nil
    /// 〔1.0.24 · A46〕 그룹장 · 부그룹장 [가리기](글 · 이모티콘 · 사진) · [다시 보이기](그룹장이 가린 자리표). nil = 세우지 않음.
    var onHide: (() -> Void)? = nil
    var onUnhide: (() -> Void)? = nil
    /// 〔1.0.25 · '@이름'〕 칠한 이름을 눌렀다(사람 id · 프로필이 아직 이름을 모를 때 쓸 이름 — 본문 글자 그대로). nil = 이름 누름 없음.
    var onOpenMention: ((_ userID: String, _ fallbackName: String) -> Void)? = nil
    /// 〔1.0.25 · 이모지 반응〕 칩 · 고르개 누르기(nil = 누를 수 없음 — 칩은 그대로 그린다 · 메뉴 [반응 달기] 없음).
    var onPickReaction: ((ChatReactionKind) -> Void)? = nil
    /// 〔1.0.25 · 이모지 반응〕 칩 길게 누르기 → 누른 사람(그룹만).
    var onShowReactionPeople: ((ChatReactionKind) -> Void)? = nil

    /// 〔1.0.27 · A06〕 지운 글 자리표(본문이 정확히 '지운 글이에요' — `GroupsStore.isUnsentPlaceholder`).
    var isUnsent = false
    /// 〔1.0.27 · A06〕 [지우기] — 확인 시트를 연다(내 글 · 10분 안 · 문 열림). nil = 줄 없음.
    var onUnsend: (() -> Void)? = nil
    /// 〔답장〕 메뉴 맨 위 [답장](nil = 줄 없음 — 문 닫힘 · 보내는 중 · 가린 글 · 지운 글).
    var onStartReply: (() -> Void)? = nil
    /// 〔답장〕 말풍선 안 원글 부분 누름 → 원글로 올라가기.
    var onJumpToReply: ((ChatReplyTo) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// 〔1.0.27 · A06〕 말풍선 꾹 누르기 덮개(루트가 쥔다).
    @Environment(ChatPressPresenter.self) private var press: ChatPressPresenter?
    /// 말풍선의 화면 좌표(덮개가 같은 자리에 떠오른다).
    @State private var bubbleFrame: CGRect = .zero

    /// 〔새 디자인 3단계 · SCREENS §3 말풍선〕 반대쪽 최소 여백 — 1:1 과 같은 64(큰 글자 24).
    private var oppositeInset: CGFloat { dynamicTypeSize.isAccessibilitySize ? 24 : 64 }

    var body: some View {
        if message.isMine { mine } else { theirs }
    }

    /// 내 말: 오른쪽 · 사진 없음(지금처럼). 시각은 같은 분 묶음의 마지막에만, 실패면 느낌표가 그 자리.
    private var mine: some View {
        VStack(alignment: .trailing, spacing: Self.reactionGap) {
            HStack(alignment: .bottom, spacing: 4) {
                Spacer(minLength: oppositeInset)
                if message.sendFailed {
                    Button(action: onResend) {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(MobileTheme.danger)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(GroupsText.sendFailed) · \(GroupsText.resend)")
                } else if line.showsTime {
                    stamp
                }
                pressable
            }
            reactionRow
        }
    }

    /// 남의 말: 왼쪽 둥근 사진 · 그 오른쪽 위 별명 · 아래 말풍선(카톡 단체방 모양). 이어진 말은 사진 자리만큼 들인다.
    private var theirs: some View {
        HStack(alignment: .top, spacing: 8) {
            if line.showsSender {
                senderAvatar
            } else {
                Color.clear.frame(width: Self.avatarSide, height: 1)
            }
            VStack(alignment: .leading, spacing: 4) {
                if line.showsSender {
                    // 〔1.0.23 덧붙임 5〕 별명 글자도 얼굴처럼 프로필 입구다(36pt 얼굴보다 누르기 쉽다). 탈퇴한 사람(id 없음)은 누름 없음.
                    Text(GroupsRules.senderLabel(message)).font(.caption).foregroundStyle(MobileTheme.label2).lineLimit(1)
                        .profileTap(onOpenSender)
                }
                HStack(alignment: .bottom, spacing: 4) {
                    pressable
                    if line.showsTime { stamp }
                }
                reactionRow
            }
            Spacer(minLength: oppositeInset)
        }
    }

    /// 말풍선과 반응 알약 줄 사이(SCREENS §3 '말풍선 아래 4').
    static let reactionGap: CGFloat = 4

    // MARK: 〔1.0.27 · A06〕 덮개

    private var subjectKind: ChatPressSubject.Kind {
        if isUnsent { return .unsent }
        switch message.kind {
        case .text(let text): return AingStickerArt.drawable(for: text) != nil ? .sticker : .text
        case .photo(_, let caption): return .photo(hasCaption: caption != nil)
        case .hiddenByOperator, .hiddenByLeader: return .hidden
        }
    }

    /// 카드 줄(차례 · 나오는 때는 `ChatPressMenu.rows` — 신고 · 가리기 · 차단 · 다시 보이기 문은 방이 판정한 그대로).
    private var menuRows: [ChatPressRow] {
        ChatPressMenu.rows(ChatPressSubject(kind: subjectKind, isMine: message.isMine),
                           translationAvailable: ChatPressTranslation.isAvailable, canReport: onReport != nil,
                           canHide: onHide != nil, canBlock: onBlock != nil, canUnsend: onUnsend != nil, canUnhide: onUnhide != nil,
                           canReply: !isUnsent && onStartReply != nil)
    }

    /// 〔답장 · 안 B〕 이 글의 원글 요약(그룹에서 받은 답장도 말풍선 안 '○○님에게 답장'). 지운 글 · 가린 글엔 없다.
    private var reply: ChatReplyTo? { isUnsent || message.isHidden ? nil : message.reply }

    /// 원글로 올라가기(사라진 원글 · 덮개 안 사본이면 nil).
    private func jumpToReply(interactive: Bool) -> (() -> Void)? {
        guard interactive, let reply, reply.canJump, let onJumpToReply else { return nil }
        return { onJumpToReply(reply) }
    }

    /// 반응 막대 — 달 수 있는 글만(지운 글 · 가린 글 · 문 닫힘이면 없다).
    private var showsReactionBar: Bool { !isUnsent && onPickReaction != nil }

    /// [복사]가 담을 글 — 서버 본문 그대로(이모티콘은 토큰째 · '@이름' 그대로) · 사진은 설명.
    private var copyText: String? {
        if isUnsent { return nil }
        switch message.kind {
        case .text(let raw): return raw
        case .photo(_, let caption): return caption
        case .hiddenByOperator, .hiddenByLeader: return nil
        }
    }

    /// [번역]이 옮길 글(글 말풍선만 — 서식 기호를 벗긴 글).
    private var translateText: String? {
        guard subjectKind == .text, case .text(let raw) = message.kind else { return nil }
        return ChatMarkdown.plainPreview(raw)
    }

    /// 길게 누르기 — 줄도 막대도 없으면(내 지운 글 · 운영자가 가린 글) 아무것도 열지 않는다.
    private var openPress: (() -> Void)? {
        guard let press, ChatPressMenu.opens(rows: menuRows, showsReactionBar: showsReactionBar) else { return nil }
        return { press.present(makeRequest()) }
    }

    private func makeRequest() -> ChatPressRequest {
        ChatPressRequest(
            frame: bubbleFrame,
            isMine: message.isMine,
            sentLine: ChatPressText.sentLine(message.sentAt, now: now),
            reactions: showsReactionBar ? onPickReaction.map { (mine: ChatReactionRules.mine(message.reactions), pick: $0) } : nil,
            items: menuRows.map { ChatPressItem(row: $0, title: $0.title(group: true), action: action(for: $0)) },
            bubble: AnyView(content(interactive: false))
        )
    }

    private func action(for row: ChatPressRow) -> () -> Void {
        switch row {
        case .copy:
            let text = copyText
            return { if let text { MessagesBubbleCopy.copy(text) } }
        case .translate:
            let text = translateText
            return { [press] in press?.translating = text }
        case .report: return onReport ?? {}
        case .hide: return onHide ?? {}
        case .unhide: return onUnhide ?? {}
        case .block: return onBlock ?? {}
        case .unsend: return onUnsend ?? {}
        case .reply: return onStartReply ?? {}
        }
    }

    /// 말풍선 + 화면 좌표(덮개 자리).
    private var pressable: some View {
        content(interactive: true)
            .chatPressFrame($bubbleFrame)
            #if DEBUG
            // 캡처 전용(`-AingCheckDemoReactions picker`) — 데모 내 마지막 글에 덮개(반응 막대)를 띄운다.
            .task {
                let scene = MobileDemoGroups.scene1027()
                let wanted = (MobileDemoGroups.reactionsScene() == "picker" && message.id == 7)
                    || (scene == "menu-mine" && message.id == 11) || (scene == "menu-theirs" && message.id == 10)
                guard wanted, let openPress else { return }
                try? await Task.sleep(for: .seconds(1.5))
                openPress()
            }
            #endif
    }

    /// 보이스오버는 길게 누르기를 못 한다 — 덮개 카드의 줄을 같은 차례의 동작으로 단다(+ [반응 달기]는 덮개를 연다).
    /// 글 말풍선의 [복사]는 글 칸이 이름 붙은 동작으로 따로 단다(`withCopy: false`).
    @ViewBuilder private func pressActions(withCopy: Bool) -> some View {
        ForEach(menuRows.filter { withCopy || $0 != .copy }, id: \.self) { row in
            Button(row.title(group: true), action: action(for: row))
        }
        // 〔답장〕 원글로 올라가기(손가락은 말풍선 윗부분을 누른다).
        if let jump = jumpToReply(interactive: true) { Button(ChatReplyText.jumpAction, action: jump) }
        if showsReactionBar, let openPress { Button(ChatReactionText.react, action: openPress) }
    }

    /// 말풍선 밑 반응 알약 줄(칩이 있을 때만 — 문이 닫혀도 실려 온 칩은 그린다).
    @ViewBuilder private var reactionRow: some View {
        if !message.reactions.isEmpty {
            ChatReactionChipRow(chips: message.reactions, isMine: message.isMine, onTap: onPickReaction, onShowPeople: onShowReactionPeople)
        }
    }

    /// 사진 → 착용 캐릭터 → 이니셜(순위 · 멤버 목록과 같은 `PersonAvatar` 규칙). 탈퇴한 사람은 id 가 없어 이니셜이다.
    @ViewBuilder private var senderAvatar: some View {
        let face = PersonAvatar(name: GroupsRules.senderLabel(message), colorSeed: message.senderID,
                                url: message.senderAvatarURL, userID: message.senderID, size: Self.avatarSide,
                                scalesWithText: false, characterHint: message.senderCharacter, cachesPhoto: true)
        if let onOpenSender {
            Button(action: onOpenSender) { face }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(GroupsRules.senderLabel(message)) 프로필"))
        } else {
            face
        }
    }

    /// 말풍선 본문. `interactive: false` = 덮개에 떠오를 사본(길게 누르기 · 누름 없음).
    /// 〔1.0.27 · A06〕 길게 누르기는 모든 갈래가 같은 덮개다 — 글 칸은 UIKit 길게 누르기(`onLongPress`), 그림 · 사진 · 자리표는 SwiftUI 손짓.
    @ViewBuilder private func content(interactive: Bool) -> some View {
        let open = interactive ? openPress : nil
        if isUnsent {
            // 〔1.0.27 · A06〕 지운 글 — 가린 글과 같은 꼴의 자리표. 받은 사람은 길게 눌러 [신고] 하나.
            ChatUnsentPlaceholder()
                .chatPressGesture(open)
                .accessibilityActions { pressActions(withCopy: true) }
        } else {
            switch message.kind {
            case .text(let text) where AingStickerArt.drawable(for: text) != nil:
                // 〔1.0.22〕 아잉이 이모티콘 — 1:1 과 같은 큰 그림(판정은 `AingStickerArt.drawable` 하나). [복사]는 토큰째.
                if let drawn = AingStickerArt.drawable(for: text), let reply {
                    // 〔답장〕 답장이면 그림 위에 원글 판(그림은 말풍선 바탕이 없다) · 보이스오버는 원글 머리 다음 그림 이름.
                    VStack(alignment: message.isMine ? .trailing : .leading, spacing: ChatReplyStyle.mediaGap) {
                        ChatReplyMediaQuote(reply: reply, isMine: message.isMine, onTap: jumpToReply(interactive: interactive), onLongPress: open)
                            .opacity(message.isPending ? 0.6 : 1)
                        MessagesStickerBubble(art: drawn.art, isPending: message.isPending)
                            .contentShape(Rectangle())
                            .chatPressGesture(open)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(ChatReplyText.spoken(reply)), \(AingStickerText.preview(for: text))"))
                    .accessibilityActions { pressActions(withCopy: true) }
                } else if let drawn = AingStickerArt.drawable(for: text) {
                    MessagesStickerBubble(art: drawn.art, isPending: message.isPending)
                        .contentShape(Rectangle())
                        .chatPressGesture(open)
                        .accessibilityActions { pressActions(withCopy: true) }
                }
            case .text(let raw):
                // 〔1.0.24 · 안드로이드 판 13 과 같게〕 1:1 과 같은 글 칸 — 링크는 http · https 만 한 번 눌러 연다. 굵게 · 제목은 서버 스위치가
                // 켜졌을 때만(`format`). 그림을 못 읽은 이모티콘은 날것 토큰이 아니라 '아잉이 기쁨'(1:1 과 같은 폴백) · [복사]는 원문 토큰.
                // 〔답장 · 안 B〕 답장이면 글 칸이 말풍선 안 윗부분에 원글 머리를 둔다(`bubbleText` 가 글 말풍선일 때만).
                bubbleText(AingStickerText.preview(for: raw), raw: raw, isPending: message.isPending, mentionBody: raw, onLongPress: open)
            case .photo(let attachment, let caption):
                VStack(alignment: message.isMine ? .trailing : .leading, spacing: 4) {
                    // 〔답장〕 답장이면 사진 위에 원글 판.
                    if let reply {
                        ChatReplyMediaQuote(reply: reply, isMine: message.isMine, onTap: jumpToReply(interactive: interactive), onLongPress: open)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(ChatReplyText.spoken(reply)))
                    }
                    if let attachment, let photos {
                        // 1:1 사진과 같은 말풍선(받는 중 · 실패면 눌러 다시 · 누르면 크게). 길게 눌러 덮개를 연 손을 뗀 누름은 거른다.
                        MessagesPhotoBubble(photo: attachment, context: photos) {
                            if interactive, press?.isPresenting != true { onOpenPhoto(attachment) }
                        }
                        .chatPressGesture(open)
                    } else {
                        // 〔새 디자인 3단계 · SCREENS §3 사진〕 못 보임 자리 = `surface` + 테 1 `stroke` · radius.small 14 · 180×130 하나.
                        RoundedRectangle(cornerRadius: MessagesPhotoBubble.corner, style: .continuous).fill(MobileTheme.surface)
                            .overlay(RoundedRectangle(cornerRadius: MessagesPhotoBubble.corner, style: .continuous).strokeBorder(MobileTheme.stroke, lineWidth: 1))
                            .frame(width: 180, height: 130)
                            .overlay(MessagesPhotoUnavailableLabel())
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(MessagePhotoText.photoAccessibility))
                            .chatPressGesture(open)
                    }
                    if let caption {
                        // 〔1.0.24〕 사진 설명도 같은 글 칸(1:1 사진 설명과 같다 — 복사 · 링크).
                        bubbleText(caption, raw: caption, isPending: false, mentionBody: caption, onLongPress: open)
                    }
                }
                // 받은 사진도 길게 눌러 신고(1:1 사진과 같은 자리 — 가이드라인 1.2). 〔A46〕 그룹장 · 부그룹장은 [가리기]도.
                .accessibilityActions { pressActions(withCopy: caption == nil) }
            case .hiddenByOperator:
                hiddenPlaceholder(GroupsText.hiddenByOperator)
            case .hiddenByLeader:
                // 〔1.0.24 · A46〕 그룹장 · 부그룹장이 가린 글 — 그룹장 · 부그룹장은 길게 눌러 [다시 보이기](운영자 가림에는 메뉴가 없다).
                hiddenPlaceholder(GroupsText.hiddenByLeader)
                    .chatPressGesture(open)
                    .accessibilityActions { pressActions(withCopy: false) }
            }
        }
    }

    /// 가린 글 자리표(기울인 한 줄 · 테두리만 — 운영자 · 그룹장 가림이 같은 모양, 글자만 다르다).
    private func hiddenPlaceholder(_ text: String) -> some View {
        Text(text).font(.footnote.italic()).foregroundStyle(MobileTheme.label2)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MobileTheme.separator))
    }

    private var stamp: some View {
        Text(GroupsRules.clockStamp(message.sentAt)).font(.caption2).foregroundStyle(MobileTheme.label3)
    }

    /// 글 말풍선 한 장 + 보이스오버. 글 칸은 접근성 요소가 아니라(`MessagesBubbleTextUIView`) **말풍선에만** 읽을 글과 동작을 단다 —
    /// 줄 전체로 묶지 않는다(보낸 사람 얼굴 · 다시 보내기 단추에 따로 닿아야 한다). 동작: [복사](원문) · 링크마다 '링크 열기: …' ·
    /// 덮개 카드 줄(번역 · 신고 · 가리기 · 차단 · 지우기) · [반응 달기].
    /// 〔1.0.25 · '@이름'〕 `mentionBody` = 서버 본문(부른 자리의 기준). 칠한 이름마다 '프로필 보기: @이름' 동작 · 나를 부른 글이면 값 '나를 불렀어요'.
    /// 〔답장 · 안 B〕 글 말풍선이 답장이면 말풍선 안 윗부분에 라벨 · 원글 한 줄 · 가는 선 — 보이스오버는 '○○님에게 답장, 원글' 다음 글을 읽는다.
    /// 사진 설명 칸에는 두지 않는다(사진 위 원글 판이 맡는다). 원글 누름은 길게 누르기가 있는 진짜 말풍선만(덮개 안 사본 · 보내는 중은 없음).
    private func bubbleText(_ shown: String, raw: String, isPending: Bool, mentionBody: String, onLongPress: (() -> Void)?) -> some View {
        let quote: ChatReplyTo? = { if case .text = message.kind { return reply }; return nil }()
        let onTapReply = quote != nil && onLongPress != nil ? jumpToReply(interactive: true) : nil
        let mentionActions = MessagesBubbleMarkdown.mentionActions(shown: shown, body: mentionBody, mentions: message.mentions,
                                                                   isMine: message.isMine, format: format)
        let openMention: ((String) -> Void)? = onOpenMention.map { open in
            { userID in open(userID, mentionActions.first { $0.userID == userID }?.fallbackName ?? "") }
        }
        return MessagesBubbleText(text: shown, isMine: message.isMine, isPending: isPending, format: format,
                                  mentionBody: mentionBody, mentions: message.mentions, onOpenMention: openMention, callsMe: message.callsMe,
                                  onLongPress: onLongPress, reply: quote, onTapReply: onTapReply)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text([quote.map(ChatReplyText.spoken), ChatMarkdown.plainPreview(raw)].compactMap { $0 }.joined(separator: ", ")))
            .accessibilityValue(Text(message.callsMe ? GroupChatMentionText.mentionsMe : ""))
            .accessibilityAction(named: Text(MessagesBubbleCopy.title)) { MessagesBubbleCopy.copy(raw) }
            .accessibilityActions {
                ForEach(MessagesBubbleMarkdown.linkActions(shown, format: format), id: \.self) { link in
                    Button(link.title) { MessagesBubbleLinkDoor.open(link.url) }
                }
                if let onOpenMention {
                    ForEach(mentionActions, id: \.self) { mention in
                        Button(mention.title) { onOpenMention(mention.userID, mention.fallbackName) }
                    }
                }
                pressActions(withCopy: false)
            }
    }
}

/// 〔1.0.22 · 대표 #d_BsLT4asPOLPq "아이폰부터 먼저 넣기"〕 그룹 대화방 아잉이 이모티콘 시트 — 1:1 시트와 같은 여섯 칸(`MessagesStickerCell`).
/// 고르면 글 한 통으로 바로 나가고 닫힌다. 못 보내면(방을 아직 모름) 열어 둔 채 한 줄. 쓰기 칸 초안은 건드리지 않는다.
private struct GroupChatStickerSheet: View {
    let onPick: (AingSticker) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var notice: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(AingStickerText.gridTitle, closeStyle: .liquid, onClose: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: MobileTheme.space3) {
                    if let notice { InlineNotice(text: notice, kind: .warning) }
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: MessagesStickerCell.side), spacing: MobileTheme.space3)],
                        spacing: MobileTheme.space3
                    ) {
                        ForEach(AingSticker.allCases, id: \.self) { sticker in
                            MessagesStickerCell(sticker: sticker) {
                                if onPick(sticker) { dismiss() } else { notice = GroupsText.retryLater }
                            }
                        }
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.bottom, MobileTheme.space6)
            }
        }
        // 〔1.0.28 맑은 유리 A〕 iOS 26 은 시스템 시트 유리(불투명 바탕을 깔지 않는다) — 칸 모양은 그대로.
        .liquidGlassSheetBackground()
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// 고른 사진 미리 보기 — 그림 · (쓰기 칸에 글이 있으면) "입력칸의 글도 함께 보내요" + 그 글 · [보내기] · [취소]. 1:1 미리 보기와 같은 모양.
private struct GroupChatPhotoPreviewSheet: View {
    let groups: GroupsStore
    let photo: GroupChatPhotoDraft
    let caption: String
    let onSend: () -> Void

    var body: some View {
        let text = caption.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(spacing: 0) {
            SheetHeader(MessagePhotoText.previewTitle, onClose: { groups.cancelPhotoDraft() })
                .disabled(groups.isSendingPhoto)
            ScrollView {
                VStack(alignment: .leading, spacing: MobileTheme.space3) {
                    Image(decorative: photo.preview.image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 360)
                        .clipShape(RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous))
                        .accessibilityLabel(Text(MessagePhotoText.photoAccessibility))
                    if !text.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(MessagePhotoText.captionNote).font(.caption).foregroundStyle(MobileTheme.label2)
                            Text(text).font(.subheadline).foregroundStyle(MobileTheme.label).lineLimit(4)
                        }
                    }
                    AingButton(groups.isSendingPhoto ? MessagePhotoText.sending : MessagePhotoText.previewSend, kind: .filled,
                               size: .lg, fillsWidth: true, isBusy: groups.isSendingPhoto, action: onSend)
                    AingButton(MessagePhotoText.previewCancel, kind: .gray, size: .lg, fillsWidth: true) {
                        groups.cancelPhotoDraft()
                    }
                    .disabled(groups.isSendingPhoto)
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.vertical, MobileTheme.space3)
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .presentationDetents([.large])
        .groupToast(groups)
    }
}
/// 〔1.0.23〕 대화방 스크롤 재기(지난 글 저절로 부르기 재료).
private struct GroupChatScrollMeasure: Equatable {
    var distanceToTop: Double
    var containerHeight: Double
    /// 〔1.0.24〕 바닥 따라가기 재료(1:1 `ScrollMeasure` 와 같은 값).
    var contentHeight: Double
    var distanceToBottom: Double
    var bottomInset: Double
    var topInset: Double
}
#endif
