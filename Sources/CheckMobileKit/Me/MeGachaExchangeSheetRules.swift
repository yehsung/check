import CoreGraphics

/// 조각 교환 시트 높이 — 〔폰 1.0.26〕 모바일 디자인 동의: 큰 시트(.large)는 세 줄일 때 화면 약 2/3 가 비었다
/// (결재 #d_UMZl7FceLmbN '조각 교환은 폰 · 서버까지 함께 바꾸기' — 줄이 셋으로 준다). 본보기 = `AingConfirmSheet`(재서 `.height(measured)`).
///
/// 높이 = 시트 머리(잰 값) + 내용(잰 값: 위 8 + 알림 줄 · 줄들 · 각주 + 아래 24).
/// - 최소: 따로 없다(확인 시트와 같다 — 내용 그대로). 아직 못 쟀으면 지금처럼 큰 시트.
/// - 최대: 큰 시트(.large). 넘으면 시스템이 큰 시트 높이에서 멈추고 안의 ScrollView 가 스크롤한다(지금과 같다).
/// - 아래 안전 영역(홈 막대)은 시스템이 더한다 — 여기 넣지 않는다.
/// 화면 파일은 `#if os(iOS)` 라 맥 시험이 못 읽어서 값 · 판정만 여기(모든 판) 둔다.
package enum MeGachaExchangeSheetRules {
    /// 시트 머리 → 내용 첫 줄(= `MobileTheme.space2`).
    package static let contentTop: CGFloat = 8
    /// 각주 → 시트 아래(= `MobileTheme.space6` · 안전 영역은 시스템이 더한다).
    package static let contentBottom: CGFloat = 24

    /// 내용 높이 시트의 높이. nil = 아직 못 잼(큰 시트로 둔다). 소수는 올린다(마지막 줄이 0.x pt 잘려 스크롤이 생기지 않게).
    package static func fittedHeight(header: CGFloat, content: CGFloat) -> CGFloat? {
        guard header > 0, content > 0 else { return nil }
        return (header + content).rounded(.up)
    }
}
