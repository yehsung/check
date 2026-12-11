// 계약: .claude/group-photo-required-1211/HANDOFF-common.md §1 · §3 · §6 · HANDOFF-android-v14.md 1 · 3 — 결재 #d_m5z8s2VhxRtW · 시안 mock/png/and-* · grp-*
// 〔판 14 · 그룹 만들 때 사진 필수〕 만들기 사진 칸(96 · 빈 칸 점선 · 고른 뒤 미리보기 + 연필 · 사진 없이 누르면 흔들림 + 빨강) · 그룹 화면 띠(네 갈래).
// 두 모드는 색만 다르다(대표 상시 규칙 #r_HxsSbcUerv2o) — 자리 · 글 · 순서는 같다.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoBand
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType
import kotlin.math.PI
import kotlin.math.roundToInt
import kotlin.math.sin

/** 만들기 사진 칸 한 벌(화면이 스토어에서 만든다). null 이면 칸이 없다(사진 문 닫힘 · 고르기 길 없음 — 지금 그대로). */
class GroupCreatePhotoSlot(
    /** 고른 사진 미리보기(고른 뒤 · 푸는 중이면 null). */
    val preview: ImageBitmap?,
    /** 사진을 골랐다. */
    val picked: Boolean,
    /** 사진 없이 [만들기]를 눌렀다 — 테 · 아래 글이 빨갛다. */
    val missingShown: Boolean,
    /** 흔들림 신호(바뀔 때마다 한 번). */
    val nudge: Int,
    val onPick: () -> Unit,
)

/** 자리 값(공통 §1). */
internal object GroupCreatePhotoLayout {
    val slot = 96.dp
    val radius = 20.dp
    val camera = 28.dp
    val pencil = 28.dp
    val pencilIcon = 16.dp
    val dashStroke = 1.5.dp
    /** 흔들림 좌우 폭 · 시간(0.35초 · 두 번 오감). */
    val shake = 6.dp
    const val SHAKE_MILLIS = 350
}

/**
 * 만들기 맨 위 가운데 사진 칸. 빈 칸 = `surface2` 바탕 · 점선 테 1.5 `label3` · 카메라 28 `label2` · 아래 '그룹 사진 고르기'.
 * 고른 뒤 = 미리보기(꽉 채움) · 오른쪽 아래 연필 원 28(`accentFill` · `onAccentFill`) · 아래 '그룹 사진 · 눌러서 바꾸기'(`label3`).
 * 사진 없이 누름 = 한 번 흔들림(좌우 6 · 0.35초 — 동작 줄이기면 흔들지 않고 색만) · 테 · 기호 · 아래 글 `danger` '그룹 사진을 올려 주세요'.
 * 읽는 말은 칸 하나(단추)가 하고, 빨갛게 바뀌면 바로 읽어 준다(liveRegion).
 */
@Composable
fun GroupCreatePhotoField(slot: GroupCreatePhotoSlot, reduceMotion: Boolean = false, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(GroupCreatePhotoLayout.radius)
    val shake = remember { Animatable(0f) }
    LaunchedEffect(slot.nudge) {
        if (slot.nudge == 0 || reduceMotion) return@LaunchedEffect
        shake.snapTo(0f)
        shake.animateTo(1f, tween(GroupCreatePhotoLayout.SHAKE_MILLIS, easing = LinearEasing))
        shake.snapTo(0f)
    }
    val amplitude = with(LocalDensity.current) { GroupCreatePhotoLayout.shake.toPx() }
    val (caption, captionColor, spoken) = when {
        slot.picked -> Triple(GroupPhotoText.createPicked, colors.label3Text, GroupPhotoText.createPickedSpoken)
        slot.missingShown -> Triple(GroupPhotoText.createNeedPhoto, colors.danger, GroupPhotoText.createNeedPhoto)
        else -> Triple(GroupPhotoText.createPick, colors.label2, GroupPhotoText.createPick)
    }
    val lineColor = if (slot.missingShown) colors.danger else colors.label3
    Column(modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            Modifier
                .offset { IntOffset((sin(shake.value * 4f * PI.toFloat()) * amplitude).roundToInt(), 0) }
                .size(GroupCreatePhotoLayout.slot),
        ) {
            Box(
                Modifier
                    .matchParentSize()
                    .testTag(GroupTags.PHOTO_SLOT)
                    .clip(shape)
                    .background(
                        when {
                            slot.picked -> colors.surface2
                            slot.missingShown -> colors.dangerTint
                            else -> colors.surface2
                        },
                        shape,
                    )
                    .then(if (slot.picked) Modifier.border((1f / LocalDensity.current.density).dp, colors.groupPhotoStroke, shape) else Modifier.dashedBorder(lineColor))
                    .clickable(role = Role.Button, onClick = slot.onPick)
                    .semantics {
                        contentDescription = spoken
                        liveRegion = LiveRegionMode.Polite
                    },
                contentAlignment = Alignment.Center,
            ) {
                val preview = slot.preview
                if (slot.picked && preview != null) {
                    Image(preview, null, contentScale = ContentScale.Crop, modifier = Modifier.matchParentSize())
                } else if (!slot.picked) {
                    AingIcon(
                        AppIcon.PhotoCameraFill, null, size = GroupCreatePhotoLayout.camera,
                        tint = if (slot.missingShown) colors.danger else colors.label2,
                    )
                }
            }
            if (slot.picked) {
                Box(
                    Modifier.align(Alignment.BottomEnd).offset(x = 6.dp, y = 6.dp).size(GroupCreatePhotoLayout.pencil)
                        .background(colors.accentFill, CircleShape).border(2.dp, colors.background, CircleShape).clearAndSetSemantics {},
                    contentAlignment = Alignment.Center,
                ) {
                    AingIcon(AppIcon.Edit, null, size = GroupCreatePhotoLayout.pencilIcon, tint = colors.onAccentFill)
                }
            }
        }
        Text(
            caption,
            style = AingType.type13.copy(fontWeight = FontWeight.Medium), color = captionColor, textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = AingDimens.space2).testTag(GroupTags.PHOTO_SLOT_CAPTION).clearAndSetSemantics {},
        )
    }
}

/** 점선 둥근 테(빈 칸 — 공통 §1 '점선 테 1.5'). 선 안쪽으로 반 굵기 들여 그린다. */
private fun Modifier.dashedBorder(color: androidx.compose.ui.graphics.Color): Modifier = drawBehind {
    val stroke = GroupCreatePhotoLayout.dashStroke.toPx()
    val inset = stroke / 2f
    val radius = GroupCreatePhotoLayout.radius.toPx() - inset
    drawRoundRect(
        color = color,
        topLeft = Offset(inset, inset),
        size = Size(size.width - stroke, size.height - stroke),
        cornerRadius = CornerRadius(radius, radius),
        style = Stroke(width = stroke, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx()))),
    )
}

/**
 * 꺼진 [만들기] 위에 덮는 누름 자리 — 사진이 없을 때만. 단추는 꺼진 꼴 그대로 두고, 누르면 사진 칸을 흔든다(서버를 부르지 않는다).
 * 읽는 말은 더하지 않는다(꺼진 단추 + 아래 안내 줄이 말한다 — 화면 읽기로 고르는 사람은 사진 칸 단추를 먼저 만난다).
 */
@Composable
fun GroupSubmitNudgeCover(onNudge: () -> Unit, modifier: Modifier = Modifier) {
    Box(modifier.testTag(GroupTags.SUBMIT_NUDGE).pointerInput(onNudge) { detectTapGestures { onNudge() } })
}

/** [만들기]가 꺼져 있을 때 단추 아래 한 줄(사진 칸이 있을 때만 · 켜지면 사라진다). */
@Composable
fun GroupCreateHint(modifier: Modifier = Modifier) {
    Text(
        GroupPhotoText.createHint,
        style = AingType.type13, color = AingTheme.colors.label3Text, textAlign = TextAlign.Center,
        modifier = modifier.fillMaxWidth().testTag(GroupTags.CREATE_HINT),
    )
}

/**
 * 〔공통 §3〕 그룹 화면 띠 — 둥근 18 · `surface` · 테 `accentLine`(실패는 `dangerTint` 바탕 · `danger` 테). 왼쪽 카메라(실패는 `danger`) ·
 * 굵은 제목 / 작은 글 · 오른쪽 알약 단추([올리기] · [다시 올리기] — 잠금은 없음). 닫기 단추는 없다. [busy] 면 단추 대신 '사진을 올리는 중…'.
 */
@Composable
fun GroupPhotoBandView(band: GroupPhotoBand, onButton: (() -> Unit)?, busy: Boolean, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val shape = RoundedCornerShape(18.dp)
    val error = band.isError
    Row(
        modifier
            .fillMaxWidth()
            .testTag(GroupTags.PHOTO_BAND)
            .background(if (error) colors.dangerTint else colors.surface, shape)
            .border(1.dp, if (error) colors.danger.copy(alpha = 0.45f) else colors.accentLine, shape)
            .heightIn(min = 56.dp)
            .padding(start = 14.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        AingIcon(AppIcon.PhotoCameraFill, null, size = 20.dp, tint = if (error) colors.danger else colors.accent)
        Column(Modifier.weight(1f).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(band.title, style = AingType.type15.copy(fontWeight = FontWeight.SemiBold), color = colors.label)
            val detail = if (busy) GroupPhotoText.uploading else band.detail
            detail?.let { Text(it, style = AingType.type12, color = colors.label2) }
        }
        val label = band.button
        if (label != null && onButton != null) {
            Box(
                Modifier
                    .heightIn(min = AingDimens.minimumTarget)
                    .clickable(enabled = !busy, role = Role.Button, onClick = onButton)
                    .testTag(GroupTags.PHOTO_BAND_BUTTON)
                    .semantics { contentDescription = label },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    style = AingType.type15.copy(fontWeight = FontWeight.SemiBold),
                    color = if (busy) colors.label3Text else colors.onAccentFill,
                    modifier = Modifier
                        .background(if (busy) colors.fill else colors.accentFill, RoundedCornerShape(50))
                        .padding(horizontal = 14.dp, vertical = 7.dp)
                        .clearAndSetSemantics {},
                )
            }
        }
    }
}
