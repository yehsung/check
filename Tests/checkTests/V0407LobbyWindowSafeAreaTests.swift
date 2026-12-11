import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 0.4.6(대기창 한 모양 · #d_FqsMMgXQJzmW) — 열 게임 대기창이 **실제 창**에서 맨 위부터 그려지는가.
//
// 대기창은 콘텐츠를 제목 줄 밑까지 깐다(`.fullSizeContentView` + 빈 도구 막대 — DuelWindowStage.swift). 호스팅 뷰는 위 안전 여백
// (제목 줄 + 도구 막대 = 66)을 주는데, 화면이 그 여백을 따르면 600 높이가 아래 534 에 가운데로 놓여 머리 52 · 그림 띠가 33pt 내려가고
// 아래 33pt([연습 시작] 등)가 잘린다. 렌더 시험(ImageRenderer)은 창이 없어 이것을 못 본다 — 그래서 여기서는 앱과 같은 배선으로
// 창을 만들어(시험 중 창은 알파 0 · 화면 밖) 그 창의 그림을 읽는다(화면 캡처가 아니라 뷰의 cacheDisplay).
@MainActor
@Suite("0.4.6 대기창 — 실제 창에서 머리 · 그림 띠가 맨 위", .serialized)
struct V0407LobbyWindowSafeAreaTests {
    /// 왼쪽 칸 그림 띠의 첫 줄(바탕보다 밝은 점이 40pt 넘게 이어진 첫 줄, pt). 렌더 시험 그림에서는 56(머리 52 + 4).
    private func heroTop(_ window: NSWindow) throws -> (top: CGFloat?, inset: CGFloat) {
        let view = try #require(window.contentView)
        window.setFrameOrigin(NSPoint(x: -6000, y: -6000))
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        view.layoutSubtreeIfNeeded()
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        for y in 0..<rep.pixelsHigh {
            var bright = 0
            for x in Int(100 * scale)..<Int(340 * scale) {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                if max(c.redComponent, c.greenComponent, c.blueComponent) > 90.0 / 255.0 { bright += 1 }
            }
            if CGFloat(bright) >= 40 * scale { return (CGFloat(y) / scale, view.safeAreaInsets.top) }
        }
        return (nil, view.safeAreaInsets.top)
    }

    private func check(_ name: String, _ window: NSWindow?) throws {
        let window = try #require(window, "\(name): 창이 안 섰다")
        let size = window.contentRect(forFrameRect: window.frame).size
        let (top, inset) = try heroTop(window)
        print("[대기창 창] \(name) 창 \(Int(size.width))×\(Int(size.height)) · 안전 여백 위 \(inset) · 그림 띠 위 \(top.map { "\($0)" } ?? "없음")")
        #expect(size == DuelLobbyLayout.contentSize, "\(name): 대기창 단계 크기가 아니다(\(size))")
        let t = try #require(top, "\(name): 그림 띠를 못 찾았다")
        #expect((52...64).contains(t), "\(name): 대기창 내용이 창 맨 위에서 시작하지 않는다(그림 띠 위 \(t)pt · 렌더 56)")
    }

    @Test func 오목() throws {
        let c = CheckGomokuWindowController(); let s = GomokuStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("오목", c.currentWindow)
    }
    @Test func 체스() throws {
        let c = CheckChessWindowController(); let s = ChessStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("체스", c.currentWindow)
    }
    @Test func 뒤집기() throws {
        let c = CheckReversiWindowController(); let s = ReversiStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("뒤집기", c.currentWindow)
    }
    @Test func 길건너() throws {
        let c = CheckCrossyDuelWindowController(); let s = CrossyDuelStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("길건너", c.currentWindow)
    }
    @Test func 알까기() throws {
        let c = CheckAlkkagiWindowController(); let s = AlkkagiOnlineStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("알까기", c.currentWindow)
    }
    @Test func 언덕() throws {
        let c = CheckHillDuelWindowController(); let s = HillDuelStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("언덕", c.currentWindow)
    }
    @Test func 박치기_축구() throws {
        let c = CheckBumpSoccerWindowController(); let s = BumpSoccerDuelStore()
        c.configure(duel: s); defer { c.discardWindowForTesting() }
        c.show(); try check("박치기 축구", c.currentWindow)
    }
    @Test func 테트리스() throws {
        let c = CheckTetrisDuelWindowController(); let s = TetrisDuelStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("테트리스", c.currentWindow)
    }
    @Test func 마작() throws {
        let c = CheckMahjongWindowController(); let s = MahjongStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("마작", c.currentWindow)
    }
    @Test func 큐브() throws {
        let c = CheckRummyWindowController(); let s = RummyStore()
        c.configure(store: s); defer { c.discardWindowForTesting() }
        c.show(); try check("큐브", c.currentWindow)
    }
}
