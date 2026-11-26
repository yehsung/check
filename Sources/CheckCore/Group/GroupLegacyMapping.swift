import Foundation

// 그룹 개편 — 새 응답(`team_status_board` · `team_league`)을 **지금 화면이 그리는 도메인 모델**로 바꾸는 한 곳
// (설계 정본 checkcore-group-layer.md §3-4 '두 길이 한 변환을 쓴다'). 옛 길(GET 넷 · team_weekly_leaderboard)과 같은 타입이라
// 팀 카드 · 리그 화면이 모드를 몰라도 된다. 멤버와이즈 생성자가 CheckCore 안에서만 보여 여기 둔다(맥 스토어 · 아이폰 공용).

extension TeamMemberStatus {
    /// `team_status_board.members[]` 한 줄 → 현황 한 줄.
    ///
    /// - **근무 칸이 안 보이면**(`work.visible != true` — 그 그룹에 보이기 끔 · 차단 사이 · 정지) '근무 안 함 · 0초'로 그린다.
    ///   지어내지 않는다(DV-02 — null = 안 보여 줌). 보이는지는 호출부가 원본(`GroupBoardMember.work`)으로 따로 묻는다.
    /// - **today/week 는 열린 몫을 뺀다.** 서버는 응답 `now` 까지 열린 세션 몫을 넣어 주는데(계약 §13-6 K), 이 타입의
    ///   `live…DurationSeconds` 는 '닫힌 몫 + 지금까지 열린 몫'을 스스로 더한다 — 빼지 않으면 근무 중인 사람의 시간이 두 번 세진다.
    /// - 서버가 주지 않는 칸(마지막 신호 · 공유 셀 · 기기 행 · 열린 행 신원)은 비운다. 빈 값은 '판정 불가'로 읽히는 칸들이다 —
    ///   맥의 내 상태 맞추기는 이 줄이 아니라 내 상태 응답(`work_tick_v2.me`)으로 한다.
    package init(groupBoardMember member: GroupBoardMember, boardNow: Date?) {
        let work = member.work
        let visible = work?.isVisible == true
        let working = visible && work?.isWorking == true
        let since = working ? work?.workingSince?.date : nil
        var today = visible ? max(0, work?.todaySeconds ?? 0) : 0
        var week = visible ? max(0, work?.weekSeconds ?? 0) : 0
        if let since, let boardNow {
            let todayOpen = max(0, Int(boardNow.timeIntervalSince(max(since, TeamWeeklyGoal.koreanDayStart(for: boardNow)))))
            let weekOpen = max(0, Int(boardNow.timeIntervalSince(max(since, TeamWeeklyGoal.koreanWeekStart(for: boardNow)))))
            today = max(0, today - todayOpen)
            week = max(0, week - weekOpen)
        }
        self.init(
            id: member.userId,
            name: member.displayName ?? "",
            status: working ? .working : .offWork,
            updatedAt: nil,
            currentSessionStartedAt: since,
            weeklyDurationSeconds: week,
            todayDurationSeconds: today,
            avatarURL: member.avatarUrl.flatMap(URL.init(string:))
        )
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
            participantCount: row.visibleMembers
        )
    }
}
