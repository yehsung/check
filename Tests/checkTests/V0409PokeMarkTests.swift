import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 12-18 새 항목 8 · 대표 #d_Qnctgb8iREk0 "지금 하기" — 콕 목록 말풍선 단추 모서리: 새 메시지는 지금 점 그대로,
// 콕만 온 자리는 같은 자리 · 비슷한 크기의 작은 손가락. 새 줄·숫자 없음 · 색(accent) 그대로 · 두 모드 구성 같음.
// 그림은 CHECK_POKEMARK_RENDER_DIR 이 있을 때만 남긴다: pokemark-rows-dark · pokemark-rows-light.

@MainActor
private enum PM {
    static func bitmap(_ view: some View, dark: Bool) -> NSBitmapImageRep? {
        var rep: NSBitmapImageRep?
        NSAppearance(named: dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            rep = CheckRenderSettle.bitmap(view.environment(\.colorScheme, dark ? .dark : .light).fixedSize(), scale: 2)
        }
        return rep
    }

    static func entry(_ id: String, _ name: String) -> PokeDirectoryEntry {
        PokeDirectoryEntry(userID: id, name: name, avatarURL: nil, isWorking: true, canReceiveMessage: true,
                           center: nil, statusMessage: nil, isFocused: false)
    }

    static func row(_ e: PokeDirectoryEntry, _ mark: PokeRowUnreadMark) -> some View {
        var view = PokeDirectoryRowView(entry: e, cooldownRemaining: { 0 }, canPoke: true, ultraBalance: 3,
                                        onPoke: {}, onUltra: {})
        view.unread = mark
        return view.frame(width: 292, height: PokeDirectoryRowView.rowHeight(for: e)).background(CheckTheme.panel)
    }

    /// 12-18 전 그대로의 점(지금 메시지 점이 이와 바이트까지 같아야 한다).
    struct OldDot: View {
        var body: some View {
            Circle()
                .fill(CheckTheme.accent)
                .frame(width: 7, height: 7)
                .overlay(Circle().stroke(CheckTheme.panel, lineWidth: 1.5))
                .offset(x: 1, y: -1)
        }
    }

    static func corner(_ badge: some View) -> some View {
        Color.clear.frame(width: 30, height: 30).overlay(alignment: .topTrailing) { badge }
            .padding(6).background(CheckTheme.panel)
    }
}

@Suite("0.4.9 새 항목 8 — 콕만 온 자리는 손가락, 새 메시지는 점")
@MainActor
struct V0409PokeMarkTests {
    @Test("메시지 점은 예전과 바이트까지 같다(두 모드)")
    func messageDotUnchanged() throws {
        for dark in [true, false] {
            let now = try #require(PM.bitmap(PM.corner(PokeRowUnreadBadge(mark: .messages)), dark: dark))
            let old = try #require(PM.bitmap(PM.corner(PM.OldDot()), dark: dark))
            #expect(now.tiffRepresentation == old.tiffRepresentation, "메시지 점이 바뀌었다(dark=\(dark))")
        }
    }

    @Test("콕만 온 자리는 점과 다른 모양 · 없음과도 다르다 · 같은 크기 칸")
    func pokeMarkDiffers() throws {
        for dark in [true, false] {
            let poke = try #require(PM.bitmap(PM.corner(PokeRowUnreadBadge(mark: .pokesOnly)), dark: dark))
            let msg = try #require(PM.bitmap(PM.corner(PokeRowUnreadBadge(mark: .messages)), dark: dark))
            let none = try #require(PM.bitmap(PM.corner(PokeRowUnreadBadge(mark: .none)), dark: dark))
            #expect(poke.tiffRepresentation != msg.tiffRepresentation, "콕과 메시지가 같은 그림이다(dark=\(dark))")
            #expect(poke.tiffRepresentation != none.tiffRepresentation, "콕 표시가 안 그려졌다(dark=\(dark))")
            #expect(poke.pixelsWide == msg.pixelsWide && poke.pixelsHigh == msg.pixelsHigh)
        }
        #expect(PokeRowUnreadBadge.footprint <= 11, "콕 표시가 점보다 눈에 띄게 커졌다")
    }

    @Test("행 그림 — 세 상태가 서로 다르고 행 높이는 그대로 · 어두운 · 밝은 같은 크기")
    func rowsRender() throws {
        let a = PM.entry("00000000-0000-0000-0000-00000000a001", "민지")
        let b = PM.entry("00000000-0000-0000-0000-00000000a002", "서준")
        let c = PM.entry("00000000-0000-0000-0000-00000000a003", "하린")
        var reps: [String: NSBitmapImageRep] = [:]
        for dark in [true, false] {
            let rows = VStack(spacing: 0) { PM.row(a, .messages); PM.row(b, .pokesOnly); PM.row(c, .none) }
            reps[dark ? "pokemark-rows-dark" : "pokemark-rows-light"] = try #require(PM.bitmap(rows, dark: dark))
            let m = try #require(PM.bitmap(PM.row(a, .messages), dark: dark))
            let p = try #require(PM.bitmap(PM.row(a, .pokesOnly), dark: dark))
            let n = try #require(PM.bitmap(PM.row(a, .none), dark: dark))
            #expect(m.tiffRepresentation != p.tiffRepresentation && p.tiffRepresentation != n.tiffRepresentation)
            #expect(m.pixelsHigh == n.pixelsHigh && p.pixelsHigh == n.pixelsHigh, "표시 때문에 행 높이가 바뀌었다")
        }
        let d = try #require(reps["pokemark-rows-dark"]), l = try #require(reps["pokemark-rows-light"])
        #expect(d.pixelsWide == l.pixelsWide && d.pixelsHigh == l.pixelsHigh, "두 모드 구성이 다르다")
        if let dir = ProcessInfo.processInfo.environment["CHECK_POKEMARK_RENDER_DIR"] {
            for (name, rep) in reps {
                try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
            }
        }
    }

    @Test("소스 — 행은 표시 하나만 쓴다(점을 따로 그리지 않음) · 말은 그대로")
    func sourceUsesBadge() throws {
        let menu = try CheckCoreSourceLayout.joinedSplitSource("CheckMenuView.swift")
        #expect(menu.contains("PokeRowUnreadBadge(mark: unread)"))
        #expect(PokeRowUnreadMark.pokesOnly.tooltip(name: "민수") == "민수님과의 대화 — 안 본 찌르기가 있어요")
    }
}
