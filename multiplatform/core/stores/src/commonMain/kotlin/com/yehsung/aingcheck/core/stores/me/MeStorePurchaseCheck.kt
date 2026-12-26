// 끊긴 구매 확인(캐릭터 · 오목알) — 맥 `WorkTimerStoreShopPurchaseCheck.swift` 와 같은 규칙 · 같은 글.
package com.yehsung.aingcheck.core.stores.me

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.rules.achievements.OmokSkinPhoneText
import com.yehsung.aingcheck.core.rules.achievements.OmokSkinsState
import com.yehsung.aingcheck.core.rules.achievements.OmokStoneSkin
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError

// 사기 요청이 답을 못 받고 끊겨도 서버는 이미 팔았을 수 있다. 실패라고 하지 않고 다시 읽어, 실제로 가졌는지로 말한다:
//   가졌다 → 산 때와 같은 글 · 안 가졌다 → '구매 실패' · 다시 읽기도 실패 → 모른다([MeText.buyUnverified]).
// 읽는 동안은 사기가 잠긴다. 모르는 채인 것을 다시 누르면 사지 않고 먼저 읽고, 안 가진 것이 확실할 때만 이어서 산다.

/** 답을 못 받은 구매의 확인. 캐릭터와 오목알이 한 벌씩 쥔다. */
internal class MePurchaseCheck {
    /** 샀는지 다시 읽고 있는 것. 서 있는 동안 사기가 잠긴다. */
    var readingID by mutableStateOf<String?>(null)
        private set

    /** 샀는지 아직 모르는 것들(읽고 있는 것도 든다). */
    private var unknownIDs by mutableStateOf<Set<String>>(emptySet())

    /** 마지막으로 확인한 것 — 화면의 확인 글은 이것을 말한다. */
    private var subjectID: String? = null

    /** 다시 눌러서 하는 확인이면 그때 본 값. 안 가졌고 값이 그대로일 때만 이어서 산다. */
    private var retryPrice: Long? = null

    val hasUnknown: Boolean get() = unknownIDs.isNotEmpty()

    fun needsReadFirst(id: String): Boolean = id in unknownIDs

    fun begin(id: String, retryPrice: Long?) {
        unknownIDs = unknownIDs + id
        readingID = id
        subjectID = id
        this.retryPrice = retryPrice
    }

    /** 다른 칸을 눌렀다 — 확인은 계속하되 이어서 사지는 않는다. */
    fun forgetRetry() {
        retryPrice = null
    }

    /** 화면을 떠났다 — 잠금을 푼다. 모르는 것은 남아, 돌아와 누르면 먼저 읽는다. */
    fun release() {
        readingID = null
        retryPrice = null
    }

    fun reset() {
        release()
        unknownIDs = emptySet()
        subjectID = null
    }

    /** 읽기가 끝났다. [ownedOf] 가 null 이면 이번에도 모른다. 확인하던 것이 없었으면 null. */
    fun settle(ownedOf: (String) -> Boolean?): MePurchaseVerdict? {
        val id = subjectID
        if (id == null || unknownIDs.isEmpty()) return null
        val verdict = MePurchaseVerdict(id, ownedOf(id), retryPrice)
        unknownIDs = unknownIDs.filter { ownedOf(it) == null }.toSet()
        release()
        return verdict
    }
}

internal data class MePurchaseVerdict(val id: String, val owned: Boolean?, val retryPrice: Long?)

/** 이 실패로는 팔렸는지 알 수 없는가 — 연결 끊김 · 시간 초과 · 취소 · 5xx · 읽지 못한 답. 서버가 답을 준 거절(4xx)은 안 팔린 것이다. */
internal fun isPurchaseOutcomeUnknown(error: Throwable): Boolean {
    val answered = error as? SupabaseWorkServiceError ?: return true
    return answered is SupabaseWorkServiceError.InvalidResponse && answered.statusCode !in 400..499
}

private fun isPurchaseCheckNotice(text: String?): Boolean = text == MeText.buyChecking || text == MeText.buyUnverified

/** 루비가 빠졌을 수 있다 — 같은 값을 다시 적어 횟수를 올리면, 그 전에 떠난 잔량 조회가 늦게 와도 버려진다. */
private fun MeStore.outdateEarlierRubyReads() {
    context.ruby.rubyBalance = context.ruby.rubyBalance
}

// MARK: 캐릭터

/** 상점을 다시 읽어 확인한다. 답은 그 읽기의 끝([loadShop])이 [settleCharacterPurchaseCheck] 로 낸다. */
internal fun MeStore.checkCharacterPurchase(id: String, retryPrice: Long? = null) {
    characterPurchaseCheck.begin(id, retryPrice)
    if (shopSelection == id) shopNotice = MeText.buyChecking
    outdateEarlierRubyReads()
    // 띄운 읽기는 다음 차례에 떠난다 — 그 사이 닿는 옛 답(사기 전의 답)으로 확인을 끝내지 않게 번호를 지금 올린다.
    nextSerial("shop")
    launch { loadShop() }
}

/** 확인하는 것을 다시 골랐을 때의 글(왜 잠겼는지). 다른 것이면 null. */
internal val MeStore.purchaseCheckNoticeForSelection: String?
    get() = if (shopSelection != null && characterPurchaseCheck.readingID == shopSelection) MeText.buyChecking else null

internal fun MeStore.settleCharacterPurchaseCheck(didRead: Boolean) {
    val verdict = characterPurchaseCheck.settle { id -> if (didRead) shopCharacters.firstOrNull { it.id == id }?.owned else null } ?: return
    // 그 사이 다른 것을 골랐거나 화면을 떠났으면 그 자리의 글을 덮지 않는다.
    val isWatching = shopSelection == verdict.id && isPurchaseCheckNotice(shopNotice)
    if (verdict.owned == true && shopSelection == verdict.id) shopSelection = null
    if (!isWatching) return
    if (verdict.owned == false && verdict.retryPrice != null && verdict.retryPrice == price(verdict.id)) {
        confirmPurchase()
        return
    }
    shopNotice = when (verdict.owned) {
        true -> MeText.bought
        false -> MeText.buyFailed
        null -> MeText.buyUnverified
    }
}

// MARK: 오목알

/** 오목알 상태를 다시 읽어 확인한다(가짐 · 낌 · 루비가 한 답에 있다). */
internal fun MeStore.checkOmokSkinPurchase(skin: OmokStoneSkin, retryPrice: Long? = null) {
    omokSkinPurchaseCheck.begin(skin.wireValue, retryPrice)
    omokSkinNotice = MeText.buyChecking
    outdateEarlierRubyReads()
    rereadOmokSkins()
}

/** [state] = 이번 읽기의 답. null 이면 못 읽었다. */
internal fun MeStore.settleOmokSkinPurchaseCheck(state: OmokSkinsState?) {
    val verdict = omokSkinPurchaseCheck.settle { id -> state?.rows?.firstOrNull { it.id == id }?.owned } ?: return
    if (!isPurchaseCheckNotice(omokSkinNotice)) return
    val skin = OmokStoneSkin.fromWire(verdict.id) ?: return
    if (verdict.owned == false && verdict.retryPrice != null && verdict.retryPrice == omokSkinPrice(skin)) {
        buyOmokSkin(skin)
        return
    }
    omokSkinNotice = when (verdict.owned) {
        // 사면 서버가 바로 끼운다. 그 사이 다른 기기에서 바꿔 꼈으면 '이제 내 돌은 …' 은 거짓이라 산 것만 말한다.
        true -> if (state?.equipped == skin) OmokSkinPhoneText.bought(skin) else MeText.bought
        false -> MeText.buyFailed
        null -> MeText.buyUnverified
    }
}
