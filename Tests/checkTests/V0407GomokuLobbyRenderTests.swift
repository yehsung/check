import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 1:1 오목 대기창〕 대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로".
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-gomoku.png` · `st-stake.png` · `st-rules.png` · `st-ggl-sent.png` 와 나란히 보려고
// **실제 오목 패널**(`GomokuPanel`)로 대기창 · 판돈 시트 · 규칙 시트 · 게임 잠그기 판을 그린다. 그림은 CHECK_LOBBY_RENDER_DIR 이
// 있을 때만 `gomoku-*.png` 로 남긴다(창은 띄우지 않는다). 단언은 크기(1640×1200 @2x) · 노란 상자 0 · 핵심 글 · 칸이 서는지.

@MainActor
private enum GLR {
    static let roomsNow = Date(timeIntervalSince1970: 1_794_293_600)

    static func user(_ name: String, _ suffix: Int, character: String? = nil, working: Bool = false, capable: Bool = true,
                     inMatch: Bool = false, center: String? = nil, blocked: Bool = false) -> GomokuUser {
        GomokuUser(id: "00000000-0000-0000-0000-\(String(format: "%012d", suffix))", displayName: name, avatarURL: nil,
                   characterID: character, isWorking: working, isCapable: capable, inMatch: inMatch, center: center,
                   gameBlocked: blocked)
    }

    static let somsatang = user("솜사탕", 1, character: "fox", working: true, center: "서울")
    static let gureum = user("구름빵", 2)
    static let haepari = user("해파리", 3, character: "jellyfish", working: true, inMatch: true)
    static let yetphone = user("옛폰", 4, capable: false)
    static let minsu = user("민수", 5)
    static let daltokki = user("달토끼", 6, character: "ghost", working: true, inMatch: true)

    static func entry(_ rank: Int, _ user: GomokuUser, _ w: Int, _ l: Int, _ d: Int, id: String? = nil) -> GomokuRankEntry {
        GomokuRankEntry(id: id ?? user.id, rank: rank, user: user, wins: w, losses: l, draws: d, points: w - l)
    }

    /// 시안 m-gomoku 와 같은 꼴의 로비 — 받은 신청 · 연습 · 방 · 상대 · 지금 대결 중 · 순위(내 줄 강조).
    static func lobbyStore(_ gomoku: GomokuStore, outgoing: Bool = false, blocked: Bool = false) -> GomokuStore {
        gomoku.users = blocked
            ? [somsatang, gureum, yetphone, user("하늘", 7, blocked: true), user("서연", 8, character: "ghost", blocked: true)]
            : [somsatang, gureum, haepari, yetphone]
        gomoku.hasLoadedLobby = true
        gomoku.record = GomokuRecord(wins: 7, losses: 3, draws: 1)
        gomoku.rubyBalance = 42
        gomoku.duelGroup.noteServerStakes([0, 3, 5, 10])
        gomoku.setAIDifficulty(.normal)                 // 시안 — 연습 난이도 '보통'(테스트 기본값 표에서 지난 값을 읽지 않게)
        if !blocked {
            gomoku.incoming = [GomokuInvite(id: "in-1", peer: minsu, stake: 5, expiresAt: Date().addingTimeInterval(47.5))]
            gomoku.liveMatches = [GomokuLiveMatch(id: "live-1", a: haepari, b: daltokki, stake: .ten,
                                                  startedAt: Date().addingTimeInterval(-95), watchers: 3)]
        }
        if outgoing {
            gomoku.outgoing = GomokuInvite(id: "out-1", peer: user("서연", 8, character: "ghost"), stake: 10,
                                           expiresAt: Date().addingTimeInterval(30.5))
        }
        let me = MessageReadFixture.me
        let meUser = user("지우", 9, character: "shiba")
        gomoku.ranking = GomokuRankingBoard(entries: [
            entry(1, somsatang, 9, 2, 0), entry(2, gureum, 8, 3, 1), entry(3, user("바다", 10, character: "shiba"), 7, 3, 0),
            entry(4, meUser, 7, 3, 1, id: me)
        ], me: GomokuMyRank(rank: 4, wins: 7, losses: 3, draws: 1, points: 4), recordSince: nil)
        gomoku.hasLoadedRanking = true
        return gomoku
    }

    /// 기다리는 방 둘(시안 '달토끼 · 판돈 없이 · 2분째 기다림' · '민수 · 3 · 방금').
    static func roomStore() -> DuelRoomStore {
        let store = DuelRoomStore(clock: { roomsNow })
        store.doorOpen = true
        let now = roomsNow.timeIntervalSince1970 * 1_000
        store.rooms[.gomoku] = [
            DuelRoom(id: "00000000-0000-4000-8000-000000000011", game: .gomoku, stake: 0, createdMs: now - 125_000,
                     host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000111", displayName: "달토끼", character: "ghost")),
            DuelRoom(id: "00000000-0000-4000-8000-000000000012", game: .gomoku, stake: 3, createdMs: now - 5_000,
                     host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000112", displayName: "민수", character: nil))
        ]
        store.loadedGames.insert(.gomoku)
        store.rubyBalanceSource = { 42 }
        return store
    }

    static func panel(_ store: GomokuStore, stakeTarget: GomokuUser? = nil, stake: GomokuStake? = nil) -> some View {
        GomokuPanel(store: store, me: { GomokuPlayerFace(name: "지우", avatarURL: nil, characterID: "shiba") },
                    clipsOverflowInsteadOfScroll: true, previewStakeTarget: stakeTarget, previewStakeSelection: stake)
    }

    static func yellow(_ bitmap: NSBitmapImageRep) -> Int {
        guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return -1 }
        var hits = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let o = y * bitmap.bytesPerRow + x * bitmap.samplesPerPixel
                if data[o] >= 240 && data[o + 1] >= 195 && data[o + 2] <= 40 { hits += 1 }
            }
        }
        return hits
    }

    /// 사각형(pt) 안에서 두 그림의 채널 최대 차.
    static func diff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, _ rect: CGRect) -> Int {
        guard let pa = a.bitmapData, let pb = b.bitmapData, a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return 255 }
        var worst = 0
        for y in max(0, Int(rect.minY * 2))..<min(a.pixelsHigh, Int(rect.maxY * 2)) {
            for x in max(0, Int(rect.minX * 2))..<min(a.pixelsWide, Int(rect.maxX * 2)) {
                let o = y * a.bytesPerRow + x * a.samplesPerPixel
                for c in 0..<3 { worst = max(worst, abs(Int(pa[o + c]) - Int(pb[o + c]))) }
            }
        }
        return worst
    }

    static var leftColumn: CGRect {
        CGRect(x: DuelLobbyLayout.sidePadding, y: DuelLobbyLayout.headerHeight, width: DuelLobbyLayout.columnWidth,
               height: DuelLobbyLayout.columnHeight)
    }

    static var rightColumn: CGRect {
        CGRect(x: DuelLobbyLayout.sidePadding + DuelLobbyLayout.columnWidth + DuelLobbyLayout.columnSpacing,
               y: DuelLobbyLayout.headerHeight, width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
    }
}

@Suite("맥 0.4.7 · 1:1 오목 대기창", .serialized)
@MainActor
struct V0407GomokuLobbyRenderTests {
    @Test("대기창 · 판돈 시트 · 규칙 시트 · 게임 잠그기 — 820×600 한 장씩, 시안과 같은 칸", .gomokuDefaultsCleanup)
    func gomokuLobbyMatchesTheMock() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        let (app, _) = makeMessageReadStore("v0407-gomoku-lobby")
        let (sentApp, _) = makeMessageReadStore("v0407-gomoku-lobby-sent")
        let (gglApp, _) = makeMessageReadStore("v0407-gomoku-lobby-ggl")
        // 앱 스토어는 만들 때 제 방 스토어를 `DuelRoomsHub` 에 건다 — 세 스토어를 다 만든 **뒤** 시안의 방 둘을 끼운다.
        DuelRoomsHub.store = GLR.roomStore()
        let store = GLR.lobbyStore(app.gomoku)
        let lobby = try LobbyKitRender.bitmap(GLR.panel(store))
        try LobbyKitRender.save(lobby, "gomoku-lobby")
        let stake = try LobbyKitRender.bitmap(GLR.panel(store, stakeTarget: GLR.somsatang, stake: .five))
        try LobbyKitRender.save(stake, "gomoku-stake")
        store.isRulesVisible = true
        let rules = try LobbyKitRender.bitmap(GLR.panel(store))
        try LobbyKitRender.save(rules, "gomoku-rules")
        store.isRulesVisible = false

        let sent = try LobbyKitRender.bitmap(GLR.panel(GLR.lobbyStore(sentApp.gomoku, outgoing: true)))
        try LobbyKitRender.save(sent, "gomoku-lobby-sent")

        // 게임 잠그기(시안 st-ggl-sent): 방 문 닫힘 · 같이 못 하는 사람 둘(맨 뒤 · 흐림 · '이 게임 못 함') + 풀이 한 줄 + 경고 알림.
        DuelRoomsHub.store = nil
        let ggl = GLR.lobbyStore(gglApp.gomoku, blocked: true)
        ggl.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let gglBitmap = try LobbyKitRender.bitmap(GLR.panel(ggl))
        try LobbyKitRender.save(gglBitmap, "gomoku-ggl")

        for (name, bitmap) in [("lobby", lobby), ("stake", stake), ("rules", rules), ("sent", sent), ("ggl", gglBitmap)] {
            #expect(bitmap.pixelsWide == 1640 && bitmap.pixelsHigh == 1200, "\(name) 가 \(bitmap.pixelsWide)×\(bitmap.pixelsHigh)px 다 — 820×600 대기창이 아니다")
            #expect(GLR.yellow(bitmap) == 0, "\(name) 에 노란 상자가 있다 — Picker/Menu/TextField 가 섞였다")
        }
        // 시트는 머리 아래를 덮고(뒤가 흐려진다) 머리(게임 이름 · 책 단추)는 그대로다 — 시트 그림자가 머리 아래 끝에 3 남짓 스민다.
        let header = CGRect(x: 0, y: 0, width: DuelLobbyLayout.contentSize.width, height: DuelLobbyLayout.headerHeight - 8)
        #expect(GLR.diff(lobby, stake, header) <= 6, "판돈 시트가 머리를 가렸다")
        #expect(GLR.diff(lobby, stake, GLR.leftColumn) > 60 && GLR.diff(lobby, rules, GLR.leftColumn) > 60, "시트가 안 떴다")
        #expect(GLR.diff(stake, rules, CGRect(x: 200, y: 60, width: 420, height: 200)) > 60, "판돈 시트와 규칙 시트가 같다")
        // 보낸 신청이 서면 왼쪽 칸에 ③ 칸이 서고, 오른쪽 칸의 [도전]은 모두 꺼진다(보낸 신청이 떠 있는 동안 — 0.4.6 문 그대로).
        #expect(GLR.diff(lobby, sent, GLR.leftColumn) > 60, "보낸 신청 칸이 안 섰다")
        #expect(GLR.diff(lobby, sent, GLR.rightColumn) > 20, "보낸 신청이 떠 있는데 [도전]이 켜져 있다")
        // 알림 알약은 창 아래 가운데에 뜬다(경고).
        let toast = CGRect(x: 200, y: DuelLobbyLayout.contentSize.height - 70, width: 420, height: 52)
        ggl.notice = nil
        let gglQuiet = try LobbyKitRender.bitmap(GLR.panel(ggl))
        #expect(GLR.diff(gglBitmap, gglQuiet, toast) > 60, "막힘 알림 알약이 창 아래에 안 떴다")

        // 핵심 글(시안 · 인계 §4 · §9).
        #expect(GomokuText.recordLine(store) == "7승 3패 1무 · 4위 · 승점 +4", "판 머리글 캡슐 글이 0.4.6 과 갈렸다")
        #expect(GomokuText.bandLine(store) == "7승 3패 1무 · 4위", "그림 띠 내 전적 딱지에 승점이 남았다(열 게임 같은 꼴 — #d_aDb0JFlIefFq)")
        #expect(GomokuText.incomingLine(stake: 5, remaining: 47.5) == "5 · 48초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(GomokuText.incomingLine(stake: 0, remaining: 65) == "판돈 없이 · 1분 05초")
        #expect(GomokuText.outgoingLine(stake: 10, remaining: 30.5) == "10 · 답을 기다려요 · 31초")
        #expect(GomokuText.liveLine(stake: 10, elapsed: 95, watchers: 3) == "10 · 관전 3")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(GomokuText.liveLine(stake: 0, elapsed: 30, watchers: 0) == "판돈 없이")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(GomokuText.status(for: GLR.yetphone) == "앱 업데이트가 필요해요", "같은 상태 같은 글(§9)이 아니다")
        #expect(GomokuText.status(for: GLR.haepari) == "대결 중")
        #expect(GomokuText.status(for: GLR.user("하늘", 7, blocked: true)) == DuelLobbyText.blockedStatus)
        #expect(GomokuLobbyNotice.from("소마 그룹 사람끼리는 할 수 없는 게임이에요")?.kind == .warning)
        #expect(GomokuLobbyNotice.from(GameBlockText.blockedFallback)?.kind == .warning)
        #expect(GomokuLobbyNotice.from("신청을 보냈어요")?.kind == .info)
        #expect(GomokuLobbyNotice.from(nil) == nil)
    }
}
