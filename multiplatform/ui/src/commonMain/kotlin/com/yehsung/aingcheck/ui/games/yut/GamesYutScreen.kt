// 원본: Sources/check/YutPanel.swift · YutBoardView.swift @ 9c3e0f9f(feat/aing-yut — 아잉 윷놀이 1:1) — Android
//
// 아잉 윷놀이 1:1 폰 화면 하나 — 로비(받은 초대 · 연습 · 방 만들기 · 공개 방 · 전적 · 순위) → 방(멤버 · 부르기 · 시작) → 판(말판 · 윷 · 고르기) → 결과.
// 상태 · 판정 · 보고는 전부 코어 [YutStore] 다. 이 파일은 그리기와 손짓만 한다. 말판 · 말 · 윷가락은 직접 그린 도형만 쓴다(맥 그림과 같은 색).
// 판 위 말은 캐릭터(아잉이)로 그린다 — 얼굴 규칙(목록 · 대화는 사진, 무대 · 게임 판은 캐릭터). 로비 · 방 · 순위 줄은 사진 주소를 넘긴다.
// 수명은 직접 코어를 부르지 않는다 — 나타남 → GamesStore.yutScreenDidAppear(), 사라짐 → …DidDisappear() 뿐이다.
// 루비를 걸지 않는다 — 판돈 깃발과 상관없이 방 · 초대 · 참가가 보인다(대표 #d_Z2rb2dQABrTX).
package com.yehsung.aingcheck.ui.games.yut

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

object YutTags {
    const val LOBBY: String = "yut.lobby"
    const val ROOM: String = "yut.room"
    const val MATCH: String = "yut.match"
    const val BOARD: String = "yut.board"
    const val PRACTICE: String = "yut.practice"
    const val CREATE_PRIVATE: String = "yut.create.private"
    const val CREATE_PUBLIC: String = "yut.create.public"
    const val START: String = "yut.start"
    const val LEAVE_ROOM: String = "yut.leaveRoom"
    const val THROW: String = "yut.throw"
    const val ENTER: String = "yut.enter"
    const val LEAVE_MATCH: String = "yut.leaveMatch"
    const val COME_BACK: String = "yut.comeBack"
    const val BACK_TO_LOBBY: String = "yut.backToLobby"
    const val AGAIN: String = "yut.again"
    fun join(roomID: String): String = "yut.join.$roomID"
    fun decline(roomID: String): String = "yut.decline.$roomID"
    fun invite(userID: String): String = "yut.invite.$userID"
    fun pending(index: Int): String = "yut.pending.$index"
    fun token(side: Int, pos: Int): String = "yut.token.$side.$pos"
    fun react(key: String): String = "yut.react.$key"
}

/** 말판 · 말 색(맥 `YutPalette` 와 같은 값). */
internal object YutPalette {
    val paper = Color(0xFFF5EBD6)
    val paperEdge = Color(0xFFD6C4A8)
    val ink = Color(0xFF544538)
    val station = Color(0xFFFCF7ED)
    val bigStation = Color(0xFFEDD6B3)
    val highlight = Color(0xFFFFD140)
    val stickBack = Color(0xFF8C5C38)
    val stickFlat = Color(0xFFF7E6BD)
    val cheek = Color(0x8CFF8FB3)

    fun side(side: Int): Color = when (side) {
        0 -> Color(0xFF5494F5)
        1 -> Color(0xFFFA9445)
        2 -> Color(0xFF5CC77A)
        else -> Color(0xFFB37AED)
    }
}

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
) {
    DisposableEffect(store) {
        store.yutScreenDidAppear()
        onDispose { store.yutScreenDidDisappear() }
    }
    val colors = AingTheme.colors
    Column(modifier.fillMaxSize().background(colors.background)) {
        GamesHeaderBar(YutNoticeText.title, subtitle = YutNoticeText.noStake, onBack = onBack)
        val table = yut.table
        when (yut.screen) {
            YutScreen.lobby -> YutLobby(store, yut, myUserID)
            YutScreen.room -> YutRoomView(yut, myUserID)
            YutScreen.playing, YutScreen.finished ->
                if (table != null) YutTableView(yut, table, Modifier.fillMaxSize().testTag(YutTags.MATCH)) else YutLobby(store, yut, myUserID)
        }
    }
}

// MARK: - 로비

@Composable
private fun YutLobby(store: GamesStore, yut: YutStore, myUserID: String?) {
    val colors = AingTheme.colors
    val blockedBy = store.yutEntryBlock
    val canAct = blockedBy == null && !yut.isWorking && !yut.updateRequired
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)
            .padding(top = AingDimens.space2, bottom = AingDimens.space6).testTag(YutTags.LOBBY),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        Text(
            YutNoticeText.cardSubtitle, style = MaterialTheme.typography.bodySmall, color = colors.label2,
            modifier = Modifier.padding(horizontal = AingDimens.titleMargin - AingDimens.sideMargin),
        )
        yut.notice?.let { InlineNotice(it, kind = NoticeKind.Info) }
        GamesBusyText.entryBlockNotice(blockedBy, GamesBusyGame.yut)?.let { InlineNotice(it, kind = NoticeKind.Warning) }
        if (yut.updateRequired) InlineNotice(YutNoticeText.updateRequired, kind = NoticeKind.Error)
        val invites = yut.visibleInvites
        if (invites.isNotEmpty()) {
            SectionHeader(YutNoticeText.invitesTitle, padded = true)
            InsetGroup {
                invites.forEachIndexed { index, room ->
                    YutRoomRow(room, last = index == invites.size - 1) {
                        PillButton(
                            YutNoticeText.decline, Modifier.testTag(YutTags.decline(room.id)), kind = PillKind.Gray, size = PillSize.Sm, enabled = !yut.isWorking,
                        ) { yut.scope.launch { yut.decline(room.id) } }
                        PillButton(
                            YutNoticeText.join, Modifier.testTag(YutTags.join(room.id)), kind = PillKind.Filled, size = PillSize.Sm, enabled = canAct,
                        ) { yut.scope.launch { yut.join(room.id) } }
                    }
                }
            }
        }
        SectionHeader(YutNoticeText.practiceTitle, padded = true)
        InsetGroup {
            Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(YutNoticeText.practiceDetail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                PillButton(
                    YutNoticeText.startPractice, Modifier.testTag(YutTags.PRACTICE), kind = PillKind.Tinted, fillsWidth = true,
                    enabled = blockedBy == null,
                ) { yut.startPractice() }
            }
        }
        SectionHeader(YutNoticeText.roomTitle, padded = true)
        InsetGroup {
            Column(Modifier.fillMaxWidth().padding(AingDimens.cardPadding), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(YutNoticeText.roomDetail, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    PillButton(
                        YutNoticeText.makePrivateRoom, Modifier.weight(1f).testTag(YutTags.CREATE_PRIVATE), kind = PillKind.Filled, fillsWidth = true,
                        enabled = canAct,
                    ) { yut.scope.launch { yut.createRoom(isPublic = false) } }
                    PillButton(
                        YutNoticeText.makePublicRoom, Modifier.weight(1f).testTag(YutTags.CREATE_PUBLIC), kind = PillKind.Tinted, fillsWidth = true,
                        enabled = canAct,
                    ) { yut.scope.launch { yut.createRoom(isPublic = true) } }
                }
            }
        }
        SectionHeader(YutNoticeText.publicRoomsTitle, padded = true)
        InsetGroup {
            val rooms = yut.visiblePublicRooms
            if (rooms.isEmpty()) {
                GroupRow(dividerInset = null) {
                    if (yut.lobby == null) LoadingRow(YutNoticeText.publicRoomsTitle)
                    else Text(YutNoticeText.noPublicRooms, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                }
            }
            rooms.forEachIndexed { index, room ->
                YutRoomRow(room, last = index == rooms.size - 1) {
                    PillButton(
                        YutNoticeText.join, Modifier.testTag(YutTags.join(room.id)), kind = PillKind.Tinted, size = PillSize.Sm, enabled = canAct,
                    ) { yut.scope.launch { yut.join(room.id) } }
                }
            }
        }
        // 순위 응답의 내 줄(전적 + 등수, 한 응답이라 서로 맞다)을 먼저, 없으면 로비 전적(맥과 같다).
        val record = yut.ranking?.me ?: yut.lobby?.me?.record
        if (record != null) {
            SectionHeader(YutNoticeText.recordTitle, padded = true)
            InsetGroup {
                GroupRow(dividerInset = null) {
                    Text(
                        YutNoticeText.record(record.wins, record.games) + (record.rank?.let { " · ${it}등" } ?: ""),
                        style = MaterialTheme.typography.titleMedium.copy(fontFeatureSettings = TNUM), color = colors.label,
                    )
                }
            }
        }
        YutRankingSection(yut, myUserID)
    }
}

/** 방 한 줄(받은 초대 · 공개 방). 오른쪽 단추는 [trailing]. */
@Composable
private fun YutRoomRow(room: YutRoom, last: Boolean, trailing: @Composable () -> Unit) {
    val colors = AingTheme.colors
    val name = YutNoticeText.name(room.host)
    GroupRow(dividerInset = if (last) null else AingDimens.cardPadding + 36.dp + AingDimens.space3, minHeight = 56.dp) {
        PersonAvatar(name, room.host?.userId ?: room.id, 36.dp, url = room.host?.avatarUrl, characterHint = room.host?.character)
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
            PersonName(YutNoticeText.hostRoom(name))
            Text(
                YutNoticeText.roomCount((room.joinedCount ?: 1).toInt(), (room.seatsMax ?: 2).toInt()) + " · " + YutNoticeText.oneOnOne,
                style = rowSubtitleStyle().copy(fontFeatureSettings = TNUM), color = colors.label2,
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { trailing() }
    }
}

/** 순위(이긴 판 수) — 맥 · 아이폰과 같은 서버(`yut_ranking`). 위 20줄. */
@Composable
private fun YutRankingSection(yut: YutStore, myUserID: String?) {
    val colors = AingTheme.colors
    LaunchedEffect(yut) { yut.loadRanking() }
    SectionHeader(YutNoticeText.rankingTitle, trailing = SectionTrailing.Label("이긴 판"), padded = true)
    InsetGroup {
        val rows = yut.ranking?.rows?.take(20) ?: emptyList()
        if (rows.isEmpty()) {
            GroupRow(dividerInset = null) {
                if (yut.ranking == null) LoadingRow(YutNoticeText.rankLoading)
                else Text("아직 순위가 없어요", style = MaterialTheme.typography.bodySmall, color = colors.label2)
            }
        }
        rows.forEachIndexed { index, row ->
            val id = row.user?.userId ?: ""
            val name = YutNoticeText.name(row.user)
            val isMe = row.isMe == true || (id.isNotEmpty() && id.lowercase() == myUserID?.lowercase())
            GroupRow(dividerInset = if (index == rows.size - 1) null else AingDimens.cardPadding, minHeight = 48.dp, isHighlighted = isMe) {
                Text(
                    "${row.rank}", style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Bold, fontFeatureSettings = TNUM),
                    color = colors.label, modifier = Modifier.width(28.dp), textAlign = TextAlign.Center,
                )
                PersonAvatar(name, id.ifEmpty { "rank-$index" }, 28.dp, url = row.user?.avatarUrl, characterHint = row.user?.character)
                PersonName(name, Modifier.weight(1f), isMe = isMe)
                Text(
                    "${row.wins}승 · ${row.games}판",
                    style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold, fontFeatureSettings = TNUM), color = colors.label2,
                )
            }
        }
    }
}

// MARK: - 방

@Composable
private fun YutRoomView(yut: YutStore, myUserID: String?) {
    val colors = AingTheme.colors
    val room = yut.shownRoom
    val members = room?.members ?: emptyList()
    val joined = members.count { it.state == "joined" }
    val hostName = YutNoticeText.name(room?.host)
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin)
            .padding(top = AingDimens.space2, bottom = AingDimens.space6).testTag(YutTags.ROOM),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        Text(YutNoticeText.hostRoom(hostName), style = MaterialTheme.typography.titleLarge.copy(fontWeight = FontWeight.Bold), color = colors.label)
        Text(
            YutNoticeText.roomCount(joined, (room?.seatsMax ?: 2).toInt()) + " · " + YutNoticeText.oneOnOne +
                (if (room?.isPublic == true) " · 공개 방" else " · 초대한 사람만"),
            style = MaterialTheme.typography.bodySmall.copy(fontFeatureSettings = TNUM), color = colors.label2,
        )
        yut.notice?.let { InlineNotice(it, kind = NoticeKind.Info) }
        InsetGroup {
            members.forEachIndexed { index, member ->
                val name = YutNoticeText.name(member.user)
                val id = member.user?.userId ?: "member-$index"
                GroupRow(dividerInset = if (index == members.size - 1) null else AingDimens.cardPadding + 36.dp + AingDimens.space3, minHeight = 56.dp) {
                    PersonAvatar(name, id, 36.dp, url = member.user?.avatarUrl, characterHint = member.user?.character)
                    Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        PersonName(name, isMe = id.lowercase() == myUserID?.lowercase())
                        Text(
                            (if (member.isHost == true) "방장 · " else "") + (if (member.state == "invited") "부르는 중" else "들어옴"),
                            style = rowSubtitleStyle(), color = colors.label2,
                        )
                    }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            if (yut.isHostOfRoom) {
                PillButton(
                    YutNoticeText.start, Modifier.weight(1f).testTag(YutTags.START), kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true,
                    enabled = joined >= 2 && !yut.isWorking,
                ) { yut.scope.launch { yut.start() } }
            } else {
                Text(YutNoticeText.waitingForHost, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.weight(1f))
            }
            PillButton(
                if (yut.isHostOfRoom) YutNoticeText.closeRoom else YutNoticeText.leaveRoom, Modifier.testTag(YutTags.LEAVE_ROOM),
                kind = PillKind.Gray, size = PillSize.Lg, enabled = !yut.isWorking,
            ) { yut.scope.launch { yut.leaveRoom() } }
        }
        if (yut.isHostOfRoom) {
            SectionHeader(DuelGroupText.lobbyTitle(YutNoticeText.inviteTitle, false), padded = true)
            InsetGroup {
                val users = yut.visibleUsers
                if (users.isEmpty()) {
                    GroupRow(dividerInset = null) {
                        if (yut.lobby == null) LoadingRow(YutNoticeText.inviteTitle)
                        else Text("부를 수 있는 사람이 없어요", style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                    }
                }
                users.forEachIndexed { index, user ->
                    val id = user.userId ?: return@forEachIndexed
                    val name = YutNoticeText.name(user)
                    val already = yut.invitedUserIDs.contains(id.lowercase()) || members.any { it.user?.userId?.lowercase() == id.lowercase() }
                    val enabled = !already && user.canBeInvited && !yut.isWorking && joined < 2
                    GroupRow(Modifier.gameBlockedDim(user.gameBlocked == true), dividerInset = if (index == users.size - 1) null else AingDimens.cardPadding + 36.dp + AingDimens.space3, minHeight = 56.dp) {
                        PersonAvatar(name, id, 36.dp, working = user.isWorking == true, url = user.avatarUrl, characterHint = user.character)
                        Column(Modifier.weight(1f).semantics(mergeDescendants = true) { }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
                            PersonName(name)
                            Text(YutNoticeText.userStatus(user), style = rowSubtitleStyle(), color = colors.label2)
                        }
                        PillButton(
                            if (already) YutNoticeText.invited else YutNoticeText.invite, Modifier.testTag(YutTags.invite(id)),
                            kind = if (enabled) PillKind.Tinted else PillKind.Gray, size = PillSize.Sm, enabled = enabled,
                        ) { yut.scope.launch { yut.invite(id) } }
                    }
                }
            }
        }
    }
}

// MARK: - 판

/**
 * 판 화면. 말판 위 말(내 차례 · 고르기 단계에서 빛나는 것)을 누르면 그 말을 움직인다. 대기 말은 [새 말 올리기] 단추로 올린다(맥과 같은 길).
 * 고른 결과([chosen])가 쓸 수 없는 결과면 쓸 수 있는 첫 결과로 둔다.
 */
@Composable
private fun YutTableView(yut: YutStore, table: YutTable, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val g = table.game
    var chosen by remember(table.matchID) { mutableStateOf<YutThrow?>(null) }
    val usable = table.legal.map { it.result }
    val selected = chosen?.takeIf { it in usable } ?: g.pending.firstOrNull { it in usable }
    var confirmingLeave by remember { mutableStateOf(false) }
    Box(modifier) {
        Column(
            Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.space2),
            verticalArrangement = Arrangement.spacedBy(AingDimens.space3),
        ) {
            YutSeats(table)
            YutBoardView(table, selected, Modifier.fillMaxWidth().aspectRatio(1f).testTag(YutTags.BOARD)) { move ->
                yut.scope.launch { yut.choose(move) }
            }
            Text(
                YutNoticeText.turnLine(table), style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.Bold), color = colors.label,
                modifier = Modifier.semantics { contentDescription = YutNoticeText.turnLine(table) },
            )
            yut.notice?.let { Text(it, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.Medium), color = colors.accent) }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                YutSticks(g.lastThrow, 64.dp)
                Column {
                    Text(g.lastThrow?.label ?: " ", style = MaterialTheme.typography.headlineMedium.copy(fontWeight = FontWeight.Black), color = colors.label)
                    YutSecondsLeft(yut, table)
                }
            }
            if (g.pending.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    g.pending.forEachIndexed { index, t ->
                        val canUse = t in usable
                        val isPicked = selected == t
                        val shape = RoundedCornerShape(50)
                        Box(
                            Modifier.heightIn(min = 36.dp).clip(shape)
                                .background(if (isPicked) YutPalette.highlight else colors.surface, shape)
                                .then(if (isPicked) Modifier.border(1.5.dp, YutPalette.ink.copy(alpha = 0.4f), shape) else Modifier)
                                .clickable(enabled = canUse, role = Role.Button) { chosen = t }
                                .semantics { this.selected = isPicked }
                                .padding(horizontal = 16.dp)
                                .testTag(YutTags.pending(index)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                t.label, style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.Bold),
                                color = if (isPicked) YutPalette.ink else if (canUse) colors.label else colors.label3Text,
                            )
                        }
                    }
                }
            }
            PillButton(
                YutNoticeText.throwButton, Modifier.testTag(YutTags.THROW), kind = PillKind.Filled, size = PillSize.Lg, fillsWidth = true,
                enabled = table.isMyTurn && g.phase == YutPhase.throwing && !yut.isWorking,
            ) { yut.scope.launch { yut.throwSticks() } }
            val enter = selected?.let { s -> table.legal.firstOrNull { it.result == s && g.pieces[g.turnSide][it.piece].isHome } }
            if (enter != null) {
                PillButton(
                    "${YutNoticeText.newPiece} 올리기 (${g.homeCount(g.turnSide)})", Modifier.testTag(YutTags.ENTER), kind = PillKind.Tinted,
                    size = PillSize.Lg, fillsWidth = true, enabled = !yut.isWorking,
                ) { yut.scope.launch { yut.choose(enter) } }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                val mine = table.mySeat
                if (!table.isPractice && mine != null && table.isAway(mine) && !table.isFinished) {
                    PillButton(YutNoticeText.comeBack, Modifier.testTag(YutTags.COME_BACK), kind = PillKind.Filled, size = PillSize.Sm) {
                        yut.scope.launch { yut.comeBack() }
                    }
                }
                if (!table.isPractice && !table.isFinished) {
                    YutWire.reactionKeys.take(4).zip(listOf("😄", "❤️", "😢", "😠")).forEach { (key, face) ->
                        Box(
                            Modifier.size(40.dp).clip(CircleShape).clickable(role = Role.Button) { yut.scope.launch { yut.react(key) } }
                                .semantics { contentDescription = "반응 $face" }.testTag(YutTags.react(key)),
                            contentAlignment = Alignment.Center,
                        ) { Text(face, fontSize = 20.sp) }
                    }
                }
                Spacer(Modifier.weight(1f))
                if (!table.isFinished) {
                    TextButton(onClick = {
                        if (table.isPractice) yut.leavePractice() else confirmingLeave = true
                    }, modifier = Modifier.testTag(YutTags.LEAVE_MATCH)) { Text(YutNoticeText.leaveGame, color = colors.label2) }
                }
            }
        }
        if (table.isFinished) YutResultCard(yut, table, Modifier.align(Alignment.Center).padding(AingDimens.sideMargin))
    }
    if (confirmingLeave) {
        AlertDialog(
            onDismissRequest = { confirmingLeave = false },
            title = { Text(YutNoticeText.leaveConfirm) },
            text = { Text(YutNoticeText.leaveWarning) },
            confirmButton = {
                TextButton(onClick = {
                    confirmingLeave = false
                    yut.scope.launch {
                        yut.leaveMatch()
                        yut.backToLobby()
                    }
                }) { Text(YutNoticeText.leaveGame) }
            },
            dismissButton = { TextButton(onClick = { confirmingLeave = false }) { Text("계속하기") } },
        )
    }
}

/** 남은 결정 시간(서버 판 · 내 차례만). 1초마다 다시 읽는다. */
@Composable
private fun YutSecondsLeft(yut: YutStore, table: YutTable) {
    if (table.isPractice || !table.isMyTurn) return
    var seconds by remember(table.dueAtMs) { mutableIntStateOf(yut.secondsLeft(yut.clock()) ?: 0) }
    LaunchedEffect(table.dueAtMs) {
        while (true) {
            seconds = yut.secondsLeft(yut.clock()) ?: 0
            delay(500)
        }
    }
    Text(
        YutNoticeText.secondsLeft(seconds), style = MaterialTheme.typography.bodyMedium.copy(fontFeatureSettings = TNUM),
        color = if (seconds <= 5) AingTheme.colors.danger else AingTheme.colors.label2,
    )
}

@Composable
private fun YutSeats(table: YutTable) {
    val colors = AingTheme.colors
    val g = table.game
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        for (seat in 0 until g.setup.players) {
            val side = g.setup.side(seat)
            val isTurn = seat == g.turnSeat && !table.isFinished
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                    .background(if (isTurn) YutPalette.side(side).copy(alpha = 0.18f) else Color.Transparent)
                    .padding(horizontal = 10.dp, vertical = 6.dp)
                    .semantics(mergeDescendants = true) { },
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                YutToken(side, 1, 22.dp)
                Text(
                    table.seatName(seat), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = if (seat == table.mySeat) FontWeight.Bold else FontWeight.Normal),
                    color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false),
                )
                if (table.isAway(seat)) Text("자리 비움", style = MaterialTheme.typography.labelSmall, color = colors.pending)
                Spacer(Modifier.weight(1f))
                Text(
                    YutNoticeText.piecesOut(g.outCount(side), g.setup.piecesPerSide),
                    style = MaterialTheme.typography.labelMedium.copy(fontFeatureSettings = TNUM), color = colors.label2,
                )
            }
        }
    }
}

/** 끝난 판 카드 — 결과 한 줄 · 등수 · [한 판 더](연습판) · [처음으로]. */
@Composable
private fun YutResultCard(yut: YutStore, table: YutTable, modifier: Modifier) {
    val g = table.game
    Column(
        modifier.clip(RoundedCornerShape(18.dp)).background(Color.Black.copy(alpha = 0.84f)).padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text(YutNoticeText.turnLine(table), style = MaterialTheme.typography.headlineSmall.copy(fontWeight = FontWeight.Black), color = Color.White)
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            (0 until g.setup.players).sortedBy { table.ranks[it] ?: 9 }.forEach { seat ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(table.ranks[seat]?.let { "${it}등" } ?: "–", color = Color.White, modifier = Modifier.width(40.dp))
                    YutToken(g.setup.side(seat), 1, 22.dp)
                    Text(table.seatName(seat), color = Color.White)
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (table.isPractice) {
                PillButton(YutNoticeText.playAgain, Modifier.testTag(YutTags.AGAIN), kind = PillKind.Filled) { yut.startPractice() }
            }
            PillButton(YutNoticeText.backToLobby, Modifier.testTag(YutTags.BACK_TO_LOBBY), kind = PillKind.Gray) { yut.backToLobby() }
        }
    }
}

// MARK: - 말판 · 말 · 윷가락 그림

/** 말판(정사각). 판 위 말은 묶음(같은 편 · 같은 자리)마다 하나로 그리고, 이번에 움직일 수 있는 묶음만 누를 수 있다. */
@Composable
private fun YutBoardView(table: YutTable, selected: YutThrow?, modifier: Modifier, onPick: (YutMove) -> Unit) {
    val g = table.game
    val pickable = if (selected != null && table.isMyTurn && g.phase == YutPhase.moving) table.legal.filter { it.result == selected } else emptyList()
    val destinations = pickable.map { if (it.to == YutBoard.out) 0 else it.to }.toSet()
    BoxWithConstraints(
        modifier.clip(RoundedCornerShape(20.dp)).background(YutPalette.paper).border(3.dp, YutPalette.paperEdge, RoundedCornerShape(20.dp)),
    ) {
        val side = maxWidth
        val inset = side * 0.08f
        val span = side - inset * 2
        fun at(pos: Int): Pair<Dp, Dp> {
            val (x, y) = YutBoard.point(pos)
            return (inset + span * x.toFloat()) to (inset + span * y.toFloat())
        }
        Canvas(Modifier.fillMaxSize().clearAndSetSemantics { contentDescription = YutNoticeText.title + " 말판" }) {
            val px = size.width
            val i = px * 0.08f
            val s = px - i * 2
            fun p(pos: Int): Offset {
                val (x, y) = YutBoard.point(pos)
                return Offset(i + s * x.toFloat(), i + s * y.toFloat())
            }
            val lines = Path().apply {
                moveTo(p(0).x, p(0).y)
                for (pos in listOf(5, 10, 15, 0)) lineTo(p(pos).x, p(pos).y)
                moveTo(p(5).x, p(5).y); lineTo(p(15).x, p(15).y)
                moveTo(p(10).x, p(10).y); lineTo(p(0).x, p(0).y)
            }
            drawPath(lines, YutPalette.ink.copy(alpha = 0.55f), style = Stroke(width = px * 0.009f, cap = StrokeCap.Round))
            val small = px * 0.04f
            val big = px * 0.063f
            for (pos in 0 until YutBoard.stationCount) {
                val isBig = YutBoard.isBigStation(pos)
                val r = if (isBig) big else small
                drawCircle(if (isBig) YutPalette.bigStation else YutPalette.station, r, p(pos))
                drawCircle(YutPalette.ink.copy(alpha = 0.7f), r, p(pos), style = Stroke(width = if (isBig) px * 0.007f else px * 0.0045f))
            }
            for (pos in destinations) {
                drawCircle(
                    YutPalette.highlight, big * 1.05f, p(pos),
                    style = Stroke(width = px * 0.009f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(px * 0.015f, px * 0.012f))),
                )
            }
        }
        val (sx, sy) = at(0)
        Text(
            "참먹이", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = YutPalette.ink,
            modifier = Modifier.offset(x = sx - 18.dp, y = sy + side * 0.07f).clearAndSetSemantics { },
        )
        val tokenSize = side * 0.1f
        for (s in g.pieces.indices) {
            val byPos = LinkedHashMap<Int, MutableList<Int>>()
            g.pieces[s].forEachIndexed { j, piece -> if (piece.isOnBoard) byPos.getOrPut(piece.pos) { mutableListOf() }.add(j) }
            for ((pos, pieces) in byPos.entries.sortedBy { it.key }) {
                val move = if (s == g.turnSide) pickable.firstOrNull { m -> pieces.any { it in m.group } } else null
                val (x, y) = at(pos)
                Box(
                    Modifier.offset(x = x - tokenSize / 2 - 6.dp, y = y - tokenSize / 2 - 6.dp).size(tokenSize + 12.dp)
                        .then(if (move != null) Modifier.clickable(role = Role.Button) { onPick(move) } else Modifier)
                        .semantics { contentDescription = "${table.sideName(s)} 말 ${pieces.size}개" }
                        .testTag(YutTags.token(s, pos)),
                    contentAlignment = Alignment.Center,
                ) {
                    YutToken(s, pieces.size, tokenSize, glowing = move != null)
                }
            }
        }
    }
}

/** 아잉이 말 하나(편 색 · 동글 몸 · 두 눈 · 볼 · 업힌 수). */
@Composable
private fun YutToken(side: Int, count: Int, size: Dp, glowing: Boolean = false) {
    Box(Modifier.size(size + 10.dp).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
        Canvas(Modifier.size(size + 10.dp)) { drawAing(side, glowing) }
        if (count > 1) {
            Text(
                "×$count", fontSize = (size.value * 0.34f).coerceAtLeast(9f).sp, fontWeight = FontWeight.Black, color = Color.White,
                modifier = Modifier.align(Alignment.TopEnd).clip(RoundedCornerShape(50)).background(Color.Black.copy(alpha = 0.7f)).padding(horizontal = 3.dp),
            )
        }
    }
}

private fun DrawScope.drawAing(side: Int, glowing: Boolean) {
    val c = Offset(size.width / 2, size.height / 2)
    val body = size.width - 10.dp.toPx()
    if (glowing) drawCircle(YutPalette.highlight, body / 2 + 4.dp.toPx(), c, style = Stroke(width = 3.dp.toPx()))
    val w = body
    val h = body * 0.92f
    val topLeft = Offset(c.x - w / 2, c.y - h / 2)
    drawOval(Color.Black.copy(alpha = 0.2f), topLeft + Offset(0f, 1.5.dp.toPx()), Size(w, h))
    drawOval(YutPalette.side(side), topLeft, Size(w, h))
    drawOval(Color.Black.copy(alpha = 0.25f), topLeft, Size(w, h), style = Stroke(width = 1.2.dp.toPx()))
    val eyeW = body * 0.09f
    val eyeH = body * 0.17f
    val eyeY = c.y - body * 0.04f
    for (dx in listOf(-body * 0.145f, body * 0.145f)) {
        drawRoundRect(
            Color.Black.copy(alpha = 0.78f), Offset(c.x + dx - eyeW / 2, eyeY - eyeH / 2), Size(eyeW, eyeH),
            androidx.compose.ui.geometry.CornerRadius(eyeW / 2),
        )
    }
    for (dx in listOf(-body * 0.265f, body * 0.265f)) drawCircle(YutPalette.cheek, body * 0.075f, Offset(c.x + dx, c.y + body * 0.1f))
}

/** 윷가락 넷(마지막 결과). 배(평평한 쪽)는 밝게 · 등은 어둡게. 빽도는 0번 가락에 '뒤' 표시. */
@Composable
private fun YutSticks(result: YutThrow?, height: Dp) {
    val label = result?.let { "윷가락 ${it.label}" } ?: "윷가락"
    Row(
        Modifier.clearAndSetSemantics { contentDescription = label },
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        for (i in 0 until 4) {
            val flat = result?.sticksFlat?.get(i) ?: false
            Box(Modifier.width(18.dp).height(height), contentAlignment = Alignment.BottomCenter) {
                Canvas(Modifier.fillMaxSize()) {
                    val alpha = if (result == null) 0.35f else 1f
                    val shape = androidx.compose.ui.geometry.CornerRadius(7.dp.toPx())
                    drawRoundRect((if (flat) YutPalette.stickFlat else YutPalette.stickBack).copy(alpha = alpha), cornerRadius = shape)
                    drawRoundRect(Color.Black.copy(alpha = 0.35f * alpha), cornerRadius = shape, style = Stroke(width = 1.2.dp.toPx()))
                    if (flat) {
                        val x = size.width / 2
                        val arm = size.width * 0.18f
                        for (k in 1..3) {
                            val y = size.height * k / 4f
                            drawLine(YutPalette.ink.copy(alpha = 0.6f), Offset(x - arm, y - arm), Offset(x + arm, y + arm), 1.5.dp.toPx())
                            drawLine(YutPalette.ink.copy(alpha = 0.6f), Offset(x + arm, y - arm), Offset(x - arm, y + arm), 1.5.dp.toPx())
                        }
                    }
                }
                if (i == 0 && result == YutThrow.backDo) {
                    Text("뒤", fontSize = 10.sp, fontWeight = FontWeight.Black, color = Color(0xCCE53935), modifier = Modifier.padding(bottom = 4.dp))
                }
            }
        }
    }
}
