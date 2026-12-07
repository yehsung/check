// 계약: .claude/group-photo-1206/CONTRACT.md §1(둥근 네모 · 없으면 첫 글자) · §3 · §8-3-5 · §8-5-4(표지 읽는 말)
// 〔판 13 · 그룹 사진〕 그룹 표지 부품 하나 — 사진이 있으면 사진(둥근 네모 · 1px 선), 없거나 받는 중이거나 실패면 지금의 첫 글자 네모([GroupBadgeIcon]).
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.Image
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupPhotoText
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.session.kit.rememberCached
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 시험 태그 — 사진을 그렸나, 첫 글자 네모를 그렸나. `clearAndSetSemantics` **앞에** 단다(뒤에 달면 지워진다). */
object GroupPhotoTags {
    const val PHOTO = "group-photo-image"
    const val INITIAL = "group-photo-initial"

    // 설정 '그룹 사진' 칸 · 자르기 화면
    const val CARD = "group-photo-card"
    const val CHANGE = "group-photo-change"
    const val REMOVE = "group-photo-remove"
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
 * 그룹 표지. 순서: [photoPath] → 공개 주소(꼴이 틀리거나 앞머리가 없으면 null) → 그룹 사진 캐시 → 사진이 있으면 사진, 없거나 받는 중이거나 실패면
 * [GroupBadgeIcon]. 크기 · 자리는 늘 같다(줄이 흔들리지 않게 — 계약 §1).
 *
 * [spoken] = 표지가 홀로 읽히는 자리인가(CONTRACT §8-5-4). **기본 false(숨김)** — 그룹 이름 글자가 표지 옆에 보이면 줄이 합쳐졌든 아니든 숨긴다.
 * 홀로 읽히는 자리는 설정 '그룹 사진' 칸 하나다. 홀로여도 첫 글자 네모면 지금처럼 장식이다(§8-3-5).
 */
@Composable
fun GroupPhotoIcon(photoPath: String?, name: String, size: Dp, modifier: Modifier = Modifier, spoken: Boolean = false) {
    val art = LocalScreenArt.current
    val photo = rememberCached(art.groupPhotos, art.groupPhotoURL(photoPath))
    if (photo == null) {
        GroupBadgeIcon(name, size, modifier.testTag(GroupPhotoTags.INITIAL))
        return
    }
    val shape = RoundedCornerShape(size * 0.28f)
    val hairline = (1f / LocalDensity.current.density).dp
    Image(
        photo, null, contentScale = ContentScale.Crop,
        modifier = modifier
            .testTag(GroupPhotoTags.PHOTO)
            .size(size)
            .clip(shape)
            .border(hairline, AingTheme.colors.groupPhotoStroke, shape)
            .clearAndSetSemantics { if (spoken) contentDescription = GroupPhotoText.iconDescription(name) },
    )
}

/**
 * Windows 가 같이 쓰는 화면(확성기 칩 · 설정 탭 그룹 줄 · 나 탭 '내 그룹' 줄)에서 표지를 그릴까. 앱이 그룹 사진 앞머리를 넘겼을 때만 참 —
 * Windows 와 앞머리 없는 시험 판은 거짓이라 지금 모양 그대로다(없던 첫 글자 네모가 새로 생기지 않게 · Windows v1 기능 동결).
 */
@Composable
fun groupPhotosShown(): Boolean = LocalScreenArt.current.groupPhotoBase != null
