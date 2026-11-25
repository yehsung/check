import Foundation

/// 그룹 화면들의 경로 원소(1.0.20). 지금·메시지·나 탭 스택이 함께 쓴다 — 라우터는 원소 타입을 모르고 탭이 등록한다.
package enum GroupDestination: Hashable, Sendable {
    /// 그룹 대화방(B안 ⑤).
    case chat(groupID: String)
}
