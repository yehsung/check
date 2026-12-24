// 계약: server-contract.md §3-6 team_chat_unread · §13-7(last 미리보기) · §13-6 A(legacy = 숨김 · 호출 0) (g1)
// 화면 자리: layout-B.md(B안 — 메시지 탭 맨 위 '그룹 대화방' 묶음: 네모 그림 · 종 꺼짐 = 회색 배지 · 알림 끈 방은 탭 배지에서 뺌)
// 〔판 10 · WP-12〕 메시지 탭 맨 위 절. 메시지 목록 화면은 이 함수를 한 줄로 부른다(MessagesListScreen 의 topSection). 개인(그룹 0) · 문 닫힘이면 그리지 않는다.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import com.yehsung.aingcheck.ui.screens.session.kit.initialOf
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatRoomRow
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

/** 대화방 화면 · 절의 시험 표식. */
object TeamChatTags {
    /** 〔판 20〕 보내지 못한 글의 [다시 보내기]. */
    fun resend(localID: Long): String = "team-chat-resend-$localID"
    const val SECTION = "team-chat-section"
    const val ROOM_SCREEN = "team-chat-room"
    /** 〔판 16 · 10번〕 처음 불러오기 실패 줄 + [다시 시도]. */
    const val LOAD_RETRY = "team-chat-load-retry"
    const val BACK = "team-chat-back"
    /** 옛 ⋯ 메뉴(〔B11c〕 머리 종으로 옮겨 이제 없다 — 시험이 '없음'을 잰다). */
    const val MENU = "team-chat-menu"
    const val MENU_GROUP_SCREEN = "team-chat-menu-group-screen"
    const val MUTE_ACTION = "team-chat-mute"
    /** 〔B11c〕 머리 종(이 방 알림 끄기 · 켜기). */
    const val MUTE_BELL = "team-chat-mute-bell"
    const val MUTED_ICON = "team-chat-muted-icon"
    const val NOTICE = "team-chat-notice"
    const val COMPOSER_FIELD = "team-chat-field"
    /** 〔판 18 · 맑은 유리〕 떠 있는 입력 알약. */
    const val COMPOSER_PILL = "team-chat-composer-pill"
    const val SEND = "team-chat-send"
    const val COUNTER = "team-chat-counter"
    const val PHOTO_BUTTON = "team-chat-photo-button"
    const val PHOTO_PREVIEW = "team-chat-photo-preview"

    /** 〔판 13 · 반응〕 누른 사람 시트. */
    const val REACTION_PEOPLE = "team-chat-reaction-people"
    const val PHOTO_PREVIEW_SEND = "team-chat-photo-preview-send"
    const val OLDER = "team-chat-older"
    const val EMPTY = "team-chat-empty"
    const val REPORT_SHEET = "team-chat-report-sheet"
    const val REPORT_SUBMIT = "team-chat-report-submit"
    /** 〔판 13〕 올려 읽는 중 새 글이 오면 뜨는 '새 글 N개 ↓' 단추. */
    const val NEW_MESSAGE_BUTTON = "team-chat-new-message"
    /** 〔판 13 · 멘션〕 입력줄 위 '@' 고르기 목록 · 그 한 줄 · 대화방 줄의 '나를 부른 글' 표시. */
    const val MENTION_PICKER = "team-chat-mention-picker"
    fun mentionRow(userID: String) = "team-chat-mention-row:$userID"
    fun mentionMark(teamID: String) = "team-chat-mention-mark:$teamID"
    fun row(teamID: String) = "team-chat-row:$teamID"
    fun badge(teamID: String) = "team-chat-badge:$teamID"
    fun entry(teamID: String) = "team-chat-entry:$teamID"
    fun bubble(messageID: Long) = "team-chat-bubble:$messageID"

    /** 〔판 13 · A46〕 길게 누르기 메뉴의 [가리기] · [다시 보이기]. */
    fun hideItem(messageID: Long) = "team-chat-hide:$messageID"
    fun unhideItem(messageID: Long) = "team-chat-unhide:$messageID"
    fun photo(messageID: Long) = "team-chat-photo:$messageID"
    /** 〔판 13〕 고를 수 있는 글 말풍선(글 · 사진 설명) — TalkBack 동작([복사] · 링크 · [신고] · [차단])이 이 칸에 달린다. */
    fun text(messageID: Long) = "team-chat-text:$messageID"
    /** 보낸 사람 얼굴(남의 말 묶음 첫 말에만). */
    fun avatar(messageID: Long) = "team-chat-avatar:$messageID"
    /** 보낸 사람 별명(얼굴과 같은 줄에만). */
    fun sender(messageID: Long) = "team-chat-sender:$messageID"
    /** 말풍선 옆 시각(같은 분 묶음 끝에만). */
    fun time(messageID: Long) = "team-chat-time:$messageID"
    /** 〔다음 판〕 아잉이 이모티콘 — 입력줄 단추 · 고르는 시트 · 칸 · 그림 말풍선. */
    const val STICKER_BUTTON = "team-chat-sticker-button"
    const val STICKER_SHEET = "team-chat-sticker-sheet"
    fun stickerCell(raw: String) = "team-chat-sticker-cell-$raw"
    fun sticker(messageID: Long) = "team-chat-sticker:$messageID"
    /** 방 줄 오른쪽 위 마지막 글 시각. */
    fun roomTime(teamID: String) = "team-chat-room-time:$teamID"
}

/**
 * 메시지 탭 맨 위 '그룹 대화방' 절(그룹마다 한 줄 — team_mine 순서). 설 때마다 안 읽은 수(+ `last`)를 한 번 묻는다(문이 닫혔으면 스토어가 부르지 않는다).
 * [onOpen] 은 그 방을 연다(조립의 Dest.TeamChat).
 */
@Composable
fun TeamChatListSection(store: TeamChatStore, onOpen: (String) -> Unit, modifier: Modifier = Modifier) {
    LaunchedEffect(store) { store.listDidAppear() }
    val rooms = store.rooms
    if (rooms.isEmpty()) return
    val colors = AingTheme.colors
    Column(modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin).testTag(TeamChatTags.SECTION)) {
        // 〔다음 판 · 아이폰 그림 ④〕 묶음 머리 '그룹 대화방' · 오른쪽 'N개'(아래 1:1 묶음 머리 '1:1 대화'와 같은 모양 — [GroupListHeader]).
        GroupListHeader(TeamChatText.sectionTitle, TeamChatText.sectionCount(rooms.size))
        // 〔새 디자인 3단계 · C09〕 1:1 줄 묶음과 같은 면(surface · 반지름 groupRadius) · 구분선은 글자 시작(〔판 15〕 16 + 52 + 14 — MessagesRowLayout).
        Column(Modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius))) {
            rooms.forEachIndexed { index, room ->
                if (index > 0) {
                    HorizontalDivider(
                        color = colors.separator, thickness = AingDimens.hairline,
                        modifier = Modifier.padding(start = com.yehsung.aingcheck.ui.screens.messages.MessagesRowLayout.dividerStart),
                    )
                }
                TeamChatRoomRowView(room) { onOpen(room.teamID) }
            }
        }
    }
}

/** 〔판 15 · #d_O5VZQj1ukw0m〕 그룹 대화방 줄 표지 52 · 위아래 12(줄 76 — 1:1 줄 얼굴 52 와 한 높이). */
private val ROOM_COVER = com.yehsung.aingcheck.ui.screens.messages.MessagesRowLayout.face

/**
 * 그룹 대화방 줄(〔판 15 · 대표 결재 #d_O5VZQj1ukw0m — 아이폰 1.0.26 GroupChatRow〕 1:1 줄과 한 꼴 — 76): 표지 52 · 이름 17/600 늘 + (빗금 종) —
 * 'n명' 은 목록에서 뺀다(TalkBack 말 · 대화방 머리는 그대로) · 마지막 대화 15/400 label3Text(안 읽은 방만 label2) · 오른쪽 칸 시각 13/400 label3Text 위 ·
 * 아래 '@'(나를 부른 안 읽은 글) + 숫자 배지 20(알림 끈 방 = fill + label2).
 */
@Composable
private fun TeamChatRoomRowView(room: TeamChatRoomRow, onClick: () -> Unit) {
    val colors = AingTheme.colors
    // 〔판 13 · 멘션〕 안 읽은 글에 나를 부른 글이 있으면 줄 말 끝에 한마디(알림 끈 방도 — 그 방도 불린 글은 알림이 갔다).
    val description = TeamChatText.rowAccessibility(room.name, room.unread, room.muted) +
        if (room.mentionsUnread > 0) ", ${TeamChatText.mentionUnreadLabel}" else ""
    val unread = room.unread > 0
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .clearAndSetSemantics {
                contentDescription = description
                role = Role.Button
                onClick { onClick(); true }
                testTag = TeamChatTags.row(room.teamID)
            }
            .padding(horizontal = AingDimens.cardPadding, vertical = com.yehsung.aingcheck.ui.screens.messages.MessagesRowLayout.vertical)
            .heightIn(min = ROOM_COVER),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(com.yehsung.aingcheck.ui.screens.messages.MessagesRowLayout.gap),
    ) {
        // 네모 그림(그룹) — 1:1 줄의 둥근 얼굴과 갈린다. 〔판 13 · 그룹 사진〕 사진이 있으면 사진, 없으면 첫 글자 네모. 줄 말이 이름을 읽으므로 표지 말은 숨긴다.
        GroupPhotoIcon(room.photoPath, room.name, ROOM_COVER)
        Column(
            Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(com.yehsung.aingcheck.ui.screens.messages.MessagesRowLayout.lineGap),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    room.name,
                    style = com.yehsung.aingcheck.ui.screens.messages.messagesNameStyle,
                    color = colors.label,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false),
                )
                if (room.muted) AingIcon(AppIcon.NotificationsOff, null, size = 14.dp, tint = colors.label3Text)
            }
            Text(
                room.preview,
                style = com.yehsung.aingcheck.ui.screens.messages.messagesPreviewStyle,
                color = if (unread) colors.label2 else colors.label3Text,
                maxLines = com.yehsung.aingcheck.ui.screens.messages.messagesPreviewLines(),
                overflow = TextOverflow.Ellipsis,
            )
        }
        val hasBadge = unread || room.mentionsUnread > 0
        com.yehsung.aingcheck.ui.screens.messages.MessagesRowMeta(
            room.timeText,
            timeModifier = Modifier.testTag(TeamChatTags.roomTime(room.teamID)),
            badge = if (!hasBadge) null else {
                {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        // 〔판 13 · 멘션〕 나를 부른 안 읽은 글 — 수 배지 앞 강조색 '@'(알림 끈 회색 배지 방에서도 강조색).
                        if (room.mentionsUnread > 0) {
                            Text(
                                "@", style = AingType.type15Strong, color = colors.accent,
                                modifier = Modifier.testTag(TeamChatTags.mentionMark(room.teamID)),
                            )
                        }
                        if (unread) {
                            com.yehsung.aingcheck.ui.screens.messages.MessagesRowBadge(
                                com.yehsung.aingcheck.ui.components.kit.countBadgeText(room.unread.coerceAtMost(Int.MAX_VALUE.toLong()).toInt()),
                                Modifier.testTag(TeamChatTags.badge(room.teamID)), muted = room.muted,
                            )
                        }
                    }
                }
            },
        )
    }
}

/**
 * 메시지 탭 묶음 머리 — '그룹 대화방 N개' 와 '1:1 대화' 가 같은 모양(〔새 디자인 3단계 · 아이폰 GroupListHeader 299fbb45〕 C10 `SectionHeader` —
 * type13 600 label2 · 오른쪽 글 type13 label3Text · 위 24 아래 8 · 글 시작 = 화면 20). 부르는 쪽은 화면 옆 여백(sideMargin) 안에 둔다.
 * 메시지 목록([com.yehsung.aingcheck.ui.screens.messages.MessagesListScreen])이 1:1 묶음 머리로도 쓴다(폰 조립만 — 묶음은 폰에만 선다).
 */
@Composable
fun GroupListHeader(title: String, trailing: String? = null, modifier: Modifier = Modifier) =
    com.yehsung.aingcheck.ui.components.kit.SectionHeader(title, modifier, trailingText = trailing)

/** 그룹 그림(C17 `GroupCover` — 아이폰 `GroupBadgeIcon`): 라벤더 틴트 둥근 네모(44 · 52 는 모서리 14, 작은 꼴은 변의 28%) + 안쪽 테 `accentLine` ·
 * 첫 글자 `accent` 굵게(변의 43%). 채운 파랑 네모 + 흰 글은 버렸다(U-18). TalkBack 은 줄 글이 말한다. */
@Composable
fun GroupBadgeIcon(name: String, size: androidx.compose.ui.unit.Dp, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(if (size >= 44.dp) com.yehsung.aingcheck.ui.theme.AingDimens.radiusSmall else size * 0.28f)
    Box(
        modifier.size(size).background(colors.accentTint, shape).border(1.dp, colors.accentLine, shape).clearAndSetSemantics {},
        contentAlignment = Alignment.Center,
    ) {
        Text(
            initialOf(name),
            style = androidx.compose.ui.text.TextStyle(fontSize = (size.value * 0.43f).sp, fontWeight = FontWeight.Bold),
            color = colors.accent, maxLines = 1,
        )
    }
}

/**
 * 그룹 카드 · 그룹 화면의 [대화방 n] 단추(B안 — 지금 탭 고른 그룹 카드 · 그룹 화면 타일). 뒤 WP(06 지금 탭 카드 · 08 그룹 화면)가 **한 줄**로 넣는다:
 * `TeamChatEntryButton(app.phone.teamChat, teamId) { open(Dest.TeamChat(teamId)) }`. 대화방 문이 닫혔거나(legacy · team_chat 꺼짐) 개인이면 그리지 않는다.
 * 알림 끈 방의 수는 회색.
 */
@Composable
fun TeamChatEntryButton(
    store: TeamChatStore,
    teamID: String,
    modifier: Modifier = Modifier,
    /** 말풍선 기호(좁은 3열에서 글이 잘리면 끈다 — 기호는 꾸밈이다). */
    showsIcon: Boolean = true,
    horizontalPadding: androidx.compose.ui.unit.Dp? = null,
    /** 칸 폭을 다 채울까(3열 줄의 같은 폭 단추). */
    fillsWidth: Boolean = false,
    onOpen: () -> Unit,
) {
    if (store.rooms.none { it.teamID == teamID }) return // 문 닫힘 · 개인 · 내 그룹이 아님
    val unread = store.unreadCount(teamID)
    val muted = store.isEffectivelyMuted(teamID)
    // 〔새 디자인 2단계〕 보조 단추 md 44(C04 — surface + 테 · 위 빛 · 15/500 · 말풍선 기호) + 안 읽은 수 배지(C07 — 알림 끈 방은 회색). 말은 단추 한 문장.
    com.yehsung.aingcheck.ui.components.kit.AingButton(
        TeamChatText.entryButton, onOpen,
        modifier.testTag(TeamChatTags.entry(teamID)),
        kind = com.yehsung.aingcheck.ui.components.kit.ButtonKind.Secondary,
        size = com.yehsung.aingcheck.ui.components.kit.ButtonSize.Md,
        fillsWidth = fillsWidth,
        icon = if (showsIcon) AppIcon.ChatBubble else null,
        contentDescription = TeamChatText.rowAccessibility(store.groupName(teamID), unread, muted),
        maxLines = 1,
        horizontalPadding = horizontalPadding,
        trailing = if (unread > 0) ({ _ -> com.yehsung.aingcheck.ui.components.kit.CountBadge(unread.coerceAtMost(999).toInt(), muted = muted) }) else null,
    )
}
