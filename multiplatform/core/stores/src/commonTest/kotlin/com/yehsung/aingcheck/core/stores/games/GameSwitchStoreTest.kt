// 계약: .claude/game-switch-1212/CONTRACT-game-switch.md §2 · §3 · §4 · §5 · 기기 할 일 devices/TODO-android.md §6 ① ②
// 〔판 15 · 게임 끄고 켜기 — 상시 규칙 #r_YBPkONiO6CrC〕 꺼진 게임 키 스토어 · 서버 거절 글자 'game_off'.
package com.yehsung.aingcheck.core.stores.games

import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchText
import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchesResponse
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue
import kotlin.time.Duration.Companion.seconds
import kotlin.time.TestTimeSource

private class SwitchPrefs : KeyValueStore {
    val map = mutableMapOf<String, Any>()
    override fun getString(key: String): String? = map[key] as? String
    override fun putString(key: String, value: String) { map[key] = value }
    override fun getLong(key: String): Long? = map[key] as? Long
    override fun putLong(key: String, value: Long) { map[key] = value }
    override fun getBoolean(key: String): Boolean? = map[key] as? Boolean
    override fun putBoolean(key: String, value: Boolean) { map[key] = value }
    override fun remove(key: String) { map.remove(key) }
}

@OptIn(ExperimentalCoroutinesApi::class)
class GameSwitchStoreTest {
    // 없으면: 처음 켠 앱이 아무 게임도 못 보거나(모두 꺼짐으로 시작) · 저장값을 버려 꺼진 게임이 잠깐 다시 보인다.
    @Test
    fun startsFromTheSavedValueOrAllOn() = runTest {
        assertEquals(emptySet(), GameSwitchStore(this, SwitchPrefs(), fetch = { null }).off, "저장값이 없으면 모두 켜짐")
        val prefs = SwitchPrefs().apply { putString(GameSwitchStore.DEFAULTS_KEY, "hill,tank,future_game") }
        assertEquals(setOf("hill", "tank"), GameSwitchStore(this, prefs, fetch = { null }).off, "저장값으로 시작 · 모르는 키는 버림")
    }

    // 없으면: 서버 답의 모르는 키(앞으로 생길 게임)로 칸이 엉키거나 · 받은 값을 저장하지 않아 다음 실행이 옛 값으로 그린다.
    @Test
    fun readsTheServerAnswerIgnoringUnknownKeysAndSavesIt() = runTest {
        val prefs = SwitchPrefs()
        val s = GameSwitchStore(this, prefs, fetch = { GameSwitchesResponse(version = 2, off = listOf("hill", "bump_soccer", "space_race"), keys = GameSwitchKeys.all) })
        s.refresh()
        advanceUntilIdle()
        assertEquals(setOf("hill", "bump_soccer"), s.off)
        assertTrue(s.isOff("hill"))
        assertFalse(s.isOff("tetris"))
        assertEquals("bump_soccer,hill", prefs.getString(GameSwitchStore.DEFAULTS_KEY))
    }

    // 없으면: 옛 서버(함수 없음 → null) · 망 끊김(던짐)에서 꺼 둔 게임이 다시 켜진다.
    @Test
    fun aMissingFunctionOrAFailureKeepsTheLastValue() = runTest {
        val prefs = SwitchPrefs().apply { putString(GameSwitchStore.DEFAULTS_KEY, "tank") }
        val missing = GameSwitchStore(this, prefs, fetch = { null })
        missing.refresh()
        advanceUntilIdle()
        assertEquals(setOf("tank"), missing.off)
        val failing = GameSwitchStore(this, prefs, fetch = { error("망 끊김") })
        failing.refresh()
        advanceUntilIdle()
        assertEquals(setOf("tank"), failing.off)
    }

    // 없으면: 앞으로 올 때 · 게임 탭 열 때마다 서버를 두드리거나(스로틀 없음) · 서버가 game_off 로 거절해도 1분 동안 칸이 남는다(force 없음).
    @Test
    fun throttlesToAMinuteUnlessForced() = runTest {
        val time = TestTimeSource()
        var calls = 0
        val s = GameSwitchStore(this, null, fetch = { calls += 1; GameSwitchesResponse(off = emptyList()) }, timeSource = time)
        s.refresh(); advanceUntilIdle()
        s.refresh(); advanceUntilIdle()
        assertEquals(1, calls, "60초 안 두 번째는 건너뜀")
        s.refresh(force = true); advanceUntilIdle()
        assertEquals(2, calls, "game_off 를 받으면 곧바로")
        time += 61.seconds
        s.refresh(); advanceUntilIdle()
        assertEquals(3, calls, "60초가 지나면 다시")
    }

    // 없으면: 서버의 'game_off' 거절이 열거마다 unknown 으로 접혀 '다시 시도해 주세요' · '업데이트' 같은 엉뚱한 글이 뜬다.
    @Test
    fun everyRefusalEnumKnowsGameOff() {
        val enums: Map<String, List<String>> = mapOf(
            "오목" to com.yehsung.aingcheck.core.wire.games.GomokuRPCStatus.entries.map { it.rawValue },
            "체스" to com.yehsung.aingcheck.core.wire.games.ChessRPCStatus.entries.map { it.rawValue },
            "테트리스" to com.yehsung.aingcheck.core.wire.games.TetrisRPCStatus.entries.map { it.rawValue },
            "뒤집기" to com.yehsung.aingcheck.core.wire.games.ReversiRPCStatus.entries.map { it.rawValue },
            "1:1 길건너" to com.yehsung.aingcheck.core.wire.games.CrossyDuelRPCStatus.entries.map { it.rawValue },
            "알까기" to com.yehsung.aingcheck.core.wire.games.AlkkagiRPCStatus.entries.map { it.rawValue },
            "1:1 언덕" to com.yehsung.aingcheck.core.wire.games.HillDuelRPCStatus.entries.map { it.rawValue },
            "박치기 축구" to com.yehsung.aingcheck.core.wire.games.BumpSoccerDuelStatus.entries.map { it.rawValue },
            "줄다리기" to com.yehsung.aingcheck.core.wire.games.TugRPCStatus.entries.map { it.rawValue },
            "윷놀이" to com.yehsung.aingcheck.core.wire.games.YutRPCStatus.entries.map { it.rawValue },
            "큐브" to com.yehsung.aingcheck.core.wire.games.RummyRPCStatus.entries.map { it.rawValue },
            "마작" to com.yehsung.aingcheck.core.stores.mahjong.MahjongRPCStatus.entries.map { it.rawValue },
            "대기방" to com.yehsung.aingcheck.core.wire.rooms.DuelRoomStatus.entries.map { it.rawValue },
        )
        for ((name, raws) in enums) assertTrue(GameSwitchText.status in raws, "$name 열거에 game_off 가 없다")
        assertEquals("지금은 쉬는 중인 게임이에요", GameSwitchText.off, "맥 · 아이폰과 같은 글자")
    }
}
