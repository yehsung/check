// 원본: Sources/check/HillDuelPanel.swift @ bb540cd4(feat/hill-drive-1206 — 맥 1:1 언덕 드라이브 판 화면) — Android
//       짝: 안드로이드 1:1 길건너 화면 `GamesCrossyDuelScreen`(로비 꼴 · 수명 효과 · 막기 문구) · 혼자 언덕 `HillPedals`(페달 줄).
//
// 아잉 언덕 드라이브 1:1 화면 — 로비(받은 신청 · 보낸 신청 · 대기방 · 판돈 · 신청할 사람 · 전적 · 순위)와 판(진행 카드 · 판 그림 · 페달 · 상대 카드 ·
// 기권 · 결과 카드). 판 화면은 맥과 같은 **어두운 창 바탕 · 같은 색 · 같은 글자**(HillDuelPalette · HillDuelNoticeText)다.
// 얼굴 규칙(12-06 #d_ZyQZSTg31DEm): 목록 · 순위 · 받은 신청은 **사진**(PersonAvatar — 사진이 없으면 캐릭터 · 이니셜), 판 무대(진행 막대 점 ·
// 상대 카드 · 유령)는 **캐릭터**.
// 페달 굳음 막기: 페달 줄이 사라지면(DisposableEffect) · 판이 끝나면(enabled 키) · 앱이 멈추면(Route 의 ON_PAUSE) 둘을 놓는다.
// 신고 · 차단 메뉴(⋯)는 없다 — 서버 신고 판 확인이 언덕 1:1 을 아직 모른다(계약 §11 범위 밖). 맥 판 화면도 없다.
package com.yehsung.aingcheck.ui.games.hillduel

import com.yehsung.aingcheck.ui.components.kit.AingButton
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.games.rememberRematchUnlocked
import com.yehsung.aingcheck.ui.games.LocalGamesNewRoundsOff
import com.yehsung.aingcheck.ui.games.GamesRematchTags
import com.yehsung.aingcheck.core.stores.games.requestRematch
import com.yehsung.aingcheck.core.stores.games.DuelRematchRules
import com.yehsung.aingcheck.core.stores.games.rematching
import com.yehsung.aingcheck.ui.components.kit.rankTextScale
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import com.yehsung.aingcheck.ui.games.gomoku.GameConfirmBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.minigame.MiniGameCanvas
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.rules.minigame.hill.HillCourse
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelNoticeText
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelOutcome
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelPhoneText
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelScreen
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelSnapshot
import com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore
import com.yehsung.aingcheck.core.stores.hillduel.acceptsPedals
import com.yehsung.aingcheck.core.stores.hillduel.advanceGhost
import com.yehsung.aingcheck.core.stores.hillduel.catchUpEngine
import com.yehsung.aingcheck.core.stores.hillduel.pedal
import com.yehsung.aingcheck.core.stores.hillduel.releasePedals
import com.yehsung.aingcheck.core.stores.hillduel.snapshot
import com.yehsung.aingcheck.core.wire.character.BuiltInCharacterIds
import com.yehsung.aingcheck.core.wire.games.HillDuelInviteRow
import com.yehsung.aingcheck.core.wire.games.HillDuelUserRow
import com.yehsung.aingcheck.ui.games.duel.DuelRankScopeBar
import com.yehsung.aingcheck.ui.games.gameBlockedDim
import com.yehsung.aingcheck.ui.games.minigame.MiniGameArt
import com.yehsung.aingcheck.ui.games.minigame.MiniGameFrameLoop
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedal
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalLayout
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import com.yehsung.aingcheck.ui.games.minigame.hill.rememberHillTextKit
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.GroupRow
import com.yehsung.aingcheck.ui.games.minigame.kit.InlineNotice
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
import com.yehsung.aingcheck.ui.games.minigame.kit.LoadFailureRow
import com.yehsung.aingcheck.ui.games.minigame.kit.LoadingRow
import com.yehsung.aingcheck.ui.games.minigame.kit.NoticeKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonAvatar
import com.yehsung.aingcheck.ui.games.minigame.kit.PersonName
import com.yehsung.aingcheck.ui.games.minigame.kit.PillButton
import com.yehsung.aingcheck.ui.games.minigame.kit.PillKind
import com.yehsung.aingcheck.ui.games.minigame.kit.PillSize
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionHeader
import com.yehsung.aingcheck.ui.games.minigame.kit.SectionTrailing
import com.yehsung.aingcheck.ui.games.minigame.kit.TNUM
import com.yehsung.aingcheck.ui.games.minigame.kit.rowSubtitleStyle
import com.yehsung.aingcheck.ui.games.minigame.kit.rowTitleStyle
import com.yehsung.aingcheck.ui.screens.session.kit.noticeLineBreak
import com.yehsung.aingcheck.ui.screens.session.kit.rememberCharacterFace
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.withAingLineBreak
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object HillDuelTags {
    const val LOBBY: String = "hillDuel.lobby"
    const val MATCH: String = "hillDuel.match"
    const val CANVAS: String = "hillDuel.canvas"
    const val RESULT: String = "hillDuel.result"
    const val RESIGN: String = "hillDuel.resign"

    /** 기권 확인 창의 [기권하기]. */
    const val RESIGN_CONFIRM: String = "hillDuel.resignConfirm"

    /** 판 중 '앱을 나가면 … 져요' 한 줄(이 기기 판 · 안 끝난 판만). */
    const val LEAVE_WARNING: String = "hillDuel.leaveWarning"
    const val BACK_TO_LOBBY: String = "hillDuel.backToLobby"

    /** 결과 화면의 다시 하기 자리(결과를 보는 동안 온 받은 신청 한 장 — 아이폰 7cc8be12 `rematchInvites`). */
    const val REMATCH: String = "hillDuel.rematch"
    fun challenge(userID: String): String = "hillDuel.challenge.$userID"
    fun accept(matchID: String): String = "hillDuel.accept.$matchID"
    fun decline(matchID: String): String = "hillDuel.decline.$matchID"
    /** 〔판 14〕 받은 신청 카드의 막힘 줄(자물쇠 + 까닭). */
    fun inviteBlocked(matchID: String): String = "hillDuel.inviteBlocked.$matchID"
    fun stake(value: Long): String = "hillDuel.stake.$value"
}

/**
 * 1:1 언덕 화면 — 코어 [HillDuelStore] 의 판 유무로 로비 · 판을 갈아 끼운다. 수명 효과는 **스토어 하나에만** 묶는다(1:1 길건너와 같은 까닭 —
 * 흔들리는 값을 키로 걸면 효과가 다시 서며 DidDisappear 가 돌아 끝난 판이 접힌다).
 * [fixedNow] 는 렌더 시험이 판 시각을 고정하는 손잡이(앱은 늘 null — 단조 시계).
 */
@Composable
fun GamesHillDuelScreen(
    store: GamesStore,
    duel: HillDuelStore,
    myUserID: String?,
    refreshHz: Int,
    art: MiniGameArt,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
    fixedNow: Double? = null,
) {
    DisposableEffect(store) {
        store.hillDuelScreenDidAppear()
        onDispose { store.hillDuelScreenDidDisappear() }
    }
    val colors = AingTheme.colors
    val inMatch = duel.match != null
    Column(modifier.fillMaxSize().background(if (inMatch) HillDuelPalette.window else colors.background)) {
        // 판은 어두운 창(맥 1:1 판과 같은 밤) — 머리 줄 글자 · 뒤로 단추도 어두운 바탕 색으로(밝은 테마 글자색이면 검은 바탕에 묻힌다 · 12-07 에뮬레이터 증거).
        if (inMatch) AingTheme(dark = true) { GamesHeaderBar(HillDuelNoticeText.title, onBack = onBack) } else GamesHeaderBar(HillDuelNoticeText.title, onBack = onBack)
        if (!inMatch) {
            HillDuelLobby(store, duel, myUserID)
        } else {
            GamesHillDuelMatchView(duel, refreshHz, art, Modifier.fillMaxSize().testTag(HillDuelTags.MATCH), fixedNow, games = store)
        }
    }
}

// MARK: - 로비

@Composable
private fun HillDuelLobby(store: GamesStore, duel: HillDuelStore, myUserID: String?) {
    val colors = AingTheme.colors
    val blockedBy = store.hillDuelEntryBlock
    val locked = !duel.doorOpen || duel.updateRequired
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)
            .padding(top = AingDimens.space2, bottom = AingDimens.space6).testTag(HillDuelTags.LOBBY),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        // 로비 맨 위 한 줄은 아이폰 글(12-07 세 기기 글 맞춤 ②) — 한 줄 규칙(같은 길 동시 출발 …)은 게임 탭 카드 부제가 말한다.
        Text(
            HillDuelPhoneText.lobbyCaption, style = MaterialTheme.typography.bodySmall, color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        duel.notice?.let { InlineNotice(it, kind = NoticeKind.Info) }
        GamesBusyText.entryBlockNotice(blockedBy, GamesBusyGame.hillDuel)?.let { InlineNotice(it, kind = NoticeKind.Warning) }
        if (locked) InlineNotice(HillDuelNoticeText.updateRequired, kind = NoticeKind.Error)
        // 받은 신청(문이 닫히면 코어가 빈 목록을 준다 — 규칙 5).
        val incoming = duel.visibleInvites
        if (incoming.isNotEmpty()) {
            SectionHeader(HillDuelNoticeText.incomingHeading, padded = true)
            incoming.forEach { row -> InsetGroup { HillDuelInviteCard(store, duel, row) } }
        }
        duel.outgoing?.let { out ->
            SectionHeader(HillDuelNoticeText.outgoingHeading, padded = true)
            InsetGroup { HillDuelOutgoingRow(duel, out) }
        }
        // 1:1 대기방 — 시간이 흐르는 신청 바로 아래 · 사람 목록 위(다른 1:1 과 같은 자리).
        if (!locked) {
            com.yehsung.aingcheck.ui.games.rooms.GamesDuelRoomsSection(store.context.duelRooms, com.yehsung.aingcheck.core.wire.rooms.DuelRoomGame.hillDuel, messages = store.context.messagesSafety)
        }
        SectionHeader(HillDuelNoticeText.stakeHeading, padded = true)
        HillDuelStakeRow(store, duel)
        Text(
            HillDuelNoticeText.stakeNote, style = MaterialTheme.typography.bodySmall, color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        SectionHeader(DuelGroupText.lobbyTitle(HillDuelNoticeText.peopleHeading, duel.isGroupMode), padded = true)
        InsetGroup { HillDuelUsers(duel, blockedBy, locked) }
        SectionHeader(HillDuelNoticeText.howToHeading, padded = true)
        InsetGroup {
            Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                // 전적 줄은 늘 선다 — 승 수를 모르면 '아직 기록이 없어요'(아이폰 글 · 글 맞춤 ⑤).
                val me = duel.lobby?.me
                Text(
                    HillDuelPhoneText.record(me?.wins, me?.losses, me?.draws, duel.ranking?.me?.rank),
                    style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = TNUM), color = colors.label,
                )
                Text(HillDuelNoticeText.howTo, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                Text("· " + HillDuelNoticeText.controlsLine, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label2)
                Text("· " + HillDuelNoticeText.controlsNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
        }
        HillDuelRankingSection(duel, myUserID)
    }
}

/** 판돈 고르기 줄(맥 `HillDuelChoiceRow` — 서버 목록 · 그룹 모드면 0 '판돈 없이'). 잔액이 모자라는 칸은 흐리다(서버도 막는다). */
@Composable
private fun HillDuelStakeRow(store: GamesStore, duel: HillDuelStore) {
    val colors = AingTheme.colors
    val balance = store.rubyBalance
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        duel.stakes.forEach { stake ->
            val affordable = stake <= 0 || (balance?.let { it >= stake } ?: true)
            val picked = duel.selectedStake == stake
            val shape = RoundedCornerShape(AingDimens.tileRadius)
            Box(
                Modifier.weight(1f).heightIn(min = 48.dp).clip(shape).background(if (picked) colors.accentTint else colors.surface, shape)
                    .then(if (picked) Modifier.border(1.5.dp, colors.accent, shape) else Modifier)
                    .clickable(enabled = affordable && !duel.isWorking, role = Role.Button) { duel.selectedStake = stake }
                    .semantics {
                        contentDescription = DuelGroupText.stakeAccessibility(stake)
                        selected = picked
                    }
                    .testTag(HillDuelTags.stake(stake)),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    HillDuelNoticeText.stake(stake),
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = if (picked) FontWeight.Bold else FontWeight.Medium, fontFeatureSettings = TNUM),
                    color = if (affordable) colors.label else colors.label3Text, maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun HillDuelUsers(duel: HillDuelStore, blockedBy: GamesBusyGame?, locked: Boolean) {
    val colors = AingTheme.colors
    val users = duel.visibleUsers
    if (users.isEmpty()) {
        GroupRow(dividerInset = null) {
            when {
                duel.lobbyLoadFailed -> LoadFailureRow(HillDuelNoticeText.checkConnection) { duel.scope.launch { duel.refreshLobby() } }
                duel.lobby != null -> Text(DuelGroupText.lobbyEmpty(HillDuelNoticeText.noPeople, duel.isGroupMode), style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                else -> LoadingRow(HillDuelPhoneText.loadingUsers)
            }
        }
        return
    }
    users.forEachIndexed { index, user ->
        val id = user.id ?: return@forEachIndexed
        val name = HillDuelNoticeText.displayName(user.displayName)
        val enabled = user.canBeChallenged && blockedBy == null && duel.outgoing == null && !duel.isWorking && !locked
        // 〔판 14 · CONTRACT-GGL §6-1〕 이 게임을 못 하는 사람(`game_blocked`)은 줄째 흐리게 · 부제 '이 게임 못 함' · [신청] 꺼짐(스토어가 맨 뒤로 보낸다).
        GroupRow(Modifier.gameBlockedDim(user.gameBlocked == true), dividerInset = if (index == users.size - 1) null else AingDimens.cardPadding + 36.dp + AingDimens.space3, minHeight = 56.dp) {
            PersonAvatar(name, id, 36.dp, working = user.isWorking == true, url = user.avatarUrl, characterHint = user.character)
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                PersonName(name)
                Text(userTag(user), style = rowSubtitleStyle(), color = colors.label2)
            }
            if (duel.duelsEnabled) {
                PillButton(
                    HillDuelNoticeText.challenge, Modifier.testTag(HillDuelTags.challenge(id)),
                    kind = if (enabled) PillKind.Tinted else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                ) { duel.scope.launch { duel.challenge(id) } }
            }
        }
    }
}

/** 사람 줄 꼬리(맥 `tag(for:)` 순서 그대로) — 막힘 사유가 없으면 '신청할 수 있어요'(아이폰 `userStatus` · 글 맞춤 ④). */
internal fun userTag(user: HillDuelUserRow): String = HillDuelPhoneText.userStatus(user)

/**
 * 받은 신청 한 장(수락 · 거절). 길 판 번호가 이 앱과 다르면 수락 자리에 "앱 업데이트 필요".
 * 글(H1 — 로비 · 결과 화면 다시 하기 자리 같은 카드)은 아이폰 카드 그대로: '구름빵님의 신청' / '판돈 5루비 · 이기면 +5 · 42초 남음'.
 * 판돈 없는 신청은 '판돈 없이 · 42초 남음'(H5 — 다른 대결 게임과 같은 꼴), 만료 시각을 모르면 판돈 글만([InviteDetailText]).
 */
@Composable
private fun HillDuelInviteCard(store: GamesStore, duel: HillDuelStore, row: HillDuelInviteRow) {
    val matchID = row.matchId ?: return
    val stake = row.stake ?: 0
    val name = HillDuelNoticeText.displayName(row.from?.displayName)
    val canAccept = store.hillDuelEntryBlock == null && !duel.isWorking && !duel.updateRequired && duel.doorOpen &&
        (stake <= 0 || (store.rubyBalance?.let { it >= stake } ?: true))
    // 〔판 14 · 그룹 게임 잠그기〕 내 그룹이 언덕을 막았으면(아는 막힘 · 수락 때 서버 거절) 카드에 까닭 한 줄 + [거절]만.
    val blockReason = duel.inviteBlockReason(matchID)
    Column(Modifier.padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            PersonAvatar(name, row.from?.id ?: matchID, 44.dp, url = row.from?.avatarUrl, characterHint = row.from?.character)
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                PersonName(HillDuelNoticeText.incomingFrom(row.from?.displayName))
                InviteDetailText(duel, stake, row.expiresAtMs)
            }
        }
        if (blockReason != null) {
            Row(
                Modifier.testTag(HillDuelTags.inviteBlocked(matchID)).semantics(mergeDescendants = true) { },
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
            ) {
                com.yehsung.aingcheck.ui.icons.AingIcon(com.yehsung.aingcheck.ui.icons.AppIcon.LockFill, contentDescription = null, size = 14.dp, tint = AingTheme.colors.label2)
                Text(blockReason, style = rowSubtitleStyle(), color = AingTheme.colors.label2)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            PillButton(
                HillDuelNoticeText.decline, Modifier.weight(1f).testTag(HillDuelTags.decline(matchID)), kind = PillKind.Gray, fillsWidth = true,
                enabled = !duel.isWorking,
            ) { duel.scope.launch { duel.respond(matchID, accept = false) } }
            if (duel.duelsEnabled && blockReason == null) {
                if (row.matchesThisApp) {
                    PillButton(
                        HillDuelNoticeText.accept, Modifier.weight(1f).testTag(HillDuelTags.accept(matchID)), kind = PillKind.Filled, fillsWidth = true,
                        enabled = canAccept,
                    ) { duel.scope.launch { duel.respond(matchID, accept = true) } }
                } else {
                    Text(HillDuelNoticeText.outdated, Modifier.weight(1f), style = rowSubtitleStyle(), color = AingTheme.colors.label2, textAlign = TextAlign.Center)
                }
            }
        }
    }
}

/**
 * 보낸 신청 한 줄(취소) — '초코칩님의 대답을 기다려요' / '판돈 3루비 · 이기면 +3 · 51초 남음'(판돈 없으면 '판돈 없이 · 51초 남음').
 * 판돈 글은 받은 신청 카드와 같은 한 줄([InviteDetailText] — 12-07 결정 H7 · 아이폰 보낸 신청 줄 꼴. 옛 안드로이드는 '3루비 · 51초 남음').
 */
@Composable
private fun HillDuelOutgoingRow(duel: HillDuelStore, out: HillDuelInviteRow) {
    val colors = AingTheme.colors
    val name = HillDuelNoticeText.displayName(out.to?.displayName)
    GroupRow(dividerInset = null, minHeight = 56.dp) {
        PersonAvatar(name, out.to?.id ?: name, 36.dp, url = out.to?.avatarUrl, characterHint = out.to?.character)
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(HillDuelNoticeText.waitingFor(name), style = rowTitleStyle(), color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
            InviteDetailText(duel, out.stake ?: 0, out.expiresAtMs)
        }
        PillButton(HillDuelNoticeText.cancel, kind = PillKind.Gray, size = PillSize.Sm, enabled = !duel.isWorking) {
            duel.scope.launch { duel.cancelChallenge() }
        }
    }
}

/**
 * 신청 줄 둘째 줄 — 받은 신청 카드(로비 · 결과 화면 다시 하기 자리)와 보낸 신청 줄이 같은 한 줄(코어 [HillDuelNoticeText.inviteDetail] 한 곳 · 아이폰 글):
 * '판돈 5루비 · 이기면 +5 · 42초 남음', 판돈 없으면 '판돈 없이 · 42초 남음'(H5 · H7), 만료 시각을 모르면 판돈 글만.
 * 남은 초는 1초마다(잎만 다시 그린다) · 서버 시각 기준(코어 시계 보정).
 */
@Composable
private fun InviteDetailText(duel: HillDuelStore, stake: Long, expiresAtMs: Double?) {
    fun line(): String = HillDuelNoticeText.inviteDetail(stake, expiresAtMs, duel.estimatedServerNowMs)
    var detail by remember(stake, expiresAtMs) { mutableStateOf(line()) }
    LaunchedEffect(stake, expiresAtMs) {
        if (expiresAtMs == null) return@LaunchedEffect
        while (true) {
            detail = line()
            delay(1000)
        }
    }
    Text(detail, style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = AingTheme.colors.label2)
}

/**
 * 순위(승점 = 승 − 패) — 맥 · 아이폰과 같은 서버(`hill_duel_ranking`). 위 20줄. 범위 막대는 다른 1:1 과 같은 한 벌.
 * 머리 오른쪽 · 줄 끝 '승점 +3' · 불러오는 동안 글은 아이폰 글(12-07 세 기기 글 맞춤 ⑥).
 */
@Composable
private fun HillDuelRankingSection(duel: HillDuelStore, myUserID: String?) {
    val colors = AingTheme.colors
    LaunchedEffect(duel) { duel.loadRanking() }
    SectionHeader(HillDuelNoticeText.rankingHeading, trailing = SectionTrailing.Label(HillDuelPhoneText.rankHelp), padded = true)
    if (DuelRankScopeBar(duel.duelGroup, Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin).padding(bottom = 8.dp)) { duel.loadRanking() }) return
    InsetGroup {
        val rows = duel.ranking?.rows.orEmpty().take(20)
        if (rows.isNotEmpty()) {
            rows.forEachIndexed { index, entry ->
                val id = entry.id ?: ""
                val name = HillDuelNoticeText.displayName(entry.displayName)
                GroupRow(dividerInset = if (index == rows.size - 1) null else AingDimens.cardPadding, minHeight = 48.dp, isHighlighted = id.isNotEmpty() && id.lowercase() == myUserID?.lowercase()) {
                    Text(
                        "${entry.rank ?: index + 1}", style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM),
                        color = colors.label, modifier = Modifier.width(28.dp * rankTextScale().coerceAtLeast(1f)), textAlign = TextAlign.Center, maxLines = 1, softWrap = false,
                    )
                    PersonAvatar(name, id.ifEmpty { name }, 28.dp, url = entry.avatarUrl, characterHint = entry.character)
                    PersonName(name, Modifier.weight(1f))
                    Text(
                        HillDuelPhoneText.points(entry.points ?: 0), style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = TNUM), color = colors.label2,
                    )
                }
            }
        } else {
            GroupRow(dividerInset = null) {
                Text(
                    if (duel.ranking == null && !duel.rankingUnavailable) HillDuelPhoneText.rankLoading else HillDuelNoticeText.rankingEmpty,
                    style = MaterialTheme.typography.bodySmall, color = colors.label2,
                )
            }
        }
    }
}

// MARK: - 판

/**
 * 판 화면(맥 `HillDuelMatchView` — 어두운 창 바탕). 판 루프는 코어가 돌리고(창과 무관 — 0.02초) 이 화면은 프레임마다 엔진 · 유령을 지금으로
 * 밀어 그린다(먹인 양을 코어가 들고 있어 몇 번 불러도 벽시계만큼만 간다). 위(진행 · 판 · 페달)는 고정, 아래 카드 줄만 스크롤한다 —
 * 페달을 누른 손가락이 스크롤에 뺏기지 않게(혼자 판 배치와 같다).
 * 끝난 판(G1)은 코어가 엔진 · 유령을 더 밀지 않는다 — 결과 카드 · 받은 신청 초읽기로 다시 그려져도 뒤의 판 그림 · 남은 시간이 그대로다.
 * [games] 가 있으면(앱 화면) 결과 카드 밑에 다시 하기 자리(결과를 보는 동안 온 받은 신청 한 장 — G3 · 아이폰 7cc8be12)를 세운다.
 */
@Composable
fun GamesHillDuelMatchView(
    duel: HillDuelStore,
    refreshHz: Int,
    art: MiniGameArt,
    modifier: Modifier = Modifier,
    fixedNow: Double? = null,
    games: GamesStore? = null,
) {
    val match = duel.match
    val live = match != null && !match.isFinished && fixedNow == null
    var frame by remember { mutableLongStateOf(0L) }
    MiniGameFrameLoop(running = live, refreshHz = refreshHz) { frame += 1 }
    var confirmingResign by remember { mutableStateOf(false) }
    @Suppress("UNUSED_VARIABLE") val redraw = frame
    val now = fixedNow ?: duel.uptime()
    duel.catchUpEngine(now)
    duel.advanceGhost(now)
    val shot = duel.snapshot(now)
    val density = LocalDensity.current
    CompositionLocalProvider(LocalDensity provides Density(density.density, min(density.fontScale, HillPedalLayout.MAX_FONT_SCALE))) {
        Box(modifier) {
            BoxWithConstraints(Modifier.fillMaxSize().padding(horizontal = AingDimens.sideMargin)) {
                val width = HillDuelBoardSize.width(maxWidth, maxHeight)
                Column(
                    Modifier.fillMaxSize().padding(top = HillDuelBoardSize.top), verticalArrangement = Arrangement.spacedBy(HillDuelBoardSize.gap),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    HillDuelMatchHeader(duel, match?.stake)
                    HillDuelProgressCard(shot, match?.opponentName ?: HillDuelNoticeText.someone, match?.opponentCharacter, match?.limitS ?: 180)
                    HillDuelStage(duel, shot, art, Modifier.width(width).aspectRatio((MiniGameCanvas.logicalWidth / MiniGameCanvas.logicalHeight).toFloat()))
                    HillDuelPedals(
                        duel, width,
                        enabled = duel.acceptsPedals && !shot.waitingForResult,
                        gasLit = duel.gasHeld, brakeLit = duel.brakeHeld,
                    )
                    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(bottom = AingDimens.space6), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        HillDuelSideCards(duel, shot, onResign = { confirmingResign = true })
                        // 판 중에만(이 기기가 두는 안 끝난 판 — 아이폰 `GamesHillDuelMatchColumn.live` 와 같은 문): 앱을 나가면 지는 경고(글 맞춤 ⑧).
                        // 결과 겹 · 다른 기기 판을 지켜보는 화면엔 없다(지켜보는 기기는 나가도 판과 무관).
                        if (match?.otherDevice != true && shot.screen != HillDuelScreen.finished) {
                            Text(
                                HillDuelPhoneText.leaveWarning, style = TextStyle(fontSize = 12.sp).withAingLineBreak(), color = HillDuelPalette.secondary,
                                modifier = Modifier.fillMaxWidth().testTag(HillDuelTags.LEAVE_WARNING),
                            )
                        }
                    }
                }
            }
            if (shot.screen == HillDuelScreen.finished) {
                Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.38f)).clickable(enabled = false) { })
                HillDuelResultLayer(duel, shot, games)
            }
        }
    }
    if (confirmingResign) {
        // 기권 확인(아이폰 `resignWarning` · [기권하기] [계속하기] — 글 맞춤 ⑩): 판돈이 있으면 잃는 루비까지 말한다.
        // 〔판 14 · 대표 고칠 점 ① — 기권 창은 가운데 상자〕 M3 알림창 대신 판 게임과 같은 가운데 상자(GameConfirmBox).
        GameConfirmBox(
            title = HillDuelPhoneText.resignWarning(match?.stake),
            message = null,
            confirmTitle = HillDuelPhoneText.confirmResign,
            cancelTitle = HillDuelPhoneText.keepPlaying,
            onConfirm = {
                confirmingResign = false
                duel.scope.launch { duel.resign() }
            },
            onCancel = { confirmingResign = false },
            testTag = "hillDuel.resignConfirmBox",
            confirmTag = HillDuelTags.RESIGN_CONFIRM,
        )
    }
}

/** 머리 줄 — 한 줄 규칙 · (판 중) 판돈 칩 또는 알림(맥 `HillDuelHeader` 의 오른쪽). 제목은 위 머리 막대가 말한다. */
@Composable
private fun HillDuelMatchHeader(duel: HillDuelStore, stake: Long?) {
    Row(Modifier.fillMaxWidth().height(HillDuelBoardSize.header), verticalAlignment = Alignment.CenterVertically) {
        Text(
            HillDuelNoticeText.tagline, style = TextStyle(fontSize = 11.sp), color = HillDuelPalette.secondary, maxLines = 1,
            overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
        )
        val notice = duel.notice
        if (notice != null) {
            Text(notice, style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Medium).withAingLineBreak(), color = HillDuelPalette.ghost.color, maxLines = 2, textAlign = TextAlign.End)
        } else if (stake != null) {
            Row(
                Modifier.height(28.dp).background(HillDuelPalette.chip, RoundedCornerShape(14.dp)).border(1.dp, HillDuelPalette.cardLine, RoundedCornerShape(14.dp))
                    .padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text("◆", style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold), color = Color(0.86f, 0.47f, 1f))
                if (stake <= 0L) {
                    Text(HillDuelNoticeText.noStake, style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold), color = Color.White)
                } else {
                    Text("판돈 $stake · 이기면", style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold), color = Color.White)
                    Text("+$stake", style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Black), color = HillDuelPalette.ghost.color)
                }
            }
        }
    }
}

/** 위 진행 카드 — 0~결승 막대 두 줄(나 · 상대) + 체크 깃발 + 거리 둘 + 차이 칩 + 남은 시간(맥 `HillDuelProgressCard`). */
@Composable
internal fun HillDuelProgressCard(shot: HillDuelSnapshot, opponentName: String, opponentCharacter: String?, limitS: Int) {
    val tnum = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Black, fontFeatureSettings = TNUM)
    Row(
        Modifier.fillMaxWidth().height(HillDuelBoardSize.progress).background(HillDuelPalette.card, RoundedCornerShape(12.dp))
            .border(1.dp, HillDuelPalette.cardLine, RoundedCornerShape(12.dp)).padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Column(Modifier.width(36.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(HillDuelNoticeText.me, style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold), color = HillDuelPalette.myBar, maxLines = 1)
            Text(opponentName, style = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold), color = HillDuelPalette.ghost.color, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        BoxWithConstraints(Modifier.weight(1f).height(36.dp)) {
            val barWidth = maxWidth - 12.dp
            Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.SpaceEvenly) {
                ProgressBar(fraction(shot.myDistance, shot.goal), HillDuelPalette.myBar, barWidth, BuiltInCharacterIds.builtInAingID)
                ProgressBar(fraction(shot.opponentDistance, shot.goal), HillDuelPalette.ghost.color, barWidth, opponentCharacter ?: BuiltInCharacterIds.builtInAingID)
            }
            Canvas(Modifier.offset(x = barWidth + 2.dp, y = 1.dp).size(8.dp, 34.dp)) { HillDuelDrawing.drawFinishStrip(this) }
        }
        Column(Modifier.width(54.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(HillDuelNoticeText.meters(shot.myDistance), style = tnum, color = HillDuelPalette.myBar, maxLines = 1)
            Text(HillDuelNoticeText.meters(shot.opponentDistance), style = tnum, color = HillDuelPalette.ghost.color, maxLines = 1)
        }
        Text(
            HillDuelNoticeText.gap(shot.gap), style = TextStyle(fontSize = 10.sp, fontWeight = FontWeight.Black), color = HillDuelPalette.ghost.color, maxLines = 1,
            modifier = Modifier.background(HillDuelPalette.ghost.color(0.14f), RoundedCornerShape(9.dp)).padding(horizontal = 7.dp, vertical = 2.dp),
        )
        Column(horizontalAlignment = Alignment.End) {
            Text("남은 시간", style = TextStyle(fontSize = 9.sp), color = HillDuelPalette.secondary, maxLines = 1)
            Text(
                clock(shot, limitS), style = TextStyle(fontSize = 19.sp, fontWeight = FontWeight.Black, fontFeatureSettings = TNUM),
                color = Color.White, maxLines = 1,
            )
        }
    }
}

/**
 * 남은 시간 글자 — 코어의 판 시계(H3: 서버 출발 + 제한 시간 · 서버 시계 보정 — 엔진이 먼저 서도 · 엔진이 없어도 흐른다). 끝난 판은 판이 끝난 시각의
 * 판 시계에 멈춘다(G1 · 3분 끝이면 0:00). 판이 없으면(스냅숏에 값이 없으면) 제한 시간.
 */
internal fun clock(shot: HillDuelSnapshot, limitS: Int): String {
    val left = shot.remainingSeconds ?: if (shot.screen == HillDuelScreen.finished) 0 else limitS
    return "${left / 60}:" + (left % 60).toString().padStart(2, '0')
}

private fun fraction(meters: Int, goal: Int): Float = min(max(meters, 0), goal).toFloat() / max(goal, 1)

@Composable
private fun ProgressBar(fraction: Float, color: Color, width: Dp, face: String) {
    Box(Modifier.width(width).height(15.dp), contentAlignment = Alignment.CenterStart) {
        Box(Modifier.width(width).height(6.dp).background(Color.White.copy(alpha = 0.08f), CircleShape))
        Box(Modifier.width(max(6.dp.value, width.value * fraction).dp).height(6.dp).background(color, CircleShape))
        HillDuelCharacterFace(face, 15.dp, color, Modifier.offset(x = max(0f, width.value * fraction - 7.5f).dp))
    }
}

/** 판 무대의 얼굴 = **캐릭터**(얼굴 규칙 12-06). 모르면 아잉이. 둘레 색 0.25 바탕 + 초상 + 둘레 선(맥 `HillDuelCharacterFace`). */
@Composable
internal fun HillDuelCharacterFace(characterID: String, size: Dp, ring: Color, modifier: Modifier = Modifier) {
    val own = rememberCharacterFace(characterID)
    val fallback = rememberCharacterFace(BuiltInCharacterIds.builtInAingID)
    val art = own ?: fallback
    Canvas(modifier.size(size).clearAndSetSemantics { }) {
        drawCircle(ring.copy(alpha = 0.25f))
        if (art != null) {
            val inset = this.size.minDimension * 0.08f
            val side = this.size.minDimension - inset * 2
            drawImage(
                art, IntOffset.Zero, IntSize(art.width, art.height), IntOffset(inset.roundToInt(), inset.roundToInt()),
                IntSize(side.roundToInt(), side.roundToInt()), filterQuality = FilterQuality.Medium,
            )
        }
        drawCircle(ring, style = Stroke(max(1f, this.size.minDimension * 0.07f)), radius = this.size.minDimension / 2 - 0.5f)
    }
}

/** 판 그림 칸 — Canvas + 글자 겹(3-2-1 · 넘어짐 멈춤 · 연결 확인 중 · 판정 중 · 상대 기다림). */
@Composable
private fun HillDuelStage(duel: HillDuelStore, shot: HillDuelSnapshot, art: MiniGameArt, modifier: Modifier) {
    val text = rememberHillTextKit()
    val match = duel.match
    val game = duel.game ?: remember(match?.seed) { HillGame((match?.seed ?: 1L).toULong(), HillGame.Mode.duelStandard, HillCourse.current) }
    val pose = duel.ghost.pose()
    val name = match?.opponentName ?: HillDuelNoticeText.someone
    val mascot = art.flappySide
    val shape = RoundedCornerShape(14.dp)
    BoxWithConstraints(
        modifier.clip(shape).border(1.dp, HillDuelPalette.cardLine, shape).testTag(HillDuelTags.CANVAS),
    ) {
        // 그림만 설명 한 줄로 덮는다 — 위에 뜨는 3-2-1 · 쉬는 중 · '연결 확인 중' 글은 화면 읽기가 읽어야 한다(겹 전체를 덮으면 사라진다).
        Canvas(Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = HillDuelNoticeText.controlsLine }) {
            // 큰 거리 숫자 = 진행 막대 · 결과 카드와 같은 내 거리(서버 거리와 엔진 거리 중 큰 쪽 · 결과면 서버 최종 — 12-07 결정).
            // 유령 이름표 칩 = 상대 끝(서버 끝 표 먼저 · 없으면 마지막 방송 장 — 코어 스냅숏). 끝난 상대는 흐리지 않는다(12-07 검토 F1).
            HillDuelDrawing.draw(
                this, game, shot.goal, pose, name, shot.ghostStale, mascot, text, shownDistance = shot.myDistance, ghostStatus = shot.opponentStatus,
            )
        }
        // 맥 343×354 판에서 3-2-1 을 64 올렸다(출발선의 차 얼굴을 덮지 않게) — 같은 비율.
        val lift = maxHeight * (64f / 354f)
        when (shot.screen) {
            HillDuelScreen.waiting -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                // 다른 기기 판은 이 기기에 엔진이 없어 판 내내 이 겹이다 — '곧 출발해요'를 붙이면 이미 달리는 판에도 거짓말이 된다(H2 · 아이폰 7cc8be12).
                if (match?.otherDevice == true) CenterCard(HillDuelNoticeText.otherDevice, null)
                else CenterCard(HillDuelNoticeText.waitingReady, HillDuelNoticeText.getReady)
            }
            HillDuelScreen.countdown -> {
                // 3-2-1 은 숫자만(아이폰 시안 · 12-07 결정 G4 — 판 아래 '출발 전에 눌러 두면 …' 알약은 안드로이드에만 있어 뺐다).
                val n = ceil(shot.countdown ?: 0.0).toInt()
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text(
                        if (n > 0) "$n" else HillDuelNoticeText.go,
                        style = TextStyle(fontSize = 76.sp, fontWeight = FontWeight.Black, shadow = androidx.compose.ui.graphics.Shadow(Color.Black.copy(alpha = 0.5f), Offset(0f, 0f), 12f)),
                        color = Color.White, modifier = Modifier.offset(y = -lift),
                    )
                }
            }
            HillDuelScreen.playing -> Column(
                Modifier.fillMaxSize().padding(bottom = 16.dp), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.Bottom),
            ) {
                val respawn = shot.respawnSeconds
                if (respawn != null) {
                    Pill(HillDuelNoticeText.respawnIn(respawn), HillDuelNoticeText.crashPause, HillDuelPalette.ghost.color)
                } else if (shot.waitingForResult) {
                    Pill(waitingLine(shot), HillDuelNoticeText.judging, Color.White)
                }
                if (shot.hasGhost && shot.ghostStale && !shot.waitingForResult) {
                    Pill(HillDuelNoticeText.connectionTrouble, null, HillDuelPalette.warning)
                } else if (duel.connectionTrouble) {
                    Pill(HillDuelNoticeText.connectionTrouble, null, HillDuelPalette.warning)
                }
            }
            HillDuelScreen.finished, HillDuelScreen.lobby -> Unit
        }
    }
}

/**
 * 판정을 기다리는 줄(내 끝 이유). 다시 켠 자리에서 끝난 판은 '커피가 떨어졌어요' 대신 다시 켬을 말한다(G2).
 * 3분이 지나 판정을 기다리는 사이 다시 켠 앱은 다시 켬이 아니라 3분 끝 글이다(H4 — 새 엔진이 따라잡다 커피가 떨어져도 판은 3분으로 끝났다).
 */
internal fun waitingLine(shot: HillDuelSnapshot): String = when {
    shot.resumedAfterTimeUp -> HillDuelNoticeText.timeUpLine
    else -> when (shot.myStatus) {
        HillGame.DuelStatus.finished -> HillDuelNoticeText.finishedLine
        HillGame.DuelStatus.outOfCoffee -> if (shot.stoppedByRestart) HillDuelNoticeText.restartStopped else HillDuelNoticeText.outOfCoffee
        HillGame.DuelStatus.running, HillGame.DuelStatus.respawning -> HillDuelNoticeText.timeUpLine
    }
}

@Composable
private fun CenterCard(title: String, sub: String?) {
    Column(
        Modifier.background(Color.Black.copy(alpha = 0.58f), RoundedCornerShape(14.dp)).padding(horizontal = 20.dp, vertical = 13.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(title, style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Bold).withAingLineBreak(), color = Color.White, textAlign = TextAlign.Center)
        if (sub != null) Text(sub, style = TextStyle(fontSize = 14.sp).withAingLineBreak(), color = HillDuelPalette.secondary, textAlign = TextAlign.Center)
    }
}

@Composable
private fun Pill(title: String, sub: String?, tint: Color) {
    Column(
        Modifier.background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(50)).padding(horizontal = 14.dp, vertical = 7.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(title, style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.Black).withAingLineBreak(), color = tint, textAlign = TextAlign.Center)
        if (sub != null) Text(sub, style = TextStyle(fontSize = 10.5.sp).withAingLineBreak(), color = Color.White.copy(alpha = 0.8f), textAlign = TextAlign.Center)
    }
}

/**
 * 1:1 페달 줄 — 혼자 판 페달 그림([HillPedal])을 그대로 쓰고 누름은 코어 [pedal] 로 보낸다(출발 전 누름은 페달 값만 — 규칙 10).
 * 줄이 사라지면(뒤로 · 결과 · 판 바뀜) 둘을 놓는다(페달 굳음 막기). 밝힘은 코어의 눌림(보이는 것 = 차가 받는 것).
 */
@Composable
internal fun HillDuelPedals(duel: HillDuelStore, width: Dp, enabled: Boolean, gasLit: Boolean, brakeLit: Boolean) {
    DisposableEffect(duel) { onDispose { duel.releasePedals() } }
    Row(Modifier.width(width).alpha(if (enabled) 1f else 0.45f), horizontalArrangement = Arrangement.spacedBy(HillPedalLayout.spacing)) {
        val pedalWidth = ((width - HillPedalLayout.spacing) / 2).coerceAtLeast(0.dp)
        HillPedal(
            title = GamesMiniGameText.hillBrakePedal, caption = GamesMiniGameText.hillBrakePedalCaption,
            accessibility = GamesMiniGameText.hillBrakePedalAccessibility, forward = false,
            pressed = brakeLit && enabled, enabled = enabled, tag = HillPedalTags.BRAKE, width = pedalWidth,
        ) { down -> duel.pedal(gas = false, down = down) }
        HillPedal(
            title = GamesMiniGameText.hillGasPedal, caption = GamesMiniGameText.hillGasPedalCaption,
            accessibility = GamesMiniGameText.hillGasPedalAccessibility, forward = true,
            pressed = gasLit && enabled, enabled = enabled, tag = HillPedalTags.GAS, width = pedalWidth,
        ) { down -> duel.pedal(gas = true, down = down) }
    }
}

/**
 * 판 폭. 폰 세로는 좌우 여백 안 폭 그대로다. 머리 · 진행 막대 · 페달 · [기권]이 설 자리가 높이에 안 남는 화면(펼친 폴드 · 가로로 든 태블릿)에서는
 * 남는 높이가 판 높이를 정하고 폭은 비율대로 줄여 가운데 둔다(혼자 하는 판 `MiniGameBoardSize` 와 같은 규칙).
 */
internal object HillDuelBoardSize {
    val top: Dp = 4.dp
    val gap: Dp = 10.dp
    val header: Dp = 30.dp
    val progress: Dp = 48.dp
    /** 아래 카드 줄의 가장 작은 높이 — [기권](40)과 그 아래 여백이 보인다. */
    private val cards: Dp = 40.dp + AingDimens.space6
    private val leastHeight: Dp = 120.dp

    private val chrome: Dp get() = top + header + gap + progress + gap + gap + HillPedalLayout.height + gap + cards

    fun width(maxWidth: Dp, maxHeight: Dp): Dp {
        val ratio = (MiniGameCanvas.logicalWidth / MiniGameCanvas.logicalHeight).toFloat()
        val room = maxHeight - chrome
        if (maxHeight == Dp.Infinity || maxWidth / ratio <= room) return maxWidth
        return minOf(maxWidth, room.coerceAtLeast(leastHeight) * ratio)
    }
}

/**
 * 아래 카드 줄 — 상대 카드(캐릭터 · 이름 · 상태) · 넘어진 횟수 · 이기는 법 · 조작 · 기권(맥 `HillDuelSideColumn`).
 * [기권]은 이 기기가 두는 안 끝난 판에만 있다 — 다른 기기에서 하는 판을 지켜보는 화면엔 없다(12-07 결정 H8 · 아이폰 판 머리 [기권]과 같은 문
 * `!match.isFinished && !match.otherDevice` — 지켜보는 기기는 쓰기 0 이다).
 */
@Composable
private fun ColumnScope.HillDuelSideCards(duel: HillDuelStore, shot: HillDuelSnapshot, onResign: () -> Unit) {
    val match = duel.match
    val name = match?.opponentName ?: HillDuelNoticeText.someone
    DarkCard {
        Text(HillDuelNoticeText.opponentHeading, style = TextStyle(fontSize = 10.5.sp), color = HillDuelPalette.secondary)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            HillDuelCharacterFace(match?.opponentCharacter ?: BuiltInCharacterIds.builtInAingID, 46.dp, HillDuelPalette.ghost.color)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(name, style = TextStyle(fontSize = 16.sp, fontWeight = FontWeight.Black), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    Box(Modifier.size(7.dp).background(statusColor(shot), CircleShape))
                    Text(
                        if (shot.screen == HillDuelScreen.finished) HillDuelNoticeText.opponentFinal(shot.opponentDistance)
                        else HillDuelNoticeText.opponentStatus(shot.opponentStatus, if (shot.screen == HillDuelScreen.playing) shot.gap else null),
                        style = TextStyle(fontSize = 11.5.sp), color = Color.White.copy(alpha = 0.85f), maxLines = 1,
                    )
                }
            }
        }
    }
    DarkCard {
        DarkRow(HillDuelNoticeText.crashesHeading, "${HillDuelNoticeText.me} ${shot.myCrashes} · $name ${shot.opponentCrashes}")
        DarkRow(HillDuelNoticeText.howToHeading, HillDuelNoticeText.winRuleGoal)
        DarkRow(HillDuelNoticeText.winRuleTimeHead, HillDuelNoticeText.winRuleTimeTail)
    }
    DarkCard {
        Text(HillDuelNoticeText.controlsLine, style = TextStyle(fontSize = 11.5.sp), color = Color.White)
        Text(HillDuelNoticeText.controlsNote, style = TextStyle(fontSize = 11.5.sp), color = Color.White.copy(alpha = 0.85f))
    }
    if (shot.screen != HillDuelScreen.finished && match?.otherDevice != true) {
        // 내 판이 끝나 결과를 기다리는 동안(결승 · 커피 끝 · 3분)은 끈다 — 누르면 상대 승으로 닫힌다(결승하고도 지는 실수). 닫기는 기권이 아니다.
        val enabled = match?.isFinished == false && !duel.isWorking && !shot.waitingForResult
        Box(
            Modifier.fillMaxWidth().height(40.dp).alpha(if (shot.waitingForResult) 0.4f else 1f)
                .border(1.2.dp, HillDuelPalette.warning.copy(alpha = 0.7f), RoundedCornerShape(10.dp)).clip(RoundedCornerShape(10.dp))
                .clickable(enabled = enabled, role = Role.Button, onClick = onResign).testTag(HillDuelTags.RESIGN),
            contentAlignment = Alignment.Center,
        ) {
            Text(HillDuelNoticeText.resign, style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.SemiBold), color = HillDuelPalette.warning)
        }
    }
}

private fun statusColor(shot: HillDuelSnapshot): Color {
    if (shot.screen == HillDuelScreen.finished) return HillDuelPalette.secondary
    return when (shot.opponentStatus) {
        HillGame.DuelStatus.respawning -> HillDuelPalette.ghost.color
        HillGame.DuelStatus.outOfCoffee -> HillDuelPalette.warning
        HillGame.DuelStatus.finished -> HillDuelPalette.myBar
        HillGame.DuelStatus.running, null -> HillDuelPalette.running
    }
}

@Composable
private fun DarkCard(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().background(HillDuelPalette.card, RoundedCornerShape(14.dp)).border(1.dp, HillDuelPalette.cardLine, RoundedCornerShape(14.dp))
            .padding(13.dp),
        verticalArrangement = Arrangement.spacedBy(9.dp), content = content,
    )
}

@Composable
private fun DarkRow(left: String, right: String) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(left, style = TextStyle(fontSize = 11.5.sp), color = HillDuelPalette.secondary, modifier = Modifier.weight(1f), maxLines = 1)
        Spacer(Modifier.width(6.dp))
        Text(right, style = TextStyle(fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold), color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** 결과 카드 촘촘함(아이폰 dc12d7d3 `GamesHillDuelResultCard.Density` 와 같은 세 칸). 제목 · 두 거리 · 루비 · [로비로]는 늘 있다. */
internal enum class HillDuelResultDensity {
    /** 다 쓴 카드(지금까지의 카드 그대로). */
    full,

    /** 까닭을 작게 두 줄까지 · 여백 줄임. */
    compact,

    /** 까닭 없이 촘촘히(제목 · 거리 글자도 작게). */
    tight,
}

/**
 * 끝난 판 겹의 카드 자리 — 판 화면 안에 **맞는 카드**를 고른다(다 → 까닭 작게 → 까닭 없이, 맞는 것이 없으면 가장 촘촘한 것 · 아이폰 dc12d7d3 꼴).
 * 12-07 검토 F2 재기(데스크톱 · 글자 1.3 상한): 작은 폰 세로(판 화면 320×445dp)에선 다 쓴 카드(288dp)가 넉넉히 들지만, 판 화면이 320dp 보다
 * 낮아지면(가로로 눕힌 폰 · 화면 나누기 — 앱이 방향을 잠그지 않는다) 카드가 판 화면 키에 눌려 [로비로] 단추가 40dp 중 20dp 로 찌그러졌다(320×300).
 * 카드는 하나만 짓는다(같은 글이 두 벌이면 화면 읽기 · 시험이 둘을 본다) — 다 쓴 카드를 재어 넘치면 그리지 않고 다음 장에서 한 칸 촘촘한 것으로.
 * 판 화면 크기 · 글자 배율이 바뀌면 다시 다 쓴 카드부터 잰다.
 * 다시 하기(G3 · 아이폰 7cc8be12): [games] 가 있고 결과를 보는 동안 받은 신청이 오면 결과 카드 **밑**에 그 한 장(가장 먼저 온 것)을 세운다 —
 * 판 화면은 탭 막대가 숨어 여기 없으면 로비로 나가기 전엔 안 보인다(60초면 만료). 신청 카드가 제 키를 먼저 갖고 결과 카드는 남은 키에 맞는
 * 촘촘함을 고른다. 수락하면 코어가 새 판으로 바꿔 이 화면이 그대로 준비 · 3-2-1 로 넘어간다.
 */
@Composable
private fun HillDuelResultLayer(duel: HillDuelStore, shot: HillDuelSnapshot, games: GamesStore?) {
    // 한 장만(가장 먼저 온 것 — 아이폰과 같다). 나머지는 로비의 받은 신청에 있다.
    val rematch = if (games != null) duel.visibleInvites.firstOrNull() else null
    Column(
        Modifier.fillMaxSize().padding(AingDimens.sideMargin),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically),
    ) {
        BoxWithConstraints(Modifier.weight(1f, fill = false), contentAlignment = Alignment.Center) {
            val fontScale = LocalDensity.current.fontScale
            var fit by remember(constraints.maxWidth, constraints.maxHeight, fontScale) { mutableStateOf(HillDuelResultDensity.full) }
            // 이 장에 지은 카드의 촘촘함(재기는 이 값으로 — 상태를 다시 읽으면 다시 짓기 전 같은 카드를 두 번 넘겨 한 칸을 건너뛸 수 있다).
            val built = fit
            HillDuelResultCard(
                duel, shot, built,
                Modifier.layout { measurable, c ->
                    val natural = measurable.measure(c.copy(minWidth = 0, minHeight = 0, maxHeight = Constraints.Infinity))
                    if (natural.height > c.maxHeight && built != HillDuelResultDensity.tight) {
                        fit = HillDuelResultDensity.entries[built.ordinal + 1] // 넘친다 — 이번 장은 그리지 않고 한 칸 촘촘한 카드로
                        layout(0, 0) { }
                    } else {
                        // 맞으면 그대로. 가장 촘촘한 것도 넘치면 제 키로 보고한다 — 부모가 판 화면 키로 줄이며 가운데에 둔다(위아래로 고르게 넘침).
                        layout(natural.width, natural.height) { natural.place(0, 0) }
                    }
                },
            )
        }
        if (games != null && rematch != null) {
            // 머리 글 없이 카드만(카드 제목이 '…님의 신청' — H1 아이폰 글) — 로비의 받은 신청 카드 그대로(사진 · 판돈 · 남은 초 · [거절] [수락]).
            InsetGroup(Modifier.testTag(HillDuelTags.REMATCH)) { HillDuelInviteCard(games, duel, rematch) }
        }
        if (games != null) HillDuelRematchButton(duel, isBlocked = games.hillDuelEntryBlock != null)
    }
}

/** 〔판 22 · 대표 #d_TmoiTK7DxlUL〕 [다시 신청] — [로비로]는 결과 카드 안에 이미 있다. */
@Composable
private fun HillDuelRematchButton(duel: HillDuelStore, isBlocked: Boolean) {
    val again = remember(duel) { duel.rematching() }
    val offer = again.rematchOffer ?: return
    if (LocalGamesNewRoundsOff.current) return
    AingButton(
        DuelRematchRules.title(offer.stake), { again.scope.launch { again.requestRematch() } }, Modifier.testTag(GamesRematchTags.AGAIN), kind = ButtonKind.Primary,
        size = ButtonSize.Lg, fillsWidth = true, enabled = rememberRematchUnlocked(again) && !isBlocked && !again.isRematchBusy, icon = AppIcon.Refresh, maxLines = 1,
    )
}

/** 결과 카드(판 화면 위 — 불투명). [density] 는 [HillDuelResultLayer] 가 판 화면 키에 맞춰 고른다. */
@Composable
internal fun HillDuelResultCard(duel: HillDuelStore, shot: HillDuelSnapshot, density: HillDuelResultDensity, modifier: Modifier = Modifier) {
    val match = duel.match
    val outcome = match?.outcome
    val won: Boolean? = when (outcome) {
        HillDuelOutcome.win -> true
        HillDuelOutcome.loss -> false
        else -> null
    }
    val full = density == HillDuelResultDensity.full
    val tight = density == HillDuelResultDensity.tight
    Column(
        modifier.testTag(HillDuelTags.RESULT).background(HillDuelPalette.resultCard, RoundedCornerShape(18.dp))
            .border(1.dp, HillDuelPalette.cardLine, RoundedCornerShape(18.dp))
            .padding(horizontal = if (full) 30.dp else if (tight) 18.dp else 20.dp, vertical = if (full) 22.dp else if (tight) 10.dp else 15.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (full) 10.dp else if (tight) 6.dp else 8.dp),
    ) {
        Text(
            resultTitle(outcome), style = TextStyle(fontSize = if (tight) 24.sp else 30.sp, fontWeight = FontWeight.Black),
            color = if (outcome == HillDuelOutcome.win) HillDuelPalette.ghost.color else Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        if (!tight) {
            match?.endReason?.let { reason ->
                val line = HillDuelNoticeText.reasonText(reason, won, stoppedByRestart = shot.stoppedByRestart)
                if (line.isNotEmpty()) {
                    // 한글 어절 사이에서만 꺾는다(아이폰 결과 카드와 같게 — 안드로이드 기본은 '…간 쪽이 이' / '겨요'처럼 어절 가운데서도 꺾었다 · 12-07 검토).
                    Text(
                        line, style = TextStyle(fontSize = if (full) 14.sp else 12.sp).noticeLineBreak(), color = HillDuelPalette.secondary, textAlign = TextAlign.Center,
                        maxLines = if (full) Int.MAX_VALUE else 2, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(if (tight) 14.dp else 18.dp)) {
            ResultMeters(HillDuelNoticeText.me, shot.myDistance, HillDuelPalette.myBar, tight)
            ResultMeters(match?.opponentName ?: HillDuelNoticeText.someone, shot.opponentDistance, HillDuelPalette.ghost.color, tight)
        }
        val delta = match?.rubyDelta
        if (delta != null && delta != 0L) {
            Text(
                HillDuelNoticeText.rubyDelta(delta), style = TextStyle(fontSize = if (tight) 15.sp else 17.sp, fontWeight = FontWeight.SemiBold, fontFeatureSettings = TNUM),
                color = if (delta > 0) HillDuelPalette.running else HillDuelPalette.warning, maxLines = 1,
            )
        }
        Box(
            Modifier.padding(top = if (full) 4.dp else 0.dp).height(40.dp).background(HillDuelPalette.myBar, RoundedCornerShape(10.dp)).clip(RoundedCornerShape(10.dp))
                .clickable(role = Role.Button) { duel.backToLobby() }.padding(horizontal = 22.dp).testTag(HillDuelTags.BACK_TO_LOBBY),
            contentAlignment = Alignment.Center,
        ) {
            Text(HillDuelNoticeText.backToLobby, style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold), color = Color.White, maxLines = 1)
        }
    }
}

internal fun resultTitle(outcome: HillDuelOutcome?): String = when (outcome) {
    HillDuelOutcome.win -> HillDuelNoticeText.won
    HillDuelOutcome.loss -> HillDuelNoticeText.lost
    HillDuelOutcome.draw, null -> HillDuelNoticeText.drew
}

@Composable
private fun ResultMeters(who: String, value: Int, color: Color, tight: Boolean = false) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(who, style = TextStyle(fontSize = 12.sp), color = color, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(
            HillDuelNoticeText.meters(value), style = TextStyle(fontSize = if (tight) 15.sp else 17.sp, fontWeight = FontWeight.Black, fontFeatureSettings = TNUM),
            color = Color.White, maxLines = 1,
        )
    }
}
