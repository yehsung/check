// 원본: Sources/CheckMobileKit/Messages/MessagesConversationView.swift @ 3bd04bd
// 원본: Sources/CheckMobileKit/Messages/MessagesPokeLogView.swift @ 3bd04bd (찌르기 기록 줄 — 말풍선이 아니다)
// 원본: Sources/CheckMobileKit/Messages/MessagesBubbleTextLayout.swift @ 3bd04bd (한글 어절 단위 줄바꿈 → Compose LineBreak.WordBreak.Phrase)
//
// 한 사람과의 대화(시안 B 04): 머리(뒤로 · 상대 얼굴 · ⋮) · 유리 이름표("근무 중 · 서울" · 상태메시지) · 맨 위 "⏱ 24시간이 지난 메시지는 사라져요" ·
// 날짜 줄 · 말풍선(받은 것 왼쪽 회색, 보낸 것 오른쪽 파랑) · 곁 "1 13:52"(같은 분 묶음의 마지막에만 시각) · 찌르기 줄 · 보내는 중 자리 말풍선 · 입력줄.
//
// 이 화면이 서 있는 동안 스토어는 "그 대화가 보인다"로 안다(conversationDidAppear/Disappear — 화면 인스턴스 표식). 읽음 처리·즉시 이력은 스토어가 판정한다.
// 줄은 LazyColumn(reverseLayout) — 짧은 대화는 입력칸 쪽(아래)에 붙고 처음부터 바닥이 보인다(E§4.3).
//
// 신고·차단 세 입구(E§4.3): ① 머리 ⋮ 메뉴(ReportBlockMenuButton) ② 받은 말풍선 길게 누르기 → [이 메시지 신고하기] ③ 오목 채팅 서랍 ⋮(W4-a 가 같은 단추).
// 신고는 **받은 말풍선만**이다 — 내 말을 내가 신고하는 길은 만들지 않는다.
// ②의 모양(판 7 · 대표 답 #d_M9wR9l9VLNvx "말풍선에서 바로 길게 눌러 고르기"): 서식 켠 조립(폰)의 **글 말풍선**은 길게 누르면 글을 고르고, 시스템 도구 막대
// ([복사] · [모두 선택] · [번역] + [이 메시지 신고하기])가 뜬다(ChatBubbleSelection.kt). 이모티콘 말풍선 · 꺼진 조립(Windows)은 예전 길게 누르기 메뉴 그대로다.
package com.yehsung.aingcheck.ui.screens.messages

import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import androidx.compose.ui.draw.clip
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import com.yehsung.aingcheck.core.stores.profile.PersonProfileOrigin
import com.yehsung.aingcheck.core.stores.profile.PersonProfileText
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileHost
import com.yehsung.aingcheck.ui.screens.profile.PersonProfileRequest
import com.yehsung.aingcheck.ui.screens.profile.canOpen
import com.yehsung.aingcheck.core.stores.messages.cancelPhotoDraftFromPreview
import com.yehsung.aingcheck.core.stores.messages.photoDraft
import com.yehsung.aingcheck.core.wire.messages.MessagePhotoText
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.stores.messages.loadOlderMessages
import com.yehsung.aingcheck.core.stores.messages.olderRowState
import com.yehsung.aingcheck.core.stores.messages.expiryNotice
import com.yehsung.aingcheck.core.stores.messages.MessagesOlderAutoLoad
import com.yehsung.aingcheck.core.stores.messages.MessagesOlderRowState
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.text.selection.rememberSelectionState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.AingStickerText
import com.yehsung.aingcheck.core.rules.text.ChatMarkdown
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.rules.text.ChatUnsendRules
import com.yehsung.aingcheck.core.rules.text.ChatPressText
import com.yehsung.aingcheck.ui.screens.session.kit.hairlineBorder
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.core.rules.text.ChatMarkdownPiece
import com.yehsung.aingcheck.core.rules.text.ChatMarkdownPieces
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.messages.MessageEntry
import com.yehsung.aingcheck.core.stores.messages.MessageMuteNotice
import com.yehsung.aingcheck.core.stores.messages.MessageMuteText
import com.yehsung.aingcheck.core.stores.messages.MessagesBubbleLine
import com.yehsung.aingcheck.core.stores.messages.MessagesConversationHeader
import com.yehsung.aingcheck.core.stores.messages.MessagesConversationItem
import com.yehsung.aingcheck.core.stores.messages.MessagesConversationRules
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesPeerPresence
import com.yehsung.aingcheck.core.stores.messages.MessagesPendingOutgoing
import com.yehsung.aingcheck.core.stores.messages.MessagesPokeLogLine
import com.yehsung.aingcheck.core.stores.messages.MessagesPresenceRules
import com.yehsung.aingcheck.core.stores.messages.MessagesScrollFollow
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.EmptyStateView
import com.yehsung.aingcheck.ui.screens.session.kit.FocusChip
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.StatusDot
import com.yehsung.aingcheck.ui.screens.session.kit.StickerArt
import com.yehsung.aingcheck.ui.screens.session.kit.StickerArtState
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.session.kit.rememberStickerArt
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingChatColors
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import kotlinx.coroutines.launch
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

/** 대화 화면 글자(Swift 화면 리터럴). */
object ConversationText {
    const val back = "뒤로"
    const val copy = "복사"
    const val sending = "보내는 중"
    const val sent = "보냄"
}

/**
 * 대화 화면. [onBack] 은 목록으로 돌아간다. [onLeave] 는 차단·"신고하면서 차단" 뒤에 부른다 — 그 대화는 이미 숨었으니 목록으로 빠져나온다.
 * [composerState] 는 계측 시험(IME 재생)이 입력칸 상태를 쥐려고 넘긴다.
 */
@Composable
fun ConversationScreen(
    store: MessagesStore,
    peerID: String,
    onBack: () -> Unit,
    onLeave: () -> Unit = onBack,
    modifier: Modifier = Modifier,
    composerState: TextFieldState? = null,
    onPickPhoto: (() -> Unit)? = null,
    profile: PersonProfileDeps? = null,
    isPhone: Boolean = false,
    /** 〔A06 둘째 판〕 말풍선 길게 누르기 덮개(폰 껍데기가 만들어 넘긴다 — 뒤로 가기 · 기기 번역 포함). null 이면 예전 길게 누르기(Windows). */
    press: ChatPressState? = null,
) {
    // 〔판 14 · 대표 고칠 점 ③〕 폰 대화방은 어두운 모드에서 강조색 가족이 판 13 파랑(밝은 모드 · Windows 그대로).
    AingChatColors(enabled = isPhone) {
        ChatPressHost(press) {
            ConversationScreenContent(store, peerID, onBack, onLeave, modifier, composerState, onPickPhoto, profile, isPhone)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalUuidApi::class)
@Composable
private fun ConversationScreenContent(
    store: MessagesStore,
    peerID: String,
    onBack: () -> Unit,
    onLeave: () -> Unit = onBack,
    modifier: Modifier = Modifier,
    composerState: TextFieldState? = null,
    /** 시스템 사진 고르기를 여는 곳(판 9 — Android 껍데기가 넣는다 · Windows v1 은 null → [사진] 버튼 없음). */
    onPickPhoto: (() -> Unit)? = null,
    /**
     * 〔프로필 12-05〕 머리 얼굴 · 이름표를 누르면 뜨는 프로필 시트의 재료(폰 조립만 — Windows 는 null → 누름 없음). 그룹 문이 닫혔거나 탈퇴한 상대 ·
     * 이름을 모르는 머리(얼굴 대신 일반 인물 기호)는 누를 수 없다. 시트의 [메시지 보내기]는 시트만 닫는다(이미 이 대화다).
     */
    profile: PersonProfileDeps? = null,
    /**
     * 〔새 디자인 3단계 · 아이폰 96a50e02〕 폰 그림 — 머리 가운데 얼굴 32 + 이름표(옛 아래 유리 이름표 없음) · 쓰기 줄 C22 · 새 글 유리 알약 36.
     * 거짓이면 옛 그림 그대로(Windows 플라이아웃은 v1 동결). 보내기 · 판정 · 서버 호출은 두 길이 같다.
     */
    isPhone: Boolean = false,
) {
    val colors = AingTheme.colors
    val token = rememberSaveable(peerID) { Uuid.random().toString() }
    DisposableEffect(store, peerID, token) {
        store.conversationDidAppear(peerID, token)
        onDispose { store.conversationDidDisappear(token) }
    }
    var showsBlock by rememberSaveable(peerID) { mutableStateOf(false) }
    var reportTarget by remember(peerID) { mutableStateOf<MessagesReportTarget?>(null) }
    var showsStickers by rememberSaveable(peerID) { mutableStateOf(false) }
    var showsProfile by remember(peerID) { mutableStateOf(false) }
    // 〔A06〕 [지우기] 확인 창이 묻는 글 id.
    var unsendTarget by remember(peerID) { mutableStateOf<String?>(null) }
    // 채팅 서식(판 7 — 제목·굵게·링크)은 폰 조립만 켠다(MessagesStore.chatMarkdown). 꺼져 있으면(Windows) 말풍선 · 메뉴 · TalkBack 이 예전 글자 그대로다.
    val formatting = store.chatMarkdown

    val now = rememberNow(store.context.clock, everySeconds = 60)
    val items = store.conversationItems(peerID)
    val header = store.conversationHeader(peerID)
    val board = if (header.avatarName == null) null else store.presenceBoard(now)
    val presence = board?.peers?.get(peerID)
    val statusMessage = board?.statuses?.get(peerID)
    // 상대가 집중 중인가(판 7 · 대표 요청 5) — 이름표 '집중 중' 칩. 판(board)이 아니라 스토어 판정이다: 입력줄 잠금과 같은 값이어야 하고,
    // 판은 이름을 알 때만 계산한다(이름 모르는 대화도 잠금은 선다). 내 집중은 칩이 아니라 입력줄 사유 줄이 말한다(칩은 상대의 상태다).
    val peerFocused = store.isPeerFocused(peerID)
    val peerDisplayName = store.peerName(peerID) ?: MessagesConversationHeader.fallbackTitle
    // 〔판 10 · WP-11〕 탈퇴한 상대: 이름은 '탈퇴한 사용자'(store.peerName) · 얼굴은 '탈' 이니셜 원(판 14 · F16) · ⋯ 에 [차단] 없음 · 신고 시트에 '차단도 하기' 없음.
    val canBlock = store.showsBlockAction(peerID)
    val profileGate by store.context.serverGate.stateFlow.collectAsState()
    val openProfile: (() -> Unit)? =
        if (header.avatarName != null && profile.canOpen(peerID, profileGate.groupsOpen)) ({ showsProfile = true }) else null
    val stickerArt = rememberStickerArt()
    val scope = rememberCoroutineScope()
    // 메시지 사진(판 9): 크게 보는 사진 · 말풍선이 그림을 받는 묶음.
    var photoViewer by remember(peerID) { mutableStateOf<com.yehsung.aingcheck.core.wire.models.MessagePhotoAttachment?>(null) }
    // 사진을 다룰 수 없는 조립(Windows v1 동결)은 묶음이 없다 → 사진 줄은 예전처럼 글('📷 사진')로 그린다.
    val photoHooks = remember(store, store.photoEncoder != null) {
        if (store.photoEncoder == null) null else MessagesPhotoHooks.of(store) { photoViewer = it }
    }

    Column(modifier.fillMaxSize().background(colors.background).imePadding().testTag(MessagesTags.CONVERSATION_SCREEN)) {
        ConversationTopBar(
            header = header,
            peerID = peerID,
            avatarURL = store.peerAvatarURL(peerID),
            presence = presence,
            onBack = onBack,
            onReport = { reportTarget = MessagesReportTarget(peerID, peerDisplayName, canBlock = canBlock) },
            onBlock = if (canBlock) ({ showsBlock = true }) else null,
            peerDeleted = !canBlock,
            onOpenProfile = openProfile,
            // 〔판 13 · A05〕 종 — 서버에 함수가 있다고 들었을 때만(MessageMuteStore.showsBell). 탈퇴한 상대는 없다.
            muteBell = if (canBlock && store.mutes.showsBell(peerID)) {
                val muted = store.mutes.isMuted(peerID)
                MuteBell(muted = muted, saving = store.mutes.isSaving(peerID)) { store.mutes.setMuted(peerID, !muted) }
            } else {
                null
            },
            isPhone = isPhone,
            statusMessage = statusMessage,
            isFocused = peerFocused,
        )
        // 〔새 디자인 3단계〕 폰은 이름표가 머리 가운데(얼굴 옆)에 있다 — 아래 유리 이름표 띠는 옛 그림(Windows)만.
        if (!isPhone) Nameplate(header, presence, statusMessage, peerFocused, onOpenProfile = openProfile)
        // 〔새 디자인 4단계 · §10 C21〕 폰은 알림 끄기 한 줄을 목록 위 토스트로(아래 Box) — Windows 는 옛 한 줄 그대로.
        if (!isPhone) store.mutes.notice?.takeIf { it.peerID == peerID }?.let { notice -> MuteNoticeLine(notice, onShown = { store.mutes.dismissNotice(notice) }) }
        // 〔판 18 · 맑은 유리〕 폰은 입력 알약을 목록 위에 겹쳐 띄운다(대화가 밑으로 비쳐 흐른다) — 목록 아래 여백 = 알약 줄 높이. Windows 는 판 17 그대로(아래에 쌓음).
        var composerHeight by remember { mutableStateOf(0.dp) }
        val density = androidx.compose.ui.platform.LocalDensity.current
        val composerBox: @Composable (Modifier) -> Unit = { place ->
            Box(place.fillMaxWidth(), contentAlignment = Alignment.Center) {
                Box(Modifier.widthIn(max = READABLE_WIDTH)) {
                    if (composerState != null) {
                        MessageComposer(store, peerID, onStickerSheet = { showsStickers = true }, state = composerState, onPickPhoto = onPickPhoto, isPhone = isPhone, glass = isPhone)
                    } else {
                        MessageComposer(store, peerID, onStickerSheet = { showsStickers = true }, onPickPhoto = onPickPhoto, isPhone = isPhone, glass = isPhone)
                    }
                }
            }
        }
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
            ConversationList(
                items = items,
                stickerArt = stickerArt,
                blockNotice = store.blockNotice,
                blockNoticeIsError = store.blockNoticeIsError,
                // 〔다음 판 12-05〕 열 때 받는 최근 한 쪽이 오는 동안은 '불러오는 중'(30일 줄에서 연 대화가 '아직 주고받은 메시지가 없어요'로 깜빡이지 않게).
                empty = if (items.isEmpty()) MessagesConversationRules.emptyState(store.historyLoaded, store.historyFailed, olderLoading = store.olderLoading) else null,
                onRetry = { scope.launch { store.retryConversation(peerID) } },
                onReportMessage = { entry ->
                    reportTarget = MessagesReportTarget(peerID, if (canBlock) entry.peerName else peerDisplayName, entry.id, entry.body, canBlock = canBlock)
                },
                formatting = formatting,
                modifier = Modifier.widthIn(max = READABLE_WIDTH),
                onResend = { store.resendFailed(it) },
                onDiscard = { store.discardFailed(it) },
                // 지난 대화(메시지 30일 보관). 〔다음 판 12-05〕 단추 없이 위 끝에 가까워지면 저절로 부른다(실패만 눌러서 다시).
                expiryText = store.expiryNotice,
                olderRow = store.olderRowState(peerID),
                onOlder = { store.loadOlderMessages(peerID) },
                photoHooks = photoHooks,
                // 〔판 13 · 반응〕 폰 조립(chatReactionsGate)만 — Windows 는 꺼진 채라 칩 · [반응 달기]가 없다.
                reactionHooks = if (store.reactions.enabled) MessagesReactionHooks(store, peerID) else null,
                isPhone = isPhone,
                // 〔A06〕 내 글 10분 안 [지우기] — 판정은 스토어 한 곳(문 · 내 글 · 10분 · 자리표 아님).
                unsendHooks = MessagesUnsendHooks(store, onAsk = { unsendTarget = it.id }),
                // 〔판 16 다음 · 답장〕 [답장] 문은 스토어 한 곳(chat_reply · 지운 글 아님). 받은 답장의 원글은 문과 상관없이 그린다.
                replyHooks = MessagesReplyHooks(store, peerID),
                bottomInset = if (isPhone) composerHeight else 0.dp,
            )
            // 대화방 안의 안내는 위 자리(아래는 쓰기 칸 · '새 글' 단추 자리) — 둘이 겹치면 위아래로 쌓는다.
            Column(Modifier.align(Alignment.TopCenter), horizontalAlignment = Alignment.CenterHorizontally) {
                if (isPhone) store.mutes.notice?.takeIf { it.peerID == peerID }?.let { notice ->
                    MuteNoticeToast(notice, onShown = { store.mutes.dismissNotice(notice) })
                }
                store.reactions.notice?.takeIf { it.peerID == peerID.lowercase() }?.let { notice ->
                    ReactionNoticeLine(notice.text, notice.serial, onShown = { store.reactions.dismissNotice(notice) })
                }
            }
            if (isPhone) {
                ChatBottomFade(composerHeight, Modifier.align(Alignment.BottomCenter))
                composerBox(Modifier.align(Alignment.BottomCenter).onSizeChanged { composerHeight = with(density) { it.height.toDp() } })
            }
        }
        if (!isPhone) composerBox(Modifier)
    }

    if (profile != null && showsProfile) {
        // 시트는 목록 밖(화면 맨 위)에서 띄운다 — 목록 키 · 스크롤(지난 대화 저절로 불러오기)을 건드리지 않는다.
        PersonProfileHost(
            profile,
            PersonProfileRequest(peerID, peerDisplayName, PersonProfileOrigin.Conversation, groupID = null, avatarURL = store.peerAvatarURL(peerID)),
            onDone = { showsProfile = false },
            onLeave = onLeave,
        )
    }
    // 〔A06〕 [지우기] 확인 — 그룹장 가리기 확인과 같은 부품(빨간 [지우기] · [취소]).
    unsendTarget?.let { messageID ->
        com.yehsung.aingcheck.ui.screens.groups.ConfirmDialog(
            title = ChatUnsendText.confirmTitle,
            body = ChatUnsendText.confirmBodyDirect,
            confirm = ChatUnsendText.action,
            destructive = true,
            onConfirm = {
                unsendTarget = null
                store.unsend(peerID, messageID)
            },
            onDismiss = { unsendTarget = null },
        )
    }
    if (showsBlock) {
        ModalPresenceMark()
        ModalBottomSheet(onDismissRequest = { showsBlock = false }, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = colors.surface) {
            MessagesBlockConfirmSheet(
                peerName = peerDisplayName,
                onConfirm = {
                    // 차단을 부르는 곳은 이 시트 하나다. 낙관적으로 지우고(스토어) 목록으로 빠져나온다 — 서버 응답을 기다리지 않는다.
                    showsBlock = false
                    store.blockPeer(peerID)
                    onLeave()
                },
                onClose = { showsBlock = false },
            )
        }
    }
    reportTarget?.let { target ->
        ModalPresenceMark()
        ModalBottomSheet(onDismissRequest = { if (!store.isSendingReport) reportTarget = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = colors.surface) {
            MessagesReportSheet(
                store = store,
                target = target,
                onSent = { blocked ->
                    reportTarget = null
                    // 신고하면서 차단했으면 이 대화는 이미 사라졌다 — 목록으로 빠져나온다.
                    if (blocked) onLeave()
                },
                onClose = { reportTarget = null },
            )
        }
    }
    // 고른 사진 미리 보기(보내기 전 — 보내는 중엔 밀어 닫기를 막는다) · 사진 크게 보기.
    store.photoDraft(peerID)?.let { draft ->
        ModalPresenceMark()
        ModalBottomSheet(
            onDismissRequest = { store.cancelPhotoDraftFromPreview() },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { it != androidx.compose.material3.SheetValue.Hidden || !store.isSending }),
            containerColor = colors.background,
        ) {
            MessagesPhotoPreviewSheet(store, peerID, draft)
        }
    }
    photoViewer?.let { photo -> photoHooks?.let { MessagesPhotoViewer(photo, it, onClose = { photoViewer = null }) } }
    if (showsStickers) {
        ModalPresenceMark()
        ModalBottomSheet(onDismissRequest = { showsStickers = false }, containerColor = if (isPhone) com.yehsung.aingcheck.ui.components.kit.liquidSheetColor() else colors.background) {
            MessagesStickerSheet(store, peerID, onClose = { showsStickers = false })
        }
    }
}

/** 머리: 뒤로 · 가운데 상대 얼굴(이름을 모르면 일반 인물 기호 — 가짜 이니셜 금지) · ⋮(신고 · 차단). */
@Composable
private fun ConversationTopBar(
    header: MessagesConversationHeader,
    peerID: String,
    avatarURL: String?,
    presence: MessagesPeerPresence?,
    onBack: () -> Unit,
    onReport: () -> Unit,
    onBlock: (() -> Unit)?,
    peerDeleted: Boolean = false,
    onOpenProfile: (() -> Unit)? = null,
    muteBell: MuteBell? = null,
    isPhone: Boolean = false,
    statusMessage: String? = null,
    isFocused: Boolean = false,
) {
    val colors = AingTheme.colors
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 4.dp)) {
        if (isPhone) {
            // 〔판 14 출시 전 R46 · C05〕 폰 머리 단추(뒤로 · 종 · ⋯)는 동그란 유리 단추 — 아이폰과 같다(전엔 맨 기호). Windows 옛 모양 그대로.
            com.yehsung.aingcheck.ui.components.kit.GlassIconButton(
                sf("chevron.left", AppIcon.ChevronLeft), ConversationText.back, onBack, Modifier.align(Alignment.CenterStart).testTag(MessagesTags.BACK),
            )
        } else {
            Box(
                Modifier.align(Alignment.CenterStart).size(AingDimens.minimumTarget + 4.dp)
                    .clickable(role = Role.Button, onClick = onBack)
                    .semantics { contentDescription = ConversationText.back }
                    .testTag(MessagesTags.BACK),
                contentAlignment = Alignment.Center,
            ) { AingIcon(sf("chevron.left", AppIcon.ChevronLeft), null, size = 26.dp, tint = colors.label) }
        }
        // 〔프로필 12-05〕 얼굴을 누르면 프로필(누름은 의미 블록 안에 — 블록 밖 clickable 은 TalkBack 이 누르지 못한다).
        val faceOpen = if (peerDeleted) null else onOpenProfile
        if (isPhone) {
            // 〔새 디자인 3단계 · 아이폰 96a50e02〕 가운데 = 얼굴 32 + 이름표(사이 8). 양옆 단추 자리를 비워 둔다(이름이 길면 이름이 말줄임).
            Row(
                Modifier.align(Alignment.Center).padding(horizontal = PHONE_HEADER_SIDE),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HeaderFace(header, peerID, avatarURL, presence, peerDeleted, faceOpen, PHONE_HEADER_FACE)
                PhoneNameplate(header, presence, statusMessage, isFocused, onOpenProfile)
            }
        } else {
            HeaderFace(header, peerID, avatarURL, presence, peerDeleted, faceOpen, 40.dp, Modifier.align(Alignment.Center))
        }
        Row(Modifier.align(Alignment.CenterEnd), verticalAlignment = Alignment.CenterVertically) {
            muteBell?.let { MuteBellButton(it, glass = isPhone) }
            ReportBlockMenuButton(onReport, onBlock, glass = isPhone)
        }
    }
}

/** 〔새 디자인 3단계〕 폰 머리 얼굴 32(옛 40) · 가운데 묶음이 양옆 단추(뒤로 · 종 + ⋯)와 겹치지 않게 비우는 폭. */
private val PHONE_HEADER_FACE = 32.dp
private val PHONE_HEADER_SIDE = 92.dp

/** 머리 얼굴(탈퇴 = '탈' 원 · 이름 모름 = 일반 인물 기호 — 가짜 이니셜 금지). 누르면 프로필. */
@Composable
private fun HeaderFace(
    header: MessagesConversationHeader,
    peerID: String,
    avatarURL: String?,
    presence: MessagesPeerPresence?,
    peerDeleted: Boolean,
    faceOpen: (() -> Unit)?,
    size: androidx.compose.ui.unit.Dp,
    modifier: Modifier = Modifier,
) {
    val colors = AingTheme.colors
    Box(
        modifier
            .testTag(MessagesTags.HEADER_AVATAR)
            .clearAndSetSemantics {
                if (faceOpen != null) {
                    contentDescription = header.title
                    role = Role.Button
                    onClick(label = PersonProfileText.openHint) { faceOpen(); true }
                }
            }
            .then(if (faceOpen != null) Modifier.clickable(onClick = faceOpen) else Modifier),
    ) {
        val name = header.avatarName
        if (peerDeleted) {
            DeletedPersonAvatar(size)
        } else if (name != null) {
            PersonAvatar(name, peerID, avatarURL, size, status = presence?.status, ringColor = colors.background)
        } else {
            AingIcon(sf(MessagesConversationHeader.unknownAvatarSymbol, AppIcon.AccountCircle), null, size = size - 4.dp, tint = colors.label2)
        }
    }
}

/**
 * 〔새 디자인 3단계 · 아이폰 MessagesConversationNameplate 96a50e02〕 머리 가운데 이름표(얼굴 32 오른쪽 · 왼쪽 정렬): 이름 type15 600(+ '집중 중' 칩) /
 * 상태 한 줄 type12 500("● 근무 중 · 서울" — 근무 중이면 working, 아니면 label2 · 상태메시지는 같은 줄 ' · ' 뒤 꼬리 줄임 · 폭 220 까지).
 * TalkBack 은 옛 이름표와 같은 말을 읽는다(머리 특성 · 누르면 프로필).
 */
@Composable
private fun PhoneNameplate(
    header: MessagesConversationHeader,
    presence: MessagesPeerPresence?,
    statusMessage: String?,
    isFocused: Boolean,
    onOpenProfile: (() -> Unit)?,
) {
    val colors = AingTheme.colors
    val line = MessagesPresenceRules.headerLine(presence)
    val label = listOfNotNull(
        header.accessibilityLabel, if (isFocused) MessagesFocusText.accessibility else null, line, statusMessage?.let { "상태메시지 $it" },
    ).joinToString(", ")
    Column(
        Modifier
            .testTag(MessagesTags.NAMEPLATE)
            .clearAndSetSemantics {
                contentDescription = label
                heading()
                if (onOpenProfile != null) {
                    role = Role.Button
                    onClick(label = PersonProfileText.openHint) { onOpenProfile(); true }
                }
            }
            .then(if (onOpenProfile != null) Modifier.clickable(onClick = onOpenProfile) else Modifier),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                header.title, style = AingType.type15Strong, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
            if (isFocused) FocusChip(MessagesFocusText.conversationChip)
        }
        if (line != null || statusMessage != null) {
            Row(Modifier.widthIn(max = 220.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                val status = presence?.status
                if (status != null && status != PresenceStatus.off) StatusDot(status, 6.dp)
                if (line != null) {
                    Text(
                        line, style = AingType.type12Regular, maxLines = 1, softWrap = false,
                        color = if (status == PresenceStatus.working) colors.working else colors.label2,
                    )
                }
                if (statusMessage != null) {
                    if (line != null) Text("·", style = AingType.type12Regular, color = colors.label3Text, maxLines = 1)
                    Text(
                        statusMessage, style = AingType.type12Regular, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                }
            }
        }
    }
}

/** 〔판 13 · A05〕 1:1 대화 알림 끄기 종의 상태(누르면 [onToggle] — 반대 값으로). */
internal class MuteBell(val muted: Boolean, val saving: Boolean, val onToggle: () -> Unit)

/** 종 단추 — 켜짐은 종, 꺼짐은 빗금 종. 왕복이 날아가는 동안 잠긴다. TalkBack: '이 대화 알림 끄기/켜기' · 상태 '알림 켜짐/꺼짐'. */
@Composable
private fun MuteBellButton(bell: MuteBell, glass: Boolean = false) {
    val colors = AingTheme.colors
    if (glass) {
        // 〔판 14 출시 전 R46〕 폰: 동그란 유리 단추(같은 말 · 같은 상태 · 꺼짐 = 기호 label3).
        com.yehsung.aingcheck.ui.components.kit.GlassIconButton(
            if (bell.muted) AppIcon.NotificationsOff else AppIcon.Notifications,
            if (bell.muted) MessageMuteText.unmuteAction else MessageMuteText.muteAction,
            bell.onToggle,
            Modifier.semantics { stateDescription = if (bell.muted) MessageMuteText.mutedState else MessageMuteText.unmutedState }.testTag(MessagesTags.MUTE_BELL),
            enabled = !bell.saving,
            dimmed = bell.muted,
        )
        return
    }
    Box(
        Modifier.size(AingDimens.minimumTarget)
            .clip(CircleShape)
            .clickable(enabled = !bell.saving, role = Role.Button, onClick = bell.onToggle)
            .semantics {
                contentDescription = if (bell.muted) MessageMuteText.unmuteAction else MessageMuteText.muteAction
                stateDescription = if (bell.muted) MessageMuteText.mutedState else MessageMuteText.unmutedState
            }
            .testTag(MessagesTags.MUTE_BELL),
        contentAlignment = Alignment.Center,
    ) {
        AingIcon(
            if (bell.muted) AppIcon.NotificationsOff else AppIcon.Notifications, null, size = 22.dp,
            tint = if (bell.muted) colors.label3 else colors.label,
        )
    }
}

/** 종을 누른 뒤 한 줄(2.5초 뒤 걷힌다 · TalkBack 이 읽는다). 실패는 빨간 글. */
@Composable
private fun MuteNoticeLine(notice: MessageMuteNotice, onShown: () -> Unit) {
    val colors = AingTheme.colors
    LaunchedEffect(notice) {
        kotlinx.coroutines.delay(MUTE_NOTICE_MILLIS)
        onShown()
    }
    Text(
        notice.text,
        style = MaterialTheme.typography.labelMedium,
        color = if (notice.isError) colors.danger else colors.label2,
        textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)
            .semantics { liveRegion = LiveRegionMode.Polite }
            .testTag(MessagesTags.MUTE_NOTICE),
    )
}

/** 〔새 디자인 4단계 · §10 C21〕 폰: 종을 누른 뒤 한 줄 = 공용 토스트(떠 있는 작은 유리). 실패는 빨간 글 → 빨간 기호 · 글은 label. 2.5초 · 꼬리표 그대로. */
@Composable
private fun MuteNoticeToast(notice: MessageMuteNotice, onShown: () -> Unit) {
    LaunchedEffect(notice) {
        kotlinx.coroutines.delay(MUTE_NOTICE_MILLIS)
        onShown()
    }
    com.yehsung.aingcheck.ui.components.kit.Toast(
        notice.text,
        Modifier.padding(horizontal = 24.dp).padding(top = 8.dp).semantics { liveRegion = LiveRegionMode.Polite }.testTag(MessagesTags.MUTE_NOTICE),
        icon = if (notice.isError) AppIcon.ErrorFill else null,
        iconTint = AingTheme.colors.danger,
    )
}

private const val MUTE_NOTICE_MILLIS = 2_500L

/**
 * 이름표의 이름 줄. 집중이 아니면 판 7 전 그림 **그대로**다(한 줄 · 넘치면 잘림) — Windows 플라이아웃도 같은 화면을 쓰는데 게이트가 꺼져 칩이 서지 않으므로,
 * 데스크톱 그림이 바뀌지 않게 한다(검토 F6). 칩이 설 때만 이름이 폭을 양보하며 말줄임표로 끝난다(칩이 밀려나지 않게).
 */
@Composable
internal fun NameplateTitle(title: String, isFocused: Boolean) {
    val colors = AingTheme.colors
    val style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold)
    if (!isFocused) {
        Text(title, style = style, color = colors.label, maxLines = 1)
        return
    }
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = style, color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
        FocusChip(MessagesFocusText.conversationChip)
    }
}

/**
 * 유리 이름표: 이름(+ 집중이면 '집중 중' 칩 — 판 7) + "● 근무 중 · 서울" + 상태메시지(있으면 한 줄). TalkBack 은 이 이름표가 읽는다.
 * 칩은 이름 줄 안에 서고 이름표 높이를 늘리지 않는다 — 폭은 이름이 양보한다(꼬리 줄임).
 */
@Composable
private fun Nameplate(
    header: MessagesConversationHeader,
    presence: MessagesPeerPresence?,
    statusMessage: String?,
    isFocused: Boolean,
    onOpenProfile: (() -> Unit)? = null,
) {
    val colors = AingTheme.colors
    val line = MessagesPresenceRules.headerLine(presence)
    val label = listOfNotNull(
        header.accessibilityLabel, if (isFocused) MessagesFocusText.accessibility else null, line, statusMessage?.let { "상태메시지 $it" },
    ).joinToString(", ")
    Box(Modifier.fillMaxWidth().padding(bottom = 8.dp), contentAlignment = Alignment.Center) {
        Column(
            Modifier
                .testTag(MessagesTags.NAMEPLATE)
                // 누를 수 있을 때만 깎는다(물결이 둥근 칸 안에) — 누를 수 없는 이름표는 지금 픽셀 그대로.
                .then(if (onOpenProfile != null) Modifier.clip(RoundedCornerShape(16.dp)) else Modifier)
                .background(colors.glass, RoundedCornerShape(16.dp))
                .clearAndSetSemantics {
                    contentDescription = label
                    heading()
                    // 〔프로필 12-05〕 이름표를 누르면 프로필(누름은 의미 블록 안에).
                    if (onOpenProfile != null) {
                        role = Role.Button
                        onClick(label = PersonProfileText.openHint) { onOpenProfile(); true }
                    }
                }
                .then(if (onOpenProfile != null) Modifier.clickable(onClick = onOpenProfile) else Modifier)
                .padding(horizontal = 14.dp, vertical = 4.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(1.dp),
        ) {
            NameplateTitle(header.title, isFocused)
            if (line != null) {
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                    val status = presence?.status
                    if (status != null && status != PresenceStatus.off) StatusDot(status, 6.dp)
                    Text(line, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2, maxLines = 1)
                }
            }
            if (statusMessage != null) {
                Text(statusMessage, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = colors.label2,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 260.dp))
            }
        }
    }
}

/**
 * 줄 목록. 맨 아래가 첫 항목(reverseLayout). 바닥 따라가기는 코어 MessagesScrollFollow(맥 v0.3.31 M4) 그대로:
 * 바닥 근처면 새 말을 따라 내려가고, 위로 올려 읽는 중이면 끌어내리지 않고 "새 글 N개 ↓"를 세운다(판 13 — 그룹 대화방과 같은 글). 내가 보낸 말(찌르기 포함)은 언제나 따라간다.
 */
@Composable
private fun ConversationList(
    items: List<MessagesConversationItem>,
    stickerArt: StickerArtState,
    blockNotice: String?,
    blockNoticeIsError: Boolean,
    empty: com.yehsung.aingcheck.core.stores.messages.MessagesEmptyState?,
    onRetry: () -> Unit,
    onReportMessage: (MessageEntry) -> Unit,
    formatting: Boolean = false,
    modifier: Modifier = Modifier,
    /** 〔판 20〕 보내지 못한 줄의 [다시 보내기] · [지우기](자리 말풍선 id). */
    onResend: (String) -> Unit = {},
    onDiscard: (String) -> Unit = {},
    expiryText: String = MessageNoticeText.expiry,
    olderRow: MessagesOlderRowState? = null,
    onOlder: () -> Unit = {},
    photoHooks: MessagesPhotoHooks? = null,
    reactionHooks: MessagesReactionHooks? = null,
    isPhone: Boolean = false,
    unsendHooks: MessagesUnsendHooks? = null,
    replyHooks: MessagesReplyHooks? = null,
    /** 〔판 18 · 맑은 유리〕 목록 위에 겹친 입력 알약 높이 — 맨 아래 줄 · '새 글' 단추가 그 위에 선다(대화는 알약 밑으로 지나간다). */
    bottomInset: androidx.compose.ui.unit.Dp = 0.dp,
) {
    val colors = AingTheme.colors
    val listState = rememberLazyListState()
    // 〔답장〕 원글로 올라가기 — 불러온 목록 안에서만(더 불러오지 않는다 · 계약 §2) · 올라간 줄을 약 1초 밝힌다.
    var highlightedID by remember { mutableStateOf<String?>(null) }
    val jumpScope = rememberCoroutineScope()
    val jumpItems by androidx.compose.runtime.rememberUpdatedState(items)
    val jumpTo: (com.yehsung.aingcheck.core.wire.models.ChatReplyTo) -> Unit = { reply ->
        val index = jumpItems.asReversed().indexOfFirst { it is MessagesConversationItem.bubble && it.line.entry.id == reply.messageID }
        if (reply.canJump && index >= 0) {
            jumpScope.launch {
                listState.animateScrollToItem(index)
                highlightedID = reply.messageID
                kotlinx.coroutines.delay((com.yehsung.aingcheck.core.rules.text.ChatReplyRules.highlightSeconds * 1000).toLong())
                if (highlightedID == reply.messageID) highlightedID = null
            }
        }
    }
    // 〔다음 판 12-05 · 대표 "위로 올려볼려하면 그때 또 과거 대화수 몇개까지만 추가로딩"〕 위 끝에 가까워지면 그 위 한 쪽을 저절로 부른다.
    //   뒤집힌 목록이라 지난 쪽은 목록 끝(화면 위)에 붙는다 — 보이는 줄의 번호 · 자리가 그대로라 읽던 자리가 튀지 않는다(예전 '붙인 뒤 제자리 맞추기'
    //   스크롤은 걷었다: 단추를 눌러 맨 위에 있던 때의 것이고, 저절로 받을 때 돌리면 오히려 자리가 뛴다).
    //   그려진 목록만 지켜본다(MessagesOlderAutoLoad.nearTopKey) — 위 끝 근처에 새로 들어오거나, 쪽이 붙었는데 아직 위 끝 근처면 그때의
    //   autoLoads(쉬는 중 · 더 있음)를 읽고 부른다. 받는 중 · 끝 · 실패 · 함수 없음이면 부르지 않는다.
    val autoLoads by androidx.compose.runtime.rememberUpdatedState(olderRow?.autoLoads == true)
    val rowCount by androidx.compose.runtime.rememberUpdatedState(items.size)
    val loadOlder by androidx.compose.runtime.rememberUpdatedState(onOlder)
    LaunchedEffect(listState) {
        snapshotFlow {
            val info = listState.layoutInfo
            MessagesOlderAutoLoad.nearTopKey(info.totalItemsCount, info.visibleItemsInfo.lastOrNull()?.index)
        }.collect { if (MessagesOlderAutoLoad.shouldLoad(it, autoLoads, rowCount)) loadOlder() }
    }
    // 바닥 따라가기(판 13 — 그룹 대화방과 한 벌 ChatBottomFollow): 올려 읽는 중 새 말이 오면 자리를 지키고 '새 글 N개 ↓'.
    val bottom = rememberChatBottomFollow(listState)
    val scope = rememberCoroutineScope()
    val last = items.lastOrNull()
    val currentItems by androidx.compose.runtime.rememberUpdatedState(items)
    var seenLastID by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(last?.id) {
        if (last == null) return@LaunchedEffect
        // 직전 마지막 줄 뒤에 붙은 줄들 — 그 가운데 내 것이 있으면 따라가고, 남의 말(말풍선 · 찌르기) 수를 단추 개수에 더한다.
        // 직전 줄을 못 찾으면(처음 · 보내는 중 자리가 진짜 줄로 바뀜) 마지막 줄 하나로 본다.
        val now = currentItems
        val from = seenLastID?.let { id -> now.indexOfFirst { it.id == id } } ?: -1
        val fresh = if (from >= 0) now.subList(from + 1, now.size) else listOf(last)
        seenLastID = last.id
        val arrived = fresh.count { !it.isMine && (it is MessagesConversationItem.bubble || it is MessagesConversationItem.poke) }
        if (bottom.arrived(fresh.any { it.isMine }, arrived)) listState.animateScrollToItem(0)
    }

    Box(modifier.fillMaxSize()) {
        // 〔판 13〕 키보드가 올라와 있을 때 목록을 아래로 끌거나 빈 곳을 누르면 내린다(ChatKeyboardDismiss — 그룹 대화방과 같은 손짓).
        LazyColumn(Modifier.fillMaxSize().then(rememberChatKeyboardDismiss()), state = listState, reverseLayout = true, contentPadding = androidx.compose.foundation.layout.PaddingValues(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 8.dp + bottomInset),
            verticalArrangement = Arrangement.spacedBy(3.dp, Alignment.Bottom)) {
            items(items.asReversed(), key = { it.id }) { item ->
                when (item) {
                    is MessagesConversationItem.day -> DaySeparator(item.label)
                    is MessagesConversationItem.poke -> PokeLogRow(item.line)
                    is MessagesConversationItem.bubble -> BubbleRow(
                        item.line, stickerArt,
                        // 신고는 받은 말풍선만이다.
                        onReport = if (item.line.entry.isMine) null else ({ onReportMessage(item.line.entry) }),
                        formatting = formatting,
                        modifier = Modifier.padding(top = if (item.line.opensGap) GROUP_GAP else 0.dp),
                        photoHooks = photoHooks,
                        reactionHooks = reactionHooks,
                        unsendHooks = unsendHooks,
                        replyHooks = replyHooks,
                        onJump = jumpTo,
                        highlighted = highlightedID == item.line.entry.id,
                    )
                    is MessagesConversationItem.pending -> PendingBubbleRow(item.item, stickerArt, formatting,
                        onResend = { onResend(item.item.id) }, onDiscard = { onDiscard(item.item.id) },
                        modifier = Modifier.padding(top = if (item.opensGap) GROUP_GAP else 0.dp), timeText = item.timeText)
                }
            }
            // 〔다음 판 12-05〕 말 아닌 줄(빈 대화 · 차단 안내 · 위 끝 줄 · 보관 안내)에는 키를 주지 않는다 — 키가 있으면 목록이 그 줄을 자리 기준으로
            //   붙잡아, 첫 쪽이 도착할 때 맨 위로 뛰고 그 순간 '위 끝 근처'로 둘째 쪽을 부를 수 있다(그룹 방에서 에뮬레이터로 잡음). 키 없는 줄은 번호로만 남는다.
            if (empty != null) {
                item {
                    EmptyStateView(sf(empty.symbol, AppIcon.Forum), empty.title, empty.hint,
                        if (empty.showsRetry) MobileLoadText.retry else null, if (empty.showsRetry) onRetry else null, Modifier.padding(top = 40.dp))
                }
            }
            if (blockNotice != null) {
                item { InlineNotice(blockNotice, if (blockNoticeIsError) NoticeKind.Error else NoticeKind.Info, Modifier.padding(bottom = 4.dp)) }
            }
            if (olderRow != null) {
                item { MessagesOlderRow(olderRow, onOlder, Modifier.padding(bottom = 4.dp)) }
            }
            item { ExpiryNote(Modifier.padding(top = 8.dp, bottom = 2.dp), centered = true, text = expiryText) }
        }
        if (bottom.showsButton) {
            ChatNewMessagesButton(bottom.count, MessagesTags.NEW_MESSAGE_BUTTON, onTap = {
                bottom.jumped()
                scope.launch { listState.animateScrollToItem(0) }
            }, Modifier.align(Alignment.BottomCenter).padding(bottom = bottomInset), floating = isPhone)
        }
    }
}

/** 날짜 줄("오늘" / "어제" / "9월 8일") — 가운데 작은 글자. */
@Composable
private fun DaySeparator(label: String) {
    Text(label, style = MaterialTheme.typography.labelMedium, color = AingTheme.colors.label2, textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().padding(top = 11.dp, bottom = 5.dp).semantics { heading() })
}

/** 찌르기 줄 — **말풍선이 아니다**(가운데 작은 회색 줄). 답장·읽음 표시·복사·신고 대상이 아니다(길게 눌러도 메뉴가 없다). */
@Composable
private fun PokeLogRow(line: MessagesPokeLogLine) {
    val colors = AingTheme.colors
    Row(
        Modifier.fillMaxWidth().padding(vertical = 4.dp).clearAndSetSemantics { contentDescription = line.text },
        horizontalArrangement = Arrangement.spacedBy(5.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(sf(line.symbol, AppIcon.TouchAppFill), null, size = 12.dp, tint = colors.label2)
        Text(line.text, style = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal), color = colors.label2, textAlign = TextAlign.Center)
    }
}

/** 말풍선 반대쪽 최소 여백(시안 말풍선 최대 폭 약 73%). */
private val OPPOSITE_INSET = 64.dp

/** 묶음 사이에 줄 간격(3) 말고 더 띄우는 칸(시안 `.b-gap` 10 = 3 + 7). */
private val GROUP_GAP = 7.dp

/** 말풍선 글자 반경(시안 `.b-bub` 19). */
private val BUBBLE_RADIUS = 19.dp

/** 이모티콘 그림 한 변(맥 MessagePanelLayout.stickerSide 와 같은 120 — 글자 크기를 따라 키우지 않는다). */
private val STICKER_SIDE = 120.dp

/**
 * 말풍선 한 줄. 받은 것은 왼쪽(bubbleIn), 보낸 것은 오른쪽(accentFill · 흰 글자). 곁 글자("1 13:52")는 말풍선 바깥 아래쪽에 가로로.
 * 길게 누르기(판 7 · 대표 답 #d_M9wR9l9VLNvx "말풍선에서 바로 길게 눌러 고르기"):
 *  · 서식 켠 조립(폰)의 **글 말풍선** — 글을 고른다. 시스템 도구 막대에 [복사](고른 글 · 서식 없이 · 링크는 실제 주소째) · [모두 선택] · [번역](기기가 내놓으면)
 *    + 받은 말풍선이면 [이 메시지 신고하기](ChatBubbleSelection). 판 7 전의 길게 누르기 메뉴는 글 말풍선에 없다.
 *  · **이모티콘 말풍선** · 꺼진 조립(Windows) — 예전 메뉴 그대로: [복사](원문 그대로 — 붙여넣어 다시 보내면 그림이 된다) · 받은 말풍선이면 [이 메시지 신고하기].
 * TalkBack 줄 동작은 그대로다: [복사](원문) · 링크마다 "링크 열기: …" · 받은 말풍선이면 [이 메시지 신고하기].
 *
 * INV-MessagesConversationView-21fa1bf0 이식: 줄 전체 라벨(TalkBack)은 이모티콘이면 날것 토큰이 아니라 이름("아잉이 기쁨")으로 읽는다 —
 *   clearAndSetSemantics 라 그림 쪽 문구가 줄 라벨에 섞이지 않는다. 평범한 본문은 preview 가 한 글자도 바꾸지 않는다.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun BubbleRow(
    line: MessagesBubbleLine,
    stickerArt: StickerArtState,
    onReport: (() -> Unit)?,
    formatting: Boolean = false,
    modifier: Modifier = Modifier,
    photoHooks: MessagesPhotoHooks? = null,
    reactionHooks: MessagesReactionHooks? = null,
    unsendHooks: MessagesUnsendHooks? = null,
    replyHooks: MessagesReplyHooks? = null,
    onJump: (com.yehsung.aingcheck.core.wire.models.ChatReplyTo) -> Unit = {},
    highlighted: Boolean = false,
) {
    val entry = line.entry
    // 〔판 13 · 반응〕 칩(받은 반응 — 꺼져도 그린다) · 달 수 있나(문 · 보낼 수 있는 사이 · 답을 기다리는 중 아님) · 고르개.
    val chips = reactionHooks?.chips(entry.id).orEmpty()
    // 사진 말풍선(판 9): 그림 · (있으면) 설명 글. 그림을 그릴 묶음이 없는 조립(Windows v1)은 예전처럼 글('📷 사진')로 그린다.
    val photo = entry.wire.photo?.takeIf { photoHooks != null }
    val photoCaption = if (photo != null) entry.wire.body.takeIf { com.yehsung.aingcheck.core.rules.text.MessageBody.hasVisibleContent(it) } else null
    val clipboard = LocalClipboardManager.current
    // 〔A06 둘째 판〕 길게 누르기 덮개(폰 — LocalChatPress). 글 고르기 · 작은 메뉴 · [반응 달기] 고르개 대신 말풍선이 떠오르고 위 반응 막대 · 아래 카드.
    //   '지운 글이에요' 자리표는 자리표 꼴로 그리고, 길게 누르면 내 쪽은 아무것도 열지 않고 받은 쪽은 반응 막대 없이 [신고]만.
    val press = LocalChatPress.current
    val placeholder = press != null && ChatUnsendRules.isPlaceholder(entry.wire.body, entry.wire.photo != null)
    val canReact = reactionHooks?.canReact(entry.id) == true && !placeholder
    val canUnsend = unsendHooks?.canUnsend(entry) == true
    // 〔답장〕 받은 답장의 원글(지운 글 자리표엔 없다) · [답장] 문(스토어 한 곳).
    val reply = entry.wire.replyTo?.takeIf { !placeholder }
    val canReply = press != null && !placeholder && replyHooks?.canReply(entry) == true
    val jump: (() -> Unit)? = reply?.let { r -> { onJump(r) } }
    val bounds = remember(entry.id) { ChatPressBounds() }
    val isSticker = photo == null && (StickerArt.drawable(entry.body, stickerArt) != null || StickerArt.isPendingArt(entry.body, stickerArt))
    val openPress: (() -> Unit)? = press?.let { state ->
        val items = buildList {
            // 〔답장〕 메뉴 카드 맨 위 줄.
            if (canReply && replyHooks != null) {
                add(ChatPressItem(ChatReplyText.action, "arrowshape.turn.up.left", AppIcon.ReplyFill, ChatPressTags.REPLY) { replyHooks.start(entry) })
            }
            if (!placeholder && (photo == null || photoCaption != null)) {
                add(ChatPressItem(ConversationText.copy, "doc.on.doc", AppIcon.ContentCopy, ChatPressTags.COPY) { clipboard.setText(AnnotatedString(photoCaption ?: entry.body)) })
            }
            if (onReport != null) {
                add(ChatPressItem(BlockReportText.reportMessageAction, "exclamationmark.bubble", AppIcon.Feedback, ChatPressTags.REPORT, destructive = true) { onReport() })
            }
            if (canUnsend && unsendHooks != null) {
                add(ChatPressItem(ChatUnsendText.action, "trash", AppIcon.Delete, ChatPressTags.DELETE, destructive = true) { unsendHooks.ask(entry) })
            }
        }
        val react: ((String) -> Unit)? = if (canReact && reactionHooks != null) ({ key -> reactionHooks.react(entry.id, key) }) else null
        if (items.isEmpty() && react == null) null else ({
            state.open(
                ChatPressTarget(
                    key = entry.id,
                    bounds = bounds.rect,
                    isMine = entry.isMine,
                    timeLine = unsendHooks?.timeLine(entry) ?: line.clockText,
                    owner = entry.id,
                    reactionMine = reactionHooks?.mineKey(entry.id),
                    onReact = react,
                    items = items,
                    translateText = if (photo == null && !isSticker && !placeholder) (if (formatting) ChatMarkdown.plainPreview(entry.body) else entry.body) else null,
                    liftShape = when {
                        isSticker -> null
                        placeholder -> RoundedCornerShape(UNSEND_PLACEHOLDER_RADIUS)
                        photo != null -> RoundedCornerShape(16.dp)
                        else -> RoundedCornerShape(BUBBLE_RADIUS)
                    },
                    bubble = {
                        when {
                            placeholder -> UnsendPlaceholderBubble()
                            photo != null && photoHooks != null -> Column(
                                horizontalAlignment = if (entry.isMine) Alignment.End else Alignment.Start,
                                verticalArrangement = Arrangement.spacedBy(4.dp),
                            ) {
                                if (reply != null) ChatReplyMediaQuote(reply, entry.isMine, RoundedCornerShape(BUBBLE_RADIUS), null, null)
                                MessagesPhotoBubble(photo, photoHooks, entry.id, onLongPress = null)
                                if (photoCaption != null) BubbleContent(photoCaption, entry.isMine, stickerArt, isPending = false)
                            }
                            else -> BubbleContent(entry.body, entry.isMine, stickerArt, isPending = false, formatting = formatting, reply = reply)
                        }
                    },
                ),
            )
        })
    }
    // 덮개가 있는 조립에서는 길게 누르기가 늘 덮개다(열 것이 없으면 아무 일 없음 — 예전 메뉴 · 글 고르기로 새지 않는다).
    val longPress: (() -> Unit)? = if (press != null) ({ openPress?.invoke() }) else null
    var pickerOpen by remember(entry.id) { mutableStateOf(false) }
    val openPicker: (() -> Unit)? = when {
        !canReact -> null
        press != null -> openPress
        else -> ({ pickerOpen = true })
    }
    val uriHandler = LocalUriHandler.current
    var menu by remember { mutableStateOf(false) }
    // 링크를 여는 한 문(판 7): 여는 자리에서 isOpenable 을 다시 보고(ChatBubbleMarkdown.follow) 기본 브라우저(ACTION_VIEW)로 넘긴다. 열 앱이 없으면 조용히 접는다.
    val open: (String) -> Unit = { address -> ChatBubbleMarkdown.follow(address) { runCatching { uriHandler.openUri(it) } } }
    val links = if (formatting) remember(entry.body) { ChatBubbleMarkdown.linkActions(AingStickerText.preview(entry.body)) } else emptyList()
    // 줄 라벨: 서식이 켜졌으면 기호를 벗겨 읽는다(아이폰 1.0.17 — plainPreview 는 이모티콘 규칙을 먼저 거친다). 링크가 여는 곳은 링크마다 단 동작 이름이 말한다.
    val spoken = when {
        photo != null -> listOfNotNull(MessagePhotoText.photoAccessibility, photoCaption).joinToString(", ")
        formatting -> ChatMarkdown.plainPreview(entry.body)
        else -> AingStickerText.preview(entry.body)
    }
    val description = buildList {
        add((if (entry.isMine) "나" else entry.peerName) + ": " + (reply?.let { ChatReplyText.spoken(it) + ", " } ?: "") + spoken)
        add(line.clockText)
        if (line.showsUnreadOne) add(MessagesConversationRules.unreadOneAccessibilityLabel)
    }.joinToString(", ")
    val actions = buildList {
        if (canReply && replyHooks != null) add(CustomAccessibilityAction(ChatReplyText.action) { replyHooks.start(entry); true })
        if (reply != null && reply.canJump) add(CustomAccessibilityAction(ChatReplyText.jumpAction) { onJump(reply); true })
        add(CustomAccessibilityAction(ConversationText.copy) { clipboard.setText(AnnotatedString(entry.body)); true })
        for (link in links) add(CustomAccessibilityAction(link.title) { open(link.address); true })
        // 〔판 13 · 반응〕 [반응 달기] — 고르개를 연다(글 도구 막대 · 길게 누르기 메뉴와 같은 고르개).
        if (openPicker != null) add(CustomAccessibilityAction(ChatReactionText.addAction) { openPicker(); true })
        if (onReport != null) add(CustomAccessibilityAction(BlockReportText.reportMessageAction) { onReport(); true })
        if (canUnsend && unsendHooks != null) add(CustomAccessibilityAction(ChatUnsendText.action) { unsendHooks.ask(entry); true })
    }
    // 칩은 말풍선 줄(읽어 주기를 한 줄로 묶은 칸) 밖 바로 밑에 둔다 — TalkBack 이 칩마다 따로 읽고 누른다.
    Column(modifier.fillMaxWidth(), horizontalAlignment = if (entry.isMine) Alignment.End else Alignment.Start, verticalArrangement = Arrangement.spacedBy(2.dp)) {
    Row(
        Modifier.fillMaxWidth().chatReplyHighlight(highlighted)
            .clearAndSetSemantics { contentDescription = description; customActions = actions; testTag = MessagesTags.bubble(entry.id) },
        horizontalArrangement = if (entry.isMine) Arrangement.End else Arrangement.Start,
        verticalAlignment = Alignment.Bottom,
    ) {
        if (entry.isMine) {
            Spacer(Modifier.size(OPPOSITE_INSET, 1.dp))
            BubbleMeta(line)
            Spacer(Modifier.size(6.dp, 1.dp))
        }
        Box(Modifier.weight(1f, fill = false).onGloballyPositioned { bounds.rect = it.boundsInWindow() }) {
            if (placeholder) {
                Box(Modifier.combinedClickable(onClick = {}, onLongClick = longPress)) { UnsendPlaceholderBubble() }
            } else if (photo != null && photoHooks != null) {
                Column(horizontalAlignment = if (entry.isMine) Alignment.End else Alignment.Start, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    if (reply != null) ChatReplyMediaQuote(reply, entry.isMine, RoundedCornerShape(BUBBLE_RADIUS), jump, longPress)
                    // 길게 누르면 [신고](받은 사진만 — 내 사진은 메뉴가 없었다 · 판 13 부터 반응을 달 수 있으면 내 사진도 고르개 메뉴).
                    MessagesPhotoBubble(photo, photoHooks, entry.id, onLongPress = if (press != null) openPress else if (onReport != null || canReact) ({ menu = true }) else null)
                    if (photoCaption != null) BubbleContent(photoCaption, entry.isMine, stickerArt, isPending = false)
                }
            } else if (formatting) {
                // 서식 말풍선: 한 번 누르면 그 자리의 링크를 연다(고르는 중이 아닐 때) · 길게 누르면 글 말풍선은 고르기, 이모티콘 말풍선은 메뉴.
                // 판정하는 자리는 BubbleContent 와 같은 StickerArt 두 함수다(그림이면 그림 메뉴, 그림을 못 읽어 글자로 접혔으면 글 말풍선 — 아이폰과 같다).
                val sticker = StickerArt.drawable(entry.body, stickerArt) != null || StickerArt.isPendingArt(entry.body, stickerArt)
                FormattedBubbleTouch(entry.body, onStickerMenu = longPress ?: if (sticker) ({ menu = true }) else null, onOpen = open) { hit ->
                    BubbleContent(entry.body, entry.isMine, stickerArt, isPending = false, formatting = true, hit = hit, onReport = onReport, onReact = openPicker,
                        reply = reply, onJump = jump, onLongPress = longPress)
                }
            } else {
                Box(Modifier.combinedClickable(onClick = {}, onLongClick = longPress ?: { menu = true })) {
                    BubbleContent(entry.body, entry.isMine, stickerArt, isPending = false, reply = reply, onJump = jump, onLongPress = longPress)
                }
            }
            // 〔판 13 · 반응〕 글 도구 막대의 [반응 달기] · TalkBack 동작이 여는 고르개(말풍선 곁 작은 창).
            if (reactionHooks != null) {
                DropdownMenu(expanded = pickerOpen, onDismissRequest = { pickerOpen = false }) {
                    ChatReactionPickerRow(entry.id, reactionHooks.mineKey(entry.id), onPick = { key ->
                        pickerOpen = false
                        reactionHooks.react(entry.id, key)
                    })
                }
            }
            DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                // 〔판 13 · 반응〕 이모티콘 · 사진 · (서식 꺼진) 글 말풍선의 길게 누르기 메뉴 맨 위 여섯 칸 한 줄.
                if (canReact && reactionHooks != null) {
                    ChatReactionPickerRow(entry.id, reactionHooks.mineKey(entry.id), onPick = { key ->
                        menu = false
                        reactionHooks.react(entry.id, key)
                    })
                    if (photo == null || onReport != null) HorizontalDivider(color = AingTheme.colors.separator)
                }
                if (photo == null) DropdownMenuItem(
                    text = { Text(ConversationText.copy) },
                    leadingIcon = { AingIcon(sf("doc.on.doc", AppIcon.ContentCopy), null, size = 20.dp) },
                    onClick = { menu = false; clipboard.setText(AnnotatedString(entry.body)) },
                    modifier = Modifier.testTag(MessagesTags.MENU_COPY),
                )
                if (onReport != null) {
                    DropdownMenuItem(
                        text = { Text(BlockReportText.reportMessageAction, color = AingTheme.colors.danger) },
                        leadingIcon = { AingIcon(sf("exclamationmark.bubble", AppIcon.Feedback), null, size = 20.dp, tint = AingTheme.colors.danger) },
                        onClick = { menu = false; onReport() },
                        modifier = Modifier.testTag(MessagesTags.MENU_REPORT_MESSAGE),
                    )
                }
            }
        }
        if (!entry.isMine) {
            Spacer(Modifier.size(6.dp, 1.dp))
            BubbleMeta(line)
            Spacer(Modifier.size(OPPOSITE_INSET, 1.dp))
        }
    }
    if (reactionHooks != null) {
        // 〔판 13 · 반응〕 말풍선 바로 밑 칩(1:1 은 둘뿐이라 누른 사람 보기 없음 — 내 것은 강조색).
        ChatReactionChips(
            owner = entry.id,
            chips = chips,
            alignEnd = entry.isMine,
            interactive = canReact,
            onTap = { key -> reactionHooks.react(entry.id, key) },
            modifier = Modifier.padding(top = 2.dp),
        )
    }
    }
}

/**
 * 〔판 13 · 반응〕 1:1 대화 화면이 말풍선 줄에 넘기는 반응 재료(폰 조립만 — Windows 는 null). 판정은 [MessagesStore.reactions] 와
 * [MessagesStore.canReactWith] 한 곳이다.
 */
class MessagesReactionHooks(private val store: MessagesStore, private val peerID: String) {
    fun chips(messageID: String): List<com.yehsung.aingcheck.core.rules.text.ChatReactionChip> = store.reactions.chips(messageID)
    fun mineKey(messageID: String): String? = store.reactions.mineKey(messageID)
    fun canReact(messageID: String): Boolean = store.reactions.canReact(peerID, messageID, store.canReactWith(peerID))
    fun react(messageID: String, key: String) {
        store.reactions.react(peerID, messageID, key, store.canReactWith(peerID))
    }
}

/** 〔답장〕 1:1 대화 화면이 말풍선 줄에 넘기는 [답장] 재료 — 판정은 [MessagesStore.canReply] · 띠는 [MessagesStore.startReply] 한 곳. */
class MessagesReplyHooks(private val store: MessagesStore, private val peerID: String) {
    fun canReply(entry: MessageEntry): Boolean = store.canReply(entry)
    fun start(entry: MessageEntry) = store.startReply(peerID, store.quote(entry))
}

/**
 * 〔A06〕 1:1 대화 화면이 말풍선 줄에 넘기는 [지우기] 재료. 판정은 [MessagesStore.canUnsend] 한 곳 · [ask] 는 화면의 확인 창을 연다.
 * [timeLine] 은 덮개 카드 맨 위 '오늘 13:52'(날짜 줄과 같은 말 + 24시간 시각 · 한국 시각 — 말풍선 옆 시각과 같은 자리).
 */
class MessagesUnsendHooks(private val store: MessagesStore, private val onAsk: (MessageEntry) -> Unit) {
    fun canUnsend(entry: MessageEntry): Boolean = store.canUnsend(entry)
    fun ask(entry: MessageEntry) = onAsk(entry)
    fun timeLine(entry: MessageEntry): String =
        ChatPressText.timeLine(entry.createdAt, store.context.clock.now().timeIntervalSince1970, com.yehsung.aingcheck.core.stores.messages.MessagesTime.kst)
}

/** 〔A06〕 '지운 글이에요' 자리표 반경(그룹 대화방 '가린 글' 자리표와 같은 꼴 — 그림 a06-done-*). */
internal val UNSEND_PLACEHOLDER_RADIUS = 18.dp

/** 〔A06〕 '지운 글이에요' 자리표 — 바탕 없이 가는 테두리(separator) · 작은 글(label2). 내 쪽 정렬 · 시각 · 읽음 '1' 은 말풍선 줄이 그대로 둔다. */
@Composable
internal fun UnsendPlaceholderBubble(modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Box(modifier.hairlineBorder(colors.separator, UNSEND_PLACEHOLDER_RADIUS).padding(horizontal = 13.dp, vertical = 7.dp)) {
        Text(ChatUnsendText.placeholder, style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.sp, fontWeight = FontWeight.Normal), color = colors.label2)
    }
}

/** 〔판 13 · 반응〕 실패 · 문 닫힘 한 줄(목록 아래 · 2.5초 뒤 걷힌다 · TalkBack 이 읽는다). */
@Composable
private fun ReactionNoticeLine(text: String, serial: Int, onShown: () -> Unit, modifier: Modifier = Modifier) {
    LaunchedEffect(serial) {
        kotlinx.coroutines.delay(MUTE_NOTICE_MILLIS)
        onShown()
    }
    // 〔새 디자인 4단계 · §10 C21〕 옛 검은 알약(78%) → 공용 토스트(떠 있는 작은 유리 · 15/500 label). 자리(위 가운데 · 좌우 24 · 위 8) · 시간 · 꼬리표 그대로.
    // 반응은 폰 조립만 켠다(Windows 는 reactionHooks 가 null).
    com.yehsung.aingcheck.ui.components.kit.Toast(
        text,
        modifier.padding(horizontal = 24.dp).padding(top = 8.dp)
            .semantics { liveRegion = LiveRegionMode.Polite }
            .testTag(MessagesTags.REACTION_NOTICE),
    )
}

/**
 * 서식 말풍선(판 7)의 손짓 상자 — 말풍선 바깥(여백 포함)이 받는다. 재료는 [content] 에 넘기는 [ChatBubbleTextHit] 하나다.
 *  · 한 번 누름: 그 자리의 링크를 연다([onOpen] — 링크 글자 상자 + 손가락 오차, 링크 밖은 아무 일 없다). 누름이 시작될 때나 끝날 때 고르는 중이면 열지 않는다
 *    (그 누름은 고른 것을 지우는 누름이다 — ChatBubbleSelection ③). [onOpen] 이 null 이면(보내는 중 말풍선) 링크를 열지 않는다(판 7 전과 같다).
 *  · 길게 누름: 이모티콘 말풍선이면 메뉴([onStickerMenu]). 글 말풍선이면 글자 위는 고르기 칸이 스스로 받고, 여백 띠면 가장 가까운 낱말을 고른다(④).
 */
@Composable
internal fun FormattedBubbleTouch(
    touchKey: Any,
    onStickerMenu: (() -> Unit)?,
    onOpen: ((String) -> Unit)?,
    onMention: ((String) -> Unit)? = null,
    content: @Composable (ChatBubbleTextHit) -> Unit,
) {
    val hit = remember { ChatBubbleTextHit() }
    val currentOpen by rememberUpdatedState(onOpen)
    val currentMention by rememberUpdatedState(onMention)
    val currentMenu by rememberUpdatedState(onStickerMenu)
    val slop = with(LocalDensity.current) { ChatBubbleMarkdown.LINK_TOUCH_SLOP.toPx() }
    Box(
        Modifier
            .onPlaced { hit.outer = it }
            .pointerInput(touchKey) {
                detectTapGestures(
                    onPress = { hit.notePress() },
                    onLongPress = { position ->
                        val stickerMenu = currentMenu
                        if (stickerMenu != null) stickerMenu() else hit.selectNearestWord(position)
                    },
                    onTap = { position ->
                        val opener = currentOpen
                        val link = if (opener != null) hit.linkToOpen(position, slop) else null
                        if (link != null) {
                            opener?.invoke(link)
                        } else {
                            // 〔판 13 · 멘션〕 링크가 아닌 자리의 '@이름' — 그 사람 프로필(링크 문과 따로).
                            val mention = currentMention
                            if (mention != null) hit.mentionToOpen(position, slop)?.let { mention(it) }
                        }
                    },
                )
            },
    ) {
        content(hit)
    }
}

/** 곁 글자: "1"(상대가 아직 안 읽음) · "13:52"(같은 분 묶음의 마지막에만). */
@Composable
private fun BubbleMeta(line: MessagesBubbleLine) {
    val colors = AingTheme.colors
    if (!line.showsUnreadOne && !line.showsTime) return
    Row(Modifier.padding(bottom = 2.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.Bottom) {
        if (line.showsUnreadOne) {
            Text(MessagesConversationRules.unreadOneText, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold), color = colors.accent)
        }
        if (line.showsTime) {
            BubbleTime(line.clockText)
        }
    }
}

/** 말풍선 곁 시각 — 보낸 말과 보내는 중인 말이 같은 글자 · 같은 자리다. */
@Composable
private fun BubbleTime(text: String, modifier: Modifier = Modifier) {
    Text(text, modifier, style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal), color = AingTheme.colors.label2)
}

/**
 * 말풍선 속(글자 또는 이모티콘 그림).
 * INV-MessagesConversationView-f38e2916 이식: 판정하는 자리는 StickerArt.drawable 하나다(코어 AingStickerArtNames.drawable) — 자리 말풍선도
 *   같은 함수를 부른다. 한쪽이 parse 만 보면 그림이 깨진 배포본에서 두 자리가 갈리고, 보낸 순간엔 글자였다가 이력이 오면 그림이 된다.
 * INV-MessagesConversationView-f7222ee5 이식: 그림을 못 읽은 이모티콘은 날것 토큰이 아니라 "아잉이 기쁨"으로 접은 글자 말풍선이다
 *   (AingStickerText.preview — 평범한 본문은 손대지 않는다). 그림을 아직 읽는 중이면 같은 크기의 빈 자리를 잡아 둔다(높이가 튀지 않게).
 * INV-MessagesConversationView-dc9db4cd 이식: 이모티콘 그림 자체에는 라벨을 달지 않는다(contentDescription = null) — 읽는 것은 바깥 줄 라벨이다.
 */
@Composable
private fun BubbleContent(
    body: String,
    isMine: Boolean,
    stickerArt: StickerArtState,
    isPending: Boolean,
    formatting: Boolean = false,
    hit: ChatBubbleTextHit? = null,
    onReport: (() -> Unit)? = null,
    onReact: (() -> Unit)? = null,
    reply: com.yehsung.aingcheck.core.wire.models.ChatReplyTo? = null,
    onJump: (() -> Unit)? = null,
    onLongPress: (() -> Unit)? = null,
) {
    val colors = AingTheme.colors
    val drawn = StickerArt.drawable(body, stickerArt)
    // 〔답장〕 이모티콘 그림은 말풍선이 없으니 원글 판을 그림 위 4 에 말풍선 쪽 끝으로.
    @Composable
    fun withMediaQuote(content: @Composable () -> Unit) {
        if (reply == null) return content()
        Column(horizontalAlignment = if (isMine) Alignment.End else Alignment.Start, verticalArrangement = Arrangement.spacedBy(ChatReplyStyle.MEDIA_GAP)) {
            ChatReplyMediaQuote(reply, isMine, RoundedCornerShape(BUBBLE_RADIUS), onJump, onLongPress, Modifier.alpha(if (isPending) 0.6f else 1f))
            content()
        }
    }
    val selectionMenu = if (formatting) {
        Modifier.chatBubbleSelectionMenu(
            onReport?.let { report -> { hit?.selection?.clear(); report() } },
            onReact = onReact?.let { react -> { hit?.selection?.clear(); react() } },
        )
    } else Modifier
    @Composable
    fun bodyText() {
        if (formatting) {
            ChatFormattedText(body, isMine, rememberChatBubbleStyle(), hit)
        } else {
            Text(
                AingStickerText.preview(body),
                style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Normal, lineBreak = BubbleLineBreak),
                color = if (isMine) colors.onAccentFill else colors.label,
            )
        }
    }
    when {
        drawn != null -> withMediaQuote { Image(drawn.second, contentDescription = null, modifier = Modifier.size(STICKER_SIDE).alpha(if (isPending) 0.6f else 1f)) }
        StickerArt.isPendingArt(body, stickerArt) -> withMediaQuote { Spacer(Modifier.size(STICKER_SIDE)) }
        // 〔답장 · 안 B〕 말풍선 안 위쪽에 라벨 · 원글 한 줄 → 가는 선 → 답장 글(색 · 모서리 · 안쪽은 보통 글 말풍선 그대로).
        reply != null -> ChatReplyBubble(
            reply, isMine,
            background = (if (isMine) colors.accentFill else colors.bubbleIn).copy(alpha = if (isPending) 0.6f else 1f),
            shape = RoundedCornerShape(BUBBLE_RADIUS),
            onJump = onJump,
            onLongPress = onLongPress,
            modifier = selectionMenu,
        ) { bodyText() }
        else -> Box(
            Modifier
                .background((if (isMine) colors.accentFill else colors.bubbleIn).copy(alpha = if (isPending) 0.6f else 1f), RoundedCornerShape(BUBBLE_RADIUS))
                // 판 7 고르기 메뉴의 거름 · [신고](받은 말풍선만) — 고르기 칸의 조상에 단다. 꺼진 조립(Windows)은 예전 그대로(아무것도 안 단다).
                // [신고]는 고른 구간을 먼저 지우고 신고를 연다(아이폰 reportFromMenu — 시트 뒤에 강조가 남지 않게 · 검토 F2).
                // 〔판 13 · 반응〕 [반응 달기]도 고른 구간을 먼저 지우고 고르개를 연다.
                .then(
                    if (formatting) {
                        Modifier.chatBubbleSelectionMenu(
                            onReport?.let { report -> { hit?.selection?.clear(); report() } },
                            onReact = onReact?.let { react -> { hit?.selection?.clear(); react() } },
                        )
                    } else Modifier,
                )
                .padding(start = 13.dp, end = 13.dp, top = 8.dp, bottom = 9.dp),
        ) {
            if (formatting) {
                // 판 7: 제목 · 굵게 · 링크(+ 호스트 꼬리표). 본문 스타일 · 어절 줄바꿈은 아래 예전 갈래와 같다. 그리는 한 벌은 그룹 대화방과 같은 ChatFormattedText(판 13).
                ChatFormattedText(body, isMine, rememberChatBubbleStyle(), hit)
            } else {
                Text(
                    AingStickerText.preview(body),
                    // 한글 어절 단위 줄바꿈(기본값은 음절 중간에서 끊겨 "두/었어요"가 된다 — iOS MessagesBubbleTextLayout 의 실측).
                    style = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Normal, lineBreak = BubbleLineBreak),
                    color = if (isMine) colors.onAccentFill else colors.label,
                )
            }
        }
    }
}

/**
 * 글 말풍선 본문 = 고르기 칸(판 7 · ChatBubbleSelection ② · ⑤). 고르기 상태는 말풍선 하나에 하나다 — 줄은 메시지 id 열쇠라 화면이 다시 그려지거나
 * 새 메시지가 와도 같은 상태가 남아 고르던 구간이 날아가지 않는다. 다른 말풍선을 길게 누르면 초점이 옮겨 가 앞 말풍선의 고르기는 풀린다.
 * 붙여넣기판은 이 칸 안에서만 갈아 끼운다 — TalkBack [복사] · 이모티콘 메뉴 [복사]는 원래 붙여넣기판(원문)이다.
 * 글자 · 글꼴 · 줄바꿈은 판 7 전 Text 그대로다(SelectionContainer 는 배치를 바꾸지 않는다 — 기존 말풍선 스냅숏이 그대로 초록).
 */
@Composable
internal fun SelectableBubbleText(
    annotated: AnnotatedString,
    pieces: List<ChatMarkdownPiece>,
    style: TextStyle,
    color: Color,
    isMine: Boolean,
    hit: ChatBubbleTextHit?,
) {
    // 〔A06 둘째 판〕 길게 누르기 덮개가 있는 조립(폰)은 글을 고르지 않는다 — 같은 글자 · 글꼴 · 줄바꿈의 보통 글(링크 · 멘션 누르기는 바깥 손짓 상자가 그대로 본다).
    if (LocalChatPress.current != null) {
        Text(
            annotated,
            style = style,
            color = color,
            onTextLayout = { hit?.layout = it },
            modifier = Modifier.onPlaced { hit?.inner = it },
        )
        return
    }
    val selection = rememberSelectionState()
    val memory = remember { ChatSelectionMemory() }
    SideEffect { hit?.selection = selection }
    LaunchedEffect(selection) { snapshotFlow { selection.selectedTexts }.collect(memory::note) }
    @Suppress("DEPRECATION") val writer = LocalClipboardManager.current
    val real = LocalClipboard.current
    val currentPieces by rememberUpdatedState(pieces)
    val clipboard = remember(real, writer, selection, memory) {
        chatSelectClipboard(real, writer) { ChatBubbleSelection.copyText(memory.current(selection), currentPieces) }
    }
    CompositionLocalProvider(
        LocalClipboard provides clipboard,
        LocalTextSelectionColors provides ChatBubbleSelection.selectionColors(isMine, AingTheme.colors),
    ) {
        SelectionContainer(state = selection) {
            Text(
                annotated,
                style = style,
                color = color,
                onTextLayout = { hit?.layout = it },
                modifier = Modifier.onPlaced { hit?.inner = it },
            )
        }
    }
}

/**
 * 보내는 중(또는 서버가 받았지만 이력이 아직 안 들고 온) 내 말풍선. 판정은 말풍선 행과 **같은 한 함수**다.
 * 〔판 20〕 보내지 못했으면 옅지 않은 말풍선 앞에 느낌표 · [다시 보내기] · 길게 눌러 [복사] · [지우기](덮개가 있는 폰만). 보내는 중은 예전처럼 고르기 칸이다.
 */
@Composable
private fun PendingBubbleRow(
    item: MessagesPendingOutgoing,
    stickerArt: StickerArtState,
    formatting: Boolean = false,
    onResend: () -> Unit = {},
    onDiscard: () -> Unit = {},
    modifier: Modifier = Modifier,
    timeText: String? = null,
) {
    val failed = item.state == MessagesPendingOutgoing.State.failed
    val sending = item.state == MessagesPendingOutgoing.State.sending || item.state == MessagesPendingOutgoing.State.queued
    // 줄 라벨은 서식 기호를 벗겨 읽는다(판 7 · 위 말풍선 줄 라벨과 같은 함수 — 꺼져 있으면 예전 글자).
    val spoken = if (formatting) ChatMarkdown.plainPreview(item.body) else AingStickerText.preview(item.body)
    val state = if (failed) ChatSendFailedText.failed else if (sending) ConversationText.sending else ConversationText.sent
    val label = "나: " + (item.replyTo?.let { ChatReplyText.spoken(it) + ", " } ?: "") + "$spoken, $state"
    val clipboard = LocalClipboardManager.current
    val copy = { clipboard.setText(AnnotatedString(item.body)) }
    val press = LocalChatPress.current
    val bounds = remember(item.id) { ChatPressBounds() }
    val isSticker = StickerArt.drawable(item.body, stickerArt) != null || StickerArt.isPendingArt(item.body, stickerArt)
    val openPress: (() -> Unit)? = if (!failed || press == null) null else ({
        press.open(
            ChatPressTarget(
                key = item.id, bounds = bounds.rect, isMine = true, timeLine = ChatSendFailedText.failed, owner = item.id, reactionMine = null, onReact = null,
                items = listOf(
                    ChatPressItem(ConversationText.copy, "doc.on.doc", AppIcon.ContentCopy, ChatPressTags.COPY) { copy() },
                    ChatPressItem(ChatUnsendText.action, "trash", AppIcon.Delete, ChatPressTags.DELETE, destructive = true) { onDiscard() },
                ),
                translateText = null,
                liftShape = if (isSticker) null else RoundedCornerShape(BUBBLE_RADIUS),
                bubble = { BubbleContent(item.body, isMine = true, stickerArt = stickerArt, isPending = false, formatting = formatting, reply = item.replyTo) },
            ),
        )
    })
    Row(
        modifier.fillMaxWidth().then(
            // 보내지 못한 줄은 [다시 보내기]를 따로 누를 수 있어야 한다 — 줄째 묶지 않고 말풍선만 한 덩어리로 읽는다.
            if (failed) Modifier.testTag(MessagesTags.pending(item.id))
            else Modifier.clearAndSetSemantics { contentDescription = label; testTag = MessagesTags.pending(item.id) },
        ),
        horizontalArrangement = Arrangement.spacedBy(if (failed) 4.dp else 6.dp, Alignment.End),
        verticalAlignment = Alignment.Bottom,
    ) {
        if (failed) ChatResendButton(MessagesTags.resend(item.id), onResend) else Spacer(Modifier.size(OPPOSITE_INSET, 1.dp))
        if (sending) CircularProgressIndicator(Modifier.size(12.dp), color = AingTheme.colors.label2, strokeWidth = 1.5.dp)
        if (timeText != null) BubbleTime(timeText, Modifier.padding(bottom = 2.dp))
        Box(
            Modifier.weight(1f, fill = false).onGloballyPositioned { bounds.rect = it.boundsInWindow() }.then(
                if (!failed) Modifier else Modifier.clearAndSetSemantics {
                    contentDescription = label
                    customActions = listOf(
                        CustomAccessibilityAction(ConversationText.copy) { copy(); true },
                        CustomAccessibilityAction(ChatUnsendText.action) { onDiscard(); true },
                    )
                    testTag = MessagesTags.failedBubble(item.id)
                },
            ),
        ) {
            if (formatting) {
                FormattedBubbleTouch(item.id + failed, onStickerMenu = openPress, onOpen = null) { hit ->
                    BubbleContent(item.body, isMine = true, stickerArt = stickerArt, isPending = !failed, formatting = true, hit = hit, reply = item.replyTo,
                        onLongPress = openPress)
                }
            } else {
                BubbleContent(item.body, isMine = true, stickerArt = stickerArt, isPending = !failed, reply = item.replyTo)
            }
        }
    }
}

/** 시험·미리보기: 입력칸 상태 하나(바깥이 쥔다). */
@Composable
fun rememberComposerState(initial: String = ""): TextFieldState = rememberTextFieldState(initial)

/**
 * 대화 맨 위 줄(판 9 · 아이폰 1.0.19 MessagesOlderRow). 〔다음 판 12-05〕 **단추가 아니다** — 더 있으면 빈 자리만(위 끝 근처에서 저절로 불러
 * 곧 '불러오는 중'으로 바뀐다), 받는 중은 돌고 글 · 실패만 눌러 다시 · 끝이면 회색 글만.
 */
@Composable
fun MessagesOlderRow(state: MessagesOlderRowState, onTap: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    if (state == MessagesOlderRowState.button) {
        Box(modifier.fillMaxWidth().heightIn(min = 32.dp).testTag(MessagesTags.OLDER_ROW))
        return
    }
    Box(modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Row(
            Modifier.heightIn(min = 32.dp)
                .background(if (state.isTappable) colors.accentTint else androidx.compose.ui.graphics.Color.Transparent, CircleShape)
                .clickable(enabled = state.isTappable, role = Role.Button, onClick = onTap)
                .semantics { if (state.isTappable) stateDescription = MessageNoticeText.olderTooltip }
                .padding(horizontal = 14.dp)
                .testTag(MessagesTags.OLDER_ROW),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (state == MessagesOlderRowState.loading) {
                androidx.compose.material3.CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
            }
            Text(
                state.title,
                style = MaterialTheme.typography.bodySmall.copy(fontWeight = if (state.isTappable) FontWeight.SemiBold else FontWeight.Normal),
                color = when {
                    state == MessagesOlderRowState.failed -> colors.pending
                    state.isTappable -> colors.accent
                    else -> colors.label3Text
                },
            )
        }
    }
}
