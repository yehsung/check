import CheckCore
import Foundation
#if os(iOS)
import SwiftUI
#endif

// 〔1.0.25 · F11〕 대결 판 · 대기방에서 상대를 신고 · 차단하는 입구 — 결재 #d_JuwU2uJAZ86e "지금 하기"(판 나누기 #d_yqxZzEGZ7LPn 1.0.25 몫).
// 대표 답 범위: 안드로이드처럼 대결 판(체스 · 뒤집기 · 테트리스 · 길건너 · 알까기 — 오목은 판 안 대화에 이미 있음)과 대기방 줄에서.
// 큐브 · 마작 판 안 신고는 범위 밖. 정본: 안드로이드 판 10 WP-05 `DuelSafety.kt` · `DuelReport.kt`(`report_target('duel_match'|'duel_room')`).
//
// 아이폰은 이미 있는 사람 신고 시트(`GroupReportSheet` — 이유 넷 · '기타' 200자 · [신고하고 차단])와 차단 확인(`MessagesBlockConfirmSheet`)을
// 그대로 쓰고 **보내는 대상만** 대결로 바꾼다(`GroupReportTarget.duelMatch` · `.duelRoom` → `report_target(kind, p_target_user, p_ref)`).
// 메뉴 항목은 프로필 ⋯ 와 같은 셋([신고] · [신고하고 차단] · [차단]). 신고 문(`GroupsStore.canReport`)이 닫혔거나 메시지 스토어가 없으면 메뉴가 없다.

/// 대결 신고 대상 판정(순수 — 시험이 값으로 잰다). nil = 메뉴를 세우지 않는다.
package enum GamesDuelSafetyRules {
    /// 판 화면의 상대: 빈 id · 나 · 로봇 판이면 nil. id 는 소문자로(서버 uuid 글자).
    package static func matchTarget(peerID: String?, myID: String?, isRobot: Bool, matchID: String?) -> GroupReportTarget? {
        guard !isRobot, let peer = person(peerID, myID: myID) else { return nil }
        return .duelMatch(userID: peer, matchID: ref(matchID))
    }

    /// 대기방 줄의 방장: 빈 id · 내 방이면 nil.
    package static func roomTarget(hostID: String?, myID: String?, roomID: String?) -> GroupReportTarget? {
        guard let host = person(hostID, myID: myID) else { return nil }
        return .duelRoom(userID: host, roomID: ref(roomID))
    }

    /// 메뉴 문: 신고 문(report_target — 그룹 화면 문을 따른다)이 열렸고 차단할 메시지 스토어가 있다.
    package static func isOpen(canReport: Bool, hasMessages: Bool) -> Bool { canReport && hasMessages }

    private static func person(_ raw: String?, myID: String?) -> String? {
        guard let id = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !id.isEmpty else { return nil }
        if let myID, id == myID.lowercased() { return nil }
        return id
    }

    private static func ref(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !value.isEmpty else { return nil }
        return value
    }
}

#if os(iOS)
extension EnvironmentValues {
    /// 대결 신고 메뉴가 닿을 스토어 묶음(게임 탭 뿌리가 단다 — 로비 · 판 화면 · 대기방 줄이 함께 읽는다).
    @Entry var duelSafetyLinks: MobileStoreLinks? = nil
}

/// 대결 상대 ⋯ 메뉴([신고] · [신고하고 차단] · [차단]) — 시트만 연다(차단은 확인을 지나야만 나간다).
struct GamesDuelSafetyMenu: View {
    let target: GroupReportTarget?
    let peerName: String
    @Environment(\.duelSafetyLinks) private var links
    @State private var reportMode: ReportMode?
    @State private var confirmsBlock = false

    private enum ReportMode: Identifiable {
        case report, reportAndBlock
        var id: Self { self }
    }

    var body: some View {
        if let target, let peerID = target.duelPeerID, let groups = links?.groups, let messages = links?.messages,
           GamesDuelSafetyRules.isOpen(canReport: groups.canReport, hasMessages: true),
           peerID != messages.context.session.userID?.lowercased() {
            Menu {
                Button(GroupsText.report, systemImage: "exclamationmark.bubble") { reportMode = .report }
                Button(GroupsText.reportAndBlock, systemImage: "exclamationmark.octagon", role: .destructive) { reportMode = .reportAndBlock }
                Button(GroupsText.block, systemImage: "nosign", role: .destructive) { confirmsBlock = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(MobileTheme.label2)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(MobileTheme.fill))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(BlockReportText.menuAccessibilityLabel))
            .sheet(item: $reportMode) { mode in
                GroupReportSheet(groups: groups, target: target, personName: peerName, andBlock: mode == .reportAndBlock,
                                 startsLarge: true, onSent: {
                                     if mode == .reportAndBlock { messages.blockPeer(peerID) }
                                 })
            }
            .sheet(isPresented: $confirmsBlock) {
                MessagesBlockConfirmSheet(peerName: peerName, startsLarge: true, onConfirm: {
                    confirmsBlock = false
                    messages.blockPeer(peerID)
                }, onClose: { confirmsBlock = false })
            }
        }
    }
}

extension View {
    /// 판 화면 오른쪽 위 ⋯(대결 상대 신고 · 차단). 대상이 nil 이면(로봇 · 나 · 빈 id) 아무것도 더하지 않는다.
    func duelSafetyToolbar(_ target: GroupReportTarget?, peerName: String) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                GamesDuelSafetyMenu(target: target, peerName: peerName)
            }
        }
    }
}
#endif

extension GroupReportTarget {
    /// 대결 신고 대상의 사람 id(대결이 아니면 nil).
    package var duelPeerID: String? {
        switch self {
        case .duelMatch(let userID, _), .duelRoom(let userID, _): return userID
        case .group, .groupPhoto, .chatMessage, .profile: return nil
        }
    }
}
