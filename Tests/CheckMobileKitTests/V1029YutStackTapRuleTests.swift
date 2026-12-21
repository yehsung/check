@testable import CheckCore
import CoreGraphics
import Foundation
import Testing

// 〔12-22 입력 연결 검토 ② · ⑤〕 윷 판 말 누름 규칙 — 값으로 잰다(글자 시험이 아니다).
//
// 판 화면(`GamesYutBoardView`)은 말 그림이 도착 고리보다 위 겹이라, 고리가 말 그림 밑에 깔린 자리(잡기 · 업기 · '나는' 수의 참먹이)에서는
// 고리 한가운데를 눌러도 말이 누름을 받는다. 그 누름이 할 일을 `GamesYutTapRule.stackTap` 한 곳이 정한다:
//   · 고리 안 누름 → 옮긴다(어느 말 그림이 위에 있어도 — 안드로이드는 고리 누름 칸이 말 칸 위에 놓인다).
//   · 고리 자리에 선 상대 말 · 고를 수 없는 말 → 옮긴다(그 말을 누를 다른 뜻이 없다).
//   · 고를 수 있는 내 말의 머리 쪽(고리 밖) → 그 말을 고른다(안드로이드 · 맥과 같은 뜻 — 업기 자리 내 말도 골라 쓸 수 있다).
//   · 그 밖은 지금 규칙(첫 누름 = 길 보이기 · 같은 말 다시 = 옮김).
// 12-21 고침(3be9ff02d)은 '도착이 판 위일 때만' 봤다 — '나는' 수는 도착이 판 밖(99)이고 고리는 참먹이(0)에 그려져, 참먹이에 선 말이 누름을 가로챘다.

private let side: CGFloat = 360
private let g = GamesYutGeometry(side: side)

/// 두 편 판(나 = 0 · 상대 = 1). 자리 목록은 말 네 개(-1 = 대기).
private func pieces(_ mine: [Int], _ theirs: [Int]) -> [[YutPiece]] {
    [mine.map { YutPiece(pos: $0) }, theirs.map { YutPiece(pos: $0) }]
}

/// 그 결과로 내 말(편 0 · 말 번호)이 하는 수.
private func move(_ t: YutThrow, piece: Int, _ p: [[YutPiece]]) throws -> YutMove {
    try #require(YutGameState.moves(for: t, side: 0, pieces: p).first { $0.group.contains(piece) }, "말 \(piece) 이 \(t) 로 갈 수 없다")
}

/// 자리 pos 에 선 말 그림 — 고리 한가운데(발 자리) · 머리(그림 위쪽 — 고리 밖).
private func foot(_ pos: Int) -> CGPoint { g.point(pos) }
private func head(_ pos: Int) -> CGPoint {
    let c = g.pieceCenter(g.point(pos))
    return CGPoint(x: c.x, y: c.y - g.pieceHeight * 0.35)
}

/// 화면이 하는 그대로: 누른 점이 고른 수의 고리 안인지 재서 규칙에 넘긴다.
private func tap(_ point: CGPoint?, stackPos: Int, stackSide: Int, picked: YutMove?, stackMove: YutMove?) -> GamesYutTapRule.StackTap {
    let inRing = point.flatMap { p in picked.map { g.ringContains(p, move: $0) } }
    return GamesYutTapRule.stackTap(stackPos: stackPos, stackSide: stackSide, turnSide: 0, picked: picked, stackMove: stackMove, inRing: inRing)
}

@Suite("윷 판 말 누름 규칙 — 잡기 · 업기 · 빽도 · 나는(참먹이) · 고르기 바꾸기를 값으로(12-22 검토 ② · ⑤)")
struct V1029YutStackTapRuleTests {
    @Test("그림 자리: 고리는 도착 자리(나는 수면 참먹이) · 발 자리는 고리 안 · 머리는 고리 밖 · 옆 자리 말 가운데는 고리 밖")
    func geometry() throws {
        let p = pieces([18, 0, -1, -1], [-1, -1, -1, -1])
        let out = try move(.geol, piece: 0, p)
        #expect(out.to == YutBoard.out, "18 에서 걸은 나는 수다: \(out)")
        #expect(GamesYutTapRule.ringPosition(out) == YutBoard.start)
        #expect(g.point(YutBoard.out) == g.point(YutBoard.start), "판 밖은 참먹이 점에 그린다")
        #expect(g.ringContains(foot(YutBoard.start), move: out))
        #expect(g.ringContains(g.pieceCenter(foot(YutBoard.start)), move: out), "말 그림 가운데도 고리 안(손가락 시험의 말 톡)")
        #expect(!g.ringContains(head(YutBoard.start), move: out), "머리는 고리 밖이어야 고를 수 있다")
        let gae = try move(.gae, piece: 0, pieces([3, -1, -1, -1], [-1, -1, -1, -1]))
        for neighbor in [4, 6, 2] {
            #expect(!g.ringContains(g.pieceCenter(foot(neighbor)), move: gae), "옆 자리(\(neighbor)) 말 가운데가 5 의 고리 안이다")
        }
    }

    @Test("잡기 자리: 상대 말 위 고리 한가운데 = 옮김 · 그 상대 말 머리도 옮김(고를 뜻 없음)")
    func capture() throws {
        let p = pieces([3, -1, -1, -1], [5, -1, -1, -1])
        let picked = try move(.gae, piece: 0, p)
        #expect(picked.to == 5 && picked.captures == [YutCapturedPiece(side: 1, piece: 0)])
        #expect(tap(foot(5), stackPos: 5, stackSide: 1, picked: picked, stackMove: nil) == .confirm)
        #expect(tap(head(5), stackPos: 5, stackSide: 1, picked: picked, stackMove: nil) == .confirm)
        #expect(tap(nil, stackPos: 5, stackSide: 1, picked: picked, stackMove: nil) == .confirm)
    }

    @Test("업기 자리: 내 말 위 고리 한가운데 = 업고 옮김 · 그 내 말 머리 = 그 말 고르기(안드로이드 · 맥과 같은 뜻)")
    func stacking() throws {
        let p = pieces([3, 5, -1, -1], [-1, -1, -1, -1])
        let picked = try move(.gae, piece: 0, p)
        let other = try move(.gae, piece: 1, p)
        #expect(picked.to == 5 && picked.stacksWith == [1])
        #expect(tap(foot(5), stackPos: 5, stackSide: 0, picked: picked, stackMove: other) == .confirm)
        #expect(tap(head(5), stackPos: 5, stackSide: 0, picked: picked, stackMove: other) == .pick(.show(other)),
                "업기 자리에 선 내 말 머리를 눌렀는데 그 말이 안 골라진다(고른 말이 업혀 간다)")
        #expect(tap(nil, stackPos: 5, stackSide: 0, picked: picked, stackMove: other) == .pick(.show(other)), "읽어 주기 누름은 그 말 고르기")
    }

    @Test("빽도: 물러난 자리에 선 상대 말 · 내 말(참먹이 포함) 위 고리 한가운데 = 옮김")
    func backDo() throws {
        let capture = pieces([6, -1, -1, -1], [5, -1, -1, -1])
        let back = try move(.backDo, piece: 0, capture)
        #expect(back.to == 5 && !back.captures.isEmpty)
        #expect(tap(foot(5), stackPos: 5, stackSide: 1, picked: back, stackMove: nil) == .confirm)
        let toStart = pieces([1, 0, -1, -1], [-1, -1, -1, -1])
        let home = try move(.backDo, piece: 0, toStart)
        let atStart = try move(.backDo, piece: 1, toStart)
        #expect(home.to == YutBoard.start, "1 에서 빽도는 참먹이: \(home)")
        #expect(tap(foot(0), stackPos: 0, stackSide: 0, picked: home, stackMove: atStart) == .confirm)
    }

    @Test("나는 수: 참먹이(0)에 내 말이 서 있어도 고리 한가운데 = 남(옮김) · 그 말 머리 = 그 말 고르기 · 참먹이에 선 상대 말 = 옮김")
    func goalRingOnStart() throws {
        let p = pieces([18, 0, -1, -1], [-1, -1, -1, -1])
        let picked = try move(.geol, piece: 0, p)
        let onStart = try move(.geol, piece: 1, p)
        #expect(picked.to == YutBoard.out && onStart.to == YutBoard.out)
        #expect(tap(foot(0), stackPos: 0, stackSide: 0, picked: picked, stackMove: onStart) == .confirm,
                "'나는' 고리(참먹이)를 눌렀는데 참먹이에 선 내 말이 누름을 가로챈다(12-22 검토 ②)")
        #expect(tap(head(0), stackPos: 0, stackSide: 0, picked: picked, stackMove: onStart) == .pick(.show(onStart)))
        let theirs = pieces([18, -1, -1, -1], [0, -1, -1, -1])
        let out = try move(.geol, piece: 0, theirs)
        #expect(tap(foot(0), stackPos: 0, stackSide: 1, picked: out, stackMove: nil) == .confirm,
                "'나는' 고리(참먹이)를 눌렀는데 참먹이에 선 상대 말이 누름을 버린다")
        #expect(tap(head(0), stackPos: 0, stackSide: 1, picked: out, stackMove: nil) == .confirm)
    }

    @Test("고르기 바꾸기: 고리 밖 다른 내 말 = 그 말 고르기 · 고른 말 다시 = 옮김 · 고리 밖 상대 말 = 아무 일 없음 · 안 고른 채 = 첫 누름")
    func switchSelection() throws {
        let p = pieces([3, 9, -1, -1], [13, -1, -1, -1])
        let a = try move(.gae, piece: 0, p)
        let b = try move(.gae, piece: 1, p)
        #expect(tap(g.pieceCenter(foot(9)), stackPos: 9, stackSide: 0, picked: a, stackMove: b) == .pick(.show(b)))
        #expect(tap(g.pieceCenter(foot(3)), stackPos: 3, stackSide: 0, picked: a, stackMove: a) == .pick(.move(a)))
        #expect(tap(g.pieceCenter(foot(13)), stackPos: 13, stackSide: 1, picked: a, stackMove: nil) == GamesYutTapRule.StackTap.none)
        #expect(tap(g.pieceCenter(foot(3)), stackPos: 3, stackSide: 0, picked: nil, stackMove: a) == .pick(.show(a)))
    }
}
