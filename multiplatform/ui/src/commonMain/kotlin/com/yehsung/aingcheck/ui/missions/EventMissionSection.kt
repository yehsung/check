// 원본: Sources/check/CheckEventMissionRows.swift @ b72e9bc0(맥 0.4.0 — 미션 화면 맨 위 '크리스마스 이벤트' 묶음)
//
// 판 13(기능 조사 결재 #d_KHHsREmO0EVL "추천한 11가지부터 하기" — A01): 서버 `event_missions` 에 항목이 있을 때만(12-14 00:00 ~ 2027-01-01
// 00:00 KST) 미션 화면 **맨 위**에 카드가 선다. 줄은 누적 미션 줄([MissionRow])과 같은 뼈대다 — 아이콘 칸에 받는 캐릭터의 초상,
// 서버 제목, 진행 막대, 서버 부제 + 오른쪽 진행 숫자("7/20시간"). 상태 다섯(`EventMission.rowState`):
//   · 진행 중         — 막대 · "N/20시간".
//   · 채움(기간 중)    — 숫자 대신 오른쪽에 [받기 + 초상](루비 숫자 없음 — 개발 아잉이와 같은 단추).
//   · 받음            — 근무색 · "✓ 받음".
//   · 끝남 · 못 채움   — 줄 전체를 흐리게 · 오른쪽 '끝났어요' · 받기 없음.
//   · 끝남 · 채움      — [받기] 그대로(받기 마감 전까지 항목이 보인다 — 서버가 받아 준다).
// 받기가 실패 · 거절되면 그 줄의 부제 자리에 어휘별 짧은 안내(주황 — 스토어 eventMissionClaimFailure). 받으면 카드 아래 안내줄에
// "순록 아잉이를 받았어요! …" — 응답 뒤 줄이 사라진 거절(받기 마감 뒤)도 같은 안내줄이 말한다(줄이 없어도 카드는 그 한 줄로 선다).
// 판정은 서버다 — 이 파일은 시간을 재서 [받기]를 세우지 않는다. 제목 · 부제도 서버 글자 그대로다.
package com.yehsung.aingcheck.ui.missions

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import com.yehsung.aingcheck.core.rules.achievements.EventMission
import com.yehsung.aingcheck.core.rules.achievements.EventMissionCopy
import com.yehsung.aingcheck.core.rules.character.DevAingMission
import com.yehsung.aingcheck.core.stores.me.MeCharacterCards
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.claimEventMission
import com.yehsung.aingcheck.core.stores.me.eventMissionClaimFailure
import com.yehsung.aingcheck.core.stores.me.eventMissionRows
import com.yehsung.aingcheck.core.stores.me.isClaimingEventMission
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.shop.MeType
import com.yehsung.aingcheck.ui.shop.MeType.digits
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

object EventMissionTags {
    const val SECTION = "missions.event"
    const val NOTICE = "missions.event.notice"
    fun row(key: String) = "missions.event.row.$key"
}

/** 끝났는데 못 채운 줄의 흐림(맥 `EventMissionRowView.endedOpacity` 와 같다 — 받기가 없다, 지난 이벤트라는 것만 보인다). */
internal const val EVENT_MISSION_ENDED_ALPHA = 0.5f

/** 「크리스마스 이벤트」 카드. 줄도 안내도 없으면 카드째 없다. */
@Composable
fun MeEventMissionsSection(store: MeStore, reduceMotion: Boolean = false, frozenBurstProgress: Float? = null, modifier: Modifier = Modifier) {
    val rows = store.eventMissionRows
    val notice = store.eventMissionNotice
    if (rows.isEmpty() && notice == null) return
    val c = AingTheme.colors
    MissionCard(modifier.testTag(EventMissionTags.SECTION)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
            Text(EventMissionCopy.sectionTitle, style = MeType.headline, color = c.label, maxLines = 1, modifier = Modifier.weight(1f).semantics { heading() })
            MeText.claimPendingHint(rows.count { it.isClaimable })?.let {
                Text(it, style = MeType.footnote.copy(fontWeight = FontWeight.SemiBold).digits(), color = c.accent, maxLines = 1)
            }
        }
        if (rows.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(MeAchievementLayout.rowSpacing)) {
                rows.forEach { EventMissionRow(store, it, reduceMotion, frozenBurstProgress) }
            }
        }
        if (notice != null) {
            Text(notice, style = MeType.caption.copy(fontWeight = FontWeight.SemiBold), color = c.accent, modifier = Modifier.testTag(EventMissionTags.NOTICE))
        }
    }
}

/** 이벤트 한 줄 — 누적 미션 줄과 같은 그림([MissionRow]), 상태 다섯. */
@Composable
private fun EventMissionRow(store: MeStore, mission: EventMission, reduceMotion: Boolean, frozenBurstProgress: Float?) {
    val state = mission.rowState
    // 실패 · 거절 안내는 받은 줄엔 뜻이 없다(그 사이 다른 기기에서 받았다).
    val failure = if (state == EventMission.RowState.claimed) null else store.eventMissionClaimFailure(mission.key)
    val name = MeCharacterCards.displayName(mission.characterID)
    MissionRow(
        modifier = Modifier
            .testTag(EventMissionTags.row(mission.key))
            .then(if (state == EventMission.RowState.endedUnmet) Modifier.alpha(EVENT_MISSION_ENDED_ALPHA) else Modifier),
        icon = AppIcon.StarFill,
        portraitID = mission.characterID,
        characterClaimAccessibility = DevAingMission.claimAccessibility(name),
        title = mission.title,
        rewardChip = null,
        fraction = mission.fraction,
        isClaimed = state == EventMission.RowState.claimed,
        caption = failure ?: mission.subtitle,
        showsFailure = failure != null,
        progress = when (state) {
            EventMission.RowState.inProgress -> EventMissionCopy.count(mission)
            EventMission.RowState.endedUnmet -> EventMissionCopy.endedMark
            else -> null
        },
        claimedMark = if (state == EventMission.RowState.claimed) MeText.claimedMark else null,
        claimAmount = if (state == EventMission.RowState.claimable) 0L else null,
        claimInFlight = store.isClaimingEventMission(mission.key),
        onClaim = { store.claimEventMission(mission.key) },
        accessibility = EventMissionCopy.accessibility(mission, name),
        burst = null,
        reduceMotion = reduceMotion,
        frozenBurstProgress = frozenBurstProgress,
    )
}
