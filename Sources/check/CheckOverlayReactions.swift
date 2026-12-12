import AppKit
import Foundation
import Metal
import MetalKit
import Observation
import SceneKit
import CheckCore

/// 아잉 캐릭터의 "생명력" 리액션 종류. 원본 모델에 리깅/클립이 없으므로 전부 프로그래매틱
/// (SCNAction squash & stretch 계열)으로 표현한다. 한 번에 하나만 재생하며, 재생 중 낮은 우선순위
/// 요청은 무시한다(우선순위: hit·출퇴근·화들짝 > 마일스톤 > 인사 > 졸기).
///
/// `drowsy` 는 일회성 재생이 아니라 지속 상태(sleeping)로의 진입 요청이다(엔진이 State.sleeping 으로 전이).
/// 잠에서 깨는 `wake` 는 자는 중 클릭으로만 발화한다.
enum ReactionKind: Equatable {
    /// 패널을 때렸을 때(전역 클릭이 패널 프레임 안).
    case hit
    /// 근무 시작(패널 표시 직후) — 폴짝 점프 + y축 360° 스핀.
    case commuteStart
    /// 근무 종료 — 앞으로 꾸벅 인사 후 패널을 숨긴다.
    case commuteEnd
    /// 오늘 누적 1시간/4시간 돌파, 팀 주간 목표 100% 돌파 — 폴짝폴짝 + 색종이 버스트.
    case milestone
    /// 팀원이 offWork→working 으로 전이했을 때 — 까딱 인사 + 말풍선.
    case greeting(name: String)
    /// 밤샘 졸기(KST 23:00~05:00) 진입 요청 — 앞으로 기울며 가라앉은 뒤 그 자세를 유지(sleeping 상태).
    case drowsy
    /// 자는 중 클릭으로 깨어남 — 화들짝(스냅 복원 + 살짝 튀어오름) + "깜빡 졸았다!" 말풍선.
    case wake
    /// 콕찌르기 수신 — 옆구리를 콕 찔린 듯 잘게 움찔 + 말풍선. 문구는 컨트롤러가 완성해 넘긴다(엔진은 그대로 표시).
    case poked(bubbleText: String)
    /// 울트라 찌르기 수신 — 화면을 뒤덮은 거대 캐릭터가 5초 내내 격렬하게 떤다.
    case ultraPoked(bubbleText: String)
    /// 팀 주간 목표 100% 돌파 전용 축하. 예전엔 오늘 1시간·4시간과 함께 `.milestone` 하나에 묶여 있었고,
    /// 그게 곧 "주간 목표 달성이 1시간 근무와 똑같아 보인다"(실사용 신고)의 원인이다 —
    /// 같은 폴짝, 같은 색종이, 말풍선 없음. 세 축을 전부 반대로 뒤집어 갈라낸다(ReactionActions.goalAchieved 주석).
    case goalAchieved
    /// 미션 달성으로 울트라를 **얻은** 순간. 축하가 아니라 **통지**다 — 서버가 재화를 이미 올렸고
    /// 되돌릴 방법이 없으므로, 이 연출이 사실을 못 전하면 사용자는 늘어난 줄 모른 채로 남는다.
    /// 연관값(잔량)을 두지 않는다: "루비 +3 (12개)" 는 말풍선 한 줄 예산을 넘고, 잔량은 상점이 말한다.
    /// 2026-09-13 부터 이 보상은 **울트라가 아니라 루비**다(리액션 이름만 옛 이름으로 남았다).
    case ultraCharged
    /// 금액이 랩(+3)과 **다른** 루비 보상(v0.3.55 주간 누적 근무 — +20 · +50 · +200). 모션·순위·길이·양보 규칙은
    /// `.ultraCharged` 와 **한 벌**이고 말풍선 숫자만 다르다("루비 +N!"). `.ultraCharged` 에 연관값을 달지 않은 이유:
    /// 그 이름을 값으로 쓰는 자리(스토어 · 테스트)가 수십 곳이라, 연관값 하나가 랩 보상 경로 전체를 흔든다.
    case rubyReward(amount: Int)

    /// 우선순위(높을수록 우선). 울트라 > hit/출퇴근/화들짝/찌름 > 마일스톤 > 인사 > 졸기.
    /// (wake/drowsy 는 sleeping 상태 분기에서 직접 처리되어 우선순위 비교를 거의 타지 않는다.)
    var priority: Int {
        switch self {
        // 울트라는 유일하게 4다. 3(때리기/출퇴근/찌름)로 두면 재생 도중 팀원 인사·마일스톤·일반 찔림이
        // 모션을 인터럽트해, **패널은 전체화면인데 캐릭터는 작은 까딱 인사를 하는** 기괴한 5초가 된다.
        case .ultraPoked:
            return 4
        case .hit, .commuteStart, .commuteEnd, .wake, .poked:
            return 3
        // 목표 달성·보상 통지도 3이다. 2(마일스톤)로 두면 '오늘 4시간' 축하가 재생 중일 때 도착한
        // 보상 통지가 조용히 거부되는데, 재화는 서버가 이미 올렸고 되돌릴 수 없다.
        // 4로 올리지 않는 이유: 4는 전체화면 점거(ultraPoked)의 자리다.
        // 동순위 충돌은 request() 의 activeIsReward 예외로 **보상이 양보**하는 쪽으로 푼다(그쪽 주석 참조).
        case .goalAchieved, .ultraCharged, .rubyReward:
            return 3
        case .milestone:
            return 2
        case .greeting:
            return 1
        case .drowsy:
            return 0
        }
    }

    /// 재생 길이(초). 엔진은 이 길이 동안 재생 상태를 유지하고, 지나면 idle 로 복귀한다.
    /// (drowsy 는 만료 없는 sleeping 상태라 이 값을 쓰지 않는다.)
    var duration: TimeInterval {
        switch self {
        case .hit:
            return 0.6
        case .commuteStart:
            return 0.6
        case .commuteEnd:
            return 0.4
        case .milestone:
            return 1.6
        case .greeting:
            return 1.0
        case .wake:
            // 화들짝 모션(스냅 0.15 + 튀어오름 0.16)에 여유를 둔 길이. 이후 idle 복귀.
            return 0.4
        case .poked:
            // 화들짝 대소동 모션(≈2.35s: 도약+공중 스핀+착지 바운스+잔떨림)에 여유를 둔 길이. 이후 idle 복귀
            // (말풍선은 자체 6s 타이머, peek 창 8s 안에 모션·말풍선 모두 끝난다).
            return 2.5
        case .ultraPoked:
            // 요구 사양 그대로 5초. ReactionActions.ultraPoked 의 총 길이와 CheckOverlayController.ultraSeconds
            // 셋이 같은 숫자여야 모션이 끝나는 순간 창도 접힌다 — 하나만 바꾸면 잔여 프레임이 남거나 잘린다.
            return 5.0
        case .goalAchieved:
            // ReactionActions.goalAchieved 총 2.02s(웅크림 0.16 + 도약 0.42 + **공중 정지 0.35** + 하강 0.34
            // + 정착 0.75)에 여유 0.18. 마일스톤(1.6)과 **다른 숫자여야 한다** — 같으면 길이로도 안 갈린다.
            return 2.2
        case .ultraCharged, .rubyReward:
            // ReactionActions.ultraCharged 총 1.72s(흡수 0.70 + 번쩍 0.14 + 정착 0.88)에 여유 0.28.
            // 말풍선은 자체 타이머(3.2s)라 모션이 끝난 뒤에도 "루비 +3!" 이 잠깐 남는다.
            return 2.0
        case .drowsy:
            // 지속 상태(sleeping)라 만료 판정에 쓰지 않는다. 참고용으로 진입 모션 길이를 둔다.
            return 2.0
        }
    }
}


/// 팀원 출근 인사 전이 감지기(순수 상태 기계). refreshTeamStatus 가 팀 목록을 반영할 때마다 호출되어
/// 남(自 제외) 멤버가 offWork→working 으로 바뀐 전이를 찾아 인사할 이름을 돌려준다.
/// - 첫 로드(앱 시작 직후 최초 팀 목록)는 전이로 치지 않는다(기존 근무자에게 인사 폭탄 금지).
/// - 멤버당 10분 쿨다운(연속 출퇴근 반복에도 인사가 도배되지 않게).
struct TeammateGreetingDetector {
    static let cooldown: TimeInterval = 10 * 60

    private var lastStatuses: [String: WorkStatus] = [:]
    private var lastGreetedAt: [String: Date] = [:]
    private var hasSeededInitial = false

    /// 세션 종료(로그아웃) 시 상태를 비운다.
    mutating func reset() {
        lastStatuses = [:]
        lastGreetedAt = [:]
        hasSeededInitial = false
    }

    /// 새 팀 목록을 반영하고, 인사할 팀원 이름 목록을 돌려준다(전이·쿨다운·첫 로드 규칙 적용).
    mutating func detect(members: [TeamMemberStatus], selfID: String?, now: Date = Date()) -> [String] {
        defer {
            for member in members {
                lastStatuses[member.id] = member.status
            }
        }

        // 첫 로드: 현재 상태만 시드하고 아무도 인사하지 않는다.
        guard hasSeededInitial else {
            hasSeededInitial = true
            return []
        }

        var greetings: [String] = []
        for member in members where member.id != selfID {
            // offWork→working 전이만 인사한다(nil→working 신규 등장은 이미 근무 중이므로 제외).
            guard lastStatuses[member.id] == .offWork, member.status == .working else {
                continue
            }
            if let last = lastGreetedAt[member.id], now.timeIntervalSince(last) < Self.cooldown {
                continue
            }
            greetings.append(member.name)
            lastGreetedAt[member.id] = now
        }
        return greetings
    }
}

/// 리액션 재생 조율기. 캐릭터 wrapper 노드에 SCNAction 시퀀스를 걸고, 재생 상태를 enum 으로 노출해
/// 우선순위/쿨다운 로직을 헤드리스로 검증할 수 있게 한다(노드가 없어도 상태 전이는 그대로 동작).
///
/// - idle(부유/회전)은 wrapper 안쪽 캐릭터 노드에 걸려 있어 리액션(wrapper)과 간섭하지 않는다.
/// - 시간은 clock 주입으로 결정적으로 만든다(재생 만료 판정에 사용). SCNAction 완료 콜백은 렌더 루프가
///   돌 때만 발화하므로, 만료 판정은 clock 기반으로 이중화한다.
@MainActor
@Observable
final class ReactionEngine {
    enum State: Equatable {
        case idle
        case playing(ReactionKind)
        /// 졸기 지속 상태. 자동으로 깨지 않으며(만료 없음), 클릭(wake)·마일스톤·근무종료로만 벗어난다.
        case sleeping
    }

    static let hitCooldown: TimeInterval = 0.6

    /// 렌더 FPS 정책: 유휴/졸기는 느린 모션이라 6fps 로 충분하고, 리액션 재생 중에만 30fps 로 올린다.
    ///
    /// v0.2.38 에 8 → **6**. 계측: 3D 상시 렌더가 유휴 CPU 의 ≈1.5%p 를 차지했고 그 대부분이 프레임 수에
    /// 비례한다. 4 까지 내리면 부유(bob 1.8s 왕복)가 끊겨 보일 수 있어 6 에서 멈춘다 — "살아 있음"이 우선이라는
    /// 제품 결정. 깜빡임(0.12s)은 이 값으로는 한 프레임도 안 잡히므로 blink 가 그 순간만 activeFPS 로 올린다.
    static let idleFPS = 6
    static let activeFPS = 30
    /// 눈 깜빡임 지속(초). 사람의 깜빡임(0.1~0.15초)에 맞춘다 — 더 길면 '조는 것'으로 읽힌다.
    static let blinkSeconds: Double = 0.12

    /// 말풍선 지속시간(초) 사양. perform 과 테스트가 공유해 지속시간을 결정적으로 검증한다.
    static let hitBubbleSeconds: Double = 1.2
    static let commuteStartBubbleSeconds: Double = 5
    static let commuteEndBubbleSeconds: Double = 2
    static let greetingBubbleSeconds: Double = 3
    static let wakeBubbleSeconds: Double = 2.5
    /// 콕찌르기 말풍선 지속(초). 화들짝 대소동 모션(≈2.35s)보다 충분히 길게 둬 누가 찔렀는지 읽을 시간을 준다.
    static let pokedBubbleSeconds: Double = 6
    /// 울트라 말풍선 지속(초). 격발 길이와 같게 둬 창이 접히는 순간 말풍선도 함께 사라진다.
    static let ultraPokedBubbleSeconds: Double = 5
    /// 주간 목표 달성 말풍선 지속(초). 모션(2.02s)보다 길게 둬 "왜 축하하는지"를 읽을 시간을 준다 —
    /// 마일스톤에 말풍선이 없다는 것이 "구분이 안 된다"의 절반이었다.
    static let goalBubbleSeconds: Double = 4
    /// 보상 통지 말풍선 지속(초). 모션(1.72s)보다 길다 — 이 문장이 재화가 늘었다는 유일한 즉시 증거다
    /// (지속 증거인 배지·미션 행·missionNotice 는 패널 — 콕찌르기 · 미션 화면 — 을 열어야 보인다).
    static let ultraChargedBubbleSeconds: Double = 3.2
    /// 3시간 랩 보상 말풍선. 숫자는 서버 `ruby_mission_grant()` 와 **짝인 상수**다(둘 다 3).
    /// 서버 상수를 바꾸면 여기도 같이 바꿔야 말풍선이 거짓말을 하지 않는다 —
    /// 이 저장소가 `MiniGamePanel.rubyPrizes`·`prizeQuorum` 에 쓰는 것과 같은 규약이다.
    /// (지속 안내 `missionNotice` 는 서버가 준 값을 그대로 쓴다 — 그쪽이 권위다.)
    static let missionRewardBubble = "루비 +3!"
    /// 금액이 응답에서 오는 루비 보상(`.rubyReward` — 주간 누적 근무)의 말풍선. 랩 말풍선과 **같은 모양**이고 숫자만 다르다.
    static func rubyRewardBubble(amount: Int) -> String { "루비 +\(max(0, amount))!" }

    /// 커서가 캐릭터 몸 위인지를 적는다(값이 바뀔 때만 — `isPointerOverCharacter` 주석).
    func setPointerOverCharacter(_ over: Bool) {
        if isPointerOverCharacter != over { isPointerOverCharacter = over }
    }

    /// 말풍선 텍스트(SwiftUI 관찰용). nil 이면 숨김. 각 리액션이 자기 텍스트/지속시간으로 교체한다.
    /// (팀원 인사·시작 화이팅·때리기 아얏·종료 수고·깨우기 등 모두 이 한 채널을 자체 타이머로 공유.)
    var greetingText: String?

    /// 도착 알림 말풍선을 눌렀을 때 메시지 창을 여는 클로저. **그 창이 아직 없어 지금은 언제나 nil 이다**
    /// (배선은 통합 담당). 여기에 두는 이유는 **보는 쪽과 받는 쪽이 같은 값 하나를 봐야** 하기 때문이다 —
    /// 말풍선 뷰는 이 값이 nil 인지로 화살표·버튼 성격을 정하고, 컨트롤러(`handleClick`)는 이 값으로
    /// 클릭 자리를 만들지 정한다. 둘이 갈리면 "화살표는 있는데 눌러도 아무 일이 없다"가 된다.
    /// 관찰 대상(`@Observable`)이라 배선이 꽂히는 순간 말풍선이 스스로 화살표를 얻는다.
    var onOpenMessages: (() -> Void)?

    /// 울트라 격발 중 여부(SwiftUI 관찰용). 루트 뷰가 이 값으로 전체화면 레이아웃(중앙 정사각 + 큰 말풍선)
    /// 으로 갈아탄다. 컨트롤러의 패널 프레임 확대와 반드시 짝을 이룬다 — 프레임만 키우면 SCNView 가
    /// 화면 비율(가로로 긴 사각형)이 되어 카메라 FOV 가 어느 축에 걸리는지에 크기가 좌우된다.
    var isUltraActive = false
    /// 커서가 지금 캐릭터 몸 위에 있는가(SwiftUI 관찰용 — 맥 셋째 판 decl-18). 근무 시간 캡슐은 이 값이 참일 때만 보인다
    /// (같은 시:분이 메뉴바에 늘 있다). 쓰는 사람은 `CheckOverlayController` 의 히트-스루 기계 하나뿐이다
    /// (`updateHitThrough` · `restorePassThroughAfterExit` · 모니터 해제). 마우스가 움직일 때마다 불리므로
    /// 값이 실제로 바뀔 때만 쓴다(`setPointerOverCharacter`) — 같은 값을 다시 써도 관찰자가 깨어난다.
    private(set) var isPointerOverCharacter = false
    /// SCNView 렌더 루프 활성 여부(SwiftUI 관찰용). 패널 표시~근무종료 인사까지 true 로 유지해
    /// 근무종료 꾸벅 인사가 렌더되게 하고, 숨김 시 false 로 내려 렌더를 멈춘다(전력 배려).
    var renderActive = false
    /// 렌더 **정지**(SwiftUI 관찰용, v0.2.38). `renderActive` 와 **직교**한다 — 그쪽은 표시 의도(패널 표시~근무종료
    /// 인사)이고, 이쪽은 "지금 아무도 못 보는 순간"(화면 슬립·잠금·세션 비활성)이다. 캐릭터는 근무 중 항상 살아
    /// 있어야 한다는 제품 결정 때문에 부재로는 멈추지 않고, **보이지 않을 때만** 멈춘다.
    ///
    /// 소유자는 `CheckOverlayController` 다: 정지 사유를 집합으로 관리해 **하나라도 남아 있으면 true**, 전부
    /// 풀려야 false 로 내린다(슬립+잠금이 겹쳤을 때 먼저 풀린 쪽이 조기 재개시키지 않게). 표시 의도와 섞지 않으므로
    /// 깨어나는 순간 이 값 하나만 내려가면 되고, SCNView 컨테이너(CheckCharacter3DView)는
    /// `isActive && !renderSuspended` 로 렌더 활성을 계산해 isPlaying/isPaused 를 내리고 올린다.
    /// 메인 액터에서만 읽고 쓴다.
    ///
    /// **정지 중 이 엔진이 지키는 것(β2 실측 후속)**: SceneKit 파티클 시스템은 node/scene `isPaused` 와 무관하게 렌더
    /// 루프를 깨운다. 그래서 정지 중에는 졸기 진입을 거부하고(`request(.drowsy)`), 자는 중 💤 버스트는 스폰하지 않으며
    /// (타이머는 산다), 리액션 요청은 **수용하되 모션·파티클은 걸지 않는다**(`runReaction`/emit*). 재개(true→false)
    /// 순간에는 정지 중 만료된 리액션의 잔여 액션을 정리해 첫 프레임에 뒤늦게 튀지 않게 한다(`reconcileAfterResume`).
    var renderSuspended = false {
        didSet {
            guard oldValue, !renderSuspended else { return }
            reconcileAfterResume()
        }
    }

    @ObservationIgnored private(set) var activeKind: ReactionKind?
    @ObservationIgnored private var activeUntil: Date = .distantPast
    @ObservationIgnored private var lastHitAt: Date?
    /// 졸기 지속 상태 플래그. true 인 동안 state 는 .sleeping 이며 activeKind 는 nil 이다.
    @ObservationIgnored private var isSleeping = false
    @ObservationIgnored private let clock: () -> Date

    @ObservationIgnored private weak var reactionNode: SCNNode?
    /// 드래그 방향 바라보기 전용 노드(wrapper 와 idle 캐릭터 사이). setDragFacing 이 이 노드만 y회전한다.
    @ObservationIgnored private weak var facingNode: SCNNode?
    /// 현재 바라보는 방향(-1 왼쪽 / 0 정면 / +1 오른쪽). 같은 방향 재요청은 무시(== 가드).
    @ObservationIgnored private var dragFacing = 0
    @ObservationIgnored private weak var sceneRoot: SCNNode?

    // MARK: - 스프라이트 캐릭터(2D 평면) 상태
    //
    // 아잉(3D)과 스프라이트가 **같은 엔진**을 지난다. 갈래는 딱 셋이고 전부 여기 모아 둔다:
    //   ① 감은눈 — 3D 파이프라인을 태우지 않는다(attach). ② 방향 — y 회전이 아니라 프레임(applyDragFacingToNode).
    //   ③ 클릭 — 지오메트리 히트 뒤에 알파를 한 번 더 본다(isBodyAtScreenPoint).
    // 셋의 공통 열쇠가 `spriteRuntime` 이다. nil 이면 이 엔진은 3D 캐릭터를 몰고 있는 것이고, 종전 코드가
    // 한 톨도 안 바뀐 채 그대로 돈다.

    /// 지금 붙어 있는 스프라이트 캐릭터의 살아 있는 상태(상태·프레임·미러·알파 마스크). 3D(아잉)면 nil.
    /// `attach` 가 씬에서 스스로 판정해 세운다 — 누가 씬을 만들었든(뷰의 makeNSView·swapCharacter·테스트)
    /// 같은 결론에 이르게. 호출부가 매니페스트를 이미 아는 경로(`swapCharacter`)는 미리 세워 두고,
    /// attach 는 그것이 지금 노드와 맞으면 **그대로 둔다**(프레임 진행 상태를 잃지 않게).
    @ObservationIgnored private(set) var spriteRuntime: SpriteRuntime?
    /// 스프라이트 평면 노드(프레임 교체가 걸리는 자리). 씬 소유라 weak.
    @ObservationIgnored private weak var spriteNode: SCNNode?
    /// 드래그로 **이동 중**인가(= 옆모습 걷기). 방향만 잡고 멈추면 false → 옆모습 idle.
    /// 3D 캐릭터에서는 아무도 읽지 않는다(회전에는 걷기가 없다).
    @ObservationIgnored private(set) var isWalking = false
    /// 마지막으로 "이동 중" 통지를 받은 시각(연속 시계). 드래그 이벤트는 마우스가 멈추면 **오지 않으므로**,
    /// 걷기를 끄는 사람이 따로 필요하다 — 아래 틱 루프가 이 스탬프로 판정한다.
    @ObservationIgnored private var lastDragMoveAt: TimeInterval = 0
    /// 걷기 프레임을 돌리는 루프. 걷는 동안에만 산다.
    @ObservationIgnored private var spriteTickTask: Task<Void, Never>?
    /// 걷기 틱 주기(초). 프레임 노출이 140ms 라 그 절반보다 촘촘하면 프레임 경계를 놓치지 않는다.
    static let spriteTickInterval: TimeInterval = 0.05
    /// 이동 통지가 이만큼 끊기면 "멈췄다"로 보고 옆모습 idle 로 접는다(초).
    /// 60Hz 드래그에서 한두 이벤트가 비는 것으로는 끊기지 않을 만큼 넉넉하다.
    static let walkStopTimeout: TimeInterval = 0.18
    /// 걷기 틱의 수면. 프로덕션은 실제 `Task.sleep`, **테스트만** 갈아 끼운다(`zzzSleep` 과 같은 규약).
    /// 결정적 검증은 `advanceSpriteFrame(now:)` 를 직접 불러서 한다 — 이 루프는 "멈춤 감지"의 주인일 뿐이다.
    @ObservationIgnored var spriteTickSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 렌더 FPS 를 조절하기 위한 SCNView 참조(attach 에서 makeNSView 가 전달). 뷰 수명은 SwiftUI 소유라 weak.
    @ObservationIgnored private weak var attachedView: SCNView?
    /// 렌더러 박동(그린 프레임 수). makeNSView 가 SCNView 의 delegate 로 꽂는다 — `SCNView.delegate` 가 weak 라 여기서 쥔다.
    /// 컨트롤러의 판별 로그(표시·peek·울트라 수신·재생성 뒤 2초 프레임 수)만 읽는다. 렌더 동작에는 아무 영향이 없다.
    @ObservationIgnored let renderFrameCounter = OverlayRenderFrameCounter()
    @ObservationIgnored private var modelExtent: CGFloat = 1
    @ObservationIgnored private var greetingClearTask: Task<Void, Never>?
    /// 리액션 재생이 끝나면 FPS 를 유휴(idleFPS)로 되돌리는 태스크. 새 리액션이 들어오면 다시 스케줄된다.
    @ObservationIgnored private var fpsResetTask: Task<Void, Never>?
    /// 진행 중인 깜빡임(재진입 시 취소 — 눈이 감긴 채 남는 경로를 없앤다).
    @ObservationIgnored private var blinkTask: Task<Void, Never>?
    /// 자는 동안 💤 를 주기적으로 방출하는 반복 태스크(`zzzIntervalSeconds` 주기). 깨거나 인터럽트되면 취소된다.
    @ObservationIgnored private var zzzTask: Task<Void, Never>?
    /// 💤 버스트 주기(초).
    static let zzzIntervalSeconds: TimeInterval = 3.5
    /// 💤 루프의 수면. 프로덕션은 실제 `Task.sleep`, **테스트만** 갈아 끼운다(CheckOverlayController.blinkSleep 과 같은
    /// 규약) — "정지 중엔 스폰을 건너뛰고 재개 후 다시 스폰한다"를 3.5초 실시간 없이 tick 단위로 검증하기 위해.
    @ObservationIgnored var zzzSleep: @Sendable (Double) async -> Void = {
        try? await Task.sleep(for: .seconds($0))
    }
    /// 이번 잠의 자동 기상 타이머. 클릭·찔림 등으로 먼저 깨면 endSleep 이 취소한다.
    @ObservationIgnored private var napTask: Task<Void, Never>?

    // MARK: - 감은 눈(sleeping) 자원. attach 에서 1회 찾아 캐시하고, 졸기 진입/이탈 시 텍스처·선을 토글한다.
    /// 얼굴 재질(큰 CGImage 디퓨즈). sleeping 시 디퓨즈를 감은 눈 텍스처로 교체하고 깨면 원복한다.
    @ObservationIgnored private weak var faceMaterial: SCNMaterial?
    /// 깨어 있을 때의 원본 디퓨즈(교체 전 값). 원복에 쓴다(GPU 텍스처가 없는 폴백 경로).
    @ObservationIgnored private var awakeDiffuse: CGImage?
    /// 눈을 피부로 덮은 sleeping 디퓨즈(1회 생성 캐시). nil 이면 커버 실패 → 텍스처 교체 생략(선만).
    @ObservationIgnored private var sleepDiffuse: CGImage?

    // MARK: - 얼굴 GPU 텍스처(v0.2.38, M5). 깜빡임·졸기의 디퓨즈 교체를 CGImage 재변환 없이 포인터 대입으로.
    //
    // 계측: `diffuse.contents` 에 CGImage 를 대입할 때마다 SceneKit 이 CGImage→GPU 변환(C3DImageCacheBitmap,
    // vPremultipliedAlphaBlend, renderResourceForImage:)을 **매번 다시** 한다 — 3~7초마다 오는 깜빡임이 켜고 끌 때
    // 512² 텍스처를 두 번씩 새로 올렸다. 그래서 attach 시점에 뜬 눈/감은 눈을 `MTLTexture` 로 한 번만 올려 두고,
    // 이후 교체는 그 객체를 대입만 한다(SceneKit 은 MTLTexture 를 변환 없이 그대로 샘플한다).
    //
    // 폴백: 뷰가 없거나(헤드리스 attach) 뷰에 Metal 디바이스가 없으면 텍스처를 만들지 않고 예전 CGImage 경로를
    // 그대로 탄다 — 헤드리스 테스트는 `diffuse.contents` 에서 CGImage 픽셀을 읽어 검증한다.
    // 텍스처는 **뷰의 디바이스**로 만든다(시스템 기본 디바이스가 아니라) — 다중 GPU 에서 렌더러와 다른 디바이스의
    // 텍스처는 그릴 수 없다. 디바이스가 바뀌면(재-attach) 다시 만든다.
    @ObservationIgnored private var awakeFaceTexture: (any MTLTexture)?
    @ObservationIgnored private var sleepFaceTexture: (any MTLTexture)?
    @ObservationIgnored private var faceTextureDevice: (any MTLDevice)?
    /// 헤드리스 검증 지점(카운터 훅): 얼굴 디퓨즈에 **CGImage 를 대입한** 횟수. GPU 텍스처 경로가 살아 있으면
    /// 깜빡임·졸기 동안 0 이어야 한다(한 번이라도 오르면 SceneKit 재변환이 되살아난 것).
    @ObservationIgnored private(set) var faceDiffuseCGImageAssignments = 0
    /// 헤드리스 검증 지점(카운터 훅): 얼굴 디퓨즈에 **MTLTexture 를 대입한** 횟수.
    @ObservationIgnored private(set) var faceDiffuseTextureAssignments = 0
    /// 뜬 눈/감은 눈 GPU 텍스처가 둘 다 준비돼 있는가(헤드리스 검증 지점).
    var hasFaceTextures: Bool { awakeFaceTexture != nil && sleepFaceTexture != nil }
    /// 감은 눈 선 오버레이 노드(좌/우). sleeping 시 보이고 평상시 숨긴다.
    @ObservationIgnored private weak var closedEyeLeft: SCNNode?
    @ObservationIgnored private weak var closedEyeRight: SCNNode?
    /// 감은 눈 재질/디퓨즈를 마지막으로 캡처한 씬 루트. 같은 씬 재-attach 면 캐시를 재사용하고, 씬이 교체되면
    /// 죽은 재질 참조를 버리고 새로 캡처한다(재-attach 감은눈 캐시 고착 방지).
    @ObservationIgnored private weak var eyeCacheSceneRoot: SCNNode?
    /// 감은눈 캐시를 캡처한 **캐릭터 노드**. sceneRoot 와 짝으로 열쇠가 된다 — 이유는 `locateSleepEyeTargets` 주석.
    @ObservationIgnored private weak var eyeCacheCharacterNode: SCNNode?

    /// 울트라가 **떼어 둔** 3D 캐릭터 노드의 감은눈 자원(v0.3.54 — 아잉 ↔ 황금 아잉이 교체·원복 왕복).
    ///
    /// ★ 3D 에서 3D 로 갈아입었다가 원래 노드를 도로 붙이면(`restoreCharacterNode`) 그 노드의 얼굴 재질은 이미 **MTLTexture** 를
    ///   들고 있다(`prepareFaceTextures` 가 얹었다). `locateSleepEyeTargets` 의 재탐색은 CGImage 만 얼굴로 알아보므로 아무것도 못
    ///   찾고 캐시를 비운 채 끝났다 — 그 뒤로 **깜빡이지 않고**(sleepDiffuse nil), 졸 때마다 **뜬 눈 위에 감은 눈 선**이 그려졌다
    ///   (앱을 다시 켜기 전까지). 0.3.54 전에는 아잉 ↔ 아잉 교체가 없었고 스프라이트 교체는 이 경로를 안 타서 안 보였다.
    ///   그래서 떼어 낼 때 자원을 노드와 함께 맡겨 두고, 그 노드가 돌아오면 다시 찾지 않고 그대로 꺼내 쓴다(굽기·업로드도 다시 안 한다).
    private struct ParkedEyeCache {
        weak var node: SCNNode?
        let material: SCNMaterial
        let awake: CGImage
        let sleep: CGImage?
        let awakeTexture: (any MTLTexture)?
        let sleepTexture: (any MTLTexture)?
        let device: (any MTLDevice)?
    }
    /// 맡겨 둔 자원들. 격발 한 번이면 많아야 둘이다(떼어 둔 내 캐릭터 · 원복으로 떨어진 남의 캐릭터) — 노드가 사라진 것은 버린다.
    @ObservationIgnored private var parkedEyeCaches: [ParkedEyeCache] = []
    /// 맡겨 둘 수 있는 최대 개수(노드가 오래 살아 있어도 텍스처를 무한히 쥐지 않게).
    private static let parkedEyeCacheLimit = 4

    /// A3: 넛지 자동 근무 시작 시 다음 commuteStart 말풍선을 1회 덮어쓰는 오버라이드. perform(.commuteStart)이
    /// 소비하며 nil 로 비워, 뒤이은 수동 시작은 평소 "오늘도 화이팅!"으로 돌아간다. 관찰 대상 아님(설정→소비만).
    /// setAt 스탬프로 수명을 묶는다: 넛지 직후 곧바로 근무종료하면(SwiftUI onChange 가 false→true→false 를
    /// 병합해 commuteStart 자체가 안 옴) 오버라이드가 미소비로 남아 다음 수동 출근 문구를 오염시키므로,
    /// 소비 시점에 낡은 것(수명 초과)은 버리고 평소 문구로 돌아간다.
    struct CommuteStartOverride: Equatable {
        let text: String
        let seconds: Double
        let setAt: Date
    }
    /// 오버라이드 유효 수명(초). 정상 경로는 세팅→소비가 같은 런루프 턴 안이라 넉넉한 상한이다.
    static let commuteStartOverrideLifetime: TimeInterval = 10
    @ObservationIgnored var commuteStartBubbleOverride: CommuteStartOverride?

    /// 넛지 자동 시작용 오버라이드 세팅(자체 clock 스탬프 — 만료 판정과 같은 시계로 결정적).
    func setCommuteStartBubbleOverride(text: String, seconds: Double) {
        commuteStartBubbleOverride = CommuteStartOverride(text: text, seconds: seconds, setAt: clock())
    }

    // MARK: - A1 히트 영역(캐릭터 몸체 투영 rect 캐시)
    /// 캐릭터 노드 bbox 8코너를 뷰로 투영해 만든 몸체 화면영역(뷰 로컬, 12pt 인플레이트). attach 시 무효화하고
    /// 첫 조회 때 지연 계산한다. 뷰 로컬 투영은 **패널 위치**와는 무관하게 안정적이라(카메라·모델 고정)
    /// 재배치/드래그로는 바뀌지 않는다 — 그래서 프레임당 재계산 없이 캐시 1개면 충분하다.
    ///
    /// **다만 뷰 '크기'에는 그 안정성이 성립하지 않는다.** 투영은 뷰 크기로 하기 때문이다. 울트라가 정확히
    /// 그 크기를 바꾼다(같은 머신 실측: 140×170 ↔ 1058×1058 정사각). 큰 뷰에서 계산된 rect 가 작은 뷰에
    /// 남으면 프리체크가 **영영** 탈락해 캐릭터 정중앙조차 몸체가 아니라고 답한다 = 클릭·드래그 전멸이고,
    /// 다음 울트라가 캐시를 버릴 때까지 사용자가 할 수 있는 일이 없다(실사용 신고와 같은 증상).
    /// 그래서 캐시의 열쇠는 **계산할 때의 뷰 크기**다 — 누가 무효화를 잊어도 크기가 다르면 그 캐시는 안 쓴다.
    @ObservationIgnored private var cachedBodyViewRect: NSRect?
    /// 위 캐시를 계산한 뷰 크기(캐시의 열쇠). nil 이면 캐시도 없다.
    @ObservationIgnored private var cachedBodyViewSize: NSSize?

    private static let reactionActionKey = "check.reaction"
    private static let confettiNodeName = "check.reaction.confetti"
    private static let zzzNodeName = "check.reaction.zzz"
    /// 주간 목표 달성 파티클 노드 이름. ⚠️ removeTransientNodes 의 배열에 **반드시** 들어 있어야 한다.
    private static let goalSparkNodeName = "check.reaction.goalspark"
    /// 보상 파티클 노드 이름. 위와 같은 규약.
    private static let ultraChargeNodeName = "check.reaction.ultracharge"
    /// 보상 파티클 방출구를 중심으로 **오므리는** 액션의 키. 이 액션이 곧 '흡수'다(ultraChargeSystem 주석 참조) —
    /// 파티클 속도를 음수로 두는 대신 방출 반경 자체를 줄여 수렴을 만든다. 테스트가 이 키로 존재를 확인한다.
    static let ultraChargeCollapseKey = "check.reaction.ultracharge.collapse"

    init(clock: @escaping () -> Date = { Date() }) {
        self.clock = clock
    }

    /// wrapper 노드와 씬 루트를 연결한다(makeNSView 에서 호출). modelExtent 로 동작 크기를 모델 규모에 맞춘다.
    ///
    /// 지연 생성(래치) 때문에 attach 는 updateWorking(true) 의 `request(.commuteStart)` 보다 늦게 실행된다.
    /// 그 사이 걸린 리액션의 SCNAction 을 여기서 재생해 첫 출근 폴짝이 소실되지 않게 하고(말풍선/색종이는
    /// 이미 관찰 상태·자체 타이머로 살아 있어 재발화하지 않는다), sleeping 이면 가라앉은 포즈를 복원한다.
    func attach(node: SCNNode, sceneRoot: SCNNode, view: SCNView?) {
        self.reactionNode = node
        self.facingNode = node.childNode(withName: CheckCharacter3DScene.facingWrapperName, recursively: false)
        self.sceneRoot = sceneRoot
        self.attachedView = view
        invalidateBodyHitCache() // A1: 새 뷰/노드 → 몸체 투영 캐시 무효화(다음 조회에 지연 계산).
        // 몸만 잰다 — 케이크 장식(초 · 빛 번짐 — v0.3.66) · 이슬 병뚜껑(v0.3.74)이 섞이면 그 캐릭터만 진폭이 커진다. 장식이 없으면 SceneKit 값 그대로다.
        let (minB, maxB) = AingDecor.bodyBoundingBox(of: node)
        let extent = CGFloat(max(maxB.x - minB.x, max(maxB.y - minB.y, maxB.z - minB.z)))
        modelExtent = extent > 0 ? extent : 1
        bindSpriteRuntime(under: node)

        // ☠︎ **스프라이트에는 3D 감은눈 파이프라인을 태우지 않는다.**
        //
        // `locateSleepEyeTargets` 는 얼굴 재질을 "큰 CGImage 디퓨즈(width ≥ 256)"로 찾는데, 스프라이트
        // 아틀라스가 그 조건을 **그대로 만족한다**(여우 908×174 · 로봇 640×192). 그래서 아틀라스가 얼굴로
        // 오인되고, 졸기 진입의 `applyClosedEyes` 가 아틀라스를 "감은눈 버전"으로 갈아 끼웠다 — 화면에서는
        // **걷는 몸통에 피부색 얼룩**이 번진다. 덤으로 `makeClosedEyesImage`(연결성분 라벨링 + 인페인트)가
        // 아틀라스 전체를 **메인 스레드에서** 훑는다(2-A 실측 ~2.65초, 디버그 빌드).
        // 판정은 크기가 아니라 **캐릭터 종류**로 해야 한다. 그게 이 분기 전부다.
        //
        // 캐시를 **비우지 않는** 것도 의도다. 울트라 격발은 5초 안에 교체·원복 두 번이고, 원복은 떼어 뒀던
        // 바로 그 아잉 노드를 도로 붙인다(restoreCharacterNode) — 재질도 이미지도 같은 객체다. 여기서 캐시를
        // 버리면 그 순간 감은눈 굽기가 메인 스레드에서 한 번 더 돈다. 그 사이 졸기가 떨어진 재질을 만져도
        // 화면에 보이는 것은 없고, 돌아올 때 attach 의 상태 분기가 눈 상태를 다시 맞춘다.
        if spriteRuntime == nil {
            locateSleepEyeTargets(in: sceneRoot, character: facingNode?.childNodes.first)
            prepareFaceTextures(device: view?.device)
        }

        switch state {
        case .playing(let kind):
            if let action = reactionAction(for: kind) {
                runReaction(action)
            }
            setRenderFPS(Self.activeFPS)
        case .sleeping:
            resetPose()
            node.runAction(drowsySinkAction(), forKey: Self.reactionActionKey)
            applyClosedEyes()
            setRenderFPS(Self.idleFPS)
        case .idle:
            setRenderFPS(Self.idleFPS)
        }

        // ☠︎ 새로 찾은 facing 노드에 **보관 중인 방향을 다시 적용한다.** 이 한 줄이 없으면 재-attach 가
        // 한 번이라도 일어나는 순간 "값은 -1, 노드는 정면"으로 갈라지고, `setDragFacing` 의 `==` 가드가
        // 같은 방향 재요청을 삼켜 **영구 고착**된다(보드를 열어도 캐릭터가 영원히 안 쳐다본다).
        // 지금은 SCNView 아이덴티티를 고정해 둬(hasEverShown 래치 + 고정 characterBoxSize) 실행당 attach 가
        // 1회뿐이라 발현하지 않지만, 그 래치는 이 결함과 무관한 이유(레이아웃·크기 변경)로 언제든 풀린다.
        applyDragFacingToNode()
    }

    /// 얼굴 재질·감은 눈 선 노드를 찾고, 감은 눈 텍스처(눈을 피부로 덮은 버전)를 1회 생성해 캐시한다.
    /// 얼굴 재질은 '큰 CGImage 디퓨즈'로 식별한다(💤 Z·선 평면 같은 작은 보조 재질과 구분).
    ///
    /// **스프라이트에서는 아예 부르지 않는다** — 아틀라스가 그 '큰 디퓨즈' 조건을 만족해 얼굴로 오인된다
    /// (호출부 `attach` 의 ☠︎ 주석). 여기서 크기 조건을 더 조이는 것으로는 못 막는다: 아틀라스 크기는
    /// 캐릭터 에셋마다 달라지므로 어떤 임계값도 다음 캐릭터에서 다시 뚫린다.
    private func locateSleepEyeTargets(in sceneRoot: SCNNode, character: SCNNode?) {
        closedEyeLeft = sceneRoot.childNode(withName: CheckCharacter3DScene.closedEyeLeftName, recursively: true)
        closedEyeRight = sceneRoot.childNode(withName: CheckCharacter3DScene.closedEyeRightName, recursively: true)
        // 같은 씬으로의 재-attach 면 값비싼 재질 탐색·텍스처 생성을 건너뛰고 캐시를 재사용한다. 씬이 교체됐으면
        // (다른 sceneRoot) 이전 얼굴 재질·디퓨즈는 죽은 참조이므로 캐시를 버리고 새 얼굴에서 다시 캡처한다.
        //
        // ★ 열쇠가 **둘**인 이유: 울트라 격발은 씬을 그대로 둔 채 그 아래 캐릭터만 갈아 끼운다
        //   (`swapCharacter`). sceneRoot 만 보면 "같은 씬이니 캐시 재사용"으로 빠져나가 **떼어낸 옛 캐릭터의
        //   재질**에 감은눈을 칠하게 되고, 화면의 캐릭터는 영영 눈을 못 감는다.
        if faceMaterial != nil, eyeCacheSceneRoot === sceneRoot, eyeCacheCharacterNode === character { return }
        // 나가는 3D 캐릭터의 자원을 맡겨 둔다(`ParkedEyeCache` 주석 — 울트라 원복이 이 노드를 도로 붙인다).
        parkOutgoingEyeCache(incoming: character)
        eyeCacheSceneRoot = sceneRoot
        eyeCacheCharacterNode = character
        faceMaterial = nil
        awakeDiffuse = nil
        sleepDiffuse = nil
        awakeFaceTexture = nil
        sleepFaceTexture = nil
        faceTextureDevice = nil
        if restoreParkedEyeCache(for: character) { return }
        var found: (material: SCNMaterial, image: CGImage, geometry: SCNGeometry?)?
        sceneRoot.enumerateHierarchy { node, stop in
            // 케이크 장식(v0.3.66 — 딸기 판 텍스처 512×256) · 이슬 병뚜껑(v0.3.74 — 512×128)도 얼굴이 아니다.
            // `check.cakeDecor` · `check.isulDecor` 를 조상으로 가진 노드는 건너뛴다(`AingDecor`).
            guard !AingDecor.isDecor(node) else { return }
            for material in node.geometry?.materials ?? [] {
                // 황금 아잉이·무지개 아잉이의 후광 판(512² CGImage)은 얼굴이 아니다 — 크기 조건을 만족하므로 이름으로 건너뛴다
                // (v0.3.54 · 무지개 후광도 같은 재질 이름 — `GoldAingFinish.makeHaloNode(name:cells:…)`).
                guard material.name != GoldAingFinish.haloMaterialName else { continue }
                let contents = material.diffuse.contents
                // CF 불투명 타입은 `as?` 가 항상 성공하므로 반드시 CFGetTypeID 로 판별한다.
                guard CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { continue }
                let cg = contents as! CGImage
                if cg.width >= 256 {
                    // 얼굴 지오메트리를 함께 잡아 눈 표면 UV 마스크(메시 기반 커버)에 넘긴다.
                    found = (material, cg, node.geometry)
                    stop.pointee = true
                    return
                }
            }
        }
        guard let (material, cg, geometry) = found else { return }
        faceMaterial = material
        awakeDiffuse = cg
        // 메시 기반 눈 커버(색 분류가 놓치는 눈두덩/안구 하이라이트까지 덮어 유령 눈두덩 제거). 1회 생성·캐시.
        sleepDiffuse = CheckCharacter3DScene.makeClosedEyesImage(faceImage: cg, geometry: geometry, character: character)
    }

    /// 지금 쥔 감은눈 자원을 그 캐릭터 노드와 함께 맡겨 둔다(`ParkedEyeCache` 주석). 새로 붙는 노드가 같은 노드면 맡길 게 없다.
    ///
    /// 맡기면서 나가는 노드를 **뜬 눈 모습**으로 돌려 둔다(얼굴 = 뜬 눈 CGImage · 감은 눈 선 숨김) — 화면에서 이미 떨어진 노드라
    /// 보이는 것은 없다. 얼굴을 CGImage 로 두는 이유: 맡긴 자원을 어떤 이유로 못 찾더라도(노드가 늦게 돌아와 밀려났다 등) 재탐색이
    /// 그 얼굴을 다시 알아본다(굽기 한 번이 더 들 뿐 눈은 산다). 선을 숨기는 이유: 자다가 격발을 맞으면 그 노드는 감은 선을 켠 채
    /// 떨어지고, 깨기(`endSleep`)는 **새로 선 노드**의 선만 끈다 — 돌아온 뒤 뜬 눈 위에 감은 선이 남는다.
    private func parkOutgoingEyeCache(incoming: SCNNode?) {
        parkedEyeCaches.removeAll { $0.node == nil }
        guard let outgoing = eyeCacheCharacterNode, outgoing !== incoming,
              let material = faceMaterial, let awake = awakeDiffuse else { return }
        material.diffuse.contents = awake
        for name in [CheckCharacter3DScene.closedEyeLeftName, CheckCharacter3DScene.closedEyeRightName] {
            outgoing.childNode(withName: name, recursively: true)?.isHidden = true
        }
        parkedEyeCaches.removeAll { $0.node === outgoing }
        parkedEyeCaches.append(ParkedEyeCache(node: outgoing, material: material,
                                              awake: awake, sleep: sleepDiffuse,
                                              awakeTexture: awakeFaceTexture, sleepTexture: sleepFaceTexture,
                                              device: faceTextureDevice))
        if parkedEyeCaches.count > Self.parkedEyeCacheLimit {
            parkedEyeCaches.removeFirst(parkedEyeCaches.count - Self.parkedEyeCacheLimit)
        }
    }

    /// 맡겨 둔 자원이 이 노드의 것이면 되찾는다. 재질이 여전히 그 노드에 달려 있는지까지 확인한다(아니면 재탐색).
    /// 씬은 묻지 않는다 — 격발이 화면을 덮는 순간 뷰가 처음 서면(캐릭터를 꺼 둔 사용자) 떼어 둔 노드가 **새 씬**으로 돌아오는데,
    /// 재질·그림은 노드에 딸린 것이라 그대로 쓸 수 있다(텍스처 디바이스가 다르면 뒤따르는 `prepareFaceTextures` 가 다시 만든다).
    /// 되찾은 얼굴은 맡길 때 뜬 눈 CGImage 로 돌려 둔 상태다 — 지금 뷰의 디바이스로 만든 텍스처면 바로 뜬 눈 텍스처를 얹고
    /// (자는 중이면 attach 의 sleeping 갈래가 감는다), 아니면 CGImage 를 둔 채 `prepareFaceTextures` 에 맡긴다(다른 디바이스의
    /// 텍스처를 재질에 남기지 않는다).
    private func restoreParkedEyeCache(for character: SCNNode?) -> Bool {
        guard let character, let index = parkedEyeCaches.firstIndex(where: { $0.node === character }) else { return false }
        let parked = parkedEyeCaches.remove(at: index)
        var attached = false
        character.enumerateHierarchy { node, stop in
            if node.geometry?.materials.contains(where: { $0 === parked.material }) == true {
                attached = true
                stop.pointee = true
            }
        }
        guard attached else { return false }
        faceMaterial = parked.material
        awakeDiffuse = parked.awake
        sleepDiffuse = parked.sleep
        awakeFaceTexture = parked.awakeTexture
        sleepFaceTexture = parked.sleepTexture
        faceTextureDevice = parked.device
        if !isSleeping, hasFaceTextures, let device = attachedView?.device, let parkedDevice = parked.device,
           device === parkedDevice {
            setFaceDiffuse(closed: false)
        }
        return true
    }

    // MARK: - 스프라이트 판정 · 캐릭터 교체

    /// 지금 서 있는 캐릭터의 id. 스프라이트면 런타임의 매니페스트, 아니면 내장 아잉.
    /// 울트라 격발이 "이미 그 캐릭터면 갈아입지 않는다"를 묻는 자리다.
    ///
    /// 3D 는 아잉과 황금 아잉이가 **같은 메시**라 종류로 못 가른다 — 캐릭터 노드에 붙은 금 표식(후광 노드)으로 가른다(v0.3.54).
    /// 이 판정이 "전부 아잉"이면 금 착용자가 아잉 착용자에게 울트라를 맞을 때 교체가 생략돼 내 금 아잉이 5초 서 있다(지도 함정 8).
    /// 무지개 아잉이(v0.3.59)도 같은 메시라 자기 표식(`RainbowAingFinish.haloNodeName`)으로 가른다 — 금과 무지개 사이의 울트라도 갈아입는다.
    var currentCharacterID: String {
        if let id = spriteRuntime?.manifest.id { return id }
        let character = facingNode?.childNodes.first
        if GoldAingFinish.isGold(character) { return CharacterCatalog.goldAingID }
        if RainbowAingFinish.isRainbow(character) { return CharacterCatalog.rainbowAingID }
        // 케이크 아잉이 둘(v0.3.66)도 같은 메시라 자기 표식(`CakeAingFinish.Kind.markerName`)으로 가른다 — 딸기 ↔ 초코 사이의 울트라도 갈아입는다.
        if let cake = CakeAingFinish.kind(of: character) { return cake.characterID }
        // 이슬 아잉이(v0.3.74)도 같은 메시라 자기 표식(`IsulAingFinish.markerName`)으로 가른다 — 이슬 ↔ 아잉 · 케이크 사이의 울트라도 갈아입는다.
        if IsulAingFinish.isIsul(character) { return CharacterCatalog.isulAingID }
        // 빼빼로 아잉이(v0.3.77)도 같은 메시 · 같은 몸 재질이라 자기 표식(`PeperoAingFinish.markerName`)으로만 가른다 — 빼빼로 ↔ 아잉 사이의 울트라도 갈아입는다.
        if PeperoAingFinish.isPepero(character) { return CharacterCatalog.peperoAingID }
        // 흑우 아잉이(v0.3.78)도 같은 메시라 자기 표식(`HwooAingFinish.markerName`)으로 가른다 — 흑우 ↔ 아잉 사이의 울트라도 갈아입는다.
        if HwooAingFinish.isHwoo(character) { return CharacterCatalog.hwooAingID }
        // 루비 아잉이(v0.3.78)도 같은 메시(몸 모양은 셰이더가 빚는다)라 자기 표식(`RubyAingFinish.markerName`)으로 가른다.
        if RubyAingFinish.isRuby(character) { return CharacterCatalog.rubyAingID }
        // 개발에 찌든 아잉이도 같은 메시라 자기 표식(`DevAingFinish.markerName`)으로 가른다.
        if DevAingFinish.isDev(character) { return CharacterCatalog.devAingID }
        // 부산 갈매기 아잉이도 같은 메시라 자기 표식(`RegionAingFinish.busanMarkerName`)으로 가른다.
        if RegionAingFinish.isBusan(character) { return CharacterCatalog.busanAingID }
        if RegionAingFinish.isSeoul(character) { return CharacterCatalog.seoulAingID }
        // 산타 아잉이도 같은 메시(팔 접기는 셰이더가 한다)라 자기 표식(`SantaAingFinish.markerName`)으로 가른다.
        if SantaAingFinish.isSanta(character) { return CharacterCatalog.santaAingID }
        // 순록 아잉이도 같은 메시라 자기 표식(`ReindeerAingFinish.markerName`)으로 가른다.
        if ReindeerAingFinish.isReindeer(character) { return CharacterCatalog.reindeerAingID }
        // 눈사람 아잉이(A13)도 같은 메시라 자기 표식(`SnowmanAingFinish.markerName`)으로 가른다 — 눈사람 ↔ 아잉 사이의 울트라도 갈아입는다.
        if SnowmanAingFinish.isSnowman(character) { return SnowmanAingFinish.characterID }
        return CharacterCatalog.builtInAingID
    }

    /// 울트라 격발 자세 — 지금 서 있는 캐릭터로 고른다(격발은 발신자 캐릭터로 갈아입은 **뒤** 요청되므로 그 캐릭터의 자세다).
    /// 빼빼로 · 산타 · 순록만 따로다(`ReactionActions.UltraRagePose.pepero` 주석 — 상자 밑 몸 · 막대 잘림 · `.santa` · `.reindeer` 주석 — 스트레치에서
    /// 털 방울 · 뿔 잘림).
    /// 재생(`perform`)과 재-attach 되재생(`reactionAction(for:)`)이 둘 다 여기서 읽는다.
    var ultraRagePose: ReactionActions.UltraRagePose {
        switch currentCharacterID {
        case CharacterCatalog.peperoAingID: .pepero
        case CharacterCatalog.santaAingID: .santa
        case CharacterCatalog.reindeerAingID: .reindeer
        default: .standard
        }
    }

    /// 헤드리스 검증 지점: 지금 몰고 있는 것이 스프라이트인가.
    var isSpriteCharacter: Bool { spriteRuntime != nil }

    /// 지금 붙어 있는 뷰의 씬(= 캐릭터 교체가 일어나는 자리). 뷰가 아직 마운트되지 않았으면 nil.
    var attachedScene: SCNScene? { attachedView?.scene }

    /// wrapper 아래에서 스프라이트 평면을 찾아 런타임을 잇는다. 없으면(3D 아잉) 둘 다 nil 로 내린다.
    ///
    /// **씬에서 스스로 판정하는 이유**: 씬을 세우는 사람이 셋이다(뷰의 `makeNSView` · `swapCharacter` ·
    /// 테스트). 그중 하나라도 "엔진에 알려 주기"를 빠뜨리면 스프라이트가 3D 취급을 받아 감은눈 파이프라인에
    /// 도로 물리고(☠︎) 클릭이 투명한 여백에서도 먹는다. 알려 주는 쪽에 기대지 않으면 그 갈래가 없다.
    private func bindSpriteRuntime(under node: SCNNode) {
        guard let plane = node.childNode(withName: SpriteCharacterNode.nodeName, recursively: true),
              let atlas = Self.diffuseImage(of: plane) else {
            spriteRuntime = nil
            spriteNode = nil
            stopSpriteTickLoop()
            isWalking = false
            return
        }
        spriteNode = plane
        // 이미 같은 아틀라스의 런타임을 들고 있으면 **그대로 둔다** — 재-attach 때마다 새로 만들면
        // 걷던 프레임·미러가 0 으로 되감겨, 울트라가 attach 를 두 번 부르는 사이 캐릭터가 정면으로 튄다.
        if let current = spriteRuntime, current.atlas === atlas { return }
        spriteRuntime = Self.makeRuntime(forAtlas: atlas)
        if spriteRuntime == nil {
            // 평면은 섰는데 매니페스트를 못 찾았다(카탈로그 밖 아틀라스). 프레임 전환·알파 판정을 할 수 없으니
            // 3D 경로로 접는다 — 클릭이 여백에서도 먹지만, 캐릭터가 사라지거나 터지지는 않는다.
            spriteNode = nil
        }
    }

    /// 아틀라스 이미지로 카탈로그에서 매니페스트를 되찾아 런타임을 만든다.
    /// 1순위는 **객체 아이덴티티**(뷰가 `CheckCharacter3DScene.atlasImage` 캐시를 쓰면 그대로 맞는다),
    /// 2순위는 픽셀 크기(테스트가 PNG 를 따로 디코드해 세운 씬).
    private static func makeRuntime(forAtlas atlas: CGImage) -> SpriteRuntime? {
        let catalog = CheckCharacter3DScene.catalog
        let sprites = catalog.allIDs.compactMap { catalog.manifest(id: $0) }.filter { $0.kind == .sprite }
        if let exact = sprites.first(where: { CheckCharacter3DScene.atlasImage(for: $0) === atlas }) {
            return SpriteRuntime(manifest: exact, atlas: atlas)
        }
        let sized = sprites.first { $0.atlas?.width == atlas.width && $0.atlas?.height == atlas.height }
        return sized.flatMap { SpriteRuntime(manifest: $0, atlas: atlas) }
    }

    /// 재질 디퓨즈가 CGImage 면 그것. CF 불투명 타입은 `as?` 가 늘 성공하므로 CFGetTypeID 로 판별한다.
    private static func diffuseImage(of node: SCNNode) -> CGImage? {
        guard let contents = node.geometry?.firstMaterial?.diffuse.contents,
              CFGetTypeID(contents as CFTypeRef) == CGImage.typeID else { return nil }
        return (contents as! CGImage)
    }

    /// 씬 안 캐릭터를 **뷰 재생성 없이** 갈아 끼우고 재-attach 까지 한다.
    /// 떼어낸 옛 캐릭터 노드를 돌려준다(실패하면 nil) — 호출부가 들고 있다가 `restoreCharacterNode` 로 되돌린다.
    ///
    /// 재-attach 가 필요한 이유는 `swapCharacter` 의 문서가 적어 뒀다: `modelExtent`(리액션 진폭)를 새 bbox 에서
    /// 다시 뽑고, 보관 중인 방향을 새 노드에 다시 먹인다. 그 경로가 여기서 처음으로 실제로 쓰인다.
    ///
    /// `scene` 은 헤드리스 검증용 주입점이다(뷰가 없으면 씬을 잡을 길이 없다). 프로덕션은 nil 로 둔다.
    @MainActor
    @discardableResult
    func swapCharacter(to manifest: CharacterManifest, in scene: SCNScene? = nil) -> SCNNode? {
        guard let target = scene ?? attachedView?.scene,
              let wrapper = reactionNode, let root = sceneRoot else { return nil }
        let previous = facingNode?.childNodes.first
        let atlas = CheckCharacter3DScene.atlasImage(for: manifest)
        guard CheckCharacter3DScene.swapCharacter(in: target, to: manifest, atlas: atlas) else { return nil }
        // 새 캐릭터를 **지금** GPU 에 올린다(텍스처·셰이더). 안 하면 그 일이 첫 렌더 때 렌더 스레드에서 일어나고,
        // 그동안 화면에는 직전 그림이 남는다 — 울트라가 전체화면으로 키운 직후면 그게 **늘어난 옛 캐릭터**다
        // (v0.3.21 신고: "아잉이가 0.5초 떴다가 바뀐 캐릭터로"). 뷰가 없으면(헤드리스·미마운트) 건너뛴다.
        if let view = attachedView, let installed = facingNode?.childNodes.first {
            _ = view.prepare(installed, shouldAbortBlock: nil)
        }
        // 매니페스트를 **이미 아는** 경로다. 런타임을 여기서 세워 두면 아래 attach 의 카탈로그 역추적이
        // 불필요해지고(같은 아틀라스면 그대로 유지된다), 아틀라스가 카탈로그 밖인 경우에도 정확하다.
        spriteRuntime = atlas.flatMap { SpriteRuntime(manifest: manifest, atlas: $0) }
        attach(node: wrapper, sceneRoot: root, view: attachedView)
        return previous
    }

    /// 떼어 뒀던 캐릭터 노드를 **그대로** 도로 붙이고 재-attach 한다. 다시 만들지 않는다 —
    /// 아잉을 재생성하면 USDZ 재로드 + 감은눈 굽기가 메인 스레드에서 또 돌고, 격발 원복은 5초 안에 일어난다.
    @MainActor
    @discardableResult
    func restoreCharacterNode(_ node: SCNNode) -> Bool {
        guard let wrapper = reactionNode, let root = sceneRoot, let facing = facingNode else { return false }
        for child in facing.childNodes {
            child.removeFromParentNode()
        }
        facing.addChildNode(node)
        // attach 가 씬에서 다시 판정하게 비워 둔다(되돌아온 것이 3D 인지 스프라이트인지 여기서 단정하지 않는다).
        spriteRuntime = nil
        attach(node: wrapper, sceneRoot: root, view: attachedView)
        return true
    }

    /// 뜬 눈/감은 눈 GPU 텍스처를 (재)준비한다. `device` 가 nil 이면 텍스처를 버리고 CGImage 폴백으로 남는다.
    /// 같은 디바이스로 이미 준비돼 있으면 no-op. 새로 만들었고 지금 자는 중이 아니면 뜬 눈 텍스처를 곧바로
    /// 재질에 얹는다 — 그래야 첫 프레임부터 SceneKit 이 CGImage 를 변환할 일이 아예 없다.
    private func prepareFaceTextures(device: (any MTLDevice)?) {
        guard let device, let awake = awakeDiffuse, let sleep = sleepDiffuse else {
            awakeFaceTexture = nil
            sleepFaceTexture = nil
            faceTextureDevice = nil
            return
        }
        if hasFaceTextures, let current = faceTextureDevice, current === device { return }
        let awakeTexture = Self.makeFaceTexture(awake, device: device)
        let sleepTexture = Self.makeFaceTexture(sleep, device: device)
        guard let awakeTexture, let sleepTexture else {
            // 한 장이라도 실패하면 둘 다 버린다 — 뜬 눈은 GPU, 감은 눈은 CGImage 같은 반쪽 상태를 두지 않는다.
            awakeFaceTexture = nil
            sleepFaceTexture = nil
            faceTextureDevice = nil
            return
        }
        awakeFaceTexture = awakeTexture
        sleepFaceTexture = sleepTexture
        faceTextureDevice = device
        if !isSleeping { setFaceDiffuse(closed: false) }
    }

    /// 얼굴 디퓨즈 CGImage 를 SceneKit 이 그대로 샘플할 수 있는 `MTLTexture` 로 올린다(밉맵 포함, GPU 전용 저장).
    ///
    /// **색공간**: SceneKit 은 CGImage 디퓨즈를 sRGB 로 보고 선형 공간에서 렌더한다(샘플 시 감마 해제 → 프레임버퍼
    /// 재인코딩). MTKTextureLoader 는 macOS 에서 CGImage 를 `.SRGB` 옵션과 무관하게 `rgba8Unorm`(선형) 으로 올리므로
    /// (실측) 그대로 쓰면 이중 인코딩으로 허옇게 뜬다 — 같은 저장소를 `rgba8Unorm_srgb` 로 다시 보는 텍스처 뷰를
    /// 돌려준다. 알파는 로더가 CGImage 를 premultiplied 로 그려 넣으므로 SceneKit 의 CGImage 경로(vPremultipliedAlpha)
    /// 와 같다. 밉맵을 함께 만드는 이유: SceneKit 의 기본 mipFilter 는 nearest 라 CGImage 경로도 밉맵을 쓴다 —
    /// 없으면 축소 시 더 날카롭게(다르게) 보인다. 동일성은 V0238OverlayTests 의 렌더 픽셀 diff 가 고정한다.
    /// 실패(로더 예외) 시 nil → 호출측이 CGImage 폴백을 유지한다.
    nonisolated static func makeFaceTexture(_ image: CGImage, device: any MTLDevice) -> (any MTLTexture)? {
        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [
            .generateMipmaps: true,
            .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue),
            .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
        ]
        guard let linear = try? loader.newTexture(cgImage: image, options: options) else { return nil }
        let srgbFormat: MTLPixelFormat
        switch linear.pixelFormat {
        case .rgba8Unorm: srgbFormat = .rgba8Unorm_srgb
        case .bgra8Unorm: srgbFormat = .bgra8Unorm_srgb
        case .rgba8Unorm_srgb, .bgra8Unorm_srgb: return linear
        default: return nil // 예상 밖 포맷(예: 16비트) — 색을 장담할 수 없으니 CGImage 폴백.
        }
        return linear.makeTextureView(pixelFormat: srgbFormat)
    }

    /// 얼굴 디퓨즈를 뜬 눈/감은 눈으로 바꾼다. GPU 텍스처가 있으면 그 객체를 대입하고(재변환 없음), 없으면
    /// CGImage 폴백. 어느 쪽이든 자원이 없으면 아무것도 하지 않는다(선만 토글 — 기존 계약).
    private func setFaceDiffuse(closed: Bool) {
        guard let faceMaterial else { return }
        if let awakeFaceTexture, let sleepFaceTexture {
            faceMaterial.diffuse.contents = closed ? sleepFaceTexture : awakeFaceTexture
            faceDiffuseTextureAssignments += 1
            return
        }
        if closed {
            guard let sleep = sleepDiffuse else { return }
            faceMaterial.diffuse.contents = sleep
        } else {
            guard let awake = awakeDiffuse else { return }
            faceMaterial.diffuse.contents = awake
        }
        faceDiffuseCGImageAssignments += 1
    }

    /// 감은 눈 적용: 얼굴 디퓨즈를 눈 덮은 버전으로 교체하고 감은 선 노드를 보인다.
    private func applyClosedEyes() {
        setFaceDiffuse(closed: true)
        closedEyeLeft?.isHidden = false
        closedEyeRight?.isHidden = false
    }

    /// 감은 눈 해제: 얼굴 디퓨즈를 원복하고 감은 선 노드를 숨긴다(멱등).
    private func restoreEyes() {
        setFaceDiffuse(closed: false)
        closedEyeLeft?.isHidden = true
        closedEyeRight?.isHidden = true
    }

    /// 눈 한 번 깜빡이기. 자는 눈 자산(캐시된 sleepDiffuse + 감은 선 노드)을 아주 짧게 켰다 끄는 것이 전부라
    /// 새 에셋도 픽셀 연산도 없다 — 리깅이 없어 눈꺼풀을 못 움직이는 이 모델에서 '살아 있음'을 만드는 유일한 수단.
    ///
    /// idle 일 때만 깜빡인다: 자는 중엔 이미 같은 자산으로 눈이 감겨 있고(깜빡이면 오히려 눈을 뜬다),
    /// 리액션 재생 중엔 그 연출이 표정을 쓰고 있다. 렌더가 정지된 동안(renderSuspended — 화면 슬립·잠금)도
    /// 물러난다: 아무도 못 보는데 FPS 를 올리고 텍스처를 바꿀 이유가 없다.
    /// 스프라이트는 이 경로를 타지 않는다: 깜빡임도 프레임이어야 하는데 전용 프레임이 없다(DECISIONS —
    /// "깜빡임·졸기는 프레임"). 막지 않으면 격발로 갈아입은 5초 동안 **떼어 둔 아잉의 재질**을 깜빡이며
    /// FPS 만 올린다(화면에는 아무 일도 안 일어난다).
    func blink() {
        guard spriteRuntime == nil else { return }
        guard renderActive, !renderSuspended, sleepDiffuse != nil, state == .idle else { return }
        blinkTask?.cancel()
        blinkTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // 유휴 6fps 에서 0.12초는 한 프레임도 안 잡혀 깜빡임이 통째로 보이지 않는다. 이 순간만 올리고
            // 곧바로 되돌린다(scheduleFPSReset 이 재생 중이면 유지, 아니면 idleFPS 로 복귀).
            self.setRenderFPS(Self.activeFPS)
            self.applyClosedEyes()
            try? await Task.sleep(for: .seconds(Self.blinkSeconds))
            guard !Task.isCancelled else { return }
            // 깜빡이는 사이 잠들었으면 눈을 뜨지 않는다 — 졸기 연출이 이 자산의 주인이다.
            if !self.isSleeping { self.restoreEyes() }
            self.scheduleFPSReset(after: 0)
        }
    }

    /// kind 별 이동/변형 SCNAction 을 만든다(말풍선·색종이 제외 — 순수 동작만). attach 재생·perform 이 공유한다.
    ///
    /// **스프라이트(SCNPlane)는 x·y 회전이 깨진다** — 이유와 대체안은 `ReactionActions` 의
    /// "2D 평면(스프라이트)용 대체 동작" 절 주석에 있다. 여기가 그 갈림길 **한 곳**이다(졸기만 예외 —
    /// 그건 재생 경로가 아니라 상태 진입이라 `drowsySinkAction()` 이 같은 판정을 한다).
    /// 판정을 `isSpriteCharacter`(= spriteRuntime != nil)로 두었으므로 앞으로 더할 캐릭터에도 자동으로 맞는다.
    ///
    /// 헤드리스 테스트가 직접 부를 수 있게 internal 이다(`wakeQuietly` 와 같은 이유) — 갈림길이 맞는지는
    /// 실제로 액션을 재생시켜 euler 를 재는 수밖에 없고, 그러려면 이 함수가 돌려주는 것을 봐야 한다.
    func reactionAction(for kind: ReactionKind) -> SCNAction? {
        let flat = isSpriteCharacter
        switch kind {
        case .hit:
            return ReactionActions.hit()                              // z 흔들기 + 스케일뿐 — 평면도 그대로 읽힌다
        case .commuteStart:
            let hop = modelExtent * 0.32
            return flat ? ReactionActions.flatCommuteStart(hop: hop) : ReactionActions.commuteStart(hop: hop)
        case .commuteEnd:
            return flat ? ReactionActions.flatCommuteEnd() : ReactionActions.commuteEnd()
        case .milestone:
            return ReactionActions.milestone(hop: modelExtent * 0.28) // 위치만 움직인다
        case .greeting:
            return ReactionActions.greetingNod()                      // 이미 z축 까딱이다
        case .wake:
            return ReactionActions.wake(tilt: modelExtent * 0.18)     // 세 축 절대 0 복원 + 이동뿐
        case .poked:
            return flat ? ReactionActions.flatPoked(extent: modelExtent)
                        : ReactionActions.poked(extent: modelExtent)
        case .ultraPoked:
            // ⚠️ 여기만 일부러 안 갈랐다. x ±12° 를 쓰지만 cos(12°)=0.978 이라 세로 단축이 **2.2%** 이고,
            //    같은 연출이 스케일을 ±14% 로 흔들고 있어 묻힌다. 12.5Hz 진동이라 눈에 잡히지도 않는다.
            //    (카드 뒤집기가 되는 y축 회전은 애초에 쓰지 않는다.)
            return ReactionActions.ultraPoked(extent: modelExtent, pose: ultraRagePose)
        case .goalAchieved:
            let hop = modelExtent * 0.34
            return flat ? ReactionActions.flatGoalAchieved(hop: hop) : ReactionActions.goalAchieved(hop: hop)
        case .ultraCharged, .rubyReward:
            return ReactionActions.ultraCharged()                     // 균일 스케일뿐
        case .drowsy:
            return nil
        }
    }

    /// 졸기 가라앉기 동작. `reactionAction(for:)` 이 `.drowsy` 에 nil 을 주므로(상태 진입이지 재생이 아니다)
    /// 평면 갈림길이 여기 한 번 더 필요하다. 두 호출부(attach 의 .sleeping 복원 · beginSleep)가 공유한다.
    /// `reactionAction(for:)` 과 같은 이유로 internal 이다 — 이 갈림길을 팩토리만 보고 검사하면
    /// **여기를 통째로 지워도 초록**이다(실측: 뮤테이션 M2 가 살아남았다).
    func drowsySinkAction() -> SCNAction {
        let tilt = modelExtent * 0.18
        return isSpriteCharacter ? ReactionActions.flatDrowsySink(tilt: tilt)
                                 : ReactionActions.drowsySink(tilt: tilt)
    }

    /// 렌더 FPS 를 설정한다(뷰가 아직 attach 되지 않았으면 no-op — attach 시점에 상태에 맞춰 다시 잡힌다).
    private func setRenderFPS(_ fps: Int) {
        attachedView?.preferredFramesPerSecond = fps
    }

    /// `seconds` 뒤 상태가 여전히 idle/sleeping 이면 FPS 를 유휴(idleFPS)로 되돌린다. 리액션이 이어지면 새로 스케줄된다.
    private func scheduleFPSReset(after seconds: TimeInterval) {
        fpsResetTask?.cancel()
        fpsResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled else { return }
            switch self.state {
            case .idle, .sleeping:
                self.setRenderFPS(Self.idleFPS)
            case .playing:
                break
            }
        }
    }

    var hasAttachedNode: Bool {
        reactionNode != nil
    }

    /// 현재 재생 상태. clock 으로 만료를 확인해 지난 리액션은 idle 로 본다.
    /// sleeping 은 만료가 없어 클릭(wake)·마일스톤·근무종료 인터럽트 전까지 유지된다.
    var state: State {
        expireIfNeeded()
        if isSleeping {
            return .sleeping
        }
        if let activeKind {
            return .playing(activeKind)
        }
        return .idle
    }

    private func expireIfNeeded() {
        if activeKind != nil, clock() >= activeUntil {
            activeKind = nil
        }
    }

    /// 리액션 요청. 우선순위/쿨다운을 판정해 수용되면 true. 수용 시 SCNAction 을 wrapper 에 건다.
    /// 완료는 clock 기반 만료(상태)와 호출측 워치독(예: 근무종료 숨김)에 맡긴다.
    ///
    /// 자는 중(sleeping)에는 별도 라우팅을 탄다: 클릭(wake/hit)은 화들짝으로 깨우고, 마일스톤/근무종료/
    /// 근무시작은 잠을 인터럽트하며, 재-졸기·인사는 무시된다("자는데 인사 안 함").
    @discardableResult
    func request(_ kind: ReactionKind) -> Bool {
        let now = clock()
        expireIfNeeded()

        if isSleeping {
            switch kind {
            case .drowsy, .greeting:
                // 재-졸기 요청·팀원 인사는 자는 동안 무시(자는데 깨우지도, 인사하지도 않는다).
                return false
            case .wake, .hit:
                // 자는 중 클릭 → 화들짝 + "깜빡 졸았다!" 로 깨운다(hit 쿨다운과 무관하게 즉시).
                beginWake(now: now)
                return true
            case .commuteStart, .commuteEnd, .milestone, .poked, .ultraPoked, .goalAchieved, .ultraCharged, .rubyReward:
                // 잠을 인터럽트하고 정상 재생으로 넘어간다(아래 일반 경로). .poked 는 잠을 깨운 뒤 이어서
                // 움찔+말풍선이 보이도록 endSleep 후 통상 경로로 흘린다(runReaction 이 resetPose 로 숙인
                // 포즈를 identity 로 스냅해 잔상 없이 움찔로 이어진다 — beginWake 의 화들짝과 구분).
                //
                // ⚠️ .goalAchieved/.ultraCharged 를 위의 `.drowsy, .greeting`(무시) 가지에 넣으면,
                //    자는 사이 목표를 달성하거나 보상을 받은 사용자에게 축하·통지가 **통째로 사라진다**.
                //    보상 쪽은 서버가 이미 재화를 올린 뒤라 그 손실에 짝이 없다 — 반드시 이쪽 가지다.
                endSleep()
            }
        }

        // wake 는 자는 중에만 유효(위 분기에서 처리). 깨어 있을 때 들어오면 재생할 것이 없다.
        if case .wake = kind {
            return false
        }

        if case .hit = kind, let last = lastHitAt, now.timeIntervalSince(last) < Self.hitCooldown {
            return false
        }

        if let active = activeKind, kind.priority <= active.priority {
            // A6: 근무종료 인사(commuteEnd) 재생 중 즉시 재시작하면 동순위(3)라 등장 폴짝이 거부되고
            //     "수고했어!" 말풍선이 잔류한다 — 이 방향만 우선순위 검사를 우회해 인터럽트 후 수용한다.
            let commuteRestart = (active == .commuteEnd && kind == .commuteStart)
            // 찌름(poked)은 곁가지 반응이라 어떤 동순위 요청에도 자리를 내준다: 재-찌름은 새 움찔+문구로
            // 갱신하고(배치마다 리액션 1회), 정상 리액션(출근/인사/축하 등)은 진행 중 찌름을 인터럽트한다.
            var activeIsPoked = false
            if case .poked = active { activeIsPoked = true }
            // 울트라 재수신(격발 중 또 도착)은 자기 자신에게만 자리를 내준다 — 새 문구·새 모션으로 갱신하고
            // 컨트롤러가 5초 타이머를 리셋한다. 이게 없으면 4 <= 4 에 걸려 두 번째 울트라가 조용히 씹힌다.
            var ultraRestart = false
            if case .ultraPoked = active, case .ultraPoked = kind { ultraRestart = true }
            // 보상/축하(goalAchieved·ultraCharged)는 재생 2.0~2.2초 동안 **어떤 동순위 요청에도 자리를 내준다**.
            // 이게 없으면 그 2초 사이 도착한 `.poked`(3) 가 3 <= 3 에 걸려 거부되는데, 호출부
            // (CheckOverlayWindow 의 handleReceivedPokes)는 request 의 반환값을 읽지 않고 take_pokes 는
            // 이미 원자적으로 소비를 끝냈다 — 그 찌름의 글자는 **복구 불가로 증발**한다.
            // 반대로 보상에는 배지 숫자·미션 행·missionNotice 라는 지속 증거가 따로 남는다.
            // 지속 증거가 있는 쪽이 양보하는 게 맞다. (예전엔 .milestone 이 2라 찌름이 언제나 이겼으므로
            //  이 손실 경로는 goalAchieved/ultraCharged 가 3으로 들어오면서 새로 생기는 것이다.)
            //
            // 단, 양보는 **동순위(3)에만** 한다. `.poked` 처럼 무조건 양보하게 두면 팀원 인사(1)나
            // 오늘 4시간(2)이 0.3초 만에 "루비 +3!" 을 지워 버린다 — 인사는 15초 폴링마다 흔하게 오고,
            // 그 말풍선은 재화가 늘었다는 **즉시 증거의 전부**다(지속 증거는 패널을 열어야 보인다).
            // 잃으면 안 되는 상대(찌름)는 정확히 동순위 3이므로 이 폭이면 충분하다.
            let sameRank = kind.priority == active.priority
            var activeIsReward = false
            if case .goalAchieved = active { activeIsReward = sameRank }
            if case .ultraCharged = active { activeIsReward = sameRank }
            if case .rubyReward = active { activeIsReward = sameRank }
            guard commuteRestart || activeIsPoked || ultraRestart || activeIsReward else {
                return false
            }
        }

        if activeKind != nil {
            interruptCurrent()
        }

        // drowsy 는 일회성 재생이 아니라 지속 상태(sleeping)로의 진입이다.
        if case .drowsy = kind {
            // 렌더 정지 중(화면 슬립·잠금)엔 잠들지 않는다: 졸기는 가라앉는 액션 + 💤 파티클 루프를 세우는데,
            // 파티클은 isPaused 를 무시하고 렌더 루프를 깨워 정지가 무효가 된다. 아무도 못 보는 졸기는 의미도 없다.
            // 컨트롤러의 canEnterDrowsy 도 같은 조건을 보지만, 진입 거부의 최종 문은 여기다.
            guard !renderSuspended else { return false }
            beginSleep()
            return true
        }

        if case .hit = kind {
            lastHitAt = now
        }
        activeKind = kind
        activeUntil = now.addingTimeInterval(kind.duration)

        setRenderFPS(Self.activeFPS)
        scheduleFPSReset(after: kind.duration + 0.1)
        perform(kind)
        return true
    }

    private func interruptCurrent() {
        reactionNode?.removeAction(forKey: Self.reactionActionKey)
        resetPose()
        removeTransientNodes()
        // 말풍선은 자체 타이머를 소유하므로 여기서 강제로 지우지 않는다.
        // (새 리액션이 자기 showBubble 로 교체하거나, 말풍선 없는 리액션이면 이전 타이머대로 소멸.)
    }

    private func resetPose() {
        guard let node = reactionNode else { return }
        node.scale = SCNVector3(1, 1, 1)
        node.eulerAngles = SCNVector3(0, 0, 0)
        node.position = SCNVector3(0, 0, 0)
    }

    private func removeTransientNodes() {
        guard let root = sceneRoot else { return }
        // ⚠️ 새 파티클을 만들 때마다 이 배열에 이름을 더해야 한다. 빠뜨리면 인터럽트(interruptCurrent) 뒤에도
        //    방출구 노드가 씬에 남아 다음 연출 위에 겹쳐 뜨고, 반복되면 노드가 계속 쌓인다.
        for name in [Self.confettiNodeName, Self.zzzNodeName, Self.goalSparkNodeName, Self.ultraChargeNodeName] {
            root.childNodes.filter { $0.name == name }.forEach { $0.removeFromParentNode() }
        }
    }

    // MARK: - 개별 리액션 동작 구성

    private func perform(_ kind: ReactionKind) {
        switch kind {
        case .hit:
            runReaction(ReactionActions.hit())
            showBubble("아얏!", seconds: Self.hitBubbleSeconds)
        case .commuteStart:
            runReaction(ReactionActions.commuteStart(hop: modelExtent * 0.32))
            if let override = commuteStartBubbleOverride {
                // A3: 넛지 자동 시작이면 안내 문구/시간으로 1회 교체하고 오버라이드를 소비한다.
                // 어떤 경로든 여기서 반드시 비운다(소비/폐기 모두) — 잔류가 다음 출근을 오염시키지 않게.
                commuteStartBubbleOverride = nil
                if clock().timeIntervalSince(override.setAt) <= Self.commuteStartOverrideLifetime {
                    showBubble(override.text, seconds: override.seconds)
                } else {
                    // 낡은 오버라이드(세팅 후 commuteStart 가 오지 않고 세션이 끝났던 것) — 평소 문구로.
                    showBubble("오늘도 화이팅!", seconds: Self.commuteStartBubbleSeconds)
                }
            } else {
                showBubble("오늘도 화이팅!", seconds: Self.commuteStartBubbleSeconds)
            }
        case .commuteEnd:
            runReaction(ReactionActions.commuteEnd())
            showBubble("수고했어!", seconds: Self.commuteEndBubbleSeconds)
        case .milestone:
            runReaction(ReactionActions.milestone(hop: modelExtent * 0.28))
            emitConfetti()
        case .greeting(let name):
            showBubble("\(name)님 출근!", seconds: Self.greetingBubbleSeconds)
            runReaction(ReactionActions.greetingNod())
        case .poked(let bubbleText):
            // 옆구리 콕 움찔 + 컨트롤러가 완성해 넘긴 문구. 노드 미연결(attach 전 수신)이면 runReaction 은
            // 자연 no-op 이고 showBubble 만 떠(peek 폴백 요구 충족).
            runReaction(ReactionActions.poked(extent: modelExtent))
            showBubble(bubbleText, seconds: Self.pokedBubbleSeconds)
        case .ultraPoked(let bubbleText):
            // 전체화면 격발. 노드 미연결(캐릭터를 꺼 둔 사용자에게 도착 등)이면 runReaction 은 자연 no-op 이고
            // 말풍선만 뜬다 — peek 와 같은 계약이라 "보낸이의 몫이 무음으로 증발"하는 경로가 없다.
            runReaction(ReactionActions.ultraPoked(extent: modelExtent, pose: ultraRagePose))
            showBubble(bubbleText, seconds: Self.ultraPokedBubbleSeconds)
        case .goalAchieved:
            runReaction(ReactionActions.goalAchieved(hop: modelExtent * 0.34))
            emitGoalSparks()
            showBubble("주간 목표 달성!", seconds: Self.goalBubbleSeconds)
        case .ultraCharged:
            runReaction(ReactionActions.ultraCharged())
            emitUltraCharge()
            showBubble(Self.missionRewardBubble, seconds: Self.ultraChargedBubbleSeconds)
        case .rubyReward(let amount):
            // `.ultraCharged` 와 같은 모션·같은 반짝임·같은 지속 — 숫자만 응답이 준 금액이다.
            runReaction(ReactionActions.ultraCharged())
            emitUltraCharge()
            showBubble(Self.rubyRewardBubble(amount: amount), seconds: Self.ultraChargedBubbleSeconds)
        case .drowsy, .wake:
            // drowsy/wake 는 request 에서 beginSleep/beginWake 로 직접 처리되어 이 경로로 오지 않는다.
            break
        }
    }

    // MARK: - 졸기 지속 상태(sleeping) / 깨우기(wake)

    /// 졸기 진입: 앞으로 천천히 숙이며 가라앉은 자세로 전이하고, **한숨 자고 스스로 깬다**.
    /// 자는 동안 💤 를 주기적으로 방출한다(zzzTask).
    ///
    /// 자동 기상이 없던 시절엔 한 번 잠들면 클릭·찔림·마일스톤·근무종료 전까지 눈을 감고 있어서,
    /// 조용히 일하는 사람에게는 감은 눈이 사실상 상시 상태였다(실사용 신고). 잠은 유한해야 한다.
    private func beginSleep() {
        isSleeping = true
        activeKind = nil
        fpsResetTask?.cancel()
        setRenderFPS(Self.idleFPS)
        if let node = reactionNode {
            resetPose()
            node.runAction(drowsySinkAction(), forKey: Self.reactionActionKey)
        }
        // 스프라이트는 **기울기(drowsySink)만** 걸고 텍스처는 건드리지 않는다(DECISIONS: 졸기는 프레임인데
        // 전용 졸기 프레임이 아직 없다). 아래 호출은 얼굴 재질이 없으므로 저절로 no-op 이다 — attach 가
        // 스프라이트에 감은눈 파이프라인을 태우지 않기 때문이고(☠︎ 주석), 그게 이 한 줄의 유일한 방어선이다.
        applyClosedEyes()
        startZzzLoop()
        scheduleSelfWake()
    }

    /// 이번 잠이 끝나면 **조용히** 눈을 뜬다(화들짝 wake 가 아니다 — 아무도 안 건드렸는데 놀라면 이상하다).
    /// 자는 사이 클릭·찔림 등으로 이미 깼으면 아무 일도 하지 않는다(isSleeping 재확인).
    private func scheduleSelfWake() {
        napTask?.cancel()
        var rng = SystemRandomNumberGenerator()
        let nap = DrowsyWindow.nextNapDuration(using: &rng)
        napTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(nap), tolerance: .seconds(2))
            guard let self, !Task.isCancelled, self.isSleeping else { return }
            self.wakeQuietly()
        }
    }

    /// 스스로 깨어남: 숙인 자세를 원래대로 되돌리고 눈을 뜬다. 말풍선도 소리도 없다.
    /// 헤드리스 테스트가 직접 부를 수 있게 internal 이다(napTask 를 실제로 재우지 않고 계약만 검증한다).
    func wakeQuietly() {
        guard isSleeping else { return }
        endSleep()
        if let node = reactionNode {
            node.removeAction(forKey: Self.reactionActionKey)
            if renderSuspended {
                // 정지 중(노드 isPaused)에 건 액션은 재개 순간 뒤늦게 재생된다 — 잠금 화면 뒤에서 깬 잠은 스냅으로 세운다.
                resetPose()
            } else {
                node.runAction(ReactionActions.drowsyRise(), forKey: Self.reactionActionKey)
            }
        }
    }

    /// 졸기 종료(잠 상태만 해제 — 포즈는 호출측이 처리). zzzTask 취소 + 💤 노드 정리 + 감은 눈 원복.
    /// 마일스톤/근무종료 인터럽트는 이후 runReaction(resetPose 포함)이 포즈를 복원한다.
    private func endSleep() {
        isSleeping = false
        zzzTask?.cancel()
        zzzTask = nil
        // 자동 기상 타이머도 함께 끊는다 — 안 끊으면 클릭으로 깬 뒤에 늦게 도착한 타이머가
        // (그 사이 다시 잠들었을 경우) 남의 잠을 깨운다.
        napTask?.cancel()
        napTask = nil
        removeTransientNodes()
        restoreEyes()
    }

    /// 자는 중 클릭으로 깨우기: 화들짝(현재 숙인 자세에서 스냅 복원 + 살짝 튀어오름) + "깜빡 졸았다!".
    /// resetPose 를 거치지 않고 현재(숙인) 트랜스폼에서 애니메이션해 자연스럽게 튀어오르게 한다.
    private func beginWake(now: Date) {
        endSleep()
        activeKind = .wake
        activeUntil = now.addingTimeInterval(ReactionKind.wake.duration)
        setRenderFPS(Self.activeFPS)
        scheduleFPSReset(after: 0.5)
        if let node = reactionNode {
            node.removeAction(forKey: Self.reactionActionKey)
            node.runAction(ReactionActions.wake(tilt: modelExtent * 0.18), forKey: Self.reactionActionKey)
        }
        showBubble("깜빡 졸았다!", seconds: Self.wakeBubbleSeconds)
    }

    /// 재생 중인 리액션을 즉시 끊고 idle 로 되돌린다. 울트라(우선순위 4)는 어떤 요청에도 자리를 내주지
    /// 않으므로, 근무 종료처럼 반드시 이겨야 하는 경로가 이 문으로 명시적으로 취소한다. 이 API 가 없으면
    /// 울트라 도중 근무를 끝냈을 때 꾸벅 인사(commuteEnd)가 조용히 거부되고 "수고했어!"가 안 뜬다.
    func cancelActiveReaction() {
        guard activeKind != nil else { return }
        interruptCurrent()
        activeKind = nil
        activeUntil = .distantPast
        // 이 두 줄이 없으면 울트라를 끊고 근무를 마친 뒤에도 30fps 렌더가 예약된 시각까지 계속 돈다.
        fpsResetTask?.cancel()
        setRenderFPS(Self.idleFPS)
    }

    /// 몸체 투영 캐시를 버린다. 캐시는 "카메라·모델이 고정이라 패널 위치와 무관"하다는 전제로 사는데,
    /// 울트라는 **뷰 크기 자체**를 바꾸므로 그 전제가 깨진다 — 크기 변경 양끝에서 반드시 부른다.
    func invalidateBodyHitCache() {
        cachedBodyViewRect = nil
        cachedBodyViewSize = nil
    }

    /// 외부(패널 숨김 등)에서 졸기 상태를 강제 종료한다. 포즈까지 identity 로 복원(잔상 방지).
    func stopSleeping() {
        guard isSleeping else { return }
        endSleep()
        resetPose()
    }

    // MARK: - 드래그 방향 바라보기

    /// facing 노드 y축 최대 회전각(라디안). ±40° — 드래그 방향을 향하되 과하지 않게.
    static let dragFacingAngle: CGFloat = ReactionActions.radians(40)
    /// facing 전용 SCNAction 키(같은 노드의 이전 방향 액션을 교체).
    private static let facingActionKey = "check.facing"

    /// 드래그 수평 방향을 바라보게 한다: -1(왼쪽)/0(정면)/+1(오른쪽). ±1 → facing 노드 y축 ~±40° 로 0.15s
    /// easeOut 회전, 0 → 0.2s 로 정면 복귀. 같은 방향 재호출은 no-op(== 가드). facing 노드는 리액션/idle 과
    /// 분리돼 있어 회전이 서로 간섭하지 않는다. 렌더가 돌 때만 보이므로 FPS 는 여기서 건드리지 않는다.
    ///
    /// `moving` 은 **드래그로 실제 이동 중인가**다(스프라이트 걷기). 기본값 false 라 기존 호출부는 한 글자도
    /// 안 바뀌고, 방향만 잡는 경로(보드 바라보기·정면 복귀)는 자동으로 "서 있음"이 된다.
    /// 3D 캐릭터에서는 이 인자가 아무 일도 하지 않는다 — 회전에는 걷기가 없다.
    func setDragFacing(_ direction: Int, moving: Bool = false) {
        let dir = direction == 0 ? 0 : (direction > 0 ? 1 : -1)
        // 정면을 보면서 걷지는 않는다(옆모습 걷기만 있다). 여기서 접지 않으면 moving 이 남아, 다음 ±1 이
        // 방향만 바뀐 채 "이동 중"으로 들어와 서 있는 캐릭터가 걷는다.
        let walking = dir != 0 && moving
        // ★ 이동 스탬프는 **가드보다 위**다. 같은 방향으로 계속 끌면 아래 가드가 조기 반환하는데, 그때 스탬프가
        //   갱신되지 않으면 걷기 감시 루프가 walkStopTimeout 뒤에 "멈췄다"고 판정해 **드래그 도중에**
        //   옆모습 idle 로 주저앉는다(= 끌고 있는데 다리가 멈춘다).
        if walking { lastDragMoveAt = clock().timeIntervalSinceReferenceDate }
        guard dir != dragFacing || walking != isWalking else { return }
        dragFacing = dir
        isWalking = walking
        applyDragFacingToNode()
        syncSpriteTickLoop()
    }

    /// 걷기만 끈다(방향은 건드리지 않는다). 손을 뗀 순간처럼 **방향의 주인이 따로 있는** 자리에서 쓴다 —
    /// 정면 복귀는 보드 계약이 정하지만(handleMouseUp 주석), "놓았는데 계속 걷는다"는 어느 경우에도 틀렸다.
    func setWalking(_ walking: Bool) {
        let next = walking && dragFacing != 0
        guard next != isWalking else { return }
        isWalking = next
        if next { lastDragMoveAt = clock().timeIntervalSinceReferenceDate }
        applyDragFacingToNode()
        syncSpriteTickLoop()
    }

    /// 보관 중인 `dragFacing` 을 facing 노드에 실제로 반영한다. 노드가 아직 없으면 no-op —
    /// 다음 `attach` 가 같은 함수로 밀어 넣으므로 방향이 유실되지 않는다.
    ///
    /// **각도 식은 여기 한 곳에만 둔다.** setDragFacing 과 attach 재적용이 각자 계산하면 언젠가 부호나
    /// 각도가 갈려, 드래그로 돌아본 각도와 재-attach 후 각도가 다른 기괴한 상태가 된다.
    private func applyDragFacingToNode() {
        if spriteRuntime != nil {
            applySpriteFacing()
            return
        }
        guard let facing = facingNode else { return }
        // 애니메이션 없이 즉시 스냅한다: 드래그 중 렌더는 유휴 6fps 라 0.15s 회전이 한두 프레임으로 쪼개져
        // "뚝뚝 끊기는" 느낌을 준다는 실사용 피드백 — 방향 전환은 그 프레임에 한 번에 돌아보는 게 낫다.
        facing.removeAction(forKey: Self.facingActionKey)
        facing.eulerAngles = SCNVector3(0, CGFloat(dragFacing) * Self.dragFacingAngle, 0)
    }

    /// 스프라이트의 방향·걷기를 **프레임**으로 준다(사용자 확정: "90도로 가자").
    ///   `0` = 정면 idle · `+1` = 옆모습 · `-1` = 같은 프레임 **수평 미러**(추가 에셋 0).
    /// 이동 중이면 옆모습 걷기, 방향만 잡고 멈추면 옆모습 idle.
    ///
    /// **y 회전을 쓰지 않는 이유**: 평면을 y축으로 40° 돌리면 옆을 보는 게 아니라 **카드가 기울어 보인다**
    /// (1차 웨이브 실측 — 90° 에서는 아예 선 하나가 된다). 그래서 facing 노드는 정면에 못 박고 텍스처만 바꾼다.
    /// 못 박기가 필요한 이유: 3D 로 서 있다가 교체된 스프라이트는 facing 에 옛 각도를 물려받는다.
    ///
    /// 즉시 스냅이다(보간 없음) — `setDragFacing` 의 -1/0/+1 계약 그대로. 유휴 6fps 에서 보간은 한두
    /// 프레임으로 쪼개져 "뚝뚝 끊기는" 느낌만 준다는 실사용 피드백이 그 계약의 근거다.
    private func applySpriteFacing() {
        guard let runtime = spriteRuntime, let node = spriteNode else { return }
        if let facing = facingNode {
            facing.removeAction(forKey: Self.facingActionKey)
            facing.eulerAngles = SCNVector3(0, 0, 0)
        }
        let key: String
        if dragFacing == 0 {
            key = CharacterManifest.StateKey.frontIdle
        } else if isWalking, runtime.hasState(CharacterManifest.StateKey.sideWalk) {
            key = CharacterManifest.StateKey.sideWalk
        } else {
            // 걷기가 없는 캐릭터는 **옆모습 idle 로 접는다**. 런타임의 자동 폴백은 frontIdle 이라
            // 여기서 묻지 않으면 "옆을 보라고 했는데 정면"이 된다(hasState 가 존재하는 이유).
            key = CharacterManifest.StateKey.sideIdle
        }
        runtime.setState(key, mirrored: dragFacing < 0, now: clock().timeIntervalSinceReferenceDate)
        runtime.applyToNode(node)
    }

    /// 걷기 프레임을 한 칸 진행시킨다. **바뀌었을 때만** 노드를 만진다(매 틱 재질을 건드리면 유휴 6fps
    /// 에서도 쓸데없는 GPU 작업이 깔린다). 테스트가 시계를 직접 밀어 결정적으로 검증하는 지점이다.
    @discardableResult
    func advanceSpriteFrame(now: TimeInterval) -> Bool {
        guard let runtime = spriteRuntime, let node = spriteNode, runtime.tick(now: now) else { return false }
        runtime.applyToNode(node)
        return true
    }

    /// 헤드리스 검증 지점: 지금 그리고 있는 스프라이트 상태·프레임·미러.
    var spriteFrameState: (state: String, frame: Int, mirrored: Bool)? {
        guard let runtime = spriteRuntime else { return nil }
        return (runtime.stateKey, runtime.frameIndex, runtime.mirrored)
    }

    /// 걷는 동안에만 틱 루프를 돌린다(idle 은 프레임이 하나뿐이라 돌 이유가 없다).
    private func syncSpriteTickLoop() {
        if isWalking, spriteRuntime != nil {
            startSpriteTickLoop()
        } else {
            stopSpriteTickLoop()
        }
    }

    private func startSpriteTickLoop() {
        guard spriteTickTask == nil else { return }
        // 유휴 6fps 에서 프레임이 140ms 마다 바뀌면 렌더가 그 사이를 못 잡아 걷기가 통째로 안 보인다
        // (`blink` 가 0.12초 동안 FPS 를 올리는 것과 같은 이유). 드래그는 사용자가 붙들고 있는 짧은 순간이다.
        setRenderFPS(Self.activeFPS)
        let sleep = spriteTickSleep
        let interval = Self.spriteTickInterval
        spriteTickTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                await sleep(interval)
                guard let self, !Task.isCancelled, self.isWalking else { return }
                let now = self.clock().timeIntervalSinceReferenceDate
                // 드래그 이벤트는 마우스가 멈추면 **오지 않는다**. 그래서 "멈췄다"를 말해 줄 사람이 여기밖에 없다.
                if now - self.lastDragMoveAt > Self.walkStopTimeout {
                    self.setWalking(false)   // 이 안에서 이 루프가 취소된다
                    return
                }
                self.advanceSpriteFrame(now: now)
            }
        }
    }

    private func stopSpriteTickLoop() {
        guard spriteTickTask != nil else { return }
        spriteTickTask?.cancel()
        spriteTickTask = nil
        // 재생 중이면 유지하고, 아니면 유휴로 되돌린다(리액션의 FPS 예약과 같은 판정을 재사용한다).
        scheduleFPSReset(after: 0)
    }

    /// 헤드리스 검증 지점: 현재 바라보는 방향.
    var currentDragFacing: Int { dragFacing }

    // MARK: - A1 캐릭터 몸체 히트 판정(투영 프리체크 + 지오메트리 hitTest)

    /// 몸체 히트 판정을 할 수 있는 상태인지: 뷰가 attach 되고 창에 올라와 있어야 한다(지연 마운트 전엔 false → 통과).
    var hasAttachedView: Bool {
        attachedView?.window != nil
    }

    /// 화면 좌표 `screenPoint` 가 캐릭터 "몸체"(실제 지오메트리) 위인지. 2단 판정:
    /// (1) 캐시된 투영 bbox(뷰 로컬, 12pt 인플레이트) 프리체크 — 화면 어디를 움직여도 값싼 rect 검사로 걸러
    ///     대부분의 이동에서 hitTest 를 피한다. (2) 통과한 점만 SCNView.hitTest 로 지오메트리 정밀 확정.
    /// 뷰가 없거나(지연 마운트) 창이 없으면 항상 false(완전 통과).
    ///
    /// **스프라이트는 3단이다.** 평면 한 장이라 지오메트리 히트는 **투명한 여백에서도 난다** — 3D 아잉은
    /// 메시가 곧 몸이라 없던 문제다. 그래서 히트 지점의 UV 를 알파 마스크로 한 번 더 확인한다.
    /// 프리체크 rect·캐시는 두 갈래가 공유한다(평면 bbox 도 똑같이 투영된다).
    func isBodyAtScreenPoint(_ screenPoint: NSPoint) -> Bool {
        guard let view = attachedView, let window = view.window else { return false }
        let windowPoint = window.convertPoint(fromScreen: screenPoint)
        let local = view.convert(windowPoint, from: nil)
        if let rect = projectedBodyViewRect(in: view), rect.contains(local) == false {
            return false // 프리체크 탈락(투영 rect 계산 실패 시엔 통과시켜 hitTest 로 확정).
        }
        return isBodyHit(atViewPoint: local, renderer: view)
    }

    /// 판정의 둘째 · 셋째 단 — 뷰(렌더러) 좌표 `local` 의 지오메트리 맞음이 몸인가. 창 · 프리체크와 떨어져 있어 시험이 창 없는
    /// 오프스크린 렌더러(`SCNRenderer`)로 이 판정을 그대로 부른다(뚜껑 투영점 = 거짓 · 몸 가운데 = 참).
    func isBodyHit(atViewPoint local: CGPoint, renderer: SCNSceneRenderer) -> Bool {
        let hits = renderer.hitTest(local, options: [
            .rootNode: reactionNode as Any,      // 캐릭터 서브트리만(색종이·💤 노드 제외).
            .boundingBoxOnly: false,             // 지오메트리 정밀.
            .ignoreHiddenNodes: true,
            // 황금 아잉이·무지개 아잉이의 후광 판은 몸이 아니다(v0.3.54 · v0.3.59 — 같은 카테고리 비트) — 그 비트만 빼고 묻는다.
            // 안 빼면 몸 둘레 2배 정사각이 클릭을 먹어 바탕화면이 안 눌린다(투명한 빛 위 클릭이 우리 창에 걸린다).
            .categoryBitMask: GoldAingFinish.bodyHitCategoryMask
        ])
        if let runtime = spriteRuntime, let plane = spriteNode {
            guard let hit = hits.first(where: { $0.node === plane }) else { return false }
            // ★ `atlasUV` 를 반드시 거친다 — `runtime.isOpaque(planeUV:)` 가 그 변환을 감싸고 있다.
            //   hitTest 가 주는 UV 는 `contentsTransform` 이 걸리기 **전**의 지오메트리 UV 라(1차 웨이브 실측),
            //   마스크에 그대로 먹이면 **아틀라스 전체 기준**으로 조회해 엉뚱한 프레임의 알파를 본다
            //   (2-A 뮤테이션 실측: 800점 중 327점 불일치 — 걷는 동안에만 클릭이 빗나가는 결함).
            return runtime.isOpaque(planeUV: hit.textureCoordinates(withMappingChannel: 0))
        }
        // 케이크 장식(v0.3.66 — 딸기 · 초 · 크림) · 이슬 병뚜껑(v0.3.74)은 몸이 아니다(후광과 같은 결정). 장식 루트를 조상으로 가진 맞음은 빼고 센다 —
        // 장식 뒤에 몸이 있으면 그 몸 맞음이 남으므로 몸 앞의 딸기를 눌러도 몸이다.
        return hits.contains { !AingDecor.isDecor($0.node) }
    }

    /// 캐릭터 노드 bbox 8코너를 뷰로 투영해 만든 몸체 영역(뷰 로컬, bob/sway 대비 12pt 인플레이트). 1회 계산 후 캐시.
    /// 투영은 카메라·모델이 고정이라 패널 위치와 무관하게 안정적이므로 재배치/드래그로 무효화할 필요가 없다.
    private func projectedBodyViewRect(in view: SCNView) -> NSRect? {
        // 크기가 같을 때만 캐시를 믿는다. 이 한 줄이 "무효화를 부를 사람"에 대한 의존을 통째로 없앤다 —
        // 무효화 호출이 크기 변경보다 **먼저** 일어나는 순서(격발 종료가 그렇다: invalidate → setFrame)에서는
        // 그 사이에 낀 조회 하나가 옛 크기의 rect 를 다시 박아 넣을 수 있기 때문이다.
        if let cachedBodyViewRect, cachedBodyViewSize == view.bounds.size { return cachedBodyViewRect }
        guard let node = reactionNode, view.bounds.width > 1, view.bounds.height > 1 else { return nil }
        // 몸만(케이크 장식 · 이슬 병뚜껑 제외 — 장식 맞음은 어차피 몸이 아니다). 장식이 없으면 SceneKit 값 그대로다.
        let (minB, maxB) = AingDecor.bodyBoundingBox(of: node)
        let corners = [
            SCNVector3(minB.x, minB.y, minB.z), SCNVector3(maxB.x, minB.y, minB.z),
            SCNVector3(minB.x, maxB.y, minB.z), SCNVector3(maxB.x, maxB.y, minB.z),
            SCNVector3(minB.x, minB.y, maxB.z), SCNVector3(maxB.x, minB.y, maxB.z),
            SCNVector3(minB.x, maxB.y, maxB.z), SCNVector3(maxB.x, maxB.y, maxB.z)
        ]
        var minX = CGFloat.greatestFiniteMagnitude, minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude, maxY = -CGFloat.greatestFiniteMagnitude
        for corner in corners {
            let world = node.convertPosition(corner, to: nil)
            let projected = view.projectPoint(world)
            minX = min(minX, CGFloat(projected.x)); maxX = max(maxX, CGFloat(projected.x))
            minY = min(minY, CGFloat(projected.y)); maxY = max(maxY, CGFloat(projected.y))
        }
        guard maxX > minX, maxY > minY else { return nil }
        let rect = NSRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY).insetBy(dx: -12, dy: -12)
        cachedBodyViewRect = rect
        cachedBodyViewSize = view.bounds.size   // 이 rect 가 유효한 유일한 크기.
        return rect
    }

    private func startZzzLoop() {
        zzzTask?.cancel()
        zzzTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.isSleeping else { return }
                // 렌더 정지 중엔 스폰만 건너뛴다(타이머는 산다): 파티클은 isPaused 를 무시하고 렌더 루프를 깨운다.
                if !self.renderSuspended { self.spawnZzzBurst() }
                let sleep = self.zzzSleep
                await sleep(Self.zzzIntervalSeconds)
            }
        }
    }

    /// wrapper 에 리액션 시퀀스를 건다. 시퀀스는 identity 에서 시작해 identity 로 끝나므로 잔상이 남지 않는다.
    /// 상태 만료(idle 복귀)는 clock(expireIfNeeded)이 담당한다(렌더 루프 유무와 무관하게 결정적).
    ///
    /// 렌더 정지 중(renderSuspended)에는 **걸지 않는다** — 숨김 패널 규약과 같은 선택이다: 그쪽은 노드가 없어 모션이
    /// 자연 no-op 이고 상태·말풍선만 남는다(peek 이 그 위에 서 있다). 여기서도 요청은 수용돼 상태(clock 만료)·말풍선·
    /// 우선순위는 그대로 흐르고 모션만 빠진다. 대안(재개 후 재생)은 정지 중 걸린 액션이 β2 의 isPaused 해제 순간
    /// 한꺼번에 튀는 바로 그 증상이라 택하지 않는다. 정지 전에 이미 걸린 액션은 clock 만료 여부로 재개 시 정리한다.
    private func runReaction(_ action: SCNAction) {
        guard let node = reactionNode, !renderSuspended else { return }
        resetPose()
        node.runAction(action, forKey: Self.reactionActionKey)
    }

    /// 재개(renderSuspended true→false) 직후 정리: 정지 중 clock 으로 만료된 리액션이 노드에 액션·파티클을 남겨 뒀으면
    /// 걷어낸다 — 안 걷어내면 β2 가 isPaused 를 푸는 첫 프레임에 옛 모션이 뒤늦게 튄다. 아직 만료 전이면 그대로
    /// 이어서 재생하게 두고(0.x초 잔여), 자는 중(drowsySink 가 같은 키)은 건드리지 않는다.
    private func reconcileAfterResume() {
        expireIfNeeded()
        guard activeKind == nil, !isSleeping, let node = reactionNode,
              node.action(forKey: Self.reactionActionKey) != nil || sceneRoot?.childNodes.contains(where: {
                  $0.name == Self.confettiNodeName || $0.name == Self.goalSparkNodeName || $0.name == Self.ultraChargeNodeName
              }) == true
        else { return }
        interruptCurrent()
        fpsResetTask?.cancel()
        setRenderFPS(Self.idleFPS)
    }

    // MARK: - 말풍선(공통)

    /// 말풍선을 `text` 로 띄우고 `seconds` 뒤 자체 페이드로 소멸시킨다. 중복 호출 시 이전 타이머를 리셋한다
    /// (새 리액션이 자기 텍스트/지속시간으로 즉시 교체). 텍스트 변화는 SwiftUI 가 관찰해 페이드한다.
    func showBubble(_ text: String, seconds: Double) {
        greetingClearTask?.cancel()
        greetingText = text
        greetingClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.greetingText = nil
        }
    }

    // MARK: - 색종이 버스트(마일스톤)

    private func emitConfetti() {
        guard let root = sceneRoot, !renderSuspended else { return }
        removeTransientNodes()
        let emitter = SCNNode()
        emitter.name = Self.confettiNodeName
        emitter.position = SCNVector3(0, modelExtent * 0.5, 0)
        emitter.addParticleSystem(ReactionActions.confettiSystem())
        root.addChildNode(emitter)
        // 버스트 후 제거(전력 배려 — 파티클을 남기지 않는다).
        emitter.runAction(.sequence([.wait(duration: 1.5), .removeFromParentNode()]))
    }

    // MARK: - 목표 달성 / 보상 파티클

    /// 주간 목표 달성 스파크: **발밑에서 솟는다**(색종이는 머리 위에서 떨어진다). emitConfetti 와 같은 규약 —
    /// removeTransientNodes 선행 + 이름 부여 + 자가 제거.
    private func emitGoalSparks() {
        guard let root = sceneRoot, !renderSuspended else { return }
        removeTransientNodes()
        let emitter = SCNNode()
        emitter.name = Self.goalSparkNodeName
        emitter.position = SCNVector3(0, -modelExtent * 0.45, 0)
        emitter.addParticleSystem(ReactionActions.goalSparkSystem())
        root.addChildNode(emitter)
        emitter.runAction(.sequence([.wait(duration: 2.4), .removeFromParentNode()]))
    }

    /// 보상 파티클: 몸을 감싼 껍질에서 태어나 **껍질이 오므라들며** 안으로 모인다.
    ///
    /// 수렴을 파티클 속도의 음수(-1.1)로 만들지 않는다: 이 저장소에 음수 속도 선례가 0이고,
    /// `#expect(velocity < 0)` 는 방금 넣은 세터를 되읽을 뿐이라 SceneKit 이 그 값을 클램프해
    /// **파티클이 하나도 안 보여도 테스트는 초록**이다(ImageRenderer 가 Menu 를 못 그린 것과 같은 사각지대).
    /// 대신 양수 속도 + 방출구 노드를 SCNAction 으로 오므린다 — SCNAction 은 이 파일이 이미 값으로
    /// 검증하고 있는 언어다(collapse 액션의 존재를 테스트가 키로 확인한다).
    private func emitUltraCharge() {
        guard let root = sceneRoot, !renderSuspended else { return }
        removeTransientNodes()
        let emitter = SCNNode()
        emitter.name = Self.ultraChargeNodeName
        emitter.position = SCNVector3(0, 0, 0)   // 몸 중심 — 수렴점이 곧 캐릭터다.
        emitter.addParticleSystem(ReactionActions.ultraChargeSystem(extent: modelExtent))
        root.addChildNode(emitter)
        // 방출 반경(= 노드 스케일)을 흡수 구간과 같은 0.70s 동안 0.12 까지 조인다 → 태어나는 자리가
        // 매 프레임 중심에 가까워져 '빨려든다'로 읽힌다. 키를 주는 이유는 테스트가 이 액션을 집어내기 위해서다.
        let collapse = SCNAction.scale(to: 0.12, duration: 0.70)
        collapse.timingMode = .easeIn
        emitter.runAction(collapse, forKey: Self.ultraChargeCollapseKey)
        emitter.runAction(.sequence([.wait(duration: 1.8), .removeFromParentNode()]))
    }

    // MARK: - 💤 Z 노드(졸기)

    /// 💤 한 묶음(3개)을 머리 위 빈 코너에서 위로 떠오르게 방출한다. 각 묶음 컨테이너는 수명 후 자가 제거되며,
    /// 자는 동안 zzzTask 가 주기적으로 다시 호출한다. 깨거나 인터럽트되면 removeTransientNodes 로 일괄 정리.
    private func spawnZzzBurst() {
        guard let root = sceneRoot else { return }
        let container = SCNNode()
        container.name = Self.zzzNodeName
        // 머리 위 오른쪽 빈 코너에서 시작해 위로 떠오른다(캐릭터가 프레임을 꽉 채우므로 빈 코너를 쓴다).
        container.position = SCNVector3(modelExtent * 0.3, modelExtent * 0.25, modelExtent * 0.1)
        root.addChildNode(container)
        for index in 0..<3 {
            let z = ReactionActions.makeZNode(extent: modelExtent)
            z.opacity = 0
            z.position = SCNVector3(modelExtent * 0.04 * CGFloat(index), 0, 0)
            container.addChildNode(z)
            let rise = modelExtent * 0.32
            let delay = Double(index) * 0.5
            let float = SCNAction.sequence([
                .wait(duration: delay),
                .group([
                    .fadeIn(duration: 0.3),
                    .moveBy(x: modelExtent * 0.06, y: rise, z: 0, duration: 1.6)
                ]),
                .fadeOut(duration: 0.4),
                .removeFromParentNode()
            ])
            z.runAction(float)
        }
        container.runAction(.sequence([.wait(duration: 3.0), .removeFromParentNode()]))
    }
}

/// 리액션 SCNAction/파티클/포즈를 만드는 순수 팩토리. 시각 스냅샷 테스트가 정지 포즈로도 재사용한다.
enum ReactionActions {
    static func radians(_ degrees: CGFloat) -> CGFloat {
        degrees * .pi / 180
    }

    /// 때리면 아파하기: 순간 찌부 → 스프링 복원(오버슈트 2회 감쇠) + 좌우 부르르(±8°, 3회).
    static func hit() -> SCNAction {
        let identity = SCNVector3(1, 1, 1)
        let squashed = SCNVector3(1.28, 0.62, 1.28)
        let over1 = SCNVector3(0.90, 1.14, 0.90)
        let over2 = SCNVector3(1.08, 0.94, 1.08)
        let over3 = SCNVector3(0.97, 1.04, 0.97)
        let squashPose = SCNAction.scaleKeyframe(from: identity, to: squashed, duration: 0.08, timing: .easeOut)
        let up1 = SCNAction.scaleKeyframe(from: squashed, to: over1, duration: 0.12, timing: .easeInEaseOut)
        let down1 = SCNAction.scaleKeyframe(from: over1, to: over2, duration: 0.12, timing: .easeInEaseOut)
        let up2 = SCNAction.scaleKeyframe(from: over2, to: over3, duration: 0.10, timing: .easeInEaseOut)
        let settle = SCNAction.scaleKeyframe(from: over3, to: identity, duration: 0.10, timing: .easeInEaseOut)
        let scaleSeq = SCNAction.sequence([squashPose, up1, down1, up2, settle])

        // 좌우 부르르: z축 ±8° 3회 감쇠 후 0 복귀. 총 길이를 scale 시퀀스(0.52)에 맞춘다.
        let a = radians(8)
        let shudder = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: a, duration: 0.06),
            .rotateTo(x: 0, y: 0, z: -a, duration: 0.10),
            .rotateTo(x: 0, y: 0, z: a * 0.6, duration: 0.10),
            .rotateTo(x: 0, y: 0, z: -a * 0.4, duration: 0.10),
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.10)
        ])
        return .group([scaleSeq, shudder])
    }

    /// 콕 찔려 지랄발광(화들짝 대소동): 콕 찔린 순간 크게 움츠렸다가 위로 펄쩍 뛰어오르고, 공중에서 몸을
    /// 좌우로 마구 흔들며(z ±26°) 반 바퀴 스핀(y 0→180→0)으로 어질어질 돌다, 착지 바운스(작은 재점프)를
    /// 거쳐 잔떨림으로 잦아든다. hit(제자리 아파하기)와 달리 실제로 뛰어오르며 난리치는 큰 모션이다.
    /// 총 ≈2.35s, scale·euler·position 모두 identity 로 끝난다(이동 합계 0 — 수직 점프만, 수평 드리프트 없음).
    static func poked(extent: CGFloat) -> SCNAction {
        pokedAction(extent: extent, yaw: 1)
    }

    /// 평면(스프라이트)용 콕찔림. `poked` 와 **스케일·이동·타이밍이 한 톨도 다르지 않고**
    /// y축 반 바퀴 스핀만 죽인다(yaw 0). 두 벌을 따로 적으면 한쪽만 고쳐져 길이가 갈라진다 —
    /// `ReactionKind.poked.duration` 이 이 길이에 맞춰져 있어서 갈라지면 모션이 잘린다.
    static func flatPoked(extent: CGFloat) -> SCNAction {
        pokedAction(extent: extent, yaw: 0)
    }

    /// `yaw` 는 y축 스핀 배율이다(1 = 3D 원본, 0 = 평면용).
    private static func pokedAction(extent: CGFloat, yaw: CGFloat) -> SCNAction {
        let identity = SCNVector3(1, 1, 1)
        // 점프 높이: 검증된 commuteStart(0.32)보다 살짝 큰 0.38(창 클리핑 여유 안).
        let hop = extent * 0.38

        // 1) 화들짝 스케일: 순간 크게 움츠림(y 0.72) → 도약하며 위로 크게 스트레치(y 1.22).
        //    2~3) 공중 난리 스케일 흔들림 → 착지 앞뒤 squash → 잔떨림 없이 identity 로 정착.
        let crouch = SCNVector3(1.18, 0.72, 1.18)     // 화들짝 움츠림
        let launch = SCNVector3(0.90, 1.22, 0.90)     // 도약 스트레치
        let airA = SCNVector3(1.08, 0.94, 1.08)       // 공중 wobble 1
        let airB = SCNVector3(0.94, 1.08, 0.94)       // 공중 wobble 2
        let landSquash = SCNVector3(1.16, 0.80, 1.16) // 1차 착지 찌부
        let rebUp = SCNVector3(0.94, 1.10, 0.94)      // 재점프 스트레치
        let rebSquash = SCNVector3(1.10, 0.90, 1.10)  // 2차 착지 찌부
        let scaleSeq = SCNAction.sequence([
            .scaleKeyframe(from: identity, to: crouch, duration: 0.08, timing: .easeOut),
            .scaleKeyframe(from: crouch, to: launch, duration: 0.24, timing: .easeOut),
            .scaleKeyframe(from: launch, to: airA, duration: 0.42, timing: .easeInEaseOut),
            .scaleKeyframe(from: airA, to: airB, duration: 0.42, timing: .easeInEaseOut),
            .scaleKeyframe(from: airB, to: landSquash, duration: 0.20, timing: .easeInEaseOut),
            .scaleKeyframe(from: landSquash, to: rebUp, duration: 0.13, timing: .easeOut),
            .scaleKeyframe(from: rebUp, to: rebSquash, duration: 0.13, timing: .easeInEaseOut),
            .scaleKeyframe(from: rebSquash, to: identity, duration: 0.73, timing: .easeInEaseOut)
        ])

        // 회전: z축 플레일(±26°, 여러 번)과 y축 반 바퀴 스핀(0→180→0)을 한 rotateTo 스트림에 합쳐 절대각으로
        //   보간한다(euler 두 축을 group 으로 동시에 돌리면 서로 덮어써 어긋나므로 단일 시퀀스로 묶는다).
        //   반 바퀴만 나갔다 되돌아와 어지럽지 않게 정확히 euler 0 으로 끝난다.
        let z = radians(26)
        let rotSeq = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.32),                              // 화들짝·도약 중 정자세
            .rotateTo(x: 0, y: radians(60) * yaw, z: z, duration: 0.16),                    // 공중 난리 시작
            .rotateTo(x: 0, y: radians(120) * yaw, z: -z * 0.92, duration: 0.16),
            .rotateTo(x: 0, y: radians(180) * yaw, z: z * 0.85, duration: 0.18),            // 스핀 정점(반 바퀴)
            .rotateTo(x: 0, y: radians(120) * yaw, z: -z * 0.77, duration: 0.17),
            .rotateTo(x: 0, y: radians(60) * yaw, z: z * 0.62, duration: 0.17),
            .rotateTo(x: 0, y: 0, z: -z * 0.46, duration: 0.20),                      // 착지·스핀 복귀
            .rotateTo(x: 0, y: 0, z: z * 0.35, duration: 0.13),                       // 재점프 흔들림
            .rotateTo(x: 0, y: 0, z: -z * 0.23, duration: 0.13),
            .rotateTo(x: 0, y: 0, z: z * 0.15, duration: 0.16),                       // 잔떨림 감쇠
            .rotateTo(x: 0, y: 0, z: -z * 0.11, duration: 0.16),
            .rotateTo(x: 0, y: 0, z: z * 0.07, duration: 0.14),
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.27)                              // identity 정지
        ])
        rotSeq.timingMode = .easeInEaseOut

        // 수직 점프(위로만, 수평 드리프트 없음). 큰 도약 → 공중 체공 → 착지 → 작은 재점프(첫 점프의 40%) → 착지.
        //   moveBy 합이 0 이라 원위치로 복귀한다(+hop -hop +0.4hop -0.4hop = 0).
        let up = SCNAction.moveBy(x: 0, y: hop, z: 0, duration: 0.24); up.timingMode = .easeOut
        let down = SCNAction.moveBy(x: 0, y: -hop, z: 0, duration: 0.20); down.timingMode = .easeIn
        let reUp = SCNAction.moveBy(x: 0, y: hop * 0.40, z: 0, duration: 0.13); reUp.timingMode = .easeOut
        let reDown = SCNAction.moveBy(x: 0, y: -hop * 0.40, z: 0, duration: 0.13); reDown.timingMode = .easeIn
        let moveSeq = SCNAction.sequence([
            .wait(duration: 0.08),   // 움츠림(지면)
            up,                      // 도약
            .wait(duration: 0.84),   // 공중 체공(난리)
            down,                    // 1차 착지
            reUp,                    // 작은 재점프
            reDown,                  // 2차 착지
            .wait(duration: 0.73)    // 잔떨림(지면)
        ])

        return .group([scaleSeq, rotSeq, moveSeq])
    }

    /// 울트라 찌르기 수신: 5초 내내 격렬하게 발광한다. poked(≈2.35s 도약형 대소동)의 상위 호환이지만
    /// **제자리 초고주파 진동**으로 간다 — 전체화면에서는 캐릭터가 이미 화면을 꽉 채우므로 도약을 크게 주면
    /// 몸통이 화면 밖으로 나가 잘린 덩어리만 보인다. 이동은 작게(±extent*0.06), 회전(z ±34°, x ±12°)과
    /// 스케일 진동을 키운다. moveBy 쌍이 정확히 상쇄되므로 드리프트가 0 이다(poked 와 같은 규약) —
    /// 안 그러면 5초 뒤 원래 자리로 못 돌아와 작은 패널로 복귀했을 때 캐릭터가 창 밖으로 나가 있다.
    /// 총 0.36 + 4.16 + 0.48 = 5.00s, scale·euler·position 모두 identity 로 끝난다.
    /// 자세(`pose`)는 캐릭터마다 엔진이 고른다(`ReactionEngine.ultraRagePose`) — 기본은 `.standard`, 빼빼로는 `.pepero`, 산타는 `.santa`, 순록은 `.reindeer`.
    static func ultraPoked(extent: CGFloat, pose: UltraRagePose = .standard) -> SCNAction {
        let identity = SCNVector3(1, 1, 1)
        let jitter = extent * 0.06
        let z = radians(pose.rollZ), x = radians(pose.tiltX)
        let drop = extent * pose.drop
        // 진동 양 끝 자세를 상수로 못 박는다. rage 는 반드시 minus 에서 끝나므로 settle 의 from 도 minus 다.
        let plus  = ultraRagePlusScale
        let minus = ultraRageMinusScale

        // ① 임팩트 0.36s — 크게 찌부 → 크게 스트레치 → minus.
        //    임팩트를 identity 가 아니라 minus 로 끝내 rage 첫 half(minus→plus)와 이음매 없이 붙인다.
        //    내려 세우기(`pose.drop` — 빼빼로)는 첫 찌부와 같이 내려가 잦아듦에서 돌아온다(moveBy 쌍 — 드리프트 0).
        let squeeze = SCNAction.sequence([
            .scaleKeyframe(from: identity, to: ultraImpactSquash, duration: 0.10, timing: .easeOut),
            .scaleKeyframe(from: ultraImpactSquash, to: ultraImpactStretch, duration: 0.14, timing: .easeOut),
            .scaleKeyframe(from: ultraImpactStretch, to: minus, duration: 0.12, timing: .easeInEaseOut)
        ])
        let impact = drop > 0 ? SCNAction.group([squeeze, .moveBy(x: 0, y: -drop, z: 0, duration: 0.10)]) : squeeze

        // ② 발광 4.16s — 0.16s 주기 × 26회. 한 group 안에서 rotate/move/scale 은 **서로 다른 프로퍼티**라
        //    충돌하지 않는다(같은 프로퍼티에 두 스트림을 걸면 서로 덮어써 어긋난다 — poked 주석의 그 함정).
        //    scaleKeyframe 은 customAction 으로 node.scale 을 직접 대입한다 — from 을 매번 identity 로
        //    두면 0.16s 마다 identity 로 스냅 복귀해 '진동'이 아니라 12.5Hz 스트로브가 된다. 직전 도달값에서 잇는다.
        let half = { (from: SCNVector3, to: SCNVector3, sign: CGFloat) -> SCNAction in
            SCNAction.group([
                .rotateTo(x: x * sign, y: 0, z: z * sign, duration: 0.08),
                .moveBy(x: jitter * sign, y: jitter * pose.lift * sign, z: 0, duration: 0.08),
                .scaleKeyframe(from: from, to: to, duration: 0.08, timing: .linear)
            ])
        }
        let rage = SCNAction.repeat(.sequence([half(minus, plus, 1), half(plus, minus, -1)]), count: 26)

        // ③ 잦아듦 0.48s — rage 종료 자세는 결정적으로 minus 다. 여기서 절대각/절대 스케일로 identity 에
        //    복귀해야 어떤 위상에서 창이 접혀도 기울고 찌부러진 잔상이 작은 패널로 따라오지 않는다.
        var settleParts: [SCNAction] = [
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.48),
            .scaleKeyframe(from: minus, to: identity, duration: 0.48, timing: .easeOut)
        ]
        if drop > 0 { settleParts.append(.moveBy(x: 0, y: drop, z: 0, duration: 0.48)) }
        let settle = SCNAction.group(settleParts)
        return .sequence([impact, rage, settle])
    }

    /// 울트라 발광 양 끝 배율 · 임팩트 찌부 · 스트레치(`ultraPoked` 와 시험이 같은 값을 본다).
    static let ultraRagePlusScale = SCNVector3(1.14, 0.88, 1.14)
    static let ultraRageMinusScale = SCNVector3(0.86, 1.12, 0.86)
    static let ultraImpactSquash = SCNVector3(1.36, 0.68, 1.36)
    static let ultraImpactStretch = SCNVector3(0.80, 1.32, 0.80)

    /// 울트라 격발 자세 — 발광(rage) 양 끝의 기울기 · 위아래 흔들림 · 연출 내내 내려 세우는 거리.
    struct UltraRagePose: Equatable, Sendable {
        /// x축(앞뒤) 기울기 ±도 — 음수 끝은 몸 아래가 카메라 쪽으로 온다(밑에서 보는 구도).
        var tiltX: CGFloat
        /// z축(좌우) 기울기 ±도.
        var rollZ: CGFloat
        /// 위아래 흔들림 = 좌우 흔들림(extent × 0.06) × lift — plus 끝에서 올라간다.
        var lift: CGFloat
        /// 연출 내내 내려 세우는 거리(× extent). 0 이면 이동을 더하지 않는다(기본 연출 그대로).
        var drop: CGFloat

        /// 아잉 · 모든 다른 캐릭터(v0.2.x 부터 그대로).
        static let standard = UltraRagePose(tiltX: 12, rollZ: 34, lift: 0.6, drop: 0)
        /// 빼빼로 아잉이(v0.3.77 — 검토 수리). 몸이 상자 바닥(−0.62)을 뚫고 아래 끝(−0.847)까지 내려가 있고 막대 끝(1.0951)이 머리 위로 솟아,
        /// 기본 자세면 945² 에서 두 결함이 번갈아 보였다: x −12° 끝은 밑에서 보는 구도라 상자 바닥 밑으로 라벤더 몸이 비어져 나오고(상자가 몸 앞
        /// 판때기처럼 읽힌다 — 생성기 메모의 경고), x +12° · z +34° · 올라간 끝은 오른쪽 막대가 프레임 위로 잘렸다(같은 자세의 아잉 · 이슬은 위 여백
        /// 0.11–0.13). 그래서 x 기울기를 없애고(밑에서 보는 구도가 안 생긴다) z 를 28° 로 줄이고 연출 내내 extent × 0.11 내려 세운다 — 실측(앱 씬):
        /// 위 여백 plus 0.050 · minus 0.047 · 임팩트 스트레치 0.021 · 아래 여백 ≥ 0.18(`V0377PeperoMac3DTests.ultraRageKeepsTheBoxAndSticksInFrame`).
        static let pepero = UltraRagePose(tiltX: 0, rollZ: 28, lift: 0.6, drop: 0.11)
        /// 산타 아잉이(검토 수리). 털 방울 꼭대기(≈ 1.08)가 아잉 머리 위로 솟아, 기본 자세면 임팩트 스트레치(y × 1.32)에서 털 방울이 프레임 위로
        /// 프레임 높이의 0.042 만큼 나갔다(이슬 뚜껑은 같은 자리에서 0.016 — 2.6배). 기울기 · 흔들림은 기본 그대로 두고 연출 내내 extent × 0.10
        /// 내려 세운다(빼빼로와 같은 내려 세우기) — 실측(앱 씬, 280×340 · 945²): 위 여백 스트레치 0.024 · plus 0.206 · minus 0.162,
        /// 아래 여백 ≥ 0.17(`SantaAingMac3DTests.framingKeepsThePompomInside` — 0.08 이면 스트레치 0.012 로 모자랐다).
        static let santa = UltraRagePose(tiltX: 12, rollZ: 34, lift: 0.6, drop: 0.10)
        /// 순록 아잉이. 뿔 끝(≈ 1.13)이 산타 털 방울(≈ 1.08)보다 높이 솟아, 쉼 자세를 `ReindeerAingFinish.framingDrop`(0.05) 내려 세운 뒤에도 기본 자세면
        /// rage 양 끝 위 여백이 0.009–0.016 · 임팩트 스트레치는 0.000(뿔이 잘림)이었다. 기울기 · 흔들림은 기본 그대로 두고 연출 내내 extent × 0.14
        /// 내려 세운다(산타와 같은 내려 세우기 — 쉼 자세를 내리기 전 0.10 은 스트레치 0.000, 내린 뒤 0.12 는 0.018 로 모자랐다). 실측(앱 씬, 280×340 · 945²): 위 여백 스트레치
        /// 0.032 · plus 0.103 · minus 0.100, 아래 여백 ≥ 0.150(`ReindeerAingMac3DTests.framingKeepsTheAntlersInside`).
        static let reindeer = UltraRagePose(tiltX: 12, rollZ: 34, lift: 0.6, drop: 0.14)
    }

    /// 발광 한쪽 끝(sign > 0 = plus · 아니면 minus)에서 wrapper 가 서는 자세 — `ultraPoked` 의 rage 가 실제로 지나는 값이다
    /// (rage 는 minus 자리 = 임팩트가 끝난 자리에서 시작해 plus 로 moveBy 했다가 되돌아온다 — minus 끝의 이동은 내려 세우기뿐).
    static func ultraRageEndpoint(sign: CGFloat, pose: UltraRagePose, extent: CGFloat) -> (euler: SCNVector3, scale: SCNVector3, position: SCNVector3) {
        let jitter = extent * 0.06
        let drop = extent * pose.drop
        let isPlus = sign > 0
        return (SCNVector3(radians(pose.tiltX) * (isPlus ? 1 : -1), 0, radians(pose.rollZ) * (isPlus ? 1 : -1)),
                isPlus ? ultraRagePlusScale : ultraRageMinusScale,
                isPlus ? SCNVector3(jitter, jitter * pose.lift - drop, 0) : SCNVector3(0, -drop, 0))
    }

    /// 근무 시작: 폴짝 점프(+hop) + y축 360° 스핀.
    static func commuteStart(hop: CGFloat) -> SCNAction {
        let jumpUp = SCNAction.moveBy(x: 0, y: hop, z: 0, duration: 0.3)
        jumpUp.timingMode = .easeOut
        let jumpDown = SCNAction.moveBy(x: 0, y: -hop, z: 0, duration: 0.3)
        jumpDown.timingMode = .easeIn
        let hopSeq = SCNAction.sequence([jumpUp, jumpDown])
        let spin = SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 0.6)
        return .group([hopSeq, spin])
    }

    /// 근무 종료: 앞으로 꾸벅 인사(x축 -20°) 후 복원.
    static func commuteEnd() -> SCNAction {
        let bow = SCNAction.rotateTo(x: radians(20), y: 0, z: 0, duration: 0.18)
        bow.timingMode = .easeOut
        let hold = SCNAction.wait(duration: 0.06)
        let up = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.16)
        up.timingMode = .easeInEaseOut
        return .sequence([bow, hold, up])
    }

    /// 마일스톤: 폴짝폴짝 2회.
    static func milestone(hop: CGFloat) -> SCNAction {
        let up = SCNAction.moveBy(x: 0, y: hop, z: 0, duration: 0.22)
        up.timingMode = .easeOut
        let down = SCNAction.moveBy(x: 0, y: -hop, z: 0, duration: 0.22)
        down.timingMode = .easeIn
        let oneHop = SCNAction.sequence([up, down])
        return .sequence([oneHop, oneHop])
    }

    /// 주간 목표 달성: 마일스톤과 **세 축이 전부 반대**여야 한다. 사용자 신고가 정확히
    /// "주간 목표 달성이 1시간 근무와 똑같아 보인다"였고, 색만 바꾸면 그 신고가 그대로 재발한다.
    ///
    ///   | 축     | milestone                    | goalAchieved                          |
    ///   |--------|------------------------------|---------------------------------------|
    ///   | 모션   | 폴짝 2회(0.88s), 공중 정지 없음 | **한 번의 큰 도약 + 공중 정지 0.35s**(2.02s) |
    ///   | 스핀   | 없음                          | **y축 720°**(commuteStart 의 360°와도 갈린다) |
    ///   | 스케일 | 없음(위치만 움직인다)          | 웅크림→스트레치→착지 찌부(무게가 실린다)      |
    ///   | 파티클 | 색종이가 **떨어진다**(-1.5y)   | 스파크가 **솟는다**(+0.6y) — goalSparkSystem |
    ///   | 말풍선 | **없음**                      | "주간 목표 달성!" (글자가 이유를 말한다)      |
    ///
    /// 흑백 화면에서도 갈리는 축이 셋이다(떠 있는 순간 / 파티클 방향 / 글자). 색은 넷째일 뿐이다.
    /// 총 2.02s. identity 에서 시작해 identity 로 끝난다(이 파일의 잔상 금지 규약).
    /// 스핀(euler)·도약(position)·스케일은 **서로 다른 프로퍼티**라 한 group 안에서 충돌하지 않는다
    /// (같은 프로퍼티에 두 스트림을 걸면 서로 덮어쓴다 — poked/ultraPoked 주석의 그 함정).
    static func goalAchieved(hop: CGFloat) -> SCNAction {
        .group([goalAchievedBody(hop: hop), goalAchievedSpin()])
    }

    /// 평면(스프라이트)용 주간 목표 달성. **몸(웅크림→도약→공중 정지→착지→정착)은 원본 그대로**이고
    /// y 720° 스핀만 z축 환희의 스윙으로 바꾼다. z 로 720° 를 그대로 옮기면 평면에서도 돌기는 하지만
    /// 캐릭터가 **두 번 거꾸로 뒤집혀** 네발짐승이 공중제비를 도는 꼴이 된다.
    ///
    /// 마일스톤과 갈리는 축은 그대로 살아 있다 — 위 표에서 "흑백 화면에서도 갈리는 축 셋"으로 꼽은 것은
    /// **떠 있는 순간 · 파티클 방향 · 글자**이고 셋 다 몸·파티클·말풍선 쪽이라 여기 손대지 않았다.
    /// 회전도 여전히 갈린다(마일스톤은 회전이 아예 없다).
    static func flatGoalAchieved(hop: CGFloat) -> SCNAction {
        .group([goalAchievedBody(hop: hop), flatGoalAchievedSwing()])
    }

    /// y축 720° 스핀(3D 전용). commuteStart 는 360° 다.
    private static func goalAchievedSpin() -> SCNAction {
        let spin = SCNAction.rotateBy(x: 0, y: .pi * 4, z: 0, duration: 2.02)
        spin.timingMode = .easeInEaseOut
        return spin
    }

    /// z축 환희의 스윙(평면 전용). 몸의 다섯 박자(0.16/0.42/0.35/0.34/0.75)에 각도를 얹어 합이 2.02 다.
    /// 절대각(rotateTo)이라 어느 위상에서 인터럽트돼도 resetPose 가 0 으로 스냅하면 잔상이 없다.
    private static func flatGoalAchievedSwing() -> SCNAction {
        let a = radians(22)
        let swing = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: -a * 0.45, duration: 0.16),   // 웅크리며 반대로 감는다
            .rotateTo(x: 0, y: 0, z: a, duration: 0.42),           // 도약
            .rotateTo(x: 0, y: 0, z: -a, duration: 0.35),          // 공중 정지 중 반대로
            .rotateTo(x: 0, y: 0, z: a * 0.64, duration: 0.34),    // 하강
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.75)            // 정착
        ])
        swing.timingMode = .easeInEaseOut
        return swing
    }

    private static func goalAchievedBody(hop: CGFloat) -> SCNAction {
        let identity = SCNVector3(1, 1, 1)
        let crouch = SCNVector3(1.16, 0.78, 1.16)   // 도약 전 웅크림(무게)
        let launch = SCNVector3(0.88, 1.24, 0.88)   // 도약 스트레치 — 공중 정지 동안 이 자세를 유지한다
        let landing = SCNVector3(1.14, 0.84, 1.14)  // 착지 찌부

        let crouchDown = SCNAction.scaleKeyframe(from: identity, to: crouch, duration: 0.16, timing: .easeOut)

        let up = SCNAction.moveBy(x: 0, y: hop, z: 0, duration: 0.42)
        up.timingMode = .easeOut
        let rise = SCNAction.group([
            SCNAction.scaleKeyframe(from: crouch, to: launch, duration: 0.42, timing: .easeOut),
            up
        ])

        // 공중 정지 0.35s — 이 연출의 핵심이다. 마일스톤에는 '떠 있는 순간'이 아예 없다.
        // wait 대신 launch→launch 키프레임으로 스케일을 **명시로 붙들어** 다음 키프레임의 from 과 어긋나지 않게 한다
        // (scaleKeyframe 은 customAction 으로 node.scale 을 직접 대입하므로 붙들지 않으면 이음매가 튄다).
        let hover = SCNAction.scaleKeyframe(from: launch, to: launch, duration: 0.35, timing: .linear)

        let down = SCNAction.moveBy(x: 0, y: -hop, z: 0, duration: 0.34)
        down.timingMode = .easeIn
        let fall = SCNAction.group([
            down,
            // ScaleTiming 에는 easeIn 이 없다(linear/easeOut/easeInEaseOut 셋뿐) — 하강 스케일은 easeInEaseOut 으로 잇는다.
            SCNAction.scaleKeyframe(from: launch, to: landing, duration: 0.34, timing: .easeInEaseOut)
        ])

        let settle = SCNAction.scaleKeyframe(from: landing, to: identity, duration: 0.75, timing: .easeInEaseOut)

        // moveBy 합 = +hop -hop = 0 이라 수평·수직 드리프트가 없다(작은 패널로 복귀해도 제자리다).
        return SCNAction.sequence([crouchDown, rise, hover, fall, settle])   // 0.16+0.42+0.35+0.34+0.75 = 2.02
    }

    /// 미션 보상: **흡수**다. 축하가 아니라 획득이라 제자리에서 일어난다 — 뛰어오르지 않는다.
    /// 전부 **균일 스케일**이라, 이 파일의 다른 모든 연출(hit/poked/ultraPoked/goalAchieved 의 비균일
    /// squash & stretch)과 눈으로 갈린다: 찌부러지는 게 아니라 숨을 들이쉬었다 번쩍한다.
    /// 총 1.72s(0.70 + 0.14 + 0.28 + 0.60), identity 로 시작해 identity 로 끝난다.
    static func ultraCharged() -> SCNAction {
        let identity = SCNVector3(1, 1, 1)
        let draw = SCNVector3(0.90, 0.90, 0.90)     // 들이쉼(수렴 파티클과 같은 0.70s)
        let flash = SCNVector3(1.22, 1.22, 1.22)    // 번쩍
        let over = SCNVector3(0.97, 0.97, 0.97)     // 되돌아오는 오버슈트
        return .sequence([
            .scaleKeyframe(from: identity, to: draw, duration: 0.70, timing: .easeInEaseOut),
            .scaleKeyframe(from: draw, to: flash, duration: 0.14, timing: .easeOut),
            .scaleKeyframe(from: flash, to: over, duration: 0.28, timing: .easeInEaseOut),
            .scaleKeyframe(from: over, to: identity, duration: 0.60, timing: .easeInEaseOut)
        ])
    }

    /// 팀원 인사: z축 ±10° 두 번 까딱.
    static func greetingNod() -> SCNAction {
        let a = radians(10)
        return .sequence([
            .rotateTo(x: 0, y: 0, z: a, duration: 0.14),
            .rotateTo(x: 0, y: 0, z: -a, duration: 0.20),
            .rotateTo(x: 0, y: 0, z: a, duration: 0.20),
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.16)
        ])
    }

    /// 졸기 진입(가라앉기): 앞으로 천천히 숙이며 가라앉는다(2s). 끝난 뒤 그 자세(x +14°, y -tilt*0.33)를 유지한다.
    /// 지속 상태(sleeping)의 정지 포즈이므로 복원 동작을 붙이지 않는다(깨우기는 wake 가 담당).
    static func drowsySink(tilt: CGFloat) -> SCNAction {
        let sink = SCNAction.group([
            SCNAction.rotateTo(x: radians(14), y: 0, z: 0, duration: 2.0),
            SCNAction.moveBy(x: 0, y: -tilt * 0.33, z: 0, duration: 2.0)
        ])
        sink.timingMode = .easeInEaseOut
        return sink
    }

    /// 조용히 깨어남: 숙였던 자세를 원래대로 **천천히** 되돌린다(0.9s). 화들짝(wake)과 달리 튀어오름도
    /// 말풍선도 없다 — 아무도 안 건드렸는데 놀라는 건 이상하다. drowsySink 의 정확한 역동작이라
    /// 진입 모션 도중 기상해도 절대 위치(0)로 수렴해 잔상이 남지 않는다.
    static func drowsyRise() -> SCNAction {
        let rise = SCNAction.group([
            SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.9),
            SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.9)
        ])
        rise.timingMode = .easeInEaseOut
        return rise
    }

    /// 화들짝 깨우기: 숙인 자세에서 identity 로 스냅 복원(0.15s) + 살짝 튀어오름. 현재 트랜스폼과 무관하게
    /// 절대 위치(0)로 복원하므로 진입 모션 도중 깨워도 잔상이 남지 않는다.
    static func wake(tilt: CGFloat) -> SCNAction {
        let snap = SCNAction.group([
            SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.15),
            SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.15)
        ])
        snap.timingMode = .easeOut
        // 살짝 튀어오름.
        let bounceUp = SCNAction.moveBy(x: 0, y: tilt * 0.12, z: 0, duration: 0.08)
        let bounceDown = SCNAction.moveBy(x: 0, y: -tilt * 0.12, z: 0, duration: 0.08)
        return .sequence([snap, bounceUp, bounceDown])
    }

    // MARK: - 2D 평면(스프라이트)용 대체 동작
    //
    // **왜 따로 있는가**(2026-09-13, 사용자 신고: "2d 니까 근무시작할때 한바퀴 도는거랑 끝날때 숙이는거가
    // 이상해. 아잉 말고 다른 캐릭터일때는 입체적인 움직임 없게"). 스프라이트 캐릭터는 `SCNPlane` 이고
    // 평면에는 **두께가 없다**:
    //   · **y축 회전** → 평면이 옆으로 서며 한순간 사라졌다가 뒷면이 나온다(재질이 양면이라 좌우 반전된
    //     같은 그림이다). "한 바퀴 도는" 것이 아니라 **카드 뒤집기**로 보인다.
    //   · **x축 회전** → 평면이 눕는 방향이라 세로로 단축된다. "꾸벅 인사"가 아니라 **납작해지는** 걸로 보인다.
    // 반대로 **z축 회전(화면 안 기울기) · 스케일 · 이동**은 평면에서도 3D 와 똑같이 읽힌다.
    //
    // 그래서 이 절의 함수들은 **x·y 회전을 한 톨도 쓰지 않는다.** 그 불변식은 `V0316Reaction2DTests` 가
    // 소스와 실제 재생 양쪽에서 지킨다 — flat 변형을 더할 때도 지켜라.
    //
    // 길이·리듬은 3D 원본과 **같게** 둔다. `ReactionKind.duration` 이 원본 길이에 맞춰져 있어서, 짧아지면
    // 모션이 끝난 뒤 빈 시간이 남고 길어지면 재생 도중 idle 로 만료된다.

    /// 근무 시작(평면): 폴짝은 그대로 두고 원본의 **y 360° 스핀을 z축 신난 흔들기 + 스트레치**로 옮긴다.
    /// 스핀을 z 360° 로 옮기면 평면에서도 돌기는 하지만 캐릭터가 **거꾸로 뒤집혀** 네발짐승이 공중제비를
    /// 도는 꼴이 된다 — 출근 인사에는 과하다.
    /// 이동(position)·회전(euler)·스케일은 **서로 다른 프로퍼티**라 한 group 안에서 충돌하지 않는다.
    /// 총 0.60s(원본과 같다), 셋 다 identity 로 시작해 identity 로 끝난다.
    static func flatCommuteStart(hop: CGFloat) -> SCNAction {
        let jumpUp = SCNAction.moveBy(x: 0, y: hop, z: 0, duration: 0.3)
        jumpUp.timingMode = .easeOut
        let jumpDown = SCNAction.moveBy(x: 0, y: -hop, z: 0, duration: 0.3)
        jumpDown.timingMode = .easeIn
        let hopSeq = SCNAction.sequence([jumpUp, jumpDown])

        let a = radians(16)
        let wiggle = SCNAction.sequence([
            .rotateTo(x: 0, y: 0, z: a, duration: 0.15),
            .rotateTo(x: 0, y: 0, z: -a, duration: 0.18),
            .rotateTo(x: 0, y: 0, z: a * 0.55, duration: 0.15),
            .rotateTo(x: 0, y: 0, z: 0, duration: 0.12)
        ])

        let identity = SCNVector3(1, 1, 1)
        let stretch = SCNVector3(0.92, 1.12, 0.92)   // 도약하며 위로 늘어남
        let squash = SCNVector3(1.10, 0.90, 1.10)    // 착지 찌부
        let scaleSeq = SCNAction.sequence([
            .scaleKeyframe(from: identity, to: stretch, duration: 0.30, timing: .easeOut),
            .scaleKeyframe(from: stretch, to: squash, duration: 0.18, timing: .easeInEaseOut),
            .scaleKeyframe(from: squash, to: identity, duration: 0.12, timing: .easeInEaseOut)
        ])
        return .group([hopSeq, wiggle, scaleSeq])
    }

    /// 근무 종료(평면): 원본의 x 20° 꾸벅을 **z 12° 기울기 + 세로 눌림**으로 옮긴다.
    /// 평면에서 "숙임"을 만드는 것은 앞으로 눕히기가 아니라 **옆으로 기울며 낮아지는** 것이다.
    /// 총 0.40s(원본과 같다).
    static func flatCommuteEnd() -> SCNAction {
        let z = radians(12)
        let bow = SCNAction.rotateTo(x: 0, y: 0, z: z, duration: 0.18)
        bow.timingMode = .easeOut
        let hold = SCNAction.wait(duration: 0.06)
        let up = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.16)
        up.timingMode = .easeInEaseOut
        let rotSeq = SCNAction.sequence([bow, hold, up])

        let identity = SCNVector3(1, 1, 1)
        let bowed = SCNVector3(1.06, 0.88, 1.06)
        let scaleSeq = SCNAction.sequence([
            .scaleKeyframe(from: identity, to: bowed, duration: 0.18, timing: .easeOut),
            // wait 가 아니라 **명시 키프레임으로 붙든다** — scaleKeyframe 은 node.scale 을 직접 대입하므로
            // 붙들지 않으면 다음 키프레임의 from 과 어긋나 이음매가 튄다(goalAchieved 의 hover 와 같은 이유).
            .scaleKeyframe(from: bowed, to: bowed, duration: 0.06, timing: .linear),
            .scaleKeyframe(from: bowed, to: identity, duration: 0.16, timing: .easeInEaseOut)
        ])
        return .group([rotSeq, scaleSeq])
    }

    /// 졸기 진입(평면): 원본의 x +14° 앞으로 숙임을 **z +12° 옆으로 기울기**로 옮긴다. 가라앉는 이동은 같다.
    ///
    /// ★ 여기가 제일 위험한 자리다 — 이 포즈는 재생이 끝난 뒤 **자는 내내 유지**된다. x축으로 눕히면
    ///   스프라이트가 자는 동안 계속 납작하게 찌그러져 있다(한 번 스쳐 지나가는 다른 연출과 다르다).
    /// 복원은 `drowsyRise`/`wake` 가 세 축 모두 절대 0 으로 되돌리므로 그대로 짝이 맞는다.
    static func flatDrowsySink(tilt: CGFloat) -> SCNAction {
        let sink = SCNAction.group([
            SCNAction.rotateTo(x: 0, y: 0, z: radians(12), duration: 2.0),
            SCNAction.moveBy(x: 0, y: -tilt * 0.33, z: 0, duration: 2.0)
        ])
        sink.timingMode = .easeInEaseOut
        return sink
    }

    /// 색종이 파티클(코드 생성). 작은 사각 다색, 짧은 버스트.
    static func confettiSystem() -> SCNParticleSystem {
        let system = SCNParticleSystem()
        system.particleImage = nil // 기본 사각 파티클(작은 사각 조각).
        system.emissionDuration = 0.1
        system.loops = false
        system.particleLifeSpan = 1.2
        system.particleLifeSpanVariation = 0.4
        system.particleSize = 0.03
        system.particleSizeVariation = 0.02
        system.particleVelocity = 1.2
        system.particleVelocityVariation = 0.8
        system.spreadingAngle = 180
        system.emitterShape = SCNSphere(radius: 0.02)
        system.birthDirection = .random
        system.acceleration = SCNVector3(0, -1.5, 0)
        system.particleColor = NSColor.systemPink
        system.particleColorVariation = SCNVector4(0.9, 0.9, 0.9, 0)
        system.particleAngle = 0
        system.particleAngleVariation = 180
        system.particleAngularVelocity = 3
        system.particleAngularVelocityVariation = 5
        system.blendMode = .alpha
        system.isLightingEnabled = false
        // 버스트: 짧은 시간에 다량 방출.
        system.birthRate = 800
        return system
    }

    /// 목표 달성 전용 파티클: **금빛 상승 스파크**. 색종이(핑크 사각 · 중력 -1.5 로 낙하 · 회전 3 · alpha)와
    /// 방향·회전·블렌드·방출길이가 모두 반대라 색약/흑백 화면에서도 "떨어진다 vs 솟는다"로 갈린다.
    /// 색만 바꾼 색종이는 사용자가 말한 "똑같은 색종이"의 재발이다 — 그래서 부호를 뒤집는다.
    static func goalSparkSystem() -> SCNParticleSystem {
        let system = SCNParticleSystem()
        system.particleImage = nil
        system.emissionDuration = 0.6          // 색종이 0.1(한 방 버스트) → 지속 분출(솟는 시간이 보여야 한다)
        system.loops = false
        system.particleLifeSpan = 1.8
        system.particleLifeSpanVariation = 0.5
        system.particleSize = 0.022
        system.particleSizeVariation = 0.012
        system.particleVelocity = 1.5          // 양수. 이 파일에 음수 속도 선례는 없다(ultraChargeSystem 주석 참조)
        system.particleVelocityVariation = 0.5
        system.spreadingAngle = 26             // 색종이 180(사방) → 좁은 분수
        system.emitterShape = SCNCylinder(radius: 0.12, height: 0.01)
        system.birthDirection = .constant
        system.emittingDirection = SCNVector3(0, 1, 0)
        system.acceleration = SCNVector3(0, 0.6, 0)   // ★ 색종이의 -1.5 와 부호가 반대다 — 계속 솟는다
        system.particleColor = NSColor.systemYellow
        system.particleColorVariation = SCNVector4(0.06, 0.5, 0.4, 0)   // 금~주황 안에서만 흔든다
        system.particleAngle = 0
        system.particleAngularVelocity = 0     // 색종이의 회전(3)과 대비 — 곧게 솟는다
        system.blendMode = .additive           // 색종이 .alpha → 발광체로 읽힌다
        system.isLightingEnabled = false
        system.birthRate = 420
        return system
    }

    /// 보상 파티클: 몸을 감싼 껍질에서 태어나는 파란 스파크. 색은 UltraChargeStyle.base(3초 꾹 충전 링의
    /// 그 파랑)와 같은 값이라 "꾹 눌러 쏘는 그것"과 같은 언어로 읽힌다.
    ///
    /// ⚠️ **속도를 음수로 두지 않는다.** 설계 원안의 `particleVelocity = -1.1`(방출 방향의 반대 = 수렴)은
    ///    이 저장소에 선례가 0이고, 값 검증(`#expect(velocity < 0)`)은 방금 넣은 세터를 되읽을 뿐이라
    ///    SceneKit 이 그 값을 클램프하면 **파티클이 하나도 안 보여도 테스트가 초록**이다.
    ///    수렴은 대신 방출구 노드를 오므리는 SCNAction 이 만든다(ReactionEngine.emitUltraCharge) —
    ///    껍질 반경이 0.70s 동안 줄어드는 동안 태어나는 자리가 매 프레임 중심에 가까워진다.
    ///    그래서 여기 속도는 작은 양수다: 껍질 위에서 살짝 흩어지되 lifeSpan(0.5s) 안에 사라진다.
    static func ultraChargeSystem(extent: CGFloat) -> SCNParticleSystem {
        let system = SCNParticleSystem()
        system.particleImage = nil
        system.emissionDuration = 0.70         // ultraCharged() 의 흡수 구간·collapse 액션과 같은 길이
        system.loops = false
        system.particleLifeSpan = 0.5          // 짧다 — 껍질이 오므라드는 '지금'만 보인다
        system.particleLifeSpanVariation = 0.2
        system.particleSize = 0.02
        system.particleSizeVariation = 0.008
        system.particleVelocity = 0.22         // ★ 양수. 위 주석의 이유로 음수를 쓰지 않는다
        system.particleVelocityVariation = 0.1
        system.spreadingAngle = 180
        system.emitterShape = SCNSphere(radius: max(extent, 0.01) * 0.5)
        system.birthDirection = .surfaceNormal
        system.acceleration = SCNVector3(0, 0, 0)   // 중력 없음 — 색종이(떨어짐)·스파크(솟음) 어느 쪽도 아니다
        system.particleColor = NSColor(srgbRed: CGFloat(UltraChargeStyle.base.r),
                                       green: CGFloat(UltraChargeStyle.base.g),
                                       blue: CGFloat(UltraChargeStyle.base.b),
                                       alpha: 1)
        system.particleColorVariation = SCNVector4(0.04, 0.2, 0.2, 0)
        system.particleAngularVelocity = 0
        system.blendMode = .additive
        system.isLightingEnabled = false
        system.birthRate = 300
        return system
    }

    /// 💤 표현용 "Z" 텍스트 지오메트리(흰색 반투명, unlit). SCNGeometry 는 참조 타입이라 노드 간 공유해도
    /// 안전하다(노드별 scale/opacity 는 노드 속성). 매 방출마다 SCNText 를 재테셀레이션하지 않도록 1회만 만든다.
    /// 생성 후 읽기만 하며 모든 접근이 메인 스레드(ReactionEngine·테스트 모두 @MainActor)라 unsafe 공유가 안전하다.
    nonisolated(unsafe) private static let sharedZText: SCNText = {
        let text = SCNText(string: "Z", extrusionDepth: 0)
        text.font = NSFont.systemFont(ofSize: 1, weight: .bold)
        text.flatness = 0.1
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = NSColor.white.withAlphaComponent(0.85)
        material.isDoubleSided = true
        text.materials = [material]
        return text
    }()

    /// 💤 표현용 "Z" 노드(흰색 반투명, unlit). 공유 지오메트리를 얹고 스케일만 노드별로 지정한다.
    static func makeZNode(extent: CGFloat) -> SCNNode {
        let node = SCNNode(geometry: sharedZText)
        let scale = extent * 0.12
        node.scale = SCNVector3(scale, scale, scale)
        return node
    }
}

/// SCNAction.scale(to:) 는 균일 스케일만 지원하므로, 축별(비균일) 스케일 키프레임을 만드는 헬퍼.
/// 리액션 키프레임은 identity 에서 시작해 순차로 연결되므로 시작 스케일(from)을 명시로 받아 KVC 없이 보간한다.
extension SCNAction {
    enum ScaleTiming {
        case linear
        case easeOut
        case easeInEaseOut
    }

    static func scaleKeyframe(from: SCNVector3, to: SCNVector3, duration: TimeInterval, timing: ScaleTiming) -> SCNAction {
        SCNAction.customAction(duration: duration) { node, elapsed in
            let t = duration > 0 ? min(1, Double(elapsed) / duration) : 1
            let eased = CGFloat(Self.ease(t, timing: timing))
            node.scale = SCNVector3(
                from.x + (to.x - from.x) * eased,
                from.y + (to.y - from.y) * eased,
                from.z + (to.z - from.z) * eased
            )
        }
    }

    private static func ease(_ t: Double, timing: ScaleTiming) -> Double {
        switch timing {
        case .linear:
            return t
        case .easeOut:
            return 1 - pow(1 - t, 2)
        case .easeInEaseOut:
            return t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
        }
    }
}
