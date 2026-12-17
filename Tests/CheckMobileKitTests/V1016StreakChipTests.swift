import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

// MARK: - 연속 근무 칩 '연속 N일 근무!' — 폰 1.0.16
//
// 값은 `achievements_status` 응답의 최상위 키 `streak_days`(supabase/migrations/20261106150000 — 11-02 운영 적용). 키가 있을 때만 칩을 그려서
// 서버와 폰의 출시 순서가 자유로웠고, 키가 없는 옛 서버에서도 칩만 숨는다. 데모 픽스처 값은 `MeAchievementsFixtureContractTests` §1b 가 잰다.
// 미션 줄의 `progress` 로 대신하면 안 된다: target 에서 잘리고 달성 뒤 target 에 고정이라 30일을 넘긴 사람은 2일째여도 30 이다.
@MainActor
@Suite(.serialized) struct V1016StreakChipTests {
    private nonisolated static func withStreak(_ value: String, achieved: Set<String> = [], claimed: Set<String> = []) -> String {
        let body = MeAchievementClaimTests.status(achieved: achieved, claimed: claimed)
        return String(body.dropLast()) + #","streak_days":\#(value)}"#
    }

    private static func decode(_ json: String) throws -> AchievementStatus {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(AchievementStatus.self, from: Data(json.utf8))
    }

    @Test("디코드: 있으면 값 · 없거나 null 이거나 모양이 틀리면 nil · 그래도 나머지 응답은 산다")
    func decoding() throws {
        #expect(try Self.decode(Self.withStreak("3")).streakDays == 3)
        #expect(try Self.decode(Self.withStreak("0")).streakDays == 0, "0일은 값이다(칩을 그린다)")
        let missing = try Self.decode(MeAchievementClaimTests.status())
        #expect(missing.streakDays == nil, "키가 없는 서버에서 값을 지어냈다")
        #expect(!missing.missions.isEmpty)
        #expect(try Self.decode(Self.withStreak("null")).streakDays == nil)
        let garbage = try Self.decode(Self.withStreak(#"{"a":1}"#))
        #expect(garbage.streakDays == nil)
        #expect(!garbage.missions.isEmpty, "칸 하나 때문에 응답을 잃었다")
    }

    @Test("잘린 progress 와 무관하다: 30일을 넘긴 사람의 지금 2일은 2 다")
    func notFromCappedProgress() throws {
        let status = try Self.decode(Self.withStreak("2", claimed: ["streak14", "streak30"]))
        #expect(status.missions.first { $0.key == "streak30" }?.progress == 30, "대조: 줄의 값은 target 고정이다")
        #expect(status.streakDays == 2)
    }

    @Test("합치기: 새 응답의 값을 따른다 · 받은 줄 되돌림 방지와 무관 · 새 응답에 키가 없으면 숨는다")
    func merging() throws {
        let previous = try Self.decode(Self.withStreak("5", claimed: ["team2"]))
        #expect(try Self.decode(Self.withStreak("6")).merged(over: previous).streakDays == 6)
        #expect(try Self.decode(MeAchievementClaimTests.status()).merged(over: previous).streakDays == nil, "옛 값을 붙들고 있다")
    }

    @Test("문구: 맥과 같은 문장 · 0일도 말한다 · 음수는 0 · 보이스오버는 느낌표 없이")
    func copy() {
        #expect(HeaderStreakCopy.text(3) == "연속 3일 근무!")
        #expect(HeaderStreakCopy.text(0) == "연속 0일 근무!")
        #expect(HeaderStreakCopy.text(-2) == "연속 0일 근무!")
        #expect(HeaderStreakCopy.accessibilityLabel(3) == "연속 3일 근무")
        #expect(HeaderStreakCopy.icon == "flame.fill")
    }

    @Test("배선: 나 탭 미션 조회 값이 탭을 안 열어도 나 탭 알약 값으로 선다 · 받기 응답도 갱신 · 추가 호출 없음 · 금지 호출 0")
    func wiring() async {
        let harness = await RankMeHarness(label: "v1016-streak", responder: MeAchievementClaimTests.quietResponder)
        defer { harness.tearDown() }
        #expect(harness.me.streakDays == nil, "받기 전에 값을 그렸다")

        harness.enqueue("achievements_status", .json(Self.withStreak("4", achieved: ["team2"])))
        harness.me.appDidBecomeActive()
        await harness.quiesceMe()
        #expect(!harness.me.isTabVisible)
        #expect(harness.me.streakDays == 4, "나 탭을 안 열면 칩이 안 선다")
        #expect(harness.requests(rpc: "achievements_status").count == 1, "칩 때문에 조회가 늘었다")

        harness.enqueue("achievement_claim", .json(Self.withStreak("5", claimed: ["team2"])))
        harness.me.claimAchievement(key: "team2")
        await harness.quiesceMe()
        #expect(harness.me.streakDays == 5)
        harness.expectNoForbiddenCalls()
    }

    @Test("키가 없는 서버(초안 적용 전): 칩이 없고 미션은 그대로다")
    func oldServerHides() async {
        let harness = await RankMeHarness(label: "v1016-streak-old", responder: MeAchievementClaimTests.quietResponder)
        defer { harness.tearDown() }
        harness.enqueue("achievements_status", .json(MeAchievementClaimTests.status(claimed: ["streak14", "streak30"])))
        await harness.me.loadAchievements()
        #expect(harness.me.achievements != nil)
        #expect(harness.me.streakDays == nil, "키가 없는데 값을 지어냈다(잘린 progress 를 읽었나)")
        #expect(!harness.me.achievementRows.isEmpty)
    }

    @Test("함수 없는 서버 · 로그아웃: 칩이 내려간다")
    func goneServerAndResetHide() async {
        let harness = await RankMeHarness(label: "v1016-streak-gone", responder: MeAchievementClaimTests.quietResponder)
        defer { harness.tearDown() }
        harness.enqueue("achievements_status", .json(Self.withStreak("4")))
        await harness.me.loadAchievements()
        #expect(harness.me.streakDays == 4)
        harness.me.reset()
        #expect(harness.me.streakDays == nil, "앞 계정의 연속 일수가 남았다")

        harness.enqueue("achievements_status", .json(Self.withStreak("4")))
        await harness.me.loadAchievements()
        harness.enqueue("achievements_status", .missingFunction("achievements_status"))
        await harness.me.loadAchievements()
        #expect(harness.me.streakDays == nil, "이 서버엔 기능이 없는데 칩이 남았다")
    }

    @Test("데모 장면 streak: 나 탭 알약이 읽는 값이 선다 · 떠 있는 조회가 끝난 뒤에 넣어 404 가 지우지 못한다")
    func demoStage() async {
        #expect(NowDemoStage.stages(arguments: ["app", NowDemoStage.argument, "streak"]) == ["streak"])
        let harness = await RankMeHarness(label: "v1016-streak-demo", responder: MeAchievementClaimTests.quietResponder)
        defer { harness.tearDown() }
        let now = harness.model.now
        await NowDemoStage.applyStreak(store: now, stages: [])
        #expect(harness.me.streakDays == nil)

        let hold = BaseHold.install(host: harness.host) { $0.path == "/rest/v1/rpc/achievements_status" }
        harness.enqueue("achievements_status", .missingFunction("achievements_status"))
        harness.me.refreshAchievementsIfStale()
        #expect(await hold.waitHeld())
        let stage = Task { await NowDemoStage.applyStreak(store: now, stages: ["streak"]) }
        #expect(await hold.releaseAndWaitDelivered())
        await harness.quiesceMe()
        await stage.value
        #expect(harness.me.streakDays == NowDemoStage.demoStreakDays, "조회가 칩 값을 지웠다")
        #expect(HeaderStreakCopy.text(NowDemoStage.demoStreakDays) == "연속 12일 근무!")
    }

    @Test("화면 계약(B2 · 동작 바뀜): 지금 탭엔 칩이 없다 · 나 탭 '이번 주 근무' 카드에 값 있을 때만 알약 · 시계를 안 읽는다 · 줄 progress 를 안 읽는다")
    func viewContract() throws {
        // 지금 탭: 값이 와도 칩 · 문장 · 읽는 말이 없다(안드로이드 1ac47b0b 와 같은 동작). 옛 동작(칩 남음)이면 빨개진다.
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift")
        #expect(!tab.contains("HeaderStreakCopy"), "지금 탭에 연속 근무 칩이 남았다")
        #expect(!tab.contains("streakDays"), "지금 탭이 연속 근무 값을 받는다")
        let nowStore = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowStore.swift")
        #expect(!nowStore.contains("streakDays"), "지금 탭 스토어가 연속 근무 값을 다시 들었다")
        // 나 탭: '이번 주 근무' 카드 머리에 알약 — 값이 있을 때만.
        let records = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeRecordsViews.swift")
        let card = try GamesChessSpectateTests.block(of: "struct MeGrassCard", in: records)
        #expect(card.contains("if let days = store.streakDays {\n                MeStreakPill(days: days)"), "알약이 값 없을 때도 서거나 다른 값을 읽는다")
        let pill = try GamesChessSpectateTests.block(of: "private struct MeStreakPill", in: records)
        #expect(pill.contains("Text(MeHomeRules.streakPill(days: days))"))
        #expect(pill.contains(".accessibilityLabel(Text(HeaderStreakCopy.accessibilityLabel(days)))"))
        #expect(pill.contains("Image(systemName: HeaderStreakCopy.icon)"))
        #expect(!pill.contains("clock") && !pill.contains("Button"), "알약이 시계를 읽거나 눌린다")
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeStoreAchievements.swift")
        #expect(store.contains("achievements?.streakDays"))
        #expect(!records.contains("streak30") && !records.contains("streak14"), "미션 줄 값으로 연속 일수를 만들었다")
    }
}
