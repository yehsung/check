import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 1:1 길건너 대기창〕 대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로".
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-crossy.png` · `st-stake.png` · `st-rules.png` · `st-ggl-sent.png` 와 나란히 보려고
// **실제 길건너 패널**(`CrossyDuelPanel`)로 대기창 · 판돈 시트 · 규칙 시트 · 게임 잠그기 판을 그린다. 그림은 CHECK_LOBBY_RENDER_DIR 이
// 있을 때만 `crossy-*.png` 로 남긴다(창은 띄우지 않는다). 단언은 크기(1640×1200 @2x) · 노란 상자 0 · 핵심 글 · 칸이 서는지.
// "지금"은 스토어 시계(`clock`)로 고정한다 — 받은 · 보낸 신청 남은 초가 그림마다 같다.

@MainActor
private enum CLR {
    static let now = Date(timeIntervalSince1970: 1_794_293_600)

    static func user(_ name: String, _ suffix: Int, character: String? = nil, working: Bool = false, capable: Bool = true,
                     inMatch: Bool = false, focused: Bool = false, blocked: Bool = false) -> CrossyDuelUser {
        CrossyDuelUser(id: "00000000-0000-0000-0000-\(String(format: "%012d", suffix))", displayName: name, characterID: character,
                       isWorking: working, isCapable: capable, inMatch: inMatch, isFocused: focused, gameBlocked: blocked)
    }

    static let somsatang = user("솜사탕", 1, character: "fox", working: true)
    static let junho = user("준호", 2, character: "squirrel", working: true)
    static let haepari = user("해파리", 3, character: "jellyfish", inMatch: true)
    static let haneul = user("하늘", 4, focused: true)
    static let yetphone = user("옛폰", 5, capable: false)
    static let minsu = user("민수", 6)
    static let seoyeon = user("서연", 7, character: "ghost")
    static let gureum = user("구름빵", 8)
    static let me = user("지우", 9, character: "shiba")
    static let meFace = ChessPlayerFace(name: "지우", avatarURL: nil, characterID: "shiba")
    /// 이 빌드가 초상을 그릴 수 있는 캐릭터 전부를 아는 표(앱의 `WorkTimerStore.appUserCharacters` 시작값과 같다 — 시안처럼 캐릭터 얼굴).
    static let characters = AppUserCharacterDirectory(knownIDs: AppUserAvatarArt.knownIDs)

    /// 시안 m-crossy 와 같은 꼴의 로비 — 받은 신청 · 보낸 신청 · 상대(근무 중 · 대결 중 · 집중 · 옛 앱) · 순위(내 줄 강조).
    /// `blocked` 는 시안 st-ggl-sent 꼴(받은 · 보낸 신청 없음 · 같이 못 하는 사람 둘 맨 뒤). `fewPeople` 는 상대를 둘로 줄여 순위 칸까지 한 그림에.
    static func lobbyStore(blocked: Bool = false, fewPeople: Bool = false) -> CrossyDuelStore {
        let store = CrossyDuelStore(clock: { now })
        store.hasLoadedLobby = true
        store.users = blocked
            ? [somsatang, junho, yetphone, user("하늘", 4, blocked: true), user("서연", 7, character: "ghost", blocked: true)]
            : fewPeople ? [somsatang, haepari] : [somsatang, junho, haepari, haneul, yetphone]
        store.record = CrossyDuelRecord(wins: 7, losses: 3, draws: 1)
        store.rubyBalance = 42
        store.duelGroup.noteServerStakes([0, 3, 5, 10])
        if !blocked {
            store.incoming = [CrossyDuelInvite(id: "in-1", peer: minsu, stake: 5, expiresAt: now.addingTimeInterval(47.5))]
            store.outgoing = CrossyDuelInvite(id: "out-1", peer: seoyeon, stake: 10, expiresAt: now.addingTimeInterval(30.5))
        }
        store.ranking = CrossyDuelRankingBoard(entries: [
            CrossyDuelRankEntry(id: somsatang.id, rank: 1, user: somsatang, wins: 8, losses: 1, draws: 0, points: 7),
            CrossyDuelRankEntry(id: gureum.id, rank: 2, user: gureum, wins: 6, losses: 2, draws: 0, points: 4),
            CrossyDuelRankEntry(id: me.id, rank: 4, user: me, wins: 7, losses: 3, draws: 1, points: 4)
        ], me: CrossyDuelMyRank(rank: 4, wins: 7, losses: 3, draws: 1, points: 4), recordSince: nil)
        return store
    }

    /// 기다리는 방 둘(시안 '달토끼 · 판돈 없이 · 2분째 기다림' · '민수 · 3 · 방금').
    static func roomStore() -> DuelRoomStore {
        let store = DuelRoomStore(clock: { now })
        store.doorOpen = true
        let ms = now.timeIntervalSince1970 * 1_000
        store.rooms[.crossyDuel] = [
            DuelRoom(id: "00000000-0000-4000-8000-000000000031", game: .crossyDuel, stake: 0, createdMs: ms - 125_000,
                     host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000131", displayName: "달토끼", character: "ghost")),
            DuelRoom(id: "00000000-0000-4000-8000-000000000032", game: .crossyDuel, stake: 3, createdMs: ms - 5_000,
                     host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000132", displayName: "민수", character: nil))
        ]
        store.loadedGames.insert(.crossyDuel)
        store.rubyBalanceSource = { 42 }
        return store
    }

    static func panel(_ store: CrossyDuelStore, stakeTarget: CrossyDuelUser? = nil, stake: CrossyDuelStake? = nil,
                      rules: Bool = false) -> some View {
        CrossyDuelPanel(store: store, me: { meFace }, clipsOverflowInsteadOfScroll: true,
                        previewStakeTarget: stakeTarget, previewStakeSelection: stake, previewRules: rules,
                        previewMyUserID: me.id, previewCharacters: characters)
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

@Suite("맥 0.4.7 · 1:1 길건너 대기창", .serialized)
@MainActor
struct V0407CrossyLobbyRenderTests {
    @Test("대기창 · 판돈 시트 · 규칙 시트 · 순위 · 게임 잠그기 — 820×600 한 장씩, 시안과 같은 칸")
    func crossyLobbyMatchesTheMock() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = CLR.roomStore()
        let store = CLR.lobbyStore()
        let lobby = try LobbyKitRender.bitmap(CLR.panel(store))
        try LobbyKitRender.save(lobby, "crossy-lobby")
        let stake = try LobbyKitRender.bitmap(CLR.panel(store, stakeTarget: CLR.somsatang, stake: .five))
        try LobbyKitRender.save(stake, "crossy-stake")
        let rules = try LobbyKitRender.bitmap(CLR.panel(store, rules: true))
        try LobbyKitRender.save(rules, "crossy-rules")

        // 순위 칸까지(방 문 닫힘 · 상대 둘 — 오른쪽 칸 아래까지 한 그림에).
        DuelRoomsHub.store = nil
        let rankStore = CLR.lobbyStore(fewPeople: true)
        let ranking = try LobbyKitRender.bitmap(CLR.panel(rankStore))
        try LobbyKitRender.save(ranking, "crossy-lobby-ranking")

        // 게임 잠그기(시안 st-ggl-sent): 방 문 닫힘 · 같이 못 하는 사람 둘(맨 뒤 · 흐림 · '이 게임 못 함') + 풀이 한 줄 + 경고 알림.
        let ggl = CLR.lobbyStore(blocked: true)
        ggl.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let gglBitmap = try LobbyKitRender.bitmap(CLR.panel(ggl))
        try LobbyKitRender.save(gglBitmap, "crossy-ggl")

        for (name, bitmap) in [("lobby", lobby), ("stake", stake), ("rules", rules), ("ranking", ranking), ("ggl", gglBitmap)] {
            #expect(bitmap.pixelsWide == 1640 && bitmap.pixelsHigh == 1200, "\(name) 가 \(bitmap.pixelsWide)×\(bitmap.pixelsHigh)px 다 — 820×600 대기창이 아니다")
            #expect(CLR.yellow(bitmap) == 0, "\(name) 에 노란 상자가 있다 — Picker/Menu/TextField 가 섞였다")
        }
        // 시트는 머리 아래를 덮고(뒤가 흐려진다) 머리(게임 이름 · 책 단추)는 그대로다 — 시트 그림자가 머리 아래 끝에 3 남짓 스민다.
        let header = CGRect(x: 0, y: 0, width: DuelLobbyLayout.contentSize.width, height: DuelLobbyLayout.headerHeight - 8)
        #expect(CLR.diff(lobby, stake, header) <= 6, "판돈 시트가 머리를 가렸다")
        #expect(CLR.diff(lobby, stake, CLR.leftColumn) > 60 && CLR.diff(lobby, rules, CLR.leftColumn) > 60, "시트가 안 떴다")
        #expect(CLR.diff(stake, rules, CGRect(x: 200, y: 60, width: 420, height: 120)) > 60, "판돈 시트와 규칙 시트가 같다")
        // 받은 · 보낸 신청이 없으면 왼쪽 칸은 그림 띠만(빈 머리를 남기지 않는다 — 연습도 없다).
        let quietLeft = CGRect(x: DuelLobbyLayout.sidePadding, y: DuelLobbyLayout.headerHeight + DuelLobbyLayout.bandHeight + 12,
                               width: DuelLobbyLayout.columnWidth, height: 300)
        #expect(CLR.diff(lobby, gglBitmap, quietLeft) > 60, "받은 · 보낸 신청 칸이 안 섰다")
        let empty = try LobbyKitRender.bitmap(CLR.panel(CLR.lobbyStore(blocked: true)))
        #expect(CLR.diff(gglBitmap, empty, quietLeft) <= 2, "받은 · 보낸 신청이 없는데 왼쪽 칸 그림 띠 아래에 무언가 섰다")
        // 알림 알약은 창 아래 가운데에 뜬다(경고).
        let toast = CGRect(x: 200, y: DuelLobbyLayout.contentSize.height - 70, width: 420, height: 52)
        #expect(CLR.diff(gglBitmap, empty, toast) > 60, "막힘 알림 알약이 창 아래에 안 떴다")
        // 방 문이 열리면 오른쪽 칸 맨 위에 기다리는 방 칸이 선다(인계 §3 — 탭 대신).
        let closed = try LobbyKitRender.bitmap(CLR.panel(CLR.lobbyStore()))
        #expect(CLR.diff(lobby, closed, CLR.rightColumn) > 60, "방 문이 열렸는데 오른쪽 칸이 그대로다")
        #expect(CLR.diff(lobby, closed, CLR.leftColumn) <= 2, "방 칸이 왼쪽 칸(나)을 흔들었다")

        // 핵심 글(시안 · 인계 §4 · §6 · §9).
        #expect(CrossyDuelRecordSource.headerLine(store) == "7승 3패 1무 · 4위", "그림 띠 내 전적 딱지가 0.4.6 머리글 캡슐 글이 아니다")
        let unranked = CLR.lobbyStore()
        unranked.ranking = nil
        #expect(CrossyDuelRecordSource.headerLine(unranked) == "7승 3패 1무", "순위를 모르는데 등수를 지어냈다")
        #expect(CrossyDuelText.incomingLine(stake: 5, remaining: 47.5) == "5 · 48초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(CrossyDuelText.incomingLine(stake: 0, remaining: 65) == "판돈 없이 · 1분 05초", "남은 시간이 같은 글(§9)이 아니다")
        #expect(CrossyDuelText.outgoingLine(stake: 10, remaining: 30.5) == "10 · 답을 기다려요 · 31초")
        #expect(CrossyDuelText.status(for: CLR.yetphone) == "앱 업데이트가 필요해요", "같은 상태 같은 글(§9)이 아니다")
        #expect(CrossyDuelText.status(for: CLR.haepari) == "대결 중")
        #expect(CrossyDuelText.status(for: CLR.haneul) == "집중 모드")
        #expect(CrossyDuelText.status(for: CLR.somsatang) == "근무 중")
        #expect(CrossyDuelText.status(for: CLR.minsu) == "근무 안 함")   // #d_aDb0JFlIefFq 열 게임 같은 글
        #expect(CrossyDuelText.status(for: CLR.user("하늘", 4, blocked: true)) == DuelLobbyText.blockedStatus)
        #expect(CrossyDuelText.signedPoints(4) == "+4" && CrossyDuelText.signedPoints(0) == "+0" && CrossyDuelText.signedPoints(-1) == "-1",
                "순위 값이 0.4.6 승점 숫자('승점 +4')와 갈렸다")
        #expect(CrossyDuelText.challengeWithStake(5) == "5 걸고 신청하기" && CrossyDuelText.stakePromptChosen(5) == "판돈 5 · 이기면 +5")
        #expect(CrossyDuelText.challengeWithStake(0) == "판돈 없이 신청하기")
        #expect(CrossyDuelText.stakePromptTitle(name: "솜사탕") == "솜사탕님에게 신청")
        #expect(store.offeredStakes.map(\.rawValue) == [0, 3, 5, 10], "판돈 시트 칸이 서버 판돈(0 = 판돈 없이) 그대로가 아니다")
        // 규칙 시트에 로비에서 뺀 글(머리 부제 · '이렇게 겨뤄요' 세 줄 · 상대 목록 안내)이 모였다(인계 §5-2).
        #expect(CrossyDuelText.howTitle == "이렇게 겨뤄요" && CrossyDuelText.howLines.count == 3)
        #expect(CrossyDuelText.subtitle == "100점에 먼저 닿으면 이겨요")
        #expect(CrossyLobbyRenderSource.rulesSheet.contains("CrossyDuelText.subtitle")
                && CrossyLobbyRenderSource.rulesSheet.contains("CrossyDuelText.howLines")
                && CrossyLobbyRenderSource.rulesSheet.contains("CrossyDuelText.lobbyCaption"), "규칙 시트에 로비에서 뺀 글이 없다")
        #expect(CrossyDuelLobbyNotice.from("소마 그룹 사람끼리는 할 수 없는 게임이에요")?.kind == .warning)
        #expect(CrossyDuelLobbyNotice.from(GameBlockText.blockedFallback)?.kind == .warning)
        #expect(CrossyDuelLobbyNotice.from("상대가 신청을 받지 않았어요")?.kind == .info)
        #expect(CrossyDuelLobbyNotice.from(nil) == nil)
    }
}

/// 규칙 시트 소스(주석을 걷고 본다) — 시트 본문이 로비에서 뺀 글을 그리는지 되묻는다.
private enum CrossyLobbyRenderSource {
    static var rulesSheet: String {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/check/CrossyDuelPanelLobby.swift")
        let code = V0317ShopTests.stripped((try? String(contentsOf: url, encoding: .utf8)) ?? "")
        guard let start = code.range(of: "struct CrossyDuelRulesSheet") else { return "" }
        return String(code[start.lowerBound...])
    }
}
