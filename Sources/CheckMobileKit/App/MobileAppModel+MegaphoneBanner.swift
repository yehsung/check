import CheckCore
import CheckMobileShared
import Foundation

// 확성기 배너 · 폰 앱 모델 배선(계약 docs/plan/megaphone-banner-contract.md — 폰 배너).
// 뷰(`MegaphoneBannerOverlay`)는 그리기·손짓만 하고, 미룸 판정은 여기서 한다(맥 스위트가 잰다). 단추는 [닫기] + 남의 글 ···(신고 · 차단 —
// 결재 #d_UMZl7FceLmbN · 대표 #d_XUlH4NKXHOvx 두 줄만, 흐름은 `MobileAppModel+MegaphoneBannerReport.swift`).
// 〔1.0.25 · B10〕 새 글 배너(`MessageBannerStore`)도 같은 바쁨 판정을 보고, 확성기 배너와 차례로 뜬다(안드로이드 판 14 와 같은 배선).

extension MobileAppModel {
    /// 화면이 바빠 위에서 내려오는 배너를 띄우면 안 되는가 — 시트·풀스크린 커버 · 오목·체스·테트리스 화면 · 아잉 큐브 · 미니게임 판 진행 중.
    /// 〔1.0.25 · B10〕 확성기 배너와 새 글 배너(`MessageBannerStore.isScreenBusy`)가 같은 판정을 본다.
    package var isInAppBannerScreenBusy: Bool {
        MegaphoneBannerPhoneRules.isDeferred(
            // 〔1.0.26 · 배너 ···〕 메뉴가 그 배너를 붙든 동안은 모달 탐지를 보지 않는다 — 시스템 메뉴 그릇을 모달로 재면 열린 메뉴째 배너를 내린다.
            // 대결 화면 · 미니게임 판은 그대로 본다(그때는 내리고 붙들기도 풀린다 — 코어 `deferralChanged`).
            modalPresented: megaphoneBanner.isMenuHeld ? false : megaphoneModalProbe(),
            matchScreenVisible: games.isAnyMatchScreenVisible,
            miniGameRoundPlaying: games.miniGames.controller?.isPlaying ?? false
        )
    }

    /// 지금 확성기 배너를 미뤄야 하는가 — 화면이 바쁘거나 〔1.0.25 · B10〕 새 글 배너가 떠 있다(차례로).
    /// 스토어의 `isBannerDeferred` 가 이 값을 본다(앱 모델 init 이 건다).
    package var isMegaphoneBannerDeferred: Bool {
        #if DEBUG
        // 캡처 전용(`-AingCheckDemoQuietBanner YES`) — 데모 확성기 배너가 저절로 닫히지 않아 그룹 화면 위를 가린다.
        if context.isDemo, MobileDemoGroups.quietBanner() { return true }
        #endif
        return isInAppBannerScreenBusy || messageBanner.current != nil
    }

    /// 미룸이 바뀌었으면 스토어에 알린다(배너 오버레이가 대결 화면 변화 · 1초 다시 보기에서 부른다).
    package func syncMegaphoneBannerDeferral() {
        // 〔1.0.25 · B10〕 새 글 배너 먼저: 화면이 바빠졌으면 내리고, 확성기가 닫혔으면 기다리던 글을 띄운다.
        messageBanner.sync()
        let store = megaphoneBanner
        guard MegaphoneBannerPhoneRules.needsDeferralSync(
            isDeferred: isMegaphoneBannerDeferred,
            hasCurrent: store.current != nil,
            hasQueue: !store.queue.isEmpty
        ) else { return }
        store.deferralChanged()
    }

    /// 〔1.0.25 · B10〕 그 배너의 대화 · 방을 지금 보고 있는가(대소문자 무시 — 푸시 조정자의 숨김 판정과 같은 비교).
    package nonisolated static func isViewing(_ banner: MessageBanner, conversation: String?, groupChat: String?) -> Bool {
        if let peer = banner.peerID, let visible = conversation, visible.lowercased() == peer.lowercased() { return true }
        if let team = banner.teamID, let visible = groupChat, visible.lowercased() == team.lowercased() { return true }
        return false
    }
}
