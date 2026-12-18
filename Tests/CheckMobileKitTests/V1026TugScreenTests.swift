import CheckCore
@testable import CheckMobileKit
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

// 아잉 줄다리기 새 판(디자인 확정 #d_GyLV4nDDYMBE ⑦ · 12-11) — 밧줄 · 리본 · 두 아잉이가 함께 끌리는 배치 · 위 막대 점 · 박자 점 · 그림 저장소(굽지 않기).

@Suite("1.0.26 — 줄다리기 새 판: 함께 끌리는 밧줄 · 위 막대 · 박자 점 · 그림은 서버에서")
struct V1026TugScreenTests {
    @Test("배치: 줄 자리만큼 밧줄 · 리본 · 두 아잉이가 같은 거리로 내 쪽(왼쪽)으로 · 바닥 선은 제자리 · 선 밖은 안 간다")
    func layoutMovesTogether() {
        let layout = GamesTugLayout(width: 360, height: 330)
        #expect(layout.ribbonX(0) == 180 && layout.myLineX < 180 && layout.opponentLineX > 180)
        #expect(abs((layout.myLineX + layout.opponentLineX) / 2 - 180) < 0.001, "두 선은 가운데에서 같은 거리")
        let p = 6
        let moved = [layout.ribbonX(p) - layout.ribbonX(0), layout.myFigureX(p) - layout.myFigureX(0),
                     layout.opponentFigureX(p) - layout.opponentFigureX(0)]
        #expect(moved.allSatisfy { abs($0 - moved[0]) < 0.001 } && moved[0] < 0, "셋이 같은 거리로 왼쪽")
        #expect(abs(layout.ribbonX(TugRules.line) - layout.myLineX) < 0.001, "다 끌면 리본이 내 선 위")
        #expect(layout.ribbonX(99) == layout.ribbonX(TugRules.line) && layout.ribbonX(-99) == layout.ribbonX(-TugRules.line))
        let bar = GamesTugBarLayout(width: 300)
        #expect(bar.dotX(0) == 150 && bar.dotX(TugRules.line) == 150 - bar.reach && bar.dotX(-TugRules.line) == 150 + bar.reach)
        #expect(abs(bar.zoneWidth - (150 - bar.reach)) < 0.001)
    }

    @Test("박자 점: 처음엔 빈 점 12 · 진행 중엔 최근 끝난 박자 + 앞으로 셋 · 다 끝나면 마지막 12 · 맞춤 수")
    func beatDots() {
        #expect(GamesTugBeatDots.dots([]) == Array(repeating: .upcoming, count: 12))
        let five: [TugRules.Grade] = [.great, .miss, .good, .ok, .slip]
        #expect(GamesTugBeatDots.dots(five) == [.hit, .missed, .hit, .hit, .hit] + Array(repeating: .upcoming, count: 7))
        let twenty = Array(repeating: TugRules.Grade.great, count: 19) + [.miss]
        let mid = GamesTugBeatDots.dots(twenty)
        #expect(mid.count == 12 && mid.suffix(3) == [.upcoming, .upcoming, .upcoming] && mid[8] == .missed)
        let all = Array(repeating: TugRules.Grade.good, count: TugRules.beats)
        #expect(GamesTugBeatDots.dots(all) == Array(repeating: .hit, count: 12))
        #expect(GamesTugBeatDots.hitCount(five) == 4 && TugNoticeText.beatsHit(4, of: 5) == "박자 맞춤 4/5")
    }

    @Test("힘 글: +3 딱! · +2 · +1 늦음/빠름 · 놓침 · 미끄러짐")
    func powerLabels() {
        #expect(TugNoticeText.powerLabel(hit: 0, extra: 0) == "+3 딱!")
        #expect(TugNoticeText.powerLabel(hit: 90, extra: 0) == "+2")
        #expect(TugNoticeText.powerLabel(hit: 150, extra: 0) == "+1 늦음")
        #expect(TugNoticeText.powerLabel(hit: -150, extra: 0) == "+1 빠름")
        #expect(TugNoticeText.powerLabel(hit: nil, extra: 0) == "놓침")
        #expect(TugNoticeText.powerLabel(hit: 0, extra: 1) == "+2 미끄러짐")
        #expect(TugNoticeText.roundOf(2, rounds: 3) == "세 판 중 2판" && TugNoticeText.roundOf(1, rounds: 1).isEmpty)
    }

    @Test("그림 저장소: 이름 · 경로 · 비율 검사 · 주입 폴더 · 없는 개체면 캐시를 지우고 벡터로 · 번들에 그림이 없다")
    func artStore() throws {
        #expect(GamesYutTugArt.Kind.yutBoard.remotePath == "yut/board.webp" && GamesYutTugArt.Kind.tugRope.fileName == "tug_rope.webp")
        #expect(GamesYutTugArt.remoteURL(.tugMe, projectURL: URL(string: "https://x.supabase.co")!).absoluteString
                == "https://x.supabase.co/storage/v1/object/public/game-art/tug/tug_me.webp")
        #expect(GamesYutTugArt.isAcceptable(pixelWidth: 400, pixelHeight: 1792, kind: .yutStick))
        #expect(!GamesYutTugArt.isAcceptable(pixelWidth: 400, pixelHeight: 400, kind: .yutStick), "시트가 아닌 그림은 버린다")
        #expect(GamesYutTugArt.isAcceptable(pixelWidth: 1024, pixelHeight: 360, kind: .tugFloor))
        #expect(!GamesYutTugArt.isAcceptable(pixelWidth: 1000, pixelHeight: 1000, kind: .tugFloor))

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("yuttug-art-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try png(width: 300, height: 278).write(to: dir.appendingPathComponent("tug_tug_me.png"))
        let injected = GamesYutTugArt(injectedDirectory: dir, cacheDirectory: dir.appendingPathComponent("cache"), readsCache: false,
                                      usesNetwork: false)
        #expect(injected.image(.tugMe)?.width == 300 && injected.image(.tugBot) == nil, "주입 폴더의 그림만 · 없는 것은 벡터")
        #expect(injected.sprites().loadedCount == 1)

        let cacheDir = dir.appendingPathComponent("cache2", isDirectory: true)
        let store = GamesYutTugArt(injectedDirectory: nil, cacheDirectory: cacheDir, readsCache: true, usesNetwork: false)
        #expect(store.absorb(kind: .tugRibbon, status: 200, data: try png(width: 220, height: 194), etag: "\"a\"") == .replace)
        #expect(store.image(.tugRibbon) != nil && FileManager.default.fileExists(atPath: store.cacheFile(.tugRibbon).path))
        #expect(store.absorb(kind: .tugRibbon, status: 404, data: Data()) == .revert)
        #expect(store.image(.tugRibbon) == nil && !FileManager.default.fileExists(atPath: store.cacheFile(.tugRibbon).path))
        #expect(store.absorb(kind: .tugRibbon, status: 500, data: Data()) == .keep)
        #expect(store.absorb(kind: .yutStick, status: 200, data: try png(width: 400, height: 400)) == .keep, "비율이 틀리면 안 바꾼다")

        // 굽지 않기: 앱 번들 그림 폴더에 새 판 그림이 없다.
        let art = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/CheckMobileKit/Resources/Art")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: art.path)) ?? []
        #expect(!names.contains { $0.hasPrefix("yut_") || $0.hasPrefix("tug_") || $0.contains("stick_") }, "\(names.filter { $0.contains("tug") })")
    }

    @Test("판 화면 탭 막대: 줄다리기 판은 숨긴다(소스가 부른다)")
    func tabBar() throws {
        #expect(TabBarPolicy.hidesTabBar(on: .tugMatch))
        let src = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/CheckMobileKit/Games/GamesTugMatch.swift"), encoding: .utf8)
        #expect(src.contains(".hidesTabBar(for: .tugMatch)") && src.contains("GamesResultOverlay(") && src.contains("GamesResultActions("))
        #expect(src.contains("GamesYutTugArt.shared.refreshIfNeeded"))
    }

    private func png(width: Int, height: Int) throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.5, green: 0.4, blue: 0.9, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(ctx.makeImage())
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }
}

@Suite("1.0.26 — 줄다리기 새 판: 다 끌어도 이긴 쪽 아잉이가 판 안에 남는다")
struct V1026TugFigureBoundsTests {
    @Test("끝까지 끌린 순간 두 아잉이의 가운데가 판 안 · 진 쪽은 가운데를 넘어온다")
    func figuresStayInside() {
        for width in [CGFloat(340), 360, 390] {
            let layout = GamesTugLayout(width: width, height: 330)
            for p in [-TugRules.line, 0, TugRules.line] {
                #expect(layout.myFigureX(p) > 0 && layout.opponentFigureX(p) < width, "w \(width) p \(p)")
            }
            #expect(layout.opponentFigureX(TugRules.line) < layout.opponentLineX, "진 상대는 제 선을 넘어 끌려온다")
            #expect(layout.myFigureX(-TugRules.line) > layout.myLineX, "내가 지면 내가 끌려간다")
        }
    }
}

@Suite("1.0.26 — 줄다리기 캡처 장면: 서버 판 원문이 앱 디코더로 선다")
struct V1026TugDemoSceneTests {
    @Test("판 중 · 판 사이 쉼 · 이김 2:1 — 원문이 풀리고 판 번호 · 판 결과가 맞다 · 연습은 원문이 없다")
    func scenes() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let me = "00000000-0000-4000-8000-0000000000d1"
        for (scene, round, wins, status) in [(MobileDemoPhone1018Route.Scene.tugPlaying, 2, 1, "active"), (.tugBreak, 2, 1, "active"),
                                             (.tugWon, 3, 2, "finished")] {
            let json = try #require(MobileDemoPhone1018Route.tugStateJSON(scene, myID: me, nowMs: 1_800_000_000_000))
            let state = try decoder.decode(TugStatePayload.self, from: Data(json.utf8))
            #expect(state.roundNo == round && state.status == status, "\(scene)")
            #expect(state.roundOutcomes.filter { $0 == .win }.count == wins, "\(scene)")
        }
        #expect(MobileDemoPhone1018Route.tugStateJSON(.tugPractice, myID: me, nowMs: 0) == nil)
        #expect(MobileDemoPhone1018Route(demoRoute: "games/tug/match/break")?.tugScene == .tugBreak)
        #expect(MobileDemoPhone1018Route(demoRoute: "games/mahjong")?.tugScene == nil)
    }
}
