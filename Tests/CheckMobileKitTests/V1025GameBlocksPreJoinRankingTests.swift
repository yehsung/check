import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

private func pjDecode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(json.utf8))
}

/// 〔1.0.25 · GGL §3-2 · §6-2〕 들기 전 한 줄(코드 미리보기 · 공개 목록 · 보낸 요청 · 로그인 전 초대) · 순위 탭 미니게임 메뉴.
/// 안드로이드 판 14(cf39472e)와 같은 글 · 같은 판정.
@MainActor
@Suite("1.0.25 — 들기 전 한 줄 · 순위 메뉴", .serialized)
struct V1025GameBlocksPreJoinRankingTests {
    static let line = "오목·체스 게임을 막아 둔 그룹이에요"

    @Test("들기 전 한 줄 — 공개 목록 · 코드 미리보기 · 보낸 요청 · 로그인 전 초대(칸 없음 = 줄 없음 · 문제 있는 초대 = 줄 없음)")
    func preJoinLines() throws {
        let page = try pjDecode(PublicGroupPage.self, #"""
        {"status":"ok","items":[{"team_id":"a","name":"하나","game_blocks":["chess","gomoku"]},{"team_id":"b","name":"둘"},
         {"team_id":"c","name":"셋","game_blocks":["all"]},{"team_id":"d","name":"넷","game_blocks":["zzz"]}]}
        """#)
        let rows = (page.items ?? []).map { GroupsServerMapping.publicRow($0) }
        #expect(rows.map(\.gameBlocksLine) == [Self.line, nil, "모든 게임을 막아 둔 그룹이에요", nil])

        let preview = try pjDecode(GroupPreviewResponse.self,
                                   #"{"status":"ok","team":{"name":"하나","member_count":3,"game_blocks":["gomoku","chess"]}}"#)
        guard case .found(let found) = GroupsServerMapping.preview(preview, code: "ABC", summaries: []) else {
            Issue.record("미리보기가 found 가 아니다"); return
        }
        #expect(found.gameBlocksLine == Self.line)
        let member = try pjDecode(GroupPreviewResponse.self, #"{"status":"ok","team":{"id":"g1","is_member":true,"game_blocks":["chess"]}}"#)
        #expect(GroupsServerMapping.preview(member, code: "ABC", summaries: []) == .alreadyMember(groupID: "g1"), "이미 든 그룹은 미리보기 줄이 없다")

        let requests = try pjDecode(GroupList.self, #"""
        {"status":"ok","teams":[],"requests_out":[{"request_id":"r1","team_id":"t1","name":"하나","game_blocks":["chess","gomoku"]},
         {"request_id":"r2","team_id":"t2","name":"둘"}]}
        """#)
        #expect(GroupsServerMapping.outgoing(requests.outgoingRequests).map(\.gameBlocksLine) == [Self.line, nil])

        let invite = MobileSignedOutInvite.resolved(code: "ABC", response: preview)
        #expect(invite.gameBlocksLine == Self.line)
        let expired = try pjDecode(GroupPreviewResponse.self, #"{"status":"expired"}"#)
        #expect(MobileSignedOutInvite.resolved(code: "ABC", response: expired).gameBlocksLine == nil)
    }

    @Test("순위 — 고른 그룹이 막은 미니게임은 메뉴에서 뺌 · 다 막으면 빈 메뉴 · 전체 칩 · 보드게임만 막은 그룹은 그대로 · 보던 게임이 빠지면 첫 게임")
    func rankingMenu() async throws {
        let (h, groups) = try await V1025GroupGameBlocksSettingsTests.launched()
        defer { h.tearDown() }
        let rankings = h.model.rankings
        groups.selectRankingAll()
        #expect(rankings.miniGameMenuKinds == MiniGameKind.phoneCases, "전체 칩은 숨기지 않는다")
        groups.selectRankingGroup("g-m")
        #expect(rankings.miniGameHiddenKinds == [.tetris])
        // 언덕 드라이브(1.0.25 에 같이 실림)는 이 그룹이 막지 않았으니 메뉴에 남는다 — 폰 차례 그대로에서 테트리스만 빠진다.
        #expect(rankings.miniGameMenuKinds == MiniGameKind.phoneCases.filter { $0 != .tetris })
        #expect(rankings.miniGameMenuKinds.contains(.hill))
        groups.selectRankingGroup("g-soma")
        #expect(rankings.miniGameMenuKinds.isEmpty, "모두 막은 그룹")
        groups.selectRankingGroup("g-w")
        #expect(rankings.miniGameMenuKinds == MiniGameKind.phoneCases, "보드게임만 막은 그룹")

        #expect(RankingsStore.miniGameKindFallback(.tetris, visible: [.timingBar, .flappy]) == .timingBar)
        #expect(RankingsStore.miniGameKindFallback(.flappy, visible: [.timingBar, .flappy]) == nil)
        #expect(RankingsStore.miniGameKindFallback(.flappy, visible: []) == nil)
        groups.selectRankingGroup("g-m")
        rankings.select(miniGame: .tetris)
        rankings.followMiniGameMenu()
        #expect(rankings.miniGameKind == .timingBar, "보던 게임이 빠졌는데 그대로다")
    }

    @Test("순위 — 스위치가 꺼졌으면 그룹 칸이 와도 숨기지 않는다")
    func rankingSwitchOff() async throws {
        let (h, groups) = try await V1025GroupGameBlocksSettingsTests.launched()
        defer { h.tearDown() }
        groups.selectRankingGroup("g-soma")
        #expect(h.model.rankings.miniGameMenuKinds.isEmpty, "기준선: 켜짐이면 다 숨긴다")
        h.rpc.mutate { $0["app_bootstrap"] = .json(V1025GameBlocksPhoneTests.boot(switchOn: false)) }
        await h.model.session.refreshBootstrap()?.value
        #expect(h.model.rankings.miniGameMenuKinds == MiniGameKind.phoneCases)
    }
}
