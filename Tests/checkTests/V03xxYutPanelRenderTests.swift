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
private func yrrBitmap(_ store: YutStore, now: Date = yrrNow) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(YutPanel(store: store, fixedNow: now).fixedSize(), scale: 2) else { throw YRRError() }
    return bitmap
}

/// 한지 빛(말판 바탕) 픽셀 수 — 말판이 그려졌는가.
private func yrrPaperPixels(_ bitmap: NSBitmapImageRep) -> Int {
    var n = 0
    for y in stride(from: 0, to: bitmap.pixelsHigh, by: 4) {
        for x in stride(from: 0, to: bitmap.pixelsWide, by: 4) {
            guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            if c.redComponent > 0.9 && c.greenComponent > 0.85 && c.blueComponent > 0.75 && c.blueComponent < 0.9 { n += 1 }
        }
    }
    return n
}

/// 정한 윷으로 연습판을 몇 걸음 굴려 둔다(내 차례 · 고르기에서 멈춘다).
@MainActor
private func yrrPractice(_ store: YutStore, opponents: Int, teams: Bool, seed: UInt64, actions: Int) {
    var s = seed
    store.practiceRoll = {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Int((s >> 33) % 16)
    }
    store.startPractice(opponents: opponents, teams: teams)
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
    @Test("로비 · 방 · 연습판(1:1 · 2:2) · 온라인 판 · 결과 — 그림을 남기고 말판이 그려졌는지 본다")
    func renders() throws {
        let sub = "yut"
        // ① 로비(받은 초대 · 공개 방 · 순위).
        let lobbyStore = yrrStore(userID: "3e240c02-8972-478e-a674-014f498a641b")
        lobbyStore.lobby = try yrrDecode(YutLobbyResponse.self, "lobby")
        lobbyStore.ranking = try yrrDecode(YutRankingResponse.self, "ranking")
        let lobby = try yrrBitmap(lobbyStore)
        MiniGameSnapshots.save(lobby, name: "1-lobby.png", sub: sub)
        #expect(lobby.pixelsWide == 2080 && lobby.pixelsHigh == 1360)
        #expect(yrrPaperPixels(lobby) < 200, "로비에 말판이 그려졌다")

        // ② 방(방장 — 부를 사람 목록).
        let roomStore = yrrStore()
        roomStore.lobby = try yrrDecode(YutLobbyResponse.self, "lobby")
        roomStore.applyState(try #require(try yrrDecode(YutActionResponse.self, "state_forming").state))
        #expect(roomStore.screen == .room && roomStore.isHostOfRoom)
        MiniGameSnapshots.save(try yrrBitmap(roomStore), name: "2-room.png", sub: sub)

        // ③ 연습판 1:1 — 내 차례 · 고르기(움직일 말 · 갈 자리 표시).
        let practice = yrrStore()
        yrrPractice(practice, opponents: 1, teams: true, seed: 41, actions: 24)
        let table = try #require(practice.table)
        #expect(table.isMyTurn && table.game.phase == .moving && !table.legal.isEmpty)
        let practiceBitmap = try yrrBitmap(practice)
        MiniGameSnapshots.save(practiceBitmap, name: "3-practice-1v1.png", sub: sub)
        #expect(yrrPaperPixels(practiceBitmap) > 5_000, "말판이 안 그려졌다")

        // ④ 연습판 4명 두 편.
        let teams = yrrStore()
        yrrPractice(teams, opponents: 3, teams: true, seed: 7, actions: 60)
        #expect(teams.table?.game.setup.teams == true)
        MiniGameSnapshots.save(try yrrBitmap(teams), name: "4-practice-2v2.png", sub: sub)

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
        yrrPractice(done, opponents: 1, teams: true, seed: 5, actions: Int.max)
        #expect(done.screen == .finished)
        MiniGameSnapshots.save(try yrrBitmap(done), name: "6-result.png", sub: sub)
    }
}
