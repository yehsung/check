// 계약: server-contract.md §3-6(team_chat_* — 읽음 표시 없음 · 들어온 뒤 글만 · 30일) · §1-11(사진 서명 거절 = 자리) · §13-6 I(탈퇴한 사람) ·
//       §5-2 거르기 3(집중 · 조용한 시간 · 방 알림 끄기) (g1) · 화면 자리 layout-B.md(B안 — 방: 읽음 표시 없음 · 사진 · 길게 눌러 복사/신고 · 종 · ⋯)
// 〔판 10 · WP-12〕 그룹 대화방 한 방. 판정은 스토어(TeamChatStore · TeamChatRules)가 하고 이 화면은 값을 그린다. 입력줄은 1:1 대화와 같은 판정
// (ComposerInputRules — 한글 조합 · 200자 카운터는 자르지 않고 빨강)과 같은 칸 동기화(BindFieldToStore)를 쓴다. 신고 · 차단 시트도 1:1 의 낱말 그대로.
// 〔다음 판 · 대표 12-01 "보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐"〕 카톡 꼴 줄: 남의 말은 왼쪽 둥근 얼굴 + 오른쪽 위 별명 + 아래 말풍선,
// 같은 사람이 이어 보낸 말은 얼굴 · 별명 없이 얼굴 자리만큼 들임, 시각은 같은 분 묶음의 마지막 말풍선 옆(남의 말은 오른쪽 · 내 말은 왼쪽 아래).
// 묶음 판정은 코어 TeamChatRules.arrange 하나다. 얼굴은 공용 PersonAvatar(사진 → 착용 캐릭터 → 이니셜, 사진은 앱 한 벌 캐시 ScreenArt.photos) ·
// 탈퇴한 사람은 1:1 과 같은 DeletedPersonAvatar. 〔프로필 12-05〕 얼굴 · 별명을 누르면 그 사람 프로필 시트(폰 조립이 [profile] 을 넣을 때만 —
// 탈퇴한 사람은 누를 수 없다 · 그룹을 나간 사람의 옛 말은 겹치는 다른 그룹 또는 '같은 그룹 아님' 모양으로 열린다).
// 〔다음 판 · 대표 #d_BsLT4asPOLPq "나머지도 빨리 다 넣어"〕 아잉이 이모티콘: 입력줄 단추(1:1 단추 그대로) → 여섯 칸 시트 → 본문 = 토큰 글자로
// team_chat_send(입력칸 초안은 안 건드림). 본문이 토큰과 통째로 같으면 120dp 그림(배경 없음 — 1:1 과 같은 판정 StickerArt.drawable), 그림을 못 읽으면
// '아잉이 기쁨' 글자 말풍선. 이모티콘 말풍선도 묶음 · 시각 규칙을 그대로 탄다.
package com.yehsung.aingcheck.ui.screens.groupchat

import com.yehsung.aingcheck.ui.components.ReportDrafts
import com.yehsung.aingcheck.ui.screens.messages.chatComposerBottomGap
import com.yehsung.aingcheck.ui.screens.messages.ChatSendFailedText
import com.yehsung.aingcheck.ui.screens.messages.ChatResendButton
import androidx.compose.ui.layout.onSizeChanged
import com.yehsung.aingcheck.ui.screens.messages.GLASS_PILL_RADIUS
import com.yehsung.aingcheck.ui.components.kit.liquidGlass
import com.yehsung.aingcheck.ui.screens.messages.chatReplyHighlight
import com.yehsung.aingcheck.ui.screens.messages.canJump
import com.yehsung.aingcheck.ui.screens.messages.ChatReplyTags
import com.yehsung.aingcheck.ui.screens.messages.ChatReplyStyle
import com.yehsung.aingcheck.ui.screens.messages.ChatReplyStrip
import com.yehsung.aingcheck.ui.screens.messages.ChatReplyMediaQuote
import com.yehsung.aingcheck.ui.screens.messages.ChatReplyInBubble
import androidx.compose.ui.focus.focusRequester
import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import com.yehsung.aingcheck.ui.components.kit.GlassIconButton
import com.yehsung.aingcheck.ui.screens.messages.rememberChatKeyboardDismiss
import com.yehsung.aingcheck.ui.screens.messages.rememberChatBottomFollow
import com.yehsung.aingcheck.ui.screens.messages.ChatNewMessagesButton
import com.yehsung.aingcheck.ui.screens.messages.ChatBubbleMarkdown
import com.yehsung.aingcheck.ui.screens.messages.ChatFormattedText
import com.yehsung.aingcheck.ui.screens.messages.FormattedBubbleTouch
import com.yehsung.aingcheck.ui.screens.messages.chatBubbleSelectionMenu
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileHost
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileRequest
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileTags
import com.yehsung.aingcheck.ui.screens.profile.canOpen
import com.yehsung.aingcheck.ui.screens.profile.opensProfile
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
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
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import com.yehsung.aingcheck.core.stores.messages.MessageMuteText
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.foundation.layout.offset
import com.yehsung.aingcheck.ui.screens.messages.GLASS_PLUS_ICON_SHIFT
import com.yehsung.aingcheck.ui.screens.messages.glassPlusSlot
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.AingSticker
import com.yehsung.aingcheck.core.rules.text.AingStickerArtNames
import com.yehsung.aingcheck.core.rules.text.ChatReactionKind
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatReactionPeopleState
import com.yehsung.aingcheck.ui.screens.messages.ChatReactionChips
import com.yehsung.aingcheck.ui.screens.messages.ChatReactionPickerRow
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.ui.semantics.heading
import com.yehsung.aingcheck.core.rules.text.AingStickerText
import com.yehsung.aingcheck.core.rules.text.MessageBody
import com.yehsung.aingcheck.core.rules.text.MessageBodyValidation
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.messages.MessagesComposerRules
import com.yehsung.aingcheck.core.stores.messages.MessagesPhotoLoadState
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatPhotoState
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatRowModel
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.core.stores.messages.MessagesOlderAutoLoad
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoLayout
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoText
import com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.icons.AingIcon
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.boundsInWindow
import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.rules.text.ChatUnsendRules
import com.yehsung.aingcheck.core.rules.text.ChatPressText
import com.yehsung.aingcheck.ui.screens.messages.ChatPressState
import com.yehsung.aingcheck.ui.screens.messages.ChatPressHost
import com.yehsung.aingcheck.ui.screens.messages.ChatPressItem
import com.yehsung.aingcheck.ui.screens.messages.ChatPressTarget
import com.yehsung.aingcheck.ui.screens.messages.ChatPressTags
import com.yehsung.aingcheck.ui.screens.messages.ChatPressBounds
import com.yehsung.aingcheck.ui.screens.messages.LocalChatPress
import com.yehsung.aingcheck.ui.screens.messages.UnsendPlaceholderBubble
import com.yehsung.aingcheck.ui.screens.messages.UNSEND_PLACEHOLDER_RADIUS
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.groups.GroupReportSheet
import com.yehsung.aingcheck.ui.screens.groups.ConfirmDialog
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.ui.screens.groups.TeamChatTags
import com.yehsung.aingcheck.ui.screens.messages.BindFieldToStore
import com.yehsung.aingcheck.ui.screens.messages.ComposerInputRules
import com.yehsung.aingcheck.ui.screens.messages.DeletedPersonAvatar
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesPhotoHooks
import com.yehsung.aingcheck.ui.screens.messages.MessagesOlderRow
import com.yehsung.aingcheck.ui.screens.messages.MessagesPhotoViewer
import com.yehsung.aingcheck.ui.screens.messages.rememberFieldStoreSync
import com.yehsung.aingcheck.ui.screens.messages.StickerButton
import com.yehsung.aingcheck.ui.screens.messages.StickerCell
import com.yehsung.aingcheck.ui.screens.messages.RequestPhotoWhileShown
import com.yehsung.aingcheck.ui.screens.messages.rememberPhotoBitmap
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.SheetHeader
import com.yehsung.aingcheck.ui.screens.session.kit.StickerArt
import com.yehsung.aingcheck.ui.screens.session.kit.StickerArtState
import com.yehsung.aingcheck.ui.screens.session.kit.rememberStickerArt
import com.yehsung.aingcheck.ui.screens.session.kit.hairlineBorder
import com.yehsung.aingcheck.ui.screens.session.kit.isComposing
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingChatColors
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.screens.messages.MessagesPhotoUnavailableLabel
import androidx.compose.ui.text.style.TextAlign
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import androidx.compose.foundation.border
import kotlinx.coroutines.launch
import androidx.compose.ui.draw.alpha
import androidx.compose.foundation.text.input.placeCursorAtEnd
import androidx.compose.foundation.layout.height
import androidx.compose.ui.unit.sp
import androidx.compose.ui.semantics.stateDescription
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatMentionCandidate
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatMentionRules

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

/** 카톡 꼴 줄의 치수(아이폰 · 맥과 같은 모양 — 얼굴 지름 · 얼굴과 말풍선 사이 · 묶음이 바뀔 때 위 여백). */
object TeamChatRowMetrics {
    val avatar: Dp = 36.dp
    val avatarGap: Dp = 8.dp
    /** 이어진 말이 들이는 너비(얼굴 + 사이). */
    val indent: Dp get() = avatar + avatarGap
    /** 같은 묶음 안 줄 사이(목록 간격). */
    val lineGap: Dp = 4.dp
    /** 묶음이 바뀌는 줄 · 시각이 보이는 말 바로 아랫줄 위에 더하는 여백. */
    val runGap: Dp = 8.dp
    /** 말풍선과 시각 사이. */
    val timeGap: Dp = 4.dp
    /** 이모티콘 그림 한 변(1:1 대화 · 맥과 같은 120 — 글자 크기를 따라 키우지 않는다). */
    val sticker: Dp = 120.dp
    /** 〔새 디자인 3단계〕 말풍선 반대쪽 최소 여백(1:1 OPPOSITE_INSET 과 같은 64) · 큰 글자(아래 배율부터) 24. */
    val opposite: Dp = 64.dp
    val oppositeLarge: Dp = 24.dp
    const val LARGE_TEXT_SCALE: Float = 1.3f
}

/**
 * 그룹 대화방(Dest.TeamChat(teamId)). 서 있는 동안 스토어는 그 방이 열렸다고 안다(open/close). 방이 닫히면(`not_member`) [onBack] 으로 빠진다.
 * [onPickPhoto] 는 시스템 사진 고르기(Android 껍데기가 넣는다 — 없으면 [사진] 단추 없음).
 */
@Composable
fun TeamChatRoomScreen(
    store: TeamChatStore,
    teamID: String,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    onPickPhoto: (() -> Unit)? = null,
    profile: PersonProfileDeps? = null,
    onOpenGroup: (() -> Unit)? = null,
    /** 〔A06 둘째 판〕 말풍선 길게 누르기 덮개(폰 껍데기가 만들어 넘긴다 — 뒤로 가기 · 기기 번역 포함). null 이면 예전 길게 누르기. */
    press: ChatPressState? = null,
) {
    // 〔판 14 · 대표 고칠 점 ③〕 그룹 대화방(폰만 씀)은 어두운 모드에서 강조색 가족이 판 13 파랑(밝은 모드 그대로).
    AingChatColors { ChatPressHost(press) { TeamChatRoomContent(store, teamID, onBack, modifier, onPickPhoto, profile, onOpenGroup) } }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TeamChatRoomContent(
    store: TeamChatStore,
    teamID: String,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    onPickPhoto: (() -> Unit)? = null,
    profile: PersonProfileDeps? = null,
    onOpenGroup: (() -> Unit)? = null,
) {
    val colors = AingTheme.colors
    DisposableEffect(store, teamID) {
        store.open(teamID)
        onDispose { store.close(teamID) }
    }
    LaunchedEffect(store.closedTeamID) { if (store.closedTeamID == teamID) onBack() }

    var reportTarget by remember(teamID) { mutableStateOf<TeamChatRowModel?>(null) }
    var blockTarget by remember(teamID) { mutableStateOf<TeamChatRowModel?>(null) }
    // 〔판 13 · A46〕 확인 창을 띄울 글(글 id · true 가리기 / false 다시 보이기).
    var hideTarget by remember(teamID) { mutableStateOf<Pair<Long, Boolean>?>(null) }
    // 〔A06〕 [지우기] 확인 창이 묻는 글 id.
    var unsendTarget by remember(teamID) { mutableStateOf<Long?>(null) }
    var viewer by remember(teamID) { mutableStateOf<MessagePhotoAttachment?>(null) }
    var stickerSheet by remember(teamID) { mutableStateOf(false) }
    // 〔프로필 12-05〕 얼굴 · 별명으로 연 프로필과 그 시트가 돌려준 한 줄(신고를 받았어요 — 차단은 방 알림이 말한다).
    var profileFor by remember(teamID) { mutableStateOf<PersonProfileRequest?>(null) }
    var profileNotice by remember(teamID) { mutableStateOf<String?>(null) }
    val profileGate by store.context.serverGate.stateFlow.collectAsState()
    val openProfile: ((TeamChatRowModel) -> Unit)? = if (profile != null && profileGate.groupsOpen) {
        { row ->
            val sender = row.sender
            if (sender != null && profile.canOpen(sender.userId, profileGate.groupsOpen)) {
                profileNotice = null
                profileFor = PersonProfileRequest(
                    sender.userId, row.senderName, PersonProfileOrigin.TeamChat, teamID, avatarURL = sender.avatarUrl, character = sender.character,
                )
            }
        }
    } else null
    // 〔판 13 · 멘션〕 말풍선 속 '@이름' 누르기 — 그 사람 프로필(이름 = 누른 글자에서 '@' 를 뗀 것 · 보낸 때 이름 그대로 · 계약 §2).
    //   얼굴 재료는 고르기 목록 명단에 있으면 쓴다(없으면 프로필 시트가 스스로 받는다). 그룹을 나간 사람도 지금처럼 그룹 밖 카드로 연다.
    val openMention: ((String, String) -> Unit)? = if (profile != null && profileGate.groupsOpen) {
        { userID, name ->
            if (profile.canOpen(userID, profileGate.groupsOpen)) {
                val member = store.mentionRoster[teamID]?.firstOrNull { it.userId.trim().lowercase() == userID }
                profileNotice = null
                profileFor = PersonProfileRequest(
                    userID, name, PersonProfileOrigin.TeamChat, teamID, avatarURL = member?.avatarUrl, character = member?.character,
                )
            }
        }
    } else null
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

    // 〔판 13 · #d_CJxxRfAyalfw〕 굵게 · 제목은 서버 스위치가 켜졌을 때만(이번 실행에 받은 app_bootstrap). 값이 바뀌면 다음 그리기부터 따른다.
    val formatOn by remember(store) { store.formatOnFlow }.collectAsState(initial = store.formatOn)
    var composerHeight by remember { mutableStateOf(0.dp) }
    val density = androidx.compose.ui.platform.LocalDensity.current
    Column(modifier.fillMaxSize().background(colors.background).imePadding().testTag(TeamChatTags.ROOM_SCREEN)) {
        RoomTopBar(store, teamID, onBack, onOpenGroup)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            CompositionLocalProvider(LocalGroupChatFormat provides formatOn) {
            RoomList(
                store = store,
                teamID = teamID,
                onOpenPhoto = { viewer = it },
                onReport = { reportTarget = it },
                onBlock = { blockTarget = it },
                modifier = Modifier.widthIn(max = READABLE_WIDTH),
                onOpenProfile = openProfile,
                onOpenMention = openMention,
                onHide = { row, hide -> hideTarget = row.messageID to hide },
                onUnsend = { row -> unsendTarget = row.messageID },
                bottomInset = composerHeight,
            )
            }
            // 〔판 18 · 맑은 유리〕 입력 알약(+ 안내 · 부르기 목록)을 목록 위에 겹쳐 띄운다 — 바닥은 흐려 사라진다(1:1 과 같은 꼴).
            com.yehsung.aingcheck.ui.screens.messages.ChatBottomFade(composerHeight, Modifier.align(Alignment.BottomCenter))
            Column(
                Modifier.align(Alignment.BottomCenter).fillMaxWidth().onSizeChanged { composerHeight = with(density) { it.height.toDp() } },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                profileNotice?.let { line ->
                    Box(Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin, vertical = 4.dp), contentAlignment = Alignment.Center) {
                        InlineNotice(line, NoticeKind.Info, Modifier.widthIn(max = READABLE_WIDTH).testTag(PersonProfileTags.NOTICE))
                    }
                }
                Box(Modifier.widthIn(max = READABLE_WIDTH)) { RoomComposer(store, teamID, onPickPhoto, onSticker = { stickerSheet = true }) }
            }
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
    // 〔판 13 · A46〕 가리기 · 다시 보이기 확인 창 — 아이폰 1.0.24 글자 그대로([가리기]는 빨강 · [다시 보이기]는 강조색 · [취소]).
    hideTarget?.let { (messageID, hide) ->
        ConfirmDialog(
            title = if (hide) TeamChatHideText.hideConfirmTitle else TeamChatHideText.unhideConfirmTitle,
            body = if (hide) TeamChatHideText.hideConfirmBody else TeamChatHideText.unhideConfirmBody,
            confirm = if (hide) TeamChatHideText.hideAction else TeamChatHideText.unhideAction,
            destructive = hide,
            onConfirm = {
                hideTarget = null
                store.setHidden(teamID, messageID, hide)
            },
            onDismiss = { hideTarget = null },
        )
    }
    // 〔A06〕 [지우기] 확인 — 가리기 확인과 같은 부품(빨간 [지우기] · [취소]).
    unsendTarget?.let { messageID ->
        ConfirmDialog(
            title = ChatUnsendText.confirmTitle,
            body = ChatUnsendText.confirmBodyGroup,
            confirm = ChatUnsendText.action,
            destructive = true,
            onConfirm = {
                unsendTarget = null
                store.unsend(teamID, messageID)
            },
            onDismiss = { unsendTarget = null },
        )
    }
    if (stickerSheet) {
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { stickerSheet = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = com.yehsung.aingcheck.ui.components.kit.liquidSheetColor(),
        ) {
            TeamChatStickerSheet(store, teamID, onClose = { stickerSheet = false })
        }
    }
    // 〔판 13 · 반응〕 칩을 길게 누르면 누른 사람(사진 · 이름) — 목록 밖에서 띄운다.
    store.reactionPeople?.takeIf { it.teamID == teamID }?.let { people ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { store.closeReactionPeople() },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = colors.surface,
        ) {
            TeamChatReactionPeopleSheet(people, onRetry = { store.retryReactionPeople() }, onClose = { store.closeReactionPeople() })
        }
    }
    viewer?.let { photo -> MessagesPhotoViewer(photo, photoHooks) { viewer = null } }
    // 시트는 목록 밖에서 띄운다 — 목록의 키 · 스크롤 상태(지난 대화 저절로 불러오기)를 건드리지 않는다.
    val request = profileFor
    if (profile != null && request != null) {
        PersonProfileHost(profile.copyForRoom(store), request, onDone = { line ->
            profileFor = null
            if (line != null) profileNotice = line
        })
    }
}

/** 방에서 연 프로필은 방의 차단 길(TeamChatStore.block)을 쓴다. */
private fun PersonProfileDeps.copyForRoom(store: TeamChatStore): PersonProfileDeps =
    if (teamChat === store) this else PersonProfileDeps(messages, groups, openConversation, openMyProfile, stage, now, rankings, store)

/**
 * 그룹 대화방 아잉이 이모티콘 시트 — 1:1 시트([com.yehsung.aingcheck.ui.screens.messages.MessagesStickerSheet])와 같은 여섯 칸 · 같은 차례 · 같은 칸
 * ([StickerCell]). 보내는 문은 [TeamChatStore.sendSticker] 하나(입력칸 초안을 건드리지 않는다). 못 보내면(보내는 중) 조용히 닫지 않고 까닭 한 줄.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun TeamChatStickerSheet(store: TeamChatStore, teamID: String, onClose: () -> Unit) {
    val colors = AingTheme.colors
    var notice by remember(teamID) { mutableStateOf<String?>(null) }
    val art = rememberStickerArt()
    // 〔판 18 · 맑은 유리 3번〕 1:1 이모티콘 시트와 같은 유리 시트(바탕은 그릇 · ✕ 유리 원).
    Column(Modifier.fillMaxWidth().testTag(TeamChatTags.STICKER_SHEET)) {
        SheetHeader(AingStickerText.gridTitle, onClose, closeLabel = AingStickerText.closeGridLabel, liquid = true)
        Column(Modifier.padding(horizontal = AingDimens.sideMargin).padding(bottom = AingDimens.space6), verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            notice?.let { InlineNotice(it, NoticeKind.Warning) }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(AingDimens.space3), verticalArrangement = Arrangement.spacedBy(AingDimens.space3), maxItemsInEachRow = 3) {
                for (sticker in AingSticker.entries) {
                    Box(Modifier.weight(1f).testTag(TeamChatTags.stickerCell(sticker.rawValue))) {
                        StickerCell(sticker, art, Modifier.fillMaxWidth()) {
                            if (store.sendSticker(sticker, teamID)) {
                                notice = null
                                onClose()
                            } else {
                                notice = AingStickerText.sendingNowNotice
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RoomTopBar(store: TeamChatStore, teamID: String, onBack: () -> Unit, onOpenGroup: (() -> Unit)? = null) {
    val colors = AingTheme.colors
    val roomMuted = store.isRoomMuted(teamID)
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 4.dp)) {
        // 〔판 14 출시 전 R46 · C05 '뒤로 · 대화방 ⋯ = 원 44 바탕 + 기호 label'〕 머리 단추 셋(뒤로 · 종 · ⋯)은 동그란 유리 단추(아이폰과 같다 — 전엔 맨 기호).
        GlassIconButton(AppIcon.ChevronLeft, TeamChatRoomText.back, onBack, Modifier.align(Alignment.CenterStart).testTag(TeamChatTags.BACK))
        // 〔새 디자인 3단계 · 아이폰 96a50e02〕 1:1 머리와 같은 꼴 — 가운데 표지 32 + 이름 type15 600 / 'n명 · 대화방' type12 label2(사이 8).
        // 〔판 13 · 그룹 사진〕 바로 옆 이름 글자가 읽으므로 표지 말은 숨긴다(CONTRACT §8-5-4).
        Row(
            Modifier.align(Alignment.Center).padding(horizontal = ROOM_HEADER_SIDE),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            GroupPhotoIcon(store.groupPhotoPath(teamID), store.groupName(teamID), 32.dp)
            Column(Modifier.semantics(mergeDescendants = true) { heading() }) {
                Text(store.groupName(teamID), style = AingType.type15Strong, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                store.groupMemberCount(teamID)?.let {
                    Text(TeamChatText.roomSubtitle(it), style = AingType.type12Regular, color = colors.label2, maxLines = 1)
                }
            }
        }
        Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically) {
            // 〔B11c · 대표 #d_UZXsEuAZkARC — 아이폰 방식〕 이 방 알림 끄기 · 켜기 = 머리 종 단추(⋯ 메뉴 안 → 머리). 하는 일 · 알림 글은 그대로.
            // 종은 이 방 설정을 보인다(꺼짐 = 빗금 종). 방은 켜져 있는데 그룹 알림이 꺼져 이 방도 조용하면 작은 '알림 끔' 표시를 따로 둔다.
            if (store.isEffectivelyMuted(teamID) && !roomMuted) {
                AingIcon(AppIcon.NotificationsOff, TeamChatText.mutedMarker, size = 18.dp, tint = colors.label3, modifier = Modifier.testTag(TeamChatTags.MUTED_ICON))
            }
            // 1:1 대화 종(ConversationScreen MuteBellButton)과 같은 꼴 · 같은 상태 글('알림 켜짐/꺼짐'). 저장이 날아가는 동안 잠긴다.
            GlassIconButton(
                if (roomMuted) AppIcon.NotificationsOff else AppIcon.Notifications,
                if (roomMuted) TeamChatText.unmuteAction else TeamChatText.muteAction,
                { store.setRoomMuted(teamID, !roomMuted) },
                Modifier.semantics { stateDescription = if (roomMuted) MessageMuteText.mutedState else MessageMuteText.unmutedState }.testTag(TeamChatTags.MUTE_BELL),
                enabled = !store.isMuting,
                dimmed = roomMuted,
            )
            // 〔판 14 출시 전 R06 · SCREENS §3 그룹 대화방 머리 '종 · ⋯'〕 ⋯ 메뉴 = '그룹 화면'(아이폰과 같은 한 항목). 알림 끄기를 종으로 옮길 때(B11c)
            // 메뉴를 통째로 빼서 머리에서 그룹 화면으로 가는 길이 사라졌던 것을 되살린다. 길이 없는 조립(시험 · 자리표시)은 ⋯ 를 세우지 않는다.
            if (onOpenGroup != null) RoomMenuButton(onOpenGroup)
        }
    }
}

@Composable
private fun RoomMenuButton(onOpenGroup: () -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        GlassIconButton(AppIcon.MoreHoriz, TeamChatText.menuAccessibility, { expanded = true }, Modifier.testTag(TeamChatTags.MENU))
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            DropdownMenuItem(
                text = { Text(TeamChatText.groupScreen) },
                leadingIcon = { AingIcon(AppIcon.Groups, null, size = 20.dp) },
                onClick = { expanded = false; onOpenGroup() },
                modifier = Modifier.testTag(TeamChatTags.MENU_GROUP_SCREEN),
            )
        }
    }
}

/** 〔새 디자인 3단계〕 대화방 머리 가운데 묶음이 양옆(뒤로 · 알림 끔 표시 + 종)과 겹치지 않게 비우는 폭(1:1 머리와 같은 값). */
private val ROOM_HEADER_SIDE = 92.dp

@Composable
private fun RoomList(
    store: TeamChatStore,
    teamID: String,
    onOpenPhoto: (MessagePhotoAttachment) -> Unit,
    onReport: (TeamChatRowModel) -> Unit,
    onBlock: (TeamChatRowModel) -> Unit,
    modifier: Modifier = Modifier,
    onHide: (TeamChatRowModel, Boolean) -> Unit = { _, _ -> },
    onOpenProfile: ((TeamChatRowModel) -> Unit)? = null,
    onOpenMention: ((String, String) -> Unit)? = null,
    onUnsend: (TeamChatRowModel) -> Unit = {},
    /** 〔판 18 · 맑은 유리〕 목록 위에 겹친 입력 알약 높이 — 맨 아래 줄 · '새 글' 단추가 그 위에 선다. */
    bottomInset: androidx.compose.ui.unit.Dp = 0.dp,
) {
    val colors = AingTheme.colors
    val rows = store.rows(teamID)
    val stickerArt = rememberStickerArt()
    val listState = rememberLazyListState()
    // 〔답장〕 원글로 올라가기 — 불러온 목록 안에서만(더 불러오지 않는다 · 계약 §2) · 올라간 줄을 약 1초 밝힌다.
    var highlightedID by remember(teamID) { mutableStateOf<Long?>(null) }
    val jumpScope = rememberCoroutineScope()
    val jumpTo: (com.yehsung.aingcheck.core.wire.models.ChatReplyTo) -> Unit = { reply ->
        val id = reply.messageID.toLongOrNull()
        val index = if (id == null) -1 else store.rows(teamID).asReversed().indexOfFirst { it.messageID == id }
        if (reply.canJump && id != null && index >= 0) {
            jumpScope.launch {
                listState.animateScrollToItem(index)
                highlightedID = id
                kotlinx.coroutines.delay((com.yehsung.aingcheck.core.rules.text.ChatReplyRules.highlightSeconds * 1000).toLong())
                if (highlightedID == id) highlightedID = null
            }
        }
    }
    // 〔판 13 · 대표 12-06 "단톡 읽다가 새 글 올라올때 맨밑으로 스크롤 강제로 안 내려가게"〕 바닥 따라가기 = 1:1 과 한 벌(ChatBottomFollow).
    //   맨 밑 60dp 안이면 새 글을 따라 내려가고, 올려 읽는 중이면 자리를 지키고 '새 글 N개 ↓'(N = 그동안 온 남의 글). 새로 붙은 글 가운데
    //   내 글이 있으면 언제나 맨 밑으로(글 · 이모티콘 · 사진 — 보낸 뒤 남의 새 글과 함께 받아져도). 예전 '줄 번호 ≤ 1' 판정은 새 글이 둘 넘게
    //   한꺼번에 오면 맨 밑에 있어도 따라가지 못했다(키 붙잡기로 맨 아래 줄 번호가 0 → k 로 밀린다).
    //   본 가장 큰 글 id 를 쥔다 — 차단으로 맨 아래 글이 걸러지거나(작아짐) 되살아나도(같음) 새 글이 아니다. 화면을 다녀와도 자리를 지키게 저장한다.
    //   〔판 20〕 아직 서버 줄이 아닌 내 글(음수 id)은 번호로 세지 않고 따로 본다 — 새로 섰거나 다시 보내면 맨 밑으로.
    val newest = rows.lastOrNull { it.outgoing == null }?.messageID
    val newestLocal = rows.lastOrNull { it.outgoing != null }?.sentAt
    val bottom = rememberChatBottomFollow(listState, teamID)
    val scope = rememberCoroutineScope()
    var seenNewest by rememberSaveable(teamID) { mutableStateOf<Long?>(null) }
    LaunchedEffect(newest) {
        if (newest == null) return@LaunchedEffect
        val prev = seenNewest
        if (prev != null && newest <= prev) return@LaunchedEffect
        seenNewest = newest
        val now = store.rows(teamID).filter { it.outgoing == null }
        when {
            // 방을 처음 열었다 — 맨 밑에서 선다.
            prev == null -> {
                bottom.jumped()
                listState.scrollToItem(0)
            }
            // 받은 줄이 통째로 바뀌었다(틈 — 예전 줄이 다 사라짐): 엉뚱한 자리로 튀지 않게 맨 밑에서 다시 선다.
            now.isNotEmpty() && now.first().messageID > prev -> {
                bottom.jumped()
                listState.scrollToItem(0)
            }
            else -> {
                val fresh = now.filter { it.messageID > prev }
                // 방금 여기서 보낸 글이 서버 줄로 바뀐 것은 새 글이 아니다(누른 순간 이미 내려갔다 — 그사이 올려 읽는 사람을 끌어내리지 않는다).
                if (bottom.arrived(fresh.any { it.isMine && !store.isConfirmedHere(it.messageID) }, fresh.count { !it.isMine })) listState.animateScrollToItem(0)
            }
        }
    }
    var seenLocal by remember(teamID) { mutableStateOf(newestLocal) }
    LaunchedEffect(newestLocal) {
        if (newestLocal == seenLocal) return@LaunchedEffect
        // 끝 줄이 걷혀 앞서 못 보낸 글이 끝이 된 것(보낸 때가 더 앞이다)은 새로 선 글이 아니다.
        val added = newestLocal != null && seenLocal.let { it == null || newestLocal > it }
        seenLocal = newestLocal
        if (added && bottom.arrived(true, 0)) listState.animateScrollToItem(0)
    }
    // 〔다음 판 12-05 · 대표 "지난 대화 더보기 버튼을 없애고 … 위로 올려볼려하면 그때 또 과거 대화수 몇개까지만 추가로딩"〕 위 끝에 가까워지면 그 위 한 쪽
    //   (서버 기본 50줄)을 저절로 부른다 — 1:1 과 같은 규칙(MessagesOlderAutoLoad). 뒤집힌 목록이라 지난 쪽은 화면 위에 붙어 읽던 자리가 튀지 않는다.
    //   1:1 과 같이 그려진 목록만 지켜본다(MessagesOlderAutoLoad.nearTopKey) — 위 끝 근처에 새로 들어오거나, 쪽이 붙었는데 아직 위 끝 근처면
    //   그때 스토어를 읽고 부른다. 받는 중 · 실패(눌러서 다시) · 끝(nextBefore 없음)이면 부르지 않는다.
    //   '부를 수 있음'과 '줄 수'는 같은 순간 스토어에서 함께 읽는다 — 줄 수만 지난 그림 값(0)이면 첫 쪽이 막 온 순간 '옛 그림 두 줄 ≥ 0 줄'로 섞여
    //   열자마자 둘째 쪽을 불렀다(에뮬레이터 여섯 번 중 한 번 · 12-05).
    LaunchedEffect(listState, store, teamID) {
        snapshotFlow {
            val info = listState.layoutInfo
            MessagesOlderAutoLoad.nearTopKey(info.totalItemsCount, info.visibleItemsInfo.lastOrNull()?.index)
        }.collect {
            val autoLoads = store.olderRowState?.autoLoads == true
            if (MessagesOlderAutoLoad.shouldLoad(it, autoLoads, store.rows(teamID).size)) store.loadOlder(teamID)
        }
    }
    // 〔판 13〕 키보드가 올라와 있을 때 목록을 아래로 끌거나 빈 곳을 누르면 내린다(ChatKeyboardDismiss — 1:1 대화와 같은 손짓).
    Box(modifier.fillMaxSize()) {
        LazyColumn(
            Modifier.fillMaxSize().then(rememberChatKeyboardDismiss()),
            state = listState,
            reverseLayout = true,
            contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 8.dp + bottomInset),
            verticalArrangement = Arrangement.spacedBy(TeamChatRowMetrics.lineGap),
        ) {
            items(rows.asReversed(), key = { it.messageID }) { row ->
                MessageRow(store, teamID, row, stickerArt, onOpenPhoto, onReport, onBlock, onOpenProfile, onOpenMention, onHide, onUnsend,
                    onJump = jumpTo, highlighted = highlightedID == row.messageID)
            }
            // 〔다음 판 12-05〕 글 아닌 줄(빈 방 · 불러오는 중 · 위 끝 줄 · 방 안내)에는 키를 주지 않는다 — 키가 있으면 목록이 그 줄을 자리 기준으로
            //   붙잡는다. 방이 불러오는 동안 맨 아래 보이는 줄이 '방 안내'였다가 첫 쪽이 오면, 목록이 그 안내를 붙잡아 맨 위로 뛰고(그 순간 '위 끝 근처'라
            //   둘째 쪽을 불렀다 — 에뮬레이터 다섯 번 중 한 번) 곧 바닥으로 돌아왔다. 키 없는 줄은 번호로만 남아 바닥 자리를 지킨다.
            if (store.roomLoaded && rows.isEmpty()) {
                item {
                    Text(TeamChatText.emptyRoom, style = MaterialTheme.typography.bodyMedium, color = colors.label2,
                        modifier = Modifier.fillMaxWidth().padding(vertical = 24.dp).testTag(TeamChatTags.EMPTY))
                }
            }
            if (!store.roomLoaded) {
                item {
                    if (!store.gateOpen) {
                        // 〔검토〕 문이 닫힌 채 방에 남았다(되돌리기 방송 · 오래된 뒤로 쌓기) — 스토어가 부르지 않으니 도는 표시 대신 한 줄.
                        InlineNotice(TeamChatText.notEnabled, NoticeKind.Info)
                    } else if (store.serverUnavailable) {
                        Unit // 서버가 not_enabled · 함수 없음으로 답했다 — 입력줄 위 한 줄(스토어 notice)이 이미 말한다. 도는 표시는 세우지 않는다.
                    } else if (store.loadFailed) {
                        // 〔판 16 · 12-18 10번〕 1:1 대화와 같은 모양 — 글 + [다시 시도](방을 나갔다 들어오지 않아도 된다).
                        com.yehsung.aingcheck.ui.components.kit.LoadFailureRow(TeamChatText.loadFailed, retry = { store.retryRoom() }, modifier = Modifier.testTag(TeamChatTags.LOAD_RETRY))
                    } else {
                        Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                        }
                    }
                }
            }
            // 〔아이폰 1.0.23 0ab82e31 과 맞춤〕 맨 위 줄은 1:1 과 같은 부품 · 같은 글 — 실패면 [다시 시도](누를 때만), 끝이면 '더 이전 대화가 없어요'.
            val older = store.olderRowState
            if (older != null && rows.isNotEmpty()) {
                item { Box(Modifier.testTag(TeamChatTags.OLDER)) { MessagesOlderRow(older, onTap = { store.loadOlder(teamID) }, Modifier.padding(vertical = 4.dp)) } }
            }
            item { RoomInfo(store, teamID) }
        }
        // '새 글 N개 ↓' — 목록 줄이 아니라 위에 겹친다(줄로 넣으면 맨 밑 판정 · 저절로 불러오기가 흔들린다).
        if (bottom.showsButton) {
            ChatNewMessagesButton(bottom.count, TeamChatTags.NEW_MESSAGE_BUTTON, onTap = {
                bottom.jumped()
                scope.launch { listState.animateScrollToItem(0) }
            }, Modifier.align(Alignment.BottomCenter).padding(bottom = bottomInset), floating = true)
        }
    }
}

/** 맨 위 안내 — 들어온 뒤 글만 · 30일 · (그룹 알림 끔이면 그 한 줄) · 집중 · 조용한 시간 한 줄. */
@Composable
private fun RoomInfo(store: TeamChatStore, teamID: String) {
    val colors = AingTheme.colors
    // 〔새 디자인 3단계 · 아이폰 96a50e02 방 맨 위 안내〕 가운데 한 줄씩 type12 500 label2 · 알약 없음 · 좌우 화면 여백 · 위 8 아래 4.
    Column(
        Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        // 〔판 14 출시 전 R06 · SCREENS §3〕 가운데 한 줄 — 아이폰과 같은 '읽음 표시가 없는 방이에요'(전엔 두세 줄: 들어온 뒤 글만 · 30일 · 집중 · 조용한 시간).
        Text(TeamChatText.noReadReceiptsNote, style = AingType.type12Regular, color = colors.label2, textAlign = TextAlign.Center)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun MessageRow(
    store: TeamChatStore,
    teamID: String,
    row: TeamChatRowModel,
    stickerArt: StickerArtState,
    onOpenPhoto: (MessagePhotoAttachment) -> Unit,
    onReport: (TeamChatRowModel) -> Unit,
    onBlock: (TeamChatRowModel) -> Unit,
    onOpenProfile: ((TeamChatRowModel) -> Unit)? = null,
    onOpenMention: ((String, String) -> Unit)? = null,
    onHide: (TeamChatRowModel, Boolean) -> Unit = { _, _ -> },
    onUnsend: (TeamChatRowModel) -> Unit = {},
    onJump: (com.yehsung.aingcheck.core.wire.models.ChatReplyTo) -> Unit = {},
    highlighted: Boolean = false,
) {
    val colors = AingTheme.colors
    var menuOpen by remember(row.messageID) { mutableStateOf(false) }
    // 〔프로필 12-05〕 얼굴 · 별명 누르기(탈퇴한 사람은 없음).
    val openProfile: (() -> Unit)? = if (onOpenProfile != null && row.sender != null) ({ onOpenProfile(row) }) else null
    val clipboard = LocalClipboardManager.current
    val canCopy = !row.isHidden && row.body != null
    val canReport = row.canReport && !store.reportUnavailable
    // 〔판 13 · 반응〕 스위치 · 줄 · 답을 기다리는 중이 아님. 꺼져 있어도 칩은 그린다(누르기만 막는다).
    val reactionsOn = store.reactionsOn
    // 〔A06 둘째 판〕 길게 누르기 덮개(폰 — LocalChatPress). '지운 글이에요' 자리표는 자리표 꼴 · 길게 누르면 내 쪽은 없음 · 받은 쪽은 [이 글 신고하기]만.
    val press = LocalChatPress.current
    val placeholder = press != null && !row.isHidden && ChatUnsendRules.isPlaceholder(row.body, row.photo != null)
    val canReact = reactionsOn && row.canReact && !placeholder
    var pickerOpen by remember(row.messageID) { mutableStateOf(false) }
    // 〔판 13 · A46〕 그룹장 · 부그룹장 [가리기](안 가린 글 · 내 글도) · [다시 보이기](그룹장이 가린 자리표만) — 문 · 사람 · 줄은 스토어 한 곳.
    // 〔A06〕 그룹장 · 부그룹장의 내 글은 10분 안이면 [지우기]만, 지나면 예전처럼 [가리기].
    // 〔판 20〕 아직 서버 줄이 아닌 내 글은 [복사]뿐이고, 보내지 못했으면 이 폰에서 걷는 [지우기]가 더 있다.
    val local = row.outgoing != null
    val canUnsend = row.sendFailed || (!local && store.canUnsend(teamID, row))
    val canHide = !local && store.canHide(teamID, row) && !(press != null && canUnsend)
    val canUnhide = !local && store.canUnhide(teamID, row)
    val hideAction: (() -> Unit)? = if (canHide) ({ onHide(row, true) }) else null
    val hasMenu = canCopy || canReport || row.canBlock || canReact || canHide || canUnhide
    val bounds = remember(row.messageID) { ChatPressBounds() }
    val isSticker = row.photo == null && !row.isHidden && row.body?.let { AingSticker.parse(it) != null } == true
    // 〔답장〕 받은 답장의 원글(가린 글 · 지운 글 자리표엔 없다) · [답장] 문(스토어 한 곳).
    val reply = row.replyTo?.takeIf { !placeholder && !row.isHidden }
    val canReply = press != null && !placeholder && !local && store.canReply(row)
    val jump: (() -> Unit)? = reply?.let { r -> { onJump(r) } }
    val unsend: () -> Unit = { if (row.sendFailed) store.discardFailed(row.messageID) else onUnsend(row) }
    val openPress: (() -> Unit)? = press?.let { state ->
        val items = buildList {
            // 〔답장〕 메뉴 카드 맨 위 줄.
            if (canReply) add(ChatPressItem(ChatReplyText.action, "arrowshape.turn.up.left", AppIcon.ReplyFill, ChatPressTags.REPLY) { store.startReply(teamID, store.quote(row)) })
            if (canCopy && !placeholder) {
                add(ChatPressItem(TeamChatText.copyAction, "doc.on.doc", AppIcon.ContentCopy, ChatPressTags.COPY) { row.body?.let { clipboard.setText(AnnotatedString(it)) } })
            }
            if (canReport) add(ChatPressItem(ChatPressText.reportGroup, "exclamationmark.bubble", AppIcon.Feedback, ChatPressTags.REPORT, destructive = true) { onReport(row) })
            if (!placeholder) {
                if (canHide) add(ChatPressItem(TeamChatHideText.hideAction, "eye.slash", AppIcon.VisibilityOff, ChatPressTags.HIDE, destructive = true) { onHide(row, true) })
                if (canUnhide) add(ChatPressItem(TeamChatHideText.unhideAction, "eye", AppIcon.Visibility, ChatPressTags.UNHIDE) { onHide(row, false) })
                if (row.canBlock) add(ChatPressItem(TeamChatText.blockAction, "nosign", AppIcon.Block, ChatPressTags.BLOCK, destructive = true) { onBlock(row) })
                if (canUnsend) add(ChatPressItem(ChatUnsendText.action, "trash", AppIcon.Delete, ChatPressTags.DELETE, destructive = true) { unsend() })
            }
        }
        val react: ((String) -> Unit)? = if (canReact) ({ key -> store.react(teamID, row.messageID, key) }) else null
        if (items.isEmpty() && react == null) null else ({
            state.open(
                ChatPressTarget(
                    key = row.messageID.toString(),
                    bounds = bounds.rect,
                    isMine = row.isMine,
                    timeLine = if (row.sendFailed) ChatSendFailedText.failed else row.sentAt?.let {
                        ChatPressText.timeLine(it, store.context.clock.now().timeIntervalSince1970, com.yehsung.aingcheck.core.stores.messages.MessagesTime.kst)
                    } ?: row.timeText.orEmpty(),
                    owner = row.messageID.toString(),
                    reactionMine = store.myReactionKey(row.messageID),
                    onReact = react,
                    items = items,
                    translateText = if (row.photo == null && !row.isHidden && !isSticker && !placeholder && !local) row.body else null,
                    liftShape = when {
                        isSticker -> null
                        placeholder -> RoundedCornerShape(UNSEND_PLACEHOLDER_RADIUS)
                        row.photo != null -> RoundedCornerShape(14.dp)
                        else -> RoundedCornerShape(16.dp)
                    },
                    bubble = {
                        when {
                            placeholder -> UnsendPlaceholderBubble()
                            row.photo != null -> PhotoBubble(store, row, row.photo!!, {}, null)
                            row.isHidden -> TextBubble(row, null)
                            isSticker -> StickerBubble(row, stickerArt, null)
                            else -> SelectableTextBubble(row, null, null, reply = reply)
                        }
                    },
                ),
            )
        })
    }
    val openPicker: (() -> Unit)? = when {
        !canReact -> null
        press != null -> openPress
        else -> ({ pickerOpen = true })
    }
    // 〔판 13〕 글 말풍선의 도구 막대 끝 항목(남의 글만 — 내 글은 [복사] · [모두 선택]뿐).
    val reportAction: (() -> Unit)? = if (canReport) ({ onReport(row) }) else null
    val blockAction: (() -> Unit)? = if (row.canBlock) ({ onBlock(row) }) else null
    // 〔새 디자인 3단계 · 아이폰 96a50e02〕 말풍선 반대쪽 최소 여백 64(큰 글자 24) — 1:1 과 같다.
    val opposite = if (LocalDensity.current.fontScale >= TeamChatRowMetrics.LARGE_TEXT_SCALE) TeamChatRowMetrics.oppositeLarge else TeamChatRowMetrics.opposite
    Row(
        Modifier
            .fillMaxWidth()
            .padding(top = if (row.opensGap) TeamChatRowMetrics.runGap else 0.dp)
            .padding(start = if (row.isMine && !row.sendFailed) opposite else 0.dp, end = if (row.isMine) 0.dp else opposite)
            .chatReplyHighlight(highlighted)
            .testTag(TeamChatTags.bubble(row.messageID)),
        horizontalArrangement = if (row.isMine) Arrangement.End else Arrangement.Start,
        verticalAlignment = Alignment.Top,
    ) {
        if (!row.isMine) {
            // 묶음 첫 말만 얼굴 — 이어진 말은 같은 너비를 비워 말풍선 줄을 맞춘다.
            if (row.showsSender) SenderAvatar(row, openProfile) else Spacer(Modifier.width(TeamChatRowMetrics.avatar))
            Spacer(Modifier.width(TeamChatRowMetrics.avatarGap))
        }
        Column(
            Modifier
                .weight(1f, fill = false)
                // 이어진 말은 별명이 없다 — TalkBack 이 누구 말인지 잃지 않게 이름을 남긴다.
                .then(if (!row.isMine && !row.showsSender) Modifier.semantics { contentDescription = row.senderName } else Modifier),
            horizontalAlignment = if (row.isMine) Alignment.End else Alignment.Start,
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            if (row.showsSender) {
                Text(
                    row.senderName, style = MaterialTheme.typography.labelSmall, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(bottom = 2.dp).testTag(TeamChatTags.sender(row.messageID)).opensProfile(openProfile),
                )
            }
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(TeamChatRowMetrics.timeGap)) {
                if (row.sendFailed) {
                    ChatResendButton(TeamChatTags.resend(row.messageID), onClick = { store.resendFailed(row.messageID) })
                } else if (row.isMine) {
                    row.timeText?.let { TimeLabel(it, row.messageID) }
                }
                Column(
                    Modifier.weight(1f, fill = false),
                    horizontalAlignment = if (row.isMine) Alignment.End else Alignment.Start,
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    // 덮개가 있는 조립(폰)은 길게 누르기가 늘 덮개다(열 것이 없으면 아무 일 없음 — 예전 메뉴로 새지 않는다).
                    val longPress: (() -> Unit)? = when {
                        press != null -> ({ openPress?.invoke() })
                        hasMenu -> ({ menuOpen = true })
                        else -> null
                    }
                    // 〔답장〕 사진 · 이모티콘 답장은 말풍선이 없으니 원글 판을 그림 위 4 에(말풍선 쪽 끝).
                    if (reply != null && (row.photo != null || isSticker)) {
                        ChatReplyMediaQuote(reply, row.isMine, RoundedCornerShape(16.dp), jump, longPress,
                            Modifier.padding(bottom = ChatReplyStyle.MEDIA_GAP - 2.dp).testTag(ChatReplyTags.quote(row.messageID.toString())))
                    }
                    Box(Modifier.onGloballyPositioned { bounds.rect = it.boundsInWindow() }.alpha(if (local && !row.sendFailed && isSticker) 0.6f else 1f)) {
                        when {
                            row.photo != null -> PhotoBubble(store, row, row.photo!!, onOpenPhoto, longPress)
                            row.photoUnshowable -> PhotoRefusedBox(row.messageID)
                            else -> Unit
                        }
                        if (row.body != null && row.photo == null) {
                            when {
                                placeholder -> Box(Modifier.combinedClickable(onClick = {}, onLongClick = longPress)) { UnsendPlaceholderBubble() }
                                // 가린 글은 토큰이어도 그림으로 그리지 않는다(본문 자리가 이미 자리표 글) — 운영자 가림은 예전 메뉴([차단]만),
                                // 그룹장 가림은 [다시 보이기]만(판 14 · 아이폰과 같게 — row.canBlock 이 거짓).
                                row.isHidden -> TextBubble(row, longPress)
                                AingSticker.parse(row.body!!) != null -> StickerBubble(row, stickerArt, longPress)
                                else -> SelectableTextBubble(row, reportAction, blockAction, onOpenMention, openPicker, hideAction, onPress = if (press != null) longPress else null,
                                    onUnsend = if (canUnsend) unsend else null,
                                    reply = reply, onJump = jump, onReply = if (canReply) ({ store.startReply(teamID, store.quote(row)) }) else null)
                            }
                        }
                        // 〔판 13 · 반응〕 글 도구 막대의 [반응 달기] · TalkBack 동작이 여는 고르개(말풍선 곁 작은 창).
                        DropdownMenu(expanded = pickerOpen, onDismissRequest = { pickerOpen = false }) {
                            ChatReactionPickerRow(row.messageID.toString(), store.myReactionKey(row.messageID), onPick = { key ->
                                pickerOpen = false
                                store.react(teamID, row.messageID, key)
                            })
                        }
                        DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                            // 〔판 13 · 반응〕 이모티콘 · 사진 말풍선의 길게 누르기 메뉴 맨 위 여섯 칸 한 줄.
                            if (canReact) {
                                ChatReactionPickerRow(row.messageID.toString(), store.myReactionKey(row.messageID), onPick = { key ->
                                    menuOpen = false
                                    store.react(teamID, row.messageID, key)
                                })
                                if (canCopy || canReport || canHide || row.canBlock) HorizontalDivider(color = colors.separator)
                            }
                            if (canCopy) DropdownMenuItem(text = { Text(TeamChatText.copyAction) }, onClick = {
                                menuOpen = false
                                row.body?.let { clipboard.setText(AnnotatedString(it)) }
                            })
                            if (canReport) DropdownMenuItem(text = { Text(TeamChatText.reportAction) }, onClick = {
                                menuOpen = false
                                onReport(row)
                            })
                            // 〔판 13 · A46〕 [신고] 뒤 · [차단] 앞(아이폰 차례). 가린 자리표엔 [다시 보이기].
                            if (canHide) DropdownMenuItem(
                                text = { Text(TeamChatHideText.hideAction) },
                                onClick = {
                                    menuOpen = false
                                    onHide(row, true)
                                },
                                modifier = Modifier.testTag(TeamChatTags.hideItem(row.messageID)),
                            )
                            if (canUnhide) DropdownMenuItem(
                                text = { Text(TeamChatHideText.unhideAction) },
                                onClick = {
                                    menuOpen = false
                                    onHide(row, false)
                                },
                                modifier = Modifier.testTag(TeamChatTags.unhideItem(row.messageID)),
                            )
                            if (row.canBlock) DropdownMenuItem(text = { Text(TeamChatText.blockAction) }, onClick = {
                                menuOpen = false
                                onBlock(row)
                            })
                        }
                    }
                    // 사진에 함께 온 글(다른 기기가 설명을 붙였을 때)은 사진 밑에 따로 — 판 13 부터 글 말풍선과 같은 고르기 칸(예전엔 길게 누르기가 없었다).
                    if (row.photo != null && row.body != null) {
                        if (row.isHidden) TextBubble(row, null) else SelectableTextBubble(row, reportAction, blockAction, onOpenMention, openPicker, hideAction)
                    }
                }
                if (!row.isMine) row.timeText?.let { TimeLabel(it, row.messageID) }
            }
            // 〔판 13 · 반응〕 말풍선 바로 밑 칩(시각은 말풍선 옆에 남는다 — 칩을 바깥 줄에 둔다). 누르면 켜고 끄기 · 길게 누르면 누른 사람.
            ChatReactionChips(
                owner = row.messageID.toString(),
                chips = row.reactions,
                alignEnd = row.isMine,
                interactive = canReact,
                onTap = { key -> store.react(teamID, row.messageID, key) },
                onPeople = { key -> store.openReactionPeople(teamID, row.messageID, key) },
                modifier = Modifier.padding(top = 2.dp),
            )
        }
    }
}

/** 말풍선 옆 시각("13:05") — 1:1 대화의 곁 글자와 같은 글꼴 · 색. 같은 분 묶음의 마지막 말풍선에만 선다. */
@Composable
private fun TimeLabel(text: String, messageID: Long) {
    Text(
        text,
        style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal),
        color = AingTheme.colors.label2,
        maxLines = 1,
        modifier = Modifier.padding(bottom = 2.dp).testTag(TeamChatTags.time(messageID)),
    )
}

/**
 * 보낸 사람 얼굴(지름 [TeamChatRowMetrics.avatar]): 탈퇴면 1:1 과 같은 '탈' 이니셜 원([DeletedPersonAvatar] · 판 14 F16), 그 밖은 공용 [PersonAvatar]
 * (올린 사진 → 착용 캐릭터 → 이니셜 — 앱의 다른 사람 줄과 같은 규칙 · 사진은 앱 한 벌 캐시라 80명 방을 스크롤해도 다시 받지 않는다).
 */
@Composable
private fun SenderAvatar(row: TeamChatRowModel, onOpen: (() -> Unit)? = null) {
    val sender = row.sender
    val tag = Modifier.testTag(TeamChatTags.avatar(row.messageID)).then(if (sender == null) Modifier else Modifier.opensProfile(onOpen))
    if (sender == null) {
        // 줄 표식은 바깥 상자에 — 같은 마디에 두면 부품의 '탈퇴 얼굴' 표식이 가려진다(시험이 세 자리 같은 부품을 표식으로 잰다).
        Box(tag) { DeletedPersonAvatar(TeamChatRowMetrics.avatar) }
    } else {
        PersonAvatar(row.senderName, sender.userId, sender.avatarUrl, TeamChatRowMetrics.avatar, modifier = tag, characterHint = sender.character)
    }
}

/**
 * 이모티콘 말풍선 — 1:1 과 같은 판정([StickerArt.drawable] 하나): 그림이 있으면 배경 없는 120dp 그림, 아직 읽는 중이면 같은 크기의 빈 자리(높이가 튀지 않게),
 * 그림이 없으면 날것 토큰이 아니라 '아잉이 기쁨' 글자 말풍선. 길게 누르기는 글 말풍선과 같은 메뉴([복사](토큰) · [신고] · [차단]).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun StickerBubble(row: TeamChatRowModel, art: StickerArtState, onLongPress: (() -> Unit)?) {
    val body = row.body.orEmpty()
    val drawn = StickerArt.drawable(body, art)
    when {
        drawn != null -> Image(
            drawn.second,
            contentDescription = AingStickerText.accessibilityLabel(drawn.first),
            modifier = Modifier
                .size(TeamChatRowMetrics.sticker)
                .combinedClickable(onClick = {}, onLongClick = onLongPress)
                .testTag(TeamChatTags.sticker(row.messageID)),
        )
        StickerArt.isPendingArt(body, art) -> Spacer(Modifier.size(TeamChatRowMetrics.sticker))
        else -> TextBubble(row, onLongPress, text = AingStickerArtNames.fallbackText(body))
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun TextBubble(row: TeamChatRowModel, onLongPress: (() -> Unit)?, text: String = row.body.orEmpty()) {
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
            text,
            style = MaterialTheme.typography.bodyMedium.copy(fontStyle = if (row.isHidden) FontStyle.Italic else FontStyle.Normal),
            color = if (row.isHidden) colors.label2 else ink,
        )
    }
}

/**
 * 〔판 13 · 대화방 손보기 1·2·3 — 1:1 과 같은 부품〕 글 말풍선 = 고르기 칸(ChatFormattedText · FormattedBubbleTouch — 1:1 판 7 과 한 벌).
 *  · 길게 누르면 낱말을 고르고 손잡이로 넓힌다. 시스템 도구 막대: [복사](고른 글 · 서식 없이 · 링크는 실제 주소째) · [모두 선택] · [번역](기기가 내놓으면)
 *    + 남의 글이면 [신고] · [차단](예전 길게 누르기 메뉴의 두 항목 — 고른 구간을 먼저 지우고 연다).
 *  · http/https 주소와 `[글](주소)` 는 밑줄 링크 — 한 번 누르면 기본 브라우저로 연다(여는 문은 ChatBubbleMarkdown.follow 하나 · 고르는 중이면 안 연다).
 *    javascript: · intent: · 우리 앱 주소 같은 것은 글자로 남는다(코어 ChatMarkdown — 1:1 과 같은 규칙). 미리보기는 만들지 않는다.
 *  · 제목(# ) · 굵게(**)도 1:1 처럼 그린다(세 기기 같은 판에 함께 켠다 — 인계 '공통으로 지킬 것').
 *  · 바탕 상자(색 · 가는 테두리 · 12/8 여백 · 260dp)와 글꼴(bodyMedium)은 예전 그룹 말풍선 그대로다.
 *  · TalkBack: 말풍선 하나를 한 덩이로 읽고 동작 [복사](원문) · 링크마다 '링크 열기: …' · [신고] · [차단]을 단다(예전 길게 누르기 메뉴를 대신한다).
 */
@Composable
private fun SelectableTextBubble(
    row: TeamChatRowModel,
    onReport: (() -> Unit)?,
    onBlock: (() -> Unit)?,
    onMention: ((String, String) -> Unit)? = null,
    onReact: (() -> Unit)? = null,
    onHide: (() -> Unit)? = null,
    /** 〔A06 둘째 판〕 길게 누르기 덮개를 여는 곳(폰) — 있으면 길게 누르기가 낱말 고르기 대신 덮개다. */
    onPress: (() -> Unit)? = null,
    /** 〔A06〕 TalkBack [지우기](내 글 10분 안). */
    onUnsend: (() -> Unit)? = null,
    /** 〔답장〕 받은 답장의 원글(안 B — 말풍선 안 위쪽) · 원글로 올라가기 · TalkBack [답장]. */
    reply: com.yehsung.aingcheck.core.wire.models.ChatReplyTo? = null,
    onJump: (() -> Unit)? = null,
    onReply: (() -> Unit)? = null,
) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(16.dp)
    val body = row.body.orEmpty()
    // 〔판 13 · 멘션〕 부른 사람(겹침 없이 · 본문 차례) — 누르기 · TalkBack '프로필 보기: @이름'. 이름은 그 글자에서 '@' 를 뗀 것.
    val mentionTargets = remember(body, row.mentions) {
        row.mentions.map { it.userId.trim().lowercase() to body.substring(it.start, it.start + it.length) }.distinctBy { it.first }
    }
    val mentionTap: ((String) -> Unit)? = onMention?.let { open ->
        { userID: String -> mentionTargets.firstOrNull { it.first == userID }?.let { open(userID, it.second.removePrefix("@")) } }
    }
    val clipboard = LocalClipboardManager.current
    val uriHandler = LocalUriHandler.current
    val open: (String) -> Unit = { address -> ChatBubbleMarkdown.follow(address) { runCatching { uriHandler.openUri(it) } } }
    // 〔판 13 · #d_CJxxRfAyalfw〕 굵게 · 제목은 서버 스위치가 켜졌을 때만 — 꺼지면 '링크만'(기호는 글자 그대로 · 링크 · 고르기 · 복사는 같다).
    val format = LocalGroupChatFormat.current
    val links = remember(body, format) { ChatBubbleMarkdown.linkActions(AingStickerText.preview(body), styles = format) }
    val actions = buildList {
        if (onReply != null) add(CustomAccessibilityAction(ChatReplyText.action) { onReply(); true })
        if (reply != null && reply.canJump && onJump != null) add(CustomAccessibilityAction(ChatReplyText.jumpAction) { onJump(); true })
        add(CustomAccessibilityAction(TeamChatText.copyAction) { clipboard.setText(AnnotatedString(body)); true })
        // 〔판 13 · 반응〕 [반응 달기] — 고르개를 연다(도구 막대와 같은 자리).
        if (onReact != null) add(CustomAccessibilityAction(ChatReactionText.addAction) { onReact(); true })
        for (link in links) add(CustomAccessibilityAction(link.title) { open(link.address); true })
        if (onMention != null) {
            for ((userID, token) in mentionTargets) {
                add(CustomAccessibilityAction(TeamChatText.mentionProfileActionPrefix + token) { onMention(userID, token.removePrefix("@")); true })
            }
        }
        if (onReport != null) add(CustomAccessibilityAction(TeamChatText.reportAction) { onReport(); true })
        if (onHide != null) add(CustomAccessibilityAction(TeamChatHideText.hideAction) { onHide(); true })
        if (onBlock != null) add(CustomAccessibilityAction(TeamChatText.blockAction) { onBlock(); true })
        if (onUnsend != null) add(CustomAccessibilityAction(ChatUnsendText.action) { onUnsend(); true })
    }
    val style = rememberGroupBubbleStyle()
    FormattedBubbleTouch(body, onStickerMenu = onPress, onOpen = open, onMention = mentionTap) { hit ->
        Box(
            Modifier
                .widthIn(max = 260.dp)
                // 〔판 20〕 보내는 중은 바탕만 옅다(1:1 자리 말풍선과 같은 0.6 — 글은 또렷하게).
                .background((if (row.isMine) colors.accentFill else colors.surface).copy(alpha = if (row.outgoing != null && !row.sendFailed) 0.6f else 1f), shape)
                // 〔판 13 · 멘션〕 나를 부른 글은 노란 테두리(계약 §2 mentions_me) — 받은 말풍선만(내 글은 나를 부를 수 없다).
                .then(
                    when {
                        row.isMine -> Modifier
                        row.mentionsMe -> Modifier.hairlineBorder(colors.goldText, 16.dp, MENTION_ME_BORDER)
                        else -> Modifier.hairlineBorder(colors.separator, 16.dp, AingDimens.hairline)
                    },
                )
                .chatBubbleSelectionMenu(
                    onReport = onReport?.let { report -> { hit.selection?.clear(); report() } },
                    onBlock = onBlock?.let { block -> { hit.selection?.clear(); block() } },
                    reportLabel = TeamChatText.reportAction,
                    blockLabel = TeamChatText.blockAction,
                    onReact = onReact?.let { react -> { hit.selection?.clear(); react() } },
                    onHide = onHide?.let { hide -> { hit.selection?.clear(); hide() } },
                    hideLabel = TeamChatHideText.hideAction,
                )
                .semantics(mergeDescendants = true) {
                    customActions = actions
                    if (row.mentionsMe) stateDescription = TeamChatText.mentionsMeState
                }
                .testTag(TeamChatTags.text(row.messageID))
                .padding(horizontal = 12.dp, vertical = 8.dp),
        ) {
            if (reply != null) {
                // 〔답장 · 안 B〕 말풍선 안 위쪽: 라벨 · 원글 한 줄 → 가는 선 → 답장 글(그룹 말풍선의 바탕 · 테두리 · 12/8 여백 그대로).
                ChatReplyInBubble(reply, row.isMine, onJump, onPress, tag = ChatReplyTags.quote(row.messageID.toString())) {
                    ChatFormattedText(body, row.isMine, style, hit, styles = format, mentions = row.mentions)
                }
            } else {
                ChatFormattedText(body, row.isMine, style, hit, styles = format, mentions = row.mentions)
            }
        }
    }
}

/** 〔판 13 · 멘션〕 나를 부른 글 말풍선 테두리 굵기(노란 테두리 — 가는 선보다 또렷하게). */
private val MENTION_ME_BORDER = 1.5.dp

/**
 * 〔판 13 · 대표 #d_CJxxRfAyalfw "세 기기 새 판이 다 나온 날 한꺼번에 켜기" · 계약 MARKDOWN-SWITCH〕 그룹 글 말풍선에 굵게 · 제목을 그릴까.
 * 방 화면이 서버 스위치(`TeamChatStore.formatOnFlow`)로 채운다. 기본은 꺼짐(값을 모르면 글자 그대로).
 */
internal val LocalGroupChatFormat = compositionLocalOf { false }

/** 그룹 글 말풍선 글꼴 표 — 본문은 예전 그룹 말풍선의 bodyMedium(1:1 은 titleSmall), 제목 단계는 1:1 과 같다. */
@Composable
private fun rememberGroupBubbleStyle(): ChatBubbleMarkdown.Style {
    val typography = MaterialTheme.typography
    val density = LocalDensity.current
    return remember(typography, density) {
        ChatBubbleMarkdown.style(
            body = typography.bodyMedium.copy(fontStyle = FontStyle.Normal),
            headingStyles = listOf(typography.headlineSmall, typography.titleLarge, typography.titleMedium),
            density = density,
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
    RequestPhotoWhileShown(photo.path, missing = state == null, store::requestPhoto)
    val bytes = store.photoImage(photo.path)
    val bitmap = rememberPhotoBitmap(bytes)
    val shape = RoundedCornerShape(14.dp)
    // 받았는데 그림으로 못 읽은 것도 못 보인 칸이다(도는 표시로 남지 않게).
    val failed = bitmap == null && (state == TeamChatPhotoState.failed || bytes != null)
    Box(
        Modifier
            .size(w.dp, h.dp)
            .clip(shape)
            // 〔새 디자인 3단계 · 아이폰 96a50e02〕 1:1 사진과 같은 부품 — 테 1 stroke · 못 보임 자리 surface.
            .background(if (failed) colors.surface else colors.fill, shape)
            .border(1.dp, colors.stroke, shape)
            .combinedClickable(
                role = Role.Button,
                onClick = { if (failed) store.retryPhoto(photo.path) else if (bitmap != null) onOpen(photo) },
                onLongClick = onLongPress,
            )
            .semantics { contentDescription = MessagePhotoText.openLabel }
            .testTag(TeamChatTags.photo(row.messageID)),
        contentAlignment = Alignment.Center,
    ) {
        when {
            bitmap != null -> Image(bitmap, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            failed -> MessagesPhotoUnavailableLabel(AppIcon.Refresh, TeamChatText.photoFailed)
            else -> CircularProgressIndicator(Modifier.size(18.dp).semantics { contentDescription = TeamChatText.photoLoading }, strokeWidth = 2.dp)
        }
    }
}

@Composable
private fun PhotoRefusedBox(messageID: Long) {
    val colors = AingTheme.colors
    // 〔새 디자인 3단계 · 아이폰 96a50e02〕 못 보임 자리 = surface + 테 1 stroke · 모서리 14 · 180×130 하나(1:1 실패와 같은 부품).
    val shape = RoundedCornerShape(14.dp)
    Box(
        Modifier.size(180.dp, 130.dp).background(colors.surface, shape).border(1.dp, colors.stroke, shape).testTag(TeamChatTags.photo(messageID)),
        contentAlignment = Alignment.Center,
    ) {
        MessagesPhotoUnavailableLabel(AppIcon.Image, TeamChatText.photoRefused)
    }
}

/** 입력줄 — 1:1 과 같은 판정(조합 중 확정 뒤 보내기 · 180자부터 카운터 · 200자 넘으면 빨강, 자르지 않음). */
@Composable
private fun RoomComposer(store: TeamChatStore, teamID: String, onPickPhoto: (() -> Unit)?, onSticker: (() -> Unit)? = null) {
    val colors = AingTheme.colors
    val state = rememberSaveable(teamID, saver = androidx.compose.foundation.text.input.TextFieldState.Saver) {
        androidx.compose.foundation.text.input.TextFieldState(store.draft(teamID))
    }
    val sync = rememberFieldStoreSync(teamID)
    BindFieldToStore(state, sync, read = { store.draft(teamID) }, write = { store.setDraft(it, teamID) })
    val text = state.text.toString()
    val composing = state.isComposing
    val counter = MessagesComposerRules.counterText(text)
    val overflowing = ComposerInputRules.isOverflowing(text)
    val sendable = MessageBody.validate(text) is MessageBodyValidation.ok
    val blocked = !store.sendOpen
    val sendEnabled = ComposerInputRules.sendEnabled(composing, store.canSend(teamID) || sendable, focusBlocked = blocked)

    // 〔판 13 · 멘션 #d_KTgASmLvh9MM〕 커서 앞 '@검색어'면 입력줄 위에 그룹원 고르기 목록(나 · 내가 차단한 사람 뺌 — 계약 §5). 한글 조합 중 글자도
    //   칸 글자에 들어 있어 그대로 검색어가 된다. 처음 '@' 를 친 순간 명단(team_status_board)을 받는다 — 못 받았으면 목록 없이 글자로 남는다.
    val selection = state.selection
    val query = if (!blocked && selection.collapsed) TeamChatMentionRules.activeQuery(text, selection.end) else null
    val querying = query != null
    LaunchedEffect(querying, teamID) { if (querying) store.loadMentionRoster(teamID) }
    val candidates = if (query != null) store.mentionCandidates(teamID, query.text) else emptyList()
    val picked = store.pickedMentionsIn(teamID)
    val present = remember(text, picked) { TeamChatMentionRules.mentionsToSend(text, picked).toSet() }

    fun pick(candidate: TeamChatMentionCandidate) {
        val current = state.text.toString()
        val at = state.selection
        val live = if (at.collapsed) TeamChatMentionRules.activeQuery(current, at.end) else null
        if (live == null || !store.pickMention(teamID, candidate, current)) return
        val (next, cursor) = TeamChatMentionRules.insert(current, live, candidate.name)
        // 프로그램 편집 — 한글 조합도 여기서 끝난다(보낸 뒤 칸 비우기와 같은 길). 칸 → 스토어 초안은 BindFieldToStore 가 옮긴다.
        state.edit {
            replace(0, length, next)
            if (cursor >= length) placeCursorAtEnd() else placeCursorBeforeCharAt(cursor)
        }
    }

    fun send() {
        val plan = ComposerInputRules.sendPlan(state.text.toString(), state.isComposing)
        val committed = when (plan) {
            ComposerInputRules.SendPlan.None -> return
            is ComposerInputRules.SendPlan.Send -> plan.text
            is ComposerInputRules.SendPlan.CommitThenSend -> plan.text
        }
        // 확정 글을 스토어에 먼저 싣고 보낸다. 받았으면 **이 자리에서** 칸을 비운다(1:1 과 같다 — 바로 이어 친 글이 앞 글에 섞이거나 지워지지 않게).
        store.setDraft(committed, teamID)
        if (store.send(teamID)) {
            // 보낸 글은 스토어가 넘겨받았다 — 메아리 기준을 비운 칸으로 옮겨, 거절 때 스토어가 되돌린 글이 입력칸에 서게 한다.
            sync.handedOver("")
            state.clearText()
        }
    }

    // 〔판 16 다음 · 답장〕 띠(문이 열렸을 때만) — [답장]을 누르면 입력칸에 커서를 두고 키보드를 올린다.
    val reply = store.replyDraft(teamID)
    val fieldFocus = remember { androidx.compose.ui.focus.FocusRequester() }
    val keyboard = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
    LaunchedEffect(reply?.messageID) {
        if (reply != null && !blocked) {
            runCatching { fieldFocus.requestFocus() }
            keyboard?.show()
        }
    }
    // 〔판 18 · 'A 맑은 유리' — 모바일 디자인 덧붙임 12-20〕 1:1 과 같은 떠 있는 반투명 알약(바닥 바탕 띠 없음) · 단추는 그대로 · 사진만 '+'.
    //   답장 띠는 알약 안 위쪽 · 부르기 목록은 알약 위에 따로 떠 있는 반투명 둥근 카드.
    Column(
        Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin).padding(top = 6.dp, bottom = chatComposerBottomGap()),
        horizontalAlignment = Alignment.End,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (query != null && candidates.isNotEmpty()) {
            MentionPicker(candidates, limitReached = present.size >= TeamChatMentionRules.maxMentions, present = present, onPick = ::pick)
        }
        val line = when {
            !gateOf(store).sendEntriesOpen -> TeamChatText.suspended
            else -> store.notice
        }
        line?.let { InlineNotice(it, if (store.noticeIsError || blocked) NoticeKind.Warning else NoticeKind.Info, Modifier.testTag(TeamChatTags.NOTICE)) }
        if (counter != null) {
            Text(counter, style = MaterialTheme.typography.labelSmall, color = if (overflowing) colors.danger else colors.label2,
                modifier = Modifier.padding(end = 8.dp).testTag(TeamChatTags.COUNTER))
        }
        Column(
            Modifier.fillMaxWidth()
                .liquidGlass(RoundedCornerShape(GLASS_PILL_RADIUS), edge = if (overflowing) colors.danger else null, dense = true)
                .padding(horizontal = 4.dp, vertical = 2.dp)
                .testTag(TeamChatTags.COMPOSER_PILL),
        ) {
            // 〔답장〕 띠는 알약 안 위쪽(그림 reply-strip-* · 맑은 유리).
            if (reply != null) ChatReplyStrip(reply, onCancel = { store.cancelReply(teamID) }, Modifier.padding(start = 8.dp, top = 6.dp))
            Row(verticalAlignment = Alignment.Bottom) {
                val showsPhoto = onPickPhoto != null && store.showsPhotoButton
                if (onPickPhoto != null && showsPhoto) {
                    val enabled = store.canPickPhoto(teamID)
                    Box(
                        Modifier.glassPlusSlot()
                            .clickable(enabled = enabled, role = Role.Button, onClick = onPickPhoto)
                            .semantics { contentDescription = MessagePhotoText.buttonLabel }
                            .testTag(TeamChatTags.PHOTO_BUTTON),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (store.photoPreparing) {
                            CircularProgressIndicator(Modifier.offset(x = GLASS_PLUS_ICON_SHIFT).size(16.dp), strokeWidth = 2.dp)
                        } else {
                            // 〔판 18 · 맑은 유리〕 1:1 과 같은 '+' 22 label(꺼지면 label3) · 이름 '사진'은 그대로.
                            AingIcon(AppIcon.Add, null, Modifier.offset(x = GLASS_PLUS_ICON_SHIFT), size = 22.dp, tint = if (enabled) colors.label else colors.label3)
                        }
                    }
                }
                AingTextInput(
                    state = state,
                    placeholder = TeamChatRoomText.placeholder,
                    modifier = Modifier.weight(1f).heightIn(min = 44.dp).padding(start = if (showsPhoto) 0.dp else 14.dp, top = 11.dp, bottom = 11.dp, end = 4.dp)
                        .focusRequester(fieldFocus),
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 1, maxHeightInLines = 5),
                    enabled = !blocked,
                    tag = TeamChatTags.COMPOSER_FIELD,
                )
                // 아잉이 이모티콘 단추 — 1:1 유리 알약과 같은 차례(입력칸 뒤 · 보내기 앞). 막혔으면 흐리게 꺼진다.
                if (onSticker != null) StickerButton(onSticker, enabled = !blocked, tag = TeamChatTags.STICKER_BUTTON)
                Box(
                    Modifier.size(MessagesComposerRules.minimumTouchTarget.dp)
                        .clickable(enabled = sendEnabled, role = Role.Button, onClick = ::send)
                        .semantics { contentDescription = TeamChatRoomText.send }
                        .testTag(TeamChatTags.SEND),
                    contentAlignment = Alignment.Center,
                ) {
                    Box(Modifier.size(32.dp).background(if (sendEnabled) colors.accentFill else colors.fill, CircleShape), contentAlignment = Alignment.Center) {
                        AingIcon(AppIcon.ArrowUpward, null, size = 16.dp, tint = if (sendEnabled) colors.onAccentFill else colors.label3)
                    }
                }
            }
        }
    }
}

private fun gateOf(store: TeamChatStore) = store.context.serverGate

/**
 * 〔판 13 · 멘션〕 '@' 고르기 목록 — 입력줄 바로 위 둥근 카드(모바일 디자인 SCREENS.md 제안: 반지름 18 · 사람 줄 44(얼굴 28 + 15/500) · 4줄 보이고 넘김).
 * 이미 10명을 불렀으면 맨 위에 한 줄을 띄우고 새 사람 줄은 흐리게 끈다(이미 부른 사람은 다시 고를 수 있다 — 수가 늘지 않는다).
 */
@Composable
private fun MentionPicker(
    candidates: List<TeamChatMentionCandidate>,
    limitReached: Boolean,
    present: Set<String>,
    onPick: (TeamChatMentionCandidate) -> Unit,
) {
    val colors = AingTheme.colors
    Column(
        Modifier
            .fillMaxWidth()
            // 〔새 디자인 3단계 · 아이폰 442a568e〕 떠 있는 작은 유리. 〔판 18 · 맑은 유리〕 반투명 둥근 카드(알약 위에 따로 뜬다).
            .liquidGlass(RoundedCornerShape(MENTION_PICKER_RADIUS), dense = true)
            .padding(vertical = 4.dp)
            .testTag(TeamChatTags.MENTION_PICKER),
    ) {
        if (limitReached) {
            Text(
                TeamChatText.tooManyMentions, style = AingType.type13, color = colors.label2,
                modifier = Modifier.padding(horizontal = 14.dp, vertical = 6.dp),
            )
        }
        LazyColumn(Modifier.fillMaxWidth().heightIn(max = MENTION_ROW_HEIGHT * MENTION_VISIBLE_ROWS)) {
            items(candidates, key = { it.userID }) { candidate ->
                val enabled = !limitReached || candidate.userID in present
                Row(
                    Modifier
                        .fillMaxWidth()
                        .height(MENTION_ROW_HEIGHT)
                        .clickable(enabled = enabled, role = Role.Button) { onPick(candidate) }
                        .alpha(if (enabled) 1f else 0.4f)
                        .padding(horizontal = 14.dp)
                        .testTag(TeamChatTags.mentionRow(candidate.userID)),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    PersonAvatar(candidate.name, candidate.userID, candidate.avatarURL, 32.dp, characterHint = candidate.character)
                    Text(
                        candidate.name,
                        style = AingType.type15,
                        color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

private val MENTION_PICKER_RADIUS = 18.dp
private val MENTION_ROW_HEIGHT = 44.dp
private const val MENTION_VISIBLE_ROWS = 4

/**
 * 글 신고 시트(report_target 'team_chat') — 〔다듬기 3〕 그룹 길 신고 한 벌([GroupReportSheet]): 제목 '이 글을 신고할까요?' · 이유 넷 ·
 * '기타'면 직접 적기(200자 — 넘치면 보내지 않음). 정지된 계정은 제보 탭 안내.
 */
@Composable
private fun TeamChatReportSheet(store: TeamChatStore, teamID: String, target: TeamChatRowModel, onDone: () -> Unit) {
    val scope = rememberCoroutineScope()
    val suspended = gateOf(store).stateFlow.collectAsState().value.isSuspended
    Box(Modifier.fillMaxWidth().testTag(TeamChatTags.REPORT_SHEET)) {
        GroupReportSheet(
            title = TeamChatText.reportTitle,
            isSending = store.isReporting,
            notice = store.notice?.takeIf { store.noticeIsError },
            lede = TeamChatText.reportLede,
            suspended = suspended,
            key = "team_chat:$teamID:${target.messageID}",
            onSubmit = { reason, detail -> scope.launch { if (ReportDrafts.sending("team_chat:$teamID:${target.messageID}") { store.report(teamID, target, reason, detail) }) onDone() } },
            onClose = { if (!store.isReporting) onDone() },
        )
    }
}

/** 〔판 13 · 반응 · 계약 §2-3〕 누른 사람 시트 — 키마다 '❤️ 하트 3명' 머리와 사진 · 이름 줄(먼저 누른 사람부터 · 키마다 100명까지 · 차단 사이는 빠짐). 길게 누른 칩의 묶음이 맨 위. */
@Composable
private fun TeamChatReactionPeopleSheet(state: TeamChatReactionPeopleState, onRetry: () -> Unit, onClose: () -> Unit) {
    val colors = AingTheme.colors
    Column(Modifier.fillMaxWidth().padding(bottom = 24.dp).testTag(TeamChatTags.REACTION_PEOPLE)) {
        SheetHeader(ChatReactionText.peopleTitle, onClose)
        when {
            state.loading -> Row(
                Modifier.fillMaxWidth().padding(24.dp),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                Spacer(Modifier.width(8.dp))
                Text(ChatReactionText.peopleLoading, style = AingType.type13, color = colors.label2)
            }
            state.failed -> Column(
                Modifier.fillMaxWidth().padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(ChatReactionText.peopleFailed, style = AingType.type15, color = colors.label2, textAlign = TextAlign.Center)
                AingButton(ChatReactionText.peopleRetry, onRetry, kind = AingButtonKind.Gray)
            }
            else -> {
                val ordered = state.groups.sortedBy { if (it.key == state.focusKey) 0 else 1 }
                LazyColumn(Modifier.fillMaxWidth().heightIn(max = 480.dp)) {
                    for (group in ordered) {
                        val kind = ChatReactionKind.of(group.key) ?: continue
                        val count = group.count ?: group.people.size.toLong()
                        item(key = "h-${group.key}") {
                            Text(
                                ChatReactionText.peopleHeader(kind, count),
                                style = AingType.type15Strong,
                                color = colors.label,
                                modifier = Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin).padding(top = 14.dp, bottom = 4.dp)
                                    .semantics { heading() },
                            )
                        }
                        items(group.people, key = { "p-${group.key}-${it.userId}" }) { person ->
                            Row(
                                Modifier.fillMaxWidth().heightIn(min = 44.dp).padding(horizontal = AingDimens.sideMargin),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                val name = person.displayName?.takeIf { it.isNotEmpty() } ?: TeamChatText.deletedUser
                                PersonAvatar(name, person.userId, person.avatarUrl, 32.dp, characterHint = person.character)
                                Text(name, style = AingType.type15, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        val rest = count - group.people.size
                        if (rest > 0) {
                            item(key = "m-${group.key}") {
                                Text(
                                    ChatReactionText.peopleMore(rest),
                                    style = AingType.type13,
                                    color = colors.label2,
                                    modifier = Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 8.dp),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
