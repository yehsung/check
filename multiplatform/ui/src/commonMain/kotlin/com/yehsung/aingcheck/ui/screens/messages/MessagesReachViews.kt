// 계약: server-contract.md §13-7 · §3-5 · WBS WP-11 · layout-B.md(메시지 탭 — 1:1 대화 '그룹을 나간 사람은 읽기만') (g1)
//
// 〔판 10 · WP-11〕 메시지 화면의 그룹 개편 조각 — '읽기만' 칩 · 탈퇴한 사용자 얼굴 · 새 대화 그룹 절 머리. 판정은 스토어(MessagesStore.sendBlock ·
// isReadOnly · deletedPeerIDs · directorySections)가 하고 여기는 그리기만 한다. 표식은 이 파일의 [MessagesReachTags] 에 둔다(같은 폴더의 다른 갈래와
// 병합이 겹치지 않게 — MessagesTags 는 손대지 않는다).
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.messages.MessagesReachText
import com.yehsung.aingcheck.ui.screens.session.kit.InitialFace
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 〔판 10 · WP-11〕 표식(시험이 잡는다). */
object MessagesReachTags {
    const val DELETED_AVATAR = "messages-deleted-avatar"
    const val PERSONAL_DIRECTORY = "new-conversation-personal"
    fun section(teamID: String?): String = "new-conversation-section-${teamID ?: "other"}"
}

/** 대화 목록 줄 '읽기만' 칩(회색 테두리 캡슐 · 높이 18 — 센터 칩 · 집중 칩과 같은 키). 소리는 줄 전체 글이 말한다(accessibilityText). */
@Composable
fun ReadOnlyChip(modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    Box(
        modifier
            .heightIn(min = 18.dp)
            .background(colors.fill, RoundedCornerShape(6.dp))
            .padding(horizontal = 6.dp, vertical = 1.dp)
            .clearAndSetSemantics { contentDescription = MessagesReachText.readOnlyChip },
        contentAlignment = Alignment.Center,
    ) {
        Text(MessagesReachText.readOnlyChip, style = MaterialTheme.typography.labelSmall, color = colors.label2, maxLines = 1)
    }
}

/**
 * 탈퇴한 사용자의 얼굴 — 〔판 14 · F16〕 '탈' 이니셜 원(대표 #d_xmRAvukTIJBd "탈퇴한 사람은 '탈' 글자"). 아이폰 · 맥의 목록 · 대화와 마작 판 탈퇴 자리와 같은 모양이다.
 * 사진 · 캐릭터는 보지 않는다(탈퇴한 사람은 둘 다 없다 — 표에 옛 캐릭터가 남아 있어도 세우지 않는다). 색 씨앗은 이름 '탈퇴한 사용자'(아이폰 `PersonAvatar`
 * colorSeed 기본 = 이름과 같다). 1:1 대화 목록 줄 · 1:1 대화 머리 · 그룹 대화방 보낸 사람 세 자리가 이 부품 하나를 부른다.
 */
@Composable
fun DeletedPersonAvatar(size: Dp, modifier: Modifier = Modifier) {
    Box(
        modifier
            .size(size)
            // 표식은 이 블록 안에 둔다(뒤에 단 testTag 는 clearAndSetSemantics 가 지운다).
            .clearAndSetSemantics {
                contentDescription = MessagesReachText.deletedUser
                testTag = MessagesReachTags.DELETED_AVATAR
            },
        contentAlignment = Alignment.Center,
    ) {
        InitialFace(MessagesReachText.deletedUser, size, colorSeed = MessagesReachText.deletedUser)
    }
}

/** 새 대화 시트 그룹 절 머리("주말 스터디 · 6명"). 근무 중 · 근무 안 함 머리(GroupTitle)와 같은 글꼴 · 여백. */
@Composable
internal fun DirectorySectionTitle(title: String, teamID: String?) {
    Text(
        title,
        style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = AingTheme.colors.label2,
        modifier = Modifier.padding(start = AingDimens.titleMargin, end = AingDimens.titleMargin, top = 14.dp, bottom = 6.dp)
            .semantics { heading() }
            .testTag(MessagesReachTags.section(teamID)),
    )
}
