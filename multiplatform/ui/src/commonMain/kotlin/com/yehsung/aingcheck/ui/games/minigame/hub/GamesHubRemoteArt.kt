// 원본: 없음 — 〔판 14 · B9〕 게임 칸 그림을 서버에서 받기(GAMES-HUB §6-4 C · 인계 behavior-1208 B9 · 대표 #d_4ipI2nzxoLHP).
// 받기 꼴은 아잉 탱크 TankArt · 큐브 GamesRummyArt 그대로(캐시 → 조건부 요청 → 검사 → 캐시 덮기).
//
// 칸 그림 차례: 1) 받은 그림(운영 Storage 공개 버킷 `game-art/hub/<artKey>.webp` · 캐시 `<앱 캐시>/check.game-art/hub`)
//   2) 없으면 앱 안 그림(`files/art/hub-<artKey>.webp`) 3) 그것도 없으면 칸 `backdrop` 단색.
// 게임 탭을 처음 열 때 실행에 한 번 조건부 요청(If-None-Match · If-Modified-Since). 받은 그림은 앱 안 그림 위로 150ms 겹쳐 바뀐다.
// 검사: 정사각(±2%) · 한 변 256~2048px · 2MB 이하 — 어긋나면 버리고 이전 그림. 400 · 404(서버에 없음) = 캐시를 지우고 앱 안 그림으로.
// 서버에 그림을 올리는 일은 운영 쓰기라 이 코드 밖이다(올리기 전에는 늘 400/404 → 앱 안 그림 · 지금 화면 그대로).
// ui 는 HTTP 를 만들지 않는다 — 받기 · 디스크는 [GamesHubArtSource] 로 조립이 넣는다. 넣지 않으면(시험 · 스냅숏 · Windows) 앱 안 그림만.
package com.yehsung.aingcheck.ui.games.minigame.hub

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.ImageBitmap
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.compose.resources.ExperimentalResourceApi
import org.jetbrains.compose.resources.decodeToImageBitmap
import kotlin.math.abs

/** 조건부 요청 재료(ETag · Last-Modified). */
data class GamesHubArtValidators(val etag: String?, val lastModified: String?)

/** 받기 답. */
class GamesHubArtResponse(val status: Int, val bytes: ByteArray, val etag: String?, val lastModified: String?)

/** 받기 · 디스크 문(Android 조립 AndroidHubArtSource). 실패는 null 이고 던지지 않는다(취소만 다시 던진다). */
interface GamesHubArtSource {
    suspend fun readCached(artKey: String): ByteArray?

    suspend fun readValidators(artKey: String): GamesHubArtValidators?

    suspend fun fetch(artKey: String, validators: GamesHubArtValidators?): GamesHubArtResponse?

    suspend fun writeCache(artKey: String, bytes: ByteArray, validators: GamesHubArtValidators)

    suspend fun clearCache(artKey: String)
}

/** 받은 답을 어떻게 하나. */
enum class GamesHubArtOutcome { keep, revert, replace }

/** 칸 그림 받기 판정(GAMES-HUB §6-4 C). 아이폰도 같은 표. */
object GamesHubArtRules {
    /** 받는 그림 상한(바이트). */
    const val maxBytes: Int = 2 * 1024 * 1024
    const val minSide: Int = 256
    const val maxSide: Int = 2048

    /** 정사각 허용(비율 ±2%). */
    const val squareTolerance: Double = 0.02

    /** Storage 자리(공개 버킷 `game-art` 뒤). */
    fun objectPath(artKey: String): String = "hub/$artKey.webp"

    fun isAcceptable(width: Int, height: Int): Boolean {
        if (width !in minSide..maxSide || height !in minSide..maxSide) return false
        return abs(width.toDouble() / height.toDouble() - 1.0) <= squareTolerance
    }

    /** [decoded] = 본문을 읽어 낸 그림 크기(못 읽었으면 null). 400 은 Storage 가 없는 물건에 주는 답(404 와 같게 본다). */
    fun outcome(status: Int, byteCount: Int, decoded: Pair<Int, Int>?): GamesHubArtOutcome = when (status) {
        200 -> if (byteCount <= maxBytes && decoded != null && isAcceptable(decoded.first, decoded.second)) GamesHubArtOutcome.replace else GamesHubArtOutcome.keep
        400, 404 -> GamesHubArtOutcome.revert
        else -> GamesHubArtOutcome.keep
    }

    /** 받을 그림 이름(목록 차례 · 겹치면 한 번 · 내린 게임 뺌). */
    fun artKeys(): List<String> =
        GamesHubCatalog.entries.filterNot { GamesTakedown.hidesEntry(it.blockKey, it.group == GamesHubGroup.solo) }.map { it.artKey }.distinct()
}

/** 게임 고르기 아래 어디서든 받은 칸 그림을 읽는 자리. 없으면(시험 · 스냅숏) 앱 안 그림만. */
val LocalGamesHubArt = staticCompositionLocalOf<GamesHubArt?> { null }

/** 칸 그림 저장소(앱에 하나 — 조립이 만들어 화면에 넘긴다). 값은 Compose 상태라 받기가 끝나면 칸 그림이 저절로 바뀐다. */
@Stable
class GamesHubArt(
    private val source: GamesHubArtSource? = null,
    private val decode: suspend (ByteArray) -> ImageBitmap? = { decodeHubArt(it) },
    private val keys: () -> List<String> = { GamesHubArtRules.artKeys() },
) {
    private val images = mutableStateMapOf<String, ImageBitmap>()
    private var prepared = false
    private var refreshStarted = false

    /** 받은 그림 수(진단 · 시험). */
    var installedCount: Int by mutableStateOf(0)
        private set

    /** 받은 그림(없으면 null — 칸은 앱 안 그림). */
    operator fun get(artKey: String): ImageBitmap? = images[artKey]

    /** 캐시를 올린다(한 번만). 게임 고르기가 처음 뜰 때 부른다. */
    suspend fun prepare() {
        if (prepared) return
        prepared = true
        for (key in keys()) install(key, cached(key))
    }

    /** 조건부 요청으로 캐시를 덮는다(앱 실행에 한 번). 중간에 취소되면 다음에 게임 고르기를 열 때 다시 한다. */
    suspend fun refreshIfNeeded() {
        val source = source ?: return
        if (refreshStarted) return
        refreshStarted = true
        try {
            for (key in keys()) refresh(source, key)
        } catch (error: CancellationException) {
            refreshStarted = false
            throw error
        }
    }

    private suspend fun cached(key: String): ImageBitmap? {
        val bytes = source?.readCached(key) ?: return null
        if (bytes.size > GamesHubArtRules.maxBytes) return null
        val image = decode(bytes) ?: return null
        return if (GamesHubArtRules.isAcceptable(image.width, image.height)) image else null
    }

    private suspend fun refresh(source: GamesHubArtSource, key: String) {
        val hasCache = source.readCached(key) != null
        val validators = if (hasCache) source.readValidators(key) else null
        val response = source.fetch(key, validators) ?: return
        val image = if (response.status == 200 && response.bytes.size <= GamesHubArtRules.maxBytes) decode(response.bytes) else null
        when (GamesHubArtRules.outcome(response.status, response.bytes.size, image?.let { it.width to it.height })) {
            GamesHubArtOutcome.keep -> Unit
            GamesHubArtOutcome.revert -> {
                if (hasCache) source.clearCache(key)
                install(key, null)
            }
            GamesHubArtOutcome.replace -> {
                source.writeCache(key, response.bytes, GamesHubArtValidators(response.etag, response.lastModified))
                install(key, image)
            }
        }
    }

    private fun install(key: String, image: ImageBitmap?) {
        if (image == null) images.remove(key) else images[key] = image
        installedCount = images.size
    }
}

@OptIn(ExperimentalResourceApi::class)
private suspend fun decodeHubArt(bytes: ByteArray): ImageBitmap? =
    withContext(Dispatchers.Default) { runCatching { bytes.decodeToImageBitmap() }.getOrNull() }
