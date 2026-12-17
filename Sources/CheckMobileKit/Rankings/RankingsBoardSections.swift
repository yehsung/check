#if os(iOS)
import CheckCore
import CheckMobileShared
import SwiftUI

// MARK: - 팀 리그 (시안 B 05)

/// 팀 리그: 한 인셋 그룹 안의 행(6팀이 한 화면). 행 = 순위 원 · 이니셜 원 · [이름 + 센터 배지(+ '우리 팀') … 평균] ·
/// 부제 "5명 · ● 3명 근무 중 · 목표 40시간" · 얇은 막대 + 퍼센트. 게이지 그라디언트는 '우리 팀' 막대에만.
struct RankingsLeagueSection: View {
    let store: RankingsStore
    private let metrics = RankingsScaledMetrics()

    var body: some View {
        // 머리글·보조 줄·행이 **같은 '지금'** 을 본다(맥이 겪은 "머리글과 행이 다른 말" 결함을 재현하지 않는다).
        let now = store.leagueNow
        let page = store.leagueDisplayPage
        let entries = page.entries
        let state = store.leagueState
        let isPast = store.isLeaguePastWeek
        VStack(alignment: .leading, spacing: 0) {
            // 〔R03 · 시안 §1-3〕 판 위 기간 줄 '이번 주 · 1인당 평균'(예전 제목 '팀별 이번 주' + 보조 글 '1인당 평균'을 한 줄로).
            // 오른쪽 자리는 **조작기**(토큰 판과 같은 자리·같은 부품).
            RankingsPeriodLine(text: store.leaguePeriod) {
                if store.showsLeagueWeekNavigation {
                    RankingsPeriodStepper(
                        unit: .week,
                        periodName: store.leagueWeekName,
                        canStepBack: store.canStepLeagueWeekBack,
                        canStepForward: store.canStepLeagueWeekForward,
                        previous: { store.stepLeagueWeek(by: -1) },
                        next: { store.stepLeagueWeek(by: 1) }
                    )
                }
            }
            if entries.isEmpty {
                RankingsEmptyCard(
                    text: RankingsText.leagueEmpty(
                        hasLoaded: state.hasLoaded,
                        isLoading: state.isLoading,
                        hasFailed: state.hasFailed,
                        unfilteredCount: page.unfilteredCount,
                        isPastWeek: isPast
                    ),
                    showsRetry: state.hasFailed && !state.isLoading && store.league.isEmpty,
                    isLoading: state.isLoading && !state.hasLoaded,
                    retry: { Task { await store.loadLeague() } }
                )
            } else {
                if state.hasFailed {
                    InlineNotice(text: RankingsText.leagueFailedText(isPastWeek: isPast), kind: .warning)
                        .padding(.bottom, 8)
                }
                InsetGroup {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        RankingsLeagueRow(
                            rank: index + 1,
                            entry: entry,
                            isMyTeam: entry.id == store.myTeamID,
                            isLast: index == entries.count - 1,
                            now: now,
                            metrics: metrics
                        )
                    }
                }
            }
            // 지난 주를 볼 때만 목록 **아래** 한 줄(인원 기준 · 우리 팀이 없던 주 — 안드로이드 `PhoneLeagueSection` 과 같은 자리).
            // 목록 위에 두면 ‹ 를 누를 때마다 목록이 위아래로 튄다. 이번 주의 긴 설명은 없다(§1-3). `.isHeader` 는 주지 않는다.
            if let note = RankingsText.leagueWeekNote(isPastWeek: isPast, myTeamMissing: page.myTeamMissing) {
                Text(note)
                    .font(MobileTheme.rowSubtitle)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                    .padding(.top, 10)
            }
        }
    }
}

struct RankingsLeagueRow: View {
    let rank: Int
    let entry: TeamLeaderboardEntry
    let isMyTeam: Bool
    let isLast: Bool
    /// 섹션이 재는 '지금' 한 벌(행마다 Date() 를 새로 뜨면 머리글과 갈릴 수 있다).
    let now: Date
    let metrics: RankingsScaledMetrics
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        RankingsGroupRow(isMine: isMyTeam, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: RankRowMetrics.face), verticalPadding: (12, 13)) {
            RankingsAdaptiveRow(rank: rank, alignment: .top, badgeTopOffset: metrics.badgeTopOffset(faceBase: RankRowMetrics.face)) {
                RankingsFace(name: entry.name, colorSeed: entry.name, url: nil, userID: nil, base: RankRowMetrics.face)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    RankingsTitleLine {
                        RankingsNameLine(name: entry.name, center: entry.center, chips: isMyTeam ? [.myTeam] : [])
                    } value: {
                        Text(RankingsText.leagueValue(entry))
                            .font(MobileTheme.type17Num)
                            .monospacedDigit()
                            .foregroundStyle(MobileTheme.label)
                    }
                    subtitle
                        .padding(.top, 2)
                    HStack(spacing: 10) {
                        ProgressBar(entry.goal.progress, style: barStyle, thin: true)
                        Text(RankingsText.leaguePercentText(entry))
                            .font(MobileTheme.number(.footnote, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(MobileTheme.label2)
                            .frame(minWidth: 34, alignment: .trailing)
                            .fixedSize()
                    }
                    .padding(.top, 8)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RankingsText.leagueRowAccessibility(rank: rank, entry: entry, isMyTeam: isMyTeam, now: now)))
    }

    /// "5명 · ● 3명 근무 중 · 목표 40시간" — 점은 근무 중인 사람이 있을 때만(초록 = 근무 중). 한 줄에 안 들어가면 조각 사이에서 끊어
    /// "5명 · ● 3명 근무 중" / "목표 40시간" 두 줄(큰 글자 실측: 그대로 줄바꿈하면 '… · 목표' / '40시간' 으로 조각 안에서 끊겼다 — 비평 "구분점이 줄 끝에 매달림").
    private var subtitle: some View {
        ViewThatFits(in: .horizontal) {
            styled(Text("\(headText) · \(RankingsText.leagueGoal(entry))"))
                .lineLimit(1)
            VStack(alignment: .leading, spacing: 1) {
                styled(headText).fixedSize(horizontal: false, vertical: true)
                styled(Text(RankingsText.leagueGoal(entry))).fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(MobileTheme.label2)
    }

    /// 이번 주 "5명 · ● 3명 근무 중"(점은 근무 중인 사람이 있을 때만) · 과거 주 "5명 중 4명 참여"(한 조각).
    /// 과거 주엔 초록 점이 없다 — workingCount 는 '지금 근무 중'이라 과거 주엔 뜻이 없다.
    /// **0 인지 따지지 않고 주 판정으로 끊는다**(값이 새어 들어와도 점이 되살아나지 않게). 과거 판정은 **행이 스스로** 한다.
    private var headText: Text {
        if entry.isPastWeek(now: now) { return Text(RankingsText.leagueParticipation(entry)) }
        let members = RankingsText.leagueMembers(entry)
        let working = RankingsText.leagueWorking(entry)
        guard entry.workingCount > 0 else { return Text("\(members) · \(working)") }
        let dot = Text(Image(systemName: "circle.fill"))
            .font(.system(size: 6))
            .foregroundStyle(MobileTheme.workingDot)
            .baselineOffset(1.5)
        return Text("\(members) · \(dot) \(working)")
    }

    private func styled(_ text: Text) -> some View {
        text
            .font(MobileTheme.rowSubtitle)
            .monospacedDigit()
    }

    /// 〔새 디자인 SCREENS §4 근무 리그〕 내 것 · 달성 = `accent` · 남 = `label3` — 그라데이션 · 초록 없음(막대 뜻이 판마다 반대이던 것).
    /// 판정(`leagueBarKind` — 달성 · 우리 팀 · 남)은 그대로 쓰고 색만 고른다.
    private var barStyle: ProgressBar.Style {
        switch RankingsText.leagueBarKind(entry, isMyTeam: isMyTeam) {
        case .done: return .accent
        case .gauge: return .accent
        case .accent: return .muted
        }
    }
}

/// 이름 줄 + 오른쪽 끝 큰 숫자(기준선 맞춤). 접근성 글자 크기에서는 숫자를 이름 아래 줄로.
struct RankingsTitleLine<Name: View, Value: View>: View {
    @ViewBuilder let name: Name
    @ViewBuilder let value: Value
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                name
                value.fixedSize(horizontal: false, vertical: true)
            }
        } else {
            // 사이 간격은 Spacer 하나로만(8) — HStack 간격까지 더하면 '아잉 데모팀 [서울] [우리 팀] 22시간 07분'이 2pt 모자라 칩이 아래 줄로 떨어졌다.
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                name
                Spacer(minLength: 8)
                value.fixedSize()
            }
        }
    }
}

// MARK: - AI 토큰

/// AI 토큰: 판 위 기간 줄 = "9월 · 이번 달" + 달 넘기기 알약(목록 첫 행과 섞이지 않게 카드가 아닌 기간 줄로). 행 = 이름 줄 … 총합(억/만) ·
/// 도구 줄(Claude·Codex) … 오늘 +N. 〔R03 · 시안 §1-7〕 막대 없음.
struct RankingsTokenSection: View {
    let store: RankingsStore
    private let metrics = RankingsScaledMetrics()

    var body: some View {
        let state = store.tokenState
        let entries = store.tokenBoard
        let isCurrent = store.isCurrentTokenMonth
        VStack(alignment: .leading, spacing: 0) {
            RankingsPeriodLine(text: store.tokenPeriod) {
                RankingsMonthStepper(
                    canStepForward: !isCurrent,
                    previous: { store.stepTokenMonth(by: -1) },
                    next: { store.stepTokenMonth(by: 1) }
                )
            }
            if entries.isEmpty {
                RankingsEmptyCard(
                    text: RankingsText.tokenEmpty(hasLoaded: state.hasLoaded, isLoading: state.isLoading, hasFailed: state.hasFailed, isCurrentMonth: isCurrent),
                    showsRetry: state.hasFailed && !state.isLoading && !state.hasLoaded,
                    isLoading: state.isLoading && !state.hasLoaded,
                    retry: { Task { await store.loadTokens() } }
                )
            } else {
                if state.hasFailed {
                    InlineNotice(text: RankingsText.tokenFailed, kind: .warning)
                        .padding(.bottom, 8)
                }
                let todayKey = store.todayKey
                InsetGroup {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        let isMe = store.myUserID != nil && entry.userID == store.myUserID
                        RankingsTokenRow(
                            rank: index + 1,
                            entry: entry,
                            isMe: isMe,
                            showsPrivateChip: isMe && store.myTokenUsagePublic == false,
                            todayKey: isCurrent ? todayKey : nil,
                            isLast: index == entries.count - 1,
                            metrics: metrics
                        )
                    }
                }
            }
        }
    }
}

/// 기간 넘기기 알약(‹ ›). 보이는 높이 30 · 누름 영역 44. 달과 주가 **라벨과 하한만** 다르다 —
/// 기호는 `chevron.left/right` 그대로다(맥이 삼각형을 쓴 이유는 뒤로 버튼과 붙어서인데 폰 머리엔 뒤로가 없다).
/// 햅틱은 넣지 않는다(공용 부품이라 토큰 판 손맛까지 같이 바뀐다 — 이번 범위 밖).
struct RankingsPeriodStepper: View {
    enum Unit { case month, week }

    let unit: Unit
    /// 지금 보고 있는 칸 이름("9월" · "9월 14일 주"). 주면 값이 바뀔 때 보이스오버가 알아챈다. nil 이면 예전 그대로.
    var periodName: String? = nil
    /// 달은 과거 하한이 없어 늘 true, 주는 6주 전에서 false.
    var canStepBack: Bool = true
    let canStepForward: Bool
    let previous: () -> Void
    let next: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            arrow("chevron.left", label: backLabel, enabled: canStepBack, disabledValue: backBlocked, action: previous)
            Rectangle()
                .fill(MobileTheme.separator)
                .frame(width: 1, height: 16)
                .accessibilityHidden(true)
            arrow("chevron.right", label: forwardLabel, enabled: canStepForward, disabledValue: forwardBlocked, action: next)
        }
        .background(Capsule().fill(MobileTheme.fill))
        .fixedSize()
        // 제목 글자가 바뀌어도 포커스 밖이면 보이스오버는 다시 읽지 않는다. **값 변화로** 걸어 둔다 —
        // 누른 경우뿐 아니라 월요일 0시 스냅·옛 서버 되돌림처럼 조용히 바뀌는 경우가 오히려 알려야 할 쪽이다.
        .onChange(of: periodName) { _, new in
            if let new { AccessibilityNotification.Announcement(new).post() }
        }
    }

    private var backLabel: String { unit == .week ? RankingsText.previousWeek : RankingsText.previousMonth }
    private var forwardLabel: String { unit == .week ? RankingsText.nextWeek : RankingsText.nextMonth }
    /// 달은 과거 하한이 없어 ◂ 가 막히는 일이 없다 → 읽어 줄 사유도 없다.
    private var backBlocked: String { unit == .week ? RankingsText.noEarlierWeek : "" }
    private var forwardBlocked: String { unit == .week ? RankingsText.noLaterWeek : RankingsText.noLaterMonth }

    private func arrow(_ symbol: String, label: String, enabled: Bool, disabledValue: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                // 명시 색이 비활성 흐림을 덮으므로 색으로도 꺼 보이게 한다(3단 기호 색).
                .foregroundStyle(enabled ? MobileTheme.label : MobileTheme.label3)
                .frame(minWidth: 44, minHeight: 30)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
                .padding(.vertical, -7)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
        // 비활성 화살표는 **막힌 이유**를 값으로 말한다(흐린 기호만으로는 6주 상한을 알 길이 없다).
        .accessibilityValue(Text(enabled ? "" : disabledValue))
    }
}

/// 달 넘기기 — 위 부품의 달 설정 한 벌(과거 하한 없음). **호출부를 한 글자도 바꾸지 않으려고 이름을 남긴다.**
struct RankingsMonthStepper: View {
    let canStepForward: Bool
    let previous: () -> Void
    let next: () -> Void

    var body: some View {
        RankingsPeriodStepper(unit: .month, canStepForward: canStepForward, previous: previous, next: next)
    }
}

struct RankingsTokenRow: View {
    let rank: Int
    let entry: TokenBoardEntry
    let isMe: Bool
    let showsPrivateChip: Bool
    /// nil 이면 "오늘 +N" 을 그리지 않는다(지난 달).
    let todayKey: String?
    let isLast: Bool
    let metrics: RankingsScaledMetrics
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // 〔R03 · 시안 §1-7〕 줄 64 · 막대 없음 — 두 줄(이름 줄 … 값 / 도구 줄 … 오늘 +N)을 얼굴 가운데 높이에 맞춘다.
        RankingsGroupRow(isMine: isMe, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: RankRowMetrics.face), minHeight: Self.minHeight) {
            RankingsAdaptiveRow(rank: rank, alignment: .center) {
                RankingsFace(name: entry.name, colorSeed: entry.name, url: entry.avatarURL, userID: entry.userID, base: RankRowMetrics.face)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    RankingsTitleLine {
                        RankingsNameLine(name: entry.name, center: entry.center, chips: chips)
                    } value: {
                        // 억/만 한 체계(도구 줄과 같은 말). 정확한 값은 보이스오버가 읽는다.
                        Text(RankingsText.tokenTotalCompact(entry))
                            .font(MobileTheme.type17Num)
                            .monospacedDigit()
                            .foregroundStyle(MobileTheme.label)
                    }
                    if entry.toolUsageLabel != nil || todayKey != nil {
                        detailLine
                            .padding(.top, 2)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RankingsText.tokenRowAccessibility(rank: rank, entry: entry, isMe: isMe, isPrivate: showsPrivateChip, todayKey: todayKey)))
    }

    @ViewBuilder
    private var detailLine: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                if let label = entry.toolUsageLabel { wrappedToolText(label) }
                if let todayKey { todayText(todayKey).fixedSize(horizontal: false, vertical: true) }
            }
        } else {
            // 한 줄에 다 들어가면 도구 줄 … 오늘 +N, 안 들어가면 오늘 +N 을 아래 줄로(큰 글자 실측: 한 줄 고정은 'Claude 44.3억 ·…' 로 잘렸다).
            ViewThatFits(in: .horizontal) {
                // 사이 간격은 Spacer 하나로만(8) — HStack 간격(8×2)까지 더하면 'Claude 5.9억 · Codex 1,358만 … 오늘 +346만'이 몇 pt 모자라 두 줄이 됐다(실측).
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    if let label = entry.toolUsageLabel { toolText(label).lineLimit(1) }
                    Spacer(minLength: 8)
                    if let todayKey { todayText(todayKey).fixedSize() }
                }
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let label = entry.toolUsageLabel { wrappedToolText(label) }
                        if let todayKey { todayText(todayKey).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// 도구 줄이 한 줄에 안 들어가면 도구마다 한 줄("Claude 5.9억" / "Codex 1,358만") — 그냥 줄바꿈하면 'Codex' / '1,358만' 처럼
    /// 조각 안에서 끊겼다(큰 글자 실측). 조각 구분은 `toolUsageLabel` 의 " · ".
    private func wrappedToolText(_ label: String) -> some View {
        ViewThatFits(in: .horizontal) {
            toolText(label).lineLimit(1)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(label.components(separatedBy: " · ").enumerated()), id: \.offset) { _, part in
                    toolText(part).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func toolText(_ label: String) -> some View {
        Text(label)
            .font(MobileTheme.rowSubtitle)
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label2)
    }

    /// '오늘 +1.8억' 12 — 늘었으면 `accent` 600, '오늘 +0' 이면 `label3`(글자용 `label3Text`) 500(〔R03 · 시안 §1-7〕).
    private func todayText(_ todayKey: String) -> some View {
        let grew = entry.todayDelta(currentDate: todayKey) > 0
        return Text(RankingsText.tokenTodayCompact(entry, todayKey: todayKey))
            .font(grew ? MobileTheme.type12 : MobileTheme.type12Regular)
            .monospacedDigit()
            .foregroundStyle(grew ? MobileTheme.accent : MobileTheme.label3Text)
    }

    /// 꼬리표 차례 = 지역(이름 줄이 늘 먼저 그린다) · '비공개' · '나'(〔R03 ⑦〕 안드로이드 `PhoneTokenRow` 와 같은 차례).
    private var chips: [RankingsNameLine.Chip] {
        var result: [RankingsNameLine.Chip] = []
        if showsPrivateChip { result.append(.privateUsage) }
        if isMe { result.append(.me) }
        return result
    }

    /// 줄 높이(시안 §1-7 `RankRow 64`).
    static let minHeight: CGFloat = 64
}

// MARK: - 미니게임 (시안 B 06)

/// 미니게임(〔1.0.25 출시 전 R04 · 12-11 시안 §1-8〕): 게임 그림 칩 줄(옆으로 넘김 · 화면 끝까지) · 그 아래 작은 [오늘 | 역대] 전환.
/// 옛 '오늘 순위' 머리 + '타이밍 바 ▾' 메뉴 알약과 머리 아래 '오늘 · 자정에 마감해요' 줄은 없앴다(안드로이드와 같은 구성).
///
/// [오늘] = 어제 1등 한 줄(얼굴 + 작은 왕관 원 · 점수 · 보라 '20 받음' 칩) · 오늘 순위 그룹(줄 56 · '968' + 작은 '점') · 상금 한 줄.
/// [역대] = 역대 순위 그룹(같은 행 + 작은 날짜) · 규칙 + 날짜 두 줄. 어제 1등·상금·정족수는 오늘 판의 것이라 없다.
struct RankingsMiniGameSection: View {
    let store: RankingsStore
    private let metrics = RankingsScaledMetrics()

    var body: some View {
        let scope = store.miniGameScope
        VStack(alignment: .leading, spacing: 0) {
            RankingsGameChips(selected: store.miniGameKind) { store.select(miniGame: $0) }
                .padding(.top, 14)
            GamesBoardScopePicker(selected: scope) { store.select(miniGameScope: $0) }
                .padding(.top, 12)
                .padding(.bottom, 12)

            switch scope {
            case .today: today
            case .allTime: allTime
            }
        }
    }

    @ViewBuilder
    private var today: some View {
        let state = store.miniGameState
        let entries = store.miniGameBoard
        if let winner = store.miniGameWinner {
            RankingsChampionRow(winner: winner, kind: store.miniGameKind)
                .padding(.bottom, 10)
        }

        if entries.isEmpty {
            RankingsEmptyCard(
                text: RankingsText.miniGameEmptyText(hasLoaded: state.hasLoaded, hasFailed: state.hasFailed),
                showsRetry: state.hasFailed && !state.hasLoaded && !state.isLoading,
                isLoading: state.isLoading && !state.hasLoaded,
                retry: { Task { await store.loadMiniGame() } }
            )
        } else {
            InsetGroup {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    let isMe = store.myUserID != nil && entry.userID == store.myUserID
                    RankingsMiniGameRow(
                        rank: index + 1,
                        entry: entry,
                        kind: store.miniGameKind,
                        isMe: isMe,
                        isLast: index == entries.count - 1,
                        metrics: metrics
                    )
                }
            }
        }

        // 상금 없는 게임(아잉 탱크 — 설계서 §8.4)은 '자정에 1·2·3등 루비' 줄과 정족수 줄을 숨긴다(거짓 안내 방지).
        if GamesMiniGameText.showsPrize(store.miniGameKind) {
            prizeFooter(players: store.knowsMiniGamePlayerCount ? store.miniGamePlayers : nil)
        }
    }

    /// 문구와 [다시 시도] 여부는 스토어 판정 하나에서 온다(이 뷰는 macOS 스위트가 못 잰다). 실패해도 그린 줄이 있으면 줄을 그대로 둔다.
    @ViewBuilder
    private var allTime: some View {
        let state = store.miniGameAllTimeState
        let entries = store.miniGameAllTime
        if entries.isEmpty {
            RankingsEmptyCard(
                text: store.miniGameAllTimeEmptyText,
                showsRetry: store.miniGameAllTimeShowsRetry && !state.isLoading,
                isLoading: state.isLoading && !state.hasLoaded,
                retry: { Task { await store.loadMiniGameAllTime() } }
            )
        } else {
            InsetGroup {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    let isMe = store.myUserID != nil && entry.userID == store.myUserID
                    RankingsMiniGameRow(
                        rank: index + 1,
                        entry: entry.rankRowEntry,
                        kind: store.miniGameKind,
                        isMe: isMe,
                        isLast: index == entries.count - 1,
                        metrics: metrics,
                        dateCaption: entry.dayCaption
                    )
                }
            }
        }
        allTimeFooter
    }

    /// [역대] 바닥 두 줄 — [게임] 탭과 같은 글자.
    private var allTimeFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(GamesMiniGameText.allTimeRuleCaption)
            Text(GamesMiniGameText.allTimeDayCaption)
        }
        .font(MobileTheme.rowSubtitle)
        .foregroundStyle(MobileTheme.label2)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
        .padding(.top, 8)
    }

    /// 상금 한 줄(위 12). 참여 인원은 사람 수를 알 때만(`players` nil = 모른다 — 불러오지 못한 순위를 "아무도 안 했어요"로 말하지 않는다).
    private func prizeFooter(players: Int?) -> some View {
        RankingsPrizeLine(players: players)
            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
            .padding(.top, 12)
    }
}

/// 상금 **한 줄**(〔1.0.25 출시 전 R04 · 시안 §1-8 · gen.py `prize`〕): 트로피 15 `accent` + '자정에 1·2·3등 [루비] **20·10·5** · 6명 참여'
/// 13/500 `label2`(금액 600 `label`). 큰 글자에서 한 줄에 안 들어가면 루비 그림 없는 글로 줄바꿈한다. 보이스오버는 줄여 쓰지 않고
/// 상금 문장 + 정족수 문장('오늘 6명 참여 · 지급 조건 충족')을 읽는다 — 화면에서 빠진 지급 조건을 귀로는 그대로 듣는다.
struct RankingsPrizeLine: View {
    /// 오늘 참여 인원(nil = 모른다 — 꼬리를 뺀다).
    let players: Int?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) {
                trophy
                Text(RankingsText.prizeShortLead)
                RubyIcon(size: 14)
                (Text(RankingsText.prizeAmounts).fontWeight(.semibold).foregroundStyle(MobileTheme.label)
                    + Text(players.map { " · \(RankingsText.prizePlayers($0))" } ?? ""))
                    .monospacedDigit()
            }
            .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                trophy
                Text(RankingsText.prizeShortLine(players: players))
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(MobileTheme.type13)
        .foregroundStyle(MobileTheme.label2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RankingsText.prizeSpoken(players: players)))
    }

    private var trophy: some View {
        Image(systemName: "trophy.fill")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(MobileTheme.accent)
            .frame(width: 15, height: 15)
            .accessibilityHidden(true)
    }
}

/// 게임 고르기 = 게임 그림 칩 줄(〔1.0.25 출시 전 R04 · 시안 §1-8 · 안드로이드 `PhoneGameChips`〕): 옆으로 넘김 · 좌우 화면 끝까지(안쪽 16) ·
/// 칩 48 알약 · 게임 그림 40 원(게임 고르기 칸 그림 `GamesHubTileArt` 한 벌) · 이름 14/500 `label2`. 고른 칩 = 테 2 `accent` +
/// `accentTint` 바탕 + 이름 `label` 600. 옛 '타이밍 바 ▾' 메뉴 알약을 대신한다(고르기 길 `select(miniGame:)` 은 그대로).
struct RankingsGameChips: View {
    let selected: MiniGameKind
    let select: (MiniGameKind) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    // 〔12-12 내림〕 내린 혼자 게임(언덕 · 탱크 — `GamesTakedown`)은 칩이 없다.
                    ForEach(GamesTakedown.shown(MiniGameKind.phoneCases)) { kind in
                        chip(kind).id(kind)
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
            }
            // 부모의 좌우 16 을 넘어 화면 끝까지 — 줄 안쪽에 같은 16 을 둔다.
            .padding(.horizontal, -MobileTheme.sideMargin)
            // 딥링크로 뒤쪽 게임(언덕 · 탱크)을 열면 고른 칩이 화면 밖에 있다 — 처음 설 때만 보이게 옮긴다.
            .onAppear {
                if selected != GamesTakedown.shown(MiniGameKind.phoneCases).first { proxy.scrollTo(selected, anchor: .center) }
            }
        }
    }

    private func chip(_ kind: MiniGameKind) -> some View {
        let isSelected = kind == selected
        return Button { select(kind) } label: {
            HStack(spacing: 8) {
                thumb(kind)
                Text(kind.title)
                    .scaledFont(size: 14, weight: isSelected ? .semibold : .medium, relativeTo: .subheadline)
                    .foregroundStyle(isSelected ? MobileTheme.label : MobileTheme.label2)
                    .lineLimit(1)
            }
            .padding(.leading, 4)
            .padding(.trailing, 14)
            .frame(minHeight: 48)
            .background(Capsule().fill(isSelected ? MobileTheme.accentTint : MobileTheme.surface))
            .overlay {
                if isSelected { Capsule().strokeBorder(MobileTheme.accent, lineWidth: 2) }
            }
            .aingEdge(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(kind.title))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// 게임 그림 40 원 — 게임 고르기 칸과 같은 그림(받은 그림 → 앱 안 그림 → 바탕색). 칸 표에 없으면 바탕 원.
    @ViewBuilder
    private func thumb(_ kind: MiniGameKind) -> some View {
        if let entry = GamesHubCatalog.entry(kind.rawValue) {
            GamesHubTileArt(entry: entry, side: Self.thumb, radius: Self.thumb / 2)
        } else {
            Circle().fill(MobileTheme.fill).frame(width: Self.thumb, height: Self.thumb).accessibilityHidden(true)
        }
    }

    static let thumb: CGFloat = 40
}

/// 어제 1등 한 줄 — **게임 탭과 같은 공용 부품** `ChampionRow`(통합 때 승격, 비평 4a). 순위 탭은 문구와 점수 꾸밈만 넘긴다.
/// 〔R04 · 시안 §1-8〕 순위 탭은 얼굴 재료(`face:`)를 함께 넘겨 새 꼴(얼굴 + 작은 왕관 원 · 보라 '20 받음' 칩)로 그린다.
struct RankingsChampionRow: View {
    let winner: MiniGameWinner
    /// 점수 단위(언덕만 "m" — `MiniGameKind.scoreText`). 그대로 두면 아잉 탱크가 '1399165점'.
    var kind: MiniGameKind = .timingBar

    var body: some View {
        ChampionRow(
            caption: RankingsText.yesterdayChampion,
            name: winner.name,
            center: CenterLabel.serverValue(forDisplay: winner.center),
            score: kind.scoreText(winner.score),
            awarded: winner.awarded ? RankingsText.rubyPrizes[0] : nil,
            face: ChampionRow.Face(userID: winner.userID, url: winner.avatarURL)
        )
    }
}

struct RankingsMiniGameRow: View {
    let rank: Int
    let entry: MiniGameBoardEntry
    /// 점수 단위(언덕만 "m" — `MiniGameKind.scoreText`).
    let kind: MiniGameKind
    let isMe: Bool
    let isLast: Bool
    let metrics: RankingsScaledMetrics
    /// [역대] 줄의 작은 날짜("9/13" — 그 점수를 처음 낸 날). [오늘] 은 nil.
    var dateCaption: String? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // 〔새 디자인 C16〕 미니게임 줄도 같은 줄(56 · 얼굴 40).
        RankingsGroupRow(isMine: isMe, isLast: isLast, dividerInset: metrics.dividerInset(faceBase: RankRowMetrics.face)) {
            RankingsAdaptiveRow(rank: rank, alignment: .center) {
                RankingsFace(name: entry.name, colorSeed: entry.name, url: entry.avatarURL, userID: entry.userID, base: RankRowMetrics.face)
            } content: {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 4) {
                        RankingsNameLine(name: entry.name, center: entry.center, chips: isMe ? [.me] : [])
                        score
                    }
                } else {
                    HStack(alignment: .center, spacing: 8) {
                        RankingsNameLine(name: entry.name, center: entry.center, chips: isMe ? [.me] : [])
                        Spacer(minLength: 4)
                        score
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(RankingsText.miniGameRowAccessibility(rank: rank, entry: entry, isMe: isMe, kind: kind, dayCaption: dateCaption)))
    }

    /// 점수(+ [역대] 날짜). 날짜는 점수 앞에 한 단 흐리게 — [게임] 탭 `GamesRankRow` 와 같은 자리·같은 무게다.
    /// 둘을 한 묶음으로 두면 큰 글자에서 이름 줄과 점수가 접혀도 날짜가 이름의 일부처럼 읽히지 않는다.
    /// 〔R04 · 시안 §1-8〕 값은 '968' 17/500 + 작은 '점' 13/500 `label2`(`RankScoreValue`).
    private var score: some View {
        HStack(spacing: 6) {
            if let dateCaption {
                Text(dateCaption)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label3Text)
            }
            RankScoreValue(kind.scoreText(entry.bestScore))
        }
        .fixedSize()
    }
}
#endif
