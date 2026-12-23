// 계약: .claude/game-switch-1212/CONTRACT-game-switch.md §3 · §5 · 기기 할 일 devices/TODO-android.md §0 · §3
// 〔판 15 · 게임 끄고 켜기 — 상시 규칙 #r_YBPkONiO6CrC〕 꺼진 게임 키를 읽어 들고 있는 스토어(앱에 하나 · 계정과 무관 — anon 함수).
// 맥 · 아이폰 `GameSwitchStore` 와 같은 판정: 처음 = 저장값 → 없으면 모두 켜짐 · 평소 60초 스로틀 · `game_off` 를 받으면 곧바로(force) ·
// 못 읽으면(망 끊김 · 옛 서버 404) 값을 안 바꾼다. 그리기 전에 기다리지 않는다(저장값으로 먼저 그리고 받으면 다시 그림).
package com.yehsung.aingcheck.core.stores.games

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchesResponse
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlin.time.Duration
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TimeMark
import kotlin.time.TimeSource

class GameSwitchStore(
    private val scope: CoroutineScope,
    /** 마지막 값을 두는 곳(null 이면 프로세스 안에만 — 시험 · Windows). */
    private val defaults: KeyValueStore?,
    /** 서버 읽기(`game_switches`). null = 함수 없음(옛 서버) · 던지면 실패 — 둘 다 값을 안 바꾼다. */
    private val fetch: suspend () -> GameSwitchesResponse?,
    private val timeSource: TimeSource = TimeSource.Monotonic,
    private val throttle: Duration = THROTTLE,
) {
    /** 지금 꺼진 키(앱이 아는 것만). 비어 있으면 모두 켜짐. 화면 · 스토어가 이 값을 읽으면 바뀔 때 다시 그린다. */
    var off: Set<String> by mutableStateOf(loadSaved())
        private set

    private var lastRead: TimeMark? = null
    private var inFlight: Job? = null

    fun isOff(key: String): Boolean = key in off

    /**
     * 다시 읽기. 평소엔 [throttle](60초) 안에 또 부르면 건너뛰고, [force](서버가 `game_off` 로 거절함)면 곧바로. 읽는 중이면 겹치지 않는다.
     * 결과를 기다리지 않는다 — 받으면 [off] 가 바뀌어 다시 그린다.
     */
    fun refresh(force: Boolean = false) {
        if (inFlight?.isActive == true) return
        val last = lastRead
        if (!force && last != null && last.elapsedNow() < throttle) return
        lastRead = timeSource.markNow()
        inFlight = scope.launch { readOnce() }
    }

    private suspend fun readOnce() {
        val response = try {
            fetch()
        } catch (e: CancellationException) {
            throw e
        } catch (_: Throwable) {
            null
        } ?: return
        apply(response.offKeys)
    }

    private fun apply(keys: Set<String>) {
        if (keys != off) off = keys
        defaults?.putString(DEFAULTS_KEY, keys.sorted().joinToString(","))
    }

    private fun loadSaved(): Set<String> = savedOff(defaults)

    companion object {
        /**
         * 마지막으로 받아 둔 꺼진 키(스토어를 만들지 않고 읽는다 — 알림 받기처럼 앱 모델 없이 도는 짧은 자리 몫). 없으면 빈 집합(모두 켜짐).
         */
        fun savedOff(defaults: KeyValueStore?): Set<String> {
            val saved = defaults?.getString(DEFAULTS_KEY) ?: return emptySet()
            return saved.split(',').map { it.trim() }.filter { it in GameSwitchKeys.all }.toSet()
        }

        /** 저장 키(계정과 무관 — 사람마다 같은 값). */
        const val DEFAULTS_KEY = "aingcheck.gameSwitches.off"
        val THROTTLE: Duration = 60.seconds
    }
}
