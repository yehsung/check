@testable import CheckMobileKit
import CheckCore
import CheckMobileShared
import Foundation
import Testing

/// 〔새 디자인 2단계 · 그룹 화면〕 무대 · 순위 줄(C16) 규칙(안드로이드 `GroupHomeRules` 와 같은 뜻)과 새 배치(무대 + 정보 판 → 보임 띠 →
/// 3열 단추 → 이번 주 순위)를 값과 소스로 잰다. 정본: stage2c-group.md · 안드로이드 423a5c63.
@Suite("새 디자인 2단계 — 그룹 화면")
@MainActor
struct V1025DesignGroupTests {
    static func row(_ id: String, _ seconds: Int, isMe: Bool = false, _ status: GroupPersonRankRowState.Status?) -> GroupPersonRankRowState {
        GroupPersonRankRowState(id: id, name: id, seconds: seconds, isMe: isMe, status: status)
    }

    @Test("무대 = 근무 중(끊김 · 쉬는 중 · 집중 아님) 순위 순 최대 셋 · 근무를 숨긴 나는 안 선다")
    func stage() {
        let rows = [
            Self.row("a", 9_000, .working(seconds: 600)),
            Self.row("b", 8_000, .disconnected),
            Self.row("me", 7_000, isMe: true, .working(seconds: 60)),
            Self.row("c", 6_000, .resting),
            Self.row("d", 5_000, .working(seconds: 30)),
            Self.row("e", 4_000, .focus),
            Self.row("f", 3_000, .working(seconds: 30)),
        ]
        #expect(GroupsRules.stage(rows, showWork: true).map(\.id) == ["a", "me", "d"], "순위 순 근무 중 셋이 아니다")
        #expect(GroupsRules.stage(rows, showWork: false).map(\.id) == ["a", "d", "f"], "근무를 숨긴 내가 무대에 섰다")
        #expect(GroupsRules.stage([], showWork: true).isEmpty)
        #expect(GroupsRules.stageMax == 3)
        #expect(GroupHomeLayout.stageTop == 44 && GroupHomeLayout.stageArt == 72 && GroupHomeLayout.stageVisible == 38)
        #expect(GroupHomeLayout.stageEnd == 4 && GroupHomeLayout.stageStep == 52, "오른쪽 끝에서 4 · 56 · 108")
    }

    @Test("무대 캐릭터: 표가 아는 착용 → 줄 착용 · 이 빌드가 그릴 수 없으면 빼고(물음표 금지) 순서는 그대로")
    func stageCharacters() throws {
        var a = Self.row("a", 9, .working(seconds: 60)); a.character = "squirrel"
        var b = Self.row("b", 8, .working(seconds: 60)); b.character = "no-such-character-1211"
        var c = Self.row("c", 7, .working(seconds: 60)); c.character = "fox"
        let drawable = Set(AingCharacterArt.drawableIDs)
        let ids = GroupsRules.stageCharacters([a, b, c], characters: AppUserCharacterDirectory(knownIDs: [String]()), canDraw: drawable.contains)
        #expect(ids == ["squirrel", "fox"], "\(ids)")
        // 표가 아는 착용이 줄 착용보다 앞선다.
        let table = AppUserCharacterDirectory(knownIDs: ["shiba"], rows: [AppUserCharacterRow(userId: "a", character: "shiba")])
        #expect(GroupsRules.stageCharacters([a], characters: table, canDraw: drawable.contains) == ["shiba"])
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeCharacterViews.swift")
        #expect(views.contains("AingCharacterArt.knownIDs.contains(id) || AingCharacterArt.remoteIDs.contains(id) || MeCharacterCards.image(id: id) != nil"),
                "무대의 '그릴 수 있나'가 MeCharacterArt 몸체 갈래와 다르다")
    }

    @Test("순위 줄 상태 글 · 뜻 / 값 h:mm / 읽는 말 한 문장")
    func rowStatusAndSpoken() {
        #expect(GroupsRules.homeStatus(.working(seconds: 4_800))! == ("근무 중 · 1시간 20분째", .working))
        #expect(GroupsRules.homeStatus(.working(seconds: 30))! == ("근무 중 · 방금 시작했어요", .working))
        #expect(GroupsRules.homeStatus(.disconnected)! == ("연결 끊김", .stale))
        #expect(GroupsRules.homeStatus(.resting)! == ("쉬는 중", .resting))
        #expect(GroupsRules.homeStatus(.focus)! == ("집중", .resting))
        #expect(GroupsRules.homeStatus(nil) == nil)
        #expect(NowFormat.hoursMinutes(26 * 3_600 + 5 * 60) == "26:05")
        var dana = Self.row("다나", 26 * 3_600 + 5 * 60, .working(seconds: 4_800))
        #expect(GroupsRules.homeRowSpoken(rank: 1, row: dana) == "1위, 다나, 근무 중 · 1시간 20분째, 이번 주 26시간 5분")
        dana.isMe = true
        #expect(GroupsRules.homeRowSpoken(rank: 3, row: dana).hasPrefix("3위, 다나, 나, "))
        #expect(GroupsRules.homeRowSpoken(rank: nil, row: dana) == "나, 이 그룹엔 근무를 안 보여요")
    }

    @Test("정보 판 글: '6명 · 공개' · 운영자 관리 · 평균 모름 '–' · '/ 목표 40시간'(목표 없으면 없음) · [초대] 한 낱말")
    func infoTexts() {
        #expect(GroupsText.homeInfoLine(memberCount: 6, isPublic: true, adminManaged: false) == "6명 · 공개")
        #expect(GroupsText.homeInfoLine(memberCount: 6, isPublic: false, adminManaged: false) == "6명 · 비공개")
        #expect(GroupsText.homeInfoLine(memberCount: 79, isPublic: false, adminManaged: true) == "79명 · 운영자 관리")
        #expect(GroupsText.goalSuffix(hours: 40) == "/ 목표 40시간")
        #expect(GroupsText.goalSuffix(hours: 0) == nil && GroupsText.goalSuffix(hours: nil) == nil)
        #expect(GroupsText.groupAverageTitle == "이번 주 그룹 평균" && GroupsText.unknownAverage == "–")
        #expect(GroupsText.tileInvite == "초대")
        #expect(AingRankRowMetrics.faceSize == 40 && AingRankRowMetrics.minHeight == 56 && AingRankRowMetrics.dividerInset == 96)
    }

    @Test("배치: 무대 + 정보 판 → 보임 띠 → 3열 단추 → 이번 주 순위 · 순위 줄 = C16 · 막대 · 꼬리 글 없음 · 이름은 내린 뒤에만")
    func layout() throws {
        let home = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift")
        let content = try GamesChessSpectateTests.block(of: "private func content(", in: home)
        let order = ["MeCharacterArt(id: character, size: GroupHomeLayout.stageArt)", "infoCard(card, home)", "GroupShowWorkBand(",
                     "buttons(card, home, showsIcons: true)", "SectionHeaderBar(GroupsText.weekRankingTitle)", "ranking(rows, showWork: showWork)"]
        let positions = order.map { content.range(of: $0)?.lowerBound }
        #expect(positions.allSatisfy { $0 != nil }, "빠진 자리: \(zip(order, positions).filter { $0.1 == nil }.map(\.0))")
        #expect(zip(positions, positions.dropFirst()).allSatisfy { ($0.0 ?? content.endIndex) < ($0.1 ?? content.startIndex) }, "자리 순서가 시안과 다르다")
        #expect(content.contains(".accessibilityHidden(true)"), "무대 그림이 읽힌다(말은 순위 줄이 한다)")
        #expect(home.contains(".navigationTitle(showsTitle ? (card?.name ?? \"\") : \"\")"))
        #expect(home.contains("geometry.contentOffset.y + geometry.contentInsets.top > GroupHomeLayout.titleAfterScroll"))
        let ranking = try GamesChessSpectateTests.block(of: "private func ranking(", in: home)
        #expect(ranking.contains("AingRankRow(") && !ranking.contains("ProgressBar"), "순위 줄에 사람별 막대가 남았다")
        #expect(ranking.contains("showsDivider: next.map { !row.isMe && !$0.isMe } ?? false"), "내 줄 위아래 구분선을 숨기지 않는다")
        #expect(ranking.contains(".profileTap { person = profileKey(row) }"))
        #expect(!home.contains("homeFooter") && !home.contains("GroupHomeTile") && !home.contains("GroupTagChip(text: card"), "옛 꼬리 글 · 타일 · 칩이 남았다")
        #expect(home.contains("GroupBadgeIcon(name: name, url: url, size: 52)"), "표지가 52 가 아니다")
        let band = try GamesChessSpectateTests.block(of: "private struct GroupShowWorkBand: View", in: home)
        #expect(band.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusBand") && band.contains(".frame(minHeight: 52)"))
        #expect(band.contains("isOn ? MobileTheme.working : MobileTheme.label2"), "눈 기호 색이 시안과 다르다")
    }

    @Test("B7 · 동작 바뀜: 입구 옮김 — 'n명 ›' = 멤버 화면 · 톱니 = 설정 · 목표 고치기 = 설정 한 곳(연필 없음) · [초대] 배지 · [알림] 읽는 말")
    func entrancesMoved() throws {
        let home = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift")
        let view = try GamesChessSpectateTests.block(of: "struct GroupHomeView: View", in: home)
        // 'n명 ›' — 그룹 인원 · 멤버 화면(설정 '멤버' 줄과 같은 곳).
        let header = try GamesChessSpectateTests.block(of: "SectionHeaderBar(GroupsText.weekRankingTitle)", in: view)
        #expect(header.contains("router.push(GroupDestination.members(groupID: groupID), on: router.selectedTab)"), "순위 머리가 멤버 화면을 안 연다")
        #expect(header.contains("GroupsText.membersCount(card.memberCount)") && !header.contains("workingCount"), "옛 '● n명 근무 중'이 남았다")
        #expect(GroupsText.membersCount(6) == "6명" && GroupsText.membersEntrySpoken(6) == "멤버 6명")
        // 톱니 = 설정(그대로) · 목표는 설정 '주간 목표' 줄 한 곳.
        #expect(view.contains("router.push(GroupDestination.settings(groupID: groupID), on: router.selectedTab)"))
        #expect(!view.contains("\"pencil\"") && !view.contains("GroupGoalSheet") && !view.contains("showsGoal"), "그룹 화면에 목표 연필이 남았다")
        let settings = try GamesChessSpectateTests.block(of: "struct GroupSettingsView: View", in: home)
        #expect(settings.contains("navRow(GroupsText.goalRow(hours: home.weeklyGoalHours)) { showsGoal = true }")
                && settings.contains("GroupGoalSheet(groups: groups, groupID: groupID)"), "설정에서도 목표를 못 고친다")
        // [초대] = 요청 수 배지(그룹장 · 부그룹장만) · 읽는 말.
        #expect(view.contains("let pending = GroupsRules.canManage(card) ? card.pendingRequests : 0"))
        #expect(view.contains("spoken: GroupsText.inviteSpoken(pending: pending)) { showsInvite = true }"))
        #expect(GroupsText.inviteSpoken(pending: 2) == "초대, 가입 요청 2개" && GroupsText.inviteSpoken(pending: 0) == "초대")
        // [알림 켬]/[알림 꺼짐] = 내 설정 notify_muted 바로 저장(그룹 설정 스위치와 같은 저장) · 읽는 말.
        #expect(view.contains("spoken: GroupsText.notifySpoken(muted: muted)) {\n                    Task { await groups.toggleNotify(groupID) }"))
        #expect(GroupsText.notifySpoken(muted: false) == "알림 켬, 누르면 이 그룹 알림을 꺼요")
        #expect(GroupsText.notifySpoken(muted: true) == "알림 꺼짐, 누르면 이 그룹 알림을 켜요")
        // 순위 줄 = 그 사람 프로필(그대로).
        #expect(view.contains(".profileTap { person = profileKey(row) }"))
    }
}
