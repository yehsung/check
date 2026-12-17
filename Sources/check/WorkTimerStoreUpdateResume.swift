import CheckCore
import Foundation

// MARK: - 업데이트 단추로 다시 켜지면 근무를 저절로 이어 간다 (0.4.7)
//
// 대표 원문(12-12, 총괄 전달 · 서버 확인): "그리고 근무중인 상태에서 앱 업데이트 알림 보고 업데이트 버튼 눌러서 한사람들은
// 자동으로 앱만 다시 켜주고 근무시작은 안시키잖아. 이거 근무시작도 자동으로 되고 근무시간 이어서 되게끔 해야겠어."
//
// 지금까지: [업데이트] → brew(cask 의 `uninstall quit`) 또는 DMG 스크립트(SIGTERM)가 앱을 끈다 → 종료 시퀀스
// (finishWorkBeforeQuit → stop)가 근무를 닫는다 → 새 판이 켜진다(cask postflight `open -g` · 스크립트 `open -a`).
// 새 판은 근무를 열지 않는다 — 5분 이어 가기 대상(QuickResumeAnchor)은 남아 있지만 [근무 시작]을 눌러야만 쓰였다.
//
// 이제: 새 판이 켜지며 저장 세션을 처음 활성화한 끝에서 한 번 판정해, 업데이트가 끈 근무면 **그 세션을 다시 연다**
// (5분 이어 가기와 같은 길 — `.reopen` PATCH 하나 · 새 서버 계약 없음 · 끊긴 시간은 근무에 넣는다 #d_OQQIDcSTtqLp).
//
// 이어 가는 조건(전부):
//  (1) 대상이 있다 — 이 맥이 연 세션을 종료 시퀀스가 닫았다(사용자가 [근무 종료]를 눌렀다면 그 종료가 먼저 근무를 닫아
//      종료 시퀀스는 아무것도 닫지 않는다). 같은 계정 · (legacy 모드면) 같은 팀.
//  (2) 다시 켜진 시각 − 종료 시각이 0~5분이다(`quickResumeWindowSeconds` — 늘리지 않는다. 되살아나는 시간의 상한이다).
//  (3) 업데이트가 끈 것이다:
//      · 0.4.7 부터 끈 판: 대상의 `endedForUpdate` 가 true(그 실행이 업데이트를 띄운 뒤 30분 안에 온 종료)이고
//        지금 build 가 대상의 `fromBuild` 보다 크다(업데이트가 실패해 같은 판이 다시 켜지면 이어 가지 않는다).
//      · 0.4.6 이하가 끈 판(대상에 표식 칸이 없다): 그 판의 업데이트 스크립트가 로그에 적은 마지막 '시작' 시각이
//        종료 30분 전~종료 사이이고, 수동 종료의 자동 시작 억제가 없다(종료 시퀀스의 종료는 억제를 심지 않는다 —
//        WorkTimerStore.stop). 지금 이 코드가 돈다는 것 자체가 판이 올라갔다는 뜻이다(옛 판에는 이 코드가 없다).
//  (4) 자정을 넘겼으면(같은 한국 날짜가 아니면) 그 세션을 잇지 않고 **다시 켜진 시각으로 새 근무를 연다**
//      (연속 근무 일수는 그날 시작한 세션으로 센다 — 5분 이어 가기와 같은 이유). 끊긴 몇 분만 빠진다.
// 이어 가지 않는 경우: ⌘Q · 메뉴 [앱 종료] 뒤 다시 켬 · 사용자가 직접 근무를 끝냄 · 업데이트 실패 뒤 켬 · 5분 넘어 켬.

enum UpdateRelaunchResume {
    /// 0.4.6 이하 대상: 업데이트 '시작' 줄이 종료보다 이만큼 앞까지면 그 업데이트의 종료로 본다(초) — `UpdateRunner`
    /// 의 `updateQuitLookbackSeconds` 와 같은 30분.
    static let legacyLookbackSeconds: TimeInterval = 30 * 60
    /// 로그 시각은 초 단위로 잘려 적힌다 — 종료와 같은 초의 '시작'을 놓치지 않게 둔 여유(초).
    static let legacyClockSlackSeconds: TimeInterval = 2
    /// 로그의 끝에서 읽는 크기(바이트). 덧붙이기 로그라 길어질 수 있다 — 마지막 업데이트 한 번이면 충분하다.
    static let logTailBytes = 64 * 1024
    #if !CHECK_MAS
    /// 두 업데이트 경로가 함께 쓰는 로그(`UpdateRunner.logPath` 와 같은 자리). 앱스토어 판에는 업데이트 단추가 없어 빠진다
    /// (샌드박스에서 `~` 는 컨테이너라 읽을 것도 없다 — `V0351MacAppStoreEditionTests` 컨테이너 홈 불변식).
    static let defaultLogPath = NSString(string: "~/Library/Logs/aing-check-update.log").expandingTildeInPath
    #endif

    /// 업데이트가 끈 근무인가 — (3)의 판정자. 순수 함수다.
    static func endedByUpdate(
        anchor: QuickResumeAnchor,
        currentBuild: Int?,
        autoStartSuppressed: Bool,
        lastUpdateStartedAt: Date?
    ) -> Bool {
        switch anchor.endedForUpdate {
        case .some(true):
            guard let currentBuild, let fromBuild = anchor.fromBuild else { return false }
            return currentBuild > fromBuild
        case .some(false):
            return false
        case .none:
            // 0.4.6 이하가 남긴 대상.
            guard !autoStartSuppressed, let started = lastUpdateStartedAt else { return false }
            let lead = anchor.endedAt.timeIntervalSince(started)
            return lead >= -legacyClockSlackSeconds && lead <= legacyLookbackSeconds
        }
    }

    /// 업데이트 로그에서 마지막 '시작' 줄의 시각. brew 경로 `[aing-check-update] ---- brew 업데이트 시작 2026-12-12T15:00:00`,
    /// DMG 경로 `[aing-check-update] ---- 시작 2026-12-12T15:00:00 → /Applications/aing-check.app`(0.4.6 스크립트 그대로).
    /// 시각은 스크립트의 `date +%Y-%m-%dT%H:%M:%S` — 이 맥의 지역 시각이다.
    static func lastUpdateStart(inLog text: String, timeZone: TimeZone = .current) -> Date? {
        let pattern = #"\[aing-check-update\] ---- (?:brew 업데이트 )?시작 (\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).last else { return nil }
        let stamp = ns.substring(with: match.range(at: 1))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: stamp)
    }

    /// 로그 파일의 끝 `logTailBytes` 를 읽어 마지막 '시작' 시각을 찾는다. 파일이 없거나 못 읽으면 nil.
    static func lastUpdateStart(logPath: String) -> Date? {
        guard let handle = FileHandle(forReadingAtPath: logPath) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        let from = size > UInt64(logTailBytes) ? size - UInt64(logTailBytes) : 0
        guard (try? handle.seek(toOffset: from)) != nil, let data = try? handle.readToEnd() else { return nil }
        return lastUpdateStart(inLog: String(decoding: data, as: UTF8.self))
    }

    /// 앱이 쓰는 기본값. 앱스토어 판은 업데이트 단추가 없다 — 늘 nil.
    static func lastUpdateStartInDefaultLog() -> Date? {
        #if CHECK_MAS
        return nil
        #else
        return lastUpdateStart(logPath: defaultLogPath)
        #endif
    }
}

extension WorkTimerStore {
    /// 업데이트 뒤 이어 간 순간 한 줄(팝오버 상태 줄).
    static let updateResumeNotice = "업데이트 전 근무에 이어서 기록해요"
    /// 자정을 넘겨 새 근무로 연 순간 한 줄.
    static let updateRestartNotice = "업데이트 뒤 근무를 다시 시작했어요"

    /// 업데이트 단추로 다시 켜진 실행이면 끊긴 근무를 저절로 이어 간다. 실행당 한 번 — 저장 세션을 처음 활성화한 끝에서
    /// (서버의 내 상태를 받은 뒤) 부른다. 이어 갔거나 새로 열었으면 true.
    @discardableResult
    func resumeWorkAfterUpdateIfNeeded(now: Date? = nil) -> Bool {
        guard !didEvaluateUpdateResume else { return false }
        didEvaluateUpdateResume = true
        let now = now ?? clock()
        guard startedAt == nil,
              let anchor = quickResumeCandidate(now: now, requireSameDay: false),
              UpdateRelaunchResume.endedByUpdate(
                anchor: anchor,
                currentBuild: appBuildProvider(),
                autoStartSuppressed: autoStartSuppressed,
                lastUpdateStartedAt: anchor.endedForUpdate == nil ? updateLogLastStart() : nil
              )
        else { return false }
        // start() 가 같은 날이면 그 세션을 이어 가고(quickResumeCandidate), 자정을 넘겼으면 새 근무를 연다.
        // 막힘 · 물러남 같은 문은 start() 의 가드가 그대로 지킨다.
        start(now: now)
        guard startedAt != nil else { return false }
        syncMessage = Self.canonicalSessionID(currentSessionID) == anchor.sessionID
            ? Self.updateResumeNotice
            : Self.updateRestartNotice
        return true
    }
}
