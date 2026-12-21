import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 순록 아잉이 맥 가지 검토(2026-11-23) 수리의 못 — 그 결함을 잡는 시험이다(수리를 되돌리면 빨갛다 — 기준선을 같이 둔다). 네트워크 · 사용자 도메인 · 창은 안 탄다.
// 잠긴 미션 보상 칸(순록 · 개발)을 누르면 상점 바에 흐린 [구매하기] 가 섰다(판매로 읽힘) → 자물쇠 + 얻는 길 두 줄만(선물 전용 칸과 같다).
// 실제 스토어 길(selectShopItem · openShopForLockedCharacter) · 실제 상점 패널 뷰 트리를 쓴다.

/// 뷰 값 트리(Mirror)에서 타입 이름이 `name` 인 노드를 모은다(클래스로는 안 내려간다 — 스토어 순환). `V0356MissionPanelTests` 의 모으기와 같은 꼴.
private func rrfCollect(_ name: String, in value: Any, into out: inout [Any], budget: inout Int) {
    guard budget > 0 else { return }
    budget -= 1
    let mirror = Mirror(reflecting: value)
    if String(describing: mirror.subjectType) == name { out.append(value); return }
    guard mirror.displayStyle != .class else { return }
    for child in mirror.children { rrfCollect(name, in: child.value, into: &out, budget: &budget) }
}

/// ImageRenderer 로 굽는다(배율 명시 · 두 번 굽고 둘째 — 첫 두 장 함정).
@MainActor
private func rrfBitmap(_ view: some View, width: CGFloat) -> NSBitmapImageRep? {
    func once() -> NSBitmapImageRep? {
        let renderer = ImageRenderer(content: view.frame(width: width).fixedSize())
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation else { return nil }
        return NSBitmapImageRep(data: tiff)
    }
    _ = once()
    return once()
}

// MARK: - 상점 바

@MainActor
@Suite(.serialized) struct ReindeerShopBarTests {
    static let reindeer = CharacterCatalog.reindeerAingID
    static let dev = CharacterCatalog.devAingID
    static let during = REMFixture.during
    static let after = Date(timeIntervalSince1970: 1_798_210_800 + 86_400) // 2026-12-27 00:00 KST

    @Test("미션 보상 안내 전부가 판정 목록에 있다 — 모든 미션 보상 id × 날짜 경계(기간 전 · 중 · 끝 직전 · 끝 · 뒤)의 얻는 길 = missionRewardLockedHints · 선물 안내 · 다른 안내는 아니다")
    func missionHintListCoversEveryHint() {
        let instants = [ReindeerAingEvent.startsAt.addingTimeInterval(-86_400), ReindeerAingEvent.startsAt, Self.during,
                        ReindeerAingEvent.endsAt.addingTimeInterval(-1), ReindeerAingEvent.endsAt, Self.after,
                        ReindeerAingEvent.claimUntil.addingTimeInterval(86_400)]
        // 12-18 눈사람(원격 그림 — 맥 3D 목록에는 아직 없다)도 판매 아님 갈래다('1월 공개 예정' · 대표 #d_r0BGZibHjzXD).
        let missionIDs = (CheckCharacter3DScene.catalog.allIDs + RemoteArtCharacters.ids).filter { CharacterCatalog.isMissionRewardBuiltIn($0) }
        // 12-21 산타는 산타 보스전 보상('산타 보스를 잡으면 받아요' · 대표 #d_DsRR0MIxBrlY).
        #expect(Set(missionIDs) == [Self.dev, CharacterCatalog.santaAingID, Self.reindeer, RemoteArtCharacters.snowman.id],
                "미션 보상 캐릭터가 바뀌었다 — \(missionIDs)")
        var produced = Set<String>()
        for id in missionIDs {
            for now in instants {
                let hint = CharacterCatalog.missionRewardLockedHint(id, now: now)
                produced.insert(hint)
                #expect(ShopText.isMissionLockedHint(hint), "\(id) @ \(now): '\(hint)' 가 판정 목록에 없다 — 바에 [구매하기] 가 선다")
            }
        }
        #expect(produced == Set(CharacterCatalog.missionRewardLockedHints), "목록에 안 쓰이는 글자가 있다 — \(produced)")
        for gift in CharacterGiftKind.allCases { #expect(!ShopText.isMissionLockedHint(gift.copy.lockedHint)) }
        for other in [nil, "샀어요!", WorkTimerStore.pickSomethingNotice, WorkTimerStore.alreadyOwnedNotice, GachaText.gachaOnlyHint] {
            #expect(!ShopText.isMissionLockedHint(other), "\(other ?? "nil")")
        }
    }

    @Test("상점 바: 미션 보상 잠긴 칸 안내(순록 기간 중 · 끝난 뒤 · 개발)면 [구매하기] 를 안 세운다 · 선물 안내도 그대로 안 세운다 · 아무것도 안 고름 · 고름 · 다른 안내는 세운다(기준선)")
    func barHidesBuyButtonForMissionHints() {
        for hint in [ReindeerAingEvent.lockedHintDuring, ReindeerAingEvent.lockedHintAfter, DevAingMission.lockedHint] {
            #expect(!ShopText.barShowsBuyButton(selection: nil, notice: hint), "'\(hint)' 옆에 [구매하기] 가 선다")
        }
        #expect(!ShopText.barShowsBuyButton(selection: nil, notice: CakeGiftText.lockedHint))
        #expect(ShopText.barShowsBuyButton(selection: nil, notice: nil), "기준선: 아무것도 안 고른 바는 [구매하기] 자리를 지킨다")
        #expect(ShopText.barShowsBuyButton(selection: nil, notice: "샀어요!"))
        #expect(ShopText.barShowsBuyButton(selection: .character("fox"), notice: nil))
        // 골라 둔 것이 있으면(안내 글자가 무엇이든) 바는 그 상품의 바다 — 지금과 같다.
        #expect(ShopText.barShowsBuyButton(selection: .ultra, notice: ReindeerAingEvent.lockedHintDuring))
    }

    /// 순록 · 개발 행이 실린 상점(서버 미션 보상 행 — gacha_only true · 선물 아님).
    static func shopRows() -> [ShopCharacterRow] {
        [ShopCharacterRow(id: Self.reindeer, price: 2008, owned: false, gachaOnly: true, giftOnly: false),
         ShopCharacterRow(id: Self.dev, price: 2006, owned: false, gachaOnly: true, giftOnly: false)]
    }

    @Test("스토어 길: 상점 격자에서 잠긴 순록 · 개발 칸을 누름 · 캐릭터 화면의 잠긴 순록 카드를 누름(상점 열기) — 둘 다 고른 것 없음 + 얻는 길 → 바는 [구매하기] 없이 자물쇠 + 안내")
    func storePathsHideTheBuyButton() {
        for (now, expected) in [(Self.during, ReindeerAingEvent.lockedHintDuring), (Self.after, ReindeerAingEvent.lockedHintAfter)] {
            let store = V0317ShopTests.plainStore()
            store.clock = { now }
            store.applyShopState(ShopStateResponse(rubyBalance: 3_000, ultraBalance: 0, ultraPrice: 3, ultraBuyMax: 20, characters: Self.shopRows()))
            store.shopLoaded = true
            store.selectShopItem(.character(Self.reindeer))
            #expect(store.shopSelection == nil && store.shopNotice == expected, "순록 칸: \(store.shopNotice ?? "nil")")
            #expect(!ShopText.barShowsBuyButton(selection: store.shopSelection, notice: store.shopNotice), "순록 칸을 누른 바에 [구매하기] 가 선다")
            store.selectShopItem(.character(Self.dev))
            #expect(store.shopSelection == nil && store.shopNotice == DevAingMission.lockedHint)
            #expect(!ShopText.barShowsBuyButton(selection: store.shopSelection, notice: store.shopNotice), "개발 칸을 누른 바에 [구매하기] 가 선다")

            let fromPicker = V0317ShopTests.plainStore()
            fromPicker.clock = { now }
            fromPicker.openShopForLockedCharacter(Self.reindeer)
            #expect(fromPicker.shopSelection == nil && fromPicker.shopNotice == expected, "캐릭터 화면 길: \(fromPicker.shopNotice ?? "nil")")
            #expect(!ShopText.barShowsBuyButton(selection: fromPicker.shopSelection, notice: fromPicker.shopNotice))
        }
    }

    @Test("상점 패널 뷰: 잠긴 순록 · 개발 칸을 누른 판에는 [구매하기](BuyButton)가 없다 — 고르기 전엔 판이 없고 사는 칸을 고르면 판에 [구매하기](기준선) · 패널 높이는 그대로")
    func shopPanelBarHasNoBuyButton() throws {
        func shop(_ pick: ShopSelection?) -> WorkTimerStore {
            let store = V0317ShopTests.plainStore()
            store.clock = { Self.during }
            let rows = Self.shopRows() + [ShopCharacterRow(id: "fox", price: 300, owned: false, gachaOnly: false, giftOnly: false)]
            store.applyShopState(ShopStateResponse(rubyBalance: 3_000, ultraBalance: 0, ultraPrice: 3, ultraBuyMax: 20, characters: rows))
            store.shopLoaded = true
            if let pick { store.selectShopItem(pick) }
            return store
        }
        func buyButtons(_ store: WorkTimerStore) -> Int {
            var found: [Any] = []
            var budget = 400_000
            rrfCollect("BuyButton", in: CheckShopPanel(store: store, onBack: {}).body, into: &found, budget: &budget)
            return found.count
        }
        let plain = buyButtons(shop(nil))
        let fox = buyButtons(shop(.character("fox")))
        // 셋째 판(4-1-1 2번): 고르기 전에는 판이 없다(구매하기 0) — 여우를 고르면 판에 [구매하기] 하나(기준선).
        #expect(plain == 0 && fox == 1, "기준선: 판의 [구매하기] 를 뷰 트리에서 못 찾는다(빈 \(plain) · 여우 \(fox)) — 재기가 눈이 멀었다")
        let lockedReindeer = shop(.character(Self.reindeer)), lockedDev = shop(.character(Self.dev))
        #expect(lockedReindeer.shopNotice == ReindeerAingEvent.lockedHintDuring && lockedDev.shopNotice == DevAingMission.lockedHint)
        // 잠긴 미션 칸을 고른 판은 [미션 ›](파랑 길 단추)이지 [구매하기] 가 아니다.
        #expect(buyButtons(lockedReindeer) == 0, "잠긴 순록 칸을 누른 판에 [구매하기] 가 섰다")
        #expect(buyButtons(lockedDev) == 0, "잠긴 개발 칸을 누른 판에 [구매하기] 가 섰다")
        // 높이는 그대로 — 안내 두 줄은 바의 고정 높이 안에 든다.
        let width = CheckMenuView.contentColumnWidth
        let locked = try #require(rrfBitmap(CheckShopPanel(store: lockedReindeer, onBack: {}), width: width))
        let empty = try #require(rrfBitmap(CheckShopPanel(store: shop(nil), onBack: {}), width: width))
        #expect(locked.pixelsHigh == empty.pixelsHigh, "잠긴 칸 안내가 하단 바 높이를 바꿨다(\(locked.pixelsHigh) vs \(empty.pixelsHigh))")
    }
}
