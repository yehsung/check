import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// v0.3.38 테트리스 **배선** — 규칙 엔진(V0338TetrisRulesTests)과 서버(V0338TetrisMigrationTests) 사이를 잇는 자리의 계약.
//
// 이 파일이 지키는 것은 규칙이 아니라 **짝이 맞는가**다. 이 저장소가 같은 자리에서 여러 번 데였다:
//   · 클라 상한이 서버·엔진과 어긋나면 업로드 게이트가 최고 기록을 **조용히 버린다**(클램프가 아니라 버린다).
//   · SF Symbol 이름이 틀리면 런타임에 경고 없이 **빈 칸**이 된다.
//   · 폰 목록에서 빼는 것을 잊으면 조작이 없는 게임이 폰에 열려 "눌러도 아무 일이 없는 화면"이 된다.
//   · 소스 계약 테스트가 읽는 파일 목록에서 빠지면 부정 단언이 **조용히 초록**이 된다(CheckCoreSourceLayout 머리 주석).
//
// 주석을 걷어낸 뒤 검사한다(하우스 규칙) — 안 그러면 "왜 이 값인가"를 적어 둔 설명이 검사 어휘를 품고 있어,
// 설명을 지워야만 초록이 되는 테스트가 된다.

// MARK: - 소스 읽기

private let v0338Root: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()   // Tests/checkTests
    .deletingLastPathComponent()   // Tests
    .deletingLastPathComponent()   // 저장소 루트

/// 주석(줄·블록)을 걷어낸다. 문자열 리터럴 안의 `//` 는 보존한다.
private func v0338Stripped(_ source: String) -> String {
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
            if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inString = false }
        } else if c == "/", next == "/" {
            inLine = true
            index = nextIndex
        } else if c == "/", next == "*" {
            inBlock = true
            index = nextIndex
        } else {
            if c == "\"" { inString = true }
            out.append(c)
        }
        index = source.index(after: index)
    }
    return out
}

/// **폴더 훑기 도우미로** 읽는다 — `Sources/check` 를 물으면 `Sources/CheckCore` 도 합쳐 준다(CheckCoreSourceLayout).
/// 코어 파일을 글자 그대로의 경로로 읽지 않는 것이 요점이다: 훑기가 코어를 안 보면 여기서도 못 읽어야 한다.
private func v0338SweptSources() throws -> [String: String] {
    let macDirectory = v0338Root.appendingPathComponent("Sources/check", isDirectory: true)
    var out: [String: String] = [:]
    for name in try FileManager.default.checkSourcesContentsOfDirectory(atPath: macDirectory.path)
    where name.hasSuffix(".swift") {
        out[name] = try String(contentsOf: macDirectory.appendingCheckSourcePath(name), encoding: .utf8)
    }
    return out
}

private func v0338MobileSource(_ relative: String) throws -> String {
    v0338Stripped(try String(contentsOf: v0338Root.appendingPathComponent(relative), encoding: .utf8))
}

// MARK: - 상한 세 값이 하나다

@Test("테트리스 점수 상한: 엔진·클라 종류·서버 마이그레이션이 **같은 값**이다(1억)")
func tetrisScoreCapIsOneNumberInThreePlaces() throws {
    // ① 엔진 클램프 = ② 업로드 게이트. 어긋나면 만점 판이 화면에도 순위표에도 안 남고 사라진다
    //    (`guard score <= kind.maxScore else { return }` — 클램프가 아니라 버린다).
    #expect(MiniGameKind.tetris.maxScore == TetrisGame.maxScore,
            "엔진 상한 \(TetrisGame.maxScore) 과 종류 상한 \(MiniGameKind.tetris.maxScore) 이 다르다 — 만점 판이 조용히 버려진다")
    #expect(MiniGameKind.tetris.maxScore == 100_000_000, "확정 값은 1억이다")

    // ③ 서버. 표 CHECK 와 게임별 캡 함수 둘 다 같은 숫자여야 한다 — 하나만 넓히면 다른 하나가 23514 로 거절한다.
    let migration = try String(
        contentsOf: v0338Root.appendingPathComponent("supabase/migrations/20260923140000_minigame_tetris.sql"),
        encoding: .utf8)
    // 정렬 공백은 사람이 언제든 손대는 자리라 **공백을 접고** 본다(맞춰 놓은 칸 때문에 빨개지면 아무도 안 읽는다).
    let flattened = migration.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    #expect(flattened.contains("best_score <= 100000000"), "표 상한이 1억이 아니다")
    #expect(flattened.contains("when 'tetris' then 100000000"), "minigame_score_cap('tetris') 가 1억이 아니다")

    // 기존 두 게임의 상한은 **움직이지 않았다**(넓히기만 하는 변경이다).
    #expect(MiniGameKind.timingBar.maxScore == 1000)
    #expect(MiniGameKind.flappy.maxScore == 999)
}

// MARK: - 종류 열거

@Test("MiniGameKind: tetris 가 맨 뒤에 붙고 rawValue 는 서버 어휘 그대로 · 기존 둘의 자리와 값이 그대로다")
func tetrisIsAppendedWithoutMovingTheOthers() {
    // v0.3.67: 넷째 `crossy`(길건너 아잉이)가 **그 뒤에** 붙었다 — 앞 셋의 자리는 그대로다(V0367CrossyTests 가 넷째를 잰다).
    // 2026-12-06: 다섯째 `hill`(아잉 언덕 드라이브)이 또 **그 뒤에** 붙었다 — 뜻은 같다(앞 넷의 자리 · 값은 안 움직인다).
    // 2026-12-07: 여섯째 `tank`(아잉 탱크)가 또 **그 뒤에** 붙었다 — 뜻은 같다(앞 넷의 자리 · 값은 안 움직인다).
    #expect(MiniGameKind.allCases == [.timingBar, .flappy, .tetris, .crossy, .hill, .tank],
            "순서가 곧 화면 순서다 — 사이에 끼우면 기존 두 게임의 자리가 밀린다")
    #expect(MiniGameKind.allCases.map(\.rawValue) == ["timing_bar", "flappy", "tetris", "crossy", "hill", "tank"],
            "rawValue 는 서버 표 game 칸의 값이다(저장된 선택 복원도 이 글자를 쓴다)")
    // 저장된 값 복원 — 폰에서 안 보이는 것과 값을 모르는 것은 다르다(모르면 옛 선택이 조용히 접힌다).
    #expect(MiniGameKind(rawValue: "tetris") == .tetris)

    #expect(MiniGameKind.timingBar.title == "타이밍 바")
    #expect(MiniGameKind.flappy.title == "플래피 아잉")
    #expect(MiniGameKind.tetris.title == "테트리스")
    #expect(MiniGameKind.timingBar.howToPlay == "움직이는 마커가 밝은 구간에 들어올 때 멈춰 · 10라운드")
    #expect(MiniGameKind.flappy.howToPlay == "눌러서 점프 · 기둥 사이를 지나갈수록 +1")
    #expect(MiniGameKind.tetris.howToPlay == "줄을 채워 지워 · 쌓여서 꼭대기에 닿으면 끝")
}

@Test("아이콘: 세 개 다 **실재하는** SF Symbol 이고 서로 다르다 · 오목 입구와 겹치지 않는다")
func everyKindIconIsARealSymbol() throws {
    for kind in MiniGameKind.allCases {
        #expect(NSImage(systemSymbolName: kind.icon, accessibilityDescription: nil) != nil,
                "\(kind.rawValue) 의 아이콘 '\(kind.icon)' 이 없는 이름이다 — 런타임에 경고 없이 빈 칸이 된다")
    }
    #expect(Set(MiniGameKind.allCases.map(\.icon)).count == MiniGameKind.allCases.count, "아이콘이 겹친다")
    #expect(MiniGameKind.tetris.icon == "square.grid.2x2.fill")

    // 오목 입구 아이콘과 겹치면 같은 창 안에서 두 게임이 같은 기호가 된다.
    let panel = v0338Stripped(try #require(try v0338SweptSources()["MiniGamePanel.swift"]))
    #expect(panel.contains("circle.grid.3x3.fill"), "오목 입구 아이콘이 사라졌다 — 이 비교의 전제가 없어졌다")
    #expect(MiniGameKind.tetris.icon != "circle.grid.3x3.fill")
}

// MARK: - 조작 안내는 게임별이다

@Test("controlHint: 기존 두 게임 문구는 글자 그대로 그대로고, 테트리스만 다르다")
func controlHintIsPerGame() {
    #expect(MiniGameKind.timingBar.controlHint == "클릭 또는 스페이스")
    #expect(MiniGameKind.flappy.controlHint == "클릭 또는 스페이스")
    #expect(MiniGameKind.controlHint == "클릭 또는 스페이스", "두 잎 뷰가 쓰는 정적 문구가 바뀌었다")
    #expect(MiniGameKind.tetris.controlHint != MiniGameKind.controlHint,
            "테트리스에 '클릭 또는 스페이스'가 나가면 거짓 안내다")
    for key in ["←", "→", "↑", "↓", "스페이스", "C"] {
        #expect(MiniGameKind.tetris.controlHint.contains(key), "테트리스 조작 안내에 \(key) 가 없다")
    }
}

@Test("정적 MiniGameKind.controlHint 는 기존 두 잎 뷰 안에서만 쓴다 — 나머지는 kind.controlHint 다")
func staticControlHintStaysInsideTheTwoLeafViews() throws {
    // 정적 멤버는 "클릭 또는 스페이스"를 게임과 무관하게 돌려준다. 새 자리에서 그걸 부르면 테트리스 화면에
    // 잘못된 안내가 **경고 없이** 나간다. 허용은 그 문구가 실제로 맞는 두 파일뿐이다.
    // 허용을 **파일 이름이 아니라 내용**으로 가른다: 그 문구가 참인 자리는 "한 게임만 아는 잎 뷰"뿐이고,
    // 그런 파일은 자기 게임의 아이콘도 함께 쓴다(`MiniGameKind.timingBar.icon` · `MiniGameKind.flappy.icon`).
    // 이름 목록으로 두지 않는 까닭: 이 두 파일은 쪼갠 파일이라 이름을 리터럴로 적으면 반쪽 읽기 스캐너
    // (CheckCoreSourceLayoutTests)가 그것을 반쪽 읽기로 본다.
    var offenders: [String] = []
    var leaves: [String] = []
    for (name, raw) in try v0338SweptSources() {
        let code = v0338Stripped(raw)
        guard code.contains("MiniGameKind.controlHint") else { continue }
        if code.contains("MiniGameKind.timingBar.icon") || code.contains("MiniGameKind.flappy.icon") {
            leaves.append(name)
            continue
        }
        offenders.append(name)
    }
    #expect(offenders.isEmpty, "정적 조작 안내를 쓰는 자리: \(offenders.sorted()) — kind.controlHint 로 바꿔라")
    // ★ 기준선이 실제로 다르다: 스캐너가 아무 파일도 못 읽어 "위반 없음"이 헛돌지 않게, 허용된 잎 뷰 **둘**을 찾았는지 본다.
    #expect(leaves.count == 2, "정적 조작 안내를 쓰는 잎 뷰를 \(leaves.count)개 찾았다(기대 2) — 훑기가 헛돈다")

    // ★ 기준선이 실제로 다르다: 허용된 자리에 정말 그 호출이 있는지 확인한다(검사가 헛돌지 않게).
    let flappy = v0338Stripped(try CheckCoreSourceLayout.joinedSplitSource("MiniGameFlappy.swift"))
    #expect(flappy.contains("MiniGameKind.controlHint"), "플래피 잎 뷰가 그 자리를 잃었다 — 이 검사가 헛돈다")

    // 맥 하단 스트립은 **고른 게임의** 안내를 그린다(예전에는 정적 하나였다).
    let panel = v0338Stripped(try #require(try v0338SweptSources()["MiniGamePanel.swift"]))
    #expect(panel.contains("store.miniGameKind.controlHint"),
            "하단 스트립이 게임별 안내를 안 쓴다 — 테트리스 판에서 '클릭 또는 스페이스'가 나간다")
}

// MARK: - 플랫폼별 가용 목록

@Test("macCases 는 전부 · phoneCases 는 둘과 별개로 산다 — allCases 는 저장·복원용으로 남는다")
func platformCaseListsAreSplit() {
    #expect(MiniGameKind.macCases == MiniGameKind.allCases)
    // 2026-09-23 노출 플립으로 폰도 셋이 됐고, 폰 1.0.15 에서 길건너까지 넷이 됐다(그 사이 0.3.67~0.3.68 동안
    // 넷째는 맥에만 있었다). **지금 둘이 같다고 해서 합치지 마라** — 이 목록이 갈려 있는 것 자체가 장치다:
    // 다섯째 게임도 맥에 먼저 들어오고 폰 조작이 붙을 때까지 여기서 막힌다.
    // 다섯째(언덕 드라이브)가 정확히 그 길을 밟았다: 맥 0.4.x 먼저 → 폰 1.0.24 후보(가지 ios-hill-1206)에서 페달과 같이 열림.
    // 여섯째(아잉 탱크)도 같은 길이다: 맥 먼저 → 폰 1.0.25 에서 조작 띠와 같이 열림.
    #expect(MiniGameKind.phoneCases == [.timingBar, .flappy, .tetris, .crossy, .hill, .tank])
    #expect(Set(MiniGameKind.phoneCases).isSubset(of: Set(MiniGameKind.allCases)))
    // 딥링크(`AingRoute.MiniGame`)를 같이 넓혔는지는 **여기서 못 잰다** — `checkTests` 는 `check`·`CheckCore` 만
    // 의존하고 `AingRoute` 는 `CheckMobileShared` 에 있다(Package.swift). 그 짝은 폰 타깃이 잰다:
    // `GamesTetrisWiringTests.theFlipIsOpen` 이 딥링크 문자열부터 화면 목적지까지 실제로 통과시켜 본다.
}

@Test("폰 화면은 allCases 를 돌지 않는다 — 타일 · 순위 칩 · 허브 요약 전부 phoneCases 다")
func phoneScreensIterateThePhoneList() throws {
    // `allCases` 를 도는 폰 자리가 하나라도 남으면 테트리스 타일·칩이 **그 자리에서만** 보인다(조작 없는 화면이 열린다).
    let files = [
        "Sources/CheckMobileKit/Games/GamesTab.swift",
        "Sources/CheckMobileKit/Games/GamesHubTiles.swift",
        "Sources/CheckMobileKit/Games/GamesMiniGameHub.swift",
        "Sources/CheckMobileKit/Rankings/RankingsBoardSections.swift",
    ]
    for file in files {
        let code = try v0338MobileSource(file)
        #expect(!code.contains("MiniGameKind.allCases"),
                "\(file) 가 아직 allCases 를 돈다 — phoneCases 로 바꿔라")
        #expect(code.contains("MiniGameKind.phoneCases"), "\(file) 가 phoneCases 를 안 쓴다")
    }

    // ★ 기준선: 폰 게임 고르기가 실제로 그 목록을 돈다 — 1.0.25(새 디자인 1단계 d3856518)부터 타일 · 요약은
    //   `GamesHubTiles`(칸 기록 유무) · `GamesMiniGameHub`(첫 화면 오늘 순위 · 새로고침)로 옮겨 갔고 탭은 새로고침 한 자리다.
    let tab = try v0338MobileSource("Sources/CheckMobileKit/Games/GamesTab.swift")
    let tiles = try v0338MobileSource("Sources/CheckMobileKit/Games/GamesHubTiles.swift")
    let hub = try v0338MobileSource("Sources/CheckMobileKit/Games/GamesMiniGameHub.swift")
    let sites = [tab, tiles, hub].map { $0.components(separatedBy: "MiniGameKind.phoneCases").count - 1 }.reduce(0, +)
    #expect(sites >= 4, "게임 고르기가 phoneCases 를 도는 자리가 모자란다(탭 새로고침 · 칸 기록 · 허브 오늘 순위 둘)")
}

// MARK: - 입력은 더하는 방향으로만 넓혔다

@Test("MiniGameInput: 기존 actionCount 경로가 한 글자도 안 바뀌고, 새 칸은 전부 기본값이다")
func inputWidenedWithoutTouchingTheOldPath() {
    // 기존 두 게임의 잎 뷰가 짓는 모양 그대로 — 컴파일되고 값도 같다.
    #expect(MiniGameInput() == MiniGameInput(actionCount: 0))
    #expect(MiniGameInput(actionCount: 7).actionCount == 7)

    let fresh = MiniGameInput()
    #expect(!fresh.moveLeftHeld && !fresh.moveRightHeld && !fresh.softDropHeld)
    #expect(fresh.rotateClockwiseCount == 0 && fresh.rotateCounterClockwiseCount == 0 && fresh.holdCount == 0)

    // 새 칸은 Equatable 에 실제로 들어간다 — 안 들어가면 화면의 onChange 가 키 눌림을 못 본다.
    var moved = MiniGameInput()
    moved.moveLeftHeld = true
    #expect(moved != fresh, "moveLeftHeld 가 Equatable 밖이다 — 뷰가 키 눌림을 못 본다")
    var held = MiniGameInput()
    held.softDropHeld = true
    #expect(held != fresh)
    var rotated = MiniGameInput()
    rotated.rotateClockwiseCount = 1
    #expect(rotated != fresh)
    var counter = MiniGameInput()
    counter.rotateCounterClockwiseCount = 1
    #expect(counter != fresh && counter != rotated, "두 회전 방향이 한 칸으로 접혔다")
    var holding = MiniGameInput()
    holding.holdCount = 1
    #expect(holding != fresh)
}

// MARK: - 무대

@Test("테트리스 무대 경계는 **advance**(조각+줄) 0·30·110·290·650 — 기존 두 게임의 경계는 그대로다")
func tetrisStageThresholdsFollowTheSpec() {
    #expect(MiniGameStage.tetrisThresholds == [0, 30, 110, 290, 650])
    // 기존 값이 흔들리지 않았다(무대는 세 게임이 한 벌이다).
    #expect(MiniGameStage.flappyThresholds == [0, 6, 13, 22, 34])

    for (advance, id) in [(-5, 0), (0, 0), (29, 0), (30, 1), (109, 1), (110, 2), (289, 2), (290, 3), (649, 3), (650, 4), (100_000, 4)] {
        #expect(MiniGameStage.forTetrisAdvance(advance).id == id,
                "advance \(advance) → 무대 \(MiniGameStage.forTetrisAdvance(advance).id) (기대 \(id))")
    }
    // 경계마다 정확히 그 값에서 바뀐다(하나 어긋나면 사용자가 보는 순간이 달라진다).
    for (index, threshold) in MiniGameStage.tetrisThresholds.enumerated() where threshold > 0 {
        #expect(MiniGameStage.forTetrisAdvance(threshold - 1).id == index - 1)
        #expect(MiniGameStage.forTetrisAdvance(threshold).id == index)
    }
    // 단조 — advance 가 늘었는데 무대가 되돌아가면 안 된다.
    var previous = 0
    for advance in 0...800 {
        let id = MiniGameStage.forTetrisAdvance(advance).id
        #expect(id >= previous, "advance \(advance) 에서 무대가 되돌아갔다")
        previous = id
    }
}

@Test("무대 경계는 레벨 경계와 절대 겹치지 않는다 — 배경이 난이도 예고가 되면 안 된다")
func stageBoundariesNeverCoincideWithLevelBoundaries() {
    // 레벨이 바뀌는 advance 를 전수로 모은다(경계를 산식으로 다시 쓰지 않는다 — 구현에게 물어본다).
    var levelBoundaries = Set<Int>()
    var previous = TetrisGame.level(forAdvance: 0)
    for advance in 1...1200 {
        let level = TetrisGame.level(forAdvance: advance)
        if level != previous { levelBoundaries.insert(advance) }
        previous = level
    }
    #expect(levelBoundaries.count > 20, "레벨이 안 오른다 — 이 검사의 전제가 없어졌다")

    for threshold in MiniGameStage.tetrisThresholds where threshold > 0 {
        #expect(!levelBoundaries.contains(threshold),
                "무대 경계 \(threshold) 가 레벨 경계와 겹친다 — 배경이 '이제 어려워진다'를 예고한다")
    }
}

@Test("줄을 한 줄도 못 지워도 무대는 바뀐다 — 무대 축이 advance 인 이유")
func stageChangesEvenWhenNoLineIsEverCleared() {
    // 줄 0, 조각만 30개 고정한 사람. 줄 기준이었다면 영원히 새벽이다.
    #expect(MiniGameStage.forTetrisAdvance(0).id == 0)
    #expect(MiniGameStage.forTetrisAdvance(MiniGameStage.tetrisThresholds[1]).id == 1,
            "조각만 쌓는 판이 무대 전환을 한 번도 못 본다 — 무대가 줄에 걸려 있다")
}

// MARK: - 소스 계약 테스트가 TetrisGame.swift 를 실제로 읽는가

@Test("TetrisGame.swift 는 소스 계약 훑기에 등록돼 있다(코어 자리에서 읽힌다)")
func tetrisEngineIsReachableFromTheSourceSweep() throws {
    // 훑기가 코어를 안 보면 "이 파일에 X 가 없다"류 부정 단언이 테트리스 엔진의 위반을 **조용히 통과**시킨다.
    #expect(CheckCoreSourceLayout.directory(for: "TetrisGame.swift") == "Sources/CheckCore",
            "엔진 파일의 자리를 못 찾는다 — 이름이 바뀌었거나 파일이 옮겨졌다")
    let swept = try v0338SweptSources()
    #expect(swept["TetrisGame.swift"] != nil,
            "Sources/check 훑기에 TetrisGame.swift 가 안 들어온다 — 코어 합치기가 끊겼다")
}

@Test("맥 잎 뷰 ↔ 코어 배치는 쪼갠 파일 **한 쌍**으로 등록돼 있다(반쪽 읽기 금지)")
func theTetrisViewAndItsLayoutAreRegisteredAsOneSplitFile() throws {
    // v0.3.38 폰 단계에서 TetrisLayout·TetrisPalette 가 코어로 갔다. 짝을 등록하지 않으면 이름 하나로 읽는 자리가
    // **맥 조각만** 집어 "이 파일에 X 가 없다"류 부정 단언이 코어 조각의 위반을 조용히 통과시킨다.
    // (이전 단계에서는 여기가 `splitParts[…] == nil` 이었고, 잎 뷰가 생기는 순간 빨개지는 트립와이어였다.)
    let joined = v0338Stripped(try CheckCoreSourceLayout.joinedSplitSource("MiniGameTetris.swift"))
    // 맥 조각 — 잎 뷰와 굳은 키 그물은 화면 코드라 코어로 가지 않았다.
    #expect(joined.contains("struct TetrisGameView"), "맥 조각(잎 뷰)을 못 읽었다")
    #expect(joined.contains("enum TetrisKeyWatchdog"), "맥 조각(굳은 키 그물)을 못 읽었다")
    // 코어 조각 — 등록이 끊기면 joinedSplitSource 가 맥 파일 하나로 되돌아가 이 둘이 사라진다.
    #expect(joined.contains("package enum TetrisLayout"),
            "코어 조각을 못 읽었다 — CheckCoreSourceLayout.splitParts 등록이 끊겼다")
    #expect(joined.contains("package enum TetrisPalette"),
            "코어 조각을 못 읽었다 — CheckCoreSourceLayout.splitParts 등록이 끊겼다")
    // 배치 표는 **한 벌**이다. 맥 쪽에 다시 생기면 이어 읽은 소스에 두 번 나온다(두 벌이 되면 언젠가 갈린다).
    #expect(joined.components(separatedBy: "enum TetrisLayout {").count == 2,
            "배치 표가 두 벌이다 — 맥 파일에 다시 생겼다")
    #expect(joined.components(separatedBy: "enum TetrisPalette {").count == 2,
            "조각 색 표가 두 벌이다 — 맥 파일에 다시 생겼다")
}

@Test("테트리스 엔진은 벽시계·프레임 리터럴을 쓰지 않는다 — 훑기가 실제로 그 파일을 본다는 증거")
func tetrisEngineNeverReadsTheWallClock() throws {
    // 이 단언의 두 번째 임무: 위 등록이 살아 있는지 **행동으로** 보인다. 훑기에서 빠지면 아래 읽기가 nil 이라 빨개진다.
    let engine = v0338Stripped(try #require(try v0338SweptSources()["TetrisGame.swift"]))
    for forbidden in ["Date()", "Timer", "DispatchQueue", "CACurrentMediaTime", "1.0 / 60.0", "1.0/60.0"] {
        #expect(!engine.contains(forbidden),
                "TetrisGame 이 `\(forbidden)` 를 쓴다 — 시간은 뷰가 흘리는 dt 뿐이고 프레임 상한은 MiniGameFrameRate 한 곳에서만 나온다")
    }
    // ★ 기준선: 파일을 실제로 읽었다(빈 문자열이면 위 부정 단언이 전부 공허하다).
    #expect(engine.contains("package struct TetrisGame"), "엔진 소스를 못 읽었다 — 위 금지 검사가 헛돈다")
    #expect(engine.contains("maxGroundedSeconds"), "엔진 소스가 반쪽이다")
}

// MARK: - 맥 화면은 임시 자리이고, 다음 단계가 채운다

@Test("맥 패널: 세 칩을 그리고 테트리스 캔버스는 아직 비어 있다(화면 단계가 채운다)")
func macPanelWiresTheThirdChipAndLeavesTheCanvasEmpty() throws {
    let panel = v0338Stripped(try #require(try v0338SweptSources()["MiniGamePanel.swift"]))
    // 0.4.6.1: 맥 목록에서 내린 게임(언덕 드라이브 · 아잉 탱크)을 뺀 `macShownCases` 를 쓴다(`MacGamesTakedown`).
    #expect(panel.contains("MiniGameKind.macShownCases"), "맥 헤더가 맥 목록을 안 쓴다")
    #expect(!panel.contains("MiniGameKind.allCases"), "맥 헤더가 아직 allCases 를 돈다 — 플랫폼 목록으로 갈라라")
    // 기존 두 게임의 잎 뷰 배선은 그대로다.
    #expect(panel.contains("TimingBarGameView(host: host, input: input)"))
    #expect(panel.contains("FlappyGameView(host: host, input: input)"))
    // v0.3.38 화면 단계: 잎 뷰가 붙었다(그 전에는 `!panel.contains("TetrisGameView(")` 였고, 붙는 순간
    // 빨개져 "여기도 바꿔라"고 말했다 — 그 트립와이어가 제 일을 했다). 이제는 **붙어 있음**을 못 박는다.
    #expect(panel.contains("TetrisGameView(host: host, input: input)"),
            "테트리스 캔버스가 다시 빈 자리로 돌아갔다")
}

// MARK: - 라운드 토큰 재사용 나이는 게임별이다

// `WorkTimerStore` 는 MainActor 라 그 상수를 읽으려면 이 테스트도 MainActor 여야 한다.
@MainActor
@Test("토큰 재사용 나이 — 테트리스만 12분(판이 길다). 기존 두 게임의 20분은 안 움직인다")
func theRoundTokenReuseAgeIsPerGame() throws {
    #expect(MiniGameKind.tetris.roundTokenReuseSeconds == 12 * 60)
    #expect(MiniGameKind.timingBar.roundTokenReuseSeconds == 20 * 60, "기존 게임의 값이 움직였다")
    #expect(MiniGameKind.flappy.roundTokenReuseSeconds == 20 * 60, "기존 게임의 값이 움직였다")

    // 검산: 여유 = 서버 TTL(30분) − 재사용 나이 − 최장 판. 테트리스 시뮬 최장 판은 8.7분이다.
    let ttl: TimeInterval = 30 * 60
    let longestTetrisRound: TimeInterval = 8.7 * 60
    #expect(ttl - MiniGameKind.tetris.roundTokenReuseSeconds - longestTetrisRound > 8 * 60,
            "테트리스 여유가 8분 미만이다 — 늘어진 판이 통째로 token_expired 로 거절된다(클램프가 아니라 거절이다)")
    // ★ 기준선이 다르다: 20분 그대로였다면 여유가 1.3분뿐이라, 값을 가를 이유가 실제로 있었다.
    #expect(ttl - 20 * 60 - longestTetrisRound < 2 * 60,
            "20분이어도 여유가 넉넉하다 — 게임별로 가른 근거가 사라졌다")

    // 기존 두 상수는 **지우지 않았다**(옛 테스트가 그 이름을 읽는다). 값은 두 게임의 나이를 가리킨다.
    #expect(WorkTimerStore.miniGameTokenRefreshSeconds == MiniGameKind.flappy.roundTokenReuseSeconds)

    // 호출부 둘이 **게임별 표**를 읽는가. 하나라도 옛 상수를 읽으면 테트리스가 20분 토큰으로 판을 돈다.
    let mac = v0338Stripped(try #require(try v0338SweptSources()["WorkTimerStoreMiniGame.swift"]))
    #expect(mac.contains("Date().timeIntervalSince(issued) < kind.roundTokenReuseSeconds"),
            "맥 게이트가 게임별 나이를 안 읽는다")
    #expect(!mac.contains("timeIntervalSince(issued) < Self.miniGameTokenRefreshSeconds"),
            "맥 게이트에 옛 상수가 남아 있다")
    // 폰 게이트는 CheckMobileKit 이라 이 타깃이 링크하지 않는다 — 소스로 본다.
    let hub = try v0338MobileSource("Sources/CheckMobileKit/Games/GamesMiniGameHub.swift")
    #expect(hub.contains("timeIntervalSince(issued) < kind.roundTokenReuseSeconds"),
            "폰 게이트가 게임별 나이를 안 읽는다")
    #expect(!hub.contains("timeIntervalSince(issued) < Self.tokenRefreshSeconds"),
            "폰 게이트에 옛 상수가 남아 있다")
}
