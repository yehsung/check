import AppKit
import Foundation
import SwiftUI
import Testing
@testable import CheckCore
import CheckMobileShared
@testable import CheckMobileKit

// 아잉 박치기 축구 — 폰이 맥 12-08 고침을 따라온다(맥 5dbb33d8 · 4fc44ba5 · d1404e8c 의 폰 짝).
//  · 판이 서기 전 판 안 시계 = 판 행 규칙의 판 시간(늘 '1:00' 이던 것) — 로비 머리 규칙 글과 같은 숫자.
//  · 준비 안 함 · 느린 연결 결과 카드는 숨긴 점수 줄만큼 낮다(빈칸 없음 · 가운데 그대로).
//  · 다시 켠 폰이 기권 답 · 결과를 기다리는 동안 점수판 · 시계 '—'(코어 scoreUnknown 하나).
//  · 내 끝 보고가 서버에 있는 판은 기권 대신 상태 조회(기권 답 final_sent{state} → 결과 기다림 · 두 번째 기권 없음).
//  · 느린 연결 카드 왕복 자리: 메아리가 한 번도 없었으면(8000) '응답이 없어요'.

/// 머리 규칙 글(`rulesLine`)의 판 시간('60초')을 판 안 시계 글('1:00')로.
private func sfHeaderClock(_ rules: BumpSoccerRules) -> String {
    let line = BumpSoccerNoticeText.rulesLine(rules)
    let seconds = Int(line.prefix(while: { $0.isNumber })) ?? -1
    return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
}

/// 판 그림 한 장(논리 292×302 · 2배 — 좌표는 pt).
@MainActor
private func sfCanvas(_ scene: GamesSoccerScene) throws -> SCRImage {
    let logical = GamesSoccerPainter.logicalSize
    let view = GamesSoccerCanvas(scene: scene, sprites: GamesSoccerSprites(), players: GamesSoccerPlayers())
        .frame(width: logical.width, height: logical.height)
    return try SCRImage(try scrBitmap(view, "follow"))
}

/// 결과 카드 남색 안쪽 판(GamesSoccerInk.navy 1E2142) 픽셀인가.
private func sfNavy(_ c: (r: Int, g: Int, b: Int)) -> Bool { abs(c.r - 0x1E) <= 6 && abs(c.g - 0x21) <= 6 && abs(c.b - 0x42) <= 6 }

/// 점수판 · 시계 칩 자리(pt).
private let sfBoard = CGRect(x: 116, y: 2, width: 60, height: 40)
private let sfClockChip = CGRect(x: 242, y: 2, width: 48, height: 30)

/// JSON 안 `id == user` 인 사람 칸의 `final_sent` 를 거짓으로(서버 state 가 아직 내 끝 보고를 모르는 경합 재현).
private func sfHideFinal(_ value: Any, user: String) -> Any {
    if var dict = value as? [String: Any] {
        for (k, v) in dict { dict[k] = sfHideFinal(v, user: user) }
        if (dict["id"] as? String)?.lowercased() == user.lowercased(), dict["final_sent"] != nil { dict["final_sent"] = false }
        return dict
    }
    if let list = value as? [Any] { return list.map { sfHideFinal($0, user: user) } }
    return value
}

final class SFBox<T>: @unchecked Sendable {
    var value: T
    init(_ value: T) { self.value = value }
}

@MainActor
@Suite("박치기 축구 폰 — 맥 12-08 고침 따라오기(시작 전 시계 · 낮은 결과 카드 · 기다리는 폰 '—' · 기권 대신 상태 조회)", .serialized)
struct V1024SoccerMacFollowTests {
    /// 없으면(12-08): 판이 서기 전 판 안 시계가 판 행 규칙과 상관없이 늘 '1:00' — 로비 머리 글은 '90초' 인데 시계는 1:00.
    @Test("판이 서기 전 판 안 시계 = 머리 규칙 글의 판 시간 · 준비 안 함 끝도 같다 · 시계 칩 그림이 규칙을 따른다 (기준선: 옛 고정 '1:00')")
    func preStartClockFollowsRules() throws {
        let store = BumpSoccerDuelStore()
        var base = BumpSoccerDuelMatch(id: "00000000-0000-4000-8000-0000000c10c0")
        base.seat = .left
        store.match = base
        #expect(!store.scoreUnknown, "기준선: 시작 전 판(시작 시각 없음)은 0:0 이 맞다")
        var lines: [String] = []
        // 서버 값 없음 · 90초 · 45.5초(올림 46초) · 60초.
        for live in [Int64?.none, 10_800, 5_460, 7_200] {
            var m = base
            if let live {
                var r = BumpSoccerDuelRules.standard
                r.liveTicks = live
                m.rules = r
            }
            store.match = m
            let rules = m.rules?.engineRules ?? .duel
            let header = sfHeaderClock(rules)
            let waiting = GamesSoccerMatchModel.duelScene(store: store, now: 0)
            #expect(!waiting.scoreUnknown && waiting.clockText == header,
                    "판 안 시계 \(waiting.clockText) ≠ 머리 글 '\(BumpSoccerNoticeText.rulesLine(rules))'")
            lines.append(waiting.clockText)
            // 판이 열리지 않은 끝(준비 안 함 — 결과 카드 뒤 판)도 같은 시계 · 점수 줄 숨김.
            m.isFinished = true
            m.endReason = .noShow
            m.outcome = .draw
            store.match = m
            let ended = GamesSoccerMatchModel.duelScene(store: store, now: 0)
            #expect(ended.clockText == header && !ended.scoreUnknown && ended.result?.hidesScore == true
                        && ended.result?.scoreUnknown == false, "준비 안 함 끝 시계 \(ended.clockText) ≠ 머리 글")
        }
        #expect(lines[1] == "1:30" && lines[2] == "0:46" && lines[3] == "1:00", "규칙 값 시계 — \(lines)")
        // 그림: 90초 판과 60초 판의 시계 칩이 갈린다(같은 장면에서 규칙만 다름) · 점수판은 같다.
        var m90 = base, m60 = base
        var r90 = BumpSoccerDuelRules.standard, r60 = BumpSoccerDuelRules.standard
        r90.liveTicks = 10_800
        r60.liveTicks = 7_200
        m90.rules = r90
        m60.rules = r60
        store.match = m90
        let p90 = try sfCanvas(GamesSoccerMatchModel.duelScene(store: store, now: 0))
        store.match = m60
        let p60 = try sfCanvas(GamesSoccerMatchModel.duelScene(store: store, now: 0))
        let dClock = p90.diffCount(p60, in: sfClockChip), dBoard = p90.diffCount(p60, in: sfBoard)
        print("[박치기 폰 12-08] 시계 칩 90초 vs 60초 갈림 \(dClock) · 점수판(같아야) \(dBoard)")
        #expect(dClock > 20, "시계 칩이 규칙을 따라 안 바뀐다(\(dClock))")
        #expect(dBoard == 0, "규칙만 바꿨는데 점수판이 바뀌었다(\(dBoard))")
    }

    /// 없으면(12-08): 준비 안 함 · 느린 연결 결과 카드가 숨긴 점수 줄 자리(52pt)를 빈칸으로 남긴다.
    @Test("점수 줄 숨긴 결과 카드는 그 줄만큼 낮다 — 사유와 줄 사이 빈칸 없음 · 가운데 그대로 · 숨긴 점수 안 샘 (기준선: 점수 줄 있는 카드)")
    func hiddenScoreCardHasNoGap() throws {
        func scene(hides: Bool, mine: Int64 = 0, theirs: Int64 = 0) -> GamesSoccerScene {
            var s = GamesSoccerScene(backdrop: .dusk, pose: GamesSoccerScene.kickoffPose)
            s.chipText = BumpSoccerNoticeText.duelChip
            var r = GamesSoccerScene.Result(outcome: .draw, mine: mine, theirs: theirs, reason: "상대가 준비하지 않아 판돈 없는 판이에요",
                                            footnote: "판돈 없는 판 · 전적에 남아요", theirsCaption: BumpSoccerDuelText.opponentShort)
            r.hidesScore = hides
            s.result = r
            return s
        }
        let compact = try sfCanvas(scene(hides: true)), full = try sfCanvas(scene(hides: false))
        // 카드 위 · 아래 = 왼쪽 밝은 테(크림 → 연보라 5pt · x 23~25)가 있는 첫 줄 · 끝 줄(픽셀). 둘레 판은 어둡게 덮여 밝지 않다.
        func rows(_ p: SCRImage) -> (top: Int, bottom: Int, longestBlank: Int) {
            var ring: [Int] = []
            for y in 0..<p.height {
                var bright = 0
                for x in 46..<50 {
                    let c = p.rgb(x, y)
                    if (c.r + c.g + c.b) / 3 > 180 { bright += 1 }
                }
                if bright >= 3 { ring.append(y) }
            }
            guard let top = ring.first, let bottom = ring.last else { return (0, 0, 0) }
            // 글 칸(왼쪽 글 열 x 44~180pt)이 통째로 남색인 줄이 가장 길게 이어진 길이(머리 글 아래 ~ 아랫줄 위).
            var longest = 0, run = 0
            for y in (top + 40)..<(bottom - 20) {
                var navy = 0
                for x in 88..<360 where sfNavy(p.rgb(x, y)) { navy += 1 }
                if navy >= 272 - 2 { run += 1; longest = max(longest, run) } else { run = 0 }
            }
            return (top, bottom, longest)
        }
        let c = rows(compact), f = rows(full)
        let cHeight = Double(c.bottom - c.top) / 2, fHeight = Double(f.bottom - f.top) / 2
        let cCenter = Double(c.bottom + c.top) / 4, fCenter = Double(f.bottom + f.top) / 4
        print("[박치기 폰 12-08] 결과 카드 — 낮은 카드 높이 \(cHeight) · 가운데 \(cCenter) · 빈 줄 \(Double(c.longestBlank) / 2)pt / 점수 줄 카드 높이 \(fHeight) · 가운데 \(fCenter) · 빈 줄 \(Double(f.longestBlank) / 2)pt")
        #expect(fHeight > 150, "기준선: 점수 줄 있는 카드 테를 못 찾았다(\(fHeight))")
        #expect(cHeight <= fHeight - 45, "점수 줄 숨긴 카드가 안 낮아졌다(\(cHeight) vs \(fHeight))")
        // 12-08 게임 추가 ②: 낮은 카드 높이는 세 기기 같은 112(맥 · 안드로이드) — 점수 줄 카드(172)보다 꼭 60 낮다(그림으로 잰다).
        #expect(GamesSoccerPainter.resultCompactHeight == 112 && abs((fHeight - cHeight) - 60) <= 1.5,
                "낮은 카드가 112 가 아니다 — 상수 \(GamesSoccerPainter.resultCompactHeight) · 그림 차 \(fHeight - cHeight)pt")
        #expect(abs(cCenter - fCenter) <= 2, "카드 가운데가 옮겨 갔다(\(cCenter) vs \(fCenter))")
        #expect(c.longestBlank <= f.longestBlank + 4, "숨긴 점수 줄 자리가 빈칸으로 남았다(\(c.longestBlank / 2)pt vs 기준선 \(f.longestBlank / 2)pt)")
        // 숨긴 카드에는 점수 값이 새지 않는다 — 점수만 바꿔도 그림이 같다(★ 기준선: 점수 줄 있는 카드는 갈린다).
        let all = CGRect(origin: .zero, size: GamesSoccerPainter.logicalSize)
        let leaked = try sfCanvas(scene(hides: true, mine: 3, theirs: 1))
        let shown = try sfCanvas(scene(hides: false, mine: 3, theirs: 1))
        #expect(compact.diffCount(leaked, in: all) == 0, "숨긴 카드에 점수 값이 샌다")
        #expect(full.diffCount(shown, in: all) > 30, "★ 기준선: 점수 줄 카드에서 점수를 바꿔도 그림이 같다")
        // 보이스오버도 숨긴 점수를 말하지 않는다.
        #expect(GamesSoccerText.canvasAccessibility(scene(hides: true)) == BumpSoccerNoticeText.headline(.draw))
        #expect(GamesSoccerText.canvasAccessibility(scene(hides: false)).contains("나 0 대 0"), "★ 기준선")
    }

    /// 12-08 게임 추가 ②: 112 카드(맥 · 안드로이드 값)에서 준비 안 함 · 느린 연결 사유(가장 긴 두 줄 포함 · 판돈 있음/없음)가 아래 가름줄 ·
    /// 아랫줄에 닿지 않는다. 잼: 사유를 넣은 장과 빈 사유 장을 가름줄 띠(줄 위 1.5pt ~ 아랫줄 끝)에서 비교 — 같아야 한다
    /// (★ 기준선: 사유 칸 띠는 갈린다 — 사유가 정말 그려졌다).
    @Test("112 카드: 준비 안 함 · 느린 연결 사유가 가름줄 · 아랫줄에 안 닿는다 (기준선: 사유 칸은 갈림)")
    func compactCardReasonsClearTheRule() throws {
        let h = GamesSoccerPainter.resultCompactHeight
        let top = GamesSoccerPainter.resultCenterY - h / 2
        let rule = top + h - 30
        let ruleBand = CGRect(x: 22 + 16, y: rule - 1.5, width: 248 - 32, height: 3 + 25)
        let reasonBand = CGRect(x: 22 + 20, y: top + 52, width: 150, height: 24)
        func scene(_ reason: String, footnote: String) -> GamesSoccerScene {
            var s = GamesSoccerScene(backdrop: .dusk, pose: GamesSoccerScene.kickoffPose)
            s.chipText = BumpSoccerNoticeText.duelChip
            var r = GamesSoccerScene.Result(outcome: .draw, mine: 0, theirs: 0, reason: reason, footnote: footnote,
                                            theirsCaption: BumpSoccerDuelText.opponentShort)
            r.hidesScore = true
            s.result = r
            return s
        }
        var cases: [String] = []
        for stake in [10, 0] {
            for (me, them) in [(false, false), (true, false), (false, true)] {
                cases.append(BumpSoccerNoticeText.endReason(.noShow, outcome: .draw, meReady: me, opponentReady: them, stake: stake))
            }
            cases.append(BumpSoccerNoticeText.endReason(.slowLink, outcome: .draw, stake: stake))
        }
        for reason in Set(cases).sorted() {
            let footnote = BumpSoccerDuelText.resultFootnote(isVoid: false, stake: 10, delta: 0)
            let drawn = try sfCanvas(scene(reason, footnote: footnote)), blank = try sfCanvas(scene("", footnote: footnote))
            let dRule = drawn.diffCount(blank, in: ruleBand), dReason = drawn.diffCount(blank, in: reasonBand)
            print("[박치기 폰 12-08 ②] 112 카드 '\(reason)' — 사유 칸 \(dReason) · 가름줄 띠 \(dRule)")
            #expect(dReason > 40, "★ 기준선: 사유가 안 그려졌다 — \(reason)")
            #expect(dRule == 0, "사유가 가름줄 · 아랫줄에 닿는다(\(dRule)px) — \(reason)")
        }
    }

    /// 없으면(12-08 · 맥 5dbb33d8): 세션 없이 받은 결과(다시 켠 폰 · 다른 기기 판)의 점수판이 '0:0 · 1:00' 으로 돌아가고, 서버 점수 없는 끝
    /// (기권 · 무효)의 결과 카드가 '0 : 0' 을 말한다.
    @Test("세션 없이 받은 결과: 서버 점수 있으면 점수판 = 서버 점수 · 시계 '—' · 없으면(기권) 점수판 · 결과 카드 '—' (기준선: 시작 전에 끝난 판은 0:0 · 규칙 시계)")
    func resultWithoutSession() throws {
        let store = BumpSoccerDuelStore()
        var m = BumpSoccerDuelMatch(id: "00000000-0000-4000-8000-0000000e5e55")
        m.seat = .left
        m.isFinished = true
        m.outcome = .loss
        m.endReason = .resign
        m.startAtServerMs = 1_000
        store.match = m
        var scene = GamesSoccerMatchModel.duelScene(store: store, now: 0)
        #expect(store.scoreUnknown && scene.scoreUnknown && scene.clockText == BumpSoccerDuelText.unknownScore
                    && scene.result?.scoreUnknown == true, "서버 점수 없는 끝을 세션 없이 받았는데 점수를 안다고 한다")
        #expect(GamesSoccerText.canvasAccessibility(scene) == BumpSoccerNoticeText.headline(.loss), "보이스오버가 모르는 점수를 말한다")
        // 그림: '—' 카드는 점수 값을 바꿔도 같다(★ 기준선: 아는 점수 카드는 갈린다).
        let all = CGRect(origin: .zero, size: GamesSoccerPainter.logicalSize)
        var other = scene
        other.result?.mine = 3
        other.result?.theirs = 1
        let unknown0 = try sfCanvas(scene), unknown3 = try sfCanvas(other)
        #expect(unknown0.diffCount(unknown3, in: all) == 0, "결과 카드 '—' 인데 점수 값이 보인다")
        var known0 = scene, known3 = other
        known0.result?.scoreUnknown = false
        known3.result?.scoreUnknown = false
        #expect(try sfCanvas(known0).diffCount(try sfCanvas(known3), in: all) > 30, "★ 기준선: 아는 점수를 바꿔도 그림이 같다")
        #expect(try sfCanvas(known0).diffCount(unknown0, in: all) > 30, "'—' 카드가 0 : 0 카드와 같다")
        // 두 보고대로 정산한 판 — 점수판은 서버 점수, 남은 시간만 모른다.
        m.goalsL = 2
        m.goalsR = 1
        m.outcome = .win
        m.endReason = .time
        store.match = m
        scene = GamesSoccerMatchModel.duelScene(store: store, now: 0)
        #expect(!store.scoreUnknown && !scene.scoreUnknown && scene.myGoals == 2 && scene.theirGoals == 1
                    && scene.clockText == BumpSoccerDuelText.unknownScore && scene.result?.scoreUnknown == false && scene.result?.mine == 2,
                "서버 점수 판 — \(scene.myGoals):\(scene.theirGoals) · \(scene.clockText)")
        // ★ 기준선: 시작 전에 끝난 판(시작 시각 없음)은 0:0 · 규칙 시계가 맞다.
        m.startAtServerMs = nil
        m.goalsL = nil
        m.goalsR = nil
        m.endReason = .resign
        store.match = m
        scene = GamesSoccerMatchModel.duelScene(store: store, now: 0)
        #expect(!store.scoreUnknown && !scene.scoreUnknown && scene.clockText == "1:00" && scene.result?.scoreUnknown == false)
    }

    /// 없으면(12-08 · 맥 4fc44ba5): 판 도중 다시 켠 폰이 기권 답(또는 결과)을 기다리는 동안 점수판 · 시계가 '0:0 · 1:00' — 모르는 점수를 안다고 한다.
    @Test("다시 켠 폰이 기권 답을 기다리는 동안 점수판 · 시계 '—' · 그림도 (기준선: 판을 보는 폰은 숫자)")
    func restartedPhoneWaitingShowsUnknownScore() async throws {
        let (server, clock, hub, _, a, b) = try await scPlayingPair("sf-wait", phoneA: true)
        #expect(a.session != nil && !a.scoreUnknown, "기준선: 판을 보는 폰이 점수를 모른다고 한다")
        let seen = GamesSoccerMatchModel.duelScene(store: a, now: clock.up)
        #expect(!seen.scoreUnknown && seen.clockText != BumpSoccerDuelText.unknownScore, "기준선: 판을 보는 폰 시계 — \(seen.clockText)")
        // 폰이 판 도중 꺼졌다가 시작 5초를 넘겨 다시 켜진다. 기권(lost_state) 답이 오지 않는다(망 오류) — 판은 진행 중 그대로.
        a.reset()
        clock.advance(6)
        let (revived, _, host) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "sf-wait-r", phone: true)
        let resigns = SFBox(0)
        MobileStubURLProtocol.register(host: host) { [server] request in
            let rpc = request.rpcName ?? request.path
            if rpc == "bump_soccer_resign" {
                resigns.value += 1
                return MobileStubResponse(status: 503, body: Data("{}".utf8))
            }
            return server.handle(caller: scUserA, rpc: rpc, body: request.bodyText)
        }
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        await scWait("기권 시도") { resigns.value > 0 }
        await scSettle(server, [revived])
        let m = try #require(revived.match)
        #expect(!m.isFinished && !m.meFinalSent && m.startAtServerMs != nil && revived.session == nil, "결과 기다림 자리가 아니다")
        #expect(revived.scoreUnknown, "다시 켠 폰이 결과를 기다리는 동안 점수를 안다고 한다('0:0 · 1:00')")
        let waiting = GamesSoccerMatchModel.duelScene(store: revived, now: clock.up)
        #expect(waiting.scoreUnknown && waiting.clockText == BumpSoccerDuelText.unknownScore, "점수판 · 시계 — \(waiting.clockText)")
        #expect(GamesSoccerText.canvasAccessibility(waiting) == BumpSoccerDuelText.resultChecking)
        var told = waiting
        told.scoreUnknown = false
        told.clockText = sfHeaderClock(m.rules?.engineRules ?? .duel)
        let drawn = try sfCanvas(waiting), lie = try sfCanvas(told)
        let dBoard = drawn.diffCount(lie, in: sfBoard), dClock = drawn.diffCount(lie, in: sfClockChip)
        print("[박치기 폰 12-08] 기권 답 기다리는 다시 켠 폰 — 점수판 갈림 \(dBoard) · 시계 \(dClock)")
        #expect(dBoard > 40 && dClock > 20, "'—' 가 안 그려졌다(점수판 \(dBoard) · 시계 \(dClock))")
        // 12-08 게임 추가 ①(맥 6c19ff8a 짝): 기권 답을 기다리는 동안 가운데 카드는 '곧 시작해요'가 아니라 결과 기다림 —
        // final_sent 결과 폴링 때와 같은 두 줄(코어 resultChecking · resultSoon). 폰 판 화면 덮개가 그 코어 함수를 쓴다.
        #expect(m.lostStateResignSent, "기권(lost_state)을 낸 판인데 판 값에 안 실렸다")
        #expect(revived.screen(at: clock.up) == .waiting, "가운데 카드 자리가 아니다 — \(revived.screen(at: clock.up))")
        let model = try #require(GamesSoccerMatchModel.duel(store: revived, now: clock.up, myName: "나", myCharacter: nil))
        #expect(model.cover == .waiting(line: BumpSoccerDuelText.resultChecking, subline: BumpSoccerDuelText.resultSoon),
                "가운데 카드 — \(model.cover)")
        // 판 조회(state 다시 적용 — 판 값을 새로 짓는다) 뒤에도 남는다.
        await revived.refreshState(matchID: m.id)
        #expect(revived.match?.lostStateResignSent == true, "판 조회 한 번에 결과 기다림이 풀렸다")
        // ★ 기준선: 같은 판에서 기권 깃발만 끄면 옛 글 '곧 시작해요' · '…시작돼요'.
        var plain = try #require(revived.match)
        plain.lostStateResignSent = false
        revived.match = plain
        let plainModel = try #require(GamesSoccerMatchModel.duel(store: revived, now: clock.up, myName: "나", myCharacter: nil))
        #expect(plainModel.cover == .waiting(line: BumpSoccerDuelText.getReady, subline: BumpSoccerDuelText.matchStarted(plain.opponentName)),
                "★ 기준선 — \(plainModel.cover)")
        revived.reset()
        b.reset()
        MobileStubURLProtocol.unregister(host: host)
    }

    /// 없으면(계약 §6-9 · 12-08): 내 끝 보고가 서버에 있는데 다시 켠 폰이 받은 state 가 아직 그것을 모르면(경합) 기권(lost_state)을 낸다 —
    /// 서버는 `final_sent{state}` 로 막는다. 폰은 그 답의 state 로 결과 기다림에 들어가 기권 단추를 끄고 **다시 기권하지 않으며** 상태를 조회한다.
    @Test("끝 보고 보낸 판: 기권 답 final_sent{state} → 결과 기다림 · 두 번째 기권 없음 · 상태 조회로 결과 (기준선: 답 전 state 는 final 을 모른다)")
    func finalSentAnswerWaitsInsteadOfResigning() async throws {
        let (server, clock, hub, _, a, b) = try await scPlayingPair("sf-race", phoneA: true)
        a.reset()
        clock.advance(6)
        server.markFinal(scUserA)
        let (revived, _, host) = scStore(server: server, clock: clock, hub: hub, userID: scUserA, label: "sf-race-r", phone: true)
        let resigned = SFBox(false)
        let staleAnswers = SFBox(0)
        MobileStubURLProtocol.register(host: host) { [server] request in
            let rpc = request.rpcName ?? request.path
            if rpc == "bump_soccer_resign" { resigned.value = true }
            let reply = server.handle(caller: scUserA, rpc: rpc, body: request.bodyText)
            // 기권 전까지 state 는 내 끝 보고를 모른다(경합). 기권 답부터는 서버 그대로.
            guard !resigned.value, let json = try? JSONSerialization.jsonObject(with: reply.body),
                  let body = try? JSONSerialization.data(withJSONObject: sfHideFinal(json, user: scUserA)) else { return reply }
            staleAnswers.value += 1
            var out = reply
            out.body = body
            return out
        }
        await revived.refreshDoor(force: true)
        await revived.loadLobby(users: true)
        await scWait("기권 시도") { resigned.value }
        await scSettle(server, [revived])
        #expect(staleAnswers.value > 0, "★ 기준선: 기권 전 state 가 내 끝 보고를 모르게 하지 못했다 — 경합 재현 실패")
        var resigns = server.calls(scUserA, rpc: "bump_soccer_resign")
        #expect(resigns.count == 1 && (resigns.first?.args["p_reason"] as? String) == "lost_state", "기권이 \(resigns.count)번")
        let m = try #require(revived.match)
        #expect(m.meFinalSent && !m.isFinished && revived.session == nil, "final_sent 답의 state 를 안 받았다")
        #expect(!revived.canResign, "결과만 기다리는 판에 기권 단추가 켜져 있다")
        #expect(revived.scoreUnknown && GamesSoccerMatchModel.duelScene(store: revived, now: clock.up).scoreUnknown)
        let model = try #require(GamesSoccerMatchModel.duel(store: revived, now: clock.up, myName: "나", myCharacter: nil))
        if case .waiting(let line, _) = model.cover {
            #expect(line == BumpSoccerDuelText.waitingLine(m), "\(line)")
        } else {
            Issue.record("가림이 결과 기다림이 아니다 — \(model.cover)")
        }
        // 상대(꺼진 맥)가 자리 비움 15초를 넘겨 서버가 판을 끝낸다 → 폰은 기권 없이 상태 조회로 결과를 받는다.
        let statesBefore = server.calls(scUserA, rpc: "bump_soccer_state").count
        for _ in 0..<80 where revived.match?.isFinished != true {
            revived.tick()
            await scSettle(server, [revived])
            clock.advance(0.5)
        }
        resigns = server.calls(scUserA, rpc: "bump_soccer_resign")
        #expect(resigns.count == 1, "결과를 기다리다 다시 기권했다(\(resigns.count))")
        #expect(server.calls(scUserA, rpc: "bump_soccer_state").count > statesBefore, "상태 조회를 안 했다")
        #expect(revived.match?.isFinished == true, "상태 조회로 결과를 못 받았다 — \(String(describing: revived.match?.endReason))")
        revived.reset()
        b.reset()
        MobileStubURLProtocol.unregister(host: host)
    }

    /// 없으면(12-08): 메아리가 한 번도 없었던 왕복(8000 — 잰 값이 아니다)이 느린 연결 카드에 '왕복 8000ms' 로 선다.
    @Test("느린 연결 카드 왕복 자리: 메아리 없음(8000)은 '응답이 없어요' (기준선: 잰 왕복은 'ms' · 값 없으면 안 그림)")
    func slowCardSaysNoEcho() throws {
        let store = BumpSoccerDuelStore()
        var m = BumpSoccerDuelMatch(id: "00000000-0000-4000-8000-00000000510e")
        m.seat = .left
        func line(_ rtt: Int64?) throws -> String? {
            m.slowLink = BumpSoccerDuelSlowLink(rttMs: rtt)
            store.match = m
            #expect(store.screen(at: 0) == .slowLink)
            let model = try #require(GamesSoccerMatchModel.duel(store: store, now: 0, myName: "나", myCharacter: nil))
            guard case .slow(let rttLine, _, _, _) = model.cover else {
                Issue.record("느린 연결 겹이 아니다 — \(model.cover)")
                return "?"
            }
            return rttLine
        }
        #expect(try line(LockstepPinger.fallbackRTTMs) == BumpSoccerDuelText.slowNoEcho, "메아리 없는 왕복에 숫자를 댄다")
        #expect(try line(420) == "왕복 420ms", "★ 기준선: 잰 왕복")
        #expect(try line(nil) == nil, "★ 기준선: 값 없음")
    }
}
