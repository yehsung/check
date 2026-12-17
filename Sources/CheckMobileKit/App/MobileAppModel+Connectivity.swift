import Foundation

// 〔1.0.25 · B44 · #d_xxaXcoQz8DFj〕 망이 끊겼다 돌아왔다(연결 칸 `MobileConnectivity.onReturn` 이 부른다) — 안드로이드 `PhoneAppModel.networkDidReturn` 과 같다.

extension MobileAppModel {
    /// 앞에 있고 로그인이면 실시간을 바로 다시 붙이고 지금 탭을 바로 새로 받는다. 뒤에 있으면 아무것도 안 한다(앞으로 올 때의 다시 붙기가 맡는다).
    package func networkDidReturn() {
        guard isSceneActive, session.isSignedIn else { return }
        realtime.networkDidReturn()
        now.refresh()
        // 〔1.0.27 · 2번〕 끊긴 사이 못 닿은 근무 확인 신호를 바로 다시 보낸다(10분 유예 안에 닿아야 근무가 이어진다).
        now.resendWorkCheckIfOwed()
    }
}
