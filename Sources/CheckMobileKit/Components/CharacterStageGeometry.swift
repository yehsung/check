import CoreGraphics

// 무대(새 디자인 C18) 자리 값 — 플랫폼 무관 순수 값(맥 `swift test` 가 잰다). 안드로이드 `ui/components/kit/AingStageKit.kt`
// `StagePlacement` · `StageSlotGeometry` 와 같은 값이다(.claude/mobile-design-1207/android/stage2-1208/stage2a-now.md '아이폰이 같이 맞출 값').
//
// 자리는 시안의 **보이는 몸**에 맞춘다: 시안 그림(654×790 · 칸 180×218)은 몸 위로 빈자리가 37.6% 라 보이는 몸이 136 높이 —
// 머리 끝 = 카드 위 끝 − 88 · 몸 아래 끝 = 카드 위 끝 + 48(카드가 가린다). 앱 그림은 정사각 칸에 몸이 10%~90%
// (초상 aing-neutral 192px 알파 상자 x 14–178 · y 19–173)라 칸 170 = 보이는 몸 136. 시안 값(칸 218 · −170)을 그대로 쓰면
// 몸이 1.6배 커지고 머리가 화면 위로 잘린다(안드로이드 첫 렌더에서 확인).

/// 무대 자리: `artSize` = 앱 그림 칸 한 변(정사각) · `centerFromEnd` = 그림 칸 가운데가 카드 오른쪽 끝에서 들어온 거리 · `top` = 카드 위 여백.
package enum StagePlacement: Sendable, CaseIterable {
    /// 지금 탭 내 카드(오른쪽 0 · 카드 위 여백 30).
    case now
    /// 나 탭 프로필 카드(오른쪽 46 · 카드 위 여백 32).
    case me

    package var artSize: CGFloat { 170 }

    package var centerFromEnd: CGFloat {
        switch self {
        case .now: return 90
        case .me: return 136
        }
    }

    package var top: CGFloat {
        switch self {
        case .now: return 30
        case .me: return 32
        }
    }
}

package enum StageSlotGeometry {
    /// 그림 칸 대비 몸 아래 끝(초상 알파 상자 바닥 173/192).
    package static let bodyBottomFraction: CGFloat = 173 / 192
    /// 그림 칸 대비 몸 위 끝(초상 알파 상자 위 19/192).
    package static let bodyTopFraction: CGFloat = 19 / 192
    /// 그림 칸 가운데에서 몸 왼쪽 끝까지(초상 알파 상자 x 14 → 가운데 96 에서 82).
    package static let bodyHalfWidthFraction: CGFloat = 82 / 192
    /// 몸 아래 끝이 카드 위 끝에서 내려온 거리(카드가 가리는 몸 — 시안 218 − 170).
    package static let bodyBottomInCard: CGFloat = 48

    /// 그림 칸 위 끝 → 카드 위 끝(아래로 +, 지금 탭 −105.2).
    package static func artTopInCard(_ placement: StagePlacement) -> CGFloat {
        bodyBottomInCard - placement.artSize * bodyBottomFraction
    }

    /// 보이는 머리 끝이 카드 위 끝에서 올라간 거리(시안 88 — 위 칸이 이만큼은 비켜 있어야 머리가 잘리지 않는다).
    package static func headAboveCard(_ placement: StagePlacement) -> CGFloat {
        -(artTopInCard(placement) + placement.artSize * bodyTopFraction)
    }

    /// 카드 오른쪽 끝에서 보이는 몸 왼쪽 끝까지(지금 탭 ≈ 162.6). 머리 줄 글이 여기서 멈춘다.
    package static func bodyLeftFromEnd(_ placement: StagePlacement) -> CGFloat {
        placement.centerFromEnd + placement.artSize * bodyHalfWidthFraction
    }
}

/// 지금 탭 머리 칸(C11 지금 탭 꼴 — 큰 제목 '지금' 없음 · 대표 12-07): 칸 62 · 날짜 글 위 12 · 왼쪽 20.
package enum NowHeaderLayout {
    package static let height: CGFloat = 62
    package static let top: CGFloat = 12
    /// 날짜 글 오른쪽 끝 여백 = 옆 여백 16 + 무대 캐릭터 보이는 몸(카드 오른쪽 끝부터) + 8.
    package static var textTrailing: CGFloat { 16 + StageSlotGeometry.bodyLeftFromEnd(.now) + 8 }
}
