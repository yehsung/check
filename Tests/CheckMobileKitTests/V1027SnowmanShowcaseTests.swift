import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 눈사람 아잉이 잠긴 칸 '1월 공개 예정' — 12-18 대표 #d_r0BGZibHjzXD "일단 출시해놓고. 흭득조건은 1월 공개 예정으로 해놓자"〕
/// 인계 `.claude/reward-plan-1218/HANDOFF-snowman-showcase-1218.md` '세 기기' 1~8. 서버는 이 글을 아는 판(능력 번호 14)에만 눈사람 칸
/// (`gacha_only true` · `min_protocol 14`)을 싣는다 — 얻는 길은 하나도 열지 않는다(루비 · 뽑기 · 조각 교환 · 선물 · 미션).
@MainActor
@Suite("1.0.27 — 눈사람 아잉이 잠긴 칸 '1월 공개 예정' · 능력 번호 14 · 판매 아님 갈래 · 행사 줄 부제 · 묶음 머리 '이벤트'", .serialized)
struct V1027SnowmanShowcaseTests {
    nonisolated static let snowman = "aing_snowman"
    /// p ≤ 13 서버 응답(눈사람 칸 없음 — 지금 운영).
    static let shopWithout = #"{"ruby_balance":3000,"characters":[{"id":"fox","price":60,"owned":false,"gacha_only":false}]}"#
    /// p ≥ 14 서버 응답(인계 '서버' 1 — 가격표 행 `('aing_snowman', 2009, 14, gacha_only true, gift_only false)`).
    static let shopWith = #"""
    {"ruby_balance":3000,"characters":[{"id":"fox","price":60,"owned":false,"gacha_only":false},
     {"id":"aing_snowman","price":2009,"owned":false,"gacha_only":true,"gift_only":false}]}
    """#

    static func snowmanEvent(subtitle: String) -> String {
        """
        {"key":"winter_event_2027","character_id":"aing_snowman","title":"겨울 근무 미션","subtitle":"\(subtitle)",
         "target_seconds":108000,"progress_seconds":0,"starts_at":"2027-01-11T00:00:00+09:00",
         "ends_at":"2027-01-25T00:00:00+09:00","claim_until":"2027-02-01T00:00:00+09:00","state":"open",
         "achieved":false,"claimed":false,"sort":10}
        """
    }

    @Test("번호: 14 = 13 + 1 · 이 빌드는 14 를 싣는다(상점 · 받기 같은 번호) · 눈사람을 못 그리면 12 · 판정은 정확한 id 만")
    func protocolFourteen() async throws {
        #expect(ShopWire.snowmanShowcaseProtocol == 14 && ShopWire.snowmanShowcaseProtocol == ShopWire.snowmanProtocol + 1)
        let drawable = RemoteArtCharacters.drawableIDs(bundled: AingCharacterArt.knownIDs)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable) == 14)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: AingCharacterArt.knownIDs) == ShopWire.reindeerProtocol, "눈사람을 못 그리는데 14 를 말한다")
        let shop = Self.shopWithout
        let harness = await RankMeHarness(label: "v1027-snow-p") { $0.rpcName == "shop_state" ? .json(shop) : nil }
        defer { harness.tearDown() }
        #expect(harness.me.shopProtocolVersion == 15)  // 12-21 산타 보스전 화면이 들어 14 → 15
        await harness.me.loadShop()
        #expect(harness.requests(rpc: "shop_state").last?.jsonBody["p_protocol"] as? Int == 15)
        #expect(CharacterCatalog.isSnowmanAing(Self.snowman) && CharacterCatalog.isMissionRewardBuiltIn(Self.snowman))
        #expect(!CharacterCatalog.isSnowmanAing("AING_SNOWMAN") && !CharacterCatalog.isSnowmanAing(" aing_snowman") && !CharacterCatalog.isSnowmanAing(nil))
    }

    @Test("p13 응답(칸 없음): 상점 · 고르기 어디에도 눈사람이 없다 · 다른 칸은 그대로(앱 혼자 눈사람 칸 금지)")
    func noRowNothingChanges() async throws {
        let shop = Self.shopWithout
        let harness = await RankMeHarness(label: "v1027-snow-none") { $0.rpcName == "shop_state" ? .json(shop) : nil }
        defer { harness.tearDown() }
        let store = harness.me
        #expect(!store.shopRows.map(\.id).contains(Self.snowman) && !store.pickerIDs.contains(Self.snowman), "읽기 전 자리표시에 눈사람 칸이 섰다")
        await store.loadShop()
        #expect(store.shopRows.map(\.id) == ["fox"])
        #expect(!store.pickerIDs.contains(Self.snowman))
        #expect(store.price(of: "fox") == 60, "다른 칸의 값이 바뀌었다")
    }

    @Test("p14 응답: 잠긴 칸 '1월 공개 예정' · 누르면 '얻는 방법은 1월에 공개돼요' · 뽑기 전용 · 조각 · 값 · [구매하기] 없음 · 고르기에도 잠긴 채")
    func lockedTile() async throws {
        let shop = Self.shopWith
        let harness = await RankMeHarness(label: "v1027-snow-row") { $0.rpcName == "shop_state" ? .json(shop) : nil }
        defer { harness.tearDown() }
        let store = harness.me
        await store.loadShop()
        let row = try #require(store.shopRows.first { $0.id == Self.snowman })
        #expect(!row.isPurchasable && !row.isGachaOnly && row.isMissionReward, "눈사람 행이 사는 줄 · 뽑기 전용으로 읽힌다")
        #expect(store.isMissionLocked(Self.snowman) && !store.isGachaOnly(Self.snowman) && !store.isShardOnly(Self.snowman) && !store.isGiftOnly(Self.snowman))
        #expect(store.price(of: Self.snowman) == nil && !store.isOwned(Self.snowman) && !store.isUnlocked(Self.snowman))
        #expect(store.missionLockedCaption(Self.snowman) == "1월 공개 예정")
        #expect(store.missionLockedHint(Self.snowman) == "얻는 방법은 1월에 공개돼요")
        #expect(store.pickerIDs.last == Self.snowman, "서버가 준 칸은 고르기에도 선다(잠긴 채)")

        // 칸 그림: 잠긴 칸 글 한 줄 — 루비 값 · 반짝임('뽑기 · 조각 N') 없음.
        let status = MeCharacterTileStatus.eventLocked(caption: store.missionLockedCaption(Self.snowman), hint: store.missionLockedHint(Self.snowman))
        #expect(status.content == .locked("1월 공개 예정"))
        // 읽기 이름(iOS 층 — 맥 스위트가 못 그린다): 상점 칸은 '이름, 아래 줄 — 얻는 길', 고르기 잠긴 칸은 '이름, 잠김 — 얻는 길'.
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeCharacterViews.swift").filter { !$0.isWhitespace }
        #expect(views.contains("case.eventLocked(letcaption,lethint):return\"\\(name),\\(caption)—\\(hint)\""))

        // 누르면: 사는 줄로 고르지 않고(확인 대화상자 · [구매하기] 없음) 얻는 길 한 줄.
        store.selectShopItem(Self.snowman)
        #expect(store.shopNotice == "얻는 방법은 1월에 공개돼요" && store.shopSelection == nil && store.shopGiftHintID == Self.snowman)
        store.chooseCharacter(Self.snowman)
        #expect(store.characterNotice == "얻는 방법은 1월에 공개돼요")
        await harness.quiesceMe()
        #expect(harness.requests(rpc: "buy_character").isEmpty && harness.requests(rpc: "set_character").isEmpty, "잠긴 눈사람 칸이 서버에 사기 · 입기를 보냈다")
    }

    @Test("행사 줄이 오면: 아래 줄 '겨울 이벤트' · 얻는 길은 그 줄의 부제(서버 글) · 부제가 비면 제목 · 순록 · 개발 칸 글자는 그대로")
    func eventRowSubtitle() async throws {
        let shop = Self.shopWith
        let harness = await RankMeHarness(label: "v1027-snow-event") { $0.rpcName == "shop_state" ? .json(shop) : nil }
        defer { harness.tearDown() }
        let store = harness.me
        await store.loadShop()
        let subtitle = "1/11~1/24 근무 30시간이면 받아요"
        store.applyAchievementStatus(try V1024EventMissionTests.decode(V1024EventMissionTests.status([Self.snowmanEvent(subtitle: subtitle)])))
        #expect(store.eventMissionRows.map(\.characterID) == [Self.snowman], "눈사람 행사 줄이 거른 목록에서 빠졌다(그릴 수 있는 캐릭터)")
        #expect(store.missionLockedCaption(Self.snowman) == "겨울 이벤트")
        #expect(store.missionLockedHint(Self.snowman) == subtitle)
        #expect(store.missionLockedCaption(CharacterCatalog.reindeerAingID) == "크리스마스 이벤트", "눈사람 줄이 순록 칸 글자를 바꿨다")
        #expect(store.missionLockedHint(CharacterCatalog.devAingID) == DevAingMission.lockedHint)
        store.selectShopItem(Self.snowman)
        #expect(store.shopNotice == subtitle)

        store.applyAchievementStatus(try V1024EventMissionTests.decode(V1024EventMissionTests.status([Self.snowmanEvent(subtitle: "  ")])))
        // 부제가 비면 그 줄의 제목(안드로이드 판 16 과 같은 빈 경우 규칙).
        #expect(store.missionLockedCaption(Self.snowman) == "겨울 이벤트" && store.missionLockedHint(Self.snowman) == "겨울 근무 미션")

        store.applyAchievementStatus(try V1024EventMissionTests.decode(V1024EventMissionTests.status([])))
        #expect(store.missionLockedCaption(Self.snowman) == "1월 공개 예정" && store.missionLockedHint(Self.snowman) == "얻는 방법은 1월에 공개돼요",
                "행사 줄이 사라졌는데 '겨울 이벤트'가 남았다")
    }

    @Test("공용 글: 묶음 머리 '이벤트'(순록 잠긴 칸 '크리스마스 이벤트'는 그대로) · 맥 [구매하기] 판정 목록에 눈사람 글 · 날짜를 박지 않는다")
    func sharedCopy() {
        #expect(EventMissionCopy.sectionTitle == "이벤트")
        #expect(ReindeerAingEvent.lockedCaption == "크리스마스 이벤트")
        #expect(SnowmanAingShowcase.lockedCaption == "1월 공개 예정" && SnowmanAingShowcase.lockedHint == "얻는 방법은 1월에 공개돼요")
        #expect(CharacterCatalog.missionRewardLockedHints.contains(SnowmanAingShowcase.lockedHint))
        #expect(CharacterCatalog.missionRewardLockedCaption(Self.snowman) == "1월 공개 예정")
        #expect(!SnowmanAingShowcase.lockedHint.contains("/") && !SnowmanAingShowcase.lockedHint.contains("~"), "날짜(기간)를 앱에 박았다")
    }

    @Test("초상: 받은 그림이 없으면 아잉 기본 초상(빈 그림 · 이니셜 아님)")
    func portraitFallback() throws {
        let shared = RemotePortraitSource.shared
        shared.uninstall()
        defer { shared.uninstall() }
        for expression in AingCharacterArt.Expression.allCases {
            let aing = try #require(AingCharacterArt.portraitImage(id: AingCharacterArt.defaultID, expression: expression))
            let snow = try #require(AingCharacterArt.portraitImage(id: Self.snowman, expression: expression), "눈사람 초상이 빈 그림이다")
            #expect(V1025SnowmanTests.pixels(snow) == V1025SnowmanTests.pixels(aing), "\(expression) — 받기 전 눈사람이 아잉 초상과 다르다")
        }
    }
}
