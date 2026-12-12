import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 아잉 뒤집기 대기창〕 대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로".
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-reversi.png` · `st-stake.png` · `st-rules.png` · `st-ggl-sent.png` 와 나란히 보려고
// **실제 뒤집기 패널**(`ReversiPanel`)로 대기창 · 판돈 시트 · 규칙 시트 · 보낸 신청 · 게임 잠그기 판을 그린다. 그림은 CHECK_LOBBY_RENDER_DIR 이
// 있을 때만 `reversi-*.png` 로 남긴다(창은 띄우지 않는다). 단언은 크기(1640×1200 @2x) · 노란 상자 0 · 핵심 글 · 칸이 서는지.
// "지금"은 패널의 스냅샷 문(`previewNow`)으로 고정한다 — 받은 신청 남은 초 · 대결 흐른 시간이 그림마다 같다.

@MainActor
private enum RLR {
    static let now = Date(timeIntervalSince1970: 1_794_293_600)

    static func user(_ name: String, _ suffix: Int, character: String? = nil, working: Bool = false, capable: Bool = true,
                     inMatch: Bool = false, focus: Bool = false, center: String? = nil, blocked: Bool = false) -> ReversiUser {
        ReversiUser(id: "00000000-0000-0000-0000-\(String(format: "%012d", suffix))", displayName: name, characterID: character,
                    center: center, isWorking: working, isCapable: capable, inMatch: inMatch, focusMode: focus, gameBlocked: blocked)
    }

    static let somsatang = user("솜사탕", 1, character: "fox", working: true, center: "서울")
    static let gureum = user("구름빵", 2)
    static let haepari = user("해파리", 3, character: "jellyfish", working: true, inMatch: true)
    static let haneul = user("하늘", 7, blocked: true)
    static let yetphone = user("옛폰", 4, capable: false)
    static let minsu = user("민수", 5)
    static let seoyeon = user("서연", 8, character: "ghost")
    static let me = user("지우", 9, character: "shiba")
    static let meFace = ReversiPlayerFace(name: "지우", avatarURL: nil, characterID: "shiba", userID: me.id)

    /// 시안 m-reversi 와 같은 꼴의 로비 — 받은 신청 · 연습 · 상대(같이 못 하는 사람 포함) · 지금 대결 중 · 순위(내 줄 강조).
    /// `fewPeople` 는 상대를 둘로 줄여 오른쪽 칸 아래(지금 대결 중 · 순위)까지 한 그림에 들게 한다(보낸 신청 그림).
    static func lobbyStore(outgoing: Bool = false, blocked: Bool = false, fewPeople: Bool = false) -> ReversiStore {
        let store = ReversiStore(clock: { now })
        store.users = blocked
            ? [somsatang, gureum, yetphone, haneul, user("서연", 8, character: "ghost", blocked: true)]
            : fewPeople ? [somsatang, haepari] : [somsatang, gureum, haepari, haneul, yetphone]
        store.record = ReversiRecord(wins: 5, losses: 2, draws: 1)
        store.rubyBalance = 42
        store.duelGroup.noteServerStakes([0, 3, 5, 10])
        if !blocked {
            store.incoming = [ReversiInvite(id: "in-1", peer: minsu, stake: 10, expiresAt: now.addingTimeInterval(30.5))]
            store.liveMatches = [ReversiLiveMatch(id: "live-1", a: somsatang, b: seoyeon, stake: 3,
                                                  startedAt: now.addingTimeInterval(-245), watchers: 2)]
        }
        if outgoing {
            store.outgoing = ReversiOutgoing(id: "out-1", peer: seoyeon, stake: 10, expiresAt: now.addingTimeInterval(30.5))
        }
        store.ranking = ReversiRanking(entries: [
            ReversiRankEntry(id: somsatang.id, rank: 1, user: somsatang, wins: 6, losses: 1, draws: 0, points: 5),
            ReversiRankEntry(id: me.id, rank: 2, user: me, wins: 5, losses: 2, draws: 1, points: 3)
        ], me: ReversiMyRank(rank: 2, wins: 5, losses: 2, draws: 1, points: 3), recordSince: nil)
        return store
    }

    /// 기다리는 방 둘(시안 '달토끼 · 판돈 없이 · 2분째 기다림' · '민수 · 3 · 방금').
    static func roomStore() -> DuelRoomStore {
        let store = DuelRoomStore(clock: { now })
        store.doorOpen = true
        let ms = now.timeIntervalSince1970 * 1_000
        store.rooms[.reversi] = [
            DuelRoom(id: "00000000-0000-4000-8000-000000000021", game: .reversi, stake: 0, createdMs: ms - 125_000,
                     host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000121", displayName: "달토끼", character: "ghost")),
            DuelRoom(id: "00000000-0000-4000-8000-000000000022", game: .reversi, stake: 3, createdMs: ms - 5_000,
                     host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000122", displayName: "민수", character: nil))
        ]
        store.loadedGames.insert(.reversi)
        store.rubyBalanceSource = { 42 }
        return store
    }

    static func panel(_ store: ReversiStore, stakeTarget: ReversiUser? = nil, stake: ReversiStake? = nil) -> some View {
        ReversiPanel(store: store, me: { meFace }, clipsOverflowInsteadOfScroll: true,
                     previewStakeTarget: stakeTarget, previewStakeSelection: stake, previewNow: now)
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

@Suite("맥 0.4.7 · 아잉 뒤집기 대기창", .serialized)
@MainActor
struct V0407ReversiLobbyRenderTests {
    @Test("대기창 · 판돈 시트 · 규칙 시트 · 보낸 신청 · 게임 잠그기 — 820×600 한 장씩, 시안과 같은 칸")
    func reversiLobbyMatchesTheMock() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = RLR.roomStore()
        let store = RLR.lobbyStore()
        let lobby = try LobbyKitRender.bitmap(RLR.panel(store))
        try LobbyKitRender.save(lobby, "reversi-lobby")
        let stake = try LobbyKitRender.bitmap(RLR.panel(store, stakeTarget: RLR.somsatang, stake: .five))
        try LobbyKitRender.save(stake, "reversi-stake")
        store.isRulesVisible = true
        let rules = try LobbyKitRender.bitmap(RLR.panel(store))
        try LobbyKitRender.save(rules, "reversi-rules")
        store.isRulesVisible = false

        // 보낸 신청 + 지금 대결 중 + 순위(방 문 닫힘 · 상대 둘 — 오른쪽 칸 아래까지 한 그림에).
        DuelRoomsHub.store = nil
        let sentStore = RLR.lobbyStore(outgoing: true, fewPeople: true)
        let sent = try LobbyKitRender.bitmap(RLR.panel(sentStore))
        try LobbyKitRender.save(sent, "reversi-lobby-sent")

        // 게임 잠그기(시안 st-ggl-sent): 방 문 닫힘 · 같이 못 하는 사람 둘(맨 뒤 · 흐림 · '이 게임 못 함') + 풀이 한 줄 + 경고 알림.
        DuelRoomsHub.store = nil
        let ggl = RLR.lobbyStore(blocked: true)
        ggl.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let gglBitmap = try LobbyKitRender.bitmap(RLR.panel(ggl))
        try LobbyKitRender.save(gglBitmap, "reversi-ggl")

        for (name, bitmap) in [("lobby", lobby), ("stake", stake), ("rules", rules), ("sent", sent), ("ggl", gglBitmap)] {
            #expect(bitmap.pixelsWide == 1640 && bitmap.pixelsHigh == 1200, "\(name) 가 \(bitmap.pixelsWide)×\(bitmap.pixelsHigh)px 다 — 820×600 대기창이 아니다")
            #expect(RLR.yellow(bitmap) == 0, "\(name) 에 노란 상자가 있다 — Picker/Menu/TextField 가 섞였다")
        }
        // 시트는 머리 아래를 덮고(뒤가 흐려진다) 머리(게임 이름 · 책 단추)는 그대로다 — 시트 그림자가 머리 아래 끝에 3 남짓 스민다.
        let header = CGRect(x: 0, y: 0, width: DuelLobbyLayout.contentSize.width, height: DuelLobbyLayout.headerHeight - 8)
        #expect(RLR.diff(lobby, stake, header) <= 6, "판돈 시트가 머리를 가렸다")
        #expect(RLR.diff(lobby, stake, RLR.leftColumn) > 60 && RLR.diff(lobby, rules, RLR.leftColumn) > 60, "시트가 안 떴다")
        #expect(RLR.diff(stake, rules, CGRect(x: 200, y: 60, width: 420, height: 200)) > 60, "판돈 시트와 규칙 시트가 같다")
        // 보낸 신청이 서면 왼쪽 칸에 ③ 칸이 서고 [연습 시작]이 꺼진다(보낸 신청이 떠 있는 동안 — 0.4.6 `canStartAIMatch` 그대로).
        #expect(RLR.diff(lobby, sent, RLR.leftColumn) > 60, "보낸 신청 칸이 안 섰다")
        #expect(!sentStore.canStartAIMatch && store.canStartAIMatch)
        // 알림 알약은 창 아래 가운데에 뜬다(경고).
        let toast = CGRect(x: 200, y: DuelLobbyLayout.contentSize.height - 70, width: 420, height: 52)
        ggl.notice = nil
        let gglQuiet = try LobbyKitRender.bitmap(RLR.panel(ggl))
        #expect(RLR.diff(gglBitmap, gglQuiet, toast) > 60, "막힘 알림 알약이 창 아래에 안 떴다")
        // 방 문이 열리면 오른쪽 칸 맨 위에 기다리는 방 칸이 선다(인계 §3 — 탭 대신).
        DuelRoomsHub.store = nil
        let closed = try LobbyKitRender.bitmap(RLR.panel(RLR.lobbyStore()))
        #expect(RLR.diff(lobby, closed, RLR.rightColumn) > 60, "방 문이 열렸는데 오른쪽 칸이 그대로다")
        #expect(RLR.diff(lobby, closed, RLR.leftColumn) <= 2, "방 칸이 왼쪽 칸(나)을 흔들었다")

        // 핵심 글(시안 · 인계 §4 · §6 · §9).
        #expect(ReversiRecordSource.headerLine(store) == "5승 2패 1무 · 2위 · 승점 +3", "판 머리글 캡슐 글이 0.4.6 과 갈렸다")
        #expect(ReversiRecordSource.bandLine(store) == "5승 2패 1무 · 2위", "그림 띠 내 전적 딱지에 승점이 남았다(열 게임 같은 꼴 — #d_aDb0JFlIefFq)")
        #expect(ReversiText.incomingLine(stake: 10, remaining: 30.5) == "10 · 31초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(ReversiText.incomingLine(stake: 0, remaining: 65) == "판돈 없이 · 1분 05초", "남은 시간이 같은 글(§9)이 아니다")
        #expect(ReversiText.outgoingLine(stake: 10, remaining: 30.5) == "10 · 답을 기다려요 · 31초")
        #expect(ReversiText.liveLine(stake: 3, elapsed: 245, watchers: 2) == "3 · 관전 2")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(ReversiText.liveLine(stake: 0, elapsed: 30, watchers: 0) == "판돈 없이")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(ReversiText.status(for: RLR.yetphone) == "앱 업데이트가 필요해요", "같은 상태 같은 글(§9)이 아니다")
        #expect(ReversiText.status(for: RLR.haepari) == "대결 중")
        #expect(ReversiText.status(for: RLR.user("집중", 10, focus: true)) == "집중 모드")
        #expect(ReversiText.status(for: RLR.haneul) == DuelLobbyText.blockedStatus)
        #expect(ReversiText.signedPoints(3) == "+3" && ReversiText.points(3) == "승점 +3", "순위 값이 0.4.6 승점 숫자와 갈렸다")
        #expect(ReversiText.challengeWithStake(5) == "5 걸고 신청하기" && ReversiText.stakePromptChosen(5) == "판돈 5 · 이기면 +5")
        // 같이 못 하는 사람 · 대결 중인 사람은 맨 뒤 쪽으로(0.4.6 정렬 그대로) — 같이 못 하는 사람이 맨 뒤다.
        let order = [RLR.haneul, RLR.yetphone, RLR.haepari, RLR.gureum, RLR.somsatang]
            .sorted { ReversiOpponentSection.rank($0) < ReversiOpponentSection.rank($1) }.map(\.displayName)
        #expect(order == ["솜사탕", "구름빵", "해파리", "옛폰", "하늘"], "\(order)")
        #expect(ReversiLobbyNotice.from("소마 그룹 사람끼리는 할 수 없는 게임이에요")?.kind == .warning)
        #expect(ReversiLobbyNotice.from(GameBlockText.blockedFallback)?.kind == .warning)
        #expect(ReversiLobbyNotice.from("신청을 보냈어요")?.kind == .info)
        #expect(ReversiLobbyNotice.from(nil) == nil)
    }
}
