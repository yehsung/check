// 원본: Sources/CheckMobileKit/Games/GamesGomokuChat.swift @ 3bd04bd
//
// 대국·결과 화면 아래 **반쯤 올라온 대화 서랍**(시안 B 09) — 판과 함께 보인다.
//  · 접힘: 머리(대화 · [대화 끄기] · ⋯) · 최근 말 둘 · 빠른 문구 가로 줄 + [키보드].
//  · 펼침: 대화 전체(높이 상한) · 빠른 문구 · 상태 줄 · 입력칸(100자, 80자부터 카운터).
// 맥 `GomokuChatCard` 와 같은 규칙: 음소거는 서버가 아는 판 상태라 상대에게도 표시된다 · 실패한 말은 초안에 남는다 · 채팅 왕복은 착수·기권을 잠그지 않는다.
//
// 〔판 10 · WP-05 · DU-06 · 계약 §13-1 #17 · WBS 덧붙임 5〕 **빠른 문구만은 group 모드 규칙**이다. legacy(켜는 날 전)는 판 9 그대로 — 빠른 문구 여덟 ·
// [키보드] · 입력칸 · [보내기](맥 · 아이폰과 같다). group 모드는 입력칸 · 보내기 · [키보드]를 그리지 않고, 알약은 서버 `duel_quick_phrases()` 순서
// (실패 · 함수 없음이면 오목 여덟, 서버가 빈 목록을 주면 알약 없이 한 줄)이며 누르면 `p_kind='quick'`, `p_body=<id>` 로 나간다.
//
// 신고·차단(애플 심사 지침 1.2 · Play UGC 정책): 이 서랍은 자유 입력 100자를 주고받는 UGC 면이라 머리 ⋯ 에 [신고하기]·[차단하기]를 둔다. 메뉴는 **시트만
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.OutlinedTextField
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
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import com.yehsung.aingcheck.core.stores.games.DuelGroupText
import com.yehsung.aingcheck.core.stores.games.GomokuPhoneText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuChatMessage
import com.yehsung.aingcheck.core.stores.gomoku.GomokuNoticeText
import com.yehsung.aingcheck.core.stores.gomoku.GomokuStore
import com.yehsung.aingcheck.core.stores.gomoku.GomokuUser
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingChatColors
import com.yehsung.aingcheck.ui.theme.AingTheme

@Composable
internal fun GomokuChatDrawer(gomoku: GomokuStore, opponent: GomokuUser, safety: BoardGameSafety?, state: GomokuScreenState) {
    // 〔판 14 · 대표 결재 #d_tepjUMjI01IF "게임 안 대화 말풍선도 파랑으로 맞춘 뒤 출시 준비로 넘기기"〕 폰 대국 대화 서랍은 대화방과 같이 어두운 모드에서만
    // 강조색 가족이 판 13 파랑(내 말풍선 #2A74DE · 흰 글 · [보내기] · 대화 끄기 #54ABFF). 밝은 모드 · Windows 옛 판은 그대로.
    AingChatColors(enabled = com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign.current) { GomokuChatDrawerContent(gomoku, opponent, safety, state) }
}

@Composable
private fun GomokuChatDrawerContent(gomoku: GomokuStore, opponent: GomokuUser, safety: BoardGameSafety?, state: GomokuScreenState) {
    val colors = AingTheme.colors
    val expanded = state.chatExpanded
    val opponentName = opponent.displayName.ifEmpty { GomokuPhoneText.opponentFallbackName }
    var menuOpen by remember { mutableStateOf(false) }
    // 〔판 10〕 group 모드면 빠른 문구만(입력칸 없음) · 서버 목록을 세션마다 한 번 묻는다(legacy 는 판 9 그대로 — 묻지 않는다).
    val groupMode = gomoku.isGroupMode
    LaunchedEffect(gomoku, groupMode) { if (groupMode) gomoku.loadQuickPhrasesIfNeeded() }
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
        // 빠른 문구(회색 알약 — 말풍선과 모양을 갈라 둔다)
        Row(Modifier.fillMaxWidth().padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            // 알약: legacy = 오목 여덟(판 9 그대로), group = 서버 목록. 보내는 것은 **코드(id)**.
            Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()).testTag(GomokuChatText.quickRowTag), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                gomoku.chatQuickPhrases.forEach { phrase ->
                    Text(
                        phrase.text, style = BoardText.subheadline(), color = colors.label, maxLines = 1,
                        modifier = Modifier.heightIn(min = AingDimens.minimumTarget).padding(vertical = 6.dp)
                            .background(colors.fill, CircleShape).clickable(enabled = !gomoku.isSendingChat) { gomoku.sendQuick(phrase.id) }
                            .padding(horizontal = 12.dp, vertical = 6.dp)
                            .testTag(GomokuChatText.quickTag(phrase.id)),
                    )
                }
            }
            // [키보드](입력칸 펼치기)는 legacy 에만 — group 모드는 자유 입력이 없다.
            if (!expanded && !groupMode) {
                Box(
                    Modifier.size(AingDimens.minimumTarget).clickable { state.chatExpanded = true }.semantics { contentDescription = GomokuPhoneText.chatWrite },
                    contentAlignment = Alignment.Center,
                ) {
                    Box(Modifier.size(32.dp).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
                        AingIcon(AppIcon.Keyboard, contentDescription = null, size = 16.dp, tint = colors.label)
                    }
                }
            }
        }
        // 상태 줄 — 조건이 참인 동안 서 있다.
        // 〔판 10〕 group 모드에서 서버가 빈 목록을 줬다 — 보낼 문구가 없다(오목 여덟으로 대신하면 서버가 거절한다).
        if (groupMode && gomoku.chatQuickPhrases.isEmpty()) StatusLine(DuelGroupText.quickPhrasesEmpty, colors.label2)
        gomoku.chatNotice?.takeIf { it.isNotEmpty() }?.let { StatusLine(it, colors.pending) }
        if (gomoku.isOpponentMuted) StatusLine(GomokuNoticeText.chatMutedByOpponent, colors.pending)
        if (!gomoku.opponentChatCapable) StatusLine(GomokuNoticeText.chatOpponentOutdated, colors.label2)
        // 입력칸 · [보내기]는 legacy 에만(판 9 그대로). group 모드는 빠른 문구만.
        if (expanded && !groupMode) {
            val length = gomoku.chatDraftLength
            val showsCounter = length >= gomoku.chatMaxLength * GomokuPhoneText.chatCounterFromRatio
            Row(Modifier.fillMaxWidth().padding(top = 6.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                // 한 줄 입력칸 — 키보드의 보내기 키가 곧 전송(IME 조합 중에는 키가 먼저 조합을 확정한다).
                OutlinedTextField(
                    value = gomoku.chatDraft,
                    onValueChange = { gomoku.chatDraft = it },
                    modifier = Modifier.weight(1f).testTag("gomoku-chat-input"),
                    placeholder = { Text(GomokuPhoneText.chatPlaceholder, color = colors.label3Text) },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                    keyboardActions = KeyboardActions(onSend = { gomoku.sendChatDraft() }),
                    supportingText = if (showsCounter) ({ Text("$length/${gomoku.chatMaxLength}", color = if (length > gomoku.chatMaxLength) colors.danger else colors.label2) }) else null,
                    // 커서 · 입력 중 테는 서랍의 강조색(밝은 모드 = 지금 M3 주요색과 같은 라벤더 · 어두운 대화 서랍 = 판 13 파랑).
                    colors = androidx.compose.material3.OutlinedTextFieldDefaults.colors(cursorColor = colors.accent, focusedBorderColor = colors.accent),
                )
                BoardButton(GomokuPhoneText.chatSend, kind = BoardButtonKind.Filled, small = true, enabled = gomoku.canSendChatNow) { gomoku.sendChatDraft() }
            }
        } else {
            Spacer(Modifier.width(1.dp).heightIn(min = 8.dp))
        }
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
    const val inputTag: String = "gomoku-chat-input"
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
    // 〔판 14 출시 전 R11 · 아이폰 de54fb741〕 받은 말풍선은 서랍(유리) 위에서 `fill` — bubbleIn(밝은 #F8F6FC)은 서랍 바탕과 같아 밝은 모드에서
    // 모양이 사라지고 글만 떠 보였다. 메시지 화면의 bubbleIn 값은 그대로(서랍에서만 · 폰 새 디자인만 — Windows 옛 모양 그대로).
    val incoming = if (com.yehsung.aingcheck.ui.games.LocalGamesPhoneDesign.current) colors.fill else colors.bubbleIn
    Row(Modifier.fillMaxWidth(), horizontalArrangement = if (message.isMine) Arrangement.End else Arrangement.Start) {
        Text(
            message.body,
            style = BoardText.subheadline(),
            color = if (message.isMine) colors.onAccentFill else colors.label,
            modifier = Modifier.background(if (message.isMine) colors.accentFill else incoming, RoundedCornerShape(14.dp)).padding(horizontal = 10.dp, vertical = 6.dp),
        )
    }
}
