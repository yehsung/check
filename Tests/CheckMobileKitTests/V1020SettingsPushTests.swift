import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.20 · 명세 MS-06 · 계약 §5-2〕 나 탭 설정의 '그룹 대화방' 알림 줄 — 기기 `push_prefs.team_chat`(키가 없으면 켜짐).
/// 그룹 대화방 문(`mode == group ∧ groups_ui ∧ team_chat`)이 열렸을 때만 메시지 바로 아래에 선다(안드로이드 판 10 과 같은 자리 · 같은 글).
@MainActor
@Suite struct V1020SettingsPushTests {
    @Test("줄: 대화방 문이 열리면 메시지 바로 아래 '그룹 대화방' · 글은 안드로이드와 같다(〔1.0.25 · B02〕 가입 · 대결 줄은 V1025PushRowsTests)")
    func rows() {
        #expect(!PushKind.settingsRows(teamChatOpen: false, groupsOpen: false).contains(.teamChat))
        #expect(Array(PushKind.settingsRows(teamChatOpen: true, groupsOpen: false).prefix(2)) == [.message, .teamChat])
        #expect(PushKind.teamChat.settingTitle == "그룹 대화방")
        #expect(MeText.pushDetail(.teamChat) == "내 그룹 대화방에 새 글이 오면 알려 줘요.")
    }

    @Test("값: 키가 없으면 켜짐 · 끄면 team_chat false 를 싣고 나머지 세 칸은 그대로 · 문을 닫은 서버엔 키를 싣지 않는다")
    func prefsValue() throws {
        let unknown = PushPrefs(message: true, gomokuInvite: false, feedbackReply: true)
        #expect(PushKind.teamChat.isEnabled(in: unknown), "키가 없는데 꺼짐으로 봤다(서버는 없는 키를 켜짐으로 본다)")
        let off = PushKind.teamChat.setting(false, in: unknown)
        #expect(off == PushPrefs(message: true, gomokuInvite: false, feedbackReply: true, teamChat: false))
        #expect(!PushKind.teamChat.isEnabled(in: off))
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let sent = try JSONSerialization.jsonObject(with: encoder.encode(off)) as? [String: Bool]
        #expect(sent == ["message": true, "gomoku_invite": false, "feedback_reply": true, "team_chat": false])
        let untouched = try JSONSerialization.jsonObject(with: encoder.encode(unknown)) as? [String: Bool]
        #expect(untouched?["team_chat"] == nil, "건드리지 않은 대화방 키를 실어 보냈다")
    }

    @Test("문: 부트가 group · groups_ui · team_chat 이면 열리고, legacy 로 되돌리면 닫힌다 · 로그아웃 reset 도 닫는다")
    func gateFollowsBootstrap() async throws {
        let harness = PushHarness(label: "v1020-push-gate")
        defer { harness.tearDown() }
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        #expect(!groups.teamChatOpen)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        sync.apply(try decoder.decode(AppBootstrap.self, from: Data(V1020GroupsSyncTests.groupBoot.utf8)))
        #expect(groups.teamChatOpen)
        let noChat = #"{"status":"ok","mode":"group","features":{"groups_ui":true,"team_chat":false}}"#
        sync.apply(try decoder.decode(AppBootstrap.self, from: Data(noChat.utf8)))
        #expect(!groups.teamChatOpen, "대화방 문이 닫혔는데 알림 줄을 남겼다")
        sync.apply(try decoder.decode(AppBootstrap.self, from: Data(V1020GroupsSyncTests.groupBoot.utf8)))
        sync.apply(.legacyFallback)
        #expect(!groups.teamChatOpen)
        groups.teamChatOpen = true
        groups.reset()
        #expect(!groups.teamChatOpen)
    }

    @Test("저장: '그룹 대화방'을 끄면 set_push_prefs 에 team_chat false · 서버 답의 값으로 선다")
    func saveTeamChat() async throws {
        let harness = PushHarness(label: "v1020-push-save")
        defer { harness.tearDown() }
        await harness.launchSignedIn()
        let push = harness.push
        #expect(await baseWaitUntil { harness.model.session.pushPrefs != nil })
        #expect(push.isEnabled(.teamChat), "register_device 답에 키가 없으면 켜짐")
        harness.rpc.mutate {
            $0["set_push_prefs"] = .json(#"{"status":"ok","push_prefs":{"message":true,"gomoku_invite":false,"feedback_reply":true,"team_chat":false}}"#)
        }
        #expect(await push.setPreference(.teamChat, enabled: false))
        let body = try #require(baseRequests(host: harness.host).last { $0.rpcName == "set_push_prefs" }?.bodyText)
        let prefs = (try JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])?["p_prefs"] as? [String: Bool]
        #expect(prefs == ["message": true, "gomoku_invite": false, "feedback_reply": true, "team_chat": false], "\(body)")
        #expect(!push.isEnabled(.teamChat))
        #expect(harness.model.session.pushPrefs?.teamChat == false)
    }
}
