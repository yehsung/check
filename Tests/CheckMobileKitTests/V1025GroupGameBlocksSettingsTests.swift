import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · GGL §3-1〕 그룹 설정 '막은 게임' 칸 — 그룹장 · 부그룹장은 고르고 저장, 그룹원 · 운영자 관리 그룹 · 정지는 읽기만.
/// 안드로이드 판 14 `GroupSettingsStore`(gameBlocksShown · canEditGameBlocks · saveGameBlocks)와 같은 판정 · 같은 글.
@MainActor
@Suite("1.0.25 — 그룹 설정 '막은 게임'", .serialized)
struct V1025GroupGameBlocksSettingsTests {
    static let teamMine = """
    {"status":"ok","mode":"group","teams":[
     {"team_id":"g-soma","name":"호두 연구소","role":"deputy","admin_managed":true,"member_count":79,"game_blocks":["all"]},
     {"team_id":"g-w","name":"주말 스터디","role":"owner","admin_managed":false,"member_count":6,"game_blocks":["gomoku","chess"]},
     {"team_id":"g-d","name":"둘째","role":"deputy","admin_managed":false,"member_count":4,"game_blocks":[]},
     {"team_id":"g-m","name":"셋째","role":"member","admin_managed":false,"member_count":9,"game_blocks":["tetris","zzz"]}],
     "requests_out":[],
     "blocked_games":[{"key":"gomoku","team_ids":["g-w"],"team_names":["주말 스터디"]},{"key":"chess","team_ids":["g-w"],"team_names":["주말 스터디"]}]}
    """

    static let teamMineOff = """
    {"status":"ok","mode":"group","teams":[
     {"team_id":"g-w","name":"주말 스터디","role":"owner","admin_managed":false,"member_count":6}],"requests_out":[]}
    """

    /// 로그인 → 부트(스위치) · 내 그룹 네 곳을 세션과 그룹 화면에 놓은 하네스. 순위 시험(`V1025GameBlocksPreJoinRankingTests`)도 쓴다.
    static func launched(switchOn: Bool = true) async throws -> (PushHarness, GroupsStore) {
        let harness = PushHarness(label: "ggl-settings")
        harness.rpc.mutate { $0["app_bootstrap"] = .json(V1025GameBlocksPhoneTests.boot(switchOn: switchOn)) }
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        await baseYield(turns: 30)
        let sync = try #require(harness.model.groupsSync)
        harness.rpc.mutate {
            $0["team_mine"] = .json(switchOn ? Self.teamMine : Self.teamMineOff)
            $0["team_chat_unread"] = .json(#"{"status":"ok","items":[]}"#)
            $0["team_update"] = .json(#"{"status":"ok"}"#)
        }
        sync.apply(V1025GameBlocksPhoneTests.decodeBoot(switchOn: switchOn))
        await harness.model.session.refreshBootstrap()?.value
        await harness.model.session.refreshProfile()
        let groups = harness.model.groups
        #expect(await baseWaitUntil { groups.cards["g-w"]?.role == .owner && groups.home("g-w") != nil })
        return (harness, groups)
    }

    private static func patches(_ harness: PushHarness) -> [String] {
        harness.calls("team_update").map(\.bodyText)
    }

    @Test("칸 — 켜짐 + 칸이 온 그룹만 · 그룹장 · 부그룹장은 고름 · 그룹원 · 운영자 관리 그룹은 읽기만 · 값은 §2 차례 · 모르는 키 뺌")
    func showsAndEdits() async throws {
        let (h, groups) = try await Self.launched()
        defer { h.tearDown() }
        #expect(groups.gameBlocksOpen)
        #expect(groups.home("g-w")?.gameBlocks == ["gomoku", "chess"])
        #expect(groups.home("g-m")?.gameBlocks == ["tetris"], "모르는 키는 뺀다")
        #expect(groups.home("g-soma")?.gameBlocks == ["all"])
        #expect(groups.showsGameBlocks("g-w") && groups.canEditGameBlocks("g-w"), "그룹장")
        #expect(groups.showsGameBlocks("g-d") && groups.canEditGameBlocks("g-d"), "부그룹장")
        #expect(groups.showsGameBlocks("g-m") && !groups.canEditGameBlocks("g-m"), "그룹원은 읽기만")
        #expect(groups.showsGameBlocks("g-soma") && !groups.canEditGameBlocks("g-soma"), "운영자 관리 그룹은 역할과 상관없이 읽기만")
        #expect(GameBlockText.settingsSummary(groups.home("g-m")?.gameBlocks) == "테트리스")
        #expect(GameBlockText.settingsSummary(groups.home("g-soma")?.gameBlocks) == "모든 게임을 막아 두었어요")
    }

    @Test("저장 — 같은 값이면 부르지 않음 · 보내는 값은 §2 차례 · 됨 = 글 + 값 + team_mine 다시 읽기 · 그룹원은 보내지 않음")
    func saves() async throws {
        let (h, groups) = try await Self.launched()
        defer { h.tearDown() }
        #expect(await groups.setGameBlocks("g-w", keys: ["chess", "gomoku"]) == false, "같은 값인데 불렀다")
        #expect(Self.patches(h).isEmpty)
        let readsBefore = h.calls("team_mine").count
        #expect(await groups.setGameBlocks("g-w", keys: ["chess", "tetris", "chess", "zzz"]))
        let body = try #require(Self.patches(h).last)
        #expect(body.contains(#""p_team_id":"g-w""#))
        #expect(body.contains(#""game_blocks":["tetris","chess"]"#), "§2 차례 · 겹침 하나 · 모르는 키 뺌: \(body)")
        #expect(groups.home("g-w")?.gameBlocks == ["tetris", "chess"])
        #expect(groups.toast == GameBlockText.saved)
        #expect(await baseWaitUntil { h.calls("team_mine").count > readsBefore }, "저장 뒤 막힘을 다시 읽지 않았다")
        #expect(await groups.setGameBlocks("g-d", keys: ["all", "chess"]))
        #expect(Self.patches(h).last?.contains(#""game_blocks":["all"]"#) == true, "모두 막기는 all 하나")
        #expect(await groups.setGameBlocks("g-w", keys: []))
        #expect(Self.patches(h).last?.contains(#""game_blocks":[]"#) == true, "다 풀기는 빈 배열")
        let sent = Self.patches(h).count
        #expect(await groups.setGameBlocks("g-m", keys: ["chess"]) == false)
        #expect(await groups.setGameBlocks("g-soma", keys: ["chess"]) == false)
        #expect(Self.patches(h).count == sent, "읽기만 보는 사람이 보냈다")
    }

    @Test("저장 실패 — invalid = '저장하지 못했어요' · 권한 · 그 밖 = 그룹 설정 다른 칸과 같은 글 · 값은 그대로")
    func saveFailures() async throws {
        let (h, groups) = try await Self.launched()
        defer { h.tearDown() }
        h.rpc.mutate { $0["team_update"] = .json(#"{"status":"invalid"}"#) }
        #expect(await groups.setGameBlocks("g-w", keys: ["tank"]) == false)
        #expect(groups.toast == GameBlockText.saveFailed)
        #expect(groups.home("g-w")?.gameBlocks == ["gomoku", "chess"])
        h.rpc.mutate { $0["team_update"] = .json(#"{"status":"forbidden"}"#) }
        #expect(await groups.setGameBlocks("g-w", keys: ["tank"]) == false)
        #expect(groups.toast == GroupsText.retryLater)
    }

    @Test("꺼짐 — 칸이 없고(문 닫힘 · 칸 없음) 저장도 부르지 않는다")
    func switchOff() async throws {
        let (h, groups) = try await Self.launched(switchOn: false)
        defer { h.tearDown() }
        #expect(!groups.gameBlocksOpen)
        #expect(groups.home("g-w")?.gameBlocks == nil)
        #expect(!groups.showsGameBlocks("g-w") && !groups.canEditGameBlocks("g-w"))
        #expect(await groups.setGameBlocks("g-w", keys: ["chess"]) == false)
        #expect(Self.patches(h).isEmpty, "꺼짐인데 game_blocks 를 보냈다(서버 invalid)")
    }
}
