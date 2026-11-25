import Foundation
import Observation

/// 지금 탭·순위 탭·위젯이 함께 쓰는 '내 그룹'과 '고른 그룹'(1.0.20 B안 보완 (5)). 짝 게이트 2(`groups_ui`)의 정본도 여기 하나다 —
/// 칩 줄 · 그룹/혼자 카드 · 메시지 그룹 절 · 📢 그룹 고르기 · 순위 칩 · 나 탭 '내 그룹' · 초대 링크 · '전체 순위' 스위치가 모두
/// `isVisible` 하나를 읽는다. 켜는 날까지는 false(= 지금 앱과 같은 모습).
///
/// 데이터: 11-28 CheckCore 넘김(`loadMyGroups`·`loadGroupBoard`·`GroupGates`) 뒤에 `apply(…)` 로 채운다. 그 전에는 데모만 채운다.
@MainActor
@Observable
package final class GroupsStore {
    /// 고른 그룹 id 를 두는 키. 위젯이 같은 그룹을 그리도록 App Group 기본값에 둔다(쓰는 곳은 앱 하나).
    package static let selectedKey = "groups.selectedTeamID.v1"

    /// `GroupGates.groupsUI`(로그인 뒤 `app_bootstrap`, 그 전 `client_release.features`). false 면 그룹 입구 여덟을 모두 숨긴다.
    package private(set) var isVisible = false
    /// 처음 든 순서(서버 순서 그대로 — 옮기기 없음, 보완 (5)).
    package private(set) var items: [GroupChipItem] = []
    package private(set) var cards: [String: GroupCardState] = [:]
    package private(set) var selectedID: String?

    @ObservationIgnored private let defaults: UserDefaults?

    package init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
    }

    /// 고른 그룹의 카드. 그룹이 0개면 nil(→ '혼자서도 돼요' 카드).
    package var selectedCard: GroupCardState? {
        guard let id = selectedID else { return nil }
        return cards[id]
    }

    package var hasGroups: Bool { !items.isEmpty }

    /// 메시지 탭·앱 아이콘 배지에 더할 대화방 안 읽음(알림 끈 방 제외). 숨김이면 0.
    package var chatBadge: Int { isVisible ? GroupsRules.chatBadge(items) : 0 }

    package func setVisible(_ visible: Bool) {
        guard isVisible != visible else { return }
        isVisible = visible
    }

    /// 서버(또는 데모)에서 받은 목록을 넣는다. 고른 그룹은 저장한 값이 목록에 있으면 지키고, 없으면 처음 든 그룹으로.
    package func apply(items: [GroupChipItem], cards: [GroupCardState]) {
        self.items = items
        self.cards = Dictionary(cards.map { ($0.groupID, $0) }, uniquingKeysWith: { _, new in new })
        let resolved = GroupsRules.resolvedSelection(saved: selectedID ?? defaults?.string(forKey: Self.selectedKey), items: items)
        setSelected(resolved)
    }

    /// 칩·펼침 메뉴에서 고름. 목록에 없는 id 는 무시한다.
    package func select(_ id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        setSelected(id)
    }

    /// 로그아웃 사슬(`MobileAppModel.sessionDidSignOut`). 다음 사람에게 앞 사람의 그룹·고른 그룹이 남지 않게 저장한 값도 지운다.
    package func reset() {
        items = []
        cards = [:]
        selectedID = nil
        isVisible = false
        defaults?.removeObject(forKey: Self.selectedKey)
    }

    private func setSelected(_ id: String?) {
        selectedID = id
        if let id { defaults?.set(id, forKey: Self.selectedKey) } else { defaults?.removeObject(forKey: Self.selectedKey) }
    }
}
