import AppKit
import Foundation
import SceneKit
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 순록 아잉이 맥 가지 검토(2026-11-23) 수리의 못 — 그 결함을 잡는 시험이다(수리를 되돌리면 빨갛다 — 기준선을 같이 둔다). 네트워크 · 사용자 도메인 · 창은 안 탄다.
// 근무 시계 캡슐이 R1B 목 띠 · 금방울을 덮었다(빼빼로 상자 로고와 같은 결함) → 몸(발굽) 아래 빈 자리로 내린다(방울과 발굽 사이는 라벨보다 낮다).
// 실제 앱 씬(`makeScene`) · 실제 오버레이 뷰를 쓴다.

// MARK: - ① 근무 시계 자리

@MainActor
@Suite(.serialized) struct ReindeerTimerPlacementTests {
    static let reindeer = CharacterCatalog.builtInReindeerAing
    static let id = CharacterCatalog.reindeerAingID

    static func isCollarRed(_ r: Int, _ g: Int, _ b: Int, _ a: Int) -> Bool {
        a > 200 && r > 110 && g < 90 && b < 100 && r > g + 60
    }

    /// 금방울(0xF2C14E · 짙은 0xB58A20). 밤색 털(0xA86F48 — g−b 39) · 배 털 · 주둥이 · 뿔(크림)은 g−b 가 작아 안 걸린다.
    static func isBellGold(_ r: Int, _ g: Int, _ b: Int, _ a: Int) -> Bool {
        a > 200 && r > 150 && g > 110 && g - b > 70 && r >= g
    }

    struct Band {
        var top = 1.0
        var bottom = 0.0
        var isEmpty: Bool { top >= bottom }
        mutating func add(rows: ClosedRange<Int>, height h: Int) {
            top = min(top, Double(rows.lowerBound) / Double(h))
            bottom = max(bottom, Double(rows.upperBound + 1) / Double(h))
        }
        func overlaps(_ lo: Double, _ hi: Double) -> Bool { hi > top && lo < bottom }
    }

    /// 가장 진한 줄(`counts` 최댓값)에서 위아래로 `minimum` 이상인 줄을 이어 붙인 띠(틈 `gap` 줄까지 건넌다). 얼굴의 작은 빨강(입 등)이나
    /// 눈 반짝 같은 떨어진 점은 목 띠 · 방울 띠에 안 붙는다 — 목 띠는 몸 폭을 감아 가장 진하고, 방울(가운데 r 0.082)은 금빛이 가장 넓다.
    static func run(_ counts: [Int], minimum: Int = 3, gap: Int = 2) -> ClosedRange<Int>? {
        guard let peak = counts.indices.max(by: { counts[$0] < counts[$1] }), counts[peak] >= minimum else { return nil }
        var lo = peak, hi = peak
        while let next = (1...(gap + 1)).map({ lo - $0 }).first(where: { $0 >= 0 && counts[$0] >= minimum }) { lo = next }
        while let next = (1...(gap + 1)).map({ hi + $0 }).first(where: { $0 < counts.count && counts[$0] >= minimum }) { hi = next }
        return lo...hi
    }

    /// 앱 구도(패널 140×170 @2x)로 R1B(목 띠 · 금방울)를 입힌 순록의 부유 쉼 · 꼭대기(+0.07 — `CheckCharacter3DScene` bob 의 양 끝)를 그려
    /// 목 띠 빨강 · 금방울 띠와 몸 아래 끝을 잰다. 코 상수와 무관하게 R1B 를 잰다(아잉 씬에 `ReindeerAingFinish.apply(style:)` — 프레이밍 내림 포함).
    static func bellsScene() throws -> SCNScene {
        let scene = try V0354GoldAing3DTests.scene(CharacterCatalog.builtInAing)
        try #require(ReindeerAingFinish.apply(to: try V0354GoldAing3DTests.character(scene), style: .brownWithBells), "R1B 를 못 입혔다")
        return scene
    }

    /// 발굽(0x4B3024 — 짙은 밤색). 눈(검정)도 걸리므로 방울 띠 아래 줄만 센다(`measure`).
    static func isHoof(_ r: Int, _ g: Int, _ b: Int, _ a: Int) -> Bool {
        a > 200 && max(r, g, b) < 100 && r > b + 8 && r >= g
    }

    static func measure() throws -> (red: Band, gold: Band, hoof: Band, bodyBottom: Double) {
        let panel = CheckOverlayController.panelSize
        let size = CGSize(width: panel.width * 2, height: panel.height * 2)
        let scene = try Self.bellsScene()
        let character = try V0354GoldAing3DTests.character(scene)
        let base = character.simdPosition.y
        defer { character.simdPosition.y = base }
        var red = Band(), gold = Band(), hoof = Band()
        var bodyBottom = 0.0
        for dy: Float in [0, 0.07] {
            character.simdPosition.y = base + dy
            let image = try V0359Rainbow3DTests.render(scene, size: size)
            let px = V0354GoldAingArtTests.rgba(image)
            let w = image.width, h = image.height
            var redCounts = [Int](repeating: 0, count: h), goldCounts = [Int](repeating: 0, count: h), hoofCounts = [Int](repeating: 0, count: h)
            for y in 0..<h {
                var ink = 0
                for x in 0..<w {
                    let o = (y * w + x) * 4
                    let (r, g, b, a) = (Int(px[o]), Int(px[o + 1]), Int(px[o + 2]), Int(px[o + 3]))
                    if Self.isCollarRed(r, g, b, a) { redCounts[y] += 1 }
                    if Self.isBellGold(r, g, b, a) { goldCounts[y] += 1 }
                    if Self.isHoof(r, g, b, a) { hoofCounts[y] += 1 }
                    if a > 8 { ink += 1 }
                }
                if ink > 0 { bodyBottom = max(bodyBottom, Double(y + 1) / Double(h)) }
            }
            if let rows = Self.run(redCounts) { red.add(rows: rows, height: h) }
            if let rows = Self.run(goldCounts) {
                gold.add(rows: rows, height: h)
                // 방울 띠 아래만(눈 · 코의 짙은 화소를 안 센다).
                let below = hoofCounts.indices.map { $0 > rows.upperBound ? hoofCounts[$0] : 0 }
                if let hoofRows = Self.run(below) { hoof.add(rows: hoofRows, height: h) }
            }
        }
        return (red, gold, hoof, bodyBottom)
    }

    @Test("근무 시계: 순록(R1B)을 입으면 라벨이 몸(발굽) 아래 빈 자리에 선다(쉼 · 부유 꼭대기 모두 목 띠 · 방울 · 발굽과 안 겹친다 · 패널 안 — 방울과 발굽 사이는 라벨보다 낮다) — 옛 자리 0.49 는 목 띠 · 방울을 덮는다(기준선) · 띠 없는 코 모양과 다른 캐릭터는 0.49 · 실제 뷰가 착용 캐릭터로 고른다")
    func timerSitsBelowTheCollarBells() throws {
        // 코 상수와 무관하게 R1B(목 띠 · 방울)를 잰다 — 카드 답으로 상수가 바뀌어도 이 시험은 고칠 곳이 아니다.
        let panel = CheckOverlayController.panelSize
        let label = NSHostingView(rootView: CheckOverlayTimerLabel(text: "88:88")).fittingSize
        let half = Double(label.height) / 2 / Double(panel.height)
        let (red, gold, hoof, bodyBottom) = try Self.measure()
        let fraction = Double(CheckOverlayCharacterView.timerVerticalFraction(characterID: Self.id, reindeerNose: .brownWithBells))
        let old = Double(CheckOverlayCharacterView.timerVerticalFraction)
        print(String(format: "[reindeer-fix] 목 띠 빨강 %.3f…%.3f · 금방울 %.3f…%.3f · 발굽 %.3f…%.3f · 몸 아래 끝 %.3f · 라벨 높이 %.1fpt(반 %.3f) · 순록 라벨 %.3f…%.3f · 옛 %.3f…%.3f",
                     red.top, red.bottom, gold.top, gold.bottom, hoof.top, hoof.bottom, bodyBottom, label.height, half,
                     fraction - half, fraction + half, old - half, old + half))
        #expect(!red.isEmpty && red.bottom - red.top > 0.02, "전제: 목 띠 빨강을 못 쟀다(\(red.top)…\(red.bottom))")
        #expect(!gold.isEmpty && gold.bottom - gold.top > 0.04, "전제: 금방울을 못 쟀다(\(gold.top)…\(gold.bottom))")
        let collarBottom = max(red.bottom, gold.bottom)
        #expect(fraction - half >= collarBottom + 0.01, "순록 근무 시계(\(fraction - half)…)가 목 띠 · 방울(…\(collarBottom))과 겹친다")
        #expect(fraction + half <= 0.98, "순록 근무 시계가 패널 아래로 나간다(…\(fraction + half))")
        #expect(!hoof.isEmpty, "전제: 발굽을 못 쟀다")
        // 방울 아래 끝과 발굽 위 끝 사이(배 털)는 라벨보다 낮다 — 거기 두면 발굽을 덮는다(그래서 몸 아래 빈 자리 — 빼빼로와 같은 길).
        #expect(hoof.top - collarBottom < 2 * half, "방울과 발굽 사이(\(hoof.top - collarBottom))에 라벨(\(2 * half))이 들어간다 — 배 털 위로 올릴 수 있다")
        #expect(fraction - half >= max(bodyBottom, hoof.bottom) + 0.01, "순록 근무 시계(\(fraction - half)…)가 발굽 · 몸(…\(bodyBottom))과 겹친다")
        if let dir = ReindeerAingMac3DTests.evidenceDirectory {
            // 사람이 보는 그림: 앱 구도(패널 140×170 @2x) 위에 실제 라벨 부품을 새 자리 · 옛 자리에 얹는다.
            let still = NSImage(cgImage: try V0359Rainbow3DTests.render(try Self.bellsScene(), size: CGSize(width: panel.width * 2, height: panel.height * 2)),
                                size: panel)
            for (name, y) in [("new", fraction), ("old", old)] {
                let mock = ZStack {
                    Image(nsImage: still).resizable().frame(width: panel.width, height: panel.height)
                    CheckOverlayTimerLabel(text: CheckOverlayTimeFormatter.text(2 * 3_600 + 17 * 60))
                        .position(x: panel.width / 2, y: panel.height * y)
                }
                .frame(width: panel.width, height: panel.height)
                .background(Color(red: 0.11, green: 0.11, blue: 0.12))
                let renderer = ImageRenderer(content: mock)
                renderer.scale = 2
                let image = try #require(renderer.cgImage)
                try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
                try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("timer-\(name)-reindeer-R1B@2x.png"))
            }
        }
        // 기준선: 옛 자리 0.49 는 목 띠 빨강 · 금방울과 겹친다(그래서 옮겼다).
        #expect(red.overlaps(old - half, old + half) && gold.overlaps(old - half, old + half),
                "기준선: 옛 자리 \(old) 가 목 띠 · 방울과 안 겹친다 — 재기가 눈이 멀었다")
        // 띠 · 방울이 없는 코 모양(R1 · R1P · R1N)과 다른 캐릭터는 그대로 0.49 · 빼빼로는 0.75 그대로.
        for style in ReindeerNoseStyle.allCases where !style.hasCollarBells {
            #expect(CheckOverlayCharacterView.timerVerticalFraction(characterID: Self.id, reindeerNose: style) == CheckOverlayCharacterView.timerVerticalFraction,
                    "\(style.draftLabel) 은 띠가 없는데 시계 자리가 바뀌었다")
        }
        #expect(CheckOverlayCharacterView.timerVerticalFraction(characterID: Self.id, reindeerNose: .brownWithBells)
                == CheckOverlayCharacterView.reindeerBellsTimerVerticalFraction)
        for other in [CharacterCatalog.builtInAingID, CharacterCatalog.devAingID, CharacterCatalog.santaAingID, CharacterCatalog.goldAingID] {
            #expect(CheckOverlayCharacterView.timerVerticalFraction(characterID: other) == CheckOverlayCharacterView.timerVerticalFraction, "\(other) 의 시계 자리가 바뀌었다")
        }
        #expect(CheckOverlayCharacterView.timerVerticalFraction(characterID: CharacterCatalog.peperoAingID) == CheckOverlayCharacterView.peperoTimerVerticalFraction)
        // 부르는 자리: 실제 오버레이 뷰(3D 는 아직 안 선 상태 — 라벨만 그린다)가 착용 캐릭터로 자리를 고른다.
        func capsuleCenter(_ worn: String) throws -> Double {
            let defaults = CheckTestScratch.defaults("reindeer-timer-\(worn)")
            defaults.set(worn, forKey: CharacterSelection.defaultsKey)
            let view = CheckOverlayCharacterView(elapsedSeconds: 3_600 + 23 * 60, isActive: false, characterDefaults: defaults)
                .frame(width: panel.width, height: panel.height)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            let px = V0354GoldAingArtTests.rgba(image)
            var rows = [Int]()
            for y in 0..<image.height {
                var ink = 0
                for x in 0..<image.width where px[(y * image.width + x) * 4 + 3] > 60 { ink += 1 }
                if ink > 20 { rows.append(y) }
            }
            let lo = try #require(rows.min(), "\(worn): 라벨이 안 그려졌다"), hi = try #require(rows.max())
            return (Double(lo + hi) / 2 + 0.5) / Double(image.height)
        }
        let worn = try capsuleCenter(Self.id), plain = try capsuleCenter(CharacterCatalog.builtInAingID)
        let wornExpected = Double(CheckOverlayCharacterView.timerVerticalFraction(characterID: Self.id))   // 앱의 코 상수가 고른 자리
        print(String(format: "[reindeer-fix] 그려진 라벨 가운데: 순록 %.3f(기대 %.3f · 코 %@) · 아잉 %.3f", worn, wornExpected, ReindeerAingArt.noseStyle.draftLabel, plain))
        #expect(abs(worn - wornExpected) < 0.03, "순록을 입었는데 그려진 라벨 가운데가 \(worn) 다(기대 \(wornExpected))")
        #expect(abs(wornExpected - (ReindeerAingArt.noseStyle.hasCollarBells ? fraction : old)) < 1e-9, "앱의 코 상수가 고른 자리가 띠 유무와 안 맞는다")
        #expect(abs(plain - old) < 0.03, "아잉 라벨 가운데가 \(plain) 다(기대 \(old))")
    }
}
