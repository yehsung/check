import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 언덕 묘기 코스(12-18 · #d_PZX2vbgQZGea) 맥 판 그림 — 디자인 확인 카드에 올릴 장면.
// 장면 `contract/hill-stunt/hill-stunt-scenes.json` ← `.claude/games-fb-1212/hill/scenes-stunt-1218.js`(JS 엔진이 고른 걸음 — 폰 둘도 같은 걸음).
// PNG 는 `CHECK_HILL_STUNT_RENDER_DIR`(없으면 임시 폴더 hill-stunt). 맥은 어두운 화면 하나.

struct HillStuntScene {
    let name: String
    let game: HillGame
    let lastFlip: HillGame.Event?
}

enum HillStuntScenes {
    static func load() throws -> [HillStuntScene] {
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
            return HillStuntScene(name: try #require(s["name"] as? String), game: game, lastFlip: lastFlip)
        }
    }
}

@MainActor
private func hsMacBitmap(_ scene: HillStuntScene, best: Int, fileName: String? = nil) throws -> NSBitmapImageRep {
    let size = MiniGameWindowLayout.canvasSize
    let pop = scene.lastFlip.map {
        HillCoffeePop(serial: $0.seq, tick: $0.tick, text: HillStuntText.pop($0.kind) ?? "", tint: HillDrawing.fuel)
    }
    let view = HillGameView(host: .inert(bestScore: best), input: MiniGameInput(), initialGame: scene.game, coffeePop: pop)
        .frame(width: size.width, height: size.height)
        .background(CheckTheme.background)
        .environment(\.colorScheme, .dark)
    let image = try #require(CheckRenderSettle.nsImage(view, scale: 2), "\(scene.name) 를 못 구웠다")
    let bitmap = try #require(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
    let dir = ProcessInfo.processInfo.environment["CHECK_HILL_STUNT_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? MiniGameSnapshots.directory("hill-stunt")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    if let png = bitmap.representation(using: .png, properties: [:]) {
        try? png.write(to: dir.appendingPathComponent(fileName ?? "mac-\(scene.name).png"))
    }
    return bitmap
}

/// 물빛(웅덩이 · 파랑이 빨강보다 60 넘게 높고 밝은) 픽셀 수.
private func hsWaterPixels(_ rep: NSBitmapImageRep) -> Int {
    let srgb = rep.converting(to: .sRGB, renderingIntent: .default) ?? rep
    guard let data = srgb.bitmapData else { return 0 }
    let spp = srgb.samplesPerPixel, row = srgb.bytesPerRow
    let off = srgb.bitmapFormat.contains(.alphaFirst) ? 1 : 0
    var n = 0
    for y in 0..<srgb.pixelsHigh {
        for x in 0..<srgb.pixelsWide {
            let i = y * row + x * spp + off
            let r = Int(data[i]), g = Int(data[i + 1]), b = Int(data[i + 2])
            if b > 150 && b > r + 60 && g > 70 { n += 1 }
        }
    }
    return n
}

/// 철제 점프대 입술 앞면 노랑(1 · 0.80 · 0.16) 화소 수.
private func hsHazardPixels(_ rep: NSBitmapImageRep) -> Int {
    let srgb = rep.converting(to: .sRGB, renderingIntent: .default) ?? rep
    guard let data = srgb.bitmapData else { return 0 }
    let spp = srgb.samplesPerPixel, row = srgb.bytesPerRow
    let off = srgb.bitmapFormat.contains(.alphaFirst) ? 1 : 0
    var n = 0
    for y in 0..<srgb.pixelsHigh {
        for x in 0..<srgb.pixelsWide {
            let i = y * row + x * spp + off
            let r = Int(data[i]), g = Int(data[i + 1]), b = Int(data[i + 2])
            if r > 230 && g > 180 && g < 225 && b < 80 { n += 1 }
        }
    }
    return n
}

@MainActor
@Suite("아잉 언덕 드라이브 묘기 코스 — 맥 판 그림(디자인 확인)", .serialized)
struct V04xxHillStuntRenderTests {
    @Test("장면 열: 시작 · 점프대 · 다리 · 골짜기 · 웅덩이 · 가속 판 · 고리 · 한 바퀴 팝 · 떨어지는 순간 · 결과(엔진 상태가 장면 이름과 맞고 그림이 그려진다)")
    func scenes() throws {
        defer { MiniGameSpaceKey.remove() }
        let scenes = try HillStuntScenes.load()
        #expect(scenes.map(\.name) == ["kicker", "bridge", "valley", "pit", "boost", "loop", "flip", "kickerRun", "kickerLip", "kickerAir", "fall", "resultFall"])
        // 시작 카드(12월 18일 코스).
        let ready = HillStuntScene(name: "start", game: HillGame(seed: 20_261_218, course: .stunt), lastFlip: nil)
        _ = try hsMacBitmap(ready, best: 2_410)
        for scene in scenes {
            let g = scene.game
            switch scene.name {
            case "kicker", "kickerAir": #expect(g.car.airborne, "점프대: 공중")
            case "kickerRun", "kickerLip": #expect(g.phase == .running && !g.car.airborne, "점프대 앞 · 뜀판 위: 땅에 붙어 달린다")
            case "bridge": #expect((g.stunt?.touched.count ?? 0) >= 3, "다리 위: 밟은 널 셋")
            case "loop": #expect(g.stunt?.loop != nil, "고리 안")
            case "flip": #expect(scene.lastFlip != nil && g.tick - (scene.lastFlip?.tick ?? 0) == 18, "한 바퀴 뒤 18걸음 — 팝이 떠 있다")
            case "fall":
                if case .over = g.phase {} else { Issue.record("떨어지는 순간은 끝 연출(over) 중이어야 한다") }
                #expect(g.endReason == .pit && g.crashCause == .gap)
                #expect(HillStuntText.endBubble(g) == "으악, 떨어졌어요")
            case "resultFall": #expect(g.phase == .result && g.endReason == .pit && g.crashCause == .gap)
            default: #expect(g.phase == .running)
            }
            let bitmap = try hsMacBitmap(scene, best: 2_410)
            if scene.name == "pit" { #expect(hsWaterPixels(bitmap) > 300, "웅덩이 물이 그려진다") }
        }
    }

    /// 점프대는 철제 하나(대표 #d_0aeDIZHSXfto "철제 점프대로 하기") — 큰 점프대 입술 장면에 입술 앞면 노랑 검정 빗금이 선다.
    @Test("점프대는 철제 — 큰 점프대 입술 · 공중 장면에 노랑 빗금 면이 그려진다 · 기준선: 점프대 없는 고리 장면엔 없다")
    func steelKicker() throws {
        defer { MiniGameSpaceKey.remove() }
        let scenes = try HillStuntScenes.load()
        for name in ["kickerLip", "kickerAir"] {
            let scene = try #require(scenes.first { $0.name == name })
            #expect(hsHazardPixels(try hsMacBitmap(scene, best: 2_410)) > 40, "\(name): 입술 앞면 노랑 빗금이 없다")
        }
        let loop = try #require(scenes.first { $0.name == "loop" })
        #expect(hsHazardPixels(try hsMacBitmap(loop, best: 2_410)) < 10, "점프대 없는 장면에 노랑 면이 있다(재는 법이 틀렸다)")
    }
}
