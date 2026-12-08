// 〔판 13 · A02〕 본인 루비 내역 화면 — 결재 #d_KHHsREmO0EVL 추천 11 A02 · 계약 .claude/feature-survey-1206/server/A02-ruby-ledger-page-contract.md
// 문은 상점 막대의 루비와 상점 맨 위 '루비 내역 ›' 줄. 판정은 스토어(RubyLedgerStore) · 글자 규칙은 RubyLedgerRules(아이폰 · 맥이 맞출 값).
package com.yehsung.aingcheck.ui.shop

import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.heightIn
import com.yehsung.aingcheck.ui.components.kit.RowChevron
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.components.kit.SubpageHeader
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.me.RubyLedgerPhase
import com.yehsung.aingcheck.core.stores.me.RubyLedgerRules
import com.yehsung.aingcheck.core.stores.me.RubyLedgerSection
import com.yehsung.aingcheck.core.stores.me.RubyLedgerStore
import com.yehsung.aingcheck.core.stores.me.RubyLedgerText
import com.yehsung.aingcheck.core.wire.models.RubyLedgerItem
import com.yehsung.aingcheck.ui.components.RubyBalanceChip
import com.yehsung.aingcheck.ui.components.RubyChipStyle
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.shop.MeType.digits
import com.yehsung.aingcheck.ui.shop.MeType.weight
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.filter
import kotlinx.datetime.TimeZone

object RubyLedgerTags {
    const val SCREEN = "ruby-ledger"
    const val LIST = "ruby-ledger.list"
    const val BALANCE = "ruby-ledger.balance"
    const val EMPTY = "ruby-ledger.empty"
    const val UNAVAILABLE = "ruby-ledger.unavailable"
    const val FAILED = "ruby-ledger.failed"
    const val MORE_FAILED = "ruby-ledger.more-failed"
    const val END = "ruby-ledger.end"
    /** 상점 맨 위 '루비 내역 ›' 줄. */
    const val SHOP_ENTRY = "shop.ruby-ledger"
    /** 상점 막대의 루비 칩(누르면 내역). */
    const val SHOP_CHIP = "shop.ruby-chip"
    fun row(id: Long) = "ruby-ledger.row.$id"
    fun day(key: String) = "ruby-ledger.day.$key"
}

/** 끝에서 이만큼 남으면 다음 쪽을 부른다. */
private const val PREFETCH_ROWS = 6

/**
 * @param nowEpochSeconds 날짜 머리('오늘' · '어제')의 기준(조립은 세션 시계 — 시험이 고정한다).
 * @param zone 줄 옆 시각의 시간대(기기).
 * @param knownBalance 앱이 이미 아는 잔액(상점 · 나 탭의 루비). 내역 첫 쪽이 balance 를 주기 전 · '볼 수 없어요' · 실패일 때 대신 보인다 — 둘 다 모르면 잔액 칸을 뺀다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RubyLedgerScreen(
    store: RubyLedgerStore,
    onBack: (() -> Unit)?,
    nowEpochSeconds: () -> Double,
    modifier: Modifier = Modifier,
    zone: TimeZone = TimeZone.currentSystemDefault(),
    knownBalance: Long? = null,
) {
    val c = AingTheme.colors
    LaunchedEffect(store) { store.open() }
    Scaffold(
        modifier.testTag(RubyLedgerTags.SCREEN),
        containerColor = c.background,
        topBar = {
            // 〔새 디자인 2단계 · C12〕 하위 머리줄: 왼쪽 유리 원 뒤로 · 가운데 제목 17/600 · 오른쪽 한 자리.
            SubpageHeader(
                RubyLedgerText.title,
                Modifier.background(c.background),
                onBack = onBack,
            )
        },
    ) { inner -> RubyLedgerContent(store, nowEpochSeconds, zone, contentPadding = inner, knownBalance = knownBalance) }
}

/** 본문(막대 없이 — 스냅숏이 이것만 그린다). */
@Composable
fun RubyLedgerContent(
    store: RubyLedgerStore,
    nowEpochSeconds: () -> Double,
    zone: TimeZone,
    modifier: Modifier = Modifier,
    contentPadding: PaddingValues = PaddingValues(0.dp),
    listState: LazyListState = rememberLazyListState(),
    knownBalance: Long? = null,
) {
    val c = AingTheme.colors
    val sections = remember(store.items) { RubyLedgerRules.sections(store.items, nowEpochSeconds()) }
    // 끝 근처 = 받은 줄 가운데 끝 [PREFETCH_ROWS] 줄이나 맨 끝 칸이 **화면에 실제로 놓였다**. 줄 번호로 재지 않는다 — 첫 쪽이 막 붙은 순간의
    // 배치는 아직 '불러오는 중' 두 칸짜리 옛 배치라 번호로 재면 맨 위에서도 끝 근처로 읽혀 둘째 쪽을 곧바로 부른다(12-06 시험이 잡음).
    val tailKeys = remember(sections) { sections.flatMap { it.items }.takeLast(PREFETCH_ROWS).mapTo(HashSet()) { "row-${it.id}" } }
    val nearEnd by remember(listState, tailKeys) {
        derivedStateOf { listState.layoutInfo.visibleItemsInfo.any { it.key == "footer" || it.key in tailKeys } }
    }
    // 새 쪽이 붙으면 끝 줄이 바뀌어 다시 잰다 — 쪽이 짧아 화면이 안 찼으면 한 번 더 부른다.
    LaunchedEffect(listState, tailKeys) {
        snapshotFlow { nearEnd }.distinctUntilChanged().filter { it }.collect { store.loadMore() }
    }

    LazyColumn(
        modifier.fillMaxSize().testTag(RubyLedgerTags.LIST),
        state = listState,
        contentPadding = PaddingValues(
            start = AingDimens.sideMargin, end = AingDimens.sideMargin,
            top = contentPadding.calculateTopPadding() + AingDimens.rowSpacing,
            bottom = contentPadding.calculateBottomPadding() + AingDimens.space6,
        ),
    ) {
        // 줄 하나가 LazyColumn 항목 하나다(날짜 하나를 한 덩어리로 묶으면 그 덩어리가 화면보다 커도 '끝 근처'로 읽혀 다음 쪽을 잇달아 부른다).
        (store.balance ?: knownBalance)?.let { balance -> item(key = "balance") { BalanceCard(balance) } }
        when (store.phase) {
            RubyLedgerPhase.idle, RubyLedgerPhase.loading -> item(key = "loading") { MeCard(Modifier.padding(top = AingDimens.rowSpacing)) { MeLoadingRow(RubyLedgerText.loading) } }
            RubyLedgerPhase.failed -> item(key = "failed") {
                MeCard(Modifier.padding(top = AingDimens.rowSpacing).testTag(RubyLedgerTags.FAILED)) {
                    MeLoadFailureRow(RubyLedgerText.failed, isRetrying = store.isRefreshing, retry = store::open)
                }
            }
            RubyLedgerPhase.unavailable -> item(key = "unavailable") { CenterNote(RubyLedgerText.unavailable, RubyLedgerTags.UNAVAILABLE) }
            RubyLedgerPhase.loaded -> {
                if (sections.isEmpty()) {
                    item(key = "empty") { CenterNote(RubyLedgerText.empty, RubyLedgerTags.EMPTY) }
                } else {
                    for (section in sections) {
                        // 같은 날이 떨어져 두 번 와도(서버 순서가 시각과 어긋난 줄) 키가 겹치지 않게 첫 줄 id 를 붙인다.
                        val head = section.items.first().id
                        item(key = "day-${section.key}-$head") { DayHeader(section) }
                        itemsIndexed(section.items, key = { _, row -> "row-${row.id}" }) { index, row ->
                            LedgerRow(row, zone, first = index == 0, last = index == section.items.lastIndex)
                        }
                    }
                    item(key = "footer") {
                        Box(Modifier.padding(top = AingDimens.rowSpacing)) {
                        when {
                            store.isLoadingMore -> MeLoadingRow(RubyLedgerText.loadingMore)
                            store.moreFailed -> Box(Modifier.testTag(RubyLedgerTags.MORE_FAILED)) {
                                MeLoadFailureRow(RubyLedgerText.moreFailed, retry = store::retryMore)
                            }
                            !store.hasMore -> Text(
                                RubyLedgerText.end, style = MeType.footnote, color = c.label3Text, textAlign = TextAlign.Center,
                                modifier = Modifier.fillMaxWidth().padding(vertical = AingDimens.space2).testTag(RubyLedgerTags.END),
                            )
                            else -> Box(Modifier)
                        }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun BalanceCard(balance: Long) {
    val c = AingTheme.colors
    MeCard(Modifier.testTag(RubyLedgerTags.BALANCE)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
            Text(RubyLedgerText.balanceCaption, style = MeType.subheadline, color = c.label2, modifier = Modifier.weight(1f))
            RubyBalanceChip(balance, rememberRuby(RubyChipStyle.Large.gem.value), style = RubyChipStyle.Large)
        }
    }
}

@Composable
private fun DayHeader(section: RubyLedgerSection) {
    Text(
        section.label,
        style = MeType.footnote.weight(FontWeight.SemiBold),
        color = AingTheme.colors.label2,
        modifier = Modifier
            .padding(start = AingDimens.titleMargin - AingDimens.sideMargin, top = AingDimens.space5, bottom = 6.dp)
            .semantics { heading() }
            .testTag(RubyLedgerTags.day(section.key)),
    )
}

/** 날짜 묶음의 한 줄 — 첫 줄은 위 모서리, 끝 줄은 아래 모서리를 둥글게(묶음 전체가 한 장의 판으로 보이게). 끝 줄이 아니면 아래 가는 선. */
@Composable
private fun LedgerRow(item: RubyLedgerItem, zone: TimeZone, first: Boolean, last: Boolean) {
    val c = AingTheme.colors
    val r = AingDimens.groupRadius
    val shape = RoundedCornerShape(topStart = if (first) r else 0.dp, topEnd = if (first) r else 0.dp, bottomStart = if (last) r else 0.dp, bottomEnd = if (last) r else 0.dp)
    Column(Modifier.fillMaxWidth().background(c.surface, shape)) {
        LedgerRowBody(item, zone)
        if (!last) HorizontalDivider(Modifier.padding(start = AingDimens.cardPadding), thickness = AingDimens.hairline, color = c.separator)
    }
}

@Composable
private fun LedgerRowBody(item: RubyLedgerItem, zone: TimeZone) {
    val c = AingTheme.colors
    val extra = RubyLedgerRules.extraText(item)
    val time = RubyLedgerRules.timeText(item, zone)
    val description = RubyLedgerRules.accessibility(item, extra, time)
    Row(
        Modifier
            .fillMaxWidth()
            // testTag 는 clearAndSetSemantics 앞에(뒤에 두면 지워진다 — memory compose-sheet-window-test-traps).
            .testTag(RubyLedgerTags.row(item.id))
            .clearAndSetSemantics { contentDescription = description }
            // 〔새 디자인 2단계 · C09〕 두 줄 줄 = 최소 56.
            .heightIn(min = AingDimens.rowHeightTwoLine)
            .padding(horizontal = AingDimens.cardPadding, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(AingDimens.space2),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(RubyLedgerRules.title(item), style = AingType.type16.copy(fontWeight = FontWeight.Medium), color = c.label, maxLines = 2)
            val sub = listOfNotNull(extra, time.takeIf { it.isNotEmpty() }).joinToString(" · ")
            if (sub.isNotEmpty()) Text(sub, style = AingType.type13, color = c.label2, maxLines = 2)
        }
        Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                RubyLedgerRules.amountText(item.delta),
                style = MeType.rowTitle.digits().weight(FontWeight.SemiBold),
                // 〔새 디자인 2단계 · SCREENS §5〕 받음 + = accent · 씀 − = label2(근무 초록은 근무 몫이다).
                color = if (RubyLedgerRules.isGain(item.delta)) c.accent else c.label2,
            )
            item.balanceAfter?.let { Text(RubyLedgerText.balanceAfter(it), style = MeType.caption.digits(), color = c.label3Text) }
        }
    }
}

@Composable
private fun CenterNote(text: String, tag: String) {
    Text(
        text, style = MeType.subheadline, color = AingTheme.colors.label2, textAlign = TextAlign.Center,
        modifier = Modifier.fillMaxWidth().padding(vertical = AingDimens.space6).testTag(tag),
    )
}

/** 상점 맨 위 '루비 내역 ›' 줄(상점 막대의 루비 칩과 같은 문). */
@Composable
fun RubyLedgerEntryRow(onOpen: () -> Unit, modifier: Modifier = Modifier) {
    val c = AingTheme.colors
    // 〔새 디자인 2단계 · C09〕 ListCard 한 줄 50 — 맨 기호 22 `label3`(타일 · 강조색 없음) · 16/500 · ›.
    val shape = RoundedCornerShape(AingDimens.radiusCard)
    Row(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(c.surface, shape)
            .glassEdge(shape)
            .clickable(role = Role.Button, onClick = onOpen)
            .testTag(RubyLedgerTags.SHOP_ENTRY)
            .heightIn(min = AingDimens.rowHeight)
            .padding(horizontal = AingDimens.cardPadding),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        AingIcon(AppIcon.History, contentDescription = null, size = 22.dp, tint = c.label3)
        Text(RubyLedgerText.entry, style = AingType.type16.copy(fontWeight = FontWeight.Medium), color = c.label, modifier = Modifier.weight(1f))
        RowChevron()
    }
}
