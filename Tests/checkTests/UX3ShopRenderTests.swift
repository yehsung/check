import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

/// 맥 셋째 판 갈래 a · A1 — 상점 탭 넷 · [캐릭터] 탭 한 줄 판 · 캐릭터 고르기 · 루비 내역 줄.
///
/// 렌더는 상태마다 어두운 · 밝은 두 장(`UX3_SHOTS_DIR` 이 있을 때만 PNG 를 쓴다 — 없으면 렌더만 하고 단언).
/// 맥 상점 팔레트(`CheckTheme`)는 고정 색이라 두 모드가 같은 그림이어야 한다(구성 · 글 · 위치 같음 — 대표 상시 규칙 1).
@Suite("맥 셋째 판 A1 상점 · 캐릭터 고르기")
@MainActor
struct UX3ShopRenderTests {

    // MARK: - 순수 판정

    @Test("탭은 [캐릭터 · 뽑기 · 오목알 · 소모품] 순서 — 뽑기 · 스킨 상점이 없으면 그 탭만 빠진다")
    func visibleTabs() {
        #expect(ShopTab.visible(gachaAvailable: true, omokSkinsAvailable: true) == [.characters, .gacha, .omokSkins, .consumables])
        #expect(ShopTab.visible(gachaAvailable: false, omokSkinsAvailable: true) == [.characters, .omokSkins, .consumables])
        #expect(ShopTab.visible(gachaAvailable: false, omokSkinsAvailable: false) == [.characters, .consumables])
        #expect(ShopTab.allCases.map(\.title) == ["캐릭터", "뽑기", "오목알", "소모품"])
    }

    @Test("칸 순서: 살 것(싼 순) → 뽑기 · 조각 → 선물 · 미션 → 가진 것, 같은 묶음은 서버 순서")
    func cellOrder() {
        let rows = Self.serverRows(owned: ["shiba", DevAingArt.characterID])
        let order = ShopCharacterOrder.sorted(rows, owned: ["shiba", DevAingArt.characterID]).map(\.id)
        #expect(Array(order.prefix(6)) == ["fox", "squirrel", "ghost", "jellyfish", "robot", CharacterCatalog.rubyAingID])
        #expect(Array(order[6..<9]) == [CharacterCatalog.goldAingID, CharacterCatalog.rainbowAingID, CharacterCatalog.hwooAingID])
        #expect(Array(order.suffix(2)) == ["shiba", DevAingArt.characterID])
        // 이번에 산 칸은 제자리(살 것 묶음 · 값 순)에 남는다.
        let kept = ShopCharacterOrder.sorted(rows, owned: ["shiba", DevAingArt.characterID, "fox"], keepsPlace: ["fox"]).map(\.id)
        #expect(kept.first == "fox")
        let gifts = Set(order[9..<(order.count - 2)])
        #expect(gifts == [CharacterCatalog.cakeStrawberryAingID, CharacterCatalog.cakeChocoAingID, CharacterCatalog.isulAingID,
                          CharacterCatalog.peperoAingID])
    }

    @Test("한 줄 판 갈래 — 살 것 · 모자람 · 산 직후 · 가진 것 · 입은 것 · 선물 · 뽑기 · 미션")
    func barStates() {
        let rows = Self.serverRows(owned: ["shiba"])
        func bar(_ id: String, owned: Bool = false, worn: Bool = false, bought: Bool = false, gift: Bool = false,
                 price: Int? = nil, balance: Int? = 250) -> ShopCharacterBar {
            ShopCharacterBar.of(id: id, owned: owned, worn: worn, justBought: bought, rows: rows, giftArrived: gift,
                                gachaAvailable: true, price: price, balance: balance)
        }
        #expect(bar("fox", price: 60) == .buy(price: 60, shortfall: nil))
        #expect(bar(CharacterCatalog.rubyAingID, price: 1000) == .buy(price: 1000, shortfall: "루비 750개 부족"))
        #expect(bar("fox", price: 60, balance: nil) == .buy(price: 60, shortfall: nil), "잔량을 모르면 모자람을 지어내지 않는다")
        #expect(bar("fox", owned: true, bought: true) == .bought)
        #expect(bar(DevAingArt.characterID, owned: true) == .wear)
        #expect(bar("shiba", owned: true, worn: true) == .worn)
        #expect(bar(CharacterCatalog.cakeChocoAingID, gift: true) == .openGift)
        #expect(bar(CharacterCatalog.peperoAingID) == .say("빼빼로 데이 선물"))
        #expect(bar(CharacterCatalog.isulAingID) == .say("술 한잔 선물"))
        #expect(bar(CharacterCatalog.goldAingID) == .toGacha)
        #expect(bar(CharacterCatalog.hwooAingID) == .toGacha)
        #expect(bar(DevAingArt.characterID) == .toMission)
        #expect(ShopText.bought("여우") == "여우를 샀어요")
        #expect(ShopText.bought("다람쥐") == "다람쥐를 샀어요")
        #expect(ShopText.bought("로봇") == "로봇을 샀어요")
    }

    @Test("고르기 · 사기 · 입기 흐름 — 어떤 칸이든 고르고, 산 칸은 고른 채 [지금 입기], 같은 칸을 다시 누르면 푼다")
    func pickFlow() {
        let store = Self.store(owned: ["shiba"])
        store.selectShopItem(.character("fox"))
        #expect(store.shopPickedCharacterID == "fox" && store.shopSelection == .character("fox"))
        store.selectShopItem(.character("fox"))
        #expect(store.shopPickedCharacterID == nil && store.shopSelection == nil)
        store.selectShopItem(.character("shiba"))
        #expect(store.shopPickedCharacterID == "shiba" && store.shopSelection == nil, "가진 칸도 고른다(판 [입기]) — 살 것으로는 안 담는다")
        store.selectShopItem(.character(CharacterCatalog.goldAingID))
        #expect(store.shopPickedCharacterID == CharacterCatalog.goldAingID && !store.isGachaPanelOpen && store.shopTab == .characters,
                "황금 칸은 뽑기 판을 말없이 펼치지 않는다 — 판 [뽑기 탭으로 ›]")
        store.selectShopTab(.gacha)
        #expect(store.shopTab == .gacha && store.isGachaPanelOpen && store.shopPickedCharacterID == nil)
        store.selectShopTab(.consumables)
        #expect(store.shopTab == .consumables && !store.isGachaPanelOpen)
    }

    @Test("캐릭터 고르기에서 못 가진 칸 → 상점이 그 칸을 고른 채 열리고 ‹ 는 고르기로 돌아온다")
    func pickerToShopAndBack() {
        let store = Self.store(owned: ["shiba"])
        store.toggleCharacterPanel()
        store.openShopForLockedCharacter("fox")
        #expect(store.isShopPanelVisible && !store.isCharacterPanelVisible)
        #expect(store.shopTab == .characters && store.shopPickedCharacterID == "fox" && store.shopOrigin == .characterPicker)
        store.backFromShopPanel()
        #expect(!store.isShopPanelVisible && store.isCharacterPanelVisible, "‹ 는 들어온 화면(고르기)으로")
        // 황금 · 무지개 · 흑우는 [뽑기] 탭으로(창을 바로 열지 않는다).
        store.openShopForLockedCharacter(CharacterCatalog.goldAingID)
        #expect(store.isShopPanelVisible && store.shopTab == .gacha && store.isGachaPanelOpen)
        store.backFromShopPanel()
        #expect(store.isCharacterPanelVisible)
        // 레일 [상점]으로 들어온 상점의 ‹ 는 홈.
        store.closeCharacterPanel()
        store.toggleShopPanel()
        store.backFromShopPanel()
        #expect(!store.isShopPanelVisible && !store.isCharacterPanelVisible)
    }

    // MARK: - 렌더 (상태마다 어두운 · 밝은)

    enum ShopState: String, CaseIterable {
        case first, pick, bought, owned, worn, short, gift, pepero, gold
    }

    @Test("상점 [캐릭터] 탭 — 시안 아홉 상태를 어두운 · 밝은으로 그린다(구성 단언)", arguments: ShopState.allCases)
    func renderShopStates(_ state: ShopState) throws {
        let store = Self.store(for: state)
        var heights: [CGFloat] = []
        for (look, appearance) in Self.looks {
            let view = CheckShopPanel(store: store, clipsOverflowInsteadOfScroll: true, onBack: {})
            let bitmap = try #require(Self.render(view, appearance: appearance))
            heights.append(CGFloat(bitmap.pixelsHigh) / 2)
            Self.save(bitmap, name: "shop-characters-\(state.rawValue)-\(look).png")
        }
        #expect(heights[0] == heights[1], "어두운 · 밝은 구성이 갈렸다: \(heights)")
        // 판 유무: 고르기 전에는 판이 없다(그 자리까지 칸 격자) · 고르면 판이 선다. 패널 높이는 같아야 한다(고르는 순간 창이 출렁이지 않게).
        let first = Self.store(for: .first)
        let baseline = try #require(Self.render(CheckShopPanel(store: first, clipsOverflowInsteadOfScroll: true, onBack: {}),
                                                appearance: Self.looks[0].1))
        if state != .owned && state != .worn {
            #expect(abs(heights[0] - CGFloat(baseline.pixelsHigh) / 2) < 0.5, "고르기 전후 패널 높이가 다르다: \(heights[0]) vs \(CGFloat(baseline.pixelsHigh) / 2)")
        }
    }

    @Test("탭 넷과 다른 탭 본문도 어두운 · 밝은으로 그린다(뽑기 · 오목알 · 소모품)")
    func renderOtherTabs() throws {
        for tab in [ShopTab.gacha, .omokSkins, .consumables] {
            let store = Self.store(for: .first)
            store.selectShopTab(tab)
            #expect(store.shopTab == tab)
            for (look, appearance) in Self.looks {
                let view = CheckShopPanel(store: store, clipsOverflowInsteadOfScroll: true, onBack: {})
                let bitmap = try #require(Self.render(view, appearance: appearance))
                Self.save(bitmap, name: "shop-tab-\(tab)-\(look).png")
            }
        }
    }

    @Test("캐릭터 고르기 — 풀이 줄 없음 · 머리 '상점 ›' · 입은 칸 '✓ 착용 중' 알약")
    func renderPicker() throws {
        let store = Self.store(owned: ["shiba"])
        let defaults = UX3ShopRenderTests.defaults("picker")
        let selection = CharacterSelection(defaults: defaults, catalog: CheckCharacter3DScene.catalog)
        _ = selection.select("shiba")
        for (look, appearance) in Self.looks {
            let panel = CheckCharacterPanel(catalog: CheckCharacter3DScene.catalog, selection: selection,
                                            broadcast: CharacterSelectionBroadcast(), clipsOverflowInsteadOfScroll: true,
                                            onBack: {}, isUnlocked: { store.isCharacterUnlocked($0) },
                                            priceOf: { store.shopPrice(of: $0) }, isListed: { store.isCharacterListed($0) },
                                            onOpenShop: {})
            let bitmap = try #require(Self.render(panel, appearance: appearance))
            Self.save(bitmap, name: "character-picker-worn-\(look).png")
        }
        let source = try V0317ShopTests.source("CheckCharacterPanel.swift")
        #expect(!source.contains("Text(\"오버레이와 메뉴바에 나오는 내 캐릭터예요.\")"), "풀이 줄을 뺐다(decl-17)")
        #expect(CheckCharacterPanel.shopEntry == "상점 ›")
    }

    @Test("루비 내역 줄 — 줄마다 잔액을 빼고 말풍선으로(decl-21)")
    func ledgerRowDropsBalance() throws {
        let source = try V0317ShopTests.source("CheckRubyLedgerPanel.swift")
        #expect(!source.contains("Text(RubyLedgerText.balanceAfter("), "줄 오른쪽 아래 '잔액 N' 글을 뺐다")
        #expect(source.contains(".checkTooltip(RubyLedgerText.balanceAfter(item.balanceAfter))"), "그때 잔액은 줄 말풍선으로")
    }

    // MARK: - 픽스처

    static let looks: [(String, NSAppearance?)] = [("dark", NSAppearance(named: .darkAqua)), ("light", NSAppearance(named: .aqua))]

    /// 서버 모양 줄(시안과 같은 캐릭터 · 값).
    static func serverRows(owned: Set<String>) -> [ShopCharacterRow] {
        func row(_ id: String, _ price: Int?, gacha: Bool? = nil, gift: Bool? = nil) -> ShopCharacterRow {
            var r = ShopCharacterRow(id: id, price: price, owned: owned.contains(id))
            r.gachaOnly = gacha
            r.giftOnly = gift
            return r
        }
        return [
            row(CharacterCatalog.goldAingID, 1000, gacha: true),
            row("fox", 60), row("squirrel", 60),
            row(CharacterCatalog.cakeStrawberryAingID, 0, gacha: true, gift: true),
            row("ghost", 100), row("shiba", 100), row("jellyfish", 140),
            row(CharacterCatalog.rainbowAingID, 1000, gacha: true),
            row(CharacterCatalog.cakeChocoAingID, 0, gacha: true, gift: true),
            row("robot", 200), row(CharacterCatalog.hwooAingID, 1000, gacha: true),
            row(CharacterCatalog.isulAingID, 0, gacha: true, gift: true),
            row(CharacterCatalog.peperoAingID, 0, gacha: true, gift: true),
            row(CharacterCatalog.rubyAingID, 1000),
            row(DevAingArt.characterID, 0, gacha: true),
        ]
    }

    static func defaults(_ label: String, function: String = #function) -> UserDefaults {
        CheckTestScratch.defaults("ux3-a1-" + label, function: function)
    }

    static func store(owned: Set<String>, ruby: Int = 250, rows: [ShopCharacterRow]? = nil,
                      function: String = #function, line: Int = #line) -> WorkTimerStore {
        let store = WorkTimerStore(service: SupabaseWorkService(),
                                   environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
                                   defaults: defaults("store-L\(line)", function: function))
        store.characterDefaults = defaults("chars-L\(line)", function: function)
        store.applyShopState(ShopStateResponse(rubyBalance: ruby, ultraBalance: 7, ultraPrice: 5, ultraBuyMax: 20,
                                               characters: rows ?? serverRows(owned: owned)))
        store.rubyBalance = ruby
        store.shopLoaded = true
        store.gachaInfo = V0354GachaMacRenderTests.info()
        store.characterSync.broadcast = CharacterSelectionBroadcast()
        store.isShopPanelVisible = true
        return store
    }

    static func store(for state: ShopState) -> WorkTimerStore {
        switch state {
        case .first:
            return store(owned: ["shiba"])
        case .pick:
            let s = store(owned: ["shiba"])
            s.selectShopItem(.character("fox"))
            return s
        case .bought:
            let s = store(owned: ["shiba", "fox"], ruby: 190)
            s.shopPickedCharacterID = "fox"
            s.shopJustBoughtID = "fox"
            s.shopBoughtThisVisit = ["fox"]
            return s
        case .owned, .worn:
            // 시안 ④는 아래로 내린 화면이다 — 렌더는 스크롤을 못 하므로 아래쪽 묶음(선물 · 가진 것)만 세워 그 모습을 본다.
            let owned: Set<String> = ["shiba", DevAingArt.characterID]
            let rows = serverRows(owned: owned).filter {
                owned.contains($0.id) || CharacterCatalog.isGiftOnlyBuiltIn($0.id)
            }
            let s = store(owned: owned, rows: rows)
            _ = CharacterSelection(defaults: s.characterDefaults, catalog: CheckCharacter3DScene.catalog).select("shiba")
            s.selectShopItem(.character(state == .owned ? DevAingArt.characterID : "shiba"))
            return s
        case .short:
            let s = store(owned: ["shiba"])
            s.selectShopItem(.character(CharacterCatalog.rubyAingID))
            return s
        case .gift:
            let s = store(owned: ["shiba"])
            s.cakeGiftOffer = CharacterGiftOffer(id: "g1", options: [CharacterCatalog.cakeChocoAingID, CharacterCatalog.cakeStrawberryAingID])
            s.selectShopItem(.character(CharacterCatalog.cakeChocoAingID))
            return s
        case .pepero:
            let s = store(owned: ["shiba"])
            s.selectShopItem(.character(CharacterCatalog.peperoAingID))
            return s
        case .gold:
            let s = store(owned: ["shiba"])
            s.selectShopItem(.character(CharacterCatalog.goldAingID))
            return s
        }
    }

    static func render(_ view: some View, appearance: NSAppearance?) -> NSBitmapImageRep? {
        var out: NSBitmapImageRep?
        let scheme: ColorScheme = appearance?.name == .darkAqua ? .dark : .light
        let body = view.environment(\.colorScheme, scheme)
            .frame(width: CheckMenuView.contentColumnWidth).fixedSize()
        let draw = {
            let renderer = ImageRenderer(content: body)
            renderer.scale = 2
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation {
                out = NSBitmapImageRep(data: tiff)
            }
        }
        if let appearance { appearance.performAsCurrentDrawingAppearance(draw) } else { draw() }
        return out
    }

    static func save(_ bitmap: NSBitmapImageRep, name: String) {
        guard let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url.appendingPathComponent(name))
    }
}
