// 원본: 없음 — 〔판 14 · B9〕 게임 칸 그림 받기 · 디스크(GAMES-HUB §6-4 C). 꼴은 AndroidRummyArtSource · AndroidTankArtSource 그대로.
//
// 운영 Storage 공개 버킷 `game-art/hub/<artKey>.webp` 를 조건부 요청으로 받고 `<앱 캐시>/check.game-art/hub` 에 둔다(맥 · 아이폰 Caches/check.game-art/hub).
// HTTP 엔진은 조립이 단일 팩토리(HttpEngineFactory)로 만들어 넘긴다 — ui 는 HTTP 를 만들지 않는다(구조 시험 R3c).
// 실패는 전부 null(칸은 앱 안 그림으로 간다). 취소만 다시 던진다. 서버에 그림을 올리는 일은 하지 않는다(운영 쓰기 — 서버 몫 · 결재).
package com.yehsung.aingcheck.android.screens.games.hub

import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArtResponse
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArtRules
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArtSource
import com.yehsung.aingcheck.ui.games.minigame.hub.GamesHubArtValidators
import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.readRawBytes
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File

class AndroidHubArtSource(
    private val client: () -> HttpClient,
    private val projectURL: String,
    private val cacheDir: File,
) : GamesHubArtSource {
    private fun imageFile(artKey: String) = File(cacheDir, "$artKey.webp")
    private fun metaFile(artKey: String) = File(cacheDir, "$artKey.meta")

    override suspend fun readCached(artKey: String): ByteArray? = withContext(Dispatchers.IO) {
        runCatching { imageFile(artKey).takeIf { it.isFile }?.readBytes() }.getOrNull()
    }

    /** 메타 파일 두 줄: ETag · Last-Modified(빈 줄 = 없음). */
    override suspend fun readValidators(artKey: String): GamesHubArtValidators? = withContext(Dispatchers.IO) {
        runCatching {
            val file = metaFile(artKey)
            if (!file.isFile) return@runCatching null
            val lines = file.readLines()
            GamesHubArtValidators(lines.getOrNull(0)?.takeIf { it.isNotEmpty() }, lines.getOrNull(1)?.takeIf { it.isNotEmpty() })
        }.getOrNull()
    }

    override suspend fun fetch(artKey: String, validators: GamesHubArtValidators?): GamesHubArtResponse? = try {
        withTimeoutOrNull(FETCH_TIMEOUT_MILLIS) {
            val response = client().get("$projectURL/storage/v1/object/public/game-art/${GamesHubArtRules.objectPath(artKey)}") {
                validators?.etag?.let { header("If-None-Match", it) }
                validators?.lastModified?.let { header("If-Modified-Since", it) }
            }
            GamesHubArtResponse(response.status.value, response.readRawBytes(), response.headers["ETag"], response.headers["Last-Modified"])
        }
    } catch (error: CancellationException) {
        throw error
    } catch (error: Exception) {
        null
    }

    override suspend fun writeCache(artKey: String, bytes: ByteArray, validators: GamesHubArtValidators) {
        withContext(Dispatchers.IO) {
            runCatching {
                cacheDir.mkdirs()
                // 다른 파일에 쓰고 옮긴다(도중에 죽어도 반쪽 그림이 남지 않게).
                val temporary = File(cacheDir, "$artKey.tmp")
                temporary.writeBytes(bytes)
                if (!temporary.renameTo(imageFile(artKey))) {
                    imageFile(artKey).writeBytes(bytes)
                    temporary.delete()
                }
                metaFile(artKey).writeText("${validators.etag.orEmpty()}\n${validators.lastModified.orEmpty()}\n")
            }
        }
    }

    /** 서버에서 그림이 빠졌을 때(400 · 404) 이 앱 캐시의 그 그림을 버린다(칸은 앱 안 그림으로). */
    override suspend fun clearCache(artKey: String) {
        withContext(Dispatchers.IO) {
            runCatching {
                imageFile(artKey).delete()
                metaFile(artKey).delete()
            }
        }
    }

    companion object {
        /** 앱 캐시 폴더 아래 자리(아이폰 `Caches/check.game-art/hub`). */
        const val CACHE_DIR: String = "check.game-art/hub"
        private const val FETCH_TIMEOUT_MILLIS: Long = 15_000
    }
}
