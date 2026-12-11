#if os(iOS)
import SwiftUI

/// 〔1.0.24 · B43〕 내 그룹이 끝났다는 한 줄 — '‘주말 스터디’ 그룹에서 나가게 됐어요' · '‘주말 스터디’ 그룹이 해산됐어요'.
///
/// 탭 막대 위(`MobileTabsView`)에 걸어 **어느 화면에 있든** 한 번 그린다 — 그룹 화면 안내(`GroupToastOverlay`)는 그 순간 그룹 화면이
/// 닫히며(`GroupHomeView` 의 popToRoot) 함께 사라지기 때문이다. 4초 뒤 스스로 지우고, 누르면 바로 지운다. 보이스오버는 바로 읽어 준다.
/// 판정(언제 · 어떤 말)은 전부 `GroupsSync.noteTeamChange` · `applyGroups` 에 있다 — 맥 스위트가 잰다.
struct GroupDepartureNoticeOverlay: View {
    let groups: GroupsStore
    /// 탭 막대(49pt) 위로 띄운다. 막대를 숨긴 화면에서는 바닥에서 조금 뜬 자리다.
    static let bottomInset: CGFloat = 64
    static let seconds: Double = 4

    var body: some View {
        ZStack(alignment: .bottom) {
            if let text = groups.departureNotice {
                Text(text)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.85)))
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, Self.bottomInset)
                    .transition(.opacity)
                    .onTapGesture { withAnimation { groups.departureNotice = nil } }
                    .accessibilityAddTraits(.isStaticText)
                    .task(id: text) {
                        AccessibilityNotification.Announcement(text).post()
                        try? await Task.sleep(for: .seconds(Self.seconds))
                        if groups.departureNotice == text { withAnimation { groups.departureNotice = nil } }
                    }
            }
        }
        // 빈 ZStack 은 손을 받지 않는다 — 한 줄 밖의 자리는 아래 화면을 그대로 누른다.
        .animation(.snappy, value: groups.departureNotice)
    }
}
#endif
