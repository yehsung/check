#if canImport(AppKit)
import AppKit
#endif
import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import CheckCore
import CheckMobileShared
@testable import CheckMobileKit

// 아잉 박치기 축구 — 폰 연습 모델 · 그림 받기 · 글 · 판 크기(서버 없음).
// 연습 판 구동은 코어 `BumpSoccerPracticeRun` 이 잰다(코어 갈래 시험). 여기서 재는 것은 폰 한 겹: 세기 기억 · 손가락 단추 → 엔진 ·
// 정지 · 결과 1초 잠금 · 골 햅틱 번호 · 그림 받기(갈아 끼움 · 벡터로 되돌림 · 잘못 올린 그림 버림) · SE 한 화면 예산.

@MainActor
private func scpModel(_ label: String, seed: UInt64 = 7) -> (GamesSoccerPracticeModel, AingSharedStorage) {
    let storage = BaseStub.makeStorage(label)
    let model = GamesSoccerPracticeModel(defaults: storage.defaults)
    model.makeSeed = { seed }
    return (model, storage)
}

private func scpTearDown(_ storage: AingSharedStorage) {
    BaseStub.tearDown(host: "soccer-practice.stub.invalid", storage: storage)
}

/// w×h 단색 PNG.
private func scpPNG(width: Int, height: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(srgbRed: 0.2, green: 0.6, blue: 0.3, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = ctx.makeImage()!
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data as CFMutableData, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
    return data as Data
}

@MainActor
@Suite("박치기 축구 폰 — 연습 모델 · 그림 받기 · 글 · 판 크기", .serialized)
struct V1024SoccerPhoneTests {
    /// 없으면: 앱을 다시 열 때마다 세기가 '보통'으로 돌아간다(기기에 남는 값은 이것 하나 — RULES §3).
    @Test("세기 기억: 고른 세기가 같은 저장소의 새 모델에 남는다 (기준선: 새 저장소는 보통)")
    func levelIsRemembered() {
        let (first, storage) = scpModel("level")
        #expect(first.level == .normal)
        first.choose(.hard)
        let again = GamesSoccerPracticeModel(defaults: storage.defaults)
        #expect(again.level == .hard)
        let (fresh, other) = scpModel("level-fresh")
        #expect(fresh.level == .normal, "★ 기준선: 새 저장소인데 세기가 남아 있다")
        scpTearDown(storage)
        scpTearDown(other)
    }

    /// 없으면: 손가락 ◀ ▶ · 점프가 엔진에 안 닿아 판이 컴퓨터 혼자 둔다 · 놓음을 못 받아 계속 달린다.
    @Test("손가락 단추 → 엔진: ▶ 누르고 있으면 내 아잉이 오른쪽으로 · 놓으면 멈춤 (기준선: 같은 씨앗 누름 없는 판과 같음)")
    func buttonsDriveEngine() {
        let (pressed, s1) = scpModel("buttons-a")
        let (idle, s2) = scpModel("buttons-b")
        let (twin, s3) = scpModel("buttons-c")
        for m in [pressed, idle, twin] { m.start(.normal) }
        let step: Int64 = 1_000_000_000 / 30
        for frame in 0..<60 {
            if frame == 0 { pressed.setButton(.right, pressed: true) }
            for m in [pressed, idle, twin] { m.advance(nanoseconds: step) }
        }
        let a = pressed.run?.pose, b = idle.run?.pose, c = twin.run?.pose
        #expect(b != nil && b == c, "★ 기준선: 같은 씨앗 · 같은 누름인데 판이 갈렸다")
        #expect((a?.leftX ?? 0) > (b?.leftX ?? 0) + 20, "▶ 를 눌렀는데 내 아잉이 안 갔다 — \(a?.leftX ?? -1) vs \(b?.leftX ?? -1)")
        pressed.setButton(.right, pressed: false)
        let stopAt = pressed.run?.pose.leftX ?? 0
        for _ in 0..<30 { pressed.advance(nanoseconds: step) }
        #expect(abs((pressed.run?.pose.leftX ?? 0) - stopAt) < 30, "놓았는데 계속 달린다")
        // 점프: 땅에서 누르면 뜬다.
        let ground = idle.run?.pose.leftY ?? 0
        idle.setButton(.jump, pressed: true)
        for _ in 0..<6 { idle.advance(nanoseconds: step) }
        #expect((idle.run?.pose.leftY ?? 0) != ground, "점프를 눌렀는데 안 떴다")
        for s in [s1, s2, s3] { scpTearDown(s) }
    }

    /// 없으면: 정지 중에도 판이 흐르거나(장면 내림 뒤 돌아오니 졌다) · [이어하기]가 3-2-1 없이 바로 굴러 손가락이 늦는다.
    @Test("정지 → 걸음 0 · 프레임 루프 멈춤 · 이어하기 → 3-2-1 · 그만하기 → 로비")
    func pauseAndResume() {
        let (m, storage) = scpModel("pause")
        m.start(.easy)
        m.advance(nanoseconds: 2_000_000_000)
        #expect(m.phase == .playing && m.runsFrameLoop && m.holdsActivity)
        m.setButton(.left, pressed: true)
        m.pause()
        #expect(m.phase == .paused && !m.runsFrameLoop)
        let frozen = m.run
        #expect(m.advance(nanoseconds: 3_000_000_000) == 0 && m.run == frozen, "정지 중에 판이 흘렀다")
        m.resume()
        #expect(m.phase == .countdown && m.runsFrameLoop)
        m.quit()
        #expect(!m.isActive && m.run == nil)
        scpTearDown(storage)
    }

    /// 없으면: 결과가 뜨는 순간 화면을 두드리던 손가락이 [다시 하기]를 눌러 결과를 못 본다(RULES §2.7) · 골 햅틱이 골마다 안 울린다.
    @Test("한 판 끝까지: 결과 단추는 뜬 뒤 1초 잠금 · 골 햅틱 번호 = 골 수 · 다시 하기 = 같은 세기 새 판")
    func resultLockAndGoalSerial() {
        let (m, storage) = scpModel("result", seed: 20_261_207)
        let clock = SCBox<TimeInterval>(100)
        m.uptime = { clock.value }
        m.start(.easy)
        let step: Int64 = 1_000_000_000 / 30
        var frames = 0
        while m.phase != .finished, frames < 30 * 200 {
            // 단순 봇: 늘 오른쪽으로 달리며 찬다(쉬움은 골이 난다).
            m.setButton(.right, pressed: frames % 90 < 60)
            m.setButton(.left, pressed: frames % 90 >= 60)
            if frames % 7 == 0 { m.setButton(.kick, pressed: true) }
            if frames % 23 == 0 { m.setButton(.jump, pressed: true) }
            m.advance(nanoseconds: step)
            frames += 1
        }
        #expect(m.phase == .finished, "판이 안 끝났다")
        let run = m.run
        let goals = Int((run?.myGoals ?? 0) + (run?.theirGoals ?? 0))
        #expect(goals > 0, "골이 하나도 안 났다 — 시험 봇")
        #expect(m.goalSerial == goals, "골 햅틱 번호 \(m.goalSerial) · 골 \(goals)")
        #expect(!m.acceptsResultButton && !m.again(), "뜬 직후 [다시 하기]가 먹었다")
        clock.value += 0.5
        #expect(!m.toLobby(), "0.5초에 [로비로]가 먹었다")
        clock.value += 0.55
        #expect(m.acceptsResultButton)
        #expect(m.again())
        #expect(m.phase == .playing && m.run?.level == .easy && m.run?.stage == .playing)
        scpTearDown(storage)
    }

    /// 없으면: 그룹이 막아 둔 게임을 연습 입구가 연다.
    @Test("잠금 까닭이 있으면 연습이 안 선다 · 없으면 선다")
    func lockedPracticeDoesNotStart() {
        let (m, storage) = scpModel("lock")
        m.lockReason = { "소마 그룹이 막아 둔 게임이에요" }
        m.start(.normal)
        #expect(m.run == nil)
        m.lockReason = { nil }
        m.start(.normal)
        #expect(m.run != nil)
        scpTearDown(storage)
    }

    /// 없으면: 폰 그림이 큰 폰에서 흐리다(@3x 크기를 맥 pt 로 셈) · 잘못 올린 그림(비율이 다른 파일)이 판을 덮는다 · 지운 그림이 캐시에 남는다.
    @Test("그림: @3x 필요 px(가장 넓은 폰 398pt) · 비율 12% · 받음 200 → 갈아 끼움 · 404 / 400 not_found → 벡터 · 500 → 그대로")
    func artDownloadRules() throws {
        typealias K = GamesSoccerArt.Kind
        #expect(K.skyDusk.neededPixels3x.width == 1194 && K.skyDusk.neededPixels3x.height == 1235 && K.ball.neededPixels3x.width == 70)
        #expect(K.goal.neededPixels3x.width == 138 && K.goal.neededPixels3x.height == 325 && K.goalBurst.neededPixels3x.width == 884)
        #expect(K.skyDusk.fileName == "bg_prac_normal@3x.png")
        #expect(GamesSoccerArt.isAcceptable(pixelWidth: 730, pixelHeight: 755, kind: .skyMorning))
        #expect(!GamesSoccerArt.isAcceptable(pixelWidth: 730, pixelHeight: 500, kind: .skyMorning), "비율이 다른 그림을 받았다")
        #expect(!GamesSoccerArt.isAcceptable(pixelWidth: 8, pixelHeight: 8, kind: .ball))

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("soccer-art-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let art = GamesSoccerArt(cacheDirectory: dir, readsCache: true, usesNetwork: false)
        #expect(art.image(.ball) == nil, "★ 기준선: 받기 전인데 그림이 있다")
        let before = art.revision.count
        #expect(art.absorb(kind: .ball, status: 200, data: scpPNG(width: 96, height: 96), etag: "\"e1\"") == .replace)
        #expect(art.image(.ball)?.width == 96 && art.revision.count == before + 1)
        #expect(art.conditionalRequest(.ball, projectURL: URL(string: "https://p.invalid")!).value(forHTTPHeaderField: "If-None-Match") == "\"e1\"")
        #expect(art.absorb(kind: .ball, status: 200, data: scpPNG(width: 96, height: 40)) == .keep, "비율이 다른 그림을 갈아 끼웠다")
        #expect(art.image(.ball)?.width == 96)
        #expect(art.absorb(kind: .ball, status: 500, data: Data()) == .keep)
        #expect(art.image(.ball) != nil)
        #expect(art.absorb(kind: .ball, status: 400, data: Data(#"{"statusCode":"404","error":"not_found"}"#.utf8)) == .revert)
        #expect(art.image(.ball) == nil, "없는 개체인데 옛 그림이 남았다")
        #expect(art.absorb(kind: .board, status: 200, data: scpPNG(width: 420, height: 117)) == .replace)
        #expect(art.absorb(kind: .board, status: 404, data: Data()) == .revert && art.image(.board) == nil)
        #expect(art.sprites(for: .dusk).ball == nil && art.sprites(for: .dusk).board == nil)
        #expect(GamesSoccerArt.remoteURL(.skyNight, projectURL: URL(string: "https://p.invalid")!).absoluteString
            == "https://p.invalid/storage/v1/object/public/game-art/bump_soccer/bg_prac_hard@3x.png")
        // 시험 · 데모는 받지 않는다.
        art.refreshIfNeeded(projectURL: URL(string: "https://p.invalid")!, isDemo: false)
        #expect(art.pendingRefresh == nil)
    }

    /// 없으면: SE(667pt)에서 단추 줄 · 아래 줄이 화면 밖으로 밀려 판 중에 스크롤해야 차기를 누른다(RULES §5.3 높이 예산).
    @Test("판 크기: 캔버스 = (폭 − 32) × 302/292 · SE 한 화면(상태 20 + 내비 44 + 몸통) ≤ 667 · 큰 폰 398 × 412")
    func layoutBudget() {
        let se = GamesSoccerLayout.canvasSize(screenWidth: 375)
        #expect(se.width == 343 && se.height == 355)
        let big = GamesSoccerLayout.canvasSize(screenWidth: 430)
        #expect(big.width == 398 && big.height == 412)
        let seTotal = 20 + 44 + GamesSoccerLayout.columnHeight(screenWidth: 375)
        #expect(seTotal <= 667, "SE 에 안 들어간다 — \(seTotal)")
        #expect(GamesSoccerLayout.columnHeight(screenWidth: 375) == 537)
    }

    @Test("글: 하는 법에 앱 내림 15초 줄 · 판돈 0 이면 아래 줄 없음 · 기기 글자 · 받은 신청 줄")
    func texts() {
        #expect(GamesSoccerText.howTo.contains { $0.contains("15초") })
        #expect(GamesSoccerText.stakeFooter(0) == nil && GamesSoccerText.stakeFooter(5) == "판돈 5 · 이기면 +5")
        #expect(GamesSoccerText.rematch(stake: 0) == BumpSoccerDuelText.rematch && GamesSoccerText.rematch(stake: 3) == "같은 판돈으로 다시 신청")
        #expect(GamesSoccerText.device("IOS") == "아이폰" && GamesSoccerText.device("android") == "안드로이드" && GamesSoccerText.device(nil) == nil)
        #expect(GamesSoccerText.nameWithDevice("두부", platform: nil) == "두부")
        #expect(GamesSoccerText.inviteLine(stake: 0, secondsLeft: 42) == "판돈 없이 · 42초"
            || GamesSoccerText.inviteLine(stake: 0, secondsLeft: 42) == "\(BumpSoccerDuelText.noStake) · 42초")
        #expect(GamesSoccerText.inviteLine(stake: 5, secondsLeft: -3) == "판돈 5루비 · 0초")
        #expect(GamesSoccerText.cpuLine(.hard) == "\(BumpSoccerPracticeText.cpuCaption) · \(BumpSoccerNoticeText.levelName(.hard))")
    }

    /// 소스 계약(주석 걷고): 기권 확인은 불투명 시트(`.confirmationDialog` 금지 — iOS 26 말풍선이 단추를 가린 선례) · 판 중 뒤로 숨김 ·
    /// 1:1 대기방 칸 · 게임 탭 카드는 막지 않음(연습은 다른 판이 흘러도 된다).
    @Test("소스 계약: 기권 시트 불투명 · confirmationDialog 없음 · 판 중 뒤로 숨김 · 탭 카드 blockedBy nil")
    func sourceContract() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func code(_ path: String) throws -> String {
            let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            return text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
                guard let r = line.range(of: "//") else { return line }
                return line[..<r.lowerBound]
            }.joined(separator: "\n")
        }
        let screen = try code("Sources/CheckMobileKit/Games/GamesSoccerScreen.swift")
        #expect(!screen.contains(".confirmationDialog"))
        #expect(screen.contains(".presentationBackground(MobileTheme.background)"))
        #expect(screen.contains(".navigationBarBackButtonHidden(live)"))
        #expect(screen.contains(".hidesTabBar(for: .miniGamePlay)"))
        #expect(screen.contains("GamesDuelRoomsSection(store: store.context.duelRooms, game: .bumpSoccer"))
        let tab = try code("Sources/CheckMobileKit/Games/GamesTab.swift")
        // 1.0.25 합치기: 다른 판 바쁨으로는 막지 않고(blockedBy nil), 그룹 게임 잠그기만 카드에 자물쇠를 건다(스위치 꺼짐이면 nil — 지금과 같다).
        // 〔새 디자인 1단계〕 카드 → 게임 고르기 칸(GAMES-HUB §7-3): 바쁨으로 막지 않고(block nil) 그룹 잠그기만 칸에 건다(`duelTile` 이 `duelGroupLock(game)`).
        let hub = try code("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
        #expect(hub.contains("duelTile(e, .bumpSoccer, .bumpSoccer, block: nil,") && hub.contains("let lock = duelGroupLock(game)"))
        #expect(tab.contains("case .bumpSoccer:") && tab.contains("GamesSoccerScreen(store: store)"))
        // 12-07 검토: 기권 단추는 코어 `canResign` 하나로 선다(내 final 뒤에는 단추가 없다 — 계약 §6-9). 꺼진 채 보이는 단추 금지.
        #expect(screen.contains("if duel.canResign {"), "기권 단추가 canResign 으로 서지 않는다")
        #expect(!screen.contains("!duel.canResign"), "기권 단추가 꺼진 채 보인다(계약 §6-9 '기권 단추 없음')")
        // 연습 결과 사유도 엔진 규칙에서(12-07 K5 — 연습 규칙이 지금 본판과 같아 글로는 못 가른다: 인자를 잰다).
        let painter = try code("Sources/CheckMobileKit/Games/GamesSoccerPainter.swift")
        #expect(painter.contains("rules: game.rules)"), "연습 끝 사유가 엔진 규칙을 안 읽는다")
    }

    /// 12-07 검토(K5 · RULES §2.13 · §5.4): 폰 1:1 결과 카드도 맥과 같은 값을 읽는다.
    /// 없으면: 판 행 규칙이 바뀌어도 '60초 끝' · '먼저 5골' 거짓 · 준비 안 함으로 끝난 판에 '0 : 0' · 다시 켠 '—' 판정이 맥과 갈림.
    @Test("1:1 결과 카드: 판 행 규칙 숫자 · 준비 안 함 · 느린 연결은 점수 줄 숨김 · '—' 는 코어 값 (기준선: 규칙 없으면 60초 · 골 끝은 점수 보임 · 시작 전 다른 기기 판은 '—' 아님)")
    func duelResultCardFollowsTheMatchRow() {
        let wire = BumpSoccerDuelRules(tickHz: 120, liveTicks: 240, goldenTicks: 600, winGoals: 3, introTicks: 60, goldenReset: true,
                                       capSeconds: 180)
        let store = BumpSoccerDuelStore()
        var m = BumpSoccerDuelMatch(id: "00000000-0000-4000-8000-00000000c0de")
        m.rules = wire
        m.isFinished = true
        m.outcome = .win
        m.endReason = .time
        m.goalsL = 1
        m.goalsR = 0
        m.seat = .left
        store.match = m
        func card() -> GamesSoccerScene.Result? { GamesSoccerMatchModel.duelScene(store: store, now: 0).result }
        #expect(card()?.reason == "2초 끝 — 골이 더 많아요", "1:1 결과가 판 행 규칙을 안 읽는다 — \(card()?.reason ?? "-")")
        m.endReason = .goals
        store.match = m
        #expect(card()?.reason == "먼저 3골을 넣었어요", "\(card()?.reason ?? "-")")
        // ★ 기준선: 판 행 규칙이 없으면 본판 값.
        m.rules = nil
        m.endReason = .time
        store.match = m
        #expect(card()?.reason == "60초 끝 — 골이 더 많아요")

        // 판이 열리지 않은 끝은 점수 줄을 숨긴다 · ★ 기준선: 판을 둔 끝은 보인다.
        for reason in BumpSoccerEndReason.allCases {
            m.endReason = reason
            m.outcome = reason == .noShow ? .win : .loss
            store.match = m
            let hides = reason == .noShow || reason == .slowLink
            #expect(card()?.hidesScore == hides, "\(reason.rawValue): 점수 줄 숨김 \(card()?.hidesScore ?? false) ≠ \(hides)")
        }

        // 다시 켬 — 판 상태 없이 내 final 이 서버에 있다 → '—'(코어 `scoreUnknown` 과 같은 값).
        m.isFinished = false
        m.outcome = nil
        m.endReason = nil
        m.meFinalSent = true
        store.match = m
        var scene = GamesSoccerMatchModel.duelScene(store: store, now: 0)
        #expect(store.scoreUnknown && scene.scoreUnknown && scene.clockText == BumpSoccerDuelText.unknownScore)
        #expect(!store.canResign)
        // 다른 기기가 두는 판(12-08 · 맥 5dbb33d8 · 4fc44ba5 코어 판정 — 폰이 따로 셈하면 여기서 갈린다): 시작 전이면 숫자(★ 기준선),
        // 시작했으면 이 기기는 점수를 모른다 → '—'.
        m.meFinalSent = false
        m.otherDevice = true
        store.match = m
        scene = GamesSoccerMatchModel.duelScene(store: store, now: 0)
        #expect(!store.scoreUnknown && !scene.scoreUnknown, "시작 전 다른 기기 판에 '—'")
        m.startAtServerMs = 1_000
        store.match = m
        scene = GamesSoccerMatchModel.duelScene(store: store, now: 0)
        #expect(store.scoreUnknown && scene.scoreUnknown && scene.clockText == BumpSoccerDuelText.unknownScore,
                "시작한 다른 기기 판이 점수를 안다고 한다")
        // ★ 기준선: final 전 · 시작 전에는 숫자.
        m.otherDevice = false
        m.startAtServerMs = nil
        store.match = m
        scene = GamesSoccerMatchModel.duelScene(store: store, now: 0)
        #expect(!scene.scoreUnknown && scene.clockText != BumpSoccerDuelText.unknownScore && store.canResign)
    }

    /// 12-07 검토: 로비 맨 위에 규칙 한 줄(`tagline`)이 있다 — 하는 법에 같은 글을 또 쓰면 한 화면에 두 번(K5 '같은 글 반복 금지').
    @Test("하는 법에 로비 머리 규칙 줄이 다시 없다 · 하는 법 줄끼리도 겹치지 않는다")
    func howToDoesNotRepeatTheTagline() {
        #expect(!GamesSoccerText.howTo.contains(BumpSoccerDuelText.tagline), "하는 법이 로비 머리 규칙 줄을 되풀이한다")
        #expect(Set(GamesSoccerText.howTo).count == GamesSoccerText.howTo.count)
        #expect(GamesSoccerText.howTo.count >= 3, "★ 기준선: 하는 법이 비었다")
    }

    /// 12-07 검토: 서버 일일 미션 `daily_bump_soccer`(계약 §10 sort 140)는 폰 '나' 화면에도 내려온다. 표에 없으면 기본 별 — 맥 · 폰 카드와 다른 그림.
    @Test("일일 미션 박치기 축구 줄: 별이 아니라 게임 카드 기호 · 다른 게임 줄 기호와 안 겹침 · 실재하는 이름 (기준선: 모르는 게임은 별)")
    func missionIconIsTheEntrySymbol() {
        let icon = MeText.dailyMissionIcon(game: "bump_soccer")
        #expect(icon == GamesSoccerText.entrySymbol, "\(icon)")
        #expect(icon != MeText.missionFallbackIcon)
        #expect(MeText.dailyMissionIcon(game: "bump_soccer_duel") == MeText.missionFallbackIcon, "★ 기준선: 접두로 접힌다")
        let others = ["timing_bar", "flappy", "tetris", "gomoku", "chess", "tetris_duel", "rummy", "reversi", "mahjong", "crossy_duel", "alkkagi"]
            .map { MeText.dailyMissionIcon(game: $0) }
        #expect(!others.contains(icon), "다른 게임 줄과 같은 기호: \(others)")
        // 서버 detail 이 '' 라 보조 문장 표에는 아직 없다(계약 §1 — 출시 때 정함).
        #expect(MeText.dailyMissionCaption(game: "bump_soccer", detail: "") == "")
        #if canImport(AppKit)
        #expect(NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil, "없는 SF Symbol: \(icon)")
        #endif
    }
}
