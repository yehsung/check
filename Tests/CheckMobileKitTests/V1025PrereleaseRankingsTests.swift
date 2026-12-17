import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 아이폰 1.0.25 출시 전 고침 R03(근무 · AI 토큰 판) · R04(미니게임 판) — 대표 결재 #d_irXMqHK87bK1 · prerelease-1212-fixes.md R03 · R04 ·
/// 12-11 시안 stage3-4 §1-1~§1-8.
/// 안드로이드 판 14(e51d9b5db)가 이미 따르는 시안 모양으로 맞춘다. 글은 값으로, 아이폰 뷰는 맥 시험이 못 보니 소스 글자로 잰다.
@Suite("1.0.25 출시 전 R03 · R04 — 순위 탭 근무 · AI 토큰 · 미니게임 판")
@MainActor
struct V1025PrereleaseRankingsTests {
    private static let rankings = "Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift"
    private static let tab = "Sources/CheckMobileKit/Rankings/RankingsTab.swift"
    private static let groupViews = "Sources/CheckMobileKit/Groups/GroupRankingViews.swift"

    @Test("기간 줄 글: '이번 주 · 1인당 평균' · '이번 주 · 6명' · '9월 · 이번 달' — 지난 주 · 지난 달 · 지난 해도 말이 된다")
    func periodTexts() {
        let now = RankMeFixture.now
        #expect(RankingsText.leaguePeriod(week: TeamLeagueWeekNavigator.currentKey(now), now: now) == "이번 주 · 1인당 평균")
        #expect(GroupsText.leaguePeriod(GroupsRules.weekName(weeksAgo: 0)) == "이번 주 · 1인당 평균")
        #expect(GroupsText.leaguePeriod(GroupsRules.weekName(weeksAgo: 1)) == "지난주 · 1인당 평균")
        #expect(GroupsText.personPeriod(GroupsRules.weekName(weeksAgo: 0), members: 6) == "이번 주 · 6명")
        #expect(GroupsText.personPeriod(GroupsRules.weekName(weeksAgo: 3), members: 6) == "3주 전 · 6명")
        #expect(GroupsText.personPeriod("이번 주", members: nil) == "이번 주", "인원을 모르면 주 이름만(0명이라 지어내지 않는다)")
        #expect(GroupsText.personPeriod("이번 주", members: 0) == "이번 주")
        #expect(RankingsText.tokenPeriod(month: TokenUsageMonthKey.current(now), now: now, isCurrent: true) == "9월 · 이번 달")
        #expect(RankingsText.tokenPeriod(month: "2026-08", now: now, isCurrent: false) == "8월")
        #expect(RankingsText.tokenPeriod(month: "2025-12", now: now, isCurrent: false) == "2025년 12월")
    }

    @Test("사람 줄 상태: '● 근무 중 · 1시간 20분째'(working · 점) · '● 연결 끊김'(대기색 · 점) · '쉬는 중'(점 없음) — 그룹 화면과 같은 규칙")
    func personStatus() {
        let working = GroupsRules.homeStatus(.working(seconds: 80 * 60))
        #expect(working?.text == "근무 중 · 1시간 20분째" && working?.kind == .working)
        #expect(GroupsRules.homePresence(working?.kind) == .working)
        let stale = GroupsRules.homeStatus(.disconnected)
        #expect(stale?.text == "연결 끊김" && stale?.kind == .stale)
        #expect(GroupsRules.homePresence(stale?.kind) == .pending)
        #expect(GroupsRules.homeStatus(.resting)?.text == "쉬는 중" && GroupsRules.homePresence(.resting) == nil)
        #expect(GroupsRules.homePresence(GroupsRules.homeStatus(.focus)?.kind) == nil)
        #expect(GroupsRules.homeStatus(nil) == nil && GroupsRules.homePresence(nil) == nil)
    }

    @Test("화면: 범위 칩은 글 + ▾ 만 · 기간 줄 13/500 · 그룹 리그 긴 안내 · 사람별 꼬리 글 · 역할 꼬리표 없음 · 얼굴 근무 점")
    func groupViewsContract() throws {
        let group = try IntegrationContractTests.code(Self.groupViews)
        let menu = try GamesChessSpectateTests.block(of: "struct GroupRankingScopeMenu: View", in: group)
        // 메뉴 안 줄 단추에도 `} label: {` 가 있다 — 칩 알약은 맨 마지막 것.
        let label = try #require(menu.range(of: "} label: {", options: .backwards))
        let chip = menu[label.upperBound...]
        #expect(!chip.contains("GroupBadgeIcon(") && !chip.contains("\"globe\""), "범위 칩에 그룹 표지 · 지구 기호가 남았다(§1-1 글 + ▾ 만)")
        #expect(chip.contains("Text(title)") && chip.contains("\"chevron.down\""))

        let league = try GamesChessSpectateTests.block(of: "struct GroupLeagueSection: View", in: group)
        #expect(league.contains("RankingsPeriodLine(text: GroupsText.leaguePeriod(GroupsRules.weekName(weeksAgo: weeksAgo)))"))
        #expect(!group.contains("GroupInfoNote") && !group.contains("leagueNote"), "그룹 리그 위 긴 안내 줄이 남았다(§1-3)")

        let people = try GamesChessSpectateTests.block(of: "struct GroupPersonRankingSection: View", in: group)
        #expect(people.contains("GroupsText.personPeriod(GroupsRules.weekName(weeksAgo: weeksAgo), members: members)"))
        #expect(!group.contains("personFooter") && !group.contains("근무를 보이게 한 사람만"), "사람별 판 아래 꼬리 글이 남았다")

        let row = try GamesChessSpectateTests.block(of: "struct GroupPersonRankRow: View", in: group)
        #expect(!row.contains("roleBadge") && !row.contains("roleChips"), "그룹장 · 부그룹장 꼬리표가 남았다('나'만)")
        #expect(row.contains("PersonName(row.name, isMe: row.isMe, onTint: true)"))
        #expect(row.contains("status: GroupsRules.homePresence(status?.kind)"), "얼굴에 근무 점이 없다")
        #expect(row.contains("case .stale: AingRankStatus(status.text, color: MobileTheme.pending, dot: true)"))
        #expect(row.contains("case .resting: AingRankStatus(status.text, color: MobileTheme.label2)"))

        let tab = try IntegrationContractTests.code(Self.tab)
        let line = try GamesChessSpectateTests.block(of: "struct RankingsPeriodLine<Trailing: View>: View", in: tab)
        #expect(line.contains(".font(MobileTheme.type13)") && line.contains(".foregroundStyle(MobileTheme.label2)"))
        #expect(line.contains(".padding(.top, 18)") && line.contains(".padding(.bottom, 8)") && line.contains(".frame(minHeight: 30)"))
    }

    @Test("화면: 토큰 줄 막대 없음 · 줄 64 · '오늘 +x' 12(늘면 accent 600 · 아니면 label3) · 꼬리표 차례 지역 · 비공개 · 나")
    func tokenRowContract() throws {
        let code = try IntegrationContractTests.code(Self.rankings)
        let section = try GamesChessSpectateTests.block(of: "struct RankingsTokenSection: View", in: code)
        #expect(section.contains("RankingsPeriodLine(text: store.tokenPeriod)"))
        let row = try GamesChessSpectateTests.block(of: "struct RankingsTokenRow: View", in: code)
        #expect(!row.contains("ProgressBar(") && !row.contains("barFraction"), "토큰 줄에 막대가 남았다(§1-7)")
        #expect(row.contains("static let minHeight: CGFloat = 64"))
        #expect(row.contains(".font(grew ? MobileTheme.type12 : MobileTheme.type12Regular)"))
        #expect(row.contains(".foregroundStyle(grew ? MobileTheme.accent : MobileTheme.label3Text)"))
        let privateChip = try #require(row.range(of: "result.append(.privateUsage)"))
        let meChip = try #require(row.range(of: "result.append(.me)"))
        #expect(privateChip.lowerBound < meChip.lowerBound, "꼬리표 차례가 지역 · 비공개 · 나가 아니다")
    }

    // MARK: R04 미니게임

    @Test("상금 한 줄 글: '자정에 1·2·3등 [루비] 20·10·5 · 6명 참여' — 인원을 모르면 꼬리 없음 · 보이스오버는 상금 + 정족수 문장")
    func prizeLineTexts() {
        #expect(RankingsText.prizeShortLead == "자정에 1·2·3등")
        #expect(RankingsText.prizeAmounts == "20·10·5")
        #expect(RankingsText.prizePlayers(6) == "6명 참여")
        #expect(RankingsText.prizeShortLine(players: 6) == "자정에 1·2·3등 루비 20·10·5 · 6명 참여")
        #expect(RankingsText.prizeShortLine(players: nil) == "자정에 1·2·3등 루비 20·10·5")
        #expect(RankingsText.prizeSpoken(players: 6) == "자정에 1·2·3등에게 루비 20·10·5, 오늘 6명 참여 · 지급 조건 충족")
        #expect(RankingsText.prizeSpoken(players: 3) == "자정에 1·2·3등에게 루비 20·10·5, 오늘 3명 참여 · 5명부터 지급")
        #expect(RankingsText.prizeSpoken(players: nil) == RankingsText.prizeCaption)
    }

    @Test("점수 값은 숫자와 작은 단위로 갈린다: '968점' → 968 + 점 · 언덕 '1,985 m' → 1,985 + ' m' · 단위 없음은 그대로")
    func scoreParts() {
        let points = RankScoreParts.split(RankingsText.score(968, kind: .timingBar))
        #expect(points.number == "968" && points.unit == "점")
        let meters = RankScoreParts.split(RankingsText.score(1985, kind: .hill))
        #expect(meters.number == "1,985" && meters.unit == " m")
        #expect(RankScoreParts.split("972").number == "972" && RankScoreParts.split("972").unit.isEmpty)
        #expect(RankScoreParts.split("—").number == "—" && RankScoreParts.split("—").unit.isEmpty)
        // 탱크 글('13번째 판 · 1:23.4')은 끝이 숫자라 통째로 숫자 칸 — 중간 '번째 판'을 단위로 떼지 않는다.
        let tank = RankScoreParts.split("13번째 판 · 1:23.4")
        #expect(tank.number == "13번째 판 · 1:23.4" && tank.unit.isEmpty)
    }

    @Test("화면: 게임 그림 칩 줄(48 · 그림 40 원 · 14/500 · 고름 = 테 2 accent + tint + label 600) · 옛 메뉴 · 머리 · 마감 줄 없음")
    func gameChipsContract() throws {
        let code = try IntegrationContractTests.code(Self.rankings)
        let section = try GamesChessSpectateTests.block(of: "struct RankingsMiniGameSection: View", in: code)
        #expect(section.contains("RankingsGameChips(selected: store.miniGameKind) { store.select(miniGame: $0) }"))
        #expect(!code.contains("RankingsGameMenu") && !code.contains("Menu {"), "옛 '타이밍 바 ▾' 메뉴가 남았다")
        #expect(!code.contains("RankingsSectionHeader("), "옛 '오늘 순위' 머리가 남았다")
        let chips = try GamesChessSpectateTests.block(of: "struct RankingsGameChips: View", in: code)
        #expect(chips.contains("ScrollView(.horizontal, showsIndicators: false)") && chips.contains("ForEach(GamesTakedown.shown(MiniGameKind.phoneCases))"))
        #expect(chips.contains(".padding(.horizontal, -MobileTheme.sideMargin)"), "칩 줄이 화면 끝까지 넘어가지 않는다")
        #expect(chips.contains(".frame(minHeight: 48)") && chips.contains("static let thumb: CGFloat = 40"))
        #expect(chips.contains("GamesHubTileArt(entry: entry, side: Self.thumb, radius: Self.thumb / 2)"), "게임 고르기 칸 그림을 다시 쓰지 않는다")
        #expect(chips.contains(".scaledFont(size: 14, weight: isSelected ? .semibold : .medium, relativeTo: .subheadline)"))
        #expect(chips.contains(".foregroundStyle(isSelected ? MobileTheme.label : MobileTheme.label2)"))
        #expect(chips.contains("Capsule().fill(isSelected ? MobileTheme.accentTint : MobileTheme.surface)"))
        #expect(chips.contains("Capsule().strokeBorder(MobileTheme.accent, lineWidth: 2)"))
        #expect(chips.contains(".accessibilityAddTraits(isSelected ? [.isSelected] : [])"))
        // '오늘 · 자정에 마감해요' 줄은 탭 어디에도 없다.
        let tab = try IntegrationContractTests.code(Self.tab)
        #expect(!tab.contains("boardSubtitle") && !tab.contains("자정에 마감"))
    }

    @Test("화면: 어제 1등 = 얼굴 40 + 작은 왕관 원 22(accentFill) · '어제 1등' 12/500 · 이름 15/600 · 점수 + '[루비] 20 받음' tint/accent 칩 — 노란 왕관 · 초록 없음")
    func championContract() throws {
        let code = try IntegrationContractTests.code(Self.rankings)
        let champion = try GamesChessSpectateTests.block(of: "struct RankingsChampionRow: View", in: code)
        #expect(champion.contains("face: ChampionRow.Face(userID: winner.userID, url: winner.avatarURL)"))
        let parts = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/RankBoardParts.swift")
        let row = try GamesChessSpectateTests.block(of: "package struct ChampionRow: View", in: parts)
        let faceStyle = try GamesChessSpectateTests.block(of: "private func faceStyle(_ face: Face) -> some View", in: row)
        #expect(!faceStyle.contains("CrownBadge()") && !faceStyle.contains("RubyGain("), "새 꼴에 노란 왕관 · 초록 칩이 남았다")
        let crown = try GamesChessSpectateTests.block(of: "private func crownedFace(_ face: Face) -> some View", in: row)
        #expect(crown.contains("size: RankRowMetrics.face") && crown.contains(".frame(width: 22, height: 22)"))
        #expect(crown.contains("Circle().fill(MobileTheme.accentFill)") && crown.contains(".foregroundStyle(MobileTheme.onAccentFill)"))
        let texts = try GamesChessSpectateTests.block(of: "private var faceTexts: some View", in: row)
        #expect(texts.contains(".font(MobileTheme.type12Regular)") && texts.contains("font: MobileTheme.type15Strong"))
        let gain = try GamesChessSpectateTests.block(of: "private var tintGain: some View", in: row)
        #expect(gain.contains("Capsule().fill(MobileTheme.accentTint)") && gain.contains(".foregroundStyle(MobileTheme.accent)") && gain.contains("RubyIcon(size: 14)"))
        #expect(gain.contains(".frame(minHeight: 26)") && gain.contains(".font(MobileTheme.type12)"))
        #expect(row.contains("static let faceStyleMinHeight: CGFloat = 68"))
        // 게임 탭은 예전 꼴 그대로(face 없이 부른다).
        let games = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesMiniGameScreen.swift")
        #expect(games.contains("ChampionRow(") && !games.contains("ChampionRow.Face("))
    }

    @Test("화면: 순위 줄 값 '968' + 작은 '점'(13/500 label2) · 상금 한 줄(트로피 accent · 금액 600 label) · 정족수 따로 줄 없음")
    func valueAndPrizeContract() throws {
        let code = try IntegrationContractTests.code(Self.rankings)
        let row = try GamesChessSpectateTests.block(of: "struct RankingsMiniGameRow: View", in: code)
        #expect(row.contains("RankScoreValue(kind.scoreText(entry.bestScore))"))
        let parts = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/RankBoardParts.swift")
        let value = try GamesChessSpectateTests.block(of: "package struct RankScoreValue: View", in: parts)
        #expect(value.contains("Text(parts.number).font(MobileTheme.type17Num).foregroundStyle(MobileTheme.label)"))
        #expect(value.contains("Text(parts.unit).font(MobileTheme.type13).foregroundStyle(MobileTheme.label2)"))

        let prize = try GamesChessSpectateTests.block(of: "struct RankingsPrizeLine: View", in: code)
        #expect(prize.contains("Image(systemName: \"trophy.fill\")") && prize.contains(".foregroundStyle(MobileTheme.accent)"))
        #expect(prize.contains("Text(RankingsText.prizeShortLead)") && prize.contains("RubyIcon(size: 14)"))
        #expect(prize.contains("Text(RankingsText.prizeAmounts).fontWeight(.semibold).foregroundStyle(MobileTheme.label)"))
        #expect(prize.contains(".accessibilityLabel(Text(RankingsText.prizeSpoken(players: players)))"))
        let section = try GamesChessSpectateTests.block(of: "struct RankingsMiniGameSection: View", in: code)
        #expect(!section.contains("RankingsText.quorumCaption("), "정족수 줄이 상금 줄 아래 따로 남았다(한 줄로)")
        #expect(section.contains("RankingsPrizeLine(players: players)"))
    }
}
