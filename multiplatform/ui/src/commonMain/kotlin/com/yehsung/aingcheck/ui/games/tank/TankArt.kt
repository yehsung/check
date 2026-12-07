// 원본: Sources/check/TankArt.swift @ feat/tank-1206 c486406c · 받기 꼴은 박치기 축구 BumpSoccerArt(안드로이드 00dadc8e) 그대로
//
// 아잉 탱크 그림. 대표가 다시 고를 그림이라 앱에 굽지 않는다(메모리 assets-users-iterate-must-not-be-baked-in):
//   1) 디스크 캐시(운영 Storage `game-art/tank/<이름>@3x.png` 에서 받은 것) → 2) 없으면 벡터 폴백(TankPainter 가 같은 자리에 v0.2 §2 색 · 모양으로).
// 화면이 처음 뜰 때 한 번 조건부 요청으로 캐시를 덮는다(판정은 core TankArtRules). ui 는 HTTP 를 만들지 않는다 — 받기 · 디스크는 [TankArtSource] 로
// 조립이 넣는다. 넣지 않으면(시험 · 스냅숏) 망 · 디스크를 타지 않고 벡터로 그린다. 시험은 폴더 하나를 [TankArtSource] 로 주입한다.
package com.yehsung.aingcheck.ui.games.tank

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import com.yehsung.aingcheck.core.stores.tank.TankArtKind
import com.yehsung.aingcheck.core.stores.tank.TankArtOutcome
import com.yehsung.aingcheck.core.stores.tank.TankArtRules
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.compose.resources.ExperimentalResourceApi
import org.jetbrains.compose.resources.decodeToImageBitmap

/** 조건부 요청 재료. */
data class TankArtValidators(val etag: String?, val lastModified: String?)

/** 받기 답. */
class TankArtResponse(val status: Int, val bytes: ByteArray, val etag: String?, val lastModified: String?)

/** 받기 · 디스크 문(Android 조립 AndroidTankArtSource). 실패는 null 이고 던지지 않는다(취소만 다시 던진다). */
interface TankArtSource {
    suspend fun readCached(kind: TankArtKind): ByteArray?

    suspend fun readValidators(kind: TankArtKind): TankArtValidators?

    /** null = 받지 않는다(시험 주입 폴더 — 캐시만 읽는다). */
    suspend fun fetch(kind: TankArtKind, validators: TankArtValidators?): TankArtResponse?

    suspend fun writeCache(kind: TankArtKind, bytes: ByteArray, validators: TankArtValidators)

    suspend fun clearCache(kind: TankArtKind)
}

/** 그림 저장소(앱에 하나 — 조립이 만들어 화면에 넘긴다). 값은 Compose 상태라 받기가 끝나면 그림이 저절로 바뀐다. */
@Stable
class TankArt(
    private val source: TankArtSource? = null,
    private val decode: suspend (ByteArray) -> ImageBitmap? = { decodeTankArt(it) },
) {
    private val images = mutableStateMapOf<TankArtKind, ImageBitmap>()
    private var prepared = false
    private var refreshStarted = false

    /** 받은 그림 수(진단 · 시험). */
    var installedCount: Int by mutableStateOf(0)
        private set

    operator fun get(kind: TankArtKind): ImageBitmap? = images[kind]

    /** 캐시를 올린다(한 번만). 화면이 처음 뜰 때 부른다. */
    suspend fun prepare() {
        if (prepared) return
        prepared = true
        for (kind in TankArtKind.entries) install(kind, cached(kind))
    }

    /** 조건부 요청으로 캐시를 덮는다(앱 실행에 한 번). 중간에 취소되면 다음 화면이 다시 한다. */
    suspend fun refreshIfNeeded() {
        val source = source ?: return
        if (refreshStarted) return
        refreshStarted = true
        try {
            for (kind in TankArtKind.entries) refresh(source, kind)
        } catch (error: CancellationException) {
            refreshStarted = false
            throw error
        }
    }

    private suspend fun cached(kind: TankArtKind): ImageBitmap? {
        val bytes = source?.readCached(kind) ?: return null
        if (bytes.size > TankArtRules.maxBytes) return null
        val image = decode(bytes) ?: return null
        return if (TankArtRules.isAcceptable(kind, image.width, image.height)) image else null
    }

    private suspend fun refresh(source: TankArtSource, kind: TankArtKind) {
        val hasCache = source.readCached(kind) != null
        val validators = if (hasCache) source.readValidators(kind) else null
        val response = source.fetch(kind, validators) ?: return
        val image = if (response.status == 200 && response.bytes.size <= TankArtRules.maxBytes) decode(response.bytes) else null
        when (TankArtRules.outcome(response.status, response.bytes, image?.let { it.width to it.height }, kind)) {
            TankArtOutcome.keep -> Unit
            TankArtOutcome.revert -> {
                source.clearCache(kind)
                install(kind, null)
            }
            TankArtOutcome.replace -> {
                source.writeCache(kind, response.bytes, TankArtValidators(response.etag, response.lastModified))
                install(kind, image)
            }
        }
    }

    private fun install(kind: TankArtKind, image: ImageBitmap?) {
        if (image == null) images.remove(kind) else images[kind] = image
        installedCount = images.size
    }
}

@OptIn(ExperimentalResourceApi::class)
private suspend fun decodeTankArt(bytes: ByteArray): ImageBitmap? =
    withContext(Dispatchers.Default) { runCatching { bytes.decodeToImageBitmap() }.getOrNull() }
