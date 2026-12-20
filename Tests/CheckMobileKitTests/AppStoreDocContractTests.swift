import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// w16 제출 자료(`docs/appstore.md`) 검증이 찾은 결함의 수리 계약. 문서는 코드를 인용하므로 **문서의 결론이 코드 사실과
/// 어긋나면 빨개진다** — 애플의 정의 문구 자체는 외부 사실이라 여기서 못 재지만, 그 정의를 적용한 결론은
/// 코드 사실(환금 불가 재화의 판돈이 있다 · 자정 상품이 매일 있다)에서 따라 나오므로 그 **함의**를 묶는다.
///
/// - 모의 도박(Simulated Gambling): **문서의 답은 실제 ASC 값('아니오' · NONE)이다**(폰 1.0.17 갈래 4/4 에서 뒤집었다). 정의 글자만 보면 환금 불가
///   루비 판돈도 걸리지만, '예 · 드묾' 으로 낸 1.0 이 2026-09-19 개인 개발자 계정 자동 반려(지침 2.3.6)를 맞았고 2026-09-21 NONE 으로 고친 뒤
///   루비 1:1 넷(오목 · 체스 · 테트리스 · 큐브)이 통과했다. 이 계약이 예전에 '예' 를 정답으로 박아 두어, 문서를 믿고 설문을 고치면 자동 반려가
///   다시 나는 자리였다 — 이제는 답 칸이 '아니오(NONE)' 이고 근거 칸이 그 까닭(2.3.6 · 개인 개발자 · 자동 반려)을 말해야 초록이다.
/// - 경연(Contests) = "순위·보상을 두고 겨루는 행사"(실물 상품 조건 없음) → 매일 자정 상품이 있는 한 '예·잦음', 13+.
/// 출처: <https://developer.apple.com/help/app-store-connect/reference/age-ratings/> (2026-09-18 원문) · 반려 원문 요지는 문서 §3.
@Suite("w16 제출 자료 계약")
struct AppStoreDocContractTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func document(_ relative: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(relative), encoding: .utf8)
    }

    /// `heading` 으로 시작하는 절 — 다음 `##`/`###` 머리글 전까지.
    static func section(of doc: String, heading: String) throws -> String {
        let start = try #require(doc.range(of: heading), "절을 못 찾았다: \(heading)")
        let rest = doc[start.lowerBound...]
        let bodyStart = rest.firstIndex(of: "\n").map { rest.index(after: $0) } ?? rest.endIndex
        let body = rest[bodyStart...]
        let end = ["\n## ", "\n### "].compactMap { body.range(of: $0)?.lowerBound }.min() ?? body.endIndex
        return String(rest[..<end])
    }

    /// 마크다운 표에서 `needle` 이 든 첫 행의 칸들(양 끝 빈 칸 제거·trim).
    static func row(in section: String, containing needle: String) throws -> [String] {
        let line = try #require(section.split(separator: "\n").first { $0.contains(needle) }, "표 행을 못 찾았다: \(needle)")
        let cells = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        return Array(cells.dropFirst().dropLast())
    }

    /// `ios/project.yml` 의 빌드 설정 한 칸(`MARKETING_VERSION` 같은 정의 줄 — `$(...)` 참조 줄이 아니다).
    /// xcodegen 이 이 두 칸을 Info.plist 의 `CFBundleShortVersionString`·`CFBundleVersion` 으로 그대로 넣는다.
    static func projectSetting(_ key: String) throws -> String {
        let yml = try document("ios/project.yml")
        let line = try #require(yml.split(separator: "\n").first { $0.contains("\(key):") },
                                "ios/project.yml 에 \(key) 정의 줄이 없다")
        let value = line.split(separator: ":", maxSplits: 1).dropFirst().joined()
        return value.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
    }

    static func lobbyStakes() throws -> [Int] {
        let url = root.appendingPathComponent("Sources/CheckMobileKit/Demo/Fixtures/games/rpc.gomoku_lobby.json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(object?["stakes"] as? [Int], "로비 픽스처에 stakes 가 없다")
    }

    // MARK: medium 1 — 연령 설문

    @Test("§3 모의 도박은 실제 ASC 값 '아니오(NONE)'와 그 까닭(2.3.6 자동 반려) · 판돈 사실(아잉 뒤집기 포함) · 자정 상품이 있는 한 경연은 '예' · 예상 등급은 13+ · §3.1 1.0.17 제출 값")
    func ageRatingFollowsWageringFacts() throws {
        // 대조 — 코드 사실이 사라지면 이 계약의 전제도 사라진다(그때는 문서와 함께 이 테스트를 고친다).
        let stakes = try Self.lobbyStakes()
        #expect(stakes == [3, 5, 10], "오목 판돈이 바뀌었다 — 문서 §3 의 숫자와 함께 맞춰라: \(stakes)")
        let prizes = GamesMiniGameText.rubyPrizes
        #expect(prizes.count == 3 && prizes.allSatisfy { $0 > 0 }, "자정 상품이 사라졌다 — 경연 답이 달라진다: \(prizes)")

        let doc = try Self.document("docs/appstore.md")
        let survey = try Self.section(of: doc, heading: "## 3. 연령 등급 설문 예상 답")

        let gambling = try Self.row(in: survey, containing: "모의 도박(Simulated Gambling)")
        // 답 칸 = ASC 실제 값. '예 · 드묾' 으로 되돌리면 개인 개발자 계정은 제출 단계에서 자동 반려된다(2026-09-19 실측).
        #expect(gambling[1].contains("아니오") && gambling[1].contains("NONE") && !gambling[1].contains("드묾") && !gambling[1].contains("예 ·"),
                "모의 도박 답이 실제 ASC 값(NONE)이 아니다 — 문서를 믿고 설문을 '예' 로 고치면 2.3.6 자동 반려가 다시 난다: \(gambling[1])")
        for reason in ["2.3.6", "개인 개발자", "자동 반려", "INFREQUENT_OR_MILD"] {
            #expect(gambling[2].contains(reason), "모의 도박 근거 칸이 '아니오' 의 까닭(\(reason))을 말하지 않는다 — 다음 사람이 정의만 읽고 되돌린다")
        }
        #expect(gambling[2].contains("\(stakes[0])/\(stakes[1])/\(stakes[2])"), "근거 칸의 판돈 숫자가 픽스처와 다르다: \(gambling[2])")
        // 루비를 거는 1:1 이 늘면 근거 칸도 그 게임을 말한다(설문 답이 그대로라는 판단의 근거) — 아잉 뒤집기(1.0.17).
        #expect(gambling[2].contains(ReversiNoticeText.gameName), "모의 도박 근거 칸이 \(ReversiNoticeText.gameName)(루비 3/5/10 · 1.0.17)를 모른다")

        let contests = try Self.row(in: survey, containing: "경연(Contests)")
        #expect(contests[1].contains("예") && !contests[1].contains("아니오") && !contests[1].contains("확인 필요"),
                "애플의 경연 정의엔 실물 상품 조건이 없다 — 순위·보상을 두고 겨루면 경연이다: \(contests[1])")
        #expect(contests[1].contains("13+"), "매일 자정 상품은 '잦음' 이라 13+ 다: \(contests[1])")
        // "1·2·3등에게 루비 N·N·N" 의 **현재형 문장**으로 잰다 — 근거 칸은 지난 값(10·5·3 · 그 전 20·10·5)도 적으므로 숫자 셋만 찾으면
        // 현재형을 옛 값으로 되돌려도 역사 쪽 글자에 걸려 초록이다(2026-10-22 에 상금이 20·10·5 로 돌아오며 생긴 구멍).
        #expect(contests[2].contains("1·2·3등에게 루비 \(prizes[0])·\(prizes[1])·\(prizes[2])"), "근거 칸의 상품 숫자가 코드와 다르다: \(contests[2])")
        #expect(contests[2].contains("\(GamesMiniGameText.prizeQuorum)명"), "정족수(\(GamesMiniGameText.prizeQuorum)명)를 빠뜨렸다: \(contests[2])")

        let verdict = try #require(survey.split(separator: "\n").first { $0.hasPrefix("예상 결과 등급") }, "예상 등급 줄이 없다")
        #expect(verdict.contains("**13+**") && !verdict.contains("**4+**"),
                "경연(잦음)만으로도 13+ 인데 4+ 를 예상한다: \(verdict)")
        #expect(verdict.contains("NONE"), "예상 등급 줄이 모의 도박 답(NONE)과 어긋난 말을 한다: \(verdict)")

        // §3.1 — 1.0.17 제출 때 ASC 에서 바꿀 값(대표 결정 원문 번호 · 값). ASC 일이라 저장소는 기록만 한다.
        let submit = try Self.section(of: doc, heading: "### 3.1 1.0.17 제출 때")
        for fact in ["#d_E3bxq1b2jSsS", "INFREQUENT_OR_MILD", "#d_ON6kUqxzfy9m", "https://aing-check.vercel.app", "gamblingSimulated"] {
            #expect(submit.contains(fact), "§3.1 이 1.0.17 제출 값(\(fact))을 적지 않았다")
        }
        let support = try Self.row(in: submit, containing: "지원 URL")
        #expect(support[2].contains("https://aing-check.vercel.app") && support[1].contains("https://yehsung.github.io/check/"),
                "지원 URL 줄: 지금 \(support[1]) → 제출 때 \(support[2])")
    }

    // MARK: 1.0.8 — 루트 상자(캐릭터 뽑기)

    @Test("뽑기가 앱에 있는 한 §3 루트 상자는 '예' · 현금 결제 없음 · 확률을 보여 주는 자리(앱 문구 그대로)를 근거 칸이 말한다")
    func lootBoxFollowsGachaFacts() throws {
        // 대조 — 코드 사실: 데모 상점(심사·스크린샷이 보는 화면)이 뽑기를 싣고, 그 확률표가 합 100% 다(= 폰이 뽑기 카드를 세운다).
        let url = Self.root.appendingPathComponent("Sources/CheckMobileKit/Demo/Fixtures/me/_me-shop/rpc.shop_state.json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        let gacha = try #require(object?["gacha"] as? [String: Any], "데모 상점에 뽑기가 없다 — 이 계약의 전제가 사라졌다")
        let odds = try #require(gacha["odds"] as? [[String: Any]])
        #expect(odds.compactMap { $0["percent"] as? Int }.reduce(0, +) == 100, "데모 확률표 합이 100 이 아니다")
        let price = try #require(gacha["price"] as? Int)

        let doc = try Self.document("docs/appstore.md")
        let survey = try Self.section(of: doc, heading: "## 3. 연령 등급 설문 예상 답")
        let lootBox = try Self.row(in: survey, containing: "루트 상자")
        #expect(lootBox[1].contains("예") && !lootBox[1].contains("아니오"),
                "확률로 캐릭터가 나오는 뽑기가 있는데 루트 상자를 '아니오'로 답한다: \(lootBox[1])")
        #expect(lootBox[1].contains("현금 결제 없음") && lootBox[1].contains("확률 앱 안 공개"), "답 칸: \(lootBox[1])")
        #expect(lootBox[2].contains(GachaText.oddsButton), "근거 칸이 확률을 보여 주는 자리(앱 버튼 '\(GachaText.oddsButton)')를 말하지 않는다")
        #expect(lootBox[2].contains(GachaText.title), "근거 칸이 앱의 뽑기 이름('\(GachaText.title)')을 쓰지 않는다")
        #expect(lootBox[2].contains("\(price) 루비"), "근거 칸의 1회 값이 데모 상점(\(price))과 다르다")
        // 모의 도박 근거 칸은 승자가 실제로 받는 루비를 말한다 — 1.0.8~1.0.12 는 수수료 10% 를 뗀 5/9/18,
        // 2026-10-22(서버 `20261023132000_duel_fee_off.sql`) 부터 수수료 없이 두 사람 몫 전부 6/10/20.
        let gambling = try Self.row(in: survey, containing: "모의 도박(Simulated Gambling)")
        let payouts = [3, 5, 10].map { DuelFee.winnerPayout(stake: $0) }
        #expect(payouts == [6, 10, 20], "전제: 손으로 적은 승자 수령표(수수료 없음)")
        #expect(gambling[2].contains("6/10/20") && gambling[2].contains("수수료 없이"), "모의 도박 근거가 지금 승자 수령을 말하지 않는다: \(gambling[2])")
        // 옛 현재형 문장("두 사람 몫에서 수수료 … 를 뺀")이 남으면 안 된다 — 지난 값은 '그 전' 으로만 적는다.
        #expect(!gambling[2].contains("두 사람 몫에서 수수료"), "모의 도박 근거가 아직 수수료를 지금 사실로 적는다: \(gambling[2])")
    }

    // MARK: 1.0.9 — 미션 절 이름(0.3.64 짝에서 「도전 미션」 → 「누적 미션」)

    /// 메모는 다음 제출로 **승계**된다 — 심사원이 찾아갈 절 이름은 앱 글자 그대로(`MeText.missionsTitle`)여야 한다.
    /// 옛 이름은 역사 괄호("titled 「…」 in 1.0.9–1.0.12")로만 남으므로, 낱말만 찾지 않고 **안내 문장 자리**의 「…」 를 잰다
    /// (낱말만 찾으면 안내가 옛 이름으로 돌아가도 역사 괄호의 새 이름에 걸려 초록이다).
    @Test("1.0.9: §0.1 나 줄 · §5.2 New in 1.0.9 블록 · §5.3 요약이 미션 절을 앱 글자 그대로(MeText.missionsTitle) 부른다")
    func missionSectionIsNamedAsTheAppNamesIt() throws {
        let title = MeText.missionsTitle
        let doc = try Self.document("docs/appstore.md")

        let scope = try Self.section(of: doc, heading: "### 0.1 실제 기능 범위")
        let me = try Self.row(in: scope, containing: "| 나 |")
        #expect(me[1].contains("→ \(title)("), "§0.1 나 줄의 절 순서가 앱의 미션 절 이름(\(title))을 쓰지 않는다")

        let notes = try Self.section(of: doc, heading: "### 5.2 노트 본문")
        let start = try #require(notes.range(of: "**New in 1.0.9"), "§5.2 에 New in 1.0.9 블록이 없다")
        let rest = notes[start.lowerBound...]
        let end = rest.range(of: "**New in 1.0.10")?.lowerBound ?? rest.endIndex
        let newIn109 = String(rest[..<end])
        #expect(newIn109.contains("a new **「\(title)」"), "§5.2 1.0.9 블록이 절을 앱 이름(\(title))으로 소개하지 않는다")
        #expect(newIn109.contains("scroll to 「\(title)」"), "§5.2 1.0.9 블록이 심사원을 화면에 없는 절 이름으로 보낸다")

        let korean = try Self.section(of: doc, heading: "### 5.3 노트 한국어 요약")
        let line = try #require(korean.split(separator: "\n").first { $0.contains("1.0.9 부터 보상은") }, "§5.3 에 1.0.9 받기 요약 줄이 없다")
        #expect(line.contains("나 탭 「\(title)」 절"), "§5.3 1.0.9 요약이 앱의 미션 절 이름(\(title))을 쓰지 않는다: \(line)")
    }

    // MARK: 1.0.11 — 1:1 테트리스

    @Test("1.0.11: §0.1 게임 탭 줄 · §5.2 New in · §5.3 한글 요약 셋이 다 있고, 숫자가 코드 사실과 맞고, 도박 어휘가 없다")
    func tetrisDuelIsDocumentedWithoutWageringLanguage() throws {
        // 대조 — 코드 사실(이 전제가 사라지면 문서의 결론도 같이 고친다).
        #expect([2, 3, 4].map { TetrisGame.attackLines(lines: $0) } == [1, 2, 4], "전제: 공격 표(D2)")
        #expect(TetrisDuelStake.allCases.map(\.rawValue) == [3, 5, 10], "전제: 판돈 집합")
        #expect(TetrisDuelSession.rampStartSeconds == 120, "전제: 2분 뒤 가속(D7)")

        let doc = try Self.document("docs/appstore.md")

        // ① §0.1 기능 범위 표의 게임 탭 줄 — 심사팀이 "앱에 무엇이 있나" 를 읽는 자리다.
        let scope = try Self.section(of: doc, heading: "### 0.1 실제 기능 범위")
        let games = try Self.row(in: scope, containing: "| 게임 |")
        // 칸 넷: [탭 이름, 화면에 있는 것, 서버에 **쓰는** 것, 근거].
        #expect(games[0] == "게임", "표 모양이 바뀌었다: \(games)")
        #expect(games[1].contains("1:1 테트리스"), "게임 탭 줄이 1:1 테트리스를 말하지 않는다: \(games[1])")
        #expect(games[1].contains("1.0.11"), "어느 버전에 들어왔는지가 없다")
        #expect(games[2].contains("tetris_report"), "서버에 쓰는 것 칸에 판 보고가 없다: \(games[2])")

        // ② §5.2 심사원용 영어 메모 — 1.0.11 블록.
        let notes = try Self.section(of: doc, heading: "### 5.2 노트 본문")
        let start = try #require(notes.range(of: "**New in 1.0.11"), "§5.2 에 New in 1.0.11 블록이 없다")
        let rest = notes[start.lowerBound...]
        let end = rest.range(of: "**Screens that")?.lowerBound ?? rest.endIndex
        let newIn1011 = String(rest[..<end])
        #expect(newIn1011.contains("1:1 테트리스"), "앱 안 이름(한글)을 적어야 심사원이 화면에서 찾는다")
        // 승자 수령은 코드(`DuelFee`)에서 읽는다 — 메모는 다음 제출로 **승계**되므로 1.0.11 블록도 지금 값을 말해야 한다
        // (2026-10-22 수수료 0 이전엔 "minus a 10% fee" 였다. 그 문장이 남으면 심사원이 화면과 다른 정산을 읽는다).
        let payouts = TetrisDuelStake.allCases.map { DuelFee.winnerPayout(stake: $0.rawValue) }
        let payoutPhrase = "\(payouts[0]), \(payouts[1]) or \(payouts[2]) rubies"
        for number in ["3, 5 or 10", payoutPhrase, "2 minutes", "15 seconds"] {
            #expect(newIn1011.contains(number), "§5.2 1.0.11 블록에 \(number) 가 없다")
        }
        if DuelFee.percent == 0 {
            #expect(!newIn1011.contains("% fee"), "수수료가 0 인데 §5.2 1.0.11 블록이 아직 수수료를 뗀다고 적는다")
        } else {
            #expect(newIn1011.contains("\(DuelFee.percent)% fee"), "§5.2 1.0.11 블록의 수수료가 코드(\(DuelFee.percent)%)와 다르다")
        }
        // 공격 표가 문서와 엔진에서 같은 숫자여야 한다(2→1 · 3→2 · 4→4).
        #expect(newIn1011.contains("Clearing 2 lines at once drops 1 extra row"), "공격 표 첫 줄이 다르다")
        #expect(newIn1011.contains("3 lines drops 2, and 4 lines drops 4"), "공격 표 둘째·셋째가 다르다")
        // ★ 제출일에 서버 상수를 22 로 내렸다 — 메모는 심사원이 **할 수 있는 것**을 정확히 적는다(기기 둘 · 데모 계정 둘).
        //   "못 한다"로 되돌아가면 거짓이 되므로 옛 문구가 남아 있는지도 같이 본다.
        #expect(newIn1011.contains("Two demo accounts on two devices can play a real match"),
                "메모가 두 계정·두 기기 대결 방법을 안 적는다")
        #expect(!newIn1011.contains("not enabled in this build"), "상수를 내렸는데 메모가 아직 못 한다고 적는다")
        // ★ 도박을 연상시키는 어휘와 제공자 이름을 쓰지 않는다(사용자 지시 · 루비는 앱 안 재화다).
        for word in ["gambl", "wager", "bet ", "betting", "casino", "jackpot", "cash prize",
                     "Supabase", "supabase", "Apple Pay"] {
            #expect(!newIn1011.contains(word), "§5.2 1.0.11 블록에 금지 낱말 '\(word)' 가 있다")
        }

        // ③ §5.3 한글 요약 — 내부 확인용이지만 **제출 전 결정**이 여기 적혀 있어야 한다.
        let korean = try Self.section(of: doc, heading: "### 5.3 노트 한국어 요약")
        let line = try #require(korean.split(separator: "\n").first { $0.contains("1.0.11") },
                                "§5.3 에 1.0.11 요약 줄이 없다")
        #expect(line.contains("1:1 테트리스"))
        #expect(korean.contains("tetris_ios_min_build"), "§5.3 이 폰 능력을 가르는 서버 상수와 그 값을 안 적는다")
        // ★ 둘째 데모 계정은 ASC 칸에만 — 이 문서에 자격증명을 적는 쪽으로 되돌아가지 않게 결정을 박아 둔다.
        #expect(korean.contains("ASC 심사 메모 칸에만"), "§5.3 이 둘째 계정 자격증명을 어디 적는지 안 적는다")
        #expect(korean.contains("판 중에 앱을 나가면 져요"), "§5.3 이 P7 경고 한 줄을 안 적는다")
        // 연령 설문의 답은 **바뀌지 않는다**(판돈·수수료가 오목·체스와 같은 값이다) — 그 결론을 적어야 다음 사람이
        // §3 을 다시 손대지 않는다.
        #expect(korean.contains("바뀌지 않는다"), "§5.3 이 연령 설문이 그대로라는 결론을 안 적는다")
    }

    // MARK: 1.0.12 — 아잉이 이모티콘

    /// 문서가 말하는 **장수·토큰 글자·'통째 일치'·'쓰기 0'** 은 전부 코드에서 읽을 수 있는 사실이다. 그래서 글자만 보지 않고
    /// 먼저 코드에서 읽어 맞춘다 — 토큰 한 글자가 바뀌거나 그림 한 장이 번들에서 빠지면 **심사 메모가 거짓이 되므로**
    /// 그 순간 빨개져야 한다(1.0.11 블록 시험과 같은 수법).
    @Test("1.0.12: §0.1 메시지 줄 · §5.2 New in · §5.3 요약 셋이 다 있고, 여섯 토큰·여섯 장·'통째 일치'·'서버 변경 0' 이 코드 사실과 맞고, 도박 어휘·자격증명이 없다")
    func aingStickersAreDocumentedAsSixBundledPicturesNotUGC() throws {
        // 대조 ① 여섯 종이고 토큰 문자열이 이것들이다(전선 계약 — 문서가 심사원에게 보여 주는 글자 그 자체다).
        let stickers = AingSticker.allCases
        #expect(stickers.count == 6, "전제: 여섯 종")
        #expect(stickers.map(\.token) == ["[아잉:기쁨]", "[아잉:하트]", "[아잉:슬픔]", "[아잉:화남]", "[아잉:졸림]", "[아잉:놀람]"],
                "전제: 여섯 토큰 글자")
        // 대조 ② 그림 여섯 장이 **번들에 실렸다** — 문서의 "앱 번들 안 여섯 장 · 아무것도 내려받지 않는다"의 근거다.
        for sticker in stickers {
            #expect(AingStickerArt.url(sticker) != nil,
                    "\(sticker.resourceName).png 이 번들에 없다 — 문서의 '번들 안 여섯 장'이 거짓이 된다")
        }
        // 대조 ③ 판정은 **통째 일치만**이고, 토큰은 기존 메시지 난간을 그대로 통과한다(= '새 쓰기 0' 의 근거).
        #expect(AingSticker.parse(AingSticker.joy.token) == .joy)
        #expect(AingSticker.parse("[아잉:기쁨] 안녕") == nil, "전제: 뒤에 글자가 붙으면 그냥 텍스트다")
        #expect(AingSticker.parse("ㅋㅋ [아잉:기쁨]") == nil, "전제: 앞에 글자가 붙으면 그냥 텍스트다")
        #expect(MessageBody.validate(AingSticker.joy.token) == .ok(AingSticker.joy.token),
                "토큰이 send_message 의 본문 난간을 그대로 통과해야 '같은 RPC · 서버 변경 0' 이 참이다")

        let doc = try Self.document("docs/appstore.md")

        // ① §0.1 기능 범위 표의 메시지 줄 — 심사팀이 "앱에 무엇이 있나" 를 읽는 자리.
        let scope = try Self.section(of: doc, heading: "### 0.1 실제 기능 범위")
        let messages = try Self.row(in: scope, containing: "| 메시지 |")
        #expect(messages[0] == "메시지", "표 모양이 바뀌었다: \(messages)")
        #expect(messages[1].contains("아잉이 이모티콘"), "메시지 줄이 이모티콘을 말하지 않는다: \(messages[1])")
        #expect(messages[1].contains("1.0.12"), "어느 버전에 들어왔는지가 없다")
        #expect(messages[1].contains("통째로 같을 때만"), "부분 치환이 아니라는 사실이 빠졌다 — 심사 메모의 전제다")
        #expect(messages[2].contains("send_message"), "쓰기 칸이 같은 RPC 를 말하지 않는다: \(messages[2])")
        // 이모티콘 전용 서버 쓰기는 **코드에 없다** — 쓰기 칸에 적으면 그 자체가 거짓이다.
        #expect(!messages[2].lowercased().contains("sticker") && !messages[2].contains("이모티콘 보내기"),
                "이모티콘 전용 서버 쓰기는 없다: \(messages[2])")

        // ② §5.2 심사원용 영어 메모 — 1.0.12 블록.
        let notes = try Self.section(of: doc, heading: "### 5.2 노트 본문")
        let start = try #require(notes.range(of: "**New in 1.0.12"), "§5.2 에 New in 1.0.12 블록이 없다")
        let rest = notes[start.lowerBound...]
        let end = rest.range(of: "**Screens that")?.lowerBound ?? rest.endIndex
        let newIn1012 = String(rest[..<end])
        // 여섯 토큰이 **글자 그대로** 있다(심사원이 화면에서 찾는 글자 · 코드가 바뀌면 여기가 먼저 빨개진다).
        for sticker in stickers {
            #expect(newIn1012.contains(sticker.token), "§5.2 1.0.12 블록에 토큰 \(sticker.token) 이 없다")
        }
        #expect(newIn1012.contains("exactly six (\(stickers.count))"),
                "메모가 말하는 장수가 코드(\(stickers.count))와 어긋난다")
        #expect(newIn1012.contains("only when its whole body is exactly one of six tokens"),
                "'통째로 같을 때만' 이 첫 문장에 없다 — 이게 심사 안전성의 근거다")
        #expect(newIn1012.contains("same `send_message`"), "같은 RPC 로 글자만 간다는 사실이 없다")
        #expect(newIn1012.contains("no server, network or data change"), "서버·전선 변경 0 이 없다")
        #expect(newIn1012.contains("Guideline 1.2") && newIn1012.contains("no upload"),
                "1.2 UGC 와 무관하다는 결론(업로드 경로 없음)이 없다")
        #expect(newIn1012.contains("one device") && newIn1012.contains("cannot message yourself"),
                "한 기기에서 확인하는 길과 '자기 자신에게는 못 보낸다' 는 제약이 없다")
        // ★ 자격증명은 이 문서에 **절대** 적지 않는다(§5.3 결정 그대로) — 실제 값이 흘러드는 쪽을 막는다.
        #expect(!newIn1012.contains("@") && !newIn1012.lowercased().contains("password"),
                "1.0.12 블록에 계정 정보 꼴 글자가 있다 — 둘째 계정은 ASC 심사 메모 칸에만 적는다")
        // ★ 도박 어휘·제공자 이름을 쓰지 않는다(1.0.11 블록 시험과 같은 목록).
        for word in ["gambl", "wager", "bet ", "betting", "casino", "jackpot", "cash prize",
                     "Supabase", "supabase", "Apple Pay"] {
            #expect(!newIn1012.contains(word), "§5.2 1.0.12 블록에 금지 낱말 '\(word)' 가 있다")
        }

        // ③ §5.3 한국어 요약 — 제출 전 결론이 여기 적혀 있어야 다음 사람이 §3·서버를 다시 손대지 않는다.
        let korean = try Self.section(of: doc, heading: "### 5.3 노트 한국어 요약")
        let summaryStart = try #require(korean.range(of: "- 1.0.12 는"), "§5.3 에 1.0.12 요약 줄이 없다")
        let summaryRest = korean[summaryStart.lowerBound...]
        let summaryEnd = summaryRest.range(of: "\n- 1.0.7")?.lowerBound ?? summaryRest.endIndex
        let summary1012 = String(summaryRest[..<summaryEnd])
        #expect(summary1012.contains("아잉이 이모티콘"))
        #expect(summary1012.contains("send_message"), "전선이 그대로라는 사실이 없다")
        for conclusion in ["통째로 같을 때만", "서버 상수 없음", "db push 없음", "연령 설문 그대로",
                           "1.2 UGC 조항과 무관", "ASC 심사 메모 칸에만"] {
            #expect(summary1012.contains(conclusion), "§5.3 1.0.12 요약에 '\(conclusion)' 결론이 없다")
        }
        // 1.0.11 에서 박은 결정(둘째 계정 자격증명은 ASC 칸에만)을 **바꾸지 않았다**.
        #expect(korean.contains("ASC 심사 메모 칸에만"))
    }

    // MARK: medium 2 — 처리방침의 오목 구멍

    @Test("§2.1 라벨이 오목을 수집 항목으로 신고하면, privacy.md 가 오목 데이터를 서술하거나 §7 위험 5 개정 목록이 그 구멍을 적어야 한다")
    func privacyGapForGomokuIsClosedOrTracked() throws {
        let doc = try Self.document("docs/appstore.md")
        let label = try Self.section(of: doc, heading: "### 2.1 수집함")
        let gomokuRows = label.split(separator: "\n").filter { $0.hasPrefix("|") && $0.contains("오목") }
        #expect(gomokuRows.count >= 2, "대조: 라벨 표가 오목 채팅·게임플레이를 신고하지 않는다 — 이 계약의 전제가 사라졌다")

        // 처리방침이 오목 **데이터**(채팅 본문·대국 기록·판돈)를 서술하는가 — 푸시 문장의 '오목 신청' 한 마디는 서술이 아니다.
        let privacy = try Self.document("docs/privacy.md")
        let described = ["판돈", "대국 채팅", "대국 기록"].contains { privacy.contains($0) }

        let risks = try Self.section(of: doc, heading: "## 7. 남은 위험 목록과 완화책")
        let risk5 = try Self.row(in: risks, containing: "| 5 | **처리방침")
        let tracked = risk5[1].contains("오목") && risk5[4].contains("오목")
            && ["판돈", "채팅"].allSatisfy { risk5[4].contains($0) }
        #expect(described || tracked,
                "라벨은 오목 채팅·판돈을 신고하는데 처리방침엔 항목이 없고(5.1.1(i)) 개정 목록도 그 구멍을 모른다")
    }

    // MARK: 1.0.15 — 길건너 아잉이 폰 노출 · 미니게임 역대 순위 [오늘 | 역대]

    /// 이 판의 문서가 말하는 것은 **전부 코드에서 읽을 수 있는 사실**이다: 폰 미니게임이 넷이다 · 게임 이름 ·
    /// 딥링크 꼬리 · 조작 두 줄 · 자정 상품 셋과 정족수 · 가만히 있으면 끝나는 초 · 역대 순위 제목과 그 규칙 한 줄 ·
    /// 「순위」 탭은 오늘 하나다 · 제출 버전. 그래서 글자를 베끼지 않고 **먼저 코드에서 읽어 맞춘다** —
    /// 어느 하나가 움직이면 심사 메모가 거짓이 되므로 그 순간 빨개져야 한다(1.0.11·1.0.12 블록 시험과 같은 수법).
    ///
    /// ⚠️ §5.2 의 1.0.15 블록은 1.0.11·1.0.12 시험이 잘라 보는 구간("**New in 1.0.1x" ~ "**Screens that") **안**에 들어간다 —
    /// 그 두 시험의 금지 낱말 목록(gambl·wager·"bet "·betting·casino·jackpot·cash prize·Supabase·Apple Pay ·
    /// "@" · password · "% fee")이 이 블록에도 그대로 걸린다. 여기서 한 번 더 세는 것은 **블록 하나만** 보고 빨개지게
    /// 하려는 것이다(합쳐 보면 어느 판 블록이 더럽혀졌는지 모른다).
    @Test("1.0.15: §0 버전 칸 · §0.1 게임 줄 · §5.2 New in · §5.3 요약이 코드 사실(phoneCases 넷 · crossy.title · 상품 20·10·5 · allTime.boardTitle)과 맞고, 판돈 없는 혼자 게임이라고 말하고, 도박 어휘·자격증명이 없다")
    func crossyAndAllTimeBoardAreDocumentedAsSinglePlayerWithoutWagering() throws {
        // ── 대조: 이 계약의 전제가 되는 코드 사실(사라지면 문서와 함께 이 시험을 고친다) ──
        // ① 폰 목록에 길건너가 들어왔다 — 문서가 "폰에 있다" 고 말하는 근거 그 자체다.
        #expect(MiniGameKind.phoneCases.contains(.crossy), "전제: 폰 목록에 길건너가 있다(이게 1.0.15 의 몸통이다)")
        #expect(MiniGameKind.crossy.isPhoneSupported, "전제: 한 줄 판정도 같은 답을 준다")
        #expect(MiniGameKind.crossy.title == "길건너 아잉이", "전제: 앱 글자(문서가 이 이름으로 심사원을 보낸다)")
        // ② 혼자 하는 게임 셋과 **같은** 자정 상품이다(새 판돈·새 재화가 없다 = 연령 설문이 그대로인 근거).
        let prizes = GamesMiniGameText.rubyPrizes
        #expect(prizes == [20, 10, 5], "전제: 자정 상품 셋 — 문서의 숫자와 함께 맞춰라: \(prizes)")
        // ③ 역대 순위 글자는 코어 한 벌이다(맥·폰이 같은 말을 한다).
        #expect(MiniGameBoardScope.allTime.boardTitle == "역대 순위", "전제: 역대 순위 제목")
        #expect(RankingsText.miniGameRankTitle == MiniGameBoardScope.today.boardTitle,
                "전제: 「순위」 탭의 오늘 판 제목 — 전환은 1.0.15 에 「게임」 탭에, 1.0.16 에 「순위」 탭에도 붙었다")
        // ④ 가만히 있으면 끝난다 — 심사원이 한 판을 끝내는 길 하나다.
        #expect(CrossyGame.idleLimit == 9, "전제: 멈춰 있으면 끝나는 초")

        let scopeChips = "[\(MiniGameBoardScope.today.label) | \(MiniGameBoardScope.allTime.label)]"
        let deepLink = "\(AingRoute.scheme)://games/\(AingRoute.MiniGame.crossy.rawValue)"
        // 조작 두 줄의 아랫줄이 폰 것이다(`kind.howToPlay` + 줄바꿈 + 폰 조작) — 문서는 그 줄을 그대로 적는다.
        let controlLine = try #require(GamesMiniGameText.howToPlay(.crossy).split(separator: "\n").last.map { String($0) },
                                       "전제: 길건너 시작 카드가 조작 줄을 가진다")
        #expect(controlLine.contains("쓸어서") && controlLine.contains("탭하면"), "전제: 폰 조작 줄이 쓸기·탭 둘을 말한다")

        let doc = try Self.document("docs/appstore.md")

        // ── ⓞ §0 요약표의 버전 칸 — 제출 자료가 **어느 판을 내는지** 틀리면 그 아래 전부가 흔들린다.
        //    값은 손으로 적지 않고 `ios/project.yml` 에서 읽는다(xcodegen 이 Info.plist 에 그대로 넣는 두 칸).
        let marketingVersion = try Self.projectSetting("MARKETING_VERSION")
        let buildNumber = try Self.projectSetting("CURRENT_PROJECT_VERSION")
        let facts = try Self.section(of: doc, heading: "## 0. 앱 사실 요약")
        let versionRow = try Self.row(in: facts, containing: "| 버전 · 빌드 |")
        #expect(versionRow[1] == "`\(marketingVersion)` · `\(buildNumber)`",
                "§0 버전 칸이 ios/project.yml(\(marketingVersion) · \(buildNumber))과 다르다: \(versionRow[1])")

        // ── ① §0.1 기능 범위 표의 게임 줄 — 심사팀이 "앱에 무엇이 있나" 를 읽는 자리.
        let scope = try Self.section(of: doc, heading: "### 0.1 실제 기능 범위")
        let games = try Self.row(in: scope, containing: "| 게임 |")
        #expect(games[0] == "게임", "표 모양이 바뀌었다: \(games)")
        // 미니게임 수를 **낱말로** 잰다 — `phoneCases` 가 늘면 "넷" 이 거짓이 되고 여기가 먼저 빨개진다.
        let countWords = [2: "둘", 3: "셋", 4: "넷", 5: "다섯", 6: "여섯"]
        // 폰 1.0.24 아잉 탱크(혼자 판): 출시 문서 게임 줄은 **판 구성을 정할 때** 같이 적는다(대표 몫 — 이 가지에서 쓰지 않는다).
        // 그래서 알려진 문제로 둔다: 글에 들어가면 아래 기록이 "나지 않은 알려진 문제"로 빨개져 `docPending` 을 비우라고 알린다.
        let docPending: Set<MiniGameKind> = [.tank]
        let documented = MiniGameKind.phoneCases.filter { !docPending.contains($0) }
        let countWord = try #require(countWords[documented.count],
                                     "폰 미니게임이 \(documented.count) 개다 — 낱말 표를 넓혀라")
        #expect(games[1].contains("미니게임 \(countWord)("),
                "게임 줄이 폰 미니게임 수(\(documented.count) = \(countWord))를 말하지 않는다: \(games[1])")
        for kind in documented {
            #expect(games[1].contains(kind.title), "게임 줄에 폰 미니게임 '\(kind.title)' 이 없다")
        }
        withKnownIssue("출시 문서(docs/appstore.md §0.1 게임 줄)에 아잉 탱크가 아직 없다 — 판 구성 결정 대기") {
            let fullWord = try #require(countWords[MiniGameKind.phoneCases.count])
            #expect(games[1].contains("미니게임 \(fullWord)("))
            for kind in docPending { #expect(games[1].contains(kind.title)) }
        }
        #expect(games[1].contains("1.0.15"), "길건너·역대가 어느 판에 들어왔는지가 없다")
        // ★ 표 칸 안에는 세로줄(`|`)을 **못 쓴다**: 마크다운이 그 자리에서 칸을 나누고 `row(in:)` 도 같은 글자로 쪼개므로
        //   `[오늘 | 역대]` 를 그대로 적으면 칸이 넷에서 다섯이 되고 **1.0.11 시험이 보는 칸 번호까지 밀린다**
        //   (쓰기 칸이 `tetris_report` 를 잃는다). 그래서 이 줄에서는 칩을 따로 적고, 묶는 것은 **칩 글자**다.
        #expect(games.count == 4, "게임 줄의 칸이 넷이 아니다 — 칸 안에 '|' 를 쓰면 뒤 칸 번호가 다 밀린다: \(games)")
        for chip in MiniGameBoardScope.allCases {
            #expect(games[1].contains("[\(chip.label)]"), "게임 줄에 순위 머리 칩 '[\(chip.label)]' 이 없다: \(games[1])")
        }
        #expect(games[1].contains(MiniGameBoardScope.allTime.boardTitle), "게임 줄이 역대 순위를 앱 제목으로 부르지 않는다")
        // 판돈이 **없는** 게임이라는 사실 — 1:1 셋과 가르는 자리다(§3 모의 도박 칸이 이 사실에 기대고 있다).
        #expect(games[1].contains("판돈이 없다"), "게임 줄이 길건너에 판돈이 없다는 사실을 말하지 않는다: \(games[1])")
        // 서버에 **쓰는** 것 칸: 길건너는 새 쓰기가 없고 역대 순위는 읽기 전용이다. 쓰기로 적으면 그 자체가 거짓이다.
        #expect(games[2].contains("새 쓰기 0"), "쓰기 칸이 1.0.15 에 새 쓰기가 없다는 사실을 말하지 않는다: \(games[2])")
        #expect(games[2].contains("minigame_alltime_board") && games[2].contains("읽기만"),
                "쓰기 칸이 역대 순위가 읽기 전용임을 말하지 않는다: \(games[2])")

        // 「순위」 탭 줄은 1.0.16 에 역대가 붙었다 — 앱이 맞춰졌으므로 줄도 맞춘다(안 맞으면 2.3.1 "설명과 다른 앱" 자리).
        let rankings = try Self.row(in: scope, containing: "| 순위 |")
        #expect(rankings[1].contains("미니게임(\(MiniGameBoardScope.today.label)·\(MiniGameBoardScope.allTime.label))"),
                "순위 줄이 '미니게임(오늘·역대)' 를 말하지 않는다: \(rankings[1])")

        // ── ② §5.2 심사원용 영어 메모 — 1.0.15 블록.
        let notes = try Self.section(of: doc, heading: "### 5.2 노트 본문")
        let start = try #require(notes.range(of: "**New in 1.0.15"), "§5.2 에 New in 1.0.15 블록이 없다")
        let rest = notes[start.lowerBound...]
        let end = rest.range(of: "**Screens that")?.lowerBound ?? rest.endIndex
        let newIn1015 = String(rest[..<end])
        // 앱 안 이름(한글)을 적어야 심사원이 화면에서 찾는다.
        #expect(newIn1015.contains(MiniGameKind.crossy.title), "§5.2 1.0.15 블록에 앱 글자 '\(MiniGameKind.crossy.title)' 이 없다")
        // 심사원이 **어떻게 그 화면에 닿는지** — 탭 길과 딥링크 둘.
        #expect(newIn1015.contains("Games tab"), "메모가 심사원을 어느 탭으로 보내는지 안 적는다")
        #expect(newIn1015.contains(deepLink), "메모가 딥링크(\(deepLink))를 안 적는다")
        // 조작은 둘로 갈린다(쓸기 = 그 방향 한 칸 · 탭 = 앞으로 한 칸). 하나만 적으면 쓸기를 모르는 심사원은
        // 뒤·좌·우로 갈 길을 못 찾는다 — 그 금지가 `GamesMiniGameText.howToPlay` 주석에 있다.
        #expect(newIn1015.contains("Swipe") && newIn1015.contains("hops one square forward"),
                "메모가 조작 둘(쓸기·탭)을 안 적는다")
        #expect(newIn1015.contains("stands still for \(Int(CrossyGame.idleLimit)) seconds"),
                "메모가 판이 저절로 끝나는 \(Int(CrossyGame.idleLimit))초를 안 적는다 — 심사원이 한 판을 못 끝낸다")
        // 혼자 하는 게임이고 **아무것도 걸지 않는다** · 상품·정족수는 미니게임 셋과 같은 값이다.
        #expect(newIn1015.contains("played alone") && newIn1015.contains("no entry cost"),
                "§5.2 1.0.15 블록이 판돈 없는 혼자 게임이라는 사실을 안 적는다 — 1:1 셋과 가르는 자리다")
        #expect(newIn1015.contains("\(prizes[0]), \(prizes[1]) and \(prizes[2]) in-app rubies"),
                "§5.2 1.0.15 블록의 자정 상품이 코드(\(prizes))와 다르다")
        #expect(newIn1015.contains("a minimum of \(GamesMiniGameText.prizeQuorum) participants"),
                "정족수(\(GamesMiniGameText.prizeQuorum)명)를 빠뜨렸다")
        // 루비가 현금화 불가이고 앱 안 결제가 없다 — 판마다 되풀이하는 결론(1.0.11 블록과 같은 문장).
        #expect(newIn1015.contains("cannot be bought with money or cashed out"), "루비 환금 불가가 없다")
        #expect(newIn1015.contains("no in-app purchases"), "앱 안 결제 없음이 없다")
        // 역대 순위: 앱 제목 그대로 · 사람마다 한 줄 · 읽기 전용 · 「순위」 탭은 그대로.
        #expect(newIn1015.contains(scopeChips), "§5.2 1.0.15 블록이 전환 칩(\(scopeChips))을 안 적는다")
        #expect(newIn1015.contains(MiniGameBoardScope.allTime.boardTitle),
                "§5.2 1.0.15 블록이 역대 순위를 앱 제목('\(MiniGameBoardScope.allTime.boardTitle)')으로 부르지 않는다")
        #expect(newIn1015.contains("one row per person"), "역대가 사람마다 한 줄이라는 규칙이 없다")
        #expect(newIn1015.contains("read-only"), "역대가 읽기 전용이라는 사실이 없다")
        #expect(newIn1015.contains("1.0.16 adds the same switch there"),
                "메모가 「순위」 탭의 전환이 1.0.16 에 붙었다고 말하지 않는다 — 다음 메모로 승계되는 문장이다")
        // 연령 설문 답이 **앞 판과 같다**는 결론.
        #expect(newIn1015.contains("age-rating answers in this submission are")
                && newIn1015.contains("the same as the previous version's"),
                "§5.2 1.0.15 블록이 연령 설문이 그대로라는 결론을 안 적는다(1.0.11 블록과 같은 맺음)")
        // ★ 자격증명은 이 문서에 **절대** 적지 않는다(1.0.11 결정 그대로).
        #expect(!newIn1015.contains("@") && !newIn1015.lowercased().contains("password"),
                "1.0.15 블록에 계정 정보 꼴 글자가 있다 — 자격증명은 ASC 심사 메모 칸에만 적는다")
        // ★ 도박 어휘·제공자 이름을 쓰지 않는다(1.0.11·1.0.12 블록 시험과 같은 목록).
        for word in ["gambl", "wager", "bet ", "betting", "casino", "jackpot", "cash prize",
                     "Supabase", "supabase", "Apple Pay"] {
            #expect(!newIn1015.contains(word), "§5.2 1.0.15 블록에 금지 낱말 '\(word)' 가 있다")
        }

        // ── ③ §5.3 한국어 요약 — 제출 전 결론이 여기 적혀 있어야 다음 사람이 §3·서버·설명문을 다시 손대지 않는다.
        let korean = try Self.section(of: doc, heading: "### 5.3 노트 한국어 요약")
        let summaryStart = try #require(korean.range(of: "- 1.0.15 는"), "§5.3 에 1.0.15 요약 줄이 없다")
        let summaryRest = korean[summaryStart.lowerBound...]
        let summaryEnd = summaryRest.range(of: "\n- 1.0.7")?.lowerBound ?? summaryRest.endIndex
        let summary1015 = String(summaryRest[..<summaryEnd])
        #expect(summary1015.contains(MiniGameKind.crossy.title), "§5.3 1.0.15 요약이 앱 글자를 쓰지 않는다")
        #expect(summary1015.contains(deepLink), "§5.3 1.0.15 요약이 같이 넓힌 딥링크를 안 적는다")
        #expect(summary1015.contains(controlLine), "§5.3 1.0.15 요약의 조작 줄이 앱 글자('\(controlLine)')와 다르다")
        #expect(summary1015.contains("판돈이 없다"), "§5.3 1.0.15 요약이 판돈 없는 혼자 게임이라는 사실을 안 적는다")
        #expect(summary1015.contains("루비 \(prizes[0])·\(prizes[1])·\(prizes[2])"),
                "§5.3 1.0.15 요약의 자정 상품이 코드(\(prizes))와 다르다")
        #expect(summary1015.contains("\(GamesMiniGameText.prizeQuorum)명"), "정족수를 빠뜨렸다")
        // 연령 설문이 **바뀌지 않는다**는 결론(이 판의 핵심 결론 — 없으면 다음 사람이 §3 을 다시 손댄다).
        #expect(summary1015.contains("바뀌지 않는다"), "§5.3 1.0.15 요약이 연령 설문이 그대로라는 결론을 안 적는다")
        // 역대 규칙 한 줄은 **맥 글자 그대로**다(같은 기능이 두 말을 하면 안 된다).
        #expect(summary1015.contains(GamesMiniGameText.allTimeRuleCaption),
                "§5.3 1.0.15 요약의 역대 규칙이 앱 글자('\(GamesMiniGameText.allTimeRuleCaption)')와 다르다")
        #expect(summary1015.contains(RankingsText.miniGameRankTitle) && summary1015.contains("「게임」 탭에만"),
                "§5.3 이 전환이 「게임」 탭에만 붙는다는 결정과 「순위」 탭 글자를 안 적는다")
        // AI 리밋 캡션은 앱 문장의 **일부**여야 한다(문장을 새로 쓰면 화면과 다른 말이 된다).
        let aiSentence = "요금제에 따라 창이 하나만 올 수 있어요."
        #expect(MeText.aiLimitsCaption.contains(aiSentence), "전제: AI 리밋 캡션의 둘째 문장")
        #expect(summary1015.contains(aiSentence), "§5.3 1.0.15 요약이 AI 리밋 캡션에 더한 문장을 안 적는다")
        // 일일 미션 아이콘 한 줄 — 기호도 내부 식별자도 코드에서 읽는다.
        #expect(summary1015.contains("`\(MeText.dailyMissionIcon(game: "rummy"))`"),
                "§5.3 1.0.15 요약의 아잉 큐브 아이콘이 코드(\(MeText.dailyMissionIcon(game: "rummy")))와 다르다")
        #expect(summary1015.contains("`rummy`"), "§5.3 이 내부 식별자가 rummy 라는 사실을 안 적는다")
        for conclusion in ["서버 변경 0", "마이그레이션 0", "새 RPC 0", "ASC 심사 메모 칸에만", "p_client_message_id"] {
            #expect(summary1015.contains(conclusion), "§5.3 1.0.15 요약에 '\(conclusion)' 결론이 없다")
        }
        // ★ 자격증명·도박 어휘 0건(한글 쪽 목록).
        #expect(!summary1015.contains("@") && !summary1015.lowercased().contains("password")
                && !summary1015.contains("비밀번호"),
                "§5.3 1.0.15 요약에 계정 정보 꼴 글자가 있다")
        for word in ["도박", "베팅", "gambl", "bet "] {
            #expect(!summary1015.contains(word), "§5.3 1.0.15 요약에 금지 낱말 '\(word)' 가 있다")
        }
    }

    // MARK: 1.0.16 — 아잉 큐브 · 일시정지 · 역대 [순위] 탭

    /// 1.0.15 블록 시험과 같은 수법이다: 먼저 코드에서 읽어 맞춘다. 심사원이 큐브를 **어떻게 해 보는가**가 이 판의 핵심이다 —
    /// 판이 2명부터라 "한 기기로 다 본다"가 처음으로 거짓이 됐다(2.3.1(a) "accessible for review").
    @Test("1.0.16: §1.4 설명문이 앱 사실과 맞고 금지 낱말이 없다 · §5.2 가 공개 방 길과 두 기기를 앱 글자로 적는다 · §5.3 이 게이트 경고와 자격증명 자리를 적는다")
    func cubeAndPauseAreDocumented() throws {
        #expect(GamesRummyText.title == "아잉 큐브", "전제: 앱 글자")
        #expect(GamesRummyText.startWith(2) == "2명으로 시작", "전제: 메모가 부르는 시작 단추")
        #expect(GamesRummyText.publicLabel == "공개 방", "전제: 메모가 부르는 스위치")
        #expect(GamesRummyText.openTable == "탁자 열기", "전제: 메모가 부르는 단추")
        #expect(GamesRummyText.joinHeader == "받은 초대 · 공개 탁자", "전제: 메모가 부르는 절")
        #expect(GamesMiniGameText.pauseTitle == "일시정지" && GamesMiniGameText.resumeAction == "이어하기"
                && GamesMiniGameText.quitAction == "그만두기", "전제: 정지 카드 글자")
        #expect(GamesMiniGamePausePolicy.quittingKeepsTheScore(.tetris) && GamesMiniGamePausePolicy.quittingKeepsTheScore(.crossy)
                && !GamesMiniGamePausePolicy.quittingKeepsTheScore(.flappy) && !GamesMiniGamePausePolicy.quittingKeepsTheScore(.timingBar),
                "전제: 그만두면 점수가 남는 게임 — 메모의 두 묶음과 함께 맞춰라")
        #expect(MiniGamePauseState.countdownStart == 3, "전제: 3-2-1")

        let doc = try Self.document("docs/appstore.md")

        // ── ① §1.4 설명문: 인용 칸만 잘라 잰다. ASC 한도는 넉넉히 4,000 바이트로 재서 글자 수 착각을 막는다.
        let copy = try Self.section(of: doc, heading: "### 1.4 설명")
        let quoted = copy.split(separator: "\n").filter { $0.hasPrefix(">") }
            .map { $0.dropFirst().trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
        #expect(quoted.utf8.count <= 4_000, "설명문이 4,000 바이트를 넘는다: \(quoted.utf8.count)")
        #expect(quoted.contains("미니게임(오늘·역대)"), "「■ 순위」 줄이 앱과 다르다")
        #expect(quoted.contains(GamesRummyText.title), "「■ 게임」 에 아잉 큐브가 없다")
        for word in ["판돈", "베팅", "도박", "내기", "러미", "Supabase"] {
            #expect(!quoted.contains(word), "스토어 설명문에 금지 낱말 '\(word)' 가 있다")
        }

        // ── ② §5.2 심사원용 영어 메모.
        let notes = try Self.section(of: doc, heading: "### 5.2 노트 본문")
        let start = try #require(notes.range(of: "**New in 1.0.16"), "§5.2 에 New in 1.0.16 블록이 없다")
        let rest = notes[start.lowerBound...]
        let block = String(rest[..<(rest.range(of: "**Screens that")?.lowerBound ?? rest.endIndex)])
        for appText in [GamesRummyText.title, GamesRummyText.publicLabel, GamesRummyText.openTable, GamesRummyText.joinHeader,
                        GamesRummyText.startWith(2), GamesMiniGameText.pauseTitle, GamesMiniGameText.resumeAction, GamesMiniGameText.quitAction] {
            #expect(block.contains(appText), "§5.2 1.0.16 블록에 앱 글자 '\(appText)' 가 없다")
        }
        #expect(block.contains("two devices and two demo accounts"), "메모가 판에 두 기기가 필요하다는 사실을 안 적는다")
        #expect(block.contains("3, 5 or 10 rubies") && block.contains("cannot be bought with money or cashed out")
                && block.contains("no in-app purchases"), "메모가 루비 사실을 안 적는다")
        #expect(block.contains("the same as the previous version's"), "메모가 연령 설문이 그대로라는 결론을 안 적는다")
        #expect(!block.contains("@") && !block.lowercased().contains("password"), "1.0.16 블록에 계정 정보 꼴 글자가 있다")
        for word in ["gambl", "wager", "bet ", "betting", "casino", "jackpot", "cash prize", "Supabase", "supabase", "Apple Pay", "판돈"] {
            #expect(!block.contains(word), "§5.2 1.0.16 블록에 금지 낱말 '\(word)' 가 있다")
        }

        // ── ③ §5.3 한국어 요약.
        let korean = try Self.section(of: doc, heading: "### 5.3 노트 한국어 요약")
        let summaryStart = try #require(korean.range(of: "- 1.0.16 은"), "§5.3 에 1.0.16 요약 줄이 없다")
        let summaryRest = korean[summaryStart.lowerBound...]
        let summary = String(summaryRest[..<(summaryRest.range(of: "\n- 1.0.7")?.lowerBound ?? summaryRest.endIndex)])
        for conclusion in ["rummy_ios_min_build", "rummy_capable", "ASC 심사 메모 칸에만", "바뀌지 않는다", "두 기기·두 계정", "streak_days", "latest_build"] {
            #expect(summary.contains(conclusion), "§5.3 1.0.16 요약에 '\(conclusion)' 결론이 없다")
        }
        #expect(!summary.contains("@") && !summary.lowercased().contains("password") && !summary.contains("비밀번호"),
                "§5.3 1.0.16 요약에 계정 정보 꼴 글자가 있다")
    }

    // MARK: 1.0.17 — 아잉 뒤집기 · 메시지 서식 · 골라 복사 · 집중 표시 · 이슬 (검토 지적: 가지에 출시 문서가 없었다)

    /// 1.0.16 블록 시험과 같은 수법이다: 문서가 부르는 앱 글자를 **문구 표에서** 읽어 맞춘다. 이 판의 핵심은 셋이다 —
    /// ① 아잉 뒤집기 1:1 은 두 기기 · 두 계정이 필요하고 로봇 연습은 한 기기로 된다(2.3.1(a) "accessible for review"),
    /// ② 받은 말풍선 신고가 길게 누름 메뉴에서 iOS 편집 메뉴로 옮겼다(지침 1.2 — 메모가 그 길을 말해야 한다),
    /// ③ 이슬 아잉이로 연령 설문 술 칸이 '드묾'이 된다(대표 답 #d_E3bxq1b2jSsS) — 상표 글자는 어디에도 없다(#d_dk4IjWRZvFYR).
    @MainActor
    @Test("1.0.17: §0.1 게임·메시지·나 줄 · §1.4 · §2.1 · §4.1 · §5.2 New in 1.0.17 · §5.3 요약 · §6.2 가 앱 글자와 맞고 금지 낱말 · 상표 글자가 없다")
    func flipFormattingFocusAndIsulAreDocumented() throws {
        // ── 대조: 문서가 부르는 앱 글자(바뀌면 문서와 함께 고친다)
        #expect(ReversiPhoneText.title == "아잉 뒤집기" && ReversiPhoneText.aiButton == "로봇과 연습하기", "전제: 게임 이름 · 로봇 입구")
        #expect(ReversiPhoneText.lobbyTitle == "상대 고르기" && ReversiPhoneText.accept == "수락", "전제: 신청 · 수락 글자")
        #expect(ReversiPhoneText.liveTitle == "지금 대결 중" && ReversiPhoneText.watch == "관전", "전제: 관전 입구")
        #expect(ReversiPhoneText.rulesTitle == "아잉 뒤집기 규칙", "전제: 규칙 시트 제목")
        #expect(ReversiStake.allCases.map(\.rawValue) == [3, 5, 10], "전제: 루비 셋 — 메모의 '3, 5 or 10 rubies'")
        #expect(BlockReportText.reportMessageAction == "이 메시지 신고하기", "전제: 편집 메뉴의 신고 글자")
        #expect(MessagesFocusText.personChip == "집중", "전제: 집중 칩 글자")
        #expect(DrinkGiftText.lockedCaption == "술 한잔 선물 전용" && DrinkGiftText.title == "짠! 🥂", "전제: 이슬 잠긴 칸 · 받는 창 제목")
        let rpcs = ["reversi_challenge", "reversi_cancel", "reversi_respond", "reversi_move", "reversi_resign"]
        for rpc in rpcs {
            #expect(try !IntegrationContractTests.files(containing: ["\"\(rpc)\""], under: "Sources/CheckCore").isEmpty, "전제: 코어가 \(rpc) 를 부른다")
        }
        let trademarks = ["참" + "이슬", "오" + "델로", "오" + "셀로", "oth" + "ello"]

        let doc = try Self.document("docs/appstore.md")

        // ── ① §0.1 기능 범위 — 게임 · 메시지 · 나 줄.
        let scope = try Self.section(of: doc, heading: "### 0.1 실제 기능 범위")
        let games = try Self.row(in: scope, containing: "| 게임 |")
        #expect(games.count == 4, "게임 줄의 칸이 넷이 아니다(칸 안 '|' 금지): \(games.count)")
        #expect(games[1].contains("\(ReversiPhoneText.title)(1.0.17") && games[1].contains("「\(ReversiPhoneText.aiButton)」"),
                "게임 줄이 아잉 뒤집기 · 로봇 연습을 말하지 않는다")
        for rpc in rpcs { #expect(games[2].contains("`\(rpc)`"), "게임 쓰기 칸에 \(rpc) 가 없다") }
        #expect(games[2].contains("로봇 연습은 서버에 아무것도 안 쓴다"), "로봇 연습이 서버를 안 탄다는 사실이 없다")
        let messages = try Self.row(in: scope, containing: "| 메시지 |")
        for fact in ["서식(1.0.17", "골라 복사(1.0.17", "집중 표시(1.0.17", "「\(MessagesFocusText.personChip)」", "[\(BlockReportText.reportMessageAction)]",
                     "집중을 켜고 끄는 단추가 없다"] {
            #expect(messages[1].contains(fact), "메시지 줄에 '\(fact)' 가 없다")
        }
        #expect(messages[2].contains("새 쓰기 0") && messages[2].contains("focus_mode"), "메시지 쓰기 칸이 1.0.17 에 새 쓰기가 없다는 사실을 말하지 않는다")
        let me = try Self.row(in: scope, containing: "| 나 |")
        #expect(me[1].contains("1.0.17") && me[1].contains(DrinkGiftText.lockedCaption) && me[1].contains(DrinkGiftText.title), "나 줄에 이슬 잠긴 칸 · 받는 창이 없다")
        #expect(me[2].contains("`claim_character_gift`"), "나 쓰기 칸에 선물 받기가 없다")

        // ── ② §1.4 설명문(ASC 초안): 1:1 여섯 · 마작 · 서식 · 4,000 바이트 · 금지 낱말 · 상표.
        // 1.0.18 초안으로 넘어갔다 — 1:1 수는 1.0.17 의 넷(오목·체스·테트리스·뒤집기)에 길건너 · 알까기를 더한 여섯이고 아잉 마작이 붙는다.
        // 게임 이름의 '1:1 ' 머리는 설명문의 '1:1 대결은 … 여섯 가지' 안에서 떼어 쓴다(같은 줄에 1:1 을 두 번 쓰지 않게).
        let copy = try Self.section(of: doc, heading: "### 1.4 설명")
        let quoted = copy.split(separator: "\n").filter { $0.hasPrefix(">") }
            .map { $0.dropFirst().trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
        #expect(quoted.utf8.count <= 4_000, "설명문이 4,000 바이트를 넘는다: \(quoted.utf8.count)")
        let crossy = CrossyDuelPhoneText.title.replacingOccurrences(of: "1:1 ", with: "")
        let alkkagi = AlkkagiPhoneText.title.replacingOccurrences(of: "1:1 ", with: "")
        #expect(quoted.contains("오목·체스·테트리스·\(ReversiPhoneText.title)·\(crossy)·\(alkkagi) 여섯 가지"), "「■ 게임」 의 1:1 수가 앱과 다르다")
        #expect(quoted.contains("\(GamesMahjongText.title)은 4명이 리치 마작 규칙으로"), "「■ 게임」 에 아잉 마작이 없다")
        #expect(quoted.contains("제목·굵게·링크"), "「■ 메시지」 에 서식이 없다")
        #expect(copy.contains("이 절은 **1.0.18 제출 초안**이다(\(quoted.count)자 · \(quoted.utf8.count)바이트)"), "머리 줄의 글자 수가 설명문과 다르다")
        for word in ["판돈", "베팅", "도박", "내기", "러미", "Supabase"] + trademarks {
            #expect(!quoted.contains(word), "스토어 설명문에 금지 낱말 '\(word)' 가 있다")
        }

        // ── ③ §2.1 라벨: 게임플레이 줄이 아잉 뒤집기를 신고한다(수집 항목) · 로봇 연습은 서버에 안 간다.
        let label = try Self.section(of: doc, heading: "### 2.1 수집함")
        let gameplay = try Self.row(in: label, containing: "**게임플레이 콘텐츠**")
        #expect(gameplay[1].contains(ReversiPhoneText.title) && gameplay[1].contains("로봇 연습 판은 기기 안에서만"), "라벨 게임플레이 줄이 아잉 뒤집기를 모른다")

        // ── ④ §4.1 지금 URL: 처리방침은 앱 글자의 주소 · 지원/마케팅은 대표 결정 주소. 옛 비교(처리방침 링크 없음)는 기록 절에만.
        let urls = try Self.section(of: doc, heading: "### 4.1 지금 값")
        #expect(urls.contains(MeText.privacyPolicyURL.absoluteString) && urls.contains(MeText.termsOfServiceURL.absoluteString))
        #expect(urls.contains("https://aing-check.vercel.app") && urls.contains("#d_ON6kUqxzfy9m") && urls.contains("#d_JgbxZbRY8q3j"))
        // 1.0.27 — 지원 · 마케팅 URL 을 새 홈페이지 주소로(대표 #d_LCBeItklxsfC). 두 줄 모두 새 주소와 결정 번호를 적는다.
        for label in ["지원 URL", "마케팅 URL"] {
            let row = try Self.row(in: urls, containing: label)
            #expect(row[1].contains("**1.0.27 제출 때 `https://aing-check.com`**") && row[2].contains("#d_LCBeItklxsfC"),
                    "§4.1 \(label) 줄이 1.0.27 새 주소를 적지 않았다: \(row)")
        }
        #expect(!urls.contains("처리방침 링크가 없다"), "지금 값 절이 옛 상태(앱에 처리방침 링크 없음)를 말한다")
        let old = try #require(doc.range(of: "### 4.2 첫 출시 전 비교"), "옛 비교가 기록 절로 갈리지 않았다")
        let stale = try #require(doc.range(of: "앱 화면에는 처리방침 링크가 없다"))
        #expect(stale.lowerBound > old.lowerBound, "'처리방침 링크가 없다'가 기록 절 밖에 있다")

        // ── ⑤ §5.2 심사원용 영어 메모 — 1.0.17 블록.
        let notes = try Self.section(of: doc, heading: "### 5.2 노트 본문")
        let start = try #require(notes.range(of: "**New in 1.0.17"), "§5.2 에 New in 1.0.17 블록이 없다")
        let rest = notes[start.lowerBound...]
        let block = String(rest[..<(rest.range(of: "**Screens that")?.lowerBound ?? rest.endIndex)])
        for appText in [ReversiPhoneText.title, ReversiPhoneText.aiButton, ReversiPhoneText.lobbyTitle, ReversiPhoneText.accept,
                        ReversiPhoneText.liveTitle, ReversiPhoneText.watch, ReversiPhoneText.rulesTitle, BlockReportText.reportMessageAction,
                        MessagesFocusText.personChip, DrinkGiftText.lockedCaption, DrinkGiftText.title] {
            #expect(block.contains("「\(appText)」"), "§5.2 1.0.17 블록에 앱 글자 「\(appText)」 가 없다")
        }
        for fact in ["two devices and two demo accounts", "3, 5 or 10 rubies", "cannot be bought with money or cashed out", "no in-app purchases",
                     "within 60 seconds", "30 seconds", "three automatic placements in a row", "Infrequent/Mild", "13+", "conversation ··· menu"] {
            #expect(block.contains(fact), "§5.2 1.0.17 블록에 '\(fact)' 가 없다")
        }
        #expect(!block.contains("@") && !block.lowercased().contains("password"), "1.0.17 블록에 계정 정보 꼴 글자가 있다")
        for word in ["gambl", "wager", "bet ", "betting", "casino", "jackpot", "cash prize", "Supabase", "supabase", "Apple Pay", "판돈"] + trademarks {
            #expect(!block.lowercased().contains(word.lowercased()), "§5.2 1.0.17 블록에 금지 낱말 '\(word)' 가 있다")
        }

        // ── ⑥ §5.3 한국어 요약 — 서버 상수 · 연령 설문 · 이슬 대비 · URL · 게시일 · whatsNew 세 줄.
        let korean = try Self.section(of: doc, heading: "### 5.3 노트 한국어 요약")
        let summaryStart = try #require(korean.range(of: "- 1.0.17 은"), "§5.3 에 1.0.17 요약 줄이 없다")
        let summaryRest = korean[summaryStart.lowerBound...]
        let summary = String(summaryRest[..<(summaryRest.range(of: "\n- 1.0.7")?.lowerBound ?? summaryRest.endIndex)])
        for conclusion in ["reversi_ios_min_build", "**29**", "사용자 승인", "ASC 심사 메모 칸에만", "그대로 NONE", "docs/plan/isul-alt/README.md",
                           "#d_ON6kUqxzfy9m", "#d_x57oDD1VwQ1y", "whatsNew"] {
            #expect(summary.contains(conclusion), "§5.3 1.0.17 요약에 '\(conclusion)' 가 없다")
        }
        #expect(!summary.contains("@") && !summary.lowercased().contains("password") && !summary.contains("비밀번호"), "§5.3 1.0.17 요약에 계정 정보 꼴 글자가 있다")
        let fence = try #require(summary.range(of: "```\n"), "whatsNew 코드 칸이 없다")
        let whatsNewBody = summary[fence.upperBound...]
        let whatsNew = String(whatsNewBody[..<(whatsNewBody.range(of: "```")?.lowerBound ?? whatsNewBody.endIndex)])
        let lines = whatsNew.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        #expect(lines.count == 3 && lines[0].contains(ReversiPhoneText.title), "whatsNew 초안이 세 줄 · 첫 줄 아잉 뒤집기가 아니다: \(lines)")
        for word in ["판돈", "베팅", "도박", "내기"] + trademarks { #expect(!whatsNew.contains(word), "whatsNew 에 금지 낱말 '\(word)'") }

        // ── ⑦ §6.2 스크린샷: me/shop 은 예비에서 빠졌고 까닭(이슬 칸 그림 라벨의 상표)이 적혀 있다.
        let shots = try Self.section(of: doc, heading: "### 6.2 여섯 장")
        let spare = try #require(shots.split(separator: "\n").first { $0.hasPrefix("예비(") }, "예비 줄이 없다")
        #expect(!spare.contains("`me/shop`"), "예비 스크린샷에 이슬 잠긴 칸(상표 그림)이 서는 me/shop 이 남았다")
        #expect(shots.contains("`me/shop`(상점)은 스크린샷에 쓰지 않는다") && shots.contains("#d_dk4IjWRZvFYR"), "me/shop 을 쓰지 않는 까닭이 없다")
    }

    /// `privacy.md` 를 **따옴표로** 인용한 근거는 그 글이 처리방침에 실제로 있어야 한다(줄 번호는 처리방침이 자라며 밀린다 — `privacy.md:103` 이
    /// 빈 줄이 된 채 '루비 현금 구매·환금 불가'의 근거로 남아 있었다, 검토 지적). 루비 현금 사실을 말하는 세 칸(§0 앱 내 결제 · §3 도박(실제) ·
    /// §3 루트 상자)은 반드시 따옴표 인용을 든다. 기준선: 처리방침에 없는 글을 인용하면 빨개진다.
    @Test("appstore.md 의 처리방침 따옴표 인용은 처리방침에 실제로 있다 · 루비 현금 사실 세 칸은 실제 문장을 든다(기준선: 없는 글은 걸린다)")
    func privacyQuotesExistInThePolicy() throws {
        let doc = try Self.document("docs/appstore.md")
        let policy = try Self.document("docs/privacy.md")
        let pattern = try NSRegularExpression(pattern: #"privacy\.md(?::[0-9, -]+)?`?\("([^"]+)"\)"#)
        func quotes(_ text: String) -> [String] {
            pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
                Range(match.range(at: 1), in: text).map { String(text[$0]) }
            }
        }
        let all = quotes(doc)
        #expect(all.count >= 5, "처리방침 따옴표 인용이 거의 없다 — 정규식이 안 맞는다: \(all.count)")
        for quote in all {
            #expect(policy.contains(quote), "appstore.md 가 처리방침에 없는 글을 인용한다: \(quote)")
        }
        // 기준선: 처리방침에 없는 글은 걸린다(이 시험이 아무것도 안 재는 것이 아니다).
        #expect(!policy.contains(quotes(#"`privacy.md`("루비는 현금으로 바꿀 수 있습니다")"#).first ?? ""), "기준선: 정규식이 인용을 못 집었다")
        let facts = try Self.section(of: doc, heading: "## 0. 앱 사실 요약")
        let survey = try Self.section(of: doc, heading: "## 3. 연령 등급 설문 예상 답")
        for (section, needle) in [(facts, "| 앱 내 결제 |"), (survey, "| 도박(실제) |"), (survey, "| **루트 상자** |")] {
            let row = try Self.row(in: section, containing: needle).joined(separator: " | ")
            let cited = quotes(row)
            #expect(!cited.isEmpty, "\(needle) 근거 칸이 처리방침 문장을 따옴표로 들지 않는다(줄 번호만으로는 밀린다)")
            #expect(cited.allSatisfy { policy.contains($0) }, "\(needle) 근거 칸 인용이 처리방침에 없다: \(cited)")
            #expect(!row.contains("privacy.md:103"), "\(needle) 근거 칸이 빈 줄(privacy.md:103)을 가리킨다")
        }
    }

    /// 출시 게이트(`ios/scripts/check-release-app.sh` 5번) 기능 문구 표는 **릴리스마다 그 판 것으로 옮긴다**(스크립트 머리말의 관행) — 안 옮기면
    /// 게이트가 옛 기능만 재서 새 기능이 글자 없이 나가도 초록이다(1.0.17 검토 지적: 가지가 1.0.16 표 그대로였다). 그래서 표의 판 이름을
    /// `ios/project.yml` 버전에 묶고, 표의 글자가 지금 소스의 리터럴이며(주석 걷기) 16바이트 이상이고 서로 포함하지 않는지 잰다.
    @MainActor
    @Test("출시 게이트 기능 문구 표: 판 이름 = project.yml 버전 · 글자는 지금 소스 리터럴 · 16바이트 이상 · 서로 포함 없음 · 앞 판 바닥 줄 하나")
    func releaseGateTableFollowsTheVersion() throws {
        let script = try Self.document("ios/scripts/check-release-app.sh")
        let version = try Self.projectSetting("MARKETING_VERSION")
        #expect(script.contains("echo \"\(version) 기능 문구("), "게이트 표가 \(version) 판으로 옮겨지지 않았다(echo 머리)")
        #expect(script.contains("# ── 5. 기능 문구 (\(version) —"), "게이트 5번 머리말이 \(version) 판이 아니다")
        let tableStart = try #require(script.range(of: "want = [\n"), "게이트에 want 표가 없다")
        let tail = script[tableStart.upperBound...]
        let table = String(tail[..<(tail.range(of: "\n]\n")?.lowerBound ?? tail.endIndex)])
        let regex = try NSRegularExpression(pattern: #"\("([^"]+)", (None|\d+)\)"#)
        let rows: [(text: String, expected: String)] = regex.matches(in: table, range: NSRange(table.startIndex..., in: table)).compactMap { match in
            guard let text = Range(match.range(at: 1), in: table), let expected = Range(match.range(at: 2), in: table) else { return nil }
            return (String(table[text]), String(table[expected]))
        }
        #expect(rows.count >= 5, "게이트 표가 거의 비었다: \(rows.count)")
        for row in rows {
            #expect(row.text.utf8.count >= 16, "'\(row.text)' 는 \(row.text.utf8.count)바이트 — 15바이트 이하는 Release 에서 못 잰다")
            let homes = try ["Sources/CheckCore", "Sources/CheckMobileKit", "Sources/CheckMobileShared"]
                .flatMap { try IntegrationContractTests.files(containing: ["\"\(row.text)\""], under: $0) }
            #expect(!homes.isEmpty, "게이트 글자 '\(row.text)' 가 소스 리터럴에 없다(문구가 바뀌었으면 표도 옮겨라)")
        }
        for a in rows {
            for b in rows where a.text != b.text {
                #expect(!b.text.contains(a.text), "게이트 글자가 서로 포함된다: '\(a.text)' ⊂ '\(b.text)'")
            }
        }
        // 앞 판 바닥 줄은 실측(정수)으로 하나 이상 — 이 판 줄은 아카이브로 재기 전까지 None 이어도 된다.
        #expect(rows.contains { $0.expected != "None" }, "앞 판 바닥 줄(실측 기대 횟수)이 없다 — 병합이 앞 판 기능을 떨어뜨려도 못 잡는다")
    }
}
