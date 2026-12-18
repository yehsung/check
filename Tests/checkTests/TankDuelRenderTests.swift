import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 탱크 1:1 맥 렌더(대기창 820×600 · 판 948×492 @2x) — 받은 신청 · 기다림 · 판(자리 0 · 자리 1 돌림) · 결과.
// 장면은 왕복 시험과 같은 받침(가짜 서버 + 진짜 스토어 둘 + 메모리 채널). PNG 는 `CHECK_TANK_DUEL_RENDER_DIR`.
// 그림은 운영과 같은 길 — 점토 그림이 운영 Storage 에 없어(12-18 확인) 벡터 + 미니게임 공통 아잉 얼굴로 그린다.

private func tdvSave(_ rep: NSBitmapImageRep, _ name: String) {
    let dir = ProcessInfo.processInfo.environment["CHECK_TANK_DUEL_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? MiniGameSnapshots.directory("tank-mac-duel")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    guard let png = rep.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

@MainActor
private func tdvPanel(_ store: TankDuelStore, _ name: String) -> CGSize? {
    let me = ChessPlayerFace(name: "도전자", avatarURL: nil, characterID: ChessPlayerFace.fallbackCharacterID)
    let view = TankDuelWindowPanel(me: { me }, duel: store)
        .environment(\.bumpSoccerClipsListInsteadOfScroll, true)
    guard let rep = CheckRenderSettle.bitmap(view, scale: 2) else { return nil }
    tdvSave(rep, name)
    return CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
}

@MainActor
@Suite("탱크 1:1 맥 렌더 — 신청 · 기다림 · 판 · 결과", .serialized)
struct TankDuelRenderTests {
    @Test("대기창 받은 신청 → 기다림 → 판(두 자리) → 결과 — 크기 · 단계")
    func screens() async throws {
        TankDuelSlot.isOpen = { true }
        defer { TankDuelSlot.isOpen = { false } }
        let clock = TDDClock()
        // 실제 규칙(90초 · 같으면 연장 30초 · 먼저 5점) — 머리 시계와 결과 글이 출시 판과 같게.
        let server = TDDServer(clock: clock, liveTicks: 90 * 60, goldenTicks: 30 * 60)
        let hub = MemoryLockstepHub()
        let net = TDDDelivery(hub: hub, lag: 2)
        let (a, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserA, label: "rv-a")
        let (b, _, _) = tddStore(server: server, clock: clock, hub: hub, userID: tddUserB, label: "rv-b")

        await a.refreshDoor(force: true)
        await b.refreshDoor(force: true)
        a.isWindowVisible = true
        b.isWindowVisible = true
        await a.loadLobby(users: true)
        await a.challenge(userID: tddUserB.uppercased())
        await b.loadLobby(users: true)
        let lobby = tdvPanel(b, "01-lobby-invite")
        #expect(lobby == CGSize(width: 1_640, height: 1_200), "대기창이 820×600 @2x 가 아니다")

        let invite = try #require(b.visibleInvites.first)
        await b.respond(matchID: invite.matchId, accept: true)
        a.handleSignal()
        await tddWait("A 판") { a.match != nil }
        #expect(a.screen == .waiting || a.screen == .countdown || a.screen == .slowLink)
        let board = tdvPanel(a, "02-waiting")
        #expect(board == CGSize(width: TankDuelWindowLayout.contentSize.width * 2, height: TankDuelWindowLayout.contentSize.height * 2))

        var shotPlaying = false
        for step in 0..<(30 * 140) {
            for (i, s) in [a, b].enumerated() {
                tddBot(s, step: step, fires: i == 1 || step % 3 == 0)
                s.tick()
            }
            net.step()
            await tddSettle(server, [a, b])
            if !shotPlaying, a.screen == .playing, b.screen == .playing, let e = a.session?.engine, e.tickNo > 60 * 4 {
                _ = tdvPanel(a, "03-playing-seat-right")
                _ = tdvPanel(b, "03-playing-seat-left")
                shotPlaying = true
            }
            if a.match?.isFinished == true && b.match?.isFinished == true { break }
            clock.advance(1.0 / 30)
        }
        #expect(shotPlaying, "판 중 그림을 못 찍었다")
        #expect(a.match?.isFinished == true && b.match?.isFinished == true, "판이 안 끝났다")
        // 결과 두 단추는 잠깐 뒤에 켜진다(잘못 누름 막기) — 켜진 모습을 찍는다.
        clock.advance(TankDuelStore.resultLockSeconds + 1)
        try? await Task.sleep(for: .seconds(TankDuelStore.resultLockSeconds + 0.3))
        _ = tdvPanel(a, "04-result-a")
        _ = tdvPanel(b, "04-result-b")
        a.reset()
        b.reset()
    }
}
