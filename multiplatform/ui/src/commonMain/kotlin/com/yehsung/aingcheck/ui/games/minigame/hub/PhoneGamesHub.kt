// 원본(값): .claude/mobile-design-1207/spec/GAMES-HUB.md §1 · §3 · §4 · COMPONENTS C01 · C02 · C11 · C21 — 새 디자인 1단계 게임 고르기(폰 전용).
//
// 머리(제목 + 루비 알약) → 진행 중 내 대결 띠(있을 때만) → 무리 셋(혼자 · 1:1 대결 · 여럿이) 머리 + 옆으로 넘기는 한 줄. 무리 머리를 누르면 3열 격자.
// 목록 · 칸 폭 · 딱지 차례 · 글은 두 폰이 같이 쓰는 GamesHubCatalog 한 벌이다. 판단(…EntryBlock · 받은 신청 수 · 전적 · 그룹 잠그기)은 옛 카드와 같은 스토어
// 값을 그대로 읽고 자리만 옮긴다(클라 게이트는 짝 — 딥링크 쪽은 GamesStore.routeStep). Windows 는 옛 GamesHubScreen 을 그대로 쓴다(v1 동결).
package com.yehsung.aingcheck.ui.games.minigame.hub

import com.yehsung.aingcheck.core.foundation.ship.shipsBumpSoccer
import com.yehsung.aingcheck.core.foundation.ship.shipsSoloTank
import androidx.compose.ui.semantics.testTag
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.core.wire.games.AlkkagiPlayerWire
import com.yehsung.aingcheck.core.wire.games.AlkkagiMatchPhase
import com.yehsung.aingcheck.core.stores.games.GamesLiveOpponent
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.snapping.SnapPosition
import androidx.compose.foundation.gestures.snapping.rememberSnapFlingBehavior
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.rules.minigame.tank.TankGroupBlock
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.rules.minigame.tank.TankScoreText
import com.yehsung.aingcheck.core.stores.games.GamesDestination
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.games.GamesText
import com.yehsung.aingcheck.core.stores.rummy.pendingIncomingInviteCount
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.ui.components.CharacterArt
import com.yehsung.aingcheck.ui.components.RubyBalanceChip
import com.yehsung.aingcheck.ui.components.RubyChipStyle
import com.yehsung.aingcheck.ui.components.RubyIcon
import com.yehsung.aingcheck.ui.components.kit.AingChip
import com.yehsung.aingcheck.ui.components.kit.ChipStyle
import com.yehsung.aingcheck.ui.components.kit.ChipTone
import com.yehsung.aingcheck.ui.components.kit.InfoBand
import com.yehsung.aingcheck.ui.components.kit.ScreenHeader
import com.yehsung.aingcheck.ui.components.kit.SubpageHeader
import com.yehsung.aingcheck.ui.components.kit.Toast
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingMotion
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType
import kotlinx.coroutines.delay

/** 칸 하나 = 목록 칸 + 이 빌드의 입구 + 사실 + 막힘 글(다른 판 두 줄). */
@Immutable
data class PhoneHubTile(
    val entry: GamesHubEntry,
    val destination: GamesDestination,
    val facts: GamesHubTileFacts,
    /** 다른 판 때문에 막혔을 때 토스트 두 줄(GamesBusyText.entryBlockNotice). */
    val busyNotice: String? = null,
    /** 〔B8〕 내 판이면 그 상대(띠 얼굴 · 이름 · 차례). 모르면 null — 띠는 그 게임 그림 + '대결 중'. */
    val opponent: GamesLiveOpponent? = null,
) {
    val state: GamesHubTileState get() = GamesHubTileState.resolve(entry, facts)

    /** 들어가지 못할 때 토스트 · 읽는 힌트. */
    val refusal: String? get() = if (state.opens) null else busyNotice

    /**
     * 칸 딱지 글(아이폰 d38565182 `PhoneHubTile.badgeShort`). 혼자 판 오늘 기록은 게임 점수 글자(언덕 "1,985 m" · 탱크 "13번째 판 · 1:23.4")를 쓴다 —
     * 공용 목록 글([GamesHubText.todayShort])은 'N점' 게임만 맞다. 'N점' 게임은 목록 글 그대로("1위 · 692" / "692점").
     */
    val badgeShort: String?
        get() {
            val badge = state.badge ?: return null
            val unit = unitScore(badge) ?: return badge.short
            return unit.first?.let { "${it}위 · " + unit.second } ?: unit.second
        }

    /** 칸 읽는 말(§1-5): "{전체 이름}, {딱지 긴 말}" — 점수 단위가 'N점' 이 아니면 "오늘 최고 {글자}, {N}위". */
    val spoken: String
        get() {
            val badge = state.badge ?: return entry.fullName
            val unit = unitScore(badge) ?: return GamesHubText.tileSpoken(entry, badge)
            return entry.fullName + ", " + (unit.first?.let { "오늘 최고 ${unit.second}, ${it}위" } ?: "오늘 최고 ${unit.second}")
        }

    /** 점수 단위가 'N점' 이 아닌 혼자 판의 오늘 기록(순위 · 점수 글자). 탱크는 늘 탱크 글자. 그 밖엔 null. */
    private fun unitScore(badge: GamesHubBadge): Pair<Int?, String>? {
        if (badge !is GamesHubBadge.TodayRank) return null
        val text = when (val d = destination) {
            is GamesDestination.MiniGame -> d.kind.scoreText(badge.score).takeIf { it != "${badge.score}점" }
            GamesDestination.Tank -> if (shipsSoloTank()) TankScoreText.score(badge.score) else null
            else -> null
        } ?: return null
        return badge.rank to text
    }
}

/** 게임 고르기 꼬리표(시험 · 계측). 칸은 옛 `games.hub.tile.<id>` 꼴을 잇는다(미니게임 id = rawValue 그대로). */
object PhoneGamesHubTags {
    fun tile(id: String): String = "games.hub.tile.$id"
    fun group(group: GamesHubGroup): String = "games.hub.group.${group.rawValue}"
    fun shelf(group: GamesHubGroup): String = "games.hub.shelf.${group.rawValue}"
    const val BAND: String = "games.hub.band"
    /** 〔B8〕 띠의 상대 얼굴. */
    const val BAND_FACE: String = "games.hub.band.face"
    /** 〔12-23〕 맨 위 산타 보스전 카드. */
    const val SANTA: String = "games.hub.santa"
    const val SANTA_PLAY: String = "games.hub.santa.play"
    const val PRIZE: String = "games.hub.prize"
    const val TOAST: String = "games.hub.toast"
    const val GRID: String = "games.hub.grid"
}

/**
 * 이 빌드에 서는 칸(목록 차례). 입구가 없는 칸 — 스토어 없음(떼어 내기 깃발 · 조립) · 서버 문 닫힘(1:1 언덕) · 폰 조립이 재료를 주지 않은
 * 박치기 축구 · 탱크(데스크톱 · Windows 창) — 은 서지 않고 머리 개수에서도 빠진다. 판돈 꺼짐이면 받은 신청 · 보낸 신청을 세지 않는다(§3-1 끝).
 * 박치기 축구 · 탱크는 옛 허브 카드와 같은 규칙: 다른 판이 흘러도 막지 않고, 그룹 잠금 까닭은 폰 조립이 준다([GamesHubBumpSoccer] · [GamesHubTank]).
 * [today] = 서울 날 수([GamesHubCatalog.seoulDay]) — 주면 `since` 부터 14일 안인 칸에 '새 게임'(B15). null 이면 따지지 않는다.
 * [hidden] = 내린 게임 키(기본 [GamesTakedown.hidden] — 화면은 늘 기본값). 시험만 빈 목록을 넣어 내린 게임 칸의 규칙(딱지 · 입구 · 잠금)을 계속 잰다 —
 * 다시 열 때 그 칸이 그대로 돌아와야 하므로.
 */
fun phoneHubTiles(
    store: GamesStore,
    board: GamesHubBoardFacts,
    bumpSoccer: GamesHubBumpSoccer? = null,
    tank: GamesHubTank? = null,
    today: Int? = null,
    hidden: Set<String> = GamesTakedown.hidden,
    /** 혼자 판만 내린 키(기본 [GamesTakedown.hiddenSolo] — 아잉 탱크 혼자 칸). 1:1 칸은 이 목록으로 안 거른다. */
    hiddenSolo: Set<String> = GamesTakedown.hiddenSolo,
    /** 〔판 15 · 게임 끄고 켜기〕 서버가 꺼 둔 스위치 키(기본 = 앱의 [GameSwitchStore] 값). 내 판이 흐르는 칸은 남긴다. */
    switchedOff: Set<String> = store.context.gameSwitches?.off ?: emptySet(),
): List<PhoneHubTile> = GamesHubCatalog.entries.filterNot { GameBlockKeys.keyOf(it.blockKey) in hidden || (it.group == GamesHubGroup.solo && it.blockKey in hiddenSolo) }.mapNotNull { e ->
    // 〔12-11 내림〕 내린 게임(GamesTakedown — 윷놀이 · 줄다리기)은 칸이 서지 않는다(스토어가 있어도 — 입구 · '새 게임' 딱지 · 머리 개수 모두 빠짐).
    // 〔12-12〕 새 게임 셋(언덕 드라이브 혼자 · 1:1 · 박치기 축구 · 아잉 탱크 — 대표 #d_gyqkKyZxfxXW)도 같은 거르개로 빠진다(칸 blockKey hill · bump_soccer · tank).
    phoneHubTile(store, board, e, bumpSoccer, tank)?.takeUnless { t ->
        // 〔판 15 · 게임 끄고 켜기 — 계약 §5〕 꺼진 게임 칸은 통째로 숨긴다(회색 · 자물쇠 없음). 내 판이 흐르면 끝날 때까지 남긴다 —
        // 칸이 사라지면 '새 게임' 딱지 · 무리 머리 개수 · 진행 중 띠도 함께 따른다. 박치기 축구는 연습까지 숨는다(연습도 같은 칸).
        e.switchKey in switchedOff && !t.facts.mine
    }?.let { t ->
        // 꺼진 윷놀이 칸이 '나온 판' 때문에 남은 것이면 새 초대는 세지 않는다(돌아가는 문만 남는다).
        if (e.id == "yut" && e.switchKey in switchedOff && store.yut?.matchToReturn != null) t.copy(facts = t.facts.copy(incoming = 0)) else t
    }?.let { t ->
        val dated = if (today != null && GamesHubCatalog.isNew(e, today)) t.copy(facts = t.facts.copy(isNew = true)) else t
        // 〔B8〕 내 판이면 상대 · 차례를 붙인다(차례를 아는 게임이 내 차례면 칸 딱지도 '내 차례').
        val rival = if (dated.facts.mine && e.group != GamesHubGroup.multi) hubLiveOpponent(store, e.id) else null
        if (rival == null) dated else dated.copy(opponent = rival, facts = dated.facts.copy(myTurn = rival.myTurn))
    }
}

/**
 * 〔B8〕 진행 중 내 사람 판의 상대 — 칸 id 로 그 게임 스토어에서 읽기만 한다(판정 없음). 판을 아직 안 들었거나(서버가 id 만 말함) 연습 · AI 판 ·
 * 끝난 판 · 이름 없음이면 null. 윷은 두 자리 판만(셋 · 넷이면 null — 띠는 그 게임 그림). 여럿이(큐브 · 마작)는 부르지 않는다.
 */
fun hubLiveOpponent(store: GamesStore, id: String): GamesLiveOpponent? {
    val c = store.context
    fun of(name: String?, userID: String?, avatar: String?, character: String?, myTurn: Boolean = false): GamesLiveOpponent? =
        name?.takeIf { it.isNotBlank() }?.let { GamesLiveOpponent(it, userID?.lowercase(), avatar, character, myTurn) }
    return when (id) {
        "gomoku" -> c.gomoku.liveOpponent
        "chess" -> c.chess.liveOpponent
        "tetris.duel" -> c.tetris.match?.takeIf { !it.isFinished }?.opponent?.let { of(it.displayName, it.id, it.avatarURL, it.characterID) }
        "reversi" -> c.reversi?.match?.takeIf { !it.isFinished && !it.isAI }?.let { m ->
            of(m.opponent.displayName, m.opponent.id, m.opponent.avatarURL, m.opponent.characterID, m.isMyTurn)
        }
        "crossy.duel" -> c.crossyDuel?.match?.takeIf { !it.isFinished }?.opponent?.let { of(it.displayName, it.id, it.avatarURL, it.characterID) }
        "alkkagi" -> c.alkkagi?.let { a ->
            a.state?.takeIf { it.phase != AlkkagiMatchPhase.finished }?.let { s ->
                val p = if (s.myColor == AlkkagiPlayerWire.black) s.white else s.black
                of(p.displayName, p.id, p.avatarURL, p.characterID, a.isMyTurn)
            }
        }
        "yut" -> c.yut?.match?.takeIf { it.isActive && it.mySeat != null }?.let { m ->
            m.seats.orEmpty().filter { it.seatNo != m.mySeat }.singleOrNull()?.user?.let { u -> of(u.displayName, u.userId, u.avatarUrl, u.character, m.isMyTurn) }
        } ?: c.yut?.opponentToReturnTo?.let { of(it.displayName, it.userId, it.avatarUrl, it.character) } // 내가 나온 판 — 서버가 대신 두니 '내 차례'는 안 붙인다
        "tug" -> c.tug?.match?.takeIf { !it.isPractice && !it.isFinished }?.let { of(it.opponentName, it.opponentID, null, it.opponentCharacter) }
        "hill.duel" -> c.hillDuel?.match?.takeIf { !it.isFinished }?.let { of(it.opponentName, it.opponentID, it.opponentAvatarURL, it.opponentCharacter) }
        "bump_soccer" -> store.bumpSoccer?.match?.takeIf { !it.isFinished }?.let { of(it.opponentName, it.opponentID, it.opponentAvatarURL, it.opponentCharacter) }
        "tank.duel" -> c.tankDuel?.match?.takeIf { !it.isFinished }?.let { of(it.opponentName, it.opponentID, it.opponentAvatarURL, it.opponentCharacter) }
        else -> null
    }
}

private fun phoneHubTile(store: GamesStore, board: GamesHubBoardFacts, e: GamesHubEntry, bumpSoccer: GamesHubBumpSoccer?, tank: GamesHubTank?): PhoneHubTile? {
    MiniGameKind.fromRawValue(e.id)?.let { kind ->
        if (kind !in store.miniGames.visibleKinds) return null
        val hub = store.miniGames
        val facts = GamesHubTileFacts(todayRank = hub.myRank(kind), todayScore = hub.myTodayBest(kind)?.toInt())
        return PhoneHubTile(e, GamesDestination.MiniGame(kind), facts)
    }

    fun duel(
        game: GamesBusyGame, destination: GamesDestination, block: GamesBusyGame?, mine: Boolean, incoming: Int,
        outgoing: Boolean = false, wins: Int = 0, losses: Int = 0, draws: Int = 0,
    ): PhoneHubTile {
        val facts = GamesHubTileFacts(
            busyElsewhere = block != null, mine = mine, incoming = incoming, outgoing = outgoing,
            wins = wins, losses = losses, draws = draws,
        )
        return PhoneHubTile(e, destination, facts, busyNotice = GamesBusyText.entryBlockNotice(block, game))
    }

    return when (e.id) {
        "gomoku" -> board.gomokuRecord.let { r ->
            duel(
                GamesBusyGame.gomoku, GamesDestination.Gomoku, store.gomokuEntryBlock, store.hasLiveGomokuMatch, store.gomokuIncomingCount,
                board.gomokuHasOutgoing, r?.wins?.toInt() ?: 0, r?.losses?.toInt() ?: 0, r?.draws?.toInt() ?: 0,
            )
        }
        "chess" -> board.chessRecord.let { r ->
            duel(
                GamesBusyGame.chess, GamesDestination.Chess, store.chessEntryBlock, store.hasLiveChessMatch, if (board.chessHasIncoming) 1 else 0,
                board.chessHasOutgoing, r?.wins?.toInt() ?: 0, r?.losses?.toInt() ?: 0, r?.draws?.toInt() ?: 0,
            )
        }
        "tetris.duel" -> store.tetris.let { t ->
            val r = t.record
            duel(
                GamesBusyGame.tetris, GamesDestination.TetrisDuel, store.tetrisEntryBlock, store.hasLiveTetrisMatch,
                if (t.duelsEnabled && t.visibleIncoming != null) 1 else 0, t.duelsEnabled && t.outgoing != null, r?.wins ?: 0, r?.losses ?: 0, r?.draws ?: 0,
            )
        }
        "crossy.duel" -> store.crossyDuel?.let {
            duel(GamesBusyGame.crossyDuel, GamesDestination.CrossyDuel, store.crossyDuelEntryBlock, store.hasLiveCrossyDuelMatch, if (it.duelsEnabled) it.visibleIncomingInvites.size else 0)
        }
        "alkkagi" -> store.alkkagi?.let {
            duel(GamesBusyGame.alkkagi, GamesDestination.Alkkagi, store.alkkagiEntryBlock, store.hasLiveAlkkagiMatch, if (it.duelsEnabled) it.visibleIncomingInvites.size else 0)
        }
        "reversi" -> store.reversi?.let { rv ->
            val r = rv.record
            duel(
                GamesBusyGame.reversi, GamesDestination.Reversi, store.reversiEntryBlock, store.hasLiveReversiMatch, rv.visibleIncomingInvites.size,
                rv.outgoing != null, r?.wins ?: 0, r?.losses ?: 0, r?.draws ?: 0,
            )
        }
        "yut" -> store.yut?.let { duel(GamesBusyGame.yut, GamesDestination.Yut, store.yutEntryBlock, store.hasLiveYutMatch, it.visibleInvites.size) }
        "tug" -> store.tug?.let {
            duel(GamesBusyGame.tug, GamesDestination.Tug, store.tugEntryBlock, store.hasLiveTugMatch, if (it.duelsEnabled) it.visibleInvites.size else 0)
        }
        "hill.duel" -> store.hillDuel?.takeIf { store.hillDuelEntryVisible }?.let {
            duel(GamesBusyGame.hillDuel, GamesDestination.HillDuel, store.hillDuelEntryBlock, store.hasLiveHillDuelMatch, if (it.duelsEnabled) it.visibleInvites.size else 0)
        }
        "rummy" -> store.context.rummy?.let {
            duel(GamesBusyGame.rummy, GamesDestination.Rummy, store.rummyEntryBlock, store.hasLiveRummyMatch, it.pendingIncomingInviteCount)
        }
        "mahjong" -> store.mahjong?.let {
            duel(GamesBusyGame.mahjong, GamesDestination.Mahjong, store.mahjongEntryBlock, store.hasLiveMahjongSeat, if (it.duelsEnabled) it.visibleInvites.size else 0)
        }
        // 박치기 축구(12-06): 연습 판은 서버 없이 늘 열린다 · 1:1 받은 신청 · 대국 중은 서버 문이 열렸을 때만(옛 카드 칩과 같은 규칙).
        "bump_soccer" -> if (!shipsBumpSoccer()) null else bumpSoccer?.let {
            val door = store.bumpSoccerEntryVisible
            val facts = GamesHubTileFacts(
                mine = door && store.hasLiveBumpSoccerMatch,
                incoming = if (door) store.bumpSoccer?.visibleInvites?.size ?: 0 else 0,
            )
            PhoneHubTile(e, GamesDestination.BumpSoccer, facts)
        }
        // 아잉 탱크 1:1(12-18 · 아이폰 GamesHubTiles "tank.duel") — 다른 1:1 과 같이 다른 판이 흐르면 막는다. 서버 문이 열렸을 때만 서고,
        // 서버 스위치 `tank_duel` 이 꺼지면 위 거르개가 칸을 숨긴다(내 판이 흐르면 남긴다).
        "tank.duel" -> store.tankDuel?.takeIf { store.tankDuelEntryVisible }?.let {
            duel(GamesBusyGame.tankDuel, GamesDestination.TankDuel, store.tankDuelEntryBlock, store.hasLiveTankDuelMatch, it.visibleInvites.size, it.outgoing != null)
        }
        // 아잉 탱크(12-07): 혼자 판 · 오늘 순위표 내 줄이 있으면 기록 딱지('1위 · 13번째 판 · 1:23.4' — 아이폰과 같은 칸 글).
        "tank" -> if (!shipsSoloTank()) null else tank?.let { t ->
            PhoneHubTile(e, GamesDestination.Tank, GamesHubTileFacts(todayRank = t.todayRank(), todayScore = t.todayBest()))
        }
        else -> null
    }
}

/** 자정(서울) 상금까지 남은 분. 서울은 서머타임이 없다(UTC+9 고정). */
fun prizeMinutesLeft(now: SwiftDate): Int {
    val seoul = (now.timeIntervalSince1970.toLong() + 9 * 3600).mod(86_400L)
    return ((86_400L - seoul) / 60).toInt()
}

/** 상금 줄 읽는 말(§4 상금): "자정에 1·2·3등에게 루비 20·10·5, N시간 남음". */
fun prizeSpoken(minutesLeft: Int): String = GamesMiniGameText.prizeCaption + ", " + GamesHubText.prizeRemaining(minutesLeft)

/**
 * 게임 탭 첫 화면(새 디자인). [onOpenGroup] 은 무리 전체 화면(셸 목적지 — core GamesDestination 은 건드리지 않는다).
 * [contentBottom] 은 마지막 줄 아래 여백(탭 막대 자리 + 24 — 셸이 준다).
 */
@Composable
fun PhoneGamesHub(
    store: GamesStore,
    facts: GamesHubBoardFacts,
    now: () -> SwiftDate,
    onOpen: (GamesDestination) -> Unit,
    onOpenGroup: (GamesHubGroup) -> Unit,
    onOpenShop: () -> Unit,
    modifier: Modifier = Modifier,
    contentBottom: Dp = 24.dp,
    bumpSoccer: GamesHubBumpSoccer? = null,
    tank: GamesHubTank? = null,
    santa: GamesHubSanta? = null,
) {
    LaunchedEffect(store) { store.hubDidAppear() }
    // 켜 둔 채 자정을 넘기면 오늘 순위를 다시 받는다.
    LaunchedEffect(store) { store.miniGames.keepTodayBoards() }
    // 〔12-23〕 산타 상태는 앱이 앞에 올 때 이미 읽는다 — 그때 못 읽었을 때만 여기서 한 번(되풀이해 묻지 않는다).
    LaunchedEffect(Unit) { santa?.readIfUnknown?.invoke() }
    val fingers = remember { HubFingers() }
    val scroll = rememberScrollState()
    val santaRow = rememberSettledSantaRow(santa?.row?.invoke(), busy = fingers.down || scroll.isScrollInProgress)
    // 〔12-12 내림〕 내린 게임(탱크)이면 칸이 없으니 오늘 순위도 받지 않는다(셸도 재료를 주지 않지만 화면이 한 번 더 막는다).
    LaunchedEffect(tank) { if (shipsSoloTank() && !GamesTakedown.hidesSolo(TankGroupBlock.key)) tank?.refresh?.invoke() }
    HubArtLoad()
    val colors = AingTheme.colors
    val tiles = phoneHubTiles(store, facts, bumpSoccer, tank, today = GamesHubCatalog.seoulDay(now().timeIntervalSince1970))
    val toast = rememberHubToast(store, takesSwitchedOffNotice = true)
    Box(modifier.fillMaxSize().background(colors.background).then(if (santa != null) Modifier.trackHubFingers(fingers) else Modifier)) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val large = LocalDensity.current.fontScale >= GamesHubLayout.largeTextFontScale
            val tileWidth = GamesHubLayout.shelfTileWidth(maxWidth.value.toInt(), large).dp
            Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(bottom = contentBottom)) {
                ScreenHeader(GamesText.tabTitle) {
                    RubyBalanceChip(store.rubyBalance, rememberRubyArt(20f), style = RubyChipStyle.Header, onClick = onOpenShop, liquid = true)
                }
                val live = tiles.firstOrNull { it.facts.mine && it.entry.group != GamesHubGroup.solo }
                if (live != null) LiveBand(live, Modifier.padding(top = 2.dp)) { onOpen(live.destination) }
                if (santa != null && santaRow != null) {
                    // 손을 뗄 때까지 남겨 둔 카드를 눌렀어도, 그 사이 꺼졌으면 열지 않는다.
                    GamesHubSantaCard(santaRow, Modifier.padding(top = if (live != null) GamesHubLayout.tileSpacing.dp else 2.dp)) { if (santa.row() != null) santa.open() }
                }
                for (group in GamesHubGroup.entries) {
                    val row = GamesHubTileState.ordered(tiles.filter { it.entry.group == group }) { it.state }
                    if (row.isEmpty()) continue
                    GroupHeader(group, row.size, now, Modifier.padding(top = 10.dp)) { onOpenGroup(group) }
                    Shelf(group, row, tileWidth, large, onOpen = { onOpen(it.destination) }, onRefused = toast::show)
                }
            }
        }
        HubToastHost(toast, Modifier.align(Alignment.BottomCenter).padding(bottom = contentBottom))
    }
}

/** 무리 전체 화면(무리 머리를 누름 — §1-8): 머리줄(뒤로 + 무리 이름) · '혼자'만 상금 한 줄 · 3열(큰 글자 2열) 격자. */
@Composable
fun PhoneGamesHubGroupScreen(
    store: GamesStore,
    facts: GamesHubBoardFacts,
    group: GamesHubGroup,
    now: () -> SwiftDate,
    onOpen: (GamesDestination) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    contentBottom: Dp = 24.dp,
    bumpSoccer: GamesHubBumpSoccer? = null,
    tank: GamesHubTank? = null,
) {
    LaunchedEffect(store) { store.miniGames.keepTodayBoards() }
    HubArtLoad()
    val colors = AingTheme.colors
    val today = GamesHubCatalog.seoulDay(now().timeIntervalSince1970)
    val tiles = GamesHubTileState.ordered(phoneHubTiles(store, facts, bumpSoccer, tank, today).filter { it.entry.group == group }) { it.state }
    val toast = rememberHubToast(store)
    Box(modifier.fillMaxSize().background(colors.background)) {
        Column(Modifier.fillMaxSize()) {
            SubpageHeader(group.title, onBack = onBack)
            if (group == GamesHubGroup.solo) {
                PrizeLine(now, Modifier.padding(start = GamesHubLayout.titleMargin.dp, end = GamesHubLayout.titleMargin.dp, bottom = 12.dp))
            }
            BoxWithConstraints(Modifier.fillMaxSize()) {
                val large = LocalDensity.current.fontScale >= GamesHubLayout.largeTextFontScale
                val cell = GamesHubLayout.gridTileWidth(maxWidth.value.toInt(), large).dp
                LazyVerticalGrid(
                    columns = GridCells.Fixed(GamesHubLayout.gridColumns(large)),
                    modifier = Modifier.fillMaxSize().testTag(PhoneGamesHubTags.GRID),
                    contentPadding = PaddingValues(start = GamesHubLayout.sideMargin.dp, end = GamesHubLayout.sideMargin.dp, top = 4.dp, bottom = contentBottom),
                    horizontalArrangement = Arrangement.spacedBy(GamesHubLayout.tileSpacing.dp),
                    verticalArrangement = Arrangement.spacedBy(GamesHubLayout.gridRowSpacing.dp),
                ) {
                    items(tiles, key = { it.entry.id }) { tile ->
                        GamesHubTile(tile, cell, large, onOpen = { onOpen(tile.destination) }, onRefused = toast::show)
                    }
                }
            }
        }
        HubToastHost(toast, Modifier.align(Alignment.BottomCenter).padding(bottom = contentBottom))
    }
}

// MARK: 무리 머리 · 줄

@Composable
private fun GroupHeader(group: GamesHubGroup, count: Int, now: () -> SwiftDate, modifier: Modifier, onClick: () -> Unit) {
    val colors = AingTheme.colors
    // 겉 자리는 24 그대로, 누름만 44 — 위 10 · 아래 2 를 여백에서 빼고 줄을 44 로 둔다(GAMES-HUB §1-1 #3).
    Row(
        modifier.fillMaxWidth().padding(start = GamesHubLayout.titleMargin.dp, end = GamesHubLayout.titleMargin.dp, bottom = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.heightIn(min = 44.dp)
                .clickable(role = Role.Button, onClickLabel = GamesHubText.groupHint(group), onClick = onClick)
                // 꼬리표는 의미 지우기보다 앞(바깥)에 — 뒤에 두면 clearAndSetSemantics 가 꼬리표까지 지워 시험 · 계측이 머리를 못 찾는다(칸과 같은 규칙).
                .testTag(PhoneGamesHubTags.group(group))
                .clearAndSetSemantics {
                    contentDescription = GamesHubText.groupSpoken(group, count)
                    heading()
                    role = Role.Button
                    onClick(label = GamesHubText.groupHint(group)) { onClick(); true }
                },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(group.title, style = AingType.type17Bold, color = colors.label, maxLines = 1)
            Spacer(Modifier.width(6.dp))
            Text("$count", style = AingType.type15, color = colors.label3Text, maxLines = 1)
            Spacer(Modifier.width(4.dp))
            AingIcon(AppIcon.ChevronRight, contentDescription = null, size = 14.dp, tint = colors.label3)
        }
        Spacer(Modifier.weight(1f))
        if (group == GamesHubGroup.solo) PrizeLine(now, Modifier.padding(start = 8.dp))
    }
}

/** 상금: 트로피 14 accent · "상금" · 루비 15 · "20·10·5" · "·" · "N시간 남음". 따로 한 칸으로 읽는다. */
@Composable
private fun PrizeLine(now: () -> SwiftDate, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val minutes = prizeMinutesLeft(now())
    val prizes = GamesMiniGameText.rubyPrizes.joinToString("·")
    Row(
        modifier.clearAndSetSemantics { contentDescription = prizeSpoken(minutes) }.testTag(PhoneGamesHubTags.PRIZE),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(AppIcon.TrophyFill, contentDescription = null, size = 14.dp, tint = colors.accent)
        Spacer(Modifier.width(4.dp))
        Text("상금", style = AingType.type13, color = colors.label2, maxLines = 1)
        RubyIcon(rememberRubyArt(15f), 15.dp, Modifier.padding(start = 3.dp))
        Text(prizes, style = AingType.type13Strong, color = colors.label, maxLines = 1)
        Text(" · ", style = AingType.type13, color = colors.label3Text, maxLines = 1)
        Text(GamesHubText.prizeRemaining(minutes), style = AingType.type13, color = colors.label2, maxLines = 1)
    }
}

@Composable
private fun Shelf(
    group: GamesHubGroup,
    tiles: List<PhoneHubTile>,
    tileWidth: Dp,
    large: Boolean,
    onOpen: (PhoneHubTile) -> Unit,
    onRefused: (String) -> Unit,
) {
    val state = rememberLazyListState()
    BoxWithConstraints(Modifier.fillMaxWidth().padding(top = 12.dp)) {
        val spacing = GamesHubLayout.tileSpacing.dp
        val side = GamesHubLayout.sideMargin.dp
        val fits = side * 2 + tileWidth * tiles.size + spacing * (tiles.size - 1) <= maxWidth
        LazyRow(
            state = state,
            modifier = Modifier.fillMaxWidth().testTag(PhoneGamesHubTags.shelf(group)),
            contentPadding = PaddingValues(horizontal = side),
            horizontalArrangement = Arrangement.spacedBy(spacing),
            flingBehavior = rememberSnapFlingBehavior(state, SnapPosition.Start),
            userScrollEnabled = !fits,
        ) {
            items(tiles, key = { it.entry.id }) { tile -> GamesHubTile(tile, tileWidth, large, onOpen = { onOpen(tile) }, onRefused = onRefused) }
        }
    }
}

// MARK: 칸

/** C01 게임 칸: 정사각 그림(반지름 22 · 테 + 위 빛) + 이름 한 줄(큰 글자 두 줄) + 딱지 하나 · '1:1' 딱지. 눌림 0.96배(공통 눌림의 유일한 예외). */
@Composable
fun GamesHubTile(tile: PhoneHubTile, width: Dp, large: Boolean, onOpen: () -> Unit, onRefused: (String) -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val state = tile.state
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.96f else 1f, tween(120), label = "hubTilePress")
    val refusal = tile.refusal
    val hint = refusal ?: GamesHubText.tileHint
    val act: () -> Unit = { if (refusal == null) onOpen() else onRefused(refusal) }
    val dim = if (state.dimmed) 0.45f else 1f
    Column(
        modifier.width(width)
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clickable(interactionSource = interaction, indication = null, role = Role.Button, onClickLabel = hint, onClick = act)
            // 꼬리표는 의미 지우기보다 앞(바깥)에 — 뒤에 두면 clearAndSetSemantics 가 꼬리표까지 지워 시험 · 계측이 칸을 못 찾는다.
            .testTag(PhoneGamesHubTags.tile(tile.entry.id))
            .clearAndSetSemantics {
                contentDescription = tile.spoken
                role = Role.Button
                onClick(label = hint) { act(); true }
            },
    ) {
        Box(Modifier.size(width)) {
            HubTileArt(tile.entry, width, Modifier.alpha(dim))
            if (tile.entry.variantBadge) DuelBadge(Modifier.align(Alignment.TopEnd).padding(GamesHubLayout.badgeInset.dp))
            state.badge?.let { TileBadge(it, tile.badgeShort ?: it.short, Modifier.align(Alignment.BottomStart).padding(GamesHubLayout.badgeInset.dp)) }
        }
        Text(
            tile.entry.tileName,
            style = AingType.type15,
            color = colors.label,
            maxLines = if (large) 2 else 1,
            minLines = if (large) 2 else 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(start = 4.dp, end = 4.dp, top = GamesHubLayout.nameGap.dp).alpha(dim),
        )
    }
}

/**
 * 칸 그림(〔B9〕 GAMES-HUB §6-4 C): 받은 그림([LocalGamesHubArt]) → 앱 안 예비 `files/art/hub-<artKey>.webp` → `backdrop` 단색. 1:1 판은 좌우 뒤집기.
 * 받은 그림은 앱 안 그림 위에 겹쳐 150ms 로 나타난다(받기 전 · 받은 것이 없으면 겹 없음 — 지금 화면 그대로).
 */
@Composable
private fun HubTileArt(entry: GamesHubEntry, size: Dp, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(GamesHubLayout.tileRadius.dp)
    val bundled = rememberHubArt(entry.artKey)
    val received = LocalGamesHubArt.current?.get(entry.artKey)
    val flip = Modifier.fillMaxSize().graphicsLayer { if (entry.variantBadge) scaleX = -1f }
    Box(modifier.size(size).clip(shape).background(Color(0xFF000000 or entry.backdrop)).glassEdge(shape)) {
        if (bundled != null) Image(bundled, contentDescription = null, contentScale = ContentScale.Crop, modifier = flip)
        Crossfade(received, animationSpec = AingMotion.fade(AingMotion.SHORT_MS), label = "hubArt") { image ->
            if (image != null) Image(image, contentDescription = null, contentScale = ContentScale.Crop, modifier = flip)
        }
    }
}

/**
 * 〔3단계 · 인계 stage3-4-1211 §1-8〕 게임 동그라미 그림(GameThumb): 그 게임 칸 그림(받은 그림 → 앱 안 예비 → 단색)을 원으로 자른다. 순위 탭 미니게임 칩 줄.
 * 칸 그림과 같은 그림을 쓴다 — 그림을 바꾸면 이 동그라미도 함께 바뀐다. 말은 없다(옆 글자가 게임 이름을 말한다).
 */
@Composable
fun GameThumb(entryID: String, size: Dp, modifier: Modifier = Modifier) {
    val entry = GamesHubCatalog.entry(entryID)
    if (entry == null) {
        Box(modifier.size(size).clip(CircleShape).background(AingTheme.colors.fill))
        return
    }
    val bundled = rememberHubArt(entry.artKey)
    val received = LocalGamesHubArt.current?.get(entry.artKey)
    Box(modifier.size(size).clip(CircleShape).background(Color(0xFF000000 or entry.backdrop))) {
        val image = received ?: bundled
        if (image != null) Image(image, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    }
}

/**
 * 〔새 디자인 4단계 · 로비 그림 띠(B11f)〕 칸 그림 정사각 — 칸 그림과 같은 순서(받은 그림 → 앱 안 예비 · 1:1 판 좌우 뒤집기).
 * 바탕 단색 · 테 · 자르기는 부르는 쪽([com.yehsung.aingcheck.ui.games.GamesLobbyHero])이 한다. 말은 없다.
 */
@Composable
fun GamesHubEntryArt(entry: GamesHubEntry, modifier: Modifier = Modifier) {
    val bundled = rememberHubArt(entry.artKey)
    val received = LocalGamesHubArt.current?.get(entry.artKey)
    val flip = Modifier.fillMaxSize().graphicsLayer { if (entry.variantBadge) scaleX = -1f }
    Box(modifier) {
        if (bundled != null) Image(bundled, contentDescription = null, contentScale = ContentScale.Crop, modifier = flip)
        Crossfade(received, animationSpec = AingMotion.fade(AingMotion.SHORT_MS), label = "lobbyHeroArt") { image ->
            if (image != null) Image(image, contentDescription = null, contentScale = ContentScale.Crop, modifier = flip)
        }
    }
}

/** 〔B9〕 게임 고르기 · 무리 격자가 뜰 때 캐시를 올리고 실행에 한 번 서버 그림을 묻는다(저장소가 없으면 아무것도 안 한다). */
@Composable
private fun HubArtLoad() {
    val art = LocalGamesHubArt.current ?: return
    LaunchedEffect(art) {
        art.prepare()
        art.refreshIfNeeded()
    }
}

/** 앱 안 예비 그림 경로(GAMES-HUB §6-3 — 이름 `hub-<artKey>.webp`). */
fun hubArtPath(artKey: String): String = "files/art/hub-$artKey.webp"

@Composable
private fun rememberHubArt(artKey: String): ImageBitmap? {
    val path = hubArtPath(artKey)
    val art by produceState<ImageBitmap?>(null, path) { value = CharacterArt.decode(path) }
    return art
}

/** '1:1' 딱지: 오른쪽 위 · 높이 22 · 안쪽 8 · 11/700 흰 · glassChip 캡슐 + 흰 14% 테. */
@Composable
private fun DuelBadge(modifier: Modifier) {
    val colors = AingTheme.colors
    Box(
        modifier.height(22.dp).clip(CircleShape).background(colors.glassChip).glassEdge(CircleShape).padding(horizontal = 8.dp),
        contentAlignment = Alignment.Center,
    ) { Text(GamesHubText.duelBadge, style = AingType.type11, color = Color.White, maxLines = 1) }
}

/**
 * 상태 딱지(§1-3): 왼쪽 아래 · 최소 24 · 12/600 흰 · 할 일은 라벤더(accentOnGlass) 글 + 점 6 하나(점은 [AingChip] 이 그린다) · 여럿이 인원은 사람 기호.
 * 12-11: 여기서도 점을 하나 더 그려 '● ● 내 차례'로 겹쳐 보였다(아이폰은 점 하나 — 인계 ios-to-android-1211 대조 중 발견).
 */
@Composable
internal fun TileBadge(badge: GamesHubBadge, text: String, modifier: Modifier = Modifier) {
    AingChip(
        text,
        modifier,
        style = ChipStyle.Overlay,
        tone = if (badge.isTodo) ChipTone.Accent else ChipTone.Neutral,
        icon = if (badge is GamesHubBadge.Players) AppIcon.PersonFill else null,
    )
}

// MARK: 띠 · 토스트

/**
 * 진행 중 내 대결 띠(§1-9 · C21). 〔B8〕 상대를 알면 상대 얼굴 32(사진 우선 — 얼굴 규칙 #d_ZyQZSTg31DEm) + "{칸 이름}" + "{상대}과/와 대결 중"
 * · 내 차례면 끝에 점 + '내 차례'(accent). 상대를 모르면(판을 아직 안 들었음) · 여럿이는 그 게임 그림 32 + "대결 중"/"방에 있어요". 누르면 그 판.
 */
@Composable
private fun LiveBand(tile: PhoneHubTile, modifier: Modifier, onClick: () -> Unit) {
    val multi = tile.entry.group == GamesHubGroup.multi
    val rival = tile.opponent?.takeIf { !multi }
    val detail = when {
        multi -> GamesHubText.inRoom
        rival != null -> GamesHubText.bandVersus(rival.name)
        else -> GamesHubText.inMatch
    }
    val myTurn = rival?.myTurn == true
    InfoBand(
        title = tile.entry.tileName,
        modifier = modifier.padding(horizontal = GamesHubLayout.sideMargin.dp)
            .semantics(mergeDescendants = true) {
                contentDescription = listOfNotNull(tile.entry.fullName, detail, GamesHubText.myTurn.takeIf { myTurn }).joinToString(", ")
            }
            .testTag(PhoneGamesHubTags.BAND),
        detail = detail,
        trailingText = GamesHubText.myTurn.takeIf { myTurn },
        trailingDot = myTurn,
        onClick = onClick,
        leading = {
            if (rival != null) {
                // 이름은 띠 읽는 말에 이미 있다 — 얼굴의 읽는 말은 지운다(꼬리표만 남김).
                PersonAvatar(rival.name, rival.userID, url = rival.avatarURL, size = 32.dp, modifier = Modifier.clearAndSetSemantics { testTag = PhoneGamesHubTags.BAND_FACE }, characterHint = rival.characterID)
            } else {
                Box(Modifier.size(32.dp).clip(RoundedCornerShape(10.dp))) { HubTileArt(tile.entry, 32.dp) }
            }
        },
    )
}

class HubToastState {
    var text: String? by mutableStateOf(null)
        private set
    var serial: Int by mutableStateOf(0)
        private set

    fun show(text: String) {
        this.text = text
        serial++
    }

    fun clear() {
        text = null
    }
}

@Composable
private fun rememberHubToast(store: GamesStore, takesSwitchedOffNotice: Boolean = false): HubToastState {
    val toast = remember { HubToastState() }
    // 〔판 15 · 게임 끄고 켜기〕 꺼진 게임 링크를 첫 화면에 세웠으면 한 번 말한다(GamesStore.routeStep — "지금은 쉬는 중인 게임이에요").
    // 첫 화면만 받는다 — 무리 목록이 떠 있을 때 링크가 오면 목록이 사라지며 그 한 줄을 먼저 가져가 첫 화면에 안 떴다(에뮬레이터 12-12).
    val switchedOff = store.switchedOffNotice.takeIf { takesSwitchedOffNotice }
    LaunchedEffect(switchedOff) {
        if (switchedOff != null) {
            toast.show(switchedOff)
            store.consumeSwitchedOffNotice()
        }
    }
    return toast
}

/** 막힌 칸 · 쉬는 게임 링크 토스트 3초(아이폰 토스트 C21 과 같은 길이 — 모바일 디자인 12-12). */
@Composable
private fun HubToastHost(state: HubToastState, modifier: Modifier) {
    val text = state.text ?: return
    LaunchedEffect(state.serial) {
        delay(3_000)
        state.clear()
    }
    Toast(text, modifier.padding(horizontal = GamesHubLayout.sideMargin.dp, vertical = 12.dp).testTag(PhoneGamesHubTags.TOAST))
}
