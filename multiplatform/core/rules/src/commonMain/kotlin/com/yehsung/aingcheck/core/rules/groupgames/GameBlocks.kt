// 계약: .claude/group-game-limit-1207/CONTRACT-GGL.md §2 · §3-3 · §4-1 · 인계 HANDOFF-그룹-게임-제한.md §1 · §4
// 〔판 14 · 대표 #d_kB9uzStygEhX "고른 게임이 그룹원에게 늘 잠기게 만들기"〕 그룹장 · 부그룹장이 고른 게임을 그 그룹 모든 사람에게 늘 잠근다.
// 세 기기 가운데 안드로이드가 처음 — 아래 글자 · 규칙을 맥 · 아이폰이 옮긴다(인계 .claude/group-game-limit-1207/android-ggl-done.md).
package com.yehsung.aingcheck.core.rules.groupgames

import com.yehsung.aingcheck.core.wire.models.GroupBlockedGame

/**
 * 막을 수 있는 게임 키(CONTRACT-GGL §2 — 정본은 서버 `team_game_block_keys()`). **영문 고정 · 이름 바꾸기 금지 · 새 게임은 끝에 더한다.**
 * [ordered] 차례가 서버가 돌려주는 차례이고 설정 화면 체크 줄 차례다.
 */
object GameBlockKeys {
    const val all = "all"
    const val timingBar = "timing_bar"
    const val flappy = "flappy"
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
    const val tank = "tank"

    /** 키 · 이름(§2 표 그대로 — 세 기기 같은 글자). */
    val ordered: List<Pair<String, String>> = listOf(
        timingBar to "타이밍 바",
        flappy to "플래피 아잉",
        tetris to "테트리스",
        crossy to "길건너 아잉이",
        gomoku to "오목",
        chess to "체스",
        reversi to "아잉 뒤집기",
        alkkagi to "알까기",
        rummy to "아잉 큐브",
        mahjong to "마작",
        yut to "아잉 윷놀이",
        tug to "아잉 줄다리기",
        hill to "언덕 드라이브",
        bumpSoccer to "박치기 축구",
        tank to "탱크",
    )

    private val names: Map<String, String> = ordered.toMap()

    /** 키 → 이름(모르는 키 = null — 옛 판 · 다음에 더해질 게임은 무시한다, §2). */
    fun name(key: String): String? = names[key]

    /** 판 · 방 · 미션 이름 → 키: 앞의 `daily_` 와 끝의 `_duel` 을 뗀다(`daily_tetris_duel` → `tetris`, `crossy_duel` → `crossy`). */
    fun keyOf(name: String): String = name.removePrefix("daily_").removeSuffix("_duel")

    /** 〔§6-2〕 한 그룹의 `game_blocks` 가 이 게임을 막는가(`all` 포함). 칸이 없으면(꺼짐 · 옛 서버) 거짓. */
    fun covers(keys: List<String>?, game: String): Boolean {
        val shown = normalized(keys)
        return all in shown || keyOf(game) in shown
    }

    /**
     * 서버 값을 화면 값으로: `all` 이 있으면 `["all"]` 하나(§2 — 서버도 그렇게 바꾼다), 아니면 아는 키만 · 겹침 하나로 · §2 차례.
     * null · 빈 배열 = 빈 목록(막힘 없음).
     */
    fun normalized(keys: List<String>?): List<String> {
        if (keys.isNullOrEmpty()) return emptyList()
        if (all in keys) return listOf(all)
        val set = keys.toSet()
        return ordered.map { it.first }.filter { it in set }
    }
}

/** 세 기기 같은 글자(안드로이드에서 정한 값 — 맥 · 아이폰이 옮긴다). */
object GameBlockText {
    /** `target_game_blocked` — 상대가 이 게임을 할 수 없다. **그룹 이름 · 까닭을 넣지 않는다**(§4-1). */
    const val targetBlocked = "상대가 이 게임을 할 수 없어요"

    /** 자물쇠 곁 짧은 표(게임 칸 · 대결 카드). */
    const val lockedBadge = "잠김"

    /** 로비 사람 줄 — 이 사람은 이 게임을 못 한다(§6-1 · 그룹 이름 없음). */
    const val lobbyUserBlocked = "이 게임 못 함"

    /** 그룹 설정 칸 제목 · 모두 막기 · 안내. */
    const val settingsTitle = "막은 게임"
    const val settingsAll = "모두 막기"
    const val settingsLeaderNote = "고른 게임은 이 그룹 사람 모두(그룹장 · 부그룹장 포함)가 혼자 · 컴퓨터 상대 · 1:1 · 대기방 · 관전까지 할 수 없어요. 하던 판은 끝까지 해요."
    const val settingsMemberNote = "그룹장 · 부그룹장이 고른 게임은 이 그룹에 있는 동안 할 수 없어요."
    const val settingsNone = "막은 게임이 없어요"
    const val settingsAllOn = "모든 게임을 막아 두었어요"

    /** 〔§6-2〕 순위 그룹 칩이 고른 그룹이 미니게임을 모두 막았을 때 순위 자리 한 줄. */
    const val rankingAllBlocked = "이 그룹은 모든 게임을 막아 두어 순위가 없어요"
    const val settingsAllDetail = "앞으로 더해질 게임까지 막아요"
    const val settingsSave = "막은 게임 저장"
    const val saved = "막은 게임을 저장했어요"
    /** 서버 `invalid`(스위치가 그사이 꺼졌거나 모르는 키) — 값은 그대로다. 권한 거절 · 망 실패는 그룹 설정 다른 칸과 같은 글. */
    const val saveFailed = "막은 게임을 저장하지 못했어요 · 잠시 뒤 다시 해 주세요"

    /**
     * 내게 걸린 막힘의 까닭 한 줄(`game_blocked` · 자물쇠 · 미션 줄 — §3-3 · §4-1). [teamNames] 는 `blocked_games` 의 그 키 줄(내가 든 차례 ·
     * null = 운영자가 이름을 가린 그룹). [groupCount] 는 막은 그룹 수(team_ids 길이 — 이름 칸과 다르면 큰 쪽).
     *  - 한 그룹: "○○ 그룹이 막아 둔 게임이에요"(이름이 이미 '그룹'으로 끝나면 "○○이 …" — '그룹 그룹' 겹침을 피함)
     *  - 둘 이상: 첫 이름 + "외 N곳" — "○○ 그룹 외 1곳이 막아 둔 게임이에요"
     *  - 이름을 모두 모름(가림): "내 그룹이 …" · 둘 이상이면 "내 그룹 N곳이 …"
     */
    fun reason(teamNames: List<String?>, groupCount: Int = teamNames.size): String {
        val count = maxOf(groupCount, teamNames.size, 1)
        val first = teamNames.firstNotNullOfOrNull { it?.trim()?.takeIf { n -> n.isNotEmpty() } }
            ?: return if (count == 1) "내 그룹이 막아 둔 게임이에요" else "내 그룹 ${count}곳이 막아 둔 게임이에요"
        val subject = if (first.endsWith("그룹")) first else "$first 그룹"
        return if (count == 1) "${subject}이 막아 둔 게임이에요" else "$subject 외 ${count - 1}곳이 막아 둔 게임이에요"
    }

    /** 내 앱이 아직 막힘을 모를 때 서버 `game_blocked` 를 받으면(그룹 이름은 다시 읽은 뒤에야 안다). */
    const val blockedFallback = "내 그룹이 막아 둔 게임이에요"

    /**
     * 가입 전 한 줄(미리보기 · 가입 요청 · 공개 목록 — 인계 §1 '가입 전'). 아는 키만 §2 차례로: "오목·체스 게임을 막아 둔 그룹이에요" ·
     * 넷 이상이면 셋 + "외 N개" · `all` 이면 "모든 게임을 막아 둔 그룹이에요". 막힘 없음 · 모르는 키뿐이면 null(줄을 그리지 않는다).
     */
    fun preJoinLine(keys: List<String>?): String? {
        val shown = GameBlockKeys.normalized(keys)
        if (shown.isEmpty()) return null
        if (shown == listOf(GameBlockKeys.all)) return "모든 게임을 막아 둔 그룹이에요"
        // 〔12-11 내림〕 내린 게임(GamesTakedown)은 이름을 말하지 않는다 — 그것만 막은 그룹이면 줄이 없다.
        val names = shown.filterNot { GamesTakedown.hides(it) }.mapNotNull { GameBlockKeys.name(it) }
        if (names.isEmpty()) return null
        val head = names.take(3).joinToString("·")
        return if (names.size <= 3) "$head 게임을 막아 둔 그룹이에요" else "$head 외 ${names.size - 3}개 게임을 막아 둔 그룹이에요"
    }
}

/**
 * 내게 걸린 막힘(스위치 ∧ `team_mine.blocked_games`) — **모든 게임 입구가 이 값 하나를 같이 읽는다**(§3-3 · 그룹마다 다시 세지 않는다).
 * 컴퓨터 상대 · 연습처럼 서버를 거치지 않는 판은 이 값으로만 막을 수 있다.
 */
class GameBlocks private constructor(private val byKey: Map<String, GroupBlockedGame>) {
    /** 막힌 키가 하나라도 있나. */
    val any: Boolean get() = byKey.isNotEmpty()

    /** 이 게임(키 — 판 · 방 · 미션 이름이면 [GameBlockKeys.keyOf] 로 접어 넣는다)이 막혔나. */
    fun isBlocked(key: String): Boolean = GameBlockKeys.keyOf(key) in byKey

    /** 막혔으면 까닭 한 줄, 아니면 null. */
    fun reason(key: String): String? = byKey[GameBlockKeys.keyOf(key)]?.let { GameBlockText.reason(it.teamNames, it.teamIds.size) }

    override fun equals(other: Any?): Boolean = other is GameBlocks && other.byKey == byKey
    override fun hashCode(): Int = byKey.hashCode()
    override fun toString(): String = "GameBlocks(${byKey.keys})"

    companion object {
        val none: GameBlocks = GameBlocks(emptyMap())

        /** 스위치가 꺼졌으면 늘 [none](서버도 칸을 싣지 않는다 — §1). 같은 키가 둘 오면 앞의 것. */
        fun of(switchOn: Boolean, rows: List<GroupBlockedGame>?): GameBlocks {
            if (!switchOn || rows.isNullOrEmpty()) return none
            val map = LinkedHashMap<String, GroupBlockedGame>()
            for (row in rows) if (row.key.isNotEmpty() && row.key !in map) map[row.key] = row
            return if (map.isEmpty()) none else GameBlocks(map)
        }
    }
}
