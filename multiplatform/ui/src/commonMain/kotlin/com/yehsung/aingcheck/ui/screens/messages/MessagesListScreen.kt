// 원본: Sources/CheckMobileKit/Messages/MessagesTab.swift @ 3bd04bd (MessagesListView · MessagesThreadRow · MessagesCountBadge · MessagesWorkingStrip · MessagesExpiryNote · MessagesListText)
//
// 메시지 탭 목록(시안 B 03): 큰 제목 + 부제("안 읽은 메시지 3") · 오른쪽 위 📢(확성기) · 새 대화 · 한 그룹 안의 대화 줄 · 보관 안내 ·
// "지금 근무 중 · 바로 말 걸기" 가로 줄.
//
// 줄 세우기·정렬은 스토어 규칙 하나(MessagesStore.threadItems → MessagesThreadListRules.rows — 네 무리 정렬: 근무중+안읽음 → 근무안함+안읽음 →
// 근무중+다읽음 → 근무안함+다읽음, 같은 무리 안은 최근순)다. **찌르기만 있는 사람도 줄이 선다.** 이 화면은 값을 그대로 그린다(배지·시각·안 읽음을
// 다시 세지 않는다 — iOS 1.0.14 와 같다).
//
// 집중(판 7 · 대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부" — iOS 1.0.17 1776440d 의 Android 짝): 상대가 집중이면 대화 목록 줄 이름 뒤 '집중' 칩 ·
// 얼굴 띠는 칩 없이 TalkBack 만 · 내가 집중이면 목록 위 한 줄(입력줄 사유와 같은 문장 — [집중 끄기] 단추는 없다, #d_ldP912RctnTt "안내만").
// 출처는 MessagesStore.focusedPeerIDs · myFocusMode 하나다. 게이트가 꺼진 조립(Windows 플라이아웃)은 둘 다 비어 판 7 전 그림 그대로다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.yehsung.aingcheck.ui.components.AingPullRefresh
import com.yehsung.aingcheck.ui.screens.groups.GroupListHeader
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusRules
import com.yehsung.aingcheck.core.stores.messages.MessagesListRules
import com.yehsung.aingcheck.core.stores.messages.MessagesPeerPresence
import com.yehsung.aingcheck.core.stores.messages.MessagesPresenceRules
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.MessagesThreadItem
import com.yehsung.aingcheck.core.stores.messages.MessagesThreadListRules
import com.yehsung.aingcheck.core.stores.messages.MessagesWorkingPerson
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.stores.messages.listExpiryNotice
import com.yehsung.aingcheck.core.stores.messages.megaphoneEntryBlock
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingCard
import com.yehsung.aingcheck.ui.screens.session.kit.EmptyStateView
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.LoadingRow
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.PersonName
import com.yehsung.aingcheck.ui.screens.session.kit.personFocusChip
import com.yehsung.aingcheck.ui.screens.session.kit.READABLE_WIDTH
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch
import androidx.compose.runtime.rememberCoroutineScope
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.components.kit.CountBadge as KitCountBadge
import com.yehsung.aingcheck.ui.components.kit.GlassIconButton
import com.yehsung.aingcheck.ui.components.kit.ScreenHeader
import com.yehsung.aingcheck.ui.components.kit.SectionHeader as KitSectionHeader
import com.yehsung.aingcheck.ui.screens.now.NowWorkingFacesLayout
import com.yehsung.aingcheck.ui.theme.AingType
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.width
import androidx.compose.ui.platform.LocalDensity

/** 메시지 탭 글자(Swift `MessagesListText`). */
object MessagesListText {
    const val title = "메시지"
    const val newConversation = "새 대화"
    const val megaphone = "확성기"
    const val workingTitle = "지금 근무 중"
    const val workingTrailing = "바로 말 걸기"
    const val nobodyWorking = "지금 근무 중인 사람이 없어요"
    /** 안 읽은 대화(메시지 · 찌르기)를 한 번에 읽음으로(판 8 — 폰 1.0.18 · 맥 0.3.81 과 같은 글자). */
    const val markAllRead = "모두 읽음"
    const val historyFailedNotice = "새 메시지를 불러오지 못했어요. 당겨서 다시 시도해 주세요"
    const val loadFailedTitle = "메시지를 불러오지 못했어요"
    const val emptyTitle = "아직 주고받은 메시지가 없어요"
    val emptyMessage: String get() = emptyMessage(MessageNoticeText.expiry)
    /** 〔다음 판 12-05〕 보관 안내를 받아 빈 목록 문장을 만든다(30일 목록을 받은 뒤에는 "30일이 지난…"). */
    fun emptyMessage(expiry: String): String = "$expiry. 새 대화로 먼저 말을 걸어 보세요"
}

/**
 * 대화 목록 화면. [onOpen] 은 그 사람과의 대화를 연다(경로 push — 조립의 Dest.Conversation). [onNewConversation] · [onMegaphone] 은 시트를 연다.
 * 화면이 서 있는 동안 스토어는 "목록이 보인다"로 안다(listDidAppear · listDidDisappear).
 */
@Composable
fun MessagesListScreen(
    store: MessagesStore,
    onOpen: (String) -> Unit,
    onNewConversation: () -> Unit,
    onMegaphone: () -> Unit,
    modifier: Modifier = Modifier,
    /** 〔판 10 · WP-12〕 목록 맨 위(제목 바로 밑) 절 — 조립이 '그룹 대화방' 절(TeamChatListSection)을 넣는다. 없으면 판 9 그림 그대로. */
    topSection: (@Composable () -> Unit)? = null,
    /**
     * 〔다음 판 · 아이폰 HANDOFF-group-chat-placement-1201〕 대화방 스토어 — 대화방 묶음이 서면(방 하나 이상) [모두 읽음]이 묶음 **위**로 올라가 1:1 과
     * 대화방을 함께 읽음으로 두고, 1:1 묶음에 '1:1 대화' 머리가 붙는다 · 부제의 안 읽은 수에 대화방 몫(알림 끈 방 포함)을 더한다. 없으면 판 10 그대로.
     */
    groupChat: TeamChatStore? = null,
    /** 〔판 13 · B04〕 당겨서 새로고침(폰 조립이 넘긴다 — 아이폰 MessagesTab `.refreshable`). null 이면 당기기 없음(Windows 플라이아웃 · 스냅숏). */
    onPullRefresh: (suspend () -> Unit)? = null,
    /**
     * 〔새 디자인 3단계 · 아이폰 299fbb45〕 폰 그림 — 탭 머리 C11 · 묶음 머리 C10 · 두 줄 줄 56(얼굴 40) · 숫자 배지 C07 · 근무 중 얼굴 줄(지금 탭과 같은 값).
     * 거짓이면 옛 그림 그대로(Windows 플라이아웃은 v1 동결). 판정 · 정렬 · 서버 호출은 두 길이 같다.
     */
    isPhone: Boolean = false,
) {
    val colors = AingTheme.colors
    DisposableEffect(store) {
        store.listDidAppear()
        onDispose { store.listDidDisappear() }
    }
    val now = rememberNow(store.context.clock, everySeconds = 30)
    val presence = store.presenceBoard(now)
    val rows = store.threadItems(now)
    // 집중 중인 상대는 **한 번** 받아 줄마다 묻는다 — 출처는 [보내기] 잠금과 같은 MessagesStore.focusedPeerIDs 하나다(차단 거르기도 거기서).
    val focused = store.focusedPeerIDs
    val scope = rememberCoroutineScope()
    val groupRooms = groupChat?.rooms.orEmpty()
    val groupSectionShows = topSection != null && groupRooms.isNotEmpty()
    val roomsUnread = groupRooms.sumOf { maxOf(0L, it.unread) }
    val markAll = {
        store.markAllConversationsRead()
        groupChat?.markAllRoomsRead()
        Unit
    }

    Box(modifier.fillMaxSize().background(colors.background).testTag(MessagesTags.LIST_SCREEN), contentAlignment = Alignment.TopCenter) {
        // 〔판 13 · B04〕 당기기 틀(없으면 판 12 그대로) — 목록이 짧아도 빈 아래에서 당겨지게 목록 칸이 높이를 다 쓴다.
        AingPullRefresh(onPullRefresh, Modifier.fillMaxSize()) { LazyColumn(Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth().then(if (onPullRefresh != null) Modifier.fillMaxHeight() else Modifier)) {
            item("title") {
                val subtitle = MessagesListRules.subtitle(store.badgeCount + roomsUnread.coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
                val megaphoneOff = rememberMegaphoneEntryBlock(store)
                if (isPhone) PhoneListHeader(subtitle, onMegaphone, onNewConversation, megaphoneOff)
                else ListTitleBar(subtitle = subtitle, onMegaphone = onMegaphone, onNewConversation = onNewConversation, megaphoneOff = megaphoneOff)
            }
            // 〔다음 판〕 대화방 묶음이 서면 [모두 읽음]은 묶음 위 — 1:1 과 대화방을 함께 읽음으로(아이폰 1.0.20 B안 ④ · 명세 11-1).
            if (groupSectionShows && (store.sortUnreadPeerIDs.isNotEmpty() || roomsUnread > 0)) {
                item("mark-all-read-top") { MarkAllReadRow(markAll) }
            }
            topSection?.let { section -> item("team-chat") { section() } } // 〔WP-12〕 그룹 대화방 절(B안 — 메시지 탭 맨 위)
            if (groupSectionShows) {
                item("direct-header") {
                    // 〔새 디자인 3단계 · C10〕 '그룹 대화방 n개' 와 한 꼴(글 시작 = 화면 20 · 위 24 아래 8). 묶음은 폰 조립만 세운다.
                    GroupListHeader(TeamChatText.directSectionTitle, modifier = Modifier.padding(horizontal = AingDimens.sideMargin).testTag(MessagesTags.DIRECT_HEADER))
                }
            }
            // 내가 집중 중이면 목록 위 한 줄 — 입력줄 사유 · 서버 거절과 같은 문장("맥에서 집중을 끄면 보낼 수 있어요"). 맥에서 끈 값을 받으면
            // 스스로 사라진다(목록이 설 때 · 앞으로 올 때 · 켜짐일 때 60초 틱이 내 집중을 다시 묻는다 — MessagesStore.myFocusMode).
            // 〔판 10 · WP-17〕 이 폰에서 끌 수 있으면(set_focus_mode 가 있는 서버) 입력줄과 같은 '집중을 끄면 보낼 수 있어요 [끄기]' 줄이다.
            MessagesFocusRules.listNotice(store.myFocusMode)?.let { notice ->
                item("focus-notice") {
                    val place = Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp).testTag(MessagesTags.LIST_FOCUS_NOTICE)
                    if (store.canToggleFocusMode) Box(place) { MessagesFocusOffRow(store) } else InlineNotice(notice, NoticeKind.Info, place)
                }
            }
            store.blockNotice?.let { notice ->
                item("block-notice") {
                    InlineNotice(notice, if (store.blockNoticeIsError) NoticeKind.Error else NoticeKind.Info,
                        Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp).testTag(MessagesTags.BLOCK_NOTICE))
                }
            }
            if (store.historyFailed && rows.isNotEmpty()) {
                item("history-failed") {
                    InlineNotice(MessagesListText.historyFailedNotice, NoticeKind.Error, Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp))
                }
            }
            if (rows.isEmpty()) {
                item("empty") {
                    Box(Modifier.padding(horizontal = AingDimens.sideMargin, vertical = 4.dp)) {
                        AingCard {
                            when {
                                store.historyFailed -> EmptyStateView(
                                    sf("exclamationmark.triangle", AppIcon.Warning), MessagesListText.loadFailedTitle, MobileLoadText.checkConnection,
                                    MobileLoadText.retry, { scope.launch { store.refreshNow() } },
                                )
                                !store.historyLoaded -> LoadingRow()
                                else -> EmptyStateView(
                                    sf("bubble.left.and.bubble.right", AppIcon.Forum), MessagesListText.emptyTitle, MessagesListText.emptyMessage(store.listExpiryNotice),
                                    MessagesListText.newConversation, onNewConversation,
                                )
                            }
                        }
                    }
                }
            } else {
                // 판 8 [모두 읽음](폰 1.0.18 · 맥 0.3.81 — 대표 결정 11-10) — 안 읽은 대화(메시지 ∪ 찌르기)가 있을 때만. 목록 머리 오른쪽 작은 단추.
                // 〔다음 판〕 대화방 묶음이 서면 위(묶음 위)로 올라갔다 — 여기엔 두지 않는다.
                if (!groupSectionShows && store.sortUnreadPeerIDs.isNotEmpty()) {
                    item("mark-all-read") { MarkAllReadRow(markAll) }
                }
                itemsIndexed(rows, key = { _, row -> "row-${row.id}" }) { index, row ->
                    ThreadRowCard(row, presence.peers[row.peerUserID], row.peerUserID in focused, index, rows.size, isPhone) { onOpen(row.peerUserID) }
                }
                item("expiry") {
                    // 〔다음 판 12-05〕 30일 목록을 받은 뒤에는 "30일이 지난 메시지는 사라져요"(목록이 정말 30일을 보인다). 모르면 예전 24시간 문장.
                    ExpiryNote(Modifier.padding(horizontal = AingDimens.titleMargin).padding(top = 8.dp, bottom = 4.dp), text = store.listExpiryNotice)
                }
            }
            if (presence.isKnown && isPhone) {
                // 〔새 디자인 3단계〕 머리 C10('지금 근무 중' · 오른쪽 '바로 말 걸기') + 지금 탭 얼굴 줄과 같은 값의 면 카드.
                item("working-header") {
                    KitSectionHeader(
                        MessagesListText.workingTitle, Modifier.padding(horizontal = AingDimens.sideMargin), trailingText = MessagesListText.workingTrailing,
                    )
                }
                item("working-strip") {
                    Box(Modifier.padding(horizontal = AingDimens.sideMargin).padding(bottom = AingDimens.space6)) {
                        PhoneWorkingStrip(presence.working, focused, onOpen, onNewConversation)
                    }
                }
            } else if (presence.isKnown) {
                item("working-header") {
                    Row(
                        Modifier.fillMaxWidth().padding(start = AingDimens.titleMargin, end = AingDimens.titleMargin, top = 16.dp, bottom = 8.dp),
                        verticalAlignment = Alignment.Bottom,
                    ) {
                        Text(MessagesListText.workingTitle, style = MaterialTheme.typography.titleLarge, color = colors.label,
                            modifier = Modifier.weight(1f).semantics { heading() })
                        Text(MessagesListText.workingTrailing, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
                    }
                }
                item("working-strip") {
                    Box(Modifier.padding(horizontal = AingDimens.sideMargin).padding(bottom = AingDimens.space6)) {
                        WorkingStrip(presence.working, focused, onOpen, onNewConversation)
                    }
                }
            }
        } }
    }
}

/**
 * 〔판 10 · WP-14〕 📢 를 끈 까닭(정지 · group 모드의 개인 — null 이면 켬). 서버 문 · 내 그룹은 StateFlow 라 여기서 구독한다.
 * 꺼도 누를 수는 있다 — 시트가 같은 한 줄('그룹에 들어가면 보낼 수 있어요')을 보이고 [보내기]를 끈다(지난 확성기는 볼 수 있다).
 */
@Composable
private fun rememberMegaphoneEntryBlock(store: MessagesStore): String? {
    store.context.serverGate.stateFlow.collectAsState().value
    store.context.sessionStore.profileFlow.collectAsState().value
    return store.megaphoneEntryBlock
}

/** 큰 제목 줄: "메시지" + 오른쪽 위 📢 · 새 대화 + 부제(안 읽은 메시지 N). [megaphoneOff] 면 📢 를 흐리게(까닭은 화면 읽기 글에도). */
@Composable
private fun ListTitleBar(subtitle: String?, onMegaphone: () -> Unit, onNewConversation: () -> Unit, megaphoneOff: String? = null) {
    val colors = AingTheme.colors
    Column(Modifier.fillMaxWidth().padding(start = AingDimens.titleMargin, end = 8.dp, top = 8.dp, bottom = 8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(MessagesListText.title, style = MaterialTheme.typography.headlineLarge, color = colors.label,
                modifier = Modifier.weight(1f).semantics { heading() })
            ToolbarCircle(
                sf("megaphone", AppIcon.Campaign),
                megaphoneOff?.let { "${MessagesListText.megaphone}, $it" } ?: MessagesListText.megaphone,
                MessagesTags.MEGAPHONE_BUTTON, onMegaphone, dimmed = megaphoneOff != null,
            )
            ToolbarCircle(sf("square.and.pencil", AppIcon.EditSquare), MessagesListText.newConversation, MessagesTags.NEW_CONVERSATION_BUTTON, onNewConversation)
        }
        if (subtitle != null) {
            Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = colors.label2, modifier = Modifier.testTag(MessagesTags.LIST_SUBTITLE))
        }
    }
}

/**
 * 〔새 디자인 3단계 · C11 — 아이폰 MessagesListHeader〕 탭 머리 '메시지' type32 + 오른쪽 유리 원 둘(확성기 · 새 대화 — C05 44 · 사이 12) ·
 * 그 아래 '안 읽은 메시지 N' 한 줄(type13 label2 · 글 시작 20). [megaphoneOff] 면 📢 기호만 흐리게(누르면 시트가 까닭을 말한다).
 */
@Composable
private fun PhoneListHeader(subtitle: String?, onMegaphone: () -> Unit, onNewConversation: () -> Unit, megaphoneOff: String?) {
    val colors = AingTheme.colors
    Column(Modifier.fillMaxWidth()) {
        ScreenHeader(MessagesListText.title) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                GlassIconButton(
                    sf("megaphone", AppIcon.Campaign), megaphoneOff?.let { "${MessagesListText.megaphone}, $it" } ?: MessagesListText.megaphone, onMegaphone,
                    Modifier.testTag(MessagesTags.MEGAPHONE_BUTTON), dimmed = megaphoneOff != null,
                )
                GlassIconButton(
                    sf("square.and.pencil", AppIcon.EditSquare), MessagesListText.newConversation, onNewConversation,
                    Modifier.testTag(MessagesTags.NEW_CONVERSATION_BUTTON),
                )
            }
        }
        if (subtitle != null) {
            Text(
                subtitle, style = AingType.type13.copy(fontFeatureSettings = "tnum"), color = colors.label2,
                modifier = Modifier.padding(start = AingDimens.titleMargin, end = AingDimens.titleMargin, bottom = 4.dp).testTag(MessagesTags.LIST_SUBTITLE),
            )
        }
    }
}

/** 오른쪽 위 유리 원 단추(기호는 글자색 — 이모지는 다크 모드에서 혼자 튄다). */
@Composable
internal fun ToolbarCircle(icon: AppIcon, label: String, tag: String, onClick: () -> Unit, dimmed: Boolean = false) {
    val colors = AingTheme.colors
    Box(
        Modifier
            .size(AingDimens.minimumTarget + 4.dp)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label }
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(38.dp).background(colors.glass, CircleShape), contentAlignment = Alignment.Center) {
            AingIcon(icon, contentDescription = null, size = 20.dp, tint = if (dimmed) colors.label3 else colors.label)
        }
    }
}

/** 한 그룹 안의 대화 줄(시안 B — 위아래 모서리는 첫·마지막 줄만 둥글다, 구분선은 이름 글자 시작점부터). */
@Composable
private fun ThreadRowCard(row: MessagesThreadItem, presence: MessagesPeerPresence?, isFocused: Boolean, index: Int, count: Int, isPhone: Boolean, onClick: () -> Unit) {
    val colors = AingTheme.colors
    val radius = AingDimens.groupRadius
    val shape = RoundedCornerShape(
        topStart = if (index == 0) radius else 0.dp, topEnd = if (index == 0) radius else 0.dp,
        bottomStart = if (index == count - 1) radius else 0.dp, bottomEnd = if (index == count - 1) radius else 0.dp,
    )
    Column(Modifier.padding(horizontal = AingDimens.sideMargin).background(colors.surface, shape)) {
        MessagesThreadRow(row, presence, isFocused, onClick, isPhone)
        if (index < count - 1) {
            val avatar = if (isPhone) PHONE_THREAD_AVATAR else THREAD_AVATAR
            HorizontalDivider(Modifier.padding(start = AingDimens.cardPadding + avatar + 12.dp), thickness = AingDimens.hairline, color = colors.separator)
        }
    }
}

private val THREAD_AVATAR = 48.dp
/** 〔새 디자인 3단계 · C09〕 폰 줄 얼굴 40 · 위아래 8(줄 56) — 그룹 대화방 줄(표지 44 · 위아래 6)과 한 높이. */
private val PHONE_THREAD_AVATAR = 40.dp
private val PHONE_THREAD_VERTICAL = 8.dp

/**
 * 목록 한 줄(시안 B `.b-thread-row`). 값은 전부 MessagesThreadItem 이 미리 정한다 — 이 뷰는 조건을 세지 않는다.
 * [isFocused] = 상대가 집중 중(`MessagesStore.focusedPeerIDs`) — 이름 뒤 '집중' 칩 · TalkBack 한 마디. 줄은 그대로 눌려 대화가 열린다(대표 답 "대화는 열고 보내기만 막기").
 */
/** [모두 읽음] 줄 — 목록 머리 오른쪽 작은 단추(판 8). 대화방 묶음이 서면 묶음 위에 선다. */
@Composable
private fun MarkAllReadRow(onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin).padding(bottom = 4.dp), horizontalArrangement = Arrangement.End) {
        AingButton(
            MessagesListText.markAllRead, onClick = onClick,
            modifier = Modifier.testTag(MessagesTags.MARK_ALL_READ), kind = AingButtonKind.Tinted, size = AingButtonSize.Sm,
        )
    }
}

@Composable
fun MessagesThreadRow(row: MessagesThreadItem, presence: MessagesPeerPresence?, isFocused: Boolean, onClick: () -> Unit, isPhone: Boolean = false) {
    val colors = AingTheme.colors
    val description = MessagesThreadListRules.accessibilityText(row, MessagesPresenceRules.headerLine(presence), isFocused)
    if (isPhone) {
        PhoneThreadRow(row, presence, isFocused, description, onClick)
        return
    }
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = description
                role = Role.Button
                onClick { onClick(); true }
                // 표식은 이 블록 안에 둔다 — 안쪽(뒤)에 단 testTag 는 clearAndSetSemantics 가 지운다(계측 시험이 잡은 결함).
                testTag = MessagesTags.threadRow(row.peerUserID)
            }
            .padding(horizontal = AingDimens.cardPadding, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        // 〔판 10 · WP-11 → 판 14 · F16〕 탈퇴한 상대는 사진 · 캐릭터 없이 '탈' 이니셜 원(이름은 이미 '탈퇴한 사용자').
        if (row.isPeerDeleted) DeletedPersonAvatar(THREAD_AVATAR)
        else PersonAvatar(row.peerName, row.peerUserID, row.peerAvatarURL, THREAD_AVATAR, status = presence?.status)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                val nameStyle = if (row.isUnread) MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Bold) else MaterialTheme.typography.titleSmall
                if (row.isReadOnly) {
                    // 〔판 10 · WP-11〕 읽기만(같은 그룹 아님 · 탈퇴) 칩 — 이름 바로 뒤(이름이 길면 이름이 말줄임으로 양보한다) · 시각은 오른쪽 끝 그대로.
                    // 줄은 clearAndSetSemantics 한 덩이라 칩 표식은 지워진다 — 시험은 줄 글(accessibilityText 의 '읽기만')과 스냅숏으로 잰다.
                    Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        PersonName(row.peerName, presence?.center, Modifier.weight(1f, fill = false), style = nameStyle, focusChip = personFocusChip(isFocused))
                        ReadOnlyChip()
                    }
                } else {
                    // 아니면 판 9 그림 그대로.
                    PersonName(row.peerName, presence?.center, Modifier.weight(1f), style = nameStyle, focusChip = personFocusChip(isFocused))
                }
                Text(
                    row.timeText,
                    style = if (row.isUnread) MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold) else MaterialTheme.typography.bodyMedium,
                    color = if (row.isUnread) colors.accent else colors.label2,
                    maxLines = 1,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    (if (row.previewNeedsMinePrefix) "나: " else "") + row.previewText,
                    style = MaterialTheme.typography.bodyMedium,
                    color = if (row.isUnread) colors.label else colors.label2,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                row.countBadge?.let { CountBadge(it) }
            }
        }
    }
}

/**
 * 〔새 디자인 3단계 · C09 — 아이폰 MessagesThreadRow 299fbb45〕 폰 줄(두 줄 56 — 그룹 대화방 줄과 한 꼴): 얼굴 40 · 이름 type16 500(안 읽음 600) ·
 * 시각 type12 label3Text(안 읽음 accent) · 미리보기 type15 label2 한 줄(큰 글자 두 줄) · 숫자 배지 C07. 값은 줄 값 그대로(조건을 세지 않는다).
 */
@Composable
private fun PhoneThreadRow(row: MessagesThreadItem, presence: MessagesPeerPresence?, isFocused: Boolean, description: String, onClick: () -> Unit) {
    val colors = AingTheme.colors
    val previewLines = if (LocalDensity.current.fontScale >= PHONE_PREVIEW_TWO_LINES_SCALE) 2 else 1
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = description
                role = Role.Button
                onClick { onClick(); true }
                testTag = MessagesTags.threadRow(row.peerUserID)
            }
            .padding(horizontal = AingDimens.cardPadding, vertical = PHONE_THREAD_VERTICAL),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (row.isPeerDeleted) DeletedPersonAvatar(PHONE_THREAD_AVATAR)
        else PersonAvatar(row.peerName, row.peerUserID, row.peerAvatarURL, PHONE_THREAD_AVATAR, status = presence?.status)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                val nameStyle = if (row.isUnread) AingType.type16Strong else AingType.type16
                if (row.isReadOnly) {
                    Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        PersonName(row.peerName, presence?.center, Modifier.weight(1f, fill = false), style = nameStyle, focusChip = personFocusChip(isFocused))
                        ReadOnlyChip()
                    }
                } else {
                    PersonName(row.peerName, presence?.center, Modifier.weight(1f), style = nameStyle, focusChip = personFocusChip(isFocused))
                }
                Text(
                    row.timeText,
                    style = (if (row.isUnread) AingType.type12 else AingType.type12Regular).copy(fontFeatureSettings = "tnum"),
                    color = if (row.isUnread) colors.accent else colors.label3Text,
                    maxLines = 1,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    (if (row.previewNeedsMinePrefix) "나: " else "") + row.previewText,
                    style = AingType.type15, color = colors.label2, maxLines = previewLines, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                row.countBadge?.let { KitCountBadge(it) }
            }
        }
    }
}

/** 이 글자 배율부터 폰 줄 미리보기를 두 줄로(아이폰 AX 크기 — 한 줄이면 몇 글자 뒤 말줄임이 된다). */
private const val PHONE_PREVIEW_TWO_LINES_SCALE = 1.3f

/** 안 읽은 개수 배지(파랑 채움 캡슐 · 흰 13 · 최소 22). 시스템 빨강 배지는 탭 막대만 쓴다. */
@Composable
private fun CountBadge(text: String) {
    val colors = AingTheme.colors
    Box(
        Modifier.heightIn(min = 22.dp).widthIn(min = 22.dp).background(colors.accentFill, CircleShape).padding(horizontal = 7.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = colors.onAccentFill)
    }
}

/** 보관 규칙 한 줄("⏱ 24시간이 지난 메시지는 사라져요") — 목록 그룹 아래 · 대화 맨 위가 같은 모양이다. */
@Composable
fun ExpiryNote(modifier: Modifier = Modifier, centered: Boolean = false, text: String = MessageNoticeText.expiry) {
    val colors = AingTheme.colors
    Row(
        modifier.fillMaxWidth().semantics(mergeDescendants = true) {},
        horizontalArrangement = if (centered) Arrangement.Center else Arrangement.Start,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        AingIcon(sf("timer", AppIcon.Timer), contentDescription = null, size = 14.dp, tint = colors.label2)
        Spacer(Modifier.size(4.dp))
        Text(text, style = if (centered) MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal)
            else MaterialTheme.typography.bodySmall, color = colors.label2)
    }
}

/**
 * "지금 근무 중 · 바로 말 걸기" 가로 줄: 근무 중인 사람(점) + 이름 · 끝에 "새 대화". 아무도 없으면 한 줄 안내 + "새 대화".
 * [focused] = 집중 중인 사람(`MessagesStore.focusedPeerIDs`). 얼굴 띠는 52dp 얼굴과 이름뿐이라 칩을 달지 않고 **TalkBack 만** 잇는다
 * (대표 답 #d_6A32rmcoJZZd — 얼굴 띠는 보이스오버 말만).
 */
@Composable
private fun WorkingStrip(people: List<MessagesWorkingPerson>, focused: Set<String>, onOpen: (String) -> Unit, onNewConversation: () -> Unit) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.groupRadius)
    if (people.isEmpty()) {
        Row(
            Modifier.fillMaxWidth().background(colors.surface, shape).padding(horizontal = AingDimens.cardPadding, vertical = 14.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            NewConversationTile(onNewConversation)
            Text(MessagesListText.nobodyWorking, style = MaterialTheme.typography.bodyMedium, color = colors.label2)
        }
    } else {
        Row(
            Modifier.fillMaxWidth().background(colors.surface, shape).horizontalScroll(rememberScrollState())
                .padding(horizontal = AingDimens.cardPadding, vertical = 14.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            for (person in people) {
                val label = MessagesPresenceRules.workingAccessibilityText(person, person.id in focused)
                Tile(person.name, colors.label, Modifier.clearAndSetSemantics {
                    contentDescription = label
                    role = Role.Button
                    onClick { onOpen(person.id); true }
                }.clickable { onOpen(person.id) }) {
                    PersonAvatar(person.name, person.id, person.avatarURL?.absoluteString, 52.dp, status = person.status, characterHint = person.character)
                }
            }
            NewConversationTile(onNewConversation)
        }
    }
}

/**
 * 〔새 디자인 3단계 — 아이폰 MessagesWorkingStrip 299fbb45〕 폰 '지금 근무 중' 면 카드: 지금 탭 얼굴 줄과 같은 값(얼굴 52 · 칸 60 · 사이 12~24 ·
 * 안쪽 14/12/16 · 이름 type12 500 label2 · '새 대화' 이름 label3Text). 아무도 없으면 '새 대화' 원 + 한 줄 안내(type15 label2).
 */
@Composable
private fun PhoneWorkingStrip(people: List<MessagesWorkingPerson>, focused: Set<String>, onOpen: (String) -> Unit, onNewConversation: () -> Unit) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(AingDimens.groupRadius)
    val inset = Modifier.padding(
        start = NowWorkingFacesLayout.INSET_SIDE, end = NowWorkingFacesLayout.INSET_SIDE,
        top = NowWorkingFacesLayout.INSET_TOP, bottom = NowWorkingFacesLayout.INSET_BOTTOM,
    )
    if (people.isEmpty()) {
        Row(
            Modifier.fillMaxWidth().background(colors.surface, shape).then(inset),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PhoneFaceTile(MessagesListText.newConversation, colors.label3Text, newConversationTileModifier(onNewConversation)) { NewConversationCircle() }
            Text(MessagesListText.nobodyWorking, style = AingType.type15, color = colors.label2)
        }
        return
    }
    BoxWithConstraints(Modifier.fillMaxWidth().background(colors.surface, shape)) {
        val gap = NowWorkingFacesLayout.gap(maxWidth - NowWorkingFacesLayout.INSET_SIDE * 2, people.size + 1)
        Row(Modifier.horizontalScroll(rememberScrollState()).then(inset), horizontalArrangement = Arrangement.spacedBy(gap)) {
            for (person in people) {
                val label = MessagesPresenceRules.workingAccessibilityText(person, person.id in focused)
                PhoneFaceTile(person.name, colors.label2, Modifier.clearAndSetSemantics {
                    contentDescription = label
                    role = Role.Button
                    onClick { onOpen(person.id); true }
                }.clickable { onOpen(person.id) }) {
                    PersonAvatar(person.name, person.id, person.avatarURL?.absoluteString, NowWorkingFacesLayout.FACE, status = person.status, characterHint = person.character)
                }
            }
            PhoneFaceTile(MessagesListText.newConversation, colors.label3Text, newConversationTileModifier(onNewConversation)) { NewConversationCircle() }
        }
    }
}

private fun newConversationTileModifier(onClick: () -> Unit): Modifier = Modifier.clearAndSetSemantics {
    contentDescription = MessagesListText.newConversation
    role = Role.Button
    onClick { onClick(); true }
}.clickable(onClick = onClick)

@Composable
private fun NewConversationCircle() {
    val colors = AingTheme.colors
    Box(Modifier.size(NowWorkingFacesLayout.FACE).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
        AingIcon(sf("plus", AppIcon.Add), null, size = 22.dp, tint = colors.label2)
    }
}

/** 얼굴 칸(폭 60 · 얼굴과 이름 사이 6 · 이름 type12 500 한 줄 말줄임). */
@Composable
private fun PhoneFaceTile(title: String, titleColor: androidx.compose.ui.graphics.Color, modifier: Modifier, avatar: @Composable () -> Unit) {
    Column(modifier.width(NowWorkingFacesLayout.CELL), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        avatar()
        Text(title, style = AingType.type12Regular, color = titleColor, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun NewConversationTile(onClick: () -> Unit) {
    val colors = AingTheme.colors
    Tile(MessagesListText.newConversation, colors.label2, Modifier.clearAndSetSemantics {
        contentDescription = MessagesListText.newConversation
        role = Role.Button
        onClick { onClick(); true }
    }.clickable(onClick = onClick)) {
        Box(Modifier.size(52.dp).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
            AingIcon(sf("plus", AppIcon.Add), null, size = 22.dp, tint = colors.label2)
        }
    }
}

@Composable
private fun Tile(title: String, titleColor: androidx.compose.ui.graphics.Color, modifier: Modifier, avatar: @Composable () -> Unit) {
    Column(modifier.widthIn(min = 56.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        avatar()
        Text(title, style = MaterialTheme.typography.bodySmall, color = titleColor, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}
