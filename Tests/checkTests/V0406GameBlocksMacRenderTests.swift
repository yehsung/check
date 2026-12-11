import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.6 · GGL〕 그룹장 게임 잠그기 — 대표에게 보일 실제 화면 그림(대표 상시 규칙 #r_GE21jA0jrsU4 "게임 화면을 바꾼 판을 내기 전에 실제 화면으로").
// 미니게임 창 · 오목 대기방은 어두운 · 밝은 두 판, 메뉴바 팝오버(미션 · 그룹 설정 · 들기 전)는 어두운 판 하나(맥 팝오버는 어두운 판뿐).
// 그림은 CHECK_GGL_MAC_RENDER_DIR 이 있을 때만 남긴다(창은 띄우지 않는다). 단언은 '막힘이 실제로 그려졌다'(기준선과 다름) · 높이.

private enum GGR {
    static let me = "00000000-0000-4000-8000-0000000000a1"
    static let teamA = "11111111-1111-4111-8111-111111111111"
    static let reason = "소마 그룹이 막아 둔 게임이에요"

    static func save(_ rep: NSBitmapImageRep, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["CHECK_GGL_MAC_RENDER_DIR"] else { return }
        let url = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try #require(rep.representation(using: .png, properties: [:])).write(to: url.appendingPathComponent("\(name).png"))
    }

    @MainActor
    static func bitmap(_ view: some View, scheme: ColorScheme = .dark) throws -> NSBitmapImageRep {
        try #require(CheckRenderSettle.bitmap(view.environment(\.colorScheme, scheme), scale: 2))
    }

    static func same(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Bool {
        a.pixelsWide == b.pixelsWide && a.pixelsHigh == b.pixelsHigh && a.tiffRepresentation == b.tiffRepresentation
    }

    /// 미니게임 창용 스토어 — 켜짐 · 내 그룹 '소마'가 `keys` 를 막았다(빈 배열 = 막힘 없음).
    @MainActor
    static func windowStore(_ keys: [String], function: String = #function) -> WorkTimerStore {
        let home = CheckTestScratch.directory("ggr-token", function: function)
        let tokens = TokenUsageStore(defaults: CheckTestScratch.defaults("ggr-token", function: function),
                                     homeDirectory: home.appendingPathComponent("home", isDirectory: true),
                                     cacheURL: home.appendingPathComponent("cache.json", isDirectory: false))
        let store = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
                                   defaults: CheckTestScratch.defaults("ggr-store", function: function), tokenUsage: tokens)
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: me)
        store.appBootstrap = AppBootstrap(status: .ok, contract: 1, mode: .group, gate: .off, features: .init(teamGameBlocks: true))
        let rows = keys.map { GroupBlockedGame(key: $0, teamIds: [teamA], teamNames: ["소마"]) }
        store.groupState.list = GroupList(status: .ok, mode: .group, teams: [], requestsOut: [], blockedGames: rows)
        return store
    }

    static func gomokuUser(_ name: String, _ suffix: Int, working: Bool = true, inMatch: Bool = false, blocked: Bool = false,
                           character: String = "shiba") -> GomokuUser {
        GomokuUser(id: "00000000-0000-0000-0000-\(String(format: "%012d", suffix))", displayName: name, avatarURL: nil,
                   characterID: character, isWorking: working, isCapable: true, inMatch: inMatch, gameBlocked: blocked)
    }

    // 그룹 화면(팝오버) — GroupScreensFixture 위에 `game_blocks` 칸.
    static func boot() -> AppBootstrap {
        GroupScreensFixture.decode(AppBootstrap.self, #"{"status":"ok","contract":1,"mode":"group","gate":"off","server_bundle":9,"features":{"groups_ui":true,"person_work":true,"team_chat":true,"team_game_blocks":true},"me":{"can_create_team":true},"limits":{"teams_max":5,"team_member_cap_default":50}}"#)
    }

    static func row(role: String, blocks: [String]) -> String {
        let json = GroupScreensFixture.row(teamA, "소마", role: role, count: 6)
        return String(json.dropLast()) + #","game_blocks":[\#(blocks.map { "\"\($0)\"" }.joined(separator: ","))]}"#
    }

    static func mine(_ rows: [String], blocked: [String] = []) -> String {
        let games = blocked.map { #"{"key":"\#($0)","team_ids":["\#(teamA)"],"team_names":["소마"]}"# }.joined(separator: ",")
        return #"{"status":"ok","mode":"group","teams":[\#(rows.joined(separator: ","))],"requests_out":[],"blocked_games":[\#(games)]}"#
    }

    @MainActor
    static func panel(_ store: WorkTimerStore) -> some View {
        GroupPanel(store: store, showsFullContentForPreview: true, onBack: {})
            .environment(\.groupPlainFieldPreview, true)
            .frame(width: CheckMenuView.contentColumnWidth)
            .padding(12)
            .background(CheckTheme.background)
            .foregroundStyle(CheckTheme.primaryText)
    }
}

@Suite("맥 0.4.6 · GGL 화면 그림", .serialized)
@MainActor
struct V0406GameBlocksMacRenderTests {

    @Test("미니게임 창 — 오목 · 체스 · 플래피를 막은 그룹: 사이드바 줄 자물쇠 · 플래피 판 자리 자물쇠 + 까닭 · 어두운 · 밝은 · 막힘 없는 창과 다르다")
    func window() throws {
        defer { MiniGameSpaceKey.remove() }
        func shot(_ keys: [String], _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            let store = GGR.windowStore(keys)
            store.isMiniGamePanelVisible = true
            store.miniGameKind = .flappy
            store.miniGameBoardLoaded = true
            let rep = try GGR.bitmap(CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true).background(CheckTheme.background),
                                     scheme: scheme)
            store.hillDuel.reset()
            return rep
        }
        let keys = [GameBlockKey.gomoku, GameBlockKey.chess, GameBlockKey.flappy]
        let dark = try shot(keys, .dark), light = try shot(keys, .light), open = try shot([], .dark)
        try GGR.save(dark, "01-window-locked-dark")
        try GGR.save(light, "02-window-locked-light")
        try GGR.save(open, "03-window-open-dark")
        #expect(GGR.windowStore(keys).miniGameSoloLockReason(.flappy) == GGR.reason)
        #expect(!GGR.same(dark, open), "막힌 창이 막힘 없는 창과 같다")
        #expect(dark.pixelsWide == light.pixelsWide && dark.pixelsHigh == light.pixelsHigh, "두 모드의 창 크기가 다르다")
    }

    @Test("오목 대기방 — 이 게임을 못 하는 사람은 빼지 않고 맨 뒤 · 흐림 · '이 게임 못 함' · [도전] 꺼짐 · 어두운 · 밝은")
    func gomokuLobby() throws {
        func shot(_ blocked: Bool, _ scheme: ColorScheme) throws -> NSBitmapImageRep {
            let lobby = GomokuStore()
            lobby.users = [
                GGR.gomokuUser("지영", 13, blocked: blocked), GGR.gomokuUser("민수", 11, character: "fox"),
                GGR.gomokuUser("태화", 14, inMatch: true), GGR.gomokuUser("준호", 12, working: false, character: "squirrel"),
            ]
            lobby.record = GomokuRecord(wins: 7, losses: 3, draws: 1)
            lobby.rubyBalance = 42
            lobby.hasLoadedLobby = true
            let me = GomokuPlayerFace(name: "예성", avatarURL: nil, characterID: "shiba")
            return try GGR.bitmap(GomokuPanel(store: lobby, me: { me }, clipsOverflowInsteadOfScroll: true).background(CheckTheme.background),
                                  scheme: scheme)
        }
        let dark = try shot(true, .dark), light = try shot(true, .light), open = try shot(false, .dark)
        try GGR.save(dark, "04-gomoku-lobby-blocked-user-dark")
        try GGR.save(light, "05-gomoku-lobby-blocked-user-light")
        try GGR.save(open, "06-gomoku-lobby-open-dark")
        #expect(!GGR.same(dark, open), "못 하는 사람 줄이 그대로다")
        #expect(GomokuText.status(for: GGR.gomokuUser("지영", 13, blocked: true)) == GameBlockText.lobbyUserBlocked)
    }

    @Test("일일 미션 줄 — 막힌 게임 줄 = 자물쇠 + 까닭 · [받기] 없음 / 열린 줄 [받기] / 막히기 전에 받은 줄은 '받음' 그대로 · 줄 높이는 같다")
    func missionRows() throws {
        let names = ["gomoku": "오목", "chess": "체스", "tetris": "테트리스"]
        func mission(_ game: String, claimed: Bool = false) -> AchievementStatus.Mission {
            AchievementStatus.Mission(key: DailyMissionStatus.key(game: game), title: "\(names[game] ?? game) 한 판", reward: 5, target: 1,
                                      progress: 1, achieved: true, claimed: claimed)
        }
        let column = VStack(spacing: 8) {
            AchievementRowView(mission: mission("gomoku"), group: .daily(game: "gomoku"), lockReason: GGR.reason)
            AchievementRowView(mission: mission("chess"), group: .daily(game: "chess"))
            AchievementRowView(mission: mission("tetris", claimed: true), group: .daily(game: "tetris"))
        }
        .frame(width: CheckMenuView.contentColumnWidth)
        .padding(12)
        .background(CheckTheme.background)
        let rep = try GGR.bitmap(column)
        try GGR.save(rep, "07-mission-rows-dark")
        let locked = try GGR.bitmap(AchievementRowView(mission: mission("gomoku"), group: .daily(game: "gomoku"), lockReason: GGR.reason)
            .frame(width: CheckMenuView.contentColumnWidth))
        let open = try GGR.bitmap(AchievementRowView(mission: mission("gomoku"), group: .daily(game: "gomoku"))
            .frame(width: CheckMenuView.contentColumnWidth))
        #expect(locked.pixelsHigh == open.pixelsHigh, "잠긴 줄이 줄 높이를 바꿨다 \(locked.pixelsHigh) \(open.pixelsHigh)")
        #expect(!GGR.same(locked, open), "잠긴 줄이 열린 줄과 같다")
    }

    @Test("그룹 설정 '막은 게임' — 그룹장(모두 막기 · 열다섯 낱개 · [막은 게임 저장]) · 그룹원(요약 + 안내만) · 어두운 판")
    func groupSettings() throws {
        var heights: [String: Int] = [:]
        for role in ["owner", "member"] {
            let store = groupScreenStore("ggr-settings-\(role)", bootstrap: GGR.boot())
            defer { groupScreenStopLoops(store) }
            groupScreenSeed(store, mine: GGR.mine([GGR.row(role: role, blocks: [GameBlockKey.gomoku, GameBlockKey.chess])],
                                                  blocked: [GameBlockKey.gomoku, GameBlockKey.chess]))
            store.isGroupPanelVisible = true
            store.groupState.panelPage = .settings
            #expect(store.showsSelectedGroupGameBlocks, "\(role): '막은 게임' 칸이 서지 않는다")
            let rep = try GGR.bitmap(GGR.panel(store).fixedSize())
            try GGR.save(rep, "0\(role == "owner" ? 8 : 9)-group-settings-\(role)-dark")
            heights[role] = rep.pixelsHigh
        }
        #expect((heights["owner"] ?? 0) > (heights["member"] ?? 0), "그룹장 칸에 고르기 격자가 없다 \(heights)")
    }

    @Test("들기 전 한 줄 — 코드로 들어가기 미리보기에 '오목·체스 게임을 막아 둔 그룹이에요' · 어두운 판")
    func preJoinLine() async throws {
        let store = groupScreenStore("ggr-prejoin", bootstrap: GGR.boot()) { call, _ in
            call.rpc == "team_preview"
                ? .init(body: #"{"status":"ok","team":{"name":"새벽","member_count":3,"weekly_goal_hours":40,"join_policy":"open","visibility":"public","game_blocks":["chess","gomoku"]}}"#)
                : nil
        }
        defer { groupScreenStopLoops(store) }
        groupScreenSeed(store, mine: GGR.mine([]))
        store.openGroupPanel(.hub(.code))
        store.groupState.codeDraft = "ABCD2345"
        await store.previewInvite(code: "ABCD2345")
        #expect(store.groupState.invitePreview?.gameBlocksLine == "오목·체스 게임을 막아 둔 그룹이에요")
        let rep = try GGR.bitmap(GGR.panel(store).fixedSize())
        try GGR.save(rep, "10-prejoin-line-dark")
    }
}
