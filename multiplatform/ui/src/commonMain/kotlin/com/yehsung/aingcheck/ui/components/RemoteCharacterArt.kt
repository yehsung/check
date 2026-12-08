// 원본: 없음 — 〔판 14 · A13 눈사람 아잉이〕 원격 그림 캐릭터 초상(안드로이드가 먼저 — 아이폰 · 맥은 android-v14-a13-done.md 를 따른다).
// 계약: A13-snowman-winter-event-contract.md '그림' 절 · '지금 앱 몫' 2번. 본보기: 아잉 큐브 그림(GamesRummyArt · AndroidRummyArtSource)의 조건부 요청.
//
// 그림은 앱에 굽지 않는다(대표가 다듬을 그림). 초상 경로(`files/characters/<id>/portrait-<표정>.png`)를 묻는 모든 자리(상점 칸 · 고르기 · 지금 탭 ·
// 무대 · 남의 얼굴)가 같은 [CharacterArt.readBytesOrNull] 를 지나므로 여기 한 곳에서 갈라 준다:
//   1) 디스크 캐시(운영 Storage `game-art/<folder>/{neutral,negative}.png` 에서 받은 것)
//   2) 없으면 아잉 기본 초상(같은 표정) — 빈 그림 · 이니셜 금지.
// 받기는 **그 캐릭터를 처음 그리려 할 때** 실행에 한 번 띄운다(지금은 서버가 눈사람 칸을 싣지 않아 아무도 그리지 않으므로 요청이 0 이다).
// 200 = 캐시를 바꾸고 [revision] 을 올린다(초상 경로 끝에 `?r=<n>` 이 붙어 모든 그림 캐시가 새 그림을 읽는다) · 304 · 404 · 실패 = 캐시 그대로.
package com.yehsung.aingcheck.ui.components

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.rules.character.RemoteCharacterArtOutcome
import com.yehsung.aingcheck.core.rules.character.RemoteCharacterArtRules
import com.yehsung.aingcheck.core.wire.character.RemoteArtCharacters
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.jetbrains.compose.resources.ExperimentalResourceApi
import org.jetbrains.compose.resources.decodeToImageBitmap

/** 조건부 요청 재료(ETag · Last-Modified). */
data class RemoteArtValidators(val etag: String?, val lastModified: String?)

/** 받기 답. */
class RemoteArtResponse(val status: Int, val bytes: ByteArray, val etag: String?, val lastModified: String?)

/**
 * 받기 · 디스크 문(Android 조립 `AndroidRemoteCharacterArtSource` — 캐시 자리 `check.game-art/<folder>`). ui 는 HTTP 를 만들지 않는다(구조 시험 R3c).
 * 실패는 null 이고 던지지 않는다(취소만 다시 던진다).
 */
interface RemoteCharacterArtSource {
    suspend fun readCached(folder: String, name: String): ByteArray?

    suspend fun readValidators(folder: String, name: String): RemoteArtValidators?

    /** [objectPath] = `game-art/<folder>/<name>.png`(공개 버킷 — `<projectURL>/storage/v1/object/public/` 뒤). */
    suspend fun fetch(objectPath: String, validators: RemoteArtValidators?): RemoteArtResponse?

    suspend fun writeCache(folder: String, name: String, bytes: ByteArray, validators: RemoteArtValidators)
}

/**
 * 원격 그림 캐릭터 초상 창구(앱에 하나 — [CharacterArt.remote]). [ids] = 이 플랫폼이 그리는 원격 그림 캐릭터(Android = 눈사람 · 데스크톱 = 없음).
 * 받기 · 디스크는 조립이 [install] 로 넣는다. 넣지 않으면(시험 · 데스크톱) 망 · 디스크를 타지 않고 늘 아잉 기본 초상이다.
 */
@Stable
class RemoteCharacterArt(
    val ids: List<String>,
    private val decodeSize: suspend (ByteArray) -> Pair<Int, Int>? = ::decodedSize,
) {
    private var source: RemoteCharacterArtSource? = null
    private var scope: CoroutineScope? = null
    private val lock = Mutex()
    private val started = HashSet<String>()

    /** 새 그림을 받은 횟수(Compose 상태). 0 이면 초상 경로가 번들 꼴 그대로다. */
    var revision: Int by mutableIntStateOf(0)
        private set

    /** 받기 · 디스크를 넣는다(Android 앱 시작에 한 번 — 시험 프로세스는 넣지 않는다). [scope] 는 앱 수명 동안 산다. */
    fun install(source: RemoteCharacterArtSource, scope: CoroutineScope) {
        this.source = source
        this.scope = scope
    }

    fun isRemote(id: String): Boolean = id in ids

    /**
     * 원격 그림 캐릭터의 초상 경로. 받은 적 없으면 번들 꼴(`files/characters/<id>/portrait-<표정>.png`) 그대로, 새 그림을 받은 뒤에는 끝에 `?r=<n>` —
     * 경로가 열쇠인 그림 캐시들(나 탭 창구 · 화면 캐시 · produceState)이 새 그림을 읽는다. Compose 안에서 부르면 [revision] 을 읽어 새 그림에 다시 그린다.
     */
    fun portraitPath(id: String, expression: CharacterExpression): String {
        val base = "files/characters/$id/portrait-${expression.fileSuffix}.png"
        val r = revision
        return if (r == 0) base else "$base?r=$r"
    }

    /** 이 창구가 맡는 경로인가 — 원격 그림 캐릭터의 초상 경로만(그 밖은 null → 번들). */
    fun parse(path: String): Portrait? {
        val match = PORTRAIT_PATH.matchEntire(path) ?: return null
        val id = match.groupValues[1]
        if (id !in ids) return null
        val entry = RemoteArtCharacters.entry(id) ?: return null
        val expression = CharacterExpression.entries.firstOrNull { it.fileSuffix == match.groupValues[2] } ?: return null
        return Portrait(entry, expression)
    }

    /** 맡은 초상 한 장. */
    data class Portrait(val entry: RemoteArtCharacters.Entry, val expression: CharacterExpression)

    /** 받아 둔 그림 바이트(없으면 null → 부르는 쪽이 아잉 기본 초상). 이 캐릭터를 처음 묻는 것이면 받기를 한 번 띄운다. */
    suspend fun cachedBytes(portrait: Portrait): ByteArray? {
        val src = source ?: return null
        startRefreshOnce(portrait.entry)
        return src.readCached(portrait.entry.storageFolder, portrait.expression.fileSuffix)
    }

    private suspend fun startRefreshOnce(entry: RemoteArtCharacters.Entry) {
        val launchIn = scope ?: return
        val first = lock.withLock { started.add(entry.id) }
        if (!first) return
        launchIn.launch {
            try {
                refresh(entry)
            } catch (error: CancellationException) {
                lock.withLock { started.remove(entry.id) } // 중간에 끊기면 다음에 그릴 때 다시 한다
                throw error
            }
        }
    }

    /**
     * 조건부 요청으로 두 장(neutral · negative)을 받는다. 200 이고 쓸 만하면([RemoteCharacterArtRules]) 캐시를 바꾸고, 한 장이라도 바꿨으면 [revision] 을 올린다.
     * 304 · 404 · 실패 · 깨진 그림은 캐시 그대로(404 에 지우지 않는다 — 계약). 바꿨으면 참.
     */
    suspend fun refresh(entry: RemoteArtCharacters.Entry): Boolean {
        val src = source ?: return false
        var replaced = false
        for (name in RemoteArtCharacters.pictureNames) {
            val hasCache = src.readCached(entry.storageFolder, name) != null
            val validators = if (hasCache) src.readValidators(entry.storageFolder, name) else null
            val response = src.fetch(RemoteArtCharacters.publicObjectPath(entry, name), validators) ?: continue
            val size = if (response.status == 200 && response.bytes.size in 1..RemoteCharacterArtRules.maxBytes) decodeSize(response.bytes) else null
            when (RemoteCharacterArtRules.outcome(response.status, response.bytes.size, size)) {
                RemoteCharacterArtOutcome.keep -> Unit
                RemoteCharacterArtOutcome.replace -> {
                    src.writeCache(entry.storageFolder, name, response.bytes, RemoteArtValidators(response.etag, response.lastModified))
                    replaced = true
                }
            }
        }
        if (replaced) revision += 1
        return replaced
    }

    private companion object {
        /** `files/characters/<id>/portrait-<표정>.png` 와 받은 뒤 꼴 `…png?r=<n>`. */
        val PORTRAIT_PATH = Regex("^files/characters/([a-z0-9_]+)/portrait-([a-z]+)\\.png(?:\\?r=\\d+)?$")
    }
}

@OptIn(ExperimentalResourceApi::class)
private suspend fun decodedSize(bytes: ByteArray): Pair<Int, Int>? = withContext(Dispatchers.Default) {
    runCatching { bytes.decodeToImageBitmap().let { it.width to it.height } }.getOrNull()
}
