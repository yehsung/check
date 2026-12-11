// 원본: Sources/CheckMobileKit/Messages/MessagesComposerView.swift @ 3bd04bd (MessagesStickerSheet · MessagesStickerCell)
// 원본: Sources/CheckMobileKit/Messages/MessagesNewConversationSheet.swift @ 3bd04bd
// 원본: Sources/CheckMobileKit/Messages/MessagesMegaphoneSheet.swift @ 3bd04bd
//
// 메시지 탭의 시트 셋: 아잉이 이모티콘 고르기 · 새 대화(사람 찾기) · 확성기(2단 확인). 시트 껍데기(ModalBottomSheet · 내비 대화상자)는
// 부르는 쪽(대화 화면 · Android 진입 함수)이 정하고, 여기는 내용만 그린다.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.core.rules.text.AingSticker
import com.yehsung.aingcheck.core.rules.text.AingStickerText
import com.yehsung.aingcheck.core.rules.text.MegaphoneFeedText
import com.yehsung.aingcheck.core.rules.text.MegaphoneText
import com.yehsung.aingcheck.core.stores.messages.MessagesComposerRules
import com.yehsung.aingcheck.core.stores.messages.MessagesFocusText
import com.yehsung.aingcheck.core.stores.messages.MessagesPresenceFilter
import com.yehsung.aingcheck.core.stores.messages.MessagesPresenceFilterText
import com.yehsung.aingcheck.core.stores.messages.MessagesReachText
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.MobileLoadText
import com.yehsung.aingcheck.core.stores.messages.PresenceStatus
import com.yehsung.aingcheck.core.wire.CenterLabel
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryEntry
import com.yehsung.aingcheck.ui.components.RubyBalanceChip
import com.yehsung.aingcheck.ui.components.RubyChipStyle
import com.yehsung.aingcheck.ui.components.rememberRubyArt
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.EmptyStateView
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.LoadingRow
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.PersonAvatar
import com.yehsung.aingcheck.ui.screens.session.kit.PersonName
import com.yehsung.aingcheck.ui.screens.session.kit.personFocusChip
import com.yehsung.aingcheck.ui.screens.session.kit.SheetHeader
import com.yehsung.aingcheck.ui.screens.session.kit.StickerArtState
import com.yehsung.aingcheck.ui.screens.session.kit.hairlineBorder
import com.yehsung.aingcheck.ui.screens.session.kit.isComposing
import com.yehsung.aingcheck.ui.screens.session.kit.rememberNow
import com.yehsung.aingcheck.ui.screens.session.kit.rememberStickerArt
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

// ---------------------------------------------------------------- 이모티콘

/**
 * 아잉이 이모티콘 고르는 시트(1.0.12). 여섯 칸은 `AingSticker.entries` **선언 순서 그대로**다(사용자가 보는 차례).
 * INV-MessagesComposerView-7534e297 이식: 이 시트는 입력칸 초안을 한 글자도 건드리지 않는다 — setDraft·drafts 를 부르지 않고, 보내는 문은
 *   store.sendSticker 하나다(그 안에서도 초안을 읽지도 쓰지도 않는다 — 맥에서 이모티콘을 보내면 쓰던 글이 사라진 결함). 키보드 포커스도 빼앗지 않는다.
 * INV-MessagesComposerView-8ec8793d 이식: 못 보내는 상태(왕복 중)에서 고르면 조용히 닫지 않는다 — 시트를 연 채 까닭 한 줄(sendingNowNotice)을 세운다.
 *   그 한 줄은 스토어가 아니라 이 시트가 든다(sendNotices 는 스토어 파일 안으로 닫혀 있고, 보여야 하는 자리는 손가락이 있는 이 시트다).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun MessagesStickerSheet(store: MessagesStore, peerID: String, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    var notice by remember(peerID) { mutableStateOf<String?>(null) }
    val art = rememberStickerArt()
    Column(modifier.fillMaxWidth().background(colors.background).testTag(MessagesTags.STICKER_SHEET)) {
        SheetHeader(AingStickerText.gridTitle, onClose, closeLabel = AingStickerText.closeGridLabel)
        Column(Modifier.padding(horizontal = AingDimens.sideMargin).padding(bottom = AingDimens.space6), verticalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            // 집중이 막고 있으면(판 7) 고르기 **전에** 그 사유가 선다(입력줄 사유 줄은 이 시트 뒤에 가린다). 고른 뒤의 한 줄보다 앞이다.
            // 〔판 10 · WP-11〕 막힘 사유(정지 · 탈퇴 · 같은 그룹 아님)가 집중보다 앞선다 — 입력줄과 같은 한 줄(store.composerNotice).
            store.composerNotice(peerID, notice)?.let { InlineNotice(it, NoticeKind.Warning) }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(AingDimens.space3), verticalArrangement = Arrangement.spacedBy(AingDimens.space3), maxItemsInEachRow = 3) {
                for (sticker in AingSticker.entries) {
                    StickerCell(sticker, art, Modifier.weight(1f)) {
                        if (store.sendSticker(sticker, peerID)) {
                            notice = null
                            onClose()
                        } else {
                            // 까닭은 집중이 먼저다(판 7 — 맥 blockedHelp 짝): "보내는 중"으로 접으면 다시 누르면 될 것처럼 읽힌다. 집중 사유는 위 줄이
                            // 스토어에서 **바로** 읽으므로 여기 적어 두지 않는다 — 적어 두면 집중이 풀린 뒤에도 옛 사유가 남는다.
                            notice = if (store.focusBlock(peerID) == null && store.sendBlock(peerID) == null) AingStickerText.sendingNowNotice else null
                        }
                    }
                }
            }
        }
    }
}

/** 그리드 한 칸. 그림을 못 읽으면 **이름 글자**로 접는다(빈 칸 금지). 라벨은 칸(단추)이 든다 — 그림은 꾸밈용. 〔다음 판〕 그룹 대화방 시트도 쓴다. */
@Composable
internal fun StickerCell(sticker: AingSticker, art: StickerArtState, modifier: Modifier, onClick: () -> Unit) {
    val colors = AingTheme.colors
    val image = (art as? StickerArtState.Ready)?.art?.get(sticker)
    Box(
        modifier
            .height(88.dp)
            .background(colors.fill, RoundedCornerShape(AingDimens.innerRadius))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = AingStickerText.accessibilityLabel(sticker) }
            .testTag(MessagesTags.stickerCell(sticker.rawValue)),
        contentAlignment = Alignment.Center,
    ) {
        when {
            image != null -> Image(image, contentDescription = null, modifier = Modifier.padding(4.dp).size(80.dp))
            art is StickerArtState.Ready -> Text(sticker.label, style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = colors.label)
            else -> Unit
        }
    }
}

// ---------------------------------------------------------------- 새 대화

/** 새 대화 시트 글자(Swift 화면 리터럴). */
object NewConversationText {
    const val title = "새 대화"
    const val search = "이름 검색"
    const val loadFailed = "사람 목록을 불러오지 못했어요"
    const val nobody = "대화할 사람이 아직 없어요"
    fun notFound(query: String): String = "‘$query’ 이름을 찾지 못했어요"
    const val searchHint = "이름이나 초성(예: ㅎㄱ)으로 찾아보세요"
    fun workingGroup(count: Int): String = "근무 중 $count"
    const val othersGroup = "근무 안 함"
    const val footnote = "근무 중이 아니어도 메시지를 보낼 수 있어요"
}

/**
 * 사람 찾기 시트(검색 · 근무 중 / 근무 안 함 두 묶음 · 정렬은 스토어 filteredDirectory — 네 무리 · 이름순).
 * 〔판 10 · WP-11〕 group 모드: 두 묶음 대신 **그룹마다 절**(team_mine 순서 · 그룹 이름 · 사람 수, 여러 그룹 사람은 처음 겹치는 그룹 절에만 — A-12).
 * 절 안 순서 · 근무 칸 · 이름 찾기(AND)는 그대로. 그룹이 하나도 없으면(개인) 사람 목록 대신 '그룹에 들어가면 대화할 사람이 보여요'. legacy 는 판 9 그대로.
 */
@Composable
fun MessagesNewConversationSheet(store: MessagesStore, onSelect: (String) -> Unit, onClose: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val query = rememberTextFieldState()
    // 서버 문(모드) · 내 소속(team_mine 순서)은 StateFlow 다 — 바뀌면 다시 그린다.
    store.context.serverGate.stateFlow.collectAsState().value
    // 〔판 10 · WP-11〕 시트가 떠 있는 동안 모드가 바뀌면(켜는 날) 그 모드의 명부를 다시 받는다(모드가 그대로면 판 9 처럼 한 번).
    LaunchedEffect(store, store.isGroupMode) { store.loadDirectory() }
    store.context.sessionStore.profileFlow.collectAsState().value
    val q = query.text.toString()
    // 이름 찾기 + 거르기 칸(판 9 · 아이폰 1.0.19 777a0e31 · 맥 0.3.87 '전체 · 근무중 · 자리비움') — 빼기만, 순서 그대로.
    val people = store.visibleDirectory(q)
    val presence = store.directoryPresenceFilter
    val working = people.filter { it.isWorking }
    val others = people.filter { !it.isWorking }
    // 〔판 10 · WP-11〕 group 모드 절(null = legacy 두 묶음).
    val sections = store.directorySections(people)
    // 집중 중인 사람은 **한 번** 받아 줄마다 묻는다 — 출처는 [보내기] 잠금과 같은 MessagesStore.focusedPeerIDs 하나다(차단 거르기도 거기서 ·
    // 게이트가 꺼진 조립은 빈 집합).
    val focused = store.focusedPeerIDs
    Column(modifier.fillMaxWidth().background(colors.background).testTag(MessagesTags.NEW_CONVERSATION_SHEET)) {
        SheetHeader(NewConversationText.title, onClose)
        AingTextInput(
            query, NewConversationText.search,
            Modifier.padding(horizontal = AingDimens.sideMargin).fillMaxWidth()
                .background(colors.fill, RoundedCornerShape(AingDimens.innerRadius)).padding(horizontal = 12.dp, vertical = 10.dp),
            tag = MessagesTags.NEW_CONVERSATION_SEARCH,
        )
        LazyColumn(Modifier.fillMaxWidth().padding(top = 8.dp)) {
            when {
                // 〔판 10 · WP-11〕 group 모드 개인 — 대화할 사람은 그룹 사람뿐이다(명부 = reach__peers).
                store.isDirectoryPersonal -> item("personal") {
                    Box(Modifier.testTag(MessagesReachTags.PERSONAL_DIRECTORY)) {
                        EmptyStateView(sf("person.2", AppIcon.Group), MessagesReachText.personalDirectory, null)
                    }
                }
                // 〔판 10 · WP-11〕 다른 모드의 명부만 쥐고 다시 받기에 실패했어도 실패 화면(옛 명부를 그리지 않는다 — 아래 줄).
                store.directoryFailed && (store.directory.isEmpty() || !store.directoryIsCurrentMode) -> item("failed") {
                    EmptyStateView(sf("exclamationmark.triangle", AppIcon.Warning), NewConversationText.loadFailed, MobileLoadText.checkConnection,
                        // 명부 둘(메시지 + 지금 탭)을 받는다 — 메시지 명부만 받으면 지금 탭이 쥔 옛 집중 값이 이긴다(refreshPeopleDirectories · 검토 F5).
                        MobileLoadText.retry, { store.refreshPeopleDirectories() })
                }
                // 〔판 10 · WP-11〕 다른 모드에서 받은 명부(켜는 날 직전의 legacy 명부)는 그리지 않고 새 명부를 기다린다.
                !store.directoryLoaded || !store.directoryIsCurrentMode -> item("loading") { Box(Modifier.padding(horizontal = AingDimens.sideMargin)) { LoadingRow() } }
                people.isEmpty() -> {
                    if (store.directory.isNotEmpty()) item("presence") { PresenceFilterRow(presence) { store.selectDirectoryPresenceFilter(it) } }
                    item("empty") {
                        // 칸 때문에 비었으면 칸의 말(맥 · 아이폰과 같은 문구), 아니면 원래 말(빈 명부 · 이름 못 찾음).
                        val presenceEmpty = MessagesPresenceFilterText.empty(presence, isSearching = q.isNotBlank())
                        EmptyStateView(sf("person.crop.circle.badge.questionmark", AppIcon.Help),
                            presenceEmpty ?: if (q.isEmpty()) NewConversationText.nobody else NewConversationText.notFound(q),
                            if (presenceEmpty == null && q.isNotEmpty()) NewConversationText.searchHint else null)
                    }
                }
                sections != null -> {
                    item("presence") { PresenceFilterRow(presence) { store.selectDirectoryPresenceFilter(it) } }
                    for (section in sections) {
                        val key = section.teamID ?: "other"
                        item("section-title-$key") { DirectorySectionTitle(section.title, section.teamID) }
                        itemsIndexed(section.people, key = { _, p -> "g-$key-${p.userID}" }) { index, person ->
                            PersonRowCard(person, person.userID in focused, index, section.people.size, onSelect)
                        }
                    }
                    item("foot") {
                        Text(NewConversationText.footnote, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                            modifier = Modifier.padding(horizontal = AingDimens.titleMargin, vertical = 12.dp))
                    }
                }
                else -> {
                    item("presence") { PresenceFilterRow(presence) { store.selectDirectoryPresenceFilter(it) } }
                    if (working.isNotEmpty()) {
                        item("working-title") { GroupTitle(NewConversationText.workingGroup(working.size)) }
                        itemsIndexed(working, key = { _, p -> "w-${p.userID}" }) { index, person ->
                            PersonRowCard(person, person.userID in focused, index, working.size, onSelect)
                        }
                    }
                    if (others.isNotEmpty()) {
                        item("others-title") { GroupTitle(NewConversationText.othersGroup) }
                        itemsIndexed(others, key = { _, p -> "o-${p.userID}" }) { index, person ->
                            PersonRowCard(person, person.userID in focused, index, others.size, onSelect)
                        }
                    }
                    item("foot") {
                        Text(NewConversationText.footnote, style = MaterialTheme.typography.bodySmall, color = colors.label2,
                            modifier = Modifier.padding(horizontal = AingDimens.titleMargin, vertical = 12.dp))
                    }
                }
            }
        }
    }
}

/** 거르기 칸 한 줄(검색 칸 아래 · 첫 묶음 위). 고른 칸은 스토어에 남는다(로그아웃하면 전체). 모양은 순위 탭 분할 버튼과 같다. */
@Composable
private fun PresenceFilterRow(selected: MessagesPresenceFilter, onSelect: (MessagesPresenceFilter) -> Unit) {
    val filters = MessagesPresenceFilter.entries
    SingleChoiceSegmentedButtonRow(
        Modifier.fillMaxWidth().padding(start = AingDimens.titleMargin, end = AingDimens.titleMargin, top = 8.dp, bottom = 6.dp)
            .semantics { contentDescription = MessagesPresenceFilterText.groupLabel }
            .testTag(MessagesTags.NEW_CONVERSATION_PRESENCE),
    ) {
        filters.forEachIndexed { index, filter ->
            SegmentedButton(
                selected = selected == filter,
                onClick = { onSelect(filter) },
                shape = SegmentedButtonDefaults.itemShape(index, filters.size),
                modifier = Modifier.testTag(MessagesTags.presenceSegment(filter.name)),
                icon = {},
            ) { Text(filter.label, maxLines = 1) }
        }
    }
}

@Composable
private fun GroupTitle(title: String) {
    Text(title, style = MaterialTheme.typography.bodySmall.copy(fontWeight = FontWeight.SemiBold), color = AingTheme.colors.label2,
        modifier = Modifier.padding(start = AingDimens.titleMargin, end = AingDimens.titleMargin, top = 14.dp, bottom = 6.dp))
}

/**
 * 사람 줄. [isFocused] 는 스토어 판정 그대로다(`MessagesStore.focusedPeerIDs` — 대화의 [보내기] 잠금과 같은 겹치기). 이 시트의 명부 행 값만 보면
 * 지금 탭이 1분마다 받는 더 새 값과 갈려, 칩은 '집중'인데 대화는 열려 있는 창이 생긴다. 고르면 대화는 그대로 열린다(대표 답 "대화는 열고 보내기만 막기").
 */
@Composable
private fun PersonRowCard(person: PokeDirectoryEntry, isFocused: Boolean, index: Int, count: Int, onSelect: (String) -> Unit) {
    val colors = AingTheme.colors
    val r = AingDimens.groupRadius
    val shape = RoundedCornerShape(if (index == 0) r else 0.dp, if (index == 0) r else 0.dp, if (index == count - 1) r else 0.dp, if (index == count - 1) r else 0.dp)
    val label = listOfNotNull(person.name, person.center?.let { "${it}센터" }, if (person.isWorking) "근무 중" else "근무 안 함",
        if (isFocused) MessagesFocusText.accessibility else null,
        person.statusMessage?.let { "상태메시지 $it" }).joinToString(", ")
    Column(Modifier.padding(horizontal = AingDimens.sideMargin).background(colors.surface, shape)) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = AingDimens.rowHeight)
                .clickable { onSelect(person.userID) }
                .clearAndSetSemantics {
                    contentDescription = label
                    role = Role.Button
                    onClick { onSelect(person.userID); true }
                    testTag = MessagesTags.person(person.userID)
                }
                .padding(horizontal = AingDimens.cardPadding, vertical = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PersonAvatar(person.name, person.userID, person.avatarURL?.absoluteString, 40.dp, status = if (person.isWorking) PresenceStatus.working else null)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                // 집중 중이면 이름 뒤 '집중' 칩(판 7 · 대표 요청 5 — 맥 콕 목록 칩 · iOS 사람 줄 칩의 Android 짝).
                PersonName(person.name, CenterLabel.serverValue(person.center), focusChip = personFocusChip(isFocused))
                person.statusMessage?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = colors.label2, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
        }
        if (index < count - 1) HorizontalDivider(Modifier.padding(start = AingDimens.cardPadding + 52.dp), thickness = AingDimens.hairline, color = colors.separator)
    }
}

// ---------------------------------------------------------------- 확성기

/**
 * 확성기(📢 1.0.7) 작성 시트 — 루비로 **앱을 쓰는 모두에게** 1:1 메시지를 한 줄씩 보낸다. 판정·문구·요청 id·잔량 미러는 코어 MegaphoneStore 에 있고
 * 이 화면은 그리기와 **조합 확정**만 한다.
 * 〔판 10 · WP-14〕 group 모드: 설명 아래 '보낼 그룹'(둘 이상이면 칩 · 하나면 고정 — 기본은 지금 탭 고른 그룹), 설명 · 안내 · 확인 질문이 그룹 글이다.
 * 서버 문 · 내 그룹이 바뀌면 범위를 다시 맞춘다(그룹이 바뀌면 정보를 다시 읽는다). 정지 · 개인이면 [보내기]가 꺼지고 정보 줄이 그 까닭이다.
 * 흐름(2단 확인): 글 → [보내기] → "루비 50개로 N명에게 보낼까요?" → [보내기] → 결과 한 줄.
 * 입력칸은 대화 입력줄과 같은 규칙이다 — 상한을 넘어도 자르지 않고(카운터 빨강) 조합 중이면 단추를 켜 둔다(누르면 조합 글을 확정 글로 친다).
 * [rubyBalance] 는 오목·체스·상점과 같은 미러(조립이 넘긴다 — null 이면 칩을 세우지 않는다).
 */
@Composable
fun MessagesMegaphoneSheet(
    store: MessagesStore,
    rubyBalance: Long?,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    /** 〔새 디자인 3단계 · 아이폰 445dabe8〕 폰 그림(입력칸 C22 · 확인 카드 모서리 24 + 결 테 · 글꼴 토큰). Windows 플라이아웃은 거짓(옛 그림). */
    isPhone: Boolean = false,
) {
    val colors = AingTheme.colors
    val mega = store.megaphone
    val now = rememberNow(store.context.clock, everySeconds = 30)
    val field: TextFieldState = remember { TextFieldState(mega.draft) }
    DisposableEffect(mega) {
        mega.open()
        onDispose { mega.close() }
    }
    // 칸 ↔ 확성기 초안(대화 입력줄과 같은 한 벌 — 조합 중에는 덮지 않는다 · 보내면 스토어가 비운 글이 칸에 선다).
    BindFieldToStore(field, rememberFieldStoreSync(mega), read = { mega.draft }, write = { mega.setDraft(it) })
    val ruby = rememberRubyArt(17f)
    // 〔판 10 · WP-14〕 서버 문(모드 · 정지) · 내 그룹(team_mine · 지금 탭 고른 그룹)은 StateFlow 다 — 바뀌면 범위를 다시 맞춘다(처음 한 번은 open 이 맞췄다).
    val gate = store.context.serverGate.stateFlow.collectAsState().value
    val profile = store.context.sessionStore.profileFlow.collectAsState().value
    LaunchedEffect(mega, gate, profile) { mega.syncScope() }
    val groupMode = mega.groupScope.groupMode
    // 지난 확성기(판 9 · 아이폰 1.0.19): 작성 시트를 여는 순간(다음 자연스러운 진입) 닫혔던 문을 모름으로 되돌린다 — 요청은 없다(코어 rearm).
    // 문을 누르면 같은 시트 안에서 페이지로 넘어간다(작성 초안 · 작성 스토어의 열림은 그대로 — 위 DisposableEffect 가 쥔다).
    var showsFeed by remember { mutableStateOf(false) }
    LaunchedEffect(store) { store.megaphoneFeed.rearm() }
    if (showsFeed) {
        MessagesMegaphoneFeedPage(store, onBack = { showsFeed = false }, modifier = modifier, isPhone = isPhone)
        return
    }

    fun commitThen(action: () -> Unit) {
        // 조합 글은 이미 글 안에 있다(Compose) — 확정 글로 싣고 동작한다.
        mega.setDraft(field.text.toString())
        action()
    }

    Column(modifier.fillMaxWidth().background(colors.background).testTag(MessagesTags.MEGAPHONE_SHEET)) {
        Box(Modifier.fillMaxWidth()) {
            SheetHeader(MegaphoneText.badgeTitle, onClose)
            if (rubyBalance != null) {
                Box(Modifier.align(Alignment.CenterEnd).padding(end = 12.dp)) {
                    RubyBalanceChip(rubyBalance, ruby, style = RubyChipStyle.Toolbar)
                }
            }
        }
        Column(
            Modifier.verticalScroll(rememberScrollState()).padding(horizontal = AingDimens.sideMargin).padding(top = 12.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(AingDimens.space3),
        ) {
            Text(if (groupMode) MegaphoneText.groupExplainer else MegaphoneText.explainer, style = if (isPhone) AingType.type15 else MaterialTheme.typography.bodyMedium, color = colors.label2)
            // 지난 확성기 문(맥 작성기 설명 줄 끝 · 아이폰 작성 시트 설명 아래와 같은 글자). 서버가 모른다고 했을 때만 숨는다.
            if (store.showsMegaphoneFeedEntry) {
                Text(
                    MegaphoneFeedText.entryLink,
                    style = if (isPhone) AingType.type15Strong else MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold), color = colors.accent,
                    modifier = Modifier.clickable(role = Role.Button) { showsFeed = true }.testTag(MessagesTags.MEGAPHONE_FEED_ENTRY),
                )
            }
            MegaphoneGroupPicker(mega)
            // 〔새 디자인 C22 입력칸 · 폰〕 띠 모서리 18 · 1 stroke(넘치면 danger) — 대화 입력줄과 같은 꼴. Windows 는 옛 칸(innerRadius · 실선 separator).
            val fieldRadius = if (isPhone) AingDimens.radiusBand else AingDimens.innerRadius
            val fieldEdge = when {
                mega.isOverLength -> colors.danger
                isPhone -> colors.stroke
                else -> colors.separator
            }
            AingTextInput(
                field, if (groupMode) MegaphoneText.groupPlaceholder else MegaphoneText.placeholder,
                Modifier.fillMaxWidth().heightIn(min = 96.dp)
                    .background(colors.surface, RoundedCornerShape(fieldRadius))
                    .hairlineBorder(fieldEdge, fieldRadius, if (mega.isOverLength || isPhone) 1.dp else AingDimens.hairline)
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 3, maxHeightInLines = 6),
                enabled = !mega.isSending,
                tag = MessagesTags.MEGAPHONE_FIELD,
            )
            Row(verticalAlignment = Alignment.Top) {
                Text(mega.infoLine(now), style = if (isPhone) AingType.type13 else MaterialTheme.typography.bodySmall, color = colors.label2, modifier = Modifier.weight(1f))
                Text(mega.counterText, style = if (isPhone) AingType.type12.copy(fontFeatureSettings = "tnum") else MaterialTheme.typography.labelSmall,
                    color = if (mega.isOverLength) colors.danger else colors.label2,
                    modifier = Modifier.semantics { contentDescription = "${mega.draftLength}자 중 ${mega.maxLength}자" })
            }
            mega.notice?.let { InlineNotice(it, if (mega.noticeIsError) NoticeKind.Error else NoticeKind.Info) }
            val question = mega.confirmQuestion
            if (mega.isConfirming && question != null) {
                // 〔새 디자인 · 폰〕 확인 카드 = 모서리 24(radius.card) + 결 테 · 질문 type16 600 · 아래 줄 type13.
                val confirmShape = RoundedCornerShape(if (isPhone) AingDimens.radiusCard else AingDimens.tileRadius)
                Column(Modifier.fillMaxWidth().background(colors.surface, confirmShape).then(if (isPhone) Modifier.glassEdge(confirmShape) else Modifier)
                    .padding(AingDimens.cardPadding),
                    verticalArrangement = Arrangement.spacedBy(AingDimens.space2)) {
                    Text(question, style = if (isPhone) AingType.type16Strong else MaterialTheme.typography.titleMedium, color = colors.label)
                    Text("보내면 되돌릴 수 없어요", style = if (isPhone) AingType.type13 else MaterialTheme.typography.bodySmall, color = colors.label2)
                    // INV-MessagesMegaphoneSheet-e185f735 이식: 실제 요청은 이 단추 하나뿐이다(confirmSend). 위의 [보내기]는 이 단계로 오기만 한다.
                    AingButton(MegaphoneText.sendButton, { commitThen { mega.confirmSend() } }, Modifier.padding(top = 4.dp).testTag(MessagesTags.MEGAPHONE_CONFIRM),
                        fillsWidth = true, isBusy = mega.isSending)
                    AingButton(MegaphoneText.cancelButton, { mega.cancelConfirm() }, kind = AingButtonKind.Gray, fillsWidth = true, enabled = !mega.isSending)
                }
            } else {
                val price = mega.price
                AingButton(
                    if (price == null) MegaphoneText.sendButton else "루비 ${price}개로 ${MegaphoneText.sendButton}",
                    { commitThen { mega.requestSend() } },
                    Modifier.testTag(MessagesTags.MEGAPHONE_SEND),
                    fillsWidth = true, isBusy = mega.isSending,
                    // 조합 중이면 켠다(누르면 확정한 뒤 판정한다 — 대화 입력줄과 같은 규칙). 〔판 10〕 정지 · 개인 · 그룹 모름이면 조합 중이어도 끈다.
                    enabled = mega.scopeBlock == null && (field.isComposing || mega.canRequestSend),
                )
            }
        }
    }
}
