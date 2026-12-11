import AppKit
import Foundation
import ImageIO
import Metal
import SceneKit
import Testing
import UniformTypeIdentifiers
@testable import check
@testable import CheckCore

// A13 눈사람 아잉이 — 맥 몫(걷는 몸 · 초상 받기 · 능력 번호 13). 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기".
// 정본 `.claude/feature-survey-1206/android/android-v14-a13-done.md` §2 · §3 · §4 · §5 · §6. 공용 몫 시험은 `SnowmanRemoteArtCoreTests`.
//  ① 카탈로그: 맥 카탈로그엔 눈사람(3D)이 있고 코어 내장 열엔 없다 · 입은 눈사람이 아잉으로 접히지 않는다 · 번들 칸의 폴더는 그대로.
//  ② 능력 번호 13: 번들 실재 목록엔 없고 합친 목록엔 있다 · 맥 상점 13.
//  ③ 앱 혼자 칸을 세우지 않는다: 고르기 · 상점 자리표시는 서버 행 · 보유 · 착용일 때만 — 지금 서버 응답(눈사람 칸 없음)이면 12 빌드와 같다.
//  ④ 초상: 받기 전 = 아잉 기본 초상 · 200 정사각 192+ 만 바꾼다 · 404 · 304 · 5xx · 못 쓰는 그림은 그대로(지우지 않는다) · 조건부 요청 ·
//     훑기(그릴 수 있는 목록 · 아는 캐릭터)는 받기를 열지 않는다 · 남의 착용은 이니셜이 아니다.
//  ⑤ 3D: 얼굴 재질 = 무지개 합성 디퓨즈 + 눈사람 셰이더 + 밝기 맵 · 표식 · 렌더(흰 배 · 빨간 목도리 · 늘어진 끝) · 엔진 교체.

@Suite(.serialized) @MainActor struct SnowmanAingMacTests {
    static let id = "aing_snowman"
    static let appSize = CGSize(width: 280, height: 340)

    // MARK: ① 카탈로그

    @Test("카탈로그: 맥 카탈로그엔 눈사람(3D · '눈사람 아잉이' · 마감 standard)이 있고 코어 내장 열엔 없다 · 두 번 더해도 하나 · 번들 칸 폴더 그대로")
    func catalogHasTheSnowman() throws {
        for catalog in [CheckMascotAssets.catalog, CharacterCatalog.load()] {
            let manifest = try #require(catalog.manifest(id: Self.id))
            #expect(manifest.kind == .scene3D && manifest.displayName == "눈사람 아잉이")
            #expect(manifest.finish == .standard, "눈사람은 코어 마감 열거에 넣지 않는다(맥만 id 로 가른다)")
            #expect(catalog.entry(id: Self.id)?.directory == nil)
            #expect(catalog.allIDs.filter { $0 == Self.id }.count == 1)
        }
        #expect(!CharacterCatalog.builtIns.map(\.id).contains(Self.id))
        let base = CharacterCatalog(manifests: [])
        #expect(base.manifest(id: Self.id) == nil)
        let once = base.withMacRemoteArtCharacters()
        #expect(once.withMacRemoteArtCharacters().allIDs == once.allIDs, "두 번 더해도 하나")
        #expect(once.allIDs == base.allIDs + [Self.id], "내장 순서 그대로 · 눈사람은 뒤")
        // 번들 칸(폴더가 있는 스프라이트 캐릭터)의 폴더가 다시 만든 카탈로그에서도 그대로다.
        let bundled = CheckMascotAssets.catalog
        for id in bundled.allIDs where bundled.entry(id: id)?.directory != nil {
            #expect(bundled.entry(id: id)?.directory != nil)
            #expect(bundled.atlasURL(for: id) == CharacterCatalog.load().atlasURL(for: id), "\(id) 아틀라스 경로가 바뀌었다")
        }
    }

    @Test("입은 눈사람은 아잉으로 접히지 않는다(카탈로그에 있다) · 모르는 id 는 그대로 아잉")
    func wornSnowmanIsKept() throws {
        let suite = "snowman-mac-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Self.id, forKey: CheckMascotAssets.selectionDefaultsKey)
        #expect(CheckMascotAssets.resolvedCharacterID(defaults: defaults) == Self.id)
        defaults.set("aing_snowman_x", forKey: CheckMascotAssets.selectionDefaultsKey)
        #expect(CheckMascotAssets.resolvedCharacterID(defaults: defaults) == CharacterCatalog.builtInAingID)
    }

    // MARK: ② 능력 번호 13

    @MainActor
    @Test("능력 번호 13: 번들 실재 목록엔 눈사람이 없고(그림이 번들에 없다) 합친 목록 끝에 있다 · 번호 13 · 맥 상점이 13 을 싣는다")
    func protocolThirteen() {
        let bundled = CheckMascotAssets.drawableCharacterIDs()
        #expect(!bundled.contains(Self.id))
        #expect(WorkTimerStore.bundledDrawableCharacterIDs == bundled + [Self.id])
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: bundled) == ShopWire.reindeerProtocol, "기준선: 번들만이면 12")
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: WorkTimerStore.bundledDrawableCharacterIDs) == ShopWire.snowmanProtocol)
        #expect(V0317ShopTests.plainStore().shopProtocolVersion == ShopWire.snowmanProtocol)
    }

    // MARK: ③ 앱 혼자 칸을 세우지 않는다

    @Test("고르기 판정: 눈사람은 서버 행 · 보유 · 착용일 때만 선다 — 로드 전 · 빈 서버 · 뽑기가 연 것만으로는 안 선다")
    func listedOnlyWhenTheServerSaysSo() {
        let row = ShopCharacterRow(id: Self.id, price: nil, owned: false)
        for loaded in [false, true] {
            for gacha in [false, true] {
                #expect(!WorkTimerStore.isCharacterListed(Self.id, shopLoaded: loaded, gachaAvailable: gacha, owned: [], rows: []),
                        "로드 \(loaded) · 뽑기 \(gacha)")
            }
        }
        #expect(WorkTimerStore.isCharacterListed(Self.id, shopLoaded: true, gachaAvailable: false, owned: [], rows: [row]), "서버 행")
        #expect(WorkTimerStore.isCharacterListed(Self.id, shopLoaded: true, gachaAvailable: false, owned: [Self.id], rows: []), "가짐")
        #expect(WorkTimerStore.isCharacterListed(Self.id, shopLoaded: false, gachaAvailable: false, owned: [], rows: [], wearing: Self.id), "입음")
    }

    @MainActor
    @Test("지금 서버(눈사람 칸 없음): 고르기 · 상점 자리표시가 눈사람 없는 목록과 같다 · 칸이 든 응답이면 상점에 잠긴 칸으로 선다")
    func pickerAndShopMatchTheTwelveBuild() {
        let store = V0317ShopTests.plainStore()
        let catalog = CheckMascotAssets.catalog
        #expect(!store.characterPickerIDs.contains(Self.id))
        #expect(!store.shopGridRows(catalog: catalog).map(\.id).contains(Self.id), "읽기 전 자리표시에 눈사람 칸")
        store.shopLoaded = true
        store.shopCharacters = [ShopCharacterRow(id: "aing_gold", price: nil, owned: false, gachaOnly: true)]
        #expect(!store.characterPickerIDs.contains(Self.id))
        #expect(!store.shopGridRows(catalog: catalog).map(\.id).contains(Self.id))
        store.shopCharacters.append(ShopCharacterRow(id: Self.id, price: nil, owned: false))
        #expect(store.characterPickerIDs.contains(Self.id), "서버가 실어 준 눈사람이 고르기에 안 선다")
        let cell = store.shopGridRows(catalog: catalog).first { $0.id == Self.id }
        #expect(cell?.owned == false, "서버가 실어 준 눈사람 칸이 상점에 잠긴 칸으로 안 선다")
    }

    // MARK: ④ 초상

    static func png(_ width: Int, _ height: Int) throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.9, green: 0.95, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(ctx.makeImage())
        let data = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
        return data as Data
    }

    static func store() throws -> SnowmanArt {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("snowman-art-\(UUID().uuidString)", isDirectory: true)
        return SnowmanArt(cacheDirectory: dir, readsCache: true, usesNetwork: false)
    }

    @Test("초상: 받기 전 = 아잉 기본 초상(같은 표정) · 200 정사각 192+ 면 받은 초상 · 404 · 304 · 5xx 는 그대로(지우지 않는다)")
    func portraitFallsBackToAingAndKeepsOn404() throws {
        let art = try Self.store()
        #expect(art.portraitURL(.neutral) == CheckMascotAssets.url(for: .neutral))
        #expect(art.portraitURL(.negative) == CheckMascotAssets.url(for: .negative))
        #expect(CheckMascotAssets.url(for: .neutral) != nil && CheckMascotAssets.url(for: .neutral) != CheckMascotAssets.url(for: .negative))
        #expect(art.absorb(kind: .neutral, status: 200, data: try Self.png(256, 256), etag: "\"e1\"", lastModified: "Thu, 10 Dec 2026 00:00:00 GMT") == .replace)
        #expect(art.portraitURL(.neutral) == art.cacheFile(.neutral))
        #expect(art.portraitURL(.negative) == CheckMascotAssets.url(for: .negative), "받지 않은 표정은 아잉 그대로")
        for status in [404, 304, 500, 403] {
            #expect(art.absorb(kind: .neutral, status: status, data: Data()) == .keep)
            #expect(art.portraitURL(.neutral) == art.cacheFile(.neutral), "\(status) 에 받아 둔 눈사람이 아잉으로 돌아갔다")
            #expect(FileManager.default.fileExists(atPath: art.cacheFile(.neutral).path))
        }
    }

    @Test("초상: 못 쓰는 그림(정사각 아님 · 192 미만 · 빈 본문 · 깨짐)은 거절 — 캐시 그대로 · 거절한 ETag 를 다음 요청에 단다")
    func unusablePicturesAreRejected() throws {
        let art = try Self.store()
        let good = try Self.png(512, 512)
        #expect(art.absorb(kind: .negative, status: 200, data: good, etag: "\"good\"") == .replace)
        for (bad, why) in [(try Self.png(512, 400), "정사각 아님"), (try Self.png(128, 128), "작음"), (Data(), "빈 본문"), (Data("nope".utf8), "깨짐")] {
            #expect(art.absorb(kind: .negative, status: 200, data: bad, etag: "\"bad\"") == .keep, "\(why)")
            #expect((try? Data(contentsOf: art.cacheFile(.negative))) == good, "\(why) 가 캐시를 덮었다")
        }
        let request = art.conditionalRequest(.negative)
        #expect(request.value(forHTTPHeaderField: "If-None-Match") == "\"good\", \"bad\"")
        #expect(request.url == SnowmanArt.remoteURL(.negative))
        #expect(SnowmanArt.remoteURL(.negative).absoluteString.hasSuffix("/storage/v1/object/public/game-art/snowman/negative.png"))
    }

    @Test("조건부 요청: 쓸 만한 캐시가 있을 때만 If-None-Match · If-Modified-Since(없으면 맨 요청 — 304 에 갇히지 않게)")
    func conditionalHeadersOnlyWithUsableCache() throws {
        let art = try Self.store()
        let bare = art.conditionalRequest(.neutral)
        #expect(bare.value(forHTTPHeaderField: "If-None-Match") == nil && bare.value(forHTTPHeaderField: "If-Modified-Since") == nil)
        #expect(art.absorb(kind: .neutral, status: 200, data: try Self.png(192, 192), etag: "\"e2\"", lastModified: "Fri, 11 Dec 2026 00:00:00 GMT") == .replace)
        let conditional = art.conditionalRequest(.neutral)
        #expect(conditional.value(forHTTPHeaderField: "If-None-Match") == "\"e2\"")
        #expect(conditional.value(forHTTPHeaderField: "If-Modified-Since") == "Fri, 11 Dec 2026 00:00:00 GMT")
        #expect(conditional.cachePolicy == .reloadIgnoringLocalCacheData)
        // 캐시 파일이 망가지면(못 쓰는 그림) 조건을 달지 않는다 — 304 로 아잉에 갇히지 않게.
        try Data("broken".utf8).write(to: art.cacheFile(.neutral))
        #expect(art.conditionalRequest(.neutral).value(forHTTPHeaderField: "If-None-Match") == nil)
        let fresh = SnowmanArt(cacheDirectory: art.cacheDirectory, readsCache: true, usesNetwork: false)
        #expect(fresh.portraitURL(.neutral) == CheckMascotAssets.url(for: .neutral), "망가진 캐시를 그렸다")
    }

    @Test("캐시를 안 읽는 저장소(시험 기본)는 늘 아잉 초상 · 다리(카탈로그 portraitURL)가 저장소를 탄다")
    func bridgeUsesTheStore() throws {
        let art = try Self.store()
        #expect(art.absorb(kind: .neutral, status: 200, data: try Self.png(256, 256)) == .replace)
        let viaBridge = SnowmanArt.$testOverride.withValue(art) {
            CheckMascotAssets.catalog.portraitURL(for: Self.id, mood: .neutral)
        }
        #expect(viaBridge == art.cacheFile(.neutral))
        let blind = SnowmanArt(cacheDirectory: art.cacheDirectory, readsCache: false, usesNetwork: false)
        #expect(blind.portraitURL(.neutral) == CheckMascotAssets.url(for: .neutral))
        #expect(SnowmanArt.shared.readsCache == false && SnowmanArt.shared.usesNetwork == false, "시험 프로세스가 캐시 · 망을 탄다")
    }

    @Test("훑기는 받기를 열지 않는다: 그릴 수 있는 목록 · 아는 캐릭터(남의 착용) 계산 뒤에도 조회 0 · 처음 그리면 연다 · 남의 눈사람은 이니셜이 아니다")
    func sweepsDoNotStartTheDownload() throws {
        let art = try Self.store()
        SnowmanArt.$testOverride.withValue(art) {
            _ = CheckMascotAssets.drawableCharacterIDs()
            _ = AppUserAvatarArt.knownIDs
            #expect(!art.drawRequested, "훑기가 눈사람 초상을 물었다 — 앱을 켤 때마다 받기가 열린다")
            #expect(AppUserAvatarArt.knownIDs.contains(Self.id), "남의 눈사람이 이니셜로 선다")
            _ = CheckMascotAssets.portraitURL(for: .neutral, characterID: Self.id)
            #expect(art.drawRequested)
        }
    }

    // MARK: ⑤ 3D

    @Test("눈사람 씬: 얼굴 = 무지개 합성 디퓨즈 + 눈사람 셰이더 + ckShadeMap · 표식 · 후광 없음 — 다른 아잉 변형엔 표식이 없다")
    func finishIsApplied() throws {
        let scene = try V0354GoldAing3DTests.scene(SnowmanAingFinish.manifest)
        let character = try V0354GoldAing3DTests.character(scene)
        let material = try V0359Rainbow3DTests.faceMaterial(scene)
        #expect(material.shaderModifiers?[.fragment] == SnowmanAingFinish.SnowBody.shaderModifiers[.fragment], "눈사람 셰이더가 안 걸렸다")
        #expect(material.shaderModifiers?[.geometry] == HwooAingFinish.HwooBody.geometry)
        let face = try #require(SleepEyeExplore.cgImage(from: material.diffuse.contents))
        #expect(RainbowAingFinish.lavenderOriginal(ofRainbowFace: face) != nil, "디퓨즈가 무지개 합성이 아니다 — 감은 눈 갈래를 못 탄다")
        let shade = try #require(material.value(forKey: SnowmanAingFinish.SnowBody.shadeMapKey) as? SCNMaterialProperty)
        #expect(SleepEyeExplore.cgImage(from: shade.contents) === RainbowAingFinish.shadeImage())
        #expect(SnowmanAingFinish.isSnowman(character) && !HwooAingFinish.isHwoo(character))
        #expect(character.simdPosition == .zero, "눈사람은 내려 세우지 않는다")
        #expect(scene.rootNode.childNode(withName: RainbowAingFinish.haloNodeName, recursively: true) == nil)
        for other in [CharacterCatalog.builtInAing, CharacterCatalog.builtInHwooAing, CharacterCatalog.builtInReindeerAing] {
            #expect(!SnowmanAingFinish.isSnowman(try V0354GoldAing3DTests.character(try V0354GoldAing3DTests.scene(other))), "\(other.id) 에 눈사람 표식")
        }
    }

    @Test("렌더: 배는 흰색 · 목 둘레 앞은 빨간 목도리 · 오른쪽 앞 늘어진 끝도 빨강(셰이더 없으면 라벤더)")
    func rendersSnowman() throws {
        let scene = try V0354GoldAing3DTests.scene(SnowmanAingFinish.manifest)
        let image = try V0359Rainbow3DTests.render(scene, size: Self.appSize)
        let px = V0354GoldAingArtTests.rgba(image)
        let w = image.width
        let character = try V0354GoldAing3DTests.character(scene)
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = V0354GoldAing3DTests.cameraNode(scene)
        _ = renderer.snapshot(atTime: 0, with: Self.appSize, antialiasingMode: .none)
        func pixel(_ local: SCNVector3) -> (Int, Int) {
            let p = renderer.projectPoint(character.convertPosition(local, to: nil))
            return (Int(p.x.rounded()), Int((Self.appSize.height - p.y).rounded()))
        }
        func color(_ local: SCNVector3, in px: [UInt8]) -> (L: Double, C: Double, h: Double) {
            let c = V0359Rainbow3DTests.averageColor(px, width: w, at: pixel(local), radius: 1)
            return V0359RainbowArtTests.oklch(c.0, c.1, c.2)
        }
        let belly = color(SCNVector3(0.0, -0.40, 0.50), in: px)       // 배(목도리 아래 · 얼굴 상자 밖) — 흰색
        let scarf = color(SCNVector3(-0.10, 0.0, 0.55), in: px)        // 목 둘레 앞(t ≈ 0.50) — 빨강
        let tail = color(SCNVector3(0.20, -0.22, 0.50), in: px)        // 오른쪽 앞으로 늘어진 끝 — 빨강
        print(String(format: "[snowman] 배 L %.2f C %.3f h %.0f° · 목도리 L %.2f C %.3f h %.0f° · 끝 L %.2f C %.3f h %.0f°",
                     belly.L, belly.C, belly.h, scarf.L, scarf.C, scarf.h, tail.L, tail.C, tail.h))
        #expect(belly.L > 0.85 && belly.C < 0.04, "배가 흰색이 아니다(\(belly))")
        #expect(V0359RainbowArtTests.hueDistance(scarf.h, 20) < 35 && scarf.C > 0.10, "목도리가 빨강이 아니다(\(scarf))")
        #expect(V0359RainbowArtTests.hueDistance(tail.h, 20) < 35 && tail.C > 0.10, "늘어진 끝이 빨강이 아니다(\(tail))")
        let plain = V0354GoldAingArtTests.rgba(try V0359Rainbow3DTests.render(scene, size: Self.appSize, modifiers: .some(nil)))
        #expect(color(SCNVector3(0.0, -0.40, 0.50), in: plain).C > 0.04, "기준선: 셰이더 없는 배가 라벤더가 아니다")
        if let dir = ProcessInfo.processInfo.environment["CHECK_SNOWMAN_EVIDENCE_DIR"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("snowman-front.png")
            let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(dest, image, nil)
            #expect(CGImageDestinationFinalize(dest))
        }
    }

    @Test("엔진은 눈사람을 가른다 — 아잉 → 눈사람 교체(울트라 경로)에 셰이더 · 표식이 따라오고 원복하면 사라진다")
    func engineSwapsSnowman() throws {
        let engine = ReactionEngine()
        let scene = try V0354GoldAing3DTests.scene(CharacterCatalog.builtInAing)
        engine.attach(node: try V0354GoldAing3DTests.wrapper(scene), sceneRoot: scene.rootNode, view: nil)
        let stashed = try #require(engine.swapCharacter(to: SnowmanAingFinish.manifest, in: scene))
        #expect(engine.currentCharacterID == Self.id, "눈사람으로 갈아입었는데 \(engine.currentCharacterID)")
        #expect(try V0359Rainbow3DTests.faceMaterial(scene).shaderModifiers?[.fragment] == SnowmanAingFinish.SnowBody.shaderModifiers[.fragment])
        #expect(engine.ultraRagePose == ReactionActions.UltraRagePose.standard, "눈사람은 기본 울트라 자세")
        #expect(engine.restoreCharacterNode(stashed))
        #expect(engine.currentCharacterID == CharacterCatalog.builtInAingID)
    }
}
