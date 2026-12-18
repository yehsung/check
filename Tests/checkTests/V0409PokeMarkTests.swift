import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 12-18 새 항목 8 · 대표 #d_Qnctgb8iREk0 "지금 하기" — 콕 목록 말풍선 단추 모서리: 새 메시지는 지금 점 그대로,
// 콕만 온 자리는 같은 자리 · 같은 색의 **빈 고리**(#d_OqWyOVjUKvlf 메모 "메세지가 더 중요한거고 콕찌르기는 덜 중요한거라"
// → #d_rt4ppfvCvcmx "가 · 빈 고리로 넣기"). 새 줄·숫자 없음 · 두 모드 구성 같음.
// 그림은 CHECK_POKEMARK_RENDER_DIR 이 있을 때만: pokemark-rows · pokemark-corners.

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

    /// 파란(accent 쪽) 픽셀 수 — 눈에 띄는 무게의 대용.
    static func bluePixels(_ rep: NSBitmapImageRep) -> Int {
        var n = 0
        for y in 0..<rep.pixelsHigh { for x in 0..<rep.pixelsWide {
            guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            if c.blueComponent - c.redComponent > 0.24 { n += 1 }
        } }
        return n
    }

    static func corner(_ badge: some View) -> some View {
        Color.clear.frame(width: 30, height: 30).overlay(alignment: .topTrailing) { badge }
            .padding(6).background(CheckTheme.panel)
    }
}

@Suite("0.4.9 새 항목 8 — 콕만 온 자리는 빈 고리, 새 메시지는 점")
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

    @Test("콕만 온 자리는 빈 고리 — 점과 다르고 점보다 덜 눈에 띈다(파란 픽셀이 적다) · 같은 크기")
    func pokeMarkLighter() throws {
        for dark in [true, false] {
            func shot(_ m: PokeRowUnreadMark) throws -> NSBitmapImageRep {
                try #require(PM.bitmap(PM.corner(PokeRowUnreadBadge(mark: m)), dark: dark))
            }
            let poke = try shot(.pokesOnly), msg = try shot(.messages), none = try shot(.none)
            #expect(poke.tiffRepresentation != msg.tiffRepresentation, "콕과 메시지가 같은 그림이다(dark=\(dark))")
            #expect(poke.tiffRepresentation != none.tiffRepresentation, "콕 표시가 안 그려졌다(dark=\(dark))")
            #expect(poke.pixelsWide == msg.pixelsWide && poke.pixelsHigh == msg.pixelsHigh)
            let pb = PM.bluePixels(poke), mb = PM.bluePixels(msg)
            #expect(pb > 0, "빈 고리에 파란 테가 없다(dark=\(dark))")
            #expect(pb < mb, "콕이 메시지보다 더 눈에 띈다(dark=\(dark) · 콕 \(pb) · 메시지 \(mb))")
        }
    }

    @Test("소스 — 빈 고리는 같은 색 테두리만(속을 채우지 않음) · 안 셋을 고르던 장치는 남지 않음")
    func sourceRingOnly() throws {
        let menu = try CheckCoreSourceLayout.joinedSplitSource("CheckMenuView.swift")
        #expect(menu.contains(".strokeBorder(CheckTheme.accent, lineWidth: 1.5)"))
        #expect(!menu.contains("PokeMarkStyle"), "결재용 모양 고르기 장치가 남았다")
    }

    @Test("행 그림 — 메시지 · 콕만 · 없음이 서로 다르고 행 높이 그대로 · 어두운 · 밝은 같은 크기")
    func rowsRender() throws {
        let a = PM.entry("00000000-0000-0000-0000-00000000a001", "민지")
        let b = PM.entry("00000000-0000-0000-0000-00000000a002", "서준")
        let c = PM.entry("00000000-0000-0000-0000-00000000a003", "하린")
        var saves: [String: NSBitmapImageRep] = [:]
        var pair: [NSBitmapImageRep] = []
        for dark in [true, false] {
            let rows = VStack(spacing: 0) { PM.row(a, .messages); PM.row(b, .pokesOnly); PM.row(c, .none) }
            let rep = try #require(PM.bitmap(rows, dark: dark))
            pair.append(rep)
            saves[dark ? "pokemark-rows-dark" : "pokemark-rows-light"] = rep
            let m = try #require(PM.bitmap(PM.row(a, .messages), dark: dark))
            let p = try #require(PM.bitmap(PM.row(a, .pokesOnly), dark: dark))
            let n = try #require(PM.bitmap(PM.row(a, .none), dark: dark))
            #expect(m.tiffRepresentation != p.tiffRepresentation && p.tiffRepresentation != n.tiffRepresentation)
            #expect(m.pixelsHigh == n.pixelsHigh && p.pixelsHigh == n.pixelsHigh, "표시 때문에 행 높이가 바뀌었다")
        }
        #expect(pair[0].pixelsWide == pair[1].pixelsWide && pair[0].pixelsHigh == pair[1].pixelsHigh, "두 모드 구성이 다르다")
        // 모서리 확대(4배): 메시지 점 · 콕 빈 고리
        let corners = HStack(spacing: 18) {
            PM.corner(PokeRowUnreadBadge(mark: .messages))
            PM.corner(PokeRowUnreadBadge(mark: .pokesOnly))
        }.padding(10).background(CheckTheme.panel)
        var zoom: NSBitmapImageRep?
        NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
            zoom = CheckRenderSettle.bitmap(corners.environment(\.colorScheme, .dark).fixedSize(), scale: 4)
        }
        saves["pokemark-corners"] = try #require(zoom)
        if let dir = ProcessInfo.processInfo.environment["CHECK_POKEMARK_RENDER_DIR"] {
            for (name, rep) in saves {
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
