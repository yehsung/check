import CheckCore
import Foundation

// 〔1.0.26 · 받은 확성기 배너 ···〕 신고 · 차단 흐름 — 결재 #d_UMZl7FceLmbN('지난 확성기' 목록을 빼며 그 줄 ··· 의 신고 · 차단을 배너로) ·
// 대표 #d_XUlH4NKXHOvx "배너 ··· 는 신고 · 차단 두 줄만(세 기기 모두)" · 명세 모바일 디자인 megaphone-report-1212/SPEC.md §3-3 · §3-4 · §12-3.
// 뷰(`MegaphoneBannerOverlay`)는 메뉴 · 시트 · 결과 한 줄을 그리기만 하고, 고른 뒤의 판단은 여기서 한다(맥 스위트가 잰다).
// 차단을 부르는 곳은 여전히 확인 시트 하나다(`MessagesBlockConfirmSheet` 의 onConfirm — 이 파일은 `blockPeer` 를 부르지 않는다).
extension MobileAppModel {
    /// 이 배너의 ··· 메뉴 항목 — 비면 ··· 를 그리지 않는다(내 배너 · 보낸 사람 모름 · 자리값).
    package func bannerMenuItems(for banner: MegaphoneBanner) -> [MegaphoneBannerAction] {
        MegaphoneBannerActions.items(for: banner, me: context.session.userID)
    }

    /// ··· 에서 하나를 골랐다. 대상 = **메뉴를 연 그 배너**(아직 떠 있으면 refresh 로 채워진 최신 값) — 고르는 순간의 `current` 를 그대로 읽지 않는다.
    /// 그 배너만 그 자리에서 닫는다(`dismiss(megaphoneID:)` — 그 사이 바뀐 다른 장은 그대로). 시트는 부른 뷰가 화면 뿌리에서 띄운다.
    /// 먼저 닫는 까닭: 시트가 뜨면 미룸이 떠 있던 배너를 줄 맨 앞으로 되돌려, 시트를 닫는 순간 같은 배너가 또 뜬다.
    @discardableResult
    package func pickBannerAction(opened: MegaphoneBanner) -> MegaphoneBannerTarget? {
        let banner = MegaphoneBannerActions.chosen(opened: opened, current: megaphoneBanner.current)
        guard let target = MegaphoneBannerActions.target(for: banner, me: context.session.userID) else { return nil }
        megaphoneBanner.dismiss(megaphoneID: target.megaphoneID)
        return target
    }

    /// 배너에서 연 신고가 받아졌다 — 결과 한 줄은 뿌리 아래(어느 탭에서든), 함께 차단했으면 그 사람의 남은 배너를 줄에서 뺀다.
    package func bannerReportSent(_ target: MegaphoneBannerTarget, blocked: Bool) {
        if blocked { megaphoneBanner.dropSender(target.peerID) }
        messages.noteBannerAction(BlockReportText.reportSentNotice, isError: false)
    }

    /// 배너에서 연 차단 확인을 지난 차단이 끝났다(`blockPeer` 의 `onFinish`). 성공이면 그 사람 배너를 줄에서 빼고 '○○ 님을 차단했어요',
    /// 실패면 이유 한 줄(숨김은 스토어가 이미 되돌렸다).
    package func bannerBlockFinished(_ target: MegaphoneBannerTarget, failureNotice: String?) {
        if let failureNotice {
            messages.noteBannerAction(failureNotice, isError: true)
            return
        }
        megaphoneBanner.dropSender(target.peerID)
        messages.noteBannerAction(BlockReportText.blockedNotice(target.peerName), isError: false)
    }
}
