// 원본: 아이폰 Sources/CheckMobileKit/Messages/ChatReplyViews.swift @ f8d26f93b(ios-1027) · 그림 phone-1020/pics-1218/png/reply-b-* · reply-strip-*
// 〔판 16 다음 · 답장 · 대표 #d_dOJcVk1DWG3P "카톡식(말풍선 안에 원래 글)"〕 1:1 대화 · 그룹 대화방이 같이 쓰는 답장 화면 부품(안 B).
// - 말풍선 안 윗부분: 라벨(caption bold · 말풍선 글 색) · 원글 한 줄(caption · 글 색 68% · 1줄 …) → 가는 선(1 · 글 색 22% · 위 7) → 답장 글(위 8).
//   말풍선 색 · 모서리 · 안쪽은 보통 글 말풍선 그대로 · 폭은 가장 긴 줄(선도 그 폭).
// - 이모티콘 · 사진 답장: 말풍선 바탕이 없으니 같은 머리를 말풍선 색 작은 판에 얹어 그림 위 4 에 둔다.
// - 원글 부분을 누르면 원글로 올라가 약 1초 밝힌다(원글이 사라졌으면 움직이지 않는다 · 불러온 목록 안에서만).
// - 쓰기 칸 위 띠: '○○님에게 답장'(13 600 · label) / 원글 한 줄(13 · label2) / ✕(label2 · 누름 칸 44×40 · '답장 그만두기').
// 두 모드는 색만 다르다(같은 배치 · 상시 규칙 r_HxsSbcUerv2o).
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import com.yehsung.aingcheck.core.wire.models.ChatReplyTo
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingTheme

object ChatReplyTags {
    const val STRIP = "chat-reply-strip"
    const val STRIP_CANCEL = "chat-reply-strip-cancel"
    fun quote(owner: String): String = "chat-reply-quote-$owner"
}

/** 안 B 값(아이폰 ChatReplyStyle 과 같은 수). */
object ChatReplyStyle {
    const val PREVIEW_ALPHA = 0.68f
    const val DIVIDER_ALPHA = 0.22f
    val DIVIDER_GAP: Dp = 7.dp
    val MEDIA_GAP: Dp = 4.dp
    /** 말풍선 안쪽(보통 글 말풍선과 같다 — 위 8 · 좌우 13 · 아래 9). */
    val INSET_TOP: Dp = 8.dp
    val INSET_SIDE: Dp = 13.dp
    val INSET_BOTTOM: Dp = 9.dp
    const val HIGHLIGHT_ALPHA = 0.16f

    @Composable
    fun ink(isMine: Boolean): Color = if (isMine) AingTheme.colors.onAccentFill else AingTheme.colors.label

    @Composable
    fun fill(isMine: Boolean): Color = if (isMine) AingTheme.colors.accentFill else AingTheme.colors.bubbleIn
}

/** 원글로 올라갈 수 있나 — 사라진 원글(24시간 지남 · 지움 · 가림)이면 움직이지 않는다. */
val ChatReplyTo.canJump: Boolean get() = !gone && messageID.isNotEmpty()

/** 말풍선 안 윗부분 — 라벨 · 원글 한 줄. 누르면 원글로(사라진 원글이면 아무것도 안 한다) · 길게 누르면 말풍선 덮개. */
@Composable
fun ChatReplyQuoteHeader(reply: ChatReplyTo, isMine: Boolean, onTap: (() -> Unit)?, onLongPress: (() -> Unit)?, modifier: Modifier = Modifier) {
    val ink = ChatReplyStyle.ink(isMine)
    val caption = MaterialTheme.typography.labelMedium
    Column(
        modifier.pointerInput(reply.messageID, onTap, onLongPress) {
            detectTapGestures(
                onTap = { if (reply.canJump) onTap?.invoke() },
                onLongPress = onLongPress?.let { press -> { press() } },
            )
        },
        verticalArrangement = Arrangement.spacedBy(1.dp),
    ) {
        Text(ChatReplyText.label(reply), style = caption.copy(fontWeight = FontWeight.Bold), color = ink, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(
            ChatReplyText.preview(reply),
            style = caption.copy(fontWeight = FontWeight.Normal),
            color = ink.copy(alpha = ChatReplyStyle.PREVIEW_ALPHA),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/**
 * 안 B 말풍선 속 쌓기 — [머리 · 가는 선(위 7 · 아래 8) · 답장 글]. 폭은 머리 · 글 가운데 긴 쪽이고 가는 선도 그 폭이다(IntrinsicSize.Max).
 * 안쪽 여백은 부르는 말풍선의 것(1:1 은 [ChatReplyBubble] 이 8/13/9 · 그룹은 그룹 말풍선의 12/8)을 그대로 쓴다.
 */
@Composable
fun ChatReplyInBubble(
    reply: ChatReplyTo,
    isMine: Boolean,
    onJump: (() -> Unit)?,
    onLongPress: (() -> Unit)?,
    tag: String? = null,
    body: @Composable () -> Unit,
) {
    val ink = ChatReplyStyle.ink(isMine)
    Column(Modifier.width(IntrinsicSize.Max)) {
        ChatReplyQuoteHeader(reply, isMine, onJump, onLongPress, Modifier.fillMaxWidth().then(if (tag != null) Modifier.testTag(tag) else Modifier))
        Box(Modifier.fillMaxWidth().padding(top = ChatReplyStyle.DIVIDER_GAP).height(1.dp).background(ink.copy(alpha = ChatReplyStyle.DIVIDER_ALPHA)))
        Box(Modifier.padding(top = ChatReplyStyle.INSET_TOP)) { body() }
    }
}

/** 안 B 1:1 글 말풍선 — 보통 글 말풍선과 같은 바탕 · 모서리 · 안쪽(8/13/9)에 [ChatReplyInBubble]. */
@Composable
fun ChatReplyBubble(
    reply: ChatReplyTo,
    isMine: Boolean,
    background: Color,
    shape: androidx.compose.ui.graphics.Shape,
    onJump: (() -> Unit)?,
    onLongPress: (() -> Unit)?,
    modifier: Modifier = Modifier,
    tag: String? = null,
    body: @Composable () -> Unit,
) {
    Box(
        modifier.background(background, shape)
            .padding(start = ChatReplyStyle.INSET_SIDE, end = ChatReplyStyle.INSET_SIDE, top = ChatReplyStyle.INSET_TOP, bottom = ChatReplyStyle.INSET_BOTTOM),
    ) {
        ChatReplyInBubble(reply, isMine, onJump, onLongPress, tag, body)
    }
}

/** 이모티콘 · 사진 답장의 원글 판 — 말풍선 색 작은 판(안쪽 8/13/9)에 같은 머리. 그림 위 4 에 말풍선 쪽 끝으로 붙인다(부르는 쪽 Column). */
@Composable
fun ChatReplyMediaQuote(
    reply: ChatReplyTo,
    isMine: Boolean,
    shape: androidx.compose.ui.graphics.Shape,
    onJump: (() -> Unit)?,
    onLongPress: (() -> Unit)?,
    modifier: Modifier = Modifier,
) {
    ChatReplyQuoteHeader(
        reply, isMine, onJump, onLongPress,
        modifier
            .background(ChatReplyStyle.fill(isMine), shape)
            .padding(top = ChatReplyStyle.INSET_TOP, start = ChatReplyStyle.INSET_SIDE, end = ChatReplyStyle.INSET_SIDE, bottom = ChatReplyStyle.INSET_BOTTOM),
    )
}

/** 쓰기 칸 바로 위 띠(1:1 · 그룹 같은 모양) — 바탕 · 테두리 없음 · 왼쪽 안쪽 6. ✕ 는 띠만 내린다(쓰던 글은 그대로). */
@Composable
fun ChatReplyStrip(reply: ChatReplyTo, onCancel: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val footnote = MaterialTheme.typography.bodySmall
    Row(modifier.fillMaxWidth().padding(start = 6.dp).testTag(ChatReplyTags.STRIP), verticalAlignment = Alignment.CenterVertically) {
        Column(
            Modifier.weight(1f).clearAndSetSemantics { contentDescription = ChatReplyText.spoken(reply) },
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            Text(ChatReplyText.label(reply), style = footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.label, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(ChatReplyText.preview(reply), style = footnote.copy(fontWeight = FontWeight.Normal), color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.width(8.dp))
        Box(
            Modifier
                .size(width = 44.dp, height = 40.dp)
                .clickable(role = Role.Button, onClick = onCancel)
                .semantics { contentDescription = ChatReplyText.cancel; role = Role.Button }
                .testTag(ChatReplyTags.STRIP_CANCEL),
            contentAlignment = Alignment.Center,
        ) {
            AingIcon(sf("xmark", AppIcon.Close), null, size = 15.dp, tint = colors.label2)
        }
    }
}

/** 원글로 올라온 말풍선 줄을 약 1초 밝힌다(둘레 −6/−2 · 모서리 14 · 강조색 16%). 누름은 가로채지 않는다(그리기만). */
@Composable
fun Modifier.chatReplyHighlight(on: Boolean): Modifier {
    val alpha by animateFloatAsState(if (on) 1f else 0f, tween(300), label = "chat-reply-highlight")
    val tint = AingTheme.colors.accent.copy(alpha = ChatReplyStyle.HIGHLIGHT_ALPHA)
    return this.drawBehind {
        if (alpha <= 0f) return@drawBehind
        val dx = 6.dp.toPx()
        val dy = 2.dp.toPx()
        drawRoundRect(
            tint.copy(alpha = tint.alpha * alpha),
            topLeft = Offset(-dx, -dy),
            size = Size(size.width + dx * 2, size.height + dy * 2),
            cornerRadius = CornerRadius(14.dp.toPx()),
        )
    }
}
