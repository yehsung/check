// 원본: Sources/CheckMobileKit/Messages/MegaphoneBannerOverlay.swift @ a3d59e74(a3d59e74) — 확성기 배너 · 위에서 내려오는 카드
// 계약: docs/plan/megaphone-banner-contract.md — 폰 배너
//
// - 자리: 셸(SignedInTabs)의 탭 화면 위 한 곳. **상태바 아래**(statusBarsPadding — 상태바·카메라 구멍을 덮지 않는다) · 좌우 16dp.
// - 모양: 둥근 카드(아바타 · 닉네임 · 📢 · 본문 4줄 · [닫기]). [답장]은 2026-10-30 걷었다. 〔판 15 · 결재 #d_UMZl7FceLmbN · #d_XUlH4NKXHOvx〕 남의 글이면
//   ✕ 바로 왼쪽에 같은 원 ··· (30/44 · 사이 14) — 메뉴 '신고하기 · 차단하기'(빨강). 고르면 그 배너만 닫고 시트는 셸 뿌리([MegaphoneBannerActionHost])가 띄운다.
// - 손: **카드에만** 손짓을 단다 — 카드 밖 터치는 그대로 아래 화면으로 지나간다(게임 캔버스 제스처를 먹지 않는다).
//   누르고 있는 동안 보여 주는 시간(코어 MegaphoneBannerRules.displaySeconds — 1분) 타이머가 멈추고(pauseTimer), 놓으면 다시 센다(resumeTimer).
//   위로 쓸거나(판정은 MegaphoneBannerPhoneRules) [닫기]를 누르면 닫힌다. 아무것도 안 하면 그 시간 뒤 스스로 올라간다.
//   ★ 화면 읽기(TalkBack — AccessibilityManager.isTouchExplorationEnabled)가 켜져 있으면 저절로 올리지 않는다(코어 holdsAutoDismiss —
//   5초 안에 본문을 다 못 듣는다). [닫기]로만 닫힌다. 켬·끔은 TouchExplorationStateChangeListener 로 다시 판단한다(DisposableEffect 로 걸고 푼다).
// - 동작: 0.25초 내려오기 / 0.2초 올라가기(이동만 — 불투명도는 건드리지 않는다). 시스템 '애니메이션 삭제'면 Compose 가 길이를 0 으로 접는다.
// 판정(미룸 · 쓸기 문턱)은 feature/phone 에 있다 — 이 파일은 그리기와 손짓만 한다.
package com.yehsung.aingcheck.android.shell

import android.view.accessibility.AccessibilityManager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitVerticalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.verticalDrag
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.text.MegaphoneBanner
import com.yehsung.aingcheck.core.rules.text.MegaphoneText
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerStore
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerAction
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerActionTarget
import com.yehsung.aingcheck.core.stores.messages.MegaphoneBannerActions
import com.yehsung.aingcheck.core.rules.text.BlockReportText
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.feature.phone.messages.MegaphoneBannerPhoneRules
import com.yehsung.aingcheck.feature.phone.messages.MegaphoneBannerPhoneText
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.math.roundToInt
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.Role
import com.yehsung.aingcheck.ui.components.kit.liquidGlass
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize

/** 시험이 찾는 이름표. */
object MegaphoneBannerTags {
    const val CARD = "megaphoneBanner.card"
    const val CLOSE = "megaphoneBanner.close"
    const val MORE = "megaphoneBanner.more"
    const val ICON = "megaphoneBanner.icon"
    const val MENU = "megaphoneBanner.menu"
    fun menuItem(action: MegaphoneBannerAction): String = "megaphoneBanner.menu.${action.name}"
}

/** 좌우 여백(iOS MobileTheme.sideMargin 과 같은 16). */
private val SIDE_MARGIN = 16.dp

/**
 * 확성기 배너 한 장 — [store] 의 current 를 그린다. [닫기]는 스토어를 바로 부른다. [onAction] 이 있으면 남의 글에 ··· 를 단다([me] = 내 id —
 * 내 글엔 ··· 가 없다). 고른 대상은 메뉴를 연 그 배너 값이다(SPEC §3-3).
 */
@Composable
fun MegaphoneBannerOverlay(
    store: MegaphoneBannerStore,
    modifier: Modifier = Modifier,
    me: String? = null,
    onAction: ((MegaphoneBannerAction, MegaphoneBannerActionTarget) -> Unit)? = null,
) {
    ScreenReaderHold(store)
    val banner = store.current
    // 나가는 동안에도 그 카드를 그린다(current 는 이미 null).
    var shown by remember { mutableStateOf<MegaphoneBanner?>(null) }
    if (banner != null && banner != shown) shown = banner
    val clearance = with(LocalDensity.current) { MegaphoneBannerPhoneRules.topClearance.dp.roundToPx() }
    AnimatedVisibility(
        visible = banner != null,
        modifier = modifier.statusBarsPadding().padding(top = MegaphoneBannerPhoneRules.topGap.dp, start = SIDE_MARGIN, end = SIDE_MARGIN),
        enter = slideInVertically(tween(250)) { height -> -(height + clearance) },
        exit = slideOutVertically(tween(200)) { height -> -(height + clearance) },
    ) {
        shown?.let { BannerCard(it, store, me, onAction) }
    }
}

/**
 * 화면 읽기가 켜져 있으면 배너를 저절로 닫지 않는다(Swift a3d59e74 — 폰 `UIAccessibility.isVoiceOverRunning` + 상태 알림 자리).
 * 앱 문맥의 AccessibilityManager 를 읽는다(스토어가 액티비티보다 오래 산다 — 액티비티를 붙들지 않게). 걸 때 값이 처음 가정(꺼짐)과
 * 다르면 한 번 다시 판단한다 — 오버레이가 그려지기 전에 뜬 배너(앱을 연 직후의 푸시)에도 붙듦이 닿게.
 */
@Composable
private fun ScreenReaderHold(store: MegaphoneBannerStore) {
    val appContext = LocalContext.current.applicationContext
    DisposableEffect(store, appContext) {
        val manager = appContext.getSystemService(AccessibilityManager::class.java)
        if (manager == null) {
            onDispose {}
        } else {
            val before = store.holdsAutoDismiss()
            store.holdsAutoDismiss = { manager.isTouchExplorationEnabled }
            if (store.holdsAutoDismiss() != before) store.autoDismissHoldChanged()
            val listener = AccessibilityManager.TouchExplorationStateChangeListener { store.autoDismissHoldChanged() }
            manager.addTouchExplorationStateChangeListener(listener)
            onDispose { manager.removeTouchExplorationStateChangeListener(listener) }
        }
    }
}

@Composable
private fun BannerCard(
    banner: MegaphoneBanner,
    store: MegaphoneBannerStore,
    me: String?,
    onAction: ((MegaphoneBannerAction, MegaphoneBannerActionTarget) -> Unit)?,
) {
    val density = LocalDensity.current
    var drag by remember(banner.megaphoneID) { mutableFloatStateOf(0f) }
    // 판 8 — [더 보기]: 배너마다 다시 접힌다(열쇠가 배너 id).
    var isExpanded by remember(banner.megaphoneID) { mutableStateOf(false) }
    var overflows by remember(banner.megaphoneID) { mutableStateOf(false) }
    val colors = AingTheme.colors
    // 〔새 디자인 3단계 · 아이폰 445dabe8〕 떠 있는 유리 · 모서리 24 · 그림자 없음.
    // 〔판 18 · 맑은 유리 2번〕 바탕이 반투명 유리(liquidGlass — 밑 대화가 비친다 · 투명도 줄이기면 불투명). 끄는 만큼 바탕도 같이 움직인다(offset 뒤).
    val cardShape = RoundedCornerShape(MegaphoneBannerPhoneRules.cornerRadius.dp)
    Surface(
        shape = cardShape,
        color = androidx.compose.ui.graphics.Color.Transparent,
        modifier = Modifier
            .fillMaxWidth()
            .offset { IntOffset(0, with(density) { MegaphoneBannerPhoneRules.dragOffset(drag).dp.roundToPx() }) }
            .liquidGlass(cardShape, dense = true)
            .testTag(MegaphoneBannerTags.CARD)
            .semantics {
                contentDescription = MegaphoneBannerPhoneText.accessibilityLabel(banner.senderName, banner.body) + ". " +
                    MegaphoneBannerPhoneText.accessibilityHint
            }
            // 손 하나로 잰다(iOS DragGesture(minimumDistance: 0) 와 같은 꼴): 닿는 순간 멈추고, 놓을 때까지 멈춰 둔다 — 끄는 동안에도.
            // 놓을 때 위로 쓸었으면(끌린 거리(dp)와 속도 × 0.25초 예측 끝점) 닫고, 아니면 다시 센다. 버튼 탭은 버튼이 먼저 받는다(소비된 누름은 건너뛴다).
            // 예전에는 누르기·끌기를 pointerInput 둘로 나눠, 끌기가 변화를 소비하면 누르기 쪽이 '놓음'으로 보고 타이머를 다시 돌렸다 —
            // 3초 넘게 끌고 있으면 손가락 밑에서 배너가 닫혔다.
            .pointerInput(banner.megaphoneID) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    store.pauseTimer()
                    var velocity = 0f
                    var lastTime = 0L
                    val track = { change: PointerInputChange, amount: Float ->
                        change.consume()
                        val dy = with(density) { amount.toDp().value }
                        drag += dy
                        val now = change.uptimeMillis
                        if (lastTime != 0L && now > lastTime) velocity = dy / ((now - lastTime) / 1000f)
                        lastTime = now
                    }
                    val slop = awaitVerticalTouchSlopOrCancellation(down.id) { change, over -> track(change, over) }
                    val released = slop != null && verticalDrag(slop.id) { change -> track(change, change.positionChange().y) }
                    val translation = drag
                    drag = 0f
                    if (released && MegaphoneBannerPhoneRules.swipeDismisses(translation, translation + velocity * 0.25f)) {
                        store.dismissCurrent()
                    } else {
                        store.resumeTimer()
                    }
                }
            },
    ) {
        // 윗줄 = 얼굴 32 · 이름 type15 600 · 확성기 선 기호 16 accent · 오른쪽 ✕ 원 30(누름 44) / 본문 type16 600(4줄) / 넘칠 때만 [더 보기] 작은 보조 단추.
        Column(Modifier.padding(16.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PersonAvatar(name = banner.senderName, userID = banner.senderID, url = banner.senderAvatarURL?.absoluteString, size = 32.dp)
                // 이름 + 기호 묶음이 남은 폭을 쥐고(이름은 넘치면 말줄임) ✕ 는 오른쪽 끝에 선다.
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        banner.senderName,
                        style = AingType.type15Strong,
                        color = colors.label,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    AingIcon(AppIcon.Campaign, null, size = 16.dp, tint = colors.accent, modifier = Modifier.testTag(MegaphoneBannerTags.ICON))
                }
                // 〔판 15〕 ··· 와 ✕ 는 같은 원 30 · 사이 14(원 중심 사이 44 — 누르는 자리 44 두 개가 맞닿고 겹치지 않는다). 메뉴가 비면 ··· 를 그리지 않는다.
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(BUTTON_GAP)) {
                    if (onAction != null) BannerMenuButton(banner, me, store, onAction)
                    BannerCloseButton { store.dismissCurrent() }
                }
            }
            // 〔판 15 · SPEC §2-1〕 윗줄과 본문 사이 10(아이폰 VStack spacing 10 과 같게 — 옛 8).
            Spacer(Modifier.height(10.dp))
            // 서식 기호 · 이모티콘 토큰을 벗긴 글(판 7 — iOS 1.0.17 · 맥 배너와 같은 plainPreview). 링크는 누를 수 없는 글자다. TalkBack 라벨도 같은 글이다.
            Text(
                MegaphoneBannerPhoneText.shownBody(banner.body),
                style = AingType.type16Strong,
                color = colors.label,
                maxLines = if (isExpanded) Int.MAX_VALUE else MegaphoneBannerPhoneRules.bodyLineLimit,
                overflow = TextOverflow.Ellipsis,
                onTextLayout = { layout -> if (!isExpanded) overflows = layout.hasVisualOverflow },
            )
            if (MegaphoneBannerPhoneRules.needsMore(overflows, isExpanded)) {
                Row(Modifier.fillMaxWidth().padding(top = 10.dp), horizontalArrangement = Arrangement.End) {
                    AingButton(
                        MegaphoneBannerPhoneText.more, { isExpanded = true }, Modifier.testTag(MegaphoneBannerTags.MORE),
                        kind = AingButtonKind.Gray, size = AingButtonSize.Sm,
                    )
                }
            }
        }
    }
}

/**
 * 배너 오른쪽 위 ✕(보이는 원 30 · fill 바탕 · 기호 13 label2 — 누르는 자리 44). 배치는 30 으로 잡아 윗줄 높이가 얼굴(32)을 넘지 않게 하고,
 * 누르는 자리는 바깥으로 7씩 넓힌다(아이폰 MegaphoneBannerCloseButton 과 같은 꼴 · TalkBack '닫기').
 */
@Composable
private fun BannerCloseButton(onClose: () -> Unit) {
    val colors = AingTheme.colors
    Box(
        Modifier
            .size(CLOSE_VISIBLE)
            .layout { measurable, constraints ->
                val touch = CLOSE_TOUCH.roundToPx()
                val placeable = measurable.measure(constraints.copy(minWidth = touch, maxWidth = touch, minHeight = touch, maxHeight = touch))
                val visible = CLOSE_VISIBLE.roundToPx()
                layout(visible, visible) { placeable.place((visible - touch) / 2, (visible - touch) / 2) }
            }
            .clickable(role = Role.Button, onClickLabel = MegaphoneBannerPhoneText.close, onClick = onClose)
            .semantics { contentDescription = MegaphoneBannerPhoneText.close }
            .testTag(MegaphoneBannerTags.CLOSE),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(CLOSE_VISIBLE).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
            AingIcon(AppIcon.Close, null, size = 13.dp, tint = colors.label2)
        }
    }
}

/**
 * 〔판 15 · SPEC §2-1 · §2-2〕 남의 배너의 ··· — ✕ 와 같은 원(보이는 30 · fill · 기호 18 label2 · 누르는 자리 44). 메뉴는 DropdownMenu
 * '신고하기 · 차단하기'(빨강 · danger) — 프로필 ⋯ 와 같은 그릇 · 글 · 기호. 열면 그 배너 시계를 붙들고(코어 setMenuOpen), 고르면 대상을 값으로 쥐고
 * 그 배너만 닫은 뒤 부른 쪽에 넘긴다(시트는 카드 밖 뿌리에서 — 카드가 빠지면 카드 안 시트도 닫힌다).
 */
@Composable
private fun BannerMenuButton(
    banner: MegaphoneBanner,
    me: String?,
    store: MegaphoneBannerStore,
    onAction: (MegaphoneBannerAction, MegaphoneBannerActionTarget) -> Unit,
) {
    val items = MegaphoneBannerActions.items(banner, me)
    val opened = MegaphoneBannerActions.target(banner, me)
    if (items.isEmpty() || opened == null) return
    val colors = AingTheme.colors
    var expanded by remember(banner.megaphoneID) { mutableStateOf(false) }
    fun setExpanded(open: Boolean) {
        if (expanded == open) return
        expanded = open
        store.setMenuOpen(open, banner.megaphoneID)
    }
    val label = MegaphoneBannerPhoneText.menuAccessibilityLabel(banner.senderName)
    Box {
        Box(
            Modifier
                .size(CLOSE_VISIBLE)
                .layout { measurable, constraints ->
                    val touch = CLOSE_TOUCH.roundToPx()
                    val placeable = measurable.measure(constraints.copy(minWidth = touch, maxWidth = touch, minHeight = touch, maxHeight = touch))
                    val visible = CLOSE_VISIBLE.roundToPx()
                    layout(visible, visible) { placeable.place((visible - touch) / 2, (visible - touch) / 2) }
                }
                .clickable(role = Role.Button, onClickLabel = label) { setExpanded(true) }
                .semantics { contentDescription = label }
                .testTag(MegaphoneBannerTags.MENU),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.size(CLOSE_VISIBLE).background(colors.fill, CircleShape), contentAlignment = Alignment.Center) {
                AingIcon(sf("ellipsis", AppIcon.MoreHoriz), null, size = 18.dp, tint = colors.label2)
            }
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { setExpanded(false) }) {
            items.forEach { action ->
                val (text, icon, danger) = when (action) {
                    MegaphoneBannerAction.report -> Triple(BlockReportText.reportAction, sf("exclamationmark.bubble", AppIcon.Feedback), false)
                    MegaphoneBannerAction.block -> Triple(BlockReportText.blockAction, sf("nosign", AppIcon.Block), true)
                }
                val tint = if (danger) colors.danger else colors.label
                DropdownMenuItem(
                    text = { Text(text, color = tint) },
                    leadingIcon = { AingIcon(icon, null, size = 20.dp, tint = tint) },
                    onClick = {
                        // ① 대상은 값으로(같은 확성기가 아직 떠 있으면 refresh 로 채워진 메시지 id) ② 그 배너만 닫는다 ③ 뿌리가 시트를 띄운다.
                        val target = MegaphoneBannerActions.resolve(opened, store.current)
                        expanded = false
                        store.setMenuOpen(false, banner.megaphoneID)
                        store.dismiss(banner.megaphoneID)
                        onAction(action, target)
                    },
                    modifier = Modifier.testTag(MegaphoneBannerTags.menuItem(action)),
                )
            }
        }
    }
}

private val CLOSE_VISIBLE = 30.dp
private val CLOSE_TOUCH = 44.dp
private val BUTTON_GAP = 14.dp
