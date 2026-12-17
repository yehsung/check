import Foundation

/// 위젯이 읽는 **유일한 모양**(SPEC-ios §4). 앱이 데이터를 받을 때마다 App Group `widget-snapshot.json` 에 쓴다.
///
/// 규칙
/// - 위젯은 네트워크를 쓰지 않고 이 파일만 그린다(토큰 갱신 금지 — R5). 할 일 체크만 예외(`TodoSharedFile` + 인텐트).
/// - **더하기만 한다.** 새 필드는 옵셔널로 더하고 `version` 을 올리지 않는다. 뜻이 바뀌는 변경만 version 을 올린다.
///   디코드는 모든 필드를 관대하게 읽는다(없는 칸은 기본값, 모르는 칸은 무시) — 앱과 위젯은 같은 번들로 나가지만
///   업데이트 직후 옛 앱이 쓴 파일을 새 위젯이(또는 반대로) 읽는 창이 실재한다.
/// - 파일이 없으면 = 로그아웃 상태(위젯: "앱에서 로그인해 주세요"). 로그아웃은 파일을 지운다.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    /// 이 코드가 쓰는 판. 읽을 때는 1 이상이면 받는다(뜻이 바뀐 판이 생기면 그때 상한을 둔다).
    public static let currentVersion = 1

    public var version: Int
    /// 앱이 이 스냅샷을 만든 시각. 위젯 오른쪽 아래 "N분 전".
    public var generatedAt: Date
    /// 내 상태. 아직 못 받았으면 nil(지금 탭이 한 번이라도 불러오기 전).
    public var me: Me?
    /// 지금 근무 중인 사람(우리 팀 먼저 정렬해 쓴다).
    public var working: [WorkingPerson]
    /// 오늘 할 일 앞부분(위젯 medium 3개 · large 6개를 그릴 만큼).
    public var todosPreview: [TodoPreview]
    /// 착용 캐릭터 id(서버 `profiles.character` 를 이 빌드가 아는 id 로 접은 값 — 기본은 "aing"). nil = 아직 모른다(옛 스냅샷 포함).
    /// **읽을 때는 `resolvedCharacterID`** — 모르는 id·nil 은 아잉으로 선다. `me` 와 따로 둔다: 지금 탭이 `me` 를 통째로 갈아 끼워도
    /// 착용값이 지워지지 않게(착용값은 나 탭이 알아 오고, 쓰는 주체는 여전히 지금 탭 하나다).
    public var characterID: String?
    /// AI 구독 리밋(v0.3.45 — 새 축). nil = 아직 못 받았다(옛 스냅샷 포함) → 리밋 위젯은 "앱을 열면 채워져요".
    ///
    /// ★ **`Me` 안이 아니라 최상위에 있는 이유**: `NowStore` 는 `snapshot.me == NowStore.widgetNoTeamMe`(모든 칸이 0 인 `Me`)로
    /// '소속 없음'을 판정한다. `Me` 에 칸이 하나 늘면 그 센티넬 비교가 리밋 값에 흔들려, 소속 없는 사용자에게
    /// "맥 앱에서 팀에 참여하면 보여요"가 새거나 반대로 안 나온다. 리밋은 팀과 아무 상관이 없으므로 **다른 칸**이다.
    public var aiLimits: AILimitPanel?
    /// 〔1.0.20〕 그룹 화면이 열린 계정(group 모드)인가 — 위젯 글자 '우리 팀 · 다른 팀'을 '우리 그룹 · 다른 그룹'으로. nil = 옛 스냅샷 · legacy(지금 글자).
    public var groupWording: Bool?

    public init(
        version: Int = WidgetSnapshot.currentVersion,
        generatedAt: Date,
        me: Me? = nil,
        working: [WorkingPerson] = [],
        todosPreview: [TodoPreview] = [],
        characterID: String? = nil,
        aiLimits: AILimitPanel? = nil,
        groupWording: Bool? = nil
    ) {
        self.version = version
        self.generatedAt = generatedAt
        self.me = me
        self.working = working
        self.todosPreview = todosPreview
        self.characterID = characterID
        self.aiLimits = aiLimits
        self.groupWording = groupWording
    }

    /// 위젯이 세울 캐릭터 id — 이 빌드에 초상이 없는 id·nil 은 아잉(맥 `CharacterSyncDecision` 과 같은 접기).
    public var resolvedCharacterID: String {
        AingCharacterArt.resolvedID(characterID)
    }

    /// 내 근무 상태(위젯 초상 표정·링). 옛 스냅샷은 `working` 깃발만 있다 — 그때는 근무 중/안 함 둘로 읽는다.
    public enum WorkState: String, Codable, Equatable, Sendable, CaseIterable {
        /// 맥에서 근무 중(신호 신선).
        case working
        /// 근무 중인데 맥 신호가 끊겼다(90초 넘게 — 코어 `MemberPresence.staleWorking`).
        case disconnected
        /// 근무 안 함.
        case off
    }

    public struct Me: Codable, Equatable, Sendable {
        /// 맥에서 근무 중인가(서버 세션 기준).
        public var working: Bool
        /// 근무 중이면 서버 세션 시작 시각 — 위젯이 `Text(timerInterval:)` 로 스스로 센다.
        public var sessionStartedAt: Date?
        /// 스냅샷 시각 기준 오늘 누적 초(진행 중 세션 포함).
        public var todaySeconds: Int
        /// 스냅샷 시각 기준 이번 주 누적 초.
        public var weekSeconds: Int
        /// 팀 1인당 주간 목표(시간).
        public var goalHours: Int
        /// 근무 상태 3갈래. nil = 옛 스냅샷(이 칸이 없다) · 이 빌드가 모르는 값 — **읽을 때는 `resolvedStatus`**.
        public var status: WorkState?
        /// 〔1.0.24 · F10〕 true = 그룹 없이 혼자 근무하는 사람(목표 없음) — 목표 0 이어도 '소속 없음'이 아니다. 오늘 · 이번 주만 그린다.
        /// nil = 옛 스냅샷 · 목표 있음.
        public var noGoal: Bool?
        /// 〔1.0.27 · 5번〕 근무 중이면 위젯이 늦어도 이 시각까지만 센다 — 폰이 연 근무의 다음 확인 시각 + 10분(그 뒤 서버가 끝낸다).
        /// nil = 맥 · PC 근무 · 모름 · 옛 스냅샷 → 위젯이 스냅샷 뒤 2시간 30분에서 멈춘다(`AingWidgetMe`).
        public var tickUntil: Date?

        public init(working: Bool, sessionStartedAt: Date?, todaySeconds: Int, weekSeconds: Int, goalHours: Int, status: WorkState? = nil,
                    noGoal: Bool? = nil, tickUntil: Date? = nil) {
            self.working = working
            self.sessionStartedAt = sessionStartedAt
            self.todaySeconds = todaySeconds
            self.weekSeconds = weekSeconds
            self.goalHours = goalHours
            self.status = status
            self.noGoal = noGoal
            self.tickUntil = tickUntil
        }

        /// 상태 칸이 있으면 그 값, 없으면 `working` 깃발로(근무 중 / 안 함). 상태가 `working` 깃발과 어긋나면 깃발을 믿는다
        /// (깃발은 옛 판부터 늘 써 온 칸이다 — 근무 안 함인데 "연결 끊김"을 그리지 않는다).
        public var resolvedStatus: WorkState {
            guard working else { return .off }
            return status == .disconnected ? .disconnected : .working
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            working = (try? c.decodeIfPresent(Bool.self, forKey: .working)) ?? false
            sessionStartedAt = try? c.decodeIfPresent(Date.self, forKey: .sessionStartedAt)
            todaySeconds = max(0, (try? c.decodeIfPresent(Int.self, forKey: .todaySeconds)) ?? 0)
            weekSeconds = max(0, (try? c.decodeIfPresent(Int.self, forKey: .weekSeconds)) ?? 0)
            goalHours = (try? c.decodeIfPresent(Int.self, forKey: .goalHours)) ?? 0
            // 모르는 문자열(다음 판이 더한 상태)은 nil — 깃발로 읽는다.
            status = (try? c.decodeIfPresent(String.self, forKey: .status)).flatMap(WorkState.init(rawValue:))
            noGoal = (try? c.decodeIfPresent(Bool.self, forKey: .noGoal)) ?? nil
            tickUntil = (try? c.decodeIfPresent(Date.self, forKey: .tickUntil)) ?? nil
        }
    }

    public struct WorkingPerson: Codable, Equatable, Sendable, Identifiable {
        public var id: String { "\(teammate ? "t" : "o"):\(name):\(startedAt?.timeIntervalSince1970 ?? 0)" }
        public var name: String
        /// 센터 서버값("seoul"/"busan"). 모르면 nil(배지 없음 — 코어 `CenterLabel` 규칙).
        public var center: String?
        /// 우리 팀인가. 다른 팀 사람은 경과 시간을 모른다(서버가 주지 않는다 — startedAt nil).
        public var teammate: Bool
        public var startedAt: Date?
        /// 얼굴에 그릴 착용 캐릭터 id(앱의 캐릭터 한 표가 접은 값 — 착용값 null 은 이미 "aing"). nil = 모른다 → 이니셜
        /// (옛 스냅샷 · 표를 아직 못 받음 · 앱이 모르는 캐릭터). 위젯은 사진을 그리지 않으므로(네트워크 없음) 사진을 올린 사람도
        /// 앱의 '사진을 못 불러왔을 때'와 같이 캐릭터로 선다. **읽을 때는 `knownCharacterID`** — 이 빌드에 초상이 없는 id 는 이니셜이다
        /// (내 초상 `resolvedCharacterID` 처럼 아잉으로 접지 않는다 — 남에게 틀린 캐릭터를 입히지 않는다).
        public var characterID: String?

        public init(name: String, center: String?, teammate: Bool, startedAt: Date?, characterID: String? = nil) {
            self.name = name
            self.center = center
            self.teammate = teammate
            self.startedAt = startedAt
            self.characterID = characterID
        }

        /// 위젯이 이 사람 얼굴에 세울 캐릭터. nil 이면 이니셜 원.
        public var knownCharacterID: String? {
            guard let trimmed = characterID?.trimmingCharacters(in: .whitespacesAndNewlines),
                  AingCharacterArt.drawableIDs.contains(trimmed) else { return nil }
            return trimmed
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "사용자"
            center = try? c.decodeIfPresent(String.self, forKey: .center)
            teammate = (try? c.decodeIfPresent(Bool.self, forKey: .teammate)) ?? false
            startedAt = try? c.decodeIfPresent(Date.self, forKey: .startedAt)
            // 칸이 없거나(옛 앱이 쓴 스냅샷) 타입이 어긋나면 nil — 이니셜로 선다(더하기만 하는 규칙).
            characterID = try? c.decodeIfPresent(String.self, forKey: .characterID)
        }
    }

    public struct TodoPreview: Codable, Equatable, Sendable, Identifiable {
        /// 할 일 id(UUID 문자열). 위젯 체크 인텐트가 이 id 로 할 일 파일을 고친다.
        public var id: String
        public var title: String
        public var isCompleted: Bool
        /// 이월 일수(0 = 오늘 만든 것). "어제"/"3일 전" 배지.
        public var carryOverDays: Int

        public init(id: String, title: String, isCompleted: Bool, carryOverDays: Int = 0) {
            self.id = id
            self.title = title
            self.isCompleted = isCompleted
            self.carryOverDays = carryOverDays
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
            isCompleted = (try? c.decodeIfPresent(Bool.self, forKey: .isCompleted)) ?? false
            carryOverDays = max(0, (try? c.decodeIfPresent(Int.self, forKey: .carryOverDays)) ?? 0)
        }
    }

    // MARK: - AI 리밋(v0.3.45 — 토큰 축과 다른 새 축)

    /// 리밋 칸 하나(제공자 하나). **맥이 읽어 서버에 올린 숫자**를 폰이 받아 그대로 싣는다.
    ///
    /// ★ 담는 것은 **절대 시각**뿐이다(`resetsAt`) — "남은 초"처럼 매초 바뀌는 수를 싣으면 `WidgetSnapshotWriter` 의
    /// 중복 제거(같은 값이면 파일·새로고침을 건드리지 않는다)가 무력화돼 60초마다 파일을 다시 쓰고 위젯 예산을 태운다.
    /// 남은 시간은 위젯이 칸 시각으로 **투영**한다.
    ///
    /// ★ `provider` 가 **문자열**인 이유: 이 모듈(CheckMobileShared)은 `CheckCore` 를 링크하지 않는다(Package.swift —
    /// 의존 0건). 열거값은 읽는 쪽(CheckWidgetsKit)이 접고, **모르는 값은 버린다**(지어내 'claude' 로 접으면 남의
    /// 사용률이 내 Claude 줄에 그려진다 — 열거값 확장 함정).
    public struct AILimitRow: Codable, Equatable, Sendable, Identifiable {
        public var id: String { provider }
        /// 서버 컬럼 값("claude" · "codex" · "antigravity").
        public var provider: String
        /// 5시간 창에서 **쓴** 비율 0…100. nil = 그 창이 없다(플랜·크레딧에 따라 실제로 없다 — 0 으로 지어내지 않는다).
        public var fiveHourPercent: Double?
        public var fiveHourResetsAt: Date?
        public var weeklyPercent: Double?
        public var weeklyResetsAt: Date?
        /// 맥이 제공자에게서 값을 받은 시각. 위젯의 신선도·하한 판정이 이 값으로 선다.
        public var observedAt: Date

        public init(
            provider: String,
            fiveHourPercent: Double? = nil,
            fiveHourResetsAt: Date? = nil,
            weeklyPercent: Double? = nil,
            weeklyResetsAt: Date? = nil,
            observedAt: Date
        ) {
            self.provider = provider
            self.fiveHourPercent = fiveHourPercent
            self.fiveHourResetsAt = fiveHourResetsAt
            self.weeklyPercent = weeklyPercent
            self.weeklyResetsAt = weeklyResetsAt
            self.observedAt = observedAt
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            provider = try c.decode(String.self, forKey: .provider)
            observedAt = try c.decode(Date.self, forKey: .observedAt)
            fiveHourPercent = try? c.decodeIfPresent(Double.self, forKey: .fiveHourPercent)
            fiveHourResetsAt = try? c.decodeIfPresent(Date.self, forKey: .fiveHourResetsAt)
            weeklyPercent = try? c.decodeIfPresent(Double.self, forKey: .weeklyPercent)
            weeklyResetsAt = try? c.decodeIfPresent(Date.self, forKey: .weeklyResetsAt)
        }
    }

    /// 리밋 칸 + **기존 토큰 사용량**(2026-10-07 사용자 결정: 폰·위젯은 둘을 함께 보여 준다).
    /// 토큰 수는 리밋과 **다른 축**이다(우리가 센 누적 개수 vs 제공자가 센 창 사용률) — 한 칸에 섞지 않고 나란히 둔다.
    public struct AILimitPanel: Codable, Equatable, Sendable {
        /// 보일 제공자들(미연동은 폰이 이미 걸렀다). 비어 있으면 위젯은 "앱을 열면 채워져요".
        ///
        /// ★ v0.3.47 부터 이 목록은 **맥 한 대의 것**이다(메인 맥 — 폰이 골라 싣는다). 그 전에는 "제공자당
        ///   가장 최신 행"이라 맥 두 대의 값이 한 목록에 섞였고, 그래서 맥 A 에서 끈 제공자가 맥 B 의 더 새로운
        ///   행에 밀려 **되살아났다**. 섞지 않으면 그 거짓이 사라진다(근거: `AILimitsStore.widgetPanel`).
        public var providers: [AILimitRow]
        /// 이 목록이 어느 맥의 것인가(v0.3.47). **nil = 맥이 한 대뿐이다** → 위젯은 이름을 적지 않는다
        /// (혼자 쓰는 사람에게 군더더기를 보이지 않는다 — 2026-10-08 사용자 결정). 옛 스냅샷도 nil 이다.
        ///
        /// ★ 이름은 **폰이 정한다**(`AILimitDeviceRoster.displayNames`) — 같은 이름이 둘이면 뒤에 식별자
        ///   조각이 붙은 값이 이미 들어 있다. 위젯은 받은 글자를 그대로 적는다(가르는 규칙이 두 벌이 되면
        ///   폰 카드와 위젯이 같은 맥을 다른 이름으로 부른다).
        /// ★ 이 칸은 **합친 한 글자**(`Mac mini (A1B2)`)다 — 소리(보이스오버)와 옛 위젯이 읽는 값이라 그대로 둔다.
        ///   그리는 쪽은 꼬리를 따로 세워야 하므로 꼬리만 `deviceNameTail` 에 한 번 더 싣는다.
        public var deviceName: String?
        /// `deviceName` 에 붙은 **겹침 꼬리**(`A1B2` — 괄호 없이). nil = 이름이 겹치지 않는다(또는 옛 스냅샷).
        ///
        /// ## 왜 따로 싣나 (v0.3.47 P2 — 위젯 머리글)
        /// 위젯은 맥 **한 대**만 그리므로 "이 숫자가 어느 쌍둥이 것인지"를 말하는 글자가 꼬리 하나뿐이다. 그런데
        /// 합친 글자를 한 `Text` 에 말줄임으로 그리면 상한 길이(64 스칼라) 쌍둥이에서 **꼬리부터 먹혀** 두 머리글이
        /// 글자 그대로 같아진다. 그래서 위젯도 폰 카드처럼 이름은 잘리게, 꼬리는 `fixedSize` 로 세운다 — 그러려면
        /// 어디까지가 꼬리인지 알아야 하고, 그 경계를 아는 쪽은 이름을 정한 폰뿐이다(위젯이 괄호를 찾아 자르면
        /// 이름 자체에 괄호가 든 맥에서 틀린다).
        ///
        /// 옵셔널로 **더하기만** 했다(`version` 그대로). 이 칸이 없는 파일은 지금처럼 합친 글자 하나로 그린다.
        public var deviceNameTail: String?
        /// 오늘(KST) 쓴 AI 토큰. nil = 모른다(수집을 껐거나 아직 못 받았다) → 위젯이 그 줄을 **그리지 않는다**(0 은 거짓이다).
        ///
        /// ★ 토큰은 **합산 유지**다(2026-10-08 사용자 결정) — 리밋만 메인 맥을 따른다. 그래서 이 칸은
        ///   `deviceName` 이 가리키는 맥의 것이 아니라 **계정 전체**의 수다(순위표와 같은 장부).
        public var todayTokens: Int?
        /// 최근 12주 합(나 탭 잔디와 같은 창).
        public var recentTokens: Int?

        public init(
            providers: [AILimitRow],
            deviceName: String? = nil,
            deviceNameTail: String? = nil,
            todayTokens: Int? = nil,
            recentTokens: Int? = nil
        ) {
            self.providers = providers
            self.deviceName = deviceName
            self.deviceNameTail = deviceNameTail
            self.todayTokens = todayTokens
            self.recentTokens = recentTokens
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            // 칸 하나가 깨져도 나머지 제공자를 살린다(위젯이 통째로 비는 것보다 낫다 — `working` 과 같은 규약).
            providers = (try? c.decodeIfPresent(LossyArray<AILimitRow>.self, forKey: .providers))?.elements ?? []
            // ★ 이 줄을 빼먹으면 **컴파일은 통과하고** 파일에 이름이 있어도 영원히 nil 이다(멤버와이즈 왕복
            //   테스트만으론 초록인 채 위젯 머리에 맥 이름이 안 뜬다 — `aiLimits` 칸이 밟은 그 함정).
            deviceName = (try? c.decodeIfPresent(String.self, forKey: .deviceName))
                .flatMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .flatMap { $0.isEmpty ? nil : $0 }
            // ★ 같은 함정이 이 칸에도 있다 — 줄을 빼먹으면 컴파일은 통과하고 꼬리는 영원히 nil 이라, 위젯 머리는
            //   소리 없이 합친 글자 한 줄로 돌아가 상한 길이 쌍둥이를 다시 못 가른다(생 JSON 테스트가 지킨다).
            deviceNameTail = (try? c.decodeIfPresent(String.self, forKey: .deviceNameTail))
                .flatMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .flatMap { $0.isEmpty ? nil : $0 }
            todayTokens = (try? c.decodeIfPresent(Int.self, forKey: .todayTokens)).flatMap { $0 }.map { max(0, $0) }
            recentTokens = (try? c.decodeIfPresent(Int.self, forKey: .recentTokens)).flatMap { $0 }.map { max(0, $0) }
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        generatedAt = try c.decode(Date.self, forKey: .generatedAt)
        me = try? c.decodeIfPresent(Me.self, forKey: .me)
        // 칸 하나가 깨져도 스냅샷 전체를 버리지 않는다 — 원소 단위로 건너뛴다(위젯이 통째로 비는 것보다 낫다).
        working = (try? c.decodeIfPresent(LossyArray<WorkingPerson>.self, forKey: .working))?.elements ?? []
        todosPreview = (try? c.decodeIfPresent(LossyArray<TodoPreview>.self, forKey: .todosPreview))?.elements ?? []
        characterID = try? c.decodeIfPresent(String.self, forKey: .characterID)
        // ★ 이 줄을 빼먹으면 **컴파일은 통과하고** 파일에 값이 있어도 영원히 nil 이다(멤버와이즈 왕복 테스트만으론
        //   초록인 채 위젯에 아무것도 안 뜬다). 생 JSON 호환 테스트가 이 줄을 지킨다(`WidgetAILimitsTests`).
        aiLimits = try? c.decodeIfPresent(AILimitPanel.self, forKey: .aiLimits)
        // 〔1.0.20〕 같은 함정 — 이 줄이 없으면 group 모드 글자가 위젯에 영원히 안 뜬다(`V1020GroupWordingTests` 생 JSON 왕복이 지킨다).
        groupWording = (try? c.decodeIfPresent(Bool.self, forKey: .groupWording)) ?? nil
    }
}

/// 원소 하나가 깨져도 나머지를 살리는 배열 디코드.
struct LossyArray<Element: Decodable>: Decodable {
    var elements: [Element]

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var out: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                out.append(element)
            } else {
                _ = try? container.decode(Skip.self)
            }
        }
        elements = out
    }

    private struct Skip: Decodable {}
}

/// 스냅샷 파일 읽고 쓰기(순수 I/O). 날짜는 epoch ms 정수로 쓴다 — 기기 로캘·포맷과 무관하고 왕복이 정확하다.
public enum WidgetSnapshotCodec {
    public static func encode(_ snapshot: WidgetSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot)
    }

    /// 못 읽으면 nil(= 위젯은 로그아웃 화면). version 이 1 미만이거나 없으면 nil.
    public static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data), snapshot.version >= 1 else {
            return nil
        }
        return snapshot
    }

    public static func read(from url: URL) -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    /// 원자적으로 쓴다(위젯이 반쯤 쓰인 파일을 읽지 않게).
    public static func write(_ snapshot: WidgetSnapshot, to url: URL) throws {
        let data = try encode(snapshot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    public static func remove(at url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
