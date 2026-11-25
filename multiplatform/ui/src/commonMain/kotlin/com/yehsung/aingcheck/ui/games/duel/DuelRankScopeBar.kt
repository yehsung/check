// 계약: server-contract.md §3-9 `*_ranking(p_protocol, p_scope, p_team_id)` · §13-6 G(서명) · §13-6 H(반환 모양 그대로 — global 은 내가 안 켰으면
//       빈 배열, need_opt_in 은 클라가 내 스위치로) · §13-7(rank.duel.{group,global}) (g1) · layout-B.md '대결 순위에도 [전체 | 내 그룹] 칩' ·
//       WBS WP-05(범위 칸 · DuelGroupState.setRankQuery) · WP-10(스위치 한 쌍)
//
// 〔판 10 · WP-10〕 게임 탭 대결 순위 8종의 범위 한 쌍 [전체 | 내 그룹]. 순위 절 맨 위에 한 줄로 끼운다 — 고르면 그 게임 스토어의
// `duelGroup.setRankQuery` 가 질의를 바꾸고(바뀌었을 때만) 절이 준 [onReload] 로 순위를 다시 읽는다. [전체] 인데 내가 대결 '전체 순위 공개'를
// 안 켰다고 알면 켜기 안내(→ `set_rank_visibility('duel','global',true)` → 다시 읽기). 〔WP-10 검토〕 그 안내가 서면 순위 목록 자리는 비운다(토큰 · 미니게임
// 판과 같은 꼴 — 안내 한 장만): 절은 [DuelRankScopeBar] 의 돌려준 값(true = 안내가 섰다)을 보고 목록을 그리지 않는다. 스토어도 그때는 묻지 않는다
// (`DuelGroupState.rankNeedsOptIn` — 서버는 빈 배열뿐, §13-6 H).
// 그리는 조건: 조립이 순위 스위치 한 벌을 넣었고([LocalDuelRankScope] — Android 폰만) · 전체 순위 문(group ∧ groups_ui ∧ global_rank)이 열렸을 때.
// legacy · Windows · 시험 조립은 아무것도 그리지 않는다(판 9 화면 · 지금 본문 `{p_protocol}`).
package com.yehsung.aingcheck.ui.games.duel

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.ProvidableCompositionLocal
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.games.DuelGroupState
import com.yehsung.aingcheck.core.stores.rankings.RankSwitchesStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsScope
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.wire.games.DuelRankQuery
import com.yehsung.aingcheck.core.wire.games.DuelRankScope
import com.yehsung.aingcheck.core.wire.models.RankBoardKind
import com.yehsung.aingcheck.core.wire.models.RankScope
import com.yehsung.aingcheck.ui.screens.rankings.OptInCard
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.launch

/** 대결 순위 범위의 재료(순위 스위치 한 벌) — Android 조립이 넣는다. 없으면 범위 칸을 그리지 않는다. */
val LocalDuelRankScope: ProvidableCompositionLocal<RankSwitchesStore?> = staticCompositionLocalOf { null }

object DuelRankScopeTags {
    fun segment(scope: RankingsScope): String = "duel-rank-scope:${scope.rawValue}"
    const val OPT_IN = "duel-rank-opt-in"
}

/** 범위 칸 판정(순수 — 시험이 잰다). */
object DuelRankScopeRules {
    /** 지금 질의가 어느 칸인가 — `global` 이면 [전체], 그 밖(legacy 질의 = group 모드 서버 기본 'group' · group)은 [내 그룹]. */
    fun selected(query: DuelRankQuery): RankingsScope = if (query.scope == DuelRankScope.global) RankingsScope.all else RankingsScope.group

    /** 칸 → 질의. [내 그룹] 은 내 모든 그룹(p_team_id 없음 — 가정 A-11). */
    fun query(scope: RankingsScope): DuelRankQuery = when (scope) {
        RankingsScope.all -> DuelRankQuery.global
        RankingsScope.group -> DuelRankQuery.group()
    }

    /** 켜기 안내를 그리는가 — [전체] 이고 내 대결 '전체 순위 공개'가 꺼졌다고 안다(모르면 그리지 않는다). */
    fun needsOptIn(query: DuelRankQuery, switches: RankSwitchesStore): Boolean =
        query.scope == DuelRankScope.global && switches.knowsGlobalOff(RankBoardKind.duel)

    /** 칸을 고른다 — 질의가 바뀌었으면 true(부르는 쪽이 다시 읽는다). */
    fun select(duelGroup: DuelGroupState, scope: RankingsScope): Boolean = duelGroup.setRankQuery(query(scope))
}

/**
 * 켜기 안내가 설 자리인가(그리지 않고 판정만 — 갈래마다 머리를 따로 그리는 절이 목록을 고르기 전에 묻는다). [DuelRankScopeBar] 가 돌려주는 값과 같은 조건.
 */
@Composable
fun duelRankShowsOptIn(duelGroup: DuelGroupState): Boolean {
    val switches = LocalDuelRankScope.current ?: return false
    val gate by switches.context.serverGate.stateFlow.collectAsState()
    return gate.globalRankOpen && DuelRankScopeRules.needsOptIn(duelGroup.rankQuery, switches)
}

/**
 * 순위 절 맨 위 [전체 | 내 그룹] 한 줄(+ 켜기 안내). 조건이 맞지 않으면 아무것도 그리지 않는다.
 * @return 켜기 안내를 그렸다(true) — 절은 그때 순위 목록 · 빈 표 · 불러오는 중을 그리지 않는다(안내 한 장만).
 */
@Composable
fun DuelRankScopeBar(duelGroup: DuelGroupState, modifier: Modifier = Modifier, onReload: suspend () -> Unit): Boolean {
    val switches = LocalDuelRankScope.current ?: return false
    val gate by switches.context.serverGate.stateFlow.collectAsState()
    if (!gate.globalRankOpen) return false
    val scope = rememberCoroutineScope()
    LaunchedEffect(switches) { switches.refreshIfStale() }
    val selected = DuelRankScopeRules.selected(duelGroup.rankQuery)
    val showsOptIn = DuelRankScopeRules.needsOptIn(duelGroup.rankQuery, switches)
    val colors = AingTheme.colors
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            Modifier.background(colors.fill, CircleShape).padding(2.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            for (option in RankingsScope.entries) {
                val isSelected = option == selected
                Box(
                    Modifier
                        .clip(CircleShape)
                        .background(if (isSelected) colors.accentTint else Color.Transparent, CircleShape)
                        .border(1.dp, if (isSelected) colors.accentLine else Color.Transparent, CircleShape)
                        .heightIn(min = 26.dp)
                        .clickable(role = Role.Button) { if (DuelRankScopeRules.select(duelGroup, option)) scope.launch { onReload() } }
                        .testTag(DuelRankScopeTags.segment(option))
                        .semantics {
                            contentDescription = RankingsText.scopeTitle(option)
                            this.selected = isSelected
                        }
                        .padding(horizontal = 12.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        RankingsText.scopeTitle(option), style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = if (isSelected) colors.accent else colors.label2, maxLines = 1,
                    )
                }
            }
        }
        if (showsOptIn) {
            OptInCard(
                saving = switches.isSaving(RankBoardKind.duel, RankScope.global), notice = switches.notice,
                modifier = Modifier.testTag(DuelRankScopeTags.OPT_IN),
            ) {
                scope.launch { if (switches.set(RankBoardKind.duel, RankScope.global, true)) onReload() }
            }
        }
    }
    return showsOptIn
}
