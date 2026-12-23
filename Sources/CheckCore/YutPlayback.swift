import Foundation

// 아잉 윷놀이 **재생기** — 판이 바뀐 일(던지기 · 말 옮기기)을 한 번에 하나씩 보여 준다(대표 12-22: "컴퓨터가 윷 굴릴때 윷결과 나오는거까지
// 모션 다 돌지도 않았는데 바로 다음 행동으로 넘어가버려").
// 전에는 컴퓨터가 0.9초마다 다음 걸음을 뒀고(던지기는 멈추는 데만 1.25초 · 결과 읽기까지 2.95초), 화면은 새 상태가 오면 하던 움직임을 버렸다.
// 이제 화면은 이 재생기의 `shown` · `playing` 만 그리고, 스토어는 `isIdle` 이 되어야 다음 걸음(컴퓨터 · 줄 선 상대 걸음)을 시작한다.
//  · 움직임은 (지금 − startedAt) 의 함수이고 끝나는 때(`YutPlaying.end`)도 같은 시계로 잰다 — 어림 시간이 따로 없다.
//  · 화면을 떠났다 오면(`restart`) 하던 움직임을 처음부터 다시 보여 준다. '움직임 줄이기'면 날아가는 구간을 건너뛰고 결과만 읽을 시간을 둔다.
// 순수 값이라 시계 없이 시험한다(`V1030YutPlaybackTests`). 안드로이드 `YutPlayback.kt` 가 같은 규칙이다.

/// 지금 보여 주는 움직임 하나.
package nonisolated struct YutPlaying: Equatable, Sendable {
    package let event: GamesYutEvent
    /// 움직임의 0초(움직임 줄이기면 결과가 나온 때부터 시작하도록 앞당겨진다).
    package let startedAt: Date
    package let serial: Int
    package let reducesMotion: Bool

    /// 0초부터 다 끝나는 때까지(결과 읽는 시간 포함).
    package var end: Double {
        reducesMotion ? max(event.duration, event.settled + YutPlayback.reducedReadSeconds) : event.duration
    }

    package func elapsed(now: Date) -> Double { max(0, now.timeIntervalSince(startedAt)) }
    /// 윷이 다 멈췄다 · 말이 다 갔다(뒤에는 결과를 읽는 시간만 남았다).
    package func isSettled(now: Date) -> Bool { elapsed(now: now) >= event.settled - Self.epsilon }
    package func isOver(now: Date) -> Bool { elapsed(now: now) >= end - Self.epsilon }
    /// 시각 뺄셈의 자릿수 오차 — 끝난 때에 정확히 물었는데 한 박자 더 돌지 않게.
    private static let epsilon = 1e-6
}

extension GamesYutEvent {
    /// 움직임 자체가 끝나는 때 — 이 앞에서는 아무도(나도) 다음 행동을 못 한다.
    package var settled: Double {
        switch self {
        case .thrown: GamesYutThrowMotion.landed
        case .moved(let m): m.duration
        }
    }
}

package nonisolated struct YutPlayback: Equatable, Sendable {
    /// 움직임 줄이기에서 결과를 읽는 최소 시간.
    package static let reducedReadSeconds: Double = 0.8
    /// 1:1 에서 밀린 재생에 쓰는 최대 시간 — 넘으면 오래된 걸음부터 움직임 없이 지나간다(내 15초를 지킨다).
    package static let onlineBacklogSeconds: Double = 8

    /// 화면이 그릴 판(지금 움직임의 **뒤** 상태 — 움직이는 말은 말판이 따로 그린다).
    package private(set) var shown: YutTable?
    package private(set) var playing: YutPlaying?
    private var queue: [YutTable] = []
    private var serial = 0
    package var reducesMotion = false

    package init() {}

    /// 다 보여 줬다 — 다음 걸음을 시작해도 된다.
    package var isIdle: Bool { playing == nil && queue.isEmpty }
    /// 줄까지 합친 마지막 판.
    package var target: YutTable? { queue.last ?? shown }

    /// 움직임 없이 바로 이 판으로.
    package mutating func reset(to table: YutTable?) {
        shown = table
        playing = nil
        queue = []
    }

    /// 새 걸음들(차례대로). 같은 상태면 움직임 없이 곁 값(남은 시간 · 자리 비움)만 갈아 끼운다.
    /// 방금 것이 **내 행동**이고 앞 움직임이 멈춘 뒤라면 읽는 시간을 끊고 바로 시작한다 — 내가 이미 읽고 눌렀다.
    package mutating func push(_ tables: [YutTable], now: Date) {
        for table in tables {
            guard let last = target, last.matchID == table.matchID else { reset(to: table); continue }
            if last.game == table.game {
                if queue.isEmpty { shown = table } else { queue[queue.count - 1] = table }
                continue
            }
            if last.isMyTurn, queue.isEmpty, playing?.isSettled(now: now) == true { playing = nil }
            queue.append(table)
        }
        if playing == nil { startNext(now: now) }
        trimBacklog(now: now)
    }

    /// 끝난 움직임을 걷고 줄의 다음 것을 시작한다. 아직이면 아무 일도 없다.
    package mutating func advance(now: Date) {
        guard let playing, playing.isOver(now: now) else { return }
        self.playing = nil
        startNext(now: now)
    }

    /// 내가 말을 골랐다 = 결과를 이미 읽었다 — 멈춘 윷가락이 바로 비키고 결과 글만 짧게 사라진다(갈 곳을 가리지 않게). 도는 중이면 아무 일도 없다.
    package mutating func finishReading(now: Date) {
        guard let playing, case .thrown = playing.event, playing.isSettled(now: now) else { return }
        let skipTo = GamesYutThrowMotion.labelEnd - 0.2
        guard playing.elapsed(now: now) < skipTo else { return }
        self.playing = YutPlaying(event: playing.event, startedAt: now.addingTimeInterval(-skipTo), serial: playing.serial,
                                  reducesMotion: playing.reducesMotion)
    }

    /// 지금 움직임이 끝나기까지 남은 초(움직임이 없으면 nil).
    package func secondsLeft(now: Date) -> Double? {
        playing.map { max(0, $0.end - $0.elapsed(now: now)) }
    }

    /// 화면을 떠났다 왔다 — 하던 움직임을 처음부터 다시.
    package mutating func restart(now: Date) {
        guard let playing else { startNext(now: now); return }
        self.playing = play(playing.event, now: now)
        trimBacklog(now: now)
    }

    /// 내가 지금 누를 수 있나 — 줄이 비었고 움직임이 멈췄을 때.
    package func acceptsInput(now: Date) -> Bool {
        queue.isEmpty && (playing?.isSettled(now: now) ?? true)
    }

    private mutating func play(_ event: GamesYutEvent, now: Date) -> YutPlaying {
        serial += 1
        let skip = reducesMotion ? event.settled : 0
        return YutPlaying(event: event, startedAt: now.addingTimeInterval(-skip), serial: serial, reducesMotion: reducesMotion)
    }

    private mutating func startNext(now: Date) {
        while !queue.isEmpty {
            let next = queue.removeFirst()
            let event = shown.flatMap { GamesYutEvent.diff(before: $0.game, after: next.game) }
            shown = next
            if let event {
                playing = play(event, now: now)
                return
            }
        }
    }

    private mutating func trimBacklog(now: Date) {
        guard let last = target, !last.isPractice else { return }
        // 지금 보여 주는 움직임은 끊지 않는다 — 줄에서 가장 오래된 걸음만 다음 걸음에 합친다.
        while queue.count > 1, backlogSeconds(now: now) > Self.onlineBacklogSeconds { queue.removeFirst() }
    }

    private func backlogSeconds(now: Date) -> Double {
        var total = secondsLeft(now: now) ?? 0
        var before = shown?.game
        for table in queue {
            if let b = before, let e = GamesYutEvent.diff(before: b, after: table.game) { total += e.duration }
            before = table.game
        }
        return total
    }

    // MARK: 서버 판 — 사건으로 한 걸음씩

    /// 서버 state 하나에 여러 걸음(상대의 던지기 + 옮기기)이 같이 오면 사건으로 사이 판을 되살린다. 규칙 엔진으로 다시 두어 끝 모양이
    /// 서버와 같을 때만 쓰고, 다르면(사건이 모자람 · 시간 초과 정리 등) 서버 판 하나로 간다.
    package static func steps(from base: YutTable, to final: YutTable, events: [YutEvent], after seq: Int) -> [YutTable] {
        guard base.matchID == final.matchID, base.game != final.game else { return [final] }
        var game = base.game
        var frames: [YutTable] = []
        for event in events.sorted(by: { $0.seq < $1.seq }) where event.seq > seq {
            guard let result = event.pub?.result.flatMap(YutThrow.init(rawValue:)) else { continue }
            switch event.kind {
            case "throw":
                guard game.applyThrow(result) else { return [final] }
            case "move":
                guard let piece = event.pub?.piece, game.applyMove(result: result, piece: piece) != nil else { return [final] }
            default: continue
            }
            var frame = final
            frame.game = game
            frame.legal = []
            frame.isVoid = false
            frame.ranks = [:]
            frame.dueAtMs = nil
            frames.append(frame)
        }
        guard let last = frames.last, last.game.pieces == final.game.pieces, last.game.pending == final.game.pending else { return [final] }
        if last.game.turnSeat == final.game.turnSeat, last.game.phase == final.game.phase {
            frames[frames.count - 1] = final
        } else {
            frames.append(final)
        }
        return frames
    }
}
