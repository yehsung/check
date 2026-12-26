// 원본: Sources/CheckMobileKit/Messages/MessagesStore.swift @ 1b8260d
package com.yehsung.aingcheck.core.stores.messages

import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import com.yehsung.aingcheck.core.rules.text.ChatReplyRules
import com.yehsung.aingcheck.core.session.outlivingTheScreen
import com.yehsung.aingcheck.core.wire.models.ChatReplyTo
import com.yehsung.aingcheck.core.net.setFocusSchedule
import com.yehsung.aingcheck.core.net.fetchMyFocusSchedule
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.foundation.platform.Collation
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchMessageHistory
import com.yehsung.aingcheck.core.net.unsendMessage
import com.yehsung.aingcheck.core.rules.text.ChatUnsendRules
import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import com.yehsung.aingcheck.core.net.fetchMessageHistoryWithPokes
import com.yehsung.aingcheck.core.net.fetchMessageHistoryWithReads
import com.yehsung.aingcheck.core.net.fetchMessageThreads
import com.yehsung.aingcheck.core.net.fetchMessageUnreadSummary
import com.yehsung.aingcheck.core.net.fetchMyFocusMode
import com.yehsung.aingcheck.core.net.fetchPokeDirectory
import com.yehsung.aingcheck.core.net.markConversationRead
import com.yehsung.aingcheck.core.net.markMessagesRead
import com.yehsung.aingcheck.core.net.sendMessage
import com.yehsung.aingcheck.core.net.setFocusMode
import com.yehsung.aingcheck.core.rules.text.AingSticker
import com.yehsung.aingcheck.core.rules.text.MegaphoneBanner
import com.yehsung.aingcheck.core.rules.text.MessageBody
import com.yehsung.aingcheck.core.rules.text.MessageBodyValidation
import com.yehsung.aingcheck.core.rules.text.MessageHistoryLoad
import com.yehsung.aingcheck.core.rules.text.MessageHistoryReadSnapshot
import com.yehsung.aingcheck.core.rules.text.MessageNoticeText
import com.yehsung.aingcheck.core.rules.text.MessageOptimisticRead
import com.yehsung.aingcheck.core.rules.text.MessageThread
import com.yehsung.aingcheck.core.rules.text.MessageThreadBuilder
import com.yehsung.aingcheck.core.rules.text.MessageUnreadRules
import com.yehsung.aingcheck.core.rules.text.RulesWireTextRules
import com.yehsung.aingcheck.core.rules.text.sortedForMessageHistory
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.stores.groups.GroupsText
import com.yehsung.aingcheck.core.stores.now.NowStore
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.SwiftURL
import com.yehsung.aingcheck.core.wire.messages.MessageThreadSummary
import com.yehsung.aingcheck.core.wire.models.BlockedUser
import com.yehsung.aingcheck.core.wire.models.MessageHistoryEntry
import com.yehsung.aingcheck.core.wire.models.MessagePokeLogEntry
import com.yehsung.aingcheck.core.wire.models.MessagePokeLogKind
import com.yehsung.aingcheck.core.wire.models.MessageSendOutcome
import com.yehsung.aingcheck.core.wire.models.PokeDirectoryEntry
import com.yehsung.aingcheck.core.wire.models.PokeKind
import com.yehsung.aingcheck.core.wire.models.PokeSendResponse
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.RPCStatusWords
import com.yehsung.aingcheck.core.wire.models.TakenPokeRow
import com.yehsung.aingcheck.core.wire.models.sortedForPokeDisplay
import com.yehsung.aingcheck.core.wire.models.toPokeDirectoryEntries
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid

/** 라우터가 아는 "지금 보이는 대화"(Swift `context.router.visibleConversationPeerID` — 라우터는 feature/phone 몫이라 문만 둔다). */
interface MessagesRouterLink {
    var visibleConversationPeerID: String?
}

/**
 * 메시지 탭 스토어(SPEC-ios §3.3 · SPEC-ios-build D4).
 *
 * 자리 API(기반이 부르는 것 — 이름·모양을 지킨다)
 * - 생성 — 앱 조립이 로그인 여부와 무관하게 한 번 만든다. 네트워크를 부르지 않는다.
 * - [appDidBecomeActive] · [appDidEnterBackground] · [reset](로그아웃·치명 만료로 세대가 바뀐 직후) · [badgeCount] · [didReceiveMessagePush].
 * - 실시간 신호: 폰 실시간 러너(W2-f)가 [realtimeMessageActivity] · [realtimeMessageRead] 를 부른다(Swift 는 init 에서 등록 — 여기는
 *   조립이 잇는다. 둘 다 스스로 로그인·active 를 확인한다).
 *
 * ── 이 스토어가 지키는 것(맥 `WorkTimerStoreMessages` 의 v0.3.30~0.3.31 규칙을 폰 수명으로 옮긴 것) ──
 * ① **take_pokes 를 부르지 않는다.** 새 메시지는 실시간 신호·푸시·화면 표시가 **조회**(요약 · 이력)로 갚는다(서비스에 그 메서드가 없다).
 * ② **읽음은 서버가 판정한다.** 안 읽음은 서버 플래그, 경계는 메시지 id, 선후는 요청 일련번호다 — 시각을 비교하지 않는다.
 *    읽음을 올리는 자리는 [evaluateReadMarking] 하나다: **앱이 active 이고 그 대화 화면이 떠 있을 때만**.
 * ③ **메시지 활동 새로고침은 겹치지 않는다**([requestActivityRefresh] — 돌고 있으면 뒤따르는 한 번으로 합친다).
 *    그래도 모든 이력 응답은 **띄운 순서 번호**로 거른다 — 먼저 띄운 늦은 응답이 나중 응답이 그린 새 줄을 지우지 않는다(맥 M4 원칙).
 * ④ **열린 대화는 신호 뒤 곧바로 이력을 받는다**(스로틀 없음). 닫힌 대화는 요약만 받고 이력은 "낡음"으로 적어 다음에 화면이 서는 순간 받는다.
 * ⑤ 세대 가드: 로그아웃 뒤 도착한 응답은 다음 계정의 대화·점·경계·입력칸을 건드리지 않는다.
 * ⑥ (데스크톱, Windows 공용 패치 3) take_pokes 를 **부르는 쪽은 데스크톱 찌르기 갈래**다. 이 스토어는 그 갈래가 소비해 넘긴 행을 받아
 *    기록에 곧바로 넣는 문만 연다([insertConsumedPokes] · [receiveConsumedMessages] · [refreshConversationAfterPokeSent]) — ① 은 그대로다.
 *    폰은 이 문을 부르지 않는다(즉시 삽입 장부가 비어 있으면 이력 반영은 예전과 글자 그대로 같다).
 *
 * 실행 규약(Swift `@MainActor`): 공개 함수는 한 디스패처(앱 = 메인, 시험 = runTest)에서 부른다. 띄우는 작업은 [scope] 에서 돈다.
 * 노출(K8): Swift 이름 그대로의 값(`mutableStateOf` — Compose 가 읽는 순간 구독한다).
 */
@OptIn(ExperimentalUuidApi::class)
class MessagesStore(
    val context: SessionContext,
    parentScope: CoroutineScope,
    /** 이름 비교(Swift `localizedStandardCompare` — W1-c `sort` 골든의 [com.yehsung.aingcheck.core.rules.text.NaturalKoCollation]). */
    private val collation: Collation,
    /** 자리 말풍선 id(Swift `UUID().uuidString.lowercased()`). 시험이 고정한다 — 서버로 나가지 않는다. */
    private val newLocalID: () -> String = { Uuid.random().toString().lowercase() },
    /** 확성기 호스트(Swift `context.gomokuHost` — 루비 미러를 오목·체스·상점과 한 칸으로 나눠 쓴다). 조립이 넘긴다. */
    megaphoneHost: MegaphoneHost? = null,
    /**
     * 집중 모드 보내기 게이트(판 7 · 대표 요청 5·6 — iOS 1.0.17 MessagesStore 의 집중 몫)를 켤까. **폰 조립(PhoneAppModel)만 켠다.**
     * 이 스토어는 Windows 플라이아웃도 쓰는데, Windows v1 은 기능 동결이라 꺼진 채(기본값) 지금과 글자 그대로 같은 동작이다:
     * 내 집중 GET 을 하지 않고 · 보내기를 미리 막지 않고 · '집중' 표시를 그리지 않고 · `sender_focused` 는 옛 일반 안내(invalid)로 접는다.
     * 켜면: [myFocusMode] 를 따라가고(대화 · 대화 목록이 설 때 · 메시지 화면이 떠 있는 채 앞으로 올 때 · 켜짐으로 알 때만 지금 탭 60초 틱) ·
     * [focusBlock] 이 글·이모티콘을 막고 · `sender_focused` 를 켜짐으로 들이고 · `target_focused`/`target_not_working` 뒤에 명부 둘(메시지 + 지금 탭)을
     * 다시 받고 · [focusedPeerIDs] 가 '집중' 표시(대화 목록 줄 · 지금 탭 근무 중 줄 포함)의 재료를 낸다. 꺼지면 [focusedPeerIDs] 는 언제나 비어
     * 공용 화면(대화 목록 · 얼굴 띠)이 판 7 전 그림 그대로다.
     */
    val focusSendGate: Boolean = false,
    /**
     * 채팅 서식(판 7 · 대표 요청 2026-11-03 ③④ — 범위는 대표 결정 "제목·굵게·링크만")을 그릴까. **폰 조립(PhoneAppModel)만 켠다.**
     * 같은 스토어 · 같은 화면을 Windows 플라이아웃이 쓰는데 Windows v1 은 기능 동결이라 꺼진 채(기본값) 지금과 글자 그대로 같다.
     * 켜면: 말풍선이 제목 · 굵게 · 링크(+ 호스트 꼬리표)를 그리고 링크를 누르면 브라우저로 열며 · 대화 목록 미리보기 · 신고 인용 · TalkBack 글이
     * 서식 기호를 벗긴다([com.yehsung.aingcheck.core.rules.text.ChatMarkdown.plainPreview]).
     */
    val chatMarkdown: Boolean = false,
    /**
     * 〔판 13 · A05〕 1:1 대화마다 알림 끄기(대화 화면 위 종)를 켤까. **폰 조립(PhoneAppModel)만 켠다** — Windows v1 동결 조립은 꺼진 채
     * `message_mutes_mine` 을 묻지 않고 종도 없다([mutes]).
     */
    perPeerMuteGate: Boolean = false,
    /**
     * 〔판 13 · 반응 #d_3wiDGkXmO7pY〕 1:1 메시지 이모지 반응을 켤까. **폰 조립(PhoneAppModel)만 켠다** — Windows v1 동결 조립은 꺼진 채
     * `message_reactions` 를 묻지 않고 칩 · [반응 달기]도 없다([reactions]).
     */
    chatReactionsGate: Boolean = false,
) {
    val scope: CoroutineScope = CoroutineScope(parentScope.coroutineContext + SupervisorJob(parentScope.coroutineContext[Job]))

    /** 〔판 13 · A05〕 1:1 대화마다 알림 끄기 — 대화 화면이 설 때 한 번 읽고, 종이 바꾼다. */
    val mutes: MessageMuteStore = MessageMuteStore(context, scope, enabled = perPeerMuteGate)

    /** 〔판 13 · 반응〕 1:1 이모지 반응 — 열린 대화의 받아 둔 말만 읽고, 칩 · 고르개가 누른다. */
    val reactions: MessageReactionStore =
        MessageReactionStore(context, scope, enabled = chatReactionsGate, heldIDs = { peer -> conversationMessages(peer).map { it.id } })

    /** 이 상대의 말에 반응을 달 수 있는 사이인가(계약 §3-1 '지금 보낼 수 있는 사이' — 정지 · 탈퇴 · 같은 그룹 아님 · 차단이면 아니다). */
    fun canReactWith(peerID: String): Boolean = sendBlock(peerID) == null && !isHiddenByBlock(peerID)

    /** 확성기(📢 1.0.7) 작성 스토어 — 맥과 같은 코어 스토어. 화면은 메시지 탭 위 📢 버튼의 시트. */
    val megaphone: MegaphoneStore = MegaphoneStore(megaphoneHost, scope, clock = { context.clock.now() })

    /**
     * 지난 확성기(최근 30일 모아 보기 — 판 9 · 아이폰 1.0.19 94975fa8 · 맥 0.3.86 과 같은 코어 스토어 [MegaphoneFeedStore]). 문은 확성기 작성 시트의
     * '지난 확성기 ›'. 부르는 자리는 사람이 누른 자리뿐이다(페이지 열기 · 더 보기 · 다시 시도 · 페이지가 떠 있는 동안의 실시간 신호).
     */
    val megaphoneFeed: MegaphoneFeedStore = MegaphoneFeedStore(megaphoneHost, scope)

    /** 지난 확성기 페이지가 그리는 목록 — 차단으로 걷어낸 사람의 글은 곧바로 뺀다(원본은 서버가 답한 그대로 · 맥 `visibleMegaphoneFeed`). */
    val visibleMegaphoneFeed: List<com.yehsung.aingcheck.core.rules.text.MegaphoneFeedItem>
        get() {
            val items = megaphoneFeed.items
            val hidden = hiddenBlockedPeerIDs
            if (hidden.isEmpty()) return items
            return items.filter { item -> item.senderID?.let { it !in hidden } ?: true }
        }

    /** 작성 시트에 '지난 확성기 ›' 문을 세우는가 — 서버에 함수가 없다고 들었을 때(닫힘)만 숨는다. 모르면 선다(누르면 그때 묻는다). */
    val showsMegaphoneFeedEntry: Boolean get() = megaphoneFeed.isAvailable != false

    init {
        // 〔판 10 · WP-14〕 확성기 두 스토어에 범위 재료(서버 문 모드 · 내 그룹 · 지금 탭 고른 그룹 · 정지)를 꽂는다 — MessagesMegaphoneScope.kt.
        wireMegaphoneScope()
    }

    /** 지금 탭 스토어(약참조 자리 — Swift `context.links.now`). 사람들의 근무 여부·센터 판의 재료다. 조립이 채운다. */
    var nowStore: NowStore? = null

    /** 라우터(조립이 채운다). */
    var router: MessagesRouterLink? = null

    /**
     * 확성기 배너 스토어(약참조 자리 — Swift `context.links.megaphoneBanner` @ a6791165). **폰 조립만 채운다** — 비어 있으면(데스크톱 ·
     * 시험) 지금처럼 확성기 줄이 메시지로 보이고 요약은 옛 함수다.
     */
    var megaphoneBanner: MegaphoneBannerStore? = null

    // ---------------------------------------------------------------- 이력 · 읽음

    /** 이력(오래된 것 → 최신, 같은 초는 서버 순서). 모든 대화가 이 한 배열에서 묶인다([threads]). */
    var history: List<MessageEntry> by mutableStateOf(emptyList())
        private set

    /** 읽음 칸을 실어 온 마지막 이력의 사실(요청 번호 · 서버 순서). null = 아직 없거나 서버가 읽음을 모른다. */
    var historySnapshot: MessageHistoryReadSnapshot? by mutableStateOf(null)
        private set

    /** 서버가 읽음 기능을 아는가(`message_history_with_reads` 성공). false 면 화면은 1 을 그리지 않는다. */
    var readReceiptsAvailable: Boolean by mutableStateOf(false)
        private set
    var historyLoaded: Boolean by mutableStateOf(false)
        private set

    /** 〔판 16 · 12-18 4번〕 이력을 서버에서 마지막으로 받은 시각(안드로이드가 이보다 먼저 뜬 '읽은 대화' 알림만 지운다). */
    var historyFetchedAt: SwiftDate? by mutableStateOf(null)
        private set
    var historyLoading: Boolean by mutableStateOf(false)
        private set
    var historyFailed: Boolean by mutableStateOf(false)
        private set
    var summary: MessagesSummarySnapshot? by mutableStateOf(null)
        private set
    var optimisticReads: Map<String, MessageOptimisticRead> by mutableStateOf(emptyMap())
        private set

    /** 읽음을 모르는 옛 서버용 도장(대화를 본 순간, 1970 기준 초). 서버가 읽음을 알면 쓰이지 않는다. */
    var legacyReadStamps: Map<String, Double> by mutableStateOf(emptyMap())
        private set

    // ---------------------------------------------------------------- 찌르기 기록 (1.0.13 · message_history_with_pokes)

    /** 창(24h) 안의 찌르기 기록 — 시간순, 받은 것·보낸 것 모두. 옛 서버면 언제나 빈 배열. 메시지([history])와 **섞지 않는다**. */
    var pokeLog: List<MessagePokeLogEntry> by mutableStateOf(emptyList())
        private set

    /** 서버가 찌르기 기록을 아는가(`message_history_with_pokes` 성공). */
    var pokeLogAvailable: Boolean by mutableStateOf(false)
        private set

    /** 행 id → 서버 시각 순위(메시지·찌르기 공통). 목록 미리보기와 대화 줄이 같은 표를 읽는다. */
    var pokeChronology: Map<String, Int> by mutableStateOf(emptyMap())
        private set

    var pokeSnapshot: MessageHistoryReadSnapshot? by mutableStateOf(null)
        private set

    /** 찌르기 낙관 읽음(상대별). 메시지와 **따로** 둔다 — 서버 경계가 다른 표(`poke_reads`)다. */
    var optimisticPokeReads: Map<String, MessageOptimisticRead> by mutableStateOf(emptyMap())
        private set

    // ---------------------------------------------------------------- 사람 찾기

    var directory: List<PokeDirectoryEntry> by mutableStateOf(emptyList())
        private set
    var directoryLoaded: Boolean by mutableStateOf(false)
        private set
    var directoryLoading: Boolean by mutableStateOf(false)
        private set
    var directoryFailed: Boolean by mutableStateOf(false)
        private set
    // ---------------------------------------------------------------- 이전 대화 더 보기(판 9 · 아이폰 1.0.19 7142916e · 맥 0.3.86 — MessagesStoreOlder.kt)

    /** 상대별 지난 쪽(오래된 것 → 최신). **24시간 머리([history])와 따로 든다** — 읽음 경계 · 점 · 모두 읽음 어디에도 안 들어간다. */
    var olderPages: Map<String, List<com.yehsung.aingcheck.core.wire.models.MessageHistoryEntry>> by mutableStateOf(emptyMap())
        internal set
    /** 상대별 다음 쪽 커서(서버가 준 가장 오래된 줄 — 확성기 줄 포함). 뒤로만 간다. */
    internal var olderCursors: Map<String, com.yehsung.aingcheck.core.wire.messages.MessagePageCursor> = emptyMap()
    /** 상대별 "더 있다"(false = 서버가 끝이라고 했다). */
    var olderHasMore: Map<String, Boolean> by mutableStateOf(emptyMap())
        internal set
    /** 쓸 수 있는가: null 모름 · false 함수 없는 서버(줄을 숨긴다 — 다음 대화 열기에서 모름으로) · true 한 번이라도 성공. */
    var olderAvailable: Boolean? by mutableStateOf(null)
        internal set
    var olderLoading: Boolean by mutableStateOf(false)
        internal set
    var olderFailed: Boolean by mutableStateOf(false)
        internal set
    /** 지난 쪽을 붙인 직후 위에 맞출 줄(serial 이 바뀔 때만 화면이 움직인다). */
    var olderScrollAnchor: MessagesOlderScrollAnchor? by mutableStateOf(null)
        internal set
    /** 날아가던 응답을 버리는 순번(비우기 · 상대 바꾸기 · 로그아웃이 올린다). */
    internal var olderRequestToken = 0

    // ---------------------------------------------------------------- 대화 목록 30일(다음 판 12-05 — 대표 "24시간 지난 대화방은 표시를 안해버리는데 이것도 해결해줘")

    /**
     * 상대마다 마지막 말 한 줄(30일 안 — `message_threads`). **목록 줄의 재료일 뿐**이다: 24시간 머리 · 찌르기에 없는 상대만 줄이 되고([archivedOnlyThreads]),
     * 점 · 개수 · 탭 배지 · 읽음 처리는 예전처럼 24시간 머리가 정한다(맥 0.3.86 "안 읽음은 24시간 그대로"와 같다).
     */
    var archivedThreads: List<MessageThreadSummary> by mutableStateOf(emptyList())
        private set
    /** `message_threads` 를 쓸 수 있나: null 모름 · false 함수 없는 서버(로그아웃까지 다시 묻지 않는다) · true 한 번 이상 받음. */
    var archivedThreadsAvailable: Boolean? by mutableStateOf(null)
        private set

    /** 사람 찾기 거르기 칸(판 9 · 아이폰 1.0.19 — [MessagesPresenceFilter]). 앱이 켜져 있는 동안 남고 로그아웃하면 전체. */
    var directoryPresenceFilter: MessagesPresenceFilter by mutableStateOf(MessagesPresenceFilter.all)
        private set

    // ---------------------------------------------------------------- 차단 · 신고(동작은 MessagesBlockStore.kt)

    private val hiddenBlockedState = mutableStateOf<Set<String>>(emptySet())

    /** 차단해서 **화면에서 걷어낸** 상대(낙관적). 실패하면 빼며 대화가 그대로 되돌아온다. */
    var hiddenBlockedPeerIDs: Set<String>
        get() = hiddenBlockedState.value
        internal set(value) {
            hiddenBlockedState.value = value
            onHiddenBlockedPeersChange?.invoke(value)
        }

    /** 차단 집합이 바뀔 때마다(아잉 큐브 차단 거울 — 맥 `WorkTimerStore` 가 `rummy.setHiddenPeers` 를 부르는 자리). 조립이 잇는다. */
    var onHiddenBlockedPeersChange: ((Set<String>) -> Unit)? = null

    /** 〔판 15 · 배너 ··· §3-4〕 차단이 서버에서 **성공**한 뒤 한 번(차단 확인 · 신고하면서 차단 어느 길이든). 폰 조립이 확성기 배너 줄에서 그 사람을 뺀다. */
    var onPeerBlocked: ((String) -> Unit)? = null
    var blockedPeople: List<BlockedUser> by mutableStateOf(emptyList())
        internal set
    var blocksLoaded: Boolean by mutableStateOf(false)
        internal set
    var blocksLoading: Boolean by mutableStateOf(false)
        internal set
    var blocksFailed: Boolean by mutableStateOf(false)
        internal set

    /** 서버가 아직 차단 RPC 를 모른다(PGRST202). 목록 화면이 "고장"이 아니라 "아직"이라고 말한다. */
    var blocksServerNotReady: Boolean by mutableStateOf(false)
        internal set
    var blockingPeerID: String? by mutableStateOf(null)
        internal set
    var unblockingUserIDs: Set<String> by mutableStateOf(emptySet())
        internal set
    var blockNotice: String? by mutableStateOf(null)
        internal set
    var blockNoticeIsError: Boolean by mutableStateOf(false)
        internal set
    var blockedListNotice: String? by mutableStateOf(null)
        internal set
    var isSendingReport: Boolean by mutableStateOf(false)
        internal set
    var reportNotice: String? by mutableStateOf(null)
        internal set

    // ---------------------------------------------------------------- 화면 · 입력

    var isAppActive: Boolean by mutableStateOf(false)
        private set
    var isListVisible: Boolean by mutableStateOf(false)
        private set

    /** 지금 떠 있는 대화 화면의 상대(여럿이면 마지막으로 선 것). */
    var openConversationPeerID: String? by mutableStateOf(null)
        private set

    /** 상대별 입력 중인 글(대화를 나갔다 와도 남는다 · 로그아웃이면 비운다). */
    var drafts: Map<String, String> by mutableStateOf(emptyMap())
        private set
    var pendingOutgoing: List<MessagesPendingOutgoing> by mutableStateOf(emptyList())
        private set

    /** 상대별 전송 실패 안내(입력칸 위 한 줄). 성공은 문구를 세우지 않는다. */
    // INV-MessagesStore-8c962db9 이식: 설정자는 이 파일 안으로 닫아 둔다(private set) — 이모티콘 시트의 안내는 시트가 자기 상태로 든다.
    var sendNotices: Map<String, String> by mutableStateOf(emptyMap())
        private set

    /** 〔판 16 다음 · A06〕 [지우기] 답을 기다리는 글 id · 서버가 함수를 모르거나 `not_enabled` 라 이번 세션에 닫은 문. */
    var unsendingIDs: Set<String> by mutableStateOf(emptySet())
        private set
    var unsendDoorClosed: Boolean by mutableStateOf(false)
        private set

    /** 〔판 20〕 지금 글을 보내고 있는 상대들. **한 대화 안에서는 한 번에 하나** — 순서가 곧 상대가 읽는 순서라 나란히 띄우지 않고 줄을 세운다. */
    var sendingPeers: Set<String> by mutableStateOf(emptySet())
        private set

    /** 사진을 보내고 있는 상대(사진은 한 번에 하나 — 그동안 이 상대에게 친 글은 줄에서 기다린다). */
    var photoSendingPeer: String? by mutableStateOf(null)
        private set

    /** 전송 왕복 중인가(글 · 사진). 글 보내기는 이것으로 막지 않는다 — 이모티콘 · 사진 문만 본다. */
    val isSending: Boolean get() = photoSendingPeer != null || sendingPeers.isNotEmpty()

    /** 사진 보내기(MessagesStorePhotos.kt)가 쓰는 두 문 — 설정자는 이 파일 안에 닫아 둔 채 이 둘로만 바꾼다. */
    internal fun noteSendNotice(peerID: String, notice: String?) {
        sendNotices = if (notice == null) sendNotices - peerID else sendNotices + (peerID to notice)
    }

    /** 사진 보내기의 시작 · 끝(null). 끝나면 그사이 그 상대에게 친 글이 이어서 나간다. */
    internal fun markPhotoSending(peerID: String?) {
        val previous = photoSendingPeer
        photoSendingPeer = peerID
        if (peerID == null && previous != null) pumpSends(previous)
    }

    // ---------------------------------------------------------------- 메시지 사진(판 9 · 아이폰 1.0.19 5b6ab3ac · 맥 0.3.86 — MessagesStorePhotos.kt)

    /** 사진 줄이기(앱 조립이 넣는다 — Android BitmapFactory). null 이면 [사진] 버튼이 없다(Windows v1 동결 · 시험 기본). */
    var photoEncoder: com.yehsung.aingcheck.core.stores.me.PhotoEncoding? = null
    /** 상대별 사진 칸 표(메시지 id → 사진 · 설명). 24시간 머리는 사진 칸이 없어 따로 배우고 **그릴 때만** 얹는다. */
    var photoMeta: Map<String, Map<String, MessagesPhotoMeta>> by mutableStateOf(emptyMap())
        internal set
    /** 사진 칸 조회(message_page)가 되는 서버인가: null 모름 · false 함수 없음(다음 대화 열기까지 안 묻는다) · true. */
    var photoMetaAvailable: Boolean? by mutableStateOf(null)
        internal set
    /** 이 세션에 사진 보내기 문이 닫혔다(문 닫힘 · 함수 · 버킷 없음) — [사진] 버튼을 다음 대화 열기까지 숨긴다. */
    var photoSendClosed: Boolean by mutableStateOf(false)
        internal set
    /** 고른 사진(미리 보기 · 보내기 전). */
    var photoDraft: MessagesPhotoDraft? by mutableStateOf(null)
        internal set
    /** 고른 사진을 줄이는 중. */
    var photoPreparing: Boolean by mutableStateOf(false)
        internal set
    /** 사진 그림 캐시(메모리 · 경로 열쇠). */
    val photoImages = MessagesPhotoImageCache()
    /** 앱이 앞으로 왔거나 망이 돌아왔다 — 끊겨서 못 받은 대화 사진을 화면에 보이는 것만 한 번 더 받는다. */
    fun retryInterruptedPhotos() = photoImages.forgetInterrupted()
    internal var photoRuntime = MessagesPhotoRuntime()
    /** 시험이 넣는 그림 받기(없으면 서버에서 서명 URL 로 받는다). */
    var photoDataLoader: (suspend (String) -> ByteArray)? = null
    /** 사진 줄이기를 돌릴 자리(시험은 시험 디스패처). */
    var photoComputeContext: kotlin.coroutines.CoroutineContext = kotlinx.coroutines.Dispatchers.Default
    /** 사진 파일 이름 · 전송 키(소문자 uuid). 시험이 고정한다. */
    var newPhotoID: () -> String = { Uuid.random().toString().lowercase() }

    // ---------------------------------------------------------------- 집중 모드(판 7 · 대표 요청 5·6 — 규칙은 MessagesFocusRules · [focusSendGate] 가 켰을 때만)

    /**
     * **내** 집중 모드 서버값(`profiles.focus_mode`). **null = 모른다 = 막지 않는다** — 서버(`sender_focused`)가 최종 판정이다.
     *
     * 〔판 10 · WP-17〕 폰도 이 값을 켜고 끈다 — **`set_focus_mode(p_on)` RPC 하나로만**([setMyFocusMode] — 응답 `focus_mode` 를 이 칸에 들인다).
     * profiles PATCH 의 focus_mode 는 여전히 금지 호출이다(PhoneForbiddenCalls). 맥(또는 다른 기기)이 켜고 끈 값도 따라가야 하므로 켜짐과 꺼짐을 둘 다 묻는다.
     * 묻는 때([refreshMyFocusMode]): ① 대화 화면이 설 때 ①-2 대화 목록이 설 때(목록 위 한 줄 [MessagesFocusRules.listNotice] — 대표 답
     * #d_6A32rmcoJZZd "내가 집중 중이면 메시지 탭 위에 한 줄") ② 메시지 화면(목록 · 대화)이 떠 있는 채 앱이 앞으로 올 때(맥에서 끄고 폰으로
     * 돌아오는 흔한 길) ③ 켜짐으로 알고 메시지 화면이 떠 있을 때만 지금 탭 60초 틱([refreshMyFocusModeIfFocused]). 메시지 화면이 없으면
     * 묻지 않는다 — 이 값을 쓰는 화면이 목록 한 줄과 대화뿐이고, 로그인·앞으로 오기마다 profiles GET 을 더하면 메시지 화면이 서지 않는 길의
     * 조회 수가 는다. 시간 스로틀은 두지 않는다(날아가는 중이면 겹쳐 띄우지 않을 뿐) — 사람이 화면을 옮길 때만 일어나는 한 행 GET 이고,
     * 맥에서 방금 끈 집중이 목록에 남지 않는 쪽이 낫다(iOS 1.0.17 1776440d 와 같은 규약).
     * 서버가 `sender_focused` 로 거절하면 켜짐으로 받아들인다. 조회가 실패하거나 행·칸이 없으면 **값을 바꾸지 않는다**.
     * 같은 칸을 나 탭 설정 · 순위 탭이 공개 설정 GET 에 딸려 받지만 읽고 버린다 — 주인은 이 스토어 하나다.
     */
    var myFocusMode: Boolean? by mutableStateOf(null)
        private set

    // ---------------------------------------------------------------- 〔판 10 · WP-17〕 폰 집중 켜고 끄기(계약 §3-1 · §13-6 A — 두 모드 · SF-05 · 가정 A-08)

    /**
     * 이 서버에 `set_focus_mode` 가 있는가 — null 모름(아직 안 불렀다 — 있다고 보고 단추를 세운다) · true 있음 · false 없음(PGRST202 · 404 → 설정 스위치와
     * 대화 [끄기]를 숨기고 문장은 "맥에서 끄라"로 돌아간다). 로그아웃하면 모름으로 돌아간다.
     */
    var focusToggleAvailable: Boolean? by mutableStateOf(null)
        private set

    /** 켜고 끄기 왕복이 떠 있다(설정 스위치 · [끄기]를 잠근다 — 겹쳐 보내지 않는다). */
    var isSavingFocusMode: Boolean by mutableStateOf(false)
        private set

    /** 마지막 켜고 끄기의 거절 · 실패 한 줄(`denied` · 연결). 설정 스위치 아래와 대화 [끄기] 줄이 읽는다. 다음 누름 · 설정을 떠날 때 걷는다. */
    var focusModeNotice: String? by mutableStateOf(null)
        private set

    // ---------------------------------------------------------------- 〔판 16 다음 · 답장〕

    /** 상대마다 입력칸 위 띠의 원글(기기가 쥔 요약 — [ChatReplyRules.quote]). 보내면 · ✕ 를 누르면 걷힌다. */
    var replyDrafts: Map<String, ChatReplyTo> by mutableStateOf(emptyMap())
        private set

    // ---------------------------------------------------------------- 〔판 16 다음 · 미룬 A11〕 집중 모드 시간 정해 두기

    /** 서버가 예약을 받나 — null 모름 · false(함수 없음 · not_enabled · unauthorized) = '시간 정해 두기' 줄 숨김 · true = 줄을 세운다. */
    var focusScheduleAvailable: Boolean? by mutableStateOf(null)
        private set

    /** 지금 예약(없으면 null — 정하는 화면은 [FocusScheduleRules.suggested] 로 연다). */
    var focusSchedule: com.yehsung.aingcheck.core.wire.models.FocusSchedule? by mutableStateOf(null)
        private set

    /** 예약으로 켜져 있으면 끝 시각(초) — 집중 모드 줄 설명 '정한 시간이라 7:00까지 켜져 있어요'. */
    var focusScheduleUntil: Double? by mutableStateOf(null)
        private set

    var isSavingFocusSchedule: Boolean by mutableStateOf(false)
        private set

    /** 마지막 저장의 실패 · 거절 한 줄. 다음 저장 · 화면을 떠날 때 걷힌다. */
    var focusScheduleNotice: String? by mutableStateOf(null)
        private set

    private var focusScheduleFetchInFlight = false

    // ---------------------------------------------------------------- 조절 값(시험이 바꾼다)

    var listRefreshThrottleSeconds: Double = 15.0

    /** 〔다음 판 12-05〕 대화 목록 30일([performLoadArchivedThreads])을 다시 묻는 최소 간격(초). 24시간 머리보다 느리게 바뀐다. */

    var archivedRefreshThrottleSeconds: Double = 60.0
    var directoryRefreshThrottleSeconds: Double = 60.0

    /** 읽음 처리 성공 뒤 요약을 다시 받기 전에 기다리는 창(초) — 그 안에 `message_read` 메아리가 오면 그 새로고침이 이 몫을 맡는다. */
    var postMarkRefreshSeconds: Double = 1.5

    /** 전송이 모호하게 실패했을 때(답을 못 받음) **같은 키로 한 번** 다시 보내기 전에 기다리는 초([performSend]). */
    var sendRetryDelaySeconds: Double = 1.5

    /** 답을 못 받은 전송을 기억하는 창(초). 그 안에 같은 상대·같은 본문을 다시 보내면 같은 키를 쓴다. */
    var unconfirmedSendReuseSeconds: Double = 600.0

    /** 기다리기(가상 시간 위에서 도는 `delay`). */
    var sleep: suspend (Double) -> Unit = { seconds -> delay((seconds * 1000).toLong()) }

    private var runtime = MessagesRuntime()

    /** 이 실행에서 서버가 전송 키를 안다는 증거를 봤는가(시험·진단용). */
    val serverKnowsSendKey: Boolean get() = runtime.serverKnowsSendKey

    /** 서버의 확정 답을 못 받은 전송들(시험·진단용). */
    val unconfirmedSends: List<MessagesUnconfirmedSend> get() = runtime.unconfirmedSends.toList()

    // ---------------------------------------------------------------- 자리 API

    /**
     * 앱(데스크톱은 플라이아웃)이 앞에 섰다. [activityRefreshThrottleSeconds] 가 0 이하(기본)면 지금처럼 **매번** 요약을 새로 받는다.
     * 양수면 마지막으로 띄운 뒤 그만큼 지나야 받는다 — 맥 팝오버 열기 스로틀(Swift `messageMenuRefreshThrottleSeconds` 60초 ·
     * `refreshMessageActivityOnMenuOpen`, Windows 공용 패치 9). 메시지 화면이 서 있는데 이력이 낡았으면 스로틀 없이 받되
     * **같은 낡음 표시로는 한 번만**이다(Swift m-fix F1 · m-reverify R3). 읽음 판정([evaluateReadMarking])은 스로틀과 무관하게 돈다.
     */
    fun appDidBecomeActive(activityRefreshThrottleSeconds: Double = 0.0) {
        isAppActive = true
        syncRouterVisibility()
        if (!isSignedIn) return
        retryInterruptedPhotos()
        // 확성기 배너 한 번 — 켜 둔 사이 놓친 신선한 확성기 · 메시지함 필터 id · 요약 함수(v1/v2) 판정. 요약이 이 첫 판정을 기다린다.
        startMegaphoneProbe()
        if (activeRefreshDue(activityRefreshThrottleSeconds)) requestActivityRefresh()
        evaluateReadMarking()
        // 메시지 화면(목록 · 대화)이 떠 있는 채 앞으로 왔다 — 그 사이 맥에서 집중을 켜거나 껐을 수 있다([myFocusMode] ②).
        // 메시지 화면이 없으면 묻지 않는다.
        if (isMessagesScreenVisible) refreshMyFocusMode()
    }

    private fun activeRefreshDue(throttleSeconds: Double): Boolean {
        val owner = runtime
        val now = context.clock.now()
        if (throttleSeconds <= 0.0) {
            owner.lastActiveRefreshAt = now
            return true
        }
        val stale = owner.historyStaleSerial
        val staleScreenBypass = isMessagesScreenVisible && stale != null && stale != owner.activeBypassStaleSerial
        val last = owner.lastActiveRefreshAt
        if (!staleScreenBypass && last != null && now.timeIntervalSince(last) < throttleSeconds) return false
        if (staleScreenBypass) owner.activeBypassStaleSerial = stale
        owner.lastActiveRefreshAt = now
        return true
    }

    fun appDidEnterBackground() {
        isAppActive = false
        syncRouterVisibility()
        runtime.postMarkWindowTask?.cancel()
        runtime.postMarkWindowTask = null
    }

    fun reset() {
        runtime.cancelAll()
        runtime = MessagesRuntime()
        history = emptyList()
        historySnapshot = null
        readReceiptsAvailable = false
        historyLoaded = false
        historyLoading = false
        historyFailed = false
        summary = null
        optimisticReads = emptyMap()
        legacyReadStamps = emptyMap()
        pokeLog = emptyList()
        pokeLogAvailable = false
        pokeChronology = emptyMap()
        pokeSnapshot = null
        optimisticPokeReads = emptyMap()
        directory = emptyList()
        directoryLoaded = false
        directoryLoading = false
        directoryFailed = false
        directoryPresenceFilter = MessagesPresenceFilter.all
        clearOlderMessages()
        olderAvailable = null
        archivedThreads = emptyList()
        archivedThreadsAvailable = null
        resetPhotoState()
        hiddenBlockedPeerIDs = emptySet()
        blockedPeople = emptyList()
        blocksLoaded = false
        blocksLoading = false
        blocksFailed = false
        blocksServerNotReady = false
        blockingPeerID = null
        unblockingUserIDs = emptySet()
        blockNotice = null
        blockNoticeIsError = false
        blockedListNotice = null
        isSendingReport = false
        reportNotice = null
        isListVisible = false
        openConversationPeerID = null
        drafts = emptyMap()
        pendingOutgoing = emptyList()
        sendNotices = emptyMap()
        sendingPeers = emptySet()
        photoSendingPeer = null
        unsendingIDs = emptySet()
        unsendDoorClosed = false
        // 내 집중은 계정의 값이다 — 남기면 다음 사람이 앞 사람의 집중으로 잠긴다(조회 순번 · 날아가는 표시는 장부째 바뀐다).
        myFocusMode = null
        // 〔WP-17〕 켜고 끄기 왕복 · 문구 · 함수 유무도 계정 세대와 함께 비운다(날아가던 답은 세대 가드가 버린다).
        focusToggleAvailable = null
        isSavingFocusMode = false
        focusModeNotice = null
        // 〔답장〕 띠도 계정의 값이다.
        replyDrafts = emptyMap()
        // 〔A11〕 예약도 계정의 값이다.
        focusScheduleAvailable = null
        focusSchedule = null
        focusScheduleUntil = null
        isSavingFocusSchedule = false
        focusScheduleNotice = null
        focusScheduleFetchInFlight = false
        // 확성기 글·요청 id·정보도 계정에 묶인다 — 남기면 다음 사람이 앞 사람의 글을 보고 그 id 로 묻는다.
        megaphone.reset()
        megaphoneFeed.reset()
        // 〔판 13 · A05〕 끈 상대도 계정의 값이다.
        mutes.reset()
        reactions.reset()
        router?.visibleConversationPeerID = null
    }

    /** 탭 배지 = 안 읽은 메시지 수. */
    val badgeCount: Int
        get() = MessagesBadgeRules.unreadCount(visibleHistory, historySnapshot, visibleSummary, optimisticReads, legacyReadStamps)

    /** 메시지 푸시를 받았다(포그라운드). 요약은 곧바로, 그 대화가 떠 있으면 이력도 곧바로. */
    fun didReceiveMessagePush(peerID: String?) {
        if (!isSignedIn) return
        val conversationOpen = peerID != null && peerID == openConversationPeerID
        requestActivityRefresh(includeHistory = isAppActive && conversationOpen)
    }

    // ---------------------------------------------------------------- 파생값

    val isSignedIn: Boolean get() = context.sessionStore.isSignedIn

    /**
     * **차단해 숨긴 상대를 걷어낸 이력.** 묶음·배지·점·개수·말풍선이 전부 이 값을 읽는다 — 거르는 곳이 하나여야 "목록에서는 사라졌는데
     * 배지 숫자는 그대로"가 생기지 않는다.
     */
    val visibleHistory: List<MessageEntry>
        get() {
            val hidden = hiddenBlockedPeerIDs
            val megaphone = megaphoneFilter
            if (hidden.isEmpty() && megaphone == null) return history
            return history.filter { it.peerUserID !in hidden && (megaphone == null || !holdsMegaphoneRow(it, megaphone)) }
        }

    /*
     * ↑ **확성기 줄도 여기 한 자리에서 뺀다**(계약 C3 — Swift MessagesStore.visibleHistory @ a6791165): 배너 스토어가 확성기로 판정한 줄(`hides` —
     * inbox 가 말한 id, 필터가 켜졌을 때만)과 판정 보류 줄(받은 줄인데 본문이 `📢` 로 시작하고 id 를 아직 모름 — `needsVerification`).
     * 보류 줄은 [verifyMegaphoneRows] 가 refresh 한 번을 기다린 뒤 풀거나(메시지로) 숨긴다. 대화 목록·열린 대화·안 읽음 점·탭 배지·
     * 앱 아이콘 배지가 이 값을 따라온다. 요약은 같은 판정의 짝(v2 — [performLoadSummary])이라 **숨김과 배지가 함께** 움직인다.
     */

    /** 메시지함 필터로 쓸 배너 스토어. 서버가 배너를 모르는 동안(unavailable)은 null — 거를 것도 보류할 것도 없다. */
    private val megaphoneFilter: MegaphoneBannerStore?
        get() = megaphoneBanner?.takeIf { it.capability != MegaphoneBannerStore.Capability.unavailable }

    /** **차단해 숨긴 상대를 걷어낸 요약**(이력만 거르면 요약이 더 새것인 창에서 탭 배지에만 세어진다). */
    val visibleSummary: MessagesSummarySnapshot?
        get() {
            val current = summary ?: return null
            val hidden = hiddenBlockedPeerIDs
            if (hidden.isEmpty()) return current
            val filtered = current.summary.excluding(hidden)
            return if (filtered == current.summary) current else MessagesSummarySnapshot(current.serial, filtered)
        }

    /** 대화 목록(최근 대화순). 같은 초는 서버 순서로 깬다. */
    val threads: List<MessageThread<MessageEntry>>
        get() = MessageThreadBuilder.threads(visibleHistory, historySnapshot?.serverOrder)

    /**
     * 〔다음 판 12-05〕 목록에 **더할** 30일 줄 — 24시간 머리 · 찌르기에 이미 있는 상대(머리가 이긴다) · 차단해 숨긴 상대 · 확성기로 보이는 마지막 말은 뺀다.
     * 확성기: 배너 필터가 켜졌을 때 그 id 를 확성기로 알거나, 받은 말인데 본문이 `📢` 로 시작하면(지난 확성기는 inbox 24시간 밖이라 id 로는 모른다) 뺀다 —
     * 머리 쪽 [visibleHistory] 와 같은 자리에서 같은 쪽으로 판정한다(필터가 꺼진 서버면 머리도 확성기 줄을 그대로 보인다).
     */
    val archivedOnlyThreads: List<MessageThreadSummary>
        get() {
            val rows = archivedThreads
            if (rows.isEmpty()) return emptyList()
            val known = HashSet<String>()
            for (thread in threads) known += thread.peerUserID
            for (poke in visiblePokeLog) known += poke.peerUserID
            val hidden = hiddenBlockedPeerIDs
            val megaphone = megaphoneFilter
            // 받은 확성기가 마지막 글이면 그 상대 줄은 세우지 않는다 — 서버 `message_threads` 는 **내가 보낸** 확성기만 거르고 받은 확성기는
            //   마지막 글로 센다(확성기 칸도 없다). 배너 필터가 없을 때(서버가 배너를 모름)도 `📢` 접두로 거른다 — 아이폰 1.0.23 과 같은 규칙
            //   (총괄 12-05 · HANDOFF-ios-1023-threads-30d). 서버가 `megaphone_id is null` 로 거르게 되면 이 거름은 할 일이 없어진다.
            return rows.filter { row ->
                row.peerUserID !in known && row.peerUserID !in hidden &&
                    megaphone?.hides(row.lastMessageID) != true &&
                    !(!row.lastIsMine && MegaphoneBanner.hasMegaphonePrefix(row.lastBody))
            }
        }

    /** 30일 줄 한 사람(차단 · 확성기 거르기 전 — 이름 · 사진 · 지난 쪽 자동 받기의 재료). */
    private fun archivedThread(peerID: String): MessageThreadSummary? = archivedThreads.firstOrNull { it.peerUserID == peerID }

    /** **안 읽은 메시지가 있는 상대**(줄 점 · 개수 배지 · 탭 배지의 재료). 찌르기는 여기 들어오지 않는다(정렬용은 [sortUnreadPeerIDs]). */
    val unreadPeerIDs: Set<String>
        get() = MessageUnreadRules.unreadPeerIDs(
            visibleHistory, historySnapshot, visibleSummary?.forRules, optimisticReads, legacyReadStamps,
        )

    /** 차단해 숨긴 상대를 걷어낸 찌르기 기록(이력·요약과 같은 관문). */
    val visiblePokeLog: List<MessagePokeLogEntry>
        get() {
            val hidden = hiddenBlockedPeerIDs
            if (hidden.isEmpty()) return pokeLog
            return pokeLog.filter { it.peerUserID !in hidden }
        }

    /** 한 사람과 오간 찌르기(시간순 — 대화 화면이 메시지 사이에 끼울 재료). */
    fun pokeLog(peerID: String): List<MessagePokeLogEntry> = visiblePokeLog.filter { it.peerUserID == peerID }

    /** **안 본 찌르기가 있는 상대.** 서버 플래그에서 그 스냅샷이 모르는 낙관 읽음을 뺀다. */
    val unreadPokePeerIDs: Set<String>
        get() {
            val snapshot = pokeSnapshot ?: return emptySet()
            return MessagePokeLogRules.unreadPeerIDs(visiblePokeLog, snapshot, optimisticPokeReads)
        }

    /** **정렬 전용** 안 읽음(메시지 ∪ 찌르기). 사용자 결정 2026-10-23 "안 본 찌르기도 안 읽음으로 친다". */
    // INV-MessagesStore-daf1f64e 이식: 이 집합은 배지·"안 읽은 메시지 N"·줄 개수에 쓰지 않는다 — 그 수는 메시지 전용(badgeCount · unreadCountsByPeer).
    val sortUnreadPeerIDs: Set<String>
        get() = MessagesSortRules.combinedUnreadPeerIDs(unreadPeerIDs, unreadPokePeerIDs)

    /**
     * 대화 목록 줄들 — **4단 정렬**(① 근무중+안읽음 → ② 근무안함+안읽음 → ③ 근무중+다읽음 → ④ 근무안함+다읽음), 같은 무리 안은 최근순.
     * 근무 여부를 모르는 창에서는 근무 축을 쓰지 않는다(두 무리). 찌르기만 있는 사람도 한 줄이 선다(사용자 결정 (가)).
     */
    fun threadItems(now: SwiftDate): List<MessagesThreadItem> {
        val board = presenceBoard(now)
        return MessagesThreadListRules.rows(
            threads = threads,
            // INV-MessagesStore-b865a319 이식: 차단 관문을 지난 기록만 넘긴다(visiblePokeLog) — 날것 pokeLog 면 숨긴 사람이 찌르기만으로 줄을 세운다.
            pokes = visiblePokeLog,
            chronology = pokeChronology,
            messageUnreadPeerIDs = unreadPeerIDs,
            pokeUnreadPeerIDs = unreadPokePeerIDs,
            unreadCounts = unreadCountsByPeer,
            workingPeerIDs = MessagesSortRules.workingPeerIDs(board),
            workKnown = board.isKnown,
            now = now,
            chatMarkdown = chatMarkdown,
            // 〔판 10 · WP-11〕 읽기만 칩 · 탈퇴한 사용자(이름 · 사진). legacy 서버에서는 둘 다 비어 판 9 그대로다.
            readOnlyPeerIDs = readOnlyPeerIDs,
            deletedPeerIDs = deletedPeerIDs,
            // 〔다음 판 12-05〕 24시간이 지난 대화(30일 안)도 줄이 선다 — 읽은 줄로(점 · 개수 없음).
            archived = archivedOnlyThreads,
        )
    }

    /** 상대별 안 읽은 메시지 수(목록 줄 개수 배지). 합 = [badgeCount]. */
    val unreadCountsByPeer: Map<String, Int>
        get() = MessagesBadgeRules.unreadCountsByPeer(visibleHistory, historySnapshot, visibleSummary, optimisticReads, legacyReadStamps)

    /**
     * 사람들의 근무 여부·센터. **서버를 부르지 않는다** — 지금 탭이 받아 두는 팀 상태·사람 목록과, 새 대화 시트가 받은 사람 목록을 겹쳐 읽는다.
     */
    fun presenceBoard(now: SwiftDate): MessagesPresenceBoard {
        val nowStore = nowStore
        val working = nowStore?.workingPeople(now) ?: emptyList()
        // 〔판 10 · WP-11〕 우리 팀(고른 그룹) 판정은 **근무가 보이는** 그룹원만(WP-06 `visibleBoardMemberIDs`). 보이기를 끈 사람 · 차단 사이는 빼서
        //   명부의 근무 값을 '근무 안 함'으로 덮지 않게 한다(그 사람이 다른 그룹에서는 보일 수 있다 — 명부는 그 판정을 이미 지났다). legacy 현황은 모두 보인다.
        // 〔WP-22 검토〕 정지된 다른 그룹원(board `suspended`)은 다르다 — 정지는 계정 전체라 어느 그룹에서도 근무가 안 보인다. 낡은 명부가 '근무 중'이라 해도
        //   덮어 '근무 안 함'으로 둔다(지금 탭 근무 중 목록 · 위젯과 같은 판단).
        val teamIDs: Set<String> = nowStore?.let { store ->
            if (store.hasLoadedTeam) store.visibleBoardMemberIDs + store.suspendedBoardMemberIDs else emptySet()
        } ?: emptySet()
        return hidingBlocked(
            MessagesPresenceRules.board(
                nowWorking = working.map { MessagesPresenceRules.Working(it.id, it.name, it.avatarURL, it.center, it.isStale, it.character) },
                teamMemberIDs = teamIDs,
                nowDirectory = nowStore?.let { if (it.hasLoadedDirectory) it.directory else null },
                messagesDirectory = if (directoryLoaded) directory else null,
                me = context.sessionStore.userID,
                collation = collation,
            ),
        )
    }

    /** 차단해 숨긴 사람을 판에서 걷어낸다("지금 근무 중 · 바로 말 걸기" 줄이 곧 말 거는 입구 — 상태메시지도 같이 걷는다). */
    private fun hidingBlocked(board: MessagesPresenceBoard): MessagesPresenceBoard {
        val hidden = hiddenBlockedPeerIDs
        if (hidden.isEmpty() || !board.isKnown) return board
        return MessagesPresenceBoard(
            isKnown = board.isKnown,
            peers = board.peers.filterKeys { it !in hidden },
            working = board.working.filter { it.id !in hidden },
            statuses = board.statuses.filterKeys { it !in hidden },
        )
    }

    fun thread(peerID: String): MessageThread<MessageEntry>? = threads.firstOrNull { it.peerUserID == peerID }

    /** 대화 머리 이름: 이력(가장 최신 이름) → **찌르기 기록** → 사람 찾기 목록 → null. */
    fun peerName(peerID: String): String? {
        // 〔판 10 · WP-11〕 탈퇴한 상대는 어느 줄의 이름이든 '탈퇴한 사용자'(내가 보낸 줄이 가장 최근이어도 — 서버는 '사용자'로 접는다).
        if (isPeerDeleted(peerID)) return MessagesReachText.deletedUser
        thread(peerID)?.let { return it.peerName }
        visiblePokeLog.lastOrNull { it.peerUserID == peerID }?.let { return it.peerName }
        // 〔다음 판 12-05〕 30일 줄(24시간 머리에 말이 없는 대화) — 명부에 없는 상대(다른 그룹 · 읽기만)도 이름을 안다.
        archivedThread(peerID)?.let { return it.peerName }
        return directory.firstOrNull { it.userID == peerID }?.name
    }

    /** 대화 머리. "받는 중" = 이력·사람 찾기 중 하나라도 날아가는 중이거나, 이력이 아직 한 번도 끝나지 않았다(실패도 아님). */
    fun conversationHeader(peerID: String): MessagesConversationHeader {
        val resolving = historyLoading || directoryLoading || (!historyLoaded && !historyFailed)
        return MessagesConversationRules.header(peerName(peerID), resolving)
    }

    fun peerAvatarURL(peerID: String): String? {
        // 〔판 10 · WP-11〕 탈퇴한 상대는 사진 · 캐릭터가 없다(옛 줄에 남은 주소도 쓰지 않는다).
        if (isPeerDeleted(peerID)) return null
        thread(peerID)?.peerAvatarURL?.let { return it }
        visiblePokeLog.lastOrNull { it.peerUserID == peerID }?.peerAvatarURL?.let { return it.absoluteString }
        archivedThread(peerID)?.peerAvatarURL?.let { return it }
        return directory.firstOrNull { it.userID == peerID }?.avatarURL?.absoluteString
    }

    fun isHiddenByBlock(peerID: String): Boolean = peerID in hiddenBlockedPeerIDs

    /** 대화 화면 줄(말풍선 · 날짜 · **찌르기 기록** · 보내는 중). 찌르기는 차단 관문을 지난 [pokeLog] 에서 온다. */
    fun conversationItems(peerID: String): List<MessagesConversationItem> {
        // 〔판 10 · WP-11〕 탈퇴한 상대는 말풍선 소리 · 메시지 신고 시트 · 찌르기 줄("○○님이 콕 찔렀어요")도 '탈퇴한 사용자'다(대화 머리와 같은 이름 —
        //   줄에 실린 서버 이름은 탈퇴 뒤 폴백 '사용자'다). legacy 서버에서는 탈퇴 줄이 없어 판 9 그대로다.
        val deleted = isPeerDeleted(peerID)
        val messages = conversationMessages(peerID)
        val pokes = pokeLog(peerID)
        return MessagesConversationRules.items(
            messages = if (deleted) messages.map { MessagesReachRules.asDeleted(it) } else messages,
            pokes = if (deleted) pokes.map { MessagesReachRules.asDeleted(it) } else pokes,
            chronology = pokeChronology,
            pending = pendingOutgoing.filter { it.peerUserID == peerID },
            receiptsAvailable = readReceiptsAvailable,
            now = context.clock.now(),
        )
    }

    fun draft(peerID: String): String = drafts[peerID] ?: ""

    fun setDraft(text: String, peerID: String) {
        if (peerID.isEmpty()) return
        if (drafts[peerID] != text) drafts = drafts + (peerID to text)
    }

    /**
     * 확정된 입력으로 지금 보낼 수 있는가(〔판 20〕 앞 글을 보내는 중이어도 된다 — 줄에 선다 · 집중이 막지 않음 · 본문이 서버 경계 안). 근무 여부는 보지 않는다(서버도 안 본다 — v0.3.30).
     * 집중(판 7)은 본다 — [focusBlock] 한 규칙이고, 이모티콘([canSendSticker])과 두 전송 문([sendDraft] · [sendSticker])이 같은 것을 본다.
     */
    fun canSend(peerID: String): Boolean {
        if (!isSignedIn || peerID.isEmpty() || focusBlock(peerID) != null) return false
        // 〔판 10 · WP-11〕 막힘 사유(정지 · 탈퇴 · 같은 그룹 아님)는 짝 게이트 셋(글 · 이모티콘 · 사진)과 화면 단추가 같은 [sendBlock] 하나를 본다.
        if (sendBlock(peerID) != null) return false
        return MessageBody.validate(draft(peerID)) is MessageBodyValidation.ok
    }

    // ---------------------------------------------------------------- 〔판 10 · WP-11〕 읽기만 · 탈퇴한 사용자 · 정지 · 그룹별 묶기

    /** 서버 문 모드(로그인 뒤 `app_bootstrap.mode` — 모르면 legacy). 읽기만 판정 · 새 대화 그룹 절은 group 에서만. */
    val isGroupMode: Boolean get() = context.serverGate.state.isGroupMode

    /** 내가 정지됐다(서버 문 `me.suspended` — 두 모드, [com.yehsung.aingcheck.core.session.app.ServerGate.sendEntriesOpen] 의 짝). 보내기 입구를 끈다. */
    val isSendSuspended: Boolean get() = !context.serverGate.sendEntriesOpen

    /**
     * 읽기만 판정 재료(차단 관문을 지난 이력 · 찌르기 + 받아 둔 지난 쪽). 〔골든 3부〕 `peer_deleted` 는 null 그대로 넘긴다(칸을 실은 줄 판정 — 맥과 같다).
     * 찌르기 줄은 [MessagesReachRules.Row.isPoke] — 같은 시각이면 메시지 줄이 이긴다.
     */
    private val reachRows: List<MessagesReachRules.Row>
        get() = buildList {
            for (entry in visibleHistory) {
                add(MessagesReachRules.Row(entry.peerUserID, entry.createdAt, entry.wire.canSend, entry.wire.fromDeleted == true, entry.wire.peerDeleted))
            }
            for (poke in visiblePokeLog) {
                add(
                    MessagesReachRules.Row(
                        poke.peerUserID, poke.createdAt.timeIntervalSince1970, poke.canSend, poke.fromDeleted == true, poke.peerDeleted, isPoke = true,
                    ),
                )
            }
            for ((peer, entries) in olderPages) {
                for (entry in entries) add(MessagesReachRules.Row(peer, entry.createdAt.timeIntervalSince1970, entry.canSend, entry.fromDeleted == true, entry.peerDeleted))
            }
            // 〔다음 판 12-05〕 30일 줄의 마지막 말(머리에 같은 상대가 있으면 머리 줄이 더 새것이거나 같은 말이다 — 가장 최근 줄이 이긴다).
            for (row in archivedThreads) {
                add(MessagesReachRules.Row(row.peerUserID, row.lastAt.timeIntervalSince1970, row.canSend, row.fromDeleted == true, row.peerDeleted))
            }
        }

    /**
     * 탈퇴한 상대(줄 하나라도 `from_deleted` · `peer_deleted` · 요약 줄의 같은 두 칸). legacy 서버는 싣지 않거나 표 반환 함수가 중립값(false)으로 싣는다 —
     * 어느 쪽이든 legacy 에서는 언제나 비어 있다(〔WP-19〕 `peer_deleted` 는 내가 보낸 줄에도 붙어 상대가 보낸 줄이 없어도 안다 — 계약 §13-7).
     */
    val deletedPeerIDs: Set<String>
        get() {
            val fromRows = MessagesReachRules.deletedPeers(reachRows)
            val fromSummary = visibleSummary?.summary?.peers?.filter { it.fromDeleted || it.peerDeleted }?.map { it.peerUserID }.orEmpty()
            return if (fromSummary.isEmpty()) fromRows else fromRows + fromSummary
        }

    fun isPeerDeleted(peerID: String): Boolean = peerID.isNotEmpty() && peerID in deletedPeerIDs

    /** 대화 머리 ⋯ 의 [차단] — 탈퇴한 상대에게는 세우지 않는다(신고는 남는다 · 신고 시트의 '차단도 하기'도 없다). */
    fun showsBlockAction(peerID: String): Boolean = !isPeerDeleted(peerID)

    /**
     * 같은 그룹 판정 하나를 만든다([rows] 의 가장 최근 줄 → 요약 줄 → 명부 보조). legacy 는 늘 true. 명부는 메시지 명부 · 지금 탭 명부 중 받은 것(둘 다
     * app_user_directory — group 에서는 reach__peers 라 그룹 밖은 없다). 둘 다 모르면 보조 판정을 하지 않는다(서버가 invalid 로 답한다).
     */
    private fun reachJudge(rows: List<MessagesReachRules.Row>): (String) -> Boolean {
        if (!isGroupMode) return { true }
        val latest = MessagesReachRules.latestCanSend(rows)
        val summary = visibleSummary?.summary?.peers?.associate { it.peerUserID to it.canSend }.orEmpty()
        val messages = if (directoryLoaded && directoryIsCurrentMode) directory.mapTo(HashSet()) { it.userID } else null
        val now = nowStore?.let { store -> if (store.hasLoadedDirectory) store.directory.mapTo(HashSet()) { it.userId } else null }
        return { peer ->
            val inDirectory = if (messages == null && now == null) null else messages?.contains(peer) == true || now?.contains(peer) == true
            MessagesReachRules.canReach(isGroupMode = true, latestCanSend = latest[peer], summaryCanSend = summary[peer], inDirectory = inDirectory)
        }
    }

    /** 그 상대에게 **새로** 보낼 수 있나(group 모드 읽기만이 아닌가 — 탈퇴 · 정지는 [sendBlock] 이 따로 본다). */
    fun canReach(peerID: String): Boolean {
        if (!isGroupMode) return true
        return reachJudge(reachRows.filter { it.peerID == peerID })(peerID)
    }

    /** 읽기만인가(탈퇴 · 같은 그룹 아님) — 대화 목록 '읽기만' 칩 · 입력줄 잠금의 재료. 정지는 상대 탓이 아니라 여기 넣지 않는다. */
    fun isReadOnly(peerID: String): Boolean = isPeerDeleted(peerID) || !canReach(peerID)

    /**
     * 받아 둔 메시지 명부가 지금 모드의 것인가(아직 안 받았으면 true). 켜는 날 · 되돌리는 날 모드가 바뀌면 거짓 — legacy 명부(같은 쪽 모두 · team_ids 빈
     * 배열)를 group 의 그룹 절 · 읽기만 보조 판정에 쓰지 않고 시간 문을 건너 다시 받는다. 모드가 그대로인 동안(판 9 legacy 포함)은 늘 true 다.
     */
    val directoryIsCurrentMode: Boolean
        get() = runtime.directoryGroupMode.let { it == null || it == isGroupMode }

    /** 대화 목록 줄의 '읽기만'(같은 그룹 아님 — 탈퇴는 [deletedPeerIDs] 로 따로 넘긴다). 판정을 한 번 만들어 줄마다 묻는다. */
    val readOnlyPeerIDs: Set<String>
        get() {
            if (!isGroupMode) return emptySet()
            val rows = reachRows
            val judge = reachJudge(rows)
            return rows.mapTo(LinkedHashSet()) { it.peerID }.filterTo(LinkedHashSet()) { !judge(it) }
        }

    /**
     * 보내기 막힘 사유(정지 > 탈퇴 > 같은 그룹 아님 · null = 막지 않는다). 스토어 짝 게이트 셋([canSend] · [canSendSticker] · `canSendPhoto`)과 화면
     * (입력칸 · [보내기] · 이모티콘 · 사진 단추 · 사유 줄)이 **전부 이것 하나**를 본다(memory client-gates-come-in-pairs). 집중([focusBlock])보다 앞선다.
     */
    fun sendBlock(peerID: String): MessagesSendBlock? =
        MessagesReachRules.sendBlock(suspended = isSendSuspended, peerDeleted = isPeerDeleted(peerID), reachable = canReach(peerID))

    /** 입력줄 위 한 줄(막힘 사유 → 집중 → 지난 결과). 입력줄 · 이모티콘 시트 · 사진 미리 보기가 같은 줄을 띄운다. */
    fun composerNotice(peerID: String, sendNotice: String? = sendNotices[peerID]): String? =
        MessagesComposerRules.noticeLine(sendBlock(peerID), focusBlock(peerID), sendNotice, focusToggleable = canToggleFocusMode)

    /** 〔판 10 · WP-17〕 입력줄 위에 '집중을 끄면 보낼 수 있어요 [끄기]'를 세울까([MessagesFocusRules.offAction] — 막힘 사유가 먼저). */
    fun showsFocusOffAction(peerID: String): Boolean = MessagesFocusRules.offAction(sendBlock(peerID), focusBlock(peerID), canToggleFocusMode)

    /**
     * 새 대화 시트의 그룹 절(group 모드 — team_mine 순서 · 한 사람은 처음 겹치는 그룹 절에만, A-12). legacy 면 null(근무 중 · 근무 안 함 두 묶음 그대로).
     * [people] 은 [visibleDirectory] 결과(정렬 · 근무 칸 · 이름 찾기를 지난 목록) — 절 안 순서는 그대로다.
     */
    fun directorySections(people: List<PokeDirectoryEntry>): List<MessagesDirectorySection>? {
        if (!isGroupMode) return null
        return MessagesDirectoryGrouping.sections(people, context.sessionStore.profile?.groups.orEmpty(), GroupsText.unnamedGroup)
    }

    /** group 모드인데 그룹이 하나도 없다(개인) — 새 대화 시트는 사람 목록 대신 '그룹에 들어가면 대화할 사람이 보여요'. */
    val isDirectoryPersonal: Boolean
        get() {
            if (!isGroupMode) return false
            val profile = context.sessionStore.profile ?: return false
            return profile.groupsLoaded && profile.groups.isEmpty()
        }

    // ---------------------------------------------------------------- 집중 모드(판 7)

    /**
     * 그 사람에게 **집중 모드 때문에** 지금 못 보내는 사유(null = 집중은 막지 않는다 · [focusSendGate] 가 꺼졌으면 언제나 null).
     * 내 집중이 상대 집중보다 앞이다([MessagesFocusRules.block]). 스토어 짝 게이트와 화면(입력줄 [보내기] · 사유 줄 · 이모티콘 시트)이 **전부 이것 하나**를 본다.
     * 대화 머리처럼 이름을 알 때만 판을 계산하는 자리(ConversationScreen 의 `board`)에 기대지 않는다 — 이름 모르는 대화에서도 잠금은 같아야 한다.
     */
    fun focusBlock(peerID: String): MessagesFocusBlock? {
        if (!focusSendGate) return null
        return MessagesFocusRules.block(myFocusMode, isPeerFocused(peerID))
    }

    /**
     * 그 사람이 집중 중인가 — 사람 목록 둘(새 대화 시트 · 지금 탭 1분 주기)을 판([presenceBoard])과 **같은 겹치기**로 읽는다
     * ([MessagesFocusRules.focusedPeerIDs]). **서버를 부르지 않는다.** 모르면 false(막지 않는다 — 서버가 `target_focused` 로 판정).
     * 판정은 [focusedPeerIDs] 한 곳이다(차단해 숨긴 사람 · 게이트가 꺼진 조립은 false).
     *
     * ★ 서버가 `target_focused` 로 거절해도 **여기서 그 사람을 집중으로 찍지 않는다** — 명부 둘을 다시 받아 따라온다([performSend]).
     *   로컬에서 찍으면 명부가 "아님"이라 말하는 동안에도 잠겨, 방금 집중을 끈 사람에게 영영 못 보낸다(기존 시험도 그 재전송을 잰다).
     */
    fun isPeerFocused(peerID: String): Boolean = peerID.isNotEmpty() && peerID in focusedPeerIDs

    /**
     * 집중 중인 사람 **전부** — 상대 집중의 출처는 이것 하나다([isPeerFocused] · 잠금 · 칩 · TalkBack 이 모두 여기서 읽는다). [focusSendGate] 가
     * 꺼졌으면(Windows 조립) 언제나 빈 집합이다 — 공용 화면(대화 목록 · 얼굴 띠)이 판 7 전 그림 그대로다.
     * 사람 줄이 여럿인 화면은 이 집합을 **한 번** 받아 줄마다 `in` 만 묻는다(줄마다 [isPeerFocused] 를 부르면 명부 둘을 줄 수만큼 다시 겹친다).
     * 읽는 화면(대표 답 #d_6A32rmcoJZZd "말 걸 수 있는 줄 전부"): 새 대화 시트 사람 줄 · 대화 이름표 · 메시지 탭 대화 목록 줄 ·
     * "지금 근무 중 · 바로 말 걸기" 얼굴 띠(TalkBack 만) · 지금 탭 근무 중 줄(`NowStore.focusedPeerIDs` — 폰 조립이 이것을 그대로 넘긴다).
     * 판([presenceBoard])에 칸을 다시 만들지 않는다(같은 사실의 출처가 두 벌이 된다 — iOS 1.0.17 검토).
     * 차단해 숨긴 사람은 **여기서** 거른다([MessagesFocusRules.focusedPeerIDs] 의 `hidden` — 판의 근무 점 · 상태메시지와 같은 규칙). 메시지 화면에는
     * 그 사람이 서지 않지만 지금 탭 근무 중 줄은 차단한 팀원도 세우므로, 거르는 곳이 화면마다 갈리지 않게 출처에서 한 번 거른다.
     */
    val focusedPeerIDs: Set<String>
        get() {
            if (!focusSendGate) return emptySet()
            val now = nowStore
            return MessagesFocusRules.focusedPeerIDs(
                nowDirectory = now?.let { if (it.hasLoadedDirectory) it.directory else null },
                messagesDirectory = if (directoryLoaded) directory else null,
                me = context.sessionStore.userID,
                hidden = hiddenBlockedPeerIDs,
            )
        }

    /**
     * 지금 탭 60초 틱(`NowStore.onPeriodicTick` — 폰 조립이 잇는다)이 부른다 — 켜짐으로 알고 메시지 화면(목록 · 대화)이 떠 있을 때만 내 집중을
     * 다시 묻는다([MessagesFocusRules.rechecksOnTick] — 맥 `refreshMyFocusModeIfFocused` 와 같은 규약). 맥에서 끈 집중을 메시지 화면에 머무는
     * 동안 따라잡는다(목록 위 한 줄도 입력줄 잠금도 함께 풀린다).
     */
    fun refreshMyFocusModeIfFocused() {
        if (!MessagesFocusRules.rechecksOnTick(myFocusMode, messagesShown = isMessagesScreenVisible)) return
        refreshMyFocusMode()
    }

    /**
     * 내 집중 한 행 GET(`fetchMyFocusMode` — `select=focus_mode`). 날아가는 중이면 또 띄우지 않는다.
     * 반영 규칙: 세대가 바뀌었으면 버린다 · 행·칸이 없거나(null) 실패하면 **아무것도 바꾸지 않는다**(모름을 꺼짐으로 읽으면 일시 장애 한 번에
     * 막아야 할 전송이 열리고, 켜짐으로 읽으면 전부 잠긴다) · 띄운 뒤에 서버 거절(`sender_focused`)로 켜짐을 들였으면 그보다 낡은 답이라 버린다.
     */
    private fun refreshMyFocusMode() {
        if (!focusSendGate || !isSignedIn) return
        val owner = runtime
        if (owner.myFocusFetchInFlight) return
        owner.myFocusFetchInFlight = true
        val serial = owner.nextSerial()
        val generation = context.generation
        val service = context.service
        scope.launch {
            val fetched: Boolean? = try {
                context.withSessionRetry { session -> service.fetchMyFocusMode(session.accessToken, session.userID) }
            } catch (_: Throwable) {
                null
            }
            if (generation != context.generation || owner !== runtime) return@launch
            owner.myFocusFetchInFlight = false
            if (fetched == null || serial <= owner.myFocusAppliedSerial) return@launch
            owner.myFocusAppliedSerial = serial
            if (myFocusMode != fetched) myFocusMode = fetched
        }
    }

    /**
     * 서버가 보내기를 **내** 집중으로 거절했다(`sender_focused` — 20261108121000). 이 폰은 몰랐다(알았으면 [focusBlock] 이 요청 전에 막았다) — 맥에서 켰다.
     * 켜짐으로 들여 [보내기] 잠금과 사유 줄이 따라오게 한다(맥 `adoptServerSenderFocused` 의 폰 짝). 폰은 PATCH 가 없어 맥의 의도 번호가 필요 없다 —
     * 그 전에 띄운 조회의 답만 낡은 것으로 버린다(`myFocusAppliedSerial`).
     */
    internal fun adoptServerSenderFocused() {
        runtime.myFocusAppliedSerial = runtime.nextSerial()
        if (myFocusMode != true) myFocusMode = true
    }

    // ---------------------------------------------------------------- 〔판 10 · WP-17〕 폰 집중 켜고 끄기

    /**
     * 폰이 집중을 켜고 끌 수 있나 — 폰 조립([focusSendGate] — Windows 동결 조립은 끔) · 로그인 · 서버 묶음이 `set_focus_mode` 를 실었다
     * ([focusFunctionBundled] — 〔WP-19〕 G06 부터) · 서버에 함수가 없다고 듣지 않았다([focusToggleAvailable] ≠ false).
     * 나 탭 설정 스위치 · 지금 탭 [집중] · 대화 [끄기] · 대화 목록 위 [끄기] 가 모두 이것 하나를 본다(짝 게이트 — 스토어 [setMyFocusMode] 도 같은 판정으로 막는다).
     */
    val canToggleFocusMode: Boolean get() = focusSendGate && isSignedIn && focusFunctionBundled && focusToggleAvailable != false

    /**
     * 〔판 10 · WP-19〕 `set_focus_mode` 는 서버 묶음 G06 부터 있다(계약 §10-2 · ◇41 `server_bundle`). 그 전 서버에 단추를 세우면 누를 때마다 PGRST202 를
     * 한 번 맞고서야 숨는다 — 서버 문이 말하는 묶음 번호(로그인 뒤 `app_bootstrap` 이 이긴다)가 6 이상일 때만 세운다. 모르면(null — 옛 서버 · 아직 못 받음) 숨긴다.
     */
    val focusFunctionBundled: Boolean get() = (context.serverGate.state.serverBundle ?: 0) >= FOCUS_FUNCTION_BUNDLE

    /** 나 탭 → 설정 '집중 모드' 스위치를 세울까(= [canToggleFocusMode]). 값을 모르면([myFocusMode] null) 스위치는 끈 채 잠긴다 — 지어내지 않는다. */
    val showsFocusModeSwitch: Boolean get() = canToggleFocusMode

    /** 설정 화면이 섰다 — 지난 실패 문구를 걷고 내 집중을 한 번 묻는다(스위치가 지금 값으로 서게 · 날아가는 중이면 겹쳐 띄우지 않는다). */
    fun focusSettingsDidAppear() {
        focusModeNotice = null
        refreshMyFocusMode()
        // 〔A11〕 '시간 정해 두기' 줄을 세울지 · 예약으로 켜졌는지(스위치가 꺼진 서버는 not_enabled → 숨김).
        refreshFocusSchedule()
    }

    /**
     * 〔WP-17 검토〕 지금 탭 오른쪽 위 [집중] 단추가 섰다(layout-B — B안이 §6 가정 A-08 보다 앞선다) — 내 집중을 한 번 묻는다(단추가 지금 값으로 서게 ·
     * 맥에서 바꾼 값을 따라가게). 날아가는 중이면 겹쳐 띄우지 않는다. 지난 실패 문구는 그대로 둔다(단추 아래 한 줄 — 다음 누름이 걷는다).
     */
    fun focusButtonDidAppear() {
        refreshMyFocusMode()
    }

    /** 설정 화면을 떠났다 — 실패 문구를 걷는다(대화 [끄기] 줄에 남지 않게). */
    fun focusSettingsDidDisappear() {
        focusModeNotice = null
    }

    /**
     * 집중을 켜고 끈다 — `set_focus_mode(p_on)` **하나로만**(profiles PATCH 의 focus_mode 는 금지 호출 그대로). 낙관 반영하지 않는다: 응답의 `focus_mode` 가
     * [myFocusMode] 의 새 값이다(서버가 거부 목록으로 바꿀 수 있다 — 거절이면 서버가 준 지금 값을 들인다).
     *  · ok → 응답 값(칸이 없으면 보낸 값) · 그 전에 띄운 집중 GET 의 답은 낡은 것으로 버린다.
     *  · denied → '지금은 집중 모드를 켤(끌) 수 없어요' · 응답에 값이 있으면 그 값.
     *  · 함수 없음(PGRST202 · 404 — null) → [focusToggleAvailable] = false(단추 숨김 · 문구 없음 — 사유 줄이 "맥에서 끄라"로 돌아간다).
     *  · 연결 · 서버 오류 · 모르는 낱말 → '집중 모드를 바꾸지 못했어요…'(값은 그대로).
     */
    fun setMyFocusMode(on: Boolean) {
        if (!canToggleFocusMode || isSavingFocusMode) return
        val owner = runtime
        val generation = context.generation
        val service = context.service
        isSavingFocusMode = true
        focusModeNotice = null
        scope.launch {
            val response = try {
                context.withSessionRetry { session -> service.setFocusMode(session.accessToken, on) }
            } catch (error: Throwable) {
                if (generation != context.generation || owner !== runtime) return@launch
                isSavingFocusMode = false
                if (AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) focusModeNotice = MessagesFocusText.changeFailed
                return@launch
            }
            if (generation != context.generation || owner !== runtime) return@launch
            isSavingFocusMode = false
            if (response == null) {
                focusToggleAvailable = false
                return@launch
            }
            focusToggleAvailable = true
            when (RPCStatus.recognized(response.status, RPCStatusWords.setFocusMode)) {
                RPCStatus.ok -> {
                    adoptMyFocusMode(response.focusMode ?: on)
                    // 〔A11〕 예약 중에 손으로 끄고 켜면 '예약으로 켜짐'이 바뀐다 — 줄 설명을 맞춘다(서버가 예약을 받을 때만).
                    if (focusScheduleAvailable == true) refreshFocusSchedule()
                }
                RPCStatus.denied -> {
                    response.focusMode?.let(::adoptMyFocusMode)
                    focusModeNotice = if (on) MessagesFocusText.deniedOn else MessagesFocusText.deniedOff
                }
                else -> focusModeNotice = MessagesFocusText.changeFailed
            }
        }
    }

    // ---------------------------------------------------------------- 〔A11〕 집중 모드 시간 정해 두기(아이폰 1.0.27 MessagesStore 와 같은 규칙)

    /**
     * 예약을 다시 읽는다 — 설정 화면이 설 때 · 집중을 켜고 끈 뒤 · 실시간 `focus_update`. 폰이 집중을 켤 수 없는 서버면 묻지 않는다.
     * 망 · 서버 오류면 값을 바꾸지 않는다(줄을 숨기지도 세우지도 않음). 날아가는 중이면 겹쳐 띄우지 않는다.
     */
    fun refreshFocusSchedule() {
        if (!canToggleFocusMode || focusScheduleFetchInFlight) return
        focusScheduleFetchInFlight = true
        val owner = runtime
        val serial = owner.nextSerial()
        val generation = context.generation
        val service = context.service
        scope.launch {
            val fetched = try {
                Result.success(context.withSessionRetry { session -> service.fetchMyFocusSchedule(session.accessToken) })
            } catch (e: Throwable) {
                Result.failure(e)
            }
            if (generation != context.generation || owner !== runtime) return@launch
            focusScheduleFetchInFlight = false
            if (fetched.isFailure) return@launch
            applyFocusSchedule(fetched.getOrNull(), serial)
        }
    }

    /** 응답 들이기: 함수 없음(null) · not_enabled · unauthorized · 모르는 status → 줄을 숨긴다. ok → 예약 · 예약으로 켜짐 · 집중 값. */
    private fun applyFocusSchedule(response: com.yehsung.aingcheck.core.wire.models.FocusScheduleResponse?, serial: Int) {
        if (response == null || response.status != "ok") {
            focusScheduleAvailable = false
            focusSchedule = null
            focusScheduleUntil = null
            return
        }
        focusScheduleAvailable = true
        if (focusSchedule != response.schedule) focusSchedule = response.schedule
        val until = if (response.bySchedule == true) FocusScheduleRules.parseInstant(response.until) else null
        if (focusScheduleUntil != until) focusScheduleUntil = until
        // 서버가 같이 준 집중 값 — 그 뒤에 띄운 조회 · 켜고 끄기의 답이 이미 들었으면 낡은 것으로 버린다.
        val value = response.focusMode
        if (value != null && serial > runtime.myFocusAppliedSerial) {
            runtime.myFocusAppliedSerial = serial
            if (myFocusMode != value) myFocusMode = value
        }
    }

    /**
     * 예약 저장(끄기 = enabled false, 값은 남김). 서버가 곧바로 판정한다(지금이 예약 안이면 바로 켜짐 — 응답에 실린다).
     * true = 저장됨(화면이 닫힌다). 거절 · 실패는 [focusScheduleNotice] 한 줄 · not_enabled · 함수 없음은 줄을 숨긴다(화면도 닫힌다 — true).
     */
    suspend fun saveFocusSchedule(schedule: com.yehsung.aingcheck.core.wire.models.FocusSchedule): Boolean = outlivingTheScreen { saveFocusScheduleToEnd(schedule) }

    private suspend fun saveFocusScheduleToEnd(schedule: com.yehsung.aingcheck.core.wire.models.FocusSchedule): Boolean {
        if (!canToggleFocusMode || focusScheduleAvailable != true || isSavingFocusSchedule) return false
        if (schedule.enabled && !FocusScheduleRules.canSave(schedule)) {
            focusScheduleNotice = if (schedule.days and FocusScheduleRules.EVERY_DAY == 0) FocusScheduleText.noDays else FocusScheduleText.invalid
            return false
        }
        val owner = runtime
        val generation = context.generation
        val service = context.service
        val serial = owner.nextSerial()
        isSavingFocusSchedule = true
        focusScheduleNotice = null
        val response = try {
            context.withSessionRetry { session -> service.setFocusSchedule(session.accessToken, schedule) }
        } catch (error: Throwable) {
            if (generation != context.generation || owner !== runtime) return false
            isSavingFocusSchedule = false
            if (AuthErrorRules.classify(error) != AuthErrorDisposition.cancelled) focusScheduleNotice = FocusScheduleText.saveFailed
            return false
        }
        if (generation != context.generation || owner !== runtime) return false
        isSavingFocusSchedule = false
        return when (response?.status) {
            "ok" -> {
                applyFocusSchedule(response, serial)
                true
            }
            "invalid" -> {
                focusScheduleNotice = if (response.field == "p_days") FocusScheduleText.noDays else FocusScheduleText.invalid
                false
            }
            "not_enabled", null -> {
                // 스위치가 내려갔거나(또는 함수가 없다) — 줄을 숨기고 화면을 닫는다.
                applyFocusSchedule(null, serial)
                true
            }
            else -> {
                focusScheduleNotice = FocusScheduleText.saveFailed
                false
            }
        }
    }

    /** 정하는 화면을 떠났다 — 실패 문구를 걷는다. */
    fun focusScheduleDidDisappear() {
        focusScheduleNotice = null
    }

    /** 집중 모드 줄 설명 자리 — 예약으로 켜져 있고 끝이 아직 안 왔으면 '정한 시간이라 7:00까지 켜져 있어요', 아니면 null(지금 설명 그대로). */
    fun focusScheduleDetail(nowSeconds: Double): String? {
        val until = focusScheduleUntil ?: return null
        if (focusScheduleAvailable != true || myFocusMode != true || until <= nowSeconds) return null
        return FocusScheduleText.onBySchedule(until)
    }

    /** 지금 시계로 [focusScheduleDetail]. */
    fun focusScheduleDetail(): String? = focusScheduleDetail(context.clock.now().timeIntervalSince1970)

    /** 실시간 `focus_update` — 서버 예약이 내 집중을 켜거나 껐다. 페이로드는 믿지 않고 다시 읽는다(로그인 · 앞일 때만). */
    fun realtimeFocusUpdate() {
        if (!isSignedIn || !isAppActive || !canToggleFocusMode) return
        refreshMyFocusMode()
        if (focusScheduleAvailable == true) refreshFocusSchedule()
    }

    /** 서버가 답한 내 집중을 들인다 — 그 전에 띄운 조회의 답은 낡았다(`myFocusAppliedSerial` — [adoptServerSenderFocused] 와 같은 장부). */
    private fun adoptMyFocusMode(value: Boolean) {
        runtime.myFocusAppliedSerial = runtime.nextSerial()
        if (myFocusMode != value) myFocusMode = value
    }

    /** 사람 찾기 목록(검색 + 차단해 숨긴 사람 제외). 정렬 입력은 **언제나 명시적으로** 넘긴다(그 순간의 합친 안 읽음). */
    fun filteredDirectory(query: String): List<PokeDirectoryEntry> {
        val hidden = hiddenBlockedPeerIDs
        val visible = if (hidden.isEmpty()) directory else directory.filter { it.userID !in hidden }
        return MessagesDirectoryRules.filter(visible, query, unreadPeerIDs = sortUnreadPeerIDs, collation = collation)
    }

    /** 사람 찾기에 **보일 사람** — 이름 찾기([filteredDirectory]) 결과에서 거르기 칸에 안 드는 사람을 뺀다(순서 그대로 · AND). */
    fun visibleDirectory(query: String): List<PokeDirectoryEntry> {
        val found = filteredDirectory(query)
        val presence = directoryPresenceFilter
        return if (presence == MessagesPresenceFilter.all) found else found.filter(presence::admits)
    }

    /** 거르기 칸 고르기. 같은 값은 쓰지 않는다(재구성이 헛돌지 않게). 네트워크는 건드리지 않는다. */
    fun selectDirectoryPresenceFilter(filter: MessagesPresenceFilter) {
        if (directoryPresenceFilter == filter) return
        directoryPresenceFilter = filter
    }

    // ---------------------------------------------------------------- 화면 사건

    fun listDidAppear() {
        isListVisible = true
        if (!isSignedIn) return
        // 내 집중도 이때 묻는다([myFocusMode] ①-2) — 목록 위 한 줄([MessagesFocusRules.listNotice])이 맥에서 켜고 끈 값을 따라온다.
        // 이력 스로틀(아래)과 묶지 않는다: 그 창 안에 대화에서 돌아와도 내 집중은 그 사이 맥에서 바뀌었을 수 있다(조회 규칙은 refreshMyFocusMode 그대로 —
        // 게이트가 꺼진 조립은 요청이 없다).
        refreshMyFocusMode()
        val now = context.clock.now()
        val due = !historyLoaded || runtime.historyStale ||
            now.timeIntervalSince(runtime.lastListRefreshAt) >= listRefreshThrottleSeconds
        if (!due) return
        runtime.lastListRefreshAt = now
        requestActivityRefresh(includeHistory = true)
    }

    fun listDidDisappear() {
        isListVisible = false
    }

    /** 당겨서 새로고침(스로틀 없음). 끝날 때까지 기다린다. 차단 한 줄은 이 순간 지운다. */
    suspend fun refreshNow() {
        blockNotice = null
        blockNoticeIsError = false
        if (!isSignedIn) return
        runtime.lastListRefreshAt = context.clock.now()
        runtime.archivedForce = true
        requestActivityRefresh(includeHistory = true)?.join()
    }

    /** 대화 화면의 [다시 시도]. 이력을 곧바로 다시 받고, 그래도 상대 이름을 모르면 사람 찾기를 다시 받는다(스로틀 무시). */
    suspend fun retryConversation(peerID: String) {
        if (!isSignedIn || peerID.isEmpty()) return
        refreshNow()
        if (!isSignedIn || peerName(peerID) != null) return
        loadDirectory(force = true)
    }

    /** 대화 화면이 섰다. `token` 은 뷰 인스턴스마다 다르다 — 같은 상대의 새 화면이 옛 화면의 사라짐보다 먼저 서도 표시가 꺼지지 않게. */
    fun conversationDidAppear(peerID: String, token: String) {
        if (peerID.isEmpty()) return
        // 이전 대화 더 보기(판 9): 다른 상대의 지난 쪽은 비우고(남의 30일 대화가 다른 화면에 붙지 않게), 함수 없음 숨김은 모름으로 되돌린다.
        if (runtime.shownConversations.lastOrNull()?.second != peerID &&
            (olderPages.keys.any { it != peerID } || olderCursors.keys.any { it != peerID })
        ) {
            clearOlderMessages()
        }
        rearmOlderMessagesAvailability()
        runtime.shownConversations.removeAll { it.first == token }
        runtime.shownConversations += token to peerID
        openConversationPeerID = peerID
        // 〔판 13 · 반응〕 다른 상대면 받아 둔 반응을 비운다(읽기는 아래 이력이 오면).
        reactions.conversationDidAppear(peerID)
        // 사진(판 9): 닫힌 문 · 함수 없음 숨김을 되돌리고, 다른 사람의 사진 상태를 걷고, 사진 칸을 한 번 묻는다.
        armPhotoMeta(peerID)
        syncRouterVisibility()
        if (!isSignedIn) return
        legacyReadStamps = legacyReadStamps + (peerID to context.clock.now().timeIntervalSince1970)
        evaluateReadMarking()
        requestActivityRefresh(includeHistory = true)
        // 〔다음 판 12-05 · 대표 "지난 대화 더보기 버튼을 없애고 자동으로 최근 일정 대화 수 까지만 처음 불러오고"〕 대화를 열면 최근 한 쪽
        //   ([MessageNoticeText.olderPageLimit] = 50)을 먼저 받는다 — 30일 줄에서 연 대화(24시간 머리에 말이 없다)도 빈 채로 서지 않는다.
        //   그 위는 화면이 위 끝에 가까워질 때 저절로 잇는다([MessagesOlderAutoLoad]). 이미 받은 쪽이 있거나 끝이면 다시 묻지 않는다.
        //   〔아이폰 1.0.23 0ab82e31 과 맞춤〕 24시간 머리에 이 상대 말이 이미 한 쪽(50) 이상이면 열 때는 부르지 않는다.
        val alreadyPaged = !olderPages[peerID].isNullOrEmpty() || olderHasMore[peerID] != null
        if (MessagesOlderAutoLoad.loadsFirstPageOnOpen(thread(peerID)?.messages?.size ?: 0, alreadyPaged)) loadOlderMessages(peerID)
        // 내 집중도 이때 묻는다([myFocusMode] ①) — 폰은 집중을 스스로 바꾸지 않으니 맥이 바꾼 값을 여기서 따라간다.
        refreshMyFocusMode()
        // 〔판 13 · A05〕 끈 상대 목록(종 상태 · 함수 유무)도 이때 한 번 — 다른 기기에서 바꾼 값을 따라간다(게이트가 꺼진 조립은 요청 없음).
        mutes.refresh()
        // 〔판 10 · WP-11〕 group 모드는 칸 없는 줄의 읽기만 보조 판정(명부에 없으면 못 보냄)에 명부가 필요하다 — 이름을 알아도 받는다.
        //   모드가 바뀐 뒤 받아 둔 명부(다른 모드의 것)도 다시 받는다.
        if ((!directoryLoaded || !directoryIsCurrentMode) && (thread(peerID) == null || isGroupMode)) loadDirectory()
    }

    fun conversationDidDisappear(token: String) {
        runtime.shownConversations.removeAll { it.first == token }
        val current = runtime.shownConversations.lastOrNull()?.second
        if (openConversationPeerID != current) openConversationPeerID = current
        // 대화를 다 닫으면 지난 쪽 · 사진 칸 · 고른 사진을 비운다(다시 열면 다시 묻는다 — 맥 패널 닫기 · 아이폰과 같다). 그림 캐시는 남는다.
        if (current == null) {
            clearOlderMessages()
            clearPhotoConversation()
            mutes.conversationDidDisappear()
            reactions.conversationDidDisappear()
        } else if (reactions.conversationDidAppear(current)) {
            // 아래 깔린 다른 상대의 대화로 돌아왔다 — 그 대화의 반응을 다시 읽는다(이력은 이미 받아 둔 채라 기다리지 않는다).
            reactions.historyDidLoad()
        }
        syncRouterVisibility()
    }

    // ---------------------------------------------------------------- 보내기

    /**
     * [보내기]. **조합 중이면 보내지 않는다**(`isComposing` — 화면이 조합을 확정한 뒤 다시 부른다). 보냈으면(왕복을 띄웠으면) true.
     * 누르는 즉시 입력칸을 비우고 자리 말풍선을 세운다. 〔판 20 · 대표 #d_slXtli4QPfdV〕 답을 못 받으면 그 줄이 느낌표 · [다시 보내기]로 남고, 서버가
     * 거절하면 입력칸이 비었을 때만 글을 되돌린다(다음 글을 치고 있으면 칸은 두고 느낌표 줄로 남긴다) — **보내지 못한 글은 사라지지 않는다**.
     * 입력칸을 비우는 자리는 **여기 하나다**(이모티콘 입구는 초안을 읽지도 쓰지도 않는다).
     *
     * 집중(판 7)이 막으면 [canSend] 가 거짓이라 요청을 띄우지 않고 false 다 — **초안은 그대로 남는다**(비우는 줄보다 앞에서 돌아선다).
     * 사유는 [sendNotices] 에 적지 않는다: 입력줄과 이모티콘 시트가 [focusBlock] 을 **바로** 읽어 늘 띄우므로([MessagesComposerRules.noticeLine]),
     * 여기 적어 두면 집중이 풀린 뒤에도 옛 사유가 결과 문구 자리에 남아 "아직 막혔다"고 말한다.
     */
    fun sendDraft(peerID: String, isComposing: Boolean): Boolean {
        if (isComposing || !canSend(peerID)) return false
        val validation = MessageBody.validate(draft(peerID)) as? MessageBodyValidation.ok ?: return false
        drafts = drafts + (peerID to "")
        // 답을 못 받은 같은 글이 느낌표로 남아 있는데 똑같이 다시 쳤다 — 새 글이 아니라 그 줄을 다시 보낸다(두 통이 되지 않게).
        failedTwin(validation.value, peerID, replyDrafts[peerID]?.messageID)?.let { twin ->
            takeReplyDraft(peerID)
            return resendFailed(twin)
        }
        return performSend(validation.value, peerID, restoresDraftOnFailure = true, replyTo = takeReplyDraft(peerID))
    }

    // ---------------------------------------------------------------- 〔판 16 다음 · 답장 · 계약 reply-1218/CONTRACT-reply-server.md〕

    /** [답장] 메뉴 · 띠 문 — 그룹 모드 ∧ `features.chat_reply`. 꺼져 있어도 받은 답장(`reply_to`)은 그린다. */
    val replyOn: Boolean get() = isSignedIn && context.serverGate.state.chatReplyOn

    fun replyDraft(peerID: String): ChatReplyTo? = replyDrafts[peerID]?.takeIf { replyOn }

    /** [답장]을 눌렀다 — 그 상대의 띠를 이 원글로 세운다(다른 글에 또 누르면 바뀐다). 문이 닫혀 있으면 아무것도 안 한다. */
    fun startReply(peerID: String, quote: ChatReplyTo) {
        if (!replyOn || peerID.isEmpty()) return
        replyDrafts = replyDrafts + (peerID to quote)
        sendNotices = sendNotices - peerID
    }

    /** 띠 ✕ — 띠만 내린다(쓰던 글은 그대로 · 보통 글로 보낸다). */
    fun cancelReply(peerID: String) {
        if (peerID in replyDrafts) replyDrafts = replyDrafts - peerID
    }

    /** 이 줄에 [답장]을 세우나 — 문 · 서버에 닿은 글(이력 줄은 다 닿았다) · 지운 글 자리표가 아니다. */
    fun canReply(entry: MessageEntry): Boolean =
        ChatReplyRules.canReply(replyOn, delivered = true, isPlaceholder = ChatUnsendRules.isPlaceholder(entry.wire.body, entry.wire.photo != null))

    /** 띠에 세울 원글 요약(라벨은 원글 쓴 사람 기준 — 내 글이면 '나에게 답장'). */
    fun quote(entry: MessageEntry): ChatReplyTo = ChatReplyRules.quote(
        messageID = entry.id,
        userID = if (entry.isMine) null else entry.peerUserID,
        name = if (entry.isMine) null else entry.peerName,
        mine = entry.isMine,
        body = entry.wire.body,
        hasPhoto = entry.wire.photo != null,
    )

    /** 보내는 순간 띠를 내리고 원글을 넘긴다(문이 닫혔으면 보통 글). */
    private fun takeReplyDraft(peerID: String): ChatReplyTo? {
        val reply = replyDrafts[peerID] ?: return null
        replyDrafts = replyDrafts - peerID
        return reply.takeIf { replyOn }
    }

    /**
     * 지금 아잉이 이모티콘을 보낼 수 있는가(1.0.12). 입력칸 글을 보지 않는다 — [canSend] 의 조건에 왕복 중이 아닐 것을 더한다
     * (집중은 본다 — 판 7, 글과 같은 [focusBlock] 규칙).
     */
    fun canSendSticker(peerID: String): Boolean =
        isSignedIn && peerID.isNotEmpty() && !isSending && focusBlock(peerID) == null && sendBlock(peerID) == null

    /**
     * 이모티콘 한 장을 보낸다(1.0.12). **입력칸을 거치지 않는다** — 초안을 읽지도 쓰지도 않는다(맥에서 난 결함 둘).
     * 집중(판 7)이 막으면 [canSendSticker] 가 거짓이라 요청 없이 false 다 — 사유는 시트가 [focusBlock] 으로 바로 띄운다([sendDraft] 주석).
     */
    fun sendSticker(sticker: AingSticker, peerID: String): Boolean {
        if (!canSendSticker(peerID)) return false
        return performSend(sticker.token, peerID, restoresDraftOnFailure = false, replyTo = takeReplyDraft(peerID))
    }

    /**
     * 본문 하나를 보낸다 — 자리 말풍선 · 재시도 · 세대 가드 · 실패 문구 · 성공 뒤 이력 재조회의 **공통 몸통**. 입구는 둘뿐이다.
     * `restoresDraftOnFailure`: 초안 전송 true · 이모티콘 false(가르는 기준은 글자가 아니라 **의도**다).
     *
     * 전송 멱등 키(원본 CheckMobileKit/Messages/MessagesStore.swift performSend @ 1a5eeca6 · 서버 20261101131000):
     *  ⓐ 자리 말풍선 id 가 곧 키다. ⓑ 왕복이 모호하게 실패하면([MessagesSendRules.isAmbiguousFailure]) [sendRetryDelaySeconds] 뒤 **같은 키로 한 번만**
     *  다시 보낸다 — 이 실행에서 서버가 키를 안다는 증거(`serverKnowsSendKey`)를 본 뒤에만(증거는 마지막 ok 가 정한다). ⓒ 답을 못 받고 끝난 전송은 기억했다가
     *  창 안에 같은 상대에게 같은 본문을 다시 보내면 그 키를 쓴다. 서버가 확정 답을 준 전송은 기억하지 않는다. ⓓ 말풍선 확정은 그대로 이력 재조회가 거둔다.
     */
    private fun performSend(body: String, peerID: String, restoresDraftOnFailure: Boolean, replyTo: ChatReplyTo? = null): Boolean {
        val now = context.clock.now()
        val localID = reusableSendKey(peerID, body, now) ?: newLocalID()
        pendingOutgoing = pendingOutgoing +
            MessagesPendingOutgoing(localID, peerID, body, now, MessagesPendingOutgoing.State.queued, replyTo)
        if (restoresDraftOnFailure) runtime.composerSends += localID
        sendNotices = sendNotices - peerID
        enqueueSend(localID, peerID)
        return true
    }

    // ---------------------------------------------------------------- 〔판 20〕 대화마다 한 줄로 차례대로 보내기

    private fun enqueueSend(id: String, peerID: String) {
        runtime.sendLanes.getOrPut(peerID) { ArrayDeque() }.addLast(id)
        pumpSends(peerID)
    }

    /** 그 대화의 줄을 앞에서부터 하나씩 보낸다. 이미 돌고 있거나 그 상대에게 사진을 보내는 중이면 끝난 뒤 이어진다. */
    private fun pumpSends(peerID: String) {
        if (peerID in sendingPeers || photoSendingPeer == peerID) return
        val first = nextQueuedSend(peerID) ?: return
        sendingPeers = sendingPeers + peerID
        val generation = context.generation
        scope.launch {
            var id: String? = first
            while (id != null) {
                deliverSend(id, peerID, generation)
                // 로그아웃했으면 줄 · 표시는 이미 비었다 — 다음 계정의 것을 건드리지 않는다.
                if (generation != context.generation) return@launch
                id = nextQueuedSend(peerID)
            }
            sendingPeers = sendingPeers - peerID
        }
    }

    /** 줄 맨 앞의 글을 꺼내 '보내는 중'으로 둔다. */
    private fun nextQueuedSend(peerID: String): String? {
        val lane = runtime.sendLanes[peerID] ?: return null
        while (true) {
            val id = lane.removeFirstOrNull() ?: break
            if (pendingOutgoing.none { it.id == id && it.state == MessagesPendingOutgoing.State.queued }) continue
            setPendingState(id, MessagesPendingOutgoing.State.sending)
            return id
        }
        runtime.sendLanes.remove(peerID)
        return null
    }

    private fun setPendingState(id: String, state: MessagesPendingOutgoing.State) {
        pendingOutgoing = pendingOutgoing.map { if (it.id == id) it.copy(state = state) else it }
    }

    /** 느낌표 줄의 [다시 보내기] — 같은 번호 · 같은 답장으로 줄 끝에 다시 선다. 막힌 상태(집중 · 정지 …)면 보내지 않는다(까닭은 입력줄이 말한다). */
    fun resendFailed(id: String): Boolean {
        val item = pendingOutgoing.firstOrNull { it.id == id && it.state == MessagesPendingOutgoing.State.failed } ?: return false
        val peerID = item.peerUserID
        if (!isSignedIn || focusBlock(peerID) != null || sendBlock(peerID) != null) return false
        // 지금 보내는 글이니 맨 아래로 내린다(서버도 그 차례로 둔다).
        pendingOutgoing = pendingOutgoing.filter { it.id != id } +
            item.copy(createdAt = context.clock.now(), state = MessagesPendingOutgoing.State.queued)
        sendNotices = sendNotices - peerID
        enqueueSend(id, peerID)
        return true
    }

    /** 느낌표 줄을 길게 눌러 [지우기] — 이 폰에서만 걷는다(서버에 닿지 않은 글이다). 지운 글의 까닭이 입력칸 위에 남지 않게 함께 내린다. */
    fun discardFailed(id: String) {
        val item = pendingOutgoing.firstOrNull { it.id == id && it.state == MessagesPendingOutgoing.State.failed } ?: return
        pendingOutgoing = pendingOutgoing.filter { it.id != id }
        sendNotices = sendNotices - item.peerUserID
        runtime.composerSends -= id
    }

    /** 답을 못 받은 채 느낌표로 남은 같은 글 · 같은 답장(같은 번호를 다시 쓸 수 있는 동안만). */
    private fun failedTwin(body: String, peerID: String, replyTo: String?): String? {
        val now = context.clock.now()
        return pendingOutgoing.lastOrNull { item ->
            item.state == MessagesPendingOutgoing.State.failed && item.peerUserID == peerID && item.body == body && item.replyTo?.messageID == replyTo &&
                runtime.unconfirmedSends.any { it.key == item.id && now.timeIntervalSince(it.failedAt) <= unconfirmedSendReuseSeconds }
        }?.id
    }

    private suspend fun deliverSend(localID: String, peerID: String, generation: Int) {
        val item = pendingOutgoing.firstOrNull { it.id == localID } ?: return
        val body = item.body
        val replyTo = item.replyTo
        val service = context.service
        var notice: String? = null
        var succeeded = false
        var answered = false
        var refreshesDirectory = false
        var refreshesHistory = false
        // 〔답장〕 서버가 원글에 답할 수 없다고 했다(글은 안 들어갔다) — 띠는 내린 채, 쓴 글은 입력칸으로, '원래 글에 답할 수 없어요'.
        var replyUnavailable = false
        suspend fun roundTrip(): Result<PokeSendResponse> = try {
            Result.success(context.withSessionRetry { session -> service.sendMessage(session.accessToken, peerID, body, localID, replyTo?.messageID) })
        } catch (error: Throwable) {
            Result.failure(error)
        }
        var result = roundTrip()
        if (generation != context.generation) return
        val firstFailure = result.exceptionOrNull()
        if (firstFailure != null && runtime.serverKnowsSendKey && MessagesSendRules.isAmbiguousFailure(firstFailure)) {
            // ⓑ 응답 유실 재시도 — 같은 코루틴 · 같은 키 · 한 번. 기다리는 동안 로그아웃했으면 나가지 않는다(세대 가드).
            sleep(sendRetryDelaySeconds)
            if (generation != context.generation) return
            result = roundTrip()
            if (generation != context.generation) return
        }
        result.fold(
            onSuccess = onSuccess@{ response ->
                answered = true
                if (replyTo != null && ChatReplyRules.isUnavailable(response.status)) {
                    replyUnavailable = true
                    notice = ChatReplyText.unavailable
                    forgetUnconfirmedSends(peerID, body, localID)
                    return@onSuccess
                }
                // 게이트가 꺼진 조립(Windows v1 동결)은 sender_focused 를 갈래가 생기기 전처럼 일반 안내로 접는다 — 동작 그대로.
                val outcome = MessageSendOutcome.of(response).let {
                    if (!focusSendGate && it == MessageSendOutcome.SenderFocused) MessageSendOutcome.Invalid else it
                }
                // 〔판 10 · WP-11〕 group 의 invalid 는 그 상대가 읽기만으로 보이면 '같은 그룹이 아니라서'(서버는 이유를 싣지 않는다 — 계약 §0-5 ③).
                notice = MessagesSendRules.notice(outcome, response.maxLength, isGroupMode, canReach(peerID))
                succeeded = outcome == MessageSendOutcome.Ok
                // 〔판 10 · WP-11〕 group 의 invalid — 소속이 바뀌었을 수 있다. 이력(can_send)과 명부를 다시 받아 읽기만 판정이 따라오게 한다.
                if (isGroupMode && outcome == MessageSendOutcome.Invalid) refreshesHistory = true
                // ★ 게이트가 켜졌으면 지금 탭 명부도 받는다(겹치기 순서 함정 — [refreshPeopleDirectories]). 상대를 여기서 집중으로 찍지는 않는다
                //   ([isPeerFocused] 주석). `target_focused` 문구는 명부가 그 사람을 집중으로 알게 되면 상태로 넘어간다([settleFocusNotices]).
                refreshesDirectory = outcome == MessageSendOutcome.TargetNotWorking ||
                    (focusSendGate && outcome == MessageSendOutcome.TargetFocused) || refreshesHistory
                // 내 집중으로 거절했다 — 이 폰은 몰랐다. 켜짐으로 들인다. 문구는 [sendNotices] 에 적지 않는다: 켜짐을 들인 순간부터 [focusBlock] 이
                // 같은 문장(MessageNoticeText.senderFocused)을 입력줄에 띄우고, 맥에서 끈 값을 받으면 그 줄과 함께 사라진다. 적어 두면 집중이 풀린 뒤에도
                // "맥에서 집중을 끄면 보낼 수 있어요"가 켜진 [보내기] 위에 남는다(아이폰 1.0.17 99bd480d · 검토 F1).
                // 게이트가 꺼진 조립은 위에서 Invalid 로 접혀 이 갈래에 오지 않는다.
                if (outcome == MessageSendOutcome.SenderFocused) {
                    adoptServerSenderFocused()
                    notice = null
                }
                // 깃발은 **마지막 ok** 가 정한다 — message_id 없는 ok 는 키를 모르는 판이다. 거절 status 는 판을 말하지 않으니 건드리지 않는다.
                if (succeeded) runtime.serverKnowsSendKey = response.messageId != null
                // 이 폰이 보낸 말은 사진 칸을 물어본 것으로 친다(글이라 물을 것이 없다 — 보낼 때마다 묻지 않게).
                if (succeeded) noteMessageSentForPhotos(response.messageId, peerID)
                // 확정 답 — 이 키·이 (상대, 본문)의 기억을 지운다.
                forgetUnconfirmedSends(peerID, body, localID)
            },
            onFailure = {
                // ⓒ 던져진 실패는 모두 "답을 못 읽었다"로 기억한다(4xx·취소 포함) — 넓게 잡는 쪽이 두 통을 막는다.
                // 이력이 이미 이 말을 들고 왔으면 기억하지 않는다 — 다음에 친 같은 말은 새 말이다.
                if (pendingOutgoing.any { it.id == localID }) rememberUnconfirmedSend(peerID, body, localID)
            },
        )
        if (succeeded) {
            runtime.composerSends -= localID
            setPendingState(localID, MessagesPendingOutgoing.State.sent(runtime.nextSerial()))
            // 방금 보낸 말이 서버 행으로 서게 이력을 곧바로 받는다(자리 말풍선은 그 응답이 거둔다).
            requestActivityRefresh(includeHistory = true)
            return
        }
        when {
            // 왕복하는 사이 이력이 이 말을 들고 와 자리 말풍선이 이미 진짜 행으로 바뀌었다(답만 잃었다) — 되돌리거나 느낌표를 세우지 않는다.
            pendingOutgoing.none { it.id == localID } -> runtime.composerSends -= localID
            // 답을 못 받았다 — 줄이 느낌표 · [다시 보내기]로 남는다(문구를 겹쳐 세우지 않는다). 입력칸은 건드리지 않는다.
            !answered -> setPendingState(localID, MessagesPendingOutgoing.State.failed)
            // 서버가 거절했다 — 다시 보내도 같다. 칸이 비었으면 글을 돌려놓고, 다음 글을 치고 있으면(또는 이모티콘) 느낌표 줄로 남긴다.
            else -> {
                if (localID in runtime.composerSends && draft(peerID).isEmpty()) {
                    pendingOutgoing = pendingOutgoing.filter { it.id != localID }
                    runtime.composerSends -= localID
                    drafts = drafts + (peerID to body)
                    // 〔답장〕 답장이 거절된 게 아니면 띠도 되돌린다(그 사이 다른 글에 [답장]을 눌렀으면 그대로).
                    if (replyTo != null && !replyUnavailable && peerID !in replyDrafts && replyOn) replyDrafts = replyDrafts + (peerID to replyTo)
                } else {
                    // 원래 글에 답할 수 없다 — [다시 보내기]는 보통 글로 간다.
                    pendingOutgoing = pendingOutgoing.map {
                        if (it.id == localID) it.copy(state = MessagesPendingOutgoing.State.failed, replyTo = replyTo.takeUnless { replyUnavailable }) else it
                    }
                }
                notice?.let { sendNotices = sendNotices + (peerID to it) }
            }
        }
        if (refreshesDirectory) refreshPeopleDirectories()
        if (refreshesHistory) requestActivityRefresh(includeHistory = true)
    }

    // ---------------------------------------------------------------- 사람 찾기

    /** 창 안에 답을 못 받은 같은 (상대, 본문) 전송이 있으면 그 키(ⓒ). 지난 기억은 여기서 걷는다. 떠 있는 자리 말풍선 id 와 겹치면 쓰지 않는다. */
    private fun reusableSendKey(peerID: String, body: String, now: SwiftDate): String? {
        val window = unconfirmedSendReuseSeconds
        runtime.unconfirmedSends.removeAll { now.timeIntervalSince(it.failedAt) > window }
        val entry = runtime.unconfirmedSends.lastOrNull { it.peerUserID == peerID && it.body == body } ?: return null
        return if (pendingOutgoing.any { it.id == entry.key }) null else entry.key
    }

    /**
     * 이 전송과 같은 (상대, 본문)의 옛 기억을 지운다. 느낌표로 남아 있는 **다른 줄**의 기억은 둔다 — 같은 글자의 답장 줄 · 보통 줄은 서로 다른 글이라,
     * 지우면 그 줄을 똑같이 다시 쳤을 때 새 번호로 나가 두 통이 된다([failedTwin]).
     */
    private fun forgetUnconfirmedSends(peerID: String, body: String, key: String) {
        runtime.unconfirmedSends.removeAll { entry ->
            entry.key == key || (entry.peerUserID == peerID && entry.body == body &&
                pendingOutgoing.none { it.id == entry.key && it.state == MessagesPendingOutgoing.State.failed })
        }
    }

    /** 답을 못 받고 끝난 전송을 기억한다(같은 키·같은 (상대, 본문)의 옛 기억은 바꿔 끼운다 · 시각은 마지막 실패). */
    private fun rememberUnconfirmedSend(peerID: String, body: String, key: String) {
        forgetUnconfirmedSends(peerID, body, key)
        runtime.unconfirmedSends += MessagesUnconfirmedSend(peerID, body, key, context.clock.now())
        // 끝없이 쌓이지 않게 — 오래된 것부터 버린다.
        while (runtime.unconfirmedSends.size > 16) runtime.unconfirmedSends.removeAt(0)
    }

    /**
     * 사람 명부 **둘**을 지금 다시 받는다 — 메시지 명부([loadDirectory] force)와 (게이트가 켜졌으면) 지금 탭 명부([NowStore.refresh]).
     * 집중 판정([isPeerFocused] — [MessagesFocusRules.focusedPeerIDs])은 지금 탭 명부가 메시지 명부를 **받은 시각과 상관없이 덮는다** — 메시지 명부만
     * 다시 받으면 지금 탭이 쥔 최대 60초 낡은 값이 이겨, 방금 집중을 끈 사람의 칩·잠금이 다음 틱까지 남는다(아이폰 1.0.17 99bd480d · 검토 F5).
     * 부르는 자리: 서버 거절(`target_focused` · `target_not_working` — [performSend]) · 새 대화 시트의 [다시 시도]. 사람이 누를 때만 일어난다.
     * 게이트가 꺼진 조립(Windows v1 동결)은 지금처럼 메시지 명부만 받는다.
     */
    fun refreshPeopleDirectories() {
        loadDirectory(force = true)
        if (focusSendGate) nowStore?.refresh()
    }

    /**
     * 사람 명부가 새로 섰다(메시지 명부는 [loadDirectory] 끝 · 지금 탭 명부는 폰 조립이 잇는 `NowStore.onDirectoryApplied`). 서버 거절로 세운 상대 집중
     * 문구(`target_focused`)를 명부가 그 사람을 **집중으로 알게 된 뒤** 걷는다: 그때부터는 [focusBlock] 이 같은 문장을 띄우고, 상대가 끄면 그 줄과 함께
     * 사라진다(아이폰 1.0.17 `settleFocusNotices` · 검토 F2). 명부가 아직 모르면(옛 7칸 서버 · 조회 실패 · 다른 명부가 더 낡음) 남긴다 — 그동안 유일한
     * 사유이고, 다음 전송이 지운다. 게이트가 꺼졌으면 [isPeerFocused] 가 언제나 거짓이라 아무것도 걷지 않는다.
     */
    fun settleFocusNotices() {
        if (!focusSendGate) return
        val settled = sendNotices.filter { (peerID, notice) -> notice == MessageNoticeText.targetFocused && isPeerFocused(peerID) }.keys
        if (settled.isNotEmpty()) sendNotices = sendNotices - settled
    }

    /** `app_user_directory`(읽기). 새 대화 시트가 설 때 · 이름을 모르는 대화가 설 때. */
    fun loadDirectory(force: Boolean = false) {
        if (!isSignedIn || directoryLoading) return
        val now = context.clock.now()
        // 〔판 10 · WP-11〕 다른 모드에서 받은 명부면 시간 문을 건넌다([directoryIsCurrentMode]).
        if (!force && directoryLoaded && directoryIsCurrentMode && now.timeIntervalSince(runtime.lastDirectoryLoadAt) < directoryRefreshThrottleSeconds) return
        runtime.lastDirectoryLoadAt = now
        val groupMode = isGroupMode
        val generation = context.generation
        directoryLoading = true
        val service = context.service
        scope.launch {
            try {
                val rows = context.withSessionRetry { session -> service.fetchPokeDirectory(session.accessToken) }
                if (generation != context.generation) return@launch
                directoryLoading = false
                // INV-MessagesStore-4c1e9529 이식: 저장 순서에는 안 읽음 축을 넣지 않는다(값을 명시 — 빈 집합). 진짜 정렬 자리는 filteredDirectory 하나.
                //   workKnown = true — 명부 행은 isWorking 을 서버에서 직접 받는다(모르는 창이 없다).
                runtime.directoryGroupMode = groupMode
                directory = rows.toPokeDirectoryEntries(RulesWireTextRules)
                    .sortedForPokeDisplay(unreadPeerIDs = emptySet(), workKnown = true, collation = collation)
                directoryLoaded = true
                directoryFailed = false
                settleFocusNotices()
            } catch (error: Throwable) {
                if (generation != context.generation) return@launch
                directoryLoading = false
                if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return@launch
                if (error == SupabaseWorkServiceError.DatabaseSchemaMissing) {
                    runtime.directoryGroupMode = groupMode
                    directoryLoaded = true
                } else {
                    directoryFailed = true
                }
            }
        }
    }

    // ---------------------------------------------------------------- 메시지 활동 새로고침

    /**
     * 요약 1회(+ 메시지 화면이 떠 있거나 `includeHistory` 면 이력 1회 — 나란히). 돌고 있으면 뒤따르는 한 번으로 합친다(③).
     * 이력을 건너뛰면 "낡음"을 적어 다음에 화면이 설 때 스로틀과 무관하게 받는다(④).
     */
    fun requestActivityRefresh(includeHistory: Boolean = false): Job? {
        if (!isSignedIn) return null
        if (includeHistory || isMessagesScreenVisible) runtime.activityWantsHistory = true else runtime.historyStale = true
        runtime.activityTask?.let { running ->
            runtime.activityAgain = true
            return running
        }
        val generation = context.generation
        val owner = runtime
        val job = scope.launch(start = CoroutineStart.LAZY) {
            do {
                // 루프 안에서 먼저 내린다 — 이번 조회가 도는 동안 온 계기를 지우지 않게.
                owner.activityAgain = false
                val wantsHistory = owner.activityWantsHistory
                owner.activityWantsHistory = false
                if (wantsHistory) {
                    coroutineScope {
                        launch { performLoadSummary() }
                        launch { performLoadHistory() }
                        launch { performLoadArchivedThreads() }
                    }
                } else {
                    performLoadSummary()
                }
                if (generation != context.generation) return@launch
            } while (owner.activityAgain)
            owner.activityTask = null
        }
        owner.activityTask = job
        job.start()
        return job
    }

    /** 이력 1회. 모든 이력 조회가 이 문을 지난다 — **띄운 순서 번호**가 반영 여부를 정한다(③). */
    suspend fun performLoadHistory() {
        if (!isSignedIn) return
        val generation = context.generation
        val owner = runtime
        val serial = owner.nextSerial()
        owner.lastHistoryLaunchSerial = serial
        owner.historyInFlight += 1
        if (!historyLoading) historyLoading = true
        try {
            val conversation = context.withSessionRetry { session -> fetchConversationLoad(session.accessToken) }
            val loaded = conversation.history
            if (generation != context.generation) return
            // 더 나중에 띄운 조회가 이미 반영됐다 — 이 응답은 그보다 낡은 서버 상태다.
            if (serial <= owner.lastAppliedHistorySerial) return
            owner.lastAppliedHistorySerial = serial
            owner.historyStaleSerial?.let { staleSince -> if (serial > staleSince) owner.historyStaleSerial = null }
            val previousIDs = history.map { it.id }.toSet()
            // 즉시 삽입(맥 v0.3.31 M4 — 데스크톱만 넣는다)한 도착분 중 **이 조회보다 나중에 넣은 것**은 남긴다. 장부가 비면(폰) 빈 목록 · 빈 표라
            // 예전 정렬과 글자 그대로 같다. 남긴 것은 서버가 모르는 말이라 같은 초 안에서 그 뒤에 **도착 순서**로 선다(m4-fix).
            val kept = owner.survivingLocalArrivals(serial, history, loaded.entries)
            val sorted = (loaded.entries + kept).sortedForMessageHistory(
                if (loaded.hasReadReceipts) loaded.serverOrder else null,
                owner.localArrivalSerials,
            )
            // 24시간 머리가 미끄러졌으면 지난 쪽을 받은 상대의 빠진 옛 줄을 지난 쪽 끝으로 옮긴다(대화 가운데가 비지 않게 — 판 9).
            carryOlderMessagesAcrossHeadSlide(threads.flatMap { it.messages }.map { it.wire }, sorted.map { it.wire })
            if (history != sorted) {
                history = sorted
                // 열린 대화에 사진 칸을 모르는 말이 생겼으면 합쳐서 한 번 묻는다(사진 ②).
                noteHeadChangedForPhotos()
            }
            if (loaded.hasReadReceipts) {
                val snapshot = MessageHistoryReadSnapshot(serial, loaded.serverOrder)
                if (historySnapshot != snapshot) historySnapshot = snapshot
                if (!readReceiptsAvailable) readReceiptsAvailable = true
            } else {
                if (historySnapshot != null) historySnapshot = null
                if (readReceiptsAvailable) readReceiptsAvailable = false
            }
            applyPokeLog(conversation, serial)
            val reconciled = MessagesPendingRules.reconcile(pendingOutgoing, previousIDs, sorted, serial)
            if (reconciled != pendingOutgoing) {
                // 답을 못 받았지만 실은 들어간 말이 이력에 섰다 — 그 번호를 잊는다. 안 잊으면 일부러 또 친 같은 말을 서버가 앞 글로 여겨 삼킨다.
                val left = reconciled.mapTo(HashSet()) { it.id }
                val landed = pendingOutgoing.map { it.id }.filterNot { it in left }.toSet()
                runtime.unconfirmedSends.removeAll { it.key in landed }
                pendingOutgoing = reconciled
            }
            if (!historyLoaded) historyLoaded = true
            if (historyFailed) historyFailed = false
            historyFetchedAt = context.clock.now()
            // 새 이력 — 떠 있는 대화에 서버 기준 안 읽은 말이 있으면 올린다(새로 도착한 말 포함).
            evaluateReadMarking()
            // 📢 로 시작하는데 확성기인지 아직 모르는 받은 줄 — refresh 한 번 뒤 판정(계약 C3 경합).
            verifyMegaphoneRows()
            // 〔판 13 · 반응 · 계약 §3-2〕 열린 대화의 받아 둔 최근 100개 반응도 같이 다시 읽는다(24시간 다시 읽기 · 새 말 · 다시 이음).
            if (openConversationPeerID != null) reactions.historyDidLoad()
        } catch (error: Throwable) {
            if (generation != context.generation) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
            if (error == SupabaseWorkServiceError.DatabaseSchemaMissing) {
                // 세 이력 함수가 다 없는 서버 — 실패가 아니라 "받을 것이 없다". 빈 이력으로 조용히 접는다.
                if (!historyLoaded) historyLoaded = true
                if (readReceiptsAvailable) readReceiptsAvailable = false
                applyPokeLog(MessageConversationLoad(MessageHistoryLoad(emptyList(), hasReadReceipts = false), pokes = null), serial)
                owner.historyStaleSerial = null
            } else if (!historyFailed) {
                historyFailed = true
            }
        } finally {
            if (generation == context.generation) {
                owner.historyInFlight -= 1
                if (owner.historyInFlight == 0 && historyLoading) historyLoading = false
            }
        }
    }

    /**
     * 〔다음 판 12-05〕 대화 목록 30일 한 번(`message_threads`). 이력과 나란히 돌되 [archivedRefreshThrottleSeconds] 안에는 다시 묻지 않는다(당겨서 새로고침은
     * 스로틀 없음). 함수가 없는 서버(404/PGRST202)면 줄을 비우고 로그아웃까지 묻지 않는다. 그 밖의 실패는 지난 줄을 그대로 둔다(줄이 깜빡이지 않게 —
     * 다음 새로고침이 다시 묻는다). 실패를 화면에 따로 알리지 않는다(24시간 머리의 실패 안내가 이미 있다).
     */
    suspend fun performLoadArchivedThreads() {
        if (!isSignedIn || archivedThreadsAvailable == false) return
        val owner = runtime
        val now = context.clock.now()
        val force = owner.archivedForce
        if (owner.archivedInFlight) return
        if (!force && archivedThreadsAvailable == true && now.timeIntervalSince(owner.lastArchivedLoadAt) < archivedRefreshThrottleSeconds) return
        owner.archivedForce = false
        owner.archivedInFlight = true
        owner.lastArchivedLoadAt = now
        val generation = context.generation
        try {
            val rows = context.withSessionRetry { session -> context.service.fetchMessageThreads(session.accessToken) }
            if (generation != context.generation) return
            if (archivedThreads != rows) archivedThreads = rows
            if (archivedThreadsAvailable != true) archivedThreadsAvailable = true
        } catch (error: Throwable) {
            if (generation != context.generation) return
            if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return
            if (error is SupabaseWorkServiceError && isMissingFunction(error)) {
                archivedThreadsAvailable = false
                if (archivedThreads.isNotEmpty()) archivedThreads = emptyList()
            } else {
                owner.lastArchivedLoadAt = MessagesThreadListRules.distantPast
            }
        } finally {
            owner.archivedInFlight = false
        }
    }

    /**
     * 새 이력(메시지 + 찌르기 기록)을 반영한다. `pokes == null`(옛 서버로 접음)이면 찌르기 쪽을 **전부 비운다** — 서버가 모르는 동안 옛 기록이
     * 남아 있으면 정렬이 사라진 근거로 사람을 올리고, 대화 줄에 유령 찌르기가 남는다.
     */
    private fun applyPokeLog(conversation: MessageConversationLoad, serial: Int) {
        val pokes = conversation.pokes
        if (pokes == null) {
            if (pokeLog.isNotEmpty()) pokeLog = emptyList()
            if (pokeLogAvailable) pokeLogAvailable = false
            if (pokeChronology.isNotEmpty()) pokeChronology = emptyMap()
            if (pokeSnapshot != null) pokeSnapshot = null
            runtime.pokeLocalArrivalSerials.clear()
            return
        }
        // 즉시 넣은 찌르기(데스크톱 take_pokes 소비분) 중 이 조회보다 나중에 넣은 것은 남긴다(Swift applyMessagePokeLog 와 같은 규칙).
        // 장부가 비면(폰) 빈 목록 · 빈 표라 예전 정렬과 같다.
        val kept = runtime.survivingLocalPokeArrivals(serial, pokeLog, pokes)
        val sorted = MessagePokeLogRules.sorted(pokes + kept, conversation.chronology, runtime.pokeLocalArrivalSerials)
        if (pokeLog != sorted) pokeLog = sorted
        if (pokeChronology != conversation.chronology) pokeChronology = conversation.chronology
        // 찌르기 경계 비교는 **같은 표**(메시지·찌르기 공통 순위)로 한다 — 메시지 서버 순서에는 찌르기 id 가 없다.
        val snapshot = MessageHistoryReadSnapshot(serial, conversation.chronology)
        if (pokeSnapshot != snapshot) pokeSnapshot = snapshot
        if (!pokeLogAvailable) pokeLogAvailable = true
    }

    /**
     * `message_history_with_pokes` → 없는 서버(404/PGRST202)면 **지금까지의 사슬 그대로**(`message_history_with_reads` → `message_history`).
     * 폴백은 캐시하지 않는다(서버가 배포되는 순간 다음 조회부터 새 길로 간다).
     */
    private suspend fun fetchConversationLoad(accessToken: String): MessageConversationLoad {
        val service = context.service
        return try {
            MessageConversationLoad.of(
                service.fetchMessageHistoryWithPokes(accessToken, MessageNoticeText.historyHours.toLong(), MessageNoticeText.historyLimit.toLong()),
            )
        } catch (error: SupabaseWorkServiceError) {
            if (!isMissingFunction(error)) throw error
            fetchHistoryPreferringReads(accessToken)
        }
    }

    /** `message_history_with_reads` → 없는 서버(404/PGRST202)면 옛 `message_history`(읽음 모름). */
    private suspend fun fetchHistoryPreferringReads(accessToken: String): MessageConversationLoad {
        val service = context.service
        val hours = MessageNoticeText.historyHours.toLong()
        val limit = MessageNoticeText.historyLimit.toLong()
        return try {
            MessageConversationLoad.legacy(service.fetchMessageHistoryWithReads(accessToken, hours, limit), hasReadReceipts = true)
        } catch (error: SupabaseWorkServiceError) {
            if (!isMissingFunction(error)) throw error
            MessageConversationLoad.legacy(service.fetchMessageHistory(accessToken, hours, limit), hasReadReceipts = false)
        }
    }

    /** 요약 1회. */
    suspend fun performLoadSummary() {
        if (!isSignedIn) return
        val generation = context.generation
        val owner = runtime
        val serial = owner.nextSerial()
        owner.lastSummaryLaunchSerial = serial
        val banner = megaphoneBanner
        // 배너 필터의 첫 판정(로그인 직후 unknown)이 돌고 있으면 기다린다 — 요약 함수(v1/v2)는 필터와 짝이어야 한다(필터가 켜졌는데 옛 요약을
        // 쓰면 숨긴 확성기 줄을 세어 배지가 안 꺼진다). 판정이 끝난 뒤의 요약은 기다리지 않는다.
        if (banner != null && banner.capability == MegaphoneBannerStore.Capability.unknown) {
            owner.megaphoneProbe?.join()
            if (generation != context.generation) return
        }
        try {
            val response = if (banner != null) {
                // 필터가 켜져 있으면 v2(확성기 줄을 안 센다), 아니면 옛 함수. v2 가 없으면 배너 스토어가 필터를 끄고 옛 함수로 다시 부른다.
                owner.lastSummaryFunction = banner.unreadSummaryFunction
                banner.fetchUnreadSummary()
            } else {
                context.withSessionRetry { session -> context.service.fetchMessageUnreadSummary(session.accessToken) }
            }
            if (generation != context.generation) return
            val value = response.summary ?: return
            // 늦게 온 옛 요약이 새 요약을 덮지 않게(이력과 같은 번호 규칙).
            if (serial <= (summary?.serial ?: 0)) return
            val snapshot = MessagesSummarySnapshot(serial, value)
            if (summary != snapshot) summary = snapshot
        } catch (error: Throwable) {
            // 함수 없음·장애 — 요약 없이 이력(또는 옛 도장) 기준으로 산다. 문구를 세우지 않는다(배지 재료일 뿐이다).
        }
    }

    // ---------------------------------------------------------------- 확성기 배너(계약 docs/plan/megaphone-banner-contract.md — 폰)

    /**
     * 이 줄을 메시지함에서 붙드는가 — 확성기로 판정됐거나(`hides`), 받은 줄인데 판정 보류(`needsVerification`).
     * 보낸 줄은 보류하지 않는다(서버 이력은 보낸 사람 자신의 확성기 줄을 이미 숨긴다 — 내가 📢 로 시작해 보낸 1:1 은 그냥 내 말이다).
     */
    private fun holdsMegaphoneRow(entry: MessageEntry, banner: MegaphoneBannerStore): Boolean {
        if (banner.hides(entry.id)) return true
        return !entry.isMine && banner.needsVerification(entry.id, entry.wire.body)
    }

    /**
     * 배너 스토어가 `megaphone_inbox` 를 한 번 읽는다(앞으로 올 때마다). 돌고 있으면 또 띄우지 않는다 — 배너 스토어의 refresh 는
     * 진행 중에 들어온 호출을 **한 번 더** 돌리므로 겹쳐 부르면 inbox 가 두 번 나간다.
     */
    private fun startMegaphoneProbe() {
        val banner = megaphoneBanner ?: return
        val owner = runtime
        if (owner.megaphoneProbeRunning) return
        owner.megaphoneProbeRunning = true
        val generation = context.generation
        owner.megaphoneProbe = scope.launch {
            banner.refresh()
            if (generation != context.generation || owner !== runtime) return@launch
            owner.megaphoneProbeRunning = false
            megaphoneFilterDidSettle()
        }
    }

    /**
     * 판정 보류 줄(받은 줄 · `📢` 접두 · id 모름)을 refresh 한 번 뒤 판정한다(계약 C3 — 울림·이력이 배너 신호보다 먼저 올 수 있다).
     * 첫 판정(probe)이 돌고 있으면 그것을 먼저 기다리고, 그래도 모르는 줄만 `refresh(verifying)` 에 넘긴다. 그 뒤에도 모르면
     * (위조 DM · 연결 실패) 배너 스토어가 "확인함"으로 적어 메시지로 보인다 — 접두만 보고 숨기지 않는다.
     */
    private fun verifyMegaphoneRows() {
        val banner = megaphoneFilter ?: return
        val owner = runtime
        val pending = history.filter { !it.isMine && banner.needsVerification(it.id, it.wire.body) }.map { it.id }.toSet()
        if (pending.isEmpty() || owner.megaphoneVerifying.containsAll(pending)) return
        owner.megaphoneVerifying.addAll(pending)
        val generation = context.generation
        scope.launch {
            owner.megaphoneProbe?.join()
            if (generation != context.generation) return@launch
            val still = history.filter { it.id in pending && banner.needsVerification(it.id, it.wire.body) }.map { it.id }.toSet()
            if (still.isNotEmpty()) banner.refresh(verifying = still)
            if (generation != context.generation) return@launch
            owner.megaphoneVerifying.removeAll(pending)
            megaphoneFilterDidSettle()
        }
    }

    /**
     * 배너 판정이 바뀌었을 수 있다 — 요약 함수 짝을 맞추고(옛 함수로 받은 요약 뒤에 필터가 켜졌으면 다시 받는다),
     * 보류에서 풀린 줄이 떠 있는 대화에 있으면 읽음을 올린다.
     * 첫 판정·판정 보류 뒤 말고도, 배너 스토어의 `onCapabilityChange`(필터가 켜지거나 꺼질 때 — 실시간·푸시 refresh 포함)에서
     * 조립이 부른다(원본 MessagesStore.swift @ f3360b47).
     */
    fun megaphoneFilterDidSettle() {
        if (!isSignedIn) return
        val used = runtime.lastSummaryFunction
        val banner = megaphoneBanner
        if (used != null && banner != null && used != banner.unreadSummaryFunction) requestActivityRefresh()
        evaluateReadMarking()
    }

    // ---------------------------------------------------------------- 읽음

    /**
     * **읽음을 올리는 유일한 자리**(②). 앱 active · 그 대화 화면이 떠 있음 · 서버 기준 안 본 것(메시지 **또는** 찌르기)이 있음 — 셋이 다 맞을 때만.
     * 두 갈래는 한 왕복(`mark_conversation_read`)으로 같이 올린다.
     */
    fun evaluateReadMarking() {
        if (!isSignedIn || !isAppActive) return
        val peer = openConversationPeerID ?: return
        val through = historySnapshot?.let { snapshot ->
            MessageUnreadRules.markTarget(peer, visibleHistory, snapshot, optimisticReads[peer])
        }
        // INV-MessagesStore-47fda127 이식: 찌르기 경계는 화면에 보인 마지막 받은 찌르기 id 다 — 지금 시각으로 올리지 않는다.
        val pokeThrough = pokeSnapshot?.let { snapshot ->
            MessagePokeLogRules.markTarget(peer, visiblePokeLog, snapshot, optimisticPokeReads[peer])
        }
        if (through == null && pokeThrough == null) return
        markRead(peer, through, pokeThrough)
    }

    /**
     * [모두 읽음](판 8 — 폰 1.0.18 `markAllConversationsRead` · 맥 0.3.81 과 같은 뜻 · 서버 변경 없음 · 대표 결정 11-10 "버튼 한번으로 전체 읽음 처리").
     * 안 읽은 대화(메시지 ∪ 찌르기 — [sortUnreadPeerIDs])마다 **대화를 열 때와 같은 경계**(화면에 받아 둔 마지막 받은 메시지 · 찌르기)로 읽음을 올린다
     * ([markRead] — 상대별로 겹치지 않으니 두 번 눌러도 한 차례). 받아 두지 않은 더 오래된 대화는 열 때 꺼진다(맥 · 폰과 같은 한계).
     */
    fun markAllConversationsRead() {
        if (!isSignedIn) return
        for (peer in sortUnreadPeerIDs.sorted()) {
            val through = historySnapshot?.let { snapshot ->
                MessageUnreadRules.markTarget(peer, visibleHistory, snapshot, optimisticReads[peer])
            }
            val pokeThrough = pokeSnapshot?.let { snapshot ->
                MessagePokeLogRules.markTarget(peer, visiblePokeLog, snapshot, optimisticPokeReads[peer])
            }
            if (through == null && pokeThrough == null) continue
            markRead(peer, through, pokeThrough)
        }
    }

    /** 읽음 처리 1회. 상대별로 겹치지 않는다. 응답 전에 낙관 읽음으로 점·배지를 곧바로 끈다 — 실패해도 되돌리지 않는다(정산만). */
    private fun markRead(peer: String, through: String?, pokeThrough: String?) {
        if (peer in runtime.markInFlight) {
            runtime.markAgain += peer
            return
        }
        runtime.markInFlight += peer
        if (through != null) {
            val record = MessageOptimisticRead(through, runtime.nextSerial())
            if (optimisticReads[peer] != record) optimisticReads = optimisticReads + (peer to record)
        }
        if (pokeThrough != null) {
            val record = MessageOptimisticRead(pokeThrough, runtime.nextSerial())
            if (optimisticPokeReads[peer] != record) optimisticPokeReads = optimisticPokeReads + (peer to record)
        }
        val generation = context.generation
        val service = context.service
        scope.launch {
            var succeeded = false
            try {
                // 찌르기만 올릴 때는 p_through_message 를 **싣지 않는다**(null 인 갈래는 움직이지 않는다 — 와이어가 키를 뺀다).
                val response = context.withSessionRetry { session ->
                    service.markConversationRead(session.accessToken, peer, through, pokeThrough)
                }
                succeeded = response.isOK
            } catch (error: Throwable) {
                if (error is SupabaseWorkServiceError && isMissingFunction(error)) {
                    // 옛 서버 — 메시지 갈래만 옛 함수로 접는다. 경계가 없으면 아무것도 올리지 않는다
                    // (옛 mark_messages_read 는 p_through 가 null 이면 그 사람의 최신까지 올린다).
                    if (through != null && generation == context.generation) {
                        try {
                            val response = context.withSessionRetry { session -> service.markMessagesRead(session.accessToken, peer, through) }
                            succeeded = response.isOK
                        } catch (_: Throwable) {
                            // "이번엔 못 올렸다".
                        }
                    }
                }
                // 취소·네트워크 — "이번엔 못 올렸다". 낙관 표시는 되돌리지 않는다.
            }
            if (generation != context.generation) return@launch
            runtime.markInFlight -= peer
            settleOptimisticRead(peer, through, pokeThrough, succeeded)
            if (succeeded) schedulePostMarkRefresh()
            if (runtime.markAgain.remove(peer)) evaluateReadMarking()
        }
    }

    private fun settleOptimisticRead(peer: String, through: String?, pokeThrough: String?, succeeded: Boolean) {
        if (through != null) {
            val record = optimisticReads[peer]
            if (record != null && record.throughID == through && record.settledSerial == null) {
                optimisticReads = optimisticReads + (peer to record.copy(settledSerial = runtime.nextSerial(), failed = !succeeded))
            }
        }
        if (pokeThrough != null) {
            val record = optimisticPokeReads[peer]
            if (record != null && record.throughID == pokeThrough && record.settledSerial == null) {
                optimisticPokeReads = optimisticPokeReads + (peer to record.copy(settledSerial = runtime.nextSerial(), failed = !succeeded))
            }
        }
    }

    /** 읽음 성공 뒤 요약을 한 번 — 창 안에 다른 새로고침(메아리 신호 등)이 이미 떴으면 그것이 맡는다. */
    private fun schedulePostMarkRefresh() {
        val owner = runtime
        owner.postMarkPendingSerial = owner.serial
        if (owner.postMarkWindowTask != null) return
        val generation = context.generation
        val seconds = postMarkRefreshSeconds
        val wait = sleep
        owner.postMarkWindowTask = scope.launch {
            wait(seconds)
            if (generation != context.generation) return@launch
            owner.postMarkWindowTask = null
            if (owner.lastSummaryLaunchSerial > owner.postMarkPendingSerial) return@launch
            requestActivityRefresh()
        }
    }

    // ---------------------------------------------------------------- take_pokes 소비분(데스크톱 — Windows 공용 패치 3)

    /**
     * take_pokes 가 **소비한** 행 중 찌르기(일반 · 울트라)를 기록에 곧바로 넣는다(데스크톱 drain 이 부른다). 반환값은 넣은 개수.
     * 원본: Sources/check/WorkTimerStoreMessagePokes.swift `insertConsumedPokesIntoLog(rows:)`(106-150).
     *
     *  · 서버가 찌르기 기록을 모르면([pokeSnapshot] 이 null) 넣지 않는다 — 넣으면 다음 이력에서 사라지는 줄이 된다.
     *  · 종류는 이력 디코더와 같은 규칙([MessagePokeLogKind.of])으로 가른다 — 'message' · 모르는 값은 건너뛴다. kind 가 없는 행은 옛 서버의
     *    일반 찌르기다. ([PokeKind.of] 는 말풍선을 위해 모르는 값을 일반으로 접는다 — 그 규칙을 쓰면 미래 종류가 점을 단 채 맨 위에 머문다.)
     *  · 빈 id · 빈 보낸이 · 이미 있는 id · 차단으로 걷어낸 사람([hiddenBlockedPeerIDs]) · 보관 창(24시간) 밖은 넣지 않는다.
     *  · 받은 것이므로 안 읽음이다. 넣은 줄마다 도착 번호를 하나씩(행 순서 = 서버 created_at 순서) 적는다 — 그보다 먼저 띄운 이력 응답이
     *    지우지 않게(`survivingLocalPokeArrivals`), 그리고 같은 초 동률의 도착 순서표로. 넣은 뒤 곧바로 읽음 판정을 돈다.
     */
    fun insertConsumedPokes(rows: List<TakenPokeRow>): Int {
        if (pokeSnapshot == null || rows.isEmpty()) return 0
        val horizon = context.clock.now().addingTimeInterval(-MessageNoticeText.historyHours.toDouble() * 3600.0)
        val known = pokeLog.mapTo(HashSet()) { it.id }
        val additions = ArrayList<MessagePokeLogEntry>()
        for (row in rows) {
            val kind = MessagePokeLogKind.of(row.kind ?: "normal") ?: continue
            if (row.id.isEmpty() || row.fromUser.isEmpty() || row.id in known || row.fromUser in hiddenBlockedPeerIDs) continue
            val createdAt = SwiftDate(row.createdEpoch.toDouble())
            if (createdAt < horizon) continue
            known += row.id
            additions += MessagePokeLogEntry(
                id = row.id,
                peerUserID = row.fromUser,
                peerName = row.fromDisplayName.ifEmpty { "사용자" },
                peerAvatarURL = SwiftURL.parse(row.fromAvatarUrl),
                createdAt = createdAt,
                isMine = false,
                kind = kind,
                isUnread = true,
            )
        }
        if (additions.isEmpty()) return 0
        val owner = runtime
        for (entry in additions) owner.pokeLocalArrivalSerials[entry.id] = owner.nextSerial()
        val merged = MessagePokeLogRules.sorted(pokeLog + additions, pokeChronology, owner.pokeLocalArrivalSerials)
        if (pokeLog != merged) pokeLog = merged
        evaluateReadMarking()
        return additions.size
    }

    /**
     * take_pokes 가 **소비한** 행에서 메시지를 받아들인다(데스크톱 drain 이 부르는 유일한 문 — 맥 v0.3.31 M4 즉시 삽입).
     * 원본: Sources/check/WorkTimerStoreMessages.swift `receiveConsumedMessages(rows:now:)`(1022).
     *
     *  1. 보이는 대화의 상대가 보낸 행을 **곧바로** 그 대화에 넣는다([insertConsumedMessagesIntoVisibleConversation]) — 신선도와 무관.
     *  2. (맥의 말풍선 큐 — 신선한 것 중 [MessageUnreadRules.isAlreadyRead] 가 아닌 것만 — 는 데스크톱 찌르기 갈래 P13 의 몫이다. [now] 는 그
     *     갈래와 같은 자리를 지키려고 받는다. 1 을 **먼저** 불러야 보고 있는 대화에서 읽음이 오른 말을 그 필터가 거른다.)
     *  3. 소비한 메시지 행이 **하나라도** 있으면 도착 새로고침 1회([requestActivityRefresh] — 요약 + 화면이 보이면 이력).
     */
    @Suppress("UNUSED_PARAMETER")
    fun receiveConsumedMessages(rows: List<TakenPokeRow>, now: SwiftDate) {
        val consumed = consumedMessageEntries(rows, receiptsKnown = readReceiptsAvailable)
        insertConsumedMessagesIntoVisibleConversation(consumed)
        if (consumed.isEmpty()) return
        requestActivityRefresh()
    }

    /**
     * 보이는 대화의 상대가 보낸 것만 **지금** 이력에 넣는다. 반환값은 넣은 개수(Swift `insertConsumedMessagesIntoVisibleConversation`).
     *  · 다른 사람의 말 · 닫힌 대화는 넣지 않는다(도착 새로고침의 요약이 점으로 알린다).
     *  · 이미 있는 id 는 건드리지 않는다(서버 행이 이긴다). 정렬은 이력 응답과 같은 규칙, 넣은 줄마다 도착 번호 하나씩(m4-fix).
     *  · "보이는 대화"는 맥 `mayBeOnScreen`(긍정 신호 하나면 참)의 짝 — 로그인 + 대화 화면 표식([openConversationPeerID]). 읽음은
     *    [evaluateReadMarking] 이 따로 active 를 본다(맥 `isSeen`).
     */
    fun insertConsumedMessagesIntoVisibleConversation(entries: List<MessageEntry>): Int {
        if (entries.isEmpty() || !isSignedIn) return 0
        val peer = openConversationPeerID ?: return 0
        val known = history.mapTo(HashSet()) { it.id }
        val additions = ArrayList<MessageEntry>()
        for (entry in entries) {
            if (entry.peerUserID != peer || entry.id in known) continue
            known += entry.id
            additions += entry
        }
        if (additions.isEmpty()) return 0
        val owner = runtime
        for (entry in additions) owner.localArrivalSerials[entry.id] = owner.nextSerial()
        val merged = (history + additions).sortedForMessageHistory(historySnapshot?.serverOrder, owner.localArrivalSerials)
        if (history != merged) {
            history = merged
            noteHeadChangedForPhotos()
        }
        evaluateReadMarking()
        return additions.size
    }

    /**
     * 찌르기를 보냈다(데스크톱 `sendPoke` · `sendUltraPoke` 의 성공 갈래). 그 사람과의 대화가 **떠 있을 때만** 이력을 한 번 받는다 —
     * 보낸 행의 id 는 응답에 없어서 바로 넣을 수 없다. 원본: WorkTimerStoreMessagePokes.swift `refreshConversationAfterPokeSent(to:)`(151-155).
     */
    fun refreshConversationAfterPokeSent(peerID: String): Job? {
        if (!isSignedIn || peerID.isEmpty() || openConversationPeerID != peerID) return null
        return scope.launch { performLoadHistory() }
    }

    // ---------------------------------------------------------------- 〔판 16 다음 · A06〕 내 글 10분 안 지우기

    /** [지우기] 문 — 로그인 · 서버 `chat_unsend`(그룹 모드) · 이번 세션에 닫히지 않음. 정지 중이어도 자기 글은 지울 수 있다(계약 §2). */
    val unsendOn: Boolean get() = isSignedIn && context.serverGate.state.chatUnsendOn && !unsendDoorClosed

    /** [지우기]를 세울까 — 내 글 · 아직 안 지운 글 · 보낸 지 10분 안(시계 — 경계는 서버) · 답을 기다리는 중 아님. */
    fun canUnsend(entry: MessageEntry): Boolean {
        if (!unsendOn || !entry.isMine || entry.id in unsendingIDs) return false
        if (ChatUnsendRules.isPlaceholder(entry.wire.body, entry.wire.photo != null)) return false
        return ChatUnsendRules.isWithinWindow(
            (entry.createdAt * 1000).toLong(), (context.clock.now().timeIntervalSince1970 * 1000).toLong(),
        )
    }

    /**
     * 확인 창의 [지우기]. ok → 그 말풍선을 곧바로 '지운 글이에요'로(지난 쪽에 받아 둔 같은 글도) 바꾸고 목록 미리보기를 위해 한 번 다시 읽는다 ·
     * too_late 는 입력줄 위 한 줄 · 없는 글이면 대화를 다시 읽는다 · 함수가 없거나 꺼졌으면 [지우기]를 닫는다.
     */
    fun unsend(peerID: String, messageID: String): Job? {
        if (!unsendOn || messageID in unsendingIDs) return null
        unsendingIDs = unsendingIDs + messageID
        val generation = context.generation
        val service = context.service
        return scope.launch {
            val response = try {
                context.withSessionRetry { s -> service.unsendMessage(s.accessToken, messageID) }
            } catch (e: Throwable) {
                if (generation != context.generation) return@launch
                unsendingIDs = unsendingIDs - messageID
                if (AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled) noteSendNotice(peerID, ChatUnsendText.failed)
                return@launch
            }
            if (generation != context.generation) return@launch
            unsendingIDs = unsendingIDs - messageID
            when (ChatUnsendRules.outcome(response?.status, serverMissing = response == null)) {
                ChatUnsendRules.Outcome.replaced -> {
                    val body = response?.body?.takeIf { it.isNotEmpty() } ?: ChatUnsendText.placeholder
                    history = history.map { if (it.id == messageID) MessageEntry(it.wire.copy(body = body, photo = null)) else it }
                    olderPages = olderPages.mapValues { (_, rows) -> rows.map { if (it.id == messageID) it.copy(body = body, photo = null) else it } }
                    forgetUnsentPhotos()
                    reactions.forget(messageID)
                    requestActivityRefresh(includeHistory = true)
                }
                ChatUnsendRules.Outcome.tooLate -> noteSendNotice(peerID, ChatUnsendText.tooLate)
                ChatUnsendRules.Outcome.reload -> requestActivityRefresh(includeHistory = true)
                ChatUnsendRules.Outcome.closeDoor -> unsendDoorClosed = true
                ChatUnsendRules.Outcome.failed -> noteSendNotice(peerID, ChatUnsendText.failed)
            }
        }
    }

    /** 〔A06〕 실시간 'message_update'(상대가 · 내 다른 기기가 글을 지웠다) — 열린 대화와 목록을 다시 읽는다(페이로드는 믿지 않는다). */
    fun realtimeMessageUpdate() {
        if (!isSignedIn || !isAppActive) return
        requestActivityRefresh(includeHistory = openConversationPeerID != null)
    }

    // ---------------------------------------------------------------- 실시간 핸들러(폰 실시간 러너가 부른다)

    fun realtimeMessageActivity() {
        if (!isSignedIn || !isAppActive) return
        requestActivityRefresh()
    }

    fun realtimeMessageRead() {
        if (!isSignedIn || !isAppActive) return
        requestActivityRefresh()
    }

    // ---------------------------------------------------------------- 데스크톱 읽음 신호 창(Windows 공용 패치 8)

    /**
     * 읽음 신호(`message_read`)가 합치기 창에 얹혔다 — 데스크톱 실시간 러너가 **신호마다** 부른다(창 타이머는 러너가 든다).
     * 원본: Sources/check/WorkTimerStoreMessages.swift `requestMessageActivityRefreshCoalesced()`(724-746)의 장부 몫.
     * 화면이 안 보이면 이력을 **지금** 낡음으로 적고(`markHistoryStale`), 이 순간을 창의 계기 번호로 둔다(더 나중 신호가 덮는다).
     * 폰의 [realtimeMessageRead] 는 그대로다 — 이것은 `isAppActive` 가드가 없다(트레이 상주라 앱이 안 떠 있어도 점은 갱신한다).
     */
    fun readSignalArrived() {
        if (!isSignedIn) return
        val owner = runtime
        if (!isMessagesScreenVisible) owner.markHistoryStale()
        owner.readSignalWindowSerial = owner.serial
    }

    /**
     * 합치기 창이 닫혔다 — Swift `closeMessageActivityWindow(pendingSerial:)`(748-761). 창에 모인 계기를 **그보다 나중에 띄운** 조회가
     * 이미 맡았으면 다시 묻지 않는다(창이 열린 사이 플라이아웃을 열어 요약·이력을 받았으면 그게 답이다). 안 맡았으면 [requestActivityRefresh] 한 번.
     * [readSignalArrived] 없이 불리면 지금 순간을 계기로 본다(창 앞 조회는 계기를 맡지 못한다 — 곧 새로고침 한 번).
     */
    fun readSignalWindowClosed(): Job? {
        if (!isSignedIn) return null
        val owner = runtime
        val pendingSerial = owner.readSignalWindowSerial ?: owner.serial
        owner.readSignalWindowSerial = null
        val screenVisible = isMessagesScreenVisible
        val historyTaken = owner.lastHistoryLaunchSerial > pendingSerial
        val summaryTaken = owner.lastSummaryLaunchSerial > pendingSerial
        // 볼 사람이 없는 이력은 낡음으로 적는다(창이 열린 사이 화면이 닫혔을 수 있다 — 다시 설 때 받는다).
        if (!screenVisible && !historyTaken) owner.markHistoryStale()
        // 안 보이는 화면의 이력은 위 낡음 표시가 맡는다. 보이는 화면은 창 뒤에 띄운 이력이 있어야 맡은 것이다.
        val historyCovered = historyTaken || !screenVisible
        if (summaryTaken && historyCovered) return null
        return requestActivityRefresh()
    }

    // ---------------------------------------------------------------- 내부

    /** 메시지 화면(목록 또는 대화)이 지금 보이는가. */
    private val isMessagesScreenVisible: Boolean get() = isAppActive && (isListVisible || openConversationPeerID != null)

    private fun syncRouterVisibility() {
        val link = router ?: return
        val visible = if (isAppActive) openConversationPeerID else null
        if (link.visibleConversationPeerID != visible) link.visibleConversationPeerID = visible
    }

    // ---------------------------------------------------------------- 시험 창구

    val pendingActivityTask: Job? get() = runtime.activityTask
    val pendingPostMarkTask: Job? get() = runtime.postMarkWindowTask
    val isMarkingRead: Boolean get() = runtime.markInFlight.isNotEmpty()
    val isHistoryStale: Boolean get() = runtime.historyStale
    val isFetchingMyFocusMode: Boolean get() = runtime.myFocusFetchInFlight
    /** 즉시 삽입 장부(메시지 · 찌르기)에 남은 줄 수 — 서버가 답하면 0 으로 돌아온다(Swift `localArrivalSerials.isEmpty`). */
    val pendingLocalArrivalCount: Int get() = runtime.localArrivalSerials.size
    val pendingLocalPokeArrivalCount: Int get() = runtime.pokeLocalArrivalSerials.size

    companion object {
        /** 〔WP-19〕 `set_focus_mode` 가 실린 서버 묶음(G06 — 계약 §10-2). */
        const val FOCUS_FUNCTION_BUNDLE: Long = 6

        /**
         * 소비한 메시지 행 → 대화 한 줄(순수, Swift `consumedMessageEntries`). 옮김 규칙은 이력 행과 같다(본문 정규화 · 보이는 글자 없음 버림 ·
         * 빈 id · 보낸이 없음 버림 · 이름 폴백). 받은 말이므로 `isUnread` 는 서버가 읽음을 알면 true, 모르면 null(옛 서버 — 도장 규칙).
         */
        fun consumedMessageEntries(rows: List<TakenPokeRow>, receiptsKnown: Boolean): List<MessageEntry> = rows.mapNotNull { row ->
            if (PokeKind.of(row.kind) != PokeKind.message || row.id.isEmpty() || row.fromUser.isEmpty()) return@mapNotNull null
            val body = MessageBody.sanitized(row.body ?: "")
            if (!MessageBody.hasVisibleContent(body)) return@mapNotNull null
            MessageEntry(
                MessageHistoryEntry(
                    id = row.id,
                    peerUserID = row.fromUser,
                    peerName = row.fromDisplayName.ifEmpty { "사용자" },
                    peerAvatarURL = SwiftURL.parse(row.fromAvatarUrl),
                    body = body,
                    createdAt = SwiftDate(row.createdEpoch.toDouble()),
                    isMine = false,
                    readByPeer = null,
                    isUnread = if (receiptsKnown) true else null,
                ),
            )
        }

        /** "이 서버에는 그 함수가 없다"(맥 `isMissingMessageReadFunction` 과 같은 판정). 401/403·5xx·네트워크는 넣지 않는다. */
        fun isMissingFunction(error: SupabaseWorkServiceError): Boolean = when (error) {
            SupabaseWorkServiceError.DatabaseSchemaMissing -> true
            is SupabaseWorkServiceError.InvalidResponse -> error.statusCode == 404
            else -> false
        }
    }
}

/** 비관찰 장부. 로그아웃이 통째로 새것으로 바꾼다(옛 작업이 새 장부를 만지지 않게 — 세대 가드와 함께). */
private class MessagesRuntime {
    var serial: Int = 0
        private set
    var lastAppliedHistorySerial = 0
    var lastHistoryLaunchSerial = 0
    var lastSummaryLaunchSerial = 0
    var historyInFlight = 0
    var activityTask: Job? = null
    var activityAgain = false
    var activityWantsHistory = false

    /** 이력을 건너뛴 계기의 순간(그보다 나중에 띄운 이력이 반영되면 내린다). null = 낡지 않음. */
    var historyStaleSerial: Int? = null

    /** 데스크톱 읽음 신호 창의 계기 번호(공용 패치 8 — Swift `activityWindowSerial`). null = 창에 얹힌 신호 없음. */
    var readSignalWindowSerial: Int? = null

    /** 활성 새로고침 스로틀(공용 패치 9): 마지막으로 띄운 순간 · 스로틀을 이미 우회한 낡음 표시(같은 표시로는 한 번만 — Swift R3). */
    var lastActiveRefreshAt: SwiftDate? = null
    var activeBypassStaleSerial: Int? = null
    var lastListRefreshAt: SwiftDate = MessagesThreadListRules.distantPast
    var lastDirectoryLoadAt: SwiftDate = MessagesThreadListRules.distantPast

    /** 〔다음 판 12-05〕 대화 목록 30일: 마지막으로 띄운 순간 · 날아가는 중 · 다음 한 번은 스로틀 없이(당겨서 새로고침). */
    var lastArchivedLoadAt: SwiftDate = MessagesThreadListRules.distantPast
    var archivedInFlight = false
    var archivedForce = false

    /** 〔판 10 · WP-11〕 받아 둔 메시지 명부를 받을 때의 모드(true = group · null = 아직 안 받음). [MessagesStore.directoryIsCurrentMode] 의 재료. */
    var directoryGroupMode: Boolean? = null
    val markInFlight: MutableSet<String> = LinkedHashSet()
    val markAgain: MutableSet<String> = LinkedHashSet()
    var postMarkWindowTask: Job? = null
    var postMarkPendingSerial = 0
    val shownConversations: MutableList<Pair<String, String>> = ArrayList()

    /** 이 실행에서 서버가 전송 키를 안다는 증거를 봤는가(마지막 ok 의 `message_id`). */
    var serverKnowsSendKey = false

    /** 서버의 확정 답을 못 받은 전송들. */
    val unconfirmedSends: MutableList<MessagesUnconfirmedSend> = ArrayList()

    /** 〔판 20〕 대화마다 아직 안 나간 글의 줄(자리 말풍선 id · 앞에서부터) · 입력칸에서 보낸 글(거절되면 칸으로 되돌린다 — 이모티콘은 여기 없다). */
    val sendLanes: MutableMap<String, ArrayDeque<String>> = HashMap()
    val composerSends: MutableSet<String> = HashSet()

    var historyStale: Boolean
        get() = historyStaleSerial != null
        set(value) {
            historyStaleSerial = if (value) serial else null
        }

    fun nextSerial(): Int {
        serial += 1
        return serial
    }

    /** Swift `markHistoryStale()` — 지금까지의 번호로 적는다(이보다 나중에 띄운 이력만 지운다). */
    fun markHistoryStale() {
        historyStaleSerial = serial
    }

    /**
     * 보이는 대화에 **즉시 삽입한** 도착분(맥 v0.3.31 M4): 메시지 id → 넣은 순간의 일련번호(한 줄에 하나 — take_pokes 행 순서대로 커진다).
     * 그보다 먼저 띄운 이력 응답은 그 말을 모를 수 있으므로 남기고, 나중에 띄운 응답이 오면 서버가 이긴다. 같은 초 도착 순서표이기도 하다.
     */
    val localArrivalSerials: MutableMap<String, Int> = LinkedHashMap()

    /** 기록에 **즉시 넣은** 찌르기(v0.3.65 — take_pokes 소비분). 위 표와 같은 규칙이다. */
    val pokeLocalArrivalSerials: MutableMap<String, Int> = LinkedHashMap()

    /**
     * 일련번호 [historySerial] 로 띄운 이력 응답([server])을 반영할 때 **남겨야 할 즉시 삽입분**을 고르고 장부를 정리한다(Swift
     * `survivingLocalArrivals`): 응답에 같은 id 가 있거나 응답이 삽입보다 나중에 띄운 것이면 장부에서 빼고, 먼저 띄운 것이면 지금 줄을 남긴다.
     */
    fun survivingLocalArrivals(historySerial: Int, current: List<MessageEntry>, server: List<MessageEntry>): List<MessageEntry> =
        surviving(localArrivalSerials, historySerial, current, server.mapTo(HashSet()) { it.id }) { it.id }

    /** [survivingLocalArrivals] 의 찌르기 짝(규칙은 글자 그대로 같다 — 타입만 다르다). */
    fun survivingLocalPokeArrivals(
        historySerial: Int,
        current: List<MessagePokeLogEntry>,
        server: List<MessagePokeLogEntry>,
    ): List<MessagePokeLogEntry> =
        surviving(pokeLocalArrivalSerials, historySerial, current, server.mapTo(HashSet()) { it.id }) { it.id }

    private inline fun <T> surviving(
        ledger: MutableMap<String, Int>,
        historySerial: Int,
        current: List<T>,
        serverIDs: Set<String>,
        id: (T) -> String,
    ): List<T> {
        if (ledger.isEmpty()) return emptyList()
        val keepIDs = HashSet<String>()
        val iterator = ledger.entries.iterator()
        while (iterator.hasNext()) {
            val (entryID, inserted) = iterator.next()
            if (entryID in serverIDs || historySerial > inserted) iterator.remove() else keepIDs += entryID
        }
        if (keepIDs.isEmpty()) return emptyList()
        val seen = HashSet<String>()
        return current.filter { keepIDs.contains(id(it)) && seen.add(id(it)) }
    }

    /** 확성기 배너 첫 판정(앞으로 올 때마다 한 번 — startMegaphoneProbe). 요약이 unknown 동안 이것을 기다린다. */
    var megaphoneProbe: Job? = null
    var megaphoneProbeRunning = false

    /** 판정 보류 줄 중 refresh 를 기다리는 id(같은 줄로 refresh 를 겹쳐 띄우지 않게). */
    val megaphoneVerifying: MutableSet<String> = LinkedHashSet()

    /** 마지막 요약을 받은 함수 이름(v1/v2) — 필터가 바뀌면 다시 받을지 가른다. */
    var lastSummaryFunction: String? = null

    /** 내 집중 조회가 날아가는 중인가(refreshMyFocusMode — 겹쳐 띄우지 않는다). */
    var myFocusFetchInFlight = false

    /** 마지막으로 반영한 내 집중 사실의 순번(조회를 띄운 순간 · 서버 거절을 들인 순간). 그보다 먼저 띄운 조회의 답은 낡았다. */
    var myFocusAppliedSerial = 0

    fun cancelAll() {
        megaphoneProbe?.cancel()
        megaphoneProbe = null
        activityTask?.cancel()
        activityTask = null
        postMarkWindowTask?.cancel()
        postMarkWindowTask = null
    }
}
