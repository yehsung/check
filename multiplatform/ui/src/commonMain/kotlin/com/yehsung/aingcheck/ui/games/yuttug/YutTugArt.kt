// 원본: Sources/CheckCore/GamesYutTugArt.swift @ games/yut-tug-ui-ios 0ed434ee0 · 받기 꼴은 박치기 축구 그림 저장소(같은 저장소) 그대로
//
// 아잉 윷놀이 · 줄다리기 새 판 그림(디자인 확정 #d_GyLV4nDDYMBE). 대표가 다시 고를 그림이라 앱에 굽지 않는다(메모리 assets-users-iterate-must-not-be-baked-in):
//   1) 디스크 캐시(운영 Storage `game-art/<게임>/<이름>.webp` 에서 받은 것) → 2) 없으면 벡터 폴백(화면이 같은 자리에 그린다).
// 화면이 처음 뜰 때 한 번 조건부 요청으로 캐시를 덮는다(판정은 core YutTugArtRules). ui 는 HTTP 를 만들지 않는다(구조 시험 R3c) —
// 받기 · 디스크는 [YutTugArtSource] 로 조립이 넣는다. 넣지 않으면(시험 · 스냅숏) 망 · 디스크를 타지 않는다 — 시험은 [YutTugArt.installForTesting] 으로 넣는다.
package com.yehsung.aingcheck.ui.games.yuttug

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import org.jetbrains.compose.resources.decodeToImageBitmap
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtKind
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtOutcome
import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtRules
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.compose.resources.ExperimentalResourceApi

/** 조건부 요청 재료. */
data class YutTugArtValidators(val etag: String?, val lastModified: String?)

/** 받기 답. */
class YutTugArtResponse(val status: Int, val bytes: ByteArray, val etag: String?, val lastModified: String?)

/** 받기 · 디스크 문(Android 조립 AndroidYutTugArtSource). 실패는 null 이고 던지지 않는다(취소만 다시 던진다). */
interface YutTugArtSource {
    suspend fun readCached(kind: YutTugArtKind): ByteArray?

    suspend fun readValidators(kind: YutTugArtKind): YutTugArtValidators?

    suspend fun fetch(kind: YutTugArtKind, validators: YutTugArtValidators?): YutTugArtResponse?

    suspend fun writeCache(kind: YutTugArtKind, bytes: ByteArray, validators: YutTugArtValidators)

    suspend fun clearCache(kind: YutTugArtKind)
}

/** 판 위 그림 한 벌(없는 칸 = 벡터). */
data class YutTugSprites(val images: Map<YutTugArtKind, ImageBitmap> = emptyMap()) {
    operator fun get(kind: YutTugArtKind): ImageBitmap? = images[kind]

    companion object {
        val vector = YutTugSprites()
    }
}

/** 그림 저장소(앱에 하나 — 조립이 만들어 화면에 넘긴다). 값은 Compose 상태라 받기가 끝나면 그림이 저절로 바뀐다. */
@Stable
class YutTugArt(
    private val source: YutTugArtSource? = null,
    private val decode: suspend (ByteArray) -> ImageBitmap? = { decodeYutTugArt(it) },
) {
    private val images = mutableStateMapOf<YutTugArtKind, ImageBitmap>()
    private var prepared = false
    private var refreshStarted = false

    /** 받은 그림 수(진단 · 시험). */
    var installedCount: Int by mutableStateOf(0)
        private set

    fun image(kind: YutTugArtKind): ImageBitmap? = images[kind]

    /** 지금 그림 한 벌. */
    fun sprites(): YutTugSprites = YutTugSprites(images.toMap())

    /** 시험 · 캡처 전용: 디스크 · 망 없이 그림을 넣는다. */
    fun installForTesting(kind: YutTugArtKind, image: ImageBitmap?) = install(kind, image)

    /** 캐시를 올린다(한 번만). 화면이 처음 뜰 때 부른다. */
    suspend fun prepare() {
        if (prepared) return
        prepared = true
        for (kind in YutTugArtKind.entries) install(kind, cached(kind))
    }

    /** 조건부 요청으로 캐시를 덮는다(앱 실행에 한 번). 중간에 취소되면 다음 화면이 다시 한다. */
    suspend fun refreshIfNeeded() {
        val source = source ?: return
        if (refreshStarted) return
        refreshStarted = true
        try {
            for (kind in YutTugArtKind.entries) refresh(source, kind)
        } catch (error: CancellationException) {
            refreshStarted = false
            throw error
        }
    }

    private suspend fun cached(kind: YutTugArtKind): ImageBitmap? {
        val bytes = source?.readCached(kind) ?: return null
        if (bytes.size > YutTugArtRules.maxBytes) return null
        val image = decode(bytes) ?: return null
        return if (YutTugArtRules.isAcceptable(kind, image.width, image.height)) image else null
    }

    private suspend fun refresh(source: YutTugArtSource, kind: YutTugArtKind) {
        val hasCache = source.readCached(kind) != null
        val validators = if (hasCache) source.readValidators(kind) else null
        val response = source.fetch(kind, validators) ?: return
        val image = if (response.status == 200 && response.bytes.size <= YutTugArtRules.maxBytes) decode(response.bytes) else null
        when (YutTugArtRules.outcome(response.status, response.bytes, image?.let { it.width to it.height }, kind)) {
            YutTugArtOutcome.keep -> Unit
            YutTugArtOutcome.revert -> {
                source.clearCache(kind)
                install(kind, null)
            }
            YutTugArtOutcome.replace -> {
                source.writeCache(kind, response.bytes, YutTugArtValidators(response.etag, response.lastModified))
                install(kind, image)
            }
        }
    }

    private fun install(kind: YutTugArtKind, image: ImageBitmap?) {
        if (image == null) images.remove(kind) else images[kind] = image
        installedCount = images.size
    }
}

@OptIn(ExperimentalResourceApi::class)
private suspend fun decodeYutTugArt(bytes: ByteArray): ImageBitmap? =
    withContext(Dispatchers.Default) { runCatching { bytes.decodeToImageBitmap() }.getOrNull() }
