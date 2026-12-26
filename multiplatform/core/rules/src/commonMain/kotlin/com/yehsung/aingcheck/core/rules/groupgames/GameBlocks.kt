// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md(v2 · 12-11) · 인계 CHANGE-1211-같은-그룹끼리만.md §1 · §5 · §6
// 〔판 14 · GGL v2〕 그룹장 · 부그룹장이 고른 게임을 **그 그룹 사람끼리** 1:1 · 대기방 · 방에서 함께 할 수 없게 한다.
// 혼자 · 컴퓨터 상대 · 그 그룹 밖 사람과 · 관전 · 일일 미션 · 그룹 순위는 막지 않는다. 막힘은 상대와의 쌍 판정이라 서버만 안다
// (거절 `game_blocked` · 로비 `users[].game_blocked`) — 앱은 입구를 미리 잠그지 않고, 거절 글에 어느 그룹인지만 붙인다.
// 근거: 대표 #d_7cormrLxxfAD "막은 그룹 사람끼리만 못 하게 바꾸기" · #d_HrSigZXx2cNw "추천대로 만들되, 세 판을 늦춰 새 규칙까지 넣기".
// 앞 결정 '늘 잠그기'(#d_kB9uzStygEhX) · 미션 잠금(#d_LzkrZT0yEu8U)은 이 규칙이 대신한다.
// 글자 · 규칙은 맥 · 아이폰 공용 코어 e9d01af77(GroupGameBlocks.swift)과 같다 — 바꾸면 세 기기를 같이 바꾼다.
package com.yehsung.aingcheck.core.rules.groupgames

import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer

/**
 * 막을 수 있는 게임 키(정본은 서버 `team_game_block_keys()`). **영문 고정 · 이름 바꾸기 금지 · 새 게임은 끝에 더한다.**
 * v2 는 **함께 하는 판(1:1 · 방)이 있는 게임만** 고른다 — 혼자뿐인 타이밍 바 · 플래피 · 탱크는 서버가 정규화에서 빼고 앱은 모르는 키로 무시한다.
 * [ordered] 차례가 서버가 돌려주는 차례이고 설정 화면 체크 줄 차례다.
 */
object GameBlockKeys {
    const val all = "all"
    const val tetris = "tetris"
    const val crossy = "crossy"
    const val gomoku = "gomoku"
    const val chess = "chess"
    const val reversi = "reversi"
    const val alkkagi = "alkkagi"
    const val rummy = "rummy"
    const val mahjong = "mahjong"
    const val yut = "yut"
    const val tug = "tug"
    const val hill = "hill"
    const val bumpSoccer = "bump_soccer"

    /** 아잉 탱크(1:1 판 이름 `tank_duel` → 키 `tank` — 서버 `team_game_block_key_of`). 서버 쌍 키 목록 끝(탱크 1:1 서버 초안 §7 · 맥 `GameBlockKey.tank`). */
    const val tank = "tank"

    /** 막을 수 있는 키의 차례(함께 하는 판이 있는 열셋). 내는 앱에 없는 게임의 키도 **그대로 든다** — 모르는 키로 버리면 저장할 때 다른 기기에서 막아 둔 것이 풀린다. */
    private val orderedKeys: List<String> = listOf(
        tetris, crossy, gomoku, chess, reversi, alkkagi, rummy, mahjong, yut, tug, hill, bumpSoccer, tank,
    )

    /** 키 · 이름(세 기기 같은 글자). 이 앱에 없는 게임은 이름이 빈 글이다(그 줄은 어디에도 서지 않는다 — [GamesTakedown]). */
    val ordered: List<Pair<String, String>> get() = orderedKeys.map { it to (name(it) ?: "") }

    /** 키 → 이름(모르는 키 = null — 옛 판 · 혼자뿐인 게임 · 다음에 더해질 게임은 무시한다. 이 앱에 없는 게임의 이름도 null). */
    fun name(key: String): String? = when (key) {
        tetris -> "테트리스"
        crossy -> "길건너 아잉이"
        gomoku -> "오목"
        chess -> "체스"
        reversi -> "아잉 뒤집기"
        alkkagi -> "알까기"
        rummy -> "아잉 큐브"
        mahjong -> "마작"
        yut -> "아잉 윷놀이"
        tug -> "아잉 줄다리기"
        hill -> "언덕 드라이브"
        bumpSoccer -> if (shipsBumpSoccer()) "박치기 축구" else null
        tank -> "아잉 탱크"
        else -> null
    }

    /** 판 · 방 이름 → 키: 앞의 `daily_` 와 끝의 `_duel` 을 뗀다(`daily_tetris_duel` → `tetris`, `crossy_duel` → `crossy`). */
    fun keyOf(name: String): String = name.removePrefix("daily_").removeSuffix("_duel")

    /** 한 그룹의 `game_blocks` 가 이 게임을 막는가(`all` 포함 — 앞으로 더해질 게임까지). 칸이 없으면(꺼짐 · 옛 서버) 거짓. */
    fun covers(keys: List<String>?, game: String): Boolean {
        val shown = normalized(keys)
        return all in shown || keyOf(game) in shown
    }

    /**
     * 서버 값을 화면 값으로: `all` 이 있으면 `["all"]` 하나(서버도 그렇게 바꾼다), 아니면 아는 키만 · 겹침 하나로 · 차례대로.
     * null · 빈 배열 = 빈 목록(막힘 없음). 설정 저장에 보낼 값도 이 모양이다.
     */
    fun normalized(keys: List<String>?): List<String> {
        if (keys.isNullOrEmpty()) return emptyList()
        if (all in keys) return listOf(all)
        val set = keys.toSet()
        return orderedKeys.filter { it in set }
    }
}

/** 세 기기 같은 글자(v2 — 대표 카드 #d_HrSigZXx2cNw 의 글 그대로 + CHANGE 파일 §6). 글자를 바꾸면 세 기기를 같이 바꾼다. */
object GameBlockText {
    /**
     * 서버 `game_blocked` — 같은 그룹 사람끼리라 이 게임을 함께 할 수 없다. 그룹 이름을 모를 때(그 키를 막은 내 그룹이 둘 이상 · 이름 가림 ·
     * 아직 그룹 목록을 못 읽음)의 글이자 스토어 글표가 `game_blocked` 에 주는 글 — 고리([com.yehsung.aingcheck.core.stores.games.GameBlockHook])가
     * 이름 붙은 글로 바꾼다.
     */
    const val blockedFallback = "같은 그룹 사람끼리는 할 수 없는 게임이에요"

    /** 옛 이름 `target_game_blocked`(v2 서버는 보내지 않는다 — 쌍 판정이라 '누가 막혔나'가 없다). 와도 같은 글. */
    const val targetBlocked = blockedFallback

    /** 로비 사람 줄 — 나와 같은 그룹이라 이 게임을 함께 할 수 없는 사람(서버 `game_blocked` 가 보는 사람 기준 · 그룹 이름 없음). */
    const val lobbyUserBlocked = "이 게임 못 함"

    /** 뒤집기 로비 아래 풀이 한 줄. */
    const val reversiLobbyLegend = "이 게임 못 함 · 같은 그룹이라 이 게임을 함께 할 수 없는 사람이에요"

    /** 그룹 설정 칸 제목 · 모두 막기 · 안내. */
    const val settingsTitle = "막은 게임"
    const val settingsAll = "모두 막기"
    const val settingsAllDetail = "앞으로 더해질 게임까지 막아요"
    const val settingsLeaderNote = "고른 게임은 이 그룹 사람끼리 1:1 · 대기방에서 함께 할 수 없어요. 혼자 · 컴퓨터 상대 · 다른 사람과는 할 수 있어요. 하던 판은 끝까지 해요."
    const val settingsMemberNote = "그룹장 · 부그룹장이 고른 게임은 이 그룹 사람끼리 할 수 없어요."
    const val settingsNone = "막은 게임이 없어요"
    const val settingsAllOn = "모든 게임을 막아 두었어요"
    const val settingsSave = "막은 게임 저장"
    const val saved = "막은 게임을 저장했어요"
    /** 서버 `invalid`(스위치가 그사이 꺼졌거나 모르는 키) — 값은 그대로다. 권한 거절 · 망 실패는 그룹 설정 다른 칸과 같은 글. */
    const val saveFailed = "막은 게임을 저장하지 못했어요 · 잠시 뒤 다시 해 주세요"

    /**
     * 같은 그룹 사람끼리 막힌 까닭 한 줄(거절 · 받은 신청 · 방). [teamNames] = 이 게임을 막은 **내** 그룹들(내가 든 차례 · null = 가림).
     *  - 한 그룹 · 이름 있음: "○○ 그룹 사람끼리는 할 수 없는 게임이에요"(이름이 이미 '그룹'으로 끝나면 "○○ 사람끼리는 …")
     *  - 둘 이상(상대와 함께 든 그룹이 어느 것인지 앱은 모른다) · 이름 가림 · 없음: [blockedFallback]
     */
    fun pairReason(teamNames: List<String?>): String {
        val name = teamNames.singleOrNull()?.trim()?.takeIf { it.isNotEmpty() } ?: return blockedFallback
        val subject = if (name.endsWith("그룹")) name else "$name 그룹"
        return "$subject 사람끼리는 할 수 없는 게임이에요"
    }

    /**
     * 가입 전 한 줄(미리보기 · 가입 요청 · 공개 목록 · 로그인 전 코드). 아는 키만 차례대로: "오목·체스는 이 그룹 사람끼리 할 수 없어요"(가운뎃점 붙여 씀) ·
     * 넷 이상이면 셋 + "외 N개" · `all` 이면 "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요". 막힘 없음 · 모르는 키뿐이면 null(줄을 그리지 않는다).
     * 〔12-12 조사〕 끝 이름의 끝 글자에 받침이 있으면 '은'(오목은 · 마작은), 없으면 '는'(체스는 · 언덕 드라이브는). "외 N개는" 은 늘 '는'.
     */
    fun preJoinLine(keys: List<String>?): String? {
        val shown = GameBlockKeys.normalized(keys)
        if (shown.isEmpty()) return null
        if (shown == listOf(GameBlockKeys.all)) return "이 그룹 사람끼리는 모든 게임을 함께 할 수 없어요"
        // 〔12-11 내림〕 내린 게임(GamesTakedown)은 이름을 말하지 않는다 — 그것만 막은 그룹이면 줄이 없다.
        val names = shown.filterNot { GamesTakedown.hides(it) }.mapNotNull { GameBlockKeys.name(it) }
        if (names.isEmpty()) return null
        val head = names.take(3).joinToString("·")
        return if (names.size <= 3) "$head${topicParticle(head)} 이 그룹 사람끼리 할 수 없어요" else "$head 외 ${names.size - 3}개는 이 그룹 사람끼리 할 수 없어요"
    }

    /**
     * 주제 조사 '은/는' — 공용 코어 Swift `KoreanParticle.topic`(4b7a1e182)과 같은 규칙: 끝 글자가 한글 음절이면 받침으로, 아라비아 숫자면 한국어로 읽은
     * 소리로(0 영 · 1 일 · 3 삼 · 6 육 · 7 칠 · 8 팔 = 받침 → '은'), 그 밖(로마자 · 기호 · 빈 글)은 '는'. 앞뒤 빈칸은 떼고 본다.
     */
    internal fun topicParticle(word: String): String {
        val last = word.trim().lastOrNull() ?: return "는"
        val hasFinal = when (last.code) {
            in 0xAC00..0xD7A3 -> (last.code - 0xAC00) % 28 != 0
            in 0x30..0x39 -> last in "013678"
            else -> false
        }
        return if (hasFinal) "은" else "는"
    }
}

/**
 * 내가 든 그룹들이 막은 게임(스위치 ∧ `team_mine.teams[].game_blocks`) — 거절 글에 **어느 그룹**인지 붙이는 데만 쓴다.
 * v2 에서 막힘은 상대와의 쌍 판정이라 서버만 안다(거절 · 로비 `game_blocked`) — 이 값으로 입구를 미리 잠그지 않는다.
 */
class GameBlocks private constructor(groups: List<Group>) {
    /** 내 그룹 하나(이름 null = 가림). [keys] 는 [GameBlockKeys.normalized] 한 값. */
    class Group(val name: String?, keys: List<String>?) {
        val keys: List<String> = GameBlockKeys.normalized(keys)

        override fun equals(other: Any?): Boolean = other is Group && other.name == name && other.keys == keys
        override fun hashCode(): Int = 31 * (name?.hashCode() ?: 0) + keys.hashCode()
        override fun toString(): String = "Group($name, $keys)"
    }

    /** 무엇이든 막은 내 그룹(내가 든 차례). */
    val groups: List<Group> = groups.filter { it.keys.isNotEmpty() }

    /** 무엇이든 막은 내 그룹이 있나. */
    val any: Boolean get() = groups.isNotEmpty()

    /** 이 게임(키 — 판 · 방 이름이면 [GameBlockKeys.keyOf] 로 접는다)을 막은 내 그룹들의 이름(null = 가림). 빈 목록 = 막은 그룹 없음. */
    fun blockingGroupNames(game: String): List<String?> = groups.filter { GameBlockKeys.covers(it.keys, game) }.map { it.name }

    /** 같은 그룹 사람끼리 막힌 까닭(서버 `game_blocked` 를 받은 뒤의 글). 막은 내 그룹이 없으면(앱이 아직 모름) 이름 없는 글. */
    fun pairReason(game: String): String = GameBlockText.pairReason(blockingGroupNames(game))

    override fun equals(other: Any?): Boolean = other is GameBlocks && other.groups == groups
    override fun hashCode(): Int = groups.hashCode()
    override fun toString(): String = "GameBlocks($groups)"

    companion object {
        val none: GameBlocks = GameBlocks(emptyList())

        /** 스위치가 꺼졌으면 늘 [none](서버도 칸을 싣지 않는다). */
        fun of(switchOn: Boolean, groups: List<Group>): GameBlocks = if (switchOn) GameBlocks(groups) else none
    }
}
