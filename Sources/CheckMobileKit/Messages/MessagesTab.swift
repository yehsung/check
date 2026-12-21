#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

/// 메시지 탭 화면(SPEC-ios §3.3 · 시안 B 03). 목록 → 대화(경로 push) · 오른쪽 위 유리 원 "새 대화" → 사람 찾기 시트 ·
/// 그 옆 📢 → 확성기 작성 시트(1.0.7 — 루비로 모두에게 한마디, `MessagesMegaphoneSheet`).
///
/// - 경로는 `router.pathBinding(for: .messages)` 이고 원소는 `MessagesDestination` 이다.
/// - 딥링크(`aingcheck://message/<peer>` · 푸시 탭)는 `routeSerial` 이 바뀔 때마다 `consumePendingRoute(for: .messages)` 로 꺼내
///   그 대화를 쌓는다(라우터가 경로를 먼저 비운다). 사람 찾기 시트가 떠 있으면 닫는다.
struct MessagesTab: View {
    let store: MessagesStore
    @State private var showsNewConversation = false
    @State private var showsMegaphone = false

    var body: some View {
        let router = store.context.router
        NavigationStack(path: router.pathBinding(for: .messages)) {
            MessagesListView(
                store: store,
                onOpen: { peer in router.push(MessagesDestination.conversation(peerID: peer), on: .messages) },
                onNewConversation: { showsNewConversation = true },
                onMegaphone: { showsMegaphone = true }
            )
            // 제목은 화면에 안 보이고(C11 길 (가) — 막대를 숨긴다) 하위 화면 뒤로 단추 글자 · 접근성 제목으로만 남는다.
            .navigationTitle(AingTab.messages.title)
            .tabRootHeaderChrome()
            .navigationDestination(for: MessagesDestination.self) { destination in
                switch destination {
                case .conversation(let peerID):
                    MessagesConversationView(store: store, peerID: peerID)
                        .hidesTabBar(for: .conversation)
                        .pushedBarFollowsAppScheme()
                        .aingChatAccent()
                }
            }
            .navigationDestination(for: GroupDestination.self) { destination in
                // 1.0.20 B안 ⑤ 그룹 대화방. 그룹 스토어가 없으면(시험 조립) 빈 화면.
                if let groups = store.context.links.groups {
                    GroupDestinationView(destination: destination, groups: groups, router: store.context.router, now: { store.context.clock.now() }, messages: store)
                }
            }
        }
        .sheet(isPresented: $showsNewConversation) {
            MessagesNewConversationSheet(store: store) { peer in
                showsNewConversation = false
                router.push(MessagesDestination.conversation(peerID: peer), on: .messages)
            }
        }
        .sheet(isPresented: $showsMegaphone) {
            MessagesMegaphoneSheet(store: store)
        }
        .onAppear {
            consumeRoute()
            #if DEBUG
            if let room = MobileDemoGroups.openRoom(isDemo: store.context.isDemo) {
                router.push(GroupDestination.chat(groupID: room), on: .messages)
            }
            if MessagesDemoLaunch.opensNewConversation(isDemo: store.context.isDemo) { showsNewConversation = true }
            if MessagesDemoLaunch.opensMegaphone(isDemo: store.context.isDemo) { showsMegaphone = true }
            #endif
        }
        .onChange(of: router.routeSerial) { consumeRoute() }
    }

    private func consumeRoute() {
        let router = store.context.router
        guard let route = router.consumePendingRoute(for: .messages) else { return }
        if let room = MessagesListRules.groupChatDestination(for: route) {
            // 1.0.20 그룹 대화방(team_chat 푸시 · `team/<그룹>/chat`). 문이 닫혀 있으면 라우터가 이미 지금 탭으로 접었다.
            showsNewConversation = false
            showsMegaphone = false
            router.push(room, on: .messages)
            return
        }
        guard let destinations = MessagesListRules.destinations(for: route) else { return }
        showsNewConversation = false
        showsMegaphone = false
        for destination in destinations {
            router.push(destination, on: .messages)
        }
    }
}

/// 〔새 디자인 3단계 · C11〕 탭 머리: '메시지' `type32` + 오른쪽 유리 원 둘(확성기 · 새 대화 — C05 44). 기호는 시스템 `megaphone` ·
/// `square.and.pencil`(이모지는 글자색을 안 따라 다크 모드에서 혼자 튄다). 두 OS 판 같은 모양(내비 막대 도구 단추를 쓰지 않는다).
/// 〔1.0.28 맑은 유리 A · iOS 26〕 오른쪽 원 둘 → 유리 캡슐 하나 [확성기 | 새 대화 | ⋯](각 44 · 기호 19 regular · 캡슐 안 좌우 4 · `label`).
/// ⋯ 메뉴 항목 하나 '모두 읽음' — 안 읽은 게(1:1 ∪ 그룹 대화방) 없으면 **흐리게 남긴다**(사라지지 않는다 · 모바일 디자인 덧붙임 12-20).
/// 머리 아래 '안 읽은 메시지 N' 줄과 [모두 읽음] 칩 줄은 iOS 26 에서 뺀다(`MessagesListView`). iOS 18 은 지금 그대로.
private struct MessagesListHeader: View {
    let onMegaphone: () -> Void
    let onNewConversation: () -> Void
    /// 안 읽은 게 있을 때만 값 — 없으면 ⋯ 안 '모두 읽음'이 꺼진다(iOS 26 캡슐만 쓴다).
    var onMarkAllRead: (() -> Void)?

    var body: some View {
        ScreenHeader(AingTab.messages.title) {
            if LiquidGlass.isAvailable {
                HStack(spacing: 0) {
                    Button(action: onMegaphone) { icon("megaphone") }
                        .accessibilityLabel(Text(MessagesListText.megaphone))
                    Button(action: onNewConversation) { icon("square.and.pencil") }
                        .accessibilityLabel(Text(MessagesListText.newConversation))
                    Menu {
                        Button(MessagesListText.markAllRead, systemImage: "checkmark.circle") { onMarkAllRead?() }
                            .disabled(onMarkAllRead == nil)
                    } label: {
                        icon("ellipsis")
                    }
                    .accessibilityLabel(Text(MessagesListText.more))
                }
                .buttonStyle(.plain)
                .foregroundStyle(MobileTheme.label)
                .padding(.horizontal, 4)
                .liquidGlass(in: Capsule()) { GlassBackground(shape: Capsule()) }
            } else {
                HStack(spacing: 12) {
                    GlassCircleButton(systemImage: "megaphone", accessibilityLabel: MessagesListText.megaphone, action: onMegaphone)
                    GlassCircleButton(systemImage: "square.and.pencil", accessibilityLabel: MessagesListText.newConversation, action: onNewConversation)
                }
            }
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 19, weight: .regular))
            .frame(width: AingButtonMetrics.minimumTarget, height: AingButtonMetrics.minimumTarget)
            .contentShape(Rectangle())
    }
}

enum MessagesListText {
    static let newConversation = "새 대화"
    static let megaphone = "확성기"
    /// 〔1.0.28 맑은 유리 A〕 머리 캡슐의 ⋯(안에 '모두 읽음').
    static let more = "더 보기"
    /// 안 읽은 대화(메시지 · 찌르기)를 한 번에 읽음으로(폰 1.0.18 — 맥 0.3.81 과 같은 글자).
    static let markAllRead = "모두 읽음"
    static let workingTitle = "지금 근무 중"
    static let workingTrailing = "바로 말 걸기"
    static let nobodyWorking = "지금 근무 중인 사람이 없어요"
}

// MARK: - 목록

/// 대화 목록(시안 B 03): 한 그룹 안의 줄(상대 아바타 + 근무 점 · 이름 + 센터 · 시각 · 두 줄 미리보기 · 개수 배지) · 보관 안내 한 줄 ·
/// "지금 근무 중 · 바로 말 걸기" 가로 줄. 당겨서 새로고침.
struct MessagesListView: View {
    let store: MessagesStore
    let onOpen: (String) -> Void
    let onNewConversation: () -> Void
    var onMegaphone: () -> Void = {}

    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        let now = store.context.clock.now()
        let presence = store.presenceBoard(now: now)
        // 1.0.13: 줄 세우기·정렬은 규칙 하나(`MessagesThreadListRules.rows` ← `store.threadItems`)다 —
        // ① 근무중+안읽음 ② 근무안함+안읽음 ③ 근무중+다읽음 ④ 근무안함+다읽음, 같은 무리 안에서는 최근순.
        // **찌르기만 있는 사람도 행이 선다**. 뷰는 값을 그대로 그린다(배지·시각·안 읽음을 다시 세지 않는다).
        let rows = store.threadItems(now: now)
        // 1.0.20: 그룹 대화방 묶음이 서는가(문 열림 + 방 하나 이상). 서면 [모두 읽음]이 위로 가고 1:1 묶음에 머리가 붙는다.
        let groupRooms = store.context.links.groups.flatMap { $0.showsChatSection ? $0 : nil }
        // 집중 중인 상대(1.0.17 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부")는 **한 번** 받아 줄마다 묻는다 — 출처는 [보내기] 잠금과 같은
        // `MessagesStore.focusedPeerIDs` 하나다(차단 거르기도 거기서 한다).
        let focused = store.focusedPeerIDs
        let dividerLeading = MessagesThreadRow.dividerLeading(avatarSide: MobileAvatarScale.side(base: MessagesThreadRow.avatarBase, textScale: textScale))
        let glass = LiquidGlass.isAvailable
        List {
            // 〔새 디자인 3단계〕 머리(C11) + '안 읽은 메시지 N' 한 줄(두 OS 같은 자리 — 예전 iOS 26 내비 부제 · iOS 18 목록 첫 줄을 하나로).
            // 〔1.0.28 맑은 유리 A〕 iOS 26 은 머리 유리 캡슐 ⋯ 안에 '모두 읽음'(같은 동작 — 1:1 + 그룹 대화방) · '안 읽은 메시지 N' 줄과 칩 줄은 뺀다 · 머리 아래 10.
            MessagesListHeader(onMegaphone: onMegaphone, onNewConversation: onNewConversation,
                               onMarkAllRead: markAllReadAction(groupRooms: groupRooms))
                .padding(.horizontal, -MobileTheme.sideMargin)
                .cardListPlainRow(top: 0, bottom: glass ? 10 : 0)
            if !glass, let subtitle = MessagesListRules.subtitle(unreadCount: store.badgeCount + (store.context.links.groups?.chatUnreadAll ?? 0)) {
                Text(subtitle)
                    .font(MobileTheme.type13)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                    .cardListPlainRow(top: 0, bottom: 4)
            }
            // 내가 집중 중이면 목록 위 한 줄(대표 답 #d_6A32rmcoJZZd). 〔1.0.25 · A03 #d_vkfEbEcxfnMp〕 이 폰에서 끌 수 있으면
            // '집중을 끄면 보낼 수 있어요 [끄기]'(11-03 #d_ldP912RctnTt "안내만"을 뒤집음), 끌 수 없으면 옛 "맥에서 집중을 끄면…" 한 줄.
            // 맥에서 끈 값을 받으면 스스로 사라진다.
            if MessagesFocusRules.showsOffAction(myFocus: store.myFocusMode, canToggle: store.canToggleFocusMode) {
                MessagesFocusOffRow(messages: store)
                    .cardListPlainRow()
            } else if let focusNotice = MessagesFocusRules.listNotice(myFocus: store.myFocusMode) {
                InlineNotice(text: focusNotice, kind: .info)
                    .cardListPlainRow()
            }
            // 차단·신고 결과 한 줄(신고 접수 · 차단 되돌림 실패). 당겨서 새로고침하면 사라진다.
            if let notice = store.blockNotice {
                InlineNotice(text: notice, kind: store.blockNoticeIsError ? .error : .info)
                    .cardListPlainRow()
            }
            if store.historyFailed, !rows.isEmpty {
                InlineNotice(text: "새 메시지를 불러오지 못했어요. 당겨서 다시 시도해 주세요", kind: .error)
                    .cardListPlainRow()
            }
            if let groups = groupRooms {
                // 1.0.20 B안 ④: [모두 읽음]은 맨 위(그룹 대화방 묶음 위) — 1:1 과 대화방을 함께 읽음으로(명세 11-1).
                if !glass, !store.sortUnreadPeerIDs.isEmpty || groups.chatUnreadAll > 0 {
                    HStack {
                        Spacer(minLength: 0)
                        AingButton(MessagesListText.markAllRead, kind: .tinted, size: .sm) {
                            store.markAllConversationsRead()
                            groups.markAllChatsRead()
                        }
                    }
                    .cardListPlainRow(top: 0, bottom: 4)
                }
                // 맨 위 '그룹 대화방' 묶음(1:1 이 비어도 보인다). 켜는 날까지 숨김(`groups_ui`).
                GroupChatListSection(rows: groups.chatRows, now: now) { id in
                    store.context.router.push(GroupDestination.chat(groupID: id), on: .messages)
                }
                // 그 아래 1:1 묶음 머리 "1:1 대화"(그림 ④ · C10). 묶음이 없으면(켜는 날 전) 지금 모습 그대로 머리가 없다.
                GroupListHeader(title: GroupsText.directSectionTitle)
                    .cardListPlainRow(top: 0, bottom: 0)
            }
            if rows.isEmpty {
                emptyContent
                    .cardListPlainRow()
            } else {
                // [모두 읽음] — 안 읽은 대화(메시지 ∪ 찌르기)가 있을 때만(대표 결정 11-10). 목록 머리 오른쪽 작은 단추.
                // 그룹 대화방 묶음이 서면 위(묶음 위)로 올라간다.
                if groupRooms == nil, !glass {
                    if !store.sortUnreadPeerIDs.isEmpty {
                        HStack {
                            Spacer(minLength: 0)
                            AingButton(MessagesListText.markAllRead, kind: .tinted, size: .sm) {
                                store.markAllConversationsRead()
                            }
                        }
                        .cardListPlainRow(top: 0, bottom: 4)
                    }
                }
                Section {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { offset, row in
                        Button {
                            onOpen(row.peerUserID)
                        } label: {
                            MessagesThreadRow(row: row, presence: presence.peers[row.peerUserID], isFocused: focused.contains(row.peerUserID),
                                              peerDeleted: store.isPeerDeleted(row.peerUserID))
                        }
                        .buttonStyle(.plain)
                        // 한 그룹 안의 줄(시안 B) — 시스템 절 모양을 쓰지 않는다. 구분선은 글 시작점부터(1.0.26 — 16 + 52 + 14 = 82).
                        .cardSegmentRow(
                            .of(index: offset, count: rows.count),
                            padding: EdgeInsets(top: MessagesThreadRow.verticalPadding, leading: MessagesListRowLayout.sidePadding,
                                                bottom: MessagesThreadRow.verticalPadding, trailing: MessagesListRowLayout.sidePadding),
                            dividerLeading: dividerLeading
                        )
                    }
                } footer: {
                    MessagesExpiryNote(alignment: .leading)
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                        .padding(.top, 8)
                }
            }
            if presence.isKnown {
                Section {
                    SectionHeader(MessagesListText.workingTitle, trailing: .text(MessagesListText.workingTrailing), padded: true)
                        .cardListPlainRow(top: 0, bottom: 0)
                    MessagesWorkingStrip(people: presence.working, focused: focused, onOpen: onOpen, onNewConversation: onNewConversation)
                        .cardSegmentRow(.single, padding: EdgeInsets())
                }
            }
        }
        // grouped(셀이 화면 폭) — 카드는 행이 `cardSegmentRow` 로 직접 그린다(insetGrouped 는 셀을 시스템 반경으로 잘랐다).
        .listStyle(.grouped)
        .listSectionSpacing(0)
        // 머리 아래 한 줄('안 읽은 메시지 N') · [모두 읽음]이 44pt 빈 행처럼 보이지 않게(지금 탭과 같음).
        .environment(\.defaultMinListRowHeight, 26)
        .contentMargins(.top, NowTab.listTopMargin, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(MobileTheme.background.ignoresSafeArea())
        .refreshable {
            store.context.links.groups?.needs(.groups)
            await store.refreshNow()
        }
        .onAppear { store.listDidAppear() }
        .onDisappear { store.listDidDisappear() }
    }

    /// 〔1.0.28 맑은 유리 A〕 머리 ⋯ 안 '모두 읽음' — iOS 18 칩과 같은 조건 · 같은 동작(그룹 대화방 묶음이 서면 1:1 + 대화방, 아니면 1:1).
    /// 안 읽은 게 없으면 nil(메뉴 항목이 흐려진다).
    private func markAllReadAction(groupRooms: GroupsStore?) -> (() -> Void)? {
        #if DEBUG
        if MessagesDemoLaunch.forcesNothingUnread(isDemo: store.context.isDemo) { return nil }
        #endif
        if let groups = groupRooms {
            guard !store.sortUnreadPeerIDs.isEmpty || groups.chatUnreadAll > 0 else { return nil }
            return {
                store.markAllConversationsRead()
                groups.markAllChatsRead()
            }
        }
        guard !store.sortUnreadPeerIDs.isEmpty else { return nil }
        return { store.markAllConversationsRead() }
    }

    @ViewBuilder
    private var emptyContent: some View {
        if store.historyFailed {
            AingCard {
                EmptyStateView(
                    systemImage: "exclamationmark.triangle",
                    title: "메시지를 불러오지 못했어요",
                    message: MobileLoadText.checkConnection,
                    actionTitle: MobileLoadText.retry,
                    action: { Task { await store.refreshNow() } }
                )
            }
        } else if !store.historyLoaded {
            AingCard { LoadingRow() }
        } else {
            AingCard {
                EmptyStateView(
                    systemImage: "bubble.left.and.bubble.right",
                    title: "아직 주고받은 메시지가 없어요",
                    message: "\(MessageNoticeText.expiry). 새 대화로 먼저 말을 걸어 보세요",
                    actionTitle: MessagesListText.newConversation,
                    action: onNewConversation
                )
            }
        }
    }
}

/// 보관 규칙 한 줄("⏱ 24시간이 지난 메시지는 사라져요") — 목록 그룹 아래 · 대화 맨 위 시스템 문구가 같은 모양이다.
struct MessagesExpiryNote: View {
    let alignment: HorizontalAlignment
    var font: Font = .footnote
    /// 보관 안내 글(폰 1.0.19 — `message_page` 가 한 번이라도 성공하면 30일 문장 · `MessagesStore.expiryNotice`). 기본은 예전 24시간 문장.
    var text: String = MessageNoticeText.expiry

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "timer")
                .accessibilityHidden(true)
        }
        .labelStyle(MessagesCompactLabelStyle())
        .font(font)
        .foregroundStyle(MobileTheme.label2)
        .multilineTextAlignment(alignment == .center ? .center : .leading)
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 기호와 글자 사이를 좁힌 라벨(시안 `.b-foot` gap 5).
private struct MessagesCompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            configuration.icon
            configuration.title
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 목록 한 줄(〔1.0.26 · 새 줄 — 대표 결재 #d_O5VZQj1ukw0m · 인계 msglist-1217〕 줄 76 — 그룹 대화방 줄과 한 꼴 · 값은 `MessagesListRowLayout`).
/// 값은 전부 `MessagesThreadItem` 이 미리 정한다 — 이 뷰는 조건을 세지 않는다.
/// 얼굴 52(사진 우선 · 근무 점은 얼굴 비율 그대로) · 사이 14 · 이름 `type17`(17/600 늘 · `label` · 한 줄 말줄임) + 집중 칩 ·
/// 마지막 대화 `type15Plain`(15/400) `label3Text`(안 읽은 줄만 `label2`) 한 줄 · 오른쪽 열: 시각 `type13Plain`(13/400) `label3Text` 늘
/// (강조색 · 굵게 안 씀) + 아래 6 숫자 배지 20. 지역 칩(서울 · 부산)은 목록에서 뺐다 — 보이스오버는 그대로 읽는다(대화 머리 · 프로필도 그대로).
/// 오른쪽 열은 시안(`mock/gen.py` `.meta` — 세로 가운데 · 사이 6)대로 줄 가운데에 선다: 배지가 있으면 시각이 이름 줄 높이, 없으면 줄 가운데.
struct MessagesThreadRow: View {
    static let avatarBase: CGFloat = MessagesListRowLayout.face
    /// 위아래 여백(얼굴 52 + 12 + 12 = 줄 76).
    static let verticalPadding: CGFloat = MessagesListRowLayout.verticalPadding

    /// 줄 사이 구분선이 시작하는 곳(카드 왼쪽에서) — 글 시작에 맞춘다(안쪽 여백 16 + 아바타 + 사이 14 = 기본 글자 크기 82).
    static func dividerLeading(avatarSide: CGFloat) -> CGFloat {
        MessagesListRowLayout.dividerLeading(faceSide: avatarSide)
    }

    let row: MessagesThreadItem
    let presence: MessagesPeerPresence?
    /// 상대가 집중 중인가(1.0.17 — `MessagesStore.focusedPeerIDs`). 이름 뒤 '집중' 칩 · 보이스오버 한 마디. 줄은 그대로 눌려 대화가 열린다
    /// (대표 답 "대화는 열고 보내기만 막기").
    var isFocused: Bool = false
    /// 〔1.0.25 · F16〕 탈퇴한 상대 — 얼굴은 '탈' 이니셜 원(사진 · 캐릭터 표를 보지 않는다 · `DeletedPersonFace`).
    var peerDeleted: Bool = false

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 미리보기는 한 줄(줄 높이 76), 손쉬운 사용 글자 크기에서는 두 줄 — 한 줄이면 네 글자 뒤 말줄임이 됐다(AX3 실측).
    private var previewLines: Int { MessagesListRowLayout.previewLines(accessibilitySize: dynamicTypeSize.isAccessibilitySize) }

    var body: some View {
        HStack(alignment: .center, spacing: MessagesListRowLayout.faceTextGap) {
            // 〔1.0.25 · F16 — 대표 #d_xmRAvukTIJBd "탈퇴한 사람은 '탈' 글자"〕 탈퇴한 상대면 얼굴 표 열쇠 · 사진을 비운다 — 기기의 캐릭터 표에
            // 옛 착용값이 남아 있어도 캐릭터가 서지 않는다(안드로이드 판 14 · 맥과 같다). 이름 · 색 씨앗 = '탈퇴한 사용자'.
            PersonAvatar(
                name: peerDeleted ? DeletedPersonFace.name : row.peerName,
                status: peerDeleted ? nil : presence?.status,
                url: DeletedPersonFace.photoURL(row.peerAvatarURL, deleted: peerDeleted),
                userID: DeletedPersonFace.lookupUserID(row.peerUserID, deleted: peerDeleted),
                size: Self.avatarBase,
                statusDotRatio: MessagesListRowLayout.statusDotRatio
            )
            VStack(alignment: .leading, spacing: MessagesListRowLayout.namePreviewGap) {
                // 이름 옆은 집중 칩만(지역 칩 `center:` 은 목록에서 뺐다 — 1.0.26).
                PersonName(row.peerName, chips: PersonName.focusChips(isFocused: isFocused),
                           font: MobileTheme.type17, singleLine: true)
                Text(row.previewText)
                    .font(MobileTheme.type15Plain)
                    .foregroundStyle(row.isUnread ? MobileTheme.label2 : MobileTheme.label3Text)
                    .lineLimit(previewLines)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: MessagesListRowLayout.timeBadgeGap) {
                Text(row.timeText)
                    .font(MobileTheme.type13Plain)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label3Text)
                    .fixedSize()
                if let countBadge = row.countBadge {
                    MessagesCountBadge(text: countBadge)
                }
            }
        }
        .frame(minHeight: Self.avatarBase)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        .accessibilityAddTraits(.isButton)
    }

    private var accessibilityText: String {
        MessagesThreadListRules.accessibilityText(row: row, presenceLine: MessagesPresenceRules.headerLine(presence), isFocused: isFocused)
    }
}

/// 안 읽은 개수 배지(〔1.0.26 · 메시지 탭 목록 줄〕 높이 20 · 좌우 6 · `accentFill` + `onAccentFill` 12/700 — 1:1 줄과 그룹 대화방 줄이 같이 쓴다).
/// 알림 끈 그룹 방은 `muted` — `fill` + `label2`(C07 조용한 배지와 같은 색). 글은 줄 값이 미리 정한다(`countBadge` · `CountBadgeRule` — '99+' 등).
/// 시스템 빨강 배지는 탭 막대만 쓴다. 읽는 말은 줄이 정한다(1:1 줄은 `children: .ignore` 한 마디 · 그룹 줄은 `GroupsRules.chatRowAccessibilityText`).
struct MessagesCountBadge: View {
    let text: String
    var muted: Bool = false

    var body: some View {
        Text(text)
            .font(MobileTheme.type12Bold.monospacedDigit())
            .foregroundStyle(muted ? MobileTheme.label2 : MobileTheme.onAccentFill)
            .lineLimit(1)
            .padding(.horizontal, MessagesListRowLayout.badgeHorizontalPadding)
            .frame(minWidth: MessagesListRowLayout.badgeHeight, minHeight: MessagesListRowLayout.badgeHeight)
            .background(Capsule().fill(muted ? MobileTheme.fill : MobileTheme.accentFill))
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityHidden(true)
    }
}

/// "지금 근무 중 · 바로 말 걸기" 줄: 근무 중인 사람 얼굴(점) + 이름을 가로로 · 끝에 "새 대화". 누르면 그 사람과의 대화를 연다.
/// 〔새 디자인 3단계〕 지금 탭 얼굴 줄(B1 `NowWorkingFacesRow`)과 같은 값 — 얼굴 52 · 칸 60 · 사이 12~24(다 들어가면 고르게) · 안쪽 14/12/16 ·
/// 이름 `type12` 500 `label2`. 사람이 많으면 가로로 넘긴다. 아무도 없으면 한 줄 안내 + "새 대화".
private struct MessagesWorkingStrip: View {
    let people: [MessagesWorkingPerson]
    /// 집중 중인 사람(1.0.17 — `MessagesStore.focusedPeerIDs`). 얼굴 띠는 52pt 얼굴과 이름뿐이라 칩을 달지 않고 **보이스오버만** 잇는다
    /// (대표 답 #d_6A32rmcoJZZd — 얼굴 띠는 보이스오버 말만).
    let focused: Set<String>
    let onOpen: (String) -> Void
    let onNewConversation: () -> Void
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .caption) private var cell = NowWorkingFaces.cell

    var body: some View {
        if people.isEmpty {
            HStack(spacing: 14) {
                newConversationTile
                Text(MessagesListText.nobodyWorking)
                    .font(MobileTheme.type15)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(EdgeInsets(top: NowWorkingFaces.insetTop, leading: NowWorkingFaces.insetSide,
                                bottom: NowWorkingFaces.insetBottom, trailing: NowWorkingFaces.insetSide))
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: NowWorkingFaces.gap(available: width - NowWorkingFaces.insetSide * 2,
                                                                     count: people.count + 1, cell: cell)) {
                    ForEach(people) { person in
                        Button {
                            onOpen(person.id)
                        } label: {
                            tile(title: person.name, titleColor: MobileTheme.label2) {
                                PersonAvatar(name: person.name, status: person.status, url: person.avatarURL, userID: person.id, size: NowWorkingFaces.face)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(MessagesPresenceRules.workingAccessibilityText(person, isFocused: focused.contains(person.id))))
                        .accessibilityHint(Text("대화 열기"))
                        .accessibilityAddTraits(.isButton)
                    }
                    newConversationTile
                }
                .padding(EdgeInsets(top: NowWorkingFaces.insetTop, leading: NowWorkingFaces.insetSide,
                                    bottom: NowWorkingFaces.insetBottom, trailing: NowWorkingFaces.insetSide))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .clipShape(RoundedRectangle(cornerRadius: MobileTheme.groupRadius, style: .continuous))
        }
    }

    private var newConversationTile: some View {
        Button(action: onNewConversation) {
            tile(title: MessagesListText.newConversation, titleColor: MobileTheme.label3Text) {
                MessagesNewConversationCircle(size: NowWorkingFaces.face)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(MessagesListText.newConversation))
        .accessibilityAddTraits(.isButton)
    }

    private func tile<Avatar: View>(title: String, titleColor: Color, @ViewBuilder avatar: () -> Avatar) -> some View {
        VStack(spacing: 6) {
            avatar()
            Text(title)
                .font(MobileTheme.type12Regular)
                .foregroundStyle(titleColor)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(width: cell)
        .contentShape(Rectangle())
    }
}

/// "새 대화" 원(회색 칠 + 더하기) — 사람 아바타와 같은 크기 규칙(`MobileAvatarScale`)으로 커진다.
private struct MessagesNewConversationCircle: View {
    let size: CGFloat
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    var body: some View {
        let side = MobileAvatarScale.side(base: size, textScale: textScale)
        Image(systemName: "plus")
            .font(.system(size: side * 0.4, weight: .medium))
            .foregroundStyle(MobileTheme.label2)
            .frame(width: side, height: side)
            .background(Circle().fill(MobileTheme.fill))
            .accessibilityHidden(true)
    }
}
#endif
