// 원본: Sources/CheckCore/GamesYutTugArt.swift(위치 · 조건부 요청 · 캐시 파일) @ games/yut-tug-ui-ios 0ed434ee0 · 꼴은 박치기 축구 받기 · 디스크 그대로
//
// 아잉 윷놀이 · 줄다리기 새 판 그림의 Android 받기·디스크. HTTP 엔진은 조립이 단일 팩토리(HttpEngineFactory)로 만들어 넘긴다 — ui 는 HTTP 를 만들지 않는다(구조 시험 R3c).
// 운영 Storage 공개 버킷 `game-art/<게임>/<이름>.webp`(YutTugArtKind.remotePath). 실패는 전부 null(화면은 벡터로 간다). 취소만 다시 던진다.
package com.yehsung.aingcheck.android.screens.games.yuttug

import com.yehsung.aingcheck.core.stores.yuttug.YutTugArtKind
import com.yehsung.aingcheck.ui.games.yuttug.YutTugArtResponse
import com.yehsung.aingcheck.ui.games.yuttug.YutTugArtSource
import com.yehsung.aingcheck.ui.games.yuttug.YutTugArtValidators
import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.readRawBytes
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File

class AndroidYutTugArtSource(
    private val client: () -> HttpClient,
    private val projectURL: String,
    private val cacheDir: File,
) : YutTugArtSource {
    private fun imageFile(kind: YutTugArtKind) = File(cacheDir, "${kind.cacheStem}.webp")
    private fun metaFile(kind: YutTugArtKind) = File(cacheDir, "${kind.cacheStem}.meta")

    override suspend fun readCached(kind: YutTugArtKind): ByteArray? = withContext(Dispatchers.IO) {
        runCatching { imageFile(kind).takeIf { it.isFile }?.readBytes() }.getOrNull()
    }

    /** 메타 파일 두 줄: ETag · Last-Modified(빈 줄 = 없음). */
    override suspend fun readValidators(kind: YutTugArtKind): YutTugArtValidators? = withContext(Dispatchers.IO) {
        runCatching {
            val file = metaFile(kind)
            if (!file.isFile) return@runCatching null
            val lines = file.readLines()
            YutTugArtValidators(lines.getOrNull(0)?.takeIf { it.isNotEmpty() }, lines.getOrNull(1)?.takeIf { it.isNotEmpty() })
        }.getOrNull()
    }

    override suspend fun fetch(kind: YutTugArtKind, validators: YutTugArtValidators?): YutTugArtResponse? = try {
        withTimeoutOrNull(FETCH_TIMEOUT_MILLIS) {
            val response = client().get("$projectURL/storage/v1/object/public/game-art/${kind.remotePath}") {
                validators?.etag?.let { header("If-None-Match", it) }
                validators?.lastModified?.let { header("If-Modified-Since", it) }
            }
            YutTugArtResponse(response.status.value, response.readRawBytes(), response.headers["ETag"], response.headers["Last-Modified"])
        }
    } catch (error: CancellationException) {
        throw error
    } catch (error: Exception) {
        null
    }

    override suspend fun writeCache(kind: YutTugArtKind, bytes: ByteArray, validators: YutTugArtValidators) {
        withContext(Dispatchers.IO) {
            runCatching {
                cacheDir.mkdirs()
                // 다른 파일에 쓰고 옮긴다(도중에 죽어도 반쪽 그림이 남지 않게).
                val temporary = File(cacheDir, "${kind.cacheStem}.tmp")
                temporary.writeBytes(bytes)
                if (!temporary.renameTo(imageFile(kind))) {
                    imageFile(kind).writeBytes(bytes)
                    temporary.delete()
                }
                metaFile(kind).writeText("${validators.etag.orEmpty()}\n${validators.lastModified.orEmpty()}\n")
            }
        }
    }

    /** 없는 개체(404 · 400+not_found) 판정 뒤 — 캐시를 지우고 벡터로(YutTugArtRules.outcome == revert). */
    override suspend fun clearCache(kind: YutTugArtKind) {
        withContext(Dispatchers.IO) {
            runCatching {
                imageFile(kind).delete()
                metaFile(kind).delete()
            }
        }
    }

    companion object {
        /** 앱 캐시 폴더 아래 자리(맥 · 아이폰 `Caches/check.game-art/yut-tug`). */
        const val CACHE_DIR: String = "check.game-art/yut-tug"
        private const val FETCH_TIMEOUT_MILLIS: Long = 15_000
    }
}
