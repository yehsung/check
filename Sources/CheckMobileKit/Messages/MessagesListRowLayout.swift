import CoreGraphics
import Foundation

/// 〔1.0.26 · 메시지 탭 목록 새 줄 — 대표 결재 #d_O5VZQj1ukw0m "사람 한명마다 칸을 여유롭게" · 인계 msglist-1217/HANDOFF-msglist-row.md〕
/// 1:1 대화 줄(`MessagesThreadRow`)과 그룹 대화방 줄(`GroupChatRow`)이 **같이** 쓰는 값. 두 모드 같음(어두운 · 밝은 판은 색 토큰만 다르다 — 대표 고정 규칙).
/// 그룹 표지 모서리는 여기 두지 않는다 — 공용 표지 규칙(`GroupBadgeIcon` — 크기로 모서리를 정한다)을 52 에 그대로 쓴다(모바일 디자인 12-17 바로잡음:
/// 시안의 16 을 따로 박지 않는다 · 안드로이드 9dff74514 와 같다).
/// 뷰는 iOS 층이라 macOS 스위트가 컴파일조차 못 한다 — 값은 여기 한 곳에 두고 `V1026MessagesListRowTests` 가 값으로 잰다.
///
/// 줄 = 얼굴 52 + 위아래 12 = **76** · 좌우 16 그대로 · 얼굴 ↔ 글 14 → 구분선은 글 시작 16 + 52 + 14 = **82**.
/// 이름 17/600(늘) · 이름 옆은 집중 칩 · 알림 끔 기호만(사이 6) · 마지막 대화 15/400 이름 아래 3 · 오른쪽 열에 시각 13/400 + 아래 6 배지 20.
package enum MessagesListRowLayout {
    /// 줄 좌우 안쪽(카드 면 안 — `MobileTheme.cardPadding` 과 같은 16 그대로).
    package static let sidePadding: CGFloat = 16
    /// 얼굴 · 그룹 표지 한 변(1.0.25 까지 1:1 40 · 그룹 44).
    package static let face: CGFloat = 52
    /// 위아래 여백(1.0.25 까지 1:1 8 · 그룹 6).
    package static let verticalPadding: CGFloat = 12
    /// 줄 최소 높이 = 얼굴 + 위아래 여백(76). 큰 글자 크기에서도 이 밑으로 내려가지 않는다(내용이 크면 줄이 자란다).
    package static var minRowHeight: CGFloat { face + verticalPadding * 2 }
    /// 얼굴 ↔ 글(1.0.25 까지 12).
    package static let faceTextGap: CGFloat = 14
    /// 이름 ↔ 이름 옆 표시(집중 칩 · 알림 끔 기호) 사이.
    package static let nameAccessoryGap: CGFloat = 6
    /// 이름 줄 ↔ 마지막 대화 줄 사이.
    package static let namePreviewGap: CGFloat = 3
    /// 오른쪽 열 — 시각 ↔ 안 읽은 수 배지 사이.
    package static let timeBadgeGap: CGFloat = 6
    /// 근무 점 지름 ÷ 얼굴 지름 — 1.0.25 의 얼굴 40 · 점 12 비율 그대로(얼굴 52 → 점 15.6). 점 둘레 테는 카드 면 색(`PersonAvatar` 기본).
    package static let statusDotRatio: CGFloat = 0.3
    /// 안 읽은 수 배지 높이(= 최소 폭 — 한 자리면 동그라미).
    package static let badgeHeight: CGFloat = 20
    /// 안 읽은 수 배지 좌우 안쪽.
    package static let badgeHorizontalPadding: CGFloat = 6

    /// 마지막 대화 줄 수 — 한 줄, 손쉬운 사용 글자 크기(AX)에서는 두 줄(한 줄이면 네 글자 뒤 말줄임이 됐다 — AX3 실측).
    package static func previewLines(accessibilitySize: Bool) -> Int {
        accessibilitySize ? 2 : 1
    }

    /// 줄 사이 구분선이 시작하는 곳(카드 왼쪽에서) = 안쪽 16 + 얼굴 + 14 — 글 시작과 같다(기본 글자 크기 82).
    /// 1:1 얼굴은 글자를 따라 커지므로 목록이 잰 얼굴 지름을 넣는다.
    package static func dividerLeading(faceSide: CGFloat) -> CGFloat {
        sidePadding + faceSide + faceTextGap
    }

    /// 근무 점 지름(얼굴 지름 × `statusDotRatio`).
    package static func statusDotSide(faceSide: CGFloat) -> CGFloat {
        faceSide * statusDotRatio
    }
}
