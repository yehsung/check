import AppKit
@testable import CheckCore
import CheckMobileShared
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 언덕 묘기 코스(12-18 · #d_PZX2vbgQZGea) 아이폰 판 그림 — 디자인 확인 카드에 올릴 장면(어두운 · 밝은).
// 장면은 맥 `V04xxHillStuntRenderTests` 와 같은 `contract/hill-stunt/hill-stunt-scenes.json`(같은 걸음 → 같은 장).
// PNG 는 `CHECK_HILL_STUNT_RENDER_DIR`(없으면 임시 폴더 check-snapshots/hill-stunt).

private struct HSPScene {
    let name: String
    let game: HillGame
    let lastFlip: HillGame.Event?
}

private func hspScenes() throws -> [HSPScene] {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let data = try Data(contentsOf: root.appendingPathComponent("contract/hill-stunt/hill-stunt-scenes.json"))
    let doc = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let scenes = try #require(doc["scenes"] as? [[String: Any]])
    return try scenes.map { s in
        let seedText = try #require(s["seed"] as? String)
        let seed = try #require(UInt64(seedText))
        var game = HillGame(seed: seed, course: .stunt)
        if let startN = s["startN"] as? NSNumber {
            game.startForTesting(placingCarAt: startN.int64Value * HillTerrain.node)
        } else {
            game.action()
        }
        let inputs = ((s["inputs"] as? [NSNumber]) ?? []).map(\.intValue)
        var lastFlip: HillGame.Event?
        var seen = game.eventCount
        var i = 0
        while i + 1 < inputs.count {
            for _ in 0..<inputs[i + 1] {
                if game.phase == .running { game.setControls(gas: inputs[i] & 1 != 0, brake: inputs[i] & 2 != 0) }
                game.step()
                for e in game.events(after: seen) { if case .flip = e.kind { lastFlip = e } }
                seen = game.eventCount
            }
            i += 2
        }
        return HSPScene(name: try #require(s["name"] as? String), game: game, lastFlip: lastFlip)
    }
}

@MainActor
private func hspBitmap(_ scene: HSPScene, scheme: ColorScheme) throws -> NSBitmapImageRep {
    let canvasSize = CGSize(width: 358, height: 370)   // 390pt 폰(V1024HillPhoneTests 와 같은 틀)
    let margin: CGFloat = 16, gap: CGFloat = 12
    let pop = scene.lastFlip.map {
        GamesHillCoffeePop(serial: $0.seq, tick: $0.tick, text: HillStuntText.pop($0.kind) ?? "", tint: .fuel)
    }
    let content = VStack(spacing: gap) {
        GamesHillCanvas(game: scene.game, bestScore: 2_410, reduceMotion: true, coffeePop: pop)
            .frame(width: canvasSize.width, height: canvasSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        GamesHillPedalRow(gasHeld: scene.game.gasHeld, brakeHeld: scene.game.brakeHeld, onPedal: { _, _ in })
            .frame(width: canvasSize.width)
    }
    .padding(margin)
    .frame(width: canvasSize.width + margin * 2, height: margin + canvasSize.height + gap + GamesHillPedalRow.height + margin)
    .background(scheme == .dark ? Color.black : Color(.sRGB, red: 0.95, green: 0.95, blue: 0.97, opacity: 1))
    .environment(\.colorScheme, scheme)
    // 굳은 장(첫 두 장은 다른 경로로 구워진다 — 연속 두 장이 같을 때까지, 최소 3장 · 최대 6장. V1024HillPhoneTests 와 같은 법).
    var last: Data?
    var image: NSImage?
    for pass in 1...6 {
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let next = renderer.nsImage else { break }
        let bytes = next.tiffRepresentation
        image = next
        if pass >= 3, bytes == last { break }
        last = bytes
    }
    let tiff = try #require(image?.tiffRepresentation, "\(scene.name) 를 못 구웠다")
    let bitmap = try #require(NSBitmapImageRep(data: tiff))
    let base = ProcessInfo.processInfo.environment["CHECK_HILL_STUNT_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots/hill-stunt", isDirectory: true)
    try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    if let png = bitmap.representation(using: .png, properties: [:]) {
        try? png.write(to: base.appendingPathComponent("iphone-\(scheme == .dark ? "dark" : "light")-\(scene.name).png"))
    }
    return bitmap
}

@MainActor
@Suite("아잉 언덕 드라이브 묘기 코스 — 아이폰 판 그림(디자인 확인)", .serialized)
struct V1027HillStuntPhoneRenderTests {
    @Test("장면 열셋(큰 점프대 셋 포함) × 어두운 · 밝은: 두 모드는 같은 장면(같은 걸음)이고 색만 다르다", arguments: [ColorScheme.dark, .light])
    func scenes(scheme: ColorScheme) throws {
        var scenes = try hspScenes()
        scenes.insert(HSPScene(name: "start", game: HillGame(seed: 20_261_218, course: .stunt), lastFlip: nil), at: 0)
        #expect(scenes.map(\.name) == ["start", "kicker", "bridge", "valley", "pit", "boost", "loop", "flip", "kickerRun", "kickerLip", "kickerAir", "fall", "resultFall"])
        for scene in scenes {
            let bitmap = try hspBitmap(scene, scheme: scheme)
            #expect(bitmap.pixelsWide == 390 * 2, "\(scene.name): 폭 390pt")
        }
        let fall = try #require(scenes.first { $0.name == "fall" })
        if case .over = fall.game.phase {} else { Issue.record("떨어지는 순간은 끝 연출(over) 중이어야 한다") }
        #expect(HillStuntText.endBubble(fall.game) == "으악, 떨어졌어요")
    }
}
