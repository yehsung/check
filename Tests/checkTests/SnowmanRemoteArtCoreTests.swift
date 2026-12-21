import Foundation
import Testing
@testable import check
@testable import CheckCore

// A13 눈사람 아잉이 — 공용(CheckCore) 몫(12-08 · 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기").
// 정본: 안드로이드 판 14 `android-v14-a13-done.md` §1 · §2 · §4 · §6(`SnowmanRemoteArtRulesTest` 를 옮김).
//  ① 값: id · 이름 · Storage 폴더 · 그림 이름 둘 · 공개 주소 · 캐시 폴더 · 정확한 id 만.
//  ② 능력 번호 13: 순록까지 + 눈사람 → 13 · 눈사람이 없으면 12 · 순록이 빠지면 눈사람이 있어도 11 · 눈사람만 → 0(누적).
//  ③ 그릴 수 있는 목록 = 번들 ∪ 원격 — 빈 번들이면 빈 목록(함정) · 카탈로그 · 내장 목록에는 눈사람이 없다(앱 혼자 칸을 세우지 않는다).
//  ④ 받기 판정: 200 · 1바이트~4MiB · 정사각 · 192px 이상만 바꾼다 — 304 · 404 · 5xx · 깨짐 · 정사각 아님 · 작음 · 빈 본문 · 너무 큼은 그대로.
//  ⑤ 맥: 걷는 몸(`SnowmanAingFinish`)이 들어간 뒤라 원격 선언을 합친다 → 13(번들 실재 목록에는 여전히 없다 — 맥 몫 시험은 `SnowmanAingMacTests`).

@Suite struct SnowmanRemoteArtCoreTests {
    static let id = "aing_snowman"
    static let upToReindeer = ["robot", "aing_gold", "aing_rainbow", "aing_cake_strawberry", "aing_cake_choco", "aing_isul", "aing_pepero",
                               "aing_hwoo", "aing_ruby", "aing_dev", "aing_busan", "aing_seoul", "aing_santa", "aing_reindeer"]

    @Test("값: aing_snowman · '눈사람 아잉이' · game-art/snowman/{neutral,negative}.png · 캐시 check.game-art/snowman · 정확한 id 만")
    func values() throws {
        let entry = RemoteArtCharacters.snowman
        #expect(entry.id == Self.id && entry.displayName == "눈사람 아잉이" && entry.storageFolder == "snowman")
        #expect(RemoteArtCharacters.all == [entry] && RemoteArtCharacters.ids == [Self.id])
        #expect(RemoteArtCharacters.pictureNames == ["neutral", "negative"])
        #expect(RemoteArtCharacters.publicObjectPath(entry, pictureName: "neutral") == "game-art/snowman/neutral.png")
        let project = try #require(URL(string: "https://example.invalid"))
        #expect(RemoteArtCharacters.remoteURL(entry, pictureName: "negative", projectURL: project).absoluteString
                == "https://example.invalid/storage/v1/object/public/game-art/snowman/negative.png")
        #expect(RemoteArtCharacters.cacheFolderPath(entry) == "check.game-art/snowman")
        #expect(RemoteArtCharacters.entry(Self.id) == entry)
        for near in ["aing_snowman ", " aing_snowman", "AING_SNOWMAN", "snowman", "aing", "aing_reindeer", "", nil] as [String?] {
            #expect(RemoteArtCharacters.entry(near) == nil, "\(String(describing: near))")
        }
    }

    @Test("능력 번호 13: 순록까지 + 눈사람 → 13 · 눈사람 없으면 12 · 순록 빠지면 11 · 산타도 빠지면 10 · 눈사람만 0 · 예약 13 · 원격 선언 하나")
    func protocolThirteen() {
        #expect(ShopWire.snowmanProtocol == 13 && ShopWire.snowmanProtocol == ShopWire.reindeerProtocol + 1)
        #expect(ShopWire.snowmanCharacterIDs == [Self.id])
        #expect(ShopWire.remoteArtCharacterIDs == [Self.id])
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: Self.upToReindeer + [Self.id]) == 14)  // 12-18 눈사람 잠긴 칸 글자(13 → 14 · 누적)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: Self.upToReindeer) == 12)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: Self.upToReindeer.filter { $0 != "aing_reindeer" } + [Self.id]) == 11,
                "순록 초상이 빠지면 눈사람이 있어도 13 은 커녕 12 도 못 보낸다")
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: Self.upToReindeer.filter { $0 != "aing_santa" } + [Self.id]) == 10)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: [Self.id]) == 0)
        // 번호는 누적 — 13 이면 아래 문턱이 다 열린다.
        #expect(ShopWire.supportsSantaGift(protocolVersion: 13) && ShopWire.supportsRegionGift(protocolVersion: 13))
        #expect(ShopWire.supportsCakeGift(protocolVersion: 13) && ShopWire.supportsDrinkGift(protocolVersion: 13))
    }

    @Test("그릴 수 있는 목록 = 번들 ∪ 원격 · 순서 번들 먼저 · 겹치면 한 번 · 빈 번들이면 빈 목록(함정) · 원격 비면 번들 그대로")
    func drawableUnion() {
        let bundled = ["aing"] + Self.upToReindeer
        #expect(RemoteArtCharacters.drawableIDs(bundled: bundled) == bundled + [Self.id])
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: RemoteArtCharacters.drawableIDs(bundled: bundled)) == 14)
        #expect(RemoteArtCharacters.drawableIDs(bundled: bundled + [Self.id]) == bundled + [Self.id], "겹치면 한 번")
        #expect(RemoteArtCharacters.drawableIDs(bundled: []).isEmpty, "빈 번들에 원격을 더하면 [aing_snowman] 하나짜리가 되어 번호 0 에 묶인다")
        #expect(RemoteArtCharacters.drawableIDs(bundled: [], remote: [Self.id]).isEmpty)
        #expect(RemoteArtCharacters.drawableIDs(bundled: bundled, remote: []) == bundled)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: RemoteArtCharacters.drawableIDs(bundled: bundled, remote: [])) == 12)
    }

    @Test("앱 혼자 칸을 세우지 않는다: 내장 목록 · 카탈로그 · 이벤트 보상 · 선물 목록 어디에도 눈사람이 없다 · 서버 칸이 오면 '판매 아님' 갈래(12-18 · 14)")
    func notInCatalog() {
        #expect(!CharacterCatalog.builtIns.map(\.id).contains(Self.id))
        // 12-18 대표 #d_r0BGZibHjzXD '1월 공개 예정' — 서버가 싣는 눈사람 칸(`gacha_only true`)이 '뽑기 전용'으로 읽히지 않게 판매 아님 갈래에 든다.
        // 칸은 여전히 서버가 실을 때만 선다(내장 목록 · 카탈로그에 없다).
        #expect(CharacterCatalog.isMissionRewardBuiltIn(Self.id) && !CharacterCatalog.isEventRewardBuiltIn(Self.id))
        #expect(!CharacterCatalog.eventRewardBuiltInIDs.contains(Self.id))
        #expect(!CharacterCatalog.santaGiftBuiltInIDs.contains(Self.id) && !CharacterCatalog.regionGiftBuiltInIDs.contains(Self.id))
        #expect(!CharacterCatalog.shopBuiltInIDs.contains(Self.id))
    }

    @Test("받기 판정: 200 · 1B~4MiB · 정사각 192px 이상만 바꿈 — 304 · 404 · 5xx · 망 실패 · 깨짐 · 정사각 아님 · 작음 · 빈 본문 · 너무 큼은 그대로")
    func outcome() {
        typealias R = RemoteCharacterArtRules
        #expect(R.maxBytes == 4 * 1024 * 1024 && R.minSide == 192)
        #expect(R.outcome(status: 200, byteCount: 300_000, pixels: (512, 512)) == .replace)
        #expect(R.outcome(status: 200, byteCount: 1, pixels: (192, 192)) == .replace, "아래 끝")
        #expect(R.outcome(status: 200, byteCount: R.maxBytes, pixels: (192, 192)) == .replace, "위 끝")
        #expect(R.outcome(status: 200, byteCount: R.maxBytes + 1, pixels: (512, 512)) == .keep, "너무 큼")
        #expect(R.outcome(status: 200, byteCount: 0, pixels: (512, 512)) == .keep, "빈 본문")
        #expect(R.outcome(status: 200, byteCount: 300, pixels: nil) == .keep, "깨진 그림")
        #expect(R.outcome(status: 200, byteCount: 300, pixels: (512, 511)) == .keep, "정사각 아님")
        #expect(R.outcome(status: 200, byteCount: 300, pixels: (191, 191)) == .keep, "192 미만")
        for status in [304, 404, 403, 500, 503, 0, -1] {
            #expect(R.outcome(status: status, byteCount: 300_000, pixels: (512, 512)) == .keep, "\(status) — 404 에도 지우지 않는다")
        }
        #expect(R.isAcceptable(pixelWidth: 192, pixelHeight: 192) && !R.isAcceptable(pixelWidth: 0, pixelHeight: 0))
    }

    @MainActor
    @Test("맥은 걷는 몸이 들어가 원격 선언을 합친다: 번들 실재 목록엔 눈사람 없음 · 합친 목록엔 있음 · 맥 상점 15(12-18 눈사람 잠긴 칸 14 + 12-21 산타 보스전 창)")
    func macSaysThirteen() {
        #expect(!CheckMascotAssets.drawableCharacterIDs().contains(Self.id))
        #expect(WorkTimerStore.bundledDrawableCharacterIDs.contains(Self.id))
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: WorkTimerStore.bundledDrawableCharacterIDs) == ShopWire.snowmanShowcaseProtocol)
        #expect(V0317ShopTests.plainStore().shopProtocolVersion == ShopWire.santaBossProtocol, "맥 상점이 15 가 아니다 — 원격을 안 합쳤거나 눈사람 잠긴 칸 글자 번호 · 산타 보스전 창 번호가 빠졌다")
    }
}
