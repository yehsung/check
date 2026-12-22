import CheckCore
import CheckMobileShared
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CheckMobileKit

/// 〔1.0.25 A13〕 눈사람 아잉이 — 앱에 그림과 그리는 코드만(대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기").
/// 정본 안드로이드 판 14 dfe1e05f(`android-v14-a13-done.md` §5 · §6) · 공용 7f85c0aa(`RemoteArtCharacters` · 번호 13).
///  ① 번들에 눈사람 초상이 **없다** · 원격 선언에 있다 · 번호 13 양방향(원격 빼면 12).
///  ② 지금 서버 응답(눈사람 칸 없음)에서 상점 · 고르기가 12 빌드와 똑같다(읽기 전 자리표시 포함) · 서버로 13 이 나간다.
///  ③ 칸이 든 응답 → 맨 끝 잠긴 칸 · 이름 '눈사람 아잉이' · 살 수 없음 · 가진 사람은 아잉으로 접지 않는다.
///  ④ 그림이 없으면 아잉 초상(두 표정 — 빈 그림 · 물음표 · 이니셜 아님) · 받은 그림이면 그 그림 · 정사각 아님 · 192 미만은 안 씀.
///  ⑤ 받기: 걸기만으로는 요청 0 · 처음 그리려 할 때 실행에 한 번 두 장 · 404 에 캐시 그대로 · 200 이면 캐시 + 메타 + 판 번호 ·
///     다음 실행은 조건부 요청 · 304 · 404 · 깨짐 · 정사각 아님은 캐시를 안 바꾼다.
///  ⑥ 남의 착용 · 위젯 얼굴: 이니셜이 아니라 눈사람(없으면 아잉) · 배선(앱 델리게이트 · 데모는 안 건다 · 화면이 판 번호를 읽는다).
@MainActor
@Suite("1.0.25 — 눈사람 아잉이(A13) · 원격 그림 · 능력 번호 13", .serialized)
struct V1025SnowmanTests {
    nonisolated static let snowman = "aing_snowman"
    static let currentShop = #"{"ruby_balance":1000,"characters":[{"id":"fox","price":60,"owned":false,"gacha_only":false}]}"#
    static let shopWithSnowman = #"""
    {"ruby_balance":1000,"characters":[{"id":"fox","price":60,"owned":false,"gacha_only":false},
     {"id":"aing_snowman","price":1000,"owned":false,"gacha_only":true}]}
    """#

    // MARK: 도우미

    nonisolated static func png(width: Int, height: Int, red: CGFloat = 0.9) -> Data {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(CGColor(red: red, green: 0.95, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = context.makeImage()!
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    nonisolated static func pixels(_ image: CGImage?) -> Data? {
        guard let image, let provider = image.dataProvider, let data = provider.data else { return nil }
        return data as Data
    }

    static func tempRoot(_ label: String) throws -> URL {
        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("v1025-snowman-\(label)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    /// 가짜 받는 곳 — 요청을 적고, 그림 이름(neutral/negative)마다 응답을 준다.
    final class FakeStorage: @unchecked Sendable {
        private let lock = NSLock()
        private var _requests: [URLRequest] = []
        var respond: @Sendable (URLRequest) -> (Data, Int, [String: String])? = { _ in (Data(), 404, [:]) }

        var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return _requests }

        private func record(_ request: URLRequest) {
            lock.lock(); defer { lock.unlock() }
            _requests.append(request)
        }

        var fetch: RemoteCharacterArtFetch {
            { [self] request in
                record(request)
                guard let (data, status, headers) = respond(request) else { return nil }
                let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
                return (data, response)
            }
        }
    }

    static let project = URL(string: "https://snowman.example.invalid")!

    static func run(_ art: MobileRemoteCharacterArt) async {
        art.demand(Self.snowman)
        await art.tasks[Self.snowman]?.value
    }

    // MARK: ①

    @Test("번들: 눈사람 초상 파일 없음 · 원격 선언 = 코어 · 그릴 수 있는 목록 = 번들 + 원격 → 13 · 원격 빼면 12 · 스토어 기본값이 이 목록")
    func bundleAndThirteen() throws {
        #expect(!AingCharacterArt.knownIDs.contains(Self.snowman))
        let portraits = IntegrationContractTests.root.appendingPathComponent("Sources/CheckMobileShared/Resources/Portraits")
        let files = try FileManager.default.contentsOfDirectory(atPath: portraits.path)
        #expect(!files.contains { $0.contains("snowman") }, "눈사람 그림을 앱에 구웠다 — 대표가 다듬을 그림이라 Storage 에서 받는다")
        #expect(AingCharacterArt.portraitURL(id: Self.snowman, expression: .neutral) == nil)
        #expect(AingCharacterArt.remoteIDs == RemoteArtCharacters.ids && AingCharacterArt.remoteIDs == ShopWire.remoteArtCharacterIDs)
        #expect(AingCharacterArt.drawableIDs == AingCharacterArt.knownIDs + [Self.snowman])
        let drawable = RemoteArtCharacters.drawableIDs(bundled: AingCharacterArt.knownIDs)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable) == ShopWire.snowmanShowcaseProtocol)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: RemoteArtCharacters.drawableIDs(bundled: AingCharacterArt.knownIDs, remote: []))
                == ShopWire.reindeerProtocol)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable.filter { $0 != CharacterCatalog.reindeerAingID }) == ShopWire.santaProtocol,
                "순록이 빠지면 눈사람이 있어도 11")
    }

    // MARK: ② ③

    @Test("지금 서버(눈사람 칸 없음): shop_state 에 13 · 상점 · 고르기가 12 빌드와 똑같다(읽기 전 자리표시 포함) · 어디에도 눈사람 칸이 없다")
    func currentServerUnchanged() async throws {
        let shop = Self.currentShop
        let h13 = await RankMeHarness(label: "v1025-snow-13") { $0.rpcName == "shop_state" ? .json(shop) : nil }
        defer { h13.tearDown() }
        let h12 = await RankMeHarness(label: "v1025-snow-12") { $0.rpcName == "shop_state" ? .json(shop) : nil }
        defer { h12.tearDown() }
        h12.me.drawableCharacterIDs = AingCharacterArt.knownIDs  // 1.0.24 번들(번호 12)
        #expect(h13.me.shopProtocolVersion == 15 && h12.me.shopProtocolVersion == 12)  // 1.0.27 — 눈사람 잠긴 칸 글자를 알아 13 → 14 · 12-21 산타 보스전 화면 → 15
        // 읽기 전 자리표시.
        #expect(h13.me.shopRows.map(\.id) == h12.me.shopRows.map(\.id) && h13.me.pickerIDs == h12.me.pickerIDs)
        #expect(!h13.me.shopRows.map(\.id).contains(Self.snowman) && !h13.me.pickerIDs.contains(Self.snowman), "읽기 전 자리표시에 눈사람 칸이 섰다")
        await h13.me.loadShop()
        await h12.me.loadShop()
        let body = try #require(h13.requests(rpc: "shop_state").last?.jsonBody)
        #expect(body["p_protocol"] as? Int == ShopWire.santaBossProtocol, "\(body)")
        #expect(h12.requests(rpc: "shop_state").last?.jsonBody["p_protocol"] as? Int == ShopWire.reindeerProtocol)
        #expect(h13.me.shopRows == h12.me.shopRows && h13.me.pickerIDs == h12.me.pickerIDs)
        #expect(!h13.me.pickerIDs.contains(Self.snowman))
    }

    @Test("칸이 든 응답: 맨 끝 잠긴 칸 · 이름 '눈사람 아잉이' · 살 수 없음 · 안 가짐 · 가진 사람(착용)은 아잉으로 접지 않는다 · 카드 목록엔 없다")
    func serverSnowmanRow() async throws {
        let shop = Self.shopWithSnowman
        let harness = await RankMeHarness(label: "v1025-snow-row") { $0.rpcName == "shop_state" ? .json(shop) : nil }
        defer { harness.tearDown() }
        let store = harness.me
        await store.loadShop()
        #expect(store.shopRows.last?.id == Self.snowman)
        #expect(store.pickerIDs.last == Self.snowman, "서버가 준 칸은 고르기에도 선다(잠긴 채)")
        #expect(MeCharacterCards.displayName(for: Self.snowman) == "눈사람 아잉이", "칸 이름이 id 날것이다")
        #expect(store.price(of: Self.snowman) == nil && !store.isOwned(Self.snowman) && !store.isUnlocked(Self.snowman))
        #expect(MeCharacterCards.card(id: Self.snowman) == nil && !MeCharacterCards.knownIDs.contains(Self.snowman), "앱 혼자 눈사람 카드를 세웠다")
        #expect(MeCharacterCards.equippedID(fromServer: Self.snowman) == Self.snowman, "눈사람 착용자가 폰에서 아잉으로 접힌다")
        #expect(MeCharacterCards.equippedID(fromServer: " \(Self.snowman)\n") == Self.snowman)
        #expect(MeCharacterCards.equippedID(fromServer: "AING_SNOWMAN") == MeCharacterCards.aingID, "정확한 id 만")
    }

    // MARK: ④

    @Test("초상: 받은 것이 없으면 아잉 초상(두 표정 · 픽셀까지) · 받은 정사각 그림이면 그 그림 · 정사각 아님 · 192 미만이면 아잉 · resolvedID 는 눈사람")
    func portraitFallback() throws {
        let shared = RemotePortraitSource.shared
        shared.uninstall()
        defer { shared.uninstall() }
        #expect(AingCharacterArt.resolvedID(Self.snowman) == Self.snowman)
        for expression in AingCharacterArt.Expression.allCases {
            let aing = try #require(AingCharacterArt.portraitImage(id: AingCharacterArt.defaultID, expression: expression))
            let snow = try #require(AingCharacterArt.portraitImage(id: Self.snowman, expression: expression), "눈사람 초상이 빈 그림이다")
            #expect(Self.pixels(snow) == Self.pixels(aing), "\(expression) — 받기 전 눈사람이 아잉 초상과 다르다")
        }
        // 받은 그림(앱이 건 캐시 자리).
        let root = try Self.tempRoot("portrait")
        let neutral = MobileRemoteCharacterArt.cacheFile(root: root, entry: RemoteArtCharacters.snowman, pictureName: "neutral")
        try FileManager.default.createDirectory(at: neutral.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.png(width: 256, height: 256).write(to: neutral)
        let negative = MobileRemoteCharacterArt.cacheFile(root: root, entry: RemoteArtCharacters.snowman, pictureName: "negative")
        try Self.png(width: 256, height: 200).write(to: negative)
        shared.install(fileURL: { id, expression in MobileRemoteCharacterArt.cacheFile(root: root, id: id, pictureName: expression.rawValue) },
                       demand: { _ in })
        #expect(AingCharacterArt.portraitImage(id: Self.snowman, expression: .neutral)?.width == 256, "받은 그림을 안 그린다")
        let aingNegative = AingCharacterArt.portraitImage(id: AingCharacterArt.defaultID, expression: .negative)
        #expect(Self.pixels(AingCharacterArt.portraitImage(id: Self.snowman, expression: .negative)) == Self.pixels(aingNegative),
                "정사각이 아닌 그림을 그렸다")
        try Self.png(width: 128, height: 128).write(to: negative)
        shared.bump(Self.snowman)
        #expect(Self.pixels(AingCharacterArt.portraitImage(id: Self.snowman, expression: .negative)) == Self.pixels(aingNegative), "192 미만을 그렸다")
        // 아잉 · 다른 캐릭터는 원격 창구를 지나지 않는다.
        #expect(AingCharacterArt.portraitImage(id: "fox", expression: .neutral)?.width == AingCharacterArt.portraitPixelSize)
    }

    @Test("창구: 처음 그리려 할 때 한 번만 알린다(두 표정 · 여러 번 그려도) · bump 는 판 번호를 올리고 그 캐릭터 캐시를 비운다 · 다시 걸면 다시 한 번")
    func sourceDemandAndBump() throws {
        let source = RemotePortraitSource()
        let root = try Self.tempRoot("source")
        let file = MobileRemoteCharacterArt.cacheFile(root: root, entry: RemoteArtCharacters.snowman, pictureName: "neutral")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.png(width: 256, height: 256, red: 0.1).write(to: file)
        let asked = BaseLockedBox<[String]>([])
        source.install(fileURL: { id, expression in MobileRemoteCharacterArt.cacheFile(root: root, id: id, pictureName: expression.rawValue) },
                       demand: { id in asked.mutate { $0.append(id) } })
        #expect(source.revision(Self.snowman) == 0)
        let first = try #require(source.image(id: Self.snowman, expression: .neutral))
        _ = source.image(id: Self.snowman, expression: .negative)
        _ = source.image(id: Self.snowman, expression: .neutral)
        #expect(asked.get() == [Self.snowman], "그릴 때마다 받기를 부른다")
        try Self.png(width: 300, height: 300, red: 0.5).write(to: file)
        #expect(source.image(id: Self.snowman, expression: .neutral)?.width == first.width, "판 번호를 안 올렸는데 새로 읽었다(캐시)")
        source.bump(Self.snowman)
        #expect(source.revision(Self.snowman) == 1)
        #expect(source.image(id: Self.snowman, expression: .neutral)?.width == 300, "bump 뒤에도 옛 그림")
        source.install(fileURL: { _, _ in nil }, demand: { id in asked.mutate { $0.append(id) } })
        _ = source.image(id: Self.snowman, expression: .neutral)
        #expect(asked.get() == [Self.snowman, Self.snowman])
        source.uninstall()
        #expect(source.revision(Self.snowman) == 0 && source.image(id: Self.snowman, expression: .neutral) == nil)
    }

    // MARK: ⑤

    @Test("받기: 걸기만으론 요청 0 · 원격 아닌 id 무시 · 눈사람이면 두 장을 실행에 한 번 · 404 면 캐시 없음 · 판 번호 그대로 · 공개 주소")
    func fetchOnceAnd404() async throws {
        let root = try Self.tempRoot("fetch404")
        let fake = FakeStorage()
        let source = RemotePortraitSource()
        let art = MobileRemoteCharacterArt(source: source)
        art.install(projectURL: Self.project, cacheRoot: root, fetch: fake.fetch)
        #expect(fake.requests.isEmpty, "앱을 켤 때 받기를 불렀다")
        art.demand("aing")
        art.demand("fox")
        #expect(art.tasks.isEmpty && fake.requests.isEmpty)
        await Self.run(art)
        #expect(fake.requests.map { $0.url?.absoluteString ?? "" } == [
            "https://snowman.example.invalid/storage/v1/object/public/game-art/snowman/neutral.png",
            "https://snowman.example.invalid/storage/v1/object/public/game-art/snowman/negative.png",
        ])
        #expect(fake.requests.allSatisfy { $0.value(forHTTPHeaderField: "If-None-Match") == nil }, "캐시가 없는데 조건부 요청")
        await Self.run(art)
        #expect(fake.requests.count == 2, "한 실행에 두 번 받았다")
        #expect(art.revision == 0 && source.revision(Self.snowman) == 0)
        let file = MobileRemoteCharacterArt.cacheFile(root: root, entry: RemoteArtCharacters.snowman, pictureName: "neutral")
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("받기: 200 정사각이면 캐시 · 메타 · 판 번호 · 창구가 새 그림 · 다음 실행은 조건부 · 304 · 404 · 깨짐 · 정사각 아님 · 작음은 캐시 그대로")
    func fetchReplaceAndKeep() async throws {
        let root = try Self.tempRoot("fetch200")
        let good = Self.png(width: 512, height: 512, red: 0.2)
        let fake = FakeStorage()
        fake.respond = { _ in (good, 200, ["ETag": "\"e1\"", "Last-Modified": "Mon, 08 Dec 2026 00:00:00 GMT"]) }
        let source = RemotePortraitSource()
        let art = MobileRemoteCharacterArt(source: source)
        art.install(projectURL: Self.project, cacheRoot: root, fetch: fake.fetch)
        await Self.run(art)
        let neutral = MobileRemoteCharacterArt.cacheFile(root: root, entry: RemoteArtCharacters.snowman, pictureName: "neutral")
        let negative = MobileRemoteCharacterArt.cacheFile(root: root, entry: RemoteArtCharacters.snowman, pictureName: "negative")
        #expect(try Data(contentsOf: neutral) == good && Data(contentsOf: negative) == good)
        #expect(neutral.path.hasSuffix("check.game-art/snowman/neutral.png"))
        let meta = MobileRemoteCharacterArt.readMeta(neutral.deletingPathExtension().appendingPathExtension("json"))
        #expect(meta["etag"] == "\"e1\"" && meta["last_modified"] == "Mon, 08 Dec 2026 00:00:00 GMT")
        #expect(art.revision == 1 && source.revision(Self.snowman) == 1, "새 그림인데 화면이 다시 안 그린다")
        #expect(source.image(id: Self.snowman, expression: .neutral)?.width == 512)

        // 다음 실행들 — 같은 캐시 자리, 새 받기 창구.
        let bad: [(String, (Data, Int, [String: String]))] = [
            ("304", (Data(), 304, [:])),
            ("404 — 지우지 않는다", (Data(), 404, [:])),
            ("500", (good, 500, [:])),
            ("깨진 그림", (Data("not a png".utf8), 200, [:])),
            ("정사각 아님", (Self.png(width: 512, height: 300), 200, [:])),
            ("192 미만", (Self.png(width: 128, height: 128), 200, [:])),
        ]
        for (label, answer) in bad {
            let next = FakeStorage()
            next.respond = { _ in answer }
            let nextSource = RemotePortraitSource()
            let nextArt = MobileRemoteCharacterArt(source: nextSource)
            nextArt.install(projectURL: Self.project, cacheRoot: root, fetch: next.fetch)
            await Self.run(nextArt)
            #expect(next.requests.count == 2, "\(label)")
            #expect(next.requests.allSatisfy { $0.value(forHTTPHeaderField: "If-None-Match") == "\"e1\""
                && $0.value(forHTTPHeaderField: "If-Modified-Since") == "Mon, 08 Dec 2026 00:00:00 GMT" }, "\(label) — 조건부 요청이 아니다")
            #expect(try Data(contentsOf: neutral) == good && Data(contentsOf: negative) == good, "\(label) — 캐시가 바뀌었다")
            #expect(nextArt.revision == 0 && nextSource.revision(Self.snowman) == 0, "\(label)")
        }
        // 망 실패도 그대로.
        let offline = FakeStorage()
        offline.respond = { _ in nil }
        let offlineArt = MobileRemoteCharacterArt(source: RemotePortraitSource())
        offlineArt.install(projectURL: Self.project, cacheRoot: root, fetch: offline.fetch)
        await Self.run(offlineArt)
        #expect(try Data(contentsOf: neutral) == good && offlineArt.revision == 0)
    }

    // MARK: ⑥

    @Test("남의 착용 · 위젯: 눈사람을 입은 사람은 이니셜이 아니라 캐릭터(그림은 받은 것 · 없으면 아잉) · 앱 표의 기본 목록 = 번들 + 원격")
    func othersAndWidget() {
        let directory = AppUserCharacterDirectory(knownIDs: AingCharacterArt.drawableIDs,
                                                  rows: [AppUserCharacterRow(userId: "snow-user", character: Self.snowman)])
        #expect(directory.avatar(for: "snow-user", photoURL: nil) == .character(Self.snowman))
        let old = AppUserCharacterDirectory(knownIDs: AingCharacterArt.knownIDs,
                                            rows: [AppUserCharacterRow(userId: "snow-user", character: Self.snowman)])
        #expect(old.avatar(for: "snow-user", photoURL: nil) == .initials, "전제: 번들만이면 이니셜이었다")
        let person = WidgetSnapshot.WorkingPerson(name: "눈", center: nil, teammate: true, startedAt: nil, characterID: Self.snowman)
        #expect(person.knownCharacterID == Self.snowman, "위젯이 눈사람 착용자를 이니셜로 그린다")
        #expect(WidgetSnapshot.WorkingPerson(name: "x", center: nil, teammate: true, startedAt: nil, characterID: "aing_future").knownCharacterID == nil)
    }

    @Test("배선: 앱 델리게이트가 받기를 건다 · 데모는 안 건다 · 화면이 판 번호를 읽는다 · 그림 캐시 열쇠에 판 번호 · 상점 칸 그림은 물음표가 아니다")
    func wiring() throws {
        let delegate = try IntegrationContractTests.code("ios/App/AppDelegate.swift").filter { !$0.isWhitespace }
        #expect(delegate.contains("model.installRemoteCharacterArt()"))
        let art = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MobileRemoteCharacterArt.swift").filter { !$0.isWhitespace }
        #expect(art.contains("funcinstallRemoteCharacterArt(){guard!context.isDemoelse{return}MobileRemoteCharacterArt.shared.install(projectURL:context.service.projectURL)}"))
        let portrait = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/CharacterPortrait.swift").filter { !$0.isWhitespace }
        #expect(portrait.contains("_=AingCharacterArt.remoteIDs.contains(id)?MobileRemoteCharacterArt.shared.revision:0"), "새 그림을 받아도 화면이 안 바뀐다")
        let mobileArt = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/MobileArt.swift").filter { !$0.isWhitespace }
        #expect(mobileArt.contains("@\\(RemotePortraitSource.shared.revision(resolved))\""), "그림 캐시가 옛 판을 쥔다")
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeCharacterViews.swift").filter { !$0.isWhitespace }
        #expect(views.contains("ifAingCharacterArt.knownIDs.contains(id)||AingCharacterArt.remoteIDs.contains(id){"), "눈사람 칸 그림이 물음표다")
    }
}
