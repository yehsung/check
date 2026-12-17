import Foundation

/// 그룹 화면들의 경로 원소(1.0.20). 지금·메시지·나 탭 스택이 함께 쓴다 — 라우터는 원소 타입을 모르고 탭이 등록한다.
package enum GroupDestination: Hashable, Sendable {
    /// 그룹 대화방(B안 ⑤).
    case chat(groupID: String)
    /// 그룹 화면(그림 ③). `opensInvite` = 가입 요청 푸시로 왔다 — 화면이 서자마자 초대 시트(요청 목록)를 연다.
    case home(groupID: String, opensInvite: Bool = false)
    /// 톱니 — 그룹 설정(보완 1 — 모든 그룹원).
    case settings(groupID: String)
    /// 멤버 화면. `picksNewOwner` = '그룹장 넘기기'로 왔다(줄을 누르면 넘기기 확인).
    /// `leavesAfter` = 나가기 확인의 [그룹장 넘기기]로 왔다 — 넘기고 바로 나간다(〔1.0.25〕 안드로이드 판 14 와 같은 길 · 두 번 누르지 않게).
    case members(groupID: String, picksNewOwner: Bool = false, leavesAfter: Bool = false)
    /// 공개 그룹 찾기(명세 7-1).
    case find
    /// 이 그룹의 지난 확성기(명세 11-6 · SF-06) — 그룹장 · 부그룹장은 줄마다 [그룹에서 내리기]. 설정 '지난 확성기 내리기 ›'에서 온다.
    case megaphoneFeed(groupID: String)
}
