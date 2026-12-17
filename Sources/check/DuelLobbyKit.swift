// 맥 1:1 대기창 한 모양(0.4.7) — 공용 틀과 부품.
//
// 근거: 대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게"(12-11). 계기 #d_IAVgSRJCrKnU
// "근데 대기창들이 다 왜 제각각이야?". 시안 `.claude/mac-lobby-audit-1211/mock/`(자료 f_4n8cv0Uzx3I2) · 인계
// `HANDOFF-0407-lobby.md` §2~§4. 크기 · 짜임은 폰 시안 부품 값 그대로, **색은 지금 맥 `CheckTheme` 값**이다 — 12-12 결재
// #d_JTV8OcqTqBOn "맥은 지금 파랑 그대로 — 0.4.7 에서 라벤더 바꾸기 빼기"(인계 '12-12 바뀜': 강조 = 파랑 · 면 = panel ·
// 2차 면 = panelElevated · 테 = border · 글 = primaryText / secondaryText · 채운 단추 위 글 = 흰색).
//
// 짜임: 창 콘텐츠 820×600 고정 · 머리 52(가운데 게임 이름 16/600 · 오른쪽 책 단추 = 규칙 시트) · 두 칸(좌우 여백 18 · 칸 사이 18 →
// 칸 하나 383, 폰 화면 폭과 같다). 칸마다 따로 스크롤하고 아래 26 은 흐려지며 끝난다. 왼쪽 칸 = 나(그림 띠 · 받은 신청 · 보낸 신청 · 연습),
// 오른쪽 칸 = 상대(기다리는 방 · 상대 고르기 · 지금 대결 중 · 순위). 없는 칸은 칸째 뺀다 — 이 파일은 부품만 주고, 무엇을 세울지는 게임이 정한다.
//
// 판 화면(대국 · 결과 · 관전)은 이 틀 밖이다 — 판이 시작되면 창이 그 게임 판 크기로 바뀐다(`DuelWindowStage.swift`).
import AppKit
import CheckCore
import SwiftUI

// MARK: - 색(폰 토큰 어두운 판)

/// 대기창 색 — 지금 맥 `CheckTheme` 값(12-12 결재 #d_JTV8OcqTqBOn). 강조색은 아래 `accent` **한 줄**에서 나온다
/// (틴트 · 테 · 내 줄 바탕 · 주 단추 · 고른 칸 글). 근무중 초록 · 위험 빨강 · 루비 분홍 같은 '뜻 색'도 `CheckTheme` 그대로.
/// 흰 투명도 값(fill · pillOn · separator 등)은 면 위에 얹는 무채색이라 맥 값에 짝이 없어 그대로 둔다.
enum DuelLobbyTheme {
    /// 바탕 — 앱 바탕(`CheckTheme.background` 그러데이션 — 팝오버 · 게임 창과 같다).
    static let background = CheckTheme.background
    /// 면: 카드 · 목록 묶음 · 원 단추 바탕(`CheckTheme.panel`).
    static let surface = CheckTheme.panel
    /// 2차 면: 시트 안 묶음 · 확인 카드(`CheckTheme.panelElevated`).
    static let surface2 = CheckTheme.panelElevated
    /// 시트 · 알림 알약 면(`CheckTheme.panelElevated`).
    static let menu = CheckTheme.panelElevated
    /// 트랙 · 꼬리표 · 칩 바탕.
    static let fill = Color.white.opacity(0.08)
    /// 꺼진 단추 바탕.
    static let fill2 = Color.white.opacity(0.06)
    /// 세그먼트 고른 칸.
    static let pillOn = Color.white.opacity(0.12)
    /// 테(면 · 단추 · 칩) — `CheckTheme.border`.
    static let stroke = CheckTheme.border
    /// 면 위 안쪽 하이라이트(위 1pt).
    static let highlight = Color.white.opacity(0.18)
    /// 줄 사이 선.
    static let separator = Color.white.opacity(0.08)
    /// 글 1 — `CheckTheme.primaryText`.
    static let label = CheckTheme.primaryText
    /// 글 2 — `CheckTheme.secondaryText`.
    static let label2 = CheckTheme.secondaryText
    /// 글 3(개수 · 순위 번호 · 꺼진 단추 글) — 맥에는 글 3 이 없어 `secondaryText`(면 위 4.5:1 근처).
    static let label3Text = CheckTheme.secondaryText
    /// 기호 전용(꺾쇠 · 빈 원 · i 기호) — `secondaryText`.
    static let label3 = CheckTheme.secondaryText
    /// 강조 — **대기창 강조색은 이 한 줄이다.** 앱 강조색(`CheckTheme.accent` — 맥 파랑 rgb(0.33, 0.67, 1.0))을 따른다
    /// (결재 #d_JTV8OcqTqBOn "맥은 지금 파랑 그대로" — 맥 안에서는 한 색). 다른 색이 필요해지면 이 줄만 바꾼다.
    /// 대기창 · 시트 코드는 `CheckTheme.accent` 를 직접 쓰지 않고 이 값만 쓴다(그래야 한 줄로 바뀐다 — 시험 `lobbyAccentIsOneToken`).
    static var accent: Color { CheckTheme.accent }
    /// 강조색으로 **채운** 단추 · 칩 위 글 — 지금 맥처럼 흰색(맥 강조색 결재 #d_JTV8OcqTqBOn "맥은 지금 파랑 그대로").
    static let onAccent = Color.white
    /// 옅은 틴트 바탕(틴트 단추 · '나' 칩).
    static var accentTint: Color { accent.opacity(0.14) }
    /// 틴트 테.
    static var accentLine: Color { accent.opacity(0.22) }
    /// 내 줄 바탕.
    static var mineHighlight: Color { accent.opacity(0.07) }
    /// 게임 그림 위 유리 딱지(흐림 없음).
    static let glassChip = Color(red: 30 / 255, green: 32 / 255, blue: 42 / 255).opacity(0.72)
    /// 그림 위 딱지 테.
    static let glassChipStroke = Color.white.opacity(0.14)
    /// 시트 뒤 덮개.
    static let dim = Color(red: 10 / 255, green: 11 / 255, blue: 16 / 255).opacity(0.52)
    /// 위험(기권 · 나가기 확인 · 오류 한 줄).
    static var danger: Color { CheckTheme.danger }
    /// 옅은 빨강 알약.
    static var dangerTint: Color { CheckTheme.danger.opacity(0.12) }
    /// 근무 중 점 · 글(뜻 색 — 그대로).
    static var working: Color { CheckTheme.working }
}

extension Color {
    /// 0xRRGGBB 숫자로 만드는 색(대기창 토큰 전용).
    init(lobbyHex hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

// MARK: - 크기

/// 대기창 크기 · 간격(pt). 시안 `frame.py` · 폰 `s34.css` 값 그대로.
enum DuelLobbyLayout {
    /// 대기창 콘텐츠 크기 — 열두 창 같다. 크기 바꾸기 · 확대 없음.
    static let contentSize = CGSize(width: 820, height: 600)
    /// 창 머리(신호등 · 가운데 이름 · 책 단추).
    static let headerHeight: CGFloat = 52
    /// 좌우 여백.
    static let sidePadding: CGFloat = 18
    /// 두 칸 사이.
    static let columnSpacing: CGFloat = 18
    /// 칸 하나 폭 = (820 − 18×2 − 18) / 2 = 383.
    static var columnWidth: CGFloat { (contentSize.width - sidePadding * 2 - columnSpacing) / 2 }
    /// 칸 높이 = 600 − 52.
    static var columnHeight: CGFloat { contentSize.height - headerHeight }
    /// 칸 아래 흐려지며 끝나는 높이.
    static let fadeHeight: CGFloat = 26
    /// 칸 아래 여백(마지막 카드가 흐림에 묻히지 않게).
    static let columnBottomPadding: CGFloat = 18
    /// 칸 머리: 위 18 · 아래 8.
    static let sectionTop: CGFloat = 18
    static let sectionBottom: CGFloat = 8
    /// 칸 첫 부품 위 여백.
    static let columnTop: CGFloat = 4
    /// 그림 띠.
    static let bandHeight: CGFloat = 132
    static let bandRadius: CGFloat = 24
    /// 카드 반지름.
    static let cardRadius: CGFloat = 20
    /// 사람 줄 높이.
    static let rowHeight: CGFloat = 60
    /// 관전 줄 높이.
    static let watchRowHeight: CGFloat = 64
    /// 순위 줄 높이.
    static let rankRowHeight: CGFloat = 56
    /// 얼굴.
    static let faceSize: CGFloat = 40
    /// 줄 왼쪽 여백 · 얼굴과 글 사이 → 글 시작 = 16 + 40 + 12 = 68(줄 사이 선 들여쓰기).
    static let rowInset: CGFloat = 16
    static let rowGap: CGFloat = 12
    static var rowTextInset: CGFloat { rowInset + faceSize + rowGap }
    /// 작은 단추 높이(줄 오른쪽).
    static let smallButtonHeight: CGFloat = 34
    /// 큰 단추 높이(시트 · 연습 시작).
    static let largeButtonHeight: CGFloat = 44
    /// 시트 폭.
    static let sheetWidth: CGFloat = 420
    /// 알림 알약 높이.
    static let toastHeight: CGFloat = 44
}

// MARK: - 글

/// 대기창 공용 글. 게임마다 따로였던 같은 상태를 같은 글로(§9).
enum DuelLobbyText {
    static let rulesButton = "규칙"
    static let received = "받은 신청"
    static let receivedInvites = "받은 초대"
    static let sent = "보낸 신청"
    static let practice = "연습"
    static let waitingRooms = "기다리는 방"
    static let openTables = "열린 탁자"
    static let opponents = "상대 고르기"
    static let liveMatches = "지금 대결 중"
    static let myRecordHelp = "내 전적"
    static let myRuby = "내 루비"
    static let practiceStart = "연습 시작"
    static let close = "닫기"
    static let cancel = "취소"
    static let accept = "수락"
    static let decline = "거절"
    static let join = "참가"
    static let watch = "관전"
    static let createRoom = "방 만들기"
    static let pickStake = "판돈을 고르세요"
    static let me = "나"
    static let focused = "집중 모드"
    static let updateRequired = "앱 업데이트가 필요해요"
    // 0.4.6 대표 결정(#d_aDb0JFlIefFq '모양은 이대로, 다른 곳은 권장대로 맞추기') — 게임마다 갈리던 글을 열 게임 같은 글로.
    /// 상대 줄 단추 · 판돈 시트 확인 단추(옛 오목 · 체스 · 뒤집기 · 알까기 '도전' — '받은 신청 · 보낸 신청'과 같은 말).
    static let challenge = "신청"
    static func challengeWithStake(_ stake: Int) -> String {
        stake <= 0 ? "\(DuelGroupText.stakeFree) 신청하기" : "\(stake) 걸고 신청하기"
    }
    /// 게임하고 있는 사람(옛 오목 · 마작 '대국 중' · 큐브 '게임 중').
    static let inMatch = "대결 중"
    /// 근무하지 않는 사람(옛 '—' · 큐브 '쉬는 중' · 언덕 · 축구 글 없음 — 시안 글).
    static let notWorking = "근무 안 함"
    /// AI 상대 연습 카드 이름(옛 'AI와 두기' · '로봇과 두기' · '컴퓨터와 연습' · '혼자 연습').
    static let practiceAI = "AI와 연습"
    /// 같은 그룹이라 못 하는 사람이 목록에 하나라도 있을 때 목록 아래 풀이 한 줄(§6 — 뒤집기에만 있던 글을 모든 게임에).
    static var blockedLegend: String { GameBlockText.reversiLobbyLegend }
    /// 같이 못 하는 사람 줄의 상태 글.
    static var blockedStatus: String { GameBlockText.lobbyUserBlocked }

    static func count(people: Int) -> String { "\(people)명" }
    static func count(items: Int) -> String { "\(items)건" }
    static func count(matches: Int) -> String { "\(matches)판" }
    static func challengeTitle(_ name: String) -> String { "\(name)님에게 신청" }
    static func versus(_ a: String, _ b: String) -> String { "\(a) vs \(b)" }

    /// 남은 시간(§9): '48초' · '1분 05초' · 음수는 0초.
    static func remaining(seconds: Int) -> String {
        let s = max(0, seconds)
        if s < 60 { return "\(s)초" }
        return "\(s / 60)분 \(String(format: "%02d", s % 60))초"
    }

    /// 방 게임 남은 시간(§9): '남은 4분 12초'.
    static func remainingLong(seconds: Int) -> String { "남은 \(remaining(seconds: seconds))" }

    /// 흐른 시간(관전 줄): '1분 35초째' · '12분째'(10분부터 분만).
    static func elapsed(seconds: Int) -> String {
        let s = max(0, seconds)
        if s < 60 { return "\(s)초째" }
        if s >= 600 { return "\(s / 60)분째" }
        return "\(s / 60)분 \(String(format: "%02d", s % 60))초째"
    }
}

// MARK: - 창 틀

/// 알림 알약 하나(창 아래 가운데). 게임마다 따로였던 안내 줄을 이것 하나로(§4 알림).
struct DuelLobbyNotice: Equatable {
    enum Kind: Equatable { case info, warning }
    var text: String
    var kind: Kind = .info

    static func info(_ text: String?) -> DuelLobbyNotice? { text.map { DuelLobbyNotice(text: $0, kind: .info) } }
    static func warning(_ text: String?) -> DuelLobbyNotice? { text.map { DuelLobbyNotice(text: $0, kind: .warning) } }
}

/// 대기창 한 장 — 머리 52 + 두 칸(+ 시트 · 알림). 열두 게임이 이것 하나를 쓴다.
///
/// - `scrolls`: 앱은 true(칸마다 따로 스크롤). 렌더 시험은 false — `ImageRenderer` 는 ScrollView 안을 못 그려서 칸을 잘라 그린다.
/// - `drawsWindowDots`: 렌더 시험 그림에만 신호등 세 점을 그린다(앱 창은 시스템이 그린다).
/// - `sheet`: 떠 있는 시트(판돈 · 규칙 · 방 만들기). 있으면 머리 아래가 흐려지고 덮개가 깔린다.
struct DuelLobbyFrame<Left: View, Right: View>: View {
    let title: String
    var onRules: (() -> Void)? = nil
    var notice: DuelLobbyNotice? = nil
    var sheet: AnyView? = nil
    var onDismissSheet: (() -> Void)? = nil
    var scrolls: Bool = true
    var drawsWindowDots: Bool = false
    /// 렌더 시험 전용 — 알림을 사라지게 하는 시계를 돌리지 않는다(앱은 몇 초 뒤 사라진다).
    var noticeStays: Bool = false
    @ViewBuilder let left: () -> Left
    @ViewBuilder let right: () -> Right

    var body: some View {
        ZStack(alignment: .top) {
            DuelLobbyTheme.background
            VStack(spacing: 0) {
                DuelLobbyHeader(title: title, onRules: onRules, drawsWindowDots: drawsWindowDots, isLiveWindow: scrolls)
                HStack(alignment: .top, spacing: DuelLobbyLayout.columnSpacing) {
                    DuelLobbyColumn(scrolls: scrolls, content: left)
                    DuelLobbyColumn(scrolls: scrolls, content: right)
                }
                .padding(.horizontal, DuelLobbyLayout.sidePadding)
                .frame(height: DuelLobbyLayout.columnHeight, alignment: .top)
                .blur(radius: sheet == nil ? 0 : 4)
                .allowsHitTesting(sheet == nil)
            }
            if let sheet {
                VStack(spacing: 0) {
                    Color.clear.frame(height: DuelLobbyLayout.headerHeight)
                    DuelLobbyTheme.dim
                        .contentShape(Rectangle())
                        .onTapGesture { onDismissSheet?() }
                }
                .transition(.opacity)
                sheet
                    .padding(.top, DuelLobbyLayout.headerHeight)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            DuelLobbyToastHost(notice: notice, stays: noticeStays)
        }
        .frame(width: DuelLobbyLayout.contentSize.width, height: DuelLobbyLayout.contentSize.height, alignment: .top)
        .foregroundStyle(DuelLobbyTheme.label)
        .environment(\.colorScheme, .dark)
        .animation(.easeOut(duration: 0.18), value: sheet == nil)
    }
}

/// 창 머리 52 — 가운데 게임 이름(16/600) · 오른쪽 책 단추(유리 원 36 · 기호 18). 왼쪽은 시스템 신호등 자리(비워 둔다).
struct DuelLobbyHeader: View {
    let title: String
    var onRules: (() -> Void)?
    var drawsWindowDots = false
    /// 앱 창 안(true)이면 빈 머리를 잡아 창을 끄는 자리를 깐다. 렌더 시험(false)에서는 깔지 않는다 —
    /// `ImageRenderer` 는 AppKit 뷰를 못 그려 노란 '못 그림' 판을 찍는다.
    var isLiveWindow = true

    var body: some View {
        ZStack {
            // 빈 머리를 잡으면 창이 끌린다(제목 줄을 투명하게 깔아 시스템이 대신 끌지 않는다).
            if isLiveWindow { DuelWindowDragArea() }
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .allowsHitTesting(false)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 0) {
                if drawsWindowDots {
                    HStack(spacing: 8) {
                        Circle().fill(Color(lobbyHex: 0xFF5F57)).frame(width: 12, height: 12)
                        Circle().fill(Color(lobbyHex: 0xFEBC2E)).frame(width: 12, height: 12)
                        Circle().fill(Color(lobbyHex: 0x28C840)).frame(width: 12, height: 12)
                    }
                    .padding(.leading, 14)
                    .accessibilityHidden(true)
                }
                Spacer(minLength: 0)
                if let onRules {
                    DuelLobbyCircleButton(systemImage: "book", accessibilityLabel: DuelLobbyText.rulesButton, action: onRules)
                        .padding(.trailing, 14)
                }
            }
        }
        .frame(height: DuelLobbyLayout.headerHeight)
        .frame(maxWidth: .infinity)
    }
}

/// 유리 원 단추(머리 책 단추).
struct DuelLobbyCircleButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var size: CGFloat = 36
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .frame(width: size, height: size)
                .foregroundStyle(DuelLobbyTheme.label)
                .background(Circle().fill(DuelLobbyTheme.surface))
                .overlay(Circle().stroke(DuelLobbyTheme.stroke, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(DuelLobbyPressStyle())
        .accessibilityLabel(accessibilityLabel)
        .checkTooltip(accessibilityLabel)
    }
}

/// 칸 하나 — 따로 스크롤 · 아래 26 흐려지며 끝남.
struct DuelLobbyColumn<Content: View>: View {
    let scrolls: Bool
    @ViewBuilder let content: () -> Content

    private var stack: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(.top, DuelLobbyLayout.columnTop)
        .padding(.bottom, DuelLobbyLayout.columnBottomPadding + DuelLobbyLayout.fadeHeight)
        .frame(width: DuelLobbyLayout.columnWidth, alignment: .topLeading)
    }

    var body: some View {
        Group {
            if scrolls {
                ScrollView(.vertical) { stack }
                    .scrollIndicators(.never)
            } else {
                stack
                    .frame(height: DuelLobbyLayout.columnHeight, alignment: .top)
                    .clipped()
            }
        }
        .frame(width: DuelLobbyLayout.columnWidth, height: DuelLobbyLayout.columnHeight, alignment: .top)
        .mask(
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: DuelLobbyLayout.fadeHeight)
            }
        )
    }
}

// MARK: - 칸 머리

/// 칸 머리 오른쪽.
enum DuelLobbySectionTrailing {
    case none
    /// 작은 글 12 `label3Text`('2건' · '9명' · '1판' · '승점 = 승 − 패').
    case caption(String)
    /// 글 단추 '+ 방 만들기'(14/600 accent · 기호 16).
    case action(title: String, systemImage: String = "plus", isEnabled: Bool = true, action: () -> Void)
}

/// 칸 머리 — 왼쪽 제목 13/600 `label2` · 오른쪽 작은 글 또는 글 단추. 위 18 · 아래 8.
/// 칸 첫머리에 오면 `isFirst` 로 위 여백을 접는다(칸 위 여백 4 만).
struct DuelLobbySectionHeader: View {
    let title: String
    var trailing: DuelLobbySectionTrailing = .none
    var isFirst = false

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DuelLobbyTheme.label2)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            switch trailing {
            case .none:
                EmptyView()
            case .caption(let text):
                Text(text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label3Text)
                    .monospacedDigit()
                    .lineLimit(1)
            case .action(let title, let systemImage, let isEnabled, let action):
                Button(action: action) {
                    HStack(spacing: 4) {
                        Image(systemName: systemImage).font(.system(size: 13, weight: .semibold))
                        Text(title).font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(isEnabled ? DuelLobbyTheme.accent : DuelLobbyTheme.label3Text)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DuelLobbyPressStyle())
                .disabled(!isEnabled)
            }
        }
        .padding(.horizontal, 4)
        .frame(height: 20)
        .padding(.top, isFirst ? 0 : DuelLobbyLayout.sectionTop)
        .padding(.bottom, DuelLobbyLayout.sectionBottom)
    }
}

// MARK: - 카드 · 줄

/// 카드 — 면 `surface` · 반지름 20 · 테 흰 10% · 위 하이라이트.
struct DuelLobbyCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DuelLobbyCardBackground())
        // 안(내 줄 틴트 · 눌림 바탕)을 카드 모서리로 자른다 — 마지막 줄 틴트가 아래 둥근 모서리 밖으로 네모나게 비치지 않게.
        .clipShape(RoundedRectangle(cornerRadius: DuelLobbyLayout.cardRadius, style: .continuous))
    }
}

/// 카드 바탕(면 · 테 · 위 하이라이트) — 카드가 아닌 자리(시트 안 묶음 등)도 같은 바탕을 쓴다.
struct DuelLobbyCardBackground: View {
    var radius: CGFloat = DuelLobbyLayout.cardRadius
    var fill: Color = DuelLobbyTheme.surface

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(fill)
            .overlay(
                // 안쪽 테(`strokeBorder`) — 가운데 걸친 `stroke` 는 1배 화면에서 두 열에 반 밝기로 번진다(박치기 축구 1배 시험).
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(DuelLobbyTheme.stroke, lineWidth: 1)
            )
            .overlay(alignment: .top) {
                // 위 안쪽 1pt 하이라이트(유리 면의 윗날).
                RoundedRectangle(cornerRadius: radius - 1, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [DuelLobbyTheme.highlight, .clear], startPoint: .top, endPoint: .center),
                        lineWidth: 1
                    )
                    .padding(1)
            }
    }
}

/// 카드 안 줄 목록 — 줄 사이에 가는 선(왼쪽 68 들여)을 넣는다.
struct DuelLobbyList<Data: RandomAccessCollection, ID: Hashable, Row: View>: View {
    let data: Data
    let id: KeyPath<Data.Element, ID>
    var dividerInset: CGFloat = DuelLobbyLayout.rowTextInset
    @ViewBuilder let row: (Data.Element) -> Row

    var body: some View {
        DuelLobbyCard {
            let items = Array(data)
            ForEach(items.indices, id: \.self) { index in
                if index > 0 { DuelLobbyRowDivider(inset: dividerInset) }
                row(items[index])
            }
        }
    }
}

/// 줄 사이 가는 선.
struct DuelLobbyRowDivider: View {
    var inset: CGFloat = DuelLobbyLayout.rowTextInset

    var body: some View {
        Rectangle()
            .fill(DuelLobbyTheme.separator)
            .frame(height: 1)
            .padding(.leading, inset)
    }
}

/// 얼굴 40(사진 → 캐릭터 → 머리글자, `CheckAvatarView`) + 근무 점.
struct DuelLobbyFace: View {
    let name: String
    let userID: String?
    var avatarURL: URL? = nil
    var characterHint: String? = nil
    var size: CGFloat = DuelLobbyLayout.faceSize
    var isWorking = false

    var body: some View {
        CheckAvatarView(name: name, userID: userID, avatarURL: avatarURL, size: size, characterHint: characterHint)
            .frame(width: size, height: size)
            .overlay(alignment: .bottomTrailing) {
                if isWorking {
                    Circle()
                        .fill(DuelLobbyTheme.working)
                        .frame(width: size * 0.3, height: size * 0.3)
                        .overlay(Circle().stroke(DuelLobbyTheme.surface, lineWidth: 2))
                        .offset(x: 1, y: 1)
                        .accessibilityHidden(true)
                }
            }
    }
}

/// 둘째 줄 꼴.
enum DuelLobbyRowLine: Equatable {
    /// 글 13 `label2`.
    case plain(String)
    /// 루비 그림 + 글(판돈 줄 '💎5 · 이기면 +5 · 48초'). `stake` 가 0 이면 그림 없이 글만.
    case ruby(stake: Int, text: String)
    /// 근무 점 + 글(근무 중 — 뜻 색 초록).
    case working(String)
    /// 흐린 글 `label3Text`(못 거는 줄의 까닭 · '이 게임 못 함').
    case muted(String)

    var text: String {
        switch self {
        case .plain(let t), .working(let t), .muted(let t), .ruby(_, let t): t
        }
    }
}

/// 줄 둘째 줄.
struct DuelLobbyRowLineView: View {
    let line: DuelLobbyRowLine
    var fontSize: CGFloat = 13

    var body: some View {
        HStack(spacing: 4) {
            switch line {
            case .ruby(let stake, _) where stake > 0:
                RubyIcon(size: 12)
            case .working:
                Circle().fill(DuelLobbyTheme.working).frame(width: 6, height: 6)
            default:
                EmptyView()
            }
            Text(line.text)
                .font(.system(size: fontSize, weight: .regular))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    private var color: Color {
        switch line {
        case .working: DuelLobbyTheme.working
        case .muted: DuelLobbyTheme.label3Text
        default: DuelLobbyTheme.label2
        }
    }
}

/// 이름 옆 작은 꼬리표('서울' · '나').
struct DuelLobbyTag: View {
    let text: String
    var isMe = false

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(isMe ? DuelLobbyTheme.accent : DuelLobbyTheme.label2)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(Capsule().fill(isMe ? DuelLobbyTheme.accentTint : DuelLobbyTheme.fill))
            .fixedSize()
    }
}

/// 사람 줄 60 — 얼굴 40 · 이름 16/500(+ 꼬리표) · 둘째 줄 13 · 오른쪽 단추.
/// 같이 못 하는 사람 줄(`dimmed`)은 흐림 0.55(`MiniGameLockBadge.lockedOpacity`).
struct DuelLobbyRow<Face: View, Trailing: View>: View {
    var height: CGFloat = DuelLobbyLayout.rowHeight
    let title: String
    var titleWeight: Font.Weight = .medium
    var tag: String? = nil
    var isMe = false
    var line: DuelLobbyRowLine? = nil
    var dimmed = false
    @ViewBuilder let face: () -> Face
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: DuelLobbyLayout.rowGap) {
            face()
                .frame(width: DuelLobbyLayout.faceSize, height: DuelLobbyLayout.faceSize)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 16, weight: titleWeight))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let tag { DuelLobbyTag(text: tag) }
                    if isMe { DuelLobbyTag(text: DuelLobbyText.me, isMe: true) }
                }
                if let line { DuelLobbyRowLineView(line: line) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(height: height)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(dimmed ? MiniGameLockBadge.lockedOpacity : 1)
        .contentShape(Rectangle())
    }
}

/// 받은 신청을 받을 수 없을 때 줄 아래 까닭(자물쇠 14 + 12/500, 왼쪽 68 들여 — §6).
struct DuelLobbyBlockedReasonLine: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DuelLobbyTheme.label3)
                .frame(width: 14, height: 14)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, DuelLobbyLayout.rowTextInset)
        .padding(.trailing, DuelLobbyLayout.rowInset)
        .padding(.top, -4)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 목록 아래 풀이 한 줄(i 15 + 12/500 `label2`) — 같이 못 하는 사람이 하나라도 있을 때 · 연습 · 방 안내.
struct DuelLobbyNoteLine: View {
    let text: String
    var isWarning = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: isWarning ? "exclamationmark.triangle" : "info.circle")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isWarning ? DuelLobbyTheme.danger : DuelLobbyTheme.label3)
                .frame(width: 15, height: 15)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isWarning ? DuelLobbyTheme.danger : DuelLobbyTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 카드 안 빈 글 · 불러오는 중 글(지금 글 그대로 — 게임이 준다).
struct DuelLobbyEmptyRow: View {
    let text: String
    var isLoading = false

    var body: some View {
        HStack(spacing: 8) {
            if isLoading { ProgressView().controlSize(.small) }
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 단추

/// 단추 꼴(§4).
enum DuelLobbyButtonStyleKind {
    /// 주 단추 — 강조색 채움 · 흰 글.
    case primary
    /// 보조 — 면 위 흰 8% · 글 1.
    case secondary
    /// 틴트 — 강조 14% · 강조 글 · 테 22%([도전] · [신청] · [참가] · [초대]).
    case tint
    /// 위험 — 옅은 빨강 알약.
    case danger
}

/// 대기창 단추. 꺼지면 `fill` 바탕 · `label3Text` 500(같은 단추 꺼진 꼴 — 글은 게임 글 그대로).
struct DuelLobbyButton: View {
    let title: String
    var systemImage: String? = nil
    var kind: DuelLobbyButtonStyleKind = .secondary
    /// 작은 단추(줄 오른쪽 34) · 큰 단추(시트 · 연습 시작 44).
    var height: CGFloat = DuelLobbyLayout.smallButtonHeight
    var fillsWidth = false
    var isEnabled = true
    var accessibilityLabel: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: height >= 44 ? 15 : 13, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: height >= 44 ? 15 : 14, weight: isEnabled || kind != .tint ? .semibold : .medium))
                    .lineLimit(1)
                    .monospacedDigit()
            }
            .padding(.horizontal, height >= 44 ? 18 : 13)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .frame(height: height)
            .foregroundStyle(foreground)
            .background(Capsule().fill(background))
            .overlay(Capsule().stroke(borderColor, lineWidth: 1))
            .contentShape(Capsule())
            // 꺼진 주 · 보조 · 위험 단추는 같은 꼴을 흐리게(시안 `.btn.off` 45%) — 꺼진 틴트 단추만 회색 칸으로 바뀐다.
            .opacity(isEnabled || kind == .tint ? 1 : 0.45)
        }
        .buttonStyle(DuelLobbyPressStyle())
        .disabled(!isEnabled)
        .fixedSize(horizontal: !fillsWidth, vertical: false)
        .accessibilityLabel(accessibilityLabel ?? title)
    }

    private var foreground: Color {
        guard isEnabled || kind != .tint else { return DuelLobbyTheme.label3Text }
        switch kind {
        case .primary: return DuelLobbyTheme.onAccent
        case .secondary: return DuelLobbyTheme.label
        case .tint: return DuelLobbyTheme.accent
        case .danger: return DuelLobbyTheme.danger
        }
    }

    private var background: Color {
        guard isEnabled || kind != .tint else { return DuelLobbyTheme.fill }
        switch kind {
        case .primary: return DuelLobbyTheme.accent
        case .secondary: return DuelLobbyTheme.fill
        case .tint: return DuelLobbyTheme.accentTint
        case .danger: return DuelLobbyTheme.dangerTint
        }
    }

    private var borderColor: Color {
        guard isEnabled || kind != .tint else { return .clear }
        switch kind {
        case .tint: return DuelLobbyTheme.accentLine
        case .secondary: return DuelLobbyTheme.stroke
        default: return .clear
        }
    }
}

/// 눌림: 불투명도 75%(폰 `AingButtons` 와 같은 값).
struct DuelLobbyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// 작은 딱지(오른쪽 상태 — '방장' · '참가' · '초대 중' · '초대함').
struct DuelLobbyBadge: View {
    let text: String
    var muted = false

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(muted ? DuelLobbyTheme.label3Text : DuelLobbyTheme.label2)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(DuelLobbyTheme.fill))
            .fixedSize()
    }
}

// MARK: - 그림 띠

/// 게임 칸 그림(폰 번들과 같은 `hub-<게임>.webp` — 원본 `mobile-design-1207/handoff/art/`).
enum DuelLobbyArt: String, CaseIterable {
    case gomoku, chess, reversi, tetris, crossy, alkkagi, rummy, mahjong, yut, tug, hill
    case bumpSoccer = "bump_soccer"
    case tank

    var resourceName: String { "hub-\(rawValue)" }

    /// 번들 그림(한 번 읽어 둔다). 없으면 nil — 띠는 면 색으로 선다.
    @MainActor var image: NSImage? {
        if let cached = Self.cache[self] { return cached }
        guard let url = Bundle.module.url(forResource: resourceName, withExtension: "webp"),
              let image = NSImage(contentsOf: url) else { return nil }
        Self.cache[self] = image
        return image
    }

    @MainActor private static var cache: [DuelLobbyArt: NSImage] = [:]
}

/// 그림 띠 오른쪽 아래 딱지.
enum DuelLobbyBandTrailing: Equatable {
    /// '💎 내 루비'(nil = 아직 모름 → '—').
    case ruby(Int?)
    /// 글만(윷 '루비 없이 하는 게임').
    case text(String)
}

/// ① 게임 그림 띠 — 높이 132 · 반지름 24 · 안쪽 흰 테 10% · 왼쪽 아래 '내 전적' 딱지 · 오른쪽 아래 '내 루비' 딱지.
struct DuelLobbyHeroBand: View {
    let art: DuelLobbyArt
    /// 내 전적(지금 글 — 예: '7승 3패 1무 · 4위'). nil 이면 딱지를 세우지 않는다.
    let record: String?
    var trailing: DuelLobbyBandTrailing? = nil
    var recordHelp: String? = nil

    var body: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { proxy in
                if let image = art.image {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                } else {
                    DuelLobbyTheme.surface2
                }
            }
            HStack(alignment: .bottom) {
                if let record {
                    DuelLobbyGlassChip { Text(record).monospacedDigit() }
                        .checkTooltip(recordHelp ?? DuelLobbyText.myRecordHelp)
                }
                Spacer(minLength: 8)
                switch trailing {
                case .ruby(let balance):
                    DuelLobbyGlassChip {
                        HStack(spacing: 4) {
                            RubyIcon(size: 14)
                            Text(ShopText.balance(balance)).monospacedDigit()
                        }
                    }
                    .checkTooltip(DuelLobbyText.myRuby)
                case .text(let text):
                    DuelLobbyGlassChip { Text(text) }
                case nil:
                    EmptyView()
                }
            }
            .padding(10)
        }
        .frame(height: DuelLobbyLayout.bandHeight)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: DuelLobbyLayout.bandRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DuelLobbyLayout.bandRadius, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

/// 그림 위 유리 딱지(높이 28 · 13/600).
struct DuelLobbyGlassChip<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(DuelLobbyTheme.label)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Capsule().fill(DuelLobbyTheme.glassChip))
            .overlay(Capsule().stroke(DuelLobbyTheme.glassChipStroke, lineWidth: 1))
            .fixedSize()
    }
}

// MARK: - 연습

/// 연습 고르기 칸 하나(이름 15/600 + 설명 11).
struct DuelLobbyChoice: Identifiable, Equatable {
    var id: String { title }
    let title: String
    var detail: String? = nil
}

/// 고르기 칸(높이 58 · 반지름 18 · 고른 칸 이름 accent).
struct DuelLobbyLevelPicker: View {
    let choices: [DuelLobbyChoice]
    @Binding var selection: Int
    var height: CGFloat = 58

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                let isOn = index == selection
                Button { selection = index } label: {
                    VStack(spacing: 1) {
                        Text(choice.title)
                            .font(.system(size: height >= 50 ? 15 : 13, weight: .semibold))
                            .foregroundStyle(isOn ? DuelLobbyTheme.accent : DuelLobbyTheme.label)
                        if let detail = choice.detail, !detail.isEmpty {
                            Text(detail)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(DuelLobbyTheme.label3Text)
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: height >= 50 ? 14 : 999, style: .continuous)
                            .fill(isOn ? DuelLobbyTheme.pillOn : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .frame(height: height)
        .background(
            RoundedRectangle(cornerRadius: height >= 50 ? 18 : 999, style: .continuous)
                .fill(DuelLobbyTheme.fill2)
                .overlay(
                    RoundedRectangle(cornerRadius: height >= 50 ? 18 : 999, style: .continuous)
                        .stroke(DuelLobbyTheme.stroke, lineWidth: 1)
                )
        )
    }
}

/// 작은 고르기(36 — 오목 '흑 · 먼저 둬요 │ 백 · 나중에 둬요').
struct DuelLobbySmallPicker: View {
    let choices: [DuelLobbyChoice]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                let isOn = index == selection
                Button { selection = index } label: {
                    HStack(spacing: 0) {
                        Text(choice.title).font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(isOn ? DuelLobbyTheme.accent : DuelLobbyTheme.label)
                        if let detail = choice.detail, !detail.isEmpty {
                            Text(" · \(detail)").font(.system(size: 12, weight: .medium))
                                .foregroundStyle(DuelLobbyTheme.label2)
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Capsule().fill(isOn ? DuelLobbyTheme.pillOn : .clear))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(height: 36)
        .background(Capsule().fill(DuelLobbyTheme.fill2).overlay(Capsule().stroke(DuelLobbyTheme.stroke, lineWidth: 1)))
    }
}

/// ④ 연습 카드 — 고를 것이 있는 꼴. 줄(얼굴 · 제목 16/600 · 설명 13) + 고르기 칸 + (작은 고르기) + [연습 시작] 44.
struct DuelLobbyPracticeCard<Face: View>: View {
    let title: String
    let line: String
    let levels: [DuelLobbyChoice]
    @Binding var level: Int
    var sides: [DuelLobbyChoice] = []
    var side: Binding<Int>? = nil
    var startTitle: String = DuelLobbyText.practiceStart
    var isStartEnabled = true
    /// 시작 단추 아래 까닭 한 줄(시작할 수 없을 때 — 지금 글).
    var footnote: String? = nil
    @ViewBuilder let face: () -> Face
    let onStart: () -> Void

    var body: some View {
        DuelLobbyCard {
            DuelLobbyRow(title: title, titleWeight: .semibold, line: .plain(line), face: face) { EmptyView() }
            VStack(spacing: 8) {
                DuelLobbyLevelPicker(choices: levels, selection: $level)
                if let side, !sides.isEmpty {
                    DuelLobbySmallPicker(choices: sides, selection: side)
                }
                DuelLobbyButton(title: startTitle, kind: .secondary, height: DuelLobbyLayout.largeButtonHeight,
                                fillsWidth: true, isEnabled: isStartEnabled, action: onStart)
                if let footnote {
                    Text(footnote)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(DuelLobbyTheme.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
    }
}

/// ④ 연습 줄 — 고를 것이 없는 꼴. 줄 하나 + 오른쪽 ›(누르면 지금 연습 시작 흐름).
struct DuelLobbyLinkRow<Face: View>: View {
    let title: String
    let line: String
    var isEnabled = true
    @ViewBuilder let face: () -> Face
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DuelLobbyRow(title: title, titleWeight: .semibold, line: .plain(line), face: face) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DuelLobbyTheme.label3)
            }
        }
        .buttonStyle(DuelLobbyPressStyle())
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.55)
    }
}

/// 연습 줄 얼굴(로봇 · 컴퓨터) — 캐릭터 그림이 없을 때 쓰는 원 기호.
struct DuelLobbySymbolFace: View {
    let systemImage: String
    var size: CGFloat = DuelLobbyLayout.faceSize

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(DuelLobbyTheme.accent)
            .frame(width: size, height: size)
            .background(Circle().fill(DuelLobbyTheme.accentTint))
            .overlay(Circle().stroke(DuelLobbyTheme.accentLine, lineWidth: 1))
    }
}

/// 연습 카드 얼굴 — 시안 m-alkkagi 의 황금 아잉(0.4.6 #d_aDb0JFlIefFq: 칩 기호 · 황금 아잉으로 갈리던 것을 하나로). 기본 아잉은 사진 없는
/// 사람 얼굴로도 쓰여 사람과 헷갈리니 황금 아잉이다. 사람 얼굴과 같은 부품이라 크기 · 테가 같다. 사람이 아니라 사람 id 는 없다.
/// 축구만 판의 연습 상대(살구 아잉 — `BumpSoccerPracticeFace`)를 그대로 쓴다 — 설명 줄이 '살구 아잉과 한 경기'다.
struct DuelLobbyPracticeFace: View {
    var size: CGFloat = DuelLobbyLayout.faceSize

    /// 사람이 아니라 사람 표가 필요 없다 — 이 빌드가 초상을 아는 id 만 든 빈 표. 창 루트의 표를 그대로 쓰면 표가 아직 비었을 때
    /// (로그인 직후 · 창 루트 없이 그리는 시험) 줄 얼굴이 이름 첫 글자 'A' 로 떨어진다.
    private static let directory = AppUserCharacterDirectory(knownIDs: AppUserAvatarArt.knownIDs)

    var body: some View {
        DuelLobbyFace(name: DuelLobbyText.practiceAI, userID: nil, characterHint: CharacterCatalog.goldAingID, size: size)
            .environment(\.appUserCharacters, Self.directory)
            .accessibilityHidden(true)
    }
}

/// 빈 자리 얼굴(점선 원).
struct DuelLobbyEmptySeatFace: View {
    var size: CGFloat = DuelLobbyLayout.faceSize

    var body: some View {
        Circle()
            .strokeBorder(DuelLobbyTheme.label3, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            .frame(width: size, height: size)
    }
}

// MARK: - 관전 · 순위

/// ⑦ 관전 줄 64 — 겹친 얼굴 32 둘 · 'A vs B' 15/600 · 둘째 줄 12 · [관전] sec + 눈 기호.
struct DuelLobbyWatchRow<FaceA: View, FaceB: View>: View {
    let title: String
    let line: DuelLobbyRowLine
    var isWatchEnabled = true
    var watchTitle: String = DuelLobbyText.watch
    @ViewBuilder let faceA: () -> FaceA
    @ViewBuilder let faceB: () -> FaceB
    let onWatch: () -> Void

    var body: some View {
        HStack(spacing: DuelLobbyLayout.rowGap) {
            HStack(spacing: -10) {
                faceA().frame(width: 32, height: 32)
                faceB().frame(width: 32, height: 32)
                    .overlay(Circle().stroke(DuelLobbyTheme.surface, lineWidth: 2))
            }
            .frame(width: 54, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                DuelLobbyRowLineView(line: line, fontSize: 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DuelLobbyButton(title: watchTitle, systemImage: "eye", kind: .secondary, isEnabled: isWatchEnabled, action: onWatch)
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(height: DuelLobbyLayout.watchRowHeight)
    }
}

/// ⑧ 순위 줄 56 — 순위 숫자(1~3 accent) · 얼굴 40 · 이름 + '나' 딱지 · 아래 줄 12 · 오른쪽 값 17/600. 내 줄은 옅은 틴트.
struct DuelLobbyRankRow<Face: View>: View {
    let rank: Int?
    let name: String
    var isMe = false
    let line: String
    let value: String
    /// 값 아래 작은 글(선택).
    var valueCaption: String? = nil
    @ViewBuilder let face: () -> Face

    var body: some View {
        HStack(spacing: 10) {
            Text(rank.map(String.init) ?? "–")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle((rank ?? 99) <= 3 ? DuelLobbyTheme.accent : DuelLobbyTheme.label3Text)
                .monospacedDigit()
                .frame(width: 22, alignment: .center)
            face().frame(width: DuelLobbyLayout.faceSize, height: DuelLobbyLayout.faceSize)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name).font(.system(size: 15, weight: .medium)).lineLimit(1)
                    if isMe { DuelLobbyTag(text: DuelLobbyText.me, isMe: true) }
                }
                Text(line)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(DuelLobbyTheme.label2)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 1) {
                Text(value)
                    .font(.system(size: 17, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                if let valueCaption {
                    Text(valueCaption)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(DuelLobbyTheme.label3Text)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, DuelLobbyLayout.rowInset)
        .frame(height: DuelLobbyLayout.rankRowHeight)
        .background(isMe ? DuelLobbyTheme.mineHighlight : .clear)
    }
}

// MARK: - 알림

/// 알림 알약 — 창 아래 가운데 떠 있는 유리 알약 44 · 기호 17 + 14/500 · 두 줄까지 · 몇 초 뒤 사라짐.
struct DuelLobbyToastHost: View {
    let notice: DuelLobbyNotice?
    var stays = false
    /// 앱에서 보이는 시간(초).
    static let visibleSeconds: Double = 4
    @State private var hiddenNotice: DuelLobbyNotice?

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            if let notice, notice != hiddenNotice {
                // 좌우 130 을 비워 알약이 560 을 넘지 않게 한다(넘으면 두 줄로 접힌다).
                DuelLobbyToast(notice: notice)
                    .padding(.horizontal, 130)
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    // 0.4.9 A15: 정지 막힘 줄이면 [이의 신청]을 누를 수 있게 알약만 누름을 받는다(창의 나머지는 그대로 통과).
                    .allowsHitTesting(Self.appealable(notice))
                    .task(id: notice) {
                        // 0.4.9 A15: 정지 막힘 줄은 [이의 신청]을 누를 틈을 주려고 사라지지 않는다.
                        guard !stays, !Self.appealable(notice) else { return }
                        do { try await Task.sleep(for: .seconds(Self.visibleSeconds)) } catch { return }
                        withAnimation(.easeOut(duration: 0.2)) { hiddenNotice = notice }
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.2), value: notice)
        .onChange(of: notice) { _, newValue in
            // 같은 글이 다시 오면(다시 막힘 등) 다시 보인다.
            if newValue == nil { hiddenNotice = nil }
        }
    }

    /// 정지로 막혔다는 줄이고 [이의 신청] 문이 달려 있나(0.4.9 A15).
    @MainActor static func appealable(_ notice: DuelLobbyNotice) -> Bool {
        SuspensionAppealMac.open != nil && SuspensionAppealMac.isBlockedLine(notice.text)
    }
}

/// 알림 알약 한 장.
struct DuelLobbyToast: View {
    let notice: DuelLobbyNotice

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: notice.kind == .warning ? "exclamationmark.triangle.fill" : "info.circle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(notice.kind == .warning ? DuelLobbyTheme.danger : DuelLobbyTheme.label2)
                .frame(width: 17, height: 17)
            Text(notice.text)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            // 0.4.9 A15: 정지로 막혔다는 줄 끝에 [이의 신청](문이 없으면 그리지 않는다).
            if SuspensionAppealMac.isBlockedLine(notice.text) { SuspensionAppealButton() }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minHeight: DuelLobbyLayout.toastHeight)
        .background(RoundedRectangle(cornerRadius: DuelLobbyLayout.toastHeight / 2, style: .continuous).fill(DuelLobbyTheme.menu))
        .overlay(RoundedRectangle(cornerRadius: DuelLobbyLayout.toastHeight / 2, style: .continuous)
            .stroke(Color.white.opacity(0.10), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 17, y: 12)
        // 단추가 있으면 화면 읽기 묶음을 풀어 단추를 누를 수 있게 한다(아이폰 InlineNotice 와 같은 규칙).
        .accessibilityElement(children: SuspensionAppealMac.isBlockedLine(notice.text) ? .contain : .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
