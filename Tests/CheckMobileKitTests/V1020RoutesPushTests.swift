import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.20 그룹 · 대결 신청 라우트(안드로이드 판 10 과 같은 글자 — check 개발 11-26)와 새 푸시 열 종류(계약 §5-2 · 서버 초안 G07 · 07a).
@MainActor
@Suite struct V1020RoutesPushTests {
    // MARK: - 라우트 글자

    @Test("안드로이드 판 10 의 라우트 글자 열 개가 같은 뜻으로 읽힌다(aingcheck:// 와 데모 표기 둘 다)")
    func androidRouteStrings() {
        let expected: [(String, AingRoute)] = [
            ("teams", .myGroups),
            ("team/t-1", .group(teamID: "t-1")),
            ("team/t-1/chat", .groupChat(teamID: "t-1")),
            ("team/t-1/requests", .groupRequests(teamID: "t-1")),
            ("tetris/invite/m-1", .duelInvite(game: .tetris, matchID: "m-1")),
            ("reversi/invite/m-1", .duelInvite(game: .reversi, matchID: "m-1")),
            ("crossy/invite/m-1", .duelInvite(game: .crossy, matchID: "m-1")),
            ("alkkagi/invite/m-1", .duelInvite(game: .alkkagi, matchID: "m-1")),
            ("rummy/invite/m-1", .duelInvite(game: .rummy, matchID: "m-1")),
            ("mahjong/invite/m-1", .duelInvite(game: .mahjong, matchID: "m-1")),
            // 아이폰만 더 받는 것 — 서버가 이미 chess_invite 푸시를 보낸다.
            ("chess/invite/m-1", .duelInvite(game: .chess, matchID: "m-1")),
        ]
        for (text, route) in expected {
            #expect(AingRoute(path: text) == route, "\(text)")
            #expect(AingRoute(url: URL(string: "aingcheck://\(text)")!) == route, "aingcheck://\(text)")
            #expect(route.url.absoluteString == "aingcheck://\(text)", "정규 URL 이 안드로이드 글자와 다르다: \(route.url)")
        }
    }

    @Test("탭: 내 그룹 · 그룹 · 가입 요청은 지금 · 대화방은 메시지 · 대결 신청은 게임. 그룹 라우트 표시는 넷만(초대 링크 빼고)")
    func tabsAndGroupFlag() {
        #expect(AingRoute.myGroups.tab == .now)
        #expect(AingRoute.group(teamID: "t").tab == .now)
        #expect(AingRoute.groupRequests(teamID: "t").tab == .now)
        #expect(AingRoute.groupChat(teamID: "t").tab == .messages)
        for game in AingRoute.DuelGame.allCases {
            #expect(AingRoute.duelInvite(game: game, matchID: "m").tab == .games)
            #expect(!AingRoute.duelInvite(game: game, matchID: "m").isGroupRoute)
        }
        let groupRoutes: [AingRoute] = [.myGroups, .group(teamID: "t"), .groupChat(teamID: "t"), .groupRequests(teamID: "t")]
        for route in groupRoutes { #expect(route.isGroupRoute, "\(route)") }
        #expect(!AingRoute.groupInvite(code: "K7Q2").isGroupRoute)
        #expect(!AingRoute.now.isGroupRoute && !AingRoute.message(peerID: "p").isGroupRoute)
    }

    @Test("거절: 모르는 꼬리 · 빠진 id · 위험한 id · 솔로 테트리스 글자는 그대로 솔로")
    func rejectsAndSoloTetris() {
        for bad in ["team", "team/t-1/unknown", "team/t-1/chat/x", "teams/x", "team/..", "team/a%20b/chat",
                    "tetris/invite", "tetris/match/m-1", "tetris/invite/m-1/x", "rummy/m-1", "chess", "mahjong/invite/a b"] {
            #expect(AingRoute(path: bad) == nil, "\(bad)")
        }
        #expect(AingRoute(url: URL(string: "aingcheck://tetris/invite/..%2Fx")!) == nil)
        // `games/tetris` 는 이미 나간 솔로 링크다 — 대결 글자는 `tetris/invite/…` 로 머리가 다르다.
        #expect(AingRoute(path: "games/tetris") == .miniGame(.tetris))
        #expect(AingRoute(path: "games/tetris/invite/m-1") == nil)
    }

    // MARK: - 문이 닫히면 접기

    @Test("그룹 문이 닫혀 있으면 그룹 라우트 넷은 지금 탭으로 접히고, 열려 있으면 그대로 — 초대 링크 · 대결 신청은 문과 상관없다")
    func foldWhenGateClosed() {
        let groupRoutes: [AingRoute] = [.myGroups, .group(teamID: "t"), .groupChat(teamID: "t"), .groupRequests(teamID: "t")]
        for route in groupRoutes {
            #expect(MobileRouteRules.resolve(route, groupsVisible: false) == .now, "\(route)")
            #expect(MobileRouteRules.resolve(route, groupsVisible: true) == route, "\(route)")
        }
        for route in [AingRoute.groupInvite(code: "K7Q2"), .duelInvite(game: .tetris, matchID: "m"), .message(peerID: "p")] {
            #expect(MobileRouteRules.resolve(route, groupsVisible: false) == route, "\(route)")
        }

        let router = MobileRouter()
        var visible = false
        router.routeResolver = { MobileRouteRules.resolve($0, groupsVisible: visible) }
        router.open(.groupChat(teamID: "t"))
        #expect(router.selectedTab == .now)
        #expect(router.lastOpenedRoute == .now)
        #expect(router.consumePendingRoute(for: .messages) == nil, "닫힌 문 뒤의 대화방이 메시지 탭에 남았다")
        visible = true
        router.open(.groupChat(teamID: "t"))
        #expect(router.selectedTab == .messages)
        #expect(router.consumePendingRoute(for: .messages) == .groupChat(teamID: "t"))
    }

    @Test("앱 모델이 라우터에 그룹 문을 건다 — 숨김이면 대화방 링크가 지금 탭으로, 켜지면 메시지 탭으로")
    func appModelWiresResolver() async {
        let h = PushHarness(label: "route-fold")
        defer { h.tearDown() }
        await h.launchSignedIn()
        h.model.groups.setVisible(false)
        h.model.router.open(.groupChat(teamID: "t-1"))
        #expect(h.model.router.selectedTab == .now)
        h.model.groups.setVisible(true)
        h.model.router.open(.groupChat(teamID: "t-1"))
        #expect(h.model.router.selectedTab == .messages)
    }

    // MARK: - 받는 탭

    @Test("메시지 탭: 대화방 라우트 → 그 방 하나를 쌓는다(1:1 목적지 규칙은 그대로)")
    func messagesGroupChatDestination() {
        #expect(MessagesListRules.groupChatDestination(for: .groupChat(teamID: "t-1")) == .chat(groupID: "t-1"))
        #expect(MessagesListRules.groupChatDestination(for: .message(peerID: "p")) == nil)
        #expect(MessagesListRules.destinations(for: .groupChat(teamID: "t-1")) == nil)
    }

    @Test("지금 탭: 그룹 라우트가 고른 그룹 · 열 화면을 남긴다. 아직 목록에 없는 그룹은 다음 목록이 오면 고른다. 로그아웃이 지운다")
    func groupsStoreOpenRoute() {
        let store = GroupsStore()
        store.apply(items: [GroupChipItem(id: "g-a", name: "A", memberCount: 3), GroupChipItem(id: "g-b", name: "B", memberCount: 4)],
                    cards: [])
        #expect(store.selectedID == "g-a")

        #expect(store.openRoute(.group(teamID: "g-b")))
        #expect(store.selectedID == "g-b")
        #expect(store.consumeRoutePanel() == .home(groupID: "g-b"), "승인 푸시 · team/<그룹> 은 그 그룹 화면을 연다(명세 9-1)")

        #expect(store.openRoute(.groupRequests(teamID: "g-a")))
        #expect(store.selectedID == "g-a")
        #expect(store.consumeRoutePanel() == .requests(groupID: "g-a"))
        #expect(store.consumeRoutePanel() == nil, "한 번 꺼내면 비워야 한다")

        #expect(store.openRoute(.myGroups))
        #expect(store.routePanel == .myGroups)

        // 방금 승인된 그룹 — 목록이 아직 옛것이다.
        #expect(store.openRoute(.group(teamID: "g-new")))
        #expect(store.selectedID == "g-a", "목록에 없는 그룹을 고르면 안 된다")
        store.apply(items: [GroupChipItem(id: "g-a", name: "A", memberCount: 3), GroupChipItem(id: "g-new", name: "새", memberCount: 2)],
                    cards: [])
        #expect(store.selectedID == "g-new")
        store.select("g-a")
        store.apply(items: [GroupChipItem(id: "g-a", name: "A", memberCount: 3), GroupChipItem(id: "g-new", name: "새", memberCount: 2)],
                    cards: [])
        #expect(store.selectedID == "g-a", "기다리던 고르기는 한 번만 — 다음 목록이 사람이 고른 것을 덮으면 안 된다")

        #expect(!store.openRoute(.now))
        #expect(!store.openRoute(.groupInvite(code: "K7Q2")))

        _ = store.openRoute(.myGroups)
        _ = store.openRoute(.group(teamID: "g-later"))
        store.reset()
        #expect(store.routePanel == nil)
        store.apply(items: [GroupChipItem(id: "g-z", name: "Z", memberCount: 2), GroupChipItem(id: "g-later", name: "L", memberCount: 2)],
                    cards: [])
        #expect(store.selectedID == "g-z", "처음 든 그룹이어야 한다 — 앞 사람이 기다리던 고르기가 다음 사람에게 남았다")
    }

    @Test("게임 탭: 대결 신청 → 그 게임 입구 · 다른 판이 흐르면(입구 막힘) 첫 화면")
    func duelInviteSteps() {
        let expected: [(AingRoute.DuelGame, GamesDestination)] = [
            (.chess, .chess), (.tetris, .tetrisDuel), (.reversi, .reversi), (.crossy, .crossyDuel),
            (.alkkagi, .alkkagi), (.rummy, .rummy), (.mahjong, .mahjong),
        ]
        #expect(expected.count == AingRoute.DuelGame.allCases.count)
        for (game, destination) in expected {
            #expect(GamesStore.duelInviteStep(game, blockedBy: nil) == .push(destination), "\(game)")
            #expect(GamesStore.duelInviteStep(game, blockedBy: .gomoku) == .popToRoot, "\(game)")
        }
    }

    // MARK: - 푸시

    @Test("새 푸시 열 종류: 서버 초안 모양 그대로 읽고 눌렀을 때 갈 곳으로 바꾼다")
    func newPushKindsParse() throws {
        func payload(_ json: String) -> PushPayload? { PushPayload(json: Data(json.utf8)) }
        let team = "1a2b3c4d-0000-4000-8000-00000000aaaa"
        let match = "5e6f7a8b-0000-4000-8000-00000000bbbb"

        let chat = try #require(payload(#"{"aps":{"category":"TEAM_CHAT","thread-id":"team_chat:\#(team)"},"type":"team_chat","team_id":"\#(team)","team_name":"주말 스터디","message_id":42,"from_display_name":"민준","preview":"사진"}"#))
        #expect(chat.kind == .teamChat)
        #expect(chat.route == .groupChat(teamID: team))
        #expect(chat.groupChatTeamID == team)

        let request = try #require(payload(#"{"type":"team_join_request","team_id":"\#(team)","team_name":"주말 스터디","request_id":"\#(match)","requester_display_name":"유나"}"#))
        #expect(request.route == .groupRequests(teamID: team))
        #expect(request.groupChatTeamID == nil)

        let approved = try #require(payload(#"{"type":"team_join_result","team_id":"\#(team)","team_name":"주말 스터디","approved":true}"#))
        #expect(approved.route == .group(teamID: team))
        let rejected = try #require(payload(#"{"type":"team_join_result","team_id":"\#(team)","team_name":null,"approved":false}"#))
        #expect(rejected.route == .myGroups)
        let unknownFlag = try #require(payload(#"{"type":"team_join_result","team_id":"\#(team)"}"#))
        #expect(unknownFlag.route == .myGroups, "approved 가 없으면 거절로 본다(내 그룹 — 잘못 열어도 해가 없다)")

        let kinds: [(String, AingRoute.DuelGame)] = [
            ("chess_invite", .chess), ("tetris_invite", .tetris), ("reversi_invite", .reversi), ("crossy_duel_invite", .crossy),
            ("alkkagi_invite", .alkkagi), ("rummy_invite", .rummy), ("mahjong_invite", .mahjong),
        ]
        for (kind, game) in kinds {
            let invite = try #require(payload(#"{"type":"\#(kind)","game":"x","match_id":"\#(match.uppercased())","from_display_name":"다나","stake":0}"#), "\(kind)")
            #expect(invite.kind.rawValue == kind)
            #expect(invite.kind.duelGame == game)
            #expect(invite.route == .duelInvite(game: game, matchID: match), "\(kind) — id 는 소문자로")
        }

        // 필수 id 가 없거나 모양이 틀리면 nil(조용히 지금 탭으로 접지 않는다).
        #expect(payload(#"{"type":"team_chat"}"#) == nil)
        #expect(payload(#"{"type":"team_join_request","team_id":"a b"}"#) == nil)
        #expect(payload(#"{"type":"tetris_invite","request_id":"\#(match)"}"#) == nil, "대결 신청 키는 match_id 다(07a)")
        #expect(payload(#"{"type":"report_admin","report_id":"1"}"#) == nil, "운영자 알림은 폰이 다루지 않는다")
    }

    @Test("설명 시트 · 설정 토글은 지금 그대로(새 종류 줄은 그룹 문과 함께) · 새 종류는 기기 스위치가 없어 늘 켜짐 · 카테고리 이름은 서버 초안 글자")
    func primerAndSettingsUnchanged() {
        #expect(PushKind.primerKinds == [.message, .gomokuInvite, .feedbackReply, .workCheck])
        #expect(PushKind.configurable == [.message, .gomokuInvite, .feedbackReply])
        let prefs = PushPrefs()
        let newKinds = PushKind.allCases.filter { !PushKind.primerKinds.contains($0) }
        #expect(newKinds.count == 10)
        for kind in newKinds {
            #expect(kind.isEnabled(in: prefs))
            // '그룹 대화방'만 기기 스위치가 있다(대화방 문이 열렸을 때 설정 줄 — V1020SettingsPushTests). 나머지는 아직 없다.
            if kind != .teamChat {
                #expect(kind.setting(false, in: prefs) == prefs, "\(kind) 는 아직 바꿀 스위치가 없다")
            }
            #expect(kind.categoryIdentifier == kind.rawValue.uppercased(), "\(kind)")
            #expect(!kind.settingTitle.isEmpty && !kind.settingDetail.isEmpty && !MeText.pushDetail(kind).isEmpty)
        }
    }

    @Test("포그라운드: 지금 보고 있는 그 대화방의 team_chat 만 숨긴다 — 다른 방 · 뒤에 있음은 배너")
    func foregroundHidesVisibleRoom() async {
        let h = PushHarness(label: "group-chat-banner")
        h.system.status = .authorized
        defer { h.tearDown() }
        await h.launchSignedIn()
        let chat = PushPayload(content: .groupChat(teamID: "t-1"))
        #expect(h.push.presentation(for: chat) == .banner)
        h.model.router.visibleGroupChatID = "T-1"
        #expect(h.push.presentation(for: chat) == .hidden)
        #expect(h.push.presentation(for: PushPayload(content: .groupChat(teamID: "t-2"))) == .banner)
        #expect(h.push.presentation(for: PushPayload(content: .groupJoinRequest(teamID: "t-1"))) == .banner)
        h.model.sceneDidEnterBackground()
        #expect(h.push.presentation(for: chat) == .banner, "뒤에 있으면 방이 보이는 것이 아니다")
        h.model.router.reset()
        #expect(h.model.router.visibleGroupChatID == nil)
    }
}
