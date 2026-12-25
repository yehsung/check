import AppKit
import SwiftUI
import CheckCore

// MARK: - Start / Stop pill

struct WorkTogglePill: View {
    let isWorking: Bool
    let enabled: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isWorking ? "stop.fill" : "play.fill")
                    .font(.system(size: 11, weight: .black))
                Text(isWorking ? "근무 종료" : "근무 시작")
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(height: 40)
            .background(
                Capsule()
                    .fill(isWorking ? CheckTheme.stopGradient : CheckTheme.startGradient)
            )
            .overlay(
                Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .brightness(hovering ? 0.06 : 0)
            .shadow(color: (isWorking ? CheckTheme.pending : CheckTheme.working).opacity(0.30), radius: 8, y: 2)
        }
        .buttonStyle(.plain)
        // 팝오버가 열리면 이 버튼이 첫 포커스를 받아 macOS 가 파란 포커스 링을 그린다(실사용 신고:
        // "자꾸 근무 시작 종료 버튼에 파란색 테두리가 생기는데"). 알약 위에 사각 링이 겹쳐 그려져
        // 눌린 것처럼도, 고장난 것처럼도 보인다.
        //
        // **범위를 이 버튼 하나로 좁힌 것이 요점이다.** 팝오버 루트에 걸면 로그인 이메일·비밀번호,
        // 비밀번호 재설정 코드, 할 일 입력, 메시지 3글자 입력의 포커스 표시까지 함께 죽는다 —
        // 그것들은 지금 커서가 어디 있는지 보여야 쓸 수 있는 필드다.
        // `focusable(false)` 가 아니라 `focusEffectDisabled()` 인 이유도 같다: 키보드로 도달하는
        // 길은 남기고 **그리는 것만** 끈다.
        .focusEffectDisabled()
        .onHover { hovering = $0 }
        .opacity(enabled ? 1 : 0.45)
        .disabled(!enabled)
    }
}

// MARK: - Chips

struct StatusChip: View {
    let isWorking: Bool

    var body: some View {
        Text(isWorking ? "근무중" : "근무종료")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isWorking ? .white : CheckTheme.secondaryText)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background {
                if isWorking {
                    Capsule().fill(CheckTheme.working.opacity(0.85))
                } else {
                    Capsule().stroke(CheckTheme.border, lineWidth: 1)
                }
            }
            .fixedSize()
    }
}

/// 팀원 3상태 칩. 라이브 근무(초록 "근무중"), 연결 끊김(앰버 "연결 끊김"), 근무종료(회색 테두리).
struct PresenceChip: View {
    let presence: MemberPresence
    /// 상태 대신 그릴 글자(그룹 현황의 '비공개' — 근무를 안 보이는 사람의 상태를 지어내지 않는다). nil 이면 지금 글자.
    var labelOverride: String? = nil

    private var label: String {
        if let labelOverride { return labelOverride }
        switch presence {
        case .activeWorking: return "근무중"
        case .staleWorking: return "연결 끊김"
        case .offWork: return "근무종료"
        }
    }

    private var tint: Color {
        switch presence {
        case .activeWorking: return CheckTheme.working
        case .staleWorking: return CheckTheme.pending
        case .offWork: return CheckTheme.secondaryText
        }
    }

    private var isOff: Bool {
        if case .offWork = presence { return true }
        return false
    }

    var body: some View {
        Text(label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(isOff ? CheckTheme.secondaryText : .white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background {
                if isOff {
                    Capsule().stroke(CheckTheme.border, lineWidth: 1)
                } else {
                    Capsule().fill(tint.opacity(0.85))
                }
            }
            .fixedSize()
    }
}

struct CountChip: View {
    let count: Int
    /// 끝 꺾쇠 '›'(셋째 판 4-4-6 ② — 홈 칩이 콕 목록으로 가는 문일 때). 기본값 false 면 지금과 같다.
    var showsChevron: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(CheckTheme.working)
                .frame(width: 6, height: 6)
            Text("\(count)명 근무중")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CheckTheme.working)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 7, weight: .bold))
                    .foregroundStyle(CheckTheme.working)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(CheckTheme.working.opacity(0.16)))
        .fixedSize()
    }
}

// MARK: - Weekly goal gauge

struct TeamGoalGauge: View {
    let goal: TeamWeeklyGoal
    /// 진행 시간 앞에 붙이는 접두어. 내 팀 카드의 "내 진행률" 게이지는 "내 " 를 붙여 총합이 아님을 드러낸다.
    var workedLabelPrefix: String = ""
    /// 목표 시간 앞에 붙이는 접두어. "각자 " 를 붙여 목표가 팀 총합이 아니라 1인당임을 드러낸다.
    var goalLabelPrefix: String = ""

    private var percent: Int {
        Int((goal.progress * 100).rounded())
    }

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Text("주간 목표")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text("\(workedLabelPrefix)\(MenuBarStatusFormatter.hoursMinutes(goal.workedSeconds)) / \(goalLabelPrefix)\(MenuBarStatusFormatter.hoursMinutes(goal.goalSeconds))")
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                if goal.isComplete {
                    Label("완료", systemImage: "checkmark.seal.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(CheckTheme.working)
                        .lineLimit(1)
                } else {
                    Text("\(percent)%")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .monospacedDigit()
                }
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(CheckTheme.trackFill)
                    Capsule()
                        .fill(CheckTheme.gaugeGradient)
                        .frame(width: max(8, proxy.size.width * goal.progress))
                        .shadow(color: CheckTheme.working.opacity(0.35), radius: 4, y: 1)
                }
            }
            .frame(height: 8)
        }
    }
}

// MARK: - Weekly goal percent

/// 주간 목표 진행 퍼센트(정수). 실제 비율 기반이라 100%를 넘을 수 있고(상한 999%), 음수는 0으로 둔다.
/// 헤더 목표 바 캡션과 단위 테스트가 같은 계산을 쓰도록 한곳에 둔다.
enum GoalPercentFormatter {
    static func percent(workedSeconds: Int, goalSeconds: Int) -> Int {
        let worked = max(0, workedSeconds)
        let goal = max(1, goalSeconds)
        let raw = Int((Double(worked) / Double(goal) * 100).rounded())
        return min(999, max(0, raw))
    }

    /// 목표 **미달**이라고 이미 판정된 곳에서 쓰는 표시 퍼센트. 반올림 때문에 99.5% 이상이 100 으로 올라가는데,
    /// 미달 문구는 같은 줄에 부족분("N분 부족")을 함께 쓰므로 그대로 두면 "100% · 18분 부족"으로 자기모순이 된다.
    /// (달성 판정은 totalSeconds >= goalSeconds 엄격 비교라 100 이어도 여전히 미달이다.)
    /// 그래서 미달 문맥에서만 99 로 묶는다 — 퍼센트를 단독 표기하는 헤더 게이지는 percent 를 그대로 쓴다.
    static func shortfallPercent(workedSeconds: Int, goalSeconds: Int) -> Int {
        min(99, percent(workedSeconds: workedSeconds, goalSeconds: goalSeconds))
    }
}

// MARK: - 목표 막대

/// 슬림 진행 바(높이 3pt) + 우측 끝 % 캡션. 달성 시 working, 미달 시 accent 로 채운다(트랙은 기존 게이지 관례).
/// 팀원 줄(`TeamMemberRow`)과 사람 프로필 카드의 '이번 주' 타일이 같이 쓴다(2026-12-05 — 줄의 private 함수에서 꺼냈다, 그림 그대로).
struct GoalBar: View {
    let fraction: Double
    /// 막대 끝 'N%'를 그리는가. 맥 셋째 판(인계 §4-3-1 5): 첫 화면 그룹원 줄은 끈다(막대가 같은 말을 한다 —
    /// 숫자는 줄을 누르면 뜨는 프로필 카드에서 본다). 기본 true 는 예전 그대로(프로필 카드).
    var showsPercent: Bool = true

    var body: some View {
        let clamped = min(1, max(0, fraction))
        HStack(spacing: 6) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(CheckTheme.trackFill)
                    Capsule()
                        .fill(fraction >= 1.0 ? CheckTheme.working : CheckTheme.accent)
                        .frame(width: max(0, proxy.size.width * clamped))
                }
            }
            .frame(height: 3)
            if showsPercent {
                Text("\(Int((clamped * 100).rounded()))%")
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
    }
}

// MARK: - Team member row

struct TeamMemberRow: View {
    let name: String
    /// 이 팀원의 사용자 id — 아바타가 캐릭터 한 표에서 착용 캐릭터를 찾는 열쇠(2026-09-20). nil 이면(빈 팀 자리표시 행) 이니셜.
    var userID: String? = nil
    var avatarURL: URL? = nil
    let presence: MemberPresence
    let primaryDetail: String
    /// stale(연결 끊김) 상태의 "마지막 확인 N분 전" 보조줄. 그 외 상태에선 nil(한 줄만).
    var secondaryDetail: String? = nil
    /// 1인당 주간 목표 달성 여부. true면 주간 시간 옆에 은은한 ✓(working 그린)를 붙인다. 행 높이는 불변.
    var meetsWeeklyGoal: Bool = false
    /// 이 팀원의 1인당 주간 목표 진행 비율(0~1 클램프). non-nil 이면 텍스트 칼럼 밑에 슬림 바 + 우측 %를 그린다.
    /// nil(빈 팀 placeholder 등)이면 바를 그리지 않는다.
    var goalFraction: Double? = nil
    /// 내 행 여부. true면 아바타에 hover 카메라 배지 + 파일 선택을 붙인다.
    var isMe: Bool = false
    /// 내 행 아바타 교체 시 다운스케일된 JPEG Data를 전달받는 콜백.
    var onPickAvatar: ((Data) -> Void)? = nil
    /// 내 행 별명 편집 진입. non-nil 이면 이름 옆 18pt 자리를 **늘** 차지하고, hover 시에만 연필을 칠한다.
    /// 파라미터는 반드시 맨 끝이다 — 위치 인자로 이 뷰를 만드는 렌더 테스트가 그대로 컴파일되어야 한다.
    var onBeginEditName: (() -> Void)? = nil
    /// 상태 칩 글자를 바꿔 그린다(그룹 현황의 근무 비공개 줄 — '근무종료'라고 지어내지 않게). nil 이면 지금 칩. 맨 끝 인자다(위와 같은 이유).
    var presenceLabelOverride: String? = nil
    /// 사람 프로필 카드 열기(2026-12-05). non-nil 이면 **남의 줄은 줄 전체**(얼굴 · 이름 · 상세줄 · 상태 칩 · 목표 막대)가 한 단추가 된다(인계 3절 표 1행 —
    /// 12-06 2차 검토 꼭-1: 얼굴이 단추 밖이라 얼굴을 눌러도 카드가 안 떴다). 누르는 범위는 58pt 줄 틀 전체다(맥 0.4.5 — 3차 검토 '줄 위아래 띠').
    /// **내 줄**은 얼굴이 사진 고르기(`EditableAvatarView`)라 **얼굴만** 단추 밖이고, 이름 · 상세줄 · 칩 · 목표 막대는 단추다
    /// (막대는 얼굴과 다른 줄이라 같은 동작의 단추 둘로 — 3차 검토 '내 줄 목표 막대는 눌리지 않음').
    /// 그림은 1px 도 바뀌지 않는다(`PersonProfileCardTests` 가 잰다). 맨 끝 인자다(위와 같은 이유).
    var onOpenProfile: (() -> Void)? = nil
    /// 상태 알약 말풍선(맥 셋째 판 인계 §4-3-1 6 · 7). 연결 끊김 '신호가 끊긴 지 좀 됐어요'(또는 '마지막 확인 N분 전') ·
    /// 비공개 '근무 시간을 보이지 않아요' — 예전엔 알약과 겹치는 둘째 줄이었다. 맨 끝 인자다(위와 같은 이유).
    var presenceHelp: String? = nil

    // 아바타 칼럼(26) + 상단 HStack 간격(10). 목표 바를 텍스트 칼럼 시작점부터 그리도록 들여쓸 폭.
    private static let textColumnInset: CGFloat = 26 + 10

    // 별명 편집 배지 hover 상태. 평소엔 존재를 드러내지 않고, 마우스를 올렸을 때만 연필이 accent 로 떠오른다.
    @State private var isNameBadgeHovering = false

    var body: some View {
        if let onOpenProfile, !isMe {
            // 남의 줄 — 얼굴 · 이름 · 목표 막대까지 줄 전체가 한 단추(다른 네 입구처럼 얼굴을 눌러도 뜬다).
            // `onTapGesture` 가 아니라 Button(.plain) — 키 창이 아닌 팝업의 첫 클릭도 닿는다(인계 6-4).
            Button(action: onOpenProfile) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 10) {
                        avatar
                        detailColumn
                    }
                    goalBarRow
                }
                // 줄 틀(58pt)을 다 채워야 줄 위아래 띠도 눌린다. 줄 틀이 가운데 정렬이라 그림 자리는 그대로다(1px 비교가 잰다).
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(PersonProfileCopy.openProfile(name))
        } else {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 10) {
                    avatar
                    if let onOpenProfile {
                        // 내 줄 — 얼굴은 사진 고르기라 단추 밖, 이름 · 상세줄 · 칩은 단추.
                        Button(action: onOpenProfile) {
                            detailColumn.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(PersonProfileCopy.openProfile(name))
                    } else {
                        detailColumn
                    }
                }
                if let onOpenProfile, goalFraction != nil {
                    // 내 줄 목표 막대도 같은 카드를 연다. 화면 읽기에는 위 이름 단추 하나로 충분해 이 단추는 숨긴다(같은 말이 두 번 읽히지 않게).
                    Button(action: onOpenProfile) {
                        goalBarRow.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHidden(true)
                } else {
                    goalBarRow
                }
            }
        }
    }

    /// 목표 막대 줄(없으면 비움). 바는 아바타가 아니라 텍스트 칼럼 시작점부터 행 우측 끝까지 — 위치가 "이 팀원의 진행률"임을 말한다.
    @ViewBuilder private var goalBarRow: some View {
        if let goalFraction {
            // 맥 셋째 판(인계 §4-3-1 5): 막대 끝 % 는 뺀다(프로필 카드에서 본다).
            GoalBar(fraction: goalFraction, showsPercent: false)
                .padding(.leading, Self.textColumnInset)
        }
    }

    /// 얼굴 오른쪽 전부(이름 · 상세줄 · 상태 칩). 바깥 HStack 과 같은 간격(10)이라 감싸도 자리가 그대로다.
    private var detailColumn: some View {
        HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    // 이름과 편집 배지는 **한 줄**이어야 한다. 예전엔 Text 하나가 VStack 직계 자식이었으므로,
                    // 배지를 그냥 붙이면 세로로 쌓여 58pt 고정 행 안에서 상세줄/보조줄을 밀어낸다.
                    HStack(spacing: MemberRowNameWidthBudget.editBadgeSpacing) {
                        Text(name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(CheckTheme.primaryText)
                            .lineLimit(1)
                            // 12자 별명이 배지와 공존해도 말줄임 대신 먼저 줄여 본다(팀 헤더와 같은 관례).
                            .minimumScaleFactor(MemberRowNameWidthBudget.minimumScaleFactor)
                        if onBeginEditName != nil {
                            editNameBadge
                                // hover 때만 자리를 만들면 마우스가 지날 때마다 이름 폭이 튀어 글자가 밀린다.
                                .frame(
                                    width: MemberRowNameWidthBudget.editBadgeWidth,
                                    height: MemberRowNameWidthBudget.editBadgeWidth
                                )
                        }
                    }
                    // 상세줄이 없으면(비공개 · 정지 — 셋째 판) 이름 한 줄만 선다.
                    if !primaryDetail.isEmpty {
                    HStack(spacing: 4) {
                        Text(primaryDetail)
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                        if meetsWeeklyGoal {
                            // 은은한 목표 달성 표식 — 주간 목표(1인당)를 채운 팀원. 과하지 않게 작은 체크만.
                            Image(systemName: "checkmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(CheckTheme.working.opacity(0.9))
                                .accessibilityLabel("주간 목표 달성")
                        }
                    }
                    }
                    if let secondaryDetail {
                        Text(secondaryDetail)
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.pending)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                // 맥 셋째 판(인계 §4-3-1 5): 알약은 근무 중 · 연결 끊김 · 비공개(덧씌운 글자)만 — 쉬는 사람 '근무종료' 알약은 없다
                // (알약이 없으면 쉬는 중). 끊김 · 비공개 설명은 알약 말풍선(`presenceHelp`).
                if Self.showsPresenceChip(presence: presence, labelOverride: presenceLabelOverride) {
                    PresenceChip(presence: presence, labelOverride: presenceLabelOverride)
                        .checkTooltip(presenceHelp ?? "")
                }
        }
    }

    /// 알약을 세우는가(셋째 판). 쉬는 사람(`.offWork` · 덧씌운 글자 없음)만 알약이 없다.
    static func showsPresenceChip(presence: MemberPresence, labelOverride: String?) -> Bool {
        if labelOverride != nil { return true }
        if case .offWork = presence { return false }
        return true
    }

    @ViewBuilder
    private var avatar: some View {
        if isMe, let onPickAvatar {
            EditableAvatarView(name: name, userID: userID, avatarURL: avatarURL, size: 26, onPick: onPickAvatar)
        } else {
            CheckAvatarView(name: name, userID: userID, avatarURL: avatarURL, size: 26)
        }
    }

    // 별명 편집 진입 배지. EditableAvatarView(CheckAvatarView.swift)의 hover 규약을 그대로 따른다 —
    // 평소엔 존재를 드러내지 않고, 마우스를 올리면 연필이 떠오르며 툴팁으로 무엇인지 말한다.
    // Button 이 아니라 onTapGesture 인 이유: 기본 버튼 스타일이 caption 행 높이를 키워 58pt 고정 행 안에서
    // 상세줄을 밀어낸다(헤더 캡션 소형 버튼과 같은 이유).
    @ViewBuilder
    private var editNameBadge: some View {
        Image(systemName: "pencil")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isNameBadgeHovering ? CheckTheme.accent : CheckTheme.secondaryText.opacity(0.45))
            .contentShape(Rectangle())
            .onHover { isNameBadgeHovering = $0 }
            .onTapGesture { onBeginEditName?() }
            .checkTooltip("별명 변경")
            .accessibilityLabel("별명 변경")
    }
}

// 여기 있던 `DisplayNameEditorRow`(내 행을 대체하던 별명 인라인 편집 행)는 v0.2.32 에 사라졌다.
// 별명 편집의 유일한 거처가 설정 창(CheckSettingsView 의 DisplayNameSettingsRow)이 되면서 소스
// 호출부가 0이 됐다. 그 뷰가 지고 있던 제약("58pt 고정 행 안에 수납해 목록 행수·스크롤 상한·창 높이
// 예산을 1pt 도 흔들지 않는다")은 함께 사라졌다 — 설정 창은 세로로 늘어나도 되는 창이다.
// 다만 **안내 한 줄의 색 분기**(도움말·쿨타임은 secondaryText, 실패 사유만 danger)는 그대로 살아
// 설정 창이 이어받았다. notice != nil 로 색을 추측하면 "일주일에 한 번" 안내가 빨갛게 떠 사용자가
// 실패로 읽는다는 그 사고가 여전히 가능해서다 — DisplayNameUITests 가 새 집에서 그걸 지킨다.

// MARK: - Team weekly totals (per-team list)

/// 팀 한 행: 이니셜 아바타 + 팀명(+우리 팀 칩) + 1인당 평균 근무시간 + 평균/목표 미니 게이지·% +
/// "각자 목표 G시간 · 총 X시간 · N명 · M명 근무중" 캡션. weekly_goal_hours 가 1인당 목표라 메인 숫자·게이지·%
/// 는 모두 총합이 아니라 평균 기준이다. 우리 팀에는 은은한 "우리 팀" 칩만 붙고 순위/경쟁 표기는 없다.
/// 높이는 LeaderboardPanel 이 고정으로 준다.
struct LeaderboardRow: View {
    let entry: TeamLeaderboardEntry
    /// 팀의 소속 센터. 아바타 모서리에 겹쳐 그린다.
    var center: String? = nil
    var isMyTeam: Bool = false
    /// 그룹 개편(PR-03): 고른 그룹 말고도 내가 든 그룹 줄(줄의 is_mine · 내 목록). legacy 는 늘 거짓 — 칩은 지금처럼 `isMyTeam` 하나.
    var isMyGroup: Bool = false
    /// 내 줄 칩 글자. legacy 는 '우리 팀'(지금 그대로), 그룹 화면 문이 열리면 '내 그룹'(DV-09 — 여러 그룹이면 내 그룹 줄마다).
    var myChipText: String = "우리 팀"
    /// 우클릭 [그룹 이름 신고하기 ▸ 사유](GR-09). nil 이면 메뉴가 없다(legacy · 내 그룹 · 서버에 함수 없음).
    var onReport: ((ContentReportReason) -> Void)? = nil
    /// 과거 주 판정에 쓰는 '지금'. **주 오프셋을 들고 다니지 않는다** — 행이 자기 주(`entry.weekStart`)를 알고,
    /// 이 값은 그 주를 이번 주와 견주는 기준선일 뿐이다(v0.3.37). 앱은 `LeaderboardPanel` 이 body 에서 한 번 읽은
    /// 리그 시계(`store.leagueClockNow` — 닫혀도 마지막 실제 시각이고, 주 판정을 접는 `menuClockNow` 의
    /// distantPast 가 아니다)를 그대로 내려 준다. 머리글·화살표·행이 **같은 한 값**을 쓴다.
    var now: Date = Date()
    /// 그룹 사진 주소(`team_league.rows[].photo_path` → `GroupPhoto.url(path:)` — 0.4.3 그룹 사진 보기). nil 이면 첫 글자 네모.
    /// **맨 끝 인자다** — `V0313CenterTests` 가 부르는 글자의 앞머리를 못 박는다.
    var photoURL: URL? = nil
    /// 우클릭 [그룹 사진 신고 ▸ 사유](0.4.4 — 남의 그룹 · 사진이 보일 때만). `photoURL` 뒤 맨 끝.
    var onReportPhoto: ((ContentReportReason) -> Void)? = nil

    // 1인당 평균 대비 목표 진행률 게이지(entry.goal 이 평균 기준으로 계산됨).
    private var goal: TeamWeeklyGoal {
        entry.goal
    }

    // "각자 목표 G시간 · 총 X시간 · N명 · M명 근무중" — 팀마다 목표가 다를 수 있어 각 행에 목표시간을 명시한다.
    private var caption: String {
        Self.caption(entry, now: now)
    }

    /// 캡션 한 줄(순수 함수 — 렌더 없이 문구를 못 박는 자리).
    ///
    /// ★ **이번 주 문장은 한 글자도 바꾸지 않았다**(회귀 금지 — 이 리터럴이 기존 화면의 계약이다).
    ///
    /// ── 과거 주 (2026-09-22 맥·폰 합의 문구. 폰 `RankingsText` 가 같은 문장을 쓴다) ────────────────
    /// 과거 주는 **'근무 중' 조각을 아예 뺀다.** working_count 는 '지금 근무 중'이라 과거 주에는 언제나 0 이고,
    /// 그대로 두면 6주 전 표가 전 팀 "0명 근무중"이 된다. "N명 근무"(과거형)로 바꿔 보기도 했는데 그것도 거짓이다 —
    /// participant_count 는 '그 주에 근무한 사람 수'지 '그때 근무 중이던 사람 수'가 아니다. 그래서 **참여**로 말한다:
    ///
    ///     "각자 목표 G시간 · 총 X · N명 중 M명 참여"      (N = member_count, M = participant_count)
    ///
    /// 왜 "지금 목표"·"그때 N명" 이 아닌가(앞 판에서 되돌린 것):
    ///  · **"지금 목표"** — 목표·팀 이름·센터가 현재값이라는 사실은 **화면에서 뺀다.** 사용자가 감지할 수 없는 차이고
    ///    (과거 목표 이력이 서버에 아예 없다), 셋 중 하나만 고백하면 나머지 둘은 과거값인 척하게 되어 **오히려 덜
    ///    정확하다.** 그 사실은 여기 주석과 서버 `comment on function` 에만 남는다.
    ///  · **"그때 N명"** — 머리글 아래 한 줄이 이미 "인원은 그 주 기준이에요"라고 말한다. 행이 또 "그때"를 붙이면
    ///    같은 화면이 같은 말을 두 번 하고, 머리글이 "지금 값"이라고 적혀 있던 시절엔 **서로 다른 말**을 했다.
    ///
    /// participant_count 가 없는 응답(= p_week_offset 을 모르는 옛 서버)에서는 **workingCount 로 대신하지 않는다** —
    /// 옛 서버는 과거 주 자체를 줄 수 없으므로 그 조합은 화면에 닿기 전에 이번 주로 접히고, 그래도 닿았다면
    /// 0 을 적느니 모른다고 적는 편이 맞다.
    ///
    /// 맥 셋째 판 decl-04: 이 한 줄은 이제 **줄 말풍선**이다(회색 셋째 줄을 뺐다). '00분'은 적지 않고('총 5시간'),
    /// 이번 주 '0명 근무중'처럼 0 도 적지 않는다.
    static func caption(_ entry: TeamLeaderboardEntry, now: Date = Date()) -> String {
        let total = HomeHoursText.hours(entry.totalSeconds)
        // 과거 판정은 **행이 스스로** 한다(스토어 오프셋을 인자로 들고 다니지 않는다 — TeamLeaderboardEntry.isPastWeek).
        guard entry.isPastWeek(now: now) else {
            let base = "각자 목표 \(entry.weeklyGoalHours)시간 · 총 \(total) · \(entry.memberCount)명"
            return entry.workingCount > 0 ? "\(base) · \(entry.workingCount)명 근무중" : base
        }
        let joined = entry.participantCount.map { "\(entry.memberCount)명 중 \($0)명 참여" }
            ?? "\(entry.memberCount)명 중 참여 인원 모름"
        return "각자 목표 \(entry.weeklyGoalHours)시간 · 총 \(total) · \(joined)"
    }

    var body: some View {
        HStack(spacing: 11) {
            // 그룹 표지(사진 → 첫 글자 둥근 네모 — CONTRACT §1 · §8-2 ④: 리그 줄 표지도 원에서 둥근 네모로, 세 기기 같게).
            // 이름 가린 줄(name "")도 숨김(§8-7-4). 센터 배지는 사람 얼굴과 같은 자리에 overlay 로 — 폭 비용 0.
            GroupPhotoBadge(name: entry.name, url: photoURL, size: 30, decorative: true)
                .overlay(alignment: .bottomTrailing) {
                    if let center { CenterCornerBadge(label: center, avatarSize: 30) }
                }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                    if isMyTeam || isMyGroup {
                        Text(myChipText)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(CheckTheme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(CheckTheme.accent.opacity(0.18)))
                            .fixedSize()
                    }
                    Spacer(minLength: 6)
                    // 메인 숫자 = 1인당 평균 — 총합이 아니라 팀원 한 명 기준임을 문구로 드러낸다. 0분이면 '평균 10시간'(decl-04 2).
                    Text("평균 \(HomeHoursText.hours(entry.averageSeconds))")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                // 막대 끝 '%'는 뺐다(막대가 같은 말 — decl-04 1). 목표 · 총합 · 인원은 줄 말풍선(decl-04 3).
                miniGauge
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .checkTooltip(caption)
        .modifier(GroupReportContextMenu(title: GroupReportCopy.groupNameAction, onPick: onReport, photoOnPick: onReportPhoto))
    }

    private var miniGauge: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(CheckTheme.trackFill)
                Capsule()
                    .fill(CheckTheme.gaugeGradient)
                    .frame(width: max(6, proxy.size.width * goal.progress))
            }
        }
        .frame(height: 6)
    }
}

// MARK: - Long-session (12h) confirmation banner

/// 연속 12시간 근무 시 헤더 카드 **위쪽 형제 뷰**로 뜨는 앰버 확인 배너(UpdateBanner 와 같은 배치).
/// "12시간 넘게 근무 중이에요 — 아직 근무 중이신가요?" + [네, 근무 중이에요] / [지금 종료].
/// 예전에는 헤더 카드 overlay 로 얹혀 카드 높이를 지켰지만, 그 바람에 '근무 종료' 버튼을 통째로 가려
/// 배너가 떠 있는 동안 퇴근을 못 하는 결함이 있었다. 배너는 드물게 뜨므로 카드 높이 변화(창 튐)를 감수하고
/// 형제로 올리며, 그 자리에서 바로 퇴근할 수 있게 [지금 종료] 보조 버튼을 함께 둔다.
struct LongSessionBanner: View {
    let onConfirm: () -> Void
    /// [지금 종료] 액션(store.stop()). nil 이면 보조 버튼을 그리지 않는다(컴포넌트 단독 렌더 등).
    var onStopNow: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "hourglass")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.pending)
                VStack(alignment: .leading, spacing: 2) {
                    Text("12시간 넘게 근무 중이에요")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                    Text("아직 근무 중이신가요?")
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
            }
            HStack(spacing: 8) {
                // 계속 근무 확인(주 액션) — 12시간 카운터 기준점을 지금으로 다시 잡는다.
                Button(action: onConfirm) {
                    Text("네, 근무 중이에요")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.pending))
                }
                .buttonStyle(.plain)
                if let onStopNow {
                    // 보조 액션 — 배너가 헤더를 밀어낸 상태에서도 여기서 바로 퇴근할 수 있게 한다.
                    Button(action: onStopNow) {
                        Text("지금 종료")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(CheckTheme.pending)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(CheckTheme.pending.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.pending.opacity(0.45), lineWidth: 1))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.pending.opacity(0.16))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(CheckTheme.pending.opacity(0.55), lineWidth: 1)
                )
        )
    }
}

// MARK: - Inline action banner (되돌리기 / 취소 / 회고 안내)

/// 한 줄짜리 인라인 안내 배너 — 아이콘 + 문구(+보조문구) + 액션 버튼 + 선택적 닫기(X).
/// 자리 비움 자동 마감 되돌리기, 넛지 자동 시작 취소, 지난주 회고 안내가 같은 계열을 공유한다.
/// 상단 앵커 원칙대로 자기 자리에서 아래로만 자라고, 다른 컨트롤을 덮지 않는다(12시간 배너의 교훈).
struct InlineActionBanner: View {
    let icon: String
    let title: String
    var subtitle: String? = nil
    let actionTitle: String
    var tint: Color = CheckTheme.accent
    let action: () -> Void
    /// 닫기(X) 액션. nil 이면 X 를 그리지 않는다(되돌리기/취소처럼 스스로 사라지는 배너).
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            Button(action: action) {
                Text(actionTitle)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(Capsule().fill(tint))
                    .fixedSize()
            }
            .buttonStyle(.plain)
            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .checkTooltip("닫기")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(tint.opacity(0.38), lineWidth: 1)
                )
        )
    }
}

// MARK: - Work rhythm heatmap grid (개인 기록)

/// 개인 근무 리듬 히트맵 그리드 — 요일(월~일) 7행 × 시간(0~23) 24열(지난주 한 주).
/// 칸 색은 CheckTheme.accent 를 **한 시간(3600초) 고정 기준** 농도로 칠하고, 0인 칸은 아주 옅은 fieldFill 로 남긴다
/// — 진하기가 곧 "그 시간대를 얼마나 채웠는지"라, 사람마다·주마다 기준이 흔들리지 않는다.
/// 셀 10pt + 간격 1pt + 좌측 요일 라벨 20pt = 총 284pt 라 팝오버 폭(340 - 바깥 12*2 - 패널 12*2 = 292)에 들어간다.
/// 시간 라벨은 0/6/12/18 만 표기한다(24개를 다 쓰면 10pt 칸 위에서 뭉갠다).
struct WorkRhythmHeatmapGrid: View {
    let heatmap: WorkRhythmHeatmap
    /// 이번 주를 그릴 때 '아직 오지 않은' 첫 칸(요일, 시간). 그 칸부터 그 주 끝까지는 지난 빈 칸과 같은 채운 박스를 흐리게
    /// (`futureCellOpacity`) 그리고 오늘 요일 라벨을 굵게 한다.
    /// nil 이면 모든 칸이 지난 시간(지난주 · 그 전 주).
    var futureFrom: (day: Int, hour: Int)? = nil

    static let cellSize: CGFloat = 10
    static let cellGap: CGFloat = 1
    static let labelWidth: CGFloat = 20
    /// 아직 오지 않은 칸의 진하기 — 지난 빈 칸(`color(seconds: 0)` = `CheckTheme.fieldFill`)과 **같은 채운 박스**를 이 배율로만 그린다.
    /// 대표 지적(2026-11-07): "아직 안다가온 부분 이런식으로 실선으로 표시하지말고 그냥 저 검정색 박스가 좀 더 흐리게 보이게해줘"
    /// — 처음 판(4d715886)은 점선 테두리였다. 0.45 면 패널 위 검정 9 %(지난 빈 칸 20 %)라 갈리되 거슬리지 않는다.
    nonisolated static let futureCellOpacity: Double = 0.45
    /// 0=월 … 6=일. WorkRhythmHeatmap.buckets 의 행 순서와 같다.
    static let dayLabels = ["월", "화", "수", "목", "금", "토", "일"]
    private static let markedHours: Set<Int> = [0, 6, 12, 18]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            // 시간 라벨 행. 빈 슬롯은 폭만 차지하고, 표기 대상 라벨은 fixedSize 로 이상적 폭을 얻은 뒤
            // 10pt 슬롯 왼쪽에 걸어 둔다(옆 슬롯이 비어 있어 넘쳐도 겹치지 않는다).
            HStack(spacing: Self.cellGap) {
                Color.clear
                    .frame(width: Self.labelWidth, height: 9)
                ForEach(0..<WorkRhythmHeatmap.hourCount, id: \.self) { hour in
                    Text(Self.markedHours.contains(hour) ? "\(hour)" : "")
                        .font(.system(size: 8))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .fixedSize()
                        .frame(width: Self.cellSize, alignment: .leading)
                }
            }
            ForEach(0..<WorkRhythmHeatmap.dayCount, id: \.self) { day in
                HStack(spacing: Self.cellGap) {
                    Text(Self.dayLabels[day])
                        .font(.system(size: 9, weight: futureFrom?.day == day ? .bold : .regular))
                        .foregroundStyle(futureFrom?.day == day ? CheckTheme.primaryText : CheckTheme.secondaryText)
                        .frame(width: Self.labelWidth, alignment: .trailing)
                    ForEach(0..<WorkRhythmHeatmap.hourCount, id: \.self) { hour in
                        // 안 온 칸도 지난 빈 칸과 같은 채운 박스다(테두리 · 점선 없음) — 진하기만 낮춘다.
                        let future = Self.isFuture(day: day, hour: hour, from: futureFrom)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Self.color(seconds: future ? 0 : seconds(day: day, hour: hour)))
                            .opacity(future ? Self.futureCellOpacity : 1)
                            .frame(width: Self.cellSize, height: Self.cellSize)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// (요일, 시간) 칸이 아직 오지 않은 시간인지(순수 — 시험 대상).
    nonisolated static func isFuture(day: Int, hour: Int, from: (day: Int, hour: Int)?) -> Bool {
        guard let from else { return false }
        return day > from.day || (day == from.day && hour >= from.hour)
    }

    // 형이 어긋난 buckets(빈 배열 등)이 들어와도 인덱스 크래시 없이 0으로 읽는다.
    private func seconds(day: Int, hour: Int) -> Int {
        guard day < heatmap.buckets.count, hour < heatmap.buckets[day].count else { return 0 }
        return heatmap.buckets[day][hour]
    }

    /// 한 칸을 꽉 채운 근무(초). 지난주 한 주만 집계하므로 (요일, 시간) 한 칸의 최대는 정확히 이 값이다.
    /// 색 계산이 nonisolated 라 상수도 함께 떼어 둔다(View 타입이라 기본은 MainActor 격리).
    nonisolated static let fullCellSeconds = 3_600

    /// 칸 농도(0~1). 분모는 3600초 **고정**이라 값이 곧 "그 시간대를 얼마나 채웠는지"다.
    /// 예전에는 자기 최대 칸 기준 상대 농도라 같은 근무도 그 주 다른 칸에 따라 색이 달라졌다(회귀 지점).
    /// 0이면 그 시간대에 근무가 없었다는 뜻이다. 순수 함수라 nonisolated(단위 테스트 대상).
    nonisolated static func intensity(seconds: Int) -> Double {
        guard seconds > 0 else { return 0 }
        // 3600 을 넘는 입력(이론상 없지만 방어)이 와도 1.0 을 넘지 않게 클램프한다.
        return min(1, max(0, Double(seconds) / Double(fullCellSeconds)))
    }

    /// 칸 색: 0이면 아주 옅은 fieldFill, 그 외엔 한 시간 대비 농도로 accent 를 입힌다(최소 0.20 — 1초라도 보이게).
    nonisolated static func color(seconds: Int) -> Color {
        let value = intensity(seconds: seconds)
        guard value > 0 else { return CheckTheme.fieldFill }
        return CheckTheme.accent.opacity(0.20 + 0.80 * value)
    }
}

// MARK: - Contribution grid (잔디 — 근무·토큰 공용)

/// 깃허브 잔디 모양의 범용 기여 그리드: 주(열) × 요일(행). 값→농도 규칙(분모·단계 수)과 색, 툴팁 문구를
/// 매개변수로 받아 **근무 잔디와 토큰 잔디가 같은 뷰**를 쓴다 — 데이터 종류마다 그리드를 따로 만들면 칸 크기·월 라벨·
/// 미래 칸 규칙이 서서히 갈라진다(같은 패널에 두 잔디가 나란히 서는 순간 그 차이가 결함으로 보인다).
/// 레이아웃: 요일 라벨 열(월·수·금만 표기, 20pt) + 13열 × 16pt 칸 + 2pt 간격 = 20 + 2 + 13×16 + 12×2 = 254pt
/// ≤ 팝오버 콘텐츠 폭 292pt(340 − 바깥 12×2 − 패널 12×2). 위에는 그 달이 시작되는 열 위에 "N월" 라벨을 단다.
struct ContributionGridView: View {
    /// 열(주) 수. values 의 바깥 길이와 같아야 하며, 모자라면 0 으로 읽는다(인덱스 크래시 없음).
    let weeks: Int
    /// values[주][요일 0=월 … 6=일].
    let values: [[Int]]
    /// 가장 오래된 열의 월요일 00:00(KST) — 월 라벨과 툴팁 날짜의 원점.
    let weekStart: Date
    /// (주, 요일) 칸이 미래인지. 미래 칸은 투명하게 비워 "0 = 기록 없음"과 구분한다.
    let isFuture: (Int, Int) -> Bool
    /// 농도 분모. 이 값 이상이면 가장 진한 단계다(근무 = 8시간, 토큰은 호출부가 정한다).
    let denominator: Int
    /// 농도 단계 수(0 제외). 4 면 옅음 → 진함 네 단계.
    var levels: Int = 4
    /// 칸 색(단계에 따라 불투명도만 달라진다).
    var color: Color = CheckTheme.accent
    /// 말풍선·접근성 문구의 값 부분("4시간 12분" / "12,345,678 토큰"). 날짜는 그리드가 붙인다.
    var valueText: (Int) -> String = { "\($0)" }
    /// 커서가 올라가 있는 칸(v0.2.44 호버 말풍선). 격자 전체의 onContinuousHover 좌표를 `cell(at:)` 로 풀어 넣는다.
    /// 테스트가 초기값을 주입해 말풍선을 렌더할 수 있게 init 인자로 받는다(호버 이벤트는 ImageRenderer 가 못 낸다).
    @State private var hovered: Cell?
    /// 눌러서 펼쳐 둔 칸(B47 — 근무 잔디만). 펼친 동안은 말풍선이 이 칸에 머물고 그날 근무 구간을 함께 보인다.
    /// 같은 칸을 다시 누르거나 빈 곳·미래 칸을 누르면 접힌다. 테스트가 그림을 그릴 수 있게 init 으로도 받는다.
    @State private var pinned: Cell?
    /// (주, 요일) → 펼쳤을 때 보일 줄. nil 이면 칸을 눌러도 아무 일도 없다(토큰 잔디).
    var details: ((Int, Int) -> [ContributionDetailLine])? = nil

    /// (주, 요일) 칸 좌표. 튜플이 아닌 이유: `@State`·`==` 비교에 Equatable 이 필요하다.
    struct Cell: Equatable, Sendable {
        let week: Int
        let weekday: Int
    }

    init(
        weeks: Int, values: [[Int]], weekStart: Date, isFuture: @escaping (Int, Int) -> Bool, denominator: Int,
        levels: Int = 4, color: Color = CheckTheme.accent, valueText: @escaping (Int) -> String = { "\($0)" },
        initialHovered: Cell? = nil, details: ((Int, Int) -> [ContributionDetailLine])? = nil, initialPinned: Cell? = nil
    ) {
        self.weeks = weeks
        self.values = values
        self.weekStart = weekStart
        self.isFuture = isFuture
        self.denominator = denominator
        self.levels = levels
        self.color = color
        self.valueText = valueText
        _hovered = State(initialValue: initialHovered)
        self.details = details
        _pinned = State(initialValue: details == nil ? nil : initialPinned)
    }

    // 기하 상수는 nonisolated — 좌표→칸·말풍선 배치 순수 함수(nonisolated, 테스트 대상)가 읽는다. 리터럴 Sendable 이라 안전하다.
    nonisolated static let cellSize: CGFloat = 16
    nonisolated static let cellGap: CGFloat = 2
    nonisolated static let labelWidth: CGFloat = 20
    nonisolated static let cornerRadius: CGFloat = 3
    /// 말풍선과 칸 사이 간격(pt).
    nonisolated static let bubbleGap: CGFloat = 4
    /// 0=월 … 6=일. 월·수·금만 글자를 넣고 나머지는 빈 자리로 둔다(16pt 행에 7글자를 다 쓰면 빽빽하다).
    static let dayLabels = ["월", "", "수", "", "금", "", ""]
    /// 월 라벨 행 높이(pt). 라벨이 없어도 이 높이는 유지해 그리드 상단이 흔들리지 않게 한다.
    nonisolated static let monthLabelHeight: CGFloat = 10

    var body: some View {
        let months = Self.monthLabels(weekStart: weekStart, weeks: weeks)
        VStack(alignment: .leading, spacing: Self.cellGap) {
            // 월 라벨 행. 그 달이 시작되는 열 위에만 "N월"을 두고, 다른 열은 폭만 차지한다.
            HStack(spacing: Self.cellGap) {
                Color.clear
                    .frame(width: Self.labelWidth, height: Self.monthLabelHeight)
                ForEach(0..<max(0, weeks), id: \.self) { week in
                    Text(months.indices.contains(week) ? months[week].map { "\($0)월" } ?? "" : "")
                        .font(.system(size: 8))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .fixedSize()
                        .frame(width: Self.cellSize, height: Self.monthLabelHeight, alignment: .leading)
                }
            }
            ForEach(0..<WorkRhythmHeatmap.dayCount, id: \.self) { weekday in
                HStack(spacing: Self.cellGap) {
                    Text(Self.dayLabels[weekday])
                        .font(.system(size: 9))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .frame(width: Self.labelWidth, alignment: .trailing)
                    ForEach(0..<max(0, weeks), id: \.self) { week in
                        cell(week: week, weekday: weekday)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // ── 호버 말풍선(v0.2.44) ─────────────────────────────────────────────────────────────────
        // 셀마다 `.help` 를 달았던 v0.2.41~43 은 사용자 체감이 "간헐적으로만 뜨고 가독성이 없다"였다 — 시스템 툴팁은
        // 1초 뒤에 뜨고 미세 이동에 사라지며 작은 회색 글씨다. 그래서 **격자 전체**의 커서 좌표를 칸으로 풀어(cell(at:))
        // 자체 말풍선을 즉시 그린다. 칸 사이 2pt 틈은 앞 칸에 귀속되므로(피치 나눗셈) 틈을 지나도 깜빡이지 않는다.
        // 말풍선은 overlay 라 레이아웃(패널 높이 예산)에 참여하지 않고, allowsHitTesting(false) 라 자기 밑의 호버를 가로채지 않는다.
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let point):
                let next = Self.cell(at: point, weeks: weeks).flatMap { isFuture($0.week, $0.weekday) ? nil : $0 }
                if hovered != next { hovered = next }
            case .ended:
                if hovered != nil { hovered = nil }
            }
        }
        // 안전망: 연속 호버의 .ended 가 유실돼도(창 전환·팝오버 닫힘) 격자를 떠나면 말풍선을 거둔다.
        .onHover { inside in
            if !inside, hovered != nil { hovered = nil }
        }
        // 칸을 누르면 그날 근무 구간을 펼친다(B47 · 한 단계 안). 잔디 모양·높이는 그대로고, 펼친 말풍선은 overlay 라
        // 패널 높이 예산에 들지 않는다. 근무 없는 날·미래 칸·칸 밖을 누르면 접는다.
        // 잔디 창이 한 주 밀리면(자정·주 넘김 뒤 다시 불러옴) 같은 (주, 요일)이 다른 날을 가리킨다 — 펼친 칸을 접는다.
        .onChange(of: weekStart) { _, _ in pinned = nil }
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { point in
            guard details != nil else { return }
            let next = Self.cell(at: point, weeks: weeks).flatMap { isFuture($0.week, $0.weekday) ? nil : $0 }
            pinned = Self.nextPinned(current: pinned, tapped: next,
                                     hasDetail: next.map { !(details?($0.week, $0.weekday) ?? []).isEmpty } ?? false)
        }
        .overlay(alignment: .topLeading) {
            // 조건부(`if let`) 자식에 건 alignmentGuide 는 overlay 정렬에 반영되지 않았다(ImageRenderer 실측: 항상 (0,0)).
            // 그래서 말풍선을 **항상** 자식으로 두고 hovered 가 없으면 투명·빈 문구로 접는다. 가이드는 자식 자신에게 직접 건다.
            // 펼친 칸이 있으면 호버보다 앞선다 — 펼쳐 둔 채 커서를 옮겨도 읽던 목록이 사라지지 않는다.
            let shown = pinned ?? hovered
            let target = shown ?? Cell(week: 0, weekday: 0)
            let value = value(week: target.week, weekday: target.weekday)
            ContributionCellBubble(
                title: shown == nil ? "" : Self.dateText(weekStart: weekStart, week: target.week, weekday: target.weekday),
                value: shown == nil ? "" : valueText(value),
                lines: pinned.flatMap { details?($0.week, $0.weekday) } ?? []
            )
            // 크기를 재지 않고 배치한다: alignmentGuide 가 말풍선 자신의 폭·높이(d)를 주므로 bubbleAnchor 가 그 크기로
            // 원점을 계산하고, 그 원점이 overlay 의 topLeading 에 오도록 가이드를 음수로 돌려준다. 첫 프레임 점프가 없다.
            .alignmentGuide(.leading) { d in
                -Self.bubbleAnchor(week: target.week, weekday: target.weekday, weeks: weeks,
                                   bubbleSize: CGSize(width: d.width, height: d.height)).origin.x
            }
            .alignmentGuide(.top) { d in
                -Self.bubbleAnchor(week: target.week, weekday: target.weekday, weeks: weeks,
                                   bubbleSize: CGSize(width: d.width, height: d.height)).origin.y
            }
            .opacity(shown == nil ? 0 : 1)
            .allowsHitTesting(false)
            .zIndex(1)
        }
    }

    @ViewBuilder
    private func cell(week: Int, weekday: Int) -> some View {
        if isFuture(week, weekday) {
            // 미래는 투명 — 옅은 바탕(0 = 기록 없음)과 구분되어야 "아직 오지 않은 날"로 읽힌다.
            Color.clear
                .frame(width: Self.cellSize, height: Self.cellSize)
        } else {
            let value = value(week: week, weekday: weekday)
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .fill(Self.color(value: value, denominator: denominator, levels: levels, color: color))
                .frame(width: Self.cellSize, height: Self.cellSize)
                // 시스템 툴팁(.help)은 쓰지 않는다 — 자체 말풍선과 겹치면 1초 뒤 회색 툴팁이 또 뜬다. 접근성 문구만 남긴다.
                .accessibilityLabel(Self.tooltipText(weekStart: weekStart, week: week, weekday: weekday, valueText: valueText(value)))
                // 손으로 누르는 펼침(B47)을 화면 읽기에서도 — 근무가 있는 칸에만 '근무 구간 보기' 동작을 단다.
                .accessibilityAction(named: Text("근무 구간 보기")) {
                    let here = Cell(week: week, weekday: weekday)
                    pinned = Self.nextPinned(current: pinned, tapped: here,
                                             hasDetail: !(details?(week, weekday) ?? []).isEmpty)
                }
        }
    }

    // 형이 어긋난 values(빈 배열 등)가 들어와도 인덱스 크래시 없이 0 으로 읽는다.
    private func value(week: Int, weekday: Int) -> Int {
        guard week < values.count, weekday < values[week].count else { return 0 }
        return values[week][weekday]
    }

    /// 격자 로컬 좌표 → 칸. x 에서 요일 라벨 폭+간격을, y 에서 월 라벨 높이+간격을 뺀 뒤 피치(칸+간격)로 나눈다 —
    /// 나눗셈이 간격을 **앞 칸**에 귀속시키므로 칸 사이를 지나는 동안 말풍선이 깜빡이지 않는다. 라벨 영역·격자 밖·음수는 nil.
    /// 격자는 maxWidth: .infinity 라 오른쪽 빈 영역의 좌표도 들어오는데, 열 인덱스가 weeks 를 넘어 nil 로 떨어진다.
    /// 누름 규칙(순수 함수 · 시험 대상): 펼친 칸을 다시 누르면 접고, 근무가 있는 다른 칸이면 그 칸을 펼치고,
    /// 근무 없는 칸·미래·칸 밖이면 접는다.
    nonisolated static func nextPinned(current: Cell?, tapped: Cell?, hasDetail: Bool) -> Cell? {
        guard let tapped, hasDetail else { return nil }
        return tapped == current ? nil : tapped
    }

    nonisolated static func cell(at point: CGPoint, weeks: Int) -> Cell? {
        guard weeks > 0 else { return nil }
        let pitch = cellSize + cellGap
        let x = point.x - (labelWidth + cellGap)
        let y = point.y - (monthLabelHeight + cellGap)
        guard x >= 0, y >= 0 else { return nil }
        let week = Int(x / pitch), weekday = Int(y / pitch)
        guard week < weeks, weekday < WorkRhythmHeatmap.dayCount else { return nil }
        return Cell(week: week, weekday: weekday)
    }

    /// 말풍선 원점(격자 좌표, 좌상단)과 위/아래 여부. 칸 가로 중앙 정렬, 칸 위 bubbleGap 띄움. 맨 위 두 줄(월·화)은 위에 두면
    /// 월 라벨과 섹션 제목을 덮으므로 칸 아래. 가로는 격자 전체 폭(요일 라벨 포함) 안으로 클램프하고, 말풍선이 격자보다 넓으면 0.
    nonisolated static func bubbleAnchor(week: Int, weekday: Int, weeks: Int, bubbleSize: CGSize) -> (origin: CGPoint, above: Bool) {
        let pitch = cellSize + cellGap
        let totalWidth = labelWidth + cellGap + CGFloat(max(0, weeks)) * cellSize + CGFloat(max(0, weeks - 1)) * cellGap
        let centerX = labelWidth + cellGap + CGFloat(week) * pitch + cellSize / 2
        let cellTop = monthLabelHeight + cellGap + CGFloat(weekday) * pitch
        let above = weekday >= 2
        let x = max(0, min(centerX - bubbleSize.width / 2, totalWidth - bubbleSize.width))
        let y = above ? cellTop - bubbleGap - bubbleSize.height : cellTop + cellSize + bubbleGap
        return (CGPoint(x: x, y: y), above)
    }

    nonisolated static let weekdayNames = ["월", "화", "수", "목", "금", "토", "일"]

    /// 말풍선 첫 줄 "9월 3일 (목)". 날짜 오프셋은 tooltipText 와 같은 식(주 × 7 + 요일)이다.
    nonisolated static func dateText(weekStart: Date, week: Int, weekday: Int) -> String {
        let calendar = TeamWeeklyGoal.kstCalendar
        guard let day = calendar.date(byAdding: .day, value: week * WorkRhythmHeatmap.dayCount + weekday, to: weekStart) else {
            return ""
        }
        let c = calendar.dateComponents([.month, .day], from: day)
        let name = weekdayNames.indices.contains(weekday) ? weekdayNames[weekday] : ""
        return "\(c.month ?? 0)월 \(c.day ?? 0)일 (\(name))"
    }

    /// 칸 접근성 문구 "9월 3일 · 4시간 12분"(v0.2.43 까지는 시스템 툴팁이었다). 날짜는 weekStart 에서 (주 × 7 + 요일)일 뒤의 KST 날짜다 — 이 오프셋이
    /// 하루라도 어긋나면 잔디 전체가 하루씩 밀려 보이는데 픽셀 테스트는 .help 를 못 보므로 순수 함수로 떼어 검증한다.
    /// valueText 는 호출부가 이미 만든 값 문구("근무 없음" / "1.2M 토큰")라 그리드는 데이터 종류를 모른다.
    nonisolated static func tooltipText(weekStart: Date, week: Int, weekday: Int, valueText: String) -> String {
        let calendar = TeamWeeklyGoal.kstCalendar
        guard let day = calendar.date(byAdding: .day, value: week * WorkRhythmHeatmap.dayCount + weekday, to: weekStart) else {
            return valueText
        }
        let c = calendar.dateComponents([.month, .day], from: day)
        return "\(c.month ?? 0)월 \(c.day ?? 0)일 · \(valueText)"
    }

    /// 농도 단계(0…levels). 0 은 기록 없음, levels 는 분모 이상. ceil 이라 1초라도 있으면 1단계 — 옅은 바탕과 구분된다.
    /// 순수 함수라 nonisolated(단위 테스트 대상). 정수 산술로 계산해 부동소수 경계(정확히 분모의 1/4 등)에서 흔들리지 않는다.
    nonisolated static func level(value: Int, denominator: Int, levels: Int) -> Int {
        guard value > 0, levels > 0 else { return 0 }
        guard denominator > 0 else { return levels }
        return min(levels, (value * levels + denominator - 1) / denominator)
    }

    /// 단계별 불투명도. 히트맵(0.20 + 0.80 × 농도)과 같은 사다리를 써서 두 격자의 '진함'이 같은 뜻이 되게 한다.
    nonisolated static func opacity(level: Int, levels: Int) -> Double {
        guard level > 0, levels > 0 else { return 0 }
        return 0.20 + 0.80 * Double(min(level, levels)) / Double(levels)
    }

    /// 칸 색: 0단계는 옅은 fieldFill(빈 칸), 그 외엔 단계 불투명도의 color.
    nonisolated static func color(value: Int, denominator: Int, levels: Int, color: Color) -> Color {
        let step = level(value: value, denominator: denominator, levels: levels)
        guard step > 0 else { return CheckTheme.fieldFill }
        return color.opacity(opacity(level: step, levels: levels))
    }

    /// 열마다 달 라벨(1…12) 또는 nil. 어떤 달의 1일이 그 주에 들어 있으면 그 열이 그 달의 시작 열이다
    /// (일요일이 속한 달이 그 전주 일요일의 달과 다르면 새 달이 시작됐다). 첫 열은 그 앞 주와 비교한다.
    nonisolated static func monthLabels(weekStart: Date, weeks: Int) -> [Int?] {
        let calendar = TeamWeeklyGoal.kstCalendar
        guard weeks > 0 else { return [] }
        func monthOfSunday(week: Int) -> Int? {
            calendar.date(byAdding: .day, value: week * WorkRhythmHeatmap.dayCount + WorkRhythmHeatmap.dayCount - 1, to: weekStart)
                .map { calendar.component(.month, from: $0) }
        }
        var previous = monthOfSunday(week: -1)
        return (0..<weeks).map { week in
            let current = monthOfSunday(week: week)
            defer { previous = current }
            return current != previous ? current : nil
        }
    }
}

/// 잔디 호버 말풍선(v0.2.44): 날짜·요일 한 줄 + 값 한 줄. 패널과 같은 어두운 카드에 밝은 글씨 — 시스템 툴팁의 작은 회색
/// 글씨가 "가독성이 없다"는 지적의 답이다. 크기는 내용에 맞춰 고정(fixedSize)되고 배치는 ContributionGridView.bubbleAnchor 가 한다.
/// 펼친 칸의 한 줄: 시각(09:12 – 12:40)과, 저절로 끝났으면 그 까닭 한 마디.
struct ContributionDetailLine: Equatable {
    let text: String
    var note: String? = nil
}

struct ContributionCellBubble: View {
    let title: String
    let value: String
    var lines: [ContributionDetailLine] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CheckTheme.primaryText)
            Text(value)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(CheckTheme.primaryText)
            if !lines.isEmpty {
                // 구간 목록(B47). 위 두 줄과 얇은 선으로만 가르고, 까닭은 흐린 글로 같은 줄 끝에 둔다.
                Rectangle()
                    .fill(CheckTheme.border)
                    .frame(height: 1)
                    .padding(.vertical, 3)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(spacing: 6) {
                        Text(line.text)
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(CheckTheme.primaryText)
                        if let note = line.note {
                            Text(note)
                                .font(.system(size: 10))
                                .foregroundStyle(CheckTheme.secondaryText)
                        }
                    }
                }
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(CheckTheme.panelElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(CheckTheme.border, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
    }
}

/// 잔디 범례: 옅음 → 진함 단계 칸을 작게 나열한다(캡션 행 오른쪽용, 8pt 칸).
struct ContributionLegendView: View {
    var levels: Int = 4
    var color: Color = CheckTheme.accent

    static let cellSize: CGFloat = 8

    var body: some View {
        HStack(spacing: 3) {
            Text("적게")
                .font(.system(size: 8))
                .foregroundStyle(CheckTheme.secondaryText)
            ForEach(0...max(1, levels), id: \.self) { step in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(step == 0 ? CheckTheme.fieldFill : color.opacity(ContributionGridView.opacity(level: step, levels: levels)))
                    .frame(width: Self.cellSize, height: Self.cellSize)
            }
            Text("많이")
                .font(.system(size: 8))
                .foregroundStyle(CheckTheme.secondaryText)
        }
        .fixedSize()
    }
}

// MARK: - Auth buttons + fields

struct AuthButton: View {
    let title: String
    let icon: String
    var prominent: Bool = false
    let action: () -> Void
    /// 단추 색(2026-12-05 사람 프로필 카드). nil 이면 지금 그림 그대로(초록 채움 · 회색 테두리).
    /// `prominent` + tint → tint 채움 · 흰 글자, `prominent` 아님 + tint → tint 0.16 바탕 · tint 글자 · 테두리 없음.
    var tint: Color? = nil

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            AuthButtonFace(title: title, icon: icon, prominent: prominent, tint: tint)
                .brightness(hovering ? 0.05 : 0)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// `AuthButton` 의 얼굴. 막힌 단추를 **제스처 없는 흐린 라벨**로 그릴 때(사람 프로필 카드의 [콕 찌르기])도 같은 모양을 쓴다.
struct AuthButtonFace: View {
    let title: String
    let icon: String
    var prominent: Bool = false
    var tint: Color? = nil

    var body: some View {
        Label(title, systemImage: icon)
            .font(.caption.weight(.bold))
            .foregroundStyle(prominent ? .white : (tint ?? CheckTheme.primaryText))
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background {
                if prominent, let tint {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(tint)
                } else if prominent {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(CheckTheme.startGradient)
                } else if let tint {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(tint.opacity(0.16))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.06))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// 소속 센터 선택 2칸(v0.3.13). **쓰는 곳은 가입 화면 하나뿐이다.**
///
/// ★ 한때 설정 창도 이 칸을 썼다. 걷어냈다 — 사장님 지시(2026-09-12)로 센터는 가입 때 한 번 고르고
///   그 뒤로는 본인이 못 바꾸며, 서버도 `profiles.center` 에 `grant update` 를 주지 않는다.
///   설정 창에 이 칸을 다시 붙이면 누를 때마다 화면만 바뀌었다가 조용히 원복된다. 붙이지 마라.
///   여기서 고른 값은 `store.signupCenter` → 가입 요청의 `raw_user_meta_data.center` 로 한 번만 간다.
///
/// ## 왜 '미선택'이 그려질 수 있어야 하는가
/// `selection` 이 nil 이면 **어느 칸도 채워지지 않는다.** 그게 가입 화면의 기본값이다(안 고르면 가입
/// 버튼이 막히고 Enter 도 이유를 말하며 막는다). '서울'을 미리 칠해 두면 부산 연수생이 아무것도 안 하고
/// 서울로 잡힌다 — 이 컨트롤이 존재하는 이유의 정반대다.
///
/// ## 순위와 무관하다
/// 고른 값은 **표시**에만 쓰인다. 순위판·리그·콕찌르기·미니게임은 센터와 무관하게 전원 통합이다.
struct CenterChoiceCells: View {
    /// 지금 골라진 **서버값**(`"seoul"`/`"busan"`). nil 이면 미선택 — 어느 칸도 채우지 않는다.
    var selection: String?
    /// 누른 칸의 **서버값**을 돌려준다. 화면 글자를 되돌리지 않는 이유: 받는 쪽(스토어·서버)이 쓰는 어휘가 서버값이다.
    let onChoose: (String) -> Void

    /// 가입 폼의 다른 칸(CredentialField)과 같은 키. 두 칸은 가로를 반씩 꽉 채운다.
    private static let cellHeight: CGFloat = 34

    var body: some View {
        HStack(spacing: 8) {
            ForEach(CenterLabel.allServerValues, id: \.self) { value in
                cell(value)
            }
        }
    }

    @ViewBuilder
    private func cell(_ value: String) -> some View {
        let isSelected = selection == value
        Button {
            onChoose(value)
        } label: {
            Text(CenterLabel.display(value) ?? value)
                .font(.caption.weight(.bold))
                // 고른 칸만 흰 글자 — 배경이 그라디언트라 대비가 유지된다.
                .foregroundStyle(isSelected ? .white : CheckTheme.primaryText)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .frame(height: Self.cellHeight)
                .background {
                    if isSelected {
                        // 저장 버튼·스위치와 **같은** 그라디언트 = 이 앱에서 색이 곧 '정해졌다'의 신호다.
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(CheckTheme.gaugeGradient)
                    } else {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(CheckTheme.fieldFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(CheckTheme.border, lineWidth: 1)
                            )
                    }
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        // ★ 여기 있던 '흐리게 + 못 누름'(`.disabled` / `.opacity`)은 **일부러 없앴다.** 그건 설정 창이
        //   서버값을 기다리는 동안을 위한 것이었는데, 설정 창의 센터 변경 UI 는 사장님 지시로 걷어냈다
        //   (2026-09-12). 가입 폼에는 기다릴 서버값이 없다 — 여기서는 두 칸이 항상 눌린다.
        .accessibilityLabel(CenterLabel.display(value) ?? value)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

struct CredentialField: View {
    let title: String
    let icon: String
    @Binding var text: String
    var isSecure = false
    /// true면 포커스 시 영어 자판으로 자동 전환하고, 비-ASCII 입력을 걸러 낸 뒤 안내를 띄운다.
    var enforcesASCII = false
    /// 공백 허용 여부. 비밀번호는 허용, 이메일은 차단한다. `enforcesASCII`일 때만 의미가 있다.
    var allowsSpace = true
    /// true면 입력값을 대문자로 정규화해 표시한다(팀 코드 필드용). ASCII 필터와 함께 쓸 수 있다.
    var uppercases = false
    /// 외부(패널) 포커스 상태. Enter-키 체이닝을 위해 부모가 소유하고 각 필드가 자기 케이스로 바인딩한다.
    /// nil이면 내부 isFocused만 쓰는 독립 필드(단위 테스트 등)로 동작한다.
    var focus: FocusState<AuthFocusField?>.Binding?
    /// 이 필드가 대응하는 포커스 케이스. `focus`와 함께 주어져야 체이닝이 활성화된다.
    var fieldIdentifier: AuthFocusField?
    /// 리턴 키 라벨. 다음 필드로 넘기는 필드는 `.next`, 제출 필드는 `.go`.
    var submitLabel: SubmitLabel = .return
    /// Enter(제출) 시 실행할 동작 — 다음 필드로의 포커스 이동 또는 로그인/가입 제출.
    var onSubmit: (() -> Void)?

    @FocusState private var isFocused: Bool
    @State private var showWarning: Bool
    @State private var warningTask: Task<Void, Never>?
    /// 비밀번호를 쓰는 동안 뜨는 암호 상자를 치운다. 비밀번호가 아닌 칸에서는 아무 일도 하지 않는다.
    @State private var suggestionBox = PasswordSuggestionBox()

    init(
        title: String,
        icon: String,
        text: Binding<String>,
        isSecure: Bool = false,
        enforcesASCII: Bool = false,
        allowsSpace: Bool = true,
        uppercases: Bool = false,
        warnsInitially: Bool = false,
        focus: FocusState<AuthFocusField?>.Binding? = nil,
        fieldIdentifier: AuthFocusField? = nil,
        submitLabel: SubmitLabel = .return,
        onSubmit: (() -> Void)? = nil
    ) {
        self.title = title
        self.icon = icon
        self._text = text
        self.isSecure = isSecure
        self.enforcesASCII = enforcesASCII
        self.allowsSpace = allowsSpace
        self.uppercases = uppercases
        // warnsInitially는 렌더 스냅샷 등 미리보기에서 안내가 켜진 상태를 재현하기 위한 시드값이다.
        self._showWarning = State(initialValue: warnsInitially)
        self.focus = focus
        self.fieldIdentifier = fieldIdentifier
        self.submitLabel = submitLabel
        self.onSubmit = onSubmit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(width: 16)
                ZStack(alignment: .leading) {
                    // 플레이스홀더는 비었을 때만 깔고, 히트테스트 대상에서 제외한다.
                    if text.isEmpty {
                        Text(title)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .allowsHitTesting(false)
                    }
                    styledField
                }
            }
            .font(.subheadline)
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(CheckTheme.fieldFill)
                    // 안내가 떠 있는 동안엔 테두리를 danger로 물들여 레이아웃 밀림 없이도 상태를 알린다.
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(showWarning ? CheckTheme.danger : CheckTheme.border, lineWidth: 1))
            )
            if enforcesASCII {
                // 안내 캡션은 항상 자리를 차지하고 보임/숨김만 opacity로 토글한다 — 등장/소멸로 인한
                // 높이 변화(창 튐)를 원천 제거한다. ASCII 필드(이메일·비밀번호)만 슬롯을 확보한다.
                Text("영어 문자만 입력할 수 있어요")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(CheckTheme.danger)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .opacity(showWarning ? 1 : 0)
                    .accessibilityHidden(!showWarning)
                    .accessibilityLabel("영어 문자만 입력할 수 있어요")
            }
        }
        .onChange(of: isFocused) { _, focused in
            // 외부 포커스를 안 쓰는 독립 필드 경로: 포커스를 얻는 순간 영어 자판으로 전환한다.
            guard focused, enforcesASCII else { return }
            EnglishInputSource.activate()
        }
        .onChange(of: focus?.wrappedValue) { _, newValue in
            // 외부 포커스 체이닝 경로: 이 필드로 포커스가 옮겨 오면 영어 자판으로 전환한다.
            guard let fieldIdentifier, newValue == fieldIdentifier, enforcesASCII else { return }
            EnglishInputSource.activate()
        }
        .onChange(of: text) { _, newValue in
            guard enforcesASCII || uppercases else { return }
            var cleaned = newValue
            var asciiRemoved = false
            if enforcesASCII {
                let filtered = ASCIIInputFilter.filtered(cleaned, allowsSpace: allowsSpace)
                asciiRemoved = filtered != cleaned
                cleaned = filtered
            }
            if uppercases {
                cleaned = cleaned.uppercased()
            }
            // cleaned == newValue면 대입을 건너뛰어 IME 조합 중간 상태에서의 무한루프를 막는다.
            if cleaned != newValue {
                text = cleaned
            }
            // 안내는 ASCII 필터가 실제로 문자를 제거했을 때만 띄운다(대문자화는 안내 대상이 아님).
            if asciiRemoved {
                triggerWarning()
            }
        }
        .onDisappear {
            warningTask?.cancel()
            suggestionBox.isTyping = false
        }
        .onAppear { suggestionBox.isTyping = isTypingSecret }   // 닫았다 다시 열면 값이 그대로라 아래 줄이 안 불릴 수 있다
        .onChange(of: isTypingSecret, initial: true) { _, typing in suggestionBox.isTyping = typing }
        .onChange(of: text, initial: true) { _, new in if isSecure { suggestionBox.length = new.count } }
    }

    // 안내 캡션을 띄우고 약 2.5초 뒤 자동으로 감춘다. 연속 트리거 시 이전 타이머를 리셋한다.
    private func triggerWarning() {
        warningTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            showWarning = true
        }
        warningTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                showWarning = false
            }
        }
    }

    // 공통 스타일 + 제출/포커스 배선을 얹은 실제 입력 필드.
    // 외부 포커스가 주어지면 자기 케이스로 바인딩(체이닝), 없으면 내부 isFocused로 동작한다.
    @ViewBuilder
    private var styledField: some View {
        let base = field
            .textFieldStyle(.plain)
            .foregroundStyle(CheckTheme.primaryText)
            .tint(CheckTheme.accent)
            .accessibilityLabel(title)
            .submitLabel(submitLabel)
            // Enter 도 **조합을 먼저 확정**하고 넘긴다(`FeedbackReplySend` — 제보 답장 칸과 같은 문). 별명 칸에서
            // Enter 로 다음 칸으로 넘어가거나 제출할 때 조합 중이던 마지막 음절이 바인딩에 없는 채로 읽히지 않게.
            .onSubmit {
                if isSecure, NSApp.currentEvent.map({ $0.type == .keyDown && $0.isARepeat }) == true { return }   // 누른 채로 두어도 한 번만
                FeedbackReplySend.commitThenSend(slot: .authForm) { onSubmit?() }
            }
        if let focus, let fieldIdentifier {
            base.focused(focus, equals: fieldIdentifier)
        } else {
            base.focused($isFocused)
        }
    }

    /// 비밀번호 칸에 커서가 있는가(바깥 포커스를 쓰는 칸 · 혼자 서는 칸).
    private var isTypingSecret: Bool {
        guard isSecure else { return false }
        guard let focus, let fieldIdentifier else { return isFocused }
        return focus.wrappedValue == fieldIdentifier
    }

    @ViewBuilder
    private var field: some View {
        // 플레이스홀더는 위 Text 오버레이가 담당하므로 라벨은 비운다.
        if isSecure {
            SecureField("", text: $text)
                .background(PasswordSuggestionAnchor(box: suggestionBox).frame(width: 0, height: 0))
        } else {
            // 이 칸이 선 창을 조합 확정 문에 알려 준다. 별명·팀 이름은 한글이라, 조합 중인 마지막 음절이
            // 바인딩에 올라오기 전에 [가입]·[팀 만들고 시작하기]가 눌리면 그 음절이 빠진다(v0.3.14 답장 칸과
            // 같은 결함 — 측정과 근거는 `FeedbackReplySend`). 비밀번호(SecureField)는 조합이 없어 안 붙인다.
            TextField("", text: $text)
                .background(FeedbackReplyWindowAnchor(slot: .authForm).frame(width: 0, height: 0))
        }
    }
}

// MARK: - Team code preview slot (signup / teamless)

/// 팀 코드 필드 아래 고정 높이 슬롯. 코드 미리보기 결과를 한 줄로 보여 준다.
/// - 성공(joinPreview 있음): 그린 "✓ 팀 브라보 · 3명 · 주 60시간"
/// - 실패/안내(joinPreviewMessage 있음): danger 문구
/// - 미확인(둘 다 없음): 비어 있지만 높이는 항상 확보해 입력 중 점프를 없앤다.
struct TeamCodePreviewSlot: View {
    let preview: TeamJoinPreview?
    let message: String

    var body: some View {
        HStack(spacing: 6) {
            if let preview {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text("팀 \(preview.name) · \(preview.memberCount)명 · 주 \(preview.weeklyGoalHours)시간")
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            } else if !message.isEmpty {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(message)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(preview != nil ? CheckTheme.working : CheckTheme.danger)
        // 결과 유무와 무관하게 슬롯 높이를 고정해 코드 입력 중 카드 높이가 튀지 않게 한다.
        .frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
    }
}

// MARK: - Team code field (signup / teamless)

/// 팀 코드 입력 필드 + 미리보기 슬롯 묶음. CredentialField(대문자·ASCII) + TeamCodePreviewSlot.
/// 입력이 바뀌면 ~0.5초 디바운스 후 onDebouncedChange 로 미리보기 갱신을 요청한다(디바운스는 UI 몫).
struct TeamCodeField: View {
    @Binding var code: String
    let preview: TeamJoinPreview?
    let message: String
    /// 디바운스가 끝난 뒤 호출된다(store.previewTeamCode() 배선용).
    var onDebouncedChange: () -> Void = {}

    @State private var debounceTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CredentialField(
                title: "팀 코드",
                icon: "key.fill",
                text: $code,
                enforcesASCII: true,
                allowsSpace: false,
                uppercases: true
            )
            TeamCodePreviewSlot(preview: preview, message: message)
        }
        .onChange(of: code) { _, _ in
            debounceTask?.cancel()
            debounceTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.5))
                guard !Task.isCancelled else { return }
                onDebouncedChange()
            }
        }
        .onDisappear { debounceTask?.cancel() }
    }
}

// MARK: - Weekly goal stepper (create team)

/// 팀 만들기 폼의 주간 목표 스테퍼. 필드 톤 + 순수 SwiftUI -/+ 버튼(ImageRenderer 렌더 가능).
/// 범위 1~168시간, "N시간" 표기.
struct WeeklyGoalStepper: View {
    @Binding var hours: Int
    /// 편집 칸 이름. 맥 셋째 판(인계 §4-3-4): 그룹 목표면 '그룹원 모두의 주간 목표'(줄을 더하지 않고 이름으로 말한다).
    var title: String = "주간 목표"
    let range: ClosedRange<Int> = 1...168

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "target")
                .font(.system(size: 12))
                .foregroundStyle(CheckTheme.secondaryText)
                .frame(width: 16)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 6)
            Text("\(hours)시간")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .monospacedDigit()
            HStack(spacing: 0) {
                stepButton(icon: "minus", enabled: hours > range.lowerBound) {
                    hours = max(range.lowerBound, hours - 1)
                }
                Rectangle()
                    .fill(CheckTheme.border)
                    .frame(width: 1, height: 18)
                stepButton(icon: "plus", enabled: hours < range.upperBound) {
                    hours = min(range.upperBound, hours + 1)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.white.opacity(0.06))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(CheckTheme.border, lineWidth: 1))
            )
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(CheckTheme.fieldFill)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
        )
    }

    private func stepButton(icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(enabled ? CheckTheme.primaryText : CheckTheme.secondaryText.opacity(0.4))
                .frame(width: 28, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

// MARK: - Created-team invite code share card

/// 팀 생성 직후 참여코드 공유 카드. 큰 모노스페이스 코드 + [복사] + 안내 + [확인].
/// 로그인/무소속 패널이 createdTeamCode 존재 시 폼 대신 이 카드를 보여 준다.
struct CreatedTeamCodeCard: View {
    let code: String
    var onConfirm: () -> Void = {}

    @State private var copied = false

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                Image(systemName: "party.popper.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(CheckTheme.working)
                Text("팀이 만들어졌어요")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
            }
            Text(code)
                .font(.system(size: 30, weight: .heavy, design: .monospaced))
                .foregroundStyle(CheckTheme.primaryText)
                .tracking(4)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(CheckTheme.fieldFill)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(CheckTheme.border, lineWidth: 1))
                )
            Text("팀원에게 이 코드를 전달하세요")
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
            HStack(spacing: 8) {
                Button {
                    CheckPasteboard.copy(code)
                    copied = true
                } label: {
                    Label(copied ? "복사됨" : "복사", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.white.opacity(0.06))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                AuthButton(title: "확인", icon: "checkmark.circle.fill", prominent: true, action: onConfirm)
            }
        }
    }
}

// MARK: - Owner invite code reveal (team card header)

/// 팀 카드 헤더에서 키 버튼을 눌렀을 때 인라인으로 펼쳐지는 참여코드 행.
/// 모노스페이스 코드 + [복사] 버튼. 상단 앵커 원칙상 헤더 아래로만 자란다.
struct InviteCodeInlineRow: View {
    let code: String
    /// 코드 앞 이름. 지금 화면은 "참여코드" 그대로이고, 그룹 화면(DV-09)은 "초대 코드"를 넘긴다.
    var label: String = "참여코드"
    /// 그룹 초대 링크(서버가 지은 주소). 있으면 [링크 복사]가 오른쪽 큰 단추, 코드 복사는 코드 옆 작은 ⧉ 단추
    /// (맥 셋째 판 §3 p4 — 홈 🔑 줄. 설명 글은 더하지 않는다). nil 이면 지금 그대로 코드 [복사] 하나.
    var link: String? = nil

    @State private var copied = false
    @State private var linkCopied = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "key.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CheckTheme.accent)
            Text(label)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize()
            Text(code)
                .font(.system(.subheadline, design: .monospaced).weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .tracking(2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let link {
                Button {
                    CheckPasteboard.copy(code)
                    copied = true
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CheckTheme.accent)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .checkTooltip(copied ? "복사됨" : "\(label) 복사")
                .accessibilityLabel("\(label) 복사")
                Spacer(minLength: 6)
                InviteLinkCopyButton(link: link, copied: $linkCopied)
            } else {
                Spacer(minLength: 6)
                Button {
                    CheckPasteboard.copy(code)
                    copied = true
                } label: {
                    Label(copied ? "복사됨" : "복사", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(CheckTheme.accent)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Capsule().fill(CheckTheme.accent.opacity(0.16)))
                        .fixedSize()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(InviteInlineBoxBackground())
    }
}

/// 🔑 줄 · 혼자인 그룹 줄의 [🔗 링크 복사] 큰 단추(같은 모양 — 맥 셋째 판 §3 p4 · §4-3-3 4).
struct InviteLinkCopyButton: View {
    let link: String
    @Binding var copied: Bool

    var body: some View {
        Button {
            CheckPasteboard.copy(link)
            copied = true
        } label: {
            Label(copied ? "복사됨" : "링크 복사", systemImage: copied ? "checkmark" : "link")
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(CheckTheme.accent.opacity(0.16)))
                .fixedSize()
        }
        .buttonStyle(.plain)
        .checkTooltip(link)
    }
}

/// 초대 줄 상자 바탕(파랑 10% · 테 35% · 모서리 9) — 🔑 줄과 혼자인 그룹 줄이 같이 쓴다.
struct InviteInlineBoxBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 9)
            .fill(CheckTheme.accent.opacity(0.10))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1))
    }
}

/// 그룹을 만든 직후 나 혼자인 그룹 — 내 줄 아래 한 줄 '아직 나 혼자예요 [링크 복사]'(맥 셋째 판 §4-3-3 4).
/// 둘째 판의 '초대 링크를 보내 보세요'는 단추와 같은 말이라 뺐다.
struct GroupSoloInviteRow: View {
    let link: String

    static let text = "아직 나 혼자예요"

    @State private var copied = false

    var body: some View {
        HStack(spacing: 8) {
            Text(Self.text)
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
            Spacer(minLength: 6)
            InviteLinkCopyButton(link: link, copied: $copied)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(InviteInlineBoxBackground())
    }
}

// MARK: - Pasteboard helper

/// NSPasteboard 복사 래퍼. 참여코드 공유(복사 버튼)·말풍선 [복사]에 쓴다. **서식 없는 글자 하나만** 쓴다.
enum CheckPasteboard {
    static func copy(_ string: String) {
        copy(string, to: .general)
    }

    /// 판을 고르는 갈래 — 시험이 이름 붙인 별도 판을 준다(사용자의 붙여넣기판을 덮지 않게). 앱은 위 `.general` 갈래다.
    static func copy(_ string: String, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
    }
}

// MARK: - Brand header (login)

struct BrandHeader: View {
    // 부제는 화면(로그인/가입)에 따라 달라진다. 기본값은 로그인 화면 문구.
    var subtitle: String = "팀 근무 타이머"

    var body: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(CheckTheme.startGradient)
                    .frame(width: 38, height: 38)
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .black))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("aing-check")
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Auth mode switch link

/// 로그인 ↔ 가입 화면을 전환하는 텍스트 링크 버튼.
/// 안내 문구는 secondary, 실제 링크 단어는 accent + hover 시 밑줄/밝기로 버튼임을 드러낸다.
struct AuthLinkButton: View {
    let prompt: String
    let action: String
    let perform: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: perform) {
            HStack(spacing: 5) {
                // 안내 문구가 비어 있으면(예: "코드로 참여하기" 단독) 링크 단어만 보인다.
                if !prompt.isEmpty {
                    Text(prompt)
                        .foregroundStyle(CheckTheme.secondaryText)
                }
                Text(action)
                    .foregroundStyle(CheckTheme.accent)
                    .underline(hovering)
                    .brightness(hovering ? 0.12 : 0)
            }
            .font(.caption.weight(.medium))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Footer utility bar pieces

/// 찌르기 **수신 채널**(초인종 리얼타임)이 죽었다는 사실을 화면에 띄울지 결정하는 **유일한 판정**.
///
/// 순수 함수인 것이 요점이다: 세 표면(푸터 점·메인 메뉴 찌르기 아이콘·콕찌르기 안내줄)이 이 한 함수를
/// 부르므로, 한 곳만 고쳐 세 얼굴이 서로 다른 말을 하는 일이 원리적으로 없다("게이트는 짝으로 있다").
///
/// ★ **출시 기본값 `.idle(.disabled)` 에서는 절대 뜨지 않는다.** 리얼타임을 빼고 배포하는 경우
///   (사장님 확정 2) 전 사용자가 이 상태이고, 그때 경고가 뜨면 38명 전원이 멀쩡한 폴링을 두고
///   "찌르기가 고장났다"고 읽는다. 이 한 줄이 이 릴리스에서 가장 위험한 자리다.
///
/// ★ **연결 시도 중(`.connecting`)에는 뜨지 않는다.** 앱을 막 켠 사람에게 경고부터 던지지 않는다.
///
/// ★ **재연결 중에는 유예(45초) 안에서는 뜨지 않는다.** 맥 뚜껑을 닫았다 열면 소켓은 반드시 끊기고,
///   그때마다 경고가 뜨면 경고는 곧 배경이 되어 진짜 고장을 가린다. 유예를 **넘긴** 재연결은
///   실패가 확정된 것과 같다 — 3분째 재시도 중인 사람은 실제로 찌르기를 못 받고 있고,
///   "아직 재연결 중"은 그 사실을 가리는 변명일 뿐이다. 기준은 시도 **횟수**가 아니라
///   `Backoff.failingSince` 이후 경과 시간 하나다(백오프가 1·2·4초라 3회는 7초 만에 채워지는데,
///   절전 해제 직후 네트워크가 아직 안 올라온 그 7초가 정확히 오탐 구간이다).
enum PokeConnectionNotice {
    /// 실패가 이만큼 이어지면 확정으로 본다. **RealtimeLinkConstants 의 단일 출처를 그대로 쓴다** —
    /// 여기 45 를 리터럴로 베끼면 링이 임계를 바꾼 날 화면만 옛 시간을 본다.
    static var graceSeconds: TimeInterval { RealtimeLinkConstants.failedAfterSeconds }

    /// 콕찌르기 패널 안내줄(넓다 — 2줄까지 허용). 사용자가 갈 곳을 정확히 하나 가리킨다(푸터 새로고침).
    static let panelText = "찌르기 연결이 끊겼어요 — 새로고침을 눌러 보세요"
    /// 푸터 한 줄(짧게). caption2 8자 ≈ 80pt ≤ FooterWidthBudget 문구 예산.
    static let footerText = "찌르기 연결 끊김"
    /// 메인 메뉴 찌르기 아이콘의 툴팁. **높이 0pt 로 얹는 유일한 표면**이라 문구는 여기 하나뿐이다.
    static let iconHelp = "콕 찌르기 (수신 연결이 끊겼어요)"

    static func shouldWarn(state: RealtimeState, now: Date) -> Bool {
        switch state {
        case .idle, .connecting, .subscribed:
            return false
        case .failed:
            return true
        case .reconnecting(let backoff):
            return now.timeIntervalSince(backoff.failingSince) >= graceSeconds
        }
    }
}

struct SyncStatusView: View {
    let message: String
    /// 찌르기 수신 연결이 끊겼는가(PokeConnectionNotice.shouldWarn 의 결과). true 면 점이 danger 로 바뀌고,
    /// **동기화 문구가 정상일 때만** 문구를 이 사실로 교체한다 — 로그인/동기화 실패가 더 급하고,
    /// 그때 찌르기가 안 오는 건 원인이 아니라 결과다.
    ///
    /// 점은 화이트리스트와 무관하게 danger 로 바꾼다: 문구 자리를 다른 고장에 내준 상태에서도
    /// 신호 하나는 남아야 하고, 그 하나가 없으면 이 표면은 "가장 흔한 날에만 보이는 경고"가 된다.
    var pokeDisconnected: Bool = false
    /// 근무 시작 · 종료가 아직 서버에 안 닿았는가(맥 셋째 판 — 시간 위 '동기화 대기'가 이 줄로 왔다).
    var pendingSync: Bool = false

    /// 맥 셋째 판(인계 §4-3-1 8): **잘 될 때는 아무것도 없다**(점도 글도). 문제가 있을 때만 점 + 글 — 판정은 `FooterStatusRule` 한 곳.
    private var line: FooterStatusRule.Line? {
        FooterStatusRule.line(message: message, pendingSync: pendingSync, pokeDisconnected: pokeDisconnected)
    }

    var body: some View {
        if let line {
            lineView(text: line.text, dotColor: line.tone == .danger ? CheckTheme.danger : CheckTheme.pending)
        }
    }

    private func lineView(text: String, dotColor: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 7, height: 7)
                .shadow(color: dotColor.opacity(0.5), radius: 3)
            Text(text)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
                // 말줄임 전에 먼저 줄여 본다 — 잘리면 "자리 비움으로 자동…"처럼 핵심어('근무종료됨')가
                // 사라져 무슨 일이 일어났는지 알 수 없다. 배율 상한은 FooterWidthBudget 이 지킨다.
                .minimumScaleFactor(0.7)
                .allowsTightening(true)
        }
    }
}

struct IconButton: View {
    let icon: String
    let help: String
    var tint: Color = CheckTheme.secondaryText
    /// false 면 흐리게 그리고 눌리지 않는다(예: 토큰 순위판에서 현재 월보다 미래로는 갈 수 없음).
    /// 자리를 유지한 채 비활성만 표시해, 버튼이 사라졌다 나타나며 헤더가 흔들리는 일을 막는다.
    var enabled: Bool = true
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hovering ? CheckTheme.primaryText : tint)
                .frame(width: 27, height: 27)
                .background(
                    Circle().fill(Color.white.opacity(hovering ? 0.14 : 0.06))
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering = enabled && $0 }
        .opacity(enabled ? 1 : 0.32)
        .disabled(!enabled)
        // 0.4.9 B11: 그림뿐인 단추라 화면 읽기가 이름을 몰랐다(그림 이름을 읽거나 '단추'만) — 말풍선 글을 이름으로 싣는다.
        // 같은 글을 도움말로 또 싣지 않는다(두 번 읽힘). 비활성이어도 이름은 읽힌다(흐림은 시스템이 덧붙인다).
        .accessibilityLabel(Text(Self.accessibilityName(for: help)))
        .checkTooltip(help, announcesHint: false)
    }

    /// 화면 읽기 이름 — 말풍선 글에서 단축키 표기(⌘R · (⌥⌘W) 등)를 뺀 말.
    nonisolated static func accessibilityName(for help: String) -> String {
        let shortcut = #"\s*[(\[]?[⌘⌥⌃⇧]+[^\s)\]]*[)\]]?"#
        let stripped = help.replacingOccurrences(of: shortcut, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? help : stripped
    }
}

// MARK: - Shared bits

struct PanelDivider: View {
    var body: some View {
        Rectangle()
            .fill(CheckTheme.border)
            .frame(height: 1)
    }
}

extension View {
    func panelStyle() -> some View {
        background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.panel)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(CheckTheme.border, lineWidth: 1)
                )
        )
    }

    /// 메인 화면 **본문 카드**(팝오버 디스패치가 고르는 화면 하나 — 팀 · 순위판 · 토큰판 · 콕찌르기 · 울트라 · 미션 · 내 기록 ·
    /// 상점 · 캐릭터 · 제보 · 1:1 대화)의 크롬(v0.3.56). `panelStyle()` 과 같은 카드이되, **레일이 창 높이를 정하는 화면**에서
    /// 남는 세로 자리를 카드가 받아 바탕이 푸터 바로 위(본문 열 간격 10pt)까지 닿는다 — 한 장의 페이지로 읽힌다.
    ///
    /// 왜: 레일이 [미션] 칸으로 여덟 칸(432pt)이 되면서 본문이 그보다 짧은 화면이 생겼다. 처음엔 푸터만 바닥에 붙였더니 남는
    /// 자리가 **카드와 푸터 사이**에 빈 띠로 남아, 짧은 카드 하나가 큰 빈자리 위에 떠 보였다(검토 실측: 울트라 99pt · 미션
    /// 불러오는 중 115pt · 1인 홈 60pt · 빈 순위판 114pt). 카드가 그 자리를 받으면 푸터는 저절로 바닥(레일 [설정]과 같은 줄)에 선다.
    ///
    /// **창 높이는 1pt 도 안 바꾼다.** 이 틀의 이상(ideal) 높이는 내용 그대로라 팝오버 크기(= 이상 높이)는 예전과 같고, 본문이
    /// 레일보다 긴 화면은 제안 높이 = 자연 높이라 아무 일도 없다. 그래서 `FeedbackEmptyPanel` 주석의 "카드를 늘리면 팝오버가
    /// 길어진다"(이상 높이를 키우는 이야기)와 부딪히지 않는다.
    /// ⚠️ 이 카드 **안쪽**에 세로로 유연한 뷰(맨 `Spacer()` · 높이 틀 없는 `ScrollView` · `maxHeight: .infinity`)를 두면 남는 자리를
    ///   그 뷰가 먹어 내용이 아래로 퍼진다. 지금 본문 카드의 목록은 전부 고정 높이(`listContentHeight` · `.frame(height:)`)라
    ///   내용은 위에 붙어 서고 바탕만 늘어난다. ⚠️ 본문 열에 이 수식어를 쓰는 형제가 **둘** 서면 남는 자리를 나눠 가져 그 사이에
    ///   다시 빈 띠가 생긴다 — 디스패치가 한 번에 하나만 고르는 이유와 같다(푸터에 `maxHeight: .infinity` 를 다시 걸지 마라).
    func pagePanelStyle() -> some View {
        frame(maxHeight: .infinity, alignment: .top)
            .panelStyle()
    }
}

// MARK: - 근무 리듬 주 넘기기(2026-11-06)

/// 근무 리듬 칸 머리 오른쪽의 ◀ ▶. ◀ = 더 지난 주(offset + 1), ▶ = 이번 주 쪽(offset − 1). 끝이면 흐리게 막는다.
/// 높이는 머리 줄 글자(caption 굵게) 안에 들어가게 16pt — 머리 줄이 커지면 내 기록 본문 높이 예산이 어긋난다.
struct RhythmWeekStepper: View {
    let offset: Int
    let maxOffset: Int
    let onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            arrow("chevron.left", help: "이전 주", enabled: offset < maxOffset) { onChange(offset + 1) }
            arrow("chevron.right", help: "다음 주", enabled: offset > 0) { onChange(offset - 1) }
        }
    }

    private func arrow(_ icon: String, help: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .bold))
                .frame(width: 18, height: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? CheckTheme.primaryText : CheckTheme.secondaryText.opacity(0.35))
        .disabled(!enabled)
        .checkTooltip(help)
        .accessibilityLabel(help)
    }
}
