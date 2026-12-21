import CheckCore
import CheckMobileShared
import Foundation

// MARK: - 푸시 페이로드 · 카테고리 · 액션 (순수 — macOS 에서도 컴파일되어 swift test 로 검증한다)
//
// 서버 계약(SPEC-wave1 §1.5): 트리거가 만든 APNs 본문에 `type` 과 대상 id 를 싣는다. 앱은 `type` 으로만 가른다.
//   message        {"aps":{…,"category":"MESSAGE","thread-id":"message-<보낸 사람>"},"type":"message","peer_id":uuid,"message_id":uuid}
//   gomoku_invite  {"aps":{…,"category":"GOMOKU_INVITE","thread-id":"gomoku"},"type":"gomoku_invite","match_id":uuid}
//   feedback_reply {"aps":{…,"category":"FEEDBACK_REPLY"},"type":"feedback_reply","report_id":uuid}
//   work_check     {"aps":{…,"category":"WORK_CHECK","thread-id":"work-check"},"type":"work_check","session_id":uuid}
//                  (0.3.51 — 폰이 연 근무에 2시간 30분 동안 신호가 없을 때 서버 cron 이 한 번 보낸다. 눌러 열면 근무가 이어진다.)
// 오목 차례·결과·읽음은 푸시하지 않는다(서버가 만들지 않는다). 모르는 type·id 가 빠진 페이로드는 nil — 조용히 "지금" 탭으로 접지 않는다.
// 확성기 배너: 메시지 푸시에 최상위 `megaphone_id` 가 붙으면 확성기다 — 옵셔널로 읽고, 앞에 있으면 앱 배너로(`PushCoordinator`).
// `message_id` 는 서버가 계속 싣지만 앱은 읽지 않는다 — 그것을 쓰던 알림 액션(답장 · 읽음)을 걷어냈다(w10). 있든 없든 · 모양이 틀리든 알림은 산다.
//
// 1.0.20(그룹 개편 · 계약 §5-2 · 서버 초안 G07 · 07a): 새 열 종류. 서버는 `push__kind_min_build(kind, 'ios') = 36`(1.0.20) 이상 기기에만 보낸다.
//   team_chat          {"type":"team_chat","team_id":uuid,"team_name","message_id","from_display_name","preview"}          → 그 대화방
//   team_join_request  {"type":"team_join_request","team_id":uuid,"team_name","request_id","requester_display_name"}       → 그 그룹 가입 요청
//   team_join_result   {"type":"team_join_result","team_id":uuid,"team_name"|null,"approved":bool}                         → 승인: 그 그룹 · 거절: 내 그룹
//   chess_invite(지금 서버가 이미 보냄 — 0) · tetris_invite · reversi_invite · crossy_duel_invite · alkkagi_invite · rummy_invite · mahjong_invite
//                      {"type":…,"game","match_id":uuid,"from_display_name","stake"}(큐브 · 마작도 키는 match_id = 방 id)  → 그 게임 받은 신청
//
// 〔1.0.27 · A12 · 대표 #d_MZQz2Pczjo4n · 서버 계약 A12-feedback-notice-contract〕
//   feedback_admin  {"aps":{…,"category":"FEEDBACK_ADMIN","thread-id":"feedback_admin"},"type":"feedback_admin","feedback_id":uuid,
//                    "event":"new"|"followup","count":n}  → 운영자에게만 온다. 누르면 기기 기본 브라우저로 웹 관리 화면의 그 제보
//                    (`FeedbackAdminLink`). feedback_id 가 uuid 모양이 아니면 주소를 열지 않고 앱만 연다. 앱 안 화면은 옮기지 않는다.
//   feedback_reply 에 `close_notice:true`(답 없이 닫힌 제보의 마무리 한 줄) — 누르면 그 제보를 여는 것은 같다. 앱은 '답장'이라고 말하지 않는다
//                    (앱이 만드는 글이 없다 — 앞에서 받으면 서버 글 '제보 마무리' 그대로 시스템 배너 · '새 답장' 배지는 서버 답장 칸만 본다).
//
// 〔1.0.27 · A09 · 대표 #d_SRA5joGpIdGa · 서버 계약 B14-A09-contract〕
//   report_done     {"aps":{…,"category":"REPORT_DONE","thread-id":"report_done"},"type":"report_done"}  → 신고를 낸 사람에게 '신고 검토를 마쳤어요'.
//                    신고 id · 결과는 싣지 않는다(대표 답 '새 목록 없음') — 누르면 앱만 연다(`route` nil). 글은 서버가 정한다(앱은 그대로 보인다).
//                    끄는 줄은 따로 없다 — '제보 답장' 줄이 `feedback_reply` · `report_done` 두 키를 함께 쓴다(정보 덜기 · 계약 권장).

/// 푸시 종류(서버 `push_outbox.kind` · `client_devices.push_prefs` 의 키와 같은 이름).
///
/// `workCheck`(0.3.51)는 **끌 수 없다** — 서버 `set_push_prefs` 허용 목록에 없고(끄면 확인 없이 조용히 끝난다),
/// 그래서 나 탭 토글 목록(`configurable`)에서 빠진다. 권한 설명 시트에는 보인다(알림을 켤 이유다).
package enum PushKind: String, CaseIterable, Sendable, Hashable {
    case message
    case gomokuInvite = "gomoku_invite"
    case feedbackReply = "feedback_reply"
    case workCheck = "work_check"
    // 1.0.20 — 그룹 셋(group 모드에서만 온다) · 대결 신청 일곱(오목은 위 — 체스는 서버가 이미 보내던 종류).
    case teamChat = "team_chat"
    case teamJoinRequest = "team_join_request"
    case teamJoinResult = "team_join_result"
    case chessInvite = "chess_invite"
    case tetrisInvite = "tetris_invite"
    case reversiInvite = "reversi_invite"
    case crossyDuelInvite = "crossy_duel_invite"
    case alkkagiInvite = "alkkagi_invite"
    case rummyInvite = "rummy_invite"
    case mahjongInvite = "mahjong_invite"
    /// 〔1.0.27 · A12〕 운영자 제보 알림(새 제보 · 이어 쓰기). 서버가 운영자 기기에만 보낸다 — 앱 안 끄는 줄은 두지 않는다(`configurable` 밖).
    case feedbackAdmin = "feedback_admin"
    /// 〔1.0.27 · A09〕 신고 검토 마침(신고한 사람에게). 따로 끄는 줄이 없다 — '제보 답장' 줄을 따른다(`configurable` 밖).
    case reportDone = "report_done"

    /// 나 탭에서 켜고 끌 수 있는 종류 = 서버 `set_push_prefs` 허용 목록(근무 확인만 빠진다 — 끌 수 없다).
    /// 〔1.0.25 · B02〕 가입 요청 · 가입 결과 · 대결 신청 일곱이 더해졌다(서버는 g1_07 · g1_07a 부터 받는다 — 지금까지는 끌 길이 없었다).
    package static let configurable: [PushKind] = [.message, .teamChat, .teamJoinRequest, .teamJoinResult] + duelRows + [.feedbackReply]

    /// 대결 신청 · 방 초대 줄(게임 목록 순서 — 오목 · 체스 · 테트리스 · 뒤집기 · 길건너 · 알까기 · 큐브 · 마작).
    package static let duelRows: [PushKind] = [.gomokuInvite, .chessInvite, .tetrisInvite, .reversiInvite, .crossyDuelInvite,
                                               .alkkagiInvite, .rummyInvite, .mahjongInvite]

    /// 나 탭 설정의 토글 줄. 그룹 대화방 문이 열렸으면 메시지 바로 아래 '그룹 대화방'(1.0.20 · 명세 MS-06 · 안드로이드 판 10 과 같은 자리).
    /// 〔1.0.25 · B02〕 그룹 문(group 모드 ∧ 그룹 화면)이 열렸으면 그 아래 '가입 요청' · '가입 결과', 이어서 대결 신청 여덟, 끝에 '제보 답장'.
    /// 안드로이드는 이 종류들을 시스템 채널로 끈다(앱 안 줄 없음) — 아이폰은 종류별 시스템 스위치가 없어 앱 안 줄이 유일한 길이다.
    package static func settingsRows(teamChatOpen: Bool, groupsOpen: Bool) -> [PushKind] {
        var rows: [PushKind] = [.message]
        if teamChatOpen { rows.append(.teamChat) }
        if groupsOpen { rows += [.teamJoinRequest, .teamJoinResult] }
        return rows + duelRows + [.feedbackReply]
    }

    /// 권한 설명 시트의 줄 — 종류마다 한 줄이면 열네 줄이라, 묶어서 다섯 줄(〔1.0.25 · B02〕 '그룹' · '대결 신청'이 묶음 줄이다).
    /// 묶음 줄의 글은 `primerTitle` · `primerDetail`.
    package static let primerKinds: [PushKind] = [.message, .teamChat, .gomokuInvite, .feedbackReply, .workCheck]

    /// 설명 시트 줄 이름 — 묶음 줄('그룹' · '대결 신청')만 다르고 나머지는 설정 이름 그대로.
    package var primerTitle: String {
        switch self {
        case .teamChat: return "그룹"
        case .gomokuInvite: return "대결 신청"
        default: return settingTitle
        }
    }

    /// 설명 시트 줄 설명.
    package var primerDetail: String {
        switch self {
        case .teamChat: return "그룹 대화방에 새 글이 오거나 가입 요청 · 결과가 오면"
        case .gomokuInvite: return "누가 1:1 대결을 신청하거나 방에 초대하면"
        default: return settingDetail
        }
    }

    /// 대결 신청 푸시가 여는 게임(오목은 `gomokuInvite` 로 따로 — 수락 액션이 있다). 그 밖의 종류는 nil.
    package var duelGame: AingRoute.DuelGame? {
        switch self {
        case .chessInvite: return .chess
        case .tetrisInvite: return .tetris
        case .reversiInvite: return .reversi
        case .crossyDuelInvite: return .crossy
        case .alkkagiInvite: return .alkkagi
        case .rummyInvite: return .rummy
        case .mahjongInvite: return .mahjong
        case .message, .gomokuInvite, .feedbackReply, .workCheck, .teamChat, .teamJoinRequest, .teamJoinResult, .feedbackAdmin, .reportDone:
            return nil
        }
    }

    /// APNs `aps.category`(카테고리 등록 식별자와 같다).
    package var categoryIdentifier: String {
        switch self {
        case .message: return PushIdentifiers.messageCategory
        case .gomokuInvite: return PushIdentifiers.gomokuInviteCategory
        case .feedbackReply: return PushIdentifiers.feedbackReplyCategory
        case .workCheck: return PushIdentifiers.workCheckCategory
        case .teamChat: return "TEAM_CHAT"
        case .teamJoinRequest: return "TEAM_JOIN_REQUEST"
        case .teamJoinResult: return "TEAM_JOIN_RESULT"
        case .chessInvite: return "CHESS_INVITE"
        case .tetrisInvite: return "TETRIS_INVITE"
        case .reversiInvite: return "REVERSI_INVITE"
        case .crossyDuelInvite: return "CROSSY_DUEL_INVITE"
        case .alkkagiInvite: return "ALKKAGI_INVITE"
        case .rummyInvite: return "RUMMY_INVITE"
        case .mahjongInvite: return "MAHJONG_INVITE"
        case .feedbackAdmin: return PushIdentifiers.feedbackAdminCategory
        case .reportDone: return PushIdentifiers.reportDoneCategory
        }
    }

    /// 알림 설정 토글 이름(나 탭).
    package var settingTitle: String {
        switch self {
        case .message: return "메시지"
        case .gomokuInvite: return "오목 신청"
        case .feedbackReply: return "제보 답장"
        case .workCheck: return "근무 확인"
        case .teamChat: return "그룹 대화방"
        case .teamJoinRequest: return "가입 요청"
        case .teamJoinResult: return "가입 결과"
        case .chessInvite: return "체스 신청"
        case .tetrisInvite: return "테트리스 신청"
        case .reversiInvite: return "아잉 뒤집기 신청"
        case .crossyDuelInvite: return "1:1 길건너 신청"
        case .alkkagiInvite: return "알까기 신청"
        case .rummyInvite: return "아잉 큐브 초대"
        case .mahjongInvite: return "아잉 마작 초대"
        // 설정 줄에는 없다(운영자 전용 · `configurable` 밖). 빠짐없는 switch 라 이름만 둔다.
        case .feedbackAdmin: return "새 제보"
        case .reportDone: return "신고 검토"
        }
    }

    /// 토글 아래 한 줄 · 권한 설명 시트의 줄.
    package var settingDetail: String {
        switch self {
        case .message: return "누가 나에게 메시지를 보내면"
        case .gomokuInvite: return "누가 오목 대결을 신청하면"
        case .feedbackReply: return "보낸 제보에 답장이 오면"
        case .workCheck: return "폰으로 연 근무를 오래 확인하지 않으면"
        case .teamChat: return "그룹 대화방에 새 글이 오면"
        case .teamJoinRequest: return "누가 내 그룹에 들어오고 싶어 하면"
        case .teamJoinResult: return "보낸 가입 요청이 처리되면"
        case .chessInvite, .tetrisInvite, .reversiInvite, .crossyDuelInvite, .alkkagiInvite: return "누가 대결을 신청하면"
        case .rummyInvite, .mahjongInvite: return "누가 방에 초대하면"
        case .feedbackAdmin: return "새 제보나 이어 쓴 글이 오면"
        case .reportDone: return "보낸 신고의 검토가 끝나면"
        }
    }

    /// 설명 시트·설정 화면의 SF Symbol.
    package var systemImage: String {
        switch self {
        case .message: return "bubble.left.fill"
        case .gomokuInvite: return "circle.grid.3x3.fill"
        case .feedbackReply: return "envelope.open.fill"
        case .workCheck: return "clock.fill"
        case .teamChat: return "bubble.left.and.bubble.right.fill"
        case .teamJoinRequest, .teamJoinResult: return "person.2.fill"
        case .chessInvite, .tetrisInvite, .reversiInvite, .crossyDuelInvite, .alkkagiInvite, .rummyInvite, .mahjongInvite:
            return "gamecontroller.fill"
        case .feedbackAdmin: return "tray.full.fill"
        case .reportDone: return "checkmark.shield.fill"
        }
    }

    package func isEnabled(in prefs: PushPrefs) -> Bool {
        switch self {
        case .message: return prefs.message
        case .gomokuInvite: return prefs.gomokuInvite
        case .feedbackReply: return prefs.feedbackReply
        // 끌 수 없다(서버가 키를 받지 않는다) — 늘 켜짐.
        case .workCheck: return true
        // 그룹 대화방(1.0.20): 기기 설정 `push_prefs.team_chat` — 키가 없으면 켜짐(계약 §5-2 · 공용 층 `isTeamChatOn`).
        case .teamChat: return prefs.isTeamChatOn
        // 〔1.0.25 · B02〕 가입 · 대결 신청 — 키가 없으면 켜짐(서버 `push__has_device` 가 `is distinct from 'false'` 로 본다).
        case .teamJoinRequest: return prefs.teamJoinRequest ?? true
        case .teamJoinResult: return prefs.teamJoinResult ?? true
        case .chessInvite: return prefs.chessInvite ?? true
        case .tetrisInvite: return prefs.tetrisInvite ?? true
        case .reversiInvite: return prefs.reversiInvite ?? true
        case .crossyDuelInvite: return prefs.crossyDuelInvite ?? true
        case .alkkagiInvite: return prefs.alkkagiInvite ?? true
        case .rummyInvite: return prefs.rummyInvite ?? true
        case .mahjongInvite: return prefs.mahjongInvite ?? true
        // 앱에는 끄는 줄이 없다(서버 `push_prefs.feedback_admin` — 운영자 전용).
        case .feedbackAdmin: return true
        // '제보 답장' 줄을 따른다(같은 줄이 두 키를 함께 쓴다 — `setting`). 서버 `push_prefs.report_done` 이 false 면 서버가 보내지 않는다.
        case .reportDone: return prefs.feedbackReply
        }
    }

    package func setting(_ enabled: Bool, in prefs: PushPrefs) -> PushPrefs {
        var next = prefs
        switch self {
        case .message: next.message = enabled
        case .gomokuInvite: next.gomokuInvite = enabled
        case .feedbackReply:
            // 〔1.0.27 · A09〕 '제보 답장' 줄 하나가 신고 검토 마침도 함께 켜고 끈다(서버가 키를 모르면 조용히 버린다 — 오류 아님).
            next.feedbackReply = enabled
            next.reportDone = enabled
        case .teamChat: next.teamChat = enabled
        case .teamJoinRequest: next.teamJoinRequest = enabled
        case .teamJoinResult: next.teamJoinResult = enabled
        case .chessInvite: next.chessInvite = enabled
        case .tetrisInvite: next.tetrisInvite = enabled
        case .reversiInvite: next.reversiInvite = enabled
        case .crossyDuelInvite: next.crossyDuelInvite = enabled
        case .alkkagiInvite: next.alkkagiInvite = enabled
        case .rummyInvite: next.rummyInvite = enabled
        case .mahjongInvite: next.mahjongInvite = enabled
        // 끌 수 없다(서버가 키를 받지 않는다) · 앱에 끄는 줄이 없다(운영자 제보 알림).
        // 신고 검토 마침은 '제보 답장' 줄이 함께 쓴다(그 줄 밖에서 따로 바꾸지 않는다).
        case .workCheck, .feedbackAdmin, .reportDone: break
        }
        return next
    }
}

/// 알림 한 건이 가리키는 것(서버 페이로드를 그대로 옮긴 값).
package struct PushPayload: Equatable, Sendable {
    package enum Content: Equatable, Sendable {
        case message(peerID: String)
        case gomokuInvite(matchID: String)
        /// `report_id` 가 없으면 제보 목록으로 연다.
        case feedbackReply(reportID: String?)
        /// 근무 확인(0.3.51). `session_id` 는 참고값이다(없어도 산다) — 여는 곳은 언제나 지금 탭이다.
        case workCheck(sessionID: String?)
        /// 그룹 대화방 새 글(1.0.20).
        case groupChat(teamID: String)
        /// 내 그룹에 가입 요청이 왔다(그룹장 · 부그룹장).
        case groupJoinRequest(teamID: String)
        /// 내 가입 요청이 처리됐다. `approved` 가 없거나 모양이 틀리면 false(거절) 로 본다 — 여는 곳이 '내 그룹'이라 잘못 열어도 해가 없다.
        case groupJoinResult(teamID: String, approved: Bool)
        /// 대결 신청 · 방 초대(오목 밖 일곱).
        case duelInvite(game: AingRoute.DuelGame, matchID: String)
        /// 〔1.0.27 · A12〕 운영자 제보 알림. `feedback_id` 가 uuid 모양이 아니거나 없으면 nil(앱만 연다).
        case feedbackAdmin(feedbackID: String?)
        /// 〔1.0.27 · A09〕 신고 검토 마침 — 가리키는 것이 없다(누르면 앱만 연다).
        case reportDone
    }

    package let content: Content
    /// 확성기로 온 메시지면 그 확성기 id(서버 `push_on_message_insert` 가 `megaphone_id` 를 최상위에 싣는다 — 계약 S6).
    /// **옵셔널 키다** — 새 `PushKind` 를 만들지 않는다(완전 열거 switch·카테고리 시험·서버 `push_prefs` 가 그대로다).
    /// 옛 폰은 이 키를 모르고 평범한 메시지로 연다. 메시지가 아닌 종류에서는 읽지 않는다.
    package let megaphoneID: String?
    /// 〔1.0.27 · A12〕 제보 답장 알림에 `close_notice:true` — 운영자가 답 없이 닫았다는 마무리 한 줄(답장 칸은 그대로다).
    /// 옵셔널 키다(새 종류 아님 — 같은 `feedback_reply` · 같은 끄는 줄). 다른 종류에서는 읽지 않는다. 옛 페이로드는 false(지금 그대로).
    package let closeNotice: Bool

    package init(content: Content, megaphoneID: String? = nil, closeNotice: Bool = false) {
        self.content = content
        if case .message = content { self.megaphoneID = megaphoneID } else { self.megaphoneID = nil }
        if case .feedbackReply = content { self.closeNotice = closeNotice } else { self.closeNotice = false }
    }

    package var kind: PushKind {
        switch content {
        case .message: return .message
        case .gomokuInvite: return .gomokuInvite
        case .feedbackReply: return .feedbackReply
        case .workCheck: return .workCheck
        case .groupChat: return .teamChat
        case .groupJoinRequest: return .teamJoinRequest
        case .groupJoinResult: return .teamJoinResult
        case .feedbackAdmin: return .feedbackAdmin
        case .reportDone: return .reportDone
        case .duelInvite(let game, _):
            switch game {
            case .chess: return .chessInvite
            case .tetris: return .tetrisInvite
            case .reversi: return .reversiInvite
            case .crossy: return .crossyDuelInvite
            case .alkkagi: return .alkkagiInvite
            case .rummy: return .rummyInvite
            case .mahjong: return .mahjongInvite
            }
        }
    }

    /// 알림을 눌렀을 때 여는 화면(SPEC-ios §3 딥링크). nil = 앱 안 화면을 옮기지 않는다(〔A12〕 운영자 제보 알림 — 브라우저로 연다).
    package var route: AingRoute? {
        switch content {
        case .message(let peer): return .message(peerID: peer)
        case .gomokuInvite(let match): return .gomokuInvite(matchID: match)
        case .feedbackReply(let report): return .feedback(reportID: report)
        case .workCheck: return .now
        case .groupChat(let team): return .groupChat(teamID: team)
        case .groupJoinRequest(let team): return .groupRequests(teamID: team)
        case .groupJoinResult(let team, let approved): return approved ? .group(teamID: team) : .myGroups
        case .duelInvite(let game, let match): return .duelInvite(game: game, matchID: match)
        case .feedbackAdmin: return nil
        // 〔A09〕 갈 목록이 없다(대표 답 '새 목록 없음') — 알림을 눌러 앱이 열린 것으로 끝.
        case .reportDone: return nil
        }
    }

    /// 〔1.0.27 · A12〕 누르면 앱 밖(기기 기본 브라우저)에서 여는 주소 — 운영자 제보 알림만. uuid 가 아니었으면 nil(앱만 연다).
    package var externalURL: URL? {
        if case .feedbackAdmin(let id) = content { return FeedbackAdminLink.url(feedbackID: id) }
        return nil
    }

    /// 그룹 대화방 알림이면 그 그룹(지금 보고 있는 방이면 앞에서 띄우지 않는다).
    package var groupChatTeamID: String? {
        if case .groupChat(let team) = content { return team }
        return nil
    }

    /// 메시지 알림이면 보낸 사람(대화 상대).
    package var messagePeerID: String? {
        if case .message(let peer) = content { return peer }
        return nil
    }

    /// `UNNotificationContent.userInfo`(APNs 본문 전체) → 값. 모르는 type · 필수 id 없음 · id 모양이 틀리면 nil.
    package init?(userInfo: [AnyHashable: Any]) {
        func text(_ key: String) -> String? {
            switch userInfo[key] {
            case let value as String: return value
            // report_id 가 언젠가 bigint 로 바뀌어도 읽히게(JSON 숫자 → 문자열).
            case let value as NSNumber: return value.stringValue
            default: return nil
            }
        }
        guard let rawType = text("type")?.trimmingCharacters(in: .whitespaces).lowercased(),
              let kind = PushKind(rawValue: rawType)
        else { return nil }
        // 확성기 표식(옵셔널) — 모양이 틀리면 없는 것으로 접는다(알림은 평범한 메시지로 산다).
        megaphoneID = kind == .message ? text("megaphone_id").flatMap(Self.safeID) : nil
        // 〔A12〕 제보 마무리 표식(옵셔널) — 제보 답장에서만 읽는다. 모양이 틀리면 false(지금 그대로).
        closeNotice = kind == .feedbackReply && Self.flag(userInfo["close_notice"])
        switch kind {
        case .message:
            guard let peer = text("peer_id").flatMap(Self.safeID) else { return nil }
            content = .message(peerID: peer)
        case .gomokuInvite:
            guard let match = text("match_id").flatMap(Self.safeID) else { return nil }
            content = .gomokuInvite(matchID: match)
        case .feedbackReply:
            content = .feedbackReply(reportID: text("report_id").flatMap(Self.safeID))
        case .workCheck:
            content = .workCheck(sessionID: text("session_id").flatMap(Self.safeID))
        case .teamChat:
            guard let team = text("team_id").flatMap(Self.safeID) else { return nil }
            content = .groupChat(teamID: team)
        case .teamJoinRequest:
            guard let team = text("team_id").flatMap(Self.safeID) else { return nil }
            content = .groupJoinRequest(teamID: team)
        case .teamJoinResult:
            guard let team = text("team_id").flatMap(Self.safeID) else { return nil }
            content = .groupJoinResult(teamID: team, approved: Self.flag(userInfo["approved"]))
        case .chessInvite, .tetrisInvite, .reversiInvite, .crossyDuelInvite, .alkkagiInvite, .rummyInvite, .mahjongInvite:
            guard let game = kind.duelGame, let match = text("match_id").flatMap(Self.safeID) else { return nil }
            content = .duelInvite(game: game, matchID: match)
        case .feedbackAdmin:
            // id 가 없거나 틀려도 알림은 산다 — 누르면 앱만 연다(틀린 주소를 브라우저로 열지 않는다).
            content = .feedbackAdmin(feedbackID: text("feedback_id").flatMap(FeedbackAdminLink.uuid))
        case .reportDone:
            content = .reportDone
        }
    }

    /// JSON 참 · 거짓(`true` · 1 · "true"). 그 밖은 false.
    private static func flag(_ raw: Any?) -> Bool {
        switch raw {
        case let value as Bool: return value
        case let value as NSNumber: return value.boolValue
        case let value as String: return value.trimmingCharacters(in: .whitespaces).lowercased() == "true"
        default: return false
        }
    }

    /// APNs JSON 본문 → 값(테스트 · 데모 · `simctl push` 파일 검사).
    package init?(json: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else { return nil }
        self.init(userInfo: object)
    }

    /// id 모양 검사 — 라우트(`AingRoute`)와 같은 규칙(영문·숫자·`-`·`_`, 1~64자). 서버 uuid 는 소문자로 맞춘다.
    package static func safeID(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 64,
              trimmed.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        return trimmed.lowercased()
    }
}

/// 알림에 보이는 글(제목 = 보낸 사람 닉네임 · 본문 = 메시지). 확성기 푸시 · 〔1.0.25 · B10〕 새 글을 앱 배너로 옮길 때만 쓴다 —
/// 어댑터가 `UNNotificationContent.title/body` 로 만든다(시험·데모는 `aps.alert` 에서 읽는다).
package struct PushAlert: Equatable, Sendable {
    package let title: String?
    package let body: String?
    /// 〔1.0.26 · 배너 ···〕 알림이 도착한 시각(`UNNotification.date`). 확성기 알림을 **눌러** 다시 띄울 때 24시간 창을 재는 값이다
    /// (그 확성기를 보낸 때와 거의 같다 — 푸시 본문에는 보낸 시각이 없다). 모르면 nil(= 지금 — 지금까지와 같다).
    package let deliveredAt: Date?

    package init(title: String?, body: String?, deliveredAt: Date? = nil) {
        func clean(_ raw: String?) -> String? {
            guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return text
        }
        self.title = clean(title)
        self.body = clean(body)
        self.deliveredAt = deliveredAt
    }

    /// APNs 본문의 `aps.alert`(사전 또는 문자열) → 값. 없으면 nil.
    package init?(userInfo: [AnyHashable: Any]) {
        guard let aps = userInfo["aps"] as? [AnyHashable: Any] else { return nil }
        switch aps["alert"] {
        case let alert as [AnyHashable: Any]:
            self.init(title: alert["title"] as? String, body: alert["body"] as? String)
        case let text as String:
            self.init(title: nil, body: text)
        default:
            return nil
        }
    }
}

/// 사용자가 알림에 한 일(액션 식별자 → 뜻).
///
/// 앱을 열지 않고 도는 액션(MESSAGE 답장 · 읽음, GOMOKU_INVITE 거절)은 없다(w10 — 실기기에서 잠금 화면 답장이 실패했고, 알림을 눌러 앱에서
/// 하면 된다는 사용자 결정). **모르는 액션 식별자는 탭으로 접는다**: 시스템은 앱이 마지막으로 등록한 카테고리를 기억하므로, 새 빌드가 다시
/// 등록하기 전(업데이트 뒤 첫 실행 전)에는 옛 버튼(`MESSAGE_REPLY` · `MESSAGE_READ` · `GOMOKU_DECLINE`)이 보일 수 있고 누르면 그 식별자가
/// 새 빌드로 온다. 버리지 않고 그 화면을 연다 — 옛 답장 칸에 적은 글은 보내지 않는다(대화 화면에서 다시 보낸다).
package enum PushAction: Equatable, Sendable {
    /// 알림 본문을 눌렀다 · 모르는 액션 → 그 화면 열기.
    case open
    /// GOMOKU_INVITE "수락"(앱을 연다).
    case acceptInvite
    /// 알림 지우기 — 아무것도 하지 않는다(`customDismissAction` 카테고리에서만 오고, 지금은 그런 카테고리가 없다).
    case dismiss

    package init(actionIdentifier: String) {
        switch actionIdentifier {
        case PushIdentifiers.acceptAction: self = .acceptInvite
        case PushIdentifiers.dismissAction: self = .dismiss
        // 기본 액션(`UNNotificationDefaultActionIdentifier`) · 옛 카테고리 액션 · 앞으로 모를 액션.
        default: self = .open
        }
    }
}

/// 식별자 상수. 카테고리 이름은 서버 트리거의 `aps.category` 와 **글자까지 같아야** 액션 버튼이 붙는다(서버 변경 없음 — 이름을 바꾸지 않는다).
package enum PushIdentifiers {
    package static let messageCategory = "MESSAGE"
    package static let gomokuInviteCategory = "GOMOKU_INVITE"
    package static let feedbackReplyCategory = "FEEDBACK_REPLY"
    package static let workCheckCategory = "WORK_CHECK"
    /// 〔1.0.27 · A12〕 운영자 제보 알림(액션 없음 — 누르면 브라우저로 웹 관리 화면).
    package static let feedbackAdminCategory = "FEEDBACK_ADMIN"
    /// 〔1.0.27 · A09〕 신고 검토 마침(액션 없음 — 누르면 앱만 연다).
    package static let reportDoneCategory = "REPORT_DONE"

    package static let acceptAction = "GOMOKU_ACCEPT"

    /// `UNNotificationDismissActionIdentifier` 의 값(UserNotifications 없이 비교하려고 적어 둔다 — 테스트가 실제 상수와 같은지 확인한다).
    package static let dismissAction = "com.apple.UNNotificationDismissActionIdentifier"
}

/// 카테고리 · 액션의 **플랫폼 무관 설명**. iOS 어댑터가 이것을 `UNNotificationCategory` 로 옮긴다(등록 모양을 테스트가 못 박는다).
package struct PushActionSpec: Equatable, Sendable {
    package var identifier: String
    package var title: String
    /// 누르면 앱을 앞으로 연다.
    package var opensApp: Bool
    /// 잠금 화면에서는 기기 잠금을 풀어야 실행된다(내 계정으로 하는 일).
    package var requiresUnlock: Bool
}

package struct PushCategorySpec: Equatable, Sendable {
    package var identifier: String
    package var actions: [PushActionSpec]
}

package enum PushCategories {
    /// MESSAGE(액션 없음 — 누르면 대화) · GOMOKU_INVITE(수락 — 앱 열기) · FEEDBACK_REPLY(액션 없음) · WORK_CHECK(액션 없음 — 누르면
    /// 지금 탭. 앱을 여는 것 자체가 '아직 근무 중'이라는 답이다. 앱을 열지 않는 액션은 두지 않는다 — 계약상 금지).
    /// 액션이 없는 카테고리도 등록한다: 서버가 싣는 `aps.category` 이름을 앱이 안다는 표시이고, 옛 빌드가 등록한 버튼을 새 등록이 덮는다.
    package static let all: [PushCategorySpec] = [
        PushCategorySpec(identifier: PushIdentifiers.messageCategory, actions: []),
        PushCategorySpec(identifier: PushIdentifiers.gomokuInviteCategory, actions: [
            PushActionSpec(
                identifier: PushIdentifiers.acceptAction,
                title: PushText.acceptAction,
                opensApp: true,
                requiresUnlock: true
            ),
        ]),
        PushCategorySpec(identifier: PushIdentifiers.feedbackReplyCategory, actions: []),
        PushCategorySpec(identifier: PushIdentifiers.workCheckCategory, actions: []),
        PushCategorySpec(identifier: PushIdentifiers.feedbackAdminCategory, actions: []),
        PushCategorySpec(identifier: PushIdentifiers.reportDoneCategory, actions: []),
    ] + newKindCategories

    /// 1.0.20 새 열 종류 — 모두 액션 없음(누르면 그 화면). 대결 신청에 [수락]을 두지 않는다(안드로이드 A-17 과 같음 — 판돈 · 판 시계가
    /// 걸린 수락은 앱 안 화면에서). 이름은 서버 초안 G07 · 07a 의 `aps.category` 글자 그대로(`PushKind.categoryIdentifier`).
    private static let newKindCategories: [PushCategorySpec] = [
        PushKind.teamChat, .teamJoinRequest, .teamJoinResult, .chessInvite, .tetrisInvite, .reversiInvite,
        .crossyDuelInvite, .alkkagiInvite, .rummyInvite, .mahjongInvite,
    ].map { PushCategorySpec(identifier: $0.categoryIdentifier, actions: []) }
}

/// 포그라운드에서 알림이 왔을 때 보일지.
package enum PushPresentation: Equatable, Sendable {
    /// 배너 · 알림 센터 목록 · 소리.
    case banner
    /// 보이지 않는다(지금 보고 있는 대화의 메시지).
    case hidden
}

/// 시스템 알림 권한(UNAuthorizationStatus 를 플랫폼 무관하게 옮긴 값).
package enum PushAuthorizationStatus: String, Equatable, Sendable {
    /// 아직 읽지 않았다.
    case unknown
    case notDetermined
    case denied
    case authorized
    case provisional
    case ephemeral

    /// 알림을 받을 수 있는가(원격 등록을 할 이유가 있는가).
    package var allowsDelivery: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral: return true
        case .unknown, .notDetermined, .denied: return false
        }
    }
}

/// APNs 기기 토큰 → hex 소문자(서버 `apns_token ~ '^[0-9a-f]{32,200}$'`).
package enum PushTokenFormatter {
    package static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }
}

/// 푸시 화면 문구.
package enum PushText {
    // 액션 버튼
    package static let acceptAction = "수락"

    // 권한 설명 시트
    package static let primerTitle = "알림을 켜 둘까요?"
    package static let primerBody = "앱을 닫아 두어도 이런 소식을 바로 알려 드려요."
    /// ★ '맥'만 적는 것이 맞다: 서버 `push__at_desktop` 은 맥 입력만 푸시를 줄이고, Windows 는 표면 상수가 전부
    ///   2147483647 이라 줄이지 않는다(`20261101130000`). 그 상수를 내리는 날 이 문장도 같이 고친다.
    package static let primerMacNote = "맥에서 근무 중이고 방금 입력이 있었다면 메시지·오목 신청 알림은 폰에 보내지 않아요."
    package static let primerSettingsNote = "종류별로 끄는 것은 나 탭 설정에서 할 수 있어요."
    package static let primerAllow = "알림 켜기"
    package static let primerLater = "나중에"

    // 알림 설정(나 탭)
    package static let settingsAuthorized = "켜짐"
    package static let settingsProvisional = "조용히 받기"
    package static let settingsDenied = "꺼짐 — 설정 앱에서 켤 수 있어요"
    package static let settingsNotDetermined = "아직 켜지 않았어요"
    package static let settingsUnknown = "확인 중"
    package static let settingsOpenSystem = "설정 앱 열기"
    package static let settingsEnable = "알림 켜기"
    package static let settingsSaveFailed = "알림 설정을 저장하지 못했어요. 잠시 후 다시 시도해 주세요"
}

/// 〔1.0.27 · A12 · 대표 #d_MZQz2Pczjo4n〕 운영자 제보 알림이 여는 웹 관리 화면 주소(12-18 웹 관리 화면 담당이 정함 —
/// 로그인 전에 들어와도 로그인 뒤 그 제보가 열린다). 앱 안 웹뷰가 아니라 기기 기본 브라우저로 연다(`PushCoordinator.openExternalURL`).
package enum FeedbackAdminLink {
    package static let base = "https://aing-ops-8033e4.vercel.app/#/feedback?id="

    /// uuid 모양(8-4-4-4-12 16진)만 받는다 — 소문자로 맞춘다. 그 밖(빈 값 · 숫자 · 주소 조각)은 nil.
    package static func uuid(_ raw: String) -> String? {
        UUID(uuidString: raw.trimmingCharacters(in: .whitespacesAndNewlines)).map { $0.uuidString.lowercased() }
    }

    /// 그 제보를 여는 주소. id 가 없거나 uuid 가 아니면 nil(주소를 열지 않고 앱만 연다).
    package static func url(feedbackID: String?) -> URL? {
        guard let id = feedbackID.flatMap(uuid) else { return nil }
        return URL(string: base + id)
    }
}
