#if DEBUG
import CheckCore
import Foundation

/// 〔12-21 · 손가락 시험 훑기〕 XCUITest 가 읽는 게임 엿보기 한 줄(DEBUG 전용 · 출시 판에 없다 — 파일 통째가 `#if DEBUG`).
///
/// 폰 탱크 1:1 이 안 움직인 고장(12-21)은 손가락 길(화면 → GamesStore → 코어)을 한 번도 지나지 않은 시험들 사이로 빠졌다. 그래서 오늘 두 폰에 열린
/// 다른 게임(언덕 묘기 코스 혼자 · 윷놀이 · 줄다리기)도 **실제 손가락 터치**로 조작을 다 써 보는데, 시험이 "손가락이 엔진까지 닿았나"를 읽을 자리가 화면에
/// 없다(페달 밝힘은 누르는 동안만 · 윷 말 자리는 그림). 이 한 줄이 그 값을 글로 내놓는다. 실행 인자 `-AingCheckTouchProbe YES` 일 때만 서고
/// (출시 전 화면 캡처 장면에는 안 선다), 손가락을 받지 않는다. 값을 읽기만 한다 — 게임 상태를 바꾸지 않는다.
package enum MobileDemoGamesTouchProbe {
    package static let flag = "-AingCheckTouchProbe"

    /// 실행 인자에 깃발이 있는가(값은 YES 하나만 받는다).
    package static func isOn(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard let i = arguments.firstIndex(of: flag), arguments.indices.contains(i + 1) else { return false }
        return arguments[i + 1].uppercased() == "YES"
    }

    /// 언덕(혼자): 엔진이 한 번이라도 가속 · 브레이크를 쥐었나(누르는 동안은 시험이 화면을 못 읽는다 — 뗀 뒤에도 남는 OR 기록).
    @MainActor private static var hillGasEver = false
    @MainActor private static var hillBrakeEver = false
    /// 언덕: 지금까지 본 차 자리 중 가장 오른쪽 · 가장 왼쪽(cm) — 브레이크로 뒤로 갔는지를 뗀 뒤에 가른다.
    @MainActor private static var hillMinXcm: Int64?
    /// 언덕: 지금까지 본 차체 각(도)의 최소 · 최대.
    @MainActor private static var hillMinDeg: Int64?
    @MainActor private static var hillMaxDeg: Int64?
    /// 줄다리기: 지금까지 받은 누름(판이 바뀌어도 센다) · 마지막으로 본 판 번호와 그 판의 누름 수.
    @MainActor private static var tugPressesEver = 0
    @MainActor private static var tugLastRound = 0
    @MainActor private static var tugLastCount = 0

    /// 지금 보이는 게임의 엿보기 한 줄. 게임마다 머리 글(`mg=` · `yut=` · `tug=`)로 시작하는 토막을 잇는다.
    @MainActor
    package static func line(_ store: GamesStore) -> String {
        var parts: [String] = []
        if let c = store.miniGames.controller, c.kind == .hill {
            let g = c.hill
            let car = g.car
            // 자리는 출발점 기준(cm) — `max` 와 같은 축이다(가장 멀리 간 자리).
            let xcm = ((car.cx - car.originX) * 100) >> 24
            let maxcm = ((car.maxX - car.originX) * 100) >> 24
            // 각: 한 바퀴 2^24 → 도(반시계 +), −180 … 180 으로.
            var deg = (car.a * 360) >> 24
            deg = ((deg % 360) + 540) % 360 - 180
            if g.gasHeld { hillGasEver = true }
            if g.brakeHeld { hillBrakeEver = true }
            if g.phase == .running {
                hillMinXcm = min(hillMinXcm ?? xcm, xcm)
                hillMinDeg = min(hillMinDeg ?? deg, deg)
                hillMaxDeg = max(hillMaxDeg ?? deg, deg)
            }
            parts.append("mg=hill phase=\(g.phase) x=\(xcm) max=\(maxcm) deg=\(deg) gas=\(g.gasHeld ? 1 : 0) brake=\(g.brakeHeld ? 1 : 0)"
                + " gasEver=\(hillGasEver ? 1 : 0) brakeEver=\(hillBrakeEver ? 1 : 0) minX=\(hillMinXcm ?? 0)"
                + " minDeg=\(hillMinDeg ?? 0) maxDeg=\(hillMaxDeg ?? 0) air=\(car.airborne ? 1 : 0)"
                + " score=\(g.score) fuel=\(g.fuelPermille) frozen=\(c.isFrozen ? 1 : 0) end=\(g.endReason.map { "\($0)" } ?? "-")")
        }
        if store.isYutScreenVisible, let table = store.yut.table {
            let game = table.game
            let mySide = table.mySide ?? 0
            func positions(_ side: Int) -> String {
                guard game.pieces.indices.contains(side) else { return "-" }
                return game.pieces[side].map { String($0.pos) }.joined(separator: ",")
            }
            let pending = game.pending.map(\.name).joined(separator: ",")
            parts.append("yut=\(table.isPractice ? "practice" : "match") phase=\(game.phase) turn=\(table.isMyTurn ? "me" : "op")"
                + " pending=\(pending.isEmpty ? "-" : pending) legal=\(table.legal.count) mine=\(positions(mySide))"
                + " op=\(positions(1 - mySide)) busy=\(store.yut.isWorking ? 1 : 0)"
                + " win=\(game.winnerSide.map { $0 == mySide ? "me" : "op" } ?? "-")")
        }
        if store.isTugScreenVisible {
            let tug = store.tug
            let shot = tug.snapshot(at: tug.uptime())
            let round = shot.roundNo
            let count = tug.pressLog.presses.count
            if round != tugLastRound {
                tugLastRound = round
                tugLastCount = 0
            }
            if count > tugLastCount { tugPressesEver += count - tugLastCount }
            tugLastCount = count
            let hits = shot.beatGrades.filter { $0 != .miss }.count
            parts.append("tug=\(tug.match?.isPractice == true ? "practice" : "match") screen=\(shot.screen) round=\(round)"
                + " wins=\(shot.myRoundWins):\(shot.opponentRoundWins) pos=\(shot.position) presses=\(count) pressesEver=\(tugPressesEver)"
                + " hits=\(hits)/\(shot.beatGrades.count) break=\(shot.isRoundBreak ? 1 : 0)"
                + " finished=\(tug.match?.isFinished == true ? (tug.match?.outcome.map { "\($0)" } ?? "-") : "-")")
        }
        return parts.isEmpty ? "none" : parts.joined(separator: " | ")
    }
}

#if os(iOS)
import SwiftUI

/// 게임 탭 위 엿보기 한 줄(손가락을 받지 않는다). 깃발이 없으면 아무것도 더하지 않는다. 0.1초마다 다시 쓴다.
struct GamesTouchProbeOverlay: ViewModifier {
    let store: GamesStore

    func body(content: Content) -> some View {
        if MobileDemoGamesTouchProbe.isOn() {
            // 왼쪽 위(뒤로 단추 자리 · 시험은 누르지 않는다) — 조작 단추 · 판과 겹치지 않게 좁게.
            content.overlay(alignment: .topLeading) {
                TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                    let line = MobileDemoGamesTouchProbe.line(store)
                    Text(line)
                        .font(.system(size: 6, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(12)
                        .frame(width: 150, alignment: .leading)
                        .accessibilityIdentifier("games-touch-probe")
                        .accessibilityLabel(line)
                }
                .allowsHitTesting(false)
            }
        } else {
            content
        }
    }
}
#endif
#endif
