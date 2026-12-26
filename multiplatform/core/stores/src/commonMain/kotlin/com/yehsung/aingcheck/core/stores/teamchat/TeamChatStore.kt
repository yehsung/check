// 계약: server-contract.md §3-6(team_chat_send · team_chat_send_photo · team_chat_page · team_chat_mark_read · team_chat_unread) · §1-5 · §1-11 ·
//       §5-1(team_chat 신호) · §13-1 #9(실시간 예산 — 신호는 1초 합치기) · §13-6 A(legacy = not_enabled → 숨김 · 호출 0) · §13-6 I · §13-7(last ·
//       team_chat_send_photo 서명) · checkcore-group-layer.md §3-5 · §3-6 · §4-4 (g1) · 화면 자리 layout-B.md(B안)
// 〔판 10 · WP-12〕 그룹 대화방 스토어(앱에 하나). 세대 가드는 확성기 스토어(MegaphoneStore)와 같은 꼴 — 세션 세대 + 이 스토어의 reset 세대 + 방 순번.
package com.yehsung.aingcheck.core.stores.teamchat

import com.yehsung.aingcheck.core.rules.text.ChatReplyText
import com.yehsung.aingcheck.core.rules.text.ChatReplyRules
import com.yehsung.aingcheck.core.wire.models.ChatReplyTo
import com.yehsung.aingcheck.core.net.unsendGroupChat
import com.yehsung.aingcheck.core.rules.text.ChatUnsendRules
import com.yehsung.aingcheck.core.rules.text.ChatUnsendText
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.PrivateStorageError
import com.yehsung.aingcheck.core.net.blockUser
import com.yehsung.aingcheck.core.net.fetchGroupBoard
import com.yehsung.aingcheck.core.net.fetchGroupChatItems
import com.yehsung.aingcheck.core.net.fetchGroupChatPage
import com.yehsung.aingcheck.core.net.fetchGroupChatReactionPeople
import com.yehsung.aingcheck.core.net.reactGroupChat
import com.yehsung.aingcheck.core.net.hideGroupChat
import com.yehsung.aingcheck.core.rules.text.ChatReactionKind
import com.yehsung.aingcheck.core.rules.text.ChatReactionRules
import com.yehsung.aingcheck.core.rules.text.ChatReactionText
import com.yehsung.aingcheck.core.rules.text.TeamChatHideRules
import com.yehsung.aingcheck.core.rules.text.TeamChatHideText
import com.yehsung.aingcheck.core.stores.groups.GroupPermissions
import com.yehsung.aingcheck.core.wire.models.GroupRole
import com.yehsung.aingcheck.core.wire.models.ChatReaction
import com.yehsung.aingcheck.core.wire.models.GroupChatItemsResponse
import com.yehsung.aingcheck.core.net.fetchGroupChatPhotoData
import com.yehsung.aingcheck.core.net.fetchGroupChatUnread
import com.yehsung.aingcheck.core.net.markGroupChatRead
import com.yehsung.aingcheck.core.net.reportTarget
import com.yehsung.aingcheck.core.net.sendGroupChat
import com.yehsung.aingcheck.core.net.sendGroupChatPhoto
import com.yehsung.aingcheck.core.net.setMyGroupPrefs
import com.yehsung.aingcheck.core.net.uploadGroupChatPhoto
import com.yehsung.aingcheck.core.rules.text.BlockReportAction
import com.yehsung.aingcheck.core.rules.text.BlockReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportRules
import com.yehsung.aingcheck.core.rules.text.GroupReportText
import com.yehsung.aingcheck.core.rules.text.MessageBody
import com.yehsung.aingcheck.core.rules.text.MessageBodyValidation
import com.yehsung.aingcheck.core.rules.text.AingSticker
import com.yehsung.aingcheck.core.stores.messages.MessagesListRules
import com.yehsung.aingcheck.core.wire.SwiftISO8601
import com.yehsung.aingcheck.core.rules.text.TeamChatText
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.stores.groups.GroupsStore
import com.yehsung.aingcheck.core.stores.me.EncodedPhoto
import com.yehsung.aingcheck.core.stores.me.PhotoEncoding
import com.yehsung.aingcheck.core.stores.messages.MessagesOlderRowState
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.core.stores.messages.serviceErrorFacts
import com.yehsung.aingcheck.core.wire.SupabaseWorkServiceError
import com.yehsung.aingcheck.core.wire.messages.TeamChatPhotoWire
import com.yehsung.aingcheck.core.wire.models.ContentReportReason
import com.yehsung.aingcheck.core.wire.models.GroupBoardMember
import com.yehsung.aingcheck.core.wire.models.GroupChatMessage
import com.yehsung.aingcheck.core.wire.models.GroupChatSendResponse
import com.yehsung.aingcheck.core.wire.models.GroupChatUnreadItem
import com.yehsung.aingcheck.core.wire.models.GroupPrefs
import com.yehsung.aingcheck.core.wire.models.GroupSummary
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.ReportTargetKind
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.coroutines.CoroutineContext
import kotlin.uuid.ExperimentalUuidApi
import kotlin.uuid.Uuid
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.Flow

/** 고른 사진(보내기 전). [id] 가 파일 이름이자 p_client_message_id 다. [uploaded] 면 다시 [보내기] 때 올리기를 건너뛴다. */
class TeamChatPhotoDraft(val id: String, val teamID: String, val encoded: EncodedPhoto, val uploaded: Boolean = false) {
    fun with(id: String = this.id, uploaded: Boolean = this.uploaded) = TeamChatPhotoDraft(id, teamID, encoded, uploaded)
    override fun equals(other: Any?): Boolean = other is TeamChatPhotoDraft && other.id == id && other.teamID == teamID && other.uploaded == uploaded
    override fun hashCode(): Int = id.hashCode() * 31 + teamID.hashCode()
}

/** 사진 한 장의 받기 상태. [refused] = 서명 거절(400 · 403 · 404) — 다시 받지 않고 '사진을 보여 줄 수 없어요' 자리(오류 띠 아님). */
enum class TeamChatPhotoState { loading, loaded, failed, refused }

/**
 * 그룹 대화방 스토어.
 *
 * - **문**: 입구 · 호출은 서버 문 `chatOpen`(group ∧ groups_ui ∧ team_chat — WBS §1-2)이 열렸을 때만. legacy · team_chat 꺼짐이면 **호출 0**(§13-6 A —
 *   그때는 모든 함수가 not_enabled). 문이 열렸는데 서버가 not_enabled · 함수 없음이면 [serverUnavailable] 로 입구를 숨긴다(다음 성공에서 풀림).
 * - **방**: 최신 글이 아래. 위로 올리면 `p_before = next`. message_id 로 중복을 지우고 정렬([TeamChatRules.merge]). 들어가면 · 새 글을 받으면 받은 가장 큰
 *   id 로 `team_chat_mark_read`(읽음 표시 없음 — 안 읽은 수 커서만).
 * - **보내기**: 낙관 삽입 없이 ok 뒤 첫 쪽을 다시 받는다. `client_message_id`(소문자 uuid)는 **결과를 모르는 실패**(오프라인 · 5xx · 해석 실패)면
 *   쥐고 같은 방 · 같은 본문의 다음 [보내기]에 다시 쓴다. 서버가 status 로 답하면(어떤 값이든) 버린다. 200자를 넘으면 자르지 않고 막는다(카운터 빨강).
 * - **실시간** `team_chat`: 1초 합치기 → `team_chat_unread` + 열린 방이면 첫 쪽 다시(본문의 team_id 는 믿지 않는다 — 다른 방이면 빈 결과, Q-17).
 * - **안 읽은 수**: `team_chat_unread`(+ `last` 미리보기)가 정본이되, 그 뒤 `team_mine` 을 다시 읽었으면 그 `chat_unread` 가 더 새 값이다. 알림 끈 방
 *   (`chat_muted` · `notify_muted`)은 탭 배지에서 뺀다(B안 보완). 다시 묻는 때: 목록이 섬 · 실시간 · 방을 나옴 · 앞으로 옴([appDidBecomeActive]) ·
 *   로그인 · 대화방 문이 열림([sessionDidSignIn] — 조립이 부른다). 겹치면 하나로 합친다.
 */
@OptIn(ExperimentalUuidApi::class)
class TeamChatStore(
    val context: SessionContext,
    private val groupsStore: GroupsStore,
    parentScope: CoroutineScope,
    /** client_message_id · 사진 파일 이름(시험이 바꾼다). 소문자 uuid. */
    var makeClientID: () -> String = { Uuid.random().toString().lowercase() },
) {
    val scope: CoroutineScope = CoroutineScope(parentScope.coroutineContext + SupervisorJob(parentScope.coroutineContext[Job]))

    /** 사진 줄이기(앱 조립이 넣는다 — 1:1 메시지와 같은 길: 긴 변 1600px · JPEG · HEIC 등도 JPEG 로). 없으면 [사진] 단추가 서지 않는다. */
    var photoEncoder: PhotoEncoding? = null

    /** 답을 못 받으면 같은 번호로 한 번 더 보내기까지(초 — 1:1 `sendRetryDelaySeconds` 와 같은 값). */
    var sendRetryDelaySeconds: Double = 1.5

    /** 줄이기가 도는 자리(시험은 시험 디스패처). */
    var photoComputeContext: CoroutineContext = Dispatchers.Default

    /** 실시간 신호 합치기 창(초 — 계약 §13-1 #9 예산). */
    var coalesceSeconds: Double = 1.0

    /**
     * 〔검토〕 차단이 서버에서 끝났다(소문자 user id). 앱 조립이 1:1 메시지 스토어의 차단 숨김 · 차단 목록에 잇는다 — 차단은 앱 전체 일이라 대화방에서
     * 막은 사람의 1:1 대화 · 게임 상대 줄도 같은 순간에 걷혀야 한다(1:1 시트에서 막은 것과 같은 결과).
     */
    var onBlocked: ((String) -> Unit)? = null

    /**
     * 〔판 13 · 멘션 — 계약 §5 '내가 차단한 사람은 앱이 뺀다'〕 내가 차단한 사람(소문자 id). 차단은 1:1 메시지 스토어가 쥐므로 앱 조립이 잇는다
     * (차단 목록 + 방금 차단해 걷어 낸 사람). 이 방에서 막 차단한 사람([hiddenSenders])은 스토어가 함께 뺀다.
     */
    var blockedPeerIDs: () -> Set<String> = { emptySet() }

    /** 〔판 13 · 멘션〕 차단 목록을 아직 안 받았으면 받게 한다(고르기 목록이 설 때 — 앱 조립이 1:1 메시지 스토어의 `loadBlocks()` 에 잇는다). */
    var loadBlockedPeers: () -> Unit = {}

    // ---------------------------------------------------------------- 상태(화면이 읽는다)

    /** 문은 열렸는데 서버가 not_enabled · 함수 없음으로 답했다(입구 숨김). */
    var serverUnavailable: Boolean by mutableStateOf(false)
        private set

    /** 그룹별 `team_chat_unread` 마지막 성공값. */
    var unreadItems: Map<String, GroupChatUnreadItem> by mutableStateOf(emptyMap())
        private set

    /** 〔판 16 · 12-18 4번〕 방별 안 읽은 수를 서버에서 마지막으로 받은 시각(안드로이드 알림 지우기의 기준). */
    var unreadFetchedAt: com.yehsung.aingcheck.core.wire.SwiftDate? by mutableStateOf(null)
        private set

    /** 열린 방(null = 방 화면 없음). */
    var openTeamID: String? by mutableStateOf(null)
        private set

    /** 열린 방의 글(오름차순 — 마지막이 가장 최근). */
    var messages: List<GroupChatMessage> by mutableStateOf(emptyList())
        private set

    /** 다음 쪽 커서(`p_before`). null = 더 이전 글 없음. */
    var nextBefore: Long? by mutableStateOf(null)
        private set

    /** 첫 쪽을 한 번이라도 받았다(빈 방 안내를 그 뒤에만). */
    var roomLoaded: Boolean by mutableStateOf(false)
        private set
    var isLoading: Boolean by mutableStateOf(false)
        private set
    var loadFailed: Boolean by mutableStateOf(false)
        private set
    var isLoadingOlder: Boolean by mutableStateOf(false)
        private set
    var olderFailed: Boolean by mutableStateOf(false)
        private set

    /**
     * 〔다음 판 12-05 · 아이폰 1.0.23 0ab82e31 과 맞춤〕 방 맨 위 줄 — 1:1 과 같은 부품 · 같은 글(`MessagesOlderRow`). null = 아직 방을 못 읽음.
     * 쉬는 중(`button`)은 아무 글도 안 그리고 위로 올리면 저절로 부른다 · 받는 중 '이전 대화를 불러오는 중…' · 실패 '이전 대화를 못 불러왔어요 · 다시 시도'
     * (사람이 누를 때만 다시 — 저절로 되풀이하지 않는다) · 끝(30일 끝 · 들어온 때) '더 이전 대화가 없어요'.
     */
    val olderRowState: MessagesOlderRowState?
        get() = when {
            !roomLoaded -> null
            isLoadingOlder -> MessagesOlderRowState.loading
            olderFailed -> MessagesOlderRowState.failed
            nextBefore != null -> MessagesOlderRowState.button
            else -> MessagesOlderRowState.end
        }

    /** 방이 닫혔다(`not_member`) — 그 방 id. 화면은 이 값이 제 방이면 뒤로 간다. */
    var closedTeamID: String? by mutableStateOf(null)
        private set

    /** 방 위 · 입력칸 위 한 줄. */
    var notice: String? by mutableStateOf(null)
        private set
    var noticeIsError: Boolean by mutableStateOf(false)
        private set

    var drafts: Map<String, String> by mutableStateOf(emptyMap())
        private set

    /** 〔판 16 다음 · 답장〕 방마다 입력칸 위 띠의 원글(기기가 쥔 요약). ok 로 보내면 · ✕ · 답할 수 없는 원글이면 걷힌다. */
    var replyDrafts: Map<String, ChatReplyTo> by mutableStateOf(emptyMap())
        private set

    /** 〔판 13 · 멘션〕 방마다 고른 사람(초안과 함께 남는다 — 보낸 글이 칸에서 비워질 때 함께 비운다). */
    var pickedMentions: Map<String, List<TeamChatPickedMention>> by mutableStateOf(emptyMap())
        private set

    /** 〔판 13 · 멘션〕 방마다 고르기 목록 재료(`team_status_board.members` — 받은 차례 그대로). 처음 '@' 를 쳤을 때 받는다. */
    var mentionRoster: Map<String, List<GroupBoardMember>> by mutableStateOf(emptyMap())
        private set

    /** 〔판 20〕 아직 서버 줄이 아닌 내 글(모든 방 · 친 차례). 방을 나갔다 와도 남고 로그아웃이면 비운다. */
    var outgoing: List<TeamChatOutgoing> by mutableStateOf(emptyList())
        private set

    /** 지금 글을 보내고 있는 방들(한 방 안에서는 차례대로 하나씩) · 사진을 보내고 있는 방(그동안 그 방에 친 글은 줄에서 기다린다). */
    var sendingRooms: Set<String> by mutableStateOf(emptySet())
        private set
    var photoSendingRoom: String? by mutableStateOf(null)
        private set

    /** 보내기 왕복 중인가(글 · 사진). 글 보내기는 이것으로 막지 않는다 — 이모티콘 · 사진 문만 본다. */
    val isSending: Boolean get() = photoSendingRoom != null || sendingRooms.isNotEmpty()
    private var outgoingSerial = 0L
    private var sendSerial = 0

    /** 이 실행에서 내가 보내 확정된 글 id — 답을 못 받은 다른 같은 글이 이 줄과 짝지어 사라지지 않게. */
    private val confirmedIDs: MutableSet<Long> = HashSet()

    var photoDraft: TeamChatPhotoDraft? by mutableStateOf(null)
        private set
    var photoPreparing: Boolean by mutableStateOf(false)
        private set
    var photoStates: Map<String, TeamChatPhotoState> by mutableStateOf(emptyMap())
        private set

    var isMuting: Boolean by mutableStateOf(false)
        private set
    var isReporting: Boolean by mutableStateOf(false)
        private set

    /** `report_target` 이 없는 서버 — [신고] 를 숨긴다. */
    var reportUnavailable: Boolean by mutableStateOf(false)
        private set

    /** 방금 차단한 사람(서버 답 전 · 뒤 — 그 사람 글을 곧바로 감춘다. 다시 받은 쪽은 서버가 이미 뺀다). */
    var hiddenSenders: Set<String> by mutableStateOf(emptySet())
        private set
    var blockingUserID: String? by mutableStateOf(null)

    /** 〔판 13 · 반응〕 누른 뒤 답을 기다리는 글의 바로 칠한 반응(글 id → 반응). 답이 오면 걷는다. */
    var reactionOverlay: Map<Long, List<ChatReaction>> by mutableStateOf(emptyMap())
        private set

    /** 〔판 13 · 반응〕 답을 기다리는 글 id. */
    var reactingIDs: Set<Long> by mutableStateOf(emptySet())
        private set

    /** 〔판 13 · 반응〕 이번 실행에 반응 문이 닫혔다(`not_enabled` · 함수 없음 404 — 계약 머리 '되돌리기 대비'). */
    var reactionsDoorClosed: Boolean by mutableStateOf(false)
        private set

    /** 〔판 13 · A46〕 가리기 · 다시 보이기 답을 기다리는 글(그 글의 메뉴를 잠근다). */
    var hidingIDs: Set<Long> by mutableStateOf(emptySet())
        private set

    /** 〔판 13 · A46〕 이번 로그인에 가리기 문이 닫혔다(함수 없음 404 · `not_enabled`). */
    var hideDoorClosed: Boolean by mutableStateOf(false)
        private set

    /** 〔판 16 다음 · A06〕 [지우기] 답을 기다리는 글 · 서버가 함수를 모르거나 `not_enabled` 라 이번 세션에 닫은 문. */
    var unsendingIDs: Set<Long> by mutableStateOf(emptySet())
        private set
    var unsendDoorClosed: Boolean by mutableStateOf(false)
        private set

    /** 〔판 13 · 반응〕 누른 사람 시트(null = 닫힘). */
    var reactionPeople: TeamChatReactionPeopleState? by mutableStateOf(null)
        private set
    private var reactionPeopleJob: Job? = null
    private var updateJob: Job? = null
    private var itemsJob: Job? = null
    private var itemsRerun = false

    /** `team_chat_items` 가 없는 서버(404) — 이번 실행 동안 첫 쪽 다시 읽기로 대신한다. */
    private var itemsUnavailable = false
        private set

    // ---------------------------------------------------------------- 내부 장부

    private var resetGeneration = 0
    private var roomToken = 0

    /** 〔검토〕 줄이 첫 쪽으로 새로 섰다(빈 구간) — 그 앞에 나간 이전 쪽 읽기는 옛 커서라 버린다(안 버리면 새 첫 쪽과 옛 쪽 사이에 구멍이 남는다). */
    private var pageEpoch = 0

    /** 〔검토〕 값의 주인(소문자 user id). 로그아웃을 거치지 않은 계정 바꿔 타기에도 앞 계정의 미리보기 · 읽음 커서가 새지 않게 다르면 비운다. */
    private var stateOwner: String? by mutableStateOf(null)
    private var unreadBase: List<GroupSummary>? = null
    private var muteOverrides: Map<String, Boolean> by mutableStateOf(emptyMap())
    private var muteBase: List<GroupSummary>? = null
    private val lastMarked = HashMap<String, Long>()
    private var unreadJob: Job? = null
    private var unreadRerun = false
    private var latestJob: Job? = null
    private var latestRerun = false
    private var coalesceJob: Job? = null
    private val photoBytes = LinkedHashMap<String, ByteArray>(16, 0.75f, true)
    private var photoToken = 0

    /** 앱 · 망이 돌아온 순간 받고 있던 사진 — 끊겨서 실패하면 한 번만 더 받는다. */
    private val photoRetryOnce = HashSet<String>()

    private val mentionRosterJobs = HashMap<String, Job>()

    // ---------------------------------------------------------------- 파생값

    private val isSignedIn: Boolean get() = context.sessionStore.isSignedIn
    private val me: String? get() = context.sessionStore.userID

    /** 서버 문(호출해도 되는가). legacy · team_chat 꺼짐이면 false — 호출 0. */
    val gateOpen: Boolean get() = context.serverGate.chatOpen && isSignedIn

    /**
     * 〔판 13 · #d_CJxxRfAyalfw〕 그룹 말풍선에 굵게 · 제목을 그릴까(서버 스위치 `chat_group_format` — 뜻은 [ServerGateState.chatGroupFormatOn]).
     * 화면은 [formatOnFlow] 를 모아 값이 바뀌면 다음 그리기부터 따른다(계약 §2-5).
     */
    val formatOn: Boolean get() = context.serverGate.state.chatGroupFormatOn
    val formatOnFlow: Flow<Boolean> get() = context.serverGate.stateFlow.map { it.chatGroupFormatOn }.distinctUntilChanged()

    /** 입구(메시지 탭 맨 위 절 · 그룹 카드 [대화방])를 그릴까. 개인(그룹 0)은 절이 없다. */
    val entriesVisible: Boolean get() = gateOpen && !serverUnavailable && groupsStore.groups.isNotEmpty()

    /** 보내기 입구(정지면 끈다 — 서버도 suspended 로 거절). */
    val sendOpen: Boolean get() = gateOpen && !serverUnavailable && context.serverGate.sendEntriesOpen

    private fun group(teamID: String): GroupSummary? = groupsStore.groups.firstOrNull { it.teamId == teamID }

    fun groupName(teamID: String): String = group(teamID)?.name?.takeIf { it.isNotEmpty() } ?: TeamChatText.unnamedGroup

    /** 〔새 디자인 3단계〕 대화방 머리 부제 'n명 · 대화방' 의 사람 수(team_mine `member_count` — 모르면 null → 부제 없음). */
    fun groupMemberCount(teamID: String): Long? = group(teamID)?.memberCount

    /** 〔판 13 · 그룹 사진〕 대화방 머리 표지(team_mine `photo_path` — 없으면 null). */
    fun groupPhotoPath(teamID: String): String? = group(teamID)?.photoPath

    /** 이 방 알림 끔(`chat_muted`) — 방금 바꾼 값은 다음 `team_mine` 까지 덮어 둔다. */
    fun isRoomMuted(teamID: String): Boolean {
        if (muteBase === groupsStore.groups) muteOverrides[teamID]?.let { return it }
        return group(teamID)?.prefs?.chatMuted == true
    }

    /** 그룹 알림 끔(`notify_muted`) — 켜져 있으면 방 스위치는 효과가 없다. */
    fun isGroupMuted(teamID: String): Boolean = group(teamID)?.prefs?.notifyMuted == true

    /** 배지에서 빼고 회색으로 그리는 방. */
    fun isEffectivelyMuted(teamID: String): Boolean = isRoomMuted(teamID) || isGroupMuted(teamID)

    /** 지금 계정의 `team_chat_unread` 값(앞 계정 것이면 빈 지도 — [stateOwner]). 상태를 먼저 읽는다(화면이 그 값의 바뀜을 구독하게). */
    private val ownedUnread: Map<String, GroupChatUnreadItem>
        get() {
            val items = unreadItems
            val owner = stateOwner
            return if (owner != null && owner == currentUser()) items else emptyMap()
        }

    /** 안 읽은 수: `team_chat_unread` 를 받은 뒤 `team_mine` 을 다시 읽지 않았으면 그 값, 아니면 `team_mine.chat_unread`. 열린 방은 0. */
    fun unreadCount(teamID: String): Long {
        if (openTeamID == teamID && roomLoaded) return 0
        val fresh = if (unreadBase === groupsStore.groups) ownedUnread[teamID]?.unread else null
        return maxOf(0L, fresh ?: group(teamID)?.chatUnread ?: 0L)
    }

    /**
     * 〔판 13 · 멘션 · 계약 §3〕 안 읽은 글 가운데 나를 부른 글 수(`team_chat_unread.mentions_unread`). 안 읽은 수가 0 이면(방을 열어 읽음 · 열린 방) 0,
     * 그 밖엔 안 읽은 수를 넘지 않는다. 알림 끈 방도 센다(그 방도 불린 글은 알림이 갔다). 옛 서버 · 아직 못 받음은 0.
     */
    fun mentionsUnread(teamID: String): Long {
        val unread = unreadCount(teamID)
        if (unread <= 0L) return 0L
        return (ownedUnread[teamID]?.mentionsUnread ?: 0L).coerceIn(0L, unread)
    }

    /** 메시지 탭 맨 위 줄(team_mine 순서). */
    val rooms: List<TeamChatRoomRow>
        get() {
            if (!entriesVisible) return emptyList()
            val unread = ownedUnread
            val now = context.clock.now()
            return groupsStore.groups.map { g ->
                val last = unread[g.teamId]?.last
                TeamChatRoomRow(
                    teamID = g.teamId,
                    name = g.name?.takeIf { it.isNotEmpty() } ?: TeamChatText.unnamedGroup,
                    unread = unreadCount(g.teamId),
                    muted = isEffectivelyMuted(g.teamId),
                    preview = TeamChatText.preview(last?.fromDisplayName, last?.preview, mine = last?.mine == true),
                    timeText = last?.createdAt?.let(SwiftISO8601::parse)?.let { MessagesListRules.timeText(it, now) },
                    memberCount = g.memberCount,
                    photoPath = g.photoPath,
                    mentionsUnread = mentionsUnread(g.teamId),
                )
            }
        }

    /** 메시지 탭 배지 몫(알림 끈 방 제외). 문이 닫혔으면 0. */
    val badgeCount: Int get() = TeamChatRules.badge(rooms)

    /** 열린 방의 그릴 줄(방금 차단한 사람 글은 감춘다 · 감춘 뒤 카톡 꼴 묶음 — 얼굴 · 별명은 묶음 첫 말 · 시각은 같은 분 묶음 끝). */
    fun rows(teamID: String): List<TeamChatRowModel> {
        val rows = messages
        val hidden = hiddenSenders
        if (openTeamID != teamID || stateOwner != currentUser()) return emptyList()
        val overlay = reactionOverlay
        val mine = if (roomLoaded) outgoing.filter { it.teamID == teamID } else emptyList()
        return TeamChatRules.arrange(
            rows.filter { m -> m.from?.userId?.let { it.lowercase() !in hidden } ?: true }
                .map { m -> TeamChatRules.row(overlay[m.messageId]?.let { r -> m.copy(reactions = r) } ?: m, me) } + mine.map { TeamChatRules.row(it, me) },
        )
    }

    fun draft(teamID: String): String = drafts[teamID] ?: ""

    fun setDraft(text: String, teamID: String) {
        if (draft(teamID) == text) return
        drafts = drafts + (teamID to text)
        if (notice != null && noticeIsError) setNotice(null)
    }

    fun canSend(teamID: String): Boolean =
        sendOpen && openTeamID == teamID && MessageBody.validate(draft(teamID)) is MessageBodyValidation.ok

    val showsPhotoButton: Boolean get() = photoEncoder != null && sendOpen

    fun canPickPhoto(teamID: String): Boolean = showsPhotoButton && !isSending && !photoPreparing && openTeamID == teamID

    fun photoDraft(teamID: String): TeamChatPhotoDraft? = photoDraft?.takeIf { it.teamID == teamID }

    fun photoState(path: String): TeamChatPhotoState? = photoStates[path]

    fun photoImage(path: String): ByteArray? = if (photoStates[path] == TeamChatPhotoState.loaded) photoBytes[path] else null

    // ---------------------------------------------------------------- 안 읽은 수

    /** 메시지 탭 목록이 섰다 — 안 읽은 수(+ 미리보기)를 한 번 묻는다. */
    fun listDidAppear() {
        refreshUnread(rerunIfRunning = false)
    }

    /**
     * 〔검토〕 앱이 앞으로 왔다(뒤에 있는 동안 실시간이 끊겨 신호를 놓쳤다) — 안 읽은 수를 다시 묻고, 방이 열려 있으면 첫 쪽을 이어 읽는다.
     * 도는 읽기가 있으면 그것으로 갈음한다(겹친 부름은 하나). 문이 닫혔으면 아무것도 부르지 않는다.
     */
    fun appDidBecomeActive() {
        if (!gateOpen) return
        refreshUnread(rerunIfRunning = false)
        openTeamID?.let { loadLatest(it) }
        retryInterruptedPhotos()
    }

    /**
     * 앱이 앞으로 왔거나 망이 돌아왔다 — 끊겨서 못 받은 사진을 잊어, 화면에 보이는 말풍선만 스스로 한 번 더 받게 한다(1:1 `forgetInterrupted` 와 같다).
     * 서명 거절([TeamChatPhotoState.refused])은 그대로 둔다.
     */
    fun retryInterruptedPhotos() {
        photoRetryOnce.clear()
        photoRetryOnce += photoStates.filterValues { it == TeamChatPhotoState.loading }.keys
        val kept = photoStates.filterValues { it != TeamChatPhotoState.failed }
        if (kept.size != photoStates.size) photoStates = kept
    }

    /**
     * 〔검토〕 로그인했다 · 대화방 문이 열렸다(로그인 뒤 app_bootstrap · 켜는 날 app_config) — 안 읽은 수(+ `last`)를 한 번 묻는다. 문이 아직 닫혀
     * 있으면 부르지 않는다(문이 열리는 순간 조립이 다시 부른다). 같은 순간 여러 번 불려도 한 번만 나간다([refreshUnread] 합치기).
     */
    fun sessionDidSignIn() {
        refreshUnread(rerunIfRunning = false)
    }

    /**
     * `team_chat_unread` 한 번. 문이 닫혔으면 부르지 않는다. 도는 읽기가 있으면 새로 내지 않고 그것을 돌려준다 — [rerunIfRunning] 이면(그 읽기가
     * 나간 **뒤** 새 글 신호 · 차단처럼 값이 바뀌었을 때) 끝난 뒤 한 번 더, 아니면(목록이 섬 · 방을 나옴 · 앞으로 옴 · 로그인) 도는 읽기로 충분하다.
     */
    fun refreshUnread(rerunIfRunning: Boolean = true): Job? {
        if (!gateOpen) return null
        adoptOwner()
        unreadJob?.takeIf { it.isActive }?.let {
            if (rerunIfRunning) unreadRerun = true
            return it
        }
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        val job = scope.launch {
            do {
                unreadRerun = false
                val base = groupsStore.groups
                try {
                    val response = context.withSessionRetry { s -> service.fetchGroupChatUnread(s.accessToken) }
                    if (!isCurrent(generation, reset)) return@launch
                    when {
                        response == null || response.status == RPCStatus.notEnabled -> serverUnavailable = true
                        RPCStatus.isOK(response.status) -> {
                            serverUnavailable = false
                            unreadItems = (response.items ?: emptyList()).associateBy { it.teamId }
                            unreadBase = base
                            unreadFetchedAt = context.clock.now()
                        }
                        else -> Unit
                    }
                } catch (e: Throwable) {
                    if (!isCurrent(generation, reset)) return@launch
                    // 일시 실패 — 받아 둔 값을 그대로 둔다(배지가 깜박이지 않게).
                }
            } while (unreadRerun && isCurrent(generation, reset))
        }
        unreadJob = job
        return job
    }

    /** 실시간 `team_chat`(본문은 버린다). 1초 합치기 → 안 읽은 수 + 열린 방 이어 읽기. */
    fun handleSignal() {
        if (!gateOpen) return
        if (coalesceJob?.isActive == true) return
        val generation = context.generation
        val reset = resetGeneration
        coalesceJob = scope.launch {
            delay((maxOf(0.0, coalesceSeconds) * 1000.0).toLong())
            if (!isCurrent(generation, reset)) return@launch
            coalesceJob = null
            refreshUnread()
            openTeamID?.let { loadLatest(it) }
        }
    }

    // ---------------------------------------------------------------- 방 열기 · 닫기 · 읽기

    /** 방 화면이 섰다. 다른 방이면 줄을 비우고 첫 쪽을 받는다. */
    fun open(teamID: String) {
        adoptOwner()
        if (openTeamID != teamID) {
            roomToken += 1
            pageEpoch += 1
            openTeamID = teamID
            messages = emptyList()
            nextBefore = null
            roomLoaded = false
            loadFailed = false
            olderFailed = false
            isLoadingOlder = false
            latestJob?.cancel()
            latestJob = null
            latestRerun = false
        }
        if (closedTeamID == teamID) closedTeamID = null
        setNotice(null)
        loadLatest(teamID)
        prepareHideRoster(teamID)
    }

    /**
     * 방 화면이 내려갔다. 글 초안 · 고른 사진은 남는다(다시 들어오면 그대로).
     * 〔검토〕 나오면서 안 읽은 수를 한 번 다시 묻는다 — 방에서 읽은 뒤(mark_read)에도 그 사이 다시 읽은 `team_mine.chat_unread`(읽기 전 값)가
     * 더 새 값으로 남아, 지금 탭 카드 · 그룹 화면에서 연 방을 닫고 나오면 메시지 탭 배지가 다음 목록 열기까지 옛 수에 머물렀다.
     */
    /** 〔판 16 · 12-18 10번 · #d_6wWXsjnVTrpA〕 처음 불러오기 실패 뒤 [다시 시도] — 같은 방의 최근 한 쪽을 다시 받는다(1:1 대화의 단추와 같은 일). */
    fun retryRoom() {
        val teamID = openTeamID ?: return
        if (roomLoaded) return
        loadFailed = false
        loadLatest(teamID)
    }

    fun close(teamID: String) {
        if (openTeamID != teamID) return
        roomToken += 1
        pageEpoch += 1
        openTeamID = null
        // 〔판 13 · 멘션〕 명단은 방문마다 새로(별명 · 그룹원이 바뀌었을 수 있다) — 고른 사람은 초안과 함께 남는다.
        mentionRosterJobs.remove(teamID)?.cancel()
        if (mentionRoster.containsKey(teamID)) mentionRoster = mentionRoster - teamID
        // 〔판 13 · 반응〕 시트는 방과 함께 닫는다 · 다시 읽기는 멈춘다(답을 기다리는 누름은 답이 오면 스스로 걷힌다).
        closeReactionPeople()
        itemsJob?.cancel()
        itemsJob = null
        itemsRerun = false
        messages = emptyList()
        nextBefore = null
        roomLoaded = false
        isLoading = false
        isLoadingOlder = false
        latestJob?.cancel()
        latestJob = null
        latestRerun = false
        if (!isSending) setNotice(null)
        refreshUnread(rerunIfRunning = false)
    }

    /** 첫 쪽(최신부터 50줄)을 받아 지금 줄에 잇는다. 겹치면 끝난 뒤 한 번 더. */
    fun loadLatest(teamID: String): Job? {
        if (!gateOpen || openTeamID != teamID) return null
        latestJob?.takeIf { it.isActive }?.let {
            latestRerun = true
            return it
        }
        val generation = context.generation
        val reset = resetGeneration
        val token = roomToken
        val service = context.service
        isLoading = true
        val job = scope.launch {
            try {
                do {
                    latestRerun = false
                    sendSerial += 1
                    val started = sendSerial
                    val page = try {
                        context.withSessionRetry { s -> service.fetchGroupChatPage(s.accessToken, teamID) }
                    } catch (e: Throwable) {
                        if (!isCurrentRoom(generation, reset, token)) return@launch
                        if (AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled && !roomLoaded) loadFailed = true
                        return@launch
                    }
                    if (!isCurrentRoom(generation, reset, token)) return@launch
                    when {
                        page == null || page.status == RPCStatus.notEnabled -> {
                            markUnavailable()
                            return@launch
                        }
                        page.status == RPCStatus.notMember -> {
                            roomDidCloseNotMember(teamID)
                            return@launch
                        }
                        RPCStatus.isOK(page.status) -> {
                            val items = page.items ?: emptyList()
                            val hasOlder = page.nextBefore != null
                            val left = TeamChatRules.outgoingLeft(outgoing, teamID, messages.mapTo(HashSet(confirmedIDs)) { it.messageId }, items, me, started)
                            if (!roomLoaded || TeamChatRules.isGap(messages, items, hasOlder)) {
                                // 새로 선다 — 옛 커서로 나간 이전 쪽 읽기는 버린다(도착하면 새 첫 쪽 앞에 붙어 그 사이가 영영 빈다).
                                pageEpoch += 1
                                isLoadingOlder = false
                                olderFailed = false
                                messages = TeamChatRules.merge(emptyList(), items)
                                nextBefore = page.nextBefore
                            } else {
                                messages = TeamChatRules.merge(messages, items)
                            }
                            if (left != outgoing) outgoing = left
                            roomLoaded = true
                            loadFailed = false
                            serverUnavailable = false
                            markRead(teamID)
                        }
                        else -> if (!roomLoaded) loadFailed = true
                    }
                } while (latestRerun && isCurrentRoom(generation, reset, token))
            } finally {
                if (isCurrentRoom(generation, reset, token)) isLoading = false
            }
        }
        latestJob = job
        return job
    }

    /** 위로 올렸다 — 이전 쪽(`p_before = next`). */
    fun loadOlder(teamID: String): Job? {
        if (!gateOpen || openTeamID != teamID || isLoadingOlder || !roomLoaded) return null
        val before = nextBefore ?: return null
        val generation = context.generation
        val reset = resetGeneration
        val token = roomToken
        val epoch = pageEpoch
        val service = context.service
        isLoadingOlder = true
        olderFailed = false
        return scope.launch {
            try {
                val page = context.withSessionRetry { s -> service.fetchGroupChatPage(s.accessToken, teamID, before = before) }
                if (!isCurrentRoom(generation, reset, token) || epoch != pageEpoch) return@launch
                isLoadingOlder = false
                when {
                    page == null || page.status == RPCStatus.notEnabled -> markUnavailable()
                    page.status == RPCStatus.notMember -> roomDidCloseNotMember(teamID)
                    RPCStatus.isOK(page.status) -> {
                        messages = TeamChatRules.merge(messages, page.items ?: emptyList())
                        nextBefore = page.nextBefore
                    }
                    else -> olderFailed = true
                }
            } catch (e: Throwable) {
                if (!isCurrentRoom(generation, reset, token) || epoch != pageEpoch) return@launch
                isLoadingOlder = false
                if (AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled) olderFailed = true
            }
        }
    }

    /** 받은 가장 큰 id 로 읽음 커서를 옮긴다(앞으로만). 실패하면 다음 읽기에서 다시. */
    private fun markRead(teamID: String) {
        val upTo = TeamChatRules.maxID(messages) ?: return
        if (upTo <= (lastMarked[teamID] ?: Long.MIN_VALUE)) return
        lastMarked[teamID] = upTo
        sendMarkRead(teamID, upTo)
    }

    /**
     * 〔다음 판 · 아이폰 HANDOFF-group-chat-placement-1201 [모두 읽음]〕 메시지 탭 [모두 읽음]의 대화방 몫 — 안 읽은 글이 있는 방마다 그 방 마지막 글
     * (`team_chat_unread.last.message_id`)까지 읽음 커서를 옮긴다(`team_chat_mark_read` · 앞으로만 · 방 하나에 한 번). 화면 수는 곧바로 0 이고, 서버가
     * 거절하거나 끊기면 커서를 되돌리고 안 읽은 수를 다시 묻는다(사라진 수가 돌아온다). 마지막 글을 모르는 방은 건너뛴다. 부른 방 수를 돌려준다.
     */
    fun markAllRoomsRead(): Int {
        if (!gateOpen) return 0
        var count = 0
        for (room in rooms) {
            if (room.unread <= 0) continue
            val upTo = ownedUnread[room.teamID]?.last?.messageId ?: continue
            if (upTo <= (lastMarked[room.teamID] ?: Long.MIN_VALUE)) continue
            lastMarked[room.teamID] = upTo
            unreadItems[room.teamID]?.let { item -> unreadItems = unreadItems + (room.teamID to item.copy(unread = 0)) }
            sendMarkRead(room.teamID, upTo, refreshOnFailure = true)
            count += 1
        }
        return count
    }

    /** `team_chat_mark_read` 한 번(커서는 부른 쪽이 [lastMarked] 에 이미 적었다). [refreshOnFailure] = 실패하면 안 읽은 수를 다시 묻는다([모두 읽음]). */
    private fun sendMarkRead(teamID: String, upTo: Long, refreshOnFailure: Boolean = false) {
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        scope.launch {
            try {
                val response = context.withSessionRetry { s -> service.markGroupChatRead(s.accessToken, teamID, upTo) }
                if (!isCurrent(generation, reset)) return@launch
                if (response != null && RPCStatus.isOK(response.status)) {
                    unreadItems[teamID]?.let { item -> unreadItems = unreadItems + (teamID to item.copy(unread = 0)) }
                } else {
                    if (lastMarked[teamID] == upTo) lastMarked.remove(teamID)
                    if (refreshOnFailure) refreshUnread()
                }
            } catch (e: Throwable) {
                if (!isCurrent(generation, reset)) return@launch
                if (lastMarked[teamID] == upTo) lastMarked.remove(teamID)
                if (refreshOnFailure) refreshUnread()
            }
        }
    }

    // ---------------------------------------------------------------- 보내기(글)

    /** [보내기]. 받았으면 true — 그 자리에서 칸이 비고 '보내는 중' 줄이 선다. 앞 글의 답을 기다리는 중이어도 받는다(한 방 안에서는 차례대로 하나씩). */
    fun send(teamID: String): Boolean {
        if (!sendOpen || openTeamID != teamID) return false
        val value = when (val v = MessageBody.validate(draft(teamID))) {
            is MessageBodyValidation.ok -> v.value
            MessageBodyValidation.empty -> return false
            is MessageBodyValidation.tooLong -> {
                setNotice(TeamChatText.tooLong, error = true)
                return false
            }
        }
        // 〔판 13 · 멘션〕 고른 사람 가운데 그 '@별명' 글자가 남은 사람만(계약 §1 — 손으로 친 '@이름'은 글자로만 간다).
        val picked = pickedMentionsIn(teamID)
        val mentions = TeamChatMentionRules.mentionsToSend(value, picked)
        val twin = failedTwin(teamID, value, replyDraft(teamID)?.messageID)
        // 〔판 20〕 누른 그 자리에서 칸을 비운다 — 바로 이어 친 글이 섞이거나 지워지지 않게. 거절되면 refuse 가 되돌린다.
        drafts = drafts + (teamID to "")
        pickedMentions = pickedMentions - teamID
        val reply = replyDraft(teamID)
        cancelReply(teamID)
        if (twin != null) {
            // 답을 못 받은 같은 글이 느낌표로 남아 있는데 똑같이 다시 쳤다 — 새 글이 아니라 그 줄을 다시 보낸다(두 통이 되지 않게).
            requeue(twin.copy(mentions = mentions, picked = picked))
        } else {
            enqueue(teamID, value, reply, mentions, picked)
        }
        return true
    }

    // ---------------------------------------------------------------- 〔판 20 · 대표 #d_slXtli4QPfdV〕 한 방 안에서는 차례대로 하나씩

    /** 이 폰에서 보내 서버가 확정한 글인가(화면의 바닥 따라가기 — 누른 순간 이미 내려갔다). */
    fun isConfirmedHere(messageID: Long): Boolean = messageID in confirmedIDs

    private fun nowSeconds(): Double = context.clock.now().timeIntervalSince1970

    private fun enqueue(teamID: String, body: String, reply: ChatReplyTo?, mentions: List<String> = emptyList(), picked: List<TeamChatPickedMention>? = null) {
        outgoingSerial -= 1
        outgoing = outgoing + TeamChatOutgoing(outgoingSerial, teamID, body, makeClientID(), nowSeconds(), reply = reply, mentions = mentions, picked = picked,
            afterID = TeamChatRules.maxID(messages) ?: 0)
        setNotice(null)
        pump(teamID)
    }

    /** 지금 보내는 글이니 맨 아래로 내린다(서버도 그 차례로 둔다) — 번호 · 답장 · 부른 사람은 그대로. */
    private fun requeue(item: TeamChatOutgoing) {
        outgoing = outgoing.filter { it.localID != item.localID } + item.copy(state = TeamChatOutgoing.State.Queued, sentAt = nowSeconds())
        setNotice(null)
        pump(item.teamID)
    }

    /** 느낌표 줄의 [다시 보내기]. 못 보내는 상태(정지 · 문 닫힘)면 보내지 않는다(까닭은 입력줄이 말한다). */
    fun resendFailed(localID: Long): Boolean {
        val item = outgoing.firstOrNull { it.localID == localID && it.state == TeamChatOutgoing.State.Failed } ?: return false
        if (!sendOpen) return false
        requeue(item)
        return true
    }

    /** 느낌표 줄을 길게 눌러 [지우기] — 이 폰에서만 걷는다(서버에 닿지 않은 글이다). 지운 글의 까닭도 내린다. */
    fun discardFailed(localID: Long) {
        if (outgoing.none { it.localID == localID && it.state == TeamChatOutgoing.State.Failed }) return
        outgoing = outgoing.filter { it.localID != localID }
        if (noticeIsError) setNotice(null)
    }

    /** 답을 못 받은 채 느낌표로 남은 같은 글 · 같은 답장(마지막 실패에서 10분 안). 서버가 거절한 줄은 아니다. */
    private fun failedTwin(teamID: String, body: String, replyTo: String?): TeamChatOutgoing? = outgoing.lastOrNull { item ->
        item.teamID == teamID && item.state == TeamChatOutgoing.State.Failed && item.body == body && item.reply?.messageID == replyTo &&
            item.unansweredAt?.let { nowSeconds() - it <= UNANSWERED_REUSE_SECONDS } == true
    }

    private fun update(localID: Long, change: (TeamChatOutgoing) -> TeamChatOutgoing) {
        outgoing = outgoing.map { if (it.localID == localID) change(it) else it }
    }

    /** 사진 보내기의 끝 — 그사이 그 방에 친 글이 이어서 나간다. */
    private fun photoSendingEnded() {
        val room = photoSendingRoom ?: return
        photoSendingRoom = null
        pump(room)
    }

    private fun nextQueued(teamID: String): TeamChatOutgoing? = outgoing.firstOrNull { it.teamID == teamID && it.state == TeamChatOutgoing.State.Queued }

    private fun pump(teamID: String) {
        if (teamID in sendingRooms || photoSendingRoom == teamID || nextQueued(teamID) == null) return
        sendingRooms = sendingRooms + teamID
        val generation = context.generation
        val reset = resetGeneration
        scope.launch {
            while (true) {
                val item = nextQueued(teamID) ?: break
                update(item.localID) { it.copy(state = TeamChatOutgoing.State.Sending) }
                deliver(item, generation, reset)
                // 로그아웃했으면 줄 · 표시는 이미 비었다 — 다음 계정의 것을 건드리지 않는다.
                if (!isCurrent(generation, reset)) return@launch
            }
            sendingRooms = sendingRooms - teamID
        }
    }

    private suspend fun deliver(item: TeamChatOutgoing, generation: Int, reset: Int) {
        val service = context.service
        suspend fun roundTrip(): Result<GroupChatSendResponse?> = try {
            Result.success(
                context.withSessionRetry { s ->
                    service.sendGroupChat(s.accessToken, item.teamID, item.body, item.clientMessageID, item.mentions, item.reply?.messageID?.toLongOrNull())
                },
            )
        } catch (e: Throwable) {
            Result.failure(e)
        }
        var result = roundTrip()
        if (!isCurrent(generation, reset)) return
        if (result.exceptionOrNull()?.let(::isAmbiguous) == true) {
            // 답을 못 받았다 — 잠깐 뒤 같은 번호로 한 번 더(서버가 한 번만 넣는다). 그사이 목록이 이 글을 들고 왔으면 그만둔다.
            delay((sendRetryDelaySeconds * 1000.0).toLong())
            if (!isCurrent(generation, reset) || outgoing.none { it.localID == item.localID }) return
            result = roundTrip()
            if (!isCurrent(generation, reset)) return
        }
        // 왕복하는 사이 목록이 이 글을 들고 왔다(답만 잃었다) — 되돌리거나 느낌표를 세우지 않는다.
        if (outgoing.none { it.localID == item.localID }) return
        if (result.isFailure) {
            // 답을 못 읽었다 — 줄이 느낌표 · [다시 보내기]로 남는다(문구를 겹쳐 세우지 않는다). 입력칸은 건드리지 않는다.
            update(item.localID) { it.copy(state = TeamChatOutgoing.State.Failed, unansweredAt = nowSeconds()) }
            return
        }
        val response = result.getOrNull()
        when {
            response != null && RPCStatus.isOK(response.status) -> {
                sendSerial += 1
                response.messageId?.let { confirmedIDs += it }
                update(item.localID) { it.copy(state = TeamChatOutgoing.State.Sent(response.messageId, sendSerial), unansweredAt = null) }
                // 신호로 같은 글이 먼저 와 있었으면 하나만 남긴다.
                if (openTeamID != item.teamID || messages.any { it.messageId == response.messageId }) outgoing = outgoing.filter { it.localID != item.localID }
                loadLatest(item.teamID)
            }
            // 〔답장〕 원래 글에 답할 수 없다 — 글은 안 들어갔다. 띠는 되돌리지 않는다(다시 보내면 보통 글).
            item.reply != null && ChatReplyRules.isUnavailable(response?.status) -> refuse(item, ChatReplyText.unavailable, dropsReply = true)
            else -> {
                val effect = response?.let { TeamChatText.sendEffect(it.status, false, it.photoRefusal, false) }
                refuse(item, effect?.notice ?: TeamChatText.notEnabled)
                if (effect == null || effect.hidesEntries) markUnavailable()
                if (effect?.closesRoom == true) {
                    outgoing = outgoing.filter { it.teamID != item.teamID }
                    roomDidCloseNotMember(item.teamID)
                }
            }
        }
    }

    /**
     * 서버가 글을 받지 않았다 — 까닭 한 줄. 칸이 비었으면 글 · 고른 사람 · 답장 띠를 되돌리고, 다음 글을 치고 있으면(또는 이모티콘) 칸은 건드리지 않고
     * 느낌표 줄로 남긴다.
     */
    private fun refuse(item: TeamChatOutgoing, notice: String, dropsReply: Boolean = false) {
        if (item.picked != null && draft(item.teamID).isEmpty()) {
            outgoing = outgoing.filter { it.localID != item.localID }
            drafts = drafts + (item.teamID to item.body)
            if (item.picked.isNotEmpty()) pickedMentions = pickedMentions + (item.teamID to item.picked)
            if (item.reply != null && !dropsReply && replyOn && item.teamID !in replyDrafts) replyDrafts = replyDrafts + (item.teamID to item.reply)
        } else {
            update(item.localID) { it.copy(state = TeamChatOutgoing.State.Failed, unansweredAt = null, reply = if (dropsReply) null else it.reply) }
        }
        if (openTeamID == item.teamID) setNotice(notice, error = true)
    }

    // ---------------------------------------------------------------- 멘션(@이름) — 계약 MENTION-contract.md

    /** 이 방에서 고른 사람(고른 차례). */
    fun pickedMentionsIn(teamID: String): List<TeamChatPickedMention> = pickedMentions[teamID].orEmpty()

    /**
     * 고르기 목록에서 한 사람을 골랐다(입력칸에 `@별명 ` 을 넣는 것은 화면 몫 — [TeamChatMentionRules.insert]). 같은 사람 · 같은 별명은 한 번만 쥔다.
     * 지금 칸 글([body] — 넣기 **전**)에 이미 10명이 남아 있고 새 사람이면 쥐지 않고 한 줄을 띄운다(false).
     */
    fun pickMention(teamID: String, candidate: TeamChatMentionCandidate, body: String): Boolean {
        val picked = pickedMentionsIn(teamID)
        if (!TeamChatMentionRules.canPick(body, picked, candidate.userID)) {
            setNotice(TeamChatText.tooManyMentions, error = true)
            return false
        }
        val entry = TeamChatPickedMention(candidate.userID.trim().lowercase(), candidate.name)
        if (entry !in picked) pickedMentions = pickedMentions + (teamID to (picked + entry))
        return true
    }

    /**
     * 고르기 목록(계약 §5): 그 방 명단에서 나 · 내가 차단한 사람 · 이 방에서 막 차단한 사람을 빼고 [query] 로 거른다. 명단을 아직 못 받았으면 빈 목록
     * (화면은 목록을 세우지 않는다 — '@' 는 글자로 남는다).
     */
    fun mentionCandidates(teamID: String, query: String): List<TeamChatMentionCandidate> {
        val excluded = blockedPeerIDs().mapNotNull { it.trim().lowercase().takeIf { id -> id.isNotEmpty() } }.toSet() + hiddenSenders
        return TeamChatMentionRules.candidates(mentionRoster[teamID].orEmpty(), me, excluded, query)
    }

    /**
     * 고르기 목록 명단(`team_status_board`)을 받는다 — 방에 들어와 처음 '@' 를 쳤을 때 한 번(방을 나가면 버린다 — 다음 방문에 새로), 그리고 실시간 `team`
     * 신호([teamMembersMayHaveChanged] — 그룹원이 바뀌었을 수 있다) 뒤 다음 '@' 에서 다시. 도는 읽기가 있으면 그것을 돌려준다. 실패하면 받아 둔 명단을
     * 그대로 둔다. 문이 닫혔거나 이 방이 열려 있지 않으면 부르지 않는다. 차단 목록도 아직 안 받았으면 받게 한다.
     */
    fun loadMentionRoster(teamID: String): Job? {
        if (!gateOpen || openTeamID != teamID) return null
        adoptOwner()
        loadBlockedPeers()
        if (mentionRoster.containsKey(teamID)) return null
        mentionRosterJobs[teamID]?.takeIf { it.isActive }?.let { return it }
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        val job = scope.launch {
            try {
                val board = context.withSessionRetry { s -> service.fetchGroupBoard(s.accessToken, teamID) }
                if (!isCurrent(generation, reset)) return@launch
                if (board != null && board.status == RPCStatus.ok && openTeamID == teamID) {
                    mentionRoster = mentionRoster + (teamID to board.members.orEmpty())
                }
            } catch (e: Throwable) {
                // 일시 실패 — 받아 둔 명단(있으면)을 그대로 둔다. 다음 '@' 에서 다시 묻는다.
            }
        }
        mentionRosterJobs[teamID] = job
        return job
    }

    /**
     * 〔판 13 · 멘션 · 계약 §5〕 실시간 `team` 신호(들어옴 · 나감 · 내보냄 · 역할) — 받아 둔 명단을 모두 버린다(도는 읽기도 멈춘다). 다음 '@' 에서 다시 받는다.
     * 앱 조립이 GroupsStore.handleTeamSignal 과 함께 부른다.
     */
    fun teamMembersMayHaveChanged() {
        mentionRosterJobs.values.forEach { it.cancel() }
        mentionRosterJobs.clear()
        if (mentionRoster.isNotEmpty()) mentionRoster = emptyMap()
    }

    // ---------------------------------------------------------------- 〔판 13 · 반응 #d_3wiDGkXmO7pY〕 REACTIONS-HIDE-contract §2

    /**
     * 반응 문(칩 누르기 · [반응 달기] · 칩 길게 누르기): 보내기 입구가 열림(정지 아님) ∧ 서버 스위치 `chat_reactions`([ServerGateState.chatReactionsOn])
     * ∧ 이번 실행에 문이 닫히지 않음(`not_enabled` · 함수 없음 404). 꺼져 있어도 이미 받은 칩은 그린다(계약 §0 — 누르기만 막는다).
     */
    val reactionsOn: Boolean get() = sendOpen && context.serverGate.state.chatReactionsOn && !reactionsDoorClosed

    /** 이 줄에 반응을 달 수 있나(문 · 줄 · 답을 기다리는 중이 아님). */
    fun canReact(teamID: String, row: TeamChatRowModel): Boolean =
        reactionsOn && openTeamID == teamID && row.canReact && row.messageID !in reactingIDs

    /** 지금 내 반응 키(바로 칠한 값 먼저) — 고르개가 강조한다. */
    fun myReactionKey(messageID: Long): String? {
        val current = reactionOverlay[messageID] ?: messages.firstOrNull { it.messageId == messageID }?.reactions ?: return null
        return ChatReactionRules.mineKey(current)
    }

    /**
     * [key] 를 눌렀다(칩 · 고르개 같은 규칙 — [ChatReactionRules.tap]). 바로 칠하고(서버 답을 기다리지 않음) 답이 오면 답의 반응으로 바꾼다 · 실패면
     * 되돌리고 한 줄. 한 글에 한 번에 하나만 보낸다(답을 기다리는 동안 그 글의 칩은 눌리지 않는다 — 늦게 온 답이 새 누름을 덮지 않게).
     */
    fun react(teamID: String, messageID: Long, key: String): Job? {
        if (!reactionsOn || openTeamID != teamID || messageID in reactingIDs) return null
        if (ChatReactionKind.of(key) == null) return null
        val message = messages.firstOrNull { it.messageId == messageID } ?: return null
        if (message.hidden == true) return null
        val tap = ChatReactionRules.tap(reactionOverlay[messageID] ?: message.reactions, key)
        reactionOverlay = reactionOverlay + (messageID to tap.optimistic)
        reactingIDs = reactingIDs + messageID
        val generation = context.generation
        val reset = resetGeneration
        val token = roomToken
        val service = context.service
        return scope.launch {
            val response = try {
                context.withSessionRetry { s -> service.reactGroupChat(s.accessToken, teamID, messageID, tap.key, tap.on) }
            } catch (e: Throwable) {
                if (!isCurrent(generation, reset)) return@launch
                settleReaction(messageID, null)
                if (AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled && token == roomToken) {
                    setNotice(if (tap.on) ChatReactionText.failedOn else ChatReactionText.failedOff, error = true)
                }
                return@launch
            }
            if (!isCurrent(generation, reset)) return@launch
            val sameRoom = token == roomToken
            val effect = ChatReactionRules.effect(response?.status, tap.on, serverMissing = response == null)
            if (effect.closesDoor) reactionsDoorClosed = true
            val ok = response != null && RPCStatus.isOK(response.status)
            settleReaction(messageID, if (ok && sameRoom) response?.reactions else null)
            when {
                effect.closesRoom -> roomDidCloseNotMember(teamID)
                effect.notice != null && sameRoom -> setNotice(effect.notice, error = true)
            }
            // 없는 글(가려짐 · 30일 · 차단 사이) — 받아 둔 글을 다시 읽어 맞춘다.
            if (response?.status == RPCStatus.notFound && sameRoom) refreshHeldItems(teamID)
        }
    }

    /** 답이 왔다 — 기다림을 풀고 바로 칠한 값을 걷는다. [reactions] 가 있으면(성공) 그 글의 반응을 답으로 바꾼다. */
    private fun settleReaction(messageID: Long, reactions: List<ChatReaction>?) {
        reactingIDs = reactingIDs - messageID
        if (reactions != null) messages = messages.map { if (it.messageId == messageID) it.copy(reactions = reactions) else it }
        reactionOverlay = reactionOverlay - messageID
    }

    /** 칩을 길게 눌렀다 — 누른 사람 시트를 열고 `team_chat_reaction_people` 을 한 번 부른다(누를 때마다가 아니라 열 때 한 번). */
    fun openReactionPeople(teamID: String, messageID: Long, focusKey: String?): Job? {
        if (!reactionsOn || openTeamID != teamID) return null
        reactionPeople = TeamChatReactionPeopleState(teamID, messageID, focusKey)
        return loadReactionPeople()
    }

    /** 시트의 [다시 불러오기]. */
    fun retryReactionPeople(): Job? = loadReactionPeople()

    fun closeReactionPeople() {
        reactionPeopleJob?.cancel()
        reactionPeopleJob = null
        reactionPeople = null
    }

    private fun loadReactionPeople(): Job? {
        val state = reactionPeople ?: return null
        reactionPeopleJob?.cancel()
        reactionPeople = state.copy(loading = true, failed = false)
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        val job = scope.launch {
            fun stillOpen() = isCurrent(generation, reset) && reactionPeople?.let { it.teamID == state.teamID && it.messageID == state.messageID } == true
            val response = try {
                context.withSessionRetry { s -> service.fetchGroupChatReactionPeople(s.accessToken, state.teamID, state.messageID) }
            } catch (e: Throwable) {
                if (stillOpen()) reactionPeople = reactionPeople?.copy(loading = false, failed = true)
                return@launch
            }
            if (!stillOpen()) return@launch
            if (response == null) {
                // 함수 없는 서버(404) — 문을 닫는다(되돌리기 대비).
                reactionsDoorClosed = true
                reactionPeople = null
                setNotice(ChatReactionText.closed, error = true)
                return@launch
            }
            when (response.status) {
                RPCStatus.ok -> {
                    val known = response.items.orEmpty()
                        .filter { g -> ChatReactionKind.of(g.key) != null && (g.count ?: g.people.size.toLong()) > 0 }
                        .distinctBy { it.key }
                        .sortedBy { g -> ChatReactionKind.of(g.key)?.ordinal ?: Int.MAX_VALUE }
                    reactionPeople = reactionPeople?.copy(loading = false, failed = false, groups = known)
                }
                RPCStatus.notEnabled -> {
                    reactionsDoorClosed = true
                    reactionPeople = null
                    setNotice(ChatReactionText.closed, error = true)
                }
                RPCStatus.notMember -> {
                    reactionPeople = null
                    roomDidCloseNotMember(state.teamID)
                }
                RPCStatus.notFound -> {
                    reactionPeople = null
                    setNotice(ChatReactionText.notFound, error = true)
                    refreshHeldItems(state.teamID)
                }
                else -> reactionPeople = reactionPeople?.copy(loading = false, failed = true)
            }
        }
        reactionPeopleJob = job
        return job
    }

    /**
     * 실시간 `team_chat_update`(반응 · 가림 — 본문은 버린다). [coalesceSeconds] 합치기 → 안 읽은 수(가림은 수를 바꾼다) + 열린 방의 받아 둔 글 다시 읽기
     * (계약 §2-4 — 여럿이 연달아 누르면 신호가 몰린다).
     */
    fun handleUpdateSignal() {
        if (!gateOpen) return
        if (updateJob?.isActive == true) return
        val generation = context.generation
        val reset = resetGeneration
        updateJob = scope.launch {
            delay((maxOf(0.0, coalesceSeconds) * 1000.0).toLong())
            if (!isCurrent(generation, reset)) return@launch
            updateJob = null
            refreshUnread()
            openTeamID?.let { refreshHeldItems(it) }
        }
    }

    /**
     * 열린 방의 받아 둔 글(최근 100개)을 `team_chat_items` 로 다시 읽는다 — 돌려준 줄로 바꾸고, **돌려주지 않은 id 는 뺀다**(30일 · 차단 등 — 계약 §2-5).
     * 받기 전 글 · 보내는 중인 글은 없다(이 방은 낙관 삽입이 없다). 함수가 없는 서버(404)면 이번 실행 동안 첫 쪽 다시 읽기로 대신한다.
     */
    fun refreshHeldItems(teamID: String): Job? {
        if (!gateOpen || openTeamID != teamID || !roomLoaded) return null
        if (itemsUnavailable) return loadLatest(teamID)
        itemsJob?.takeIf { it.isActive }?.let {
            itemsRerun = true
            return it
        }
        val generation = context.generation
        val reset = resetGeneration
        val token = roomToken
        val service = context.service
        val job = scope.launch {
            do {
                itemsRerun = false
                val ids = messages.map { it.messageId }.distinct().sortedDescending().take(GroupChatItemsResponse.maxIDs)
                if (ids.isEmpty()) return@launch
                val response = try {
                    context.withSessionRetry { s -> service.fetchGroupChatItems(s.accessToken, teamID, ids) }
                } catch (e: Throwable) {
                    return@launch
                }
                if (!isCurrentRoom(generation, reset, token)) return@launch
                when {
                    response == null -> {
                        itemsUnavailable = true
                        loadLatest(teamID)
                        return@launch
                    }
                    RPCStatus.isOK(response.status) -> {
                        val asked = ids.toHashSet()
                        val got = response.items.orEmpty().associateBy { it.messageId }
                        messages = messages.mapNotNull { m -> if (m.messageId in asked) got[m.messageId] else m }
                    }
                    response.status == RPCStatus.notMember -> {
                        roomDidCloseNotMember(teamID)
                        return@launch
                    }
                    response.status == RPCStatus.notEnabled -> {
                        markUnavailable()
                        return@launch
                    }
                    else -> return@launch
                }
            } while (itemsRerun && isCurrentRoom(generation, reset, token))
        }
        itemsJob = job
        return job
    }

    // ---------------------------------------------------------------- 〔판 13 · A46〕 그룹장 · 부그룹장 가리기

    /**
     * 가리기 문 — 서버 스위치 `team_chat_hide`([ServerGateState.teamChatHideOn] · 이번 실행 부트 · group 모드 · boolean true) ∧ 이번 로그인에 문이
     * 닫히지 않음(함수 없음 404 · `not_enabled`). 아이폰 1.0.24 와 같다.
     */
    val hideOn: Boolean get() = gateOpen && context.serverGate.state.teamChatHideOn && !hideDoorClosed

    /**
     * 이 방에서 가리기 · 다시 보이기를 할 수 있는 사람인가 — 그 그룹의 그룹장 · 부그룹장 ∧ 운영자 관리 그룹 아님(확성기 내리기와 같은 한 곳
     * [GroupPermissions.canHideMegaphones]). 정지는 보지 않는다 — 서버 `suspended` 한 줄(아이폰과 같다).
     */
    private fun isHideStaff(teamID: String): Boolean {
        val g = group(teamID) ?: return false
        return GroupPermissions(role = GroupRole.resolve(g.role), adminManaged = g.adminManaged == true, hasInvite = false).canHideMegaphones
    }

    /**
     * 부그룹장 ↔ 그룹장 글: 받아 둔 현황(`team_status_board` 명단 — [mentionRoster])으로 그룹장 글이면 메뉴를 세우지 않는다.
     * 모르면(명단을 아직 안 받음 · 명단에 없음) 세우고 서버 `forbidden` 한 줄(아이폰과 같다).
     */
    private fun deputyOnOwner(teamID: String, row: TeamChatRowModel): Boolean {
        if (GroupRole.resolve(group(teamID)?.role) != GroupRole.deputy) return false
        val sender = row.sender?.userId?.lowercase() ?: return false
        val role = mentionRoster[teamID]?.firstOrNull { it.userId.lowercase() == sender }?.role
        return GroupRole.resolve(role) == GroupRole.owner
    }

    /**
     * 부그룹장이 방을 열면 그룹 명단(`team_status_board` — 멘션 명단과 한 벌)을 한 번 받아 둔다 — 그룹장 글에 [가리기]를 세우지 않으려고.
     * 그룹장 · 그룹원 · 문 닫힘이면 부르지 않는다. 받지 못하면 메뉴를 세우고 서버 `forbidden` 한 줄([deputyOnOwner]).
     */
    private fun prepareHideRoster(teamID: String) {
        if (!hideOn || GroupRole.resolve(group(teamID)?.role) != GroupRole.deputy || !isHideStaff(teamID)) return
        loadMentionRoster(teamID)
    }

    /** [가리기]를 세울까 — 문 · 사람 · 안 가린 글(글 · 이모티콘 · 사진 · 사진 설명 · **내 글도**) · 답을 기다리는 중 아님 · 부그룹장의 그룹장 글 아님. */
    fun canHide(teamID: String, row: TeamChatRowModel): Boolean =
        hideOn && openTeamID == teamID && !row.isHidden && row.messageID !in hidingIDs && isHideStaff(teamID) && !deputyOnOwner(teamID, row)

    /** [다시 보이기]를 세울까 — 그룹장이 가린 자리표에만(운영자 가림에는 없음) · 같은 사람 규칙. */
    fun canUnhide(teamID: String, row: TeamChatRowModel): Boolean =
        hideOn && openTeamID == teamID && row.hiddenByLeader && row.messageID !in hidingIDs && isHideStaff(teamID) && !deputyOnOwner(teamID, row)

    /**
     * 확인 창의 [가리기] · [다시 보이기]. 가렸으면 그 자리를 곧바로 자리표로(서버 답의 `hidden_kind` 대로), 다시 보이게 했으면 그 글 하나를
     * `team_chat_items(p_ids:[id])` 로 다시 받아 본문을 되살린다(본문은 서버만 안다). 결과는 아래 한 줄(아이폰 표 글자).
     */
    fun setHidden(teamID: String, messageID: Long, hidden: Boolean): Job? {
        if (!hideOn || openTeamID != teamID || messageID in hidingIDs || !isHideStaff(teamID)) return null
        val message = messages.firstOrNull { it.messageId == messageID } ?: return null
        if (hidden && message.hidden == true) return null
        if (!hidden && !TeamChatHideRules.isLeaderHidden(message.hidden == true, message.hiddenKind)) return null
        hidingIDs = hidingIDs + messageID
        val generation = context.generation
        val reset = resetGeneration
        val token = roomToken
        val service = context.service
        return scope.launch {
            val response = try {
                context.withSessionRetry { s -> service.hideGroupChat(s.accessToken, teamID, messageID, hidden) }
            } catch (e: Throwable) {
                if (!isCurrent(generation, reset)) return@launch
                hidingIDs = hidingIDs - messageID
                if (AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled && token == roomToken) {
                    setNotice(if (hidden) TeamChatHideText.failedHide else TeamChatHideText.failedUnhide, error = true)
                }
                return@launch
            }
            if (!isCurrent(generation, reset)) return@launch
            hidingIDs = hidingIDs - messageID
            val effect = TeamChatHideRules.effect(response?.status, hidden, serverMissing = response == null)
            if (effect.closesDoor) hideDoorClosed = true
            val sameRoom = token == roomToken
            if (!sameRoom) return@launch
            val ok = response != null && RPCStatus.isOK(response.status)
            when {
                ok && hidden -> {
                    val kind = response?.hiddenKind ?: TeamChatHideRules.leaderKind
                    messages = messages.map { if (it.messageId == messageID) it.copy(hidden = true, hiddenKind = kind) else it }
                    reactionOverlay = reactionOverlay - messageID
                }
                ok && !hidden -> refetchMessage(teamID, messageID)
                effect.becomesAdminHidden ->
                    messages = messages.map { if (it.messageId == messageID) it.copy(hidden = true, hiddenKind = TeamChatHideRules.adminKind) else it }
            }
            setNotice(effect.notice, error = effect.isError)
        }
    }

    // ---------------------------------------------------------------- 〔판 16 다음 · A06〕 내 글 10분 안 지우기

    /** [지우기] 문 — 방 문 · 서버 `chat_unsend` · 이번 세션에 닫히지 않음. 정지 중이어도 자기 글은 지울 수 있다(계약 §2). */
    val unsendOn: Boolean get() = gateOpen && context.serverGate.state.chatUnsendOn && !unsendDoorClosed

    /** [지우기]를 세울까 — 내 글 · 안 가린 글 · 아직 안 지운 글 · 보낸 지 10분 안(시계 — 경계는 서버) · 답을 기다리는 중 아님. */
    fun canUnsend(teamID: String, row: TeamChatRowModel): Boolean {
        if (!unsendOn || openTeamID != teamID || !row.isMine || row.isHidden || row.messageID in unsendingIDs) return false
        if (ChatUnsendRules.isPlaceholder(row.body, row.photo != null)) return false
        val sent = row.sentAt ?: return false
        return ChatUnsendRules.isWithinWindow((sent * 1000).toLong(), (context.clock.now().timeIntervalSince1970 * 1000).toLong())
    }

    /** 확인 창의 [지우기]. ok → 그 자리를 곧바로 '지운 글이에요'로(사진 · 멘션 · 반응도 비움) · too_late 한 줄 · 없는 글이면 그 글을 다시 받는다. */
    fun unsend(teamID: String, messageID: Long): Job? {
        if (!unsendOn || openTeamID != teamID || messageID in unsendingIDs) return null
        if (messages.none { it.messageId == messageID }) return null
        unsendingIDs = unsendingIDs + messageID
        val generation = context.generation
        val reset = resetGeneration
        val token = roomToken
        val service = context.service
        return scope.launch {
            val response = try {
                context.withSessionRetry { s -> service.unsendGroupChat(s.accessToken, teamID, messageID) }
            } catch (e: Throwable) {
                if (!isCurrent(generation, reset)) return@launch
                unsendingIDs = unsendingIDs - messageID
                if (AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled && token == roomToken) setNotice(ChatUnsendText.failed, error = true)
                return@launch
            }
            if (!isCurrent(generation, reset)) return@launch
            unsendingIDs = unsendingIDs - messageID
            if (token != roomToken) return@launch
            when (ChatUnsendRules.outcome(response?.status, serverMissing = response == null)) {
                ChatUnsendRules.Outcome.replaced -> {
                    val body = response?.body?.takeIf { it.isNotEmpty() } ?: ChatUnsendText.placeholder
                    messages = messages.map {
                        if (it.messageId == messageID) it.copy(body = body, photo = null, mentions = emptyList(), mentionsMe = false, reactions = emptyList()) else it
                    }
                    reactionOverlay = reactionOverlay - messageID
                }
                ChatUnsendRules.Outcome.tooLate -> setNotice(ChatUnsendText.tooLate, error = true)
                ChatUnsendRules.Outcome.reload -> refetchMessage(teamID, messageID)
                ChatUnsendRules.Outcome.closeDoor -> unsendDoorClosed = true
                ChatUnsendRules.Outcome.failed -> setNotice(ChatUnsendText.failed, error = true)
            }
        }
    }

    /** 다시 보이게 한 글 하나를 다시 받는다 — 돌려주면 바꾸고, 돌려주지 않으면 그대로(실패도 그대로). 함수가 없으면 첫 쪽 다시 읽기. */
    private suspend fun refetchMessage(teamID: String, messageID: Long) {
        if (itemsUnavailable) {
            loadLatest(teamID)
            return
        }
        val generation = context.generation
        val reset = resetGeneration
        val token = roomToken
        val response = try {
            context.withSessionRetry { s -> context.service.fetchGroupChatItems(s.accessToken, teamID, listOf(messageID)) }
        } catch (e: Throwable) {
            return
        }
        if (!isCurrentRoom(generation, reset, token)) return
        when {
            response == null -> {
                itemsUnavailable = true
                loadLatest(teamID)
            }
            RPCStatus.isOK(response.status) -> {
                val fresh = response.items.orEmpty().firstOrNull { it.messageId == messageID } ?: return
                messages = messages.map { if (it.messageId == messageID) fresh else it }
            }
        }
    }

    // ---------------------------------------------------------------- 보내기(아잉이 이모티콘)

    /**
     * 지금 아잉이 이모티콘을 보낼 수 있는가(〔다음 판 · 대표 #d_BsLT4asPOLPq〕). 입력칸 글은 보지 않는다 — [send] 첫 줄의 조건 그대로
     * (문 · 서버 · 보내는 중 · 이 방이 열림). 막힌 까닭(정지 · 문 닫힘)은 입력줄 한 줄이 이미 말한다.
     */
    fun canSendSticker(teamID: String): Boolean = sendOpen && !isSending && openTeamID == teamID

    /**
     * 이모티콘 한 장 — 1:1 과 같은 전선(본문 = 토큰 글자 `[아잉:기쁨]`, 서버 `team_chat_send` 가 1:1 과 같은 검사로 받는다 · 새 칸 없음).
     * **입력칸 초안을 읽지도 쓰지도 않는다**(1:1 INV-MessagesComposerView-7534e297 — 쓰던 글이 사라지지 않게). 〔판 20〕 글과 같은 줄에
     * 서고, 못 보내면 느낌표 · [다시 보내기]로 남는다. 못 보내는 상태면 요청 없이 false.
     */
    fun sendSticker(sticker: AingSticker, teamID: String): Boolean {
        if (!canSendSticker(teamID)) return false
        val reply = replyDraft(teamID)
        cancelReply(teamID)
        enqueue(teamID, sticker.token, reply)
        return true
    }

    // ---------------------------------------------------------------- 〔판 16 다음 · 답장 · 계약 reply-1218/CONTRACT-reply-server.md〕

    /** [답장] 메뉴 · 띠 문 — 그룹 모드 ∧ `features.chat_reply`. 꺼져 있어도 받은 답장(`reply_to`)은 그린다. */
    val replyOn: Boolean get() = gateOpen && context.serverGate.state.chatReplyOn

    fun replyDraft(teamID: String): ChatReplyTo? = replyDrafts[teamID]?.takeIf { replyOn }

    /** [답장]을 눌렀다 — 그 방의 띠를 이 원글로(다른 글에 또 누르면 바뀐다). */
    fun startReply(teamID: String, quote: ChatReplyTo) {
        if (!replyOn || teamID.isEmpty()) return
        replyDrafts = replyDrafts + (teamID to quote)
    }

    /** 이 줄에 [답장]을 세우나 — 문 · 서버에 닿은 글 · 지운 글 자리표 · 가린 글이 아니다. */
    fun canReply(row: TeamChatRowModel): Boolean =
        ChatReplyRules.canReply(replyOn, delivered = true, isPlaceholder = ChatUnsendRules.isPlaceholder(row.body, row.photo != null), isHidden = row.isHidden)

    /** 띠에 세울 원글 요약(그룹 원글 id 는 숫자 글자). */
    fun quote(row: TeamChatRowModel): ChatReplyTo = ChatReplyRules.quote(
        messageID = row.messageID.toString(),
        userID = row.sender?.userId,
        name = if (row.isDeletedSender) null else row.senderName,
        mine = row.isMine,
        body = row.body.orEmpty(),
        hasPhoto = row.photo != null,
    )

    /** 띠 ✕ — 띠만 내린다(쓰던 글은 그대로). */
    fun cancelReply(teamID: String) {
        if (teamID in replyDrafts) replyDrafts = replyDrafts - teamID
    }

    /**
     * 보낸 답의 답장 갈래: ok 면 띠를 내리고(그 사이 다른 글로 바꿨으면 그대로) true · `reply_unavailable` 이면 띠를 내리고 한 줄을 세운 뒤 false
     * (글은 안 들어갔다 — 쓴 글은 칸에 그대로 · 다시 보내면 보통 글) · 그 밖은 띠를 둔다.
     */
    private fun settleReply(teamID: String, reply: ChatReplyTo?, status: String?): Boolean {
        if (reply == null) return false
        if (ChatReplyRules.isUnavailable(status)) {
            if (replyDrafts[teamID] == reply) cancelReply(teamID)
            setNotice(ChatReplyText.unavailable, error = true)
            return true
        }
        if (RPCStatus.isOK(status) && replyDrafts[teamID] == reply) cancelReply(teamID)
        return false
    }

    /** 사진 보내기에 서버가 답했다(어떤 status 든) — 효과를 옮긴다. null = 함수 없음(숨김). [uploadRefused] = 이번 사진 올리기가 403 으로 거절됐다. */
    private fun settlePhotoSend(teamID: String, response: GroupChatSendResponse?, uploadRefused: Boolean = false) {
        if (response == null) {
            markUnavailable()
            return
        }
        val effect = TeamChatText.sendEffect(response.status, true, response.photoRefusal, uploadRefused)
        when {
            effect.closesRoom -> roomDidCloseNotMember(teamID)
            effect.hidesEntries -> markUnavailable()
            effect.notice != null -> setNotice(effect.notice, error = true)
            else -> {
                setNotice(null)
                loadLatest(teamID)
            }
        }
    }

    /**
     * throw 로 끝난 사진 보내기. 취소는 말없이 id 를 쥔다. **결과를 모르는 실패**(전송 · 5xx · 해석 실패 — 전선 오류가 아닌 것)면 id 를 쥔 채 연결 문구.
     * 그 밖(4xx · 429 · 만료 — 서버가 답했다)이면 id 를 버리고 일반 실패 문구.
     */
    private fun sendDidFail(error: Throwable, keepsID: () -> Unit, dropsID: () -> Unit) {
        if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) {
            keepsID()
            return
        }
        if (isAmbiguous(error)) {
            keepsID()
            setNotice(TeamChatText.connection, error = true)
        } else {
            dropsID()
            setNotice(TeamChatText.failed, error = true)
        }
    }

    // ---------------------------------------------------------------- 보내기(사진)

    /** 고른 사진 원본 → 줄이기(메인 밖) → 5MB 상한 → 미리 보기. */
    fun preparePhoto(data: ByteArray, teamID: String) {
        if (!canPickPhoto(teamID)) return
        val encoder = photoEncoder ?: return
        photoToken += 1
        val token = photoToken
        val generation = context.generation
        val reset = resetGeneration
        photoPreparing = true
        scope.launch {
            val encoded = withContext(photoComputeContext) { runCatching { encoder.encode(data) }.getOrNull() }
            if (!isCurrent(generation, reset) || token != photoToken) return@launch
            photoPreparing = false
            when {
                encoded == null || encoded.jpeg.isEmpty() -> setNotice(TeamChatText.photoUnreadable, error = true)
                encoded.jpeg.size.toLong() > TeamChatPhotoWire.maxUploadBytes -> setNotice(TeamChatText.photoTooLarge, error = true)
                else -> {
                    setNotice(null)
                    photoDraft = TeamChatPhotoDraft(makeClientID(), teamID, encoded)
                }
            }
        }
    }

    /** 미리 보기 [취소](보내는 중이면 무시). */
    fun cancelPhotoDraft() {
        if (isSending) return
        photoToken += 1
        photoPreparing = false
        photoDraft = null
    }

    /** 미리 보기 [보내기]: 올리기(필요하면) → `team_chat_send_photo`(설명 없이 — p_body 키 없음). 같은 uuid 가 파일 이름 · p_client_message_id. */
    fun sendPhoto(teamID: String): Boolean {
        val draft = photoDraft(teamID) ?: return false
        val owner = me ?: return false
        if (!sendOpen || isSending || openTeamID != teamID) return false
        val reply = replyDraft(teamID)
        photoSendingRoom = teamID
        setNotice(null)
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        scope.launch {
            val path = TeamChatPhotoWire.uploadPath(teamID, owner, draft.id)
            // 〔WP-20 다시 뽑기 3〕 올리기가 403 으로 거절됐나(맥 `uploadRefused`) — RPC 가 사유를 말하지 않거나 `missing` 이면 '잠시 뒤에' · 이름 그대로.
            var uploadRefused = false
            try {
                if (!draft.uploaded) {
                    val uploaded = try {
                        context.withSessionRetry { s -> service.uploadGroupChatPhoto(s.accessToken, teamID, owner, draft.encoded.jpeg, draft.id) }
                        true
                    } catch (e: PrivateStorageError.alreadyExists) {
                        true // 우리 앞 시도가 올린 우리 파일이다.
                    } catch (e: PrivateStorageError.forbidden) {
                        false // 거절 사유는 RPC 가 가른다(그룹 밖 · 정지 …).
                    }
                    if (!isCurrent(generation, reset)) return@launch
                    if (uploaded) updatePhotoDraft(draft.id) { it.with(uploaded = true) } else uploadRefused = true
                }
                val response = context.withSessionRetry { s ->
                    service.sendGroupChatPhoto(
                        s.accessToken, teamID, path, draft.encoded.pixelWidth.toLong(), draft.encoded.pixelHeight.toLong(), null, draft.id,
                        reply?.messageID?.toLongOrNull(),
                    )
                }
                if (!isCurrent(generation, reset)) return@launch
                photoSendingEnded()
                // 〔답장〕 원글에 답할 수 없으면 사진은 안 들어갔다 — 띠만 내리고 고른 사진은 그대로(같은 이름으로 다시 올리지 않아도 된다).
                if (settleReply(teamID, reply, response?.status)) return@launch
                if (response != null && RPCStatus.isOK(response.status)) {
                    // 내 사진은 받지 않는다 — 올린 바이트를 그 자리에 둔다.
                    putPhoto(path, draft.encoded.jpeg)
                    if (photoDraft?.id == draft.id) photoDraft = null
                } else if (response != null &&
                    TeamChatText.sendEffect(response.status, photo = true, refusal = response.photoRefusal, uploadRefused = uploadRefused).keepsPhotoName
                ) {
                    // 〔WP-20 다시 뽑기 3〕 한 시간 한도 · 파일 없음 · 올라간 적 없음 — 같은 이름으로 다시 올린다(맥 `markGroupChatPhotoDraft(uploaded: false)`).
                    // 서버는 그 키로 글을 만들지 않았다(거절) — 같은 키를 다시 써도 중복에 먹히지 않는다.
                    updatePhotoDraft(draft.id) { it.with(uploaded = false) }
                } else {
                    // 서버가 답했다 — 이 id 는 다시 쓰지 않는다(다음 [보내기]는 새 이름으로 다시 올린다).
                    updatePhotoDraft(draft.id) { it.with(id = makeClientID(), uploaded = false) }
                }
                settlePhotoSend(teamID, response, uploadRefused)
            } catch (e: Throwable) {
                if (!isCurrent(generation, reset)) return@launch
                photoSendingEnded()
                when (e) {
                    PrivateStorageError.tooLarge -> {
                        photoDraft = null
                        setNotice(TeamChatText.photoTooLarge, error = true)
                    }
                    SupabaseWorkServiceError.DatabaseSchemaMissing -> {
                        photoDraft = null
                        markUnavailable()
                    }
                    PrivateStorageError.invalidPath -> {
                        updatePhotoDraft(draft.id) { it.with(id = makeClientID(), uploaded = false) }
                        setNotice(TeamChatText.photoUploadFailed, error = true)
                    }
                    else -> sendDidFail(
                        e,
                        keepsID = { /* 같은 이름 · 같은 키로 다시 */ },
                        dropsID = { updatePhotoDraft(draft.id) { it.with(id = makeClientID(), uploaded = false) } },
                    )
                }
            }
        }
        return true
    }

    private fun updatePhotoDraft(id: String, change: (TeamChatPhotoDraft) -> TeamChatPhotoDraft) {
        val current = photoDraft ?: return
        if (current.id != id) return
        photoDraft = change(current)
    }

    // ---------------------------------------------------------------- 사진 받기(서명 URL)

    /** 말풍선이 보일 때 그 사진을 받는다(경로마다 하나 · 실패 기억 · 서명 거절은 다시 받지 않는다). */
    fun requestPhoto(path: String) {
        if (!gateOpen) return
        if (!TeamChatPhotoWire.isServerShaped(path)) {
            photoStates = photoStates + (path to TeamChatPhotoState.refused)
            return
        }
        if (photoStates[path] != null) return
        photoStates = photoStates + (path to TeamChatPhotoState.loading)
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        scope.launch {
            var refused = false
            val bytes = try {
                context.withSessionRetry { s -> service.fetchGroupChatPhotoData(s.accessToken, path) }.takeIf { it.isNotEmpty() }
            } catch (e: Throwable) {
                refused = isSignRefusal(e)
                null
            }
            if (!isCurrent(generation, reset)) return@launch
            val again = photoRetryOnce.remove(path)
            // 받는 사이 내가 보낸 사진으로 들어왔다([putPhoto]) — 늦은 실패가 덮지 않는다.
            if (photoStates[path] != TeamChatPhotoState.loading) return@launch
            when {
                bytes != null -> putPhoto(path, bytes)
                refused -> photoStates = photoStates + (path to TeamChatPhotoState.refused)
                again -> photoStates = photoStates - path
                else -> photoStates = photoStates + (path to TeamChatPhotoState.failed)
            }
        }
    }

    /** 못 보인 칸(받기 실패 · 받았지만 그림으로 못 읽음)을 사람이 눌렀다. 서명 거절은 다시 묻지 않는다. */
    fun retryPhoto(path: String) {
        val state = photoStates[path]
        if (state != TeamChatPhotoState.failed && state != TeamChatPhotoState.loaded) return
        photoBytes.remove(path)
        photoStates = photoStates - path
        requestPhoto(path)
    }

    private fun putPhoto(path: String, bytes: ByteArray) {
        photoBytes[path] = bytes
        var states = photoStates + (path to TeamChatPhotoState.loaded)
        while (photoBytes.size > PHOTO_CACHE_CAPACITY) {
            val eldest = photoBytes.keys.first()
            photoBytes.remove(eldest)
            states = states - eldest
        }
        photoStates = states
    }

    // ---------------------------------------------------------------- 방 알림 끄기

    /** 머리 ⋯ '이 방 알림 끄기/켜기' — `team_set_my_prefs{chat_muted}`. ok 면 `team_mine` 을 다시 읽는다. */
    fun setRoomMuted(teamID: String, muted: Boolean): Job? {
        if (!gateOpen || isMuting) return null
        isMuting = true
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        return scope.launch {
            try {
                val response = context.withSessionRetry { s -> service.setMyGroupPrefs(s.accessToken, teamID, GroupPrefs(chatMuted = muted)) }
                if (!isCurrent(generation, reset)) return@launch
                isMuting = false
                when {
                    response == null || response.status == RPCStatus.notEnabled -> {
                        markUnavailable()
                        setNotice(TeamChatText.muteFailed, error = true)
                    }
                    response.status == RPCStatus.notMember -> roomDidCloseNotMember(teamID)
                    RPCStatus.isOK(response.status) -> {
                        muteOverrides = (if (muteBase === groupsStore.groups) muteOverrides else emptyMap()) + (teamID to (response.prefs?.chatMuted ?: muted))
                        muteBase = groupsStore.groups
                        setNotice(if (muted) TeamChatText.mutedNotice else TeamChatText.unmutedNotice)
                        groupsStore.refresh()
                    }
                    else -> setNotice(TeamChatText.muteFailed, error = true)
                }
            } catch (e: Throwable) {
                if (!isCurrent(generation, reset)) return@launch
                isMuting = false
                if (AuthErrorRules.classify(e) != AuthErrorDisposition.cancelled) setNotice(TeamChatText.muteFailed, error = true)
            }
        }
    }

    // ---------------------------------------------------------------- 신고 · 차단

    /**
     * 글 하나 신고 — `report_target('team_chat', p_target_user = 보낸 사람, p_ref = message_id, p_team_id)`. 보냈으면 true(시트를 닫는다).
     * 함수가 없으면 [reportUnavailable] 로 [신고] 를 숨긴다.
     * 〔다듬기 3〕 이유는 서버 넷 · '기타'일 때만 직접 적기를 싣는다(200자 — 넘치면 보내지 않음, [GroupReportRules]) · 결과 문구는 [GroupReportText] 표.
     */
    suspend fun report(teamID: String, message: TeamChatRowModel, reason: ContentReportReason?, detail: String): Boolean {
        if (!gateOpen || isReporting || message.isMine) return false
        // 〔WP-17 검토〕 정지된 계정은 보내지 않는다 — 신고 시트가 제보 탭 안내로 바뀌는 판정(serverGate.isSuspended)과 짝.
        if (context.serverGate.isSuspended) {
            setNotice(com.yehsung.aingcheck.core.rules.text.BlockReportText.reportSuspended, error = true)
            return false
        }
        if (reason == null) {
            setNotice(com.yehsung.aingcheck.core.rules.text.BlockReportText.reportReasonRequired, error = true)
            return false
        }
        GroupReportRules.overflowNotice(reason, detail)?.let {
            setNotice(it, error = true)
            return false
        }
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        val payload = GroupReportRules.detailPayload(reason, detail)
        isReporting = true
        return try {
            val response = context.withSessionRetry { s ->
                service.reportTarget(
                    s.accessToken, kind = ReportTargetKind.teamChat, targetUserID = message.sender?.userId, ref = message.messageID.toString(),
                    teamID = teamID, reason = reason.rawValue, detail = payload,
                )
            }
            if (!isCurrent(generation, reset)) return false
            isReporting = false
            if (response == null) {
                reportUnavailable = true
                setNotice(com.yehsung.aingcheck.core.rules.text.BlockReportText.serverNotReady, error = true)
                return false
            }
            val ok = RPCStatus.isOK(response.status)
            setNotice(TeamChatText.reportNotice(response.status), error = !ok)
            ok
        } catch (e: Throwable) {
            if (!isCurrent(generation, reset)) return false
            isReporting = false
            GroupReportText.failure(BlockReportRules.classify(serviceErrorFacts(e)))?.let { setNotice(it, error = true) }
            false
        }
    }

    /** 글쓴이 차단(확인 시트 뒤에만 — 지금 `block_user`). 그 사람 글을 곧바로 감추고, 성공하면 첫 쪽을 다시 받는다(서버가 차단 사이 글을 뺀다). */
    fun block(teamID: String, userID: String, name: String): Boolean {
        val mine = me ?: return false
        if (!gateOpen || blockingUserID != null || userID.isEmpty() || userID.lowercase() == mine.lowercase()) return false
        val key = userID.lowercase()
        blockingUserID = key
        hiddenSenders = hiddenSenders + key
        val generation = context.generation
        val reset = resetGeneration
        val service = context.service
        scope.launch {
            try {
                context.withSessionRetry { s -> service.blockUser(s.accessToken, userID) }
                if (!isCurrent(generation, reset)) return@launch
                blockingUserID = null
                onBlocked?.invoke(key)
                setNotice(TeamChatText.blocked(name))
                loadLatest(teamID)
                refreshUnread()
            } catch (e: Throwable) {
                if (!isCurrent(generation, reset)) return@launch
                blockingUserID = null
                hiddenSenders = hiddenSenders - key
                BlockReportRules.notice(BlockReportRules.classify(serviceErrorFacts(e)), BlockReportAction.block)?.let { setNotice(it, error = true) }
            }
        }
        return true
    }

    fun dismissNotice() {
        setNotice(null)
    }

    // ---------------------------------------------------------------- 수명

    /** 로그아웃 · 계정 전환 — 계정에 묶인 값을 모두 비우고, 나가 있던 응답은 세대로 버린다. */
    fun reset() {
        resetGeneration += 1
        replyDrafts = emptyMap()
        roomToken += 1
        pageEpoch += 1
        stateOwner = null
        unreadJob?.cancel()
        unreadJob = null
        unreadRerun = false
        latestJob?.cancel()
        latestJob = null
        latestRerun = false
        coalesceJob?.cancel()
        coalesceJob = null
        serverUnavailable = false
        unreadItems = emptyMap()
        unreadBase = null
        muteOverrides = emptyMap()
        muteBase = null
        lastMarked.clear()
        openTeamID = null
        messages = emptyList()
        nextBefore = null
        roomLoaded = false
        isLoading = false
        loadFailed = false
        isLoadingOlder = false
        olderFailed = false
        closedTeamID = null
        setNotice(null)
        drafts = emptyMap()
        pickedMentions = emptyMap()
        mentionRoster = emptyMap()
        mentionRosterJobs.values.forEach { it.cancel() }
        mentionRosterJobs.clear()
        outgoing = emptyList()
        confirmedIDs.clear()
        sendingRooms = emptySet()
        photoSendingRoom = null
        photoToken += 1
        photoDraft = null
        photoPreparing = false
        photoBytes.clear()
        photoRetryOnce.clear()
        photoStates = emptyMap()
        isMuting = false
        isReporting = false
        reportUnavailable = false
        hiddenSenders = emptySet()
        blockingUserID = null
        reactionOverlay = emptyMap()
        reactingIDs = emptySet()
        reactionsDoorClosed = false
        hidingIDs = emptySet()
        hideDoorClosed = false
        unsendingIDs = emptySet()
        unsendDoorClosed = false
        reactionPeopleJob?.cancel()
        reactionPeopleJob = null
        reactionPeople = null
        updateJob?.cancel()
        updateJob = null
        itemsJob?.cancel()
        itemsJob = null
        itemsRerun = false
        itemsUnavailable = false
    }

    // ---------------------------------------------------------------- 도우미

    private fun isCurrent(generation: Int, reset: Int): Boolean = generation == context.generation && reset == resetGeneration

    private fun currentUser(): String? = me?.lowercase()

    /** 앞 계정의 값이 남아 있으면 비우고(로그아웃 사슬을 거치지 않은 계정 바꿔 타기) 지금 계정을 주인으로 적는다. */
    private fun adoptOwner() {
        val current = currentUser() ?: return
        if (stateOwner != null && stateOwner != current) reset()
        stateOwner = current
    }

    private fun isCurrentRoom(generation: Int, reset: Int, token: Int): Boolean = isCurrent(generation, reset) && token == roomToken

    /** 그룹을 나갔다(`not_member`) — 방을 닫고(화면이 뒤로) 소속을 다시 읽는다. */
    private fun roomDidCloseNotMember(teamID: String) {
        if (openTeamID == teamID) {
            closedTeamID = teamID
            roomToken += 1
            openTeamID = null
            messages = emptyList()
            nextBefore = null
            roomLoaded = false
        }
        unreadItems = unreadItems - teamID
        if (photoDraft?.teamID == teamID) photoDraft = null
        setNotice(TeamChatText.closedNotMember, error = true)
        groupsStore.refresh()
    }

    private fun markUnavailable() {
        serverUnavailable = true
        setNotice(TeamChatText.notEnabled, error = true)
    }

    private fun setNotice(text: String?, error: Boolean = false) {
        if (notice != text) notice = text
        val isError = text != null && error
        if (noticeIsError != isError) noticeIsError = isError
    }

    companion object {
        /** 메모리에만 두는 사진 수(디스크 금지 — 남의 사진이다). */
        const val PHOTO_CACHE_CAPACITY = 60

        /** 답을 못 받은 글을 똑같이 다시 쳤을 때 같은 번호를 쓰는 창(초 — 1:1 `unconfirmedSendReuseSeconds` 와 같은 값). */
        const val UNANSWERED_REUSE_SECONDS = 600.0

        /**
         * 결과를 모르는 실패인가 — 서버의 답을 못 받아 글이 저장됐는지 모르는 것들: 전선 오류가 아닌 것(전송 실패 · 응답 해석 실패) · HTTP 5xx.
         * 4xx · 429 · 만료는 서버가 **답한** 것이라 넣지 않는다.
         */
        fun isAmbiguous(error: Throwable): Boolean = when (error) {
            is SupabaseWorkServiceError.InvalidResponse -> error.statusCode in 500..599
            is SupabaseWorkServiceError -> false
            is PrivateStorageError -> false
            else -> true
        }

        /** 서명 거절(400 · 403 · 404) · 모양 틀림 — 다시 받지 않고 자리만 그린다. */
        fun isSignRefusal(error: Throwable): Boolean = when (error) {
            PrivateStorageError.forbidden, PrivateStorageError.objectMissing, PrivateStorageError.invalidPath -> true
            is SupabaseWorkServiceError.InvalidResponse -> error.statusCode in setOf(400, 403, 404)
            else -> false
        }
    }
}

/**
 * 〔WP-12 검토〕 그룹 대화방에서 한 차단이 서버에서 끝났다 — 1:1 쪽도 같은 순간 걷는다(`blockPeer` 성공과 같은 결과: 그 사람의 1:1 대화 · 사람 찾기 ·
 * 게임 상대 줄이 숨김 집합 한 곳으로 빠지고, 차단 목록은 다음에 설 때 서버에서 다시 받는다). 앱 조립이 [TeamChatStore.onBlocked] 에 잇는다.
 */
fun MessagesStore.noteBlockedFromTeamChat(userID: String) {
    if (userID.isEmpty() || userID == context.sessionStore.userID?.lowercase()) return
    if (userID !in hiddenBlockedPeerIDs) hiddenBlockedPeerIDs = hiddenBlockedPeerIDs + userID
    blocksLoaded = false
}
