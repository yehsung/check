// 원본: Sources/check/TankArt.swift(Kind · aspectRange · outcome) @ feat/tank-1206 c486406c · .claude/minigames-1206/tank/ART-UPLOAD.md
//
// 아잉 탱크 그림 받기 판정(박치기 축구 BumpSoccerArtRules 와 같은 길). 운영 Storage 공개 버킷 `game-art/tank/<이름>@3x.png`(폰). 앱을 켠 뒤 한 번 조건부 GET.
//   200 = 검사(16~4096px · 세로/가로 비가 이름별 허용 범위 안 · 8MB 이하) 통과 때만 바꿈 · 304 = 그대로 · 없는 개체(404 · 400+not_found) =
//   캐시 지우고 벡터 폴백 · 그 밖 = 그대로. 이름 표에 없는 파일은 받지도 쓰지도 않는다(없는 이름 = 그 자리만 벡터).
package com.yehsung.aingcheck.core.stores.tank

/** 그림 이름(설계서 v0.2 §3 표 그대로 33장 — 맥 TankArt.Kind 와 같은 순서 · 같은 이름). */
enum class TankArtKind(val rawValue: String, val minAspect: Double, val maxAspect: Double) {
    hullMe("hull_me", 0.4, 2.5),
    hullEnemy("hull_en", 0.4, 2.5),
    turretMe("turret_me", 0.4, 2.5),
    turretEnemy("turret_en", 0.4, 2.5),
    turretTriple("turret_triple", 0.4, 2.5),
    hullBoss("hull_boss", 0.4, 2.5),
    turretBoss("turret_boss", 0.4, 2.5),
    riderMe("rider_me", 0.4, 2.5),
    riderEnemy("rider_en", 0.4, 2.5),
    riderEnemySleep("rider_en_sleep", 0.4, 2.5),
    riderEnemyAngry("rider_en_angry", 0.4, 2.5),
    riderEnemyHappy("rider_en_happy", 0.4, 2.5),
    riderBoss("rider_boss", 0.4, 2.5),
    riderMeHurt("rider_me_hurt", 0.4, 2.5),
    shield("shield", 0.4, 2.5),
    propSticky("prop_sticky", 0.4, 2.5),
    propBlocks("prop_blocks", 0.4, 2.5),
    blockSolid("block_solid", 0.8, 1.25),
    barSolidEnd("bar_solid_end", 0.4, 2.5),
    barSolidMid("bar_solid_mid", 0.8, 1.25),
    blockBreak("block_break", 0.8, 1.25),
    blockBreakCrack("block_break_crack", 0.8, 1.25),
    shardA("shard_a", 0.4, 2.5),
    shardB("shard_b", 0.4, 2.5),
    stickyFloor("sticky_floor", 0.8, 1.25),
    shellMe("shell_me", 0.8, 1.25),
    shellEnemy("shell_en", 0.8, 1.25),
    mine0("mine_0", 0.8, 1.25),
    mine1("mine_1", 0.8, 1.25),
    mine2("mine_2", 0.8, 1.25),
    fxHit("fx_hit", 0.8, 1.25),
    fxBoom("fx_boom", 0.8, 1.25),
    floor("floor", 0.7, 1.0);

    /** 파일 이름(폰 = @3x). 캐시 · 시험 주입 폴더도 같은 이름이다. */
    val fileName: String get() = "$rawValue@3x.png"

    /** 폰이 받는 경로(버킷 `game-art` 안). */
    val remotePath: String get() = "tank/$fileName"

    companion object {
        fun of(raw: String): TankArtKind? = entries.firstOrNull { it.rawValue == raw }
    }
}

enum class TankArtOutcome { replace, keep, revert }

object TankArtRules {
    const val maxBytes: Int = 8 * 1024 * 1024
    const val minSide: Int = 16
    const val maxSide: Int = 4096

    /** 받은 그림을 써도 되나 — 한 변 16~4096px · 세로/가로가 이름별 허용 범위 안(ART-UPLOAD.md 표). */
    fun isAcceptable(kind: TankArtKind, width: Int, height: Int): Boolean {
        if (width < minSide || height < minSide || width > maxSide || height > maxSide) return false
        val ratio = height.toDouble() / width.toDouble()
        return ratio >= kind.minAspect && ratio <= kind.maxAspect
    }

    /** Storage 의 '없는 개체' 표식(`{"statusCode":"404","error":"not_found",…}`). */
    fun isStorageNotFound(body: ByteArray): Boolean {
        val text = body.decodeToString()
        return text.contains("\"error\":\"not_found\"") || text.contains("\"statusCode\":\"404\"")
    }

    /** 응답 판단. [decoded] = 본문을 읽어 낸 그림 크기(못 읽었으면 null). */
    fun outcome(status: Int, body: ByteArray, decoded: Pair<Int, Int>?, kind: TankArtKind): TankArtOutcome = when (status) {
        200 -> if (body.size <= maxBytes && decoded != null && isAcceptable(kind, decoded.first, decoded.second)) TankArtOutcome.replace
        else TankArtOutcome.keep
        404 -> TankArtOutcome.revert
        400 -> if (isStorageNotFound(body)) TankArtOutcome.revert else TankArtOutcome.keep
        else -> TankArtOutcome.keep
    }
}
