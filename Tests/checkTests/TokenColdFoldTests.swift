import Foundation
import Testing
@testable import check
@testable import CheckCore

// 토큰 기록 메모리 줄이기(12-18, 대표 #d_FKk5lwh5K8Oj "저장 방식과 오래된 기록 접기까지 한 번에").
// ① 7일 넘은 Claude 엔트리를 날짜별 합 + 키로 접어도(ClaudeFrozenDay) 월·일 합계가 접기 전과 **한 자리도** 다르지 않다.
//    기준은 스캐너와 따로 짠 정답 계산(tfOracle — 키별 max-output 값 · 관측 최대 ts)이다.
// ② 콜드 파일이 이진 형식(ClaudeColdFile)이 되고, 세대 2(JSON 콜드)는 한 번 옮겨 온 뒤 지운다.

/// 2026-07-14 12:33:20 KST(V0238 과 같은 시각). 접기 경계 = KST 07-07 00:00, 보관 하한 = KST 04-18 00:00.
private let tfNow = Date(timeIntervalSince1970: 1_784_000_000)

private let tfKST: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(secondsFromGMT: 9 * 3600)!
    return c
}()

private func tfDayKey(_ date: Date) -> String {
    let c = tfKST.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
}

/// KST 'YYYY-MM-DD HH:mm:ss' → Date.
private func tfKSTDate(_ s: String) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone(secondsFromGMT: 9 * 3600)
    f.dateFormat = "yyyy-MM-dd HH:mm:ss"
    return f.date(from: s)!
}

private func tfISO(_ date: Date) -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    f.timeZone = TimeZone(identifier: "UTC")
    return f.string(from: date)
}

private func tfLine(id: String, at date: Date, input: Int, output: Int, cacheRead: Int = 0, cacheCreation: Int = 0) -> String {
    "{\"type\":\"assistant\",\"timestamp\":\"\(tfISO(date))\",\"requestId\":\"r-\(id)\","
        + "\"message\":{\"id\":\"m-\(id)\",\"usage\":{\"input_tokens\":\(input),\"output_tokens\":\(output),"
        + "\"cache_read_input_tokens\":\(cacheRead),\"cache_creation_input_tokens\":\(cacheCreation)}}}"
}

private func tfURL(_ home: URL, _ file: String) -> URL {
    home.appendingPathComponent(".claude/projects/p/\(file)", isDirectory: false)
}

private func tfWrite(_ lines: [String], to url: URL, modified: Date) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url)
    try? FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
}

private func tfAppend(_ lines: [String], to url: URL, modified: Date) {
    if !FileManager.default.fileExists(atPath: url.path) { tfWrite(lines, to: url, modified: modified); return }
    if let h = try? FileHandle(forWritingTo: url) {
        _ = try? h.seekToEnd()
        try? h.write(contentsOf: Data((lines.joined(separator: "\n") + "\n").utf8))
        try? h.close()
    }
    try? FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
}

/// 한 레코드(정답 계산용).
private struct TFRecord {
    var id: String
    var at: Date
    var input: Int
    var output: Int
    var cacheRead: Int
    var cacheCreation: Int
}

/// 스캐너와 따로 짠 정답: 키별로 max-output 레코드의 값 · 관측 최대 ts(보관 하한 앞 레코드는 버림), 그 ts 로 월·일을 가른다.
private func tfOracle(_ records: [TFRecord], now: Date) -> (input: Int, output: Int, cacheRead: Int, cacheCreation: Int, daily: [String: Int]) {
    let window = TokenUsageIncrementalScanner.windowBounds(now: now)
    let month = TokenUsageIncrementalScanner.monthBounds(now: now)
    var best: [String: (ts: Date, v: TFRecord)] = [:]
    for r in records where r.at >= window.retentionStart {
        if let e = best[r.id] {
            let ts = max(e.ts, r.at)
            best[r.id] = (ts, r.output > e.v.output ? r : e.v)
        } else {
            best[r.id] = (r.at, r)
        }
    }
    var out = (input: 0, output: 0, cacheRead: 0, cacheCreation: 0, daily: [String: Int]())
    for (_, e) in best where e.ts >= window.start && e.ts < month.end {
        if e.ts >= month.start {
            out.input += e.v.input
            out.output += e.v.output
            out.cacheRead += e.v.cacheRead
            out.cacheCreation += e.v.cacheCreation
        }
        out.daily[tfDayKey(e.ts), default: 0] += e.v.input + e.v.output + e.v.cacheRead + e.v.cacheCreation
    }
    return out
}

private func tfExpectMatches(_ usage: TokenUsageMonthly, _ records: [TFRecord], now: Date, _ label: String) {
    let o = tfOracle(records, now: now)
    #expect(usage.claudeInput == o.input, "\(label) input")
    #expect(usage.claudeOutput == o.output, "\(label) output")
    #expect(usage.claudeCacheRead == o.cacheRead, "\(label) cacheRead")
    #expect(usage.claudeCacheCreation == o.cacheCreation, "\(label) cacheCreation")
    #expect(usage.claudeDaily == o.daily, "\(label) daily")
}

/// 날마다 기록이 쌓이는 35일. 매 시점 증분 결과가 정답과 같아야 하고, 접힌 뒤의 포크 복사·늦게 나타난 옛 새 키·
/// 전체 다시 읽기(파일 진행 상태 지움)에도 같아야 한다. 뮤테이션: 접힌 키 dedupe 를 빼면 포크 복사가 두 번 세어져 빨강,
/// 접기 합에서 한 필드를 빼면 월 합이 달라져 빨강, 합계에서 접힌 날을 빼면 일별이 달라져 빨강.
@Test
func tfFoldKeepsMonthAndDailyTotalsEqualToTheOracleDayByDay() {
    let home = CheckTestScratch.directory("fold-days")
    defer { try? FileManager.default.removeItem(at: home) }
    var records: [TFRecord] = []
    var cache = TokenUsageCacheStore.load(from: home.appendingPathComponent("none/cache.json"))
    let firstDay = tfKSTDate("2026-06-10 00:00:00")
    var lateInjected = false
    for dayIndex in 0..<35 {
        let dayStart = tfKST.date(byAdding: .day, value: dayIndex, to: firstDay)!
        // 그 날의 기록: 키 셋, 각 키는 스트리밍 스냅샷 둘(output 이 자란다). 셋째 키는 자정 직전 → 다음 날 0시 넘어 끝난다.
        var lines: [String] = []
        for k in 0..<3 {
            let id = "d\(dayIndex)k\(k)"
            let t = k == 2 ? dayStart.addingTimeInterval(86_400 - 3) : dayStart.addingTimeInterval(TimeInterval(3_600 * (9 + k)))
            let first = TFRecord(id: id, at: t, input: 10 + k, output: 2, cacheRead: 100 * k, cacheCreation: 7)
            let final = TFRecord(id: id, at: t.addingTimeInterval(5), input: 11 + k, output: 300 + dayIndex, cacheRead: 100 * k + 1, cacheCreation: 9)
            records += [first, final]
            lines += [first, final].map { tfLine(id: $0.id, at: $0.at, input: $0.input, output: $0.output, cacheRead: $0.cacheRead, cacheCreation: $0.cacheCreation) }
        }
        let now = dayStart.addingTimeInterval(86_400 - 1)
        tfWrite(lines, to: tfURL(home, "day-\(dayIndex).jsonl"), modified: now)
        // 9일 전 키 둘을 포크 파일에 복사(이미 접힌 키 — 다시 세면 안 된다).
        if dayIndex >= 9 {
            let src = records.filter { $0.id == "d\(dayIndex - 9)k0" || $0.id == "d\(dayIndex - 9)k1" }
            tfAppend(src.map { tfLine(id: $0.id, at: $0.at, input: $0.input, output: $0.output, cacheRead: $0.cacheRead, cacheCreation: $0.cacheCreation) },
                     to: tfURL(home, "fork.jsonl"), modified: now)
        }
        // 한 번: 앱이 꺼져 있던 동안 쌓인 '열흘 전' 새 키(스트리밍 스냅샷 2 → 688)가 새 파일로 늦게 나타난다.
        if dayIndex == 25 && !lateInjected {
            lateInjected = true
            let t = tfKST.date(byAdding: .day, value: -10, to: dayStart)!.addingTimeInterval(4 * 3_600)
            let a = TFRecord(id: "late", at: t, input: 50, output: 2, cacheRead: 0, cacheCreation: 0)
            let b = TFRecord(id: "late", at: t.addingTimeInterval(3), input: 51, output: 688, cacheRead: 5, cacheCreation: 6)
            records += [a, b]
            tfWrite([a, b].map { tfLine(id: $0.id, at: $0.at, input: $0.input, output: $0.output, cacheRead: $0.cacheRead, cacheCreation: $0.cacheCreation) },
                    to: tfURL(home, "late.jsonl"), modified: now)
        }
        let r = TokenUsageIncrementalScanner.update(cache, homeDirectory: home, now: now)
        tfExpectMatches(r.usage, records, now: now, "day \(dayIndex)")
        cache = r.cache
        // 접기 경계(오늘 0시 KST − 7일)보다 오래된 엔트리는 살아 있는 맵에 남지 않는다.
        let foldBefore = tfKST.date(byAdding: .day, value: -TokenUsageIncrementalScanner.claudeFoldAfterDays, to: tfKST.startOfDay(for: now))!
        let foldTs14 = Int(tfTS14(foldBefore))
        #expect(cache.claudeEntries.values.allSatisfy { $0.ts14 >= foldTs14 }, "day \(dayIndex) live entries are recent")
        if dayIndex == 20 {
            // 전체 다시 읽기: 모든 줄이 다시 들어와도(접힌 키는 건너뜀) 숫자가 같다.
            cache.claudeFileStates = [:]
            let again = TokenUsageIncrementalScanner.update(cache, homeDirectory: home, now: now)
            tfExpectMatches(again.usage, records, now: now, "day \(dayIndex) reread")
            #expect(again.usage == r.usage)
            cache = again.cache
        }
    }
    #expect(!cache.claudeFrozenDays.isEmpty)
    #expect(cache.claudeEntries.count < 3 * 9)   // 살아 있는 것은 최근 8일치 키 셋씩 + 넘친 것뿐
}

private func tfTS14(_ date: Date) -> Int {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC")!
    let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    return ((((c.year! * 100 + c.month!) * 100 + c.day!) * 100 + c.hour!) * 100 + c.minute!) * 100 + c.second!
}

/// 접힌 키가 다른 파일에 그대로 복사돼 들어와도(포크) 두 번 세지 않는다 — 접기가 키까지 버렸다면 여기서 두 번 센다.
@Test
func tfFoldedKeyCopiedIntoANewFileIsNotCountedTwice() {
    let home = CheckTestScratch.directory("fold-copy")
    defer { try? FileManager.default.removeItem(at: home) }
    let old = tfKSTDate("2026-07-03 10:00:00")    // 접기 경계(07-07) 앞, 이번 달
    let line = tfLine(id: "x", at: old, input: 100, output: 20, cacheRead: 3, cacheCreation: 4)
    tfWrite([line], to: tfURL(home, "a.jsonl"), modified: old)
    let r1 = TokenUsageIncrementalScanner.update(TokenUsageCacheStore.load(from: home.appendingPathComponent("none/c.json")), homeDirectory: home, now: tfNow)
    #expect(r1.cache.claudeEntries.isEmpty)
    #expect(r1.cache.claudeFrozenDays["2026-07-03"]?.total == 127)
    #expect(r1.cache.claudeKnows("m-x\u{0}r-x"))
    #expect(r1.usage.claudeInput == 100)

    tfWrite([line], to: tfURL(home, "b.jsonl"), modified: tfNow)
    let r2 = TokenUsageIncrementalScanner.update(r1.cache, homeDirectory: home, now: tfNow)
    #expect(r2.usage == r1.usage)
    #expect(r2.cache.claudeEntries.isEmpty)
    #expect(r2.cache.claudeFrozenDays == r1.cache.claudeFrozenDays)
}

/// 콜드 파일 왕복: 엔트리·접힌 날이 그대로 돌아오고, 같은 내용이면 같은 바이트다. 깨진 파일은 nil(= 전체 재스캔).
@Test
func tfColdFileRoundTripsAndRejectsDamage() {
    var entries: [ClaudeEntryKey: ClaudeEntry] = [:]
    for i in 0..<500 {
        entries[ClaudeEntryKey(messageID: "m\(i)", requestID: "r\(i)")] = ClaudeEntry(
            ts14: 20_260_714_000_000 + i, input: i, output: 2 * i, cacheRead: 3 * i, cacheCreation: Int.max / 4 - i)
    }
    let frozen: [String: ClaudeFrozenDay] = [
        "2026-07-01": ClaudeFrozenDay(input: 1, output: 2, cacheRead: 3, cacheCreation: 4, keys: [1, 5, 9]),
        "2026-06-30": ClaudeFrozenDay(input: 10, output: 20, cacheRead: 30, cacheCreation: 40, keys: []),
    ]
    let data = ClaudeColdFile.encode(entries: entries, frozen: frozen)
    #expect(data.count == 32 + 500 * 56 + 2 * 56 + 3 * 8 + 8)
    let back = ClaudeColdFile.decode(data)
    #expect(back?.entries == entries)
    #expect(back?.frozen == frozen)
    #expect(ClaudeColdFile.encode(entries: back!.entries, frozen: back!.frozen) == data)   // 같은 내용 = 같은 바이트

    var badMagic = data; badMagic[0] ^= 0xFF
    #expect(ClaudeColdFile.decode(badMagic) == nil)
    #expect(ClaudeColdFile.decode(data.dropLast(1)) == nil)                                 // 잘린 파일
    #expect(ClaudeColdFile.decode(data.prefix(40)) == nil)
    var unsorted = ClaudeColdFile.encode(entries: [:], frozen: ["2026-07-01": ClaudeFrozenDay(keys: [1, 2])])
    let firstKey = 32 + 16 + 32 + 8
    unsorted.replaceSubrange(firstKey..<(firstKey + 8), with: withUnsafeBytes(of: UInt64(7).littleEndian) { Data($0) })
    #expect(ClaudeColdFile.decode(unsorted) == nil)                                         // 키 오름차순 아님
    #expect(ClaudeColdFile.decode(ClaudeColdFile.encode(entries: [:], frozen: [:])) != nil)  // 빈 캐시도 유효
}

/// 세대 2(JSON 콜드)를 한 번 옮겨 온다: 로드가 옛 JSON 을 읽고, 다음 저장이 이진 콜드 + 세대 3 핫을 쓰고 옛 JSON 을 지운다.
@Test
func tfStoreMigratesTheJSONColdFileOnceAndRemovesIt() throws {
    let dir = CheckTestScratch.directory("migrate")
    defer { try? FileManager.default.removeItem(at: dir) }
    let base = dir.appendingPathComponent("cache.json")
    var cache = TokenUsageCacheStore.load(from: base)
    cache.claudeFileStates["/a.jsonl"] = FileProgress(size: 10, mtimeMicros: 999, consumedOffset: 8)
    cache.claudeEntries["m\u{0}r"] = ClaudeEntry(ts14: 20_260_710_000_000, input: 1, output: 2, cacheRead: 3, cacheCreation: 4)
    // 세대 2 파일을 손으로 만든다(옛 판이 쓰던 모양 그대로).
    var hot = cache
    hot.claudeEntries = [:]
    let hotJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(hot)) as! [String: Any]
    let v2State = try JSONSerialization.data(withJSONObject: ["schemaVersion": 2, "state": hotJSON])
    try v2State.write(to: TokenUsageCacheStore.stateURL(for: base))
    try JSONEncoder().encode(cache.claudeEntries.hexKeyed).write(to: TokenUsageCacheStore.legacyEntriesJSONURL(for: base))

    let loaded = TokenUsageCacheStore.load(from: base)
    #expect(loaded == cache)                                                        // 전체 재스캔 없이 이어 간다
    #expect(TokenUsageCacheStore.save(loaded, parts: [], to: base))                 // 아무 것도 안 더러워도 새 콜드가 없으면 둘 다 쓴다
    #expect(FileManager.default.fileExists(atPath: TokenUsageCacheStore.entriesURL(for: base).path))
    #expect(!FileManager.default.fileExists(atPath: TokenUsageCacheStore.legacyEntriesJSONURL(for: base).path))
    let state = try JSONSerialization.jsonObject(with: Data(contentsOf: TokenUsageCacheStore.stateURL(for: base))) as! [String: Any]
    #expect(state["schemaVersion"] as? Int == 3)
    #expect(TokenUsageCacheStore.load(from: base) == cache)
    #expect(TokenUsageCacheStore.entriesURL(for: base).lastPathComponent == "cache.entries.bin")
}

/// 옛 판으로 내렸다가 다시 올라온 맥: 핫은 세대 2(옛 판이 다시 씀) · 옛 JSON 콜드(최신) · 낡은 이진 콜드(내리기 전 것)가 함께 있다.
/// 로드는 JSON 을 믿고 낡은 이진을 버린다 — 그래야 다음 저장(콜드만 더러워도)이 핫까지 세대 3 으로 다시 쓰고, 그다음 로드가 이어진다.
/// 뮤테이션: 낡은 이진을 지우지 않으면 저장 뒤 핫이 세대 2 로 남아 마지막 로드가 빈 캐시가 되어 빨강.
@Test
func tfReUpgradeAfterADowngradeTrustsTheJSONAndRewritesBothFiles() throws {
    let dir = CheckTestScratch.directory("reupgrade")
    defer { try? FileManager.default.removeItem(at: dir) }
    let base = dir.appendingPathComponent("cache.json")
    var stale = TokenUsageCacheStore.load(from: base)
    stale.claudeEntries["old\u{0}r"] = ClaudeEntry(ts14: 20_260_701_000_000, input: 9, output: 9, cacheRead: 9, cacheCreation: 9)
    #expect(TokenUsageCacheStore.save(stale, parts: .all, to: base))                       // 올렸던 때의 이진 콜드(낡게 될 것)
    var fresh = stale
    fresh.claudeEntries = [ClaudeEntryKey(dedupeString: "new\u{0}r"): ClaudeEntry(ts14: 20_260_713_000_000, input: 1, output: 2, cacheRead: 3, cacheCreation: 4)]
    fresh.claudeFileStates["/s.jsonl"] = FileProgress(size: 5, mtimeMicros: 6, consumedOffset: 5)
    var hot = fresh
    hot.claudeEntries = [:]
    let hotJSON = try JSONSerialization.jsonObject(with: JSONEncoder().encode(hot)) as! [String: Any]
    try JSONSerialization.data(withJSONObject: ["schemaVersion": 2, "state": hotJSON]).write(to: TokenUsageCacheStore.stateURL(for: base))
    try JSONEncoder().encode(fresh.claudeEntries.hexKeyed).write(to: TokenUsageCacheStore.legacyEntriesJSONURL(for: base))

    let loaded = TokenUsageCacheStore.load(from: base)
    #expect(loaded == fresh)                                                                // JSON(최신)을 믿는다
    #expect(!FileManager.default.fileExists(atPath: TokenUsageCacheStore.entriesURL(for: base).path))
    #expect(TokenUsageCacheStore.save(loaded, parts: [.entries], to: base))                 // 콜드만 더러워도
    let state = try JSONSerialization.jsonObject(with: Data(contentsOf: TokenUsageCacheStore.stateURL(for: base))) as! [String: Any]
    #expect(state["schemaVersion"] as? Int == 3)                                            // 핫까지 세대 3
    #expect(!FileManager.default.fileExists(atPath: TokenUsageCacheStore.legacyEntriesJSONURL(for: base).path))
    #expect(TokenUsageCacheStore.load(from: base) == fresh)
}

/// 접힌 날도 보관 하한(12주 창 시작 − 48h, KST 0시)에서 날째 지워진다 — 엔트리 퇴거와 같은 경계.
@Test
func tfEvictionDropsFrozenDaysBeforeTheRetentionDay() {
    let home = CheckTestScratch.directory("fold-evict")
    defer { try? FileManager.default.removeItem(at: home) }
    let window = TokenUsageIncrementalScanner.windowBounds(now: tfNow)
    let retentionDay = tfDayKey(window.retentionStart)                         // 2026-04-18
    let dayBefore = tfDayKey(window.retentionStart.addingTimeInterval(-1))     // 2026-04-17
    #expect(retentionDay == "2026-04-18")
    var cache = TokenUsageCacheStore.load(from: home.appendingPathComponent("none/c.json"))
    cache.claudeFrozenDays[dayBefore] = ClaudeFrozenDay(input: 1, keys: [1])
    cache.claudeFrozenDays[retentionDay] = ClaudeFrozenDay(input: 2, keys: [2])
    cache.claudeFrozenDays["2026-05-15"] = ClaudeFrozenDay(input: 3, keys: [3])
    let r = TokenUsageIncrementalScanner.update(cache, homeDirectory: home, now: tfNow)
    #expect(r.cache.claudeFrozenDays.keys.sorted() == [retentionDay, "2026-05-15"])
    #expect(r.stats.entriesChanged)
    #expect(r.usage.claudeDaily["2026-05-15"] == 3)       // 창 안의 접힌 날은 잔디에
    #expect(r.usage.claudeDaily[retentionDay] == nil)     // 창 앞 48h(부분값)는 잔디에 넣지 않는다 — 엔트리와 같다
    #expect(r.usage.claudeInput == 0)                     // 이번 달(7월)이 아니다
}
