// 원본: 없음 — 〔판 14 · B44 · 대표 #d_xxaXcoQz8DFj "지금 하기"〕 쓰는 도중 인터넷이 끊겼다 돌아오면 **바로** 다시 연결하고(실시간 · 지금 탭 새로 받기 —
// 예전엔 실시간 최대 30초 · 지금 탭 최대 60초를 기다렸다), 끊긴 동안 모든 화면 위에 '연결 끊김' 한 줄을 보인다. 세 기기 글자 한 벌(안드로이드가 먼저 —
// 인계 android-v14-b44-done.md). 망을 지켜보는 일은 플랫폼 어댑터(Android: ConnectivityManager 기본 망 콜백)가 하고, 판단은 여기서 해서 JVM 시험으로 잰다.
package com.yehsung.aingcheck.feature.phone.connectivity

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** 세 기기 같은 글자(정본). 바꾸면 맥 · 아이폰 인계에도 같은 글자를 적는다. */
object ConnectivityText {
    /** 모든 화면 위 한 줄. */
    const val offline: String = "인터넷 연결이 끊겼어요"
}

object ConnectivityRules {
    /**
     * 끊긴 뒤 한 줄을 띄우기까지 기다림(초). 와이파이 → 모바일 데이터로 갈아탈 때처럼 잠깐 끊겼다 바로 붙는 경우에 한 줄이 깜박이지 않게.
     * 돌아오면 기다림 없이 곧바로 내린다.
     */
    const val OFFLINE_GRACE_SECONDS: Double = 2.0
}

/**
 * 망 상태 한 칸. 어댑터가 [networkDidChange] 로 알린다(같은 값이 거듭 와도 된다). 처음 보고 전에는 모른다(null) — 모르면 한 줄을 띄우지 않는다.
 * 끊김(false) → 이어짐(true)으로 **바뀐 순간에만** [onReturn] 을 부른다(처음 보고가 true 인 것은 '돌아옴'이 아니다 — 앱이 막 켜졌다).
 *
 * 실행 규약: 한 디스패처(앱 = 메인)에서 부른다. 어댑터는 시스템 콜백 스레드에서 받은 값을 메인으로 옮겨 넘긴다.
 */
class PhoneConnectivity(
    private val scope: CoroutineScope,
    /** 한 줄 기다림의 잠(시험은 문으로 바꾼다). */
    var graceSleep: suspend (Double) -> Unit = { seconds -> delay((seconds * 1000.0).toLong()) },
) {
    /** 마지막으로 들은 망 상태(null = 아직 모름). */
    var isOnline: Boolean? = null
        private set

    /** 모든 화면 위 '연결 끊김' 한 줄을 보일지(셸이 그린다). 끊긴 지 [ConnectivityRules.OFFLINE_GRACE_SECONDS] 가 지나야 참. */
    var showsOfflineLine: Boolean by mutableStateOf(false)
        private set

    /** 끊겼다가 돌아온 순간(앱 모델이 실시간 · 지금 탭을 바로 다시 붙인다). */
    var onReturn: (() -> Unit)? = null

    /** 돌아온 순간 함께 할 일([onReturn] 은 앱 모델 한 자리다). */
    private val returnListeners = mutableListOf<() -> Unit>()

    fun addReturnListener(listener: () -> Unit) {
        returnListeners += listener
    }

    private var graceJob: Job? = null

    fun networkDidChange(online: Boolean) {
        val was = isOnline
        if (was == online) return
        isOnline = online
        if (online) {
            graceJob?.cancel()
            graceJob = null
            showsOfflineLine = false
            if (was == false) {
                onReturn?.invoke()
                returnListeners.forEach { it() }
            }
        } else {
            graceJob?.cancel()
            graceJob = scope.launch {
                graceSleep(ConnectivityRules.OFFLINE_GRACE_SECONDS)
                if (isOnline == false) showsOfflineLine = true
            }
        }
    }
}
