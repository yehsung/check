import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 윷놀이 창 렌더(대표에게 보여 줄 그림 + 최소한의 픽셀 확인). 그림은 CHECK_SNAPSHOT_DIR/yut/ 에 남는다.
// 서버 장면은 `Fixtures/yut-rpc/*.json`(서버 초안을 하네스에 올려 받은 원문)으로 그린다.

private let yrrFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/yut-rpc")
private let yrrNow = Date(timeIntervalSince1970: 1_800_000_000)

private func yrrDecode<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(T.self, from: Data(contentsOf: yrrFolder.appendingPathComponent("\(name).json")))
}

private struct YRRError: Error {}

@MainActor
private final class YRRHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(userID: String) {
        let host = "yut-render-\(UUID().uuidString.prefix(8))".lowercased()
        GomokuStubProtocol.register(host: host) { _, _, _ in nil }
        service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID)
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw YRRError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum YRRRetention { static var hosts: [YRRHost] = [] }

@MainActor
private func yrrStore(userID: String = "267a3495-643c-40cc-b1a7-14967166eae1") -> YutStore {
    let host = YRRHost(userID: userID)
    YRRRetention.hosts.append(host)
    let store = YutStore()
    store.attach(host: host)
    store.pollStepSeconds = 3_600
    store.practiceDelaySeconds = 3_600
    return store
}

@MainActor
private func yrrBitmap(_ store: YutStore, now: Date = yrrNow, frozen: GamesYutDemoFreeze? = nil,
                       scheme: ColorScheme = .dark) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(YutPanel(store: store, fixedNow: now, frozen: frozen, clipsForRender: true).fixedSize()
                                                    .environment(\.colorScheme, scheme), scale: 2) else { throw YRRError() }
    return bitmap
}

/// 원목 빛(말판 바탕 — 1.0.26 새 디자인) 픽셀 수 — 말판이 그려졌는가.
private func yrrPaperPixels(_ bitmap: NSBitmapImageRep, fromY: Int = 0) -> Int {
    var n = 0
    for y in stride(from: fromY, to: bitmap.pixelsHigh, by: 4) {
        for x in stride(from: 0, to: bitmap.pixelsWide, by: 4) {
            guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
            if r > 0.5 && r < 0.95 && g > 0.32 && g < 0.72 && b > 0.12 && b < 0.5 && r - b > 0.3 && r - g > 0.1 { n += 1 }
        }
    }
    return n
}

/// 정한 윷으로 연습판을 몇 걸음 굴려 둔다(내 차례 · 고르기에서 멈춘다).
@MainActor
private func yrrPractice(_ store: YutStore, seed: UInt64, actions: Int) {
    var s = seed
    store.practiceRoll = {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Int((s >> 33) % 16)
    }
    store.startPractice()
    var n = 0
    while let p = store.practice, p.game.winnerSide == nil {
        let mine = p.game.turnSeat == p.mySeat
        if n >= actions, mine, p.game.phase == .moving { break }
        if mine {
            if p.game.phase == .throwing { store.practiceThrow() } else if let m = store.table?.legal.first { store.practiceMove(m) }
        } else {
            store.practiceBotStep()
        }
        n += 1
    }
}

@MainActor
@Suite("아잉 윷놀이 화면 렌더", .serialized)
struct V03xxYutPanelRenderTests {
    @Test("로비 · 방 · 연습판(1:1) · 온라인 판 · 결과 — 그림을 남기고 말판이 그려졌는지 본다")
    func renders() throws {
        let sub = "yut"
        // ① 로비(받은 초대 · 공개 방 · 순위).
        let lobbyStore = yrrStore(userID: "3e240c02-8972-478e-a674-014f498a641b")
        lobbyStore.lobby = try yrrDecode(YutLobbyResponse.self, "lobby")
        lobbyStore.ranking = try yrrDecode(YutRankingResponse.self, "ranking")
        let lobby = try yrrBitmap(lobbyStore)
        MiniGameSnapshots.save(lobby, name: "1-lobby.png", sub: sub)
        // 0.4.7 대기창(#d_OXH1glyynva3): 로비는 공용 820×600 — 판 화면만 판 크기(1040×680). 그림 띠(윷가락 · 멍석 그림) 아래부터 말판 빛을 센다.
        #expect(lobby.pixelsWide == Int(DuelLobbyLayout.contentSize.width * 2) && lobby.pixelsHigh == Int(DuelLobbyLayout.contentSize.height * 2))
        let belowBand = Int((DuelLobbyLayout.headerHeight + DuelLobbyLayout.sectionTop + DuelLobbyLayout.bandHeight + 10) * 2)
        // 말판이 서면 5,000 을 넘는다(③ 연습판 단언) — 띠 아래 얼굴 머리글자 원(주황)이 수백 점을 낸다.
        #expect(yrrPaperPixels(lobby, fromY: belowBand) < 1_000, "로비에 말판이 그려졌다")

        // ② 방(방장 — 부를 사람 목록).
        let roomStore = yrrStore()
        roomStore.lobby = try yrrDecode(YutLobbyResponse.self, "lobby")
        roomStore.applyState(try #require(try yrrDecode(YutActionResponse.self, "state_forming").state))
        #expect(roomStore.screen == .room && roomStore.isHostOfRoom)
        MiniGameSnapshots.save(try yrrBitmap(roomStore), name: "2-room.png", sub: sub)

        // ③ 연습판 1:1 — 내 차례 · 고르기(움직일 말 · 갈 자리 표시).
        let practice = yrrStore()
        yrrPractice(practice, seed: 41, actions: 24)
        let table = try #require(practice.table)
        #expect(table.isMyTurn && table.game.phase == .moving && !table.legal.isEmpty)
        let practiceBitmap = try yrrBitmap(practice)
        MiniGameSnapshots.save(practiceBitmap, name: "3-practice-1v1.png", sub: sub)
        #expect(yrrPaperPixels(practiceBitmap) > 5_000, "말판이 안 그려졌다")

        // ⑤ 온라인 판(서버 원문 — 내 차례, 모 · 걸 줄).
        let online = yrrStore()
        online.applyState(try #require(try yrrDecode(YutActionResponse.self, "state_move_mine").state))
        #expect(online.screen == .playing && online.table?.isMyTurn == true)
        let due = try #require(online.table?.dueAtMs)
        let nineLeft = Date(timeIntervalSince1970: (due - 9_000) / 1000)
        #expect(online.secondsLeft(now: nineLeft) == 9)
        MiniGameSnapshots.save(try yrrBitmap(online, now: nineLeft), name: "5-online-my-turn.png", sub: sub)

        // ⑥ 결과(연습판 끝까지).
        let done = yrrStore()
        yrrPractice(done, seed: 5, actions: Int.max)
        #expect(done.screen == .finished)
        MiniGameSnapshots.save(try yrrBitmap(done), name: "6-result.png", sub: sub)
    }

    @Test("새 판(12-11 · #d_GyLV4nDDYMBE) 두 모드 — 말 고름 · 결과 크게 · 잡기 · 업기 · 이김: 크기 같고 바탕만 다르다")
    func newDesignBothModes() throws {
        let sub = "yut"
        func at(_ pos: Int) -> YutPiece { YutPiece(pos: pos) }
        let home = YutPiece()
        var g = YutGameState(setup: YutSetup(players: 2, teams: false), firstSeat: 0)
        g.pieces = [[at(3), home, home, home], [at(5), at(13), at(13), home]]
        g.turnIndex = 6
        g.lastThrow = .gae
        g.phase = .moving
        g.pending = [.gae]
        g.throwsLeft = 0
        var stack = g
        stack.pieces = [[at(18), at(18), home, home], [at(5), at(13), at(13), home]]
        stack.phase = .throwing
        stack.pending = []
        stack.throwsLeft = 1
        stack.turnSeat = 1
        var capture = g
        capture.pieces = [[at(5), home, home, home], [home, at(13), at(13), home]]
        capture.phase = .throwing
        capture.pending = []
        capture.throwsLeft = 1
        var won = capture
        won.pieces = [[at(YutBoard.out), at(YutBoard.out), at(YutBoard.out), at(YutBoard.out)], [at(9), at(13), at(13), home]]
        won.winnerSide = 0
        // 갈 곳이 서 있는 말과 겹치는 장면(대표 12-22): 새 말이 상대 말 칸으로 · 업힌 말 칸으로 · 갈 곳 셋. 첫 말이 고른 말이다.
        func pick(_ me: [Int], _ them: [Int], _ pending: [YutThrow]) -> YutGameState {
            var s = g
            s.pieces = [me.map(at), them.map(at)]
            s.pending = pending
            s.lastThrow = pending.last
            return s
        }
        let picks = GamesYutDemoFreeze(event: nil, elapsed: 0, picksFirst: true)
        let h = YutBoard.home
        let scenes: [(String, YutGameState, GamesYutDemoFreeze?)] = [
            ("pick-capture", pick([h, 2, 2, h], [3, h, h, h], [.geol]), picks),
            ("pick-pile", pick([2, 4, 4, h], [13, h, h, h], [.gae]), picks),
            ("pick-many", pick([1, 1, 4, h], [2, 9, h, h], [.mo, .geol, .do_]), picks),
            ("pick", g, GamesYutDemoFreeze(event: nil, elapsed: 0, picksFirst: true)),
            ("landed", g, GamesYutDemoFreeze(event: .thrown(.gae), elapsed: 1.75, picksFirst: false)),
            ("throw", g, GamesYutDemoFreeze(event: .thrown(.gae), elapsed: 0.62, picksFirst: false)),
            ("capture", capture, GamesYutDemoFreeze(event: .moved(GamesYutMove(side: 0, pieces: [0], from: 3, path: [4, 5],
                                                                               captured: [(side: 1, piece: 0, at: 5)], stackedCount: nil)),
                                                    elapsed: 0.96, picksFirst: false)),
            ("stack", stack, GamesYutDemoFreeze(event: .moved(GamesYutMove(side: 0, pieces: [1], from: 16, path: [17, 18], captured: [],
                                                                           stackedCount: 2)), elapsed: 0.95, picksFirst: false)),
            ("won", won, nil),
        ]
        for (name, state, frozen) in scenes {
            let store = yrrStore()
            store.demoOpenPractice(state)
            for (scheme, tag) in [(ColorScheme.dark, "dark"), (.light, "light")] {
                let bitmap = try yrrBitmap(store, frozen: frozen, scheme: scheme)
                MiniGameSnapshots.save(bitmap, name: "7-new-\(name)-\(tag).png", sub: sub)
                #expect(bitmap.pixelsWide == 2080 && bitmap.pixelsHigh == 1360)
                #expect(yrrPaperPixels(bitmap) > 5_000, "\(name) \(tag): 말판이 안 그려졌다")
                let corner = try #require(bitmap.colorAt(x: 2070, y: 1350)?.usingColorSpace(.sRGB))
                #expect(scheme == .dark ? corner.brightnessComponent < 0.3 : corner.brightnessComponent > 0.85, "\(name) \(tag) 바탕")
            }
        }
    }

    @Test("일일 미션 daily_yut 줄 아이콘 = 미니게임 창의 윷놀이 문 기호")
    func missionIcon() {
        #expect(DailyMissionCopy.icon(game: "yut") == YutEntryIcon.resolved)
        #expect(DailyMissionCopy.icon(game: "yut") != AchievementCopy.fallbackIcon)
    }

    /// 규칙 값은 `V1030YutPickRuleTests` 가 잰다. 여기서는 맥 판의 배선(누름 → 규칙 → 스토어 · 움직임이 끝나야 누름을 받음)을 지킨다.
    @Test("말 고르기는 폰과 같은 한 곳(GamesYutPickRule)을 따른다 — 말판 누름 → act → 옮기기 · 움직이는 동안은 안 받는다")
    func pickRuleIsShared() throws {
        let src = try String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/checkTests/V03xxYutPanelRenderTests.swift",
                                                                              with: "Sources/check/YutPanel.swift"), encoding: .utf8)
            .split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined().filter { !$0.isWhitespace }
        #expect(src.contains("legal:open,picked:shownPick,event:event,elapsed:elapsed,onAct:act)"))
        #expect(src.contains("letopen=!ready||throwing||table.isFinished?[]:moves"))
        #expect(src.contains("case.move(letmove):picked=nilTask{awaitstore.choose(move)}"))
        #expect(src.contains("store.isWorking||throwing||!ready)"), "움직이는 동안 [윷 던지기]가 켜져 있다")
        #expect(!src.contains("eventStart"), "화면이 움직임 시계를 따로 센다(재생기 한 곳이어야 한다)")
    }
}
