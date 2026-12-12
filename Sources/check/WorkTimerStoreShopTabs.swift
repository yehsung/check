import Foundation
import CheckCore

// MARK: - 상점 탭 · 상점 문 · 입기 (맥 셋째 판 4-1-1 · 4-1-2)
//
// 상점 탭은 넷([캐릭터 · 뽑기 · 오목알 · 소모품] — `ShopTab`). 탭을 바꾸는 문은 `selectShopTab` 하나, 상점을 여는 문은 `openShop` 하나다
// (레일 [상점]은 예전처럼 `toggleShopPanel` — 같은 첫 화면). 캐릭터 고르기에서 열면 상점 ‹ 가 고르기로 돌아간다(`backFromShopPanel`).

extension WorkTimerStore {
    /// 탭 단추. 고른 것 · 안내 · 방금 산 것은 그 탭 몫이라 내리고, 작성기 · 뽑기 판처럼 탭 본문에 사는 것은 떠나는 탭과 함께 접는다.
    /// [뽑기] 탭으로 가는 것은 뽑기 판을 여는 것과 같다(`openGachaPanel` — 구매 왕복 중이면 안 간다).
    func selectShopTab(_ tab: ShopTab) {
        guard shopTab != tab else { return }
        guard purchasingID == nil else { return }
        if megaphone.isComposerOpen { megaphone.close() }
        shopSelection = nil
        shopNotice = nil
        shopPickedCharacterID = nil
        shopJustBoughtID = nil
        if tab == .gacha {
            openGachaPanel()
            return
        }
        if isGachaPanelOpen { closeGachaPanel() }
        shopTab = tab
    }

    /// 상점을 여는 문 하나(둘째 판 s1 · s2 · 셋째 판 4-1-2). `select` 면 [캐릭터] 탭에서 그 칸을 고른 채 연다
    /// ([뽑기] 탭이면 조각 교환 전용 캐릭터만 그 교환 칸을 고른다 — `showGachaTab(for:)`).
    /// `origin` 이 캐릭터 고르기면 상점 ‹ 가 고르기로 돌아간다(첫 판 pop-18 '들어온 화면으로').
    func openShop(tab: ShopTab = .characters, select id: String? = nil, origin: ShopOrigin = .home) {
        // 가입 보상 한 줄은 상점을 한 번 열면 할 일을 다 했다(셋째 판 4-4-4 4번).
        showsWelcomeRuby = false
        if !isShopPanelVisible { toggleShopPanel() }
        guard isShopPanelVisible else { return }
        shopOrigin = origin
        if tab == .gacha {
            showGachaTab(for: id)
            return
        }
        selectShopTab(tab)
        if let id, tab == .characters, shopPickedCharacterID != id {
            selectShopItem(.character(id))
        }
    }

    /// 상점 ‹ — 캐릭터 고르기에서 왔으면 고르기로, 아니면 홈으로.
    func backFromShopPanel() {
        let origin = shopOrigin
        closeShopPanel()
        if origin == .characterPicker, !isCharacterPanelVisible {
            toggleCharacterPanel()
        }
        if origin == .poke, !isPokePanelVisible {
            togglePokePanel()
        }
    }

    /// 지금 입은 캐릭터(로컬 선택 — 고르기 화면 · 메뉴바와 같은 값). 화면은 `characterSync.broadcast.revision` 으로 바뀜을 듣는다.
    var wornCharacterID: String {
        CharacterSelection(defaults: characterDefaults, catalog: CheckCharacter3DScene.catalog).selectedID
    }

    /// 판의 [입기] · [지금 입기] — 케이크 선물 입기와 **같은 길**(로컬 저장 → 방송 → 서버 `set_character` — `wearCakeGift`).
    /// 입고 나면 판은 '✓ 착용 중'이 된다(`ShopCharacterBar.of` 는 입은 것을 산 직후보다 먼저 본다).
    func wearCharacter(_ id: String) {
        let selection = CharacterSelection(defaults: characterDefaults, catalog: CheckCharacter3DScene.catalog)
        if CheckCharacterPicker.choose(id, selection: selection, broadcast: characterSync.broadcast) {
            pushSelectedCharacter(announcesFailure: true)
        }
    }
}
