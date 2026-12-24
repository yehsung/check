// 원본: Sources/check/TugPanel.swift(맥 판 그림) · 아이폰 GamesTugScreen.swift · GamesTugMatch.swift(같은 갈래) @ feat/aing-tug — Android
//
// 아잉 줄다리기 1:1 폰 화면 하나 — 로비(12-11 새 틀: 그림 띠 · 받은 신청 · 보낸 신청 · 연습 · 상대 고르기 · 순위 · 머리 책) → 판(세 판 두 판) → 결과.
// 상태 · 판정 · 보고 · 방송은 전부 코어 [TugStore] 다. 이 파일은 그리기와 손짓(큰 [당기기] — **닿는 순간** 한 번)만 한다.
// 판 화면은 GamesTugMatch.kt(판 15 새 디자인 — 대표 확정 #d_GyLV4nDDYMBE ⑦ · 세 판 두 판 #d_kH9fVK4xqz7l).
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
import com.yehsung.aingcheck.ui.games.yuttug.YutTugArt
import com.yehsung.aingcheck.core.stores.yuttug.YutTugLobbyText
import com.yehsung.aingcheck.ui.games.GamesLobbyHero
import com.yehsung.aingcheck.ui.games.GamesLobbyInviteRow
import com.yehsung.aingcheck.ui.games.GamesRulesBookButton
import com.yehsung.aingcheck.ui.games.GamesRulesListSheet
import com.yehsung.aingcheck.ui.games.GamesSimpleRankRow
import com.yehsung.aingcheck.ui.games.gomoku.BoardPortrait
import com.yehsung.aingcheck.ui.games.minigame.kit.StakeLine
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.theme.AingType
import androidx.compose.foundation.layout.size
import com.yehsung.aingcheck.ui.games.yuttug.YutTugSprites
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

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
    /** 〔판 15〕 새 판 그림(앱에 하나 · null = 벡터만 — 시험). */
    art: YutTugArt? = null,
) {
    DisposableEffect(store) {
        store.tugScreenDidAppear()
        onDispose { store.tugScreenDidDisappear() }
    }
    if (art != null) LaunchedEffect(art) {
        art.prepare()
        art.refreshIfNeeded()
    }
    var stakeTarget by remember { mutableStateOf<TugUserRow?>(null) }
    var showsRules by remember { mutableStateOf(false) }
    LaunchedEffect(tug.match?.id) { stakeTarget = null }
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background)) {
        val match = tug.match
        // 판 머리 부제 = 판돈(1:1) · 연습 상대(아이폰 GamesNavTitle 아래 줄과 같은 자리).
        val subtitle = match?.let { if (it.isPractice) TugNoticeText.practiceOpponent(it.practiceLevel ?: tug.practiceLevel) else TugNoticeText.stake(it.stake) }
        // 〔새 로비 12-11〕 로비 머리 오른쪽 책 → 규칙 시트(옛 '하는 법' 글이 여기로).
        GamesHeaderBar(
            TugNoticeText.title, subtitle = subtitle, onBack = onBack,
            trailing = if (match == null) ({ GamesRulesBookButton(YutTugLobbyText.tugRulesTitle, onClick = { showsRules = true }) }) else null,
        )
        if (match == null) {
            TugLobby(store, tug, myUserID, onChallenge = { stakeTarget = it })
        } else {
            GamesTugMatchView(tug, refreshHz, Modifier.fillMaxSize().testTag(TugTags.MATCH), art = art?.sprites() ?: YutTugSprites.vector,
                rematchBlocked = store.tugEntryBlock != null, rubyBalance = store.rubyBalance)
        }
    }
    stakeTarget?.let { target -> TugStakeSheet(store, tug, target, onDismiss = { stakeTarget = null }) }
    if (showsRules) GamesRulesListSheet(YutTugLobbyText.tugRulesTitle, YutTugLobbyText.tugRules(YutTugLobbyText.tugPullPhone), onDismiss = { showsRules = false })
}

// MARK: - 로비

/**
 * 〔새 로비 12-11 · 대표 결재 #d_SsvLtxgNl7Wz · 4단계 로비 틀 §2-2〕 다른 1:1 게임과 같은 틀(아이폰 GamesTugLobby f83e4e9a8 와 같은 순서 · 글):
 * 머리 책(규칙 시트) → 게임 그림 띠(전적 · 내 루비) → 받은 신청 → 보낸 신청 → 연습(난이도 셋) → 상대 고르기 → 줄다리기 순위.
 * 옛 '내 전적 · 하는 법' 카드는 띠와 책으로 갔다. 판돈은 [신청]을 누른 뒤 고른다(판돈 시트 그대로).
 */
@Composable
private fun TugLobby(store: GamesStore, tug: TugStore, myUserID: String?, onChallenge: (TugUserRow) -> Unit) {
    val colors = AingTheme.colors
    val blockedBy = store.tugEntryBlock
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)
            .padding(top = AingDimens.space2, bottom = AingDimens.space6).testTag(TugTags.LOBBY),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        GamesLobbyHero("tug", record = tugRecord(tug), ruby = store.rubyBalance?.toLong())
        tug.notice?.let { InlineNotice(it, kind = NoticeKind.Info) }
        GamesBusyText.entryBlockNotice(blockedBy, GamesBusyGame.tug)?.let { InlineNotice(it, kind = NoticeKind.Warning) }
        if (tug.updateRequired) InlineNotice(TugNoticeText.updateRequired, kind = NoticeKind.Error)
        val incoming = tug.visibleInvites
        if (incoming.isNotEmpty()) {
            SectionHeader(TugNoticeText.incomingHeading, padded = true)
            // 한 카드 안 줄(로비 틀) — 옛 신청마다 카드 한 장.
            InsetGroup {
                incoming.forEachIndexed { index, invite ->
                    TugInviteCard(store, tug, invite)
                    if (index < incoming.size - 1) {
                        Box(Modifier.padding(start = AingDimens.cardPadding + 40.dp + AingDimens.space3).fillMaxWidth().height(AingDimens.hairline).background(colors.separator))
                    }
                }
            }
        }
        tug.outgoing?.let { outgoing ->
            SectionHeader(TugNoticeText.outgoingHeading, padded = true)
            InsetGroup { TugOutgoingRow(tug, outgoing) }
        }
        SectionHeader(YutTugLobbyText.practiceHeading, padded = true)
        TugPracticeCard(tug, enabled = blockedBy == null)
        val users = tug.visibleUsers
        SectionHeader(
            DuelGroupText.lobbyTitle(YutTugLobbyText.tugPeopleHeading, store.context.serverGate.state.isGroupMode), padded = true,
            trailing = if (users.isEmpty()) SectionTrailing.None else SectionTrailing.Label(YutTugLobbyText.peopleCount(users.size)),
        )
        InsetGroup { TugUsers(tug, blockedBy, onChallenge) }
        TugRankingSection(tug, myUserID)
    }
}

/** 그림 띠 왼쪽 아래 전적 딱지('6승 2패 1무'). 로비 응답 전이면 딱지 없음. */
private fun tugRecord(tug: TugStore): String? {
    val me = tug.lobby?.me ?: return null
    val wins = me.wins ?: return null
    return TugNoticeText.record(wins, me.losses ?: 0, me.draws ?: 0)
}

/**
 * 연습 카드(축구 연습 카드와 같은 꼴): 로봇 아잉 줄 · 난이도 세 칸(이름 + 컴퓨터가 얼마나 놓치나) · [연습 시작].
 * 〔판 14 · GGL v2〕 그룹은 연습판(컴퓨터 상대)을 막지 않는다 — 앱이 미리 잠그는 자물쇠 줄은 없다.
 */
@Composable
private fun TugPracticeCard(tug: TugStore, enabled: Boolean) {
    val colors = AingTheme.colors
    InsetGroup(Modifier.testTag(TugTags.PRACTICE_CARD)) {
        Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(
                Modifier.semantics(mergeDescendants = true) { }, verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(AingDimens.space3),
            ) {
                BoardPortrait("robot", CharacterMood.Plain, 40.dp, stoneIsBlack = null, subject = null)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(YutTugLobbyText.tugPracticeTitle, style = AingType.type15Strong, color = colors.label)
                    Text(YutTugLobbyText.tugPracticeLine, style = AingType.type13, color = colors.label2)
                }
            }
            GamesLevelPicker(TugBotLevel.entries, tug.practiceLevel, onPick = { tug.practiceLevel = it },
                name = { TugNoticeText.levelName(it) }, hint = { YutTugLobbyText.tugLevelHint(it) }, tag = { TugTags.level(it.rawValue) })
            PillButton(
                YutTugLobbyText.tugPracticeStart, Modifier.testTag(TugTags.PRACTICE), kind = PillKind.Gray, size = PillSize.Md, fillsWidth = true,
                enabled = enabled,
            ) { tug.startPractice() }
        }
    }
}

/**
 * 난이도 세 칸(새 디자인 §2-2 연습 카드 · 아이폰 GamesLevelPicker): 모서리 18 · `fill` 바탕 + 테 · 칸마다 이름 15/600 + 설명 11 `label3`.
 * 고른 칸 = `tabPill` 바탕 + 이름 `accent`.
 */
@Composable
internal fun <T> GamesLevelPicker(options: List<T>, selected: T, onPick: (T) -> Unit, name: (T) -> String, hint: (T) -> String, tag: (T) -> String) {
    val colors = AingTheme.colors
    val outer = RoundedCornerShape(18.dp)
    Row(
        Modifier.fillMaxWidth().clip(outer).background(colors.fill, outer).border(AingDimens.hairline, colors.separator, outer).padding(4.dp),
    ) {
        options.forEach { option ->
            val picked = option == selected
            val inner = RoundedCornerShape(14.dp)
            Column(
                Modifier.weight(1f).heightIn(min = 50.dp).clip(inner).background(if (picked) colors.tabPill else Color.Transparent, inner)
                    .clickable(role = Role.Button) { onPick(option) }
                    .semantics(mergeDescendants = true) { this.selected = picked }
                    .testTag(tag(option)),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
            ) {
                Text(name(option), style = AingType.type15Strong, color = if (picked) colors.accent else colors.label, maxLines = 1)
                Text(hint(option), style = AingType.type11Semi.copy(fontWeight = FontWeight.Medium), color = colors.label3Text, maxLines = 1)
            }
        }
    }
}

/** 상대 · 부를 사람 줄 둘째 줄 — 근무 중이면 초록 점 + 초록 글(다른 1:1 로비의 '● 근무 중'), 그 밖은 `label2`. */
@Composable
internal fun YutTugStatusLine(text: String, working: Boolean) {
    val colors = AingTheme.colors
    Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
        if (working) Box(Modifier.size(6.dp).background(colors.working, androidx.compose.foundation.shape.CircleShape))
        Text(text, style = rowSubtitleStyle(), color = if (working) colors.working else colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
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
        GroupRow(Modifier.gameBlockedDim(user.gameBlocked == true), dividerInset = if (index == users.size - 1) null else AingDimens.cardPadding + 40.dp + AingDimens.space3, minHeight = 64.dp) {
            PersonAvatar(name, id, 40.dp, working = user.isWorking == true, url = user.avatarUrl, characterHint = user.character)
            Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                PersonName(name)
                YutTugStatusLine(YutTugLobbyText.tugUserStatus(user), working = user.isWorking == true && user.canBeChallenged)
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

/** 받은 신청 한 줄(로비 틀 GamesLobbyInviteRow — 얼굴 40 · 이름 · '💎 5 · 이기면 +5 · 42초' · [거절][수락]). 수락하면 판으로 넘어간다. */
@Composable
private fun TugInviteCard(store: GamesStore, tug: TugStore, invite: TugInviteRow) {
    val id = invite.matchId ?: return
    val name = TugNoticeText.displayName(invite.from?.displayName)
    val stake = invite.stake ?: 0
    val canAccept = store.tugEntryBlock == null && !tug.isWorking && !tug.updateRequired && (store.rubyBalance?.let { it >= stake } ?: true)
    GamesLobbyInviteRow(
        face = { PersonAvatar(name, invite.from?.id ?: id, 40.dp, url = tug.photoURL(invite.from), characterHint = invite.from?.character) },
        texts = {
            Column(Modifier.semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                PersonName(name)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    StakeLine(stake.toInt(), suffix = if (stake > 0) " · " + YutTugLobbyText.tugWinLine(stake.toInt()) else null)
                    RemainingText(tug, invite.expiresAtMs)
                }
            }
        },
    ) {
        PillButton(TugNoticeText.decline, Modifier.testTag(TugTags.decline(id)), kind = PillKind.Gray, size = PillSize.Sm, enabled = !tug.isWorking) {
            tug.scope.launch { tug.respond(id, accept = false) }
        }
        if (tug.duelsEnabled) {
            PillButton(TugNoticeText.accept, Modifier.testTag(TugTags.accept(id)), kind = PillKind.Filled, size = PillSize.Sm, enabled = canAccept) {
                tug.scope.launch { tug.respond(id, accept = true) }
            }
        }
    }
}

/** 보낸 신청 한 줄 — 얼굴 40 · 이름 · '💎 3 · 답을 기다려요 · 42초' · [취소]. */
@Composable
private fun TugOutgoingRow(tug: TugStore, invite: TugInviteRow) {
    val name = TugNoticeText.displayName(invite.to?.displayName)
    GroupRow(dividerInset = null, minHeight = 64.dp) {
        PersonAvatar(name, invite.to?.id ?: (invite.matchId ?: ""), 40.dp, url = tug.photoURL(invite.to), characterHint = invite.to?.character)
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            PersonName(name)
            Row(verticalAlignment = Alignment.CenterVertically) {
                StakeLine((invite.stake ?: 0).toInt())
                Text(" · " + YutTugLobbyText.tugWaitingAnswer, style = rowSubtitleStyle(), color = AingTheme.colors.label2, maxLines = 1)
                RemainingText(tug, invite.expiresAtMs)
            }
        }
        PillButton(TugNoticeText.cancel, kind = PillKind.Gray, size = PillSize.Sm, enabled = !tug.isWorking) {
            tug.scope.launch { tug.cancelChallenge() }
        }
    }
}

/** " · 42초"(1초마다 — 서버 시각 추정으로). */
@Composable
private fun RemainingText(tug: TugStore, expiresAtMs: Double?) {
    expiresAtMs ?: return
    fun seconds(): Int = max(0, ceil((expiresAtMs - tug.estimatedServerNowMs) / 1000).toInt())
    var remaining by remember(expiresAtMs) { mutableIntStateOf(seconds()) }
    LaunchedEffect(expiresAtMs) {
        while (true) {
            remaining = seconds()
            delay(1000)
        }
    }
    Text(" · ${remaining}초", style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = AingTheme.colors.label2)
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

/** 줄다리기 순위(승점 = 이긴 판 − 진 판 · 맥 · 아이폰과 같은 서버 `tug_ranking`) — 다른 1:1 게임과 같은 공용 순위 줄(위 20줄). */
@Composable
private fun TugRankingSection(tug: TugStore, myUserID: String?) {
    val colors = AingTheme.colors
    LaunchedEffect(tug) { tug.loadRanking() }
    SectionHeader(YutTugLobbyText.tugRankingHeading, trailing = SectionTrailing.Label(YutTugLobbyText.tugRankingRule), padded = true)
    InsetGroup {
        val rows = tug.ranking?.rows?.take(20) ?: emptyList()
        if (rows.isNotEmpty()) {
            rows.forEachIndexed { index, row ->
                val id = row.id ?: ""
                val points = row.points ?: 0
                GamesSimpleRankRow(
                    rank = (row.rank ?: (index + 1).toLong()).toInt(), name = TugNoticeText.displayName(row.displayName), id = id,
                    url = row.avatarUrl, characterID = row.character,
                    value = if (points > 0) "+$points" else if (points < 0) "−${-points}" else "0",
                    detail = TugNoticeText.record(row.wins ?: 0, row.losses ?: 0, row.draws ?: 0),
                    isMe = id.isNotEmpty() && id.lowercase() == myUserID?.lowercase(), isLast = index == rows.size - 1,
                )
            }
        } else {
            GroupRow(dividerInset = null) {
                Text(
                    if (tug.ranking == null) YutTugLobbyText.rankLoading else YutTugLobbyText.rankEmpty,
                    style = MaterialTheme.typography.bodySmall, color = colors.label2,
                )
            }
        }
    }
}
