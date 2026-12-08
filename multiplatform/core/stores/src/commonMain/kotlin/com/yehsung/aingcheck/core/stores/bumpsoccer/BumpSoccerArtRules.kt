// 원본: Sources/check/BumpSoccerArt.swift(Kind · aspect · isAcceptable · outcome) @ feat/bump-soccer-mac-1206 8da3fc60 · .claude/minigames-1206/soccer/ART-UPLOAD.md
//
// 박치기 축구 그림 받기 판정. 운영 Storage 공개 버킷 `game-art/bump_soccer/<이름>@3x.png`(폰). 앱을 켠 뒤 한 번 조건부 GET.
//   200 = 검사(16~4096px · 세로/가로 비가 시안 비에서 12% 안 · 8MB 이하) 통과 때만 바꿈 · 304 = 그대로 · 없는 개체(404 · 400+not_found) =
//   캐시 지우고 벡터 폴백 · 그 밖 = 그대로. 아잉 몸은 받지 않는다(미니게임 공통 옆모습을 앱이 다시 칠해 쓴다).
package com.yehsung.aingcheck.core.stores.bumpsoccer

import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import kotlin.math.abs

enum class BumpSoccerArtKind(val rawValue: String, val aspect: Double) {
    skyMorning("bg_prac_easy", 755.0 / 730.0),
    skyDusk("bg_prac_normal", 755.0 / 730.0),
    skyNight("bg_prac_hard", 755.0 / 730.0),
    ball("ball", 1.0),
    board("board", 117.0 / 420.0),
    goal("goal2", 240.0 / 102.0),
    kick("fx_kick2", 119.0 / 128.0),
    pong("fx_pong", 88.0 / 128.0),
    dizzy("fx_dizzy", 82.0 / 128.0),
    goalBurst("fx_goal2", 1.0);

    /** 폰이 받는 경로(버킷 안). */
    val remotePath: String get() = "bump_soccer/$rawValue@3x.png"

    companion object {
        fun sky(backdrop: BumpSoccerBackdrop): BumpSoccerArtKind = when (backdrop) {
            BumpSoccerBackdrop.morning -> skyMorning
            BumpSoccerBackdrop.dusk -> skyDusk
            BumpSoccerBackdrop.night -> skyNight
        }
    }
}

enum class BumpSoccerArtOutcome { replace, keep, revert }

object BumpSoccerArtRules {
    const val maxBytes: Int = 8 * 1024 * 1024
    const val minSide: Int = 16
    const val maxSide: Int = 4096
    const val aspectTolerance: Double = 0.12

    /** 받은 그림을 써도 되나 — 한 변 16~4096px · 세로/가로가 시안 비에서 12% 안. */
    fun isAcceptable(kind: BumpSoccerArtKind, width: Int, height: Int): Boolean {
        if (width < minSide || height < minSide || width > maxSide || height > maxSide) return false
        val ratio = height.toDouble() / width.toDouble()
        return abs(ratio / kind.aspect - 1) <= aspectTolerance
    }

    /** Storage 의 '없는 개체' 표식(맥 IsulArt.isStorageNotFound 그대로 — `{"statusCode":"404","error":"not_found",…}`). */
    fun isStorageNotFound(body: ByteArray): Boolean {
        val text = body.decodeToString()
        return text.contains("\"error\":\"not_found\"") || text.contains("\"statusCode\":\"404\"")
    }

    /** 응답 판단. [decoded] = 본문을 읽어 낸 그림 크기(못 읽었으면 null). */
    fun outcome(status: Int, body: ByteArray, decoded: Pair<Int, Int>?, kind: BumpSoccerArtKind): BumpSoccerArtOutcome = when (status) {
        200 -> if (body.size <= maxBytes && decoded != null && isAcceptable(kind, decoded.first, decoded.second)) BumpSoccerArtOutcome.replace
        else BumpSoccerArtOutcome.keep
        404 -> BumpSoccerArtOutcome.revert
        400 -> if (isStorageNotFound(body)) BumpSoccerArtOutcome.revert else BumpSoccerArtOutcome.keep
        else -> BumpSoccerArtOutcome.keep
    }
}
