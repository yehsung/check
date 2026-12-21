import AppKit
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 눈사람 아잉이 잠긴 칸(12-18 대표 #d_r0BGZibHjzXD "일단 출시해놓고. 흭득조건은 1월 공개 예정으로 해놓자") — 맥 0.4.9 몫.
// 인계 `.claude/reward-plan-1218/HANDOFF-snowman-showcase-1218.md` '세 기기' 8번 시험:
//  · p13 응답(칸 없음)에서 아무것도 안 바뀐다 · p14 응답에서 잠긴 칸 · '1월 공개 예정' · '뽑기 전용'과 [구매하기] 없음 · 행사 줄이면 부제.
@MainActor
@Suite("눈사람 잠긴 칸 — 맥 0.4.9(능력 14 · 1월 공개 예정)", .serialized)
struct SnowmanShowcaseMacTests {
    static let id = RemoteArtCharacters.snowman.id
    /// 서버 가격표 눈사람 행(인계 '서버' 1번 — price 2009 · gacha_only true). 판매를 막는 표식이지 뽑기 전용이 아니다.
    static let row = ShopCharacterRow(id: id, price: 2009, owned: false, gachaOnly: true, giftOnly: false)

    static func store(withSnowman: Bool, event: EventMission? = nil) -> WorkTimerStore {
        let store = V0317ShopTests.plainStore()
        let rows = V0354GachaMacRenderTests.shopRows() + (withSnowman ? [row] : [])
        store.applyShopState(ShopStateResponse(rubyBalance: 3000, ultraBalance: 7, ultraPrice: 3, ultraBuyMax: 20, characters: rows))
        store.rubyBalance = 3000
        store.gachaInfo = V0354GachaMacRenderTests.info(shards: 30)
        store.shopLoaded = true
        if let event { store.achievements = AchievementStatus(eventMissions: [event]) }
        return store
    }

    static let event = EventMission(key: "winter2027_work30", characterID: id, title: "겨울 근무 30시간",
                                    subtitle: "1/11~1/24 근무 30시간이면 받아요", targetSeconds: 108_000)

    @Test("능력 번호 — 공용 코어 14(눈사람을 그리면 곧 14) · 맥 스토어는 보스전 창이 있어 15(12-21) · 눈사람 그림이 없으면 14 를 못 말한다")
    func protocolFourteen() {
        #expect(ShopWire.snowmanShowcaseProtocol == 14 && ShopWire.snowmanShowcaseProtocol == ShopWire.snowmanProtocol + 1)
        let drawable = WorkTimerStore.bundledDrawableCharacterIDs
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable) == 14)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable.filter { $0 != Self.id }) == ShopWire.reindeerProtocol,
                "눈사람을 못 그리는데 14 를 말한다(번호는 누적)")
        let store = Self.store(withSnowman: false)
        #expect(store.shopProtocolVersion == ShopWire.santaBossProtocol)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable, santaBossScreen: true) == 15)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: drawable.filter { $0 != Self.id }, santaBossScreen: true) == ShopWire.reindeerProtocol,
                "14 에 못 닿았는데 15 로 건너뛴다")
    }

    @Test("판매 아님 갈래 — 눈사람은 뽑기 전용 · 살 수 있음 · 조각 교환 어디에도 안 든다(서버 표식 gacha_only 가 와도)")
    func notForSale() {
        #expect(CharacterCatalog.isMissionRewardBuiltIn(Self.id) && CharacterCatalog.isSnowmanAing(Self.id))
        #expect(!Self.row.isPurchasable && !Self.row.isGachaOnly && Self.row.isMissionReward)
        let store = Self.store(withSnowman: true)
        #expect(!WorkTimerStore.isGachaOnly(Self.id, rows: store.shopCharacters), "'뽑기 전용'으로 읽힌다")
        #expect(ShopCardLine.of(id: Self.id, owned: false, rows: store.shopCharacters) == .missionLocked)
        #expect(!store.gachaOffers(Self.id), "뽑기가 눈사람을 낸다고 읽는다")
        #expect(store.gachaShardCost(of: Self.id) == nil, "조각 교환값이 있다")
        #expect(!CharacterCatalog.isGachaOnlyBuiltIn(Self.id) && !CharacterCatalog.isGiftOnlyBuiltIn(Self.id))
    }

    @Test("p13 응답(눈사람 행 없음) — 칸이 안 선다 · 다른 칸은 그대로 / p14 응답 — 잠긴 칸이 선다")
    func listedOnlyWhenServerSends() {
        let before = Self.store(withSnowman: false)
        #expect(!before.isCharacterListed(Self.id), "서버가 안 실었는데 잠긴 칸이 선다")
        let after = Self.store(withSnowman: true)
        #expect(after.isCharacterListed(Self.id))
        for other in V0354GachaMacRenderTests.shopRows().map(\.id) {
            #expect(before.isCharacterListed(other) == after.isCharacterListed(other), "\(other) 의 칸이 눈사람 행 때문에 바뀌었다")
        }
    }

    @Test("잠긴 칸 글자 — 아래 줄 '1월 공개 예정' · 누르면 '얻는 방법은 1월에 공개돼요' · 고르지 않음([구매하기] 없음) · 되돌림 안내")
    func lockedCopy() {
        #expect(SnowmanAingShowcase.lockedCaption == "1월 공개 예정" && SnowmanAingShowcase.lockedHint == "얻는 방법은 1월에 공개돼요")
        let store = Self.store(withSnowman: true)
        #expect(store.missionLockedCaption(Self.id) == "1월 공개 예정")
        // 상점 칸 아래 줄: 눈사람만 그 글 · 개발 · 순록 아잉이는 한 마디 '미션' 그대로(셋째 판).
        #expect(ShopText.cellMissionCaption(Self.id, caption: store.missionLockedCaption(Self.id)) == "1월 공개 예정")
        for other in [CharacterCatalog.devAingID, CharacterCatalog.reindeerAingID] {
            #expect(ShopText.cellMissionCaption(other, caption: store.missionLockedCaption(other)) == ShopText.cellMission)
        }
        #expect(store.missionLockedHint(Self.id) == "얻는 방법은 1월에 공개돼요")
        store.selectShopItem(.character(Self.id))
        #expect(store.shopSelection == nil && store.shopNotice == "얻는 방법은 1월에 공개돼요", "눈사람을 살 것으로 골랐다")
        #expect(ShopText.isMissionLockedHint(SnowmanAingShowcase.lockedHint))
        #expect(!ShopText.barShowsBuyButton(selection: nil, notice: SnowmanAingShowcase.lockedHint))
        #expect(WorkTimerStore.revertNotice(for: Self.id, rows: store.shopCharacters).hasSuffix("얻는 방법은 1월에 공개돼요"))
        #expect(CheckCharacterPanel.lockedLabel(Self.id, name: "눈사람 아잉이") == "눈사람 아잉이 잠김 — 얻는 방법은 1월에 공개돼요")
        // 날짜를 앱에 박지 않는다.
        for text in [SnowmanAingShowcase.lockedCaption, SnowmanAingShowcase.lockedHint] {
            #expect(!text.contains("/") && !text.contains("~"), "'\(text)' 에 날짜가 박혔다")
        }
    }

    @Test("행사 줄이 오면 — 아래 줄 '겨울 이벤트' · 안내는 그 줄의 부제(앱 업데이트 없이) · 부제가 비면 그 줄 제목 · 고르지 않는다(id 로 먼저 거른다)")
    func eventLineOverrides() {
        let store = Self.store(withSnowman: true, event: Self.event)
        #expect(store.missionLockedCaption(Self.id) == "겨울 이벤트")
        #expect(store.missionLockedHint(Self.id) == "1/11~1/24 근무 30시간이면 받아요")
        store.selectShopItem(.character(Self.id))
        #expect(store.shopSelection == nil && store.shopNotice == "1/11~1/24 근무 30시간이면 받아요", "행사 부제 안내인데 살 것으로 골랐다")
        // 부제가 비면 그 줄의 제목(세 기기 같게 — 공용 `SnowmanAingShowcase.hint`).
        let blank = EventMission(key: "winter2027_work30", characterID: Self.id, title: "겨울 근무 30시간", subtitle: "", targetSeconds: 3_600)
        #expect(SnowmanAingShowcase.hint(events: [blank]) == "겨울 근무 30시간")
        // 다른 캐릭터의 행사 줄(순록)은 눈사람 글자를 바꾸지 않는다.
        let reindeer = EventMission(key: ReindeerAingEvent.missionKey, characterID: CharacterCatalog.reindeerAingID, title: "순록",
                                    subtitle: "12/14~12/25 근무 20시간이면 받아요", targetSeconds: 72_000)
        let other = Self.store(withSnowman: true, event: reindeer)
        #expect(other.missionLockedCaption(Self.id) == "1월 공개 예정" && other.missionLockedHint(Self.id) == "얻는 방법은 1월에 공개돼요")
    }

    @Test("미션 화면 묶음 제목 '이벤트' · 순록 잠긴 칸 글자 '크리스마스 이벤트'는 그대로")
    func sectionTitle() {
        #expect(EventMissionCopy.sectionTitle == "이벤트")
        #expect(ReindeerAingEvent.lockedCaption == "크리스마스 이벤트")
        #expect(CharacterCatalog.missionRewardLockedCaption(CharacterCatalog.reindeerAingID) == "크리스마스 이벤트")
        #expect(CharacterCatalog.missionRewardLockedCaption(CharacterCatalog.devAingID) == DevAingMission.lockedCaption)
    }

    @Test("그림 — 상점 [캐릭터] 탭에 눈사람 잠긴 칸(초상은 받기 전 · 실패면 아잉 기본) · 어두운 · 밝은 구성 같음")
    func renders() throws {
        for (name, event) in [("plain", nil as EventMission?), ("event", Self.event)] {
            let store = Self.store(withSnowman: true, event: event)
            store.openShop(tab: .characters)
            var heights: [Int] = []
            for (look, appearance) in UX3ShopRenderTests.looks {
                let view = CheckShopPanel(store: store, clipsOverflowInsteadOfScroll: true, onBack: {})
                let bitmap = try #require(UX3ShopRenderTests.render(view, appearance: appearance))
                heights.append(bitmap.pixelsHigh)
                UX3ShopRenderTests.save(bitmap, name: "snowman-shop-\(name)-\(look).png")
            }
            #expect(heights[0] == heights[1], "\(name): 어두운 · 밝은 구성이 갈렸다 \(heights)")
        }
    }
}
