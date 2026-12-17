import CheckCore
import Foundation
import Observation

// 〔1.0.25 · B10 · #d_SYtpjKuTFxfA〕 앱을 보고 있을 때 받은 **다른** 1:1 대화 · 그룹 대화방 새 글 → 시스템 알림 대신 위에서 내려오는 앱 안 배너.
// 두 폰 가운데 안드로이드 판 14가 먼저 만들었다(6692ea02 · e1bced6f — 인계 `.claude/feature-survey-1206/android/android-v14-b10-done.md`).
// 규칙 · 글자는 그쪽 `MessageBannerStore.kt` 와 같다. 서버 고침 없음(푸시 본문 그대로).
//
// 규칙
// - 지금 보고 있는 그 대화 · 방의 글은 띄우지 않는다(푸시 조정자가 먼저 숨긴다 · 기다리던 배너도 띄우기 직전 다시 본다).
// - 화면이 바쁘면(시트 · 풀스크린 커버 · 대결 판 · 미니게임 판 — 확성기 배너를 미루는 바탕과 같은 판정) 받지 않는다 → 시스템 알림 그대로(알림을 잃지 않는다).
// - 확성기 배너와 겹치면 차례로: 확성기가 떠 있으면 기다리고(가장 새 글 하나만), 이 배너가 떠 있으면 확성기가 기다린다.
// - 다른 대화의 새 글이 오면 지금 배너를 그 글로 갈아 끼운다(시스템 알림처럼 가장 새 것). 안 읽은 수는 배지가 맡는다.
// - 5초 뒤 저절로 올라간다. 누르고 있는 동안은 멈추고 놓으면 다시 5초. 보이스오버가 켜져 있으면 저절로 닫지 않는다(확성기 배너와 같다).
// - 기다리던 글이 60초를 넘겼으면 버린다(묵은 알림을 늦게 띄우지 않는다).
// - 로그아웃 · 계정 바뀜이면 떠 있는 것 · 기다리는 것 모두 비운다.
//
// 뷰(`MessageBannerOverlay`, iOS 전용)는 그리기 · 손짓만 한다 — 판정은 전부 여기 두어 맥 스위트가 잰다.

/// 배너 한 장 — 시스템 알림이 될 뻔한 제목 · 본문 그대로(1:1 = 보낸 사람 · 글, 그룹 = 그룹 이름 · '이름: 글').
package struct MessageBanner: Equatable, Sendable, Identifiable {
    /// 알림을 눌렀을 때와 같은 곳을 연다(`payload.route`).
    package let payload: PushPayload
    package let title: String
    package let body: String
    package let receivedAt: Date
    /// 뷰가 카드를 갈아 끼울 때 쓰는 열쇠(같은 대화에서 글이 또 와도 새 카드).
    package let serial: Int

    package var id: Int { serial }
    package var peerID: String? { payload.messagePeerID }
    package var teamID: String? { payload.groupChatTeamID }

    package init(payload: PushPayload, title: String, body: String, receivedAt: Date, serial: Int = 0) {
        self.payload = payload
        self.title = title
        self.body = body
        self.receivedAt = receivedAt
        self.serial = serial
    }

    /// 앞에서 받은 알림 → 배너. 1:1 메시지(확성기 아님) · 그룹 대화방 새 글만, 알림 제목 · 본문이 둘 다 있을 때만.
    /// 그 밖(대결 신청 · 제보 답장 · 근무 확인 · 가입 요청 · 제목 없는 알림)은 nil — 예전처럼 시스템 알림.
    package static func make(payload: PushPayload, alert: PushAlert?, receivedAt: Date) -> MessageBanner? {
        guard payload.megaphoneID == nil, payload.messagePeerID != nil || payload.groupChatTeamID != nil,
              let title = alert?.title, let body = alert?.body else { return nil }
        return MessageBanner(payload: payload, title: title, body: body, receivedAt: receivedAt)
    }

    fileprivate func numbered(_ serial: Int) -> MessageBanner {
        MessageBanner(payload: payload, title: title, body: body, receivedAt: receivedAt, serial: serial)
    }
}

package enum MessageBannerRules {
    /// 떠 있는 시간(초) — 시스템 머리 알림과 비슷하게 짧다(확성기 배너의 1분은 글을 읽히려는 것이라 다르다).
    package static let displaySeconds: TimeInterval = 5
    /// 확성기 뒤에서 기다린 글을 띄울 수 있는 한도(초).
    package static let freshnessSeconds: TimeInterval = 60
    /// 본문 줄 수.
    package static let bodyLineLimit = 2
    /// 얼굴(1:1 = 상대 얼굴 · 그룹 = 그룹 표지) 크기.
    package static let faceSize: CGFloat = 32

    package static func isFresh(receivedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(receivedAt) <= freshnessSeconds
    }

    /// 확성기 배너 오버레이의 다시 보기 고리가 이 배너 몫으로 더 셀 수(떠 있음 · 기다림) — 바빠지면 내리고, 확성기가 닫히면 이어 띄우려고.
    package static func pollWeight(hasCurrent: Bool, hasPending: Bool) -> Int {
        (hasCurrent ? 1 : 0) + (hasPending ? 1 : 0)
    }
}

/// 배너 글자(안드로이드 `MessageBannerText` 와 같은 글).
package enum MessageBannerText {
    package static let close = "닫기"
    /// 보이스오버 동작 이름(카드를 열 때).
    package static let openAction = "대화 열기"

    /// 카드 본문 — 서식 기호 · 이모티콘 토큰을 벗긴 글(확성기 배너 · 맥과 같은 `ChatMarkdown.plainPreview`).
    package static func shownBody(_ body: String) -> String {
        ChatMarkdown.plainPreview(body)
    }

    /// 보이스오버 라벨 — 화면과 같은 글.
    package static func accessibilityLabel(title: String, body: String) -> String {
        "\(title), \(shownBody(body))"
    }
}

@MainActor
@Observable
package final class MessageBannerStore {
    /// 지금 떠 있는 배너(오버레이가 그린다).
    package private(set) var current: MessageBanner?
    /// 확성기 배너가 떠 있어 기다리는 가장 새 글 하나.
    package private(set) var pending: MessageBanner?
    package private(set) var isTimerPaused = false

    /// 화면이 바쁜가(시트 · 풀스크린 커버 · 대결 판 · 미니게임 판). 바쁘면 받지 않고 시스템 알림으로 둔다.
    @ObservationIgnored package var isScreenBusy: @MainActor () -> Bool = { false }
    /// 확성기 배너가 떠 있는가 — 떠 있으면 차례를 기다린다.
    @ObservationIgnored package var isBlocked: @MainActor () -> Bool = { false }
    /// 그 대화 · 방을 지금 보고 있는가 — 기다린 글을 띄우기 직전에 다시 본다.
    @ObservationIgnored package var isViewing: @MainActor (MessageBanner) -> Bool = { _ in false }
    /// 보이스오버가 켜져 있는가 — 켜져 있으면 저절로 닫지 않는다.
    @ObservationIgnored package var holdsAutoDismiss: @MainActor () -> Bool = { false }
    /// 배너를 눌렀다 — 알림을 눌렀을 때와 같은 곳을 연다.
    @ObservationIgnored package var onOpen: (@MainActor (PushPayload) -> Void)?
    /// 떠 있던 배너가 사라졌다 — 기다리던 확성기 배너가 이어 뜬다.
    @ObservationIgnored package var onCleared: (@MainActor () -> Void)?
    @ObservationIgnored package var clock: () -> Date
    /// 타이머(확성기 배너와 같은 주입 꼴 — 시험이 5초를 기다리지 않는다).
    @ObservationIgnored package var schedule: MegaphoneBannerSchedule

    @ObservationIgnored private var timerToken = 0
    @ObservationIgnored private var serial = 0

    package init(clock: @escaping () -> Date = { Date() }, schedule: MegaphoneBannerSchedule? = nil) {
        self.clock = clock
        self.schedule = schedule ?? MegaphoneBannerStore.sleepSchedule
    }

    /// 지금 받을 수 있는가(아니면 시스템 알림으로 둔다).
    package func accepts() -> Bool { !isScreenBusy() }

    /// 새 글. 확성기 배너가 떠 있으면 기다리고(가장 새 것 하나), 아니면 바로 띄운다(떠 있던 배너는 새 글로 갈아 끼운다).
    package func present(_ banner: MessageBanner) {
        serial += 1
        let numbered = banner.numbered(serial)
        if isBlocked() || isScreenBusy() {
            pending = numbered
            return
        }
        show(numbered)
    }

    /// 확성기 배너가 닫혔거나 화면 바쁨이 바뀌었다 — 바빠졌으면 떠 있던 배너를 내리고, 풀렸으면 기다리던 글을 띄운다.
    package func sync() {
        if current != nil, isScreenBusy() { dismissCurrent() }
        guard let waiting = pending else { return }
        guard current == nil, !isBlocked(), !isScreenBusy() else { return }
        pending = nil
        guard MessageBannerRules.isFresh(receivedAt: waiting.receivedAt, now: clock()), !isViewing(waiting) else { return }
        show(waiting)
    }

    /// [닫기] · 위로 쓸기 · 5초.
    package func dismissCurrent() {
        guard current != nil else { return }
        timerToken += 1
        current = nil
        if isTimerPaused { isTimerPaused = false }
        onCleared?()
    }

    /// 카드를 눌렀다 — 닫고 그 대화를 연다.
    package func open() {
        guard let shown = current else { return }
        dismissCurrent()
        onOpen?(shown.payload)
    }

    /// 누르고 있는 동안 멈춘다.
    package func pauseTimer() {
        guard current != nil else { return }
        isTimerPaused = true
        timerToken += 1
    }

    /// 놓았다 — 다시 5초.
    package func resumeTimer() {
        guard current != nil else { return }
        isTimerPaused = false
        restartTimer()
    }

    /// 보이스오버가 켜지거나 꺼졌다.
    package func autoDismissHoldChanged() {
        if current != nil, !isTimerPaused { restartTimer() }
    }

    /// 로그아웃 · 계정 바뀜.
    package func reset() {
        timerToken += 1
        current = nil
        pending = nil
        isTimerPaused = false
    }

    private func show(_ banner: MessageBanner) {
        if pending != nil { pending = nil }
        current = banner
        if isTimerPaused { isTimerPaused = false }
        restartTimer()
    }

    private func restartTimer() {
        timerToken += 1
        guard !holdsAutoDismiss() else { return }
        let token = timerToken
        schedule(MessageBannerRules.displaySeconds) { [weak self] in
            guard let self, self.timerToken == token, self.current != nil else { return }
            self.dismissCurrent()
        }
    }
}
