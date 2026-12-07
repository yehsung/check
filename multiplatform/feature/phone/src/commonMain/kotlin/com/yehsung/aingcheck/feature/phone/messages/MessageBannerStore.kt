// 원본: 없음 — 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 두 폰 가운데 안드로이드가 먼저 만든다(아이폰 1.0.25 가 같은 규칙 · 글자로 옮긴다 —
// 인계 .claude/feature-survey-1206/android/android-v14-b10-done.md).
// 앱이 앞일 때 받은 1:1 · 그룹 대화방 새 글을 시스템 알림 대신 위에서 내려오는 앱 안 배너로(확성기 배너와 같은 자리 · 모양). 누르면 그 대화로.
//
// 규칙
// - 지금 보고 있는 그 대화의 글은 띄우지 않는다(조정자가 먼저 숨긴다 · 기다리던 배너도 띄우기 직전 다시 본다).
// - 화면이 바쁘면(시트 · 대화상자 · 대결 판 · 미니게임 판 · 루미 판 — 확성기 배너를 미루는 바탕과 같은 판정) 받지 않는다 → 시스템 알림 그대로.
// - 확성기 배너와 겹치면 차례로: 확성기가 떠 있으면 기다리고(가장 새 글 하나만), 이 배너가 떠 있으면 확성기가 기다린다.
// - 다른 대화의 새 글이 오면 지금 배너를 그 글로 갈아 끼운다(시스템 알림처럼 가장 새 것). 안 읽은 수는 배지가 맡는다.
// - 5초 뒤 저절로 올라간다. 누르고 있는 동안은 멈추고 놓으면 다시 5초. 화면 읽기(TalkBack)가 켜져 있으면 저절로 닫지 않는다(확성기 배너와 같다).
// - 기다리던 글이 60초를 넘겼으면 버린다(묵은 알림을 늦게 띄우지 않는다).
package com.yehsung.aingcheck.feature.phone.messages

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.rules.text.ChatMarkdown
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.feature.phone.push.PhonePushContent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 배너 한 장 — 알림이 될 뻔한 제목 · 본문 그대로(1:1 = 보낸 사람 · 글, 그룹 = 그룹 이름 · '이름: 글'). */
data class MessageBanner(
    val content: PhonePushContent,
    val title: String,
    val body: String,
    val receivedAt: SwiftDate,
) {
    val peerID: String? get() = (content as? PhonePushContent.Message)?.peerID
    val teamID: String? get() = (content as? PhonePushContent.TeamChat)?.teamID
}

object MessageBannerRules {
    /** 떠 있는 시간(초) — 시스템 머리 알림과 비슷하게 짧다(확성기 배너의 1분은 글을 읽히려는 것이라 다르다). */
    const val displaySeconds = 5.0

    /** 확성기 뒤에서 기다린 글을 띄울 수 있는 한도(초). */
    const val freshnessSeconds = 60.0

    fun isFresh(receivedAt: SwiftDate, now: SwiftDate): Boolean = now.timeIntervalSince(receivedAt) <= freshnessSeconds
}

/** 배너 글자. */
object MessageBannerText {
    const val close = "닫기"

    /** TalkBack 이 카드를 두 번 탭할 때 읽는 동작 이름. */
    const val openAction = "대화 열기"

    /** 카드 본문 — 서식 기호 · 이모티콘 토큰을 벗긴 글(확성기 배너 · 맥과 같은 ChatMarkdown.plainPreview). */
    fun shownBody(body: String): String = ChatMarkdown.plainPreview(body)

    /** 화면 읽기 라벨 — 화면과 같은 글. */
    fun accessibilityLabel(title: String, body: String): String = "$title, ${shownBody(body)}"
}

class MessageBannerStore(
    private val scope: CoroutineScope,
    private val clock: () -> SwiftDate,
) {
    /** 지금 떠 있는 배너(셸이 그린다). */
    var current: MessageBanner? by mutableStateOf(null)
        private set

    /** 확성기 배너가 떠 있어 기다리는 가장 새 글 하나. */
    var pending: MessageBanner? by mutableStateOf(null)
        private set

    var isTimerPaused: Boolean by mutableStateOf(false)
        private set

    /** 화면이 바쁜가(시트 · 대화상자 · 대결 판 · 미니게임 판 · 루미 판). 바쁘면 받지 않고 시스템 알림으로 둔다. */
    var isScreenBusy: () -> Boolean = { false }

    /** 확성기 배너가 떠 있는가 — 떠 있으면 차례를 기다린다. */
    var isBlocked: () -> Boolean = { false }

    /** 그 대화를 지금 보고 있는가 — 기다린 글을 띄우기 직전에 다시 본다. */
    var isViewing: (MessageBanner) -> Boolean = { false }

    /** 화면 읽기가 켜져 있는가 — 켜져 있으면 저절로 닫지 않는다. */
    var holdsAutoDismiss: () -> Boolean = { false }

    /** 배너를 눌렀다 — 그 대화를 연다(앱 모델의 딥링크 대상 해석 한 문). */
    var onOpen: ((PhonePushContent) -> Unit)? = null

    /** 떠 있던 배너가 사라졌다 — 기다리던 확성기 배너가 이어 뜬다. */
    var onCleared: (() -> Unit)? = null

    private var timer: Job? = null
    private var token = 0

    /** 지금 받을 수 있는가(아니면 시스템 알림으로 둔다). */
    fun accepts(): Boolean = !isScreenBusy()

    /** 새 글. 확성기 배너가 떠 있으면 기다리고(가장 새 것 하나), 아니면 바로 띄운다(떠 있던 배너는 새 글로 갈아 끼운다). */
    fun present(banner: MessageBanner) {
        if (isBlocked() || isScreenBusy()) {
            pending = banner
            return
        }
        show(banner)
    }

    /** 확성기 배너가 닫혔거나 화면 바쁨이 바뀌었다 — 바빠졌으면 떠 있던 배너를 내리고, 풀렸으면 기다리던 글을 띄운다. */
    fun sync() {
        if (current != null && isScreenBusy()) dismissCurrent()
        val waiting = pending ?: return
        if (current != null || isBlocked() || isScreenBusy()) return
        pending = null
        if (!MessageBannerRules.isFresh(waiting.receivedAt, clock()) || isViewing(waiting)) return
        show(waiting)
    }

    /** [닫기] · 위로 쓸기 · 5초. */
    fun dismissCurrent() {
        if (current == null) return
        token += 1
        timer?.cancel()
        timer = null
        current = null
        if (isTimerPaused) isTimerPaused = false
        onCleared?.invoke()
    }

    /** 카드를 눌렀다 — 닫고 그 대화를 연다. */
    fun open() {
        val shown = current ?: return
        dismissCurrent()
        onOpen?.invoke(shown.content)
    }

    /** 누르고 있는 동안 멈춘다. */
    fun pauseTimer() {
        if (current == null) return
        isTimerPaused = true
        token += 1
        timer?.cancel()
        timer = null
    }

    /** 놓았다 — 다시 5초. */
    fun resumeTimer() {
        if (current == null) return
        isTimerPaused = false
        restartTimer()
    }

    /** 화면 읽기가 켜지거나 꺼졌다. */
    fun autoDismissHoldChanged() {
        if (current != null && !isTimerPaused) restartTimer()
    }

    /** 로그아웃 · 계정 바뀜. */
    fun reset() {
        token += 1
        timer?.cancel()
        timer = null
        current = null
        pending = null
        isTimerPaused = false
    }

    private fun show(banner: MessageBanner) {
        if (pending != null) pending = null
        current = banner
        if (isTimerPaused) isTimerPaused = false
        restartTimer()
    }

    private fun restartTimer() {
        token += 1
        timer?.cancel()
        timer = null
        if (holdsAutoDismiss()) return
        val mine = token
        timer = scope.launch {
            delay((MessageBannerRules.displaySeconds * 1000).toLong())
            if (mine == token) dismissCurrent()
        }
    }
}
