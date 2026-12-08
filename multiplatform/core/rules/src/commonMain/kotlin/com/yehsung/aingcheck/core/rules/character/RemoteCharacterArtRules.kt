// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 원격 그림 캐릭터 초상의 받기 판정(세 기기 같은 규칙 — android-v14-a13-done.md 가 정본).
// 계약: A13-snowman-winter-event-contract.md '그림' 절 — 200 이면 캐시를 바꾸고, 304 면 그대로, 404 · 실패면 캐시를 유지한다. 캐시가 없으면 아잉 기본 초상.
package com.yehsung.aingcheck.core.rules.character

/** 받기 한 번의 결론. 아잉 큐브 그림(`RummyArtOutcome`)과 달리 404 에도 캐시를 **지우지 않는다**(계약 — 받아 둔 눈사람이 아잉으로 돌아가지 않게). */
enum class RemoteCharacterArtOutcome { keep, replace }

object RemoteCharacterArtRules {
    /** 받는 그림 상한(바이트) — 512px 투명 PNG 는 수백 KB 다. 넘으면 받지 않는다(캐시 그대로). */
    const val maxBytes: Int = 4 * 1024 * 1024

    /** 앱 초상 최소 변(px — 계약 '앱 초상 192px 이상'). */
    const val minSide: Int = 192

    /** 받은 그림을 써도 되나 — 정사각 · [minSide] 이상(계약 '정사각 · 투명 PNG. 512px 권장, 앱 초상 192px 이상'). */
    fun isAcceptable(width: Int, height: Int): Boolean = width >= minSide && width == height

    /** 응답 판단. [decoded] = 본문을 읽어 낸 그림 크기(못 읽었으면 null). 200 이고 쓸 만할 때만 바꾸고, 그 밖(304 · 404 · 5xx · 깨진 그림)은 그대로. */
    fun outcome(status: Int, byteCount: Int, decoded: Pair<Int, Int>?): RemoteCharacterArtOutcome =
        if (status == 200 && byteCount in 1..maxBytes && decoded != null && isAcceptable(decoded.first, decoded.second)) RemoteCharacterArtOutcome.replace
        else RemoteCharacterArtOutcome.keep
}
