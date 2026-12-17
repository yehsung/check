import Foundation
#if ALKKAGI_PLAYGROUND
import AlkkagiCore
#else
import CheckCore
#endif

// 맥 셋째 판 갈래 b · B2 (2026-12-12 · 대표 결재 #d_UMZl7FceLmbN — 인계 §4-4-6 콕 · 메시지 · 집중 모드 레일 달 · 대화방).
//  ① '그룹 대화방' 묶음은 머리 꺾쇠로 접고 편다(자리 · 순서 그대로 · 접어도 안 읽은 수 빨간 점 · 접은 채 기억).
//  ② 홈 '● N명 근무중 ›' → 콕 목록이 [근무중] 칸과 '<그룹> ✕' 칩이 켜진 채 열린다(그 그룹 근무 중인 사람만 · ✕ 로 풀기 · ‹ 는 홈).
//  ④ 집중 모드를 켜 둔 동안 레일 [콕 / 메시지] 칸 왼쪽 위에 작은 달 · 말풍선 '집중 모드 1단 · 15:40까지'.

/// 콕 목록을 한 그룹으로 좁히는 칩(홈 칩으로 들어온 때만). 화면에서 빼기만 한다 — 조회 · 폴링과 무관하다.
struct PokeGroupScope: Equatable, Sendable {
    let teamID: String
    let name: String
    var photoURL: URL? = nil
}

extension WorkTimerStore {
    nonisolated static let pokeGroupRoomsCollapsedKey = "pokeGroupRoomsCollapsed"

    /// 묶음 머리 꺾쇠. 접은 채 기억한다(앱을 다시 켜도).
    func togglePokeGroupRoomsCollapsed() {
        pokeGroupRoomsCollapsed.toggle()
        defaults.set(pokeGroupRoomsCollapsed, forKey: Self.pokeGroupRoomsCollapsedKey)
    }

    /// 홈 '● N명 근무중 ›' — 콕 목록을 [근무중] 칸 + 지금 그룹 칩으로 연다. 이미 열려 있으면 닫지 않고 칸 · 칩만 맞춘다.
    /// 그룹을 모르면(개인 · 켜는 날 전) 칩 없이 [근무중] 칸만.
    func openPokePanelFromHome() {
        if !isPokePanelVisible { togglePokePanel() }
        selectPokePresenceFilter(.working)
        pokeGroupScope = currentTeamID.map { id in
            PokeGroupScope(teamID: id, name: selectedGroup?.name ?? teamName, photoURL: GroupPhoto.url(path: selectedGroup?.photoPath))
        }
    }

    /// 칩 ✕ — 그룹만 푼다(고른 근무 칸은 그대로 — 사람이 고른 칸이다).
    func clearPokeGroupScope() {
        guard pokeGroupScope != nil else { return }
        pokeGroupScope = nil
    }

    /// 칩이 남길 사람(그 그룹 사람). 명부의 함께 든 그룹(`pokeDirectoryTeamIDs`)과, 지금 고른 그룹이면 그룹 현황 줄을 함께 본다 —
    /// 옛 서버라 명부에 그룹 칸이 없어도 홈 카드에 보이던 사람은 그대로 남는다. 칩이 없으면 nil(거르지 않음).
    var pokeGroupScopeMemberIDs: Set<String>? {
        guard let scope = pokeGroupScope else { return nil }
        var ids = Set(pokeDirectoryTeamIDs.compactMap { userID, teams in (teams ?? []).contains(scope.teamID) ? userID : nil })
        if scope.teamID == currentTeamID { ids.formUnion(teamMembers.map(\.id)) }
        return ids
    }

    /// 레일 달(④). 집중 모드가 꺼져 있으면 nil. 1단은 끝나는 시각을 기록에서 그대로 읽는다(남은 초로 거꾸로 셈하면 분이 하나 밀린다).
    func focusRailMark(now: @autoclosure () -> Date) -> FocusRailMark? {
        let face = focusStageFace(now: now())
        switch face.stage {
        case .off: return nil
        case .always: return FocusRailMark(stage: .always, until: nil)
        case .timed:
            let until = session.flatMap { focusStageRecord(for: $0.userID)?.until }
            return FocusRailMark(stage: .timed, until: until)
        }
    }
}

/// 레일 [콕 / 메시지] 칸 왼쪽 위 달 한 장면(값).
struct FocusRailMark: Equatable, Sendable {
    let stage: FocusStage
    let until: Date?

    /// 1단 = 테두리 달 · 2단 = 찬 달.
    var symbol: String { stage == .always ? "moon.fill" : "moon" }
}

/// 레일 달 말풍선 — '집중 모드 1단 · 15:40까지'만(찌르기 · 메시지를 주고받지 않는다는 말은 켠 사람이 안다 — 인계 뺀 정보).
enum FocusRailText {
    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    static func tooltip(_ mark: FocusRailMark, timeZone: TimeZone = .current) -> String {
        switch mark.stage {
        case .always: return "집중 모드 2단 · 끌 때까지"
        case .off: return ""
        case .timed:
            guard let until = mark.until else { return "집중 모드 1단" }
            clock.timeZone = timeZone
            return "집중 모드 1단 · \(clock.string(from: until))까지"
        }
    }
}

/// 대화 작성기 글자 수는 이 수를 넘을 때만 선다(셋째 판 4-4-6 ⑥ · decl-10 — 그룹 대화방 · 1:1 같은 규칙). 상한(200)은 그대로다.
enum ChatComposerCounter {
    static let showsAbove = 180

    static func shows(length: Int) -> Bool { length > showsAbove }
}
