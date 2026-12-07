// 〔판 13 · 대화방 손보기 1·2·3〕 서식 말풍선의 본문 한 벌 — 1:1 대화(ConversationScreen.BubbleContent)와 그룹 대화방(TeamChatRoomScreen)이 함께 쓴다.
// 그룹 대화방 글 말풍선이 1:1 과 같은 부품이 되면서(글자 일부 끌어 고르기 · 고른 글 복사 · http/https 링크 누르기 · 제목 · 굵게) 본문을 그리는 자리를 하나로 모았다.
// 바탕 상자(색 · 여백 · 테두리 · 최대 너비)는 부르는 쪽이 그린다 — 1:1 은 bubbleIn · 13/8/9, 그룹은 surface + 가는 테두리 · 12/8 · 260dp 그대로.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import com.yehsung.aingcheck.core.rules.text.AingStickerText
import com.yehsung.aingcheck.core.rules.text.ChatMarkdownPieces
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatMentionRules
import com.yehsung.aingcheck.core.wire.models.GroupChatMention

/**
 * 서식 말풍선 본문 = 고르기 칸([SelectableBubbleText]). 이모티콘 폴백을 먼저 지나고(맥 · 아이폰과 같은 순서) 서식은 그 뒤다.
 * 조각 표식(ChatBubbleSelection.PIECE_TAG)은 그림을 바꾸지 않는다 — 고른 글에서 그린 글 구간을 되찾는 데만 쓴다(복사 ②).
 * 기호 없는 글은 꾸밈 없는 글로 같은 글자를 그린다(바탕 글꼴 · 색은 [style] · 말풍선 색이 정한다).
 * [styles] = false 면 '링크만'(굵게 · 제목을 글자 그대로 — 그룹 대화방의 서버 스위치 `chat_group_format` 꺼짐). 고르기 · 복사 · 링크는 같다.
 */
@Composable
internal fun ChatFormattedText(
    body: String,
    isMine: Boolean,
    style: ChatBubbleMarkdown.Style,
    hit: ChatBubbleTextHit?,
    styles: Boolean = true,
    mentions: List<GroupChatMention> = emptyList(),
) {
    val bubbleColors = chatBubbleColors(isMine)
    val shown = AingStickerText.preview(body)
    val pieces = remember(shown, styles) { ChatMarkdownPieces.pieces(shown, styles) }
    // 〔판 13 · 멘션〕 서버 자리(본문 UTF-16)를 그린 글자 자리로 옮긴다(이모티콘 폴백 · 서식 기호를 지난 뒤 — TeamChatMentionRules.drawnRanges).
    val drawnMentions = remember(body, pieces, mentions) {
        if (mentions.isEmpty()) emptyList() else TeamChatMentionRules.drawnRanges(body, ChatMarkdownPieces.drawn(pieces), mentions)
    }
    val annotated = remember(pieces, bubbleColors, style, drawnMentions, isMine) {
        val base = ChatBubbleMarkdown.annotated(pieces, bubbleColors, style)
        ChatBubbleSelection.marked(ChatBubbleMarkdown.withMentions(base, drawnMentions, bubbleColors, isMine), pieces)
    }
    SideEffect { hit?.text = annotated }
    SelectableBubbleText(annotated, pieces, style.textStyle(pieces), bubbleColors.text, isMine, hit)
}
