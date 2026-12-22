import Foundation
import Testing
@testable import CheckCore

// 대표 12-22: "컴퓨터가 윷 굴릴때 윷결과 나오는거까지 모션 다 돌지도 않았는데 바로 다음 행동으로 넘어가버려".
// 재생기 · 스토어가 움직임 하나를 끝까지 보여 준 뒤에만 다음 행동을 시작하는지 잰다. 고침을 되돌리면(고정 0.9초 박자) 빨강이다.
@MainActor
@Suite("1.0.30 윷놀이 재생 — 움직임이 끝나야 다음 행동")
struct V1030YutPlaybackTests {
    /// 화면이 본 것: 움직임이 시작된 때 · 다음 움직임이 시작된 때.
    private struct Seen { var event: GamesYutEvent; var start: Date; var end: Double }

    private func table(_ game: YutGameState, id: String = "m-1", practice: Bool = false, mySeat: Int = 0) -> YutTable {
        YutTable(matchID: id, isPractice: practice, game: game, seatNames: ["나", "상대"], mySeat: mySeat,
                 legal: game.turnSeat == mySeat ? game.legalMoves() : [])
    }

    @Test("줄 세운 걸음은 앞 움직임의 끝(결과 읽는 시간까지)에만 넘어간다 — 1ms 앞에서도 안 넘어간다")
    func queuedStepWaitsForTheEnd() throws {
        var g = YutGameState(setup: YutSetup(players: 2), firstSeat: 1)
        var p = YutPlayback()
        let t0 = Date(timeIntervalSince1970: 1_000)
        p.push([table(g)], now: t0)
        #expect(p.isIdle)
        g.applyThrow(.mo); let a = table(g)
        g.applyThrow(.geol); let b = table(g)
        p.push([a, b], now: t0)
        #expect(p.playing?.event == .thrown(.mo))
        let end = GamesYutThrowMotion.labelEnd
        p.advance(now: t0.addingTimeInterval(end - 0.001))
        #expect(p.playing?.event == .thrown(.mo) && p.shown == a, "결과를 읽기 전에 넘어갔다")
        #expect(!p.acceptsInput(now: t0.addingTimeInterval(end)))
        p.advance(now: t0.addingTimeInterval(end))
        #expect(p.playing?.event == .thrown(.geol) && p.shown == b)
        p.advance(now: t0.addingTimeInterval(end * 2))
        #expect(p.isIdle)
    }

    @Test("내가 던진 뒤엔 윷이 멈추기 전에는 못 누르고, 멈추면 읽는 시간을 끊고 바로 둘 수 있다")
    func myOwnActionCutsOnlyTheReadingTail() {
        var g = YutGameState(setup: YutSetup(players: 2), firstSeat: 0)
        var p = YutPlayback()
        let t0 = Date(timeIntervalSince1970: 1_000)
        p.push([table(g)], now: t0)
        g.applyThrow(.geol)
        p.push([table(g)], now: t0)
        #expect(!p.acceptsInput(now: t0.addingTimeInterval(GamesYutThrowMotion.landed - 0.01)))
        let settled = t0.addingTimeInterval(GamesYutThrowMotion.landed + 0.01)
        #expect(p.acceptsInput(now: settled))
        g.applyMove(result: .geol, piece: 0)
        p.push([table(g)], now: settled)
        guard case .moved = p.playing?.event else { Issue.record("내 옮기기가 바로 시작하지 않았다"); return }
        #expect(p.playing?.startedAt == settled)
    }

    @Test("멈춘 뒤 말을 고르면 윷가락이 바로 비킨다(0.05초 안) · 도는 중에는 아무 일도 없고 · 옮기는 움직임은 안 건드린다")
    func pickingAPieceClearsTheSticks() throws {
        var g = YutGameState(setup: YutSetup(players: 2), firstSeat: 0)
        g.pieces[0][0] = YutPiece(pos: 8)
        var p = YutPlayback()
        let t0 = Date(timeIntervalSince1970: 1_000)
        p.push([table(g)], now: t0)
        g.applyThrow(.geol)
        p.push([table(g)], now: t0)
        func sticks(_ now: Date) -> Double {
            guard let playing = p.playing else { return 0 }
            return GamesYutThrowMotion.stick(0, at: playing.elapsed(now: now), flat: true).opacity
        }
        let flying = t0.addingTimeInterval(0.6)
        let before = p
        p.finishReading(now: flying)
        #expect(p == before, "도는 중인데 걷었다")
        let settled = t0.addingTimeInterval(GamesYutThrowMotion.landed + 0.05)
        #expect(sticks(settled) == 1)
        let serial = p.playing?.serial
        p.finishReading(now: settled)
        #expect(sticks(settled.addingTimeInterval(0.05)) == 0 && p.acceptsInput(now: settled) && p.playing?.serial == serial)
        #expect(GamesYutPickRule.newPieceOpacity(event: p.playing?.event, elapsed: p.playing!.elapsed(now: settled)) > 0.8, "새 말도 바로 선다")
        p.advance(now: settled.addingTimeInterval(0.21))
        #expect(p.isIdle)
        g.applyMove(result: .geol, piece: 0)
        p.push([table(g)], now: settled.addingTimeInterval(1))
        let moving = p
        p.finishReading(now: settled.addingTimeInterval(1 + (p.playing?.event.settled ?? 0) + 0.01))
        #expect(p == moving)
    }

    @Test("움직임 줄이기: 날아가는 구간 없이 결과부터, 그래도 읽을 시간은 남긴다")
    func reducedMotionKeepsReadingTime() throws {
        var g = YutGameState(setup: YutSetup(players: 2), firstSeat: 1)
        var p = YutPlayback()
        p.reducesMotion = true
        let t0 = Date(timeIntervalSince1970: 1_000)
        p.push([table(g)], now: t0)
        g.applyThrow(.do_)
        p.push([table(g)], now: t0)
        let playing = try #require(p.playing)
        #expect(playing.isSettled(now: t0))
        #expect(try #require(p.secondsLeft(now: t0)) >= YutPlayback.reducedReadSeconds)
        g.applyMove(result: .do_, piece: 0)
        p.push([table(g)], now: t0)
        p.advance(now: t0.addingTimeInterval(playing.end))
        #expect(try #require(p.secondsLeft(now: p.playing!.startedAt.addingTimeInterval(p.playing!.event.settled))) >= YutPlayback.reducedReadSeconds - 1e-6)
    }

    @Test("서버 판: 상대의 모 · 걸 · 옮기기 둘이 한 번에 와도 네 걸음으로 나눠 보여 준다 · 내 legal 은 마지막에만")
    func serverBurstIsReplayedStepByStep() throws {
        let base = YutGameState(setup: YutSetup(players: 2), firstSeat: 1)
        var g = base
        let script: [(String, YutThrow, Int?)] = [("throw", .mo, nil), ("throw", .geol, nil), ("move", .geol, 0), ("move", .mo, 1)]
        var events: [YutEvent] = []
        for (i, s) in script.enumerated() {
            let done = s.0 == "throw" ? g.applyThrow(s.1) : g.applyMove(result: s.1, piece: s.2!) != nil
            #expect(done)
            events.append(YutEvent(seq: 11 + i, kind: s.0, seatNo: 1, pub: YutEventPub(result: s.1.rawValue, piece: s.2)))
        }
        #expect(g.turnSeat == 0)
        let steps = YutPlayback.steps(from: table(base), to: table(g), events: [YutEvent(seq: 10, kind: "throw", pub: YutEventPub(result: 1))] + events, after: 10)
        #expect(steps.count == 4 && steps.last?.game == g)
        #expect(steps.dropLast().allSatisfy { $0.legal.isEmpty })
        var kinds: [String] = []
        for (a, b) in zip([table(base)] + steps, steps) {
            switch GamesYutEvent.diff(before: a.game, after: b.game) {
            case .thrown(let t): kinds.append(t.name)
            case .moved: kinds.append("옮김")
            case nil: kinds.append("없음")
            }
        }
        #expect(kinds == ["모", "걸", "옮김", "옮김"])
        // 사건이 모자라면 서버 판 하나로.
        #expect(YutPlayback.steps(from: table(base), to: table(g), events: Array(events.dropFirst()), after: 10).count == 1)
    }

    @Test("진짜 스토어: 컴퓨터가 모 · 개를 던지고 옮기는 동안 앞 움직임이 끝나기 전에 시작한 걸음이 하나도 없다")
    func computerNeverStartsBeforeTheMotionEnds() async throws {
        let store = YutStore()
        // 벽시계가 멈춰 있어도(데모 앱 · 기기 시각을 뒤로 돌림) 움직임은 끝나고 판이 이어져야 한다 — 12-22 시뮬레이터에서 선 판.
        store.clock = { Date(timeIntervalSince1970: 1_000) }
        // 자리 뽑기 1(컴퓨터 먼저) → 모(15) → 개(4) → 그다음은 도.
        var rolls = [1, 15, 4]
        store.practiceRoll = { rolls.isEmpty ? 1 : rolls.removeFirst() }
        store.windowDidShow()
        store.startPractice()
        var seen: [Seen] = []
        let limit = Date().addingTimeInterval(25)
        while Date() < limit {
            if let p = store.playing, seen.last?.start != p.startedAt { seen.append(Seen(event: p.event, start: p.startedAt, end: p.end)) }
            if store.table?.isMyTurn == true, store.playing == nil { break }
            try await Task.sleep(for: .milliseconds(4))
        }
        store.windowDidClose(byUser: false)
        #expect(seen.count == 4, "본 움직임: \(seen.map(\.event))")
        #expect(seen.first?.event == .thrown(.mo))
        for (a, b) in zip(seen, seen.dropFirst()) {
            #expect(b.start.timeIntervalSince(a.start) >= a.end, "앞 움직임 \(a.event) 이 끝나기 전에 다음이 시작했다")
        }
    }

    @Test("앱을 나갔다 오면: 나간 동안 컴퓨터가 안 두고, 돌아오면 하던 던지기를 처음부터 다시 보여 준 뒤 이어 간다")
    func leavingTheAppRestartsTheMotion() async throws {
        let store = YutStore()
        var rolls = [1, 12]
        store.practiceRoll = { rolls.isEmpty ? 1 : rolls.removeFirst() }
        store.windowDidShow()
        store.startPractice()
        while store.playing == nil { try await Task.sleep(for: .milliseconds(5)) }
        let first = try #require(store.playing)
        try await Task.sleep(for: .milliseconds(500))
        store.windowOcclusionDidChange(visible: false)
        let frozen = try #require(store.practice).game
        try await Task.sleep(for: .seconds(4))
        #expect(store.practice?.game == frozen, "나가 있는 동안 컴퓨터가 뒀다")
        let back = store.playNow
        store.windowOcclusionDidChange(visible: true)
        let again = try #require(store.playing)
        #expect(again.event == first.event && again.serial != first.serial)
        #expect(again.startedAt >= back, "하던 던지기를 처음부터 다시 보여 주지 않았다")
        // 멈추지 않는다: 이어서 컴퓨터가 옮기고 내 차례가 온다.
        let limit = Date().addingTimeInterval(15)
        while store.table?.isMyTurn != true, Date() < limit { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.table?.isMyTurn == true)
        store.windowDidClose(byUser: false)
    }

    @Test("이긴 마지막 말이 나가는 동안에는 결과를 덮지 않는다")
    func resultWaitsForTheLastPiece() async throws {
        let store = YutStore()
        store.windowDidShow()
        store.practiceRoll = { 0 }
        store.startPractice()
        var g = YutGameState(setup: YutSetup(players: 2), firstSeat: 0)
        g.pieces[0] = [YutPiece(pos: YutBoard.out), YutPiece(pos: YutBoard.out), YutPiece(pos: YutBoard.out), YutPiece(pos: 19)]
        g.phase = .moving; g.pending = [.geol]; g.throwsLeft = 0
        store.practice?.game = g
        store.playback.reset(to: store.actualTable)
        let move = try #require(g.legalMoves().first)
        await store.choose(move)
        #expect(store.table?.isFinished == true)
        #expect(!store.showsResult, "말이 나가기 전에 결과가 덮였다")
        try await Task.sleep(for: .seconds(2))
        #expect(store.showsResult)
        store.windowDidClose(byUser: false)
    }
}
