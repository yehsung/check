import Foundation
import Testing
@testable import check
@testable import CheckCore

// 토큰 스캐너 폴더 훑기 허용 목록(12-20, 대표 #d_o2BfCwLKb8c4 "토큰 폴더 고침은 154에, 사진 두 가지는 그다음 판에").
// Claude projects 루트는 Claude Code 배치만 내려간다 — 프로젝트 폴더 바로 아래의 파일과 세션 폴더(UUID 이름) 안.
// 작업 사본(`<프로젝트>/<작업>/…`)의 시험 자료 jsonl 은 세지 않고, 그 옛 파일 상태도 버린다.

/// 2026-07-14 12:33:20 KST(V0238 · TokenColdFold 와 같은 시각).
private let twNow = Date(timeIntervalSince1970: 1_784_000_000)
private let twSession = "0f8fad5b-d9cb-469f-a165-70867728950e"
private let twSessionUpper = "7C9E6679-7425-40DE-944B-E07FC1F90AE7"

private func twISO(_ date: Date) -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    f.timeZone = TimeZone(identifier: "UTC")
    return f.string(from: date)
}

private func twLine(id: String, input: Int, output: Int, at date: Date = twNow.addingTimeInterval(-3_600)) -> String {
    "{\"type\":\"assistant\",\"timestamp\":\"\(twISO(date))\",\"requestId\":\"r-\(id)\","
        + "\"message\":{\"id\":\"m-\(id)\",\"usage\":{\"input_tokens\":\(input),\"output_tokens\":\(output),"
        + "\"cache_read_input_tokens\":0,\"cache_creation_input_tokens\":0}}}"
}

private func twWrite(_ text: String, _ home: URL, _ relative: String) {
    let url = home.appendingPathComponent(relative, isDirectory: false)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? Data((text + "\n").utf8).write(to: url)
    try? FileManager.default.setAttributes([.modificationDate: twNow.addingTimeInterval(-600)], ofItemAtPath: url.path)
}

/// 대표 맥과 같은 꼴: 세션 파일 · 세션 폴더 안 subagents · workflows, memory 폴더, 프로젝트 폴더 아래 작업 사본(시험 자료 jsonl).
private func twLayout(_ home: URL) {
    let p = ".claude/projects/-Users-me-proj"
    twWrite(twLine(id: "main", input: 100, output: 10), home, "\(p)/\(twSession).jsonl")
    twWrite(twLine(id: "sub", input: 200, output: 20), home, "\(p)/\(twSession)/subagents/agent-a1.jsonl")
    twWrite(twLine(id: "wf", input: 300, output: 30), home, "\(p)/\(twSession)/subagents/workflows/wf_1/agent-b2.jsonl")
    twWrite(twLine(id: "upper", input: 400, output: 40), home, "\(p)/\(twSessionUpper)/subagents/agent-c3.jsonl")
    twWrite(twLine(id: "plain", input: 500, output: 50), home, "\(p)/plain-name.jsonl")
    twWrite("# memory", home, "\(p)/memory/MEMORY.md")
    // 작업 사본 안 시험 자료 — 가짜 assistant 줄(대표 맥 12-20: 이런 줄 23건 · 약 200만 토큰이 캐시에 있었다).
    twWrite(twLine(id: "fake", input: 1_999_998, output: 0), home,
            "\(p)/wt-feature/multiplatform/feature/desktop/src/desktopTest/resources/synthetic-home/scan/c1.jsonl")
    twWrite("ref: refs/heads/main", home, "\(p)/wt-feature/.git/HEAD")
    twWrite(twLine(id: "vault", input: 7_000, output: 0), home, "\(p)/notes-folder/runs/r1.jsonl")
    // transcripts(Orca) 는 배치 약속이 없어 그대로 다 본다.
    twWrite(twLine(id: "orca", input: 600, output: 60), home, ".claude/transcripts/any/deep/t.jsonl")
}

@Test
func twSessionDirNameIsAUUIDOnly() {
    #expect(TokenUsageIncrementalScanner.isClaudeSessionDirName(twSession))
    #expect(TokenUsageIncrementalScanner.isClaudeSessionDirName(twSessionUpper))
    #expect(!TokenUsageIncrementalScanner.isClaudeSessionDirName("memory"))
    #expect(!TokenUsageIncrementalScanner.isClaudeSessionDirName("wt-feature"))
    #expect(!TokenUsageIncrementalScanner.isClaudeSessionDirName(String(twSession.dropLast())))            // 35자
    #expect(!TokenUsageIncrementalScanner.isClaudeSessionDirName("0f8fad5b-d9cb-469f-a165-70867728950g"))  // 16진 아님
    #expect(!TokenUsageIncrementalScanner.isClaudeSessionDirName("0f8fad5bd-9cb-469f-a165-70867728950e"))  // 하이픈 자리
}

@Test
func twProjectsWalkSkipsWorkFoldersButKeepsSessionsAndTranscripts() {
    let home = CheckTestScratch.directory("walk-allow")
    defer { try? FileManager.default.removeItem(at: home) }
    twLayout(home)
    let r = TokenUsageIncrementalScanner.update(
        TokenUsageCacheStore.load(from: home.appendingPathComponent("none/c.json")), homeDirectory: home, now: twNow
    )
    // 세는 것: main · sub · wf · upper · plain · orca. 세지 않는 것: fake · vault.
    #expect(r.usage.claudeInput == 100 + 200 + 300 + 400 + 500 + 600)
    #expect(r.usage.claudeOutput == 10 + 20 + 30 + 40 + 50 + 60)
    #expect(!r.cache.claudeKnows("m-fake\u{0}r-fake"))
    #expect(!r.cache.claudeKnows("m-vault\u{0}r-vault"))
    #expect(r.cache.claudeKnows("m-wf\u{0}r-wf"))
    #expect(r.stats.claudeDirsSkipped == 3)   // memory · wt-feature · notes-folder
    #expect(!r.cache.claudeFileStates.keys.contains { $0.contains("/wt-feature/") || $0.contains("/notes-folder/") })
    #expect(r.cache.claudeFileStates.count == 6)
}

@Test
func twOldStatesInsideWorkFoldersAreDroppedOnTheFirstScan() {
    let home = CheckTestScratch.directory("walk-prune")
    defer { try? FileManager.default.removeItem(at: home) }
    twLayout(home)
    let first = TokenUsageIncrementalScanner.update(
        TokenUsageCacheStore.load(from: home.appendingPathComponent("none/c.json")), homeDirectory: home, now: twNow
    )
    // 옛 판이 남긴 상태처럼: 작업 사본 안 파일 상태를 심어 둔다(그 경로는 이제 훑지 않는다).
    var cache = first.cache
    let projects = home.appendingPathComponent(".claude/projects", isDirectory: true).path
    let stale = projects + "/-Users-me-proj/wt-feature/multiplatform/x/c1.jsonl"
    let keep = projects + "/-Users-me-proj/\(twSession)/subagents/gone.jsonl"   // 세션 안 — 배치 안이라 그대로
    let seed = cache.claudeFileStates.values.first!
    cache.claudeFileStates[stale] = seed
    cache.claudeFileStates[keep] = seed
    let second = TokenUsageIncrementalScanner.update(cache, homeDirectory: home, now: twNow)
    #expect(second.cache.claudeFileStates[stale] == nil)
    #expect(second.cache.claudeFileStates[keep] != nil)
    #expect(second.stats.statesChanged)
    #expect(second.usage == first.usage)
    // 한 번 버린 뒤에는 조용하다.
    let third = TokenUsageIncrementalScanner.update(second.cache, homeDirectory: home, now: twNow)
    #expect(!third.stats.statesChanged)
    #expect(third.usage == first.usage)
}

@Test
func twOutsideLayoutPathRule() {
    let roots = ["/h/.claude/projects"]
    let f = TokenUsageIncrementalScanner.isOutsideClaudeSessionLayout
    #expect(!f("/h/.claude/projects/p/a.jsonl", roots))
    #expect(!f("/h/.claude/projects/p/\(twSession)/subagents/a.jsonl", roots))
    #expect(f("/h/.claude/projects/p/wt/x/a.jsonl", roots))
    #expect(f("/h/.claude/projects/p/memory/a.jsonl", roots))
    #expect(!f("/h/.claude/transcripts/p/wt/a.jsonl", roots))
    #expect(!f("/h/.claude/projects-other/p/wt/a.jsonl", roots))
}
