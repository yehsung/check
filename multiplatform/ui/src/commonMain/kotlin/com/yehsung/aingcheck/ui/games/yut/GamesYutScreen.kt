// 원본: Sources/check/YutPanel.swift · YutBoardView.swift @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 아잉 윷놀이 1:1 폰 화면 하나 — 로비(12-11 새 틀: 그림 띠 · 받은 초대 · 기다리는 방 + 방 만들기 · 연습 · 순위 · 머리 책) → 내 방 → 판 → 결과.
// 상태 · 판정 · 보고는 전부 코어 [YutStore] 다. 이 파일은 로비 · 방만 그린다 — 판은 GamesYutMatch.kt(판 15 새 디자인 #d_GyLV4nDDYMBE).
// 판 위 말은 캐릭터(아잉이)로 그린다 — 얼굴 규칙(목록 · 대화는 사진, 무대 · 게임 판은 캐릭터). 로비 · 방 · 순위 줄은 사진 주소를 넘긴다.
// 수명은 직접 코어를 부르지 않는다 — 나타남 → GamesStore.yutScreenDidAppear(), 사라짐 → …DidDisappear() 뿐이다.
// 루비를 걸지 않는다 — 판돈 깃발과 상관없이 방 · 초대 · 참가가 보인다(대표 #d_Z2rb2dQABrTX).
package com.yehsung.aingcheck.ui.games.yut

import com.yehsung.aingcheck.ui.games.LocalGamesNewRoundsOff
import com.yehsung.aingcheck.ui.games.gameBlockedDim
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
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
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.yut.YutBoard
import com.yehsung.aingcheck.core.rules.yut.YutMove
import com.yehsung.aingcheck.core.rules.yut.YutPhase
import com.yehsung.aingcheck.core.rules.yut.YutThrow
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.stores.games.GamesBusyText
import com.yehsung.aingcheck.core.stores.games.GamesStore
import com.yehsung.aingcheck.core.stores.yut.YutNoticeText
import com.yehsung.aingcheck.core.stores.yut.YutScreen
import com.yehsung.aingcheck.core.stores.yut.YutStore
import com.yehsung.aingcheck.core.stores.yut.YutTable
import com.yehsung.aingcheck.core.wire.games.YutRoom
import com.yehsung.aingcheck.core.wire.games.YutWire
import com.yehsung.aingcheck.core.stores.yuttug.YutTugLobbyText
import com.yehsung.aingcheck.ui.games.GamesLobbyHero
import com.yehsung.aingcheck.ui.games.GamesLobbyInviteRow
import com.yehsung.aingcheck.ui.games.GamesLobbyPracticeCard
import com.yehsung.aingcheck.ui.games.GamesRulesBookButton
import com.yehsung.aingcheck.ui.games.GamesRulesListSheet
import com.yehsung.aingcheck.ui.games.GamesSimpleRankRow
import com.yehsung.aingcheck.ui.games.tug.YutTugStatusLine
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesSheet
import com.yehsung.aingcheck.ui.games.minigame.kit.rowTitleStyle
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.games.minigame.kit.GamesHeaderBar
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
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * 아잉 윷놀이 화면 — 스토어의 [YutStore.screen] 하나로 로비 · 방 · 판을 가른다. 수명 효과는 **스토어 하나에만** 묶는다
 * (값이 흔들리는 상태를 키로 걸면 효과가 다시 서며 DidDisappear 가 돌아 끝난 판이 접힌다).
 */
@Composable
fun GamesYutScreen(
    store: GamesStore,
    yut: YutStore,
    myUserID: String?,
    modifier: Modifier = Modifier,
    onBack: (() -> Unit)? = null,
    /** 〔판 15〕 새 판 그림(앱에 하나 · null = 벡터만 — 시험). */
    art: com.yehsung.aingcheck.ui.games.yuttug.YutTugArt? = null,
) {
    DisposableEffect(store) {
        store.yutScreenDidAppear()
        onDispose { store.yutScreenDidDisappear() }
    }
    if (art != null) LaunchedEffect(art) {
        art.prepare()
        art.refreshIfNeeded()
    }
    val colors = AingTheme.colors
    var showsRules by remember { mutableStateOf(false) }
    var makingRoom by remember { mutableStateOf(false) }
    Column(modifier.fillMaxSize().background(colors.background)) {
        val screen = yut.screen
        // 〔새 로비 12-11〕 로비 · 방 머리 오른쪽 책 → 규칙 시트. 방 부제 = '내 방 · 1/2'(남의 방이면 '달토끼의 방 · 1/2'). 로비는 부제 없음.
        val room = yut.shownRoom
        val subtitle = when (screen) {
            YutScreen.room -> YutTugLobbyText.roomSubtitle(
                yut.isHostOfRoom, YutNoticeText.name(room?.host), (room?.members ?: emptyList()).count { it.state == "joined" }, (room?.seatsMax ?: 2).toInt(),
            )
            YutScreen.lobby -> null
            else -> YutNoticeText.noStake
        }
        val book = screen == YutScreen.lobby || screen == YutScreen.room
        GamesHeaderBar(
            YutNoticeText.title, subtitle = subtitle, onBack = onBack,
            trailing = if (book) ({ GamesRulesBookButton(YutTugLobbyText.yutRulesTitle, onClick = { showsRules = true }) }) else null,
        )
        val table = yut.table
        when (screen) {
            YutScreen.lobby -> YutLobby(store, yut, myUserID, onMakeRoom = { makingRoom = true })
            YutScreen.room -> YutRoomView(yut, myUserID)
            YutScreen.playing, YutScreen.finished ->
                if (table != null) {
                    GamesYutMatchView(yut, table, Modifier.fillMaxSize().testTag(YutTags.MATCH), art = art?.sprites() ?: com.yehsung.aingcheck.ui.games.yuttug.YutTugSprites.vector)
                } else {
                    YutLobby(store, yut, myUserID, onMakeRoom = { makingRoom = true })
                }
        }
    }
    if (makingRoom) YutMakeRoomSheet(store, yut, onDismiss = { makingRoom = false })
    if (showsRules) GamesRulesListSheet(YutTugLobbyText.yutRulesTitle, YutTugLobbyText.yutRules(), onDismiss = { showsRules = false })
}

// MARK: - 로비

/**
 * 〔새 로비 12-11 · 대표 결재 #d_SsvLtxgNl7Wz · 4단계 로비 틀 §2-2〕 다른 1:1 게임과 같은 틀(아이폰 GamesYutLobby f83e4e9a8 와 같은 순서 · 글):
 * 머리 책(규칙 시트) → 게임 그림 띠(전적 · '루비 없이 하는 게임') → 받은 초대 → 기다리는 방(머리 오른쪽 '+ 방 만들기')
 * → 연습(컴퓨터와 1:1) → 윷놀이 순위. 옛 '방 만들기 두 단추' 카드와 '내 전적' 카드는 '+ 방 만들기' 시트와 띠로 갔다.
 */
@Composable
private fun YutLobby(store: GamesStore, yut: YutStore, myUserID: String?, onMakeRoom: () -> Unit) {
    val colors = AingTheme.colors
    val blockedBy = store.yutEntryBlock
    val returning = yut.matchToReturn != null
    // 나온 판이 남아 있으면 다른 방에는 못 앉는다(다른 판을 두는 중일 때와 같은 모양). [방 만들기]는 그대로 눌리고 서버 글이 뜬다.
    val canAct = blockedBy == null && !yut.isWorking && !yut.updateRequired && !returning
    // 받은 초대 · 기다리는 방 줄의 '방금 · n분째' — 15초마다 다시 쓴다.
    var nowMs by remember { mutableStateOf(yut.estimatedServerNowMs) }
    LaunchedEffect(yut) {
        while (true) {
            nowMs = yut.estimatedServerNowMs
            delay(15_000)
        }
    }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)
            .padding(top = AingDimens.space2, bottom = AingDimens.space6).testTag(YutTags.LOBBY),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        GamesLobbyHero("yut", record = (yut.ranking?.me ?: yut.lobby?.me?.record)?.let { YutTugLobbyText.yutRecord(it) }, ruby = null, note = YutTugLobbyText.yutHeroNote)
        yut.notice?.let { InlineNotice(it, kind = NoticeKind.Info) }
        GamesBusyText.entryBlockNotice(blockedBy, GamesBusyGame.yut)?.let { InlineNotice(it, kind = NoticeKind.Warning) }
        if (yut.updateRequired) InlineNotice(YutNoticeText.updateRequired, kind = NoticeKind.Error)
        if (returning) {
            InsetGroup {
                val rival = yut.opponentToReturnTo
                val name = YutNoticeText.name(rival)
                GamesLobbyInviteRow(
                    face = { PersonAvatar(name, rival?.userId ?: "yut-return", 40.dp, url = rival?.avatarUrl, characterHint = rival?.character) },
                    texts = { PersonName(name) },
                ) {
                    PillButton(YutTugLobbyText.yutReturn, Modifier.testTag(YutTags.RETURN), kind = PillKind.Filled, size = PillSize.Sm, enabled = !yut.isWorking) {
                        yut.scope.launch { yut.returnToMatch() }
                    }
                }
            }
        }
        // 꺼진 동안에는 끄기 전에 온 초대도 안 보인다(돌아가는 줄만 남는다).
        val invites = if (LocalGamesNewRoundsOff.current) emptyList() else yut.visibleInvites
        if (invites.isNotEmpty()) {
            SectionHeader(YutTugLobbyText.yutInvitesHeading, padded = true)
            InsetGroup {
                invites.forEachIndexed { index, room ->
                    GamesLobbyInviteRow(
                        face = { YutRoomFace(room) },
                        texts = {
                            Column(Modifier.semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                PersonName(YutTugLobbyText.roomOf(YutNoticeText.name(room.host)))
                                Text(YutTugLobbyText.yutInviteLine(nowMs - (room.createdAtMs ?: nowMs)), style = rowSubtitleStyle(), color = colors.label2, maxLines = 1)
                            }
                        },
                    ) {
                        PillButton(YutTugLobbyText.decline, Modifier.testTag(YutTags.decline(room.id)), kind = PillKind.Gray, size = PillSize.Sm, enabled = !yut.isWorking) {
                            yut.scope.launch { yut.decline(room.id) }
                        }
                        PillButton(YutTugLobbyText.join, Modifier.testTag(YutTags.join(room.id)), kind = PillKind.Filled, size = PillSize.Sm, enabled = canAct) {
                            yut.scope.launch { yut.join(room.id) }
                        }
                    }
                    if (index < invites.size - 1) {
                        Box(Modifier.padding(start = AingDimens.cardPadding + 40.dp + AingDimens.space3).fillMaxWidth().height(AingDimens.hairline).background(colors.separator))
                    }
                }
            }
        }
        SectionHeader(YutTugLobbyText.yutRoomsHeading, padded = true, trailing = SectionTrailing.Action(YutTugLobbyText.yutMakeRoom, onMakeRoom))
        InsetGroup {
            val rooms = yut.visiblePublicRooms
            if (rooms.isEmpty()) {
                GroupRow(dividerInset = null) {
                    if (yut.lobby?.publicRooms == null) LoadingRow(YutTugLobbyText.yutRoomsHeading) // 가벼운 로비만 받은 동안은 아직 모른다
                    else Text(YutTugLobbyText.yutNoRooms, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                }
            }
            rooms.forEachIndexed { index, room ->
                GroupRow(dividerInset = if (index == rooms.size - 1) null else AingDimens.cardPadding + 40.dp + AingDimens.space3, minHeight = 64.dp) {
                    YutRoomFace(room)
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        PersonName(YutTugLobbyText.roomOf(YutNoticeText.name(room.host)))
                        Text(YutTugLobbyText.yutRoomLine(nowMs - (room.createdAtMs ?: nowMs)), style = rowSubtitleStyle(), color = colors.label2, maxLines = 1)
                    }
                    PillButton(
                        YutTugLobbyText.join, Modifier.testTag(YutTags.join(room.id)), kind = if (canAct) PillKind.Tinted else PillKind.Gray, size = PillSize.Sm, enabled = canAct,
                    ) { yut.scope.launch { yut.join(room.id) } }
                }
            }
        }
        // 서버가 윷놀이를 꺼 두면 연습까지 숨긴다 — 나온 판이 있어 이 로비에 들어올 수 있을 때도 새 판은 못 연다(세 기기 같은 규칙).
        if (!LocalGamesNewRoundsOff.current) {
            SectionHeader(YutTugLobbyText.practiceHeading, padded = true)
            // 〔판 14 · GGL v2〕 그룹은 연습판(컴퓨터 상대)을 막지 않는다 — 앱이 미리 잠그는 문은 없다.
            GamesLobbyPracticeCard(
                YutTugLobbyText.yutPracticeTitle, YutTugLobbyText.yutPracticeLine, enabled = blockedBy == null,
                onClick = { yut.startPractice() }, modifier = Modifier.testTag(YutTags.PRACTICE),
                hint = YutTugLobbyText.yutPracticeLine,
            )
        }
        YutRankingSection(yut, myUserID)
    }
}

@Composable
private fun YutRoomFace(room: YutRoom) {
    PersonAvatar(YutNoticeText.name(room.host), room.host?.userId ?: room.id, 40.dp, url = room.host?.avatarUrl, characterHint = room.host?.character)
}

/** 윷놀이 순위(이긴 판 수 · 같으면 판 적은 쪽 — 서버 `yut_ranking`) — 다른 1:1 게임과 같은 공용 순위 줄(위 20줄). */
@Composable
private fun YutRankingSection(yut: YutStore, myUserID: String?) {
    val colors = AingTheme.colors
    LaunchedEffect(yut) { yut.loadRanking() }
    SectionHeader(YutTugLobbyText.yutRankingHeading, trailing = SectionTrailing.Label(YutTugLobbyText.yutRankingRule), padded = true)
    InsetGroup {
        val rows = yut.ranking?.rows?.take(20) ?: emptyList()
        if (rows.isEmpty()) {
            GroupRow(dividerInset = null) {
                Text(if (yut.ranking == null) YutTugLobbyText.rankLoading else YutTugLobbyText.rankEmpty, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
        }
        rows.forEachIndexed { index, row ->
            val id = row.user?.userId ?: ""
            GamesSimpleRankRow(
                rank = row.rank.toInt(), name = YutNoticeText.name(row.user), id = id.ifEmpty { "rank-${row.rank}" },
                url = row.user?.avatarUrl, characterID = row.user?.character,
                value = YutTugLobbyText.yutRankValue(row.wins), detail = YutTugLobbyText.yutRankDetail(row.games),
                isMe = row.isMe == true || (id.isNotEmpty() && id.lowercase() == myUserID?.lowercase()), isLast = index == rows.size - 1,
            )
        }
    }
}

/** '+ 방 만들기' 시트 — 누구나 들어오는 방 / 부른 사람만 고르고 [방 만들기]. 만들면 '내 방' 화면으로 간다(코어가 방을 세운다). */
@Composable
private fun YutMakeRoomSheet(store: GamesStore, yut: YutStore, onDismiss: () -> Unit) {
    val colors = AingTheme.colors
    var isPublic by remember { mutableStateOf(true) }
    GamesSheet(onDismiss) {
        GamesHeaderBar(YutTugLobbyText.makeRoomTitle, onBack = onDismiss, backIcon = AppIcon.Close)
        Column(Modifier.padding(horizontal = AingDimens.sideMargin).padding(top = AingDimens.space2), verticalArrangement = Arrangement.spacedBy(AingDimens.space4)) {
            InsetGroup {
                listOf(true to (YutTugLobbyText.makeRoomPublic to YutTugLobbyText.makeRoomPublicLine), false to (YutTugLobbyText.makeRoomPrivate to YutTugLobbyText.makeRoomPrivateLine))
                    .forEachIndexed { index, (value, texts) ->
                        val picked = isPublic == value
                        GroupRow(
                            Modifier.clickable(role = Role.Button) { isPublic = value }.semantics { selected = picked }
                                .testTag(if (value) YutTags.CREATE_PUBLIC else YutTags.CREATE_PRIVATE),
                            dividerInset = if (index == 1) null else AingDimens.cardPadding, minHeight = 64.dp,
                        ) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(texts.first, style = AingType.type15Strong, color = colors.label)
                                Text(texts.second, style = AingType.type13, color = colors.label2)
                            }
                            AingIcon(if (picked) AppIcon.CheckCircleFill else AppIcon.Circle, contentDescription = null, size = 22.dp, tint = if (picked) colors.accent else colors.label3Text)
                        }
                    }
            }
            PillButton(
                YutTugLobbyText.makeRoomConfirm, Modifier.testTag(YutTags.CREATE_ROOM).padding(bottom = AingDimens.space3), kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true,
                enabled = store.yutEntryBlock == null && !yut.isWorking && !yut.updateRequired,
            ) {
                onDismiss()
                // 스토어 범위로 띄운다 — onDismiss 가 이 시트를 컴포지션에서 빼므로 시트 범위면 응답 전에 취소된다.
                yut.scope.launch { yut.createRoom(isPublic = isPublic) }
            }
        }
    }
}

// MARK: - 방

/** '내 방'(또는 들어간 방) — 머리 부제 '내 방 · 1/2' → 방 사람(두 자리 · 빈 자리) → 안내 한 줄 → [방 닫기][시작] → 부를 사람. */
@Composable
private fun YutRoomView(yut: YutStore, myUserID: String?) {
    val colors = AingTheme.colors
    val room = yut.shownRoom
    // 자리는 들어온 사람만 앉는다(방장 먼저) — 부른 사람은 아래 '부를 사람' 줄의 [부름]으로 보인다(시안 그대로).
    val everyone = room?.members ?: emptyList()
    val members = everyone.filter { it.state == "joined" }.sortedBy { if (it.isHost == true) 0 else 1 }
    val joined = members.size
    val seats = (room?.seatsMax ?: 2).toInt()
    val isHost = yut.isHostOfRoom
    val taken = everyone.mapNotNull { it.user?.userId?.lowercase() }.toSet()
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)
            .padding(top = AingDimens.space2, bottom = AingDimens.space6).testTag(YutTags.ROOM),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        yut.notice?.let { InlineNotice(it, kind = NoticeKind.Info) }
        SectionHeader(YutTugLobbyText.roomMembersHeading, trailing = SectionTrailing.Label(YutTugLobbyText.roomCount(joined, seats)), padded = true)
        InsetGroup {
            val empties = maxOf(0, seats - members.size)
            members.forEachIndexed { index, member ->
                val name = YutNoticeText.name(member.user)
                val id = member.user?.userId ?: "member-$index"
                GroupRow(dividerInset = if (index == members.size - 1 && empties == 0) null else AingDimens.cardPadding + 40.dp + AingDimens.space3, minHeight = 64.dp) {
                    PersonAvatar(name, id, 40.dp, url = member.user?.avatarUrl, characterHint = member.user?.character)
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        PersonName(name, isMe = id.lowercase() == myUserID?.lowercase())
                        Text(YutTugLobbyText.memberLine(member.isHost == true, member.state), style = rowSubtitleStyle(), color = colors.label2)
                    }
                }
            }
            repeat(empties) { index ->
                GroupRow(dividerInset = if (index == empties - 1) null else AingDimens.cardPadding + 40.dp + AingDimens.space3, minHeight = 64.dp) {
                    Canvas(Modifier.size(40.dp)) {
                        val stroke = 2.dp.toPx()
                        drawCircle(colors.label3Text, radius = size.minDimension / 2 - stroke / 2,
                            style = Stroke(width = stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx()))))
                    }
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        Text(YutTugLobbyText.emptySeat, style = rowTitleStyle(), color = colors.label3Text)
                        Text(YutTugLobbyText.emptySeatLine, style = rowSubtitleStyle(), color = colors.label2)
                    }
                }
            }
        }
        Row(Modifier.padding(horizontal = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            AingIcon(AppIcon.Info, contentDescription = null, size = 15.dp, tint = colors.label3Text)
            Text(
                if (isHost) YutTugLobbyText.hostHint(room?.isPublic == true, full = joined >= seats) else YutNoticeText.waitingForHost,
                style = AingType.type12Regular, color = colors.label2,
            )
        }
        if (isHost) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                PillButton(
                    YutTugLobbyText.closeRoom, Modifier.weight(1f).testTag(YutTags.LEAVE_ROOM), kind = PillKind.Gray, size = PillSize.Lg, fillsWidth = true,
                    enabled = !yut.isWorking,
                ) { yut.scope.launch { yut.leaveRoom() } }
                PillButton(
                    YutTugLobbyText.start, Modifier.weight(1f).testTag(YutTags.START), kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true,
                    enabled = joined >= 2 && !yut.isWorking,
                ) { yut.scope.launch { yut.start() } }
            }
        } else {
            PillButton(
                YutTugLobbyText.leaveRoom, Modifier.testTag(YutTags.LEAVE_ROOM), kind = PillKind.Gray, size = PillSize.Lg, fillsWidth = true, enabled = !yut.isWorking,
            ) { yut.scope.launch { yut.leaveRoom() } }
        }
        if (isHost) {
            val users = yut.visibleUsers
            SectionHeader(
                YutTugLobbyText.roomInviteHeading, padded = true,
                trailing = if (users.isEmpty()) SectionTrailing.None else SectionTrailing.Label(YutTugLobbyText.peopleCount(users.size)),
            )
            InsetGroup {
                if (users.isEmpty()) {
                    GroupRow(dividerInset = null) {
                        if (yut.lobby?.users == null) LoadingRow(YutTugLobbyText.roomInviteHeading)
                        else Text("부를 수 있는 사람이 없어요", style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                    }
                }
                users.forEachIndexed { index, user ->
                    val id = user.userId ?: return@forEachIndexed
                    val name = YutNoticeText.name(user)
                    val called = yut.invitedUserIDs.contains(id.lowercase()) || taken.contains(id.lowercase())
                    val enabled = !called && user.canBeInvited && !yut.isWorking && joined < seats
                    GroupRow(Modifier.gameBlockedDim(user.gameBlocked == true), dividerInset = if (index == users.size - 1) null else AingDimens.cardPadding + 40.dp + AingDimens.space3, minHeight = 64.dp) {
                        PersonAvatar(name, id, 40.dp, working = user.isWorking == true, url = user.avatarUrl, characterHint = user.character)
                        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                            PersonName(name)
                            YutTugStatusLine(YutTugLobbyText.yutUserStatus(user), working = user.isWorking == true && user.canBeInvited)
                        }
                        PillButton(
                            if (called) YutTugLobbyText.invitedButton else YutTugLobbyText.invite, Modifier.testTag(YutTags.invite(id)),
                            kind = if (enabled) PillKind.Tinted else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                        ) { yut.scope.launch { yut.invite(id) } }
                    }
                }
            }
        }
    }
}
