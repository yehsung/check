import CheckCore
import SwiftUI

// 맥 0.4.9 A15 — 이용 정지 이의 신청(대표 #d_OMdWyn3EUDJx "막힐 때 뜨는 한 줄 옆과 제보 화면 맨 위에만"(새 띠 없음 · 이의는 제보 주고받기로) ·
// 세 기기 · 서버 그대로). 글은 아이폰이 정한 공용 `SuspensionAppeal`(CheckCore — 아이폰 커밋 d18ff46ea 를 그대로 가져옴).
// - 정지로 막혔다는 한 줄 옆에 [이의 신청] → 팝오버 제보 화면(종류 '요청' · 글 머리 '이용 정지 이의: ').
// - 제보 화면 맨 위에 정지 중일 때만 한 줄 + [이의 신청].

enum SuspensionAppealMac {
    /// 맥이 보이는 '정지로 막혔다' 한 줄 — 코어(메시지 · 대결 8종) + 맥 그룹 글(대화방 가리기 · 그룹 설정 · 사진).
    @MainActor static var blockedLines: Set<String> {
        SuspensionAppeal.coreBlockedLines.union([GroupChatHideCopy.suspended, GroupPhotoCopy.suspended])
    }

    @MainActor static func isBlockedLine(_ text: String?) -> Bool {
        guard let text else { return false }
        return blockedLines.contains(text)
    }

    /// 단추가 누르는 문 — 앱(AppDelegate)이 단다: 어느 창(대결 대기창 등)에서 눌러도 팝오버 제보 화면이 열린다.
    /// 문이 없으면(시험 · 미리보기) 단추를 그리지 않는다.
    @MainActor static var open: (@MainActor () -> Void)?

    /// 앱의 문 — 제보 화면(종류 · 글 머리 채움)을 팝오버에 세우고, 팝오버가 닫혀 있으면 연다(대기창에서 누른 경우).
    /// 다른 앱이 전체 화면이면 팝오버는 못 열지만(메뉴 막대 숨음) 제보 화면은 세워 두어 다음에 열 때 보인다.
    @MainActor static func present(store: WorkTimerStore) {
        store.openSuspensionAppeal()
        if !WindowTopAnchor.isMenuPopoverPresented() {
            WindowTopAnchor.presentMenuPopover(honoringDebounce: false)
        }
    }
}

/// [이의 신청] 작은 단추(막힘 줄 끝 · 제보 화면 맨 위). 문(`SuspensionAppealMac.open`)이 없으면 그리지 않는다.
struct SuspensionAppealButton: View {
    /// 시험 · 그림 전용으로 문을 직접 줄 때.
    var action: (@MainActor () -> Void)? = nil

    var body: some View {
        if let run = action ?? SuspensionAppealMac.open {
            Button { run() } label: {
                Text(SuspensionAppeal.action)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CheckTheme.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .frame(height: 22)
                    .background(Capsule().fill(CheckTheme.accent.opacity(0.16)))
                    .fixedSize()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(SuspensionAppeal.action)
            .accessibilityHint("제보 화면에서 이의를 보내요")
        }
    }
}

/// 제보 화면 맨 위 한 줄(정지 중일 때만 — `SuspensionAppeal.feedbackLine` + [이의 신청]).
struct SuspensionAppealFeedbackLine: View {
    let onAppeal: @MainActor () -> Void
    /// 줄 높이(두 줄 글 + 단추 22) — 제보 목록이 이만큼 깎인다.
    static let height: CGFloat = 32

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.pending)
            Text(SuspensionAppeal.feedbackLine)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            SuspensionAppealButton(action: onAppeal)
        }
        .frame(height: Self.height)
    }
}

@MainActor
extension WorkTimerStore {
    /// 이 계정이 지금 정지 중인가(부트스트랩 `me.suspended` — 그룹 사진 칸과 같은 판정).
    var isAccountSuspended: Bool { appBootstrap?.me?.suspended != nil }

    /// [이의 신청] — 제보 화면(보내기 탭)을 열고 종류 '요청' · 글 머리를 채운다. 쓰던 글은 머리 뒤에 남는다(공용 `prefilled`).
    /// 로그인 전이면 아무것도 안 한다(제보는 계정으로 간다).
    func openSuspensionAppeal() {
        guard session != nil else { return }
        if !isFeedbackPanelVisible { openFeedbackPanel() }
        if feedbackShowsInbox { feedbackShowsInbox = false }
        prefillSuspensionAppeal()
    }

    /// 제보 화면 안의 맨 위 줄 [이의 신청] — 화면은 이미 열려 있으니 종류 · 머리만 채운다.
    func prefillSuspensionAppeal() {
        feedbackKind = SuspensionAppeal.feedbackKind
        feedbackDraft = SuspensionAppeal.prefilled(feedbackDraft)
    }
}
