import Foundation

// 〔1.0.25 · B44 · #d_xxaXcoQz8DFj〕 망이 끊겼다 돌아왔다(연결 칸 `MobileConnectivity.onReturn` 이 부른다) — 안드로이드 `PhoneAppModel.networkDidReturn` 과 같다.

extension MobileAppModel {
    /// 앞에 있고 로그인이면 실시간을 바로 다시 붙이고 지금 탭을 바로 새로 받는다. 뒤에 있으면 아무것도 안 한다(앞으로 올 때의 다시 붙기가 맡는다).
    /// 미니게임 제출 인편도 바로 민다(12-18) — 끊김이 길면 백오프가 5분까지 늘어나므로 돌아온 신호를 받고도 그만큼 기다리면 안 된다.
    /// 방아쇠라 백오프를 풀고 민다(맥은 깨어남 · 실시간 재연결이 같은 일을 한다). 인편이 없으면 요청이 없다.
    package func networkDidReturn() {
        guard isSceneActive, session.isSignedIn else { return }
        realtime.networkDidReturn()
        now.refresh()
        // 〔1.0.27 · 2번〕 끊긴 사이 못 닿은 근무 확인 신호를 바로 다시 보낸다(10분 유예 안에 닿아야 근무가 이어진다).
        now.resendWorkCheckIfOwed()
        games.miniGames.retryPendingSubmitIfAny()
    }
}
