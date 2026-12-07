// 원본: Sources/check/TugPanel.swift(맥 판 그림) · 아이폰 GamesTugScreen.swift · GamesTugMatch.swift(같은 갈래) @ feat/aing-tug — Android
//
// 아잉 줄다리기 1:1 폰 화면 하나 — 로비(받은 신청 · 보낸 신청 · 연습 · 신청할 사람 · 전적 · 순위) → 판(카운트다운 · 20초 박자 당기기) → 결과.
// 상태 · 판정 · 보고 · 방송은 전부 코어 [TugStore] 다. 이 파일은 그리기와 손짓(큰 [당기기] — **닿는 순간** 한 번)만 한다.
// 판 그림은 맥 초안 그대로(줄 · 리본 · 내 선 · 상대 선 · 두 아잉이 · '영차' 원 — 대표 #d_xuZ8pQuBpRUh). '생존' · 다리 무대 연출 없음.
// 수명은 직접 코어를 부르지 않는다 — 나타남 → GamesStore.tugScreenDidAppear(), 사라짐 → …DidDisappear() 뿐이다.
// Android 판돈 깃발(G §8-17 #1): 꺼진 빌드는 [신청] · 판돈 시트 · [수락]을 그리지 않는다(스토어도 같은 깃발로 요청을 막는다). 연습은 언제나 된다.
package com.yehsung.aingcheck.ui.games.tug

import com.yehsung.aingcheck.ui.games.gameBlockedDim
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.tug.TugBotLevel
import com.yehsung.aingcheck.core.rules.tug.TugRules
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.tug.TugNoticeText
import com.yehsung.aingcheck.core.stores.tug.TugOutcome
import com.yehsung.aingcheck.core.stores.tug.TugScreen
import com.yehsung.aingcheck.core.stores.tug.TugSnapshot
import com.yehsung.aingcheck.core.stores.tug.TugStore
import com.yehsung.aingcheck.core.wire.games.TugInviteRow
import com.yehsung.aingcheck.core.wire.games.TugUserRow
import com.yehsung.aingcheck.ui.components.RubyPrice
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.games.minigame.MiniGameFrameLoop
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesSheet
import com.yehsung.aingcheck.ui.games.minigame.kit.GroupRow
import com.yehsung.aingcheck.ui.games.minigame.kit.InlineNotice
import com.yehsung.aingcheck.ui.games.minigame.kit.InsetGroup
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
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

object TugTags {
    const val LOBBY: String = "tug.lobby"
    const val MATCH: String = "tug.match"
    const val PULL: String = "tug.pull"
    const val PRACTICE: String = "tug.practice"
    fun level(raw: String): String = "tug.level.$raw"
    fun challenge(userID: String): String = "tug.challenge.$userID"
    fun accept(matchID: String): String = "tug.accept.$matchID"
    fun decline(matchID: String): String = "tug.decline.$matchID"
    const val STAKE_SEND: String = "tug.stake.send"
    fun stake(value: Long): String = "tug.stake.$value"
    const val RESIGN: String = "tug.resign"
    const val BACK_TO_LOBBY: String = "tug.backToLobby"
    const val AGAIN: String = "tug.again"
}

/** 판 그림 색(맥 `TugPalette` 와 같은 값). */
internal object TugPalette {
    val window = Color(0xFF1F2430)
    val ground = Color(0xFF3B4052)
    val rope = Color(0xFFD9B37A)
    val ribbon = Color(0xFFFF5C8F)
    val myLine = Color(0xFF70D4A3)
    val opponentLine = Color(0xFFFF8A8A)
    val beat = Color(0xFF9EB5FF)
    val button = Color(0xFF6B8CFF)
    val me = Color(0xFFBAA3FF)
    val opponent = Color(0xFFFFC978)
    val highlight = Color(0xFFFFD673)
    val cheek = Color(0xFFFF8FB3)

    fun grade(grade: TugRules.Grade?): Color = when (grade) {
        TugRules.Grade.great -> myLine
        TugRules.Grade.good -> beat
        TugRules.Grade.ok -> highlight
        TugRules.Grade.slip, TugRules.Grade.miss -> opponentLine
        null -> Color.White
    }
}

/**
 * 아잉 줄다리기 화면 — 판이 없으면 로비, 있으면 판. 수명 효과는 **스토어 하나에만** 묶는다(값이 흔들리는 상태를 키로 걸지 않는다 —
 * 효과가 다시 서면 DidDisappear 가 돌아 끝난 판이 접힌다).
 */
@Composable
fun GamesTugScreen(
    store: GamesStore,
    tug: TugStore,
    myUserID: String?,
    refreshHz: Int,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
) {
    DisposableEffect(store) {
        store.tugScreenDidAppear()
        onDispose { store.tugScreenDidDisappear() }
    }
    var stakeTarget by remember { mutableStateOf<TugUserRow?>(null) }
    LaunchedEffect(tug.match?.id) { stakeTarget = null }
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background)) {
        GamesHeaderBar(TugNoticeText.title, onBack = onBack)
        if (tug.match == null) {
            TugLobby(store, tug, myUserID, onChallenge = { stakeTarget = it })
        } else {
            GamesTugMatchView(tug, refreshHz, Modifier.fillMaxSize().testTag(TugTags.MATCH))
        }
    }
    stakeTarget?.let { target -> TugStakeSheet(store, tug, target, onDismiss = { stakeTarget = null }) }
}

// MARK: - 로비

@Composable
private fun TugLobby(store: GamesStore, tug: TugStore, myUserID: String?, onChallenge: (TugUserRow) -> Unit) {
    val colors = AingTheme.colors
    val blockedBy = store.tugEntryBlock
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)
            .padding(top = AingDimens.space2, bottom = AingDimens.space6).testTag(TugTags.LOBBY),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        Text(
            TugNoticeText.tagline, style = MaterialTheme.typography.bodySmall, color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        tug.notice?.let { InlineNotice(it, kind = NoticeKind.Info) }
        GamesBusyText.entryBlockNotice(blockedBy, GamesBusyGame.tug)?.let { InlineNotice(it, kind = NoticeKind.Warning) }
        if (tug.updateRequired) InlineNotice(TugNoticeText.updateRequired, kind = NoticeKind.Error)
        val incoming = tug.visibleInvites
        if (incoming.isNotEmpty()) {
            SectionHeader(TugNoticeText.incomingHeading, padded = true)
            incoming.forEach { invite -> InsetGroup { TugInviteCard(store, tug, invite) } }
        }
        tug.outgoing?.let { outgoing ->
            SectionHeader(TugNoticeText.outgoingHeading, padded = true)
            InsetGroup { TugOutgoingRow(tug, outgoing) }
        }
        SectionHeader(TugNoticeText.practiceHeading, padded = true)
        InsetGroup { TugPractice(tug, enabled = blockedBy == null) }
        SectionHeader(DuelGroupText.lobbyTitle(TugNoticeText.peopleHeading, store.context.serverGate.state.isGroupMode), padded = true)
        InsetGroup { TugUsers(tug, blockedBy, onChallenge) }
        SectionHeader(TugNoticeText.recordTitle, padded = true)
        InsetGroup {
            Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val me = tug.lobby?.me
                if (me?.wins != null) {
                    Text(
                        TugNoticeText.record(me.wins ?: 0, me.losses ?: 0, me.draws ?: 0),
                        style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = TNUM), color = colors.label,
                    )
                }
                Text(TugNoticeText.howToPhone, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
        }
        TugRankingSection(tug, myUserID)
    }
}

@Composable
private fun TugPractice(tug: TugStore, enabled: Boolean) {
    val colors = AingTheme.colors
    Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(TugNoticeText.practiceNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            TugBotLevel.entries.forEach { level ->
                val picked = tug.practiceLevel == level
                Box(
                    Modifier.weight(1f).heightIn(min = 36.dp).clip(RoundedCornerShape(50))
                        .background(if (picked) colors.accent else colors.surface)
                        .clickable(role = Role.Button) { tug.practiceLevel = level }
                        .semantics { selected = picked }
                        .testTag(TugTags.level(level.rawValue)),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        TugNoticeText.levelName(level),
                        style = MaterialTheme.typography.labelLarge.copy(fontWeight = if (picked) FontWeight.Bold else FontWeight.Medium),
                        color = if (picked) Color.White else colors.label,
                    )
                }
            }
        }
        PillButton(
            TugNoticeText.startPractice, Modifier.testTag(TugTags.PRACTICE), kind = PillKind.Tinted, size = PillSize.Md, fillsWidth = true,
            enabled = enabled,
        ) { tug.startPractice() }
    }
}

@Composable
private fun TugUsers(tug: TugStore, blockedBy: GamesBusyGame?, onChallenge: (TugUserRow) -> Unit) {
    val colors = AingTheme.colors
    val users = tug.visibleUsers
    if (users.isEmpty()) {
        GroupRow(dividerInset = null) {
            if (tug.lobby == null) LoadingRow(TugNoticeText.loadingUsers)
            else Text(TugNoticeText.noPeople, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
        }
        return
    }
    users.forEachIndexed { index, user ->
        val id = user.id ?: return@forEachIndexed
        val name = TugNoticeText.displayName(user.displayName)
        val enabled = user.canBeChallenged && blockedBy == null && tug.outgoing == null && !tug.isWorking && !tug.updateRequired
        GroupRow(Modifier.gameBlockedDim(user.gameBlocked == true), dividerInset = if (index == users.size - 1) null else AingDimens.cardPadding + 36.dp + AingDimens.space3, minHeight = 56.dp) {
            PersonAvatar(name, id, 36.dp, working = user.isWorking == true, url = user.avatarUrl, characterHint = user.character)
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                PersonName(name)
                Text(TugNoticeText.userStatus(user), style = rowSubtitleStyle(), color = colors.label2)
            }
            if (tug.duelsEnabled) {
                PillButton(
                    TugNoticeText.challenge, Modifier.testTag(TugTags.challenge(id)),
                    kind = if (enabled) PillKind.Tinted else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                ) { onChallenge(user) }
            }
        }
    }
}

/** 받은 신청 한 장(수락 · 거절). 수락하면 판으로 넘어간다(코어가 match 를 세운다). */
@Composable
private fun TugInviteCard(store: GamesStore, tug: TugStore, invite: TugInviteRow) {
    val id = invite.matchId ?: return
    val name = TugNoticeText.displayName(invite.from?.displayName)
    val stake = invite.stake ?: 0
    val canAccept = store.tugEntryBlock == null && !tug.isWorking && !tug.updateRequired && (store.rubyBalance?.let { it >= stake } ?: true)
    Column(Modifier.padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            PersonAvatar(name, invite.from?.id ?: id, 44.dp, url = tug.photoURL(invite.from), characterHint = invite.from?.character)
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                PersonName(TugNoticeText.incomingFrom(name))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(TugNoticeText.bannerSubtitle(stake), style = rowSubtitleStyle(), color = AingTheme.colors.label2)
                    RemainingText(tug, invite.expiresAtMs)
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            PillButton(
                TugNoticeText.decline, Modifier.weight(1f).testTag(TugTags.decline(id)), kind = PillKind.Gray, fillsWidth = true, enabled = !tug.isWorking,
            ) { tug.scope.launch { tug.respond(id, accept = false) } }
            if (tug.duelsEnabled) {
                PillButton(
                    TugNoticeText.accept, Modifier.weight(1f).testTag(TugTags.accept(id)), kind = PillKind.Filled, fillsWidth = true, enabled = canAccept,
                ) { tug.scope.launch { tug.respond(id, accept = true) } }
            }
        }
    }
}

/** 보낸 신청 한 줄(취소). */
@Composable
private fun TugOutgoingRow(tug: TugStore, invite: TugInviteRow) {
    val colors = AingTheme.colors
    val name = TugNoticeText.displayName(invite.to?.displayName)
    GroupRow(dividerInset = null, minHeight = 56.dp) {
        PersonAvatar(name, invite.to?.id ?: (invite.matchId ?: ""), 36.dp, url = tug.photoURL(invite.to), characterHint = invite.to?.character)
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(TugNoticeText.waitingFor(name), style = rowTitleStyle(), color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(TugNoticeText.stake(invite.stake ?: 0), style = rowSubtitleStyle(), color = colors.label2)
                RemainingText(tug, invite.expiresAtMs)
            }
        }
        PillButton(TugNoticeText.cancel, kind = PillKind.Gray, size = PillSize.Sm, enabled = !tug.isWorking) {
            tug.scope.launch { tug.cancelChallenge() }
        }
    }
}

/** " · 42초 남음"(1초마다 — 서버 시각 추정으로). */
@Composable
private fun RemainingText(tug: TugStore, expiresAtMs: Double?) {
    expiresAtMs ?: return
    fun seconds(): Int = ceil((expiresAtMs - tug.estimatedServerNowMs) / 1000).toInt()
    var remaining by remember(expiresAtMs) { mutableIntStateOf(seconds()) }
    LaunchedEffect(expiresAtMs) {
        while (true) {
            remaining = seconds()
            delay(1000)
        }
    }
    Text(" · " + TugNoticeText.expiresIn(remaining), style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = AingTheme.colors.label2)
}

// MARK: - 판돈 시트

/** 판돈 고르기(서버 로비 `stakes` — 그룹 모드면 0 '판돈 없이' 포함) → 신청. 잔액이 모자라는 칸은 흐리다(서버도 막는다). */
@Composable
private fun TugStakeSheet(store: GamesStore, tug: TugStore, target: TugUserRow, onDismiss: () -> Unit) {
    val colors = AingTheme.colors
    val targetID = target.id ?: return
    var selected by remember(targetID) { mutableStateOf<Long?>(null) }
    val balance = store.rubyBalance
    GamesSheet(onDismiss) {
        GamesHeaderBar(TugNoticeText.stakeHeading, subtitle = TugNoticeText.stakePromptTitle(TugNoticeText.displayName(target.displayName)), onBack = onDismiss, backIcon = AppIcon.Close)
        Column(Modifier.padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space2), verticalArrangement = Arrangement.spacedBy(AingDimens.space4)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                tug.stakes.forEach { stake ->
                    val affordable = stake <= 0 || (balance?.let { it >= stake } ?: true)
                    val isSelected = selected == stake
                    val shape = RoundedCornerShape(AingDimens.tileRadius)
                    Box(
                        Modifier.weight(1f).heightIn(min = 72.dp).clip(shape).background(if (isSelected) colors.accentTint else colors.surface, shape)
                            .then(if (isSelected) Modifier.border(1.5.dp, colors.accent, shape) else Modifier)
                            .clickable(enabled = affordable && !tug.isWorking, role = Role.Button) { selected = stake }
                            .semantics {
                                contentDescription = if (stake <= 0) DuelGroupText.stakeFree else "판돈 $stake"
                                this.selected = isSelected
                            }
                            .testTag(TugTags.stake(stake)),
                        contentAlignment = Alignment.Center,
                    ) {
                        Column(Modifier.padding(vertical = 12.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            if (stake <= 0) {
                                Text(DuelGroupText.stakeFree, style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.SemiBold), color = colors.label, maxLines = 1)
                            } else {
                                RubyPrice(stake, isShort = !affordable, art = rememberRubyArt(16f), gemSize = 16.dp, fontSize = 20f)
                                Text(
                                    "이기면 +$stake", style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = TNUM),
                                    color = if (affordable) colors.label2 else colors.label3Text,
                                )
                            }
                        }
                    }
                }
            }
            Text(TugNoticeText.stakeNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            PillButton(
                selected?.let { TugNoticeText.challengeWithStake(it) } ?: TugNoticeText.stakePromptCaption,
                Modifier.testTag(TugTags.STAKE_SEND).padding(bottom = AingDimens.space3), kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true,
                enabled = selected != null && store.tugEntryBlock == null && !tug.isWorking && tug.duelsEnabled,
            ) {
                val stake = selected ?: return@PillButton
                onDismiss()
                tug.selectedStake = stake
                // 스토어 범위로 띄운다 — onDismiss 가 이 시트를 컴포지션에서 빼므로 시트 범위면 응답 전에 취소된다.
                tug.scope.launch { tug.challenge(targetID) }
            }
        }
    }
}

// MARK: - 순위

/** 순위(승점 = 이긴 판 − 진 판) — 맥 · 아이폰과 같은 서버(`tug_ranking`). 위 20줄. */
@Composable
private fun TugRankingSection(tug: TugStore, myUserID: String?) {
    val colors = AingTheme.colors
    LaunchedEffect(tug) { tug.loadRanking() }
    SectionHeader(TugNoticeText.rankingHeading, trailing = SectionTrailing.Label(TugNoticeText.rankingRule), padded = true)
    InsetGroup {
        val rows = tug.ranking?.rows?.take(20) ?: emptyList()
        if (rows.isNotEmpty()) {
            rows.forEachIndexed { index, row ->
                val id = row.id ?: ""
                val name = TugNoticeText.displayName(row.displayName)
                GroupRow(dividerInset = if (index == rows.size - 1) null else AingDimens.cardPadding, minHeight = 48.dp, isHighlighted = id.lowercase() == myUserID?.lowercase()) {
                    Text(
                        "${row.rank ?: (index + 1)}", style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM),
                        color = colors.label, modifier = Modifier.width(28.dp), textAlign = TextAlign.Center,
                    )
                    PersonAvatar(name, id, 28.dp, url = row.avatarUrl, characterHint = row.character)
                    PersonName(name, Modifier.weight(1f))
                    Text(
                        TugNoticeText.points(row.points ?: 0),
                        style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = TNUM), color = colors.label2,
                    )
                }
            }
        } else {
            GroupRow(dividerInset = null) {
                Text(
                    if (tug.ranking == null) TugNoticeText.rankingLoading else TugNoticeText.rankingEmpty,
                    style = MaterialTheme.typography.bodySmall, color = colors.label2,
                )
            }
        }
    }
}

// MARK: - 판

/**
 * 판 화면. 판 루프는 코어가 돌리고(0.05초), 이 화면은 프레임마다 [TugStore.snapshot] 한 장을 다시 읽는다(장부는 관찰 대상이 아니다).
 * [당기기]는 **닿는 순간** 센다 — 박자 판정이 ±60ms 라 손을 뗄 때까지 기다리면 늘 늦다.
 */
@Composable
fun GamesTugMatchView(tug: TugStore, refreshHz: Int, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val match = tug.match
    val live = match != null && !match.isFinished
    var frame by remember { mutableLongStateOf(0L) }
    MiniGameFrameLoop(running = live, refreshHz = refreshHz) { frame += 1 }
    @Suppress("UNUSED_VARIABLE") val redraw = frame
    val shot = tug.snapshot(tug.uptime())
    var confirmingResign by remember { mutableStateOf(false) }
    Column(
        modifier.padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.space3),
        verticalArrangement = Arrangement.spacedBy(AingDimens.space3),
    ) {
        Row(Modifier.semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.Bottom) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(TugNoticeText.me, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold), color = colors.label)
                Text(TugNoticeText.pullCount(shot.myPower), style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = TNUM), color = colors.label2)
            }
            Spacer(Modifier.weight(1f))
            Text(
                if (shot.screen == TugScreen.finished) TugNoticeText.clock(0) else TugNoticeText.clock(shot.remainingSeconds),
                style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM), color = colors.label,
            )
            Spacer(Modifier.weight(1f))
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(
                    match?.opponentName ?: TugNoticeText.someone, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold),
                    color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                )
                Text(TugNoticeText.pullCount(shot.opponentPower), style = MaterialTheme.typography.labelSmall.copy(fontFeatureSettings = TNUM), color = colors.label2)
            }
        }
        Box(Modifier.fillMaxWidth().height(300.dp).clip(RoundedCornerShape(14.dp)).background(TugPalette.window)) {
            TugField(shot.position, Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = TugNoticeText.tagline })
            if (shot.screen == TugScreen.playing || shot.screen == TugScreen.countdown) {
                TugBeatCircle(shot, Modifier.align(Alignment.TopCenter).padding(top = 8.dp))
            }
            TugOverlay(tug, shot, Modifier.fillMaxSize())
        }
        if (tug.connectionTrouble) {
            Text(TugNoticeText.connectionTrouble, style = MaterialTheme.typography.bodySmall, color = colors.label2)
        }
        Spacer(Modifier.weight(1f))
        TugPullPad(enabled = shot.screen == TugScreen.playing && !shot.waitingForResult) { tug.press() }
        if (shot.screen != TugScreen.finished && match?.isFinished == false) {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                TextButton(onClick = {
                    if (match.isPractice) tug.scope.launch { tug.resign() } else confirmingResign = true
                }, modifier = Modifier.testTag(TugTags.RESIGN)) { Text(TugNoticeText.resign, color = colors.label2) }
            }
        }
    }
    if (confirmingResign) {
        AlertDialog(
            onDismissRequest = { confirmingResign = false },
            title = { Text(TugNoticeText.resignWarning(tug.match?.stake)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmingResign = false
                    tug.scope.launch { tug.resign() }
                }) { Text(TugNoticeText.confirmResign, color = colors.danger) }
            },
            dismissButton = { TextButton(onClick = { confirmingResign = false }) { Text(TugNoticeText.keepPlaying) } },
        )
    }
}

/** 큰 [당기기] — 닿는 순간 한 번(손을 떼야 다시 센다 — 누르고 있기 = 한 번). */
@Composable
private fun TugPullPad(enabled: Boolean, onPress: () -> Unit) {
    var isDown by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(22.dp)
    Box(
        Modifier.fillMaxWidth().heightIn(min = 96.dp).clip(shape)
            .background(TugPalette.button.copy(alpha = if (!enabled) 0.45f else if (isDown) 0.7f else 1f), shape)
            .pointerInput(enabled) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    isDown = true
                    if (enabled) onPress()
                    waitForUpOrCancellation()
                    isDown = false
                }
            }
            .semantics {
                role = Role.Button
                contentDescription = TugNoticeText.pull
                customActions = listOf(CustomAccessibilityAction(TugNoticeText.pull) { onPress(); true })
            }
            .testTag(TugTags.PULL),
        contentAlignment = Alignment.Center,
    ) {
        Text(TugNoticeText.pull, style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.ExtraBold), color = Color.White)
    }
}

@Composable
private fun TugOverlay(tug: TugStore, shot: TugSnapshot, modifier: Modifier) {
    when (shot.screen) {
        TugScreen.waiting -> Box(modifier, contentAlignment = Alignment.Center) {
            Banner(TugNoticeText.waitingReady, if (tug.match?.otherDevice == true) TugNoticeText.otherDevice else null)
        }
        TugScreen.countdown -> Box(modifier.padding(bottom = 72.dp), contentAlignment = Alignment.Center) {
            val n = ceil(shot.countdown ?: 0.0).toInt()
            Text(
                if (n > 0) "$n" else TugNoticeText.go,
                style = MaterialTheme.typography.displayLarge.copy(fontSize = 64.sp, fontWeight = FontWeight.ExtraBold), color = Color.White,
            )
        }
        TugScreen.playing -> if (shot.waitingForResult) Box(modifier, contentAlignment = Alignment.Center) { Banner(TugNoticeText.judging, null) }
        TugScreen.finished -> Box(modifier.padding(16.dp), contentAlignment = Alignment.Center) { TugResultCard(tug) }
        TugScreen.lobby -> Unit
    }
}

@Composable
private fun Banner(title: String, sub: String?) {
    Column(
        Modifier.background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(16.dp)).padding(horizontal = 20.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(title, style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold), color = Color.White)
        sub?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = Color.White.copy(alpha = 0.75f), textAlign = TextAlign.Center) }
    }
}

/** 결과 카드(판 위). */
@Composable
private fun TugResultCard(tug: TugStore) {
    val match = tug.match ?: return
    val won: Boolean? = when (match.outcome) {
        TugOutcome.win -> true
        TugOutcome.loss -> false
        else -> null
    }
    Column(
        Modifier.background(Color.Black.copy(alpha = 0.62f), RoundedCornerShape(18.dp)).padding(horizontal = 24.dp, vertical = 18.dp)
            .semantics(mergeDescendants = true) { },
        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            when (match.outcome) {
                TugOutcome.win -> TugNoticeText.won
                TugOutcome.loss -> TugNoticeText.lost
                else -> TugNoticeText.drew
            },
            style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.ExtraBold),
            color = if (match.outcome == TugOutcome.win) TugPalette.highlight else Color.White,
        )
        match.endReason?.let { reason ->
            val line = TugNoticeText.reasonText(reason, won)
            if (line.isNotEmpty()) Text(line, style = MaterialTheme.typography.bodySmall, color = Color.White.copy(alpha = 0.8f), textAlign = TextAlign.Center)
        }
        val delta = match.rubyDelta ?: 0
        if (delta != 0L) {
            Text(
                TugNoticeText.rubyDelta(delta), style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = TNUM),
                color = if (delta > 0) TugPalette.myLine else TugPalette.opponentLine,
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(top = 4.dp)) {
            if (match.isPractice) {
                PillButton(TugNoticeText.againPractice, Modifier.testTag(TugTags.AGAIN), kind = PillKind.Filled, size = PillSize.Sm) { tug.startPractice() }
            }
            PillButton(TugNoticeText.backToLobby, Modifier.testTag(TugTags.BACK_TO_LOBBY), kind = PillKind.Gray, size = PillSize.Sm) { tug.backToLobby() }
        }
    }
}

/** '영차' 원 — 박자 정각에 가까울수록 커지고 밝아진다. 끝난 박자의 이름표를 가운데에 쓴다. */
@Composable
private fun TugBeatCircle(shot: TugSnapshot, modifier: Modifier) {
    val live = shot.screen == TugScreen.playing && !shot.waitingForResult
    val closeness = shot.beatCloseness.toFloat()
    Box(modifier.width(84.dp).height(84.dp), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            drawCircle(TugPalette.beat, radius = 30.dp.toPx(), style = Stroke(4.dp.toPx()))
            drawCircle(TugPalette.beat.copy(alpha = 0.2f + 0.5f * closeness), radius = (14 + 16 * closeness).dp.toPx())
        }
        Text(
            if (live) (shot.lastGrade?.let(TugNoticeText::gradeText) ?: "영차!") else "영차!",
            style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.ExtraBold),
            color = if (live) TugPalette.grade(shot.lastGrade) else Color.White,
        )
    }
}

/** 줄 · 리본 · 두 선 · 두 아잉이(맥 `TugField` 와 같은 배치). 리본은 가운데에서 [position] 칸만큼 **내 쪽(왼쪽)** 으로 간다. */
@Composable
private fun TugField(position: Int, modifier: Modifier) {
    val myLineLabel = TugNoticeText.myLine
    val opponentLineLabel = TugNoticeText.opponentLine
    Box(modifier) {
        Canvas(Modifier.fillMaxSize()) {
            val w = size.width
            val h = size.height
            val centerX = w / 2
            val figure = min(64.dp.toPx(), w * 0.16f)
            val unit = (w * 0.30f) / TugRules.line
            val groundY = h * 0.72f
            val ropeY = groundY - 30.dp.toPx()
            val ribbonX = centerX - position * unit
            val lean = position.toFloat() / TugRules.line
            drawRoundRect(TugPalette.ground, Offset(4.dp.toPx(), groundY - 4.dp.toPx()), Size(w - 8.dp.toPx(), 8.dp.toPx()), CornerRadius(4.dp.toPx()))
            fun line(x: Float, color: Color) {
                drawRect(color, Offset(x - 2.5f.dp.toPx(), groundY - 61.dp.toPx()), Size(5.dp.toPx(), 70.dp.toPx()))
            }
            line(centerX - TugRules.line * unit, TugPalette.myLine)
            line(centerX + TugRules.line * unit, TugPalette.opponentLine)
            val rope = Path().apply {
                moveTo(figure, ropeY)
                quadraticTo(centerX, ropeY + 10.dp.toPx(), w - figure, ropeY)
            }
            drawPath(rope, TugPalette.rope, style = Stroke(8.dp.toPx(), cap = StrokeCap.Round))
            drawLine(
                Color.White.copy(alpha = 0.3f), Offset(centerX, ropeY - 26.dp.toPx()), Offset(centerX, groundY), 1.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())),
            )
            drawRoundRect(
                TugPalette.ribbon, Offset(ribbonX - 7.dp.toPx(), ropeY + 4.dp.toPx() - 14.dp.toPx()), Size(14.dp.toPx(), 28.dp.toPx()), CornerRadius(3.dp.toPx()),
            )
            aing(Offset(figure * 0.6f, ropeY - 4.dp.toPx()), figure, TugPalette.me, -0.25f - max(0f, lean) * 0.2f)
            aing(Offset(w - figure * 0.6f, ropeY - 4.dp.toPx()), figure, TugPalette.opponent, 0.25f + max(0f, -lean) * 0.2f)
        }
        Text(myLineLabel, style = MaterialTheme.typography.labelSmall, color = TugPalette.myLine, modifier = Modifier.align(Alignment.BottomStart).padding(start = 12.dp, bottom = 52.dp))
        Text(opponentLineLabel, style = MaterialTheme.typography.labelSmall, color = TugPalette.opponentLine, modifier = Modifier.align(Alignment.BottomEnd).padding(end = 12.dp, bottom = 52.dp))
    }
}

/** 아잉이 한 마리(맥 `TugAingFigure` 와 같은 그림 — 동그란 몸 · 눈 둘 · 볼). [lean] 은 −1…1. */
private fun DrawScope.aing(center: Offset, size: Float, color: Color, lean: Float) {
    rotate(lean * 18f, center) {
        drawOval(color, Offset(center.x - size * 0.45f, center.y - size / 2), Size(size * 0.9f, size))
        val eye = size * 0.065f
        drawCircle(TugPalette.window, eye, Offset(center.x - size * 0.155f, center.y - size * 0.12f))
        drawCircle(TugPalette.window, eye, Offset(center.x + size * 0.155f, center.y - size * 0.12f))
        val cheekW = size * 0.18f
        val cheekH = size * 0.1f
        drawOval(TugPalette.cheek, Offset(center.x - size * 0.27f - cheekW / 2, center.y + size * 0.08f - cheekH / 2), Size(cheekW, cheekH))
        drawOval(TugPalette.cheek, Offset(center.x + size * 0.27f - cheekW / 2, center.y + size * 0.08f - cheekH / 2), Size(cheekW, cheekH))
    }
}
