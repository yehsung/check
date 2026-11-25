// 계약: server-contract.md §3-1 · checkcore-group-layer.md §4-1 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.AppBootstrapRequest

/** `app_bootstrap` 경로(경로 상수는 이 파일에 둔다 — 서비스 본문 파일에 판 10 경로를 늘리지 않는다). */
const val appBootstrapPath: String = "/rest/v1/rpc/app_bootstrap"

/** `client_release` 경로(anon · 문지기 허용 경로 — 계약 §7-3 A). */
const val clientReleasePath: String = "/rest/v1/rpc/client_release"

/**
 * `app_bootstrap(p_platform, p_build, p_version)` — **얇은 함수**(checkcore-group-layer.md §0 #2): null = 이 서버에 함수가 없다(404 · PGRST202 —
 * Phase A 전 서버). 그 밖 오류는 던진다(문지기 거절은 [SupabaseWorkServiceError.UpdateRequired], 일시 실패는 그대로). 디코드는 칸마다 lossy 다.
 */
suspend fun SupabaseWorkService.fetchAppBootstrap(accessToken: String, request: AppBootstrapRequest): AppBootstrap? {
    val data = try {
        send(appBootstrapPath, "POST", emptyList(), encode(AppBootstrapRequest.serializer(), request), accessToken, null)
    } catch (error: SupabaseWorkServiceError) {
        if (ServiceErrorClassifier.isMissingFunction(error)) return null
        throw error
    }
    return decode(AppBootstrap.serializer(), data)
}

/** 합본(§4-1 `loadBootstrap`): 함수가 없는 서버면 [AppBootstrap.legacyFallback](모드 legacy · 문 전부 꺼짐). 그 밖은 [fetchAppBootstrap] 과 같다. */
suspend fun SupabaseWorkService.loadBootstrap(accessToken: String, request: AppBootstrapRequest): AppBootstrap =
    fetchAppBootstrap(accessToken, request) ?: AppBootstrap.legacyFallback
