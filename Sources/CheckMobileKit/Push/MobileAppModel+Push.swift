import CheckMobileShared
import Foundation

/// 앱 델리게이트(ios/App/AppDelegate.swift)가 부르는 푸시 공개 전달. App 폴더를 고치지 않으려고 푸시 폴더에 둔다.
public extension MobileAppModel {
    /// didFinishLaunching 에서 한 번: 알림 센터 delegate · 카테고리 등록 · 코디네이터에 시스템 어댑터 연결.
    /// DEBUG 데모 인자: `-AingCheckDemoPushPrimer YES`(로그인 뒤 설명 시트) · `-AingCheckDemoPushOpen message|gomoku_invite|feedback_reply`
    /// (로그인 뒤 그 종류의 데모 알림을 누른 것과 같은 경로로 연다).
    func installPushNotifications(arguments: [String] = ProcessInfo.processInfo.arguments) {
        #if os(iOS)
        guard push.system == nil else { return }
        let adapter = PushNotificationCenterAdapter(model: self)
        adapter.install()
        push.attach(system: adapter)
        #if DEBUG
        // 시뮬레이터 확인 전용: 권한 창(탭이 필요하다) 없이 조용한 알림 권한을 받아 `simctl push` 가 들어오게 한다.
        if context.isDemo, PushDemo.flag("-AingCheckDemoPushProvisional", in: arguments) {
            adapter.requestProvisionalAuthorizationForDemo()
        }
        #endif
        #endif
        #if DEBUG
        applyPushDemoArguments(arguments)
        #endif
    }
}

#if DEBUG
extension MobileAppModel {
    /// 데모 전용 실행 인자. 데모 조립(`-AingCheckDemo YES`)일 때만 듣는다.
    package func applyPushDemoArguments(_ arguments: [String]) {
        guard context.isDemo else { return }
        if PushDemo.flag("-AingCheckDemoPushPrimer", in: arguments) {
            push.demoForcesPrimer = true
        }
        if let raw = PushDemo.value(of: "-AingCheckDemoPushOpen", in: arguments),
           let kind = PushKind(rawValue: raw.lowercased()),
           let payload = PushPayload(json: PushDemo.payloadJSON(kind)) {
            Task { @MainActor [weak self] in
                await self?.push.handleResponse(payload, action: .open)
            }
        }
    }
}

/// 데모 · 시뮬레이터 확인용 알림 본문(서버 트리거가 만드는 모양 그대로 — SPEC-wave1 §1.5). 이름은 지어낸 값.
/// id 는 탭 데모 픽스처에 **실제로 있는 값**이다(통합 w4/int): 누르면 열리는 화면이 빈 자리("대화" 머리 · 없는 신청 · 없는 제보)가
/// 아니라 그 대화(한결 · 메시지 픽스처) · 그 신청(솜사탕 · 오목 받은함) · 답장 달린 제보(나 탭 제보 목록)로 선다.
package enum PushDemo {
    package static let peerID = "d0000000-0000-4000-8000-0000000000b1"
    package static let messageID = "d0000000-0000-4000-8000-00000000e00a"
    package static let matchID = "d0000000-0000-4000-8000-00000000a0a1"
    package static let reportID = "d0000000-0000-4000-8000-00000000fb02"
    /// 지금 탭 데모의 열린 세션(`Demo/Fixtures/now/_now` 의 work_sessions 픽스처와 같은 id).
    package static let workSessionID = "d0000000-0000-4000-8000-00000000a001"
    /// 〔A12〕 운영자 제보 알림 데모의 제보 id(지어낸 uuid).
    package static let feedbackID = "d0000000-0000-4000-8000-00000000f001"
    /// 데모 그룹(`MobileDemoGroups` two · five) — 대화방이 있는 그룹 · 내가 그룹장인 그룹.
    package static let groupID = "g-soma"
    package static let ownedGroupID = "g-weekend"

    package static func payloadJSON(_ kind: PushKind) -> Data {
        let text: String
        switch kind {
        case .message:
            text = #"{"aps":{"alert":{"title":"한결","body":"오후에 디자인 리뷰 10분만 가능할까요?"},"sound":"default","category":"MESSAGE","thread-id":"message-\#(peerID)"},"type":"message","peer_id":"\#(peerID)","message_id":"\#(messageID)"}"#
        case .gomokuInvite:
            text = #"{"aps":{"alert":{"title":"오목 신청","body":"솜사탕님이 오목 대결을 신청했어요 · 루비 5"},"sound":"default","category":"GOMOKU_INVITE","thread-id":"gomoku"},"type":"gomoku_invite","match_id":"\#(matchID)"}"#
        case .feedbackReply:
            text = #"{"aps":{"alert":{"title":"제보에 답장이 왔어요","body":"알려 주셔서 고마워요! 원인을 찾았고 다음 버전에서 고칠게요."},"sound":"default","category":"FEEDBACK_REPLY"},"type":"feedback_reply","report_id":"\#(reportID)"}"#
        case .workCheck:
            text = #"{"aps":{"alert":{"title":"아직 근무 중이에요?","body":"10분 안에 앱을 열면 근무가 이어져요"},"sound":"default","category":"WORK_CHECK","thread-id":"work-check"},"type":"work_check","session_id":"\#(workSessionID)"}"#
        // 1.0.20 — 그룹은 데모 그룹 픽스처(`MobileDemoGroups` 의 g-soma · g-weekend), 대결은 그 게임 로비가 선다(판 id 는 지어낸 값).
        case .teamChat:
            text = #"{"aps":{"alert":{"title":"호두 연구소","body":"다나: 금요일 리허설은 3시예요!"},"sound":"default","category":"TEAM_CHAT","thread-id":"team_chat:\#(groupID)"},"type":"team_chat","team_id":"\#(groupID)","team_name":"호두 연구소","message_id":"\#(messageID)","from_display_name":"다나","preview":"금요일 리허설은 3시예요!"}"#
        case .teamJoinRequest:
            text = #"{"aps":{"alert":{"title":"가입 요청","body":"유나님이 주말 스터디에 들어오고 싶어 해요"},"sound":"default","category":"TEAM_JOIN_REQUEST"},"type":"team_join_request","team_id":"\#(ownedGroupID)","team_name":"주말 스터디","request_id":"\#(matchID)","requester_display_name":"유나"}"#
        case .teamJoinResult:
            text = #"{"aps":{"alert":{"title":"가입 승인","body":"주말 스터디에 들어갔어요"},"sound":"default","category":"TEAM_JOIN_RESULT"},"type":"team_join_result","team_id":"\#(ownedGroupID)","team_name":"주말 스터디","approved":true}"#
        case .feedbackAdmin:
            text = #"{"aps":{"alert":{"title":"새 제보","body":"버그 제보 · 답할 제보 3건"},"sound":"default","category":"FEEDBACK_ADMIN","thread-id":"feedback_admin"},"type":"feedback_admin","feedback_id":"\#(feedbackID)","event":"new","count":3}"#
        case .reportDone:
            text = #"{"aps":{"alert":{"title":"신고 검토를 마쳤어요","body":"보내 주신 신고를 확인했어요. 알려 주셔서 고마워요."},"sound":"default","category":"REPORT_DONE","thread-id":"report_done"},"type":"report_done"}"#
        case .chessInvite, .tetrisInvite, .reversiInvite, .crossyDuelInvite, .alkkagiInvite, .rummyInvite, .mahjongInvite:
            let game = kind.duelGame?.rawValue ?? ""
            text = #"{"aps":{"alert":{"title":"대결 신청","body":"솜사탕님이 대결을 신청했어요 · 판돈 없이"},"sound":"default","category":"\#(kind.categoryIdentifier)","thread-id":"\#(game)"},"type":"\#(kind.rawValue)","game":"\#(game)","match_id":"\#(matchID)","from_display_name":"솜사탕","stake":0}"#
        }
        return Data(text.utf8)
    }

    static func flag(_ name: String, in arguments: [String]) -> Bool {
        value(of: name, in: arguments).map { ["yes", "1", "true"].contains($0.lowercased()) } ?? false
    }

    static func value(of name: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
}
#endif
