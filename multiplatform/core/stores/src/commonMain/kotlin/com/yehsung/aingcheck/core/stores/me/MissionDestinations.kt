// 원본: Sources/check/CheckAchievementRows.swift:552 MissionDestination @ 96766e2a3(맥 0.4.8 — 셋째 판 4-4-5 '하러 가기 ›')
// 〔판 16 · 12-18 기능 조사 17번 · 대표 #d_wqMeLLwyqyGx "지금 하기"〕 폰 미션 화면에서 아직 안 한 일일 · 도전 미션 줄을 누르면 그 게임(1:1 이면 대기실)이나
// 할 일로 바로 간다. 받을 수 있는 줄은 [받기] 그대로 · 찌르기(콕 · 울트라) 줄은 뺀다(폰에서 못 하는 미션 — F12 나중에) · 새 표시 없음.
// 인계: .claude/feature-survey-1218/out/HANDOFF-새항목25-담당별.md 17번.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.stores.games.GamesDestination

/** 미션 줄을 누르면 가는 곳. 게임은 게임 탭이 쌓는 목적지([GamesDestination])를 그대로 쓴다 — 게임 탭 칸을 누른 것과 같은 화면이 열린다. */
sealed interface MissionDestination {
    /** 그 게임(미니게임이면 그 게임 화면, 1:1 이면 대기실 — 게임 탭 입구 하나). */
    data class Game(val destination: GamesDestination) : MissionDestination

    /** 게임 탭 첫 화면(도전 미션 '미니게임 …' 줄 — 어느 게임인지 정해지지 않은 줄). */
    data object GamesHome : MissionDestination

    /** 지금 탭(할 일이 사는 곳). */
    data object Todos : MissionDestination
}

object MissionDestinations {
    /** 일일 미션 game 값 → 1:1 게임 목적지(맥 `MissionDestination.duelGames` 와 같은 열 — 글자가 게임 스위치 키와 같다). */
    private val duels: Map<String, GamesDestination> = linkedMapOf(
        "gomoku" to GamesDestination.Gomoku,
        "chess" to GamesDestination.Chess,
        "tetris_duel" to GamesDestination.TetrisDuel,
        "rummy" to GamesDestination.Rummy,
        "reversi" to GamesDestination.Reversi,
        "mahjong" to GamesDestination.Mahjong,
        "crossy_duel" to GamesDestination.CrossyDuel,
        "alkkagi" to GamesDestination.Alkkagi,
        "yut" to GamesDestination.Yut,
        "tug" to GamesDestination.Tug,
    )

    /** 도전 미션 키 앞부분 → 목적지(맥 표에서 콕 · 울트라를 뺀 것 — 폰에서 못 하는 미션). 모르는 키는 null(서버가 미션을 더해도 안전). */
    private val achievementPrefixes: List<Pair<String, String>> = listOf(
        "todo" to "todo",
        "minigame" to "minigame",
        "gomoku" to "gomoku",
        "chess" to "chess",
        "alkkagi" to "alkkagi",
    )

    /**
     * 일일 미션 줄([game] = 서버 `daily_mission_defs().game`) → 가는 곳. [isOpen] = 스위치 키(맥 · 서버와 같은 글자)의 게임을 이 빌드 · 서버에서
     * 지금 열 수 있는가(꺼진 게임 · 이 빌드에 입구가 없는 게임이면 거짓). 닫힌 게임(GamesTakedown)이면 null — 누를 수 없는 줄이 된다.
     */
    fun daily(game: String, isOpen: (switchKey: String) -> Boolean): MissionDestination? {
        if (GamesTakedown.hidesSolo(game)) return null
        MiniGameKind.entries.firstOrNull { it.rawValue == game }?.let { kind ->
            // 혼자 언덕은 스위치 hill_stunt(12-19 — GameSwitchKeys.forMiniGame).
            return if (isOpen(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.forMiniGame(kind.rawValue))) {
                MissionDestination.Game(GamesDestination.MiniGame(kind))
            } else null
        }
        val duel = duels[game] ?: return null
        return if (isOpen(game)) MissionDestination.Game(duel) else null
    }

    /** 도전(누적) 미션 줄 [key] → 가는 곳. 할 일 · 미니게임 묶음은 늘 열고, 1:1 은 [daily] 와 같은 문을 지난다. */
    fun achievement(key: String, isOpen: (switchKey: String) -> Boolean): MissionDestination? {
        val to = achievementPrefixes.firstOrNull { key.startsWith(it.first) }?.second ?: return null
        return when (to) {
            "todo" -> MissionDestination.Todos
            "minigame" -> MissionDestination.GamesHome
            else -> daily(to, isOpen)
        }
    }

    /**
     * 이 빌드에 입구가 있는 1:1 인가(나 탭 연결의 '할 수 있다' 깃발 — 일일 줄 글자 '맥에서 할 수 있어요'를 지우는 깃발과 같은 값).
     * 오목 · 체스 · 1:1 테트리스 · 미니게임은 늘 있다.
     */
    fun hasDoor(switchKey: String, links: MeLinks): Boolean = when (switchKey) {
        "rummy" -> links.rummyPlayable
        "reversi" -> links.reversiPlayable
        "crossy_duel" -> links.crossyDuelPlayable
        "alkkagi" -> links.alkkagiPlayable
        "mahjong" -> links.mahjongPlayable
        "tug" -> links.tugPlayable
        "yut" -> links.yutPlayable
        else -> true
    }
}
