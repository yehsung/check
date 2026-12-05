import Foundation

// 그룹 개편 — 새 응답(`team_status_board` · `team_league`)을 **지금 화면이 그리는 도메인 모델**로 바꾸는 한 곳
// (설계 정본 checkcore-group-layer.md §3-4 '두 길이 한 변환을 쓴다'). 옛 길(GET 넷 · team_weekly_leaderboard)과 같은 타입이라
// 팀 카드 · 리그 화면이 모드를 몰라도 된다. 멤버와이즈 생성자가 CheckCore 안에서만 보여 여기 둔다(맥 스토어 · 아이폰 공용).

extension TeamMemberStatus {
    /// 보드 줄의 이름이 비었을 때 쓰는 기본 글자 — 옛 길(`assembleTeamStatuses`)과 폰(`NowText.teamMemberFallbackName`)이 쓰는 글자와 같다.
    /// 맥 스토어는 그룹 화면 문이 열리면 화면의 빈 명단 자리표와 같은 '그룹원'을 넘긴다(`WorkTimerStore.rosterFallbackName`).
    package static let boardFallbackName = "팀원"

    /// `team_status_board.members[]` · `work_tick_v2.board.members[]` 한 줄 → 현황 한 줄. **두 길이 이 한 함수를 쓴다**
    /// (설계 §3-4 '두 길이 한 변환을 쓴다' — 맥 스토어 `applyGroupBoard` · `WorkTickV2Assembler.teamMembers`).
    ///
    /// - **근무 칸이 안 보이면**(`work.visible != true` — 그 그룹에 보이기 끔 · 차단 사이 · 정지) '근무 안 함 · 0초'로 그린다.
    ///   지어내지 않는다(DV-02 — null = 안 보여 줌). 보이는지는 호출부가 원본(`GroupBoardMember.work`)으로 따로 묻는다.
    /// - **today/week 는 열린 몫을 뺀다**(`boardClosedPortion`). 서버는 응답 `now` 까지 열린 세션 몫을 넣어 주는데(계약 §13-6 K), 이 타입의
    ///   `live…DurationSeconds` 는 '닫힌 몫 + 지금까지 열린 몫'을 스스로 더한다 — 빼지 않으면 근무 중인 사람의 시간이 두 번 세진다.
    ///   `boardNow` 가 nil 이면 뺄 기준이 없어 서버 값 그대로 둔다.
    /// - **이름이 없거나 비면 `fallbackName`**(빈 글자를 박으면 명단 줄 이름이 빈칸으로 그려진다 — 화면 `TeamMemberRow` 는 대체가 없다).
    /// - 서버가 주지 않는 칸(마지막 신호 · 공유 셀 · 기기 행 · 열린 행 신원)은 비운다. 빈 값은 '판정 불가'로 읽히는 칸들이다 —
    ///   맥의 내 상태 맞추기는 이 줄이 아니라 내 상태 응답(`work_tick_v2.me`)으로 한다.
    /// - **정지된 남**(`suspended` · `isMe == false`)은 근무 칸을 없앤다(근무 안 함 · 0초 — 서버가 줘도 쓰지 않는다)고 `suspended` 를 켠다.
    ///   정지된 내가 보는 내 줄(`isMe`)은 그대로다(계약 한 줄 · 세 기기 같은 규칙). 부르는 두 길이 내 줄인지를 넘긴다.
    package init(groupBoardMember member: GroupBoardMember, boardNow: Date?, fallbackName: String = TeamMemberStatus.boardFallbackName,
                 isMe: Bool = false) {
        let work = member.work
        let suspendedOther = member.suspended && !isMe
        let visible = work?.isVisible == true && !suspendedOther
        let working = visible && work?.isWorking == true
        let since = working ? work?.workingSince?.date : nil
        var today = visible ? max(0, work?.todaySeconds ?? 0) : 0
        var week = visible ? max(0, work?.weekSeconds ?? 0) : 0
        if let boardNow {
            today = Self.boardClosedPortion(total: today, openSince: since, windowStart: TeamWeeklyGoal.koreanDayStart(for: boardNow), now: boardNow)
            week = Self.boardClosedPortion(total: week, openSince: since, windowStart: TeamWeeklyGoal.koreanWeekStart(for: boardNow), now: boardNow)
        }
        self.init(
            id: member.userId,
            name: Self.boardName(member.displayName) ?? fallbackName,
            status: working ? .working : .offWork,
            updatedAt: nil,
            currentSessionStartedAt: since,
            weeklyDurationSeconds: week,
            todayDurationSeconds: today,
            avatarURL: member.avatarUrl.flatMap(URL.init(string:))
        )
        suspended = suspendedOther
    }

    /// 보드 줄의 쓸 수 있는 이름(공백만이면 nil). 내 줄 이름을 고르는 쪽(`WorkTickV2Assembler`)도 같은 판정을 쓴다.
    package static func boardName(_ displayName: String?) -> String? {
        guard let name = displayName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return name
    }

    /// 열린 몫을 넣은 서버 합계 → 닫힌 몫. 열린 몫 = 그 창(오늘 · 이번 주) 안에서 열린 세션이 흐른 시간(시작이 창보다 앞이면 창 시작부터).
    /// 보드 줄 · `my_work_state`(§13-6 L) 둘 다 이 규칙 하나로 뺀다.
    package static func boardClosedPortion(total: Int, openSince: Date?, windowStart: Date, now: Date) -> Int {
        let open = openSince.map { max(0, Int(now.timeIntervalSince(max($0, windowStart)))) } ?? 0
        return max(0, total - open)
    }
}

extension TeamLeaderboardEntry {
    /// `team_league.rows[]` 한 줄 → 리그 한 줄. 인원 = '보이기 켠 사람 수'(`visible_members`) — 평균(총합 ÷ 인원)이
    /// 서버 `avg_seconds` 와 같아진다. 센터 칸은 없다(RG-01). `participantCount` 도 같은 수(계약 Q18 제안 매핑).
    package init(groupLeagueRow row: LeagueRow, weekStart: String?) {
        self.init(
            id: row.teamId,
            name: row.name ?? "",
            weeklyGoalHours: row.weeklyGoalHours ?? TeamWeeklyGoal.defaultGoalHours,
            totalSeconds: max(0, row.totalSeconds ?? 0),
            workingCount: max(0, row.workingCount ?? 0),
            memberCount: max(0, row.visibleMembers ?? 0),
            center: nil,
            weekStart: weekStart,
            participantCount: row.visibleMembers,
            photoPath: row.photoPath
        )
    }
}
