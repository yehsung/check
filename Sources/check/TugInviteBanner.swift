import AppKit
import SwiftUI
import CheckCore

// 아잉 줄다리기 — **창 밖에서 아는 표면**(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선)의 문구와 배너 부품 · 미니게임 사이드바 문.
//
// 윷 `YutInviteBanner`(마작 배너 꼴)를 베끼고 문구만 바꿨다. 신청이 1분이라 남은 초는 세지 않는다(만료는 스토어 `pruneExpiredInvites` 가
// 걷는다 — 이 파일은 시계를 읽지 않는다). 스토어의 공개 표면(`visibleInvites` · `hasIncomingInvite` · `respond` · `openWindow` ·
// `isWorking`)만 읽는다.

/// 창 밖 문구 — 배너 · 말풍선 · 메뉴바 점이 **한 곳**에서 읽는다. 게임 이름은 코어 `TugNoticeText.title` 하나다.
enum TugInviteText {
    static let gameName = TugNoticeText.title
    /// 메뉴바 점 보이스오버 사유.
    static var dotReason: String { TugNoticeText.dotReason }
    static let accept = "수락"
    static let accepting = "수락 중…"
    static let decline = "거절"
    static let open = "열기"
    static var acceptHelp: String { "신청을 받고 \(gameName) 창을 열어요" }
    static var openHelp: String { "대답하지 않고 \(gameName) 창에서 먼저 봐요" }

    /// 배너 첫 줄: "OO님이 아잉 줄다리기를 신청했어요".
    static func bannerTitle(name: String?) -> String { TugNoticeText.bannerTitle(name: name) }

    /// 신청 말풍선(3단 줄임 — 마작 · 윷 말풍선과 같은 접기 규칙): 이름 있는 꼴 → 짧은 꼴 → 이름 없는 꼴.
    static func bubbleText(name: String?) -> String {
        let shortName = OverlayMessageBubble.clippedName(TugNoticeText.displayName(name))
        let full = "\(shortName)님이 \(gameName)를 신청했어요"
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        let short = "\(shortName)님의 \(gameName) 신청"
        if OverlayMessageBubble.fitsCapsule(short) { return short }
        return "\(gameName) 신청"
    }
}

/// 팝오버의 **받은 아잉 줄다리기 신청 배너** — 다른 대결 배너와 모양 · 높이(92)가 같다.
struct TugInviteBanner: View {
    let room: TugInviteRow
    var isBusy: Bool = false
    let onJoin: () -> Void
    let onDecline: () -> Void
    var onOpen: (() -> Void)? = nil

    /// 셋째 판(top-banners #2) — 다른 받은 신청 수. 0 보다 크면 둘째 줄 끝에 '외 N건'.
    var moreCount: Int = 0

    /// 셋째 판 — 열두 게임 한 부품(`DuelInviteBannerCard` · decl-03): 둘째 줄은 판돈만, 남은 시간 '48초', 셋째 단추 [보기].
    var body: some View {
        DuelInviteBannerCard(
            icon: TugEntryIcon.resolved,
            title: TugInviteText.bannerTitle(name: room.from?.displayName),
            stake: room.stake,
            moreCount: moreCount,
            acceptTitle: isBusy ? TugInviteText.accepting : TugInviteText.accept,
            declineTitle: TugInviteText.decline,
            acceptHelp: TugInviteText.acceptHelp,
            openHelp: TugInviteText.openHelp,
            isBusy: isBusy,
            onAccept: onJoin,
            onDecline: onDecline,
            onOpen: onOpen
        ) {
            EmptyView()
        }
    }
}

private struct TugBannerButton: View {
    let title: String
    let primary: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(primary ? Color.white : CheckTheme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(primary ? CheckTheme.accent : CheckTheme.accent.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(CheckTheme.accent.opacity(primary ? 0 : 0.45), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
    }
}

// MARK: - 미니게임 사이드바 문

enum TugEntryIcon {
    static let symbol = "figure.strengthtraining.functional"
    static let fallbackSymbol = "arrow.left.and.right"

    @MainActor
    static var resolved: String {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil ? symbol : fallbackSymbol
    }
}

/// 미니게임 창 사이드바의 아잉 줄다리기 문(열째).
struct MiniGameTugEntryButton: View {
    static let title = TugNoticeText.title
    static let help = TugNoticeText.sidebarHelp

    var hasInvite: Bool = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: TugEntryIcon.resolved, tint: CheckTheme.accent, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .tug, action: action)
    }
}
