import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 윷놀이 — **누름이 화면을 지나 판까지 가는가**(입력 연결 검토 12-22 · REVIEW-input-1222.md 0번).
// 앱이 띄우는 화면(`YutPanel`)을 진짜 창에 얹고 합성 클릭을 그 창에만 넣어 판이 바뀌는지 잰다. 글자(소스)를 보지 않는다.
// 지키는 줄: `act` 의 말 고르기 · 자리 카드의 새 말 누르기 · 움직임 줄이기 전달. 셋 다 끊어도 옛 시험은 초록이었다.
// 창은 키가 될 수 없는 프로브 창이다(까닭: `V0348ChessDragWindowTests` 머리말 — 키가 아닌 '키 가능' 창에서는 제스처가 무시된다). 알파 0 · 전역 이벤트 없음.

private final class YMCWindow: NSWindow {
    override var canBecomeKey: Bool { false }
}

@MainActor
private func ymcSettle(until done: @MainActor () -> Bool = { false }) async {
    for _ in 0..<40 {
        if done() { return }
        try? await Task.sleep(for: .milliseconds(10))
    }
}

/// 내 차례 · 고르기: 내 말 하나는 `at`, 나머지는 대기. 쌓인 결과는 걸 · 개.
@MainActor
private func ymcStore(at positions: [Int]) -> YutStore {
    var g = YutGameState(setup: YutSetup(players: 2, teams: false), firstSeat: 0)
    g.pieces[0] = (0..<4).map { YutPiece(pos: $0 < positions.count ? positions[$0] : YutBoard.home) }
    g.phase = .moving
    g.pending = [.geol, .gae]
    g.throwsLeft = 0
    let store = YutStore()
    store.demoOpenPractice(g)
    return store
}

@MainActor
private func ymcOpen(_ store: YutStore) async -> NSWindow {
    let window = YMCWindow(contentRect: NSRect(origin: NSPoint(x: 120, y: 120), size: YutWindowLayout.contentSize),
                           styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.alphaValue = CheckPanelVisibility.panelAlpha
    window.contentView = NSHostingView(rootView: YutPanel(store: store, fixedNow: Date(timeIntervalSince1970: 1_800_000_000)))
    window.orderFrontRegardless()
    store.windowDidShow()
    await ymcSettle { store.table != nil }
    try? await Task.sleep(for: .milliseconds(150))
    return window
}

@MainActor
private func ymcClose(_ window: NSWindow, _ store: YutStore) {
    store.windowDidClose(byUser: false)
    window.orderOut(nil)
    window.contentView = nil
    window.close()
}

/// 창 내용 왼쪽 위에서 잰 점을 누른다.
@MainActor
private func ymcClick(_ window: NSWindow, _ p: CGPoint) async throws {
    let height = window.contentView?.bounds.height ?? YutWindowLayout.contentSize.height
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        window.sendEvent(try #require(NSEvent.mouseEvent(
            with: type, location: NSPoint(x: p.x, y: height - p.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
    }
    try await Task.sleep(for: .milliseconds(120))
}

/// 말판 안 발 자리 → 창 내용 점(말판은 머리 28 · 사이 14 아래).
@MainActor
private func ymcBoard(_ foot: CGPoint) -> CGPoint {
    let c = GamesYutGeometry(side: YutWindowLayout.boardSide).pieceCenter(foot)
    return CGPoint(x: YutWindowLayout.padding + c.x, y: YutWindowLayout.padding + 28 + 14 + c.y)
}

@MainActor
private func ymcSpot(_ pos: Int) -> CGPoint { ymcBoard(GamesYutGeometry(side: YutWindowLayout.boardSide).point(pos)) }

extension ChessWindowLifecycleTests {
    @Test("맥 윷 — 말을 눌러 고르고 바꾸고 취소한 뒤, 갈 곳을 누르면 그 말이 그 결과로 간다")
    func yutMacPieceClicksReachTheBoard() async throws {
        let store = ymcStore(at: [2, 8])
        let window = await ymcOpen(store)
        defer { ymcClose(window, store) }
        let before = try #require(store.practice?.game)
        // 아무 말도 안 고른 채 갈 곳 자리를 누르면 아무 일도 없다(대조).
        try await ymcClick(window, ymcSpot(11))
        #expect(store.practice?.game == before)
        // 8 을 골랐다가 같은 말을 다시 눌러 취소 → 갈 곳 자리를 눌러도 안 간다.
        try await ymcClick(window, ymcSpot(8))
        try await ymcClick(window, ymcSpot(8))
        try await ymcClick(window, ymcSpot(11))
        #expect(store.practice?.game == before, "같은 말을 다시 눌렀는데 취소가 안 됐다")
        // 2 를 골랐다가 8 로 바꿔 나중 결과(개)로 간다.
        try await ymcClick(window, ymcSpot(2))
        try await ymcClick(window, ymcSpot(8))
        try await ymcClick(window, ymcSpot(10))
        let after = try #require(store.practice?.game)
        #expect(after.pieces[0].map(\.pos) == [2, 10, YutBoard.home, YutBoard.home], "말을 눌러 골라도 갈 곳으로 안 간다")
        #expect(after.pending == [.geol], "고른 결과(개)가 아니라 다른 결과가 쓰였다")
    }

    @Test("맥 윷 — 자리 카드의 새 말을 누르면 골라지고, 갈 곳을 누르면 판에 나온다")
    func yutMacSeatCardNewPieceClickReachesTheBoard() async throws {
        let store = ymcStore(at: [8])
        let window = await ymcOpen(store)
        defer { ymcClose(window, store) }
        // 카드 안쪽 12 · 이름 줄 약 17 · 사이 7 · 말 줄 절반 16(첫 말 가운데).
        let card = CGPoint(x: YutWindowLayout.padding * 2 + YutWindowLayout.boardSide + 12 + 15,
                           y: YutWindowLayout.padding + 28 + 14 + 12 + 17 + 7 + 16)
        try await ymcClick(window, card)
        try await ymcClick(window, ymcSpot(3))
        #expect(store.practice?.game.pieces[0].map(\.pos).sorted() == [YutBoard.home, YutBoard.home, 3, 8], "카드의 새 말을 눌러도 안 골라진다")
        #expect(store.practice?.game.pending == [.gae])
    }

    @Test("맥 윷 — 윷이 도는 중에 [윷 던지기]를 또 눌러도 한 번만 던져지고, 다 멈춘 뒤에는 다시 던져진다")
    func yutMacThrowButtonIgnoresClicksWhileTheSticksFly() async throws {
        var g = YutGameState(setup: YutSetup(players: 2, teams: false), firstSeat: 0)
        g.pieces[0][0] = YutPiece(pos: 8)
        let store = YutStore()
        store.demoOpenPractice(g)
        store.practiceRoll = { 15 }   // 늘 모 — 던진 뒤에도 내 던지기가 남는다(단추가 살아날 수 있는 판).
        let window = await ymcOpen(store)
        defer { ymcClose(window, store) }
        store.setReducesMotion(false)
        let button = CGPoint(x: YutWindowLayout.padding * 2 + YutWindowLayout.boardSide + YutWindowLayout.sideWidth / 2,
                             y: YutWindowLayout.contentSize.height - YutWindowLayout.padding - 27 - 10 - 23)
        try await ymcClick(window, button)
        #expect(store.practice?.game.pending == [.mo], "[윷 던지기]를 눌러도 안 던져진다")
        for _ in 0..<4 { try await ymcClick(window, button) }
        #expect(!store.acceptsInput, "윷이 벌써 멈췄다 — 도는 중을 못 쟀다")
        #expect(store.practice?.game.pending == [.mo], "윷이 도는 중의 누름이 받아졌다")
        for _ in 0..<200 where !store.acceptsInput { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(150))
        try await ymcClick(window, button)
        #expect(store.practice?.game.pending == [.mo, .mo], "다 멈췄는데 다시 안 던져진다")
    }

    @Test("맥 윷 — 상대 말이 선 칸(잡기)과 업힌 내 말이 선 칸(업기)을 누르면 그 칸으로 간다")
    func yutMacOverlappedCellClicksReachTheBoard() async throws {
        for (mine, theirs, to) in [([2], [4], 4), ([2, 4, 4], [], 4)] {
            var g = YutGameState(setup: YutSetup(players: 2, teams: false), firstSeat: 0)
            g.pieces[0] = (0..<4).map { YutPiece(pos: $0 < mine.count ? mine[$0] : YutBoard.home) }
            g.pieces[1] = (0..<4).map { YutPiece(pos: $0 < theirs.count ? theirs[$0] : YutBoard.home) }
            g.phase = .moving; g.pending = [.gae]; g.throwsLeft = 0
            let store = YutStore()
            store.demoOpenPractice(g)
            let window = await ymcOpen(store)
            defer { ymcClose(window, store) }
            try await ymcClick(window, ymcSpot(2))
            // 발밑 = 칸 동그라미 한가운데를 누른다.
            let geometry = GamesYutGeometry(side: YutWindowLayout.boardSide)
            let cell = geometry.point(to), body = geometry.pieceCenter(cell)
            try await ymcClick(window, CGPoint(x: ymcSpot(to).x, y: ymcSpot(to).y + cell.y - body.y))
            #expect(store.practice?.game.pieces[0][0].pos == to, "겹친 칸을 눌렀는데 그 칸으로 안 갔다")
            if !theirs.isEmpty { #expect(store.practice?.game.pieces[1][0].pos == YutBoard.home, "상대 말을 안 잡았다") }
        }
    }

    @Test("맥 윷 — 윷이 멎자마자 말을 누르면 깔린 윷가락이 바로 비킨다")
    func yutMacPickClearsTheSticks() async throws {
        var g = YutGameState(setup: YutSetup(players: 2, teams: false), firstSeat: 0)
        g.pieces[0] = [2, 8, YutBoard.home, YutBoard.home].map { YutPiece(pos: $0) }
        let store = YutStore()
        store.demoOpenPractice(g)
        store.practiceRoll = { 1 }
        let window = await ymcOpen(store)
        defer { ymcClose(window, store) }
        store.setReducesMotion(false)
        await store.throwSticks()
        for _ in 0..<300 where !store.acceptsInput { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(60))
        let before = try #require(store.playing?.elapsed(now: store.playNow))
        #expect(before < GamesYutThrowMotion.fadeStart - 0.3, "멎은 직후를 못 쟀다")
        try await ymcClick(window, ymcSpot(8))
        #expect((store.playing?.elapsed(now: store.playNow) ?? .infinity) >= GamesYutThrowMotion.labelEnd - 0.2, "말을 골랐는데 윷가락이 그대로다")
        #expect(store.practice?.game.phase == .moving && store.practice?.game.pieces[0][1].pos == 8)
    }

    @Test("맥 윷 — 시스템의 '움직임 줄이기' 값이 화면에서 재생기로 간다")
    func yutMacReduceMotionReachesThePlayback() async throws {
        let system = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let store = ymcStore(at: [8])
        store.setReducesMotion(!system)
        let window = await ymcOpen(store)
        defer { ymcClose(window, store) }
        await ymcSettle { store.playback.reducesMotion == system }
        #expect(store.playback.reducesMotion == system, "화면이 '움직임 줄이기'를 재생기에 안 넘긴다")
    }
}
