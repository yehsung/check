import CheckCore
import Foundation
import Observation

// 그룹 개편 M4(맥 화면 2) — 그룹 대화방(결정 MS-05 · MS-06, 계약 판 1 §3-6 · §13-6 A · §13-7 · 실시간 §5-1 `team_chat`).
// 그리는 쪽은 `CheckGroupChatView.swift`(그룹 화면의 `.chat` 쪽)이고, 뷰는 여기 값을 읽고 여기 함수를 부르기만 한다.
//
// 규칙(결정 그대로):
//  · 그룹마다 방 하나 · 그 그룹 사람만 읽고 쓴다(그룹원 검사는 서버). 새로 든 사람은 **들어온 뒤 글만** 본다 · 30일.
//  · 읽음 표시는 없다 — 안 읽은 수 커서(`team_chat_mark_read`)만 옮긴다. 1:1 의 '1' 같은 표시를 그리지 않는다.
//  · 글 200자(코드포인트 — 확성기와 같은 눈금) · 1분 60통(`flood`) · 조용한 시간(`blackout`) · 기본 금칙어(`forbidden_word`)는 서버가 판정한다.
//  · 그룹장도 글을 못 지운다(SF-06) — 이 화면에 지우기 단추가 없다. 운영자가 가린 글(`hidden`)은 본문을 그리지 않는다.
//  · 사진(MS-02 '사진은 누구나'): 1:1 메시지 사진과 같은 꼴로 올리고(`uploadGroupChatPhoto` → `team_chat_send_photo`) 같은 그림 캐시 ·
//    서명 주소로 본다 — `WorkTimerStoreGroupChatPhotos.swift`.
//  · 새 글 말풍선(MS-06 '맥은 말풍선'): 실시간 신호 → 안 읽은 수가 늘면 캐릭터 말풍선 한 장 — `WorkTimerStoreGroupChatBubbles.swift`.
//
// 문(두 겹, memo: client-gates-come-in-pairs): 화면 문 `showsGroupChat`(groups_ui ∧ group 모드 ∧ features.team_chat ∧ 고른 그룹)과
// 요청 문(같은 술어 — 문이 닫혀 있으면 이 파일의 어떤 함수도 서버를 부르지 않는다). legacy 서버는 네 함수 모두 not_enabled 다(§13-6 A) —
// 한 번이라도 not_enabled · 함수 없음을 들으면 이 실행 동안 입구를 숨긴다(`unavailable`).

// MARK: - 상태 한 벌

@MainActor
@Observable
final class GroupChatState {
    /// 지금 열린 방(그룹 id). nil = 대화방 화면이 닫혀 있다.
    var teamID: String?
    /// 열린 방의 글(오래된 것 먼저 — 화면은 위에서 아래로 그린다).
    var messages: [GroupChatMessage] = []
    /// 더 오래된 글 커서(서버 `next`). nil = 더 없음.
    var olderCursor: ServerCursor?
    var loading = false
    /// 이 방을 한 번이라도 받았는가(빈 목록 = '아직 글이 없어요'와 '불러오는 중'을 가른다).
    var loaded = false
    var loadFailed = false
    var loadingOlder = false
    /// 지난 글 한 쪽을 못 받았다(2026-12-05 — 단추가 없어져 실패를 [다시 시도] 줄로 보인다). 다시 받기를 시작하면 내린다.
    var olderFailed = false
    /// 지난 글을 붙인 직후 위에 맞출 글(붙기 전 맨 위 글 — 안 맞추면 맨 위에 그대로 남아 읽던 자리를 잃는다). `serial` 이 바뀔 때만 뷰가 움직인다.
    var olderAnchor: GroupChatOlderAnchor?
    /// 작성 칸. 비면 고른 사람도 비운다(보내기 성공 · 사진 보냄 · 사용자가 다 지움 — 모두 이 한 자리).
    var draft = "" {
        didSet { if draft.isEmpty, !pickedMentions.isEmpty { pickedMentions = [] } }
    }
    var sending = false
    /// 작성기 아래 한 줄(거절 · 실패). nil = 없음.
    var notice: String?
    /// 그룹별 안 읽은 수(`team_chat_unread` — 받은 적이 없으면 `team_mine.chat_unread` 를 쓴다).
    var unread: [String: Int] = [:]
    /// 안 읽은 글 가운데 나를 부른 글 수(멘션 계약 §3 `mentions_unread` — 방 알림을 꺼도 센다). 보고 있는 방 · 읽은 방은 0.
    var mentionsUnread: [String: Int] = [:]
    /// 그룹별 볼 수 있는 마지막 글(§13-7).
    var last: [String: GroupChatLastMessage] = [:]
    /// 이 서버(또는 모드)에 대화방이 없다고 들었다 — 이 실행 동안 입구를 숨긴다.
    var unavailable = false

    /// 재시도에 같은 값을 싣는 글 id(보낸 사람 + id 유일 — 두 번 올라가지 않게). 같은 글을 다시 보낼 때만 재사용한다.
    @ObservationIgnored var pendingClientMessageID: String?
    @ObservationIgnored var pendingBody: String?
    /// 방을 바꾸거나 닫을 때 올린다 — 늦게 도착한 앞 방 응답을 버린다.
    @ObservationIgnored var generation = 0
    @ObservationIgnored var unreadFetchedAt: Date?
    @ObservationIgnored var unreadFetching = false
    /// 팝오버가 닫힌 동안 `team_chat` 신호가 왔다 — 안 읽은 수는 팝오버 안에서만 보이니 그때 읽지 않고, 다음에 열 때 한 번 읽는다.
    @ObservationIgnored var unreadDirty = false
    /// 신호 묶기 — 이 시간 안에 온 신호는 한 번의 읽기로 접는다(79명 방에서 글 하나에 사람마다 한 건, 연달아 써도 한 건).
    @ObservationIgnored var signalTask: Task<Void, Never>?
    /// 묶는 간격(시험이 줄인다). 방이 열려 있으면 `GroupChatRules.signalCoalesceOpenRoom`.
    @ObservationIgnored var signalCoalesceSeconds: TimeInterval = GroupChatRules.signalCoalesce
    /// 팝오버가 닫혀 있을 때의 묶기(새 글 말풍선만 — 몇 초 늦어도 뜻이 같다). 시험이 줄인다.
    @ObservationIgnored var closedSignalCoalesceSeconds: TimeInterval = GroupChatBubbleRules.closedSignalCoalesce
    /// 팝오버가 닫혀 있을 때 읽기 사이 최소 간격(검토 chat#4 — 79명 방의 읽기 폭주를 막는다). 시험이 줄인다.
    @ObservationIgnored var closedFetchMinIntervalSeconds: TimeInterval = GroupChatBubbleRules.closedFetchMinInterval
    /// 팝오버가 닫힌 동안 신호가 왔다 — 방 화면을 연 채 닫았으면 그 방 첫 쪽이 낡았다(팝오버를 열 때 한 번 다시 읽는다).
    @ObservationIgnored var roomStaleWhileClosed = false
    /// 방마다 마지막으로 서버에 알린 읽은 자리(같은 값을 두 번 보내지 않는다).
    @ObservationIgnored var markedReadUpTo: [String: Int64] = [:]
    /// 안 읽은 수를 읽는 사이 신호가 또 왔다 — 끝나면 한 번 더 읽는다(그 글의 말풍선을 놓치지 않게).
    @ObservationIgnored var unreadTrailingSignal = false

    // ── 사진(결정 MS-02 '사진은 누구나' · 계약 §13-7) — 흐름은 `WorkTimerStoreGroupChatPhotos.swift` ──
    /// 고른 사진(미리 보기 덮개 · 보내기 전). 실패해도 남는다(다시 [보내기]). 방을 닫거나 바꾸면 내린다.
    var photoDraft: GroupChatPhotoDraft?
    /// 고른 사진을 줄이는 중(떼어 낸 작업).
    var photoPreparing = false
    /// 크게 보기(글 목록 자리 덮개). nil = 안 띄웠다.
    var photoViewer: MessagePhotoViewerItem?
    /// 이 실행 동안 사진 보내기가 닫혀 있음을 배웠다(버킷 · 함수가 없는 서버) — [사진] 단추를 숨긴다. 글은 그대로 보낸다.
    var photoSendClosed = false
    /// 사진 줄이기 작업의 순번(취소 · 다른 사진 고르기가 앞 작업의 결과를 버린다).
    @ObservationIgnored var photoPrepareToken = 0
    // ── 아잉이 이모티콘(12-01 대표 #d_BsLT4asPOLPq "그리고 나머지도 빨리 다 넣어") — 흐름은 `WorkTimerStoreGroupChatStickers.swift` ──
    /// 이모티콘 여섯 칸이 글 목록 자리에 펼쳐져 있는가(1:1 과 같은 그리드). 방을 닫거나 바꾸면 접는다.
    var stickerGridOpen = false
    /// 콕 찌르기 목록의 '그룹 대화방' 줄로 연 방인가(12-01) — [뒤로]가 그 목록으로 돌아간다(`backFromGroupPanel`). 그룹 화면을 닫으면 내린다.
    @ObservationIgnored var returnsToPoke = false

    /// 이 맥이 보낸 글 id — 새 글 말풍선이 '마지막 글이 내 글'을 가른다(그때는 보낸 사람 이름을 쓰지 않는다).
    @ObservationIgnored var sentMessageIDs: Set<Int64> = []

    // ── 그룹장 · 부그룹장 글 가리기(A46 · 맥 0.4.6) — 흐름은 `WorkTimerStoreGroupChatHide.swift` ──
    /// 확인 카드에 올린 글(nil = 카드 없음). 방을 닫거나 바꾸면 내린다.
    var hideConfirm: GroupChatHideConfirm?
    /// 서버가 `team_chat_hide` 를 모른다(404) · 그룹 모드가 아니라고 했다 — 이번 로그인 동안 메뉴를 닫는다.
    var hideClosed = false
    /// 가리기 · 다시 보이기가 날아가는 글(같은 글을 겹쳐 보내지 않는다).
    var hidingIDs: Set<Int64> = []
    /// `team_chat_update` 묶기(그 안에 온 신호는 한 번).
    @ObservationIgnored var updateSignalTask: Task<Void, Never>?
    /// 묶는 간격(시험이 줄인다).
    @ObservationIgnored var updateCoalesceSeconds: TimeInterval = GroupChatHideRules.updateCoalesce

    // ── 이모지 반응(맥 0.4.6 · 대표 #d_3wiDGkXmO7pY) — 흐름은 `WorkTimerStoreGroupChatReactions.swift` ──
    /// 서버가 `team_chat_react` 를 모른다(404) · not_enabled — 이번 로그인 동안 누르기를 닫는다(칩은 그린다).
    var reactionsClosed = false
    /// 누르기 왕복이 날아가는 글(한 글에 하나 — 그 사이 칩 · 고르개 잠금).
    var reactingIDs: Set<Int64> = []
    /// 날아가는 동안 칠한 칩(다시 읽기가 덮지 않게 글과 따로 둔다). 답이 오면 걷는다.
    var reactionPaint: [Int64: [ChatReactionChip]] = [:]
    /// 고르개를 띄운 글(nil = 닫힘).
    var reactionPickerID: Int64?
    /// 누른 사람 카드(nil = 닫힘).
    var reactionPeople: GroupChatReactionPeopleSheet?
    /// 반응 시계 — 누르기 시작 · 답 적기마다 하나 오른다. 다시 읽기는 띄운 때의 값을 쥐고, 그 뒤에 손댄 글의 반응은 덮지 않는다
    /// (날아가는 동안 띄운 다시 읽기가 답보다 늦게 와도 낡은 칩이 답을 지우지 않게).
    @ObservationIgnored var reactionClock = 0
    @ObservationIgnored var reactionTouched: [Int64: Int] = [:]

    // ── '@이름' 부르기(12-06 대표 #d_KTgASmLvh9MM · 맥 0.4.5) — 흐름은 `WorkTimerStoreGroupChatMentions.swift` ──
    /// 고른 사람 — 초안과 함께 쥔다(보내기 성공이면 비우고 · 거절이면 그대로). 어느 그룹에서 골랐는지는 `pickedMentionsTeamID`.
    var pickedMentions: [GroupChatPickedMention] = []
    @ObservationIgnored var pickedMentionsTeamID: String?
    /// 지금 열린 고르기 목록의 '@검색어'(nil = 닫힘).
    var mentionQuery: GroupChatMentionQuery?
    /// 목록에서 ↑ ↓ 로 고른 줄.
    var mentionHighlight = 0
    /// 칸 글에 남은 고른 사람(소문자 id · 고른 차례) — 10명 안내 · 흐린 줄의 재료. 바뀔 때만 쓴다.
    var mentionPresent: [String] = []
    /// ⎋ · 고른 뒤 닫은 '@검색어'(그 '@' 자리에서 같은 글로 이어 치는 동안은 다시 열지 않는다).
    @ObservationIgnored var mentionDismissed: GroupChatMentionQuery?
    /// 작성 칸 손잡이(고른 이름 넣기 · 커서 읽기).
    @ObservationIgnored let mentionEditor = CheckEditorHandle()

    // ── 새 글 말풍선(결정 MS-06 '맥은 말풍선' · NT-02) — 흐름은 `WorkTimerStoreGroupChatBubbles.swift` ──
    /// 띄울 말풍선(방마다 하나 — 같은 방에 연달아 온 글은 한 장으로 묶는다). 캐릭터 쪽(`CheckOverlayController`)이 맨 앞부터 띄우고 뺀다.
    var bubbles: [GroupChatBubble] = []
    /// 방마다 마지막으로 말풍선을 띄운 때(같은 방 말풍선 사이 간격).
    @ObservationIgnored var bubbleShownAt: [String: Date] = [:]
    /// 방마다 말풍선 기준(셈한 마지막 글 id · 그때의 안 읽은 수) — 배지 숫자(`unread`)와 따로 둔다. 같은 글을 두 번 알리지 않고,
    /// 보고 있는 방을 0 으로 접는 배지 · 보통 읽기에 흔들리지 않는다(`WorkTimerStoreGroupChatBubbles` ①).
    @ObservationIgnored var bubbleBase: [String: GroupChatBubbleBase] = [:]
    @ObservationIgnored var bubbleSerial = 0
    /// 지난 `team_chat_unread` 가 '지금 조용한 시간'이라고 했다(G10 `quiet_hours` — 옛 서버면 늘 거짓). 말풍선만 막는다(읽기는 막지 않는다 —
    /// 막으면 조용한 시간이 끝난 것을 다음 읽기로 알 길이 없다).
    @ObservationIgnored var serverQuietHours = false
    /// 지난 `team_chat_unread` 가 알림을 껐다고 한 방(G10 줄 `muted` — 폰에서 끈 것도). 내 그룹 설정(`team_mine`)과 둘 중 하나면 끈 것이다.
    @ObservationIgnored var serverMutedTeamIDs: Set<String> = []

    init() {}

    /// 방 화면만 처음으로(안 읽은 수 · 마지막 글은 그대로).
    func closeRoom() {
        teamID = nil
        messages = []
        olderCursor = nil
        loading = false
        loaded = false
        loadFailed = false
        loadingOlder = false
        olderFailed = false
        olderAnchor = nil
        notice = nil
        sending = false
        generation += 1
        roomStaleWhileClosed = false
        photoPrepareToken += 1
        if photoDraft != nil { photoDraft = nil }
        if photoPreparing { photoPreparing = false }
        if photoViewer != nil { photoViewer = nil }
        if stickerGridOpen { stickerGridOpen = false }
        if hideConfirm != nil { hideConfirm = nil }
        if reactionPickerID != nil { reactionPickerID = nil }
        if reactionPeople != nil { reactionPeople = nil }
        if !reactionPaint.isEmpty { reactionPaint = [:] }
        if !reactingIDs.isEmpty { reactingIDs = [] }
        reactionTouched = [:]
        closeMentionPicker()
    }

    /// 고르기 목록만 닫는다(고른 사람 · 초안은 그대로).
    func closeMentionPicker() {
        if mentionQuery != nil { mentionQuery = nil }
        if mentionHighlight != 0 { mentionHighlight = 0 }
        mentionDismissed = nil
    }

    /// 로그아웃 — 계정의 것을 모두 지운다.
    func reset() {
        closeRoom()
        draft = ""
        pickedMentions = []
        pickedMentionsTeamID = nil
        unread = [:]
        mentionsUnread = [:]
        last = [:]
        unavailable = false
        pendingClientMessageID = nil
        pendingBody = nil
        unreadFetchedAt = nil
        unreadFetching = false
        unreadDirty = false
        signalTask?.cancel()
        signalTask = nil
        markedReadUpTo = [:]
        unreadTrailingSignal = false
        photoSendClosed = false
        sentMessageIDs = []
        // 앞 계정의 새 글 말풍선을 다음 사람의 캐릭터가 말하지 않게(띄우는 쪽은 큐가 비면 스스로 멈춘다).
        if !bubbles.isEmpty { bubbles = [] }
        bubbleShownAt = [:]
        bubbleBase = [:]
        serverQuietHours = false
        serverMutedTeamIDs = []
        returnsToPoke = false
        hideClosed = false
        hidingIDs = []
        reactionsClosed = false
        updateSignalTask?.cancel()
        updateSignalTask = nil
    }
}

/// 지난 글을 붙인 직후 위에 맞출 글(1:1 `MessageOlderScrollAnchor` 의 대화방 짝).
struct GroupChatOlderAnchor: Equatable, Sendable {
    let serial: Int
    let messageID: Int64
}

// MARK: - 규칙 · 문구(순수 — 시험이 직접 묻는다)

enum GroupChatRules {
    /// 글 한 개 상한(계약 §1-5 — 1:1 과 같은 200자). 서버와 같은 눈금(코드포인트)으로 센다.
    static let maxLength = 200
    /// 한 쪽 글 수(계약 기본값).
    static let pageSize = 50
    /// 안 읽은 수를 다시 묻는 최소 간격(팝오버 열기 · 현황 박자). 실시간 신호는 이 간격을 기다리지 않는다(대신 `signalCoalesce` 로 묶는다).
    static let unreadThrottle: TimeInterval = 60
    /// 실시간 신호 묶기(방이 닫혀 있을 때 — 안 읽은 수만). 이 안에 온 신호는 한 번의 `team_chat_unread` 로 접는다.
    static let signalCoalesce: TimeInterval = 3
    /// 방이 열려 있을 때의 묶기 — 새 글이 늦게 보이지 않게 짧게(연달아 온 글은 첫 쪽 한 번으로).
    static let signalCoalesceOpenRoom: TimeInterval = 0.3

    static func length(_ text: String) -> Int { text.unicodeScalars.count }

    static func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 글을 오래된 것 먼저로 합친다(같은 id 는 새 값이 이긴다).
    static func merged(_ old: [GroupChatMessage], _ new: [GroupChatMessage]) -> [GroupChatMessage] {
        var byID: [Int64: GroupChatMessage] = [:]
        for message in old { byID[message.messageId] = message }
        for message in new { byID[message.messageId] = message }
        return byID.values.sorted { $0.messageId < $1.messageId }
    }

    /// 서버 상태값 → 쉬운 한 줄(영어 낱말 없이).
    static func sendMessage(_ status: RPCStatus) -> String {
        switch status {
        case .notMember: return "이 그룹 사람만 쓸 수 있어요"
        case .tooLong: return "\(maxLength)자까지 쓸 수 있어요"
        case .notText: return "보낼 글을 써 주세요"
        case .forbiddenWord: return MessageNoticeText.forbiddenWord   // 1:1 과 같은 글(한 곳)
        case .flood: return "너무 빨리 보내고 있어요. 잠시 뒤에 보내 주세요"
        case .blackout: return "지금은 조용한 시간이라 보낼 수 없어요"
        case .suspended: return MessageNoticeText.suspended
        case .notEnabled: return WorkTimerStore.groupUnavailableMessage
        case .tooManyMentions: return GroupChatMentionText.tooMany
        default: return "보내지 못했어요. 잠시 후 다시 해 주세요"
        }
    }
}

enum GroupChatCopy {
    static let buttonHelp = "그룹 대화방"
    static func title(_ groupName: String?) -> String { "\(groupName ?? "그룹") 대화방" }
    static let empty = "아직 글이 없어요. 먼저 인사해 보세요"
    static let placeholder = "그룹에 할 말"
    static let send = "보내기"
    /// 맨 위 지난 글 줄(2026-12-05 — 단추 없이 위로 올리면 저절로 받는다).
    static let olderLoading = "이전 글을 불러오는 중…"
    static let olderFailed = "이전 글을 못 불러왔어요 · 다시 시도"
    static let loading = "불러오는 중…"
    static let failed = "글을 불러오지 못했어요"
    static let retry = "다시 시도"
    static let deletedSender = "탈퇴한 사용자"
    static let unknownSender = "그룹원"
    static let hidden = "운영자가 가린 글이에요"
    /// 사진 칸이 있는데 그릴 수 없는 글(경로 모양이 다르다 — 다른 방 경로 · 새 확장자). 받기 실패와 같은 말을 쓴다.
    static let photoUnavailable = MessagePhotoText.unavailable
    /// 사진 보내기가 이 서버에 아직 없다(버킷 · 함수 없음).
    static let photoClosed = "사진 보내기는 아직 열리지 않았어요"
    /// 올리기가 거절됐고 서버가 다른 사유를 말하지 않았다(대개 한 시간 올리기 한도) — 바로 다시 보내도 같다.
    static let photoUploadRefused = "사진을 올리지 못했어요 · 잠시 뒤에 보내 주세요"
    /// 대화방 이름 말풍선(셋째 판 4-4-6 ⑥ — 대화 아래 늘 떠 있던 줄을 옮겼다).
    static let footnote = "들어온 뒤의 글만 보여요 · 30일이 지나면 지워져요"
    static let mutedNote = "이 방 알림을 꺼 두었어요"
    /// 그 줄 끝 [켜기](셋째 판 4-4-6 ⑤).
    static let unmute = "켜기"
    static let unmuteHelp = "이 방 알림 다시 받기"
}

// MARK: - 판정(화면이 묻는 것)

extension WorkTimerStore {
    /// 그룹 대화방 입구를 세우는가(두 겹 문의 화면 쪽 — 요청 쪽도 이 술어를 본다).
    var showsGroupChat: Bool {
        showsGroupScreens && isGroupMode && groupGates.teamChat && !groupChat.unavailable && currentTeamID != nil
    }

    /// 그 그룹의 안 읽은 수 — 받은 `team_chat_unread` 가 이기고, 없으면 `team_mine.chat_unread`.
    func groupChatUnread(for teamID: String) -> Int {
        if let value = groupChat.unread[teamID] { return max(0, value) }
        return max(0, myGroups.first { $0.teamId == teamID }?.chatUnread ?? 0)
    }

    /// 고른 그룹 대화방의 안 읽은 수(그룹 고르기 줄의 대화방 단추 배지). 방이 열려 있으면 0.
    var selectedGroupChatUnread: Int {
        guard showsGroupChat, let teamID = currentTeamID else { return 0 }
        if groupChat.teamID == teamID, isGroupPanelVisible { return 0 }
        return groupChatUnread(for: teamID)
    }

    /// 그 그룹에 나를 부른 안 읽은 글이 있는가(배지 앞 '@' — 방 알림을 꺼 둔 방에도). 안 읽은 글이 없으면 거짓.
    func groupChatCallsMe(teamID: String) -> Bool {
        groupChatUnread(for: teamID) > 0 && (groupChat.mentionsUnread[teamID] ?? 0) > 0
    }

    /// 고른 그룹 대화방 단추 배지 앞 '@'.
    var selectedGroupChatCallsMe: Bool {
        guard selectedGroupChatUnread > 0, let teamID = currentTeamID else { return false }
        return groupChatCallsMe(teamID: teamID)
    }

    /// 지금 열린 방이 고른 그룹의 방인가(그룹 화면 `.chat` 쪽이 떠 있다).
    var isGroupChatOpen: Bool {
        isGroupPanelVisible && groupState.panelPage == .chat && groupChat.teamID != nil
    }

    /// 그 방을 **지금 보고 있는가** — 팝오버가 떠 있고 그 방 화면이다. 팝오버만 닫으면 방 화면(`isGroupChatOpen`)은 남지만 보고 있지
    /// 않다(그동안 온 글은 커서를 안 옮긴다). 배지 0 접기와 말풍선 끄기가 같은 술어를 본다.
    func isViewingGroupChat(teamID: String) -> Bool {
        isMenuPresented && isGroupChatOpen && groupChat.teamID == teamID
    }

    /// 대화방 알림을 꺼 둔 그룹인가(방 머리에 한 줄 — 그룹 알림 끄기를 켜도 대화방 알림이 함께 꺼진다, MS-06).
    var selectedGroupChatMuted: Bool {
        guard let teamID = currentTeamID, let prefs = groupPrefs(for: teamID) else { return false }
        return prefs.chatMuted == true || prefs.notifyMuted == true
    }

    /// '이 방 알림을 꺼 두었어요 [켜기]'(셋째 판 4-4-6 ⑤). 방을 끄고 있는 칸만 되돌린다 — 대화방 알림 끄기와, 그것까지 끄는 그룹 알림 끄기.
    /// 쓰기는 내 설정의 그 스위치와 같은 문(`setMyGroupPrefs`)이다.
    @discardableResult
    func unmuteSelectedGroupChat() async -> GroupActionResult? {
        guard let teamID = currentTeamID, let prefs = groupPrefs(for: teamID) else { return nil }
        let patch = GroupPrefs(notifyMuted: prefs.notifyMuted == true ? false : nil, chatMuted: prefs.chatMuted == true ? false : nil)
        guard patch.notifyMuted != nil || patch.chatMuted != nil else { return nil }
        return await setMyGroupPrefs(teamID: teamID, patch: patch)
    }

    /// 글 한 줄의 보낸 사람 이름.
    func groupChatSenderName(_ message: GroupChatMessage) -> String {
        if message.fromDeleted == true { return GroupChatCopy.deletedSender }
        return message.from?.displayName ?? GroupChatCopy.unknownSender
    }

    /// 글마다 사진 · 별명 · 시각을 붙일지(공용 `GroupChatRuns` — 아이폰과 같은 규칙). 내 글 판정은 `isMyGroupChatMessage` 와 같은 id 를 본다.
    func groupChatRunMarks(_ messages: [GroupChatMessage]) -> [GroupChatRunMark] {
        GroupChatRuns.marks(messages, myUserID: session?.userID)
    }

    func isMyGroupChatMessage(_ message: GroupChatMessage) -> Bool {
        guard let me = session?.userID, let from = message.from?.userId else { return false }
        return from.lowercased() == me.lowercased()
    }

    /// [보내기]를 누를 수 있는가(빈 글 · 길이 넘침 · 보내는 중이면 잠금).
    var canSendGroupChat: Bool {
        let text = GroupChatRules.trimmed(groupChat.draft)
        return showsGroupChat && !groupChat.sending && !text.isEmpty && GroupChatRules.length(text) <= GroupChatRules.maxLength
    }
}

// MARK: - 흐름

extension WorkTimerStore {
    /// [대화방] — 고른 그룹의 방을 연다(그룹 화면의 `.chat` 쪽 — 다른 하위 패널과 배타는 `openGroupPanel` 이 맡는다).
    func openGroupChat() {
        guard showsGroupChat else { return }
        openGroupPanel(.chat)
    }

    /// 방 첫 쪽을 읽는다(열 때 · [다시 시도] · 실시간 신호 · 보낸 뒤). 받아 둔 이전 글은 남긴다(합침).
    func loadGroupChat() async {
        guard showsGroupChat, let teamID = currentTeamID else { return }
        if groupChat.teamID != teamID {
            groupChat.closeRoom()
            groupChat.teamID = teamID
        }
        let generation = groupChat.generation
        let sessionGen = sessionGeneration
        let reactionStartedAt = groupChat.reactionClock
        groupChat.loading = true
        groupChat.loadFailed = false
        defer { if generation == groupChat.generation { groupChat.loading = false } }
        do {
            let page = try await withSessionRetry { activeSession in
                try await service.fetchGroupChatPage(accessToken: activeSession.accessToken, teamID: teamID, before: nil,
                                                     limit: GroupChatRules.pageSize)
            }
            guard sessionGen == sessionGeneration, generation == groupChat.generation else { return }
            guard let page, page.status != .notEnabled else {
                groupChat.unavailable = true
                closeGroupPanel()
                return
            }
            if let status = page.status, status != .ok {
                if status == .notMember {
                    // 내보내졌거나 해산됐다 — 목록을 다시 읽어 다른 그룹(또는 개인)으로 옮긴다.
                    closeGroupPanel()
                    await confirmGroupMembership()
                    return
                }
                groupChat.loadFailed = true
                return
            }
            let items = keepingFreshGroupChatReactions(page.items ?? [], startedAt: reactionStartedAt)
            let firstLoad = !groupChat.loaded
            groupChat.messages = GroupChatRules.merged(groupChat.messages, items)
            if firstLoad { groupChat.olderCursor = page.next }
            groupChat.loaded = true
            await markGroupChatReadIfNeeded()
        } catch {
            guard sessionGen == sessionGeneration, generation == groupChat.generation else { return }
            if case .cancelled = classifyAuthError(error) { return }
            groupChat.loadFailed = true
        }
    }

    /// 지난 글 한 쪽(50개). 2026-12-05(#d_omR2QnNVqnc0) 단추가 없어졌다 — 위로 올려 맨 위에 닿거나 · 글이 틀에 다 들어가 올릴 수 없거나 ·
    /// [다시 시도] 줄을 누르면 대화방 뷰가 부른다(`ChatOlderAutoLoad`). 붙은 글이 있으면 붙기 전 맨 위 글을 위에 맞추라고 알린다(`olderAnchor`).
    func loadOlderGroupChat() async {
        guard showsGroupChat, let teamID = groupChat.teamID, teamID == currentTeamID, !groupChat.loadingOlder else { return }
        guard let before = groupChat.olderCursor?.int64 ?? groupChat.messages.first?.messageId, groupChat.olderCursor != nil else { return }
        let generation = groupChat.generation
        let sessionGen = sessionGeneration
        groupChat.loadingOlder = true
        if groupChat.olderFailed { groupChat.olderFailed = false }
        defer { if generation == groupChat.generation { groupChat.loadingOlder = false } }
        do {
            let page = try await withSessionRetry { activeSession in
                try await service.fetchGroupChatPage(accessToken: activeSession.accessToken, teamID: teamID, before: before,
                                                     limit: GroupChatRules.pageSize)
            }
            guard sessionGen == sessionGeneration, generation == groupChat.generation else { return }
            guard let page, (page.status ?? .ok) == .ok else {
                groupChat.olderFailed = true
                return
            }
            // 붙인 뒤 위에 맞출 글 — 붙이기 **직전** 화면 맨 위의 글(그 사이 아래에 새 글이 붙었어도 맨 위는 그대로다).
            let anchorID = groupChat.messages.first?.messageId
            let countBefore = groupChat.messages.count
            groupChat.messages = GroupChatRules.merged(groupChat.messages, page.items ?? [])
            groupChat.olderCursor = page.next
            if groupChat.messages.count > countBefore, let anchorID {
                groupChat.olderAnchor = GroupChatOlderAnchor(serial: (groupChat.olderAnchor?.serial ?? 0) + 1, messageID: anchorID)
            }
        } catch {
            guard sessionGen == sessionGeneration, generation == groupChat.generation else { return }
            if case .cancelled = classifyAuthError(error) { return }
            groupChat.olderFailed = true
        }
    }

    /// 방에서 본 마지막 글까지 읽음 커서를 옮긴다(읽음 표시는 없다 — 안 읽은 수만). 같은 자리는 두 번 보내지 않는다.
    func markGroupChatReadIfNeeded() async {
        guard showsGroupChat, let teamID = groupChat.teamID, let newest = groupChat.messages.last?.messageId else { return }
        groupChat.unread[teamID] = 0
        groupChat.mentionsUnread[teamID] = 0
        noteGroupChatReadForBubbles(teamID: teamID, upTo: newest)
        guard (groupChat.markedReadUpTo[teamID] ?? 0) < newest else { return }
        groupChat.markedReadUpTo[teamID] = newest
        _ = try? await withSessionRetry { activeSession in
            try await service.markGroupChatRead(accessToken: activeSession.accessToken, teamID: teamID, upTo: newest)
        }
    }

    /// [보내기]. 같은 글을 다시 보내면(실패 뒤 재시도) 같은 글 id 를 싣는다 — 서버가 두 번 올리지 않는다.
    @discardableResult
    func sendGroupChatDraft() async -> Bool {
        guard showsGroupChat, currentTeamID != nil, !groupChat.sending else { return false }
        let body = GroupChatRules.trimmed(groupChat.draft)
        guard !body.isEmpty else { return false }
        guard GroupChatRules.length(body) <= GroupChatRules.maxLength else {
            groupChat.notice = GroupChatRules.sendMessage(.tooLong)
            return false
        }
        return await sendGroupChatBody(body, clearsDraft: true, mentions: groupChatMentionsToSend(body))
    }

    /// 글 한 개를 보내는 문 하나(작성 칸의 글 · 아잉이 이모티콘 토큰). `clearsDraft` 면 보낸 뒤 작성 칸이 아직 그 글일 때 비운다
    /// (이모티콘은 작성 칸을 건드리지 않는다 — 쓰던 글이 그대로 남는다).
    @discardableResult
    func sendGroupChatBody(_ body: String, clearsDraft: Bool, mentions: [String] = []) async -> Bool {
        guard showsGroupChat, let teamID = currentTeamID, !groupChat.sending, !body.isEmpty else { return false }
        let clientID: String
        if groupChat.pendingBody == body, let pending = groupChat.pendingClientMessageID {
            clientID = pending
        } else {
            clientID = UUID().uuidString.lowercased()
            groupChat.pendingClientMessageID = clientID
            groupChat.pendingBody = body
        }
        let sessionGen = sessionGeneration
        groupChat.sending = true
        groupChat.notice = nil
        defer { groupChat.sending = false }
        // 답장하기(12-18) — 이 방에 띠가 서 있으면 원글 id 를 싣는다(글 · 이모티콘 모두).
        let replyID = groupChatReplyID(for: teamID)
        do {
            let response = try await withSessionRetry { activeSession in
                try await service.sendGroupChat(accessToken: activeSession.accessToken, teamID: teamID, body: body,
                                                clientMessageID: clientID, mentions: mentions, replyTo: replyID)
            }
            guard sessionGen == sessionGeneration else { return false }
            guard let response else {
                groupChat.unavailable = true
                groupChat.notice = WorkTimerStore.groupUnavailableMessage
                return false
            }
            let status = response.status ?? .ok
            // `reply_unavailable` 이면 글은 안 들어갔다 — 띠만 내리고 쓴 글은 그대로 둔다(답장하기 12-18).
            if settleGroupChatReply(status: status, sentReplyID: replyID, teamID: teamID) {
                groupChat.pendingClientMessageID = nil
                groupChat.pendingBody = nil
                return false
            }
            // 서버가 답을 줬으면(성공 · 거절) 글 id 를 버린다 — 다음 글은 새 id.
            groupChat.pendingClientMessageID = nil
            groupChat.pendingBody = nil
            guard status == .ok else {
                if status == .notEnabled { groupChat.unavailable = true }
                groupChat.notice = GroupChatRules.sendMessage(status)
                return false
            }
            if let id = response.messageId { groupChat.sentMessageIDs.insert(id) }
            if clearsDraft, GroupChatRules.trimmed(groupChat.draft) == body { groupChat.draft = "" }
            if groupChat.teamID == teamID { await loadGroupChat() }
            return true
        } catch {
            guard sessionGen == sessionGeneration else { return false }
            if case .cancelled = classifyAuthError(error) { return false }
            // 글 id 는 남긴다 — 같은 글을 다시 누르면 같은 id 로 간다(이미 올라갔어도 두 번 생기지 않는다).
            groupChat.notice = authMessage(for: error, fallback: "보내지 못했어요. 잠시 후 다시 해 주세요")
            return false
        }
    }

    /// 안 읽은 수를 다시 읽는다(팝오버가 열려 있을 때 · 60초 하한, `force` 는 실시간 신호). 문이 닫혀 있으면 0건.
    /// `fromSignal` 이면 받은 숫자로 새 글 말풍선을 세운다(MS-06 — `WorkTimerStoreGroupChatBubbles`). 읽는 중에 신호가 또 오면
    /// 끝난 뒤 한 번 더 읽는다(그 글의 말풍선을 놓치지 않게).
    func refreshGroupChatUnreadIfDue(force: Bool = false, fromSignal: Bool = false, now: Date = Date()) async {
        guard showsGroupChat, session != nil else { return }
        guard !groupChat.unreadFetching else {
            if fromSignal { groupChat.unreadTrailingSignal = true }
            return
        }
        if !force {
            guard isMenuPresented else { return }
            // 닫힌 동안 신호가 왔으면(unreadDirty) 60초 하한을 기다리지 않는다 — 연 사람이 낡은 숫자를 보지 않게.
            if !groupChat.unreadDirty, let last = groupChat.unreadFetchedAt,
               now.timeIntervalSince(last) < GroupChatRules.unreadThrottle { return }
        }
        groupChat.unreadDirty = false
        groupChat.unreadFetching = true
        groupChat.unreadFetchedAt = now
        let sessionGen = sessionGeneration
        await fetchGroupChatUnreadOnce(fromSignal: fromSignal, sessionGen: sessionGen)
        groupChat.unreadFetching = false
        // 읽는 사이 신호가 또 왔다 — 한 번 더(어느 갈래로 끝났든 — 빚을 남겨 두면 다음 보통 읽기 뒤에 엉뚱하게 갚는다).
        if groupChat.unreadTrailingSignal {
            groupChat.unreadTrailingSignal = false
            guard sessionGen == sessionGeneration, showsGroupChat else { return }
            await refreshGroupChatUnreadIfDue(force: true, fromSignal: true)
        }
    }

    /// `team_chat_unread` 한 번 → 배지 · 마지막 글(+ `fromSignal` 이면 새 글 말풍선). 문 닫힘 · 세대 변경 · 실패는 조용히 끝낸다.
    private func fetchGroupChatUnreadOnce(fromSignal: Bool, sessionGen: Int) async {
        do {
            let list = try await withSessionRetry { activeSession in
                try await service.fetchGroupChatUnread(accessToken: activeSession.accessToken)
            }
            guard sessionGen == sessionGeneration else { return }
            guard let list, list.status != .notEnabled else {
                groupChat.unavailable = true
                return
            }
            guard (list.status ?? .ok) == .ok else { return }
            let items = list.items ?? []
            // 조용한 시간 · 방 알림 끔(G10) — 말풍선 판정이 읽기 전에 맞춘다(옛 서버는 칸이 없어 거짓 · 빈 집합 = 지금과 같음).
            groupChat.serverQuietHours = list.quietHours ?? false
            groupChat.serverMutedTeamIDs = Set(items.filter { $0.muted == true }.map(\.teamId))
            // 말풍선 기준은 모든 읽기가 맞추고, 새 글 말풍선은 신호 몫 읽기만 세운다(배지 숫자와 따로 — Bubbles ①).
            noteGroupChatUnreadForBubbles(items, fromSignal: fromSignal, now: Date())
            var unread: [String: Int] = [:]
            var last: [String: GroupChatLastMessage] = [:]
            var mentions: [String: Int] = [:]
            for item in items {
                // 보고 있는 방은 0 으로 둔다(보고 있는 사이 온 글은 방이 다시 읽으며 커서를 옮긴다). 팝오버만 닫고 방 화면을 남겨 둔
                // 동안은 보고 있지 않다 — 서버 숫자 그대로(그동안 커서가 안 옮겨진다).
                unread[item.teamId] = isViewingGroupChat(teamID: item.teamId) ? 0 : max(0, item.unread ?? 0)
                if let message = item.last { last[item.teamId] = message }
                mentions[item.teamId] = isViewingGroupChat(teamID: item.teamId) ? 0 : max(0, item.mentionsUnread ?? 0)
            }
            if groupChat.unread != unread { groupChat.unread = unread }
            if groupChat.mentionsUnread != mentions { groupChat.mentionsUnread = mentions }
            if groupChat.last != last { groupChat.last = last }
        } catch {
            return
        }
    }

    /// 실시간 `team_chat` 신호(§5-1). 방이 열려 있으면 첫 쪽을 다시 읽고(읽음 커서도 옮김), 아니면 안 읽은 수(+ 새 글 말풍선).
    /// 페이로드는 믿지 않는다(이름만 온다 — RealtimeLink 원칙). 문이 닫혀 있으면 아무것도 안 한다(요청 0 · 말풍선 0).
    ///
    /// **신호마다 읽지 않는다**(검토 ui#7): 79명 방에 글 하나면 맥을 켠 그룹원 전원이 한 번씩, 연달아 쓰면 그 배수가 된다.
    ///  · 짧게 묶는다(팝오버가 열려 있고 방이 닫혀 있으면 3초, 방이 열려 있으면 0.3초, 팝오버가 닫혀 있으면 5초) — 그 안에 온 신호는 한 번.
    ///  · 팝오버가 닫혀 있으면 **말풍선을 띄울 수 있는 방이 있을 때만** 읽는다(MS-06 '맥은 말풍선' — 1:1 새 글 말풍선처럼 팝오버를
    ///    안 열어도 뜬다). 모든 방(또는 그룹) 알림을 꺼 두었거나 집중 모드면 요청 0 — 표시만 해 두고(unreadDirty) 열 때 한 번 읽는다.
    ///  · 팝오버가 닫혀 있으면 지난 읽기에서 30초가 지나야 다시 읽는다(검토 chat#4 — 그 사이 신호는 그 한 번에 접힌다).
    func handleTeamChatSignal() {
        guard showsGroupChat else { return }
        // 팝오버가 닫힌 동안의 신호 — 방 화면을 연 채 닫았으면 그 방 첫 쪽이 낡는다(닫힌 동안은 방을 다시 읽지 않는다).
        if !isMenuPresented, groupChat.teamID != nil { groupChat.roomStaleWhileClosed = true }
        guard isMenuPresented || wantsGroupChatBubbleFetch else {
            groupChat.unreadDirty = true
            return
        }
        guard groupChat.signalTask == nil else { return }
        let generation = sessionGeneration
        let delay: TimeInterval
        if !isMenuPresented {
            delay = GroupChatBubbleRules.closedSignalDelay(
                coalesce: groupChat.closedSignalCoalesceSeconds, minInterval: groupChat.closedFetchMinIntervalSeconds,
                lastFetchAt: groupChat.unreadFetchedAt, now: Date()
            )
        } else if isGroupChatOpen {
            delay = min(groupChat.signalCoalesceSeconds, GroupChatRules.signalCoalesceOpenRoom)
        } else {
            delay = groupChat.signalCoalesceSeconds
        }
        groupChat.signalTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.groupChat.signalTask = nil
            guard generation == self.sessionGeneration, self.showsGroupChat else { return }
            if self.isMenuPresented, self.isGroupChatOpen {
                await self.loadGroupChat()
                // 다른 방의 말풍선 — 그룹이 둘 이상이고 다른 방 가운데 알려도 되는 곳이 있을 때만 안 읽은 수도 읽는다.
                if self.myGroups.contains(where: { $0.teamId != self.groupChat.teamID && self.groupChatBubbleAllowed(teamID: $0.teamId) }) {
                    await self.refreshGroupChatUnreadIfDue(force: true, fromSignal: true)
                }
            } else if self.isMenuPresented || self.wantsGroupChatBubbleFetch {
                await self.refreshGroupChatUnreadIfDue(force: true, fromSignal: true)
            } else {
                self.groupChat.unreadDirty = true
            }
        }
    }

    /// 팝오버를 열었다(`setMenuPresented(true)`) — 닫힌 동안의 신호를 열린 팝오버 규칙으로 다시 친다. 문이 닫혀 있으면 아무것도 안 한다
    /// (legacy 요청 0).
    ///  · 닫힌 팝오버의 긴 기다림(최대 30초)으로 미뤄 둔 읽기가 있으면 거두고 짧은 묶기로 다시 건다(연 사람이 낡은 배지를 보지 않게 —
    ///    방 화면이 열려 있으면 그 방 첫 쪽, 아니면 안 읽은 수).
    ///  · 방 화면을 연 채 닫았고 그동안 신호가 왔으면 그 방 첫 쪽을 다시 읽는다(말풍선을 보고 열었는데 방에 그 글이 없지 않게 —
    ///    읽음 커서도 이때 옮긴다). 신호가 없었으면 0건.
    func noteGroupChatMenuPresented() {
        guard showsGroupChat else { return }
        let stale = groupChat.roomStaleWhileClosed
        groupChat.roomStaleWhileClosed = false
        if let pending = groupChat.signalTask {
            pending.cancel()
            groupChat.signalTask = nil
            handleTeamChatSignal()
            return
        }
        guard stale, isGroupChatOpen else { return }
        Task { @MainActor [weak self] in await self?.loadGroupChat() }
    }
}
