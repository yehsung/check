import CheckCore
import CheckMobileShared
import Foundation
import Observation

/// 그룹 라우트가 지금 탭에 남긴 '열 화면'(1.0.20 — 푸시 · 링크). 그룹 화면 · 내 그룹 시트가 꺼내 쓴다(꺼내면 비운다).
package enum GroupRoutePanel: Equatable, Sendable {
    /// 내 그룹 시트(가입 거절 푸시 · `teams`).
    case myGroups
    /// 그 그룹 화면(가입 승인 푸시 · `team/<그룹>` — 칩이 그 그룹을 고르고 근무 보이기 띠를 보인다, 명세 9-1).
    case home(groupID: String)
    /// 그 그룹 화면 › 초대 시트의 요청 목록(가입 요청 푸시 · `team/<그룹>/requests`).
    case requests(groupID: String)
}

/// 그룹 화면 쓰기 한 건(명세 3·4·8·9). 11-28 CheckCore 그룹 서비스를 합칠 때 앱 모델이 `GroupsStore.writeCall` 로 서버에 잇는다.
package enum GroupWrite: Equatable, Sendable {
    /// `team_set_my_prefs`(나에게만) 또는 `team_update`(그룹장 — join_policy · invite_by_members).
    case setSwitch(groupID: String, GroupSwitch, Bool)
    /// `team_request_decide`.
    case decideRequest(groupID: String, requestID: String, approve: Bool)
    /// `team_request_cancel`.
    case cancelRequest(requestID: String)
    /// `team_rotate_code` — nil = 만료 없음 / 횟수 제한 없음.
    case rotateCode(groupID: String, expiresInDays: Int?, maxUses: Int?)
    /// `team_leave`(혼자 남은 그룹장이면 서버가 해산한다 — Q21).
    case leave(groupID: String)
    /// `team_disband`.
    case disband(groupID: String)
    /// `team_set_role`.
    case setDeputy(groupID: String, userID: String, Bool)
    /// `team_transfer_owner`.
    case transferOwner(groupID: String, userID: String)
    /// `team_kick`.
    case kick(groupID: String, userID: String)
    /// `team_update{name}`.
    case rename(groupID: String, name: String)
    /// `team_update{weekly_goal_hours}`.
    case setGoal(groupID: String, hours: Int)
    /// `team_update{visibility}`.
    case setVisibility(groupID: String, isPublic: Bool)
    /// 〔1.0.25 · GGL §3-1〕 `team_update{game_blocks}` — §2 차례로 고친 키(`["all"]` · `[]` = 다 풀기). 스위치가 켜졌을 때만 보낸다(꺼짐이면 서버 `invalid`).
    case setGameBlocks(groupID: String, keys: [String])
    /// `team_join(code)` — 내 그룹 시트의 코드 칸 · 링크 미리보기.
    case join(code: String)
    /// `team_join_public` — 공개 목록 · 미리보기의 [들어가기] / [가입 요청 보내기].
    case joinPublic(groupID: String)
    /// `team_chat_send` — `clientMessageID` 는 이 글 하나의 uuid(다시 보내도 같은 값 — 서버가 한 번만 넣는다).
    /// 〔1.0.25 · '@이름'〕 `mentions` = `p_mentions`(고른 사람 가운데 글에 남은 사람 — `GroupChatMentionRules.mentionsToSend`). 비면 키째 뺀다.
    /// 〔답장 · 계약 CONTRACT-reply-server §1〕 `replyTo` = `p_reply_to`(원글 id). 답장이 아니면 nil → 키째 뺀다.
    case chatSend(groupID: String, body: String, clientMessageID: String, mentions: [String] = [], replyTo: Int64? = nil)
    /// 사진 글: 버킷 `team-chat-photos` 에 올리고(`<그룹>/<나>/<photoID>.jpg`) `team_chat_send_photo`. `photoID` 가 파일 이름이자
    /// `p_client_message_id` 다(다시 보내도 같은 값 — 올리기 409 는 우리 앞 시도, 서버는 같은 글로 접는다).
    case chatSendPhoto(groupID: String, photoID: String, jpeg: Data, width: Int, height: Int, caption: String?, replyTo: Int64? = nil)
    /// `team_chat_mark_read(p_team_id, p_up_to)`.
    case chatMarkRead(groupID: String, upTo: Int64)
    /// 〔1.0.24 · A46〕 `team_chat_hide(p_team_id, p_message_id, p_hidden)` — 그룹장 · 부그룹장 가리기(true) · 다시 보이기(false).
    case chatHide(groupID: String, messageID: Int64, hidden: Bool)
    /// 〔1.0.27 · A06〕 `team_chat_unsend(p_team_id, p_message_id)` — 내 글 10분 안 지우기(자리에 '지운 글이에요').
    case chatUnsend(groupID: String, messageID: Int64)
    /// 〔1.0.25 · 반응〕 `team_chat_react(p_team_id, p_message_id, p_key, p_on)` — `on` 은 늘 싣는다(뗌 = false).
    case chatReact(groupID: String, messageID: Int64, kind: ChatReactionKind, on: Bool)
    /// 〔1.0.24 · 그룹 사진 바꾸기〕 `team_photo_begin` → 버킷 `team-photos` 올리기 → `team_set_photo` 를 한 번에(expired · used 면 begin 부터 한 번 더 —
    /// 세대 검사와 다시 하기 규칙이 `GroupsSync` 한 곳에 있다). `jpeg` 는 384×384 결과(≤ 480KB).
    case setGroupPhoto(groupID: String, jpeg: Data)
    /// `team_create` — `requestID` 는 만들기 화면을 연 때의 uuid(두 번 눌러도 그룹은 하나 — 계약 l.407).
    case create(GroupCreateDraft, requestID: String)
    /// `report_target(p_kind, p_reason, p_target_user, p_ref, p_team_id, p_detail)`(계약 §13-6 J).
    case report(GroupReportTarget, ContentReportReason, detail: String?)
}

/// 읽기 한 건(공개 목록 · 링크 미리보기). 11-28 CheckCore 그룹 서비스를 합칠 때 `GroupsStore.readCall` 로 잇는다.
package enum GroupRead: Equatable, Sendable {
    /// `team_public_list(p_query, p_cursor)`.
    case publicList(query: String, cursor: String?)
    /// `team_preview(p_code)` — 로그인 전에도 된다(anon).
    case preview(code: String)
    /// `team_chat_page(p_team_id, p_before)` — 최근 쪽(before nil) 또는 그 글 앞.
    case chatPage(groupID: String, before: Int64?)
    /// 〔1.0.24 · A46〕 `team_chat_items(p_team_id, p_ids)` — 받아 둔 글 다시 읽기(가림 · 반응이 바뀜). id 는 100개까지.
    case chatItems(groupID: String, ids: [Int64])
    /// 〔1.0.25 · 반응〕 `team_chat_reaction_people(p_team_id, p_message_id)` — 칩을 길게 눌렀을 때만.
    case reactionPeople(groupID: String, messageID: Int64)
}

/// 〔1.0.24 · A46〕 가리기 · 다시 보이기 답(`team_chat_hide` 상태값을 화면 말로).
package enum GroupChatHideOutcome: Equatable, Sendable {
    /// 됐다(이미 그 상태였어도) — 지금 가려졌나 · 가린 이(가려졌을 때).
    case done(hidden: Bool, kind: GroupChatHiddenKind?)
    /// 그룹장 · 부그룹장이 아님 · 부그룹장이 그룹장 글.
    case forbidden
    /// 가리기: 운영자가 문제없다고 푼 글.
    case adminDecided
    /// 다시 보이기: 운영자가 가린 글.
    case adminHidden
    /// 그 그룹 글이 아님 · 30일이 지났다.
    case notFound
    case suspended
    /// 서버에 함수가 없다(되돌림) 또는 그룹 모드가 아니다 — 메뉴를 닫는다.
    case unavailable
    case failed
}

/// 〔1.0.24 · F07〕 글이 없는 대화방 가운데 줄(`GroupsStore.roomFirstState`).
package enum GroupRoomFirstState: Equatable, Sendable {
    case loading, failed, empty, shown
}

package enum GroupReadResult: Equatable, Sendable {
    case publicPage(GroupPublicPage)
    case preview(GroupPreviewOutcome)
    /// 오래된 → 새 순 글 · 더 앞 글이 있나.
    case chatPage([GroupChatMessageState], hasMore: Bool)
    /// 〔1.0.24 · A46〕 다시 읽은 글(물은 id 가운데 서버가 돌려준 것) · 물은 id(돌려주지 않은 id = 더는 보이지 않는 글).
    case chatItems([GroupChatMessageState], requested: [Int64])
    /// 〔1.0.25 · 반응〕 누른 사람 묶음(서버 차례 그대로 — 표 차례 · 맨 위 올리기는 스토어).
    case reactionPeople([GroupChatReactionPeopleGroup])
    case failed
}

/// 화면이 서버에 '이것을 다시 읽어 달라'고 부탁하는 것(스토어 → `GroupsSync`). 데모에서는 아무도 받지 않는다.
package enum GroupRefresh: Equatable, Sendable {
    /// 그룹 화면 · 지금 탭 카드 — 현황(근무 중 · 평균 · 멤버) · 이번 주 사람별 순위 · (관리자면) 가입 요청.
    case detail(groupID: String)
    /// 순위 탭 — 그룹 리그(몇 주 전) · 고른 그룹 사람별 순위.
    case rankings
    /// 내 그룹 목록 · 대화방 안 읽음(당겨서 새로 고침).
    case groups
    /// 〔1.0.25 · '@이름'〕 고르기 목록 명단 — 그 그룹 현황(`team_status_board`)만 한 번 읽는다(방에 들어와 처음 '@' 를 칠 때).
    case mentionRoster(groupID: String)
    /// 〔12-06〕 대화방 새 글(앞에서 받은 team_chat 푸시) — 실시간 team_chat 신호와 같은 문: 안 읽은 수 + 보고 있는 방 최근 쪽.
    case chat
    /// 순위 공개 스위치의 지금 값(`my_account.rank` — 설정 화면을 열 때 · 60초 하한).
    case rankSwitches
}

/// 쓰기의 서버 답. `invite` 는 코드 바꾸기, `decision` 은 가입 요청 처리의 답이다.
package enum GroupWriteResult: Equatable, Sendable {
    case ok
    case invite(GroupInviteState)
    case decision(GroupRequestDecision)
    case join(GroupJoinOutcome)
    case create(GroupCreateOutcome)
    /// 대화방 글이 들어갔다(서버 글 id · 시각 · 〔답장〕 답의 원글 요약 — 답장이 아니면 nil).
    case chatSent(messageID: Int64, at: Date?, reply: ChatReplyTo? = nil)
    /// 〔답장 · 계약 §1〕 서버 `reply_unavailable` — 원래 글에 답할 수 없다(글은 들어가지 않았다 · 띠를 거두고 쓴 글은 쓰기 칸으로).
    case replyUnavailable
    /// 〔1.0.24 · A46〕 가리기 · 다시 보이기 답.
    case chatHide(GroupChatHideOutcome)
    /// 〔1.0.27 · A06〕 지우기 답(공용 `ChatUnsendRules.outcome`).
    case chatUnsend(ChatUnsendOutcome)
    /// 〔1.0.25 · 반응〕 반응 답(공용 `ChatReactionRules.outcome`).
    case chatReact(ChatReactionOutcome)
    /// 〔1.0.24〕 그룹 사진 바꾸기 · 지우기 답.
    case groupPhoto(GroupPhotoOutcome)
    /// 대화방 사진을 서버가 받지 않았다(G10 `invalid_photo` 사유 · 올리기 거절) — 띄울 한 줄 · 같은 사진을 새 이름으로 다시 보낼지.
    case photoRefused(notice: String, renewID: Bool)
    /// 〔1.0.25 · '@이름'〕 서버 `too_many_mentions` — 한 글에 부른 사람이 10명을 넘었다(앱이 고르기를 막으니 드물다).
    case mentionsRefused
    /// 신고 하루 상한(서버 10건 · rate_limit)에 걸렸다.
    case limited
    /// 서버가 `invalid` — 대상에 닿을 수 없다(그룹 밖 · 차단 · 정지 등, 계약 §1-4 '지금은 할 수 없어요').
    case invalid
    case failed
}

/// 지금 탭·순위 탭·위젯이 함께 쓰는 '내 그룹'과 '고른 그룹'(1.0.20 B안 보완 (5)). 짝 게이트 2(`groups_ui`)의 정본도 여기 하나다 —
/// 칩 줄 · 그룹/혼자 카드 · 메시지 그룹 절 · 📢 그룹 고르기 · 순위 칩 · 나 탭 '내 그룹' · 초대 링크 · '전체 순위' 스위치가 모두
/// `isVisible` 하나를 읽는다. 켜는 날까지는 false(= 지금 앱과 같은 모습).
///
/// 데이터: 11-28 CheckCore 넘김(`loadMyGroups`·`loadGroupBoard`·`GroupGates`) 뒤에 `apply(…)` 로 채운다. 그 전에는 데모만 채운다.
@MainActor
@Observable
package final class GroupsStore {
    /// 고른 그룹 id 를 두는 키. 위젯이 같은 그룹을 그리도록 App Group 기본값에 둔다(쓰는 곳은 앱 하나).
    package static let selectedKey = "groups.selectedTeamID.v1"

    /// `GroupGates.groupsUI`(로그인 뒤 `app_bootstrap`, 그 전 `client_release.features`). false 면 그룹 입구 여덟을 모두 숨긴다.
    package private(set) var isVisible = false
    /// 처음 든 순서(서버 순서 그대로 — 옮기기 없음, 보완 (5)).
    package private(set) var items: [GroupChipItem] = []
    /// 〔1.0.25 · F05〕 이 로그인에서 내 그룹 목록을 한 번이라도 받았다(빈 목록 포함). 운영자 공지의 그룹 대상 판정이 '아직 모름'과 '든 그룹 없음'을 가른다.
    package private(set) var itemsLoaded = false
    /// 〔1.0.25 · F05〕 운영자 공지 판정용 내 그룹 id(아직 못 받았으면 nil — 그룹 대상 공지는 그리지 않는다).
    package var myGroupIDsForNotice: Set<String>? { itemsLoaded ? Set(items.map(\.id)) : nil }
    package private(set) var cards: [String: GroupCardState] = [:]
    package private(set) var selectedID: String?
    /// 메시지 탭 맨 위 '그룹 대화방' 묶음(마지막 글 시각 순).
    package private(set) var chatRows: [GroupChatRowState] = []
    /// 열린(또는 데모로 채운) 방의 글. 넘김 뒤 `team_chat_page` 가 채운다.
    package internal(set) var roomMessages: [String: [GroupChatMessageState]] = [:]
    @ObservationIgnored private var localMessageSerial: Int64 = -1

    /// 서버 없이 세우는 내 글의 임시 id(음수 — 데모 사진 글).
    func localMessageSerialForPhoto() -> Int64 {
        defer { localMessageSerial -= 1 }
        return localMessageSerial
    }
    /// 보내는 중 · 실패한 내 글(임시 id) → 그 글의 uuid(다시 보내도 같은 값).
    @ObservationIgnored private var clientMessageIDs: [Int64: String] = [:]
    /// 〔1.0.25 · '@이름'〕 보내는 중 글(임시 id)의 `p_mentions` — 다시 보내도 같은 사람을 싣는다.
    @ObservationIgnored private var clientMentions: [Int64: [String]] = [:]
    /// 〔1.0.25 · '@이름'〕 이번 방문에 고르기 명단을 이미 부탁한 방(방을 나가면 · `team` 신호가 오면 지운다 — 다음 '@' 에서 다시 읽는다).
    @ObservationIgnored private var mentionRosterAsked: Set<String> = []
    /// 〔1.0.25 · '@이름'〕 지금 로그인한 계정 id(고르기 목록에서 나를 뺀다). `GroupsSync` 가 잇는다 — nil 이면 데모(뺄 사람 없음).
    @ObservationIgnored package var currentUserID: () -> String? = { nil }
    /// 그룹 라우트가 남긴 열 화면(`openRoute`). 그룹 화면 · 내 그룹 시트가 `consumeRoutePanel()` 로 꺼낸다.
    package private(set) var routePanel: GroupRoutePanel?
    /// 라우트가 고르라고 했는데 아직 목록에 없는 그룹(방금 승인된 그룹 — 다음 `apply` 가 고른다).
    @ObservationIgnored private var pendingSelectID: String?

    // 그룹 화면 · 설정 · 초대 · 내 그룹(명세 3·4·5·8·9). 넘김 뒤 team_mine · team_status_board · team_requests 가 채운다.
    /// 그룹 id → 화면 상태(카드에 없는 것만).
    package private(set) var homes: [String: GroupHomeState] = [:]
    /// 〔1.0.23 · 사람 프로필〕 받아 둔 그룹 현황(`team_status_board` — `GroupsSync.applyDetail` · 데모가 `applyBoard` 로 넣는다).
    /// 프로필만 읽는다(사진 · 캐릭터 · 상태 메시지 · 근무 칸). 내가 든 그룹 것뿐이라 보이는 범위가 넓어지지 않는다.
    /// 비우는 자리 셋: 목록에서 빠짐(`apply(items:cards:)` — 켜기 되돌림의 빈 목록 포함) · 나감 · 해산(`removeGroup`) · 로그아웃(`reset`).
    package private(set) var boards: [String: GroupBoard] = [:]
    /// 〔1.0.23 · 덧붙임 2절〕 그 현황을 받은 시각(앱 시계 — 서버 `now` 가 아니다: 기기 시계가 어긋나도 '받은 뒤 흐른 시간'이 맞게).
    /// 프로필은 60초보다 오래됐으면 다시 받는다(낡은 보드에 흐른 시간을 더해 근무를 부풀리지 않게).
    package private(set) var boardFetchedAt: [String: Date] = [:]
    /// 현황 받기가 떠 있는 그룹(겹쳐 부르지 않는다 · 받는 동안 이전 값을 그대로 둔다).
    package private(set) var boardFetching: Set<String> = []
    /// 그룹 → 마지막 현황 받기가 실패한 시각(성공하면 지운다). 프로필은 **연 뒤의 실패만** 센다(덧붙임 7 · 그 전 깃발은 세지 않는다).
    package private(set) var boardFailedAt: [String: Date] = [:]
    /// 내가 보내 승인을 기다리는 요청(`team_mine.requests_out`).
    package private(set) var outgoingRequests: [GroupOutgoingRequestState] = []
    /// 한 사람이 들 수 있는 그룹 수(`limits.teams_max` — GR-01).
    package private(set) var teamsMax = 5
    package private(set) var createAbility: GroupCreateAbility = .allowed
    /// 그룹 화면들이 함께 띄우는 짧은 안내(나가기 · 저장 실패 · 승인 …). 띄운 쪽이 2초 뒤 지운다.
    package var toast: String?
    /// 〔1.0.24 · B43〕 내 그룹이 목록에서 빠졌다 — 내보내짐 '‘주말 스터디’ 그룹에서 나가게 됐어요' · 해산 '… 그룹이 해산됐어요'.
    /// 그룹 화면 안내(`toast`)와 따로 둔다: 그룹 화면은 그 순간 닫히므로 탭 막대 위 덮개(`GroupDepartureNoticeOverlay`)가 어느 화면에서든 한 번 그린다.
    package var departureNotice: String?
    /// 〔1.0.24 · B43〕 내가 이 기기에서 나가기 · 해산한 그룹 — 목록에서 빠져도 위 한 줄을 띄우지 않는다(`leftToast` · `disbandedToast` 가 이미 말했다).
    @ObservationIgnored private var selfDepartedIDs: Set<String> = []

    /// 〔1.0.24 · B43〕 목록에서 빠진 그룹이 내가 이 기기에서 나간 · 해산한 것이면 true(한 번 쓰면 지운다 — 다시 들었다 빠지면 그때는 남의 일이다).
    package func consumeSelfDeparture(_ groupID: String) -> Bool {
        selfDepartedIDs.remove(groupID) != nil
    }
    /// 쓰기 → 서버. 11-28 CheckCore 그룹 서비스를 합칠 때 앱 모델이 잇는다. nil 이면 데모 — 서버 없이 바로 성공으로 본다
    /// (켜는 날 문 `groups_ui` 는 넘김 전엔 닫혀 있어 운영 앱이 이 갈래를 타지 않는다).
    @ObservationIgnored package var writeCall: ((GroupWrite) async -> GroupWriteResult)?
    /// 읽기 → 서버(공개 목록 · 링크 미리보기). nil 이면 그 입구(공개 그룹 찾기 · 링크 미리보기)를 숨긴다 — 명세 7-1 '함수 없음'.
    @ObservationIgnored package var readCall: ((GroupRead) async -> GroupReadResult)?
    /// 화면의 '다시 읽어 달라' 부탁(`GroupRefresh`)을 받는 곳 — `GroupsSync`. nil = 데모(부탁을 버린다).
    @ObservationIgnored package var refreshCall: ((GroupRefresh) -> Void)?
    /// 앞 글이 더 있는 방(위로 올리면 더 읽는다).
    package private(set) var roomHasMore: Set<String> = []
    /// 〔1.0.23 · `ChatAutoLoadRules`〕 앞 글을 받는 중인 방(한 방에 한 번만 — 같은 구간을 두 번 부르지 않는다).
    package private(set) var roomOlderLoading: Set<String> = []
    /// 앞 글 받기가 실패한 방 — 저절로 다시 부르지 않는다(맨 위 [다시 시도]를 사람이 누를 때만).
    package private(set) var roomOlderFailed: Set<String> = []
    /// 〔1.0.24 · F07〕 첫 쪽(최근 글)을 아직 한 번도 못 받았는데 받기가 실패한 방 — '아직 글이 없어요' 대신 실패 줄 + [다시 시도].
    /// 한 번이라도 받은 방은 넣지 않는다(받아 둔 글을 그대로 보인다).
    package private(set) var roomFirstFailed: Set<String> = []
    // 대화방 사진(MS-02 · 명세 쓰기 칸 — `GroupChatPhotos.swift`).
    /// 사진 그림 캐시(메모리만 · 경로가 열쇠 · 계정이 바뀌면 비움 — 1:1 사진과 같은 부품).
    @ObservationIgnored package let photoImages = MessagesPhotoImageCache()
    /// 그림 받기(`fetchGroupChatPhotoData`). nil = 데모(받지 않는다 — 자리표).
    @ObservationIgnored package var photoFetch: (@MainActor (String) async throws -> Data)?
    /// 이 기기 계정(사진 캐시 주인 · 올릴 경로의 둘째 폴더).
    @ObservationIgnored package var photoOwner: String?
    /// 고른 사진(미리 보기 · 보내기 전). 방마다 하나가 아니라 앱에 하나 — 방을 나가면 버린다.
    package internal(set) var photoDraft: GroupChatPhotoDraft?
    package internal(set) var photoPreparing = false
    package internal(set) var isSendingPhoto = false
    @ObservationIgnored var photoPrepareToken = 0
    /// 신고 함수가 있나(`report_target` — 없으면 깃발 · 신고 단추를 숨긴다, 명세 7-3).
    package var canReport = false
    /// 〔1.0.24 · 대표 #d_CJxxRfAyalfw〕 그룹 대화방 말풍선 꾸밈 폭. **이번 실행에 받은 이 계정의 `app_bootstrap`** 이 group ∧ `chat_group_format == true`
    /// 일 때만 `.full`(굵게 · 제목) — 디스크에 두지 않는다(지난 실행의 '켬'이 남지 않게). 읽기 실패는 값을 건드리지 않는다(켬 유지) · 로그아웃이면 `reset()` 이
    /// 링크만으로. 계약 `.claude/chat-asks-1206/server/MARKDOWN-SWITCH-contract.md` · 안드로이드 판 13(5eea33ff)과 같은 표.
    package var chatFormat: ChatMarkdownFormat = .linksOnly
    /// 그룹 대화방 문(`mode == group ∧ groups_ui ∧ team_chat` — 안드로이드 판 10 과 같은 판정). 열려야 나 탭 설정에 '그룹 대화방' 알림 줄이 선다.
    package var teamChatOpen = false
    /// 확성기를 그룹 단위로 다루는가(group 모드 + 그룹 화면 문 — 맥 `megaphoneUsesGroups` 와 같은 술어). 메시지 탭 확성기 작성 · 지난 확성기가 읽는다.
    package var megaphoneByGroup = false
    /// 〔1.0.25 · B02〕 그룹 문(group 모드 ∧ 그룹 화면) — 열려야 나 탭 설정에 '가입 요청' · '가입 결과' 알림 줄이 선다(그 알림은 group 모드에서만 온다).
    package var joinPushOpen = false
    /// 〔1.0.24 · A46〕 대화방 [가리기] 문 — 대화방 문 ∧ `features.team_chat_hide`(이번 실행의 부트). 누구에게 보일지는 `GroupsRules.canHideMessage`.
    package var chatHideOpen = false
    /// 〔1.0.24 · A46〕 서버가 `team_chat_hide` 를 모른다(404 — 되돌림) · 그룹 모드가 아니라고 했다 — 이번 로그인 동안 메뉴를 닫는다.
    package private(set) var chatHideClosed = false
    /// 〔1.0.24 · A46〕 가리기 · 다시 보이기가 날아가는 글(같은 글을 겹쳐 보내지 않는다).
    package private(set) var hidingMessageIDs: Set<Int64> = []
    /// 메뉴를 세울지 — 문이 열렸고 닫히지 않았다.
    package var hideMenuOpen: Bool { chatHideOpen && !chatHideClosed }
    /// 〔1.0.27 · A06〕 [지우기] 문 — 대화방 문 ∧ `features.chat_unsend`(이번 실행의 부트 · group 모드). 꺼져 있어도 지운 글 자리표는 그린다.
    package var chatUnsendOpen = false
    /// 〔1.0.27 · A06〕 서버가 지우기를 모른다(함수 없음 · not_enabled) — 이번 로그인 동안 [지우기]를 닫는다.
    package private(set) var chatUnsendClosed = false
    /// 〔1.0.27 · A06〕 지우기가 날아가는 글(겹쳐 보내지 않는다).
    package private(set) var unsendingMessageIDs: Set<Int64> = []
    /// 〔답장 · 대표 #d_dOJcVk1DWG3P〕 [답장] 문 — 대화방 문 ∧ `features.chat_reply`(이번 실행의 부트 · group 모드). 꺼져도 받은 답장은 그린다.
    package var chatReplyOpen = false
    /// 〔답장〕 방마다 쓰기 칸 위 띠(원글 요약). 보내면 내려가고 · ✕ 면 내려간다(쓰던 글은 그대로). 로그아웃이면 비운다(`GroupChatReply.swift`).
    package internal(set) var replyDrafts: [String: ChatReplyTo] = [:]
    /// 〔답장〕 [답장]을 누를 때마다 오른다 — 쓰기 칸이 이 값을 보고 커서를 둔다.
    package internal(set) var replyFocusSerial = 0
    /// 〔답장〕 보내는 중 · 실패한 글(임시 id)의 원글 — 다시 보내도 같은 원글에 답한다.
    @ObservationIgnored var clientReplies: [Int64: ChatReplyTo] = [:]
    /// [지우기]를 세울지 — 문이 열렸고 닫히지 않았다.
    package var unsendMenuOpen: Bool { chatUnsendOpen && !chatUnsendClosed }
    /// 〔1.0.25 · 반응〕 반응 문 — 대화방 문 ∧ `features.chat_reactions`(이번 실행의 부트 · group 모드). 꺼져 있어도 칩은 그린다(누르기만 없음).
    package var chatReactionsOpen = false
    /// 〔1.0.25 · 반응〕 서버가 반응을 모른다(함수 없음 · not_enabled) — 이번 로그인 동안 입구를 닫는다.
    package private(set) var chatReactionsClosed = false
    /// 〔1.0.25 · 반응〕 반응 왕복이 날아가는 글(한 글에 하나 — 그동안 그 글의 칩 · 고르개 잠금 · 늦게 온 다시 읽기가 덮지 않음).
    package private(set) var reactingMessageIDs: Set<Int64> = []
    /// 〔1.0.25 · 반응〕 반응 시계 — 글의 칩에 손댈 때(누름 · 답의 칩을 적음) 오른다. 다시 읽기(첫 쪽 · `team_chat_items`)는 떠날 때 값을 들고 가,
    /// 그 뒤에 손댄 글의 칩은 덮지 않는다(누르는 동안 떠난 읽기가 답보다 늦게 와도 방금 단 칩을 지우지 않게 — 맥 0.4.6 `touchGroupChatReaction`).
    @ObservationIgnored private var reactionClock = 0
    @ObservationIgnored private var reactionTouched: [Int64: Int] = [:]
    /// 반응 입구(칩 누르기 · 고르개 · 누른 사람)를 세울지.
    package var reactOpen: Bool { chatReactionsOpen && !chatReactionsClosed }
    /// 〔1.0.25 · GGL §1〕 그룹 설정 '막은 게임' 칸의 문 — `features.team_game_blocks`(group 모드에서만 참 · 이번 실행의 부트). 꺼짐이면 칸이 없어 서버를 부르지 않는다.
    package var gameBlocksOpen = false
    /// 〔GGL〕 '막은 게임'을 저장하는 중인 그룹(단추를 끄고 겹쳐 보내지 않는다).
    package private(set) var gameBlocksSavingIDs: Set<String> = []
    /// 〔1.0.24 · 그룹 사진 바꾸기〕 바꾸기 입구 · 신고의 [그룹 사진] 문(`groups_ui ∧ features.team_photo` — 이번 실행의 부트). 보기에는 문이 없다.
    /// 서버가 함수를 모르거나 `not_enabled` 면 이번 로그인 동안 닫는다(입구 숨김).
    package var teamPhotoOpen = false
    /// 올리는 중인 그룹(단추를 끄고 진행 글을 보인다 · 겹쳐 보내지 않는다). 〔1.0.25 · 만들 때 사진 필수 §4〕 지우기는 없어졌다.
    package private(set) var photoUploadingIDs: Set<String> = []
    /// 〔1.0.25 · 그룹 만들 때 사진 필수 §2〕 만든 직후 못 올린 사진(그룹 id → 384 JPEG) — 앱이 켜진 동안만 든다(다시 켜면 띠는 '사진 없음').
    /// 그룹 화면 띠 [다시 올리기]가 고르기 없이 이것을 올린다. 사진이 생기면 지운다.
    package private(set) var heldCreatePhotos: [String: Data] = [:]

    // 공개 그룹 찾기(명세 7-1).
    package private(set) var publicRows: [GroupPublicRowState] = []
    package private(set) var publicQuery = ""
    package private(set) var publicNext: String?
    package private(set) var publicLoading = false
    package private(set) var publicFailed = false
    /// 한 번이라도 목록을 받았나(빈 글 '아직 공개 그룹이 없어요'를 불러오는 중과 가르려고).
    package private(set) var publicLoaded = false
    /// 방금 만든 그룹(초대 시트 위 루비 안내 한 줄 — 명세 6 결과 ◇).
    package private(set) var justCreatedGroupID: String?

    // 순위 탭(B안 ⑦ · 명세 12). 넘김 뒤 team_league · team_person_ranking · token_usage_board/minigame_*(p_scope) 가 채운다.
    /// 순위 탭에서 [전체]를 골랐는가. 순위 탭에서만 기억한다(지금 탭·위젯은 고른 그룹 그대로).
    package static let rankingsAllKey = "groups.rankingsAll.v1"
    /// 몇 주 전까지 넘겨 볼 수 있나(이번 주 + 지난 6주 — 계약 l.219).
    package static let maxWeeksBack = 6
    package private(set) var rankingsShowsAll = false
    /// 그룹 리그 — 몇 주 전(0 = 이번 주) → 줄. 리그에 안 나가는 내 그룹(자물쇠 줄)도 함께 든다.
    package private(set) var leagueByWeek: [Int: [GroupLeagueRowState]] = [:]
    package private(set) var leagueWeeksAgo = 0
    /// 그룹 × 근무 — "그룹 id#몇 주 전" → 사람별 줄.
    package private(set) var personRanking: [String: [GroupPersonRankRowState]] = [:]
    package private(set) var personWeeksAgo = 0
    // 순위 공개 스위치(명세 12-4 · RK-02 · 계약 §13-7 `my_account.rank` · `set_rank_visibility`) — `GroupsRankSwitches.swift`.
    /// 전체 순위 문(`mode == group ∧ global_rank`). 닫히면 '전체 순위 공개' 줄 · 순위 탭 [켜기] 카드가 서지 않는다.
    package var globalRankOpen = false
    /// 스위치 여섯의 지금 값. nil = 아직 모름(줄은 끈 채 잠근다 — 지어내지 않는다).
    package internal(set) var rankSwitches: RankVisibility?
    /// 서버에 `my_account`(또는 그 `rank` 칸) · `set_rank_visibility` 가 없다 — 전체 · 대결 줄을 숨긴다.
    package internal(set) var rankSwitchesUnavailable = false
    package internal(set) var rankSwitchesLoadFailed = false
    /// 저장 중인 칸("token.global" 꼴) — 그 스위치를 잠근다.
    package internal(set) var savingRankSwitches: Set<String> = []
    /// 저장 실패 한 줄(설정 화면 순위 공개 절 아래).
    package var rankNotice: String?
    /// 스위치 한 칸 저장 → 서버(`GroupsSync`). nil = 데모(로컬로만 바꾼다).
    @ObservationIgnored package var rankCall: ((RankBoardKind, RankScope, Bool) async -> GroupRankSaveResult)?

    // 나이 · 약관 한 번 확인(SF-09 · `GroupConsent.swift`). nil = 띄울 것 없음.
    package internal(set) var consent: GroupConsentState?
    /// 확인 화면이 지금 서 있다(한번 서면 판이 시작돼도 내리지 않는다 — `GroupConsentRules.shouldPresent`).
    package var consentOnScreen = false
    /// `confirm_age(p_terms_version)` → 성공 여부. 11-28 CheckCore 그룹 서비스를 합칠 때 앱 모델이 잇는다(그 전엔 데모만).
    @ObservationIgnored package var consentConfirmCall: ((String) async -> Bool)?

    @ObservationIgnored private let defaults: UserDefaults?

    package init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        rankingsShowsAll = defaults?.bool(forKey: Self.rankingsAllKey) ?? false
    }

    /// 고른 그룹의 카드. 그룹이 0개면 nil(→ '혼자서도 돼요' 카드).
    package var selectedCard: GroupCardState? {
        guard let id = selectedID else { return nil }
        return cards[id]
    }

    package var hasGroups: Bool { !items.isEmpty }

    /// 메시지 탭·앱 아이콘 배지에 더할 대화방 안 읽음(알림 끈 방 제외). 숨김이면 0.
    package var chatBadge: Int { isVisible ? GroupsRules.chatBadge(items, notifyMuted: notifyMutedIDs) : 0 }

    /// '이 그룹 알림 끄기'를 켠 그룹(대화방도 배지 합계에서 빠진다 — 보완 (7)).
    package var notifyMutedIDs: Set<String> { Set(homes.values.filter(\.prefs.notifyMuted).map(\.groupID)) }

    /// 메시지 탭 부제에 더할 대화방 안 읽음(알림 끈 방 포함). 숨김이면 0.
    package var chatUnreadAll: Int { isVisible ? GroupsRules.chatUnreadAll(items) : 0 }

    /// 메시지 탭에 '그룹 대화방' 묶음이 서는가(문이 열렸고 방이 하나라도 있다). 묶음·'1:1 대화' 머리·맨 위 [모두 읽음]이 같이 본다.
    package var showsChatSection: Bool { isVisible && !chatRows.isEmpty }

    /// 〔1.0.22〕 [모두 읽음]의 대화방 몫 — 화면 수를 곧바로 0 으로 두고, **안 읽은 방마다 서버에도** '마지막 글까지 읽음'을 보낸다
    /// (`team_chat_mark_read` · 안드로이드 `TeamChatStore.markAllRoomsRead` 와 같은 규칙). 전에는 화면만 0 이라 다시 열면 안 읽은 수가 돌아왔다.
    /// 마지막 글 id = 안 읽은 수 응답의 `last.message_id` 와 이 방에서 받아 둔 글 가운데 큰 쪽.
    /// 한 방이라도 실패했거나 id 를 몰라 못 보냈으면 안 읽은 수를 서버에서 다시 읽는다(화면이 서버와 어긋난 채 남지 않게).
    /// 서버 쪽이 끝나기를 기다릴 수 있게 그 일을 돌려준다(시험 · 부르는 쪽은 기다리지 않아도 된다).
    @discardableResult
    package func markAllChatsRead() -> Task<Void, Never>? {
        var targets: [(groupID: String, upTo: Int64)] = []
        var unknown = false
        for row in chatRows where row.unread > 0 {
            let loaded = roomMessages[row.id]?.map(\.id).filter { $0 > 0 }.max()
            if let upTo = [row.lastMessageID, loaded].compactMap({ $0 }).max() {
                targets.append((row.id, upTo))
            } else {
                unknown = true
            }
        }
        markAllChatsReadLocal()
        guard let writeCall, !targets.isEmpty || unknown else { return nil }
        let refresh = refreshCall
        return Task {
            var failed = unknown
            for target in targets {
                let result = await writeCall(.chatMarkRead(groupID: target.groupID, upTo: target.upTo))
                if result != .ok { failed = true }
            }
            if failed { refresh?(.groups) }
        }
    }

    /// [모두 읽음]의 화면 몫 — 모든 방의 안 읽은 수를 0 으로(서버는 `markAllChatsRead` 가 보낸다).
    package func markAllChatsReadLocal() {
        for index in chatRows.indices { chatRows[index].unread = 0; chatRows[index].mentionsUnread = false }
        for index in items.indices { items[index].chatUnread = 0 }
        for key in Array(cards.keys) { cards[key]?.chatUnread = 0 }
    }

    package func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible
    }

    /// 서버(또는 데모)에서 받은 목록을 넣는다. 고른 그룹은 저장한 값이 목록에 있으면 지키고, 없으면 처음 든 그룹으로.
    package func apply(items: [GroupChipItem], cards: [GroupCardState]) {
        self.items = items
        if !itemsLoaded { itemsLoaded = true }
        self.cards = Dictionary(cards.map { ($0.groupID, $0) }, uniquingKeysWith: { _, new in new })
        let ids = Set(items.map(\.id))
        homes = homes.filter { ids.contains($0.key) }
        boards = boards.filter { ids.contains($0.key) }
        boardFetchedAt = boardFetchedAt.filter { ids.contains($0.key) }
        boardFailedAt = boardFailedAt.filter { ids.contains($0.key) }
        boardFetching = boardFetching.filter { ids.contains($0) }
        // 승인 푸시로 연 그룹이 이제 목록에 들어왔으면 그 그룹을 고른다(한 번만).
        let wanted = pendingSelectID.flatMap { id in items.contains(where: { $0.id == id }) ? id : nil }
        if wanted != nil { pendingSelectID = nil }
        let resolved = GroupsRules.resolvedSelection(saved: wanted ?? selectedID ?? defaults?.string(forKey: Self.selectedKey), items: items)
        setSelected(resolved)
    }

    /// 지금 탭이 꺼낸 그룹 라우트(`.myGroups` · `.group` · `.groupRequests`)를 고른 그룹 · 열 화면으로 옮긴다. 다른 라우트면 false.
    /// 문이 닫혀 있으면 여기 오지 않는다 — 라우터가 이미 `.now` 로 접었다(`MobileRouteRules.resolve`).
    @discardableResult
    package func openRoute(_ route: AingRoute) -> Bool {
        switch route {
        case .myGroups:
            routePanel = .myGroups
        case .group(let id):
            selectOrRemember(id)
            routePanel = .home(groupID: id)
        case .groupRequests(let id):
            selectOrRemember(id)
            routePanel = .requests(groupID: id)
        default:
            return false
        }
        return true
    }

    /// 열 화면을 꺼낸다(꺼내면 비운다 — 같은 푸시로 두 번 열지 않는다).
    package func consumeRoutePanel() -> GroupRoutePanel? {
        defer { routePanel = nil }
        return routePanel
    }

    private func selectOrRemember(_ id: String) {
        if items.contains(where: { $0.id == id }) {
            setSelected(id)
            pendingSelectID = nil
        } else {
            pendingSelectID = id
        }
    }

    /// 대화방 목록·글을 넣는다(넘김 뒤 `team_chat_unread`·`team_chat_page`, 그 전엔 데모).
    package func applyChat(rows: [GroupChatRowState], messages: [String: [GroupChatMessageState]] = [:]) {
        chatRows = GroupsRules.sortedChatRows(rows)
        for (room, list) in messages { roomMessages[room] = list.sorted { $0.sentAt < $1.sentAt } }
        syncMutedFromRows()
    }

    package func chatRow(_ groupID: String) -> GroupChatRowState? { chatRows.first { $0.id == groupID } }

    /// 대화방 머리의 종 — '이 방 알림 끄기'를 뒤집고 새 값을 돌려준다. 서버(`team_set_my_prefs` chat_muted)는 넘김 뒤 잇는다.
    @discardableResult
    package func toggleRoomMute(_ groupID: String) -> Bool? {
        guard let index = chatRows.firstIndex(where: { $0.id == groupID }) else { return nil }
        chatRows[index].muted.toggle()
        syncMutedFromRows()
        let muted = chatRows[index].muted
        if let writeCall {
            Task { @MainActor [weak self] in
                guard await writeCall(.setSwitch(groupID: groupID, .chatMuted, muted)) != .ok, let self,
                      let i = self.chatRows.firstIndex(where: { $0.id == groupID }), self.chatRows[i].muted == muted else { return }
                // 저장 실패 — 종을 원래대로(명세 4-1 저장 실패 규칙과 같다).
                self.chatRows[i].muted = !muted
                self.syncMutedFromRows()
                self.toast = GroupsText.saveFailed
            }
        }
        return muted
    }

    /// 쓰기 칸의 [보내기]. 앞뒤 공백을 걷고 비었거나 200자를 넘으면 보내지 않는다(false). 보낸 글은 '보내는 중'으로 먼저 선다.
    @discardableResult
    package func sendLocal(_ groupID: String, text raw: String, now: Date) -> Bool {
        localSend(groupID, text: raw, now: now) != nil
    }

    /// '보내는 중' 줄을 세우고 그 줄의 임시 id(음수)를 돌려준다. 보낼 수 없는 글이면 nil.
    /// 〔답장〕 띠가 걸려 있으면(문 열림) 그 원글을 줄에 싣고 띠를 내린다 — 보내는 중 말풍선도 안 B 모양으로 선다.
    private func localSend(_ groupID: String, text raw: String, now: Date) -> Int64? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= GroupsText.messageLimit, chatRow(groupID) != nil else { return nil }
        let id = localMessageSerial
        let reply = takeReplyDraft(groupID)
        let message = GroupChatMessageState(id: id, isMine: true, senderName: nil, kind: .text(text), sentAt: now, isPending: true, reply: reply)
        localMessageSerial -= 1
        roomMessages[groupID, default: []].append(message)
        clientMessageIDs[id] = UUID().uuidString.lowercased()
        if let reply { clientReplies[id] = reply }
        return id
    }

    /// 쓰기 칸 [보내기] — 줄을 먼저 세우고 서버에 보낸다. 들어가면 서버 id · 시각으로 바꾸고, 실패면 느낌표 · [다시 보내기].
    /// 〔1.0.25 · '@이름'〕 `mentions` = 쓰기 칸에서 고른 사람 — 보낼 글에 `@별명` 이 남은 사람만 `p_mentions` 로 싣는다(손으로 친 이름은 글자로만).
    /// false = 보내지 않았다(빈 글 · 너무 긴 글 · 서버 `too_many_mentions`) — 쓰기 칸이 글과 고른 사람을 되돌린다.
    @discardableResult
    package func send(_ groupID: String, text raw: String, mentions picked: [GroupChatPickedMention] = [], now: Date) async -> Bool {
        guard let localID = localSend(groupID, text: raw, now: now) else { return false }
        let body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let mentions = GroupChatMentionRules.mentionsToSend(body, picked: picked)
        if !mentions.isEmpty { clientMentions[localID] = mentions }
        return await deliver(groupID, localID: localID)
    }

    /// 〔1.0.22 · 대표 #d_BsLT4asPOLPq〕 아잉이 이모티콘 한 통 — 본문은 토큰 글자(`[아잉:기쁨]`, 1:1 과 같은 전선 · 서버 그대로).
    /// '보내는 중' 줄을 **바로** 세우고(시트가 곧장 닫히게) 서버 왕복은 뒤에서 한다. 실패면 글과 같은 느낌표 · [다시 보내기].
    /// 쓰기 칸 초안은 읽지도 쓰지도 않는다(맥에서 났던 '이모티콘을 보내면 쓰던 글이 사라짐'을 막는 1:1 규칙과 같음).
    @discardableResult
    package func sendSticker(_ groupID: String, _ sticker: AingSticker, now: Date) -> Bool {
        guard let localID = localSend(groupID, text: sticker.token, now: now) else { return false }
        Task { await deliver(groupID, localID: localID) }
        return true
    }

    /// 실패한 글을 같은 uuid 로 다시 보낸다(서버가 한 번만 넣는다).
    package func resend(_ groupID: String, localID: Int64) async {
        guard let index = roomMessages[groupID]?.firstIndex(where: { $0.id == localID && $0.sendFailed }) else { return }
        roomMessages[groupID]?[index].sendFailed = false
        roomMessages[groupID]?[index].isPending = true
        await deliver(groupID, localID: localID)
    }

    /// false = 서버가 글을 되돌려 보냈다(`too_many_mentions` — '보내는 중' 줄을 걷었다).
    @discardableResult
    private func deliver(_ groupID: String, localID: Int64) async -> Bool {
        guard let message = roomMessages[groupID]?.first(where: { $0.id == localID }), case .text(let body) = message.kind else { return true }
        let clientID = clientMessageIDs[localID] ?? UUID().uuidString.lowercased()
        clientMessageIDs[localID] = clientID
        let mentions = clientMentions[localID] ?? []
        let reply = clientReplies[localID]
        let result: GroupWriteResult = await writeCall?(.chatSend(groupID: groupID, body: body, clientMessageID: clientID, mentions: mentions,
                                                                 replyTo: reply?.groupMessageID)) ?? .ok
        guard let index = roomMessages[groupID]?.firstIndex(where: { $0.id == localID }) else { return true }
        switch result {
        case .replyUnavailable:
            // 〔답장 · 계약 §1〕 원래 글에 답할 수 없다 — 글은 들어가지 않았다. 줄을 걷고 한 줄 · 글 · 고른 사람은 쓰기 칸으로(부르는 쪽이 되돌림).
            // 띠는 이미 내려갔다(다시 보내면 보통 글로 간다).
            roomMessages[groupID]?.remove(at: index)
            clientMessageIDs[localID] = nil
            clientMentions[localID] = nil
            clientReplies[localID] = nil
            toast = ChatReplyText.unavailable
            return false
        case .mentionsRefused:
            // 〔1.0.25〕 글 · 고른 사람은 쓰기 칸으로 돌아간다(부르는 쪽이 되돌림) — 줄은 걷고 한 줄 안내.
            roomMessages[groupID]?.remove(at: index)
            clientMessageIDs[localID] = nil
            clientMentions[localID] = nil
            toast = GroupChatMentionText.tooMany
            return false
        case .chatSent(let serverID, let at, let serverReply):
            var sent = message
            sent.isPending = false
            sent.sendFailed = false
            if let at { sent.sentAt = at }
            // 〔답장〕 서버가 준 원글 요약이 이긴다(없으면 — 옛 서버 · 데모 — 보낼 때 쥔 요약).
            roomMessages[groupID]?[index] = GroupChatMessageState(id: serverID, isMine: true, senderName: nil, kind: sent.kind,
                                                                 sentAt: sent.sentAt, reply: serverReply ?? message.reply)
            clientMessageIDs[localID] = nil
            clientMentions[localID] = nil
            clientReplies[localID] = nil
            // 신호로 같은 글이 먼저 와 있었으면 하나만 남긴다.
            if let list = roomMessages[groupID] {
                var seen = Set<Int64>()
                roomMessages[groupID] = list.filter { seen.insert($0.id).inserted }
            }
        case .ok:
            roomMessages[groupID]?[index].isPending = false  // 데모(서버 없음)
        default:
            roomMessages[groupID]?[index].isPending = false
            roomMessages[groupID]?[index].sendFailed = true
        }
        return true
    }

    // MARK: 〔1.0.25 · '@이름'〕 고르기 목록

    /// 쓰기 칸 고르기 목록(계약 §5): 이 그룹 현황(`team_status_board`)의 그룹원 가운데 나 · `excluded`(내가 차단한 사람) · 별명 없는 사람을 빼고
    /// 검색어를 품은 사람(앞이 맞는 사람 먼저 — 공용 `GroupChatMentionRules.candidates`). 현황을 아직 못 받았으면 빈 목록.
    package func mentionCandidates(_ groupID: String, query: String, excluded: Set<String>) -> [GroupChatMentionCandidate] {
        GroupChatMentionRules.candidates(boards[groupID]?.members ?? [], me: currentUserID(), excluded: excluded, query: query)
    }

    /// 방에 들어와 처음 '@' 를 쳤다 — 이번 방문에 한 번만 명단을 새로 읽는다(그 사이 별명이 바뀌었을 수 있다). 받아 둔 현황은 그동안 그대로 쓴다.
    package func mentionRosterWanted(_ groupID: String) {
        guard mentionRosterAsked.insert(groupID).inserted else { return }
        refreshCall?(.mentionRoster(groupID: groupID))
    }

    /// 방을 나갔다 — 다음 방문의 첫 '@' 에서 명단을 다시 읽는다.
    package func mentionRoomLeft(_ groupID: String) {
        mentionRosterAsked.remove(groupID)
    }

    /// 실시간 `team` 신호(들어옴 · 나감 · 역할) — 다음 '@' 에서 명단을 다시 읽는다.
    package func mentionRostersMayHaveChanged() {
        mentionRosterAsked.removeAll()
    }

    /// 서버에서 받은 대화방 글 한 쪽. 아직 안 닿은 내 글(음수 id)은 늘 뒤에 남긴다.
    /// - 앞 쪽(위로 올려 더 읽기 · `older`): 앞에 붙인다(겹친 id 는 버림). '더 있음'은 이 쪽이 정한다.
    /// - 최근 쪽(방 열기 · 새 글 신호): 〔1.0.23〕 최근 쪽이 지금 가진 글과 **이어지면**(가진 글의 가장 새 id ≥ 최근 쪽의 가장 옛 id)
    ///   그보다 옛 글은 그대로 두고 겹친 구간만 서버 것으로 바꾼다 — 위로 올려 읽던 앞 글이 새 글 한 통에 사라져 자리가 튀지 않게.
    ///   이어지지 않으면(그 사이 한 쪽보다 많은 새 글) 예전처럼 최근 쪽으로 바꾼다. 옛 글을 남겼으면 '더 있음'은 앞 쪽이 정한 값 그대로다.
    /// `readStartedAt` = 그 읽기가 떠날 때의 반응 시계(nil = 지금) — 그 뒤에 반응에 손댄 글은 지금 칩을 지킨다.
    package func applyRoomPage(_ groupID: String, messages: [GroupChatMessageState], hasMore: Bool, older: Bool, readStartedAt: Int? = nil) {
        let current = roomMessages[groupID] ?? []
        let incoming = messages.sorted { $0.id < $1.id }
        if older {
            let seen = Set(current.map(\.id))
            roomMessages[groupID] = incoming.filter { !seen.contains($0.id) } + current
            if hasMore { roomHasMore.insert(groupID) } else { roomHasMore.remove(groupID) }
            return
        }
        let pending = current.filter { $0.id < 0 }
        let kept = GroupsRules.olderKeptOnRefresh(current: current, incoming: incoming)
        roomMessages[groupID] = kept + keepingFreshReactions(incoming, current: current, readStartedAt: readStartedAt ?? reactionClock) + pending
        guard kept.isEmpty else { return }
        if hasMore { roomHasMore.insert(groupID) } else { roomHasMore.remove(groupID) }
    }

    /// 〔1.0.23〕 대화방 맨 위 줄 — 1:1 과 같은 부품 · 같은 글(`MessagesOlderRow`). nil = 줄 없음(데모 · 아직 방을 못 읽음).
    /// `.button` 은 '쉬는 중'(화면은 아무것도 안 그리고, 위로 올리면 저절로 부른다).
    package func olderRowState(_ groupID: String) -> MessagesOlderRowState? {
        guard readCall != nil, roomMessages[groupID] != nil else { return nil }
        if roomOlderLoading.contains(groupID) { return .loading }
        if roomOlderFailed.contains(groupID) { return .failed }
        return roomHasMore.contains(groupID) ? .button : .end
    }

    /// 〔1.0.23〕 저절로 앞 글을 부를 수 있는 방인가(서버 읽기가 있고 · 더 있고 · 받는 중도 실패도 아님).
    package func canAutoLoadOlder(_ groupID: String) -> Bool {
        readCall != nil && roomHasMore.contains(groupID) && !roomOlderLoading.contains(groupID) && !roomOlderFailed.contains(groupID)
    }

    /// 방을 열었거나 새 글을 받았다 — 서버 글 가운데 가장 새 id 까지 읽음으로(안 읽은 수 0, 서버 `team_chat_mark_read`).
    package func markRoomRead(_ groupID: String) {
        guard let upTo = roomMessages[groupID]?.map(\.id).filter({ $0 > 0 }).max() else { return }
        if let index = chatRows.firstIndex(where: { $0.id == groupID }) { chatRows[index].unread = 0; chatRows[index].mentionsUnread = false }
        if let index = items.firstIndex(where: { $0.id == groupID }) { items[index].chatUnread = 0 }
        cards[groupID]?.chatUnread = 0
        guard let writeCall else { return }
        Task { _ = await writeCall(.chatMarkRead(groupID: groupID, upTo: upTo)) }
    }

    /// 방을 열 때 · 신호가 왔을 때 최근 쪽을 읽고 읽음으로 둔다. 읽기 함수가 없으면(데모) 하지 않는다.
    package func loadRoom(_ groupID: String, markRead: Bool) async {
        guard let readCall else { return }
        roomFirstFailed.remove(groupID)
        let readStartedAt = reactionClock
        guard case .chatPage(let messages, let hasMore) = await readCall(.chatPage(groupID: groupID, before: nil)) else {
            // 〔1.0.24 · F07〕 아직 한 번도 못 받은 방만 실패로 적는다 — 받아 둔 글이 있으면 그대로 둔다(신호 · 푸시로 다시 읽다 실패한 경우).
            if roomMessages[groupID] == nil { roomFirstFailed.insert(groupID) }
            return
        }
        applyRoomPage(groupID, messages: messages, hasMore: hasMore, older: false, readStartedAt: readStartedAt)
        if markRead { markRoomRead(groupID) }
    }

    // MARK: 〔1.0.24 · A46〕 그룹장 · 부그룹장 가리기

    /// 보낸 사람의 이 그룹 역할(받아 둔 현황에서 — 모르면 nil). 부그룹장이 그룹장 글에 [가리기]를 세우지 않으려고 쓴다.
    package func senderRole(_ groupID: String, _ message: GroupChatMessageState) -> GroupRole? {
        guard let sender = message.senderID else { return nil }
        return boardMember(groupID, userID: sender)?.role
    }

    package func canHide(_ groupID: String, _ message: GroupChatMessageState) -> Bool {
        GroupsRules.canHideMessage(message, hideOpen: hideMenuOpen, card: cards[groupID], senderRole: senderRole(groupID, message))
    }

    package func canUnhide(_ groupID: String, _ message: GroupChatMessageState) -> Bool {
        GroupsRules.canUnhideMessage(message, hideOpen: hideMenuOpen, card: cards[groupID], senderRole: senderRole(groupID, message))
    }

    /// 가리기(`hidden` true) · 다시 보이기(false) — 확인 창 뒤. 됐으면 true.
    /// 가렸으면 그 자리를 곧바로 자리표로(서버가 말한 가린 이대로), 다시 보이게 했으면 그 글을 `team_chat_items` 로 다시 받는다(본문은 서버만 안다).
    /// 운영자가 가린 글이었으면(`admin_hidden`) 자리표를 운영자 가림으로 고친다(메뉴가 사라진다). 함수가 없으면 메뉴를 닫는다.
    @discardableResult
    package func setMessageHidden(_ groupID: String, messageID: Int64, hidden: Bool) async -> Bool {
        guard writeCall != nil, messageID > 0, !hidingMessageIDs.contains(messageID) else { return false }
        hidingMessageIDs.insert(messageID)
        let result = await perform(.chatHide(groupID: groupID, messageID: messageID, hidden: hidden))
        hidingMessageIDs.remove(messageID)
        let outcome: GroupChatHideOutcome
        if case .chatHide(let answer) = result { outcome = answer } else { outcome = .failed }
        toast = GroupsRules.hideText(outcome, hiding: hidden)
        switch outcome {
        case .done(let nowHidden, let kind):
            if nowHidden {
                replaceKind(groupID, messageID, with: kind == .leader ? .hiddenByLeader : .hiddenByOperator)
            } else {
                await reloadItems(groupID, ids: [messageID])
            }
            return true
        case .adminHidden:
            replaceKind(groupID, messageID, with: .hiddenByOperator)
        case .unavailable:
            chatHideClosed = true
        default:
            break
        }
        return false
    }

    // MARK: 〔1.0.27 · A06〕 보낸 글 10분 안 지우기

    /// 지운 글 자리표로 그릴 글 — 본문이 정확히 '지운 글이에요'인 글 글(사진 글은 아니다 · 계약 §3).
    package static func isUnsentPlaceholder(_ message: GroupChatMessageState) -> Bool {
        if case .text(let body) = message.kind { return ChatUnsendRules.isPlaceholder(body: body, hasPhoto: false) }
        return false
    }

    /// [지우기]를 세울 글 — 문 · 내 글 · 서버에 닿은 글(보내는 중 · 실패 아님) · 글 · 사진(가린 글 아님) · 자리표 아님 · 10분 안 · 날아가는 중 아님.
    package func canUnsend(_ message: GroupChatMessageState, now: Date) -> Bool {
        switch message.kind {
        case .text, .photo: break
        case .hiddenByOperator, .hiddenByLeader: return false
        }
        guard !unsendingMessageIDs.contains(message.id) else { return false }
        return ChatUnsendRules.canUnsend(gateOpen: unsendMenuOpen, isMine: message.isMine,
                                         delivered: message.id > 0 && !message.isPending && !message.sendFailed,
                                         isPlaceholder: Self.isUnsentPlaceholder(message), sentAt: message.sentAt, now: now)
    }

    /// 지우기(확인 시트 뒤). ok 면 그 자리를 곧바로 '지운 글이에요'로(반응 · 부른 사람도 걷는다 — 서버가 지운다) 바꾸고 그 글을 다시 읽는다.
    /// `too_late` → '보낸 지 10분이 지나 지울 수 없어요' · 사라진 글(`not_found` · `not_member`) → 다시 읽기 · 닫힘 → [지우기] 닫음 ·
    /// 그 밖 → 일반 실패 한 줄. 됐으면 true.
    @discardableResult
    package func unsend(_ groupID: String, messageID: Int64) async -> Bool {
        guard writeCall != nil, messageID > 0, unsendMenuOpen, !unsendingMessageIDs.contains(messageID) else { return false }
        unsendingMessageIDs.insert(messageID)
        let result = await perform(.chatUnsend(groupID: groupID, messageID: messageID))
        unsendingMessageIDs.remove(messageID)
        let outcome: ChatUnsendOutcome
        if case .chatUnsend(let answer) = result { outcome = answer } else { outcome = .failed }
        if let text = ChatUnsendText.notice(outcome) { toast = text }
        switch outcome {
        case .done:
            if let index = roomMessages[groupID]?.firstIndex(where: { $0.id == messageID }) {
                roomMessages[groupID]?[index].kind = .text(ChatUnsendRules.placeholder)
                roomMessages[groupID]?[index].reactions = []
                roomMessages[groupID]?[index].mentions = []
                roomMessages[groupID]?[index].callsMe = false
            }
            await reloadItems(groupID, ids: [messageID])
            return true
        case .gone:
            await reloadItems(groupID, ids: [messageID])
        case .closed:
            chatUnsendClosed = true
        case .tooLate, .failed:
            break
        }
        return false
    }

    /// 받아 둔 글을 다시 읽어 그 자리를 서버 값으로 바꾼다(가림 · 반응이 바뀜 — 실시간 `team_chat_update` · 다시 보이기 뒤).
    /// 서버가 돌려주지 않은 id 는 더는 보이지 않는 글이라 뺀다. 아직 안 닿은 내 글(음수 id)은 건드리지 않는다. 실패면 그대로 둔다.
    package func reloadItems(_ groupID: String, ids: [Int64]) async {
        guard let readCall else { return }
        let asked = Self.itemIDs(ids)
        let readStartedAt = reactionClock
        guard !asked.isEmpty, case .chatItems(let fresh, let requested) = await readCall(.chatItems(groupID: groupID, ids: asked)) else { return }
        applyRoomItems(groupID, items: fresh, requested: requested, readStartedAt: readStartedAt)
    }

    /// 보고 있는 방의 받아 둔 서버 글 가운데 가장 새 100개를 다시 읽는다(계약 §2-4).
    package func reloadLoadedItems(_ groupID: String) async {
        guard let list = roomMessages[groupID] else { return }
        await reloadItems(groupID, ids: list.map(\.id))
    }

    /// 서버에 물을 id — 서버 글(양수)만 · 겹침 없이 · 가장 새 것부터 100개.
    package static func itemIDs(_ ids: [Int64]) -> [Int64] {
        Array(Set(ids.filter { $0 > 0 }).sorted(by: >).prefix(GroupChatItemsResponse.maxIDs))
    }

    /// 다시 읽은 글을 제자리에 넣는다(차례는 그대로). 물은 id 가운데 돌아오지 않은 것은 뺀다.
    /// `readStartedAt` = 그 읽기가 떠날 때의 반응 시계(nil = 지금) — 그 뒤에 반응에 손댄 글은 지금 칩을 지킨다.
    package func applyRoomItems(_ groupID: String, items: [GroupChatMessageState], requested: [Int64], readStartedAt: Int? = nil) {
        guard let list = roomMessages[groupID] else { return }
        let readStartedAt = readStartedAt ?? reactionClock
        let fresh = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let asked = Set(requested)
        roomMessages[groupID] = list.compactMap { message in
            guard message.id > 0, asked.contains(message.id) else { return message }
            guard var updated = fresh[message.id] else { return nil }
            // 〔1.0.25 · 반응〕 내 반응 왕복이 날아가는 글 · 이 읽기가 떠난 뒤 반응에 손댄 글(누름 · 답)은 지금 칩을 지킨다.
            if keepsCurrentReactions(message.id, readStartedAt: readStartedAt) { updated.reactions = message.reactions }
            return updated
        }
    }

    /// 〔1.0.25 · 반응〕 다시 받은 글 가운데 반응 왕복이 날아가는 글 · 이 읽기가 떠난 뒤 반응에 손댄 글은 지금 칩을 지킨다.
    private func keepingFreshReactions(_ incoming: [GroupChatMessageState], current: [GroupChatMessageState],
                                       readStartedAt: Int) -> [GroupChatMessageState] {
        guard !reactingMessageIDs.isEmpty || !reactionTouched.isEmpty else { return incoming }
        let painted = Dictionary(current.filter { keepsCurrentReactions($0.id, readStartedAt: readStartedAt) }.map { ($0.id, $0.reactions) },
                                 uniquingKeysWith: { first, _ in first })
        return incoming.map { message in
            guard let chips = painted[message.id] else { return message }
            var kept = message
            kept.reactions = chips
            return kept
        }
    }

    /// 〔1.0.25 · 반응〕 이 글의 칩을 다시 읽은 값으로 바꾸지 않는가 — 왕복이 날아가는 중 · 그 읽기가 떠난 뒤 손댐(누름 · 답의 칩).
    private func keepsCurrentReactions(_ messageID: Int64, readStartedAt: Int) -> Bool {
        reactingMessageIDs.contains(messageID) || (reactionTouched[messageID] ?? 0) > readStartedAt
    }

    /// 〔1.0.25 · 반응〕 그 글의 칩에 손댔다(누름 · 답의 칩을 적음) — 그 앞에 떠난 다시 읽기는 이 글의 칩을 덮지 않는다.
    private func touchReaction(_ messageID: Int64) {
        reactionClock += 1
        reactionTouched[messageID] = reactionClock
    }

    // MARK: 〔1.0.25 · 반응〕 이모지 반응 — 안드로이드 판 13 · 계약 REACTIONS-HIDE §2

    /// 이 글에 반응을 달 수 있나(`GroupsRules.canReact` — 문 · 서버 글 · 가린 글 아님 · 그릴 수 없는 사진 아님).
    package func canReact(_ message: GroupChatMessageState) -> Bool {
        GroupsRules.canReact(message, open: reactOpen)
    }

    /// 칩 · 고르개 누르기. 누르는 즉시 칠하고(공용 `ChatReactionRules.tap` — 같은 키면 뗌, 다른 키면 바꿈), 답이 `ok` 면 답의 칩으로,
    /// 아니면 되돌리고 한 줄(`ChatReactionNotice`). 한 글에 왕복은 하나. 함수 없음 · not_enabled 면 이번 로그인 동안 입구를 닫는다. 됐으면 true.
    @discardableResult
    package func react(_ groupID: String, messageID: Int64, kind: ChatReactionKind) async -> Bool {
        guard writeCall != nil, reactOpen, !reactingMessageIDs.contains(messageID),
              let message = roomMessages[groupID]?.first(where: { $0.id == messageID }), canReact(message) else { return false }
        let before = message.reactions
        let tap = ChatReactionRules.tap(before, kind)
        setReactions(groupID, messageID, tap.chips)
        reactingMessageIDs.insert(messageID)
        touchReaction(messageID)
        let result = await perform(.chatReact(groupID: groupID, messageID: messageID, kind: kind, on: tap.on))
        reactingMessageIDs.remove(messageID)
        let outcome: ChatReactionOutcome
        if case .chatReact(let answer) = result { outcome = answer } else { outcome = .failed }
        if case .applied(let chips) = outcome {
            setReactions(groupID, messageID, chips)
            // 답의 칩을 적을 때도 시계를 올린다 — 누르는 동안 떠난 읽기가 답보다 늦게 와도 덮지 않는다(맥 그룹과 같다 · 실패는 그 사이 읽은 서버 값을 따른다).
            touchReaction(messageID)
            return true
        }
        setReactions(groupID, messageID, before)
        if let text = ChatReactionNotice.text(outcome, on: tap.on) { toast = text }
        switch outcome {
        case .closed:
            chatReactionsClosed = true
        case .notFound:
            // 지워진 · 30일 지난 · 가린 글 — 서버 값으로 그 자리를 바꾼다(돌려주지 않으면 목록에서 빠진다).
            await reloadItems(groupID, ids: [messageID])
        case .notMember:
            // 이 그룹을 벗어났다 — 내 그룹 목록을 다시 읽어 방이 따라가게 한다.
            refreshCall?(.groups)
        default:
            break
        }
        return false
    }

    /// 누른 사람(칩 길게 누르기 — 그룹만). 아는 키만 · 표 차례 · 누른 칩 묶음이 맨 위. nil = 못 받음([다시 불러오기]).
    package func reactionPeople(_ groupID: String, messageID: Int64, focus: ChatReactionKind?) async -> [ChatReactionPeopleGroup]? {
        guard reactOpen, messageID > 0, let readCall else { return nil }
        guard case .reactionPeople(let groups) = await readCall(.reactionPeople(groupID: groupID, messageID: messageID)) else { return nil }
        return ChatReactionRules.peopleGroups(groups, focus: focus)
    }

    private func setReactions(_ groupID: String, _ messageID: Int64, _ chips: [ChatReactionChip]) {
        guard let index = roomMessages[groupID]?.firstIndex(where: { $0.id == messageID }),
              roomMessages[groupID]?[index].reactions != chips else { return }
        roomMessages[groupID]?[index].reactions = chips
    }

    private func replaceKind(_ groupID: String, _ messageID: Int64, with kind: GroupChatMessageState.Kind) {
        guard let index = roomMessages[groupID]?.firstIndex(where: { $0.id == messageID }) else { return }
        roomMessages[groupID]?[index].kind = kind
    }

    /// 〔1.0.24 · F07〕 글이 없을 때 방 가운데에 무엇을 세우나 — 받는 중(처음) · 실패([다시 시도]) · 정말 빈 방('아직 글이 없어요').
    /// 글이 하나라도 있으면(보내는 중인 내 글 포함) `.shown`. 읽기 함수가 없으면(데모) 받는 중으로 남지 않게 빈 방으로 본다.
    package func roomFirstState(_ groupID: String) -> GroupRoomFirstState {
        if let list = roomMessages[groupID], !list.isEmpty { return .shown }
        if roomFirstFailed.contains(groupID) { return .failed }
        if readCall != nil, roomMessages[groupID] == nil { return .loading }
        return .empty
    }

    /// 위로 올려 앞 글 더 읽기(저절로 · [다시 시도] 공통). 한 방에 한 번만 날아간다 — 받는 중이면 아무것도 안 한다.
    /// 실패하면 `roomOlderFailed` 에 적는다(저절로 다시 부르지 않는다). 그 사이 방이 비워졌으면(로그아웃) 버린다.
    package func loadOlder(_ groupID: String) async {
        guard let readCall, roomHasMore.contains(groupID), !roomOlderLoading.contains(groupID),
              let oldest = roomMessages[groupID]?.map(\.id).filter({ $0 > 0 }).min() else { return }
        roomOlderLoading.insert(groupID)
        roomOlderFailed.remove(groupID)
        let result = await readCall(.chatPage(groupID: groupID, before: oldest))
        roomOlderLoading.remove(groupID)
        guard roomMessages[groupID] != nil else { return }
        guard case .chatPage(let messages, let hasMore) = result else {
            roomOlderFailed.insert(groupID)
            return
        }
        applyRoomPage(groupID, messages: messages, hasMore: hasMore, older: true)
    }

    private func syncMutedFromRows() {
        let muted = Dictionary(chatRows.map { ($0.id, $0.muted) }, uniquingKeysWith: { _, new in new })
        for index in items.indices {
            if let value = muted[items[index].id] { items[index].chatMuted = value }
        }
    }

    /// 칩·펼침 메뉴에서 고름. 목록에 없는 id 는 무시한다. 고른 그룹의 현황을 서버에 다시 부탁한다(카드의 근무 중 · 평균).
    package func select(_ id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        setSelected(id)
        refreshCall?(.detail(groupID: id))
    }

    /// 화면이 '다시 읽어 달라'고 부탁한다(데모면 버린다).
    package func needs(_ refresh: GroupRefresh) { refreshCall?(refresh) }

    /// 로그아웃 사슬(`MobileAppModel.sessionDidSignOut`). 다음 사람에게 앞 사람의 그룹·고른 그룹이 남지 않게 저장한 값도 지운다.
    package func reset() {
        items = []
        itemsLoaded = false
        cards = [:]
        selectedID = nil
        chatRows = []
        roomMessages = [:]
        roomOlderLoading = []
        roomOlderFailed = []
        roomFirstFailed = []
        isVisible = false
        teamChatOpen = false
        chatFormat = .linksOnly
        megaphoneByGroup = false
        joinPushOpen = false
        chatHideOpen = false
        chatHideClosed = false
        hidingMessageIDs = []
        chatUnsendOpen = false
        chatUnsendClosed = false
        unsendingMessageIDs = []
        chatReplyOpen = false
        replyDrafts = [:]
        clientReplies = [:]
        chatReactionsOpen = false
        chatReactionsClosed = false
        reactingMessageIDs = []
        reactionTouched = [:]
        gameBlocksOpen = false
        gameBlocksSavingIDs = []
        teamPhotoOpen = false
        photoUploadingIDs = []
        heldCreatePhotos = [:]
        rankingsShowsAll = false
        leagueByWeek = [:]
        leagueWeeksAgo = 0
        personRanking = [:]
        personWeeksAgo = 0
        boards = [:]
        boardFetchedAt = [:]
        boardFailedAt = [:]
        boardFetching = []
        globalRankOpen = false
        rankSwitches = nil
        rankSwitchesUnavailable = false
        rankSwitchesLoadFailed = false
        savingRankSwitches = []
        rankNotice = nil
        consent = nil
        consentOnScreen = false
        routePanel = nil
        pendingSelectID = nil
        homes = [:]
        outgoingRequests = []
        roomHasMore = []
        clientMessageIDs = [:]
        photoImages.wipe()
        photoOwner = nil
        photoDraft = nil
        photoPreparing = false
        isSendingPhoto = false
        photoPrepareToken += 1
        publicRows = []
        publicQuery = ""
        publicNext = nil
        publicLoading = false
        publicFailed = false
        publicLoaded = false
        justCreatedGroupID = nil
        teamsMax = 5
        createAbility = .allowed
        toast = nil
        departureNotice = nil
        selfDepartedIDs = []
        defaults?.removeObject(forKey: Self.selectedKey)
        defaults?.removeObject(forKey: Self.rankingsAllKey)
    }

    // MARK: 순위 탭

    /// 순위 탭 칩이 가리키는 것. 그룹이 0개면 늘 [전체](칩도 [전체] 하나). 처음 값은 고른 그룹(명세 12-1 ◇ · 보완 5 '함께 움직임').
    package var rankingScope: GroupRankingScope {
        guard !rankingsShowsAll, let id = selectedID else { return .all }
        return .group(id)
    }

    /// 〔1.0.24 · F03 · 대표 #d_KHHsREmO0EVL 추천 11가지 · 판 나누기 #d_yqxZzEGZ7LPn〕 토큰 · 미니게임 순위(순위 탭 · 게임 탭)가 싣는 범위 — 칩이 [전체]면 전체,
    /// 그룹이면 그 그룹(맥 `rankArguments`). 그룹 화면이 안 보이면(legacy) 범위를 싣지 않는다(지금 바이트).
    /// 예전엔 늘 범위 없이 불러 [전체]를 골라도 · 그룹을 골라도 '내 그룹 전부를 합친' 순위가 나왔다.
    package var rankArguments: GroupRankArguments {
        guard isVisible else { return .none }
        switch rankingScope {
        case .all: return GroupRankArguments(scope: .global, teamID: nil)
        case .group(let id): return GroupRankArguments(scope: .group, teamID: id)
        }
    }

    package func selectRankingAll() {
        rankingsShowsAll = true
        defaults?.set(true, forKey: Self.rankingsAllKey)
    }

    /// 순위 탭에서 그룹 칩을 고르면 지금 탭·위젯의 고른 그룹도 같이 바뀐다(보완 5). 목록에 없는 id 는 무시.
    package func selectRankingGroup(_ id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        rankingsShowsAll = false
        defaults?.set(false, forKey: Self.rankingsAllKey)
        setSelected(id)
    }

    /// 서버(또는 데모)에서 받은 순위. `league` 는 몇 주 전 → 줄, `people` 은 (그룹 id, 몇 주 전) → 줄.
    package func applyRankings(league: [Int: [GroupLeagueRowState]] = [:],
                               people: [(groupID: String, weeksAgo: Int, rows: [GroupPersonRankRowState])] = []) {
        for (weeks, rows) in league { leagueByWeek[weeks] = rows }
        for entry in people { personRanking[Self.personKey(entry.groupID, entry.weeksAgo)] = entry.rows }
    }

    /// 리그에 나가는 줄(1인당 평균 큰 순 · 같으면 이름순).
    package var leagueEntries: [GroupLeagueRowState] {
        GroupsRules.sortedLeague((leagueByWeek[leagueWeeksAgo] ?? []).filter { $0.lock == nil })
    }

    /// 리그에 안 나가는 **내** 그룹(목록 아래 흐린 줄). 남의 비공개 그룹은 서버가 주지 않지만 와도 그리지 않는다.
    package var leagueLockedMine: [GroupLeagueRowState] {
        (leagueByWeek[leagueWeeksAgo] ?? []).filter { $0.lock != nil && $0.isMine }
    }

    package func personRows(_ groupID: String) -> [GroupPersonRankRowState] {
        personRows(groupID, weeksAgo: personWeeksAgo)
    }

    /// 그룹 화면 '이번 주 순위'는 순위 탭의 주 넘기기와 상관없이 늘 이번 주다.
    package func personRows(_ groupID: String, weeksAgo: Int) -> [GroupPersonRankRowState] {
        GroupsRules.sortedPeople(personRanking[Self.personKey(groupID, weeksAgo)] ?? [])
    }

    /// 그 주 사람별 순위를 받아 두었나(빈 줄과 '아직 안 받음'을 가른다 — 프로필이 받기를 한 번 부탁할지 정한다).
    package func hasPersonRows(_ groupID: String, weeksAgo: Int) -> Bool {
        personRanking[Self.personKey(groupID, weeksAgo)] != nil
    }

    /// 〔1.0.23 · 사람 프로필〕 그룹 현황 한 장을 넣는다(`at` = 받은 시각, 앱 시계). 들지 않은 그룹 · ok 가 아닌 답은 버린다.
    package func applyBoard(_ groupID: String, _ board: GroupBoard, at: Date) {
        guard items.contains(where: { $0.id == groupID }), board.status == nil || board.status == .ok else { return }
        boards[groupID] = board
        boardFetchedAt[groupID] = at
        boardFailedAt[groupID] = nil
    }

    /// 현황 받기를 시작했다(`GroupsSync.refreshDetail`).
    package func boardFetchStarted(_ groupID: String) {
        guard items.contains(where: { $0.id == groupID }) else { return }
        boardFetching.insert(groupID)
    }

    /// 현황 받기가 끝났다. `failedAt` 이 있으면 실패(답이 없거나 ok 가 아니다) — 받아 둔 현황은 지우지 않는다.
    package func boardFetchFinished(_ groupID: String, failedAt: Date?) {
        boardFetching.remove(groupID)
        guard let failedAt, items.contains(where: { $0.id == groupID }) else { return }
        boardFailedAt[groupID] = failedAt
    }

    /// 받아 둔 현황에서 한 사람의 줄.
    package func boardMember(_ groupID: String, userID: String) -> GroupBoardMember? {
        boards[groupID]?.members?.first { $0.userId == userID }
    }

    /// ‹ › — delta -1 = 한 주 앞으로(과거), +1 = 뒤로(이번 주 쪽). 이번 주 ~ 6주 전 밖으로는 안 간다.
    package func stepLeagueWeek(by delta: Int) { leagueWeeksAgo = Self.stepped(leagueWeeksAgo, by: delta) }
    package func stepPersonWeek(by delta: Int) { personWeeksAgo = Self.stepped(personWeeksAgo, by: delta) }

    private static func personKey(_ groupID: String, _ weeksAgo: Int) -> String { "\(groupID)#\(weeksAgo)" }

    private static func stepped(_ weeksAgo: Int, by delta: Int) -> Int {
        min(maxWeeksBack, max(0, weeksAgo - delta))
    }

    private func setSelected(_ id: String?) {
        selectedID = id
        if let id { defaults?.set(id, forKey: Self.selectedKey) } else { defaults?.removeObject(forKey: Self.selectedKey) }
    }
}

// MARK: - 그룹 화면 · 설정 · 초대 · 내 그룹(명세 3·4·5·8·9)
// 같은 파일에 둔다 — 목록(`items` · `cards`)은 이 파일 밖에서 못 바꾸게 `private(set)` 이다.

extension GroupsStore {
    package func home(_ groupID: String) -> GroupHomeState? { homes[groupID] }

    /// 서버(또는 데모)에서 받은 그룹 화면 상태를 넣는다. 들지 않은 그룹의 것은 버린다.
    package func applyHomes(_ list: [GroupHomeState]) {
        for home in list where items.contains(where: { $0.id == home.groupID }) { homes[home.groupID] = home }
    }

    /// 한 그룹의 현황을 서버 값으로(카드 · 화면 상태). 들지 않은 그룹이면 버린다.
    package func updateDetail(card: GroupCardState, home: GroupHomeState) {
        guard items.contains(where: { $0.id == card.groupID }) else { return }
        cards[card.groupID] = card
        homes[card.groupID] = home
        if let index = items.firstIndex(where: { $0.id == card.groupID }) {
            items[index].memberCount = card.memberCount
            items[index].pendingRequests = card.pendingRequests
        }
    }

    /// 대화방 안 읽은 수만 새로(team_chat 신호). 칩 · 카드 숫자를 맞춘다.
    package func applyUnread(_ unread: [String: Int]) {
        for index in items.indices { if let count = unread[items[index].id] { items[index].chatUnread = max(0, count) } }
        for (id, count) in unread { cards[id]?.chatUnread = max(0, count) }
    }

    package func applyOutgoing(_ list: [GroupOutgoingRequestState]) {
        outgoingRequests = list.sorted { $0.createdAt > $1.createdAt }
    }

    package func applyLimits(teamsMax: Int? = nil, createAbility: GroupCreateAbility? = nil) {
        if let teamsMax, teamsMax > 0 { self.teamsMax = teamsMax }
        if let createAbility { self.createAbility = createAbility }
    }

    package func showToast(_ text: String) { toast = text }

    /// 스위치 하나를 바로 저장한다. 먼저 바꿔 보이고, 서버가 실패하면 원래대로 돌리고 "저장하지 못했어요"(명세 4-1).
    @discardableResult
    package func setSwitch(_ groupID: String, _ which: GroupSwitch, _ value: Bool) async -> Bool {
        guard let before = homes[groupID] else { return false }
        if which.isGroupWide, let card = cards[groupID], !GroupsRules.isOwner(card) { return false }
        homes[groupID] = Self.switched(before, which, value)
        guard await perform(.setSwitch(groupID: groupID, which, value)) == .ok else {
            if homes[groupID] != nil { homes[groupID] = Self.switched(homes[groupID]!, which, Self.value(before, which)) }
            toast = GroupsText.saveFailed
            return false
        }
        return true
    }

    /// 그룹 화면 [알림] 타일 — '이 그룹 알림 끄기'를 뒤집고 안내를 띄운다(NT-02).
    package func toggleNotify(_ groupID: String) async {
        guard let home = homes[groupID] else { return }
        let muted = !home.prefs.notifyMuted
        if await setSwitch(groupID, .notifyMuted, muted) {
            toast = muted ? GroupsText.notifyMutedToast : GroupsText.notifyUnmutedToast
        }
    }

    /// 가입 요청 [승인] / [거절](거절은 확인 없이 — 명세 9-2). 처리되면 줄이 사라진다. 이미 처리된 요청(not_found)도 줄을 지운다.
    package func decideRequest(_ groupID: String, requestID: String, approve: Bool) async {
        guard let request = homes[groupID]?.requests.first(where: { $0.id == requestID }) else { return }
        let result = await perform(.decideRequest(groupID: groupID, requestID: requestID, approve: approve))
        let decision: GroupRequestDecision
        switch result {
        case .ok: decision = .ok
        case .decision(let value): decision = value
        case .invite, .join, .create, .chatSent, .replyUnavailable, .chatHide, .chatUnsend, .chatReact, .groupPhoto, .photoRefused, .mentionsRefused,
             .limited, .invalid, .failed:
            decision = .failed
        }
        if decision == .ok || decision == .notFound {
            removeRequest(groupID, requestID)
            if decision == .ok, approve {
                bumpMemberCount(groupID, by: 1)
                toast = GroupsText.approvedToast(request.name)
                return
            }
        }
        if let error = GroupsRules.decisionError(decision) { toast = error }
    }

    /// 내 그룹 시트 [요청 취소].
    package func cancelOutgoing(_ requestID: String) async {
        guard outgoingRequests.contains(where: { $0.id == requestID }) else { return }
        guard await perform(.cancelRequest(requestID: requestID)) == .ok else {
            toast = GroupsText.retryLater
            return
        }
        let groupID = outgoingRequests.first { $0.id == requestID }?.groupID
        outgoingRequests.removeAll { $0.id == requestID }
        if let index = publicRows.firstIndex(where: { $0.id == groupID }) { publicRows[index].pendingRequestID = nil }
        toast = GroupsText.requestCancelled
    }

    /// 코드 바꾸기 시트 [새 코드 만들기]. 서버가 준 새 코드로 시트의 코드와 줄을 바꾼다(명세 8-2).
    @discardableResult
    package func rotateCode(_ groupID: String, expiresInDays: Int?, maxUses: Int?, now: Date) async -> Bool {
        guard let card = cards[groupID], GroupsRules.canManage(card), homes[groupID] != nil else { return false }
        let result: GroupWriteResult
        if let writeCall {
            result = await writeCall(.rotateCode(groupID: groupID, expiresInDays: expiresInDays, maxUses: maxUses))
        } else {
            result = .invite(Self.demoInvite(expiresInDays: expiresInDays, maxUses: maxUses, now: now))
        }
        guard case .invite(let invite) = result else {
            toast = GroupsText.retryLater
            return false
        }
        homes[groupID]?.invite = invite
        toast = GroupsText.rotatedToast
        return true
    }

    /// 나가기(혼자 남은 그룹장이면 서버가 해산한다). 성공하면 목록에서 빼고 고른 그룹은 첫 줄로, 안내 "주말 스터디에서 나왔어요".
    @discardableResult
    package func leave(_ groupID: String) async -> Bool {
        guard let card = cards[groupID] else { return false }
        // 서버가 지우는 순간 'team' 신호 → 다시 읽기가 이 응답보다 먼저 올 수 있다 — 보내기 전에 적어 둔다(실패면 거둔다).
        selfDepartedIDs.insert(groupID)
        guard await perform(.leave(groupID: groupID)) == .ok else {
            selfDepartedIDs.remove(groupID)
            toast = GroupsText.retryLater
            return false
        }
        removeGroup(groupID)
        toast = GroupsText.leftToast(card.name)
        return true
    }

    /// 〔1.0.25〕 넘기고 나가기의 끝.
    package enum TransferAndLeaveResult: Equatable, Sendable {
        /// 넘기고 나갔다.
        case left
        /// 넘겼지만 나가기가 실패했다(이제 부그룹장 — 나가기를 다시 누르면 된다).
        case transferredOnly
        /// 넘기지 못했다(아무것도 바뀌지 않았다).
        case failed
    }

    /// 〔1.0.25 · 안드로이드 판 14 `transferAndLeave`〕 고른 사람에게 그룹장을 넘기고 바로 나간다. 넘기기가 실패하면 나가지 않는다.
    package func transferAndLeave(_ groupID: String, userID: String) async -> TransferAndLeaveResult {
        guard await memberAction(groupID, userID: userID, .transferOwner) else { return .failed }
        return await leave(groupID) ? .left : .transferredOnly
    }

    /// 해산(그룹장만).
    @discardableResult
    package func disband(_ groupID: String) async -> Bool {
        guard let card = cards[groupID], GroupsRules.isOwner(card) else { return false }
        selfDepartedIDs.insert(groupID)
        guard await perform(.disband(groupID: groupID)) == .ok else {
            selfDepartedIDs.remove(groupID)
            toast = GroupsText.retryLater
            return false
        }
        removeGroup(groupID)
        toast = GroupsText.disbandedToast
        return true
    }

    /// 멤버 ⋯ 메뉴의 관리 동작. 메뉴에 없는 동작(`GroupsRules.memberActions`)은 하지 않는다.
    @discardableResult
    package func memberAction(_ groupID: String, userID: String, _ action: GroupMemberAction) async -> Bool {
        guard let card = cards[groupID], let target = homes[groupID]?.members.first(where: { $0.id == userID }),
              GroupsRules.memberActions(viewer: card, target: target).contains(action) else { return false }
        let write: GroupWrite
        switch action {
        case .makeDeputy: write = .setDeputy(groupID: groupID, userID: userID, true)
        case .removeDeputy: write = .setDeputy(groupID: groupID, userID: userID, false)
        case .transferOwner: write = .transferOwner(groupID: groupID, userID: userID)
        case .kick: write = .kick(groupID: groupID, userID: userID)
        }
        guard await perform(write) == .ok else {
            toast = GroupsText.retryLater
            return false
        }
        switch action {
        case .makeDeputy: setMemberRole(groupID, userID, .deputy)
        case .removeDeputy: setMemberRole(groupID, userID, .member)
        case .transferOwner:
            setMemberRole(groupID, userID, .owner)
            if let me = homes[groupID]?.members.first(where: \.isMe) { setMemberRole(groupID, me.id, .deputy) }
            cards[groupID]?.role = .deputy
        case .kick:
            homes[groupID]?.members.removeAll { $0.id == userID }
            bumpMemberCount(groupID, by: -1)
        }
        return true
    }

    /// 이름 시트 [저장]. 1~20자가 아니면 보내지 않고 안내(계약 ◇7).
    @discardableResult
    package func rename(_ groupID: String, to raw: String) async -> Bool {
        guard let card = cards[groupID], GroupsRules.isOwner(card) else { return false }
        guard let name = GroupsRules.validGroupName(raw) else {
            toast = GroupsText.nameInvalid
            return false
        }
        guard await perform(.rename(groupID: groupID, name: name)) == .ok else {
            toast = GroupsText.retryLater
            return false
        }
        cards[groupID]?.name = name
        if let index = items.firstIndex(where: { $0.id == groupID }) { items[index].name = name }
        if let index = chatRows.firstIndex(where: { $0.id == groupID }) { chatRows[index].name = name }
        return true
    }

    // MARK: 그룹 사진 바꾸기(1.0.24 — 인계 group-photo-1206/HANDOFF-ios.md B3-6)

    /// 사진 칸 · 큰 표지 누르기가 서는가 — 문 ∧ 그룹장 · 부그룹장(소마도 같다 — `canEditGroupPhoto`).
    package func canEditGroupPhoto(_ groupID: String) -> Bool {
        guard teamPhotoOpen, let card = cards[groupID] else { return false }
        return GroupsRules.canEditGroupPhoto(card)
    }

    /// 지금 사진을 바꿀 수 있나(잠금 · 정지 · 보내는 중이면 단추를 끈다).
    package func canChangeGroupPhoto(_ groupID: String) -> Bool {
        guard canEditGroupPhoto(groupID), let card = cards[groupID], !card.photoLocked, createAbility != .suspended else { return false }
        return !photoUploadingIDs.contains(groupID)
    }

    /// 자르기 화면 [완료] — begin → 올리기 → set. 성공이면 세 자리(카드 · 칩 · 대화방 줄)의 표지를 곧바로 바꾼다.
    @discardableResult
    package func setGroupPhoto(_ groupID: String, jpeg: Data) async -> Bool {
        guard canChangeGroupPhoto(groupID) else { return false }
        photoUploadingIDs.insert(groupID)
        let result = await perform(.setGroupPhoto(groupID: groupID, jpeg: jpeg))
        photoUploadingIDs.remove(groupID)
        return applyPhoto(groupID, Self.photoOutcome(result))
    }

    /// 쓰기 답 → 사진 갈래. 데모(`writeCall` 없음 → `.ok`)나 다른 답은 실패로 본다.
    nonisolated static func photoOutcome(_ result: GroupWriteResult) -> GroupPhotoOutcome {
        if case .groupPhoto(let outcome) = result { return outcome }
        return .failed
    }

    private func applyPhoto(_ groupID: String, _ outcome: GroupPhotoOutcome) -> Bool {
        toast = GroupsRules.photoText(outcome)
        switch outcome {
        case .changed(let url, let hidden, let locked, let mine):
            heldCreatePhotos[groupID] = nil
            cards[groupID]?.photoURL = url
            cards[groupID]?.photoHidden = hidden
            cards[groupID]?.photoLocked = locked
            cards[groupID]?.photoMine = mine
            if let index = items.firstIndex(where: { $0.id == groupID }) { items[index].photoURL = url }
            if let index = chatRows.firstIndex(where: { $0.id == groupID }) { chatRows[index].photoURL = url }
            return true
        case .locked:
            cards[groupID]?.photoLocked = true
        case .forbidden:
            // 역할이 바뀌었다 — 목록을 다시 읽어 입구를 서버 값으로(동기화 `write` 도 같은 읽기를 묶는다).
            needs(.groups)
        case .notEnabled:
            teamPhotoOpen = false
        case .suspended, .rateLimited, .failed:
            break
        }
        return false
    }

    /// 신고 고르기 재료 — 내 그룹 카드 · 공개 목록 · 리그 줄 가운데 처음 찾은 사진.
    package func groupPhotoURL(_ id: String) -> URL? {
        cards[id]?.photoURL ?? publicRows.first { $0.id == id }?.photoURL ?? leagueByWeek.values.joined().first { $0.id == id }?.photoURL
    }

    /// 그룹 신고(`.group`)에서 고를 수 있는 것(그룹장 · `photo_mine` · 사진 문 — `GroupsRules.reportChoices`).
    package func reportChoices(_ id: String) -> [GroupReportChoice] {
        GroupsRules.reportChoices(card: cards[id], photoOpen: teamPhotoOpen, hasPhoto: groupPhotoURL(id) != nil)
    }

    /// 목표 시트 [저장](그룹장 · 부그룹장).
    @discardableResult
    package func setGoal(_ groupID: String, hours: Int) async -> Bool {
        guard let card = cards[groupID], GroupsRules.canManage(card), hours > 0 else { return false }
        guard await perform(.setGoal(groupID: groupID, hours: hours)) == .ok else {
            toast = GroupsText.retryLater
            return false
        }
        homes[groupID]?.weeklyGoalHours = hours
        return true
    }

    /// 공개 / 비공개 확인 시트의 단추(그룹장만).
    @discardableResult
    package func setVisibility(_ groupID: String, isPublic: Bool) async -> Bool {
        guard let card = cards[groupID], GroupsRules.isOwner(card), card.isPublic != isPublic else { return false }
        guard await perform(.setVisibility(groupID: groupID, isPublic: isPublic)) == .ok else {
            toast = GroupsText.retryLater
            return false
        }
        cards[groupID]?.isPublic = isPublic
        return true
    }

    // MARK: 막은 게임(GGL · 1.0.25 — 계약 CONTRACT-GGL §3 · 안드로이드 GroupSettingsStore 와 같은 판정)

    /// '막은 게임' 칸이 서는가 — 문이 열렸고 이 그룹 줄에 칸이 왔다.
    package func showsGameBlocks(_ groupID: String) -> Bool {
        gameBlocksOpen && homes[groupID]?.gameBlocks != nil
    }

    /// 고를 수 있는가 — 그룹장 · 부그룹장(운영자 관리 그룹 아님 · 정지 아님 — 주간 목표와 같은 자리). 아니면 읽기만.
    package func canEditGameBlocks(_ groupID: String) -> Bool {
        guard showsGameBlocks(groupID), let card = cards[groupID] else { return false }
        return GroupsRules.canManage(card) && createAbility != .suspended
    }

    /// [막은 게임 저장]. 보내는 값은 §2 차례 · 겹침 하나 · 모르는 키 뺌 · `["all"]` · `[]` = 다 풀기. **같은 값이면 부르지 않는다.**
    /// 됨 = '막은 게임을 저장했어요' · `invalid` = '저장하지 못했어요' · 권한 · 망 실패 = 그룹 설정 다른 칸과 같은 글. 됐으면 `team_mine` 을 다시 읽는다
    /// (쓰기 뒤 다시 읽기 — 거절 글에 붙일 그룹 이름 · 막은 게임 값이 곧바로 맞는다).
    @discardableResult
    package func setGameBlocks(_ groupID: String, keys: [String]) async -> Bool {
        guard canEditGameBlocks(groupID), !gameBlocksSavingIDs.contains(groupID) else { return false }
        let next = GameBlockKey.normalized(keys)
        guard next != (homes[groupID]?.gameBlocks ?? []) else { return false }
        gameBlocksSavingIDs.insert(groupID)
        defer { gameBlocksSavingIDs.remove(groupID) }
        switch await perform(.setGameBlocks(groupID: groupID, keys: next)) {
        case .ok:
            homes[groupID]?.gameBlocks = next
            toast = GameBlockText.saved
            return true
        case .invalid:
            toast = GameBlockText.saveFailed
        default:
            toast = GroupsText.retryLater
        }
        return false
    }

    /// 내 그룹 시트 [들어가기]. 안내를 띄우고, 들어왔거나 이미 든 그룹이면 그 그룹 id 를 돌려준다(부르는 쪽이 그룹 화면을 연다).
    /// 들어온 그룹이 아직 목록에 없으면 다음 목록 읽기가 고른다(승인 푸시와 같은 길).
    package func join(code raw: String) async -> String? {
        guard let code = GroupsRules.normalizedCode(raw) else { return nil }
        let outcome: GroupJoinOutcome
        if let writeCall {
            if case .join(let value) = await writeCall(.join(code: code)) { outcome = value } else { outcome = .failed }
        } else {
            outcome = .requested(requestID: nil)  // 데모 — 서버가 없으니 요청을 보낸 것으로만 보인다.
        }
        toast = GroupsRules.joinText(outcome, teamsMax: teamsMax)
        switch outcome {
        case .joined(let id, _), .alreadyMember(let id):
            selectOrRemember(id)
            return id
        default:
            return nil
        }
    }

    // MARK: 공개 그룹 찾기 · 들어가기 · 미리보기 · 만들기 · 신고(명세 6 · 7 · 10)

    /// 공개 목록 입구(내 그룹 시트 · 혼자 카드의 '공개 그룹 찾기')를 세우나 — 읽기 함수가 없으면 숨긴다(명세 7-1).
    package var canBrowsePublic: Bool { readCall != nil }

    /// 검색 칸이 바뀌었거나 처음 열 때 — 첫 쪽부터 다시 받는다.
    package func loadPublic(query raw: String) async {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        publicQuery = query
        publicRows = []
        publicNext = nil
        await fetchPublic(query: query, cursor: nil)
    }

    /// 아래로 내리면 다음 쪽을 이어 받는다. 끝이거나 받는 중이면 하지 않는다.
    package func loadMorePublic() async {
        guard let cursor = publicNext, !publicLoading else { return }
        await fetchPublic(query: publicQuery, cursor: cursor)
    }

    private func fetchPublic(query: String, cursor: String?) async {
        guard let readCall else { return }
        publicLoading = true
        publicFailed = false
        let result = await readCall(.publicList(query: query, cursor: cursor))
        guard query == publicQuery else { return }  // 그 사이 검색어가 바뀌었다 — 늦게 온 답은 버린다(로딩은 새 요청이 쥔다)
        publicLoading = false
        guard case .publicPage(let page) = result else {
            publicFailed = true
            return
        }
        let seen = Set(publicRows.map(\.id))
        publicRows += page.rows.filter { !seen.contains($0.id) }.map(markedPublic)
        publicNext = page.next
        publicLoaded = true
    }

    /// 서버 줄에 내 쪽 사실(든 그룹 · 보낸 요청)을 덧입힌다 — 서버가 모르거나 늦어도 '내 그룹'·'승인 기다리는 중'이 맞게.
    private func markedPublic(_ row: GroupPublicRowState) -> GroupPublicRowState {
        var row = row
        if items.contains(where: { $0.id == row.id }) { row.isMember = true }
        if row.pendingRequestID == nil, let request = outgoingRequests.first(where: { $0.groupID == row.id }) {
            row.pendingRequestID = request.id
        }
        return row
    }

    /// 공개 목록 · 미리보기의 [들어가기] / [가입 요청 보내기]. 들어왔으면 그 그룹 id 를 돌려준다(부르는 쪽이 그룹 화면을 연다).
    package func joinPublic(_ row: GroupPublicRowState, now: Date) async -> String? {
        guard !row.isMember, row.pendingRequestID == nil else { return nil }
        guard GroupsRules.canAddGroup(count: items.count, max: teamsMax) else {
            toast = GroupsRules.joinText(.limitTeams, teamsMax: teamsMax)
            return nil
        }
        let outcome: GroupJoinOutcome
        if let writeCall {
            if case .join(let value) = await writeCall(.joinPublic(groupID: row.id)) { outcome = value } else { outcome = .failed }
        } else {
            outcome = row.needsApproval ? .requested(requestID: "demo-\(row.id)") : .joined(groupID: row.id, name: row.name)
        }
        toast = GroupsRules.joinText(outcome, teamsMax: teamsMax)
        switch outcome {
        case .joined(let id, _), .alreadyMember(let id):
            if let index = publicRows.firstIndex(where: { $0.id == row.id }) { publicRows[index].isMember = true }
            selectOrRemember(id)
            return id
        case .requested(let requestID):
            let id = requestID ?? "pending-\(row.id)"
            if let index = publicRows.firstIndex(where: { $0.id == row.id }) { publicRows[index].pendingRequestID = id }
            if !outgoingRequests.contains(where: { $0.groupID == row.id }) {
                applyOutgoing(outgoingRequests + [GroupOutgoingRequestState(id: id, groupID: row.id, name: row.name, createdAt: now,
                                                                            photoURL: row.photoURL)])
            }
            return nil
        default:
            return nil
        }
    }

    /// 미리보기의 [요청 취소] — 그 그룹에 보낸 요청을 찾아 취소한다.
    package func cancelRequest(toGroup groupID: String) async {
        guard let request = outgoingRequests.first(where: { $0.groupID == groupID }) else { return }
        await cancelOutgoing(request.id)
    }

    /// 초대 링크 미리보기(`team_preview`). 읽기 함수가 없으면 실패. 찾은 줄에는 내 쪽 사실을 덧입힌다.
    package func preview(code raw: String) async -> GroupPreviewOutcome {
        guard let code = GroupsRules.normalizedCode(raw), let readCall else { return .failed }
        guard case .preview(let outcome) = await readCall(.preview(code: code)) else { return .failed }
        if case .found(let row) = outcome {
            if items.contains(where: { $0.id == row.id }) { return .alreadyMember(groupID: row.id) }
            return .found(markedPublic(row))
        }
        return outcome
    }

    /// [만들기]. 만들면 목록에 바로 넣고(다음 목록 읽기가 서버 값으로 덮는다) 고른 뒤 그 id 를 돌려준다 — 부르는 쪽이 초대 시트를 연다.
    package func create(_ draft: GroupCreateDraft, requestID: String, now: Date) async -> String? {
        guard createAbility == .allowed else { return nil }
        guard let name = GroupsRules.validGroupName(draft.name) else {
            toast = GroupsText.nameInvalid
            return nil
        }
        var sent = draft
        sent.name = name
        let outcome: GroupCreateOutcome
        if let writeCall {
            if case .create(let value) = await writeCall(.create(sent, requestID: requestID)) { outcome = value } else { outcome = .failed }
        } else {
            outcome = .created(groupID: "demo-\(requestID)", name: name, invite: Self.demoInvite(expiresInDays: 7, maxUses: nil, now: now))
        }
        switch outcome {
        case .created(let id, let createdName, let invite):
            if !items.contains(where: { $0.id == id }) {
                items.append(GroupChipItem(id: id, name: createdName, memberCount: 1))
                cards[id] = GroupCardState(groupID: id, name: createdName, role: .owner, isPublic: sent.isPublic, memberCount: 1)
                homes[id] = GroupHomeState(groupID: id, weeklyGoalHours: sent.weeklyGoalHours, joinNeedsApproval: sent.needsApproval,
                                           invite: invite)
            }
            setSelected(id)
            justCreatedGroupID = id
            toast = GroupsText.createdToast(createdName)
            return id
        case .notAllowed:
            createAbility = .needsSocialAccount
        case .suspended:
            createAbility = .suspended
        default:
            toast = GroupsRules.createText(outcome, teamsMax: teamsMax)
        }
        return nil
    }

    /// 〔1.0.25 · 그룹 만들 때 사진 필수 §2〕 [만들기] → (사진이 있으면) begin → 올리기 → set. 부르는 쪽은 끝날 때까지 시트를 닫지 않는다.
    /// 만들기가 실패하면 nil(사진은 시트가 그대로 든다). 사진 올리기가 실패해도 그룹은 남는다 — 만들기를 되돌리지 않고 id 를 돌려주며,
    /// 사진은 그 그룹 id 로 들어 띠 [다시 올리기]가 쓴다. 그 사이 문이 닫혔으면(`not_enabled`) 들지 않는다(띠도 없다).
    package func createWithPhoto(_ draft: GroupCreateDraft, requestID: String, now: Date, jpeg: Data?) async -> String? {
        guard let id = await create(draft, requestID: requestID, now: now) else { return nil }
        guard let jpeg, teamPhotoOpen else { return id }
        let createdToast = toast
        if await setGroupPhoto(id, jpeg: jpeg) {
            // 만든 안내('… 그룹을 만들었어요')가 사진 안내에 덮이지 않게.
            toast = createdToast
        } else if teamPhotoOpen {
            heldCreatePhotos[id] = jpeg
        }
        return id
    }

    /// 띠 [다시 올리기] — 든 사진을 고르기 없이 올린다. 성공하면 사진이 생겨 띠가 사라진다(`applyPhoto` 가 든 사진을 지운다).
    @discardableResult
    package func retryHeldCreatePhoto(_ groupID: String) async -> Bool {
        guard let jpeg = heldCreatePhotos[groupID] else { return false }
        return await setGroupPhoto(groupID, jpeg: jpeg)
    }

    #if DEBUG
    /// 데모 캡처 전용(`-AingCheckDemoPhotoBand failed`) — 만든 직후 실패 띠를 세운다.
    package func demoHoldCreatePhoto(_ groupID: String, jpeg: Data) { heldCreatePhotos[groupID] = jpeg }
    /// 〔GGL v2 · 캡처용〕 그룹 줄의 '막은 게임' 값(`MobileDemoGroups` — `-AingCheckDemoGameBlocks YES`).
    package func demoSetGameBlocks(_ groupID: String, keys: [String]) { homes[groupID]?.gameBlocks = GameBlockKey.normalized(keys) }
    #endif

    /// 그룹 화면 맨 위 사진 띠(§3).
    package func photoBand(_ groupID: String) -> GroupPhotoBand? {
        GroupsRules.photoBand(cards[groupID], photoOpen: teamPhotoOpen, holdsCreatePhoto: heldCreatePhotos[groupID] != nil)
    }

    /// 신고(명세 7-3 · 계약 §3-11). 보냈으면 true — [신고하고 차단]은 이것이 true 일 때만 차단으로 넘어간다(신고 → 차단, §13-7 11-26).
    /// 자세한 글은 1:1 신고와 같은 눈금(`ContentReportDetail` — 서버 char_length 200)으로 재고, 넘치면 보내지 않는다(잘라 보내지 않는다).
    @discardableResult
    package func report(_ target: GroupReportTarget, reason: ContentReportReason, detail raw: String?) async -> Bool {
        guard canReport else { return false }
        let text = raw ?? ""
        guard ContentReportDetail.isWithinLimit(text) else {
            toast = GroupsText.reportDetailOverflow
            return false
        }
        switch await perform(.report(target, reason, detail: ContentReportDetail.payload(text))) {
        case .ok:
            toast = GroupsText.reportDone
            return true
        case .limited:
            toast = GroupsText.reportLimited
        case .invalid:
            toast = GroupsText.invalidAction
        default:
            toast = GroupsText.retryLater
        }
        return false
    }

    // MARK: 안쪽

    private func perform(_ write: GroupWrite) async -> GroupWriteResult {
        guard let writeCall else { return .ok }
        return await writeCall(write)
    }

    private func removeRequest(_ groupID: String, _ requestID: String) {
        homes[groupID]?.requests.removeAll { $0.id == requestID }
        let pending = homes[groupID]?.requests.count ?? 0
        cards[groupID]?.pendingRequests = pending
        if let index = items.firstIndex(where: { $0.id == groupID }) { items[index].pendingRequests = pending }
    }

    private func bumpMemberCount(_ groupID: String, by delta: Int) {
        if let count = cards[groupID]?.memberCount { cards[groupID]?.memberCount = max(0, count + delta) }
        if let index = items.firstIndex(where: { $0.id == groupID }), let count = items[index].memberCount {
            items[index].memberCount = max(0, count + delta)
        }
        if let index = chatRows.firstIndex(where: { $0.id == groupID }) {
            chatRows[index].memberCount = max(0, chatRows[index].memberCount + delta)
        }
    }

    private func setMemberRole(_ groupID: String, _ userID: String, _ role: GroupCardState.Role) {
        guard let index = homes[groupID]?.members.firstIndex(where: { $0.id == userID }) else { return }
        homes[groupID]?.members[index].role = role
    }

    /// 나간 · 해산한 그룹을 화면에서 모두 뺀다(칩 · 카드 · 화면 상태 · 대화방 · 사람별 순위). 고른 그룹은 남은 첫 줄로.
    private func removeGroup(_ groupID: String) {
        items.removeAll { $0.id == groupID }
        cards[groupID] = nil
        homes[groupID] = nil
        boards[groupID] = nil
        boardFetchedAt[groupID] = nil
        boardFailedAt[groupID] = nil
        boardFetching.remove(groupID)
        chatRows.removeAll { $0.id == groupID }
        roomMessages[groupID] = nil
        roomFirstFailed.remove(groupID)
        for key in personRanking.keys where key.hasPrefix(groupID + "#") { personRanking[key] = nil }
        if selectedID == groupID || !items.contains(where: { $0.id == selectedID }) {
            setSelected(GroupsRules.resolvedSelection(saved: nil, items: items))
        }
    }

    private static func switched(_ home: GroupHomeState, _ which: GroupSwitch, _ value: Bool) -> GroupHomeState {
        var home = home
        switch which {
        case .showWork: home.prefs.showWork = value
        case .notifyMuted: home.prefs.notifyMuted = value
        case .celebrate: home.prefs.celebrate = value
        case .joinNeedsApproval: home.joinNeedsApproval = value
        case .inviteByMembers: home.inviteByMembers = value
        case .chatMuted: break  // 방 종은 대화방 줄이 쥔다(`toggleRoomMute`)
        }
        return home
    }

    private static func value(_ home: GroupHomeState, _ which: GroupSwitch) -> Bool {
        switch which {
        case .showWork: return home.prefs.showWork
        case .notifyMuted: return home.prefs.notifyMuted
        case .celebrate: return home.prefs.celebrate
        case .joinNeedsApproval: return home.joinNeedsApproval
        case .inviteByMembers: return home.inviteByMembers
        case .chatMuted: return false
        }
    }

    /// 데모(서버 없음)의 새 코드 — 링크는 서버 글자 꼴(`https://aing-check.vercel.app/g/<코드>`)을 흉내만 낸다.
    private static func demoInvite(expiresInDays: Int?, maxUses: Int?, now: Date) -> GroupInviteState {
        let letters = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
        let code = String((0..<8).map { _ in letters.randomElement()! })
        return GroupInviteState(code: code, link: "https://aing-check.vercel.app/g/\(code)",
                                expiresAt: expiresInDays.map { now.addingTimeInterval(Double($0) * 86_400) },
                                maxUses: maxUses, usedCount: 0)
    }
}
