// 계약: .claude/group-photo-1206/CONTRACT.md §1(둥근 네모 · 없으면 첫 글자) · §3 · §8-3-5 · §8-5-4(표지 읽는 말)
// 〔판 13 · 그룹 사진〕 그룹 표지 부품 하나 — 사진이 있으면 사진(둥근 네모 · 1px 선).
// 〔판 14 · 공통 §7 · 결재 #d_rHCheXp7xG1x〕 사진 없음 · 가림(서버 null) · 경로 꼴 틀림 · 받기 실패 → 기본 아잉이 얼굴, 받는 중 → 빈 네모. 첫 글자 갈래는
//   그룹 사진 앞머리가 없는 판(Windows · 앞머리 없는 시험)에만 남는다 — 그 판은 지금 꼴 그대로다.
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.ui.components.CharacterExpression
import com.yehsung.aingcheck.ui.screens.session.kit.ArtCache
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.rememberPortrait
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 시험 태그 — 사진을 그렸나, 첫 글자 네모를 그렸나. `clearAndSetSemantics` **앞에** 단다(뒤에 달면 지워진다). */
object GroupPhotoTags {
    const val PHOTO = "group-photo-image"
    const val INITIAL = "group-photo-initial"

    /** 〔판 14 · 공통 §7〕 사진 없는 표지(기본 아잉이 얼굴) · 받는 중 빈 네모. */
    const val AING = "group-photo-aing"
    const val LOADING = "group-photo-loading"

    // 설정 '그룹 사진' 칸 · 자르기 화면
    const val CARD = "group-photo-card"
    const val CHANGE = "group-photo-change"
    const val PROGRESS = "group-photo-progress"
    const val NOTICE = "group-photo-notice"
    const val GUIDE = "group-photo-guide"
    const val CROP = "group-photo-crop"
    const val CROP_AREA = "group-photo-crop-area"
    const val CROP_CANCEL = "group-photo-crop-cancel"
    const val CROP_DONE = "group-photo-crop-done"
    const val CROP_NOTICE = "group-photo-crop-notice"
    const val CROP_PROGRESS = "group-photo-crop-progress"
    const val INFO_ICON = "group-photo-info-icon"
}

/**
 * 그룹 표지. 순서: [photoPath] → 공개 주소(꼴이 틀리거나 앞머리가 없으면 null) → 그룹 사진 캐시 → 사진이 있으면 사진, 받는 중이면 빈 네모,
 * 주소가 없거나 받기 실패면 기본 아잉이 얼굴([GroupAingCover]). 크기 · 자리는 늘 같다(줄이 흔들리지 않게 — 계약 §1).
 * 그룹 사진 앞머리가 없는 판(Windows · 앞머리 없는 시험 — [groupPhotosShown] 거짓)은 지금처럼 첫 글자 네모([GroupBadgeIcon]).
 *
 * [spoken] = 표지가 홀로 읽히는 자리인가(CONTRACT §8-5-4). **기본 false(숨김)** — 그룹 이름 글자가 표지 옆에 보이면 줄이 합쳐졌든 아니든 숨긴다.
 * 홀로 읽히는 자리는 설정 '그룹 사진' 칸 하나다 — 사진이면 '<이름> 그룹 사진', 아잉이 얼굴이면 '그룹 사진 없음'(공통 §7).
 */
@Composable
fun GroupPhotoIcon(photoPath: String?, name: String, size: Dp, modifier: Modifier = Modifier, spoken: Boolean = false) {
    val art = LocalScreenArt.current
    if (art.groupPhotoBase == null) {
        GroupBadgeIcon(name, size, modifier.testTag(GroupPhotoTags.INITIAL))
        return
    }
    when (val load = rememberGroupPhoto(art.groupPhotos, art.groupPhotoURL(photoPath))) {
        GroupPhotoLoad.Loading -> GroupCoverFrame(size, modifier.testTag(GroupPhotoTags.LOADING).clearAndSetSemantics {})
        GroupPhotoLoad.Missing -> GroupAingCover(size, modifier, spoken)
        is GroupPhotoLoad.Ready -> {
            val shape = RoundedCornerShape(size * 0.28f)
            val hairline = (1f / LocalDensity.current.density).dp
            Image(
                load.image, null, contentScale = ContentScale.Crop,
                modifier = modifier
                    .testTag(GroupPhotoTags.PHOTO)
                    .size(size)
                    .clip(shape)
                    .border(hairline, AingTheme.colors.groupPhotoStroke, shape)
                    .clearAndSetSemantics { if (spoken) contentDescription = GroupPhotoText.iconDescription(name) },
            )
        }
    }
}

/** 표지 한 장의 상태 — 받는 중과 없음(받기 실패 · 주소 없음)을 가른다(받는 중에 아잉이를 잠깐 보였다가 사진으로 바꾸지 않게 — 공통 §7). */
internal sealed interface GroupPhotoLoad {
    data object Loading : GroupPhotoLoad
    data object Missing : GroupPhotoLoad
    data class Ready(val image: ImageBitmap) : GroupPhotoLoad
}

@Composable
private fun rememberGroupPhoto(cache: ArtCache<ImageBitmap>, url: String?): GroupPhotoLoad {
    if (url == null) return GroupPhotoLoad.Missing
    val first = cache.peek(url)?.let { GroupPhotoLoad.Ready(it) } ?: if (cache.hasFailed(url)) GroupPhotoLoad.Missing else GroupPhotoLoad.Loading
    val load by produceState(first, cache, url) { value = cache.get(url)?.let { GroupPhotoLoad.Ready(it) } ?: GroupPhotoLoad.Missing }
    return load
}

/** 〔판 14 · 공통 §7〕 표지 그림 자리 숫자(맥 0.4.5 `GroupCoverArt` 와 같은 값). */
internal object GroupCoverArt {
    /** 그림 한 변 = 표지 변 × 1.18. */
    const val ART_SCALE = 1.18f

    /** 가운데에서 아래로 변 × 0.14 내린다(몸 아래가 테에 걸려 잘리는 꼴 — 시안 그대로). */
    const val ART_DROP = 0.14f
}

/** 표지 틀(지금 첫 글자 네모와 같은 틀 — 바탕 `accentTint` · 안쪽 테 `accentLine` · 모서리 변의 28%, 44 이상은 `radiusSmall`). */
@Composable
private fun GroupCoverFrame(size: Dp, modifier: Modifier = Modifier, content: @Composable () -> Unit = {}) {
    val colors = AingTheme.colors
    val shape = groupCoverShape(size)
    Box(
        modifier.size(size).clip(shape).background(colors.accentTint, shape).border(1.dp, colors.accentLine, shape),
        contentAlignment = Alignment.Center,
    ) { content() }
}

internal fun groupCoverShape(size: Dp): RoundedCornerShape =
    RoundedCornerShape(if (size >= 44.dp) com.yehsung.aingcheck.ui.theme.AingDimens.radiusSmall else size * 0.28f)

/**
 * 〔판 14 · 공통 §7 · 결재 #d_rHCheXp7xG1x〕 사진 없는 그룹 표지 — 기본 캐릭터 아잉이의 보통 얼굴(사람 기본 얼굴과 같은 원본 — 새로 그린 그림 없음)을
 * 표지 변의 118% 로 가운데 · 아래로 14% 내려 둥근 네모로 자른다. 두 모드는 바탕 · 테 색만 다르다. 읽는 말은 장식(숨김), 홀로 읽히는 자리만 '그룹 사진 없음'.
 */
@Composable
fun GroupAingCover(size: Dp, modifier: Modifier = Modifier, spoken: Boolean = false) {
    val face = rememberPortrait("aing", CharacterExpression.Neutral)
    GroupCoverFrame(
        size,
        modifier.testTag(GroupPhotoTags.AING).clearAndSetSemantics { if (spoken) contentDescription = GroupPhotoText.noPhotoSpoken },
    ) {
        if (face != null) {
            Image(
                face, null, contentScale = ContentScale.Fit,
                modifier = Modifier.requiredSize(size * GroupCoverArt.ART_SCALE).offset(y = size * GroupCoverArt.ART_DROP),
            )
        }
    }
}

/**
 * Windows 가 같이 쓰는 화면(확성기 칩 · 설정 탭 그룹 줄 · 나 탭 '내 그룹' 줄)에서 표지를 그릴까. 앱이 그룹 사진 앞머리를 넘겼을 때만 참 —
 * Windows 와 앞머리 없는 시험 판은 거짓이라 지금 모양 그대로다(없던 첫 글자 네모가 새로 생기지 않게 · Windows v1 기능 동결).
 */
@Composable
fun groupPhotosShown(): Boolean = LocalScreenArt.current.groupPhotoBase != null
