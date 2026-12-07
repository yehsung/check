// 푸시 서비스 → 앱 로직(W2-f) 사이의 자리. 서비스는 판정 결과와 새 토큰을 여기 두고, 폰 로직이 듣는다.
// 버퍼가 차면 오래된 사건부터 버린다(재조회 신호라 하나만 남아도 된다). 토큰은 마지막 값만 의미가 있다.
package com.yehsung.aingcheck.android.push

import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow

class PushInbox {
    private val decisions = MutableSharedFlow<PushDecision>(extraBufferCapacity = 16, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    private val token = MutableStateFlow<String?>(null)

    /** 받은 data 메시지의 판정(게시·숨김·버림). */
    val events: SharedFlow<PushDecision> = decisions.asSharedFlow()

    /**
     * 〔판 14 · B10〕 판정을 받아 갈 곳(PushBridge)이 붙어 있는가. 없으면(폰 앱 모델을 세우지 않은 시험 프로세스 등) 서비스가 미룬 앞쪽 새 글을
     * 앱 안 배너로 옮길 길이 없으니 바로 게시한다 — 알림을 잃지 않게.
     */
    val hasListener: Boolean get() = decisions.subscriptionCount.value > 0

    /** onNewToken 으로 받은 마지막 FCM 토큰(로그인 뒤 등록은 W2-f). */
    val latestToken: StateFlow<String?> = token.asStateFlow()

    fun publish(decision: PushDecision) {
        decisions.tryEmit(decision)
    }

    fun newToken(value: String) {
        token.value = value
    }
}
