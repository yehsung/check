// 원본: Sources/CheckMobileKit/App/MobileAppModel+MegaphoneBanner.swift @ f3360b47(8e83aa35)
// 확성기 배너 · 폰 앱 모델 배선(계약 docs/plan/megaphone-banner-contract.md — 폰 배너).
// 뷰(androidApp MegaphoneBannerOverlay)는 그리기·손짓만 하고, 미룸 판정은 여기서 한다(JVM 시험이 잰다). 단추는 [닫기] + 남의 글 ···(결재 #d_UMZl7FceLmbN — 신고 · 차단).
package com.yehsung.aingcheck.feature.phone.app

import com.yehsung.aingcheck.core.stores.rummy.defersMegaphoneBanner
import com.yehsung.aingcheck.feature.phone.messages.MegaphoneBannerPhoneRules

/**
 * 화면이 바빠 위에서 내려오는 배너를 띄우면 안 되는가 — 시트·대화상자 · 오목·체스·테트리스·큐브 화면 · 미니게임 판 진행 중 · 아잉 큐브 판.
 * 〔판 14 · B10〕 확성기 배너와 새 글 배너(MessageBannerStore.isScreenBusy)가 같은 판정을 본다.
 */
val PhoneAppModel.isInAppBannerScreenBusy: Boolean
    get() = MegaphoneBannerPhoneRules.isDeferred(
        modalPresented = megaphoneModalProbe(),
        matchScreenVisible = games.isAnyMatchScreenVisible,
        miniGameRoundPlaying = games.miniGames.controller?.isPlaying ?: false,
        rummyLive = rummy.defersMegaphoneBanner,
    )

/** 지금 확성기 배너를 미뤄야 하는가 — 화면이 바쁘거나 〔판 14 · B10〕 새 글 배너가 떠 있다(차례로). 스토어의 isBannerDeferred 가 이 값을 본다. */
val PhoneAppModel.isMegaphoneBannerDeferred: Boolean
    get() = isInAppBannerScreenBusy || messageBanner.current != null

/** 미룸이 바뀌었으면 스토어에 알린다(배너 오버레이가 대결 화면 변화 · 1초 다시 보기에서 부른다). */
fun PhoneAppModel.syncMegaphoneBannerDeferral() {
    // 〔판 14 · B10〕 새 글 배너 먼저: 화면이 바빠졌으면 내리고, 확성기가 닫혔으면 기다리던 글을 띄운다.
    messageBanner.sync()
    val store = megaphoneBanner
    // 〔판 15 · §3-2〕 ··· 메뉴가 열려 붙든 동안은 미룸 검사가 배너를 내리지 않는다(DropdownMenu 는 팝업이라 지금도 모달로 안 잡히지만 아이폰과 같은 규칙).
    if (store.isMenuHeld && store.current != null) return
    if (!MegaphoneBannerPhoneRules.needsDeferralSync(isMegaphoneBannerDeferred, store.current != null, store.queue.isNotEmpty())) return
    store.deferralChanged()
}
