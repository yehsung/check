// 원본: 없음 — 〔판 14 · B10 · #d_SYtpjKuTFxfA〕 앱이 앞일 때 받은 1:1 · 그룹 대화방 새 글의 앱 안 배너(두 폰 가운데 안드로이드가 먼저).
// 판정(받기 · 차례 · 5초 · 묵은 글 버리기)은 feature/phone MessageBannerStore 에 있다 — 이 파일은 그리기와 손짓만 한다.
//
// - 자리 · 모양: 확성기 배너(MegaphoneBannerOverlay)와 같다 — 상태바 아래 · 좌우 16dp · 둥근 카드 · 그림자 · 위에서 내려오고 위로 올라간다(이동만).
// - 안: 얼굴(1:1 = 보낸 사람 사진 · 캐릭터, 그룹 = 그룹 사진) · 제목(보낸 사람 · 그룹 이름) · [닫기] / 본문 두 줄(알림과 같은 글 — 서식 기호를 벗긴 꼴).
// - 손: 카드를 누르면 그 대화를 연다. 위로 쓸거나 [닫기]면 닫힌다. 누르고 있는 동안 5초가 멈추고 놓으면 다시 센다. 카드 밖 터치는 아래 화면으로 지나간다.
// - 화면 읽기(TalkBack)가 켜져 있으면 저절로 닫지 않는다(확성기 배너와 같은 판단 — [닫기]로 닫는다). 뜨면 한 번 읽어 준다(liveRegion).
package com.yehsung.aingcheck.android.shell

import com.yehsung.aingcheck.ui.components.kit.liquidGlass
import android.view.accessibility.AccessibilityManager
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitVerticalTouchSlopOrCancellation
import androidx.compose.foundation.gestures.verticalDrag
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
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
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.feature.phone.messages.MegaphoneBannerPhoneRules
import com.yehsung.aingcheck.feature.phone.messages.MessageBanner
import com.yehsung.aingcheck.feature.phone.messages.MessageBannerStore
import com.yehsung.aingcheck.feature.phone.messages.MessageBannerText
import com.yehsung.aingcheck.ui.screens.groups.GroupPhotoIcon
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 시험이 찾는 이름표. */
object MessageBannerTags {
    const val CARD = "messageBanner.card"
    const val CLOSE = "messageBanner.close"
}

/** 좌우 여백(확성기 배너와 같은 16). */
private val SIDE_MARGIN = 16.dp

/** 본문 줄 수(알림의 접힌 본문과 비슷하게 짧게). */
private const val BODY_LINES = 2

/**
 * 새 글 배너 한 장 — [store] 의 current 를 그린다. [avatarURL] = 1:1 상대 사진 주소(메시지 스토어가 아는 것 — 모르면 캐릭터 · 머리글자),
 * [groupPhotoPath] = 그룹 사진 경로(그룹 대화방 목록이 아는 것).
 */
@Composable
fun MessageBannerOverlay(
    store: MessageBannerStore,
    avatarURL: (String) -> String?,
    groupPhotoPath: (String) -> String?,
    modifier: Modifier = Modifier,
) {
    ScreenReaderHold(store)
    val banner = store.current
    // 나가는 동안에도 그 카드를 그린다(current 는 이미 null).
    var shown by remember { mutableStateOf<MessageBanner?>(null) }
    if (banner != null && banner != shown) shown = banner
    val clearance = with(LocalDensity.current) { MegaphoneBannerPhoneRules.topClearance.dp.roundToPx() }
    AnimatedVisibility(
        visible = banner != null,
        modifier = modifier.statusBarsPadding().padding(top = MegaphoneBannerPhoneRules.topGap.dp, start = SIDE_MARGIN, end = SIDE_MARGIN),
        enter = slideInVertically(tween(250)) { height -> -(height + clearance) },
        exit = slideOutVertically(tween(200)) { height -> -(height + clearance) },
    ) {
        shown?.let { BannerCard(it, store, avatarURL, groupPhotoPath) }
    }
}

/** 화면 읽기가 켜져 있으면 저절로 닫지 않는다(확성기 배너의 ScreenReaderHold 와 같은 꼴 — 앱 문맥의 AccessibilityManager). */
@Composable
private fun ScreenReaderHold(store: MessageBannerStore) {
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
    banner: MessageBanner,
    store: MessageBannerStore,
    avatarURL: (String) -> String?,
    groupPhotoPath: (String) -> String?,
) {
    val density = LocalDensity.current
    var drag by remember(banner) { mutableFloatStateOf(0f) }
    val colors = AingTheme.colors
    // 〔판 18 · 맑은 유리 2번〕 확성기 띠와 같은 반투명 유리(그림자 없음 — 반투명 면 밑 그림자가 회색으로 비친다).
    val cardShape = RoundedCornerShape(MegaphoneBannerPhoneRules.cornerRadius.dp)
    Surface(
        shape = cardShape,
        color = androidx.compose.ui.graphics.Color.Transparent,
        modifier = Modifier
            .fillMaxWidth()
            .offset { IntOffset(0, with(density) { MegaphoneBannerPhoneRules.dragOffset(drag).dp.roundToPx() }) }
            .liquidGlass(cardShape, dense = true)
            .testTag(MessageBannerTags.CARD)
            .semantics {
                contentDescription = MessageBannerText.accessibilityLabel(banner.title, banner.body)
                liveRegion = LiveRegionMode.Polite
                onClick(label = MessageBannerText.openAction) {
                    store.open()
                    true
                }
            }
            // 손 하나로 잰다(확성기 배너와 같은 꼴): 닿는 순간 멈추고, 놓을 때 위로 쓸었으면 닫고, 거의 안 움직였으면(누름) 그 대화를 연다.
            // 끌다 놓았는데 문턱을 못 넘으면 다시 센다. [닫기] 단추의 누름은 단추가 먼저 받는다(소비된 누름은 여기 오지 않는다).
            .pointerInput(banner) {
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
                    if (slop == null) {
                        // 문턱 전에 끝났다: 그 손가락을 뗐으면 누름(대화 열기), 다른 손짓이 가져갔으면 다시 센다.
                        drag = 0f
                        val lifted = currentEvent.changes.firstOrNull { it.id == down.id }?.let { !it.pressed && !it.isConsumed } == true
                        if (lifted) store.open() else store.resumeTimer()
                        return@awaitEachGesture
                    }
                    verticalDrag(slop.id) { change -> track(change, change.positionChange().y) }
                    val translation = drag
                    drag = 0f
                    if (MegaphoneBannerPhoneRules.swipeDismisses(translation, translation + velocity * 0.25f)) store.dismissCurrent() else store.resumeTimer()
                }
            },
    ) {
        Column(Modifier.padding(start = 16.dp, end = 4.dp, top = 6.dp, bottom = 12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                val peer = banner.peerID
                val team = banner.teamID
                if (team != null) {
                    GroupPhotoIcon(groupPhotoPath(team), banner.title, 32.dp)
                } else {
                    PersonAvatar(name = banner.title, userID = peer, url = peer?.let(avatarURL), size = 32.dp)
                }
                Spacer(Modifier.width(10.dp))
                Text(
                    banner.title,
                    color = colors.label,
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 15.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                TextButton(onClick = { store.dismissCurrent() }, modifier = Modifier.testTag(MessageBannerTags.CLOSE)) {
                    Text(MessageBannerText.close, color = colors.label2)
                }
            }
            Spacer(Modifier.height(2.dp))
            Text(
                MessageBannerText.shownBody(banner.body),
                color = colors.label,
                fontSize = 15.sp,
                maxLines = BODY_LINES,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(end = 12.dp),
            )
        }
    }
}
