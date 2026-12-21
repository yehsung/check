#if os(iOS)
import SwiftUI

/// 탭 첫 화면 머리(새 디자인 C11 — 안드로이드 `ScreenHeader` 와 같은 값): 큰 제목 `type32` 왼쪽(x = 20) + 오른쪽 한 자리.
/// 최소 줄 56 · 바깥 위 4 · 아래 6 · 오른쪽 끝 W − 16. 큰 글자에서 한 줄에 안 들어가면 오른쪽 자리를 제목 아래 줄로 내린다.
///
/// 아이폰 길 (가)(COMPONENTS C11): 화면이 `.tabRootHeaderChrome()` 으로 시스템 내비 막대를 숨기고 이 머리를 목록 맨 위에 둔다 —
/// 머리는 내용과 함께 올라가고, 접힌 가운데 작은 제목은 두지 않는다(두 기기 같게).
package struct ScreenHeader<Trailing: View>: View {
    private let title: String
    private let trailing: Trailing

    package init(_ title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    package var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                titleText
                Spacer(minLength: 0)
                trailing
            }
            VStack(alignment: .leading, spacing: 8) {
                titleText
                trailing
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .padding(.leading, MobileTheme.titleMargin)
        .padding(.trailing, MobileTheme.sideMargin)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }

    private var titleText: some View {
        Text(title)
            .aingType32()
            .foregroundStyle(MobileTheme.label)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}

extension ScreenHeader where Trailing == EmptyView {
    package init(_ title: String) {
        self.init(title) { EmptyView() }
    }
}

/// 머리 알약(C11 `HeaderPill`): 높이 44 · 왼 12 오른 16 · 사이 6 · `surface` + 테 + 위 빛 · 캡슐 · 눌림 75%.
/// 루비 잔량(게임 탭 → 상점)이 쓴다. 숫자를 모르면 '–'.
package struct RubyHeaderPill: View {
    /// C11 `HeaderPill`: 보통 44(보석 20 · `type15` 600 · 좌 12 우 16) · 작은 꼴 30(보석 15 · `type13` 600 · 좌 8 우 12 — 나 탭 무대 칩 줄).
    package enum Size: Sendable { case regular, small }

    private let balance: Int?
    private let hint: String?
    private let size: Size
    private let action: () -> Void

    package init(balance: Int?, hint: String? = nil, size: Size = .regular, action: @escaping () -> Void) {
        self.balance = balance
        self.hint = hint
        self.size = size
        self.action = action
    }

    package var body: some View {
        let small = size == .small
        Button(action: action) {
            HStack(spacing: small ? 5 : 6) {
                RubyIcon(size: small ? 15 : 20, scalesWithText: false)
                Text(balance.map { "\($0)" } ?? "–")
                    .font(small ? MobileTheme.type13Strong : MobileTheme.type15Strong)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
            }
            .padding(.leading, small ? 8 : 12)
            .padding(.trailing, small ? 12 : 16)
            .frame(minHeight: small ? 30 : AingButtonMetrics.minimumTarget)
            // 〔1.0.28 맑은 유리 A〕 게임 탭 머리의 보통 꼴만 유리(iOS 26) — 작은 꼴(나 탭 카드 안 칩)은 내용이라 불투명 그대로.
            .liquidGlass(in: Capsule(), enabled: !small) { Capsule().fill(MobileTheme.surface).aingEdge(Capsule()) }
            // 작은 꼴도 누르는 칸은 44(보이는 알약 30 — 위아래 7 씩 넘친다, 줄 높이는 30 그대로).
            .frame(minHeight: AingButtonMetrics.minimumTarget)
            .contentShape(Rectangle())
            .padding(.vertical, small ? -7 : 0)
            .fixedSize()
        }
        .buttonStyle(PressedOpacityStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(balance.map { "루비 \($0)개" } ?? "루비 잔액 모름"))
        .accessibilityHint(hint.map { Text($0) } ?? Text(""))
        .accessibilityAddTraits(.isButton)
    }
}

extension View {
    /// C11 아이폰 길 (가): 탭 첫 화면은 시스템 내비 막대를 숨기고(하위 화면 뒤로 단추 글자용 `.navigationTitle` 은 부르는 쪽이 남긴다),
    /// 위 안전 영역(상태 막대 자리)을 바탕색 띠로 덮어 올라간 내용이 시계 밑으로 비치지 않게 한다.
    package func tabRootHeaderChrome() -> some View {
        toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear
                    .frame(height: 0)
                    .background(MobileTheme.background.ignoresSafeArea(edges: .top))
            }
    }
}
#endif
