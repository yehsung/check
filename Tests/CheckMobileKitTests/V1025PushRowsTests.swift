import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.25 · B02〕 나 탭 알림 설정에 가입 요청 · 가입 결과 · 대결 신청 일곱을 끄는 줄 — 판 나누기 #d_yqxZzEGZ7LPn 1.0.25 몫.
// 정본: `.claude/feature-survey-1206/HANDOFF-추천11-기기별.md` B02. 서버는 이미 받는다(set_push_prefs 허용 키 — g1_07 §11 가입 둘 ·
// 20261005160000 체스 · g1_07a §5b 여섯 · 보낸 boolean 키만 병합). 안드로이드는 이 종류들을 시스템 채널로 끈다(앱 안 줄 없음) —
// 아이폰은 종류별 시스템 스위치가 없어 앱 안 줄이 유일한 길이다.
//
// 이 파일이 재는 것:
//  ① 줄: 메시지 · (대화방 문) 그룹 대화방 · (그룹 문) 가입 요청 · 가입 결과 · 대결 여덟(게임 목록 순) · 제보 답장. 근무 확인은 없다
//  ② 값: 키가 없으면 켜짐 · 끄면 그 키 하나만 false 로 싣고 건드리지 않은 새 키는 싣지 않는다(서버 병합 — 옛 값이 살아남는다)
//  ③ 받기: register_device · set_push_prefs 응답의 새 키를 읽는다 · 모르는 꼴은 켜짐
//  ④ 저장: 대결 줄을 끄면 set_push_prefs 본문에 그 키 · 답의 값으로 선다
//  ⑤ 그룹 문: 부트가 group ∧ groups_ui 면 열림 · legacy · reset 이면 닫힘
//  ⑥ 설명 시트: 다섯 줄(메시지 · 그룹 · 대결 신청 · 제보 답장 · 근무 확인) · 묶음 줄 글
//  ⑦ 글: 대결 줄 설명에 게임 이름(여덟 줄이 같은 글이 아니다)

@MainActor
@Suite struct V1025PushRowsTests {
    static let duels: [PushKind] = [.gomokuInvite, .chessInvite, .tetrisInvite, .reversiInvite, .crossyDuelInvite,
                                    .alkkagiInvite, .rummyInvite, .mahjongInvite]

    @Test("① 줄: 문 둘이 닫혀 있으면 메시지 · 대결 여덟 · 제보 답장 · 열리면 대화방 · 가입 둘이 메시지 아래 · 근무 확인은 없다")
    func rows() {
        #expect(PushKind.settingsRows(teamChatOpen: false, groupsOpen: false) == [.message] + Self.duels + [.feedbackReply])
        #expect(PushKind.settingsRows(teamChatOpen: true, groupsOpen: false) == [.message, .teamChat] + Self.duels + [.feedbackReply])
        #expect(PushKind.settingsRows(teamChatOpen: false, groupsOpen: true)
                == [.message, .teamJoinRequest, .teamJoinResult] + Self.duels + [.feedbackReply])
        let all = PushKind.settingsRows(teamChatOpen: true, groupsOpen: true)
        #expect(all == [.message, .teamChat, .teamJoinRequest, .teamJoinResult] + Self.duels + [.feedbackReply])
        #expect(Set(all) == Set(PushKind.configurable), "설정 줄 전체가 끌 수 있는 목록과 다르다")
        #expect(PushKind.configurable.count == 13)
        // 〔1.0.27 · A12〕 운영자 제보 알림도 앱 줄이 없다(운영자 전용 — 서버 push_prefs 로만).
        // 〔1.0.27 · A09〕 신고 검토 마침도 따로 줄이 없다('제보 답장' 줄이 함께 켜고 끈다).
        #expect(Set(PushKind.configurable) == Set(PushKind.allCases).subtracting([.workCheck, .feedbackAdmin, .reportDone]), "서버 허용 키와 다르다(근무 확인 · 운영자 제보 · 신고 검토만 빠진다)")
        #expect(PushKind.duelRows == Self.duels)
    }

    @Test("② 값: 새 아홉 키는 없으면 켜짐 · 끄면 그 키 하나만 false · 건드리지 않은 새 키는 본문에 없다 · 다시 켜면 true")
    func valueAndEncoding() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let base = PushPrefs(message: true, gomokuInvite: false, feedbackReply: true)
        let untouched = try JSONSerialization.jsonObject(with: encoder.encode(base)) as? [String: Bool]
        #expect(untouched == ["message": true, "gomoku_invite": false, "feedback_reply": true], "옛 세 칸만 보내던 바이트가 바뀌었다")
        let newKinds: [PushKind] = [.teamJoinRequest, .teamJoinResult, .chessInvite, .tetrisInvite, .reversiInvite,
                                    .crossyDuelInvite, .alkkagiInvite, .rummyInvite, .mahjongInvite]
        for kind in newKinds {
            #expect(kind.isEnabled(in: base), "\(kind): 키가 없는데 꺼짐으로 봤다(서버는 없는 키를 켜짐으로 본다)")
            let off = kind.setting(false, in: base)
            #expect(!kind.isEnabled(in: off), "\(kind)")
            for other in PushKind.allCases where other != kind {
                #expect(other.isEnabled(in: off) == other.isEnabled(in: base), "\(kind) 를 껐는데 \(other) 가 바뀌었다")
            }
            let sent = try JSONSerialization.jsonObject(with: encoder.encode(off)) as? [String: Bool]
            #expect(sent == ["message": true, "gomoku_invite": false, "feedback_reply": true, kind.rawValue: false], "\(kind): \(String(describing: sent))")
            #expect(kind.isEnabled(in: kind.setting(true, in: off)))
        }
        #expect(PushKind.workCheck.setting(false, in: base) == base, "근무 확인은 끌 수 없다")
    }

    @Test("③ 받기: 응답의 새 키를 읽는다(꺼짐 · 켜짐) · 모르는 꼴(글자)은 켜짐 · 없는 키는 켜짐")
    func decoding() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let json = #"{"message":true,"gomoku_invite":true,"feedback_reply":true,"chess_invite":false,"crossy_duel_invite":false,"#
            + #""team_join_request":false,"mahjong_invite":true,"rummy_invite":"no"}"#
        let prefs = try decoder.decode(PushPrefs.self, from: Data(json.utf8))
        #expect(!PushKind.chessInvite.isEnabled(in: prefs))
        #expect(!PushKind.crossyDuelInvite.isEnabled(in: prefs))
        #expect(!PushKind.teamJoinRequest.isEnabled(in: prefs))
        #expect(PushKind.mahjongInvite.isEnabled(in: prefs))
        #expect(prefs.mahjongInvite == true)
        #expect(PushKind.rummyInvite.isEnabled(in: prefs), "모르는 꼴을 꺼짐으로 봤다")
        #expect(PushKind.tetrisInvite.isEnabled(in: prefs) && prefs.tetrisInvite == nil)
        #expect(PushKind.teamJoinResult.isEnabled(in: prefs) && prefs.teamJoinResult == nil)
    }

    @Test("④ 저장: '체스 신청'을 끄면 set_push_prefs 에 chess_invite false(나머지 새 키는 없음) · 답의 값으로 선다")
    func saveDuelRow() async throws {
        let harness = PushHarness(label: "v1025-push-duel-save")
        defer { harness.tearDown() }
        await harness.launchSignedIn()
        let push = harness.push
        #expect(await baseWaitUntil { harness.model.session.pushPrefs != nil })
        #expect(push.isEnabled(.chessInvite), "register_device 답에 키가 없으면 켜짐")
        harness.rpc.mutate {
            $0["set_push_prefs"] = .json(#"{"status":"ok","push_prefs":{"message":true,"gomoku_invite":true,"feedback_reply":true,"chess_invite":false}}"#)
        }
        #expect(await push.setPreference(.chessInvite, enabled: false))
        let body = try #require(baseRequests(host: harness.host).last { $0.rpcName == "set_push_prefs" }?.bodyText)
        let prefs = (try JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any])?["p_prefs"] as? [String: Bool]
        #expect(prefs?["chess_invite"] == false, "\(body)")
        for key in ["team_join_request", "team_join_result", "tetris_invite", "reversi_invite", "crossy_duel_invite",
                    "alkkagi_invite", "rummy_invite", "mahjong_invite"] {
            #expect(prefs?[key] == nil, "건드리지 않은 \(key) 를 실어 보냈다 — 다른 기기에서 꺼 둔 값을 되살린다")
        }
        #expect(!push.isEnabled(.chessInvite))
        #expect(harness.model.session.pushPrefs?.chessInvite == false)
        #expect(push.isEnabled(.tetrisInvite))
    }

    @Test("⑤ 그룹 문: 부트가 group ∧ groups_ui 면 '가입' 두 줄 문이 열리고 · legacy · groups_ui 꺼짐 · reset 이면 닫힌다")
    func joinGateFollowsBootstrap() async throws {
        let harness = PushHarness(label: "v1025-push-join-gate")
        defer { harness.tearDown() }
        await harness.launchSignedIn()
        harness.model.groupsSync?.deactivate()
        let sync = try #require(harness.model.groupsSync)
        let groups = harness.model.groups
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        sync.apply(try decoder.decode(AppBootstrap.self, from: Data(V1020GroupsSyncTests.groupBoot.utf8)))
        #expect(groups.joinPushOpen)
        let noUI = #"{"status":"ok","mode":"group","features":{"groups_ui":false}}"#
        sync.apply(try decoder.decode(AppBootstrap.self, from: Data(noUI.utf8)))
        #expect(!groups.joinPushOpen, "그룹 화면 문이 닫혔는데 가입 알림 줄을 남겼다")
        sync.apply(try decoder.decode(AppBootstrap.self, from: Data(V1020GroupsSyncTests.groupBoot.utf8)))
        sync.apply(.legacyFallback)
        #expect(!groups.joinPushOpen)
        groups.joinPushOpen = true
        groups.reset()
        #expect(!groups.joinPushOpen, "로그아웃이 가입 알림 줄 문을 닫지 않았다")
    }

    @Test("⑥ 설명 시트: 다섯 줄 · '그룹' · '대결 신청'이 묶음 줄 · 나머지는 설정 이름 그대로")
    func primer() {
        #expect(PushKind.primerKinds == [.message, .teamChat, .gomokuInvite, .feedbackReply, .workCheck])
        #expect(PushKind.primerKinds.map(\.primerTitle) == ["메시지", "그룹", "대결 신청", "제보 답장", "근무 확인"])
        #expect(PushKind.teamChat.primerDetail == "그룹 대화방에 새 글이 오거나 가입 요청 · 결과가 오면")
        #expect(PushKind.gomokuInvite.primerDetail == "누가 1:1 대결을 신청하거나 방에 초대하면")
        #expect(PushKind.message.primerDetail == PushKind.message.settingDetail)
        #expect(PushKind.workCheck.primerDetail == PushKind.workCheck.settingDetail)
        // 설정 줄 이름은 묶음과 상관없다.
        #expect(PushKind.gomokuInvite.settingTitle == "오목 신청")
        #expect(PushKind.teamChat.settingTitle == "그룹 대화방")
    }

    @Test("⑦ 글: 대결 줄 이름 · 설명이 서로 다르고 설명에 게임 이름이 든다 · 체스 설명은 안드로이드와 같다")
    func texts() {
        let titles = Self.duels.map(\.settingTitle)
        #expect(Set(titles).count == titles.count)
        let details = Self.duels.map { MeText.pushDetail($0) }
        #expect(Set(details).count == details.count, "대결 줄 설명이 겹친다 — 어느 줄이 무엇인지 못 가른다")
        #expect(MeText.pushDetail(.chessInvite) == "1:1 체스 대결 신청이 오면 알려 줘요.")
        #expect(MeText.pushDetail(.tetrisInvite).contains("테트리스"))
        #expect(MeText.pushDetail(.reversiInvite).contains("뒤집기"))
        #expect(MeText.pushDetail(.crossyDuelInvite).contains("길건너"))
        #expect(MeText.pushDetail(.alkkagiInvite).contains("알까기"))
        #expect(MeText.pushDetail(.rummyInvite).contains("큐브"))
        #expect(MeText.pushDetail(.mahjongInvite).contains("마작"))
        #expect(MeText.pushDetail(.teamJoinRequest) == "누가 내 그룹에 들어오고 싶어 하면 알려 줘요.")
        #expect(MeText.pushDetail(.teamJoinResult) == "보낸 가입 요청이 처리되면 알려 줘요.")
    }

    @Test("배선: 설정 화면이 두 문을 넘겨 줄을 세운다 · 설명 시트가 묶음 글을 쓴다(주석 걷기)")
    func wiring() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func code(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line) }
                .joined(separator: "\n")
        }
        let settings = try code("Sources/CheckMobileKit/Me/MeSettingsView.swift")
        #expect(settings.contains("PushKind.settingsRows(teamChatOpen: store.context.links.groups?.teamChatOpen == true,"))
        #expect(settings.contains("groupsOpen: store.context.links.groups?.joinPushOpen == true)"))
        let primer = try code("Sources/CheckMobileKit/Push/PushPermissionPrimerView.swift")
        #expect(primer.contains("Text(kind.primerTitle)") && primer.contains("Text(kind.primerDetail)"))
        #expect(!primer.contains("kind.settingTitle") && !primer.contains("kind.settingDetail"))
    }
}
