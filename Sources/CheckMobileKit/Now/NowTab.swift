#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

/// 지금 탭 화면(SPEC-ios §3.2 · 재디자인 B 01·02): 큰 제목 + 부제(날짜 · 팀) · 내 상태 카드(착용 캐릭터 초상 · 큰 타이머 · 이번 주 막대) ·
/// 오늘 할 일 · 지금 근무 중(우리 팀 경과 / 다른 팀 말 걸기). 스크롤하면 제목이 접히고 부제가 "5:10:00 · 이번 주 62%"로 바뀐다.
/// 경로는 `router.pathBinding(for: .now)`, 딥링크(`aingcheck://now` — 위젯 탭)는 `consumePendingRoute(for: .now)` 로 꺼낸다.
struct NowTab: View {
    let store: NowStore
    @State private var isGoalSheetPresented = false
    /// 큰 제목이 접혔는가(부제를 날짜 · 팀 → 시계 · 퍼센트로 바꾼다).
    @State private var isTitleCollapsed = false
    /// 1.0.20 — 내 그룹 시트([+ 그룹] 칩 · '혼자서도 돼요' 코드 넣기 · `teams` 라우트).
    @State private var showsMyGroups = false
    /// 1.0.20 — 그룹 카드 [초대]로 연 초대 시트의 그룹.
    @State private var inviteGroupID: String?
    /// 〔1.0.20〕 group 모드 상태 카드 연필 — 고른 그룹의 목표 시트(그룹장 · 부그룹장, `team_update`).
    @State private var goalGroupID: String?
    /// 1.0.20 — 새 그룹 만들기 시트(명세 6).
    @State private var showsCreate = false
    /// 1.0.20 — 초대 링크 미리보기 시트의 코드(명세 10).
    @State private var previewCode: String?
    /// 시트가 다 닫힌 뒤 열 다음 화면(닫히는 중에 새 시트를 세우면 뜨지 않는다).
    @State private var afterSheet: NowGroupNext?
    /// 〔1.0.23〕 근무 중 '우리 팀' 줄을 눌러 연 사람 프로필(시트 상태는 줄이 아니라 탭에 둔다).
    @State private var profile: PersonProfileKey?

    var body: some View {
        let router = store.context.router
        NavigationStack(path: router.pathBinding(for: .now)) {
            ScrollViewReader { proxy in
                List {
                    if #available(iOS 26, *) {
                        // 부제는 내비 막대가 그린다(`NowNavigationSubtitle`).
                    } else {
                        // iOS 26 전에는 내비 부제가 없다 — 큰 제목 바로 아래 줄로 둔다(접힌 제목의 시계 부제는 없음).
                        Section {
                            Text(NowTab.expandedSubtitle(store: store))
                                .font(.subheadline)
                                .foregroundStyle(MobileTheme.label2)
                                .listRowInsets(EdgeInsets(top: 0, leading: MobileTheme.titleMargin, bottom: 0, trailing: MobileTheme.titleMargin))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    }
                    // 〔1.0.22 · 대표 #d_IfKcSmb5GTMo〕 맨 위 그룹 칩 줄은 없다 — 그룹은 아래 그룹 카드의 이름(▾)을 눌러 고른다(맥과 같은 모양).
                    // 〔1.0.25 · F05〕 운영자 공지 한 장(제목 아래 · 업데이트 안내 위 — 안드로이드 판 10 과 같은 자리). 그룹 대상 공지는 내 그룹을 받은 뒤에만.
                    if let card = store.appNotice.visibleNotice(myGroupIDs: store.context.links.groups?.myGroupIDsForNotice) {
                        Section {
                            AppNoticeCardView(card: card) {
                                withAnimation(.snappy) { store.appNotice.dismiss(card.id) }
                            }
                            .cardSegmentRow(.single, padding: EdgeInsets())
                        }
                    }
                    if store.showsUpdateNotice {
                        Section {
                            NowUpdateNoticeRow(store: store)
                                .cardSegmentRow(.single, padding: EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 0))
                        }
                    }
                    if let notice = store.notice {
                        Section {
                            InlineNotice(text: notice, kind: .warning)
                                .cardListPlainRow(top: 0, bottom: 0)
                        }
                    }
                    // 〔1.0.25 · A03〕 오른쪽 위 [집중] 을 눌러 실패 · 거절했으면 그 이유 한 줄(다음 누름이 걷는다 — 안드로이드 제목 아래 InlineNotice).
                    if let messages = store.context.links.messages, messages.canToggleFocusMode, let failed = messages.focusModeNotice {
                        Section {
                            InlineNotice(text: failed, kind: .error)
                                .cardListPlainRow(top: 0, bottom: 0)
                        }
                    }
                    NowStatusSection(store: store, onEditGoal: {
                        // group 모드: 목표는 고른 그룹의 것이다(PR-04 — 그룹 설정과 같은 시트). legacy 는 지금 팀 목표 시트.
                        if store.groupWording, let id = store.context.links.groups?.selectedID {
                            goalGroupID = id
                        } else {
                            isGoalSheetPresented = true
                        }
                    })
                    if let groups = store.context.links.groups, groups.isVisible {
                        // 1.0.20 B안 ①: 고른 그룹 카드 / 그룹이 없으면 '혼자서도 돼요'(보완 (2)).
                        Section {
                            if let card = groups.selectedCard {
                                GroupNowCard(card: card,
                                             picker: GroupsRules.pickerEntries(items: groups.items, selectedID: groups.selectedID),
                                             showsInvite: GroupsRules.showsInvite(card, groups.home(card.groupID)),
                                             onSelect: { groups.select($0) },
                                             onAddGroup: { showsMyGroups = true },
                                             onOpen: {
                                    router.push(GroupDestination.home(groupID: card.groupID), on: .now)
                                }, onChat: {
                                    router.push(GroupDestination.chat(groupID: card.groupID), on: .now)
                                }, onInvite: {
                                    inviteGroupID = card.groupID
                                }, onRanking: {
                                    groups.selectRankingGroup(card.groupID)
                                    router.selectTab(.rankings)
                                })
                            } else if !groups.hasGroups {
                                GroupSoloCard(onEnterCode: { showsMyGroups = true },
                                              onFind: groups.canBrowsePublic ? { router.push(GroupDestination.find, on: .now) } : nil,
                                              onCreate: { showsCreate = true })
                            }
                        }
                    }
                    NowTodoSection(store: store)
                    NowWorkingSection(store: store)
                }
                // 〔1.0.23〕 그룹 화면 문이 열렸을 때만 '우리 팀' 줄이 프로필 입구다(닫혀 있으면 지금 모습 그대로).
                .environment(\.openPersonProfile, store.context.links.groups?.isVisible == true ? { profile = $0 } : nil)
                #if DEBUG
                .task {
                    guard store.context.isDemo, NowDemoStage.stages().contains("working"), await NowDemoStage.waitForAttempt(store) else { return }
                    // 행이 그려질 틈(첫 응답 직후 스크롤하면 아직 없는 절로 가지 못한다).
                    try? await Task.sleep(for: .milliseconds(300))
                    proxy.scrollTo(NowTab.workingSectionID, anchor: .top)
                }
                #endif
                // grouped(셀이 화면 폭) — 카드는 행이 `cardSegmentRow` 로 직접 그린다(insetGrouped 는 셀을 시스템 반경으로 잘랐다).
                .listStyle(.grouped)
                .listSectionSpacing(.compact)
                // 묶음 이름 줄("우리 팀 · 3명")이 44pt 빈 행처럼 보이지 않게 — 다른 행은 내용이 이보다 높다.
                .environment(\.defaultMinListRowHeight, 26)
                .contentMargins(.top, NowTab.listTopMargin, for: .scrollContent)
                .scrollContentBackground(.hidden)
                .background(MobileTheme.background.ignoresSafeArea())
                .scrollDismissesKeyboard(.interactively)
                .navigationDestination(for: NowDestination.self) { destination in
                    switch destination {
                    case .teamRoster: NowTeamRosterScreen(store: store)
                    }
                }
                .navigationDestination(for: GroupDestination.self) { destination in
                    // 1.0.20 B안: 그룹 카드 [대화방] → 대화방(지금 탭 스택에 쌓는다).
                    if let groups = store.context.links.groups {
                        GroupDestinationView(destination: destination, groups: groups, router: store.context.router, now: { store.context.clock.now() },
                                             messages: store.context.links.messages)
                    }
                }
                .refreshable {
                    store.context.links.groups?.needs(.groups)
                    await store.refreshNow()
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top > NowTab.collapseOffset
                } action: { _, collapsed in
                    isTitleCollapsed = collapsed
                }
                .navigationTitle(NowText.title)
                .modifier(NowNavigationSubtitle(store: store, isCollapsed: isTitleCollapsed))
                // 〔1.0.25 · A03〕 오른쪽 위 [집중](안드로이드 판 10 WP-17 B안 — 제목 오른쪽 위). 끌 수 없는 서버면 단추가 없다.
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        if let messages = store.context.links.messages {
                            NowFocusModeButton(messages: messages)
                        }
                    }
                }
                .overlay(alignment: .bottom) { NowUndoToast(store: store) }
                .animation(.snappy, value: store.undoTodoID)
                .sheet(isPresented: $isGoalSheetPresented) {
                    NowGoalSheet(store: store)
                }
                .sheet(isPresented: $showsMyGroups, onDismiss: runAfterSheet) {
                    if let groups = store.context.links.groups {
                        GroupMyGroupsSheet(groups: groups, onOpenGroup: { id in
                            router.push(GroupDestination.home(groupID: id), on: .now)
                        }, onFind: groups.canBrowsePublic ? {
                            afterSheet = .find
                            showsMyGroups = false
                        } : nil, onCreate: {
                            afterSheet = .create
                            showsMyGroups = false
                        })
                    }
                }
                .sheet(isPresented: $showsCreate, onDismiss: runAfterSheet) {
                    if let groups = store.context.links.groups {
                        GroupCreateSheet(groups: groups, now: { store.context.clock.now() }, onCreated: { id in
                            afterSheet = .invite(id)
                        }, onEnterCode: { afterSheet = .myGroups }, onFind: { afterSheet = .find })
                    }
                }
                .sheet(isPresented: Binding(get: { previewCode != nil }, set: { if !$0 { previewCode = nil } }), onDismiss: runAfterSheet) {
                    if let groups = store.context.links.groups, let code = previewCode {
                        GroupLinkPreviewSheet(groups: groups, code: code, now: { store.context.clock.now() }, onOpenGroup: { id in
                            afterSheet = .home(id)
                        })
                    }
                }
                .sheet(isPresented: Binding(get: { goalGroupID != nil }, set: { if !$0 { goalGroupID = nil } })) {
                    if let groups = store.context.links.groups, let id = goalGroupID {
                        GroupGoalSheet(groups: groups, groupID: id)
                    }
                }
                .sheet(isPresented: Binding(get: { inviteGroupID != nil }, set: { if !$0 { inviteGroupID = nil } })) {
                    if let groups = store.context.links.groups, let id = inviteGroupID {
                        GroupInviteSheet(groups: groups, groupID: id, now: { store.context.clock.now() })
                    }
                }
                .sheet(item: $profile) { key in
                    if let groups = store.context.links.groups {
                        GroupPersonSheet(groups: groups, key: key, messages: store.context.links.messages, router: store.context.router,
                                         now: { store.context.clock.now() })
                    }
                }
                .groupToast(store.context.links.groups)
            }
        }
        .onAppear {
            consumeRoute()
            store.tabDidAppear()
        }
        .onChange(of: router.routeSerial) { consumeRoute() }
        #if DEBUG
        .task { await NowDemoStage.apply(store: store, openGoalSheet: { isGoalSheetPresented = true }) }
        .task {
            switch MobileDemoGroups.openSheet(isDemo: store.context.isDemo) {
            case "create": showsCreate = true
            case "mygroups": showsMyGroups = true
            default: break
            }
        }
        #endif
    }

    static let workingSectionID = "now.working"
    /// 이만큼 내려가면 큰 제목이 접힌 것으로 본다(큰 제목 줄 높이 약 52pt).
    static let collapseOffset: CGFloat = 44
    /// 부제와 첫 카드 사이(시안 14pt) — grouped 목록의 첫 절 위 기본 틈을 줄인다.
    static let listTopMargin: CGFloat = 4

    /// 펼친 큰 제목 부제 "9월 17일 목요일 · 아잉 데모팀".
    static func expandedSubtitle(store: NowStore) -> String {
        // 1.0.20 B안: 그룹 칩 줄이 그룹 이름을 말하므로 부제는 날짜만(숨김이면 지금처럼 날짜 · 팀).
        let showsGroups = store.context.links.groups?.isVisible ?? false
        return NowText.expandedSubtitle(date: NowFormat.longDate(store.context.clock.now()),
                                        teamName: showsGroups ? nil : store.membership?.teamName)
    }

    /// 시트가 다 닫힌 뒤 다음 화면을 연다(내 그룹 → 찾기 · 만들기, 만들기 → 초대 시트, 링크 미리보기 → 그룹 화면).
    private func runAfterSheet() {
        guard let next = afterSheet else { return }
        afterSheet = nil
        let router = store.context.router
        switch next {
        case .find: router.push(GroupDestination.find, on: .now)
        case .create: showsCreate = true
        case .myGroups: showsMyGroups = true
        case .invite(let id): inviteGroupID = id
        case .home(let id): router.push(GroupDestination.home(groupID: id), on: .now)
        }
    }

    private func consumeRoute() {
        // aingcheck://now(위젯 탭)는 탭 자체다 — 꺼내 비우기만 한다(라우터가 이미 탭을 고르고 쌓인 명단 화면도 비웠다).
        // 1.0.20 그룹 라우트(내 그룹 · 그룹 · 가입 요청)는 그룹 스토어가 고른 그룹 · 열 화면으로 옮긴다. 초대 링크는 아직 꺼내 버린다.
        guard let route = store.context.router.consumePendingRoute(for: .now) else { return }
        if case .groupInvite(let code) = route, let groups = store.context.links.groups, groups.isVisible, groups.canBrowsePublic {
            // 1.0.20 명세 10: 켠 뒤엔 미리보기 시트(저절로 들어가지 않는다). 켜기 전엔 지금처럼 꺼내 버린다.
            previewCode = code
            return
        }
        guard let groups = store.context.links.groups, groups.openRoute(route) else { return }
        switch groups.consumeRoutePanel() {
        case .myGroups:
            showsMyGroups = true
        case .home(let id):
            store.context.router.push(GroupDestination.home(groupID: id), on: .now)
            #if DEBUG
            for extra in MobileDemoGroups.extraDestinations(isDemo: store.context.isDemo, groupID: id) {
                store.context.router.push(extra, on: .now)
            }
            #endif
        case .requests(let id):
            store.context.router.push(GroupDestination.home(groupID: id, opensInvite: true), on: .now)
        case nil:
            break
        }
    }
}

/// 지금 탭 그룹 시트가 닫힌 뒤 열 다음 화면(1.0.20).
private enum NowGroupNext: Equatable {
    case find
    case create
    case myGroups
    case invite(String)
    case home(String)
}

/// 내비 부제(iOS 26+): 펼침 = 날짜 · 팀, 접힘 = 오늘 누적 시계 · 이번 주 퍼센트(접힌 동안만 1초마다 다시 센다).
private struct NowNavigationSubtitle: ViewModifier {
    let store: NowStore
    let isCollapsed: Bool
    @State private var tick = 0

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .navigationSubtitle(subtitle)
                .task(id: isCollapsed) {
                    guard isCollapsed else { return }
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        tick &+= 1
                    }
                }
        } else {
            content
        }
    }

    private var subtitle: String {
        _ = tick
        let now = store.context.clock.now()
        if isCollapsed, let card = store.myCard(now: now) {
            return NowText.collapsedSubtitle(clock: NowFormat.clock(card.todaySeconds), percent: card.percent)
        }
        return NowTab.expandedSubtitle(store: store)
    }
}

// MARK: - 새 버전 안내

/// 카드 한 줄: 글자 · [업데이트](틴트 — 채운 버튼은 화면당 하나) · 닫기(X, 누름 영역 44pt).
/// 세 요소를 합치지 않아 보이스오버가 두 버튼에 따로 닿는다.
///
/// 큰 글자(AX)에서는 [업데이트] 를 제목 아래로 내린다 — 한 줄에 두면 고정된 버튼이 폭을 먼저 차지해 제목 칸이 85~98pt 로 줄고,
/// 글자가 "새 / 버전…" 으로 잘렸다(390pt AX4 · AX5 시뮬레이터 실측).
private struct NowUpdateNoticeRow: View {
    let store: NowStore
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 4) {
                    title
                        .padding(.top, 8)
                    dismissButton
                }
                // 행의 오른쪽 여백이 0 이라(X 가 카드 끝까지 간다) 버튼만 여백을 따로 둔다.
                updateButton
                    .padding(.trailing, 16)
                    .padding(.bottom, 8)
            }
        } else {
            HStack(spacing: 4) {
                title
                updateButton.fixedSize()
                dismissButton
            }
        }
    }

    private var title: some View {
        Text(NowText.updateNoticeTitle)
            .font(.subheadline)
            .foregroundStyle(MobileTheme.label)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var updateButton: some View {
        AingButton(NowText.updateNoticeAction, kind: .tinted, size: .sm) {
            openURL(MobileSessionText.appStoreURL)
        }
    }

    private var dismissButton: some View {
        Button {
            withAnimation(.snappy) { store.dismissUpdateNotice() }
        } label: {
            Image(systemName: "xmark")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(MobileTheme.label2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(NowText.updateNoticeDismiss))
    }
}

// MARK: - 절 머리

/// 목록 절 머리(시안 `.b-sh`): 19 bold 제목 + 오른쪽 보조 글자. 좌우 20 · 아래 8. 위는 16 — grouped 목록의 절 사이 틈이 더해져
/// 시안의 22pt 와 같은 간격이 된다(스크린샷 대조).
struct NowSectionHeader: View {
    let title: String
    let trailing: String?
    /// 값이 있으면 오른쪽 글자 대신 [우리 팀 전체 보기] 링크를 둔다(우리 팀 줄이 없는 자리 — `NowWorkingSection`).
    var onShowTeamRoster: (() -> Void)? = nil
    /// 링크 글자(〔1.0.20〕 group 모드는 '우리 그룹 전체 보기' — 부르는 쪽이 `store.worded` 로 넘긴다).
    var rosterLinkTitle: String = NowText.teamRosterSeeAllInHeader

    var body: some View {
        content
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 16, leading: MobileTheme.titleMargin, bottom: 8, trailing: MobileTheme.titleMargin))
    }

    @ViewBuilder
    private var content: some View {
        if let onShowTeamRoster {
            // 큰 글자에서 한 줄에 안 들어가면 링크를 아래 줄로 내린다(제목이 꺾이지 않게).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    titleText
                    Spacer(minLength: 8)
                    NowTeamRosterLink(title: rosterLinkTitle, action: onShowTeamRoster)
                }
                VStack(alignment: .leading, spacing: 8) {
                    titleText
                    NowTeamRosterLink(title: rosterLinkTitle, action: onShowTeamRoster)
                }
            }
        } else {
            SectionHeader(title, trailing: trailing.map { .text($0) } ?? .none)
        }
    }

    private var titleText: some View {
        Text(title)
            .font(MobileTheme.sectionTitle)
            .foregroundStyle(MobileTheme.label)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}

/// [전체 보기] 링크. 누르는 칸은 44pt 이지만 **자리는 글자 높이만큼만 차지한다** — 지금 탭 첫 화면 길이를 늘리지 않는 것이 이 링크의 조건이다.
/// 접근성 글자 크기에서는 음수 여백을 풀어 준다 — 글자가 44pt 를 넘으면 위아래 줄과 겹친다.
struct NowTeamRosterLink: View {
    let title: String
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(title)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(MobileTheme.accent)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .padding(.vertical, typeSize.isAccessibilitySize ? 0 : -14)
        .accessibilityLabel(Text(title))
    }
}

// MARK: - 내 상태

struct NowStatusSection: View {
    let store: NowStore
    let onEditGoal: () -> Void
    @State private var isConfirmingStop = false

    var body: some View {
        if store.hasNoTeam, !store.isPersonalInGroupMode {
            // 무소속(legacy): 맨 위 버튼은 꺼진 채 이유를 말한다(0.3.51) — 아래 합류 카드가 그 이유를 푸는 자리다.
            // group 모드 개인은 여기로 오지 않는다 — 혼자 근무하고, 그룹 들기는 위 '혼자서도 돼요' 카드가 맡는다.
            if store.showsDisabledWorkControlForNoTeam {
                Section {
                    NowWorkControlRow(store: store, onStop: {})
                        .cardSegmentRow(.single, padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }
            }
            // 무소속: 안내만 하고 끝내면 맥 없는 사람은 앱을 못 쓴다 — 여기가 팀에 들어가는 자리다(w16 검증 high).
            NowTeamJoinSection(store: store.teamJoin)
        } else {
            let showsControl = store.showsWorkControl
            Section {
                // 오늘 누적은 1초마다 폰이 센다(서버 세션 시작 시각 기준). 시각은 스토어 시계에서만 읽는다(데모는 멈춘 시계).
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    content(now: store.context.clock.now())
                }
                .cardSegmentRow(showsControl ? .first : .single, padding: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
                // 근무 시작·종료(0.3.51). 1초 TimelineView **밖**의 별도 행이다 — 버튼이 1초마다 다시 만들어지지 않게.
                if showsControl {
                    NowWorkControlRow(store: store, onStop: { isConfirmingStop = true })
                        .cardSegmentRow(.last, padding: EdgeInsets(top: 12, leading: 16, bottom: 14, trailing: 16))
                }
            }
            .confirmationDialog(NowText.workStopConfirmTitle, isPresented: $isConfirmingStop, titleVisibility: .visible) {
                Button(NowText.workStop, role: .destructive) {
                    Task { await store.clockOut() }
                }
                Button(NowText.close, role: .cancel) {}
            } message: {
                Text(NowText.workStopConfirmMessage(origin: store.myWorkOrigin))
            }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if let card = store.myCard(now: now) {
            NowStatusCard(card: card, characterID: store.displayedCharacterID, streakDays: store.myStreakDays,
                          onEditGoal: store.canEditGoalHere ? onEditGoal : nil)
        } else if store.teamLoadState == .failed || (store.isPersonalInGroupMode && store.personalWorkFetchedAt != nil) {
            // 〔1.0.20〕 개인: 내 근무를 물었는데 서버가 모른다(함수 없음) — 도는 요청이 없는데 "불러오는 중"을 남기지 않는다.
            // 시도는 끝났는데 모른다(오프라인 · 5xx) — 도는 요청이 없는데 "불러오는 중"을 남기지 않는다.
            NowUnavailableRow(title: NowText.statusUnavailableTitle, isRetrying: store.isRefreshing) { store.refresh() }
        } else {
            LoadingRow()
        }
    }
}

/// 근무 시작·종료 줄(0.3.51 — 지금 탭 맨 위 카드의 아래 칸). 근무 중이 아니면 [근무 시작](채움), 근무 중이면 [근무 종료](회색 —
/// 누르면 확인을 받는다). 아래 한 줄: 폰이 연 근무의 생존 규칙 · 맥이 연 근무 안내 · 결과 안내 · 알림이 꺼졌을 때 경고.
/// 무소속이면 꺼진 [근무 시작]과 이유("팀에 들어가면…").
struct NowWorkControlRow: View {
    let store: NowStore
    let onStop: () -> Void

    var body: some View {
        let working = store.isMyWorkOpen
        let origin = store.myWorkOrigin
        VStack(alignment: .leading, spacing: 8) {
            if working {
                AingButton(
                    NowText.workStop, systemImage: "stop.fill", kind: .gray, size: .md, fillsWidth: true,
                    isBusy: store.isWorkBusy, action: onStop
                )
                .disabled(store.isWorkBusy)
            } else {
                AingButton(
                    NowText.workStart, systemImage: "play.fill", kind: .filled, size: .md, fillsWidth: true,
                    isBusy: store.isWorkBusy
                ) {
                    Task { await store.clockIn() }
                }
                .disabled(store.isWorkBusy || (store.hasNoTeam && !store.isPersonalInGroupMode))
            }
            ForEach(lines(working: working, origin: origin), id: \.self) { line in
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let notice = store.workNotice {
                InlineNotice(text: notice, kind: .info)
            }
            if working, origin == .phone, store.context.links.push?.authorization == .denied {
                InlineNotice(text: NowText.pushOffWarning, kind: .warning)
            }
        }
    }

    private func lines(working: Bool, origin: NowWorkOrigin) -> [String] {
        if store.hasNoTeam, !store.isPersonalInGroupMode { return [NowText.workNeedsTeam] }
        guard working else { return [] }
        switch origin {
        case .phone: return [NowText.phoneWorkCaption(checkAfterSeconds: store.phoneSession?.checkAfterSeconds)]
        case .mac: return [NowText.macWorkCaption]
        case .windows: return [NowText.pcWorkCaption]
        case .unknown: return []
        }
    }
}

/// 불러오지 못한 자리(스피너 대신): 공용 `LoadFailureRow`(경고 한 줄 + 44pt [다시 시도]) — 순위·나·게임 탭과 같은 모양.
/// 위쪽 안내 줄이 원인(네트워크 · 서버)을 말한다.
struct NowUnavailableRow: View {
    let title: String
    let isRetrying: Bool
    let retry: () -> Void

    var body: some View {
        LoadFailureRow(title, isRetrying: isRetrying, retry: retry)
            .padding(.vertical, 2)
    }
}

/// 상태 카드(시안 `.b-hero`): [초상 · 상태 글자 · 부제 · 목표 연필] / 큰 타이머 / 이번 주 줄 + 막대.
/// 초상의 표정·링과 상태 글자 색이 근무 상태를 말한다(초록 근무 중 · 앰버 연결 끊김 · 청회색 근무 안 함).
struct NowStatusCard: View {
    let card: NowMyCard
    let characterID: String?
    /// 연속 근무일. nil 이면 칩이 없다(서버가 안 알려 줌).
    let streakDays: Int?
    /// 목표 연필(nil = 세우지 않음 — group 모드 일반 그룹원 · 개인). 〔1.0.20〕
    let onEditGoal: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            timerLine
                .padding(.top, 12)
            meter
                .padding(.top, 10)
        }
    }

    /// 큰 타이머 줄. 칩은 그 오른쪽 빈자리에 선다 — 타이머(48pt)보다 낮아 카드 높이를 1pt 도 안 더한다. 큰 글자에서 한 줄에 안 들어가면
    /// 그때만 아래로 내린다(타이머가 칩 때문에 줄어들지 않는다).
    @ViewBuilder
    private var timerLine: some View {
        if let streakDays {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    timer
                    Spacer(minLength: 0)
                    NowStreakChip(days: streakDays)
                }
                VStack(alignment: .leading, spacing: 6) {
                    timer
                    NowStreakChip(days: streakDays)
                }
            }
        } else {
            timer
        }
    }

    private var timer: some View {
        Text(NowFormat.clock(card.todaySeconds))
            .scaledFont(size: 48, weight: .semibold)
            .monospacedDigit()
            .kerning(-1)
            .foregroundStyle(MobileTheme.label)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityLabel(Text("\(NowText.todayLabel) \(NowFormat.spokenDuration(card.todaySeconds))"))
    }

    private var mood: CharacterMood {
        card.isWorking ? (card.isStale ? .lost : .working) : .off
    }

    @ViewBuilder
    private var top: some View {
        if typeSize.isAccessibilitySize {
            // 접근성 글자: 상태 글자가 초상 옆에서 한 글자씩 꺾이지 않게 아래 줄로 내린다.
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center) {
                    portrait
                    Spacer(minLength: 8)
                    if onEditGoal != nil { editButton }
                }
                stateText
            }
        } else {
            HStack(alignment: .center, spacing: 14) {
                portrait
                stateText
                Spacer(minLength: 8)
                if onEditGoal != nil { editButton }
            }
        }
    }

    private var portrait: some View {
        CharacterPortrait(id: characterID, mood: mood, size: 54)
    }

    private var stateText: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(card.stateText)
                .font(.body.weight(.semibold))
                .foregroundStyle(stateColor)
                .fixedSize(horizontal: false, vertical: true)
            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(card.isStale ? MobileTheme.pending : MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var stateColor: Color {
        guard card.isWorking else { return MobileTheme.offWork }
        return card.isStale ? MobileTheme.pending : MobileTheme.working
    }

    private var subtitle: String {
        if card.isStale { return NowText.staleSubtitle }
        if card.isWorking, let started = card.sessionStartedAt { return NowText.sessionSince(NowFormat.clockTime(started)) }
        return NowText.offSubtitle
    }

    private var editButton: some View {
        Button(action: { onEditGoal?() }) {
            // 원 34pt(시안 `.b-ibtn`) · 누르는 칸 44pt.
            Image(systemName: "pencil")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MobileTheme.label2)
                .frame(width: 34, height: 34)
                .background(Circle().fill(MobileTheme.fill))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .padding(-5)
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(NowText.goalEdit))
    }

    private var meter: some View {
        VStack(alignment: .leading, spacing: 7) {
            if card.hasGoal {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        weekText
                        Spacer(minLength: 8)
                        percentText
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        weekText
                        percentText
                    }
                }
                ProgressBar(card.progress, style: card.isGoalComplete ? .done : .accent)
            } else {
                // 〔1.0.20〕 group 모드 개인 — 목표가 없다(PR-04). 이번 주 누적만.
                weekText
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(card.weekLine))
    }

    private var weekText: some View {
        let worked = Text(NowFormat.hoursMinutesText(card.weekSeconds))
            .fontWeight(.semibold)
            .foregroundStyle(MobileTheme.label)
        return Text(card.hasGoal ? "\(NowText.weekPrefix) \(worked) \(NowText.goalSuffix(hours: card.goalHours))" : "\(NowText.weekPrefix) \(worked)")
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var percentText: some View {
        Text("\(card.percent)%")
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(card.isGoalComplete ? MobileTheme.working : MobileTheme.label)
            .fixedSize()
    }
}

/// 연속 근무 칩(맥 `HeaderStreakChipLabel` 과 같은 문장 · 같은 기호). 0일도 그린다(사용자 예시가 "연속 0일 근무!"다).
/// 불꽃만 빨강이다 — 앰버(`pending`)는 같은 카드에서 '연결 끊김'을 말한다.
private struct NowStreakChip: View {
    let days: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: HeaderStreakCopy.icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(MobileTheme.danger)
            Text(HeaderStreakCopy.text(days))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 22)
        .background(Capsule().fill(MobileTheme.fill))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(HeaderStreakCopy.accessibilityLabel(days)))
    }
}

// MARK: - 지금 근무 중

struct NowWorkingSection: View {
    let store: NowStore

    var body: some View {
        let now = store.context.clock.now()
        let people = store.workingPeople(now: now)
        // 집중 중인 사람(1.0.17 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부")은 **한 번** 받아 줄마다 묻는다 — 출처는 메시지 스토어
        // 한 곳(`NowStore.focusedPeerIDs` → `MessagesStore.focusedPeerIDs` — [보내기] 잠금과 같은 겹치기 · 같은 차단 거르기).
        let focused = store.focusedPeerIDs
        let teammates = people.filter(\.isTeammate)
        let others = people.filter { !$0.isTeammate }
        let state = store.workingLoadState
        // [전체 보기]는 "우리 팀" 줄에 있다. 근무 중인 팀원이 없으면 그 줄이 없으므로 절 머리로 옮긴다 — 줄을 하나 더 세우면 첫 화면이 길어지고,
        // 머리의 사람 수는 "다른 팀" 줄(또는 "근무 중인 사람이 없어요")이 이미 말하고 있어 잃는 것이 없다.
        let showRoster: (() -> Void)? = store.showsTeamRosterEntry
            ? { store.openTeamRoster() }
            : nil
        let header = NowSectionHeader(
            title: NowText.workingTitle(count: nil),
            trailing: state == .loaded ? NowText.peopleCount(people.count) : nil,
            onShowTeamRoster: teammates.isEmpty ? showRoster : nil,
            rosterLinkTitle: store.worded(NowText.teamRosterSeeAllInHeader)
        )
        if state != .loaded || people.isEmpty {
            Section {
                Group {
                    if state == .loading {
                        LoadingRow()
                    } else if state == .failed {
                        // 모르는데 "근무 중인 사람이 없어요"나 스피너를 보이지 않는다. 다시 시도는 내 카드 자리 버튼 · 당겨서 새로고침.
                        LoadFailureRow(NowText.workingUnavailable, retry: nil)
                    } else {
                        Text(NowText.workingEmpty)
                            .font(.subheadline)
                            .foregroundStyle(MobileTheme.label2)
                    }
                }
                .cardSegmentRow(.single)
                .id(NowTab.workingSectionID)
            } header: {
                header
            } footer: {
                NowWorkingFooter(phoneWorkAvailable: store.phoneWorkAvailable)
            }
        } else if !teammates.isEmpty, !others.isEmpty {
            // 우리 팀 · 다른 팀은 그룹 두 장(시안 02 — 사이 12pt).
            Section {
                NowWorkingGroup(store: store, label: store.worded(NowText.ourTeam), people: teammates, focused: focused, anchorID: NowTab.workingSectionID, onShowRoster: showRoster)
            } header: {
                header
            }
            .listSectionSpacing(12)
            Section {
                NowWorkingGroup(store: store, label: store.worded(NowText.otherTeams), people: others, focused: focused, anchorID: nil)
            } footer: {
                NowWorkingFooter(phoneWorkAvailable: store.phoneWorkAvailable)
            }
        } else {
            Section {
                NowWorkingGroup(
                    store: store,
                    label: store.worded(teammates.isEmpty ? NowText.otherTeams : NowText.ourTeam),
                    people: people,
                    focused: focused,
                    anchorID: NowTab.workingSectionID,
                    onShowRoster: teammates.isEmpty ? nil : showRoster
                )
            } header: {
                header
            } footer: {
                NowWorkingFooter(phoneWorkAvailable: store.phoneWorkAvailable)
            }
        }
    }
}

/// 절 아래 한 줄(시안 `.b-foot`). 0.3.51 부터 폰도 근무를 시작·종료한다 — 서버에 그 함수가 없을 때만 옛 문장.
struct NowWorkingFooter: View {
    let phoneWorkAvailable: Bool

    var body: some View {
        Text(phoneWorkAvailable ? NowText.workingFooter : NowText.workingFooterMacOnly)
            .font(.footnote)
            .foregroundStyle(MobileTheme.label2)
            .fixedSize(horizontal: false, vertical: true)
            .listRowInsets(EdgeInsets(top: 8, leading: MobileTheme.titleMargin, bottom: 12, trailing: MobileTheme.titleMargin))
    }
}

/// 한 그룹(인셋 그룹 한 장): 이름 줄 "우리 팀 · 3명" + 사람 줄들. 구분선은 글자 시작점(64pt)부터.
struct NowWorkingGroup: View {
    let store: NowStore
    let label: String
    let people: [NowWorkingPerson]
    /// 집중 중인 사람(1.0.17 — `NowStore.focusedPeerIDs`). 줄마다 `contains` 만 묻는다.
    let focused: Set<String>
    /// 데모 장면 `working` 이 스크롤해 갈 자리(첫 그룹만).
    let anchorID: String?
    /// 우리 팀 묶음만: [전체 보기].
    var onShowRoster: (() -> Void)? = nil
    /// 〔1.0.23〕 '우리 팀' 줄 → 사람 프로필(`NowTab` 이 그룹 화면 문이 열렸을 때만 건다). 다른 팀 줄은 지금처럼 말풍선 → 대화.
    @Environment(\.openPersonProfile) private var openProfile

    static let dividerLeading: CGFloat = 64

    var body: some View {
        let count = people.count + 1
        Group {
            if let onShowRoster {
                // 큰 글자에서 셋이 한 줄에 안 들어가면 링크를 아래 줄로 내린다(이름이 세로로 꺾이지 않게 — 절 머리와 같은 처방).
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        labelAndCount
                        Spacer(minLength: 8)
                        NowTeamRosterLink(title: NowText.teamRosterSeeAll, action: onShowRoster)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        labelAndCount
                        NowTeamRosterLink(title: NowText.teamRosterSeeAll, action: onShowRoster)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    labelText
                    Spacer(minLength: 8)
                    countText
                }
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(MobileTheme.label2)
        .cardSegmentRow(
            .of(index: 0, count: count),
            padding: EdgeInsets(top: 12, leading: MobileTheme.cardPadding, bottom: 4, trailing: MobileTheme.cardPadding),
            dividerLeading: Self.dividerLeading
        )
        .id(anchorID ?? label)
        ForEach(Array(people.enumerated()), id: \.element.id) { offset, person in
            NowWorkingRow(person: person, isFocused: focused.contains(person.id), clock: store.context.clock) {
                store.context.router.open(.message(peerID: person.id))
            }
            .profileTap(profileAction(person))
            .cardSegmentRow(.of(index: 1 + offset, count: count), dividerLeading: Self.dividerLeading)
        }
    }

    private var labelText: some View {
        Text(label)
            .accessibilityAddTraits(.isHeader)
    }

    /// 우리 팀 줄만 프로필 입구(연 그룹 = 고른 그룹 — 지금 탭 명단은 고른 그룹 현황이다).
    private func profileAction(_ person: NowWorkingPerson) -> (() -> Void)? {
        guard person.isTeammate, let openProfile else { return nil }
        let groupID = store.context.links.groups?.selectedID
        return { openProfile(PersonProfileKey(userID: person.id, fallbackName: person.name, groupID: groupID, origin: .nowTeam)) }
    }

    private var countText: some View {
        Text(NowText.peopleCount(people.count))
            .monospacedDigit()
    }

    private var labelAndCount: some View {
        HStack(alignment: .firstTextBaseline) {
            labelText
            countText
        }
    }
}

/// 사람 한 줄(시안 B 사람 행): 이니셜 원 + 상태 점(초록 · 앰버) · 이름 뒤 센터 배지 · (끊김 부제) · 오른쪽 = 우리 팀 경과 / 다른 팀 말 걸기.
struct NowWorkingRow: View {
    let person: NowWorkingPerson
    /// 이 사람이 집중 중인가(1.0.17 · 대표 답 #d_6A32rmcoJZZd — 우리 팀 · 다른 팀 줄 모두). 이름 뒤 '집중' 칩 — 이 줄은 조각을 하나씩
    /// 읽으므로 보이스오버는 칩 자신이 "집중 중"으로 말한다(`FocusChip`). 다른 팀 줄의 [말 걸기]는 그대로 대화를 연다(보내기만 막힌다).
    var isFocused: Bool = false
    let clock: MobileClock
    let onTalk: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // 접근성 글자 크기: 한 줄에 아바타 · 이름 · 배지 · 시간을 두면 이름이 한 글자씩 세로로 꺾였다(AX5 스크린샷 실측).
                // 첫 줄은 아바타 · 이름(+ 다른 팀 말 걸기 버튼), 끊김 부제와 우리 팀 경과는 아랫줄로 내린다.
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 12) {
                        avatar
                        PersonName(person.name, center: person.center, chips: PersonName.focusChips(isFocused: isFocused))
                        if !person.isTeammate {
                            Spacer(minLength: 8)
                            trailing
                        }
                    }
                    // 상태메시지(v0.3.51)는 접근성 크기에서 아랫줄로 — 여러 줄로 접혀도 이름을 꺾지 않는다.
                    if let status = person.statusMessage { statusText(status, lineLimit: 3) }
                    if person.isStale { staleText }
                    if person.isTeammate { trailing }
                }
            } else {
                HStack(spacing: 12) {
                    avatar
                    VStack(alignment: .leading, spacing: 1) {
                        PersonName(person.name, center: person.center, chips: PersonName.focusChips(isFocused: isFocused))
                        // 상태메시지(v0.3.51) — 있는 사람만 이름 아래 한 줄(꼬리 줄임표).
                        if let status = person.statusMessage { statusText(status, lineLimit: 1) }
                        if person.isStale { staleText }
                    }
                    Spacer(minLength: 8)
                    trailing
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
    }

    private func statusText(_ status: String, lineLimit: Int) -> some View {
        Text(status)
            .font(MobileTheme.rowSubtitle)
            .foregroundStyle(MobileTheme.label2)
            .lineLimit(lineLimit)
            .truncationMode(.tail)
            .accessibilityLabel(Text("상태메시지 \(status)"))
    }

    private var avatar: some View {
        PersonAvatar(name: person.name, status: person.isStale ? .pending : .working, url: person.avatarURL, userID: person.id, size: 36)
    }

    private var staleText: some View {
        let relative = person.lastSeenAt.map { MobileRelativeTime.text(for: $0, now: clock.now()) }
        return Text(NowText.staleLastSeen(relative))
            .font(MobileTheme.rowSubtitle)
            .foregroundStyle(MobileTheme.pending)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var trailing: some View {
        if person.isTeammate {
            // 경과는 분 단위라 1분마다만 다시 그린다. 신호가 끊긴 사람은 스토어가 멈춘 값을 준다.
            TimelineView(.everyMinute) { _ in
                let seconds = elapsed(now: clock.now())
                Text(NowFormat.hoursMinutesText(seconds))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize()
                    .accessibilityLabel(Text("근무 \(NowFormat.spokenDuration(seconds))째"))
            }
        } else {
            Button(action: onTalk) {
                Image(systemName: "bubble.left")
                    .font(.body)
                    // 기호는 XXXL 에서 멈춘다(누르는 칸은 44pt 그대로) — 접근성 크기에서 카드 끝을 넘었다(AX3 실측).
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(MobileTheme.accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .padding(.vertical, -4)
            .padding(.trailing, -12)
            .accessibilityLabel(Text(NowText.talkTo(person.name)))
        }
    }

    private func elapsed(now: Date) -> Int {
        if person.isStale { return person.elapsedSeconds ?? 0 }
        guard let startedAt = person.startedAt else { return person.elapsedSeconds ?? 0 }
        return max(0, Int(now.timeIntervalSince(startedAt)))
    }
}
#endif
