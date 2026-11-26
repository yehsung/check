import Foundation
import Testing
@testable import check
@testable import CheckCore

// 보드 줄 → 명단 줄 변환은 **한 함수**다(`TeamMemberStatus(groupBoardMember:boardNow:fallbackName:)`, GroupLegacyMapping).
// 두 길 — 고른 그룹 현황(`team_status_board` → `applyGroupBoard`)과 30초 박자(`work_tick_v2.board` → `WorkTickV2Assembler.teamMembers`) —
// 이 같은 줄을 받으면 같은 명단 줄이 나와야 한다. 예전엔 두 벌이었고 이름 기본값만 달랐다('팀원' · 빈 글자).
//
// 기대값이 바뀐 곳(이유): 이름 없는 남의 줄 — 현황 길은 빈 글자, 박자 길은 '팀원'이었다. 화면(`TeamMemberRow`)은 이름 대체가 없어 빈 글자면
// 빈칸으로 그렸다. 이제 두 길 다 **팀 카드의 빈 명단 자리표와 같은 글자**(`store.rosterFallbackName` — 그룹 화면 문이 열리면 '그룹원',
// 아니면 옛 길과 같은 '팀원')다. 내 줄은 보드 이름이 없으면 내 별명(`OwnRowFallback.name`)이다(예전엔 '팀원'이 이겼다).
// 현황 길의 내 줄도 같은 규칙(`store.ownRowFallbackName`)이다 — 예전엔 자리표('그룹원')라 박자마다 '그룹원' ↔ 별명으로 바뀌었다.

private typealias F = GroupScreensFixture

private enum RM {
    static let now = Date(timeIntervalSince1970: 1_795_658_400)   // 2026-11-26 02:00 UTC(KST 11시 목요일)

    static func member(_ id: String, name: String?, working: Bool, sinceAgo: TimeInterval = 3_600, today: Int, week: Int,
                       visible: Bool = true) -> String {
        let nameJSON = name.map { "\"\($0)\"" } ?? "null"
        let since = working ? "\"\(F.iso(now.addingTimeInterval(-sinceAgo)))\"" : "null"
        let work = visible
            ? #"{"visible":true,"is_working":\#(working),"working_since":\#(since),"today_seconds":\#(today),"week_seconds":\#(week),"stale":false}"#
            : #"{"visible":false}"#
        return #"{"user_id":"\#(id)","display_name":\#(nameJSON),"avatar_url":null,"character":"aing","status_message":null,"role":"member","center":null,"focus_mode":false,"badge":null,"work":\#(work)}"#
    }

    static let members = [
        member(F.me, name: nil, working: true, today: 3_600 + 600, week: 3_600 + 7_200),
        member(F.minji, name: "민지", working: true, today: 3_600 + 900, week: 3_600 + 10_000),
        member(F.haneul, name: nil, working: false, today: 1_200, week: 5_000),
        member(F.junho, name: "   ", working: false, today: 0, week: 0, visible: false),
    ]

    static func boardJSON() -> String {
        #"{"status":"ok","team":{"team_id":"\#(F.teamA)","name":"아잉 스터디","weekly_goal_hours":40,"member_count":4,"my_role":"member"},"week_start":"2026-11-23","now":"\#(F.iso(now))","members":[\#(members.joined(separator: ","))]}"#
    }

    static func tickJSON() -> String {
        #"{"v":2,"status":"ok","now":"\#(F.iso(now))","board":\#(boardJSON()),"me":{"status":"working","active_session_id":null,"open_session":null,"devices":[]},"away":null}"#
    }
}

@Suite(.serialized)
@MainActor
struct GroupBoardRosterMappingTests {
    @Test("한 변환 — 보이는 줄은 열린 몫을 뺀 닫힌 몫 · 안 보이는 줄은 비근무 0 · 이름 없거나 공백이면 넘긴 글자(기본 '팀원')")
    func singleConversionRules() {
        let board = F.decode(GroupBoard.self, RM.boardJSON())
        let rows = (board.members ?? []).map { TeamMemberStatus(groupBoardMember: $0, boardNow: RM.now) }
        let minji = rows[1]
        #expect(minji.status == .working && minji.todayDurationSeconds == 900 && minji.weeklyDurationSeconds == 10_000)
        #expect(minji.liveTodayDurationSeconds(now: RM.now) == 3_600 + 900, "열린 몫을 두 번 셌다")
        #expect(rows[2].status == .offWork && rows[2].todayDurationSeconds == 1_200 && rows[2].weeklyDurationSeconds == 5_000)
        #expect(rows[3].status == .offWork && rows[3].weeklyDurationSeconds == 0 && rows[3].currentSessionStartedAt == nil)
        #expect(rows.map(\.name) == ["팀원", "민지", "팀원", "팀원"], "공백 이름을 그대로 그렸다")
        #expect(TeamMemberStatus(groupBoardMember: board.members![2], boardNow: RM.now, fallbackName: "그룹원").name == "그룹원")
        // 기준 시각이 없으면 뺄 기준이 없어 서버 값 그대로(현황 응답에 now 가 빠진 경우 — 지금과 같다).
        #expect(TeamMemberStatus(groupBoardMember: board.members![1], boardNow: nil).todayDurationSeconds == 3_600 + 900)
    }

    @Test("두 길 같은 줄 — team_status_board(applyGroupBoard)와 work_tick_v2 조립이 남의 줄 · 내 줄 이름을 똑같이 짓는다 · 이름 대체 = 화면 자리표 / 내 별명")
    func bothPathsAgree() {
        let store = groupScreenStore("roster-mapping-both", bootstrap: F.bootstrap())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.displayName = "예성"
        #expect(store.showsGroupScreens && store.rosterFallbackName == "그룹원")
        store.applyGroupBoard(F.decode(GroupBoard.self, RM.boardJSON()), generation: store.sessionGeneration,
                              goalWriteGeneration: store.teamGoalWriteGeneration)
        let viaBoard = store.teamMembers

        // 박자 길의 내 줄 대체는 스토어가 넘기는 값 그대로(`WorkTimerStoreSync` 의 work_tick_v2 성공 길과 같은 호출).
        let response = F.decode(WorkTickV2Response.self, RM.tickJSON())
        let viaTick = WorkTickV2Assembler.teamMembers(
            response, userID: F.me,
            ownFallback: WorkTickV2Assembler.OwnRowFallback(name: store.ownRowFallbackName(userID: F.me), todaySeconds: 0, weekSeconds: 0),
            now: RM.now, memberFallbackName: store.rosterFallbackName
        )
        let others = { (rows: [TeamMemberStatus]) in rows.filter { $0.id != F.me }.sorted { $0.id < $1.id } }
        #expect(others(viaBoard) == others(viaTick), "두 길이 남의 줄을 다르게 지었다")
        #expect(others(viaTick).map(\.name) == ["민지", "그룹원", "그룹원"])

        // 내 줄: 보드 이름이 없으면 두 길 다 내 별명 — 다르면 명단의 내 줄이 박자마다 '그룹원' ↔ '예성'으로 바뀐다.
        let ownTick = viaTick.first { $0.id == F.me }
        let ownBoard = viaBoard.first { $0.id == F.me }
        #expect(ownTick?.name == "예성", "보드에 이름이 없는 내 줄이 자리표로 그려졌다")
        #expect(ownBoard?.name == "예성", "현황 길이 이름 없는 내 줄을 자리표로 그렸다")
        #expect(ownBoard?.name == ownTick?.name, "두 길이 내 줄 이름을 다르게 지었다")
        #expect(ownTick?.weeklyDurationSeconds == 7_200 && ownTick?.todayDurationSeconds == 600)
        #expect(ownBoard?.weeklyDurationSeconds == 7_200)
    }

    @Test("내 줄 이름 깜빡임 없음 — 보드의 내 이름이 비고 별명도 아직 없을 때 현황 → 박자 → 현황을 번갈아도 내 줄 이름이 그대로 · 보드 이름이 있으면 그 이름")
    func ownRowNameStableAcrossPaths() {
        let store = groupScreenStore("roster-mapping-own-stable", bootstrap: F.bootstrap())
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
        store.displayName = "  "
        let board = F.decode(GroupBoard.self, RM.boardJSON())
        let response = F.decode(WorkTickV2Response.self, RM.tickJSON())
        func viaBoard() -> String? {
            store.applyGroupBoard(board, generation: store.sessionGeneration, goalWriteGeneration: store.teamGoalWriteGeneration)
            return store.teamMembers.first { $0.id == F.me }?.name
        }
        func viaTick() -> String? {
            let rows = WorkTickV2Assembler.teamMembers(
                response, userID: F.me,
                ownFallback: WorkTickV2Assembler.OwnRowFallback(name: store.ownRowFallbackName(userID: F.me), todaySeconds: 0, weekSeconds: 0),
                now: RM.now, memberFallbackName: store.rosterFallbackName
            )
            store.teamMembers = rows
            return rows.first { $0.id == F.me }?.name
        }
        let names = [viaBoard(), viaTick(), viaBoard(), viaTick()]
        #expect(names == ["나", "나", "나", "나"], "명단의 내 줄 이름이 길마다 바뀌었다: \(names)")
        #expect(!names.contains("그룹원"), "내 줄이 남의 자리표로 그려졌다")

        // 보드에 내 이름이 있으면 대체를 쓰지 않는다(두 길 같음).
        store.displayName = "예성"
        let named = F.decode(GroupBoard.self, RM.boardJSON().replacingOccurrences(
            of: #""user_id":"\#(F.me)","display_name":null"#, with: #""user_id":"\#(F.me)","display_name":"보드 이름""#))
        store.applyGroupBoard(named, generation: store.sessionGeneration, goalWriteGeneration: store.teamGoalWriteGeneration)
        #expect(store.teamMembers.first { $0.id == F.me }?.name == "보드 이름")
    }

    @Test("그룹 화면 문이 닫혀 있으면(legacy · groups_ui 거짓) 자리표는 지금 글자 '팀원' — 빈 명단 줄과 같은 값")
    func fallbackFollowsScreenWording() {
        let closed = groupScreenStore("roster-mapping-closed", bootstrap: F.bootstrap(groupsUI: false))
        defer { groupScreenStopLoops(closed) }
        #expect(!closed.showsGroupScreens && closed.rosterFallbackName == "팀원")
        let legacy = groupScreenStore("roster-mapping-legacy", bootstrap: nil)
        defer { groupScreenStopLoops(legacy) }
        #expect(legacy.rosterFallbackName == "팀원")
        #expect(TeamMemberStatus.boardFallbackName == "팀원")
    }
}
