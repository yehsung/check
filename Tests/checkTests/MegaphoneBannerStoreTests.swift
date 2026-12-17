import Foundation
import Testing
@testable import CheckCore

// 2026-10-30 — 확성기 배너 코어(`MegaphoneBanner` · `MegaphoneInboxItem` · `MegaphoneBannerStore` · `MegaphoneText` 대기 문구) 계약.
// 계약 docs/plan/megaphone-banner-contract.md "그물 — 시험 · 코어" 줄의 항목을 하나씩 잰다. **모양이 아니라 결과를 잰다.**
//
// 서버는 스텁이다(`GomokuStubProtocol` — 시험마다 고유 호스트). 시계와 타이머는 `MBTimeline` 하나가 쥔다 — `advance` 가 시각을
// 옮기고 그때까지 만기된 타이머를 순서대로 부른다(1분을 실제로 기다리지 않는다). 본 것 기록은 격리 스위트(`CheckTestScratch`)다.
//
// 각 시험은 비교 기준선을 하나씩 둔다 — 같은 입력에서 그 값 하나만 바꿔 결과가 갈리는 것을 보인다("상수가 있다"가 아니라).

// MARK: - 하네스

private let mbMe = "00000000-0000-0000-0000-0000000000a1"
private let mbOther = "00000000-0000-0000-0000-0000000000c3"
private let mbWall0 = Date(timeIntervalSince1970: 1_800_000_000)

private struct MBError: Error {}

@MainActor
private final class MBHost: GomokuStoreHost {
    var session: SupabaseSession?
    var sessionGeneration = 0
    let service: SupabaseWorkService
    var realtimeState: RealtimeState = .idle(.disabled)
    var rubyBalance: Int?

    init(service: SupabaseWorkService, userID: String) {
        self.service = service
        session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: userID)
    }

    func switchAccount(to userID: String) {
        session = SupabaseSession(accessToken: "access-token-\(userID)", refreshToken: nil, userID: userID)
        sessionGeneration += 1
    }

    func withSessionRetry<T>(_ operation: (SupabaseSession) async throws -> T) async throws -> T {
        guard let session else { throw MBError() }
        return try await operation(session)
    }

    func classifyAuthError(_ error: Error) -> AuthErrorDisposition { .transient }
}

@MainActor
private enum MBRetention {
    /// 스토어는 호스트를 약참조로 든다 — 시험이 버리면 요청이 한 건도 안 나간다.
    static var hosts: [MBHost] = []
}

/// 시계 + 가짜 타이머 대기열. 스토어의 시계 클로저가 그대로 잡도록 격리 없는 참조 타입이다(만지는 것은 메인 액터의 시험뿐).
private final class MBTimeline: @unchecked Sendable {
    var now: Date = mbWall0
    private(set) var scheduledDelays: [TimeInterval] = []
    private var timers: [(due: Date, seq: Int, fire: @MainActor @Sendable () -> Void)] = []
    private var seq = 0

    func schedule(_ after: TimeInterval, _ fire: @escaping @MainActor @Sendable () -> Void) {
        seq += 1
        scheduledDelays.append(after)
        timers.append((now.addingTimeInterval(after), seq, fire))
    }

    /// 시각을 `seconds` 만큼 옮기며 그 안에 만기된 타이머를 만기 순으로 부른다(부르는 중에 걸린 타이머도).
    @MainActor
    func advance(_ seconds: TimeInterval) {
        let target = now.addingTimeInterval(seconds)
        while let next = timers.filter({ $0.due <= target }).min(by: { ($0.due, $0.seq) < ($1.due, $1.seq) }) {
            timers.removeAll { $0.seq == next.seq }
            if next.due > now { now = next.due }
            next.fire()
        }
        now = target
    }
}

private final class MBFlag: @unchecked Sendable { var value: Bool; init(_ value: Bool) { self.value = value } }

@MainActor
private struct MBRig {
    let store: MegaphoneBannerStore
    let timeline: MBTimeline
    let owner: MBHost
    let host: String

    func calls(_ rpc: String) -> Int { GomokuStubProtocol.count(host: host, rpc: rpc) }
}

@MainActor
private func mbMake(_ label: String, userID: String = mbMe, defaults: UserDefaults? = nil,
                    function: String = #function, handler: @escaping GomokuStubProtocol.Handler) -> MBRig {
    let host = "mb-\(label)-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host, handler: handler)
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key", session: GomokuStubProtocol.session())
    let owner = MBHost(service: service, userID: userID)
    MBRetention.hosts.append(owner)
    let timeline = MBTimeline()
    let store = MegaphoneBannerStore(
        host: owner,
        defaults: defaults ?? CheckTestScratch.defaults("mb-\(label)", function: function),
        clock: { timeline.now },
        schedule: { after, fire in timeline.schedule(after, fire) }
    )
    return MBRig(store: store, timeline: timeline, owner: owner, host: host)
}

/// inbox 한 줄. `agoSeconds` 는 mbWall0 기준 몇 초 전에 보냈나.
private func mbItem(_ messageID: String, _ megaphoneID: String, agoSeconds: Double, sender: String = mbOther,
                    name: String = "보낸이", body: String = "모두 안녕", quiet: Bool? = nil) -> [String: Any] {
    var item: [String: Any] = [
        "message_id": messageID, "megaphone_id": megaphoneID, "sender_id": sender, "sender_display_name": name,
        "sender_avatar_url": NSNull(), "body": body, "created_epoch": mbWall0.timeIntervalSince1970 - agoSeconds]
    // 그룹 개편 판 1 §3-8 — 새 서버만 싣는다(nil = 옛 서버 줄, 키 없음).
    if let quiet { item["quiet"] = quiet }
    return item
}

private func mbJSON(_ object: Any) -> String {
    String(decoding: try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
}

private func mbReply(_ items: [[String: Any]], delay: TimeInterval = 0) -> GomokuStubProtocol.Reply {
    GomokuStubProtocol.Reply(body: mbJSON(items), delay: delay)
}

/// 함수 없는 서버(앱이 db push 보다 먼저 나간 창).
private let mbMissing = GomokuStubProtocol.Reply(
    status: 404, body: #"{"code":"PGRST202","message":"Could not find the function in the schema cache"}"#)

@MainActor
private func mbWait(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<600 {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
    return condition()
}

private let mbForbidden = ["서버", "RPC", "토큰", "테스트", "전역", "scope", "쿨타임"]

// MARK: - 시험

@Suite("확성기 배너 코어 — 필터 · 신선도 · 한 번에 하나 · 미룸 · 경합 · 폴백 · 문구")
@MainActor
struct MegaphoneBannerStoreTests {

    // 없으면: 모름/없음 상태에서도 줄을 숨겨 옛 서버 사용자가 확성기를 통째로 잃거나, 404 뒤에도 숨김이 남는 결함이 초록.
    @Test("필터 술어 세 갈래: 모름 → 안 숨김 · 가능 → inbox 가 말한 id 만 · 불가(404) → 다시 안 숨김")
    func filterPredicateThreeWays() async {
        let fresh = mbReply([mbItem("msg-1", "mega-1", agoSeconds: 30)])
        let rig = mbMake("filter") { rpc, _, index in
            guard rpc == "megaphone_inbox" else { return nil }
            return index == 0 ? fresh : mbMissing
        }
        let store = rig.store
        #expect(store.capability == .unknown)
        #expect(!store.hides(messageID: "msg-1"), "모름: 아직 inbox 를 안 물었다 — 숨기면 안 된다")
        #expect(store.unreadSummaryFunction == MegaphoneBannerStore.unreadSummaryV1)

        await store.refresh()
        #expect(store.capability == .available)
        #expect(store.hides(messageID: "msg-1"))
        #expect(!store.hides(messageID: "dm-7"), "기준선: inbox 가 말하지 않은 id 는 그대로 메시지")
        #expect(store.unreadSummaryFunction == MegaphoneBannerStore.unreadSummaryV2)

        await store.refresh()   // 이번엔 404 — 서버가 함수를 잃었다
        #expect(store.capability == .unavailable)
        #expect(!store.hides(messageID: "msg-1"), "불가: 같은 id 라도 필터를 끈다")
        #expect(!store.needsVerification(messageID: "msg-9", body: "📢 공지"), "불가: 판정 보류도 없다(지금처럼 메시지)")
        #expect(store.unreadSummaryFunction == MegaphoneBannerStore.unreadSummaryV1)
    }

    // 없으면: inbox 가 처음부터 없는 서버에서 접두 줄이 영영 판정 보류로 남거나, 필터가 켜지는 결함이 초록.
    @Test("inbox 404 → 필터 끔: 처음부터 없는 서버는 지금처럼 메시지 · 요약은 옛 함수")
    func inboxMissingTurnsFilterOff() async {
        let rig = mbMake("inbox404") { rpc, _, _ in rpc == "megaphone_inbox" ? mbMissing : nil }
        #expect(rig.store.needsVerification(messageID: "msg-1", body: "📢 공지"), "기준선: 모를 때는 보류한다")
        await rig.store.refresh()
        #expect(rig.store.capability == .unavailable)
        #expect(!rig.store.needsVerification(messageID: "msg-1", body: "📢 공지"))
        #expect(!rig.store.hides(messageID: "msg-1"))
        #expect(rig.store.current == nil && !rig.store.lastRefreshFailed)
        #expect(rig.store.unreadSummaryFunction == MegaphoneBannerStore.unreadSummaryV1)
    }

    // 없으면: 그룹 알림을 끈 그룹의 확성기(inbox quiet)가 큰 배너로 그대로 뜨는 결함(검토 ui#3)이 초록.
    @Test("조용한 그룹(quiet) — 맥 술어를 꽂으면 큰 배너로 안 뜨고 본 것으로만 · 메시지함에서는 빠진다 · 술어가 없으면(폰) 지금처럼 뜬다")
    func quietGroupMegaphoneSkipsBanner() async {
        var quiet = mbItem("msg-q", "mega-q", agoSeconds: 20)
        quiet["quiet"] = true
        var loud = mbItem("msg-l", "mega-l", agoSeconds: 10)
        loud["quiet"] = false
        let reply = mbReply([quiet, loud])
        let mac = mbMake("quiet-mac") { rpc, _, _ in rpc == "megaphone_inbox" ? reply : nil }
        mac.store.suppressesBanner = { $0.quiet }
        await mac.store.refresh()
        #expect(mac.store.current?.megaphoneID == "mega-l", "조용하지 않은 그룹 것은 그대로 뜬다")
        #expect(mac.store.queue.isEmpty, "조용한 그룹 것이 줄에 남았다")
        #expect(mac.store.hasSeen(megaphoneID: "mega-q"), "본 것으로 적지 않으면 알림을 다시 켤 때 뒤늦게 뜬다")
        #expect(mac.store.hides(messageID: "msg-q") && mac.store.hides(messageID: "msg-l"), "받은 기록은 메시지함 필터에 그대로")
        mac.timeline.advance(MegaphoneBannerRules.displaySeconds + MegaphoneBannerRules.gap + 1)
        #expect(mac.store.current == nil, "조용한 그룹 것이 다음 장으로 떴다")

        // 술어를 안 꽂은 쪽(폰 · 기본값)은 지금 동작 그대로 — 둘 다 뜬다.
        let phone = mbMake("quiet-phone") { rpc, _, _ in rpc == "megaphone_inbox" ? reply : nil }
        await phone.store.refresh()
        #expect(phone.store.current?.megaphoneID == "mega-q")
        #expect(phone.store.queue.map(\.megaphoneID) == ["mega-l"])
    }

    @Test("조용함은 합칠 때 잃지 않는다 — 푸시 자리값(칸 모름)과 inbox 줄(quiet) 어느 쪽이 먼저여도 참")
    func quietSurvivesMerge() async {
        let earlier = MegaphoneBanner(messageID: nil, megaphoneID: "m", senderID: nil, senderName: "보낸이", senderAvatarURL: nil,
                                      body: "안녕", createdAt: Date())
        var later = earlier
        later.messageID = "msg"
        later.quiet = true
        #expect(earlier.merged(with: later).quiet)
        #expect(later.merged(with: earlier).quiet)
        #expect(!earlier.merged(with: earlier).quiet)
    }

    // 없으면: 앱을 켜 둔 사이 한참 전에 온 확성기가 뒤늦게 화면을 덮는 결함(또는 경계 반대로 신선한 것을 버리는 결함)이 초록.
    @Test("신선도 10분: 599초 전은 뜨고 601초 전은 안 뜬다 — 그래도 둘 다 메시지함에서는 빠진다")
    func freshnessTenMinutes() async {
        let items = mbReply([mbItem("msg-old", "mega-old", agoSeconds: 601), mbItem("msg-new", "mega-new", agoSeconds: 599)])
        let rig = mbMake("fresh") { rpc, _, _ in rpc == "megaphone_inbox" ? items : nil }
        await rig.store.refresh()
        #expect(rig.store.current?.megaphoneID == "mega-new", "기준선: 경계 안쪽(599초)은 뜬다")
        #expect(rig.store.queue.isEmpty, "601초 전은 줄에도 없다")
        #expect(rig.store.hides(messageID: "msg-old") && rig.store.hides(messageID: "msg-new"))
        #expect(MegaphoneBannerRules.freshness == 600)
    }

    // 없으면: 푸시를 눌러 들어왔는데(수 시간 전 확성기) 신선도에 걸려 아무것도 안 뜨는 결함이 초록.
    @Test("푸시 진입은 24시간 안이면 신선도 무시 · 25시간은 안 뜬다 · 뒤이은 inbox 가 id·상대를 맞춘다")
    func pushEntryIgnoresFreshness() async {
        let threeHours: TimeInterval = 3 * 3_600
        let item = mbReply([mbItem("msg-p", "mega-p", agoSeconds: threeHours, name: "푸시맨")])
        let rig = mbMake("push") { rpc, _, _ in rpc == "megaphone_inbox" ? item : nil }
        rig.store.presentFromPush(megaphoneID: "mega-p", senderName: "푸시맨", body: "📢 세 시간 전 말",
                                  createdAt: mbWall0.addingTimeInterval(-threeHours))
        #expect(rig.store.current?.megaphoneID == "mega-p")
        #expect(rig.store.current?.body == "세 시간 전 말", "알림 본문의 📢 표식은 떼고 그린다")
        #expect(rig.store.current?.senderID == nil, "푸시만으로는 아직 보낸 사람 id 를 모른다")
        // presentFromPush 가 스스로 refresh 한다 — 같은 확성기의 id·보낸 사람이 얹힌다(타이머는 다시 안 센다).
        #expect(await mbWait { rig.store.current?.messageID == "msg-p" })
        #expect(rig.store.current?.senderID == mbOther)
        #expect(rig.store.hides(messageID: "msg-p"))
        #expect(rig.timeline.scheduledDelays.filter { $0 == MegaphoneBannerRules.displaySeconds }.count == 1)

        // 기준선: 같은 3시간 전 항목이 푸시가 아니라 inbox 로만 오면 안 뜬다.
        let plain = mbMake("push-base") { rpc, _, _ in rpc == "megaphone_inbox" ? item : nil }
        await plain.store.refresh()
        #expect(plain.store.current == nil && plain.store.hides(messageID: "msg-p"))

        // 24시간 밖은 푸시라도 안 뜬다.
        let stale = mbMake("push-stale") { _, _, _ in nil }
        stale.store.presentFromPush(megaphoneID: "mega-q", senderName: "옛날", body: "📢 어제 말",
                                    createdAt: mbWall0.addingTimeInterval(-25 * 3_600))
        #expect(stale.store.current == nil)
    }

    // 없으면: 재실행할 때마다 같은 확성기가 또 뜨거나, 한 계정의 기록이 다른 계정을 막는 결함이 초록.
    @Test("본 것 기록: 재실행해도 다시 안 뜬다 · 계정별 키 · 최근 100개")
    func seenRecordSurvivesRelaunchPerAccount() async {
        let shared = CheckTestScratch.defaults("mb-seen-shared")
        defer { shared.removePersistentDomain(forName: CheckTestScratch.suitePath("mb-seen-shared")) }
        let item = mbReply([mbItem("msg-s", "mega-s", agoSeconds: 20)])
        let handler: GomokuStubProtocol.Handler = { rpc, _, _ in rpc == "megaphone_inbox" ? item : nil }

        let first = mbMake("seen-a", defaults: shared, handler: handler)
        await first.store.refresh()
        #expect(first.store.current?.megaphoneID == "mega-s")
        first.store.dismissCurrent()
        #expect(shared.stringArray(forKey: MegaphoneBannerRules.seenKey(userID: mbMe)) == ["mega-s"])

        let relaunched = mbMake("seen-b", defaults: shared, handler: handler)
        await relaunched.store.refresh()
        #expect(relaunched.store.current == nil && relaunched.store.queue.isEmpty, "재실행: 이미 본 확성기")
        #expect(relaunched.store.hides(messageID: "msg-s"), "안 띄워도 메시지함에서는 뺀다")

        let otherAccount = mbMake("seen-c", userID: mbOther, defaults: shared, handler: handler)
        await otherAccount.store.refresh()
        #expect(otherAccount.store.current?.megaphoneID == "mega-s", "기준선: 다른 계정은 자기 기록을 읽는다")

        let many = mbMake("seen-many") { _, _, _ in nil }
        for index in 0..<105 {
            many.store.presentOwn(body: "\(index)번째", senderName: "나", megaphoneID: "own-\(index)")
            many.store.dismissCurrent()
            many.timeline.advance(MegaphoneBannerRules.gap)
        }
        many.store.presentOwn(body: "id 없는 내 배너", senderName: "나")
        let seen = many.store.seenMegaphoneIDs
        #expect(seen.count == MegaphoneBannerRules.seenLimit)
        #expect(seen.first == "own-5" && seen.last == "own-104", "오래된 다섯을 밀어낸다 · 자리값 id 는 기록하지 않는다")
    }

    // 없으면: 두 장이 한꺼번에 뜨거나, 1분이 아닌 시간에 닫히거나, 닫히자마자 다음 장이 붙는 결함이 초록.
    // 2026-10-30 사용자 결정으로 8초 → 5초, 2026-11-02 사용자 결정으로 5초 → 1분("1분으로 늘려달라는거야").
    @Test("한 번에 하나 · 1분 · 다음 장은 0.4초 뒤 · 오래된 것부터")
    func oneAtATimeOneMinute() async {
        let items = mbReply([mbItem("msg-b", "mega-b", agoSeconds: 60), mbItem("msg-a", "mega-a", agoSeconds: 120)])
        let rig = mbMake("one") { rpc, _, _ in rpc == "megaphone_inbox" ? items : nil }
        await rig.store.refresh()
        #expect(rig.store.current?.megaphoneID == "mega-a", "먼저 보낸 것부터")
        #expect(rig.store.queue.map(\.megaphoneID) == ["mega-b"])
        #expect(MegaphoneBannerRules.displaySeconds == 60)
        rig.timeline.advance(59.9)
        #expect(rig.store.current?.megaphoneID == "mega-a", "기준선: 1분 전에는 그대로")
        rig.timeline.advance(0.1)
        #expect(rig.store.current == nil)
        rig.timeline.advance(0.39)
        #expect(rig.store.current == nil, "쉬는 0.4초 동안은 비어 있다")
        rig.timeline.advance(0.01)
        #expect(rig.store.current?.megaphoneID == "mega-b")
        rig.timeline.advance(60)
        #expect(rig.store.current == nil)
    }

    // 없으면: 보이스오버 사용자가 본문(최대 198자)을 다 듣기 전에 배너가 올라가는 결함이 초록(2026-10-31 모바일 세션 지적).
    @Test("보이스오버: 저절로 닫기를 붙들면 [닫기]로만 · 미룸에서 돌아와 다시 떠도 붙든다 · 풀리면 다시 1분 · 기준선: 안 붙들면 1분")
    func voiceOverHoldsAutoDismiss() async {
        let rig = mbMake("voiceover") { _, _, _ in nil }
        let held = MBFlag(true)
        rig.store.holdsAutoDismiss = { held.value }
        rig.store.presentOwn(body: "천천히 들어요", senderName: "나")
        #expect(!rig.timeline.scheduledDelays.contains(MegaphoneBannerRules.displaySeconds), "붙드는데 1분 타이머가 걸렸다")
        rig.timeline.advance(100)
        #expect(rig.store.current?.body == "천천히 들어요", "보이스오버가 켜져 있는데 저절로 닫혔다")
        // 멈췄다 풀어도(누르기·호버) 붙듦이 이긴다.
        rig.store.pauseTimer()
        rig.store.resumeTimer()
        rig.timeline.advance(100)
        #expect(rig.store.current != nil, "멈춤을 풀자 붙듦을 잊었다")
        // 미룸(대결·미니게임·시트)에서 돌아와 다시 뜨는 배너도 같은 자리(startTimer)를 지난다.
        let deferred = MBFlag(true)
        rig.store.isBannerDeferred = { deferred.value }
        rig.store.deferralChanged()
        #expect(rig.store.current == nil, "전제: 미루면 내린다")
        deferred.value = false
        rig.store.deferralChanged()
        #expect(rig.store.current != nil, "전제: 풀리면 다시 뜬다")
        rig.timeline.advance(100)
        #expect(rig.store.current != nil, "미룸에서 돌아온 배너가 저절로 닫혔다")
        // [닫기] 는 언제나 닫는다.
        rig.store.dismissCurrent()
        #expect(rig.store.current == nil)

        // 보이스오버를 끄면 떠 있는 배너를 처음부터 1분 센다.
        rig.timeline.advance(MegaphoneBannerRules.gap)
        rig.store.presentOwn(body: "끄면 다시 센다", senderName: "나")
        rig.timeline.advance(30)
        held.value = false
        rig.store.autoDismissHoldChanged()
        rig.timeline.advance(59.9)
        #expect(rig.store.current != nil, "풀린 뒤 1분이 아니다")
        rig.timeline.advance(0.1)
        #expect(rig.store.current == nil, "풀린 뒤 1분에 안 닫혔다")

        // 기준선: 처음부터 안 붙들면 1분 뒤 닫힌다 · 다시 켜면 걸린 타이머를 버린다.
        rig.timeline.advance(MegaphoneBannerRules.gap)
        rig.store.presentOwn(body: "기준선", senderName: "나")
        rig.timeline.advance(2)
        held.value = true
        rig.store.autoDismissHoldChanged()
        rig.timeline.advance(100)
        #expect(rig.store.current?.body == "기준선", "보이스오버를 켰는데 걸려 있던 타이머가 닫았다")
    }

    // 없으면: 마우스를 올려도 사라지거나, 떠난 뒤 남은 0.5초 만에 휙 사라지는 결함이 초록.
    @Test("멈춤: 올려 둔 동안은 안 사라진다 · 풀리면 남은 시간과 3초 중 긴 쪽")
    func pauseAndResume() async {
        let rig = mbMake("pause") { _, _, _ in nil }
        rig.store.presentOwn(body: "멈춰 봐", senderName: "나")
        rig.timeline.advance(1)
        rig.store.pauseTimer()
        rig.timeline.advance(100)
        #expect(rig.store.current != nil && rig.store.isTimerPaused)
        rig.store.resumeTimer()
        rig.timeline.advance(58.9)
        #expect(rig.store.current != nil, "남은 59초가 3초보다 길다")
        rig.timeline.advance(0.1)
        #expect(rig.store.current == nil)

        rig.timeline.advance(MegaphoneBannerRules.gap)
        rig.store.presentOwn(body: "거의 끝", senderName: "나")
        rig.timeline.advance(59.5)
        rig.store.pauseTimer()
        rig.store.resumeTimer()
        rig.timeline.advance(2.9)
        #expect(rig.store.current != nil, "기준선: 남은 0.5초가 아니라 3초를 센다")
        rig.timeline.advance(0.1)
        #expect(rig.store.current == nil)
    }

    // 없으면: 대결 판 위에 배너가 뜨거나, 판이 끝난 뒤 묵은 확성기가 줄줄이 뜨는 결함이 초록.
    @Test("미룸: 붙드는 동안 안 뜬다 · 풀리면 신선한 것만 · 떠 있던 것은 줄 맨 앞으로")
    func deferralHoldsAndReleasesFreshOnly() async {
        let items = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 60), mbItem("msg-b", "mega-b", agoSeconds: 500)])
        let rig = mbMake("defer") { rpc, _, _ in rpc == "megaphone_inbox" ? items : nil }
        let deferred = MBFlag(true)
        rig.store.isBannerDeferred = { deferred.value }
        await rig.store.refresh()
        #expect(rig.store.current == nil && rig.store.queue.count == 2, "붙드는 동안은 줄에만 있다")

        rig.timeline.advance(200)   // a: 260초 · b: 700초
        deferred.value = false
        rig.store.deferralChanged()
        #expect(rig.store.current?.megaphoneID == "mega-a")
        #expect(rig.store.queue.isEmpty, "10분 넘은 b 는 버린다")
        rig.store.dismissCurrent()
        rig.timeline.advance(MegaphoneBannerRules.gap)
        #expect(rig.store.current == nil)

        rig.store.presentOwn(body: "판 시작 직전", senderName: "나")
        #expect(rig.store.current != nil)
        deferred.value = true
        rig.store.deferralChanged()
        #expect(rig.store.current == nil && rig.store.queue.first?.isOwn == true, "판이 시작되면 떠 있던 것을 되돌린다")
        rig.timeline.advance(8)
        deferred.value = false
        rig.store.deferralChanged()
        #expect(rig.store.current?.isOwn == true, "기준선: 풀리면 다시 뜬다")
    }

    // 없으면: 울림이 inbox 보다 먼저 와서 확성기 줄이 메시지로 새거나, 접두만 보고 위조 DM 을 숨기거나 배너로 띄우는 결함이 초록.
    @Test("경합: 접두만 있고 id 를 모르는 줄은 refresh 한 번 뒤 판정 · 위조·실패는 메시지로")
    func prefixOnlyLinesWaitForOneRefresh() async {
        let real = mbReply([mbItem("msg-r", "mega-r", agoSeconds: 5)])
        let rig = mbMake("race") { rpc, _, _ in rpc == "megaphone_inbox" ? real : nil }
        #expect(!rig.store.needsVerification(messageID: "dm-2", body: "안녕"), "접두 없는 줄은 바로 메시지")
        #expect(rig.store.needsVerification(messageID: "msg-r", body: "📢 공지"))
        #expect(rig.store.needsVerification(messageID: "dm-f", body: "📢 공짜 배너"))
        await rig.store.refresh(verifying: ["msg-r", "dm-f"])
        #expect(rig.store.hides(messageID: "msg-r") && !rig.store.needsVerification(messageID: "msg-r", body: "📢 공지"))
        #expect(!rig.store.hides(messageID: "dm-f"), "위조 접두: inbox 에 없으니 메시지로 보인다")
        #expect(!rig.store.needsVerification(messageID: "dm-f", body: "📢 공짜 배너"), "다시 보류하지 않는다")
        #expect(rig.store.current?.megaphoneID == "mega-r", "배너는 inbox 가 말한 것만")
        #expect(rig.store.queue.isEmpty)

        // 연결 실패: 판정을 미루지 않고 메시지로 둔다(잃는 쪽보다 낫다).
        let offline = mbMake("race-offline") { rpc, _, _ in
            rpc == "megaphone_inbox" ? GomokuStubProtocol.Reply(status: 503, body: "{}") : nil
        }
        await offline.store.refresh(verifying: ["msg-n"])
        #expect(offline.store.lastRefreshFailed && offline.store.capability == .unknown)
        #expect(!offline.store.needsVerification(messageID: "msg-n", body: "📢 공지"))
        #expect(!offline.store.hides(messageID: "msg-n"))

        // 진행 중인 refresh 에 늦게 붙은 확인은 한 번 더 돈 결과로 판정한다(먼저 떠난 요청은 그 줄을 몰랐을 수 있다).
        let late = mbReply([mbItem("msg-late", "mega-late", agoSeconds: 1)])
        let slow = mbReply([], delay: 0.2)
        let chained = mbMake("race-late") { rpc, _, index in
            guard rpc == "megaphone_inbox" else { return nil }
            return index == 0 ? slow : late
        }
        let running = Task { await chained.store.refresh() }
        #expect(await mbWait { chained.calls("megaphone_inbox") == 1 })
        await chained.store.refresh(verifying: ["msg-late"])
        #expect(chained.calls("megaphone_inbox") == 2)
        #expect(chained.store.hides(messageID: "msg-late"))
        await running.value
    }

    // 없으면: v2 가 없는 서버에서 줄은 숨기고 옛 요약은 그 줄을 세어 배지가 영영 안 꺼지는 결함이 초록.
    @Test("요약 v2 404 → 옛 함수로 내리고 필터도 끈다 · v2 가 있으면 v2 만")
    func unreadSummaryFallsBackAndDisablesFilter() async throws {
        let inbox = mbReply([mbItem("msg-1", "mega-1", agoSeconds: 10)])
        let v1 = GomokuStubProtocol.Reply(body: #"{"status":"ok","total":3,"peers":[{"peer_user_id":"p1","count":3,"last_epoch_ms":1}]}"#)
        let rig = mbMake("v2-missing") { rpc, _, _ in
            switch rpc {
            case "megaphone_inbox": return inbox
            case "message_unread_summary_v2": return mbMissing
            case "message_unread_summary": return v1
            default: return nil
            }
        }
        let early = try await rig.store.fetchUnreadSummary()
        #expect(early.total == 3 && rig.calls("message_unread_summary_v2") == 0, "모를 때는 처음부터 옛 함수")
        await rig.store.refresh()
        #expect(rig.store.hides(messageID: "msg-1"))
        let summary = try await rig.store.fetchUnreadSummary()
        #expect(summary.total == 3)
        #expect(rig.calls("message_unread_summary_v2") == 1 && rig.calls("message_unread_summary") == 2)
        #expect(rig.store.capability == .unavailable && rig.store.unreadSummaryV2Missing)
        #expect(!rig.store.hides(messageID: "msg-1"), "옛 요약이 확성기 줄을 세니 줄도 다시 보인다")
        #expect(rig.store.unreadSummaryFunction == MegaphoneBannerStore.unreadSummaryV1)
        await rig.store.refresh()
        #expect(rig.store.capability == .unavailable, "inbox 가 다시 성공해도 이 세션은 필터를 끈 채 둔다")

        // 기준선: v2 가 있으면 v2 만 부르고 필터는 켜져 있다.
        let v2 = GomokuStubProtocol.Reply(body: #"{"status":"ok","total":1,"peers":[]}"#)
        let good = mbMake("v2-ok") { rpc, _, _ in
            switch rpc {
            case "megaphone_inbox": return inbox
            case "message_unread_summary_v2": return v2
            case "message_unread_summary": return v1
            default: return nil
            }
        }
        await good.store.refresh()
        let fine = try await good.store.fetchUnreadSummary()
        #expect(fine.total == 1 && good.calls("message_unread_summary") == 0)
        #expect(good.store.hides(messageID: "msg-1") && good.store.capability == .available)
    }

    // 없으면: 보낸 사람 화면에 아무것도 안 뜨거나(효과를 못 봄), 남의 것과 구별이 안 되는 결함이 초록.
    @Test("본인 배너: 보낸 직후 줄 맨 앞 · 내 id · isOwn · 응답 id 를 주면 본 것으로 기록")
    func ownBannerAfterSending() async {
        let items = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 10), mbItem("msg-b", "mega-b", agoSeconds: 5)])
        let rig = mbMake("own") { rpc, _, _ in rpc == "megaphone_inbox" ? items : nil }
        await rig.store.refresh()
        #expect(rig.store.current?.megaphoneID == "mega-a" && rig.store.current?.isOwn == false)
        rig.store.presentOwn(body: "모두 힘내요", senderName: "나", megaphoneID: "mega-mine")
        #expect(rig.store.current?.megaphoneID == "mega-a", "떠 있는 것을 끊지 않는다")
        #expect(rig.store.queue.map(\.megaphoneID) == ["mega-mine", "mega-b"], "기준선: inbox 순서보다 앞에 선다")
        rig.timeline.advance(MegaphoneBannerRules.displaySeconds + MegaphoneBannerRules.gap)
        let own = rig.store.current
        #expect(own?.isOwn == true && own?.senderID == mbMe && own?.body == "모두 힘내요")
        #expect(rig.store.hasSeen(megaphoneID: "mega-mine"))
    }

    // 없으면: 로그아웃 뒤 앞 계정의 필터·줄이 남거나, 늦게 온 응답·지난 타이머가 다음 계정 상태를 바꾸는 결함이 초록.
    @Test("reset: 줄·id·필터·캐시를 비운다 · 늦은 응답과 지난 타이머는 버린다 · 기록은 계정 키에 남는다")
    func resetClearsEverything() async {
        let item = mbReply([mbItem("msg-1", "mega-1", agoSeconds: 10)])
        let slow = mbReply([mbItem("msg-1", "mega-1", agoSeconds: 10)], delay: 0.2)
        let rig = mbMake("reset") { rpc, _, index in
            guard rpc == "megaphone_inbox" else { return nil }
            return index == 2 ? slow : item
        }
        await rig.store.refresh()
        #expect(rig.store.current?.megaphoneID == "mega-1" && rig.store.capability == .available)
        rig.timeline.advance(3)
        rig.store.reset()
        #expect(rig.store.capability == .unknown && rig.store.knownMessageIDs.isEmpty)
        #expect(rig.store.current == nil && rig.store.queue.isEmpty)
        #expect(rig.store.unreadSummaryFunction == MegaphoneBannerStore.unreadSummaryV1)

        rig.store.presentOwn(body: "새 배너", senderName: "나")
        rig.timeline.advance(57.5)  // reset 전 타이머(1분)가 만기 — 새 배너를 닫으면 안 된다
        #expect(rig.store.current?.isOwn == true, "기준선: 지난 타이머는 세대로 버린다")
        rig.timeline.advance(2.5)
        #expect(rig.store.current == nil)

        await rig.store.refresh()   // 같은 계정: 기록은 키에 남아 있다
        #expect(rig.store.current == nil && rig.store.hides(messageID: "msg-1"))

        let inFlight = Task { await rig.store.refresh() }
        #expect(await mbWait { rig.calls("megaphone_inbox") == 3 })
        rig.store.reset()
        await inFlight.value
        #expect(rig.store.knownMessageIDs.isEmpty && rig.store.capability == .unknown, "reset 전에 떠난 응답은 버린다")

        rig.owner.switchAccount(to: mbOther)
        await rig.store.refresh()
        #expect(rig.store.current?.megaphoneID == "mega-1", "다음 계정은 앞 계정의 기록을 읽지 않는다")
    }

    // 없으면: 그룹 A 의 알림을 끈 사람에게 A 확성기가 와도(서버가 quiet:true) 맥 배너 창 · 폰 위 배너가 그대로 크게 뜨는 결함(NT-02 위반)이 초록.
    // quiet 를 디코드해 배너 값에 싣기만 하고 아무도 안 읽던 판(그룹 개편 검토 11-26)이 이 시험에서 빨강이다.
    @Test("그룹 알림 끔(quiet): 줄에 안 오른다 · 메시지함에서는 빠진다 · 본 것 기록 없음 · 기다리던 것도 빠진다 · 기준선: quiet 없음/false 는 뜬다")
    func quietMegaphoneSkipsBanner() async {
        // A. 먼저 온 것이 quiet — 건너뛰고 다음 것이 뜬다. 둘 다 메시지함에서는 빠진다(받은 기록 = 지난 확성기 목록).
        let mixed = mbReply([mbItem("msg-q", "mega-q", agoSeconds: 30, quiet: true),
                             mbItem("msg-n", "mega-n", agoSeconds: 20, quiet: false)])
        let rig = mbMake("quiet") { rpc, _, _ in rpc == "megaphone_inbox" ? mixed : nil }
        rig.store.suppressesBanner = { $0.quiet }   // 맥이 꽂는 술어(WorkTimerStore) — 폰은 안 꽂는다(아래 quietGroupMegaphoneSkipsBanner)
        await rig.store.refresh()
        #expect(rig.store.capability == .available)
        #expect(rig.store.current?.megaphoneID == "mega-n", "quiet 줄이 먼저 왔는데 띄웠다")
        #expect(rig.store.queue.isEmpty, "quiet 줄이 배너 줄에 올랐다")
        #expect(rig.store.hides(messageID: "msg-q") && rig.store.hides(messageID: "msg-n"),
                "quiet 라도 확성기 줄이다 — 메시지함 · 배지에서 빠져야 한다")
        #expect(rig.store.hasSeen(megaphoneID: "mega-q"), "본 것으로 적지 않으면 알림을 다시 켤 때 뒤늦게 뜬다")
        rig.timeline.advance(MegaphoneBannerRules.displaySeconds + MegaphoneBannerRules.gap)
        #expect(rig.store.current == nil, "quiet 줄이 다음 장으로 떴다")

        // 기준선: 같은 두 줄에 quiet 칸이 없으면(옛 서버 · legacy) 지금처럼 먼저 온 것부터 둘 다 뜬다.
        let legacy = mbReply([mbItem("msg-q", "mega-q", agoSeconds: 30), mbItem("msg-n", "mega-n", agoSeconds: 20)])
        let base = mbMake("quiet-base") { rpc, _, _ in rpc == "megaphone_inbox" ? legacy : nil }
        await base.store.refresh()
        #expect(base.store.current?.megaphoneID == "mega-q" && base.store.queue.map(\.megaphoneID) == ["mega-n"])

        // B. 줄에서 기다리던 확성기의 그룹 알림을 그 사이 껐다 — 다음 inbox 가 quiet 로 말하면 줄에서 빠진다(떠 있는 장은 그대로).
        let first = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 40), mbItem("msg-b", "mega-b", agoSeconds: 30)])
        let second = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 40, quiet: false),
                              mbItem("msg-b", "mega-b", agoSeconds: 30, quiet: true)])
        let later = mbMake("quiet-later") { rpc, _, index in
            guard rpc == "megaphone_inbox" else { return nil }
            return index == 0 ? first : second
        }
        later.store.suppressesBanner = { $0.quiet }
        await later.store.refresh()
        #expect(later.store.current?.megaphoneID == "mega-a" && later.store.queue.map(\.megaphoneID) == ["mega-b"])
        await later.store.refresh()
        #expect(later.store.current?.megaphoneID == "mega-a", "떠 있는 장을 걷었다")
        #expect(later.store.queue.isEmpty, "기다리던 확성기가 quiet 가 됐는데 줄에 남았다")
        later.timeline.advance(MegaphoneBannerRules.displaySeconds + MegaphoneBannerRules.gap)
        #expect(later.store.current == nil)
        #expect(later.store.hides(messageID: "msg-b"))

        // 합치기: 푸시 자리값(quiet 모름 = false)과 inbox(quiet) 는 어느 순서든 아는 쪽이 이긴다.
        let pushed = MegaphoneBanner(messageID: nil, megaphoneID: "g", senderID: nil, senderName: "푸시", senderAvatarURL: nil,
                                     body: "말", createdAt: mbWall0)
        var inbox = pushed
        inbox.messageID = "m"
        inbox.quiet = true
        #expect(pushed.merged(with: inbox).quiet && inbox.merged(with: pushed).quiet)
        #expect(!pushed.merged(with: pushed).quiet, "기준선: 둘 다 모르면 false")
    }

    // 없으면: 서버가 sender 키를 from_user 로 내리거나 한 줄이 깨졌을 때 inbox 가 통째로 실패해 배너도 필터도 죽는 결함이 초록.
    @Test("전선: inbox 한 줄이 깨져도 나머지 · from_user · 밀리초 · 표식 떼기 · info/전송의 새 키")
    func wireDecoding() async throws {
        let rows: [[String: Any]] = [
            ["megaphone_id": "mega-x", "body": "id 없음", "created_epoch": 1],
            ["message_id": "msg-2", "megaphone_id": "mega-2", "from_user": mbOther, "sender_display_name": "",
             "body": "📢 표식이 남은 본문", "created_epoch": (mbWall0.timeIntervalSince1970 - 10) * 1000],
            ["message_id": "msg-3", "megaphone_id": "mega-3", "body": "📢 ", "created_epoch": 1],
        ]
        let body = mbJSON(rows)
        let rig = mbMake("wire") { rpc, _, _ in rpc == "megaphone_inbox" ? GomokuStubProtocol.Reply(body: body) : nil }
        let banners = try await rig.owner.service.fetchMegaphoneInbox(accessToken: "t")
        #expect(banners.count == 1)
        let banner = try #require(banners.first)
        #expect(banner.messageID == "msg-2" && banner.senderID == mbOther && banner.senderName == "사용자")
        #expect(banner.body == "표식이 남은 본문")
        #expect(abs(banner.createdAt.timeIntervalSince(mbWall0) + 10) < 0.001, "밀리초 epoch 도 같은 시각")
        let sent = try #require(GomokuStubProtocol.calls(host: rig.host, rpc: "megaphone_inbox").first)
        #expect(sent.json["p_hours"] as? Int == 24)

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let iso = ISO8601DateFormatter()
        let item = try decoder.decode(MegaphoneInboxItem.self, from: Data(
            #"{"message_id":"m","megaphone_id":"g","sender_id":"s","body":"안녕","created_at":"2027-01-15T08:00:00Z"}"#.utf8))
        #expect(item.banner(parsingDate: { iso.date(from: $0) })?.createdAt == iso.date(from: "2027-01-15T08:00:00Z"))
        #expect(item.banner(parsingDate: { _ in nil }) == nil, "시각을 모르면 지어내지 않는다")

        let info = try decoder.decode(MegaphoneInfoResponse.self, from: Data(
            #"{"status":"ok","price":30,"recipients":9,"cooldown_remaining_seconds":250,"global_cooldown_seconds":300,"global_cooldown_remaining_seconds":250,"cooldown_scope":"global"}"#.utf8))
        #expect(info.globalCooldownSeconds == 300 && info.globalCooldownRemainingSeconds == 250 && info.cooldownScope == "global")
        let global = try decoder.decode(MegaphoneSendResponse.self, from: Data(
            #"{"status":"cooldown","retry_after_seconds":200,"cooldown_seconds":300,"scope":"global"}"#.utf8))
        #expect(MegaphoneSendOutcome(response: global) == .cooldown(retryAfterSeconds: 200, scope: .global))
        let old = try decoder.decode(MegaphoneSendResponse.self, from: Data(
            #"{"status":"cooldown","retry_after_seconds":200}"#.utf8))
        #expect(MegaphoneSendOutcome(response: old) == .cooldown(retryAfterSeconds: 200), "기준선: scope 없는 옛 서버는 사람당")
        #expect(MegaphoneSendOutcome(response: old) != .cooldown(retryAfterSeconds: 200, scope: .global))
    }

    // 없으면: 앱 전체 대기를 "N분 뒤에 다시 보낼 수 있어요"(내 탓처럼)로 말하거나, 둘 중 짧은 쪽 시간을 말하는 결함이 초록.
    @Test("작성 문구: 앱 전체 대기 '다음 확성기까지 N분' · 긴 쪽 · 같으면 앱 전체 · '화면에 떠요' — 작성 화면이 그 줄을 쓴다")
    func composerTexts() async {
        #expect(MegaphoneText.globalCooldown(seconds: 1) == "다음 확성기까지 1분")
        #expect(MegaphoneText.globalCooldown(seconds: 61) == "다음 확성기까지 2분")
        #expect(MegaphoneText.globalCooldown(seconds: 300) == "다음 확성기까지 5분")
        #expect(MegaphoneText.cooldownLine(remaining: 400, globalRemaining: 200) == "7분 뒤에 다시 보낼 수 있어요")
        #expect(MegaphoneText.cooldownLine(remaining: 250, globalRemaining: 250) == "다음 확성기까지 5분")
        #expect(MegaphoneText.cooldownLine(remaining: 0, globalRemaining: 0) == nil)
        #expect(MegaphoneText.reach(recipients: 9) == "지금 보내면 9명의 화면에 떠요")
        for text in [MegaphoneText.globalCooldown(seconds: 120), MegaphoneText.reach(recipients: 3), MegaphoneText.explainer] {
            for word in mbForbidden { #expect(!text.contains(word), "사용자 문구에 금지어 \(word): \(text)") }
        }

        // 부르는 자리: 작성 화면 한 줄(infoLine) · 첫 단계 거절(requestSend) · 전송 응답(apply)이 같은 판정을 쓴다.
        let rig = mbMake("texts") { _, _, _ in nil }
        let mega = MegaphoneStore(host: rig.owner)
        mega.clock = { rig.timeline.now }
        mega.applyInfo(MegaphoneInfoResponse(price: 30, cooldownSeconds: 600, cooldownRemainingSeconds: 250, recipients: 9,
                                             globalCooldownSeconds: 300, globalCooldownRemainingSeconds: 250,
                                             cooldownScope: "global"))
        #expect(mega.infoLine(now: rig.timeline.now) == "다음 확성기까지 5분")
        mega.setDraft("안녕")
        mega.requestSend()
        #expect(mega.notice == "다음 확성기까지 5분" && !mega.isConfirming)
        mega.applyInfo(MegaphoneInfoResponse(price: 30, cooldownSeconds: 600, cooldownRemainingSeconds: 400, recipients: 9,
                                             globalCooldownSeconds: 300, globalCooldownRemainingSeconds: 200,
                                             cooldownScope: "self"))
        #expect(mega.infoLine(now: rig.timeline.now) == "7분 뒤에 다시 보낼 수 있어요", "사람당이 더 길면 사람당 문구")
        mega.applyInfo(MegaphoneInfoResponse(price: 30, cooldownSeconds: 600, cooldownRemainingSeconds: 125, recipients: 9))
        #expect(mega.infoLine(now: rig.timeline.now) == "3분 뒤에 다시 보낼 수 있어요", "기준선: 옛 서버(새 키 없음)는 지금 문구")
        mega.applyInfo(MegaphoneInfoResponse(price: 30, cooldownSeconds: 600, cooldownRemainingSeconds: 0, recipients: 9,
                                             globalCooldownSeconds: 300, globalCooldownRemainingSeconds: 0))
        #expect(mega.infoLine(now: rig.timeline.now) == "지금 보내면 9명의 화면에 떠요")

        mega.apply(MegaphoneSendResponse(status: "cooldown", retryAfterSeconds: 200, scope: "global"), requestID: "r1")
        #expect(mega.notice == "다음 확성기까지 4분")
        #expect(mega.infoLine(now: rig.timeline.now) == "다음 확성기까지 4분")
        mega.apply(MegaphoneSendResponse(status: "cooldown", retryAfterSeconds: 200), requestID: "r2")
        #expect(mega.notice == "4분 뒤에 다시 보낼 수 있어요", "기준선: scope 없는 응답은 사람당 문구")
    }
}

// MARK: - 받은 배너 ··· (신고 · 차단 — 결재 #d_UMZl7FceLmbN · 대표 #d_XUlH4NKXHOvx · SPEC megaphone-report-1212 §5-1 · §9 · §12)

private let mbThird = "00000000-0000-0000-0000-0000000000d4"

@MainActor
@Suite("확성기 배너 코어 — ··· 메뉴 붙들기 · 그 배너만 닫기 · 보낸 사람 빼기 · 알림 눌러 다시 띄우기 · 메뉴 표")
struct MegaphoneBannerMenuTests {
    // 없으면: 메뉴를 열어 둔 채 1분이 지나 배너와 함께 메뉴가 사라지거나, ··· 를 누르고 뗀 손짓이 3초 시계를 다시 거는 결함이 초록.
    @Test("붙들기: 열린 동안 시계가 안 끝남 · 그동안 누르고 뗌(resume)은 무시 · 닫으면 남은 시간과 3초 중 긴 쪽 · 기준선: 안 붙들면 resume 이 다시 센다")
    func menuHoldPausesAndIgnoresResume() async {
        let item = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 10)])
        let rig = mbMake("hold") { rpc, _, _ in rpc == "megaphone_inbox" ? item : nil }
        await rig.store.refresh()
        #expect(rig.store.current?.megaphoneID == "mega-a")
        rig.timeline.advance(1)
        rig.store.pauseTimer()                       // ··· 를 누르는 손가락(카드 손짓)
        rig.store.holdForMenu(true, megaphoneID: "mega-a")
        rig.store.resumeTimer()                      // 손가락을 뗌 — 메뉴가 열려 있으니 무시
        #expect(rig.store.isMenuHeld && rig.store.isTimerPaused, "메뉴가 열렸는데 시계가 다시 돈다")
        rig.timeline.advance(58)
        #expect(rig.store.current?.megaphoneID == "mega-a", "메뉴가 열린 채 배너가 사라졌다")
        rig.store.holdForMenu(false, megaphoneID: "mega-a")
        #expect(!rig.store.isMenuHeld && !rig.store.isTimerPaused)
        rig.timeline.advance(58.9)
        #expect(rig.store.current != nil, "남은 59초를 센다")
        rig.timeline.advance(0.1)
        #expect(rig.store.current == nil)

        // 기준선: 붙들기 없이 누르고 떼면 바로 다시 센다(지금 규칙).
        let base = mbMake("hold-base") { rpc, _, _ in rpc == "megaphone_inbox" ? item : nil }
        await base.store.refresh()
        base.store.pauseTimer()
        base.store.resumeTimer()
        #expect(!base.store.isTimerPaused && !base.store.isMenuHeld)
    }

    // 없으면: SwiftUI 메뉴처럼 닫힘 알림이 안 오면 깃발이 남아 배너가 영영 안 닫히는 결함이 초록.
    @Test("상한: 닫힘 알림이 없어도 60초 뒤 저절로 풀려 다시 센다 · 다른 id 붙들기는 무시")
    func menuHoldCapsAtDisplaySeconds() async {
        let item = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 10)])
        let rig = mbMake("hold-cap") { rpc, _, _ in rpc == "megaphone_inbox" ? item : nil }
        await rig.store.refresh()
        rig.store.holdForMenu(true, megaphoneID: "mega-other")
        #expect(!rig.store.isMenuHeld && rig.store.menuHeldMegaphoneID == nil, "떠 있지 않은 확성기로 붙들었다")
        rig.timeline.advance(10)
        rig.store.holdForMenu(true, megaphoneID: "mega-a")
        rig.timeline.advance(MegaphoneBannerRules.displaySeconds - 0.1)
        #expect(rig.store.isMenuHeld && rig.store.current != nil)
        rig.timeline.advance(0.1)
        #expect(!rig.store.isMenuHeld && !rig.store.isTimerPaused, "60초가 지나도 붙들기가 안 풀렸다")
        rig.timeline.advance(49.9)
        #expect(rig.store.current != nil, "남은 50초를 센다")
        rig.timeline.advance(0.1)
        #expect(rig.store.current == nil)
    }

    // 없으면: 고르며 카드가 빠져 닫힘 알림이 안 온 붙들기가 다음 배너로 새어, 다음 배너가 시트 · 대결 화면 위에 저절로 안 닫히고 남는 결함이 초록.
    @Test("새지 않음: 닫기 · 미룸 · reset 뒤 붙들기가 꺼지고 다음 장은 1분 뒤 닫힌다")
    func menuHoldDoesNotLeak() async {
        let items = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 30), mbItem("msg-b", "mega-b", agoSeconds: 20),
                             mbItem("msg-c", "mega-c", agoSeconds: 10)])
        let rig = mbMake("hold-leak") { rpc, _, _ in rpc == "megaphone_inbox" ? items : nil }
        let deferred = MBFlag(false)
        rig.store.isBannerDeferred = { deferred.value }
        await rig.store.refresh()
        rig.store.holdForMenu(true, megaphoneID: "mega-a")
        rig.store.dismissCurrent()
        #expect(rig.store.menuHeldMegaphoneID == nil, "닫았는데 붙들기가 남았다")
        rig.timeline.advance(MegaphoneBannerRules.gap)
        #expect(rig.store.current?.megaphoneID == "mega-b" && !rig.store.isMenuHeld)
        rig.store.resumeTimer()
        rig.timeline.advance(MegaphoneBannerRules.displaySeconds)
        #expect(rig.store.current == nil, "다음 장이 1분 뒤에 안 닫혔다 — 붙들기가 샜다")

        rig.timeline.advance(MegaphoneBannerRules.gap)
        #expect(rig.store.current?.megaphoneID == "mega-c")
        rig.store.holdForMenu(true, megaphoneID: "mega-c")
        deferred.value = true
        rig.store.deferralChanged()
        #expect(rig.store.current == nil && rig.store.menuHeldMegaphoneID == nil, "미뤄 내렸는데 붙들기가 남았다")
        deferred.value = false
        rig.store.deferralChanged()
        #expect(rig.store.current?.megaphoneID == "mega-c" && !rig.store.isMenuHeld)
        rig.timeline.advance(MegaphoneBannerRules.displaySeconds)
        #expect(rig.store.current == nil, "미룸에서 돌아온 장이 1분 뒤에 안 닫혔다")

        rig.timeline.advance(MegaphoneBannerRules.gap)
        rig.store.presentOwn(body: "하나 더", senderName: "나")
        rig.store.holdForMenu(true, megaphoneID: rig.store.current?.megaphoneID ?? "")
        #expect(rig.store.isMenuHeld)
        rig.store.reset()
        #expect(rig.store.menuHeldMegaphoneID == nil && !rig.store.isMenuHeld)
    }

    // 없으면: 메뉴를 연 뒤 다음 장으로 바뀐 채 고르면 **다른 사람의** 배너가 닫히는 결함이 초록(SPEC §12-3).
    @Test("dismiss(megaphoneID:): 그 확성기가 떠 있을 때만 닫는다 · 다른 배너는 그대로 · 줄에 되돌아가 있던 같은 확성기는 뺀다")
    func dismissByIDClosesOnlyThatBanner() async {
        let items = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 30), mbItem("msg-b", "mega-b", agoSeconds: 20)])
        let rig = mbMake("dismiss-id") { rpc, _, _ in rpc == "megaphone_inbox" ? items : nil }
        let deferred = MBFlag(false)
        rig.store.isBannerDeferred = { deferred.value }
        await rig.store.refresh()
        rig.store.dismiss(megaphoneID: "mega-zzz")
        #expect(rig.store.current?.megaphoneID == "mega-a", "다른 확성기 id 로 지금 배너를 닫았다")
        rig.store.dismiss(megaphoneID: "mega-a")
        #expect(rig.store.current == nil)
        rig.timeline.advance(MegaphoneBannerRules.gap)
        #expect(rig.store.current?.megaphoneID == "mega-b")

        // 메뉴를 연 채 미룸으로 줄에 되돌아갔다 → 고르면 줄에서도 빠진다(시트를 닫는 순간 같은 배너가 또 뜨지 않게).
        deferred.value = true
        rig.store.deferralChanged()
        #expect(rig.store.queue.first?.megaphoneID == "mega-b")
        rig.store.dismiss(megaphoneID: "mega-b")
        deferred.value = false
        rig.store.deferralChanged()
        #expect(rig.store.current == nil && rig.store.queue.isEmpty && rig.store.hasSeen(megaphoneID: "mega-b"))
    }

    // 없으면: 차단한 사람의 기다리던 확성기가 차단 직후 또 뜨는 결함이 초록.
    @Test("dropSender: 그 사람 것은 줄에서 빠지고(대소문자 무시) 떠 있으면 닫힘 · 다른 사람 것은 남음")
    func dropSenderRemovesOnlyThatPerson() async {
        let items = mbReply([mbItem("msg-a", "mega-a", agoSeconds: 30, sender: mbOther),
                             mbItem("msg-b", "mega-b", agoSeconds: 20, sender: mbThird),
                             mbItem("msg-c", "mega-c", agoSeconds: 10, sender: mbOther)])
        let rig = mbMake("drop") { rpc, _, _ in rpc == "megaphone_inbox" ? items : nil }
        await rig.store.refresh()
        #expect(rig.store.current?.megaphoneID == "mega-a" && rig.store.queue.map(\.megaphoneID) == ["mega-b", "mega-c"])
        rig.store.dropSender(mbOther.uppercased())
        #expect(rig.store.current == nil, "차단한 사람의 떠 있는 배너가 안 닫혔다")
        #expect(rig.store.queue.map(\.megaphoneID) == ["mega-b"], "기준선: 다른 사람 것은 남는다")
        #expect(rig.store.hasSeen(megaphoneID: "mega-c"))
        rig.timeline.advance(MegaphoneBannerRules.gap)
        #expect(rig.store.current?.megaphoneID == "mega-b")
        rig.store.dropSender(mbOther)
        #expect(rig.store.current?.megaphoneID == "mega-b", "다른 사람의 떠 있는 배너를 닫았다")
    }

    // 없으면: 앱을 열어 배너로 이미 본 확성기의 알림을 나중에 누르면 아무 일도 없어, 지난 목록이 빠진 뒤 그 글을 신고할 곳이 없는 결함이 초록(SPEC §12-1).
    @Test("reopen: 알림을 누르면 본 것이어도 다시 뜬다 · 기준선: 앱 앞 푸시(reopen 아님)는 안 뜬다 · 차단한 사람 · 24시간 밖은 reopen 이어도 안 뜬다")
    func reopenFromTappedNotification() async {
        let rig = mbMake("reopen") { _, _, _ in nil }
        rig.store.presentFromPush(megaphoneID: "mega-r", senderName: "보낸이", body: "📢 다시 볼 글", senderID: mbOther,
                                  createdAt: mbWall0.addingTimeInterval(-3_600))
        #expect(rig.store.current?.megaphoneID == "mega-r")
        rig.store.dismissCurrent()
        rig.timeline.advance(MegaphoneBannerRules.gap)
        #expect(rig.store.hasSeen(megaphoneID: "mega-r"))

        rig.store.presentFromPush(megaphoneID: "mega-r", senderName: "보낸이", body: "📢 다시 볼 글", senderID: mbOther,
                                  createdAt: mbWall0.addingTimeInterval(-3_600))
        #expect(rig.store.current == nil, "기준선: 본 것은 앱 앞 푸시로 다시 안 뜬다")
        rig.store.presentFromPush(megaphoneID: "mega-r", senderName: "보낸이", body: "📢 다시 볼 글", senderID: mbOther,
                                  createdAt: mbWall0.addingTimeInterval(-3_600), reopen: true)
        #expect(rig.store.current?.megaphoneID == "mega-r", "알림을 눌렀는데 본 확성기가 안 뜬다")
        rig.store.dismissCurrent()
        rig.timeline.advance(MegaphoneBannerRules.gap)

        rig.store.isSenderBlocked = { $0 == mbOther }
        rig.store.presentFromPush(megaphoneID: "mega-r", senderName: "보낸이", body: "📢 다시 볼 글", senderID: mbOther,
                                  createdAt: mbWall0.addingTimeInterval(-3_600), reopen: true)
        #expect(rig.store.current == nil && rig.store.queue.isEmpty, "차단한 사람의 확성기를 다시 띄웠다")
        rig.store.isSenderBlocked = { _ in false }
        rig.store.presentFromPush(megaphoneID: "mega-r", senderName: "보낸이", body: "📢 다시 볼 글", senderID: mbOther,
                                  createdAt: mbWall0.addingTimeInterval(-25 * 3_600), reopen: true)
        #expect(rig.store.current == nil, "24시간 밖인데 다시 띄웠다")
    }

    // 없으면: 내 배너 · 보낸 사람 모름에 ··· 가 서서 나를 신고하거나 'invalid' 로 끝나는 결함, 메뉴를 연 뒤 바뀐 장의 사람을 신고하는 결함이 초록.
    @Test("메뉴 표(§3-1): 남의 글 [신고, 차단] · isOwn · 내 id(대문자) · 보낸 사람 없음 · local- 는 [] · 메시지 id 없음은 사람 신고 · 고를 때 대상 = 연 배너(같은 id 면 최신 값)")
    func actionTable() {
        let now = mbWall0
        func banner(_ id: String = "mega-x", messageID: String? = "msg-x", sender: String? = mbOther, own: Bool = false) -> MegaphoneBanner {
            MegaphoneBanner(messageID: messageID, megaphoneID: id, senderID: sender, senderName: "하늘", senderAvatarURL: nil,
                            body: "오늘 6시에 같이 저녁 드실 분 계세요?", createdAt: now, isOwn: own)
        }
        #expect(MegaphoneBannerActions.items(for: banner(), me: mbMe) == [.report, .block])
        #expect(MegaphoneBannerActions.items(for: banner(own: true), me: mbMe).isEmpty)
        #expect(MegaphoneBannerActions.items(for: banner(sender: mbMe.uppercased()), me: mbMe).isEmpty, "서버가 대문자로 줘도 내 글이다")
        #expect(MegaphoneBannerActions.items(for: banner(sender: nil), me: mbMe).isEmpty)
        #expect(MegaphoneBannerActions.items(for: banner(sender: " "), me: mbMe).isEmpty)
        #expect(MegaphoneBannerActions.items(for: banner("local-123"), me: mbMe).isEmpty)
        let target = MegaphoneBannerActions.target(for: banner(), me: mbMe)
        #expect(target == MegaphoneBannerTarget(megaphoneID: "mega-x", peerID: mbOther, peerName: "하늘", messageID: "msg-x",
                                                body: "오늘 6시에 같이 저녁 드실 분 계세요?"))
        let pushOnly = MegaphoneBannerActions.target(for: banner(messageID: nil), me: mbMe)
        #expect(pushOnly != nil && pushOnly?.messageID == nil, "메시지 id 없음은 사람 신고로 접힌다(대상은 선다)")
        #expect(MegaphoneBannerActions.target(for: banner(messageID: ""), me: mbMe)?.messageID == nil)

        let opened = banner(messageID: nil)
        let refreshed = banner(messageID: "msg-filled")
        #expect(MegaphoneBannerActions.chosen(opened: opened, current: refreshed).messageID == "msg-filled", "같은 확성기면 채워진 최신 값")
        let other = banner("mega-other", sender: mbThird)
        #expect(MegaphoneBannerActions.chosen(opened: opened, current: other) == opened, "바뀐 장을 대상으로 읽었다")
        #expect(MegaphoneBannerActions.chosen(opened: opened, current: nil) == opened)
        #expect(MegaphoneBannerAction.allCases == [.report, .block], "메뉴는 두 줄(대표 #d_XUlH4NKXHOvx)")
    }
}
