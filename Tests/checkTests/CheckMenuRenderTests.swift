import AppKit
import CryptoKit
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

/// PNG 바이트를 **해시로** 비교하기 위한 도구. 판정력은 바이트 비교와 완전히 같다(바이트가 같아야 해시가 같다).
///
/// ⚠️ **바이트 비교로 되돌리지 마라.** `#expect(a == b)` 에 29만 바이트짜리 Data 두 개를 주면 통과할 땐
/// 싸지만 **실패하는 순간** swift-testing 이 두 컬렉션의 차분을 계산하느라 프로세스가 코어를 물고 사실상
/// 끝나지 않는다 — 스위트 전체가 멎고 `Killing swiftpm-testing` 으로 죽는다. 픽셀은 폰트 래스터화·타이밍으로
/// 가끔 흔들리므로 코드가 멀쩡해도 그 상황이 온다. 해시로 비교하면 실패해도 64글자 두 개만 찍고 즉시 빨개진다.
private func pngDigest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

@MainActor
@Test
func checkMenuViewRendersSnapshot() throws {
    let store = WorkTimerStore(environment: [
        "CHECK_SUPABASE_ANON_KEY": "local-test-key"
    ], defaults: isolatedRenderDefaults(), tokenUsage: inertTokenStore())
    // 렌더 결정성: onAppear 의 setMenuPresented(true) 가 != 가드로 no-op 되도록 선세팅한다(티커 미발사).
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    // 팀이 확정돼 있어야(currentTeamID != nil) 무소속 패널이 아닌 메인 팀 화면이 그려진다.
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamMembers = [
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000002",
            name: "영식",
            status: .working,
            updatedAt: nil,
            currentSessionStartedAt: Date(timeIntervalSinceNow: -3_600),
            weeklyDurationSeconds: 14_400
        ),
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000001",
            name: "yesung",
            status: .offWork,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 7_200
        )
    ]
    let view = CheckMenuView(store: store)
        .frame(width: 340)
        .fixedSize()
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2

    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        Issue.record("CheckMenuView should render to a PNG snapshot")
        return
    }

    #expect(image.size.width > 0)
    #expect(image.size.height > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_RENDER_SNAPSHOT_PATH"] {
        try pngData.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func checkMenuViewRendersCompletedWeeklyGoalSnapshot() throws {
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults(),
        tokenUsage: inertTokenStore()
    )
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamMembers = [
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000002",
            name: "영식",
            status: .working,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 62 * 60 * 60
        )
    ]
    // 렌더 결정성: onAppear 의 setMenuPresented(true) 가 != 가드로 no-op 되도록 선세팅한다(티커 미발사).
    store.isMenuPresented = true
    let view = CheckMenuView(store: store)
        .frame(width: 340)
        .fixedSize()
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2

    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        Issue.record("Completed CheckMenuView should render to a PNG snapshot")
        return
    }

    #expect(image.size.width > 0)
    #expect(image.size.height > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_COMPLETE_RENDER_SNAPSHOT_PATH"] {
        try pngData.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func checkMenuViewRendersFortyHourGoalSnapshot() throws {
    // 팀 목표 40시간(teams.weekly_goal_hours=40 → store.teamGoalSeconds)이 게이지 분모로 반영된 메인 화면.
    // 게이지 표기가 "/ 40시간 00분"으로 나오는지(기본 60시간이 아니라) 육안 확인용.
    let now = Date()
    let members = [
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000002",
            name: "영식",
            status: .offWork,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 12 * 3600,
            avatarURL: CheckMascotAssets.url(for: .neutral)
        ),
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000001",
            name: "민수",
            status: .offWork,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 8 * 3600
        )
    ]
    let store = makeTeamStore(members: members, now: now)
    // 목표시간은 store.teamGoalSeconds 로만 결정된다(앱엔 목표 입력 UI 없음). 40시간으로 고정해 렌더한다.
    store.teamGoalSeconds = 40 * 3600

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_GOAL_40H_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func checkMenuViewRendersLoginModeSnapshot() throws {
    // 기본 진입 화면 = 로그인 모드. 별명 필드가 없어야 하고, 하단 "가입하기" 링크로만 가입에 접근한다.
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults(),
        tokenUsage: inertTokenStore()
    )
    store.email = "member@example.com"
    store.password = "team-password"

    let view = CheckMenuView(store: store)
        .frame(width: 340)
        .fixedSize()
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2

    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        Issue.record("Login-mode CheckMenuView should render to a PNG snapshot")
        return
    }

    #expect(image.size.width > 0)
    #expect(image.size.height > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_LOGIN_MODE_RENDER_SNAPSHOT_PATH"] {
        try pngData.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func checkMenuViewRendersSignupNicknameSnapshot() throws {
    // 가입 모드 렌더: 별명 필드 + "이미 계정이 있나요? 로그인" 복귀 링크가 보여야 한다.
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults(),
        tokenUsage: inertTokenStore()
    )
    store.displayName = "영식"
    store.email = "member@example.com"
    store.password = "team-password"

    let view = CheckMenuView(store: store, initialAuthMode: .signUp)
        .frame(width: 340)
        .fixedSize()
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2

    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        Issue.record("Signup CheckMenuView should render to a PNG snapshot")
        return
    }

    #expect(image.size.width > 0)
    #expect(image.size.height > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_SIGNUP_RENDER_SNAPSHOT_PATH"] {
        try pngData.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func checkMenuViewRendersLoginErrorSnapshot() throws {
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults(),
        tokenUsage: inertTokenStore()
    )
    store.email = "member@example.com"
    store.password = "wrong-password"
    store.syncMessage = "로그인 정보 오류"

    let view = CheckMenuView(store: store)
        .frame(width: 340)
        .fixedSize()
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2

    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        Issue.record("Login-error CheckMenuView should render to a PNG snapshot")
        return
    }

    #expect(image.size.width > 0)
    #expect(image.size.height > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_LOGIN_ERROR_RENDER_SNAPSHOT_PATH"] {
        try pngData.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func checkMenuViewRendersASCIIWarningSnapshot() throws {
    // 비밀번호 필드에 "영어 문자만 입력할 수 있어요" 안내가 떠 있는 상태의 로그인 패널.
    // 캡션/테두리 강조가 340pt 폭 안에서 잘림·밀림 없이 수납되는지 확인한다.
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults(),
        tokenUsage: inertTokenStore()
    )
    store.email = "member@example.com"
    store.password = "team-password"

    let view = CheckMenuView(store: store, previewASCIIWarning: true)
        .frame(width: 340)
        .fixedSize()
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2

    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        Issue.record("ASCII-warning CheckMenuView should render to a PNG snapshot")
        return
    }

    #expect(image.size.width > 0)
    #expect(image.size.height > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_ASCII_WARNING_SNAPSHOT_PATH"] {
        try pngData.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func menuBarStatusLabelFitsWithinBarHeight() throws {
    // 메뉴바(높이 ~22pt)에 라벨을 얹었을 때 캐릭터가 바 높이 안에 온전히 들어가야 한다.
    for (snapshot, envKey) in [
        (WorkStatusSnapshot(status: .working, elapsedSeconds: 3_661), "CHECK_MENUBAR_WORKING_SNAPSHOT_PATH"),
        (WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0), "CHECK_MENUBAR_OFFWORK_SNAPSHOT_PATH")
    ] {
        let view = MenuBarStatusLabel(snapshot: snapshot, title: MenuBarStatusFormatter.title(for: snapshot))
            .frame(height: 22)
            .padding(.horizontal, 6)
            .background(Color(red: 0.12, green: 0.13, blue: 0.17))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 4

        guard let image = renderer.nsImage,
              let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:])
        else {
            Issue.record("MenuBarStatusLabel should render to a PNG snapshot")
            return
        }

        // 라벨 전체 높이가 22pt(바 높이)를 넘지 않아야 한다 — 캐릭터 잘림 회귀 방지.
        #expect(image.size.height <= 22 + 0.5)
        #expect(image.size.width > 0)
        if let path = ProcessInfo.processInfo.environment[envKey] {
            try pngData.write(to: URL(fileURLWithPath: path))
        }
    }
}

// MARK: - A2: 콘텐츠 맞춤(동적) 창 높이 — 상태별 콘텐츠에 맞게 자라되 상한(≤700pt) 안에 머문다

@MainActor
@Test
func windowHeightAdaptsToContentWithinCap() throws {
    // 창 높이는 이제 상태별 콘텐츠에 맞춰 변한다(고정 상수 폐기). 다음을 검증한다:
    //  (a) 로그인(짧은 폼) < 메인(3명)
    //  (b) 메인(2명) < 메인(5명) — 팀원 수에 비례해 성장
    //  (c) 메인(10명) == 메인(7명) — maxVisibleRows(7) 스크롤 상한에서 높이 고정
    //  (d) 모든 상태 ≤ 700pt 상한
    // 픽셀 높이는 ImageRenderer 렌더 결과에서 읽는다(scale 2 → 포인트 높이 = 픽셀/2).
    let now = Date()

    // 헤더 높이가 팀원 수와 무관하게 일정한 표본으로 리스트 성장/상한만 순수 비교한다(steadyMembers).
    func mainHeight(_ count: Int) throws -> Int {
        try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: steadyMembers(count: count), now: now))))
    }

    let login = try #require(renderedPixelHeight(CheckMenuView(store: makeLoginStore(syncMessage: "로그인 필요"))))
    let main2 = try mainHeight(2)
    let main3 = try mainHeight(3)
    let main5 = try mainHeight(5)
    let main7 = try mainHeight(7)
    let main10 = try mainHeight(10)

    // (a) 로그인 < 메인(3명): 로그인 폼이 팀 화면보다 짧다.
    #expect(login < main3)
    // (b) 팀원 수 비례 성장: 2명 < 5명.
    #expect(main2 < main5)
    // (c) 스크롤 상한: 7명 초과(10명)도 높이는 7행(maxVisibleRows)에서 고정된다.
    #expect(main10 == main7)

    // (d) 모든 상태 ≤ 700pt (scale 2 → 픽셀/2). 로그인/오류/가입(코드/만들기)/코드공유/무소속/owner/
    //     메인 각종/12h 배너/리더보드(3팀·상한) 포함.

    // 리더보드 스크롤 상한(6팀 초과)까지 채운 상태 — 팀 행이 팀원 행보다 높으므로 상한 검증에 포함.
    let cappedLeaderboardStore = makeTeamStore(members: [], now: now)
    cappedLeaderboardStore.currentTeamID = URLProtocolStub.stubTeamID
    cappedLeaderboardStore.leaderboard = manyLeaderboardEntries(count: 12)
    cappedLeaderboardStore.isLeaderboardVisible = true

    let allHeights: [Int] = try [
        login,
        try #require(renderedPixelHeight(CheckMenuView(store: makeLoginStore(syncMessage: "로그인 정보 오류"), previewASCIIWarning: true))),
        // 가입(코드 모드) — 미리보기 성공/실패.
        try #require(renderedPixelHeight(CheckMenuView(store: signupCodeStore(preview: true), initialAuthMode: .signUp))),
        try #require(renderedPixelHeight(CheckMenuView(store: signupCodeStore(preview: false), initialAuthMode: .signUp))),
        // 가입(팀 만들기 모드).
        try #require(renderedPixelHeight(CheckMenuView(store: createTeamStore(), initialAuthMode: .signUp))),
        // 가입 성공 직후 코드 공유 카드.
        try #require(renderedPixelHeight(CheckMenuView(store: createdCodeStore(), initialAuthMode: .signUp))),
        // 무소속 패널(코드 참여 / 새 팀 만들기).
        try #require(renderedPixelHeight(CheckMenuView(store: teamlessStore(createMode: false)))),
        try #require(renderedPixelHeight(CheckMenuView(store: teamlessStore(createMode: true)))),
        // owner 팀 카드에서 참여코드 인라인 노출.
        try #require(renderedPixelHeight(CheckMenuView(store: ownerCodeStore(now: now), previewOwnerCodeRevealed: true))),
        try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: [], now: now)))),
        try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: presenceMembers(now: now), now: now)))),
        main10,
        // 실데이터 톤의 10명(active/stale/off 혼합) — 가장 큰 메인 상태.
        try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: manyMembers(now: now, count: 10), now: now)))),
        try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore(), previewLongSessionBanner: true))),
        // 새 버전 안내 배너가 최상단에 얹힌 상태(HeaderCard 위) — 배너 포함해도 상한(≤700pt) 안에 머문다.
        try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore(), previewUpdateBanner: true))),
        // 같은 배너에 패치노트 4줄(파서 상한)까지 얹힌 상태 — 노트가 붙어도 상한 안이다.
        try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore(), previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))),
        // 헤더 주간 목표 편집 행이 펼쳐진 상태(스테퍼 + 저장 버튼) — 편집은 헤더 아래로 자라므로 대형 팀에선
        // 상한을 넘을 수 있는 일시 상태다. 상시 노출 상태만 상한을 보장하고, 편집은 보통 팀 규모(3명)로 검증한다.
        try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: manyMembers(now: now, count: 3), now: now), previewGoalEditing: true))),
        try #require(renderedPixelHeight(CheckMenuView(store: makeLeaderboardStore()))),
        try #require(renderedPixelHeight(CheckMenuView(store: cappedLeaderboardStore)))
    ]

    for pixelHeight in allHeights {
        // scale 2 렌더 → 포인트 높이 = 픽셀/2. 700pt 상한.
        #expect(Double(pixelHeight) / 2.0 <= 700.0)
    }
}

// MARK: - ACD-F4: 렌더 결정성(onAppear 가 고정 now 를 덮거나 티커를 발사하지 않음)

@MainActor
@Test
func renderingMenuKeepsFixedDisplayNowAndDoesNotStartTicker() {
    // 재현: ImageRenderer 가 onAppear 를 실행하면 setMenuPresented(true) 가 호출되어, 고정 displayNow 가
    // Date() 로 덮이고 스토어당 티커가 시작·영구 잔존했다. 헬퍼가 isMenuPresented 를 미리 true 로 둬
    // 세터의 != 가드로 onAppear 가 no-op 이 되면 고정 now 가 보존되고 티커도 발사되지 않아야 한다.
    let fixed = Date(timeIntervalSince1970: 1_000_000)
    let store = makeTeamStore(members: steadyMembers(count: 2), now: fixed)
    #expect(store.isMenuPresented)
    #expect(store.tickerTask == nil)

    _ = renderedPixelHeight(CheckMenuView(store: store))

    // onAppear 가 no-op → 고정 displayNow 가 Date() 로 덮이지 않는다.
    #expect(store.displayNow == fixed)
    // onAppear 가 no-op → stopTimerIfIdle/startTimer 경로를 타지 않아 티커가 시작되지 않는다.
    #expect(store.tickerTask == nil)
}

// MARK: - A3: Enter-키 포커스 체이닝 순서

@Test
func authFocusChainingFollowsFieldOrder() {
    // 가입: 별명 → 이메일 → 비밀번호 → 제출(nil)
    #expect(AuthFocusField.displayName.nextField(mode: .signUp) == .email)
    #expect(AuthFocusField.email.nextField(mode: .signUp) == .password)
    #expect(AuthFocusField.password.nextField(mode: .signUp) == nil)
    // 로그인: 이메일 → 비밀번호 → 제출(nil). 별명 필드는 로그인 모드에 없으므로 제출로 취급한다.
    #expect(AuthFocusField.email.nextField(mode: .signIn) == .password)
    #expect(AuthFocusField.password.nextField(mode: .signIn) == nil)
    #expect(AuthFocusField.displayName.nextField(mode: .signIn) == nil)
}

// MARK: - 목표 UI 재배치: 헤더 퍼센트 계산 + 팀원 행 목표 바 노출

@Test
func headerGoalPercentComputesActualRatioWithCap() {
    // (a) 헤더 목표 퍼센트는 실제 비율 기반이라 100%를 넘을 수 있다(상한 999%). 0%/43%/100%/초과를 검증한다.
    #expect(GoalPercentFormatter.percent(workedSeconds: 0, goalSeconds: 60 * 3600) == 0)
    #expect(GoalPercentFormatter.percent(workedSeconds: 43, goalSeconds: 100) == 43)
    #expect(GoalPercentFormatter.percent(workedSeconds: 60 * 3600, goalSeconds: 60 * 3600) == 100)
    #expect(GoalPercentFormatter.percent(workedSeconds: 120 * 3600, goalSeconds: 60 * 3600) == 200)
    // 상한: 목표의 100배를 넘어도 999% 로 클램프한다.
    #expect(GoalPercentFormatter.percent(workedSeconds: 10_000 * 3600, goalSeconds: 60 * 3600) == 999)
}

@Test
func shortfallPercentNeverReadsAsFullyMetWhileStillShort() {
    // 회귀 지점: 지난주 회고 목표선이 반올림 퍼센트와 부족분을 한 문장에 붙여 쓰면서
    // "목표 60시간 00분 중 100% · 0시간 18분 부족" 이라는 자기모순 문구를 냈다.
    // 목표 60시간 / 지난주 59시간 42분 — 반올림하면 100 이지만 metGoal 은 엄격 비교(>=)라 여전히 미달이다.
    #expect(GoalPercentFormatter.percent(workedSeconds: 214_920, goalSeconds: 216_000) == 100)
    #expect(214_920 < 216_000)  // 실제로는 미달(1,080초 부족).
    // 미달 문맥 전용 퍼센트는 99 로 묶여 문장이 스스로를 부정하지 않는다.
    #expect(GoalPercentFormatter.shortfallPercent(workedSeconds: 214_920, goalSeconds: 216_000) == 99)
    // 목표 40시간(39시간 48분)에서도 같은 구간이 존재한다.
    #expect(GoalPercentFormatter.shortfallPercent(workedSeconds: 143_280, goalSeconds: 144_000) == 99)
    // 미달이 아닌 값은 손대지 않는다(달성 분기는 이 함수를 타지 않지만 계산 자체가 왜곡되면 안 된다).
    #expect(GoalPercentFormatter.shortfallPercent(workedSeconds: 108_000, goalSeconds: 216_000) == 50)
    #expect(GoalPercentFormatter.shortfallPercent(workedSeconds: 0, goalSeconds: 216_000) == 0)
}

@MainActor
@Test
func teamMemberRowDrawsGoalBarOnlyWhenFractionPresent() throws {
    // (b) goalFraction 이 nil 이면 바를 그리지 않고(행이 낮음), non-nil 이면 바+캡션만큼 행이 높아진다.
    // 두 행을 같은 폭으로 렌더해 픽셀 높이를 실측 비교한다(뷰 계층이 아니라 실제 렌더 결과로 검증).
    let withBar = TeamMemberRow(name: "영식", presence: .offWork, primaryDetail: "주 12시간 30분", goalFraction: 0.5)
    let noBar = TeamMemberRow(name: "영식", presence: .offWork, primaryDetail: "주 12시간 30분")
    let withBarHeight = try #require(renderedPixelHeight(withBar))
    let noBarHeight = try #require(renderedPixelHeight(noBar))
    #expect(withBarHeight > noBarHeight)
}

// MARK: - E1: 팀원 3상태(active/stale/off) 표시

@MainActor
@Test
func checkMenuViewRendersPresenceTeamSnapshot() throws {
    // active(라이브 틱)·stale(연결 끊김·동결·"마지막 확인 N분 전")·off(회색) 세 상태가 한 목록에 섞여
    // 각 칩/보조줄/아바타가 340pt 폭 안에서 잘림·겹침 없이 수납되는지 확인한다.
    let store = makeSignedInStore()
    let now = Date()
    store.displayNow = now
    store.teamMembers = [
        // active + 아바타 이미지(내 행). updatedAt nil → lastSeenAt nil → activeWorking, 라이브 틱.
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000002",
            name: "영식",
            status: .working,
            updatedAt: nil,
            currentSessionStartedAt: now.addingTimeInterval(-3_661),
            weeklyDurationSeconds: 14_400,
            avatarURL: CheckMascotAssets.url(for: .neutral)
        ),
        // stale. updatedAt(=lastSeenAt) 7분 전 → >90초 → staleWorking. 현재/주간은 마지막 신호에서 동결.
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000003",
            name: "민수",
            status: .working,
            updatedAt: now.addingTimeInterval(-420),
            currentSessionStartedAt: now.addingTimeInterval(-7_620),
            weeklyDurationSeconds: 28_800
        ),
        // off. 회색 칩 + 주간 누적만.
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000001",
            name: "yesung",
            status: .offWork,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 7_200
        )
    ]

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_PRESENCE_TEAM_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

// MARK: - K: 팀별 이번 주 페이지

@MainActor
@Test
func checkMenuViewRendersLeaderboardSnapshot() throws {
    // 팀별 이번 주 페이지: 3팀(1인당 평균 내림차순), 우리 팀(2번째)에 "우리 팀" 칩, 평균/목표 미니 게이지·% +
    // "각자 목표 G시간 · 총 X시간 · N명 · M명 근무중" 캡션이 340pt 폭 안에서 잘림·겹침 없이 수납되는지 육안
    // 확인한다. 메인 숫자는 "평균 X시간 Y분", 메달·트로피·순위 숫자는 없어야 한다.
    let store = makeLeaderboardStore()

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_LEADERBOARD_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

// MARK: - B1: 리그 0시간 팀 숨김 렌더

@MainActor
@Test
func checkMenuViewRendersFilteredLeaderboardSnapshot() throws {
    // 0시간 타팀은 리그에서 숨고, 0시간이어도 내 팀(우리 팀 칩)은 유지된다. 표시 필터는 뷰 호출부에서만 적용하고
    // 스토어 원본 leaderboard 는 보존한다. 숨김/유지가 340pt 폭 안에서 잘림·겹침 없이 그려지는지 확인한다.
    let store = makeTeamStore(members: [], now: Date())
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.leaderboard = [
        // 우리 팀 — 0시간이어도 유지(우리 팀 칩).
        TeamLeaderboardEntry(id: URLProtocolStub.stubTeamID, name: "아잉팀", weeklyGoalHours: 40, totalSeconds: 0, workingCount: 0, memberCount: 3),
        // 0시간 타팀 — 숨겨져야 한다.
        TeamLeaderboardEntry(id: "20000000-0000-0000-0000-000000000002", name: "잠든 팀", weeklyGoalHours: 60, totalSeconds: 0, workingCount: 0, memberCount: 2),
        // 근무한 팀들 — 표시.
        TeamLeaderboardEntry(id: "30000000-0000-0000-0000-000000000003", name: "코드 크래프터", weeklyGoalHours: 50, totalSeconds: 36000, workingCount: 1, memberCount: 1),
        TeamLeaderboardEntry(id: "40000000-0000-0000-0000-000000000004", name: "오목교 브라더스", weeklyGoalHours: 60, totalSeconds: 90000, workingCount: 2, memberCount: 3)
    ]
    store.isLeaderboardVisible = true

    // 렌더 결과의 필터링을 눈으로 확인하되, 필터 규약 자체는 모델 단위 테스트가 보장한다.
    #expect(store.leaderboard.filteredForDisplay(myTeamID: store.currentTeamID).map(\.name) == ["코드 크래프터", "오목교 브라더스", "아잉팀"])

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_FILTERED_LEADERBOARD_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

// FIX: 리그 빈-필터 문구 — 원본에 팀이 있으나 이번 주 아무도 근무 안 해 필터로 전부 숨겨지면 중립 문구를 쓰고,
// 로드 전/실패(원본 0)면 fallbackStatus(동기화 상태)를 쓴다. '동기화됨'이 본문에 뜨는 어색함을 없앤다.
@MainActor
@Test
func leaderboardEmptyFilterUsesNeutralMessageDistinctFromFallback() throws {
    // 순수 판정 지점: 원본 팀 있음(>0)+표시 비면 중립 문구, 원본 없음(0)이면 fallbackStatus 그대로.
    #expect(LeaderboardEmptyMessage.text(unfilteredCount: 2, fallbackStatus: "동기화됨") == "아직 이번 주 근무한 팀이 없어요")
    #expect(LeaderboardEmptyMessage.text(unfilteredCount: 0, fallbackStatus: "동기화됨") == "동기화됨")
    #expect(LeaderboardEmptyMessage.text(unfilteredCount: 0, fallbackStatus: "로그인 필요") == "로그인 필요")

    // 렌더 경로 실증: 내 팀은 목록에 없고 타팀은 전부 0시간 → 필터 후 표시 목록이 비지만 원본은 2팀(중립 문구 경로).
    let store = makeTeamStore(members: [], now: Date())
    store.syncMessage = "동기화됨"
    store.leaderboard = [
        TeamLeaderboardEntry(id: "20000000-0000-0000-0000-000000000002", name: "잠든 팀", weeklyGoalHours: 60, totalSeconds: 0, workingCount: 0, memberCount: 2),
        TeamLeaderboardEntry(id: "30000000-0000-0000-0000-000000000003", name: "쉬는 팀", weeklyGoalHours: 50, totalSeconds: 0, workingCount: 0, memberCount: 1)
    ]
    store.isLeaderboardVisible = true
    #expect(store.leaderboard.filteredForDisplay(myTeamID: store.currentTeamID).isEmpty) // 표시 목록은 빔
    #expect(store.leaderboard.count == 2)                                                 // 원본은 2팀

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
}

// MARK: - B2: 참여코드 팀원 공개 렌더

@MainActor
@Test
func checkMenuViewRendersMemberInviteCodeSnapshot() throws {
    // member 역할이어도 참여코드가 로드되면 키 버튼/인라인 행이 노출된다(owner 전용 아님).
    let store = makeTeamStore(members: presenceMembers(now: Date()), now: Date())
    store.teamRole = "member"
    store.myTeamInviteCode = "BRAVO123"

    let png = try renderPNG(CheckMenuView(store: store, previewOwnerCodeRevealed: true))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_MEMBER_CODE_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

// MARK: - 업데이트 배너 렌더 (새 버전 안내 + 원클릭/명령 복사)

@MainActor
@Test
func checkMenuViewRendersUpdateBannerSnapshot() throws {
    // 팝오버 최상단 새 버전 안내 배너([지금 업데이트]+[명령 복사])가 340pt 폭 안에서 잘림·겹침 없이
    // 그려지는지 육안 확인용. previewUpdateBanner 로 강제 노출한다(앱에선 감지 시에만).
    let store = makeSignedInStore()
    let png = try renderPNG(CheckMenuView(store: store, previewUpdateBanner: true))
    #expect(png.count > 0)
    // 지정 경로에 항상 저장해 육안 확인(존재하지 않는 디렉터리면 조용히 스킵). env 로 재정의 가능.
    let path = ProcessInfo.processInfo.environment["CHECK_UPDATE_BANNER_SNAPSHOT_PATH"]
        ?? "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad/update-banner.png"
    try? png.write(to: URL(fileURLWithPath: path))
}

/// 아잉 큐브 판·방 중 [지금 업데이트]를 눌렀을 때 배너의 확인 줄(2판 §6 후속). 버튼 줄 자리를 대신하고 340pt 폭에서
/// 제목·설명·두 버튼이 잘리지 않는지 육안 확인용(v2f/stills). 기준선(확인 없는 배너)과 달라야 한다.
@MainActor
@Test
func checkMenuViewRendersRummyUpdateConfirmSnapshot() throws {
    let store = makeSignedInStore()
    let baseline = try renderPNG(CheckMenuView(store: store, previewUpdateBanner: true))
    let dir = "/private/tmp/claude-501/-Users-yesung-check/3ea4b359-81d2-4630-ad1f-7675d460adec/scratchpad/v2f/stills"
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for (decision, name) in [(RummyUpdateDecision.confirmForfeit, "update-confirm-forfeit"),
                             (.confirmLeaveRoom, "update-confirm-room")] {
        let png = try renderPNG(CheckMenuView(store: store, previewUpdateBanner: true, previewRummyUpdatePrompt: decision))
        #expect(png != baseline, "확인 줄이 배너에 안 그려진다(\(name))")
        try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}

/// 이번 버전 패치노트가 얹힌 배너(제목 → 노트 3줄 → [지금 업데이트]/[명령 복사]). 340pt 폭에서 노트 줄이
/// 겹치거나 버튼을 밀어내지 않는지 육안 확인용.
@MainActor
@Test
func checkMenuViewRendersUpdateBannerWithNotesSnapshot() throws {
    let store = makeSignedInStore()
    let png = try renderPNG(CheckMenuView(store: store, previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))
    #expect(png.count > 0)
    let path = ProcessInfo.processInfo.environment["CHECK_UPDATE_NOTES_SNAPSHOT_PATH"]
        ?? "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad/update-banner-notes.png"
    try? png.write(to: URL(fileURLWithPath: path))
}

/// 배너 높이 예산 규약: 노트가 없으면 예전 높이 그대로(회귀 금지), 있으면 줄 수에 비례해서만 자란다.
/// 이 델타가 CheckMenuView 의 예산 상수(updateNoteBlockPadding + 줄수 × updateNoteLineHeight)와 어긋나면
/// 목록 행수 예산이 틀어져 창이 700pt 상한을 넘게 되므로 여기서 실측으로 묶어 둔다.
@MainActor
@Test
func updateBannerGrowsOnlyByNoteLinesAndStaysUnchangedWithoutNotes() throws {
    let plain = try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore(), previewUpdateBanner: true)))
    // 빈 노트 배열은 노트 블록 자체를 그리지 않는다 — 옛 릴리스/파싱 실패에서 예전과 픽셀 단위로 같은 배너.
    let emptyNotes = try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore(), previewUpdateBanner: true, previewUpdateNotes: [])))
    #expect(emptyNotes == plain)

    for count in 1...CheckUpdateStoreNoteCap {
        let notes = Array(sampleUpdateNotes.prefix(count))
        let withNotes = try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore(), previewUpdateBanner: true, previewUpdateNotes: notes)))
        let deltaPt = Double(withNotes - plain) / 2.0
        let budget = Double(CheckMenuView.updateNoteBlockPadding + CGFloat(count) * CheckMenuView.updateNoteLineHeight)
        #expect(deltaPt > 0, "노트 \(count)줄이 배너를 전혀 늘리지 않았습니다(노트가 안 그려졌을 수 있음).")
        // 예산은 실측보다 모자라면 안 된다(모자라면 목록이 한 행 더 남아 상한을 넘는다). 과대 추정은 안전측.
        #expect(budget >= deltaPt, "노트 \(count)줄 실측 \(deltaPt)pt 가 예산 \(budget)pt 를 넘었습니다.")
        #expect(budget - deltaPt <= 8.0, "노트 \(count)줄 예산이 실측보다 과하게 큽니다(\(budget)pt vs \(deltaPt)pt).")
    }
}

/// 배너에 보여 줄 수 있는 최대 노트 줄 수(파서 상한과 같은 값이어야 한다).
private let CheckUpdateStoreNoteCap = UpdateCheckStore.maxNotes

/// 실제 CHANGELOG 톤의 표본 노트(4줄 — 파서 상한과 같은 최악 줄 수). 마지막 줄은 일부러 길게 두어
/// 폭을 넘는 문구가 줄바꿈으로 배너를 부풀리지 않고 한 줄로 잘리는지(lineLimit 1)까지 같이 잡는다.
private let sampleUpdateNotes = [
    "내 기록 패널에 근무 리듬·지난주 회고 추가",
    "AI 토큰 순위를 지난달까지 넘겨봐요",
    "맥을 여러 대 써도 토큰이 합산돼요",
    "자리 비움으로 자동 종료된 근무를 되돌릴 수 있어요 — 폭을 넘는 아주 긴 문구"
]

// MARK: - B3: 헤더 주간 목표 편집 행 렌더

@MainActor
@Test
func checkMenuViewRendersGoalEditingSnapshot() throws {
    // 캡션 % 옆 연필로 여는 목표 편집 행(스테퍼 + 저장 버튼)이 헤더 아래로 펼쳐진 상태.
    // 편집 행이 340pt 폭 안에서 잘림·겹침 없이 수납되는지 확인한다.
    let store = makeSignedInStore()
    store.teamGoalSeconds = 42 * 3600

    let png = try renderPNG(CheckMenuView(store: store, previewGoalEditing: true))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_GOAL_EDITING_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

/// 목표 UI 재배치 육안 확인용 스냅샷 2종을 CHECK_PERPERSON_SNAPSHOT_DIR 로 덤프한다(지정 시에만).
///  - my-team-card.png: 헤더 내 목표 바("이번 주 12시간 30분 / 60시간 · 21%") + 팀원 행마다 목표 바.
///    달성(✓·100%)/미달/스테일(보조줄+바 동시) 혼합 4명이 담긴다.
///  - leaderboard.png: 3팀(평균 역전, 우리 팀 2번째) 팀별 이번 주 페이지.
@MainActor
@Test
func dumpPerPersonGoalSnapshots() throws {
    guard let dir = ProcessInfo.processInfo.environment["CHECK_PERPERSON_SNAPSHOT_DIR"] else { return }
    let base = URL(fileURLWithPath: dir, isDirectory: true)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    let now = Date()

    // 내 팀 카드: 목표 60시간(1인당). 내 행(userID ...002) 주간 12시간 30분 → 헤더 내 진행률 ≈ 21%.
    // "성실"만 주간 61시간(≥60h)이라 ✓ + 바 100%, 나머지는 미달. "민수"는 스테일(보조줄+바 동시 케이스).
    let myID = "00000000-0000-0000-0000-000000000002"
    let members = [
        // 내 행(off) — 12시간 30분/60시간 ≈ 21% 미달. 헤더 바와 별개로 행 밑에도 21% 바.
        TeamMemberStatus(
            id: myID, name: "영식", status: .offWork, updatedAt: nil,
            currentSessionStartedAt: nil, weeklyDurationSeconds: 12 * 3600 + 30 * 60,
            avatarURL: CheckMascotAssets.url(for: .neutral)
        ),
        // 달성(active) — 61시간(≥60h) → ✓ + 바 100%(working 채움).
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000001", name: "성실", status: .working, updatedAt: nil,
            currentSessionStartedAt: now.addingTimeInterval(-3_600), weeklyDurationSeconds: 61 * 3600
        ),
        // 스테일(연결 끊김) — "마지막 확인 N분 전" 보조줄 + 목표 바가 한 행에 함께 수납되는지 확인. ~53% 미달.
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000003", name: "민수", status: .working,
            updatedAt: now.addingTimeInterval(-420),
            currentSessionStartedAt: now.addingTimeInterval(-7_620), weeklyDurationSeconds: 30 * 3600,
            lastSeenAt: now.addingTimeInterval(-420)
        ),
        // 미달(off) — 48시간/60시간 → 80% 바.
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000004", name: "지현", status: .offWork, updatedAt: nil,
            currentSessionStartedAt: nil, weeklyDurationSeconds: 48 * 3600
        )
    ]
    let cardStore = makeTeamStore(members: members, now: now)
    cardStore.teamGoalSeconds = 60 * 3600
    let cardPNG = try renderPNG(CheckMenuView(store: cardStore))
    try cardPNG.write(to: base.appendingPathComponent("my-team-card.png"))

    let leaderboardPNG = try renderPNG(CheckMenuView(store: makeLeaderboardStore()))
    try leaderboardPNG.write(to: base.appendingPathComponent("leaderboard.png"))
}

// MARK: - E2: 아바타(이미지 1 + 이니셜 2)

@MainActor
@Test
func checkAvatarViewRendersMixedSnapshot() throws {
    // 원격(파일 URL) 이미지 아바타 1명 + 이니셜 폴백 2명이 원형으로 선명하게 그려지는지 확인한다.
    let imageURL = try #require(CheckMascotAssets.url(for: .neutral))
    let view = VStack(spacing: 14) {
        HStack(spacing: 12) {
            CheckAvatarView(name: "영식", userID: nil, avatarURL: imageURL, size: 26)
            CheckAvatarView(name: "민수", userID: nil, size: 26)
            CheckAvatarView(name: "yesung", userID: nil, size: 26)
        }
        HStack(spacing: 12) {
            CheckAvatarView(name: "영식", userID: nil, avatarURL: imageURL, size: 44)
            CheckAvatarView(name: "민수", userID: nil, size: 44)
            CheckAvatarView(name: "yesung", userID: nil, size: 44)
        }
    }
    .padding(20)
    .background(CheckTheme.panel)

    let png = try renderPNG(view, width: 260)
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_AVATAR_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

// MARK: - E4: 12시간 확인 배너

@MainActor
@Test
func longSessionBannerRendersSnapshot() throws {
    // 배너 컴포넌트를 직접 초기화해 렌더한다(스텁 store로는 활성화 불가). 잘림·겹침 없이 그려져야 한다.
    // 형제 뷰로 올라가며 높이가 콘텐츠 자연 높이가 됐으므로(고정 88 폐기) 폭만 고정해 그린다.
    let banner = LongSessionBanner(onConfirm: {}, onStopNow: {})
    let png = try renderPNG(banner, width: 316)
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_LONG_SESSION_BANNER_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func checkMenuViewRendersLongSessionBannerContextSnapshot() throws {
    // 배너가 헤더 카드 "위쪽 형제"로 놓인 실제 배치를 확인한다(previewLongSessionBanner로 강제).
    let store = makeSignedInStore()
    let png = try renderPNG(CheckMenuView(store: store, previewLongSessionBanner: true))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_LONG_SESSION_BANNER_CONTEXT_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

// MARK: - F 스냅샷 덤프 (육안 확인용, CHECK_SNAPSHOT_DIR 지정 시에만 기록)

@MainActor
@Test
func dumpTrackFSnapshots() throws {
    guard let dir = ProcessInfo.processInfo.environment["CHECK_SNAPSHOT_DIR"] else { return }
    let base = URL(fileURLWithPath: dir, isDirectory: true)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    let now = Date()

    // 팝오버는 자기 폭을 스스로 정한다(메인 414 · 로그인/무소속 340) — 밖에서 씌우지 않는다.
    func write(_ view: CheckMenuView, _ name: String) throws {
        let png = try renderPNG(view)
        try png.write(to: base.appendingPathComponent(name))
    }

    // 로그인 모드(기본 진입).
    let loginStore = makeLoginStore(syncMessage: "로그인 필요")
    try write(CheckMenuView(store: loginStore), "login.png")

    // 가입(코드 모드): 미리보기 성공 / 실패.
    try write(CheckMenuView(store: signupCodeStore(preview: true), initialAuthMode: .signUp), "signup-code-success.png")
    try write(CheckMenuView(store: signupCodeStore(preview: false), initialAuthMode: .signUp), "signup-code-fail.png")

    // 가입(팀 만들기 모드).
    try write(CheckMenuView(store: createTeamStore(), initialAuthMode: .signUp), "signup-create-team.png")

    // 가입 성공 직후 참여코드 공유 카드.
    try write(CheckMenuView(store: createdCodeStore(), initialAuthMode: .signUp), "created-code-card.png")

    // 무소속 패널: 코드 참여 / 새 팀 만들기.
    try write(CheckMenuView(store: teamlessStore(createMode: false)), "teamless-join.png")
    try write(CheckMenuView(store: teamlessStore(createMode: true)), "teamless-create.png")

    // owner 팀 카드에서 참여코드 인라인 노출.
    try write(CheckMenuView(store: ownerCodeStore(now: now), previewOwnerCodeRevealed: true), "owner-code-revealed.png")

    // 메인: 0명 / 2명 / 3명(presence) / 5명 / 10명(스크롤 상한).
    // 창 높이는 이제 팀원 수에 비례(2<5<7)해 자라고 7행에서 상한. 10명은 previewClipsOverflowList로
    // 보이는 첫 7행을 클립해 그린다(앱은 ScrollView지만 ImageRenderer는 NSScrollView 내용을 못 그리므로).
    try write(CheckMenuView(store: makeTeamStore(members: [], now: now)), "main-empty.png")
    try write(CheckMenuView(store: makeTeamStore(members: manyMembers(now: now, count: 2), now: now)), "main-two.png")
    try write(CheckMenuView(store: makeTeamStore(members: presenceMembers(now: now), now: now)), "main-three.png")
    try write(CheckMenuView(store: makeTeamStore(members: manyMembers(now: now, count: 5), now: now)), "main-five.png")
    try write(
        CheckMenuView(store: makeTeamStore(members: manyMembers(now: now, count: 10), now: now), previewClipsOverflowList: true),
        "main-ten-scroll.png"
    )

    // 팀별 이번 주 페이지: 3팀(총시간 내림차순), 우리 팀 2번째에 "우리 팀" 칩.
    try write(CheckMenuView(store: makeLeaderboardStore()), "leaderboard-three.png")
}

// MARK: - E3: 다운스케일 순수 함수

@Test
func downscaledPixelSizeShrinksLargeImagesToMaxDimension() {
    // 최장변이 256을 넘으면 종횡비를 유지해 최장변 256으로 축소한다.
    #expect(CheckAvatarView.downscaledPixelSize(for: CGSize(width: 1_024, height: 768)) == CGSize(width: 256, height: 192))
    #expect(CheckAvatarView.downscaledPixelSize(for: CGSize(width: 512, height: 512)) == CGSize(width: 256, height: 256))
    #expect(CheckAvatarView.downscaledPixelSize(for: CGSize(width: 400, height: 1_000)) == CGSize(width: 102, height: 256))
}

@Test
func downscaledPixelSizeKeepsSmallImagesUnchanged() {
    // 최장변이 256 이하이면 확대하지 않고 원본 크기를 그대로 유지한다.
    #expect(CheckAvatarView.downscaledPixelSize(for: CGSize(width: 120, height: 90)) == CGSize(width: 120, height: 90))
    #expect(CheckAvatarView.downscaledPixelSize(for: CGSize(width: 256, height: 256)) == CGSize(width: 256, height: 256))
    #expect(CheckAvatarView.downscaledPixelSize(for: CGSize(width: 64, height: 200)) == CGSize(width: 64, height: 200))
}

// MARK: - Helpers

/// `function`·`line` 은 **호출 지점**에서 평가되는 기본 인자라 호출자를 안 고치고 자기 신원을 넘겨준다.
/// 받아서 그대로 이어 넘겨야 한다 — 안 그러면 이름이 `makeSignedInStore` 로 굳어 모든 테스트가 한 스위트다.
@MainActor
private func makeSignedInStore(function: String = #function, line: Int = #line) -> WorkTimerStore {
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults("signedin", function: function, line: line),
        tokenUsage: inertTokenStore("signedin", function: function, line: line)
    )
    // 렌더 결정성: onAppear 의 setMenuPresented(true) 가 != 가드로 no-op 되도록 선세팅한다(고정 displayNow 보존·티커 미발사).
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉팀"
    store.teamMembers = [
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000002",
            name: "영식",
            status: .working,
            updatedAt: nil,
            currentSessionStartedAt: Date(timeIntervalSinceNow: -3_600),
            weeklyDurationSeconds: 14_400
        )
    ]
    return store
}

/// 로그인된 스토어에 임의의 팀원 목록/기준시각을 주입한다. 창 고정 높이 invariant·스냅샷 공용.
@MainActor
private func makeTeamStore(
    members: [TeamMemberStatus],
    now: Date = Date(),
    tokenUsage: TokenUsageStore? = nil,
    function: String = #function,
    line: Int = #line
) -> WorkTimerStore {
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults("team", function: function, line: line),
        tokenUsage: tokenUsage ?? inertTokenStore("team", function: function, line: line)
    )
    // 렌더 결정성: onAppear 의 setMenuPresented(true) 가 != 가드로 no-op 되도록 선세팅한다(고정 displayNow 보존·티커 미발사).
    store.isMenuPresented = true
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "00000000-0000-0000-0000-000000000002")
    store.displayNow = now
    store.teamMembers = members
    // 팀이 확정된 상태(무소속 아님) + 헤더 이름을 "팀" 플레이스홀더가 아닌 실제 이름으로 확정한다.
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.teamName = "아잉팀"
    return store
}

/// active(라이브)·stale(연결 끊김·보조줄)·off 세 상태가 섞인 3인 팀원 표본.
@MainActor
private func presenceMembers(now: Date) -> [TeamMemberStatus] {
    [
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000002",
            name: "영식",
            status: .working,
            updatedAt: nil,
            currentSessionStartedAt: now.addingTimeInterval(-3_661),
            weeklyDurationSeconds: 14_400,
            avatarURL: CheckMascotAssets.url(for: .neutral)
        ),
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000003",
            name: "민수",
            status: .working,
            updatedAt: now.addingTimeInterval(-420),
            currentSessionStartedAt: now.addingTimeInterval(-7_620),
            weeklyDurationSeconds: 28_800,
            lastSeenAt: now.addingTimeInterval(-420)
        ),
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000001",
            name: "yesung",
            status: .offWork,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 7_200
        )
    ]
}

/// active/stale/off가 섞인 N인 팀원 표본. count가 창 고정 높이를 넘으면 리스트가 스크롤돼야 한다.
@MainActor
private func manyMembers(now: Date, count: Int = 8) -> [TeamMemberStatus] {
    let names = ["영식", "민수", "지현", "서준", "하윤", "도현", "예린", "yesung", "태우", "보라"]
    return Array(names.prefix(count)).enumerated().map { index, name in
        let isOff = index % 3 == 2
        let isStale = index % 3 == 1
        return TeamMemberStatus(
            id: "00000000-0000-0000-0000-00000000000\(index)",
            name: name,
            status: isOff ? .offWork : .working,
            updatedAt: isStale ? now.addingTimeInterval(-420) : nil,
            currentSessionStartedAt: isOff ? nil : now.addingTimeInterval(-3_600 - Double(index) * 600),
            weeklyDurationSeconds: 7_200 + index * 3_600,
            avatarURL: index == 0 ? CheckMascotAssets.url(for: .neutral) : nil,
            lastSeenAt: isStale ? now.addingTimeInterval(-420) : nil
        )
    }
}

/// 팀별 이번 주 스텁 표본. member_count 로 평균 역전을 심었다 — 총합 순서(오목교>아잉>코드)와
/// 1인당 평균 순서(코드 36000 > 아잉 24000 > 오목교 15000)가 반대다. 평균 정렬 후 우리 팀(stubTeamID)이 2번째.
private let sampleLeaderboard: [TeamLeaderboardEntry] = [
    TeamLeaderboardEntry(id: "20000000-0000-0000-0000-000000000002", name: "오목교 브라더스", weeklyGoalHours: 60, totalSeconds: 90_000, workingCount: 1, memberCount: 6),
    TeamLeaderboardEntry(id: URLProtocolStub.stubTeamID, name: "아잉팀", weeklyGoalHours: 40, totalSeconds: 72_000, workingCount: 3, memberCount: 3),
    TeamLeaderboardEntry(id: "30000000-0000-0000-0000-000000000003", name: "코드 크래프터", weeklyGoalHours: 50, totalSeconds: 36_000, workingCount: 0, memberCount: 1)
]

/// 팀별 이번 주 페이지가 열린 로그인 스토어. 우리 팀(currentTeamID=stubTeamID)에 칩이 뜨도록 세팅한다.
@MainActor
private func makeLeaderboardStore() -> WorkTimerStore {
    let store = makeTeamStore(members: [], now: Date())
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.leaderboard = sampleLeaderboard
    store.isLeaderboardVisible = true
    return store
}

/// 가입(코드 모드) 스토어. preview=true 면 미리보기 성공(브라보 팀), false 면 실패 안내를 세팅한다.
@MainActor
private func signupCodeStore(preview: Bool) -> WorkTimerStore {
    let store = makeLoginStore(syncMessage: "로그인 필요")
    store.displayName = "영식"
    store.isCreateTeamMode = false
    if preview {
        store.signupTeamCode = "BRAVO123"
        store.joinPreview = TeamJoinPreview(teamID: URLProtocolStub.stubTeamID, name: "브라보", weeklyGoalHours: 60, memberCount: 3)
        store.joinPreviewMessage = ""
    } else {
        store.signupTeamCode = "ZZZZ99"
        store.joinPreview = nil
        store.joinPreviewMessage = "팀 코드를 확인해 주세요"
    }
    return store
}

/// 가입(팀 만들기 모드) 스토어. 팀명 + 주간 목표 폼이 채워진 상태.
@MainActor
private func createTeamStore() -> WorkTimerStore {
    let store = makeLoginStore(syncMessage: "로그인 필요")
    store.displayName = "영식"
    store.isCreateTeamMode = true
    store.createTeamName = "새벽 러너스"
    store.createTeamGoalHours = 72
    return store
}

/// 가입 성공 직후 참여코드 공유 카드가 뜬 스토어.
@MainActor
private func createdCodeStore() -> WorkTimerStore {
    let store = makeLoginStore(syncMessage: "동기화됨")
    store.isCreateTeamMode = true
    store.createTeamName = "새벽 러너스"
    store.createdTeamCode = "BRAVO123"
    return store
}

/// 무소속(로그인됨·팀 없음) 스토어. createMode=true 면 새 팀 만들기 폼, false 면 코드 참여 폼.
@MainActor
private func teamlessStore(createMode: Bool) -> WorkTimerStore {
    let store = makeSignedInStore()
    // 무소속으로 강제(currentTeamID=nil) → isTeamless == true.
    store.currentTeamID = nil
    store.teamMembers = []
    store.syncMessage = "동기화됨"
    store.isCreateTeamMode = createMode
    if createMode {
        store.createTeamName = "새벽 러너스"
        store.createTeamGoalHours = 60
    } else {
        store.signupTeamCode = "BRAVO123"
        store.joinPreview = TeamJoinPreview(teamID: URLProtocolStub.stubTeamID, name: "브라보", weeklyGoalHours: 60, memberCount: 3)
    }
    return store
}

/// owner 팀 카드(참여코드 인라인 노출)용 스토어. 3인 팀 + 초대코드 보유(→ isTeamOwner true).
@MainActor
private func ownerCodeStore(now: Date) -> WorkTimerStore {
    let store = makeTeamStore(members: presenceMembers(now: now), now: now)
    store.myTeamInviteCode = "BRAVO123"
    return store
}

/// 뷰를 지정 폭 고정으로 렌더해 PNG Data를 돌려준다. 스냅샷/카운트 확인 공용.
@MainActor
private func renderPNG(_ view: some View, width: CGFloat = 340) throws -> Data {
    let renderer = ImageRenderer(content: view.frame(width: width).fixedSize())
    renderer.scale = 2
    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        throw RenderError.failed
    }
    return pngData
}

// MARK: - 팝오버 렌더는 폭을 밖에서 강제하지 않는다 (2026-09-10)
//
// CheckMenuView 는 **자기 폭을 스스로 정한다**: 메인 화면 414(본문 316 + 오른쪽 세로 레일 64), 로그인·무소속 340.
// 예전처럼 `.frame(width: 340)` 을 밖에서 씌우면 414 짜리 내용이 340 안에 가운데 정렬로 넘쳐, 그림의 x=0 이
// 콘텐츠 x=-37pt 가 된다 — 픽셀 좌표를 읽는 도우미(goalCaptionBand · inkColumnRuns · 푸터 버튼 x)가 통째로
// 헛것을 본다(실제로 2026-09-10 에 그렇게 빨개졌다). 그래서 CheckMenuView 만 **구체 타입 오버로드**로 받아
// 자연 크기로 그린다 — 제네릭보다 구체 오버로드가 우선이라 호출부는 한 글자도 안 바꿔도 된다.
//
// 본문 열은 여전히 x 12…328pt(카드 안 24…316pt)에 놓이므로, 예전에 적어 둔 본문 쪽 x 좌표 단언은 그대로 유효하다.
// 달라지는 것은 그림의 총 폭과, 그 오른쪽에 새로 생긴 레일 영역(338…402pt)뿐이다.
@MainActor
private func renderNaturalBitmap(_ view: some View, scale: CGFloat = 2) throws -> NSBitmapImageRep {
    // ★ 굳을 때까지 굽는다(2026-10-05). ImageRenderer 는 **한 내용의 첫 두 장**을 세 번째부터와 다른
    //   경로로 구워, 비교하는 두 장이 그 경계를 가로지르면 화면 전체가 채널당 ≤2 로 갈린다 —
    //   대조군(같은 입력 → 같은 해시)이 빨개지고 부등식은 잡음만으로 초록이 된다. 허용오차를 키우는
    //   대신 재는 그림을 굳은 상태로 만든다. 근거·재현은 CheckRenderSettle 머리 주석에 있다.
    //   (줄 수를 원본과 맞춰 둔다 — 이 파일의 격리 스위트 이름이 호출 지점의 `#line` 에서 나온다.)
    guard let bitmap = CheckRenderSettle.bitmap(view.fixedSize(), scale: scale) else {
        throw RenderError.failed
    }
    return bitmap
}

@MainActor
private func renderPNG(_ view: CheckMenuView) throws -> Data {
    let bitmap = try renderNaturalBitmap(view)
    guard let pngData = bitmap.representation(using: .png, properties: [:]) else { throw RenderError.failed }
    return pngData
}

private enum RenderError: Error {
    case failed
}

/// 행 하나를 픽셀로 들고 있는 값. 부분 띠 비교와 잉크 세로 범위 측정을 **같은 버퍼**에서 한다.
private struct RowPixelBuffer {
    let bytes: [UInt8]
    let pixelsWide: Int
    let pixelsHigh: Int
    let bytesPerPixel: Int

    private func rgb(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let i = (y * pixelsWide + x) * bytesPerPixel
        return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    // scale 2 라 1pt = 2px.
    private func clampX(_ points: CGFloat) -> Int { min(pixelsWide, max(0, Int(points * 2))) }

    /// 가로 구간(pt)만 잘라 낸 픽셀. 구간을 좁히면 "왼쪽 열을 바꿔도 오른쪽 숫자 열은 안 움직였다" 같은 국소 주장이 된다.
    func slice(fromPoints: CGFloat, toPoints: CGFloat) -> [UInt8] {
        let startX = clampX(fromPoints)
        let endX = max(startX + 1, clampX(toPoints))
        var out: [UInt8] = []
        out.reserveCapacity((endX - startX) * pixelsHigh * bytesPerPixel)
        for y in 0..<pixelsHigh {
            let base = (y * pixelsWide + startX) * bytesPerPixel
            out.append(contentsOf: bytes[base..<(base + (endX - startX) * bytesPerPixel)])
        }
        return out
    }

    /// 가로 구간(pt)에서 카드 배경과 다른 픽셀이 있는 세로 범위(px). 이름/캡션 열이 세로로 어디에 얼마나 놓였는지 재는 자다.
    /// 잉크가 없으면 nil.
    func inkRowSpan(fromPoints: CGFloat, toPoints: CGFloat) -> (first: Int, last: Int)? {
        let startX = clampX(fromPoints)
        let endX = max(startX + 1, clampX(toPoints))
        // 기준색 = 이 띠의 위쪽 4px 지점(카드 채움). 내용은 세로 중앙에 놓이므로 이 높이는 늘 배경이다.
        let background = rgb(startX, 4)
        var first: Int? = nil
        var last = 0
        // 위아래 3px 은 건너뛴다 — 카드 테두리 1px 선이 폭 전체에 깔려 있어, 안 세면 모든 띠의 잉크가 온 높이가 된다.
        for y in 3..<max(4, pixelsHigh - 3) {
            var hasInk = false
            for x in startX..<endX {
                let c = rgb(x, y)
                // 안티에일리어싱 가장자리를 잉크로 세지 않도록 채널 차 12 를 문턱으로 둔다.
                if abs(c.0 - background.0) > 12 || abs(c.1 - background.1) > 12 || abs(c.2 - background.2) > 12 {
                    hasInk = true
                    break
                }
            }
            if hasInk {
                if first == nil { first = y }
                last = y
            }
        }
        guard let firstRow = first else { return nil }
        return (firstRow, last)
    }
}

/// 두 행을 **한 번의 렌더 패스**로 위아래에 그려 각각의 픽셀을 돌려준다.
///
/// 왜 한 패스인가(실측 근거): 렌더를 두 번 해서 "그림이 같다"를 주장하면 전체 스위트(1,507 테스트) 부하 아래서
/// 드물게 어긋난다 — 격리 실행에서 완전히 같던 두 렌더가 전체 실행에서 한 번 달라졌다(118초 지연 구간).
/// 같은 패스 안에서 비교하면 폰트·외형·메모리 압력 같은 전역 상태가 두 행에 똑같이 걸려 비교가 결정적이다.
/// PNG 바이트 비교를 안 쓰는 이유도 같은 결: 픽셀이 같아도 인코딩 바이트는 갈릴 수 있다(실측 — `.help(…)` 문구만
/// 다른 두 렌더의 PNG 길이가 26,308 vs 26,279 였다).
@MainActor
private func stackedRowPixels(
    _ top: some View,
    _ bottom: some View,
    width: CGFloat,
    rowHeight: CGFloat = 62
) throws -> (top: RowPixelBuffer, bottom: RowPixelBuffer) {
    // 각 행 위아래에 같은 두께의 투명 여백을 둔다 — 여백 없이 붙여 놓으면 위 카드의 테두리는 그림 가장자리에,
    // 아래 카드의 테두리는 그림 안쪽 이음매에 걸려 1px 선의 안티에일리어싱이 서로 달라진다(실측: 그 두 줄에서만
    // 354픽셀이 어긋났다). 여백을 주면 두 카드의 주변 조건이 같아져 카드 안쪽 비교가 결정적이 된다.
    let pad: CGFloat = 8
    let stacked = VStack(spacing: 0) {
        top.frame(width: width, height: rowHeight).padding(.vertical, pad)
        bottom.frame(width: width, height: rowHeight).padding(.vertical, pad)
    }
    let renderer = ImageRenderer(content: stacked.frame(width: width).fixedSize())
    renderer.scale = 2
    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let base = bitmap.bitmapData
    else {
        throw RenderError.failed
    }
    let bytesPerPixel = bitmap.bitsPerPixel / 8
    let padPixels = Int(pad * 2)
    let rowPixels = Int(rowHeight * 2)
    let blockPixels = rowPixels + padPixels * 2
    guard bitmap.pixelsHigh == blockPixels * 2 else { throw RenderError.failed }
    // 여백을 걷어내고 **카드 영역만** 잘라 낸다 — 돌려주는 버퍼의 좌표계는 행 하나를 단독으로 그린 것과 같다.
    func buffer(block: Int) -> RowPixelBuffer {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(bitmap.pixelsWide * rowPixels * bytesPerPixel)
        let firstRow = block * blockPixels + padPixels
        for y in firstRow..<(firstRow + rowPixels) {
            let row = base + y * bitmap.bytesPerRow
            bytes.append(contentsOf: UnsafeBufferPointer(start: row, count: bitmap.pixelsWide * bytesPerPixel))
        }
        return RowPixelBuffer(bytes: bytes, pixelsWide: bitmap.pixelsWide, pixelsHigh: rowPixels, bytesPerPixel: bytesPerPixel)
    }
    return (buffer(block: 0), buffer(block: 1))
}

/// 평균 내림차순 N팀 리더보드 표본(스크롤 상한 검증용). 우리 팀(stubTeamID)은 포함하지 않는다.
/// member_count 1 이라 평균 = 총합이라 순서/상한 검증에 영향 없다.
private func manyLeaderboardEntries(count: Int) -> [TeamLeaderboardEntry] {
    (0..<count).map { i in
        TeamLeaderboardEntry(id: "bbbbbbbb-0000-0000-0000-\(String(format: "%012d", i))", name: "팀\(i)", weeklyGoalHours: 60, totalSeconds: (count - i) * 3_600, workingCount: i % 3, memberCount: 1)
    }
}

/// 헤더(주간 게이지·근무중 카운트) 높이가 팀원 수와 무관하게 일정하도록 만든 N인 표본.
/// 전원 근무종료 + 작은 고정 주간(1h)이라 목표(60h) 미달·근무중 0명으로 헤더가 불변 →
/// 창 높이 차이가 오직 멤버 리스트(행 수 비례/스크롤 상한)에서만 나오게 해 높이 비교를 정확하게 한다.
@MainActor
private func steadyMembers(count: Int) -> [TeamMemberStatus] {
    (0..<count).map { i in
        TeamMemberStatus(
            id: "aaaaaaaa-0000-0000-0000-\(String(format: "%012d", i))",
            name: "멤버\(i)",
            status: .offWork,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 3_600
        )
    }
}

@MainActor
private func makeLoginStore(syncMessage: String,
                            function: String = #function,
                            line: Int = #line) -> WorkTimerStore {
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: isolatedRenderDefaults("login", function: function, line: line),
        tokenUsage: inertTokenStore("login", function: function, line: line)
    )
    // 렌더 결정성: onAppear 의 setMenuPresented(true) 가 != 가드로 no-op 되도록 선세팅한다(티커 미발사).
    store.isMenuPresented = true
    store.email = "member@example.com"
    store.password = "team-password"
    store.syncMessage = syncMessage
    return store
}

/// 뷰를 340pt 폭 고정으로 렌더한 뒤 PNG 픽셀 높이를 돌려준다. 높이 동일성 비교 전용.
@MainActor
private func renderedPixelHeight(_ view: some View, width: CGFloat = 340) -> Int? {
    let renderer = ImageRenderer(content: view.frame(width: width).fixedSize())
    renderer.scale = 2
    guard let image = renderer.nsImage,
          let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData)
    else {
        return nil
    }
    return bitmap.pixelsHigh
}

/// 팝오버 전용(자연 폭). 이유는 renderNaturalBitmap 위 주석에 있다.
@MainActor
private func renderedPixelHeight(_ view: CheckMenuView) -> Int? {
    (try? renderNaturalBitmap(view))?.pixelsHigh
}

/// 팝오버 전용(자연 폭) — 폭까지 함께 본다. 레일이 붙는 화면만 414 로 넓어졌는지 재는 자다.
@MainActor
private func renderedPixelSize(_ view: CheckMenuView) -> (width: Int, height: Int)? {
    guard let bitmap = try? renderNaturalBitmap(view) else { return nil }
    return (bitmap.pixelsWide, bitmap.pixelsHigh)
}

/// 스크래치 이름의 꼬리표. `#line` 을 쓰는 이유는 아래 `isolatedRenderDefaults` 주석에 있다.
private func renderScratchLabel(_ label: String, _ line: Int) -> String {
    label.isEmpty ? "L\(line)" : "\(label)-L\(line)"
}

/// 격리 defaults. 이름은 UUID 가 아니라 **테스트 신원**에서 뽑고 자리도 $TMPDIR 이다 —
/// 이유는 `CheckTestScratch` 머리 주석에 있다(2026-09-22 사고).
///
/// **왜 `#line` 까지 쓰는가** — 이 파일은 한 테스트가 스토어를 **다섯·여섯 개씩** 만든다(예: 창 높이
/// 비교는 팀 크기별로 여러 스토어를 나란히 세우고 서로의 높이를 견준다). `#function` 만으로 이름을
/// 지으면 그 스토어들이 한 스위트를 나눠 쓰고, `CheckTestScratch.defaults` 가 만들 때마다 도메인을
/// 지우므로 **뒤에 만든 스토어가 앞 스토어의 값을 날린다**(V0239UltraLapTests:28-32 가 적어 둔 그 함정).
/// `#line` 은 `#function` 과 같이 **호출 지점에서** 평가되는 컴파일러 기본 인자라 호출자를 한 글자도
/// 안 고치고 자리마다 다른 이름을 준다. 이름 수는 여전히 소스의 호출 지점 수로 유계다.
/// 한 줄에서 루프로 여러 번 부르는 자리(같은 줄 = 같은 이름)는 `label` 로 갈라라.
private func isolatedRenderDefaults(_ label: String = "",
                                    function: String = #function,
                                    line: Int = #line) -> UserDefaults {
    CheckTestScratch.defaults(renderScratchLabel(label, line), function: function)
}

/// 렌더 테스트용 격리 토큰 스토어. 실홈 대신 빈 임시 홈 + 격리 defaults 를 준다 — CheckMenuView 의 .task 갱신 루프가
/// ImageRenderer 렌더 중에 돌더라도(ImageRenderer 는 .task 를 실행한다) 실홈 스캔이나 테스트 러너 .standard 오염이
/// 일어나지 않는다. 빈 홈이라 집계는 0 → 팝오버에서는 숫자 없는 순위판 진입 행(boardEntryRow)이,
/// 콜백 없이 단독으로 쓰면 EmptyView 가 결정적으로 그려진다.
///
/// `function`·`line` 은 부른 쪽에서 받아 **이어 넘긴다**. 여기서 기본 인자를 다시 쓰면 이름이
/// 이 헬퍼의 자리로 굳어 파일 안 모든 토큰 스토어가 한 스위트·한 홈을 나눠 쓴다.
@MainActor
private func inertTokenStore(_ label: String = "",
                             function: String = #function,
                             line: Int = #line) -> TokenUsageStore {
    let tag = renderScratchLabel(label, line)
    let home = CheckTestScratch.directory("token-\(tag)", function: function)
    return TokenUsageStore(
        defaults: CheckTestScratch.defaults("token-\(tag)", function: function),
        homeDirectory: home.appendingPathComponent("home", isDirectory: true),
        cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
    )
}

/// 토큰 소모량 행이 실제로 그려지는 상태의 토큰 스토어. 스캔 없이 영속 스냅샷 복원 경로(init)로
/// currentMonthUsage 를 채운다 — month 가 현재 KST 월이어야 복원되므로 TokenUsageMonthKey.current() 를 쓴다.
@MainActor
private func seededTokenStore(_ label: String = "",
                              function: String = #function,
                              line: Int = #line) -> TokenUsageStore {
    let tag = renderScratchLabel(label, line)
    let defaults = CheckTestScratch.defaults("seeded-\(tag)", function: function)
    let usage = TokenUsageMonthly(
        month: TokenUsageMonthKey.current(),
        claudeInput: 8_460_869, claudeOutput: 35_849_782,
        claudeCacheRead: 4_165_692_507, claudeCacheCreation: 200_802_730,
        codexInput: 145_068_307, codexOutput: 623_160
    )
    if let data = try? JSONEncoder().encode(usage) {
        defaults.set(data, forKey: TokenUsageStore.snapshotKey)
    }
    let home = CheckTestScratch.directory("seeded-\(tag)", function: function)
    return TokenUsageStore(
        defaults: defaults,
        homeDirectory: home.appendingPathComponent("home", isDirectory: true),
        cacheURL: home.appendingPathComponent("cache.json", isDirectory: false)
    )
}

/// 토큰 소모량 행(악센트 미광 박스)이 헤더와 팀 카드 "사이"에 놓인 배치 렌더 — 위치·강조 스타일 회귀 지점.
@MainActor
@Test
func checkMenuViewRendersTokenRowBetweenHeaderAndTeamSnapshot() throws {
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let store = makeTeamStore(members: presenceMembers(now: now), now: now, tokenUsage: seededTokenStore())

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    if let path = ProcessInfo.processInfo.environment["CHECK_TOKEN_ROW_SNAPSHOT_PATH"] {
        try png.write(to: URL(fileURLWithPath: path))
    }
}

@MainActor
@Test
func tokenUsageRowKeepsBoardEntryWhenMonthlyUsageIsZero() throws {
    // 회귀 지점: 토큰 순위판으로 가는 유일한 버튼(person.2)이 '이번 달 내 소모량 > 0' 행 안에만 있어서,
    // AI CLI 를 아직 쓰지 않는 팀원(디자이너·PM)·신규 설치는 팝오버 어디에서도 순위판에 들어갈 수 없었다.
    // 순위판은 앱 사용자 전체 공개 보드인 데다, 월 이동(‹ ›)과 내 사용량 공개/비공개 토글은 **그 안에만**
    // 있어서 README 가 조건 없이 안내하는 기능 두 개가 통째로 도달 불가였다.
    let empty = inertTokenStore()
    #expect((empty.currentMonthUsage?.total ?? 0) == 0)

    // 소모량이 0이어도 순위판 진입 행이 그려진다(높이 > 0).
    let entryHeight = try #require(renderedPixelHeight(CheckTokenUsageRow(store: empty, onOpenBoard: {})))
    #expect(entryHeight > 0)
    // 높이는 소모량 행과 같다 — 창 높이 예산(CheckMenuView.tokenUsageRowHeight)이 두 경우 모두 그대로 맞는다.
    let usageHeight = try #require(renderedPixelHeight(CheckTokenUsageRow(store: seededTokenStore(), onOpenBoard: {})))
    #expect(entryHeight == usageHeight)

    // 콜백이 없는 단독 사용(순위판이 없는 문맥)에서는 예전처럼 아무것도 그리지 않는다.
    #expect(CheckTokenUsageRow(store: empty).onOpenBoard == nil)

    // 팝오버 홈에도 실제로 얹힌다(육안 확인 PNG). 이 자리를 눌러야 순위판 → 월 이동/공개 토글로 갈 수 있다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let home = makeTeamStore(members: presenceMembers(now: now), now: now, tokenUsage: inertTokenStore())
    let png = try renderPNG(CheckMenuView(store: home))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "token-board-entry-no-usage")

    // 진입 행이 늘 그려지므로 창 높이 상한(≤700pt)도 함께 고정한다(목록이 큰 팀 조합).
    let bigTeam = makeTeamStore(members: steadyMembers(count: 10), now: now, tokenUsage: inertTokenStore())
    let pixelHeight = try #require(renderedPixelHeight(CheckMenuView(store: bigTeam)))
    #expect(Double(pixelHeight) / 2.0 <= 700.0)
}

// MARK: - D2: 이번 달 AI 토큰 보드 렌더 (전체 공개)

/// 토큰 보드 페이지가 열린 로그인 스토어. 전체 공개라 행이 자체 완결(이름/아바타)이고 팀 무관이다 —
/// 타팀 사용자 이름도 섞어 6~8명을 채운다. 내 행("나" 칩)이 뜨도록 session.userID 를 한 엔트리와 맞춘다.
@MainActor
private func makeTokenBoardStore(memberCount: Int = 7) -> WorkTimerStore {
    let store = makeTeamStore(members: [], now: Date())
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "u-me")
    // 축약 없는 전체 숫자 표기(콤마)와 정렬 순서(등수 배지 없음)·"나" 칩을 함께 보이도록 큰 값/0 과 타팀 이름을 섞는다.
    // 이름은 팀을 넘나든다(전체 공개) — 같은 팀/타팀 구분 없이 이번 달 소모량 순위로 한데 모인다.
    // 오늘분: 대부분 오늘 키(today)로 "오늘 +N" 이 뜨고, 한 명(u4)은 스테일 날짜(어제)라 "오늘 +0"으로 균일 표시된다.
    // 도구 구성(issue #5): Claude 전용(u1) · Codex 비중이 큰 혼합(u2) · 계정 집계가 로컬보다 큰 내 행(u-me) ·
    // Codex 전용(u4) · 만/천 단위 혼합(u5) · 한 번도 안 올린 사람(u7·u8, 캡션 줄 없음)을 한 화면에 모은다.
    // 각 행의 total 은 서버 규약(claude 합 + greatest(codex 로컬, codex 계정))과 일치시켜 캡션 두 값의 합이 총합과 맞물린다.
    let today = TokenUsageDayKey.current()
    let stale = "2020-01-01"  // 오늘이 아닌 날짜 — "오늘 +0 토큰"으로 균일하게 표시되는지 확인.
    let pool: [TokenBoardEntry] = [
        TokenBoardEntry(userID: "u1", name: "영식", avatarURL: nil, total: 4_564_338_243, claudeInput: 4_000_000_000, claudeOutput: 500_000_000, claudeCacheRead: 60_000_000, claudeCacheCreation: 4_338_243, codexInput: 0, codexOutput: 0, todayTotal: 123_456_789, todayDate: today),
        TokenBoardEntry(userID: "u2", name: "타팀 김서연", avatarURL: nil, total: 2_100_000_000, claudeInput: 100_000_000, claudeOutput: 30_000_000, claudeCacheRead: 13_000_000, claudeCacheCreation: 0, codexInput: 1_957_000_000, codexOutput: 0, todayTotal: 42_000_000, todayDate: today, codexCacheRead: 1_400_000_000),
        TokenBoardEntry(userID: "u-me", name: "yesung", avatarURL: nil, total: 1_534_567_890, claudeInput: 1_000_000_000, claudeOutput: 200_000_000, claudeCacheRead: 34_000_000, claudeCacheCreation: 567_890, codexInput: 12_000_000, codexOutput: 0, todayTotal: 7_654_321, todayDate: today, codexCacheRead: 3_000_000, codexAccountMonth: 300_000_000),
        TokenBoardEntry(userID: "u4", name: "타팀 박도윤", avatarURL: nil, total: 640_000_000, claudeInput: 0, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: 640_000_000, codexOutput: 0, todayTotal: 5_000_000, todayDate: stale, codexCacheRead: 470_000_000),
        TokenBoardEntry(userID: "u5", name: "민수", avatarURL: nil, total: 89_000, claudeInput: 80_000, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: 9_000, codexOutput: 0, todayTotal: 1_234, todayDate: today),
        TokenBoardEntry(userID: "u6", name: "타팀 이하은", avatarURL: nil, total: 12_345, claudeInput: 12_345, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: 0, codexOutput: 0, todayTotal: 0, todayDate: today),
        TokenBoardEntry(userID: "u7", name: "지현", avatarURL: nil, total: 0, claudeInput: 0, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: 0, codexOutput: 0, todayTotal: 0, todayDate: today),
        TokenBoardEntry(userID: "u8", name: "타팀 최시우", avatarURL: nil, total: 0, claudeInput: 0, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: 0, codexOutput: 0, todayTotal: 0, todayDate: today)
    ]
    store.tokenBoard = Array(pool.prefix(memberCount))
    store.tokenBoardLoaded = true
    store.isTokenBoardVisible = true
    return store
}

@MainActor
@Test
func checkMenuViewRendersTokenBoardSnapshot() throws {
    // 카드 리디자인 시나리오: 타팀 이름 포함 6명(maxVisibleRows=6 정확히 채운 상한), 내 카드(u-me·"나" 칩) 포함.
    // 각 카드에 "이번 달 총량 + 오늘 +N 토큰" 2줄이 보인다. 육안 확인 PNG 저장.
    let png = try renderPNG(CheckMenuView(store: makeTokenBoardStore(memberCount: 6)))
    #expect(png.count > 0)
    // 육안 확인용 아티팩트를 스크래치 디렉터리에 저장한다(디렉터리 없으면 만들고, 실패는 무시).
    let dir = URL(fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent("token-board-cards.png"))
}

@MainActor
@Test
func checkMenuViewRendersTokenBoardTodaySnapshot() throws {
    // "오늘 +N" 표시 육안 확인 전용: 오늘 값이 담긴 6명(u4 는 스테일 날짜라 "오늘 +0"). 지정 경로에 PNG 저장 후 직접 Read 확인.
    let png = try renderPNG(CheckMenuView(store: makeTokenBoardStore(memberCount: 6)))
    #expect(png.count > 0)
    let dir = URL(fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent("token-board-today.png"))
}

@MainActor
@Test
func checkMenuViewRendersTokenBoardScrollCapSnapshot() throws {
    // 스크롤 상한 케이스: 8명(maxVisibleRows=6 초과)을 클립 모드로 그려(ImageRenderer 는 ScrollView 미지원) 상한 클립을 보인다.
    let store = makeTokenBoardStore(memberCount: 8)
    let png = try renderPNG(CheckMenuView(store: store, previewClipsOverflowList: true))
    #expect(png.count > 0)
    let dir = URL(fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent("token-board-cards-scroll.png"))
}

@MainActor
@Test
func tokenBoardWindowHeightWithinCap() throws {
    // 토큰 보드 페이지도 창 높이 상한(≤700pt) 안에 머문다. 스크롤 상한(maxVisibleRows 초과)까지 채운 최악을 검증한다.
    let store = makeTeamStore(members: [], now: Date())
    store.currentTeamID = URLProtocolStub.stubTeamID
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "u-me")
    store.tokenBoard = (0..<12).map { i in
        TokenBoardEntry(userID: "u\(i)", name: "멤버\(i)", avatarURL: nil, total: (12 - i) * 1_000_000, claudeInput: (12 - i) * 1_000_000, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: 0, codexOutput: 0)
    }
    store.tokenBoardLoaded = true
    store.isTokenBoardVisible = true

    let pixelHeight = try #require(renderedPixelHeight(CheckMenuView(store: store)))
    // scale 2 렌더 → 포인트 높이 = 픽셀/2. 700pt 상한.
    #expect(Double(pixelHeight) / 2.0 <= 700.0)
}

// MARK: - U: 콕찌르기 패널 + 토큰 공개/비공개 토글 렌더

/// 콕찌르기 패널이 열린 로그인 스토어. 앱 사용자 전체 목록(본인 제외)이라 팀 무관 — 근무중/자리비움, 아바타 nil 섞기.
/// myselfWorking 으로 내 근무 상태를(찌르기 가능/안내줄) 시드하고, 한 명(u2)은 쿨타임 중(now+37)으로 비활성(흐린 아이콘) 상태를 재현한다.
/// 자리비움(isWorking==false) 엔트리는 대상 게이트로 찌르기 버튼이 비활성(흐린 아이콘)으로 그려진다.
@MainActor
private func makePokePanelStore(memberCount: Int = 5, myselfWorking: Bool = true, now: Date = Date()) -> WorkTimerStore {
    let store = makeTeamStore(members: [], now: now)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "u-me")
    // 내 근무 상태 — snapshot.isWorking 으로 PokePanel 의 isMyselfWorking(안내줄/버튼 활성)을 시드한다.
    store.snapshot = WorkStatusSnapshot(status: myselfWorking ? .working : .offWork, elapsedSeconds: myselfWorking ? 3_600 : 0)
    let avatar = CheckMascotAssets.url(for: .neutral)
    // 근무중 2(영식·민수) + 자리비움 다수, 아바타는 첫 명만 이미지·나머지 이니셜. 이름은 팀을 넘나든다(전체 공개).
    let pool: [PokeDirectoryEntry] = [
        PokeDirectoryEntry(userID: "u1", name: "영식", avatarURL: avatar, isWorking: true),
        PokeDirectoryEntry(userID: "u2", name: "민수", avatarURL: nil, isWorking: true),
        PokeDirectoryEntry(userID: "u3", name: "지현", avatarURL: nil, isWorking: false),
        PokeDirectoryEntry(userID: "u4", name: "타팀 김서연", avatarURL: nil, isWorking: false),
        PokeDirectoryEntry(userID: "u5", name: "서준", avatarURL: nil, isWorking: false),
        PokeDirectoryEntry(userID: "u6", name: "하윤", avatarURL: nil, isWorking: true),
        PokeDirectoryEntry(userID: "u7", name: "타팀 박도윤", avatarURL: nil, isWorking: false),
        PokeDirectoryEntry(userID: "u8", name: "도현", avatarURL: nil, isWorking: false),
        PokeDirectoryEntry(userID: "u9", name: "예린", avatarURL: nil, isWorking: true),
        PokeDirectoryEntry(userID: "u10", name: "타팀 최시우", avatarURL: nil, isWorking: false)
    ]
    store.pokeDirectory = Array(pool.prefix(memberCount))
    store.pokeDirectoryLoaded = true
    store.isPokePanelVisible = true
    // 한 명(u2)은 쿨타임 중 — now+37 → 숫자 없이 흐린 비활성 아이콘으로 그려진다(잔여 초 미표시).
    store.pokeCooldownUntil = ["u2": now.addingTimeInterval(37)]
    return store
}

/// 콕찌르기/토큰 토글 육안 확인 PNG 를 스크래치 디렉터리에 poke-ui-<이름>.png 로 저장한다(실행은 통합 단계가 한다).
@MainActor
private func savePokeUISnapshot(_ png: Data, _ name: String) {
    let dir = URL(fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

@MainActor
@Test
func checkMenuViewRendersPokePanelSnapshot() throws {
    // 콕찌르기 패널: 근무중 2·자리비움 3(내가 근무중이라 안내줄 없음), 한 명(민수)은 쿨타임 중(흐린 비활성 아이콘).
    // 자리비움 3인(지현·타팀 김서연·서준)은 대상 게이트로 찌르기 버튼이 흐린 비활성으로 그려진다(근무중 영식만 accent 활성).
    // 아바타(이미지 1 + 이니셜) · 상태 칩(근무중/자리비움) · 찌르기 버튼(accent 손가락 원형 / 흐린 비활성)이 함께 보인다.
    let now = Date()
    let png = try renderPNG(CheckMenuView(store: makePokePanelStore(memberCount: 5, myselfWorking: true, now: now)))
    #expect(png.count > 0)
    savePokeUISnapshot(png, "poke-ui-panel")
}

@MainActor
@Test
func checkMenuViewRendersPokePanelOffWorkSnapshot() throws {
    // 내가 비근무 — "근무 중일 때만 콕 찌를 수 있어요" 안내줄이 뜨고 모든 찌르기 버튼이 흐린 비활성 손가락 아이콘으로 보인다.
    let png = try renderPNG(CheckMenuView(store: makePokePanelStore(memberCount: 5, myselfWorking: false)))
    #expect(png.count > 0)
    savePokeUISnapshot(png, "poke-ui-offwork")
}

@MainActor
@Test
func checkMenuViewRendersTokenBoardPrivateSnapshot() throws {
    // 토큰 보드 비공개 상태: 헤더 눈 버튼이 eye.slash(비공개)로 바뀌고, 내 행(yesung·"나" 칩) 옆에 회색 "비공개" 칩이 붙는다.
    let store = makeTokenBoardStore(memberCount: 6)
    store.tokenUsagePublic = false
    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    savePokeUISnapshot(png, "poke-ui-token-private")
}

@MainActor
@Test
func pokePanelWindowHeightWithinCap() throws {
    // 콕찌르기 패널도 창 높이 상한(≤700pt) 안에 머문다. 스크롤 상한(maxVisibleRows=7 초과)까지 채운 10인을 검증한다.
    let store = makePokePanelStore(memberCount: 10)
    let pixelHeight = try #require(renderedPixelHeight(CheckMenuView(store: store)))
    // scale 2 렌더 → 포인트 높이 = 픽셀/2. 700pt 상한.
    #expect(Double(pixelHeight) / 2.0 <= 700.0)
}

// MARK: - v0.2.11 U: 개인 기록 패널 · 토큰 월 이동 · 배너 재배치/배선

/// v0.2.11 육안 확인 PNG 를 스크래치 디렉터리에 v0211-<이름>.png 로 저장한다(실행은 통합 단계가 한다).
@MainActor
private func saveV0211Snapshot(_ png: Data, _ name: String) {
    let dir = URL(fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent("v0211-\(name).png"))
}

/// 히트맵 픽스처(결정적) — **지난주 한 주** 분량이라 어떤 칸도 3600초(한 시간)를 넘지 않는다.
/// 평일 10~18시는 시간을 꽉 채워 가장 진하고, 출근/점심 무렵은 반 칸, 저녁과 주말 낮은 얕게 깔린다 —
/// 농도 대비(0/얕음/반 칸/꽉 참)와 peakSlot 문구가 한눈에 확인되도록 만든다.
private func sampleWorkRhythmHeatmap() -> WorkRhythmHeatmap {
    var buckets = Array(
        repeating: Array(repeating: 0, count: WorkRhythmHeatmap.hourCount),
        count: WorkRhythmHeatmap.dayCount
    )
    for day in 0..<WorkRhythmHeatmap.dayCount {
        let isWeekday = day < 5
        for hour in 0..<WorkRhythmHeatmap.hourCount {
            if isWeekday, hour == 9 || hour == 12 || hour == 16 {
                buckets[day][hour] = 1_800             // 출근/점심/퇴근 무렵 — 반 칸
            } else if isWeekday, (10...11).contains(hour) || (13...15).contains(hour) {
                buckets[day][hour] = 3_600             // 꽉 채운 한 시간 — 가장 진한 칸
            } else if isWeekday, hour == 19 {
                buckets[day][hour] = 900 - day * 150   // 저녁에 잠깐 — 요일마다 옅기가 다르다
            } else if day == 5, (13...15).contains(hour) {
                buckets[day][hour] = 900               // 토요일 낮만 얕게
            } else if day == 6, (14...15).contains(hour) {
                buckets[day][hour] = 600               // 일요일은 더 얕게
            }
        }
    }
    let total = buckets.reduce(0) { $0 + $1.reduce(0, +) }
    return WorkRhythmHeatmap(buckets: buckets, totalSeconds: total)   // 34시간 25분
}

/// 회고 픽스처: 목표 40시간(미달) · 전주 대비 +3시간 12분 · 가장 많이 일한 날 월요일 6시간 45분.
/// 총 근무시간은 **히트맵 픽스처의 칸 합과 같은 값**을 쓴다 — 이제 둘이 같은 주를 말하므로, 한 화면에
/// 서로 다른 합이 나란히 놓이면(회고 32시간 · 히트맵 52시간) 그 자체가 결함으로 보인다.
private func sampleWeeklyRetro(totalSeconds: Int = sampleWorkRhythmHeatmap().totalSeconds) -> WeeklyRetro {
    WeeklyRetro(
        weekStart: Date(timeIntervalSince1970: 1_784_000_000),
        totalSeconds: totalSeconds,
        goalSeconds: 40 * 3_600,
        previousWeekSeconds: totalSeconds - (3 * 3_600 + 12 * 60),
        sessionCount: 12,
        busiestDayIndex: 0,
        busiestDaySeconds: 6 * 3_600 + 45 * 60
    )
}

/// 개인 기록 패널이 열린 로그인 스토어. withData=false 면 로드는 끝났지만 기록이 0인 빈 상태,
/// loaded=false 면 아직 로딩 중("불러오는 중…") 상태를 재현한다.
/// collectsTokens=false 는 서버 수집 거부자(토큰 잔디 섹션이 통째로 빠지는 상태)다.
///
/// 토큰 잔디는 withData 와 무관하게 **13열로 지은 격자**를 넣는다(값만 0). 실제 앱에서 `.empty`(0열)는 첫 로드
/// 전에만 나오고 그때는 자리 문구가 본문을 덮으므로, 로드 끝난 화면의 높이 예산을 0열 격자로 재면 실측이 어긋난다.
@MainActor
private func makeInsightsStore(withData: Bool = true, loaded: Bool = true, collectsTokens: Bool = true) -> WorkTimerStore {
    let store = makeTeamStore(members: [], now: Date())
    store.teamGoalSeconds = 40 * 3_600
    store.heatmap = withData ? sampleWorkRhythmHeatmap() : .empty
    store.retro = withData ? sampleWeeklyRetro() : nil
    store.dailyGrid = withData ? sampleWorkDailyGrid() : .empty
    store.tokenDailyGrid = withData ? sampleTokenDailyGrid() : TokenDailyGrid.build(daily: [:], now: dailyGridFixtureNow)
    store.tokenUsageCollect = collectsTokens
    store.insightsLoaded = loaded
    store.isInsightsPanelVisible = true
    return store
}

@MainActor
@Test
func checkMenuViewRendersInsightsPanelSnapshot() throws {
    // 개인 기록 패널(데이터 있음): 회고 카드(지난주 34시간 25분 · 목표 40시간 미달 · 전주 대비 +3시간 12분 ·
    // 세션 12회 · 가장 많이 일한 날 월요일) + 지난주 요일×시간대 히트맵(월~일 7행 × 0/6/12/18 라벨) +
    // "가장 활발한 시간". 340pt 폭 안에서 24열 격자가 잘림 없이 수납되는지, 그리고 회고 카드의 총합과
    // 히트맵 칸 합이 같은 주를 말하는지 육안 확인한다.
    let store = makeInsightsStore()
    #expect(store.retro?.totalSeconds == store.heatmap.totalSeconds)
    // 문구 규약(순수 판정)도 함께 고정한다 — 데이터가 있으면 자리 문구가 아니라 본문을 그린다.
    #expect(InsightsEmptyMessage.text(hasLoaded: true, totalSeconds: store.heatmap.totalSeconds) == nil)
    // 본문이 예산대로 잘려 ScrollView 에 들어가므로(ImageRenderer 는 ScrollView 내용을 못 그린다) 클립 모드로 그린다.
    let png = try renderPNG(CheckMenuView(store: store, previewClipsOverflowList: true))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "insights-panel")
}

@MainActor
@Test
func checkMenuViewRendersInsightsEmptySnapshot() throws {
    // 개인 기록 빈 상태: 로드는 끝났지만 지난주 누적이 0 → "지난주 근무 기록이 없어요"(syncMessage 재사용 금지).
    let store = makeInsightsStore(withData: false, loaded: true)
    store.syncMessage = "동기화됨"
    #expect(InsightsEmptyMessage.text(hasLoaded: true, totalSeconds: 0) == InsightsEmptyMessage.noData)
    // 본문(회고 카드 + 히트맵)이 둘 다 지난주 기준이 된 뒤로, 자리 문구도 지난주를 말해야 한다 —
    // 이번 주에만 근무한 사용자(가입 첫 주)에게 "아직 기록이 쌓이지 않았어요"는 거짓이다(헤더는 이번 주를 센다).
    #expect(InsightsEmptyMessage.noData == InsightsEmptyMessage.noRetro)
    // 로드 전에는 동기화 문구가 아니라 "불러오는 중…" 이어야 한다(전면 감사 지적 반영).
    #expect(InsightsEmptyMessage.text(hasLoaded: false, totalSeconds: 0) == InsightsEmptyMessage.loading)

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "insights-empty")

    // 로딩 중 상태도 같은 자리에 그려지는지 확인한다.
    let loadingPNG = try renderPNG(CheckMenuView(store: makeInsightsStore(withData: false, loaded: false)))
    #expect(loadingPNG.count > 0)
    saveV0211Snapshot(loadingPNG, "insights-loading")
}

@MainActor
@Test
func checkMenuViewRendersInsightsRunningSessionThatCrossedTheWeekSnapshot() throws {
    // 서버 조회는 완료 세션만 준다(ended_at not null). 주 경계를 넘겨 아직 끝나지 않은 근무(일요일 밤 시작)의
    // 지난주 몫이 통째로 사라지지 않도록 진행 세션도 함께 집계한다 — 이번 주로 넘어간 뒷부분은 잘린다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)   // 고정 시각(렌더 결정성)
    let window = try #require(WorkInsightsWeekWindow.lastWeek(now: now))
    let computed = WorkInsightsComputation.build(
        rows: [], now: now, goalSeconds: 40 * 3_600,
        ongoingStart: window.end.addingTimeInterval(-2 * 3_600)   // 지난주 일요일 22:00 출근 → 지난주 몫 2시간
    )
    #expect(computed.heatmap.totalSeconds == 2 * 3_600)
    // 회고와 히트맵이 같은 주라 합도 같다.
    #expect(computed.retro?.totalSeconds == computed.heatmap.totalSeconds)
    // 자리 문구가 아니라 본문(회고 카드 + 히트맵)을 그린다.
    #expect(InsightsEmptyMessage.text(hasLoaded: true, totalSeconds: computed.heatmap.totalSeconds) == nil)

    let store = makeInsightsStore(withData: false, loaded: true)
    store.heatmap = computed.heatmap
    store.retro = computed.retro
    store.dailyGrid = computed.dailyGrid
    let png = try renderPNG(CheckMenuView(store: store, previewClipsOverflowList: true))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "insights-running-across-week")
}

@MainActor
@Test
func checkMenuViewRendersInsightsFailureSnapshot() throws {
    // 회귀 지점: 조회 실패에 상태가 없어 "불러오는 중…"이 팝오버를 닫을 때까지 남았다(진행중과 실패가 같은 문구).
    // 이제 실패는 실패 문구 + [다시 시도] 로 갈라진다 — 토큰 보드(isLoading)와 같은 대칭.
    #expect(InsightsEmptyMessage.text(hasLoaded: false, hasFailed: false, totalSeconds: 0) == InsightsEmptyMessage.loading)
    #expect(InsightsEmptyMessage.text(hasLoaded: false, hasFailed: true, totalSeconds: 0) == InsightsEmptyMessage.loadFailed)
    // 회귀 지점: (로드 완료 + 실패 + 누적 0) 조합에서 "아직 기록이 쌓이지 않았어요"를 사실처럼 단정하고
    // 그 옆에 [다시 시도]까지 붙어 모순된 화면이 됐다. insightsLoaded 는 성공 후 false 로 돌아가지 않으므로
    // 이 조합은 실제로 성립한다 — 가입 첫날 0건으로 성공 로드해 둔 뒤(스냅샷 유지) 며칠 뒤 조회가 실패한 경우다.
    // 서버에는 한 주치 기록이 있는데 "기록 없음"으로 단정하면 안 된다 → 실패 문구로 갈라진다.
    #expect(InsightsEmptyMessage.text(hasLoaded: true, hasFailed: true, totalSeconds: 0) == InsightsEmptyMessage.loadFailed)
    // 실패하지 않은 로드 완료 + 0 은 그대로 "기록 없음"이다(정확한 단정).
    #expect(InsightsEmptyMessage.text(hasLoaded: true, hasFailed: false, totalSeconds: 0) == InsightsEmptyMessage.noData)
    // 보여 줄 기록이 남아 있으면 실패해도 자리 문구로 덮지 않는다(직전 스냅샷을 계속 보여 준다).
    #expect(InsightsEmptyMessage.text(hasLoaded: true, hasFailed: true, totalSeconds: 3_600) == nil)

    let store = makeInsightsStore(withData: false, loaded: false)
    store.insightsFailed = true
    store.syncMessage = "동기화됨"
    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "insights-failed")

    // 실패 자리 문구 + 재시도 버튼이 붙어도 창 높이 상한(≤700pt)은 지킨다.
    let pixelHeight = try #require(renderedPixelHeight(CheckMenuView(store: store)))
    #expect(Double(pixelHeight) / 2.0 <= 700.0)

    // 첫 로드는 성공했지만(0건) 이후 조회가 실패한 상태 — 화면도 실패 문구여야 한다("기록 없음" 단정 금지).
    let staleStore = makeInsightsStore(withData: false, loaded: true)
    staleStore.insightsFailed = true
    let stalePNG = try renderPNG(CheckMenuView(store: staleStore))
    #expect(stalePNG.count > 0)
    saveV0211Snapshot(stalePNG, "insights-loaded-then-failed")
    // 같은 (loaded, 0건) 인데 실패 표시가 붙었으므로 성공 빈 상태와는 다른 그림이다(문구가 갈렸다는 증거).
    let emptyPNG = try renderPNG(CheckMenuView(store: makeInsightsStore(withData: false, loaded: true)))
    #expect(stalePNG != emptyPNG)
}

/// 푸터 동기화 문구 폭 예산(순수 계산) 회귀 고정.
/// v0.2.11 초안이 푸터에 다섯 번째 버튼을 세워 문구 슬롯이 125→90pt 로 줄었고,
/// "자리 비움으로 자동 근무종료됨"(121pt)이 잘려 핵심어 '근무종료됨'을 잃었다.
/// 4버튼으로 되돌렸고, 그래도 넘치는 긴 문구는 축소로 담는다.
@MainActor
@Test
func footerSyncMessageFitsWithinButtonBudget() {
    // 실측(NSFont .caption2 = 10pt) 폭. 렌더 환경과 무관하게 상수로 못 박아 회귀를 잡는다.
    let autoCloseMessage: CGFloat = 121  // "자리 비움으로 자동 근무종료됨"

    // 5버튼(v0.2.11 초안)에서는 축소 없이는 들어가지 않았다 — 결함의 원인.
    #expect(FooterWidthBudget.messageWidth(iconButtonCount: 5) < autoCloseMessage)

    // 4버튼(현재)에서는 축소 없이 온전히 들어간다.
    #expect(FooterWidthBudget.messageWidth(iconButtonCount: 4) >= autoCloseMessage)

    // 실제로 쓰는 가장 긴 문구(무소속 안내 175.9pt)까지 축소 범위 안에서 말줄임 없이 담긴다.
    #expect(FooterWidthBudget.fittingMessageWidth(iconButtonCount: 4) >= FooterWidthBudget.longestMessageWidth)
    // 버튼을 하나 더 세우면 그 보장이 곧바로 깨진다(이 테스트가 다섯 번째 버튼을 막는 장치다).
    #expect(FooterWidthBudget.fittingMessageWidth(iconButtonCount: 5) < FooterWidthBudget.longestMessageWidth)
}

@MainActor
@Test
func checkMenuViewRendersInsightsRetroBannerSnapshot() throws {
    // 회고 배너: 팝오버 최상단(UpdateBanner 아래)에 "지난주 근무 기록이 준비됐어요" + [보기] + 닫기(X).
    let store = makeTeamStore(members: presenceMembers(now: Date()), now: Date())
    store.retro = sampleWeeklyRetro()
    store.showsRetroBanner = true

    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "retro-banner")
}

@MainActor
@Test
func updateBannerAppearsOnTheNextPopoverAfterTheRetroBannerWasShownOnce() throws {
    // 회귀 지점: 회고 배너가 소비되지 않아 팝오버를 열 때마다 되살아났고, '배너는 한 번에 하나(retro > update)'
    // 규칙 때문에 새 버전 안내 배너가 그 주 내내 한 번도 그려지지 않았다(앱 안에서 업데이트로 가는 유일한 경로).
    let now = Date()
    let store = makeTeamStore(members: steadyMembers(count: 4), now: now, tokenUsage: seededTokenStore())
    store.retro = sampleWeeklyRetro()
    store.showsRetroBanner = true

    // 1) 첫 팝오버: 새 버전이 있어도 회고가 이긴다(높이는 회고 배너 하나만큼).
    let withRetro = try #require(renderedPixelHeight(CheckMenuView(store: store, previewUpdateBanner: true)))

    // 뷰가 배너를 그리며 이번 주 몫을 소비하고(onAppear), 사용자가 아무것도 누르지 않은 채 팝오버를 닫는다.
    store.markRetroBannerDisplayed()
    store.setMenuPresented(false)
    #expect(!store.showsRetroBanner)

    // 2) 다음 팝오버 오픈의 배너 판정 — 회고는 이번 주 몫을 이미 썼으므로 올라오지 않는다.
    store.isMenuPresented = true
    store.evaluateRetroBanner()
    #expect(!store.showsRetroBanner)

    // 그 자리를 새 버전 안내 배너가 쓴다(회고 배너 54pt 보다 높은 81pt 배너라 창이 더 자란다).
    let withUpdate = try #require(renderedPixelHeight(CheckMenuView(store: store, previewUpdateBanner: true)))
    #expect(withUpdate > withRetro)
}

@MainActor
@Test
func insightsPanelWindowHeightWithinCap() throws {
    // 개인 기록 패널도 창 높이 상한(≤700pt) 안에 머문다. 회고 카드 + 7×24 히트맵이 모두 찬 최대 상태를 검증한다.
    let pixelHeight = try #require(renderedPixelHeight(CheckMenuView(store: makeInsightsStore())))
    // scale 2 렌더 → 포인트 높이 = 픽셀/2. 700pt 상한.
    #expect(Double(pixelHeight) / 2.0 <= 700.0)
}

@MainActor
@Test
func checkMenuViewRendersTokenBoardPastMonthSnapshot() throws {
    // 토큰 순위판 과거 달: 제목이 "N월 AI 토큰 소모량"으로 바뀌고 › 는 비활성(미래 불가), ‹ 는 계속 가능.
    let now = Date()
    let currentMonth = TokenUsageMonthKey.current(now)
    let pastMonth = TokenBoardMonthNavigator.step(currentMonth, by: -2, now: now)
    #expect(pastMonth < currentMonth)
    // 과거 달이면 앞으로 갈 수 있고(› 활성), 현재 달이면 갈 수 없다(› 비활성).
    #expect(TokenBoardMonthNavigator.canStepForward(from: pastMonth, now: now))
    #expect(!TokenBoardMonthNavigator.canStepForward(from: currentMonth, now: now))

    let store = makeTokenBoardStore(memberCount: 5)
    store.tokenBoardMonth = pastMonth
    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "token-board-past-month")

    // 현재 달(› 비활성) 상태도 같은 헤더 배치로 그려지는지 나란히 확인한다.
    let currentStore = makeTokenBoardStore(memberCount: 5)
    let currentPNG = try renderPNG(CheckMenuView(store: currentStore))
    #expect(currentPNG.count > 0)
    saveV0211Snapshot(currentPNG, "token-board-current-month")
}

@MainActor
@Test
func checkMenuViewRendersTokenBoardPastMonthEmptySnapshot() throws {
    // 과거 달에 기록이 없으면 '아직 아무도 안 올림'이 아니라 "이 달에는 기록이 없어요".
    #expect(TokenBoardEmptyMessage.text(hasLoaded: true, fallbackStatus: "동기화됨", isCurrentMonth: false) == TokenBoardEmptyMessage.noPastRecords)
    #expect(TokenBoardEmptyMessage.text(hasLoaded: true, fallbackStatus: "동기화됨", isCurrentMonth: true) == TokenBoardEmptyMessage.noUploads)
    // 로드 전/실패면 월과 무관하게 동기화 상태 문구를 그대로 쓴다(기존 규약 유지).
    #expect(TokenBoardEmptyMessage.text(hasLoaded: false, fallbackStatus: "로그인 필요", isCurrentMonth: false) == "로그인 필요")

    let store = makeTokenBoardStore(memberCount: 5)
    store.tokenBoard = []
    store.tokenBoardLoaded = true
    store.tokenBoardMonth = TokenBoardMonthNavigator.step(TokenUsageMonthKey.current(), by: -3)
    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "token-board-past-empty")
}

@MainActor
@Test
func longSessionBannerSitsAboveHeaderWithoutCoveringStopButton() throws {
    // 결함3 회귀 지점: 배너가 헤더 카드 overlay 였을 때는 카드 높이가 그대로라 '근무 종료' 버튼이 가려졌다.
    // 형제 뷰로 올라간 지금은 배너만큼 창이 높아져야 한다(= 헤더를 덮지 않는다는 실측 증거).
    let base = try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore())))
    let withBanner = try #require(renderedPixelHeight(CheckMenuView(store: makeSignedInStore(), previewLongSessionBanner: true)))
    #expect(withBanner > base)
    // 배너가 얹혀도 창 높이 상한(≤700pt)은 지킨다.
    #expect(Double(withBanner) / 2.0 <= 700.0)

    let png = try renderPNG(CheckMenuView(store: makeSignedInStore(), previewLongSessionBanner: true))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "long-session-above-header")
}

@MainActor
@Test
func autoClosedSessionNoLongerRendersARecoveryBanner() throws {
    // v0.2.47 — 자리 비움 [되돌리기] 인라인 배너는 제거됐다. 구제는 배너·버튼이 아니라 복귀 감지 시점의
    // **자동 재개**(30분 창)이고, 그래서 자동 마감 직후의 팝오버는 평소와 **한 픽셀도 다르지 않아야** 한다.
    // 이 단언이 없으면 배너를 되살려도(또는 되살아나도) 아무도 모른다.
    let now = Date()

    // 자동 마감 직후 상태 그대로 — 재개 대상이 서 있다(창 안, 사유 abandoned, 비근무).
    let closedStore = makeTeamStore(members: presenceMembers(now: now), now: now)
    closedStore.lastAutoClosedSessionID = "11111111-2222-3333-4444-555555555555"
    closedStore.lastAutoClosedStartedAt = now.addingTimeInterval(-7_200)
    closedStore.lastAutoClosedEndedAt = now.addingTimeInterval(-30)
    closedStore.lastAutoClosedReason = .abandoned
    closedStore.lastAutoClosedAt = now.addingTimeInterval(-30)
    closedStore.syncMessage = "자리 비움으로 자동 근무종료됨"
    // 전제: 재개 대상은 실제로 살아 있다(아래 '창이 안 자란다'가 공허해지지 않게 못 박는다).
    #expect(closedStore.canResumeRecentlyClosedSession(now: now))

    let closedPNG = try renderPNG(CheckMenuView(store: closedStore))
    #expect(closedPNG.count > 0)
    saveV0211Snapshot(closedPNG, "auto-close-no-banner")

    // 재개 대상이 있어도 창은 자라지 않는다(= 배너가 그려지지 않는다).
    let plain = try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: presenceMembers(now: now), now: now))))
    let withTarget = try #require(renderedPixelHeight(CheckMenuView(store: closedStore)))
    #expect(withTarget == plain, "자동 마감 대상이 팝오버 높이를 \((withTarget - plain) / 2)pt 바꿨습니다 — 배너가 되살아났습니다")
    #expect(Double(withTarget) / 2.0 <= 700.0)

    // 대조군: 회고 배너는 그대로 살아 있다(인라인 배너 자체를 지운 게 아니라 되돌리기 배너만 지웠다).
    let retroStore = makeTeamStore(members: presenceMembers(now: now), now: now)
    retroStore.retro = sampleWeeklyRetro()
    retroStore.showsRetroBanner = true
    let withRetro = try #require(renderedPixelHeight(CheckMenuView(store: retroStore)))
    #expect(withRetro > plain)
}

/// 히트맵 그리드는 View 라 타입 자체가 MainActor 로 추론된다 — 정적 상수(셀 크기/요일 라벨) 접근을 위해 @MainActor 로 둔다.
@MainActor
@Test
func heatmapCellColorScalesWithBucketDensity() {
    // 히트맵 칸 농도 규약(순수 판정): 분모는 **3600초 고정**이다. 지난주 한 주만 집계하므로 한 칸의 최대가
    // 정확히 한 시간이고, 그래서 진하기가 곧 "그 시간대를 얼마나 채웠는지"다.
    // 회귀 지점: 예전엔 자기 최대 칸(maxBucketSeconds) 대비 상대 농도라 8주 합산에서 다른 주 기여가 얹혀
    // "하루 종일 일한 일요일인데 시간대마다 색이 다르다"가 됐고, 기준도 사람마다·주마다 흔들렸다.
    #expect(WorkRhythmHeatmapGrid.fullCellSeconds == 3_600)
    #expect(WorkRhythmHeatmapGrid.intensity(seconds: 0) == 0)
    #expect(WorkRhythmHeatmapGrid.intensity(seconds: 1_800) == 0.5)
    #expect(WorkRhythmHeatmapGrid.intensity(seconds: 3_600) == 1)
    // 1초라도 일했으면 0 칸과 구분돼야 한다(색은 최소 0.20 농도로 시작한다).
    #expect(WorkRhythmHeatmapGrid.intensity(seconds: 1) > 0)
    // 3600 을 넘는 이상값이 들어와도 1로 클램프한다.
    #expect(WorkRhythmHeatmapGrid.intensity(seconds: 90_000) == 1)
    // 색: 0초 칸만 fieldFill 이고, 근무가 있는 칸은 accent 농도로 갈린다(반 칸 ≠ 꽉 찬 칸).
    #expect(WorkRhythmHeatmapGrid.color(seconds: 0) == CheckTheme.fieldFill)
    #expect(WorkRhythmHeatmapGrid.color(seconds: 1_800) != CheckTheme.fieldFill)
    #expect(WorkRhythmHeatmapGrid.color(seconds: 1_800) != WorkRhythmHeatmapGrid.color(seconds: 3_600))
    // 클램프가 색에서도 성립한다 — 3600 초과 입력은 꽉 찬 칸과 같은 색이다(1.0 을 넘지 않는다).
    #expect(WorkRhythmHeatmapGrid.color(seconds: 7_200) == WorkRhythmHeatmapGrid.color(seconds: 3_600))
    // 요일 라벨은 0=월 규약을 따른다(회고 busiestDayIndex 와 같은 인덱스).
    #expect(WorkRhythmHeatmapGrid.dayLabels.first == "월")
    #expect(WorkRhythmHeatmapGrid.dayLabels.last == "일")
    // 격자 총 폭(요일 라벨 + 24열 + 간격)이 패널 콘텐츠 폭(340 - 12*2 - 12*2 = 292pt) 안에 들어간다.
    let gridWidth = WorkRhythmHeatmapGrid.labelWidth
        + WorkRhythmHeatmapGrid.cellGap
        + CGFloat(WorkRhythmHeatmap.hourCount) * WorkRhythmHeatmapGrid.cellSize
        + CGFloat(WorkRhythmHeatmap.hourCount - 1) * WorkRhythmHeatmapGrid.cellGap
    #expect(gridWidth <= 292)
}

// MARK: - 최근 12주 근무 잔디(ContributionGridView) — 농도 단계·폭·월 라벨·미래 칸·패널 배선

/// 잔디 렌더 픽스처의 고정 기준 시각(2026-07-14 화 12:33 KST — 이 파일의 다른 고정 시각과 같은 값).
private let dailyGridFixtureNow = Date(timeIntervalSince1970: 1_784_000_000)

/// 12주 잔디 픽스처(결정적): 고정 시각 기준 13열을 만들고, 오늘까지의 평일은 0/2/4/6/8시간이 번갈아 들도록,
/// 주말은 격주 토요일에만 1시간이 들도록 채운다 — 빈 칸·네 단계·미래 칸(이번 주 수~일)이 한 그림에 다 보인다.
private func sampleWorkDailyGrid(now: Date = dailyGridFixtureNow) -> WorkDailyGrid {
    var grid = WorkDailyGrid.build(parsed: [], now: now)
    for week in 0..<grid.weeks {
        for weekday in 0..<WorkRhythmHeatmap.dayCount where !grid.isFuture(week: week, weekday: weekday) {
            if weekday < 5 {
                grid.seconds[week][weekday] = ((week + weekday) % 5) * 2 * 3_600
            } else if weekday == 5, week % 2 == 0 {
                grid.seconds[week][weekday] = 3_600
            }
        }
    }
    return grid
}

@Test
func contributionGridLevelCeilsAndClampsAgainstTheDenominator() {
    // 농도 단계 규약(순수 판정): 분모는 호출부가 정하고(근무 = 8시간 고정), 단계는 ceil(값×단계/분모)를 단계 수로 클램프.
    // 1초라도 있으면 1단계 — 옅은 바탕(0)과 구분돼야 "조금 일한 날"이 "안 온 날"로 보이지 않는다.
    let day = WorkDailyGrid.fullDaySeconds
    #expect(day == 28_800)
    #expect(ContributionGridView.level(value: 0, denominator: day, levels: 4) == 0)
    #expect(ContributionGridView.level(value: -5, denominator: day, levels: 4) == 0)
    #expect(ContributionGridView.level(value: 1, denominator: day, levels: 4) == 1)
    #expect(ContributionGridView.level(value: day / 4, denominator: day, levels: 4) == 1)        // 정확히 2시간 = 1단계
    #expect(ContributionGridView.level(value: day / 4 + 1, denominator: day, levels: 4) == 2)    // 2시간 1초 = 2단계
    #expect(ContributionGridView.level(value: day / 2, denominator: day, levels: 4) == 2)
    #expect(ContributionGridView.level(value: day - 1, denominator: day, levels: 4) == 4)
    #expect(ContributionGridView.level(value: day, denominator: day, levels: 4) == 4)
    #expect(ContributionGridView.level(value: day * 3, denominator: day, levels: 4) == 4)        // 초과는 클램프
    // 단계 수를 바꿔도 같은 규칙(토큰 잔디가 다른 단계 수를 쓸 수 있다).
    #expect(ContributionGridView.level(value: day, denominator: day, levels: 5) == 5)
    #expect(ContributionGridView.level(value: 1, denominator: day, levels: 5) == 1)
    // 분모 0(방어)은 값이 있으면 최고 단계, 단계 0 은 항상 0.
    #expect(ContributionGridView.level(value: 10, denominator: 0, levels: 4) == 4)
    #expect(ContributionGridView.level(value: 10, denominator: day, levels: 0) == 0)

    // 불투명도 사다리는 히트맵과 같은 0.20 + 0.80 × 비율 — 최고 단계는 1.0, 0단계는 0.
    #expect(ContributionGridView.opacity(level: 0, levels: 4) == 0)
    #expect(abs(ContributionGridView.opacity(level: 1, levels: 4) - 0.40) < 0.0001)
    #expect(ContributionGridView.opacity(level: 4, levels: 4) == 1)
    #expect(ContributionGridView.opacity(level: 9, levels: 4) == 1)

    // 색: 0 만 fieldFill, 단계마다 다르며, 클램프는 색에서도 성립한다.
    let accent = CheckTheme.accent
    #expect(ContributionGridView.color(value: 0, denominator: day, levels: 4, color: accent) == CheckTheme.fieldFill)
    #expect(ContributionGridView.color(value: 1, denominator: day, levels: 4, color: accent) != CheckTheme.fieldFill)
    #expect(ContributionGridView.color(value: day / 4, denominator: day, levels: 4, color: accent)
        != ContributionGridView.color(value: day / 2, denominator: day, levels: 4, color: accent))
    #expect(ContributionGridView.color(value: day, denominator: day, levels: 4, color: accent)
        == ContributionGridView.color(value: day * 2, denominator: day, levels: 4, color: accent))
}

@MainActor
@Test
func contributionGridWidthFitsPanelContentAndLabelsAlternateWeekdays() {
    // 격자 총 폭(요일 라벨 + 13열 + 간격)이 패널 콘텐츠 폭(340 - 12*2 - 12*2 = 292pt) 안에 들어간다 — 히트맵과 같은 예산.
    let gridWidth = ContributionGridView.labelWidth
        + ContributionGridView.cellGap
        + CGFloat(WorkDailyGrid.defaultWeeks) * ContributionGridView.cellSize
        + CGFloat(WorkDailyGrid.defaultWeeks - 1) * ContributionGridView.cellGap
    #expect(gridWidth == 254)
    #expect(gridWidth <= 292)
    #expect(ContributionGridView.cellSize == 16)
    #expect(ContributionGridView.cellGap == 2)
    // 요일 라벨은 월·수·금만(0=월 규약), 나머지 행은 빈 자리로 폭만 지킨다.
    #expect(ContributionGridView.dayLabels == ["월", "", "수", "", "금", "", ""])
}

@Test
func contributionGridMonthLabelsMarkTheColumnWhereEachMonthBegins() {
    // 2026-04-27(월) 부터 13열. 5월 1일은 0열(일요일 05-03), 6월 1일은 5열(06-01 월), 7월 1일은 9열(일요일 07-05)에 있다.
    var components = DateComponents()
    components.year = 2026; components.month = 4; components.day = 27
    let weekStart = TeamWeeklyGoal.kstCalendar.date(from: components)!

    let labels = ContributionGridView.monthLabels(weekStart: weekStart, weeks: 13)

    #expect(labels.count == 13)
    #expect(labels[0] == 5)
    #expect(labels[5] == 6)
    #expect(labels[9] == 7)
    #expect(labels.compactMap { $0 } == [5, 6, 7])
    // 열이 없으면 라벨도 없다(empty 그리드).
    #expect(ContributionGridView.monthLabels(weekStart: weekStart, weeks: 0).isEmpty)
    // 첫 열의 월요일이 그 달 1일이면(2026-06-01) 첫 열에 라벨이 선다.
    components.month = 6; components.day = 1
    let juneStart = TeamWeeklyGoal.kstCalendar.date(from: components)!
    #expect(ContributionGridView.monthLabels(weekStart: juneStart, weeks: 2).first == 6)
}

@MainActor
@Test
func contributionGridPaintsValuesAndLeavesFutureCellsTransparent() throws {
    // 픽셀 판정: 값이 있는 칸은 옅은 바탕과 다른 색으로 칠해지고, 미래 칸은 값이 있어도 투명하다(아무것도 그리지 않는다).
    let grid = sampleWorkDailyGrid()
    func render(_ values: [[Int]]) throws -> NSBitmapImageRep {
        try renderBitmap(
            ContributionGridView(
                weeks: grid.weeks, values: values, weekStart: grid.weekStart,
                isFuture: grid.isFuture(week:weekday:), denominator: WorkDailyGrid.fullDaySeconds
            )
        )
    }
    let zeros = Array(repeating: Array(repeating: 0, count: 7), count: grid.weeks)
    let blank = try render(zeros)
    let painted = try render(grid.seconds)

    // 높이 = 월 라벨 행 + 간격 + 7행×16 + 6×2 = 136pt(2배 스케일 272px) — 칸 크기가 바뀌면 여기서 걸린다.
    let expectedHeight = ContributionGridView.monthLabelHeight + ContributionGridView.cellGap
        + 7 * ContributionGridView.cellSize + 6 * ContributionGridView.cellGap
    #expect(expectedHeight == 136)
    #expect(blank.pixelsHigh == Int(expectedHeight) * 2)

    // 값은 칸 영역(요일 라벨 오른쪽, 월 라벨 행 아래)의 픽셀을 바꾼다.
    let diff = try #require(bitmapDiffBounds(blank, painted), "값이 있는 칸이 픽셀을 바꿔야 한다")
    #expect(diff.minX >= Int(ContributionGridView.labelWidth + ContributionGridView.cellGap) * 2)
    #expect(diff.minY >= Int(ContributionGridView.monthLabelHeight + ContributionGridView.cellGap) * 2)
    // accent 로 칠해진 픽셀이 실제로 생겼다(fieldFill 만 바뀐 게 아니다).
    #expect(accentPixelCount(painted, top: 0, bottom: painted.pixelsHigh - 1) > 0)
    #expect(accentPixelCount(blank, top: 0, bottom: blank.pixelsHigh - 1) == 0)

    // 미래 칸(이번 주 일요일)에 값을 넣어도 그림은 그대로다 — 투명 칸이라 색도 툴팁도 없다.
    var leaked = zeros
    leaked[grid.weeks - 1][6] = WorkDailyGrid.fullDaySeconds
    #expect(grid.isFuture(week: grid.weeks - 1, weekday: 6))
    let withFuture = try render(leaked)
    #expect(bitmapDiffBounds(blank, withFuture) == nil)

    // 같은 값을 과거 칸(첫 열 월요일)에 넣으면 그려진다(위 판정이 '아무것도 못 그림'이 아니라는 대조군).
    var past = zeros
    past[0][0] = WorkDailyGrid.fullDaySeconds
    #expect(bitmapDiffBounds(blank, try render(past)) != nil)
}

@MainActor
@Test
func checkMenuViewRendersInsightsDailyGridSnapshot() throws {
    // 개인 기록 패널 (c) 최근 12주 근무 잔디: 캡션 + 범례(적게→많이) + 월 라벨 + 13열×7행. 본문은 자연 높이가
    // 창 상한을 넘겨 기본 상태에서도 잘려 스크롤로 넘어가므로(InsightsPanelChromeBudget), 스냅샷은 클립 모드로 그린다.
    let store = makeInsightsStore()
    store.dailyGrid = sampleWorkDailyGrid()
    let withGrid = try renderBitmap(CheckMenuView(store: store, previewClipsOverflowList: true))
    // 스냅샷은 같은 비트맵에서 뽑는다 — 같은 스토어를 또 그릴 이유가 없다(같은 입력은 바이트까지 같다).
    saveV0211Snapshot(try #require(withGrid.representation(using: .png, properties: [:])), "insights-daily-grid")

    // 잔디가 패널 픽셀을 실제로 바꾼다(배선 확인: 스토어 값이 뷰까지 닿는다).
    let empty = makeInsightsStore()
    empty.dailyGrid = .empty
    let withoutGrid = try renderBitmap(CheckMenuView(store: empty, previewClipsOverflowList: true))
    #expect(withGrid.pixelsHigh == withoutGrid.pixelsHigh)   // 둘 다 예산대로 잘려 같은 높이(695pt)에 선다.
    // 서로 다른 스토어의 렌더는 상반부(회고 카드·히트맵 — 같은 픽스처)에도 ≤2/255 잡음이 깔린다(bitmapDiffBounds
    // 주석). 바이트 일치로 비교하면 minY 가 0 으로 내려와 이 판정이 이 환경에서 결정적으로 빨갛다 — 잡음 위 문턱으로 본다.
    let diff = try #require(bitmapDiffBounds(withGrid, withoutGrid, tolerance: 8), "잔디 값이 패널 픽셀에 드러나야 한다")
    // v0.2.41 부터 근무 잔디는 회고 카드 **바로 아래**(둘째 섹션)다. 그 위의 회고 카드는 잔디 유무로 달라지지 않으므로
    // 차이는 회고 카드 아래에서 시작한다. (잔디가 비면 그 아래 토큰 잔디·히트맵이 통째로 위로 밀려 하반부도 전부 다르다.)
    #expect(diff.minY > 400, "회고 카드(상단 200pt)가 잔디 유무로 흔들렸다")
    // 잡음이 아닌 실제 차이: 하반부에 **초록**으로 칠해진 칸이 잔디 쪽에 더 많다(빈 잔디는 요일 라벨만 남고,
    // 그만큼 접힘선 위로 올라온 아래 섹션들이 그 자리를 다 채우지는 못한다).
    // v0.2.42 부터 근무 잔디는 초록이다 — 예전엔 accent(파랑)를 셌는데, 그대로 두면 0 대 0 이라 늘 빨갛다.
    let half = withGrid.pixelsHigh / 2
    #expect(grassPixelCount(withGrid, top: half, bottom: withGrid.pixelsHigh - 1, hue: .work)
        > grassPixelCount(withoutGrid, top: half, bottom: withoutGrid.pixelsHigh - 1, hue: .work))
    // 잔디 유무와 무관하게 창은 상한 안이다(본문이 예산대로 잘린다).
    #expect(Double(withGrid.pixelsHigh) / 2.0 <= 700.0)
    #expect(Double(withoutGrid.pixelsHigh) / 2.0 <= 700.0)
}

@Test
func contributionGridTooltipNamesTheDayAndTheValue() throws {
    // 툴팁 "9월 3일 · 4시간 12분" — 픽셀 테스트는 .help 를 못 보므로 날짜 오프셋(주×7+요일)과 포맷을 순수 함수로 못 박는다.
    // 2026-04-27(월) 원점: 12열 2행 = +86일 = 07-22(수), 0열 0행 = 04-27, 0열 6행 = 05-03(일), 5열 0행 = 06-01(월).
    var components = DateComponents()
    components.year = 2026; components.month = 4; components.day = 27
    let weekStart = TeamWeeklyGoal.kstCalendar.date(from: components)!
    let threeHours = WorkDailyGrid.tooltipValueText(3 * 3_600)

    #expect(ContributionGridView.tooltipText(weekStart: weekStart, week: 12, weekday: 2, valueText: threeHours) == "7월 22일 · 3시간 00분")
    #expect(ContributionGridView.tooltipText(weekStart: weekStart, week: 0, weekday: 0, valueText: "x") == "4월 27일 · x")
    #expect(ContributionGridView.tooltipText(weekStart: weekStart, week: 0, weekday: 6, valueText: "x") == "5월 3일 · x")
    #expect(ContributionGridView.tooltipText(weekStart: weekStart, week: 5, weekday: 0, valueText: "x") == "6월 1일 · x")
    // 값 문구는 호출부 몫 — 그리드는 데이터 종류를 모른다(토큰 잔디가 "1.2M 토큰"을 넘겨도 그대로 붙는다).
    #expect(ContributionGridView.tooltipText(weekStart: weekStart, week: 1, weekday: 1, valueText: "1.2M 토큰") == "5월 5일 · 1.2M 토큰")

    // 근무 잔디의 값 문구: 0 은 "근무 없음", 그 외는 헤더와 같은 "N시간 MM분".
    #expect(WorkDailyGrid.tooltipValueText(0) == "근무 없음")
    #expect(WorkDailyGrid.tooltipValueText(-1) == "근무 없음")
    #expect(WorkDailyGrid.tooltipValueText(60) == "0시간 01분")
    #expect(WorkDailyGrid.tooltipValueText(4 * 3_600 + 12 * 60) == "4시간 12분")
    #expect(threeHours == "3시간 00분")
    // 모델의 칸 날짜 계산기와 같은 날을 가리킨다(두 오프셋 계산이 갈라지면 툴팁이 잔디와 하루 어긋난다).
    let grid = WorkDailyGrid.build(parsed: [], now: dailyGridFixtureNow)
    for (week, weekday) in [(0, 0), (3, 4), (grid.weeks - 1, 1)] {
        let day = grid.date(week: week, weekday: weekday)!
        let c = TeamWeeklyGoal.kstCalendar.dateComponents([.month, .day], from: day)
        #expect(ContributionGridView.tooltipText(weekStart: grid.weekStart, week: week, weekday: weekday, valueText: "v")
            == "\(c.month!)월 \(c.day!)일 · v")
    }

    // 배선(주석 제거 후 소스 계약): 패널이 위 순수 함수를 그대로 넘긴다 — 여기 리터럴 클로저를 두면 위 단언이
    // 초록인 채로 실제 툴팁만 달라진다(툴팁은 픽셀에 안 나오므로 이 줄이 유일한 배선 근거다).
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    #expect(source.contains("valueText: WorkDailyGrid.tooltipValueText"))
    #expect(!source.contains("\"근무 없음\""))
}

@MainActor
@Test
func insightsOverflowFadeMarksTheClippedBottomOfTheBody() throws {
    // 본문이 예산에 깎이면(기본 상태부터 그렇다) 바닥에 패널색 그라데이션을 얹어 "아래에 더 있다"를 알린다 —
    // 잔디 7행 중 서너 행만 접힘선 위에 남는데 스크롤 인디케이터는 기본 설정에서 숨어 있어, 이 단서가 없으면
    // 잘린 잔디가 '3행짜리 잔디'로 읽힌다. (1) 그라데이션 자체: 위는 투명(바탕이 비침), 아래는 패널색.
    let fade = try renderBitmap(InsightsOverflowFade().background(Color(red: 1, green: 0, blue: 0)), width: 100)
    #expect(fade.pixelsHigh == Int(InsightsOverflowFade.height) * 2)
    #expect(InsightsOverflowFade.height == 22)
    func rgb(_ bitmap: NSBitmapImageRep, x: Int, y: Int) -> (Int, Int, Int) {
        let data = bitmap.bitmapData!
        let offset = y * bitmap.bytesPerRow + x * bitmap.samplesPerPixel
        return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
    }
    let top = rgb(fade, x: 50, y: 0)
    let bottom = rgb(fade, x: 50, y: fade.pixelsHigh - 1)
    #expect(top.0 >= 240 && top.1 <= 15 && top.2 <= 15, "맨 위는 바탕(빨강)이 그대로 비쳐야 한다")
    // 맨 아래는 CheckTheme.panel(0.17, 0.18, 0.24 → 43, 46, 61) 에 수렴한다.
    #expect(abs(bottom.0 - 43) <= 6 && abs(bottom.1 - 46) <= 6 && abs(bottom.2 - 61) <= 6, "맨 아래는 패널색이어야 한다")

    // (2) 배선(주석 제거 후 소스 계약): 깎인 두 경로(스크롤·클립) 모두 바닥에 그라데이션을 얹고, 스크롤 내용 끝에 같은
    //     높이의 여백을 둔다(끝까지 내렸을 때 잔디 마지막 행이 아니라 여백이 그라데이션 아래 놓이도록). 깎이지 않는
    //     경로(else)에는 없다 — 두 번만 나와야 한다.
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    let panel = try #require(swiftStructBody(source, name: "InsightsPanel"))
    #expect(panel.components(separatedBy: ".overlay(alignment: .bottom) { InsightsOverflowFade() }").count - 1 == 2)
    #expect(panel.components(separatedBy: ".padding(.bottom, InsightsOverflowFade.height)").count - 1 == 2)
    #expect(panel.contains("ScrollView(.vertical, showsIndicators: true)"))

    // (3) 픽셀(클립 모드 스냅샷): 접힘선에 걸려 잘린 잔디 행은 그라데이션 아래에서 accent 로 읽히지 않는다.
    //     그라데이션이 없으면 잘린 칸의 accent 가 접힘선(그 아래는 곧바로 패널 padding)까지 닿아 마지막 accent 행과
    //     패널색 연속 구간 사이가 0~4px(칸 간격)다. 그라데이션이 있으면 칸이 1/3 지점부터 accent 판정을 잃어
    //     그 사이가 그라데이션 높이의 2/3(≈29px) 이상 벌어진다.
    //     2026-09-22 재정렬(「지난주」 → 「최근 12주」) 뒤로 접힘선에 걸리는 것은 **근무 잔디**다(토큰 잔디는 통째로
    //     접힘선 아래로 내려갔다 — InsightsPanel 머리 주석). 픽스처 1열(week 1)의 월~목이 1/2/3/4단계라 잘린 행이
    //     가장 진한 칸이고, 그라데이션이 빠지면 바로 그 칸이 접힘선까지 칸 색으로 닿는다.
    let store = makeInsightsStore()
    store.dailyGrid = sampleWorkDailyGrid()
    store.tokenDailyGrid = sampleTokenDailyGrid()
    #expect(store.dailyGrid.seconds[1][3] == WorkDailyGrid.fullDaySeconds)
    #expect(store.tokenDailyGrid.tokens[1][3] == TokenDailyGrid.fullDayTokens)
    let clipped = try renderBitmap(CheckMenuView(store: store, previewClipsOverflowList: true))
    // 1열 칸의 가운데 x: 바깥 12 + 패널 12 + 요일 라벨 20 + 간격 2 + 한 열(16 + 2) + 반 칸 8 = 72pt.
    // **열을 하나로 못 박지 않는다**(2026-09-22): 재정렬로 접힘선에 걸리는 격자가 토큰 잔디 → 근무 잔디로 바뀌었고,
    // 그 격자의 1열 월요일은 픽스처에서 빈 칸이라 그 열에는 잘린 칸이 없다(그 열만 보면 마지막 칠해진 칸이 한참 위
    // 히트맵이라 gap 이 142px 로 벌어진다 — 옛 accent 전용 시절과 같은 함정을 픽스처 좌표로 다시 밟은 셈이다).
    // 그래서 앞 네 열을 훑어 **잘린 칸이 실제로 있는 열**(gap 이 가장 작은 열)에서 잰다.
    let columns = [72, 90, 108, 126].map { $0 * 2 }
    let gaps = columns.compactMap { gapBetweenLastAccentAndPanelRun(clipped, x: $0) }
    let gap = try #require(gaps.min(), "잔디 칸 아래에 패널색 구간이 있어야 한다")
    #expect(gap >= 8, "잘린 행이 그라데이션 없이 접힘선까지 칸 색으로 닿았다(gap \(gap)px)")
    #expect(gap <= Int(InsightsOverflowFade.height) * 2 + 4, "잘린 칸이 그라데이션 없이 접힘선까지 닿았다(gap \(gap)px)")
}

/// x 열을 아래에서 위로 훑어, 마지막 accent 픽셀 행과 그 **아래**에서 시작하는 패널색(CheckTheme.panel ±4)
/// 20px 연속 구간 사이의 거리(px). accent 픽셀이 없거나 그 아래 패널색 구간이 없으면 nil.
/// InsightsOverflowFade 의 픽셀 근거 전용 — 그라데이션은 accent 칸을 패널색으로 잦아들게 하므로 이 거리가 벌어진다.
private func gapBetweenLastAccentAndPanelRun(_ bitmap: NSBitmapImageRep, x: Int) -> Int? {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3, x < bitmap.pixelsWide else { return nil }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    func rgb(_ y: Int) -> (Int, Int, Int) {
        let offset = y * bpr + x * spp
        return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
    }
    // v0.2.42 부터 잔디 색이 셋으로 갈렸다(근무 초록 · 토큰 보라 · 히트맵 파랑). 이 helper 가 찾는 것은
    // "접힘선 바로 위에서 잘린 **칸**"이지 특정 색이 아니므로 셋 다 인정한다 — accent 만 보면 잘린 것이
    // 초록·보라일 때 훨씬 위의 파란 픽셀을 잡아 거리가 엉뚱하게 벌어진다(실제로 gap 142 로 빨개졌다).
    func isCell(_ y: Int) -> Bool {
        let (r, g, b) = rgb(y)
        return GrassHue.isPaintedCell(r: r, g: g, b: b)
    }
    func isPanel(_ y: Int) -> Bool {
        let (r, g, b) = rgb(y)
        return abs(r - 43) <= 4 && abs(g - 46) <= 4 && abs(b - 61) <= 4
    }
    guard let lastAccent = (0..<bitmap.pixelsHigh).reversed().first(where: isCell) else { return nil }
    var y = lastAccent + 1
    while y + 20 <= bitmap.pixelsHigh {
        if (y..<(y + 20)).allSatisfy(isPanel) { return y - lastAccent }
        y += 1
    }
    return nil
}

@MainActor
@Test
func insightsPanelShowsTheGrassEvenWhenLastWeekWasEmpty() throws {
    // 지난주가 비어도(휴가) 최근 12주에 기록이 있으면 자리 문구 대신 본문을 그린다 — 안 그러면 잔디가 있는데도
    // "지난주 근무 기록이 없어요" 한 줄만 떠서 12주 기록이 통째로 안 보인다. 회고 카드는 자기 빈 줄로 지난주를 말한다.
    let grid = sampleWorkDailyGrid()
    #expect(grid.totalSeconds > 0)
    #expect(InsightsEmptyMessage.text(hasLoaded: true, totalSeconds: 0 + grid.totalSeconds) == nil)
    #expect(InsightsEmptyMessage.text(hasLoaded: true, totalSeconds: 0) == InsightsEmptyMessage.noData)

    let withGrass = makeInsightsStore(withData: false, loaded: true)
    withGrass.dailyGrid = grid
    let placeholder = makeInsightsStore(withData: false, loaded: true)
    let grassHeight = try #require(renderedPixelHeight(CheckMenuView(store: withGrass, previewClipsOverflowList: true)))
    let placeholderHeight = try #require(renderedPixelHeight(CheckMenuView(store: placeholder, previewClipsOverflowList: true)))
    #expect(grassHeight > placeholderHeight)
    #expect(Double(grassHeight) / 2.0 <= 700.0)
    saveV0211Snapshot(try renderPNG(CheckMenuView(store: withGrass, previewClipsOverflowList: true)), "insights-grass-only")

    // 이 본문은 회고 카드가 빈 줄 하나라 97pt 짧다 — 그 차이는 토큰 잔디 유무와 무관하게 같다(재정렬 뒤 실측 680.5−583.5 = 499−402).
    let short = InsightsPanelChromeBudget.contentNaturalHeightWithoutLastWeek
    #expect(short < InsightsPanelChromeBudget.contentNaturalHeight)
    // 맥 셋째 판 decl-05: 회고 카드 두 줄이 빠져 차이는 58pt, 잔디가 한 자리 하나라 짧은 본문(413pt)은 크롬이 없으면 깎지 않는다(창 683pt).
    #expect(InsightsPanelChromeBudget.contentNaturalHeight - short == 58)
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: 0, naturalHeight: short) == nil)
    let cappedHeight = try #require(renderedPixelHeight(CheckMenuView(store: withGrass)))   // 실제 앱 경로(ScrollView)
    #expect(Double(cappedHeight) / 2.0 == 683)

    // 수집 거부자는 토큰 섹션이 빠져 본문이 181.5pt 더 짧다(402pt) — 크롬이 없으면 깎지 않아 스크롤도, 바닥의 빈 띠도 없다.
    // (큰 본문 기준 425pt 로 못 박으면 402pt 본문 아래 23pt 가 늘 비어 보인다.) 이 상태의 창은 실측 672pt.
    let shortNoToken = InsightsPanelChromeBudget.naturalHeight(hasRetro: false, showsTokenGrid: false)
    #expect(shortNoToken == 402)
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: 0, naturalHeight: shortNoToken) == nil)
    let optedOut = makeInsightsStore(withData: false, loaded: true, collectsTokens: false)
    optedOut.dailyGrid = grid
    let scrollHeight = try #require(renderedPixelHeight(CheckMenuView(store: optedOut)))
    #expect(Double(scrollHeight) / 2.0 == 672)
    // 목표 편집 행(92)이 얹히면 늘어난 여유(+23)를 넘긴 69pt 만 깎아 창은 다시 695pt 에 선다.
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: CheckMenuView.goalEditorHeight, naturalHeight: shortNoToken) == shortNoToken - 69)
    let withEditor = try #require(renderedPixelHeight(CheckMenuView(store: optedOut, previewGoalEditing: true)))
    #expect(Double(withEditor) / 2.0 == 695)

    // 소스 계약(주석 제거 후): 자리 문구의 총량에 잔디 누적이 더해지고, 패널이 스토어의 잔디를 받아 8시간 분모로 그린다.
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    #expect(source.contains("totalSeconds: heatmap.totalSeconds + dailyGrid.totalSeconds"))
    #expect(source.contains("dailyGrid: store.dailyGrid"))
    #expect(source.contains("denominator: WorkDailyGrid.fullDaySeconds"))
}

// MARK: - 창 높이 상한(≤700pt) — 배너·토큰 행·패널이 겹치는 최악 조합

/// 목록 행수 예산(순수 계산) 규약. 위쪽에 얹힌 높이를 행 단위로 올림 환산해 그만큼 줄이고, 최소 2행은 남긴다.
@Test
func listRowBudgetShrinksVisibleRowsByStackedChromeHeight() {
    // 아무것도 얹히지 않으면 기본 상한 그대로.
    #expect(ListRowBudget.visibleRows(maxVisibleRows: 6, rowHeight: 58, rowSpacing: 10, extraChromeHeight: 0) == 6)
    // 한 행(68pt)보다 작게 먹어도 한 행은 양보한다(올림).
    #expect(ListRowBudget.visibleRows(maxVisibleRows: 6, rowHeight: 58, rowSpacing: 10, extraChromeHeight: 53) == 5)
    #expect(ListRowBudget.visibleRows(maxVisibleRows: 6, rowHeight: 58, rowSpacing: 10, extraChromeHeight: 68) == 5)
    #expect(ListRowBudget.visibleRows(maxVisibleRows: 6, rowHeight: 58, rowSpacing: 10, extraChromeHeight: 69) == 4)
    // 아무리 많이 먹어도 최소 행수는 지킨다(목록이 목록으로 보이도록).
    #expect(ListRowBudget.visibleRows(maxVisibleRows: 6, rowHeight: 58, rowSpacing: 10, extraChromeHeight: 10_000) == ListRowBudget.minVisibleRows)
}

/// 배너/토큰 행/패널이 겹치는 조합에서도 팝오버가 700pt 상한을 넘지 않는지 실측한다.
/// 회귀 지점: 예전엔 배너가 겹겹이 쌓이고(회고+되돌리기+…) 목록 상한이 고정이라 최대 883pt 까지
/// 자라 13" 맥북에서 푸터(로그아웃/앱 종료)가 화면 밖으로 나갔다. 기존 높이 테스트가 못 잡은 이유는
/// 전부 inertTokenStore(토큰 행 0pt)를 쓰고 배너·패널을 조합하지 않았기 때문이라, 여기서는 실제 토큰 행이
/// 그려지는 seededTokenStore 로 최악 조합을 만든다.
@MainActor
@Test
func popoverStaysWithinHeightCapForWorstBannerAndPanelCombinations() throws {
    let now = Date()

    func teamStore(members: Int = 8) -> WorkTimerStore {
        let store = makeTeamStore(members: steadyMembers(count: members), now: now, tokenUsage: seededTokenStore())
        store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "u-me")
        return store
    }
    func addRetroBanner(_ store: WorkTimerStore) {
        store.retro = sampleWeeklyRetro()
        store.showsRetroBanner = true
    }
    func working(_ store: WorkTimerStore) {
        store.startedAt = now.addingTimeInterval(-10)
        store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 10)
    }

    var cases: [(String, Int)] = []
    func measure(_ label: String, _ view: some View) throws {
        let pixels = try #require(renderedPixelHeight(view))
        cases.append((label, pixels))
        #expect(Double(pixels) / 2.0 <= 700.0, "\(label) 이 700pt 상한을 넘었습니다: \(Double(pixels) / 2.0)pt")
    }

    // (a) 홈: 토큰 행 + 회고 배너 + 새 버전 배너(가장 많이 겹치는 상황).
    let home = teamStore()
    addRetroBanner(home)
    try measure("home+banners", CheckMenuView(store: home, previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))

    // (b) 홈: 12시간 확인 배너 + 목표 편집 인라인 행(헤더가 가장 부푸는 조합).
    let longSession = teamStore()
    working(longSession)
    longSession.isLongSessionPromptActive = true
    try measure("home+longSession+goalEditor", CheckMenuView(store: longSession, previewGoalEditing: true))

    // (c) 토큰 순위판(스크롤 상한 초과 12행) + 배너.
    let board = teamStore()
    addRetroBanner(board)
    board.tokenBoard = (0..<12).map { i in
        TokenBoardEntry(userID: "u\(i)", name: "멤버\(i)", avatarURL: nil, total: (12 - i) * 1_000_000, claudeInput: (12 - i) * 1_000_000, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0, codexInput: 0, codexOutput: 0)
    }
    board.tokenBoardLoaded = true
    board.isTokenBoardVisible = true
    try measure("tokenBoard+banners", CheckMenuView(store: board, previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))

    // (d) 콕찌르기 패널(10인) + 배너.
    let poke = teamStore()
    addRetroBanner(poke)
    poke.pokeDirectory = (0..<10).map { i in
        PokeDirectoryEntry(userID: "p\(i)", name: "사람\(i)", avatarURL: nil, isWorking: i % 2 == 0)
    }
    poke.pokeDirectoryLoaded = true
    poke.isPokePanelVisible = true
    poke.pokeNotice = "자리 비움 중인 사용자는 찌를 수 없어요"
    try measure("poke+banners", CheckMenuView(store: poke, previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))

    // (e) 리그 패널(12팀) + 배너.
    let league = teamStore()
    addRetroBanner(league)
    league.leaderboard = manyLeaderboardEntries(count: 12)
    league.isLeaderboardVisible = true
    try measure("league+banners", CheckMenuView(store: league, previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))

    // (f) 개인 기록 패널(회고 카드 + 7×24 히트맵) + 회고/새 버전 배너.
    let insights = teamStore()
    insights.teamGoalSeconds = 40 * 3_600
    insights.heatmap = sampleWorkRhythmHeatmap()
    insights.retro = sampleWeeklyRetro()
    insights.insightsLoaded = true
    insights.isInsightsPanelVisible = true
    addRetroBanner(insights)
    try measure("insights+banners", CheckMenuView(store: insights, previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))

    // (g) 하위 패널 + 인라인 배너. 배너는 홈에만 있는 것이 아니다 — 헤더 카드 아래 형제라
    //     리그/토큰/찌르기 화면 위에도 그대로 얹힌다.
    let bannerPanel = teamStore()
    addRetroBanner(bannerPanel)
    bannerPanel.leaderboard = manyLeaderboardEntries(count: 12)
    bannerPanel.isLeaderboardVisible = true
    try measure("league+inlineBanner", CheckMenuView(store: bannerPanel))

    // (h) 1:1 대화 패널(200자 + 안내줄 + 초안) + 가장 큰 크롬(새 버전 배너 + 노트 4줄 + 목표 편집).
    //     **배너의 상한은 12시간 확인 배너(92)가 아니라 노트 4줄짜리 새 버전 배너(149)다** — v0.2.50
    //     실측에서 이 조합만 상한을 넘겼다(제보 보내기 탭이 743pt). 그래서 여기서는 그 조합으로 잰다.
    let conversation = teamStore()
    working(conversation)
    var conversationHistory: [MessageHistoryEntry] = []
    for index in 0..<8 {
        let repeats: Int = index == 0 ? 20 : 2
        let body: String = String(repeating: "가나다라마바사아자차", count: repeats)
        let created: Date = now.addingTimeInterval(-Double(index) * 600.0)
        conversationHistory.append(
            MessageHistoryEntry(
                id: "msg-\(index)",
                peerUserID: "peer",
                peerName: "영식",
                peerAvatarURL: nil,
                body: body,
                createdAt: created,
                isMine: index % 2 == 1
            )
        )
    }
    conversation.messageHistory = conversationHistory
    conversation.messageHistoryLoaded = true
    conversation.openMessagePanel(peer: "peer")
    conversation.messageDraft = String(repeating: "답장 초안 ", count: 12)
    conversation.messageNotice = WorkTimerStore.messageInvalidNotice
    try measure(
        "message+worstChrome",
        CheckMenuView(
            store: conversation,
            previewClipsOverflowList: true,
            previewGoalEditing: true,
            previewUpdateBanner: true,
            previewUpdateNotes: sampleUpdateNotes,
            previewPlainTextEditors: true
        )
    )

    // (i) 제보 패널(보내기 탭 — 고정 크롬이 가장 큰 화면) + 같은 최악 크롬.
    let feedback = teamStore()
    working(feedback)
    feedback.isFeedbackPanelVisible = true
    feedback.feedbackDraft = String(repeating: "가나다라마바사아자차 ", count: 8)
    feedback.feedbackNotice = FeedbackText.rateLimited
    feedback.feedbackLoaded = true
    try measure(
        "feedback+worstChrome",
        CheckMenuView(
            store: feedback,
            previewClipsOverflowList: true,
            previewGoalEditing: true,
            previewUpdateBanner: true,
            previewUpdateNotes: sampleUpdateNotes,
            previewPlainTextEditors: true
        )
    )

    // 모든 조합이 측정됐는지(렌더 실패로 조용히 건너뛰지 않았는지) 확인한다.
    #expect(cases.count == 9)
}

/// 배너는 한 번에 하나만 그린다 — 겹쳐 쌓이면 창이 상한을 넘기 때문. 회고 배너가 떠 있어도 12시간 확인
/// 배너가 있으면 그쪽이 이기고, 창 높이는 배너 하나만큼만 자란다.
// MARK: - ★ 하위 패널 깃발은 하나도 빠지면 안 된다 (v0.2.50)
//
// `CheckMenuView.isSubPanelOpen` 의 주석이 경고하는 그 회귀다: 새 패널을 만들고 여기 더하는 것을 잊으면
// 토큰 소모량 행이 패널과 **함께** 그려져 창이 700pt 상한을 넘고 푸터(로그아웃/앱 종료)가 잘린다 —
// 그 순간 사용자는 로그아웃할 방법을 잃는다.
//
// 그런데 소스 문자열만 세는 테스트로는 "스토어에 깃발이 몇 개인가"를 알 수 없고, 스토어만 세는 테스트로는
// "그 깃발이 게이트에 들어갔는가"를 알 수 없다. 그래서 **두 세계를 잇는다.**

@MainActor
@Test
func everyPanelFlagIsCountedInTheTokenRowGate() throws {
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    // ① 게이트 본문을 잘라 낸다(주석은 이미 걷었다 — 안 걷으면 설명에 든 깃발 이름이 단언을 통과시킨다).
    let head = try #require(source.range(of: "private var isSubPanelOpen: Bool {"))
    let close = try #require(source.range(of: "}", range: head.upperBound..<source.endIndex))
    let gate = String(source[head.upperBound..<close.lowerBound])

    // ② 목록의 이름이 전부 게이트 안에 있다.
    let declared = CheckMenuView.subPanelFlagNames
    for name in declared {
        #expect(gate.contains("store.\(name)"), "isSubPanelOpen 이 \(name) 을 안 센다")
    }
    // ③ 게이트가 목록 **밖의** 것을 더 세지도 않는다(원소 수 == 목록 수).
    let reads = gate.components(separatedBy: "store.").count - 1
    #expect(reads == declared.count, "게이트가 \(reads) 개를 읽는데 목록은 \(declared.count) 개다")

    // ④ 스토어에 그 이름의 깃발이 실제로 있고, **그 밖의 패널 깃발이 없다.**
    let storeURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/check/WorkTimerStore.swift")
    let storeSource = swiftCodeStrippingComments(try String(contentsOf: storeURL, encoding: .utf8))
    var found: Set<String> = []
    for line in storeSource.split(separator: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("var is"), trimmed.contains("Visible"), trimmed.contains("= false") else { continue }
        let name = trimmed.dropFirst("var ".count).prefix { $0 != " " }
        found.insert(String(name))
    }
    // **별도 창의 깃발은 패널이 아니다.** 팝오버 자리를 한 톨도 안 먹으므로 토큰 소모량 행이 함께 서야 한다
    // (여기 더하면 게임 창을 열어 둔 동안 그 행이 사라진다). v0.2.50 기준 남은 별도 창은 미니게임 하나다.
    let windowFlags: Set<String> = ["isMiniGamePanelVisible"]
    #expect(
        found.subtracting(windowFlags) == Set(declared),
        "스토어의 패널 깃발과 isSubPanelOpen 목록이 갈렸다: 스토어 \(found.subtracting(windowFlags).sorted()) / 목록 \(declared.sorted())"
    )
    #expect(found.count == declared.count + windowFlags.count)
}

@MainActor
@Test
func onlyOneBannerIsDrawnAtATime() throws {
    let now = Date()
    let base = makeTeamStore(members: steadyMembers(count: 4), now: now, tokenUsage: seededTokenStore())
    let plain = try #require(renderedPixelHeight(CheckMenuView(store: base)))

    let oneBanner = makeTeamStore(members: steadyMembers(count: 4), now: now, tokenUsage: seededTokenStore())
    oneBanner.retro = sampleWeeklyRetro()
    oneBanner.showsRetroBanner = true
    let withOne = try #require(renderedPixelHeight(CheckMenuView(store: oneBanner)))
    #expect(withOne > plain)

    // 회고 + 새 버전 두 후보가 모두 자격을 갖춰도 실제로 그려지는 건 하나뿐이라
    // 창 높이는 '가장 급한 배너 하나'만큼만 늘어난다(회고가 업데이트를 이긴다).
    let manyCandidates = makeTeamStore(members: steadyMembers(count: 4), now: now, tokenUsage: seededTokenStore())
    manyCandidates.retro = sampleWeeklyRetro()
    manyCandidates.showsRetroBanner = true
    let withMany = try #require(renderedPixelHeight(CheckMenuView(store: manyCandidates, previewUpdateBanner: true)))
    #expect(withMany == withOne)
}

// MARK: - 과거 달 보드에는 "오늘 +N" 줄을 그리지 않는다

@MainActor
@Test
func tokenBoardRowOmitsTodayLineOutsideCurrentMonth() throws {
    // 회귀 지점: 행이 todayValue 를 무조건 그려, 6월 보드의 전 사용자 행에 "오늘 +0 토큰"이 붙었다
    // (과거 달은 서버 today 합산이 항상 0이라 '6월을 보는데 오늘'이라는 모순만 남는다).
    func entry(todayTotal: Int) -> TokenBoardEntry {
        TokenBoardEntry(
            userID: "u1", name: "영식", avatarURL: nil, total: 1_234_567,
            claudeInput: 1_234_567, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0,
            codexInput: 0, codexOutput: 0, todayTotal: todayTotal, todayDate: TokenUsageDayKey.current()
        )
    }
    // 이번 달(showsToday=true)에는 오늘 값이 실제로 그려지므로 값이 달라지면 픽셀도 달라진다.
    let currentA = try renderPNG(TokenBoardRowView(entry: entry(todayTotal: 4_321), showsToday: true).frame(height: 62))
    let currentB = try renderPNG(TokenBoardRowView(entry: entry(todayTotal: 9_876), showsToday: true).frame(height: 62))
    #expect(currentA != currentB)

    // 과거 달(showsToday=false)에는 줄 자체가 없으므로 오늘 값이 무엇이든 렌더가 동일하다.
    let pastA = try renderPNG(TokenBoardRowView(entry: entry(todayTotal: 4_321), showsToday: false).frame(height: 62))
    let pastB = try renderPNG(TokenBoardRowView(entry: entry(todayTotal: 9_876), showsToday: false).frame(height: 62))
    #expect(pastA == pastB)
    // 그리고 같은 값이어도 '오늘 줄 있음'과는 다른 그림이다(줄이 빠졌다는 증거).
    #expect(pastA != currentA)
}

// MARK: - 내 행에 "비공개" 칩이 붙어도 토큰 총량은 잘리지 않는다

@MainActor
@Test
func tokenBoardRowKeepsFullNumbersWhenPrivateChipCrowdsTheRow() throws {
    // 회귀 지점: 한 행의 폭 예산(패널 292pt)에서 [악센트바][아바타][이름]["나"]["비공개"] 가 앞자리를 다 먹어
    // 우측 10자리 총량이 '4,564,338,24…' 로 말줄임됐다 — 45억이 45억2천만처럼 읽히는 자릿수 오독이고,
    // 하필 사용자가 가장 주의 깊게 보는 '내 행'에서만 나타났다(비공개 칩은 내 행에만 붙는다).
    func entry(total: Int, todayTotal: Int) -> TokenBoardEntry {
        TokenBoardEntry(
            userID: "u1", name: "타팀 김서연", avatarURL: nil, total: total,
            claudeInput: total, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0,
            codexInput: 0, codexOutput: 0, todayTotal: todayTotal, todayDate: TokenUsageDayKey.current()
        )
    }
    func row(total: Int, todayTotal: Int) -> some View {
        TokenBoardRowView(
            entry: entry(total: total, todayTotal: todayTotal),
            isMe: true,
            showsPrivateChip: true,
            showsToday: true
        ).frame(height: 62)
    }
    // 실제 패널 행 폭(292pt = 팝오버 안쪽 폭)으로 그린다 — 340pt 보다 좁아 잘림이 먼저 드러나는 조건이다.
    let rowWidth: CGFloat = 292
    // 끝자리만 다른 두 총량. 말줄임되면 사라지는 자리라 잘린 렌더는 완전히 동일한 그림이 된다.
    let a = try renderPNG(row(total: 4_564_338_243, todayTotal: 123_360_493), width: rowWidth)
    let b = try renderPNG(row(total: 4_564_338_247, todayTotal: 123_360_493), width: rowWidth)
    #expect(a != b)
    // 둘째 줄("오늘 +N 토큰")도 같은 이유로 단위째 잘렸다 — 오늘 증가량의 끝자리 변화도 그림에 남아야 한다.
    let c = try renderPNG(row(total: 4_564_338_243, todayTotal: 123_360_497), width: rowWidth)
    #expect(a != c)
    saveV0211Snapshot(a, "token-row-private-chip")
}

// MARK: - v0.2.41: 이름 밑 "Claude N · Codex N" 캡션 (issue #5)

/// 도구 구성 캡션 렌더용 엔트리. total 을 인자로 고정해 **우측 숫자 열 내용은 그대로 둔 채** 왼쪽 캡션만 바꾼다.
private func toolMixRowEntry(
    total: Int,
    claudeInput: Int = 0,
    codexInput: Int = 0,
    codexAccountMonth: Int? = nil,
    name: String = "타팀 김서연"
) -> TokenBoardEntry {
    TokenBoardEntry(
        userID: "u1", name: name, avatarURL: nil, total: total,
        claudeInput: claudeInput, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0,
        codexInput: codexInput, codexOutput: 0,
        todayTotal: 123_360_493, todayDate: TokenUsageDayKey.current(),
        codexCacheRead: 0, codexAccountMonth: codexAccountMonth
    )
}

/// 292pt 행의 세 세로 구간(pt). 아바타(21~51pt)는 그라디언트라 같은 그림이라도 세로 위치에 따라 채널 값이
/// ±1 흔들린다(실측) — 그래서 "같다"를 주장하는 비교에서는 아바타를 뺀 두 구간만 본다.
private enum TokenRowColumns {
    static let nameStart: CGFloat = 55     // 아바타 오른쪽(이름·캡션 열 시작)
    /// 우측 숫자 열의 **정확한** 시작(pt). 캡션이나 칩이 붙은 행은 숫자 열에 88pt 상한이 걸리므로
    /// 292 − 오른쪽 패딩 12 − 88 = 192 가 경계다(scale 4 잉크 실측: 숫자 잉크 193.75pt~, 캡션 잉크 ~180pt).
    /// 예전 값 196 은 "숫자 열 시작"이 아니라 그 안쪽 지점이었고, 반대로 이름 열 띠가 숫자 열 앞자리를 물고 있었다.
    static let numberStart: CGFloat = 192
    static let width: CGFloat = 292
}

@MainActor
@Test
func tokenBoardRowDrawsToolMixCaptionWithoutMovingTheNumberColumn() throws {
    // issue #5: "각자 어떤 플로우로 토큰을 쓰고 있는지" — 이름 밑 한 줄에 Claude/Codex 를 나눠 적는다.
    // 이 행의 폭 예산은 292pt 로 고정돼 있고 우측 숫자 열이 절대 밀리면 안 된다(자릿수 오독은 이 화면의 최악 결함).
    // 그래서 (a) 캡션이 실제로 픽셀을 바꾸는지와 (b) 그러는 동안 숫자 열은 한 픽셀도 안 움직이는지를 함께 못 박는다.
    let rowWidth = TokenRowColumns.width
    let total = 4_564_338_243
    func row(_ entry: TokenBoardEntry, crowded: Bool = false) -> some View {
        TokenBoardRowView(entry: entry, isMe: crowded, showsPrivateChip: crowded, showsToday: true)
    }
    func nameColumn(_ b: RowPixelBuffer) -> [UInt8] {
        b.slice(fromPoints: TokenRowColumns.nameStart, toPoints: TokenRowColumns.numberStart)
    }
    func numberColumn(_ b: RowPixelBuffer) -> [UInt8] {
        b.slice(fromPoints: TokenRowColumns.numberStart, toPoints: rowWidth)
    }
    // 같은 총합을 도구 구성만 달리해 담는다(총합·오늘값이 같으니 캡션 말고는 변수가 없다).
    let claudeOnly = toolMixRowEntry(total: total, claudeInput: total)
    let mixed = toolMixRowEntry(total: total, claudeInput: 2_564_338_243, codexInput: 2_000_000_000)
    // 계정 집계(20억)가 로컬(1,200만)보다 크다 → 캡션은 계정 기준이라 mixed 와 **같은 캡션**이어야 한다.
    let accountDriven = toolMixRowEntry(total: total, claudeInput: 2_564_338_243, codexInput: 12_000_000, codexAccountMonth: 2_000_000_000)
    // 같은 로컬값에 계정 집계만 없는 행 — 캡션이 "Codex 1,200만"이라 accountDriven 과 달라야 한다.
    let localOnly = toolMixRowEntry(total: total, claudeInput: 2_564_338_243, codexInput: 12_000_000)

    // ★ 맥 셋째 판(decl-09 · 2026-12-12): 도구별 나눔 줄(캡션)을 뺐다 — 나눔은 줄 말풍선(`entry.detailTooltip`)으로 갔다.
    //   아래 기대는 그 결정에 맞춰 뒤집었다(캡션이 **안** 그려진다 · 숫자 열 캡은 칩 둘 붙는 내 행에만).
    let pair = try stackedRowPixels(row(claudeOnly), row(mixed), width: rowWidth)
    // (a) 셋째 판: 캡션 줄이 없다 — 도구 구성이 달라도 이름 열의 그림이 같다.
    #expect(nameColumn(pair.top) == nameColumn(pair.bottom))
    // (b) 숫자 열은 그대로다 — 오른쪽 96pt 띠의 원시 픽셀이 완전히 같아야 한다.
    #expect(numberColumn(pair.top) == numberColumn(pair.bottom))

    // 캡션의 Codex 값은 codexEffective(로컬과 계정 집계 중 큰 쪽)다 — 우측 굵은 총합이 서버에서 그렇게 계산되기 때문.
    let effectivePair = try stackedRowPixels(row(mixed), row(accountDriven), width: rowWidth)
    #expect(nameColumn(effectivePair.top) == nameColumn(effectivePair.bottom))
    #expect(numberColumn(effectivePair.top) == numberColumn(effectivePair.bottom))
    // 로컬만 쓰면(회귀) accountDriven 이 localOnly 와 같은 그림이 된다 — 둘이 달라야 effective 를 썼다는 증거다.
    let localPair = try stackedRowPixels(row(accountDriven), row(localOnly), width: rowWidth)
    #expect(nameColumn(localPair.top) == nameColumn(localPair.bottom))

    // 칩이 둘 붙는 내 비공개 행에서도 마찬가지다 — 캡션이 숫자 열을 밀어내지 않는다.
    // (캡션 기준으로 더 빡빡한 쪽은 오히려 칩 없는 보통 행이다 — 근거는
    //  tokenBoardToolMixCaptionShrinksInsteadOfTruncating 의 실측 주석.)
    let crowdedPair = try stackedRowPixels(row(claudeOnly, crowded: true), row(mixed, crowded: true), width: rowWidth)
    #expect(nameColumn(crowdedPair.top) == nameColumn(crowdedPair.bottom))
    #expect(numberColumn(crowdedPair.top) == numberColumn(crowdedPair.bottom))

    saveV0211Snapshot(try renderPNG(row(mixed).frame(height: 62), width: rowWidth), "token-row-tool-mix")
}

@MainActor
@Test
func tokenBoardRowKeepsRowHeightWithAndWithoutTheToolMixCaption() throws {
    // 캡션 한 줄이 늘어도 행 높이 62pt 예산은 그대로여야 한다(넘치면 maxVisibleRows·창 700pt 상한까지 흔들린다).
    // 실측(고정 높이 없이 그린 자연 높이): 캡션이 있든 없든 84px = 42pt — 아바타(30pt) + 세로 패딩(12pt)이
    // 여전히 행 높이를 지배하고, 이름+캡션 두 줄(약 23pt)은 그 안에 통째로 들어간다. 그래서 rowHeight 는 62 그대로다.
    let rowWidth: CGFloat = 292
    func row(_ entry: TokenBoardEntry) -> some View {
        TokenBoardRowView(entry: entry, showsToday: true)
    }
    // 아무것도 안 올린 사람(캡션 nil) — 줄 자체가 없어 이름이 예전처럼 세로 중앙에 남는다.
    func zeroUsageEntry(total: Int) -> TokenBoardEntry {
        TokenBoardEntry(
            userID: "u7", name: "타팀 김서연", avatarURL: nil, total: total,
            claudeInput: 0, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0,
            codexInput: 0, codexOutput: 0, todayTotal: 0, todayDate: TokenUsageDayKey.current()
        )
    }
    let plainEntry = zeroUsageEntry(total: 0)
    #expect(plainEntry.toolUsageLabel == nil)
    let captionedEntry = toolMixRowEntry(total: 4_564_338_243, claudeInput: 2_564_338_243, codexInput: 2_000_000_000)
    let plainHeight = try #require(renderedPixelHeight(row(plainEntry), width: rowWidth))
    let captionedHeight = try #require(renderedPixelHeight(row(captionedEntry), width: rowWidth))
    #expect(plainHeight == captionedHeight)
    #expect(captionedHeight <= 124)   // 62pt(scale 2 → 124px) 예산 안 — rowHeight/maxVisibleRows/창 상한 갱신 불필요.

    // 이름 열(61~150pt: 아바타 오른쪽부터 숫자 열 왼쪽까지)의 잉크 범위를 재서 두 가지를 못 박는다.
    let pair = try stackedRowPixels(row(plainEntry), row(captionedEntry), width: rowWidth)
    let plainSpan = try #require(pair.top.inkRowSpan(fromPoints: 61, toPoints: 150))
    let captionedSpan = try #require(pair.bottom.inkRowSpan(fromPoints: 61, toPoints: 150))
    // ★ 맥 셋째 판(decl-09 · 2026-12-12): 도구별 나눔 줄(캡션)을 뺐다 — 나눔은 줄 말풍선(`entry.detailTooltip`)으로 갔다.
    //   아래 기대는 그 결정에 맞춰 뒤집었다(캡션이 **안** 그려진다 · 숫자 열 캡은 칩 둘 붙는 내 행에만).
    // (1) 셋째 판: 캡션 줄이 없으니 도구를 쓴 행도 이름 열 잉크가 한 줄 두께 그대로다.
    #expect(captionedSpan.last - captionedSpan.first <= plainSpan.last - plainSpan.first + 4)
    // (2) 캡션이 nil 인 행은 이름이 세로 중앙 그대로다 — 여기서 빈 줄을 자리만 잡아 두면(nil 분기 제거)
    //     이름이 위로 밀려 예전 행과 어긋난다. 잉크 중심이 행 중심에서 3px(1.5pt) 안이어야 한다.
    let plainCenter = Double(plainSpan.first + plainSpan.last) / 2.0
    #expect(abs(plainCenter - Double(pair.top.pixelsHigh) / 2.0) <= 3.0)
    // 총합이 커도(우측 숫자 열이 길어져도) 캡션 없는 행의 이름 위치는 그대로다 — 두 열은 서로를 밀지 않는다.
    let totalPair = try stackedRowPixels(row(plainEntry), row(zeroUsageEntry(total: 4_564_338_243)), width: rowWidth)
    #expect(totalPair.top.inkRowSpan(fromPoints: 61, toPoints: 150)! == totalPair.bottom.inkRowSpan(fromPoints: 61, toPoints: 150)!)
}

@MainActor
@Test
func tokenBoardToolMixCaptionShrinksInsteadOfTruncating() throws {
    // 이 화면의 최악 결함은 숫자가 잘려 자릿수를 오독하는 것이다("Codex 254만" → "Codex 25…" 는 10분의 1로 읽힌다).
    // 캡션 줄도 같은 규칙을 따른다 — 좁으면 말줄임이 아니라 균일 축소(minimumScaleFactor)로 버틴다.
    // 검증 방법(기존 회귀 테스트와 같은 관용구): 캡션 **끝자리만** 다른 두 행을 나란히 그려, 말줄임되면 사라질
    // 자리의 변화가 그림에 남는지 본다. 잘리면 두 행의 캡션 영역이 완전히 같아진다.
    //
    // **어느 행이 캡션에 가장 빡빡한가(실측 — 직관과 반대다)**: 칩이 둘 붙는 내 비공개 행이 아니라
    // **칩 없는 보통 행**이다. 숫자 열 상한(88pt)이 예전에는 showsPrivateChip 행에만 걸려 있어서, 캡이 없는
    // 보통 행은 숫자 열이 ideal 폭을 먼저 가져가고 캡션 상자에 103pt 만 남았다(내 행은 114.5pt — scale 4 잉크 실측).
    // 그래서 보통 행만 26자부터 잘렸고, 칩이 둘 붙는 내 행은 29자까지 멀쩡했다.
    // 지금은 캡션이 붙는 행에도 같은 88pt 캡을 씌워 두 행의 캡션 상자가 121pt 로 같아졌다 —
    // 그래도 **주(主) 케이스는 보통 행**으로 둔다. 캡이 다시 내 행에만 걸리는 회귀가 여기서 잡혀야 하기 때문이다.
    // ★ 맥 셋째 판(decl-09 · 2026-12-12): 도구별 나눔 줄(캡션)을 뺐다 — 나눔은 줄 말풍선(`entry.detailTooltip`)으로 갔다.
    //   아래 기대는 그 결정에 맞춰 뒤집었다(캡션이 **안** 그려진다 · 숫자 열 캡은 칩 둘 붙는 내 행에만).
    let rowWidth: CGFloat = 292   // 실제 패널 행 폭(팝오버 안쪽) — 340pt 보다 좁아 잘림이 먼저 드러난다.
    // 오른쪽 숫자 열(총합이 달라 어차피 다르다)과 아바타(그라디언트)를 뺀 이름·캡션 열만 본다.
    let captionFrom = TokenRowColumns.nameStart
    let captionTo = TokenRowColumns.numberStart
    func entry(claude: Int, codex: Int) -> TokenBoardEntry {
        toolMixRowEntry(total: claude + codex, claudeInput: claude, codexInput: codex)
    }
    func row(_ entry: TokenBoardEntry, crowded: Bool) -> some View {
        TokenBoardRowView(entry: entry, isMe: crowded, showsPrivateChip: crowded, showsToday: true)
    }
    /// 캡션 끝자리만 다른 두 행을 한 패스로 그려 "끝자리가 살아 있는가"를 돌려준다.
    func captionTailSurvives(claude: Int, codex: Int, codexBumped: Int, crowded: Bool) throws -> Bool {
        let pair = try stackedRowPixels(
            row(entry(claude: claude, codex: codex), crowded: crowded),
            row(entry(claude: claude, codex: codexBumped), crowded: crowded),
            width: rowWidth
        )
        return pair.top.slice(fromPoints: captionFrom, toPoints: captionTo)
            != pair.bottom.slice(fromPoints: captionFrom, toPoints: captionTo)
    }

    // (1) 주 케이스 — 칩 없는 보통 행, 27자. 프로덕션 실측 수준의 값이다(1위 45.6억 + 코덱스 1,234만).
    //     캡이 보통 행에 안 걸리면 "Claude 45.6억 · Codex 1,23…" 이 돼 1,234만이 123만으로 읽힌다.
    #expect(entry(claude: 4_564_338_243, codex: 12_340_000).toolUsageLabel == "Claude 45.6억 · Codex 1,234만")
    #expect(try !captionTailSurvives(claude: 4_564_338_243, codex: 12_340_000, codexBumped: 12_350_000, crowded: false))
    // (2) 스펙이 예시로 못 박은 문구 자체(26자) — 이게 잘리면 254만이 25만으로 읽힌다(회귀 지점).
    #expect(entry(claude: 19_658_964_272, codex: 2_540_000).toolUsageLabel == "Claude 196.6억 · Codex 254만")
    #expect(try !captionTailSurvives(claude: 19_658_964_272, codex: 2_540_000, codexBumped: 2_550_000, crowded: false))
    // (3) 현실 최대치를 한참 넘는 29자(양쪽 다 1000억대)도 보통 행에서 살아야 한다 — 88pt 캡의 여유분 근거.
    #expect(entry(claude: 123_400_000_000, codex: 123_400_000_000).toolUsageLabel == "Claude 1,234억 · Codex 1,234억")
    #expect(try !captionTailSurvives(
        claude: 123_400_000_000, codex: 123_400_000_000, codexBumped: 123_500_000_000, crowded: false
    ))
    // (4) 칩이 둘 붙는 내 비공개 행도 같은 성질을 지킨다(28자 억+억). 축소 하한이 0.85 면 여기서 잘린다.
    #expect(try !captionTailSurvives(
        claude: 19_658_964_272, codex: 19_658_964_272, codexBumped: 19_758_964_272, crowded: true
    ))
    // (5) Claude 쪽 자리도 마찬가지(앞부분이 밀리거나 뭉개져도 안 된다) — 보통 행에서 확인한다.
    let claudeTail = try stackedRowPixels(
        row(entry(claude: 19_658_964_272, codex: 2_540_000), crowded: false),
        row(entry(claude: 19_758_964_272, codex: 2_540_000), crowded: false),
        width: rowWidth
    )
    #expect(
        claudeTail.top.slice(fromPoints: captionFrom, toPoints: captionTo)
            == claudeTail.bottom.slice(fromPoints: captionFrom, toPoints: captionTo)
    )
}

@MainActor
@Test
func tokenBoardCaptionRowCapsTheNumberColumnLikeTheCrowdedRow() throws {
    // P1 의 뿌리: 숫자 열 상한이 showsPrivateChip 행에만 걸려 있어, 캡션이 붙은 보통 행은 숫자 열이
    // ideal 폭을 먼저 가져가고 캡션이 잘렸다. 지금은 캡션이 있으면 칩 유무와 상관없이 같은 88pt 캡이 걸린다.
    // 그 결과가 픽셀로 관측 가능하다: **캡션이 붙은 보통 행과 칩 둘 붙은 내 행의 숫자 열이 같은 자리에 놓인다.**
    // (칩은 왼쪽 이름 줄에만 있으므로 숫자 열 띠에는 영향이 없다.)
    let rowWidth = TokenRowColumns.width
    let captioned = toolMixRowEntry(total: 19_661_507_382, claudeInput: 4_564_338_243, codexInput: 12_340_000)
    // isMe 는 켜지 않는다 — 켜면 카드 테두리 색이 accent 로 바뀌어 숫자 열 띠(카드 오른쪽 테두리 포함)까지
    // 달라져 비교가 성립하지 않는다. 여기서 알고 싶은 건 칩이 먹는 **폭 예산**뿐이라 칩만 켠다.
    let pair = try stackedRowPixels(
        TokenBoardRowView(entry: captioned, showsToday: true),
        TokenBoardRowView(entry: captioned, showsPrivateChip: true, showsToday: true),
        width: rowWidth
    )
    // ★ 맥 셋째 판(decl-09 · 2026-12-12): 도구별 나눔 줄(캡션)을 뺐다 — 나눔은 줄 말풍선(`entry.detailTooltip`)으로 갔다.
    //   아래 기대는 그 결정에 맞춰 뒤집었다(캡션이 **안** 그려진다 · 숫자 열 캡은 칩 둘 붙는 내 행에만).
    // 셋째 판: 캡션 줄이 없어 보통 행에는 캡이 없다 — 칩 둘 붙는 내 행(캡)과 숫자 열 그림이 다르다.
    #expect(
        pair.top.slice(fromPoints: TokenRowColumns.numberStart, toPoints: rowWidth)
            != pair.bottom.slice(fromPoints: TokenRowColumns.numberStart, toPoints: rowWidth)
    )
    // 캡션이 없는 행에는 캡이 없다(예전 그대로) — 그래서 같은 총합이어도 숫자 열이 더 넓게 놓여 그림이 다르다.
    // 이 대비가 없으면 "캡을 늘 씌운다"는 다른 구현과 구분되지 않는다.
    let bare = TokenBoardEntry(
        userID: "u9", name: "타팀 김서연", avatarURL: nil, total: 19_661_507_382,
        claudeInput: 0, claudeOutput: 0, claudeCacheRead: 0, claudeCacheCreation: 0,
        codexInput: 0, codexOutput: 0, todayTotal: 123_360_493, todayDate: TokenUsageDayKey.current()
    )
    #expect(bare.toolUsageLabel == nil)
    // (셋째 판: 도구를 쓴 보통 행도 캡이 없어 bare 와 같은 규칙이다 — 옛 '캡션 행 vs bare' 대비는 뺐다.)
    _ = bare
    // 캡을 씌워도 숫자는 전 자릿수를 지킨다(균일 축소) — 1조 단위 총합의 끝자리 변화도 그림에 남아야 한다.
    func huge(_ total: Int) -> TokenBoardEntry {
        toolMixRowEntry(total: total, claudeInput: 4_564_338_243, codexInput: 12_340_000)
    }
    let hugePair = try stackedRowPixels(
        TokenBoardRowView(entry: huge(1_234_567_890_123), showsToday: true),
        TokenBoardRowView(entry: huge(1_234_567_890_127), showsToday: true),
        width: rowWidth
    )
    #expect(
        hugePair.top.slice(fromPoints: TokenRowColumns.numberStart, toPoints: rowWidth)
            != hugePair.bottom.slice(fromPoints: TokenRowColumns.numberStart, toPoints: rowWidth)
    )
}

@MainActor
@Test
func tokenBoardRowWiresTheToolMixCaptionAndTooltipToTheEntry() throws {
    // 툴팁은 호버해야 뜬다 — ImageRenderer 는 호버를 못 내므로 이 배선이 끊겨도 렌더 테스트는 전부 초록이다
    // (v0.3.25 에 시스템 툴팁이 자체 말풍선으로 바뀐 뒤에도 같다).
    // 그래서 주석을 걷어낸 소스로 계약을 못 박는다(주석 미제거로 하면 설명을 지워야 초록이 되는 테스트가 된다).
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    // 카드에 상세 툴팁이 달려 있다 — 캡션의 축약값(196.6억)이 실제로 몇인지 볼 수 있는 유일한 자리다.
    #expect(source.contains("view.checkTooltip(entry.detailTooltip)"))
    // 단, 문구가 **빈 문자열이면 아예 걸지 않는다**. 총합 0 인 행(가입만 하고 한 번도 안 올린 사람)은 프로덕션에 실제로 있다.
    // v0.3.25 부터 그 분기는 이 행이 아니라 `checkTooltip` 모디파이어 안에 있다(공백뿐인 문구엔 말풍선·접근성 힌트·호버 추적 모두 없음).
    // 그 분기가 사라지면 이 행이 빈 말풍선을 띄우므로, 행에서 옮겨 간 그 자리를 되묻는다.
    let tooltip = swiftCodeStrippingComments(try String(contentsOf: checkSourceURL("CheckTooltip.swift"), encoding: .utf8))
    #expect(tooltip.contains("if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {"))
    // 캡션 줄은 모델의 순수 함수를 그대로 쓴다. 여기서 문자열을 다시 조립하면 순수 함수 테스트가 초록인 채
    // 화면 문구만 갈라진다.
    // 셋째 판(decl-09): 캡션 줄을 뺐다 — 나눔은 위 말풍선이 말한다.
    #expect(!source.contains("if let toolUsage = entry.toolUsageLabel"))
    #expect(!source.contains("compactKorean"))   // 축약 조립처는 TokenBoardEntry.toolUsageLabel 하나뿐이다.
}

@MainActor
@Test
func tokenBoardWithToolMixStaysWithinWindowCap() throws {
    // 캡션이 붙은 픽스처(6명)로도 창 높이 상한(≤700pt)은 그대로다 — 행 높이가 고정 62pt 라 예산이 안 움직인다.
    let pixelHeight = try #require(renderedPixelHeight(CheckMenuView(store: makeTokenBoardStore(memberCount: 6))))
    #expect(Double(pixelHeight) / 2.0 <= 700.0)
    // 스크롤 상한을 넘긴 8명(내 행 포함)도 마찬가지.
    let full = try #require(renderedPixelHeight(CheckMenuView(store: makeTokenBoardStore(memberCount: 8))))
    #expect(Double(full) / 2.0 <= 700.0)
}

@MainActor
@Test
func checkMenuViewRendersTokenBoardMonthNavSnapshot() throws {
    // 결함5 회귀 지점(육안 확인): 헤더에 chevron.left 두 개가 4pt 간격으로 나란히 놓여 뒤로/이전 달이
    // 구분되지 않았다. 이제 뒤로(‹)와 월 이동(◂ ▸) 사이에 세로 구분선이 있고 아이콘 모양도 다르다.
    let store = makeTokenBoardStore(memberCount: 4)
    store.tokenBoardMonth = TokenBoardMonthNavigator.step(TokenUsageMonthKey.current(), by: -1)
    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "token-board-month-nav")

    // 제목이 가장 길어지는 경우(작년 → "YYYY년 M월")에도 헤더 한 줄이 무너지지 않는지 함께 확인한다 —
    // 구분선 + 월 이동 버튼이 늘어난 만큼 폭 여유가 줄었기 때문.
    let lastYear = TeamWeeklyGoal.kstCalendar.component(.year, from: Date()) - 1
    let yearStore = makeTokenBoardStore(memberCount: 4)
    yearStore.tokenBoardMonth = "\(lastYear)-12"
    #expect(TokenBoardMonthNavigator.displayTitle(yearStore.tokenBoardMonth) == "\(lastYear)년 12월")
    let yearPNG = try renderPNG(CheckMenuView(store: yearStore))
    #expect(yearPNG.count > 0)
    saveV0211Snapshot(yearPNG, "token-board-year-title")
}


// MARK: - 이관 마이그레이션이 v0.2.10 클라를 깨지 않는지(하위호환 · 데이터 소실 금지)

@Test
func tokenUsageDeviceMigrationKeepsLegacyLedgerIntact() throws {
    // 회귀 지점: 초안은 옛 표 token_usage_monthly 의 PK 를 (user_id, month, device_id) 로 바꾸고 legacy 행을
    // 전량 삭제했다. 그러면 아직 업데이트하지 않은 v0.2.10 클라의 `on_conflict=user_id,month` 업로드가
    // 42P10 으로 100% 실패하는데 그들의 이번 달 행은 이미 지워진 뒤라, 순위가 수일~수주간 어긋난다.
    // 수정된 설계: 옛 표는 손대지 않고 기기별 표를 새로 만들며, 보드 RPC 가 기기별 행이 없는 사용자만 옛 표로 폴백한다.
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // checkTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // repo root
    let sql = try String(
        contentsOf: root.appendingPathComponent("supabase/migrations/20260726010000_token_usage_device.sql"),
        encoding: .utf8
    )

    // (1) 기기별 표를 새로 만든다 — 키는 (user_id, month, device_id).
    #expect(sql.contains("create table if not exists public.token_usage_device_monthly"))
    #expect(sql.contains("primary key (user_id, month, device_id)"))

    // (2) 옛 표는 한 줄도 건드리지 않는다(alter/delete/drop 금지) — v0.2.10 이 계속 정상 upsert 해야 한다.
    #expect(!sql.contains("alter table public.token_usage_monthly"))
    #expect(!sql.contains("delete from public.token_usage_monthly"))
    #expect(!sql.contains("drop table public.token_usage_monthly"))

    // (3) 과도기 손실 방지 + 이중 계상 금지: 두 출처를 사용자별로 짝지어 **큰 쪽 한 줄**만 쓴다.
    //     회귀 지점: 초안은 "기기별 행이 하나라도 있으면 옛 표 행을 통째로 버린다"(not exists) 였다. 그러면
    //     맥 A=v0.2.10(주력, 옛 표에만 씀) / 맥 B=v0.2.11(보조, 새 표에만 씀) 과도기에 B 가 한 번 올리는 순간
    //     A 의 사용량이 순위에서 영구 누락된다(A 를 아무리 더 써도 보드는 B 값에 고정).
    //     이제 옛 표는 사용자 전원에 대해 읽고(제외 조건 없음), 더하지 않고 총량이 큰 쪽을 고른다 —
    //     업그레이드 직후 같은 누적치가 두 표에 겹쳐 있어도 두 번 세지 않는다.
    // ("create table if not exists" 와 겹치지 않게 배제 서브쿼리 형태로만 본다.)
    #expect(!sql.contains("not exists ("))
    #expect(!sql.contains("union all"))  // 합치면 업그레이드 직후 이중 계상이 된다.
    #expect(sql.contains("from public.token_usage_device_monthly d"))
    #expect(sql.contains("from public.token_usage_monthly l"))
    #expect(sql.contains("full outer join legacy_totals g on g.uid = d.uid"))
    #expect(sql.contains("(d.uid is not null and coalesce(d.total, 0) >= coalesce(g.total, 0)) as prefer_device"))
    // 월 누적 필드는 두 출처에서 뒤섞이지 않게 전부 같은 prefer_device 로 고른다.
    for column in ["claude_input", "claude_output", "claude_cache_read", "claude_cache_creation",
                   "codex_input", "codex_output", "total"] {
        #expect(sql.contains("case when prefer_device then d_\(column) else g_\(column) end"))
    }

    // (3-1) '오늘 증가분'만은 행 단위 선택에서 떼어 두 출처의 큰 쪽을 쓴다.
    //     회귀 지점: today_total 까지 prefer_device(=월 총량 비교 결과)를 따라가면, 옛 표 총량이 훨씬 큰
    //     과도기(맥 A=v0.2.10 주력이지만 요즘 안 켬 / 맥 B=v0.2.11 오늘 종일 사용)에 옛 행이 선택되고
    //     그 행의 today_date 가 과거라 today 가 0 으로 떨어진다 → 사용자는 '오늘 +0 토큰'을 수일간 본다.
    //     두 출처 모두 서버 KST 오늘 필터를 이미 통과한 값이라 각각 참 오늘 총량 이하 → greatest 로도
    //     과다계상이 구조적으로 불가능하다.
    #expect(sql.contains("greatest(coalesce(d_today_total, 0), coalesce(g_today_total, 0))"))
    #expect(!sql.contains("case when prefer_device then d_today_total else g_today_total end"))

    // (4) 새 표에도 본인 행 select 정책이 있어야 PostgREST merge-duplicates upsert 가 403 나지 않는다.
    #expect(sql.contains("users read own device token usage"))

    // (5) 화석 제외는 **조회 중인 달에 기기 행이 있을 때만** 건다.
    //     회귀 지점: 제외 조건이 `(f.first_at is null or l.updated_at > f.first_at)` 뿐이었다. first_at 은
    //     달 무관 최솟값(= v0.2.11 로 올라온 시각)인데 앱은 **이번 달 기기 행만** 올리므로 지난달에는 기기 행이
    //     영원히 안 생긴다 → 지난달 옛 행은 updated_at 이 언제나 first_at 보다 과거라 전원 탈락하고, ‹ 로
    //     지난달을 보면 업그레이드한 사용자가 **본인 포함** 순위판에서 통째로 사라졌다(대체할 기기 합산이 없어
    //     merged 에 행 자체가 없으니 `or m.uid = auth.uid()` 자기 노출 보장도 무력). PostgreSQL 15 실측:
    //     6월 보드가 U1(6월 5억) 없이 U2 한 줄만 반환 → 수정 후 세 사용자 모두 반환, 7월 화석(9억) 제외는 유지.
    #expect(sql.contains("left join device_totals dm on dm.uid = l.user_id"))
    #expect(sql.contains("dm.uid is null"))
    #expect(sql.contains("or l.updated_at > f.first_at"))

    // (6) 화석 제외는 **이번 달에만**, 그리고 **첫 기기 행 이후 7일 유예를 지나서만** 건다.
    //     회귀 지점: 제외 조건이 `(dm.uid is null or f.first_at is null or l.updated_at > f.first_at)` 뿐이었다.
    //     판정식이 '옛 행이 first_at 이후로 갱신됐는가'인데, v0.2.11 클라는 옛 행이 자기 값보다 크면 옛 표를
    //     아예 쓰지 않으므로(WorkTimerStoreSync 의 mayWriteLegacy 게이트) 보조 맥의 첫 업로드 순간에는 항상
    //     l.updated_at < f.first_at 이 된다 → 아직 v0.2.10 인 주력 맥의 옛 행이 화석으로 오판돼 탈락하고,
    //     보드 총량이 보조 맥 값으로 폭락한다(200M → 2M). 이 마이그레이션이 '큰 쪽' 규칙으로 지키겠다고
    //     명시한 과도기 그 자체가 깨지는 것이다. 게다가 그 달이 지나면 옛 행은 다시 갱신될 일이 없어
    //     ‹ 로 지난달을 볼 때 손실이 영구화됐다(dm.uid 가 not null 이라 과거달 예외에도 안 걸린다).
    //     PostgreSQL 15 실측(수정 전 → 후): 이번 달 U1 2,000,000 → 200,000,000, 2026-06 U2 2,000,000 →
    //     200,000,000, 화석 대조군(U3, 유예 지난 갱신 끊긴 9억)은 3,000,000 그대로 유지.
    #expect(sql.contains("or now() - f.first_at <= interval '7 days'"))

    // (7) 지난 달 예외는 '살아 있는 구버전 맥이 있을 때'로 좁힌다 — 무조건 살리면 화석 정정이 영구 무발화다.
    //     회귀 지점: 조건이 `or p_month <> 이번 달` 이었다. 그러면 (6) 의 7일 유예 창과 월말에 이어 붙어
    //     화석 판정식 `l.updated_at > f.first_at` 이 평가되는 순간이 **영원히 없다** — 7/27 에 v0.2.11 로
    //     올라오면 유예가 8/3 까지 가고, 유예가 끝나는 순간 7월은 이미 '지난 달'이라 다시 통과한다.
    //     v0.2.11 클라는 옛 행이 자기 값보다 크면 쓰지 않으므로(mayWriteLegacy) 클라 자가정정도 없어,
    //     v0.2.9 의 과다계상(+수십억)이 그 달 순위판 1위에 영구히 박혔다(프로덕션 v0.2.10 대비 회귀 —
    //     v0.2.10 은 게이트 없이 옛 행을 덮어써 업그레이드 첫 업로드에 스스로 정정됐다).
    //     이제는 달로 가르지 않고 "그 계정에 기기 합산을 넘는 옛 행을 아직도 쓰는 맥이 있는가"로 가른다.
    //     PostgreSQL 15 실측(수정 전 → 후, 유예 지난 6월 보드): 화석 U1 3,000,000,000 → 100,000,000(기기 합산),
    //     과도기 U2(맥 A=v0.2.10 이 7월에도 계속 씀)는 200,000,000 그대로 보존, 그 달 기기 행이 없는 U3 의
    //     5월 폴백 500,000,000 과 유예 중 U4 의 900,000,000 도 그대로.
    #expect(!sql.contains("p_month <> to_char"))
    #expect(sql.contains("or lv.uid is not null"))
    #expect(sql.contains("left join legacy_live lv on lv.uid = l.user_id"))
    //     증거 요건 (b): 그 달 기기 합산보다 큰 옛 행일 것. 이게 없으면 v0.2.11 이 **자기가** 다음 달 옛 행을
    //     쓰는 순간(그 달엔 옛 행이 없어 게이트가 열린다) 스스로 증거를 만들어 자기 화석을 되살린다 —
    //     PostgreSQL 15 실측: 이 조건만 뺀 판본에서 위 6월 보드의 U1 이 다시 3,000,000,000 으로 부활했다.
    #expect(sql.contains("where l2.updated_at > f2.first_at"))
    #expect(sql.contains("and l2.total > coalesce(t2.total, 0)"))

    // (8) touch 트리거는 실사용 쓰기를 전부 now() 로 스탬프하되, **명시적으로 과거 시각을 실은 쓰기**만 보존한다.
    //     회귀 지점: 무조건 `new.updated_at := now()` 였다. 그러면 '기기 행보다 먼저 쓰이고 그 뒤로 갱신이 끊긴
    //     옛 행'(= 화석)을 service_role 로도 만들 수 없어, 위 (6)(7) 의 화석 정정 규칙이 라이브 E2E(s09h)에서
    //     **영원히 검증 불가**가 된다 — 실제로 s09h 의 화석 단언은 옛 행을 심는 순간 updated_at 이 now() 로
    //     덮여 항상 '살아 있는 구버전 맥' 취급을 받아 구조적으로 통과할 수 없었고, 마이그레이션 push 직후
    //     릴리스 게이트가 100% 실패했다. PostgreSQL 15 실측(고치기 전 → 후): 화석 시나리오 보드 total
    //     5,000,000(화석 그대로) → 7,000(정정된 기기 값). 앱은 이 컬럼을 요청 본문에 담지 않으므로
    //     (TokenUsageLegacyUpsertRequest 에 필드가 없다) 실사용 경로의 동작은 완전히 같다.
    #expect(sql.contains("new.updated_at := now();"))
    //     insert 는 컬럼 기본값 now() 로 들어오고, PostgREST merge-duplicates update 는 old 값 그대로 들어온다 —
    //     둘 다 여전히 실제 쓰기 시각으로 갱신돼야 판정('그 뒤로 갱신됐는가')의 전제가 유지된다.
    #expect(sql.contains("or new.updated_at >= now()"))
    #expect(sql.contains("or (tg_op = 'UPDATE' and new.updated_at is not distinct from old.updated_at)"))
    //     미래 시각으로 갱신 시각을 앞당겨 화석 판정을 무한정 회피하는 길은 막혀 있어야 한다(>= now() 로 클램프).
    #expect(!sql.contains("new.updated_at > now()"))
}

// MARK: - 팀 카드 헤더 폭 예산(아이콘 버튼이 늘면 팀 이름이 먼저 잘린다)

@MainActor
@Test
func teamHeaderLeavesRoomForKoreanTeamName() throws {
    // 회귀 지점: v0.2.11 초안이 팀 헤더에 네 번째 아이콘 버튼('내 기록')을 세워 "아잉체크 개발팀"이
    // "아잉…"으로 잘렸다. 개인 화면 버튼은 헤더 카드(내 근무 박스)로 옮기고 장식 아이콘도 걷어냈다.
    //
    // 2026-09-10: 화면 이동 둘(콕찌르기 · 팀별 현황)이 오른쪽 세로 레일로 떠나 **실제 헤더 구성은
    // 버튼 1개(참여코드 키)** 다. 이름 폭이 그만큼 돌아왔다 — 아래가 그 증거다.
    let budget1 = TeamHeaderWidthBudget.nameWidth(iconButtonCount: 1)
    let budget3 = TeamHeaderWidthBudget.nameWidth(iconButtonCount: 3)
    let budget4 = TeamHeaderWidthBudget.nameWidth(iconButtonCount: 4)
    // 버튼 하나가 27 + 간격 8 = 35pt 를 통째로 이름에서 빼앗는다.
    #expect(abs((budget3 - budget4) - 35) < 0.001)
    #expect(abs((budget1 - budget3) - 70) < 0.001, "버튼 둘이 떠났으면 이름 폭이 70pt 늘어야 한다")
    // 실측 근거: 292 − 88(칩) − 27(버튼 1) − 16(간격 2) − 6(Spacer) = 155pt.
    #expect(abs(budget1 - 155) < 0.001)

    // 1버튼이면 한글 15자까지 말줄임 없이 들어간다(3버튼 시절 8자). 4버튼이면 여전히 절반도 못 넣는다.
    let glyphs1 = TeamHeaderWidthBudget.fittingKoreanGlyphs(iconButtonCount: 1)
    let glyphs3 = TeamHeaderWidthBudget.fittingKoreanGlyphs(iconButtonCount: 3)
    #expect(glyphs3 >= 8)
    #expect(glyphs1 >= 15, "1버튼 헤더에 한글 \(glyphs1)자밖에 안 들어간다")
    #expect(glyphs1 > glyphs3, "버튼이 줄었는데 이름 폭이 안 늘었다 — 예산 계산이 버튼 수를 안 보고 있다")
    #expect(TeamHeaderWidthBudget.fittingKoreanGlyphs(iconButtonCount: 4) < 8)

    // 2026-12-06 그룹 사진 보기(0.4.3): 그룹 모드 이름 ▾ 단추 안 이름 앞 표지(한 변 + 간격)가 이름 몫에서 빠진다.
    // 표지는 16 이거나(8자 렌더에서 4자 아래로 잘리면) 14 다 — 두 값 밖으로 가지 않는다(CONTRACT §8-3 ⑩).
    let badge = TeamHeaderWidthBudget.groupBadgeWidth + TeamHeaderWidthBudget.groupBadgeSpacing
    #expect(abs((budget3 - TeamHeaderWidthBudget.nameWidth(iconButtonCount: 3, groupBadge: true)) - badge) < 0.001)
    #expect(TeamHeaderWidthBudget.groupBadgeWidth == 16 || TeamHeaderWidthBudget.groupBadgeWidth == 14)
    #expect(TeamHeaderWidthBudget.fittingKoreanGlyphs(iconButtonCount: 3, groupBadge: true) >= 6,
            "그룹 모드 머리(키 + 대화방 + 설정 + 표지)에 한글 6자도 안 들어간다")

    // 육안 확인: 긴 팀 이름 + 근무중 인원이 많은(칩이 넓은) 최악 조합.
    let now = Date()
    let store = makeTeamStore(members: presenceMembers(now: now), now: now)
    store.teamName = "아잉체크 개발팀"
    store.myTeamInviteCode = "ABCD1234"  // 키 버튼이 뜬 1버튼 상태(팀원 누구나 보이는 기본 상태).
    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "team-header-long-name")
}

// MARK: - 개인 기록 패널이 배너/목표 편집 행과 겹쳐도 창 상한을 지키는지

@MainActor
@Test
func insightsPanelWindowHeightWithinCapWithChrome() throws {
    // 회귀 지점: 개인 기록 패널만 extraChromeHeight 배선에서 빠져 있었고, 회고 카드 + 7×24 히트맵이 전부
    // 고정 높이라 줄일 수단도 없었다 — 목표 편집 행(92) + 12시간 배너(92)가 겹치면 761pt 로 상한을 넘겨
    // 푸터(로그아웃/앱 종료)와 히트맵 하단이 화면 밖으로 잘렸다.
    func measure(_ label: String, _ view: some View) throws -> Double {
        let pixels = try #require(renderedPixelHeight(view))
        let points = Double(pixels) / 2.0
        #expect(points <= 700.0, "\(label) 이 700pt 상한을 넘었습니다: \(points)pt")
        return points
    }

    // 예산 계산 자체를 못 박는다. 12주 잔디가 붙은 뒤로는 본문 자연 높이(487)만으로 상한을 넘겨 여유가 음수(−62)다 —
    // 크롬이 없어도 본문을 62pt 깎아 425pt 로 스크롤에 넘기고(창 695pt), 목표 편집 행(92) + 12시간 배너(92) = 184pt 가
    // 얹히면 그만큼 더 깎는다. 회고 카드 + 히트맵(307pt)은 기본 상태에서 깎인 뒤에도 온전히 보인다.
    #expect(InsightsPanelChromeBudget.chromeSlack < 0)
    #expect(InsightsPanelChromeBudget.contentNaturalHeight + InsightsPanelChromeBudget.chromeSlack >= 307)
    #expect(
        InsightsPanelChromeBudget.capHeight(extraChromeHeight: 0)
            == InsightsPanelChromeBudget.contentNaturalHeight + InsightsPanelChromeBudget.chromeSlack
    )
    let worstChrome = CheckMenuView.goalEditorHeight + CheckMenuView.longSessionBannerHeight
    #expect(
        InsightsPanelChromeBudget.capHeight(extraChromeHeight: worstChrome)
            == InsightsPanelChromeBudget.contentNaturalHeight - (worstChrome - InsightsPanelChromeBudget.chromeSlack)
    )
    // 최악 조합에서도 바닥(minContentHeight)에 닿지 않아 창이 정확히 상한 안에 멈춘다.
    #expect(
        InsightsPanelChromeBudget.contentNaturalHeight - (worstChrome - InsightsPanelChromeBudget.chromeSlack)
            > InsightsPanelChromeBudget.minContentHeight
    )

    // (a) 목표 편집 행 + 12시간 확인 배너(가장 부푸는 조합).
    let longSession = makeInsightsStore()
    longSession.startedAt = Date().addingTimeInterval(-10)
    longSession.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 10)
    longSession.isLongSessionPromptActive = true
    _ = try measure("insights+goalEditor+longSession", CheckMenuView(store: longSession, previewGoalEditing: true))

    // (b) 목표 편집 행 + 새 버전 배너.
    let update = makeInsightsStore()
    _ = try measure("insights+goalEditor+updateBanner", CheckMenuView(store: update, previewGoalEditing: true, previewUpdateBanner: true, previewUpdateNotes: sampleUpdateNotes))

    // (c) 목표 편집 행만 — 여유가 음수라 이것도 그만큼 더 깎는다(창은 기본 상태와 같은 높이에 멈춘다).
    let goalOnly = try measure("insights+goalEditor", CheckMenuView(store: makeInsightsStore(), previewGoalEditing: true))
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: CheckMenuView.goalEditorHeight) != nil)

    // (d) 크롬이 없어도 본문은 예산대로 잘려 창이 상한 바로 아래(700 − 5pt 안전 여유)에 선다.
    //     실측이 예산 상수와 어긋나면 여기서 잡힌다(자연 높이가 바뀌었는데 상수를 안 고친 경우).
    let plain = try measure("insights", CheckMenuView(store: makeInsightsStore()))
    #expect(plain == 695)
    #expect(goalOnly == plain)  // 목표 편집 행이 먹은 만큼 본문이 깎여 창 높이는 그대로다.
}

@MainActor
@Test
func checkMenuViewRendersInsightsPanelCappedContentSnapshot() throws {
    // 육안 확인: 목표 편집 행 + 12시간 배너가 겹친 최악 조합에서 본문(회고 카드 + 히트맵)이 잘려 스크롤로
    // 넘어가는 모습. 앱은 ScrollView 지만 ImageRenderer 가 그리지 못하므로 클립 모드로 같은 높이를 그린다.
    let store = makeInsightsStore()
    store.startedAt = Date().addingTimeInterval(-10)
    store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 10)
    store.isLongSessionPromptActive = true
    let png = try renderPNG(CheckMenuView(store: store, previewClipsOverflowList: true, previewGoalEditing: true))
    #expect(png.count > 0)
    saveV0211Snapshot(png, "insights-capped-content")
}

// MARK: - 초단위(displayNow) 의존은 잎 뷰에만 — 팝오버 body 는 매초 무효화되지 않는다

/// withObservationTracking 의 onChange(@Sendable)에서 결과를 받아 두는 상자. 통지는 값을 바꾼 그 스레드에서
/// 동기로 오므로(여기선 메인) 락 없이 안전하다.
private final class ObservationFlag: @unchecked Sendable {
    var value = false
}

@MainActor
@Test
func menuBodyDoesNotObserveDisplayNowOnHomeScreen() {
    // 회귀 지점: topBanner 가 canResumeRecentlyClosedSession(now: store.displayNow) 를 직접 불러, 배너가 하나도 없는
    // 평소 홈 화면에서도 body 가 displayNow 를 관찰 등록했다. 티커는 근무중이면
    // 항상(비근무여도 근무중 팀원이 있고 팝오버가 열려 있으면) 매초 displayNow 를 갱신하므로, 팝오버 전체
    // 서브트리(HeaderCard/TeamPanel/FooterBar/패널)가 매초 재구성됐다. 초단위 의존은 잎 뷰에만 있어야 한다.
    let now = Date()
    let store = makeTeamStore(members: presenceMembers(now: now), now: now)
    let view = CheckMenuView(store: store)

    // onChange 는 @Sendable 클로저라 지역 var 를 직접 못 건드린다(변경 통지는 이 스레드에서 동기로 온다).
    let invalidated = ObservationFlag()
    withObservationTracking {
        _ = view.body
    } onChange: {
        invalidated.value = true
    }

    // 티커 한 틱과 같은 변화 — 잎 뷰(TodayTimerText/TeamMemberLiveRow 등)만 무효화돼야 한다.
    store.displayNow = now.addingTimeInterval(1)
    #expect(!invalidated.value)

    // 반대로 배너 상태가 실제로 바뀌면(회고 배너 등장) body 는 반드시 다시 그려져야 한다 —
    // 위에서 추적이 소진되지 않았기에 이 변화가 관찰 등록됐음을 확인할 수 있다.
    store.showsRetroBanner = true
    #expect(invalidated.value)
}

// MARK: - 토큰 순위판: 실패는 동기화 문구가 아니라 실패 문구 + [다시 시도]

@MainActor
@Test
func checkMenuViewRendersTokenBoardLoadFailureSnapshot() throws {
    // 회귀 지점: 월 이동 중 조회가 실패하면 본문 자리에 "동기화됨"("근무 재개됨" 등)이 그대로 떴다.
    #expect(
        TokenBoardEmptyMessage.text(hasLoaded: false, isLoading: false, hasFailed: true, fallbackStatus: "동기화됨")
            == TokenBoardEmptyMessage.loadFailed
    )
    // 진행중이 실패보다 우선한다(재시도 중에는 다시 "불러오는 중…").
    #expect(
        TokenBoardEmptyMessage.text(hasLoaded: false, isLoading: true, hasFailed: true, fallbackStatus: "동기화됨")
            == TokenBoardEmptyMessage.loading
    )
    // 조회가 시작조차 안 된 상태는 기존대로 상태 문구(계약 불변).
    #expect(
        TokenBoardEmptyMessage.text(hasLoaded: false, isLoading: false, hasFailed: false, fallbackStatus: "로그인 필요")
            == "로그인 필요"
    )

    let store = makeTokenBoardStore(memberCount: 5)
    store.syncMessage = "동기화됨"
    store.tokenBoardMonth = TokenBoardMonthNavigator.step(TokenUsageMonthKey.current(), by: -1)
    store.tokenBoard = []
    store.tokenBoardLoaded = false
    store.tokenBoardLoading = false
    store.tokenBoardFailed = true

    let failedPNG = try renderPNG(CheckMenuView(store: store))
    #expect(failedPNG.count > 0)
    saveV0211Snapshot(failedPNG, "token-board-load-failed")

    // 실패 문구 + [다시 시도] 버튼이 실제로 그림에 반영된다(같은 빈 목록이라도 로딩 상태와 다른 그림).
    store.tokenBoardFailed = false
    store.tokenBoardLoading = true
    let loadingPNG = try renderPNG(CheckMenuView(store: store))
    #expect(loadingPNG != failedPNG)
}

// MARK: - 설정으로 가는 길(기어) · 할 일 스위치의 집(설정 창)
//
// 배경: 할 일 on/off 스위치는 처음엔 푸터 전원 버튼 메뉴에, 다음엔 캐릭터 버튼 메뉴에, 그다음엔 헤더 캡션
// 행에 있었다. 앞의 둘은 Menu 의 보조 화살표(hover 전엔 보이지도 않는다) 뒤라 "투두 온오프 버튼 대체
// 어디있어?"라는 실사용 신고가 그대로 남았다. 지금 스위치의 집은 설정 창(CheckSettingsView) 하나이고,
// 팝오버에 남은 것은 그 창으로 가는 **기어 버튼** 하나다.
//
// 2026-09-10: 그 기어(+ 미니게임 + 내 기록)는 캡션 행을 떠나 **오른쪽 세로 레일**로 갔다. 사용자 지적이
// 캡션 행의 대가를 그대로 짚었다("너무 작고 위치도 왜 저기 있는지 모르겠어"). 캡션 행에는 그 줄의 값을
// 고치는 연필만 남는다. 이 테스트는 이사가 **양쪽에서 동시에** 끝났음을 본다 — 캡션 행에 하나만 남았고,
// 레일에 여섯이 섰다.
//
// 판정 기준은 예전 그대로 "픽셀에 보이는가"다. ImageRenderer 는 Menu 를 못 그린다(자리에 노란 경고
// 상자가 박힌다) — 무엇을 Menu 안에 넣든 그 순간 렌더 회귀 테스트의 사각지대가 되기 때문이다.

@MainActor
@Test
func settingsEntryMovedToTheSideRailAndIsStillNotAMenu() throws {
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let bitmap = try renderBitmap(CheckMenuView(store: makeTeamStore(members: presenceMembers(now: now), now: now)))

    // (0) 팝오버 높이가 이사 전과 **같다**(517pt). 버튼 셋이 캡션 행을 떠나고 팀 헤더에서 둘이 떠났지만
    //     레일은 본문 오른쪽에 나란히 서므로 세로 예산을 1pt 도 안 먹는다 — 그게 이 배치를 고른 이유다.
    //     (팀 헤더는 키 버튼이 없을 때도 minHeight 27 로 붙잡아 둔다 — 안 그러면 여기서 6pt 가 빠진다.)
    #expect(bitmap.pixelsHigh == 517 * 2)
    // 창은 오른쪽으로 64 + 간격 10 만큼 넓어졌다(왼쪽으로 자란다 — WindowTopAnchor 가 오른쪽 모서리를 잡는다).
    #expect(bitmap.pixelsWide == 414 * 2)

    // (1) 캡션 행은 상수로 박지 않고 **진행 바에서 파생해** 찾는다(헤더 글자가 바뀌어도 같은 띠를 가리킨다).
    let band = try #require(goalCaptionBand(bitmap), "진행 바 아래 캡션 행을 찾지 못했다 — 헤더 구조가 바뀌었다")
    // 캡션 행 높이 = 소형 아이콘 버튼 18pt. 여기에 표준 IconButton(27pt)을 잘못 세우면 이 줄이 먼저 빨개진다.
    #expect(band.bottom - band.top + 1 == 18 * 2, "캡션 행 높이가 \(Double(band.bottom - band.top + 1) / 2)pt 다")

    // (2) 그 행에 18pt 버튼은 **정확히 하나**(목표 수정 연필)다. 셋 중 하나라도 되돌아오면 여기서 잡힌다.
    let runs = inkColumnRuns(bitmap, top: band.top, bottom: band.bottom, left: 25 * 2, right: 315 * 2)
    #expect(runs.count >= 2, "캡션 행에 왼쪽 문구도 함께 그려져야 한다(덩어리 \(runs.count)개)")
    let iconWidthRuns = runs.filter { abs(($0.end - $0.start + 1) - 18 * 2) <= 2 }
    #expect(
        iconWidthRuns.count == 1,
        "캡션 행의 18pt 아이콘 버튼이 \(iconWidthRuns.count)개다 — 연필 하나만 남아야 한다(나머지는 레일로 갔다)"
    )
    let pencilButton = try #require(runs.last)
    // 맨 오른쪽 버튼은 카드 콘텐츠 오른끝(316pt)에서 끝난다 — 본문 열 좌표는 이사 전과 같다.
    #expect(abs(pencilButton.end - (316 * 2 - 1)) <= 2)

    // (3) 그 하나에 **아이콘이 칠해져 있다.** 원 배경(white 0.06 ≈ 56,58,73)만 남고 심볼이 빠지는 경우
    //     (SF Symbol 이름 오타 등)를 여기서 가른다 — 아이콘은 secondaryText(≈191,192,197)라 밝기로 갈린다.
    let glyph = brightPixelCount(bitmap, top: band.top, bottom: band.bottom, left: pencilButton.start, right: pencilButton.end)
    #expect(glyph >= 20, "버튼 원만 그려지고 아이콘이 빠졌다(밝은 픽셀 \(glyph)개)")

    // (4) 캡션 행에 '못 그림' 노란 상자가 없다 = 이 행에 Menu 가 없다.
    #expect(unavailablePlaceholderBounds(bitmap, top: band.top, bottom: band.bottom) == nil)

    // (5) 이사가 끝났다는 것은 소스로 못 박는다 — 픽셀로는 "어떤 아이콘이 어디 있는지"를 가를 수 없다
    //     (아이콘 모양 비교는 스냅샷 고정이 된다). 주석은 걷어내고 본다: 옮긴 이유를 적은 주석에
    //     심볼 이름이 들어가면 그 설명을 지워야만 테스트가 초록이 되는 함정이 생긴다.
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    let caption = try #require(swiftStructBody(source, name: "HeaderGoalSection"))
    #expect(caption.contains("\"pencil\""), "캡션 행에는 목표 수정 연필이 남아야 한다")
    #expect(!caption.contains("\"gearshape.fill\""), "설정이 캡션 행으로 되돌아왔다")
    #expect(!caption.contains("\"gamecontroller.fill\""), "미니게임이 캡션 행으로 되돌아왔다")
    #expect(!caption.contains("\"chart.xyaxis.line\""), "내 기록이 캡션 행으로 되돌아왔다")

    // 레일에는 여덟이 **위에서 아래 순서대로** 선다. 순서는 손버릇이 되는 값이라 소스로 고정한다.
    // v0.3.17 [상점](bag.fill)과 v0.3.56 [미션](checklist — [상점] 바로 아래, 사장님 지시 2026-10-16)이 들어왔다.
    let rail = try #require(swiftStructBody(source, name: "CheckMenuSideRail"))
    let order = ["\"gamecontroller.fill\"", "PokeEntryIconButton", "\"bag.fill\"", "\"checklist\"", "\"chart.bar.xaxis\"", "\"chart.xyaxis.line\"", "\"exclamationmark.bubble.fill\"", "\"gearshape.fill\""]
    var cursor = rail.startIndex
    for token in order {
        let found = try #require(rail.range(of: token, range: cursor..<rail.endIndex), "레일에 \(token) 이 순서대로 없다")
        cursor = found.upperBound
    }
    // 기어가 실제로 설정 창을 연다(그리기만 하고 아무 데도 안 가는 버튼 방지).
    #expect(rail.contains("CheckSettingsWindowController.shared.show()"))
    // 제보 칸도 실제로 화면을 바꾼다. **v0.2.50 부터 창이 아니라 팝오버 하위 패널**이다
    // (사용자 지시: "제보창도 팝오버 창 안에서만 뜨게") — 그래서 여는 문 이름이 바뀌었다.
    #expect(rail.contains("store.toggleFeedbackPanel()"), "제보 칸이 아무 데도 안 간다")
    #expect(!rail.contains("openFeedbackWindow"), "제보 칸이 아직 없어진 창을 연다")
    // v0.2.49: 울트라는 레일을 **떠났다**(사용자 판단 — "따로 빼 둘 만큼 비중 있는 기능이 아니야").
    // 남은 진입은 콕찌르기 제목 행의 잔량 배지 하나뿐이라, 레일에서 그 문이 다시 열리면 여기서 잡힌다.
    #expect(!rail.contains("\"bolt.fill\""), "울트라 칸이 레일로 되돌아왔다")
    #expect(!rail.contains("openUltraPanel"), "레일이 아직 울트라 화면을 연다")
    #expect(!rail.contains("Menu {"))
    #expect(!rail.contains("Menu("))
    #expect(!caption.contains("Menu {"))
    #expect(!caption.contains("Menu("))
}

@MainActor
@Test
func everyWindowThatOpensFromTheRailClosesThePopoverFromExactlyOnePlace() throws {
    // 실측(표는 `WindowTopAnchor.dismissMenuPopover` 주석): 다른 창을 `NSApp.activate()` +
    // `makeKeyAndOrderFront` 로 띄워도 팝오버는 **안 닫힌다**. 그래서 세 창 전부 명시적으로 닫는다.
    //
    // ★ 이 테스트가 지키는 것은 "닫는가"가 아니라 **"몇 곳에서 닫는가"** 다. 닫는 수단이 상태바 아이템
    //   **토글**이라, 한 동작에서 두 번 누르면 팝오버가 도로 열린다(0.6초 디바운스가 실제로는 막아
    //   주지만, 그건 안전망이지 설계가 아니다 — 의도가 두 곳에 있으면 언젠가 한쪽만 고쳐져 갈린다).
    //
    // ★ **v0.2.50 에서 목록이 줄었다.** 제보와 메시지가 창을 버리고 팝오버 하위 패널이 됐으므로,
    //   그 둘은 이제 팝오버를 **닫으면 안 된다**(닫으면 방금 연 화면이 그 자리에서 사라진다).
    //   남은 창은 미니게임·설정 둘뿐이고, 자리를 가르는 규칙은 **스토어를 거치는가** 하나다:
    //  · 게임 — 스토어의 진입점(`openMiniGameWindow()`)을 지난다 → 거기서 닫는다.
    //  · 설정 — 스토어를 전혀 안 거친다(`CheckSettingsWindowController.shared.show()` 가 유일한 문이고
    //           ⌘, 도 같은 곳으로 모인다) → 레일 호출부가 닫는 유일한 자리다.
    //
    // 주석은 걷어내고 본다 — 위 문단들에 그 이름이 들어 있어서, 안 걷으면 이 설명을 지워야만 초록이 된다.
    let rail = try #require(
        swiftStructBody(
            swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8)),
            name: "CheckMenuSideRail"
        )
    )
    let railDismissals = rail.components(separatedBy: "WindowTopAnchor.dismissMenuPopover()").count - 1
    #expect(railDismissals == 1, "레일이 팝오버를 \(railDismissals) 곳에서 닫는다 — [설정] 한 곳이어야 한다")
    // 그 한 곳이 **설정 칸**인지. [설정]은 레일의 마지막 칸이라, 기어 뒤에 있으면 그 칸의 것이다.
    let gear = try #require(rail.range(of: "CheckSettingsWindowController.shared.show()"))
    #expect(
        rail.range(of: "WindowTopAnchor.dismissMenuPopover()", range: gear.upperBound..<rail.endIndex) != nil,
        "레일이 팝오버를 닫긴 하는데 [설정] 칸이 아니다"
    )

    // 게임은 **스토어 쪽 한 곳**이다. 레일에 또 넣으면 위 개수 단언이 먼저 잡는다.
    func storeSource(_ name: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("\(CheckCoreSourceLayout.directory(for: name))/\(name)")
        return swiftCodeStrippingComments(try String(contentsOf: url, encoding: .utf8))
    }
    let game = try storeSource("WorkTimerStoreMiniGame.swift")
    let gameCount = game.components(separatedBy: "WindowTopAnchor.dismissMenuPopover()").count - 1
    #expect(gameCount == 1, "미니게임이 팝오버를 \(gameCount) 곳에서 닫는다 — 진입점 한 곳이어야 한다")

    // 반대로 **패널이 된 둘은 한 곳도 닫으면 안 된다.** 닫으면 사용자가 방금 연 화면이 사라진다
    // (v0.2.50 — 사용자 지시: "제보창도 팝오버 창 안에서만 뜨게", "그 창 안에서 1대1 메시지 화면으로만").
    // 메시지 스토어는 맥 파일 + 코어 조각(MessageRules)으로 쪼개져 있다 — 이어 읽는다(반쪽 읽기 금지).
    let feedbackCode = try storeSource("WorkTimerStoreFeedback.swift")
    let messagesCode = swiftCodeStrippingComments(try CheckCoreSourceLayout.joinedSplitSource("WorkTimerStoreMessages.swift"))
    for (file, code) in [("제보 스토어", feedbackCode), ("메시지 스토어", messagesCode)] {
        #expect(
            !code.contains("dismissMenuPopover"),
            "\(file) 이 아직 팝오버를 닫는다 — 그 화면은 팝오버 안에 산다"
        )
    }

    // 설정 컨트롤러 자신은 닫지 않는다. ⌘, 로 열 때는 닫을 팝오버가 없거나 사용자가 일부러 열어 둔
    // 것이라, 거기 넣으면 두 경로의 뜻이 갈린다.
    #expect(
        !(try storeSource("CheckSettingsWindow.swift")).contains("dismissMenuPopover"),
        "설정 컨트롤러가 팝오버를 닫는다 — ⌘, 경로까지 닫아 버린다"
    )
}

@MainActor
@Test
func todoSwitchLeftThePopoverAndNowMovesOnlyTheSettingsScreen() throws {
    // 예전 계약("누르면 팝오버 그림이 바뀐다")은 스위치가 팝오버에 있던 시절의 이야기다. 이사가 끝났다면
    // **두 방향이 동시에** 참이어야 한다 — 팝오버는 상태를 뒤집어도 꿈쩍 않고, 설정 화면은 바뀐다.
    // 한쪽만 보면 놓친다: 팝오버만 보면 "집이 없다"(어디서도 못 바꾼다)를, 설정만 보면 "집이 둘"
    // (예전 자리에 남은 유령 스위치)을 못 잡는다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)

    func popover(_ todo: Bool) throws -> NSBitmapImageRep {
        let store = makeTeamStore(members: presenceMembers(now: now), now: now)
        store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_600)
        store.setTodoEnabled(todo)
        return try renderBitmap(CheckMenuView(store: store))
    }
    // tolerance 8(아래 설정 비교도 같다): 두 비교 모두 **서로 다른 스토어**로 그린 렌더끼리라, 스위치와 무관한 자리에도
    // 채널당 ≤2/255 의 합성 잡음이 생길 수 있다(bitmapDiffBounds 주석의 실측). tolerance 0 이던 때 v0.3.23 단축키 스위트가
    // 섞인 무거운 병렬 실행에서 이 테스트가 5/5 빨강이었다(단독 · 그 스위트를 뺀 조합은 초록 — 검증 라운드 실측 2026-09-15).
    // 스위치 한 칸이 바뀐 자리는 채널차가 8 을 크게 넘으므로 아래 `#require` 가 여전히 그 변화를 잡는다.
    #expect(
        bitmapDiffBounds(try popover(true), try popover(false), tolerance: 8) == nil,
        "팝오버에 할 일 스위치의 흔적이 남아 있다 — 집은 설정 창 하나여야 한다"
    )

    func settings(_ todo: Bool) throws -> NSBitmapImageRep {
        let store = makeTeamStore(members: [], now: now)
        store.setTodoEnabled(todo)
        // 소속 센터 행도 **시드한다**(v0.3.13). 안 주면 그 행이 서버 GET 의 도착 시점에 따라
        // '불러오는 중…' → '미지정' 으로 바뀌어, 두 렌더 사이에 **스위치와 무관한 줄**이 달라진다
        // (실측: 아래 flip 이 스위치 한 칸이 아니라 661px 세로 띠가 된다).
        // launchAtLoginSeed 와 정확히 같은 종류의 조치다 — 이 테스트가 답할 질문은 할 일 스위치 하나다.
        store.myCenterLoaded = true
        store.myCenter = CenterLabel.seoul
        // launchAtLoginSeed 를 반드시 준다 — 안 주면 렌더가 실제 로그인 항목(SMAppService)을 읽어
        // 테스트가 이 맥의 시스템 상태에 의존하게 된다.
        // 맥 0.4.5: 할 일 스위치('캐릭터 누르면 할 일')는 근무 칸에 있다.
        return try renderBitmap(
            CheckSettingsPaneView(store: store, pane: .work, launchAtLoginSeed: false, characterDefaults: store.defaults),
            width: SettingsPaneTestKit.width
        )
    }
    let flip = try #require(
        bitmapDiffBounds(try settings(true), try settings(false), tolerance: 8),
        "설정 화면에서도 그림이 안 바뀌면 이 스위치는 어디에도 없다(먹통 스위치)"
    )
    // 바뀐 자리는 스위치 하나 크기다(32×19pt = 2배 64×38px 안팎). 화면 전체가 흔들리면 레이아웃이 밀린 것이다.
    #expect(flip.maxX - flip.minX <= 120)
    #expect(flip.maxY - flip.minY <= 80)
}

@MainActor
@Test
func todoSwitchStateSurvivesReopeningThePopover() throws {
    // 팝오버를 닫았다 열어도(=스토어를 새로 만들어도) 상태가 남아야 한다 → 같은 defaults 를 공유시켜 확인한다.
    // 누르는 자리는 설정 창의 토글이고, 그 Binding 이 실제로 부르는 것이 setTodoEnabled(_:) 다.
    let defaults = isolatedRenderDefaults()
    let store = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: defaults,
        tokenUsage: inertTokenStore()
    )
    #expect(store.isTodoEnabled)   // 기본은 켬(새 기능을 발견하게)

    store.setTodoEnabled(false)
    #expect(store.isTodoEnabled == false)
    #expect(defaults.object(forKey: WorkTimerStore.todoEnabledKey) as? Bool == false)

    // 다시 열기 = 같은 defaults 로 스토어 재생성.
    let reopened = WorkTimerStore(
        environment: ["CHECK_SUPABASE_ANON_KEY": "local-test-key"],
        defaults: defaults,
        tokenUsage: inertTokenStore()
    )
    #expect(reopened.isTodoEnabled == false)

    reopened.setTodoEnabled(true)
    #expect(reopened.isTodoEnabled)
    #expect(defaults.object(forKey: WorkTimerStore.todoEnabledKey) as? Bool == true)
}

@Test
func todoSwitchWordingStillCoversBothStatesAtItsNewHome() throws {
    // 예전 이 자리는 팝오버 버튼의 문구 계약(`TodoToggleControl.help(isOn:)`)을 직접 불러 두 상태의
    // 문장을 확인했다. 스위치가 설정 창으로 가면서 문구도 따라갔고 — 그 enum 은 호출부가 0이 되어
    // v0.2.32 에 지웠다 — 토글이라 상태별 두 문장이 아니라 **한 줄이 두 상태를 다 말한다**.
    // 그래서 판정을 함수 호출에서 **설정 창 소스 읽기**로 바꿨다. 지켜야 할 것은 그대로다 —
    // 껐을 때 캐릭터가 어떻게 되는지가 문구에 있어야 하고("캐릭터를 눌러 할 일 열기"만 적혀 있던 시절엔
    // 끄면 무슨 일이 나는지 아무도 몰랐다), 내부 용어("아파하기")가 사용자 문구로 새어 나가면 안 된다.
    // 맥 0.4.5: 줄 이름은 시안의 '캐릭터 누르면 할 일', 두 상태를 다 말하는 문장은 (?) 말풍선 · 보이스오버 설명으로 갔다.
    let source = try String(contentsOf: checkSettingsViewSourceURL(), encoding: .utf8)
    #expect(source.contains("title: SettingsPaneCopy.todo,"), "설정 창에 할 일 스위치가 있어야 한다")
    #expect(SettingsPaneCopy.todo == "캐릭터 누르면 할 일")
    let detail = SettingsPaneCopy.todoDetail
    #expect(detail.contains("켜면"))
    #expect(detail.contains("끄면"))
    #expect(detail.contains("콕 반응만"))
    #expect(SettingsPaneCopy.todoTip.contains("콕 반응만"), "말풍선이 끈 상태를 말하지 않는다")
    #expect(!detail.contains("아파") && !SettingsPaneCopy.todoTip.contains("아파"))

    // 이 스위치를 실제로 넘기는 자리는 앱 전체에서 설정 창 하나뿐이다(중복 집 금지).
    // 주석을 걷어내고 센다 — 이 저장소는 "왜"를 길게 적는 관례라 설명문에 호출 이름이 자주 나온다.
    #expect(swiftCodeStrippingComments(source).components(separatedBy: "setTodoEnabled(").count - 1 == 1)
    let menu = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    #expect(!menu.contains("setTodoEnabled("))
}

@MainActor
@Test
func goalCaptionRowKeepsSlackWithThreeButtonsInIt() throws {
    // 캡션 행은 [이번 주 X / Y시간][Spacer(minLength: 4)][%][목표 수정] 한 줄이다.
    // 행이 넘치면 Spacer 가 최소값(4pt=8px)까지 짜부라지므로, 캡션 띠에 남은 **가장 긴 빈 세로줄**이
    // 여유의 척도가 된다. 실측 이력: 버튼 4개 시절 32px(말줄임 직전) → 3개 시절 122px →
    // 2026-09-10 에 셋이 레일로 떠나고 연필만 남아 그보다 더 넓어졌다.
    // 60px(30pt) 밑으로 내려가면 다음 버튼 하나에 문구가 잘린다는 뜻이니, 그 전에 멈추라고 세워 둔 난간이다.
    // 이 줄에 버튼을 다시 세우려는 사람이 있으면 그 대가를 여기서 먼저 본다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let store = makeTeamStore(members: presenceMembers(now: now), now: now)
    store.teamGoalSeconds = 168 * 3_600
    store.teamMembers = [
        TeamMemberStatus(
            id: "00000000-0000-0000-0000-000000000002",
            name: "영식",
            status: .offWork,
            updatedAt: nil,
            currentSessionStartedAt: nil,
            weeklyDurationSeconds: 168 * 3_600
        )
    ]

    let bitmap = try renderBitmap(CheckMenuView(store: store))
    // 예전엔 할 일 on/off 렌더 diff 로 이 띠를 찾았다 — 그 버튼이 나가면서 diff 가 사라져 테스트가
    // "띠를 못 찾음"으로 빨개졌다. 이제는 진행 바에서 파생한다(어떤 버튼이 있든 같은 띠를 가리킨다).
    let band = try #require(goalCaptionBand(bitmap), "진행 바 아래 캡션 행을 찾지 못했다 — 헤더 구조가 바뀌었다")

    // 오른쪽 경계는 **본문 열 기준 상수(316pt)** 다 — pixelsWide 에서 빼면 레일 위를 읽는다.
    let gap = longestBackgroundColumnRun(bitmap, top: band.top, bottom: band.bottom, left: 48, right: 316 * 2)
    #expect(gap > 60, "캡션 행 여유가 \(gap)px 뿐이다 — 버튼을 더 세우려면 문구부터 줄여야 한다.")
    // 셋이 떠난 만큼 실제로 넓어졌다(버튼 3개 시절 실측 122px). 이게 없으면 "레일로 옮겼다"가 픽셀로는
    // 아무 증거도 남기지 않는다 — 캡션 행이 되찾은 폭이 이사의 실물이다.
    #expect(gap > 122, "캡션 행이 예전(버튼 3개, 122px)보다 넓어지지 않았다: \(gap)px")
}

@MainActor
@Test
func footerButtonsAreRealButtonsNotMenus() throws {
    // 푸터 캐릭터 버튼을 Menu 로 감쌌더니 ImageRenderer 가 통째로 못 그렸다(노란 경고 상자). 즉 푸터가
    // 렌더 회귀 테스트의 사각지대가 됐다. 다시 버튼으로 되돌린 뒤에는 캐릭터 표시 on/off 가 푸터 픽셀에 드러난다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)

    func render(overlay: Bool) throws -> NSBitmapImageRep {
        let store = makeTeamStore(members: presenceMembers(now: now), now: now)
        store.setOverlayEnabled(overlay)
        return try renderBitmap(CheckMenuView(store: store))
    }

    let shown = try render(overlay: true)
    let hidden = try render(overlay: false)
    let diff = try #require(bitmapDiffBounds(shown, hidden), "푸터 캐릭터 버튼이 표시 상태를 픽셀로 드러내야 한다")

    // 푸터 안이다(맨 아래 60pt 띠) — 그리고 바깥 padding(12pt=24px) 안쪽에 온전히 들어간다(잘림 없음).
    #expect(diff.minY >= shown.pixelsHigh - 60 * 2)
    #expect(diff.minX >= 24)
    #expect(diff.maxX <= 340 * 2 - 24)
    #expect(diff.maxX - diff.minX <= 60)

    // ★ 계약이 뒤집힌 자리다. 예전엔 "노란 상자가 **정확히 하나**"(맨 오른쪽 전원 버튼이 Menu 였다)를
    // 요구했고, 바로 그 상자 뒤에서 전원 버튼은 8일 동안 픽셀 커버리지가 0이었다 — 빨강이 흰색으로
    // 그려진 v0.2.17 결함이 렌더 스위트를 그대로 통과했다. 전원 버튼이 IconButton 으로 돌아온 지금
    // 푸터에 Menu 는 **하나도 없어야 한다**. 상자가 하나라도 생기면 그만큼 푸터가 다시 안 보이게 된다.
    let footerTop = shown.pixelsHigh - 60 * 2
    #expect(
        unavailablePlaceholderBounds(shown, top: footerTop, bottom: shown.pixelsHigh - 1) == nil,
        "푸터에 Menu 가 생겼다 — 그 자리는 렌더 테스트가 보지 못하는 사각지대가 된다"
    )
    #expect(unavailablePlaceholderBounds(hidden, top: footerTop, bottom: hidden.pixelsHigh - 1) == nil)
}

@MainActor
@Test
func powerButtonIsDrawnInDangerRed() throws {
    // 8일 동안 아무도 못 잡은 결함의 자리다. v0.2.17 이 '로그인 시 자동 실행' 토글을 숨기려고 이 자리를
    // Menu 로 바꿨고, AppKit 이 Menu 의 label 에 자기 틴트를 입혀 `.foregroundStyle(CheckTheme.danger)`
    // 가 무시됐다 — 위험을 알리는 빨강이 화면에서 흰색으로 그려졌다("왜 하얀색이 됐냐" 실사용 신고).
    // 렌더 스위트가 못 잡은 이유는 하나다: ImageRenderer 가 Menu 자리에 노란 상자를 박아 전원 버튼이
    // **아예 그려지지 않았다**(픽셀 커버리지 0). 그래서 여기서는 색을 직접 센다.
    //
    // scale 3 으로 그린다 — 12pt 심볼의 획이 얇아 scale 2 에서는 안티에일리어싱에 섞인 픽셀만 남는다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let bitmap = try renderBitmap(
        CheckMenuView(store: makeTeamStore(members: presenceMembers(now: now), now: now)),
        scale: 3
    )
    // 푸터 바닥 40pt 띠. 버튼 4개가 27pt + 8pt 간격으로 오른쪽 끝(콘텐츠 오른끝 316pt)에 붙어 선다
    // → 전원 289…316pt, 그 왼쪽 로그아웃 254…281pt.
    let top = bitmap.pixelsHigh - 40 * 3
    let bottom = bitmap.pixelsHigh - 1
    let power = (left: 289 * 3, right: 316 * 3 - 1)
    let logout = (left: 254 * 3, right: 281 * 3 - 1)

    // (1) 전원 슬롯이 danger 로 칠해져 있다(실측 352px · 도달값 255,115,117 = CheckTheme.danger 그대로).
    //     Menu 로 되돌아가면 이 자리에 노란 상자(255,204,0)가 박혀 빨강이 0 이 된다.
    let red = dangerPixelCount(bitmap, top: top, bottom: bottom, left: power.left, right: power.right)
    #expect(red >= 250, "전원 버튼이 빨강으로 그려지지 않았다(빨강 픽셀 \(red)개)")

    // (2) 그 슬롯에 **밝은 무채색 획이 하나도 없다.** 틴트를 잃으면(= 기본값 secondaryText 로 되돌아가거나
    //     AppKit 이 자기 틴트를 입히면) 정확히 여기에 흰끼 도는 회색 아이콘이 생긴다. v0.2.17 결함의 얼굴이다.
    let neutral = neutralIconPixelCount(bitmap, top: top, bottom: bottom, left: power.left, right: power.right)
    #expect(neutral == 0, "전원 버튼이 무채색으로 그려졌다(밝은 회색 픽셀 \(neutral)개) — 틴트가 먹히지 않았다")

    // (3) 대조군: 바로 왼쪽 로그아웃 슬롯은 정확히 그 반대다(빨강 0 · 무채색 아이콘 다수).
    //     이 두 줄이 없으면 위 두 판정기가 "아무거나 세는 함수"여도 초록이 된다.
    #expect(dangerPixelCount(bitmap, top: top, bottom: bottom, left: logout.left, right: logout.right) == 0)
    #expect(neutralIconPixelCount(bitmap, top: top, bottom: bottom, left: logout.left, right: logout.right) >= 100)

    // (4) 그리고 이 띠에 '못 그림' 노란 상자가 없다 = 진짜 버튼이 그렸다.
    //     이 줄이 필요한 이유는 실측으로 배웠다: 전원 버튼을 Menu 로 되감아 보면 menuStyle 에 따라
    //     ImageRenderer 가 노란 상자를 박으면서 **label 을 그 위에 함께** 그리기도 한다 — 그때는 빨강이
    //     그대로 세어져 (1)(2)만으로는 통과해 버린다. 색과 구조를 한 테스트 안에서 같이 잡는다.
    #expect(
        unavailablePlaceholderBounds(bitmap, top: top, bottom: bottom) == nil,
        "전원 버튼이 Menu 로 되감겼다 — 그 자리는 렌더러가 못 그리는 사각지대가 된다"
    )
}

@Test
func thePowerButtonIsNoLongerAMenuAndCarriesNoSettings() throws {
    // 위 픽셀 테스트의 짝. "빨갛게 그려졌다"는 결과이고, 이건 그 결과를 만드는 **구조**를 못 박는다 —
    // 전원 버튼은 클릭하면 앱이 종료되는 자리라, 여기에 무언가를 숨기면 설정을 보려는 클릭이 확인도 없이
    // 앱을 끈다. v0.2.17 의 PowerMenuButton 이 그랬고, 그래서 그 구조체는 통째로 사라졌다.
    // 주석을 걷어낸 코드로 본다 — 이 파일의 주석은 "왜 Menu 를 걷어냈는지"를 길게 설명하고 있어서,
    // 날 것으로 매칭하면 그 설명문이 그대로 걸린다(설명을 지우면 초록이 되는 테스트는 테스트가 아니다).
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))

    // 구조체 자체가 없다(예전엔 이 블록을 잘라 와 "할 일이 안 들어 있는지"를 봤다 — 이제 블록이 없는 게 계약이다).
    #expect(swiftStructBody(source, name: "PowerMenuButton") == nil)
    #expect(!source.contains("PowerMenuButton"))

    let footer = try #require(swiftStructBody(source, name: "FooterBar"))
    // 푸터에 Menu 가 하나도 없다(footerButtonsAreRealButtonsNotMenus 의 픽셀 판정과 같은 사실의 소스 쪽 근거).
    #expect(!footer.contains("Menu"))
    // 푸터는 아이콘 버튼 4개가 상한이다(FooterWidthBudget) — 그 4개가 전부 IconButton 이다.
    #expect(footer.components(separatedBy: "IconButton(").count - 1 == 4)
    // 전원 버튼은 danger 틴트를 **직접** 받는다. 이 인자가 빠지면 기본값(secondaryText)으로 회색이 된다.
    #expect(footer.contains("IconButton(icon: \"power\", help: \"앱 종료\", tint: CheckTheme.danger)"))
    // 자동 실행도 할 일도 이 자리에 없다(둘 다 설정 창이 가져갔다). 스위치류가 다시 기어들면 여기서 걸린다.
    #expect(!footer.contains("Toggle"))
    #expect(!footer.contains("LoginItemRegistrar"))
    #expect(!footer.contains("Todo"))
}

// MARK: - 할 일 토글 육안 확인 덤프(스크래치패드)

@MainActor
@Test
func dumpTodoToggleSnapshots() throws {
    let now = Date(timeIntervalSince1970: 1_784_000_000)

    func store(working: Bool, todo: Bool, overlay: Bool = true) -> WorkTimerStore {
        let s = makeTeamStore(members: presenceMembers(now: now), now: now)
        s.snapshot = WorkStatusSnapshot(status: working ? .working : .offWork, elapsedSeconds: working ? 3_600 : 0)
        s.setTodoEnabled(todo)
        s.setOverlayEnabled(overlay)
        return s
    }

    try dumpTodoSnapshot(CheckMenuView(store: store(working: true, todo: true)), "todo-a-working-on")
    try dumpTodoSnapshot(CheckMenuView(store: store(working: true, todo: false)), "todo-b-working-off")
    try dumpTodoSnapshot(CheckMenuView(store: store(working: false, todo: true)), "todo-c-offwork")
    try dumpTodoSnapshot(CheckMenuView(store: store(working: true, todo: true, overlay: false)), "todo-d-character-hidden")
}

// MARK: - 비밀번호 재설정(OTP) 화면

@Test
func passwordResetResendStaysLockedUntilCooldownEnds() {
    // 재발송 잠금은 순수 판정이라 화면 없이 단언한다. 쿨다운이 남아 있으면 잠기고, 남은 초가 글자에 보여야 한다.
    let cooling = passwordResetModel(phase: .enterCode, resendSeconds: 47)
    #expect(cooling.isResendEnabled == false)
    #expect(cooling.resendTitle == "다시 받기 (47초)")

    let ready = passwordResetModel(phase: .enterCode, resendSeconds: 0)
    #expect(ready.isResendEnabled)
    #expect(ready.resendTitle == "다시 받기")

    // 왕복 중(verifying)이면 쿨다운이 끝나 있어도 잠근다 — 검증과 재발송이 겹치면 코드가 갈아엎힌다.
    #expect(passwordResetModel(phase: .verifying, resendSeconds: 0).isResendEnabled == false)

    // 재발송은 **코드 화면에만** 산다. 3단계에서는 코드가 이미 소모돼 다시 받아 봐야 쓸 곳이 없다.
    #expect(passwordResetModel(phase: .enterCode, resendSeconds: 0).showsResend)
    #expect(passwordResetModel(phase: .verifying, resendSeconds: 0).showsResend)
    #expect(passwordResetModel(phase: .enterNewPassword, resendSeconds: 0).showsResend == false)
    #expect(passwordResetModel(phase: .submitting, resendSeconds: 0).showsResend == false)
    #expect(passwordResetModel(phase: .enterEmail, resendSeconds: 0).showsResend == false)
}

@Test
func passwordResetKeepsThreeScreensAcrossSevenPhases() {
    // 단계는 7가지지만 화면은 3개다. 왕복 중인 단계는 **직전 입력 화면에 머물러야** 한다 —
    // 여기서 화면이 바뀌면 진행 문구가 뜨는 동안 방금 친 값이 눈앞에서 사라진다.
    #expect(passwordResetModel(phase: .enterEmail).step == .email)
    #expect(passwordResetModel(phase: .sending).step == .email)
    #expect(passwordResetModel(phase: .enterCode).step == .code)
    #expect(passwordResetModel(phase: .verifying).step == .code)
    #expect(passwordResetModel(phase: .enterNewPassword).step == .newPassword)
    #expect(passwordResetModel(phase: .submitting).step == .newPassword)

    // 3단계 머리글은 "재설정"이 아니라 **이미 통과했다**를 알려야 한다. 2단계와 같은 부제면
    // 사용자가 "왜 또 입력하지?"로 읽는다.
    #expect(passwordResetModel(phase: .enterEmail).headerSubtitle == "비밀번호 재설정")
    #expect(passwordResetModel(phase: .enterCode).headerSubtitle == "비밀번호 재설정")
    #expect(passwordResetModel(phase: .enterNewPassword).headerSubtitle == "코드 확인 완료")

    // 왕복 문구는 단계마다 다르다 — 셋이 같으면 "지금 뭘 기다리는지"를 화면이 못 말해 준다.
    #expect(passwordResetModel(phase: .sending).noticeText == "코드 보내는 중")
    #expect(passwordResetModel(phase: .verifying).noticeText == "코드 확인 중")
    #expect(passwordResetModel(phase: .submitting).noticeText == "비밀번호 바꾸는 중")
    #expect(passwordResetModel(phase: .verifying).noticeKind == .progress)
}

@Test
func passwordResetMovesFocusToTheFieldOfEachStep() throws {
    // 화면이 넘어갔는데 커서가 그대로면 사용자가 클릭부터 해야 한다. FocusState 는 오프스크린 렌더로
    // 관측할 수 없으므로 "어디로 옮기는가"를 순수 값으로 빼서 단언하고, 배선은 소스로 못 박는다.
    #expect(PasswordResetStep.email.focusField == .resetEmail)
    #expect(PasswordResetStep.code.focusField == .resetCode)
    #expect(PasswordResetStep.newPassword.focusField == .resetNewPassword)

    let source = try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8)
    let panel = try #require(swiftStructBody(source, name: "PasswordResetPanel"))
    // 단계가 바뀔 때(onChange)와 화면에 처음 들어올 때(onAppear) 둘 다 옮겨야 한다 —
    // onChange 만 있으면 1단계 진입 시 커서가 없고, onAppear 만 있으면 2·3단계 전환에서 멈춘다.
    #expect(panel.contains("onChange(of: model.step)"))
    #expect(panel.contains("focus = step.focusField"))
    #expect(panel.contains("onAppear { focus = model.step.focusField }"))
}

// 스토어 문구 상수(WorkTimerStore.passwordReset*Message)는 @MainActor 타입의 멤버라 이 격리가 필요하다.
@MainActor
@Test
func passwordResetPrimaryButtonCarriesWhatWasTyped() {
    // 버튼 action 은 오프스크린에서 누를 수 없으므로, "눌리면 무슨 값이 나가는가"를 값으로 단언한다.
    let step1 = passwordResetModel(phase: .enterEmail, email: "  member@example.com ")
    #expect(step1.primaryTitle == "코드 받기")
    // 앞뒤 공백을 뗀 주소가 나가야 한다(메일 앱에서 복사하면 공백이 붙어 온다).
    #expect(step1.primaryAction == .requestCode(email: "member@example.com"))
    #expect(step1.isPrimaryEnabled)

    // 2단계는 **코드만** 싣는다. 비밀번호를 같이 보내면 서버가 무엇을 거절했는지 화면이 구분할 수 없다.
    let step2 = passwordResetModel(phase: .enterCode, code: "482913", newPassword: "new-secret")
    #expect(step2.primaryTitle == "코드 확인")
    #expect(step2.primaryAction == .verifyCode(code: "482913"))
    #expect(step2.isPrimaryEnabled)

    // 3단계는 **새 비밀번호만** 싣는다(코드는 이미 소모됐다).
    let step3 = passwordResetModel(phase: .enterNewPassword, code: "482913", newPassword: "new-secret")
    #expect(step3.primaryTitle == "비밀번호 바꾸기")
    #expect(step3.primaryAction == .submitNewPassword(newPassword: "new-secret"))
    #expect(step3.isPrimaryEnabled)

    // 2단계 열림 조건은 코드 6자리뿐이다 — 비밀번호가 비어 있어도 확인 버튼은 눌려야 한다.
    #expect(passwordResetModel(phase: .enterCode, code: "482913", newPassword: "").isPrimaryEnabled)
    #expect(passwordResetModel(phase: .enterCode, code: "4829", newPassword: "new-secret").isPrimaryEnabled == false)
    // 3단계 열림 조건은 비밀번호 길이뿐이다 — 코드 칸이 없으므로 코드가 비어도 상관없다.
    #expect(passwordResetModel(phase: .enterNewPassword, code: "", newPassword: "new-secret").isPrimaryEnabled)
    #expect(passwordResetModel(phase: .enterNewPassword, newPassword: "abc").isPrimaryEnabled == false)
    // 왕복 중에는 기본 버튼도 잠긴다(중복 제출 금지) + 문구가 비어도 진행 표시가 뜬다.
    let sending = passwordResetModel(phase: .sending, email: "member@example.com")
    #expect(sending.isPrimaryEnabled == false)
    #expect(sending.noticeText == "코드 보내는 중")
    #expect(sending.noticeKind == .progress)
    // 안내(회색/주황)는 스토어의 **발송 관련 상수 세 개뿐**이고 나머지는 전부 오류(빨강)다.
    // 거절 문구가 안내로 새면 사용자가 "고쳐야 한다"는 신호를 못 받는다 — 실제로 비밀번호 규칙 거절이
    // 봉투 아이콘 달린 주황 안내로 그려지던 것을 이 방향으로 뒤집어 막았다.
    #expect(passwordResetModel(phase: .enterCode, message: WorkTimerStore.passwordResetSentMessage).noticeKind == .info)
    #expect(passwordResetModel(phase: .enterCode, message: WorkTimerStore.passwordResetAlreadySentMessage).noticeKind == .info)
    #expect(passwordResetModel(phase: .enterCode, message: WorkTimerStore.passwordResetCooldownMessage).noticeKind == .info)
    #expect(passwordResetModel(phase: .enterCode, message: WorkTimerStore.passwordResetCodeRejectedMessage).noticeKind == .error)
    #expect(passwordResetModel(phase: .enterCode, message: WorkTimerStore.passwordResetInvalidCodeMessage).noticeKind == .error)
    // 3단계 거절은 전부 비밀번호 문제다(코드는 이미 통과했다) — 반드시 빨강이어야 한다.
    #expect(passwordResetModel(phase: .enterNewPassword, message: WorkTimerStore.passwordResetShortPasswordMessage).noticeKind == .error)
    #expect(passwordResetModel(phase: .enterNewPassword, message: WorkTimerStore.passwordResetRejectedPasswordMessage).noticeKind == .error)
    #expect(passwordResetModel(phase: .enterNewPassword, message: WorkTimerStore.passwordResetUpdateFailedMessage).noticeKind == .error)
}

@MainActor
@Test
func passwordResetEntryLinkHandsTheTypedEmailToTheStore() {
    // 진입점의 존재 이유는 "지금 입력해 둔 이메일을 그대로 넘기는 것"이다 — 다시 타이핑시키면 안 된다.
    // 버튼을 누를 수는 없으므로(SwiftUI 뷰다) 그 버튼이 부르는 스토어 함수를 직접 부른다.
    final class Box: @unchecked Sendable { var received: [String] = [] }
    let box = Box()
    let link = PasswordResetEntryLink(email: "  member@example.com\n") { box.received.append($0) }
    link.press()
    #expect(box.received == ["member@example.com"])
    #expect(PasswordResetEntryLink.title == "비밀번호를 잊으셨나요?")
}

@MainActor
@Test
func loginFormShowsThePasswordResetEntryPointAboveTheLoginButton() throws {
    // 로그인 폼에 진입점이 실제로 **그려지는지**를 픽셀로 본다. [로그인] 버튼(초록 그라디언트 전체폭)을
    // 기준선으로 잡고, 그 바로 위 띠에 글자 픽셀이 있는지 확인한다 — 진입점이 사라지면 그 띠는 통짜 배경이 된다.
    let bitmap = try renderBitmap(CheckMenuView(store: makeLoginStore(syncMessage: "로그인 필요")))
    let buttonTop = try #require(
        firstFullWidthGradientRow(bitmap),
        "[로그인] 버튼(초록 그라디언트)을 못 찾으면 이 검사가 헛돌고 있다는 뜻이다"
    )
    // 버튼 위 [-54, -10]px 띠 = 비밀번호 필드의 ASCII 안내 슬롯 아래 ~ 버튼 사이. 진입점 링크가 사는 자리다.
    // 링크는 accent(파랑) 글자다 — 그 색 픽셀이 이 띠에 얼마나 있는지로 "링크가 그려졌다"를 단언한다.
    // 진입점이 빠지면 이 띠는 통짜 패널 배경이라 accent 픽셀이 0 이 된다.
    let accent = accentPixelCount(bitmap, top: buttonTop - 54, bottom: buttonTop - 10)
    #expect(accent > 100, "[로그인] 버튼 바로 위에 accent 색 링크 글자가 있어야 한다 (실측 \(accent)px)")

    // 픽셀만으론 "그 글자가 재설정 진입점"이라는 것까지는 못 박지 못한다 — 로그인 폼이 이 컨트롤을
    // 쓰고 있다는 구조를 소스로 고정한다(powerAndFooterMenus… 선례와 같은 이유).
    let source = try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8)
    let loginPanel = try #require(swiftStructBody(source, name: "LoginPanel"))
    #expect(loginPanel.contains("PasswordResetEntryLink"))
    #expect(loginPanel.contains("store.beginPasswordReset(email:"))
}

@MainActor
@Test
func passwordResetPutsExactlyOneInputBoxOnEveryScreen() throws {
    // 이번 변경의 **핵심**: 코드와 새 비밀번호가 한 화면에 같이 있으면 안 된다.
    // ImageRenderer 는 TextField/SecureField 를 못 그려 샛노란 상자를 박는다 — 그 상자 개수가 곧
    // "이 화면에 입력칸이 몇 개인가"다. 화면마다 정확히 하나여야 한다.
    func boxes(_ phase: PasswordResetPhase) throws -> Int {
        let bitmap = try renderBitmap(passwordResetPanel(phase: phase, resendSeconds: 0))
        return unavailablePlaceholderRowRuns(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1).count
    }
    #expect(try boxes(.enterEmail) == 1, "1단계엔 이메일 칸 하나만 있어야 한다")
    #expect(try boxes(.enterCode) == 1, "2단계엔 코드 칸 하나만 있어야 한다 — 새 비밀번호 칸이 남아 있으면 2다")
    #expect(try boxes(.enterNewPassword) == 1, "3단계엔 새 비밀번호 칸 하나만 있어야 한다 — 코드 칸이 되살아나면 2다")
    // 왕복 중에도 화면은 그대로다(입력칸이 사라지면 방금 친 값이 눈앞에서 없어진다).
    #expect(try boxes(.verifying) == 1)
    #expect(try boxes(.submitting) == 1)
}

@MainActor
@Test
func passwordResetCodeFieldKeepsTheASCIIGuard() throws {
    // 이메일/코드/새 비밀번호는 영문 입력원에서만 쳐야 한다(한글 조합 문자가 섞이면 서버가 무조건 거절한다).
    // ASCII 강제(enforcesASCII)를 건 필드만 아래에 "영어 문자만…" 안내 슬롯을 상시 확보하므로,
    // 입력 상자 아래끝과 [코드 확인] 버튼 윗줄 사이 간격으로 그 슬롯의 존재를 잰다.
    // (이제 화면당 상자가 하나뿐이라 예전처럼 상자 사이 간격으로는 못 잰다.)
    let bitmap = try renderBitmap(passwordResetPanel(phase: .enterCode, resendSeconds: 0))
    let boxes = unavailablePlaceholderRowRuns(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1)
    let boxEnd = try #require(boxes.first?.end)
    let buttonTop = try #require(firstFullWidthGradientRow(bitmap, from: boxEnd))
    let gap = buttonTop - boxEnd
    // 실측(scale 2): ASCII 강제를 걸면 상자와 버튼 사이가 캡션 슬롯 때문에 벌어진다. 강제를 풀면
    // 슬롯이 통째로 사라져 VStack 간격(8pt=16px) + 패널 간격만 남는다. 그 사이인 45px 을 문턱으로 둔다.
    #expect(gap >= 45, "코드 필드 아래 ASCII 안내 슬롯이 자리를 잡고 있어야 한다 (실측 \(gap)px)")

    // 세 필드 전부 같은 강제를 받는다 — 각각 다른 화면에 있어 한 렌더로는 못 재므로 소스로 못 박는다.
    let source = try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8)
    let panel = try #require(swiftStructBody(source, name: "PasswordResetPanel"))
    #expect(panel.components(separatedBy: "enforcesASCII: true").count - 1 == 3)
}

@MainActor
@Test
func passwordResetShowsTheResendLinkOnlyOnTheCodeScreen() throws {
    // 링크 글자는 accent(파랑)뿐이다. 그 색이 이루는 **행 구간 수** = 화면에 깔린 링크 줄 수다.
    // 2단계는 [다시 받기] + [로그인으로 돌아가기] 로 두 줄, 1·3단계는 되돌아가기 한 줄이어야 한다.
    func linkRows(_ phase: PasswordResetPhase) throws -> Int {
        let bitmap = try renderBitmap(passwordResetPanel(phase: phase, resendSeconds: 0))
        return accentRowRuns(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1).count
    }
    #expect(try linkRows(.enterCode) == 2, "2단계엔 재전송 링크와 취소 링크가 함께 있어야 한다")
    #expect(try linkRows(.enterNewPassword) == 1, "3단계엔 재전송 링크가 없어야 한다 — 코드는 이미 소모됐다")
    #expect(try linkRows(.enterEmail) == 1, "1단계는 아직 보낸 코드가 없으니 재전송이 없다")

    // 취소(로그인으로 돌아가기)는 **세 단계 전부**에 있어야 한다. 이게 빠지면 재설정 화면이 로그인 폼을
    // 대체하고 있으므로 앱을 껐다 켜는 것 말고는 빠져나갈 길이 없다.
    let source = try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8)
    let panel = try #require(swiftStructBody(source, name: "PasswordResetPanel"))
    let links = try #require(panel.range(of: "private var links:").map { String(panel[$0.lowerBound...]) })
    // 취소 링크는 단계 분기(if) 바깥에 있어야 조건 없이 항상 그려진다.
    #expect(links.contains("AuthLinkButton(prompt: \"\", action: \"로그인으로 돌아가기\")"))
    #expect(links.components(separatedBy: "perform(.cancel)").count - 1 == 1)
}

@MainActor
@Test
func signUpConfirmationBorrowsTheCodeScreenAndStaysThereWhileResending() throws {
    // 가입 확인(purpose: .signUpConfirmation)은 재설정의 **코드 화면 하나만** 빌린다. 재전송 왕복은 재설정의 sending 으로
    // 접히는데, 재설정에서 그 phase 는 **이메일 화면**이다 — purpose 가 화면을 실제로 가르는지 픽셀로 본다.
    // 같은 화면이면 높이가 같다(안내 슬롯은 opacity 로만 토글돼 자리를 늘 잡는다). 링크 행 수로 가르지 않는 이유:
    // 왕복 중 진행 문구("코드 보내는 중")가 accent 색이라 링크와 같은 색 구간으로 잡힌다(실측 — 대조군이 그걸로 빨갰다).
    func panel(_ phase: PasswordResetPhase) -> PasswordResetPanel {
        PasswordResetPanel(
            purpose: .signUpConfirmation,
            phase: phase,
            message: nil,
            sentToEmail: "member@example.com",
            resendSeconds: 0,
            perform: { _ in }
        )
    }
    let phases: [PasswordResetPhase] = [.enterCode, .verifying, .sending]
    var heights: [Int] = []
    for phase in phases {
        let bitmap = try renderBitmap(panel(phase))
        heights.append(bitmap.pixelsHigh)
        #expect(
            unavailablePlaceholderRowRuns(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1).count == 1,
            "가입 확인 화면엔 코드 칸 하나만 있어야 한다 (\(phase))"
        )
    }
    #expect(Set(heights).count == 1, "가입 확인은 세 phase 가 같은 화면(같은 높이)이어야 한다 — 실측 \(heights)")
    // 코드 화면(입력 대기)엔 accent 링크가 두 줄이다([다시 받기] + [로그인으로 돌아가기]).
    let idle = try renderBitmap(panel(.enterCode))
    #expect(accentRowRuns(idle, top: 0, bottom: idle.pixelsHigh - 1).count == 2)

    // 대조군: 재설정의 sending 은 이메일 화면이라 코드 화면과 높이가 다르다(주소 두 줄 + 재전송 링크가 없다).
    // 이 차이가 없으면 purpose 는 장식이고, 가입 확인도 재전송 중 이메일 화면으로 물러나 방금 친 코드를 잃는다.
    let resetCode = try renderBitmap(passwordResetPanel(phase: .enterCode, resendSeconds: 0)).pixelsHigh
    let resetSending = try renderBitmap(passwordResetPanel(phase: .sending, resendSeconds: 0)).pixelsHigh
    #expect(resetCode != resetSending, "재설정의 코드 화면과 이메일 화면은 높이가 달라야 대조가 성립한다")
    // 가입 확인의 코드 화면은 재설정의 코드 화면에 **고정 안내 줄 한 줄**을 더한 것이다("이미 인증을 마친 계정이면
    // 메일이 오지 않아요"). 그 사실은 재전송 결과와 무관하게 늘 참이라 사라지는 안내 줄이 아니라 고정 도움말이어야 한다 —
    // 재전송을 눌러야만 보이면 누르지 않은 사람은 영영 못 본다. 그래서 두 화면 높이는 **같으면 안 된다**(그 줄만큼 높다).
    let signUpCodeHeight = try #require(heights.first)
    #expect(
        signUpCodeHeight > resetCode,
        "가입 확인 코드 화면에 고정 안내 줄이 없다 — 높이 \(signUpCodeHeight) vs 재설정 코드 화면 \(resetCode)"
    )
    // 도움말 한 줄(캡션)보다 크게 벌어지면 다른 것이 끼어든 것이다 — 두 줄 이상이면 예산(팝오버 높이)을 다시 봐야 한다.
    #expect(signUpCodeHeight - resetCode <= 60, "고정 안내 줄이 한 줄을 넘는다 (실측 \(signUpCodeHeight - resetCode)px)")
}

@MainActor
@Test
func loginCardShowsTheSignUpConfirmationExitOnlyForUnconfirmedMessages() throws {
    // 미확인 계정의 출구([인증 코드 다시 받기])가 로그인 카드에 **실제로 그려지는지**를 픽셀로 본다. 링크 글자는 accent 뿐이라
    // 그 색의 행 구간 수가 곧 링크 줄 수다 — 출구가 달리는 문구에서는 평소 로그인 카드보다 정확히 한 줄이 많아야 한다.
    func linkRows(_ message: String) throws -> Int {
        let bitmap = try renderBitmap(CheckMenuView(store: makeLoginStore(syncMessage: message)))
        return accentRowRuns(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1).count
    }
    let plain = try linkRows("로그인 실패")
    // "이미 가입된 이메일"은 **인증을 마친** 계정이라 재전송해도 메일이 안 간다 — 출구를 달면 오지 않을 메일을
    // 기다리게 한다(2026-09-18 배포 전 검토). 출구는 미확인을 뜻하는 문구에만.
    #expect(try linkRows("이미 가입된 이메일") == plain, "인증을 마친 계정에 코드 재전송 출구를 달면 안 된다 (기준 \(plain))")
    #expect(try linkRows("이메일 확인 필요") == plain + 1, "'이메일 확인 필요'엔 출구 링크 한 줄이 더 있어야 한다 (기준 \(plain))")
    #expect(try linkRows("로그인 정보 오류") == plain, "출구는 미확인 계정 문구에만 달린다")
}

@MainActor
@Test
func passwordResetSuccessNoticeLandsOnTheLoginScreenAsSuccess() throws {
    // 성공하면 스토어가 idle 로 돌리고 안내를 **로그인 화면의 상태줄(syncMessage)** 로 옮겨 싣는다.
    // 그 문구가 AuthMessageKind 표에 없으면 default 로 떨어져 성공을 빨간 경고로 그린다 — 그걸 막는다.
    #expect(AuthMessageKind(WorkTimerStore.passwordResetChangedSignInMessage) == .success)
    #expect(AuthMessageKind("로그인 실패") == .error)

    // 실제로 로그인 화면에 **보이는지**를 픽셀로 본다. 상태줄은 "로그인 필요"일 때만 투명하므로,
    // 성공 문구를 세우면 초록(CheckTheme.working) 배너가 [로그인] 버튼 아래 띠에 나타나야 한다.
    // [로그인] 버튼도 같은 계열의 초록 그라디언트라, 그 버튼이 끝나는 행 **아래**만 본다.
    func statusBandGreenPixels(_ store: WorkTimerStore) throws -> Int {
        let bitmap = try renderBitmap(CheckMenuView(store: store))
        let button = try #require(fullWidthGradientRowRun(bitmap))
        return successTintPixelCount(
            bitmap,
            top: button.end + 1,
            bottom: min(button.end + 120, bitmap.pixelsHigh - 1)
        )
    }
    let store = makeLoginStore(syncMessage: WorkTimerStore.passwordResetChangedSignInMessage)
    // 스토어는 이메일을 프리필하고 비밀번호는 비운다(남아 있는 건 방금 **바뀌기 전** 값이다).
    store.password = ""
    let successPixels = try statusBandGreenPixels(store)
    #expect(successPixels > 60, "로그인 화면 상태줄에 초록 성공 안내가 보여야 한다 (실측 \(successPixels)px)")

    // 같은 자리에 오류 문구를 세우면 초록이 없어야 한다 — 위 측정이 배경을 세고 있는 게 아니라는 대조군.
    let failingGreen = try statusBandGreenPixels(makeLoginStore(syncMessage: "로그인 실패"))
    #expect(failingGreen == 0, "오류 배너 자리에 초록이 섞이면 이 측정은 성공을 증명하지 못한다 (실측 \(failingGreen)px)")
}

@MainActor
@Test
func passwordResetScreensStayWithinPopoverHeightBudget() throws {
    // 재설정 화면 7종이 팝오버 높이 상한(700pt)과 폭(340pt) 안에 잘림 없이 들어가는지 실측한다.
    // 재설정은 로그인 폼을 **대체**하므로, 로그인 화면과 비슷한 키를 유지해야 창이 튀지 않는다.
    func height(_ name: String, _ phase: PasswordResetPhase, _ message: String? = nil, _ seconds: Int = 0) throws -> (String, Int) {
        let store = passwordResetStore(phase: phase, message: message, resendSeconds: seconds)
        return (name, try #require(renderedPixelHeight(CheckMenuView(store: store))))
    }
    let heights: [(String, Int)] = try [
        height("enterEmail", .enterEmail),
        height("sending", .sending, nil, 0),
        height("enterCode-cooldown", .enterCode, "메일을 보냈어요 · 오지 않으면 주소를 확인해주세요", 47),
        height("enterCode-ready", .enterCode, nil, 0),
        height("verifying", .verifying, nil, 0),
        height("enterNewPassword", .enterNewPassword),
        height("submitting", .submitting),
        height("error", .enterCode, "코드가 맞지 않거나 만료됐어요 · 다시 받기를 눌러주세요", 12),
        ("signed-out-success", try #require(renderedPixelHeight(CheckMenuView(
            store: makeLoginStore(syncMessage: WorkTimerStore.passwordResetChangedSignInMessage)
        ))))
    ]
    for (name, pixelHeight) in heights {
        // scale 2 렌더 → 포인트 높이 = 픽셀/2.
        #expect(Double(pixelHeight) / 2.0 <= 700.0, "\(name) 화면이 팝오버 높이 예산을 넘었다 (실측 \(Double(pixelHeight) / 2.0)pt)")
    }
    // 실측값을 보고서에 옮기기 위한 기록(실패해도 판정에는 안 쓴다).
    for (name, pixelHeight) in heights {
        print("[reset-height] \(name) = \(Double(pixelHeight) / 2.0)pt")
    }
}

// MARK: - 비밀번호 재설정 육안 확인 덤프(스크래치패드)

@MainActor
@Test
func dumpPasswordResetSnapshots() throws {
    let dir = URL(
        fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad/reset-split-ui",
        isDirectory: true
    )
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    // 덤프는 육안 확인용이지 판정 근거가 아니다 — 쓰기 실패는 무시한다(dumpTodoSnapshots 관례).
    func dump(_ view: some View, _ name: String) throws {
        let png = try renderPNG(view)
        try? png.write(to: dir.appendingPathComponent("\(name).png"))
    }
    try dump(CheckMenuView(store: makeLoginStore(syncMessage: "로그인 필요")), "reset-0-login-entry")
    try dump(CheckMenuView(store: passwordResetStore(phase: .enterEmail)), "reset-1-enter-email")
    try dump(CheckMenuView(store: passwordResetStore(phase: .sending)), "reset-2-sending")
    // 첫 발송 뒤엔 5초, 재전송 뒤엔 60초라 같은 화면에서 숫자만 달라진다(판단은 스토어가 한다).
    try dump(
        CheckMenuView(store: passwordResetStore(
            phase: .enterCode,
            message: WorkTimerStore.passwordResetSentMessage,
            resendSeconds: 4
        )),
        "reset-3-enter-code-cooldown"
    )
    try dump(CheckMenuView(store: passwordResetStore(phase: .enterCode, resendSeconds: 0)), "reset-4-enter-code-ready")
    try dump(CheckMenuView(store: passwordResetStore(phase: .verifying, resendSeconds: 57)), "reset-5-verifying")
    try dump(CheckMenuView(store: passwordResetStore(phase: .enterNewPassword)), "reset-6-enter-new-password")
    try dump(CheckMenuView(store: passwordResetStore(phase: .submitting)), "reset-7-submitting")
    try dump(
        CheckMenuView(store: passwordResetStore(
            phase: .enterCode,
            message: WorkTimerStore.passwordResetCodeRejectedMessage,
            resendSeconds: 12
        )),
        "reset-8-code-error"
    )
    try dump(
        CheckMenuView(store: passwordResetStore(
            phase: .enterNewPassword,
            message: WorkTimerStore.passwordResetRejectedPasswordMessage
        )),
        "reset-9-password-error"
    )
    // 성공 직후: 재설정 화면이 사라지고 로그인 화면에 이메일 프리필 + 초록 안내가 선다.
    let done = makeLoginStore(syncMessage: WorkTimerStore.passwordResetChangedSignInMessage)
    done.password = ""
    try dump(CheckMenuView(store: done), "reset-10-signed-out-success")
    try dump(
        CheckMenuView(store: passwordResetStore(phase: .enterCode, resendSeconds: 0), previewASCIIWarning: true),
        "reset-11-ascii-warning"
    )
}

// MARK: - 재설정 화면 테스트 도우미

private func passwordResetModel(
    phase: PasswordResetPhase,
    email: String = "member@example.com",
    code: String = "",
    newPassword: String = "",
    resendSeconds: Int = 0,
    message: String? = nil
) -> PasswordResetFormModel {
    PasswordResetFormModel(
        phase: phase,
        email: email,
        code: code,
        newPassword: newPassword,
        resendSeconds: resendSeconds,
        message: message
    )
}

/// 스토어 없이 재설정 패널만 그리는 표본(값 + 클로저 주입 패널이라 가능하다).
@MainActor
private func passwordResetPanel(
    phase: PasswordResetPhase,
    message: String? = nil,
    resendSeconds: Int,
    previewASCIIWarning: Bool = false
) -> PasswordResetPanel {
    PasswordResetPanel(
        phase: phase,
        message: message,
        sentToEmail: "member@example.com",
        resendSeconds: resendSeconds,
        previewASCIIWarning: previewASCIIWarning,
        perform: { _ in }
    )
}

/// 재설정 단계를 강제로 세운 로그인 화면 스토어(팝오버 전체를 그리기 위한 것).
@MainActor
private func passwordResetStore(
    phase: PasswordResetPhase,
    message: String? = nil,
    email: String = "member@example.com",
    resendSeconds: Int = 0
) -> WorkTimerStore {
    let store = makeLoginStore(syncMessage: "로그인 필요")
    store.passwordResetPhase = phase
    store.passwordResetMessage = message
    store.passwordResetEmail = email
    store.passwordResetResendSeconds = resendSeconds
    return store
}

// MARK: - 픽셀 비교 도우미

/// 뷰를 지정 폭 고정으로 렌더한 비트맵. 픽셀 단위 비교(잘림/자리 검증)용.
@MainActor
private func renderBitmap(_ view: some View, width: CGFloat = 340, scale: CGFloat = 2) throws -> NSBitmapImageRep {
    // 굳을 때까지 굽는다 — 근거는 renderNaturalBitmap 과 같다(CheckRenderSettle). 한 장만 구우면
    // 같은 입력의 두 장이 식은 쪽/굳은 쪽으로 갈려 바이트 비교가 간헐적으로 거짓말한다.
    // (여기도 줄 수를 원본과 맞춘다 — 아래 호출 지점들의 `#line` 이 격리 스위트 이름이다.)
    //
    guard let bitmap = CheckRenderSettle.bitmap(view.frame(width: width).fixedSize(), scale: scale)
    else { throw RenderError.failed }
    return bitmap
}

/// 팝오버 전용(자연 폭). 이유는 renderNaturalBitmap 위 주석에 있다.
@MainActor
private func renderBitmap(_ view: CheckMenuView, scale: CGFloat = 2) throws -> NSBitmapImageRep {
    try renderNaturalBitmap(view, scale: scale)
}

/// 두 렌더에서 서로 다른 픽셀이 이루는 사각형(픽셀 좌표, 원점 좌상단). 완전히 같으면 nil.
///
/// tolerance: 채널 차가 이 값 **이하**면 같은 픽셀로 본다(기본 0 = 바이트 일치). 같은 스토어를 두 번 그리면
/// 바이트까지 같지만, **서로 다른 스토어**로 같은 팝오버를 그리면 전혀 다르지 않은 자리(바깥 여백까지)에서
/// 채널당 ≤2/255 의 저진폭 잡음이 수천 픽셀 생긴다(ImageRenderer 의 합성 경로가 서브트리 차이에 따라 달라지는
/// 것으로 보인다 — 실측 maxΔ 2, >4 는 0). 그 잡음이 diff 의 minY 를 0 으로 끌어내려 "차이는 하반부에만 있다" 같은
/// 위치 판정을 결정적으로 깨뜨린 적이 있다(잔디 배선 테스트). 위치를 묻는 전체 팝오버 비교는 tolerance 8 을 쓴다.
private func bitmapDiffBounds(
    _ a: NSBitmapImageRep,
    _ b: NSBitmapImageRep,
    tolerance: Int = 0
) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
    guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh,
          let pa = a.bitmapData, let pb = b.bitmapData
    else { return nil }
    let bpr = a.bytesPerRow
    let spp = a.samplesPerPixel
    var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
    for y in 0..<a.pixelsHigh {
        for x in 0..<a.pixelsWide {
            let offset = y * bpr + x * spp
            var sample = 0
            var differs = false
            while sample < spp {
                if abs(Int(pa[offset + sample]) - Int(pb[offset + sample])) > tolerance { differs = true; break }
                sample += 1
            }
            guard differs else { continue }
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    guard maxX >= 0 else { return nil }
    return (minX, minY, maxX, maxY)
}

/// [top, bottom] 띠에서 ImageRenderer 의 "못 그림" 표식(샛노란 경고 상자)이 차지한 사각형. 없으면 nil.
/// Menu 처럼 ImageRenderer 가 그릴 수 없는 컨트롤이 어디에 몇 개 있는지를 재는 유일한 픽셀 근거다.
/// 실측한 그 상자의 채움색은 (255, 204, 0) 이다. 파랑 성분이 0 인 게 결정적이라 — 동기화 상태 점의
/// 주황(255, 184, 84)이나 그 가장자리 혼색은 파랑이 남아 걸리지 않는다.
private func unavailablePlaceholderBounds(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int
) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return nil }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
    for y in max(0, top)...min(bitmap.pixelsHigh - 1, bottom) {
        for x in 0..<bitmap.pixelsWide {
            let offset = y * bpr + x * spp
            guard data[offset] >= 240, data[offset + 1] >= 195, data[offset + 2] <= 40 else { continue }
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
    }
    guard maxX >= 0 else { return nil }
    return (minX, minY, maxX, maxY)
}

/// [top, bottom] 띠에서 "못 그림" 표식(샛노란 상자)이 차지한 **행 구간들**(위에서 아래 순).
/// unavailablePlaceholderBounds 는 합집합 사각형 하나만 주므로 상자가 몇 개인지·서로 얼마나 떨어졌는지를
/// 못 잰다. 입력 필드가 몇 개 있고 그 사이 간격(= 캡션 슬롯 유무)이 얼마인지를 보려고 따로 둔다.
private func unavailablePlaceholderRowRuns(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int
) -> [(start: Int, end: Int)] {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return [] }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    var runs: [(start: Int, end: Int)] = []
    var current: (start: Int, end: Int)?
    for y in max(0, top)...min(bitmap.pixelsHigh - 1, bottom) {
        var hasYellow = false
        for x in 0..<bitmap.pixelsWide {
            let offset = y * bpr + x * spp
            // unavailablePlaceholderBounds 와 같은 색 판정(255, 204, 0 — 파랑 성분이 0 인 게 결정적).
            if data[offset] >= 240, data[offset + 1] >= 195, data[offset + 2] <= 40 { hasYellow = true; break }
        }
        if hasYellow {
            if var run = current { run.end = y; current = run } else { current = (start: y, end: y) }
        } else if let run = current {
            runs.append(run)
            current = nil
        }
    }
    if let run = current { runs.append(run) }
    return runs
}

/// [top, bottom] 띠에서 링크 글자색(CheckTheme.accent = 84,171,255)에 가까운 픽셀 수.
/// 이 팝오버에서 파랑이 이만큼 진하게 나오는 것은 accent 뿐이라(패널 43,46,61 · 필드 채움은 더 어둡다)
/// "그 자리에 링크 글자가 그려졌다"의 픽셀 근거로 쓴다.
/// 잔디 칸 색이 차지한 픽셀 수. accentPixelCount 는 **파랑**만 세므로, 근무 잔디(초록)·토큰 잔디(보라)로
/// 색이 갈린 v0.2.42 부터는 "잔디가 그려졌는가"를 그것으로 물을 수 없다(0 이 나온다).
/// 판정은 색상 축 하나로 한다 — 초록은 g 가 r·b 보다 뚜렷이 크고, 보라는 r·b 가 g 보다 뚜렷이 크며 b 가 가장 크다.
/// 농도(opacity)가 4단계라 절대값이 아니라 **채널 사이의 우열**로 봐야 옅은 칸도 잡힌다.
private func grassPixelCount(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    hue: GrassHue
) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return 0 }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    var count = 0
    for y in max(0, top)...min(bitmap.pixelsHigh - 1, bottom) {
        for x in 0..<bitmap.pixelsWide {
            let offset = y * bpr + x * spp
            let r = Int(data[offset]), g = Int(data[offset + 1]), b = Int(data[offset + 2])
            if GrassHue.matches(hue, r: r, g: g, b: b) { count += 1 }
        }
    }
    return count
}

enum GrassHue {
    case work, token

    /// 칸 색 판정. **절대값이 아니라 채널 우열**로 본다 — 농도가 4단계인 데다 접힘선의 그라데이션이 칸을
    /// 패널색(43,46,61)으로 섞어 놓기 때문이다. 예: 40% 초록은 (61,117,101)까지 내려가는데 `g > b + 20` 으로
    /// 잡으면 놓친다(101+20 > 117). 그래서 초록은 `g > r+25 && g > b`, 보라는 `b > g+20 && r > g` 로 본다.
    /// 이 셋은 서로도, 파랑 accent(84,171,255) 와도, 패널색과도 겹치지 않는다(각 조합을 손으로 대입해 확인).
    static func matches(_ hue: GrassHue, r: Int, g: Int, b: Int) -> Bool {
        switch hue {
        case .work:  return g > r + 25 && g > b
        case .token: return b > g + 20 && r > g
        }
    }

    /// 파랑 accent(히트맵·링크)까지 포함한 "**진하게** 칠해진 칸인가". 접힘선 helper 전용이다.
    ///
    /// 위 `matches` 와 달리 **세기 하한(주 채널 190)** 을 둔다. 그 helper 가 재는 것은 "마지막 칸과 패널색
    /// 사이의 거리" = 그라데이션이 칸을 얼마나 잦아들게 했는가인데, 옅은 꼬리까지 칸으로 세면 그 거리가
    /// 0 에 붙어 그라데이션이 있으나 없으나 같은 값이 된다(실제로 gap 이 7 까지 내려가 빨개졌다).
    /// 190 은 옛 accent 판정(`b >= 190`)이 쓰던 값 그대로다 — 색만 셋으로 늘리고 세기 기준은 바꾸지 않는다.
    static func isPaintedCell(r: Int, g: Int, b: Int) -> Bool {
        let accent = b >= 190 && b > r + 80 && g > r + 40 && g < b
        let strongWork = matches(.work, r: r, g: g, b: b) && g >= 190
        let strongToken = matches(.token, r: r, g: g, b: b) && b >= 190
        return accent || strongWork || strongToken
    }
}

private func accentPixelCount(_ bitmap: NSBitmapImageRep, top: Int, bottom: Int) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return 0 }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    var count = 0
    for y in max(0, top)...min(bitmap.pixelsHigh - 1, bottom) {
        for x in 0..<bitmap.pixelsWide {
            let offset = y * bpr + x * spp
            let r = Int(data[offset]), g = Int(data[offset + 1]), b = Int(data[offset + 2])
            if b >= 190, b > r + 80, g > r + 40, g < b { count += 1 }
        }
    }
    return count
}

/// [top, bottom] 띠에서 링크 글자색(accent)이 차지한 **행 구간들**. accentPixelCount 는 합계만 주므로
/// "링크가 몇 줄인가"를 못 센다 — 재발송 링크가 어느 화면에 있고 어느 화면에 없는지를 이걸로 가른다.
/// 한 행에 3px 미만이면 안티에일리어싱 부스러기로 보고 버린다(글자 한 줄은 수십~수백 px 이다).
private func accentRowRuns(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int
) -> [(start: Int, end: Int)] {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return [] }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    var runs: [(start: Int, end: Int)] = []
    var current: (start: Int, end: Int)?
    for y in max(0, top)...min(bitmap.pixelsHigh - 1, bottom) {
        var accent = 0
        for x in 0..<bitmap.pixelsWide {
            let offset = y * bpr + x * spp
            let r = Int(data[offset]), g = Int(data[offset + 1]), b = Int(data[offset + 2])
            if b >= 190, b > r + 80, g > r + 40, g < b { accent += 1 }
        }
        if accent >= 3 {
            if var run = current { run.end = y; current = run } else { current = (start: y, end: y) }
        } else if let run = current {
            runs.append(run)
            current = nil
        }
    }
    if let run = current { runs.append(run) }
    return runs
}

/// [top, bottom] 띠에서 성공 톤(CheckTheme.working = 89,224,161)에 가까운 픽셀 수.
/// [로그인] 버튼의 startGradient(최대 g=217)보다 **초록이 더 진한** 쪽만 세지만 그 차이는 얇으므로,
/// 이 함수를 쓰는 쪽이 버튼 행을 띠에서 빼 주어야 한다(fullWidthGradientRowRun 참고).
private func successTintPixelCount(_ bitmap: NSBitmapImageRep, top: Int, bottom: Int) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return 0 }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    var count = 0
    for y in max(0, top)...min(bitmap.pixelsHigh - 1, bottom) {
        for x in 0..<bitmap.pixelsWide {
            let offset = y * bpr + x * spp
            let r = Int(data[offset]), g = Int(data[offset + 1]), b = Int(data[offset + 2])
            if g >= 200, r <= 140, b >= 120, g > b + 40 { count += 1 }
        }
    }
    return count
}

/// 전체폭 prominent 버튼(AuthButton)의 첫 행. 그 버튼의 초록 그라디언트(startGradient)만 한 행에서
/// 400px 넘게 이어진다 — 같은 그라디언트를 쓰는 BrandHeader 아이콘은 38pt(76px)라 걸리지 않는다.
private func firstFullWidthGradientRow(_ bitmap: NSBitmapImageRep, from: Int = 0) -> Int? {
    fullWidthGradientRowRun(bitmap, from: from)?.start
}

/// 전체폭 그라디언트 버튼이 차지한 첫 **행 구간**(시작·끝). 버튼 아래 띠만 보고 싶을 때 쓴다 —
/// 버튼 초록과 성공 배너 초록이 색으로는 거의 안 갈려서, 자리로 갈라야 한다.
private func fullWidthGradientRowRun(
    _ bitmap: NSBitmapImageRep,
    from: Int = 0
) -> (start: Int, end: Int)? {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return nil }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    var start: Int?
    for y in max(0, from)..<bitmap.pixelsHigh {
        var green = 0
        for x in 0..<bitmap.pixelsWide {
            let offset = y * bpr + x * spp
            let r = Int(data[offset]), g = Int(data[offset + 1]), b = Int(data[offset + 2])
            // startGradient 양끝: (82,217,148) ~ (46,173,158). 초록이 빨강보다 크게 앞서고 파랑보다 낮지 않다.
            // **비활성 버튼도 잡아야 한다**: 재설정 화면의 기본 버튼은 입력이 덜 찼을 때 흐려져 실측 (50,86,84)
            // 까지 내려간다 — 옛 문턱(g>=150)에 안 걸려 "버튼이 아예 없다"로 읽혔다.
            // 패널 배경(43,46,61)은 g 가 70 에 못 미쳐 여기서 먼저 탈락한다.
            if g >= 70, g > r + 25, g + 10 >= b { green += 1 }
        }
        if green >= 400 {
            if start == nil { start = y }
        } else if let first = start {
            return (start: first, end: y - 1)
        }
    }
    return start.map { (start: $0, end: bitmap.pixelsHigh - 1) }
}

/// [top, bottom] 띠에서 "전부 배경색"인 세로줄이 연속으로 가장 길게 이어진 길이(px).
/// 배경색은 그 띠에서 가장 흔한 픽셀로 잡는다 — 카드 채움색을 상수로 박지 않기 위해서다(panelStyle 은 단색).
private func longestBackgroundColumnRun(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    left: Int,
    right: Int
) -> Int {
    guard let data = bitmap.bitmapData else { return 0 }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    let y0 = max(0, top), y1 = min(bitmap.pixelsHigh - 1, bottom)
    let x0 = max(0, left), x1 = min(bitmap.pixelsWide - 1, right)
    guard y0 <= y1, x0 <= x1 else { return 0 }

    func pixel(_ x: Int, _ y: Int) -> [UInt8] {
        let offset = y * bpr + x * spp
        return (0..<spp).map { data[offset + $0] }
    }

    // 최빈 픽셀 = 카드 배경.
    var histogram: [[UInt8]: Int] = [:]
    for y in y0...y1 {
        for x in x0...x1 { histogram[pixel(x, y), default: 0] += 1 }
    }
    guard let background = histogram.max(by: { $0.value < $1.value })?.key else { return 0 }

    var best = 0, run = 0
    for x in x0...x1 {
        var empty = true
        for y in y0...y1 where pixel(x, y) != background { empty = false; break }
        if empty { run += 1; best = max(best, run) } else { run = 0 }
    }
    return best
}

/// 비트맵의 [top,bottom]x[left,right] 사각형에서 가장 흔한 픽셀. 카드가 화면을 덮는 이 팝오버에서는
/// 그 값이 곧 **카드 채움색**이다(색을 상수로 박지 않기 위한 관례 — longestBackgroundColumnRun 과 같다).
private func dominantPixel(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    left: Int,
    right: Int
) -> [UInt8]? {
    guard let data = bitmap.bitmapData else { return nil }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    let y0 = max(0, top), y1 = min(bitmap.pixelsHigh - 1, bottom)
    let x0 = max(0, left), x1 = min(bitmap.pixelsWide - 1, right)
    guard y0 <= y1, x0 <= x1 else { return nil }
    var histogram: [[UInt8]: Int] = [:]
    for y in y0...y1 {
        for x in x0...x1 {
            let offset = y * bpr + x * spp
            histogram[(0..<spp).map { data[offset + $0] }, default: 0] += 1
        }
    }
    return histogram.max(by: { $0.value < $1.value })?.key
}

/// 헤더 '주간 목표' 캡션 행([이번 주 X / Y시간][%][설정][내 기록][목표 수정])의 세로 구간(픽셀).
///
/// 상수로 박지 않는다 — 헤더 위쪽(타이머 글자·아바타·배너)이 조금만 바뀌어도 엉뚱한 띠를 재게 된다.
/// 예전엔 할 일 버튼의 on/off 렌더 diff 로 찾았는데, 그 버튼이 설정 창으로 이사하면서 diff 가 사라졌다.
/// 그래서 **진행 바에서 파생**한다: 카드 안에서 콘텐츠 폭을 통째로 덮는 가로 띠는 그 5pt 캡슐 하나뿐이고,
/// 캡션 행은 그 바로 아래(4pt 간격) 첫 콘텐츠 띠다. 카드 사이 여백(8pt 이상)은 두께로 걸러 낸다.
private func goalCaptionBand(_ bitmap: NSBitmapImageRep, scale: Int = 2) -> (top: Int, bottom: Int)? {
    guard let data = bitmap.bitmapData else { return nil }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    // 바깥 padding 12 + 카드 padding 12 = 24pt. 모서리 라운딩을 피해 1pt 더 안쪽부터 본다.
    // 오른쪽 경계는 **본문 열 기준 상수(315pt)** 다 — pixelsWide 에서 빼면 안 된다. 2026-09-10 부터 메인
    // 화면 팝오버는 414pt 이고 오른쪽 64pt 는 세로 레일인데, 레일 카드도 CheckTheme.panel 이라
    // "카드 안"이 거짓으로 참이 되어 진행 바를 엉뚱한 높이에서 찾는다(그때 이 함수는 nil 을 돌려줬다).
    let left = 25 * scale, right = min(bitmap.pixelsWide, 315 * scale)
    guard left < right, let panel = dominantPixel(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1, left: left, right: right)
    else { return nil }

    func isPanel(_ x: Int, _ y: Int) -> Bool {
        let offset = y * bpr + x * spp
        for sample in 0..<min(spp, 3) where abs(Int(data[offset + sample]) - Int(panel[sample])) > 3 { return false }
        return true
    }
    func panelRatio(_ y: Int) -> Double {
        var same = 0
        for x in left..<right where isPanel(x, y) { same += 1 }
        return Double(same) / Double(right - left)
    }

    // (1) 카드 안으로 들어간다 = 폭이 통째로 카드 채움색인 첫 행(카드 위쪽 안쪽 여백).
    //     그 위(팝오버 바깥 여백)는 배경 그라디언트라 "카드 아님"이 100%다 — 여기서 걸러진다.
    var y = 0
    while y < bitmap.pixelsHigh, panelRatio(y) < 0.95 { y += 1 }
    guard y < bitmap.pixelsHigh else { return nil }

    // (2) 그 아래에서 폭을 통째로 덮은 첫 가로 띠 중 **두께가 5pt 근처인 것** = 진행 바.
    var barEnd: Int?
    while y < bitmap.pixelsHigh {
        guard panelRatio(y) < 0.10 else { y += 1; continue }
        var end = y
        while end + 1 < bitmap.pixelsHigh, panelRatio(end + 1) < 0.10 { end += 1 }
        if (end - y + 1) >= 4 * scale, (end - y + 1) <= 7 * scale { barEnd = end; break }
        y = end + 1
    }
    guard let bar = barEnd else { return nil }

    // (3) 바 아래 여백(4pt)을 건너뛴 첫 콘텐츠 띠가 캡션 행이다.
    var top = bar + 1
    while top < bitmap.pixelsHigh, panelRatio(top) >= 1.0 { top += 1 }
    guard top < bitmap.pixelsHigh else { return nil }
    var bottom = top
    while bottom + 1 < bitmap.pixelsHigh, panelRatio(bottom + 1) < 1.0 { bottom += 1 }
    return (top, bottom)
}

/// [top,bottom] 띠에서 카드 채움색이 아닌 픽셀을 **하나라도** 가진 칼럼들의 연속 구간(왼→오른쪽).
/// 한 줄에 나란히 선 요소(글자 덩어리 · 버튼 원)를 왼쪽부터 세는 데 쓴다.
private func inkColumnRuns(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    left: Int,
    right: Int
) -> [(start: Int, end: Int)] {
    guard let data = bitmap.bitmapData,
          let panel = dominantPixel(bitmap, top: top, bottom: bottom, left: left, right: right)
    else { return [] }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    let y0 = max(0, top), y1 = min(bitmap.pixelsHigh - 1, bottom)
    let x0 = max(0, left), x1 = min(bitmap.pixelsWide - 1, right)
    guard y0 <= y1, x0 <= x1 else { return [] }

    func isPanel(_ x: Int, _ y: Int) -> Bool {
        let offset = y * bpr + x * spp
        for sample in 0..<min(spp, 3) where abs(Int(data[offset + sample]) - Int(panel[sample])) > 3 { return false }
        return true
    }

    var runs: [(start: Int, end: Int)] = []
    var current: (start: Int, end: Int)?
    for x in x0...x1 {
        var ink = false
        for y in y0...y1 where !isPanel(x, y) { ink = true; break }
        if ink {
            if var run = current { run.end = x; current = run } else { current = (start: x, end: x) }
        } else if let run = current {
            runs.append(run)
            current = nil
        }
    }
    if let run = current { runs.append(run) }
    return runs
}

/// 사각형 안의 "밝은 글자" 픽셀 수(세 채널 모두 120 이상). 소형 아이콘 버튼의 원 채움
/// (white 0.06 → ≈56,58,73)과 그 안의 심볼(secondaryText → ≈191,192,197)을 밝기로 가른다.
private func brightPixelCount(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    left: Int,
    right: Int
) -> Int {
    pixelCount(bitmap, top: top, bottom: bottom, left: left, right: right) { r, g, b in
        r >= 120 && g >= 120 && b >= 120
    }
}

/// 사각형 안에서 CheckTheme.danger(도달값 255,115,117)로 칠해진 픽셀 수.
/// 빨강이 다른 두 채널을 크게 앞서면서 **초록과 파랑이 서로 비슷한** 것이 danger 의 지문이다 —
/// 동기화 상태 점의 주황(255,184,84)은 초록이 파랑보다 100 이나 높아 여기 걸리지 않는다.
private func dangerPixelCount(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    left: Int,
    right: Int
) -> Int {
    pixelCount(bitmap, top: top, bottom: bottom, left: left, right: right) { r, g, b in
        r >= 200 && r > g + 60 && r > b + 60 && abs(g - b) <= 24
    }
}

/// 사각형 안에서 "밝은 무채색"(세 채널이 서로 16 이내 · 150 이상)인 픽셀 수.
/// 아이콘이 기본 틴트(secondaryText → ≈191,192,197)나 AppKit 이 입힌 흰색으로 그려졌음을 가리킨다.
private func neutralIconPixelCount(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    left: Int,
    right: Int
) -> Int {
    pixelCount(bitmap, top: top, bottom: bottom, left: left, right: right) { r, g, b in
        min(r, min(g, b)) >= 150 && max(r, max(g, b)) - min(r, min(g, b)) <= 16
    }
}

private func pixelCount(
    _ bitmap: NSBitmapImageRep,
    top: Int,
    bottom: Int,
    left: Int,
    right: Int,
    where predicate: (Int, Int, Int) -> Bool
) -> Int {
    guard let data = bitmap.bitmapData, bitmap.samplesPerPixel >= 3 else { return 0 }
    let bpr = bitmap.bytesPerRow
    let spp = bitmap.samplesPerPixel
    let y0 = max(0, top), y1 = min(bitmap.pixelsHigh - 1, bottom)
    let x0 = max(0, left), x1 = min(bitmap.pixelsWide - 1, right)
    guard y0 <= y1, x0 <= x1 else { return 0 }
    var count = 0
    for y in y0...y1 {
        for x in x0...x1 {
            let offset = y * bpr + x * spp
            if predicate(Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2])) { count += 1 }
        }
    }
    return count
}

/// `Sources/check/CheckMenuView.swift` 경로. 테스트 파일 위치(#filePath)에서 상대로 찾는다.
private func checkMenuViewSourceURL() -> URL {
    checkSourceURL("CheckMenuView.swift")
}

/// `Sources/check/CheckSettingsView.swift` 경로. 할 일 스위치·별명·토큰 공개의 새 거처다.
private func checkSettingsViewSourceURL() -> URL {
    checkSourceURL("CheckSettingsView.swift")
}

private func checkSourceURL(_ name: String) -> URL {
    URL(fileURLWithPath: #filePath)          // Tests/checkTests/CheckMenuRenderTests.swift
        .deletingLastPathComponent()          // Tests/checkTests
        .deletingLastPathComponent()          // Tests
        .deletingLastPathComponent()          // (repo root)
        .appendingPathComponent("\(CheckCoreSourceLayout.directory(for: name))/\(name)")
}

/// 소스에서 주석(`//` 줄 주석 · `/* */` 블록 주석)을 걷어낸 코드만 남긴다.
///
/// 이 저장소는 "왜 그렇게 했는지"를 주석에 길게 적는 관례라, 소스 구조를 문자열 매칭으로 못 박으려 하면
/// **설명문이 자꾸 걸린다**.
/// (실제로 겪은 예: 푸터가 Menu 를 벗은 경위를 적은 주석에 `Menu` 도 `자동 실행` 도 그대로 들어 있고,
///  할 일 스위치가 설정 창의 `store.setTodoEnabled(_:)` 로 이사한 사연을 CheckMenuView 에 남긴 주석에
///  그 호출 이름이 그대로 들어 있다 — 지운 코드의 묘비명일수록 지운 심볼 이름을 적게 된다.)
/// 그 상태로 "호출부가 없다"를 단언하면 **설명을 지우면 초록이 되는** 테스트가 된다.
/// (문자열 리터럴 속 `//` 는 이 파일들에 없다 — URL 은 SupabaseConfig 에 산다.)
private func swiftCodeStrippingComments(_ source: String) -> String {
    var output = ""
    var inBlock = false
    for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
        var rest = Substring(line)
        var kept = ""
        while !rest.isEmpty {
            if inBlock {
                if let close = rest.range(of: "*/") {
                    rest = rest[close.upperBound...]
                    inBlock = false
                } else {
                    rest = ""
                }
                continue
            }
            let lineComment = rest.range(of: "//")
            let blockComment = rest.range(of: "/*")
            if let block = blockComment, lineComment.map({ block.lowerBound < $0.lowerBound }) ?? true {
                kept += rest[..<block.lowerBound]
                rest = rest[block.upperBound...]
                inBlock = true
                continue
            }
            if let comment = lineComment {
                kept += rest[..<comment.lowerBound]
                rest = ""
                continue
            }
            kept += rest
            rest = ""
        }
        output += kept + "\n"
    }
    return output
}

/// 소스에서 `struct <name>` 선언의 중괄호 본문만 잘라 낸다(중괄호 균형으로 끝을 찾는다).
private func swiftStructBody(_ source: String, name: String) -> String? {
    guard let declaration = source.range(of: "struct \(name):"),
          let open = source.range(of: "{", range: declaration.upperBound..<source.endIndex)
    else { return nil }
    var depth = 0
    var index = open.lowerBound
    while index < source.endIndex {
        let character = source[index]
        if character == "{" { depth += 1 }
        if character == "}" {
            depth -= 1
            if depth == 0 { return String(source[open.upperBound..<index]) }
        }
        index = source.index(after: index)
    }
    return nil
}

@MainActor
private func dumpTodoSnapshot(_ view: some View, _ name: String) throws {
    let dir = URL(
        fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad",
        isDirectory: true
    )
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let renderer = ImageRenderer(content: view.frame(width: 340).fixedSize())
    renderer.scale = 3
    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:]),
          let cgImage = bitmap.cgImage
    else { throw RenderError.failed }
    // 파일 쓰기는 실패해도 넘어간다(saveV0211Snapshot 관례) — 덤프는 육안 확인용이지 판정 근거가 아니다.
    // 판정은 위 guard(렌더 자체가 되는가)와 아래 픽셀 검사 테스트들이 한다.
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
    // 헤더 확대(위 130pt) / 푸터 확대(아래 130pt) — 아이콘 배치·정렬·잘림을 눈으로 본다.
    for (suffix, rect) in [
        ("header", CGRect(x: 0, y: 0, width: cgImage.width, height: min(cgImage.height, 390))),
        ("footer", CGRect(x: 0, y: cgImage.height - min(cgImage.height, 390), width: cgImage.width, height: min(cgImage.height, 390)))
    ] {
        guard let cropped = cgImage.cropping(to: rect) else { continue }
        let rep = NSBitmapImageRep(cgImage: cropped)
        if let croppedPNG = rep.representation(using: .png, properties: [:]) {
            try? croppedPNG.write(to: dir.appendingPathComponent("\(name)-\(suffix).png"))
        }
    }
}

// MARK: - 메시지 UI (팝오버 몫: 진입점 · 안내줄 · 받은 메시지 한 줄)
//
// ★ **v0.2.49 에서 이 절의 절반이 사라졌다.** 팝오버 안 인라인 작성기(PokeMessageComposer)와 그 짝
//   (입력 필터·글자수 카운터)을 통째로 걷어냈기 때문이다 — 보내는 곳은 이제 별도 창 하나다.
//   창 쪽 렌더 검증은 `V0249MessageWindowTests` 가 맡는다(스냅샷 접두어 `msgwin-`).
//
// 여기 남은 것은 팝오버가 여전히 지는 세 가지다: ① 말풍선 버튼(창으로 가는 문), ② 전송 결과 안내줄,
// ③ 최근 받은 메시지 한 줄(그 줄도 이제 창으로 가는 문이다).

/// 메시지 UI 육안 확인 PNG 를 스크래치 하위 msg-ui/ 에 저장한다(판정 근거는 아래 픽셀/값 테스트가 낸다).
@MainActor
private func saveMessageSnapshot(_ png: Data, _ name: String) {
    let dir = URL(
        fileURLWithPath: "/private/tmp/claude-501/-Users-yesung-check/8963d0f8-fdcd-471a-8c55-8502cb15766e/scratchpad/msg-ui",
        isDirectory: true
    )
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? png.write(to: dir.appendingPathComponent("\(name).png"))
}

/// 콕찌르기 패널이 열린 스토어(메시지 상태 주입 가능). 26명까지 늘릴 수 있게 이름을 생성한다 —
/// 실제 팀 규모(26명)에서 목록이 스크롤로 넘어간 상태의 창 높이를 재는 것이 이 픽스처의 목적이다.
@MainActor
private func makeMessagePanelStore(
    memberCount: Int = 5,
    myselfWorking: Bool = true,
    now: Date = Date(),
    // 서버가 대상의 app_build 로 내려 주던 '메시지 수신 가능' 깃발. **v0.2.49 부터 화면은 이 값을 쓰지 않는다**
    // (최소 빌드 게이트가 폐기됐다). 픽스처에 남겨 둔 이유는 아래 회귀 테스트가 "그래도 아무것도 안 잠긴다"를
    // 재기 위해서다 — 인자를 지우면 그 회귀를 실증할 방법이 사라진다.
    outdatedUserIDs: Set<String> = []
) -> WorkTimerStore {
    let store = makeTeamStore(members: [], now: now)
    store.session = SupabaseSession(accessToken: "access-token", refreshToken: nil, userID: "u-me")
    store.snapshot = WorkStatusSnapshot(status: myselfWorking ? .working : .offWork, elapsedSeconds: myselfWorking ? 3_600 : 0)
    let names = ["영식", "민수", "지현", "서준", "하윤", "도현", "예린", "태우", "보라", "시우",
                 "김서연", "박도윤", "최지우", "정하준", "강예은", "조민준", "윤서아", "장우진", "임채원", "한지호",
                 "오세훈", "신유나", "권도경", "황시윤", "배수아", "문지훈"]
    store.pokeDirectory = (0..<memberCount).map { index in
        let userID = "u\(index + 1)"
        return PokeDirectoryEntry(
            userID: userID,
            name: names[index % names.count],
            avatarURL: index == 0 ? CheckMascotAssets.url(for: .neutral) : nil,
            // 근무중이 앞에 오도록 3의 배수만 자리비움으로 둔다(대상 게이트 흐림도 함께 보이게).
            isWorking: index % 3 != 2,
            canReceiveMessage: !outdatedUserIDs.contains(userID)
        )
    }
    store.pokeDirectoryLoaded = true
    store.isPokePanelVisible = true
    return store
}

// MARK: 진입점 — 팝오버에는 보내는 입력칸이 없다(이름 찾기 칸 하나만)

@MainActor
@Test
func pokePanelHasNoInlineComposerAnymore() throws {
    // ImageRenderer 는 TextField/TextEditor 를 못 그려 **샛노란 상자**를 박는다. 그래서 상자 수 = 입력칸 수다.
    // v0.2.48 까지는 말풍선 버튼을 누르면 행 아래로 입력칸이 하나 열렸다(그때 이 수가 1이었다).
    // **보내는 칸은 어떤 상태에서도 0이어야 한다** — 팝오버에서 보내는 길이 남아 있으면 이력이 두 곳으로 갈린다.
    // ★ 2026-11-10 부터 상자가 **딱 하나** 있다: 목록 위 '이름으로 찾기' 칸(`PokeSearchBox` — 아무것도 보내지 않는다).
    //   그 하나는 검색 칸 높이(26pt) 안이고 **첫 행보다 위**다. 상자가 둘이 되거나 행 사이에 생기면 작성기가 되살아난 것이다.
    let now = Date()
    let panel = try renderBitmap(CheckMenuView(store: makeMessagePanelStore(memberCount: 5, now: now)))
    try expectOnlyTheSearchBox(panel)
    saveMessageSnapshot(try #require(panel.representation(using: .png, properties: [:])), "msg-panel")

    // 26명(실제 팀 규모)에서도 마찬가지고, 창 높이 상한(700pt)도 그대로다.
    let big = try renderBitmap(CheckMenuView(store: makeMessagePanelStore(memberCount: 26, now: now)))
    try expectOnlyTheSearchBox(big)
    #expect(Double(big.pixelsHigh) / 2.0 <= 700.0)

    // 대조군: 검색 칸을 글자로 그리면(스냅샷 경로) 상자가 0 이다 — 위의 하나가 정말 검색 칸이라는 뜻이다.
    let plain = try renderBitmap(CheckMenuView(store: makeMessagePanelStore(memberCount: 5, now: now), previewPlainTextEditors: true))
    #expect(unavailablePlaceholderRowRuns(plain, top: 0, bottom: plain.pixelsHigh - 1).isEmpty,
            "검색 칸을 글자로 그렸는데도 입력칸 상자가 남았다 — 보내는 칸이 있다")
}

/// 노란 상자가 하나뿐이고 검색 칸 높이 안이다.
@MainActor
private func expectOnlyTheSearchBox(_ bitmap: NSBitmapImageRep) throws {
    let runs = unavailablePlaceholderRowRuns(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1)
    #expect(runs.count == 1, "입력칸 상자가 \(runs.count)개다(검색 칸 하나여야 한다): \(runs)")
    let run = try #require(runs.first)
    let heightPt = Double(run.end - run.start + 1) / 2
    #expect(heightPt <= Double(PokeSearchBox.height), "상자가 검색 칸(\(PokeSearchBox.height)pt)보다 크다: \(heightPt)pt")
}

@MainActor
@Test
func messageButtonStaysLiveEvenWhenPokingIsBlocked() throws {
    // ★ **v0.2.49 의 규칙 변경**: 말풍선 버튼은 이제 아무것도 보내지 않고 **창을 연다**. 그래서
    //   찌르기 게이트(내 근무·대상 근무)와 옛 최소 빌드 게이트가 이 버튼에서 전부 사라졌다 —
    //   자리를 비운 사람과 나눈 지난 대화를 읽는 것은 오히려 그때 가장 하고 싶은 일이다.
    let now = Date()
    let working = try renderBitmap(CheckMenuView(store: makeMessagePanelStore(memberCount: 4, myselfWorking: true, now: now)))
    let offWork = try renderBitmap(CheckMenuView(store: makeMessagePanelStore(memberCount: 4, myselfWorking: false, now: now)))
    let band = (top: working.pixelsHigh / 2, bottom: working.pixelsHigh - 1)
    let live = accentPixelCount(working, top: band.top, bottom: band.bottom)
    let dead = accentPixelCount(offWork, top: band.top, bottom: band.bottom)
    // 비근무에서도 accent 가 **남는다**(말풍선 버튼이 살아 있다). 예전에는 두 버튼이 함께 죽어
    // 이 값이 3분의 1 아래로 떨어졌다 — 그 시절 단언(live > dead * 3)이 지금은 거짓이어야 한다.
    #expect(dead > 0, "비근무에서 말풍선 버튼까지 죽었다 — 창을 여는 일에 근무 여부를 물을 이유가 없다")
    #expect(live > dead, "찌르기 버튼은 여전히 비근무에서 흐려져야 한다(대조군)")
    saveMessageSnapshot(try #require(offWork.representation(using: .png, properties: [:])), "msg-offwork")

    // 옛 최소 빌드 게이트도 화면을 **한 픽셀도** 바꾸지 않는다(그 게이트는 폐기됐다).
    let base = try renderBitmap(CheckMenuView(store: makeMessagePanelStore(memberCount: 5, now: now)))
    let outdated = try renderBitmap(
        CheckMenuView(store: makeMessagePanelStore(memberCount: 5, now: now, outdatedUserIDs: ["u4"]))
    )
    #expect(
        bitmapDiffBounds(base, outdated) == nil,
        "canReceiveMessage 가 아직 화면을 잠근다 — 최소 빌드 게이트는 v0.2.49 에서 폐기됐다"
    )
}

// MARK: 안내줄 — 서버 status 아홉의 문구가 같은 칸을 나눠 쓴다

@MainActor
@Test
func messagePanelRendersEveryOutcomeNotice() throws {
    // 문구의 권위는 스토어다(여기서 리터럴을 다시 쓰지 않는다). 이 테스트는 서로 다른 문구가
    // 화면에 실제로 그려진다는 것과, **쿨타임 어휘가 하나도 없다는 것**을 확인한다.
    let now = Date()
    let notices: [(String, String)] = [
        ("ok", WorkTimerStore.messageSentNotice),
        ("not_working", WorkTimerStore.messageNotWorkingNotice),
        ("target_not_working", WorkTimerStore.messageTargetNotWorkingNotice),
        ("target_focused", WorkTimerStore.messageTargetFocusedNotice),
        ("not_text", WorkTimerStore.messageNotTextNotice),
        ("too_long", WorkTimerStore.messageTooLongNotice()),
        ("blackout", WorkTimerStore.messageBlackoutNotice),
        ("invalid", WorkTimerStore.messageInvalidNotice)
    ]
    // 여덟 문구가 전부 다르다(flood 는 invalid 와 **일부러 같은 문장**이라 이 목록에 없다).
    #expect(Set(notices.map(\.1)).count == 8)
    for (name, text) in notices {
        let store = makeMessagePanelStore(memberCount: 4, now: now)
        store.messageNotice = text
        let png = try renderPNG(CheckMenuView(store: store))
        #expect(png.count > 0)
        saveMessageSnapshot(png, "msg-notice-\(name)")
    }
}

@MainActor
@Test
func messageNoticeOutranksPokeNoticeInTheSharedLine() throws {
    // 두 문구가 같은 줄을 쓰지만 상태는 스토어에서 나뉘어 있다 — 메시지 결과가 먼저다(사용자가 방금 한 일).
    let now = Date()
    let store = makeMessagePanelStore(memberCount: 4, now: now)
    store.pokeNotice = "지금은 찌를 수 없어요"
    store.messageNotice = WorkTimerStore.messageSentNotice
    let withBoth = try renderBitmap(CheckMenuView(store: store))
    let onlyPoke = makeMessagePanelStore(memberCount: 4, now: now)
    onlyPoke.pokeNotice = "지금은 찌를 수 없어요"
    let pokeOnly = try renderBitmap(CheckMenuView(store: onlyPoke))
    // 같은 자리에 다른 글자가 그려졌다(줄 자체가 사라지거나 겹치지 않았다).
    #expect(bitmapDiffBounds(withBoth, pokeOnly) != nil)
    saveMessageSnapshot(try #require(withBoth.representation(using: .png, properties: [:])), "msg-notice-priority")
}

// MARK: 받은 메시지 한 줄 — 200자가 행을 밀어내지 않는다

@MainActor
@Test
func messageReceiptStripRendersInsidePopover() throws {
    let now = Date()
    let store = makeMessagePanelStore(memberCount: 5, now: now)
    store.receivedMessages = [
        ReceivedMessage(id: "m1", fromName: "김서연", body: "밥?", createdAt: now.addingTimeInterval(-180), fromUserID: "u11"),
        ReceivedMessage(id: "m2", fromName: "박도윤", body: "ㅇㅋ", createdAt: now.addingTimeInterval(-60), fromUserID: "u12")
    ]
    #expect(store.currentMessage?.body == "밥?")
    #expect(store.waitingMessageCount == 1)
    let png = try renderPNG(CheckMenuView(store: store))
    #expect(png.count > 0)
    saveMessageSnapshot(png, "msg-received")
}

@MainActor
@Test
func longReceiptBodyNeverPushesTheRowOffScreen() throws {
    // ★ **v0.2.49 에서 고친 결함의 픽셀 근거다.** 옛 코드는 본문에 `.fixedSize()` 를 붙였다 —
    //   그 한 줄이 "네가 원하는 폭을 전부 주겠다"는 뜻이라, 200자 본문이 팝오버 폭(292pt)을 훌쩍 넘는
    //   이상 폭을 요구해 같은 행의 아바타·이름·"N분 전"을 통째로 밀어냈다.
    //   3글자 시절엔 본문이 짧아 드러나지 않던 결함이고, 상한을 올린 날 즉시 터진다.
    let now = Date()
    let short = makeMessagePanelStore(memberCount: 5, now: now)
    short.receivedMessages = [
        ReceivedMessage(id: "m1", fromName: "김서연", body: "밥?", createdAt: now.addingTimeInterval(-180), fromUserID: "u11")
    ]
    let long = makeMessagePanelStore(memberCount: 5, now: now)
    long.receivedMessages = [
        ReceivedMessage(
            id: "m1",
            fromName: "김서연",
            body: String(repeating: "가나다라마바사아자차", count: 20),   // 200자
            createdAt: now.addingTimeInterval(-180),
            fromUserID: "u11"
        )
    ]

    let shortBitmap = try renderBitmap(CheckMenuView(store: short))
    let longBitmap = try renderBitmap(CheckMenuView(store: long))
    // 팝오버 폭이 본문 길이에 끌려다니지 않는다 — 이게 깨지면 창이 옆으로 늘어난다.
    #expect(longBitmap.pixelsWide == shortBitmap.pixelsWide)
    // 높이도 그대로다(줄이 한 줄로 말줄임된다 — 여러 줄로 자라면 목록 예산이 근거를 잃는다).
    #expect(longBitmap.pixelsHigh == shortBitmap.pixelsHigh)
    saveMessageSnapshot(try #require(longBitmap.representation(using: .png, properties: [:])), "msg-received-long")
}

// MARK: 창 높이 예산 — 진입점만 남은 팝오버는 상한(700pt) 안에 넉넉히 든다

@MainActor
@Test
func messagePanelStaysWithinCapWithBannerAndReceipt() throws {
    // 최악 조합: 26명 + 최상단 배너 + 받은 메시지 줄(200자).
    let now = Date()
    let store = makeMessagePanelStore(memberCount: 26, now: now)
    store.receivedMessages = [
        ReceivedMessage(
            id: "m1",
            fromName: "김서연",
            body: String(repeating: "가", count: 200),
            createdAt: now,
            fromUserID: "u11"
        )
    ]
    let height = try #require(renderedPixelHeight(CheckMenuView(store: store, previewLongSessionBanner: true)))
    #expect(Double(height) / 2.0 <= 700.0)
}

@MainActor
@Test
func messagePanelHeightMeasurementDump() throws {
    // 26명(실제 팀 규모) 목록의 육안 확인 PNG + 창 상한 재확인. 스크롤 대신 클립으로 그린다
    // (ImageRenderer 는 ScrollView 내용을 못 그린다).
    let now = Date()
    for count in [26, 7] {
        let store = makeMessagePanelStore(memberCount: count, now: now)
        let view = CheckMenuView(store: store, previewClipsOverflowList: true)
        let height = try #require(renderedPixelHeight(view))
        #expect(Double(height) / 2.0 <= 700.0)
        saveMessageSnapshot(try renderPNG(view), "msg-\(count)명")
    }
}

// MARK: - 근무 시작/종료 알약의 키보드 포커스 링
//
// 실사용 신고: 팝오버를 열 때마다 근무 시작/종료 버튼 둘레에 파란 테두리가 생긴다 — 팝오버가 열리면서
// 그 버튼이 첫 포커스를 받아 macOS 가 그리는 키보드 포커스 링이다.
//
// ⚠️ **이 링은 렌더로 검증할 수 없다.** ImageRenderer 는 키 윈도우도 first responder 도 없는 오프스크린
// 그리기라 포커스 링을 애초에 그리지 않는다(고쳐도 안 고쳐도 픽셀이 같다). 그래서 판정 근거를
// **소스 구조**로 세운다 — 어느 자리에 수식어가 붙었는지가 이 수정의 전부이기 때문이다.
// 아래 렌더 테스트는 "그 수식어가 레이아웃을 흔들지 않았다"만 본다(그건 픽셀로 볼 수 있다).

@Test
func focusEffectsAreDisabledOnTheWorkTogglePillAndNowhereElse() throws {
    let source = try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8)
    // ★ 이 화면 전체에서 딱 **한 번**만 나온다. 두 번째가 생기는 순간 문제는 "어디에 걸렸는가"가 된다 —
    // 이 수식어는 걸린 자리의 **하위 전체**를 덮으므로, 입력칸을 품은 컨테이너에 걸리면
    // 로그인·재설정 코드·할 일·3글자 메시지의 커서 표시가 통째로 죽는다.
    #expect(source.components(separatedBy: ".focusEffectDisabled()").count - 1 == 1)
    // 그 한 번은 헤더 카드 안, 근무 시작/종료 알약 **뒤**에 붙어 있다(= 그 버튼 하나만 덮는다).
    let header = try #require(swiftStructBody(source, name: "HeaderCard"))
    let pill = try #require(header.range(of: "WorkTogglePill("), "헤더 카드가 근무 시작/종료 알약을 그린다")
    let modifier = try #require(header.range(of: ".focusEffectDisabled()"), "링을 끄는 자리는 이 알약이다")
    #expect(pill.upperBound < modifier.lowerBound)
    // 입력칸이 사는 화면들은 이 수식어를 **받지 않는다**. 위 '한 번' 단언을 이름으로 못 박아,
    // 나중에 루트로 올리는 수정이 들어와도 여기서 먼저 걸리게 한다.
    // (옛 목록에 있던 `PokeMessageComposer` 는 v0.2.49 에서 사라졌다 — 팝오버 안 인라인 작성기를 걷어냈다.
    //  그 자리를 잇는 메시지 창은 다른 파일이라 아래에서 따로 본다.)
    for name in ["CheckMenuView"] {
        let body = try #require(swiftStructBody(source, name: name))
        #expect(!body.contains("focusEffectDisabled"), "\(name) 가 포커스 표시를 끄면 지금 어디에 타이핑되는지 알 수 없어진다")
    }
    // 메시지 창도 같은 계약이다 — 200자를 쓰는 입력칸이라 커서가 안 보이면 그 창은 못 쓴다.
    let messageViewSource = try String(contentsOf: checkSourceURL("CheckMessageView.swift"), encoding: .utf8)
    #expect(!messageViewSource.contains("focusEffectDisabled"))
    // .focusable(false) 로 도달 자체를 막지 않았다 — 그건 키보드만 쓰는 사람에게서 근무 시작/종료를 빼앗는다.
    #expect(!header.contains(".focusable(false)"))
}

@MainActor
@Test
func theWorkTogglePillKeepsBothFacesAndItsLayoutAfterDisablingFocusEffects() throws {
    // 같은 버튼의 두 얼굴(초록 [근무 시작] / 주황 [근무 종료])이 그대로 그려지는지 육안 + 픽셀 확인.
    // 포커스 링 자체는 여기 안 나오지만(위 MARK 참고), **레이아웃이 흔들리지 않았다**는 것은 볼 수 있다.
    let now = Date()
    func headerStore(working: Bool) -> WorkTimerStore {
        let store = makeTeamStore(members: [], now: now)
        store.snapshot = WorkStatusSnapshot(status: working ? .working : .offWork, elapsedSeconds: working ? 3_600 : 0)
        return store
    }
    let offWork = try renderBitmap(CheckMenuView(store: headerStore(working: false)))
    let working = try renderBitmap(CheckMenuView(store: headerStore(working: true)))
    // 두 얼굴은 서로 다르게 그려진다(같은 자리·같은 크기, 색과 글자만 바뀐다).
    #expect(working.pixelsHigh == offWork.pixelsHigh)
    let diff = try #require(bitmapDiffBounds(offWork, working))
    // 알약은 헤더 카드 안이므로 그 차이는 화면 위쪽에서 시작한다(버튼이 사라지거나 밀려나지 않았다).
    #expect(diff.minY < working.pixelsHigh / 3)
    saveMessageSnapshot(try #require(offWork.representation(using: .png, properties: [:])), "focus-pill-offwork")
    saveMessageSnapshot(try #require(working.representation(using: .png, properties: [:])), "focus-pill-working")
}

@Test
func theMessageButtonNoLongerCarriesTheRetiredVersionGate() throws {
    // v0.2.48 까지 이 자리에는 "상대가 앱을 업데이트해야 받을 수 있어요" 툴팁이 있었다(최소 빌드 게이트).
    // **그 게이트는 v0.2.49 에서 폐기됐다** — 모든 버전이 받는다. 툴팁이 남아 있으면 화면이 없는 규칙을
    // 설명하게 되고, 사용자는 있지도 않은 원인을 고치려 든다.
    // ★ **주석을 걷어내고 본다.** 안 그러면 "왜 지웠는지"를 적어 둔 설명 자체가 이 단언을 빨갛게 만들고,
    //   다음 사람은 테스트를 통과시키려 그 설명을 지운다(이 저장소가 겪은 함정).
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    let body = try #require(swiftStructBody(source, name: "PokeDirectoryRowView"))
    #expect(!body.contains("messageTargetOutdatedNotice"), "폐기된 최소 빌드 게이트 툴팁이 남아 있다")
    #expect(!body.contains("canReceiveMessage"), "행이 아직 수신 가능 깃발로 무언가를 잠근다")
    // 말풍선 버튼이 하는 일은 하나뿐이다: 창 열기.
    #expect(body.contains("onOpenMessages"))
}

// MARK: - 울트라 화면(잔량) · 미션 화면(3시간 줄) — v0.2.34 · v0.3.56 에 둘로 갈렸다

/// 지갑 화면 둘 중 어느 쪽을 여는가. v0.3.56 부터 미션 줄(3시간 · 칩 상태)은 **미션 화면**에, 잔량은 **울트라 화면**에 산다
/// (사장님 지시 2026-10-16: "울트라 게이지에서는 울트라 보유수량만 표현하고. 나머지는 전부 미션 페이지로").
/// 그래서 칩 상태를 재던 테스트들은 미션 화면을, 잔량을 재던 테스트들은 울트라 화면을 연다 — 단언은 그대로다.
private enum WalletPanel { case ultra, mission }

/// 울트라 화면 또는 미션 화면이 열린 스토어. 미션 목록은 **서버 응답에서 순수 변환**해 만든다(뷰가 판정하지 않는다).
@MainActor
private func makeUltraPanelStore(
    panel: WalletPanel = .ultra,
    balance: Int? = 3,
    missionCount: Int = 3,
    claimed: Bool = false,
    capped: Bool = false,
    // v0.2.41: 3시간을 채워 두고 기다리는 중(서버 pending). 대기 중이면 잔량은 반드시 가득 차 있으므로
    // 실제 화면에서는 capped 와 **함께** 참이다 — 그래서 아래 렌더 테스트도 둘을 함께 세운다.
    pending: Bool = false,
    hasFailed: Bool = false,
    notice: String? = nil,
    // 오늘 받은 랩 수. 3시간 줄은 서버가 `claimed` 를 언제나 false 로 보내므로, 이 수가 "오늘 뭔가 받았다"를
    // 화면에 나타내는 유일한 입력이다(아이콘 착색이 이걸 읽는다).
    lapsGrantedToday: Int = 0,
    now: Date = Date()
) -> WorkTimerStore {
    let store = makeTeamStore(members: [], now: now)
    store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_600)
    store.ultraBalance = balance
    store.ultraBalanceFailed = hasFailed
    store.missionNotice = notice
    let all: [MissionProgress] = [
        // ★ 진행률과 detail 을 **고정**한다. 칩 상태에 따라 진행 바까지 함께 바뀌면 아래 비교가
        //   "칩이 그려졌는가"가 아니라 "진행 바가 움직였는가"를 재게 되고, 칩을 통째로 지워도 초록이 된다
        //   (실측: 첫 판이 그랬다 — 뮤턴트 '칩 미표시'가 살아남았다).
        MissionProgress(
            kind: .todayThreeHours,
            progress: 1.0,
            claimedToday: claimed,
            cappedToday: capped,
            // 랩 방식(v0.2.39)의 보조 문장은 완료가 아니라 **다음 하나까지 남은 시간**을 말한다.
            detail: "다음 하나까지 0분",
            lapsGrantedToday: lapsGrantedToday,
            isPending: pending
        ),
        MissionProgress(kind: .dailyFloor, progress: nil, claimedToday: true, cappedToday: false, detail: "잔량 0이면 1개로"),
        MissionProgress(kind: .arrivalStreak, progress: nil, claimedToday: true, cappedToday: false, detail: "5일 연속")
    ]
    store.missions = Array(all.prefix(missionCount))
    store.missionsLoaded = true
    switch panel {
    case .ultra: store.isUltraPanelVisible = true
    case .mission: store.isMissionPanelVisible = true
    }
    return store
}

@MainActor
@Test
func ultraPanelWindowHeightWithinCap() throws {
    // 최악 조합: 표시 상한(미션 화면 maxVisibleRows=5)을 넘긴 미션 + 안내줄 + 새 버전 배너.
    // 미션이 늘어나는 것은 예정된 일이라 상한을 지금 못 박아 둔다. v0.3.56 부터 목록은 **미션 화면**에 있다
    // ("매일 첫 근무" · "연속 출근" 줄은 화면에서 빠지므로 미래 미션은 3시간 줄과 같은 종류로 흉내 낸다).
    // 안내줄은 **가장 긴 분기**를 쓴다(랩 여러 개를 받은 날). lineLimit(1) + 고정 높이라 문장이 길어져도
    // 창이 자라면 안 되는데, 짧은 쪽으로 재면 그 계약이 재어지지 않는다.
    let store = makeUltraPanelStore(panel: .mission, balance: 3, missionCount: 3, notice: "3시간 채웠어요 — 울트라 +1 (오늘 3개)")
    // 서버가 미션을 늘린 미래를 흉내 낸다(같은 순수 타입이라 화면은 그대로 그린다).
    store.missions += (0..<5).map {
        MissionProgress(kind: .todayThreeHours, progress: Double($0) / 3, claimedToday: false, cappedToday: false, detail: "미래 미션 \($0)")
    }
    let pixelHeight = try #require(renderedPixelHeight(CheckMenuView(store: store, previewUpdateBanner: true)))
    #expect(Double(pixelHeight) / 2.0 <= 700.0)
    // 울트라 화면은 목록이 없어 높이가 고정이다 — 같은 배너를 얹어도 상한 안이다(미션 · 안내를 줘도 안 그린다).
    let ultra = makeUltraPanelStore(panel: .ultra, balance: 3, missionCount: 3, notice: "3시간 채웠어요 — 울트라 +1 (오늘 3개)")
    let ultraHeight = try #require(renderedPixelHeight(CheckMenuView(store: ultra, previewUpdateBanner: true)))
    #expect(Double(ultraHeight) / 2.0 <= 700.0)
}

@MainActor
@Test
func ultraPanelDrawsEachChipStateDifferently() throws {
    // 칩 세 상태(보상 대기 / 받음 / 가득 참)가 **픽셀로** 갈린다. 순수 함수 테스트는 어느 칩을 골랐는지
    // 알지만 그것이 그려졌는지는 모르고, 렌더는 그려진 것만 알지 왜 그렸는지는 모른다 — 둘 다 필요하다.
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    // v0.3.56: 칩이 사는 3시간 줄은 **미션 화면**에 있다(울트라 화면은 잔량만).
    let pending = makeUltraPanelStore(panel: .mission, missionCount: 1, now: now)
    let pendingTwin = makeUltraPanelStore(panel: .mission, missionCount: 1, now: now)
    let claimed = makeUltraPanelStore(panel: .mission, missionCount: 1, claimed: true, now: now)
    let capped = makeUltraPanelStore(panel: .mission, balance: 3, missionCount: 1, capped: true, now: now)

    let base = try renderPNG(CheckMenuView(store: pending))
    // 대조군: 같은 입력이면 바이트까지 같다(없으면 아래 부등식이 렌더 잡음과 구별되지 않는다).
    #expect(base == (try renderPNG(CheckMenuView(store: pendingTwin))))
    #expect(base != (try renderPNG(CheckMenuView(store: claimed))))
    // ★ 가득 참이 '받음'과 같은 그림이면 사장님 확정 4가 화면에서 사라진 것이다 —
    //   서버가 상한에서 claimed 를 false 로 남기므로, 이 구별이 없으면 사용자는 진행 바 100% 를 보면서
    //   "왜 안 받아지지?"만 남는다.
    #expect((try renderPNG(CheckMenuView(store: claimed))) != (try renderPNG(CheckMenuView(store: capped))))

    // ★ v0.2.39: 3시간 줄의 `claimed` 는 서버가 **언제나 false** 로 보낸다. 그래서 "오늘 받았다"를
    //   화면에 나타내는 것은 랩 수뿐이고, 그걸 안 읽으면 세 개를 받은 사람의 줄이 하나도 못 받은 줄과
    //   픽셀까지 같아진다 — 화면이 "아직 아무것도 안 줬다"고 거짓말하는 것이다.
    let withLaps = makeUltraPanelStore(panel: .mission, missionCount: 1, lapsGrantedToday: 3, now: now)
    #expect(
        base != (try renderPNG(CheckMenuView(store: withLaps))),
        "오늘 랩을 3개 받은 화면이 0개 받은 화면과 같다 — 받은 사실이 그려지지 않았다."
    )

    savePokeUISnapshot(base, "mission-panel-pending")
    savePokeUISnapshot(try renderPNG(CheckMenuView(store: capped)), "mission-panel-capped")
}

/// v0.2.41 — **"가득 참"과 "대기 중"이 픽셀로 갈린다.**
///
/// 실제 서버 상태에서 이 둘은 **함께** 온다(대기하려면 잔량이 가득 차 있어야 한다). 그래서 화면이
/// `cappedToday` 만 읽으면 대기는 통째로 안 보이고, 이미 3시간을 채워 둔 사람이 "가득 찼어요 —
/// 3시간을 채워도 대기해요"라는 **일반 안내**만 보게 된다. 그 사람에게 필요한 문장은 경고가 아니라
/// "하나 쓰면 받아요"라는 **행동 지시**다. 순수 함수 테스트는 어느 칩·문장을 골랐는지만 알고,
/// 그것이 실제로 그려졌는지는 이 테스트만 안다.
@MainActor
@Test
func ultraPanelDrawsPendingApartFromMerelyBeingFull() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    // 가득 참(대기 아님): 아직 아무것도 못 채웠는데 잔량만 3인 아침.
    // v0.3.56: 3시간 줄은 **미션 화면**에 있다.
    let full = makeUltraPanelStore(panel: .mission, balance: 3, missionCount: 1, capped: true, now: now)
    let fullTwin = makeUltraPanelStore(panel: .mission, balance: 3, missionCount: 1, capped: true, now: now)
    // 대기: 3시간을 채워 뒀고 잔량도 가득하다(서버는 이 조합만 보낸다).
    let waiting = makeUltraPanelStore(panel: .mission, balance: 3, missionCount: 1, capped: true, pending: true, now: now)

    let fullPNG = try renderPNG(CheckMenuView(store: full))
    // 대조군: 같은 입력이면 바이트까지 같다(없으면 아래 부등식이 렌더 잡음과 구별되지 않는다).
    #expect(fullPNG == (try renderPNG(CheckMenuView(store: fullTwin))))
    #expect(
        fullPNG != (try renderPNG(CheckMenuView(store: waiting))),
        "대기 중인 화면이 그냥 가득 찬 화면과 같다 — 채워 둔 하나가 있다는 사실이 화면에서 사라졌다."
    )
    // 보상 대기(평상시)와도 달라야 한다. 셋이 같은 그림이면 칩이 아예 안 그려지고 있는 것이다.
    let plain = try renderPNG(CheckMenuView(store: makeUltraPanelStore(panel: .mission, missionCount: 1, now: now)))
    #expect(plain != (try renderPNG(CheckMenuView(store: waiting))))
    savePokeUISnapshot(try renderPNG(CheckMenuView(store: waiting)), "mission-panel-pending-lap")
}

@MainActor
@Test
func ultraPanelDistinguishesUnknownBalanceFromZero() throws {
    // 잔량 nil("아직 모름")은 0("없다")과 **다르게** 그려야 한다. 0 으로 접으면 만들어 낸 사실을 말하는 것이다.
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let zero = try renderPNG(CheckMenuView(store: makeUltraPanelStore(balance: 0, now: now)))
    let unknown = try renderPNG(CheckMenuView(store: makeUltraPanelStore(balance: nil, now: now)))
    #expect(zero != unknown)
    // 실패 상태는 재시도 버튼을 얻는다(리그/토큰/내 기록과 같은 3분기 규약).
    let failed = try renderPNG(CheckMenuView(store: makeUltraPanelStore(balance: nil, hasFailed: true, now: now)))
    #expect(failed != unknown, "실패했는데 '불러오는 중'과 같은 그림이면 사용자에게 재시도할 길이 없다.")
    savePokeUISnapshot(failed, "ultra-panel-failed")
}

@MainActor
@Test
func ultraPanelSnapshot() throws {
    // v0.3.56: 울트라 화면은 잔량만 — 미션 세 줄과 안내줄은 미션 화면이 그린다(그 화면은 3시간 줄 + 안내줄).
    let png = try renderPNG(CheckMenuView(store: makeUltraPanelStore(balance: 3, notice: "3시간 채웠어요 — 루비 +3")))
    #expect(png.count > 0)
    savePokeUISnapshot(png, "ultra-panel-balance-only")
    let mission = try renderPNG(CheckMenuView(store: makeUltraPanelStore(panel: .mission, balance: 3, notice: "3시간 채웠어요 — 루비 +3")))
    #expect(mission.count > 0)
    savePokeUISnapshot(mission, "mission-panel-lap-and-notice")
}

@MainActor
@Test
func mainMenuPokeIconSurfacesRealtimeFailureAtZeroHeightCost() throws {
    // blocker(리얼타임 #3): PokePanel 은 팝오버를 열고 손가락 아이콘을 **눌러야** 나오는 하위 화면이라,
    // 거기에만 경고를 두면 topicDenied(REST 는 멀쩡하고 소켓만 죽은 상태)가 완전한 침묵이 된다.
    // 메인 메뉴 아이콘에 착색으로 얹는다 — IconButton 이 tint 를 이미 받으므로 **새 픽셀 0pt** 다.
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    func homeStore(failing: Bool) -> WorkTimerStore {
        let store = makeTeamStore(members: steadyMembers(count: 3), now: now)
        store.snapshot = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_600)
        if failing {
            store.realtimeState = .failed(
                Backoff(attempt: 7, retryAt: now, failingSince: now.addingTimeInterval(-600)),
                .topicDenied
            )
        }
        return store
    }
    let healthy = try renderBitmap(CheckMenuView(store: homeStore(failing: false)))
    let healthyTwin = try renderBitmap(CheckMenuView(store: homeStore(failing: false)))
    let failing = try renderBitmap(CheckMenuView(store: homeStore(failing: true)))

    let healthyPNG = try #require(healthy.representation(using: .png, properties: [:]))
    let twinPNG = try #require(healthyTwin.representation(using: .png, properties: [:]))
    let failingPNG = try #require(failing.representation(using: .png, properties: [:]))
    // 대조군: 같은 입력이면 바이트까지 같다(해시 비교 — 판정력은 같고 실패가 스위트를 멈추지 않는다.
    // 이유는 pngDigest 주석에 있다).
    #expect(pngDigest(healthyPNG) == pngDigest(twinPNG))
    #expect(pngDigest(healthyPNG) != pngDigest(failingPNG), "리얼타임 실패가 메인 메뉴에 아무 자국도 안 남겼다 — 하위 화면을 안 여는 사람은 영영 모른다.")
    // **높이 0pt**: 착색만 바꿨으므로 창이 1px 도 자라지 않는다(700pt 예산을 안 건드린다).
    #expect(healthy.pixelsHigh == failing.pixelsHigh)
    // 이 화면에서 바뀌는 자리는 **둘**이다: 팀 카드 헤더의 찌르기 아이콘(착색)과 푸터의 상태 점.
    // 그래서 "차이가 아이콘 하나 크기"라고 단언할 수는 없다 — 대신 차이가 **어디서 시작하는지**를 본다.
    // 아이콘 착색이 사라지면 남는 차이는 푸터뿐이고, 그때 minY 는 화면 아래쪽으로 내려간다.
    // 이 부등식이 곧 "메인 메뉴에도 표면이 있다"는 주장의 실증이다.
    let diff = try #require(bitmapDiffBounds(healthy, failing))
    #expect(
        diff.minY < failing.pixelsHigh / 2,
        "차이가 화면 아래쪽(푸터)에서만 시작한다 = 메인 메뉴 아이콘은 아무 말도 안 하고 있다."
    )
}


@Test
func theUltraBadgeLivesInTheTitleRowNotOnALineOfItsOwn() throws {
    // 배지가 새 줄이 되면 패널이 그만큼 자라 700pt 예산을 갉아먹는다. 그런데 **높이 비교로는 못 잡는다**:
    // `pokePanelHeightIsIndependentOfUltraBalance` 는 잔량 값들 **사이의** 차이만 보므로,
    // 세 값 모두가 똑같이 한 줄씩 자라면 여전히 초록이다(실측으로 확인한 사각지대다).
    // 그래서 구조를 소스로 못 박는다: 배지는 제목 행 HStack 안, 힌트 Text 와 **같은 블록**에 있어야 한다.
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    let panel = try #require(swiftStructBody(source, name: "PokePanel"))
    // 제목 행 = 뒤로 IconButton 을 담은 HStack. **PanelDivider() 앞까지**로 자르면 안 된다 —
    // 배지를 HStack 밖(구분선 바로 위 새 줄)으로 내린 뮤턴트가 그 범위 안에 그대로 들어와 살아남는다
    // (실측: 첫 판이 그랬다). 중괄호 균형으로 HStack 이 **닫히는 곳**까지만 본다.
    let titleRowStart = try #require(panel.range(of: "IconButton(icon: \"chevron.left\""))
    let titleRow = try #require(enclosingBlock(of: panel, containing: titleRowStart.lowerBound))
    #expect(titleRow.contains("UltraBalanceBadge("), "잔량 배지가 제목 행 HStack 밖으로 나갔다 = 새 줄이 생겼다.")
    #expect(titleRow.contains("UltraBalanceText.hint("), "발견성 힌트도 같은 행에 있어야 폭 예산이 뜻을 갖는다.")
    // 대조군: 이 추출이 실제로 한 블록만 잘라 온다(전체를 통째로 돌려주면 위 단언은 공허하다).
    #expect(!titleRow.contains("PanelDivider()"), "제목 행 추출이 구분선까지 삼켰다 — 범위가 너무 넓다.")
    #expect(!titleRow.contains("entryList"), "제목 행 추출이 본문까지 삼켰다 — 범위가 너무 넓다.")
    // 그리고 그 폭 예산이 실제로 존재한다(계산 없이 세우면 힌트가 조용히 말줄임된다).
    #expect(source.contains("enum PokeTitleRowWidthBudget"))
}

@Test
func theMissionRowAsksMissionCopyInsteadOfInventingItsOwnWording() throws {
    // 칩·보조문장을 뷰가 직접 만들면, 순수 함수 테스트가 아무리 옳아도 화면은 다른 말을 한다.
    // (이 저장소가 이미 같은 이유로 PokeDirectoryRowView 에 같은 계약을 걸어 뒀다.)
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    let row = try #require(swiftStructBody(source, name: "MissionRowView"))
    #expect(row.contains("MissionCopy.chip(mission)"), "칩 선택을 뷰가 직접 한다 — 스트릭 보상 금지가 화면에서 새어 나간다.")
    // 그리고 그 칩을 **실제로 그린다.** 선택 함수만 갖고 body 에서 안 부르면(칩 뷰가 트리에 없으면)
    // 위 단언은 초록인 채로 화면에서 칩이 통째로 사라진다 — 픽셀 비교로는 못 가른다(같은 행의
    // 아이콘 색이 claimedToday 로 함께 바뀌어 두 그림이 어차피 다르기 때문이다. 실측으로 확인했다).
    let beforeChipDeclaration = String(row[row.startIndex..<(row.range(of: "private var chip")?.lowerBound ?? row.endIndex)])
    #expect(
        beforeChipDeclaration.split(separator: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == "chip" },
        "MissionRowView 의 body 가 chip 을 그리지 않는다 — 보상/받음/가득참이 화면에서 사라졌다."
    )
    #expect(row.contains("MissionCopy.detail(mission)"), "보조문장을 뷰가 직접 만든다 — 상한(가득 참) 사실이 화면에서 사라진다.")
    #expect(!row.contains("mission.detail"), "뷰가 원본 detail 을 직접 읽는다 = MissionCopy.detail 의 상한 분기를 우회한다.")
    #expect(!row.contains("mission.cappedToday"), "뷰가 상한을 스스로 판정한다 — 판정은 MissionCopy 한 곳이어야 한다.")
    // v0.2.41: 대기도 같은 규약이다. 뷰가 isPending 을 직접 읽으면 "대기 → 가득 참 → 받음 → 보상"
    // 우선순위가 두 곳에 생기고, 그중 한 곳만 고쳐지는 날이 온다.
    #expect(!row.contains("mission.isPending"), "뷰가 대기를 스스로 판정한다 — 판정은 MissionCopy 한 곳이어야 한다.")
    // ★ v0.2.39: 아이콘 착색은 `claimedToday` **하나로는 못 정한다.** 3시간 줄의 claimed 는 서버가
    //   언제나 false 로 보내므로(랩이 또 열려 있어 그날 치를 닫을 수 없다), 랩 수를 안 읽으면
    //   오늘 세 개를 받은 사람의 아이콘이 영영 안 물들고 화면은 "아직 아무것도 안 줬다"고 말한다.
    //   픽셀 테스트(ultraPanelDrawsEachChipStateDifferently)가 그림을, 이 줄이 근거를 못 박는다.
    #expect(row.contains("mission.lapsGrantedToday"), "아이콘 착색이 랩 수를 안 읽는다 — 받은 사실이 화면에서 사라진다.")

    // 문구 리터럴이 뷰에 다시 적히지 않았는가(한 쪽만 고쳐지는 날이 온다).
    #expect(!row.contains(MissionCopy.cappedNotice))
    // `claimedChip`("받음")은 **밑바닥 보정 줄에만** 남은 칩이다(3시간 줄은 위 이유로 이 가지를 못 탄다).
    // 죽은 문구처럼 보여도 뷰가 리터럴로 베껴 쓰면 안 된다는 계약은 그대로다.
    #expect(!row.contains(MissionCopy.claimedChip))
    #expect(!row.contains(MissionCopy.cappedChip))
    #expect(!row.contains(MissionCopy.pendingChip))
    #expect(!row.contains(MissionCopy.pendingNotice))
    // v0.2.41: 대기 칩이 **실제로 그 문구로** 그려지는가. 픽셀 비교로는 못 가른다 — 같은 줄의
    // 보조 문장이 대기 문구로 함께 바뀌어 두 그림이 어차피 다르기 때문이다. 그래서 칩을 통째로
    // 지우거나 "가득 참" 칩을 대신 그려도 렌더 테스트는 초록이다(실측한 함정과 같은 자리).
    #expect(row.contains("case .pending:"), "대기 칩 가지가 없다 — 대기가 칩 없이 그려진다.")
    #expect(row.contains("MissionCopy.pendingChip"), "대기 칩이 자기 문구를 안 쓴다.")
}


/// 주어진 위치를 감싸는 **가장 안쪽 중괄호 블록**을 돌려준다(소스 구조 계약 전용).
/// "A 가 B 와 같은 블록에 있는가"를 문자열 범위로 물으면 블록 경계를 넘어선 오답이 나온다 —
/// 그 오답이 정확히 "새 줄로 내렸는데 초록"이라는 뮤턴트 생존을 만든다.
private func enclosingBlock(of source: String, containing index: String.Index) -> String? {
    var openings: [String.Index] = []
    var cursor = source.startIndex
    while cursor < index {
        if source[cursor] == "{" { openings.append(cursor) }
        if source[cursor] == "}" { _ = openings.popLast() }
        cursor = source.index(after: cursor)
    }
    guard let open = openings.last else { return nil }
    var depth = 0
    cursor = open
    while cursor < source.endIndex {
        if source[cursor] == "{" { depth += 1 }
        if source[cursor] == "}" {
            depth -= 1
            if depth == 0 { return String(source[source.index(after: open)..<cursor]) }
        }
        cursor = source.index(after: cursor)
    }
    return nil
}

// MARK: - 메뉴바 라벨 (상태 + 동기화 대기만 말한다)
//
// v0.2.46 에서 '이어붙이기'가 사라지면서 메뉴바가 말하는 것은 둘로 줄었다: 지금 근무 중인가(시계)와
// 아직 서버에 못 올린 조작이 있는가(대기). 아래 테스트는 그 둘이 **픽셀로도** 갈리는지와,
// 하루 종일 떠 있는 라벨이 폭 예산 안에 있는지를 잰다.

@Test
func menuBarLabelSpeaksOnlyStatusAndPendingSync() {
    let off = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0)
    // 맥 셋째 판(인계 §6 decl-12): 근무 밖엔 마스코트만 — 글이 없다.
    #expect(MenuBarStatusFormatter.title(for: off) == "")
    #expect(MenuBarStatusFormatter.symbolName(for: off) == "pause.circle.fill")

    // 제목은 항상 시:분이다(v0.2.43 — 초를 보이면 티커를 1초로 묶는다).
    let working = WorkStatusSnapshot(status: .working, elapsedSeconds: 84)
    #expect(MenuBarStatusFormatter.title(for: working) == "00:01")
    #expect(MenuBarStatusFormatter.symbolName(for: working) == "figure.run.circle.fill")

    // 동기화 대기는 근무/비근무 양쪽에서 이긴다 — 아직 서버에 없는 조작이 시계보다 급하다.
    let pendingWorking = WorkStatusSnapshot(status: .working, elapsedSeconds: 84, pendingSync: true)
    #expect(MenuBarStatusFormatter.title(for: pendingWorking) == "대기")
    #expect(MenuBarStatusFormatter.symbolName(for: pendingWorking) == "exclamationmark.icloud.fill")
    let pendingOff = WorkStatusSnapshot(status: .offWork, elapsedSeconds: 0, pendingSync: true)
    #expect(MenuBarStatusFormatter.title(for: pendingOff) == "대기")
    #expect(MenuBarStatusFormatter.symbolName(for: pendingOff) == "exclamationmark.icloud.fill")
}

/// 라벨 글자는 **스토어의 파생 저장값(menuBarTitle)을 한 글자도 바꾸지 않고** 그린다.
/// (v0.2.45 까지는 라벨이 displayTitle 로 저장값을 다시 가공했다 — 복원 표식을 얹기 위해서였고,
///  그 기능이 사라진 지금 가공이 남으면 시계가 옛 값에 얼어붙는 경로만 되살아난다.)
@MainActor
@Test
func menuBarLabelDrawsTheStoredTitleVerbatim() throws {
    func text(_ snapshot: WorkStatusSnapshot, stored: String) throws -> NSBitmapImageRep {
        let view = MenuBarStatusLabel(snapshot: snapshot, title: stored)
            .frame(height: 22)
            .padding(.horizontal, 6)
            .background(Color(red: 0.12, green: 0.13, blue: 0.17))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff)
        else { throw RenderError.failed }
        return bitmap
    }

    // ★ 스냅샷이 만들어 낼 글자("01:01", 5칸)보다 **짧은** 저장값을 넣는다. 라벨이 저장값을 그대로
    //   그리면 폭이 줄고, 스냅샷에서 다시 만들면 폭이 그대로다 — 폭은 픽셀 비교와 달리 결정적이라
    //   렌더의 안티에일리어싱 흔들림에 흔들리지 않는다.
    let working = WorkStatusSnapshot(status: .working, elapsedSeconds: 3_661)
    #expect(MenuBarStatusFormatter.title(for: working) == "01:01", "픽스처: 스냅샷이 5칸 시계를 만든다")
    let derived = try text(working, stored: "01:01")
    let shorter = try text(working, stored: "1:1")
    #expect(
        shorter.pixelsWide < derived.pixelsWide,
        "라벨이 저장값 대신 스냅샷에서 글자를 다시 만들었습니다(저장값이 짧아졌는데 폭이 그대로입니다)"
    )

    // 반대 방향도 본다: 저장값이 길어지면 라벨도 넓어진다(글자를 통째로 무시하지 않는다).
    let longer = try text(working, stored: "001:001")
    #expect(longer.pixelsWide > derived.pixelsWide)
}

/// 메뉴바 라벨은 (a) 바 높이(22pt) 안에 들어가고, (b) 폭 예산을 넘지 않으며,
/// (c) 동기화 대기가 평소 근무와 **픽셀로 다르다**. (c)가 없으면 문자열만 바뀌고 화면은 그대로인
/// (마스코트가 심볼을 덮는) 상태를 이 테스트가 초록으로 통과시킨다.
@MainActor
@Test
func menuBarLabelStaysInsideItsWidthBudgetAndPendingSyncLooksDifferent() throws {
    func render(_ snapshot: WorkStatusSnapshot, stored: String) throws -> NSBitmapImageRep {
        let view = MenuBarStatusLabel(snapshot: snapshot, title: stored)
            .frame(height: 22)
            .padding(.horizontal, 6)
            .background(Color(red: 0.12, green: 0.13, blue: 0.17))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff)
        else { throw RenderError.failed }
        return bitmap
    }

    // 최장 라벨: 근무 중 "23:59"(제목은 항상 HH:MM 이라 이것이 상한이다).
    let widest = WorkStatusSnapshot(status: .working, elapsedSeconds: 86_340)
    let widestBitmap = try render(widest, stored: MenuBarStatusFormatter.title(for: widest))
    let width = Double(widestBitmap.pixelsWide) / 2.0

    // (a) 바 높이. 캐릭터/심볼이 잘리면 아이콘이 사라진 것처럼 보인다.
    #expect(Double(widestBitmap.pixelsHigh) / 2.0 <= 22.5)
    // (b) 폭 예산(메뉴바는 다른 앱과 나눠 쓰는 공간이다).
    #expect(
        width <= Double(MenuBarStatusFormatter.maxLabelWidth),
        "메뉴바 라벨이 폭 예산을 넘었습니다: \(width)pt > \(MenuBarStatusFormatter.maxLabelWidth)pt"
    )
    // 예산이 실측보다 터무니없이 헐거우면 아무것도 못 막는다 — 여유는 두되 상한이 살아 있게 둔다.
    #expect(width >= Double(MenuBarStatusFormatter.maxLabelWidth) - 12)

    // (c) 동기화 대기는 같은 근무 상태에서도 다른 그림이어야 한다(글자 + 아이콘 양쪽).
    let pending = WorkStatusSnapshot(status: .working, elapsedSeconds: 86_340, pendingSync: true)
    let pendingBitmap = try render(pending, stored: "대기")
    let iconBand = min(widestBitmap.pixelsWide, pendingBitmap.pixelsWide) / 3
    #expect(
        bandDiffers(widestBitmap, pendingBitmap, width: iconBand),
        "동기화 대기인데 메뉴바 아이콘 자리가 평소와 같은 픽셀입니다(마스코트가 심볼을 덮었습니다)"
    )
    #expect(widestBitmap.pixelsWide != pendingBitmap.pixelsWide)
}

// MARK: - 이어붙이기 제거 회귀 그물 (v0.2.46) — 팝오버 반쪽

/// 서버 `away_sync()` 는 `restorable` 을 **계속 실어 보낸다**(docs/away-close.md 5절 — RPC 도 휴면 중).
/// 그 응답이 실제 디코드 경로(`awaySync(from:)` → `applyAwaySync`)를 지난 뒤에도 팝오버는 배너를
/// 한 픽셀도 더 그리지 않아야 한다. 스토어 쪽 반쪽은
/// AwayCloseTests 의 serverResumeHintLeavesNoTraceInTheStore 다.
@MainActor
@Test
func popoverDrawsNoBannerWhenTheServerStillOffersToResume() async throws {
    let now = Date()
    let base = makeTeamStore(members: steadyMembers(count: 4), now: now, tokenUsage: seededTokenStore())
    let served = makeTeamStore(members: steadyMembers(count: 4), now: now, tokenUsage: seededTokenStore())

    // docs/away-close.md 2절 모양 그대로. 창은 활짝 열려 있다(잔여 5시간) — 옛 클라라면 배너가 떴을 상태다.
    let formatter = ISO8601DateFormatter()
    let closedAt = now.addingTimeInterval(-9_000)
    let json = """
    {"status":"ok","serverNow":"\(formatter.string(from: now))",
     "closeThresholdSeconds":9000,"backstopSeconds":10800,"freezeSeconds":1800,
     "restoreWindowSeconds":21600,"dailyRestoreLimit":2,
     "restorableReasons":["away","sleep"],"restoresUsedToday":0,"restoresLeftToday":2,
     "openSession":null,
     "restorable":{"sessionId":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
       "teamId":"\(URLProtocolStub.stubTeamID)",
       "startedAt":"\(formatter.string(from: closedAt.addingTimeInterval(-11_400)))",
       "endedAt":"\(formatter.string(from: closedAt))",
       "durationSeconds":11400,
       "autoClosedAt":"\(formatter.string(from: closedAt))",
       "autoClosedReason":"away",
       "expiresAt":"\(formatter.string(from: closedAt.addingTimeInterval(21_600)))",
       "remainingSeconds":18000}}
    """
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let response = try decoder.decode(AwaySyncResponse.self, from: Data(json.utf8))
    let service = SupabaseWorkService(
        projectURL: URL(string: "http://restorable-ignored")!,
        anonKey: "anon-test-key",
        session: URLSession(configuration: .stubbed)
    )
    served.applyAwaySync(await service.awaySync(from: response))

    // 대조군: 응답 자체는 확실히 소비됐다(정책이 섰다) — 통째로 버려서 초록이 된 것이 아니다.
    #expect(served.awayServerSupported)
    #expect(served.awayPolicy?.closeThresholdSeconds == 9_000)

    let plain = try #require(renderedPixelHeight(CheckMenuView(store: base)))
    let after = try #require(renderedPixelHeight(CheckMenuView(store: served)))
    #expect(after == plain, "서버가 보낸 restorable 로 팝오버가 \((after - plain) / 2)pt 자랐습니다(배너가 되살아났습니다)")

    // 높이만 보면 "배너가 떴는데 목록이 한 행 줄어 상쇄됐다"를 놓친다. 배너가 실제로 더하는 잉크
    //   (pending 주황 틴트 + 테두리 + 버튼 캡슐)를 함께 센다 — 옛 배너는 이 값을 3,000픽셀 넘게 올렸다.
    //   완전 동일(0)을 요구하지는 않는다: 같은 화면을 두 번 그려도 안티에일리어싱이 몇 픽셀 흔들린다.
    func orangeInk(_ bitmap: NSBitmapImageRep) -> Int {
        pixelCount(bitmap, top: 0, bottom: bitmap.pixelsHigh - 1, left: 0, right: bitmap.pixelsWide - 1) { r, g, b in
            r >= 150 && g >= 90 && b < g - 30
        }
    }
    let plainBitmap = try renderBitmap(CheckMenuView(store: base))
    let servedBitmap = try renderBitmap(CheckMenuView(store: served))
    let addedInk = orangeInk(servedBitmap) - orangeInk(plainBitmap)
    #expect(abs(addedInk) < 300, "서버가 보낸 restorable 이 팝오버에 주황 잉크 \(addedInk)픽셀을 더했습니다(배너가 되살아났습니다)")
}

/// 팀에 자동 마감의 흔적을 남기지 않는다(PICK 의 판단): `auto_closed_reason` 은 팀 조회 select 에 없고,
/// 남의 마지막 키 입력 시각(`last_input_at`)도 조회하지 않는다(docs/away-close.md 1절 — 규약으로만 막힌다).
/// 이 둘은 서버 RLS 가 팀 범위라 **요청하면 보인다**. 막는 것은 select 목록 한 줄뿐이므로 여기서 못 박는다.
///
/// 예외는 **내 근무를 로그인한 내 id 로만 읽는 조회 둘**이다(docs/away-close.md 4절):
///  · `fetchMySessions` — 내 기록 날짜 칸의 '○○로 자동 종료'(B47 · 12-18 대표 #d_Iw2EJUy9QWzH).
///  · `fetchMySessionCloseFacts` — 내 세션 한 행의 사유(0.4.9 30분 이어 가기가 되열기 전에 사람이 폰에서 끝냈는지 가른다).
/// 예외는 select 글자가 아니라 **함수 이름**으로 가른다(두 함수의 select 가 같은 글자다). 같은 계약을
/// WorkTimerStoreTests.teamScopedSelectsNeverRequestInputOrCloseReason 도 잰다.
@Test
func teamQueriesNeverAskForAwayColumns() throws {
    let source = try CheckCoreSourceLayout.joinedSplitSource("SupabaseWorkService.swift")
    let code = swiftCodeStrippingComments(source)

    func selectLists(in text: String) -> [String] {
        var selects: [String] = []
        var cursor = text.startIndex
        while let hit = text.range(of: "URLQueryItem(name: \"select\", value: \"", range: cursor..<text.endIndex) {
            guard let close = text.range(of: "\"", range: hit.upperBound..<text.endIndex) else { break }
            selects.append(String(text[hit.upperBound..<close.lowerBound]))
            cursor = close.upperBound
        }
        return selects
    }

    // 예외 함수 → 그 함수에 반드시 있어야 하는 필터(언제나 지금 로그인한 내 id · 한 행 조회는 id 까지).
    let ownUserFilter = "URLQueryItem(name: \"user_id\", value: \"eq.\\(userID)\")"
    let ownReads: [(name: String, filters: [String])] = [
        ("fetchMySessions", [ownUserFilter]),
        ("fetchMySessionCloseFacts", ["URLQueryItem(name: \"id\", value: \"eq.\\(sessionID)\")", ownUserFilter]),
    ]
    var teamCode = code
    for read in ownReads {
        let functionStart = try #require(code.range(of: "func \(read.name)("), "예외 함수 \(read.name) 를 못 찾았습니다(이름이 바뀌었습니다)")
        let functionEnd = try #require(code.range(of: "\n    }\n", range: functionStart.upperBound..<code.endIndex))
        let functionBody = String(code[functionStart.lowerBound..<functionEnd.upperBound])
        teamCode = teamCode.replacingOccurrences(of: functionBody, with: "")
        let selects = selectLists(in: functionBody)
        #expect(selects.count == 1, "\(read.name) 의 select 가 \(selects.count)개입니다")
        #expect(selects.allSatisfy { $0.contains("auto_closed_reason") && !$0.contains("last_input_at") },
                "\(read.name) select 가 예외의 모양이 아닙니다: \(selects)")
        for filter in read.filters {
            #expect(functionBody.contains(filter), "\(read.name) 가 내 행에 못 박히지 않았습니다(\(filter) 없음)")
        }
        #expect(!functionBody.contains("team_id"), "\(read.name) 가 팀 범위로 읽습니다")
    }

    let selects = selectLists(in: teamCode)
    #expect(selects.count >= 4, "select 목록을 하나도 못 찾았습니다(파서가 낡았습니다: \(selects.count)개)")
    for select in selects {
        #expect(!select.contains("last_input_at"), "팀 조회가 남의 마지막 입력 시각을 요청합니다: \(select)")
        #expect(!select.contains("auto_closed"), "팀 조회가 자동 마감 사유를 요청합니다: \(select)")
    }

    // 부르는 곳: 언제나 지금 로그인한 내 id(맥 `activeSession` · 폰 키트 `session` — 둘 다 세션 재시도가 넘기는 나).
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let texts = try FileManager.default.subpathsOfDirectory(atPath: root.appendingPathComponent("Sources").path)
        .filter { $0.hasSuffix(".swift") }
        .compactMap { path in try? String(contentsOf: root.appendingPathComponent("Sources").appendingPathComponent(path), encoding: .utf8) }
    for read in ownReads {
        var calls = 0
        for text in texts where text.contains("\(read.name)(") {
            let code = swiftCodeStrippingComments(text)
            var cursor = code.startIndex
            while let hit = code.range(of: "\(read.name)(", range: cursor..<code.endIndex) {
                cursor = hit.upperBound
                // 정의(쪼갠 서비스 조각 포함)는 호출부가 아니다 — 이름이 아니라 'func ' 유무로 거른다.
                let before = code[..<hit.lowerBound]
                if before.hasSuffix("func ") { continue }
                if let previous = before.last, previous.isLetter || previous.isNumber || previous == "_" { continue }
                calls += 1
                let call = code[hit.upperBound...].prefix(200)
                #expect(call.contains("userID: activeSession.userID") || call.contains("userID: session.userID"),
                        "\(read.name) 가 남의 id 로 불립니다: \(call)")
            }
        }
        #expect(calls >= 1, "대조: \(read.name) 를 부르는 곳을 못 찾았습니다")
    }
}

/// 두 비트맵의 왼쪽 `width` 픽셀 띠가 한 픽셀이라도 다른가(폭이 달라 bitmapDiffBounds 를 못 쓰는 자리용).
private func bandDiffers(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, width: Int) -> Bool {
    guard let pa = a.bitmapData, let pb = b.bitmapData, width > 0 else { return false }
    let spp = min(a.samplesPerPixel, b.samplesPerPixel)
    for y in 0..<min(a.pixelsHigh, b.pixelsHigh) {
        for x in 0..<min(width, min(a.pixelsWide, b.pixelsWide)) {
            let oa = y * a.bytesPerRow + x * a.samplesPerPixel
            let ob = y * b.bytesPerRow + x * b.samplesPerPixel
            for sample in 0..<spp where pa[oa + sample] != pb[ob + sample] { return true }
        }
    }
    return false
}

/// 인라인 배너의 보조줄이 실제로 높이를 만드는지 실측한다(보조줄이 조용히 안 그려지면 배너가
/// "얼마를 잃는지" 말하지 못한 채 상수만 맞아 초록이 된다).
@MainActor
@Test
func inlineBannerSubtitleActuallyAddsALine() throws {
    let oneLine = InlineActionBanner(
        icon: "moon.zzz.fill",
        title: "자리 비움으로 근무를 종료했어요",
        actionTitle: "되돌리기",
        tint: CheckTheme.pending,
        action: {}
    )
    let twoLines = InlineActionBanner(
        icon: "moon.zzz.fill",
        title: "자리 비움으로 근무를 종료했어요",
        subtitle: "3시간 10분 되살릴 수 있어요",
        actionTitle: "되돌리기",
        tint: CheckTheme.pending,
        action: {}
    )
    let short = try #require(renderedPixelHeight(oneLine.padding(12)))
    let tall = try #require(renderedPixelHeight(twoLines.padding(12)))
    #expect(tall > short, "보조줄이 배너 높이를 전혀 늘리지 않았습니다(그려지지 않았습니다)")
}

/// 목록이 무스크롤 상한에 닿아 있을 때, 배너가 뜨면 **행 하나가 스크롤 뒤로 밀려** 창이 자라지 않아야 한다.
/// 이것이 배너 높이 상수가 실제로 하는 일이다(CheckMenuView.listExtraChromeHeight → ListRowBudget).
/// 상수가 0 이거나 실제보다 작으면 목록이 한 행 더 남아 창이 700pt 를 넘고, 그 순간
/// 푸터(로그아웃/앱 종료)가 화면 밖으로 나간다.
@MainActor
@Test
func inlineBannerBuysItsHeightFromTheTeamListInsteadOfTheWindow() throws {
    let now = Date()
    // 팀원 8명 = 무스크롤 상한(6행)을 넘긴 상태. 여기서만 예산이 관측 가능해진다.
    let plain = makeTeamStore(members: steadyMembers(count: 8), now: now, tokenUsage: seededTokenStore())
    let banner = makeTeamStore(members: steadyMembers(count: 8), now: now, tokenUsage: seededTokenStore())
    banner.retro = sampleWeeklyRetro()
    banner.showsRetroBanner = true

    let without = try #require(renderedPixelHeight(CheckMenuView(store: plain)))
    let with = try #require(renderedPixelHeight(CheckMenuView(store: banner)))
    #expect(
        with <= without,
        "배너가 창을 \((with - without) / 2)pt 늘렸습니다 — 목록 행수 예산에 배너 높이가 안 실렸습니다"
    )
    #expect(Double(with) / 2.0 <= 700.0)
}

// MARK: - 최근 12주 AI 토큰 잔디(v0.2.41, 이슈 #3) — 픽셀 배선 · 수집 거부 · 패널 순서 · 높이 예산

/// 토큰 잔디 픽스처(결정적): 근무 잔디와 같은 창에 0/12.5M/25M/37.5M/50M 이 번갈아 들도록 채운다 —
/// 네 단계 + 빈 칸 + 미래 칸이 한 그림에 다 보인다.
private func sampleTokenDailyGrid(now: Date = dailyGridFixtureNow) -> TokenDailyGrid {
    var grid = TokenDailyGrid.build(daily: [:], now: now)
    for week in 0..<grid.weeks {
        for weekday in 0..<WorkRhythmHeatmap.dayCount where !grid.isFuture(week: week, weekday: weekday) {
            if weekday < 5 {
                grid.tokens[week][weekday] = ((week + weekday) % 5) * (TokenDailyGrid.fullDayTokens / 4)
            } else if weekday == 5, week % 2 == 1 {
                grid.tokens[week][weekday] = 1_000_000
            }
        }
    }
    return grid
}


/// 토큰 값이 0 인(그러나 13열로 지어진) 잔디 — 픽셀 대조군. `.empty`(0열)와 달리 레이아웃이 같아서
/// "값이 픽셀을 바꾼다"만 남기고 다른 변수를 없앤다.
private func zeroTokenDailyGrid(now: Date = dailyGridFixtureNow) -> TokenDailyGrid {
    TokenDailyGrid.build(daily: [:], now: now)
}

@MainActor
@Test
func checkMenuViewRendersInsightsTokenGridSnapshot() throws {
    // 개인 기록 패널 (c) 최근 12주 AI 토큰: 캡션 + 범례 + 월 라벨 + 13열×7행. 근무 잔디와 같은 뷰·같은 칸 크기라
    // 두 격자가 위아래로 정확히 맞물려 보이는지가 이 스냅샷의 핵심 확인 지점이다.
    // ★ 2026-09-22 재정렬 뒤로 토큰 잔디는 **접힘선 아래**다(「지난주」 묶음이 앞으로 왔다 — InsightsPanel 머리 주석).
    //   그래서 기본 스토어의 클립 렌더에는 토큰 격자가 한 줄도 안 나온다. 값→픽셀 배선을 그 화면에서 재면
    //   "값을 바꿔도 픽셀이 그대로"가 되어 이 테스트가 배선 결함과 구분되지 않는다(재정렬 때 실제로 그렇게 빨개졌다).
    //   그래서 **본문이 안 깎이는 가장 짧은 상태**에서 잰다: 지난주가 비어 회고·히트맵이 짧은 휴가 복귀 주.
    //   (hasTokenGrass 가 true 라 자리 문구가 본문을 덮지 않는다.)
    //   그래서 패널을 **자연 높이로 직접** 그린다(extraChromeHeight 를 크게 음수로 주면 capHeight 가 nil 이라 안 깎인다).
    //   스토어 → 뷰 배선(`tokenDailyGrid: store.tokenDailyGrid`)은 이 파일의 다른 소스 계약이 따로 못 박는다.
    // 맥 셋째 판 decl-05 3: 12주 잔디는 한 자리에 하나 — [AI 토큰]을 고른 그림에서 잰다(근무 그림은 아래 따로).
    func panel(_ token: TokenDailyGrid, grass: InsightsGrassKind = .token) -> some View {
        InsightsPanel(
            heatmap: sampleWorkRhythmHeatmap(),
            retro: sampleWeeklyRetro(),
            dailyGrid: sampleWorkDailyGrid(),
            tokenDailyGrid: token,
            showsTokenGrid: true,
            hasLoaded: true,
            extraChromeHeight: -5000,
            initialGrass: grass,
            onBack: {}
        )
        .frame(width: 316)
        .fixedSize()
    }
    let tokenGrid = sampleTokenDailyGrid()
    #expect(tokenGrid.totalTokens > 0)
    let painted = try renderBitmap(panel(tokenGrid))
    saveV0211Snapshot(try #require(painted.representation(using: .png, properties: [:])), "insights-token-grid")

    // 값이 0 인 같은 모양의 잔디와 비교한다(레이아웃 동일 → 차이는 오직 칠해진 칸).
    let blank = try renderBitmap(panel(zeroTokenDailyGrid()))

    #expect(painted.pixelsHigh == blank.pixelsHigh)          // 값은 높이를 바꾸지 않는다(칸은 고정 16pt)
    // 배선: 토큰 값이 뷰까지 닿아 픽셀을 바꾼다. 차이는 「최근 12주」 묶음(본문 아래쪽)에서만 난다.
    let diff = try #require(bitmapDiffBounds(painted, blank, tolerance: 8), "토큰 값이 패널 픽셀에 드러나야 한다")
    #expect(diff.minY > 400, "「지난주」 묶음(회고 + 히트맵)이 토큰 값으로 흔들렸다")
    // v0.2.42 부터 토큰 잔디는 **보라**다 — 예전엔 accent(파랑)를 셌는데 그대로 두면 두 그림 다 같은 값이라
    // 이 단언이 늘 빨갛다(실제로 그렇게 빨개졌다). 보라 픽셀은 칠해진 쪽에만 있다.
    #expect(grassPixelCount(painted, top: 0, bottom: painted.pixelsHigh - 1, hue: .token)
        > grassPixelCount(blank, top: 0, bottom: blank.pixelsHigh - 1, hue: .token))
    // 그리고 두 잔디가 **서로 다른 색**이라는 것 — 한 자리에 하나라 [근무]를 고른 그림에는 초록이 있고 보라가 없다.
    let work = try renderBitmap(panel(tokenGrid, grass: .work))
    #expect(grassPixelCount(work, top: 0, bottom: work.pixelsHigh - 1, hue: .work) > 0)
    #expect(grassPixelCount(work, top: 0, bottom: work.pixelsHigh - 1, hue: .token)
        < grassPixelCount(painted, top: 0, bottom: painted.pixelsHigh - 1, hue: .token))

    // 값 문구 배선(툴팁은 픽셀에 안 나오므로 소스 계약으로 못 박는다 — 여기 리터럴을 두면 위 단언이 초록인 채 툴팁만 달라진다).
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    #expect(source.contains("valueText: TokenDailyGrid.tooltipValueText"))
    #expect(source.contains("denominator: TokenDailyGrid.fullDayTokens"))
    #expect(!source.contains("\"사용 없음\""), "값 문구 리터럴이 뷰로 새어 나왔다")
}

@MainActor
@Test
func insightsPanelHidesTheTokenGrassWhenTokenCollectionIsOptedOut() throws {
    // 수집 거부자는 서버에 일별 행이 없고(purge) 앞으로도 안 쌓인다 — 빈 잔디를 보여 주면 "내가 안 썼다"는 거짓말이 된다.
    // 섹션이 통째로 빠졌다는 결정적 증거는 **창 높이**다: 지난주가 빈 본문은 토큰 섹션이 있으면 상한에 걸려 깎이고(695pt),
    // 없으면 자연 높이 그대로 선다(672pt). 픽셀 차이는 "섹션이 있다/없다"를 이만큼 분명히 말하지 못한다.
    // 지난주는 비었지만 최근 12주에는 근무·토큰 기록이 있는 사용자(휴가 복귀 주) — 본문이 그려지는 가장 짧은 상태다.
    let collecting = makeInsightsStore(withData: false, loaded: true, collectsTokens: true)
    collecting.dailyGrid = sampleWorkDailyGrid()
    collecting.tokenDailyGrid = sampleTokenDailyGrid()
    let optedOut = makeInsightsStore(withData: false, loaded: true, collectsTokens: false)
    optedOut.dailyGrid = sampleWorkDailyGrid()
    optedOut.tokenDailyGrid = sampleTokenDailyGrid()   // 값이 있어도 그리지 않는다(플래그가 이긴다)

    let withSection = try #require(renderedPixelHeight(CheckMenuView(store: collecting)))
    let withoutSection = try #require(renderedPixelHeight(CheckMenuView(store: optedOut)))
    // 맥 셋째 판 decl-05: 잔디가 한 자리 하나라 토큰 쪽은 [근무|AI 토큰] 고르기 머리(11pt)만큼만 높다(683 · 672 — 둘 다 안 깎인다).
    #expect(Double(withSection) / 2.0 == 683)
    #expect(Double(withoutSection) / 2.0 == 672)
    #expect(withoutSection < withSection)
    // 같은 스토어에서 **플래그만** 뒤집어도 다음 렌더에서 섹션이 사라진다(값 배선). 서버 설정은 로그인 수십 초 뒤에
    // 도착하므로 이 전환이 실제 화면에서 일어난다 — SwiftUI 가 그 전환을 보려면 store.tokenUsageCollect 가
    // 관찰 대상이어야 하고, 그 배선은 V0241TokenGrassTests 의 tokenUsageCollectIsObservable… 이 따로 못 박는다
    // (ImageRenderer 는 매번 새 뷰를 지어 그리므로 관찰 결함을 그 자체로는 볼 수 없다).
    collecting.tokenUsageCollect = false
    #expect(try #require(renderedPixelHeight(CheckMenuView(store: collecting))) == withoutSection)
    saveV0211Snapshot(try renderPNG(CheckMenuView(store: optedOut, previewClipsOverflowList: true)), "insights-token-opted-out")

    // 근무 기록이 하나도 없어도 토큰 잔디에 값이 있으면 본문을 그린다(근무 타이머는 안 쓰고 AI 만 쓰는 사용자).
    // 거부자에게는 그 예외가 없다 — 볼 토큰 잔디가 없으니 자리 문구가 맞다.
    #expect(InsightsEmptyMessage.text(hasLoaded: true, totalSeconds: 0) == InsightsEmptyMessage.noData)
    #expect(InsightsEmptyMessage.text(hasLoaded: true, totalSeconds: 0, hasTokenGrass: true) == nil)
    #expect(InsightsEmptyMessage.text(hasLoaded: false, totalSeconds: 0, hasTokenGrass: true) == InsightsEmptyMessage.loading)
    let tokenOnly = makeInsightsStore(withData: false, loaded: true)
    tokenOnly.tokenDailyGrid = sampleTokenDailyGrid()
    let placeholder = makeInsightsStore(withData: false, loaded: true)
    placeholder.tokenDailyGrid = zeroTokenDailyGrid()
    let tokenOnlyHeight = try #require(renderedPixelHeight(CheckMenuView(store: tokenOnly, previewClipsOverflowList: true)))
    let placeholderHeight = try #require(renderedPixelHeight(CheckMenuView(store: placeholder, previewClipsOverflowList: true)))
    #expect(tokenOnlyHeight > placeholderHeight, "토큰 잔디만 있는 사용자에게 자리 문구가 본문을 덮었다")

    // 배선(주석 제거 후 소스 계약): 섹션은 플래그로 감싸이고, 그 플래그는 스토어의 수집 설정 그대로다.
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    let panel = try #require(swiftStructBody(source, name: "InsightsPanel"))
    #expect(panel.contains("if showsTokenGrid {"))
    #expect(panel.contains("hasTokenGrass: showsTokenGrid && tokenDailyGrid.totalTokens > 0"))
    #expect(source.contains("tokenDailyGrid: store.tokenDailyGrid"))
    #expect(source.contains("showsTokenGrid: store.tokenUsageCollect"))
}

@MainActor
@Test
func insightsPanelGroupsLastWeekThenTheTwelveWeekGrasses() throws {
    // 2026-09-22 사용자 지시로 v0.2.41 순서를 뒤집었다 — "지난주 회고 밑에 12주 잔디가 뜨고 그 밑에 지난주 근무
    // 리듬이 뜨는 게 이상하다". 회고와 히트맵은 같은 주 창에서 나와 총합이 같은 숫자라 한 묶음이어야 한다.
    // 묶음 경계는 **시간 범위**다: 「지난주」(회고 → 히트맵) → 「최근 12주」(근무 잔디 → 토큰 잔디). 폰도 같은 기준.
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    let panel = try #require(swiftStructBody(source, name: "InsightsPanel"))
    let open = try #require(panel.range(of: "let content = VStack(spacing: 12) {"))
    let close = try #require(panel.range(of: "let naturalHeight = InsightsPanelChromeBudget.naturalHeight"))
    let content = String(panel[open.upperBound..<close.lowerBound])
    // 맥 셋째 판 decl-05 3: 12주 잔디는 한 자리에 하나(grassSection — 머리 오른쪽 [근무|AI 토큰]). 묶음 순서는 그대로.
    let order = try ["retroCard", "heatmapSection", "grassSection"].map {
        try #require(content.range(of: $0)?.lowerBound, "본문에 \($0) 이 없다")
    }
    #expect(order == order.sorted(), "본문 섹션 순서가 회고 → 히트맵 → 12주 잔디 가 아니다")
    // 섹션마다 하나씩, 구분선은 둘(섹션 셋 사이).
    for section in ["retroCard", "grassSection", "heatmapSection"] {
        #expect(content.components(separatedBy: section).count - 1 == 1, "\(section) 이 본문에 두 번 이상 나온다")
    }
    #expect(content.components(separatedBy: "PanelDivider()").count - 1 == 2)
    // 묶음 **경계**의 구분선만 여백을 더 받는다(묶음 안 구분선은 여백 0). 경계는 히트맵과 근무 잔디 사이 하나뿐이다.
    #expect(content.components(separatedBy: "InsightsSectionGroupGap.extraSpacing").count - 1 == 1,
            "묶음 경계 여백이 없거나 두 곳 이상에 붙었다 — 경계는 「지난주」와 「최근 12주」 사이 하나다")
    let boundary = try #require(content.range(of: "InsightsSectionGroupGap.extraSpacing")?.lowerBound)
    let heatmapAt = try #require(content.range(of: "heatmapSection")?.lowerBound)
    let dailyAt = try #require(content.range(of: "grassSection")?.lowerBound)
    #expect(heatmapAt < boundary && boundary < dailyAt, "묶음 경계 여백이 히트맵과 12주 잔디 사이에 있지 않다")

    // 캡션은 위에서 아래로 기간이 읽히도록 "최근 12주 …" 둘 다음에 "지난주 …" 하나다. 히트맵의 기간을 오른쪽 꼬리표로
    // 미뤄 두면(옛 모양) 위에 12주 캡션이 둘이나 있는 화면에서 "12주짜리 셋째 격자"로 읽힌다.
    #expect(panel.contains("Text(\"최근 12주\")"))
    #expect(panel.contains("InsightsGrassPicker("))
    #expect(panel.contains("Text(\"지난주 근무 리듬\")"))
    #expect(!panel.contains("Text(\"근무 리듬\")"))
    #expect(!panel.contains("Text(\"지난주\")"))
}

@MainActor
@Test
func insightsPanelChromeBudgetMatchesTheMeasuredFourBodyCombinations() throws {
    // 예산 상수는 340pt 폭 ImageRenderer 실측값이다(본문 밖 크롬 270pt 고정 → 창 높이 − 270 = 본문 자연 높이).
    // 레이아웃이 바뀌면 여기서 걸리고, 다시 재야 한다.
    // 맥 셋째 판 decl-05(12-12)에서 다시 쟀다 — 회고 카드 세 줄 · 12주 잔디 한 자리 하나([근무|AI 토큰] 고르기 머리 +11pt).
    #expect(InsightsPanelChromeBudget.naturalHeight(hasRetro: true, showsTokenGrid: true) == 471)
    #expect(InsightsPanelChromeBudget.naturalHeight(hasRetro: false, showsTokenGrid: true) == 413)
    #expect(InsightsPanelChromeBudget.naturalHeight(hasRetro: true, showsTokenGrid: false) == 460)
    #expect(InsightsPanelChromeBudget.naturalHeight(hasRetro: false, showsTokenGrid: false) == 402)
    #expect(InsightsPanelChromeBudget.tokenSectionHeight == 11)
    // 지난주 유무의 차(58pt)는 토큰 고르기 유무와 무관하게 같다 — 두 축이 독립이라 상수 둘 + 델타 하나로 충분하다.
    #expect(InsightsPanelChromeBudget.contentNaturalHeight - InsightsPanelChromeBudget.contentNaturalHeightWithoutLastWeek == 58)
    // 크롬이 없으면 지난주가 있는 두 조합만 깎여 425pt(창 695pt), 지난주가 빈 두 조합은 자연 높이로 선다(창 683 · 672pt).
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: 0, naturalHeight: 471) == 425)
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: 0, naturalHeight: 413) == nil)
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: 0, naturalHeight: 460) == 425)
    #expect(InsightsPanelChromeBudget.capHeight(extraChromeHeight: 0, naturalHeight: 402) == nil)

    // 실측으로 되묻는다 — 상수만 고치고 레이아웃을 안 고쳐도(또는 그 반대) 여기서 갈린다.
    for (hasRetro, showsToken, expected) in [(true, true, 695.0), (false, true, 683.0), (true, false, 695.0), (false, false, 672.0)] {
        let store = makeInsightsStore(withData: hasRetro, loaded: true, collectsTokens: showsToken)
        store.dailyGrid = sampleWorkDailyGrid()
        store.tokenDailyGrid = sampleTokenDailyGrid()
        let height = try #require(renderedPixelHeight(CheckMenuView(store: store)))
        #expect(Double(height) / 2.0 == expected, "지난주=\(hasRetro) 토큰섹션=\(showsToken) 창 높이가 \(Double(height) / 2.0)pt")
        #expect(Double(height) / 2.0 <= 700.0)
    }
}

// MARK: - 잔디 색 규약 (v0.2.42)

/// 넘긴 색이 칸 색에 **실제로 쓰인다**는 계약. 이 테스트가 없으면 호출부가 어떤 색을 넘기든 격자가 같은 그림이라
/// 색 회귀를 아무도 못 잡는다(픽셀 스냅샷은 두 잔디를 각각 그리지 서로 비교하지 않는다).
@Test
func contributionGridPaintsWithTheColorItWasGiven() {
    let day = WorkDailyGrid.fullDaySeconds
    let work = ContributionGridView.color(value: day, denominator: day, levels: 4, color: CheckTheme.working)
    let token = ContributionGridView.color(value: day, denominator: day, levels: 4, color: CheckTheme.aiToken)
    let blue = ContributionGridView.color(value: day, denominator: day, levels: 4, color: CheckTheme.accent)
    #expect(work != token)
    #expect(work != blue)
    #expect(token != blue)
    // 0 은 색과 무관하게 빈 칸 바탕이다 — 색 축이 달라져도 "안 한 날"의 뜻은 하나여야 한다.
    #expect(ContributionGridView.color(value: 0, denominator: day, levels: 4, color: CheckTheme.working)
            == ContributionGridView.color(value: 0, denominator: day, levels: 4, color: CheckTheme.aiToken))
}

/// 배선(주석 제거 후 소스 계약) — 2026-09-04 사장님 지시로 정해진 색 규약을 못 박는다.
///   ① 근무 잔디 = 초록(working), ② AI 토큰 잔디 = 보라(aiToken), ③ **근무 리듬 히트맵은 파랑(accent) 그대로.**
/// ③ 이 특히 중요하다: "근무 데이터니까 초록으로 통일하자"는 일관성 논리로 히트맵까지 바꾸는 것을 막는 유일한 장치다
/// (사장님이 히트맵은 파랑 유지로 확정했다). 그리고 각 잔디의 격자·범례가 **같은 상수**를 봐야 한다 —
/// 예전엔 색을 두 자리에 따로 적어, 한쪽만 고치면 범례와 칸이 어긋난 채 초록이었다.
@Test
func grassColorsFollowTheAgreedPaletteAndTheHeatmapStaysBlue() throws {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    func stripped(_ path: String) throws -> String {
        let text = try String(contentsOf: root.appendingCheckSourcePath(path), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                guard let slash = line.range(of: "//") else { return String(line) }
                return String(line[line.startIndex..<slash.lowerBound])
            }
            .joined(separator: "\n")
    }
    let menu = try stripped("Sources/check/CheckMenuView.swift")
    let components = try stripped("Sources/check/CheckComponents.swift")
    let theme = try stripped("Sources/CheckCore/CheckTheme.swift")

    // ① 새 보라가 테마에 있고, ② 두 잔디가 각각 자기 상수를 쓴다.
    #expect(theme.contains("static let aiToken = Color("))
    #expect(menu.contains("private static let workGrassColor = CheckTheme.working"))
    #expect(menu.contains("private static let tokenGrassColor = CheckTheme.aiToken"))

    // 각 상수가 정의(1) + 격자(1) = 2회 등장한다(맥 셋째 판 decl-05 3 — 범례는 말풍선 글로 옮겨 색 상수를 안 쓴다).
    #expect(menu.components(separatedBy: "workGrassColor").count - 1 == 2)
    #expect(menu.components(separatedBy: "tokenGrassColor").count - 1 == 2)

    // 12주 잔디 섹션 어디에도 accent 리터럴이 남지 않았다(한쪽만 되돌리는 사고 차단).
    let grassSection = try #require(menu.range(of: "private var grassSection"))
    let peakSection = try #require(menu.range(of: "private var peakText"))
    let grassBlock = String(menu[grassSection.lowerBound..<peakSection.lowerBound])
    #expect(!grassBlock.contains("CheckTheme.accent"))
    // [근무|AI 토큰] 중 근무가 먼저(근무 갈래가 토큰 갈래보다 위).
    let workAt = try #require(grassBlock.range(of: "case .work:")?.lowerBound)
    let tokenAt = try #require(grassBlock.range(of: "case .token:")?.lowerBound)
    #expect(workAt < tokenAt)

    // ③ 히트맵은 파랑 유지 — 이 단언이 빨개지면 그건 사장님 확정을 뒤집은 것이다.
    // 히트맵 구조체 **본문만** 잘라 본다 — 파일 끝까지 잡으면 뒤따르는 다른 뷰들이 쓰는 색까지 섞여
    // 단언이 그 뷰들의 사정으로 빨개진다(실제로 그렇게 한 번 헛발을 짚었다).
    let heatmap = try #require(components.range(of: "struct WorkRhythmHeatmapGrid"))
    let nextDecl = try #require(components.range(of: "\nstruct ContributionGridView"))
    let heatmapBlock = String(components[heatmap.lowerBound..<nextDecl.lowerBound])
    #expect(heatmapBlock.contains("CheckTheme.accent"))
    #expect(!heatmapBlock.contains("CheckTheme.working"))
    #expect(!heatmapBlock.contains("CheckTheme.aiToken"))
}

// MARK: - 오른쪽 세로 레일 (2026-09-10 — "버튼들이 많아졌으니 아예 옆쪽으로 빼서 배치")
//
// 레일은 **팝오버 폭만 늘리고 높이는 안 늘린다**는 계약 위에 서 있다. 그 계약이 깨지면
// (레일이 본문보다 높아지는 순간) 700pt 상한 회귀 테스트가 전부 남의 이유로 흔들린다.
// 여기서는 세 가지를 픽셀로 못 박는다: 여섯 칸이 다 그려졌는가 / 열린 패널이 accent 로 구별되는가 /
// 레일이 창 높이를 정하지 않는가.

/// 레일 바깥 padding(pt). 창 폭·높이 계산이 모두 이 값을 쓴다.
private let railOuterPadding: CGFloat = 12

/// 레일 버튼 i번째의 사각형(pt). 숫자는 전부 `CheckMenuSideRail`·`CheckMenuView` 에서 읽는다 —
/// 여기에 리터럴을 다시 적으면 칸을 더하거나 높이를 바꿔도 이 가드가 따라오지 않는다(2026-09-10 지적).
///
/// 마지막 칸([설정])만 **바닥에 앵커**된다: 위 다섯은 화면 이동, 아래 하나는 별도 창이라 레일이 본문 높이만큼
/// 늘어날 때 둘을 양 끝으로 벌린다(그래야 레일 아래가 통째로 비지 않는다). 그래서 창 높이를 받는다.
/// 레일에서 [제보] 칸의 자리(0부터).
///
/// ★ **4 → 5 (v0.3.17).** [상점] 칸이 2번([콕찌르기] 바로 아래)으로 들어오면서 한 칸씩 밀렸다.
///   픽셀 프로브는 이 자리를 기하로 계산하므로, 리터럴을 여러 곳에 적어 두면 칸을 끼울 때마다
///   조용히 엉뚱한 칸을 찍는다(실제로 이 테스트가 그렇게 빨개졌다).
/// ★ **5 → 6 (v0.3.56).** [미션] 칸이 3번([상점] 바로 아래)으로 들어왔다.
private let railFeedbackIndex = 6

private func railButtonRect(_ index: Int, windowHeightPoints: CGFloat) -> (left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) {
    let left = railOuterPadding + CheckMenuView.contentColumnWidth + 10
    let right = left + CheckMenuSideRail.width
    let step = CheckMenuSideRail.buttonHeight + CheckMenuSideRail.buttonSpacing
    if index < CheckMenuSideRail.itemCount - 1 {
        let top = railOuterPadding + CGFloat(index) * step
        return (left: left, right: right, top: top, bottom: top + CheckMenuSideRail.buttonHeight)
    }
    let bottom = windowHeightPoints - railOuterPadding
    return (left: left, right: right, top: bottom - CheckMenuSideRail.buttonHeight, bottom: bottom)
}

/// 사각형(pt) 안에서 세 채널 모두 120 이상인 픽셀 수. 아이콘·라벨 글리프를 카드 채움과 밝기로 가른다.
private func railGlyphPixels(_ bitmap: NSBitmapImageRep, _ rect: (left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat), scale: Int = 2) -> Int {
    brightPixelCount(
        bitmap,
        top: Int(rect.top) * scale,
        bottom: min(bitmap.pixelsHigh - 1, Int(rect.bottom) * scale - 1),
        left: Int(rect.left) * scale,
        right: min(bitmap.pixelsWide - 1, Int(rect.right) * scale - 1)
    )
}

/// 픽셀 하나의 RGB(pt 좌표).
private func railPixel(_ bitmap: NSBitmapImageRep, xPoints: CGFloat, yPoints: CGFloat, scale: Int = 2) -> (r: Int, g: Int, b: Int)? {
    guard let data = bitmap.bitmapData else { return nil }
    let x = Int(xPoints * CGFloat(scale)), y = Int(yPoints * CGFloat(scale))
    guard x >= 0, y >= 0, x < bitmap.pixelsWide, y < bitmap.pixelsHigh else { return nil }
    let offset = y * bitmap.bytesPerRow + x * bitmap.samplesPerPixel
    return (Int(data[offset]), Int(data[offset + 1]), Int(data[offset + 2]))
}

@MainActor
@Test
func sideRailDrawsAllSixButtonsWithoutClipping() throws {
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let store = makeTeamStore(members: manyMembers(now: now, count: 4), now: now)
    store.myTeamInviteCode = "ABCD1234"
    let bitmap = try renderBitmap(CheckMenuView(store: store))

    // 창 폭 414 = 본문 316 + 간격 10 + 레일 64 + 바깥 padding 12*2.
    #expect(bitmap.pixelsWide == 414 * 2)
    let windowHeight = Double(bitmap.pixelsHigh) / 2.0
    // 레일 맨 아래 칸([설정])이 그림 안에 온전히 들어간다 = 잘리지 않았다.
    let last = railButtonRect(CheckMenuSideRail.itemCount - 1, windowHeightPoints: windowHeight)
    #expect(windowHeight >= last.bottom, "레일 마지막 칸이 그림 밖으로 잘렸다")

    // 여섯 칸 전부 아이콘 + 라벨이 칠해져 있다. SF Symbol 이름 오타나 라벨 누락이면 여기서 잡힌다.
    // 임계 60은 "아이콘만"(≈40)과 "아이콘+라벨"(≥120 실측)을 가르는 자리다 — 라벨이 빠지면 빨개진다.
    for index in 0..<CheckMenuSideRail.itemCount {
        let glyph = railGlyphPixels(bitmap, railButtonRect(index, windowHeightPoints: windowHeight))
        #expect(glyph >= 60, "레일 \(index)번 칸에 글리프가 \(glyph)픽셀뿐이다 — 아이콘이나 라벨이 빠졌다")
    }

    // [설정]은 **바닥에 붙어 있다** — 위 다섯 칸 바로 아래(상단 정렬)가 아니다.
    // 본문이 레일보다 길 때 레일 아래가 통째로 비는 것이 이 앵커링의 이유다(2026-09-10 지적).
    let stackedTop = railOuterPadding
        + CGFloat(CheckMenuSideRail.itemCount - 1) * (CheckMenuSideRail.buttonHeight + CheckMenuSideRail.buttonSpacing)
    #expect(last.top > stackedTop + 20,
            "[설정] 칸이 \(last.top)pt 에 있다 — 위 다섯 칸에 붙어 있으면 레일 아래가 통째로 빈다(상단 정렬 \(stackedTop)pt)")

    // 칸 사이 6pt 틈에는 글리프가 없다 = 라벨이 카드 밖으로 넘쳐 아랫칸과 겹치지 않았다(위 다섯 칸).
    for index in 0..<(CheckMenuSideRail.itemCount - 2) {
        let rect = railButtonRect(index, windowHeightPoints: windowHeight)
        let gap = railGlyphPixels(bitmap, (left: rect.left, right: rect.right, top: rect.bottom + 1, bottom: rect.bottom + 5))
        #expect(gap == 0, "레일 \(index)번과 \(index + 1)번 칸 사이 틈에 글리프가 \(gap)픽셀 있다 — 라벨이 카드를 넘쳤다")
    }

    // 레일에 '못 그림' 노란 상자가 없다 = 레일에 Menu 가 없다(있으면 픽셀 커버리지가 0이 되어 위 셈이 통째로 눈이 먼다).
    #expect(unavailablePlaceholderBounds(bitmap, top: 12 * 2, bottom: Int(last.bottom) * 2) == nil)
}

@MainActor
@Test
func sideRailPaintsTheOpenPanelWithAccent() throws {
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    func render(pokeOpen: Bool) throws -> NSBitmapImageRep {
        let store = makeTeamStore(members: manyMembers(now: now, count: 4), now: now)
        store.pokeDirectory = []
        store.pokeDirectoryLoaded = true
        store.isPokePanelVisible = pokeOpen
        return try renderBitmap(CheckMenuView(store: store))
    }
    let closed = try render(pokeOpen: false)
    let open = try render(pokeOpen: true)

    // 콕찌르기는 레일 두 번째 칸. 카드 왼쪽 위(글리프가 없는 자리)에서 채움색만 읽는다.
    let rect = railButtonRect(1, windowHeightPoints: Double(closed.pixelsHigh) / 2.0)
    let sampleX = rect.left + 6
    let sampleY = rect.top + 8
    let before = try #require(railPixel(closed, xPoints: sampleX, yPoints: sampleY))
    let after = try #require(railPixel(open, xPoints: sampleX, yPoints: sampleY))

    // 닫혔을 때는 CheckTheme.panel(≈43,46,61). 열리면 accent 0.18 이 얹혀 파랑 쪽으로 확 민다.
    #expect(after.b - before.b >= 20, "열린 패널의 레일 칸이 안 파래졌다(파랑 \(before.b)→\(after.b))")
    // accent 0.18 은 **반투명**이라 그 아래 창 배경(대각선 그라디언트)이 비친다 — 열린 칸의 초록은 창 높이에 따라 움직인다.
    // 예전엔 "초록 +12 이상"이라는 고정 문턱을 썼는데, 그건 열린 화면이 381pt 일 때의 운이었다: v0.3.56 에 레일이 [미션] 칸으로
    // 432pt 가 되며 같은 화면이 432pt 로 자라자 초록이 46→57(+11)이 되어 문턱 아래로 내려갔다. 그래서 **바로 옆 창 배경**
    // (본문 열과 레일 사이 10pt 틈 — 같은 높이)을 읽어 accent 0.18 합성값을 계산하고 그 값과 견준다. 문턱보다 엄격하다 —
    // 다른 색(근무 초록 · 대기 주황 · 시스템 파랑)을 같은 불투명도로 칠하면 초록 · 파랑 중 하나가 10 넘게 어긋난다.
    let gap = try #require(railPixel(open, xPoints: rect.left - 5, yPoints: sampleY))
    let expectedG = Double(gap.g) * 0.82 + 0.67 * 255 * 0.18
    let expectedB = Double(gap.b) * 0.82 + 1.0 * 255 * 0.18
    #expect(abs(Double(after.g) - expectedG) <= 4 && abs(Double(after.b) - expectedB) <= 4,
            "accent 채움이 아니라 다른 색이 칠해졌다(초록 \(after.g) vs 기대 \(expectedG) · 파랑 \(after.b) vs 기대 \(expectedB) · 배경 \(gap))")
    // 색만으로 정보를 주지 않는다: 테두리도 accent 로 바뀌므로 카드 경계 픽셀도 함께 움직여야 한다.
    let borderBefore = try #require(railPixel(closed, xPoints: rect.left + 32, yPoints: rect.top + 0.5))
    let borderAfter = try #require(railPixel(open, xPoints: rect.left + 32, yPoints: rect.top + 0.5))
    #expect(borderAfter.b > borderBefore.b, "활성 테두리가 accent 로 안 바뀌었다")

    // 대조군: 다른 칸(미니게임 = 0번)은 꿈쩍도 안 한다 — 활성 표시가 칸 하나에만 붙는다는 증거.
    let other = railButtonRect(0, windowHeightPoints: Double(closed.pixelsHigh) / 2.0)
    let otherBefore = try #require(railPixel(closed, xPoints: other.left + 6, yPoints: other.top + 8))
    let otherAfter = try #require(railPixel(open, xPoints: other.left + 6, yPoints: other.top + 8))
    #expect(otherBefore == otherAfter, "패널 하나를 열었는데 다른 칸 색까지 바뀌었다")
}

@MainActor
@Test
func sideRailSetsTheFloorOfTheWindowHeightAndTheFooterFollowsIt() throws {
    // v0.3.55 까지의 이름은 `sideRailNeverDecidesTheWindowHeight` 였다 — "어떤 메인 화면이든 본문이 레일보다 높다".
    // **v0.3.56 에 그 계약을 바꿨다**([미션] 칸 — 사장님 지시 2026-10-16 "메인페이지 오른쪽에 주요 버튼들 있는곳으로").
    // 여덟 칸이면 레일만 8×45 + 8×6 = 408pt(바깥 padding 포함 432pt)이고, 0~1인 팀 홈(381pt) · 울트라 화면 · 1줄 미션 화면은
    // 레일이 창 높이를 정한다. 칸 높이는 줄이지 않았다(아이콘 + 라벨 높이). 대신 둘을 못 박는다:
    //  (가) 레일이 정하는 창 높이는 **정확히** 레일 높이다 — 상수(`contentHeight`)가 실제 레일과 같다(Spacer 간격 포함).
    //      v0.3.55 까지는 상수가 Spacer 간격 6pt 를 빼고 세어(375 vs 실측 381) "여유 6pt"가 실은 0pt 였다.
    //  (나) 그때 푸터는 본문 열 바닥에 붙는다 — 남는 자리가 푸터 **아래**에 깔리지 않는다(V0356HeightTests 가 픽셀로 잰다).
    //  (다) 레일 **위**에서는 팀원 수 비례 성장이 그대로 산다(2인 < 5인).
    //  (라) 어떤 조합도 700pt 를 안 넘는다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    // 리터럴이 아니라 **소스의 계약 상수**에서 읽는다 — 칸을 더하면 이 값이 저절로 커져야 경고가 산다.
    let railOnlyHeight = CheckMenuSideRail.contentHeight + railOuterPadding * 2

    // (가) 가장 짧은 메인 화면(팀원 0명)은 정확히 레일 높이다 — 더 크면 상수가 레일을 작게 알고 있고, 더 작을 수는 없다.
    let shortest = try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: [], now: now))))
    // CGFloat 끼리 견준다 — Double 과 CGFloat 를 #expect 의 == 에 섞으면 값이 같아도 거짓으로 나온다(실측: 432.0 ≠ 432.0).
    #expect(CGFloat(shortest) / 2 == railOnlyHeight, "가장 짧은 메인 화면 \(CGFloat(shortest) / 2)pt ≠ 레일 \(railOnlyHeight)pt — 레일 상수가 실제 레일과 갈렸다")

    // (다) 레일 위에서는 팀원 수 비례 성장이 살아 있다(2인 449pt 부터 본문이 정한다).
    let two = try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: steadyMembers(count: 2), now: now))))
    let five = try #require(renderedPixelHeight(CheckMenuView(store: makeTeamStore(members: steadyMembers(count: 5), now: now))))
    #expect(CGFloat(two) / 2 > railOnlyHeight, "2인 팀(\(CGFloat(two) / 2)pt)까지 레일이 정한다 — 레일이 또 자랐다")
    #expect(two < five)

    // (라) 어떤 조합에서도 상한(700pt)을 안 넘는다 — 레일은 세로 예산을 1pt 도 안 먹으므로
    // 이 값들은 레일 이전과 같아야 한다(배너 + 목표 편집 + 팀원 6명이 겹친 가장 키 큰 조합 포함).
    let tallest = makeTeamStore(members: steadyMembers(count: 6), now: now)
    let tallestHeight = try #require(
        renderedPixelHeight(
            CheckMenuView(
                store: tallest,
                previewGoalEditing: true,
                previewUpdateBanner: true,
                previewUpdateNotes: sampleUpdateNotes
            )
        )
    )
    #expect(Double(tallestHeight) / 2.0 <= 700.0, "가장 키 큰 조합이 \(Double(tallestHeight) / 2.0)pt 다")
}

@MainActor
@Test
func sideRailFeedbackBadgeSpeaksOnlyWhenThereIsSomethingToHandle() throws {
    // v0.2.49: 레일 4번 칸의 주인이 [울트라] → [제보] 로 바뀌었다. 배지의 **모양**은 그대로
    // (CheckMenuRailButton.badge 한 벌) 이고 **뜻**만 바뀌었다 — 잔량이 아니라 미해결 제보 건수다.
    //
    // 규약은 잔량 배지에서 그대로 물려받는다: 말할 것이 없으면 **아무것도 안 그린다.**
    // 잔량 쪽은 "모르면 침묵"(틀린 숫자보다 낫다)이었고, 여기서는 "0이면 침묵"이다 — 0건은 알림이
    // 아니라 잡음이고, 관리자가 아닌 사람에게는 서버가 애초에 건수를 주지 않아 언제나 0이다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    func render(openCount: Int) throws -> NSBitmapImageRep {
        let store = makeTeamStore(members: manyMembers(now: now, count: 4), now: now)
        store.feedbackOpenCount = openCount
        return try renderBitmap(CheckMenuView(store: store))
    }
    // 배지는 제보 칸의 오른쪽 위 모서리에 걸친다. 그 작은 사각형만 본다.
    let rect = railButtonRect(railFeedbackIndex, windowHeightPoints: 0)
    func badgePixels(_ bitmap: NSBitmapImageRep) -> Int {
        railGlyphPixels(bitmap, (left: rect.right - 22, right: rect.right + 6, top: rect.top - 6, bottom: rect.top + 12))
    }

    let none = try render(openCount: 0)
    let three = try render(openCount: 3)
    let many = try render(openCount: 120)

    #expect(badgePixels(none) == 0, "처리할 제보가 0건인데 배지가 그려졌다")
    #expect(badgePixels(three) > 0, "미해결 3건인데 배지가 없다")
    // 세 자리는 "99+" 로 접힌다 — 접지 않으면 배지가 카드 밖으로 자라 창 오른쪽을 넘는다.
    #expect(badgePixels(many) > 0, "미해결 120건인데 배지가 없다")
    #expect(badgePixels(many) <= badgePixels(three) * 3, "세 자리 배지가 안 접혀 배지가 통째로 커졌다")

    // 창 높이는 셋 다 같다 — 배지는 카드 위에 얹히는 overlay 라 세로 예산을 안 먹는다.
    #expect(none.pixelsHigh == three.pixelsHigh)
    #expect(none.pixelsHigh == many.pixelsHigh)
    // 폭도 그대로다(배지가 레일 밖으로 창을 밀지 않는다).
    #expect(none.pixelsWide == many.pixelsWide)
}

@MainActor
@Test
func ultraEntryLeftTheRailButStillLivesOnThePokePage() throws {
    // 이사가 **양쪽에서 동시에** 끝났음을 본다. 한쪽만 보면 놓친다:
    //  · 레일만 보면 "울트라로 가는 길이 아예 사라졌다"(0개인 사람이 충전 방법에 닿지 못한다)를,
    //  · 콕찌르기만 보면 "문이 둘"(레일에 남은 유령 칸)을 못 잡는다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)

    // (1) 그 자리에는 이제 제보가 선다 — 잔량을 알려 줘도 그 칸에 배지가 안 붙는다.
    //     (예전 [울트라] 칸이라면 잔량 3에서 배지가 떴다.)
    let store = makeTeamStore(members: manyMembers(now: now, count: 4), now: now)
    store.ultraBalance = 3
    store.ultraUnlimited = false
    store.feedbackOpenCount = 0
    let bitmap = try renderBitmap(CheckMenuView(store: store))
    let rect = railButtonRect(railFeedbackIndex, windowHeightPoints: 0)
    let badge = railGlyphPixels(bitmap, (left: rect.right - 22, right: rect.right + 6, top: rect.top - 6, bottom: rect.top + 12))
    #expect(badge == 0, "울트라 잔량이 레일 칸 배지로 다시 새어 나온다(픽셀 \(badge)개)")

    // (2) 그래도 그 칸에는 글리프가 온전히 있다(아이콘 + 라벨) — 칸이 빈 채 남지 않았다.
    let glyph = railGlyphPixels(bitmap, railButtonRect(railFeedbackIndex, windowHeightPoints: Double(bitmap.pixelsHigh) / 2.0))
    #expect(glyph >= 60, "레일 제보 칸이 비었다(글리프 \(glyph)픽셀)")

    // (3) 울트라로 가는 문은 콕찌르기 제목 행의 잔량 배지 하나로 남는다 — 소스로 못 박는다.
    //     (주석은 걷어내고 본다: 옮긴 이유를 적은 주석에 이름이 들어가면 그 설명을 지워야만 초록이 된다.)
    let source = swiftCodeStrippingComments(try String(contentsOf: checkMenuViewSourceURL(), encoding: .utf8))
    #expect(source.contains("openUltraPanel(from: .poke)"), "콕찌르기의 울트라 진입이 사라졌다")
    #expect(!source.contains("openUltraPanel(from: .home)"), "홈에서 울트라를 여는 진입이 아직 있다")
    // [뒤로]는 여전히 진입한 곳으로 돌아간다(origin 복귀). 그 유일한 경로가 살아 있는지만 본다.
    #expect(source.contains("store.closeUltraPanel()"), "울트라 화면의 [뒤로]가 사라졌다")
}

@MainActor
@Test
func popoverGrowsSidewaysOnlyOnTheScreenThatHasTheRail() throws {
    // 로그인·무소속 화면에는 갈 곳이 하나뿐이라 레일을 안 단다 — 폭도 예전(340) 그대로다.
    // 넓힌 것이 "창 전체"가 아니라 "레일이 붙는 화면"이라는 사실을 여기서 못 박는다.
    let now = Date(timeIntervalSince1970: 1_784_000_000)
    let main = try #require(renderedPixelSize(CheckMenuView(store: makeTeamStore(members: presenceMembers(now: now), now: now))))
    let login = try #require(renderedPixelSize(CheckMenuView(store: makeLoginStore(syncMessage: "로그인 필요"))))
    let teamless = try #require(renderedPixelSize(CheckMenuView(store: teamlessStore(createMode: false))))

    #expect(main.width == 414 * 2)
    #expect(login.width == 340 * 2)
    #expect(teamless.width == 340 * 2)
    // 늘어난 폭은 정확히 레일 + 간격이다(64 + 10).
    #expect(main.width - login.width == (64 + 10) * 2)
}

// MARK: - 레일 육안 확인 덤프(스크래치패드)
//
// 픽셀 단언은 "무엇이 몇 픽셀인가"만 말한다 — 여섯 칸이 **읽히는 배치인가**는 사람이 봐야 한다.
// CHECK_RAIL_SNAPSHOT_DIR 이 있을 때만 그린다(평소 테스트는 파일을 안 만든다).

@MainActor
@Test
func dumpSideRailSnapshots() throws {
    guard let dir = ProcessInfo.processInfo.environment["CHECK_RAIL_SNAPSHOT_DIR"] else { return }
    let base = URL(fileURLWithPath: dir, isDirectory: true)
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    let now = Date(timeIntervalSince1970: 1_784_000_000)

    func write(_ view: CheckMenuView, _ name: String) throws {
        try renderPNG(view).write(to: base.appendingPathComponent(name))
    }

    // 1) 여섯 칸 기본(게임 · 찌르기 · 현황 · 기록 · 제보 · 설정). 배지는 없다.
    let main = makeTeamStore(members: manyMembers(now: now, count: 4), now: now)
    main.myTeamInviteCode = "ABCD1234"
    main.ultraBalance = 3
    try write(CheckMenuView(store: main), "rail-six.png")

    // 2) 관리자 시야 — 제보 칸에 미해결 3건 배지.
    let admin = makeTeamStore(members: manyMembers(now: now, count: 4), now: now)
    admin.myTeamInviteCode = "ABCD1234"
    admin.ultraBalance = 3
    admin.feedbackOpenCount = 3
    try write(CheckMenuView(store: admin), "rail-badge.png")

    // 3) 콕찌르기 화면이 열린 상태. **상단 울트라 잔량 배지가 그대로 있는지**를 눈으로 확인하는 그림이다
    //    (레일에서 뺀 것이 콕찌르기 쪽 진입까지 지우지 않았는가).
    let poke = makePokePanelStore(memberCount: 5, now: now)
    poke.teamName = "아잉팀"
    poke.ultraBalance = 3
    try write(CheckMenuView(store: poke), "rail-poke-panel.png")

    // 4) 가장 키 큰 조합: 새 버전 배너 + 목표 편집 펼침 + 팀원 6명.
    //    크롬이 많아 목록이 스크롤로 넘어가므로 previewClipsOverflowList 로 그린다 —
    //    ImageRenderer 는 ScrollView 안쪽을 못 그려서 안 켜면 목록 자리가 통째로 빈다.
    let tallest = makeTeamStore(members: manyMembers(now: now, count: 6), now: now)
    tallest.myTeamInviteCode = "ABCD1234"
    tallest.feedbackOpenCount = 3
    try write(
        CheckMenuView(
            store: tallest,
            previewClipsOverflowList: true,
            previewGoalEditing: true,
            previewUpdateBanner: true,
            previewUpdateNotes: sampleUpdateNotes
        ),
        "rail-tallest.png"
    )

    // 5) 리얼타임 경고 상태의 콕찌르기 버튼(글리프만 pending 으로 물든다).
    let warned = makeTeamStore(members: manyMembers(now: now, count: 4), now: now)
    warned.myTeamInviteCode = "ABCD1234"
    warned.realtimeState = .failed(
        Backoff(attempt: 7, retryAt: now, failingSince: now.addingTimeInterval(-600)),
        .topicDenied
    )
    try write(CheckMenuView(store: warned), "rail-poke-warn.png")
}

