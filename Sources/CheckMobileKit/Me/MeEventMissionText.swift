import CheckCore
import Foundation

/// 이벤트 줄 보이스오버 글(순수 — 맥 시험이 잰다). "크리스마스 이벤트, <제목>, <상태>, 보상 <캐릭터>".
package enum MeEventMissionText {
    package static func accessibility(_ mission: EventMission, characterName: String, failure: String?) -> String {
        let state: String
        switch mission.rowState {
        case .inProgress: state = EventMissionCopy.count(mission)
        case .claimable: state = failure ?? "받을 수 있어요"
        case .claimed: state = MeText.claimedMark
        case .endedUnmet: state = EventMissionCopy.endedMark
        }
        return [EventMissionCopy.sectionTitle, mission.title, state, "보상 \(characterName)"].joined(separator: ", ")
    }
}
