#if os(iOS)
import SwiftUI

/// 그룹 화면 순위 줄을 누르면 뜨는 사람 시트(명세 3 ◇ · MS-01 · SF-06): [메시지 보내기] · [신고] · [신고하고 차단] · [차단].
/// - 신고는 `report_target` kind 'profile'(계약 §3-11 · §13-6 J). 서버는 닿을 수 있는 사람만 받는다.
/// - [신고하고 차단]은 **신고 → 차단** 순서다(§13-7 11-26 — 차단한 뒤엔 그 사람에게 닿지 않아 신고가 invalid). 신고가 받아진 뒤에만 차단한다.
/// - 차단은 1:1 대화 · 오목 채팅 · 지난 확성기와 같은 규약: 확인을 지나야만 한다. [차단]은 확인 시트(`MessagesBlockConfirmSheet`),
///   [신고하고 차단]은 '신고한 뒤 차단해요' 설명이 붙은 신고 시트가 그 확인이다. 차단을 부르는 자리는 `block()` 한 곳이다.
struct GroupPersonSheet: View {
    let groups: GroupsStore
    let name: String
    let userID: String
    let messages: MessagesStore?
    let router: MobileRouter

    @State private var confirmsBlock = false
    @State private var reportMode: ReportMode?
    @Environment(\.dismiss) private var dismiss

    private enum ReportMode: Identifiable {
        case report, reportAndBlock
        var id: Self { self }
    }

    var body: some View {
        GroupSheetChrome(title: name) {
            VStack(spacing: 12) {
                PersonAvatar(name: name, colorSeed: userID, userID: userID, size: 64)
                Button {
                    dismiss()
                    router.open(.message(peerID: userID))
                } label: {
                    Label(GroupsText.sendMessage, systemImage: "bubble.left")
                }
                .buttonStyle(AingButtonStyle(.filled, size: .lg, fillsWidth: true))
                HStack(spacing: 8) {
                    if groups.canReport {
                        Button(GroupsText.report) { reportMode = .report }
                            .buttonStyle(AingButtonStyle(.gray, size: .lg, fillsWidth: true))
                    }
                    if messages != nil {
                        Button(GroupsText.block, role: .destructive) { confirmsBlock = true }
                            .buttonStyle(AingButtonStyle(.gray, size: .lg, fillsWidth: true))
                    }
                }
                if groups.canReport, messages != nil {
                    Button(GroupsText.reportAndBlock, role: .destructive) { reportMode = .reportAndBlock }
                        .buttonStyle(AingButtonStyle(.destructive, size: .lg, fillsWidth: true))
                }
            }
        }
        .presentationDetents([.height(groups.canReport ? 400 : 320)])
        .sheet(isPresented: $confirmsBlock) {
            MessagesBlockConfirmSheet(
                peerName: name,
                onConfirm: {
                    confirmsBlock = false
                    block()
                },
                onClose: { confirmsBlock = false }
            )
        }
        .sheet(item: $reportMode) { mode in
            GroupReportSheet(groups: groups, target: .profile(userID: userID), personName: name,
                             andBlock: mode == .reportAndBlock, onSent: {
                                 if mode == .reportAndBlock { block() } else { dismiss() }
                             })
        }
    }

    /// 차단(이 파일에서 부르는 유일한 자리 — 소스 계약 시험이 센다). 차단하면 메시지 쪽이 그 사람을 곧바로 숨기고, 이 시트도 닫는다.
    private func block() {
        messages?.blockPeer(userID)
        dismiss()
    }
}
#endif
