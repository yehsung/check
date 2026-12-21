import AppKit
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 크리스마스 근무 미션 → 순록 아잉이(대표 2026-11-23 #d_NIXcpCrxw7xF "근무 미션 · 12-14~25 · 맥 먼저" — 기간 안 근무 20시간이면 [받기]).
//
// 여기서 잰다:
//  A 디코드 — `event_missions` 정상 · 빈 · 망가진 항목(그 항목만 버림) · 키 없음(옛 서버) · 배열 아님 · 같은 키 둘 · 모르는 state.
//  B 줄 상태 다섯 — 진행 중 · 채움 · 받음 · 끝남 못 채움 · 끝남 채움(+ 시간 숫자 · 막대 · 받음 끈적) · 렌더(높이 56 · 서로 다른 그림 ·
//    [받기] 그라데이션 · 끝남 흐림).
//  C 받기 — 요청 {p_key, p_protocol 12} · 응답 어휘 여덟 + 모르는 낱말 · 어휘별 안내 · 스토어 길(성공 연출 · 안내줄 · 상점 다시 읽기 ·
//    실패 안내 · 마감 뒤 안내줄 · 두 번 눌러도 한 번 · 함수 없는 서버는 이벤트만 접음).
//  D 잠긴 칸 — 캡션 '크리스마스 이벤트' · 도움말 날짜 경계(12-25 23:59:59 / 12-26 00:00 KST) · 스토어 안내가 시계를 쓴다 · 카드 폭.
//  E 옛 줄 — `character_missions`(개발 아잉이) · 누적 받을 것 수 · 누적 절은 이벤트가 와도 그대로.
//  F 미션 화면 — 맨 위 묶음(소스 순서 · 그림의 위치) · 배선(맥락이 event_mission_claim 을 부른다) · 배지 · 창 높이 그대로.
// 실네트워크 없음(호스트별 스텁) · 창 없음(ImageRenderer 만) · 숫자는 서버 초안(reindeer_aing_event.sql)의 계약 값이다.

// MARK: - 픽스처

enum REMFixture {
    static let key = ReindeerAingEvent.missionKey
    static let reindeer = ReindeerAingArt.characterID
    /// 2026-12-20 12:00 KST(기간 중 한 순간).
    static let during = Date(timeIntervalSince1970: 1_797_735_600)

    /// `event_missions[]` 항목 하나(서버 초안 `event_missions__status` 의 모양 그대로 — 시각은 "+09:00" 글자).
    static func event(progress: Int, state: String = "open", achieved: Bool, claimed: Bool = false,
                      key: String = key, sort: Int = 10) -> String {
        """
        {"key": "\(key)", "character_id": "\(reindeer)", "title": "크리스마스 근무 미션", "subtitle": "12월 14일~25일에 20시간 근무하기",
         "target_seconds": 72000, "progress_seconds": \(progress), "starts_at": "2026-12-14T00:00:00+09:00",
         "ends_at": "2026-12-26T00:00:00+09:00", "claim_until": "2027-01-01T00:00:00+09:00", "state": "\(state)",
         "achieved": \(achieved), "claimed": \(claimed), "sort": \(sort)}
        """
    }

    /// 개발 아잉이 픽스처(루비 미션 하나 + 선택 캐릭터 줄) 위에 `event_missions` 를 날것 글자로 붙인다(nil = 키 없음 — 옛 서버).
    static func status(eventsRaw: String?, character: String? = nil, extra: String = "") -> String {
        V0381MissionFixture.status(character: character,
                                   extra: (eventsRaw.map { ", \"event_missions\": \($0)" } ?? "") + extra)
    }

    static func status(events: [String], character: String? = nil, extra: String = "") -> String {
        status(eventsRaw: "[\(events.joined(separator: ", "))]", character: character, extra: extra)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try V0381MissionFixture.decode(type, json)
    }

    static func mission(progress: Int, state: String = "open", achieved: Bool, claimed: Bool = false) throws -> EventMission {
        try #require(try decode(AchievementStatus.self, status(events: [event(progress: progress, state: state, achieved: achieved,
                                                                              claimed: claimed)])).eventMissions.first)
    }

    /// 받기 응답(상태 모양 + status · claimed_now · 선택 min_protocol).
    static func claimResponse(_ outcome: String, events: [String], claimedNow: String = "[]", minProtocol: Int? = nil) -> String {
        status(events: events, extra: ", \"status\": \"\(outcome)\", \"claimed_now\": \(claimedNow)"
               + (minProtocol.map { ", \"min_protocol\": \($0)" } ?? ""))
    }

    static let claimedNowReindeer = #"[{"key": "xmas2026_work20", "title": "크리스마스 근무 미션", "character_id": "aing_reindeer"}]"#
}

private func remChild(_ label: String, of value: Any) -> Any? {
    Mirror(reflecting: value).children.first { $0.label == label }?.value
}

private enum REMError: Error { case renderFailed }

/// 두 굳은 그림의 견줌(`CheckRenderDiff`). 못 견주면 throw.
private func remDiff(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) throws -> CheckRenderDiff {
    guard let ca = a.cgImage, let cb = b.cgImage, let diff = CheckRenderDiff(ca, cb) else { throw REMError.renderFailed }
    return diff
}

@MainActor
private func remBitmap(_ view: some View) throws -> NSBitmapImageRep {
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: 2) else { throw REMError.renderFailed }
    return bitmap
}

private func remCount(_ bitmap: NSBitmapImageRep, x: ClosedRange<CGFloat>? = nil, _ match: (Int, Int, Int) -> Bool) -> Int {
    guard let data = bitmap.bitmapData else { return 0 }
    let spp = bitmap.samplesPerPixel
    let x0 = max(0, Int((x?.lowerBound ?? 0) * 2)), x1 = min(bitmap.pixelsWide - 1, Int((x?.upperBound ?? 10_000) * 2))
    var count = 0
    for py in 0..<bitmap.pixelsHigh {
        let row = data + py * bitmap.bytesPerRow
        for px in x0...x1 {
            let o = px * spp
            if match(Int(row[o]), Int(row[o + 1]), Int(row[o + 2])) { count += 1 }
        }
    }
    return count
}

/// 받기 버튼 그라데이션의 섞인 색(MissionClaimAll 의 자와 같다).
private func remGradientPixels(_ bitmap: NSBitmapImageRep) -> Int {
    remCount(bitmap) { r, g, b in
        guard r > 60, r < 120, g > 150, b > 0 else { return false }
        let ratio = Double(g) / Double(b)
        return ratio >= 0.8 && ratio <= 1.15
    }
}

/// 증거 PNG 폴더(`CHECK_REINDEER_EVENT_EVIDENCE_DIR`). 없으면 안 쓴다.
private let remEvidenceDir: URL? = ProcessInfo.processInfo.environment["CHECK_REINDEER_EVENT_EVIDENCE_DIR"]
    .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }

private func remSave(_ bitmap: NSBitmapImageRep, _ name: String) {
    guard let dir = remEvidenceDir, let png = bitmap.representation(using: .png, properties: [:]) else { return }
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent(name))
}

/// 스텁 호스트에 붙은 스토어(V0355 스토어 — 세션 · 팀 · 고정 시계). 조회 · 받기마다 응답을 고른다(호출 순번 0부터).
@MainActor
private func remStore(_ label: String,
                      status: @escaping @Sendable (Int) -> GomokuStubProtocol.Reply,
                      claim: @escaping @Sendable (Int) -> GomokuStubProtocol.Reply = { _ in .init(status: 500, body: "{}") },
                      function: String = #function) -> (WorkTimerStore, String) {
    let host = V0355WeeklyStoreTests.host("rem-\(label)")
    GomokuStubProtocol.register(host: host) { rpc, _, index in
        switch rpc {
        case "achievements_status": return status(index)
        case "event_mission_claim": return claim(index)
        default: return nil
        }
    }
    let store = V0355WeeklyStoreTests.store(host: host, label: "rem-\(label)", clock: V0355Clock(REMFixture.during), function: function)
    store.isMenuPresented = true
    store.isMissionPanelVisible = true
    return (store, host)
}

private func remCalls(_ host: String, _ rpc: String) -> [GomokuStubProtocol.Call] { GomokuStubProtocol.calls(host: host, rpc: rpc) }

// MARK: - A 디코드

@Suite struct ReindeerEventMissionDecodeTests {
    @Test("정상: 항목 하나 → 키 · 캐릭터 · 서버 글자 · 목표 20시간 · 진행 · 시각(+09:00) · open · sort")
    func decodesNormal() throws {
        let status = try REMFixture.decode(AchievementStatus.self,
                                           REMFixture.status(events: [REMFixture.event(progress: 25_300, achieved: false)]))
        let row = try #require(status.eventMissions.first)
        #expect(status.eventMissions.count == 1 && status.eventRows.map(\.key) == [REMFixture.key])
        #expect(row.key == "xmas2026_work20" && row.characterID == "aing_reindeer")
        #expect(row.title == "크리스마스 근무 미션" && row.subtitle == "12월 14일~25일에 20시간 근무하기")
        #expect(row.targetSeconds == 72_000 && row.progressSeconds == 25_300 && row.targetHours == 20 && row.progressHours == 7)
        #expect(row.startsAt == ReindeerAingEvent.startsAt && row.endsAt == ReindeerAingEvent.endsAt
                && row.claimUntil == ReindeerAingEvent.claimUntil, "시각 글자를 못 읽었다 — \(String(describing: row.startsAt))")
        #expect(row.phase == .open && row.sort == 10 && !row.achieved && !row.claimed)
        // 루비 미션 · 다른 칸은 그대로.
        #expect(status.missions.map(\.key) == ["todo3"] && status.rubyBalance == 100 && status.streakDays == 3)
        // 소수 초가 붙은 시각도 읽는다(서버 설정이 바뀌어도).
        let fractional = try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: [
            REMFixture.event(progress: 0, achieved: false).replacingOccurrences(of: "2026-12-14T00:00:00+09:00", with: "2026-12-14T00:00:00.000+09:00")]))
        #expect(fractional.eventMissions.first?.startsAt == ReindeerAingEvent.startsAt)
    }

    @Test("빈 · 키 없음 · 배열 아님: 이벤트는 [] · 나머지 칸은 산다 · 받을 것 0")
    func decodesEmptyAndMissing() throws {
        for raw in ["[]", nil, "{}", "\"x\"", "null", "7"] as [String?] {
            let status = try REMFixture.decode(AchievementStatus.self, REMFixture.status(eventsRaw: raw))
            #expect(status.eventMissions.isEmpty && status.eventClaimable.isEmpty, "\(raw ?? "키 없음")")
            #expect(status.missions.map(\.key) == ["todo3"] && status.claimableCount == 1, "\(raw ?? "키 없음") 가 다른 칸을 깼다")
        }
    }

    @Test("망가진 항목은 그 항목만 버린다 — 키 · 캐릭터 · 제목 · 목표(0 · 문자) 없음 · 객체 아님 · null · 같은 키 둘은 앞의 것")
    func dropsBrokenItems() throws {
        let good = REMFixture.event(progress: 3_600, achieved: false)
        let broken = [
            #"{"character_id": "aing_reindeer", "title": "키 없음", "target_seconds": 72000}"#,
            #"{"key": "", "character_id": "aing_reindeer", "title": "빈 키", "target_seconds": 72000}"#,
            #"{"key": "a", "title": "캐릭터 없음", "target_seconds": 72000}"#,
            #"{"key": "b", "character_id": "aing_reindeer", "title": "  ", "target_seconds": 72000}"#,
            #"{"key": "c", "character_id": "aing_reindeer", "title": "목표 0", "target_seconds": 0}"#,
            #"{"key": "d", "character_id": "aing_reindeer", "title": "목표 글자", "target_seconds": "많이"}"#,
            #"{"key": "e", "character_id": "aing_reindeer", "title": "목표 없음"}"#,
            "5", "null", "\"문자\"", "[1, 2]",
        ]
        let duplicate = REMFixture.event(progress: 70_000, achieved: true, claimed: true)
        let status = try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: broken + [good, duplicate]))
        #expect(status.eventMissions.count == 1, "남은 항목: \(status.eventMissions.map(\.key))")
        #expect(status.eventMissions.first?.progressSeconds == 3_600, "같은 키 둘에서 뒤의 것이 이겼다")
        #expect(status.missions.count == 1)
        // 칸 하나가 틀린 항목(받음 · 달성 칸이 글자)은 산다 — 그 칸만 '아니다'.
        let odd = try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: [
            REMFixture.event(progress: 72_000, achieved: true).replacingOccurrences(of: "\"achieved\": true", with: "\"achieved\": \"yes\"")]))
        #expect(odd.eventMissions.first.map { !$0.achieved && !$0.isClaimable } == true, "모양 틀린 달성 칸으로 [받기]를 세웠다")
    }

    @Test("state: 'ended' 만 끝 · 모르는 낱말 · 없음은 기간 중 · 문자열 숫자 진행도 읽는다 · 받음이면 달성")
    func phaseAndLenientNumbers() throws {
        let ended = try REMFixture.mission(progress: 100, state: "ended", achieved: false)
        let weird = try REMFixture.mission(progress: 100, state: "paused", achieved: false)
        #expect(ended.phase == .ended && ended.isEnded && weird.phase == .open)
        let text = try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: [
            REMFixture.event(progress: 0, achieved: false).replacingOccurrences(of: "\"progress_seconds\": 0", with: "\"progress_seconds\": \"36000\"")]))
        #expect(text.eventMissions.first?.progressHours == 10)
        let claimedOnly = try REMFixture.mission(progress: 0, achieved: false, claimed: true)
        #expect(claimedOnly.achieved && claimedOnly.rowState == .claimed)
    }
}

// MARK: - B 줄 상태 다섯

@Suite struct ReindeerEventMissionRowStateTests {
    @Test("상태 다섯: 진행 중 · 채움 · 받음 · 끝남 못 채움 · 끝남 채움(= [받기] 그대로)")
    func fiveStates() throws {
        let progress = try REMFixture.mission(progress: 25_300, achieved: false)
        let filled = try REMFixture.mission(progress: 75_601, achieved: true)
        let claimed = try REMFixture.mission(progress: 75_601, achieved: true, claimed: true)
        let endedUnmet = try REMFixture.mission(progress: 71_999, state: "ended", achieved: false)
        let endedFilled = try REMFixture.mission(progress: 72_000, state: "ended", achieved: true)
        #expect(progress.rowState == .inProgress && !progress.isClaimable)
        #expect(filled.rowState == .claimable && filled.isClaimable)
        #expect(claimed.rowState == .claimed && !claimed.isClaimable)
        #expect(endedUnmet.rowState == .endedUnmet && !endedUnmet.isClaimable)
        #expect(endedFilled.rowState == .claimable && endedFilled.isClaimable, "끝났지만 채운 줄에서 [받기]가 사라졌다")
    }

    @Test("숫자: 'N/20시간'(내림 · 목표에서 자름) · 막대(채우면 1) · 71999초는 19시간(채웠다고 말하지 않는다)")
    func countAndFraction() throws {
        #expect(EventMissionCopy.count(try REMFixture.mission(progress: 25_300, achieved: false)) == "7/20시간")
        #expect(EventMissionCopy.count(try REMFixture.mission(progress: 0, achieved: false)) == "0/20시간")
        #expect(EventMissionCopy.count(try REMFixture.mission(progress: 71_999, achieved: false)) == "19/20시간")
        #expect(EventMissionCopy.count(try REMFixture.mission(progress: 90_000, achieved: true)) == "20/20시간")
        #expect(abs(try REMFixture.mission(progress: 36_000, achieved: false).fraction - 0.5) < 1e-9)
        #expect(try REMFixture.mission(progress: 10, achieved: true).fraction == 1)
        // 목표가 시간으로 나누어떨어지지 않아도 목표를 작게 말하지 않는다(올림).
        #expect(EventMission(key: "k", characterID: "c", title: "t", targetSeconds: 5_400).targetHours == 2)
    }

    @Test("받음은 끈적하다 — 늦게 온 옛 응답이 받은 줄에 [받기]를 다시 세우지 않는다 · 키가 다르면 건드리지 않는다")
    func stickyClaim() throws {
        let claimed = try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: [
            REMFixture.event(progress: 75_601, achieved: true, claimed: true)]))
        let stale = try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: [
            REMFixture.event(progress: 75_601, achieved: true, claimed: false),
            REMFixture.event(progress: 0, achieved: true, key: "other_event", sort: 20)]))
        let merged = stale.merged(over: claimed)
        #expect(merged.eventMissions.first { $0.key == REMFixture.key }?.rowState == .claimed, "받은 순록 줄에 [받기]가 다시 섰다")
        #expect(merged.eventMissions.first { $0.key == "other_event" }?.rowState == .claimable)
        #expect(stale.merged(over: nil) == stale)
    }
}

@MainActor
@Suite(.serialized) struct ReindeerEventMissionRenderTests {
    static func row(_ mission: EventMission, context: MissionClaimContext = MissionClaimContext()) throws -> NSBitmapImageRep {
        try remBitmap(EventMissionRowView(mission: mission).frame(width: 292).background(Color.black)
            .environment(\.missionClaim, context)
            .environment(\.colorScheme, .dark))
    }

    @Test("렌더: 다섯 상태 모두 56pt · 서로 다른 그림 · 채움 두 줄은 [받기] 그라데이션 · 끝남 못 채움은 흐리다 · 실패 안내는 부제 자리")
    func renderFiveStates() throws {
        let progress = try Self.row(try REMFixture.mission(progress: 25_300, achieved: false))
        let filled = try Self.row(try REMFixture.mission(progress: 75_601, achieved: true))
        let claimed = try Self.row(try REMFixture.mission(progress: 75_601, achieved: true, claimed: true))
        let endedUnmet = try Self.row(try REMFixture.mission(progress: 25_300, state: "ended", achieved: false))
        let endedFilled = try Self.row(try REMFixture.mission(progress: 72_000, state: "ended", achieved: true))
        let all = [("progress", progress), ("filled", filled), ("claimed", claimed), ("ended-unmet", endedUnmet), ("ended-filled", endedFilled)]
        for (name, bitmap) in all {
            #expect(bitmap.pixelsHigh == 112, "\(name) 줄 높이 \(bitmap.pixelsHigh / 2)pt")
            remSave(bitmap, "event-row-\(name).png")
        }
        for i in all.indices {
            for j in all.indices where j > i && !(all[i].0 == "filled" && all[j].0 == "ended-filled") {
                let diff = try remDiff(all[i].1, all[j].1)
                #expect(diff.looksDifferent, "\(all[i].0) 와 \(all[j].0) 가 같은 그림이다 — \(diff)")
            }
        }
        // 채움(기간 중) · 끝남 채움은 같은 [받기] 줄이다(서버가 마감 전까지 받아 준다).
        #expect(remGradientPixels(filled) > 200 && remGradientPixels(endedFilled) > 200, "[받기] 버튼이 안 섰다")
        #expect(remGradientPixels(progress) < 20 && remGradientPixels(claimed) < 20 && remGradientPixels(endedUnmet) < 20)
        // 끝남 · 못 채움은 흐리다 — 밝은 글자 픽셀이 진행 중 줄의 절반 아래.
        let bright: (Int, Int, Int) -> Bool = { r, g, b in r > 200 && g > 200 && b > 200 }
        #expect(remCount(endedUnmet, bright) * 2 < remCount(progress, bright),
                "끝난 줄이 흐리지 않다(\(remCount(endedUnmet, bright)) vs \(remCount(progress, bright)))")
        // 실패 안내(주황)는 부제 자리 — 버튼은 그대로.
        var failed = MissionClaimContext()
        failed.eventFailures = [REMFixture.key: EventMissionCopy.needsUpdate]
        let failedRow = try Self.row(try REMFixture.mission(progress: 75_601, achieved: true), context: failed)
        #expect(failedRow.pixelsHigh == 112 && remGradientPixels(failedRow) > 200)
        let failDiff = try remDiff(filled, failedRow)
        #expect(failDiff.looksDifferent, "실패 안내가 안 그려졌다 — \(failDiff)")
        remSave(failedRow, "event-row-failed.png")
        // 받은 줄에는 실패 안내가 안 선다(그 사이 다른 기기에서 받았다).
        let claimedFailed = try Self.row(try REMFixture.mission(progress: 75_601, achieved: true, claimed: true), context: failed)
        let claimedDiff = try remDiff(claimed, claimedFailed)
        #expect(claimedDiff.looksSame, "받은 줄에 실패 안내가 섰다 — \(claimedDiff)")
        // 떠 있으면 버튼이 흐려진다.
        var busy = MissionClaimContext()
        busy.eventInFlightKeys = [REMFixture.key]
        let busyRow = try Self.row(try REMFixture.mission(progress: 75_601, achieved: true), context: busy)
        #expect(remGradientPixels(busyRow) < remGradientPixels(filled), "떠 있는 받기 버튼이 흐려지지 않았다")
        // 받기 연출(캐릭터 '획득')은 이벤트 자리에 선다.
        var burst = MissionClaimContext()
        let target = MissionClaimBurst.eventTarget(key: REMFixture.key)
        burst.bursts = [target: MissionClaimBurst(serial: 1, target: target, amount: 0, characterID: REMFixture.reindeer)]
        burst.frozenBurstProgress = 0.45
        let burstRow = try Self.row(try REMFixture.mission(progress: 75_601, achieved: true, claimed: true), context: burst)
        let burstDiff = try remDiff(claimed, burstRow)
        #expect(burstDiff.looksDifferent, "이벤트 자리에 받기 연출이 안 섰다 — \(burstDiff)")
        remSave(burstRow, "event-row-burst.png")
    }

    @Test("묶음: 줄이 없으면 아무것도 안 그린다 · 있으면 머리 + 줄 · 높이 셈(머리 20 + 8 + 줄 56 + 뒤 간격 8)이 그림과 같다")
    func sectionHeight() throws {
        #expect(EventMissionSectionLayout.height(rowCount: 0) == 0)
        let one1: CGFloat = 92, two: CGFloat = 156   // 머리 20 + 8 + 줄 56 + 뒤 8 · 줄 둘이면 + 56 + 8
        #expect(EventMissionSectionLayout.height(rowCount: 1) == one1)
        #expect(EventMissionSectionLayout.height(rowCount: 2) == two)
        let one = try remBitmap(EventMissionSectionView(rows: [try REMFixture.mission(progress: 75_601, achieved: true)]).frame(width: 292))
        #expect(CGFloat(one.pixelsHigh) / 2 == EventMissionSectionLayout.height(rowCount: 1) - 8, "묶음 그림 높이 \(one.pixelsHigh / 2)pt")
        remSave(one, "event-section.png")
    }
}

// MARK: - C 받기

@Suite struct ReindeerEventMissionClaimWireTests {
    @Test("요청: POST /rest/v1/rpc/event_mission_claim {p_key, p_protocol} 둘 다 · 응답 어휘 여덟 · 모르는 낱말은 nil · min_protocol · claimed_now 캐릭터")
    func wire() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        let body = try #require(String(data: try encoder.encode(EventMissionClaimRequest(key: REMFixture.key,
                                                                                         protocolNumber: ShopWire.reindeerProtocol)),
                                       encoding: .utf8))
        #expect(body == #"{"p_key":"xmas2026_work20","p_protocol":12}"#)
        #expect(SupabaseWorkService.eventMissionClaimPath == "/rest/v1/rpc/event_mission_claim")
        let claimedEvent = REMFixture.event(progress: 75_601, achieved: true, claimed: true)
        let ok = try REMFixture.decode(EventMissionClaimResponse.self,
                                       REMFixture.claimResponse("ok", events: [claimedEvent], claimedNow: REMFixture.claimedNowReindeer))
        #expect(ok.outcome == .ok && ok.claimedCharacterIDs == ["aing_reindeer"] && ok.minProtocol == nil)
        #expect(ok.status.eventMissions.first?.rowState == .claimed && ok.status.claimedNowRuby == 0)
        let table: [(String, EventMissionClaimResponse.Outcome)] = [
            ("already", .already), ("not_met", .notMet), ("hidden", .hidden), ("unknown_key", .unknownKey),
            ("needs_update", .needsUpdate), ("not_open", .notOpen), ("closed", .closed),
        ]
        #expect(Set(table.map(\.1) + [.ok]) == Set(EventMissionClaimResponse.Outcome.allCases), "어휘 표가 모자라다")
        for (raw, expected) in table {
            let r = try REMFixture.decode(EventMissionClaimResponse.self, REMFixture.claimResponse(
                raw, events: [REMFixture.event(progress: 100, achieved: false)], minProtocol: raw == "needs_update" ? 12 : nil))
            #expect(r.outcome == expected && r.claimedCharacterIDs.isEmpty, "\(raw)")
            #expect(r.minProtocol == (raw == "needs_update" ? 12 : nil))
        }
        let weird = try REMFixture.decode(EventMissionClaimResponse.self, REMFixture.claimResponse("weird", events: []))
        #expect(weird.outcome == nil)
        // 상태 칸이 하나도 없는 응답도 죽지 않는다(어휘만).
        let bare = try REMFixture.decode(EventMissionClaimResponse.self, #"{"status": "closed"}"#)
        #expect(bare.outcome == .closed && bare.status.eventMissions.isEmpty)
    }

    @Test("어휘별 안내: ok · already · hidden 은 실패 아님 · needs_update 는 기존 업데이트 낱말 · 나머지는 짧은 말 · 모르는 낱말은 실패 문장")
    func failureCopy() {
        #expect(EventMissionCopy.claimFailure(.ok) == nil && EventMissionCopy.claimFailure(.already) == nil
                && EventMissionCopy.claimFailure(.hidden) == nil)
        #expect(EventMissionCopy.claimFailure(.needsUpdate) == RummyNoticeText.updateRequired)
        #expect(EventMissionCopy.claimFailure(.notOpen) == "아직 이벤트 전이에요")
        #expect(EventMissionCopy.claimFailure(.closed) == "받기 기간이 끝났어요")
        #expect(EventMissionCopy.claimFailure(.notMet) == "아직 다 못 채웠어요")
        #expect(EventMissionCopy.claimFailure(.unknownKey) == "지금은 받을 수 없어요")
        #expect(EventMissionCopy.claimFailure(nil) == AchievementNoticeText.claimFailedRow)
        // 줄 부제 자리(140pt 남짓)에 들어가는 길이 — 실패 문장(가장 긴 기존 문장)보다 길지 않다.
        for outcome in EventMissionClaimResponse.Outcome.allCases {
            if let text = EventMissionCopy.claimFailure(outcome) {
                #expect(text.count <= AchievementNoticeText.claimFailedRow.count, "\(text)")
            }
        }
    }
}

@MainActor
@Suite(.serialized) struct ReindeerEventMissionStoreTests {
    static let open = REMFixture.event(progress: 75_601, achieved: true)
    static let claimed = REMFixture.event(progress: 75_601, achieved: true, claimed: true)

    @Test("성공: 받기 한 번(p_protocol = 앱 능력 번호(순록 12 이상)) · 줄은 받음 · 이벤트 자리에 순록 연출 · 안내줄 · 상점 다시 읽기 · 배지 내려감")
    func claimOK() async throws {
        let statusBody = REMFixture.status(events: [Self.open])
        let okBody = REMFixture.claimResponse("ok", events: [Self.claimed], claimedNow: REMFixture.claimedNowReindeer)
        let (store, host) = remStore("ok", status: { _ in .init(body: statusBody) }, claim: { _ in .init(body: okBody) })
        await store.refreshAchievements(reason: .missionPanel)?.value
        #expect(store.eventMissionRows.map(\.rowState) == [.claimable])
        let badgeBefore = store.missionClaimableCount
        #expect(store.shopProtocolVersion >= ShopWire.reindeerProtocol, "이 빌드가 순록을 못 그린다(번호 \(store.shopProtocolVersion))")
        let task = try #require(store.claimEventMission(key: REMFixture.key))
        #expect(store.claimEventMission(key: REMFixture.key) == nil, "떠 있는 동안 두 번째 받기가 나갔다")
        await task.value
        let sent = remCalls(host, "event_mission_claim")
        #expect(sent.count == 1)
        #expect(sent.first?.json["p_key"] as? String == REMFixture.key && sent.first?.json["p_protocol"] as? Int == store.shopProtocolVersion,
                "본문: \(sent.first?.body ?? "")")
        #expect(store.eventMissionRows.map(\.rowState) == [.claimed] && store.eventMissionClaimFailures.isEmpty)
        #expect(store.eventMissionClaimsInFlight.isEmpty)
        let burst = try #require(store.missionClaimBursts[MissionClaimBurst.eventTarget(key: REMFixture.key)])
        #expect(burst.characterID == REMFixture.reindeer && burst.amount == 0)
        #expect(store.missionNotice == "순록 아잉이를 받았어요! [캐릭터]에서 입어 보세요", "\(store.missionNotice ?? "nil")")
        #expect(await V0354CoreStub.waitUntil { remCalls(host, "shop_state").count >= 1 }, "받은 뒤 상점(보유)을 다시 안 읽었다")
        #expect(store.missionClaimableCount == badgeBefore - 1)
    }

    @Test("거절 어휘마다 그 줄에 짧은 안내 · 연출 · 안내줄 없음 · already 는 안내 없이 받음 + 상점 다시 읽기 · hidden 은 조용")
    func claimRefusals() async throws {
        let progressEvent = REMFixture.event(progress: 25_300, achieved: false)
        let cases: [(outcome: String, after: String, failure: String?, state: EventMission.RowState)] = [
            ("needs_update", Self.open, RummyNoticeText.updateRequired, .claimable),
            ("not_open", Self.open, "아직 이벤트 전이에요", .claimable),
            ("not_met", progressEvent, "아직 다 못 채웠어요", .inProgress),
            ("unknown_key", Self.open, "지금은 받을 수 없어요", .claimable),
            ("hidden", progressEvent, nil, .inProgress),
            ("already", Self.claimed, nil, .claimed),
        ]
        for c in cases {
            let statusBody = REMFixture.status(events: [Self.open])
            let reply = REMFixture.claimResponse(c.outcome, events: [c.after], minProtocol: c.outcome == "needs_update" ? 12 : nil)
            let (store, host) = remStore("refuse-\(c.outcome)", status: { _ in .init(body: statusBody) }, claim: { _ in .init(body: reply) })
            await store.refreshAchievements(reason: .missionPanel)?.value
            await store.claimEventMission(key: REMFixture.key)?.value
            #expect(store.eventMissionClaimFailures[REMFixture.key] == c.failure, "\(c.outcome): \(store.eventMissionClaimFailures)")
            #expect(store.eventMissionRows.first?.rowState == c.state, "\(c.outcome)")
            #expect(store.missionClaimBursts.isEmpty, "\(c.outcome) 에 받기 연출이 섰다")
            #expect(store.missionNotice == nil, "\(c.outcome) 에 안내줄이 섰다: \(store.missionNotice ?? "")")
            if c.outcome == "already" {
                #expect(await V0354CoreStub.waitUntil { remCalls(host, "shop_state").count >= 1 }, "already 뒤 상점을 다시 안 읽었다")
            }
        }
    }

    @Test("받기 마감 뒤(closed · 항목 사라짐): 줄이 없어 안내줄로 한 번 말한다 · 묶음은 사라진다")
    func claimClosed() async throws {
        let statusBody = REMFixture.status(events: [Self.open])
        let reply = REMFixture.claimResponse("closed", events: [])
        let (store, _) = remStore("closed", status: { _ in .init(body: statusBody) }, claim: { _ in .init(body: reply) })
        await store.refreshAchievements(reason: .missionPanel)?.value
        await store.claimEventMission(key: REMFixture.key)?.value
        #expect(store.eventMissionRows.isEmpty && store.missionNotice == "받기 기간이 끝났어요")
    }

    @Test("네트워크 실패: 그 줄에 실패 문장 · 버튼은 그대로 · 다시 누르면 나가고 성공하면 내려간다 · 화면을 닫으면 비운다")
    func claimNetworkFailure() async throws {
        let statusBody = REMFixture.status(events: [Self.open])
        let okBody = REMFixture.claimResponse("ok", events: [Self.claimed], claimedNow: REMFixture.claimedNowReindeer)
        let (store, host) = remStore("network", status: { _ in .init(body: statusBody) },
                                     claim: { index in index == 0 ? .init(status: 500, body: #"{"message":"boom"}"#) : .init(body: okBody) })
        await store.refreshAchievements(reason: .missionPanel)?.value
        await store.claimEventMission(key: REMFixture.key)?.value
        #expect(store.eventMissionClaimFailures == [REMFixture.key: AchievementNoticeText.claimFailedRow])
        #expect(store.eventMissionRows.first?.rowState == .claimable)
        await store.claimEventMission(key: REMFixture.key)?.value
        #expect(remCalls(host, "event_mission_claim").count == 2 && store.eventMissionClaimFailures.isEmpty)
        store.eventMissionClaimFailures = [REMFixture.key: "x"]
        store.clearMissionClaimFailures()
        #expect(store.eventMissionClaimFailures.isEmpty)
    }

    @Test("함수 없는 서버(404): 이벤트 줄만 접는다 · 실패 안내 없음 · 누적 줄 · 절은 그대로")
    func claimMissingFunction() async throws {
        let statusBody = REMFixture.status(events: [Self.open])
        let (store, _) = remStore("missing", status: { _ in .init(body: statusBody) }, claim: { _ in .init(status: 404, body: "") })
        await store.refreshAchievements(reason: .missionPanel)?.value
        await store.claimEventMission(key: REMFixture.key)?.value
        #expect(store.eventMissionRows.isEmpty && store.eventMissionClaimFailures.isEmpty)
        #expect(!store.achievementsUnavailable && store.achievements?.missions.map(\.key) == ["todo3"])
    }

    @Test("로그아웃 · 서버에 도전 미션 없음: 이벤트 줄 없음 · 받기 0건 · 떠 있음 · 안내 비움")
    func signedOutAndUnavailable() async throws {
        let statusBody = REMFixture.status(events: [Self.open])
        let (store, host) = remStore("gone", status: { _ in .init(body: statusBody) })
        await store.refreshAchievements(reason: .missionPanel)?.value
        store.achievementsUnavailable = true
        #expect(store.eventMissionRows.isEmpty && store.claimEventMission(key: REMFixture.key) == nil)
        store.achievementsUnavailable = false
        store.eventMissionClaimFailures = [REMFixture.key: "x"]
        store.eventMissionClaimsInFlight = [REMFixture.key]
        store.signOut(notifyServer: false)
        #expect(store.eventMissionRows.isEmpty && store.eventMissionClaimFailures.isEmpty && store.eventMissionClaimsInFlight.isEmpty)
        #expect(store.claimEventMission(key: REMFixture.key) == nil)
        await V0355WeeklyStoreTests.settle()
        #expect(remCalls(host, "event_mission_claim").isEmpty)
    }
}

// MARK: - D 잠긴 칸

@MainActor
@Suite struct ReindeerEventLockedCopyTests {
    static func kst(_ text: String) -> Date {
        let formatter = ISO8601DateFormatter()
        return formatter.date(from: text)!
    }

    @Test("캡션 '크리스마스 이벤트' · 도움말: 12-14~12-25 KST 는 기간 글자, 12-26 00:00 KST 부터 '보상이에요'")
    func dateBoundary() {
        #expect(ReindeerAingEvent.lockedCaption == "크리스마스 이벤트")
        #expect(CharacterCatalog.missionRewardLockedCaption(REMFixture.reindeer) == "크리스마스 이벤트")
        let during = "12/14~12/25 근무 20시간이면 받아요", after = "2026 크리스마스 이벤트 보상이에요"
        #expect(ReindeerAingEvent.startsAt == Self.kst("2026-12-14T00:00:00+09:00"))
        #expect(ReindeerAingEvent.endsAt == Self.kst("2026-12-26T00:00:00+09:00"))
        #expect(ReindeerAingEvent.claimUntil == Self.kst("2027-01-01T00:00:00+09:00"))
        for (text, expected) in [("2026-12-14T00:00:00+09:00", during), ("2026-12-20T12:00:00+09:00", during),
                                 ("2026-12-25T23:59:59+09:00", during), ("2026-12-26T00:00:00+09:00", after),
                                 ("2026-12-31T23:59:59+09:00", after), ("2027-02-01T00:00:00+09:00", after)] {
            let now = Self.kst(text)
            #expect(ReindeerAingEvent.lockedHint(now: now) == expected, "\(text)")
            #expect(CharacterCatalog.missionRewardLockedHint(REMFixture.reindeer, now: now) == expected, "\(text)")
            #expect(CheckCharacterPanel.lockedLabel(REMFixture.reindeer, name: "순록 아잉이", now: now) == "순록 아잉이 잠김 — \(expected)")
        }
        // 개발 아잉이 글자는 날짜와 무관하게 그대로.
        #expect(CharacterCatalog.missionRewardLockedHint(CharacterCatalog.devAingID, now: Self.kst("2026-12-26T00:00:00+09:00"))
                == DevAingMission.lockedHint)
        #expect(CharacterCatalog.missionRewardLockedCaption(CharacterCatalog.devAingID) == "미션 보상")
        // 판매 · 뽑기로 읽히는 말이 없다.
        for text in [during, after, ReindeerAingEvent.lockedCaption] {
            #expect(!text.contains("루비") && !text.contains("구매") && !text.contains("뽑기") && !text.contains("사기"), "\(text)")
        }
    }

    @Test("스토어 안내(상점에서 순록 칸을 누름)는 스토어 시계를 쓴다 — 기간 중 · 끝난 뒤 글자가 갈린다")
    func storeNoticeUsesClock() {
        let row = ShopCharacterRow(id: REMFixture.reindeer, price: 2008, owned: false, gachaOnly: true, giftOnly: false)
        for (now, expected) in [(REMFixture.during, ReindeerAingEvent.lockedHintDuring),
                                (Self.kst("2026-12-27T09:00:00+09:00"), ReindeerAingEvent.lockedHintAfter)] {
            let (store, _) = remStore("notice-\(Int(now.timeIntervalSince1970))", status: { _ in .init(body: "{}") })
            store.clock = { now }
            store.shopCharacters = [row]
            store.selectShopItem(.character(REMFixture.reindeer))
            #expect(store.shopNotice == expected && store.shopSelection == nil, "\(store.shopNotice ?? "nil")")
        }
    }

    @Test("카드 폭: '크리스마스 이벤트' 캡션은 이미 상점 카드에 서는 가장 긴 잠긴 칸 글자('빼빼로 데이 선물 전용')보다 좁다")
    func captionFitsCard() throws {
        let reindeer = try remBitmap(ShopMissionLockedCaption(caption: ReindeerAingEvent.lockedCaption))
        let pepero = try remBitmap(ShopMissionLockedCaption(caption: PeperoGiftText.lockedCaption))
        #expect(reindeer.pixelsWide <= pepero.pixelsWide, "\(reindeer.pixelsWide / 2)pt > \(pepero.pixelsWide / 2)pt")
        remSave(try remBitmap(ShopMissionLockedCaption(caption: ReindeerAingEvent.lockedCaption).padding(6).background(Color.black)
            .environment(\.colorScheme, .dark)), "shop-locked-caption.png")
    }
}

// MARK: - E 옛 줄은 그대로

@MainActor
@Suite struct ReindeerEventLegacyRowsTests {
    @Test("character_missions(개발 아잉이) · 누적 받을 것 수 · 누적 절 상태는 이벤트가 와도 그대로 · 이벤트는 누적 절에 안 섞인다")
    func legacyUntouched() throws {
        let character = V0381MissionFixture.characterRow(progress: 100, achieved: true, claimed: false, claimable: true)
        let without = try REMFixture.decode(AchievementStatus.self, REMFixture.status(eventsRaw: nil, character: character))
        let with = try REMFixture.decode(AchievementStatus.self, REMFixture.status(events: [
            REMFixture.event(progress: 75_601, achieved: true)], character: character))
        #expect(with.characterMissions == without.characterMissions && with.missions == without.missions)
        #expect(with.claimableCount == without.claimableCount && with.claimableCount == 2, "누적 받을 것 수에 이벤트가 섞였다")
        #expect(with.sectionRows.map(\.key) == ["todo3", "work100"] && with.sectionRows == without.sectionRows)
        #expect(AchievementSectionState.make(status: with, unavailable: false, failed: false)
                == AchievementSectionState.make(status: without, unavailable: false, failed: false))
        #expect(with.eventClaimable.count == 1 && without.eventClaimable.isEmpty)
        // 개발 아잉이 받기 어휘(옛 응답 타입)는 새 낱말을 모른다 — 서로 섞이지 않는다.
        let oldClaim = try REMFixture.decode(AchievementCharacterClaimResponse.self, REMFixture.claimResponse("not_open", events: []))
        #expect(oldClaim.outcome == nil)
        // 개발 아잉이 줄 글자 · 받기 길은 그대로(캐릭터 줄은 `claimCharacter` 로 간다 — 이벤트 받기가 아니다).
        let row = try #require(with.characterMissions.first)
        #expect(AchievementCopy.count(row) == "100/100시간" && row.characterID == CharacterCatalog.devAingID)
    }
}

// MARK: - F 미션 화면

/// 렌더용 메인 화면 스토어(MissionClaimAll 렌더 스토어와 같은 두 겹 — 답하지 않는 스텁). 네트워크가 이 맥 밖으로 안 나간다.
@MainActor
private func remRenderStore(achievements: AchievementStatus?, function: String = #function, line: Int = #line) -> WorkTimerStore {
    let tag = "rem-render-L\(line)"
    let home = CheckTestScratch.directory("token-\(tag)", function: function)
    let tokens = TokenUsageStore(
        defaults: CheckTestScratch.defaults("token-\(tag)", function: function),
        homeDirectory: home.appendingPathComponent("home", isDirectory: true),
        cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
    )
    let host = "rem-silent-\(UUID().uuidString.prefix(8))".lowercased()
    GomokuStubProtocol.register(host: host) { _, _, _ in .init(body: "[]", delay: 600) }
    let service = SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon-test-key",
                                      session: GomokuStubProtocol.session())
    let store = WorkTimerStore(service: service,
                               environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
                               defaults: CheckTestScratch.defaults(tag, function: function),
                               tokenUsage: tokens)
    store.isMenuPresented = true
    store.hasActivatedStoredSession = true
    store.membershipConfirmed = true
    store.lastTeamStatusAt = Date()
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    store.displayNow = Date(timeIntervalSince1970: 1_781_000_000)
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉팀"
    store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_600, pendingSync: false)
    store.ultraBalance = 3
    store.rubyBalance = 1234
    store.missions = [V0356Fixture.lap]
    store.missionsLoaded = true
    store.streakDays = 9
    store.achievements = achievements
    store.isMissionPanelVisible = true
    V0354CoreStub.retain(store)
    return store
}

@MainActor
@Suite(.serialized) struct ReindeerEventMissionPanelTests {
    /// 누적 여럿(스크롤 상한을 넘는 표) + 선택 이벤트 줄.
    static func status(events: [String]) throws -> AchievementStatus {
        var root = (try JSONSerialization.jsonObject(with: Data(MCAFixture.json(resetAt: V0364Fixture.resetFar).utf8))) as! [String: Any]
        root["event_missions"] = try events.map { try JSONSerialization.jsonObject(with: Data($0.utf8)) }
        let data = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        return try REMFixture.decode(AchievementStatus.self, String(decoding: data, as: UTF8.self))
    }

    static func sourceOfMissionPanel() throws -> String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let code = try String(contentsOf: root.appendingPathComponent("Sources/check/CheckMenuView.swift"), encoding: .utf8)
        // 주석 줄을 걷는다(주석에 적힌 글자가 순서를 속이지 않게).
        let stripped = code.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
            guard let range = line.range(of: "//") else { return line }
            return line[..<range.lowerBound]
        }.joined(separator: "\n")
        let start = try #require(stripped.range(of: "private struct MissionPanel: View {"))
        let end = try #require(stripped.range(of: "private struct MissionRowView: View {", range: start.upperBound..<stripped.endIndex))
        return String(stripped[start.lowerBound..<end.lowerBound])
    }

    @Test("소스: 이벤트 묶음이 미션 화면 맨 위(일일 머리 앞) · 높이 셈에 든다 · 호출부가 스토어 줄 · 받기 셋을 넘긴다")
    func sourceOrder() throws {
        let panel = try Self.sourceOfMissionPanel()
        let event = try #require(panel.range(of: "EventMissionSectionView(rows: eventMissions, santaBoss: claim.santaBoss)"))
        let daily = try #require(panel.range(of: "MissionGroupHeader(title: DailyMissionCopy.sectionTitle"))
        #expect(event.upperBound <= daily.lowerBound, "이벤트 묶음이 일일 머리 뒤에 있다")
        #expect(panel.contains("eventRowCount: eventMissions.count"), "높이 셈에 이벤트 줄이 안 든다")
        #expect(panel.contains("EventMissionSectionLayout.height(rowCount: eventRowCount)"), "높이 셈이 이벤트 묶음 높이를 안 쓴다")
    }

    @Test("배선: 미션 화면이 스토어의 이벤트 줄 · 받기 맥락을 받는다 · 맥락으로 누르면 event_mission_claim 한 번 · 배지에 더해진다")
    func wiring() async throws {
        let statusBody = REMFixture.status(events: [ReindeerEventMissionStoreTests.open])
        let okBody = REMFixture.claimResponse("ok", events: [ReindeerEventMissionStoreTests.claimed], claimedNow: REMFixture.claimedNowReindeer)
        let (store, host) = remStore("wiring", status: { _ in .init(body: statusBody) }, claim: { _ in .init(body: okBody) })
        let badgeWithout = store.missionClaimableCount
        await store.refreshAchievements(reason: .missionPanel)?.value
        // 개발 아잉이 픽스처의 루비 줄(받을 것 1) + 이벤트 1.
        #expect(store.missionClaimableCount == badgeWithout + 2, "배지 \(store.missionClaimableCount)")
        let panel = try V0356ReviewFixTests.panelNode("MissionPanel", in: store)
        let rows = try #require(remChild("eventMissions", of: panel) as? [EventMission], "미션 화면에 이벤트 줄이 안 넘어갔다")
        #expect(rows.map(\.key) == [REMFixture.key])
        let context = try #require(remChild("claim", of: panel) as? MissionClaimContext)
        context.claimEvent(REMFixture.key)
        #expect(await V0354CoreStub.waitUntil { store.eventMissionClaimsInFlight.isEmpty && remCalls(host, "event_mission_claim").count == 1 })
        #expect(remCalls(host, "achievement_character_claim").isEmpty && remCalls(host, "achievement_claim").isEmpty)
        #expect(store.eventMissionRows.first?.rowState == .claimed)
        // 떠 있음 · 실패 안내가 맥락으로 내려간다.
        store.eventMissionClaimsInFlight = ["k"]
        store.eventMissionClaimFailures = ["k": "x"]
        let again = try #require(remChild("claim", of: try V0356ReviewFixTests.panelNode("MissionPanel", in: store)) as? MissionClaimContext)
        #expect(again.eventInFlightKeys == ["k"] && again.eventFailures == ["k": "x"])
    }

    @Test("그림: 이벤트 묶음은 본문 맨 위에 선다(일일 머리보다 위) · 창 높이는 그대로(≤ 700pt) · 이벤트가 없으면 v0.3.88 과 같은 그림")
    func panelRender() throws {
        let none = try remBitmap(CheckMenuView(store: remRenderStore(achievements: try Self.status(events: [])), previewClipsOverflowList: true))
        let again = try remBitmap(CheckMenuView(store: remRenderStore(achievements: try Self.status(events: [])), previewClipsOverflowList: true))
        let base = try remDiff(none, again)
        #expect(base.looksSame, "대조군 실패 — 같은 입력에 다른 그림 \(base)")
        let noKey = try remBitmap(CheckMenuView(store: remRenderStore(achievements: MCAFixture.status()), previewClipsOverflowList: true))
        let legacy = try remDiff(none, noKey)
        #expect(legacy.looksSame, "빈 이벤트 목록이 화면을 바꿨다 \(legacy)")
        let with = try remBitmap(CheckMenuView(store: remRenderStore(achievements: try Self.status(events: [ReindeerEventMissionStoreTests.open])),
                                               previewClipsOverflowList: true))
        #expect(with.pixelsHigh == none.pixelsHigh, "이벤트 줄 때문에 창이 자랐다(\(none.pixelsHigh / 2) → \(with.pixelsHigh / 2)pt)")
        #expect(CGFloat(with.pixelsHigh) / 2 <= 700)
        let diff = try remDiff(none, with)
        #expect(diff.looksDifferent, "이벤트 묶음이 안 그려졌다")
        // 맨 위: 이벤트가 있는 그림의 본문 첫 머리 글자는 '크리스마스 이벤트'다 — 일일 머리가 그만큼(묶음 높이) 아래로 밀린다.
        // 두 그림의 첫 갈림이 본문 꼭대기 근처(제목 행 아래 ~ 묶음 높이 안)에서 시작한다.
        let top = try #require(remFirstDiffRow(none, with), "그림이 안 갈렸다")
        print("[reindeer-event] 첫 갈림 y = \(top)pt · 창 \(with.pixelsHigh / 2)pt")
        let bodyTop = remFirstDiffRow(none, try remBitmap(CheckMenuView(store: remRenderStore(achievements: try Self.status(events: [
            REMFixture.event(progress: 0, achieved: false)])), previewClipsOverflowList: true))) ?? 0
        #expect(abs(top - bodyTop) < 2, "이벤트 상태가 달라도 묶음은 같은 자리(맨 위)에서 시작해야 한다(\(top) vs \(bodyTop))")
        remSave(with, "mission-panel-event.png")
        remSave(none, "mission-panel-none.png")
    }
}

/// 두 그림이 처음 갈리는 줄(pt — 본문 열 x < 330 만, 채널 차 > 8). 같으면 nil.
private func remFirstDiffRow(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep) -> CGFloat? {
    guard let pa = a.bitmapData, let pb = b.bitmapData, a.pixelsWide == b.pixelsWide else { return nil }
    let spp = a.samplesPerPixel
    for y in 0..<min(a.pixelsHigh, b.pixelsHigh) {
        let ra = pa + y * a.bytesPerRow, rb = pb + y * b.bytesPerRow
        for x in 0..<min(a.pixelsWide, 660) {
            let o = x * spp
            var delta = 0
            for c in 0..<min(3, spp) { delta = max(delta, abs(Int(ra[o + c]) - Int(rb[o + c]))) }
            if delta > 8 { return CGFloat(y) / 2 }
        }
    }
    return nil
}
