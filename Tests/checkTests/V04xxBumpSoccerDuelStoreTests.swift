import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// 아잉 박치기 축구 1:1 스토어 · 문구 · 와이어 · 핑 · 키 · 그룹 게임 막기 — 결과로 잰다(같은 가짜 서버 · 가상 시계).

@MainActor
private func bssPlayingPair(_ label: String, lag: Int = 0, liveTicks: Int = 7_200)
    async throws -> (BSDServer, BSDClock, MemoryLockstepHub, BSDDelivery, BumpSoccerDuelStore, BumpSoccerDuelStore, String, String) {
    let clock = BSDClock()
    let server = BSDServer(clock: clock, liveTicks: liveTicks)
    let hub = MemoryLockstepHub()
    let net = BSDDelivery(hub: hub, lag: lag)
    let (a, _, hostA) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "\(label)a")
    let (b, _, hostB) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "\(label)b")
    try await bsdAcceptedPair(server, a: a, b: b)
    for _ in 0..<(30 * 8) {
        a.tick(); b.tick(); net.step()
        await bsdSettle(server, [a, b])
        if a.screen == .playing && b.screen == .playing { break }
        clock.advance(1.0 / 30)
    }
    #expect(a.screen == .playing && b.screen == .playing, "판까지 못 갔다 — \(a.screen)")
    return (server, clock, hub, net, a, b, hostA, hostB)
}

@MainActor
@Suite("박치기 축구 1:1 스토어 — 문 · 멎은 보고 · 채널 · 다른 기기 · 잃은 판 · 잠금 · 키", .serialized)
struct V04xxBumpSoccerDuelStoreTests {
    /// 없으면(언덕 bb540cd4): 서버 문이 닫혀 사이드바 1:1 칸은 숨었는데 팝오버 배너 · 메뉴바 점 · 말풍선만 남는다.
    @Test("문이 닫혀 있으면(min_build > 이 앱) 받은 신청 표면이 비고 · 로비 1:1 칸도 닫힘 — 열리면 1건 · 차단한 사람은 걷음")
    func closedDoorHidesInvites() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserA, label: "door-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserB, label: "door-b")
        await a.refreshDoor(force: true)
        await a.challenge(userID: bsdUserB)
        b.appBuild = { 0 }
        await b.refreshDoor(force: true)
        await b.loadLobby(users: true)
        #expect(!b.doorOpen && (b.lobby?.me?.incoming?.count ?? 0) == 1, "로비에는 받은 신청이 왔다")
        #expect(b.visibleInvites.isEmpty && !b.hasIncomingInvite, "문이 닫혔는데 받은 신청 표면이 남았다")
        BumpSoccerDuelSlot.isOpen = { [weak b] in b?.doorOpen ?? false }
        defer { BumpSoccerDuelSlot.isOpen = { false } }
        #expect(!BumpSoccerDuelSlot.isOpen())
        // ★ 기준선: 같은 로비 · 문만 연다.
        b.appBuild = { 1 }
        await b.refreshDoor(force: true)
        #expect(b.doorOpen && b.visibleInvites.count == 1 && b.hasIncomingInvite && BumpSoccerDuelSlot.isOpen())
        b.hiddenPeerIDs = [bsdUserA]
        #expect(b.visibleInvites.isEmpty, "차단한 사람의 신청은 걷는다")
    }

    /// 없으면: 반쯤 열린 연결 하나가 하트비트를 막아(요청 한도 15초) 남은 쪽이 15초 자리 비움 패를 받는다 · 늦게 온 옛 답이
    /// 새로 낸 보고의 '나가 있음' 표를 지워 보고가 둘씩 겹친다.
    @Test("나가 있는 하트비트가 3초 넘게 답이 없으면 놓고 새로 낸다 — 2.9초엔 안 놓음 · 늦게 온 옛 답은 새 보고 표를 안 지운다")
    func stalledReportIsReleasedAfterThreeSeconds() async throws {
        let (server, clock, _, _, a, b, hostA, _) = try await bssPlayingPair("stall")
        // A 의 다음 두 보고를 실제 시간으로 붙든다(첫째 1초 · 둘째 2.5초 — 망이 멎은 흉내).
        let delays = BSDBox<[Double]>([1.0, 2.5])
        GomokuStubProtocol.register(host: hostA) { [server] rpc, body, _ in
            guard var reply = server.handle(caller: bsdUserA, rpc: rpc, body: body) else { return nil }
            if rpc == "bump_soccer_report" {
                let queue = delays.value
                if let first = queue.first {
                    reply.delay = first
                    delays.value = Array(queue.dropFirst())
                }
            }
            return reply
        }
        let before = server.calls(bsdUserA, rpc: "bump_soccer_report", kind: "beat").count
        let started = Date()
        clock.advance(3.1)
        a.tick()
        #expect(a.reportInFlight)
        try await Task.sleep(for: .milliseconds(40))
        clock.advance(2.9)
        a.tick()
        #expect(a.reportInFlight && server.calls(bsdUserA, rpc: "bump_soccer_report", kind: "beat").count == before + 1,
                "★ 기준선: 2.9초엔 놓지 않는다")
        clock.advance(0.2)
        a.tick()
        try await Task.sleep(for: .milliseconds(40))
        let sent = server.calls(bsdUserA, rpc: "bump_soccer_report", kind: "beat")
        #expect(sent.count == before + 2, "멎은 보고를 놓고 새로 냈어야 한다 — \(sent.count - before)")
        let seqs = sent.suffix(2).map { ($0.args["p_seq"] as? Int) ?? 0 }
        #expect(seqs.count == 2 && seqs[1] > seqs[0], "새 보고는 새 seq — \(seqs)")
        // 첫 답(1초)이 온 뒤 · 둘째 답(2.5초) 전: 새 보고는 아직 나가 있어야 한다.
        try await Task.sleep(for: .seconds(max(0, 1.6 - Date().timeIntervalSince(started))))
        #expect(a.reportInFlight, "늦게 온 옛 답이 새 보고의 '나가 있음' 표를 지웠다")
        try await Task.sleep(for: .seconds(max(0, 3.2 - Date().timeIntervalSince(started))))
        #expect(!a.reportInFlight, "새 보고 답이 왔는데 표가 남았다")
        a.reset()
        b.reset()
    }

    /// 없으면(계약 §5): 입력 채널 스위치를 끈 뒤에도 앱이 채널을 붙든 채 장을 보낸다 · 켜도 다시 안 붙는다.
    @Test("state.frames 가 null 이면 입력 채널을 닫고 · 다시 오면 연다")
    func nullFramesClosesTheChannel() async throws {
        let (server, _, _, _, a, b, _, _) = try await bssPlayingPair("frames")
        let channel = try #require(a.channel as? MemoryLockstepChannel)
        #expect(channel.isJoined && a.frameTopicOpen != nil && a.framesJoined)
        server.setFramesOff(true)
        await a.refreshState()
        #expect(!channel.isJoined && a.frameTopicOpen == nil && !a.framesJoined, "frames null 인데 채널이 열려 있다")
        #expect(a.curtainIsMine, "채널이 끊긴 동안 가림막은 '내 연결'")
        server.setFramesOff(false)
        await a.refreshState()
        #expect(channel.isJoined && a.framesJoined && !a.curtainIsMine, "frames 가 다시 왔는데 안 붙었다")
        a.reset()
        b.reset()
    }

    /// 없으면: 같은 계정의 다른 기기 판을 이 기기가 같이 굴려 장 · 보고를 낸다(서버가 other_device 로 막고 판이 꼬인다).
    @Test("my_device other: 세션 · 채널 · 보고 없음 · 화면 '기다림' · 창이 보일 때만 2초마다 state")
    func otherDeviceWatchesOnly() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        server.setOtherDevice([bsdUserA])
        let hub = MemoryLockstepHub()
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserA, label: "od-a")
        let (b, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "od-b")
        try await bsdAcceptedPair(server, a: a, b: b)
        #expect(a.match?.otherDevice == true && a.channel == nil && a.session == nil && a.screen == .waiting && !a.holdsActivity)
        await bsdSettle(server, [a])
        let base = server.calls(bsdUserA, rpc: "bump_soccer_state").count
        for _ in 0..<(30 * 5) {
            a.tick()
            await bsdSettle(server, [a])
            clock.advance(1.0 / 30)
        }
        let visiblePolls = server.calls(bsdUserA, rpc: "bump_soccer_state").count - base
        #expect((2...3).contains(visiblePolls), "창이 보이면 2초마다 — \(visiblePolls)")
        #expect(server.calls(bsdUserA, rpc: "bump_soccer_report").isEmpty, "다른 기기 판에 보고를 냈다")
        #expect(!a.takesKeys)
        a.windowDidHide()
        let hiddenBase = server.calls(bsdUserA, rpc: "bump_soccer_state").count
        for _ in 0..<(30 * 5) {
            a.tick()
            await bsdSettle(server, [a])
            clock.advance(1.0 / 30)
        }
        #expect(server.calls(bsdUserA, rpc: "bump_soccer_state").count == hiddenBase, "★ 기준선: 창이 안 보이면 묻지 않는다")
        a.reset()
        b.reset()
    }

    /// 없으면(계약 §6-9): 판 도중 다시 켠 앱이 걸음 0 부터 다시 굴려 상대와 어긋난 채 멈추고, 판이 무효(void_stalled)로 다툼 줄이 남는다.
    @Test("판 도중 다시 켠 앱(시작 5초 넘음 · 세션 없음) → 곧바로 기권 lost_state · 문구 '앱이 다시 켜져 이번 판은 졌어요' — 5초 안이면 안 함")
    func restartedAppResignsLostState() async throws {
        let (server, clock, hub, _, a, b, _, _) = try await bssPlayingPair("lost")
        // 시작 직후 — 여유 안: 새로 켠 B 는 판을 다시 잡는다(기권 없음).
        let (early, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "lost-early")
        await early.refreshDoor(force: true)
        await early.loadLobby(users: true)
        await bsdSettle(server, [early])
        #expect(server.calls(bsdUserB, rpc: "bump_soccer_resign").isEmpty, "★ 기준선: 시작 5초 안은 기권하지 않는다")
        #expect(early.session != nil)
        early.reset()
        clock.advance(6)
        let (revived, _, _) = bsdStore(server: server, clock: clock, hub: hub, userID: bsdUserB, label: "lost-late")
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        await bsdWait("기권 lost_state") { !server.calls(bsdUserB, rpc: "bump_soccer_resign").isEmpty }
        await bsdSettle(server, [revived])
        let resigns = server.calls(bsdUserB, rpc: "bump_soccer_resign")
        #expect(resigns.count == 1 && (resigns.first?.args["p_reason"] as? String) == "lost_state")
        await revived.refreshState()
        let m = try #require(revived.match)
        #expect(m.isFinished && m.outcome == .loss && m.endReason == .resign && revived.session == nil)
        #expect(BumpSoccerDuelStage.scene(store: revived, now: clock.up).result?.reason == "앱이 다시 켜져 이번 판은 졌어요")
        a.reset()
        b.reset()
        revived.reset()
    }

    /// 없으면: 그룹이 막아 둔 게임을 연습 입구가 그대로 연다 · 상대 문구에 상대 그룹 이름이 샌다.
    @Test("그룹 게임 막기(GGL 고리): 막힘 값에 bump_soccer → 연습 잠금 + 한 줄 까닭(그룹 이름) · 다른 게임 키 · 고리 없음 · 꺼짐은 열림 · 상대 막힘엔 이름 없음",
          .gomokuDefaultsCleanup)
    func groupGameBlockLocksPractice() throws {
        let store = BumpSoccerDuelStore()
        #expect(store.practiceLockReason == nil)
        let rows = BSDBox<[GroupBlockedGame]>([])
        let switchOn = BSDBox(true)
        store.gameBlockHook = GameBlockHook(blocks: { GameBlocks.of(switchOn: switchOn.value, rows: rows.value) })
        #expect(store.practiceLockReason == nil, "막힘이 없는데 잠갔다")
        rows.value = [GroupBlockedGame(key: "hill_duel", teamIds: ["t1"], teamNames: ["소마"])]
        #expect(store.practiceLockReason == nil, "다른 게임 키로 잠그면 안 된다")
        rows.value = [GroupBlockedGame(key: "bump_soccer", teamIds: ["t1"], teamNames: ["소마"])]
        #expect(store.practiceLockReason == "소마 그룹이 막아 둔 게임이에요")
        rows.value = [GroupBlockedGame(key: "bump_soccer", teamIds: ["t1", "t2"], teamNames: ["소마", nil])]
        #expect(store.practiceLockReason == "소마 그룹 외 1곳이 막아 둔 게임이에요")
        rows.value = [GroupBlockedGame(key: "bump_soccer", teamIds: ["t1"], teamNames: [nil])]
        #expect(store.practiceLockReason == "내 그룹이 막아 둔 게임이에요")
        switchOn.value = false
        #expect(store.practiceLockReason == nil, "스위치가 꺼졌는데 잠갔다")
        switchOn.value = true

        let model = BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("bss-lock"))
        model.lockReason = { [store] in store.practiceLockReason }
        model.start(.normal)
        #expect(model.run == nil && model.screen == .lobby, "잠긴 연습이 열렸다")
        model.lockReason = { nil }
        model.start(.normal)
        #expect(model.run != nil && model.screen == .match, "★ 기준선: 잠금이 없으면 연다")
        model.quit()

        // 서버 상태 → 문구: 글표는 이름 없는 공용 글(내 그룹 이름은 스토어 고리가 붙인다) · 상대 쪽은 이름 없이.
        #expect(BumpSoccerDuelText.status(.gameBlocked) == "내 그룹이 막아 둔 게임이에요")
        #expect(BumpSoccerDuelText.status(.targetGameBlocked) == "상대가 이 게임을 할 수 없어요")
        // 대기방: room_gone + reason(박치기 축구 몫 거절은 방이 그대로 열림 · host_ 는 닫힘).
        #expect(BumpSoccerDuelText.roomGoneReason("server_busy") == BumpSoccerDuelText.serverBusy)
        #expect(BumpSoccerDuelText.roomGoneReason("game_blocked") == GameBlockText.blockedFallback)
        #expect(BumpSoccerDuelText.roomGoneReason("target_game_blocked") == "상대가 이 게임을 할 수 없어요")
        #expect(BumpSoccerDuelText.roomGoneReason("host_left") == nil && BumpSoccerDuelText.roomGoneClosesRoom("host_left"))
        #expect(!BumpSoccerDuelText.roomGoneClosesRoom("dispute_hold") && BumpSoccerDuelText.roomGoneClosesRoom(nil))
        // 사람 줄: 막힌 사람은 이름 없이 '이 게임 못 함'(GGL 공용 글) · 신청 단추 꺼짐.
        let blocked = BumpSoccerDuelUserRow(id: "x", capable: true, gameBlocked: true)
        #expect(BumpSoccerDuelLobbyColumn.tag(for: blocked) == "이 게임 못 함" && !blocked.canBeChallenged)
        #expect(BumpSoccerDuelUserRow(id: "y", capable: true).canBeChallenged)
    }

    /// 없으면: 서버가 game_blocked 로 거절해도 앱이 '지금은 신청할 수 없어요' 같은 엉뚱한 줄을 띄우거나 상대 그룹 이름을 흘린다.
    @Test("신청 거절 game_blocked → 내 그룹 이름 한 줄 + team_mine 다시 읽기 · target_game_blocked → 이름 없는 상대 줄 (가짜 서버 왕복)")
    func challengeRefusedByGroupBlock() async throws {
        let clock = BSDClock()
        let server = BSDServer(clock: clock)
        let (a, _, _) = bsdStore(server: server, clock: clock, hub: nil, userID: bsdUserA, label: "gb")
        let rereads = BSDBox(0)
        a.gameBlockHook = GameBlockHook(
            blocks: { GameBlocks.of(switchOn: true, rows: [GroupBlockedGame(key: "bump_soccer", teamIds: ["t1"], teamNames: ["소마"])]) },
            onRefusal: { rereads.value += 1 })
        await a.refreshDoor(force: true)
        server.setChallengeRefusal("game_blocked")
        await a.challenge(userID: bsdUserB)
        #expect(a.notice == "소마 그룹이 막아 둔 게임이에요", "\(a.notice ?? "nil")")
        #expect(rereads.value == 1, "game_blocked 거절인데 그룹 목록을 다시 읽지 않았다")
        server.setChallengeRefusal("target_game_blocked")
        await a.challenge(userID: bsdUserB)
        #expect(a.notice == "상대가 이 게임을 할 수 없어요", "\(a.notice ?? "nil")")
        #expect(rereads.value == 1, "상대 막힘에 내 그룹 목록을 다시 읽었다")
        #expect(!(a.notice ?? "").contains("소마"), "상대 문구에 그룹 이름이 샜다")
        // ★ 기준선: 막힘이 없으면 신청이 선다.
        server.setChallengeRefusal(nil)
        await a.challenge(userID: bsdUserB)
        #expect(a.outgoing != nil && a.notice == nil)
        a.reset()
    }

    /// 없으면: 대기방에서 축구 몫 거절(server_busy · game_blocked …)을 '방이 닫혔어요'로 읽어 열린 방 줄을 지운다.
    @Test("대기방 참가: room_gone + server_busy → 까닭 줄 · 방 줄 그대로 / host_left → '방이 닫혔어요' · 줄 지움 / game_blocked → 내 그룹 줄")
    func roomJoinReadsRoomGoneReason() async throws {
        let room = DuelRoom(id: "r-bump-1", game: .bumpSoccer, stake: 0, createdMs: 0)
        let script = DRScript()
        script.on("duel_room_join", DuelRoomsResponse(status: .roomGone, reason: "server_busy"),
                  DuelRoomsResponse(status: .roomGone, reason: "host_left"), DuelRoomsResponse(status: .gameBlocked),
                  DuelRoomsResponse(status: .roomGone, reason: "game_blocked"))
        // 목록 다시 읽기는 실패(모르는 상태)로 둔다 — 줄이 남았는지가 참가 처리만의 결과가 되게.
        script.on("duel_rooms_list", DuelRoomsResponse(status: .unknown))
        let store = DuelRoomStore(service: script)
        store.gameBlockHook = GameBlockHook(blocks: {
            GameBlocks.of(switchOn: true, rows: [GroupBlockedGame(key: "bump_soccer", teamIds: ["t1"], teamNames: ["소마"])])
        })
        store.rooms[.bumpSoccer] = [room]
        await store.join(room)
        #expect(store.notice == BumpSoccerDuelText.serverBusy && store.rooms(for: .bumpSoccer).count == 1,
                "축구 몫 거절인데 방 줄을 지웠다 · \(store.notice ?? "nil")")
        await store.join(room)
        #expect(store.notice == DuelRoomText.notice(.roomGone) && store.rooms(for: .bumpSoccer).isEmpty,
                "★ 기준선: host_ 사유면 방이 닫혔다")
        store.rooms[.bumpSoccer] = [room]
        await store.join(room)
        #expect(store.notice == "소마 그룹이 막아 둔 게임이에요")
        // 축구 몫 거절로 온 game_blocked(room_gone + reason)도 같은 고리 — 내 그룹 줄 · 방 줄은 그대로.
        store.rooms[.bumpSoccer] = [room]
        await store.join(room)
        #expect(store.notice == "소마 그룹이 막아 둔 게임이에요" && store.rooms(for: .bumpSoccer).count == 1,
                "room_gone + game_blocked 가 고리를 지나지 않았다 · \(store.notice ?? "nil")")
    }

    /// 없으면: 1:1 판에서 키가 연습 모델로 새거나(판 밖 판이 움직임), 판이 서기 전 · 끝난 뒤에도 키가 판을 움직인다.
    @Test("키: 판 중이면 화면 방향 그대로 스토어 걸쇠로 · 수식키 · 키 창 잃음이면 놓음 · 판이 서기 전엔 안 받음 · 자리 R 이면 엔진 입력이 뒤집힘", .gomokuDefaultsCleanup)
    func keysRouteToTheDuel() async throws {
        let (_, _, _, _, a, b, _, _) = try await bssPlayingPair("keys")
        #expect(a.takesKeys)
        a.apply(.press(.left, keyCode: 123))
        #expect(a.latch.heldLeft && a.heldLeftKeys == [123])
        a.apply(.press(.left, keyCode: 0))
        a.apply(.release(.left, keyCode: 123))
        #expect(a.latch.heldLeft, "← 를 놓아도 A 가 눌려 있으면 왼쪽이다")
        a.apply(.press(.escape, keyCode: 53))
        #expect(a.match?.isFinished == false && a.latch.heldLeft, "esc 는 1:1 에서 아무것도 안 한다")
        let model = BumpSoccerPracticeModel(defaults: GomokuTestDefaults.make("bss-keys"))
        BumpSoccerKeys.receive(.modifiers(releasesHeld: true), eventWindow: nil, gameWindow: nil, model: model, duel: a)
        #expect(!a.latch.heldLeft && a.heldLeftKeys.isEmpty, "⌘ 가 눌리면 이동 키를 놓는다")
        a.apply(.press(.right, keyCode: 2))
        a.apply(.press(.kick, keyCode: 49))
        #expect(a.latch.heldRight && a.latch.pendingKick)
        a.releaseKeys()
        #expect(!a.latch.heldRight && a.heldRightKeys.isEmpty && !a.latch.pendingKick)
        // A 는 오른쪽 자리 — 화면 오른쪽(→)은 엔진 왼쪽으로 뒤집힌다(내가 늘 화면 왼쪽).
        let seat = try #require(a.match?.seat)
        #expect(seat == .right)
        let input = seat.engineInput(screenLeft: false, screenRight: true, jump: false, kick: false)
        #expect(input.left && !input.right)
        // ★ 기준선: 판이 서기 전(판 없음) 스토어는 누름을 받지 않는다.
        let none = BumpSoccerDuelStore()
        none.apply(.press(.left, keyCode: 123))
        none.apply(.press(.kick, keyCode: 49))
        #expect(!none.takesKeys && !none.latch.heldLeft && !none.latch.pendingKick)
        a.reset()
        b.reset()
    }

    /// 없으면: 판 끝에 누르던 손이 [로비로]를 바로 눌러 결과를 못 본다 · 계정을 바꿔도 앞 계정의 판 · 신청 · 채널이 남는다.
    @Test("결과 단추는 뜬 뒤 1초 · reset 은 판 · 로비 · 문 · 채널을 비운다")
    func resultLockAndReset() async throws {
        let (server, clock, _, net, a, b, _, _) = try await bssPlayingPair("reset", liveTicks: 240)
        for _ in 0..<(30 * 20) {
            a.tick(); b.tick(); net.step()
            await bsdSettle(server, [a, b])
            if a.match?.isFinished == true { break }
            clock.advance(1.0 / 30)
        }
        #expect(a.match?.isFinished == true)
        #expect(!a.leaveResult() && a.match != nil, "뜬 직후엔 [로비로]를 버린다")
        clock.advance(1.05)
        #expect(a.acceptsResultButton)
        let channel = a.channel as? MemoryLockstepChannel
        a.reset()
        #expect(a.match == nil && a.session == nil && a.lobby == nil && !a.doorOpen && a.visibleInvites.isEmpty)
        #expect(channel?.isJoined != true && a.frameTopicOpen == nil)
        #expect(!a.holdsActivity)
        b.reset()
    }

    @Test("와이어: 계약 §5 견본 state 를 읽는다 · 보고 몸(닫힘 · 왕복 자르기) 글자 · 토픽 거름")
    func wireDecodesAndEncodes() throws {
        let json = """
        {"status":"ok","state":{"match_id":"5ccee000-0000-4000-8000-00000000b0b0","status":"active","stake":0,"mode":"group","seed":20261207,
         "left_user":"0000000b-0000-4000-8000-00000000000b","my_seat":"R","engine_version":1,"net_protocol":1,
         "rules":{"tick_hz":120,"live_ticks":7200,"golden_ticks":3600,"win_goals":5,"intro_ticks":60,"golden_reset":true,"cap_seconds":180},
         "net":{"input_delay":5,"edge_delay":9,"rollback_max":20,"send_hz":30,"heartbeat_ms":3000,"report_floor_ms":250,"final_grace_ms":10000,
                "away_budget_ms":15000,"stall_ms":15000,"slow_link_rtt_ms":300},
         "server_now_ms":1800000000000,"accepted_at_ms":1799999990000,"ready_deadline_ms":1800000020000,"start_at_ms":1800000003000,
         "cap_at_ms":1800000183000,"finished_at_ms":null,"countdown_ms":3000,"slow_link":null,"slow_link_ok":false,
         "me":{"id":"0000000a-0000-4000-8000-00000000000a","display_name":"도전자","avatar_url":null,"character":"fox","platform":"mac",
               "ready":true,"seq":3,"away_ms":0,"away_left_ms":15000,"final_sent":false},
         "opponent":{"id":"0000000b-0000-4000-8000-00000000000b","display_name":"받는사람","avatar_url":null,"character":"aing",
               "platform":"ios","ready":true,"seq":2,"away_ms":4000,"away_left_ms":11000,"final_sent":false},
         "result":null,"winner":null,"end_reason":null,"end_note":null,"goals_l":null,"goals_r":null,"my_device":"this",
         "frames":{"on":true,"topic":"ls:bump_soccer:5ccee000-0000-4000-8000-00000000b0b0","event":"in","send_hz":30},"ruby_balance":50}}
        """
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let response = try decoder.decode(BumpSoccerDuelActionResponse.self, from: Data(json.utf8))
        let state = try #require(response.state)
        #expect(response.status == .ok)
        #expect(state.seat(myID: bsdUserA) == .right && state.isActive && !state.isOtherDevice && state.versionsMatchApp)
        #expect(state.rules?.engineRules != nil && state.net?.lockstepConfig != nil)
        #expect(state.frames?.activeTopic == "ls:bump_soccer:5ccee000-0000-4000-8000-00000000b0b0")
        #expect(state.opponent?.awayLeftMs == 11_000)
        #expect(BumpSoccerDuelMatch(id: "x").awayBudgetSeconds == 15)
        // 꼬리 쌍점 · 대문자 · 다른 게임 · 다른 이벤트 · 꺼짐은 열지 않는다(계약 §7).
        for bad in ["ls:bump_soccer:5ccee000-0000-4000-8000-00000000b0b0:", "ls:bump_soccer:5CCEE000-0000-4000-8000-00000000B0B0",
                    "ls:tank:5ccee000-0000-4000-8000-00000000b0b0"] {
            #expect(BumpSoccerDuelFrames(on: true, topic: bad, event: "in").activeTopic == nil, "\(bad) 를 열었다")
        }
        #expect(BumpSoccerDuelFrames(on: true, topic: "ls:bump_soccer:5ccee000-0000-4000-8000-00000000b0b0", event: "x").activeTopic == nil)
        #expect(BumpSoccerDuelFrames(on: false, topic: "ls:bump_soccer:5ccee000-0000-4000-8000-00000000b0b0").activeTopic == nil)
        // 모르는 상태 글자에도 죽지 않는다.
        let weird = try decoder.decode(BumpSoccerDuelActionResponse.self, from: Data(#"{"status":"brand_new"}"#.utf8))
        #expect(weird.status == .unknown)

        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        let beat = BumpSoccerDuelReportRequest(pMatchId: "m", pSeq: 9, pKind: .beat,
                                               pRtClose: BumpSoccerDuelRTClose(code: 1006, atMs: 5, reason: "closed"))
        let text = String(decoding: try encoder.encode(beat), as: UTF8.self)
        #expect(text.contains("\"p_kind\":\"beat\"") && text.contains("\"p_seq\":9"), "\(text)")
        #expect(text.contains("\"p_rt_close\":{") && text.contains("\"at_ms\":5") && text.contains("\"code\":1006"), "\(text)")
        #expect(!text.contains("p_rtt_ms") && !text.contains("p_final") && !text.contains("p_platform"), "하트비트에 준비 칸을 실었다 — \(text)")
        let ready = BumpSoccerDuelReportRequest(pMatchId: "m", pSeq: 1, pKind: .ready, pRttMs: 90_000, pPlatform: "mac")
        let readyText = String(decoding: try encoder.encode(ready), as: UTF8.self)
        #expect(readyText.contains("\"p_rtt_ms\":60000") && readyText.contains("\"p_platform\":\"mac\""), "\(readyText)")
        #expect(BumpSoccerDuelWire.engineVersion == 1 && BumpSoccerDuelWire.netProtocol == 1)
    }

    /// 없으면: 핑을 세션 장으로 넣어 판이 흔들리거나, 상대가 들고 있던 시간을 빼지 않아 왕복을 부풀려 느린 연결로 잘못 막는다.
    @Test("핑: 받은 끝 [0,0] 장만 핑 · 메아리에서 상대가 든 시간을 빼 p90 · 10개 전엔 기다림 · 상대가 보인 뒤 8초면 모인 것으로(없으면 8000)")
    func pingerMeasuresRoundTrip() throws {
        func measure(dropHold: Bool) -> (rtt: Int64?, readyAt: Double?) {
            var a = LockstepPinger(side: 0), b = LockstepPinger(side: 1)
            var ab: [(at: Double, f: LockstepWireFrame)] = [], ba: [(at: Double, f: LockstepWireFrame)] = []
            let oneWay = 0.06
            var now = 0.0
            var readyAt: Double?
            while now < 4 {
                if let f = a.next(now: now) { ab.append((now + oneWay, f)) }
                if var f = b.next(now: now) {
                    if dropHold { f.holdMs = 0 }
                    ba.append((now + oneWay, f))
                }
                while let first = ab.first, first.at <= now { b.receive(first.f, now: now); ab.removeFirst() }
                while let first = ba.first, first.at <= now { a.receive(first.f, now: now); ba.removeFirst() }
                if readyAt == nil, a.readyRTT(now: now) != nil { readyAt = now }
                now += 0.005
            }
            return (a.readyRTT(now: now), readyAt)
        }
        let honest = measure(dropHold: false)
        let rtt = try #require(honest.rtt)
        #expect(rtt >= 115 && rtt <= 135, "왕복 120ms 언저리여야 한다(상대가 든 시간을 뺌) — \(rtt)")
        #expect((honest.readyAt ?? 99) < 1.6, "10개를 모으는 데 \(honest.readyAt ?? -1)초")
        // ★ 기준선: 든 시간을 빼지 않으면(메아리 h 를 0 으로) 왕복이 커진다.
        let lazy = measure(dropHold: true)
        #expect((lazy.rtt ?? 0) > rtt + 30, "기준선이 갈리지 않는다 — \(lazy.rtt ?? 0) · \(rtt)")
        var fresh = LockstepPinger(side: 0)
        let first = fresh.next(now: 0)
        let ping = try #require(first)
        #expect(LockstepPinger.isPing(ping))
        let session = LockstepWireFrame(side: 0, seq: 1, cur: 0, lead10: 0, echo: -1, holdMs: 0, acks: [4, 8],
                                        held: LockstepWireRun(start: 1, values: []), edge: LockstepWireRun(start: 1, values: []))
        #expect(!LockstepPinger.isPing(session), "세션 장(받은 끝 ≥ D)을 핑으로 읽었다")
        // 참을성(12-08): 시계는 상대 핑을 처음 받은 때 연다 — 상대가 안 보이면 몇 초가 지나도 준비를 안 낸다(nil). 상대 핑을 받고
        // 메아리가 없으면 그로부터 8초에 `fallbackRTTMs`(8000 — 느린 연결 문턱 300 위, 12-07 K5)로 낸다 · 그 전엔 nil.
        var lonely = LockstepPinger(side: 0)
        _ = lonely.next(now: 100)
        #expect(lonely.readyRTT(now: 108) == nil && lonely.readyRTT(now: 119.9) == nil, "상대가 안 보이는데 참을성 시계가 흘렀다")
        var late = LockstepPinger(side: 1)
        let lateFirst = late.next(now: 120)
        let latePing = try #require(lateFirst)
        lonely.receive(latePing, now: 120)
        #expect(lonely.startedAt == 120)
        #expect(lonely.readyRTT(now: 127.9) == nil && lonely.readyRTT(now: 128) == LockstepPinger.fallbackRTTMs)
    }
}
