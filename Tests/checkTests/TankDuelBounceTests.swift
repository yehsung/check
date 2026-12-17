// 아잉 탱크 1:1 — 12-18 대표 메모(#d_QVMdmxxNberz "총알은 3번까지 튀기고 1초에 1발씩 … 여러 방향에서 오는거 피하면서")
// 튕김 3 · 쏘는 간격 1초 · 위 띠 채움 표시 · 연습 상대가 벽에 튕겨 오는 탄을 비켜 서는지를 **결과로** 잰다.
import Foundation
import Testing
@testable import CheckCore

@Suite("아잉 탱크 1:1 — 튕김 3 · 1초에 1발 · 튕겨 오는 탄 비켜 서기(12-18)")
struct TankDuelBounceTests {
    @Test("판 규칙 기본값 — 튕김 3 · 60틱 · 동시 5, 쏜 포탄에 그대로 실린다")
    func standardValues() {
        let r = TankDuelRules.standard
        #expect(r.shellBounces == 3 && r.fireCool == 60 && r.maxShells == 5)
        var e = DuelKit.playing()
        DuelKit.open(&e, a: (6656, 5632), b: (1536, 1536))
        _ = DuelKit.run(&e, 40, TankDuelInput(aim: 64, fire: true))
        #expect(e.shells.first?.maxBounces == 3)
        var other = TankDuelRules.standard
        other.shellBounces = 2
        #expect(TankDuelEngine(seed: 0, rules: other, mapIndex: 0).fingerprint != TankDuelEngine(seed: 0, mapIndex: 0).fingerprint,
                "튕김 수도 지문에 든다")
    }

    @Test("포탄은 벽에 세 번 튕기고 네 번째 벽에서 사라진다")
    func threeBounces() {
        var e = DuelKit.playing()
        DuelKit.open(&e, a: (1536, 9728), b: (11776, 9728))
        e.shells = [TankShell(id: 90, owner: 0, x: 6656, y: 2048, vx: TankDuelConst.shellSpeed, vy: 0,
                              maxBounces: TankDuelRules.standard.shellBounces, immuneTank: 0, immuneLeft: 0)]
        var bounces = 0
        var fizzled = false
        for _ in 0..<700 {
            e.step(.none, .none)
            if e.events.contains(.bounce) { bounces += 1 }
            if e.events.contains(.shellFizzled) { fizzled = true; break }
        }
        #expect(bounces == 3 && fizzled && e.shells.isEmpty, "튕김 \(bounces) · 사라짐 \(fizzled)")
    }

    @Test("위 띠: 쏜 뒤 1초 동안 '채우는 중', 1초 뒤 풀림")
    func reloadingFlag() {
        var e = DuelKit.playing()
        DuelKit.open(&e, a: (6656, 5632), b: (1536, 1536))
        _ = DuelKit.run(&e, 30, TankDuelInput(aim: 64, fire: true))
        #expect(e.shells.count == 1 && TankDuelHUD(engine: e, mySlot: 0).reloading)
        _ = DuelKit.run(&e, TankDuelRules.standard.fireCool)
        #expect(!TankDuelHUD(engine: e, mySlot: 0).reloading)
    }

    /// 위쪽 벽에 튕겨 곧장 내려와 자리 0 을 맞힐 탄(가만히 있으면 맞음).
    static func bankedShellAbove() -> TankDuelEngine {
        var e = DuelKit.playing()
        DuelKit.open(&e, a: (6656, 2900), b: (11776, 9728))
        e.shells = [TankShell(id: 90, owner: 1, x: 6656, y: 1500, vx: 0, vy: -TankDuelConst.shellSpeed,
                              maxBounces: 3, immuneTank: 1, immuneLeft: 0)]
        return e
    }

    @Test("연습 상대: 벽에 튕겨 오는 탄을 미리 보고 비켜 선다(가만히 있으면 맞는 장면)")
    func dodgesBankedShell() {
        var still = Self.bankedShellAbove()
        let stillEvents = DuelKit.run(&still, 70)
        #expect(stillEvents.contains(.hit0), "기준: 가만히 있으면 튕겨 온 탄에 맞아야 한다")

        let e = Self.bankedShellAbove()
        let move = TankDuelTrialBot.dodge(e, slot: 0)
        #expect(move != nil, "멀어지는 쪽으로 날아가는 탄이라도 튕겨 올 길을 봐야 한다")
        var moved = e
        let movedEvents = DuelKit.run(&moved, 70, TankDuelInput(move: move ?? 0))
        #expect(!movedEvents.contains(.hit0), "비켜 선 길로 가면 안 맞아야 한다")
    }

    @Test("연습 상대: 위험이 없으면 비켜 서지 않는다(멀리 지나가는 탄)")
    func noDodgeWhenSafe() {
        var e = DuelKit.playing()
        DuelKit.open(&e, a: (6656, 9000), b: (11776, 1536))
        e.shells = [TankShell(id: 90, owner: 1, x: 2000, y: 2048, vx: TankDuelConst.shellSpeed, vy: 0,
                              maxBounces: 3, immuneTank: 1, immuneLeft: 0)]
        #expect(TankDuelTrialBot.dodge(e, slot: 0) == nil)
    }
}
