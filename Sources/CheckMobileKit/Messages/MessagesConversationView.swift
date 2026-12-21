#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI
import UIKit

/// 한 사람과의 대화(SPEC-ios §3.3 · 시안 B 04): 머리(상대 아바타 + 유리 이름표 "근무 중 · 서울") · 맨 위 "⏱ 24시간이 지난 메시지는 사라져요" ·
/// 날짜 줄 · 말풍선(받은 것 왼쪽 회색, 보낸 것 오른쪽 파랑) · 곁 "1 13:52"(같은 분 묶음의 마지막에만 시각) · 보내는 중 자리 말풍선 ·
/// 입력칸(키보드 위로 따라 올라간다). 탭 막대는 숨긴다(`MessagesTab` 이 목적지에 `hidesTabBar(for: .conversation)`).
///
/// 이 화면이 서 있는 동안 스토어는 "그 대화가 보인다"로 안다(`conversationDidAppear/Disappear` — 뷰 인스턴스 표식).
/// 읽음 처리·즉시 이력은 스토어가 그 사실로 판정한다 — 뷰는 조건을 세지 않는다.
///
/// 오른쪽 위 ··· 메뉴(앱스토어 심사 지침 1.2): [신고하기] · [차단하기]. 둘 다 **시트만 연다** — 차단은 확인 시트를,
/// 신고는 사유 시트를 지나야 서버로 나간다(소스 계약). 받은 말풍선을 길게 누르면 그 **메시지 한 건**을 신고한다
/// (1.0.17 부터 글 말풍선은 iOS 고르기 뒤 편집 메뉴의 [신고], 이모티콘 말풍선은 예전 길게 누름 메뉴의 [신고] — 같은 `reportMessage`).
///
/// 1.0.13: 말풍선 사이에 **찌르기 줄**(가운데 정렬 작은 회색 줄)이 시간 순서로 낀다 — 줄 만들기는
/// `MessagesStore.conversationItems`(→ `MessagesConversationRules.items` → 코어 `MessageConversationTimeline`),
/// 모양은 `MessagesPokeLogRow` 다.
struct MessagesConversationView: View {
    let store: MessagesStore
    let peerID: String

    @Environment(\.dismiss) private var dismiss
    @State private var token = UUID()
    @State private var follow = MessagesScrollFollow()
    /// 〔1.0.23 ⑥〕 사람이 한 번이라도 끌어 봤다 — 그 뒤에만 위치로 지난 글을 저절로 부른다(처음 그림의 위치 0 에 속지 않게).
    @State private var userScrolled = false
    /// 〔1.0.23 ③〕 지금 화면 맨 위에 보이는 말의 id(표적은 말 줄 — `scrollTargetLayout` · `onScrollTargetVisibilityChange`).
    /// 저절로 부를 때 `pinnedID` 로 옮겨 쥔다. (`scrollPosition(id:)` 는 이 화면에서 값이 안 차 맨 첫 말을 쥐었다 — 12-05 UI 시험.)
    @State private var topVisibleID: String?
    /// 〔1.0.23 ③〕 지난 쪽을 부를 때 화면 맨 위에 있던 말 — 붙은 뒤 그 말을 다시 맨 위에 둔다(어긋나도 말풍선 하나 안).
    @State private var pinnedID: String?
    /// 〔1.0.23 ②〕 스크롤이 멈춰 있다(끄는 중 · 미끄러지는 중이면 부르지 않는다 — 그때 붙이면 자리 맞추기가 먹히지 않았다, 12-05 UI 시험).
    @State private var scrollIdle = true
    @State private var lastTopDistance: Double = .infinity
    @State private var lastContainerHeight: Double = 0
    @State private var showsBlockConfirm = false
    @State private var reportTarget: MessagesReportTarget?
    /// 〔1.0.27 · A06〕 [지우기] 확인 시트에 띄운 내 말.
    @State private var unsendTarget: MessageHistoryEntry?
    /// 〔1.0.23〕 머리 얼굴 · 이름표를 눌러 연 사람 프로필.
    @State private var profile: PersonProfileKey?
    /// 프로필에서 차단했다 — 프로필이 다 닫힌 뒤 이 대화도 빠져나온다(대화 화면의 차단과 같게).
    @State private var blockedFromProfile = false

    private static let bottomAnchorID = "messages-bottom-anchor"
    /// 〔1.0.24〕 목록의 보이는 높이 — 글이 적어도 빈 자리 전체가 '누르면 키보드 내림' 칸이 되게.
    @State private var visibleHeight: CGFloat = 0
    /// 크게 보는 사진(폰 1.0.19).
    @State private var photoViewer: MessagePhotoAttachment?
    /// 〔답장〕 원글로 올라가기 부탁(말풍선 안 원글 부분 누름) · 잠깐 밝힌 원글 말.
    @State private var replyJump: ChatReplyJumpRequest?
    @State private var highlightedID: String?

    var body: some View {
        let items = store.conversationItems(for: peerID)
        let header = store.conversationHeader(for: peerID)
        let avatarURL = store.peerAvatarURL(for: peerID)
        let board = header.avatarName == nil ? nil : store.presenceBoard(now: store.context.clock.now())
        let presence = board?.peers[peerID]
        // 상대의 상태메시지(v0.3.51) — 이름을 모르면(머리가 아직 이름을 못 찾았으면) 세우지 않는다.
        let statusMessage = board?.statuses[peerID]
        // 상대가 집중 중인가(1.0.17 · 대표 요청 5) — 이름표 '집중 중' 칩. 판(`board`)이 아니라 스토어 판정이다: 입력줄 잠금과 같은 값이어야 하고,
        // 판은 이름을 알 때만 계산한다(이름 모르는 대화도 잠금은 선다). 내 집중은 칩이 아니라 입력줄 사유 줄이 말한다(칩은 상대의 상태다).
        let peerFocused = store.isPeerFocused(peerID)
        ScrollViewReader { proxy in
            ScrollView {
                // Lazy 가 아니다: 화면 밖 줄의 높이를 어림하면 큰 글자에서 `scrollTo` 가 바닥에 못 닿았다(AX3 실측). 이력은 24시간 · 200건 상한이다.
                VStack(spacing: 3) {
                    MessagesExpiryNote(alignment: .center, font: .caption, text: store.expiryNotice)
                        .padding(.top, 8)
                        .padding(.bottom, 2)
                    // 〔1.0.23 · 대표 12-05〕 '이전 대화 더 보기' 단추는 없다 — 위로 끌어 올리면 저절로 받는다(아래 `onScrollGeometryChange`).
                    // 맨 위 줄은 받는 중(돌기) · 실패([다시 시도]) · 끝(30일 끝)일 때만 선다. 쉬는 중(`.button`)이면 아무것도 안 그린다.
                    // 받는 중은 줄이 아니라 떠 있는 표시다(아래 `overlay`) — 줄로 끼우면 그 높이만큼 보던 글이 밀렸다가 돌아왔다.
                    if ChatAutoLoadRules.showsInlineRow(store.olderRowState(for: peerID)), let older = store.olderRowState(for: peerID) {
                        MessagesOlderRow(state: older) { store.loadOlderMessages(peerID: peerID) }
                            .padding(.bottom, 4)
                    }
                    // 차단·신고 결과 한 줄(신고 접수 · 차단 되돌림). 목록과 같은 값을 그린다 — 둘은 동시에 서지 않는다.
                    if let notice = store.blockNotice {
                        InlineNotice(text: notice, kind: store.blockNoticeIsError ? .error : .info)
                            .padding(.bottom, 4)
                    }
                    if items.isEmpty {
                        emptyState
                    }
                    // 〔1.0.23 ③〕 말 줄만 스크롤 표적이다 — 화면 맨 위에 보이는 **말**(`topVisibleID`)을 재어, 지난 글이 위에 붙은 뒤
                    // 그 말로 돌아간다. 머리 줄(보관 안내 · 맨 위 줄)이 표적이면 맨 위에서 그 줄을 재어 엉뚱한 곳으로 돌아간다.
                    VStack(spacing: 3) {
                        ForEach(items) { item in
                            row(item)
                                .id(item.id)
                        }
                    }
                    .scrollTargetLayout()
                    Color.clear.frame(height: 1).id(Self.bottomAnchorID)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                // 〔1.0.24〕 빈 곳 누르면 키보드 내림(짧은 대화는 지금처럼 아래에 붙는다 — 보이는 높이만큼 깔고 아래 정렬).
                .chatEmptySpaceDismissesKeyboard(minHeight: visibleHeight, alignment: .bottom)
            }
            .defaultScrollAnchor(.bottom, for: .initialOffset)
            // 짧은 대화는 입력칸 쪽(아래)에 붙는다 — 위에 붙이면 마지막 말풍선과 입력칸 사이가 비었다(시안 B 04 는 위가 빈다).
            .defaultScrollAnchor(.bottom, for: .alignment)
            .onScrollTargetVisibilityChange(idType: String.self, threshold: 0.5) { visible in
                topVisibleID = ChatAutoLoadRules.pinCandidate(visible)
            }
            .overlay(alignment: .top) {
                if store.olderRowState(for: peerID) == .loading { ChatOlderLoadingBadge() }
            }
            .scrollDismissesKeyboard(.interactively)
            .onScrollPhaseChange { _, phase in
                if phase == .interacting, !userScrolled { userScrolled = true }
                scrollIdle = phase == .idle
                // 멈춘 그 자리가 맨 위 근처면 이때만 부른다(②). 위치가 바뀔 때마다 부르면 쪽이 붙은 그 순간(자리 맞추기 전)의
                // 옛 거리에 속아 다음 쪽까지 잇달아 불렀고, 그 쪽은 자리 맞추기 없이 붙어 튀었다(12-05 진단 기록).
                if phase == .idle { autoLoadIfNearTop() }
            }
            .background(MobileTheme.background.ignoresSafeArea())
            .onScrollGeometryChange(for: ScrollMeasure.self) { geometry in
                ScrollMeasure(
                    contentHeight: geometry.contentSize.height,
                    distanceToBottom: geometry.contentSize.height + geometry.contentInsets.bottom - geometry.visibleRect.maxY,
                    containerHeight: geometry.containerSize.height,
                    bottomInset: geometry.contentInsets.bottom,
                    distanceToTop: geometry.contentOffset.y + geometry.contentInsets.top,
                    topInset: geometry.contentInsets.top
                )
            } action: { old, new in
                visibleHeight = max(0, new.containerHeight - new.topInset - new.bottomInset)
                // 〔1.0.23 ②〕 부를지는 스크롤이 멈출 때 본다(`onScrollPhaseChange`) — 여기선 거리만 적는다.
                lastTopDistance = new.distanceToTop
                lastContainerHeight = new.containerHeight
                let viewportChanged = abs(old.containerHeight - new.containerHeight) > 0.5
                    || abs(old.bottomInset - new.bottomInset) > 0.5
                follow.measured(contentHeight: new.contentHeight, distanceToBottom: new.distanceToBottom, viewportChanged: viewportChanged)
                // 키보드·입력칸·안내 줄로 보이는 틀이 줄었다 — 바닥에서 보던 사람은 계속 바닥을 본다.
                if viewportChanged, follow.isNearBottom {
                    // 틀이 다 바뀐 뒤(다음 차례)에 보낸다 — 같은 차례에 보내면 옛 틀 기준으로 멈췄다.
                    Task { @MainActor in
                        await Task.yield()
                        proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    }
                }
            }
            // 〔1.0.23 ③〕 지난 쪽이 붙었다(스토어가 붙일 때만 번호를 올린다) — 부를 때 화면 맨 위에 있던 말을 다시 맨 위에 둔다.
            // 예전처럼 **내용의** 맨 위 말을 맞추면 저절로 부르는 자리(맨 위에서 한 화면 안)에서 최대 한 화면이 튄다.
            // (12-05 UI 시험: `defaultScrollAnchor(.bottom, for: .sizeChanges)` · 늘어난 높이만큼 내리기 · `ScrollPosition` id 추적은 모두 20줄 넘게 튀었다.)
            .onChange(of: store.olderScrollAnchor) { _, anchor in
                guard anchor != nil else { return }
                // 같은 갱신 안에서 바로 — 한 박자 미루면(`Task.yield`) 튄 자리가 한 장면 보였다가 돌아왔다(12-05 화면 녹화).
                var transaction = Transaction()
                transaction.disablesAnimations = true
                if let pinned = pinnedID {
                    pinnedID = nil
                    withTransaction(transaction) { proxy.scrollTo(pinned, anchor: .top) }
                } else if follow.isNearBottom {
                    // 〔12-06〕 대화를 열 때 받은 첫 지난 쪽(`loadOlderOnOpenIfShort`)이 위에 붙었다 — 바닥(최신)을 보던 사람은 바닥에 둔다.
                    // 안 맞추면 스크롤 자리가 위에서 그대로라 붙은 만큼 예전 글 쪽으로 밀려 '돌아오면 예전 글만 보임'이 된다(강제 종료 팀장 인계 12-06).
                    // 내용이 자라 멀어진 것은 '올림'이 아니라(`MessagesScrollFollow.measured`) 이때 `isNearBottom` 은 붙기 전 값 그대로다.
                    withTransaction(transaction) { proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom) }
                }
            }
            .onChange(of: items.last?.id) { oldLast, _ in
                // 찌르기 줄도 "마지막 줄"이다 — 내가 맥에서 찌른 줄이 들어오면 바닥을 따라간다(`MessagesConversationItem.isMine`).
                // 〔1.0.24〕 직전 마지막 줄 뒤에 붙은 줄을 다 본다 — 하나라도 내 것이면 맨 밑 · 남의 글 수는 단추의 N.
                let arrival = MessagesScrollFollow.arrival(items, after: oldLast)
                if follow.lastItemChanged(isMine: arrival.anyMine, arrived: arrival.count) {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom) }
                }
            }
            .overlay(alignment: .bottom) {
                if follow.showsNewMessageButton || demoForcesNewMessageButton {
                    ChatNewMessagesButton(count: follow.unseenCount) {
                        follow.jumpedToBottom()
                        withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom) }
                    }
                }
            }
            // 〔1.0.28 맑은 유리 A〕 iOS 26 은 `safeAreaBar`(알약 밑 틈에 시스템 아래 흐림) · iOS 18 은 `safeAreaInset` 그대로.
            .liquidGlassBottomBar {
                MessagesComposerView(store: store, peerID: peerID)
            }
            // 〔답장〕 원글 부분을 눌렀다 — 대화에 있으면(없으면 지난 쪽을 상한까지 불러 보고) 그 말로 올라가 약 1초 밝힌다.
            // 원글이 사라졌거나 끝내 못 찾으면 움직이지 않는다.
            .onChange(of: replyJump) { _, request in
                guard let request else { return }
                Task { @MainActor in
                    guard let id = await store.revealReplyOriginal(request.reply, peerID: peerID), replyJump == request else { return }
                    // 지난 쪽이 막 붙었으면 자리 맞추기가 먼저 돈다 — 한 박자 뒤에 올라간다.
                    await Task.yield()
                    withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
                    highlightedID = id
                    try? await Task.sleep(for: .seconds(ChatReplyRules.highlightSeconds))
                    if highlightedID == id { highlightedID = nil }
                }
            }
        }
        .navigationTitle(header.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                // 〔새 디자인 3단계 · SCREENS §3〕 머리 가운데 = 얼굴 32 + 이름표(이름 type15 600 · 상태 type12 — 근무 중은 `working`).
                // 말풍선은 막대 뒤로 지나간다(옛 아래 유리 이름표 · 바탕 띠는 없앴다). 보이스오버는 이름표가 읽는다(얼굴은 숨김).
                HStack(spacing: 8) {
                    Group {
                        if let avatarName = header.avatarName {
                            // 〔1.0.25 · F16〕 탈퇴한 상대 = '탈' 이니셜 원(목록 줄과 같은 `DeletedPersonFace` 규칙).
                            let peerDeleted = store.isPeerDeleted(peerID)
                            PersonAvatar(
                                name: peerDeleted ? DeletedPersonFace.name : avatarName,
                                status: peerDeleted ? nil : presence?.status,
                                url: DeletedPersonFace.photoURL(avatarURL, deleted: peerDeleted),
                                userID: DeletedPersonFace.lookupUserID(peerID, deleted: peerDeleted),
                                size: MessagesConversationNameplate.avatarSize,
                                ringColor: MobileTheme.background,
                                scalesWithText: false
                            )
                        } else {
                            // 이름을 모른다 — "대" 이니셜 원을 세우면 "대화"라는 사람처럼 보였다.
                            Image(systemName: MessagesConversationHeader.unknownAvatarSymbol)
                                .font(.system(size: MessagesConversationNameplate.avatarSize - 4, weight: .regular))
                                .foregroundStyle(MobileTheme.label2)
                                .frame(width: MessagesConversationNameplate.avatarSize, height: MessagesConversationNameplate.avatarSize)
                        }
                    }
                    .profileTap(profileOpener(header))
                    .accessibilityHidden(true)
                    MessagesConversationNameplate(header: header, presence: presence, statusMessage: statusMessage, isFocused: peerFocused)
                        .profileTap(profileOpener(header))
                }
            }
            // 〔1.0.24 · A05〕 이 대화 알림 끄기 — ⋯ 바로 앞(안드로이드 판 13 과 같은 자리).
            ToolbarItem(placement: .topBarTrailing) {
                muteBell
            }
            ToolbarItem(placement: .topBarTrailing) {
                moreMenu
            }
        }
        .overlay(alignment: .top) {
            if let notice = store.mutes.notice {
                MessageMuteNoticeLine(notice: notice)
            } else if let notice = store.reactions.notice {
                // 〔1.0.25 · 이모지 반응〕 실패 한 줄(되돌린 뒤 · 2.5초) — 알림 끄기 한 줄과 같은 자리 · 같은 꼴.
                ChatReactionNoticeLine(text: notice.text, serial: notice.serial)
            } else if let notice = store.unsendNotice {
                // 〔1.0.27 · A06〕 지우기 실패 한 줄('보낸 지 10분이 지나 지울 수 없어요' 등) — 같은 자리 · 같은 꼴.
                ChatReactionNoticeLine(text: notice.text, serial: notice.serial)
            }
        }
        // 〔1.0.27 · A06〕 [지우기] 확인 — 그룹 가리기 확인과 같은 아래 시트(빨강 단추). 서버를 부르는 곳은 이 시트 하나다.
        .sheet(item: $unsendTarget) { entry in
            AingConfirmSheet(
                title: ChatUnsendText.confirmTitle,
                message: ChatUnsendText.confirmBodyDirect,
                confirmTitle: ChatUnsendText.action,
                cancelTitle: ChatUnsendText.cancel,
                destructive: true,
                onConfirm: {
                    unsendTarget = nil
                    Task { await store.unsend(entry) }
                },
                onCancel: { unsendTarget = nil }
            )
        }
        // 차단 확인 — **차단을 부르는 곳은 이 시트 하나다**(메뉴는 열기만 한다).
        .sheet(isPresented: $showsBlockConfirm) {
            MessagesBlockConfirmSheet(
                peerName: store.peerName(for: peerID) ?? header.title,
                onConfirm: confirmBlock,
                onClose: { showsBlockConfirm = false }
            )
        }
        .sheet(item: $reportTarget) { target in
            MessagesReportSheet(
                store: store,
                target: target,
                onSent: { blocked in
                    reportTarget = nil
                    // 신고하면서 차단했으면 이 대화는 이미 사라졌다 — 목록으로 빠져나온다.
                    if blocked { dismiss() }
                },
                onClose: { reportTarget = nil }
            )
        }
        .sheet(item: $profile, onDismiss: {
            if blockedFromProfile { dismiss() }
        }) { key in
            if let groups = store.context.links.groups {
                GroupPersonSheet(groups: groups, key: key, messages: store, router: store.context.router, now: { store.context.clock.now() },
                                 onBlocked: { blockedFromProfile = true })
            }
        }
        // 사진 크게 보기(폰 1.0.19) · 고른 사진 미리 보기(보내기 전 — 보내는 중엔 밀어 닫기를 막는다).
        .fullScreenCover(item: $photoViewer) { photo in
            MessagesPhotoViewer(photo: photo, context: store.photoContext) { photoViewer = nil }
        }
        .sheet(item: Binding(get: { store.photoDraft(for: peerID) }, set: { if $0 == nil { store.cancelPhotoDraftFromPreview() } })) { draft in
            MessagesPhotoPreviewSheet(store: store, peerID: peerID, draft: draft)
                .interactiveDismissDisabled(store.isSending)
        }
        .onAppear { store.conversationDidAppear(peerID: peerID, token: token) }
        .onDisappear { store.conversationDidDisappear(token: token) }
        #if DEBUG
        .task {
            MessagesDemoLaunch.seedComposerIfRequested(store: store, peerID: peerID)
            #if DEBUG
            // 〔1.0.25 · 이모지 반응〕 캡처 전용(`-AingCheckDemoReactions`) — 한결 대화에 칩을 싣는다.
            if store.context.isDemo, MobileDemoGroups.reactionsScene() != nil {
                let id = { (tail: String) in "d0000000-0000-4000-8000-00000000\(tail)" }
                store.reactions.demoSeed([
                    id("e001"): [ChatReactionChip(kind: .heart, count: 1, mine: true)],
                    id("e002"): [ChatReactionChip(kind: .thumbsUp, count: 1, mine: false)],
                    id("e00a"): [ChatReactionChip(kind: .check, count: 1, mine: true), ChatReactionChip(kind: .laugh, count: 1, mine: false)],
                ])
            }
            #endif
        }
        #endif
    }

    /// 오른쪽 위 ··· — [신고하기] · [차단하기](파괴적). 메뉴는 **시트만 연다**.
    /// 〔1.0.24 · A05〕 켜짐 = 종(글자색) · 꺼짐 = 빗금 종(옅은 회색). 읽기 `ok` 전 · 함수 없음 · 탈퇴한 상대 · 나 자신이면 서지 않는다.
    @ViewBuilder private var muteBell: some View {
        let mutes = store.mutes
        if mutes.showsBell(for: peerID, me: store.context.session.userID,
                           peerDeleted: store.readOnlyBlock(for: peerID) == .peerDeleted) {
            let muted = mutes.isMuted(peerID)
            Button {
                Task { await mutes.toggle(peerID) }
            } label: {
                Image(systemName: MessageMuteBell.symbol(muted: muted))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(muted ? MobileTheme.label3 : MobileTheme.label)
            }
            .disabled(mutes.isBusy(peerID))
            .accessibilityLabel(Text(MessageMuteBell.actionLabel(muted: muted)))
            .accessibilityValue(Text(MessageMuteBell.stateValue(muted: muted)))
        }
    }

    private var moreMenu: some View {
        Menu {
            Button {
                reportTarget = MessagesReportTarget(peerID: peerID, peerName: peerDisplayName)
            } label: {
                Label(BlockReportText.reportAction, systemImage: "exclamationmark.bubble")
            }
            Button(role: .destructive) {
                showsBlockConfirm = true
            } label: {
                Label(BlockReportText.blockAction, systemImage: "nosign")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(MobileTheme.label)
        }
        .tint(MobileTheme.label)
        .accessibilityLabel(Text(BlockReportText.menuAccessibilityLabel))
    }

    /// 〔1.0.23〕 머리 얼굴 · 이름표 → 사람 프로필(연 그룹 = 고른 그룹이 겹치면 그것, 아니면 겹치는 첫 그룹 — 없으면 '같은 그룹 아님').
    /// 그룹 화면 문이 닫혔거나 이름을 모르면 nil — 지금 모습 그대로 눌리지 않는다.
    private func profileOpener(_ header: MessagesConversationHeader) -> (() -> Void)? {
        // 탈퇴한 상대는 프로필을 열지 않는다(맥 · 안드로이드와 같다 — 프로필 검토 R-1).
        guard header.avatarName != nil, store.context.links.groups?.isVisible == true,
              store.readOnlyBlock(for: peerID) != .peerDeleted else { return nil }
        let name = store.peerName(for: peerID) ?? header.title
        return { profile = PersonProfileKey(userID: peerID, fallbackName: name, groupID: nil, origin: .conversation) }
    }

    /// 시트·신고에 싣는 상대 이름(모르면 대화 머리 글자와 같은 폴백).
    private var peerDisplayName: String {
        store.peerName(for: peerID) ?? MessagesConversationHeader.fallbackTitle
    }

    /// 받은 말풍선을 길게 눌러 그 **메시지 한 건**을 신고한다(id 를 싣는다 — 운영자가 무엇을 볼지 정해진다).
    private func reportMessage(_ entry: MessageHistoryEntry) {
        reportTarget = MessagesReportTarget(
            peerID: peerID,
            peerName: entry.peerName,
            messageID: entry.id,
            messageBody: entry.body
        )
    }

    /// 확인 시트의 [차단하기]. 낙관적으로 지우고(스토어) 목록으로 빠져나온다 — 서버 응답을 기다리지 않는다.
    private func confirmBlock() {
        showsBlockConfirm = false
        store.blockPeer(peerID)
        dismiss()
    }

    /// 데모 스크린샷 고리(`-AingCheckDemoMessages newbutton`). Release 에서는 늘 false.
    private var demoForcesNewMessageButton: Bool {
        #if DEBUG
        MessagesDemoLaunch.forcesNewMessageButton(isDemo: store.context.isDemo)
        #else
        false
        #endif
    }

    /// 〔1.0.23 ②③〕 멈춘 자리가 맨 위 근처면 지난 쪽을 부르고, 그때 화면 맨 위의 말을 쥔다.
    private func autoLoadIfNearTop() {
        guard ChatAutoLoadRules.shouldLoad(canLoad: store.olderRowState(for: peerID) == .button, userScrolled: userScrolled,
                                           scrollIdle: scrollIdle, distanceToTop: lastTopDistance, containerHeight: lastContainerHeight)
        else { return }
        pinnedID = topVisibleID ?? ChatAutoLoadRules.pinCandidate(store.conversationItems(for: peerID).map(\.id))
        store.autoLoadOlderIfNeeded(peerID: peerID)
    }

    @ViewBuilder
    private var emptyState: some View {
        let state = MessagesConversationRules.emptyState(loaded: store.historyLoaded, failed: store.historyFailed)
        EmptyStateView(
            systemImage: state.symbol,
            title: state.title,
            message: state.hint,
            actionTitle: state.showsRetry ? MobileLoadText.retry : nil,
            action: state.showsRetry ? { Task { await store.retryConversation(peerID: peerID) } } : nil
        )
        .padding(.top, 40)
    }

    /// 〔1.0.25 · 이모지 반응〕 칩 · 고르개 누르기 — 지금 반응을 달 수 있는 말이고 그 말 왕복이 없을 때만(nil = 칩은 그리되 누를 수 없음 · 메뉴 없음).
    private func reactAction(_ entry: MessageHistoryEntry) -> ((ChatReactionKind) -> Void)? {
        guard store.canReact(peerID: peerID, messageID: entry.id), !store.reactions.isBusy(entry.id) else { return nil }
        let id = entry.id
        return { kind in Task { await store.reactions.react(messageID: id, kind: kind) } }
    }

    @ViewBuilder
    private func row(_ item: MessagesConversationItem) -> some View {
        switch item {
        case .day(_, let label):
            MessagesDaySeparator(label: label)
        case .poke(let line):
            // 찌르기 줄 — 말풍선이 아니라 가운데 작은 회색 줄이다. 답장·읽음 표시·신고 대상이 아니다.
            MessagesPokeLogRow(line: line)
        case .bubble(let line):
            // 신고는 **받은 말풍선만**이다 — 내 말을 내가 신고하는 길은 만들지 않는다(그 메뉴는 뜻이 없다).
            // 〔1.0.27 · A06〕 지운 글은 자리표 · [지우기]는 문 · 내 말 · 10분 안일 때만(확인 시트를 연다).
            let entry = line.entry
            let now = store.context.clock.now()
            // 〔답장〕 [답장]은 문 · 답할 수 있는 말일 때만(띠를 걸고 쓰기 칸에 커서) · 원글 부분 누름은 원글로.
            MessagesBubbleRow(line: line, onReport: line.entry.isMine ? nil : { reportMessage(line.entry) },
                              photoContext: store.photoContext, onOpenPhoto: { photoViewer = $0 },
                              reactions: store.reactions.chips(for: entry.id), onPickReaction: reactAction(entry),
                              isUnsent: store.isUnsentPlaceholder(entry),
                              onUnsend: store.canUnsend(entry, now: now) ? { unsendTarget = entry } : nil,
                              now: store.context.clock.now,
                              onStartReply: store.canReply(entry, peerID: peerID) ? { store.beginReply(to: entry, peerID: peerID) } : nil,
                              onJumpToReply: { replyJump = ChatReplyJumpRequest(reply: $0) })
                .chatReplyHighlight(highlightedID == entry.id)
                // 말한 쪽이 바뀌면 조금 더 띄운다(시안 `.b-gap` 10 = 줄 간격 3 + 7).
                .padding(.top, line.startsGroup ? 7 : 0)
        case .pending(let pending):
            MessagesPendingBubbleRow(item: pending)
        }
    }
}

private struct ScrollMeasure: Equatable {
    var contentHeight: Double
    var distanceToBottom: Double
    var containerHeight: Double
    var bottomInset: Double
    /// 〔1.0.23〕 보이는 칸 위 끝 ↔ 내용 맨 위(점). 지난 글 저절로 부르기의 재료.
    var distanceToTop: Double
    /// 〔1.0.24〕 보이는 높이 재료(빈 곳 누름 칸).
    var topInset: Double
}

/// 머리 가운데 이름표(〔새 디자인 3단계 · SCREENS §3〕 얼굴 32 오른쪽): 이름 `type15` 600(+ '집중 중' 칩) / 상태 한 줄 `type12` 500
/// ("● 근무 중 · 서울" — 근무 중이면 `working`, 아니면 `label2` · 상태메시지가 있으면 같은 줄 뒤에 ' · ' 로 잇고 꼬리 줄임).
/// 두 줄이라 막대 높이를 넘지 않는다. 그룹 대화방 머리와 같은 꼴.
private struct MessagesConversationNameplate: View {
    static let avatarSize: CGFloat = 32

    let header: MessagesConversationHeader
    let presence: MessagesPeerPresence?
    /// 상대의 상태메시지(v0.3.51). 있으면 근무 줄 아래 한 줄(꼬리 줄임표) — 이름표가 한 줄 자랄 뿐 머리 모양은 그대로다.
    var statusMessage: String? = nil
    /// 상대가 집중 중인가(1.0.17 · 대표 요청 5 — `MessagesStore.isPeerFocused`). 이름 옆 '집중 중' 칩(맥 대화 머리 `MessagePeerFocusChip` 의 폰 짝).
    /// **이름표 높이를 늘리지 않는다** — 칩은 이름 줄 안에 서고(small 18pt ≈ 이름 줄 높이), 폭은 이름이 양보한다(꼬리 줄임표).
    var isFocused: Bool = false

    var body: some View {
        let line = MessagesPresenceRules.headerLine(presence)
        let working = presence?.status == .working
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(header.title)
                    .font(MobileTheme.type15Strong)
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                if isFocused {
                    FocusChip(text: MessagesFocusText.conversationChip)
                }
            }
            if line != nil || statusMessage != nil {
                HStack(spacing: 4) {
                    if let status = presence?.status, status != .off {
                        StatusDot(status, size: 6)
                    }
                    if let line {
                        Text(line)
                            .foregroundStyle(working ? MobileTheme.working : MobileTheme.label2)
                            .fixedSize()
                    }
                    if let statusMessage {
                        if line != nil {
                            Text("·").foregroundStyle(MobileTheme.label3Text)
                        }
                        Text(statusMessage)
                            .foregroundStyle(MobileTheme.label2)
                            .truncationMode(.tail)
                    }
                }
                .font(MobileTheme.type12Regular)
                .lineLimit(1)
                .frame(maxWidth: 220, alignment: .leading)
            }
        }
        // 이름표는 막대 안 작은 머리다 — 가장 큰 글자에서 막대를 넘지 않게 상한을 둔다(보이스오버는 글자 그대로 읽는다).
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text([header.accessibilityLabel, isFocused ? MessagesFocusText.accessibility : nil, line,
                                  statusMessage.map { "상태메시지 \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 줄 모양

/// 날짜 줄("오늘" / "어제" / "9월 8일") — 선·캡슐 없이 가운데 작은 글자(시안 `.b-day`).
struct MessagesDaySeparator: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(MobileTheme.label2)
            .fixedSize()
            .frame(maxWidth: .infinity)
            .padding(.top, 11)
            .padding(.bottom, 5)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 말풍선 한 줄. 받은 것은 왼쪽(회색 `bubbleIn`), 보낸 것은 오른쪽(`accentFill` · 흰 글자). 곁 글자("1 13:52")는 말풍선 바깥 아래쪽에
/// **가로로** — 세로로 쌓으면 연속 말풍선에서 어느 말풍선의 1 인지 헷갈렸다(비평 04).
/// 〔1.0.27 · A06〕 길게 누르면 말풍선 덮개(반응 막대 · 메뉴 카드 — `ChatPressOverlay`). 글 · 이모티콘 · 사진 · 지운 글 자리표가 같은 덮개다.
struct MessagesBubbleRow: View {
    let line: MessagesBubbleLine
    /// [이 메시지 신고하기]. nil 이면 메뉴에 신고가 없다(내 말풍선).
    var onReport: (() -> Void)?
    /// 사진 말풍선이 그림을 받는 묶음(폰 1.0.19 — 사진이 없는 줄은 안 쓴다).
    var photoContext: MessagesPhotoBubbleContext?
    /// 사진을 눌러 크게 본다.
    var onOpenPhoto: ((MessagePhotoAttachment) -> Void)?
    /// 〔1.0.25 · 이모지 반응〕 이 말의 칩(없으면 빈 배열 — 문이 닫혀도 받은 칩은 그린다).
    var reactions: [ChatReactionChip] = []
    /// 〔1.0.25 · 이모지 반응〕 칩 · 반응 막대 누르기(nil = 누를 수 없음 · 막대 없음). 1:1 은 누른 사람 목록이 없다(둘뿐).
    var onPickReaction: ((ChatReactionKind) -> Void)?
    /// 〔1.0.27 · A06〕 지운 글 자리표(서버 본문이 정확히 '지운 글이에요' ∧ 사진 없음 · 방금 지움).
    var isUnsent = false
    /// 〔1.0.27 · A06〕 [지우기] — 확인 시트를 연다(내 글 · 10분 안 · 문 열림). nil = 줄 없음.
    var onUnsend: (() -> Void)?
    /// 덮개 카드 맨 위 보낸 때('오늘 13:52')의 지금.
    var now: () -> Date = { .now }
    /// 〔답장〕 메뉴 맨 위 [답장] — 쓰기 칸 위 띠를 이 말로 건다(문 · 답할 수 있는 말일 때만 · nil = 줄 없음).
    var onStartReply: (() -> Void)? = nil
    /// 〔답장〕 말풍선 안 원글 부분 누름 → 원글로 올라가기.
    var onJumpToReply: ((ChatReplyTo) -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(ChatPressPresenter.self) private var press: ChatPressPresenter?
    /// 말풍선의 화면 좌표(덮개가 같은 자리에 떠오른다).
    @State private var bubbleFrame: CGRect = .zero

    /// 말풍선 반대쪽 최소 여백(시안 말풍선 최대 폭 약 73%). 큰 글자에서는 줄인다 — 시각 글자까지 커지면 받은 말풍선이 네 글자 폭으로 좁아졌다(AX3 실측).
    private var oppositeInset: CGFloat { dynamicTypeSize.isAccessibilitySize ? 24 : 64 }

    var body: some View {
        let entry = line.entry
        VStack(alignment: entry.isMine ? .trailing : .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 6) {
                if entry.isMine {
                    Spacer(minLength: oppositeInset)
                    meta
                    pressable
                } else {
                    pressable
                    meta
                    Spacer(minLength: oppositeInset)
                }
            }
            // 〔1.0.25 · 이모지 반응〕 말풍선 밑 4 · 알약 줄(시각 글자는 말풍선 옆 그대로).
            if !reactions.isEmpty {
                ChatReactionChipRow(chips: reactions, isMine: entry.isMine, onTap: onPickReaction)
            }
        }
        .frame(maxWidth: .infinity, alignment: entry.isMine ? .trailing : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
        // 보이스오버는 길게 누르기를 못 한다 — 덮개 카드의 줄을 같은 차례의 동작으로 단다(복사 · 번역 · 신고 · 지우기).
        // 줄이 요소 하나(children: .ignore)라 링크 글자에 닿을 수 없다 — 링크마다 "링크 열기: 글 (호스트)" 동작을 단다(1.0.17).
        // 여는 문은 손가락 누름과 같은 한 곳이다(`MessagesBubbleLinkDoor` — 스킴 검사 두 겹).
        .accessibilityActions {
            if let copyText { Button(MessagesBubbleCopy.title) { MessagesBubbleCopy.copy(copyText) } }
            ForEach(linkActions, id: \.self) { link in
                Button(link.title) { MessagesBubbleLinkDoor.open(link.url) }
            }
            ForEach(menuRows.filter { $0 != .copy }, id: \.self) { row in
                Button(row.title(group: false), action: action(for: row))
            }
            // 〔답장〕 원글로 올라가기(손가락은 말풍선 윗부분을 누른다).
            if let jumpToReply { Button(ChatReplyText.jumpAction, action: jumpToReply) }
            // [반응 달기] — 덮개를 연다(반응 막대의 여섯 칸에 닿는다).
            if showsReactionBar, let openPress { Button(ChatReactionText.react, action: openPress) }
            // 줄이 요소 하나라 칩에 따로 닿을 수 없다 — 칩마다 '반응 지우기/달기' 동작(이름에 그림 이름을 붙여 갈린다).
            if let onPickReaction {
                ForEach(reactions) { chip in
                    Button("\(ChatReactionText.chipAction(chip)): \(chip.kind.name)") { onPickReaction(chip.kind) }
                }
            }
        }
        .accessibilityValue(Text(reactions.map(ChatReactionText.chipLabel).joined(separator: " · ")))
    }

    // MARK: 〔1.0.27 · A06〕 덮개

    /// 이모티콘 그림 — 이 줄의 판정은 여기 한 곳(자리 말풍선과 같은 `AingStickerArt.drawable`).
    private var drawnSticker: (sticker: AingSticker, art: Image)? { AingStickerArt.drawable(for: line.entry.body) }

    /// 〔답장 · 안 B〕 이 말의 원글 요약(지운 글 자리표엔 없다 — 서버도 null 을 준다).
    private var reply: ChatReplyTo? { isUnsent ? nil : line.entry.replyTo }

    /// 원글로 올라가기(사라진 원글 · 부르는 쪽이 없으면 nil).
    private var jumpToReply: (() -> Void)? {
        guard let reply, reply.canJump, let onJumpToReply else { return nil }
        return { onJumpToReply(reply) }
    }

    private var subjectKind: ChatPressSubject.Kind {
        if isUnsent { return .unsent }
        if line.entry.photo != nil { return .photo(hasCaption: line.entry.photoCaption != nil) }
        if drawnSticker != nil { return .sticker }
        return .text
    }

    /// 카드 줄(차례 · 나오는 때는 `ChatPressMenu.rows` — 1:1 은 가리기 · 차단이 없다(차단은 머리 ⋯)).
    private var menuRows: [ChatPressRow] {
        ChatPressMenu.rows(ChatPressSubject(kind: subjectKind, isMine: line.entry.isMine),
                           translationAvailable: ChatPressTranslation.isAvailable, canReport: onReport != nil,
                           canHide: false, canBlock: false, canUnsend: onUnsend != nil, canReply: !isUnsent && onStartReply != nil)
    }

    /// 반응 막대 — 달 수 있는 말만(지운 글 · 문 닫힘이면 막대를 세우지 않는다).
    private var showsReactionBar: Bool { !isUnsent && onPickReaction != nil }

    /// [복사]가 담을 글 — 말풍선 글 전체(1:1 은 서버 본문 그대로 · 이모티콘은 토큰째 · 사진은 설명). 지운 글 · 설명 없는 사진은 nil.
    private var copyText: String? {
        switch subjectKind {
        case .unsent, .hidden: nil
        case .photo: line.entry.photoCaption
        case .text, .sticker: line.entry.body
        }
    }

    /// 길게 누르기 — 줄도 막대도 없으면(내 지운 글 자리표) 아무것도 열지 않는다.
    private var openPress: (() -> Void)? {
        guard let press, ChatPressMenu.opens(rows: menuRows, showsReactionBar: showsReactionBar) else { return nil }
        return { press.present(makeRequest()) }
    }

    private func makeRequest() -> ChatPressRequest {
        let entry = line.entry
        return ChatPressRequest(
            frame: bubbleFrame,
            isMine: entry.isMine,
            sentLine: ChatPressText.sentLine(entry.createdAt, now: now()),
            reactions: showsReactionBar ? onPickReaction.map { (mine: ChatReactionRules.mine(reactions), pick: $0) } : nil,
            items: menuRows.map { ChatPressItem(row: $0, title: $0.title(group: false), action: action(for: $0)) },
            bubble: AnyView(bubbleReplica)
        )
    }

    private func action(for row: ChatPressRow) -> () -> Void {
        switch row {
        case .copy:
            let text = copyText
            return { if let text { MessagesBubbleCopy.copy(text) } }
        case .translate:
            let text = ChatMarkdown.plainPreview(line.entry.body)
            return { [press] in press?.translating = text }
        case .report: return onReport ?? {}
        case .unsend: return onUnsend ?? {}
        case .reply: return onStartReply ?? {}
        case .hide, .unhide, .block: return {}
        }
    }

    /// 덮개에 떠오를 말풍선(얼굴 · 시각 · 알약 없이 — 누를 것 없는 사본).
    @ViewBuilder private var bubbleReplica: some View {
        let entry = line.entry
        if isUnsent {
            ChatUnsentPlaceholder()
        } else if let photo = entry.photo {
            VStack(alignment: entry.isMine ? .trailing : .leading, spacing: MessagePhotoLayout.captionSpacing) {
                if let reply { ChatReplyMediaQuote(reply: reply, isMine: entry.isMine) }
                MessagesPhotoBubble(photo: photo, context: photoContext) {}
                if let caption = entry.photoCaption { MessagesBubbleText(text: caption, isMine: entry.isMine) }
            }
        } else if let drawn = drawnSticker {
            VStack(alignment: entry.isMine ? .trailing : .leading, spacing: ChatReplyStyle.mediaGap) {
                if let reply { ChatReplyMediaQuote(reply: reply, isMine: entry.isMine) }
                MessagesStickerBubble(art: drawn.art)
            }
        } else {
            MessagesBubbleText(text: AingStickerText.preview(for: entry.body), isMine: entry.isMine, reply: reply)
        }
    }

    /// 말풍선 + 화면 좌표(덮개 자리).
    private var pressable: some View {
        bubbleContent
            .chatPressFrame($bubbleFrame)
    }

    /// 이 말풍선의 링크들(보이스오버 동작). 그림 말풍선은 글이 "아잉이 기쁨"이라 링크가 없다.
    private var linkActions: [MessagesBubbleMarkdown.LinkAction] {
        isUnsent ? [] : MessagesBubbleMarkdown.linkActions(AingStickerText.preview(for: line.entry.body))
    }

    /// 본문이 아잉이 이모티콘 하나면 **글자 대신 그림**이다(1.0.12). 아니면 예전 그대로 글자 말풍선이다.
    ///
    /// ★ **판정하는 자리는 `AingStickerArt.drawable` 하나다.** 자리 말풍선(`MessagesPendingBubbleRow`)도 같은 함수를
    ///   부른다 — 한쪽이 `AingSticker.parse` 만 보면 번들이 깨진 배포본에서 두 자리가 갈리고(그림을 그릴 수 있다고
    ///   센 쪽과 못 그린 쪽), 보낸 순간엔 글자였다가 이력이 오면 그림이 되는 꼴이 된다(맥 v0.3.62 의 그 사고).
    ///   그림을 못 읽으면 **빈 말풍선이 아니라 지금 그대로의 글자 말풍선**으로 접는다.
    ///
    /// 〔1.0.27 · A06〕 길게 누르기는 모든 갈래가 같은 덮개다 — 글 칸은 UIKit 길게 누르기(`onLongPress`), 그림 · 사진 · 자리표는 SwiftUI 손짓.
    @ViewBuilder
    private var bubbleContent: some View {
        if isUnsent {
            // 〔1.0.27 · A06〕 지운 글 — 그룹 '가린 글'과 같은 꼴의 자리표(내 쪽 정렬 · 시각 · 읽음 '1' 은 그대로).
            ChatUnsentPlaceholder()
                .chatPressGesture(openPress)
        } else if let photo = line.entry.photo {
            // 사진 말풍선(폰 1.0.19) — 그림 · (있으면) 설명 글. 〔답장〕 답장이면 그림 위에 원글 판.
            VStack(alignment: line.entry.isMine ? .trailing : .leading, spacing: MessagePhotoLayout.captionSpacing) {
                if let reply {
                    ChatReplyMediaQuote(reply: reply, isMine: line.entry.isMine, onTap: jumpToReply, onLongPress: openPress)
                }
                MessagesPhotoBubble(photo: photo, context: photoContext) {
                    // 길게 눌러 덮개를 연 손을 떼며 들어온 누름은 크게 보기가 아니다.
                    if press?.isPresenting != true { onOpenPhoto?(photo) }
                }
                .chatPressGesture(openPress)
                if let caption = line.entry.photoCaption {
                    MessagesBubbleText(text: caption, isMine: line.entry.isMine, onLongPress: openPress)
                }
            }
        } else if let drawn = drawnSticker {
            VStack(alignment: line.entry.isMine ? .trailing : .leading, spacing: ChatReplyStyle.mediaGap) {
                // 〔답장〕 답장이면 그림 위에 원글 판(그림은 말풍선 바탕이 없다).
                if let reply {
                    ChatReplyMediaQuote(reply: reply, isMine: line.entry.isMine, onTap: jumpToReply, onLongPress: openPress)
                }
                MessagesStickerBubble(art: drawn.art)
                    .contentShape(Rectangle())
                    .chatPressGesture(openPress)
            }
        } else {
            // 그림 길이 아니면 글자 말풍선이다. ★ 번들 그림을 못 읽은 이모티콘은 **날것 토큰이 아니라**
            // "아잉이 기쁨"으로 접는다 — `AingStickerArt` 머리말의 계약이고 맥이 하는 것과 같다(`[아잉:기쁨]` 은
            // "깨진 메시지"로 읽힌다). 평범한 본문은 `preview` 가 **손대지 않고** 그대로 돌려준다.
            // [복사]는 `entry.body` 원문 그대로다 — 이 줄은 **보여 주는 글자**만 바꾼다.
            // 〔답장 · 안 B〕 답장이면 말풍선 안 윗부분에 라벨 · 원글 한 줄 · 가는 선(누르면 원글로).
            MessagesBubbleText(text: AingStickerText.preview(for: line.entry.body), isMine: line.entry.isMine, onLongPress: openPress,
                               reply: reply, onTapReply: jumpToReply)
        }
    }

    @ViewBuilder
    private var meta: some View {
        if line.showsUnreadOne || line.showsTime {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if line.showsUnreadOne {
                    Text(MessagesConversationRules.unreadOneText)
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(MobileTheme.chatAccent)
                }
                if line.showsTime {
                    Text(line.clockText)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(MobileTheme.label2)
                }
            }
            .padding(.bottom, 2)
            .fixedSize()
            // 곁 글자(1 · 시각)는 본문만큼 키우지 않는다 — 본문 폭을 먹는다. 보이스오버는 줄 전체 라벨로 읽는다.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    /// 줄 전체 보이스오버. 이모티콘이면 날것 토큰(`[아잉:기쁨]`)이 아니라 이름으로 읽힌다("아잉이 기쁨").
    ///
    /// ★ 그림 안에는 이미 문구가 구워져 있지만(`AingStickerArt.labeledImage`) 이 줄은
    ///   `accessibilityElement(children: .ignore)` 라 **그 라벨이 줄 라벨에 섞이지 않는다** — 여기를 안 바꾸면
    ///   보이스오버가 대괄호 토큰을 또박또박 읽는다. 평범한 한 줄 본문은 한 글자도 안 바뀐다.
    /// 1.0.17: 서식 기호(`## ` · `**` · `[글](주소)`)도 벗겨 읽는다 — `ChatMarkdown.plainPreview`(이모티콘 규칙을 먼저 거친다 · 맥 한 줄 자리와 같은 함수).
    ///   링크가 여는 곳은 링크마다 단 동작 이름이 말한다("링크 열기: 글 (호스트)").
    private var accessibilityText: String {
        let entry = line.entry
        let spoken = isUnsent ? ChatUnsendRules.placeholder
            : entry.photo == nil ? ChatMarkdown.plainPreview(entry.body)
            : [MessagePhotoText.photoAccessibility, entry.photoCaption].compactMap { $0 }.joined(separator: ", ")
        // 〔답장〕 답장이면 '○○님에게 답장, 원글 한 줄' 다음에 답장 글을 읽는다.
        let replied = reply.map { "\(ChatReplyText.spoken($0)), \(spoken)" } ?? spoken
        var parts = [(entry.isMine ? "나" : entry.peerName) + ": " + replied, line.clockText]
        if line.showsUnreadOne { parts.append(MessagesConversationRules.unreadOneAccessibilityLabel) }
        return parts.joined(separator: ", ")
    }
}

/// 말풍선 복사(덮개 [복사] · 보이스오버 동작). 늘 말풍선 글 전체 원문을 담는다 — 맥 [복사]의 "고른 글자가 없으면 원문"과
/// 같은 규칙이다(`ChatMarkdownCopy.menuText`). 원문은 서식 기호 · 이모티콘 토큰 그대로라 붙여넣어 다시 보내면 같은 꾸밈 · 같은 그림이 된다.
/// 붙여넣기판에는 서식 없는 글자만 쓴다(`string`). 〔1.0.27 · A06〕 글 일부를 골라 복사하던 길(1.0.17)은 없어졌다.
enum MessagesBubbleCopy {
    static let title = MessagesBubbleCopyText.title

    @MainActor
    static func copy(_ body: String) {
        UIPasteboard.general.string = body
    }
}

/// 말풍선 링크를 여는 **한 문**(손가락 누름 · 보이스오버 동작). 스킴 검사(`MessagesBubbleMarkdown.follow` → `ChatMarkdown.isOpenable`)를
/// 지난 http·https 만 시스템에 넘긴다 — 기본 브라우저(유니버설 링크면 그 앱)가 연다.
@MainActor
enum MessagesBubbleLinkDoor {
    static func open(_ url: URL) {
        MessagesBubbleMarkdown.follow(url) { UIApplication.shared.open($0) }
    }
}

/// 링크 누름 인식기의 대리자 — **링크 글자 위에서, 고르는 중이 아닐 때만** 누름을 시작시킨다. 그 밖의 누름은 인식기가 아예 시작하지 않아
/// 스크롤 · 길게 누르기(iOS 고르기) · 고른 것을 지우는 누름 · 다른 손짓이 글 칸 그대로다.
///
/// ★ 말풍선 뷰의 `UIView.gestureRecognizerShouldBegin(_:)` 를 재정의하지 않는다 — 그 메서드는 이 뷰를 지나는 **다른 인식기**(바깥 스크롤
///   끌기 · 글 칸의 고르기 인식기)에도 불릴 수 있어, 링크 밖에서 false 를 주면 말풍선 위 스크롤 · 고르기까지 막힐 수 있다. 이 인식기 하나만 따로 묻는다.
/// ★ 고르는 중(고른 글자가 있다)엔 시작하지 않는다(`MessagesBubbleSelection.linkToOpen`) — 그때 링크 위 한 번 누름은 고른 것을 지우는 누름이다.
@MainActor
final class MessagesBubbleLinkTapGate: NSObject, UIGestureRecognizerDelegate {
    weak var bubble: MessagesBubbleTextUIView?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let bubble else { return false }
        return bubble.tapTarget(at: gestureRecognizer.location(in: bubble)) != nil
    }
}

/// 말풍선 글자 + 바탕(시안 `.b-bub`: 16pt · 안쪽 8/13/9 · 반경 19). 보내는 중 자리 말풍선도 같은 모양을 흐리게 쓴다.
/// 안쪽 여백은 SwiftUI padding 이 아니라 **글 칸 안**이다(`MessagesBubbleTextLayout.bubbleInsets`) — 여백 띠를 길게 눌러도 덮개가 뜬다.
/// 바탕(둥근 판)만 SwiftUI 가 그린다. 〔1.0.24〕 그룹 대화방 말풍선도 이 칸이다 — `format` 은 그룹이 넘긴다.
struct MessagesBubbleText: View {
    static let cornerRadius: CGFloat = 19

    let text: String
    let isMine: Bool
    var isPending = false
    /// 꾸밈 폭 — 1:1 은 늘 `.full`. 그룹은 서버 스위치(`GroupsStore.chatFormat`).
    var format: ChatMarkdownFormat = .full
    /// 〔1.0.25 · '@이름'〕 그룹 대화방 — 서버 본문(자리의 기준) · 부른 자리 · 칠한 이름을 누르면(사람 id) · 나를 부른 글(금색 테두리 1.5).
    var mentionBody: String?
    var mentions: [GroupChatMention] = []
    var onOpenMention: ((String) -> Void)?
    var callsMe = false
    /// 〔1.0.27 · A06〕 길게 누름 → 부르는 화면이 말풍선 덮개를 연다(nil = 없음 — 보내는 중 · 덮개 안 사본).
    var onLongPress: (() -> Void)?
    /// 〔답장 · 안 B〕 이 글이 답장이면 원글 요약 — 말풍선 안 윗부분에 라벨 · 원글 한 줄 · 가는 선을 두고 그 아래 글(`ChatReplyBubbleStack`).
    var reply: ChatReplyTo? = nil
    /// 〔답장〕 원글 부분 누름 → 원글로 올라가기(nil = 누름 없음 — 보내는 중 · 덮개 안 사본).
    var onTapReply: (() -> Void)? = nil

    /// 나를 부른 말풍선 테두리 두께(pt — 안드로이드 1.5dp · 맥 1.5 와 같다).
    static let callsMeBorder: CGFloat = 1.5

    var body: some View {
        content
            .background(
                RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                    .fill(isMine ? MobileTheme.chatAccentFill : MobileTheme.bubbleIn)
                    .opacity(isPending ? 0.6 : 1)
            )
            .overlay {
                if callsMe {
                    RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                        .strokeBorder(MobileTheme.gold, lineWidth: Self.callsMeBorder)
                        .allowsHitTesting(false)
                }
            }
    }

    @ViewBuilder private var content: some View {
        let label = MessagesBubbleLabel(text: text, isMine: isMine, format: format, mentionBody: mentionBody, mentions: mentions,
                                        onOpenMention: onOpenMention, onLongPress: onLongPress)
        if let reply {
            ChatReplyBubbleStack {
                ChatReplyBubbleHeader(reply: reply, isMine: isMine, onTap: onTapReply, onLongPress: onLongPress)
                ChatReplyDivider(isMine: isMine)
                label
            }
        } else {
            label
        }
    }
}

/// 이모티콘 말풍선 — **배경·테두리·안쪽 여백이 없다.** 사용자 결정이 "말풍선 한 칸을 통째로 차지하는 큰 그림"이고,
/// 읽음 표시·시각·좌우 정렬은 바깥 행이 그리므로 그 자리들은 예전과 똑같다(맥 `stickerBubble` 과 한 모양).
///
/// ★ 여기에 `.accessibilityLabel` 을 붙이지 않는다. 보이스오버 문구는 **그림 안에 구워져 있고**
///   (`AingStickerArt.labeledImage`), 꾸밈용 그림에 건 라벨은 AX 요소가 없어 **버려진다**(2026-10-21 실측).
///   이 줄을 읽는 것은 바깥 행의 줄 라벨(`accessibilityText`)이다.
struct MessagesStickerBubble: View {
    /// 그림 한 변(pt). 맥(`MessagePanelLayout.stickerSide`)과 **같은 120** — 두 화면의 그림 크기 인상을 맞춘다.
    /// Dynamic Type 을 따라 키우지 않는다: 그림은 글자가 아니고, 큰 글자에서 화면 폭을 통째로 먹는다.
    static let side: CGFloat = 120

    let art: Image
    /// 자리 말풍선은 글자 말풍선과 **같은 투명도**로 흐려진다(`MessagesBubbleText.isPending` 와 한 값).
    var isPending = false

    var body: some View {
        art
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: Self.side, height: Self.side)
            .opacity(isPending ? 0.6 : 1)
    }
}

/// 말풍선 본문 글자 — **한글 어절 단위로 줄을 바꾼다**. SwiftUI `Text` · `UILabel` 은 음절 사이에서 끊어 TextKit 으로 재고 그린다
/// (까닭과 실측은 `MessagesBubbleTextLayout`). 글자 크기는 SwiftUI 의 `dynamicTypeSize` 를, 색은 테마(외관별 UIColor)를 따른다.
///
/// 1.0.17: 서식(제목 · 굵게 · 링크 + 호스트 꼬리표 — 대표 결정 "제목·굵게·링크만")을 그린다. 무엇을 그리는가는 코어 조각(맥과 한 벌),
/// 폰 글꼴 · 색은 `MessagesBubbleMarkdown` 이 입힌다. `text` 는 이모티콘 폴백을 지난 본문이다(마크다운 해석은 그 뒤 — 맥과 같은 순서).
/// 이 칸은 고르기 없는 글 칸이다(`MessagesBubbleTextUIView` — 1.0.27 A06 부터 길게 누르면 말풍선 덮개). 크기는 **말풍선 한 장**(안쪽 여백 포함)이다.
private struct MessagesBubbleLabel: UIViewRepresentable {
    let text: String
    let isMine: Bool
    var format: ChatMarkdownFormat = .full
    var mentionBody: String?
    var mentions: [GroupChatMention] = []
    var onOpenMention: ((String) -> Void)?
    var onLongPress: (() -> Void)?

    func makeUIView(context: Context) -> MessagesBubbleTextUIView {
        MessagesBubbleTextUIView()
    }

    /// 글은 **보이는 것이 바뀔 때만** 다시 박는다(`show` 가 열쇠로 견준다) — SwiftUI 는 대화 화면이 다시 그려질 때마다(명부 · 새 메시지 · 틱)
    /// 이 함수를 부른다(외관별 색 객체는 매번 새것이라 글 비교로는 못 거른다).
    func updateUIView(_ view: MessagesBubbleTextUIView, context: Context) {
        view.onLongPress = onLongPress
        view.onOpenMention = onOpenMention
        // 꾸밈 폭도 열쇠다 — 서버가 스위치를 끄면 열린 방의 말풍선도 다음 그리기에서 글자째로 돌아간다(계약 §2-5).
        // 〔1.0.25〕 부른 자리도 열쇠다 — 보낸 직후의 내 글은 자리 없이 섰다가 새로 받은 쪽에서 칠해진다.
        view.show(MessagesBubbleTextUIView.Shown(text: text, isMine: isMine, dynamicTypeSize: context.environment.dynamicTypeSize, format: format,
                                                 mentionBody: mentionBody, mentions: mentions)) {
            let colors = MessagesBubbleMarkdown.colors(isMine: isMine)
            let drawn = MessagesBubbleMarkdown.attributed(
                text,
                fonts: MessagesBubbleMarkdown.fonts(for: context.environment.dynamicTypeSize),
                colors: colors,
                format: format
            )
            guard let mentionBody else { return drawn }
            return MessagesBubbleMarkdown.withMentions(drawn, body: mentionBody, mentions: mentions, isMine: isMine, linkColor: colors.link)
        }
    }

    /// 말풍선 한 장 크기 = 여백 뺀 폭에서 잰 글 크기 + 여백(1.0.16 의 padding + `fittingSize` 와 같은 값). 재는 것은 **재기 전용 엔진**이다 —
    /// SwiftUI 가 여러 폭(0 포함)을 물어도 그려 놓은 배치를 흔들지 않는다.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: MessagesBubbleTextUIView, context: Context) -> CGSize? {
        view.measure.bubbleFittingSize(proposedWidth: proposal.width)
    }
}

/// 말풍선 본문 글 칸 — 편집 · 고르기 없는 `UITextView`(TextKit 1 — 한글 어절 줄바꿈 · 링크 한 번 누름).
/// 보이스오버는 줄 전체 라벨 · 동작이 읽는다(이 칸은 요소가 아니다 — 줄이 `children: .ignore`).
///
/// ## 줄바꿈 · 크기는 예전 엔진 그대로
/// TextKit 1 틀째 `MessagesBubbleTextLayout.Engine` 의 것을 넘겨 짓는다(`init(frame:textContainer:)` — TextKit 2 가 아니다). 줄을 나누는 것은
/// 그 엔진의 배치 관리자와 어절 끊기 대리자이고, 줄 조각 여백 0 · 안쪽 여백(`bubbleInsets`)은 예전 SwiftUI padding 과 같은 값이다.
/// 크기는 같은 글을 넣은 **재기 전용 엔진**(`measure`)이 잰다(`Engine.bubbleFittingSize`).
///
/// ## 길게 누르기 → 말풍선 덮개(1.0.27 · A06 · 대표 #d_hSyK06x0Zqj9 '인스타처럼')
/// 1.0.17 의 iOS 고르기(파란 선택 · 손잡이 · 편집 메뉴)는 걷었다 — 길게 누르면(0.35초) `onLongPress` 하나를 부르고, 부르는 화면이
/// 말풍선이 떠오르는 덮개(`ChatPressOverlay` — 반응 막대 · 메뉴 카드)를 연다. [복사]는 말풍선 글 전체다(`MessagesBubbleCopy`).
/// 고르기가 없으니 이 칸은 첫 응답자가 되지 않는다(입력칸 키보드가 내려가지 않는다).
///
/// ## 링크
/// 링크는 **한 번 눌러** 연다(대표 요청 "링크같은건 클릭해서 실제 해당 링크로 브라우저 열리게"). 누름 인식기는 링크 글자 위에서만
/// 시작한다(`MessagesBubbleLinkTapGate`) · 길게 누르기가 실패한 뒤에만 선다(길게 눌러 덮개를 연 손을 떼며 링크가 열리지 않게).
/// 링크는 시스템 `.link` 속성이 아니라 직접 정한 키라 이 글 칸에 링크 항목이 없다 — 시스템의 검사 없는 열기 · 길게 눌러 웹 미리보기가
/// 생기지 않는다. 혹시 생겨도 링크 항목 대리자 둘이 nil(막음)을 돌려준다. 자료 감지도 끈다.
final class MessagesBubbleTextUIView: UITextView, UITextViewDelegate {
    /// 보이는 글의 열쇠 — 같으면 글을 다시 박지 않는다.
    struct Shown: Equatable {
        let text: String
        let isMine: Bool
        let dynamicTypeSize: DynamicTypeSize
        var format: ChatMarkdownFormat = .full
        /// 〔1.0.25 · '@이름'〕 서버 본문 · 부른 자리(그룹 대화방만 — 1:1 은 nil · 빈 배열).
        var mentionBody: String?
        var mentions: [GroupChatMention] = []
    }

    /// 그리는 배치 — 이 글 칸의 TextKit 1 틀(어절 끊기 대리자째). 링크 누름도 이 배치로 잰다.
    let engine: MessagesBubbleTextLayout.Engine
    /// 크기 재기 전용 엔진(같은 글). SwiftUI 가 묻는 여러 폭이 그리는 배치를 흔들지 않게 따로 둔다.
    let measure = MessagesBubbleTextLayout.Engine()
    /// 〔1.0.27 · A06〕 길게 누름(0.35초) — 부르는 화면이 말풍선 덮개를 연다. nil 이면 길게 눌러도 아무것도 없다(보내는 중 · 덮개 안 사본).
    var onLongPress: (() -> Void)? {
        didSet { longPress.isEnabled = onLongPress != nil }
    }
    /// 〔1.0.25 · '@이름'〕 칠한 이름을 한 번 눌렀다(사람 id) — 그 사람 프로필. nil 이면 이름 누름이 없다(1:1 · 내 글도 이름은 누를 수 있다).
    var onOpenMention: ((String) -> Void)?

    private var shown: Shown?
    private let linkTapGate = MessagesBubbleLinkTapGate()
    private let longPress = UILongPressGestureRecognizer()

    init() {
        let engine = MessagesBubbleTextLayout.Engine()
        engine.prepareForTextView()
        self.engine = engine
        super.init(frame: .zero, textContainer: engine.container)
        // 넘긴 틀은 글 칸이 그대로 쓴다 — 혹시 바뀌어도 재는 엔진과 같은 값으로 되돌린다(어절 끊기 대리자 · 줄 조각 여백 0).
        if engine.layoutManager.delegate !== engine { engine.layoutManager.delegate = engine }
        engine.container.lineFragmentPadding = 0
        isEditable = false
        // 〔1.0.27 · A06〕 고르기 없음 — 길게 누르기는 말풍선 덮개 몫이다(파란 선택 · 손잡이 · 편집 메뉴를 쓰지 않는다).
        isSelectable = false
        isScrollEnabled = false
        // 말풍선마다 이 글 칸(UIScrollView)이 있다 — 켜 두면 화면에 scrollsToTop 후보가 여럿이라 상태 막대 누름(맨 위로)이 듣지 않을 수 있다.
        // 맨 위로 가는 것은 대화의 바깥 스크롤 하나다.
        scrollsToTop = false
        backgroundColor = .clear
        clipsToBounds = false
        let insets = MessagesBubbleTextLayout.bubbleInsets
        textContainerInset = UIEdgeInsets(top: insets.top, left: insets.horizontal, bottom: insets.bottom, right: insets.horizontal)
        contentInset = .zero
        contentInsetAdjustmentBehavior = .never
        adjustsFontForContentSizeCategory = false
        dataDetectorTypes = []
        isFindInteractionEnabled = false
        writingToolsBehavior = .none
        // 끌어 놓기는 보이는 글자(꼬리표째 · 서식째)를 싣는다 — 글은 [복사]로만 나간다.
        textDragInteraction?.isEnabled = false
        isAccessibilityElement = false
        // 하위 요소(글자 줄 · 링크)까지 숨긴다 — `isAccessibilityElement = false` 만으로는 UITextView 의 접근성 컨테이너가 남아, 줄 라벨과 따로
        // 말풍선 글이 한 번 더 읽힐 수 있다. 줄(`children: .ignore`)이 라벨 · [복사] · [신고] · 링크 열기 동작을 따로 들고 있어 잃는 것이 없다.
        accessibilityElementsHidden = true
        delegate = self
        // 외관(라이트·다크 · 앱 화면 모드 설정)이 바뀌면 테마 색을 다시 풀어 그린다.
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: MessagesBubbleTextUIView, _: UITraitCollection) in
            view.redrawText()
        }
        longPress.minimumPressDuration = ChatPressTiming.minimumDuration
        longPress.addTarget(self, action: #selector(pressed(_:)))
        longPress.isEnabled = false
        addGestureRecognizer(longPress)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tappedLink(_:)))
        linkTapGate.bubble = self
        tap.delegate = linkTapGate
        // 길게 눌러 덮개를 연 손을 떼며 링크가 열리지 않게 — 짧은 누름은 길게 누르기가 곧바로 실패해 지금처럼 연다.
        tap.require(toFail: longPress)
        addGestureRecognizer(tap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// 보일 글을 바꾼다. 열쇠가 같으면 아무것도 안 한다. 바뀌면 그리는 엔진 · 재는 엔진에 **같은 글**을 넣는다.
    func show(_ next: Shown, drawn: () -> NSAttributedString) {
        guard shown != next else { return }
        shown = next
        let text = drawn()
        engine.set(text)
        measure.set(text)
    }

    private func redrawText() {
        engine.layoutManager.invalidateDisplay(forCharacterRange: NSRange(location: 0, length: engine.storage.length))
        setNeedsDisplay()
    }

    @objc private func pressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began else { return }
        onLongPress?()
    }

    // MARK: 링크

    /// 이 칸의 `point`(뷰 좌표 — 안쪽 여백 포함)에 있는 링크. 그린 폭 그대로 배치해 잰다.
    func link(at point: CGPoint) -> URL? {
        engine.link(atBubblePoint: point, bubbleWidth: bounds.width)
    }

    /// 〔1.0.25〕 칠한 이름의 사람 id(뷰 좌표). 이름 누름을 받는 곳이 없으면 nil.
    func mention(at point: CGPoint) -> String? {
        guard onOpenMention != nil else { return nil }
        return engine.mention(atBubblePoint: point, bubbleWidth: bounds.width)
    }

    /// 한 번 누름이 열 것 — 링크가 먼저, 그다음 칠한 이름(고르기가 없어 고른 길이는 늘 0).
    func tapTarget(at point: CGPoint) -> MessagesBubbleSelection.TapTarget? {
        MessagesBubbleSelection.tapTarget(selectedLength: 0, link: link(at: point), mention: mention(at: point))
    }

    @objc private func tappedLink(_ recognizer: UITapGestureRecognizer) {
        guard recognizer.state == .ended, let target = tapTarget(at: recognizer.location(in: self)) else { return }
        switch target {
        case .link(let url): MessagesBubbleLinkDoor.open(url)
        case .mention(let userID): onOpenMention?(userID)
        }
    }

    /// 편집 메뉴 밖의 길(키보드 단축키 등)에서도 공유는 거절한다(보이는 글자를 꼬리표째 다른 앱으로 넘긴다).
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if MessagesBubbleSelection.refuses(actionNamed: NSStringFromSelector(action)) { return false }
        return super.canPerformAction(action, withSender: sender)
    }

    // MARK: 링크 항목 — 막음(이 칸에는 `.link` · 자료 감지가 없어 불리지 않는다. 생겨도 검사 없는 열기 · 웹 미리보기가 없게)

    func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
        nil
    }

    func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
        nil
    }
}

/// 보내는 중(또는 서버가 받았지만 이력이 아직 안 들고 온) 내 말풍선.
struct MessagesPendingBubbleRow: View {
    let item: MessagesPendingOutgoing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            Spacer(minLength: dynamicTypeSize.isAccessibilitySize ? 24 : 64)
            if item.state == .sending {
                ProgressView()
                    .controlSize(.mini)
                    .accessibilityHidden(true)
            }
            // 판정은 말풍선 행과 **같은 한 함수**다(갈리면 보낸 순간엔 글자, 이력이 오면 그림이 된다).
            if let drawn = AingStickerArt.drawable(for: item.body) {
                VStack(alignment: .trailing, spacing: ChatReplyStyle.mediaGap) {
                    // 〔답장〕 자리 말풍선도 안 B 모양(띠에서 가져온 원글 — 서버 행이 오면 그쪽 값이 이긴다).
                    if let reply = item.reply { ChatReplyMediaQuote(reply: reply, isMine: true).opacity(0.6) }
                    MessagesStickerBubble(art: drawn.art, isPending: true)
                }
            } else {
                // 자리 말풍선도 같은 폴백을 쓴다(위 말풍선 주석).
                MessagesBubbleText(text: AingStickerText.preview(for: item.body), isMine: true, isPending: true, reply: item.reply)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        // 줄 라벨은 서식 기호를 벗겨 읽는다(위 말풍선 줄 라벨과 같은 함수). 〔답장〕 답장이면 원글 머리를 먼저.
        .accessibilityLabel(Text("나: \(item.reply.map { ChatReplyText.spoken($0) + ", " } ?? "")\(ChatMarkdown.plainPreview(item.body)), "
                                 + (item.state == .sending ? "보내는 중" : "보냄")))
    }
}
/// 대화 맨 위 '이전 대화 더 보기' 줄(폰 1.0.19). 받는 중은 돌고 · 실패는 다시 누를 수 있고 · 끝이면 회색 글만.
/// 〔1.0.23〕 지난 글을 받는 동안 대화 맨 위에 떠 있는 표시(1:1 · 그룹 대화방 한 벌). 줄로 끼우지 않아 보던 글을 밀지 않는다.
struct ChatOlderLoadingBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text(MessagesOlderRowState.loading.title)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 30)
        .background(Capsule().fill(.regularMaterial))
        .padding(.top, 6)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

struct MessagesOlderRow: View {
    let state: MessagesOlderRowState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if state == .loading { ProgressView().controlSize(.small) }
                Text(state.title)
                    .font(.footnote.weight(state.isTappable ? .semibold : .regular))
                    .foregroundStyle(state == .failed ? MobileTheme.pending : (state.isTappable ? MobileTheme.chatAccent : MobileTheme.label3Text))
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background(Capsule().fill(state.isTappable ? MobileTheme.chatAccentTint : Color.clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!state.isTappable)
        .frame(maxWidth: .infinity)
        .accessibilityHint(Text(state.isTappable ? MessageNoticeText.olderTooltip : ""))
    }
}
// MARK: - 사진(폰 1.0.19 — 맥 0.3.86 메시지 사진의 폰 짝)

extension MessagePhotoAttachment: Identifiable {
    package var id: String { path }
}

/// 사진 말풍선 — 그림(받는 중 · 실패면 눌러 다시) · 누르면 크게. 크기는 코어 규칙(비율 · 하한 60 · 폰 상한 220×260).
struct MessagesPhotoBubble: View {
    static let corner: CGFloat = 14
    static let maxSize = CGSize(width: 220, height: 260)

    let photo: MessagePhotoAttachment
    let context: MessagesPhotoBubbleContext?
    let onOpen: () -> Void

    var body: some View {
        let size = MessagePhotoLayout.bubbleSize(width: photo.width, height: photo.height,
                                                 maxWidth: Self.maxSize.width, maxHeight: Self.maxSize.height)
        let state = context?.state(for: photo.path)
        Button {
            if state == .failed { context?.retry(photo.path) } else { onOpen() }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: Self.corner, style: .continuous).fill(state == .failed ? MobileTheme.surface : MobileTheme.fill)
                if let image = context?.image(for: photo.path) {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else if state == .failed {
                    // 〔새 디자인 3단계 · SCREENS §3 사진〕 못 보임 = `surface` + 기호 22 `label3` + `type12` `label2` 한 줄(누르면 다시 받기 그대로).
                    MessagesPhotoUnavailableLabel(systemImage: "arrow.clockwise")
                } else {
                    ProgressView().accessibilityLabel(Text(MessagePhotoText.loadingLabel))
                }
            }
            .frame(width: size.width, height: size.height)
            .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
            // 〔새 디자인 3단계〕 사진 테 1 `stroke`(radius.small 14).
            .overlay(RoundedRectangle(cornerRadius: Self.corner, style: .continuous).strokeBorder(MobileTheme.stroke, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(MessagePhotoText.openLabel))
        .onAppear { context?.request(photo.path) }
    }
}

/// 〔새 디자인 3단계 · SCREENS §3 사진〕 못 보임 자리 안 — 기호 22 `label3` + '사진을 볼 수 없어요' `type12` `label2` 한 줄. 1:1 · 그룹이 같이 쓴다.
struct MessagesPhotoUnavailableLabel: View {
    var systemImage = "photo"

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(MobileTheme.label3)
            Text(MessagePhotoText.unavailable)
                .font(MobileTheme.type12Regular)
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 8)
    }
}

/// 크게 보기 — 검은 바탕 · 화면에 맞춘 그림 · [닫기] · 〔1.0.24 · B03〕 두 손가락 확대(1~5배) · 키운 채 끌기 · 두 번 누르기(2.5배 ↔ 원래) · [저장].
/// [저장]은 사진 앱에 **넣기만**(추가 전용 허락 — 처음 한 번 묻는다 · 보관함을 읽지 않는다) · 받은 바이트 그대로. 1:1 · 그룹 대화방이 같이 쓴다.
/// 단추 바탕은 검정 55% — 키운 흰 사진이 단추 뒤를 덮어도 흰 글자가 묻히지 않게(안드로이드 판 13 에서 확인한 자리).
struct MessagesPhotoViewer: View {
    let photo: MessagePhotoAttachment
    let context: MessagesPhotoBubbleContext
    let onClose: () -> Void
    @State private var saver = MessagePhotoSaveFlow(authorize: PhotoLibraryAdder.authorize, add: PhotoLibraryAdder.add)

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Group {
                if let image = context.image(for: photo.path) {
                    MessagesZoomablePhoto(image: image)
                } else if context.state(for: photo.path) == .failed {
                    Text(MessagePhotoText.unavailable).foregroundStyle(.white)
                        .accessibilityLabel(Text(MessagePhotoText.photoAccessibility))
                } else {
                    ProgressView().tint(.white)
                        .accessibilityLabel(Text(MessagePhotoText.photoAccessibility))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
        }
        .overlay(alignment: .top) {
            HStack {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(.black.opacity(0.55)))
                }
                .accessibilityLabel(Text(MessagePhotoText.viewerClose))
                Spacer()
                if context.image(for: photo.path) != nil {
                    Button { Task { await save() } } label: {
                        Group {
                            if saver.isSaving {
                                ProgressView().tint(.white).accessibilityLabel(Text(MessagePhotoViewerText.savingLabel))
                            } else {
                                Text(MessagePhotoViewerText.save).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                            }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .padding(.horizontal, 12)
                        .background(Capsule().fill(.black.opacity(0.55)))
                    }
                    .disabled(saver.isSaving)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, 8)
        }
        .overlay(alignment: .bottom) {
            if let notice = saver.notice {
                // 〔새 디자인 §10 · C21〕 사진 저장 결과 = 공용 토스트(아래).
                AingToast(notice.text)
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, 12)
                    .transition(.opacity)
                    .onAppear { AccessibilityNotification.Announcement(notice.text).post() }
                    .onChange(of: notice.serial) { _, _ in AccessibilityNotification.Announcement(notice.text).post() }
            }
        }
        .onAppear { context.request(photo.path) }
    }

    /// 받은 바이트 그대로(다시 받기) — 못 받으면 화면 그림을 JPEG 로(보고 있는 그림은 저장된다).
    private func save() async {
        let path = photo.path
        let context = context
        await saver.save {
            if let fetch = context.fetchData, let data = try? await fetch(path), !data.isEmpty { return data }
            return context.image(for: path).flatMap(MessagePhotoJPEG.data)
        }
    }
}

/// 키울 수 있는 그림 — 두 손가락(손가락 사이를 키움) · 키운 채 끌기(밖으로 안 밀림) · 두 번 누르기 · 보이스오버 [확대] · [원래 크기로].
struct MessagesZoomablePhoto: View {
    let image: CGImage
    @State private var zoom = MessagePhotoZoom.identity
    @State private var pinchStart: MessagePhotoZoom?
    @State private var dragStart: CGSize?

    var body: some View {
        GeometryReader { geometry in
            let container = geometry.size
            let fitted = MessagePhotoZoomRules.fittedSize(image: CGSize(width: image.width, height: image.height), in: container)
            Image(decorative: image, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: fitted.width, height: fitted.height)
                .scaleEffect(zoom.scale)
                .offset(zoom.offset)
                .frame(width: container.width, height: container.height)
                .contentShape(Rectangle())
                .gesture(pinch(fitted: fitted, container: container).simultaneously(with: drag(fitted: fitted, container: container)))
                .onTapGesture(count: 2, coordinateSpace: .local) { location in
                    let point = CGPoint(x: location.x - container.width / 2, y: location.y - container.height / 2)
                    withAnimation(.easeOut(duration: 0.2)) {
                        zoom = MessagePhotoZoomRules.doubleTap(zoom, at: point, fitted: fitted, container: container)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(MessagePhotoText.photoAccessibility))
                .accessibilityValue(Text(MessagePhotoZoomRules.accessibilityValue(zoom)))
                .accessibilityAddTraits(.isImage)
                .accessibilityAction(named: Text(MessagePhotoViewerText.zoomIn)) {
                    zoom = MessagePhotoZoomRules.stepIn(zoom, fitted: fitted, container: container)
                }
                .accessibilityAction(named: Text(MessagePhotoViewerText.zoomReset)) { zoom = .identity }
        }
    }

    private func pinch(fitted: CGSize, container: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? zoom
                if pinchStart == nil { pinchStart = start }
                let anchor = CGPoint(x: value.startLocation.x - container.width / 2, y: value.startLocation.y - container.height / 2)
                zoom = MessagePhotoZoomRules.zoom(start, to: start.scale * value.magnification, anchor: anchor, fitted: fitted, container: container)
            }
            .onEnded { _ in
                pinchStart = nil
                dragStart = nil
            }
    }

    private func drag(fitted: CGSize, container: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                // 두 손가락으로 키우는 중엔 끌기가 자리를 정하지 않는다(둘이 다투지 않게).
                guard pinchStart == nil, zoom.isZoomed else { return }
                let start = dragStart ?? zoom.offset
                if dragStart == nil { dragStart = start }
                zoom.offset = MessagePhotoZoomRules.pan(from: start, by: value.translation, scale: zoom.scale, fitted: fitted, container: container)
            }
            .onEnded { _ in dragStart = nil }
    }
}

/// 고른 사진 미리 보기 — 그림 · (입력칸에 글이 있으면) "입력칸의 글도 함께 보내요" + 그 글 · [보내기] · [취소].
struct MessagesPhotoPreviewSheet: View {
    let store: MessagesStore
    let peerID: String
    let draft: MessagesPhotoDraft

    var body: some View {
        let caption = store.draft(for: peerID).trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(spacing: 0) {
            SheetHeader(MessagePhotoText.previewTitle, onClose: { store.cancelPhotoDraftFromPreview() })
                .disabled(store.isSending)
            ScrollView {
                VStack(alignment: .leading, spacing: MobileTheme.space3) {
                    Image(decorative: draft.preview.image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 360)
                        .clipShape(RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous))
                        .accessibilityLabel(Text(MessagePhotoText.photoAccessibility))
                    if !caption.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(MessagePhotoText.captionNote)
                                .font(.caption)
                                .foregroundStyle(MobileTheme.label2)
                            Text(caption)
                                .font(.subheadline)
                                .foregroundStyle(MobileTheme.label)
                                .lineLimit(4)
                        }
                    }
                    if let notice = MessagesComposerRules.noticeLine(focus: store.focusBlock(for: peerID), sendNotice: store.sendNotices[peerID],
                                                                     canToggleFocus: store.canToggleFocusMode) {
                        InlineNotice(text: notice, kind: .warning)
                    }
                    AingButton(store.isSending ? MessagePhotoText.sending : MessagePhotoText.previewSend, kind: .filled,
                               size: .lg, fillsWidth: true, isBusy: store.isSending) {
                        store.sendPhotoDraft(to: peerID)
                    }
                    .disabled(!store.canSendPhoto(to: peerID))
                    AingButton(MessagePhotoText.previewCancel, kind: .gray, size: .lg, fillsWidth: true) {
                        store.cancelPhotoDraftFromPreview()
                    }
                    .disabled(store.isSending)
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.vertical, MobileTheme.space3)
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .presentationDetents([.large])
    }
}
#endif
