#if DEBUG
import Foundation

/// 그룹 화면 데모(DEBUG 전용 — Release 에서 컴파일되지 않는다). CheckCore 넘김(11-28) 전이라 서버 픽스처 대신 화면 상태를 바로 넣는다.
///
///     simctl launch <기기> com.yehsung.aingcheck -AingCheckDemo YES -AingCheckDemoRoute now -AingCheckDemoGroups two|five|solo
///
/// - two: 소마 15기(운영자 관리, 79명) · 주말 스터디(그룹장, 6명) — 주말 스터디를 고른 모습(그림 ①)
/// - five: 그룹 다섯(칩 대신 펼침 메뉴 — 보완 (6))
/// - solo: 그룹 0개(‘혼자서도 돼요’ 카드 — 보완 (2))
/// 깃발이 없으면 아무것도 하지 않는다(= 숨김, 지금 앱 그대로).
@MainActor
enum MobileDemoGroups {
    static let argument = "-AingCheckDemoGroups"

    static func scene(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    static func apply(to store: GroupsStore, arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard let scene = scene(arguments: arguments) else { return }
        store.setVisible(true)
        switch scene {
        case "solo":
            store.apply(items: [], cards: [])
        case "five":
            let names = ["소마 15기", "주말 스터디", "새벽 커피단", "알고리즘 모각코", "독서실 메이트"]
            let items = names.enumerated().map { GroupChipItem(id: "g\($0.offset)", name: $0.element, memberCount: [79, 6, 12, 31, 8][$0.offset]) }
            store.apply(items: items, cards: items.map { GroupCardState(groupID: $0.id, name: $0.name, memberCount: $0.memberCount ?? 0) })
            store.select("g1")
        default:
            let items = [
                GroupChipItem(id: "g-soma", name: "소마 15기", memberCount: 79, chatUnread: 12, chatMuted: true),
                GroupChipItem(id: "g-weekend", name: "주말 스터디", memberCount: 6, chatUnread: 3, pendingRequests: 2),
            ]
            let cards = [
                GroupCardState(groupID: "g-soma", name: "소마 15기", adminManaged: true, memberCount: 79,
                               workingNames: ["다나", "하린", "민준"], averageSeconds: 22 * 3600 + 10 * 60, chatUnread: 12),
                GroupCardState(groupID: "g-weekend", name: "주말 스터디", role: .owner, isPublic: true, memberCount: 6,
                               workingNames: ["다나", "민준", "나"], averageSeconds: 15 * 3600 + 40 * 60, chatUnread: 3, pendingRequests: 2),
            ]
            store.apply(items: items, cards: cards)
            store.select("g-weekend")
        }
    }
}
#endif
