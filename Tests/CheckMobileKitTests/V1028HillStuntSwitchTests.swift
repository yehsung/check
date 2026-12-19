@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.28 · 언덕 드라이브 묘기 코스 다시 열기〕 대표 #d_JnAfW28zHa37(화면) · #d_I46mw2DgbD4Q(다음 판 셋에 넣기).
/// 언덕은 `GamesTakedown` 내림에서 빠지고 서버 스위치만 따른다 — 혼자 칸 `hill_stunt` · 1:1 칸 `hill_duel`.
/// `hill` 줄은 옛 맥 0.4.7~0.4.9(고전 코스) 숨김 전용이라 계속 꺼진 채다 — 새 앱은 그 줄로 숨지 않아야 하고, `hill_stunt` 가 꺼지면 숨어야 한다.
/// 서버 초안 `.claude/games-fb-1212/hill/server-1218/draft/20261219160000_hill_stunt_switch.sql`.
@MainActor
@Suite("1.0.28 — 언덕 묘기 코스 스위치: 내림에서 빠짐 · 혼자 칸은 hill_stunt · 옛 앱 hill 줄에 안 숨음", .serialized,
       .enabled(if: !GamesTakedown.hides(GameBlockKey.hill)))  // 아이폰 1.0.28 가지 몫 — 폰 언덕을 내려 둔 가지(맥 가지의 폰 소스)에선 쉰다
struct V1028HillStuntSwitchTests {
    private static func body(_ off: [String]) -> String {
        let list = off.map { "\"\($0)\"" }.joined(separator: ",")
        return #"{"v":1,"off":[\#(list)],"keys":[]}"#
    }

    private func serve(_ harness: GamesHarness, off: [String]) async {
        harness.server.setDefault("game_switches", json: Self.body(off))
        let want = Set(off.compactMap(GameSwitchKey.init(rawValue:)))
        let switches = harness.model.context.gameSwitches
        await switches.refresh(force: true)
        #expect(await baseWaitUntil { switches.off == want }, "스위치 값이 안 들어왔다: \(switches.off)")
    }

    @Test("목록 — 언덕은 내림에서 빠졌다(혼자 · 1:1 · 미션) · 축구는 그대로 내림 · 키는 hill_stunt · hill_duel")
    func rules() {
        #expect(GamesTakedown.hidden == ["bump_soccer"])
        for name in ["hill", "hill_duel", "daily_hill"] {
            #expect(!GamesTakedown.hides(name) && !GamesTakedown.hidesMission(name), "\(name) 이 아직 내림에 걸린다")
        }
        #expect(!GamesTakedown.hidesSolo(.hill))
        #expect(GamesTakedown.hides("bump_soccer"), "축구까지 열었다")
        #expect(MiniGameKind.hill.switchKey == .hillStunt)
        #expect(GamesHubCatalog.entry("hill")?.switchKey == .hillStunt)
        #expect(GamesHubCatalog.entry("hill.duel")?.switchKey == .hillDuel)
        #expect(GamesSwitchRules.key(AingRoute.MiniGame.hill) == .hillStunt)
    }

    @Test("허브 — 운영 그대로(hill · hill_stunt · hill_duel 꺼짐)면 두 칸 다 숨고, 여는 날(hill 줄만 남음)이면 두 칸이 선다 · hill_stunt 만 끄면 혼자 칸만 숨는다")
    func hubFollowsHillStunt() async {
        let harness = GamesHarness(label: "hill-stunt-switch")
        await harness.signIn()
        let games = harness.games
        // 지금 운영(12-19 초안 적용 뒤): 옛 앱 hill · 새 앱 hill_stunt · 1:1 hill_duel 이 모두 꺼짐.
        await serve(harness, off: ["bump_soccer", "hill", "hill_duel", "hill_stunt", "tank", "tank_duel"])
        var ids = games.hubTiles.map(\.id)
        #expect(!ids.contains("hill") && !ids.contains("hill.duel"), "꺼진 언덕 칸이 섰다: \(ids)")
        // 여는 날: hill_stunt · hill_duel 줄을 지우고 hill 줄은 남긴다(옛 맥 숨김).
        await serve(harness, off: ["bump_soccer", "hill", "tank"])
        ids = games.hubTiles.map(\.id)
        #expect(ids.contains("hill"), "옛 앱 숨김 hill 줄에 새 앱 혼자 언덕 칸까지 숨었다: \(ids)")
        #expect(ids.contains("hill.duel") || !harness.model.hillDuel.doorOpen, "1:1 칸은 문이 열렸을 때만 선다: \(ids)")
        #expect(!harness.model.hillDuel.isSwitchedOff, "hill_duel 이 켜졌는데 스토어 깃발이 섰다")
        // 다시 막기: hill_stunt 만 끄면 혼자 칸만 숨는다.
        await serve(harness, off: ["bump_soccer", "hill", "hill_stunt", "tank"])
        ids = games.hubTiles.map(\.id)
        #expect(!ids.contains("hill"), "hill_stunt 를 껐는데 혼자 언덕 칸이 남았다: \(ids)")
        await harness.tearDown()
    }
}
