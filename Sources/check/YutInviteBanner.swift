import AppKit
import SwiftUI
import CheckCore

// 아잉 윷놀이 — **창 밖에서 아는 표면**(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선)의 문구와 배너 부품(YUT/SPEC.md §4 다음 몫).
//
// 아잉 마작 `MahjongInviteBanner` 를 베끼고 문구만 바꿨다(마작 파일은 안 고친다). 루비를 걸지 않으니 판돈 줄이 없고, 방 TTL 이 10분이라
// 남은 초를 세지 않는다(만료는 스토어 `pruneExpiredInvites` 가 걷는다 — 이 파일은 시계를 읽지 않는다).
// 스토어의 공개 표면(`visibleInvites` · `hasIncomingInvite` · `join` · `decline` · `openWindow` · `isWorking`)만 읽는다.

/// 창 밖 문구 — 배너 · 말풍선 · 메뉴바 점이 **한 곳**에서 읽는다(같은 사실은 한 문구). 게임 이름은 코어 `YutNoticeText.title` 하나다.
enum YutInviteText {
    static let gameName = YutNoticeText.title
    /// 메뉴바 점 보이스오버 사유.
    static var dotReason: String { "\(gameName) 초대" }
    /// 배너 둘째 줄 — 1:1 · 루비 없음(대표 #d_Z2rb2dQABrTX "1대1만").
    static var bannerSubtitle: String { "\(YutNoticeText.oneOnOne) · \(YutNoticeText.noStake)" }
    static let join = "참가"
    static let joining = "참가 중…"
    static let decline = "거절"
    static let open = "열기"
    static var joinHelp: String { "이 방에 앉고 \(gameName) 창을 열어요" }
    static var openHelp: String { "참가하지 않고 \(gameName) 창에서 방을 먼저 봐요" }

    static func displayName(_ name: String?) -> String {
        let trimmed = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? YutNoticeText.someone : trimmed
    }

    /// 배너 첫 줄: "OO님이 아잉 윷놀이 방에 초대했어요".
    static func bannerTitle(name: String?) -> String {
        "\(displayName(name))님이 \(gameName) 방에 초대했어요"
    }

    /// 판 시작 말풍선: "OO님과 아잉 윷놀이가 시작됐어요" → 넘치면 이름 없는 꼴.
    static func matchStartedText(name: String?) -> String {
        let fallback = "\(gameName)가 시작됐어요"
        let shortName = OverlayMessageBubble.clippedName((name ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        guard !shortName.isEmpty else { return fallback }
        let full = "\(shortName)님과 \(gameName)가 시작됐어요"
        return OverlayMessageBubble.fitsCapsule(full) ? full : fallback
    }

    /// 내 차례 말풍선: "OO님과 윷놀이 · 내 차례예요" → 넘치면 이름 없는 꼴.
    static func myTurnText(name: String?) -> String {
        let fallback = "윷놀이 내 차례예요"
        let shortName = OverlayMessageBubble.clippedName((name ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        guard !shortName.isEmpty else { return fallback }
        let full = "\(shortName)님과 윷놀이 · 내 차례예요"
        return OverlayMessageBubble.fitsCapsule(full) ? full : fallback
    }

    /// 초대 말풍선(3단 줄임 — 마작 · 큐브 말풍선과 같은 접기 규칙): 이름 있는 꼴 → 짧은 꼴 → 이름 없는 꼴.
    static func bubbleText(name: String?) -> String {
        let shortName = OverlayMessageBubble.clippedName(displayName(name))
        let full = "\(shortName)님이 \(gameName) 방에 초대했어요"
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        let short = "\(shortName)님의 \(gameName) 초대"
        if OverlayMessageBubble.fitsCapsule(short) { return short }
        return "\(gameName) 초대"
    }
}

/// 팝오버의 **받은 아잉 윷놀이 초대 배너** — 마작 배너와 모양 · 높이(92)가 같다.
struct YutInviteBanner: View {
    let room: YutRoom
    var isBusy: Bool = false
    let onJoin: () -> Void
    let onDecline: () -> Void
    var onOpen: (() -> Void)? = nil

    /// 셋째 판(top-banners #2) — 다른 받은 신청 수. 0 보다 크면 둘째 줄 끝에 '외 N건'.
    var moreCount: Int = 0

    /// 셋째 판 — 열두 게임 한 부품(`DuelInviteBannerCard` · decl-03): 둘째 줄은 판돈만, 남은 시간 '48초', 셋째 단추 [보기].
    var body: some View {
        DuelInviteBannerCard(
            icon: YutEntryIcon.resolved,
            title: YutInviteText.bannerTitle(name: room.host?.name),
            stake: nil,
            moreCount: moreCount,
            acceptTitle: isBusy ? YutInviteText.joining : YutInviteText.join,
            declineTitle: YutInviteText.decline,
            acceptHelp: YutInviteText.joinHelp,
            openHelp: YutInviteText.openHelp,
            isBusy: isBusy,
            onAccept: onJoin,
            onDecline: onDecline,
            onOpen: onOpen
        ) {
            EmptyView()
        }
    }
}

private struct YutBannerButton: View {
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
