import AppKit
import CoreML
import Foundation
import SwiftUI
import Testing
import Vision
@testable import check
@testable import CheckCore

// 맥 셋째 판 갈래 d · D3 — 1:1 판 화면 · 결과(§4-4-2 `duel-result`, 1:1 테트리스).
//
// 시안: v3/ux3/mock/other/sweep/png/duel3-fix-{a,b,c,d,e}_v3b.png — 이긴 판 직후 · 상대가 안 들어온 판 · 보낸 쪽 · 받는 쪽 · 받지 않았을 때.
// 상태마다 어두운 · 밝은 두 장(`UX3_SHOTS_DIR` 가 있을 때만 PNG 로 쓴다 — 없으면 그리고 단언만). 구성(뺀 글이 없다 · 있어야 할 글이 있다)은
// 이 맥 안의 글자 읽기(Vision · 네트워크 없음)로 잰다. 단추 자리 넷은 순수 술어(`TetrisDuelResultCard.slot`)로도 잰다.

private enum DRRenderError: Error { case failed }

private let drWall0 = Date(timeIntervalSince1970: 1_800_000_000)
private let drUptime: TimeInterval = 1_000
private let drShotsDir: String? = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]
private let drMe = ChessPlayerFace(name: "영식", avatarURL: nil, characterID: "shiba")
private let drMinsu = TetrisDuelUser(id: "00000000-0000-0000-0000-000000000011", displayName: "민수", avatarURL: nil,
                                     characterID: "fox", isWorking: true, isCapable: true, inMatch: false)

private let drOpponentText: String = (Array(repeating: "..........", count: 11) + [
    "....T.....", "...TTT....", "........OO", "Z.......OO", "ZZ..SS..JJ", ".ZSS.LLLJ.", "IIII.L..J.",
    "GGGGG.GGGG", "GGGGG.GGGG",
]).joined()

private func drGame() -> TetrisGame {
    let rows = ["Z.........", "ZZ.....OO.", ".Z..SS.OOJ", "LLLSS..IIJ", "L.JJJ..IJJ", "TTT..IIII.", ".T..LLL..L",
                "GGG.GGGGGG", "GGG.GGGGGG"]
    return TetrisGame(seed: 7, board: TetrisGame.boardFixture(bottomRows: rows),
                      active: TetrisGame.ActivePiece(piece: .t, column: 3, row: 24),
                      next: [.i, .o, .s, .z, .l], heldPiece: .j, advance: 40, lines: 6,
                      pendingGarbage: [], attackSentTotal: 3,
                      garbageMask: TetrisGame.garbageMaskFixture(bottomRows: rows), levelFloor: 19)
}

private func drMatch(finished: Bool, outcome: TetrisDuelOutcome? = nil, reason: TetrisDuelEndReason? = nil,
                     delta: Int? = nil, toppedOut: Bool = false, opponentReady: Bool = true) -> TetrisDuelMatchState {
    let board = TetrisDuelOpponentBoard(cells: TetrisDuelBoard.decode(drOpponentText) ?? [], hasBoard: true, lines: 4,
                                        attackSent: 2, pending: 0, toppedOut: toppedOut, ready: opponentReady)
    return TetrisDuelMatchState(
        id: "7e7e0000-0000-4000-8000-000000000060", stake: 5, seed: 7, opponent: drMinsu,
        acceptedAt: drWall0.addingTimeInterval(-6), readyDeadline: drWall0.addingTimeInterval(24),
        startAt: nil, maxEnd: nil, meReady: true, opponentBoard: board, isFinished: finished,
        outcome: outcome, endReason: reason, rubyDelta: delta, finishedAt: finished ? drWall0 : nil)
}

@MainActor
private func drStore(_ match: TetrisDuelMatchState) -> TetrisDuelStore {
    let store = TetrisDuelStore()
    store.pollStepSeconds = 3_600
    store.gameLoopStepSeconds = 3_600
    store.clock = { drWall0 }
    store.uptime = { drUptime }
    store.hasLoadedLobby = true
    store.rubyBalance = 42
    store.record = TetrisDuelRecord(wins: 7, losses: 3, draws: 1)
    store.users = [drMinsu]
    let game = drGame()
    store.match = match
    store.duel = TetrisDuelSession(seed: 7, startedGame: game, startAt: drUptime - 212, simulated: 212)
    store.duelMatchID = match.id
    store.myStats = TetrisDuelMyStats(lines: game.lines, attackSent: game.attackSentTotal,
                                      pendingGarbage: game.pendingGarbageLines, levelFloor: game.levelFloor,
                                      toppedOut: false)
    if match.isFinished {
        store.duel?.finish()
        store.phase = .finished
    } else {
        store.phase = .playing
    }
    return store
}

@MainActor
private func drWon() -> TetrisDuelStore { drStore(drMatch(finished: true, outcome: .won, reason: .topout, delta: 4, toppedOut: true)) }

@MainActor
private func drBitmap(_ view: some View, dark: Bool) throws -> NSBitmapImageRep {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, dark ? .dark : .light).fixedSize())
    renderer.scale = 2
    var result: NSBitmapImageRep?
    let draw = {
        // 첫 두 장은 셋째 장부터와 다르게 구워질 수 있다(ImageRenderer 첫 두 장) · 셋째 장을 쓴다.
        for _ in 0..<3 {
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation else { continue }
            result = NSBitmapImageRep(data: tiff)
        }
    }
    if let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) { appearance.performAsCurrentDrawingAppearance(draw) } else { draw() }
    guard let result else { throw DRRenderError.failed }
    return result
}

private func drSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    guard let dir = drShotsDir, let data = bitmap.representation(using: .png, properties: [:]) else { return }
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
}

private func drRead(_ bitmap: NSBitmapImageRep) throws -> String {
    guard let image = bitmap.cgImage else { return "" }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["ko-KR", "en-US"]
    request.usesLanguageCorrection = false
    // 바쁜 맥에서 신경망 엔진 · GPU 경로가 e5rt 오류로 넘어지는 일이 있어 CPU 로 읽는다(글자 읽기 결과는 같다).
    if let cpu = MLComputeDevice.allComputeDevices.first(where: { if case .cpu = $0 { return true } else { return false } }) {
        for stage in (try? request.supportedComputeStageDevices.keys.map { $0 }) ?? [] {
            try? request.setComputeDevice(cpu, for: stage)
        }
    }
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
}

/// 글자 읽기는 '·' 를 '•' · '-' 로 읽기도 한다 — 빈칸 · 가운뎃점을 걷고 견준다.
private func drSquash(_ text: String) -> String { text.filter { !" ·•・-\n".contains($0) } }

/// 판 화면 한 장(900×554) — 어두운 · 밝은 둘 다 그려 저장하고, 어두운 쪽 글을 돌려준다.
@MainActor
private func drShoot(_ store: TetrisDuelStore, _ state: String, rematchAsked: Bool = false,
                     keysExpanded: Bool? = nil) throws -> String {
    var text = ""
    for dark in [true, false] {
        let panel = TetrisDuelPanel(store: store, me: { drMe }, clipsOverflowInsteadOfScroll: true,
                                    previewKeysExpanded: keysExpanded, previewRematchAsked: rematchAsked)
        let bitmap = try drBitmap(panel, dark: dark)
        #expect(bitmap.pixelsWide == Int(TetrisDuelWindowLayout.contentSize.width * 2))
        drSave(bitmap, "duel-result-\(state)-\(dark ? "dark" : "light").png")
        if dark { text = try drRead(bitmap) }
    }
    return drSquash(text)
}

@MainActor
@Suite("맥 셋째 판 · 1:1 판 화면 · 결과(duel-result)", .serialized)
struct UX3DuelResultRenderTests {

    // MARK: 글 · 술어(순수)

    @Test("결과 카드 글 — 무효 판 제목 · 까닭 · 루비 알약 · 받지 않았을 때 한 마디")
    func copy() {
        let won = drMatch(finished: true, outcome: .won, reason: .topout, delta: 4)
        #expect(TetrisDuelResultCard.title(won) == "이겼어요")
        #expect(TetrisDuelResultCard.reason(won) == "상대가 꼭대기까지 쌓였어요")
        #expect(TetrisDuelResultCard.rubyPill(won) == "+4 루비")
        let void = drMatch(finished: true, outcome: .draw, reason: .noShow, delta: 0, opponentReady: false)
        #expect(TetrisDuelResultCard.title(void) == "무효예요", "상대가 안 들어온 판이 비긴 판처럼 읽힌다(#7)")
        #expect(TetrisDuelResultCard.reason(void) == "판돈을 돌려받았어요")
        #expect(TetrisDuelResultCard.rubyPill(void) == nil, "무효 판에 '0 루비'가 남았다(#7)")
        let cap = drMatch(finished: true, outcome: .draw, reason: .timeCap, delta: 0)
        #expect(TetrisDuelResultCard.rubyPill(cap) == nil)
        #expect(TetrisDuelResultCard.notTakenLine(TetrisDuelNoticeText.inviteDeclined) == "상대가 받지 않았어요")
        #expect(TetrisDuelResultCard.notTakenLine(TetrisDuelNoticeText.inviteTimedOut) == "상대가 받지 않았어요")
        #expect(TetrisDuelResultCard.notTakenLine(nil) == "상대가 받지 않았어요")
        #expect(TetrisDuelResultCard.notTakenLine(TetrisDuelNoticeText.targetBusy) == TetrisDuelNoticeText.targetBusy)
        #expect(TetrisDuelText.rematchIncoming("민수") == "민수님이 다시 하자고 해요")
        // 판돈 칩은 '판돈 💎 5'만(#3) — 숫자 자리 글이 '5' 하나다.
        #expect(DuelGroupText.stakeAmount(5) == "5")
    }

    @Test("단추 자리 넷 — 고르기 · 보냄 · 받음 · 받지 않음(같은 상대만 본다)")
    func slots() {
        let store = drWon()
        let match = store.match!
        #expect(TetrisDuelResultCard.slot(store: store, match: match, rematchAsked: false) == .choose)
        // 다른 사람에게 온 신청 · 다른 사람에게 보낸 신청은 이 자리에 서지 않는다.
        let other = TetrisDuelUser(id: "00000000-0000-0000-0000-000000000099", displayName: "준호", avatarURL: nil,
                                   characterID: nil, isWorking: true, isCapable: true, inMatch: false)
        store.incoming = [TetrisDuelInvite(id: "in-x", peer: other, stake: 3, expiresAt: drWall0.addingTimeInterval(40))]
        #expect(TetrisDuelResultCard.slot(store: store, match: match, rematchAsked: false) == .choose)
        let sent = TetrisDuelInvite(id: "out-1", peer: drMinsu, stake: 5, expiresAt: drWall0.addingTimeInterval(31))
        store.outgoing = sent
        #expect(TetrisDuelResultCard.slot(store: store, match: match, rematchAsked: true) == .sent(sent))
        let got = TetrisDuelInvite(id: "in-1", peer: drMinsu, stake: 5, expiresAt: drWall0.addingTimeInterval(48))
        store.incoming.append(got)
        #expect(TetrisDuelResultCard.slot(store: store, match: match, rematchAsked: true) == .received(got),
                "상대가 보낸 다시 하기가 결과 화면에 안 선다(#9)")
        store.incoming = []
        store.outgoing = nil
        store.notice = TetrisDuelNoticeText.inviteDeclined
        #expect(TetrisDuelResultCard.slot(store: store, match: match, rematchAsked: true) == .notTaken("상대가 받지 않았어요"))
        // [취소]로 거둔 것(rematchAsked 가 내려감)은 '받지 않았어요'가 아니라 처음 자리다.
        #expect(TetrisDuelResultCard.slot(store: store, match: match, rematchAsked: false) == .choose)
    }

    // MARK: 렌더(시안 상태마다 어두운 · 밝은)

    @Test("a 이긴 판 직후 — 머리 이름 · [규칙]만 · '판돈 5' · 이름 칸 이름만 · 판 위 카드 하나에 [다시 신청][로비로]")
    func wonRightAfter() throws {
        let text = try drShoot(drWon(), "a-won")
        print("[a] \(text)")
        // 글자 읽기는 작은 파랑 글('규칙' · '조작')을 가끔 놓친다 — 있어야 할 글은 카드 안 글로만 잰다(머리 · 조작 줄은 판 중 그림이 잰다).
        #expect(text.contains("1:1테트리스"))
        #expect(text.contains("이겼어요") && text.contains("다시신청") && text.contains("로비로"))
        // 뺀 것: 규칙 설명 줄 · 전적 · 루비 잔액 · '이기면 +5' · 오른쪽 결과 카드 · 내 이름 칸 숫자 · 조작 표 여섯 줄.
        #expect(!text.contains("공격형"), "머리 규칙 설명 줄이 남았다(#1)")
        #expect(!text.contains("7승"), "전적 칩이 남았다(#2)")
        #expect(!text.contains("이기면"), "판돈 칩의 '이기면 +5'가 남았다(#3)")
        #expect(!text.contains("반대로회전") && !text.contains("바로내리기"), "조작 표가 펼쳐져 있다(#4)")
        #expect(text.components(separatedBy: "이겼어요").count - 1 == 1, "결과를 두 곳에서 말한다(#5)")
        #expect(!text.contains("지운줄6"), "내 이름 칸의 '지운 줄 6'이 남았다(#6)")
    }

    @Test("b 상대가 안 들어온 판 — '무효예요' · '판돈을 돌려받았어요'만")
    func voidMatch() throws {
        let store = drStore(drMatch(finished: true, outcome: .draw, reason: .noShow, delta: 0, opponentReady: false))
        let text = try drShoot(store, "b-void")
        print("[b] \(text)")
        #expect(text.contains("무효예요") && text.contains("판돈을돌려받았어요"))
        #expect(!text.contains("무승부"), "무효 판이 '무승부예요'로 읽힌다(#7)")
        #expect(!text.contains("0루비") && !text.contains("시작되지않아"), "무효 판에 뺀 글이 남았다(#7)")
        #expect(!text.contains("들어오는중"), "끝난 판 상대 이름 칸에 상태 글이 남았다(#6)")
    }

    @Test("c 보낸 쪽 — 그 자리에 '다시 신청 보냄 · 31초 [취소]'")
    func sent() throws {
        let store = drWon()
        store.outgoing = TetrisDuelInvite(id: "out-1", peer: drMinsu, stake: 5, expiresAt: drWall0.addingTimeInterval(31))
        let text = try drShoot(store, "c-sent", rematchAsked: true)
        print("[c] \(text)")
        #expect(text.contains("다시신청보냄") && text.contains("31초") && text.contains("취소"))
        #expect(!text.contains("로비로"), "보낸 뒤에도 [로비로]가 남았다 — 시안은 [취소] 하나")
    }

    @Test("d 받는 쪽 — '민수님이 다시 하자고 해요 · 48초' + [수락][거절](판돈 줄 없음)")
    func received() throws {
        let store = drWon()
        store.incoming = [TetrisDuelInvite(id: "in-1", peer: drMinsu, stake: 5, expiresAt: drWall0.addingTimeInterval(48))]
        let text = try drShoot(store, "d-received")
        print("[d] \(text)")
        #expect(text.contains("민수님이다시하자고해요") && text.contains("48초"))
        // 파랑 채움 단추의 흰 글('수락')은 글자 읽기가 가끔 놓친다 — 단추 자리는 위 `slots` 술어가 잰다.
        #expect(text.contains("거절"))
        #expect(!text.contains("같은상대") && !text.contains("같은판돈"), "받는 쪽에 판돈 줄이 남았다(#9)")
    }

    @Test("e 상대가 받지 않았을 때 — '상대가 받지 않았어요 · [로비로]'")
    func notTaken() throws {
        let store = drWon()
        store.notice = TetrisDuelNoticeText.inviteDeclined
        let text = try drShoot(store, "e-not-taken", rematchAsked: true)
        print("[e] \(text)")
        #expect(text.contains("상대가받지않았어요") && text.contains("로비로"))
        #expect(!text.contains("다시신청"))
    }

    @Test("판 중 — 오른쪽 칸 '⌨ 조작' 한 줄 · 누르면 펼침(펼친 그림도 한 장)")
    func playingAndKeys() throws {
        let folded = try drShoot(drStore(drMatch(finished: false)), "playing")
        print("[판 중] \(folded)")
        #expect(folded.contains("조작") && folded.contains("기권"))
        #expect(!folded.contains("반대로회전"), "판 중에도 조작 표가 늘 펼쳐져 있다(#4)")
        #expect(!folded.contains("공격형") && !folded.contains("7승") && !folded.contains("이기면"))
        let expanded = try drShoot(drStore(drMatch(finished: false)), "playing-keys-open", keysExpanded: true)
        #expect(expanded.contains("반대로회전") && expanded.contains("바로내리기"), "펼친 조작 표가 안 보인다")
    }
}

// MARK: - 1:1 오목 판(decl-14) — 그룹 모드 대화 칸 풀이 줄 · 좌표 글자

private let drGroupGates = GroupGates(bootstrap: AppBootstrap(status: .ok, mode: .group))

@MainActor
private func drGomokuStore() -> GomokuStore {
    let opponent = GomokuUser(id: "00000000-0000-0000-0000-000000000011", displayName: "민수", avatarURL: nil,
                              characterID: "fox", isWorking: true, isCapable: true, inMatch: false, center: nil)
    var board = GomokuBoard()
    for n in ["F8", "G8", "H6", "H7", "L4"] { if let p = GomokuPoint(notation: n) { board[p] = .black } }
    for n in ["C3", "M12", "K13", "B14", "D12"] { if let p = GomokuPoint(notation: n) { board[p] = .white } }
    let store = GomokuStore()
    store.phase = .playing
    store.rubyBalance = 32
    store.record = GomokuRecord(wins: 7, losses: 3, draws: 1)
    store.isWindowVisible = false
    store.duelGroup.gates = { drGroupGates }
    store.match = GomokuMatchState(
        id: "match-1", stake: 10, myColor: .black, opponent: opponent, board: board,
        lastMove: GomokuPoint(notation: "D12"), moveCount: 10, turn: .black,
        deadline: Date().addingTimeInterval(18), isFinished: false, outcome: nil, endReason: nil,
        rubyDelta: nil, blackPassed: false)
    return store
}

@MainActor
@Suite("맥 셋째 판 · 1:1 오목 판(decl-14)", .serialized)
struct UX3GomokuBoardRenderTests {
    @Test("그룹 모드 판 — '빠른 문구만' 풀이 줄 없음 · 좌표 글자 없음 · 빠른 말 칩은 그대로")
    func groupModeBoard() throws {
        var text = ""
        for dark in [true, false] {
            let panel = GomokuPanel(store: drGomokuStore(),
                                    me: { GomokuPlayerFace(name: "영식", avatarURL: nil, characterID: "shiba") },
                                    clipsOverflowInsteadOfScroll: true)
            let bitmap = try drBitmap(panel, dark: dark)
            drSave(bitmap, "decl-14-gomoku-group-\(dark ? "dark" : "light").png")
            if dark { text = drSquash(try drRead(bitmap)) }
        }
        print("[오목] \(text)")
        #expect(!text.contains("빠른문구만"), "그룹 모드 풀이 줄이 남았다(decl-14)")
        #expect(text.contains("안녕하세요") || text.contains("잘뒀어요"), "빠른 말 칩이 사라졌다")
        // 좌표 글자: 판 둘레의 'ABCDEFGHIJKLMNO' 줄 · 1~15 가 글자 읽기에 잡히지 않는다.
        #expect(!text.contains("ABCDE") && !text.contains("KLMNO"), "좌표 글자가 남았다(decl-14)")
    }
}
