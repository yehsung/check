// 원본: Sources/CheckMobileKit/Games/GamesGomokuChat.swift @ 3bd04bd
//
// 대국·결과 화면 아래 **반쯤 올라온 대화 서랍**(시안 B 09) — 판과 함께 보인다.
//  · 접힘: 머리(대화 · [대화 끄기] · ⋯) · 최근 말 둘 · 빠른 문구 가로 줄.
//  · 펼침: 대화 전체(높이 상한) · 빠른 문구 · 상태 줄.
// 〔판 10 · WP-05 · 결정 DU-06 · 가정 A-16〕 **빠른 문구만** — 자유 입력칸 · 보내기 단추 · 키보드 단추를 두 모드 모두 뺐다. 알약은 서버 `duel_quick_phrases()`
// 순서(실패 · 함수 없음이면 오목 여덟)이고 누르면 `p_kind='quick'`, `p_body=<id>` 로 나간다. 상대가 옛 판에서 보낸 자유 글은 받은 그대로 보인다.
// 맥 `GomokuChatCard` 와 같은 규칙: 음소거는 서버가 아는 판 상태라 상대에게도 표시된다 · 채팅 왕복은 착수·기권을 잠그지 않는다.
//
// 신고·차단(애플 심사 지침 1.2 · Play UGC 정책): 이 서랍은 상대가 보낸 말(옛 판의 자유 글 포함)이 보이는 면이라 머리 ⋯ 에 [신고하기]·[차단하기]를 둔다. 메뉴는 **시트만
// 연다**(Swift `safetyMenu` — 차단도 확인 시트를 지난다, 확인 없는 차단은 없다). 시트는 메시지 탭과 같은 것을 화면 루트가 **화면 안 덮개**로 띄운다
// (GomokuScreen — 조립이 넣는 [BoardGameSafety] 의 시트 칸). 문이 없으면 메뉴를 세우지 않는다. 차단 뒤에는 이 판의 채팅을 끈다(판은 그대로 — 판돈).
package com.yehsung.aingcheck.ui.games.gomoku

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.games.GomokuPhoneText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuChatMessage
import com.yehsung.aingcheck.core.stores.gomoku.GomokuNoticeText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuUser
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

@Composable
internal fun GomokuChatDrawer(gomoku: GomokuStore, opponent: GomokuUser, safety: BoardGameSafety?, state: GomokuScreenState) {
    val colors = AingTheme.colors
    val expanded = state.chatExpanded
    val opponentName = opponent.displayName.ifEmpty { GomokuPhoneText.opponentFallbackName }
    var menuOpen by remember { mutableStateOf(false) }
    // 빠른 문구 목록을 서버에서 한 번(세션마다 — 받았거나 함수가 없다고 들었으면 다시 안 부른다). 그 전에는 오목 여덟이 서 있다.
    LaunchedEffect(gomoku) { gomoku.loadQuickPhrasesIfNeeded() }
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 8.dp)
            .background(colors.glass, RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp))
            .padding(horizontal = 14.dp)
            .testTag("gomoku-chat-drawer"),
    ) {
        // 끌개
        Box(
            Modifier.fillMaxWidth().heightIn(min = 16.dp).clickable { state.chatExpanded = !expanded }
                .semantics { contentDescription = if (expanded) GomokuPhoneText.chatClose else GomokuPhoneText.chatOpen },
            contentAlignment = Alignment.Center,
        ) { Box(Modifier.size(36.dp, 5.dp).background(colors.label3, CircleShape)) }
        // 머리
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(
                Modifier.heightIn(min = AingDimens.minimumTarget).clickable { state.chatExpanded = !expanded },
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(GomokuPhoneText.chatTitle, style = BoardText.subheadline().copy(fontWeight = FontWeight.SemiBold), color = colors.label)
                AingIcon(if (expanded) AppIcon.ExpandMore else AppIcon.ExpandLess, contentDescription = null, size = 16.dp, tint = colors.label2)
            }
            Spacer(Modifier.weight(1f))
            Row(
                Modifier.heightIn(min = AingDimens.minimumTarget)
                    // Swift `.accessibilityHint` — 끄면 상대에게도 표시된다는 사실을 누르기 전에 말한다.
                    .clickable(enabled = !gomoku.isSendingChat, onClickLabel = if (gomoku.isMuted) GomokuChatText.unmuteHint else GomokuChatText.muteHint) {
                        gomoku.setChatMuted(!gomoku.isMuted)
                    }
                    .testTag(GomokuChatText.muteTag),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                AingIcon(if (gomoku.isMuted) AppIcon.Notifications else AppIcon.NotificationsOff, contentDescription = null, size = 16.dp, tint = colors.accent)
                Text(if (gomoku.isMuted) GomokuPhoneText.chatUnmuteAction else GomokuPhoneText.chatMuteAction, style = BoardText.subheadline(), color = colors.accent)
            }
            if (safety != null && opponent.id.isNotEmpty()) {
                Box {
                    BarIcon(AppIcon.MoreHoriz, BlockReportText.menuAccessibilityLabel, BoardSafetyTags.menu) { menuOpen = true }
                    DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                        // 신고 대상은 **사람**이다(대국 채팅 줄은 1:1 메시지와 다른 표라 그 id 로는 운영자가 못 찾는다).
                        DropdownMenuItem(
                            text = { Text(BlockReportText.reportAction) },
                            leadingIcon = { AingIcon(AppIcon.Feedback, contentDescription = null, size = 20.dp) },
                            modifier = Modifier.testTag(BoardSafetyTags.menuReport),
                            onClick = { menuOpen = false; state.reportTarget = BoardReportTarget(opponent.id, opponentName, matchID = gomoku.match?.id) },
                        )
                        // 차단은 여기서 나가지 않는다 — 확인 덮개만 연다(화면 루트).
                        DropdownMenuItem(
                            text = { Text(BlockReportText.blockAction, color = colors.danger) },
                            leadingIcon = { AingIcon(AppIcon.Block, contentDescription = null, size = 20.dp, tint = colors.danger) },
                            modifier = Modifier.testTag(BoardSafetyTags.menuBlock),
                            onClick = { menuOpen = false; state.blockTarget = BoardReportTarget(opponent.id, opponentName) },
                        )
                    }
                }
            }
        }
        // 대화
        when {
            gomoku.isMuted -> CenteredLine(GomokuNoticeText.chatMutedByMe)
            gomoku.chat.isEmpty() -> CenteredLine(GomokuPhoneText.chatEmpty)
            expanded -> Column(Modifier.fillMaxWidth().heightIn(min = 60.dp, max = 220.dp).verticalScroll(rememberScrollState(Int.MAX_VALUE)), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                gomoku.chat.forEach { ChatBubble(it) }
            }
            else -> Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { gomoku.chat.takeLast(2).forEach { ChatBubble(it) } }
        }
        // 빠른 문구(회색 알약 — 말풍선과 모양을 갈라 둔다). 서버 목록 순서 그대로, 보내는 것은 **id**.
        Row(
            Modifier.fillMaxWidth().padding(top = 6.dp).horizontalScroll(rememberScrollState()).testTag(GomokuChatText.quickRowTag),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            gomoku.duelGroup.quickPhrases.forEach { phrase ->
                Text(
                    phrase.text, style = BoardText.subheadline(), color = colors.label, maxLines = 1,
                    modifier = Modifier.heightIn(min = AingDimens.minimumTarget).padding(vertical = 6.dp)
                        .background(colors.fill, CircleShape).clickable(enabled = !gomoku.isSendingChat) { gomoku.sendQuick(phrase.id) }
                        .padding(horizontal = 12.dp, vertical = 6.dp)
                        .testTag(GomokuChatText.quickTag(phrase.id)),
                )
            }
        }
        // 상태 줄 — 조건이 참인 동안 서 있다.
        gomoku.chatNotice?.takeIf { it.isNotEmpty() }?.let { StatusLine(it, colors.pending) }
        if (gomoku.isOpponentMuted) StatusLine(GomokuNoticeText.chatMutedByOpponent, colors.pending)
        if (!gomoku.opponentChatCapable) StatusLine(GomokuNoticeText.chatOpponentOutdated, colors.label2)
        Spacer(Modifier.heightIn(min = 8.dp))
    }
}

/** 차단(확인을 지난 뒤) · '신고하면서 차단' 뒤 이 판의 채팅을 끈다(Swift `muteAfterBlock`) — 차단은 다음 조회부터 듣지만 이 판의 말은 계속 오므로. */
internal fun GomokuStore.muteChatAfterBlock() {
    if (!isMuted) setChatMuted(true)
}

/** 서랍 문구 중 Swift 가 그 자리에 적어 둔 것(GamesGomokuChat.swift:176 의 힌트) · 시험 표지. */
internal object GomokuChatText {
    const val muteHint: String = "상대 말을 꺼요 · 상대에게도 표시돼요"
    const val unmuteHint: String = "상대 말을 다시 받아요"
    const val muteTag: String = "gomoku-chat-mute"
    const val quickRowTag: String = "gomoku-chat-quick-row"
    fun quickTag(id: String): String = "gomoku-chat-quick:$id"
}

@Composable
private fun CenteredLine(text: String) {
    Text(text, style = BoardText.rowSubtitle(), color = AingTheme.colors.label2, modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp),
        textAlign = androidx.compose.ui.text.style.TextAlign.Center)
}

@Composable
private fun StatusLine(text: String, color: androidx.compose.ui.graphics.Color) {
    Text(text, style = BoardText.rowSubtitle(), color = color, modifier = Modifier.fillMaxWidth().padding(top = 4.dp))
}

/** 말풍선(둥근 네모 · 받은 회색 / 보낸 파랑). 빠른 문구 알약과 모양을 갈라 둔다(비평: 둘이 거의 같아 헷갈렸다). */
@Composable
private fun ChatBubble(message: GomokuChatMessage) {
    val colors = AingTheme.colors
    Row(Modifier.fillMaxWidth(), horizontalArrangement = if (message.isMine) Arrangement.End else Arrangement.Start) {
        Text(
            message.body,
            style = BoardText.subheadline(),
            color = if (message.isMine) colors.onAccentFill else colors.label,
            modifier = Modifier.background(if (message.isMine) colors.accentFill else colors.bubbleIn, RoundedCornerShape(14.dp)).padding(horizontal = 10.dp, vertical = 6.dp),
        )
    }
}
