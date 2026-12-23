// 원본: Sources/CheckMobileKit/Messages/MessagesTab.swift @ 3bd04bd (MessagesTab — 경로 push · consumeRoute → MessagesListRules.destinations · 시트 둘)
//
// 메시지 탭 진입 함수(조립 K11 이 NavGraph 의 자리표시 줄을 이것으로 바꾼다 — assembly.md). 화면 본문은 ui/screens/messages(공용 한 벌, §8-4).
// 목적지 값(Dest.*)은 셸(W1-g)의 것을 쓴다 — 이 파일은 라우트 상수(신고 대상 글자 · 라우트 → 메시지 탭 경로)와 진입 함수만 둔다.
package com.yehsung.aingcheck.android.screens.messages

import kotlinx.coroutines.launch
import com.yehsung.aingcheck.core.stores.messages.preparePhoto
import androidx.compose.runtime.Composable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.ui.components.ModalPresenceMark
import com.yehsung.aingcheck.ui.components.kit.AingSheetLayout
import com.yehsung.aingcheck.ui.theme.AingTheme
import androidx.compose.ui.Modifier
import com.yehsung.aingcheck.android.nav.Dest
import com.yehsung.aingcheck.android.routing.AingRoute
import com.yehsung.aingcheck.core.stores.messages.MessagesConversationHeader
import com.yehsung.aingcheck.core.stores.messages.MessagesDestination
import com.yehsung.aingcheck.core.stores.messages.MessagesListRules
import com.yehsung.aingcheck.core.stores.messages.MessagesRouteTarget
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.ReportRoute
import com.yehsung.aingcheck.core.stores.messages.blockPeer
import com.yehsung.aingcheck.core.stores.teamchat.TeamChatStore
import com.yehsung.aingcheck.ui.screens.groups.TeamChatListSection
import com.yehsung.aingcheck.ui.screens.messages.ConversationScreen
import com.yehsung.aingcheck.ui.screens.messages.MessagesBlockConfirmSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesListScreen
import com.yehsung.aingcheck.ui.screens.messages.MessagesMegaphoneSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesNewConversationSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportSheet
import com.yehsung.aingcheck.ui.screens.messages.MessagesReportTarget

/**
 * 셸 라우트(AingRoute — androidApp)를 메시지 탭 경로로 옮긴다(6차 int-h 이월 "MessagesListRules.destinations 를 AingRoute 에 잇기").
 * 스토어 층은 AingRoute 를 볼 수 없어(의존 방향) 메시지 탭 몫([MessagesRouteTarget])으로 옮겨 코어 규칙에 묻는다 — 경로를 정하는 자리는
 * 코어 `MessagesListRules.destinations` 하나다. 빠짐없는 when(라우트를 더하면 여기가 컴파일로 막는다 — E§3 규약, else 금지).
 */
object MessagesRouting {
    fun target(route: AingRoute): MessagesRouteTarget? = when (route) {
        AingRoute.Messages -> MessagesRouteTarget.list
        is AingRoute.Message -> MessagesRouteTarget.conversation(route.peerId)
        AingRoute.Now, is AingRoute.Rankings, AingRoute.Games, is AingRoute.MiniGame,
        AingRoute.GomokuLobby, is AingRoute.GomokuInvite, is AingRoute.GomokuMatch,
        AingRoute.ChessLobby, is AingRoute.ChessInvite, is AingRoute.ChessMatch,
        AingRoute.Me, AingRoute.Shop, is AingRoute.Feedback, AingRoute.Settings -> null
        // 〔판 10 · WP-13〕 그룹 대화방은 메시지 탭이지만 1:1 목록 규칙(MessagesListRules) 밖이다 — 셸 계획(RoutePlans)이 직접 쌓는다.
        is AingRoute.GroupInvite, AingRoute.Groups, is AingRoute.Group, is AingRoute.GroupRequests, is AingRoute.TeamChat,
        is AingRoute.DuelInvite -> null
    }

    /** 메시지 탭 경로 원소 → 셸 목적지. */
    fun dest(destination: MessagesDestination): Any = when (destination) {
        is MessagesDestination.conversation -> Dest.Conversation(destination.peerID)
    }

    /** 라우트 → 메시지 탭 뿌리(목록) 위에 쌓을 목적지들. 메시지 탭 라우트가 아니면 null(목록 = 빈 목록). */
    fun children(route: AingRoute): List<Any>? = MessagesListRules.destinations(target(route))?.map(::dest)
}

/**
 * 신고 대상 글자(Dest.ReportSheet(subjectId) 의 값). 사람: `p:<peer>` · 메시지 한 건: `m:<peer>:<message>`.
 * id 는 uuid(영문·숫자·-)라 `:` 가 끼지 않는다 — 그 밖의 모양은 null(시트를 열지 않는다).
 */
object ReportSubject {
    fun person(peerID: String): String = "p:$peerID"

    fun message(peerID: String, messageID: String): String = "m:$peerID:$messageID"

    data class Decoded(val peerID: String, val messageID: String?)

    fun decode(subject: String): Decoded? {
        val parts = subject.split(':')
        return when {
            parts.size == 2 && parts[0] == "p" && parts[1].isNotEmpty() -> Decoded(parts[1], null)
            parts.size == 3 && parts[0] == "m" && parts[1].isNotEmpty() && parts[2].isNotEmpty() -> Decoded(parts[1], parts[2])
            else -> null
        }
    }

    /** 신고 대상 값(이름은 스토어가 아는 것 — 모르면 대화 머리 폴백, 메시지 본문은 이력에서). 〔WP-17〕 [route] 는 목적지의 넓힌 대상. */
    fun target(store: MessagesStore, subject: String, route: ReportRoute? = null): MessagesReportTarget? {
        val decoded = decode(subject) ?: return null
        val name = store.peerName(decoded.peerID) ?: MessagesConversationHeader.fallbackTitle
        val body = decoded.messageID?.let { id -> store.history.firstOrNull { it.id == id }?.body }
        return MessagesReportTarget(decoded.peerID, name, decoded.messageID, body, route = route)
    }

    /** 〔판 10 · WP-17〕 목적지 인자 → 넓힌 대상(kind 가 없으면 null — 사람 · 메시지 신고). */
    fun route(kind: String?, ref: String?, teamID: String?): ReportRoute? =
        kind?.takeIf { it.isNotEmpty() }?.let { ReportRoute(it, ref?.takeIf { r -> r.isNotEmpty() }, teamID?.takeIf { t -> t.isNotEmpty() }) }
}

/**
 * 메시지 탭 뿌리(Dest.MessagesList). [open] 은 목적지를 쌓는다(NavGraph 의 open).
 * 〔판 10 · WP-12〕 [teamChat] 이 있으면 목록 맨 위에 '그룹 대화방' 절(B안) — 문이 닫혔거나(legacy · team_chat 꺼짐) 개인이면 절이 스스로 비고 호출도 없다.
 */
@Composable
fun MessagesListEntry(
    store: MessagesStore,
    open: (Any) -> Unit,
    modifier: Modifier = Modifier,
    teamChat: TeamChatStore? = null,
    groups: com.yehsung.aingcheck.core.stores.groups.GroupsStore? = null,
    /** 확성기 시트의 루비(오목 · 체스 · 상점과 같은 미러 — 조립이 넘긴다). */
    rubyBalance: () -> Long? = { null },
) {
    // 〔판 15 · 대표 #d_okUkxdWNd3VK "안드로이드 쓰기 창도 이번에 아래에서 올라오는 창으로 맞추기"〕 전엔 내비 dialog 기본값(가운데 네모 창)이었다.
    // 아이폰 1.0.26 처럼 아래 시트로 — 목록이 띄우고(돌려도 남는다), 시스템 뒤로 · 바깥 누름 · 아래로 끌기 = 닫기.
    var showsMegaphone by rememberSaveable { mutableStateOf(false) }
    if (showsMegaphone) MegaphoneSheetHost(store, rubyBalance(), onDismiss = { showsMegaphone = false })
    MessagesListScreen(
        store = store,
        onOpen = { peer -> open(Dest.Conversation(peer)) },
        onNewConversation = { open(Dest.NewConversationSheet) },
        onMegaphone = { showsMegaphone = true },
        modifier = modifier,
        topSection = teamChat?.let { chat -> { TeamChatListSection(chat, onOpen = { teamId -> open(Dest.TeamChat(teamId)) }) } },
        groupChat = teamChat,
        // 〔새 디자인 3단계 · 아이폰 299fbb45〕 폰 그림(탭 머리 · 묶음 머리 · 두 줄 줄 56 · 근무 중 얼굴 줄). Windows 플라이아웃은 옛 그림.
        isPhone = true,
        // 〔판 13 · B04〕 아이폰 MessagesTab `.refreshable { groups.needs(.groups); await store.refreshNow() }` — 내 그룹(대화방 묶음)과 대화 목록.
        onPullRefresh = {
            val groupsRead = groups?.takeIf { it.isOpen }?.refresh()
            store.refreshNow()
            groupsRead?.join()
        },
    )
}

/**
 * 대화(Dest.Conversation). [back] 은 한 칸 뒤로, [leaveToList] 는 차단·"신고하면서 차단" 뒤 목록으로 빠져나온다(그 대화는 이미 숨었다).
 * 신고·차단 시트는 이 화면이 직접 띄운다(ModalBottomSheet — 세 입구 중 ①②).
 */
@Composable
fun ConversationEntry(
    store: MessagesStore,
    peerId: String,
    back: () -> Unit,
    leaveToList: () -> Unit,
    modifier: Modifier = Modifier,
    profile: com.yehsung.aingcheck.ui.screens.profile.PersonProfileDeps? = null,
) {
    // 메시지 사진(판 9 · 아이폰 1.0.19 PhotosPicker 의 짝): 시스템 사진 고르기(PickVisualMedia — 권한 창 없음)로 한 장. 원본은 메인 밖에서 읽어
    // 스토어에 넘긴다(줄이기 · 미리 보기는 스토어 · 대화 화면). 못 읽었으면 빈 자료로 넘겨 '사진을 읽지 못했어요'를 세운다(조용히 끝내지 않는다).
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val context = androidx.compose.ui.platform.LocalContext.current
    val picker = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia(),
    ) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            val data = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
            }
            store.preparePhoto(data ?: ByteArray(0), peerId)
        }
    }
    // 〔A06 둘째 판〕 말풍선 길게 누르기 덮개 — 뒤로 가기는 덮개부터 닫고, [번역]은 기기 번역 창(없으면 줄 없음).
    val translator = androidx.compose.runtime.remember(context) { ChatTranslateIntent.find(context) }
    val press = com.yehsung.aingcheck.ui.screens.messages.rememberChatPressState(translator)
    androidx.activity.compose.BackHandler(enabled = press.isOpen) { press.close() }
    // 〔새 디자인 3단계 · 아이폰 96a50e02〕 폰 그림(머리 얼굴 32 + 이름표 · 쓰기 줄 C22 · 새 글 유리 알약). Windows 플라이아웃은 옛 그림.
    ConversationScreen(store, peerId, onBack = back, onLeave = leaveToList, modifier = modifier, profile = profile, isPhone = true, press = press, onPickPhoto = {
        picker.launch(androidx.activity.result.PickVisualMediaRequest(androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly))
    })
}

/** 새 대화 시트(Dest.NewConversationSheet). 사람을 고르면 시트를 닫고 그 대화를 연다. */
@Composable
fun NewConversationSheetEntry(store: MessagesStore, open: (Any) -> Unit, dismiss: () -> Unit) {
    MessagesNewConversationSheet(store, onSelect = { peer ->
        dismiss()
        open(Dest.Conversation(peer))
    }, onClose = dismiss)
}

/**
 * 확성기 쓰기 시트(판 15 · #d_okUkxdWNd3VK) — 앱 공용 아래 시트 모양: 위 두 모서리 [AingSheetLayout.CORNER] · 끌개 · 내용 높이 · 늘 다 펼침.
 * 바깥 누름 · 아래로 끌기 · 뒤로 = [onDismiss](보내는 중엔 막는다 — 신고 시트와 같다). 안의 구성 · 글 · 순서는 [MessagesMegaphoneSheet] 그대로.
 * 키보드가 오르면 시트도 함께 오른다(M3 시트 기본 안쪽 여백 = 안전 영역, 키보드 포함). 바탕은 쓰기 창 바탕(background)과 같게 — 입력칸(surface)이 묻히지 않는다.
 * [rubyBalance] 는 오목·체스·상점과 같은 미러(W2-c RubyBalanceMirror — 조립이 넘긴다).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MegaphoneSheetHost(store: MessagesStore, rubyBalance: Long?, onDismiss: () -> Unit) {
    val canDismiss by rememberUpdatedState(!store.megaphone.isSending)
    val dismiss by rememberUpdatedState(onDismiss)
    ModalPresenceMark()
    ModalBottomSheet(
        onDismissRequest = { if (canDismiss) dismiss() },
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { canDismiss || it != SheetValue.Hidden }),
        containerColor = AingTheme.colors.background,
        shape = RoundedCornerShape(topStart = AingSheetLayout.CORNER, topEnd = AingSheetLayout.CORNER),
    ) {
        MessagesMegaphoneSheet(store, rubyBalance, onClose = { if (canDismiss) dismiss() }, isPhone = true)
    }
}

/**
 * 신고 시트(Dest.ReportSheet(subjectId)) — 바깥 입구(오목 채팅 서랍 ⋮ · W4-a)가 목적지로 열 때. 대상 글자는 [ReportSubject].
 * 모양이 틀린 글자면 아무것도 그리지 않고 닫는다.
 */
@Composable
fun ReportSheetEntry(store: MessagesStore, subjectId: String, dismiss: () -> Unit, leaveToList: () -> Unit, route: ReportRoute? = null) {
    val target = ReportSubject.target(store, subjectId, route)
    if (target == null) {
        androidx.compose.runtime.LaunchedEffect(subjectId) { dismiss() }
        return
    }
    MessagesReportSheet(store, target, onSent = { blocked ->
        dismiss()
        if (blocked) leaveToList()
    }, onClose = dismiss)
}

/** 차단 확인(Dest.BlockConfirm(peerId)). **차단을 부르는 곳은 이 확인 하나다.** */
@Composable
fun BlockConfirmEntry(store: MessagesStore, peerId: String, dismiss: () -> Unit, leaveToList: () -> Unit) {
    MessagesBlockConfirmSheet(
        peerName = store.peerName(peerId) ?: MessagesConversationHeader.fallbackTitle,
        onConfirm = {
            dismiss()
            store.blockPeer(peerId)
            leaveToList()
        },
        onClose = dismiss,
    )
}
