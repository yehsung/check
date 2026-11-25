// 계약: server-contract.md §3-6(team_chat_* — 읽음 표시 없음 · 들어온 뒤 글만 · 30일) · §1-11(사진 서명 거절 = 자리) · §13-6 I(탈퇴한 사람) ·
//       §5-2 거르기 3(집중 · 조용한 시간 · 방 알림 끄기) (g1) · 화면 자리 layout-B.md(B안 — 방: 읽음 표시 없음 · 사진 · 길게 눌러 복사/신고 · 종 · ⋯)
// 〔판 10 · WP-12〕 그룹 대화방 한 방. 판정은 스토어(TeamChatStore · TeamChatRules)가 하고 이 화면은 값을 그린다. 입력줄은 1:1 대화와 같은 판정
// (ComposerInputRules — 한글 조합 · 200자 카운터는 자르지 않고 빨강)과 같은 칸 동기화(BindFieldToStore)를 쓴다. 신고 · 차단 시트도 1:1 의 낱말 그대로.
package com.yehsung.aingcheck.ui.screens.groupchat

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportRules
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.rules.text.MessageBody
import com.yehsung.aingcheck.core.rules.text.MessageBodyValidation
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.messages.MessagesComposerRules
import com.yehsung.aingcheck.core.stores.messages.MessagesPhotoLoadState
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatPhotoState
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatRowModel
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoLayout
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoText
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.BindFieldToStore
import com.yehsung.aingcheck.ui.screens.messages.ComposerInputRules
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesPhotoHooks
import com.yehsung.aingcheck.ui.screens.messages.MessagesPhotoViewer
import com.yehsung.aingcheck.ui.screens.messages.SuspendedReportPanel
import com.yehsung.aingcheck.ui.screens.messages.rememberFieldStoreSync
import com.yehsung.aingcheck.ui.screens.messages.rememberPhotoBitmap
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.SheetHeader
import com.yehsung.aingcheck.ui.screens.session.kit.hairlineBorder
import com.yehsung.aingcheck.ui.screens.session.kit.isComposing
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch

/** 방 화면 글자(스토어 문구 밖 — 단추 이름 · 낭독). */
object TeamChatRoomText {
    const val back = "뒤로"
    const val send = "보내기"
    const val sending = "보내는 중"
    const val placeholder = MessagesComposerRules.placeholder
    const val photoPreviewTitle = MessagePhotoText.previewTitle
    const val photoPreviewSend = MessagePhotoText.previewSend
    const val photoPreviewCancel = MessagePhotoText.previewCancel
    const val photoOnlyNote = "사진만 보내요"
}

/**
 * 그룹 대화방(Dest.TeamChat(teamId)). 서 있는 동안 스토어는 그 방이 열렸다고 안다(open/close). 방이 닫히면(`not_member`) [onBack] 으로 빠진다.
 * [onPickPhoto] 는 시스템 사진 고르기(Android 껍데기가 넣는다 — 없으면 [사진] 단추 없음).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TeamChatRoomScreen(store: TeamChatStore, teamID: String, onBack: () -> Unit, modifier: Modifier = Modifier, onPickPhoto: (() -> Unit)? = null) {
    val colors = AingTheme.colors
    DisposableEffect(store, teamID) {
        store.open(teamID)
        onDispose { store.close(teamID) }
    }
    LaunchedEffect(store.closedTeamID) { if (store.closedTeamID == teamID) onBack() }

    var reportTarget by remember(teamID) { mutableStateOf<TeamChatRowModel?>(null) }
    var blockTarget by remember(teamID) { mutableStateOf<TeamChatRowModel?>(null) }
    var viewer by remember(teamID) { mutableStateOf<MessagePhotoAttachment?>(null) }
    val photoHooks = remember(store) {
        MessagesPhotoHooks(
            image = { store.photoImage(it) },
            state = { path ->
                when (store.photoState(path)) {
                    TeamChatPhotoState.loading -> MessagesPhotoLoadState.loading
                    TeamChatPhotoState.loaded -> MessagesPhotoLoadState.loaded
                    TeamChatPhotoState.failed, TeamChatPhotoState.refused -> MessagesPhotoLoadState.failed
                    null -> null
                }
            },
            request = { store.requestPhoto(it) },
            retry = { store.retryPhoto(it) },
            open = { viewer = it },
        )
    }

    Column(modifier.fillMaxSize().background(colors.background).imePadding().testTag(TeamChatTags.ROOM_SCREEN)) {
        RoomTopBar(store, teamID, onBack)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            RoomList(
                store = store,
                teamID = teamID,
                onOpenPhoto = { viewer = it },
                onReport = { reportTarget = it },
                onBlock = { blockTarget = it },
                modifier = Modifier.widthIn(max = READABLE_WIDTH),
            )
        }
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            Box(Modifier.widthIn(max = READABLE_WIDTH)) { RoomComposer(store, teamID, onPickPhoto) }
        }
    }

    store.photoDraft(teamID)?.let { draft ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { store.cancelPhotoDraft() },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = colors.surface,
        ) {
            Column(
                Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin).padding(bottom = 24.dp).testTag(TeamChatTags.PHOTO_PREVIEW),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(TeamChatRoomText.photoPreviewTitle, style = MaterialTheme.typography.titleMedium, color = colors.label)
                val bitmap = rememberPhotoBitmap(draft.encoded.jpeg)
                if (bitmap != null) {
                    Image(bitmap, contentDescription = MessagePhotoText.photoAccessibility, contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxWidth().heightIn(max = 320.dp).clip(RoundedCornerShape(12.dp)))
                }
                Text(TeamChatRoomText.photoOnlyNote, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                store.notice?.let { InlineNotice(it, if (store.noticeIsError) NoticeKind.Warning else NoticeKind.Info) }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    AingButton(TeamChatRoomText.photoPreviewCancel, { store.cancelPhotoDraft() }, kind = AingButtonKind.Gray, enabled = !store.isSending)
                    AingButton(
                        TeamChatRoomText.photoPreviewSend, { store.sendPhoto(teamID) },
                        modifier = Modifier.testTag(TeamChatTags.PHOTO_PREVIEW_SEND), enabled = store.sendOpen && !store.isSending, isBusy = store.isSending,
                    )
                }
            }
        }
    }
    reportTarget?.let { target ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { if (!store.isReporting) reportTarget = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = colors.surface,
        ) {
            TeamChatReportSheet(store, teamID, target, onDone = { reportTarget = null })
        }
    }
    blockTarget?.let { target ->
        val userID = target.sender?.userId
        if (userID == null) {
            blockTarget = null
        } else {
            ModalPresenceMark()
            ModalBottomSheet(
                onDismissRequest = { blockTarget = null },
                sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
                containerColor = colors.surface,
            ) {
                MessagesBlockConfirmSheet(
                    peerName = target.senderName,
                    onConfirm = {
                        blockTarget = null
                        store.block(teamID, userID, target.senderName)
                    },
                    onClose = { blockTarget = null },
                )
            }
        }
    }
    viewer?.let { photo -> MessagesPhotoViewer(photo, photoHooks) { viewer = null } }
}

@Composable
private fun RoomTopBar(store: TeamChatStore, teamID: String, onBack: () -> Unit) {
    val colors = AingTheme.colors
    var menuOpen by remember { mutableStateOf(false) }
    val roomMuted = store.isRoomMuted(teamID)
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(AingDimens.minimumTarget + 4.dp)
                .clickable(role = Role.Button, onClick = onBack)
                .semantics { contentDescription = TeamChatRoomText.back }
                .testTag(TeamChatTags.BACK),
            contentAlignment = Alignment.Center,
        ) { AingIcon(AppIcon.ChevronLeft, null, size = 26.dp, tint = colors.label) }
        Text(
            store.groupName(teamID),
            style = MaterialTheme.typography.titleMedium.copy(fontWeight = FontWeight.SemiBold),
            color = colors.label,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f).padding(horizontal = 4.dp),
        )
        if (store.isEffectivelyMuted(teamID)) {
            AingIcon(AppIcon.NotificationsOff, TeamChatText.mutedMarker, size = 18.dp, tint = colors.label3, modifier = Modifier.testTag(TeamChatTags.MUTED_ICON))
        }
        Box {
            Box(
                Modifier.size(AingDimens.minimumTarget)
                    .clickable(role = Role.Button) { menuOpen = true }
                    .semantics { contentDescription = TeamChatText.menuAccessibility }
                    .testTag(TeamChatTags.MENU),
                contentAlignment = Alignment.Center,
            ) { AingIcon(AppIcon.MoreHoriz, null, size = 22.dp, tint = colors.label) }
            DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                DropdownMenuItem(
                    text = { Text(if (roomMuted) TeamChatText.unmuteAction else TeamChatText.muteAction) },
                    onClick = {
                        menuOpen = false
                        store.setRoomMuted(teamID, !roomMuted)
                    },
                    enabled = !store.isMuting,
                    modifier = Modifier.testTag(TeamChatTags.MUTE_ACTION),
                )
            }
        }
    }
}

@Composable
private fun RoomList(
    store: TeamChatStore,
    teamID: String,
    onOpenPhoto: (MessagePhotoAttachment) -> Unit,
    onReport: (TeamChatRowModel) -> Unit,
    onBlock: (TeamChatRowModel) -> Unit,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    val rows = store.rows(teamID)
    val listState = rememberLazyListState()
    // 새 글이 아래에 붙으면 바닥으로(바닥 근처에 있을 때만 — 위 글을 읽는 중이면 끌어내리지 않는다).
    val newest = rows.lastOrNull()?.messageID
    LaunchedEffect(newest) { if (listState.firstVisibleItemIndex <= 1) listState.scrollToItem(0) }
    LazyColumn(
        modifier.fillMaxSize(),
        state = listState,
        reverseLayout = true,
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 12.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        items(rows.asReversed(), key = { it.messageID }) { row ->
            MessageRow(store, row, onOpenPhoto, onReport, onBlock)
        }
        if (store.roomLoaded && rows.isEmpty()) {
            item("empty") {
                Text(TeamChatText.emptyRoom, style = MaterialTheme.typography.bodyMedium, color = colors.label2,
                    modifier = Modifier.fillMaxWidth().padding(vertical = 24.dp).testTag(TeamChatTags.EMPTY))
            }
        }
        if (!store.roomLoaded) {
            item("loading") {
                if (!store.gateOpen) {
                    // 〔검토〕 문이 닫힌 채 방에 남았다(되돌리기 방송 · 오래된 뒤로 쌓기) — 스토어가 부르지 않으니 도는 표시 대신 한 줄.
                    InlineNotice(TeamChatText.notEnabled, NoticeKind.Info)
                } else if (store.serverUnavailable) {
                    Unit // 서버가 not_enabled · 함수 없음으로 답했다 — 입력줄 위 한 줄(스토어 notice)이 이미 말한다. 도는 표시는 세우지 않는다.
                } else if (store.loadFailed) {
                    InlineNotice(TeamChatText.loadFailed, NoticeKind.Warning)
                } else {
                    Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                    }
                }
            }
        }
        if (store.roomLoaded && store.nextBefore != null) {
            item("older") { OlderRow(store, teamID) }
        }
        item("info") { RoomInfo(store, teamID) }
    }
}

/** 위 끝 — 보이면 이전 쪽을 부른다(실패면 눌러 다시). */
@Composable
private fun OlderRow(store: TeamChatStore, teamID: String) {
    val colors = AingTheme.colors
    LaunchedEffect(store.nextBefore) { if (!store.olderFailed) store.loadOlder(teamID) }
    Box(Modifier.fillMaxWidth().padding(vertical = 8.dp).testTag(TeamChatTags.OLDER), contentAlignment = Alignment.Center) {
        when {
            store.isLoadingOlder -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
                Text(TeamChatText.olderLoading, style = MaterialTheme.typography.labelSmall, color = colors.label2)
            }
            store.olderFailed -> Text(TeamChatText.olderFailed, style = MaterialTheme.typography.labelSmall, color = colors.accent,
                modifier = Modifier.clickable(role = Role.Button) { store.loadOlder(teamID) })
            else -> Text(TeamChatText.olderButton, style = MaterialTheme.typography.labelSmall, color = colors.accent,
                modifier = Modifier.clickable(role = Role.Button) { store.loadOlder(teamID) })
        }
    }
}

/** 맨 위 안내 — 들어온 뒤 글만 · 30일 · (그룹 알림 끔이면 그 한 줄) · 집중 · 조용한 시간 한 줄. */
@Composable
private fun RoomInfo(store: TeamChatStore, teamID: String) {
    val colors = AingTheme.colors
    Column(Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(TeamChatText.joinedOnlyNote, style = MaterialTheme.typography.labelSmall, color = colors.label3)
        if (store.isGroupMuted(teamID)) Text(TeamChatText.groupMutedNote, style = MaterialTheme.typography.labelSmall, color = colors.label3)
        Text(TeamChatText.quietNote, style = MaterialTheme.typography.labelSmall, color = colors.label3)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun MessageRow(
    store: TeamChatStore,
    row: TeamChatRowModel,
    onOpenPhoto: (MessagePhotoAttachment) -> Unit,
    onReport: (TeamChatRowModel) -> Unit,
    onBlock: (TeamChatRowModel) -> Unit,
) {
    val colors = AingTheme.colors
    var menuOpen by remember(row.messageID) { mutableStateOf(false) }
    val clipboard = LocalClipboardManager.current
    val canCopy = !row.isHidden && row.body != null
    val canReport = row.canReport && !store.reportUnavailable
    val hasMenu = canCopy || canReport || row.canBlock
    Row(
        Modifier.fillMaxWidth().testTag(TeamChatTags.bubble(row.messageID)),
        horizontalArrangement = if (row.isMine) Arrangement.End else Arrangement.Start,
        verticalAlignment = Alignment.Top,
    ) {
        if (!row.isMine) {
            SenderAvatar(row)
            Spacer(Modifier.size(8.dp))
        }
        Column(horizontalAlignment = if (row.isMine) Alignment.End else Alignment.Start, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            if (!row.isMine) {
                Text(row.senderName, style = MaterialTheme.typography.labelSmall, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Box {
                val longPress: (() -> Unit)? = if (hasMenu) ({ menuOpen = true }) else null
                when {
                    row.photo != null -> PhotoBubble(store, row, row.photo!!, onOpenPhoto, longPress)
                    row.photoUnshowable -> PhotoRefusedBox(row.messageID)
                    else -> Unit
                }
                if (row.body != null && row.photo == null) TextBubble(row, longPress)
                DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                    if (canCopy) DropdownMenuItem(text = { Text(TeamChatText.copyAction) }, onClick = {
                        menuOpen = false
                        row.body?.let { clipboard.setText(AnnotatedString(it)) }
                    })
                    if (canReport) DropdownMenuItem(text = { Text(TeamChatText.reportAction) }, onClick = {
                        menuOpen = false
                        onReport(row)
                    })
                    if (row.canBlock) DropdownMenuItem(text = { Text(TeamChatText.blockAction) }, onClick = {
                        menuOpen = false
                        onBlock(row)
                    })
                }
            }
            // 사진에 함께 온 글(다른 기기가 설명을 붙였을 때)은 사진 밑에 따로.
            if (row.photo != null && row.body != null) TextBubble(row, null)
        }
    }
}

/** 보낸 사람 얼굴: 탈퇴면 기본 그림, 사진이 없으면 캐릭터 · 머리글자(PersonAvatar 규칙). */
@Composable
private fun SenderAvatar(row: TeamChatRowModel) {
    val colors = AingTheme.colors
    val sender = row.sender
    if (sender == null) {
        Box(Modifier.size(32.dp).background(colors.fill, CircleShape).clearAndSetSemantics { contentDescription = row.senderName }, contentAlignment = Alignment.Center) {
            AingIcon(AppIcon.Person, null, size = 18.dp, tint = colors.label3)
        }
    } else {
        PersonAvatar(row.senderName, sender.userId, sender.avatarUrl, 32.dp, characterHint = sender.character)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TextBubble(row: TeamChatRowModel, onLongPress: (() -> Unit)?) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(16.dp)
    val fill = if (row.isMine) colors.accentFill else colors.surface
    val ink = if (row.isMine) colors.onAccentFill else colors.label
    Box(
        Modifier
            .widthIn(max = 260.dp)
            .background(if (row.isHidden) colors.fill else fill, shape)
            .then(if (row.isMine || row.isHidden) Modifier else Modifier.hairlineBorder(colors.separator, 16.dp, AingDimens.hairline))
            .combinedClickable(onClick = {}, onLongClick = onLongPress)
            .padding(horizontal = 12.dp, vertical = 8.dp),
    ) {
        Text(
            row.body.orEmpty(),
            style = MaterialTheme.typography.bodyMedium.copy(fontStyle = if (row.isHidden) FontStyle.Italic else FontStyle.Normal),
            color = if (row.isHidden) colors.label2 else ink,
        )
    }
}

/** 사진 말풍선 — 받는 중 · 실패(눌러 다시) · **서명 거절 = '사진을 보여 줄 수 없어요' 자리**(다시 받지 않는다 · 오류 띠 아님). */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PhotoBubble(
    store: TeamChatStore,
    row: TeamChatRowModel,
    photo: MessagePhotoAttachment,
    onOpen: (MessagePhotoAttachment) -> Unit,
    onLongPress: (() -> Unit)?,
) {
    val colors = AingTheme.colors
    val (w, h) = MessagePhotoLayout.bubbleSize(photo.width, photo.height, MessagePhotoLayout.phoneMaxWidth, MessagePhotoLayout.phoneMaxHeight)
    val state = store.photoState(photo.path)
    if (state == TeamChatPhotoState.refused) {
        PhotoRefusedBox(row.messageID)
        return
    }
    LaunchedEffect(photo.path) { store.requestPhoto(photo.path) }
    val bitmap = rememberPhotoBitmap(store.photoImage(photo.path))
    val shape = RoundedCornerShape(14.dp)
    Box(
        Modifier
            .size(w.dp, h.dp)
            .clip(shape)
            .background(colors.fill, shape)
            .combinedClickable(
                role = Role.Button,
                onClick = { if (state == TeamChatPhotoState.failed) store.retryPhoto(photo.path) else if (bitmap != null) onOpen(photo) },
                onLongClick = onLongPress,
            )
            .semantics { contentDescription = MessagePhotoText.openLabel }
            .testTag(TeamChatTags.photo(row.messageID)),
        contentAlignment = Alignment.Center,
    ) {
        when {
            bitmap != null -> Image(bitmap, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            state == TeamChatPhotoState.failed -> Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                AingIcon(AppIcon.Refresh, null, size = 16.dp, tint = colors.label2)
                Text(TeamChatText.photoFailed, style = MaterialTheme.typography.labelSmall, color = colors.label2)
            }
            else -> CircularProgressIndicator(Modifier.size(18.dp).semantics { contentDescription = TeamChatText.photoLoading }, strokeWidth = 2.dp)
        }
    }
}

@Composable
private fun PhotoRefusedBox(messageID: Long) {
    val colors = AingTheme.colors
    Box(
        Modifier.size(160.dp, 90.dp).background(colors.fill, RoundedCornerShape(14.dp)).testTag(TeamChatTags.photo(messageID)),
        contentAlignment = Alignment.Center,
    ) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            AingIcon(AppIcon.Image, null, size = 18.dp, tint = colors.label3)
            Text(TeamChatText.photoRefused, style = MaterialTheme.typography.labelSmall, color = colors.label2)
        }
    }
}

/** 입력줄 — 1:1 과 같은 판정(조합 중 확정 뒤 보내기 · 180자부터 카운터 · 200자 넘으면 빨강, 자르지 않음). */
@Composable
private fun RoomComposer(store: TeamChatStore, teamID: String, onPickPhoto: (() -> Unit)?) {
    val colors = AingTheme.colors
    val state = rememberSaveable(teamID, saver = androidx.compose.foundation.text.input.TextFieldState.Saver) {
        androidx.compose.foundation.text.input.TextFieldState(store.draft(teamID))
    }
    val sync = rememberFieldStoreSync(teamID)
    BindFieldToStore(state, sync, read = { store.draft(teamID) }, write = { store.setDraft(it, teamID) })
    // ok 로 보낸 글이 아직 칸에 있으면(한글 조합 중이라 초안 비우기가 칸을 못 덮었을 때) 프로그램 편집으로 비운다 — 조합도 끝난다.
    LaunchedEffect(store.sentCount) {
        val sent = store.lastSentBody ?: return@LaunchedEffect
        if (MessageBody.sanitized(state.text.toString()) == sent) {
            sync.handedOver("")
            state.clearText()
        }
    }
    val text = state.text.toString()
    val composing = state.isComposing
    val counter = MessagesComposerRules.counterText(text)
    val overflowing = ComposerInputRules.isOverflowing(text)
    val sendable = MessageBody.validate(text) is MessageBodyValidation.ok
    val blocked = !store.sendOpen
    val sendEnabled = ComposerInputRules.sendEnabled(composing, store.canSend(teamID) || sendable, store.isSending, focusBlocked = blocked)
    val looksEnabled = ComposerInputRules.sendLooksEnabled(store.isSending, sendEnabled)

    fun send() {
        when (val plan = ComposerInputRules.sendPlan(state.text.toString(), state.isComposing, store.isSending)) {
            ComposerInputRules.SendPlan.None -> Unit
            is ComposerInputRules.SendPlan.Send -> {
                store.setDraft(plan.text, teamID)
                store.send(teamID)
            }
            is ComposerInputRules.SendPlan.CommitThenSend -> {
                store.setDraft(plan.text, teamID)
                store.send(teamID)
            }
        }
    }

    Column(
        Modifier.fillMaxWidth().background(colors.background).padding(horizontal = AingDimens.sideMargin).padding(top = 6.dp, bottom = 8.dp),
        horizontalAlignment = Alignment.End,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        val line = when {
            !gateOf(store).sendEntriesOpen -> TeamChatText.suspended
            else -> store.notice
        }
        line?.let { InlineNotice(it, if (store.noticeIsError || blocked) NoticeKind.Warning else NoticeKind.Info, Modifier.testTag(TeamChatTags.NOTICE)) }
        if (counter != null) {
            Text(counter, style = MaterialTheme.typography.labelSmall, color = if (overflowing) colors.danger else colors.label2,
                modifier = Modifier.padding(end = 8.dp).testTag(TeamChatTags.COUNTER))
        }
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (onPickPhoto != null && store.showsPhotoButton) {
                val enabled = store.canPickPhoto(teamID)
                Box(
                    Modifier.size(MessagesComposerRules.minimumTouchTarget.dp)
                        .clickable(enabled = enabled, role = Role.Button, onClick = onPickPhoto)
                        .semantics { contentDescription = MessagePhotoText.buttonLabel }
                        .testTag(TeamChatTags.PHOTO_BUTTON),
                    contentAlignment = Alignment.Center,
                ) {
                    if (store.photoPreparing) {
                        CircularProgressIndicator(Modifier.size(16.dp), strokeWidth = 2.dp)
                    } else {
                        AingIcon(AppIcon.Image, null, size = 22.dp, tint = if (enabled) colors.accent else colors.label3)
                    }
                }
            }
            val radius = (MessagesComposerRules.minimumTouchTarget / 2).dp
            Row(
                Modifier.weight(1f).background(colors.surface, RoundedCornerShape(radius))
                    .hairlineBorder(if (overflowing) colors.danger else colors.separator, radius, if (overflowing) 1.dp else AingDimens.hairline),
                verticalAlignment = Alignment.Bottom,
            ) {
                AingTextInput(
                    state = state,
                    placeholder = TeamChatRoomText.placeholder,
                    modifier = Modifier.weight(1f).heightIn(min = 44.dp).padding(start = 16.dp, top = 11.dp, bottom = 11.dp, end = 4.dp),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 1, maxHeightInLines = 5),
                    enabled = !blocked,
                    tag = TeamChatTags.COMPOSER_FIELD,
                )
                Box(
                    Modifier.size(MessagesComposerRules.minimumTouchTarget.dp)
                        .clickable(enabled = sendEnabled, role = Role.Button, onClick = ::send)
                        .semantics { contentDescription = if (store.isSending) TeamChatRoomText.sending else TeamChatRoomText.send }
                        .testTag(TeamChatTags.SEND),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(Modifier.size(32.dp).background(if (looksEnabled) colors.accentFill else colors.fill, CircleShape), contentAlignment = Alignment.Center) {
                        if (store.isSending) {
                            CircularProgressIndicator(Modifier.size(14.dp), color = colors.onAccentFill, strokeWidth = 2.dp)
                        } else {
                            AingIcon(AppIcon.ArrowUpward, null, size = 16.dp, tint = if (looksEnabled) colors.onAccentFill else colors.label3)
                        }
                    }
                }
            }
        }
    }
}

private fun gateOf(store: TeamChatStore) = store.context.serverGate

/** 글 신고 시트(report_target 'team_chat') — 1:1 신고와 같은 사유 넷 · 자세히(선택). */
@Composable
private fun TeamChatReportSheet(store: TeamChatStore, teamID: String, target: TeamChatRowModel, onDone: () -> Unit) {
    val colors = AingTheme.colors
    var reasonRaw by rememberSaveable(target.messageID) { mutableStateOf<String?>(null) }
    val reason = reasonRaw?.let { raw -> ContentReportReason.entries.firstOrNull { it.rawValue == raw } }
    val detail = rememberTextFieldState()
    val scope = rememberCoroutineScope()
    val canSubmit = BlockReportRules.canSubmitReport(reason != null, detail.text.toString(), store.isReporting)
    Column(Modifier.fillMaxWidth().background(colors.surface).testTag(TeamChatTags.REPORT_SHEET)) {
        SheetHeader(TeamChatText.reportTitle, { if (!store.isReporting) onDone() }, enabled = !store.isReporting)
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
        ) {
            // 〔판 10 · WP-17〕 정지된 계정은 신고 대신 제보 탭(1:1 신고 시트와 같은 판 — 서버 문이 바뀌면 다시 그린다).
            if (gateOf(store).stateFlow.collectAsState().value.isSuspended) {
                SuspendedReportPanel(onDone)
                return@Column
            }
            Text(TeamChatText.reportLede, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
            Text(BlockReportText.reportReasonHeader, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            for (r in ContentReportReason.entries) {
                val selected = r == reason
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 44.dp).clickable(role = Role.RadioButton) { reasonRaw = r.rawValue },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    AingIcon(if (selected) AppIcon.CheckCircleFill else AppIcon.Circle, null, size = 20.dp, tint = if (selected) colors.accent else colors.label3)
                    Text(r.label, style = MaterialTheme.typography.bodyLarge, color = colors.label)
                }
            }
            Text(BlockReportText.reportDetailHeader, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            Box(Modifier.fillMaxWidth().background(colors.background, RoundedCornerShape(10.dp)).padding(12.dp)) {
                AingTextInput(state = detail, placeholder = BlockReportText.reportDetailPlaceholder,
                    lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 2, maxHeightInLines = 5))
            }
            store.notice?.takeIf { store.noticeIsError }?.let { InlineNotice(it, NoticeKind.Warning) }
            Text(BlockReportText.reviewPromise, style = MaterialTheme.typography.labelSmall, color = colors.label3)
            AingButton(
                if (store.isReporting) BlockReportText.reportSending else BlockReportText.reportSubmit,
                {
                    scope.launch { if (store.report(teamID, target, reason, detail.text.toString())) onDone() }
                },
                modifier = Modifier.testTag(TeamChatTags.REPORT_SUBMIT),
                fillsWidth = true,
                enabled = canSubmit,
                isBusy = store.isReporting,
            )
        }
    }
}
