// 원본: Sources/CheckMobileKit/Games/GamesHubCatalog.swift(같은 커밋 — 두 폰이 나눠 쓰는 커밋, HANDOFF §0-2 ②)
//
// 게임 고르기(새 디자인 1단계) — 두 폰이 같이 도는 게임 목록 한 벌 · 칸 폭 공식 · 딱지 우선순위 · 칸 글.
// 정본: .claude/mobile-design-1207/spec/GAMES-HUB.md §1-2 · §2 · §3-1 · §4. `GamesHubCatalogSwiftContractTest` 가 Swift 원문을 읽어
// 칸마다(id · 차례 · 무리 · 이름 · 그림 · 바탕 · 막힘 키 · 인원)와 글 상수를 대조한다 — 한쪽만 바꾸면 빨강(두 파일과 대조 맵을 한 커밋에).
// 입구 · 스토어 · 화면은 기기마다(칸 id 로 잇는다). 이 파일은 Compose 를 쓰지 않는다.
package com.yehsung.aingcheck.ui.games.minigame.hub

import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import kotlin.math.floor

/** 무리(GAMES-HUB §2-1 `group`). 차례 = 화면 차례(혼자 → 1:1 대결 → 여럿이). */
enum class GamesHubGroup(val rawValue: String) {
    solo("solo"),
    duel("duel"),
    multi("multi"),
    ;

    /** 무리 머리 이름. */
    val title: String
        get() = when (this) {
            solo -> GamesHubText.groupSolo
            duel -> GamesHubText.groupDuel
            multi -> GamesHubText.groupMulti
        }
}

/** 게임 칸 하나(GAMES-HUB §2-1). 입구 · 한 사람 한 판 값 · 보이는 조건은 기기 코드가 [id] 로 잇는다. */
data class GamesHubEntry(
    /** 칸 id — 목록 안에서 하나뿐(`tetris.duel` 처럼 판 갈래를 붙인다). */
    val id: String,
    val group: GamesHubGroup,
    /** 칸 이름(§2-3 — '1:1' 앞머리 없음 · 띄어쓰기 빼고 7음절 이하). */
    val tileName: String,
    /** TalkBack · 토스트 · 로비 제목 — 지금 글자 그대로. */
    val fullName: String,
    /** '1:1' 딱지 + 그림 좌우 뒤집기(같은 게임이 '혼자'에도 있을 때만). */
    val variantBadge: Boolean,
    /** 그림 이름 — Storage `game-art/hub/<artKey>.webp` · 앱 안 `hub-<artKey>.webp`. */
    val artKey: String,
    /** 그림 오기 전 · 실패 때 칠하는 단색 0xRRGGBB(§6-2 '지금 그림 동안' — 그림 바탕 실측). */
    val backdrop: Long,
    /** 그룹 게임 잠그기 키(그룹 제한 인계 §2 — 영문 고정, core `GameBlockKeys`). */
    val blockKey: String,
    /** 여럿이 인원 글(딱지 · 읽는 말). 혼자 · 1:1 은 null. */
    val players: String?,
    /** 〔B15〕 처음 낸 날 'YYYY-MM-DD'(서울) — 그날부터 [GamesHubCatalog.newGameDays]일 동안 '새 게임' 딱지. 옛 게임은 null. */
    val since: String? = null,
) {
    /**
     * 〔판 15 · 게임 끄고 켜기〕 스위치 키(계약 §2) — 칸 id 의 `.duel` → `_duel`, 나머지 그대로. 19칸 = 19키(12-18 tank_duel).
     * 그룹 잠그기 [blockKey] 와 다르다(1:1 테트리스 · 길건너 · 언덕의 blockKey 는 혼자 하기와 같은 글자 — 스위치는 따로 끈다).
     */
    val switchKey: String get() = com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.forHubID(id)
}

object GamesHubCatalog {
    /** 19칸(서로 다른 게임 15 — 〔12-18〕 아잉 탱크 1:1 `tank.duel` 을 더했다(아이폰과 같은 줄 · since 는 출시 날로 맞춘다). 혼자 `tank` 칸은 `GamesTakedown.hiddenSolo` 가 숨긴다). 배열 차례가 곧 무리 안 기본 차례(출시 순 — 1:1 앞 여섯은 시안 차례). */
    val entries: List<GamesHubEntry> = makeEntries()

    /** 목록 한 벌(시험은 내는 앱의 모양에서 다시 불러 잰다). 이 앱에 없는 게임은 목록에도 없다. */
    internal fun makeEntries(): List<GamesHubEntry> = listOfNotNull(
        GamesHubEntry(id = "timing_bar", group = GamesHubGroup.solo, tileName = "타이밍 바", fullName = "타이밍 바", variantBadge = false, artKey = "timing", backdrop = 0x18294B, blockKey = "timing_bar", players = null, since = null),
        GamesHubEntry(id = "flappy", group = GamesHubGroup.solo, tileName = "플래피 아잉", fullName = "플래피 아잉", variantBadge = false, artKey = "flappy", backdrop = 0x2C7077, blockKey = "flappy", players = null, since = null),
        GamesHubEntry(id = "tetris", group = GamesHubGroup.solo, tileName = "테트리스", fullName = "테트리스", variantBadge = false, artKey = "tetris", backdrop = 0x282F68, blockKey = "tetris", players = null, since = null),
        GamesHubEntry(id = "crossy", group = GamesHubGroup.solo, tileName = "길건너 아잉이", fullName = "길건너 아잉이", variantBadge = false, artKey = "crossy", backdrop = 0x2E4C1F, blockKey = "crossy", players = null, since = null),
        GamesHubEntry(id = "hill", group = GamesHubGroup.solo, tileName = "언덕 드라이브", fullName = "아잉 언덕 드라이브", variantBadge = false, artKey = "hill", backdrop = 0x3F4B1E, blockKey = "hill", players = null, since = "2026-12-11"),
        GamesHubEntry(id = "tank", group = GamesHubGroup.solo, tileName = "아잉 탱크", fullName = "아잉 탱크", variantBadge = false, artKey = "tank", backdrop = 0x5B4027, blockKey = "tank", players = null, since = "2026-12-11"),
        GamesHubEntry(id = "gomoku", group = GamesHubGroup.duel, tileName = "오목", fullName = "1:1 오목", variantBadge = false, artKey = "gomoku", backdrop = 0x875126, blockKey = "gomoku", players = null, since = null),
        GamesHubEntry(id = "chess", group = GamesHubGroup.duel, tileName = "체스", fullName = "1:1 체스", variantBadge = false, artKey = "chess", backdrop = 0x40291A, blockKey = "chess", players = null, since = null),
        GamesHubEntry(id = "tetris.duel", group = GamesHubGroup.duel, tileName = "테트리스", fullName = "1:1 테트리스", variantBadge = true, artKey = "tetris", backdrop = 0x282F68, blockKey = "tetris", players = null, since = null),
        GamesHubEntry(id = "crossy.duel", group = GamesHubGroup.duel, tileName = "길건너 아잉이", fullName = "1:1 길건너", variantBadge = true, artKey = "crossy", backdrop = 0x2E4C1F, blockKey = "crossy", players = null, since = null),
        GamesHubEntry(id = "alkkagi", group = GamesHubGroup.duel, tileName = "알까기", fullName = "1:1 알까기", variantBadge = false, artKey = "alkkagi", backdrop = 0x325079, blockKey = "alkkagi", players = null, since = null),
        GamesHubEntry(id = "reversi", group = GamesHubGroup.duel, tileName = "아잉 뒤집기", fullName = "아잉 뒤집기", variantBadge = false, artKey = "reversi", backdrop = 0x234A36, blockKey = "reversi", players = null, since = null),
        GamesHubEntry(id = "yut", group = GamesHubGroup.duel, tileName = "아잉 윷놀이", fullName = "아잉 윷놀이", variantBadge = false, artKey = "yut", backdrop = 0x524420, blockKey = "yut", players = null, since = "2026-12-11"),
        GamesHubEntry(id = "tug", group = GamesHubGroup.duel, tileName = "아잉 줄다리기", fullName = "아잉 줄다리기", variantBadge = false, artKey = "tug", backdrop = 0x224D49, blockKey = "tug", players = null, since = "2026-12-11"),
        GamesHubEntry(id = "hill.duel", group = GamesHubGroup.duel, tileName = "언덕 드라이브", fullName = "1:1 언덕 드라이브", variantBadge = true, artKey = "hill", backdrop = 0x3F4B1E, blockKey = "hill", players = null, since = "2026-12-11"),
        if (shipsBumpSoccer()) GamesHubEntry(id = "bump_soccer", group = GamesHubGroup.duel, tileName = "박치기 축구", fullName = "아잉 박치기 축구", variantBadge = false, artKey = "bump_soccer", backdrop = 0x234D28, blockKey = "bump_soccer", players = null, since = "2026-12-11") else null,
        GamesHubEntry(id = "tank.duel", group = GamesHubGroup.duel, tileName = "아잉 탱크", fullName = "아잉 탱크", variantBadge = true, artKey = "tank", backdrop = 0x5B4027, blockKey = "tank", players = null, since = "2026-12-18"),
        GamesHubEntry(id = "rummy", group = GamesHubGroup.multi, tileName = "아잉 큐브", fullName = "아잉 큐브", variantBadge = false, artKey = "rummy", backdrop = 0x50244F, blockKey = "rummy", players = "2~4명", since = null),
        GamesHubEntry(id = "mahjong", group = GamesHubGroup.multi, tileName = "아잉 마작", fullName = "아잉 마작", variantBadge = false, artKey = "mahjong", backdrop = 0x216563, blockKey = "mahjong", players = "4명", since = null),
    )

    fun entry(id: String): GamesHubEntry? = entries.firstOrNull { it.id == id }

    fun entries(group: GamesHubGroup): List<GamesHubEntry> = entries.filter { it.group == group }

    /** 〔B15 · 정함 12-08 #d_9hEwOpsxynWy〕 '새 게임' 딱지를 다는 날 수 — `since` 날이 1일째, 15일째부터 없다. */
    const val newGameDays: Int = 14

    /** 'YYYY-MM-DD' → 1970-01-01 부터 날 수(시간대 없는 달력 셈). 꼴이 틀리면 null. */
    fun dayNumber(ymd: String): Int? {
        val p = ymd.split("-").mapNotNull { it.toIntOrNull() }
        if (p.size != 3 || p[1] !in 1..12 || p[2] !in 1..31) return null
        val y = if (p[1] <= 2) p[0] - 1 else p[0]
        val era = (if (y >= 0) y else y - 399) / 400
        val yoe = y - era * 400
        val doy = (153 * ((p[1] + 9) % 12) + 2) / 5 + p[2] - 1
        val doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    /** 서울 날짜의 날 수(서울은 서머타임이 없다 — UTC+9 고정). */
    fun seoulDay(epochSeconds: Double): Int = floor((epochSeconds + 9 * 3600) / 86_400).toInt()

    /** 오늘(서울 날 수)이 [entry] 의 `since` 날부터 [newGameDays]일 안인가. */
    fun isNew(entry: GamesHubEntry, today: Int): Boolean {
        val start = entry.since?.let(::dayNumber) ?: return false
        return today - start in 0 until newGameDays
    }
}

/** 자리 값(GAMES-HUB §1-1 · §1-2 · §1-3 · §1-8). 칸 폭은 시안 비율(390 → 128, 셋째 칸 약 73%)을 폭마다 지킨다. */
object GamesHubLayout {
    /** 글줄(제목 · 무리 머리 · 상금) 시작 x. */
    const val titleMargin: Int = 20

    /** 면(띠 · 그림) 시작 x · 줄 양끝 안쪽 여백. */
    const val sideMargin: Int = 16

    /** 줄 칸 사이 · 격자 칸 사이(가로). */
    const val tileSpacing: Int = 12

    /** 무리 화면 격자 줄 사이. */
    const val gridRowSpacing: Int = 20

    /** 그림 반지름(`radius.tile`). */
    const val tileRadius: Int = 22

    /** 그림 아래 이름까지. */
    const val nameGap: Int = 8

    /** 딱지가 그림 가장자리에서 떨어지는 거리(상태 딱지 왼쪽 아래 · '1:1' 딱지 오른쪽 위). */
    const val badgeInset: Int = 8

    /** 큰 글자 기준(안드로이드 fontScale ≥ 1.3 · 아이폰 접근성 크기). */
    const val largeTextFontScale: Double = 1.3

    /** 줄 칸 폭 — 기본 `clamp(floor((W − 40) / 2.73), 116, 148)` · 큰 글자 `clamp(floor((W − 40) / 2.2), 140, 200)`. W = 줄이 놓인 바깥 폭. */
    fun shelfTileWidth(screenWidth: Int, largeText: Boolean): Int {
        val inner = (screenWidth - 40).toDouble()
        return if (largeText) floor(inner / 2.2).toInt().coerceIn(140, 200) else floor(inner / 2.73).toInt().coerceIn(116, 148)
    }

    /** 무리 화면 칸 폭 — 3열 `floor((W − 56) / 3)` · 큰 글자 2열 `floor((W − 44) / 2)`. */
    fun gridTileWidth(screenWidth: Int, largeText: Boolean): Int = if (largeText) (screenWidth - 44) / 2 else (screenWidth - 56) / 3

    fun gridColumns(largeText: Boolean): Int = if (largeText) 2 else 3
}

/** 칸 하나의 사실(기기 스토어가 채운다). 판단 함수(…EntryBlock · 받은 신청 수 · 전적 · 그룹 제한)는 그대로 부르고 값만 넘긴다. */
data class GamesHubTileFacts(
    /** 다른 판 때문에 들어갈 수 없다(B8 — `{game}EntryBlock != null`). */
    val busyElsewhere: Boolean = false,
    /** 진행 중 내 판이 이 칸이다(1:1 = 대결 중 · 여럿이 = 방에 있음). */
    val mine: Boolean = false,
    /** 내 판이고 내 차례다(차례를 아는 게임만). */
    val myTurn: Boolean = false,
    /** 받은 신청(1:1) · 받은 초대(여럿이) 수. 판돈 꺼짐(`duelsEnabled = false`)이면 0 을 넘긴다. */
    val incoming: Int = 0,
    /** 보낸 신청이 답을 기다린다. 판돈 꺼짐이면 false. */
    val outgoing: Boolean = false,
    /** 혼자 — 오늘 순위표 내 줄(순위 null = 순위 밖, 점수만). */
    val todayRank: Int? = null,
    val todayScore: Int? = null,
    /** 1:1 — 내 전적(0판이면 딱지 없음). */
    val wins: Int = 0,
    val losses: Int = 0,
    val draws: Int = 0,
    /** 〔B15〕 `since` 부터 14일 안([GamesHubCatalog.isNew]). */
    val isNew: Boolean = false,
)

/** 칸 딱지(칸마다 하나만 — §3-1). */
sealed interface GamesHubBadge {
    data object MyTurn : GamesHubBadge
    data object InMatch : GamesHubBadge
    data object InRoom : GamesHubBadge
    data class Incoming(val count: Int) : GamesHubBadge
    data class Invites(val count: Int) : GamesHubBadge
    data object Outgoing : GamesHubBadge
    /** 〔B15〕 '새 게임'(§3-1 7번 — 기록 딱지보다 앞). */
    data object NewGame : GamesHubBadge
    data class TodayRank(val rank: Int?, val score: Int) : GamesHubBadge
    data class Record(val wins: Int, val losses: Int, val draws: Int) : GamesHubBadge
    data class Players(val players: String) : GamesHubBadge

    /** 칸 위 짧은 글. */
    val short: String
        get() = when (this) {
            MyTurn -> GamesHubText.myTurn
            InMatch -> GamesHubText.inMatch
            InRoom -> GamesHubText.inRoom
            is Incoming -> GamesHubText.incomingShort(count)
            is Invites -> GamesHubText.invitesShort(count)
            Outgoing -> GamesHubText.outgoingShort
            NewGame -> GamesHubText.newGame
            is TodayRank -> GamesHubText.todayShort(rank, score)
            is Record -> GamesHubText.recordShort(wins, losses)
            is Players -> players
        }

    /** 읽는 말(TalkBack). */
    val spoken: String
        get() = when (this) {
            MyTurn -> GamesHubText.myTurn
            InMatch -> GamesHubText.inMatch
            InRoom -> GamesHubText.inRoom
            is Incoming -> GamesHubText.incomingSpoken(count)
            is Invites -> GamesHubText.invitesSpoken(count)
            Outgoing -> GamesHubText.outgoingSpoken
            NewGame -> GamesHubText.newGame
            is TodayRank -> GamesHubText.todaySpoken(rank, score)
            is Record -> GamesHubText.recordSpoken(wins, losses, draws)
            is Players -> GamesHubText.playersSpoken(players)
        }

    /** 글을 강조색(라벤더) + 점으로 — 할 일(받은 신청 · 초대 · 내 차례). */
    val isTodo: Boolean get() = this is MyTurn || this is Incoming || this is Invites
}

/** 칸 상태 = 딱지 하나 + 흐림 + 들어갈 수 있는가. */
data class GamesHubTileState(
    val badge: GamesHubBadge?,
    /** 그림 · 이름 불투명도 .45(다른 판으로 막힘). */
    val dimmed: Boolean,
    /** 누르면 들어가는가(막힘이면 토스트만). */
    val opens: Boolean,
) {
    companion object {
        /** §3-1 차례: 다른 판으로 막힘(딱지 없음) → 내 차례 → 내 판 → 받은 신청 · 초대 → 보낸 신청 → 새 게임 → 기록 → 없음. */
        fun resolve(entry: GamesHubEntry, f: GamesHubTileFacts): GamesHubTileState {
            if (f.busyElsewhere && !f.mine) return GamesHubTileState(null, dimmed = true, opens = false)
            val badge: GamesHubBadge? = when {
                f.mine && f.myTurn -> GamesHubBadge.MyTurn
                f.mine -> if (entry.group == GamesHubGroup.multi) GamesHubBadge.InRoom else GamesHubBadge.InMatch
                f.incoming > 0 && entry.group != GamesHubGroup.solo ->
                    if (entry.group == GamesHubGroup.multi) GamesHubBadge.Invites(f.incoming) else GamesHubBadge.Incoming(f.incoming)
                f.outgoing && entry.group == GamesHubGroup.duel -> GamesHubBadge.Outgoing
                f.isNew -> GamesHubBadge.NewGame
                else -> when (entry.group) {
                    GamesHubGroup.solo -> f.todayScore?.let { GamesHubBadge.TodayRank(f.todayRank, it) }
                    GamesHubGroup.duel -> if (f.wins + f.losses + f.draws > 0) GamesHubBadge.Record(f.wins, f.losses, f.draws) else null
                    GamesHubGroup.multi -> entry.players?.let { GamesHubBadge.Players(it) }
                }
            }
            return GamesHubTileState(badge, dimmed = false, opens = true)
        }

        /** 무리 안 차례(§2-4): 받은 신청 · 초대 딱지 칸이 맨 앞 → '새 게임' 딱지 칸(B15) → 나머지 자리 그대로. 각 무더기 안은 목록 차례. */
        fun <T> ordered(items: List<T>, state: (T) -> GamesHubTileState): List<T> {
            val (todo, rest) = items.partition { val b = state(it).badge; b is GamesHubBadge.Incoming || b is GamesHubBadge.Invites }
            val (fresh, others) = rest.partition { state(it).badge == GamesHubBadge.NewGame }
            return todo + fresh + others
        }
    }
}

/** 칸 · 무리 머리 · 띠 글 한곳(GAMES-HUB §4). */
object GamesHubText {
    const val groupSolo: String = "혼자"
    const val groupDuel: String = "1:1 대결"
    const val groupMulti: String = "여럿이"
    const val myTurn: String = "내 차례"
    const val inMatch: String = "대결 중"
    const val inRoom: String = "방에 있어요"
    const val outgoingShort: String = "신청 보냄"
    const val outgoingSpoken: String = "보낸 신청의 답을 기다리고 있어요"
    const val tileHint: String = "열어요"
    const val bandHint: String = "판으로 가요"
    const val duelBadge: String = "1:1"
    const val newGame: String = "새 게임"

    fun incomingShort(n: Int): String = "신청 $n"
    fun incomingSpoken(n: Int): String = "받은 신청 ${n}건"
    fun invitesShort(n: Int): String = "초대 $n"
    fun invitesSpoken(n: Int): String = "받은 초대 ${n}건"

    /** 점수에 자리 구분 쉼표 없음(맥 게임 표기와 같다). */
    fun todayShort(rank: Int?, score: Int): String = rank?.let { "${it}위 · $score" } ?: "${score}점"
    fun todaySpoken(rank: Int?, score: Int): String = rank?.let { "오늘 최고 ${score}점, ${it}위" } ?: "오늘 최고 ${score}점"
    fun recordShort(wins: Int, losses: Int): String = "${wins}승 ${losses}패"
    fun recordSpoken(wins: Int, losses: Int, draws: Int): String = "내 전적 ${wins}승 ${losses}패" + (if (draws > 0) " ${draws}무" else "")
    fun playersSpoken(players: String): String = "${players}이 함께 해요"

    /** 무리 머리 읽는 말 · 힌트. */
    fun groupSpoken(group: GamesHubGroup, count: Int): String = "${group.title}, 게임 ${count}개"
    fun groupHint(group: GamesHubGroup): String = "${group.title} 게임을 모두 봐요"

    /** 칸 읽는 말: "{전체 이름}, {딱지 긴 말}". */
    fun tileSpoken(entry: GamesHubEntry, badge: GamesHubBadge?): String = listOfNotNull(entry.fullName, badge?.spoken).joinToString(", ")

    /** 상금 줄 남은 시간 — 1시간 이상 "N시간 남음", 그 아래 "N분 남음"(1분마다 갱신). */
    fun prizeRemaining(minutes: Int): String = if (minutes >= 60) "${minutes / 60}시간 남음" else "${minutes.coerceAtLeast(0)}분 남음"

    /** 진행 중 내 대결 띠: "{상대}과/와 대결 중"(받침 따라) · 여럿이 "{칸 이름} 방에서 기다리는 중". */
    fun bandVersus(opponent: String): String = "$opponent${withParticle(opponent)} 대결 중"
    fun bandRoom(tileName: String): String = "$tileName 방에서 기다리는 중"

    /** 받침이 있으면 '과', 없거나 한글이 아니면 '와'. */
    internal fun withParticle(word: String): String {
        val last = word.lastOrNull()?.code ?: return "와"
        if (last !in 0xAC00..0xD7A3) return "와"
        return if ((last - 0xAC00) % 28 == 0) "와" else "과"
    }
}
