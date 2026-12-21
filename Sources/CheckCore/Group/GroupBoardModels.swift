import Foundation

// 계약 §3-3 — 그룹 현황 · 리그 · 사람별 순위 · 내 근무(폰). 판정은 서버 한 곳(DV-02): null 칸 = 안 보여 줌.

// MARK: - team_status_board

/// `team_status_board(p_team_id)` 응답 = 맥 `work_tick_v2.board`. status: ok·not_member·not_enabled.
package struct GroupBoard: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var team: GroupBoardTeam?
    /// KST 월요일 'YYYY-MM-DD'.
    package var weekStart: String?
    package var now: ServerInstant?
    package var members: [GroupBoardMember]?
}

package struct GroupBoardTeam: Decodable, Equatable, Sendable {
    package let teamId: String
    package var name: String?
    package var weeklyGoalHours: Int?
    package var memberCount: Int?
    package var myRole: GroupRole?
    /// 그룹 목표 고리의 '그룹 이번 주 합' — **계약에 없음**(질문 Q17 제안 칸). 없으면 화면이 보이는 줄의 합으로 대신하고 '보이는 사람 기준'이라 적는다.
    package var weekSecondsTotal: Int?
}

/// 현황 한 사람 — person__card 칸을 **펼쳐서** 싣고 role·work 를 더한 꼴(계약 예 그대로).
package struct GroupBoardMember: Decodable, Equatable, Sendable, Identifiable {
    package let userId: String
    package var displayName: String?
    package var avatarUrl: String?
    package var character: String?
    package var statusMessage: String?
    package var role: GroupRole?
    package var center: String?
    package var focusMode: Bool?
    package var badge: String?
    package var work: MemberWork?
    /// 정지된 그룹원(G04b — 모든 줄에 온다, 없으면 false). 정지 · 남이면 **이름 · 캐릭터 · 배지만**, 근무 칸 없음(사진 · 상태메시지 ·
    /// 집중 · 센터는 서버가 null). 정지된 내가 보는 내 줄은 그대로다(정지 안내는 앱의 다른 자리 몫) — 그리는 규칙은 세 기기 같다.
    package var suspended: Bool = false

    package var id: String { userId }
    package var card: PersonCard {
        PersonCard(userId: userId, displayName: displayName, avatarUrl: avatarUrl, character: character,
                   statusMessage: statusMessage, focusMode: focusMode, center: center, badge: badge)
    }
}

/// 근무 칸. `visible == false`(그 그룹에 보이기 끔·차단 사이)면 나머지는 null. **`work` 는 늘 객체다** — `work == null` 로 가르지 않는다.
/// 정지된 그룹원은 `GroupBoardMember.suspended` 로 가른다(G04b).
/// 마지막 신호 시각은 주지 않는다 — `stale` 만(SF-03).
package struct MemberWork: Decodable, Equatable, Sendable {
    package var visible: Bool?
    package var isWorking: Bool?
    package var workingSince: ServerInstant?
    package var todaySeconds: Int?
    package var weekSeconds: Int?
    package var stale: Bool?

    /// 없거나 null 이면 '안 보임'으로 그린다(지어내지 않는다).
    package var isVisible: Bool { visible == true }
}

extension GroupBoardMember {
    private enum CodingKeys: String, CodingKey {
        case userId, displayName, avatarUrl, character, statusMessage, role, center, focusMode, badge, work, suspended
    }

    /// `suspended` 가 없는 옛 서버 · 옛 초안 응답도 읽는다(없으면 false). 나머지 칸은 합성 디코드와 같다.
    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userId = try c.decode(String.self, forKey: .userId)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
        character = try c.decodeIfPresent(String.self, forKey: .character)
        statusMessage = try c.decodeIfPresent(String.self, forKey: .statusMessage)
        role = try c.decodeIfPresent(GroupRole.self, forKey: .role)
        center = try c.decodeIfPresent(String.self, forKey: .center)
        focusMode = try c.decodeIfPresent(Bool.self, forKey: .focusMode)
        badge = try c.decodeIfPresent(String.self, forKey: .badge)
        work = try c.decodeIfPresent(MemberWork.self, forKey: .work)
        suspended = try c.decodeIfPresent(Bool.self, forKey: .suspended) ?? false
    }
}

// MARK: - team_league

/// `team_league(p_week_offset 0~6)`. status: ok·invalid. **센터 칸 없음.** legacy 모드면 지금 리그를 같은 칸으로(매핑 질문 Q18).
package struct LeaguePage: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var weekStart: String?
    /// 바깥 그룹이 리그에 뜨는 최소 '보이기 켠 사람' 수(3).
    package var minVisible: Int?
    package var rows: [LeagueRow]?
}

package struct LeagueRow: Decodable, Equatable, Sendable, Identifiable {
    package let teamId: String
    package var name: String?
    package var visibleMembers: Int?
    package var avgSeconds: Int?
    package var totalSeconds: Int?
    package var workingCount: Int?
    package var weeklyGoalHours: Int?
    /// 내 그룹마다 참(여러 줄일 수 있다). 클라가 '내 팀 하나'로 다시 가르지 않는다.
    package var isMine: Bool?
    package var rank: Int?
    /// 그룹 사진 경로(계약 group-photo-1206 §2-4 · `team_league.rows[].photo_path`).
    package var photoPath: String?
    /// 운영자가 이름을 가린 바깥 그룹(서버 `name_hidden` — 이름은 null 로 온다). 리그 신고 판정에 쓴다.
    package var nameHidden: Bool?
    package var id: String { teamId }
}

// MARK: - team_person_ranking

/// `team_person_ranking(p_team_id, p_week_offset 0~6)`. status: ok·not_member·invalid.
/// **내가 들어온 주보다 앞선 주는 `rows: []`**(not_member 아님). `week_start` 는 계약에 없음(질문 Q16 제안 칸).
package struct PersonRankPage: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var weekStart: String?
    package var rows: [PersonRankRow]?
}

/// 줄 모양이 `{person:{…}, week_seconds, rank}`(중첩)인지 person__card 칸을 펼친 꼴인지 계약이 정하지 않았다(질문 Q16) —
/// **둘 다 읽는다**: `person` 키가 있으면 그것, 없으면 줄 자체에서 PersonCard 를 읽는다.
package struct PersonRankRow: Decodable, Equatable, Sendable, Identifiable {
    package let person: PersonCard
    package var weekSeconds: Int?
    package var rank: Int?
    package var id: String { person.userId }

    private enum CodingKeys: String, CodingKey { case person, weekSeconds, rank }

    package init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let nested = try c.decodeIfPresent(PersonCard.self, forKey: .person) {
            person = nested
        } else {
            person = try PersonCard(from: decoder)
        }
        weekSeconds = try c.decodeIfPresent(Int.self, forKey: .weekSeconds)
        rank = try c.decodeIfPresent(Int.self, forKey: .rank)
    }
}

package struct TeamWeekRequest: Encodable, Sendable {
    package let pTeamId: String
    package var pWeekOffset: Int?
}

package struct WeekOffsetRequest: Encodable, Sendable {
    package var pWeekOffset: Int?
}

// MARK: - my_work_state (폰 '지금'·'나' 탭 · 위젯 스냅숏)

/// `my_work_state()`(계약 판 1 §13-6 L — 두 모드 같은 모양). 맥은 부르지 않는다(`work_tick_v2.me`).
/// today·week 는 열린 세션 몫 포함. `stale` = 열린 세션의 마지막 신호가 10분 넘게 없음(서버 방치 마감 기준).
package struct MyWorkState: Decodable, Equatable, Sendable {
    package var status: RPCStatus?
    package var serverNow: ServerInstant?
    /// KST 월요일 'YYYY-MM-DD'.
    package var weekStart: String?
    package var openSession: MyOpenSession?
    package var todaySeconds: Int?
    package var weekSeconds: Int?
    /// 'working'·'off_work'.
    package var presence: String?
    package var stale: Bool?
    /// 〔폰 1.0.27 · 기능 조사 12-18 13번 · 서버 계약 CONTRACT-last-auto-end〕 가장 최근 근무가 저절로 끝났으면 그 시각 · 까닭.
    /// 근무 중 · 손으로 끝냄 · 12시간 넘음이면 서버가 null 을 준다. 옛 서버는 칸이 없다(nil). 맥은 이 함수를 부르지 않는다.
    package var lastAutoEnd: MyLastAutoEnd?

    package var isWorking: Bool { presence == "working" }
}

/// `my_work_state.last_auto_end` = `{"ended_at": timestamptz, "reason": 낱말}`. 모양이 틀려도 `my_work_state` 전체를 깨지 않는다 —
/// 객체가 아니거나 칸 모양이 틀리면 그 칸만 nil 로 접는다(화면은 아무것도 안 그린다).
package struct MyLastAutoEnd: Decodable, Equatable, Sendable {
    package var endedAt: ServerInstant?
    /// sleep · away · long_session · abandoned · phone_no_reply(늘 수 있다 — 모르는 낱말은 화면이 접는다).
    package var reason: String?

    package init(endedAt: ServerInstant?, reason: String?) {
        self.endedAt = endedAt
        self.reason = reason
    }

    private enum CodingKeys: String, CodingKey { case endedAt, reason }

    package init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else {
            endedAt = nil
            reason = nil
            return
        }
        endedAt = (try? c.decodeIfPresent(ServerInstant.self, forKey: .endedAt)) ?? nil
        reason = (try? c.decodeIfPresent(String.self, forKey: .reason)) ?? nil
    }
}

package struct MyOpenSession: Decodable, Equatable, Sendable {
    package let id: String
    package var startedAt: ServerInstant?
    /// 'mac'·'phone'·'windows'(§13-6 L).
    package var source: String?
}
