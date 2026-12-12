#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

/// 순위 탭 화면(SPEC-ios §3.4 · 재디자인 시안 B 05·06): 큰 제목 + 한 줄 부제(판의 기간) · 세그먼트 3개 — 팀 리그 · AI 토큰 · 미니게임.
/// 경로는 `router.pathBinding(for: .rankings)`(하위 화면은 없다), 딥링크 `aingcheck://rankings/<board>` 는 세그먼트를 고른다.
struct RankingsTab: View {
    let store: RankingsStore

    var body: some View {
        let router = store.context.router
        // 1.0.20 B안 ⑦: 그룹 문(`groups_ui`)이 열렸을 때만 범위 메뉴(머리 오른쪽 '전체 ▾' — B11d)와 그룹 판을 그린다. 닫혀 있으면 지금 모습 그대로.
        let groups = store.context.links.groups.flatMap { $0.isVisible ? $0 : nil }
        NavigationStack(path: router.pathBinding(for: .rankings)) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // 〔새 디자인 3단계 · SCREENS §4 · C11 길 (가)〕 탭 머리 '순위'(막대 숨김) · 아래 한 줄 판 기간.
                        // 〔B11d〕 그룹 문이 열렸으면 머리 오른쪽 한 줄 '전체 ▾'(예전 칩 줄을 접었다).
                        ScreenHeader(AingTab.rankings.title) {
                            if let groups { GroupRankingScopeMenu(groups: groups) }
                        }
                        .padding(.horizontal, -MobileTheme.sideMargin)
                        // 〔R03〕 근무 · AI 토큰 판은 이 줄이 없다(기간은 판 위 기간 줄이 말한다).
                        if let subtitle = store.boardSubtitle { RankingsBoardSubtitle(text: subtitle) }
                        boardPicker(groupMode: groups != nil)
                            .padding(.top, 14)
                        switch store.board {
                        case .league:
                            if let groups {
                                switch groups.rankingScope {
                                case .all:
                                    GroupLeagueSection(groups: groups) { id in
                                        groups.selectRankingGroup(id)
                                        store.select(board: .league)
                                    }
                                case .group(let id):
                                    GroupPersonRankingSection(groups: groups, groupID: id, router: router, messages: store.context.links.messages,
                                                              now: { store.context.clock.now() })
                                }
                            } else {
                                RankingsLeagueSection(store: store)
                            }
                        case .tokens:
                            if let groups, groups.rankingScope == .all, groups.needsGlobalOptIn(.tokens) {
                                GroupGlobalOptInCard { Task { if await groups.optInGlobal(.tokens) { await store.refresh() } } }
                            } else {
                                RankingsTokenSection(store: store)
                            }
                        case .minigame:
                            if let groups, groups.rankingScope == .all, groups.needsGlobalOptIn(.minigame) {
                                GroupGlobalOptInCard { Task { if await groups.optInGlobal(.minigame) { await store.refresh() } } }
                            } else {
                                RankingsMiniGameSection(store: store)
                            }
                        }
                        Color.clear.frame(height: 1).id(RankingsDemoHooks.bottomAnchor)
                    }
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, MobileTheme.space6)
                }
                .refreshable {
                    store.context.links.groups?.needs(.rankings)
                    await store.refresh()
                }
                // 〔1.0.23〕 사람 프로필에서 신고하면 프로필이 닫히고 '신고를 받았어요'가 이 화면에 뜬다(덧붙임 4).
                .groupToast(groups)
                .background(MobileTheme.background.ignoresSafeArea())
                // 제목은 화면에 안 보이고(C11 길 (가) — 막대를 숨긴다) 하위 화면 뒤로 단추 글자 · 접근성 제목으로만 남는다.
                .navigationTitle(AingTab.rankings.title)
                .tabRootHeaderChrome()
                .onAppear { RankingsDemoHooks.scrollIfRequested(proxy) }
                // 〔1.0.24 · F03〕 칩([전체] / 그룹)을 바꾸면 토큰 · 미니게임 판을 그 범위로 다시 받는다.
                .onChange(of: groups?.rankArguments) { _, _ in store.refreshIfStale() }
            }
        }
        .onAppear {
            consumeRoute()
            store.tabDidAppear()
        }
        .onDisappear { store.tabDidDisappear() }
        .onChange(of: router.routeSerial) { consumeRoute() }
    }

    /// 그룹 모드면 첫 칸이 '근무'(그룹 리그 · 그룹 안 사람별 근무), 아니면 지금처럼 '팀 리그'.
    private func boardPicker(groupMode: Bool) -> some View {
        Picker(
            "순위 종류",
            selection: Binding(get: { store.board }, set: { store.select(board: $0) })
        ) {
            ForEach(AingRoute.RankingsBoard.allCases, id: \.self) { board in
                Text(groupMode && board == .league ? GroupsText.workSegment : RankingsText.segmentTitle(board)).tag(board)
            }
        }
        .pickerStyle(.segmented)
    }

    private func consumeRoute() {
        if let route = store.context.router.consumePendingRoute(for: .rankings) {
            store.open(route)
        }
    }
}

// MARK: - 제목 부제

/// 탭 머리 바로 아래 한 줄(판의 기간) — 메시지 탭 부제와 같은 꼴(`type13` `label2` · x = 20). 스크롤하면 머리와 함께 올라간다.
private struct RankingsBoardSubtitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(MobileTheme.type13)
            .foregroundStyle(MobileTheme.label2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 데모 스크린샷 전용(DEBUG): `-AingCheckDemoRankingsScroll bottom` 이면 판 맨 아래(상품 안내)까지 내린다. Release 에서는 아무것도 안 한다.
@MainActor
enum RankingsDemoHooks {
    static let bottomAnchor = "rankings-bottom"

    static func scrollIfRequested(_ proxy: ScrollViewProxy) {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-AingCheckDemoRankingsScroll"), arguments.indices.contains(index + 1),
              arguments[index + 1] == "bottom" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            proxy.scrollTo(bottomAnchor, anchor: .bottom)
        }
        #endif
    }
}

// MARK: - 공용 조각

/// 순위 원·메달·칩·행 문법은 게임 탭과 같은 공용 부품이다 — 같은 순위를 두 탭이 다르게 그리던 결함.
/// 원·칩은 `Components/MobileRankComponents.swift`, 행 조립(`RankRow`·`RankRowBody`·`RankRowFace`·치수)과
/// 어제 1등(`ChampionRow`)은 통합 때 `Components/RankBoardParts.swift` 로 승격했다.
typealias RankingsRankBadge = RankBadge
typealias RankingsChip = AingChip
typealias RankingsGroupRow = RankRow
typealias RankingsAdaptiveRow = RankRowBody
typealias RankingsRowMetrics = RankRowMetrics
typealias RankingsScaledMetrics = RankRowScaledMetrics
typealias RankingsFace = RankRowFace

/// 판 위 기간 줄(〔1.0.25 출시 전 R03 · 12-11 시안 §1-3 · 안드로이드 `PhonePeriodLine`〕): 왼쪽 글 13/500 `label2`('이번 주 · 6명' ·
/// '이번 주 · 1인당 평균' · '9월 · 이번 달') · 오른쪽 기간 넘기기. 위 18 · 아래 8 · 최소 30 · 좌우 4 들임(글자 x = 20).
/// 큰 글자(접근성 크기)에서는 넘기기를 아래 줄로 내린다(공용 `SectionHeaderBar` 와 같은 갈림).
struct RankingsPeriodLine<Trailing: View>: View {
    let text: String
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    label
                    trailing
                }
            } else {
                HStack(alignment: .center, spacing: 8) {
                    label
                    Spacer(minLength: 8)
                    trailing
                }
            }
        }
        .frame(minHeight: 30)
        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
        .padding(.top, 18)
        .padding(.bottom, 8)
    }

    private var label: some View {
        Text(text)
            .font(MobileTheme.type13)
            .foregroundStyle(MobileTheme.label2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 판 머리(시안 `.b-sh`): 제목 19 bold + 오른쪽 부속(보조 글자 · 게임 메뉴 알약 · 달 넘기기). 위 18 · 아래 8 · 좌우 20.
/// 공용 `SectionHeaderBar`(통합 때 승격 — 위 여백만 순위 판 값 18)의 얇은 겉면.
struct RankingsSectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing

    var body: some View {
        SectionHeaderBar(title, topPadding: 18) { trailing }
    }
}

/// 이름 줄 — 공용 `PersonName` 한 벌(통합 때 승격: 이름 + 센터 배지 + 칩, 큰 글자에서 칩을 아래 줄로, 틴트 행 안 파랑 칩은
/// 다크에서 테두리형). 순위 탭은 **화면 글자** 센터("서울")를 들고 있어 서버 값으로 바꿔 넘기는 일만 한다.
struct RankingsNameLine: View {
    enum Chip: Equatable {
        case myTeam
        case me
        case privateUsage
    }

    let name: String
    let center: String?
    var chips: [Chip] = []
    var nameFont: Font = MobileTheme.rowTitle

    var body: some View {
        PersonName(
            name,
            center: CenterLabel.serverValue(forDisplay: center),
            chips: chips.map(Self.shared),
            font: nameFont,
            onTint: true
        )
    }

    private static func shared(_ chip: Chip) -> PersonName.Chip {
        switch chip {
        case .me: return .me
        case .myTeam: return .accent(RankingsText.myTeamChip)
        case .privateUsage: return .muted(RankingsText.privateChip)
        }
    }
}

/// 빈 목록·불러오는 중·실패. 불러오는 중 · 실패는 인셋 그룹 한 장(공용 `LoadingRow` · `LoadFailureRow`: 경고 한 줄 + 44pt [다시 시도]),
/// 비었으면 〔새 디자인 §10 · C19〕 카드 밖 가운데 빈 화면(기호 + 한 줄 — 옛 카드 속 회색 한 줄).
struct RankingsEmptyCard: View {
    let text: String
    let showsRetry: Bool
    let isLoading: Bool
    let retry: () -> Void

    var body: some View {
        if isLoading || showsRetry {
            InsetGroup {
                Group {
                    if isLoading {
                        LoadingRow(text)
                    } else {
                        LoadFailureRow(text, retry: retry)
                    }
                }
                .padding(MobileTheme.cardPadding)
            }
        } else {
            EmptyStateView(systemImage: "trophy", message: text)
        }
    }
}
#endif
