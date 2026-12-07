import Foundation

/// 〔1.0.20 · '팀→그룹' 글자〕 그룹 화면 문(`groups_ui` — group 모드)이 열린 계정은 legacy 화면 글자의 '팀'을 '그룹'으로 읽는다
/// (맥 `groupWording` 과 같은 규칙 — 맥 `CheckMenuView` 의 `replacingOccurrences(of: "팀", with: "그룹")`). 켜는 날 전(legacy)은 지금 글자 그대로.
/// 새 그룹 화면의 글자는 처음부터 `GroupsText` 에 '그룹'으로 있다 — 이 규칙은 두 모드가 함께 쓰는 옛 화면 글자에만 쓴다.
package enum MobileGroupWording {
    package static func apply(_ text: String, groupWording: Bool) -> String {
        groupWording ? text.replacingOccurrences(of: "팀", with: "그룹") : text
    }
}
