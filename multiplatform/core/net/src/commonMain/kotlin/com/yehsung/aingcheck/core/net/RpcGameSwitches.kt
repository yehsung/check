// 계약: .claude/game-switch-1212/CONTRACT-game-switch.md §3(앱이 읽는 값)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchesResponse

/** `game_switches` 경로(anon · authenticated 실행 가능 · 인자 없음). */
const val gameSwitchesPath: String = "/rest/v1/rpc/game_switches"

/**
 * 〔판 15 · 게임 끄고 켜기〕 꺼진 게임 키 목록 — **얇은 함수**: null = 이 서버에 함수가 없다(404 · PGRST202 — 옛 서버). 그 밖 오류는 던진다
 * (부르는 쪽 [com.yehsung.aingcheck.core.stores.games.GameSwitchStore] 가 삼키고 마지막 값을 쓴다). 계정과 무관한 값이라 늘 anon 으로 부른다(로그인 전에도).
 */
suspend fun SupabaseWorkService.fetchGameSwitches(): GameSwitchesResponse? =
    groupLayerRPC(gameSwitchesPath, groupLayerEmptyBody(), null, GameSwitchesResponse.serializer())
