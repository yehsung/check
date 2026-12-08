// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 원격 그림 캐릭터 초상의 Android 받기 · 디스크. 본보기 AndroidRummyArtSource(조건부 요청 · 캐시 파일).
//
// HTTP 엔진은 조립이 단일 팩토리(HttpEngineFactory)로 만들어 넘긴다 — ui 는 HTTP 를 만들지 않는다(구조 시험 R3c).
// 캐시 자리: 앱 캐시 폴더 아래 `check.game-art/<folder>/<name>.png` + `.meta`(ETag · Last-Modified 두 줄) — 맥 · 아이폰 `Caches/check.game-art/<folder>/`.
// 실패는 전부 null(화면은 아잉 기본 초상으로 간다). 취소만 다시 던진다.
package com.yehsung.aingcheck.android.art

import com.yehsung.aingcheck.ui.components.RemoteArtResponse
import com.yehsung.aingcheck.ui.components.RemoteArtValidators
import com.yehsung.aingcheck.ui.components.RemoteCharacterArtSource
import io.ktor.client.HttpClient
import io.ktor.client.request.get
import io.ktor.client.request.header
import io.ktor.client.statement.readRawBytes
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File

class AndroidRemoteCharacterArtSource(
    private val client: () -> HttpClient,
    private val projectURL: String,
    /** `<앱 캐시>/check.game-art` — 그 아래 폴더마다(`snowman`) 그림이 놓인다. */
    private val cacheRoot: File,
) : RemoteCharacterArtSource {
    private fun dir(folder: String) = File(cacheRoot, folder)
    private fun imageFile(folder: String, name: String) = File(dir(folder), "$name.png")
    private fun metaFile(folder: String, name: String) = File(dir(folder), "$name.meta")

    override suspend fun readCached(folder: String, name: String): ByteArray? = withContext(Dispatchers.IO) {
        runCatching { imageFile(folder, name).takeIf { it.isFile }?.readBytes() }.getOrNull()
    }

    override suspend fun readValidators(folder: String, name: String): RemoteArtValidators? = withContext(Dispatchers.IO) {
        runCatching {
            val file = metaFile(folder, name)
            if (!file.isFile) return@runCatching null
            val lines = file.readLines()
            RemoteArtValidators(lines.getOrNull(0)?.takeIf { it.isNotEmpty() }, lines.getOrNull(1)?.takeIf { it.isNotEmpty() })
        }.getOrNull()
    }

    override suspend fun fetch(objectPath: String, validators: RemoteArtValidators?): RemoteArtResponse? = try {
        withTimeoutOrNull(FETCH_TIMEOUT_MILLIS) {
            val response = client().get("$projectURL/storage/v1/object/public/$objectPath") {
                validators?.etag?.let { header("If-None-Match", it) }
                validators?.lastModified?.let { header("If-Modified-Since", it) }
            }
            RemoteArtResponse(response.status.value, response.readRawBytes(), response.headers["ETag"], response.headers["Last-Modified"])
        }
    } catch (error: CancellationException) {
        throw error
    } catch (error: Exception) {
        null
    }

    override suspend fun writeCache(folder: String, name: String, bytes: ByteArray, validators: RemoteArtValidators) {
        withContext(Dispatchers.IO) {
            runCatching {
                dir(folder).mkdirs()
                // 다른 파일에 쓰고 옮긴다(도중에 죽어도 반쪽 그림이 남지 않게).
                val temporary = File(dir(folder), "$name.tmp")
                temporary.writeBytes(bytes)
                if (!temporary.renameTo(imageFile(folder, name))) {
                    imageFile(folder, name).writeBytes(bytes)
                    temporary.delete()
                }
                metaFile(folder, name).writeText("${validators.etag.orEmpty()}\n${validators.lastModified.orEmpty()}\n")
            }
        }
    }

    companion object {
        /** 앱 캐시 폴더 아래 뿌리(맥 · 아이폰 `Caches/check.game-art`). */
        const val CACHE_ROOT: String = "check.game-art"
        private const val FETCH_TIMEOUT_MILLIS: Long = 15_000
    }
}
