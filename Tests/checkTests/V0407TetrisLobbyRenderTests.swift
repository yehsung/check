import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 〔맥 0.4.7 · 대기창 한 모양〕 1:1 테트리스 대기창(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로").
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-tetris.png` 와 같은 꼴의 가짜 값(받은 신청 둘 · 보낸 신청 · 방 둘 · 상대 넷 ·
// 지금 대결 중 · 순위)으로 실제 패널(`TetrisDuelPanel`)을 그린다. 그림은 CHECK_LOBBY_RENDER_DIR 이 있을 때만 남긴다(창은 띄우지 않는다).
// 단언은 크기(1640×1200 @2x) · 핵심 글 · 같은 장면에서 한 값만 바꾼 기준선과의 잉크 차.

private let tlNow = Date(timeIntervalSince1970: 1_800_000_000)
private let tlNowMs = 1_800_000_000_000.0
private let tlLavender = lobbyAccentRGB   // 강조색(맥 파랑 · 이름은 라벤더 가지 때 그대로)

private func tlUser(_ name: String, _ n: Int, character: String? = nil, working: Bool = false, capable: Bool = true,
                    inMatch: Bool = false, focused: Bool = false, blocked: Bool = false) -> TetrisDuelUser {
    TetrisDuelUser(id: "00000000-0000-4000-8000-\(String(format: "%012d", n))", displayName: name, avatarURL: nil,
                   characterID: character, isWorking: working, isCapable: capable, inMatch: inMatch, isFocused: focused,
                   gameBlocked: blocked)
}

private let tlMinsu = tlUser("민수", 1)
private let tlJelly = tlUser("해파리", 2, character: "jellyfish", inMatch: true)
private let tlSeoyeon = tlUser("서연", 3, character: "ghost")
private let tlSom = tlUser("솜사탕", 4, character: "fox", working: true)
private let tlGureum = tlUser("구름빵", 5)
private let tlOld = tlUser("옛폰", 6, capable: false)
private let tlJunho = tlUser("준호", 7, character: "squirrel")
private let tlBada = tlUser("바다", 8, character: "shiba")
private let tlMe = tlUser("지우", 9, character: "aing")

/// 시안 m-tetris 와 같은 값. `invites` 가 거짓이면 받은 · 보낸 신청이 없다(기준선).
@MainActor
private func tlStore(invites: Bool = true, users: [TetrisDuelUser]? = nil, live: Bool = true) -> TetrisDuelStore {
    let store = TetrisDuelStore()
    store.pollStepSeconds = 3_600
    store.gameLoopStepSeconds = 3_600
    store.clock = { tlNow }
    store.uptime = { 1_000 }
    store.hasLoadedLobby = true
    store.hasLoadedRanking = true
    store.rankingEnabled = true
    store.spectatorFeaturesEnabled = true
    store.rubyBalance = 42
    store.record = TetrisDuelRecord(wins: 7, losses: 3, draws: 1)
    store.users = users ?? [tlSom, tlGureum, tlJelly, tlOld]
    if live {
        store.liveMatches = [
            TetrisDuelLiveMatch(id: "live-1", a: tlJunho, b: tlSeoyeon, stake: .five, startedAt: tlNow.addingTimeInterval(-70),
                                watchers: 1),
            TetrisDuelLiveMatch(id: "live-2", a: tlBada, b: tlSom, stake: .three, startedAt: tlNow.addingTimeInterval(-200)),
        ]
    }
    store.ranking = TetrisDuelRankingBoard(
        entries: [
            TetrisDuelRankEntry(id: tlBada.id, rank: 1, user: tlBada, wins: 10, losses: 2, draws: 0, points: 8),
            TetrisDuelRankEntry(id: tlMe.id, rank: 2, user: tlMe, wins: 7, losses: 3, draws: 1, points: 4),
            TetrisDuelRankEntry(id: tlGureum.id, rank: 3, user: tlGureum, wins: 3, losses: 3, draws: 0, points: 0),
            TetrisDuelRankEntry(id: tlOld.id, rank: 4, user: tlOld, wins: 1, losses: 3, draws: 0, points: -2),
        ],
        me: TetrisDuelMyRank(rank: 2, wins: 7, losses: 3, draws: 1, points: 4),
        recordSince: nil)
    guard invites else { return store }
    store.incoming = [
        TetrisDuelInvite(id: "in-1", peer: tlMinsu, stake: 5, expiresAt: tlNow.addingTimeInterval(48)),
        TetrisDuelInvite(id: "in-2", peer: tlJelly, stake: 3, expiresAt: tlNow.addingTimeInterval(65)),
    ]
    store.outgoing = TetrisDuelInvite(id: "out-1", peer: tlSeoyeon, stake: 10, expiresAt: tlNow.addingTimeInterval(31))
    return store
}

/// 방 스토어(문 열림 · 테트리스 방 둘 — 시안 '달토끼 판돈 없이 · 2분째 기다림' · '민수 3 · 방금').
@MainActor
private func tlRooms(door: Bool = true) -> DuelRoomStore {
    let store = DuelRoomStore(clock: { tlNow })
    store.doorOpen = door
    store.rooms[.tetris] = [
        DuelRoom(id: "00000000-0000-4000-8000-000000000101", game: .tetris, stake: 0, createdMs: tlNowMs - 130_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000201", displayName: "달토끼", character: "ghost")),
        DuelRoom(id: "00000000-0000-4000-8000-000000000102", game: .tetris, stake: 3, createdMs: tlNowMs - 10_000,
                 host: DuelRoomHost(userID: "00000000-0000-4000-8000-000000000202", displayName: "민수")),
    ]
    store.loadedGames.insert(.tetris)
    store.rubyBalanceSource = { 42 }
    return store
}

@MainActor
private func tlPanel(_ store: TetrisDuelStore, stake: TetrisDuelUser? = nil, chosen: TetrisDuelStake? = nil,
                     rules: Bool = false) -> some View {
    TetrisDuelPanel(store: store, clipsOverflowInsteadOfScroll: true, previewStakeTarget: stake,
                    previewStakeSelection: chosen, previewRules: rules)
}

/// `rect`(pt) 안에서 `target` 과 채널마다 `tolerance` 안쪽인 픽셀 수.
private func tlCount(_ bitmap: NSBitmapImageRep, near target: (Int, Int, Int), tolerance: Int = 20, in rect: CGRect) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return -1 }
    let bpr = bitmap.bytesPerRow, spp = bitmap.samplesPerPixel
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2))
    guard x0 <= x1, y0 <= y1 else { return 0 }
    var hits = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let o = y * bpr + x * spp
            if abs(Int(data[o]) - target.0) <= tolerance, abs(Int(data[o + 1]) - target.1) <= tolerance,
               abs(Int(data[o + 2]) - target.2) <= tolerance { hits += 1 }
        }
    }
    return hits
}

/// 두 그림에서 채널 차가 24 를 넘는 픽셀 수(`rect` 안).
private func tlDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, in rect: CGRect) -> Int {
    guard let da = a.bitmapData, let db = b.bitmapData, a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh else { return -1 }
    let spp = a.samplesPerPixel, bpr = a.bytesPerRow
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(a.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(a.pixelsHigh - 1, Int(rect.maxY * 2))
    var differ = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let o = y * bpr + x * spp
            if (0..<3).contains(where: { abs(Int(da[o + $0]) - Int(db[o + $0])) > 24 }) { differ += 1 }
        }
    }
    return differ
}

/// 두 칸 자리(pt) — 공용 틀 값에서만 나온다.
private var tlLeft: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding, y: DuelLobbyLayout.headerHeight,
           width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}
private var tlRight: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding + DuelLobbyLayout.columnWidth + DuelLobbyLayout.columnSpacing,
           y: DuelLobbyLayout.headerHeight, width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}
/// 왼쪽 칸 그림 띠 아래(받은 · 보낸 신청 자리).
private var tlBelowBand: CGRect {
    CGRect(x: tlLeft.minX, y: tlLeft.minY + DuelLobbyLayout.columnTop + DuelLobbyLayout.bandHeight,
           width: tlLeft.width, height: tlLeft.height - DuelLobbyLayout.columnTop - DuelLobbyLayout.bandHeight)
}

@Suite("맥 0.4.7 · 1:1 테트리스 대기창", .serialized)
@MainActor
struct V0407TetrisLobbyRenderTests {
    @Test("대기창 한 장 — 820×600 두 칸 · 받은 신청 둘(한 카드) · 보낸 신청 · 방 · 상대 · 지금 대결 중(시안 m-tetris)")
    func lobby() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = tlRooms()
        let rep = try LobbyKitRender.bitmap(tlPanel(tlStore()))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200, "대기창이 820×600 이 아니다(\(rep.pixelsWide)×\(rep.pixelsHigh))")
        try LobbyKitRender.save(rep, "tetris-lobby")

        // 받은 신청의 [수락](라벤더 채움) — 신청이 없으면 그림 띠 아래가 빈다(같은 장면에서 신청만 뺀 기준선).
        let bare = try LobbyKitRender.bitmap(tlPanel(tlStore(invites: false)))
        let accept = tlCount(rep, near: tlLavender, in: tlBelowBand)
        let none = tlCount(bare, near: tlLavender, in: tlBelowBand)
        print("[테트리스 대기창] 띠 아래 라벤더 \(accept)px · 신청 없음 \(none)px")
        #expect(accept > none + 3_000, "받은 신청 [수락] 이 안 보인다")

        // 글(시안과 같은 꼴 · 지금 글 그대로).
        #expect(TetrisDuelText.recordLine(tlStore()) == "7승 3패 1무 · 2위")
        #expect(TetrisDuelText.incomingLine(stake: 5, seconds: 48) == "5 · 48초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(TetrisDuelText.incomingLine(stake: 3, seconds: 65) == "3 · 1분 05초")  // 셋째 판 decl-15 — '이기면 +N' 뺌
        #expect(TetrisDuelText.incomingLine(stake: 0, seconds: 9) == "판돈 없이 · 9초")
        #expect(TetrisDuelText.outgoingLine(stake: 10, seconds: 31) == "10 · 답을 기다려요 · 31초")
        #expect(TetrisDuelText.outgoingLine(stake: 0, seconds: 31) == "판돈 없이 · 답을 기다려요 · 31초",
                "판돈 없는 보낸 신청이 '· 0' 으로 읽힌다")
        #expect(TetrisDuelText.liveLine(stake: 5, elapsedSeconds: 70, watchers: 1) == "5 · 관전 1")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(TetrisDuelText.liveLine(stake: 3, elapsedSeconds: 200, watchers: 0) == "3", "보는 사람이 없는데 관전 수를 쓴다")  // 셋째 판 decl-15 — 지난 시간 뺌
        #expect(TetrisDuelLobbyClock.secondsLeft(until: tlNow.addingTimeInterval(47.9), now: tlNow) == 47)
        #expect(TetrisDuelLobbyClock.secondsLeft(until: tlNow.addingTimeInterval(-3), now: tlNow) == 0)
        // 상태 글(같은 상태는 같은 글 — 인계 §9).
        #expect(TetrisDuelOpponentRow.statusLine(tlOld) == .plain("앱 업데이트가 필요해요"))
        #expect(TetrisDuelOpponentRow.statusLine(tlUser("하늘", 10, focused: true)) == .plain("집중 모드"))
        #expect(TetrisDuelOpponentRow.statusLine(tlJelly) == .plain("대결 중"))
        #expect(TetrisDuelOpponentRow.statusLine(tlSom) == .working("근무 중"))
        #expect(TetrisDuelOpponentRow.statusLine(tlGureum) == .plain("근무 안 함"))   // #d_aDb0JFlIefFq 열 게임 같은 글
    }

    @Test("대기창 아래쪽 — 지금 대결 중 · 테트리스 순위(1~3위 라벤더 · 내 줄 틴트) · 순위 값은 승점")
    func lobbyLower() throws {
        // 방 · 신청이 없고 상대가 둘이면 순위 칸까지 한 화면에 든다(앱은 칸이 스크롤된다).
        let store = tlStore(invites: false, users: [tlSom, tlGureum])
        let frame = DuelLobbyFrame(title: TetrisDuelText.title, onRules: {}, scrolls: false, drawsWindowDots: true) {
            TetrisDuelLobbyMine(store: store)
        } right: {
            TetrisDuelLobbyOthers(store: store, myUserID: tlMe.id, onChallenge: { _ in }, onCreateRoom: {})
        }
        let rep = try LobbyKitRender.bitmap(frame)
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "tetris-lobby-lower")
        let noRanking = tlStore(invites: false, users: [tlSom, tlGureum])
        noRanking.ranking = nil
        let empty = try LobbyKitRender.bitmap(DuelLobbyFrame(title: TetrisDuelText.title, scrolls: false) {
            TetrisDuelLobbyMine(store: noRanking)
        } right: {
            TetrisDuelLobbyOthers(store: noRanking, myUserID: tlMe.id, onChallenge: { _ in }, onCreateRoom: {})
        })
        let ranked = tlCount(rep, near: tlLavender, in: tlRight)
        let unranked = tlCount(empty, near: tlLavender, in: tlRight)
        print("[테트리스 순위] 오른쪽 칸 라벤더 \(ranked)px · 순위 없음 \(unranked)px")
        #expect(ranked > unranked + 150, "순위 칸이 순위를 안 그린다(1~3위 라벤더 · '나' 딱지)")
        #expect(TetrisDuelText.rankValue(8) == "+8" && TetrisDuelText.rankValue(0) == "0" && TetrisDuelText.rankValue(-2) == "-2")
        #expect(TetrisDuelText.rankCaption(since: nil) == "승점 = 승 − 패")
        #expect(TetrisDuelText.rankingTitle == "테트리스 순위")
    }

    @Test("판돈 시트 — [신청] → '<이름>님에게 신청' · 고른 판돈 요약 · '5 걸고 신청하기'(안 골랐으면 꺼짐)")
    func stakeSheet() throws {
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = tlRooms()
        let chosen = try LobbyKitRender.bitmap(tlPanel(tlStore(), stake: tlSom, chosen: .five))
        #expect(chosen.pixelsWide == 1640 && chosen.pixelsHigh == 1200)
        try LobbyKitRender.save(chosen, "tetris-stake")
        let unchosen = try LobbyKitRender.bitmap(tlPanel(tlStore(), stake: tlSom, chosen: nil))
        let sheet = CGRect(x: (820 - DuelLobbyLayout.sheetWidth) / 2, y: DuelLobbyLayout.headerHeight,
                           width: DuelLobbyLayout.sheetWidth, height: 260)
        let on = tlCount(chosen, near: tlLavender, in: sheet)
        let off = tlCount(unchosen, near: tlLavender, in: sheet)
        print("[테트리스 판돈 시트] 라벤더 고름 \(on)px · 안 고름 \(off)px")
        #expect(on > off + 3_000, "판돈을 골라도 확인 단추가 안 켜진다(처음엔 아무것도 안 골라져야 한다)")
        #expect(DuelLobbyText.challengeTitle(tlSom.displayName) == "솜사탕님에게 신청")
        #expect(TetrisDuelText.challengeWithStake(5) == "5 걸고 신청하기")
        #expect(TetrisDuelText.challengeWithStake(0) == "판돈 없이 신청하기")
        #expect(TetrisDuelText.stakePromptChosen(5) == "판돈 5 · 이기면 +5")
    }

    @Test("규칙 시트 — 머리 책 단추 · 로비에서 뺀 부제 · 안내와 다섯 줄 규칙")
    func rulesSheet() throws {
        let rep = try LobbyKitRender.bitmap(tlPanel(tlStore(), rules: true))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "tetris-rules")
        let plain = try LobbyKitRender.bitmap(tlPanel(tlStore()))
        let top = CGRect(x: 200, y: DuelLobbyLayout.headerHeight, width: 420, height: 300)
        #expect(tlDiff(rep, plain, in: top) > 50_000, "규칙 시트가 안 내려왔다")
        #expect(TetrisDuelText.rules.map(\.title) == ["공격", "방해 줄", "승부", "연결", "판돈"])
        #expect(TetrisDuelText.subtitle == "공격형 · 먼저 꼭대기까지 쌓이면 져요")
    }

    @Test("게임 잠그기(GGL v2) — 같이 못 하는 사람 줄(흐림 · '이 게임 못 함' · 단추 글 그대로 꺼짐) + 풀이 줄 + 경고 알림")
    func gameBlocked() throws {
        let blockedA = tlUser("하늘", 11, blocked: true)
        let blockedB = tlUser("서연", 12, character: "ghost", blocked: true)
        let store = tlStore(invites: false, users: [tlSom, tlGureum, tlOld, blockedA, blockedB], live: false)
        store.notice = "소마 그룹 사람끼리는 할 수 없는 게임이에요"
        let rep = try LobbyKitRender.bitmap(tlPanel(store))
        #expect(rep.pixelsWide == 1640 && rep.pixelsHigh == 1200)
        try LobbyKitRender.save(rep, "tetris-ggl")
        #expect(TetrisDuelOpponentRow.statusLine(blockedA) == .muted("이 게임 못 함"))
        #expect(DuelLobbyText.blockedLegend == "이 게임 못 함 · 같은 그룹이라 이 게임을 함께 할 수 없는 사람이에요")
        #expect(TetrisDuelText.noticeKind("소마 그룹 사람끼리는 할 수 없는 게임이에요") == .warning)
        #expect(TetrisDuelText.noticeKind(GameBlockText.blockedFallback) == .warning)
        #expect(TetrisDuelText.noticeKind("신청을 보냈어요") == .info, "기준선: 보통 안내는 경고가 아니다")
        // 알림은 창 아래 가운데 하나 — 칸 위가 아니다(안내를 빼면 아래 띠만 달라진다).
        store.notice = nil
        let quiet = try LobbyKitRender.bitmap(tlPanel(store))
        let bottom = CGRect(x: 0, y: 600 - 80, width: 820, height: 80)
        let upper = CGRect(x: 0, y: 0, width: 820, height: 600 - 90)
        #expect(tlDiff(rep, quiet, in: bottom) > 2_000, "경고 알림이 창 아래에 안 뜬다")
        #expect(tlDiff(rep, quiet, in: upper) == 0, "알림이 칸을 밀었다")
    }

    @Test("방 문이 열리면 오른쪽 칸 맨 위에 기다리는 방 · 기준선: 문 닫힘이면 그 자리가 상대 고르기")
    func roomsSectionFollowsTheDoor() throws {
        // 옛 V03xxDuelRoomsTests '여섯 로비 왼쪽 열 방 탭'의 테트리스 몫 — 방 탭이 오른쪽 칸 ⑤ 로 옮겨 와 여기서 잰다.
        let saved = DuelRoomsHub.store
        defer { DuelRoomsHub.store = saved }
        DuelRoomsHub.store = tlRooms(door: true)
        let open = try LobbyKitRender.bitmap(tlPanel(tlStore(invites: false)))
        DuelRoomsHub.store = tlRooms(door: false)
        let closed = try LobbyKitRender.bitmap(tlPanel(tlStore(invites: false)))
        let top = CGRect(x: tlRight.minX, y: tlRight.minY, width: tlRight.width, height: 160)
        let diff = tlDiff(open, closed, in: top)
        print("[테트리스 대기방] 오른쪽 칸 위 차 \(diff)px")
        #expect(diff > 5_000, "문을 열어도 오른쪽 칸 위가 그대로다(기다리는 방이 안 섰다)")
        #expect(tlDiff(open, closed, in: tlLeft) == 0, "방 칸이 왼쪽 칸을 건드렸다")
    }

    @Test("대기창 얼굴은 한 곳(`tetrisLobbyFace`)이 그 사람 id · 사진 · 착용값을 넘긴다")
    func lobbyFacesCarryTheirOwnPerson() throws {
        // 없으면: 로비 얼굴 다섯 자리를 공용 얼굴로 옮기며 id 나 착용값을 빠뜨려도 초록이다(그 자리만 이니셜 · 남의 캐릭터가 선다).
        let url = CheckCoreSourceLayout.macDirectory.appendingCheckSourcePath("TetrisDuelPanel.swift")
        let code = try String(contentsOf: url, encoding: .utf8)
        #expect(code.contains("DuelLobbyFace(name: user.displayName, userID: user.id, avatarURL: user.avatarURL.flatMap(URL.init(string:)),"))
        #expect(code.contains("characterHint: user.characterID, size: size, isWorking: showsWorking && user.isWorking)"))
        for site in ["tetrisLobbyFace(invite.peer)", "tetrisLobbyFace(user, showsWorking: true)", "tetrisLobbyFace(entry.user)",
                     "tetrisLobbyFace(live.a, size: 32)", "tetrisLobbyFace(live.b, size: 32)"] {
            #expect(code.contains(site), "대기창 얼굴 자리가 빠졌다: \(site)")
        }
    }

    @Test("창 단계 — 대기창은 820×600, 판(대결)은 지금 판 크기 900×554")
    func stageSizes() throws {
        let lobby = try LobbyKitRender.bitmap(tlPanel(tlStore()))
        let playing = tlStore()
        playing.match = TetrisDuelMatchState(
            id: "7e7e0000-0000-4000-8000-000000000070", stake: 5, seed: 7, opponent: tlMinsu,
            acceptedAt: tlNow, readyDeadline: tlNow.addingTimeInterval(24), startAt: nil, maxEnd: nil, meReady: true,
            opponentBoard: .empty, isFinished: false, outcome: nil, endReason: nil, rubyDelta: nil, finishedAt: nil)
        playing.phase = .ready
        let board = try LobbyKitRender.bitmap(tlPanel(playing))
        #expect(lobby.pixelsWide == 1640 && lobby.pixelsHigh == 1200)
        #expect(board.pixelsWide == 1800 && board.pixelsHigh == 1108, "판 화면 크기가 바뀌었다(\(board.pixelsWide)×\(board.pixelsHigh))")
        #expect(CheckTetrisDuelWindowController.lobbyContentSize == NSSize(width: 820, height: 600))
        #expect(CheckTetrisDuelWindowController.boardContentSize == NSSize(width: 900, height: 554))
    }
}
