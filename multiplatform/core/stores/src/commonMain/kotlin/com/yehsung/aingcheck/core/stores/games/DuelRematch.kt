// 원본: Sources/CheckCore/DuelRematch.swift @ c90421bb0(아이폰 · 맥과 같은 규칙)
package com.yehsung.aingcheck.core.stores.games

import kotlinx.coroutines.CoroutineScope
import kotlin.math.ceil
import kotlin.time.TimeSource

// 〔판 22 · 대표 #d_TmoiTK7DxlUL "폰과 맥에 모두 넣기"〕 1:1 판이 끝난 자리의 [다시 신청] — 게임마다 따로 만들지 않고 규칙 하나를 함께 쓴다.
//
//  · 같은 상대에게 **그 판의 판돈**으로 신청한다(내가 마지막에 고른 판돈이 아니다). 상대가 받아야 판이 시작된다.
//  · 누르는 순간 같은 상대의 같은 판돈 신청이 와 있으면 새로 보내지 않고 **그 신청을 받는다** — 서버의 '이미 신청함'은 내가 보낸 것만 봐서,
//    둘이 함께 누르면 신청이 두 장 생긴다. 판돈이 다르면 보내지 않고 받은 신청을 보여 준다(루비가 다르게 오간다).
//  · 결과가 뜬 뒤 1초는 안 눌린다 — 줄다리기 · 길건너 · 테트리스는 끝나는 순간에도 손가락이 그 자리를 두드리고 있다.
//  · 안 보임: AI · 연습 · 다른 기기에서 둔 판 · 꺼진 게임(화면의 `LocalGamesNewRoundsOff`) · 차단한 상대 · 상대를 모름 · 판돈 대결이 잠긴 빌드.

/** 끝난 판에서 다시 신청할 상대와 판돈. */
data class DuelRematchOffer(val opponentID: String, val opponentName: String, val stake: Long)

/** 결과를 보는 동안 와 있는 받은 신청 한 장. [remaining] = 남은 초(모르면 null). */
data class DuelRematchInvite(val id: String, val peerID: String, val peerName: String, val stake: Long, val remaining: Double? = null)

sealed interface DuelRematchStep {
    /** 새 신청을 보낸다. */
    data object Send : DuelRematchStep

    /** 와 있는 같은 신청을 받는다. */
    data class Accept(val inviteID: String) : DuelRematchStep

    /** 판돈이 다른 신청이 와 있다 — 보내지 않는다(화면에 그 신청이 서 있다). */
    data class ShowInvite(val inviteID: String) : DuelRematchStep
}

object DuelRematchRules {
    const val LOCK_SECONDS: Double = 1.0

    fun step(offer: DuelRematchOffer, invites: List<DuelRematchInvite>): DuelRematchStep {
        val mine = invites.filter { same(it.peerID, offer.opponentID) }
        mine.firstOrNull { it.stake == offer.stake }?.let { return DuelRematchStep.Accept(it.id) }
        mine.firstOrNull()?.let { return DuelRematchStep.ShowInvite(it.id) }
        return DuelRematchStep.Send
    }

    /** 단추 글 — 판돈이 있을 때만 '같은 판돈으로'. */
    fun title(stake: Long): String = if (stake > 0) "같은 판돈으로 다시 신청" else "다시 신청"

    /** 결과 화면에 세울 한 장 — 방금 둔 상대의 것이 먼저, 없으면 가장 앞. */
    fun shownInvite(invites: List<DuelRematchInvite>, opponentID: String?): DuelRematchInvite? =
        invites.firstOrNull { opponentID != null && same(it.peerID, opponentID) } ?: invites.firstOrNull()

    /** "구름빵님이 다시 하자고 해요 · 판돈 3 · 48초". */
    fun inviteLine(invite: DuelRematchInvite, opponentID: String?): String {
        val name = invite.peerName.ifEmpty { "상대" }
        val again = opponentID != null && same(invite.peerID, opponentID)
        return listOfNotNull(
            if (again) "${name}님이 다시 하자고 해요" else "${name}님이 신청했어요",
            if (invite.stake > 0) "판돈 ${invite.stake}" else null,
            invite.remaining?.let { "${maxOf(0, ceil(it).toInt())}초" },
        ).joinToString(" · ")
    }

    fun same(a: String, b: String): Boolean = a.equals(b, ignoreCase = true)
}

/**
 * 결과가 뜬 뒤 1초 잠금 + 다른 기기에서 둔 판 기억(탱크 · 축구에 있던 `acceptsResultButton` 과 같은 방식 · 스토어마다 하나).
 * 타이머를 갖지 않는다 — 흐림을 푸는 일은 화면이 [millisLeft] 만큼 기다려 한다(로그아웃 · 창 닫기 뒤 도는 작업이 없다).
 */
class DuelResultLock {
    private val monotonic = TimeSource.Monotonic.markNow()
    var uptime: () -> Double = { monotonic.elapsedNow().inWholeNanoseconds / 1e9 }
    private var finishedID: String? = null
    private var shownAt: Double? = null
    private var elsewhereID: String? = null

    /**
     * 판이 바뀔 때마다(스토어 `match` 의 setter). 같은 끝난 판을 다시 받아도 잠금을 다시 걸지 않는다.
     * [elsewhere] = 지금 다른 기기가 두고 있다. 깃발이 판보다 먼저 서는 스토어가 있어(길건너 · 테트리스) 판이 설 때에도 적는다.
     * 이 기기가 이어받아 두면 지운다. 끝난 판에서는 깃발이 이미 내려가 있으므로 건드리지 않는다.
     */
    fun note(matchID: String?, isFinished: Boolean, elsewhere: Boolean = false) {
        if (matchID != null && !isFinished) {
            if (elsewhere) elsewhereID = matchID else if (elsewhereID == matchID) elsewhereID = null
        }
        if (matchID == null || !isFinished) {
            finishedID = null
            shownAt = null
            return
        }
        if (finishedID == matchID) return
        finishedID = matchID
        shownAt = uptime()
    }

    /** 이 판은 같은 계정의 다른 기기가 두고 있다(끝난 뒤에는 스토어 깃발이 내려가므로 여기서 기억한다). */
    fun notePlayedElsewhere(matchID: String) {
        elsewhereID = matchID
    }
    fun wasPlayedElsewhere(matchID: String): Boolean = elsewhereID == matchID

    /** 풀릴 때까지 남은 밀리초. 0 = 지금 눌러도 된다. 끝난 판이 없으면 잠겨 있다. */
    val millisLeft: Long
        get() {
            val shown = shownAt ?: return (DuelRematchRules.LOCK_SECONDS * 1000).toLong()
            return ceil((DuelRematchRules.LOCK_SECONDS - (uptime() - shown)) * 1000).toLong().coerceAtLeast(0)
        }
}

/** [다시 신청]을 세우는 1:1 스토어(게임마다의 재료는 `DuelRematchStores.kt`). */
interface DuelRematching {
    /** 스토어의 작업 자리(화면이 사라져도 신청이 끝까지 간다). */
    val scope: CoroutineScope

    /** 지금 결과를 보고 있는 판(잠금을 새로 셀 열쇠). */
    val finishedMatchID: String?

    /** null = 단추를 두지 않는다. */
    val rematchOffer: DuelRematchOffer?
    val rematchInvites: List<DuelRematchInvite>

    /** 다른 요청이 도는 중이거나 보낸 신청이 있다(흐림). */
    val isRematchBusy: Boolean

    /** 다른 요청이 도는 중(받은 신청 [수락] · [거절] — 보낸 신청이 있어도 답은 할 수 있다). */
    val isRematchBusyAnswering: Boolean

    /** 1초 잠금이 풀릴 때까지 남은 밀리초(0 = 지금 눌러도 된다). */
    val rematchLockMillis: Long

    /** 거절 · 실패 한 줄(스토어 안내 그대로). */
    val rematchNotice: String?

    /** 끝난 판을 접고 같은 상대에게 그 판돈으로 신청한다. */
    suspend fun sendRematch(offer: DuelRematchOffer)
    suspend fun answerRematch(inviteID: String, accept: Boolean)
}

/** [다시 신청]을 눌렀다. 돌려준 값 = 한 일(null = 받지 않은 누름). */
suspend fun DuelRematching.requestRematch(): DuelRematchStep? {
    val offer = rematchOffer ?: return null
    if (rematchLockMillis > 0 || isRematchBusy) return null
    val step = DuelRematchRules.step(offer, rematchInvites)
    when (step) {
        DuelRematchStep.Send -> sendRematch(offer)
        is DuelRematchStep.Accept -> answerRematch(step.inviteID, accept = true)
        is DuelRematchStep.ShowInvite -> Unit
    }
    return step
}
