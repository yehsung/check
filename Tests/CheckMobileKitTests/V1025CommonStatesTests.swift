import Foundation
import Testing
@testable import CheckMobileKit

/// 1.0.25 새 디자인 §10 공통 상태 — 토스트(C21) · 빈 화면(C19). 화면은 `#if os(iOS)` 라 소스 계약(주석 걷고)으로 잰다.
@MainActor
@Suite("1.0.25 공통 상태 — 공용 토스트 · 카드 밖 빈 화면")
struct V1025CommonStatesTests {
    static let toastSites = [
        "Messages/MessageMuteNoticeLine.swift",
        "Messages/ChatReactionViews.swift",
        "Messages/MessagesConversationView.swift",
        "Groups/GroupChatViews.swift",
        "Groups/GroupHomeViews.swift",
        "Groups/GroupDepartureNoticeOverlay.swift",
        "Now/NowTodoSection.swift",
        // 〔1.0.26 게임 스위치 v2〕 게임 탭 아래 한 줄(꺼진 게임 링크 · 끝난 신청) — 검은 알약에서 공용 토스트로.
        "Games/GamesDuelInviteProbe.swift",
    ]

    @Test("토스트: 검은 알약 리터럴이 없고 공용 AingToast(떠 있는 작은 유리)를 쓴다")
    func toasts() throws {
        for path in Self.toastSites {
            let code = try IntegrationContractTests.code("Sources/CheckMobileKit/" + path)
            #expect(code.contains("AingToast("), "\(path) 가 공용 토스트를 안 쓴다")
            #expect(!code.contains("Capsule().fill(Color.black.opacity(0.78))") && !code.contains("Capsule().fill(.black.opacity(0.78))")
                    && !code.contains("Capsule().fill(Color.black.opacity(0.8))") && !code.contains("Capsule().fill(Color.black.opacity(0.85))"),
                    "\(path) 에 검은 알약이 남았다")
        }
        let undo = try GamesChessSpectateTests.block(of: "struct NowUndoToast: View",
                                                     in: try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTodoSection.swift"))
        #expect(undo.contains("actionTitle: NowText.todoUndo") && undo.contains("store.undoDelete()"))
        let mute = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessageMuteNoticeLine.swift")
        #expect(mute.contains("notice.isError ? \"exclamationmark.circle.fill\" : nil") && mute.contains("symbolTint: MobileTheme.danger"),
                "실패 알림이 빨간 기호를 잃었다")
    }

    @Test("빈 목록: 순위 · 그룹 찾기 = 카드 밖 빈 화면(기호 + 한 줄) · 실패 = 공용 실패 줄")
    func empties() throws {
        let rank = try GamesChessSpectateTests.block(of: "struct RankingsEmptyCard: View",
                                                     in: try IntegrationContractTests.code("Sources/CheckMobileKit/Rankings/RankingsTab.swift"))
        #expect(rank.contains("EmptyStateView(systemImage: \"trophy\", message: text)") && rank.contains("LoadFailureRow(text, retry: retry)"))
        let find = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupDiscoverViews.swift")
        #expect(find.contains("EmptyStateView(systemImage: \"magnifyingglass\", message: GroupsRules.publicEmptyText(query: groups.publicQuery))"))
        #expect(find.contains("LoadFailureRow(GroupsText.findFailed)"))
        let empty = try GamesChessSpectateTests.block(of: "package struct EmptyStateView: View",
                                                      in: try IntegrationContractTests.code("Sources/CheckMobileKit/Components/MobileComponents.swift"))
        #expect(empty.contains("package init(systemImage: String, message: String"), "제목 없는 빈 화면 꼴이 없다")
    }

    @Test("시트 머리: 그룹 시트 ✕ 도 왼쪽(cancellationAction) · 기호 17 · 제목 type17")
    func sheetHeader() throws {
        let chrome = try GamesChessSpectateTests.block(of: "struct GroupSheetChrome<Content: View>: View",
                                                       in: try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupSheetViews.swift"))
        #expect(chrome.contains("ToolbarItem(placement: .cancellationAction)") && !chrome.contains(".topBarTrailing"))
        #expect(chrome.contains(".font(.system(size: 17, weight: .semibold))") && chrome.contains("Text(title).font(MobileTheme.type17)"))
        let close = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/SheetChrome.swift")
        #expect(close.contains(".font(.system(size: 17, weight: .semibold))") && !close.contains(".font(.system(size: 15, weight: .semibold))"))
    }
}
