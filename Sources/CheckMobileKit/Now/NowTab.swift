#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

/// 지금 탭 화면(SPEC-ios §3.2 · 새 디자인 2단계 SCREENS §2 · 시안 a-now): 맨 위 안내 → 머리 칸 62(날짜 한 줄 — 큰 제목 '지금' 없음, 대표 12-07) →
/// 무대 카드(C18 — 착용 캐릭터가 카드 뒤에 서고 머리가 카드 위로 · 근무 글 · [집중] · 타이머 54 · 이번 주 줄 + 막대 · 근무 시작/종료) ·
/// 그룹 카드 · 오늘 할 일 · 지금 근무 중(우리 팀 경과 / 다른 팀 말 걸기). 시스템 내비 막대는 숨긴다(C11 길 (가) — 제목은 뒤로 단추 글자로만).
/// 경로는 `router.pathBinding(for: .now)`, 딥링크(`aingcheck://now` — 위젯 탭)는 `consumePendingRoute(for: .now)` 로 꺼낸다.
struct NowTab: View {
    let store: NowStore
    @State private var isGoalSheetPresented = false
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
                    // 〔새 디자인 2단계〕 맨 위 안내(운영 공지 · 새 버전 · 경고)는 날짜 머리 **위**에 선다 — 무대 캐릭터 머리가 카드 위 88 까지 올라와
                    // (머리 칸 62 + 여백 30) 그 사이에 줄이 끼면 캐릭터가 줄을 가린다(안드로이드 stage2a 와 같은 차례).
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
                    NowStatusSection(store: store, header: NowTab.expandedSubtitle(store: store), onEditGoal: {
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
                            } else if GroupsRules.showsSoloCard(itemsLoaded: groups.itemsLoaded, hasGroups: groups.hasGroups) {
                                // 〔1.0.27 · 6번〕 내 그룹을 받은 뒤에만(받기 전 · 실패는 '그룹 없음'이 아니다 — 안드로이드와 같은 문).
                                GroupSoloCard(pendingLine: GroupsRules.soloPendingLine(hasGroups: groups.hasGroups, requests: groups.outgoingRequests),
                                              onEnterCode: { showsMyGroups = true },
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
                // 〔1.0.27 · 17번〕 미션 화면 '할 일' 줄을 눌러 왔다 — '오늘 할 일'을 화면 가운데로(나타날 때 · 부탁이 바뀔 때 한 번).
                .task(id: store.todoFocusSerial) {
                    guard store.consumeTodoFocus() else { return }
                    // 탭이 막 바뀐 참이면 행이 그려질 틈을 준다(아직 없는 행으로는 가지 못한다).
                    try? await Task.sleep(for: .milliseconds(150))
                    withAnimation(.snappy) { proxy.scrollTo(NowTab.todoSectionID, anchor: .center) }
                }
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
                    case .teamRoster: NowTeamRosterScreen(store: store).pushedBarFollowsAppScheme()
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
                // 제목은 화면에 안 보이고(C11 길 (가) — 막대를 숨긴다) 하위 화면 뒤로 단추 글자 · 접근성 제목으로만 남는다.
                .navigationTitle(NowText.title)
                .tabRootHeaderChrome()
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
    /// 〔1.0.27 · 17번〕 '오늘 할 일' 첫 줄(입력 줄) — 미션 화면 할 일 줄이 여기로 스크롤한다.
    static let todoSectionID = "now.todos"
    /// 부제와 첫 카드 사이(시안 14pt) — grouped 목록의 첫 절 위 기본 틈을 줄인다.
    static let listTopMargin: CGFloat = 4

    /// 머리 칸 날짜 한 줄 "9월 17일 목요일 · 아잉 데모팀"(legacy 만 팀 이름).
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
    /// 〔B1〕 값이 있으면 오른쪽 'n명' 글자가 'n명 ›' 입구가 된다(누르면 우리 팀 명단 — 누르는 높이 44 · 자리는 글자 높이만).
    var onCountTap: (() -> Void)? = nil
    /// 입구 읽는 말("3명, 우리 팀 전체 보기" — `NowWorkingFaces.countSpoken`).
    var countSpoken: String? = nil

    var body: some View {
        content
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 16, leading: MobileTheme.titleMargin, bottom: 8, trailing: MobileTheme.titleMargin))
    }

    @ViewBuilder
    private var content: some View {
        if let onCountTap, let trailing {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(MobileTheme.sectionTitle)
                    .foregroundStyle(MobileTheme.label2)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button(action: onCountTap) {
                    HStack(spacing: 2) {
                        Text(trailing).font(MobileTheme.type13.monospacedDigit())
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(MobileTheme.label3Text)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressedOpacityStyle())
                // 누르는 높이 44 는 지키되 머리 줄 높이는 글 높이 그대로(그룹 화면 '6명 ›' 과 같은 수).
                .padding(.vertical, -12)
                .accessibilityLabel(Text(countSpoken ?? trailing))
            }
        } else {
            SectionHeader(title, trailing: trailing.map { .text($0) } ?? .none)
        }
    }
}

// MARK: - 내 상태

/// 머리 칸(새 디자인 C11 지금 탭 꼴): 칸 62 · 날짜 한 줄 `type15` 600 `label2`(왼쪽 20 · 위 12). 큰 제목 '지금'은 없다(대표 12-07 "쓸데없이 상단에
/// 지금 이라는 단어는 왜 넣어 이상하니까 빼") — 탭 이름 '지금'은 아래 탭 막대가 말한다. 오른쪽은 무대 캐릭터 머리 자리라 글은 보이는 몸 왼쪽 8 앞에서
/// 줄임표로 멈춘다(`NowHeaderLayout.textTrailing`). 화면 첫 머리로 읽는다. 놓이는 행이 좌우 `sideMargin` 을 이미 준다.
struct NowDateHeader: View {
    let text: String

    var body: some View {
        Text(text)
            .font(MobileTheme.type15Strong)
            .foregroundStyle(MobileTheme.label2)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            .padding(.leading, MobileTheme.titleMargin - MobileTheme.sideMargin)
            .padding(.trailing, NowHeaderLayout.textTrailing - MobileTheme.sideMargin)
            .padding(.top, NowHeaderLayout.top)
            .frame(maxWidth: .infinity, minHeight: NowHeaderLayout.height, alignment: .topLeading)
    }
}

struct NowStatusSection: View {
    let store: NowStore
    /// 머리 칸 날짜 한 줄(`NowTab.expandedSubtitle`).
    let header: String
    let onEditGoal: () -> Void
    @State private var isConfirmingStop = false

    var body: some View {
        if store.hasNoTeam, !store.isPersonalInGroupMode {
            // 무소속(legacy): 무대 없이 머리 칸만 — 맨 위 버튼은 꺼진 채 이유를 말한다(0.3.51). 아래 합류 카드가 그 이유를 푸는 자리다.
            // group 모드 개인은 여기로 오지 않는다 — 혼자 근무하고, 그룹 들기는 위 '혼자서도 돼요' 카드가 맡는다.
            Section {
                NowDateHeader(text: header)
                    .nowStageRow()
            }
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
                // 머리 칸과 무대 카드를 **한 행**에 — 캐릭터 머리가 카드 위 88 까지 올라와 머리 칸에 걸친다(행을 나누면 셀 경계에서 잘리거나 겹침 차례가 흔들린다).
                VStack(alignment: .leading, spacing: 0) {
                    NowDateHeader(text: header)
                    CharacterStageCard(.now) {
                        // 착용 캐릭터(표정 = 근무 · 끊김 · 쉼). 1초 TimelineView **밖** — 그림을 1초마다 다시 만들지 않는다.
                        let characterID = store.displayedCharacterID
                        let mood = store.displayedMood
                        CharacterPortrait(id: characterID, mood: mood, size: StagePlacement.now.artSize, framed: false)
                    } content: {
                        firstLine
                        // 〔1.0.25 · A03〕 [집중] 을 눌러 실패 · 거절했으면 그 이유 한 줄(다음 누름이 걷는다 — 안드로이드 카드 첫 줄 아래 InlineNotice).
                        if let messages = store.context.links.messages, messages.canToggleFocusMode, let failed = messages.focusModeNotice {
                            InlineNotice(text: failed, kind: .error)
                                .padding(.top, 4)
                        }
                        // 오늘 누적은 1초마다 폰이 센다(서버 세션 시작 시각 기준). 시각은 스토어 시계에서만 읽는다(데모는 멈춘 시계).
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            content(now: store.context.clock.now())
                        }
                        // 근무 시작·종료(0.3.51). 1초 TimelineView **밖** — 버튼이 1초마다 다시 만들어지지 않게.
                        if showsControl {
                            NowWorkControlRow(store: store, onStop: { isConfirmingStop = true })
                                .padding(.top, 18)
                        }
                    }
                }
                .nowStageRow()
                #if DEBUG
                .task {
                    // 데모 스크린샷 전용(`-AingCheckDemoConfirm stop`): 근무 종료 확인 시트(B5)를 연다. 출시 빌드엔 없다.
                    let args = ProcessInfo.processInfo.arguments
                    guard store.context.isDemo, let index = args.firstIndex(of: "-AingCheckDemoConfirm"),
                          args.indices.contains(index + 1), args[index + 1] == "stop" else { return }
                    try? await Task.sleep(for: .seconds(2))
                    if store.showsWorkControl { isConfirmingStop = true }
                }
                #endif
            }
            // 〔B5 · C20〕 근무 종료 확인 = 아래 확인 시트(안드로이드와 같은 한 벌). 문구 · 결과 그대로.
            .sheet(isPresented: $isConfirmingStop) {
                AingConfirmSheet(
                    title: NowText.workStopConfirmTitle,
                    message: NowText.workStopConfirmMessage(origin: store.myWorkOrigin),
                    confirmTitle: NowText.workStop,
                    cancelTitle: NowText.close,
                    onConfirm: {
                        isConfirmingStop = false
                        Task { await store.clockOut() }
                    },
                    onCancel: { isConfirmingStop = false }
                )
            }
        }
    }

    /// 카드 첫 줄: 근무 글(C17 — 점 + `type13`) · 맞은편 [집중](〔1.0.25 · A03〕 안드로이드 판 10 WP-17 B안 — 머리 오른쪽은 무대 캐릭터 머리
    /// 자리라 카드 첫 줄로 옮겼다. 끌 수 없는 서버면 단추가 없다). 근무 글만 1초마다 다시 본다(끊김은 시각이 지나며 바뀐다).
    private var firstLine: some View {
        HStack(alignment: .center, spacing: 8) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if let card = store.myCard(now: store.context.clock.now()) {
                    WorkingLabel(card.stateText, color: NowStatusCard.stateColor(card), dot: card.isWorking)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let messages = store.context.links.messages {
                NowFocusModeButton(messages: messages)
            }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if let card = store.myCard(now: now) {
            NowStatusCard(card: card, onEditGoal: store.canEditGoalHere ? onEditGoal : nil, goalCaption: store.personalGoalCaption)
        } else if store.teamLoadState == .failed || (store.isPersonalInGroupMode && store.personalWorkFetchedAt != nil) {
            // 〔1.0.20〕 개인: 내 근무를 물었는데 서버가 모른다(함수 없음) — 도는 요청이 없는데 "불러오는 중"을 남기지 않는다.
            // 시도는 끝났는데 모른다(오프라인 · 5xx) — 도는 요청이 없는데 "불러오는 중"을 남기지 않는다.
            NowUnavailableRow(title: NowText.statusUnavailableTitle, isRetrying: store.isRefreshing) { store.refresh() }
        } else {
            LoadingRow()
        }
    }
}

private extension View {
    /// 무대 행(머리 칸 + 무대 카드): 카드 조각이 아니라 행 전체가 투명 — 카드는 `CharacterStageCard` 가 그린다. 좌우 `sideMargin`.
    func nowStageRow() -> some View {
        self
            .padding(.horizontal, MobileTheme.sideMargin)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// 근무 시작·종료 줄(0.3.51 — 무대 카드 아래). 근무 중이 아니면 [근무 시작], 근무 중이면 [근무 종료](누르면 확인을 받는다) — 새 디자인 C03
/// 주 단추 lg 50 하나(같은 자리 · 같은 모양 · 근무 종료도 라벤더). 〔B4〕 아래 안내는 **최대 한 줄**(`NowWorkLines.notice` — 알림 꺼짐 경고 ·
/// 방금 누른 결과 · 무소속 까닭). 폰 · 맥 · PC 근무 설명은 설정 '근무' 묶음으로 옮겼다.
struct NowWorkControlRow: View {
    let store: NowStore
    let onStop: () -> Void

    var body: some View {
        let working = store.isMyWorkOpen
        let origin = store.myWorkOrigin
        VStack(alignment: .leading, spacing: 8) {
            if working {
                AingButton(
                    NowText.workStop, systemImage: "stop.fill", kind: .filled, size: .lg, fillsWidth: true,
                    isBusy: store.isWorkBusy, action: onStop
                )
                .disabled(store.isWorkBusy)
            } else {
                AingButton(
                    NowText.workStart, systemImage: "play.fill", kind: .filled, size: .lg, fillsWidth: true,
                    isBusy: store.isWorkBusy
                ) {
                    Task { await store.clockIn() }
                }
                .disabled(store.isWorkBusy || (store.hasNoTeam && !store.isPersonalInGroupMode))
            }
            if let notice = NowWorkLines.notice(hasNoTeam: store.hasNoTeam && !store.isPersonalInGroupMode, working: working, origin: origin,
                                                pushDenied: store.context.links.push?.authorization == .denied,
                                                result: store.visibleWorkNotice, autoEnd: store.autoEndLine,
                                                checkUndelivered: store.workCheckUndelivered) {
                InlineNotice(text: notice.text, kind: notice.warning ? .warning : .info)
            }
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

/// 내 카드 몸(시안 a-now `.mine` — 새 디자인 2단계): 큰 타이머 `timer54`(옆에 연속 근무 칩) → '10:20부터' `type13` → 이번 주 줄
/// ('이번 주 **15시간 48분** / 40시간' · % `accent` 600) → 막대(달성도도 라벤더 — 민트는 근무 중 표시에만) + 목표 연필(원 28 · 누름 44).
/// 첫 줄 근무 글 · 캐릭터는 무대 카드가 그린다. 근무 상태는 근무 글 색과 캐릭터 표정이 말한다(민트 근무 중 · 앰버 연결 끊김 · 회색 근무 안 함).
struct NowStatusCard: View {
    let card: NowMyCard
    /// 목표 연필(nil = 세우지 않음 — group 모드 일반 그룹원 · 개인). 〔1.0.20〕
    let onEditGoal: (() -> Void)?
    /// 〔1.0.25 · A48〕 이번 주 줄 위 머리글 — 고리가 내 목표일 때만 "내 목표 · 주 30시간"(서버 스위치가 켜졌을 때 · 디버그 미리 보기).
    /// 출시 빌드 · 꺼짐이면 늘 nil 이라 카드가 지금과 같다.
    var goalCaption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            timerLine
                .padding(.top, 4)
            Text(subtitle)
                .font(MobileTheme.type13)
                .foregroundStyle(card.isStale ? MobileTheme.pending : MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
            meter
                .padding(.top, 18)
        }
    }

    /// 근무 글 색(C17): 근무 중 `working` · 끊김 `pending` · 근무 안 함 `label2`(색 없음 — 민트는 근무 중에만).
    static func stateColor(_ card: NowMyCard) -> Color {
        guard card.isWorking else { return MobileTheme.label2 }
        return card.isStale ? MobileTheme.pending : MobileTheme.working
    }

    /// 큰 타이머 줄 — 타이머 혼자다. 〔B2 · 동작 바뀜〕 연속 근무 칩은 나 탭 '이번 주 근무' 카드의 작은 알약으로 옮겼다(안드로이드 1ac47b0b 와 같다).
    private var timerLine: some View { timer }

    private var timer: some View {
        Text(NowFormat.clock(card.todaySeconds))
            .aingTimer54()
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityLabel(Text("\(NowText.todayLabel) \(NowFormat.spokenDuration(card.todaySeconds))"))
    }

    private var subtitle: String {
        if card.isStale { return NowText.staleSubtitle }
        if card.isWorking, let started = card.sessionStartedAt { return NowText.sessionSince(NowFormat.clockTime(started)) }
        return NowText.offSubtitle
    }

    /// 목표 연필 — 원 28(시안 `.b-ibtn` 작은 꼴) · 누르는 칸 44(막대 줄 높이를 늘리지 않게 위아래로 8 씩 넘친다).
    private var editButton: some View {
        Button(action: { onEditGoal?() }) {
            Image(systemName: "pencil")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MobileTheme.label2)
                .frame(width: 28, height: 28)
                .background(Circle().fill(MobileTheme.fill))
                .frame(width: 44, height: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .padding(.vertical, -8)
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(NowText.goalEdit))
    }

    @ViewBuilder
    private var meter: some View {
        if card.hasGoal {
            VStack(alignment: .leading, spacing: 8) {
                if let goalCaption {
                    Text(goalCaption)
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label2)
                        .lineLimit(1)
                        .padding(.bottom, -4)
                }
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
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text([goalCaption, card.weekLine].compactMap { $0 }.joined(separator: ", ")))
                HStack(alignment: .center, spacing: 4) {
                    ProgressBar(card.progress, style: .accent)
                        .accessibilityHidden(true)
                    if onEditGoal != nil { editButton }
                }
            }
        } else {
            // 〔1.0.20〕 group 모드 개인 — 목표가 없다(PR-04). 이번 주 누적만.
            HStack(alignment: .center, spacing: 8) {
                weekText
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(card.weekLine))
                Spacer(minLength: 0)
                if onEditGoal != nil { editButton }
            }
        }
    }

    private var weekText: some View {
        let worked = Text(NowFormat.hoursMinutesText(card.weekSeconds))
            .fontWeight(.semibold)
            .foregroundStyle(MobileTheme.label)
        return Text(card.hasGoal ? "\(NowText.weekPrefix) \(worked) \(NowText.goalSuffix(hours: card.goalHours))" : "\(NowText.weekPrefix) \(worked)")
            .font(MobileTheme.type13)
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var percentText: some View {
        Text("\(card.percent)%")
            .font(MobileTheme.type13Strong)
            .monospacedDigit()
            .foregroundStyle(MobileTheme.accent)
            .fixedSize()
    }
}

// MARK: - 지금 근무 중

/// 〔B1 · 대표-04 ① #d_UZXsEuAZkARC〕 지금 근무 중 = 머리 '지금 근무 중' + 'n명 ›'(명단이 있으면 누르면 우리 팀 명단) → 면 카드 안 얼굴 줄
/// (얼굴 52 + 이름 12/500 한 줄, 많으면 옆으로 넘김 — 규칙 `NowWorkingFaces`). 얼굴을 누르면: 같은 그룹 사람 = 프로필 시트(그룹 화면 문이 열렸을 때) ·
/// 다른 그룹 사람 = 대화 · 그 밖 = 누름 없음. 상태메시지 · 집중 칩 · 경과는 명단 화면 줄에 있다. 받았고 0명이면 절이 없다.
struct NowWorkingSection: View {
    let store: NowStore
    /// 〔1.0.23〕 같은 그룹 얼굴 → 사람 프로필(`NowTab` 이 그룹 화면 문이 열렸을 때만 건다).
    @Environment(\.openPersonProfile) private var openProfile

    var body: some View {
        let now = store.context.clock.now()
        let people = NowWorkingFaces.ordered(store.workingPeople(now: now))
        let state = store.workingLoadState
        if NowWorkingFaces.showsSection(state: state, count: people.count) {
            // 집중 중인 사람(1.0.17 · 대표 답 #d_6A32rmcoJZZd)은 **한 번** 받아 얼굴마다 묻는다 — 출처는 메시지 스토어 한 곳
            // (`NowStore.focusedPeerIDs` → `MessagesStore.focusedPeerIDs`). 얼굴 띠라 칩 없이 보이스오버 말만.
            let focused = store.focusedPeerIDs
            let showRoster: (() -> Void)? = store.showsTeamRosterEntry ? { store.openTeamRoster() } : nil
            Section {
                Group {
                    switch state {
                    case .loading:
                        LoadingRow()
                            .cardSegmentRow(.single)
                    case .failed:
                        // 모르는데 "근무 중인 사람이 없어요"나 스피너를 보이지 않는다. 다시 시도는 내 카드 자리 버튼 · 당겨서 새로고침.
                        LoadFailureRow(NowText.workingUnavailable, retry: nil)
                            .cardSegmentRow(.single)
                    case .loaded:
                        NowWorkingFacesRow(people: people, focused: focused) { person in
                            NowWorkingFaces.tap(isTeammate: person.isTeammate, canOpenProfile: openProfile != nil)
                        } onTap: { person in
                            open(person)
                        }
                        .cardSegmentRow(.single, padding: EdgeInsets())
                    }
                }
                .id(NowTab.workingSectionID)
            } header: {
                NowSectionHeader(
                    title: NowText.workingTitle(count: nil),
                    trailing: state == .loaded ? NowText.peopleCount(people.count) : nil,
                    onCountTap: state == .loaded ? showRoster : nil,
                    countSpoken: NowWorkingFaces.countSpoken(count: people.count, rosterTitle: store.worded(NowText.teamRosterSeeAllInHeader))
                )
            }
        }
    }

    private func open(_ person: NowWorkingPerson) {
        switch NowWorkingFaces.tap(isTeammate: person.isTeammate, canOpenProfile: openProfile != nil) {
        case .profile:
            // 연 그룹 = 고른 그룹(지금 탭 근무 중은 고른 그룹 현황이다).
            let groupID = store.context.links.groups?.selectedID
            openProfile?(PersonProfileKey(userID: person.id, fallbackName: person.name, groupID: groupID, origin: .nowTeam))
        case .talk:
            store.context.router.open(.message(peerID: person.id))
        case .none:
            break
        }
    }
}

/// 면 카드 안 얼굴 줄: 안쪽 위 14 · 아래 12 · 좌우 16, 칸 사이는 줄 폭에 고르게(12 … 24), 넘치면 옆으로 넘김(안드로이드 `NowWorkingFaces`).
struct NowWorkingFacesRow: View {
    let people: [NowWorkingPerson]
    let focused: Set<String>
    let tap: (NowWorkingPerson) -> NowWorkingTap
    let onTap: (NowWorkingPerson) -> Void
    @State private var width: CGFloat = 0
    /// 얼굴 칸 폭은 글자 크기를 따라 커진다(얼굴 `PersonAvatar` 도 글자 크기를 따른다 — 칸이 얼굴보다 좁아지지 않게).
    @ScaledMetric(relativeTo: .caption) private var cell = NowWorkingFaces.cell

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: NowWorkingFaces.gap(available: width - NowWorkingFaces.insetSide * 2, count: people.count, cell: cell)) {
                ForEach(people) { person in
                    face(person, tap: tap(person))
                }
            }
            .padding(EdgeInsets(top: NowWorkingFaces.insetTop, leading: NowWorkingFaces.insetSide,
                                bottom: NowWorkingFaces.insetBottom, trailing: NowWorkingFaces.insetSide))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// 얼굴 52(사진 우선 · 근무 점 — 끊겼으면 앰버) + 이름 12/500 `label2` 한 줄. 읽는 말 = "이름, 근무 중"(끊김이면 "연결 끊김").
    @ViewBuilder
    private func face(_ person: NowWorkingPerson, tap: NowWorkingTap) -> some View {
        let cellView = VStack(spacing: 6) {
            PersonAvatar(name: person.name, status: person.isStale ? .pending : .working, url: person.avatarURL, userID: person.id,
                         size: NowWorkingFaces.face)
            Text(person.name)
                .font(MobileTheme.type12Regular)
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(width: cell)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(NowWorkingFaces.spoken(name: person.name, isStale: person.isStale, isFocused: focused.contains(person.id))))
        switch tap {
        case .profile:
            Button { onTap(person) } label: { cellView }
                .buttonStyle(.plain)
                .accessibilityHint(Text(GroupsText.profileHint))
        case .talk:
            Button { onTap(person) } label: { cellView }
                .buttonStyle(.plain)
                .accessibilityHint(Text(NowText.talkTo(person.name)))
        case .none:
            cellView
        }
    }
}
#endif
