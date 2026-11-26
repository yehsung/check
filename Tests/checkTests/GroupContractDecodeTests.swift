import Foundation
import Testing
@testable import CheckCore

/// 계약서(r4/server-contract.md) 예 JSON 을 서비스와 같은 디코더·인코더 설정으로 읽고 써 본다.
@Suite struct GroupContractDecodeTests {
    static var decoder: JSONDecoder { let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d }
    static var encoder: JSONEncoder { let e = JSONEncoder(); e.keyEncodingStrategy = .convertToSnakeCase; e.outputFormatting = .sortedKeys; return e }

    static func json(_ text: String) -> Data { Data(text.utf8) }
    static func encoded<T: Encodable>(_ value: T) throws -> String { String(decoding: try encoder.encode(value), as: UTF8.self) }

    @Test("app_bootstrap 계약 예(c:391-396) — 칸 전부 · 모르는 키 버림 · 문 판정")
    func bootstrapExample() throws {
        let body = """
        {"status":"ok","contract":1,"mode":"legacy","gate":"off","switch_at":null,
         "release":{"min_build":0,"latest_build":142,"latest_version":"0.3.89","download_url":null},
         "features":{"groups_ui":false,"team_chat":false,"global_rank":false,"social_login":false,"stake_free":false,"brand_new":true},
         "me":{"can_create_team":true,"age_confirmed":false,"display_name_pending":false,
               "token_consent_needed":true,"suspended":null,"is_admin":false},
         "limits":{"teams_max":5,"team_member_cap_default":50},"future_block":{"x":1}}
        """
        let b = try Self.decoder.decode(AppBootstrap.self, from: Self.json(body))
        #expect(b.status == .ok)
        #expect(b.status == "ok", "글자 비교도 된다(ExpressibleByStringLiteral)")
        #expect(b.contract == 1)
        #expect(b.resolvedMode == .legacy)
        #expect(b.release?.latestBuild == 142)
        #expect(b.me?.canCreateTeam == true)
        #expect(b.me?.tokenConsentNeeded == true)
        #expect(b.limits?.teamMemberCapDefault == 50)
        let gates = GroupGates(bootstrap: b)
        #expect(gates.groupsUI == false)
        #expect(gates.personWorkKeys == false)

        let group = try Self.decoder.decode(AppBootstrap.self, from: Self.json(#"{"status":"ok","mode":"group","features":{"groups_ui":true}}"#))
        let g = GroupGates(bootstrap: group)
        #expect(g.groupsUI && g.isGroupMode)
        // 계약 판 1 §13-2 ◇41: 사람 키 근무 쓰기는 모드가 아니라 `features.person_work` 칸이 정한다 — 칸이 없으면 팀 키(언제나 안전).
        #expect(!g.personWorkKeys, "person_work 칸 없이 사람 키로 갔다")
        let withFlag = try Self.decoder.decode(AppBootstrap.self, from: Self.json(#"{"status":"ok","mode":"group","server_bundle":2,"features":{"groups_ui":true,"person_work":true}}"#))
        #expect(GroupGates(bootstrap: withFlag).personWorkKeys)
        #expect(g.teamChat == false, "없는 키는 false")

        let weird = try Self.decoder.decode(AppBootstrap.self, from: Self.json(#"{"mode":"hybrid"}"#))
        #expect(weird.resolvedMode == .legacy, "모르는 모드 = legacy")
        #expect(weird.mode?.rawValue == "hybrid", "원문은 지우지 않고 들고 있다")
    }

    @Test("team_mine 한 줄 계약 예(c:437-441)")
    func teamMineRow() throws {
        let body = """
        {"status":"ok","mode":"group","teams":[{"team_id":"t1","name":"소마","role":"member","visibility":"private","join_policy":"approval",
         "admin_managed":true,"member_count":79,"member_cap":200,"weekly_goal_hours":60,"joined_at":"2026-12-01T00:00:00.123456+00:00",
         "prefs":{"show_work":true,"notify_muted":false,"chat_muted":false,"celebrate":true},
         "invite":null,"pending_requests":0,"chat_unread":4},
         {"team_id":"t2","role":"vice_captain","invite":{"code":"ABCD","expires_at":null,"max_uses":null,"uses":0,"link":"https://example.invalid/g/ABCD"}}]}
        """
        let list = try Self.decoder.decode(GroupList.self, from: Self.json(body))
        #expect(list.groups.count == 2)
        let soma = list.groups[0]
        #expect(soma.role == .member)
        #expect(soma.visibility == .private)
        #expect(soma.joinPolicy == .approval)
        #expect(soma.prefs?.showWork == true)
        #expect(soma.chatUnread == 4)
        #expect(soma.joinedAt?.date != nil, "마이크로초 timestamptz 도 읽는다")
        #expect(list.groups[1].role?.rawValue == "vice_captain", "모르는 역할도 디코드는 산다")
        #expect(list.groups[1].role?.canEditGoal == false)
        #expect(list.groups[1].invite?.link?.hasSuffix("/g/ABCD") == true)
    }

    @Test("team_status_board 계약 예(c:464-469) — 근무 숨김 줄")
    func statusBoard() throws {
        let body = """
        {"status":"ok","team":{"team_id":"t1","name":"우리","weekly_goal_hours":40,"member_count":12,"my_role":"owner"},
         "week_start":"2026-11-30","now":"2026-12-01T01:02:03Z",
         "members":[{"user_id":"u1","display_name":"가","avatar_url":"https://x/a.jpg","character":"fox","status_message":"…",
           "role":"member","center":null,"focus_mode":false,
           "work":{"visible":true,"is_working":true,"working_since":"2026-12-01T00:00:00Z","today_seconds":12345,"week_seconds":56789,"stale":false}},
          {"user_id":"u2","display_name":"나","role":"deputy","work":{"visible":false,"is_working":null}},
          {"user_id":"u3","display_name":"정지된 사람"}]}
        """
        let board = try Self.decoder.decode(GroupBoard.self, from: Self.json(body))
        #expect(board.team?.myRole == .owner)
        #expect(board.members?.count == 3)
        #expect(board.members?[0].work?.weekSeconds == 56789)
        #expect(board.members?[0].avatarUrl == "https://x/a.jpg", "avatar_url → avatarUrl(avatarURL 이면 nil)")
        #expect(board.members?[1].work?.isVisible == false)
        #expect(board.members?[2].work == nil)
        #expect(board.members?[0].card.userId == "u1")
    }

    @Test("team_league · team_person_ranking — 사람 줄이 중첩이든 펼침이든")
    func leagueAndPersonRank() throws {
        let league = try Self.decoder.decode(LeaguePage.self, from: Self.json("""
        {"status":"ok","week_start":"2026-11-30","min_visible":3,"rows":[{"team_id":"t1","name":"우리","visible_members":4,"avg_seconds":100,
         "total_seconds":400,"working_count":1,"weekly_goal_hours":40,"is_mine":true,"rank":1}]}
        """))
        #expect(league.rows?.first?.isMine == true)
        #expect(league.minVisible == 3)

        let nested = try Self.decoder.decode(PersonRankPage.self, from: Self.json(#"{"status":"ok","rows":[{"person":{"user_id":"u1","display_name":"가"},"week_seconds":10,"rank":1}]}"#))
        let flat = try Self.decoder.decode(PersonRankPage.self, from: Self.json(#"{"status":"ok","rows":[{"user_id":"u1","display_name":"가","week_seconds":10,"rank":1}]}"#))
        #expect(nested.rows == flat.rows)
        let early = try Self.decoder.decode(PersonRankPage.self, from: Self.json(#"{"status":"ok","rows":[]}"#))
        #expect(early.rows?.isEmpty == true)
    }

    @Test("대화방 — bigint id · 커서는 정수든 글자든")
    func chat() throws {
        let page = try Self.decoder.decode(GroupChatPage.self, from: Self.json("""
        {"status":"ok","items":[{"message_id":9007199254740991,"from":null,"from_deleted":true,"body":"안녕","photo":null,"created_at":"2026-12-01T00:00:00Z","hidden":false}],"next":12}
        """))
        #expect(page.items?.first?.messageId == 9_007_199_254_740_991)
        #expect(page.items?.first?.fromDeleted == true)
        #expect(page.next?.int64 == 12)
        let textCursor = try Self.decoder.decode(PublicGroupPage.self, from: Self.json(#"{"status":"ok","items":[],"next":"opaque-abc"}"#))
        #expect(textCursor.next == .text("opaque-abc"))
        #expect(GroupChatPhotoPath.objectPath(teamID: "T", userID: "U", fileID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
                == "t/u/00000000-0000-0000-0000-000000000001.jpg")
    }

    @Test("막기 판정 — 순수 함수 표")
    func updateGate() throws {
        let ok = ClientRelease(status: "ok", platform: "macos", minBuild: 150, latestBuild: 150)
        #expect(UpdateGate.decide(myBuild: 142, release: ok, bootstrap: nil, refusal: nil) != .open)
        #expect(UpdateGate.decide(myBuild: 150, release: ok, bootstrap: nil, refusal: nil) == .open)
        #expect(UpdateGate.decide(myBuild: nil, release: ok, bootstrap: nil, refusal: nil) == .open, "빌드 모름 = 판 비교로는 안 막음")
        let unknown = ClientRelease(status: "unknown_platform", minBuild: 999)
        #expect(UpdateGate.decide(myBuild: 142, release: unknown, bootstrap: nil, refusal: nil) == .open, "옛 서버의 macos = 막지 않음")
        var boot = AppBootstrap(status: .ok)
        boot.release = .init(minBuild: 143)
        #expect(UpdateGate.decide(myBuild: 142, release: nil, bootstrap: boot, refusal: nil) != .open)
        let latch = UpdateRequiredLatch()
        latch.trip(message: "새 버전으로 업데이트해야 쓸 수 있어요. 메뉴의 업데이트를 눌러 주세요.")
        guard case .blocked(let block) = UpdateGate.decide(myBuild: nil, release: nil, bootstrap: nil, refusal: latch.snapshot) else {
            Issue.record("426 걸쇠면 막는다"); return
        }
        #expect(block.reason == .serverRefused)
        #expect(block.serverMessage?.hasPrefix("새 버전") == true)
        #expect(UpdateGate.contractAhead(release: ClientRelease(status: "ok"), bootstrap: AppBootstrap(contract: 2)))
    }

    @Test("머리글 — 같은 호스트에만 · 빌드 모르면 없음")
    func header() throws {
        let project = URL(string: "https://abc.supabase.co")!
        #expect(AingClientIdentity.shouldAttach(to: URL(string: "https://abc.supabase.co/rest/v1/rpc/team_mine")!, projectURL: project))
        #expect(!AingClientIdentity.shouldAttach(to: URL(string: "https://api.github.com/repos")!, projectURL: project))
        #expect(AingClientIdentity.from(info: ["CFBundleVersion": "142"], platform: .macos)?.headerValue == "macos/142")
        #expect(AingClientIdentity.from(info: ["CFBundleVersion": "0"], platform: .ios) == nil)
        #expect(AingClientIdentity.from(info: [:], platform: .ios) == nil)
    }

    // 요청 본문 · 순위 봉투 · 근무 쓰기 키 · 계정/푸시 설정 시험은 그 타입을 옮기는 커밋(④·⑤)에서 더한다(초안 ContractDecodeTests 에 있음).
}
