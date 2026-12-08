// 원본: Sources/CheckMobileKit/Components/AingButtons.swift @ 3bd04bd (AingButtonStyle · AingButtonMetrics — 크기 50·40·30, 좌우 22·18·13, 누름 44)
// 원본: Sources/CheckMobileKit/Components/MobileComponents.swift @ 3bd04bd (AingCard · InlineNotice · LoadFailureRow · LoadingRow)
// 원본: Sources/CheckMobileKit/Components/InsetGroup.swift @ 3bd04bd (InsetGroup · GroupRow · SectionHeader · ProgressBar)
// 원본: Sources/CheckMobileKit/Components/SheetChrome.swift @ 3bd04bd (SheetHeader)
//
// 상점 · 뽑기 · 미션 · 이번 주 근무 화면이 같이 쓰는 작은 부품(이 갈래 안 — ui/components 는 조정자 몫이라 여기 둔다).
// 화면 갈래(W3-b)에도 같은 부품이 생길 수 있다 — 두 벌이면 다음 접기(c-fold)에서 ui/components 로 모은다(보고에 적는다).
// 색은 AingTheme.colors(iOS 토큰), 단추 골격은 iOS 크기 그대로. 글자는 M3 역할(Pretendard)에 iOS 스타일을 앉힌 것.
package com.yehsung.aingcheck.ui.shop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.components.kit.BarStyle
import com.yehsung.aingcheck.ui.components.kit.ButtonKind
import com.yehsung.aingcheck.ui.components.kit.ButtonSize
import com.yehsung.aingcheck.ui.components.kit.NoticeTone
import com.yehsung.aingcheck.ui.components.kit.AingButton as KitButton
import com.yehsung.aingcheck.ui.components.kit.AingButtonFrame as KitButtonFrame
import com.yehsung.aingcheck.ui.components.kit.AingCard as KitCard
import com.yehsung.aingcheck.ui.components.kit.GroupRow as KitGroupRow
import com.yehsung.aingcheck.ui.components.kit.InlineNotice as KitInlineNotice
import com.yehsung.aingcheck.ui.components.kit.InsetGroup as KitInsetGroup
import com.yehsung.aingcheck.ui.components.kit.LoadFailureRow as KitLoadFailureRow
import com.yehsung.aingcheck.ui.components.kit.LoadingRow as KitLoadingRow
import com.yehsung.aingcheck.ui.components.kit.ProgressBar as KitProgressBar
import com.yehsung.aingcheck.ui.components.kit.SectionHeader as KitSectionHeader
import com.yehsung.aingcheck.ui.components.kit.SheetHeader as KitSheetHeader
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** iOS 글자 스타일 → M3 역할(AingTypeScale 표). */
object MeType {
    val headline: TextStyle @Composable get() = MaterialTheme.typography.titleMedium
    val body: TextStyle @Composable get() = MaterialTheme.typography.bodyLarge
    val callout: TextStyle @Composable get() = MaterialTheme.typography.titleSmall.copy(fontWeight = FontWeight.Normal)
    val rowTitle: TextStyle @Composable get() = MaterialTheme.typography.titleSmall
    val subheadline: TextStyle @Composable get() = MaterialTheme.typography.bodyMedium
    val footnote: TextStyle @Composable get() = MaterialTheme.typography.bodySmall
    val caption: TextStyle @Composable get() = MaterialTheme.typography.labelMedium.copy(fontWeight = FontWeight.Normal)
    val caption2: TextStyle @Composable get() = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Normal)
    val title2: TextStyle @Composable get() = MaterialTheme.typography.headlineSmall
    val title3: TextStyle @Composable get() = MaterialTheme.typography.titleLarge

    /** 숫자(고정폭 숫자 — iOS monospacedDigit). */
    fun TextStyle.digits(): TextStyle = copy(fontFeatureSettings = "tnum")
    fun TextStyle.weight(w: FontWeight): TextStyle = copy(fontWeight = w)
}

enum class MeButtonKind { Filled, Tinted, Gray, Plain, Destructive }

enum class MeButtonSize(val height: Dp, val horizontalPadding: Dp) {
    Lg(50.dp, 22.dp),
    Md(44.dp, 18.dp),
    Sm(30.dp, 13.dp),
}

/** 옛 종류 → 새 키트 종류(회색 = secondary). */
fun MeButtonKind.kit(): ButtonKind = when (this) {
    MeButtonKind.Filled -> ButtonKind.Primary
    MeButtonKind.Tinted -> ButtonKind.Tinted
    MeButtonKind.Gray -> ButtonKind.Secondary
    MeButtonKind.Plain -> ButtonKind.Plain
    MeButtonKind.Destructive -> ButtonKind.Destructive
}

/** 옛 크기 → 새 키트 크기. */
fun MeButtonSize.kit(): ButtonSize = when (this) {
    MeButtonSize.Lg -> ButtonSize.Lg
    MeButtonSize.Md -> ButtonSize.Md
    MeButtonSize.Sm -> ButtonSize.Sm
}

/** 단추 — 새 키트 [KitButton] 대리(꺼짐 = fill2 + label3Text · 누름 영역 44 이상). */
@Deprecated("새 키트 components.kit.AingButton 로 옮긴다(COMPONENTS §5)", ReplaceWith("AingButton(text, onClick, modifier, kind.kit(), size.kit(), fillsWidth, enabled, isBusy, icon, contentDescription)", "com.yehsung.aingcheck.ui.components.kit.AingButton"))
@Composable
fun MeButton(
    text: String,
    modifier: Modifier = Modifier,
    icon: AppIcon? = null,
    kind: MeButtonKind = MeButtonKind.Filled,
    size: MeButtonSize = MeButtonSize.Lg,
    fillsWidth: Boolean = false,
    isBusy: Boolean = false,
    enabled: Boolean = true,
    contentDescription: String? = null,
    onClick: () -> Unit,
) = KitButton(
    text, onClick, modifier,
    kind = kind.kit(), size = size.kit(), fillsWidth = fillsWidth, enabled = enabled, isBusy = isBusy, icon = icon,
    contentDescription = contentDescription,
)

/** 단추 골격(바탕 · 높이 · 누름 영역) — 새 키트 [KitButtonFrame] 대리. [content] 는 글자 색을 받는다. */
@Deprecated("새 키트 components.kit.AingButtonFrame 로 옮긴다(COMPONENTS §5)", ReplaceWith("AingButtonFrame(modifier, kind.kit(), size.kit(), fillsWidth, enabled, contentDescription = contentDescription, onClick = onClick, content = content)", "com.yehsung.aingcheck.ui.components.kit.AingButtonFrame"))
@Composable
fun MeButtonFrame(
    modifier: Modifier,
    kind: MeButtonKind,
    size: MeButtonSize,
    fillsWidth: Boolean,
    enabled: Boolean,
    contentDescription: String? = null,
    onClick: () -> Unit,
    content: @Composable RowScope.(Color) -> Unit,
) = KitButtonFrame(modifier, kind.kit(), size.kit(), fillsWidth, enabled, contentDescription = contentDescription, onClick = onClick, content = content)

/** 카드 — 새 키트 대리: 반지름 24 · 테 · 위 빛 + 안쪽 16 + 줄 사이 12. */
@Deprecated("새 키트 components.kit.AingCard 로 옮긴다(COMPONENTS §5)", ReplaceWith("AingCard(modifier, padding = padding, spacing = spacing, content = content)", "com.yehsung.aingcheck.ui.components.kit.AingCard"))
@Composable
fun MeCard(modifier: Modifier = Modifier, padding: Dp = AingDimens.cardPadding, spacing: Dp = AingDimens.rowSpacing, content: @Composable ColumnScope.() -> Unit) =
    KitCard(modifier, padding = padding, spacing = spacing, content = content)

/** 줄 묶음 판 — 새 키트 대리(반지름 24, 자른다). */
@Deprecated("새 키트 components.kit.InsetGroup 로 옮긴다(COMPONENTS §5)", ReplaceWith("InsetGroup(modifier, content)", "com.yehsung.aingcheck.ui.components.kit.InsetGroup"))
@Composable
fun MeInsetGroup(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) = KitInsetGroup(modifier, content)

/** 목록 줄 — 새 키트 대리: 최소 50 · 좌우 16 · 위아래 [verticalPadding], 아래 구분선은 [dividerInset](null = 없음). */
@Deprecated("새 키트 components.kit.GroupRow 로 옮긴다(COMPONENTS §5)", ReplaceWith("GroupRow(modifier, dividerInset, minHeight, PaddingValues(horizontal = AingDimens.cardPadding, vertical = verticalPadding), content = content)", "com.yehsung.aingcheck.ui.components.kit.GroupRow"))
@Composable
fun MeGroupRow(
    modifier: Modifier = Modifier,
    dividerInset: Dp? = AingDimens.cardPadding,
    minHeight: Dp = AingDimens.rowHeight,
    verticalPadding: Dp = 8.dp,
    content: @Composable RowScope.() -> Unit,
) = KitGroupRow(
    modifier,
    dividerInset = dividerInset,
    minHeight = minHeight,
    padding = PaddingValues(horizontal = AingDimens.cardPadding, vertical = verticalPadding),
    content = content,
)

/** 섹션 머리 — 새 키트 대리(13/600 label2 + 오른쪽 13/500 label3Text). 둘레 여백은 부르는 쪽이 정한다. */
@Deprecated("새 키트 components.kit.SectionHeader 로 옮긴다(COMPONENTS §5)", ReplaceWith("SectionHeader(title, modifier, trailingText = trailing, padded = false)", "com.yehsung.aingcheck.ui.components.kit.SectionHeader"))
@Composable
fun MeSectionHeader(title: String, trailing: String? = null, modifier: Modifier = Modifier) =
    KitSectionHeader(title, modifier, trailingText = trailing, padded = false)

/** 진행 막대 — 새 키트 대리(높이 6, 가는 막대 4 · 채움 accent · 다 참 = 근무 초록 점). */
@Deprecated("새 키트 components.kit.ProgressBar 로 옮긴다(COMPONENTS §5)", ReplaceWith("ProgressBar(fraction, modifier, if (done) BarStyle.Done else BarStyle.Accent, thin)", "com.yehsung.aingcheck.ui.components.kit.ProgressBar", "com.yehsung.aingcheck.ui.components.kit.BarStyle"))
@Composable
fun MeProgressBar(fraction: Double, done: Boolean, thin: Boolean = false, modifier: Modifier = Modifier) =
    KitProgressBar(fraction, modifier, style = if (done) BarStyle.Done else BarStyle.Accent, thin = thin)

/** 시트 머리 — 새 키트 대리: 가운데 제목(+ 부제) · 왼쪽 ✕. */
@Deprecated("새 키트 components.kit.SheetHeader 로 옮긴다(COMPONENTS §5)", ReplaceWith("SheetHeader(title, onClose, subtitle = subtitle, closeEnabled = closeEnabled)", "com.yehsung.aingcheck.ui.components.kit.SheetHeader"))
@Composable
fun MeSheetHeader(title: String, subtitle: String? = null, closeEnabled: Boolean = true, onClose: () -> Unit) =
    KitSheetHeader(title, onClose, subtitle = subtitle, closeEnabled = closeEnabled)

enum class MeNoticeKind { Info, Warning, Error }

/** 안내 한 줄 — 새 키트 대리(기호만 뜻 색 · 글 label2). */
@Deprecated("새 키트 components.kit.InlineNotice 로 옮긴다(COMPONENTS §5)", ReplaceWith("InlineNotice(text, modifier, tone)", "com.yehsung.aingcheck.ui.components.kit.InlineNotice"))
@Composable
fun MeInlineNotice(text: String, kind: MeNoticeKind = MeNoticeKind.Info, modifier: Modifier = Modifier) = KitInlineNotice(
    text,
    modifier,
    tone = when (kind) {
        MeNoticeKind.Info -> NoticeTone.Info
        MeNoticeKind.Warning -> NoticeTone.Warning
        MeNoticeKind.Error -> NoticeTone.Error
    },
    mergesText = false,
)

/** 실패 한 줄 + [다시 시도](retry 가 null 이면 단추 없이) — 새 키트 대리. */
@Deprecated("새 키트 components.kit.LoadFailureRow 로 옮긴다(COMPONENTS §5)", ReplaceWith("LoadFailureRow(text, retry, isRetrying = isRetrying, retryLabel = \"다시 시도\")", "com.yehsung.aingcheck.ui.components.kit.LoadFailureRow"))
@Composable
fun MeLoadFailureRow(text: String, isRetrying: Boolean = false, retry: (() -> Unit)?) =
    KitLoadFailureRow(text, retry, isRetrying = isRetrying, retryLabel = "다시 시도")

/** 작은 돌림 + 한 줄 — 새 키트 대리. */
@Deprecated("새 키트 components.kit.LoadingRow 로 옮긴다(COMPONENTS §5)", ReplaceWith("LoadingRow(text)", "com.yehsung.aingcheck.ui.components.kit.LoadingRow"))
@Composable
fun MeLoadingRow(text: String) = KitLoadingRow(text, mergesText = false)

/** 둥근 칩(받침 + 좌우 여백) — 상태 칩 · 배지. */
@Composable
fun MeCapsule(background: Color, modifier: Modifier = Modifier, horizontal: Dp = 8.dp, minHeight: Dp = 20.dp, content: @Composable RowScope.() -> Unit) {
    Row(
        modifier.background(background, CircleShape).defaultMinSize(minHeight = minHeight).padding(horizontal = horizontal),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp), content = content,
    )
}

/** 너비만 차지하는 빈칸(Swift Spacer(minLength:) 대신 — Row 에서 weight 와 같이). */
@Composable
fun RowScope.MeFlexSpacer(min: Dp = 0.dp) {
    Spacer(Modifier.weight(1f).width(min))
}
