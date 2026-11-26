#if os(iOS)
import SwiftUI

/// 그룹 화면 순위 줄을 누르면 뜨는 사람 시트(명세 3 ◇ · MS-01 · SF-06): [메시지 보내기] · [차단].
/// 차단은 1:1 대화 · 오목 채팅 · 지난 확성기와 같은 확인 시트(`MessagesBlockConfirmSheet`)를 지나야만 한다(확인 없는 차단 없음).
/// 사람 신고는 서버 kind 가 정해지면(Q8) 더한다 — 지금은 그룹 · 대화 글 신고만 있다.
struct GroupPersonSheet: View {
    let name: String
    let userID: String
    let messages: MessagesStore?
    let router: MobileRouter

    @State private var confirmsBlock = false
    @Environment(\.dismiss) private var dismiss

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
                if messages != nil {
                    Button(GroupsText.block, role: .destructive) { confirmsBlock = true }
                        .buttonStyle(AingButtonStyle(.gray, size: .lg, fillsWidth: true))
                }
            }
        }
        .presentationDetents([.height(320)])
        .sheet(isPresented: $confirmsBlock) {
            MessagesBlockConfirmSheet(
                peerName: name,
                onConfirm: {
                    confirmsBlock = false
                    messages?.blockPeer(userID)
                    dismiss()
                },
                onClose: { confirmsBlock = false }
            )
        }
    }
}
#endif
