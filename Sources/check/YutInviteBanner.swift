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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: YutEntryIcon.resolved)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(YutInviteText.bannerTitle(name: room.host?.name))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(YutInviteText.bannerSubtitle)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
            }
            HStack(spacing: 8) {
                YutBannerButton(title: isBusy ? YutInviteText.joining : YutInviteText.join, primary: true, action: onJoin)
                    .checkTooltip(YutInviteText.joinHelp)
                    .disabled(isBusy)
                YutBannerButton(title: YutInviteText.decline, primary: false, action: onDecline)
                    .disabled(isBusy)
                if let onOpen {
                    YutBannerButton(title: YutInviteText.open, primary: false, action: onOpen)
                        .checkTooltip(YutInviteText.openHelp)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.accent.opacity(0.16))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(CheckTheme.accent.opacity(0.45), lineWidth: 1))
        )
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
