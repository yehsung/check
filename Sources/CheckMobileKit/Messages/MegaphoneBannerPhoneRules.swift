import CheckCore
import CheckMobileShared
import Foundation
#if os(iOS)
import UIKit
#endif

// 확성기 배너 · 폰 화면 규칙(계약 docs/plan/megaphone-banner-contract.md — 폰 배너).
//
// 뷰(`MegaphoneBannerOverlay`, iOS 전용)는 맥 스위트가 컴파일하지 않는다 — 판정은 전부 여기 두어 맥 스위트가 잰다:
// 위로 쓸기 판정 · 끌림 오프셋 · 미룸 집계 · 미룸 다시 맞추기. 단추는 [닫기] + 남의 글 ···(신고 · 차단 — 결재 #d_UMZl7FceLmbN ·
// 대표 #d_XUlH4NKXHOvx 두 줄만)이다([답장]은 2026-10-30 걷었다). ··· 항목 표는 코어 `MegaphoneBannerActions`(맥과 같은 표).

/// 배너 화면 판정(순수 함수).
package enum MegaphoneBannerPhoneRules {
    /// 본문 최대 줄 수.
    package static let bodyLineLimit = 4
    /// 카드 모서리(새 디자인 `radius.card` 24).
    package static let cornerRadius: CGFloat = 24
    /// 세이프에어리어 아래 첫 틈.
    package static let topGap: CGFloat = 8
    /// 이만큼 위로 끌고 놓으면 닫힌다.
    package static let dismissDistance: CGFloat = 36
    /// 짧게 끌어도 이만큼 위로 튕기면(예측 끝점) 닫힌다.
    package static let dismissPredicted: CGFloat = 90
    /// 아래로 끄는 것은 이만큼까지만 따라온다(고무줄).
    package static let downwardLimit: CGFloat = 16
    /// 들어오기 전·나간 뒤 카드가 있는 자리: 카드 높이 + 상태바·다이내믹 아일랜드·틈을 넉넉히 넘는 값(화면 위 밖).
    package static let topClearance: CGFloat = 120
    /// 카드 높이를 재기 전(첫 장) 가정하는 높이.
    package static let assumedCardHeight: CGFloat = 180
    /// 시트·대결 화면·미니게임 판이 바뀌었는지 다시 보는 간격(배너가 떠 있거나 기다릴 때만 돈다).
    package static let deferralPollSeconds: Double = 1
    /// 〔1.0.26 · 배너 ···〕 윗줄 ··· 원과 ✕ 원 사이(보이는 원 30 · 누름 44 — 원 중심 사이 44, 두 누름 자리가 맞닿고 겹치지 않는다).
    package static let menuToCloseSpacing: CGFloat = 14
    /// 〔1.0.26 · 배너 ···〕 결과 한 줄(C21 토스트)의 자리 — 세이프에어리어 바닥에서 위로. 떠 있는 탭 막대 윗끝(바닥에서 50) + 12
    /// (SPEC megaphone-report-1212 §2-3 · 시안 '화면 아래에서 96' = 홈 막대 34 + 62). '그룹 나감' 한 줄의 64 는 따라 하지 않는다.
    package static let resultToastBottomInset: CGFloat = 62
    /// 결과 한 줄을 보여 주는 시간 — 한 줄 3초 · 두 줄 4초(C21).
    package static func resultToastSeconds(isTwoLines: Bool) -> Double { isTwoLines ? 4 : 3 }
    /// 토스트가 두 줄로 섰는가(잰 높이 — 한 줄 알약은 최소 높이 44).
    package static func resultToastIsTwoLines(height: CGFloat) -> Bool { height > 50 }

    /// 손을 뗐을 때 닫는가 — 위로 충분히 끌었거나, 위로 튕겼다. 아래로 끈 것은 닫지 않는다.
    package static func swipeDismisses(translation: CGFloat, predictedEnd: CGFloat) -> Bool {
        translation <= -dismissDistance || predictedEnd <= -dismissPredicted
    }

    /// 끄는 동안 카드가 따라오는 양 — 위로는 그대로, 아래로는 1/4 만큼 `downwardLimit` 까지.
    package static func dragOffset(translation: CGFloat) -> CGFloat {
        translation <= 0 ? translation : min(translation * 0.25, downwardLimit)
    }

    /// 미끄러져 들어오고 나가는 거리(위로, 음수). 이동만 이징하고 불투명도는 건드리지 않는다.
    package static func slideOutOffset(cardHeight: CGFloat) -> CGFloat {
        -(max(cardHeight, 0) + topClearance)
    }

    /// 배너를 미뤄야 하는가: 시트·풀스크린 커버(오버레이가 그 밑에 깔려 안 보인다) · 오목·체스·테트리스 화면 · 미니게임 판 진행 중.
    package static func isDeferred(modalPresented: Bool, matchScreenVisible: Bool, miniGameRoundPlaying: Bool) -> Bool {
        modalPresented || matchScreenVisible || miniGameRoundPlaying
    }

    /// 스토어에 `deferralChanged()` 를 알려야 하는가 — 미루는데 떠 있거나(줄로 되돌린다), 풀렸는데 기다리는 것이 있다(띄운다).
    package static func needsDeferralSync(isDeferred: Bool, hasCurrent: Bool, hasQueue: Bool) -> Bool {
        isDeferred ? hasCurrent : (!hasCurrent && hasQueue)
    }

    /// 다시 보기 고리의 열쇠. 떠 있는 것도 기다리는 것도 없으면 nil(고리를 돌리지 않는다).
    /// 본문이 접힌 배너(`bodyLineLimit` 줄)에 다 안 들어가는가 — [더 보기] 를 세울지(폰 1.0.18 · 맥 0.3.81 과 같은 결정).
    /// 같은 폭 · 같은 글꼴로 잰 **전체 글 높이**가 접힌 높이보다 반 pt 넘게 크면 넘친다(잰 값이 0 이면 아직 모른다 — 단추 없음).
    package static func needsMore(fullHeight: CGFloat, foldedHeight: CGFloat) -> Bool {
        foldedHeight > 0 && fullHeight > foldedHeight + 0.5
    }

    package static func deferralPollKey(currentID: String?, queueCount: Int) -> String? {
        guard currentID != nil || queueCount > 0 else { return nil }
        return "\(currentID ?? "-")#\(queueCount)"
    }
}

/// 배너에 보이는 글자.
package enum MegaphoneBannerPhoneText {
    package static let close = "닫기"
    /// 긴 확성기(4줄을 넘는 글)를 같은 자리에서 전체 글로 펼치는 단추(대표 결정 11-10 — 맥 0.3.81 과 같은 글자).
    package static let more = "더 보기"

    /// 배너 카드에 보일 본문 — 서식 기호(`## ` · `**` · `[글](주소)`)와 이모티콘 토큰(`[아잉:기쁨]` → "아잉이 기쁨")을 벗긴 한 줄 글.
    /// 맥 배너와 같은 함수다(`ChatMarkdown.plainPreview` — 이모티콘 규칙을 먼저 거친다). 1.0.16 까지는 원문 그대로 그려 토큰까지 날것이었다.
    /// 평범한 한 줄 본문은 한 글자도 안 바뀐다.
    package static func shownBody(_ body: String) -> String {
        ChatMarkdown.plainPreview(body)
    }

    /// 보이스오버 라벨 — 본문은 화면과 **같은 글**(`shownBody`)이다. 화면만 벗기면 보이스오버가 기호 · 토큰을 또박또박 읽는다.
    package static func accessibilityLabel(name: String, body: String) -> String {
        "\(name)님의 확성기, \(shownBody(body))"
    }

    /// 〔1.0.26 · 배너 ···〕 ··· 단추가 읽히는 이름 — 지난 확성기 줄 ··· 와 같은 글(본문 [더 보기]와 한 카드에서 헷갈리지 않게 '더 보기'를 안 쓴다).
    package static func menuAccessibilityLabel(name: String) -> String { "\(name) 신고 · 차단" }

    /// 〔1.0.26 · 배너 ···〕 메뉴 한 줄의 글 · 기호(대표 #d_XUlH4NKXHOvx — 신고하기 · 차단하기 두 줄만). 차단은 위험 색(빨강).
    package static func menuTitle(_ action: MegaphoneBannerAction) -> String {
        switch action {
        case .report: BlockReportText.reportAction
        case .block: BlockReportText.blockAction
        }
    }

    package static func menuSymbol(_ action: MegaphoneBannerAction) -> String {
        switch action {
        case .report: "exclamationmark.bubble"
        case .block: "nosign"
        }
    }

    /// 보이스오버만 읽는 글이다 — 그 사용자에게 배너는 저절로 닫히지 않는다(코어 `holdsAutoDismiss`). 손짓(쓸기·누르기) 말고 동작으로 닫는 길을 말한다.
    package static let accessibilityHint = "저절로 닫히지 않아요. 위아래로 쓸어 닫기 동작을 고르세요."
}

/// 지금 시트·풀스크린 커버가 앱 주 창에 떠 있는가(UIKit — SwiftUI 는 이 상태를 알려 주지 않는다). 맥 빌드는 언제나 false.
package enum MegaphoneBannerModalProbe {
    @MainActor
    package static func isModalPresented() -> Bool {
        #if os(iOS)
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden }
        guard let baseLevel = windows.map(\.windowLevel.rawValue).min() else { return false }
        return windows.contains { window in
            guard window.windowLevel.rawValue == baseLevel else { return false }
            var next = window.rootViewController?.presentedViewController
            while let controller = next {
                if !controller.isBeingDismissed { return true }
                next = controller.presentedViewController
            }
            return false
        }
        #else
        return false
        #endif
    }
}
