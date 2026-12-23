// 원본: 아이폰 Sources/CheckMobileKit/Messages/Pics1218PressOverlay.swift(덮개 · 위치 규칙) · 그림 phone-1020/pics-1218/png/a06v3-* · a06-* ·
//       정본 phone-1020/pics-1218/HANDOFF-pics-1218.md 'A06 · 말풍선 꾹 누르기(새 메뉴)' 절.
// 〔판 16 다음 · 미룬 A06 둘째 판 · 대표 #d_hSyK06x0Zqj9 "말풍선을 꾹 누르면 그 말풍선 자체가 반응하면서 항목들이 뜨게, 인스타처럼"〕
//
// 1:1 대화 · 그룹 대화방이 같은 부품을 쓴다. 폰 조립만 [ChatPressState] 를 넘긴다 — Windows(동결)는 null 이라 예전 길게 누르기(글 고르기 · 작은 메뉴) 그대로.
//  · 길게 누르면 글 고르기(파란 선택 · 손잡이 · 시스템 글 도구 막대)는 쓰지 않는다. [복사]는 말풍선 글 전체(지금 '복사' 규칙 그대로).
//  · 뒤: 대화 화면 전체(머리 · 입력줄까지)를 흐리게 하고 테마 유리색 55% 막을 덮는다(두 모드는 색만 다르다). 빈 곳을 누르면 닫힌다('닫기').
//  · 누른 말풍선: 제자리에서 1.04배(말풍선 쪽 끝 기준)로 커지며 그림자로 떠오른다 · 열릴 때 가벼운 햅틱. 얼굴 · 이름 · 시각 · 반응 알약은 같이 뜨지 않는다.
//  · 위: 반응 막대(앱 반응 여섯 칸 고르개 그대로 · 둥근 알약). 반응을 달 수 없는 글이면 막대 없음.
//  · 아래: 메뉴 카드(폭 228 · 반경 22) — 맨 위 보낸 때('오늘 13:52') · 줄(높이 46 · 그림 18 · 글 16 · 사이 14).
//    줄 차례: (답장 — 셋째 판 자리 · 아직 비움) 복사 · 번역 · 신고 · 가리기 · 차단 · 지우기(맨 아래). 줄을 누르면 덮개를 닫고 그 일을 한다.
//  · 위치: 막대 · 카드는 말풍선 쪽 끝에 맞추고 좌우 12 안으로 자른다. 위 · 아래가 화면(안전 영역 − 12)을 넘으면 셋을 함께 안쪽으로 민다([ChatPressPlacement]).
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.text.ChatPressText
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.math.roundToInt

/** 카드 한 줄. [symbol] 은 아이폰 SF 이름(대응표 SfSymbols) · [icon] 은 대응이 없을 때의 그림. */
class ChatPressItem(
    val title: String,
    val symbol: String,
    val icon: AppIcon,
    val tag: String,
    val destructive: Boolean = false,
    val action: () -> Unit,
)

/**
 * 길게 누른 말풍선 하나. [bounds] 는 창 좌표(px) — 말풍선 칸만(얼굴 · 이름 · 시각 · 반응 알약 빼고).
 * [onReact] 가 null 이면 반응 막대가 없다(달 수 없는 글). [translateText] 가 null 이면 [번역] 줄이 없다(이모티콘 · 사진 · 기기 번역 없음).
 * [liftShape] 는 떠오른 말풍선의 그림자 모양(null = 그림자 없음 — 이모티콘 그림).
 */
class ChatPressTarget(
    val key: String,
    val bounds: Rect,
    val isMine: Boolean,
    val timeLine: String,
    val owner: String,
    val reactionMine: String?,
    val onReact: ((String) -> Unit)?,
    val items: List<ChatPressItem>,
    val translateText: String?,
    val liftShape: Shape?,
    val bubble: @Composable () -> Unit,
)

/**
 * 대화 화면 하나의 길게 누르기 덮개 상태. 폰 조립(안드로이드 껍데기)이 만들어 넘긴다 — 시스템 뒤로 가기([isOpen] 이면 [close])와
 * 기기 번역([translator] — 기기에 번역 앱이 없으면 null → [번역] 줄 없음)은 껍데기 몫이다.
 */
@Stable
class ChatPressState(val translator: ((String) -> Unit)? = null) {
    var target: ChatPressTarget? by mutableStateOf(null)
        private set
    val isOpen: Boolean get() = target != null

    fun open(target: ChatPressTarget) {
        this.target = target
    }

    fun close() {
        target = null
    }
}

@Composable
fun rememberChatPressState(translator: ((String) -> Unit)? = null): ChatPressState = remember(translator) { ChatPressState(translator) }

/** 대화 화면 안의 말풍선이 덮개를 찾는 자리. null 이면 예전 길게 누르기(Windows · 시험의 옛 장면). */
val LocalChatPress = staticCompositionLocalOf<ChatPressState?> { null }

/** 말풍선 칸의 창 좌표를 재 두는 그릇(다시 그리기 없이 — 길게 누를 때만 읽는다). */
class ChatPressBounds {
    var rect: Rect = Rect.Zero
}

object ChatPressTags {
    const val SCRIM = "chat-press-scrim"
    const val CARD = "chat-press-card"
    const val BAR = "chat-press-bar"
    const val REPLY = "chat-press-reply"
    const val COPY = "chat-press-copy"
    const val TRANSLATE = "chat-press-translate"
    const val REPORT = "chat-press-report"
    const val HIDE = "chat-press-hide"
    const val UNHIDE = "chat-press-unhide"
    const val BLOCK = "chat-press-block"
    const val DELETE = "chat-press-delete"
}

/** 위치 규칙(아이폰 Pics1218PressOverlay.alignedCenter · shift 와 같은 셈). 모든 값은 px. */
object ChatPressPlacement {
    class Result(val shiftY: Float, val barX: Float, val cardX: Float)

    /** 막대 · 카드의 왼쪽 x — 말풍선 쪽 끝(내 글 오른쪽 · 받은 글 왼쪽)에 맞추고 좌우 [margin] 안으로 자른다. */
    fun alignedLeft(width: Float, bubble: Rect, isMine: Boolean, screenWidth: Float, margin: Float): Float {
        val leading = if (isMine) bubble.right - width else bubble.left
        return leading.coerceAtMost(screenWidth - margin - width).coerceAtLeast(margin)
    }

    /** 위(막대) · 아래(카드) 끝이 화면(안전 영역 − [margin])을 넘으면 함께 미는 양(음수 = 위로). 아래를 먼저 맞추고, 그래도 위가 넘치면 위를 맞춘다. */
    fun shift(top: Float, bottom: Float, height: Float, safeTop: Float, safeBottom: Float, margin: Float): Float {
        var shift = 0f
        val floor = height - safeBottom - margin
        if (bottom > floor) shift = floor - bottom
        val ceiling = safeTop + margin
        if (top + shift < ceiling) shift = ceiling - top
        return shift
    }

    fun place(
        bubble: Rect, isMine: Boolean, barWidth: Float?, barHeight: Float, cardWidth: Float, cardHeight: Float,
        screenWidth: Float, screenHeight: Float, safeTop: Float, safeBottom: Float, margin: Float, gap: Float,
    ): Result {
        val barSpace = if (barWidth == null) 0f else barHeight + gap
        val shift = shift(bubble.top - barSpace, bubble.bottom + gap + cardHeight, screenHeight, safeTop, safeBottom, margin)
        return Result(
            shiftY = shift,
            barX = barWidth?.let { alignedLeft(it, bubble, isMine, screenWidth, margin) } ?: 0f,
            cardX = alignedLeft(cardWidth, bubble, isMine, screenWidth, margin),
        )
    }
}

private val CARD_WIDTH = 228.dp
private val CARD_RADIUS = 22.dp
private val ROW_HEIGHT = 46.dp
private val TIME_HEIGHT = 34.dp
private val EDGE_MARGIN = 12.dp
private val GAP = 8.dp
private const val LIFT_SCALE = 1.04f
private const val SCRIM_ALPHA = 0.55f

/**
 * 대화 화면 뿌리 — [state] 가 있으면 말풍선들에 [LocalChatPress] 를 주고, 열렸을 때 내용 전체를 흐리게 한 뒤 덮개를 그린다.
 * [state] 가 null 이면 [content] 만 그린다(Windows · 예전 길게 누르기).
 */
@Composable
fun ChatPressHost(state: ChatPressState?, content: @Composable () -> Unit) {
    if (state == null) {
        content()
        return
    }
    var origin by remember { mutableStateOf(Offset.Zero) }
    val target = state.target
    val blur by animateDpAsState(if (target != null) 16.dp else 0.dp, label = "chat-press-blur")
    CompositionLocalProvider(LocalChatPress provides state) {
        Box(Modifier.onGloballyPositioned { origin = it.positionInWindow() }) {
            Box(if (blur > 0.dp) Modifier.blur(blur) else Modifier) { content() }
            if (target != null) ChatPressOverlay(target, origin, state, Modifier.matchParentSize())
        }
    }
}

@Composable
private fun ChatPressOverlay(target: ChatPressTarget, origin: Offset, state: ChatPressState, modifier: Modifier) {
    val colors = AingTheme.colors
    val haptic = LocalHapticFeedback.current
    var lifted by remember(target.key) { mutableStateOf(false) }
    LaunchedEffect(target.key) {
        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
        lifted = true
    }
    val scale by animateFloatAsState(
        if (lifted) LIFT_SCALE else 1f,
        spring(dampingRatio = 0.7f, stiffness = Spring.StiffnessMediumLow),
        label = "chat-press-lift",
    )
    val density = LocalDensity.current
    val safe = WindowInsets.safeDrawing
    val bubble = target.bounds.translate(-origin.x, -origin.y)
    val rows = buildList {
        addAll(target.items)
        val translator = state.translator
        if (target.translateText != null && translator != null) {
            val at = target.items.indexOfFirst { it.tag == ChatPressTags.COPY }.let { if (it < 0) 0 else it + 1 }
            add(at, ChatPressItem(ChatPressText.translate, "translate", AppIcon.Translate, ChatPressTags.TRANSLATE) { translator(target.translateText) })
        }
    }
    Box(modifier) {
        Box(
            Modifier
                .fillMaxSize()
                .background(colors.glass.copy(alpha = SCRIM_ALPHA))
                .pointerInput(state) { detectTapGestures { state.close() } }
                .semantics {
                    contentDescription = ChatPressText.close
                    role = Role.Button
                    onClick { state.close(); true }
                }
                .testTag(ChatPressTags.SCRIM),
        )
        Layout(
            contents = listOf(
                {
                    val react = target.onReact
                    if (react != null) {
                        ChatReactionPickerRow(
                            target.owner, target.reactionMine,
                            onPick = { key -> state.close(); react(key) },
                            Modifier
                                .shadow(14.dp, CircleShape, ambientColor = Color.Black.copy(alpha = 0.18f), spotColor = Color.Black.copy(alpha = 0.18f))
                                .background(colors.surface, CircleShape)
                                .glassEdge(CircleShape)
                                .testTag(ChatPressTags.BAR),
                        )
                    }
                },
                {
                    // 떠오른 말풍선(복제) — 누름은 막고(아무 일 없이) 빈 곳 누르기처럼 닫는다.
                    Box {
                        target.bubble()
                        Box(Modifier.matchParentSize().pointerInput(state) { detectTapGestures { state.close() } })
                    }
                },
                { ChatPressCard(target.timeLine, rows, state) },
            ),
        ) { (bars, bubbles, cards), constraints ->
            val loose = constraints.copy(minWidth = 0, minHeight = 0)
            val bar = bars.firstOrNull()?.measure(loose)
            val bubblePlaceable = bubbles.first().measure(
                Constraints.fixed(bubble.width.roundToInt().coerceAtLeast(0), bubble.height.roundToInt().coerceAtLeast(0)),
            )
            val card = cards.first().measure(loose)
            val margin = EDGE_MARGIN.toPx()
            val placed = ChatPressPlacement.place(
                bubble = bubble, isMine = target.isMine,
                barWidth = bar?.width?.toFloat(), barHeight = (bar?.height ?: 0).toFloat(),
                cardWidth = card.width.toFloat(), cardHeight = card.height.toFloat(),
                screenWidth = constraints.maxWidth.toFloat(), screenHeight = constraints.maxHeight.toFloat(),
                safeTop = safe.getTop(density).toFloat(), safeBottom = safe.getBottom(density).toFloat(),
                margin = margin, gap = GAP.toPx(),
            )
            val gap = GAP.toPx()
            layout(constraints.maxWidth, constraints.maxHeight) {
                bar?.place(placed.barX.roundToInt(), (bubble.top + placed.shiftY - gap - bar.height).roundToInt())
                bubblePlaceable.placeWithLayer(bubble.left.roundToInt(), (bubble.top + placed.shiftY).roundToInt()) {
                    scaleX = scale
                    scaleY = scale
                    transformOrigin = TransformOrigin(if (target.isMine) 1f else 0f, 0.5f)
                    val shape = target.liftShape
                    if (shape != null) {
                        this.shape = shape
                        shadowElevation = if (scale > 1f) 12.dp.toPx() * ((scale - 1f) / (LIFT_SCALE - 1f)).coerceIn(0f, 1f) else 0f
                    }
                }
                card.place(placed.cardX.roundToInt(), (bubble.bottom + placed.shiftY + gap).roundToInt())
            }
        }
    }
}

@Composable
private fun ChatPressCard(timeLine: String, rows: List<ChatPressItem>, state: ChatPressState) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(CARD_RADIUS)
    Column(
        Modifier
            .width(CARD_WIDTH)
            .shadow(16.dp, shape, ambientColor = Color.Black.copy(alpha = 0.18f), spotColor = Color.Black.copy(alpha = 0.18f))
            .background(colors.surface, shape)
            .glassEdge(shape)
            .padding(bottom = 6.dp)
            .testTag(ChatPressTags.CARD),
    ) {
        Box(Modifier.fillMaxWidth().height(TIME_HEIGHT).padding(start = 16.dp, end = 16.dp, bottom = 2.dp), contentAlignment = Alignment.BottomStart) {
            Text(timeLine, style = MaterialTheme.typography.labelSmall.copy(fontSize = 12.sp, lineHeight = 16.sp), color = colors.label2, maxLines = 1)
        }
        for (item in rows) {
            val tint = if (item.destructive) colors.danger else colors.label
            Row(
                Modifier
                    .fillMaxWidth()
                    .height(ROW_HEIGHT)
                    .clickable(role = Role.Button) {
                        state.close()
                        item.action()
                    }
                    .padding(horizontal = 16.dp)
                    .testTag(item.tag),
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.width(24.dp), contentAlignment = Alignment.Center) {
                    AingIcon(com.yehsung.aingcheck.ui.screens.session.kit.sf(item.symbol, item.icon), null, size = 18.dp, tint = tint)
                }
                Text(item.title, style = MaterialTheme.typography.bodyLarge.copy(fontSize = 16.sp, lineHeight = 21.sp), color = tint, maxLines = 1)
            }
        }
    }
}
