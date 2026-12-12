import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// v0.3.27 1:1 오목 **화면** 렌더 — 로비 · 대국(흑 차례 X) · 결과 · 규칙 보기 · 팝오버 배너 · 미니게임 헤더 입구.
// 맥 0.4.7 — 로비는 1:1 대기창 공용 틀(820×600 · 두 칸)이다. 로비 단언은 새 모양의 같은 뜻으로 고쳤다(칸 자리는 `DuelLobbyLayout`).
//
// 전부 ImageRenderer(scale 2)로 그리고 `CHECK_SNAPSHOT_DIR/gomoku/` 에 PNG 를 남긴다 — 사람이 직접 열어 본다
// (디자인 작업에서 초록 테스트는 아무것도 증명하지 않는다). 모든 장에서 **노란 상자(255,204,0) 픽셀 0** 을 단언한다:
// Picker/Menu/TextField 가 섞이면 ImageRenderer 가 그 자리를 노란 상자로 그리고, 그 자리의 픽셀 검증은 눈이 먼다.
//
// 스토어는 네트워크 없는 `GomokuStore()` 를 만들어 상태를 직접 채운다(§6.3 "전부 internal set").
// 공유 인스턴스(`store.gomoku`)는 건드리지 않는다 — 병렬로 도는 팝오버 렌더 테스트의 배너가 켜진다.

// MARK: - 픽스처

private func gpUser(_ name: String, _ suffix: Int, working: Bool = true, capable: Bool = true,
                    inMatch: Bool = false, character: String? = "shiba", center: String? = nil) -> GomokuUser {
    GomokuUser(
        id: "00000000-0000-0000-0000-\(String(format: "%012d", suffix))",
        displayName: name, avatarURL: nil, characterID: character,
        isWorking: working, isCapable: capable, inMatch: inMatch, center: center
    )
}

/// 같은 사람에 **센터만** 얹은 사본. 다른 칸은 한 글자도 안 바꾼다 — 그래야 두 그림의 차이가
/// 오직 배지에서만 온다(이름·상태가 함께 바뀌면 배선이 끊겨도 차이가 나서 초록이 된다).
private func gpWithCenter(_ user: GomokuUser, _ center: String) -> GomokuUser {
    var copy = user
    copy.center = center
    return copy
}

private let gpMinsu = gpUser("민수", 11, character: "fox")
private let gpJunho = gpUser("준호", 12, character: "squirrel")

private func gpUsers() -> [GomokuUser] {
    [
        gpUser("지영", 13, working: false),
        gpMinsu,
        gpUser("태화", 14, inMatch: true),
        gpUser("옛버전사용자", 15, capable: false),
        gpJunho,
        gpUser("서연", 16, character: "ghost"),
        gpUser("하늘", 17, working: false),
        gpUser("바다", 18),
        gpUser("가장긴별명열두글자입니다", 19),
        gpUser("산", 20, working: false)
    ]
}

@MainActor
private func gpLobbyStore(outgoing: Bool) -> GomokuStore {
    let store = GomokuStore()
    store.users = gpUsers()
    store.record = GomokuRecord(wins: 7, losses: 3, draws: 1)
    store.rubyBalance = 42
    store.selectedStake = .five
    if outgoing {
        store.outgoing = GomokuInvite(id: "out-1", peer: gpJunho, stake: 10, expiresAt: Date().addingTimeInterval(31))
        store.notice = "준호님이 수락하면 대결이 시작돼요"
    } else {
        store.incoming = [
            GomokuInvite(id: "in-1", peer: gpMinsu, stake: 5, expiresAt: Date().addingTimeInterval(48)),
            GomokuInvite(id: "in-2", peer: gpUser("서연", 16, character: "ghost"), stake: 3, expiresAt: Date().addingTimeInterval(55))
        ]
        store.notice = "지영님은 지금 근무 중이 아니에요"
    }
    return store
}

/// K01(3-3) 모양 — 흑 F8·G8·H6·H7 이 있으면 **H8 이 흑의 3-3 금수**다(규범 판정·스텁 흉내 모두). 나머지 돌은 멀리 둔다.
@MainActor
private func gpPlayingBoard() -> GomokuBoard {
    var board = GomokuBoard()
    for notation in ["F8", "G8", "H6", "H7", "L4"] {
        if let p = GomokuPoint(notation: notation) { board[p] = .black }
    }
    for notation in ["C3", "M12", "K13", "B14", "D12"] {
        if let p = GomokuPoint(notation: notation) { board[p] = .white }
    }
    return board
}

@MainActor
private func gpPlayingStore(turn: GomokuColor) -> GomokuStore {
    let store = GomokuStore()
    store.phase = .playing
    store.rubyBalance = 32
    store.record = GomokuRecord(wins: 7, losses: 3, draws: 1)
    store.isWindowVisible = false
    store.match = GomokuMatchState(
        id: "match-1", stake: 10, myColor: .black, opponent: gpMinsu, board: gpPlayingBoard(),
        lastMove: GomokuPoint(notation: "D12"), moveCount: 10, turn: turn,
        deadline: Date().addingTimeInterval(18), isFinished: false, outcome: nil, endReason: nil,
        rubyDelta: nil, blackPassed: false
    )
    return store
}

@MainActor
private func gpResultStore(outcome: GomokuOutcome, reason: GomokuEndReason) -> GomokuStore {
    let store = GomokuStore()
    store.phase = .result
    store.rubyBalance = outcome == .won ? 52 : 32
    store.record = GomokuRecord(wins: 8, losses: 3, draws: 1)
    var board = gpPlayingBoard()
    for notation in ["D9", "E9", "F9", "G9", "H9"] {
        if let p = GomokuPoint(notation: notation) { board[p] = .black }
    }
    let delta: Int
    switch outcome {
    case .won: delta = 10
    case .lost: delta = -10
    case .draw: delta = 0
    }
    store.match = GomokuMatchState(
        id: "match-1", stake: 10, myColor: .black, opponent: gpMinsu, board: board,
        lastMove: GomokuPoint(notation: "H9"), moveCount: 21, turn: nil, deadline: nil, isFinished: true,
        outcome: outcome, endReason: reason, rubyDelta: delta, blackPassed: false
    )
    return store
}

private let gpMe = GomokuPlayerFace(name: "영식", avatarURL: nil, characterID: "shiba")

@MainActor
private func gpPanel(_ store: GomokuStore, me: GomokuPlayerFace = gpMe) -> some View {
    GomokuPanel(store: store, me: { me }, clipsOverflowInsteadOfScroll: true)
}

/// 판 왼쪽 위(창 좌표, pt). 레이아웃 상수에서만 나온다.
private var gpBoardOrigin: CGPoint {
    CGPoint(
        x: GomokuWindowLayout.contentPadding,
        y: GomokuWindowLayout.contentPadding + GomokuWindowLayout.headerHeight + GomokuWindowLayout.headerSpacing
    )
}

// MARK: - 화면

@MainActor
@Test
func gomokuLobbyRendersWithoutYellowBoxes() throws {
    // 0.4.7 — 로비는 대기창 820×600(판 1240×700 은 판 단계 크기다).
    let size = DuelLobbyLayout.contentSize
    for (name, outgoing) in [("lobby", false), ("lobby-outgoing", true)] {
        let bitmap = try gpBitmap(gpPanel(gpLobbyStore(outgoing: outgoing)))
        gpSave(bitmap, name: name)
        #expect(bitmap.pixelsWide == Int(size.width) * 2 && bitmap.pixelsHigh == Int(size.height) * 2,
                "\(name) 가 \(bitmap.pixelsWide)×\(bitmap.pixelsHigh)px 다 — 고정 창을 넘치거나 모자란다")
        #expect(gpYellowPixels(bitmap) == 0, "\(name) 에 노란 상자가 있다 — Picker/Menu/TextField 가 섞였다")
    }

    // 상대가 많아도 목록이 창을 키우거나 다른 칸을 밀지 않는다(2026-09-16 실측 결함: 10명에서 카드가 창 아래로 뚫고 나갔다).
    // 0.4.7 — 칸마다 따로 스크롤하므로 사람 수가 바꾸는 것은 **오른쪽 칸**뿐이고, 창 크기와 왼쪽 칸(나)은 한 픽셀도 그대로다.
    let crowded = try gpBitmap(gpPanel(gpLobbyStore(outgoing: false)))
    let sparse = gpLobbyStore(outgoing: false)
    sparse.users = Array(sparse.users.prefix(2))
    let few = try gpBitmap(gpPanel(sparse))
    #expect(crowded.pixelsWide == few.pixelsWide && crowded.pixelsHigh == few.pixelsHigh, "사람 수가 창 크기를 바꿨다")
    #expect(gpMaxChannelDifference(crowded, few, rect: gpLobbyLeftColumn) <= 2, "상대 목록이 왼쪽 칸(나)을 흔들었다")
    #expect(gpMaxChannelDifference(crowded, few, rect: gpLobbyRightColumn) > 60, "사람 수가 달라도 상대 칸이 그대로다")
}

/// 상대 목록 조회가 실패하면 빈 목록을 "대결할 사람이 없어요"로 말하지 않는다 — 연결 안내와 [다시 불러오기].
@MainActor
@Test
func lobbyLoadFailureShowsConnectionHelpInsteadOfAnEmptyList() throws {
    func store(users: [GomokuUser], failed: Bool, loaded: Bool) -> GomokuStore {
        let store = gpLobbyStore(outgoing: false)
        store.users = users
        store.incoming = []
        store.notice = nil
        store.lobbyLoadFailed = failed
        store.hasLoadedLobby = loaded
        return store
    }
    let failedEmpty = try gpBitmap(gpPanel(store(users: [], failed: true, loaded: false)))
    let failedList = try gpBitmap(gpPanel(store(users: gpUsers(), failed: true, loaded: true)))
    let emptyLoaded = try gpBitmap(gpPanel(store(users: [], failed: false, loaded: true)))
    let loading = try gpBitmap(gpPanel(store(users: [], failed: false, loaded: false)))
    let okList = try gpBitmap(gpPanel(store(users: gpUsers(), failed: false, loaded: true)))
    gpSave(failedEmpty, name: "lobby-load-failed")
    gpSave(failedList, name: "lobby-load-failed-with-list")
    gpSave(emptyLoaded, name: "lobby-empty")
    gpSave(loading, name: "lobby-loading")
    for (name, bitmap) in [("failedEmpty", failedEmpty), ("failedList", failedList), ("emptyLoaded", emptyLoaded), ("loading", loading)] {
        #expect(gpYellowPixels(bitmap) == 0, "\(name) 에 노란 상자가 있다")
    }
    // 상대 고르기 카드(0.4.7 — 오른쪽 칸)에서 실패 화면이 '상대 없음'·'불러오는 중'과 다르게 그려진다.
    let list = gpLobbyRightColumn
    #expect(gpMaxChannelDifference(failedEmpty, emptyLoaded, rect: list) > 60, "조회 실패가 '대결할 사람이 없어요'와 똑같이 보인다")
    #expect(gpMaxChannelDifference(loading, emptyLoaded, rect: list) > 60, "불러오는 중이 '대결할 사람이 없어요'와 똑같이 보인다")
    #expect(gpMaxChannelDifference(failedList, okList, rect: list) > 60, "목록이 있을 때 조회 실패 안내가 안 보인다")
}

/// 사각형(pt) 안에서 두 비트맵의 채널 최대 차(0 이면 한 바이트도 다르지 않다).
private func gpMaxChannelDifference(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep, rect: CGRect) -> Int {
    guard let a = lhs.bitmapData, let b = rhs.bitmapData,
          lhs.pixelsWide == rhs.pixelsWide, lhs.pixelsHigh == rhs.pixelsHigh else { return 255 }
    let spp = lhs.samplesPerPixel, bpr = lhs.bytesPerRow
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(lhs.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(lhs.pixelsHigh - 1, Int(rect.maxY * 2))
    guard x0 <= x1, y0 <= y1 else { return 255 }
    var worst = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let offset = y * bpr + x * spp
            for channel in 0..<min(3, spp) {
                worst = max(worst, abs(Int(a[offset + channel]) - Int(b[offset + channel])))
            }
        }
    }
    return worst
}

@MainActor
@Test
func blackTurnMarksForbiddenPointsWithAnX() throws {
    let blackTurn = try gpBitmap(gpPanel(gpPlayingStore(turn: .black)))
    let whiteTurn = try gpBitmap(gpPanel(gpPlayingStore(turn: .white)))
    gpSave(blackTurn, name: "playing-black-turn")
    gpSave(whiteTurn, name: "playing-white-turn")
    #expect(gpYellowPixels(blackTurn) == 0)
    #expect(gpYellowPixels(whiteTurn) == 0)

    let geometry = GomokuBoardGeometry(side: GomokuWindowLayout.boardSide)
    let h8 = try #require(GomokuPoint(notation: "H8"))
    let spot = geometry.location(of: h8)
    let x = gpBoardOrigin.x + spot.x, y = gpBoardOrigin.y + spot.y
    let marked = gpPixel(blackTurn, x: x, y: y)
    let plain = gpPixel(whiteTurn, x: x, y: y)
    #expect(gpIsForbiddenRed(marked), "내가 흑이고 흑 차례인데 H8(3-3 금수)에 X 가 없다 \(marked)")
    #expect(!gpIsForbiddenRed(plain), "백 차례인데 X 가 그려졌다 \(plain)")

    // 돌이 놓인 자리에는 X 가 없다(F8 은 흑돌 — 가운데가 어둡다).
    let f8 = try #require(GomokuPoint(notation: "F8"))
    let stone = geometry.location(of: f8)
    let onStone = gpPixel(blackTurn, x: gpBoardOrigin.x + stone.x, y: gpBoardOrigin.y + stone.y)
    #expect(!gpIsForbiddenRed(onStone), "흑돌 위에 X 가 겹쳤다 \(onStone)")
}

@MainActor
@Test
func gomokuResultRendersWinAndLoss() throws {
    for (name, outcome, reason) in [("result-won", GomokuOutcome.won, GomokuEndReason.five),
                                    ("result-lost-timeout", .lost, .timeout),
                                    ("result-draw", .draw, .boardFull)] {
        let bitmap = try gpBitmap(gpPanel(gpResultStore(outcome: outcome, reason: reason)))
        gpSave(bitmap, name: name)
        #expect(gpYellowPixels(bitmap) == 0, "\(name) 에 노란 상자가 있다")
    }
}

@MainActor
@Test
func rulesOverlayRendersAllSixExamples() throws {
    let store = gpPlayingStore(turn: .black)
    store.isRulesVisible = true
    let bitmap = try gpBitmap(gpPanel(store))
    gpSave(bitmap, name: "rules")
    #expect(gpYellowPixels(bitmap) == 0)

    // 오버레이가 판을 가린다 — 규칙을 연 판과 안 연 판의 H8 자리 픽셀이 다르다.
    let plain = try gpBitmap(gpPanel(gpPlayingStore(turn: .black)))
    #expect(gpDiffCount(bitmap, plain) > 100_000, "규칙 보기가 화면을 거의 안 바꾼다")
    #expect(GomokuRuleExample.all.count == 6)
}

// MARK: - 대국 채팅(v0.3.28 · v0.3.30 오른쪽 열 안) · 지금 대결 중 · 자동 착수

/// 대국 화면 **채팅 카드**의 창 좌표(v0.3.30 — 오른쪽 열 안, 카드들과 [기권] 사이). 숫자는 레이아웃 상수에서만 뽑는다.
/// 위: 두 카드(84×2) + 간격 10×2 + 판돈 줄(상태 상자 한 줄 = 최소 높이 44) + 간격 10. 아래: [기권] 34 + 간격 10.
/// 실측(2026-09-17): 넓은 획 행 72·156(상대 카드) · 314(채팅 카드 윗변) · 523·547·552·576(칩 두 줄) ·
/// 584·624(입력칸) · 636(채팅 카드 아랫변) · 646~680([기권]).
private var gpChatCard: CGRect {
    let top = gpMatchSideColumn.minY + GomokuWindowLayout.playerCardHeight * 2
        + GomokuWindowLayout.matchSideSpacing * 3 + 44
    let bottom = gpMatchSideColumn.maxY - 34 - GomokuWindowLayout.matchSideSpacing
    return CGRect(x: gpMatchSideColumn.minX, y: top, width: gpMatchSideColumn.width, height: bottom - top)
}

/// 대국 화면 오른쪽 열(두 사람·판돈·상태줄·채팅·기권 — v0.3.30 부터 이 열 하나다).
private var gpMatchSideColumn: CGRect {
    CGRect(x: gpBoardOrigin.x + GomokuWindowLayout.boardSide + GomokuWindowLayout.columnSpacing,
           y: gpBoardOrigin.y, width: GomokuWindowLayout.sideColumnWidth, height: GomokuWindowLayout.bodyHeight)
}

@MainActor
private func gpChatStore(muted: Bool = false, messages: Bool = true, draft: String = "") -> GomokuStore {
    let store = gpPlayingStore(turn: .black)
    store.isMuted = muted
    store.chatDraft = draft
    if messages {
        let now = Date(timeIntervalSince1970: 1_784_000_000)
        store.chat = [
            GomokuChatMessage(seq: 1, isMine: false, sentAt: now, quick: nil, body: "안녕하세요, 잘 부탁해요"),
            GomokuChatMessage(seq: 2, isMine: true, sentAt: now.addingTimeInterval(20),
                              quick: .gg, body: GomokuQuickPhrase.gg.text)
        ]
        store.chatSeq = 2
    }
    return store
}

@MainActor
private func gpLiveMatches(_ count: Int) -> [GomokuLiveMatch] {
    let now = Date()
    return (0..<count).map { index in
        GomokuLiveMatch(
            id: "live-\(index)",
            a: gpUser("대결자\(index)", 30 + index, inMatch: true),
            b: gpUser("상대\(index)", 60 + index, inMatch: true),
            stake: [GomokuStake.three, .five, .ten][index % 3],
            startedAt: now.addingTimeInterval(-Double(60 * (index + 1) + 15))
        )
    }
}

/// 채팅 카드가 **실제로 픽셀을 그리는지** 재는 장. 빈 로그 · 말풍선 둘 · 음소거 셋이 서로 달라야 한다
/// (셋 다 "아무것도 안 그림"이면 세 비교가 전부 0 이 되어 한꺼번에 빨개진다).
@MainActor
@Test
func chatColumnDrawsLogQuickPhrasesAndComposer() throws {
    let empty = try gpBitmap(gpPanel(gpChatStore(messages: false)))
    let talking = try gpBitmap(gpPanel(gpChatStore()))
    let muted = try gpBitmap(gpPanel(gpChatStore(muted: true)))
    let typed = try gpBitmap(gpPanel(gpChatStore(messages: false, draft: "한 수만 더 생각해 볼게요")))
    gpSave(talking, name: "playing-chat")
    gpSave(muted, name: "playing-chat-muted")
    for (name, bitmap) in [("empty", empty), ("talking", talking), ("muted", muted), ("typed", typed)] {
        // 입력칸이 노란 상자로 그려지면(진짜 AppKit 위젯이 스냅샷에 섞이면) 이 자리의 픽셀 검증이 통째로 눈이 먼다.
        #expect(gpYellowPixels(bitmap) == 0, "\(name) 에 노란 상자가 있다 — 채팅 입력칸이 대체 경로를 안 탔다")
    }
    #expect(gpMaxChannelDifference(empty, talking, rect: gpChatCard) > 60, "말풍선이 그려지지 않았다")
    #expect(gpMaxChannelDifference(empty, muted, rect: gpChatCard) > 30, "음소거해도 대화 자리가 그대로다")
    #expect(gpMaxChannelDifference(empty, typed, rect: gpChatCard) > 30, "입력칸에 친 글자가 안 그려졌다")
    // 내 말풍선은 accent 배경이다 — 빈 로그보다 파란 잉크가 확실히 많아야 한다(머리글 토글도 accent 라 '차이'로 잰다).
    #expect(gpAccentInk(talking, rect: gpChatCard) > gpAccentInk(empty, rect: gpChatCard) + 200,
            "내 말풍선(accent 배경)이 안 보인다")
    // 판·두 사람 카드·[기권]은 채팅이 바뀐다고 흔들리지 않는다(채팅 카드가 제 자리 밖을 침범하지 않는다).
    let board = CGRect(x: gpBoardOrigin.x, y: gpBoardOrigin.y,
                       width: GomokuWindowLayout.boardSide, height: GomokuWindowLayout.boardSide)
    #expect(gpMaxChannelDifference(empty, talking, rect: board) <= 2, "채팅이 판 그림을 흔들었다")
    let resign = CGRect(x: gpMatchSideColumn.minX, y: gpChatCard.maxY + 2,
                        width: gpMatchSideColumn.width, height: gpMatchSideColumn.maxY - gpChatCard.maxY - 2)
    #expect(gpMaxChannelDifference(empty, talking, rect: resign) <= 2, "대화가 쌓이자 [기권]이 밀렸다")

    // --- 빠른 문구 격자를 **따로** 잰다 ---
    // 위 네 장은 격자에 대해 모두 같은 입력(isSendingChat·isOpponentMuted·opponentChatCapable·chatNotice 가
    // 전부 같다)이라 격자가 네 장에서 같은 자리·같은 픽셀로 앉아 **모든 차이값에서 상쇄된다** —
    // `GomokuQuickPhraseGrid(store: store)` 한 줄을 지워도 위 단언이 전부 초록이었다(2026-09-16 실측).
    // v0.3.30: 칩 4열 × 2줄 · 칩 높이 24pt · 줄 간격 5pt → 격자 높이 2×24 + 5 = 53pt.
    // 격자 아래는 간격 8 + 입력 줄 40 + 카드 안쪽 여백 12 = 60pt 다.
    let chipHeight = 24, chipGap = 5, chipRows = 2
    let gridHeight = CGFloat(chipRows * chipHeight + (chipRows - 1) * chipGap)
    let gridBand = CGRect(x: gpChatCard.minX, y: gpChatCard.maxY - 60 - gridHeight,
                          width: gpChatCard.width, height: gridHeight)
    // ① 칩이 **실제로 픽셀을 그린다** — 높이 24pt 짜리 상자 두 줄이 예산 자리에 정확히 선다.
    //    (재는 사각형을 채팅 카드로 좁힌다 — [기권]의 채운 면은 연속한 넓은 행이라 24pt 짝을 가짜로 만든다.)
    let chipTops = gpBoxTops(talking, rect: gpChatCard, height: chipHeight)
    #expect(chipTops == (0..<chipRows).map { Int(gridBand.minY) + $0 * (chipHeight + chipGap) },
            "빠른 문구 칩 \(chipRows)줄(높이 \(chipHeight)pt · 간격 \(chipGap)pt)이 예산 자리에 없다 — 찾은 줄 \(chipTops)")
    // ② 격자는 로그 **아래 고정**이다 — 말이 오가도, 음소거해도 그 자리가 안 움직인다.
    #expect(gpMaxChannelDifference(empty, talking, rect: gridBand) <= 2, "대화가 쌓이자 빠른 문구 격자가 밀렸다")
    #expect(gpMaxChannelDifference(empty, muted, rect: gridBand) <= 2, "음소거하자 빠른 문구 격자가 밀렸다")
    // ③ 보내는 중이면 칩이 비활성으로 흐려진다(`.disabled(store.isSendingChat)`). 격자 자리에서만 재서
    //    머리글 토글·보내기 버튼이 같이 흐려지는 것과 섞이지 않게 한다.
    let sendingStore = gpChatStore()
    sendingStore.isSendingChat = true
    let sending = try gpBitmap(gpPanel(sendingStore))
    gpSave(sending, name: "playing-chat-sending")
    #expect(gpYellowPixels(sending) == 0, "sending 에 노란 상자가 있다")
    #expect(gpMaxChannelDifference(talking, sending, rect: gridBand) > 30,
            "보내는 중인데 빠른 문구 칩이 그대로다 — 그 자리에 격자가 없다")

    // 결과 화면에도 채팅 카드가 남는다(끝난 뒤 인사 120초) — 오른쪽 열 아래쪽(결과 카드 밑)에서 잰다.
    let finished = gpResultStore(outcome: .won, reason: .five)
    finished.chat = gpChatStore().chat
    let result = try gpBitmap(gpPanel(finished))
    gpSave(result, name: "result-chat")
    #expect(gpYellowPixels(result) == 0)
    let resultChat = CGRect(x: gpMatchSideColumn.minX, y: gpMatchSideColumn.minY + 300,
                            width: gpMatchSideColumn.width, height: gpMatchSideColumn.height - 300)
    #expect(gpMaxChannelDifference(try gpBitmap(gpPanel(gpResultStore(outcome: .won, reason: .five))),
                                   result, rect: resultChat) > 60,
            "결과 화면에서 채팅 카드가 사라졌다 — 끝난 뒤 인사할 자리가 없다")
}

/// 채팅 로그는 **언제나 최신 말에 붙는다**.
///
/// 이 자리는 픽셀로 못 잰다: 앱 갈래는 `ScrollView` 인데 ImageRenderer 는 그 안을 못 그려서, 스냅샷은
/// 언제나 클립 갈래(맨 아래 = 최신)만 본다. 그래서 앱만 맨 위에 멈춰 있어도 렌더 검증이 전부 초록이었다
/// (2026-09-16 실측: 앱 갈래에 `ScrollViewReader`·`defaultScrollAnchor`·`scrollTo` 가 하나도 없었다).
/// 정본은 `MessageConversationView`(CheckMessageView.swift) — 두 갈래가 **같은 끝**을 그리고, 맨 아래로
/// 보내는 계기 셋이 **한 함수 안에** 모여 있다. 여기서는 그 네 조각이 서 있는지를 소스로 묻는다.
@Test
func chatLogSticksToTheNewestMessageInBothBranches() throws {
    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    let column = try #require(gpRegion(panel, from: "private struct GomokuChatCard: View {",
                                       to: "private struct GomokuChatBubble: View {"))
    #expect(column.contains("ScrollViewReader"), "채팅 로그가 ScrollViewReader 없이 그려진다 — 최신 말로 못 내려간다")
    #expect(column.contains(".defaultScrollAnchor(.bottom)"), "채팅 로그가 처음부터 맨 아래에 서지 않는다")
    #expect(column.contains("proxy.scrollTo("), "맨 아래로 보내는 호출이 없다")
    // 계기 셋 — 하나만 빠져도 **그 상황에서만** 위에 멈춘다(그래서 셋을 따로 묻는다).
    #expect(column.contains(".onAppear"), "처음 열 때 맨 아래로 가지 않는다")
    #expect(column.contains("onChange(of: store.match?.id)"), "판이 바뀌어도 앞 판 자리에 멈춰 있다")
    #expect(column.contains("onChange(of: store.chat.last?.seq)"), "새 말이 와도 따라 내려가지 않는다")
    // 클립 갈래(스냅샷)도 **같은 끝**이다 — 두 그림이 다르면 스냅샷으로 아무것도 확인할 수 없다.
    #expect(column.contains("overlay(alignment: .bottom)"), "스냅샷 갈래가 아래(최신)를 기준으로 그리지 않는다")
}

/// 로비 "지금 대결 중" — v0.3.29 부터 **자르지 않고 스크롤한다**(옛 상한 `maxCards = 6` 과 "외 N건" 줄은 없앴다 · 사용자 요구).
///
/// 0.4.7 — '지금 대결 중'은 오른쪽 칸(상대)의 한 칸(줄 64)이고 칸 전체가 따로 스크롤한다. 칸 하나만 그려 높이를 재면
/// N 판 = 머리 46(위 18 · 글 20 · 아래 8) + N×64 + 줄 사이 선 (N−1) 이 **정확히** 선다 — 상한으로 접거나 자르면 20판이 그보다 짧다.
@MainActor
@Test
func lobbyRightColumnScrollsLiveMatchesInsteadOfTruncating() throws {
    func section(_ count: Int) throws -> NSBitmapImageRep {
        let store = gpLobbyStore(outgoing: false)
        store.liveMatches = gpLiveMatches(count)
        return try gpBitmap(GomokuLiveSection(store: store)
            .frame(width: DuelLobbyLayout.columnWidth)
            .background(DuelLobbyTheme.background)
            .foregroundStyle(DuelLobbyTheme.label)
            .environment(\.colorScheme, .dark))
    }
    for count in [1, 3, 12, 20] {
        let bitmap = try section(count)
        if count == 3 { gpSave(bitmap, name: "lobby-live-matches") }
        #expect(gpYellowPixels(bitmap) == 0, "\(count)판 칸에 노란 상자가 있다")
        let expected = 46 + count * Int(DuelLobbyLayout.watchRowHeight) + (count - 1)
        #expect(bitmap.pixelsHigh == expected * 2,
                "\(count)판인데 칸이 \(bitmap.pixelsHigh / 2)pt 다(기대 \(expected)) — 줄을 자르거나 접는다")
    }

    // 로비 전체: 대결이 있으면 오른쪽 칸이 바뀌고, 왼쪽 칸(나)은 대결 수와 무관하게 그대로다(두 칸이 서로의 자리를 침범하지 않는다).
    let quiet = gpLobbyStore(outgoing: false)
    quiet.users = Array(quiet.users.prefix(2))
    let busy = gpLobbyStore(outgoing: false)
    busy.users = quiet.users
    busy.liveMatches = gpLiveMatches(3)
    let tooMany = gpLobbyStore(outgoing: false)
    tooMany.users = quiet.users
    tooMany.liveMatches = gpLiveMatches(20)
    let quietBitmap = try gpBitmap(gpPanel(quiet))
    let busyBitmap = try gpBitmap(gpPanel(busy))
    let tooManyBitmap = try gpBitmap(gpPanel(tooMany))
    gpSave(tooManyBitmap, name: "lobby-live-matches-many")
    #expect(gpYellowPixels(busyBitmap) == 0 && gpYellowPixels(tooManyBitmap) == 0)
    #expect(gpMaxChannelDifference(quietBitmap, busyBitmap, rect: gpLobbyRightColumn) > 60, "'지금 대결 중' 칸이 안 그려졌다")
    #expect(gpMaxChannelDifference(quietBitmap, busyBitmap, rect: gpLobbyLeftColumn) <= 2, "대결 중 목록이 왼쪽 칸을 흔들었다")
    #expect(tooManyBitmap.pixelsHigh == busyBitmap.pixelsHigh, "대결이 많으면 창이 자란다 — 칸 안에서 스크롤해야 한다")

    // 소스 계약 — 상한·접기가 정말 없고, 칸 스크롤은 공용 틀의 두 갈래(앱 ScrollView · 스냅샷 클립)를 탄다.
    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    let column = try #require(gpRegion(panel, from: "struct GomokuLiveSection: View {", to: "private struct GomokuLiveRow: View {"))
    #expect(!column.contains("maxCards") && !column.contains("prefix("), "'지금 대결 중'이 아직 상한으로 자른다")
    #expect(!column.contains("GomokuText.more("), "'지금 대결 중'이 아직 '외 N건'으로 접는다")
    #expect(column.contains("ForEach(Array(store.liveMatches.enumerated())"), "'지금 대결 중'이 서버 목록을 그대로 다 그리지 않는다")
    let root = try #require(gpRegion(panel, from: "struct GomokuPanel: View {", to: "private struct GomokuHeader: View {"))
    #expect(root.contains("scrolls: !clipsOverflowInsteadOfScroll"),
            "대기창이 앱에서 칸 스크롤을 안 켠다(또는 스냅샷 클립 갈래가 없다) — 넘치는 대결을 볼 길이 없다")
}

/// 로비의 판돈 카드는 없다(v0.3.29) — 판돈은 [도전] 뒤에만 고른다.
///
/// 0.4.7 — 로비는 두 칸(왼쪽 나 · 오른쪽 상대, 칸 383)이다. 두 가지를 잰다. ① 상대 줄의 [도전](라벤더 틴트 글)이 **오른쪽 칸 안**
/// 오른쪽 끝(줄 오른쪽 여백 16)에서 끝난다 — 칸 폭을 다 쓰고 칸 밖으로 안 넘친다. ② 판돈 칸 부품은 로비 칸에 없고 **판돈 시트에만**
/// 있다(소스).
@MainActor
@Test
func lobbyIsTwoColumnsAndTheStakeCardIsGone() throws {
    let store = gpLobbyStore(outgoing: false)
    store.liveMatches = gpLiveMatches(3)
    let bitmap = try gpBitmap(gpPanel(store))
    gpSave(bitmap, name: "lobby-two-columns")
    #expect(gpYellowPixels(bitmap) == 0, "두 칸 로비에 노란 상자가 있다")

    // ① [도전] 틴트 단추(라벤더 글)가 오른쪽 칸 오른쪽 끝까지 간다.
    let challenge = gpAccentBounds(bitmap, rect: gpLobbyRightColumn)
    #expect(challenge.count > 100, "상대 칸에 [도전] 단추가 안 보인다")
    #expect(challenge.box.maxX > gpLobbyRightColumn.maxX - 40,
            "[도전] 단추가 x \(challenge.box.maxX)pt 에서 끝난다 — 상대 칸이 \(Int(DuelLobbyLayout.columnWidth))pt 폭을 안 쓴다")
    #expect(challenge.box.maxX < gpLobbyRightColumn.maxX, "[도전] 단추가 상대 칸 밖으로 넘친다")

    // ② 소스 계약 — 판돈 칸은 로비 칸에서 사라지고 **판돈 시트에만** 있다. 로비는 공용 틀 하나이고 세 번째 열(채팅 폭)이 없다.
    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    let lobby = try #require(gpRegion(panel, from: "private struct GomokuLobby: View {", to: "enum GomokuLobbyNotice {"))
    #expect(lobby.contains("DuelLobbyFrame("), "로비가 공용 대기창 틀을 안 쓴다")
    #expect(!lobby.contains("DuelStakePicker(") && !lobby.contains("DuelStakeSheet("), "로비 칸에 아직 판돈 칸이 있다")
    let sheet = try #require(gpRegion(panel, from: "private struct GomokuStakeSheet: View {", to: "private struct GomokuRulesSheet: View {"))
    #expect(sheet.contains("DuelStakeSheet("), "판돈 시트에 판돈 칸이 없다")
    let root = try #require(gpRegion(panel, from: "struct GomokuPanel: View {", to: "private struct GomokuHeader: View {"))
    #expect(!root.contains("chatWidth"), "로비가 아직 세 번째 열(chatWidth)을 그린다")
}

/// 판돈 시트(0.4.7 — 옛 가운데 작은 창 자리): [도전]을 누르면 창 머리 **바로 아래**로 '<이름>님에게 신청' 시트가 내려오고
/// 뒤(두 칸)는 흐려진다. 판돈 칸 셋(3 · 5 · 10)이 각자 자리에 있다 — 하나를 고르면 그 칸만 라벤더로 찬다.
///
/// v0.3.30 그대로: 시트는 **아무것도 안 골라진 채** 열리고(지난번 판돈 `store.selectedStake` 로 강조하지 않는다),
/// 확인 단추는 고르기 전엔 꺼진 '[도전]', 고르면 같은 자리에서 채운 '[N 걸고 도전하기]'다(시트는 [취소]가 늘 옆에 있다).
@MainActor
@Test
func stakePromptDimsTheLobbyAndDrawsThreeStakeButtons() throws {
    let sheet = CGRect(x: (DuelLobbyLayout.contentSize.width - DuelLobbyLayout.sheetWidth) / 2, y: DuelLobbyLayout.headerHeight,
                       width: DuelLobbyLayout.sheetWidth, height: 320)
    func lobbyStore(balance: Int?) -> GomokuStore {
        let store = gpLobbyStore(outgoing: false)
        store.liveMatches = gpLiveMatches(3)
        // 지난번에 10 을 걸었다 — 새 시트가 이 값을 강조하면 v0.3.29 의 "열자마자 골라져 있음"이 되살아난 것이다.
        store.selectedStake = .ten
        store.rubyBalance = balance
        return store
    }
    func promptBitmap(selection: GomokuStake?, balance: Int?) throws -> NSBitmapImageRep {
        try gpBitmap(GomokuPanel(store: lobbyStore(balance: balance), me: { gpMe },
                                 clipsOverflowInsteadOfScroll: true, previewStakeTarget: gpMinsu,
                                 previewStakeSelection: selection))
    }
    /// 판돈 칸 줄(시트 안 · 제목 · 부제 아래 높이 44)을 셋으로 쪼갠 각 칸이 **기준 그림과 얼마나 다른가**(채널 최대 차).
    /// 칸마다 루비 그림(분홍 · 보라)이 있어 라벤더 잉크로는 못 가른다 — 골라진 칸만 면(밝은 알약)과 글 색이 바뀐다.
    func thirds(_ bitmap: NSBitmapImageRep, against base: NSBitmapImageRep) -> [Int] {
        let row = CGRect(x: sheet.minX + 21, y: gpStakeRowY, width: sheet.width - 42, height: 30)
        let third = row.width / 3
        return (0..<3).map { index in
            gpMaxChannelDifference(bitmap, base, rect: CGRect(x: row.minX + third * CGFloat(index) + 2, y: row.minY,
                                                              width: third - 4, height: row.height))
        }
    }

    let closed = try gpBitmap(gpPanel(lobbyStore(balance: 42)))
    let open = try promptBitmap(selection: nil, balance: 42)
    gpSave(open, name: "lobby-stake-prompt")
    #expect(gpYellowPixels(open) == 0, "판돈 시트에 노란 상자가 있다 — Menu/Picker 가 섞였다")

    // ① 머리는 그대로 · 뒤가 어두워진다 — 시트 밖 왼쪽 칸 아래 구석까지 덮개가 깔린다.
    // 시트 그림자(아래로 12 · 반경 17)가 머리 아래 끝 몇 pt 에 스민다 — 머리의 글 · 단추 자리(위 44pt)만 잰다.
    let header = CGRect(x: 0, y: 0, width: DuelLobbyLayout.contentSize.width, height: DuelLobbyLayout.headerHeight - 8)
    #expect(gpMaxChannelDifference(closed, open, rect: header) <= 6, "판돈 시트가 창 머리를 가렸다")
    let corner = gpPixel(closed, x: 40, y: 560), dimmed = gpPixel(open, x: 40, y: 560)
    #expect(dimmed.0 + dimmed.1 + dimmed.2 < corner.0 + corner.1 + corner.2 - 15,
            "판돈 시트를 열었는데 뒤가 안 어두워졌다 \(corner) → \(dimmed)")
    #expect(gpMaxChannelDifference(closed, open, rect: gpLobbyRightColumn) > 60, "시트 · 덮개가 상대 칸을 안 덮는다")

    // ②③ 판돈 칸 셋이 각자 자리에 있고, 처음 열면 **아무것도 안 골라져 있다** — 하나를 고른 그림은 처음 그림과 **그 칸에서만** 다르다.
    //     지난번 판돈(10)이 가게에 남아 처음부터 10 이 골라져 있으면, 3 · 5 를 고른 그림이 셋째 칸에서도 달라져 빨개진다.
    var chosen: [NSBitmapImageRep] = []
    for (index, stake) in [GomokuStake.three, .five, .ten].enumerated() {
        let bitmap = try promptBitmap(selection: stake, balance: 42)
        chosen.append(bitmap)
        let counts = thirds(bitmap, against: open)
        #expect(counts[index] > 30, "판돈 \(stake.rawValue)을 골랐는데 \(index + 1)번째 칸이 안 찼다 \(counts)")
        for other in 0..<3 where other != index {
            #expect(counts[other] <= 2, "판돈 \(stake.rawValue)을 골랐는데 \(other + 1)번째 칸도 바뀌었다(처음부터 골라져 있었다) \(counts)")
        }
    }
    gpSave(chosen[1], name: "lobby-stake-prompt-chosen")
    #expect(gpYellowPixels(chosen[1]) == 0, "판돈을 고른 시트에 노란 상자가 있다")

    // ④ 확인 단추가 꺼진 [도전] → 채운 [N 걸고 도전하기]로 바뀐다(같은 자리 · 라벤더 채움).
    let buttons = CGRect(x: sheet.minX, y: gpStakeRowY + 30, width: sheet.width, height: 200)
    let cancelInk = gpAccentInk(open, rect: buttons)
    let challengeInk = gpAccentInk(chosen[1], rect: buttons)
    #expect(cancelInk < 2_000, "고르기 전인데 확인 단추가 채워져 있다(라벤더 \(cancelInk)px) — 누를 수 있어 보인다")
    #expect(challengeInk > 20_000, "판돈을 골랐는데 확인 단추가 [도전하기](채운 라벤더)로 안 바뀌었다(\(challengeInk)px)")
    // 판돈을 고르면 도움 줄 '이기면 판돈만큼 더 받아요'가 선다(셋째 판 decl-07 — 요약 줄 '판돈 5 · 이기면 +5' 는 뺐다 · 도움 줄은 흐린 글색).
    #expect(gpMaxChannelDifference(open, chosen[1], rect: CGRect(x: sheet.minX, y: gpStakeRowY + 30, width: sheet.width, height: 24)) > 15,
            "판돈을 골랐는데 도움 줄이 안 섰다")

    // ⑤ 루비가 모자란 판돈은 비활성 — **골라 둔 값이어도** 안 찬다(+ 까닭 한 줄이 뜬다) · 확인 단추도 꺼진다.
    let rich = try promptBitmap(selection: .ten, balance: 42)
    let poor = try promptBitmap(selection: .ten, balance: 4)
    gpSave(poor, name: "lobby-stake-prompt-short")
    #expect(gpYellowPixels(poor) == 0, "모자람 안내가 뜬 판돈 시트에 노란 상자가 있다")
    let poorOpen = try promptBitmap(selection: nil, balance: 4)
    #expect(thirds(rich, against: open)[2] > 30, "루비가 넉넉한데 판돈 10이 안 골라졌다 \(thirds(rich, against: open))")
    #expect(thirds(poor, against: poorOpen)[2] <= 2, "루비 4개로 판돈 10을 고를 수 있게 그려졌다 \(thirds(poor, against: poorOpen))")
    #expect(gpMaxChannelDifference(rich, poor, rect: sheet) > 60, "모자란 까닭 한 줄이 안 뜬다")
    #expect(gpAccentInk(poor, rect: buttons) < 2_000,
            "루비가 모자란데 확인 단추가 또렷하다(\(gpAccentInk(poor, rect: buttons))px) — 누를 수 있어 보인다")
    // 같은 사실은 앱 어디서나 같은 말로 — 상점·신청 거절과 한 출처를 쓴다.
    #expect(GomokuText.stakeShortfall == WorkTimerStore.shortfallNotice(need: nil, have: nil),
            "판돈 시트의 모자람 문구가 앱의 다른 화면과 다른 말을 한다")

    // 소스 계약 — 판돈 칸은 **고르기만** 하고(한 번 더 누르면 해제), 신청은 확인 단추 한 곳에서만 나간다. Esc · ↩ 는 공용 시트
    // 단추(`DuelLobbySheetActions` — 취소 .cancelAction · 확인 .defaultAction)가 쥔다.
    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    let prompt = try #require(gpRegion(panel, from: "private struct GomokuStakeSheet: View {",
                                       to: "private struct GomokuRulesSheet: View {"))
    #expect(prompt.components(separatedBy: "store.challenge(").count - 1 == 1, "신청이 나가는 자리가 하나가 아니다")
    let picking = try #require(gpRegion(prompt, from: "selection: Binding(", to: "help:"))
    #expect(!picking.contains("store.challenge("), "판돈 칸이 아직 누르자마자 신청한다")
    #expect(picking.contains("GomokuStakeSelection.toggled("), "판돈 칸이 고르기 규칙(한 번 더 누르면 해제)을 안 지난다")
    #expect(!prompt.contains("store.selectedStake?") && !prompt.contains("initialValue: store.selectedStake"),
            "판돈 시트가 지난번 판돈으로 강조된 채 열린다")
    #expect(prompt.contains("DuelStakeSheet("), "판돈 시트가 공용 시트(취소 Esc · 확인 ↩)를 안 쓴다")
    let kit = gpStripped(try gpSource("DuelLobbySheets.swift"))
    let actions = try #require(gpRegion(kit, from: "struct DuelLobbySheetActions: View {", to: "struct DuelStakeOption"))
    #expect(actions.contains(".keyboardShortcut(.cancelAction)"), "Esc 로 판돈 시트가 안 닫힌다")
    #expect(actions.contains(".keyboardShortcut(.defaultAction)"), "판돈을 고른 뒤 ↩ 로 신청할 수 없다")
}

/// 판돈 시트의 판돈 칸 줄 윗변(창 y, pt) — 머리 52 + 시트 안쪽 18 + 제목 · 부제 · 본문 위 간격. 칸 높이 44 의 가운데 30pt 를 잰다.
private let gpStakeRowY: CGFloat = 128

/// 받은 신청이 없으면 '받은 신청' 칸은 **통째로 없다**(빈 칸 대신 생략 — 인계 §3). 받은 신청이 늘면 왼쪽 칸(나)에만 줄이 붙고,
/// 보낸 신청은 그 아래 '보낸 신청' 칸 한 줄로 붙는다. 어떤 경우에도 오른쪽 칸(상대)과 창 크기는 한 픽셀도 안 흔들린다.
///
/// 옛 시험(0.4.6)은 오른쪽 열의 두 칸(지금 대결 중 · 받은 신청)이 608pt 를 나눠 쓰는 산식을 쟀다 — 0.4.7 은 칸마다 따로 스크롤하는
/// 두 칸이라 그 산식이 없다. 같은 뜻(받은 신청 칸이 접히고 · 자라고 · 옆 칸을 침범하지 않는다)을 새 꼴에서 잰다.
@MainActor
@Test
func lobbyInvitesBoxCollapsesAndTheLiveBoxTakesTheRest() throws {
    func store(incoming: Int, outgoing: Bool) -> GomokuStore {
        let store = gpLobbyStore(outgoing: false)
        store.notice = nil                    // 알림 알약은 이 시험이 재는 칸 밖이다
        store.liveMatches = gpLiveMatches(3)
        let frozen = Date(timeIntervalSince1970: 2_000_000_000)
        store.incoming = (0..<incoming).map {
            GomokuInvite(id: "in-\($0)", peer: gpUser("신청자\($0)", 70 + $0), stake: 5, expiresAt: frozen)
        }
        store.outgoing = outgoing ? GomokuInvite(id: "out-1", peer: gpJunho, stake: 10, expiresAt: frozen) : nil
        return store
    }
    var bitmaps: [NSBitmapImageRep] = []
    for (name, incoming, outgoing) in [("0건", 0, false), ("1건", 1, false), ("2건", 2, false), ("2건+보낸신청", 2, true)] {
        let bitmap = try gpBitmap(gpPanel(store(incoming: incoming, outgoing: outgoing)))
        gpSave(bitmap, name: "lobby-invites-\(incoming)\(outgoing ? "-out" : "")")
        #expect(gpYellowPixels(bitmap) == 0, "\(name) 에 노란 상자가 있다")
        #expect(bitmap.pixelsWide == bitmaps.first?.pixelsWide ?? bitmap.pixelsWide
                && bitmap.pixelsHigh == bitmaps.first?.pixelsHigh ?? bitmap.pixelsHigh, "\(name): 받은 신청이 창 크기를 바꿨다")
        if let first = bitmaps.first {
            if outgoing {
                // 보낸 신청이 떠 있으면 [도전]이 모두 꺼진다(`GomokuChallengeGate` — 0.4.6 그대로) — 오른쪽 칸이 달라지는 유일한 까닭이다.
                #expect(gpMaxChannelDifference(first, bitmap, rect: gpLobbyRightColumn) > 20, "\(name): 보낸 신청이 있는데 [도전]이 켜져 있다")
            } else {
                #expect(gpMaxChannelDifference(first, bitmap, rect: gpLobbyRightColumn) <= 2, "\(name): 받은 신청이 오른쪽 칸을 흔들었다")
            }
        }
        bitmaps.append(bitmap)
    }
    // 그림 띠(132) 아래부터가 받은 · 보낸 신청 칸이다 — 0건이면 그 자리에 곧장 '연습' 칸이 선다.
    let belowBand = CGRect(x: gpLobbyLeftColumn.minX, y: gpLobbyLeftColumn.minY + 150,
                           width: gpLobbyLeftColumn.width, height: gpLobbyLeftColumn.height - 150)
    #expect(gpMaxChannelDifference(bitmaps[0], bitmaps[1], rect: belowBand) > 60, "받은 신청 한 건이 왼쪽 칸에 안 섰다")
    #expect(gpMaxChannelDifference(bitmaps[1], bitmaps[2], rect: belowBand) > 60, "받은 신청이 늘어도 칸이 그대로다")
    #expect(gpMaxChannelDifference(bitmaps[2], bitmaps[3], rect: belowBand) > 60, "보낸 신청 한 줄이 안 붙었다")
    // 그림 띠는 받은 신청 수와 무관하게 그대로다(칸이 위로 밀어 올리지 않는다).
    let band = CGRect(x: gpLobbyLeftColumn.minX, y: gpLobbyLeftColumn.minY, width: gpLobbyLeftColumn.width, height: 140)
    #expect(gpMaxChannelDifference(bitmaps[0], bitmaps[3], rect: band) <= 2, "받은 신청이 그림 띠를 흔들었다")
    // 소스 계약 — 빈 칸을 그리지 않는다(받은 · 보낸 신청 칸은 있을 때만).
    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    let lobby = try #require(gpRegion(panel, from: "private struct GomokuLobby: View {", to: "enum GomokuLobbyNotice {"))
    #expect(lobby.contains("if !incoming.isEmpty {") && lobby.contains("if let outgoing = store.outgoing {"),
            "받은 · 보낸 신청 칸이 비어 있어도 선다")
}

// MARK: - 소속 센터 배지 (v0.3.29)

/// 대기창 왼쪽 칸(나 — 그림 띠 · 받은/보낸 신청 · 연습). 0.4.7 공용 틀 `DuelLobbyLayout` 에서만 나온다.
@MainActor
private var gpLobbyLeftColumn: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding, y: DuelLobbyLayout.headerHeight,
           width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}

/// 대기창 오른쪽 칸(상대 — 방 · 상대 고르기 · 지금 대결 중 · 순위). [도전] 같은 상대 줄의 픽셀은 여기서만 잰다.
@MainActor
private var gpLobbyRightColumn: CGRect {
    CGRect(x: DuelLobbyLayout.sidePadding + DuelLobbyLayout.columnWidth + DuelLobbyLayout.columnSpacing,
           y: DuelLobbyLayout.headerHeight, width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight)
}

/// 센터를 아는 나(대국 화면 내 카드 — 앱은 `WorkTimerStore.myCenter` 에서 읽어 넘긴다).
private let gpMeCentered = GomokuPlayerFace(name: "영식", avatarURL: nil, characterID: "shiba", center: "서울")

/// 센터(서울·부산)가 오목 **사람 자리마다** 실제 픽셀을 만든다.
///
/// 0.4.7 — 대기창 줄은 얼굴 가운데 배지 대신 이름 옆 **지역 꼬리표**다(인계 §4 ⑥ '이름 + 지역 꼬리표'). 상대 줄 · 받은 신청 줄에
/// 꼬리표가 서고, '지금 대결 중' 줄(공용 관전 줄 — 꼬리표 자리가 없다)은 센터를 안 그린다. 판 화면(대국 · 결과)은 그대로 배지다.
///
/// ★ 자리마다 **따로** 잰다. 한 장에서 한 번만 재면 하나만 배선돼도 초록이다 —
///   그러면 `center:` 를 넘기는 걸 잊어도 통과하는, 이 변경이 답하려는 질문을 못 답하는 시험이 된다.
/// ★ 시각이 흐르는 글자(신청 카운트다운 · 대결 경과 · 차례 시계)는 재는 자리에서 **뺀다**(두 그림의 만료 시각은 같은 값이다).
/// ★ 두 그림의 입력은 **센터 말고 전부 같다** — 기준선이 다르면 그 시험은 꼬리표가 아니라 다른 것을 잰다.
@MainActor
@Test
func centerBadgesDrawPixelsOnEveryGomokuFace() throws {
    // ── 로비: 상대 줄 · 받은 신청 줄 ──────────────────────────────
    let frozen = Date(timeIntervalSince1970: 2_000_000_000)
    let bare = gpLobbyStore(outgoing: false)
    bare.notice = nil
    bare.incoming = bare.incoming.map { GomokuInvite(id: $0.id, peer: $0.peer, stake: $0.stake, expiresAt: frozen) }
    let badged = gpLobbyStore(outgoing: false)
    badged.notice = nil
    badged.users = bare.users.enumerated().map { gpWithCenter($1, $0.isMultiple(of: 2) ? "서울" : "부산") }
    badged.incoming = bare.incoming.map {
        GomokuInvite(id: $0.id, peer: gpWithCenter($0.peer, "부산"), stake: $0.stake, expiresAt: $0.expiresAt)
    }
    let bareLobby = try gpBitmap(gpPanel(bare))
    let badgedLobby = try gpBitmap(gpPanel(badged))
    gpSave(badgedLobby, name: "lobby-center-badges")
    #expect(gpYellowPixels(badgedLobby) == 0, "꼬리표를 단 로비에 노란 상자가 있다")
    #expect(gpMaxChannelDifference(bareLobby, badgedLobby, rect: gpLobbyRightColumn) > 60,
            "상대 줄에 지역 꼬리표가 없다")
    // 받은 신청 줄은 왼쪽 칸(그림 띠 아래)만 잰다 — 오른쪽 칸 꼬리표가 섞이면 받은 신청 배선이 끊겨도 초록이 된다.
    let inviteRows = CGRect(x: gpLobbyLeftColumn.minX, y: gpLobbyLeftColumn.minY + 150,
                            width: gpLobbyLeftColumn.width, height: 150)
    #expect(gpMaxChannelDifference(bareLobby, badgedLobby, rect: inviteRows) > 60,
            "받은 신청 줄에 지역 꼬리표가 없다")

    // ── 대국: 상대 카드 · 내 카드 ───────────────────────────────────────────────────────
    let barePlaying = gpPlayingStore(turn: .black)
    let badgedPlaying = gpPlayingStore(turn: .black)
    badgedPlaying.match?.opponent = gpWithCenter(gpMinsu, "부산")
    let barePlayingBitmap = try gpBitmap(gpPanel(barePlaying))
    let badgedPlayingBitmap = try gpBitmap(gpPanel(badgedPlaying, me: gpMeCentered))
    gpSave(badgedPlayingBitmap, name: "playing-center-badges")
    #expect(gpYellowPixels(badgedPlayingBitmap) == 0, "배지를 단 대국 화면에 노란 상자가 있다")
    // 두 카드의 얼굴(캐릭터 초상)은 오른쪽 열 **왼쪽 90pt** 에 선다(오른쪽 끝의 차례 시계는 매초 바뀐다).
    // v0.3.30: 카드 한 장 = 고정 높이 84pt(초상 60 + 안쪽 여백 4×2 + 카드 위아래 여백 8×2), 두 장 사이 간격 10pt.
    let card = GomokuWindowLayout.playerCardHeight, gap = GomokuWindowLayout.matchSideSpacing
    let opponentFace = CGRect(x: gpMatchSideColumn.minX, y: gpMatchSideColumn.minY, width: 90, height: card)
    let myFace = CGRect(x: gpMatchSideColumn.minX, y: gpMatchSideColumn.minY + card + gap, width: 90, height: card)
    #expect(gpMaxChannelDifference(barePlayingBitmap, badgedPlayingBitmap, rect: opponentFace) > 60,
            "대국 화면 상대 카드에 센터 배지가 없다")
    #expect(gpMaxChannelDifference(barePlayingBitmap, badgedPlayingBitmap, rect: myFace) > 60,
            "대국 화면 내 카드에 센터 배지가 없다 — 내 센터는 앱이 아는 값(myCenter)에서 온다")

    // ── 결과 카드 ──────────────────────────────────────────────────────────────────────
    let bareResult = gpResultStore(outcome: .won, reason: .five)
    let badgedResult = gpResultStore(outcome: .won, reason: .five)
    badgedResult.match?.opponent = gpWithCenter(gpMinsu, "부산")
    let bareResultBitmap = try gpBitmap(gpPanel(bareResult))
    let badgedResultBitmap = try gpBitmap(gpPanel(badgedResult))
    gpSave(badgedResultBitmap, name: "result-center-badge")
    #expect(gpYellowPixels(badgedResultBitmap) == 0, "배지를 단 결과 화면에 노란 상자가 있다")
    #expect(gpMaxChannelDifference(bareResultBitmap, badgedResultBitmap, rect: gpMatchSideColumn) > 60,
            "결과 카드의 상대 아바타에 센터 배지가 없다")
}

/// 서버 어휘('seoul'/'busan') → 화면 글자("서울"/"부산") 변환은 **스토어 경계 한 번**이다(CenterLabel 규약).
/// 여기서 지키는 것 셋: ① 두 값이 옳게 바뀐다 ② 키가 없는 **옛 서버**에서도 디코드가 통째로 실패하지 않는다
/// ③ 서버가 셋째 센터를 여는 날 옛 앱이 그 사람을 조용히 '서울'로 **단정하지 않는다**(모르면 배지 없음).
@Test
func gomokuRowsTranslateCenterThroughCenterLabel() throws {
    func center(_ json: String) throws -> String?? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let row = try decoder.decode(GomokuUserRow.self, from: Data(json.utf8))
        return GomokuStore.user(from: row)?.center
    }
    #expect(try center(#"{"user_id":"U","display_name":"민수","center":"busan"}"#) == "부산")
    #expect(try center(#"{"user_id":"U","display_name":"민수","center":"seoul"}"#) == "서울")
    #expect(try center(#"{"user_id":"U","display_name":"민수","center":null}"#) == .some(nil))
    #expect(try center(#"{"user_id":"U","display_name":"민수"}"#) == .some(nil),
            "center 를 안 싣는 옛 서버의 응답이 통째로 버려졌다")
    #expect(try center(#"{"user_id":"U","display_name":"민수","center":"daejeon"}"#) == .some(nil),
            "모르는 센터를 접어서 그리고 있다 — 모르면 배지가 없어야 한다")
}

/// 자동으로 놓인 돌은 **작은 회색 점**으로 구분되고, 같은 사실이 상태줄에 글자로도 뜬다(툴팁은 픽셀을 안 만든다).
@MainActor
@Test
func autoPlacedStonesGetAGreyDotAndASpokenStatusLine() throws {
    let plain = gpPlayingStore(turn: .black)
    let auto = gpPlayingStore(turn: .black)
    var match = try #require(auto.match)
    let l4 = try #require(GomokuPoint(notation: "L4"))     // 흑돌이 있고 **마지막 수가 아닌** 자리(D12 가 마지막 수)
    match.autoPoints = [l4]
    auto.match = match
    auto.myAutoStreak = GomokuStore.autoPlaceLossStreak - 1

    let plainBitmap = try gpBitmap(gpPanel(plain))
    let autoBitmap = try gpBitmap(gpPanel(auto))
    gpSave(autoBitmap, name: "playing-auto-placed")
    #expect(gpYellowPixels(autoBitmap) == 0)

    let geometry = GomokuBoardGeometry(side: GomokuWindowLayout.boardSide)
    let spot = geometry.location(of: l4)
    let dot = gpPixel(autoBitmap, x: gpBoardOrigin.x + spot.x, y: gpBoardOrigin.y + spot.y)
    let bare = gpPixel(plainBitmap, x: gpBoardOrigin.x + spot.x, y: gpBoardOrigin.y + spot.y)
    #expect(gpIsAutoGrey(dot), "자동으로 놓인 흑돌에 회색 점이 없다 \(dot)")
    #expect(!gpIsAutoGrey(bare), "사람이 둔 돌에 회색 점이 그려졌다 \(bare)")

    // 툴팁에만 두지 않는다 — 상태줄에 "자동으로 놓인 수 N개"와 연속 경고가 글자로 선다.
    #expect(gpMaxChannelDifference(plainBitmap, autoBitmap, rect: gpMatchSideColumn) > 60,
            "상태줄에 자동 착수 안내·경고가 안 뜬다 — 호버하지 않으면 아무도 모른다")
}

/// 자동 착수 표시색(회색 0.62)인가 — 흑돌 가운데(어둡다)·백돌(밝다) 어느 쪽과도 갈린다.
private func gpIsAutoGrey(_ pixel: (Int, Int, Int)) -> Bool {
    let channels = [pixel.0, pixel.1, pixel.2]
    guard let low = channels.min(), let high = channels.max() else { return false }
    return low >= 130 && high <= 190 && high - low <= 25
}

/// 사각형(pt) 안에서 라벤더(CheckTheme.accent — 0.4.7 (201,184,255))가 확실한 픽셀 수(내 말풍선 배경·강조 글자·채운 단추).
private func gpAccentInk(_ bitmap: NSBitmapImageRep, rect: CGRect) -> Int {
    gpAccentBounds(bitmap, rect: rect).count
}

/// 같은 accent 잉크를 **어디에** 칠했는지까지 — 픽셀 수와 그 잉크를 감싸는 상자(pt).
/// 잉크가 없으면 `.null` 상자를 돌려준다. 나란히 선 버튼 중 **어느 것이 골라졌는지**를 자리로 재는 자다.
private func gpAccentBounds(_ bitmap: NSBitmapImageRep, rect: CGRect) -> (count: Int, box: CGRect) {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return (0, .null) }
    let bpr = bitmap.bytesPerRow, spp = bitmap.samplesPerPixel
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2))
    guard x0 <= x1, y0 <= y1 else { return (0, .null) }
    var count = 0
    var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
    for y in y0...y1 {
        for x in x0...x1 {
            let o = y * bpr + x * spp
            let r = Int(data[o]), g = Int(data[o + 1]), b = Int(data[o + 2])
            // 강조색 잣대 — 맥 파랑(84,171,255)도 라벤더(201,184,255)도 잡는다(결재 #d_JTV8OcqTqBOn 뒤로 맥은 파랑).
            if b >= 190 && b >= r + 30 && b >= g + 45 {
                count += 1
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
    }
    guard count > 0 else { return (0, .null) }
    return (count, CGRect(x: CGFloat(minX) / 2, y: CGFloat(minY) / 2,
                          width: CGFloat(maxX - minX) / 2, height: CGFloat(maxY - minY) / 2))
}

// MARK: - v0.3.30: 빈 대결 칸 폭 · 카드 말풍선 · 오른쪽 열 세로 예산 · 기권 방어

/// 로비 "지금 대결 중" 칸은 칸 폭(383pt)을 다 채운다 — 그리고 대결이 하나도 없으면 칸이 **통째로 없다**(0.4.7 · 인계 §3).
///
/// 2026-09-17 사용자 스크린샷: 빈 목록일 때 카드가 글자 폭(약 140pt)만 감싸 열 가운데에 세로 막대로 섰다. 0.4.7 은 빈 카드를
/// 아예 안 그리므로(빈 칸 생략) 그 막대가 설 자리가 없다. 남은 뜻 둘을 잰다: ① 한 판짜리 칸의 카드 윗변 · 아랫변 획이 칸 폭
/// 거의 전부(둥근 모서리 둘을 뺀 340pt = 680px 이상)에 깔린다 ② 대결이 없으면 로비가 그 칸을 세우지 않는다(소스).
@MainActor
@Test
func lobbyLiveMatchesCardFillsTheColumnWhenEmpty() throws {
    let store = gpLobbyStore(outgoing: false)
    store.liveMatches = gpLiveMatches(1)
    let bitmap = try gpBitmap(GomokuLiveSection(store: store)
        .frame(width: DuelLobbyLayout.columnWidth)
        .background(DuelLobbyTheme.background)
        .foregroundStyle(DuelLobbyTheme.label)
        .environment(\.colorScheme, .dark))
    gpSave(bitmap, name: "lobby-live-one")
    #expect(gpYellowPixels(bitmap) == 0)
    // 카드 면(DuelLobbyTheme.surface)이 카드 윗변 바로 아래 줄(머리 46 + 4pt)과 아랫변 바로 위 줄에 칸 폭 거의 전부 깔린다.
    let cardTop = 46, cardBottom = bitmap.pixelsHigh / 2
    for y in [cardTop + 4, cardBottom - 5] {
        let run = gpSurfaceRun(bitmap, y: CGFloat(y))
        #expect(run >= 680, "한 판짜리 '지금 대결 중' 카드가 칸 폭을 못 채운다 — y \(y)pt 의 카드 면 \(run)px(기대 680 이상)")
    }

    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    let lobby = try #require(gpRegion(panel, from: "private struct GomokuLobby: View {", to: "enum GomokuLobbyNotice {"))
    #expect(lobby.contains("if !store.liveMatches.isEmpty { GomokuLiveSection(store: store) }"),
            "대결이 없어도 '지금 대결 중' 칸이 선다 — 빈 칸은 생략한다")
}

/// 한 pt 행에서 대기창 카드 면으로 칠해진 픽셀 수. 면 색은 박지 않고 그 행 가운데(카드 안 · 글 없는 자리)에서 읽는다 —
/// 대기창 면은 맥 `CheckTheme.panel`(결재 #d_JTV8OcqTqBOn 뒤, 폰 토큰 #282A33 에서 바뀜)이고 바탕 위에 겹쳐 그려진다.
private func gpSurfaceRun(_ bitmap: NSBitmapImageRep, y: CGFloat) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return 0 }
    let py = min(max(Int(y * 2), 0), bitmap.pixelsHigh - 1)
    let mid = py * bitmap.bytesPerRow + (bitmap.pixelsWide / 2) * bitmap.samplesPerPixel
    let face = (Int(data[mid]), Int(data[mid + 1]), Int(data[mid + 2]))
    // 기준선: 면이 바탕과 갈려야 이 자가 '카드 면'을 잰다(바탕과 같으면 칸 전체가 면으로 세어진다).
    let bg = (Int(data[py * bitmap.bytesPerRow]), Int(data[py * bitmap.bytesPerRow + 1]), Int(data[py * bitmap.bytesPerRow + 2]))
    guard abs(face.0 - bg.0) + abs(face.1 - bg.1) + abs(face.2 - bg.2) > 6 else { return 0 }
    var hits = 0
    for x in 0..<bitmap.pixelsWide {
        let o = py * bitmap.bytesPerRow + x * bitmap.samplesPerPixel
        if abs(Int(data[o]) - face.0) <= 3 && abs(Int(data[o + 1]) - face.1) <= 3 && abs(Int(data[o + 2]) - face.2) <= 3 { hits += 1 }
    }
    return hits
}

/// 카드 말풍선 판정 시각. 말은 T0(상대)·T0+2(나)에 왔다.
private let gpBubbleT0 = Date(timeIntervalSince1970: 1_790_000_000)

@MainActor
private func gpBubbleStore(muted: Bool = false, withChat: Bool = true) -> GomokuStore {
    let store = gpPlayingStore(turn: .black)
    store.isMuted = muted
    if withChat {
        store.chat = [
            GomokuChatMessage(seq: 1, isMine: false, sentAt: gpBubbleT0, quick: nil, body: "잘 부탁해요! 살살 둬 주세요"),
            GomokuChatMessage(seq: 2, isMine: true, sentAt: gpBubbleT0.addingTimeInterval(2),
                              quick: .think, body: GomokuQuickPhrase.think.text)
        ]
        store.chatSeq = 2
    }
    return store
}

@MainActor
private func gpBubblePanel(_ store: GomokuStore, now: Date?) -> some View {
    GomokuPanel(store: store, me: { gpMe }, clipsOverflowInsteadOfScroll: true, previewBubbleNow: now)
}

/// 카드 한 장의 **말풍선 자리**(pt). 초상·이름 칸 오른쪽부터, 차례 링 자리 왼쪽까지 — 링(초 단위로 바뀐다)은 뺀다.
private func gpBubbleSlot(card index: Int) -> CGRect {
    let x = gpMatchSideColumn.minX + 12 + 68 + 12 + 132 + 12
    let right = gpMatchSideColumn.maxX - 12 - 54 - 12
    let y = gpMatchSideColumn.minY + CGFloat(index) * (GomokuWindowLayout.playerCardHeight + GomokuWindowLayout.matchSideSpacing)
    return CGRect(x: x, y: y + 4, width: right - x, height: GomokuWindowLayout.playerCardHeight - 8)
}

/// 채팅을 보내면 **그 사람 카드 옆 말풍선**으로도 5초 뜬다(v0.3.30 사용자 요구).
///
/// 재는 것: ① 보낸 직후 두 카드 모두 말풍선 자리에 픽셀이 선다(내 것은 accent) ② 5초가 지난 말은 사라진다(각자 시각대로)
/// ③ 내가 채팅을 껐으면 상대 말풍선은 안 뜨고 내 것은 뜬다 ④ 말풍선이 떠도 **열의 나머지는 한 픽셀도 안 움직인다**
/// (카드 높이 고정 — 같은 대화에서 시각만 다른 두 장을 비교한다).
@MainActor
@Test
func playerCardsShowTheLatestLineAsASpeechBubble() throws {
    let noChat = try gpBitmap(gpBubblePanel(gpBubbleStore(withChat: false), now: gpBubbleT0.addingTimeInterval(3)))
    let both = try gpBitmap(gpBubblePanel(gpBubbleStore(), now: gpBubbleT0.addingTimeInterval(3)))
    let mineOnly = try gpBitmap(gpBubblePanel(gpBubbleStore(), now: gpBubbleT0.addingTimeInterval(6)))
    let none = try gpBitmap(gpBubblePanel(gpBubbleStore(), now: gpBubbleT0.addingTimeInterval(8)))
    let muted = try gpBitmap(gpBubblePanel(gpBubbleStore(muted: true), now: gpBubbleT0.addingTimeInterval(3)))
    gpSave(both, name: "playing-speech-bubbles")
    gpSave(muted, name: "playing-speech-bubbles-muted")
    for (name, bitmap) in [("both", both), ("mineOnly", mineOnly), ("none", none), ("muted", muted)] {
        #expect(gpYellowPixels(bitmap) == 0, "\(name) 에 노란 상자가 있다")
    }
    let opponentSlot = gpBubbleSlot(card: 0), mySlot = gpBubbleSlot(card: 1)

    // ① 보낸 직후: 두 카드 모두 말풍선 — 내 것은 accent 배경.
    #expect(gpMaxChannelDifference(noChat, both, rect: opponentSlot) > 60, "상대가 보낸 말이 상대 카드 옆에 안 뜬다")
    #expect(gpMaxChannelDifference(noChat, both, rect: mySlot) > 60, "내가 보낸 말이 내 카드 옆에 안 뜬다")
    #expect(gpAccentInk(both, rect: mySlot) > gpAccentInk(noChat, rect: mySlot) + 1_000,
            "내 말풍선이 내 말 색(accent)이 아니다")
    #expect(gpAccentInk(both, rect: opponentSlot) <= gpAccentInk(noChat, rect: opponentSlot) + 50,
            "상대 말풍선이 내 말 색(accent)으로 칠해졌다")

    // ② 5초: 상대 말(T0)은 T0+6 에 사라지고 내 말(T0+2)은 남는다 · T0+8 에는 둘 다 없다.
    #expect(gpMaxChannelDifference(noChat, mineOnly, rect: opponentSlot) <= 2, "5초가 지난 상대 말풍선이 남아 있다")
    #expect(gpMaxChannelDifference(noChat, mineOnly, rect: mySlot) > 60, "아직 5초가 안 된 내 말풍선이 사라졌다")
    #expect(gpMaxChannelDifference(noChat, none, rect: opponentSlot) <= 2, "옛 말이 상대 카드에 남아 있다")
    #expect(gpMaxChannelDifference(noChat, none, rect: mySlot) <= 2, "옛 말이 내 카드에 남아 있다")

    // ③ 내가 채팅을 껐다: 상대 말풍선 없음, 내 말풍선 있음.
    #expect(gpMaxChannelDifference(noChat, muted, rect: opponentSlot) <= 2, "채팅을 껐는데 상대 말이 카드로 샌다")
    #expect(gpMaxChannelDifference(noChat, muted, rect: mySlot) > 60, "채팅을 껐다고 내 말풍선까지 사라졌다")

    // ④ 카드 높이 고정 — 같은 대화에서 말풍선만 켜고 끈 두 장은 두 카드 **아래** 전부가 같다.
    let below = CGRect(x: gpMatchSideColumn.minX,
                       y: gpMatchSideColumn.minY + GomokuWindowLayout.playerCardHeight * 2 + GomokuWindowLayout.matchSideSpacing * 2,
                       width: gpMatchSideColumn.width, height: gpMatchSideColumn.height - GomokuWindowLayout.playerCardHeight * 2 - 20)
    #expect(gpMaxChannelDifference(both, none, rect: below) <= 2, "말풍선이 뜨자 판돈 줄·채팅·기권이 밀렸다")
    // 판도 그대로다.
    let board = CGRect(x: gpBoardOrigin.x, y: gpBoardOrigin.y, width: GomokuWindowLayout.boardSide, height: GomokuWindowLayout.boardSide)
    #expect(gpMaxChannelDifference(both, none, rect: board) <= 2, "말풍선이 판 그림을 흔들었다")
}

/// 오른쪽 열 **가장 꽉 찬 경우**에도 채팅 로그가 두 줄 이상 보이고, [기권] 확인이 잘리지 않는다.
///
/// 가장 꽉 찬 경우 = 상태 상자 네 줄(내 차례 · 흑 패스 · 자동 착수 개수 · 연속 경고) + 상대가 채팅을 껐다는 줄 +
/// 글자 수(상한 근처) + [기권] 확인 상태(문구 + 두 버튼). 로그 높이는 **대화가 가득한 장과 빈 장의 차이가 서는
/// 세로 범위**로 잰다 — 말풍선은 로그 틀에 잘려 위아래를 꽉 채우고, 머리글·격자·입력 줄은 두 장이 같다.
@MainActor
@Test
func fullestMatchColumnKeepsTheChatLogReadable() throws {
    func fullest(messages: Bool) throws -> GomokuStore {
        let store = gpPlayingStore(turn: .black)
        var match = try #require(store.match)
        match.blackPassed = true
        match.autoPoints = [try #require(GomokuPoint(notation: "L4"))]
        store.match = match
        store.myAutoStreak = GomokuStore.autoPlaceLossStreak - 1
        store.isOpponentMuted = true
        store.chatDraft = String(repeating: "가", count: 90)
        if messages {
            let t0 = Date(timeIntervalSince1970: 1_784_000_000)
            store.chat = (1...14).map {
                GomokuChatMessage(seq: $0, isMine: $0.isMultiple(of: 2), sentAt: t0.addingTimeInterval(Double($0)),
                                  quick: nil, body: "\($0)번째 말이에요")
            }
            store.chatSeq = 14
        }
        return store
    }
    func render(_ store: GomokuStore) throws -> NSBitmapImageRep {
        try gpBitmap(GomokuPanel(store: store, me: { gpMe }, clipsOverflowInsteadOfScroll: true, previewConfirmResign: true))
    }
    let full = try render(try fullest(messages: true))
    let empty = try render(try fullest(messages: false))
    gpSave(full, name: "playing-fullest-confirm")
    #expect(gpYellowPixels(full) == 0)

    let extent = try #require(gpDiffRowExtent(full, empty, rect: gpMatchSideColumn),
                              "대화가 가득한 장과 빈 장이 오른쪽 열에서 같다 — 로그가 한 줄도 안 보인다")
    let logHeight = extent.maxY - extent.minY
    #expect(logHeight >= GomokuWindowLayout.chatLogMinHeight,
            "가장 꽉 찬 경우 채팅 로그가 \(logHeight)pt 로 최소 \(Int(GomokuWindowLayout.chatLogMinHeight))pt 보다 얇다")

    // [기권] 확인(채운 빨강 [기권하기])이 열 **안**에 온전히 선다 — 열 아래 40pt 에 빨강 면이 있다.
    let bottom = CGRect(x: gpMatchSideColumn.minX, y: gpMatchSideColumn.maxY - 40, width: gpMatchSideColumn.width, height: 40)
    #expect(gpRedFill(full, rect: bottom) > 10_000, "가장 꽉 찬 경우 [기권하기]가 열 아래로 잘렸다(\(gpRedFill(full, rect: bottom))px)")
    // 창 아래 여백 띠는 평범한 대국 화면과 한 픽셀도 다르지 않다(열이 창 밖으로 안 자란다).
    let plain = try gpBitmap(gpPanel(gpPlayingStore(turn: .black)))
    let size = GomokuWindowLayout.contentSize
    let band = CGRect(x: 0, y: size.height - GomokuWindowLayout.contentPadding + 2,
                      width: size.width, height: GomokuWindowLayout.contentPadding - 4)
    #expect(gpMaxChannelDifference(plain, full, rect: band) <= 2, "가장 꽉 찬 오른쪽 열이 창 아래 여백까지 자란다")
}

/// 두 장이 채널 차 30 을 넘게 다른 행들의 세로 범위(pt). 다른 행이 없으면 nil.
private func gpDiffRowExtent(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep, rect: CGRect) -> (minY: CGFloat, maxY: CGFloat)? {
    guard let a = lhs.bitmapData, let b = rhs.bitmapData,
          lhs.pixelsWide == rhs.pixelsWide, lhs.pixelsHigh == rhs.pixelsHigh else { return nil }
    let spp = lhs.samplesPerPixel, bpr = lhs.bytesPerRow
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(lhs.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(lhs.pixelsHigh - 1, Int(rect.maxY * 2))
    var first: Int?, last: Int?
    for y in y0...y1 {
        var differs = false
        for x in x0...x1 where !differs {
            let o = y * bpr + x * spp
            for c in 0..<min(3, spp) where abs(Int(a[o + c]) - Int(b[o + c])) > 30 { differs = true; break }
        }
        if differs {
            if first == nil { first = y }
            last = y
        }
    }
    guard let first, let last else { return nil }
    return (CGFloat(first) / 2, CGFloat(last) / 2)
}

/// 채운 빨강(CheckTheme.danger 면) 픽셀 수.
private func gpRedFill(_ bitmap: NSBitmapImageRep, rect: CGRect) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return 0 }
    let bpr = bitmap.bytesPerRow, spp = bitmap.samplesPerPixel
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2))
    var count = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let o = y * bpr + x * spp
            let r = Int(data[o]), g = Int(data[o + 1]), b = Int(data[o + 2])
            if r > 170 && r > g + 60 && r > b + 60 { count += 1 }
        }
    }
    return count
}

/// 기권 방어의 소스 계약(v0.3.30). 누름 판정·키보드 차단·확인 접기·화면 전환 리셋이 **제자리에** 서 있는가.
/// 행동 자체는 실제 창 하네스(`V0330GomokuMatchLayoutTests` — 수락 자리 두 번 누름 재현)가 잰다.
@Test
func resignButtonIsGuardedAgainstStrayTapsAndKeys() throws {
    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    let side = try #require(gpRegion(panel, from: "private struct GomokuMatchSide: View {", to: "private struct GomokuPlayerCard: View {"))
    #expect(side.contains("guard GomokuResignGuard.acceptsTap(shownAt: shownAt, now: GomokuResignGuard.clock()) else { return }"),
            "[기권]이 화면이 막 나타난 직후의 누름을 거르지 않는다 — 로비 [수락] 더블클릭이 기권 확인을 연다")
    #expect(side.components(separatedBy: ".focusable(false)").count - 1 >= 2,
            "[기권]·[기권하기]가 키보드(스페이스·↩)로 눌린다")
    #expect(side.contains(".task(id: confirmResign)"), "기권 확인이 스스로 접히지 않는다")
    #expect(side.contains(".onChange(of: match.id)"), "판이 바뀌어도 누름 기준 시각을 새로 안 적는다")
    let root = try #require(gpRegion(panel, from: "struct GomokuPanel: View {", to: "private struct GomokuHeader: View {"))
    #expect(root.contains(".onChange(of: store.phase)"), "화면이 바뀌어도 기권 확인이 남는다")
    #expect(root.contains(".onChange(of: store.isWindowVisible)"), "창이 다시 떠도 기권 확인이 남는다")
    // 대국·결과는 두 열이다 — 세 번째 채팅 열이 없다.
    #expect(!root.contains("chatWidth"), "대국·결과 화면이 아직 세 번째 채팅 열을 그린다")
    #expect(root.components(separatedBy: "GomokuChatCard(").count - 1 == 1, "결과 화면에 채팅 카드가 없다")
    #expect(side.contains("GomokuChatCard("), "대국 오른쪽 열 안에 채팅 카드가 없다")
}

// MARK: - 팝오버 배너

@MainActor
@Test
func popoverInviteBannerFitsItsHeightBudget() throws {
    let invite = GomokuInvite(id: "in-1", peer: gpMinsu, stake: 5, expiresAt: Date().addingTimeInterval(48))
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let plain = try gpBitmap(CheckMenuView(store: gpTeamStore(now: now)))
    let banner = try gpBitmap(CheckMenuView(store: gpTeamStore(now: now), previewGomokuInvite: invite))
    gpSave(banner, name: "popover-banner")
    #expect(gpYellowPixels(banner) == 0)
    let grown = Double(banner.pixelsHigh - plain.pixelsHigh) / 2
    #expect(abs(grown - Double(CheckMenuView.gomokuInviteBannerHeight)) <= 1,
            "배너가 팝오버를 \(grown)pt 늘렸는데 예산은 \(CheckMenuView.gomokuInviteBannerHeight)pt 로 센다")
    #expect(Double(banner.pixelsHigh) / 2 <= 700, "배너를 얹은 팝오버가 700pt 상한을 넘는다")
    #expect(banner.pixelsWide == plain.pixelsWide, "배너가 팝오버 폭을 바꿨다")

    let alone = try gpBitmap(
        GomokuInviteBanner(invite: invite, onAccept: {}, onDecline: {})
            .frame(width: CheckMenuView.contentColumnWidth)
            .padding(8)
            .background(CheckTheme.background)
    )
    gpSave(alone, name: "banner")
    #expect(gpYellowPixels(alone) == 0)
}

// MARK: - 미니게임 헤더 입구

@MainActor
@Test
func miniGameHeaderShowsTheGomokuEntry() throws {
    defer { MiniGameSpaceKey.remove() }
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let store = gpTeamStore(now: now)
    store.isMiniGamePanelVisible = true
    store.miniGameBoardLoaded = true
    let bitmap = try gpBitmap(
        CheckMiniGameWindowView(store: store, clipsOverflowInsteadOfScroll: true)
            .background(CheckTheme.background)
    )
    gpSave(bitmap, name: "minigame-header-entry")
    #expect(gpYellowPixels(bitmap) == 0)

    // v0.3.69 — 입구는 왼쪽 사이드바의 '같이 하기' 묶음에 선다. 그 띠 안에 초록 아이콘이 있고, 사이드바 밖(게임 열)으로 안 넘친다.
    let band = MiniGameWindowLayout.sidebarDuelGroupRect
    let greens = gpGreenInk(bitmap, rect: band.insetBy(dx: 0, dy: -10))
    #expect(greens.count > 40, "미니게임 사이드바에 [1:1 오목] 입구가 안 보인다(초록 픽셀 \(greens.count))")
    #expect(Double(greens.maxX) / 2 <= Double(band.maxX), "입구가 사이드바(\(band.maxX)pt) 밖으로 넘친다(maxX \(Double(greens.maxX) / 2)pt)")

    let entry = try gpBitmap(MiniGameGomokuEntryButton(action: {}).fixedSize())
    #expect(Double(entry.pixelsWide) / 2 <= MiniGameWindowLayout.sidebarRowWidth,
            "입구 줄이 \(Double(entry.pixelsWide) / 2)pt 다 — 사이드바 줄(\(MiniGameWindowLayout.sidebarRowWidth)pt)에서 이름이 잘린다")
}

// MARK: - 규칙 예시 · 문구(순수)

/// 규칙 보기의 예시 좌표는 코퍼스에서 옮긴 것이다 — 옮기다 틀리면 "3-3 금수" 그림이 금수가 아닌 판을 보여 준다.
@Test
func ruleExamplesMatchTheJudgeAndFitTheCrop() throws {
    #expect(GomokuRuleExample.all.map(\.id) == ["K01", "K12", "K19", "K24", "K28", "K34"])
    let crop = GomokuRuleExample.cropGeometry
    let geometry = GomokuBoardGeometry(side: 158, lines: crop.lines, originX: crop.originX, originY: crop.originY)
    for example in GomokuRuleExample.all {
        let stones = example.black + example.white + [example.point] + (example.pivot.map { [$0] } ?? [])
        for notation in stones {
            let point = try #require(GomokuPoint(notation: notation), "\(example.id) 의 '\(notation)' 이 정규형 좌표가 아니다")
            #expect(geometry.contains(point), "\(example.id) 의 \(notation) 이 예시 그림(9×9) 밖이다")
        }
        let point = try #require(GomokuPoint(notation: example.point))
        #expect(example.board[point] == nil, "\(example.id) 의 착점이 이미 차 있다")
        #expect(GomokuRules.judge(board: example.board, point: point, color: .black) == example.expected,
                "\(example.id) 판정이 예시 설명과 다르다")
    }
    // 거짓 3 의 전환점(I8)은 장목 자리다 — 그래서 가로가 3이 아니다.
    let falseThree = try #require(GomokuRuleExample.all.first { $0.id == "K34" })
    let pivot = try #require(falseThree.pivot.flatMap { GomokuPoint(notation: $0) })
    var withH8 = falseThree.board
    withH8[try #require(GomokuPoint(notation: "H8"))] = .black
    #expect(GomokuRules.judge(board: withH8, point: pivot, color: .black) == .forbidden(.overline))
}

@MainActor
@Test
func gomokuTextIsPlainUserLanguage() throws {
    #expect(GomokuText.forbiddenStatus(.doubleThree) == "3-3 금수라 둘 수 없어요")
    #expect(GomokuText.forbiddenStatus(.doubleFour) == "4-4 금수라 둘 수 없어요")
    #expect(GomokuText.forbiddenStatus(.overline) == "장목 금수라 둘 수 없어요")
    #expect(GomokuText.forbiddenStatus(.budget) == "판정할 수 없는 자리예요")
    #expect(GomokuText.forbiddenTooltip(.doubleThree) == "3-3 금수 자리예요")
    #expect(GomokuText.remaining(18.2) == "19초")
    #expect(GomokuText.remaining(0) == "0초")
    #expect(GomokuText.remaining(-3) == "0초")
    #expect(GomokuText.rubyDelta(10) == "+10")
    #expect(GomokuText.rubyDelta(-5) == "−5")
    #expect(GomokuText.rubyDelta(0) == "±0")
    // 판돈 줄은 순수익 기준 — v0.3.64 에 수수료를 없애(사용자 결정 2026-10-22) 승자 상금 20 그대로 +10 이다(결과 카드의 루비 변화와 같은 숫자).
    #expect(GomokuText.stakeLine(10) == "10 · 이기면 +10")
    #expect(GomokuText.stakeLine(3) == "3 · 이기면 +3" && GomokuText.stakeLine(5) == "5 · 이기면 +5")
    #expect(!GomokuText.stakeCaption.contains("수수료"), "판돈 창이 없어진 수수료를 말한다")
    #expect(!GomokuRuleExample.ruleLines[6].contains("수수료"), "규칙 보기가 없어진 수수료를 말한다")
    #expect(GomokuText.rubyDelta(10) == "+10")
    #expect(GomokuRuleExample.ruleLines[6].contains("판돈만큼 더"), "규칙 보기의 판돈 설명이 결과 카드와 다른 숫자를 말한다")
    #expect(!GomokuRuleExample.ruleLines[6].contains("두 배") && !GomokuText.stakeCaption.contains("두 배"))
    // 보이스오버 문구.
    let match = try #require(gpPlayingStore(turn: .black).match)
    #expect(GomokuText.boardAccessibility(match, forbiddenCount: 1)
            == "오목판, 흑 5개, 백 5개, 마지막 수 D12, 내 차례예요, 금수 자리 1곳")
    var waiting = match
    waiting.turn = .white
    #expect(GomokuText.boardAccessibility(waiting, forbiddenCount: 0) == "오목판, 흑 5개, 백 5개, 마지막 수 D12, 상대 차례예요")
    #expect(GomokuText.clockAccessibility(18.2) == "남은 시간 19초")
    #expect(GomokuText.record(nil) == "전적 —")
    #expect(GomokuText.record(GomokuRecord(wins: 3, losses: 2, draws: 1)) == "3승 2패 1무")
    #expect(GomokuText.status(for: gpUser("a", 1, inMatch: true)) == "대결 중")   // 0.4.6 #d_aDb0JFlIefFq 열 게임 같은 글
    // 0.4.7 — 같은 상태는 열두 대기창이 같은 글로(인계 §9): '업데이트 필요' → '앱 업데이트가 필요해요'.
    #expect(GomokuText.status(for: gpUser("a", 1, working: false, capable: false)) == "앱 업데이트가 필요해요")
    #expect(GomokuText.status(for: gpUser("a", 1)) == "근무 중")
    #expect(GomokuText.status(for: gpUser("a", 1, working: false)) == "근무 안 함")

    var shown: [String] = [
        GomokuText.subtitle, GomokuText.lobbyCaption, GomokuText.emptyUsers, GomokuText.stakeCaption,
        GomokuText.stakeFreeCaption, GomokuText.myTurn, GomokuText.opponentTurn, GomokuText.blackPassed,
        GomokuText.resignConfirm, GomokuText.inviteBannerSubtitle, GomokuText.inviteTitle(name: "민수"),
        CheckOverlayController.gomokuInviteBubbleText(name: "민수", stake: 5),
        GomokuText.loadingUsers, GomokuText.usersLoadFailed, GomokuText.reloadUsers, GomokuText.stakeLine(5),
        GomokuText.clockAccessibility(7), GomokuText.boardAccessibility(match, forbiddenCount: 2),
        CheckOverlayController.gomokuAttentionBubbleText(
            GomokuAttention(kind: .myTurn, matchID: "m", opponentName: "민수", moveCount: 2)),
        CheckOverlayController.gomokuAttentionBubbleText(
            GomokuAttention(kind: .matchStarted, matchID: "m", opponentName: "민수", moveCount: 0)),
        GomokuNoticeText.inviteDeclined, GomokuNoticeText.timedOut
    ]
    for reason in [GomokuForbiddenReason.doubleThree, .doubleFour, .overline, .budget] {
        shown += [GomokuText.forbiddenStatus(reason), GomokuText.forbiddenTooltip(reason)]
    }
    for reason in [GomokuEndReason.five, .timeout, .resign, .boardFull, .abandoned] {
        for outcome in [GomokuOutcome.won, .lost, .draw] {
            shown.append(GomokuText.endReason(reason, outcome: outcome))
        }
    }
    // v0.3.28 세 번째 열(채팅 · 지금 대결 중)과 자동 착수 문구도 같은 잣대를 지난다.
    shown += GomokuQuickPhrase.allCases.map(\.text)
    shown += [
        GomokuText.chatTitle, GomokuText.chatMute, GomokuText.chatUnmute, GomokuText.chatEmpty,
        GomokuText.chatPlaceholder, GomokuText.chatSend, GomokuText.chatSendHelp,
        GomokuText.chatMuteHelp, GomokuText.chatUnmuteHelp,
        GomokuText.elapsed(75), GomokuText.more(3),
        GomokuText.autoPlacedCount(2),
        // v0.3.29 판돈 창 · [도전] 툴팁 · 보낸 신청 한 줄(0.4.7 — 판돈 시트 · 대기창 줄 글).
        DuelLobbyText.challengeTitle("민수"), DuelLobbyText.pickStake, GomokuText.stakeShortfall,
        GomokuText.challengeHelp, GomokuText.outgoingTitle(name: "준호"), DuelLobbyText.sent,
        GomokuText.incomingLine(stake: 5, remaining: 48), GomokuText.outgoingLine(stake: 10, remaining: 31),
        GomokuText.liveLine(stake: 10, elapsed: 95, watchers: 3), DuelLobbyText.received, DuelLobbyText.liveMatches,
        // v0.3.30 판돈 창 고른 뒤 캡션 · [도전하기].
        GomokuText.stakePromptChosen(5), GomokuText.challengeWithStake(5), GomokuText.challengeWithStake(0),
        GomokuNoticeText.chatMutedByMe, GomokuNoticeText.chatMutedByOpponent,
        GomokuNoticeText.chatOpponentOutdated, GomokuNoticeText.chatBlocked,
        GomokuNoticeText.chatTooLong(100), GomokuNoticeText.autoPlaced, GomokuNoticeText.autoPlacedStone,
        GomokuNoticeText.abandoned(outcome: .won), GomokuNoticeText.abandoned(outcome: .lost)
    ]
    shown += [GomokuNoticeText.autoStreakWarning(GomokuStore.autoPlaceLossStreak - 1)].compactMap { $0 }
    // 0.3.41 순위표 · 관전 문구도 같은 잣대를 지난다.
    shown += [
        GomokuText.rankTitle, GomokuText.rankCaption, GomokuText.rankSince(Date(timeIntervalSince1970: 1_791_255_600)),
        GomokuText.points(4), GomokuText.points(-2), GomokuText.points(0), GomokuText.myRank(rank: 12, points: 4),
        GomokuText.noRanking, GomokuText.rankingLoading, GomokuText.rankingUnavailable, GomokuText.rankingLoadFailed,
        GomokuText.reloadRanking, GomokuText.rankHelp, GomokuText.record(wins: 12, losses: 3, draws: 1),
        GomokuText.watch, GomokuText.watchHelp, GomokuText.watching, GomokuText.myMatch, GomokuText.watchLoading,
        GomokuText.watchTurn(.black), GomokuText.watchTurn(.white), GomokuText.watchAutoPending,
        GomokuText.watchStreakWarning(name: "민수"), GomokuText.watchEndedTitle,
        GomokuText.watchEnded(winnerName: "민수", reason: .five), GomokuText.watchEnded(winnerName: nil, reason: .boardFull),
        GomokuText.watchNoChat, GomokuText.watchMoves(12), GomokuText.leaveWatch, GomokuText.leaveWatchHelp,
        GomokuNoticeText.watchGone, GomokuNoticeText.watchUnavailable
    ]
    shown += [GomokuEndReason.five, .timeout, .resign, .boardFull, .abandoned].map { GomokuText.watchReason($0) }
    // 승점 꼴 — 음수 기호는 루비 변화와 같은 '−'(U+2212), 0 은 부호 없이.
    #expect(GomokuText.signedPoints(9) == "+9" && GomokuText.signedPoints(-3) == "−3" && GomokuText.signedPoints(0) == "0")
    #expect(GomokuText.myRank(rank: 12, points: 4) == "12위 · 승점 +4")
    #expect(GomokuText.record(wins: 12, losses: 3, draws: 1) == "12승 3패 1무")
    // 컷 캡션은 달력 값이다(2026-10-06 12:00 KST = 03:00 UTC — 어느 시간대에서 돌려도 10월 6일).
    #expect(GomokuText.rankSince(Date(timeIntervalSince1970: 1_791_255_600)) == "10월 6일부터")
    // 마감이 지난 관전 문구는 **절대 패배를 말하지 않는다**(C19) — 따라잡기는 대국자 조회·매분 정리 몫이다.
    #expect(!GomokuText.watchAutoPending.contains("졌") && !GomokuText.watchAutoPending.contains("패"))
    #expect(GomokuText.watchEnded(winnerName: nil, reason: .boardFull).hasPrefix("무승부"))
    // 규칙 보기가 동률 서열(같은 승점 → 승 → 무)을 한 줄로 말한다 — 캡션 '승점 = 승 − 패' 만으로는 (1승 1패 1무) 가 (1승 1패 0무) 앞에 서는
    // 이유를 설명하지 못한다(서버 실측).
    #expect(GomokuRuleExample.ruleLines.contains { $0.contains("승점") && $0.contains("더 많이 둔") })
    // 경고는 **한 번 남았을 때만** 뜬다(첫 번째부터 겁을 주면 매 판 뜨고, 그러면 아무도 안 읽는다).
    #expect(GomokuNoticeText.autoStreakWarning(GomokuStore.autoPlaceLossStreak - 1) != nil)
    #expect(GomokuNoticeText.autoStreakWarning(0) == nil)
    // 규칙 보기의 시간 설명이 새 규칙을 말한다(시간 초과 = 패배가 아니라 무작위 대리 착수).
    #expect(GomokuRuleExample.ruleLines[4].contains("무작위") && GomokuRuleExample.ruleLines[4].contains("3번 연속"))
    #expect(!GomokuRuleExample.ruleLines[4].contains("차례인 사람이 져요"), "옛 시간 규칙이 규칙 보기에 남아 있다")
    #expect(GomokuText.elapsed(75) == "1:15" && GomokuText.elapsed(0) == "0:00" && GomokuText.elapsed(-5) == "0:00")
    shown += GomokuRuleExample.ruleLines
    shown += GomokuRuleExample.all.flatMap { [$0.title, $0.detail] }
    let banned = ["서버", "로컬", "계정", "실시간", "RPC", "rpc", "status", "timeout", "budget", "forbidden", "null", "오류 코드"]
    for text in shown {
        for word in banned {
            #expect(!text.contains(word), "사용자 문구 '\(text)' 에 진단 어휘 '\(word)' 가 있다")
        }
    }
}

// MARK: - 소스 계약(주석을 걷어낸 뒤)

@Test
func gomokuPanelKeepsClocksInLeavesAndUsesNoYellowBoxControls() throws {
    let panel = gpStripped(try gpSource("GomokuPanel.swift"))
    #expect(panel.components(separatedBy: ".checkTooltipLayer()").count - 1 == 1, "툴팁 레이어가 루트 하나가 아니다")
    // 금지 목록은 **그대로다**. 다만 채팅 입력칸의 정본 위젯 `CheckTextEditor(` 는 문자열로 보면
    // `TextEditor(` 를 품고 있어(부분 문자열), 그대로 검사하면 써야 할 위젯이 금지에 걸린다.
    // 그래서 그 이름만 먼저 가리고 **맨몸 `TextEditor(`** 가 남는지 본다 — 목록을 푸는 것이 아니라 두 이름을 가르는 것이다.
    let bare = panel.replacingOccurrences(of: "CheckTextEditor(", with: "CheckEditorWidget<")
    for forbidden in ["Picker(", "Menu(", "TextField(", "TextEditor(", ".help("] {
        #expect(!bare.contains(forbidden), "오목 화면에 \(forbidden) 가 있다")
    }
    // 가려 놓고 아무것도 안 쓰면 위 검사가 헐거워진다 — 그 위젯이 실제로 서 있는지 되묻는다.
    #expect(panel.contains("CheckTextEditor("), "채팅 입력칸이 정본 위젯(CheckTextEditor)을 안 쓴다")
    // 전송 세 갈래가 **한 문**을 지난다(확정 먼저 — IME 마지막 음절 유실 방지).
    #expect(panel.contains("CheckEditorSend.commitThenSend { store.sendChatDraft() }"),
            "채팅 전송이 조합 확정 문을 안 지난다 — 마지막 음절이 빠진 채 나간다")
    #expect(panel.contains(".keyboardShortcut(.return, modifiers: .command)"), "채팅 ⌘↩ 경로가 없다")
    #expect(panel.contains("onRenderedEmptyChange:"), "placeholder 를 스토어 값으로 판정한다 — 조합 중 글자와 겹친다")
    // 창 루트(GomokuPanel)는 시계를 읽지 않는다 — 초 단위 값은 잎 뷰 둘에서만.
    let root = try #require(gpRegion(panel, from: "struct GomokuPanel: View {", to: "private struct GomokuHeader: View {"))
    for clock in ["TimelineView", "remainingSeconds", "Date()", "expiresAt"] {
        #expect(!root.contains(clock), "창 루트가 '\(clock)' 를 읽는다 — 창 전체가 매 틱 다시 그려진다")
    }
    // 남은 시간을 읽는 잎은 **둘**이다(0.3.51 — 차례 링 + 판 테두리 경고). 개수만 1 → 2 로 올리지 않는다: 파일 전체의
    // `remainingSeconds(` 가 **전부 두 잎 안에** 있고, 각 잎에서는 TimelineView 가 연 뒤 그 틱의 시각(context.date)으로 읽는지 센다 —
    // 다른 자리(판 뷰 본문·창 루트)에 하나가 더 생기면 합이 어긋나 빨개진다.
    let clockLeaves = [("struct GomokuTurnClock: View {", "struct GomokuClockRing: View {"),
                       ("private struct GomokuBoardTimeWarning: View {", "enum GomokuResignGuard {")]
    var readsInLeaves = 0
    for (start, end) in clockLeaves {
        let leaf = try #require(gpRegion(panel, from: start, to: end), "잎 뷰 '\(start)' 가 없다")
        let timeline = try #require(leaf.range(of: "TimelineView("), "잎 '\(start)' 에 TimelineView 가 없다")
        let read = try #require(leaf.range(of: "remainingSeconds(now: context.date)"), "잎 '\(start)' 가 틱 시각으로 안 읽는다")
        #expect(timeline.lowerBound < read.lowerBound, "잎 '\(start)' 가 TimelineView 밖에서 남은 시간을 읽는다")
        #expect(leaf.contains("paused: !store.isWindowVisible"), "잎 '\(start)' 가 창이 안 보여도 돈다")
        readsInLeaves += leaf.components(separatedBy: "remainingSeconds(").count - 1
    }
    let readsInPanel = panel.components(separatedBy: "remainingSeconds(").count - 1
    #expect(readsInPanel == 2 && readsInLeaves == readsInPanel,
            "남은 시간을 잎 뷰 밖에서도 읽는다(파일 \(readsInPanel)곳 · 잎 안 \(readsInLeaves)곳)")

    // 보이스오버: 판은 한 요소로(돌 수·마지막 수·차례), 차례 링은 남은 초, 상태줄(금수 이유)은 한 문장으로 읽힌다.
    let board = try #require(gpRegion(panel, from: "private struct GomokuPlayBoard: View {", to: "private struct GomokuMatchSide: View {"))
    #expect(board.contains(".accessibilityLabel(GomokuText.boardAccessibility(match, forbiddenCount: forbidden.count))"),
            "판에 보이스오버 라벨이 없다")
    let ring = try #require(gpRegion(panel, from: "struct GomokuTurnClock: View {", to: "private struct GomokuResultCard: View {"))
    #expect(ring.contains(".accessibilityLabel(GomokuText.clockAccessibility(remaining))"), "차례 링에 남은 시간 라벨이 없다")
    let side = try #require(gpRegion(panel, from: "private struct GomokuMatchSide: View {", to: "private struct GomokuPlayerCard: View {"))
    #expect(side.contains(".accessibilityElement(children: .combine)"), "상태줄(금수 이유)이 한 문장으로 읽히지 않는다")

    // 팝오버 배너는 시계를 전혀 읽지 않는다(팝오버 트리 — V0238 무효화 계약).
    let banner = try #require(gpRegion(panel, from: "struct GomokuInviteBanner: View {", to: "private struct GomokuActionButton: View {"))
    for clock in ["TimelineView", "expiresAt", "Date(", "displayNow"] {
        #expect(!banner.contains(clock), "팝오버 배너가 '\(clock)' 를 읽는다")
    }

    let menu = gpStripped(try gpSource("CheckMenuView.swift"))
    #expect(!menu.contains("expiresAt"), "팝오버가 신청 만료 시각을 직접 비교한다 — 판정은 스토어 결과만 읽는다")
    let longSession = try #require(menu.range(of: "if isMainScreen, showsLongSessionBanner { return .longSession }"))
    let gomoku = try #require(menu.range(of: "if let firstInvite { return firstInvite }"))
    let retro = try #require(menu.range(of: "if store.isSignedIn, store.showsRetroBanner { return .retro }"))
    #expect(longSession.lowerBound < gomoku.lowerBound && gomoku.lowerBound < retro.lowerBound,
            "배너 우선순위가 longSession > gomokuInvite > retro 가 아니다")
    #expect(menu.contains("case .gomokuInvite: return inviteBannerHeight(stake: gomokuBannerInvite?.stake)"), "배너 높이가 목록 행수 예산에 안 들어간다")

    let miniGame = gpStripped(try gpSource("MiniGamePanel.swift"))
    // v0.3.38: 머리글이 `MiniGameGameHeader`(internal 뷰)로 떨어져 나가면서 이 배선이 **두 조각**이 됐다
    // — 렌더 테스트가 머리글의 자연 폭을 단독으로 재야 했기 때문이다(V0338TetrisMacTests).
    // 두 조각을 다 본다: 한쪽만 보면 버튼은 있는데 아무 데도 안 이어진 상태가 조용히 통과한다.
    // v0.3.44: 입구가 **둘**이 됐지만 둘 다 이름을 그대로 단다(실측 330.5pt / 344pt — V0338 의 헤더 실측).
    // v0.3.69 — 입구 버튼은 머리글이 아니라 왼쪽 사이드바에 선다.
    // 맥 0.4.6 GGL — 입구 줄에 그룹 막힘 자물쇠(`lockReason`)가 붙었다(이름 · 클로저는 그대로).
    #expect(miniGame.contains("MiniGameGomokuEntryButton(hasInvite: invites.gomoku) { onGomoku() }"),
            "미니게임 사이드바에 오목 입구 버튼이 없다")
    // v0.3.50: 입구가 스토어의 한 문(`openGomokuFromMiniGame`)을 지난다 — 오목 창을 띄우고 **미니게임 창은 내린다**.
    // 그래서 배선이 **세 조각**이 됐다(버튼 → 패널 클로저 → 스토어 문). 가운데까지만 보면 문은 있는데 그 문이
    // 오목 창을 안 여는 상태가 조용히 통과한다 — 문 안쪽까지 본다(동작은 V0350MiniGameDuelEntryTests 가 잰다).
    #expect(miniGame.contains("onGomoku: { store.openGomokuFromMiniGame() }"),
            "미니게임 헤더 입구가 오목 문에 안 이어진다")
    let miniGameStore = gpStripped(try gpSource("WorkTimerStoreMiniGame.swift"))
    // 맥 0.4.6 GGL v2 — 문은 잠그지 않는다(같은 그룹 사람끼리만 서버가 거절). 다음 문까지 본다.
    let gomokuDoor = try #require(gpRegion(miniGameStore, from: "func openGomokuFromMiniGame() {", to: "func openChessFromMiniGame()"),
                                  "스토어에 오목 입구 문이 없다")
    #expect(!gomokuDoor.contains("LockReason"), "오목 문에 v1 그룹 막힘 잠금이 남았다")
    #expect(gomokuDoor.contains("gomoku.openWindow(focusMatchID: nil)"),
            "미니게임 헤더 입구가 오목 창을 안 연다")
}

// MARK: - 헬퍼

private enum GPRenderError: Error { case failed }

@MainActor
private func gpBitmap(_ view: some View) throws -> NSBitmapImageRep {
    let renderer = ImageRenderer(content: view.fixedSize())
    renderer.scale = 2
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff)
    else { throw GPRenderError.failed }
    return bitmap
}

private func gpSave(_ bitmap: NSBitmapImageRep, name: String) {
    MiniGameSnapshots.save(bitmap, name: "\(name).png", sub: "gomoku")
}

/// ImageRenderer 가 AppKit 기반 컨트롤을 대신 그리는 노란 상자(255,204,0)의 픽셀 수.
private func gpYellowPixels(_ bitmap: NSBitmapImageRep) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return -1 }
    let bpr = bitmap.bytesPerRow, spp = bitmap.samplesPerPixel
    var hits = 0
    for y in 0..<bitmap.pixelsHigh {
        for x in 0..<bitmap.pixelsWide {
            let o = y * bpr + x * spp
            if data[o] >= 240 && data[o + 1] >= 195 && data[o + 2] <= 40 { hits += 1 }
        }
    }
    return hits
}

private func gpPixel(_ bitmap: NSBitmapImageRep, x: CGFloat, y: CGFloat) -> (Int, Int, Int) {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return (0, 0, 0) }
    let px = min(max(Int(x * 2), 0), bitmap.pixelsWide - 1)
    let py = min(max(Int(y * 2), 0), bitmap.pixelsHigh - 1)
    let o = py * bitmap.bytesPerRow + px * bitmap.samplesPerPixel
    return (Int(data[o]), Int(data[o + 1]), Int(data[o + 2]))
}

private func gpIsForbiddenRed(_ pixel: (Int, Int, Int)) -> Bool {
    pixel.0 > 170 && pixel.1 < 110 && pixel.2 < 110
}

private func gpDiffCount(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> Int {
    guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh,
          let pa = a.bitmapData, let pb = b.bitmapData else { return Int.max }
    let bpr = a.bytesPerRow, spp = a.samplesPerPixel
    var count = 0
    for y in 0..<a.pixelsHigh {
        for x in 0..<a.pixelsWide {
            let o = y * bpr + x * spp
            if abs(Int(pa[o]) - Int(pb[o])) > 8 || abs(Int(pa[o + 1]) - Int(pb[o + 1])) > 8 { count += 1 }
        }
    }
    return count
}

/// 사각형(pt) 안 초록 잉크(CheckTheme.working 글자·아이콘) 픽셀 수와 가장 오른쪽 픽셀 x(px).
private func gpGreenInk(_ bitmap: NSBitmapImageRep, rect: CGRect) -> (count: Int, maxX: Int) {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return (0, 0) }
    let bpr = bitmap.bytesPerRow, spp = bitmap.samplesPerPixel
    let x0 = max(0, Int(rect.minX * 2)), x1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2))
    let y0 = max(0, Int(rect.minY * 2)), y1 = min(bitmap.pixelsHigh - 1, Int(rect.maxY * 2))
    guard x0 <= x1, y0 <= y1 else { return (0, 0) }
    var count = 0, maxX = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let o = y * bpr + x * spp
            let r = Int(data[o]), g = Int(data[o + 1])
            if g > r + 80 && g > 150 {
                count += 1
                maxX = max(maxX, x)
            }
        }
    }
    return (count, maxX)
}

@MainActor
private func gpTeamStore(now: Date) -> WorkTimerStore {
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: gpDefaults("check-v0327-gomoku-render-tests"),
        tokenUsage: gpInertTokenStore()
    )
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    store.displayNow = now
    store.teamMembers = [
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000002", name: "영식", status: .working, updatedAt: nil,
                         currentSessionStartedAt: now.addingTimeInterval(-3_661), weeklyDurationSeconds: 14_400,
                         avatarURL: CheckMascotAssets.url(for: .neutral)),
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000003", name: "민수", status: .working,
                         updatedAt: now.addingTimeInterval(-420), currentSessionStartedAt: now.addingTimeInterval(-7_620),
                         weeklyDurationSeconds: 28_800, lastSeenAt: now.addingTimeInterval(-420)),
        TeamMemberStatus(id: "00000000-0000-0000-0000-000000000001", name: "yesung", status: .offWork, updatedAt: nil,
                         currentSessionStartedAt: nil, weeklyDurationSeconds: 7_200)
    ]
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉팀"
    return store
}

/// 고정 이름 스위트. 개수는 유계지만 그 이름 그대로는 ~/Library/Preferences 에 항목을 만들므로
/// 같은 이름을 $TMPDIR 절대 경로로 옮긴다(CheckTestScratch 주석의 2026-09-22 사고).
private func gpDefaults(_ suiteName: String) -> UserDefaults {
    let path = CheckTestScratch.suitePath(named: suiteName)
    let defaults = UserDefaults(suiteName: path)!
    defaults.removePersistentDomain(forName: path)
    return defaults
}

@MainActor
private func gpInertTokenStore() -> TokenUsageStore {
    let tmp = FileManager.default.temporaryDirectory
    return TokenUsageStore(
        defaults: gpDefaults("check-v0327-gomoku-render-token-tests"),
        homeDirectory: tmp.appendingPathComponent("check-v0327-gomoku-token-home", isDirectory: true),
        cacheURL: tmp.appendingPathComponent("check-v0327-gomoku-token-cache.json", isDirectory: false)
    )
}

private func gpSource(_ name: String) throws -> String {
    let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/check", isDirectory: true)
    return try String(contentsOf: directory.appendingCheckSourcePath(name), encoding: .utf8)
}

/// `from` 부터 그 뒤 첫 `to` 직전까지(없으면 nil).
private func gpRegion(_ source: String, from start: String, to end: String) -> String? {
    guard let head = source.range(of: start) else { return nil }
    let tail = source.range(of: end, range: head.upperBound..<source.endIndex)?.lowerBound ?? source.endIndex
    return String(source[head.upperBound..<tail])
}

/// 사각형 안에서 **중성(흰 계열) 테두리 획이 가로로 넓게 깔린** pt 행 목록 — 상자를 **세는** 자다.
///
/// 칩·카드의 위아래 획은 열 폭을 거의 채우므로(측정: 337~390px) `minimum` 을 넘고, 말풍선·글자는
/// 좁거나(≤ 222px) 파랗다(accent 는 R−B 가 170 이라 중성 조건에서 걸린다). 그래서 "높이 h 인 상자 n 개"를
/// `행 y 와 y+h 가 둘 다 넓다` 는 짝으로 셀 수 있다 — **상자를 지우면 짝이 사라져 수가 어긋난다**.
private func gpWideRows(_ bitmap: NSBitmapImageRep, rect: CGRect, minimum: Int) -> [Int] {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return [] }
    let bpr = bitmap.bytesPerRow, spp = bitmap.samplesPerPixel
    let ax0 = max(0, Int(rect.minX * 2)), ax1 = min(bitmap.pixelsWide - 1, Int(rect.maxX * 2))
    var rows: [Int] = []
    for y in Int(rect.minY)...Int(rect.maxY) {
        let py = min(max(y * 2, 0), bitmap.pixelsHigh - 1)
        var hits = 0
        for x in ax0...ax1 {
            let o = py * bpr + x * spp
            let r = Int(data[o]), b = Int(data[o + 2])
            if r >= 62 && r <= 120 && abs(r - b) <= 40 { hits += 1 }
        }
        if hits >= minimum { rows.append(y) }
    }
    return rows
}

/// 높이 `height` pt 인 상자가 몇 개 서 있는가 — 위 획과 아래 획이 짝지어진 행들의 목록(각 상자의 윗변 y).
private func gpBoxTops(_ bitmap: NSBitmapImageRep, rect: CGRect, height: Int, minimum: Int = 300) -> [Int] {
    let wide = gpWideRows(bitmap, rect: rect, minimum: minimum)
    return wide.filter { wide.contains($0 + height) }
}

/// 주석을 걷어내고 공백을 한 칸으로 접는다(V0317ShopTests.stripped 와 같은 규칙).
private func gpStripped(_ source: String) -> String {
    var out = ""
    var inLine = false, inBlock = false, inString = false, escaped = false
    var index = source.startIndex
    while index < source.endIndex {
        let c = source[index]
        let nextIndex = source.index(after: index)
        let next: Character? = nextIndex < source.endIndex ? source[nextIndex] : nil
        if inLine {
            if c == "\n" { inLine = false; out.append(c) }
        } else if inBlock {
            if c == "*", next == "/" { inBlock = false; index = nextIndex }
        } else if inString {
            out.append(c)
            if escaped { escaped = false }
            else if c == "\\" { escaped = true }
            else if c == "\"" { inString = false }
        } else if c == "/", next == "/" {
            inLine = true; index = nextIndex
        } else if c == "/", next == "*" {
            inBlock = true; index = nextIndex
        } else if c == "\"" {
            inString = true; out.append(c)
        } else {
            out.append(c)
        }
        index = source.index(after: index)
    }
    return out.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}
