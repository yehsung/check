// 계약: server-contract.md §3 공통 상태값 `suspended`(group·legacy 모두) · §3-1 app_bootstrap.me.suspended{until, reason} · §3-11 정지 · WBS §1-2 정지 줄 · WP-04
// 화면 자리: 판 10 배치 B안(layout-B.md) — 지금 탭 · 나 탭 맨 위. 셸이 그 두 탭 뿌리에서만 위 막대 자리에 단다.
//
// 〔판 10 WP-04〕 정지 안내 띠. '이용이 정지됐어요' + 언제까지 · 이유 + 무엇이 쉬는지 한 줄. 그룹 입구 · 보내기 입구를 끄는 일은 서버 문 깃발
// (`ServerGate.groupEntriesOpen` · `sendEntriesOpen`)을 각 화면 WP 가 읽어서 한다 — 이 띠는 알리기만 한다. 제보 탭은 정지돼도 연다.
package com.yehsung.aingcheck.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.insights.KstCalendar
import com.yehsung.aingcheck.core.wire.models.ServerInstant
import com.yehsung.aingcheck.core.wire.models.Suspension
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.noticeLineBreak
import com.yehsung.aingcheck.ui.theme.AingTheme

/** 정지 띠 문구(순수 — 시험이 잰다). 시각은 KST. */
object SuspendedBannerText {
    const val title: String = "이용이 정지됐어요"

    /** 무엇이 쉬는지 — 개인 기능은 그대로, 그룹 · 보내기만 쉰다. 제보는 연다(WBS §1-2). */
    const val scope: String = "정지가 끝날 때까지 그룹 들어가기와 보내기를 쉬어요 · 제보는 지금도 보낼 수 있어요"

    /** 〔WP-19〕 그룹 화면 문이 닫힌 동안(legacy — 그룹 입구가 없다)의 같은 줄. '그룹' 낱말을 쓰지 않는다(DV-09). */
    const val scopeLegacy: String = "정지가 끝날 때까지 보내기를 쉬어요 · 제보는 지금도 보낼 수 있어요"

    fun scope(group: Boolean): String = if (group) scope else scopeLegacy

    /** `until` 이 없을 때(무기한 — 제안 Q29). */
    const val noEnd: String = "끝나는 날이 정해지지 않았어요"

    /** `until`(서버 timestamptz 원문) → "12월 3일 14:00까지". 못 읽으면 null(줄을 빼고 이유만). null 은 [noEnd]. */
    fun untilLine(until: String?): String? {
        if (until == null) return noEnd
        val date = ServerInstant.parse(until) ?: return null
        val local = KstCalendar.localDateTime(date.timeIntervalSince1970)
        val minute = local.minute.toString().padStart(2, '0')
        return "${local.month.ordinal + 1}월 ${local.day}일 ${local.hour}:${minute}까지"
    }

    /** 이유 한 마디(빈 글자는 뺀다). */
    fun reasonLine(reason: String?): String? = reason?.trim()?.takeIf { it.isNotEmpty() }?.let { "이유: $it" }

    /** 언제까지 · 이유를 한 줄로(둘 다 없으면 null). */
    fun detail(suspension: Suspension): String? =
        listOfNotNull(untilLine(suspension.until), reasonLine(suspension.reason)).takeIf { it.isNotEmpty() }?.joinToString(" · ")
}

/** 정지 안내 띠(위험 틴트 바탕 · 금지 기호 · 제목 · 언제까지/이유 · 쉬는 것). */
@Composable
fun SuspendedBanner(suspension: Suspension, modifier: Modifier = Modifier, groupWording: Boolean = false) {
    val colors = AingTheme.colors
    Row(
        modifier
            .fillMaxWidth()
            .background(colors.danger.copy(alpha = 0.12f), RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp)
            .semantics(mergeDescendants = true) {}
            .testTag(SuspendedBannerTags.BANNER),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        AingIcon(AppIcon.Block, contentDescription = null, size = 20.dp, tint = colors.danger)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(SuspendedBannerText.title, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold), color = colors.label)
            SuspendedBannerText.detail(suspension)?.let {
                Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label, modifier = Modifier.testTag(SuspendedBannerTags.DETAIL))
            }
            // 안드로이드는 어절 단위로 꺾는다(안내 줄과 같은 규칙 — 음절 사이에서 꺾이면 "제 / 보는"이 된다). 데스크톱은 손대지 않는다.
            Text(SuspendedBannerText.scope(groupWording), style = MaterialTheme.typography.bodySmall.noticeLineBreak(), color = colors.label2)
        }
    }
}

object SuspendedBannerTags {
    const val BANNER = "suspended-banner"
    const val DETAIL = "suspended-banner-detail"
}
