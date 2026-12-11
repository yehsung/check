// 계약: server-contract.md §3-2 team_create → {status, team_id, invite_code} · team_mine.invite.link · §13-2 ◇38(링크는 서버 값 그대로 — 앱이 주소를 짓지 않는다)
//       (g1) · WBS WP-07 'ok → 코드·링크 공유 카드' · 가정 A-27
// 〔판 10 · WP-07〕 만든 뒤 공유 카드: 코드(크게 · 복사) · [초대 보내기](공유 글 — 링크가 있으면 서버 값 그대로, 없으면 코드만) · 내 근무 보이기 줄 · [그룹 보기].
package com.yehsung.aingcheck.ui.screens.groups

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.AingCard
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 공유 카드(그리기만). [code] 가 없으면 코드 줄 · 복사 · 공유를 숨긴다(소속 다시 읽기 전 · 서버가 안 줌). [link] 는 글로만 보인다 — 누르는 것은 공유 단추.
 * 복사는 부르는 쪽([onCopy] — 붙여넣기판)이 한다. [photoPath] = 만든 뒤 올린 사진 경로(올리기 실패 · 사진 없이 만든 판이면 null → 기본 아잉이).
 */
@Composable
fun GroupCreatedCard(
    name: String,
    code: String?,
    link: String?,
    onCopy: (String) -> Unit,
    onShare: (() -> Unit)?,
    modifier: Modifier = Modifier,
    photoPath: String? = null,
) {
    val colors = AingTheme.colors
    var copied by remember(code) { mutableStateOf(false) }
    AingCard(modifier.testTag(GroupTags.CREATED)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AingIcon(sf("checkmark.circle.fill", AppIcon.CheckCircleFill), null, size = 24.dp, tint = colors.working)
            Column(Modifier.weight(1f)) {
                Text(GroupListText.createdTitle, style = MaterialTheme.typography.titleMedium, color = colors.label)
                // 〔판 14 · 사진 필수〕 만들 때 올린 사진이 바뀌었으면 그 사진, 올리기에 실패했으면(사진 없음) 기본 아잉이 — 아이폰 1.0.25 · 맥 0.4.5 와 같다.
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    GroupPhotoIcon(photoPath, name, 24.dp)
                    Text("‘$name’", style = MaterialTheme.typography.bodyMedium, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        if (code != null) {
            Text(GroupListText.inviteCode, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            Text(
                code,
                style = MaterialTheme.typography.headlineMedium.copy(letterSpacing = 3.sp),
                color = colors.label,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().semantics { contentDescription = GroupListText.inviteCode + " " + code.toList().joinToString(" ") },
            )
            link?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2, textAlign = TextAlign.Center, maxLines = 2,
                    overflow = TextOverflow.Ellipsis, modifier = Modifier.fillMaxWidth())
            }
            Text(GroupListText.createdBody, style = MaterialTheme.typography.bodySmall, color = colors.label2)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                AingButton(
                    if (copied) GroupListText.copied else GroupListText.copyCode,
                    {
                        onCopy(code)
                        copied = true
                    },
                    Modifier.weight(1f).testTag(GroupTags.COPY),
                    kind = AingButtonKind.Tinted, size = AingButtonSize.Md, fillsWidth = true,
                    icon = if (copied) sf("checkmark", AppIcon.Check) else sf("doc.on.doc", AppIcon.ContentCopy),
                )
                AingButton(
                    GroupListText.shareInvite, { onShare?.invoke() }, Modifier.weight(1f).testTag(GroupTags.SHARE),
                    kind = AingButtonKind.Filled, size = AingButtonSize.Md, fillsWidth = true, enabled = onShare != null,
                    icon = sf("square.and.arrow.up", AppIcon.IosShare),
                )
            }
        }
    }
}
