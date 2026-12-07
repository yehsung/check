// 계약: .claude/group-photo-1206/CONTRACT.md §4 · §8-2-1 · §8-2-3 · §8-3-8 · HANDOFF-android 4-5
// 〔판 13 · 그룹 사진〕 자르기 화면(그리기만 — 비트맵 풀기 · JPEG 굽기는 안드로이드 껍데기 GroupPhotoEditHost).
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoCrop
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import androidx.compose.foundation.layout.Box
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlin.math.min
import kotlin.math.roundToInt

/** 창 바깥 덮개(검정 45%) · 안내선(흰 90% · 1.5dp — CONTRACT §8-3-8) · 창 둥근 정도(한 변 × 0.28 — 표지와 같다). */
private val CROP_DIM = Color.Black.copy(alpha = 0.45f)
private val CROP_GUIDE = Color.White.copy(alpha = 0.9f)
private const val CROP_CORNER = 0.28f

/** 창 한 변 상한(**내 선택** — 태블릿에서 너무 커지지 않게) · 창 둘레 여백. */
private val CROP_MAX_SIDE = 400.dp
private val CROP_MARGIN = 24.dp

/**
 * 자르기 화면 한 장. 검은 바탕 · 가운데 정사각 창(둥근 네모 구멍 밖은 어둡게) · 끌기 · 두 손가락(창 가운데 기준) · 두 번 누르기(꽉 ↔ 전체) ·
 * 아래 [취소] · [완료]. [image] 는 **굽기에 쓸 바로 그 비트맵**이어야 한다(좌표가 같아야 하므로 미리보기용 작은 그림을 따로 두지 않는다).
 * [onDone] 은 지금 자리([GroupPhotoCrop.Frame])와 창 한 변(px)을 넘긴다 — 껍데기가 [GroupPhotoCrop.outputTransform] 으로 384에 굽는다.
 */
@Composable
fun GroupPhotoCropScreen(
    image: ImageBitmap,
    onCancel: () -> Unit,
    onDone: (frame: GroupPhotoCrop.Frame, viewportPx: Float) -> Unit,
    modifier: Modifier = Modifier,
    /** 〔아이폰 1.0.24 · 맥 0.4.4 맞춤〕 올리는 중 — 화면을 연 채 단추를 끄고 아래 글을 '사진을 올리는 중…'으로. */
    sending: Boolean = false,
    /** 다시 할 수 있는 실패 한 줄(올리기 실패 · 하루 한도) — 화면 안에 그린다. */
    notice: String? = null,
) {
    val w = image.width
    val h = image.height
    var frame by remember(image) { mutableStateOf<GroupPhotoCrop.Frame?>(null) }
    var lastV by remember(image) { mutableFloatStateOf(0f) }
    val density = LocalDensity.current
    // 늘 검은 바탕(사진 보기와 같다) — 단추 색도 어두운 판으로 골라야 [취소](Gray)가 검정 위에서 읽힌다.
    AingTheme(dark = true) {
        Column(modifier.fillMaxSize().background(Color.Black).statusBarsPadding().testTag(GroupPhotoTags.CROP)) {
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                val vPx = with(density) { (min(maxWidth.toPx(), maxHeight.toPx()) - 2 * CROP_MARGIN.toPx()).coerceIn(1f, CROP_MAX_SIDE.toPx()) }
                // 처음이면 꽉 채우기 · 창 크기가 바뀌었으면(화면 돌림) 자른 자리 그대로 옮긴다.
                val f0 = frame
                val current = when {
                    f0 == null -> GroupPhotoCrop.initial(w, h, vPx)
                    lastV != vPx -> GroupPhotoCrop.resized(f0, w, h, lastV, vPx)
                    else -> f0
                }
                if (current != f0 || lastV != vPx) SideEffect { frame = current; lastV = vPx }
                fun now(): GroupPhotoCrop.Frame = frame ?: current
                Canvas(
                    Modifier
                        .fillMaxSize()
                        // 키운 그림이 자르기 칸 밖(상태 막대 · 아래 단추 띠)으로 새지 않게.
                        .clipToBounds()
                        .testTag(GroupPhotoTags.CROP_AREA)
                        .semantics {
                            contentDescription = GroupPhotoText.cropAccessibility
                            // TalkBack 은 두 손가락 벌리기가 어렵다 — 두 번 누르기와 같은 일을 동작으로(**내 선택**).
                            customActions = listOf(
                                CustomAccessibilityAction(GroupPhotoText.cropFill) { frame = GroupPhotoCrop.toFill(w, h, vPx); true },
                                CustomAccessibilityAction(GroupPhotoText.cropFit) { frame = GroupPhotoCrop.toFit(w, h, vPx); true },
                            )
                        }
                        // 첫 인자(손가락 가운데)는 버린다 — 확대 기준점은 창 가운데(계약 §8-2-1). 회전은 쓰지 않는다.
                        .pointerInput(image, vPx) {
                            detectTransformGestures { _, pan, zoom, _ -> frame = GroupPhotoCrop.gesture(now(), w, h, vPx, pan.x, pan.y, zoom) }
                        }
                        .pointerInput(image, vPx) {
                            detectTapGestures(onDoubleTap = { frame = GroupPhotoCrop.doubleTap(now(), w, h, vPx) })
                        },
                ) {
                    val f = frame ?: current
                    val ox = (size.width - vPx) / 2f
                    val oy = (size.height - vPx) / 2f
                    // 창 안 바탕은 흰색(전체 보이기로 줄였을 때 남는 곳이 결과처럼 희게 — 굽기 바탕과 같다).
                    drawRect(Color.White, Offset(ox, oy), Size(vPx, vPx))
                    drawImage(
                        image,
                        srcOffset = IntOffset.Zero,
                        srcSize = IntSize(w, h),
                        dstOffset = IntOffset((ox + f.x).roundToInt(), (oy + f.y).roundToInt()),
                        dstSize = IntSize((w * f.scale).roundToInt().coerceAtLeast(1), (h * f.scale).roundToInt().coerceAtLeast(1)),
                        filterQuality = FilterQuality.Medium,
                    )
                    val corner = CornerRadius(vPx * CROP_CORNER, vPx * CROP_CORNER)
                    val hole = RoundRect(ox, oy, ox + vPx, oy + vPx, corner)
                    val dim = Path().apply {
                        fillType = PathFillType.EvenOdd
                        addRect(androidx.compose.ui.geometry.Rect(0f, 0f, size.width, size.height))
                        addRoundRect(hole)
                    }
                    drawPath(dim, CROP_DIM)
                    drawRoundRect(CROP_GUIDE, Offset(ox, oy), Size(vPx, vPx), corner, style = Stroke(width = 1.5.dp.toPx()))
                }
            }
            Column(
                Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = AingDimens.sideMargin).padding(top = 8.dp, bottom = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                if (notice != null && !sending) {
                    // 시험 태그는 바깥 상자에(키트 InlineNotice 가 제 태그를 단다).
                    Box(Modifier.fillMaxWidth().testTag(GroupPhotoTags.CROP_NOTICE)) { InlineNotice(notice, NoticeKind.Error) }
                }
                Text(
                    if (sending) GroupPhotoText.uploading else GroupPhotoText.cropHint,
                    style = MaterialTheme.typography.bodySmall, color = Color.White.copy(alpha = if (sending) 0.85f else 0.7f),
                    textAlign = TextAlign.Center,
                    modifier = Modifier.fillMaxWidth().then(if (sending) Modifier.testTag(GroupPhotoTags.CROP_PROGRESS) else Modifier),
                )
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    AingButton(
                        GroupPhotoText.cropCancel, onCancel, Modifier.weight(1f).testTag(GroupPhotoTags.CROP_CANCEL),
                        kind = AingButtonKind.Gray, size = AingButtonSize.Lg, fillsWidth = true, enabled = !sending,
                    )
                    AingButton(
                        // 창을 한 번 잰 뒤에만(첫 그리기 뒤 frame · lastV 가 선다) — 그 전 누름은 버린다.
                        // 올리는 동안은 isBusy 가 누름을 끈다(돌림표 · 겹쳐 올리지 않게).
                        GroupPhotoText.cropDone, { frame?.takeIf { lastV > 0f }?.let { onDone(it, lastV) } },
                        Modifier.weight(1f).testTag(GroupPhotoTags.CROP_DONE),
                        kind = AingButtonKind.Filled, size = AingButtonSize.Lg, fillsWidth = true, isBusy = sending,
                    )
                }
            }
        }
    }
}
