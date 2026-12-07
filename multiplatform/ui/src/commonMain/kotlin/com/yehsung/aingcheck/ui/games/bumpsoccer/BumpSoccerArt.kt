// 원본: Sources/check/BumpSoccerArt.swift @ feat/bump-soccer-mac-1206 8da3fc60 · 받기 꼴은 GamesRummyArt(같은 저장소의 Android 큐브 그림) 그대로
//
// 박치기 축구 그림. 사용자가 다시 고를 수 있게 앱에 굽지 않는다(메모리 assets-users-iterate-must-not-be-baked-in):
//   1) 디스크 캐시(운영 Storage `game-art/bump_soccer/<이름>@3x.png` 에서 받은 것) → 2) 없으면 벡터 폴백(BumpSoccerPainter 가 같은 자리에 그린다).
// 화면이 처음 뜰 때 한 번 조건부 요청으로 캐시를 덮는다(판정은 core BumpSoccerArtRules — 200 검사 통과 = 바꿈 · 304 = 그대로 ·
// 404 · 400+not_found = 캐시 지우고 벡터 · 그 밖 = 그대로). ui 는 HTTP 를 만들지 않는다(구조 시험 R3c) — 받기 · 디스크는 [BumpSoccerArtSource] 로
// 조립이 넣는다. 넣지 않으면(시험 · 스냅숏) 망 · 디스크를 타지 않고 벡터로 그린다.
package com.yehsung.aingcheck.ui.games.bumpsoccer

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import org.jetbrains.compose.resources.decodeToImageBitmap
import com.yehsung.aingcheck.core.rules.minigame.bumpsoccer.BumpSoccerBackdrop
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerArtKind
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerArtOutcome
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerArtRules
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.compose.resources.ExperimentalResourceApi

/** 조건부 요청 재료. */
data class BumpSoccerArtValidators(val etag: String?, val lastModified: String?)

/** 받기 답. */
class BumpSoccerArtResponse(val status: Int, val bytes: ByteArray, val etag: String?, val lastModified: String?)

/** 받기 · 디스크 문(Android 조립 AndroidBumpSoccerArtSource). 실패는 null 이고 던지지 않는다(취소만 다시 던진다). */
interface BumpSoccerArtSource {
    suspend fun readCached(kind: BumpSoccerArtKind): ByteArray?

    suspend fun readValidators(kind: BumpSoccerArtKind): BumpSoccerArtValidators?

    suspend fun fetch(kind: BumpSoccerArtKind, validators: BumpSoccerArtValidators?): BumpSoccerArtResponse?

    suspend fun writeCache(kind: BumpSoccerArtKind, bytes: ByteArray, validators: BumpSoccerArtValidators)

    suspend fun clearCache(kind: BumpSoccerArtKind)
}

/** 판 위 그림 한 벌(없는 칸 = 벡터). */
data class BumpSoccerSprites(
    val sky: ImageBitmap? = null,
    val ball: ImageBitmap? = null,
    val board: ImageBitmap? = null,
    val goal: ImageBitmap? = null,
    val kick: ImageBitmap? = null,
    val pong: ImageBitmap? = null,
    val dizzy: ImageBitmap? = null,
    val goalBurst: ImageBitmap? = null,
) {
    companion object {
        val vector = BumpSoccerSprites()
    }
}

/** 그림 저장소(앱에 하나 — 조립이 만들어 화면에 넘긴다). 값은 Compose 상태라 받기가 끝나면 그림이 저절로 바뀐다. */
@Stable
class BumpSoccerArt(
    private val source: BumpSoccerArtSource? = null,
    private val decode: suspend (ByteArray) -> ImageBitmap? = { decodeBumpSoccerArt(it) },
) {
    private val images = mutableStateMapOf<BumpSoccerArtKind, ImageBitmap>()
    private var prepared = false
    private var refreshStarted = false

    /** 받은 그림 수(진단 · 시험). */
    var installedCount: Int by mutableStateOf(0)
        private set

    fun image(kind: BumpSoccerArtKind): ImageBitmap? = images[kind]

    /** 하늘 하나 + 공용 그림(판에 쓰는 한 벌). */
    fun sprites(backdrop: BumpSoccerBackdrop): BumpSoccerSprites = BumpSoccerSprites(
        sky = images[BumpSoccerArtKind.sky(backdrop)], ball = images[BumpSoccerArtKind.ball], board = images[BumpSoccerArtKind.board],
        goal = images[BumpSoccerArtKind.goal], kick = images[BumpSoccerArtKind.kick], pong = images[BumpSoccerArtKind.pong],
        dizzy = images[BumpSoccerArtKind.dizzy], goalBurst = images[BumpSoccerArtKind.goalBurst],
    )

    /** 캐시를 올린다(한 번만). 화면이 처음 뜰 때 부른다. */
    suspend fun prepare() {
        if (prepared) return
        prepared = true
        for (kind in BumpSoccerArtKind.entries) install(kind, cached(kind))
    }

    /** 조건부 요청으로 캐시를 덮는다(앱 실행에 한 번). 중간에 취소되면 다음 화면이 다시 한다. */
    suspend fun refreshIfNeeded() {
        val source = source ?: return
        if (refreshStarted) return
        refreshStarted = true
        try {
            for (kind in BumpSoccerArtKind.entries) refresh(source, kind)
        } catch (error: CancellationException) {
            refreshStarted = false
            throw error
        }
    }

    private suspend fun cached(kind: BumpSoccerArtKind): ImageBitmap? {
        val bytes = source?.readCached(kind) ?: return null
        if (bytes.size > BumpSoccerArtRules.maxBytes) return null
        val image = decode(bytes) ?: return null
        return if (BumpSoccerArtRules.isAcceptable(kind, image.width, image.height)) image else null
    }

    private suspend fun refresh(source: BumpSoccerArtSource, kind: BumpSoccerArtKind) {
        val hasCache = source.readCached(kind) != null
        val validators = if (hasCache) source.readValidators(kind) else null
        val response = source.fetch(kind, validators) ?: return
        val image = if (response.status == 200 && response.bytes.size <= BumpSoccerArtRules.maxBytes) decode(response.bytes) else null
        when (BumpSoccerArtRules.outcome(response.status, response.bytes, image?.let { it.width to it.height }, kind)) {
            BumpSoccerArtOutcome.keep -> Unit
            BumpSoccerArtOutcome.revert -> {
                source.clearCache(kind)
                install(kind, null)
            }
            BumpSoccerArtOutcome.replace -> {
                source.writeCache(kind, response.bytes, BumpSoccerArtValidators(response.etag, response.lastModified))
                install(kind, image)
            }
        }
    }

    private fun install(kind: BumpSoccerArtKind, image: ImageBitmap?) {
        if (image == null) images.remove(kind) else images[kind] = image
        installedCount = images.size
    }
}

@OptIn(ExperimentalResourceApi::class)
private suspend fun decodeBumpSoccerArt(bytes: ByteArray): ImageBitmap? =
    withContext(Dispatchers.Default) { runCatching { bytes.decodeToImageBitmap() }.getOrNull() }
