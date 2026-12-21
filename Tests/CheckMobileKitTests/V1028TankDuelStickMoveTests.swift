@testable import CheckCore
import CheckMobileShared
import CoreGraphics
import Foundation
import Testing
@testable import CheckMobileKit

// 〔12-21 · 폰 탱크 1:1 이 안 움직인다〕 대표 "아잉탱크 폰에서 해보니까 조작이 안돼. 움직이지가 않아 총 쏘는건 되는데".
//
// 왜 앞 시험들이 못 잡았나: 1:1 왕복 · 렌더 시험의 사람 흉내(`tddBot`)는 코어 `TankDuelStore.setMove(bit, down:)` 를 **바로** 불렀다(맥 키보드 길).
// 폰 손가락은 그 길을 타지 않는다 — 이동 막대 끌기 → `GamesTankControlLayout.moveBits` → `GamesStore.setTankDuelMoves` →
// (3-2-1 첫 장부터 매 장) `GamesStore.syncTankDuelMoves`. 고치기 전 두 함수는 코어 `syncMoves`(안 눌린 비트를 **놓기만** 하는 안전망)만 불러
// 누름이 한 번도 코어에 닿지 않았다. 발사는 `pressFire` 라 됐다.
//
// 이 묶음은 화면 닫힘과 **같은 길**(막대 끌기 값 → 비트 → GamesStore 두 함수)을 진짜 코어 스토어 둘(가짜 서버 · 모의망 — `TankDuelPhoneStoreSupport`)
// 위에서 굴리고, 쥔 비트가 아니라 **엔진 안 내 탱크 자리**가 끈 쪽으로 바뀌었는지 잰다. 상대는 가만히 선다(입력 없음).

/// 화면 막대 반지름(끌기 값을 만들 때 — 손가락이 둥근 판 끝까지 민 것).
private let tsR = GamesTankControlLayout.stickRadius

@MainActor
private enum TSRetention { static var harnesses: [GamesHarness] = [] }

/// 앱 모델의 탱크 스토어(= `GamesStore.context.tankDuel`)를 가짜 서버 · 가상 시계 · 모의망에 잇는다(`tddStore` 와 같은 설정 — 스토어를 새로 만들지 않는다).
@MainActor
private func tsAdopt(_ store: TankDuelStore, server: TDDServer, clock: TDDClock, hub: MemoryLockstepHub, userID: String, label: String) {
    let host = "bump-duel-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    TankPhoneStubProtocol.register(host: host) { [server] rpc, body, _ in server.handle(caller: userID, rpc: rpc, body: body) }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: TankPhoneStubProtocol.session())
    let owner = TDDHost(service: service, userID: userID)
    TDDRetention.hosts.append(owner)
    store.attach(host: owner)
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.frameRetryDelaySeconds = 3_600
    store.appBuild = { 1 }
    store.doorRPCName = TankDuelWire.doorRPC   // 가짜 서버는 맥 문 이름만 안다(문은 이 시험의 몫이 아니다)
    store.makeChannel = { MemoryLockstepChannel(hub: hub, wireVersion: LockstepWireFrame.wideVersion) }
}

/// 판 한 벌: A = 앱 모델의 `GamesStore`(폰 화면이 부르는 그 스토어) · B = 상대 코어 스토어.
@MainActor
private struct TSMatch {
    let games: GamesStore
    let a: TankDuelStore
    let b: TankDuelStore
    let server: TDDServer
    let clock: TDDClock
    let net: TDDDelivery

    static func make(_ label: String) async throws -> TSMatch {
        let clock = TDDClock()
        let server = TDDServer(clock: clock, liveTicks: 90 * 60, goldenTicks: 30 * 60)
        let hub = MemoryLockstepHub()
        let harness = GamesHarness(label: "tank-stick-\(label)")
        TSRetention.harnesses.append(harness)
        let games = harness.games
        let a = games.context.tankDuel
        tsAdopt(a, server: server, clock: clock, hub: hub, userID: tddUserA, label: "ts-a-\(label)")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "ts-b-\(label)")
        _ = try await tddAcceptedPair(server, a: a, b: b)
        return TSMatch(games: games, a: a, b: b, server: server, clock: clock, net: TDDDelivery(hub: hub, lag: 1))
    }

    /// 화면 한 장 = 1/30초: 판 화면 `TimelineView` 가 장마다 부르는 `syncTankDuelMoves()` → 두 스토어 걸음 → 모의망 → 시계.
    func drive(steps: Int, until: (() -> Bool)? = nil) async {
        for _ in 0..<steps {
            games.syncTankDuelMoves()
            a.tick()
            b.tick()
            net.step()
            await tddSettle(server, [a, b])
            clock.advance(1.0 / 30)
            if let until, until() { return }
        }
    }

    /// 판이 서고 시작 연출(3초)이 끝날 때까지.
    func driveIntoPlay() async {
        await drive(steps: 60 * 30) {
            guard a.screen == .playing, let e = a.session?.engine else { return false }
            return e.tickNo > e.rules.startIntroTicks + 12
        }
    }

    /// 내 탱크 자리(화면 방향 u — 위 = y 가 준다 · 오른 = x 가 는다). 판이 안 섰으면 nil.
    var mine: (x: Int, y: Int)? {
        guard let s = a.session, let seat = a.match?.seat else { return nil }
        let me = s.engine.tanks[seat.side]
        return (seat.screenX(engine: me.x), seat.screenY(engine: me.y))
    }

    /// 손가락이 막대를 (dx, dy)만큼 끌었다 — 화면 닫힘 `onMove: { store.setTankDuelMoves($0) }` 와 같은 길.
    func drag(_ dx: CGFloat, _ dy: CGFloat) {
        games.setTankDuelMoves(GamesTankControlLayout.moveBits(CGSize(width: dx, height: dy)))
    }

    /// 손가락을 뗐다(`@GestureState` 가 nil → `onMove(0)`).
    func lift() { games.setTankDuelMoves(GamesTankControlLayout.moveBits(.zero)) }

    func finish() {
        games.releaseTankDuelMoves()
        a.reset()
        b.reset()
    }
}

@MainActor
@Suite("탱크 1:1 이동 막대 — 손가락 길 그대로 엔진 안 내 탱크가 움직인다(12-21 폰 고장)", .serialized)
struct V1028TankDuelStickMoveTests {
    @Test("판 중 끌기: 오른쪽 → 위로 바꾸기 → 대각선 → 떼기 — 끈 쪽으로 움직이고, 바꾸면 앞 방향은 멈추고, 떼면 선다")
    func dragDuringPlay() async throws {
        let m = try await TSMatch.make("play")
        defer { m.finish() }
        await m.driveIntoPlay()
        #expect(m.a.screen == .playing && m.a.takesKeys, "판이 안 섰다: \(m.a.screen)")
        let start = try #require(m.mine, "내 탱크 자리를 못 읽는다")

        // ① 오른쪽으로 끈다(막대 판 끝까지). 막대 값은 오른쪽 비트 하나.
        #expect(GamesTankControlLayout.moveBits(CGSize(width: tsR, height: 0)) == TankInput.right)
        m.drag(tsR, 0)
        #expect(m.games.tankDuelHeldMoves == TankInput.right)
        await m.drive(steps: 30)
        let afterRight = try #require(m.mine)
        #expect(afterRight.x - start.x >= 200, "오른쪽으로 1초 끌었는데 내 탱크가 안 움직였다: \(start) → \(afterRight)")
        #expect(afterRight.y == start.y, "오른쪽만 끌었는데 위아래로 움직였다: \(start) → \(afterRight)")

        // ② 손을 떼지 않고 위로 꺾는다 — 오른쪽은 놓이고 위가 눌린다.
        m.drag(0, -tsR)
        #expect(m.games.tankDuelHeldMoves == TankInput.up)
        await m.drive(steps: 6)   // 입력 지연(몇 걸음)만큼은 앞 방향이 남는다
        let turned = try #require(m.mine)
        await m.drive(steps: 24)
        let afterUp = try #require(m.mine)
        #expect(turned.y - afterUp.y >= 150, "위로 꺾었는데 위로 안 간다: \(turned) → \(afterUp)")
        #expect(afterUp.x == turned.x, "위로 꺾었는데 오른쪽이 안 놓였다: \(turned) → \(afterUp)")

        // ③ 대각선(왼쪽 아래) — 두 비트가 함께 눌린다.
        m.drag(-tsR * 0.8, tsR * 0.8)
        #expect(m.games.tankDuelHeldMoves == TankInput.down | TankInput.left)
        await m.drive(steps: 6)
        let diagFrom = try #require(m.mine)
        await m.drive(steps: 15)
        let diagTo = try #require(m.mine)
        #expect(diagTo.x < diagFrom.x && diagTo.y > diagFrom.y, "왼쪽 아래로 끌었는데 그쪽으로 안 간다: \(diagFrom) → \(diagTo)")

        // ④ 뗀다 — 선다.
        m.lift()
        #expect(m.games.tankDuelHeldMoves == 0)
        await m.drive(steps: 6)
        let stopped = try #require(m.mine)
        await m.drive(steps: 30)
        let still = try #require(m.mine)
        #expect(still.x == stopped.x && still.y == stopped.y, "손을 뗐는데 계속 움직인다: \(stopped) → \(still)")
    }

    @Test("3-2-1 전(준비 기다림)부터 막대를 쥐고 있으면 — 판이 서는 장에 다시 건네 움직인다")
    func holdThroughCountdown() async throws {
        let m = try await TSMatch.make("hold")
        defer { m.finish() }
        // 판이 서기 전: 코어는 누름을 버린다(키를 안 받는 단계). 손가락은 그대로 쥐고 있다.
        #expect(!m.a.takesKeys, "기준선: 아직 키를 받으면 안 된다(\(m.a.screen))")
        m.drag(0, -tsR)
        #expect(m.games.tankDuelHeldMoves == TankInput.up)
        await m.drive(steps: 60 * 30) { m.a.session != nil }
        let spawn = try #require(m.mine, "판이 안 섰다")
        await m.driveIntoPlay()
        await m.drive(steps: 30)
        let moved = try #require(m.mine)
        #expect(spawn.y - moved.y >= 200, "3-2-1 전부터 위로 쥐었는데 판이 선 뒤에도 안 움직인다: \(spawn) → \(moved)")
        #expect(moved.x == spawn.x, "위만 쥐었는데 옆으로 움직였다: \(spawn) → \(moved)")
    }
}

// MARK: - 〔12-21 훑기〕 겨눔 막대 · 발사 · 지뢰 — 화면 닫힘 그대로

/// 판 화면 `GamesTankDuelControls` 의 겨눔 · 지뢰 닫힘을 그대로 옮긴 것(손가락 → 닫힘 → 코어 `TankDuelStore`).
///   · 끌기 한 장: `.onChange(of: aimDrag)` → `onAim(aimGesture.drag(t))` → `duel.aim(screenDirection:)`
///   · 뗌: `.onEnded` → `if aimGesture.releaseFires(t) { onFire() }` → `duel.pressFire()`
///   · 지뢰: `.onChange(of: minePressed)` 참 → `onMine()` → `duel.pressMine()`
@MainActor
private struct TSAimFinger {
    let duel: TankDuelStore
    var gesture = GamesTankAimGesture()

    /// 손가락이 겨눔 막대에 닿아 (dx, dy) 까지 끌었다(닿는 첫 장은 새 접촉).
    mutating func drag(_ dx: CGFloat, _ dy: CGFloat, first: Bool = false) {
        if first { gesture = GamesTankAimGesture() }
        duel.aim(screenDirection: gesture.drag(CGSize(width: dx, height: dy)))
    }

    /// (dx, dy) 에서 손을 뗐다.
    mutating func lift(_ dx: CGFloat, _ dy: CGFloat) {
        if gesture.releaseFires(CGSize(width: dx, height: dy)) { duel.pressFire() }
        gesture = GamesTankAimGesture()
    }
}

@MainActor
@Suite("탱크 1:1 겨눔 막대 · 지뢰 — 손가락 닫힘 그대로 엔진 포탑 · 포탄 · 지뢰가 바뀐다(12-21 훑기)", .serialized)
struct V1028TankDuelAimMineTests {
    private func engineMe(_ m: TSMatch) -> (aim: Int, target: Int, shots: Int, mines: Int)? {
        guard let s = m.a.session, let seat = m.a.match?.seat else { return nil }
        let e = s.engine
        let me = e.tanks[seat.side]
        return (seat.screenAim(engine: me.aim), seat.screenAim(engine: me.aimTarget), e.nextShellId - 1, e.nextMineId - 1)
    }

    /// 판이 흐르고(맞음 멈춤 · 다시 놓기 아님) 날아다니는 포탄이 없을 때까지.
    private func settle(_ m: TSMatch) async {
        await m.drive(steps: 900) {
            guard let e = m.a.session?.engine else { return false }
            return e.phase == .playing && e.shells.isEmpty
        }
    }

    private func gap(_ a: Int, _ b: Int) -> Int {
        let d = abs(a - b) % 256
        return min(d, 256 - d)
    }

    @Test("겨눔: 끈 쪽으로 포탑이 돈다 · 떼면 쏜다 · 톡도 쏜다 · 밖으로 끌었다 가운데서 떼면 안 쏜다 · 지뢰 단추는 지뢰를 놓는다")
    func aimFireMine() async throws {
        let m = try await TSMatch.make("aim")
        defer { m.finish() }
        await m.driveIntoPlay()
        #expect(m.a.screen == .playing && m.a.takesKeys, "판이 안 섰다: \(m.a.screen)")
        var finger = TSAimFinger(duel: m.a)
        let start = try #require(engineMe(m))

        // ① 오른쪽으로 끌어 쥔다 — 포탑 겨눈 곳이 막대 방향(화면)이고, 포탑이 그쪽으로 돈다. 쥔 동안은 안 쏜다.
        let right = try #require(GamesTankControlLayout.aim(CGSize(width: tsR, height: 0)))
        finger.drag(tsR * 0.3, 0, first: true)
        finger.drag(tsR, 0)
        await m.drive(steps: 30)
        let held = try #require(engineMe(m))
        #expect(held.target == right, "오른쪽으로 끌었는데 겨눈 곳이 \(held.target)(막대 \(right))")
        #expect(gap(held.aim, right) <= 6, "오른쪽으로 1초 쥐었는데 포탑이 안 돌았다: \(start.aim) → \(held.aim)(겨눈 곳 \(right))")
        #expect(held.shots == start.shots, "쥐고만 있는데 쐈다")

        // ② 뗀다(막대 끝에서) — 한 발 쏜다.
        finger.lift(tsR, 0)
        await m.drive(steps: 6)
        let fired = try #require(engineMe(m))
        #expect(fired.shots == held.shots + 1, "겨눔 막대를 뗐는데 안 쐈다: \(held.shots) → \(fired.shots)")

        // ③ 왼쪽 위로 끌어 쥐었다 떼기 — 겨눈 곳이 바뀌고 또 쏜다(다시 쏘기 1초 뒤).
        await m.drive(steps: 35)
        let upLeft = try #require(GamesTankControlLayout.aim(CGSize(width: -tsR * 0.7, height: -tsR * 0.7)))
        finger.drag(-tsR * 0.7, -tsR * 0.7, first: true)
        await m.drive(steps: 30)
        finger.lift(-tsR * 0.7, -tsR * 0.7)
        await m.drive(steps: 6)
        let second = try #require(engineMe(m))
        #expect(second.target == upLeft && gap(second.aim, upLeft) <= 6, "왼쪽 위로 겨눴는데 포탑이 안 돌았다: \(second)")
        #expect(second.shots == fired.shots + 1, "두 번째 뗌에 안 쐈다")

        // ④ 톡(끌지 않고 닿았다 뗌) — 포탑은 그대로, 한 발.
        await m.drive(steps: 35)
        finger.drag(0, 0, first: true)
        finger.lift(0, 0)
        await m.drive(steps: 6)
        let tapped = try #require(engineMe(m))
        #expect(tapped.shots == second.shots + 1, "겨눔 막대를 톡 했는데 안 쐈다")
        #expect(tapped.target == upLeft, "톡이 겨눈 곳을 바꿨다: \(upLeft) → \(tapped.target)")

        // ⑤ 밖으로 끌었다 가운데로 돌아와 뗀다 — 취소(발사 누름이 코어에 안 들어간다). 앞서 쏜 포탄이 튕겨 다니다 누가 맞으면 판이 '맞음 멈춤'
        //    (입력을 안 받는다 · 다시 놓은 판은 포탄 번호가 처음부터)으로 가므로, 포탄이 다 사라지고 판이 다시 흐를 때 잰다.
        await settle(m)
        let beforeCancel = try #require(engineMe(m))
        finger.drag(tsR, 0, first: true)
        finger.drag(0, 0)
        finger.lift(0, 0)
        #expect(m.a.latch.pendingFire == 0, "가운데로 돌아와 뗐는데 발사 누름이 들어갔다(취소가 안 된다)")
        await m.drive(steps: 6)
        let cancelled = try #require(engineMe(m))
        #expect(cancelled.shots == beforeCancel.shots, "가운데로 돌아와 뗐는데 쐈다: \(beforeCancel) → \(cancelled)")

        // ⑥ 지뢰 단추 — 지뢰 하나.
        await settle(m)
        let beforeMine = try #require(engineMe(m))
        m.a.pressMine()
        #expect(m.a.latch.pendingMine == 1, "지뢰 단추 누름이 코어에 안 들어갔다")
        await m.drive(steps: 6)
        let mined = try #require(engineMe(m))
        #expect(mined.mines == beforeMine.mines + 1, "지뢰 단추를 눌렀는데 지뢰가 안 놓였다: \(beforeMine) → \(mined)")
        print("[탱크 겨눔 닫힘 길] 처음 \(start) · 오른쪽 쥠 \(held) · 뗌 \(fired) · 왼쪽 위 \(second) · 톡 \(tapped) · 취소 \(cancelled) · 지뢰 \(mined)")
    }
}
