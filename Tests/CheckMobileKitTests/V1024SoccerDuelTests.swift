import Foundation
import Testing
@testable import CheckCore
import CheckMobileShared
@testable import CheckMobileKit

// 아잉 박치기 축구 1:1 — 폰 **왕복**(가짜 서버가 계약을 계산 + 진짜 스토어 둘 + 메모리 입력 채널).
//
// 폰 스토어는 맥과 같은 코어다. 폰이 따로 갖는 것은 배선 셋 — 문(`bump_soccer_ios_min_build`) · 기기 글자(`ios` — 신청 · 수락 · 준비) ·
// 앱 수명(앱 내림 = 자리 비움 보고 · 판이 서면 화면을 쌓음) — 이고, 이 시험은 그 셋이 실제 서버 말로 나가 판이 끝까지 같게 끝나는지를 잰다.
// 스텁 응답만 보면 초록으로 지나가는 결함(메모 stub-tests-hide-roundtrip-bugs): 맥 문을 물어 아이폰 문이 닫혀도 1:1 이 열림 ·
// 기기 글자가 'mac' 으로 나가 상대 화면이 '· 맥' · 앱을 내려도 away 를 안 보내 상대가 15초 동안 멈춘 판을 봄.

@MainActor
private func scRun(_ server: SCServer, _ clock: SCClock, _ net: SCDelivery, _ stores: [BumpSoccerDuelStore],
                   steps: Int, kicks: [Bool] = [true, true], each: ((Int) -> Void)? = nil, until: (() -> Bool)? = nil) async {
    for step in 0..<steps {
        for (i, store) in stores.enumerated() {
            scBot(store, step: step, kicks: kicks[min(i, kicks.count - 1)])
            store.tick()
        }
        net.step()
        await scSettle(server, stores)
        each?(step)
        if let until, until() { return }
        clock.advance(1.0 / 30)
    }
}

/// 스텁 처리기(다른 스레드)와 시험이 같이 쥐는 값 하나.
final class SCBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}

/// 게임 탭 하네스(진짜 `MobileAppModel` — 폰 앱 배선 그대로)의 박치기 축구 RPC 를 계약 계산 서버로 돌린다.
/// 하네스 사용자(`u-games`)의 스토어는 앱이 만든 그것이다 — 시계 · 채널만 시험 것으로 바꾼다.
@MainActor
private func scWireHarness(_ h: GamesHarness, server: SCServer, clock: SCClock, hub: MemoryLockstepHub?) {
    for rpc in ["bump_soccer_min_build", "bump_soccer_ios_min_build", "bump_soccer_lobby", "bump_soccer_challenge", "bump_soccer_cancel",
                "bump_soccer_respond", "bump_soccer_report", "bump_soccer_state", "bump_soccer_resign", "bump_soccer_ranking"] {
        h.server.setDefault(rpc) { [server] request in server.handle(caller: GamesHarness.userID, rpc: rpc, body: request.bodyText) }
    }
    let store = h.model.context.bumpSoccer
    store.clock = { [clock] in Date(timeIntervalSince1970: clock.wall) }
    store.uptime = { [clock] in clock.up }
    store.loopStepSeconds = 3_600
    store.pollStepSeconds = 3_600
    store.outgoingPollSeconds = 3_600
    store.lobbyPollSeconds = 3_600
    store.frameRetryDelaySeconds = 3_600
    if let hub { store.makeChannel = { MemoryLockstepChannel(hub: hub) } }
}

@MainActor
@Suite("박치기 축구 1:1 폰 — 아이폰 문 · 기기 글자 · 왕복 한 판 · 앱 내림 away · 다시 켬 K4", .serialized)
struct V1024SoccerDuelTests {
    /// 없으면: 폰이 맥 문(`bump_soccer_min_build`)을 물어 아이폰만 닫아 둔 서버에서도 1:1 이 열리고, 받은 신청 배지가 선다 —
    /// 그 폰은 서버 판을 못 두는 판(되돌리기 · 계약 §11)에 수락을 누른다.
    @Test("아이폰 문이 닫히면 받은 신청 · 배지 · 1:1 칸이 비고, 열리면 1건 — 맥 문은 한 번도 묻지 않는다")
    func iosDoorGatesInvites() async throws {
        let clock = SCClock()
        let server = SCServer(clock: clock)
        server.setIOSDoor(Int(Int32.max))
        let h = GamesHarness(label: "soccer-door")
        scWireHarness(h, server: server, clock: clock, hub: nil)
        await h.signIn()
        let duel = h.model.context.bumpSoccer
        // 맥 사람(B)이 폰 사람에게 신청을 보냈다.
        let (mac, _, macHost) = scStore(server: server, clock: clock, hub: nil, userID: scUserB, label: "door-mac", phone: false)
        await mac.refreshDoor(force: true)
        await mac.challenge(userID: GamesHarness.userID)
        #expect(mac.outgoing != nil, "맥 쪽 신청이 안 섰다")

        await duel.refreshDoor(force: true)
        await duel.loadLobby(users: true)
        await h.barrier()
        #expect(!duel.doorOpen && duel.visibleInvites.isEmpty, "닫힌 문인데 받은 신청이 보인다")
        #expect(h.games.badgeCount == 0 && !h.games.showsBumpSoccerDuel)
        #expect(h.games.showsBumpSoccerCard, "카드는 늘 선다(연습은 서버 없이 돈다)")

        server.setIOSDoor(1)
        await duel.refreshDoor(force: true)
        await duel.loadLobby(users: true)
        await h.barrier()
        #expect(duel.doorOpen && duel.visibleInvites.count == 1, "열린 문인데 받은 신청이 없다 — \(duel.visibleInvites.count)")
        // 〔12-12 내림〕 내린 동안은 문이 열려도 배지에 세지 않는다(`GamesTakedown`).
        #expect(h.games.badgeCount == (GamesTakedown.hides(GameBlockKey.bumpSoccer) ? 0 : 1) && h.games.showsBumpSoccerDuel)
        let row = try #require(duel.visibleInvites.first)
        // 받은 신청의 상대(peer)는 **보낸 사람**(맥 B — 가짜 서버 이름 '도전자')이다. 기기 글자는 그 사람 것('맥').
        #expect(GamesSoccerText.nameWithDevice(BumpSoccerDuelText.displayName(row.peer?.displayName), platform: row.peer?.platform) == "도전자 · 맥")

        #expect(!h.server.requests("bump_soccer_ios_min_build").isEmpty)
        #expect(h.server.requests("bump_soccer_min_build").isEmpty, "폰이 맥 문을 물었다")
        #expect(h.violations.isEmpty, "\(h.violations)")
        mac.reset()
        MobileStubURLProtocol.unregister(host: macHost)
        duel.reset()
        await h.tearDown()
    }

    /// 없으면: 기기 글자가 'mac' 으로 나가 상대 화면 사람 줄이 '콩이 · 맥' 이 된다 · 폰 엔진이 맥과 다른 판을 두면 최종 보고가 갈려 판이 무효 ·
    /// '골!' 을 예측 상태로 띄우면 되감기로 사라질 골을 보여 준다.
    @Test("폰(아이폰 배선) ↔ 맥 한 판: 신청 · 수락 · 준비에 ios · mac · 같은 최종 보고 둘 → 정산 · '골!' 은 확정 뒤 · 상대 기기 글자")
    func phoneAndMacSettleOneMatch() async throws {
        let clock = SCClock()
        let server = SCServer(clock: clock)
        let hub = MemoryLockstepHub()
        let net = SCDelivery(hub: hub, lag: 2)
        let (phone, _, phoneHost) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "rt-phone", phone: true)
        let (mac, _, macHost) = scStore(server: server, clock: clock, hub: hub, userID: scUserB, label: "rt-mac", phone: false)
        var finished = 0
        phone.onMatchFinished = { finished += 1 }
        try await scAcceptedPair(server, a: phone, b: mac)

        // 신청(폰) · 수락(맥)에 기기 글자.
        #expect((server.calls(scUserA, rpc: "bump_soccer_challenge").first?.args["p_platform"] as? String) == "ios")
        #expect((server.calls(scUserB, rpc: "bump_soccer_respond").first?.args["p_platform"] as? String) == "mac")
        #expect(!server.calls(scUserA, rpc: "bump_soccer_ios_min_build").isEmpty && server.calls(scUserA, rpc: "bump_soccer_min_build").isEmpty)
        #expect(!server.calls(scUserB, rpc: "bump_soccer_min_build").isEmpty && server.calls(scUserB, rpc: "bump_soccer_ios_min_build").isEmpty)

        var goalChecks = 0, earlyFlash = 0, predictedAhead = 0, sawCountdown = false
        // 폰은 차지 않는다(맥이 골을 넣게 — 골이 나야 '확정 뒤' 를 잰다). 둘 다 움직이고 뛰므로 되감기는 그대로 돈다.
        await scRun(server, clock, net, [phone, mac], steps: 30 * 60, kicks: [false, true], each: { _ in
            for s in [phone, mac] {
                guard let session = s.session else { continue }
                if s.screen == .countdown { sawCountdown = true }
                let p = session.engine, c = session.confirmedState
                if p.goalsL + p.goalsR > c.goalsL + c.goalsR { predictedAhead += 1 }
                if let g = s.goalFlash {
                    goalChecks += 1
                    if g.tick > session.confirmedTick { earlyFlash += 1 }
                }
            }
        }, until: { phone.match?.isFinished == true && mac.match?.isFinished == true })

        let m = try #require(server.snapshot().match)
        #expect(m.status == "finished" && ["goals", "time", "golden"].contains(m.endReason ?? ""), "\(m.status) · \(m.endReason ?? "-")")
        let readyPhone = server.calls(scUserA, rpc: "bump_soccer_report", kind: "ready")
        let readyMac = server.calls(scUserB, rpc: "bump_soccer_report", kind: "ready")
        #expect(readyPhone.count == 1 && (readyPhone.first?.args["p_platform"] as? String) == "ios", "폰 준비 보고의 기기 글자")
        #expect(readyMac.count == 1 && (readyMac.first?.args["p_platform"] as? String) == "mac")
        #expect(sawCountdown)
        let fp = try #require(phone.session?.final), fm = try #require(mac.session?.final)
        #expect(fp.fingerprint == fm.fingerprint && fp.endTick == fm.endTick && fp.chain == fm.chain, "두 엔진이 다른 판을 두었다")
        let goals = try #require(m.goals)
        #expect(goals.l + goals.r > 0, "골이 하나도 안 났다 — 시험 봇이 공을 못 찬다")
        #expect(goalChecks > 0 && earlyFlash == 0, "확정 전 골! — \(earlyFlash)/\(goalChecks)")
        #expect(predictedAhead > 0, "★ 기준선: 예측이 확정보다 앞선 골이 없었다 — 이 시험은 '확정 뒤에만'을 못 가른다")
        #expect(finished == 1)

        // 상대 기기 글자 — 판 사람 줄(폰 판 화면과 같은 함수).
        #expect(phone.match?.opponentPlatform == "mac" && mac.match?.opponentPlatform == "ios")
        let model = try #require(GamesSoccerMatchModel.duel(store: phone, now: clock.up, myName: "나", myCharacter: nil))
        #expect(model.left.name == "나 · 아이폰" && model.right.name == "받는사람 · 맥", "\(model.left.name) | \(model.right.name)")
        // 결과: 판돈 0 판 — 아래 줄 숨김 · 결과 단추(뜬 직후 잠김) · 결과 글 '판돈 없는 판 · 전적에 남아요'.
        #expect(model.footer == nil, "판돈 [0] 판에 판돈 줄이 섰다")
        guard case .result(let primary, let secondary, let unlocked, _) = model.controls else {
            Issue.record("결과 단추가 아니다 — \(model.controls)")
            return
        }
        #expect(primary == BumpSoccerDuelText.rematch && secondary == BumpSoccerDuelText.backToLobby && !unlocked)
        #expect(model.scene.result?.footnote == "판돈 없는 판 · 전적에 남아요")
        phone.reset()
        mac.reset()
        MobileStubURLProtocol.unregister(host: phoneHost)
        MobileStubURLProtocol.unregister(host: macHost)
    }

    /// 없으면: 폰 앱을 내려도 '잠깐 나감'(away)이 안 나가 상대는 하트비트 틈 4초가 지나도록 멈춘 판을 보고, 서버는 내린 시간을 늦게 센다 ·
    /// 수락한 판이 섰는데 화면을 안 쌓아 3-2-1 을 놓친다.
    // 〔12-12 내림〕 내린 동안은 GamesStore 배선이 이 게임을 잇지 않는다(`GamesTakedown` · `V1025NewThreeTakedownTests`) — 목록에서 빼면 이 시험이 다시 돈다.
    @Test("앱(진짜 배선)이 수락 → 판 화면을 쌓고 · 판 중 앱 내림 → away 보고 한 번 · 단추 놓음 (기준선: 내리기 전엔 away 0)",
          .enabled(if: !GamesTakedown.hides(GameBlockKey.bumpSoccer)))
    func backgroundReportsAway() async throws {
        let clock = SCClock()
        let server = SCServer(clock: clock)
        let hub = MemoryLockstepHub()
        let net = SCDelivery(hub: hub, lag: 0)
        let h = GamesHarness(label: "soccer-away")
        scWireHarness(h, server: server, clock: clock, hub: hub)
        await h.signIn()
        let phone = h.model.context.bumpSoccer
        let router = h.model.context.router
        let (mac, _, macHost) = scStore(server: server, clock: clock, hub: hub, userID: scUserB, label: "away-mac", phone: false)
        await mac.refreshDoor(force: true)
        await mac.challenge(userID: GamesHarness.userID)
        await phone.refreshDoor(force: true)
        await phone.loadLobby(users: true)
        // 로그인이 띄운 로비 읽기가 아직 나는 중이면 위 부름은 '한 번 더'만 적고 돌아온다(lobbyInFlight) — 문 시험과 같이 끝까지 기다린다.
        await h.barrier()
        let invite = try #require(phone.visibleInvites.first, "폰에 받은 신청이 없다")
        #expect(router.path(for: .games).isEmpty)
        await phone.respond(matchID: invite.matchId, accept: true)
        await h.barrier()
        #expect(router.selectedTab == .games && router.path(for: .games).count == 1, "판이 섰는데 화면을 안 쌓았다")
        #expect((server.calls(GamesHarness.userID, rpc: "bump_soccer_respond").first?.args["p_platform"] as? String) == "ios")
        // 화면이 섰다(앱이 판 화면에서 부르는 문) → 창 보임 → 준비.
        h.games.bumpSoccerScreenDidAppear()
        mac.isWindowVisible = true
        mac.handleSignal()
        await scWait("맥 판") { mac.match != nil }
        for step in 0..<(30 * 8) {
            phone.tick(); mac.tick(); net.step()
            await scSettle(server, [phone, mac])
            if phone.screen == .playing && mac.screen == .playing { break }
            _ = step
            clock.advance(1.0 / 30)
        }
        #expect(phone.screen == .playing, "판까지 못 갔다 — \(phone.screen)")
        h.games.setSoccerButton(.left, pressed: true)
        #expect(!phone.heldLeftKeys.isEmpty, "손가락 ◀ 가 코어에 안 닿았다")
        #expect(server.calls(GamesHarness.userID, rpc: "bump_soccer_report", kind: "away").isEmpty, "★ 기준선: 내리기 전에 away 가 나갔다")

        h.model.sceneDidEnterBackground()
        await scSettle(server, [phone, mac])
        await h.barrier()
        let aways = server.calls(GamesHarness.userID, rpc: "bump_soccer_report", kind: "away")
        #expect(aways.count == 1, "앱 내림 away 보고 — \(aways.count)")
        #expect(phone.heldLeftKeys.isEmpty && h.games.soccerHeldButtons.isEmpty, "내린 뒤에도 ◀ 가 눌려 있다")
        #expect(phone.match?.isFinished == false, "앱 내림은 기권이 아니다")
        #expect(server.calls(GamesHarness.userID, rpc: "bump_soccer_resign").isEmpty)
        #expect(h.violations.isEmpty, "\(h.violations)")
        phone.reset()
        mac.reset()
        MobileStubURLProtocol.unregister(host: macHost)
        await h.tearDown()
    }

    /// 〔GGL v2 · 12-11〕 연습(컴퓨터 상대)은 그룹이 막지 않는다(대표 #d_HrSigZXx2cNw) — 내 그룹이 박치기 축구 · 모든 게임을 막아도 연습이 선다.
    @Test("앱(진짜 배선) 연습: 내 그룹이 박치기 축구를 막아도 연습이 선다 (기준선: 막힘 없이도 선다)")
    func practiceNotLockedByGroup() async throws {
        let h = GamesHarness(label: "soccer-lock")
        await h.signIn()
        let duel = h.model.context.bumpSoccer
        let practice = h.games.soccerPractice
        // 〔1.0.25 GGL〕 앱 조립이 넣은 고리가 있어야 한다(다른 1:1 스토어와 같은 고리) — 막힘 값만 시험 값으로 바꿔 끼운다.
        let appHook = duel.gameBlockHook
        #expect(appHook != nil && appHook === h.model.gomoku.gameBlockHook, "박치기 스토어에 앱 고리가 없다")
        let blocks = SCBox(GameBlocks.none)
        duel.gameBlockHook = GameBlockHook(blocks: { blocks.value })
        practice.start(.normal)
        #expect(practice.run != nil, "★ 기준선: 막힘 없이도 연습이 안 선다")
        practice.quit()
        for keys in [[GameBlockKey.bumpSoccer], [GameBlockKey.all]] {
            blocks.value = GameBlocks.of(switchOn: true, groups: [GameBlocks.Group(name: "소마", keys: keys)])
            #expect(blocks.value.any, "전제: 막힘 값이 섰다")
            practice.start(.normal)
            #expect(practice.run != nil, "그룹이 막았다고 연습(컴퓨터 상대)이 안 섰다: \(keys)")
            practice.quit()
        }
        duel.gameBlockHook = appHook
        #expect(h.violations.isEmpty, "\(h.violations)")
        await h.tearDown()
    }

    /// 12-07 K4: 판 상태 없이 다시 켰는데 내 최종 보고가 서버에 있으면 기권하지 않고 결과를 기다린다 · 점수판은 0:0 · 1:00 이 아니라 '—'.
    /// ★ 기준선: 같은 자리에서 최종 보고가 없으면 기권(lost_state)이 나간다.
    @Test("다시 켠 폰 — 내 final 이 서버에 있으면 기권 없이 '결과 확인 중' · 점수판 '—' · 기권 꺼짐 (기준선: final 없으면 lost_state)")
    func relaunchAfterFinalWaits() async throws {
        for withFinal in [true, false] {
            let (server, clock, hub, _, a, b) = try await scPlayingPair("k4-\(withFinal)", phoneA: true)
            a.reset()
            clock.advance(6)
            if withFinal { server.markFinal(scUserA) }
            let (revived, _, host) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "k4r-\(withFinal)", phone: true)
            await revived.refreshDoor(force: true)
            await revived.loadLobby(users: true)
            if !withFinal { await scWait("기권 lost_state") { !server.calls(scUserA, rpc: "bump_soccer_resign").isEmpty } }
            await scSettle(server, [revived])
            let resigns = server.calls(scUserA, rpc: "bump_soccer_resign")
            if withFinal {
                #expect(resigns.isEmpty, "내 final 이 있는데 기권했다")
                let match = try #require(revived.match)
                #expect(match.meFinalSent && !match.isFinished && revived.session == nil)
                #expect(!revived.canResign, "결과만 기다리는 판에 기권 단추가 켜져 있다")
                let scene = GamesSoccerMatchModel.duelScene(store: revived, now: clock.up)
                #expect(scene.scoreUnknown, "점수판이 0:0 · 1:00 을 말한다")
                let model = try #require(GamesSoccerMatchModel.duel(store: revived, now: clock.up, myName: "나", myCharacter: nil))
                #expect(model.controls == .buttons(enabled: false))
                guard case .waiting(let line, _) = model.cover else {
                    Issue.record("가림이 결과 기다림이 아니다 — \(model.cover)")
                    continue
                }
                #expect(line == BumpSoccerDuelText.waitingLine(match), "\(line)")
            } else {
                #expect(resigns.count == 1 && (resigns.first?.args["p_reason"] as? String) == "lost_state", "★ 기준선: final 없이 다시 켜면 기권")
            }
            revived.reset()
            b.reset()
            MobileStubURLProtocol.unregister(host: host)
        }
    }
}
