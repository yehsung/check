import CoreGraphics

// 확인 창 두 벌의 자리 값 — 화면 파일은 `#if os(iOS)` 라 맥 시험이 못 읽어서 값만 여기(모든 판) 둔다.
// 〔1.0.25 출시 전 · 대표 12-12 #91CB89B7〕 두 값 모두 안드로이드와 같다(`handoff/android-ceo-fixes-1212.md` ① · ②).

/// 판 위 가운데 확인 상자(`AingCenterConfirm` — 기권 확인). 안드로이드 옛 `BoardConfirmCard` 와 같은 수.
package enum AingCenterConfirmMetrics {
    package static let cornerRadius: CGFloat = 28
    package static let maxWidth: CGFloat = 420
    /// 화면 가장자리 → 상자(이 여백 누름 = 막 누름 = 취소).
    package static let outerMargin: CGFloat = 24
    /// 상자 안쪽 네 변.
    package static let padding: CGFloat = 24
    /// 제목 → 설명 · 단추 사이.
    package static let gap: CGFloat = 12
    /// 설명 → 첫 단추 = 사이 12 + 16 = 28(안드로이드 옛 상자: 사이 12 + 빈칸 4 + 사이 12).
    package static let buttonsExtraTop: CGFloat = 16
    /// 막(검정) 진하기.
    package static let scrimOpacity: Double = 0.32
}

/// 아래 확인 시트(`AingConfirmSheet`) 안쪽 간격.
package enum AingConfirmSheetMetrics {
    /// 시트 위 가장자리 → 제목 = 손잡이 아래(손잡이 36×5 가 위 5pt 에 있다 → 아래 끝 10) + 30.
    package static let top: CGFloat = 40
    /// 좌우.
    package static let side: CGFloat = 20
    /// 마지막 단추 → 시트 아래(시스템이 아래 안전 영역을 더한다).
    package static let bottom: CGFloat = 20
    /// 제목 → 설명(한 덩이로 읽힌다).
    package static let titleToMessage: CGFloat = 8
    /// 글 → 첫 단추.
    package static let textToButtons: CGFloat = 24
    /// 단추 사이.
    package static let buttonGap: CGFloat = 10
}
