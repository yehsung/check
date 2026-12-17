import AppKit
@testable import CheckCore
import CheckMobileShared
import Foundation
import SwiftUI
import Testing
@testable import CheckMobileKit

// 아잉 박치기 축구 — 폰 판 화면 **렌더**(연습 셋 · 1:1 판 · 가림막 · 느린 연결 · 결과 · 다시 켬 '—' · 벡터 폴백) × SE(375) · 큰 폰(430) × 다크 · 라이트.
// 몸통은 폰 판 화면과 **같은 함수**(`GamesSoccerMatchModel.practice` · `.duel` → `GamesSoccerMatchColumn`)로 그린다. 1:1 판은 진짜 코어 스토어 둘을
// 가짜 서버(계약 계산) · 메모리 채널 위에서 굴려 세운다. 그림은 `CHECK_SOCCER_ART_DIR`(시안 그림을 `<이름>@3x.png` 로 둔 폴더)에서 읽고,
// 없으면 벡터로 그린다. PNG 는 `CHECK_SOCCER_RENDER_DIR`(없으면 임시 폴더)에 남긴다 — 낱장 넷 + 네 장을 나란히 붙인 한 장.
// 대표 상시 규칙(어두운 · 밝은 모드는 색 · 질감만 다르고 구성이 같다)은 '잉크 자리'(배경과 다른 픽셀) 겹침으로 잰다 — 기준선은 구성이 다른 두 장.
// ⚠️ macOS ImageRenderer 는 글자 스타일을 맥 크기로 잡는다 — 폰보다 글자가 조금 작게 나올 수 있다(배치 · 색 · 겹은 같다).

private struct SCRError: Error { let what: String }

enum SCRMode: String, CaseIterable, Sendable {
    case dark, light
    var scheme: ColorScheme { self == .dark ? .dark : .light }
    var background: Color { GamesSoccerPalette.color(MobileThemePalette.background, scheme) }
    var backgroundRGB: (r: Int, g: Int, b: Int) {
        let rgb = self == .dark ? MobileThemePalette.background.dark : MobileThemePalette.background.light
        return (Int((rgb.r * 255).rounded()), Int((rgb.g * 255).rounded()), Int((rgb.b * 255).rounded()))
    }
    var surfaceRGB: (r: Int, g: Int, b: Int) {
        let rgb = self == .dark ? MobileThemePalette.surface.dark : MobileThemePalette.surface.light
        return (Int((rgb.r * 255).rounded()), Int((rgb.g * 255).rounded()), Int((rgb.b * 255).rounded()))
    }
}

/// 굳은 장(첫 두 장은 다른 경로로 구워진다 — 연속 두 장이 같을 때까지, 최소 3장 · 최대 6장).
@MainActor
func scrBitmap(_ view: some View, _ what: String) throws -> NSBitmapImageRep {
    var last: Data?
    var image: NSImage?
    var passes = 0
    while passes < 6 {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let next = renderer.nsImage else { break }
        passes += 1
        let bytes = next.tiffRepresentation
        image = next
        if passes >= 3, bytes == last { break }
        last = bytes
    }
    guard let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { throw SCRError(what: what) }
    return rep
}

private var scrOutputDir: URL {
    let base = ProcessInfo.processInfo.environment["CHECK_SOCCER_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.temporaryDirectory.appendingPathComponent("check-snapshots/soccer-render-ios", isDirectory: true)
    try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    return base
}

private func scrSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: scrOutputDir.appendingPathComponent("\(name).png"))
}

/// 낱장 여럿을 가로로 붙인 한 장(위 맞춤 · 사이 24px · 회색 바탕).
private func scrSaveSheet(_ bitmaps: [NSBitmapImageRep], _ name: String) {
    let gap = 24
    let width = bitmaps.reduce(0) { $0 + $1.pixelsWide } + gap * (bitmaps.count + 1)
    let height = (bitmaps.map(\.pixelsHigh).max() ?? 0) + gap * 2
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
    ctx.setFillColor(CGColor(srgbRed: 0.5, green: 0.5, blue: 0.52, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    var x = gap
    for rep in bitmaps {
        guard let cg = rep.cgImage else { continue }
        ctx.draw(cg, in: CGRect(x: x, y: height - gap - rep.pixelsHigh, width: rep.pixelsWide, height: rep.pixelsHigh))
        x += rep.pixelsWide + gap
    }
    guard let out = ctx.makeImage() else { return }
    scrSave(NSBitmapImageRep(cgImage: out), name)
}

/// sRGB 8비트 픽셀 읽기(좌표는 **pt** — 2배 그림이라 픽셀은 ×2).
struct SCRImage {
    let width: Int
    let height: Int
    private let bytes: [UInt8]
    private let bytesPerRow: Int
    private let samples: Int
    private let offset: Int

    init(_ rep: NSBitmapImageRep) throws {
        let srgb = rep.converting(to: .sRGB, renderingIntent: .default) ?? rep
        guard srgb.bitsPerSample == 8, !srgb.isPlanar, srgb.samplesPerPixel >= 3, let data = srgb.bitmapData else {
            throw SCRError(what: "pixel format")
        }
        width = srgb.pixelsWide
        height = srgb.pixelsHigh
        bytesPerRow = srgb.bytesPerRow
        samples = srgb.samplesPerPixel
        offset = srgb.bitmapFormat.contains(.alphaFirst) ? 1 : 0
        bytes = Array(UnsafeBufferPointer(start: data, count: bytesPerRow * height))
    }

    func rgb(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        let i = y * bytesPerRow + x * samples + offset
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    /// 두 그림에서 갈린 픽셀 수(채널 합 차 > 24) — 사각형(pt) 안.
    func diffCount(_ other: SCRImage, in rect: CGRect) -> Int {
        guard width == other.width, height == other.height else { return Int.max }
        let x0 = max(0, Int(rect.minX * 2)), x1 = min(width, Int(rect.maxX * 2))
        let y0 = max(0, Int(rect.minY * 2)), y1 = min(height, Int(rect.maxY * 2))
        guard x0 < x1, y0 < y1 else { return 0 }
        var n = 0
        for y in y0..<y1 {
            for x in x0..<x1 {
                let a = rgb(x, y), b = other.rgb(x, y)
                if abs(a.r - b.r) + abs(a.g - b.g) + abs(a.b - b.b) > 24 { n += 1 }
            }
        }
        return n
    }

    /// 잉크 자리(배경과 채널 합 차 > 18) — 사각형(pt) 밖은 뺀다.
    func inkMask(background bg: (r: Int, g: Int, b: Int), excluding hole: CGRect) -> [Bool] {
        var mask = [Bool](repeating: false, count: width * height)
        let hx0 = Int(hole.minX * 2), hx1 = Int(hole.maxX * 2), hy0 = Int(hole.minY * 2), hy1 = Int(hole.maxY * 2)
        for y in 0..<height {
            for x in 0..<width {
                if x >= hx0, x < hx1, y >= hy0, y < hy1 { continue }
                let c = rgb(x, y)
                mask[y * width + x] = abs(c.r - bg.r) + abs(c.g - bg.g) + abs(c.b - bg.b) > 18
            }
        }
        return mask
    }

    /// 글자 · 기호 · 그림 자리(바탕과도 면과도 채널 합 차 > 60) — 사각형(pt) 밖은 뺀다. 면 · 테 · 밝은 판의 옅은 들림 그림자(질감 — 대표 규칙이
    /// 두 모드에 다르게 허락한 것)는 세지 않는다. 새 디자인(12-08) 밝은 판은 면(#F8F6FC)과 바탕(#EEEAF7)이 가까워 `inkMask`(> 18)가 면 · 그림자
    /// 가장자리를 모드마다 다르게 세었다(같은 구성인데 어긋남 0.074 — 구성이 다른 장 0.143 의 절반을 넘음).
    func glyphMask(background bg: (r: Int, g: Int, b: Int), surface sf: (r: Int, g: Int, b: Int), excluding hole: CGRect) -> [Bool] {
        var mask = [Bool](repeating: false, count: width * height)
        let hx0 = Int(hole.minX * 2), hx1 = Int(hole.maxX * 2), hy0 = Int(hole.minY * 2), hy1 = Int(hole.maxY * 2)
        for y in 0..<height {
            for x in 0..<width {
                if x >= hx0, x < hx1, y >= hy0, y < hy1 { continue }
                let c = rgb(x, y)
                mask[y * width + x] = abs(c.r - bg.r) + abs(c.g - bg.g) + abs(c.b - bg.b) > 60
                    && abs(c.r - sf.r) + abs(c.g - sf.g) + abs(c.b - sf.b) > 60
            }
        }
        return mask
    }
}

/// 두 잉크 자리의 겹침(교집합 / 합집합).
func scrIoU(_ a: [Bool], _ b: [Bool]) -> Double {
    guard a.count == b.count else { return 0 }
    var both = 0, either = 0
    for i in 0..<a.count where a[i] || b[i] {
        either += 1
        if a[i] && b[i] { both += 1 }
    }
    return either == 0 ? 1 : Double(both) / Double(either)
}

/// 시안 그림 폴더(있으면) — 없으면 벡터.
@MainActor
private func scrSprites(_ backdrop: BumpSoccerBackdrop) -> GamesSoccerSprites {
    guard let dir = ProcessInfo.processInfo.environment["CHECK_SOCCER_ART_DIR"] else { return GamesSoccerSprites() }
    return GamesSoccerArt(cacheDirectory: URL(fileURLWithPath: dir, isDirectory: true), readsCache: true, usesNetwork: false)
        .sprites(for: backdrop)
}

/// 폰 한 화면 폭의 판 몸통(폰 판 화면과 같은 부품 · 같은 여백).
@MainActor
private func scrColumn(_ model: GamesSoccerMatchModel, sprites: GamesSoccerSprites, width: CGFloat, _ mode: SCRMode) -> some View {
    GamesSoccerMatchColumn(model: model, sprites: sprites, players: GamesSoccerFaces.players(), screenWidth: width)
        .padding(.horizontal, GamesSoccerLayout.sideMargin)
        .padding(.bottom, 12)
        .frame(width: width)
        .background(mode.background)
        .environment(\.colorScheme, mode.scheme)
}

/// 한 장면을 SE · 큰 폰 × 다크 · 라이트로 굽고 남긴다. 반환 = [폭: [모드: 그림]].
@MainActor
@discardableResult
private func scrShoot(_ name: String, _ model: GamesSoccerMatchModel, sprites: GamesSoccerSprites) throws
    -> [CGFloat: [SCRMode: SCRImage]] {
    var out: [CGFloat: [SCRMode: SCRImage]] = [:]
    var sheet: [NSBitmapImageRep] = []
    for width in [CGFloat(375), 430] {
        for mode in SCRMode.allCases {
            let rep = try scrBitmap(scrColumn(model, sprites: sprites, width: width, mode), "\(name)-\(Int(width))-\(mode.rawValue)")
            scrSave(rep, "\(name)-\(Int(width))-\(mode.rawValue)")
            sheet.append(rep)
            out[width, default: [:]][mode] = try SCRImage(rep)
        }
    }
    scrSaveSheet(sheet, "sheet-\(name)")
    return out
}

/// 캔버스 자리(pt — 몸통 안).
private func scrCanvasRect(width: CGFloat) -> CGRect {
    let L = GamesSoccerLayout.self
    let canvas = L.canvasSize(screenWidth: width)
    return CGRect(x: L.sideMargin, y: L.topGap + L.peopleRowHeight + L.canvasGap, width: canvas.width, height: canvas.height)
}

/// 다크 · 라이트 잉크 겹침(캔버스 밖 — 사람 줄 · 단추 줄 · 아래 줄).
private func scrModeIoU(_ shots: [CGFloat: [SCRMode: SCRImage]], width: CGFloat) -> Double {
    guard let dark = shots[width]?[.dark], let light = shots[width]?[.light] else { return 0 }
    let hole = scrCanvasRect(width: width)
    return scrIoU(dark.inkMask(background: SCRMode.dark.backgroundRGB, excluding: hole),
                  light.inkMask(background: SCRMode.light.backgroundRGB, excluding: hole))
}

/// 두 모드 글자 · 기호 자리 겹침(`glyphMask`) — 판 캔버스 칸은 뺀다.
private func scrModeGlyphIoU(_ shots: [CGFloat: [SCRMode: SCRImage]], width: CGFloat) -> Double {
    guard let dark = shots[width]?[.dark], let light = shots[width]?[.light] else { return 0 }
    let hole = scrCanvasRect(width: width)
    return scrIoU(dark.glyphMask(background: SCRMode.dark.backgroundRGB, surface: SCRMode.dark.surfaceRGB, excluding: hole),
                  light.glyphMask(background: SCRMode.light.backgroundRGB, surface: SCRMode.light.surfaceRGB, excluding: hole))
}

/// 연습 봇(쉬움 골이 나는 단순한 꼴).
@MainActor
private func scrDrivePractice(_ m: GamesSoccerPracticeModel, frames: Int) {
    let step: Int64 = 1_000_000_000 / 30
    for f in 0..<frames where m.phase != .finished {
        m.setButton(.right, pressed: f % 90 < 60)
        m.setButton(.left, pressed: f % 90 >= 60)
        if f % 7 == 0 { m.setButton(.kick, pressed: true) }
        if f % 23 == 0 { m.setButton(.jump, pressed: true) }
        m.advance(nanoseconds: step)
    }
    m.setButton(.right, pressed: false)
    m.setButton(.left, pressed: false)
}

@MainActor
private func scrPractice(_ label: String, level: BumpSoccerPracticeLevel, seed: UInt64) -> (GamesSoccerPracticeModel, AingSharedStorage) {
    let storage = BaseStub.makeStorage(label)
    let m = GamesSoccerPracticeModel(defaults: storage.defaults)
    m.makeSeed = { seed }
    m.start(level)
    return (m, storage)
}

@MainActor
@Suite("박치기 축구 폰 렌더 — 연습 · 1:1 · 가림막 · 느린 연결 · 결과 · '—' · 벡터 × SE · 큰 폰 × 다크 · 라이트", .serialized)
struct V1024SoccerRenderTests {
    /// 12-07 K5: 골대 기둥 · 크로스바 끝 캡은 몸 **앞**에 그린다. 없으면 골대 앞에 선 아잉이 기둥을 가려 공이 몸을 뚫고 들어간 것처럼 보인다.
    /// 잼: 몸을 기둥 위에 둔 장 A 와 멀리 둔 장 B — 기둥 띠 가운데(x 22.5~25.5)는 같아야 하고(앞 기둥이 덮음), 바로 옆(x 30~40 · 같은 높이)은
    /// 달라야 한다(★ 기준선: 몸이 정말 그 높이 · 그 자리에 있다).
    @Test("앞 기둥: 기둥 위에 선 몸이 기둥 띠를 못 가린다 (기준선: 기둥 옆은 몸이 보인다)")
    func frontPostCoversBody() throws {
        let logical = GamesSoccerPainter.logicalSize
        // 골대 그림 = 꽉 찬 자홍 한 장(앞 띠가 몸을 덮으면 띠 안은 자홍뿐이다 — 그물 구멍 없이 잰다).
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let solid = try #require(CGContext(data: nil, width: 102, height: 240, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        solid.setFillColor(CGColor(srgbRed: 0.85, green: 0.1, blue: 0.75, alpha: 1))
        solid.fill(CGRect(x: 0, y: 0, width: 102, height: 240))
        let goal = try #require(solid.makeImage())
        func canvas(leftX: Double) throws -> SCRImage {
            var pose = GamesSoccerScene.kickoffPose
            pose.leftX = leftX
            var scene = GamesSoccerScene(backdrop: .dusk, pose: pose)
            scene.showsMeMarker = false
            let view = GamesSoccerCanvas(scene: scene, sprites: GamesSoccerSprites(goal: goal), players: GamesSoccerPlayers())
                .frame(width: logical.width, height: logical.height)
            return try SCRImage(try scrBitmap(view, "post-\(leftX)"))
        }
        let onPost = try canvas(leftX: 24), away = try canvas(leftX: 200)
        let post = CGRect(x: 22.5, y: 196, width: 3, height: 78)
        let beside = CGRect(x: 30, y: 196, width: 10, height: 78)
        #expect(onPost.diffCount(away, in: beside) > 40, "★ 기준선: 기둥 옆에 몸이 안 보인다 — 몸이 그 자리에 없다")
        #expect(onPost.diffCount(away, in: post) == 0, "몸이 앞 기둥을 가렸다 — \(onPost.diffCount(away, in: post))px")
    }

    /// 12-07 K5: 최종 보고 뒤 다시 켠 앱의 점수판은 0:0 · 1:00 이 아니라 '—'. 잼: '—' 장은 점수 · 시계 값을 바꿔도 픽셀이 같다
    /// (★ 기준선: '—' 가 아니면 점수를 바꾸면 픽셀이 바뀐다).
    @Test("점수판 '—': 모르는 점수 · 시계는 값을 바꿔도 같은 그림 · 보이스오버 '결과 확인 중' (기준선: 아는 점수는 바뀜)")
    func unknownScoreboardHidesNumbers() throws {
        let logical = GamesSoccerPainter.logicalSize
        func canvas(_ edit: (inout GamesSoccerScene) -> Void) throws -> SCRImage {
            var scene = GamesSoccerScene(backdrop: .night, pose: GamesSoccerScene.kickoffPose)
            scene.chipText = BumpSoccerNoticeText.duelChip
            edit(&scene)
            let view = GamesSoccerCanvas(scene: scene, sprites: GamesSoccerSprites(), players: GamesSoccerPlayers())
                .frame(width: logical.width, height: logical.height)
            return try SCRImage(try scrBitmap(view, "score"))
        }
        let all = CGRect(origin: .zero, size: logical)
        let known0 = try canvas { $0.myGoals = 0; $0.theirGoals = 0; $0.clockText = "1:00" }
        let known3 = try canvas { $0.myGoals = 3; $0.theirGoals = 1; $0.clockText = "0:12" }
        #expect(known0.diffCount(known3, in: all) > 30, "★ 기준선: 점수를 바꿔도 그림이 같다 — 이 시험은 '—' 를 못 가른다")
        let unknown0 = try canvas { $0.scoreUnknown = true; $0.myGoals = 0; $0.theirGoals = 0; $0.clockText = "1:00" }
        let unknown3 = try canvas { $0.scoreUnknown = true; $0.myGoals = 3; $0.theirGoals = 1; $0.clockText = "0:12" }
        #expect(unknown0.diffCount(unknown3, in: all) == 0, "'—' 인데 점수 · 시계가 보인다")
        #expect(unknown0.diffCount(known0, in: all) > 30, "'—' 장이 0:0 장과 같다")
        var s = GamesSoccerScene(backdrop: .night, pose: GamesSoccerScene.kickoffPose)
        s.scoreUnknown = true
        #expect(GamesSoccerText.canvasAccessibility(s) == BumpSoccerDuelText.resultChecking)
    }

    /// 연습 세 하늘 + 정지 + 결과 + 벡터 폴백. 대표 규칙: 다크 · 라이트 구성이 같다(잉크 겹침) — ★ 기준선: 단추 줄을 결과 단추로 바꾼 장과의 겹침은 낮다.
    @Test("연습 렌더: 보통(해질녘) 판 · 어려움(밤) 정지 · 쉬움(아침) 결과 · 벡터 폴백 — 두 모드 구성 같음 (기준선: 구성이 다른 장)")
    func practiceRenders() throws {
        let players = GamesSoccerFaces.players()
        let (normal, s1) = scrPractice("r-normal", level: .normal, seed: 20_261_208)
        scrDrivePractice(normal, frames: 30 * 7)
        let playing = try #require(GamesSoccerMatchModel.practice(normal, players: players, myName: "나", myCharacter: nil))
        let shotPlaying = try scrShoot("practice-normal-playing", playing, sprites: scrSprites(.dusk))

        let (hard, s2) = scrPractice("r-hard", level: .hard, seed: 20_261_209)
        scrDrivePractice(hard, frames: 30 * 4)
        hard.pause()
        let paused = try #require(GamesSoccerMatchModel.practice(hard, players: players, myName: "나", myCharacter: nil))
        #expect(paused.cover == .paused && paused.controls == .buttons(enabled: false))
        try scrShoot("practice-hard-paused", paused, sprites: scrSprites(.night))

        let (easy, s3) = scrPractice("r-easy", level: .easy, seed: 20_261_207)
        let clock = SCBox<TimeInterval>(50)
        easy.uptime = { clock.value }
        scrDrivePractice(easy, frames: 30 * 200)
        #expect(easy.phase == .finished)
        clock.value += 1.1
        var result = try #require(GamesSoccerMatchModel.practice(easy, players: players, myName: "나", myCharacter: nil))
        if case .result(let p, let s, _, let e) = result.controls { result.controls = .result(primary: p, secondary: s, unlocked: true, primaryEnabled: e) }
        let shotResult = try scrShoot("practice-easy-result", result, sprites: scrSprites(.morning))

        let (vector, s4) = scrPractice("r-vector", level: .easy, seed: 20_261_210)
        scrDrivePractice(vector, frames: 30 * 3)
        let vectorModel = try #require(GamesSoccerMatchModel.practice(vector, players: players, myName: "나", myCharacter: nil))
        try scrShoot("practice-easy-vector", vectorModel, sprites: GamesSoccerSprites())

        for width in [CGFloat(375), 430] {
            // 글자 · 기호 자리로 잰다(새 디자인 12-08 — 면 · 밝은 판 들림 그림자는 질감이라 빼고, 들어가는 요소 · 자리 · 글만 본다).
            let same = scrModeGlyphIoU(shotPlaying, width: width)
            let hole = scrCanvasRect(width: width)
            let dark = SCRMode.dark
            let mixed = scrIoU(
                try #require(shotPlaying[width]?[.dark]).glyphMask(background: dark.backgroundRGB, surface: dark.surfaceRGB, excluding: hole),
                try #require(shotResult[width]?[.dark]).glyphMask(background: dark.backgroundRGB, surface: dark.surfaceRGB, excluding: hole))
            // 어긋남(1 − 겹침)으로 잰다: 같은 구성의 두 모드 어긋남이 단추 줄만 바꾼 장 어긋남의 절반도 안 돼야 한다.
            // (덧셈 문턱 0.1 은 SE 폭에서 단추 줄 두 꼴이 비슷한 넓이라 0.099 로 걸렸다 — 375: 0.038 vs 0.137 · 430: 0.038 vs 0.235.
            //  12-08 새 색 · 글자 자리: 375 에서 0.085 vs 0.78.)
            #expect((1 - same) * 2 < 1 - mixed, "폭 \(width): 다크 · 라이트 구성 어긋남 \(1 - same) 이 구성이 다른 장 어긋남 \(1 - mixed) 의 절반을 넘는다")
            #expect(same > 0.7, "폭 \(width): 다크 · 라이트 구성 겹침 \(same)")
            #expect(shotPlaying[width]?[.dark]?.height == shotPlaying[width]?[.light]?.height)
        }
        for s in [s1, s2, s3, s4] { BaseStub.tearDown(host: "soccer-render.stub.invalid", storage: s) }
    }

    /// 1:1 렌더: 판(해질녘/밤) · 상대 끊김 가림막 · 느린 연결 · 결과 · 다시 켬 '—'. 사람 줄 기기 글자 · 판돈 0 아래 줄 숨김.
    @Test("1:1 렌더: 판 · 가림막 · 느린 연결 · 결과 · 다시 켬 '—' — 두 모드 구성 같음")
    func duelRenders() async throws {
        // 판 + 가림막.
        let (server, clock, hub, net, a, b) = try await scPlayingPair("r-duel", phoneA: true)
        for step in 0..<(30 * 4) {
            scBot(a, step: step); scBot(b, step: step)
            a.tick(); b.tick(); net.step()
            await scSettle(server, [a, b])
            clock.advance(1.0 / 30)
        }
        let backdrop = try #require(a.match?.backdrop)
        #expect(backdrop == .dusk || backdrop == .night, "1:1 판은 해질녘/밤 — \(backdrop)")
        a.pump(now: clock.up)
        let playing = try #require(GamesSoccerMatchModel.duel(store: a, now: clock.up, myName: "나", myCharacter: nil))
        #expect(playing.footer == nil && playing.right.name.hasSuffix("· 맥") && playing.cover == .none)
        let shotPlaying = try scrShoot("duel-playing", playing, sprites: scrSprites(backdrop))
        // 상대(맥)가 멎는다 — 폰만 굴린다.
        var curtainSeen = false
        for _ in 0..<(30 * 8) {
            a.tick(); net.step()
            await scSettle(server, [a])
            clock.advance(1.0 / 30)
            if a.waitLevel == .curtain { curtainSeen = true; break }
        }
        #expect(curtainSeen, "상대가 멎었는데 가림막이 안 섰다 — \(String(describing: a.waitLevel))")
        a.pump(now: clock.up)
        let curtain = try #require(GamesSoccerMatchModel.duel(store: a, now: clock.up, myName: "나", myCharacter: nil))
        if case .curtain(let mine, _, _) = curtain.cover {
            #expect(!mine && curtain.right.trouble == GamesSoccerText.disconnected)
        } else {
            Issue.record("가림막이 아니다 — \(curtain.cover)")
        }
        try scrShoot("duel-curtain", curtain, sprites: scrSprites(backdrop))
        _ = hub
        a.reset()
        b.reset()

        // 느린 연결(왕복 > 300ms — 늦음 10걸음).
        do {
            let clock = SCClock()
            let server = SCServer(clock: clock)
            let hub = MemoryLockstepHub()
            let net = SCDelivery(hub: hub, lag: 10)
            let (p, _, _) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "r-slow-a", phone: true)
            let (m, _, _) = scStore(server: server, clock: clock, hub: hub, userID: scUserB, label: "r-slow-b", phone: false)
            try await scAcceptedPair(server, a: p, b: m)
            for _ in 0..<(30 * 12) {
                p.tick(); m.tick(); net.step()
                await scSettle(server, [p, m])
                if p.screen == .slowLink { break }
                clock.advance(1.0 / 30)
            }
            #expect(p.screen == .slowLink, "느린 연결 화면이 안 섰다 — \(p.screen)")
            let slow = try #require(GamesSoccerMatchModel.duel(store: p, now: clock.up, myName: "나", myCharacter: nil))
            if case .slow = slow.cover {} else { Issue.record("느린 연결 겹이 아니다 — \(slow.cover)") }
            #expect(slow.left.trouble == GamesSoccerText.slow)
            try scrShoot("duel-slow", slow, sprites: scrSprites(p.match?.backdrop ?? .dusk))
            p.reset()
            m.reset()
        }

        // 결과(본 시간 10초 판을 끝까지).
        do {
            let (server, clock, _, net, p, m) = try await scPlayingPair("r-result", liveTicks: 1_200, phoneA: true)
            var step = 0
            while !(p.match?.isFinished == true && m.match?.isFinished == true), step < 30 * 60 {
                scBot(p, step: step); scBot(m, step: step)
                p.tick(); m.tick(); net.step()
                await scSettle(server, [p, m])
                clock.advance(1.0 / 30)
                step += 1
            }
            #expect(p.match?.isFinished == true)
            clock.advance(1.1)
            var result = try #require(GamesSoccerMatchModel.duel(store: p, now: clock.up, myName: "나", myCharacter: nil))
            #expect(result.scene.result != nil && result.footer == nil)
            if case .result(let a, let b, _, let e) = result.controls { result.controls = .result(primary: a, secondary: b, unlocked: true, primaryEnabled: e) }
            try scrShoot("duel-result", result, sprites: scrSprites(p.match?.backdrop ?? .dusk))
            p.reset()
            m.reset()
        }

        // 다시 켬 — 내 final 이 서버에 있다(K4) → '—' · 결과 확인 중.
        do {
            let (server, clock, hub, _, p, m) = try await scPlayingPair("r-k4", phoneA: true)
            p.reset()
            clock.advance(6)
            server.markFinal(scUserA)
            let (revived, _, _) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "r-k4-revived", phone: true)
            await revived.refreshDoor(force: true)
            await revived.loadLobby(users: true)
            await scSettle(server, [revived])
            let waiting = try #require(GamesSoccerMatchModel.duel(store: revived, now: clock.up, myName: "나", myCharacter: nil))
            #expect(waiting.scene.scoreUnknown)
            try scrShoot("duel-relaunch-waiting", waiting, sprites: scrSprites(revived.match?.backdrop ?? .dusk))
            revived.reset()
            m.reset()
        }

        // 12-08 게임 추가 ①: 판 도중 다시 켬 — lost_state 기권 답을 기다리는 동안(답이 안 온다 · 503) 가운데 카드 '결과 확인 중…' ·
        // 점수판 · 시계 '—'. ★ 기준선: 같은 판에서 기권 깃발만 끈 장('곧 시작해요')과 캔버스가 갈린다.
        do {
            let (server, clock, hub, _, p, m) = try await scPlayingPair("r-lost", phoneA: true)
            p.reset()
            clock.advance(6)
            let (revived, _, host) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "r-lost-revived", phone: true)
            let resigns = SFBox(0)
            MobileStubURLProtocol.register(host: host) { [server] request in
                let rpc = request.rpcName ?? request.path
                if rpc == "bump_soccer_resign" {
                    resigns.value += 1
                    return MobileStubResponse(status: 503, body: Data("{}".utf8))
                }
                return server.handle(caller: scUserA, rpc: rpc, body: request.bodyText)
            }
            await revived.refreshDoor(force: true)
            await revived.loadLobby(users: true)
            await scWait("기권 시도") { resigns.value > 0 }
            await scSettle(server, [revived])
            let waiting = try #require(GamesSoccerMatchModel.duel(store: revived, now: clock.up, myName: "나", myCharacter: nil))
            #expect(waiting.scene.scoreUnknown && waiting.cover == .waiting(line: BumpSoccerDuelText.resultChecking,
                                                                           subline: BumpSoccerDuelText.resultSoon), "\(waiting.cover)")
            let shot = try scrShoot("duel-restart-resign-waiting", waiting, sprites: scrSprites(revived.match?.backdrop ?? .dusk))
            // 12-08 세 기기 같은 규칙: '결과 확인 중…' 카드 동안 판 화면의 [기권](코어 canResign)은 꺼진다.
            #expect(!revived.canResign, "기권 답을 기다리는 판에 [기권]이 켜져 있다")
            var plain = try #require(revived.match)
            plain.lostStateResignSent = false
            revived.match = plain
            #expect(revived.canResign, "★ 기준선: 기권 깃발이 없는 진행 판은 [기권]이 켜진다")
            let old = try #require(GamesSoccerMatchModel.duel(store: revived, now: clock.up, myName: "나", myCharacter: nil))
            let oldShot = try scrShoot("baseline-restart-getready", old, sprites: scrSprites(revived.match?.backdrop ?? .dusk))
            for width in [CGFloat(375), 430] {
                for mode in SCRMode.allCases {
                    let d = try #require(shot[width]?[mode]).diffCount(try #require(oldShot[width]?[mode]), in: scrCanvasRect(width: width))
                    print("[박치기 폰 12-08 ①] 다시 켬 기권 답 기다림 vs 기준선 '곧 시작해요' — 폭 \(Int(width)) \(mode.rawValue) 캔버스 갈림 \(d)")
                    #expect(d > 500, "폭 \(width) \(mode.rawValue): 가운데 카드가 '곧 시작해요' 장과 같다(\(d))")
                }
                // 다크 · 라이트 구성 겹침(scrModeIoU)은 여기서 재지 않는다 — 꺼진 단추 줄 글이 옅어 잉크 겹침이 0.23 으로 나온다(구성은
                // 같다 — 12-08 렌더를 직접 봄). 기존 'duel-relaunch-waiting' 장도 같은 까닭으로 겹침을 재지 않는다.
            }
            revived.reset()
            m.reset()
            MobileStubURLProtocol.unregister(host: host)
        }

        // 12-08(맥 d1404e8c 짝): 판이 서기 전 90초 판 — 판 안 시계는 판 행 규칙 값(1:30) · 준비 안 함(30초)으로 끝난 판 — 점수 줄 숨긴 낮은 카드.
        var shotNoShow: [CGFloat: [SCRMode: SCRImage]] = [:]
        do {
            let clock = SCClock()
            let server = SCServer(clock: clock, liveTicks: 10_800)
            let (p, _, _) = scStore(server: server, clock: clock, hub: nil, userID: scUserA, label: "r-noshow-a", phone: true)
            let (m, _, _) = scStore(server: server, clock: clock, hub: nil, userID: scUserB, label: "r-noshow-b", phone: false)
            try await scAcceptedPair(server, a: p, b: m)
            await scSettle(server, [p, m])
            let waiting = try #require(GamesSoccerMatchModel.duel(store: p, now: clock.up, myName: "나", myCharacter: nil))
            #expect(waiting.scene.clockText == "1:30" && !waiting.scene.scoreUnknown, "판 전 시계 — \(waiting.scene.clockText)")
            try scrShoot("duel-prestart-90s", waiting, sprites: scrSprites(p.match?.backdrop ?? .dusk))
            for _ in 0..<40 where p.match?.isFinished != true {
                p.tick()
                await scSettle(server, [p])
                clock.advance(1)
            }
            #expect(p.match?.endReason == .noShow, "준비 안 함으로 안 끝났다 — \(String(describing: p.match?.endReason))")
            clock.advance(1.1)
            var result = try #require(GamesSoccerMatchModel.duel(store: p, now: clock.up, myName: "나", myCharacter: nil))
            #expect(result.scene.result?.hidesScore == true && result.scene.clockText == "1:30")
            if case .result(let a, let b, _, let e) = result.controls { result.controls = .result(primary: a, secondary: b, unlocked: true, primaryEnabled: e) }
            shotNoShow = try scrShoot("duel-noshow-result", result, sprites: scrSprites(p.match?.backdrop ?? .dusk))
            // 12-08 게임 추가 ②: 112 카드 — 같은 끝난 판 값에서 '둘 다 준비 안 함' · '느린 연결로 끝'(무효 머리 글)만 바꿔 화면 모델로 굽는다.
            let ended = try #require(p.match)
            for (name, edit) in [("duel-noshow-both-result", { (m: inout BumpSoccerDuelMatch) in m.meReady = false; m.opponentReady = false }),
                                 ("duel-slowlink-result", { (m: inout BumpSoccerDuelMatch) in m.endReason = .slowLink; m.outcome = .draw }),
                                 // 판돈 있는 느린 연결 — 사유가 두 줄('… · 판돈을 돌려받았어요')인 가장 긴 갈래.
                                 ("duel-slowlink-staked-result", { (m: inout BumpSoccerDuelMatch) in
                                     m.endReason = .slowLink; m.outcome = .draw; m.stake = 10 })] {
                var changed = ended
                edit(&changed)
                p.match = changed
                var model = try #require(GamesSoccerMatchModel.duel(store: p, now: clock.up, myName: "나", myCharacter: nil))
                #expect(model.scene.result?.hidesScore == true, "\(name): 점수 줄을 안 숨긴다")
                if case .result(let a, let b, _, let e) = model.controls { model.controls = .result(primary: a, secondary: b, unlocked: true, primaryEnabled: e) }
                print("[박치기 폰 12-08 ②] \(name) — 머리 글 \(model.scene.result?.headline ?? "-") · 사유 '\(model.scene.result?.reason ?? "")' · 아랫줄 '\(model.scene.result?.footnote ?? "")'")
                let shot = try scrShoot(name, model, sprites: scrSprites(changed.backdrop))
                for width in [CGFloat(375), 430] {
                    #expect(scrModeIoU(shot, width: width) > 0.7, "폭 \(width) \(name): 다크 · 라이트 구성 겹침 \(scrModeIoU(shot, width: width))")
                }
            }
            p.match = ended
            p.reset()
            m.reset()
        }

        for width in [CGFloat(375), 430] {
            #expect(scrModeIoU(shotPlaying, width: width) > 0.7, "폭 \(width): 1:1 판 다크 · 라이트 구성 겹침 \(scrModeIoU(shotPlaying, width: width))")
            #expect(scrModeIoU(shotNoShow, width: width) > 0.7, "폭 \(width): 준비 안 함 결과 다크 · 라이트 구성 겹침 \(scrModeIoU(shotNoShow, width: width))")
        }
    }
}
