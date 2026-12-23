// 원본: Sources/CheckCore/GamesYutTugArt.swift(Kind · aspectRange · isAcceptable · absorb) @ games/yut-tug-ui-ios 0ed434ee0 · 꼴은 BumpSoccerArtRules
//
// 아잉 윷놀이 · 줄다리기 새 판 그림(디자인 확정 #d_GyLV4nDDYMBE) 받기 판정. 운영 Storage 공개 버킷 `game-art/<게임>/<이름>.webp`. 앱을 켠 뒤 한 번 조건부 GET.
//   200 = 검사(16~4096px · 세로/가로 비가 허용 범위 · 8MB 이하) 통과 때만 바꿈 · 304 = 그대로 · 없는 개체(404 · 400+not_found) = 캐시 지우고 벡터 ·
//   그 밖 = 그대로. 대표가 다시 고를 그림이라 앱에 굽지 않는다(메모리 assets-users-iterate-must-not-be-baked-in).
package com.yehsung.aingcheck.core.stores.yuttug

/** 그림 종류 — `rawValue` = Storage 경로 `<게임>/<이름>`(아이폰 · 맥과 같은 이름). */
enum class YutTugArtKind(val rawValue: String, val aspectMin: Double, val aspectMax: Double) {
    yutBoard("yut/board", 0.7, 1.4),
    yutPieceMe("yut/piece_me", 0.7, 1.4),
    yutPieceBot("yut/piece_bot", 0.7, 1.4),
    /** 윷가락 돌기 시트 — 400×112 칸 16 개를 세로로(0 = 등 위 · 8 = 배 위). */
    yutStick("yut/stick_n", 3.5, 5.0),
    /** 빽도 가락 시트(배 한가운데 '빽'). */
    yutStickBack("yut/stick_x", 3.5, 5.0),
    tugMe("tug/tug_me", 0.7, 1.4),
    tugBot("tug/tug_bot", 0.7, 1.4),
    /** 밧줄 한 마디(가로로 이어 붙인다). */
    tugRope("tug/rope", 0.2, 0.8),
    tugRibbon("tug/ribbon", 0.7, 1.4),
    tugFloor("tug/floor", 0.2, 0.6),
    tugCheer("tug/cheer", 0.7, 1.4);

    /** 버킷 안 경로. */
    val remotePath: String get() = "$rawValue.webp"
    /** 캐시 파일 머리(`yut_board`). */
    val cacheStem: String get() = rawValue.replace('/', '_')

    companion object {
        const val stickFrames: Int = 16
    }
}

enum class YutTugArtOutcome { replace, keep, revert }

object YutTugArtRules {
    const val maxBytes: Int = 8 * 1024 * 1024
    const val minSide: Int = 16
    const val maxSide: Int = 4096

    /** 받은 그림을 써도 되나 — 한 변 16~4096px · 세로/가로가 종류의 허용 범위 안(시트 통째 · 엉뚱한 비율만 거른다). */
    fun isAcceptable(kind: YutTugArtKind, width: Int, height: Int): Boolean {
        if (width < minSide || height < minSide || width > maxSide || height > maxSide) return false
        val ratio = height.toDouble() / width.toDouble()
        return ratio in kind.aspectMin..kind.aspectMax
    }

    fun isStorageNotFound(body: ByteArray): Boolean {
        val text = body.decodeToString()
        return text.contains("\"error\":\"not_found\"") || text.contains("\"statusCode\":\"404\"")
    }

    fun outcome(status: Int, body: ByteArray, decoded: Pair<Int, Int>?, kind: YutTugArtKind): YutTugArtOutcome = when (status) {
        200 -> if (body.size <= maxBytes && decoded != null && isAcceptable(kind, decoded.first, decoded.second)) YutTugArtOutcome.replace
        else YutTugArtOutcome.keep
        404 -> YutTugArtOutcome.revert
        400 -> if (isStorageNotFound(body)) YutTugArtOutcome.revert else YutTugArtOutcome.keep
        else -> YutTugArtOutcome.keep
    }
}
