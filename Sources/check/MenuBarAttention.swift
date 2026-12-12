import AppKit
import CheckCore
import Foundation

// MARK: - 메뉴바 아이콘 · 점 · 글(맥 셋째 판 §4-4-7 · §6 decl-12 · 둘째 판 h5)
//
// 대표 12-12: "전체적으로 지저분하게 너무 많은 정보 다 표시할려고 하는 경향이 있어". 메뉴바는 늘 떠 있는 자리라 더 그렇다.
//  · 글 — 근무 중에만 시:분. 근무 밖엔 마스코트만('오프' 없앰). 글은 할 일이 있을 때만: '대기'(못 보낸 근무 기록) · '로그인'(로그인이 풀림).
//  · 점 — 사람이 기다릴 때(메시지 · 콕 · 게임 신청 · 가입 요청 · 가입 결과)와 로그아웃 · 꼭 해야 하는 업데이트. 새 버전은 팝오버에서
//    한 번 보면 끈다(`UpdateCheckStore.menuBarDotSeen`) — 업데이트를 미룬 사람의 점이 늘 켜져 새 메시지를 못 알아채던 결함.
//  · 말풍선 — 아이콘에 마우스를 올리면 점이 왜 켜졌는지('가입 요청 1건 · 새 메시지가 있어요'), 점이 없으면 '근무 전' · '근무 중'.
//
// 점이 뜻하는 열두 가지를 다시 짜지 않는다(둘째 판 h5 fix_detail — 익숙한 점의 뜻을 덜 흔든다). 메뉴바에 초 숫자는 안 쓴다(v0.2.43).
// 새 방은 점에 안 켠다(#d_xydpun7g29KO).

extension MenuBarDotReasons {
    static let signedOutText = "로그인이 풀렸어요"
    static let updateRequiredText = "업데이트해야 써요"
    static func joinRequestsText(_ count: Int) -> String { "가입 요청 \(count)건" }
    static let joinOutcomeText = "가입 결과"
    static let unreadPokesText = "콕"
    static let newVersionText = "새 버전"
    /// 점이 없을 때의 말풍선(decl-12 — '오프' 가 가던 곳).
    static let offWorkToolTip = "근무 전"
    static let workingToolTip = "근무 중"
    static let pendingSyncToolTip = "아직 못 보낸 근무 기록이 있어요"

    /// 아이콘 말풍선 글. 문장 사유(로그인 · 막기)는 그대로, 나머지 이름들은 ' · ' 로 잇고 끝에 '이/가 있어요'를 붙인다.
    /// 순서는 `accessibilityDescription` 과 같다(사람이 기다리는 급한 것부터).
    func toolTip(isWorking: Bool, pendingSync: Bool) -> String {
        var sentences: [String] = []
        if signedOut { sentences.append(Self.signedOutText) }
        if updateRequired { sentences.append(Self.updateRequiredText) }
        var nouns: [String] = []
        if joinRequests > 0 { nouns.append(Self.joinRequestsText(joinRequests)) }
        if joinOutcome { nouns.append(Self.joinOutcomeText) }
        if unreadMessages { nouns.append(Self.unreadMessagesText) }
        if unreadPokes { nouns.append(Self.unreadPokesText) }
        if gomokuInvite { nouns.append(Self.gomokuInviteText) }
        if chessInvite { nouns.append(Self.chessInviteText) }
        if tetrisInvite { nouns.append(Self.tetrisInviteText) }
        if rummyInvite { nouns.append(Self.rummyInviteText) }
        if reversiInvite { nouns.append(Self.reversiInviteText) }
        if mahjongInvite { nouns.append(Self.mahjongInviteText) }
        if mahjongAway { nouns.append(Self.mahjongAwayText) }
        if crossyDuelInvite { nouns.append(Self.crossyDuelInviteText) }
        if alkkagiInvite { nouns.append(Self.alkkagiInviteText) }
        if yutInvite { nouns.append(Self.yutInviteText) }
        if tugInvite { nouns.append(Self.tugInviteText) }
        if hillDuelInvite { nouns.append(Self.hillDuelInviteText) }
        if bumpSoccerInvite { nouns.append(Self.bumpSoccerInviteText) }
        if openReports { nouns.append(Self.openReportsText) }
        if updateAvailable { nouns.append(Self.newVersionText) }
        if let last = nouns.last {
            sentences.append(nouns.joined(separator: " · ") + Self.subjectParticle(after: last) + " 있어요")
        }
        if !sentences.isEmpty { return sentences.joined(separator: " · ") }
        if pendingSync { return Self.pendingSyncToolTip }
        return isWorking ? Self.workingToolTip : Self.offWorkToolTip
    }

    /// 받침이 있으면 '이', 없으면 '가'. 한글 음절이 아니면(숫자 · 영문) '이'.
    static func subjectParticle(after word: String) -> String {
        guard let scalar = word.unicodeScalars.last, (0xAC00...0xD7A3).contains(scalar.value) else { return "이" }
        return (scalar.value - 0xAC00) % 28 == 0 ? "가" : "이"
    }
}

extension WorkTimerStore {
    /// 메뉴바 글(맥 셋째 판 §4-4-7 1): 로그인이 풀렸으면 '로그인', 아니면 스토어가 갱신해 둔 `menuBarTitle`(시:분 · 대기 · 빈 글).
    /// 키가 없는 실행(개발 판)은 로그인할 수 없으니 그대로다.
    var menuBarLabelTitle: String {
        menuBarSignedOut ? MenuBarStatusFormatter.signedOutTitle : menuBarTitle
    }

    /// 로그인이 풀렸다(키는 있는데 세션이 없다) — 메뉴바 글 '로그인' · 점.
    var menuBarSignedOut: Bool { canSync && !isSignedIn }

    /// 내 그룹들에 기다리는 가입 요청의 합(그룹장 · 부그룹장 칸만 — `pendingRequestBadge`). 고른 그룹 것도 센다(메뉴바는 그룹을 안 가린다).
    var menuBarJoinRequestCount: Int {
        myGroups.reduce(0) { $0 + pendingRequestBadge(for: $1) }
    }
}

/// 상태바 아이콘의 말풍선(toolTip)을 싣는다. `MenuBarExtra` 는 라벨을 이미지 + 글로 납작하게 옮겨 SwiftUI `.help` 가 단추까지
/// 건너가지 않는다(`MenuBarStatusLabel.updateAvailable` 주석의 같은 사정) — 그래서 단추를 찾아 직접 싣는다.
@MainActor
enum MenuBarToolTip {
    /// 마지막으로 실은 글(같은 글을 다시 싣지 않는다).
    private static var applied: String?

    /// 다음 런루프에 싣는다(뷰 갱신 중에 AppKit 값을 바꾸지 않게). 단추가 아직 없으면(실행 직후) 1초 뒤 한 번 더.
    static func apply(_ text: String, retries: Int = 3) {
        guard applied != text else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard let button = statusButton() else {
                    guard retries > 0 else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        MainActor.assumeIsolated { apply(text, retries: retries - 1) }
                    }
                    return
                }
                if button.toolTip != text { button.toolTip = text }
                applied = text
            }
        }
    }

    /// 우리 상태 아이템 단추. `NSApp` 은 헤드리스 시험에서 nil 이다 — `if let` 으로만 받는다(`CheckWindowAnchor.statusItemButton` 주석).
    private static func statusButton() -> NSStatusBarButton? {
        guard let app: NSApplication = NSApp else { return nil }
        for window in app.windows {
            if let button = firstButton(in: window.contentView) { return button }
        }
        return nil
    }

    private static func firstButton(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let button = view as? NSStatusBarButton { return button }
        for subview in view.subviews {
            if let button = firstButton(in: subview) { return button }
        }
        return nil
    }
}
