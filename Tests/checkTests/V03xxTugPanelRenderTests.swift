import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 줄다리기 창 렌더(대표에게 보여 줄 그림 + 최소한의 픽셀 확인). 그림은 CHECK_SNAPSHOT_DIR/tug/ 에 남는다.
// 로비는 `Fixtures/tug-rpc/*.json`(서버 초안을 하네스에 올려 받은 원문), 판 화면은 고정한 한 장(`TugSnapshot`)으로 그린다.

private let trrFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/tug-rpc")

private func trrDecode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(contentsOf: trrFolder.appendingPathComponent("\(name).json")))
}

private struct TRRError: Error {}

@MainActor
private final class TRRHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(userID: String) {
        let host = "tug-render-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { _, _, _ in nil }
        service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw TRRError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum TRRRetention { static var hosts: [TRRHost] = [] }

@MainActor
private func trrStore(userID: String = "00000000-0000-4000-8000-000000000002") -> TugStore {
    let host = TRRHost(userID: userID)
    TRRRetention.hosts.append(host)
    let store = TugStore()
    store.attach(host: host)
    store.loopStepSeconds = 3_600
    store.makeFrameChannel = { nil }
    return store
}

@MainActor
private func trrBitmap(_ store: TugStore, shot: TugSnapshot? = nil, scheme: ColorScheme = .dark) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(TugPanel(store: store, fixedSnapshot: shot, clipsListInsteadOfScroll: true).fixedSize()
                                                    .environment(\.colorScheme, scheme),
                                                scale: 2) else {
        throw TRRError()
    }
    return bitmap
}

/// 리본 · 위 막대 점 색(빨강 — 12-11 새 디자인) 픽셀이 화면 가운데에서 몇 픽셀 오른쪽(+) · 왼쪽(−)에 있는가 — 줄 자리가 그림에 맞게 서는지.
private func trrRibbonOffset(_ bitmap: NSBitmapImageRep, fromY: Int = 0) -> Double? {
    var xs: [Int] = []
    for y in stride(from: fromY, to: bitmap.pixelsHigh, by: 2) {
        for x in stride(from: 0, to: bitmap.pixelsWide, by: 2) {
            guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            if c.redComponent > 0.75 && c.greenComponent < 0.35 && c.blueComponent < 0.38 && c.redComponent - c.greenComponent > 0.45 { xs.append(x) }
        }
    }
    guard !xs.isEmpty else { return nil }
    return Double(xs.reduce(0, +)) / Double(xs.count) - Double(bitmap.pixelsWide) / 2
}

private func trrShot(_ screen: TugScreen, position: Int = 0, countdown: Double? = nil, remaining: Int? = nil, closeness: Double = 0,
                     grade: TugRules.Grade? = nil, my: Int = 0, op: Int = 0, waiting: Bool = false) -> TugSnapshot {
    TugSnapshot(screen: screen, countdown: countdown, elapsedMs: nil, remainingSeconds: remaining, beatIndex: nil,
                beatCloseness: closeness, position: position, lastGrade: grade, lastGradeBeat: nil, myPower: my, opponentPower: op,
                waitingForResult: waiting)
}

@MainActor
@Suite("아잉 줄다리기 화면 렌더", .serialized)
struct V03xxTugPanelRenderTests {
    @Test("로비 · 카운트다운 · 판 중(내 쪽 · 상대 쪽) · 결과 · 연습 결과 — 그림을 남기고 리본 자리를 본다")
    func renders() throws {
        let sub = "tug"
        // ① 로비(받은 신청 · 신청할 사람 · 순위 · 판돈 · 연습).
        let lobbyStore = trrStore()
        lobbyStore.lobby = try trrDecode(TugLobbyResponse.self, "lobby")
        lobbyStore.ranking = try trrDecode(TugRankingResponse.self, "ranking")
        let lobby = try trrBitmap(lobbyStore)
        MiniGameSnapshots.save(lobby, name: "1-lobby.png", sub: sub)
        // 0.4.7 대기창(#d_OXH1glyynva3): 로비는 공용 820×600 — 판 화면만 판 크기(760×560).
        #expect(lobby.pixelsWide == Int(DuelLobbyLayout.contentSize.width * 2) && lobby.pixelsHigh == Int(DuelLobbyLayout.contentSize.height * 2))
        // 새 로비는 맨 위 그림 띠에 게임 칸 그림(밧줄 · 리본)이 선다 — 띠 아래(머리 52 + 여백 + 띠 132)부터 판 리본을 찾는다.
        let belowBand = Int((DuelLobbyLayout.headerHeight + DuelLobbyLayout.sectionTop + DuelLobbyLayout.bandHeight + 10) * 2)
        #expect(trrRibbonOffset(lobby, fromY: belowBand) == nil, "로비에 리본이 그려졌다")

        // 판 하나(서버 판 — 신청을 받아 수락한 쪽).
        let matchStore = trrStore()
        matchStore.applyState(try #require(try trrDecode(TugActionResponse.self, "report_countdown").state))
        // ② 카운트다운.
        MiniGameSnapshots.save(try trrBitmap(matchStore, shot: trrShot(.countdown, countdown: 2.4)), name: "2-countdown.png", sub: sub)
        // ③ 판 중 — 내가 끌어오는 중(리본이 내 쪽 = 왼쪽).
        let pulling = try trrBitmap(matchStore, shot: trrShot(.playing, position: 9, remaining: 11, closeness: 0.9, grade: .great,
                                                                my: 31, op: 22))
        MiniGameSnapshots.save(pulling, name: "3-playing-winning.png", sub: sub)
        let left = try #require(trrRibbonOffset(pulling))
        // ④ 판 중 — 끌려가는 중(리본이 상대 쪽 = 오른쪽) · 미끄러짐.
        let losing = try trrBitmap(matchStore, shot: trrShot(.playing, position: -6, remaining: 4, closeness: 0.2, grade: .slip,
                                                               my: 40, op: 46))
        MiniGameSnapshots.save(losing, name: "4-playing-losing.png", sub: sub)
        let right = try #require(trrRibbonOffset(losing))
        #expect(left < -40 && right > 40, "리본이 줄 자리를 따라 서지 않는다(왼쪽 \(left) · 오른쪽 \(right))")

        // ⑤ 결과(서버 원문 — 끝까지 끌려간 쪽).
        let finished = trrStore()
        finished.applyState(try #require(try trrDecode(TugActionResponse.self, "state_finished_loser").state))
        #expect(finished.match?.outcome == .loss && finished.match?.rubyDelta == -3)
        MiniGameSnapshots.save(try trrBitmap(finished, shot: finished.snapshot(at: 0)), name: "5-result-server.png", sub: sub)

        // ⑥ 연습판 결과(이김).
        let (practice, up) = trrPracticeWon()
        #expect(practice.match?.outcome == .win && practice.match?.endReason == .rounds)
        MiniGameSnapshots.save(try trrBitmap(practice, shot: practice.snapshot(at: up)), name: "6-result-practice.png", sub: sub)
    }

    /// 연습판을 세 판 두 판으로 이긴 스토어(판마다 그 판의 시작 시각에 맞춰 정각에 누른다 — 두 판을 먼저 이기면 끝).
    private func trrPracticeWon() -> (TugStore, TimeInterval) {
        let practice = trrStore()
        var up: TimeInterval = 10
        practice.uptime = { up }
        practice.practiceSeed = { 3 }
        practice.practiceLevel = .easy
        practice.startPractice()
        for _ in 0..<TugRules.rounds where practice.match?.isFinished == false {
            let round = practice.match?.roundNo
            let start = practice.startUptime ?? 13
            for k in 0..<TugRules.beats {
                up = start + Double(TugRules.beatTimes[k]) / 1000
                _ = practice.press()
                up += 0.3
                practice.tick()
                if practice.match?.isFinished == true || practice.match?.roundNo != round { break }
            }
        }
        let end = up
        practice.uptime = { end }
        return (practice, end)
    }

    @Test("새 판(12-11 · #d_GyLV4nDDYMBE) 두 모드 — 판 중 · 판 사이 쉼 · 세 판 결과: 크기 같고 바탕만 다르다")
    func newDesignBothModes() throws {
        let sub = "tug"
        let store = trrStore()
        store.applyState(try #require(try trrDecode(TugActionResponse.self, "report_countdown").state))
        var playing = trrShot(.playing, position: 7, remaining: 12, closeness: 0.7, grade: .great, my: 30, op: 24)
        playing.rounds = 3
        playing.roundNo = 2
        playing.myRoundWins = 1
        playing.beatGrades = [.great, .good, .miss, .great, .ok, .good, .great, .miss, .good]
        playing.myLastLabel = "+3 딱!"
        playing.opponentLastLabel = "+2"
        playing.opponentLastGrade = .good
        var rest = trrShot(.countdown, countdown: 2.4)
        rest.rounds = 3
        rest.roundNo = 2
        rest.myRoundWins = 1
        rest.isRoundBreak = true
        rest.lastRoundOutcome = .win
        let (won, wonAt) = trrPracticeWon()
        for (scheme, tag) in [(ColorScheme.dark, "dark"), (.light, "light")] {
            let a = try trrBitmap(store, shot: playing, scheme: scheme)
            MiniGameSnapshots.save(a, name: "7-new-playing-\(tag).png", sub: sub)
            MiniGameSnapshots.save(try trrBitmap(store, shot: rest, scheme: scheme), name: "8-new-break-\(tag).png", sub: sub)
            MiniGameSnapshots.save(try trrBitmap(won, shot: won.snapshot(at: wonAt), scheme: scheme), name: "9-new-result-\(tag).png", sub: sub)
            #expect(a.pixelsWide == Int(TugWindowLayout.contentSize.width * 2))
            let corner = try #require(a.colorAt(x: 4, y: a.pixelsHigh - 4)?.usingColorSpace(.sRGB))
            #expect(scheme == .dark ? corner.brightnessComponent < 0.3 : corner.brightnessComponent > 0.85, "\(tag) 바탕 \(corner)")
            #expect((try #require(trrRibbonOffset(a))) < -40, "\(tag): 리본이 내 쪽에 서지 않는다")
        }
    }

    @Test("일일 미션 daily_tug 줄 아이콘 = 미니게임 창의 줄다리기 문 기호")
    func missionIcon() {
        #expect(DailyMissionCopy.icon(game: "tug") == TugEntryIcon.resolved)
        #expect(DailyMissionCopy.icon(game: "tug") != AchievementCopy.fallbackIcon)
    }
}
