// 원본: 없음 — 〔판 15 · 대표 결재 #d_UMZl7FceLmbN〕 받은 확성기 배너 ··· 메뉴의 순수 규칙(SPEC .claude/mobile-design-1207/megaphone-report-1212 §3-1).
// 지난 확성기 줄 규칙([MessagesMegaphoneFeedRules.actionTarget])을 배너 값([MegaphoneBanner])도 받게 넓힌 것 — 아이폰 · 맥 코어와 같은 표.
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.MegaphoneBanner

/** 배너 ··· 메뉴 항목(위에서부터). 대표 결재 #d_XUlH4NKXHOvx "배너 ··· 는 신고 · 차단 두 줄만(세 기기 모두)" — '그룹에서 내리기'는 없다(그룹 설정 '확성기 내리기'). */
enum class MegaphoneBannerAction { report, block }

/**
 * 메뉴를 연 순간의 배너 값(§3-3 ① — 고를 때 `store.current` 를 그대로 읽지 않는다). 신고 대상의 [messageID] 가 없으면(푸시로 막 뜸 ·
 * inbox 맞추기 전) 사람 신고로 접힌다.
 */
data class MegaphoneBannerActionTarget(
    val megaphoneID: String,
    val senderID: String,
    val senderName: String,
    val messageID: String?,
    val body: String,
)

object MegaphoneBannerActions {
    private const val LOCAL_ID_PREFIX = "local-"

    /**
     * 누가 무엇을 보나(§3-1 표): 남의 글 · 보낸 사람 id 있음 → [신고, 차단] · 내 글(isOwn 또는 보낸 사람 == 나, 대소문자 무시) → 없음 ·
     * 보낸 사람 없음(탈퇴 · 모양이 틀린 푸시) → 없음 · `local-` 자리값 → 없음. 메뉴가 비면 ··· 원을 그리지 않는다.
     */
    fun items(banner: MegaphoneBanner, me: String?): List<MegaphoneBannerAction> {
        if (banner.megaphoneID.startsWith(LOCAL_ID_PREFIX)) return emptyList()
        if (banner.isOwn) return emptyList()
        val sender = banner.senderID?.takeIf { it.isNotEmpty() }
        if (sender != null && me != null && sender.equals(me, ignoreCase = true)) return emptyList()
        return if (sender != null) listOf(MegaphoneBannerAction.report, MegaphoneBannerAction.block) else emptyList()
    }

    /** 신고 · 차단할 대상(보낸 사람을 모르거나 내 글이면 null). */
    fun target(banner: MegaphoneBanner, me: String?): MegaphoneBannerActionTarget? {
        if (MegaphoneBannerAction.report !in items(banner, me)) return null
        val sender = banner.senderID ?: return null
        return MegaphoneBannerActionTarget(banner.megaphoneID, sender, banner.senderName, banner.messageID, banner.body)
    }

    /**
     * 고르는 순간의 대상(§3-3 ① · 검토 §12-3): 지금 배너가 메뉴를 연 그 확성기면 그 최신 값(refresh 로 채워진 메시지 id)을, 아니면 메뉴를 열 때 쥔 값.
     */
    fun resolve(opened: MegaphoneBannerActionTarget, current: MegaphoneBanner?): MegaphoneBannerActionTarget {
        if (current == null || current.megaphoneID != opened.megaphoneID) return opened
        return opened.copy(messageID = current.messageID ?: opened.messageID, senderName = current.senderName.ifEmpty { opened.senderName })
    }
}
