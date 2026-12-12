import Foundation
import CheckCore

// MARK: - 상점 [소모품] · 울트라 찌르기권 여러 장 (맥 셋째 판 4-1-5 · §5-2)
//
// 수량은 1 ~ 서버 상한(`ultra_buy_max` — `ultraBuyMax`). 앱에 상한 숫자를 박지 않는다(값이 없으면 1장 고정). 사기는 언제나 `buyUltra(count:)`
// 한 번(`confirmShopPurchase` 하나만 부른다). 합계(한 장 값 × N)로 모자람을 판다(`shopSelectionPrice`).

extension WorkTimerStore {
    /// 한 번에 살 수 있는 수의 상한. 서버가 말하지 않았으면 1(지금처럼 한 장 고정).
    var ultraQuantityMax: Int { max(1, ultraBuyMax ?? 1) }

    /// 화면 · 사기가 읽는 수 — 고른 수를 1 ~ 상한으로 접는다(상한이 그 사이 내려와도 넘긴 수로 사지 않게).
    var ultraQuantity: Int { min(max(1, shopUltraQuantity), ultraQuantityMax) }

    /// [+]는 **상한에서만** 막힌다(살 수 있는 수에서 막으면 왜 막혔는지 말이 없다 — 모자라면 단추 자리가 '루비 N개 부족').
    var canIncreaseUltraQuantity: Bool { purchasingID == nil && ultraQuantity < ultraQuantityMax }
    var canDecreaseUltraQuantity: Bool { purchasingID == nil && ultraQuantity > 1 }

    /// 수를 바꾸면 지난 안내(서버가 말한 모자람 · 구매 실패)는 내린다 — 새 수에 대한 말이 아니다. 실패 뒤 잠금은 그대로다.
    func increaseUltraQuantity() {
        guard canIncreaseUltraQuantity else { return }
        shopUltraQuantity = ultraQuantity + 1
        shopNotice = nil
    }

    func decreaseUltraQuantity() {
        guard canDecreaseUltraQuantity else { return }
        shopUltraQuantity = ultraQuantity - 1
        shopNotice = nil
    }

    /// 상점을 그 탭 · 그 소모품을 고른 채 연다 — 콕 위 울트라 0장 '상점에서 사기 ›'(셋째 판 4-2-2)가
    /// `openShop(tab: .consumables, select: .ultra, origin: .poke)` 로 부른다. ‹ 는 들어온 곳으로(`backFromShopPanel`).
    func openShop(tab: ShopTab, select item: ShopSelection, origin: ShopOrigin) {
        openShop(tab: tab, select: nil as String?, origin: origin)
        guard isShopPanelVisible, shopTab == tab, shopSelection != item else { return }
        selectShopItem(item)
    }

    /// 산 직후 판의 [콕 찌르기로 ›] — 상점을 닫고 콕 화면을 연다(울트라를 쓰는 곳).
    func openPokeFromShop() {
        guard !isPokePanelVisible else { return }
        togglePokePanel()
    }
}
