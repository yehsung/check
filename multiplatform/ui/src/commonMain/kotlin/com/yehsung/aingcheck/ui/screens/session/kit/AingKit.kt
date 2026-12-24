// 원본: Sources/CheckMobileKit/Components/MobileComponents.swift @ 3bd04bd (AingCard · InlineNotice · RetryButton · LoadFailureRow · LoadingRow · EmptyStateView)
// 원본: Sources/CheckMobileKit/Session/MobileSessionViews.swift @ 3bd04bd (MobileCenteredScreen · MobileBrandHeader · MobileLoginMetrics)
//
// 폰 화면 공용 부품(세션·지금·메시지 화면이 같이 쓴다 — W3-a). iOS 의 `Components/*`(기반 공용 부품)는 W1-e 디자인 시스템이 브랜드 부품만
// 옮겼고, 줄·단추·안내 같은 뼈대는 화면 갈래 몫으로 남았다. 여기 한 벌로 두고 W3-b·W4 가 쓰면 조정자가 ui/components 로 올린다(c-fold 후보).
//
// 색은 언제나 AingTheme.colors(iOS 토큰)·MaterialTheme(아잉 색 체계)에서 받는다 — 리터럴 금지(D5 의 정신, ui 는 팔레트 계약이 잰다).
// 불투명도에 이징을 쓰지 않는다(D2): 이 파일에는 흐려짐 애니메이션이 없다.
package com.yehsung.aingcheck.ui.screens.session.kit

import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.delay
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.remember
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.ui.components.CharacterArt
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.CharacterPortrait
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.NoticeTone
import com.yehsung.aingcheck.ui.components.kit.AingButton as KitButton
import com.yehsung.aingcheck.ui.components.kit.AingCard as KitCard
import com.yehsung.aingcheck.ui.components.kit.EmptyState as KitEmptyState
import com.yehsung.aingcheck.ui.components.kit.GroupRow as KitGroupRow
import com.yehsung.aingcheck.ui.components.kit.InlineNotice as KitInlineNotice
import com.yehsung.aingcheck.ui.components.kit.InsetGroup as KitInsetGroup
import com.yehsung.aingcheck.ui.components.kit.LoadFailureRow as KitLoadFailureRow
import com.yehsung.aingcheck.ui.components.kit.LoadingRow as KitLoadingRow
import com.yehsung.aingcheck.ui.components.kit.SectionHeader as KitSectionHeader
import com.yehsung.aingcheck.ui.components.kit.SheetHeader as KitSheetHeader
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.icons.SfSymbols
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import androidx.compose.ui.unit.sp

/** SF 기호 이름 → 기호(대응표 SfSymbols). 표에 없으면 [fallback] — 화면이 빈 칸이 되지 않게. */
fun sf(name: String, fallback: AppIcon = AppIcon.Info): AppIcon = SfSymbols.toAppIcon[name] ?: fallback

/**
 * 시각에 따라 다시 그리는 자리(1초 타이머 · 상대 시각)를 켤지. 앱은 켬, 스냅숏 시험은 끈다 — 무한 타이머가 있으면 Compose 시험의 '쉼'이
 * 오지 않는다(시험이 시계를 멈춘 값으로 그린다).
 */
val LocalScreenTicking = staticCompositionLocalOf { true }

/** 카드 한 장 — 새 키트 [Kit.AingCard] 대리(새 디자인 0단계: 반지름 24 · 테 · 위 빛). */
@Deprecated("새 키트 components.kit.AingCard 로 옮긴다(COMPONENTS §5)", ReplaceWith("AingCard(modifier, padding = padding, content = content)", "com.yehsung.aingcheck.ui.components.kit.AingCard"))
@Composable
fun AingCard(
    modifier: Modifier = Modifier,
    padding: Dp = AingDimens.cardPadding,
    content: @Composable ColumnScope.() -> Unit,
) = KitCard(modifier, padding = padding, content = content)

/** 인셋 그룹(줄 묶음 카드) — 새 키트 대리. 줄은 [GroupRow] 로 쌓는다. */
@Deprecated("새 키트 components.kit.InsetGroup 로 옮긴다(COMPONENTS §5)", ReplaceWith("InsetGroup(modifier, content)", "com.yehsung.aingcheck.ui.components.kit.InsetGroup"))
@Composable
fun InsetGroup(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = KitInsetGroup(modifier, content)

/** 그룹 한 줄 — 새 키트 대리. [dividerInset] 이 null 이 아니면 아래에 그만큼 들인 구분선을 긋는다(마지막 줄은 null). */
@Deprecated("새 키트 components.kit.GroupRow 로 옮긴다(COMPONENTS §5)", ReplaceWith("GroupRow(modifier, dividerInset = dividerInset, minHeight = minHeight, content = content)", "com.yehsung.aingcheck.ui.components.kit.GroupRow"))
@Composable
fun GroupRow(
    modifier: Modifier = Modifier,
    dividerInset: Dp? = AingDimens.cardPadding,
    minHeight: Dp = AingDimens.rowHeight,
    content: @Composable RowScope.() -> Unit,
) = KitGroupRow(modifier, dividerInset = dividerInset, minHeight = minHeight, content = content)

/** 안내 한 줄의 뜻(색·기호). */
enum class NoticeKind { Info, Warning, Error }

/** 안내 한 줄 — 새 키트 [KitInlineNotice] 대리(바탕 없는 한 줄 · 기호만 뜻 색). 시험 표식 [KitTags.NOTICE] 는 그대로. */
@Deprecated("새 키트 components.kit.InlineNotice 로 옮긴다(COMPONENTS §5)", ReplaceWith("InlineNotice(text, modifier, tone)", "com.yehsung.aingcheck.ui.components.kit.InlineNotice"))
@Composable
fun InlineNotice(text: String, kind: NoticeKind = NoticeKind.Info, modifier: Modifier = Modifier) {
    KitInlineNotice(
        text,
        modifier.testTag(KitTags.NOTICE),
        tone = when (kind) {
            NoticeKind.Info -> NoticeTone.Info
            NoticeKind.Warning -> NoticeTone.Warning
            NoticeKind.Error -> NoticeTone.Error
        },
        textStyle = AingType.type13.noticeLineBreak(),
    )
}

/**
 * 안내 글자의 줄바꿈(검토 F4): 안드로이드는 한글 어절 단위 — 기본값은 음절 사이에서 꺾여 "…맥에서 집중 / 을 끄면…"이 된다
 * (아이폰 InlineNotice 는 어절 단위로 꺾는다). 데스크톱은 손대지 않는다(Windows v1 동결).
 */
internal expect fun androidx.compose.ui.text.TextStyle.noticeLineBreak(): androidx.compose.ui.text.TextStyle

enum class AingButtonKind { Filled, Gray, Plain, Destructive, Tinted }

/** 보이는 높이(새 키트 [ButtonSize]): sm 30 · md 44 · lg 50. 누르는 칸은 언제나 44 이상이다. */
enum class AingButtonSize(val height: Dp) { Sm(30.dp), Md(44.dp), Lg(50.dp) }

/** 옛 종류 → 새 키트 종류(채움 = primary · 회색 = secondary). */
fun AingButtonKind.kit(): ButtonKind = when (this) {
    AingButtonKind.Filled -> ButtonKind.Primary
    AingButtonKind.Gray -> ButtonKind.Secondary
    AingButtonKind.Plain -> ButtonKind.Plain
    AingButtonKind.Destructive -> ButtonKind.Destructive
    AingButtonKind.Tinted -> ButtonKind.Tinted
}

/** 옛 크기 → 새 키트 크기. */
fun AingButtonSize.kit(): ButtonSize = when (this) {
    AingButtonSize.Sm -> ButtonSize.Sm
    AingButtonSize.Md -> ButtonSize.Md
    AingButtonSize.Lg -> ButtonSize.Lg
}

/** 단추 — 새 키트 [KitButton] 대리. [isBusy] 면 글자 앞에 작은 돌림표를 세우고 누름을 막는다. */
@Deprecated("새 키트 components.kit.AingButton 로 옮긴다(COMPONENTS §5)", ReplaceWith("AingButton(text, onClick, modifier, kind.kit(), size.kit(), fillsWidth, enabled, isBusy, icon)", "com.yehsung.aingcheck.ui.components.kit.AingButton"))
@Composable
fun AingButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    kind: AingButtonKind = AingButtonKind.Filled,
    size: AingButtonSize = AingButtonSize.Md,
    fillsWidth: Boolean = false,
    enabled: Boolean = true,
    isBusy: Boolean = false,
    icon: AppIcon? = null,
) = KitButton(text, onClick, modifier, kind = kind.kit(), size = size.kit(), fillsWidth = fillsWidth, enabled = enabled, isBusy = isBusy, icon = icon)

/** "불러오는 중…" 한 줄 — 새 키트 대리. */
@Deprecated("새 키트 components.kit.LoadingRow 로 옮긴다(COMPONENTS §5)", ReplaceWith("LoadingRow(text, modifier)", "com.yehsung.aingcheck.ui.components.kit.LoadingRow"))
@Composable
fun LoadingRow(text: String = MobileLoadText.retrying, modifier: Modifier = Modifier) = KitLoadingRow(text, modifier)

/** 불러오지 못한 자리: 경고 한 줄 + [다시 시도](없으면 글자만) — 새 키트 대리. 다시 시도 중이면 단추 글이 '다시 시도 중…'. */
@Deprecated("새 키트 components.kit.LoadFailureRow 로 옮긴다(COMPONENTS §5)", ReplaceWith("LoadFailureRow(text, retry, modifier, isRetrying)", "com.yehsung.aingcheck.ui.components.kit.LoadFailureRow"))
@Composable
fun LoadFailureRow(text: String, isRetrying: Boolean = false, retry: (() -> Unit)?, modifier: Modifier = Modifier) =
    KitLoadFailureRow(text, retry, modifier, isRetrying = isRetrying, retryLabel = if (isRetrying) MobileLoadText.retrying else MobileLoadText.retry)

/** 빈 상태(기호 · 제목 · 설명 · 선택 단추) — 새 키트 [KitEmptyState] 대리. */
@Deprecated("새 키트 components.kit.EmptyState 로 옮긴다(COMPONENTS §5)", ReplaceWith("EmptyState(message ?: \"\", modifier, icon = icon, title = title, actionLabel = actionTitle, action = action)", "com.yehsung.aingcheck.ui.components.kit.EmptyState"))
@Composable
fun EmptyStateView(
    icon: AppIcon,
    title: String,
    message: String? = null,
    actionTitle: String? = null,
    action: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) = KitEmptyState(message ?: "", modifier, icon = icon, title = title, actionLabel = actionTitle, action = action)

/** 시트 머리: 왼쪽 ✕(닫는 길 하나) · 가운데 제목 — 새 키트 대리. ✕ 의 시험 표식 [KitTags.SHEET_CLOSE] 는 그대로. */
@Deprecated("새 키트 components.kit.SheetHeader 로 옮긴다(COMPONENTS §5)", ReplaceWith("SheetHeader(title, onClose, closeLabel = closeLabel, closeEnabled = enabled)", "com.yehsung.aingcheck.ui.components.kit.SheetHeader"))
@Composable
fun SheetHeader(title: String, onClose: () -> Unit, closeLabel: String = "닫기", enabled: Boolean = true, liquid: Boolean = false) =
    KitSheetHeader(title, onClose, closeLabel = closeLabel, closeEnabled = enabled, closeModifier = Modifier.testTag(KitTags.SHEET_CLOSE), liquid = liquid)

/** 목록 절 머리 — 새 키트 [KitSectionHeader] 대리(13/600 label2 · 글 시작 = 화면 20). 화면 가장자리에 바로 놓이는 자리라 옆 여백 16 을 더한다. */
@Deprecated("새 키트 components.kit.SectionHeader 로 옮긴다(COMPONENTS §5)", ReplaceWith("SectionHeader(title, modifier, trailingText = trailing)", "com.yehsung.aingcheck.ui.components.kit.SectionHeader"))
@Composable
fun SectionHeader(title: String, trailing: String? = null, modifier: Modifier = Modifier) =
    KitSectionHeader(title, modifier.padding(horizontal = AingDimens.sideMargin), trailingText = trailing)

/**
 * 화면 높이 안에서 가운데로 모으고(짧은 화면의 아래 절반이 비지 않게), 넘치면 스크롤한다. [footer] 는 맨 아래에 붙는다.
 * 폭은 520 상한(sw600dp 에서 입력 줄이 화면 폭으로 늘어나지 않게 — iOS `MobileCenteredScreen` 과 같은 값).
 */
@Composable
fun CenteredScreen(
    modifier: Modifier = Modifier,
    footer: @Composable ColumnScope.() -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    val scroll = rememberScrollState()
    val primary = remember { CenteredPrimary() }
    BringPrimaryAboveKeyboard(scroll, primary)
    // 〔판 20〕 자판이 올라오면 화면이 그 위까지만 쓴다 — 전에는 [시작하기] · [로그인]이 자판 뒤에 가렸다.
    // 시스템 막대 자리도 비운다 — 전에는 아래 세 단추(뒤로 · 홈 · 최근)를 쓰는 폰에서 맨 아래 [비밀번호를 잊었어요]가 막대 밑에 깔려 누르면 홈으로 나갔다.
    BoxWithConstraints(modifier.fillMaxSize().background(AingTheme.colors.background).systemBarsPadding().imePadding()) {
        val viewport = maxHeight
        CompositionLocalProvider(LocalCenteredPrimary provides primary) { Column(
            Modifier.fillMaxSize().verticalScroll(scroll),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(
                Modifier
                    .widthIn(max = 520.dp)
                    .fillMaxWidth()
                    .heightIn(min = viewport)
                    .padding(horizontal = AingDimens.sideMargin)
                    .padding(bottom = AingDimens.space4),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Spacer(Modifier.weight(1f).heightIn(min = AingDimens.space6))
                content()
                Spacer(Modifier.weight(1f).heightIn(min = AingDimens.space6))
                footer()
            }
        } }
    }
}

/** 다음에 누를 단추의 자리([centeredPrimary] 가 단다). */
private class CenteredPrimary {
    val requester = BringIntoViewRequester()
    var size = IntSize.Zero
}

private val LocalCenteredPrimary = staticCompositionLocalOf<CenteredPrimary?> { null }

/** 〔판 20〕 [CenteredScreen] 에서 다음에 누를 단추 — 자판이 올라오면 이 단추가 자판 바로 위에 선다(아이폰 `MobileCenteredPrimary`). */
@Composable
internal fun Modifier.centeredPrimary(): Modifier {
    val primary = LocalCenteredPrimary.current ?: return this
    return this.bringIntoViewRequester(primary.requester).onSizeChanged { primary.size = it }
}

/** 자판이 다 올라온 뒤, 그리고 자판이 떠 있는 동안 내용 높이가 바뀔 때(까닭 한 줄이 생김) 단추를 보이는 자리로 올린다. */
@Composable
private fun BringPrimaryAboveKeyboard(scroll: ScrollState, primary: CenteredPrimary) {
    val ime = WindowInsets.ime
    val density = LocalDensity.current
    LaunchedEffect(scroll, primary, density) {
        snapshotFlow { ime.getBottom(density) to scroll.maxValue }.collectLatest { (keyboard, _) ->
            if (keyboard <= 0) return@collectLatest
            delay(KEYBOARD_SETTLE_MILLIS)
            // 단추 아래로 12 를 더 보이게 — 자판에 딱 붙지 않는다.
            val below = with(density) { AingDimens.space3.toPx() }
            if (primary.size != IntSize.Zero) primary.requester.bringIntoView(Rect(0f, 0f, primary.size.width.toFloat(), primary.size.height + below))
        }
    }
}

/** 자판이 움직이는 동안은 매 프레임 높이가 바뀐다 — 이만큼 멈춰 있으면 다 올라온 것. */
const val KEYBOARD_SETTLE_MILLIS = 80L

/** 폰 BrandHeader 제목 — 28 / 700(아이폰 scaledFont 28 bold). 줄 간격 · 자간은 이웃 단계(26/32 · −0.02em)를 따른다. */
private val BRAND_TITLE_PHONE: androidx.compose.ui.text.TextStyle
    @Composable @androidx.compose.runtime.ReadOnlyComposable
    get() = MaterialTheme.typography.headlineMedium.copy(fontSize = 28.sp, lineHeight = 34.sp, fontWeight = FontWeight.Bold)

/** 로그인 계열 화면의 머리: 아잉(표정 = 상태) · 큰 제목 · 설명. 아잉 그림은 104(원본 192px — 크게 키우면 흐려진다). */
@Composable
fun BrandHeader(mood: CharacterMood, title: String, message: String?, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val art = rememberPortrait(BRAND_CHARACTER, mood.expression)
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
        CharacterPortrait(art = art, mood = mood, size = BRAND_ART, framed = false)
        // 〔새 디자인 4단계 · §9 BrandHeader〕 폰: 제목 28 / 700 가운데 · 한 줄 13 label2(옛 32 · 15). Windows 는 옛 모양.
        val phone = com.yehsung.aingcheck.ui.components.kit.LocalPhoneDesign.current
        Text(title, style = if (phone) BRAND_TITLE_PHONE else MaterialTheme.typography.headlineLarge, color = colors.label, textAlign = TextAlign.Center,
            modifier = Modifier.semantics { heading() })
        if (message != null) Text(message, style = if (phone) com.yehsung.aingcheck.ui.theme.AingType.type13 else MaterialTheme.typography.bodyMedium, color = colors.label2, textAlign = TextAlign.Center)
    }
}

/** 로그인 단추(채움 50 · 캡슐 · 시작 그라디언트 — 로그인 전용). 글자는 브랜드 남색(흰 글자는 그라디언트 위 2:1 안팎). */
@Composable
fun StartGradientButton(text: String, onClick: () -> Unit, enabled: Boolean, isBusy: Boolean, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Box(
        modifier
            .fillMaxWidth()
            .heightIn(min = 50.dp)
            .alpha(if (enabled) 1f else 0.6f)
            .background(Brush.horizontalGradient(colors.startStops), CircleShape)
            .clickable(enabled = enabled && !isBusy, role = Role.Button, onClick = onClick)
            .padding(horizontal = 22.dp, vertical = 4.dp)
            .testTag(KitTags.START_BUTTON),
        contentAlignment = Alignment.Center,
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            if (isBusy) CircularProgressIndicator(Modifier.size(16.dp), color = colors.brandNavy, strokeWidth = 2.dp)
            Text(text, style = MaterialTheme.typography.titleSmall, color = colors.brandNavy)
        }
    }
}

/** 화면 바깥 여백이 있는 단(카드·그룹을 담는 세로 단 — 화면 좌우 16). */
@Composable
fun ScreenColumn(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth().padding(horizontal = AingDimens.sideMargin), verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing), content = content)
}

/** 화면 폭 상한(sw600dp 에서 한 단이 지나치게 넓어지지 않게 — 읽는 폭 600). 가운데 정렬. */
@Composable
fun ReadableWidth(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Box(modifier.fillMaxWidth(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = READABLE_WIDTH).fillMaxWidth(), content = content)
    }
}

/** 단의 위아래 기본 여백. */
val ScreenPadding = PaddingValues(top = AingDimens.space2, bottom = AingDimens.space6)

private const val BRAND_CHARACTER = "aing"
private val BRAND_ART = 104.dp
val READABLE_WIDTH = 600.dp

/** 부품 시험 표식(계측·스냅숏이 찾는다). */
object KitTags {
    const val NOTICE = "kit-notice"
    const val SHEET_CLOSE = "kit-sheet-close"
    const val START_BUTTON = "kit-start-button"
}

/** 브랜드 아잉 초상의 그림 경로(시험이 원본 파일과 대조한다). */
fun brandPortraitPath(mood: CharacterMood): String = CharacterArt.portraitPath(BRAND_CHARACTER, mood.expression)

/** 숨는 칸(높이 0) — 자리만 맞춘다. */
@Composable
fun HSpace(width: Dp) = Spacer(Modifier.width(width))

/** 얇은 선 테두리(입력칸 · 확성기 글 칸). */
fun Modifier.hairlineBorder(color: Color, radius: Dp, width: Dp = AingDimens.hairline): Modifier =
    border(width, color, RoundedCornerShape(radius))
