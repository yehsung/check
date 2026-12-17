import CheckCore
import Foundation

// 〔1.0.25 · A04 · #d_L1GVZpIsbMRG〕 처음 쓰는 사람 첫 안내 — 루트 화면의 문 차례와 세 끝([알림 켜기] · [나중에] · [건너뛰기]).
// 뷰(`MobileFirstRunGuideView`)는 그리기 · 넘기기만 하고, 판정과 끝내기는 여기서 한다(맥 스위트가 잰다).
//
// 문 차례(로그인 뒤 탭 **앞**): 소셜 첫 로그인 별명 · 만 14세 · 약관 → **첫 안내** → 탭.
// 대결 중 미루기 없음 — 안내는 탭이 처음 서기 전에만 서므로 이 기기에 판이 있을 수 없다.

extension MobileAppModel {
    /// 탭 대신 첫 안내를 세울 때인가 — 로그인 · 별명 단계 끝 · 이 기기에서 가입한 지금 계정이 아직 안내를 끝내지 않았다.
    package var showsFirstRunGuide: Bool {
        session.isSignedIn && !profileCompletion.needsProfile && session.firstRunGuide.isPending(session.userID)
    }

    /// [알림 켜기] — 안내를 닫고, 설정의 [알림 켜기]와 같은 권한 길. 띄워 둔 설명 시트는 먼저 거둔다(기다림 없이 — 탭이 서기 전에).
    package func firstRunGuideAllow() async {
        session.firstRunGuide.finish(session.userID)
        await push.guideAllow()
    }

    /// [나중에] · [건너뛰기] — 안내를 닫고, 설명 시트 "나중에"와 같은 7일 쉼.
    package func firstRunGuideLater() {
        push.guideLater()
        session.firstRunGuide.finish(session.userID)
    }
}
