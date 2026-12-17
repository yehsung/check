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

/// 〔1.0.25 · GGL v2 · 12-11 §3-2 · §6-2〕 들기 전 한 줄(코드 미리보기 · 공개 목록 · 보낸 요청 · 로그인 전 초대) · 순위 탭 미니게임 메뉴.
/// 글은 세 기기 같은 글(코어 `GameBlockText.preJoinLine` — 맥 a07b0ee40 과 같다). v2 는 그룹 순위를 숨기지 않는다(대표 #d_HrSigZXx2cNw).
@MainActor
@Suite("1.0.25 — 들기 전 한 줄 · 순위 메뉴", .serialized)
struct V1025GameBlocksPreJoinRankingTests {
    static let line = "오목·체스는 이 그룹 사람끼리 할 수 없어요"

    @Test("들기 전 한 줄 — 공개 목록 · 코드 미리보기 · 보낸 요청 · 로그인 전 초대(칸 없음 = 줄 없음 · 문제 있는 초대 = 줄 없음)")
    func preJoinLines() throws {
        let page = try pjDecode(PublicGroupPage.self, #"""
        {"status":"ok","items":[{"team_id":"a","name":"하나","game_blocks":["chess","gomoku"]},{"team_id":"b","name":"둘"},
         {"team_id":"c","name":"셋","game_blocks":["all"]},{"team_id":"d","name":"넷","game_blocks":["zzz"]}]}
        """#)
        let rows = (page.items ?? []).map { GroupsServerMapping.publicRow($0) }
        #expect(rows.map(\.gameBlocksLine) == [Self.line, nil, "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요", nil])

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

    @Test("순위 — 고른 그룹이 모든 게임을 막아도 미니게임 메뉴는 폰 게임 그대로 · 보던 게임도 그대로(v2 는 숨기지 않는다)")
    func rankingMenuNotHidden() async throws {
        let (h, groups) = try await V1025GroupGameBlocksSettingsTests.launched()
        defer { h.tearDown() }
        let rankings = h.model.rankings
        groups.selectRankingGroup("g-m")
        rankings.select(miniGame: .tetris)
        groups.selectRankingGroup("g-soma")   // 모두 막은 그룹
        #expect(rankings.miniGameKind == .tetris, "모두 막은 그룹을 골랐더니 보던 게임이 바뀌었다")
        let view = try GamesChessDragTests.source("Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift")
        // 〔12-12 내림〕 칩은 폰 게임 중 내린 게임(언덕 · 탱크 — `GamesTakedown`)만 뺀다(그룹 막힘으로는 숨기지 않는다).
        #expect(view.contains("ForEach(GamesTakedown.shown(MiniGameKind.phoneCases)) { kind in"), "게임 메뉴가 (내리지 않은) 폰 게임 전부를 세우지 않는다")
        #expect(!view.contains("miniGameMenuKinds") && !view.contains("rankingAllBlocked"), "v1 의 순위 숨김이 남았다")
    }
}
