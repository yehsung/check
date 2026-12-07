import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 명세 12-4 · RK-02 · 계약 §13-7〕 순위 공개 스위치 — `my_account.rank` 읽기 · `set_rank_visibility` 쓰기 · 순위 탭 '켜면 보여요'.
@MainActor
@Suite struct V1020RankSwitchesTests {
    private static func decode<T: Decodable>(_ type: T.Type, _ json: String) -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try! decoder.decode(T.self, from: Data(json.utf8))
    }

    static let account = """
    {"status":"ok","user_id":"a1111111-2222-4333-8444-000000000001","rank":{"token":{"group":true,"global":false},
     "minigame":{"group":false,"global":true},"duel":{"group":true,"global":false}}}
    """

    /// 로그인 → active 뒤 부트 박자를 끊은 앱 모델(그룹 연결 · 가짜 RPC).
    private static func launched(_ label: String) async -> PushHarness {
        let harness = PushHarness(label: label)
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        return harness
    }

    private static func calls(_ harness: PushHarness, _ rpc: String) -> [MobileStubRequest] {
        baseRequests(host: harness.host).filter { $0.rpcName == rpc }
    }

    @Test("값: 모르면 nil(잠금) · 판 한 칸 바꾸기는 그 칸만 · 순위 탭 카드는 '꺼짐을 알 때만'(모름 · 문 닫힘이면 카드 없음)")
    func storeRules() async {
        let store = GroupsStore(defaults: UserDefaults(suiteName: "v1020-rank-\(UUID().uuidString)")!)
        #expect(store.rankSwitchValue(.token, .global) == nil)
        #expect(!store.needsGlobalOptIn(.tokens), "값을 모르는데 '켜면 보여요'를 띄웠다")
        #expect(!(await store.setRankSwitch(.token, .global, true)), "값을 모르는데 보냈다")

        store.applyRankSwitches(Self.decode(MyAccount.self, Self.account).rank)
        #expect(!store.needsGlobalOptIn(.tokens), "전체 순위 문이 닫혀 있는데 카드를 띄웠다")
        store.globalRankOpen = true
        #expect(store.needsGlobalOptIn(.tokens) && !store.needsGlobalOptIn(.minigame))
        let next = RankVisibility().setting(.duel, .global, true)
        #expect(next.duel == RankSwitchPair(group: nil, global: true) && next.token == nil)

        store.setVisible(true)
        #expect(store.showsGlobalRankSwitches && store.showsDuelGroupSwitch)
        store.applyRankSwitches(nil, unavailable: true)
        #expect(!store.showsGlobalRankSwitches && !store.showsDuelGroupSwitch, "함수가 없는 서버인데 전체 · 대결 줄을 세웠다")
    }

    @Test("서버: 문이 열리면 my_account 한 번 · 설정을 열면 60초 하한 · 켜기는 set_rank_visibility(판, global, true) 로 서버 값에 맞춤 · 실패면 그 칸만 되돌리고 한 줄")
    func serverRoundTrip() async throws {
        let harness = await Self.launched("v1020-rank-server")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        harness.rpc.mutate {
            $0["my_account"] = .json(Self.account)
            $0["team_mine"] = .json(V1020GroupsSyncTests.teamMine)
        }
        let boot = #"{"status":"ok","mode":"group","features":{"groups_ui":true,"global_rank":true}}"#
        sync.apply(Self.decode(AppBootstrap.self, boot))
        #expect(groups.globalRankOpen)
        #expect(await baseWaitUntil { groups.rankSwitches != nil }, "문이 열렸는데 스위치 값을 읽지 않았다")
        #expect(groups.rankSwitchValue(.minigame, .global) == true && groups.rankSwitchValue(.token, .global) == false)
        let reads = Self.calls(harness, "my_account").count
        groups.needs(.rankSwitches)
        await baseYield(turns: 20)
        #expect(Self.calls(harness, "my_account").count == reads, "60초 안에 다시 읽었다")

        harness.rpc.mutate {
            $0["set_rank_visibility"] = .json(#"{"status":"ok","rank":{"token":{"group":true,"global":true},"minigame":{"group":false,"global":true},"duel":{"group":true,"global":false}}}"#)
        }
        #expect(await groups.optInGlobal(.tokens))
        let body = try #require(Self.calls(harness, "set_rank_visibility").last?.bodyText)
        #expect(body.contains(#""p_board":"token""#) && body.contains(#""p_scope":"global""#) && body.contains(#""p_on":true"#), "\(body)")
        #expect(!groups.needsGlobalOptIn(.tokens) && groups.rankNotice == nil)

        harness.rpc.mutate { $0["set_rank_visibility"] = .json(#"{"status":"invalid"}"#) }
        #expect(!(await groups.setRankSwitch(.duel, .group, false)))
        #expect(groups.rankSwitchValue(.duel, .group) == true, "실패했는데 꺼진 채 남았다")
        #expect(groups.rankNotice == GroupsText.rankSaveFailed)
        #expect(groups.rankSwitchValue(.token, .global) == true, "실패한 칸 말고 다른 칸을 건드렸다")

        harness.model.groups.reset()
        #expect(groups.rankSwitches == nil && !groups.globalRankOpen)
    }

    @Test("서버에 my_account 가 없으면 전체 · 대결 줄을 숨긴다 · 토큰 · 미니게임 그룹 쪽은 지금 PATCH 그대로(set_rank_visibility 를 부르지 않는다)")
    func missingFunctionHidesRows() async throws {
        let harness = await Self.launched("v1020-rank-missing")
        defer { harness.tearDown() }
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        sync.apply(Self.decode(AppBootstrap.self, #"{"status":"ok","mode":"group","features":{"groups_ui":true,"global_rank":true}}"#))
        #expect(await baseWaitUntil { groups.rankSwitchesUnavailable })
        #expect(!groups.showsGlobalRankSwitches && !groups.showsDuelGroupSwitch)
        #expect(!groups.needsGlobalOptIn(.tokens))

        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeSettingsView.swift").filter { !$0.isWhitespace }
        #expect(view.contains("case.token:store.setTokenUsagePublic(on)") && view.contains("case.minigame:store.setMiniGamePublic(on)"),
                "그룹 쪽 토큰 · 미니게임이 지금 PATCH 길을 떠났다(값 승계가 끊긴다)")
        #expect(view.contains("ifletgroups=store.context.links.groups,groups.isVisible{") && view.contains("rankSection(groups)"),
                "그룹 모드에서 순위 공개 절로 바꾸지 않는다")
    }
}
