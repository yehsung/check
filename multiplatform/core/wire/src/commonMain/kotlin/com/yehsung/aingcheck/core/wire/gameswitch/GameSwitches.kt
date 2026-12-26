// 계약: .claude/game-switch-1212/CONTRACT-game-switch.md v1(12-12 · 서버 운영 17:07) · 기기 할 일 devices/TODO-android.md
// 〔판 15 · 상시 규칙 #r_YBPkONiO6CrC "게임을 낼 때는 서버에서 언제든 그 게임을 막을 수 있게(세 기기 모두) 해 두고 낸다"〕
// 게임 끄고 켜기 스위치의 글자 한 벌(키 19 — 12-18 tank_duel 더함 · 안내 한 줄 · 서버 답). 선 모듈(가장 아래)에 둬서 대기방 글(DuelRoomText) · 스토어 글표 · 허브가 같은 글자를 본다.
// 그룹 게임 잠그기(GGL) 키(GameBlockKeys · 허브 blockKey)와 다르다 — GGL 은 1:1 테트리스 · 길건너 · 언덕을 혼자 하기와 같은 글자로 묶지만,
// 스위치는 허브 칸마다 따로다(칸 id 의 `.duel` → `_duel`).
package com.yehsung.aingcheck.core.wire.gameswitch

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** 스위치 키 22(계약 §2 + 12-18 tank_duel + 12-19 hill_stunt + 12-21 santa_boss + 12-25 hill_head — 서버 정본 `game_switch_keys()` · 맥 · 아이폰 `GameSwitchKey` 와 같은 글자). */
object GameSwitchKeys {
    const val timingBar = "timing_bar"
    const val flappy = "flappy"
    const val tetris = "tetris"
    const val crossy = "crossy"
    const val hill = "hill"
    const val tank = "tank"
    const val gomoku = "gomoku"
    const val chess = "chess"
    const val tetrisDuel = "tetris_duel"
    const val crossyDuel = "crossy_duel"
    const val reversi = "reversi"
    const val alkkagi = "alkkagi"
    const val rummy = "rummy"
    const val mahjong = "mahjong"
    const val yut = "yut"
    const val tug = "tug"
    const val hillDuel = "hill_duel"
    const val bumpSoccer = "bump_soccer"
    /** 아잉 탱크 1:1(12-18 · 탱크 서버 초안이 `game_switch_keys()` 끝에 더한다 — 혼자 판 `tank` 와 따로 · 맥 · 아이폰 `GameSwitchKey.tankDuel`). */
    const val tankDuel = "tank_duel"
    /**
     * 혼자 언덕 드라이브 **묘기 코스**(12-19 · 대표 #d_I46mw2DgbD4Q) — 12-25 까지의 혼자 언덕이 보던 키다(지금은 [hillHead]).
     * `hill` 줄은 옛 맥 0.4.7~0.4.9(고전 코스) 숨김 전용으로 계속 꺼져 있다. 서버 `game__off('hill')` 이 이 줄로 판정한다
     * (`.claude/games-fb-1212/hill/server-1218/draft/20261219160000_hill_stunt_switch.sql` · 맥 · 아이폰 `GameSwitchKey.hillStunt`).
     */
    const val hillStunt = "hill_stunt"
    /**
     * 산타 보스전(12-21 · 대표 #d_DsRR0MIxBrlY — 기간 행사). 서버 `game_switch_keys()` 21번째(`santa_boss_event.sql` ③ · 맥 · 아이폰 `GameSwitchKey.santaBoss`).
     * 꺼지면 미션 화면 '크리스마스 이벤트' 의 산타 줄이 사라지고 `event_boss_start` 가 `game_off`(시작한 판의 잡기는 인정 — rules `SantaBossEvent`).
     */
    const val santaBoss = "santa_boss"
    /**
     * 혼자 언덕 드라이브 **머리가 땅에 닿을 때만 끝나는 판**(12-25 · 대표 #d_SirxW9zVBNVU) — 새 앱의 혼자 언덕은 이 키를 본다([forMiniGame]).
     * `hill_stunt` 줄은 착지 각으로도 끝나던 앞 앱(맥 0.4.10~0.4.13 · 아이폰 1.0.28~1.0.32 · 안드로이드 18~22)을 숨기는 데만 남아 계속 꺼 둔다.
     * 서버가 앱 판 번호를 보고 어느 줄로 판정할지 가른다(맥 · 아이폰 `GameSwitchKey.hillHead`).
     */
    const val hillHead = "hill_head"

    /** 계약 §2 차례(혼자 여섯 → 1:1 → 여럿 → 뒤에 더한 것). */
    val all: List<String> = listOf(
        timingBar, flappy, tetris, crossy, hill, tank,
        gomoku, chess, tetrisDuel, crossyDuel, reversi, alkkagi,
        rummy, mahjong, yut, tug, hillDuel, bumpSoccer, tankDuel, hillStunt, santaBoss, hillHead,
    )

    /** 혼자 게임 원값(`minigame_start_round(p_game)` 글자) → 스위치 키: 그대로, 단 언덕 `hill` → [hillHead](12-25). */
    fun forMiniGame(raw: String): String = if (raw == hill) hillHead else raw

    /** 폰 게임 허브 칸 id → 키: `.duel` → `_duel`, 나머지 그대로(tetris.duel → tetris_duel · hill.duel → hill_duel) · 혼자 언덕 칸 `hill` → [hillHead]. */
    fun forHubID(id: String): String = forMiniGame(id).replace(".duel", "_duel")

    /** 대기방 게임 이름(선 글자) → 키(계약 §2 `game__room_key()` — `tetris` → `tetris_duel`, 나머지 같은 글자). */
    fun forRoomGame(wire: String): String = if (wire == "tetris") tetrisDuel else wire
}

/** 안내 한 줄(맥 · 아이폰과 같은 글자 — 계약 §5). */
object GameSwitchText {
    const val off = "지금은 쉬는 중인 게임이에요"

    /** 서버가 꺼진 게임의 새 판 · 신청 · 수락 · 대기방 · 여럿 방을 거절할 때 주는 status(계약 §4). */
    const val status = "game_off"
}

/**
 * `rpc/game_switches`(anon · 인자 없음) 답 `{"v":1,"off":[…],"keys":[…]}` — 칸마다 너그럽게(없으면 빈 목록 · `v` 가 2 이상이어도 `off` 만 읽음).
 * [offKeys] 는 앱이 아는 키만 남긴다(모르는 키 무시).
 */
@Serializable
data class GameSwitchesResponse(
    @SerialName("v") val version: Int? = null,
    @SerialName("off") val off: List<String>? = null,
    @SerialName("keys") val keys: List<String>? = null,
) {
    val offKeys: Set<String> get() = (off ?: emptyList()).filter { it in GameSwitchKeys.all }.toSet()
}
