import CheckCore
import Foundation

/// 정지로 막혔다는 한 줄 — 코어 글(메시지 · 대결 8종) + 폰 그룹 화면 글. `InlineNotice` 가 이 글이면 [이의 신청]을 곁에 둔다.
package enum SuspensionAppealLines {
    @MainActor package static let all: Set<String> = SuspensionAppeal.coreBlockedLines.union([
        GroupsText.suspendedAction, GroupsText.createSuspended, GroupsText.cannotCreateSuspended,
    ])

    @MainActor package static func offersAppeal(_ text: String) -> Bool { all.contains(text) }
}

#if os(iOS)
import SwiftUI

/// 〔1.0.27 · A15 · 대표 #d_OMdWyn3EUDJx〕 정지로 막혔다는 한 줄 옆의 [이의 신청]. 누르면 앱 모델이 나 탭 제보 화면을 열고
/// 종류 '요청' · 글 머리 '이용 정지 이의: '를 채운다(`MobileAppModel.openSuspensionAppeal`). 탭 뿌리가 한 번 건다 — 없으면 단추가 서지 않는다.
package struct SuspensionAppealAction {
    package let open: @MainActor () -> Void
    package init(open: @escaping @MainActor () -> Void) { self.open = open }
}

extension EnvironmentValues {
    @Entry package var suspensionAppeal: SuspensionAppealAction? = nil
}

/// 글 단추 [이의 신청](작은 강조색 글자 · 누르는 곳 44pt). 줄 옆 · 카드 안에 그대로 놓는다.
package struct SuspensionAppealButton: View {
    private let action: @MainActor () -> Void

    package init(action: @escaping @MainActor () -> Void) { self.action = action }

    package var body: some View {
        Button(SuspensionAppeal.action) { action() }
            .font(MobileTheme.type13.weight(.semibold))
            .foregroundStyle(MobileTheme.accent)
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .fixedSize()
    }
}

/// 환경의 이의 신청 문을 읽어 [이의 신청]을 세운다(문이 없으면 아무것도 그리지 않는다) — 글이 `Text` 인 자리(그룹 사진 안내 · 만들기 불가)용.
package struct SuspensionAppealEnvironmentButton: View {
    @Environment(\.suspensionAppeal) private var appeal

    package init() {}

    package var body: some View {
        if let appeal { SuspensionAppealButton { appeal.open() } }
    }
}
#endif
