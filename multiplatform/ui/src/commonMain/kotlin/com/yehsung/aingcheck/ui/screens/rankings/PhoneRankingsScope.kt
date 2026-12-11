// 정본: .claude/mobile-design-1207/handoff/stage3-4-1211.md §1-1 · 시안 mock/s34-1211(a-r2 · s34.css .menu · .menu.scope · .mi · .ml)
//
// 〔새 디자인 3단계 · B11d〕 순위 탭 범위 고르기: 머리 오른쪽 알약 '전체 ▾'(그룹을 고르면 그 그룹 이름) → 메뉴.
// 옛 [전체 │ 내 그룹] 세그먼트 + 그룹 칩 줄을 대신한다. 고른 값의 주인은 그대로 스토어(판마다 범위 · 고른 그룹 = 지금 탭과 같은 값).
//  메뉴 차례: '전체' → 구분선 + 작은 머리 '내 그룹' → (AI 토큰 · 미니게임은) '모든 그룹' → 내 그룹들(지금 범위 목록 차례 그대로).
//  그룹이 없거나 그룹 화면 문이 닫혔으면 머리 없이 '내 그룹' 한 줄(옛 [내 그룹] 칸과 같은 값).
package com.yehsung.aingcheck.ui.screens.rankings

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.yehsung.aingcheck.core.stores.rankings.RankingsBoard
import com.yehsung.aingcheck.core.stores.rankings.RankingsScope
import com.yehsung.aingcheck.core.stores.rankings.RankingsStore
import com.yehsung.aingcheck.core.stores.rankings.RankingsText
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.ui.theme.AingType

object PhoneScopeTags {
    const val PILL = "rankings-scope-pill"
    const val MENU = "rankings-scope-menu"
    const val ALL = "rankings-scope-item:all"
    const val ALL_GROUPS = "rankings-scope-item:all-groups"
    const val MINE = "rankings-scope-item:mine"
    fun group(teamID: String): String = "rankings-scope-item:group:$teamID"
}

/** 기준 그림이 메뉴가 열린 장면을 그리게(시험만 켠다 — 앱은 늘 닫힌 채 시작). */
internal val LocalScopeMenuOpenAtStart = androidx.compose.runtime.staticCompositionLocalOf { false }

internal enum class ScopeMenuKind { All, Header, AllGroups, Mine, Group }

internal data class ScopeMenuRow(val kind: ScopeMenuKind, val label: String, val selected: Boolean = false, val teamID: String? = null) {
    val tag: String get() = when (kind) {
        ScopeMenuKind.All -> PhoneScopeTags.ALL
        ScopeMenuKind.AllGroups -> PhoneScopeTags.ALL_GROUPS
        ScopeMenuKind.Mine -> PhoneScopeTags.MINE
        ScopeMenuKind.Group -> PhoneScopeTags.group(teamID.orEmpty())
        ScopeMenuKind.Header -> "rankings-scope-header"
    }
}

/** 메뉴 줄 · 알약 글 · 고르기 — 판정은 여기 한 곳(화면은 그리기만). */
internal object PhoneScopeRules {
    fun rows(board: RankingsBoard, scope: RankingsScope, groupsOpen: Boolean, groups: List<GroupSummary>, chip: String?): List<ScopeMenuRow> = buildList {
        val mine = scope == RankingsScope.group
        add(ScopeMenuRow(ScopeMenuKind.All, RankingsText.scopeAll, selected = !mine))
        val listed = if (groupsOpen) groups else emptyList()
        if (listed.isEmpty()) {
            add(ScopeMenuRow(ScopeMenuKind.Mine, RankingsText.scopeGroup, selected = mine))
            return@buildList
        }
        add(ScopeMenuRow(ScopeMenuKind.Header, RankingsText.scopeGroup))
        if (board != RankingsBoard.league) add(ScopeMenuRow(ScopeMenuKind.AllGroups, RankingsText.allGroupsChip, selected = mine && chip == null))
        for (g in listed) {
            add(ScopeMenuRow(ScopeMenuKind.Group, g.name?.takeIf { it.isNotEmpty() } ?: RankingsText.scopeGroup, selected = mine && chip == g.teamId, teamID = g.teamId))
        }
    }

    fun rows(store: RankingsStore): List<ScopeMenuRow> = rows(store.board, store.currentScope, store.groupsOpen, store.myGroups, store.selectedChipGroupID)

    /** 알약 글 = 고른 줄 글('전체' · 그룹 이름 · '모든 그룹'). 고른 줄이 없으면(그룹 범위인데 고른 그룹 없음) '내 그룹'. */
    fun pillLabel(rows: List<ScopeMenuRow>): String = rows.firstOrNull { it.selected && it.kind != ScopeMenuKind.Header }?.label ?: RankingsText.scopeGroup

    fun apply(store: RankingsStore, row: ScopeMenuRow) {
        when (row.kind) {
            ScopeMenuKind.All -> store.selectScope(RankingsScope.all)
            ScopeMenuKind.Mine -> store.selectScope(RankingsScope.group)
            ScopeMenuKind.AllGroups -> {
                store.selectScope(RankingsScope.group)
                store.selectChip(null)
            }
            ScopeMenuKind.Group -> {
                store.selectScope(RankingsScope.group)
                store.selectChip(row.teamID)
            }
            ScopeMenuKind.Header -> Unit
        }
    }
}

/**
 * 머리 오른쪽 알약(§1-1 PickChip): 최소 44 · 면 `surface` + 테 · 글 15/500 `label`(길면 말줄임 — 최대 200) + ▾ 15 `label2`.
 * 화면 읽기: '순위 범위, 전체' · 누르기 설명 '범위 바꾸기'.
 */
@Composable
internal fun PhoneScopePill(store: RankingsStore, modifier: Modifier = Modifier) {
    val c = AingTheme.colors
    val rows = PhoneScopeRules.rows(store)
    val label = PhoneScopeRules.pillLabel(rows)
    val openAtStart = LocalScopeMenuOpenAtStart.current
    var open by remember { mutableStateOf(openAtStart) }
    Box(modifier) {
        Row(
            Modifier.heightIn(min = 44.dp).widthIn(max = 200.dp).clip(CircleShape).background(c.surface, CircleShape).glassEdge(CircleShape)
                .clickable(role = Role.DropdownList, onClickLabel = RankingsText.scopeMenuHint) { open = true }
                .testTag(PhoneScopeTags.PILL)
                .semantics { contentDescription = "${RankingsText.scopeMenuLabel}, $label" }
                .padding(start = 16.dp, end = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                label, Modifier.weight(1f, fill = false), style = AingType.type15.copy(fontWeight = FontWeight.Medium), color = c.label,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
            AingIcon(AppIcon.ExpandMore, contentDescription = null, size = 15.dp, tint = c.label2)
        }
        if (open) {
            PhoneScopeMenu(rows, onDismiss = { open = false }) { row ->
                open = false
                PhoneScopeRules.apply(store, row)
            }
        }
    }
}

/** 알약 아래(사이 6) · 오른쪽 끝을 알약 오른쪽 끝에 맞춘다(알약이 화면 오른쪽 16 안 — 메뉴도 오른쪽 16). */
private class BelowEndPosition(private val gapPx: Int) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val x = (anchorBounds.right - popupContentSize.width).coerceIn(0, maxOf(0, windowSize.width - popupContentSize.width))
        return IntOffset(x, anchorBounds.bottom + gapPx)
    }
}

/** 메뉴 판(§1-1 · .menu): 너비 236 · `radius` 18 · 안쪽 위아래 6 · 면 `menuSurface` + 그림자 + 테. 밖을 누르면 닫힌다. */
@Composable
internal fun PhoneMenuSurface(modifier: Modifier = Modifier, width: androidx.compose.ui.unit.Dp = 236.dp, content: @Composable () -> Unit) {
    val c = AingTheme.colors
    val shape = RoundedCornerShape(18.dp)
    Column(
        modifier.width(width).shadow(20.dp, shape, ambientColor = c.menuShadow, spotColor = c.menuShadow)
            .clip(shape).background(c.menuSurface, shape).border(AingDimens.hairline, c.menuRing, shape)
            .padding(vertical = 6.dp),
    ) { content() }
}

@Composable
private fun PhoneScopeMenu(rows: List<ScopeMenuRow>, onDismiss: () -> Unit, pick: (ScopeMenuRow) -> Unit) {
    val c = AingTheme.colors
    val gap = with(LocalDensity.current) { 6.dp.roundToPx() }
    Popup(popupPositionProvider = remember(gap) { BelowEndPosition(gap) }, onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
        PhoneMenuSurface(Modifier.testTag(PhoneScopeTags.MENU)) {
            for (row in rows) {
                if (row.kind == ScopeMenuKind.Header) {
                    Column(Modifier.fillMaxWidth().padding(top = 6.dp)) {
                        Box(Modifier.fillMaxWidth().height(AingDimens.hairline).background(c.separator))
                        Text(
                            row.label, Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 4.dp).semantics { heading() },
                            style = AingType.type12, color = c.label3, maxLines = 1,
                        )
                    }
                    continue
                }
                Row(
                    Modifier.fillMaxWidth().height(46.dp)
                        .clickable(role = Role.Button) { pick(row) }
                        .testTag(row.tag)
                        .semantics { selected = row.selected }
                        .padding(horizontal = 16.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    if (row.selected) AingIcon(AppIcon.Check, contentDescription = null, size = 18.dp, tint = c.accent) else Spacer(Modifier.size(18.dp))
                    Text(
                        row.label, Modifier.weight(1f), style = AingType.type16.copy(fontWeight = FontWeight.Medium), color = c.label,
                        maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}
