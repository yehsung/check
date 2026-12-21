import CheckCore
import Foundation
import SwiftUI

// MARK: - 아잉 탱크 1:1 로비 — 플랫폼 없는 줄 몸통(12-18 · #d_n2D4WxXkAbNo — 축구 `GamesSoccerLobbyLines` 와 같은 꼴)
//
// 폰 로비(`GamesTankDuelScreen` — iOS 층)와 맥 렌더 시험이 **같은 몸통**을 그린다(언덕 `GamesHillDuelUserLine` · `GamesHillDuelInviteCard` 와 같은 꼴).
// 사진 · 이름 · 단추는 호출부가 넣는다(폰은 `PersonAvatar` · `PersonName` · `AingButton` — iOS 층 부품이라 이 파일이 못 읽는다).
// 〔GGL §6-1〕 이 게임을 못 하는 사람: 줄째 흐리게 0.55 · 상태 글 '이 게임 못 함'(맨 앞) · 신청 단추는 호출부가 `canBeChallenged` 로 끈다.
// 〔GGL §4-3〕 수락이 `game_blocked` 로 거절된 받은 신청: 자물쇠 + 까닭 한 줄 · [거절]만.

package enum GamesTankDuelText {
    package static let title = TankDuelNoticeText.gameName
    /// 하는 법(규칙 한 줄 '먼저 5점 · 90초 …' 은 로비 맨 위에 이미 있어 다시 쓰지 않는다).
    package static let howTo: [String] = [
        "왼쪽 막대로 움직이고, 오른쪽 막대로 겨눈 뒤 손을 떼면 쏴요",
        "탄은 벽에 세 번까지 튕기고, 1초에 한 발 나가요",
        "가운데 단추로 지뢰를 놓아요",
        "판 중에 앱을 내린 시간이 한 판에 합쳐 15초를 넘으면 져요",
    ]

    /// 사람 줄 둘째 줄(맥 로비와 같은 순서 — 이 게임 못 함 · 업데이트 전 · 대결 중 · 집중 중 · 근무 중) + 기기 글자.
    /// 〔GGL §6-1〕 이 게임을 못 하는 사람은 맨 앞 '이 게임 못 함'(이름 · 까닭 없이 — 언덕 · 1:1 길건너와 같은 자리).
    package static func userStatus(_ user: TankDuelUserRow) -> String {
        let state: String? = if user.isGameBlocked {
            TankDuelText.cannotPlay
        } else if !(user.capable ?? false) {
            TankDuelText.outdated
        } else if user.inMatch == true {
            TankDuelText.inMatch
        } else if user.focusMode == true {
            TankDuelText.focused
        } else if user.isWorking == true {
            TankDuelText.working
        } else {
            nil
        }
        return [GamesSoccerText.device(user.platform), state].compactMap { $0 }.joined(separator: " · ")
    }

    /// 〔GGL §6-1〕 이 게임을 못 하는 사람 줄의 불투명도(다른 게임 로비와 같은 0.55). 칸이 없으면(꺼짐) 1 — 지금과 같다.
    package static func userOpacity(_ user: TankDuelUserRow) -> Double { user.isGameBlocked ? 0.55 : 1 }
}

/// 로비 '신청할 사람' 한 줄의 몸통(사진 · 이름 · 상태 · 단추). 줄 간격은 `GroupRow` 와 같은 12.
struct GamesTankDuelUserLine<Avatar: View, Name: View, Action: View>: View {
    let user: TankDuelUserRow
    let avatar: Avatar
    let name: Name
    let action: Action

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 1) {
                name
                Text(GamesTankDuelText.userStatus(user))
                    .font(.footnote)
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            action
        }
        .opacity(GamesTankDuelText.userOpacity(user))
    }
}

/// 받은 신청(수락 · 거절) · 보낸 신청(취소) 한 장의 몸통. 단추는 호출부가 넣는다 — `accept` 가 nil 이면 단추 하나(보낸 신청 [취소] ·
/// 막힌 받은 신청 [거절]만).
struct GamesTankDuelInviteLine<Avatar: View, Decline: View, Accept: View>: View {
    let row: TankDuelInviteRow
    let serverNowMs: Double
    let avatar: Avatar
    let decline: Decline
    let accept: Accept?
    /// 〔GGL §4-3〕 수락이 `game_blocked` 로 거절된 신청의 까닭(`TankDuelStore.inviteBlockReason`). nil 이면 지금과 같다.
    var blockReason: String? = nil

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let peer = row.peer
        let name = TankDuelText.displayName(peer?.displayName)
        let left = Int(((row.expiresAtMs ?? serverNowMs) - serverNowMs) / 1000)
        HStack(spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                Text(GamesSoccerText.nameWithDevice(name, platform: peer?.platform))
                    .font(.system(.body, weight: .semibold))
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label, scheme))
                    .lineLimit(1)
                Text(GamesSoccerText.inviteLine(stake: row.stake, secondsLeft: left))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
                if let blockReason {
                    Label(blockReason, systemImage: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(GamesHillDuelPalette.color(MobileThemePalette.label2, scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 6)
            decline
            // 〔GGL §4-3〕 막힌 신청은 [거절]만 — 서버가 수락을 거절한다(신청은 만료로 사라진다).
            if blockReason == nil, let accept { accept }
        }
    }
}
