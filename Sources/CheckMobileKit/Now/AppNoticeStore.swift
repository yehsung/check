import CheckCore
import Foundation
import Observation

// 〔1.0.25 · F05〕 운영자 공지 카드(지금 탭 맨 위 한 장) — 판 나누기 #d_yqxZzEGZ7LPn 1.0.25 몫.
// 정본: 안드로이드 판 10 WP-17 `core/stores/notice/AppNoticeStore.kt` · `ui/screens/now/AppNoticeCard.kt`(판정 · 글 그대로 옮김).
// 그 전까지 아이폰은 공지를 아예 부르지 않았다(`.claude/feature-survey-1206/HANDOFF-추천11-기기별.md` F05).
//  · 읽기: 공용 `fetchAppNoticeFeed(platform: .ios)`(`app_notice_feed` — 로그인 토큰으로, 서버가 내 그룹과 겹치는 공지만 준다). 두 모드 같은 모양.
//  · 때: 로그인 뒤 첫 활성화(로그아웃이 시각을 비운다) · 앱이 앞으로 올 때(5분 스로틀) · 운영자 방송 `app_config`(스로틀 없이).
//  · 실패 · 모양 오류(status 가 ok 아님 · 칸 빠짐) · 함수 없는 서버 → 카드 없음(지어내지 않는다).
//  · 닫은 id 는 **계정별**로 기기에 기억한다(로그아웃해도 남는다). 같은 id 는 다시 안 뜨고 새 id 는 뜬다.
//  · `team_ids` 가 있으면 내 그룹과 겹칠 때만 그린다(서버가 거른 것을 한 번 더 — 방금 나간 그룹 공지가 남지 않게). 내 그룹을 아직 모르면 그룹 공지는 안 그린다.

/// 카드 한 장에 그릴 값(검사를 지난 공지). `teamIDs` 가 비면 모두에게.
package struct AppNoticeCard: Equatable, Sendable, Identifiable {
    package let id: String
    package let title: String
    package let body: String
    package let linkURL: URL?
    package let linkLabel: String?
    package let teamIDs: [String]
}

/// 공지 카드 글자(안드로이드 `AppNoticeText` 와 같다).
package enum AppNoticeText {
    /// 링크는 있는데 서버가 단추 글자를 안 줬을 때.
    package static let defaultLinkTitle = "자세히 보기"
    package static let dismiss = "공지 닫기"
    /// 보이스오버 머리(카드 글을 한 덩어리로 읽는다).
    package static let accessibilityHeading = "운영자 공지"
}

/// 공지 판정(순수 — 시험이 값으로 잰다).
package enum AppNoticeRules {
    /// 기억해 둘 닫은 id 상한(오래된 것부터 버린다).
    package static let dismissedLimit = 50
    /// 본문 줄 상한(지금 탭 첫 화면을 밀어내지 않게 — 안드로이드와 같은 4줄).
    package static let bodyLineLimit = 4

    /// 응답 → 그릴 수 있는 카드들(서버 순서 그대로). status 가 `ok` 가 아니면 하나도 없다.
    /// 한 장마다 id · 제목 · 본문의 앞뒤 공백을 걷어 비면 버린다. 링크는 채팅 링크와 같은 문(`ChatMarkdown.openableLink` — http(s) ·
    /// 사용자 정보 · 호스트 `%` · 공백 · 비ASCII 없음)을 지날 때만, 단추 글자는 링크가 있고 비지 않을 때만.
    package static func cards(_ feed: AppNoticeFeed?) -> [AppNoticeCard] {
        guard let feed, feed.status == .ok else { return [] }
        return (feed.items ?? []).compactMap { item in
            guard let id = trimmed(item.id), let title = trimmed(item.title), let body = trimmed(item.body) else { return nil }
            let link = trimmed(item.linkUrl).flatMap { ChatMarkdown.openableLink($0) }
            return AppNoticeCard(
                id: id,
                title: title,
                body: body,
                linkURL: link,
                linkLabel: link == nil ? nil : trimmed(item.linkLabel),
                teamIDs: (item.teamIds ?? []).filter { !$0.isEmpty }
            )
        }
    }

    /// 지금 그릴 한 장: 닫지 않았고 · 대상이 모두이거나 내 그룹과 겹치는 첫 카드. `myGroupIDs` nil = 소속을 아직 모름(그룹 공지는 그리지 않는다).
    package static func pick(_ cards: [AppNoticeCard], dismissed: Set<String>, myGroupIDs: Set<String>?) -> AppNoticeCard? {
        cards.first { card in
            !dismissed.contains(card.id)
                && (card.teamIDs.isEmpty || (myGroupIDs.map { mine in card.teamIDs.contains { mine.contains($0) } } ?? false))
        }
    }

    /// [링크] 단추 글자.
    package static func linkTitle(_ card: AppNoticeCard) -> String { card.linkLabel ?? AppNoticeText.defaultLinkTitle }

    /// 닫은 id 저장 칸(계정별 — 로그아웃해도 남는다: 다시 로그인해도 닫은 공지는 다시 안 뜬다).
    package static func dismissedKey(userID: String) -> String { "aingcheck.notice.dismissed.\(userID)" }

    private static func trimmed(_ text: String?) -> String? {
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}

/// 공지 카드 스토어 — 지금 탭 스토어가 하나 쥔다(`NowStore.appNotice`). 화면은 `visibleNotice(myGroupIDs:)` 하나만 읽는다.
/// 자리 API: `appDidBecomeActive()`(스로틀) · `serverConfigDidChange()`(`app_config` — 스로틀 없음) · `refresh()` · `dismiss(_:)` · `reset()`(로그아웃).
@MainActor
@Observable
package final class AppNoticeStore {
    @ObservationIgnored package let context: MobileContext
    /// 앞으로 올 때 다시 묻는 최소 간격(초 — 맥 공지 감시 · 안드로이드와 같은 5분).
    @ObservationIgnored package var foregroundThrottleSeconds: Double = 300

    /// 마지막으로 받은(검사를 지난) 카드들 — 실패 · 모양 오류 · 함수 없음이면 빈 목록.
    package private(set) var cards: [AppNoticeCard] = []
    /// 이 계정이 닫은 id(`dismissedOwner` 의 것).
    package private(set) var dismissedIDs: Set<String> = []

    @ObservationIgnored private var dismissedOrder: [String] = []
    @ObservationIgnored private var dismissedOwner: String?
    @ObservationIgnored private var lastAttemptAt: Date?
    @ObservationIgnored private var inFlight: Task<Void, Never>?
    /// 날아가는 중에 온 다시 묻기(`app_config`) — 끝나면 한 번 더 묻는다(그 답은 방송 앞 상태일 수 있다).
    @ObservationIgnored private var rerunQueued = false
    /// 물은 횟수(시험).
    @ObservationIgnored package private(set) var fetchCount = 0

    package init(context: MobileContext) {
        self.context = context
    }

    /// 묻는 중인가(시험 · 진단).
    package var isRefreshing: Bool { inFlight != nil }

    /// 지금 그릴 한 장(없으면 nil). `myGroupIDs` 는 내 그룹(아직 모르면 nil).
    package func visibleNotice(myGroupIDs: Set<String>?) -> AppNoticeCard? {
        guard context.session.isSignedIn, let userID = context.session.userID, dismissedOwner == userID else { return nil }
        return AppNoticeRules.pick(cards, dismissed: dismissedIDs, myGroupIDs: myGroupIDs)
    }

    /// 앱이 앞으로 왔다(로그인 직후 첫 활성화 포함) — 마지막으로 물은 지 `foregroundThrottleSeconds` 가 지났을 때만.
    package func appDidBecomeActive() {
        if let last = lastAttemptAt, context.clock.now().timeIntervalSince(last) < foregroundThrottleSeconds { return }
        refresh()
    }

    /// 운영자 방송 `app_config`(켜는 날 · 되돌리는 날 — 그때 공지가 바뀐다) — 스로틀 없이 묻는다.
    package func serverConfigDidChange() {
        refresh()
    }

    /// 한 번 묻는다(날아가는 중이면 겹쳐 띄우지 않고 끝난 뒤 한 번 더). 로그인 상태에서만.
    package func refresh() {
        guard context.session.isSignedIn, let userID = context.session.userID else { return }
        if inFlight != nil {
            rerunQueued = true
            return
        }
        rerunQueued = false
        loadDismissed(userID: userID)
        lastAttemptAt = context.clock.now()
        fetchCount += 1
        let generation = context.generation
        let context = context
        let service = context.service
        inFlight = Task { [weak self] in
            let feed: AppNoticeFeed?
            do {
                feed = try await context.withMobileSessionRetry { session in
                    try await service.fetchAppNoticeFeed(accessToken: session.accessToken, platform: .ios)
                }
            } catch {
                guard let self else { return }
                guard generation == context.generation else { return }
                self.inFlight = nil
                if AuthErrorRules.classify(error) == .cancelled { return }
                // 실패 · 모양 오류(디코드 실패) → 카드 없음.
                self.apply([], rerun: true)
                return
            }
            guard let self, generation == context.generation, userID == context.session.userID else { return }
            self.inFlight = nil
            // 함수 없음(nil) → 카드 없음.
            self.apply(AppNoticeRules.cards(feed), rerun: true)
        }
    }

    private func apply(_ next: [AppNoticeCard], rerun: Bool) {
        if cards != next { cards = next }
        if rerun, rerunQueued { refresh() }
    }

    /// [닫기] — 이 계정에 그 id 를 남기고 카드를 내린다. 같은 id 는 다시 안 뜬다(새 id 는 뜬다).
    package func dismiss(_ id: String) {
        guard let userID = context.session.userID, !id.isEmpty else { return }
        loadDismissed(userID: userID)
        guard !dismissedIDs.contains(id) else { return }
        let order = Array((dismissedOrder + [id]).suffix(AppNoticeRules.dismissedLimit))
        dismissedOrder = order
        dismissedIDs = Set(order)
        context.storage.defaults.set(order, forKey: AppNoticeRules.dismissedKey(userID: userID))
    }

    /// 로그아웃(세대 바뀜) — 받은 카드 · 시각을 비운다(다음 로그인 첫 활성화가 곧바로 묻는다). 닫은 id 저장본은 계정별이라 그대로 둔다.
    package func reset() {
        inFlight?.cancel()
        inFlight = nil
        rerunQueued = false
        lastAttemptAt = nil
        if !cards.isEmpty { cards = [] }
        dismissedOwner = nil
        dismissedOrder = []
        if !dismissedIDs.isEmpty { dismissedIDs = [] }
    }

    private func loadDismissed(userID: String) {
        guard dismissedOwner != userID else { return }
        let stored = context.storage.defaults.array(forKey: AppNoticeRules.dismissedKey(userID: userID)) as? [String] ?? []
        dismissedOwner = userID
        dismissedOrder = stored
        dismissedIDs = Set(stored)
    }
}
