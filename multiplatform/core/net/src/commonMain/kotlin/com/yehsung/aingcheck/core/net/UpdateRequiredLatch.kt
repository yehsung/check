// 계약: server-contract.md §7-3 A · checkcore-group-layer.md §2-2 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SwiftDate
import kotlin.concurrent.Volatile

/**
 * 서버 문지기 거절 걸쇠(Swift `UpdateRequiredLatch` — 서비스가 하나 쥔다). **어느 요청이든** 426 또는 `AING_UPDATE_REQUIRED` 를 받으면
 * [SupabaseWorkService.rawRequest] 가 세운다. 스토어마다 오류를 삼키는 자리가 많아서 호출마다 잡아서는 막기 화면을 켤 수 없다 —
 * 그래서 걸쇠를 세우고, 세션이 이것을 읽어 막는다(`UpdateGate.decide` ①).
 *
 * 비우는 때(§2-2): 걸쇠가 선 뒤 허용 경로가 아닌 `app_bootstrap` 이 2xx 로 오면(서버가 더는 거절하지 않음 — 되돌리기 · min_build 내림) 세션이
 * [clear] 한다. 메모리 값이라 앱을 다시 켜면 저절로 비어 있다.
 */
class UpdateRequiredLatch {
    /** 걸쇠가 선 순간의 서버 문구(없으면 null)와 시각(서비스 시계). */
    data class Snapshot(val message: String?, val at: SwiftDate)

    @Volatile
    private var current: Snapshot? = null

    /** 지금 걸쇠(null = 서 있지 않다). */
    val snapshot: Snapshot? get() = current

    val isTripped: Boolean get() = current != null

    fun trip(message: String?, at: SwiftDate) {
        current = Snapshot(message, at)
    }

    fun clear() {
        current = null
    }
}
