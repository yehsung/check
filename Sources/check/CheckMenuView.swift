import AppKit
import SwiftUI
import CheckCore

struct CheckMenuView: View {
    @Bindable var store: WorkTimerStore
    // 업데이트 감지 스토어(주입, 옵셔널). 팝오버 열림 시 하루 1회 체크를 킥하고, 새 버전이면 최상단 배너를 띄운다.
    // nil 이면(기존 렌더 테스트 등) 체크도 배너도 없다 — 기존 스냅샷/높이는 그대로 유지된다.
    var updateCheck: UpdateCheckStore? = nil
    // 렌더 스냅샷/미리보기에서 초기 인증 모드를 주입할 수 있게 열어 둔다. 앱은 기본값(로그인)으로 진입.
    var initialAuthMode: AuthMode = .signIn
    // 렌더 스냅샷에서 비밀번호 필드의 "영어만" 안내가 떠 있는 상태를 재현하기 위한 미리보기 플래그.
    var previewASCIIWarning: Bool = false
    // 렌더 스냅샷에서 12시간 확인 배너가 떠 있는 상태를 재현하기 위한 미리보기 플래그. 앱에서는 항상 false.
    var previewLongSessionBanner: Bool = false
    // 스냅샷 전용: 초과(스크롤) 리스트를 ScrollView 대신 "보이는 첫 maxVisibleRows행 클립"으로 그린다.
    // ImageRenderer는 NSScrollView(=ScrollView) 내용을 못 그리므로, 육안 확인 스냅샷에서만 켠다. 앱은 항상 false(ScrollView).
    var previewClipsOverflowList: Bool = false
    // 스냅샷 전용: owner 팀 카드에서 참여코드 인라인 행이 펼쳐진 상태를 강제로 그린다. 앱에서는 항상 false(키 버튼 토글).
    var previewOwnerCodeRevealed: Bool = false
    // 스냅샷 전용: 헤더 주간 목표 편집 행이 펼쳐진 상태를 강제로 그린다. 앱에서는 항상 false(연필 버튼 토글).
    var previewGoalEditing: Bool = false
    // 스냅샷 전용: 새 버전 안내 배너가 떠 있는 상태를 강제로 그린다. 앱에서는 updateCheck?.isUpdateAvailable 로만 결정.
    var previewUpdateBanner: Bool = false
    // 스냅샷 전용: 배너에 얹을 패치노트 줄을 강제로 주입한다. 앱에서는 updateCheck?.latestNotes(릴리스 노트 파싱본)만 쓴다.
    var previewUpdateNotes: [String] = []
    /// 스냅샷 전용: 업데이트 배너가 아잉 큐브 판 중 확인을 띄운 장면.
    var previewRummyUpdatePrompt: RummyUpdateDecision? = nil
    // 스냅샷 전용: 하위 패널의 TextEditor/TextField 를 순수 SwiftUI 로 바꿔 그린다.
    // ImageRenderer 는 AppKit 을 감싼 뷰를 **노란 상자**로 그리므로, 그대로 두면 대화·제보 스냅샷에서
    // 입력칸 자리가 통째로 눈먼 자리가 된다(이 저장소가 그런 자리에서 색 결함을 8일간 놓쳤다). 앱은 항상 false.
    var previewPlainTextEditors: Bool = false
    /// 캐릭터 선택이 사는 UserDefaults 도메인. **설정 창과 같은 주입 규약**이다
    /// (`CheckSettingsView.characterDefaults` · `CheckCharacter3DScene.selectedCharacter(defaults:)`) —
    /// 앱은 전부 `.standard` 하나를 보고, 테스트는 자기 스위트를 넣어 표준 도메인을 건드리지 않는다
    /// (같은 순간 병렬로 아잉 픽셀을 재는 스위트가 있다).
    var characterDefaults: UserDefaults = .standard
    // 스냅샷 전용: 받은 오목 대결 신청 배너(v0.3.27)를 강제로 그린다. 앱에서는 store.gomoku.bannerInvite 로만 결정.
    // 맨 끝에 둔 이유: 기존 호출부의 인자 순서(memberwise init)를 한 글자도 바꾸지 않기 위해서다.
    var previewGomokuInvite: GomokuInvite? = nil
    /// 스냅샷 전용: 받은 **체스** 신청 배너(v0.3.44)를 강제로 그린다. 앱에서는 store.chess.visibleIncoming 로만 결정.
    var previewChessInvite: ChessInvite? = nil
    /// 스냅샷 전용: 받은 **테트리스** 신청 배너(v0.3.60)를 강제로 그린다. 앱에서는 store.tetris.visibleIncoming 로만 결정.
    var previewTetrisInvite: TetrisDuelInvite? = nil
    /// 스냅샷 전용: 받은 **아잉 큐브** 초대 배너(v0.3.69)를 강제로 그린다. 앱에서는 store.rummy.incomingInvites 로만 결정.
    var previewRummyInvite: RummyRoom? = nil
    /// 스냅샷 전용: 받은 **아잉 뒤집기** 신청 배너를 강제로 그린다. 앱에서는 store.reversi.visibleIncoming 로만 결정.
    var previewReversiInvite: ReversiInvite? = nil
    /// 스냅샷 전용: 받은 **아잉 마작** 초대 배너를 강제로 그린다. 앱에서는 store.mahjong.visibleInvites 로만 결정.
    var previewMahjongInvite: MahjongRoom? = nil
    /// 스냅샷 전용: 아잉 마작 **자리 비움** 배너를 강제로 그린다. 앱에서는 store.mahjong.hasAwaySeatHere 로만 결정.
    var previewMahjongAway: Bool = false
    /// 스냅샷 전용: 받은 **1:1 길건너** 신청 배너를 강제로 그린다. 앱에서는 store.crossyDuel.visibleIncoming 로만 결정.
    var previewCrossyDuelInvite: CrossyDuelInvite? = nil
    /// 스냅샷 전용(v0.3.64): 미션 화면의 스크롤 내용을 **통째로** 펼쳐 그린다(세 묶음이 한 장에 보이게 — 스틸 · 묶음 순서 측정).
    /// 창이 상한을 넘으므로 앱에서는 언제나 false 다(ScrollView). 맨 끝에 둔 이유는 위 `previewGomokuInvite` 와 같다.
    var previewFullMissionList: Bool = false
    /// 스냅샷 전용: 받은 1:1 알까기 신청 배너를 강제로 그린다. 앱에서는 store.alkkagi.visibleIncoming 만 읽는다.
    var previewAlkkagiInvite: AlkkagiInvite? = nil
    /// 스냅샷 전용: 받은 아잉 윷놀이 초대 배너를 강제로 그린다. 앱에서는 store.yut.visibleInvites 만 읽는다.
    var previewYutInvite: YutRoom? = nil
    /// 스냅샷 전용: 받은 아잉 줄다리기 신청 배너를 강제로 그린다. 앱에서는 store.tug.visibleInvites 만 읽는다.
    var previewTugInvite: TugInviteRow? = nil
    /// 스냅샷 전용: 받은 언덕 드라이브 1:1 신청 배너를 강제로 그린다. 앱에서는 store.hillDuel.visibleInvites 만 읽는다.
    var previewHillDuelInvite: HillDuelInviteRow? = nil
    /// 스냅샷 전용(2026-11-10): 콕 찌르기 검색 칸에 이 글자를 넣은 채 그린다. 앱에서는 언제나 nil(빈 칸으로 열린다).
    var previewPokeSearchQuery: String? = nil
    /// 스냅샷 전용: 받은 박치기 축구 1:1 신청 배너를 강제로 그린다. 앱에서는 store.bumpSoccerDuel.visibleInvites 만 읽는다.
    var previewBumpSoccerInvite: BumpSoccerDuelInviteRow? = nil
    // 스냅샷 전용: 팀 카드의 그룹 고르기 목록(이름 ▾)이 펼쳐진 상태로 그린다(클릭을 대신). 앱은 false.
    var previewGroupPickerOpen: Bool = false
    /// 스냅샷 전용(셋째 판): 판 계속 띠를 강제로 그린다. 앱은 nil(각 게임 스토어의 진행 중 판 · 창 보임만 읽는다).
    var previewOngoingDuel: OngoingDuelBannerItem? = nil
    /// 스냅샷 전용(셋째 판): 방 열어 둠 띠를 강제로 그린다. 앱은 nil(`store.duelRooms.myRoom` 만 읽는다).
    var previewOpenDuelRoom: OpenDuelRoomBannerItem? = nil
    /// 스냅샷 전용(셋째 판): 새 버전 띠를 펼쳐(true) · 접어(false) 그린다. 앱은 nil(`UpdateBannerMemory` — 버전마다 처음 한 번만 펼침).
    var previewUpdateBannerExpanded: Bool? = nil

    // 실제 감지(updateCheck)든 미리보기 플래그든 하나라도 켜지면 최상단 배너 후보가 된다.
    private var showsUpdateBanner: Bool {
        previewUpdateBanner || (updateCheck?.isUpdateAvailable ?? false)
    }

    // 12시간 확인 배너 후보 여부. 실제 활성화(store)든 미리보기 플래그든 하나라도 켜지면 헤더 위 형제로 그린다.
    private var showsLongSessionBanner: Bool {
        store.isLongSessionPromptActive || previewLongSessionBanner
    }

    // MARK: - 창 높이 예산

    /// 팝오버에 **동시에 그리는 배너는 하나뿐**이다. 창은 위 모서리가 메뉴바 아래에 고정되고 아래로만 자라므로
    /// (CheckWindowAnchor) 배너가 겹쳐 쌓이면 총 높이가 상한(700pt)을 넘어 푸터(로그아웃/앱 종료)와 패널 하단이
    /// 화면 밖으로 잘린다. 그래서 급한 순서대로 하나만 고르고 나머지는 다음 팝오버로 미룬다 — 상태는 소비하지
    /// 않으므로(회고 주 키/업데이트 감지 모두 그대로) 밀린 배너는 사라지지 않고 다음에 뜬다.
    enum TopBanner {
        /// 12시간 확인 — 무응답 30분이면 자동 마감되므로 가장 급하다.
        case longSession
        /// 받은 오목 대결 신청(v0.3.27). 60초면 만료되는 **사람이 기다리는** 요청이라 회고·답장·업데이트보다 급하고,
        /// 자동 마감이 걸린 12시간 확인보다는 덜 급하다. 신청은 서버에 남아 있어 밀려도 대결 창 로비에서 다시 보인다.
        /// v0.3.30: **그리는 자리만** 헤더 카드 아래로 옮겼다(`gomokuInviteBanner`). 순위·"한 번에 하나" 예산은 그대로다.
        /// 근무 여부를 보지 않는다 — 근무 밖에도 신청이 오고, 그때는 캐릭터 말풍선이 없어 이 배너와 메뉴바 점이 전부다.
        case gomokuInvite
        /// 받은 **체스** 대결 신청(v0.3.44). 오목 신청과 **같은 급함**이다(TTL 60초 · 판돈 루비) — 오목 바로 뒤에
        /// 둔다(둘이 동시에 올 수 있고, 그때는 먼저 선 오목이 이기고 체스는 다음 팝오버로 밀린다. 신청은 서버에
        /// 남아 있어 밀려도 체스 창 로비에서 다시 보인다).
        case chessInvite
        /// 받은 **테트리스** 대결 신청(v0.3.60). 체스 신청과 같은 급함(TTL 60초 · 판돈 루비)이라 체스 바로 뒤다 —
        /// 둘이 동시에 오면 먼저 선 쪽이 이기고 테트리스는 다음 팝오버로 밀린다(신청은 서버에 남아 창 로비에서 다시 보인다).
        case tetrisInvite
        /// 받은 **아잉 큐브** 초대(v0.3.69). 사람(방장)이 기다리는 요청이지만 방 TTL 이 10분이라 60초짜리 1:1 신청보다
        /// 덜 급하다 — 테트리스 바로 뒤다(밀려도 초대는 서버에 남아 큐브 창 로비에서 다시 보인다).
        case rummyInvite
        /// 받은 **아잉 뒤집기** 신청. 뜻으로는 60초 신청이라 큐브(방 TTL 10분) 앞이 맞지만, 큐브 뒤에 둔다(설계 결정 D7 —
        /// 둘이 동시에 오면 큐브가 이기고 아잉 뒤집기는 다음 팝오버로 밀린다. 신청은 서버에 남아 창 로비에서 다시 보인다).
        case reversiInvite
        /// 받은 **아잉 마작** 초대. 방 TTL 이 10분이라 1:1 신청들보다 덜 급하다 — 아잉 뒤집기 뒤다(밀려도 초대는 서버에 남아
        /// 마작 창 로비에서 다시 보인다).
        case mahjongInvite
        /// 아잉 마작 **자리 비움**(이 기기가 연 판 — 창을 닫았거나 [나가기]). 판은 자동으로 흐르고 [돌아가기]가 창을 연다.
        /// 초대 뒤다(같은 사람에게 둘이 함께 뜰 일은 드물다 — 판 중에는 초대를 못 받는다).
        case mahjongAway
        /// 셋째 판(top-banners #3) — 1:1 창을 닫았는데 판이 계속되는 때. 한 줄 '민수님과 오목 대결 중 [돌아가기]'.
        /// 받은 신청 뒤 · 마작 자리 비움과 같은 급함(차례 표 '진행 중 판 · 열어 둔 방').
        case duelOngoing
        /// 셋째 판(top-banners #4) — 내 1:1 방을 열어 둔 동안. 한 줄 '오목 방 열어 둠 · 💎 5 [방 보기][닫기]'.
        case roomOpen
        /// 받은 **1:1 길건너** 신청. 60초짜리 1:1 신청이지만 마작 뒤에 둔다(CD/SPEC.md §9.5 #15 — 마작 앵커를 그대로 두는 자리).
        /// 둘이 동시에 오면 마작이 이기고 길건너는 다음 팝오버로 밀린다(신청은 서버에 남아 창 로비에서 다시 보인다).
        case crossyDuelInvite
        /// 받은 알까기 신청. 기존 신청 배너 순서를 유지하고 길건너 바로 뒤에 둔다.
        case alkkagiInvite
        /// 받은 **아잉 윷놀이** 초대. 방 TTL 이 10분이라 알까기(60초 신청) 뒤다(밀려도 초대는 서버에 남아 윷놀이 창 로비에서 다시 보인다).
        case yutInvite
        /// 받은 **아잉 줄다리기** 신청(1분). 알까기 뒤다(밀려도 신청은 서버에 남아 줄다리기 창 로비에서 다시 보인다).
        case tugInvite
        /// 받은 **언덕 드라이브 1:1** 신청(1분). 알까기 뒤다(밀려도 신청은 서버에 남아 1:1 창 로비에서 다시 보인다).
        case hillDuelInvite
        /// 받은 **박치기 축구 1:1** 신청(1분). 알까기 뒤다(밀려도 신청은 서버에 남아 창 로비에서 다시 보인다).
        case bumpSoccerInvite
        /// 받은 **탱크 1:1** 신청(1분). 축구 뒤다.
        case tankDuelInvite
        /// 지난주 회고 안내(주 1회).
        case retro
        /// 내 제보에 답장이 왔다는 안내(v0.3.14). 회고보다 덜 급한 이유는 회고가 '이번 주에 딱 하루'
        /// 뜨는 안내라 밀리면 그 주를 통째로 잃는 반면, 이 배너는 본인이 확인할 때까지 남기 때문이다.
        case feedbackReply
        /// 선물이 도착했다(v0.3.66 생일 — 케이크 아잉이 · v0.3.74 술 한잔 — 이슬 아잉이, 한 번에 하나). 받는 창을 받지 않고 닫은 사람에게
        /// **수령할 때까지** 남는 '다시 열기' 카드다
        /// (닫기 X 가 없다 — 받는 것이 끝이다). 답장보다 덜 급하고(사람이 기다리지 않는다) 새 버전 안내보다 먼저다 — 업데이트는 미뤄 두는
        /// 사람이 많아, 뒤에 두면 그동안 카드가 안 선다(축하 창은 실행당 한 번만 스스로 뜬다). 한 줄 배너라 높이는 회고와 같다.
        case cakeGift
        /// 새 버전 안내(상시라 가장 덜 급하다).
        case update
        /// 서버 공지 카드(v0.3.40 — 아이폰 앱 출시 안내 등). **가장 마지막**이다: 닫을 때까지 남는 안내라 밀려도 잃는 것이
        /// 없고, 새 버전 안내는 앱 안에서 업데이트로 가는 유일한 경로라 그보다 먼저여야 한다. 그래서 **업데이트 배너와 절대
        /// 같이 뜨지 않는다** — 둘 다 후보면 업데이트가 이기고 공지는 다음 팝오버로 미뤄진다(V0340 이 이 규칙을 잰다).
        /// 카드가 QR 판(88pt)을 품어 배너 중 가장 높다 — 둘을 겹쳐 얹으면 창이 700pt 상한을 넘는다(0.3.23 의 사고).
        case appNotice
    }

    /// 배너 1개가 차지하는 대략 높이(pt, 바깥 VStack spacing 10 포함). 목록 행수 예산 계산 전용 상수로,
    /// ImageRenderer 실측(340pt 폭)에 맞춰 둔다 — 값이 어긋나면 상한 회귀 테스트가 먼저 잡는다.
    static let inlineBannerHeight: CGFloat = 54
    /// 새 버전 배너의 노트 없는 기본 높이(pt).
    static let updateBannerHeight: CGFloat = 81
    /// 패치노트 한 줄이 배너를 늘리는 높이(pt, 줄 간격 포함). 첫 줄은 블록 간격까지 더해 조금 더 든다.
    static let updateNoteLineHeight: CGFloat = 15
    static let updateNoteBlockPadding: CGFloat = 8
    static let longSessionBannerHeight: CGFloat = 92
    /// 받은 오목 대결 신청 배너(v0.3.27). `GomokuInviteBanner` 는 12시간 배너와 같은 모양(두 줄 + 28pt 버튼 한 줄)이라
    /// 높이도 같다 — 렌더 테스트(V0327GomokuPanelRenderTests)가 배너를 얹기 전후 팝오버 높이 차와 대조한다.
    static let gomokuInviteBannerHeight: CGFloat = 92
    /// 받은 체스 신청 배너(v0.3.44). `ChessInviteBanner` 는 오목 배너와 **같은 모양**이라 높이도 같다.
    static let chessInviteBannerHeight: CGFloat = 92
    /// 받은 테트리스 신청 배너(v0.3.60). `TetrisDuelInviteBanner` 는 체스 배너와 **같은 모양**이라 높이도 같다.
    static let tetrisInviteBannerHeight: CGFloat = 92
    /// 받은 아잉 큐브 초대 배너(v0.3.69). `RummyInviteBanner` 는 테트리스 배너와 **같은 모양**이라 높이도 같다.
    static let rummyInviteBannerHeight: CGFloat = 92
    /// 받은 아잉 뒤집기 신청 배너. `ReversiInviteBanner` 는 체스 배너를 베낀 **같은 모양**이라 높이도 같다.
    static let reversiInviteBannerHeight: CGFloat = 92
    /// 받은 아잉 마작 초대 배너. `MahjongInviteBanner` 는 큐브 배너를 베낀 **같은 모양**이라 높이도 같다.
    static let mahjongInviteBannerHeight: CGFloat = 92
    /// 아잉 마작 자리 비움 배너(`MahjongAwayBanner`) — 셋째 판부터 한 줄 띠(`TopLineBanner`)라 회고 띠와 높이가 같다.
    static let mahjongAwayBannerHeight: CGFloat = inlineBannerHeight
    /// 셋째 판 — 판 계속 · 방 열어 둠 띠도 같은 한 줄 띠다.
    static let topLineBannerHeight: CGFloat = inlineBannerHeight
    /// 셋째 판(decl-03 #3) — 둘째 줄이 없는 받은 신청 띠(판돈 없는 판 · 외 N건 없음). 두 줄 띠(92)보다 한 줄 낮다(ImageRenderer 실측).
    static let inviteBannerOneLineHeight: CGFloat = 86
    /// 새 버전 띠의 **접힌 한 줄**(셋째 판 top-banners #1) — 회고 띠와 같은 틀 높이.
    static let updateBannerCollapsedHeight: CGFloat = inlineBannerHeight
    /// 받은 1:1 길건너 신청 배너. `CrossyDuelInviteBanner` 는 테트리스 배너와 **같은 모양**이라 높이도 같다.
    static let crossyDuelInviteBannerHeight: CGFloat = 92
    /// 받은 알까기 신청 배너. 기존 대결 배너와 같은 두 줄과 28pt 버튼 행을 쓴다.
    static let alkkagiInviteBannerHeight: CGFloat = 92
    /// 받은 아잉 윷놀이 초대 배너. `YutInviteBanner` 는 마작 배너를 베낀 **같은 모양**이라 높이도 같다.
    static let yutInviteBannerHeight: CGFloat = 92
    /// 받은 아잉 줄다리기 신청 배너. `TugInviteBanner` 는 다른 대결 배너와 **같은 모양**이라 높이도 같다.
    static let tugInviteBannerHeight: CGFloat = 92
    /// 받은 언덕 드라이브 1:1 신청 배너. `HillDuelInviteBanner` 는 다른 대결 배너와 **같은 모양**이라 높이도 같다.
    static let hillDuelInviteBannerHeight: CGFloat = 92
    /// 받은 박치기 축구 1:1 신청 배너. `BumpSoccerInviteBanner` 는 다른 대결 배너와 **같은 모양**이라 높이도 같다.
    static let bumpSoccerInviteBannerHeight: CGFloat = 92
    static let tankDuelInviteBannerHeight: CGFloat = 92
    /// 토큰 소모량 행 높이(pt, spacing 포함).
    static let tokenUsageRowHeight: CGFloat = 53
    /// AI 리밋 카드 높이(pt, spacing 포함 — v0.3.46). **제공자 수에 따라 자란다**: 별도 창을 접고 카드를
    /// 팝오버 안으로 들여왔으므로(사용자 지시: "메인 화면 자체에 다 뜨게끔") 더는 한 줄 고정이 아니다.
    /// 내용 높이를 뷰가 `.frame(height:)` 로 **고정**해 두므로 이 값은 산식이다(`AILimitRowWidthBudget`).
    /// 자격증명이 하나도 없으면 카드가 `EmptyView` 라 이 예산도 0 이다(자동 감지 — 설정 토글 없음).
    static func aiLimitCardHeight(providers: Int) -> CGFloat {
        AILimitRowWidthBudget.budgetHeight(providers: providers)
    }
    /// 헤더 주간 목표 편집 인라인 행 높이(pt). 배너는 아니지만 헤더를 그만큼 부풀리므로 같은 예산에 넣는다.
    static let goalEditorHeight: CGFloat = 92
    /// 공지 카드(v0.3.40) 높이(pt, spacing 10 포함) — QR 이 있는 쪽. QR 판(72 + 여백 8×2 = 88)이 글 열(본문 3줄 + 캡션)보다
    /// 높아 본문 길이와 무관하게 한 값이다(ImageRenderer 실측, 본문 폭 316). V0340 이 카드를 얹기 전후 팝오버 높이 차와 대조한다.
    static let appNoticeCardHeight: CGFloat = 144
    /// QR 이 없는 공지 카드(`linkURL` nil · 생성 실패) 높이(pt, spacing 포함). 글 열이 높이를 정하므로 **본문 3줄 최악값**이다 —
    /// 짧은 본문은 이보다 낮고, 과대 추정은 안전측(목록 행이 하나 덜 보일 뿐 창은 안 넘친다).
    static let appNoticeCardHeightWithoutQR: CGFloat = 94

    /// 로그인 + 소속 팀 확정 상태(헤더 카드/팀 카드가 그려지는 메인 화면). 배너 후보 판정에 쓴다.
    private var isMainScreen: Bool {
        store.isSignedIn && !store.isTeamless
    }

    /// 이번 렌더에서 실제로 그릴 배너 하나(없으면 nil). 위에서부터 급한 순서다.
    /// ⚠️ 여기서 **시각에 의존하는 판정을 직접 부르지 마라.** 인자로 줄 수 있는 시각은 매초 갱신되는
    /// store.displayNow 뿐이라, body 최상단인 이 프로퍼티가 그것을 관찰 등록해 팝오버 전체 서브트리가
    /// 매초 무효화된다(잎 뷰 격리 불변식 위반 — 실제 회귀 지점이었다). 유예형 배너가 다시 생기면
    /// 스토어가 판정 **결과만** 상태로 밀어 넣게 하고 여기서는 그 상태만 읽어라.
    /// 팝오버에 띄울 받은 오목 신청(없으면 nil). **스토어가 만료 판정을 끝낸 결과만 읽는다**(`bannerInvite`) —
    /// 여기서 `expiresAt` 을 시각과 비교하면 아래 경고의 매초 무효화가 그대로 재발한다. 스냅샷은 previewGomokuInvite 로 주입한다.
    private var gomokuBannerInvite: GomokuInvite? {
        previewGomokuInvite ?? store.gomoku.bannerInvite
    }

    /// 배너 [수락]: 서버 수락 → 대결 창 → 팝오버 닫기. **창 먼저, 팝오버 나중**이다(미니게임 창과 같은 순서 —
    /// 팝오버를 먼저 닫으면 창이 뜨기 전 한 틱 동안 아무 표면도 없다). 닫기는 이 한 곳에서만 부른다
    /// (두 곳에서 부르면 토글이 두 번 일어나 도로 열린다). 수락이 실패해도(만료 등) 창은 연다 — 로비 안내줄이 이유를 말한다.
    private func acceptGomokuInvite(_ invite: GomokuInvite) {
        let gomoku = store.gomoku
        Task { @MainActor in
            await gomoku.respond(inviteID: invite.id, accept: true)
            gomoku.openWindow(focusMatchID: invite.id)
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    /// 배너 [거절]: 서버에 거절만 알린다(창도 팝오버 닫기도 없다 — 하던 일을 계속한다).
    private func declineGomokuInvite(_ invite: GomokuInvite) {
        let gomoku = store.gomoku
        Task { @MainActor in
            await gomoku.respond(inviteID: invite.id, accept: false)
        }
    }

    /// 배너 [보기](v0.3.30): 응답하지 않고 대결 창을 열어 **그 신청**을 보여 준다(로비 오른쪽 열의 받은 신청 카드 —
    /// 거기서 남은 초·판돈·수락/거절을 본다). 순서는 [수락]과 같다: **창 먼저, 팝오버 나중**, 닫기는 이 한 곳에서만.
    private func openGomokuInvite(_ invite: GomokuInvite) {
        store.gomoku.openWindow(focusMatchID: invite.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 팝오버에 띄울 받은 **체스** 신청(없으면 nil). 오목과 같은 규약: **스토어가 만료 판정을 끝낸 결과만** 읽는다
    /// (`visibleIncoming` — 만료는 스토어 타이머가 `incoming` 에서 걷어낸다). 여기서 `expiresAt` 을 시각과
    /// 비교하면 팝오버 전체가 매초 무효화된다(위 ⚠️).
    private var chessBannerInvite: ChessInvite? {
        previewChessInvite ?? store.chess.visibleIncoming
    }

    /// 배너 [수락]: 서버 수락 → 체스 창 → 팝오버 닫기(오목과 **같은 순서** — 창 먼저, 팝오버 나중).
    private func acceptChessInvite(_ invite: ChessInvite) {
        let chess = store.chess
        Task { @MainActor in
            await chess.respond(inviteID: invite.id, accept: true)
            chess.openWindow(focusMatchID: invite.id)
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineChessInvite(_ invite: ChessInvite) {
        let chess = store.chess
        Task { @MainActor in
            await chess.respond(inviteID: invite.id, accept: false)
        }
    }

    private func openChessInvite(_ invite: ChessInvite) {
        store.chess.openWindow(focusMatchID: invite.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 받은 체스 신청 배너. 그릴지는 `topBanner` 하나가 정한다(배너는 한 번에 하나).
    @ViewBuilder
    private var chessInviteBanner: some View {
        if topBanner == .chessInvite, let invite = chessBannerInvite {
            ChessInviteBanner(
                invite: invite,
                onAccept: { acceptChessInvite(invite) },
                onDecline: { declineChessInvite(invite) },
                onOpen: { openChessInvite(invite) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 팝오버에 띄울 받은 **테트리스** 신청(없으면 nil). 체스와 같은 규약: **스토어가 만료 판정을 끝낸 결과만** 읽는다.
    private var tetrisBannerInvite: TetrisDuelInvite? {
        previewTetrisInvite ?? store.tetris.visibleIncoming
    }

    /// 배너 [수락]: 서버 수락 → 테트리스 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 닫기는 이 한 곳에서만).
    private func acceptTetrisInvite(_ invite: TetrisDuelInvite) {
        let tetris = store.tetris
        Task { @MainActor in
            await tetris.respond(inviteID: invite.id, accept: true)
            tetris.openWindow(focusMatchID: invite.id)
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineTetrisInvite(_ invite: TetrisDuelInvite) {
        let tetris = store.tetris
        Task { @MainActor in
            await tetris.respond(inviteID: invite.id, accept: false)
        }
    }

    private func openTetrisInvite(_ invite: TetrisDuelInvite) {
        store.tetris.openWindow(focusMatchID: invite.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 받은 테트리스 신청 배너. 그릴지는 `topBanner` 하나가 정한다(배너는 한 번에 하나).
    @ViewBuilder
    private var tetrisInviteBanner: some View {
        if topBanner == .tetrisInvite, let invite = tetrisBannerInvite {
            TetrisDuelInviteBanner(
                invite: invite,
                onAccept: { acceptTetrisInvite(invite) },
                onDecline: { declineTetrisInvite(invite) },
                onOpen: { openTetrisInvite(invite) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 팝오버에 띄울 받은 **아잉 큐브** 초대(없으면 nil). 테트리스와 같은 규약: **스토어가 만료·차단을 걷은 목록만** 읽는다.
    private var rummyBannerInvite: RummyRoom? {
        previewRummyInvite ?? store.rummy.incomingInvites.first
    }

    /// 배너 [참가]: 서버 참가 → 큐브 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 닫기는 이 한 곳에서만).
    /// 참가 결과(방이 찼다 · 루비가 모자라다 …)는 스토어 문구가 창에서 말한다.
    private func joinRummyInvite(_ room: RummyRoom) {
        let rummy = store.rummy
        rummy.join(room.id)
        rummy.openWindow(focusMatchID: room.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    private func declineRummyInvite(_ room: RummyRoom) {
        store.rummy.decline(room.id)
    }

    private func openRummyInvite(_ room: RummyRoom) {
        store.rummy.openWindow(focusMatchID: room.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 받은 아잉 큐브 초대 배너. 그릴지는 `topBanner` 하나가 정한다(배너는 한 번에 하나).
    @ViewBuilder
    private var rummyInviteBanner: some View {
        if topBanner == .rummyInvite, let room = rummyBannerInvite {
            RummyInviteBanner(
                room: room,
                onJoin: { joinRummyInvite(room) },
                onDecline: { declineRummyInvite(room) },
                onOpen: { openRummyInvite(room) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 팝오버에 띄울 받은 **아잉 뒤집기** 신청(없으면 nil). 체스와 같은 규약: **스토어가 만료·차단을 걷은 결과만** 읽는다
    /// (`visibleIncoming` — 만료는 스토어 타이머가 `incoming` 에서 걷어낸다). 여기서 시각을 비교하면 팝오버 전체가 매초 무효화된다.
    private var reversiBannerInvite: ReversiInvite? {
        previewReversiInvite ?? store.reversi.visibleIncoming
    }

    /// 배너 [수락]: 서버 수락 → 아잉 뒤집기 창 → 팝오버 닫기(체스와 **같은 순서** — 창 먼저, 팝오버 나중).
    private func acceptReversiInvite(_ invite: ReversiInvite) {
        let reversi = store.reversi
        Task { @MainActor in
            await reversi.respond(inviteID: invite.id, accept: true)
            reversi.openWindow(focusMatchID: invite.id)
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineReversiInvite(_ invite: ReversiInvite) {
        let reversi = store.reversi
        Task { @MainActor in
            await reversi.respond(inviteID: invite.id, accept: false)
        }
    }

    private func openReversiInvite(_ invite: ReversiInvite) {
        store.reversi.openWindow(focusMatchID: invite.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 받은 아잉 뒤집기 신청 배너. 그릴지는 `topBanner` 하나가 정한다(배너는 한 번에 하나).
    @ViewBuilder
    private var reversiInviteBanner: some View {
        if topBanner == .reversiInvite, let invite = reversiBannerInvite {
            ReversiInviteBanner(
                invite: invite,
                onAccept: { acceptReversiInvite(invite) },
                onDecline: { declineReversiInvite(invite) },
                onOpen: { openReversiInvite(invite) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 팝오버에 띄울 받은 **아잉 마작** 초대(없으면 nil). 큐브와 같은 규약: **스토어가 만료·차단을 걷은 목록만** 읽는다.
    private var mahjongBannerInvite: MahjongRoom? {
        previewMahjongInvite ?? store.mahjong.visibleInvites.first
    }

    /// 배너 [참가]: 서버 참가 → 마작 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 큐브와 같은 순서).
    /// 참가 결과(방이 찼다 · 루비가 모자라다 …)는 스토어 문구가 창에서 말한다.
    private func joinMahjongInvite(_ room: MahjongRoom) {
        let mahjong = store.mahjong
        Task { @MainActor in
            await mahjong.join(roomID: room.id)
            mahjong.openWindow(focusMatchID: room.id.uuidString.lowercased())
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineMahjongInvite(_ room: MahjongRoom) {
        let mahjong = store.mahjong
        Task { @MainActor in
            await mahjong.decline(roomID: room.id)
        }
    }

    private func openMahjongInvite(_ room: MahjongRoom) {
        store.mahjong.openWindow(focusMatchID: room.id.uuidString.lowercased())
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 받은 아잉 마작 초대 배너. 그릴지는 `topBanner` 하나가 정한다(배너는 한 번에 하나).
    @ViewBuilder
    private var mahjongInviteBanner: some View {
        if topBanner == .mahjongInvite, let room = mahjongBannerInvite {
            MahjongInviteBanner(
                room: room,
                onJoin: { joinMahjongInvite(room) },
                onDecline: { declineMahjongInvite(room) },
                onOpen: { openMahjongInvite(room) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 아잉 마작 자리 비움 배너 후보 — **이 기기가 연 판**의 내 자리가 비움일 때만(스토어 `hasAwaySeatHere` 가 장부까지 본다).
    private var showsMahjongAwayBanner: Bool {
        previewMahjongAway || store.mahjong.hasAwaySeatHere
    }

    /// 배너 [돌아가기]: 마작 창을 열고 → 자리로 돌아온다 → 팝오버 닫기(창 먼저, 팝오버 나중).
    private func comeBackToMahjong() {
        let mahjong = store.mahjong
        mahjong.openWindow(focusMatchID: mahjong.match?.match?.id)
        Task { @MainActor in
            await mahjong.comeBack()
        }
        WindowTopAnchor.dismissMenuPopover()
    }

    @ViewBuilder
    private var mahjongAwayBanner: some View {
        if topBanner == .mahjongAway {
            MahjongAwayBanner(onComeBack: { comeBackToMahjong() })
        }
    }

    /// 팝오버에 띄울 받은 **1:1 길건너** 신청(없으면 nil). 테트리스와 같은 규약: **스토어가 만료·차단을 걷은 결과만** 읽는다.
    private var crossyDuelBannerInvite: CrossyDuelInvite? {
        previewCrossyDuelInvite ?? store.crossyDuel.visibleIncoming
    }

    /// 배너 [수락]: 서버 수락 → 1:1 길건너 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 테트리스와 같은 순서).
    private func acceptCrossyDuelInvite(_ invite: CrossyDuelInvite) {
        let crossyDuel = store.crossyDuel
        Task { @MainActor in
            await crossyDuel.respond(inviteID: invite.id, accept: true)
            crossyDuel.openWindow(focusMatchID: invite.id)
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineCrossyDuelInvite(_ invite: CrossyDuelInvite) {
        let crossyDuel = store.crossyDuel
        Task { @MainActor in
            await crossyDuel.respond(inviteID: invite.id, accept: false)
        }
    }

    private func openCrossyDuelInvite(_ invite: CrossyDuelInvite) {
        store.crossyDuel.openWindow(focusMatchID: invite.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 받은 1:1 길건너 신청 배너. 그릴지는 `topBanner` 하나가 정한다(배너는 한 번에 하나).
    @ViewBuilder
    private var crossyDuelInviteBanner: some View {
        if topBanner == .crossyDuelInvite, let invite = crossyDuelBannerInvite {
            CrossyDuelInviteBanner(
                invite: invite,
                onAccept: { acceptCrossyDuelInvite(invite) },
                onDecline: { declineCrossyDuelInvite(invite) },
                onOpen: { openCrossyDuelInvite(invite) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 팝오버에 띄울 받은 **1:1 알까기** 신청(없으면 nil). 길건너와 같은 규약: **스토어가 만료·차단·내 판을 걷은 결과만** 읽는다
    /// (시계를 읽지 않는다 — 만료는 스토어 타이머가 걷는다).
    private var alkkagiBannerInvite: AlkkagiInvite? {
        previewAlkkagiInvite ?? store.alkkagi.visibleIncoming
    }

    /// 배너 [수락]: 서버 수락 → 1:1 알까기 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 다섯 게임과 같은 순서). **결과와 상관없이** 창을 연다
    /// (다섯 게임 5/5 — 실패 까닭은 창 안내 줄이 말한다, SPEC §0 #12 · VC-4). 겹친 누름은 스토어 `respond` 가 `isBusy` 로 막는다.
    private func acceptAlkkagiInvite(_ invite: AlkkagiInvite) {
        let alkkagi = store.alkkagi
        Task { @MainActor in
            await alkkagi.respond(inviteID: invite.id, accept: true)
            alkkagi.openWindow(focusMatchID: invite.id)
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineAlkkagiInvite(_ invite: AlkkagiInvite) {
        let alkkagi = store.alkkagi
        Task { @MainActor in
            await alkkagi.respond(inviteID: invite.id, accept: false)
        }
    }

    private func openAlkkagiInvite(_ invite: AlkkagiInvite) {
        store.alkkagi.openWindow(focusMatchID: invite.id)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 팝오버에 띄울 받은 **언덕 드라이브 1:1** 신청(없으면 nil). 스토어가 만료 · 차단 · 내 판을 걷은 목록만 읽는다.
    private var hillDuelBannerInvite: HillDuelInviteRow? {
        previewHillDuelInvite ?? store.hillDuel.visibleInvites.first
    }

    /// 배너 [수락]: 서버 수락 → 1:1 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 다른 게임과 같은 순서). 결과와 상관없이 창을 연다
    /// (실패 까닭은 창 안내 줄이 말한다). 겹친 누름은 배너가 `isWorking` 으로 막는다.
    private func joinHillDuelInvite(_ room: HillDuelInviteRow) {
        let hill = store.hillDuel
        Task { @MainActor in
            await hill.respond(matchID: room.matchId, accept: true)
            hill.openWindow()
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineHillDuelInvite(_ room: HillDuelInviteRow) {
        let hill = store.hillDuel
        Task { @MainActor in
            await hill.respond(matchID: room.matchId, accept: false)
        }
    }

    private func openHillDuelInvite(_ room: HillDuelInviteRow) {
        store.hillDuel.openWindow()
        WindowTopAnchor.dismissMenuPopover()
    }

    @ViewBuilder
    private var hillDuelInviteBanner: some View {
        if topBanner == .hillDuelInvite, let room = hillDuelBannerInvite {
            HillDuelInviteBanner(
                room: room,
                isBusy: store.hillDuel.isWorking,
                onJoin: { joinHillDuelInvite(room) },
                onDecline: { declineHillDuelInvite(room) },
                onOpen: { openHillDuelInvite(room) },
                // 〔GGL v2〕 수락이 서버에서 막혔으면(같은 그룹 사람끼리) 까닭 + [거절] · [보기]만.
                blockReason: store.hillDuel.inviteBlockReason(room.matchId),
                moreCount: moreInviteCount
            )
        }
    }

    @ViewBuilder
    private var alkkagiInviteBanner: some View {
        if topBanner == .alkkagiInvite, let invite = alkkagiBannerInvite {
            AlkkagiInviteBanner(
                invite: invite,
                isBusy: store.alkkagi.isBusy,
                serverNowMs: { store.alkkagi.estimatedServerNowMs },
                onAccept: { acceptAlkkagiInvite(invite) },
                onDecline: { declineAlkkagiInvite(invite) },
                onOpen: { openAlkkagiInvite(invite) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 팝오버에 띄울 받은 **아잉 윷놀이** 초대(없으면 nil). 마작과 같은 규약: 스토어가 만료 · 내가 앉은 방을 걷은 목록만 읽는다.
    private var yutBannerInvite: YutRoom? {
        previewYutInvite ?? store.yut.visibleInvites.first
    }

    /// 배너 [참가]: 서버 참가 → 윷놀이 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 다른 게임과 같은 순서). 결과와 상관없이 창을 연다
    /// (실패 까닭은 창 안내 줄이 말한다). 겹친 누름은 배너가 `isWorking` 으로 막는다.
    private func joinYutInvite(_ room: YutRoom) {
        let yut = store.yut
        Task { @MainActor in
            await yut.join(roomID: room.id)
            yut.openWindow()
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    /// 팝오버에 띄울 받은 **아잉 줄다리기** 신청(없으면 nil). 스토어가 만료 · 차단 · 내 판을 걷은 목록만 읽는다.
    private var tugBannerInvite: TugInviteRow? {
        previewTugInvite ?? store.tug.visibleInvites.first
    }

    /// 배너 [참가]: 서버 참가 → 줄다리기 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 다른 게임과 같은 순서). 결과와 상관없이 창을 연다
    /// (실패 까닭은 창 안내 줄이 말한다). 겹친 누름은 배너가 `isWorking` 으로 막는다.
    private func joinTugInvite(_ room: TugInviteRow) {
        let tug = store.tug
        Task { @MainActor in
            await tug.respond(matchID: room.matchId, accept: true)
            tug.openWindow()
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineYutInvite(_ room: YutRoom) {
        let yut = store.yut
        Task { @MainActor in
            await yut.decline(roomID: room.id)
        }
    }

    private func openYutInvite(_ room: YutRoom) {
        store.yut.openWindow()
        WindowTopAnchor.dismissMenuPopover()
    }

    private func declineTugInvite(_ room: TugInviteRow) {
        let tug = store.tug
        Task { @MainActor in
            await tug.respond(matchID: room.matchId, accept: false)
        }
    }

    private func openTugInvite(_ room: TugInviteRow) {
        store.tug.openWindow()
        WindowTopAnchor.dismissMenuPopover()
    }

    @ViewBuilder
    private var yutInviteBanner: some View {
        if topBanner == .yutInvite, let room = yutBannerInvite {
            YutInviteBanner(
                room: room,
                isBusy: store.yut.isWorking,
                onJoin: { joinYutInvite(room) },
                onDecline: { declineYutInvite(room) },
                onOpen: { openYutInvite(room) },
                moreCount: moreInviteCount
            )
        }
    }

    @ViewBuilder
    private var tugInviteBanner: some View {
        if topBanner == .tugInvite, let room = tugBannerInvite {
            TugInviteBanner(
                room: room,
                isBusy: store.tug.isWorking,
                onJoin: { joinTugInvite(room) },
                onDecline: { declineTugInvite(room) },
                onOpen: { openTugInvite(room) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 팝오버에 띄울 받은 **박치기 축구 1:1** 신청(없으면 nil). 스토어가 만료 · 차단 · 내 판 · 닫힌 문을 걷은 목록만 읽는다.
    private var bumpSoccerBannerInvite: BumpSoccerDuelInviteRow? {
        previewBumpSoccerInvite ?? store.bumpSoccerDuel.visibleInvites.first
    }

    /// 배너 [수락]: 서버 수락 → 박치기 축구 창 → 팝오버 닫기(창 먼저, 팝오버 나중 — 다른 게임과 같은 순서). 결과와 상관없이 창을 연다
    /// (실패 까닭은 창 안내 줄이 말한다). 겹친 누름은 배너가 `isWorking` 으로 막는다.
    private func joinBumpSoccerInvite(_ room: BumpSoccerDuelInviteRow) {
        let duel = store.bumpSoccerDuel
        Task { @MainActor in
            await duel.respond(matchID: room.matchId, accept: true)
            duel.openWindow()
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    private func declineBumpSoccerInvite(_ room: BumpSoccerDuelInviteRow) {
        let duel = store.bumpSoccerDuel
        Task { @MainActor in
            await duel.respond(matchID: room.matchId, accept: false)
        }
    }

    private func openBumpSoccerInvite(_ room: BumpSoccerDuelInviteRow) {
        store.bumpSoccerDuel.openWindow()
        WindowTopAnchor.dismissMenuPopover()
    }

    private var tankDuelBannerInvite: TankDuelInviteRow? { store.tankDuel.visibleInvites.first }

    private func joinTankDuelInvite(_ room: TankDuelInviteRow) {
        let duel = store.tankDuel
        Task { @MainActor in
            await duel.respond(matchID: room.matchId, accept: true)
            duel.openWindow()
            WindowTopAnchor.dismissMenuPopover()
        }
    }

    @ViewBuilder
    private var tankDuelInviteBanner: some View {
        if topBanner == .tankDuelInvite, let room = tankDuelBannerInvite {
            TankDuelInviteBanner(
                room: room,
                isBusy: store.tankDuel.isWorking,
                onJoin: { joinTankDuelInvite(room) },
                onDecline: { let duel = store.tankDuel; Task { @MainActor in await duel.respond(matchID: room.matchId, accept: false) } },
                onOpen: { store.tankDuel.openWindow(); WindowTopAnchor.dismissMenuPopover() },
                blockReason: store.tankDuelInviteBlockReason(room.matchId),
                moreCount: moreInviteCount
            )
        }
    }

    @ViewBuilder
    private var bumpSoccerInviteBanner: some View {
        if topBanner == .bumpSoccerInvite, let room = bumpSoccerBannerInvite {
            BumpSoccerInviteBanner(
                room: room,
                isBusy: store.bumpSoccerDuel.isWorking,
                onJoin: { joinBumpSoccerInvite(room) },
                onDecline: { declineBumpSoccerInvite(room) },
                onOpen: { openBumpSoccerInvite(room) },
                // 〔GGL v2〕 수락이 서버에서 막혔으면(같은 그룹 사람끼리) 까닭 + [거절] · [보기]만.
                blockReason: store.bumpSoccerInviteBlockReason(room.matchId),
                moreCount: moreInviteCount
            )
        }
    }

    // MARK: 판 계속 · 방 열어 둠(셋째 판 top-banners #3 · #4)

    /// 1:1 창을 닫았는데(창이 안 보임) 끝나지 않은 내 판 — 게임 차례 그대로 첫 판 하나. 각 스토어가 이미 쥔 판 상태만 읽는다(새 조회 없음).
    /// 판이 끝나면(`isFinished`) 스토어 신호가 판을 걷고 띠도 사라진다. 시계를 읽지 않는다.
    /// 수를 두고 기다리는 네 게임(오목 · 체스 · 아잉 뒤집기 · 알까기)만 본다 — 실시간 판(테트리스 · 길건너)의 판 상태는 초마다 여러 번
    /// 바뀌어, 여기서 읽으면 창이 안 보이는 동안 팝오버 전체가 그 빠르기로 다시 그려진다(잎 뷰 격리). 창이 보이면 판을 읽지 않는다.
    private var ongoingDuel: OngoingDuelBannerItem? {
        if let previewOngoingDuel { return previewOngoingDuel }
        guard store.isSignedIn else { return nil }
        func name(_ raw: String) -> String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? TopBannerText.someone : trimmed
        }
        let gomoku = store.gomoku
        if !gomoku.isWindowVisible, let m = gomoku.match, !m.isFinished {
            return OngoingDuelBannerItem(icon: "circle.grid.3x3.fill", game: DuelRoomGame.gomoku.title,
                                         peerName: name(m.opponent.displayName),
                                         open: { gomoku.openWindow(focusMatchID: m.id) })
        }
        let chess = store.chess
        if !chess.isWindowVisible, let m = chess.match, !m.isFinished {
            return OngoingDuelBannerItem(icon: ChessEntryIcon.resolved, game: DuelRoomGame.chess.title,
                                         peerName: name(m.opponent.displayName),
                                         open: { chess.openWindow(focusMatchID: m.id) })
        }
        let reversi = store.reversi
        if !reversi.isWindowVisible, let m = reversi.match, !m.isFinished {
            return OngoingDuelBannerItem(icon: ReversiEntryIcon.resolved, game: DuelRoomGame.reversi.title,
                                         peerName: name(m.opponent.displayName),
                                         open: { reversi.openWindow(focusMatchID: m.id) })
        }
        let alkkagi = store.alkkagi
        if !alkkagi.isWindowVisible, let m = alkkagi.match, m.phase != .finished {
            let peer = m.myColor == .black ? m.white : m.black
            return OngoingDuelBannerItem(icon: AlkkagiEntryIcon.resolved,
                                         game: TopBannerText.shortGameName(DuelRoomGame.alkkagi.title),
                                         peerName: name(peer.displayName),
                                         open: { alkkagi.openWindow(focusMatchID: m.id) })
        }
        return nil
    }

    /// 내가 열어 둔 1:1 방(`DuelRoomStore.myRoom` — 앱 하나에 방 하나 · 창과 상관없이 숨 쉼). 내린 게임 방은 띄우지 않는다.
    private var openDuelRoom: OpenDuelRoomBannerItem? {
        if let previewOpenDuelRoom { return previewOpenDuelRoom }
        guard store.isSignedIn, let room = store.duelRooms.myRoom, room.isOpen, let game = room.game else { return nil }
        // 서버가 끈 게임의 방은 띄우지 않는다(게임 스위치 — 꺼진 칸은 통째로 숨긴다).
        if store.gameSwitches.isOff(game.switchKey) { return nil }
        return OpenDuelRoomBannerItem(icon: Self.duelRoomIcon(game), game: TopBannerText.shortGameName(game.title),
                                      stake: room.stake, room: room)
    }

    @MainActor
    private static func duelRoomIcon(_ game: DuelRoomGame) -> String {
        switch game {
        case .gomoku: "circle.grid.3x3.fill"
        case .chess: ChessEntryIcon.resolved
        case .tetris: TetrisDuelEntryIcon.resolved
        case .reversi: ReversiEntryIcon.resolved
        case .crossyDuel: CrossyDuelEntryIcon.resolved
        case .alkkagi: AlkkagiEntryIcon.resolved
        case .hillDuel: HillDuelEntryIcon.resolved
        case .bumpSoccer: MiniGameBumpSoccerEntryButton.icon
        case .tankDuel: MiniGameTankDuelEntryButton.icon
        }
    }

    /// [방 보기] — 그 게임 창(대기창)을 연다 · 창 먼저, 팝오버 나중(다른 띠와 같은 순서).
    private func openDuelRoomGame(_ game: DuelRoomGame) {
        switch game {
        case .gomoku: store.gomoku.openWindow(focusMatchID: nil)
        case .chess: store.chess.openWindow(focusMatchID: nil)
        case .tetris: store.tetris.openWindow(focusMatchID: nil)
        case .reversi: store.reversi.openWindow(focusMatchID: nil)
        case .crossyDuel: store.crossyDuel.openWindow(focusMatchID: nil)
        case .alkkagi: store.alkkagi.openWindow(focusMatchID: nil)
        case .hillDuel: store.hillDuel.openWindow()
        case .bumpSoccer: store.bumpSoccerDuel.openWindow()
        case .tankDuel: store.tankDuel.openWindow()
        }
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 판 계속 띠 — '민수님과 오목 대결 중 [돌아가기]'(주황 · 마작 자리 비움 띠와 같은 틀). [돌아가기] = 그 대결 창.
    @ViewBuilder
    private var duelOngoingBanner: some View {
        if topBanner == .duelOngoing, let item = ongoingDuel {
            TopLineBanner(icon: item.icon, tint: CheckTheme.pending, actionTitle: TopBannerText.comeBack,
                          action: {
                              item.open()
                              WindowTopAnchor.dismissMenuPopover()
                          }) {
                Text(TopBannerText.ongoingTitle(name: item.peerName, game: item.game))
            }
        }
    }

    /// 방 열어 둠 띠 — [방 보기] = 그 게임 대기창 · [닫기] = `duel_room_close`(스토어 `closeMyRoom`).
    @ViewBuilder
    private var roomOpenBanner: some View {
        if topBanner == .roomOpen, let item = openDuelRoom {
            let rooms = store.duelRooms
            OpenDuelRoomBanner(
                item: item,
                waitedSeconds: { rooms.waitedSeconds(item.room) },
                onView: { if let game = item.room.game { openDuelRoomGame(game) } },
                onClose: { Task { @MainActor in await rooms.closeMyRoom() } }
            )
        }
    }

    /// 받은 오목 신청 배너(v0.3.30 — 헤더 카드 아래 · 무소속 화면 맨 위). 그릴지는 `topBanner` 하나가 정한다 —
    /// 배너는 **한 번에 하나**라는 창 높이 예산(`TopBanner` 주석)은 자리가 옮겨 가도 그대로다.
    /// 남은 초는 배너 안의 **잎**(`GomokuInviteBannerCountdown`)만 읽는다 — 이 프로퍼티가 시계를 읽으면 팝오버 전체가 매초 돈다.
    @ViewBuilder
    private var gomokuInviteBanner: some View {
        if topBanner == .gomokuInvite, let invite = gomokuBannerInvite {
            GomokuInviteBanner(
                invite: invite,
                onAccept: { acceptGomokuInvite(invite) },
                onDecline: { declineGomokuInvite(invite) },
                onOpen: { openGomokuInvite(invite) },
                moreCount: moreInviteCount
            )
        }
    }

    /// 받은 신청 후보(게임 차례 그대로) — 끝나는 시각(epoch 초 · 모르면 nil)과 그 게임의 신청 수. 각 게임의 `*BannerInvite` 계산값만
    /// 읽는다(꺼진 게임 · 내린 게임 거름은 그 계산값 한 곳에 있다 — 여기서 목록을 따로 읽지 않는다. 수는 그 게임이 후보일 때만 센다).
    /// 끝나는 시각은 저장된 값이라 시계를 읽지 않는다(위 ⚠️ · 꺼내기는 `TopBannerOrder.expiry` 한 곳).
    private var inviteCandidates: [(kind: TopBanner, expiry: Double?, count: Int)] {
        guard store.isSignedIn else { return [] }
        var out: [(kind: TopBanner, expiry: Double?, count: Int)] = []
        if let i = gomokuBannerInvite { out.append((.gomokuInvite, TopBannerOrder.expiry(i), 1)) }
        if let i = chessBannerInvite { out.append((.chessInvite, TopBannerOrder.expiry(i), 1)) }
        if let i = tetrisBannerInvite { out.append((.tetrisInvite, TopBannerOrder.expiry(i), 1)) }
        if let r = rummyBannerInvite {
            out.append((.rummyInvite, TopBannerOrder.expiry(r), previewRummyInvite != nil ? 1 : max(1, store.rummy.incomingInvites.count)))
        }
        if let i = reversiBannerInvite { out.append((.reversiInvite, TopBannerOrder.expiry(i), 1)) }
        if let r = mahjongBannerInvite {
            out.append((.mahjongInvite, TopBannerOrder.expiry(r), previewMahjongInvite != nil ? 1 : max(1, store.mahjong.visibleInvites.count)))
        }
        if let i = crossyDuelBannerInvite { out.append((.crossyDuelInvite, TopBannerOrder.expiry(i), 1)) }
        if let i = alkkagiBannerInvite { out.append((.alkkagiInvite, TopBannerOrder.expiry(i), 1)) }
        if let r = yutBannerInvite {
            out.append((.yutInvite, TopBannerOrder.expiry(r), previewYutInvite != nil ? 1 : max(1, store.yut.visibleInvites.count)))
        }
        if let r = tugBannerInvite {
            out.append((.tugInvite, TopBannerOrder.expiry(r), previewTugInvite != nil ? 1 : max(1, store.tug.visibleInvites.count)))
        }
        if let r = hillDuelBannerInvite {
            out.append((.hillDuelInvite, TopBannerOrder.expiry(r), previewHillDuelInvite != nil ? 1 : max(1, store.hillDuel.visibleInvites.count)))
        }
        if let r = bumpSoccerBannerInvite {
            out.append((.bumpSoccerInvite, TopBannerOrder.expiry(r),
                        previewBumpSoccerInvite != nil ? 1 : max(1, store.bumpSoccerDuel.visibleInvites.count)))
        }
        if let r = tankDuelBannerInvite {
            out.append((.tankDuelInvite, TopBannerOrder.expiry(r), max(1, store.tankDuel.visibleInvites.count)))
        }
        return out
    }

    /// 먼저 설 받은 신청(셋째 판 — 남은 시간이 짧은 것 먼저 · `TopBannerOrder`).
    private var firstInvite: TopBanner? {
        let candidates = inviteCandidates
        return TopBannerOrder.firstIndex(expiries: candidates.map(\.expiry)).map { candidates[$0].kind }
    }

    /// 먼저 선 신청 띠 끝의 '외 N건' — 다른 받은 신청 수(셋째 판 top-banners #2 · 띠는 한 번에 하나).
    private var moreInviteCount: Int {
        max(0, inviteCandidates.reduce(0) { $0 + $1.count } - 1)
    }

    /// 차례 표 하나(셋째 판 top-banners): 12시간 확인 > 받은 신청(남은 시간 짧은 것 먼저) > 진행 중 판 · 열어 둔 방 > 회고 · 답장 · 선물 >
    /// 새 버전 > 공지. 띠는 한 번에 하나다(위 `TopBanner` 주석 — 창 높이 예산). 업데이트 뒤 안내 · 어제 상금 띠는 만들지 않는다.
    private var topBanner: TopBanner? {
        if isMainScreen, showsLongSessionBanner { return .longSession }
        if let firstInvite { return firstInvite }
        if store.isSignedIn, showsMahjongAwayBanner { return .mahjongAway }
        if store.isSignedIn, ongoingDuel != nil { return .duelOngoing }
        if store.isSignedIn, openDuelRoom != nil { return .roomOpen }
        if store.isSignedIn, store.showsRetroBanner { return .retro }
        // 답장은 새 버전 안내보다 급하다(내가 쓴 글에 온 답이라 사람이 기다리고 있다).
        // 판정은 스토어가 끝내 둔 것을 읽기만 한다 — 위 경고 그대로, 여기서 시각을 비교하지 않는다.
        if store.isSignedIn, store.showsFeedbackReplyBanner { return .feedbackReply }
        // 받을 선물(v0.3.66 생일 · v0.3.74 술 한잔). 판정은 스토어가 끝내 둔 값(열린 선물)을 읽기만 한다.
        if store.isSignedIn, store.showsCakeGiftCard, !store.isCakeGiftScreenShowing { return .cakeGift }
        if showsUpdateBanner { return .update }
        // 공지는 **업데이트 다음**이다(TopBanner.appNotice 주석). 로그인한 사람에게만 — 공지는 이미 쓰는 사람에게 하는
        // 말이고(아이폰 앱도 있어요), 닫기의 기기별 기록도 그 사람 몫이다. 판정은 스토어가 끝내 둔 값(닫았으면 nil)을 읽기만 한다.
        if store.isSignedIn, store.appNotice != nil { return .appNotice }
        return nil
    }

    /// 받은 신청 띠 높이(셋째 판 decl-03) — 둘째 줄(판돈 · 막힌 까닭 · 외 N건)이 없으면 한 줄 낮다. 띠와 같은 술어(`hasSecondLine`)를 본다.
    private func inviteBannerHeight(stake: Int?, blockReason: String? = nil) -> CGFloat {
        DuelInviteBannerCard<EmptyView>.hasSecondLine(stake: stake, moreCount: moreInviteCount, blockReason: blockReason)
            ? Self.gomokuInviteBannerHeight : Self.inviteBannerOneLineHeight
    }

    private var topBannerHeight: CGFloat {
        switch topBanner {
        case .longSession: return Self.longSessionBannerHeight
        // 받은 신청 띠(셋째 판 decl-03) — 둘째 줄이 서면 두 줄(92), 아니면 한 줄 낮다.
        case .gomokuInvite: return inviteBannerHeight(stake: gomokuBannerInvite?.stake)
        case .chessInvite: return inviteBannerHeight(stake: chessBannerInvite?.stake)
        case .tetrisInvite: return inviteBannerHeight(stake: tetrisBannerInvite?.stake)
        case .rummyInvite: return inviteBannerHeight(stake: rummyBannerInvite?.stake)
        case .reversiInvite: return inviteBannerHeight(stake: reversiBannerInvite?.stake)
        case .mahjongInvite: return inviteBannerHeight(stake: mahjongBannerInvite?.stake)
        case .mahjongAway: return Self.mahjongAwayBannerHeight
        case .duelOngoing, .roomOpen: return Self.topLineBannerHeight
        case .crossyDuelInvite: return inviteBannerHeight(stake: crossyDuelBannerInvite?.stake)
        case .alkkagiInvite: return inviteBannerHeight(stake: alkkagiBannerInvite?.stake)
        // 윷 초대는 루비를 걸지 않는다(판돈 마디 없음).
        case .yutInvite: return inviteBannerHeight(stake: nil)
        case .tugInvite: return inviteBannerHeight(stake: tugBannerInvite?.stake)
        case .hillDuelInvite:
            return inviteBannerHeight(stake: hillDuelBannerInvite?.stake,
                                      blockReason: hillDuelBannerInvite.flatMap { store.hillDuel.inviteBlockReason($0.matchId) })
        case .bumpSoccerInvite:
            return inviteBannerHeight(stake: bumpSoccerBannerInvite?.stake,
                                      blockReason: bumpSoccerBannerInvite.flatMap { store.bumpSoccerInviteBlockReason($0.matchId) })
        case .tankDuelInvite:
            return inviteBannerHeight(stake: tankDuelBannerInvite?.stake,
                                      blockReason: tankDuelBannerInvite.flatMap { store.tankDuelInviteBlockReason($0.matchId) })
        case .retro: return Self.inlineBannerHeight
        // 회고와 같은 InlineActionBanner 한 줄이라 높이도 같다(배너는 동시에 하나뿐이므로 더하지 않는다).
        case .feedbackReply: return Self.inlineBannerHeight
        // 다시 열기 카드도 같은 InlineActionBanner 한 줄이다.
        case .cakeGift: return Self.inlineBannerHeight
        case .update:
            // 셋째 판 — 접힌 한 줄이 기본이다(버전마다 처음 한 번 · ▾ 로 펼친 때만 아래 산식). 띠와 같은 술어(`updateBannerExpanded`).
            guard updateBannerExpanded else { return Self.updateBannerCollapsedHeight }
            // 노트가 있으면 줄 수만큼 배너가 자란다(없으면 예전과 같은 높이 — 목록 행수 예산도 그대로).
            let notes = updateBannerNotes
            guard !notes.isEmpty else { return Self.updateBannerHeight }
            return Self.updateBannerHeight + Self.updateNoteBlockPadding + CGFloat(notes.count) * Self.updateNoteLineHeight
        case .appNotice:
            // QR 이 실제로 그려질 때만 QR 쪽 예산이다 — 주소가 nil 이거나 생성이 실패하면 카드가 자리를 비우고 낮아진다.
            guard let notice = store.appNotice, AppNoticeCard.qrImage(for: notice) != nil else {
                return Self.appNoticeCardHeightWithoutQR
            }
            return Self.appNoticeCardHeight
        case nil: return 0
        }
    }

    /// 하위 패널(리그/토큰/찌르기/개인 기록/울트라/**1:1 대화**/**제보**/**캐릭터**/**상점**/**미션**)이 열려 있는지.
    /// 열려 있으면 팀 카드 자리를 그 패널이 대신 쓴다.
    ///
    /// 미니게임은 **여기 없다** — v0.2.46 에 별도 창(`CheckMiniGameWindowController`)으로 나갔다. 팝오버 자리를
    /// 안 먹으므로 토큰 소모량 행도 그대로 있어야 한다(여기 더하면 게임 창을 열어 둔 동안 그 행이 사라진다).
    /// 설정도 같은 이유로 없다. **남은 별도 창은 그 둘뿐이다** — 제보와 메시지는 v0.2.50 에 여기로 내려왔다.
    ///
    /// ★ 새 패널을 만들면 **여기 더하는 것을 잊지 마라.** 빠뜨리면 토큰 소모량 행이 패널과 함께 그려져
    ///   창이 700pt 상한을 넘고 푸터(로그아웃/앱 종료)가 화면 밖으로 잘린다 — 그 순간 사용자는
    ///   로그아웃할 방법을 잃는다. 이 목록의 원소 수는 스토어의 isXxxVisible 플래그 수와 같아야 한다
    ///   (`CheckMenuRenderTests.everyPanelFlagIsCountedInTheTokenRowGate` 가 그 두 수를 세어 못 박는다).
    private var isSubPanelOpen: Bool {
        store.isLeaderboardVisible || store.isTokenBoardVisible || store.isPokePanelVisible
            || store.isInsightsPanelVisible || store.isUltraPanelVisible
            || store.isMessagePanelVisible || store.isFeedbackPanelVisible
            || store.isCharacterPanelVisible || store.isShopPanelVisible
            || store.isMissionPanelVisible || store.isGroupPanelVisible
    }

    /// 위 목록이 세는 **패널 깃발의 이름들**(테스트가 읽는 유일한 권위).
    ///
    /// 왜 배열까지 두는가: 깃발을 더하면서 `isSubPanelOpen` 에 얹는 것을 잊는 것이 이 화면의 대표 회귀인데,
    /// 소스 문자열을 세는 테스트만으로는 "스토어에 깃발이 몇 개인가"를 알 수 없다. 이 배열이 그 두 세계를
    /// 잇는다 — 테스트는 (가) 이 배열의 이름이 전부 `isSubPanelOpen` 본문에 나오는지와
    /// (나) 스토어에 그 이름의 깃발이 실제로 있는지를 함께 본다.
    static let subPanelFlagNames = [
        "isLeaderboardVisible", "isTokenBoardVisible", "isPokePanelVisible",
        "isInsightsPanelVisible", "isUltraPanelVisible",
        "isMessagePanelVisible", "isFeedbackPanelVisible",
        // 캐릭터 선택(v0.3.15). 진입점은 레일이 아니라 헤더 마스코트지만, **팝오버 자리를 먹는 것은 같다** —
        // 들어오는 문이 어디냐가 아니라 팀 카드 자리를 대신 쓰느냐가 이 목록의 기준이다.
        "isCharacterPanelVisible",
        // 상점(v0.3.17). 진입점은 헤더의 루비 잔량 칩이지만, 팝오버 자리를 먹는 것은 같다.
        "isShopPanelVisible",
        // 미션(v0.3.56 — 레일 [미션]). 3시간 줄 · 이번 주 근무 줄 · 방금 받은 안내가 울트라 화면에서 이리로 왔다.
        "isMissionPanelVisible",
        // 그룹 화면(그룹 개편 M4 — 찾기 · 코드 · 만들기 / 고른 그룹 설정). 문은 그룹 고르기 줄과 개인 홈 카드다.
        "isGroupPanelVisible"
    ]

    /// 토큰 소모량 행은 홈(팀 목록) 화면의 구성요소다 — 하위 패널이 열리면 감춘다. 패널이 쓸 세로 공간을
    /// 되찾아 창 높이 상한을 지키고, 패널 안에서 이 행이 할 일도 없다(패널마다 뒤로 버튼이 있다).
    private var showsTokenUsageRow: Bool {
        !isSubPanelOpen
    }

    /// AI 리밋 카드를 그리는가(v0.3.45). 하위 패널이 열려 있으면 감추고(그 자리는 패널이 쓴다),
    /// **자격증명이 하나도 없으면 애초에 그리지 않는다** — 설정 토글이 없는 이유가 이것이다(자동 감지).
    /// 카드 자체도 같은 판정을 하지만 예산이 그 판정을 모르면 창 높이가 어긋난다(짝 게이트).
    private var showsAILimitRow: Bool {
        !isSubPanelOpen && store.aiLimits.isAvailable
    }

    /// 리밋 카드가 세울 제공자 수(v0.3.46). 카드 높이가 여기에 끌려가므로 **예산도 같은 수를 센다** —
    /// 짝 게이트의 나머지 반쪽이다. 이 값은 10분에 한 번(리밋 갱신) 바뀌므로 매초 무효화 경로가 아니다
    /// (`showsAILimitRow` 가 같은 스토어의 `isAvailable` 을 읽는 것과 같은 자리·같은 주기).
    private var aiLimitProviderCount: Int {
        // 맥 셋째 판(decl-02): 첫 화면 카드는 한 번도 못 읽은 도구 줄을 뺀다 — 예산도 같은 목록을 센다(짝 게이트).
        store.aiLimits.homeListedProviders.count
    }

    /// 목록 위쪽에서 선택적으로 자리를 먹는 높이(배너 1개 + 토큰 소모량 행). 목록 패널은 이만큼 무스크롤
    /// 표시 행수를 줄여, 어떤 조합에서도 창이 상한을 넘지 않게 한다(줄어든 행은 스크롤로 밀릴 뿐 사라지지 않는다).
    private var listExtraChromeHeight: CGFloat {
        // 소모량이 0이어도 같은 높이의 순위판 진입 행(CheckTokenUsageRow.boardEntryRow)이 그려지므로
        // 사용량 유무로 갈라 세지 않는다 — 예전 조건을 그대로 뒀다면 그 행이 예산에 안 잡혀 팀원이 많은
        // 계정에서 목록이 한 행 더 남고 창이 상한을 넘었다.
        // 맥 셋째 판(decl-02): 토큰 줄과 AI 리밋이 **한 장**(`HomeAICard`)이다 — 토큰 줄 자리(53) + 리밋 칸(위 여백 없이).
        // AI 리밋 칸은 **자격증명이 있는 사람에게만** 그려진다. 그래서 예산도 그릴 때만 센다 —
        // 항상 세면 리밋을 쓰지 않는 사람의 목록이 한 행 덜 보이고(없는 자리를 비워 두는 셈),
        // 안 세면 쓰는 사람의 창이 상한을 넘는다(토큰 행이 겪은 바로 그 회귀).
        // v0.3.46: 카드가 제공자 수만큼 자라므로 **그 수를 세서** 예산에 넣는다(한 줄 고정이 아니다).
        let tokenRow = showsTokenUsageRow
            ? HomeAICard.budgetHeight(limitProviders: showsAILimitRow ? aiLimitProviderCount : 0) : 0
        // 편집 줄은 연필이 있을 때만 그려진다(HeaderGoalSection) — 예산도 같은 술어로(그룹원이 되면 줄 없이 높이만 남지 않게).
        // legacy 는 연필이 늘 있어(canEditSelectedGroupGoal 참) 지금 식 그대로다.
        let goalEditor = ((store.isEditingWeeklyGoal && store.canEditSelectedGroupGoal) || previewGoalEditing)
            ? Self.goalEditorHeight : 0
        // 그룹 고르기 줄(칩 줄)은 12-01 에 없앴다 — 팀 카드 첫 줄 이름 ▾ 목록이 대신한다(`GroupNamePickerButton`). 그려지는 것은 없지만
        // 그룹 모드 홈의 팀원 목록 상한은 그때와 같게 둔다(`GroupScreenBudget.homeListReserve`) — 창이 그 줄만큼 짧아진다.
        let groupHomeReserve = (!isSubPanelOpen && store.showsGroupSwitcher) ? GroupScreenBudget.homeListReserve : 0
        // 그룹 사진 띠(0.4.5) — 팀 카드에 그려질 때만(같은 술어). 띠 높이 + 카드 간격만큼 팀원 목록을 줄여 창 상한을 지킨다.
        let photoBand = (!isSubPanelOpen && store.showsGroupSwitcher && store.groupPhotoBand != nil) ? GroupPhotoBandLayout.reserve : 0
        return topBannerHeight + tokenRow + goalEditor + groupHomeReserve + photoBand
    }

    /// 새 버전 띠를 펼쳐 그리는가(셋째 판 top-banners #1) — 띠와 높이 예산(`topBannerHeight`)이 이것 하나를 본다(짝 게이트).
    /// 감지 스토어가 없는 미리보기(`previewUpdateBanner` 만 켠 스냅샷)는 기억을 읽지도 적지도 않고 예전처럼 펼친다 — 시험 프로세스의
    /// 기본 저장소에 '봤다'가 남아 다음 시험의 띠 모양이 바뀌는 일이 없게(시험 잔재 금지).
    private var updateBannerExpanded: Bool {
        if let previewUpdateBannerExpanded { return previewUpdateBannerExpanded }
        guard updateCheck != nil else { return true }
        return UpdateBannerMemory.shared.isExpanded(version: updateBannerVersionText)
    }

    // 배너 표시용 버전 문자열("v" 접두 정규화). 실 감지가 없으면(미리보기) 폴백 버전으로 렌더한다.
    private var updateBannerVersionText: String {
        let raw = updateCheck?.latestVersion ?? "v0.3.0"
        return (raw.hasPrefix("v") || raw.hasPrefix("V")) ? raw : "v\(raw)"
    }

    // 배너에 얹을 패치노트 줄(최신 릴리스 노트 파싱본). 감지가 없거나 노트 없는 옛 릴리스면 빈 배열 →
    // 배너는 노트 줄 없이 예전 모습 그대로 그려진다(회귀 금지). 스냅샷은 previewUpdateNotes 로 주입한다.
    private var updateBannerNotes: [String] {
        let fetched = updateCheck?.latestNotes ?? []
        return fetched.isEmpty ? previewUpdateNotes : fetched
    }

    // MARK: - 창 폭 예산 (2026-09-10 지적: "버튼이 많아졌으니 아예 옆쪽으로 빼서 배치")

    /// 본문 열의 폭(pt). **이 값은 예전 팝오버(340)의 콘텐츠 폭 그대로다** — 340 − 바깥 padding 12×2 = 316.
    /// 팀 이름·동기화 문구·잔디 격자·목록 행의 폭 예산이 전부 292(= 316 − 카드 padding 12×2)를 전제로 계산돼
    /// 있어서(TeamHeaderWidthBudget · FooterWidthBudget · PokeTitleRowWidthBudget · 히트맵/잔디 격자),
    /// 여기를 넓히면 그 계산과 회귀 테스트가 통째로 흔들린다. **넓어지는 것은 창이지 본문이 아니다.**
    static let contentColumnWidth: CGFloat = 316
    /// 오른쪽 세로 레일이 붙는 메인 화면의 창 폭(pt) = 316 + 10(간격) + 64(레일) + 12×2(바깥 padding).
    /// 창은 위·오른쪽 모서리가 고정이라(WindowTopAnchor) 폭이 늘면 **왼쪽으로** 자란다 — 위치는 안 튄다.
    ///
    /// ★ **호출부가 이 폭을 막지 않아야 한다.** `CheckApp` 이 `CheckMenuView(...).frame(width: 340)` 으로
    ///   감싸면 MenuBarExtra 창은 340 에 갇히고, 414 짜리 내용이 그 안에 가운데 정렬로 넘쳐 **레일이
    ///   창 밖으로 밀린다**(SwiftUI 는 frame 밖을 자르지 않을 뿐, 창은 자른다). 팝오버는 자기 폭을
    ///   여기서 스스로 정하므로 호출부에는 `.frame(width:)` 가 없어야 한다.
    static let mainWindowWidth: CGFloat = contentColumnWidth + 10 + CheckMenuSideRail.width + 24
    /// 레일이 없는 화면(로그인 · 무소속)의 창 폭(pt). 예전 그대로 340이다 — 갈 곳이 하나뿐인 화면에
    /// 화면 이동 레일을 세우면 누를 수 없는 버튼 6개가 서 있게 된다.
    static let compactWindowWidth: CGFloat = 340

    var body: some View {
        // 메인 화면(로그인 + 팀 확정)에만 오른쪽 세로 레일을 단다. 로그인/무소속 화면은 예전 폭(340) 그대로다.
        Group {
            if isMainScreen {
                HStack(alignment: .top, spacing: 10) {
                    bodyColumn
                        // 본문은 예전 폭을 그대로 지킨다(contentColumnWidth 주석 참고).
                        .frame(width: Self.contentColumnWidth)
                        // 사람 프로필 카드(2026-12-05 · #d_ORa7uVpFoKEK)가 떠 있으면 아래 목록은 화면 읽기에서 숨긴다(비쳐 보여야 하므로 opacity 는 그대로).
                        .accessibilityHidden(store.visiblePersonProfile != nil)
                        // 사람 프로필 카드 — 본문 열에만 막 + 카드를 덮는다(레일은 덮지 않는다). overlay 라 팝업 높이가 1pt 도 바뀌지 않는다.
                        // 루트 사슬(툴팁 레이어 · 캐릭터 한 표) **안쪽**이라 말풍선 툴팁 · 캐릭터 얼굴 · 신고 결과 줄이 카드 위에도 선다.
                        .overlay(alignment: .top) {
                            PersonProfileOverlay(
                                store: store,
                                clipsInsteadOfScrolling: previewClipsOverflowList,
                                rendersPlainTextEditor: previewPlainTextEditors
                            )
                        }
                    CheckMenuSideRail(store: store)
                }
            } else {
                bodyColumn
            }
        }
            .padding(12)
            // 폭만 고정. 높이는 상태별 콘텐츠에 맞춰 동적으로 잡는다(MenuBarExtra 창 크기 = 콘텐츠 크기).
            .frame(width: isMainScreen ? Self.mainWindowWidth : Self.compactWindowWidth)
            .background(CheckTheme.background)
            .foregroundStyle(CheckTheme.primaryText)
            // 툴팁 말풍선 레이어(v0.3.25) — 팝오버 루트. 창 전체를 덮는 가장 바깥 시각 체인 뒤라, 목록 ScrollView·카드 clipShape
            // 안의 버튼도 말풍선이 잘리지 않고 창 가장자리(오른쪽 레일·하단 푸터) 안으로 배치된다(CheckTooltip.swift).
            .checkTooltipLayer()
            // 사람 아바타의 캐릭터 한 표(2026-09-20) — 팝오버 루트 한 곳에서 건다. 이 아래 모든 사람 아바타가 사진 → 착용 캐릭터 →
            // 이니셜 순으로 그린다(CheckAvatarView.swift 머리 주석). 빠지면 컴파일·스토어 테스트는 초록인 채 전원 이니셜이다.
            .appUserAvatarCharacters(from: store)
            // 그룹 신고 · 그룹에서 내리기 결과 한 줄(그룹 개편 SF-06 · GR-09) — 덧그림이라 창 높이 예산을 바꾸지 않는다. 결과가 없으면 아무것도 안 그린다.
            // 툴팁 레이어 · 캐릭터 한 표 뒤에 단다 — 둘은 가장 바깥 시각 체인 바로 뒤에 붙어 있어야 한다(V0325 · V0335 계약).
            .overlay(alignment: .bottom) { GroupReportToast(store: store) }
            // 팝오버 표시/숨김을 스토어에 알려 티커/폴링 게이팅을 켠다(창 노티 콜백과 수렴 — 멱등이라 중복 무해).
            .onAppear { store.setMenuPresented(true) }
            .onDisappear { store.setMenuPresented(false) }
            // 사람 프로필 카드는 연 화면(+ 고른 그룹)이 바뀌면 닫힌다 — 그리기는 `visiblePersonProfile` 이 같은 순간 멈추고,
            // 남은 상태(카드 자리 시트 · 이 카드의 결과 줄)는 여기 **한 곳**이 걷는다(여는 함수마다 닫기 줄을 흩뿌리지 않는다 — 인계 1-1).
            .onChange(of: store.personProfileScreenKey) { _, _ in store.reconcilePersonProfileWithScreen() }
            .task {
                await store.activateStoredSession()
            }
            .task {
                // 토큰 사용량 갱신 루프를 팝오버 표시 동안만 돌린다(즉시 1회 + 120초 주기 = TokenUsageStore.refreshPeriod, 뷰 사라지면 자동 취소).
                // 첫 스캔 트리거를 여기로 일원화한다 — 토큰 스토어는 init 에서 스캔을 킥하지 않으므로(영속 스냅샷 복원만),
                // 표시 중 이 루프가 값을 채운다. 스캔 대상은 주입된 store.tokenUsage 다 — 프로덕션은 전역 .shared,
                // 렌더 테스트는 격리 인스턴스라, ImageRenderer 가 이 .task 를 돌려도 실홈 스캔이 테스트 .standard 를 오염시키지 않는다.
                await store.tokenUsage.runRefreshLoop()
            }
            .task {
                // 업데이트 감지의 팝오버 경로(v0.3.20 부터 네 갈래 중 하나). 서버 최신 릴리스를 60초 스로틀로 먼저 보고,
                // GitHub 은 폴백으로 하루 1회만 친다. 나머지 셋(실행 5초 뒤 · 5분마다 · 깨어날 때)은 UpdateCheckStore 의
                // startServerWatch 가 맡는다. nil 이면 no-op.
                await updateCheck?.checkIfStale()
            }
    }

    /// 배너 + 본문(왼쪽 열). 레일이 붙든 안 붙든 **같은 뷰**라, 배너·패널 배치가 화면마다 갈리지 않는다.
    @ViewBuilder
    private var bodyColumn: some View {
        VStack(spacing: 10) {
            // 팝오버 최상단: 새 버전 안내 배너([지금 업데이트] 원클릭 + [명령 복사] 폴백). HeaderCard 위에 얹는다.
            // 더 급한 배너가 있으면 이번 팝오버에서는 양보한다(topBanner — 배너는 한 번에 하나만).
            // 맥 앱스토어 판(v0.3.51)에는 배너 자체가 없다 — 업데이트는 앱스토어가 한다(`UpdateBanner` 정의 주석).
            #if !CHECK_MAS
            if topBanner == .update {
                UpdateBanner(versionText: updateBannerVersionText, notes: updateBannerNotes, rummy: store.rummy,
                             rummyGate: RummyUpdateGate(previewPending: previewRummyUpdatePrompt),
                             expanded: updateBannerExpanded,
                             onToggle: { UpdateBannerMemory.shared.disclosure = !updateBannerExpanded })
                // 펼친 띠를 그렸다 — 팝오버가 닫힐 때 이 버전을 '봤다'로 적는다(버전이 바뀌면 다시 — `.task(id:)`). 스냅샷은 적지 않는다.
                .task(id: updateBannerVersionText) {
                    guard previewUpdateBannerExpanded == nil, updateCheck != nil else { return }
                    UpdateBannerMemory.shared.notePresented(version: updateBannerVersionText)
                }
            }
            #endif
            // 같은 슬롯의 서버 공지 카드(v0.3.40). 업데이트 배너와 **같은 자리, 같은 "한 번에 하나" 예산**이라 둘이 함께 서는 일은
            // 구조적으로 없다(topBanner 가 하나만 고른다). 닫기는 스토어 한 줄 — 닫히면 이 if 가 거짓이 되어 자리가 즉시 접힌다.
            if topBanner == .appNotice, let notice = store.appNotice {
                AppNoticeCard(notice: notice, onDismiss: { store.dismissAppNotice() })
            }
            // 받은 오목 대결 신청은 **여기(최상단)가 아니다** — v0.3.30 부터 헤더 카드 바로 아래다(`gomokuInviteBanner`).
            // 무소속 화면에는 헤더 카드가 없어 그 화면 맨 위에 선다. 배너가 하나뿐이라는 예산(topBanner)은 그대로다.
            // 그 아래: 지난주 회고 안내 배너(주당 1회, 월요일 첫 팝오버). [보기]로 개인 기록 패널을 열고,
            // X 로 닫으면 이번 주는 다시 뜨지 않는다(markRetroBannerSeen 이 주 키를 기록).
            if topBanner == .retro {
                InlineActionBanner(
                    icon: "calendar.badge.clock",
                    title: "지난주 근무 기록이 준비됐어요",
                    actionTitle: "보기",
                    tint: CheckTheme.accent,
                    // 토글이 아니라 '열기'다 — 이미 개인 기록을 보고 있는데 [보기]가 패널을 닫아 버리면 안 된다.
                    action: { store.openInsightsPanel() },
                    onDismiss: { store.markRetroBannerSeen() }
                )
                // 실제로 그려진 순간 이번 주 몫을 소비한다 — 판정 시점이 아니라 표시 시점이라, 더 급한 배너에
                // 밀려 뜨지도 못한 팝오버에서는 소비되지 않는다. 이걸로 회고 배너가 팝오버를 열 때마다 되살아나
                // 새 버전 안내 배너를 그 주 내내 가리던 문제가 사라진다.
                .onAppear { store.markRetroBannerDisplayed() }
            }
            // 그 아래: 내 제보에 답장이 왔다는 안내(v0.3.14). 회고 배너를 그대로 베낀 모양이다 —
            // 사용자가 "지난주 근무기록 알림으로 보여주는것처럼"이라고 지목한 기준이 이것이다.
            //
            // 회고와 달리 **그려졌다는 이유로 소비하지 않는다**(markRetroBannerDisplayed 같은 onAppear 가 없다).
            // 회고는 '이번 주 한 번 하는 안내'라 표시로 몫을 쓰지만, 답장은 본인이 읽어야 끝나는 일이다 —
            // 스쳐 지나간 팝오버 한 번으로 없던 일이 되면 이 기능의 목적 자체가 사라진다.
            if topBanner == .feedbackReply {
                InlineActionBanner(
                    icon: "bubble.left.and.bubble.right.fill",
                    title: "제보에 답장이 왔어요",
                    actionTitle: "보기",
                    tint: CheckTheme.accent,
                    // 토글이 아니라 '열기'다 — 이미 제보 화면을 보고 있는데 [보기]가 패널을 닫아 버리면
                    // 배너가 약속한 동작과 정반대가 된다(회고 [보기]가 openInsightsPanel 을 쓰는 것과 같은 근거).
                    action: { store.openFeedbackPanel() },
                    onDismiss: { store.markFeedbackReplyBannerSeen() }
                )
            }
            // 선물 '다시 열기' 카드(v0.3.66 생일 · v0.3.74 술 한잔). 받는 창을 받지 않고 닫았으면 **받을 때까지** 여기 남는다 — 그래서 닫기(X)가 없다.
            // [고르기] · [받기]는 받는 창을 다시 띄운다(창 먼저, 팝오버 나중 — `openCakeGiftWindow`). 글자 · 기호는 열린 선물의 종류에서
            // (`cakeGiftCardCopy` — `CakeGiftText` · `DrinkGiftText`).
            if topBanner == .cakeGift {
                InlineActionBanner(
                    icon: (store.cakeGiftOffer?.kind ?? .birthday).reopenSymbolName,
                    title: store.cakeGiftCardCopy.reopenTitle,
                    actionTitle: store.cakeGiftCardCopy.reopenButton,
                    tint: CheckTheme.accent,
                    action: { store.openCakeGiftWindow() }
                )
            }
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        if store.isSignedIn {
            if store.isTeamless {
                // 로그인은 됐지만 소속 팀이 없다 — 메인 대신 팀 코드 입력/새 팀 만들기 패널을 보여 준다.
                VStack(spacing: 10) {
                    // 무소속이어도 오목 신청은 온다(앱 사용자 전체가 상대다). 헤더 카드가 없는 화면이라 맨 위에 선다.
                    gomokuInviteBanner
                    chessInviteBanner
                    tetrisInviteBanner
                    rummyInviteBanner
                    reversiInviteBanner
                    mahjongInviteBanner
                    mahjongAwayBanner
                    // 셋째 판 — 판 계속 · 방 열어 둠 한 줄 띠(무소속이어도 1:1 은 된다 · 같은 "한 번에 하나" 예산).
                    duelOngoingBanner
                    roomOpenBanner
                    crossyDuelInviteBanner
                    alkkagiInviteBanner
                    yutInviteBanner
                    tugInviteBanner
                    hillDuelInviteBanner
                    bumpSoccerInviteBanner
                    tankDuelInviteBanner
                    TeamlessPanel(store: store)
                    FooterBar(store: store)
                }
            } else {
                // 헤더 카드·팀 카드(헤더/게이지)·푸터는 콘텐츠 natural 높이. 팀 멤버 리스트만 팀원 수에 비례해 자라고,
                // maxVisibleRows를 넘으면 그 높이로 고정 후 스크롤한다. 팀별 현황 페이지도 같은 자리에서 동일 패턴.
                VStack(spacing: 10) {
                    // 12시간 확인 배너는 헤더 카드 **위쪽 형제**다. 예전엔 카드 overlay 라 '근무 종료' 버튼을 통째로
                    // 가려 배너가 뜬 동안 퇴근을 못 했다. 카드 높이 변화(창 튐)는 감수한다 — 배너는 드물게 뜬다.
                    if topBanner == .longSession {
                        LongSessionBanner(
                            onConfirm: { store.confirmStillWorking() },
                            onStopNow: { store.stop() }
                        )
                    }
                    HeaderCard(
                        store: store,
                        previewGoalEditing: previewGoalEditing
                    )
                    // 받은 오목 신청(v0.3.30 자리 이동 — 머리 카드 바로 아래). 근무 밖에도 신청이 오고(서버가 근무 조건을 지웠다)
                    // 그때는 캐릭터 말풍선이 없어서, 팝오버를 연 사람이 가장 먼저 읽는 줄(내 상태) 바로 밑이 알릴 자리다.
                    // 근무 중이어도 같은 배너다(캐릭터 말풍선과 겹쳐도 된다 — 신청은 60초짜리라 두 번 말하는 편이 낫다).
                    gomokuInviteBanner
                    // 받은 체스 신청도 **같은 자리**에 선다(v0.3.44). 체스 폴링은 창이 보일 때만 돌고 창을 여는 길은
                    // 미니게임 머리글 하나뿐이라, 팝오버를 연 사람에게는 이 배너가 신청을 보는 유일한 자리다.
                    chessInviteBanner
                    // 받은 테트리스 신청도 **같은 자리**(v0.3.60 — 체스와 같은 사정).
                    tetrisInviteBanner
                    // 받은 아잉 큐브 초대도 **같은 자리**(v0.3.69 — 테트리스와 같은 사정).
                    rummyInviteBanner
                    // 받은 아잉 뒤집기 신청도 **같은 자리**(체스와 같은 사정 — 창을 여는 길이 미니게임 창 사이드바 하나뿐이다).
                    reversiInviteBanner
                    // 받은 아잉 마작 초대 · 자리 비움도 **같은 자리**(큐브와 같은 사정 — 창을 여는 길이 사이드바·이 배너뿐이다).
                    mahjongInviteBanner
                    mahjongAwayBanner
                    // 셋째 판 — 판 계속 · 방 열어 둠 한 줄 띠도 **같은 자리**(마작 자리 비움 띠 자리 · 인계 top-banners #3 · #4).
                    duelOngoingBanner
                    roomOpenBanner
                    // 받은 1:1 길건너 신청도 **같은 자리**(테트리스와 같은 사정 — 창을 여는 길이 미니게임 창 사이드바 하나뿐이다).
                    crossyDuelInviteBanner
                    alkkagiInviteBanner
                    // 받은 아잉 윷놀이 초대도 **같은 자리**(마작과 같은 사정 — 창을 여는 길이 사이드바 · 이 배너 · 말풍선뿐이다).
                    yutInviteBanner
                    // 받은 아잉 줄다리기 신청도 **같은 자리**(길건너와 같은 사정 — 창을 여는 길이 사이드바 · 이 배너 · 말풍선뿐이다).
                    tugInviteBanner
                    // 받은 언덕 드라이브 1:1 신청도 **같은 자리**(알까기와 같은 사정 — 창을 여는 길이 사이드바 · 이 배너 · 말풍선뿐이다).
                    hillDuelInviteBanner
                    // 받은 박치기 축구 1:1 신청도 **같은 자리**(창을 여는 길이 사이드바 · 이 배너 · 말풍선뿐이다).
                    bumpSoccerInviteBanner
                    tankDuelInviteBanner
                    // v0.2.47 — 자리 비움 [되돌리기] 배너는 없앴다. 최근 30분 안에 자동 마감된 내 세션은
                    // 사용자가 버튼을 누를 필요 없이 복귀가 감지되는 순간 스스로 재개된다
                    // (WorkTimerStore.canResumeRecentlyClosedSession → CheckOverlayController.nudgeAutoStart).
                    // 토큰 소모량 행은 내 근무 박스와 팀원 현황 사이(사용자 지정 위치). 탭하면 순위 페이지.
                    // 하위 패널이 열려 있으면 감춘다 — 그 자리는 패널이 쓰고, 창 높이 상한도 그만큼 여유가 생긴다.
                    if showsTokenUsageRow {
                        // 맥 셋째 판(decl-02): 토큰 줄이 AI 카드 맨 위 줄로 들어가 **한 장**이 된다(아래 리밋 칸과 같은 판).
                        // serverRow·userID 를 **여기서 넘기는 것이 짝 게이트의 나머지 반쪽**이다. 이 두 인자가 빠지면
                        // 스토어·규칙·테스트가 전부 초록인 채 화면만 옛 숫자를 그린다(이 저장소의 회귀 지점).
                        // 리밋 시계는 **값이 아니라 클로저**(`leagueClockNow`) — 아래 옛 자리 주석 그대로다.
                        HomeAICard(
                            tokenRow: CheckTokenUsageRow(store: store.tokenUsage, account: store.codexAccount,
                                                         serverRow: store.myTokenRow, userID: store.session?.userID,
                                                         onOpenBoard: { store.toggleTokenBoard() }, embedded: true),
                            limits: showsAILimitRow ? store.aiLimits : nil,
                            clock: { store.leagueClockNow }
                        )
                    }
                    // AI 구독 리밋 카드(v0.3.45 → v0.3.46 카드로 자람)는 맥 셋째 판(decl-02)에서 위 `HomeAICard` 안으로 들어갔다 —
                    // 토큰 줄 **바로 아래** 같은 판이다. 별도 창은 없다(사용자 지시 2026-10-07: "메인 화면 자체에 다 뜨게끔.
                    // 세로로 길어지더라도. 다만 너무 길어지진 않게"). 시계는 **값이 아니라 클로저**이고 `menuClockNow` 가 아니라
                    // `leagueClockNow` 다(닫혀도 마지막 실제 시각 — 나이 캡션이 '방금'으로 거짓말하지 않게).
                    if store.isCakeGiftScreenShowing {
                        // 0.4.9(#d_VC9qFiwXjafs): 선물 받는 화면은 연 화면 자리에 선다 — ‹ · [닫기] · [지금 입기] 는 그 화면으로.
                        CheckCakeGiftPopoverScreen(store: store)
                    } else if store.isMessagePanelVisible {
                        // 1:1 대화 패널(v0.2.50). **디스패치 맨 앞이다** — 가장 좁은 화면이라(한 사람짜리)
                        // 다른 패널과 겹칠 조합이 생기면 언제나 이쪽이 이겨야 사용자가 방금 연 대화가 안 사라진다.
                        // store 를 통째로 내려보내는 이유는 TeamPanel 과 같다: 초안 바인딩이 필요하고,
                        // 이 패널은 displayNow 를 읽지 않으므로 매초 무효화 경로가 생기지 않는다.
                        CheckMessageView(
                            store: store,
                            rendersPlainTextEditor: previewPlainTextEditors,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            extraChromeHeight: listExtraChromeHeight,
                            // [뒤로] 전용 — 사람 프로필 카드를 거쳐 온 대화면 카드를 연 그룹 설정 · 대화방으로 돌아간다(2026-12-05 인계 4-1).
                            // 다른 길(레일 · 다른 패널 · 차단)은 지금처럼 `closeMessagePanel()` 을 부른다.
                            onBack: { store.backFromMessagePanel() }
                        )
                    } else if store.isFeedbackPanelVisible {
                        // 제보 패널(v0.2.50 — 별도 창에서 내려왔다). 탭 둘(보내기/받은 제보)은 그대로이고
                        // **[새로고침]은 없다**(사용자 지시 3). 목록을 받는 자리는 스토어 진입점 주석에 있다.
                        CheckFeedbackView(
                            store: store,
                            rendersPlainTextEditor: previewPlainTextEditors,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            extraChromeHeight: listExtraChromeHeight,
                            onBack: { store.closeFeedbackPanel() }
                        )
                        // 답장 판이 이 화면 안에 있으므로, 여기까지 온 사람은 답장을 본 것으로 친다(v0.3.14).
                        // 레일 [제보]로 들어오든 배너 [보기]로 들어오든 문은 이 자리 하나라 여기 걸어 둔다
                        // (`openFeedbackPanel`/`toggleFeedbackPanel` 은 이 트랙의 소유가 아니다).
                        // 조회가 아직 안 끝나 아는 답장 시각이 없으면 기록하지 않는다 — 그 경우는 조회가
                        // 돌아올 때 `evaluateFeedbackReplyBanner` 의 '패널이 떠 있음' 갈래가 받아 준다.
                        .onAppear { store.markFeedbackReplyBannerSeen() }
                    } else if store.isLeaderboardVisible {
                        // 표시 재료는 코어가 한 번에 낸다(표시 목록 · 원본 팀 수 · 내 팀이 그 주에 있었는지).
                        // 뷰에서 다시 세면 맥과 폰이 갈린다 — 판정은 CheckCore 에 한 벌만 둔다.
                        let leagueDisplay = store.leaderboard.leagueDisplay(myTeamID: store.currentTeamID)
                        LeaderboardPanel(
                            // 원본 leaderboard 는 스토어에 보존하고, 표시 시점에 0시간 타팀만 숨긴다(내 팀은 0이어도 유지).
                            entries: leagueDisplay.entries,
                            myTeamID: store.currentTeamID,
                            myGroupIDs: store.leagueMyGroupIDs,
                            fallbackStatus: store.syncMessage,
                            unfilteredCount: leagueDisplay.unfilteredCount,
                            // 뒤로도 토글과 같은 닫기 경로를 타야 보던 주가 남지 않는다(다음에 열면 늘 이번 주).
                            onBack: { store.closeLeaderboard() },
                            weekKey: store.leagueWeekKey,
                            // 화살표 활성 여부는 **패널이 스스로** 주 키 + 자기 '지금'(아래 now 클로저)으로 구한다.
                            // 여기서 미리 계산해 값으로 넘기면 팝오버 **루트**가 초 단위 시계를 읽게 되고,
                            // 그 한 줄이 매초 팝오버 전체 서브트리를 무효화한다. 잎이 읽으면 무효화도 잎에서 멈춘다.
                            showsWeekNavigation: store.leagueWeekOffsetSupported,
                            onStepWeek: { store.stepLeagueWeek(by: $0) },
                            myTeamMissing: leagueDisplay.myTeamMissing,
                            isLoading: store.leagueLoading,
                            hasFailed: store.leagueFailed,
                            // 실패는 '진행중'과 다른 문구 + [다시 시도] 로 갈라 준다(토큰 순위판과 같은 자리).
                            // 과거 주는 30초 주기 갱신이 안 도므로 이 버튼이 유일한 재시도 경로다.
                            onRetry: { store.loadLeaderboard() },
                            // 머리글·화살표·행이 **같은 '지금'** 으로 과거를 판정하게 한다. **값이 아니라 클로저**로
                            // 넘긴다: 여기서 값으로 읽으면 루트가 초 단위 값을 관찰 등록해 매초 팝오버 전체가
                            // 무효화된다(콕찌르기 패널의 `clock:` 과 같은 관용구).
                            //
                            // 다만 시계는 `menuClockNow` 가 **아니라** `leagueClockNow` 다. 닫힌 동안 `menuClockNow`
                            // 는 distantPast 라, 주 판정에 주면 clamp(0...6) 이 모든 과거 주를 '이번 주'로 접는다
                            // (6주 전 표가 전 팀 "0명 근무중"). 쿨타임·연결 경고와 달리 주 판정에는 안전한 극단이
                            // 없다 — 자세한 근거는 `leagueClockNow` 주석.
                            now: { store.leagueClockNow },
                            extraChromeHeight: listExtraChromeHeight,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            groupWording: store.showsGroupScreens,
                            offersNameReport: { store.offersGroupNameReport(teamID: $0) },
                            onReportName: { store.sendGroupReport(.groupName(teamID: $0), reason: $1) },
                            offersPhotoReport: { store.offersGroupPhotoReport(teamID: $0, photoPath: $1) },
                            onReportPhoto: { store.sendGroupReport(.groupPhoto(teamID: $0), reason: $1) }
                        )
                    } else if store.isTokenBoardVisible {
                        // AI 토큰 순위 페이지(앱 사용자 전체 공개). 리그와 같은 뼈대(뒤로 + 제목 + 고정 행높이 리스트/스크롤).
                        // 제목 좌우 ‹ › 로 과거 달을 볼 수 있다(미래 불가). 공개/비공개 **전환**은 설정 창이 가져갔고,
                        // 여기 남는 것은 그 결과(내 행의 "비공개" 칩)뿐이다 — isMyUsagePublic 은 계속 넘긴다.
                        TokenBoardPanel(
                            entries: store.tokenBoard,
                            myUserID: store.session?.userID,
                            hasLoaded: store.tokenBoardLoaded,
                            isLoading: store.tokenBoardLoading,
                            // 실패는 '진행중'과 다른 문구 + [다시 시도] 로 갈라 준다 — 본문 자리에 동기화 문구 금지.
                            hasFailed: store.tokenBoardFailed,
                            onRetry: { store.loadTokenBoard() },
                            fallbackStatus: store.syncMessage,
                            month: store.tokenBoardMonth,
                            canStepForward: TokenBoardMonthNavigator.canStepForward(from: store.tokenBoardMonth),
                            onStepMonth: { store.stepTokenBoardMonth(by: $0) },
                            isMyUsagePublic: store.tokenUsagePublic,
                            // 뒤로도 토글과 같은 닫기 경로를 타야 보던 과거 달이 남지 않는다(다음에 열면 늘 이번 달).
                            onBack: { store.closeTokenBoard() },
                            // 범위 줄(그룹 개편 RK-01)이 서면 그 높이만큼 행수를 줄인다(창 700pt 상한).
                            extraChromeHeight: listExtraChromeHeight + (store.showsRankScopePicker ? RankScopeLayout.rowChrome : 0),
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            rankScope: store.showsRankScopePicker ? RankScopeHeader(store: store, board: .token) : nil
                        )
                    } else if store.isPokePanelVisible {
                        // 콕찌르기 페이지(앱 사용자 전체 목록). 리그/토큰 보드와 같은 뼈대. store 값을 값+클로저로만 넘겨
                        // PokePanel 을 렌더 테스트 친화적으로 유지한다.
                        //
                        // ★ 초 단위 시계(displayNow)는 **여기서 값으로 읽지 않는다.** 아래 네 클로저(clock/cooldownRemaining/
                        //   isPokeDisconnected)가 store.menuClockNow 를 읽는데, 그 읽기는 클로저를
                        //   **부르는 뷰**의 body 에 관찰 등록된다 — 패널은 그것들을 MenuClockLeaf 안에서만 부르므로 매초
                        //   다시 그리는 것은 쿨타임 버튼·작성기 카운트다운·수신 시각·안내줄뿐이다.
                        //   v0.2.37 까지는 `now: store.displayNow` 한 줄과 행마다 값으로 푼 쿨타임 클로저가 팝오버 루트를
                        //   매초 무효화해, 찔림 패널을 마지막으로 보고 닫은 뒤 유휴 CPU 가 2.9%→4.5% 로 올랐다
                        //   (V0238MenuTests 가 루트·패널의 displayNow 무관찰을 못 박는다).
                        PokePanel(
                            // 차단해 걷어낸 사람은 목록에서 **곧바로** 빠진다(v0.3.34 — 서버 응답을 기다리지 않는다).
                            // 목록 원본은 서버가 답한 그대로라, 차단이 실패하면 숨김만 풀려 그대로 돌아온다.
                            entries: store.visiblePokeDirectory,
                            isMyselfWorking: store.snapshot.isWorking,
                            hasLoaded: store.pokeDirectoryLoaded,
                            fallbackStatus: store.syncMessage,
                            // 차단·신고 결과 한 줄(되돌림 실패 · 신고 접수)이 찌르기 결과보다 앞이다 — 방금 한 일의 답이다.
                            notice: store.blockReportNotice(on: .message)?.text ?? store.pokeNotice,
                            clock: { store.menuClockNow },
                            cooldownRemaining: { store.pokeCooldownRemaining(for: $0, now: store.menuClockNow) },
                            onPoke: { store.sendPoke(to: $0) },
                            onUltra: { store.sendUltraPoke(to: $0) },
                            // 울트라 **잔량**(재화). nil = 아직 모름 → 배지는 자리를 지킨 채 숫자만 비운다.
                            // 표시 전용이다 — 3초 홀드는 이 값과 무관하게 발사되고 판정은 서버가 한다.
                            ultraBalance: store.ultraBalance,
                            // 무제한(관리자)이면 배지가 숫자 대신 ∞ 를 그린다. **서버가 말해 준 사실**이고
                            // 클라는 role 을 보지 않는다 — 스토어가 응답의 깃발을 그대로 나른다.
                            ultraUnlimited: store.ultraUnlimited,
                            // 배지 탭 → 울트라 화면. **콕찌르기를 '봤다'로 소비하지 않는다**(openUltraPanel 주석).
                            onOpenUltraPanel: { store.openUltraPanel(from: .poke) },
                            // 울트라 0개 '상점에서 사기 ›'(셋째 판 4-2-2) — 상점 [소모품]으로.
                            onOpenShopForUltra: { store.openShopForUltraFromPoke() },
                            // 수신 연결이 죽었다는 사실은 안내줄 최우선 가지다. 판정은 순수 함수 한 곳뿐이고
                            // 출시 기본값 .idle(.disabled) 에서는 언제나 false 다. 판정이 시계를 읽으므로(재연결 유예)
                            // 값이 아니라 클로저로 넘긴다 — 안내줄 잎이 부른다.
                            isPokeDisconnected: {
                                PokeConnectionNotice.shouldWarn(state: store.realtimeState, now: store.menuClockNow)
                            },
                            isFocusMode: store.focusMode,
                            // 집중 모드 2단(v0.3.0) — 누를 때마다 끔 → 3시간 → 계속 → 끔. 1단 남은 시간은 초침을 읽으므로
                            // 값이 아니라 클로저로 넘기고 버튼 속 MenuClockLeaf 만 부른다(패널 body 가 초당 재평가로 돌지 않게).
                            onToggleFocusMode: { store.cycleFocusStage() },
                            focusStage: { store.focusStageFace(now: store.menuClockNow) },
                            // 메시지 — 찌르기와 같은 표·같은 폴링으로 **받지만**, 보내는 곳은 1:1 대화 패널 하나다.
                            // 여기 있던 `onSendMessage`/`messageCooldownRemaining` 은 통째로 사라졌다:
                            // 쿨타임이 폐지돼 셀 것이 없고, 인라인 작성기는 이력을 두 곳으로 갈랐다.
                            // v0.2.50 부터 그 문이 **창이 아니라 이 팝오버 안의 화면**이다(사용자 지시 1).
                            onOpenMessages: { store.openMessagePanel(peer: $0) },
                            // 얼굴 · 이름 → 사람 프로필 카드(2026-12-05). 콕 목록 위에 카드가 서고 [뒤로]는 다시 이 목록이다.
                            onOpenProfile: { entry in
                                store.openPersonProfile(
                                    userID: entry.userID, at: .screen(.poke),
                                    seed: PersonProfileSeed(name: entry.name, avatarURL: entry.avatarURL)
                                )
                            },
                            // 안 읽은 것이 있는 상대들. 말풍선 버튼에 점 하나로 붙는다 — 왼쪽 대화 목록이
                            // 사라지면서(v0.2.50) 안 읽음을 말할 자리가 여기밖에 안 남았다.
                            // 시계를 읽지 않는 값이라(도장 비교는 스토어가 끝낸다) 잎으로 가둘 이유가 없다.
                            unreadMessagePeerIDs: store.unreadMessagePeerIDs,
                            // 안 본 찌르기가 있는 상대들(v0.3.65 — 사용자 결정 "찌르기도 친다"). 목록 순서와 행의 점이 메시지와 **합쳐** 읽는다.
                            // 메뉴바 빨간 점은 이 값을 읽지 않는다(메시지만 — `hasUnreadMessages`).
                            unreadPokePeerIDs: store.unreadPokePeerIDs,
                            // [모두 읽음] — 이력을 한 번 새로 받고 안 읽은 대화마다 읽음 경계를 올린다(`markAllConversationsRead`).
                            // 대화방 몫(12-01)도 함께 — 안 읽은 글이 있는 방마다 읽음 커서를 마지막 글까지.
                            onMarkAllRead: {
                                store.markAllConversationsRead()
                                store.markAllGroupChatRoomsRead()
                            },
                            messageNotice: store.messageNotice,
                            onBack: { store.togglePokePanel() },
                            extraChromeHeight: listExtraChromeHeight,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            plainTextEditors: previewPlainTextEditors,
                            // 거르기 칸 '전체 · 근무중 · 자리비움'(2026-11-18). 검색어와 달리 **스토어에** 남는다 — 패널을 닫았다 열어도
                            // 고른 칸 그대로고, 로그아웃하면 전체로 돌아간다. 화면에서 빼기만 하므로 조회 · 폴링은 그대로다.
                            presenceFilter: store.pokePresenceFilter,
                            onSelectPresenceFilter: { store.selectPokePresenceFilter($0) },
                            // 이름 찾기 칸의 처음 글자. 앱은 늘 빈 칸으로 연다(패널을 닫으면 검색어도 사라진다).
                            groupRooms: store.groupChatRoomRows,
                            onOpenGroupRoom: { teamID in Task { @MainActor in await store.openGroupChatFromPoke(teamID: teamID) } },
                            groupRoomsCollapsed: store.pokeGroupRoomsCollapsed,
                            onToggleGroupRoomsCollapsed: { store.togglePokeGroupRoomsCollapsed() },
                            groupScope: store.pokeGroupScope,
                            groupScopeMembers: store.pokeGroupScopeMemberIDs,
                            onClearGroupScope: { store.clearPokeGroupScope() },
                            searchDraft: previewPokeSearchQuery ?? ""
                        )
                    } else if store.isUltraPanelVisible {
                        // 울트라 화면 — **보유 수량만**(v0.3.56). 리그/토큰/찌르기/내 기록과 **같은 뼈대**다.
                        // 미션 줄 · 이번 주 근무 줄 · 안내줄은 미션 화면(아래 가지)으로 옮겼다(사장님 지시 2026-10-16).
                        // 목록이 없어 높이가 고정이라 창 높이 예산(extraChromeHeight)·스크롤/클립 인자가 필요 없다.
                        UltraPanel(
                            balance: store.ultraBalance,
                            isUnlimited: store.ultraUnlimited,
                            hasFailed: store.ultraBalanceFailed,
                            onRetry: { store.syncUltraWallet(reason: .panelOpen) },
                            onBack: { store.closeUltraPanel() }
                        )
                    } else if store.isMissionPanelVisible {
                        // 미션 화면(v0.3.56 — 레일 [미션]). 근무 3시간마다 · 이번 주 근무 · 방금 받은 안내.
                        // 목록 패널이라 다른 목록과 **같은 창 높이 예산**을 받는다(배너 · 목표 편집이 얹히면 줄이 스크롤로 밀린다).
                        MissionPanel(
                            missions: store.missions,
                            // 크리스마스 이벤트 묶음(맨 위 — 응답의 `event_missions`, 기간 밖 · 옛 서버면 []).
                            eventMissions: store.eventMissionRows,
                            // 일일 미션 6줄(v0.3.64 — 응답의 `daily`, 하루가 끝났으면 새 날의 모양). nil 이면 6줄만 감춘다(3시간 줄은 남는다).
                            dailyMissions: store.dailyMissionRows,
                            weeklyWork: store.weeklyWork,
                            hasLoaded: store.missionsLoaded,
                            hasFailed: store.ultraBalanceFailed,
                            // 셋째 판 4-4-5 4번: 저절로 받는 '3시간 채웠어요 — 루비 +3' 줄은 그리지 않는다(위 루비 숫자만 오른다).
                            notice: store.missionPanelNotice,
                            // 도전 미션 절(v0.3.58). 고르는 자리는 `AchievementSectionState.make` 하나다 — 서버에 기능이 없으면 `.hidden`.
                            achievementSection: AchievementSectionState.make(status: store.achievements,
                                                                             unavailable: store.achievementsUnavailable,
                                                                             failed: store.achievementsFailed),
                            // 제목 행의 루비 잔량 — [받기]를 누르면 여기 숫자가 올라간다(v0.3.58).
                            rubyBalance: store.rubyBalance,
                            // 받기 동작 · 떠 있음 · 연출(v0.3.58 — 사장님 2026-10-19 "달성하면 받는 버튼이 생기고 그거 누르면 받아지게끔").
                            claim: MissionClaimContext(
                                claimAchievement: { store.claimAchievement(key: $0) },
                                claimWeekly: { store.claimWeeklyWork() },
                                inFlightKeys: store.achievementClaimsInFlight,
                                weeklyInFlight: store.weeklyClaimInFlight,
                                bursts: store.missionClaimBursts,
                                // 실패는 그 줄 안에서 말한다(안내줄로 절을 밀지 않는다 — 검토 지적 2026-10-19).
                                failedKeys: store.achievementClaimFailedKeys,
                                weeklyFailed: store.weeklyClaimFailed,
                                // 일일 미션 받기(v0.3.64 — `daily_mission_claim`). 떠 있음 · 실패는 누적과 따로 센다.
                                claimDaily: { store.claimDailyMission(key: $0) },
                                dailyInFlightKeys: store.dailyMissionClaimsInFlight,
                                dailyFailedKeys: store.dailyMissionClaimFailedKeys,
                                // 캐릭터 보상 미션 받기(v0.3.81 — 개발에 찌든 아잉이 · `achievement_character_claim`).
                                claimCharacter: { store.claimCharacterMission(key: $0) },
                                // 묶음 머리 [모두 받기](제보 11-17) — 키 없는 받기 = 그 묶음의 받을 것 전부(누적은 루비 미션만).
                                claimAllAchievements: { store.claimAchievement(key: nil) },
                                claimAllDaily: { store.claimDailyMission(key: nil) },
                                // 이벤트 미션 받기(크리스마스 근무 미션 → 순록 아잉이 · `event_mission_claim`). 떠 있음 · 실패 안내는 따로 센다.
                                claimEvent: { store.claimEventMission(key: $0) },
                                eventInFlightKeys: store.eventMissionClaimsInFlight,
                                eventFailures: store.eventMissionClaimFailures,
                                // 셋째 판 4-4-5 1 · 2번: 아직 안 한 줄의 › — 그 미션을 하는 곳으로.
                                openDestination: { store.openMissionDestination($0) },
                                switchedOffGames: store.gameSwitches.off,
                                // 산타 보스전(12-21) — '크리스마스 이벤트' 묶음 맨 위 줄 · [도전] → 게임 창.
                                santaBoss: store.santaBossRow,
                                playSantaBoss: { store.openSantaBoss() }
                            ),
                            // 미션 화면이 떠 있으니 이 sync 가 도전 미션도 다시 묻는다(`achievementsReason(forWallet:)`).
                            onRetry: { store.syncUltraWallet(reason: .panelOpen) },
                            extraChromeHeight: listExtraChromeHeight,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            showsFullContentForPreview: previewFullMissionList,
                            onBack: { store.closeMissionPanel() }
                        )
                    } else if store.isInsightsPanelVisible {
                        // 개인 기록 페이지(지난주 회고 + 근무 리듬 히트맵). 내 데이터만 쓰고, 계산은 전부
                        // CheckWorkInsights 순수 함수가 끝낸 뒤라 이 패널은 값만 그린다(렌더 테스트 친화적).
                        InsightsPanel(
                            heatmap: store.heatmap,
                            retro: store.retro,
                            dailyGrid: store.dailyGrid,
                            tokenDailyGrid: store.tokenDailyGrid,
                            // 주별 근무 리듬(2026-11-06): 이번 주는 진행 중 근무(startedAt)를 1분마다 얹어 실시간으로 찬다.
                            rhythmWeeks: store.rhythmWeeks,
                            rhythmOffset: store.rhythmWeekOffset,
                            liveStart: store.startedAt,
                            onRhythmOffset: { store.setRhythmWeekOffset($0) },
                            // 수집 거부면 섹션을 아예 뺀다(서버에 행이 없고 앞으로도 안 쌓인다 — 빈 잔디는 거짓말이다).
                            showsTokenGrid: store.tokenUsageCollect,
                            hasLoaded: store.insightsLoaded,
                            // 실패는 '진행중'과 다른 문구 + [다시 시도] 로 갈라 준다(패널 안에서 재시도 가능).
                            hasFailed: store.insightsFailed,
                            onRetry: { store.loadInsights() },
                            // 행 기반이 아니라 줄일 행이 없는 패널이라, 같은 예산을 받아 본문 높이를 잘라 스크롤로 넘긴다.
                            extraChromeHeight: listExtraChromeHeight,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            onBack: { store.toggleInsightsPanel() }
                        )
                    } else if store.isShopPanelVisible {
                        if store.isGachaScreenShowing {
                            // 0.4.9(#d_VC9qFiwXjafs): 뽑기 기계는 상점 안의 보기 — ‹ · [닫기] 는 상점 [뽑기] 탭(`CheckPopoverGiftScreens.swift`).
                            CheckGachaPopoverScreen(store: store, onBack: { store.closeGachaScreenInPopover() },
                                                    previewMachine: CheckGachaPopoverScreen.previewMachineForTests,
                                                    previewWearID: CheckGachaPopoverScreen.previewWearIDForTests)
                        } else if store.isMegaphoneScreenShowing {
                            // 확성기 쓰기(셋째 판 2026-12-12)는 상점 **안의 보기**다 — 문은 상점 [소모품]의 확성기 카드, ‹ 는 상점.
                            // 하위 패널 깃발이 아니라서 토큰 행 게이트는 상점 깃발이 이미 센다. 지난 확성기 페이지는 맥에서 뺐다
                            // (대표 5번 · 결재 #d_UMZl7FceLmbN — 신고 · 차단은 받는 배너 ···).
                            CheckMegaphonePanel(store: store, onBack: { store.closeMegaphoneScreen() })
                        } else if store.isRubyLedgerShowing {
                            // 루비 내역(0.4.4)도 상점 **안의 보기**다 — 문은 상점 머리의 '내역 ›', [뒤로]는 상점 첫 화면.
                            CheckRubyLedgerPanel(
                                store: store,
                                clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                                extraChromeHeight: listExtraChromeHeight,
                                onBack: { store.closeRubyLedger() }
                            )
                        } else {
                            // 상점(v0.3.17). 셋째 판(4-1-2 5번): 캐릭터 고르기에서 열었으면 [뒤로]가 고르기로 돌아간다(`backFromShopPanel`).
                            CheckShopPanel(
                                store: store,
                                extraChromeHeight: listExtraChromeHeight,
                                clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                                onBack: { store.backFromShopPanel() }
                            )
                        }
                    } else if store.isCharacterPanelVisible {
                        // 캐릭터 선택(v0.3.15). 들어오는 문은 헤더 카드의 마스코트 하나뿐이라 [뒤로]가
                        // 돌아갈 곳은 언제나 홈(팀 목록)이다 — origin 을 물을 이유가 없다(제보와 같은 규약).
                        //
                        // **값만 받는다.** 카탈로그는 번들 한 번 훑고 캐시된 값이고 선택은 UserDefaults 라
                        // 스토어를 통째로 내려보낼 이유가 없다 — 이 패널은 displayNow 를 읽지 않으므로
                        // 매초 무효화 경로도 생기지 않는다.
                        CheckCharacterPanel(
                            catalog: CheckCharacter3DScene.catalog,
                            selection: CharacterSelection(
                                defaults: characterDefaults,
                                catalog: CheckCharacter3DScene.catalog
                            ),
                            extraChromeHeight: listExtraChromeHeight,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            onBack: { store.closeCharacterPanel() },
                            // 로컬 저장이 이기면 서버에도 민다. 이 한 줄이 없으면 고른 캐릭터가
                            // **남에게는 영원히 아잉**이다(울트라 찌르기가 서버 컬럼을 읽는다).
                            onChosen: { _ in store.pushSelectedCharacter(announcesFailure: true) },
                            // 소유 게이트(예방). 치료 쪽 짝은 서버의 not_owned 를 받아 로컬을 되돌리는
                            // `WorkTimerStore.pushCharacter` 다 — **둘 다 있어야** 한다.
                            isUnlocked: { store.isCharacterUnlocked($0) },
                            onLocked: { store.openShopForLockedCharacter($0) },
                            priceOf: { store.shopPrice(of: $0) },
                            // 얻을 길이 안 보이는 황금 · 무지개 아잉이(그 캐릭터를 안 내는 뽑기 · 뽑기 없는 서버)는 카드째 뺀다 — 폰 고르기와 같은 규칙(v0.3.54 · v0.3.59).
                            isListed: { store.isCharacterListed($0) },
                            // 셋째 판(4-1-2 3번): 머리 오른쪽 '상점 ›' — 상점 ‹ 는 이 화면으로 돌아온다.
                            onOpenShop: { store.openShop(origin: .characterPicker) }
                        )
                    } else if store.isGroupPanelVisible {
                        // 그룹 화면(그룹 개편 M4). 여는 문(`openGroupPanel`)이 그룹 화면 문(groups_ui)을 보므로 켜는 날 전엔 서지 않는다.
                        GroupPanel(
                            store: store,
                            extraChromeHeight: listExtraChromeHeight,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            // 콕 찌르기 목록에서 연 대화방이면 [뒤로]가 그 목록으로(12-01) — 아니면 지금처럼 홈.
                            onBack: { store.backFromGroupPanel() }
                        )
                        .environment(\.groupPlainFieldPreview, previewPlainTextEditors)
                    } else if let question = store.pendingAccountQuestion {
                        // 첫 로그인 한 번 묻기(그룹 개편 화면 2 — 별명 · 만 14세/약관 · AI 토큰 '모을까요'). 팀 카드 자리를 빌린다 —
                        // 근무 단추(위 헤더 카드)는 그대로다. 그룹 화면 문(groups_ui)이 닫혀 있으면 서지 않는다(legacy 그림 그대로).
                        AccountQuestionCard(store: store, question: question)
                    } else if store.showsPersonalHome {
                        // 그룹 없는 개인(GR-02 · DV-04): 팀 카드 자리에 개인 카드 — '그룹에 들면 함께 보여요' + 찾기/코드/만들기 입구.
                        // 근무 단추는 위 헤더 카드에 그대로 있다(막지 않는다).
                        PersonalHomeCard(store: store)
                    } else {
                        // 그룹 고르기는 팀 카드 첫 줄의 이름 ▾ 목록이다(12-01 — 칩 줄을 없앴다). 켜는 날 전엔 ▾ 가 없다(`showsGroupSwitcher`).
                        // store 를 통째로 내려보내 초단위(displayNow) 의존을 잎 뷰로 격리한다 — TeamPanel 본체는
                        // displayNow 를 읽지 않으므로 매초 재정렬/재계산이 사라진다.
                        TeamPanel(
                            store: store,
                            previewCodeRevealed: previewOwnerCodeRevealed,
                            extraChromeHeight: listExtraChromeHeight,
                            clipsOverflowInsteadOfScroll: previewClipsOverflowList,
                            previewGroupPickerOpen: previewGroupPickerOpen
                        )
                    }
                    // 푸터는 **본문 열 바닥에 선다**(v0.3.56). 레일이 [미션] 칸으로 여덟 칸이 되면서 레일만으로 432pt 라
                    // (`CheckMenuSideRail` '높이 계약'), 본문이 그보다 짧은 화면(1인 팀 · 울트라 · 미션 · 빈 순위판 …)에서는 레일이 창
                    // 높이를 정한다. 그때 남는 자리는 **위 본문 카드가 받는다**(`pagePanelStyle` — 바탕이 푸터 바로 위까지 닿는다).
                    // 그래서 푸터는 저절로 바닥에 서고 레일의 [설정](바닥 앵커)과 줄이 맞는다.
                    // 처음엔 푸터에 `maxHeight: .infinity` 를 걸어 바닥에 붙였는데, 그러면 남는 자리가 카드와 푸터 **사이**에 빈 띠로
                    // 남았다(검토 실측: 울트라 99pt · 미션 불러오는 중 115pt · 1인 홈 60pt). 여기 그 틀을 **다시 걸지 마라** — 본문 카드와
                    // 푸터가 남는 자리를 나눠 가져 빈 띠가 되살아난다(V0356HeightTests.shortScreensPinTheFooter 가 틈을 잰다).
                    // ⚠️ 레일이 높이를 정하는 화면에서는 이 VStack 이 자연 높이보다 큰 높이를 **나눠 준다** — 그때 세로로 줄 수 있는
                    //   뷰(`minimumScaleFactor` 글자)는 자기 자연 높이보다 작은 몫을 받아 글자가 줄어들 수 있다(헤더 연속 근무 칩이 실제로
                    //   72 → 59pt 로 줄었다). 이 열에 그런 글자를 새로 넣으면 `.fixedSize(horizontal: false, vertical: true)` 로 세로를
                    //   고정하라.
                    FooterBar(store: store)
                }
            }
        } else {
            // 로그인/가입 카드는 콘텐츠 natural 높이로만 그린다(세로 중앙정렬용 Spacer 제거 — 창을 짧게).
            LoginPanel(store: store, initialMode: initialAuthMode, previewWarning: previewASCIIWarning)
        }
    }
}

// MARK: - 오른쪽 세로 레일 (화면 이동 버튼 8개 — v0.3.56)

/// 팝오버 오른쪽에 세로로 서는 화면 이동 레일.
///
/// **왜 만들었나(2026-09-10 지적).** "기능이 너무 많아져서 버튼도 많은데 배치를 다시 해봐야 될 것 같아.
/// 특히 상단에 게임·지난기록·설정 버튼들 너무 작고 위치도 왜 저기 있는지 모르겠어." — 그 버튼들은 헤더
/// 목표 캡션 줄(caption2 10pt)에 지름 18pt 로 얹혀 있었다. 캡션 행은 원래 **넘침 자리**였고
/// (HeaderCaptionIconButton 주석의 "남는 곳이 이 캡션 행이고"), 넘침이 셋까지 쌓이자 "주간 목표 캡션"이라는
/// 그 줄의 뜻이 사라졌다. 화면 이동은 화면 이동끼리 한곳에 모으고, 맥락 버튼(목표 연필 · 참여코드 키)만
/// 자기 줄에 남긴다.
///
/// **왜 오른쪽인가.** 본문 폭(316)을 1pt 도 줄이지 않고 버튼을 키우는 유일한 길이다. 창은 위·오른쪽
/// 모서리가 고정이라(WindowTopAnchor) 폭이 늘면 왼쪽으로 자란다 — 레일을 달아도 팝오버 위치가 튀지 않는다.
///
/// **높이 계약.** 레일 총 높이 = 8×45 + 8×6 = 408pt(바깥 padding 포함 **432pt**). 간격이 칸 수와 같은 8개인 이유는
/// [설정] 앞의 `Spacer` 도 VStack 의 자식이라 간격 하나를 더 먹기 때문이다(`contentHeight` 주석). 메인 화면 본문이 이보다
/// 짧으면 **레일이 창 높이를 결정한다**(HStack 은 큰 쪽을 따른다).
///
/// ⚠️ **v0.3.56 부터 레일이 창 높이를 정하는 화면이 있다** — [미션] 칸(사장님 지시 2026-10-16: "메인페이지 오른쪽에
/// 주요 버튼들 있는곳으로 빼고")을 더하며 +51pt(45+6) 가 됐다. 렌더 실측(이 칸을 더하기 전):
///   · 레일만 381pt(7칸 — 그때도 Spacer 간격 6pt 가 상수 351+24=375 에 빠져 있었다)
///   · 가장 짧은 메인 화면(0~1인 팀) 381pt — 사실 여유는 0pt 였다(옛 주석의 "여유 9pt"는 Spacer 간격을 빼고 센 값)
///   · 빈 순위판 · 빈 토큰판 · 빈 콕찌르기 · 내 기록(불러오는 중) 본문은 329~344pt 라 **이미** 레일이 높이를 정하고 있었다.
/// 여덟 칸이면 레일만 432pt 이고, 0~1인 팀 홈(381) · 울트라 화면 · 1줄 미션 화면은 432pt 로 자란다(+51pt — 2인 팀
/// 449pt 부터는 예전 그대로 본문이 정한다). 칸 높이는 **줄이지 않는다**(45pt 는 아이콘 17 + 라벨 9 를 담는 높이다).
/// 늘어난 자리는 **본문 카드**가 받는다(`pagePanelStyle` — 바탕이 푸터 바로 위까지 닿는다). 그래서 푸터가 본문 열 바닥에 서고
/// 레일 바닥의 [설정]과 같은 줄이 되며, 카드와 푸터 사이에도 · 푸터 아래에도 빈 띠가 없다(`CheckMenuView.content` 의 푸터 주석).
/// 칸을 더하면 또 +51pt 다. 항목·높이를 건드리기 전에 반드시 다시 재라
/// (CheckMenuRenderTests.sideRailSetsTheFloorOfTheWindowHeightAndTheFooterFollowsIt · V0356MissionPanelTests 가 그 실측을 못 박는다).
/// (테스트가 아래 상수를 읽으므로 internal 이다 — 리터럴을 다시 적으면 칸을 더해도 가드가 안 따라온다.)
///
/// **[산타] 칸(12-23 · 대표 #d_oZNAjiajH8Vz)은 행사 동안에만 선다** — `santaBossRow`(미션 화면 산타 줄과 같은 값 하나)가 있을 때 [제보] 아래
/// 아홉째 칸이 되고, 그동안 레일은 +51pt(483pt)다. 행사가 끝나거나 서버가 끄면 빈자리 없이 여덟 칸으로 돌아간다.
struct CheckMenuSideRail: View {
    let store: WorkTimerStore

    /// 레일 폭. 가장 긴 라벨("콕 / 메시지" @9pt semibold 실측 39.3pt)이 좌우 여백 안에 들어가는 폭이다.
    static let width: CGFloat = 64
    /// 칸 하나의 높이(pt).
    ///
    /// ★ **54 → 45 (v0.3.17, [상점] 칸 추가).** 칸을 일곱으로 늘리면서 54 를 유지하면 레일만으로
    ///   438pt 가 되어 **레일이 창 높이를 결정한다**(아래 '높이 계약'). 45 로 내리면 375pt 라 오히려
    ///   지금보다 여유가 늘어난다. 칸 내용은 아이콘 17pt + 간격 3 + 라벨 9pt ≈ **31pt** 뿐이라
    ///   45pt 안에 넉넉히 든다(실측).
    static let buttonHeight: CGFloat = 45
    static let buttonSpacing: CGFloat = 6
    static let cornerRadius: CGFloat = 12
    /// 항목 수. 늘리기 전에 contentHeight 가 본문 최소 높이를 넘지 않는지 렌더로 재라(위 '높이 계약').
    /// **테스트가 이 두 값을 읽는다**(CheckMenuRenderTests.sideRailSetsTheFloorOfTheWindowHeightAndTheFooterFollowsIt) —
    /// 리터럴을 다시 적어 두면 칸을 더해도 그 가드가 따라오지 않아 '여유 3pt' 경고가 거짓말이 된다.
    /// v0.3.56: 7 → 8([미션] 칸 — [상점] 바로 아래).
    static let itemCount = 8
    /// 레일 VStack 의 **실제** 높이(바깥 padding 제외). 간격이 `itemCount - 1` 이 아니라 `itemCount` 개다 —
    /// 위쪽 칸들과 [설정] 사이의 `Spacer(minLength: 0)` 도 VStack 의 자식이라 양옆에 간격이 하나 더 붙는다.
    /// v0.3.55 까지는 `itemCount - 1` 로 세어 레일을 6pt 작게 알고 있었다(렌더 실측 381pt vs 상수 375pt) —
    /// 그래서 "여유 6pt"라던 단언이 실은 여유 0pt 의 화면을 통과시키고 있었다.
    static var contentHeight: CGFloat {
        contentHeight(santa: false)
    }
    /// [산타] 칸까지 센 높이(행사 동안 +51pt).
    static func contentHeight(santa: Bool) -> CGFloat {
        CGFloat(itemCount + (santa ? 1 : 0)) * (buttonHeight + buttonSpacing)
    }

    /// 제보 배지 글자(운영자가 아직 처리하지 않은 건수). 0 이면 **배지를 아예 안 그린다** — "0" 은
    /// 알림이 아니라 잡음이다. 세 자리부터는 접는다: 배지는 카드 오른쪽 위 모서리에 걸치는 자리라
    /// 글자가 길어지면 창 밖으로 나간다(모양은 울트라 잔량 배지 시절과 같은 CheckMenuRailButton.badge 다).
    ///
    /// **이 뷰는 "내가 관리자인가"를 묻지 않는다.** 관리자 판정의 유일한 권위는 서버이고
    /// (profiles.role = 'admin'), 클라의 `ultraUnlimited` 는 표시 전용 깃발이라 판정에 쓰면 안 된다
    /// (울트라 무제한 마이그레이션이 그 규약을 사후 단언으로 못 박아 뒀다).
    ///
    /// 그런데 "관리자가 아니면 서버가 건수를 안 줘서 0 으로 남는다"는 **조회 시점에만** 참이다.
    /// 이미 받아 둔 건수는 권한이 회수돼도 그대로 남아 있어서, 관리자에서 내려온 사람은 다음 목록
    /// 로드까지 열 수 없는 화면의 미해결 건수를 계속 봤다(탭은 즉시 닫히는데 배지만 안 닫혔다).
    /// 그래서 **건수 쪽이 깃발을 따라 내려온다** — `WorkTimerStore.ultraUnlimited` 의 관찰자가 false 로
    /// 떨어지는 순간 `feedbackOpenCount` 를 0 으로 내린다. 여기서 깃발을 한 번 더 보지 않는 이유가 그것이다
    /// (두 값이 갈릴 조합 자체가 없다). 이 뷰에 `store.ultraUnlimited &&` 를 더하지 마라 —
    /// 판정을 클라로 옮기는 것이고, 위 규약을 깬다.
    ///
    /// **v0.3.34: 미해결 신고도 이 배지에 합친다**(`adminInboxOpenCount` = 제보 + 신고). 신고는 이 칸이 여는 "받은 제보" 탭
    /// 안의 [신고] 칸에 쌓이므로, 이 배지가 "그 탭 안에 손 안 댄 것이 몇 개"를 말하는 것은 그대로다. 새 배지를 만들지 않는다.
    private var feedbackBadge: String? {
        let count = store.adminInboxOpenCount
        guard count > 0 else { return nil }
        return count > 99 ? "99+" : "\(count)"
    }

    var body: some View {
        VStack(spacing: Self.buttonSpacing) {
            // 미니게임은 **별도 창**이라 토글이 아니라 열기다(v0.2.46 — 팝오버는 바깥 클릭에 닫혀 판이 날아갔다).
            // isActive 는 그 창이 열려 있다는 뜻이고, 창을 닫으면 컨트롤러가 플래그를 내린다.
            CheckMenuRailButton(
                icon: "gamecontroller.fill",
                label: "미니게임",
                help: "미니게임 — 혼자 하기 4종 · 같이 하기 4종",
                isActive: store.isMiniGamePanelVisible
            ) {
                store.openMiniGameWindow()
            }
            // 잎 뷰다. 이유는 그 타입의 머리 주석에 있다 — 여기서 값으로 풀면 팝오버 전체가 매초 무효화된다.
            PokeEntryIconButton(store: store)
            // 상점(v0.3.17). 자리가 여기인 이유: 파는 것이 **캐릭터와 울트라**라 바로 위 [콕찌르기]와
            // 한 묶음으로 읽힌다(울트라를 쓰는 곳이 거기다). 진입점을 헤더 루비 칩에서 이리로 옮겼다 —
            // 사용자 지시 2026-09-13: "상점 버튼 위치는 오른쪽 버튼 목록으로 바꾸자."
            CheckMenuRailButton(
                icon: "bag.fill",
                label: "상점",
                help: "상점 — 캐릭터와 울트라 사기",
                isActive: store.isShopPanelVisible
            ) {
                store.toggleShopPanel()
            }
            // 미션(v0.3.56). 사장님 지시 2026-10-16: "울트라 게이지에서는 울트라 보유수량만 표현하고. 나머지는 전부 미션
            // 페이지로 빼내자. 메인페이지 오른쪽에 주요 버튼들 있는곳으로 빼고 미션 클릭하면 볼 수 있게끔." — 0.3.55 의 이번 주
            // 근무 줄이 콕찌르기 → 잔량 배지 → 울트라 화면 안에만 있어서 사장님조차 못 찾았다. 자리가 [상점] 바로 아래인
            // 이유: 미션으로 버는 것이 **루비**이고 그 루비를 쓰는 곳이 [상점]이다(벌고 · 쓰는 문이 나란히 선다).
            // `checklist` 는 macOS 12+ (배포 타깃 14 ✓ — CoreGlyphs name_availability: 2021 = macOS 12.0).
            // v0.3.58: 받을 보상이 있으면 숫자 배지(받을 일일 + 누적 + 주간 — `missionClaimableCount`). [제보] 칸의
            // 배지와 같은 모양이고, 받으면 내려간다(본 적 있는지는 적지 않는다). 매초 값이 아니다 — 조회 · 받기 응답과 **일일 미션의
            // 자정(KST)** 에만 바뀐다(v0.3.64). 자정은 시계라 관찰이 못 보므로, 칸 뒤의 깨우개(`DailyMissionRolloverWake`)가 그 한
            // 순간에 깨어나 넘김을 스토어에 적는다 — 그 한 번 말고는 잎으로 가둘 이유가 없다.
            let missionClaimable = store.missionClaimableCount
            CheckMenuRailButton(
                icon: "checklist",
                label: "미션",
                help: MissionRailBadge.tooltipText(count: missionClaimable),
                isActive: store.isMissionPanelVisible,
                badge: MissionRailBadge.text(count: missionClaimable)
            ) {
                store.toggleMissionPanel()
            }
            .background(DailyMissionRolloverWake(store: store))
            CheckMenuRailButton(
                icon: "chart.bar.xaxis",
                // 그룹 개편(DV-09): 그룹 화면 문이 열리면 '팀' → '그룹'(legacy 는 지금 글자 그대로).
                label: store.showsGroupScreens ? "그룹 현황" : "팀 현황",
                help: store.showsGroupScreens ? "그룹별 현황" : "팀별 현황",
                isActive: store.isLeaderboardVisible
            ) {
                store.toggleLeaderboard()
            }
            CheckMenuRailButton(
                icon: "chart.xyaxis.line",
                label: "내 기록",
                help: "내 기록 — 지난주 회고 · 근무 리듬",
                isActive: store.isInsightsPanelVisible
            ) {
                store.toggleInsightsPanel()
            }
            // 제보(버그·요청사항). v0.2.49 에 이 자리를 물려받았다.
            //
            // **여기 있던 [울트라] 칸은 뺐다.** 사용자 판단 2026-09-10: "울트라 버튼은 따로 빼 둘 만큼
            // 비중 있는 기능이 아니야. 기존처럼 콕 찌르기 페이지의 상단 버튼 정도로만 남겨놓자."
            // 울트라 화면으로 가는 길은 그래서 **콕찌르기 제목 행의 잔량 배지**(UltraBalanceBadge →
            // openUltraPanel(from: .poke)) 하나만 남는다 — v0.3.56 에도 그대로다. 그 화면은 이제 **보유 수량만** 말하고,
            // 미션(3시간 줄 · 이번 주 근무)은 위 [미션] 칸이 따로 연다(울트라 칸이 되돌아온 것이 아니다). 그 말은 UltraPanelOrigin 의 두 값 중
            // **지금 버튼으로 도달할 수 있는 진입은 .poke 뿐**이라는 뜻이다 — .home 은 여전히
            // ultraPanelOrigin 의 초기값이자 closeUltraPanel 이 되돌려 놓는 값이라 살아 있는 값이고,
            // 열거값을 줄이면 구버전 계약이 흔들리므로 지우지 않는다(그 파일은 이 트랙의 소유도 아니다).
            //
            // 배지는 매초 값이 아니다(제보가 오갈 때만 바뀐다) — 잎으로 격리할 이유가 없다.
            CheckMenuRailButton(
                icon: "exclamationmark.bubble.fill",
                label: "제보",
                help: "제보 — 버그와 요청사항 보내기",
                isActive: store.isFeedbackPanelVisible,
                badge: feedbackBadge
            ) {
                // ★ **여기서 팝오버를 닫지 마라**(v0.2.50). 제보는 별도 창이 아니라 이 팝오버 **안의**
                //   화면이 됐다 — 닫으면 방금 연 화면이 그 자리에서 사라진다. 스토어의 진입점에서도
                //   `dismissMenuPopover()` 를 걷어냈다(그쪽 주석 참고). 미니게임·설정은 여전히 창이라
                //   그 두 칸의 닫기는 그대로다.
                //
                // **isActive 가 생겼다.** 창이던 시절에는 비출 관찰 대상도, 그걸 볼 화면도 없었지만
                // 이제는 팝오버 안에서 켜짐이 보이므로 다른 패널 칸들과 같은 규약을 따른다.
                store.toggleFeedbackPanel()
            }
            // 산타 보스전(12-23 · 대표 #d_oZNAjiajH8Vz "위와 같이 하고 …"). 미션 화면 속 줄까지 가지 않고 두 번(메뉴 막대 → 산타)에 연다.
            // 보이는 조건 · 여는 길은 미션 줄과 같은 것 하나씩(`santaBossRow` · `openSantaBoss()`)이다. 창이 열리면 팝오버는 닫히므로 isActive 가 없다.
            if let santa = store.santaBossRow {
                CheckMenuRailButton(
                    icon: "snowflake",
                    label: SantaBossCopy.railLabel,
                    help: "\(SantaBossCopy.title) — \(santa.owned ? SantaBossCopy.subtitleOwned : SantaBossCopy.subtitle)",
                    portrait: AppUserAvatarArt.portrait(characterID: SantaBoss.characterID)
                ) {
                    store.openSantaBoss()
                }
            }
            // [설정]에만 isActive 가 없다. 팝오버 **밖**에 사는 별도 창이라 켜짐을 비출 관찰 대상도
            // 그걸 볼 화면도 없기 때문이다(v0.2.49 까지는 [제보]도 그랬다 — 그쪽은 패널이 되며 생겼다).
            //
            // ⚠️ 여기 적혀 있던 "그걸 여는 순간 앱이 활성화되며 팝오버는 닫힌다"는 **사실이 아니었다**.
            // v0.2.49 에 재현 앱으로 재 보니 `NSApp.activate()` + `makeKeyAndOrderFront` 로는 팝오버가
            // 그대로 떠 있다(측정표는 `WindowTopAnchor.dismissMenuPopover` 주석). 그래서 팝오버를 닫는
            // 일은 **명시적으로** 한다 — 창을 여는 스토어의 `openMiniGameWindow()`, 그리고 스토어를
            // 안 거치는 [설정]은 바로 아래 호출부가 직접 한다(제보는 이제 창이 아니라 닫을 일이 없다).
            // 본문이 레일보다 길면 남는 자리가 여기로 간다. 위 일곱(게임·찌르기·상점·미션·현황·기록·제보)은 위에,
            // [설정]은 아래에 앵커된다 — 상단 정렬만 하면 본문이 길 때 레일 아래가 최대 310pt(창 높이의 46%)
            // 통째로 비어 "여섯 칸이 떠 있는" 인상이 된다(2026-09-10 실측).
            // ⚠️ 이 Spacer 도 VStack 의 자식이라 간격(6pt)을 하나 더 먹는다 — `contentHeight` 가 그 간격까지 센다.
            Spacer(minLength: 0)
            CheckMenuRailButton(
                icon: "gearshape.fill",
                label: "설정",
                help: "설정 — 자동 실행 · 할 일 · 별명 · 토큰 공개"
            ) {
                CheckSettingsWindowController.shared.show()
                // **왜 스토어가 아니라 여기인가.** 게임 창은 스토어의 진입점(`openMiniGameWindow()`)을
                // 지나므로 닫는 자리를 거기 한 곳으로 모았다. 설정 창은
                // 스토어를 전혀 거치지 않는다(`CheckSettingsWindowController.shared.show()` 가 유일한 문이고
                // ⌘, 도 같은 곳으로 모인다) — 그래서 이 버튼이 닫을 수 있는 유일한 자리다.
                // 컨트롤러의 `show()` 안에 넣지 않는 이유: 그 문은 ⌘, 로도 열리는데, 그때 팝오버는
                // 애초에 떠 있지 않거나 사용자가 일부러 열어 둔 것이라 우리가 닫을 일이 아니다.
                //
                // 순서가 **창 먼저, 팝오버 나중**인 이유는 게임 창과 같다(근거 표는
                // `WindowTopAnchor.dismissMenuPopover` 주석): 이 액션은 팝오버 **안의** 버튼이 부르므로
                // 먼저 닫으면 자기를 그린 뷰 계층을 액션 도중에 걷어내고, 닫는 수단이 상태바 아이템
                // 클릭이라 창이 먼저 키를 가져간 뒤 눌러야 포커스가 설정 창에 남는다.
                WindowTopAnchor.dismissMenuPopover()
            }
        }
        .frame(width: Self.width, alignment: .top)
        // 레일은 본문 높이를 **따라간다**(늘리기만 한다 — 위 '높이 계약'의 최소 높이 408 은 VStack 이 그대로 쥔다).
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// 레일 버튼 한 칸. 아이콘(17pt) 위 · 라벨(9pt) 아래의 둥근 사각형 카드다.
///
/// 아이콘만 있던 예전 자리(18pt 원형)와 달리 **라벨을 함께 그린다** — 사용자가 "왜 저기 있는지 모르겠다"고
/// 한 것은 위치만이 아니라 뜻이었다. 툴팁은 hover 해야 나오므로 아이콘 하나짜리 버튼은 처음 본 사람에게
/// 아무 말도 하지 않는다.
private struct CheckMenuRailButton: View {
    let icon: String
    let label: String
    let help: String
    /// 이 버튼이 가리키는 패널이 지금 열려 있는가. accent 채움 + 테두리 + 글리프로 표시한다.
    var isActive: Bool = false
    /// 고장 착색(콕찌르기 전용). isActive 와 **겹칠 수 있다** — 그때 카드는 accent(열림), 글리프는
    /// pending(연결 끊김)으로 서로 다른 것을 말한다. 하나로 합치면 두 사실 중 하나가 사라진다.
    var glyphTint: Color? = nil
    /// 우상단 잔량 배지(숫자 또는 ∞). nil 이면 배지 자체를 그리지 않는다.
    var badge: String? = nil
    /// 우상단 **안 읽음 점**(v0.3.30 — 콕찌르기 칸 전용: 안 읽은 메시지가 있다). 배지와 같은 모서리라 배지가 있으면 배지가 이긴다
    /// (지금 둘을 함께 쓰는 칸은 없다). 모양은 콕찌르기 목록 행의 말풍선 점과 **같다** — 같은 사실이 두 자리에서 다른 얼굴이면
    /// 사용자는 다른 일로 읽는다. 색이 danger 가 아니라 accent 인 이유도 그 행과 같다(안 읽은 메시지는 사고가 아니다).
    var showsDot: Bool = false
    /// 왼쪽 위 작은 표시(SF 심볼 · 파랑) — 셋째 판 4-4-6 ④ 집중 모드 달(1단 테두리 달 · 2단 찬 달). nil 이면 그리지 않는다.
    var topLeadingSymbol: String? = nil
    /// 아이콘 대신 세울 캐릭터 얼굴([산타] 칸). nil 이면(그림을 못 읽은 때 포함) `icon` 을 그린다.
    var portrait: CGImage? = nil
    let action: () -> Void

    @State private var hovering = false

    /// 얼굴 높이(pt). 자리는 아이콘과 같은 20pt 만 차지하고 위아래로 넘친다 — 라벨이 다른 칸과 같은 줄에 선다.
    static let portraitHeight: CGFloat = 26
    /// 안 읽음 점 지름(pt). 콕찌르기 목록 행의 말풍선 점(7pt)과 같은 값이다.
    static let dotDiameter: CGFloat = 7

    private var glyphColor: Color {
        if let glyphTint { return glyphTint }
        return isActive ? CheckTheme.accent : CheckTheme.secondaryText
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                if let portrait {
                    Image(decorative: portrait, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: Self.portraitHeight)
                        .frame(height: 20)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 17, weight: .semibold))
                }
                Text(label)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    // 라벨이 말줄임되면 버튼의 뜻이 통째로 사라진다 — 잘리기 전에 먼저 줄인다.
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(glyphColor)
            .frame(maxWidth: .infinity)
            .frame(height: CheckMenuSideRail.buttonHeight)
            .background(
                RoundedRectangle(cornerRadius: CheckMenuSideRail.cornerRadius, style: .continuous)
                    .fill(isActive ? CheckTheme.accent.opacity(0.18) : CheckTheme.panel)
            )
            // hover 는 채움 위에 흰색을 얇게 덧칠한다(활성/비활성 어느 쪽에서도 같은 크기로 밝아지도록).
            .background(
                RoundedRectangle(cornerRadius: CheckMenuSideRail.cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.08 : 0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: CheckMenuSideRail.cornerRadius, style: .continuous)
                    .stroke(isActive ? CheckTheme.accent.opacity(0.45) : CheckTheme.border, lineWidth: 1)
            )
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 9, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(CheckTheme.primaryText)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(CheckTheme.accent.opacity(0.85)))
                        // 카드 모서리에 살짝 걸치게 — 안쪽이면 아이콘과 겹치고, 더 빼면 창 밖으로 나간다.
                        .offset(x: 3, y: -3)
                } else if showsDot {
                    Circle()
                        .fill(CheckTheme.accent)
                        .frame(width: Self.dotDiameter, height: Self.dotDiameter)
                        .overlay(Circle().stroke(CheckTheme.panel, lineWidth: 1.5))
                        .offset(x: 2, y: -2)
                }
            }
            .overlay(alignment: .topLeading) {
                if let topLeadingSymbol {
                    Image(systemName: topLeadingSymbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(CheckTheme.accent)
                        .padding(.leading, 7)
                        .padding(.top, 6)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: CheckMenuSideRail.cornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .checkTooltip(help)
        // 라벨은 픽셀로도 보이지만, 보이스오버에는 뜻을 풀어 쓴 help 문구를 준다(아이콘+라벨 조합이라
        // 자동 합성 라벨은 "미니게임 미니게임"처럼 겹쳐 읽힌다).
        .accessibilityLabel(Text(help))
        .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)
    }
}

struct MenuBarStatusLabel: View {
    // 아이콘 판정용 스냅샷(상태/대기/자리비움). 텍스트는 스토어가 계산해 둔 파생 저장값(menuBarTitle)을 쓴다.
    let snapshot: WorkStatusSnapshot
    // 상단바에 표시할 라벨 텍스트. 스토어가 == 가드와 함께 갱신하므로 여기선 그리기만 한다(매초 재계산 없음).
    let title: String
    /// 새 버전이 나와 있는가(`UpdateCheckStore.isUpdateAvailable`). 참이면 아이콘 우상단에 작은 빨간 점을 얹는다.
    ///
    /// 기본값이 false 라 인자 없는 호출부·기존 테스트는 손대지 않아도 컴파일되고, false 는 **예전 그림과 한 픽셀도
    /// 다르지 않다** — 캐시가 준 NSImage 인스턴스와 SF Symbol 경로를 그대로 탄다(V0320MenuBarUpdateDotTests 가
    /// 점이 생기기 전 라벨의 사본과 바이트로 맞대어 잰다).
    ///
    /// ★ **점을 SwiftUI `.overlay` 로 그리지 마라 — 실제 메뉴바에서 사라진다.** `MenuBarExtra` 는 이 라벨을 뷰로
    ///   띄우지 않고 `NSStatusBarButton` 의 `image` 한 장 + `title` 한 줄로 **납작하게 옮긴다.** 최소 재현 앱으로 잰
    ///   사실: overlay 로 얹은 빨간 원은 버튼 이미지에 0픽셀(원본 192px 비트맵이 그대로 넘어갔다)이었고, NSImage 에
    ///   구운 점은 그대로 남았다. 심볼에 얹은 overlay 는 템플릿 이미지로 바뀌며 색까지 지워졌다. 그런데 ImageRenderer 는
    ///   overlay 를 멀쩡히 그리므로 **렌더 테스트만 초록**이 된다. 그래서 점은 이미지에 굽는다(`updateBadged`).
    ///   보이스오버 문구도 같은 이유로 `.accessibilityLabel` 이 아니라 NSImage 의 `accessibilityDescription` 에 싣는다 —
    ///   같은 재현 앱에서 버튼의 accessibilityLabel 은 nil 이었고, 버튼까지 건너온 것은 이미지 객체 자체뿐이었다.
    var updateAvailable: Bool = false
    /// 안 읽은 메시지가 있는가(`WorkTimerStore.hasUnreadMessages`, v0.3.30). 켜지면 **업데이트와 같은 빨간 점**이다.
    ///
    /// 근무 밖에서도 메시지가 온다(서버가 근무 조건을 지웠다) — 캐릭터 말풍선이 없고 팝오버도 안 여는 사람에게 그 사실을
    /// 알릴 곳은 늘 떠 있는 이 아이콘뿐이다(업데이트 점이 생긴 이유와 같다). 점 모양을 사유마다 가르지 않는 이유:
    /// 6pt 점의 색·모양으로 사유를 말하면 메뉴바에서 구별이 안 되고, 사유는 팝오버를 열면 각자 자리(레일 점·배너)가 말한다.
    /// 기본값 false 라 인자 없는 호출부·기존 테스트는 그대로 컴파일되고, 셋 다 꺼지면 **예전 그림과 바이트가 같다**.
    var hasUnreadMessages: Bool = false
    /// 만료되지 않은 받은 오목 신청이 있는가(`GomokuStore.pendingIncomingInvites` 가 비어 있지 않음, v0.3.30).
    /// 신청은 60초면 만료되므로 이 값은 스토어의 만료 **타이머**가 내린다 — 라벨이 시계를 읽지 않는다.
    var hasGomokuInvite: Bool = false
    /// 운영자에게 미해결 신고가 있는가(`WorkTimerStore.reportOpenCount > 0`, v0.3.34). 켜지면 **같은 빨간 점**이다.
    ///
    /// 심사에 "접수한 신고는 24시간 안에 확인합니다"라고 약속했는데 신고가 오는 곳은 폰이다. 새 알림 체계를 만들지 않고 이 점에 합친다.
    ///
    /// 건수는 팝오버를 여는 순간 한 번 묻고(`setMenuPresented` 의 `refreshReportOpenCount`), 팝오버를 안 여는 동안은 기존 15초
    /// 폴링 tick 이 5분에 한 번 묻는다(`refreshReportOpenCountIfDue` — 근무 여부 무관). 그래서 새 신고는 팝오버를 안 열어도 **5분 안에**
    /// 이 점을 켠다(소켓 신호가 아니라 5분 지연이다). 한 번 켜진 점은 **처리할 때까지** 메뉴바에 남아 운영자를 붙잡는다.
    ///
    /// 운영자 판정은 하지 않는다: 건수는 서버가 운영자에게만 0 이 아닌 값을 주고, 관리자 깃발이 내려가면 스토어가 0 으로 내린다.
    /// 기본값 false 라 넷 다 꺼지면 **예전 그림과 바이트가 같다**.
    var hasOpenReports: Bool = false

    /// 받은 **체스** 신청이 있다(v0.3.44). 오목과 같은 사정이고 체스는 더 급하다: 체스 창을 여는 길은 미니게임
    /// 머리글 하나뿐이고 폴링은 창이 보일 때만 돌아서, 창을 안 연 사람에게 신청을 알리는 표면이 이 점과
    /// 팝오버 배너·캐릭터 말풍선뿐이다. **맨 뒤에 선언**한다(멤버와이즈 인자 순서 — 기존 호출부 보호).
    var hasChessInvite: Bool = false

    /// 받은 **테트리스** 신청이 있다(v0.3.60). 체스와 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다.
    var hasTetrisInvite: Bool = false

    /// 받은 **아잉 큐브** 초대가 있다(v0.3.69). 테트리스와 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다.
    var hasRummyInvite: Bool = false

    /// 받은 **아잉 뒤집기** 신청이 있다. 체스와 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    /// ★ 기본값 false 라 `CheckApp` 의 인자 자리를 빠뜨려도 컴파일·시험이 초록이고 점만 영영 안 켜진다 — 짝(앱 인자 · 이 칸 ·
    ///   `dotReasons`)을 소스 계약 시험이 함께 잰다.
    var hasReversiInvite = false

    /// 받은 **아잉 마작** 초대가 있다. 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다 — 짝(앱 인자 · 이 칸 · `dotReasons`)을
    /// 소스 계약 시험(V03xxMahjongWiringTests)이 함께 잰다.
    var hasMahjongInvite = false

    /// 아잉 마작 **자리 비움**(이 기기가 연 판)이다. 같은 짝 셋(앱 인자 · 이 칸 · `dotReasons`)이다.
    var hasMahjongAway = false

    /// 받은 **1:1 길건너** 신청이 있다. 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다 — 짝(앱 인자 · 이 칸 · `dotReasons`)을
    /// 소스 계약 시험(V03xxCrossyDuelWiringTests)이 함께 잰다.
    var hasCrossyDuelInvite = false

    /// 받은 **1:1 알까기** 신청이 있다. 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다 — 짝(앱 인자 · 이 칸 · `dotReasons`)을
    /// 소스 계약 시험(V03xxAlkkagiWiringTests)이 함께 잰다.
    var hasAlkkagiInvite: Bool = false

    /// 받은 **아잉 윷놀이** 초대가 있다. 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다 — 짝(앱 인자 · 이 칸 · `dotReasons`)을
    /// 소스 계약 시험(V03xxYutWiringTests)이 함께 잰다.
    var hasYutInvite: Bool = false
    /// 받은 **아잉 줄다리기** 신청이 있다. 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다 — 짝(앱 인자 · 이 칸 · `dotReasons`)을
    /// 소스 계약 시험(V03xxTugWiringTests)이 함께 잰다.
    var hasTugInvite: Bool = false

    /// 받은 **언덕 드라이브 1:1** 신청이 있다. 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다 — 짝(앱 인자 · 이 칸 · `dotReasons`)을
    /// 소스 계약 시험(V04xxHillDuelWiringTests)이 함께 잰다.
    var hasHillDuelInvite: Bool = false

    /// 받은 **박치기 축구 1:1** 신청이 있다. 같은 사정이고 같은 이유로 **맨 뒤에 선언**한다.
    var hasBumpSoccerInvite: Bool = false

    // 맥 셋째 판(인계 §4-4-7 2 · 둘째 판 h5): 사람이 기다릴 때 · 로그아웃 · 꼭 해야 하는 업데이트. 같은 이유로 **맨 뒤에 선언**한다.
    /// 로그인이 풀렸다(키는 있는데 세션이 없다). 글은 '로그인'(`WorkTimerStore.menuBarLabelTitle`)이고 점도 켠다.
    var isSignedOut: Bool = false
    /// 이 판으로는 못 쓴다(막기 화면 — 판 1 §7-2). 새 버전 점과 달리 팝오버를 봐도 꺼지지 않는다.
    var updateRequired: Bool = false
    /// 내 그룹들에 기다리는 가입 요청 수(그룹장 · 부그룹장만 — `WorkTimerStore.menuBarJoinRequestCount`).
    var joinRequestCount: Int = 0
    /// 내 가입 요청이 끝났다(승인 · 거절 — 한 번 말할 값 `groupJoinOutcomes`).
    var hasJoinOutcome: Bool = false
    /// 안 본 콕이 있다(`unreadPokePeerIDs`).
    var hasUnreadPokes: Bool = false
    /// 받은 **탱크 1:1** 신청이 있다(맨 뒤에 선언).
    var hasTankDuelInvite: Bool = false

    /// 점을 켜는 사유들(순수 값). 비어 있으면 점이 없다.
    var dotReasons: MenuBarDotReasons {
        MenuBarDotReasons(
            unreadMessages: hasUnreadMessages, gomokuInvite: hasGomokuInvite, updateAvailable: updateAvailable,
            openReports: hasOpenReports, chessInvite: hasChessInvite, tetrisInvite: hasTetrisInvite,
            rummyInvite: hasRummyInvite, reversiInvite: hasReversiInvite, mahjongInvite: hasMahjongInvite,
            mahjongAway: hasMahjongAway, crossyDuelInvite: hasCrossyDuelInvite, alkkagiInvite: hasAlkkagiInvite,
            yutInvite: hasYutInvite,
            tugInvite: hasTugInvite,
            hillDuelInvite: hasHillDuelInvite,
            bumpSoccerInvite: hasBumpSoccerInvite,
            signedOut: isSignedOut,
            updateRequired: updateRequired,
            joinRequests: joinRequestCount,
            joinOutcome: hasJoinOutcome,
            unreadPokes: hasUnreadPokes,
            tankDuelInvite: hasTankDuelInvite
        )
    }

    /// 캐릭터 선택 방송. **읽기만 한다** — 이 한 줄이 관찰을 등록해, 설정에서 캐릭터를 바꾸면
    /// 이 라벨이 다시 그려진다.
    ///
    /// ★ 이게 없으면 아이콘이 **근무 중일 때만 우연히** 따라온다 — `title` 이 매초 바뀌어 body 가
    ///   재평가되기 때문이다. 근무를 안 하면("오프") title 이 고정이라 **영영 안 바뀐다.**
    ///   캐시는 이미 캐릭터 id 로 갈라져 있어 옛 그림이 끼지는 않지만, 다시 그리는 사람이 없으면
    ///   화면은 그대로다.
    private var characterRevision: Int { CharacterSelectionBroadcast.shared.revision }

    var body: some View {
        HStack(spacing: 5) {
            // ★ **동기화 대기에는 캐릭터를 양보한다.** `symbolName(for:)` 은 `pendingSync` 를 제일 먼저 보고
            //   느낌표 구름(exclamationmark.icloud.fill)을 돌려주는데, 마스코트가 먼저 이기면 그 심볼이 **죽은 코드**가
            //   되어 "근무 조작이 서버에 못 올라갔다"를 아이콘이 한 번도 말하지 못한다(`CheckMascotAssets` 의 표정
            //   판정은 `isWorking` 하나만 본다 — 대기와 무관하다). 글자는 시계를 버리고 "대기" 가 되지만, 글자를
            //   안 보는 사람에게는 그것뿐이라 기록이 유실될 수 있는 상태가 조용히 지나간다.
            //   팝오버 캐릭터는 이미 `tint`(CheckTheme.pending)로 이 상태를 말한다 — 눈이 멀어 있던 것은 메뉴바뿐이다.
            //
            //   ⚠️ 이 한 줄이 없던 동안 `menuBarLabelStaysInsideItsWidthBudgetAndPendingSyncLooksDifferent` (c) 는
            //   **환경 사고로 초록**이었다: 테스트에서 `check_check.bundle` 을 못 찾아 초상이 nil 이라 심볼 경로를
            //   탔던 것이다. Xcode 27 의 `.build/out` 배치가 번들을 `checkTests.xctest/Contents/Resources` 안에
            //   넣자 초상이 실제로 로드돼 아이콘 띠가 바이트로 같아지며 빨개졌다(2026-09-30). 제품은 처음부터
            //   그 단언의 뜻을 위반한 채였고, 테스트가 거짓으로 초록이어서 8주 넘게 아무도 못 봤다.
            if !snapshot.pendingSync, let mascot = CheckMascotAssets.menuBarImage(for: snapshot) {
                // 이미 18×18pt로 크기를 지정한 이미지라 .resizable()/.frame() 불필요.
                // MenuBarExtra 라벨이 intrinsic size를 써도 바 높이 안에 온전히 들어간다.
                // `.id` 가 두 가지를 함께 한다 — body 에서 revision 을 **읽어** 관찰을 등록하고,
                // 값이 바뀌면 이미지 뷰를 새로 만들어 옛 NSImage 가 남지 않게 한다.
                // 점은 **새 이미지**에 굽는다 — `mascot` 은 캐시의 공유 인스턴스라 여기서 건드리면 점이 꺼진 뒤에도 남는다.
                // 사유(v0.3.30: 새 메시지 · 오목 신청 · 업데이트)가 하나라도 있으면 같은 점이고, 보이스오버 설명만 사유를 잇는다.
                // 사유가 없으면 `mascot` 그대로 — 점이 생기기 전과 같은 경로다.
                Image(nsImage: dotReasons.isEmpty ? mascot : Self.describing(Self.updateBadged(mascot), dotReasons))
                    .id(characterRevision)
            } else if !dotReasons.isEmpty,
                      let badged = Self.updateBadgedSymbol(named: MenuBarStatusFormatter.symbolName(for: snapshot)) {
                // 아잉 PNG 마저 없는 폴백에도 점을 얹는다. 점이 꺼져 있으면 아래 예전 심볼 경로를 한 글자도 안 바꾸고 탄다.
                Image(nsImage: Self.describing(badged, dotReasons))
            } else {
                Image(systemName: MenuBarStatusFormatter.symbolName(for: snapshot))
                    .symbolRenderingMode(.hierarchical)
                    .imageScale(.medium)
            }
            // 맥 셋째 판(decl-12): 근무 밖엔 글이 없다(마스코트만) — 빈 글자 자리 · 사이 간격도 세우지 않는다.
            if !title.isEmpty {
                Text(title)
                    .font(.system(.body, design: .rounded).weight(.medium))
                    .monospacedDigit()
            }
        }
        // 아이콘에 마우스를 올리면 점의 까닭(없으면 '근무 전' · '근무 중') — 상태바 단추의 toolTip 으로 싣는다(`MenuBarToolTip`).
        .onAppear { MenuBarToolTip.apply(toolTip) }
        .onChange(of: toolTip) { _, text in MenuBarToolTip.apply(text) }
    }

    /// 상태바 아이콘 말풍선 글(맥 셋째 판 §4-4-7 3).
    var toolTip: String {
        dotReasons.toolTip(isWorking: snapshot.isWorking, pendingSync: snapshot.pendingSync)
    }

    // MARK: 업데이트 점

    /// 점 지름(pt). 18pt 아이콘의 1/3 — 더 크면 캐릭터 얼굴을 덮고, 더 작으면 메뉴바에서 먼지로 보인다.
    nonisolated static let updateDotDiameter: CGFloat = 6
    /// 점을 두르는 흰 테 두께(pt). 색이 많은 캐릭터 그림 위에서 점의 윤곽을 떼어 내고, 어두운 바에서 점을 한 번 더 띄운다.
    nonisolated static let updateDotRingWidth: CGFloat = 1
    /// 점이 켜진 아이콘의 보이스오버 문구(버튼까지 건너가는 유일한 통로가 이미지의 설명이다 — `updateAvailable` 주석).
    nonisolated static let updateDotAccessibilityDescription = "업데이트 있음"

    /// `icon` 우상단 모서리 **안쪽**에 점을 구운 새 NSImage.
    ///
    /// - 크기는 원본과 같다. 상태바 버튼 폭은 이미지 크기 + 제목으로 정해져서, 1pt 만 달라도 점이 켜지고 꺼질 때
    ///   시계 글자가 옆으로 떨린다. 점을 바깥으로 삐져나가게 두지 않는 이유도 같다(버튼이 잘라 먹거나 폭이 는다).
    /// - 원본을 고치지 않는다. `menuBarImage` 는 캐시의 **공유 인스턴스**를 돌려주므로, 거기에 그리거나 설명을 쓰면
    ///   업데이트를 마친 뒤(false)에도 점·문구가 남는다.
    /// - drawingHandler 라 그릴 때마다 다시 불린다 — 재현 앱에서 바의 appearance(VibrantLight·VibrantDark)마다
    ///   핸들러가 따로 불렸다. 폴백 심볼이 바 색을 따라가는 것도 이 성질 덕이다.
    nonisolated static func updateBadged(_ icon: NSImage) -> NSImage {
        let badged = NSImage(size: icon.size, flipped: false) { rect in
            icon.draw(in: rect)
            let outer = Self.updateDotDiameter + Self.updateDotRingWidth * 2
            // flipped: false 라 위쪽이 maxY 다.
            let ring = NSRect(x: rect.maxX - outer, y: rect.maxY - outer, width: outer, height: outer)
            NSColor.white.setFill()
            NSBezierPath(ovalIn: ring).fill()
            // 빨강: 시스템 설정이 '업데이트 있음'에 다는 배지 색이다. 주황은 이 앱에서 동기화 대기 경고색이라 겹치지 않게 피한다.
            NSColor.systemRed.setFill()
            NSBezierPath(ovalIn: ring.insetBy(dx: Self.updateDotRingWidth, dy: Self.updateDotRingWidth)).fill()
            return true
        }
        badged.accessibilityDescription = Self.updateDotAccessibilityDescription
        return badged
    }

    /// 폴백 SF Symbol 에 점을 구운 이미지(아잉 PNG 마저 없는 번들에서만 쓰인다).
    ///
    /// 템플릿 심볼은 메뉴바가 단색으로 다시 칠해 점의 빨강까지 지우므로(재현 앱: 버튼 이미지 template=true, 빨강 0픽셀)
    /// 템플릿을 버리고 `labelColor` 로 직접 칠한다. drawingHandler 가 바의 appearance 로 다시 불리므로 밝은 바에선 검게,
    /// 어두운 바에선 희게 나와 템플릿 심볼과 같은 인상을 지킨다.
    nonisolated static func updateBadgedSymbol(named name: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(textStyle: .body, scale: .medium)
            .applying(NSImage.SymbolConfiguration(hierarchicalColor: .labelColor))
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return nil }
        return updateBadged(symbol)
    }

    /// 점을 구운 이미지에 **켜진 사유들**의 보이스오버 설명을 싣는다(v0.3.30).
    ///
    /// `badged` 는 `updateBadged` 가 방금 만든 **새 인스턴스**여야 한다 — 캐시의 공유 인스턴스에 쓰면 사유가 꺼진 뒤에도
    /// 설명이 남는다(`updateBadged` 주석). 설명을 SwiftUI `.accessibilityLabel` 이 아니라 이미지에 싣는 이유도 그 주석과 같다:
    /// 상태바 버튼까지 건너가는 것은 이미지 객체뿐이다. 사유가 없으면(부르는 쪽이 부르지 않지만) 예전 문구를 그대로 둔다.
    nonisolated static func describing(_ badged: NSImage, _ reasons: MenuBarDotReasons) -> NSImage {
        if let description = reasons.accessibilityDescription {
            badged.accessibilityDescription = description
        }
        return badged
    }
}

/// 메뉴바 빨간 점을 켜는 사유들(v0.3.30 — 순수 값).
///
/// **점은 하나다.** 사유가 몇 개든 같은 6pt 빨간 점을 굽고(`MenuBarStatusLabel.updateBadged`), 무엇 때문에 켜졌는지는
/// 보이스오버 설명이 " · " 로 이어 말한다. 순서는 사람이 기다리는 급한 것부터다: 새 메시지 → 오목 신청 → 처리할 신고 → 업데이트.
///
/// `openReports`(v0.3.34)는 **맨 뒤에 선언**한다 — 멤버와이즈 인자 순서가 선언 순서라, 가운데 끼우면 기존 호출
/// `MenuBarDotReasons(unreadMessages:gomokuInvite:updateAvailable:)` 이 컴파일되지 않는다. 말하는 순서는 선언 순서와 무관하다.
struct MenuBarDotReasons: Equatable, Sendable {
    var unreadMessages: Bool = false
    var gomokuInvite: Bool = false
    var updateAvailable: Bool = false
    /// 운영자에게 미해결 신고가 있다(v0.3.34 — `MenuBarStatusLabel.hasOpenReports`).
    var openReports: Bool = false
    /// 받은 체스 신청이 있다(v0.3.44). `openReports` 와 같은 이유로 **맨 뒤에 선언**한다 — 가운데 끼우면
    /// 기존 호출 `MenuBarDotReasons(unreadMessages:gomokuInvite:updateAvailable:openReports:)` 이 컴파일되지 않는다.
    /// 말하는 순서는 선언 순서와 무관하다(아래 `accessibilityDescription` 이 정한다).
    var chessInvite: Bool = false
    /// 받은 테트리스 신청이 있다(v0.3.60). 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var tetrisInvite: Bool = false
    /// 받은 아잉 큐브 초대가 있다(v0.3.69). 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var rummyInvite: Bool = false
    /// 받은 아잉 뒤집기 신청이 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var reversiInvite: Bool = false
    /// 받은 아잉 마작 초대가 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var mahjongInvite: Bool = false
    /// 아잉 마작 자리 비움(이 기기가 연 판). 같은 이유로 **맨 뒤에 선언**한다.
    var mahjongAway: Bool = false
    /// 받은 1:1 길건너 신청이 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var crossyDuelInvite: Bool = false
    /// 받은 1:1 알까기 신청이 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var alkkagiInvite: Bool = false
    /// 받은 아잉 윷놀이 초대가 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var yutInvite: Bool = false
    /// 받은 아잉 줄다리기 신청이 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var tugInvite: Bool = false
    /// 받은 언덕 드라이브 1:1 신청이 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var hillDuelInvite: Bool = false
    /// 받은 박치기 축구 1:1 신청이 있다. 같은 이유로 **맨 뒤에 선언**한다(기존 멤버와이즈 호출 보호).
    var bumpSoccerInvite: Bool = false
    // 맥 셋째 판(인계 §4-4-7 2): 로그아웃 · 꼭 해야 하는 업데이트 · 가입 요청 · 가입 결과 · 콕. 같은 이유로 **맨 뒤에 선언**한다.
    var signedOut: Bool = false
    var updateRequired: Bool = false
    var joinRequests: Int = 0
    var joinOutcome: Bool = false
    var unreadPokes: Bool = false
    var tankDuelInvite: Bool = false

    static let unreadMessagesText = "새 메시지"
    static let gomokuInviteText = "오목 신청"
    static let chessInviteText = "체스 신청"
    static let tetrisInviteText = "테트리스 신청"
    static let rummyInviteText = RummyInviteText.dotReason
    static let reversiInviteText = ReversiText.dotReason
    static let mahjongInviteText = MahjongInviteText.dotReason
    static let mahjongAwayText = MahjongInviteText.awayDotReason
    static let crossyDuelInviteText = CrossyDuelText.dotReason
    static let alkkagiInviteText = AlkkagiText.dotReason
    static let yutInviteText = YutInviteText.dotReason
    static let tugInviteText = TugInviteText.dotReason
    static let hillDuelInviteText = HillDuelInviteText.dotReason
    static let bumpSoccerInviteText = BumpSoccerInviteText.dotReason
    static let tankDuelInviteText = TankDuelInviteText.dotReason
    static let openReportsText = "처리할 신고"

    var isEmpty: Bool {
        !unreadMessages && !gomokuInvite && !chessInvite && !tetrisInvite && !rummyInvite && !reversiInvite && !updateAvailable
            && !openReports && !mahjongInvite && !mahjongAway && !crossyDuelInvite && !alkkagiInvite
            && !yutInvite
            && !tugInvite
            && !hillDuelInvite
            && !bumpSoccerInvite
            && !signedOut && !updateRequired && joinRequests <= 0 && !joinOutcome && !unreadPokes
            && !tankDuelInvite
    }

    /// 켜진 사유들의 문구(순서 고정). 하나도 없으면 nil — 점이 없으니 설명할 것도 없다.
    var accessibilityDescription: String? {
        var parts: [String] = []
        // 맥 셋째 판: 로그아웃 · 막기가 맨 앞(할 일이 앱 쪽) · 가입 요청 · 가입 결과는 메시지 앞(시안 '가입 요청 1건 · 새 메시지').
        if signedOut { parts.append(Self.signedOutText) }
        if updateRequired { parts.append(Self.updateRequiredText) }
        if joinRequests > 0 { parts.append(Self.joinRequestsText(joinRequests)) }
        if joinOutcome { parts.append(Self.joinOutcomeText) }
        if unreadMessages { parts.append(Self.unreadMessagesText) }
        if unreadPokes { parts.append(Self.unreadPokesText) }
        if gomokuInvite { parts.append(Self.gomokuInviteText) }
        // 체스 신청은 오목 신청과 같은 급함(TTL 60초 · 판돈)이라 바로 뒤다.
        if chessInvite { parts.append(Self.chessInviteText) }
        // 테트리스 신청도 같은 급함이라 체스 바로 뒤다.
        if tetrisInvite { parts.append(Self.tetrisInviteText) }
        // 아잉 큐브 초대는 방 TTL 이 10분이라 1:1 신청들 뒤다.
        if rummyInvite { parts.append(Self.rummyInviteText) }
        // 아잉 뒤집기 신청은 큐브 뒤다(팝오버 배너 · 사이드바와 같은 순서 — 설계 결정 D7).
        if reversiInvite { parts.append(Self.reversiInviteText) }
        // 아잉 마작 초대(방 TTL 10분)는 아잉 뒤집기 뒤 · 자리 비움은 그 뒤(팝오버 배너와 같은 순서).
        if mahjongInvite { parts.append(Self.mahjongInviteText) }
        if mahjongAway { parts.append(Self.mahjongAwayText) }
        // 1:1 길건너 신청은 마작 뒤다(팝오버 배너 · 사이드바와 같은 순서).
        if crossyDuelInvite { parts.append(Self.crossyDuelInviteText) }
        // 1:1 알까기 신청은 길건너 뒤다(팝오버 배너 · 사이드바와 같은 순서).
        if alkkagiInvite { parts.append(Self.alkkagiInviteText) }
        // 아잉 윷놀이 초대(방 TTL 10분)는 알까기 뒤다(팝오버 배너 · 사이드바와 같은 순서).
        if yutInvite { parts.append(Self.yutInviteText) }
        // 아잉 줄다리기 신청(1분)는 알까기 뒤다(팝오버 배너 · 사이드바와 같은 순서).
        if tugInvite { parts.append(Self.tugInviteText) }
        // 언덕 드라이브 1:1 신청(1분)은 알까기 뒤다(팝오버 배너 · 사이드바와 같은 순서).
        if hillDuelInvite { parts.append(Self.hillDuelInviteText) }
        // 박치기 축구 1:1 신청(1분)은 알까기 뒤다(팝오버 배너 · 사이드바와 같은 순서).
        if bumpSoccerInvite { parts.append(Self.bumpSoccerInviteText) }
        if tankDuelInvite { parts.append(Self.tankDuelInviteText) }
        // 신고는 업데이트보다 급하다(24시간 약속) — 사람이 기다리는 두 사유 다음, 앱 업데이트 앞.
        if openReports { parts.append(Self.openReportsText) }
        if updateAvailable { parts.append(MenuBarStatusLabel.updateDotAccessibilityDescription) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Update banner (새 버전 안내 + 원클릭/명령 복사)

// ★ 맥 앱스토어 판(v0.3.51)에서 컴파일되지 않는다 — 원클릭(`UpdateRunner` = brew upgrade · DMG 교체)과 폴백(brew 명령 복사 ·
//   DMG 내려받기 주소 열기)이 전부 앱스토어 밖 업데이트 경로다(심사 지침 2.4.5(vii)). 그 판에서는 `isUpdateAvailable` 이 언제나
//   거짓이라 `topBanner` 가 `.update` 를 고를 일도 없다.
#if !CHECK_MAS
/// 팝오버 최상단 슬림 배너(accent 톤). 새 버전을 안내하고 [지금 업데이트] 원클릭 + 폴백 버튼을 제공한다.
/// 원클릭은 UpdateRunner 로 분리 프로세스를 띄우며, running 중엔 "업데이트 중…"으로 바뀌고 [지금 업데이트]가 비활성된다.
///
/// **폴백은 설치 출처로 갈린다**(v0.3.49). brew 로 깔린 앱은 예전처럼 `brew update && brew upgrade --cask aing-check`
/// 를 복사하고, DMG·zip 으로 직접 깔린 앱은 **DMG 내려받기 주소를 연다** — 직접 깔린 사람에게 brew 명령을 주는 것은
/// 쓸 수 없는 조언이고(brew 가 없거나, 있어도 이 앱을 관리하지 않는다) 그게 정확히 예전 모습이었다.
/// 안내 줄도 같은 기준으로 갈린다(unavailable 의 사유가 출처마다 다르다 — `UpdateRunner.runUpgrade` 주석).
private struct UpdateBanner: View {
    /// 표시용 버전 문자열("v0.3.0" — 상위에서 "v" 정규화).
    let versionText: String
    /// 이번 버전 패치노트(평문 줄, 최대 4). 비어 있으면 노트 줄 없이 예전 모습 그대로 그린다.
    let notes: [String]
    /// 아잉 큐브 스토어(§6 후속). 이 맥이 쥔 판·방 중이면 [지금 업데이트]가 먼저 묻는다 — 업데이트는 앱을 끄고 새로 켠다.
    let rummy: RummyStore?
    // runner 는 이 배너가 소유한다(AppDelegate 배선 불요). 테스트는 상태/스폰을 주입한 runner 를 넘겨 검증한다.
    @State private var runner: UpdateRunner
    @State private var copied = false
    /// 판 중 업데이트 확인(`RummyUpdateGate` — 판단·이탈·다시 묻기는 거기 있다).
    @State private var rummyGate: RummyUpdateGate

    /// 셋째 판(top-banners #1) — 펼친 모습(버전 · 노트 · 단추 줄)인가. 거짓이면 접힌 한 줄 '새 버전이 나왔어요 [지금 업데이트] ▾'.
    /// 기본 참은 예전 호출부(렌더 시험)를 그대로 두려는 것이다 — 팝오버는 늘 `CheckMenuView.updateBannerExpanded` 를 넘긴다.
    let expanded: Bool
    /// ▾ · ▴ 누름(nil 이면 펼침 단추가 없다).
    let onToggle: (() -> Void)?

    init(versionText: String, notes: [String] = [], runner: UpdateRunner = UpdateRunner(), rummy: RummyStore? = nil,
         rummyGate: RummyUpdateGate = RummyUpdateGate(), expanded: Bool = true, onToggle: (() -> Void)? = nil) {
        self.versionText = versionText
        self.notes = notes
        self.rummy = rummy
        self.expanded = expanded
        self.onToggle = onToggle
        _runner = State(initialValue: runner)
        _rummyGate = State(initialValue: rummyGate)
    }

    // 실행 실패/미탐지 시에만 폴백 안내를 띄운다(정상 경로는 군더더기 없이 두 버튼만).
    private var fallbackHint: String? {
        switch runner.status {
        case .unavailable:
            switch runner.installSource {
            case .brew: return "brew를 찾지 못했어요 — 아래 명령을 복사해 실행하세요"
            // 직접 깔린 앱이 unavailable 로 오는 길은 셋이고(UpdateRunner.runUpgrade) 할 일이 각각 다르다.
            // 뭉치면 어느 쪽도 해결하지 못한다 — 특히 "권한이 없어요"를 기본값으로 쓰면 다른 두 사유에 거짓말이 된다.
            case .standalone:
                if runner.isRunningFromReadOnlyLocation {
                    return "앱이 디스크 이미지에서 실행 중이에요 — 먼저 응용 프로그램 폴더로 옮겨 주세요"
                }
                if !runner.canReplaceBundle {
                    return "이 앱을 바꿀 권한이 없어요 — 아래에서 새 버전을 받아 덮어써 주세요"
                }
                // 남은 하나: 내 build 를 못 읽었다(개발 빌드). 출시 번들에는 늘 있으므로 사용자는 보지 않는다.
                return "이 빌드는 스스로 업데이트할 수 없어요 — 아래에서 새 버전을 받아 주세요"
            }
        case .failed:
            // DMG 경로는 스크립트가 **어느 단계에서** 멈췄는지 남긴다. 그 문장이 있으면 그걸 쓴다 —
            // 사유마다 할 일이 다르고(연결·권한·공간·이미 최신), 뭉뚱그린 한 줄은 어느 쪽도 해결하지 못한다.
            if let step = runner.progress.failedStep,
               let message = UpdateProgress.userMessage(forFailedStep: step) {
                return message
            }
            // 표식이 없는 경우(brew 경로이거나, 스크립트가 말없이 사라졌거나). 스폰 자체가 실패했을 수도,
            // 명령은 떴는데 시한 안에 업데이트가 일어나지 않았을 수도 있다 — 원인을 단정하지 않는다.
            switch runner.installSource {
            case .brew: return "업데이트가 진행되지 않았어요 — 아래 명령을 복사해 실행하세요"
            case .standalone: return "업데이트가 진행되지 않았어요 — 아래에서 새 버전을 받아 덮어써 주세요"
            }
        case .idle, .running: return nil
        }
    }

    /// 폴백 버튼의 글자. brew 는 복사(복사 후 토글), 직접 설치는 내려받기.
    private var fallbackButtonTitle: String {
        switch runner.installSource {
        case .brew: return copied ? "복사됨" : "명령 복사"
        case .standalone: return "직접 받기"
        }
    }

    private var fallbackButtonIcon: String {
        switch runner.installSource {
        case .brew: return copied ? "checkmark" : "doc.on.doc"
        case .standalone: return "arrow.down.circle"
        }
    }

    /// 지금 [지금 업데이트]를 누를 수 없는가(진행 중 · 큐브 판 이탈 중).
    private var isUpdateBusy: Bool { runner.status == .running || rummyGate.isLeaving }

    private var updateNowTitle: String {
        runner.status == .running ? "업데이트 중…" : rummyGate.isLeaving ? RummyUpdateText.leaving : TopBannerText.updateNow
    }

    /// [지금 업데이트] — 원클릭. 판 중이면 먼저 묻는다(`RummyUpdateGate.request` — 쥔 판·방이 없거나 놀던 맥이면 곧바로 업데이트).
    private func startUpdate() {
        copied = false
        rummyGate.request(store: rummy) { runner.runUpgrade() }
    }

    /// ▾ · ▴ — 펼침을 바꾼다(접힌 한 줄 ↔ 버전 · 노트).
    @ViewBuilder
    private func toggleButton(expandedNow: Bool) -> some View {
        if let onToggle {
            Button(action: onToggle) {
                // 펼친 모습의 제목 줄에서는 글 줄 높이(14)를 넘지 않게 — 펼친 띠 높이 예산(`updateBannerHeight`)이 그대로다.
                Image(systemName: expandedNow ? "chevron.up" : "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(width: 20, height: expandedNow ? 14 : 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .checkTooltip(expandedNow ? TopBannerText.updateFold : TopBannerText.updateDisclose)
        }
    }

    /// 폴백 — brew 는 명령 복사(복사 후 "복사됨"으로 토글), 직접 설치는 DMG 주소를 브라우저로 연다.
    /// 직접 설치한 사람에게 brew 명령을 복사해 주면 붙여넣어도 똑같이 실패한다(그게 예전 모습이다).
    private var fallbackButton: some View {
        Button {
            switch runner.installSource {
            case .brew:
                CheckPasteboard.copy(UpdateRunner.copyCommand)
                copied = true
            case .standalone:
                if let url = URL(string: UpdateRunner.dmgURL) { NSWorkspace.shared.open(url) }
            }
        } label: {
            Label(fallbackButtonTitle, systemImage: fallbackButtonIcon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(CheckTheme.accent.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if expanded {
                expandedHead
            } else {
                collapsedRow
            }
            if let pending = rummyGate.pending {
                // 이 맥이 쥔 아잉 큐브 판·방 중 — 버튼 줄 대신 확인(승인 = 이탈 후 기존 업데이트, 취소 = 아무것도 안 함).
                RummyUpdateConfirmRow(decision: pending, onConfirm: { rummyGate.confirm() },
                                      onCancel: { rummyGate.cancel() })
            } else if expanded {
                HStack(spacing: 8) {
                    // [지금 업데이트] — 원클릭(accent fill). running 중엔 "업데이트 중…"으로 바뀌고 비활성.
                    Button(action: startUpdate) {
                        Text(updateNowTitle)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.accent))
                            .opacity(isUpdateBusy ? 0.7 : 1)
                    }
                    .buttonStyle(.plain)
                    .disabled(isUpdateBusy)
                    fallbackButton
                }
            } else if fallbackHint != nil {
                // 접힌 한 줄에서 원클릭이 실패했다 — 다른 길(명령 복사 · 직접 받기)은 실패한 때에만 보인다.
                fallbackButton
            }
            if let fallbackHint {
                Text(fallbackHint)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.accent.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(CheckTheme.accent.opacity(0.40), lineWidth: 1)
                )
        )
    }

    /// 접힌 한 줄 — '새 버전이 나왔어요 [지금 업데이트] ▾'(셋째 판). 버전 번호와 노트는 ▾ 안(펼친 모습)에만.
    private var collapsedRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(CheckTheme.accent)
            Text(runner.status == .running ? (runner.progress.stage?.userText ?? "업데이트 중…") : TopBannerText.updateCollapsed)
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            Button(action: startUpdate) {
                Text(updateNowTitle)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .frame(height: 26)
                    .background(Capsule().fill(CheckTheme.accent))
                    .opacity(isUpdateBusy ? 0.7 : 1)
                    .fixedSize()
            }
            .buttonStyle(.plain)
            .disabled(isUpdateBusy || rummyGate.pending != nil)
            toggleButton(expandedNow: false)
        }
    }

    /// 펼친 모습의 머리 — 버전 제목 + 노트(예전 모습 그대로 · 처음 한 번만 이 모습으로 선다).
    @ViewBuilder
    private var expandedHead: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(CheckTheme.accent)
            // running 중엔 **어느 단계인지** 보여 준다. 30MB 를 받는 동안은 몇 분이 걸릴 수 있고,
            // 한 문구로 굳어 있으면 사용자가 멈춘 것으로 보고 앱을 강제 종료한다(그러면 스크립트만 살아
            // 나중에 혼자 교체해 더 혼란스럽다). 표식이 아직 없으면 예전 문구 그대로다.
            Text(runner.status == .running
                 ? (runner.progress.stage?.userText ?? "업데이트 중…")
                 : "새 버전 \(versionText)\(KoreanParticle.subject(versionText)) 나왔어요")
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            toggleButton(expandedNow: true)
        }
        // 이번 버전에서 뭐가 바뀌었는지 — 제목과 버튼 사이 작은 목록. 왜 업데이트하는지 알 수 있게 한다.
        // 한 줄씩 말줄임(lineLimit 1)이라 문구가 길어도 배너 높이는 줄 수에 비례해 예측 가능하다.
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                // 같은 문구가 두 줄일 수 있으므로 값이 아니라 순번으로 식별한다.
                ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text("·")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(CheckTheme.secondaryText)
                        Text(note)
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
#endif

// MARK: - Header card

private struct HeaderCard: View {
    @Bindable var store: WorkTimerStore
    // 렌더 스냅샷 전용: 헤더 주간 목표 편집 행을 펼친 채로 그린다. 앱에서는 항상 false(연필 버튼 토글).
    var previewGoalEditing: Bool = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                CharacterEntryButton(store: store)
                // 맥 셋째 판(대표 12-12 6번 · 인계 §4-3-1 1): 시간 위 상태 글('근무중' · '근무종료' · '동기화 대기')을 뺐다 —
                // 근무 중인지는 단추(초록 [근무 시작] · 주황 [근무 종료])와 흐르는 시간이 말한다. '동기화 대기'는 아래 줄로 갔다.
                // 글자 열(타이머 하나)이 마스코트(46)보다 낮아 머리 카드 높이는 그대로다(높이 예산 불변).
                VStack(alignment: .leading, spacing: 3) {
                    // 큰 타이머는 매초 displayNow 에 의존하므로 잎 뷰로 격리한다 — 헤더 카드 본체가
                    // 매초 무효화되지 않게(무효화 반경을 이 텍스트로 한정).
                    TodayTimerText(store: store)
                }
                Spacer(minLength: 8)
                WorkTogglePill(
                    isWorking: store.snapshot.isWorking,
                    enabled: store.canSync,
                    action: { store.toggle() }
                )
                // 팝오버가 열리면 이 버튼이 첫 포커스를 받아 macOS 키보드 포커스 링(파란 테두리 + 후광)이
                // 주황 알약 둘레에 그려진다 — 사장님 신고. 알약은 자기 테두리·그림자를 이미 갖고 있어
                // 그 링이 디자인 결함처럼 읽힌다.
                //
                // **여기(호출 자리)에 거는 이유**: 이 수식어는 걸린 자리와 그 **하위 전체**의 포커스 표시를 끈다.
                // 팝오버 루트나 상위 컨테이너에 걸면 로그인 이메일/비밀번호·재설정 코드·할 일·3글자 메시지
                // 입력칸의 커서 표시까지 함께 죽어, 지금 어디에 타이핑되는지 알 수 없는 화면이 된다.
                // 이 한 줄이 딱 이 버튼 하나만 덮는다.
                //
                // focusable(false) 를 쓰지 않는 이유: 그건 표시가 아니라 **도달**을 막아 키보드만 쓰는 사람에게서
                // 근무 시작/종료 자체를 빼앗는다. 링만 지우고 조작은 남기는 쪽이 맞다.
                .focusEffectDisabled()
            }
            // 내 주간 목표 진행 바 — 목표는 개인 약속이므로 "내" 접두어 없이 위치(내 박스)가 의미를 말한다.
            // myLiveWeeklySeconds(displayNow 파생)를 읽으므로 잎 뷰로 격리해 헤더 본체가 매초 무효화되지 않게 한다.
            HeaderGoalSection(store: store, previewGoalEditing: previewGoalEditing)
        }
        .padding(12)
        .panelStyle()
    }

}

// MARK: - Header live leaves (초단위 격리)

/// 큰 타이머(오늘 누적). store.todayDuration(=displayNow 파생)만 읽어 매초 이 텍스트만 무효화된다.
private struct TodayTimerText: View {
    let store: WorkTimerStore

    var body: some View {
        // 큰 타이머 = 오늘 누적. 쉬었다 재개해도 0이 아니라 오늘 총합에서 이어 흐른다.
        Text(MenuBarStatusFormatter.duration(store.todayDuration))
            .font(.system(.title2, design: .monospaced).weight(.semibold))
            .foregroundStyle(CheckTheme.primaryText)
            .monospacedDigit()
            // 맥 셋째 판(인계 §4-3-1 2): 근무가 저절로 끝난 까닭은 늘 보이지 않고 시간에 마우스를 올리면 뜬다
            // ('잠자기로 14:02에 자동 종료됐어요' — 다음 근무 시작까지). 근무 중이거나 까닭이 없으면 말풍선도 없다(빈 글).
            .checkTooltip(WorkEndNote.timerTooltip(store))
    }
}

/// 헤더 하단 내 주간 목표 진행 섹션(슬림 바 + 캡션). store.myLiveWeeklySeconds(=displayNow 파생)만 읽어
/// 이 섹션만 매초 무효화된다. 위치(내 박스) 자체가 "내 진행률"임을 말하므로 "내/각자" 접두어를 쓰지 않는다.
private struct HeaderGoalSection: View {
    let store: WorkTimerStore
    // 렌더 스냅샷 전용: 목표 편집 행이 펼쳐진 상태로 그린다(연필 버튼 클릭 대신). 앱에서는 항상 false.
    var previewGoalEditing: Bool = false

    // 연필 버튼으로 토글하는 목표 편집 인라인 노출 상태. 스토어가 소유한다 — 이 행이 헤더를 90pt 넘게 부풀려
    // 창 높이 예산(CheckMenuView.listExtraChromeHeight)이 반드시 봐야 하기 때문이다. 스냅샷은 previewGoalEditing 로 강제한다.
    private var isEditingGoal: Bool { store.isEditingWeeklyGoal || previewGoalEditing }
    // 편집 중 스테퍼가 바인딩하는 목표시간(시간 단위). 편집을 여는 순간 현재 목표로 초기화한다.
    @State private var editingHours: Int

    init(store: WorkTimerStore, previewGoalEditing: Bool = false) {
        self.store = store
        self.previewGoalEditing = previewGoalEditing
        _editingHours = State(initialValue: Self.hours(from: store.teamGoalSeconds))
    }

    var body: some View {
        // 내 주간 목표(A48 12-08): 고리 목표는 공용 표 한 곳(`WeeklyGoalRules.ringGoal`). 못 받음 · 서버 스위치 꺼짐(출시)은 `.current` —
        // 아래 첫 갈래가 지금 화면 그대로다.
        switch store.personalWeeklyGoalRing {
        case .current:
            if store.showsPersonalHome {
                personalCaption
            } else {
                goalBody(goalSeconds: store.teamGoalSeconds, personalHours: nil)
            }
        case let .personal(hours):
            goalBody(goalSeconds: hours * 3600, personalHours: hours)
        case let .group(hours):
            goalBody(goalSeconds: hours * 3600, personalHours: nil)
        case .none:
            // 고리 없음(퍼센트 · '/ N시간' 없음 — 60 · 1 로 채우지 않는다) — 그룹 없는 사람의 지금 줄과 같다.
            personalCaption
        }
    }

    /// 개인(그룹 없음 — 그룹 개편 PR-04): 목표 고리가 없다. 진행 바 · '/ N시간' · 퍼센트 · 연필 없이 '이번 주' 누적과 연속 칩만.
    /// 높이는 목표 줄과 같게 둔다(바 5 + 간격 4 + 캡션 18) — 개인 ↔ 그룹을 오갈 때 헤더가 튀지 않게.
    private var personalCaption: some View {
        let worked = store.myLiveWeeklySeconds
        return HStack(spacing: 4) {
            // 맥 셋째 판(인계 §4-3-1 3 · 시안 group-none '이번 주 0시간'): 목표 없는 줄도 0분이면 ' 00분'을 뗀다.
            Text("이번 주 \(HomeHoursText.hours(worked))")
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
                .layoutPriority(1)
            HeaderStreakChip(store: store)
            Spacer(minLength: 4)
        }
        .frame(height: 27, alignment: .bottom)
    }

    /// 연필을 보이는가. 켜는 날 전(legacy)은 지금처럼 늘(팀원 누구나), group 모드는 그룹장 · 부그룹장만(PR-04 — 스토어 판정 한 곳).
    private var canEditGoal: Bool { store.canEditSelectedGroupGoal }

    /// - Parameter personalHours: 고리가 **내 목표**일 때 그 시간(연필 대신 '내 목표' 표 — 내 목표는 설정에서 고친다). 그룹 목표면 nil.
    private func goalBody(goalSeconds: Int, personalHours: Int?) -> some View {
        let worked = store.myLiveWeeklySeconds
        let canEditGoal = personalHours == nil && self.canEditGoal
        let goal = TeamWeeklyGoal(workedSeconds: worked, goalSeconds: goalSeconds)
        // 편집 행은 캡션 아래로만 자란다(상단 앵커 원칙 — 위 콘텐츠를 밀지 않는다).
        return VStack(spacing: 8) {
            VStack(spacing: 4) {
                // 슬림 진행 바(카드 폭 전체). 달성 시 working, 미달 시 accent 로 채운다(트랙은 기존 게이지 관례).
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(CheckTheme.trackFill)
                        Capsule()
                            .fill(goal.isComplete ? CheckTheme.working : CheckTheme.accent)
                            .frame(width: max(0, proxy.size.width * goal.progress))
                    }
                }
                .frame(height: 5)
                HStack(spacing: 4) {
                    // 좌측: 이번 주 누적 / 목표(시간 단위 정수). 우측: 실제 진행 퍼센트(100% 초과 가능, 상한 999%).
                    // 맥 셋째 판(인계 §4-3-1 3): 0분이면 ' 00분'을 뗀다('이번 주 17시간 / 40시간').
                    Text("이번 주 \(HomeHoursText.hours(worked)) / \(goalSeconds / 3600)시간")
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                        // 칩(v0.3.56)이 이 줄에 서면서 붙였다 — 줄이 모자라는 날 **이 글자가 먼저 자리를 갖고** 칩이 양보한다
                        // (칩 0.5 · Spacer 0 — 우선순위 사다리는 `HeaderStreakChipLabel` 주석).
                        .layoutPriority(1)
                    // 연속 근무 칩(v0.3.56) — 자리가 상태 글자 옆이 아니라 **이 줄**인 이유는 `HeaderStreakChip` 주석(폭 실측).
                    // 잎 뷰라 이 섹션이 매초 다시 돌아도 칩은 자기 값(지갑 응답 여부 · 연속 일수)이 바뀔 때만 다시 그린다.
                    HeaderStreakChip(store: store)
                    Spacer(minLength: 4)
                    // 맥 셋째 판(인계 §4-3-1 3): 끝의 'N%'를 뺐다 — 막대가 같은 말을 한다.
                    // 2026-09-10 — 이 줄에 있던 [설정]·[미니게임]·[내 기록] 세 버튼은 오른쪽 세로 레일
                    // (CheckMenuSideRail)로 옮겼다. 셋 다 **화면 이동**이고, 이 줄은 원래 그 셋이 갈 곳이
                    // 없어서 쓰던 넘침 자리였다("남는 곳이 이 캡션 행이고" — 옛 주석). 사용자 지적이 정확히
                    // 그 대가를 짚었다: "너무 작고(18pt) 위치도 왜 저기 있는지 모르겠어."
                    //
                    // **연필만 남긴다.** 연필은 화면 이동이 아니라 **이 줄이 보여 주는 값(주간 목표)을 고치는
                    // 맥락 버튼**이다. 레일로 옮기면 "무엇의 목표인지" 말해 주는 문맥에서 떨어져 나온다.
                    // 참여코드 키 버튼이 팀 카드 헤더에 남는 것과 같은 기준이다.
                    //
                    // 주간 목표는 팀원 누구나 바꿀 수 있다 — 캡션 % 옆 작은 연필로 편집 행을 연다.
                    // 표준 IconButton(27pt)은 caption2 행 높이를 홀로 키워 캡션 줄 간격이 어색해지므로,
                    // 캡션 높이에 맞춘 소형(18pt) 버튼을 쓴다.
                    if canEditGoal {
                        HeaderCaptionIconButton(icon: "pencil", help: "주간 목표 수정", isActive: isEditingGoal) {
                            toggleEditing()
                        }
                    } else if let personalHours {
                        PersonalGoalCaptionTag(hours: personalHours)
                    }
                }
                // 연필이 없는 줄(그룹원 — PR-04)도 연필 줄과 같은 높이(18pt)를 지킨다 — 그룹을 바꿀 때 헤더가 튀지 않게.
                .frame(minHeight: canEditGoal ? nil : 18)
            }
            if isEditingGoal, canEditGoal {
                goalEditor
            }
        }
    }

    /// 고리가 내 목표일 때 연필 자리의 작은 표(A48 12-08). 글은 공용 `WeeklyGoalText.personalCaption`("내 목표 · 주 N시간")을
    /// 말풍선 · 읽어 주기로 싣고, 줄에는 '내 목표'만 — 캡션 줄 폭(292pt)을 연필(18pt)보다 크게 늘리지 않으려고.
    private struct PersonalGoalCaptionTag: View {
        let hours: Int

        var body: some View {
            Text("내 목표")
                .font(.caption2)
                .foregroundStyle(CheckTheme.accent)
                .lineLimit(1)
                .fixedSize()
                .frame(height: 18)
                .checkTooltip(WeeklyGoalText.personalCaption(hours))
                .accessibilityLabel(WeeklyGoalText.personalCaption(hours))
        }
    }

    // 스테퍼(1~168) + 저장 버튼. 저장은 스토어 RPC 로 위임하고, 성공했을 때만 편집 행을 닫는다.
    @ViewBuilder
    private var goalEditor: some View {
        VStack(spacing: 8) {
            // 맥 셋째 판(인계 §4-3-4): 줄을 더하지 않고 편집 칸 이름으로 '그룹원 모두에게 적용'을 말한다(그룹 목표일 때).
            WeeklyGoalStepper(hours: $editingHours,
                              title: store.showsGroupScreens ? "그룹원 모두의 주간 목표" : "주간 목표")
            AuthButton(title: "목표 저장", icon: "checkmark.circle.fill", prominent: true) {
                saveGoal()
            }
            .disabled(!store.canSync)
        }
    }

    // 편집을 여는 순간 현재 목표(시간)로 스테퍼를 맞춰, 팀원이 방금 바꾼 최신 목표에서 이어 편집하게 한다.
    private func toggleEditing() {
        if !isEditingGoal {
            editingHours = Self.hours(from: store.teamGoalSeconds)
        }
        store.isEditingWeeklyGoal.toggle()
    }

    // 저장 성공 시에만 편집 행을 닫는다(실패 시 입력값을 유지해 바로 재시도할 수 있게 한다).
    private func saveGoal() {
        let hours = editingHours
        Task { @MainActor in
            if await store.updateTeamGoal(hours: hours) {
                store.isEditingWeeklyGoal = false
            }
        }
    }

    // 초 단위 목표를 스테퍼 범위(1~168시간)로 클램프한 시간값.
    private static func hours(from goalSeconds: Int) -> Int {
        max(1, min(168, goalSeconds / 3600))
    }
}

// MARK: - Header streak chip (v0.3.56)

/// 헤더 카드의 연속 근무 칩(v0.3.56). 사장님 지시(2026-10-16): "연속 근무일수는 [헤더 카드] 여기에 뜨게끔 밖으로 빼줘.
/// 연속 0일 근무! 이런식으로." — 예전엔 울트라 화면의 "연속 출근" 줄(콕찌르기 → 잔량 배지 → 울트라)에서만 보였다.
///
/// ★ **자리: 상태 글자("근무중") 옆이 아니라 주간 목표 캡션 줄**이다. 렌더 실측(헤더 카드 안쪽 폭 292pt):
///   윗줄은 마스코트 46 + 간격 12 + [글자 열] + 간격 12 + Spacer 8 + 간격 12 + [근무 종료] 알약 96 이라 글자 열에 남는 폭이
///   **106pt** 다. 상태 글자 + 간격 6 + 칩이 필요한 폭은 "근무중"(29) + 칩 3일(72) = 107 · "근무종료"(38.5) + 72 = 116.5 ·
///   "동기화 대기"(51) + 칩 999일(86) = 143pt 로 **평소 경우부터** 넘친다 — 그 줄에 두면 알약이 밀리거나 상태 글자가 두 줄이 된다.
///   타이머 아래에 새 줄로 두면 글자 열(상태 14 + 3 + 타이머 20.5 = 37.5)이 마스코트(46)보다 높아져 헤더가 +7.5pt 자란다 —
///   창 700pt 예산을 실측 상수로 쥔 패널들(캐릭터·상점 격자 — 안전 여유 5pt)이 그 순간 넘친다.
///   캡션 줄은 높이를 1pt 도 안 더한다(칩 캡슐 17pt < 연필 18pt). 폭(칩은 바탕 캡슐 여백 12pt 포함 — 3일 84 · 99일 91 · 999일 98pt):
///   평소(주간 글자 "이번 주 99시간 59분 / 60시간" + 99일)까지는 제 크기로 들어간다. 그보다 넘치는 극단(168시간 주 + 999일 —
///   주간 글자 137 + 칩 98 + "100%" 29.5 + 연필 18 + 간격 16 + Spacer 4 = 302.5 > 292)에서는 **칩이 먼저 양보한다**
///   (주간 글자 · 퍼센트 1 > 칩 0.5 > Spacer 0 — 칩 글자만 0.8배까지 줄어든다. 렌더 실측 98 → 87.5pt) — 주간 글자 · 퍼센트 · 연필은
///   그대로다(V0356HeaderStreakTests.widthTouchesNothingElse).
///
/// ★ **바탕 캡슐**(v0.3.56 검토 수리): 맨 글자로 두었을 때 주간 문장 끝("60시간")에서 낱말 간격 하나 뒤에 서서 한 문장으로
///   읽혔다 — 앱의 칩 관용구(틴트 캡슐)로 갈라 놓는다(`HeaderStreakChipLabel`). 자리(상태 글자 옆 → 캡션 줄)는 위 실측으로
///   설계서와 달라진 것이라 사장님 확인이 남아 있다.
///
/// ★ **지갑이 한 번이라도 답한 뒤에만** 그린다(`missionsLoaded` — 로그아웃에서 내려간다). 아직 안 물어본 사람에게
///   "연속 0일"이라고 말하면 그건 만들어 낸 사실이다(잔량을 모를 때 0 이 아니라 "—"를 그리는 것과 같은 규약).
///
/// 잎 뷰다 — 이 칩은 시계를 읽지 않는다(연속 일수는 지갑 응답 때만 바뀐다). 매초 도는 `HeaderGoalSection` 안에 서도
/// 자기 값이 안 바뀌면 다시 그려지지 않는다.
struct HeaderStreakChip: View {
    let store: WorkTimerStore

    var body: some View {
        if store.missionsLoaded {
            HeaderStreakChipLabel(days: store.streakDays)
        }
    }
}

/// 칩의 그림(값만 받는다 — 렌더 테스트가 폭을 재는 단위). 불꽃은 [근무 종료] 알약과 같은 주황→빨강 그라디언트다
/// (`CheckTheme.stopGradient`). `CheckTheme.pending`(주황)을 쓰지 않는 이유: 그 색은 '대기'라는 뜻이 박혀 있고, 바로 윗줄의
/// 상태 글자가 동기화 대기일 때 그 색이 된다 — 같은 색이면 두 사실이 하나로 읽힌다.
struct HeaderStreakChipLabel: View {
    let days: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: HeaderStreakCopy.icon)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(CheckTheme.stopGradient)
            Text(HeaderStreakCopy.text(days))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // ★ **세로로는 줄지 않는다.** `minimumScaleFactor` 는 폭만이 아니라 **높이** 제안에도 반응한다 — 레일이 창 높이를
                //   정하는 화면(1인 팀 · 미션 화면 …)에서는 본문 열이 자연 높이보다 큰 높이를 받아 VStack 이 나눠 주는데, 그때
                //   헤더 카드가 자연 높이보다 조금 작은 몫을 받으면 이 글자가 그 몫에 맞춰 0.82배로 줄었다(렌더 실측 72 → 59pt).
                //   세로를 고정하면 칩은 헤더를 줄일 수 있는 자리가 아니게 되고, 폭이 모자랄 때만 줄어든다.
                .fixedSize(horizontal: false, vertical: true)
        }
        // 바탕 캡슐(v0.3.56 검토 수리). 맨 글자로 두었더니 앞 문장("…/ 60시간")에서 낱말 간격 하나(4pt) 뒤에 테두리 없이 서서
        // "이번 주 42시간 54분 / 60시간 🔥 연속 3일 근무!" 한 문장으로 읽혔다. 이 앱의 칩 관용구(미션 줄의 "가득" · "대기" 칩 —
        // 가로 6 · 세로 2 · 틴트 0.16)를 그대로 쓰고, 틴트는 불꽃과 같은 주황→빨강이다. 높이는 13 + 4 = 17pt 로 캡션 줄(연필 18pt)
        // 안이라 헤더가 자라지 않는다.
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(CheckTheme.stopGradient).opacity(0.16))
        // 우선순위가 **주간 글자 · 퍼센트(1)와 Spacer(0) 사이**인 이유: 남는 폭을 Spacer 보다 먼저 받는다. 그래도 모자라면
        // 칩 글자만 0.8배까지 줄어든다 — 주간 글자 · 퍼센트는 그대로다(캡슐 여백 12pt 를 더한 뒤로는 168시간 주 같은 극단에서
        // 실제로 줄어든다 — `HeaderStreakChip` 주석의 폭 실측).
        .layoutPriority(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HeaderStreakCopy.accessibilityLabel(days))
    }
}

// 여기 있던 `TodoToggleControl`(할 일 on/off 버튼의 아이콘·문구·동작 계약)은 v0.2.32 에 사라졌다.
// 스위치가 설정 창(`CheckSettingsView` — "캐릭터를 눌러 할 일 열기")으로 이사하면서 팝오버 호출부가
// 0이 됐고, 그쪽은 토글이라 press(toggle) 가 아니라 `store.setTodoEnabled(_:)` 를 직접 쓴다.
// 그 문구가 지켜야 할 것(껐을 때 캐릭터가 어떻게 되는지를 말할 것 · 내부 용어 "아파하기"를 사용자
// 문구로 새어 보내지 말 것)은 사라지지 않았다 — 설정 창 소스를 읽는
// `todoSwitchWordingStillCoversBothStatesAtItsNewHome`(CheckMenuRenderTests) 이 이어받았다.

/// 헤더 목표 캡션 행 전용 소형 아이콘 버튼(18pt). 캡션(caption2) 행 높이를 키우지 않으면서 hover 배경과
/// 툴팁으로 버튼임을 드러낸다 — 표준 IconButton(27pt)을 쓰면 이 행만 세로로 부풀어 배치가 어색해진다.
/// 목표 수정(연필)과 내 기록(그래프)이 같은 행에 나란히 서므로 아이콘/툴팁만 갈아 끼우는 공용 버튼으로 둔다.
private struct HeaderCaptionIconButton: View {
    let icon: String
    let help: String
    /// accent 로 물들일지. 이 행에서 accent 는 **"지금 켜져 있다"**는 뜻이므로, 상태가 없는 단순 진입
    /// 버튼(설정 창 열기)은 기본값(false)을 그대로 쓴다 — 늘 켜진 색은 상태 신호를 죽인다.
    var isActive: Bool = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isActive || hovering ? CheckTheme.accent : CheckTheme.secondaryText)
                .frame(width: 18, height: 18)
                .background(
                    Circle().fill(Color.white.opacity(hovering ? 0.14 : 0.06))
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .checkTooltip(help)
    }
}

// MARK: - Team card

/// 목록 패널의 '스크롤 없이 보여 주는 최대 행수'를, 목록 위쪽 선택 요소(배너 1개 + 토큰 소모량 행)가 먹은
/// 높이만큼 줄이는 공용 계산(순수 함수 — 결정적 검증 지점).
///
/// 팝오버 창은 위 모서리가 메뉴바 아래에 고정돼 아래로만 자란다(CheckWindowAnchor). 그래서 상한(700pt)을
/// 넘긴 만큼은 화면 아래로 잘려 푸터(로그아웃/앱 종료)와 패널 하단에 손이 닿지 않는다. 각 패널의 기본 상한
/// (maxVisibleRows)은 '배너도 토큰 행도 없는 상태'로 맞춰 둔 값이라, 그 위에 무언가 얹히면 얹힌 높이를
/// 행 단위로 환산해 그만큼 목록을 줄이는 것이 유일한 레버다 — 줄어든 행은 사라지지 않고 스크롤로 밀린다.
enum ListRowBudget {
    /// 아무리 좁아도 이 행수는 남긴다(목록이 목록으로 보이도록).
    static let minVisibleRows = 2

    static func visibleRows(
        maxVisibleRows: Int,
        rowHeight: CGFloat,
        rowSpacing: CGFloat,
        extraChromeHeight: CGFloat
    ) -> Int {
        guard extraChromeHeight > 0 else { return maxVisibleRows }
        let unit = rowHeight + rowSpacing
        guard unit > 0 else { return maxVisibleRows }
        // 올림: 한 행보다 작게 먹었어도 한 행은 양보해야 상한 안에 확실히 들어간다.
        let drop = Int((extraChromeHeight / unit).rounded(.up))
        return max(minVisibleRows, maxVisibleRows - drop)
    }
}

/// 팀 카드 헤더에서 팀 이름(Text)에 남는 유연 폭 예산(순수 계산 — 결정적 검증 지점).
///
/// 헤더는 `[팀 이름][Spacer][N명 근무중 칩][아이콘 버튼…]` 한 줄이고 본문 열 폭은 316 고정이다. 이름만 유연
/// 요소라, 오른쪽에 버튼을 하나 더할 때마다 이름이 27+8pt 씩 먼저 잘린다(lineLimit(1)). v0.2.11 초안이
/// 여기에 네 번째 버튼('내 기록')을 세워 "아잉체크 개발팀"이 "아잉…"으로 잘렸던 회귀를 상수로 못 박아 둔다.
///
/// **2026-09-10: 버튼이 3개(참여코드·콕찌르기·팀별 현황) → 1개(참여코드)로 줄었다.** 화면 이동 두 개가
/// 오른쪽 세로 레일로 옮겨 갔기 때문이다. 값을 지우지 않고 남기는 이유는 이 예산이 **버튼 수를 인자로 받는
/// 계산**이라서다 — 줄어든 사실은 계산 결과(아래)로 증명되고, 늘리려는 사람이 그 대가를 다시 잴 수 있다.
///   · 버튼 3개(2026-09-09까지): 292 − 88 − 81 − 32 − 6 = 85pt → 85/(13×0.75) = 8자
///   · 버튼 1개(지금):          292 − 88 − 27 − 16 − 6 = 155pt → 155/(13×0.75) = 15자
/// 8자 → 15자. "아잉체크 개발팀"(8자)이 축소 없이도 넉넉히 들어간다.
///
/// **2026-12-06 그룹 모드(0.4.3 그룹 사진 보기 — CONTRACT §8-2 ② · §8-3 ⑩)**: 이름 ▾ 단추 안 이름 앞에 그룹 표지(16pt + 간격 4)가 선다.
///   · 키 + [대화방] + [설정] ≈ 버튼 3개 → 85pt, 표지 20pt 를 빼면 65pt → 65/(13×0.75) = 6자(14pt 표지면 67pt — 역시 6자. 추측 셈 — 지금 모형 그대로).
///   · 모형에 ▾(9pt 글자 + 간격 4 + 안쪽 여백 5)가 없어 실제 이름 몫은 약 17pt 적다 — 긴 이름은 목록(▾)에서 전체가 보인다.
enum TeamHeaderWidthBudget {
    /// 본문 열 316 - 팀 카드 panelStyle padding 12*2. (316 은 예전 팝오버 340 − 바깥 padding 12×2 와
    /// 같은 값이다 — 창은 414 로 넓어졌지만 **본문 열은 1pt 도 안 넓혔다**. CheckMenuView.contentColumnWidth 참고.)
    static let contentWidth: CGFloat = 316 - 12 * 2
    /// "N명 근무중" 칩의 대략 폭(두 자리 인원까지 여유 있게 본다).
    static let countChipWidth: CGFloat = 88
    /// IconButton 지름과 HStack 간격.
    static let iconButtonWidth: CGFloat = 27
    static let spacing: CGFloat = 8
    /// Spacer(minLength:).
    static let spacerMinWidth: CGFloat = 6
    /// subheadline(13pt) 볼드 한글 한 글자의 대략 폭.
    static let koreanGlyphWidth: CGFloat = 13
    /// minimumScaleFactor — 잘리기 전에 이 배율까지 줄여 본다.
    static let minimumScaleFactor: CGFloat = 0.75
    /// 그룹 모드 이름 ▾ 단추 안 그룹 표지 한 변(16 · 줄이면 14 — CONTRACT §8-3 ⑩ 두 값 밖으로 가지 않는다)과 표지 · 이름 사이 간격.
    /// 표지 뷰(`GroupNamePickerButton`)가 이 상수를 그대로 읽는다 — 14 로 바꿀 때 이 한 값만 고친다.
    static let groupBadgeWidth: CGFloat = 16
    static let groupBadgeSpacing: CGFloat = 4

    /// 아이콘 버튼 N개일 때 팀 이름에 남는 폭(pt). `groupBadge` 면 이름 앞 그룹 표지 몫을 뺀다.
    static func nameWidth(iconButtonCount: Int, groupBadge: Bool = false) -> CGFloat {
        let buttons = CGFloat(iconButtonCount) * iconButtonWidth
        // 간격 개수 = [이름][Spacer][칩][버튼…] 사이의 틈 = 버튼 수 + 1.
        let gaps = CGFloat(iconButtonCount + 1) * spacing
        let badge = groupBadge ? groupBadgeWidth + groupBadgeSpacing : 0
        return contentWidth - countChipWidth - buttons - gaps - spacerMinWidth - badge
    }

    /// 그 폭에 말줄임 없이 들어가는 한글 글자 수(최소 축소 배율 반영).
    static func fittingKoreanGlyphs(iconButtonCount: Int, groupBadge: Bool = false) -> Int {
        let width = nameWidth(iconButtonCount: iconButtonCount, groupBadge: groupBadge)
        guard width > 0 else { return 0 }
        return Int(width / (koreanGlyphWidth * minimumScaleFactor))
    }
}

/// 팀원 행에서 이름(Text)에 남는 유연 폭 예산(순수 계산 — 결정적 검증 지점).
///
/// **실제 구조는 `[아바타][VStack{이름줄, 상세줄, 보조줄?}][Spacer][프레즌스 칩]` 이다**
/// (CheckComponents.swift TeamMemberRow). 이름은 상세줄과 같은 VStack 을 공유하므로 여기 계산하는 것은
/// 그 VStack 에 남는 폭이고, 이름줄은 그 안에서 편집 배지와 다시 나눠 쓴다. 별명 최대 길이(12자)를
/// 정한 근거가 바로 이 계산이므로, 배지를 더하거나 칩 문구를 늘리면 이 상수와 회귀 테스트를 함께 고친다.
enum MemberRowNameWidthBudget {
    /// 본문 열 316 - 팀 카드 panelStyle padding 12*2 = 292. (창은 2026-09-10 에 414 로 넓어졌지만
    /// 본문 열은 예전 팝오버(340 − 바깥 12×2)와 같은 316 그대로다 — 넓어진 것은 창이지 본문이 아니다.)
    static let contentWidth: CGFloat = 316 - 12 * 2
    /// 아바타 지름. TeamMemberRow.textColumnInset 의 26 과 같은 값이다.
    static let avatarWidth: CGFloat = 26
    /// 같은 줄의 HStack(spacing: 10).
    static let hstackSpacing: CGFloat = 10
    /// Spacer(minLength: 6).
    static let spacerMinWidth: CGFloat = 6
    /// PresenceChip 최장 문구("연결 끊김") 기준 폭. **이 값을 바꿀 땐 PresenceChip 정의를 함께 본다.**
    static let presenceChipWidth: CGFloat = 73
    static let editBadgeWidth: CGFloat = 18
    static let editBadgeSpacing: CGFloat = 4
    /// subheadline(13pt) semibold 한글 한 글자의 대략 폭.
    static let koreanGlyphWidth: CGFloat = 13
    /// minimumScaleFactor — 말줄임보다 먼저 이 배율까지 줄여 본다(팀 헤더 0.75 와 같은 관례).
    static let minimumScaleFactor: CGFloat = 0.8

    static func nameWidth(hasEditBadge: Bool) -> CGFloat {
        let badge = hasEditBadge ? editBadgeWidth + editBadgeSpacing : 0
        return contentWidth - avatarWidth - hstackSpacing - badge - spacerMinWidth - presenceChipWidth
    }

    /// 그 폭에 말줄임 없이 들어가는 한글 글자 수(최소 축소 배율 반영).
    static func fittingKoreanGlyphs(hasEditBadge: Bool) -> Int {
        let width = nameWidth(hasEditBadge: hasEditBadge)
        guard width > 0 else { return 0 }
        return Int(width / (koreanGlyphWidth * minimumScaleFactor))
    }
}
// 실측 근거: 내 행(배지 있음) 292-26-10-22-6-73 = 155pt → 155/(13*0.8) = 14자 ≥ 12 ✓
//          남의 행(배지 없음) 292-26-10-6-73 = 177pt → 17자 ✓

private struct TeamPanel: View {
    // store 를 통째로 받아 대부분의 값을 파생 읽기한다. 초단위(displayNow) 의존은 잎 뷰로 격리하므로
    // 본체는 displayNow 를 읽지 않는다 — 매초 재정렬/재계산이 사라진다.
    // @Bindable 이 아니라 let 인 이유: 여기서 쓰던 유일한 쓰기 바인딩($store.displayNameDraft)이
    // 별명 편집과 함께 설정 창으로 옮겨 갔다. 읽기만 하는 지금은 @Bindable 이 붙을 자리가 없다.
    let store: WorkTimerStore
    // 스냅샷 전용: 참여코드 인라인 행이 펼쳐진 상태로 그린다(키 버튼 클릭을 대신). 앱은 false.
    var previewCodeRevealed: Bool = false
    // 목록 위쪽에서 배너/토큰 행이 먹은 높이(pt). 그만큼 무스크롤 표시 행수를 줄여 창 상한을 지킨다.
    var extraChromeHeight: CGFloat = 0
    // 스냅샷 전용: 초과 리스트를 ScrollView 대신 클립으로 그린다(ImageRenderer 육안 확인용). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false

    // 키 버튼으로 토글하는 참여코드 인라인 노출 상태. 스냅샷은 previewCodeRevealed 로 시드된다.
    @State private var showsInviteCode: Bool
    // 그룹 고르기 목록(이름 ▾ — 12-01)이 펼쳐져 있는가. 스냅샷은 previewGroupPickerOpen 으로 시드된다.
    @State private var groupPickerOpen: Bool

    init(
        store: WorkTimerStore,
        previewCodeRevealed: Bool = false,
        extraChromeHeight: CGFloat = 0,
        clipsOverflowInsteadOfScroll: Bool = false,
        previewGroupPickerOpen: Bool = false
    ) {
        self.store = store
        self.previewCodeRevealed = previewCodeRevealed
        self.extraChromeHeight = extraChromeHeight
        self.clipsOverflowInsteadOfScroll = clipsOverflowInsteadOfScroll
        _showsInviteCode = State(initialValue: previewCodeRevealed)
        _groupPickerOpen = State(initialValue: previewGroupPickerOpen)
    }

    /// 그룹 모드 홈이면 이름이 그룹 고르기 단추(▾)이고 첫 줄 오른쪽에 [대화방] · [설정]이 선다(12-01). legacy 는 지금 그대로.
    private var showsGroupPicker: Bool { store.showsGroupSwitcher }

    // 참여코드를 보유(소속 팀원이면 로드됨)했을 때 키 버튼/인라인 행을 노출한다 — owner 뿐 아니라 팀원 누구나.
    // 그룹 모드에서는 이 칸이 고른 그룹의 초대 코드 거울이다(꺼낼 수 있는 사람에게만 값이 온다 — 계약 §3-2).
    private var canRevealCode: Bool {
        store.myTeamInviteCode != nil
    }

    /// 코드 이름 — 지금은 "참여코드", 그룹 화면 문이 열리면 "초대 코드"(DV-09).
    private var codeLabel: String {
        store.showsGroupScreens ? GroupScreenCopy.inviteCodeLabel : "참여코드"
    }

    var body: some View {
        VStack(spacing: 12) {
            // 헤더 폭 예산(TeamHeaderWidthBudget)의 실물이다. 버튼을 하나 더하거나 장식을 되살리면 팀 이름이
            // 먼저 잘리므로(4자 팀이 "아잉…"), 여기 구성을 바꿀 때는 그 순수 계산과 회귀 테스트도 함께 고쳐야 한다.
            // v0.2.11 정정: 장식용 person.2.fill 아이콘(25pt)을 걷어내고 개인용 '내 기록' 버튼은 헤더 카드(내 근무 박스)로
            // 옮겨, 팀 이름이 v0.2.10 보다 넓은 폭을 되찾았다. 남는 버튼은 전부 팀/전체 화면 전환용이다.
            HStack(spacing: 8) {
                if showsGroupPicker {
                    // 그룹 이름 = 그룹 고르기(12-01 대표 "밑에 소마 라고 나와있는 부분이 그냥 그룹 선택창이 되게끔"). 누르면 아래로 목록.
                    // 이름 앞에 고른 그룹의 표지(0.4.3 그룹 사진 보기 — 폭은 TeamHeaderWidthBudget.groupBadgeWidth 만큼 이름에서 뺀다).
                    GroupNamePickerButton(name: store.teamName, isOpen: $groupPickerOpen, photoURL: GroupPhoto.url(path: store.selectedGroup?.photoPath),
                                          badge: store.groupPickerBadge)
                } else {
                    Text(store.teamName)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        // 그래도 긴 이름(공백 포함 8자 이상)은 잘리기 전에 먼저 줄여 본다 — 말줄임보다 식별이 우선.
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 6)
                // "N명 근무중" 카운트는 presence(now:) 파생이라 잎 뷰로 격리(본체가 매초 무효화되지 않게).
                TeamWorkingCountChip(store: store)
                if canRevealCode {
                    IconButton(
                        icon: showsInviteCode ? "key.fill" : "key",
                        help: showsInviteCode ? "\(codeLabel) 숨기기" : "\(codeLabel) 보기",
                        tint: showsInviteCode ? CheckTheme.accent : CheckTheme.secondaryText
                    ) {
                        showsInviteCode.toggle()
                    }
                }
                // 지난 그룹 칩 줄 오른쪽 [대화방] · [설정](12-01 — 칩 줄을 없애며 여기로). [+] 는 이름 ▾ 목록 맨 아래 '+ 그룹'.
                if showsGroupPicker {
                    GroupCardHeaderButtons(store: store)
                }
                // 2026-09-10 — [콕찌르기]·[팀별 현황]은 오른쪽 세로 레일로 옮겼다(둘 다 화면 이동).
                // **참여코드 키만 남는다**: 그건 이 카드가 말하는 팀의 코드를 여는 맥락 버튼이라,
                // 레일로 보내면 "어느 팀의 코드인지" 말해 주는 문맥에서 떨어져 나온다.
                // 버튼이 3→1로 줄어 팀 이름 폭이 늘었다 — TeamHeaderWidthBudget 주석을 함께 읽어라.
            }
            // 남은 버튼 하나(참여코드 키)는 **조건부**라, 코드가 아직 안 실린 첫 팝오버에서는 이 줄에
            // 27pt 요소가 하나도 없어 헤더가 6pt 주저앉는다. 그 상태로 코드가 도착하면 창 높이가 6pt 튄다.
            // 예전엔 상시 버튼(콕찌르기·팀별 현황)이 높이를 붙잡고 있어서 없던 문제다 — 최소 높이로 대신 붙잡는다.
            .frame(minHeight: 27)
            // 참여코드 인라인 행은 헤더 아래에만 나타나 상단 앵커 원칙(아래로만 성장)을 지킨다.
            if canRevealCode, showsInviteCode, let inviteCode = store.myTeamInviteCode {
                // 그룹 모드면 [링크 복사]가 큰 단추, 코드는 옆 작은 ⧉(맥 셋째 판 §3 p4 — 설명 글은 더하지 않는다).
                InviteCodeInlineRow(code: inviteCode, label: codeLabel, link: store.selectedGroupInviteLink)
            }
            // 그룹 사진 띠(0.4.5 — 사진 필수 · 공통 §3): 그룹장 · 부그룹장 · 사진 문 열림 · 사진 없을 때만. 높이는 목록 예산에서 뺀다
            // (`listExtraChromeHeight` 의 `GroupPhotoBandLayout.reserve` — 같은 술어 `groupPhotoBand`).
            if showsGroupPicker, let band = store.groupPhotoBand {
                GroupPhotoBandView(store: store, band: band)
            }
            // 내 진행률은 헤더(내 박스)로 옮겼고, 팀원 각자의 진행률 바는 각 팀원 행 밑에 붙는다 — 단독 게이지 없음.
            PanelDivider()
            memberList
        }
        .padding(12)
        // 그룹 고르기 목록(12-01) — 카드 위에 겹쳐 이름 바로 아래로 펼친다(창을 새로 띄우지 않는다). 목록 밖 어디를 눌러도 접힌다
        // (투명 덮개가 카드 전체를 받는다 — 이름 ▾ 를 다시 눌러도 덮개가 받아 접힌다). 카드 높이 · 창 높이는 그대로다.
        .overlay(alignment: .topLeading) {
            if showsGroupPicker, groupPickerOpen {
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.001)
                        .contentShape(Rectangle())
                        .onTapGesture { groupPickerOpen = false }
                    GroupPickerList(
                        entries: store.groupPickerEntries,
                        waiting: store.groupPickerWaitingEntries,
                        onPick: { teamID in
                            groupPickerOpen = false
                            Task { @MainActor in await store.pickGroupFromPicker(teamID) }
                        },
                        onAdd: {
                            groupPickerOpen = false
                            store.openGroupHubFromPicker()
                        },
                        // 다른 그룹 '요청 N ›' → 그 그룹 설정(맥 셋째 판 §4-3-3 1) · 기다림 [거두기](§4-3-3 3).
                        onOpenRequests: { teamID in
                            groupPickerOpen = false
                            Task { @MainActor in await store.openGroupRequestsFromPicker(teamID) }
                        },
                        onCancelRequest: { teamID in
                            Task { @MainActor in await store.submitCancelJoinRequest(teamID: teamID) }
                        },
                        cancelEnabled: !store.groupState.actionInFlight
                    )
                    // 가입 결과('들어왔어요' · '들어가지 못했어요')는 한 번 — 목록을 접으면 지운다.
                    .onDisappear { store.acknowledgePickerJoinOutcomes() }
                    .padding(.top, GroupPickerLayout.topOffset)
                    .padding(.leading, 8)
                }
            }
        }
        // 팀 카드 높이는 콘텐츠(멤버 리스트 포함)에 맞춘다 — 팝오버를 키우는 채우기는 없다. 다만 레일이 창 높이를 정하는
        // 짧은 화면(0~1인 팀)에서는 남는 자리를 **바탕만** 받아 푸터 바로 위까지 닿는다(v0.3.56 — `pagePanelStyle` 주석).
        .pagePanelStyle()
    }

    // 행 사이 간격. 리스트 총 높이(팀원 수 비례) 계산에도 쓴다.
    private static let rowSpacing: CGFloat = 10
    // 스크롤 없이 그대로 보여 주는 최대 행 수. 이 수까지는 팀원 수에 비례해 자라고, 초과하면 이 높이로 고정 후 스크롤.
    // 행 높이가 48→58(행마다 목표 바 수납)으로 커져 7행이면 창이 700pt 상한을 넘으므로(731pt) 6으로 내린다.
    static let maxVisibleRows = 6

    // 배너/토큰 행이 먹은 높이를 반영한 실제 무스크롤 표시 행수(기본은 maxVisibleRows).
    private var visibleRows: Int {
        ListRowBudget.visibleRows(
            maxVisibleRows: Self.maxVisibleRows,
            rowHeight: CheckTheme.memberRowHeight,
            rowSpacing: Self.rowSpacing,
            extraChromeHeight: extraChromeHeight
        )
    }

    // 표시할 행 개수(빈 팀은 안내용 1행).
    private var rowCount: Int {
        sortedMembers.isEmpty ? 1 : sortedMembers.count
    }

    // 멤버 리스트 높이 = 팀원 수 비례. visibleRows까지는 rowHeight*count 그대로 자라고(스크롤 없음),
    // 초과하면 그 높이로 고정하고 ScrollView로 스크롤한다(창 높이 상한).
    @ViewBuilder
    private var memberList: some View {
        let visibleRows = visibleRows
        let capHeight = Self.listContentHeight(rowCount: visibleRows)
        if rowCount <= visibleRows {
            rows.frame(maxWidth: .infinity, alignment: .top)
        } else if clipsOverflowInsteadOfScroll {
            // 스냅샷 전용: 보이는 첫 visibleRows행만 클립해 그린다(ScrollView는 ImageRenderer가 못 그림).
            rows.frame(maxWidth: .infinity, alignment: .top)
                .frame(height: capHeight, alignment: .top)
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                rows.frame(maxWidth: .infinity)
            }
            .frame(height: capHeight)
        }
    }

    // 각 행은 memberRowHeight 상수로 고정 — 보조줄("마지막 확인 N분 전") 유무와 무관하게 동일 높이.
    // 행 내부의 시간/프레즌스는 displayNow 파생이라 TeamMemberLiveRow 잎 뷰가 읽는다(본체는 정렬만 담당).
    @ViewBuilder
    private var rows: some View {
        let myUserID = store.session?.userID
        VStack(spacing: Self.rowSpacing) {
            if sortedMembers.isEmpty {
                TeamMemberRow(name: store.rosterFallbackName,
                              presence: .offWork, primaryDetail: store.syncMessage)
                    .frame(height: CheckTheme.memberRowHeight)
            } else {
                ForEach(sortedMembers) { member in
                    let isMe = myUserID != nil && member.id == myUserID
                    // 별명 편집 진입(연필 배지 → 인라인 편집 행)이 여기 있었다. 설정 창의 "별명" 행이
                    // **별명의 단일 거처**가 되면서 통째로 걷어냈다 — 같은 값을 두 군데서 고칠 수 있으면
                    // 쿨타임(주 1회)·중복 검사 같은 서버 규칙 앞에서 두 화면의 안내가 언젠가 어긋난다.
                    // 이름 자체는 그대로 보인다(행이 없어진 게 아니라 편집 진입만 없어졌다).
                    TeamMemberLiveRow(
                        store: store,
                        member: member,
                        teamGoalSeconds: store.teamGoalSeconds,
                        isMe: isMe,
                        onPickAvatar: isMe ? { store.updateAvatar(imageData: $0) } : nil,
                        // 사람 프로필 카드(2026-12-05) — 줄을 누르면 이 화면 위에 카드가 선다(내 줄의 얼굴은 사진 고르기 그대로).
                        onOpenProfile: {
                            store.openPersonProfile(
                                userID: member.id, at: .screen(.home),
                                seed: PersonProfileSeed(name: member.name, avatarURL: member.avatarURL)
                            )
                        }
                    )
                    // 행 높이는 계속 상수로 고정한다 — 목록 총 높이가 내용에 따라 흔들리면 창이 700pt 상한을 넘는다.
                    .frame(height: CheckTheme.memberRowHeight)
                }
                // 그룹을 만든 직후 나 혼자 — 내 줄 아래 한 줄 '아직 나 혼자예요 [링크 복사]'(맥 셋째 판 §4-3-3 4).
                // 줄이 하나뿐일 때만이라 높이 상한(행 수 예산)에 닿지 않는다. 링크를 볼 수 있는 사람에게만(설정 초대 칸과 같은 값).
                if let soloLink = soloInviteLink(myUserID: myUserID) {
                    GroupSoloInviteRow(link: soloLink)
                }
            }
        }
    }

    /// 나 혼자인 그룹의 초대 링크(그룹 모드 · 그룹원이 나 하나 · 링크를 꺼낼 수 있음). 아니면 nil.
    private func soloInviteLink(myUserID: String?) -> String? {
        guard showsGroupPicker, sortedMembers.count == 1, let myUserID, sortedMembers.first?.id == myUserID else { return nil }
        return store.selectedGroupInviteLink
    }

    // 고정 행 높이·간격으로 계산한 리스트 총 높이(팀원 수 비례). 스크롤 상한(maxVisibleRows) 높이 산정에도 쓴다.
    static func listContentHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        return CGFloat(rowCount) * CheckTheme.memberRowHeight + CGFloat(rowCount - 1) * rowSpacing
    }

    private var sortedMembers: [TeamMemberStatus] {
        store.teamMembers.sorted { lhs, rhs in
            let lhsWorking = lhs.status == .working
            let rhsWorking = rhs.status == .working
            if lhsWorking != rhsWorking {
                return lhsWorking
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }
}

// MARK: - Team card live leaves (초단위 격리)

/// "N명 근무중" 카운트 칩. presence(now:) 파생이라 잎 뷰로 분리해 이 칩만 매초 무효화되게 한다.
private struct TeamWorkingCountChip: View {
    let store: WorkTimerStore

    var body: some View {
        let now = store.displayNow
        // 라이브 근무(activeWorking)만 집계한다. 연결 끊김은 제외. 그룹 모드는 보이기를 끈 사람 · 오래된 신호를 덧씌운 판정이다
        // (`displayPresence` — 켜는 날 전에는 `presence(now:)` 그대로).
        // 셋째 판 4-4-6 ② — 누르면 콕 목록이 [근무중] 칸 + 이 그룹 칩으로 열린다(근무 중인 사람을 보고 와서 다시 찾지 않게).
        TeamWorkingCountChipButton(
            count: store.teamMembers.filter { store.displayPresence(of: $0, now: now) == .activeWorking }.count,
            action: { store.openPokePanelFromHome() }
        )
    }
}

/// 내 주간 진행률 게이지. myLiveWeeklySeconds(=displayNow 파생)만 읽어 게이지만 무효화되게 한다.
private struct MyWeeklyGauge: View {
    let store: WorkTimerStore
    // 1인당 주간 목표시간(초). teams.weekly_goal_hours(store.teamGoalSeconds) — 팀 총합이 아니라 "각자 X시간".
    let teamGoalSeconds: Int

    var body: some View {
        TeamGoalGauge(
            goal: TeamWeeklyGoal(workedSeconds: store.myLiveWeeklySeconds, goalSeconds: teamGoalSeconds),
            workedLabelPrefix: "내 ",
            goalLabelPrefix: "각자 "
        )
    }
}

/// 팀원 한 행의 라이브 래퍼. store.displayNow 를 읽어 시간/프레즌스를 계산하고
/// TeamMemberRow 에 값으로 넘긴다 — presence(now:)를 행당 1회만 계산해 하위 파생에 재사용한다.
private struct TeamMemberLiveRow: View {
    let store: WorkTimerStore
    let member: TeamMemberStatus
    let teamGoalSeconds: Int
    let isMe: Bool
    var onPickAvatar: ((Data) -> Void)? = nil
    /// 사람 프로필 카드 열기(2026-12-05). 정지 · 근무 숨김 · 보통 세 갈래 모두 같은 문이다.
    var onOpenProfile: (() -> Void)? = nil
    // 별명 편집 진입(onBeginEditName) 통로가 여기 있었다. 설정 창이 별명의 단일 거처가 되면서 걷어냈다 —
    // TeamMemberRow 의 인자는 남아 있지만(그 파일은 이 작업의 소유가 아니다) 아무도 넘기지 않으므로
    // 연필 배지는 어느 행에도 그려지지 않는다.

    var body: some View {
        let now = store.displayNow
        if member.suspended {
            // 정지된 그룹원(G04b — 보드 줄 `suspended`, 내 줄은 변환이 늘 거짓으로 둔다): 이름 · 캐릭터 · 배지 + '정지'만, 근무 칸 없음.
            TeamMemberRow(
                name: member.name,
                userID: member.id,
                avatarURL: member.avatarURL,
                presence: .offWork,
                primaryDetail: "",
                isMe: false,
                presenceLabelOverride: GroupScreenCopy.suspendedChip,
                onOpenProfile: onOpenProfile
            )
        } else if store.groupRowOverlay(for: member.id, now: now)?.hidden == true {
            // 이 그룹에 근무를 안 보이는 사람(PR-02 · 차단 사이 · 정지 — 계약 §13-6 K): 이름만 남기고 근무 칸은 지어내지 않는다.
            TeamMemberRow(
                name: member.name,
                userID: member.id,
                avatarURL: member.avatarURL,
                presence: .offWork,
                // 맥 셋째 판(인계 §4-3-1 7): '근무 시간을 보이지 않아요' 줄은 '비공개' 알약 말풍선으로 — 줄에는 이름만.
                primaryDetail: "",
                isMe: isMe,
                onPickAvatar: isMe ? onPickAvatar : nil,
                presenceLabelOverride: GroupScreenCopy.hiddenChip,
                onOpenProfile: onOpenProfile,
                presenceHelp: GroupScreenCopy.hiddenWork
            )
        } else {
            liveRow(now: now)
        }
    }

    @ViewBuilder
    private func liveRow(now: Date) -> some View {
        // 그룹 모드는 보드 원본의 '오래된 신호'를 덧씌운다(`displayPresence` — 켜는 날 전에는 `presence(now:)` 그대로).
        let presence = store.displayPresence(of: member, now: now)
        let weekly = store.displayWeeklySeconds(of: member, now: now)
        let groupStale = store.groupRowOverlay(for: member.id, now: now)?.stale == true
        // 이 팀원의 1인당 목표 진행 비율(0~1 클램프). 라이브 주간 누적/목표 — displayNow 파생이라 이 잎 뷰가 읽는다.
        let goalFraction = TeamWeeklyGoal(
            workedSeconds: weekly,
            goalSeconds: teamGoalSeconds
        ).progress
        TeamMemberRow(
            name: member.name,
            userID: member.id,
            avatarURL: member.avatarURL,
            presence: presence,
            primaryDetail: Self.primaryDetail(member, presence: presence, now: now, weeklySeconds: weekly),
            meetsWeeklyGoal: groupStale
                ? (teamGoalSeconds > 0 && weekly >= teamGoalSeconds)
                : member.hasMetWeeklyGoal(goalSeconds: teamGoalSeconds, now: now),
            goalFraction: goalFraction,
            isMe: isMe,
            onPickAvatar: isMe ? onPickAvatar : nil,
            onOpenProfile: onOpenProfile,
            // 맥 셋째 판(인계 §4-3-1 6): 끊김 설명은 '연결 끊김' 알약 말풍선으로(예전엔 겹치는 주황 둘째 줄).
            // 그룹 보드의 오래된 신호는 시각을 안 준다(SF-03) — '마지막 확인 N분 전' 대신 시각 없는 한 줄.
            presenceHelp: groupStale ? GroupScreenCopy.staleSignal : Self.secondaryDetail(member, presence: presence, now: now)
        )
    }

    // 상태별 표시용 현재 세션 시간. active는 라이브 틱, stale은 마지막 신호에서 동결, off는 0.
    private static func displayCurrentSeconds(_ member: TeamMemberStatus, presence: MemberPresence, now: Date) -> Int {
        switch presence {
        case .activeWorking:
            return member.currentDurationSeconds(now: now)
        case .staleWorking(let frozen):
            return frozen
        case .offWork:
            return 0
        }
    }

    // 상태별 표시용 주간 누적. 항상 모델의 liveWeeklyDurationSeconds 를 쓴다 — stale 동결(마지막 신호 시각
    // 클램프)과 주 시작 클리핑을 모델이 모두 처리하므로, 뷰에서 weeklyDurationSeconds+frozen 을 다시 조립하면
    // 주 경계에서 모델 공식과 어긋난다(주 시작 이전 구간을 이중 계상해 2h 어긋남).
    private static func displayWeeklySeconds(_ member: TeamMemberStatus, presence: MemberPresence, now: Date) -> Int {
        member.liveWeeklyDurationSeconds(now: now)
    }

    /// `weeklySeconds`: 호출부가 이미 구한 주간 누적(그룹 보드의 오래된 신호는 보드 시각에 멈춘 값 — `store.displayWeeklySeconds`).
    /// 켜는 날 전에는 `displayWeeklySeconds` 와 같은 값이다.
    private static func primaryDetail(_ member: TeamMemberStatus, presence: MemberPresence, now: Date,
                                      weeklySeconds: Int? = nil) -> String {
        // 맥 셋째 판(인계 §4-3-1 5 · 6): 숫자는 하나만 — 근무 중이면 '현재 02:01', 아니면(쉬는 중 · 연결 끊김) '주 17시간'.
        // 끊긴 사람의 멈춘 '현재'는 쓰지 않는다. 오늘 · 이번 주 합은 줄을 누르면 뜨는 프로필 카드에서 본다.
        let weekly = "주 \(HomeHoursText.hours(weeklySeconds ?? displayWeeklySeconds(member, presence: presence, now: now)))"
        switch presence {
        case .offWork, .staleWorking:
            return weekly
        case .activeWorking:
            return "현재 \(MenuBarStatusFormatter.duration(displayCurrentSeconds(member, presence: presence, now: now)))"
        }
    }

    // stale 상태에만 "마지막 확인 N분 전" 보조줄을 붙인다. 그 외엔 nil.
    private static func secondaryDetail(_ member: TeamMemberStatus, presence: MemberPresence, now: Date) -> String? {
        guard case .staleWorking = presence, let seen = member.lastSeenAt else {
            return nil
        }
        let minutes = max(1, Int(now.timeIntervalSince(seen) / 60))
        return "마지막 확인 \(minutes)분 전"
    }
}

// MARK: - Team league page

/// 팀 카드 자리를 대체하는 팀별 현황 페이지. 헤더/푸터는 CheckMenuView 가 유지하고, 이 카드만 교체된다.
/// 제목 + 뒤로 버튼 + 1인당 평균 내림차순 팀 목록(우리 팀 칩). 팀이 많으면 memberList 패턴으로 스크롤.
/// 리그 빈 목록 자리 문구 선택(순수 로직, 결정적 검증 지점). 필터 전 원본에 팀이 있었는데(unfilteredCount>0)
/// 표시 목록이 비면 '0시간 필터로 전부 숨겨진' 것이므로 중립 문구를 쓴다. 원본도 비면(0) 로드 전/실패로 보고
/// fallbackStatus(동기화 상태 문구)를 그대로 노출한다 — 성공 동기화("동기화됨")가 본문에 뜨는 어색함과 구분.
enum LeaderboardEmptyMessage {
    static let filteredOut = "아직 이번 주 근무한 팀이 없어요"
    /// 과거 주: "아직"도 "이번 주"도 틀린 말이다. 그 주는 이미 끝났고 다시 채워지지 않는다.
    static let pastFilteredOut = "그 주엔 근무한 팀이 없었어요"
    /// 과거 주의 '로드 전' — 본문 자리에 동기화 문구("동기화됨")를 띄우지 않는다는 규약(토큰 순위판과 같다).
    static let loading = "불러오는 중…"
    /// 과거 주의 실패 — 빈 표가 "그 주엔 아무도 안 일했다"는 **사실로 읽히는 것**을 막는 유일한 문장이다.
    static let loadFailed = "순위를 불러오지 못했어요"

    static func text(unfilteredCount: Int, fallbackStatus: String) -> String {
        unfilteredCount > 0 ? filteredOut : fallbackStatus
    }

    /// 보고 있는 주까지 아는 판정. **이번 주는 위 함수에 그대로 위임한다** — 이번 주 문구는 한 글자도 안 바뀐다.
    ///
    /// 과거 주에 진행중/실패를 따로 세는 이유: 이번 주는 `unfilteredCount == 0` 을 '로드 전/실패'로 읽고
    /// fallbackStatus(동기화 문구)를 대신 띄웠는데, 과거 주에서는 **0 이 진짜 사실일 수 있다**
    /// (그 주엔 아직 아무 팀도 없었다 — 서버가 유령 팀을 빼 준다). 같은 0 이 두 가지 뜻이 되므로 갈라야 한다.
    ///
    /// 인자 이름이 `isPastWeek` 인 것은 `TeamLeaderboardEntry.isPastWeek(now:)` 와 **같은 판정**임을 이름으로 못박기
    /// 위해서다 — 행과 빈 목록 문구가 반대 극성의 Bool 을 각자 만들면 언젠가 한쪽만 뒤집힌다.
    static func text(
        isPastWeek: Bool,
        unfilteredCount: Int,
        isLoading: Bool = false,
        hasFailed: Bool = false,
        fallbackStatus: String
    ) -> String {
        guard isPastWeek else { return text(unfilteredCount: unfilteredCount, fallbackStatus: fallbackStatus) }
        if isLoading { return loading }
        if hasFailed { return loadFailed }
        return pastFilteredOut
    }
}

/// 과거 주 머리글 아래 **한 줄**. 사용자 규약: 툴팁·주석에 진단을 늘어놓지 않는다 — 한 줄이면 족하다.
/// 이번 주에는 nil(줄 자체가 없다 → 목록 행수 예산도 예전 그대로다).
///
/// ── 2026-09-22 맥·폰 합의 (이 값이 정본이고 폰이 같은 문장을 쓴다) ────────────────────────────
/// 과거 주 보조 줄은 **정확히 "인원은 그 주 기준이에요"** 하나다.
///  · 앞 판은 "인원·목표는 지금 값이에요"였는데 **두 군데가 틀렸다.** ① member_count 는 지금 값이 아니라
///    (그 주 끝 이전 가입한 지금 멤버) ∪ (그 주에 그 팀으로 일한 사람) 의 **그 주 기준** 값이다 — 게다가
///    1인당 평균의 **분모**라 숫자의 뜻을 바꾸는 유일한 칸이다. ② 그 줄이 "지금 값"이라고 적힌 동안 행 캡션은
///    "그때 N명"이라고 적었다 — 같은 화면의 두 줄이 같은 숫자를 두고 반대로 말했다.
///  · **목표·팀 이름·센터가 현재값이라는 사실은 화면에서 뺀다.** 사용자가 감지할 수 없는 차이고, 셋 중 하나만
///    고백하면 나머지 둘이 과거값인 척하게 되어 오히려 덜 정확하다. 그 사실은 `LeaderboardRow.caption` 주석과
///    서버 `comment on function` 에만 남는다.
///  · 두 문장을 잇지 않는 이유는 폭이다. 본문 폭 292pt 에서 caption2 한 줄은 한글 22자 남짓인데, 이으면 30자가
///    넘어 줄어들거나 잘린다.
///
/// 내 팀이 그 주 표에 아예 없으면 그 답이 **먼저**다("왜 우리 팀이 안 보이지?"). 그 단정이 정당한 근거는
/// `[TeamLeaderboardEntry].leagueDisplay(myTeamID:)` 주석의 §실증(0시간 팀도 행은 온다 — 행이 없다는 건
/// 그 주엔 그 팀이 없었다는 뜻)에 있다.
enum LeagueWeekNote {
    /// 과거 주 보조 줄. **이 문장 하나뿐이다**(위 합의).
    static let pastWeek = "인원은 그 주 기준이에요"
    static let myTeamMissing = "그 주엔 아직 우리 팀이 없었어요"
    /// 이 줄이 먹는 높이(pt). 목록 행수 예산에서 그만큼 빼야 창 높이 상한(≤700pt)이 그대로 지켜진다.
    /// caption 한 줄 높이 + VStack 간격(4). 실측으로 못 박는 값이 아니라 **예산을 보수적으로 잡는** 값이다.
    static let height: CGFloat = 18

    static func text(isPastWeek: Bool, myTeamMissing: Bool) -> String? {
        guard isPastWeek else { return nil }
        return myTeamMissing ? Self.myTeamMissing : pastWeek
    }
}

private struct LeaderboardPanel: View {
    // 1인당 평균 내림차순으로 정렬된 팀 목록(store 에서 이미 정렬됨). 서버 정렬을 신뢰하지 않고 뷰에서도 다시 정렬한다.
    let entries: [TeamLeaderboardEntry]
    // 우리 팀 id(칩 표시 판정용). 무소속이면 nil 이라 어떤 행에도 칩이 붙지 않는다.
    var myTeamID: String? = nil
    // 그룹 개편(PR-03): 내가 든 다른 그룹 줄들(줄의 is_mine · 내 목록). legacy 는 빈 집합 — 칩은 지금처럼 myTeamID 하나뿐.
    var myGroupIDs: Set<String> = []
    // 아직 로드 전/실패 시 빈 목록 자리에 표시할 안내 문구.
    let fallbackStatus: String
    // 필터 전(원본) 팀 수. >0 인데 표시 목록이 비면 '0시간 필터로 전부 숨겨진' 것이므로 중립 문구를 쓴다(아래).
    // 0 이면 로드 전/실패로 보고 fallbackStatus 를 쓴다 — 둘을 구분해 성공 동기화("동기화됨")가 본문에 뜨지 않게.
    var unfilteredCount: Int = 0
    var onBack: () -> Void = {}
    // ── 지난 주 보기 (v0.3.37) ── 기본값이 전부 '이번 주'라, 이 값들을 안 주면 예전 화면 그대로다.
    /// 보고 있는 주(KST 월요일 'YYYY-MM-DD'). 제목·캡션·빈 목록 문구가 모두 이 한 값에서 갈린다.
    var weekKey: String = TeamLeagueWeekNavigator.currentKey()
    // ▸/◂ 의 활성 여부는 **파라미터가 아니다** — 패널이 `weekKey` + `now()` 로 직접 구한다(body 참고).
    // 호출부가 계산해 넘기던 시절엔 그 두 줄 때문에 팝오버 루트가 초 단위 시계를 읽어 매초 전체가 무효화됐다.
    /// 주 이동 화살표를 그릴지. **옛 서버(p_week_offset 미지원)에서는 통째로 접는다** — 눌러도 이번 주가 오기 때문이다.
    var showsWeekNavigation: Bool = true
    var onStepWeek: (Int) -> Void = { _ in }
    /// 내 팀 행이 원본에 아예 없다(과거 주에 그때 없던 팀). 머리글 한 줄이 이 사실을 말한다.
    var myTeamMissing: Bool = false
    /// 과거 주에서만 쓰는 조회중/실패 표시(이번 주 빈 목록 문구는 예전 그대로 fallbackStatus 를 쓴다).
    var isLoading: Bool = false
    var hasFailed: Bool = false
    /// [다시 시도] 액션. nil 이면 버튼을 그리지 않는다(값+클로저 규약 — 렌더 테스트가 스토어 없이 재현 가능).
    /// **과거 주에는 이 버튼이 유일한 재시도 경로다**: 이번 주는 30초 주기 갱신이 스스로 다시 시도하지만
    /// 과거 주는 주기 갱신에서 빠져 있어(종료된 세션만 세므로) 실패하면 화면이 실패로 굳는다.
    var onRetry: (() -> Void)? = nil
    /// 과거 주 판정의 기준선(팝오버 시계)을 **읽는 클로저**. 값이 아니라 클로저인 이유는 호출부(팝오버 루트)가
    /// 초 단위로 바뀌는 시계를 읽지 않게 하기 위함이다 — 루트가 읽으면 매초 팝오버 전체가 다시 그려진다.
    /// body 평가당 **한 번만** 부르고, 머리글·화살표·행이 그 한 값을 같이 쓴다(`TeamLeagueWeekNavigator.isCurrentWeek`
    /// 과 행의 `TeamLeaderboardEntry.isPastWeek(now:)` 가 **같은 '지금'** 을 봐야 둘이 같은 말을 한다).
    var now: () -> Date = { Date() }
    // 목록 위쪽에서 배너/토큰 행이 먹은 높이(pt). 그만큼 무스크롤 표시 행수를 줄여 창 상한을 지킨다.
    var extraChromeHeight: CGFloat = 0
    // 스냅샷 전용: 초과 리스트를 ScrollView 대신 클립으로 그린다(ImageRenderer 육안 확인용). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    // 그룹 개편(DV-09): 그룹 화면 문이 열렸으면 화면 글자의 '팀'을 '그룹'으로 읽는다(legacy = false — 한 글자도 안 바뀐다).
    var groupWording: Bool = false
    // 그룹 개편(GR-09): 줄 우클릭 [그룹 이름 신고하기]. 판정 · 보내기는 스토어가 한다(legacy = 늘 거짓 — 메뉴 없음).
    var offersNameReport: (String) -> Bool = { _ in false }
    var onReportName: (String, ContentReportReason) -> Void = { _, _ in }
    // 0.4.4 그룹 사진: 남의 그룹 줄 · 사진이 보일 때 [그룹 사진 신고]. legacy = 늘 거짓(기본값) — 메뉴 없음.
    var offersPhotoReport: (String, String?) -> Bool = { _, _ in false }
    var onReportPhoto: (String, ContentReportReason) -> Void = { _, _ in }
    // 재오픈 때 얼어 있던 시계를 되살리기 위한 재평가 트리거(body 첫 줄 주석 참고). 값은 안 쓴다.
    @Environment(\.controlActiveState) private var controlActiveState

    /// 화면 글자의 '팀' → '그룹'(그룹 화면 문이 열렸을 때만 — DV-09).
    private func word(_ text: String) -> String {
        groupWording ? text.replacingOccurrences(of: "팀", with: "그룹") : text
    }

    // 팀 행 고정 높이·간격. 두 단(이름 · 평균 / 막대) — 맥 셋째 판 decl-04 에서 회색 셋째 줄과 막대 끝 % 를 빼 58 → 42
    // (지금 셋이던 자리에 넷이 거의 들어간다). 목표 · 총합 · 인원은 줄 말풍선.
    private static let rowHeight: CGFloat = 42
    private static let rowSpacing: CGFloat = 10
    // 스크롤 없이 그대로 보여 주는 최대 팀 수. 행이 팀원 행보다 높아 창 높이 상한(≤700pt)을 지키도록 6으로 둔다.
    static let maxVisibleRows = 6

    // 배너/토큰 행이 먹은 높이를 반영한 실제 무스크롤 표시 행수(기본은 maxVisibleRows).
    // 과거 주 한 줄도 **목록 위쪽 크롬**이므로 같은 예산에서 뺀다 — 안 빼면 그 줄만큼 창이 자라 700pt 상한을 넘는다.
    // 계산 프로퍼티가 아니라 함수인 이유: 과거 주 한 줄의 유무가 body 가 한 번 읽은 '지금'에서 나오기 때문이다.
    private func visibleRows(weekNote: String?) -> Int {
        ListRowBudget.visibleRows(
            maxVisibleRows: Self.maxVisibleRows,
            rowHeight: Self.rowHeight,
            rowSpacing: Self.rowSpacing,
            extraChromeHeight: extraChromeHeight + (weekNote == nil ? 0 : LeagueWeekNote.height)
        )
    }

    var body: some View {
        // 재오픈 트리거(MenuClockLeaf 와 같은 자리·같은 방법). 팝오버가 닫혀 있는 동안 1초 티커는 displayNow 를
        // 밀지 않으므로(`if isMenuPresented` 게이트) `now()` 는 **마지막 실제 시각에 멈춰 있다** — 값이 멈출 뿐
        // distantPast 로 바뀌지는 않는다(그건 `menuClockNow` 쪽이고, 주 판정에 주면 clamp(0...6) 때문에 과거 주가
        // 전부 '이번 주'로 접힌다 — `leagueClockNow` 주석). 그래서 닫힌 채 주 경계를 넘어가도 이 패널은 스스로
        // 다시 돌지 않는다. 창이 키를 얻는 순간 이 환경값이 바뀌어 한 번 평가되고, 그때 새 '지금'으로 제목·화살표·
        // 한 줄을 다시 판정한다(setMenuPresented(true) 의 displayNow 되맞춤도 같은 일을 한다 — 둘은 겹치는
        // 보험이다). 값은 판정에 쓰지 않는다.
        let _ = controlActiveState
        // ★ 시계는 **여기서 한 번만** 읽는다. 머리글·화살표·행이 전부 이 한 값을 쓰므로, 주 경계를 넘는 순간에도
        //   "제목은 지난 주인데 ▸ 는 꺼져 있다" 같은 어긋남이 생기지 않는다(여러 번 부르면 그 틈이 생긴다).
        let now = self.now()
        // 보고 있는 주가 **이미 지난 주인가**. 빈 목록 문구·머리글 한 줄이 이 한 판정을 공유하고, 행은 자기 주로
        // 같은 판정을 한다(`TeamLeaderboardEntry.isPastWeek(now:)` — 둘 다 KST 월요일 경계라 어긋날 자리가 없다).
        //
        // ⚠ 예전엔 `!canStepForward` 였다. 그건 **주 판정이 아니라 버튼 상태**라, 화살표를 접는 갈래(옛 서버)나
        //   버튼 배선이 바뀌는 순간 조용히 같이 뒤집힌다. 주는 주 키로 판정한다.
        let isPastWeek = !TeamLeagueWeekNavigator.isCurrentWeek(weekKey, now: now)
        // 과거 주 머리글 아래 한 줄(이번 주는 nil).
        let weekNote = LeagueWeekNote.text(isPastWeek: isPastWeek, myTeamMissing: myTeamMissing).map(word)
        // ◂ 는 과거로(6주 전에서 비활성), ▸ 는 현재 쪽으로(이번 주면 비활성 — 미래는 볼 수 없다).
        let canStepBack = TeamLeagueWeekNavigator.canStepBack(from: weekKey, now: now)
        let canStepForward = TeamLeagueWeekNavigator.canStepForward(from: weekKey, now: now)
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                    if showsWeekNavigation {
                        // 뒤로(‹)와 주 이동 버튼을 세로 구분선으로 갈라 놓는다 — 토큰 순위판과 **같은 관례**다
                        // (같은 chevron 두 개가 붙어 있으면 뒤로를 누르려다 지난주가 열린다). 아이콘 모양도
                        // 삼각으로 달리해 툴팁 없이도 구분되게 한다.
                        Capsule()
                            .fill(CheckTheme.border)
                            .frame(width: 1, height: 16)
                        IconButton(icon: "arrowtriangle.left.fill", help: "이전 주", enabled: canStepBack) { onStepWeek(-1) }
                    }
                    // 이번 주에는 "팀별 이번 주" — 제목 문자열이 예전과 **한 글자도 다르지 않다**.
                    Text("\(groupWording ? "그룹" : "팀")별 \(TeamLeagueWeekNavigator.displayTitle(weekKey, now: now))")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if showsWeekNavigation {
                        IconButton(icon: "arrowtriangle.right.fill", help: "다음 주", enabled: canStepForward) { onStepWeek(1) }
                    }
                    Spacer(minLength: 2)
                }
                if let weekNote {
                    Text(weekNote)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            PanelDivider()
            entryList(now: now, isPastWeek: isPastWeek, visibleRows: visibleRows(weekNote: weekNote))
        }
        .padding(12)
        .pagePanelStyle()
    }

    private var sortedEntries: [TeamLeaderboardEntry] {
        entries.sortedByAverageDescending()
    }

    private var rowCount: Int {
        sortedEntries.isEmpty ? 1 : sortedEntries.count
    }

    // 리스트 높이 = 팀 수 비례. maxVisibleRows까지는 그대로 자라고(스크롤 없음), 초과하면 그 높이로 고정 후 스크롤.
    @ViewBuilder
    private func entryList(now: Date, isPastWeek: Bool, visibleRows: Int) -> some View {
        let capHeight = Self.listContentHeight(rowCount: visibleRows)
        if rowCount <= visibleRows {
            rows(now: now, isPastWeek: isPastWeek).frame(maxWidth: .infinity, alignment: .top)
        } else if clipsOverflowInsteadOfScroll {
            // 스냅샷 전용: 보이는 첫 visibleRows행만 클립해 그린다(ScrollView는 ImageRenderer가 못 그림).
            rows(now: now, isPastWeek: isPastWeek).frame(maxWidth: .infinity, alignment: .top)
                .frame(height: capHeight, alignment: .top)
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                rows(now: now, isPastWeek: isPastWeek).frame(maxWidth: .infinity)
            }
            .frame(height: capHeight)
        }
    }

    // 목록 본문. '지금'과 그 한 값에서 나온 과거 주 판정을 **받아서** 쓴다 — 여기서 시계를 다시 읽으면
    // 머리글과 행이 서로 다른 순간을 볼 수 있다(둘이 같은 말을 한다는 계약이 깨진다).
    @ViewBuilder
    private func rows(now: Date, isPastWeek: Bool) -> some View {
        VStack(spacing: Self.rowSpacing) {
            if sortedEntries.isEmpty {
                // 원본에 팀이 있었는데 표시 목록이 비면 필터로 전부 숨겨진 것 — 중립 문구. 원본도 비면 로드 전/실패로
                // 보고 fallbackStatus(동기화 상태 문구)를 쓴다(결정적 판정은 LeaderboardEmptyMessage 로 격리).
                HStack(spacing: 8) {
                    Text(word(LeaderboardEmptyMessage.text(
                        isPastWeek: isPastWeek,
                        unfilteredCount: unfilteredCount,
                        isLoading: isLoading,
                        hasFailed: hasFailed,
                        fallbackStatus: fallbackStatus
                    )))
                        .font(.caption)
                        .foregroundStyle(CheckTheme.secondaryText)
                    Spacer(minLength: 4)
                    // 실패했을 때만 재시도를 준다(토큰 순위판·개인 기록과 같은 자리·같은 버튼).
                    // 과거 주는 30초 주기 갱신에서 빠져 있어 이 버튼이 없으면 패널을 닫았다 여는 것 말고는 길이 없었다.
                    if hasFailed, let onRetry {
                        PanelRetryButton(action: onRetry)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            } else {
                ForEach(sortedEntries, id: \.id) { entry in
                    // 우리 팀 행에도 단다 — 폭 비용이 0(overlay)이라 뺄 이유가 없고, 자기 팀의 센터를 확인할 자리다.
                    LeaderboardRow(
                        entry: entry,
                        center: entry.center,
                        isMyTeam: entry.id == myTeamID,
                        isMyGroup: myGroupIDs.contains(entry.id),
                        myChipText: groupWording ? "내 그룹" : "우리 팀",
                        // 이름 가린 남의 줄(이름 "")은 [그룹 이름]을 달지 않는다(CONTRACT §8-3 ④ · §8-5 ③).
                        onReport: !entry.name.isEmpty && offersNameReport(entry.id) ? { onReportName(entry.id, $0) } : nil,
                        now: now, photoURL: GroupPhoto.url(path: entry.photoPath),
                        onReportPhoto: offersPhotoReport(entry.id, entry.photoPath) ? { onReportPhoto(entry.id, $0) } : nil
                    )
                        .frame(height: Self.rowHeight)
                }
            }
        }
    }

    static func listContentHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        return CGFloat(rowCount) * rowHeight + CGFloat(rowCount - 1) * rowSpacing
    }
}

// MARK: - Team monthly token board page

/// 토큰 보드 빈 목록 자리 문구 선택(순수 로직, 결정적 검증 지점). 전체 공개라 '행 없는 사용자 0 채움'은 폐기됐고,
/// 목록이 비면 두 경우다: (1) 로드가 성공했는데 아직 아무도 이번 달 소모량을 올리지 않음(hasLoaded=true) → 안내 문구,
/// (2) 아직 로드 전이거나 실패(hasLoaded=false) → fallbackStatus(동기화 상태 문구). 리그의 LeaderboardEmptyMessage 와 같은 패턴.
/// 과거 달을 보고 있을 때는 '아직 아무도 안 올림'이 아니라 '그 달엔 기록 자체가 없음'이므로 문구를 나눈다.
/// 월 이동(‹ ›)은 목록을 비우고 다시 로드하므로 이 '로드 전' 상태를 사용자가 반복해서 밟는다. 그동안 본문
/// 자리에 동기화 문구("동기화됨")가 뜨면 무슨 뜻인지 알 수 없어(개인 기록 패널에서 이미 금지한 패턴),
/// 로드가 진행 중이면 "불러오는 중…"을 쓴다. 조회가 실패로 끝났으면 실패 문구 + [다시 시도] 로 가른다 —
/// 이 구분이 없던 시절엔 월 이동 중 실패가 (로드 전 + 진행중 아님) 조합을 남겨, 본문 자리에 "동기화됨"·
/// "근무 재개됨" 같은 무관한 동기화 문구가 뜨고 재시도 수단도 없었다(개인 기록 패널에서 이미 금지한 패턴).
/// 셋 다 아닌데 비었으면(로그인 전 등 조회 자체가 시작되지 않은 상태) 기존대로 상태 문구를 쓴다.
enum TokenBoardEmptyMessage {
    static let loading = "불러오는 중…"
    static let noUploads = "아직 이번 달 소모량을 올린 사용자가 없어요"
    static let noPastRecords = "이 달에는 기록이 없어요"
    static let loadFailed = "순위를 불러오지 못했어요"
    static func text(
        hasLoaded: Bool,
        isLoading: Bool = false,
        hasFailed: Bool = false,
        fallbackStatus: String,
        isCurrentMonth: Bool = true
    ) -> String {
        guard hasLoaded else {
            if isLoading { return loading }
            return hasFailed ? loadFailed : fallbackStatus
        }
        return isCurrentMonth ? noUploads : noPastRecords
    }
}

/// 패널 본문 자리 문구 옆에 붙는 [다시 시도] 버튼(토큰 순위판·개인 기록 공용). 실패했을 때만 그린다 —
/// 없던 시절엔 팝오버를 닫았다 다시 여는 것 말고는 재시도 경로가 없었다.
struct PanelRetryButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("다시 시도", systemImage: "arrow.clockwise")
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(CheckTheme.accent.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7)
                                .stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1)
                        )
                )
                .fixedSize()
        }
        .buttonStyle(.plain)
    }
}

/// 팀 카드 자리를 대체하는 "N월 AI 토큰" 순위 페이지(앱 사용자 전체 공개). 리그 페이지와 같은 뼈대다:
/// 뒤로 버튼 + ‹ 제목 › (월 이동) + 고정 행높이 리스트(maxVisibleRows 초과 시 스크롤). 등수 숫자/메달 배지는 없다 — 정렬 순서가 곧 순위.
/// 행은 아바타 + 이름(+내 행 "나" 칩) + 우측 전체 숫자(콤마 구분·monospacedDigit). 업로드한 사용자만 뜬다(행 없으면
/// 목록에 없음). 목록이 비면 로드 성공 여부에 따라 '아직 없음' 또는 fallbackStatus 를 보인다.
private struct TokenBoardPanel: View {
    // total 내림차순(동률 이름)으로 정렬된 엔트리(store 에서 이미 정렬됨). 뷰에서도 같은 규약으로 다시 정렬한다.
    let entries: [TokenBoardEntry]
    // 내 user_id(내 행 "나" 칩 판정용). nil 이면 어떤 행에도 칩이 붙지 않는다.
    var myUserID: String? = nil
    // 보드 첫 성공 로드 여부. 빈 목록 문구를 '아직 없음'(true) vs 로드 전/실패 fallbackStatus(false) 로 가른다.
    var hasLoaded: Bool = false
    // 지금 조회가 날아가 있는지(월 이동 직후 포함). 로드 전 빈 목록 자리에 "불러오는 중…"을 쓰기 위한 구분.
    var isLoading: Bool = false
    // 마지막 조회가 실패로 끝났는지. true 면 동기화 문구 대신 실패 문구 + [다시 시도] 를 그린다.
    var hasFailed: Bool = false
    // [다시 시도] 액션. nil 이면 버튼을 그리지 않는다(값+클로저 규약 — 렌더 테스트가 스토어 없이 재현 가능).
    var onRetry: (() -> Void)? = nil
    // 아직 로드 전/실패 시 빈 목록 자리에 표시할 안내 문구(동기화 상태 문구).
    var fallbackStatus: String = ""
    // 보고 있는 월(KST 'YYYY-MM'). 제목("N월 AI 토큰 소모량")과 빈 목록 문구 분기에 쓴다.
    var month: String = TokenUsageMonthKey.current()
    // 다음 달(미래 방향)로 갈 수 있는지 — 현재 월이면 false 라 › 버튼이 비활성된다.
    var canStepForward: Bool = false
    // 월 이동 액션(-1=과거, +1=미래). 값+클로저로만 받아 렌더 테스트가 스토어 없이도 상태를 재현할 수 있게 한다.
    var onStepMonth: (Int) -> Void = { _ in }
    // 내 토큰 사용량 공개 여부. 내 행에 "비공개" 미니 칩을 붙일지만 가른다 —
    // **전환은 여기서 하지 않는다**(설정 창의 "AI 토큰 사용량 공개" 스위치가 유일한 집이다).
    var isMyUsagePublic: Bool = true
    var onBack: () -> Void = {}
    // 현재 KST 날짜 'YYYY-MM-DD'. 행이 서버의 todayDate 와 비교해 "오늘 +N"(오늘분) 표시 여부를 가른다.
    // 기본은 실시간 계산 — 렌더 테스트는 픽스처와 같은 오늘 키를 쓰도록 주입한다(결정성). 렌더 시점에 1회 평가된다.
    var todayKey: String = TokenUsageDayKey.current()
    // 목록 위쪽에서 배너/토큰 행이 먹은 높이(pt). 그만큼 무스크롤 표시 행수를 줄여 창 상한을 지킨다.
    var extraChromeHeight: CGFloat = 0
    // 스냅샷 전용: 초과 리스트를 ScrollView 대신 클립으로 그린다(ImageRenderer 육안 확인용). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    // 그룹 개편(RK-01): [그룹 | 전체] 범위 줄. nil = 지금 화면(legacy · 문 닫힘 — 줄도 높이도 없다).
    var rankScope: RankScopeHeader? = nil

    // 토큰 행은 프로필 카드(RoundedRectangle 테두리 + 내부 패딩 + 좌측 악센트 바)라 밋밋한 한 줄보다 높다.
    // 우측이 "이번 달 총량 + 오늘 +N" 2줄로 커져(카드당 한 줄 추가) 아바타(30pt) 위아래 여백과 함께 수납하도록 62pt로 둔다.
    private static let rowHeight: CGFloat = 62
    private static let rowSpacing: CGFloat = 8
    // 스크롤 없이 보여 주는 최대 인원. 2줄 카드로 행이 62pt로 높아져 7행이면 창이 700pt 상한을 넘으므로 6으로 내린다
    // (리스트 높이 6*62 + 5*8 = 412pt — 창 높이 상한 ≤700pt 안).
    static let maxVisibleRows = 6

    // 배너/토큰 행이 먹은 높이를 반영한 실제 무스크롤 표시 행수(기본은 maxVisibleRows).
    private var visibleRows: Int {
        ListRowBudget.visibleRows(
            maxVisibleRows: Self.maxVisibleRows,
            rowHeight: Self.rowHeight,
            rowSpacing: Self.rowSpacing,
            extraChromeHeight: extraChromeHeight
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                // 뒤로(‹)와 월 이동 버튼을 세로 구분선으로 갈라 놓는다 — 같은 chevron 두 개가 4pt 간격으로
                // 붙어 있으면 뒤로를 누르려다 지난달이 열리는(반대로 월을 넘기려다 패널이 닫히는) 오조작이 난다.
                Capsule()
                    .fill(CheckTheme.border)
                    .frame(width: 1, height: 16)
                // 월 이동: ◂ 는 언제나 과거로, ▸ 는 현재 월이면 비활성(미래는 볼 수 없다).
                // 뒤로 버튼과 아이콘 모양(삼각 vs chevron)까지 달리해 툴팁 없이도 구분되게 한다.
                IconButton(icon: "arrowtriangle.left.fill", help: "이전 달") { onStepMonth(-1) }
                Text("\(TokenBoardMonthNavigator.displayTitle(month)) AI 토큰 소모량")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                IconButton(icon: "arrowtriangle.right.fill", help: "다음 달", enabled: canStepForward) { onStepMonth(1) }
                // 공개/비공개 눈 버튼이 있던 자리. 설정 창으로 옮겼다 — "한 번 정하고 잊는" 값이라
                // 순위판을 볼 때마다 손 닿는 곳에 있을 이유가 없고, 같은 스위치가 두 군데 있으면 언젠가 어긋난다.
                // Spacer 는 남긴다: 제목이 짧은 달에도 월 이동 버튼 묶음이 왼쪽에 붙어 있어야 한다.
                Spacer(minLength: 2)
            }
            if let rankScope {
                RankScopeRow(header: rankScope)
            }
            PanelDivider()
            entryList
        }
        .padding(12)
        .pagePanelStyle()
    }

    // 서버 정렬을 신뢰하지 않고 뷰에서도 total 내림차순(동률 이름)으로 다시 정렬한다.
    private var sortedEntries: [TokenBoardEntry] {
        entries.sortedByTotalDescending()
    }

    // 보고 있는 달이 이번 달인지. 네비게이터가 미래로 못 가게 클램프하므로 '› 비활성 == 이번 달'이 성립한다.
    // 빈 목록 문구와 행의 "오늘 +N" 줄이 같은 판정을 쓴다 — 6월 보드에 '오늘'이 붙는 모순을 막는다.
    private var isCurrentMonth: Bool { !canStepForward }

    private var rowCount: Int {
        sortedEntries.isEmpty ? 1 : sortedEntries.count
    }

    // 리스트 높이 = 인원 비례. maxVisibleRows까지는 그대로 자라고(스크롤 없음), 초과하면 그 높이로 고정 후 스크롤.
    @ViewBuilder
    private var entryList: some View {
        let visibleRows = visibleRows
        let capHeight = Self.listContentHeight(rowCount: visibleRows)
        if rowCount <= visibleRows {
            rows.frame(maxWidth: .infinity, alignment: .top)
        } else if clipsOverflowInsteadOfScroll {
            // 스냅샷 전용: 보이는 첫 visibleRows행만 클립해 그린다(ScrollView는 ImageRenderer가 못 그림).
            rows.frame(maxWidth: .infinity, alignment: .top)
                .frame(height: capHeight, alignment: .top)
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                rows.frame(maxWidth: .infinity)
            }
            .frame(height: capHeight)
        }
    }

    @ViewBuilder
    private var rows: some View {
        VStack(spacing: Self.rowSpacing) {
            if sortedEntries.isEmpty, let rankScope, let note = rankScope.emptyNote {
                // 그룹 개편(RK-01 · §13-6 H): 개인의 [그룹] 판 · 스위치를 안 켠 [전체] 판은 '왜 비었는가'를 먼저 말한다.
                RankScopeEmptyRow(header: rankScope, note: note)
                    .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            } else if sortedEntries.isEmpty {
                // 로드 성공했는데 비면 '아직 아무도 안 올림'(이번 달)/'기록 없음'(과거 달), 진행중이면 "불러오는 중…",
                // 실패면 실패 문구 + [다시 시도]. 결정적 판정은 TokenBoardEmptyMessage 로 격리한다.
                HStack(spacing: 8) {
                    Text(TokenBoardEmptyMessage.text(
                        hasLoaded: hasLoaded,
                        isLoading: isLoading,
                        hasFailed: hasFailed,
                        fallbackStatus: fallbackStatus,
                        isCurrentMonth: isCurrentMonth
                    ))
                        .font(.caption)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    // 실패했을 때만 재시도를 준다(월 이동 실패는 사용자가 반복해서 밟는 경로다).
                    if hasFailed, !hasLoaded, let onRetry {
                        PanelRetryButton(action: onRetry)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            } else {
                ForEach(sortedEntries) { entry in
                    let isMe = myUserID != nil && entry.userID == myUserID
                    // 내 행이면서 비공개일 때만 "비공개" 미니 칩을 붙인다 — 남들 보드엔 내 행이 안 보인다는 표시.
                    TokenBoardRowView(
                        entry: entry,
                        // 내 행에도 단다(센터는 순위를 가르지 않으므로 '나'만 빼는 규칙을 만들 이유가 없다).
                        center: entry.center,
                        isMe: isMe,
                        showsPrivateChip: isMe && !isMyUsagePublic,
                        showsToday: isCurrentMonth,
                        todayKey: todayKey
                    )
                        .frame(height: Self.rowHeight)
                }
            }
        }
    }

    static func listContentHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        return CGFloat(rowCount) * rowHeight + CGFloat(rowCount - 1) * rowSpacing
    }
}

/// 토큰 보드 한 행의 **도구 캡션 폭 예산**(순수 계산 — v0.3.12).
///
/// TeamHeaderWidthBudget / FooterWidthBudget / PokeTitleRowWidthBudget 과 같은 이유로 존재한다: 이 줄은
/// `lineLimit(1) + minimumScaleFactor` 라 넘쳐도 **높이가 변하지 않는다** = 렌더 높이 테스트로는 안 잡히고,
/// 넘친 순간의 증상은 말줄임이다("Codex 254만" → "Codex 25…" = 자릿수 통째 오독, v0.2.41 의 회귀 지점).
/// 세 번째 도구(안티그래비티)가 생긴 지금, 이 계산이 "그 줄에 무엇을 더 넣을 수 있는가"의 유일한 답이다.
///
/// ## 폭의 유래 (행 조립에서 그대로 따온다 — TokenBoardRowView.card)
/// 본문 열 292 − 카드 leading 8 − trailing 12 = 272 → HStack spacing 10×3 = 30 · 악센트 바 3 · 아바타 30
/// → 이름/캡션 열 + 숫자 열이 나눠 갖는 폭 = **209**. 숫자 열에 상한(`crowdedNumberColumnWidth`)을 씌우면
/// 나머지가 캡션 몫이다: 상한 88 → 캡션 **121pt**(코드 주석의 그 값과 같은 수가 여기서 나온다).
///
/// ## 실측 (NSFont.systemFont(ofSize: 10) = .caption2, 2026-09-11 이 맥)
/// 문자열 폭은 글자수로 재면 안 된다 — 한글 10pt · 라틴 소문자 ~5.5pt · 숫자 6.83pt 로 배 이상 차이가 난다.
/// 아래 상수는 전부 `(s as NSString).size(withAttributes:)` 로 잰 값이고, 테스트가 같은 방법으로 다시 재서 되묻는다.
enum TokenToolMixWidthBudget {
    /// 이름/캡션 열과 숫자 열이 나눠 갖는 폭(pt).
    static let sharedColumnWidth: CGFloat = 292 - 8 - 12 - 10 * 3 - 3 - 30
    /// 캡션·칩이 붙는 행의 숫자 열 상한(TokenBoardRowView.crowdedNumberColumnWidth 와 같은 값이어야 한다).
    static let numberColumnCap: CGFloat = 88
    /// 그때 캡션에 남는 폭(pt).
    static var captionWidth: CGFloat { sharedColumnWidth - numberColumnCap }
    /// 캡션의 균일 축소 하한(TokenBoardRowView 의 minimumScaleFactor 와 같은 값이어야 한다).
    /// 이보다 더 줄여야 하는 문구는 **말줄임된다** — 그 순간이 자릿수 오독이다.
    static let captionMinScale: CGFloat = 0.7
    /// 말줄임 없이 담을 수 있는 문구의 자연 폭 상한(pt) = 캡션 폭 ÷ 축소 하한.
    static var fittingNaturalWidth: CGFloat { captionWidth / captionMinScale }

    /// 두 종류의 현실 최대 조합 "Claude 1,234억 · Codex 1,234억"(29자) 실측 폭. 지금 들어간다.
    static let twoKindWorstWidth: CGFloat = 149.25
    /// 세 종류를 짧은 약어로 적어도 이만큼이다 — "Claude 1,234억 · Codex 1,234억 · AG 1,234억".
    static let threeKindShortWidth: CGFloat = 210.36
    /// 이름을 온전히 적으면 — "Claude 1,234억 · Codex 1,234억 · Antigravity 1,234억".
    static let threeKindFullWidth: CGFloat = 248.41
    /// 16자리 총합 "1,234,567,890,123 토큰" 의 실측 폭. 숫자 열 상한을 여기서 더 낮출 수 없는 이유 —
    /// 이 값 × 0.7 = 75.96pt 라 상한 76 이 물리적 바닥이고, 그래도 캡션은 133pt 까지밖에 못 넓힌다.
    static let widestTotalWidth: CGFloat = 108.52

    /// 숫자 열 상한을 바닥(76)까지 낮췄을 때의 캡션 폭 — 세 종류가 그래도 안 들어간다는 것을 보이는 자리.
    static let numberColumnFloor: CGFloat = 76
    static var widestPossibleCaptionWidth: CGFloat { sharedColumnWidth - numberColumnFloor }

    /// 이 자연 폭의 문구가 말줄임 없이 들어가는가.
    static func fits(naturalWidth: CGFloat) -> Bool { naturalWidth <= fittingNaturalWidth }
}

/// 토큰 보드 한 행 = 유저 프로필 카드: 좌측 세로 악센트 바(유저 해시색) + 이니셜/원격 아바타 + 이름(+내 행 "나" 칩)
/// + 우측 이번 달 총합("숫자 토큰"). 등수 배지 없이 담백하게 — 정렬 순서가 곧 순위다. 카드는 fieldFill 채움 + 1px 테두리
/// (내 카드는 테두리를 accent 은은하게)로 유저 간 분리를 준다. 악센트 바 색은 CheckTheme.avatarColor 로 아바타 이니셜과
/// 같은 이름 해시색을 공유해 유저마다 자연스러운 컬러 포인트를 만든다(등수 뉘앙스 아님). 높이는 패널이 고정으로 준다.
/// (렌더 테스트가 "오늘 +N" 줄 노출을 직접 검증할 수 있도록 internal 로 둔다 — 앱에서는 TokenBoardPanel 만 쓴다.)
struct TokenBoardRowView: View {
    let entry: TokenBoardEntry
    /// 소속 센터("서울"/"부산"). 아바타 모서리에 겹쳐 그린다 — 폭 예산은 건드리지 않는다.
    var center: String? = nil
    var isMe: Bool = false
    // 내 행이 비공개일 때만 "나" 칩 옆에 회색 "비공개" 미니 칩을 붙인다 — 남들 보드엔 내 행이 안 보인다는 표시.
    var showsPrivateChip: Bool = false
    // "오늘 +N 토큰" 줄 노출 여부. 이번 달 보드에서만 켠다 — 과거 달에는 '오늘'이 있을 수 없어(서버 today 합산이
    // 항상 0) 전 행에 "오늘 +0 토큰"이 붙는 모순이 생긴다.
    var showsToday: Bool = true
    // 현재 KST 날짜 'YYYY-MM-DD'. entry.todayDate 와 같을 때만 오늘 증가량을 노출한다(어제 이후 스테일이면 0).
    var todayKey: String = TokenUsageDayKey.current()

    // 좌측 악센트 바 색 — 아바타 이니셜과 동일한 이름 해시색(CheckTheme.avatarColor 공유). 유저별 컬러 포인트.
    private var accentColor: Color { CheckTheme.avatarColor(for: entry.name) }

    // 표시할 오늘 증가량. 날짜가 오늘이 아니면 0("오늘 +0 토큰"으로 균일 표시 — 어제 이후 안 연 사람도 행 형태 동일).
    private var todayValue: Int { entry.todayDelta(currentDate: todayKey) }

    // 숫자 열에 씌우는 상한(pt). nil 이면 제한 없음(캡션도 칩도 없는 행은 예전 그대로).
    //
    // 캡을 씌우는 조건이 둘인 이유(실측 근거 — 292pt 행에서 scale 4 잉크로 재고 끝자리 픽셀 diff 로 검증했다):
    // ① 칩이 둘 붙는 내 비공개 행: 앞자리를 칩이 다 먹어 10자리 총량이 말줄임됐다(옛 회귀 지점).
    // ② 캡션(Claude·Codex 한 줄)이 붙는 행: 캡이 없으면 숫자 열이 ideal 폭(13~14자리 + " 토큰" ≈ 102pt)을
    //    먼저 가져가 캡션 상자에 103pt 만 남는다. 그 폭에서는 0.7 축소로도 **26자부터** 말줄임됐다 —
    //    스펙 예시 문구 "Claude 196.6억 · Codex 254만"(26자)이 "Claude 196.6억 · Codex 25…" 로,
    //    실측 1위값 조합 "Claude 45.6억 · Codex 1,234만"(27자)이 "Claude 45.6억 · Codex 1,23…" 로 잘려
    //    254만이 25만으로 읽혔다. 이 기능이 막겠다던 자릿수 오독이 정확히 캡션에서 재발한 것이다.
    //
    // 두 조건에 **같은 88pt** 를 쓴다. 88 이면 캡션 상자가 121pt 로 넓어져 현실 최대치를 한참 넘는
    // 29자("Claude 1,234억 · Codex 1,234억")까지 온전히 들어가고, 숫자 열은 1조 단위 총합
    // ("1,234,567,890,123 토큰")까지 0.7 균일 축소로 전 자릿수를 지킨다(둘 다 렌더로 확인).
    // 100pt 로 두면 27자는 살지만 29자가 다시 잘린다 — 캡션이 붙는 행과 안 붙는 행의 임계를 둘로 나눌
    // 이유가 없어 하나로 합쳤다.
    //
    // v0.3.12: 이 88 과 아래 캡션의 0.7 이 `TokenToolMixWidthBudget` 의 두 상수와 **같은 값이어야 한다**(테스트가 되묻는다).
    // 그 예산이 "세 번째 도구는 이 줄에 못 들어간다"의 근거이고, 그 결론이 TokenBoardEntry.toolUsageLabel 주석이다.
    private var crowdedNumberColumnWidth: CGFloat? {
        // 셋째 판(decl-09): 도구별 캡션 줄이 빠져 캡이 필요한 행은 칩이 둘 붙는 내 비공개 행뿐이다.
        showsPrivateChip ? TokenToolMixWidthBudget.numberColumnCap : nil
    }

    var body: some View {
        tooltipped(card)
    }

    /// 툴팁은 **문구가 있을 때만** 뜬다. 한 번도 안 올린 사람(총합 0)의 detailTooltip 은 빈 문자열이고, 그런 행은
    /// 프로덕션에 실제로 있다. 예전엔 여기서 분기해 시스템 툴팁을 아예 안 걸었다(빈 문구의 시스템 툴팁 동작은 AppKit
    /// 버전마다 갈려 확인할 수 없었다). v0.3.25 부터 `checkTooltip` 이 공백뿐인 문구에는 말풍선·접근성 힌트·호버 추적을
    /// 하나도 붙이지 않으므로(CheckTooltip.swift), 그 분기가 모디파이어 안으로 들어갔다 — 여기서 다시 나누지 않는다.
    private func tooltipped(_ view: some View) -> some View {
        // 캡션 줄은 축약(196.6억)이라, 정확한 값을 보고 싶으면 카드에 마우스만 올리면 된다 —
        // 여기 문구는 grouped 로 1의 자리까지 전부 적는다(내 박스 툴팁과 같은 어휘·정밀도).
        view.checkTooltip(entry.detailTooltip)
    }

    private var card: some View {
        HStack(spacing: 10) {
            // 좌측 세로 악센트 바(3pt 캡슐): 유저 해시색. 카드 안에서 위아래 살짝 띄워 유저 구분 컬러 포인트를 준다.
            Capsule()
                .fill(accentColor)
                .frame(width: 3)
                .frame(maxHeight: .infinity)
                .padding(.vertical, 3)
            CheckAvatarView(name: entry.name, userID: entry.userID, avatarURL: entry.avatarURL, size: 30, center: center)
            // 왼쪽 열 = 이름 줄 + (있으면) 도구별 캡션 줄. 캡션이 없으면(둘 다 0) VStack 이 한 줄로 줄어들어
            // 예전과 똑같은 행이 된다 — 빈 줄을 자리만 잡아 두지 않는다.
            VStack(alignment: .leading, spacing: 2) {
                // 이름 + 칩은 한 덩어리로 6pt 간격에 묶는다 — 균일 10pt 는 칩이 둘 붙는 내 행에서 이름 몫을 먼저 갉아먹는다.
                HStack(spacing: 6) {
                    Text(entry.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        // 폭이 모자라면 말줄임보다 먼저 살짝 줄여 이름을 끝까지 보여 준다(칩 두 개가 붙는 내 행 대비).
                        .minimumScaleFactor(0.75)
                    if isMe {
                        Text("나")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(CheckTheme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(CheckTheme.accent.opacity(0.18)))
                            .fixedSize()
                    }
                    if showsPrivateChip {
                        // 회색 "비공개" 미니 칩 — 남들 보드엔 내 행이 안 보인다는 표시(내 행에만, 비공개일 때만).
                        Text("비공개")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(CheckTheme.secondaryText)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                            .fixedSize()
                    }
                }
                // "누가 어떤 AI 를 얼마나 썼는지"(issue #5) — Claude/Codex 를 나눠 한 줄로. 0 인 쪽은 빠지고
                // 둘 다 0 이면 줄 자체가 없다(toolUsageLabel == nil). 좁아지면 말줄임 대신 균일 축소로 버틴다 —
                // 우측 총합과 같은 원칙(잘리면 "Codex 19.6억"이 "Codex 1…"이 돼 자릿수를 통째로 오독한다).
                // 축소 하한이 0.85 가 아니라 0.7 인 이유는 실측이다: 숫자 열 캡(88pt)을 씌워 캡션 상자를
                // 121pt 까지 넓힌 **뒤에도** 0.85 에서는 스펙 예시 26자("Claude 196.6억 · Codex 254만")부터
                // 말줄임됐다(292pt 렌더로 확인 — 캡과 하한 둘 다 있어야 27자·29자가 산다).
                // 우측 숫자 열이 이미 0.7 을 쓰고 있으므로 같은 하한을 쓴다.
                // 맥 셋째 판(decl-09): 도구별 나눔 줄은 뺐다 — 줄에 마우스를 올리면 말풍선(`entry.detailTooltip`)이 같은 수를 말한다.
            }
            // 남는 폭은 전부 이름 덩어리가 가진다(예전엔 Spacer 가 유연 폭을 반씩 나눠 가져, 칩이 붙은 행에서
            // 이름이 실제로 쓸 수 있는 폭이 절반으로 줄어 멀쩡히 들어갈 이름까지 말줄임됐다).
            .frame(maxWidth: .infinity, alignment: .leading)
            // 우측 2줄(오른쪽 정렬): 위 = 이번 달 총량("숫자 토큰"), 아래 = 오늘 증가량("오늘 +숫자 토큰").
            // layoutPriority(1): 숫자 블록이 먼저 필요한 폭을 가져간다. 내 행에 "나"+"비공개" 칩이 함께 붙으면
            // 남는 폭이 부족해져 10자리 총량이 '4,564,338,24…' 로 잘려 자릿수가 통째로 오독됐다(회귀 지점) —
            // 잘려도 되는 쪽은 이름이지 숫자가 아니다(아바타 이니셜·"나" 칩이 행 주인을 이미 알려 준다).
            VStack(alignment: .trailing, spacing: 1) {
                // 총합 + 단위: 축약(B/M/K) 없이 전체 숫자를 콤마로 끊고(굵게·monospacedDigit) 오른쪽에 " 토큰"(caption2·secondary)을 붙인다.
                // 숫자+단위를 한 Text 로 이어(concat) minimumScaleFactor 가 단위째로 균일 축소되게 해 좁을 때도 한 줄을 지킨다.
                (
                    Text(TokenNumberFormatter.grouped(entry.total))
                        .font(.caption.weight(.bold))
                        .foregroundColor(CheckTheme.primaryText)
                        .monospacedDigit()
                    + Text(" 토큰")
                        .font(.caption2)
                        .foregroundColor(CheckTheme.secondaryText)
                )
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // 오늘(KST 자정 이후) 증가량 — 누가 오늘 열심히 작업 중인지 한눈에. 작게(caption2·secondary·monospacedDigit).
                // 과거 달 보드에서는 통째로 생략한다('6월을 보는데 오늘'이라는 모순 제거).
                // 맥 셋째 판(decl-09): 오늘 늘어난 게 있을 때만 작은 '+3' — 0 이면 안 보인다(모든 줄에 붙던 '오늘 +0 토큰').
                if showsToday, todayValue > 0 {
                    Text("+\(TokenNumberFormatter.grouped(todayValue))")
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .layoutPriority(1)
            // 칩이 둘 붙는 행도, 캡션이 붙는 행도 폭 예산이 모자라다 — 숫자 열 상한(crowdedNumberColumnWidth)을
            // 낮춰 minimumScaleFactor 가 '전 자릿수 유지 + 균일 축소'로 처리하게 하고(말줄임 없음)
            // 남는 폭은 왼쪽 이름·캡션 열에 돌려준다.
            .frame(maxWidth: crowdedNumberColumnWidth, alignment: .trailing)
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 유저별 프로필 카드: fieldFill 채움 + 1px 테두리. 내 카드는 테두리를 accent(은은한 0.45)로 바꿔 한눈에 띄운다.
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isMe ? CheckTheme.accent.opacity(0.45) : CheckTheme.border, lineWidth: 1)
        )
    }
}

// MARK: - Poke directory page

/// 콕 버튼 눌림 UX — isPressed 에서 살짝 축소(0.82) + 불투명도 다운으로 눌리는 느낌을 주고,
/// 스프링으로 탄성 있게 복귀시킨다. accent 원형 찌르기 버튼에 적용한다.
private struct PokePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.82 : 1.0)
            .opacity(configuration.isPressed ? 0.82 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

/// 울트라 충전 시각 규약(순수 함수 — ImageRenderer 없이 값으로 검증한다).
/// charge 0 = accent(파랑), 1 = 새빨강. **여기에 곡선을 넣지 마라** — withAnimation 은 body 를 프레임마다
/// 재평가하지 않고 modifier 의 animatable data 를 두 끝점 사이에서 보간하므로, 이 함수는 0 과 1 에서만
/// 호출된다. 곡선은 함수가 아니라 Animation 쪽(.easeOut)에 건다.
/// 색만 쓰지 않고 크기도 함께 키우는 이유는 색약/흑백 대비다.
enum UltraChargeStyle {
    static let base = (r: 0.33, g: 0.67, b: 1.0)   // CheckTheme.accent 와 같은 값
    static let full = (r: 1.0,  g: 0.18, b: 0.18)
    /// 울트라가 나가기까지 꾹 눌러야 하는 시간(초). 링이 꽉 차는 시각과 발사 시각이 같아야 하므로
    /// 애니메이션 길이와 Task.sleep 이 **같은 상수**를 봐야 한다 — 두 곳에 숫자를 흩뿌리면 언젠가 갈라진다.
    static let holdSeconds: Double = 3.0

    /// 화면 문구에 박히는 홀드 시간 표기("N초 꾹"의 그 N). 이 줄이 없으면 문구가 리터럴로 남아,
    /// holdSeconds 를 2초로 줄인 날 버튼은 2초에 나가는데 힌트와 툴팁만 "3초"라고 거짓말한다.
    /// 정수면 소수점을 뗀다 — 문자열 보간을 그냥 쓰면 "3.0초 꾹 = 울트라"가 된다.
    /// 정수가 아닌 값으로 바꿔도(2.5) 그대로 읽히게 남겨 둔다.
    static var holdSecondsText: String {
        holdSeconds == holdSeconds.rounded() ? String(Int(holdSeconds)) : String(holdSeconds)
    }

    static func components(charge: CGFloat) -> (r: Double, g: Double, b: Double) {
        let t = Double(min(max(charge, 0), 1))
        return (base.r + (full.r - base.r) * t,
                base.g + (full.g - base.g) * t,
                base.b + (full.b - base.b) * t)
    }

    static func fillColor(charge: CGFloat) -> Color {
        let c = components(charge: charge)
        return Color(red: c.r, green: c.g, blue: c.b)
    }

    /// 눌린 순간 0.86 으로 움츠렸다가 충전이 찰수록 1.18 까지 자란다(PokePressButtonStyle 의 눌림감 계승).
    static func scale(charge: CGFloat, isPressing: Bool) -> CGFloat {
        guard isPressing else { return 1.0 }
        return 0.86 + 0.32 * min(max(charge, 0), 1)
    }
}

/// 울트라 **잔량 문구** 규약(순수 — 값으로 검증한다). v0.2.33 의 `PokeUltraHint` 를 대체한다.
///
/// 옛 문구("오늘 N번 남음" / "울트라 소진")를 그대로 두면 안 되는 이유는 **두 번 틀리기 때문**이다:
///  · 잔량은 **오늘의 것이 아니다** — 재화라 이월된다. 잔량 3인 사람에게 "오늘 3번 남음"은
///    자정에 초기화된다는 거짓말이고, 실제로는 내일도 3이다.
///  · 잔량은 **남은 것이 아니다** — 가진 것이다. "소진"은 '기다리면 찬다'를 함의하는데,
///    이제는 **미션을 해야만** 찬다. 기다리는 사람은 영영 못 받는다.
///
/// 그래서 0일 때 사실만 말하고 끝내지 않고 **획득 경로를 말한다**. 이 앱에서 새 경제를 가르치는
/// 자리는 여기 하나뿐이다(콕찌르기를 여는 순간이 잔량을 궁금해하는 유일한 순간이다).
enum UltraBalanceText {
    /// 무제한(관리자)일 때 배지가 그리는 **한 글자**. 숫자가 아니라 기호인 것이 설계다 —
    /// 제목 행 폭 예산이 "배지 = 캡슐 + 번개 + 글리프 하나"를 전제로 계산돼 있고(PokeTitleRowWidthBudget),
    /// 여기에 "무제한"(3글자, 26pt 로 재면 26pt·caption2 로도 21pt)을 넣으면 그 예산이 통째로 뒤집힌다.
    /// 뜻은 배지 툴팁(badgeHelp)과 울트라 화면의 큰 글자("무제한")가 말로 풀어 준다.
    static let unlimitedBadge = "∞"

    /// 배지가 숫자로 그리는 **최대값**. 이보다 크면 `overflowBadge` 로 접는다.
    ///
    /// ★ **왜 접는가**(2026-09-13, 울트라 보유 상한 폐지): 예전에는 매일 자정에 잔량이 3 으로 깎여
    ///   사실상 한 자리였고 제목 행 폭 예산도 그 전제로 짜여 있었다. 이제 루비로 얼마든지 살 수 있어
    ///   세 자리도 가능한데, 실측 예산상 **배지가 쓸 수 있는 자리는 두 자리까지다**
    ///   (`PokeTitleRowWidthBudget`: 1자리 힌트 80pt · 2자리 73pt · 3자리 66pt < 가장 긴 힌트 71pt).
    static let badgeMaxNumber = 99
    /// 그 위를 그리는 글자. 정확한 수는 배지 툴팁(`badgeHelp`)이 그대로 말한다 — 접는 것은 그림뿐이다.
    static let overflowBadge = "99+"

    /// 배지 안 글자. 음수는 서버 버그이거나 미래 규약이라 0으로 접는다.
    /// **무제한이면 숫자를 아예 만들지 않는다** — 관리자에게 잔량 숫자는 아무 뜻도 없다(줄지 않는다).
    static func badge(balance: Int, unlimited: Bool = false) -> String {
        if unlimited { return unlimitedBadge }
        let value = max(0, balance)
        return value > badgeMaxNumber ? overflowBadge : "\(value)"
    }

    /// 배지가 `overflowBadge` 로 접히는가(폭 예산이 갈리는 지점 — 순수 판정).
    static func badgeOverflows(balance: Int?, unlimited: Bool = false) -> Bool {
        guard !unlimited, let balance else { return false }
        return max(0, balance) > badgeMaxNumber
    }

    /// 0개일 때. **획득 경로를 말한다** — 사실만 말하고 길을 안 알려 주면 그 화면은 막다른 길이다.
    /// ⚠️ 2026-09-13 부터 미션은 울트라가 아니라 루비를 준다. 경로는 이제 상점이다.
    /// (배지 폭 예산이 빠듯하므로 옛 문구보다 길게 쓰지 마라 — badgeWidth 주석 참고.)
    /// 셋째 판(2026-12-12 · 4-2-2): 흐린 글 → 누르는 파랑 문이라 끝에 '›'(상점 [소모품]으로 간다).
    static let empty = "상점에서 사기 ›"

    /// 안내 글자 자리에 '상점에서 사기 ›' 문을 세우는가 — 잔량을 알고 0 이하 · 무제한이 아닐 때(`hint` 의 0 갈래와 같은 판정).
    static func showsShopLink(balance: Int?, unlimited: Bool = false) -> Bool {
        guard !unlimited, let balance else { return false }
        return balance <= 0
    }

    /// 1개 이상일 때 — 발견성 문구를 그대로 살린다(3초 꾹을 아직 모르는 사람이 다수다).
    /// 홀드 시간은 리터럴로 적지 않는다: UltraChargeStyle.holdSeconds 가 발사 시각의 유일한 권위이고,
    /// 그 숫자를 여기 베껴 두면 상수를 바꾼 날 화면만 옛 시간을 말한다.
    static var discover: String { "\(UltraChargeStyle.holdSecondsText)초 꾹 = 울트라" }

    /// 제목 행 힌트. **nil(아직 모름)이면 아무 숫자도 만들지 않고** 발견성 문구를 그대로 둔다
    /// (WorkTimerStorePoke 의 "정직한 일은 버리는 것" 규약 계승 — 틀린 숫자보다 침묵이 낫다).
    /// 무제한이면 **언제나 발견성 문구다.** 관리자의 잔량은 0일 수 있는데(쓰지 않으니 늘지도 않는다),
    /// 그 사람에게 "상점에서 사기"라고 말하면 하지 않아도 되는 일을 시키는 거짓 안내가 된다.
    ///
    /// ★ 배지가 `99+` 로 접히는 조합에서는 **짧은 발견성 문구**로 바꾼다. 그 배지는 두 자리보다
    ///   5pt 남짓 넓어 긴 힌트(71pt)가 들어갈 자리를 먹는다 — 힌트는 이 행에서 **가장 먼저 양보하도록
    ///   설계된 요소**이고(PokeTitleRowWidthBudget 주석), 말줄임된 "3초 꾹 = 울트…" 보다 온전한
    ///   "3초 꾹" 이 낫다. 잔량 0 이면 충전 안내가 먼저이므로 이 규칙보다 앞선다.
    static func hint(balance: Int?, unlimited: Bool = false) -> String {
        if unlimited { return discover }
        guard let balance else { return discover }
        if balance <= 0 { return empty }
        return badgeOverflows(balance: balance) ? discoverShort : discover
    }

    /// 배지가 접힌 조합에서만 쓰는 짧은 발견성 문구. 홀드 시간은 여기서도 리터럴로 적지 않는다.
    static var discoverShort: String { "\(UltraChargeStyle.holdSecondsText)초 꾹" }

    /// 행 툴팁의 괄호 안 문구. 잔량이 없어도 **3초 홀드는 그대로 발사된다**(판정은 서버다) —
    /// 그래서 "못 쏜다"가 아니라 "없다 + 채우는 법"을 말한다.
    static func rowTooltip(balance: Int?, unlimited: Bool = false) -> String {
        (unlimited || (balance ?? 1) > 0)
            ? "콕 찌르기 (\(UltraChargeStyle.holdSecondsText)초 꾹 누르면 울트라)"
            : "콕 찌르기 (울트라 없음 — 상점에서 루비로)"
    }

    /// 배지 툴팁. 숫자 자체는 반드시 Text 로 그린다 — 툴팁은 픽셀을 만들지 않으므로
    /// 정보를 여기에만 두면 렌더 테스트가 통째로 눈이 먼다.
    /// 무제한일 때는 **기호의 뜻을 말로 푼다** — 배지가 그리는 것은 글리프 하나뿐이라,
    /// 그 자리에 잔량이 있던 것을 기억하는 사람은 ∞ 를 "못 읽었다"로 오해할 수 있다.
    /// "충전 방법"을 말하지 않는 것도 의도다: 충전할 것이 없는 사람에게 충전을 권하지 않는다.
    /// v0.3.56 부터는 **세 갈래 모두** "눌러서 보기"다 — 울트라 화면이 보유 수량만 그리게 되면서(사장님 지시 2026-10-16)
    /// 잔량이 있는 사람이 배지를 눌러 닿는 화면에는 충전 방법이 없다(캡션은 "N초 꾹 누르면 한 개 써요"). 옛 문구
    /// "눌러서 충전 방법 보기"는 그 화면이 미션 줄(매일 첫 근무 · 3시간마다)을 함께 그리던 때의 약속이었다.
    static func badgeHelp(balance: Int?, unlimited: Bool = false) -> String {
        if unlimited { return "울트라 무제한 — 눌러서 보기" }
        return balance.map { "울트라 \($0)장 — 눌러서 보기" } ?? "잔량을 아직 못 읽었어요 — 눌러서 보기"
    }
}

/// 콕찌르기 제목 행의 폭 예산(순수 계산 — 결정적 검증 지점).
/// 행 구성: `[뒤로 27][콕 찌르기][집중모드 50][Spacer ≥6][잔량 배지][힌트]` · spacing 8 × 5
///
/// TeamHeaderWidthBudget / FooterWidthBudget 과 같은 이유로 존재한다: 이 행에 무언가를 하나 더
/// 세우는 순간 **가장 유연한 요소(힌트 문구)가 먼저 말줄임된다.** 배지를 세운 것이 그 '하나 더'다.
/// 그리고 힌트는 `.fixedSize()` 라 넘쳐도 높이가 안 변한다 = **렌더 높이 테스트로는 안 잡힌다.**
/// 이 순수 계산이 그 사각지대의 유일한 방어망이다.
enum PokeTitleRowWidthBudget {
    /// 본문 열 316 - 패널 padding 12*2 = 292. (창이 414 로 넓어져도 본문 열은 316 그대로다 —
    /// CheckMenuView.contentColumnWidth 주석 참고.)
    static let contentWidth: CGFloat = 316 - 12 * 2
    static let iconButtonWidth: CGFloat = 27
    static let spacing: CGFloat = 8
    static let spacerMinWidth: CGFloat = 6
    /// "콕 찌르기"(subheadline bold · 한글 4 + 공백 1) 실측 폭.
    static let titleWidth: CGFloat = 57
    /// caption2(10pt) 한글 1자 근사. 라틴/숫자/공백은 이보다 좁으므로 한글로 재면 보수적이다.
    static let koreanCaptionGlyphWidth: CGFloat = 10
    /// 실제로 쓰는 가장 긴 힌트("3초 꾹 = 울트라")의 실측 폭. 한글 3자 + 라틴/기호/공백 7이라
    /// 글자수(10)로 재면 과대평가된다.
    static let longestHintWidth: CGFloat = 71
    /// '상점에서 사기 ›'(caption2 semibold — 셋째 판 파랑 문)의 폭. 0개는 한 자리 배지라 자리가 80pt 남는다(`hintWidth(digits: 1)`).
    /// 실측은 시험(UX3MegaphoneRenderTests)이 같은 글꼴로 다시 잰다.
    static let shopLinkWidth: CGFloat = 72
    /// [모두 읽음](caption2 bold "모두 읽음" + 캡슐 좌우 7×2)의 폭 — 안내 글자 자리를 빌리므로 `longestHintWidth` 이하여야 한다.
    /// 실측은 시험(V0381MarkAllReadTests)이 같은 글꼴로 다시 잰다.
    static let markAllReadWidth: CGFloat = 60

    /// 배지가 숫자로 그릴 수 있는 **최대 자릿수**.
    ///
    /// ★ **1 → 2 (2026-09-13, 울트라 보유 상한 폐지).** 예전에는 매일 자정에 잔량이 3 으로 깎여
    ///   한 자리로 고정이었다. 이제 루비로 얼마든지 살 수 있다. 계산상 여기가 천장이다:
    ///     1자리 힌트 80pt · **2자리 73pt** · 3자리 66pt — 가장 긴 힌트가 71pt 다.
    ///   그래서 `UltraBalanceText.badge` 가 99 를 넘으면 `99+` 로 접고, 그 조합에서는 힌트가
    ///   짧은 문구로 양보한다(아래 `hintWidthWhenOverflowing`).
    static let maxBadgeDigits = 2

    /// `99+` 배지가 숫자 자리에 그리는 글자의 폭(pt). caption2 bold 실측 근사 — 숫자 6.83×2 + "+" 6.2
    /// ≈ 20. 보수적으로 21 을 쓴다(∞ 항을 따로 둔 것과 같은 이유: 자릿수로 재면 예산이 거짓말한다).
    static let overflowGlyphWidth: CGFloat = 21
    /// 접힘 배지의 폭. 숫자 자리를 `99+` 로 바꾼 것 말고는 badgeWidth 와 같은 조립이다.
    static var overflowBadgeWidth: CGFloat { 12 + 10 + 3 + overflowGlyphWidth }

    /// 배지 폭: 캡슐 h-padding 6*2 + bolt 10 + 내부 간격 3 + 숫자(자릿수 × 7).
    static func badgeWidth(digits: Int) -> CGFloat { 12 + 10 + 3 + CGFloat(max(0, digits)) * 7 }

    /// 무제한 배지가 그리는 기호 "∞" 의 폭(pt). **숫자 한 자리보다 넓다** — 그래서 자릿수로 재지 않고
    /// 항을 따로 둔다(1자리인 척하면 예산이 조용히 2.3pt 씩 거짓말한다).
    ///
    /// **근거(실측, caption2 = 10pt bold · SF):** 숫자 6.83pt / "∞" 9.27pt.
    /// 보수적으로 10 을 쓴다. 그래도 **두 자리(14pt)보다는 좁다** — 그리고 이 파일에는
    /// `hintWidth(digits: 2) >= longestHintWidth` 를 못 박은 단언이 이미 있다(상한이 두 자리로
    /// 올라가는 날을 대비해 세워 둔 것). 즉 **무제한 배지의 여유는 그 단언이 이미 증명해 둔 여유의
    /// 부분집합이다** — 폭 예산을 늘릴 이유도, 기호를 더 좁은 것으로 바꿀 이유도 없다.
    /// (그래서 "무제한" 3글자를 배지에 넣는 선택은 기각했다: caption2 로 재도 21pt 라
    ///  3자리 숫자보다 넓어, 힌트가 말줄임되는 첫 번째 조합이 된다.)
    static let unlimitedGlyphWidth: CGFloat = 10

    /// 무제한 배지의 폭. 숫자 자리를 기호 하나로 바꾼 것 말고는 badgeWidth 와 같은 조립이다.
    static var unlimitedBadgeWidth: CGFloat { 12 + 10 + 3 + unlimitedGlyphWidth }

    /// 그 조합에서 힌트에 남는 폭(pt).
    static func hintWidth(digits: Int = maxBadgeDigits) -> CGFloat {
        contentWidth
            - iconButtonWidth - CheckFocusModeButton.width   // 뒤로 + 집중모드(2단 버튼, v0.3.0)
            - titleWidth
            - spacerMinWidth
            - badgeWidth(digits: digits)
            - spacing * 5
    }

    /// 그 폭에 말줄임 없이 들어가는 한글 글자수.
    static func hintKoreanGlyphs(digits: Int = maxBadgeDigits) -> Int {
        max(0, Int(hintWidth(digits: digits) / koreanCaptionGlyphWidth))
    }

    /// 접힘(`99+`) 배지가 섰을 때 힌트에 남는 폭(pt). 이 조합에서만 힌트가 짧은 문구로 양보한다.
    static var hintWidthWhenOverflowing: CGFloat {
        contentWidth
            - iconButtonWidth - CheckFocusModeButton.width
            - titleWidth
            - spacerMinWidth
            - overflowBadgeWidth
            - spacing * 5
    }

    /// 무제한 배지가 섰을 때 힌트에 남는 폭(pt). 관리자 화면에서만 성립하는 조합이라 따로 잰다.
    static var hintWidthWhenUnlimited: CGFloat {
        contentWidth
            - iconButtonWidth - CheckFocusModeButton.width
            - titleWidth
            - spacerMinWidth
            - unlimitedBadgeWidth
            - spacing * 5
    }

    static var hintKoreanGlyphsWhenUnlimited: Int {
        max(0, Int(hintWidthWhenUnlimited / koreanCaptionGlyphWidth))
    }
}

/// 제목 행 오른쪽 울트라 잔량 배지. **탭하면 울트라 화면**(보유 수량 — v0.3.56 부터 미션 줄은 레일 [미션])이 열린다 —
/// "0개인데 어떻게 채우죠?"라는 질문이 실제로 생기는 자리가 여기뿐이라 답도 여기에 붙인다.
///
/// **Menu 를 쓰지 않는다.** ImageRenderer 가 Menu 를 노란 상자로 그려 그 자리 픽셀 커버리지가 0이 되고,
/// 그러면 "배지가 통째로 사라진 회귀"를 렌더 테스트가 영영 못 잡는다(푸터가 Menu 를 걷어낸 뒤에야
/// 비로소 픽셀로 검증됐다는 기록이 그 대가를 이미 적어 뒀다). Button + .buttonStyle(.plain) 은
/// IconButton/PanelRetryButton 과 같은 관용구이고 이미 픽셀로 검증된 길이다.
struct UltraBalanceBadge: View {
    /// nil = 아직 모름. 숫자를 만들지 않고 번개만 흐리게 그린다(자리는 유지).
    let balance: Int?
    /// **서버가 말해 준** 무제한(관리자). true 면 숫자 자리에 기호 하나(∞)를 그린다.
    /// 기본값 false 라 이 값을 안 넘기는 자리(기존 호출부·테스트)는 지금과 **완전히 같다**.
    var isUnlimited: Bool = false
    let action: () -> Void

    @State private var hovering = false

    /// 무제한은 **비어 있지 않다.** 이 한 줄을 빼면 잔량 0 인 관리자의 배지가 회색으로 죽는다
    /// (관리자는 재화를 안 쓰므로 잔량이 0 에 머무는 것이 정상이다 — 서버는 그래도 발사한다).
    private var isEmpty: Bool { !isUnlimited && (balance ?? 1) <= 0 }
    private var tint: Color { isEmpty ? CheckTheme.secondaryText : CheckTheme.accent }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                // 무제한이면 잔량을 몰라도 그린다(∞ 는 잔량에서 파생되는 글자가 아니다).
                if isUnlimited || balance != nil {
                    Text(UltraBalanceText.badge(balance: balance ?? 0, unlimited: isUnlimited))
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            // 테두리를 남기는 이유는 미학이 아니라 **검증**이다: nil 일 때 아이콘만 흐리게 그리면
            // 패널 배경과의 픽셀 델타가 거의 0이라 배지 소실 회귀를 렌더가 못 잡는다.
            .background(Capsule().fill(tint.opacity(hovering ? 0.28 : 0.16)))
            .overlay(Capsule().stroke(tint.opacity(0.35), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        // 자리는 유지하고 숫자만 비운다 — 배지가 사라졌다 나타나면 제목 행 폭이 흔들린다
        // (IconButton.enabled 주석이 이미 "자리를 유지한 채 비활성만"으로 거부한 문제와 같은 것이다).
        .opacity(balance == nil && !isUnlimited ? 0.55 : 1)
        .fixedSize()
        .checkTooltip(UltraBalanceText.badgeHelp(balance: balance, unlimited: isUnlimited))
    }
}

/// 콕찌르기 빈 목록 자리 문구 선택(순수 로직, 결정적 검증 지점). 리그/토큰 보드의 EmptyMessage 와 같은 패턴이다:
/// 로드 성공했는데 비면 '아직 아무도 없음'(true), 로드 전/실패면 fallbackStatus(동기화 상태 문구)(false).
/// 집중 모드가 켜져 있을 때 콕찌르기 패널이 알려 주는 사실(순수 값 — 문구를 값으로 검증한다).
/// 토글이 아이콘 하나뿐이라, 켜 둔 것을 잊고 "왜 아무도 안 찌르지?" 하는 경로를 이 한 줄이 막는다.
enum PokeFocusNotice {
    /// 단계마다 **무엇이 다른지**를 말한다(v0.3.11, 2026-09-11 지적: "버튼만으론 1단과 2단의 차이를 모를 듯").
    /// 버튼은 "1단/2단" 이름만 그리므로 차이의 설명은 이 줄이 맡는다. 남은 시간은 넣지 않는다 — 292pt 한 줄에
    /// "(2시간 59분 남음)"까지 붙이면 실측 286.6pt 라 글꼴 차이 한 번에 두 줄로 넘어가 패널 높이가 흔들린다(툴팁이 말한다).
    /// 1단 길이는 상수에서 파생한다 — 문구에 "3시간"을 베껴 두지 않는다.
    ///
    /// ★ 2026-11-03(대표 요청 6): 받기만 막던 것이 **보내기도** 막는다(찌르기·울트라·메시지·이모티콘). 그래서 "받지 않아요"가 아니라
    ///   "주고받지 않아요"다 — 옛 문장으로 두면 켠 사람이 [보내기]가 왜 잠겼는지 모른다. 실측 10pt 249pt(2단) — 한 줄(≤272) 안이다.
    static func text(for stage: FocusStage) -> String? {
        switch stage {
        case .off: nil
        case .timed: "집중 모드 1단 — \(FocusModeButtonText.timedDurationText) 동안 찌르기·메시지를 주고받지 않아요"
        case .always: "집중 모드 2단 — 해제 전까지 찌르기·메시지를 주고받지 않아요"
        }
    }
}

enum PokeDirectoryEmptyMessage {
    static let noOthers = "아직 다른 사용자가 없어요"
    static func text(hasLoaded: Bool, fallbackStatus: String) -> String {
        hasLoaded ? noOthers : fallbackStatus
    }
}

// MARK: - 메시지 (콕 찌르기와 같은 폴링으로 도착한다)
//
// ★ **여기 있던 인라인 작성기(PokeMessageComposer)와 그 짝(PokeMessageCounter·PokeMessageInputFilter)은
//   v0.2.49 에서 통째로 걷어냈다.** 3글자였을 때는 맞는 자리였지만, 200자를 팝오버 292pt 폭에서 쓰는 것은
//   무리이고 — 무엇보다 **보내는 곳이 둘이면 이력도 둘로 갈린다.** 보내는 곳은 이제 메시지 창 하나다
//   (`CheckMessageView`). 되살리지 마라.
//
// 입력 시점 이모지 필터도 함께 사라졌다. 그 필터의 존재 이유는 자소/코드포인트 눈금 차이였는데
// (👨‍👩‍👧‍👦 = Swift 1 / Postgres 7), 창의 카운터가 코드포인트를 세면서 그 간극 자체가 없어졌다.
//
// 이 자리에 남은 것은 **수신 표시 한 줄**(PokeMessageReceiptStrip)뿐이다.

/// 팝오버 안의 '최근 받은 메시지 1건' 표시. 보낸이 별명 + 본문 + 언제 (+ 뒤에 더 있으면 "+N").
/// 캐릭터 말풍선(다른 담당)은 몇 초 뒤 사라지므로, 그 순간 자리를 비운 사람이 무언가 왔다는 것을
/// 알 수 있는 자리가 여기다.
///
/// ── v0.2.49 에서 고친 두 가지 ──
/// ① **`fixedSize()` 를 본문에서 걷어냈다.** 그 한 줄이 본문에게 "네가 원하는 폭을 전부 주겠다"고 말해,
///    200자 본문이 팝오버 폭(292pt)을 훌쩍 넘는 이상 폭을 요구했다 — 그러면 같은 행의 아바타·이름·"N분 전"이
///    통째로 밀려 잘린다. 3글자 시절에는 본문이 짧아 드러나지 않던 결함이고, 상한을 올린 날 즉시 터진다.
///    본문은 이제 **남는 폭을 받아 한 줄 말줄임**한다(`lineLimit(1)` + `truncationMode(.tail)`).
/// ② **누르면 그 사람과의 대화가 열린다.** 전문을 볼 수 있는 곳은 메시지 창뿐인데, 그전에는 이 줄이
///    막다른 표시였다 — "뭔가 왔다"만 말하고 읽을 길은 안 알려 주는 자리.
struct PokeMessageReceiptStrip: View {
    let message: ReceivedMessage
    let now: Date
    /// 이 건 뒤에 대기 중인 건수(스토어 waitingMessageCount). 0이면 아무것도 그리지 않는다.
    var waitingCount: Int = 0
    /// 눌렀을 때 열 대화(보낸이 userID). **기본값이 nil 인 이유는 렌더 테스트다** —
    /// 이 줄을 값만으로 그리던 기존 호출부가 무수정으로 컴파일된다.
    /// 인자는 `String` 이다(2026-09-11 지적 — 상대 없이 대화 화면에 들어가는 길을 타입으로 없앴다).
    /// 보낸이 id 를 모르는 건(옛 행)은 버튼이 아니라 **표시 줄**로만 그린다 — 눌러서 갈 대화가 없다.
    var onOpen: ((String) -> Void)? = nil

    static let height: CGFloat = 34

    /// "방금 / N분 전 / N시간 전"(순수 — 팀원 행의 "마지막 확인 N분 전"과 같은 눈금).
    static func ageText(receivedAt: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(receivedAt)))
        if seconds < 60 { return "방금" }
        if seconds < 3600 { return "\(seconds / 60)분 전" }
        return "\(seconds / 3600)시간 전"
    }

    var body: some View {
        if let onOpen, let peer = message.fromUserID, !peer.isEmpty {
            Button(action: { onOpen(peer) }) { strip }
                .buttonStyle(.plain)
                .checkTooltip("메시지 창에서 전문 보기")
                .accessibilityLabel("\(message.fromName)님이 보낸 메시지 — 눌러서 대화 열기")
                .accessibilityAddTraits(.isButton)
        } else {
            strip
        }
    }

    private var strip: some View {
        HStack(spacing: 8) {
            // 사진도 넘긴다 — 빠뜨리면 사진을 올린 사람이 이 줄에서만 캐릭터로 선다(아래 목록 행과 다른 얼굴).
            CheckAvatarView(name: message.fromName, userID: message.fromUserID, avatarURL: message.fromAvatarURL, size: 22)
            Text("\(message.fromName)님")
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .fixedSize()
            // 본문 자체가 주인공이라 캡슐로 띄운다(이름·시각보다 한 급 크게).
            // **`fixedSize()` 금지**(위 ① — 200자가 행을 밀어낸다). 남는 폭을 받아 말줄임한다.
            //
            // ★ 아잉이 이모티콘(v0.3.62)은 여기서 **"아잉이 기쁨"으로 읽힌다**. 이 줄은 34pt 짜리 글자 자리라
            //   그림을 그릴 수 없는데, 날것(`[아잉:기쁨]`)을 그대로 띄우면 사용자는 그것을 '깨진 메시지'로 읽는다.
            //   평범한 본문은 `AingStickerText.preview` 가 **손대지 않고** 그대로 돌려준다.
            // ★ 마크다운(대표 요청 2026-11-03 ③)은 여기서 **기호를 벗긴 한 줄**이다(`## 제목` → `제목`, `[글](주소)` → `글`).
            //   `ChatMarkdown.plainPreview` 가 이모티콘 규칙(`AingStickerText.preview`)을 먼저 거친다 — 위 갈래는 그대로다.
            Text(ChatMarkdown.plainPreview(message.body))
                .font(.subheadline.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Capsule().fill(CheckTheme.accent.opacity(0.16)))
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
            if waitingCount > 0 {
                Text("+\(waitingCount)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize()
            }
            Text(Self.ageText(receivedAt: message.createdAt, now: now))
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .frame(height: Self.height)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(CheckTheme.accent.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(CheckTheme.accent.opacity(0.32), lineWidth: 1)
                )
        )
        .contentShape(Rectangle())
    }
}

// MARK: - 팝오버 시계 게이트 + 초단위 잎 (v0.2.38 α)

extension WorkTimerStore {
    /// 팝오버가 열려 있을 때만 초침을 따라가는 **잎 뷰용** 시계.
    ///
    /// 닫혀 있으면(isMenuPresented == false) displayNow 를 **아예 읽지 않고** 고정값을 돌려준다 — Observation 은
    /// "읽은 것"만 관찰 등록하므로, 닫힌 팝오버의 잎은 티커가 매초 displayNow 를 써도 무효화되지 않는다.
    /// isMenuPresented 자체는 관찰 대상이 아니라(@ObservationIgnored) 이 분기가 재평가를 만들지는 않는다:
    ///  · 열림→닫힘: 마지막으로 열린 채 평가된 잎은 displayNow 를 등록해 뒀으므로 **다음 한 틱**에 다시 평가되고,
    ///    그때 닫힌 가지로 옮겨 앉아 등록이 사라진다(그 뒤로는 조용하다).
    ///  · 닫힘→열림: 등록이 없어 setMenuPresented(true) 의 displayNow 갱신으로는 깨어나지 못한다 — 그래서
    ///    MenuClockLeaf 가 창의 키 상태(controlActiveState)에 의존해, 창이 다시 키를 얻는 순간 한 번 재평가된다.
    ///
    /// 고정값이 distantPast 인 이유: 닫힌 동안 시계가 "아직 시작 안 함"으로 읽히면 쿨타임은 전부 진행 중, 연결 경고는
    /// 꺼짐, 수신 시각은 "방금"이 된다 — 아무도 보지 않는 상태의 값이지만, 재오픈 첫 프레임에 혹시 한 번 보이더라도
    /// **찌를 수 있는 걸 못 찌르는 쪽**(안전한 쪽)으로 틀린다. distantFuture 면 반대로 쿨타임 중인 대상이 활성으로
    /// 보여 눌렀다가 서버 거절을 받는다. 게다가 pokeCooldownUntil 은 디렉토리를 받을 때마다 만료분이 지워지므로
    /// "진행 중"으로 읽히는 대상은 실제로 쿨타임 중인 사람뿐이다.
    var menuClockNow: Date {
        isMenuPresented ? displayNow : Self.menuClockFrozen
    }

    /// 닫힌 팝오버의 시계 값(위 주석). 테스트가 같은 값을 기대치로 쓴다.
    static let menuClockFrozen = Date.distantPast

    /// 리그(팀 순위판)의 **주 판정용** 시계. `displayNow` 를 그대로 돌려준다 — `menuClockNow` 와 달리
    /// 닫힌 동안에도 `distantPast` 로 치환하지 **않는다.**
    ///
    /// 왜 갈라 두는가: **주 판정은 얼어붙은 값이 안전한 쪽으로 틀리지 않는다.** `distantPast` 를 '지금'으로 주면
    /// `TeamLeagueWeekNavigator.offset(forKey:now:)` 의 clamp(0...6) 이 거대한 음수를 전부 0 으로 접어
    /// **모든 과거 주가 offset 0 = '이번 주'로 읽힌다**(행 쪽 `TeamLeaderboardEntry.isPastWeek(now:)` 도 같이
    /// false 가 된다). 그러면 6주 전 표가 통째로 "팀별 이번 주" 제목을 달고, 과거 주 한 줄(`LeagueWeekNote`)이
    /// 사라지며, 행 캡션이 과거 주 갈래를 안 타서 workingCount(과거 주엔 언제나 0)를 써 **전 팀 "0명 근무중"** 이
    /// 된다 — `CheckComponents.swift` 의 `LeaderboardRow.caption` 이 주석으로 못 박아 **없앤 바로 그 화면**이다.
    /// 쿨타임·연결 경고와 달리 여기엔 "못 찌르는 쪽"에 해당하는 안전한 극단이 없다(distantFuture 도 clamp 로 0 이다).
    ///
    /// `displayNow` 는 닫혀도 **마지막 실제 시각**이라(`WorkTimerStore.swift` 의 `if isMenuPresented` 게이트가
    /// 미는 것만 멈추고 값은 남긴다) 주 판정이 언제나 맞다. 열 때 `displayNow = clock()` 으로 되맞춰진다.
    /// 성능은 그대로다 — 호출부가 **값이 아니라 클로저**로 넘겨 패널 body 안에서만 읽기 때문이다.
    var leagueClockNow: Date {
        displayNow
    }
}

/// 초 단위 값을 **이 뷰 안에서만** 읽게 하는 잎.
///
/// `read` 를 여기 body 에서 부르므로 그 안에서 읽은 store.displayNow(=menuClockNow) 의 관찰 등록은 이 잎에만 남고,
/// 부모(행·패널·팝오버 루트)는 매초 무효화되지 않는다. 팝오버 트리 안에서 초 단위 값이 필요한 자리는 **전부** 이 잎을
/// 거쳐야 한다 — 부모 body 에서 `read()` 를 한 번이라도 직접 부르면 그 부모부터 위로 초당 재평가가 되살아난다
/// (V0238MenuTests 가 루트/패널/행의 재평가 횟수를 잰다).
///
/// controlActiveState 를 읽는 이유는 값이 아니라 **재평가 시점**이다: 팝오버가 닫혀 있는 동안 menuClockNow 는
/// displayNow 를 읽지 않아 이 잎의 관찰 등록이 비는데, 그 상태로는 다시 열려도 스스로 깨어날 길이 없다.
/// 창이 키를 얻고 잃을 때 이 환경값이 바뀌므로(WindowAnchorAccessor 가 setMenuPresented 에 쓰는 것과 같은
/// 창 사건) 재오픈 순간 이 잎이 한 번 평가되고, 그 평가가 displayNow 를 다시 등록한다.
struct MenuClockLeaf<Value, Content: View>: View {
    /// 초 단위 값 읽기(쿨타임 잔여 초·현재 시각·연결 경고 여부). **이 body 밖에서 부르지 마라.**
    let read: () -> Value
    @ViewBuilder let content: (Value) -> Content
    @Environment(\.controlActiveState) private var controlActiveState

    var body: some View {
        // 재오픈 트리거(위 주석). 값은 판정에 쓰지 않는다 — 헤드리스 렌더(ImageRenderer)의 기본값(.key)에 기대지 않기 위해서다.
        let _ = controlActiveState
        #if DEBUG
        let _ = PokePanelRenderProbe.noteLeafBody()
        #endif
        content(read())
    }
}

#if DEBUG
/// 테스트 전용 계측(DEBUG 빌드에만 존재 — 릴리스 경로는 이 타입을 모른다).
/// "displayNow 를 60번 밀어도 패널 body·정렬·행 본체는 0번, 잎만 60번"을 V0238MenuTests 가 여기서 읽는다.
@MainActor
enum PokePanelRenderProbe {
    /// PokePanel.body 평가 횟수.
    static var panelBodies = 0
    /// PokePanel 이 목록을 정렬한 횟수(body 당 정확히 1회여야 한다 — panelBodies 와 같아야 한다).
    static var sortCalls = 0
    /// PokeDirectoryRowView.body 평가 횟수(행 본체 — 초를 몰라야 한다).
    static var rowBodies = 0
    /// MenuClockLeaf.body 평가 횟수(초 단위 잎 — 매초 도는 유일한 자리).
    static var leafBodies = 0

    static func reset() {
        panelBodies = 0
        sortCalls = 0
        rowBodies = 0
        leafBodies = 0
    }
    static func notePanelBody() { panelBodies += 1 }
    static func noteRowBody() { rowBodies += 1 }
    static func noteLeafBody() { leafBodies += 1 }
}
#endif

/// 콕찌르기 목록 순서(v0.3.65 — 순수 · 결정적 검증 지점). **합치는 자리가 여기 하나다**: 메시지 안 읽음 ∪ 안 본 찌르기를 만들어
/// 코어 `sortedForPokeDisplay(unreadPeerIDs:workKnown:)`(안 읽음 → 근무중 → 이름 → id)에 넘긴다. 행의 점(`PokeRowUnreadMark`)도 같은 두 집합을 본다 —
/// 순서와 점이 다른 집합을 보면 "맨 위에 올라왔는데 점이 없는" 사람이 생긴다.
enum PokePanelOrder {
    static func sorted(
        _ entries: [PokeDirectoryEntry],
        unreadMessagePeerIDs: Set<String>,
        unreadPokePeerIDs: Set<String>
    ) -> [PokeDirectoryEntry] {
        // 근무 축은 늘 쓴다 — 맥 명부(app_user_directory)는 isWorking 과 함께 와서 "근무 여부 모름" 구간이 없다.
        entries.sortedForPokeDisplay(unreadPeerIDs: unreadMessagePeerIDs.union(unreadPokePeerIDs), workKnown: true)
    }
}

/// 목록 행 말풍선 버튼의 안 읽음(v0.3.65). 점은 메시지든 찌르기든 하나지만, **말은 갈린다** — 찌르기만 있는 사람에게
/// "안 읽은 메시지가 있어요"라고 읽어 주면 대화를 열어도 새 메시지가 없다.
enum PokeRowUnreadMark: Equatable, Sendable {
    case none
    /// 안 읽은 메시지가 있다(찌르기도 있을 수 있다 — 메시지가 더 큰 소식이라 그 말을 한다).
    case messages
    /// 안 본 찌르기만 있다.
    case pokesOnly

    static func of(_ userID: String, unreadMessagePeerIDs: Set<String>, unreadPokePeerIDs: Set<String>) -> PokeRowUnreadMark {
        if unreadMessagePeerIDs.contains(userID) { return .messages }
        if unreadPokePeerIDs.contains(userID) { return .pokesOnly }
        return .none
    }

    var showsDot: Bool { self != .none }

    func tooltip(name: String) -> String {
        switch self {
        case .none: return "\(name)님과의 대화 열기"
        case .messages: return "\(name)님과의 대화 — 안 읽은 메시지가 있어요"
        case .pokesOnly: return "\(name)님과의 대화 — 안 본 찌르기가 있어요"
        }
    }
}

/// 말풍선 단추 모서리의 안 읽음 표시(12-18 새 항목 8 · 대표 #d_Qnctgb8iREk0 "지금 하기" — 12-07 제보 '콕인지 메시지인지 열어 봐야 안다').
/// 새 메시지는 **지금 점 그대로**(accent 7pt · panel 테두리). 콕만 온 자리는 같은 자리 · 같은 크기 · 같은 색의 **빈 고리** —
/// 찬 점(메시지)보다 한 급 가볍다. 대표 #d_OqWyOVjUKvlf 메모 "메세지가 더 중요한거고 콕찌르기는 덜 중요한거라"
/// (첫 안 '파란 원 · 흰 손가락'은 콕이 더 커 보여 되돌림) → #d_rt4ppfvCvcmx "가 · 빈 고리로 넣기".
/// 새 줄·숫자를 더하지 않는다. 툴팁·접근성 말은 `PokeRowUnreadMark.tooltip`.
struct PokeRowUnreadBadge: View {
    let mark: PokeRowUnreadMark

    var body: some View {
        switch mark {
        case .none:
            EmptyView()
        case .messages:
            Circle()
                .fill(CheckTheme.accent)
                .frame(width: 7, height: 7)
                .overlay(Circle().stroke(CheckTheme.panel, lineWidth: 1.5))
                .offset(x: 1, y: -1)
                .accessibilityHidden(true)
        case .pokesOnly:
            Circle()
                .strokeBorder(CheckTheme.accent, lineWidth: 1.5)
                .background(Circle().fill(CheckTheme.panel))
                .frame(width: 7, height: 7)
                .overlay(Circle().stroke(CheckTheme.panel, lineWidth: 1.5))
                .offset(x: 1, y: -1)
                .accessibilityHidden(true)
        }
    }
}

/// 팀 카드 자리를 대체하는 콕찌르기 페이지(앱 로그인 사용자 전체). 리그/토큰 보드와 같은 뼈대다:
/// 뒤로 버튼 + 제목 + (조건부 안내줄) + 고정 행높이 리스트(maxVisibleRows 초과 시 스크롤). 행은 아바타 + 이름 +
/// 상태 칩(집중/근무중/자리비움) + 우측 찌르기 버튼(손가락 아이콘: 가능=accent 원형, 쿨타임/내 비근무/집중/대상 자리비움=흐린 비활성).
/// 자리비움 대상은 찌를 수 없다(서버 강제, 클라 선게이트). store 값을 값+클로저로만 받아 렌더 테스트 친화적으로 유지한다.
///
/// **초 단위 시계는 이 패널 body 가 읽지 않는다.** 쿨타임 잔여·수신 시각·연결 경고는 읽기 클로저로 받아 MenuClockLeaf
/// 안에서만 푼다 — 그래서 티커가 매초 다시 그리는 것은 행 속 버튼 하나·작성기·수신 줄·안내줄이고, 목록 정렬과 26행
/// 레이아웃은 입력(entries 등)이 바뀔 때만 돈다.
private struct PokePanel: View {
    // 사용자 목록(store 는 근무중 먼저·이름순으로 들고 있다). 뷰는 안 읽음 → 근무중 → 이름으로 다시 정렬한다(v0.3.65 · `PokePanelOrder`).
    let entries: [PokeDirectoryEntry]
    // 내가 근무중인지. 비근무면 어떤 대상도 찌를 수 없다(서버 강제) — 안내줄 + 버튼 비활성으로 반영한다.
    let isMyselfWorking: Bool
    // 디렉토리 첫 성공 로드 여부. 빈 목록 문구를 '아직 없음'(true) vs 로드 전/실패 fallbackStatus(false)로 가른다.
    let hasLoaded: Bool
    // 아직 로드 전/실패 시 빈 목록 자리에 표시할 안내 문구(동기화 상태 문구).
    let fallbackStatus: String
    // 상단 1줄 안내(찌르기 실패 사유 등). 있으면 우선 노출한다(주황 계열).
    let notice: String?
    // 현재 시각 읽기(수신 메시지의 "방금/N분 전"). **패널 body 는 부르지 않는다** — 수신 줄 잎(MenuClockLeaf)이 부른다.
    // v0.2.37 까지는 `now: Date` 값이었고, 그 한 줄이 팝오버 루트에 displayNow 관찰을 등록해 트리 전체를 매초 돌렸다.
    let clock: () -> Date
    // 대상별 쿨타임 잔여 초 읽기(0이면 찌르기 가능). 행마다 `{ cooldownRemaining(entry.userID) }` 로 **다시 감싸서** 내리고,
    // 실제 호출은 행 속 찌르기 버튼 잎만 한다 — 여기서 값으로 풀면 이 패널 body 가 초당 재평가로 돌아간다.
    let cooldownRemaining: (String) -> Int
    let onPoke: (String) -> Void
    // 울트라 발사(3초 꾹). 일반 찌르기와 **다른 RPC**라 콜백을 나눠 받는다.
    // 3초를 다 누르면 canUltra 와 **무관하게** 호출된다 — 하루 한도는 서버가 판정한다(PokeChargeButton 주석).
    let onUltra: (String) -> Void
    // 내 울트라 **잔량**(재화 — 이월된다). nil = 아직 모름.
    // **표시 전용이다. 발사 게이트로 쓰지 마라** — 판정은 서버 ultra_poke_user 한 곳이고,
    // 잔량은 미션으로 **그날 중에 늘어난다**. 0이라고 클라가 막으면 미션을 채워 잔량이 생긴 뒤에도
    // 그 화면은 다음 sync 까지 계속 잠겨 있다(구버전 v0.2.30 이 정확히 그 결함이었다).
    let ultraBalance: Int?
    // 내가 **잔량 제한을 받지 않는가**(관리자). 서버 ultra_wallet_sync 가 말해 준 값을 스토어가 나른다.
    // 클라가 role 로 추측하지 않는다 — 그 판정은 서버 한 곳이다(WorkTimerStore.ultraUnlimited 주석).
    // 기본값 false 라 관리자가 아닌 사람의 화면은 지금과 **글자 하나까지 같다**.
    var ultraUnlimited: Bool = false
    // 잔량 배지 탭 → 울트라 화면(보유 수량 + 얻는 법 한 줄 — "상점에서 루비로 사요"). "0개인데 어떻게 채우죠?"의 답이 있는 자리다.
    var onOpenUltraPanel: () -> Void = {}
    // 울트라 0개일 때 안내 글자 자리의 파랑 '상점에서 사기 ›'(셋째 판 4-2-2 · 대표 4번). 상점 [소모품]을 연다.
    var onOpenShopForUltra: () -> Void = {}
    // 찌르기 **수신** 연결이 끊겼는가(PokeConnectionNotice.shouldWarn 결과) 읽기. 안내줄 최우선 가지가 된다.
    // 판정이 시계를 읽으므로(재연결 유예 경과) 값이 아니라 클로저다 — 안내줄 잎(PokePanelNoticeLine)이 부른다.
    var isPokeDisconnected: () -> Bool = { false }
    // 집중 모드(내 수신 거부) 상태와 토글. 값+클로저로만 받아 이 패널을 렌더 테스트 친화적으로 유지한다.
    var isFocusMode: Bool = false
    var onToggleFocusMode: () -> Void = {}
    // 집중 모드 단계 읽기(1단 남은 시간 포함). **이 패널 body 에서 부르지 마라** — CheckFocusModeButton 의 잎만 부른다.
    var focusStage: () -> FocusStageFace = { .off }
    // 그 사람과의 대화 열기(대상 userID). **옵셔널이 아니다**(2026-09-11 지적) — 상대 없이 대화 화면에
    // 들어가는 길이 없어야 한다. `(String?) -> Void` 로 되돌리지 마라: 행은 언제나 id 를 들고 있어 넓혀도
    // 아무 호출부가 안 깨지고, 그 사이 nil 로 들어올 문이 조용히 다시 열린다.
    //
    // ★ **여기서 보내지 않는다**(v0.2.49). 옛 `onSendMessage`/`messageCooldownRemaining` 은 통째로 지웠다:
    //   보내는 곳이 둘이면 이력도 둘로 갈리고, 메시지에는 이제 쿨타임 자체가 없다(찌르기만 60초다).
    //   `messageCooldownRemaining` 을 이 파일에 되살리면 그건 곧 화면에 카운트다운이 돌아온다는 뜻이다.
    var onOpenMessages: (String) -> Void = { _ in }
    // 사람 프로필 카드 열기(2026-12-05 — 얼굴 · 이름). nil 이면 행은 지금처럼 그림만(렌더 시험의 기본).
    var onOpenProfile: ((PokeDirectoryEntry) -> Void)? = nil
    // 안 읽은 것이 있는 상대들(스토어 파생값). 말풍선 버튼 위에 점 하나로 붙는다.
    //
    // **왜 지금 생겼나**(v0.2.50): 안 읽음을 말하던 자리는 메시지 창의 왼쪽 대화 목록이었는데 그 목록이
    // 사라졌다(사용자 지시 1). 남은 자리가 이 버튼뿐이라, 안 넣으면 "안 읽음"이라는 개념이 앱에서 통째로
    // 사라진다 — 스토어의 `unreadMessagePeerIDs`/`messageReadStamps` 도 그 순간 아무도 안 읽는 값이 된다.
    var unreadMessagePeerIDs: Set<String> = []
    // 안 본 찌르기가 있는 상대들(v0.3.65). 위 메시지 집합과 **합집합**이 목록 순서와 행의 점이다(`PokePanelOrder`).
    // 따로 받는 이유는 행의 보이스오버 문구 하나다 — 찌르기만 있는 사람에게 "안 읽은 메시지가 있어요"라고 말하면 거짓이다.
    var unreadPokePeerIDs: Set<String> = []
    // [모두 읽음](2026-11-10 대표 결정) — 안 읽은 대화(메시지 ∪ 찌르기)가 있을 때만 머리 줄의 안내 글자 자리에 선다.
    var onMarkAllRead: () -> Void = {}
    // 메시지 전송 결과 1줄 안내. 찌르기 notice 와 **다른 칸**이라 따로 받는다(스토어가 상태를 나눠 둔 이유와 같다).
    // 창에서 보낸 결과지만 이 줄도 함께 읽는다 — 같은 계정의 같은 사실이라 두 화면이 다른 말을 하면 안 된다.
    var messageNotice: String? = nil
    // ★ 목록 위 '받은 메시지' 띠(`PokeMessageReceiptStrip`)는 셋째 판 4-4-6 ③에서 뺐다 — 띠가 서면 사람이 3줄만 보였다.
    //   받은 메시지는 보낸 사람 줄 메시지 단추의 파란 점(`unreadMessagePeerIDs`)이 말하고, 글은 눌러서 대화에서 본다.
    //   사람 줄 둘째 줄 미리 보기(둘째 판)도 넣지 않는다. 되살리지 마라.
    let onBack: () -> Void
    // 목록 위쪽에서 배너/토큰 행이 먹은 높이(pt). 그만큼 무스크롤 표시 행수를 줄여 창 상한을 지킨다.
    var extraChromeHeight: CGFloat = 0
    // 스냅샷 전용: 초과 리스트를 ScrollView 대신 클립으로 그린다(ImageRenderer 육안 확인용). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    // 스냅샷 전용: 이름 찾기 칸을 AppKit 칸 대신 글자로 그린다(`CheckMenuView.previewPlainTextEditors`). 앱은 false.
    var plainTextEditors: Bool = false
    // 목록 거르기 칸 '전체 · 근무중 · 자리비움'(2026-11-18 제보). 고른 칸은 스토어가 들고(`pokePresenceFilter`) 패널은 값 + 클로저로만 받는다 —
    // 렌더 시험이 칸마다 그릴 수 있게. 시계를 안 읽는 값이라 잎으로 가둘 이유가 없다. 기본값(전체)이면 거르는 것이 없다.
    var presenceFilter: PokePresenceFilter = .all
    var onSelectPresenceFilter: (PokePresenceFilter) -> Void = { _ in }
    // 맨 위 '그룹 대화방' 묶음(12-01 대표 "단체방도 콕/메세지 창으로 위치하게"). 비면 묶음을 세우지 않는다(켜는 날 전 · 개인 · legacy 그대로).
    var groupRooms: [GroupChatRoomRow] = []
    var onOpenGroupRoom: (String) -> Void = { _ in }
    // 묶음 접기(셋째 판 4-4-6 ①) — 스토어가 기억한다(`pokeGroupRoomsCollapsed`).
    var groupRoomsCollapsed: Bool = false
    var onToggleGroupRoomsCollapsed: () -> Void = {}
    // 그룹 칩(셋째 판 4-4-6 ② — 홈 '● N명 근무중 ›'으로 들어온 때만). nil 이면 칩 줄이 없다. `groupScopeMembers` 가 남길 사람.
    var groupScope: PokeGroupScope? = nil
    var groupScopeMembers: Set<String>? = nil
    var onClearGroupScope: () -> Void = {}

    // 이름 찾기(2026-11-10 제보 "콕 찌르기에서 검색기능있으면 좋겠어요"). 패널이 내려가면 함께 사라진다 — 다시 열면 빈 칸.
    // ★ `private` 을 붙이지 마라: 이 둘이 private 이면 멤버와이즈 init 이 private 이 되어 CheckMenuView 가 이 패널을 못 만든다.
    /// 확정된 검색 글자(편집기 바인딩). 처음 값은 스냅샷만 넣는다.
    @State var searchDraft: String = ""
    /// 뷰에 그려진 검색 글자(치는 중인 음절 포함 — `PokeSearchBox`). 있으면 거르기는 이 값을 먼저 본다.
    @State var searchRendered: String? = nil

    // v0.2.34: `@State isChargingUltra` 를 지웠다. 잔량이 배지로 **상시** 보이므로 "꾹 누르는 동안에만
    // 숫자를 말하는" 분기가 필요 없어졌고, 그 한 비트가 3초 홀드마다 이 패널(목록 26행 포함)을
    // 두 번 재평가하던 경로였다. 부수 정리가 아니라 이득이다.

    // ★ 작성기 펼침 상태(`composingUserID`/`draft`)는 v0.2.49 에서 사라졌다 — 이 패널은 더 이상
    //   무언가를 펼치지 않는다. 말풍선 버튼은 **창을 열 뿐**이라, 목록 높이 예산도 다시 단순해졌다
    //   (펼침 덩어리가 없으니 `composerBlockHeight` 도 없다).

    // 행 고정 높이·간격. 아바타(26pt) + 이름/상태 칩 한 줄이라 팀원 행보다 낮게 둔다.
    // ★ v0.3.51: 상태메시지가 **있는** 사람의 행만 아래로 한 줄 자란다(`PokeDirectoryRowView.statusRowHeight` = 62).
    //   없는 사람은 지금과 한 픽셀도 다르지 않은 48pt 다. 높이 규칙은 행 쪽 한 곳(`rowHeight(for:)`)에만 있다.
    private static let rowHeight: CGFloat = PokeDirectoryRowView.plainRowHeight
    private static let rowSpacing: CGFloat = 8
    // 스크롤 없이 그대로 보여 주는 최대 인원. 행이 낮아(48pt) 7행까지 창 높이 상한(≤700pt) 안에 든다
    // (리스트 높이 7*48 + 6*8 = 384pt).
    // ★ v0.3.51 부터 이 수는 **행 수가 아니라 점(pt) 예산의 단위**다: 목록 상한은 여전히 `7행짜리 48pt 목록`의 높이(384 −
    //   위에 얹힌 것)이고, 상태가 있는 행이 섞이면 그 높이 안에 **더 적은 사람**이 들어가고 나머지는 스크롤로 밀린다.
    //   행 수로 세면 상태 행 7개가 7×62 + 6×8 = 482pt 로 예산을 98pt 넘겨 팝오버가 700pt 를 뚫고 푸터가 잘린다.
    static let maxVisibleRows = 7

    // 배너/토큰 행이 먹은 높이를 반영한 실제 무스크롤 표시 행수(기본은 maxVisibleRows).
    // 받은 메시지 줄도 목록 **위에** 얹히므로 같은 예산에 넣는다 — 안 넣으면 그 줄이 뜬 날만 창이 상한을 넘는다.
    private var visibleRows: Int {
        ListRowBudget.visibleRows(
            maxVisibleRows: Self.maxVisibleRows,
            rowHeight: Self.rowHeight,
            rowSpacing: Self.rowSpacing,
            extraChromeHeight: extraChromeHeight + searchRowHeight + groupRoomsHeight + groupScopeHeight
        )
    }

    /// '그룹 대화방' 묶음이 먹는 높이(묶음 + 바깥 VStack 간격 12). 사람 줄 예산에서 뺀다(접으면 머리 한 줄만).
    private var groupRoomsHeight: CGFloat {
        groupRooms.isEmpty ? 0 : GroupChatRoomsLayout.height(rowCount: groupRooms.count, collapsed: groupRoomsCollapsed) + 12
    }

    /// 그룹 칩 줄이 먹는 높이(칩 줄 + 간격 12). 칩이 없으면 0.
    private var groupScopeHeight: CGFloat {
        groupScope == nil ? 0 : PokeGroupScopeChip.height + 12
    }

    /// 이름 찾기 칸이 먹는 높이(칸 + 바깥 VStack 간격 12). 목록이 비면 칸을 세우지 않으므로 0 이다.
    /// 받은 메시지 줄과 같은 이유로 목록 예산에 넣는다 — 안 넣으면 칸 높이만큼 창이 700pt 상한을 넘는다.
    /// 근무 칸(2026-11-18)은 **같은 줄** 오른쪽이라 이 값에 아무것도 더하지 않는다(`PokeSearchFilterRow`).
    private var searchRowHeight: CGFloat {
        entries.isEmpty ? 0 : PokeSearchBox.height + 12
    }

    /// 지금 거르는 글자. 그려진 글자(치는 중 음절 포함)가 있으면 그것, 아직 못 들었으면 확정 글자.
    private var searchQuery: String { searchRendered ?? searchDraft }

    var body: some View {
        #if DEBUG
        let _ = PokePanelRenderProbe.notePanelBody()
        #endif
        // 정렬은 body 당 **1회**. 아래 rowCount/entryList/rows 가 이 결과를 나눠 쓴다 — 예전엔 computed 프로퍼티라
        // 한 body 에 세 번 정렬했고, 그 body 가 매초 돌았다. 정렬 키는 안 읽음·근무중 여부·이름뿐이라(쿨타임은 안 들어간다)
        // 초침이 순서를 바꿀 일도 없다 — 순서는 entries 나 안 읽음 집합이 바뀔 때만 바뀐다(v0.3.65 — 안 읽은 사람이 맨 위).
        let sorted = Self.sortedForDisplay(entries, unreadMessages: unreadMessagePeerIDs, unreadPokes: unreadPokePeerIDs)
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                Text("콕 찌르기")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                // 집중 모드 2단 버튼(v0.3.0). 보내는 화면에 두는 이유는 사람들이 '찌르기'를 떠올리는 자리가
                // 여기뿐이라서다 — 설정을 따로 파면 켠 사실을 잊고, 끄는 길도 못 찾는다.
                CheckFocusModeButton(read: focusStage, action: onToggleFocusMode)
                Spacer(minLength: 6)
                // 잔량 **상시** 표시. 예전엔 3초 꾹 누르는 동안에만 보였는데(PokeUltraHint 의 isCharging 분기),
                // 재화가 된 지금 그건 "지갑을 열어야만 잔고를 볼 수 있는" 설계다.
                // 새 줄이 아니라 제목 행의 남는 폭에 얹는다 — 줄을 하나 더하면 패널 높이가 커져
                // 창 높이 상한(700pt) 예산을 갉아먹는다(PokeTitleRowWidthBudget 이 그 폭을 지킨다).
                UltraBalanceBadge(
                    balance: ultraBalance,
                    // 무제한이면 숫자 대신 ∞ 를 그린다 — 새 줄을 만들지 않고 **같은 자리**에서 바뀐다.
                    isUnlimited: ultraUnlimited,
                    action: onOpenUltraPanel
                )
                // 안 읽은 대화가 있으면 안내 글자 자리에 [모두 읽음](2026-11-10 대표 결정 — 찌르기까지 한 번에). **같은 자리 · 더 좁다**
                // (`PokeTitleRowWidthBudget.markAllReadWidth` ≤ 가장 긴 안내 글자) — 머리 줄 폭 · 패널 높이가 그대로다.
                // 대화방(12-01)에 안 읽은 글이 있어도 선다 — 1:1 · 찌르기 · 대화방을 한 번에(아이폰 메시지 탭 [모두 읽음]과 같은 범위).
                if !unreadMessagePeerIDs.isEmpty || !unreadPokePeerIDs.isEmpty || groupRooms.contains(where: { $0.unread > 0 }) {
                    PokeMarkAllReadButton(action: onMarkAllRead)
                } else if UltraBalanceText.showsShopLink(balance: ultraBalance, unlimited: ultraUnlimited) {
                    // 0개면 같은 자리에 파랑 '상점에서 사기 ›'(셋째 판 4-2-2) — 흐린 글이라 눌리지 않던 길을 누르는 문으로.
                    // 폭은 가장 긴 안내 글자 안이다(`PokeTitleRowWidthBudget.shopLinkWidth`). 단추는 `CheckPokeUX3Views.swift`.
                    PokeUltraShopLink(action: onOpenShopForUltra)
                } else {
                    // 발견성 문구는 그대로 산다. 무제한인 사람에겐 0개 갈아 끼움이 없다(채울 것이 없다).
                    Text(UltraBalanceText.hint(balance: ultraBalance, unlimited: ultraUnlimited))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .fixedSize()
                }
            }
            PanelDivider()
            // 그룹 대화방(12-01) — 맨 위 고정 묶음. 1:1 대화를 여는 이 목록에서 단체방에도 들어간다(아이폰 메시지 탭 맨 위 묶음과 같은 줄).
            if !groupRooms.isEmpty {
                GroupChatRoomsSection(rows: groupRooms, clock: clock, onOpen: onOpenGroupRoom,
                                      clipsOverflow: clipsOverflowInsteadOfScroll,
                                      collapsed: groupRoomsCollapsed, onToggleCollapsed: onToggleGroupRoomsCollapsed)
            }
            // 그룹 칩(홈 칩으로 들어온 때만) — 대화방 머리 아래 · 찾기 줄 위. ✕ 로 풀면 칩 줄째 빠진다.
            if let groupScope {
                HStack(spacing: 6) {
                    PokeGroupScopeChip(scope: groupScope, onClear: onClearGroupScope)
                    Spacer(minLength: 0)
                }
            }
            // 안내줄: notice 우선(주황), 없고 내가 비근무면 안내(회색), 근무중+notice nil 이면 생략(상단 앵커 유지).
            // 연결 끊김 판정이 시계를 읽으므로 줄 전체가 잎이다 — 어느 문구가 뜨는지, 뜨는지 자체를 잎이 정한다.
            PokePanelNoticeLine(
                isPokeDisconnected: isPokeDisconnected,
                messageNotice: messageNotice,
                notice: notice,
                isMyselfWorking: isMyselfWorking,
                isFocusMode: isFocusMode,
                focusStage: focusStage
            )
            // 이름 찾기(2026-11-10) + 근무 칸(2026-11-18). 목록 바로 위 · 사람이 있을 때만 · **한 줄**이다(새 높이 0 — `searchRowHeight` 그대로).
            // 거르기는 **정렬한 뒤** 빼기만 한다 — 순서는 그대로다. 이름 찾기와 근무 칸은 함께 건다(AND).
            // 고른 칸에 가려진 안 읽은 사람이 있으면 그 사람이 든 칸에 점이 찍힌다(`segmentsHidingUnread` — 전체를 골랐으면 없다).
            if !sorted.isEmpty {
                PokeSearchFilterRow(
                    presence: presenceFilter,
                    hidingUnread: PokePresenceFilter.segmentsHidingUnread(
                        PokeDirectoryNarrowing.scoped(sorted, members: groupScopeMembers), selected: presenceFilter,
                        unreadMessagePeerIDs: unreadMessagePeerIDs, unreadPokePeerIDs: unreadPokePeerIDs
                    ),
                    onSelect: onSelectPresenceFilter
                ) {
                    PokeSearchBox(draft: $searchDraft, rendered: $searchRendered, rendersPlainText: plainTextEditors)
                }
            }
            // 사람이 없으면 칸이 없으니 거르는 중도 아니다 — 빈 목록 문구('아직 다른 사용자가 없어요')를 그대로 둔다(`PokeDirectoryNarrowing`).
            entryList(PokeDirectoryNarrowing.apply(sorted, query: searchQuery, presence: presenceFilter, members: groupScopeMembers),
                      all: PokeDirectoryNarrowing.scoped(sorted, members: groupScopeMembers))
        }
        .padding(12)
        .pagePanelStyle()
    }

    // 서버 정렬을 신뢰하지 않고 뷰에서 다시 정렬한다(안 읽음 → 근무중 → 이름 — `PokePanelOrder`). body 맨 위에서 **한 번만** 부른다.
    private static func sortedForDisplay(
        _ entries: [PokeDirectoryEntry],
        unreadMessages: Set<String>,
        unreadPokes: Set<String>
    ) -> [PokeDirectoryEntry] {
        #if DEBUG
        PokePanelRenderProbe.sortCalls += 1
        #endif
        return PokePanelOrder.sorted(entries, unreadMessagePeerIDs: unreadMessages, unreadPokePeerIDs: unreadPokes)
    }

    // 리스트 높이 = 행 높이의 합. 상한(capHeight, **점 예산**)까지는 그대로 자라고(스크롤 없음), 넘으면 그 높이로 고정 후 스크롤.
    // 상한은 행 수가 아니라 높이다 — `visibleRows` 개의 48pt 행이 차지하던 높이 그대로라, 상태메시지 행(62pt)이 섞여도
    // 어떤 조합에서도 창 높이는 v0.3.50 의 '접힌 7행'을 넘지 않는다(상태 행이 많을수록 보이는 사람이 줄고 나머지는 스크롤로 밀린다).
    @ViewBuilder
    private func entryList(_ narrowing: PokeDirectoryNarrowing, all: [PokeDirectoryEntry]) -> some View {
        let sorted = narrowing.rows
        let capHeight = Self.listCapHeight(visibleRows: visibleRows)
        let contentHeight = Self.listContentHeight(entries: sorted)
        if contentHeight <= capHeight {
            // 거르는 동안(이름 찾기 · 근무 칸)은 목록 자리를 **거르기 전 높이로 붙든다**(`PokeSearchListHeight`) — 한 글자 칠 때마다,
            // 칸을 바꿀 때마다 팝오버가 줄었다 늘었다 하지 않게.
            rows(sorted, emptyText: narrowing.emptyText).frame(maxWidth: .infinity, alignment: .top)
                .frame(
                    height: PokeSearchListHeight.held(
                        isSearching: narrowing.isNarrowed, shown: contentHeight,
                        unfiltered: Self.listContentHeight(entries: all), cap: capHeight
                    ),
                    alignment: .top
                )
        } else if clipsOverflowInsteadOfScroll {
            // 스냅샷 전용: 보이는 첫 부분만 클립해 그린다(ScrollView는 ImageRenderer가 못 그림).
            rows(sorted, emptyText: narrowing.emptyText).frame(maxWidth: .infinity, alignment: .top)
                .frame(height: capHeight, alignment: .top)
                .clipped()
        } else {
            // ★ `ScrollViewReader` 가 사라졌다(v0.2.49). 그것이 있던 유일한 이유는 "펼친 작성기를
            //   스스로 끌어올리기"였는데, 펼칠 것이 없어졌다 — 말풍선 버튼은 이제 **별도 창**을 연다.
            ScrollView(.vertical, showsIndicators: true) {
                rows(sorted, emptyText: narrowing.emptyText).frame(maxWidth: .infinity)
            }
            .frame(height: capHeight)
        }
    }

    @ViewBuilder
    private func rows(_ sorted: [PokeDirectoryEntry], emptyText: String?) -> some View {
        VStack(spacing: Self.rowSpacing) {
            if sorted.isEmpty {
                // 걸러서 비면 그 칸의 한 줄('맞는 이름이 없어요' · '지금 근무 중인 사람이 없어요' …, `PokePresenceFilterText.empty`).
                // 거르는 것이 없는데 비면 로드 성공은 '아직 아무도 없음', 로드 전/실패면 fallbackStatus.
                Text(emptyText ?? PokeDirectoryEmptyMessage.text(hasLoaded: hasLoaded, fallbackStatus: fallbackStatus))
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            } else {
                ForEach(sorted) { entry in
                    PokeDirectoryRowView(
                        entry: entry,
                        // 쿨타임 잔여 초는 **읽기 클로저**로 내린다 — 행이 아니라 행 속 찌르기 버튼 잎(MenuClockLeaf)이 부른다.
                        // 여기서 `cooldownRemaining(entry.userID)` 를 값으로 풀면 그 읽기가 이 패널 body 에 등록돼
                        // 목록 전체가 초당 재평가로 돌아간다(v0.2.37 까지의 결함 지점).
                        cooldownRemaining: { cooldownRemaining(entry.userID) },
                        canPoke: isMyselfWorking,
                        // 내가 집중 중이면 누구도 못 찌른다(2026-11-03 · 요청 6). 스토어 sendPoke 의 같은 가드와 짝이다.
                        isMyselfFocused: isFocusMode,
                        ultraBalance: ultraBalance,
                        ultraUnlimited: ultraUnlimited,
                        center: entry.center,
                        onPoke: { onPoke(entry.userID) },
                        onUltra: { onUltra(entry.userID) },
                        onOpenMessages: { onOpenMessages(entry.userID) },
                        unread: PokeRowUnreadMark.of(
                            entry.userID, unreadMessagePeerIDs: unreadMessagePeerIDs, unreadPokePeerIDs: unreadPokePeerIDs
                        ),
                        onOpenProfile: onOpenProfile.map { open in { open(entry) } }
                    )
                    // 행마다 높이가 다르다(상태메시지가 있으면 62, 없으면 48) — 규칙은 행 쪽 한 곳이다.
                    .frame(height: PokeDirectoryRowView.rowHeight(for: entry))
                }
            }
        }
    }

    /// 균일한 48pt 행 `rowCount` 개의 높이. 상한(`listCapHeight`)의 단위이고, 상태가 하나도 없는 목록의 높이와 같다.
    static func listContentHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        return CGFloat(rowCount) * rowHeight + CGFloat(rowCount - 1) * rowSpacing
    }

    /// 실제 목록 높이 = 행 높이의 합 + 간격. 빈 목록은 안내 한 줄(48pt 한 행)이다.
    static func listContentHeight(entries: [PokeDirectoryEntry]) -> CGFloat {
        guard !entries.isEmpty else { return listContentHeight(rowCount: 1) }
        let rows = entries.reduce(CGFloat(0)) { $0 + PokeDirectoryRowView.rowHeight(for: $1) }
        return rows + CGFloat(entries.count - 1) * rowSpacing
    }

    /// 스크롤 없이 그리는 목록의 **점 상한**. v0.3.50 의 `visibleRows` 개 48pt 행 높이 그대로다 — 팝오버 700pt 상한과 푸터가
    /// 이 값 위에 서 있으므로, 상태메시지 행이 아무리 섞여도 목록이 이보다 커지지 않는다.
    static func listCapHeight(visibleRows: Int) -> CGFloat {
        listContentHeight(rowCount: visibleRows)
    }
}

/// 근무 밖 메시지(v0.3.30)가 바꾼 안내 문구. **한 줄에 들어가야 한다**(292pt · caption2) — 줄이 늘면 콕찌르기 패널이
/// 목록 행수 예산에 안 잡힌 높이만큼 자라 비근무 사용자의 팝오버만 700pt 상한에 다가간다(V0330 테스트가 한 줄임을 잰다).
enum MessageAnytimeNotice {
    /// 비근무 사용자의 콕찌르기 안내줄. 찌르기만 막혔고 메시지는 된다는 두 사실을 함께 말한다.
    /// ★ **내가 집중 중이면 이 줄은 뜨지 않는다**(2026-11-03) — 그때는 메시지도 막히므로 "언제든"이 거짓이 된다. 안내줄 순서에서
    ///   집중 안내가 이 줄보다 앞인 이유가 그것이다(`PokePanelNoticeLine.line`).
    static let pokeOffWork = "콕 찌르기는 근무 중에만 · 메시지는 언제든 보낼 수 있어요"
}

/// 콕찌르기 패널의 안내줄(연결 끊김 / 메시지 결과 / 찌르기 결과 / 집중 모드 / 비근무 중 하나, 없으면 아무것도 안 그린다).
///
/// 왜 잎인가: 연결 끊김 판정(isPokeDisconnected)이 시계를 읽는다(재연결 유예 경과 여부). 그 판정을 패널 body 에 두면
/// 패널이 매초 무효화된다 — PokeEntryIconButton/FooterSyncStatus 가 같은 이유로 잎이다. 줄이 **뜨는지 자체**도
/// 그 판정에 달려 있으므로 `if let` 까지 이 안에 있다(없으면 빈 뷰라 VStack 간격을 먹지 않는다).
/// (`line` 순서를 시험이 값으로 되묻도록 private 이 아니다 — 앱에서 이 줄을 세우는 곳은 여전히 PokePanel 하나다.)
/// 콕 찌르기 머리 줄의 [모두 읽음](2026-11-10). 안내 글자 자리를 빌려 서므로 그보다 좁아야 한다(`PokeTitleRowWidthBudget.markAllReadWidth`).
struct PokeMarkAllReadButton: View {
    static let title = "모두 읽음"
    static let help = "메시지 · 찌르기를 모두 읽음으로 바꿔요"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(Self.title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(CheckTheme.accent.opacity(0.14)))
                .contentShape(Capsule())
                .fixedSize()
        }
        .buttonStyle(.plain)
        .checkTooltip(Self.help)
        .accessibilityLabel(Self.help)
    }
}

struct PokePanelNoticeLine: View {
    let isPokeDisconnected: () -> Bool
    let messageNotice: String?
    let notice: String?
    let isMyselfWorking: Bool
    let isFocusMode: Bool
    /// 집중 모드 단계 읽기(1단·2단 설명을 가른다). **이 잎 안에서만 부른다** — 1단이면 시계를 읽는다.
    var focusStage: () -> FocusStageFace = { .off }

    var body: some View {
        MenuClockLeaf(read: isPokeDisconnected) { disconnected in
            if let line = Self.line(
                disconnected: disconnected,
                messageNotice: messageNotice,
                notice: notice,
                isMyselfWorking: isMyselfWorking,
                // 꺼져 있으면 단계 읽기를 아예 부르지 않는다(시계 읽기 0).
                focusStage: isFocusMode ? focusStage().stage : .off
            ) {
                Text(line.text)
                    .font(.caption2)
                    .foregroundStyle(line.isWarning ? CheckTheme.pending : CheckTheme.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // 안내줄 내용/톤(순수). notice 가 있으면 그것을(주황), 없고 집중 모드면 집중 안내(회색), 그다음 비근무 안내(회색),
    // 셋 다 아니면 nil(생략 — 상단 앵커 유지).
    // ★ 2026-11-03 에 **집중이 비근무보다 앞으로** 왔다(대표 요청 6). 예전엔 집중이 '내 수신 설정(정보)'이라 찌르기 차단 사유인 비근무가
    //   앞이었는데, 이제 집중은 찌르기·메시지를 **둘 다** 막는 더 큰 사유다. 비근무 안내는 "메시지는 언제든"을 말하므로 집중 중에 뜨면 거짓이다.
    static func line(
        disconnected: Bool,
        messageNotice: String?,
        notice: String?,
        isMyselfWorking: Bool,
        focusStage: FocusStage
    ) -> (text: String, isWarning: Bool)? {
        // 연결이 끊겼으면 그게 **가장 먼저**다. 이 화면에서 하려는 일이 양방향 모두 막힌 상태이고,
        // 전송 실패 문구(messageNotice/pokeNotice)는 그 결과일 뿐이라 원인을 가리면 안 된다.
        // 받기의 차단 사유가 보내기의 차단 사유보다 앞이다 — 보낸 사람은 실패를 보지만,
        // 못 받은 사람은 아무 일도 안 일어난 것과 구별할 방법이 없다.
        if disconnected {
            return (PokeConnectionNotice.panelText, true)
        }
        // 메시지 결과가 찌르기 결과보다 앞이다 — 메시지는 사용자가 글자를 골라 넣은 **뒤**의 답이라
        // 그 답이 안 보이면 "보내진 건가?"가 남는다. 스토어가 두 문구를 다른 칸에 담아 둔 덕에
        // 여기서 순서만 정하면 되고, 어느 쪽도 상대를 지우지 않는다.
        if let messageNotice, !messageNotice.isEmpty {
            return (messageNotice, true)
        }
        if let notice, !notice.isEmpty {
            return (notice, true)
        }
        if let focusText = PokeFocusNotice.text(for: focusStage) {
            return (focusText, false)
        }
        if !isMyselfWorking {
            // 찌르기 **전용** 차단 사유다(v0.3.30). 이 화면은 이제 근무 밖 사용자가 메시지를 보내러 들어오는 문이기도 해서,
            // "근무 중일 때만 …"만 떠 있으면 행의 말풍선 버튼까지 막힌 것처럼 읽힌다 — 메시지는 된다는 사실을 같은 줄에 붙인다.
            return (MessageAnytimeNotice.pokeOffWork, false)
        }
        return nil
    }
}

/// 콕찌르기 한 행 = 좌측 세로 해시색 바(유저 컬러 포인트) + 아바타 + 이름 + 상태 칩(집중/근무중/자리비움) + 우측 찌르기 버튼.
/// 상태 칩은 근무중이면 초록 점+"근무중", 아니면 회색 "자리비움". 찌르기 버튼은 손가락 아이콘: 가능(accent 원형·눌림 탄성),
/// 쿨타임 중/내가 비근무/집중(내 것·상대 것)/대상이 자리비움(흐린 비활성 아이콘, 숫자 없음). 자리비움 대상은 찌를 수 없다(서버 강제).
// (렌더 테스트가 이 행 하나만 떼어 그릴 수 있도록 internal 로 둔다 — TokenBoardRowView 와 같은 근거.
//  앱에서 이 행을 세우는 곳은 여전히 PokePanel 하나다.)
struct PokeDirectoryRowView: View {
    let entry: PokeDirectoryEntry
    // 이 대상 쿨타임 잔여 초 읽기(0이면 쿨타임 아님). **행 본체는 부르지 않는다** — 찌르기 버튼 잎(MenuClockLeaf)만 부른다.
    // 값(Int)으로 받던 시절엔 패널이 행마다 이 값을 풀어 넘겼고, 그게 패널 body 를 초당 재평가로 묶은 지점이었다.
    let cooldownRemaining: () -> Int
    // 내가 근무중이라 찌를 수 있는지. false면 버튼이 흐려지고 비활성된다.
    let canPoke: Bool
    // 내가 집중 모드인가(2026-11-03 · 대표 요청 6 — 나는 못 받으니 남에게도 못 보낸다). true 면 찌르기 버튼이 흐려진다(울트라도 같은 버튼이다).
    // 기본값 false 라 이 값을 안 넘기는 자리(렌더 시험 호출부)는 지금과 같다. 앱에서 넘기는 곳은 PokePanel 하나다.
    var isMyselfFocused: Bool = false
    // 내 울트라 잔량 — **툴팁 문구 분기 전용**이다. nil = 아직 모름(허용으로 읽는다).
    // 찌르기 자체의 활성 여부와도, 울트라 발사 여부와도 무관하다: 3초 홀드는 잔량과 **무관하게**
    // 무조건 발사되고 판정은 서버가 한다. 잔량 0 툴팁이 떠 있어도 누르면 요청은 나간다 —
    // 그 사이 미션으로 잔량이 늘었을 수 있고, 그걸 아는 것은 서버뿐이다.
    let ultraBalance: Int?
    // 무제한(관리자)이면 잔량 0 이어도 툴팁이 "없음"을 말하지 않는다 — 서버는 그래도 발사한다.
    var ultraUnlimited: Bool = false
    /// 소속 센터("서울"/"부산"). 아바타 모서리에 겹쳐 그린다 — 이 행의 이름 몫 81.05pt 는 그대로다.
    var center: String? = nil
    let onPoke: () -> Void
    let onUltra: () -> Void
    /// 말풍선 버튼 — **그 사람과의 1:1 대화 화면으로 넘어간다**(v0.2.50 — 창이 아니라 이 팝오버 안이다).
    /// 여기서 아무것도 보내지 않는다. 옛 `isComposing`/`onToggleCompose`(행 아래 인라인 작성기 펼침)도 없다.
    var onOpenMessages: () -> Void = {}
    /// 이 사람에게서 온 것 중 아직 안 읽은 것(메시지 · v0.3.65 부터 안 본 찌르기)이 있는가. 말풍선 위 점 하나로 그린다.
    var unread: PokeRowUnreadMark = .none
    /// 얼굴 · 이름을 누르면 사람 프로필 카드(2026-12-05). nil 이면 지금처럼 그림만.
    var onOpenProfile: (() -> Void)? = nil

    // ── 높이(v0.3.51 상태메시지) ──
    /// 상태메시지가 없는 행. v0.3.50 까지의 유일한 높이이고 지금도 상태가 없는 사람은 이 높이 그대로다.
    static let plainRowHeight: CGFloat = 48
    /// 위 띠(아바타·이름·칩·버튼 한 줄)의 높이 = 48 − 위아래 패딩 6×2. 상태가 있어도 **이 띠는 그대로**라
    /// 이름·센터 배지·버튼의 자리(x·띠 안의 y)가 상태 유무와 무관하게 같다.
    static let topBandHeight: CGFloat = plainRowHeight - 12
    /// 상태메시지 한 줄(caption2)의 높이.
    static let statusLineHeight: CGFloat = 14
    /// 상태메시지가 **있는** 행 = 위 띠 + 상태 한 줄 + 패딩 = 62. 카드가 아래로만 자란다.
    static let statusRowHeight: CGFloat = plainRowHeight + statusLineHeight
    /// 상태 줄이 시작하는 x 를 이름과 맞추는 들여쓰기(아바타 26 + 간격 10). 세로 바 다음 열 기준이다.
    static let statusLeadingInset: CGFloat = 26 + 10

    /// 이 사람의 행 높이. **목록 높이 계산(PokePanel)과 행의 실제 프레임이 같은 함수를 본다** — 둘이 갈리면 스크롤 판정이 틀린다.
    static func rowHeight(for entry: PokeDirectoryEntry) -> CGFloat {
        entry.statusMessage == nil ? plainRowHeight : statusRowHeight
    }

    // 좌측 세로 바 색 — 아바타 이니셜과 동일한 이름 해시색(유저별 컬러 포인트).
    private var accentColor: Color { CheckTheme.avatarColor(for: entry.name) }

    /// 얼굴 + 이름(바깥 띠와 같은 간격 10 — 단추로 감싸도 자리가 그대로다).
    private var identity: some View {
        HStack(spacing: 10) {
            CheckAvatarView(name: entry.name, userID: entry.userID, avatarURL: entry.avatarURL, size: 26, center: center)
            Text(entry.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
        }
    }

    var body: some View {
        #if DEBUG
        let _ = PokePanelRenderProbe.noteRowBody()
        #endif
        HStack(spacing: 10) {
            Capsule()
                .fill(accentColor)
                .frame(width: 3)
                .frame(maxHeight: .infinity)
                .padding(.vertical, 3)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    // 얼굴 · 이름만 사람 프로필 카드 단추다(2026-12-05 인계 3-4). 줄 높이 · 콕 · 메시지 단추는 그대로다.
                    if let onOpenProfile {
                        Button(action: onOpenProfile) {
                            identity.contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(PersonProfileCopy.openProfile(entry.name))
                    } else {
                        identity
                    }
                    statusChip
                    Spacer(minLength: 6)
                    // 메시지는 찌르기 **바로 왼쪽**, 같은 30pt 원형이다(같은 자리·같은 무게).
                    // 다만 채움은 한 급 낮춘다 — 둘 다 accent 원형이면 어느 쪽이 이 화면의 주 동작인지 사라지고,
                    // 손가락 아이콘의 '콕' 은 이 패널의 이름 그 자체다.
                    messageButton
                    pokeButton
                }
                .frame(height: Self.topBandHeight)
                // 상태메시지(v0.3.51) — **있는 사람만** 이 줄이 생기고 카드가 아래로 14pt 자란다. 이름 열(x≈57)에 맞춰
                // 시작해 버튼 밑까지 쓰고, 넘치면 꼬리를 줄임표로 자른다(한 줄). 전문은 툴팁으로 본다.
                if let status = entry.statusMessage {
                    Text(status)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: Self.statusLineHeight, alignment: .top)
                        .padding(.leading, Self.statusLeadingInset)
                        .checkTooltip(status)
                        .accessibilityLabel("\(entry.name)님의 상태메시지: \(status)")
                }
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(CheckTheme.border, lineWidth: 1)
        )
    }

    /// 집중 칩 글자(2026-11-03). 큐브 로비의 칩(`RummyPanelLobby` — "집중" · aiToken)과 **같은 낱말·같은 색 계열**이다 — 같은 사정을 두 화면이
    /// 다른 말로 부르면 사용자는 다른 일로 읽는다. 폭은 점 6 + 간격 4 + 글자(실측 17.3pt) ≈ 27pt 로 "근무중"(≈36)·"자리비움"(≈35)보다
    /// 좁다 — 이름 몫 81.05pt 를 1pt 도 깎지 않는다(FocusSendGateTests이 실측으로 되묻는다).
    static let focusChipText = "집중"

    // 상태 칩: 집중이면 보라 점+"집중"(2026-11-03 · 대표 요청 5), 근무중이면 초록 점+"근무중", 아니면 회색 "자리비움"(caption2).
    // ★ 집중이 **맨 앞**이다 — 자리비움보다도. 서버 send_message 는 상대 근무를 보지 않고 집중만 보므로, 자리를 비운 집중인 사람도
    //   메시지는 막힌다. 그 사실을 미리 말하는 자리가 이 칩 하나다(찌르기는 어느 쪽이든 막힌다).
    @ViewBuilder
    private var statusChip: some View {
        if entry.isFocused {
            HStack(spacing: 4) {
                Circle()
                    .fill(CheckTheme.aiToken)
                    .frame(width: 6, height: 6)
                Text(Self.focusChipText)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.aiToken)
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(entry.name)님은 집중 중이에요")
        } else if entry.isWorking {
            HStack(spacing: 4) {
                Circle()
                    .fill(CheckTheme.working)
                    .frame(width: 6, height: 6)
                Text("근무중")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.working)
            }
            .fixedSize()
        } else {
            Text("자리비움")
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize()
        }
    }

    // 찌르기 버튼 — 손가락 아이콘. 여러 비활성 사유가 있지만 시각은 2가지: 가능(accent 원형·눌림 탄성)과 비활성(흐린 아이콘).
    // 쿨타임 잔여 초는 숫자로 그리지 않고, 쿨타임 중/내가 비근무/대상 자리비움 모두 흐린 비활성 아이콘으로 같은 계열로 표시한다.
    //
    // 쿨타임 잔여는 **이 잎 안에서만** 읽는다(MenuClockLeaf): 행 본체는 초를 모르고, 매초 다시 그리는 것은 이 30pt 원 하나다.
    // 만료 순간 활성으로 바뀌는 UX 는 그대로다 — 잎이 매초 `remaining > 0` 을 다시 판정한다.
    private var pokeButton: some View {
        MenuClockLeaf(read: cooldownRemaining) { remaining in
            pokeButton(remainingCooldown: remaining)
        }
    }

    /// 찌르기 버튼을 흐리게 그리는 사유(쿨타임 제외 — 그건 초를 읽는 잎의 몫이다). nil 이면 누를 수 있다. **순수 함수**라 시험이 값으로 잰다.
    ///
    /// 순서: 내 비근무 → 집중(내 집중 → 상대 집중 — `FocusSendBlock.of`) → 상대 자리비움.
    ///  · 내 사정이 상대 사정보다 앞이다 — 내가 풀어야 할 것이 있으면 상대 사정은 아직 의미가 없다. 스토어 sendPoke 의 가드 순서
    ///    (근무 → 집중)와 같다(memory client-gates-come-in-pairs — 화면과 스토어가 같은 사유를 말한다).
    ///  · 상대 집중이 상대 자리비움보다 앞이다 — 칩이 '집중'을 그리는 사람에게 "자리비움 상태에는…"이라 말하면 두 표시가 엇갈린다.
    /// 집중 문장은 스토어 상수에서 온다(`FocusSendBlock.pokeText` — 서버 거절 문구와 같은 문장).
    static func pokeBlockedReason(canPoke: Bool, isMyselfFocused: Bool, entry: PokeDirectoryEntry) -> String? {
        if !canPoke { return "내가 근무 중일 때만 콕 찌를 수 있어요" }
        if let focus = FocusSendBlock.of(myFocus: isMyselfFocused, peerFocused: entry.isFocused) { return focus.pokeText }
        if !entry.isWorking { return "자리비움 상태에는 찌를 수 없어요" }
        return nil
    }

    @ViewBuilder
    private func pokeButton(remainingCooldown: Int) -> some View {
        if remainingCooldown > 0 {
            // 쿨타임 중 — 숫자 없이 흐린 비활성. 같은 대상 60초 쿨타임을 서버가 강제하고 여기선 미러링만 한다.
            pokeIconLabel(active: false)
                .checkTooltip("잠시 후 다시 찌를 수 있어요")
        } else if let reason = Self.pokeBlockedReason(canPoke: canPoke, isMyselfFocused: isMyselfFocused, entry: entry) {
            // 내 비근무 · 집중(내 것 · 상대 것) · 대상 자리비움 — 찌를 수 없다. 쿨타임과 같은 흐린 비활성 아이콘으로 표시하고 사유는 툴팁이 말한다.
            // 울트라도 여기서 같이 막힌다(같은 버튼을 3초 누르는 것이라 제스처 대상 자체가 없다).
            pokeIconLabel(active: false)
                .checkTooltip(reason)
        } else {
            // 가능 — 짧게 누르면 일반, 3초 꾹 누르면 울트라. 쿨타임 중·내가 비근무·집중·대상 자리비움일 때는
            // 위 분기에서 Button 이 아니라 흐린 라벨(pokeIconLabel)로 그려지므로 **제스처 대상 자체가 없다** —
            // 그 상태의 꾹 누르기는 아무 일도 일어나지 않고 help 툴팁이 이유를 말한다(숨은 규칙을 만들지 않는다).
            PokeChargeButton(
                onPoke: onPoke,
                onUltra: onUltra
            )
            // 툴팁의 홀드 시간도 상수에서 만든다(힌트 문구와 같은 이유 — 두 곳에 숫자를 흩뿌리지 않는다).
            // 잔량이 없을 때의 문장은 "다 썼다"가 아니다: 그건 하루 몫 시절의 말이고, 지금은
            // 기다려도 안 찬다. **충전 경로를 말하는 문장**으로 갈아 끼웠다.
            .checkTooltip(UltraBalanceText.rowTooltip(balance: ultraBalance, unlimited: ultraUnlimited))
        }
    }

    // 메시지 진입점 — 말풍선 아이콘. **누르면 메시지 창이 그 사람 대화로 열린다**(v0.2.49).
    //
    // ★ **게이트가 사라졌다.** 예전에는 찌르기와 같은 게이트(내 근무·대상 근무)에 더해 "대상이 받을 수 있는
    //   버전인가"(canReceiveMessage)까지 걸어 버튼을 잠갔는데, 그 셋 다 지금은 근거가 없다:
    //   ① 최소 빌드 게이트는 폐기됐다(모든 버전이 받는다 — `target_outdated` 는 서버가 더 이상 내지 않는다).
    //   ② 이 버튼은 **아무것도 보내지 않는다.** 창을 여는 일에 근무 여부를 물을 이유가 없고,
    //      자리비움인 사람과 나눈 **지난 대화를 읽는 것**은 오히려 그때 가장 하고 싶은 일이다.
    //   ③ 못 보내는 사정은 **대화 화면 안에서** 말한다. 집중(2026-11-03 · 대표 요청 5·6 — 내 집중 · 상대 집중)은 대화 화면이 열린 채
    //      [보내기]·Enter·이모티콘만 잠그고 그 사유를 입력칸 위 줄과 [보내기] 툴팁에 미리 적는다. 옛 서버라면 내 비근무·상대 자리비움은
    //      보낼 때 서버가 판정한다. 이 버튼을 잠그면 그 문장을 말할 자리도, 집중인 사람과 나눈 **지난 대화를 읽을 문**도 같이 사라진다
    //      (대표 답 "대화는 열고 보내기만 막기" — 말풍선 버튼은 살려 둔다. 행의 '집중' 칩이 미리 알린다).
    //   ④ v0.3.30 부터는 근무 밖에서도 **보내진다**(서버가 send_message 의 근무 조건을 지웠다). 여기에 `canPoke`(내 근무)나
    //      `entry.isWorking`(상대 근무)를 얹으면 서버·스토어를 다 풀어도 비근무 사용자는 대화에 들어가지도 못한다 —
    //      찌르기 버튼의 근무 조건은 서버 규칙이 그대로라 남지만, 이 버튼에는 옮겨 오지 마라.
    @ViewBuilder
    private var messageButton: some View {
        Button(action: onOpenMessages) {
            messageIconLabel(active: true)
                // 안 읽음 점. **원 바깥 모서리에 걸친다** — 아이콘 위에 얹으면 말풍선 글리프와 겹쳐
                // 둘 다 안 읽힌다. 색은 danger 가 아니라 accent 다: 안 읽은 메시지는 사고가 아니다.
                .overlay(alignment: .topTrailing) {
                    PokeRowUnreadBadge(mark: unread)
                }
        }
        .buttonStyle(PokePressButtonStyle())
        .checkTooltip(messageHelp)
        .accessibilityLabel(messageHelp)
    }

    /// 툴팁 = 접근성 라벨. 두 벌로 적으면 한쪽만 낡는다. 문장은 `PokeRowUnreadMark.help` 한 곳이다(찌르기만 있으면 찌르기라고 말한다).
    private var messageHelp: String {
        unread.tooltip(name: entry.name)
    }

    // 말풍선 라벨. 활성은 accent 글자 + 옅은 accent 원형(찌르기의 꽉 찬 accent 보다 한 급 낮은 무게),
    // 펼친 동안은 채움을 올려 '지금 이 행이 열려 있다'를 행에서도 읽히게 한다.
    private func messageIconLabel(active: Bool) -> some View {
        Image(systemName: "text.bubble.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(active ? CheckTheme.accent : CheckTheme.secondaryText.opacity(0.45))
            .frame(width: 30, height: 30)
            .background(
                Circle().fill(active ? CheckTheme.accent.opacity(0.18) : Color.white.opacity(0.06))
            )
    }

    // 손가락 아이콘 라벨(활성/비활성 공유). 활성이면 accent 원형 배경·흰 아이콘, 비활성이면 흐린 아이콘만.
    // 원형 지름 30 — IconButton 감각(27)과 비슷하게, 행 높이 48 안에 자연스럽게 들어간다.
    private func pokeIconLabel(active: Bool) -> some View {
        Image(systemName: "hand.point.right.fill")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(active ? .white : CheckTheme.secondaryText.opacity(0.45))
            .frame(width: 30, height: 30)
            .background(
                Circle().fill(active ? CheckTheme.accent : Color.white.opacity(0.06))
            )
    }
}

/// 콕 찌르기 버튼 — 짧게 누르면 일반, 3초 꾹 누르면 울트라. 누르는 동안 원형이 파랑→빨강으로 물들고
/// 바깥 링이 시계방향으로 차오른다.
///
/// **진행도를 뷰 로컬 @State 에 가두는 이유**: store 는 @Observable 이라 값이 바뀔 때마다 그 값을 읽는
/// 팝오버 트리 전체(팀 목록·리그·배너·타이머)가 재평가된다. 3초짜리 진행값을 거기 두면 그 재평가가
/// 애니메이션 프레임마다 일어난다. 여기 State 에 두면 재평가 범위가 이 버튼 하나로 끝난다.
/// 패널로 올려보내는 것도 진행도가 아니라 **켜짐/꺼짐 한 비트**뿐이다(누름당 2~3회).
///
/// **타이머로 진행도를 올리지 않는 이유**: withAnimation 한 번이면 SwiftUI 가 보간하므로 상태 변경은
/// 시작 1회·종료 1회다. 타이머면 60Hz × 3초 = 180회다.
///
/// **LongPressGesture 를 쓰지 않는 이유**: 그건 최소 지속시간을 넘긴 '순간'만 알려 주고 경과 비율을 주지
/// 않아 "점점 빨개짐"을 만들 수 없다. DragGesture(minimumDistance: 0) 은 마우스 다운 즉시 onChanged 가
/// 한 번 오고 업에서 onEnded 가 온다. 대신 **커서가 뷰 밖으로 나가도 이벤트가 계속 오므로 취소는
/// 우리가 좌표로 판정해야 한다**.
private struct PokeChargeButton: View {
    let onPoke: () -> Void
    /// 3초 홀드 완료. **조건 없이** 호출된다 — 잔량 판정은 서버 몫이다(beginCharge 주석 참조).
    /// 그래서 이 버튼은 잔량도 하루 한도도 **아예 받지 않는다**: 안 가진 값으로는 게이트를 만들 수 없다.
    /// v0.2.34 에서 사실의 이름이 canUltra → ultraBalance 로 바뀌었지만 규칙은 그대로다.
    let onUltra: () -> Void

    @State private var charge: CGFloat = 0
    @State private var isPressing = false
    @State private var didFireUltra = false     // 발사 후 손을 뗄 때 일반 찌르기가 겹쳐 나가는 것을 막는 래치
    @State private var isCancelled = false      // 버튼 밖으로 나간 누름. 되돌아와도 되살아나지 않는다
    @State private var chargeTask: Task<Void, Never>?

    static let ultraHoldSeconds: Double = UltraChargeStyle.holdSeconds
    private static let diameter: CGFloat = 30
    /// 커서가 이만큼 벗어나야 취소한다. 0 이면 1pt 손떨림에도 3초 충전이 날아간다.
    private static let cancelSlop: CGFloat = 8

    var body: some View {
        Image(systemName: "hand.point.right.fill")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: Self.diameter, height: Self.diameter)
            .background(Circle().fill(UltraChargeStyle.fillColor(charge: charge)))
            .overlay(
                Circle().trim(from: 0, to: charge)
                    .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(-3)          // overlay 라 레이아웃 높이에 영향 없음(행 48pt 예산 불변)
            )
            .scaleEffect(UltraChargeStyle.scale(charge: charge, isPressing: isPressing))
            .contentShape(Circle())
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("콕 찌르기")
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { handleChanged(at: $0.location) }
                .onEnded { _ in handleEnded() })
            // 팝오버가 닫히거나 목록이 갱신돼 이 행이 사라지면 onEnded 가 영영 안 온다.
            // 이 줄이 없으면 3초 Task 가 살아남아, 화면에 없는 버튼이 울트라를 발사한다(하루치 몫 소멸).
            .onDisappear {
                cancelCharge(animated: false)
                isPressing = false
            }
    }

    private func handleChanged(at location: CGPoint) {
        if !isPressing {
            // 눌림 dip 은 자기 트랜잭션으로 분리한다. 같은 업데이트에 섞으면 3초짜리 트랜잭션이
            // 1.0→0.86 까지 3초에 걸쳐 끌고 가 버튼이 죽은 것처럼 보인다.
            withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) { isPressing = true }
            didFireUltra = false
            isCancelled = false
            beginCharge()
            return
        }
        guard !isCancelled else { return }
        let bounds = CGRect(x: 0, y: 0, width: Self.diameter, height: Self.diameter)
            .insetBy(dx: -Self.cancelSlop, dy: -Self.cancelSlop)
        if !bounds.contains(location) {
            // 한 번 나가면 이번 누름은 끝이다 — 되돌아왔을 때 '이어서 충전'과 '처음부터'는 어느 쪽도
            // 사용자가 예측할 수 없으므로 규칙을 하나로 못 박는다.
            isCancelled = true
            cancelCharge(animated: true)
        }
    }

    private func handleEnded() {
        let cancelled = isCancelled, fired = didFireUltra
        withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) { isPressing = false }
        cancelCharge(animated: true)
        guard !cancelled, !fired else { return }
        onPoke()          // 3초 전에 뗐다 → 평소의 일반 찌르기
    }

    private func beginCharge() {
        chargeTask?.cancel()
        // easeOut 은 3.0s 정확히에 1 에 도달하므로 Task.sleep(3s) 발사 시각과 링이 꽉 차는 시각이
        // 일치하면서도 앞이 빠르다("점점 빨개짐"이 손에서 느껴진다).
        withAnimation(.easeOut(duration: Self.ultraHoldSeconds)) { charge = 1 }
        // 발사 시각의 권위는 이 Task 다. 애니메이션 완료 콜백에 기대면 창이 안 그려지는 동안 영영 안 온다.
        chargeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.ultraHoldSeconds))
            guard !Task.isCancelled, isPressing, !isCancelled else { return }
            didFireUltra = true
            // 3초를 다 눌렀으면 **무조건** 발사한다. 하루 한도 판정은 서버 한 곳에만 있다.
            //
            // 예전에는 여기서 `if canUltra` 로 갈라 소진 상태면 안내만 띄웠다. 서버가 **같은 팀 대상에는
            // 하루 한도를 적용하지 않게** 된 순간(WorkTimerStore.ultraPokeDailyLimit 주석) 그 줄은 기능을
            // 통째로 무력화하는 접착식 잠금이 됐다: 팀 밖 대상에게 한 번 거절당해 미러가 서면, 서버가
            // 허락하는 팀원 울트라까지 **요청조차 나가지 않는다**(앱 재시작이나 KST 자정에나 풀린다).
            // 화면은 3초를 다 채워 빨갛게 물들었는데 아무 일도 없는, 사용자가 원인을 알 수 없는 고장이다.
            //
            // 팀 판정을 여기서 흉내 내는 길도 택하지 않았다(클라가 팀 목록을 이미 알더라도). 판정이 두 곳에
            // 있으면 언젠가 갈리고, 그때 화면은 서버가 허락한 발사를 막거나 막을 발사를 허락한다.
            // 대가는 정말 소진된 날의 헛요청 1회뿐이고, 그 경우 서버가 ultra_used_today 로 거절해
            // 스토어가 **예전과 같은 문구**(WorkTimerStore.ultraSpentNotice)를 안내줄에 세운다 — 사용자가
            // 보는 결과는 왕복 한 번 뒤에 오는 같은 문장이다(새 문구를 만들지 않은 이유).
            //
            // canUltra 는 이 버튼에 더 이상 오지 않는다 — 표시(제목 행 힌트·행 툴팁)는 부모가 그리고,
            // 여기 남겨 두면 다음 사람이 "버튼이 아는 값이니 게이트로 쓰자"고 이 줄을 되살린다.
            onUltra()
            withAnimation(.easeOut(duration: 0.2)) { charge = 0 }   // 손을 뗄 때까지 '다 참'이 남지 않게
        }
    }

    private func cancelCharge(animated: Bool) {
        chargeTask?.cancel(); chargeTask = nil
        if animated { withAnimation(.easeOut(duration: 0.15)) { charge = 0 } } else { charge = 0 }
    }
}

// MARK: - Personal insights page (지난주 회고 + 근무 리듬 히트맵)

/// 개인 기록 패널의 자리 문구 판정(순수 로직, 결정적 검증 지점). 로드 전에는 fallbackStatus(syncMessage) 를
/// 재사용하지 않고 "불러오는 중…"을 쓴다 — 본문 자리에 "동기화됨"이 떠 있으면 무슨 뜻인지 알 수 없다는
/// 전면 감사 지적을 반영한 것(리그/보드의 fallbackStatus 관례와 의도적으로 다르다).
/// 개인 기록 패널의 본문 표시 높이 예산(순수 계산 — 결정적 검증 지점).
///
/// 리그/토큰/찌르기/팀 목록은 배너·목표 편집 행이 먹은 높이를 ListRowBudget 으로 **행수**에서 깎는다. 이 패널은
/// 행 기반이 아니라(회고 카드 + 7×24 히트맵 + 13×7 잔디 고정 높이) 깎을 행이 없으므로, 대신 본문 표시 높이를 잘라
/// 스크롤로 넘긴다. 팝오버는 위가 고정돼 아래로만 자라므로(CheckWindowAnchor) 상한(700pt)을 넘긴 만큼은
/// 푸터(로그아웃/앱 종료)와 잔디 하단이 화면 밖으로 잘려 손이 닿지 않는다.
enum InsightsPanelChromeBudget {
    /// 본문(회고 카드 + 근무 잔디 + 토큰 잔디 + 지난주 히트맵)의 자연 높이(pt). 340pt 폭 ImageRenderer 실측값:
    /// 토큰 잔디 전 487pt(창 757pt) → 토큰 잔디(구분선 + 캡션 + 월 라벨 + 7행×16pt) 후 창 938.5pt = 668.5pt.
    /// 본문 밖 크롬은 270pt 고정이라 창 높이 − 270 이 곧 이 값이다(잔디 때와 같은 재는 법).
    /// (2026-09-22 재정렬) 순서를 바꿔도 높이는 그대로였다 — 같은 방법으로 잰 옛 순서와 새 순서가 **744.5pt 로 동일**했다
    /// (섹션 집합·구분선 수가 같으니 VStack 합도 같다). 늘어난 12pt 는 묶음 경계 여백(InsightsSectionGroupGap,
    /// 위아래 6pt)뿐이라 네 조합에 똑같이 더해진다: 668.5 → 680.5.
    /// 맥 셋째 판 decl-05(12-12)에서 다시 쟀다: 회고 카드 두 줄(목표 문장 · 세션/가장 많이 일한 날)을 빼고 12주 잔디를 한 자리 하나로
    /// 합쳐 471pt(같은 재는 법 — 안 깎은 패널 − 패널 테두리 · 머리 76pt). 토큰 고르기 [근무|AI 토큰] 머리가 11pt 높다.
    static let contentNaturalHeight: CGFloat = 471
    /// 크롬이 하나도 없을 때 창 상한(700pt)까지 남는 여유(pt) = 700 − 기본 상태 실측 창 높이 − 5pt 안전 여유.
    /// 잔디 둘이 붙으면서 본문 자연 높이만으로 상한을 크게 넘겨 더 깊은 **음수**가 됐고(700 − 938.5 − 5 = −243.5),
    /// 2026-09-22 묶음 경계 여백 12pt 가 붙으며 그만큼 더 깊어졌다(−255.5): 크롬이
    /// 없어도 본문을 255.5pt 깎아 스크롤로 넘기고, 그 위에 얹히는 배너/목표 편집 행은 그만큼 더 깎는다
    /// (본문 표시 높이는 어느 조합에서도 425pt 로 수렴해 창이 늘 695pt 에 멈춘다 — 잔디 이전과 같은 착지점이다).
    /// 「지난주」 묶음(회고 카드 + 히트맵 = 307pt)은 깎인 뒤에도 **온전히** 보이고, 그 아래 근무 잔디는 첫 행들만
    /// 접힘선 위에 남는다 — 그래서 깎인 바닥엔 InsightsOverflowFade 로 "아래에 더 있다"를 알린다
    /// (스크롤 인디케이터는 기본 설정에서 숨는다). 토큰 잔디는 접힘선 아래로 내려갔다(구조체 머리 주석의 순서 근거).
    /// 셋째 판 뒤: 700 − (471 + 270) − 5 = −46 — 기본 본문은 여전히 425pt 로 깎여 창이 695pt 에 선다.
    static let chromeSlack: CGFloat = -46
    /// 지난주가 비었을 때(회고 카드는 빈 줄 한 줄, 히트맵은 빈 격자에 피크 문구 없음)의 본문 자연 높이(pt).
    /// 340pt 폭 실측 창 841.5pt − 본문 밖 270pt. 이 상태는 잔디에만 기록이 있는 사용자(지난주 휴가)가 매주 만나는
    /// 화면이라 따로 잰다 — 큰 본문 기준 예산을 그대로 쓰면 스크롤 높이가 본문보다 커서 패널 바닥에 빈 띠가 남는다.
    /// 큰 본문과의 차(97pt)는 토큰 잔디 유무와 무관하게 같다(재정렬 뒤 실측: 680.5−583.5 = 499−402 = 97 — 여백 12pt 는
    /// 네 조합에 똑같이 더해지므로 이 델타는 안 변한다).
    /// 셋째 판 뒤 413pt(회고 카드 두 줄이 빠져 지난주 유무의 차가 97 → 58). 이제 크롬이 없으면 깎지 않는다(창 683pt).
    static let contentNaturalHeightWithoutLastWeek: CGFloat = 413
    /// 아무리 깎여도 본문에 남기는 최소 높이(회고 카드 한 장은 보이도록).
    static let minContentHeight: CGFloat = 190
    /// 토큰 잔디 섹션 한 덩이(구분선 + 간격 + 캡션 + 격자)의 높이(pt). 340pt 폭 ImageRenderer 실측 차이값이다.
    /// 수집 거부자는 이 섹션이 통째로 빠지므로(showsTokenGrid == false) 본문이 그만큼 짧고, 그 상태의 예산을
    /// 큰 본문 기준으로 잡으면 패널 바닥에 이 높이만큼 빈 띠가 늘 남는다(잔디 때 겪은 결함과 같은 자리).
    /// 셋째 판 뒤: 토큰 잔디는 따로 서지 않고 같은 자리에서 고른다 — 남은 차이는 [근무|AI 토큰] 고르기 머리 11pt 뿐이다.
    static let tokenSectionHeight: CGFloat = 11

    /// 네 조합(지난주 유무 × 토큰 섹션 유무)의 본문 자연 높이. 상수 둘 + 델타 하나로 잰다 —
    /// 조합마다 상수를 두면 레이아웃이 바뀔 때 네 개를 다 다시 재야 하고, 그중 하나만 낡아도 조용히 어긋난다.
    static func naturalHeight(hasRetro: Bool, showsTokenGrid: Bool) -> CGFloat {
        let base = hasRetro ? contentNaturalHeight : contentNaturalHeightWithoutLastWeek
        return showsTokenGrid ? base : base - tokenSectionHeight
    }

    /// 본문 표시 높이(nil 이면 자연 높이 그대로 — 스크롤 없음). 여유(chromeSlack)는 가장 큰 본문 기준으로 잰 값이라,
    /// 본문이 그보다 짧은 만큼(naturalHeight 가 작은 만큼) 여유가 늘어난다 — 지난주가 빈 본문은 크롬이 없으면
    /// 여유가 양수(+35)로 돌아와 깎지 않고, 기본 본문은 여유가 음수라 크롬이 없어도 깎는다.
    static func capHeight(extraChromeHeight: CGFloat, naturalHeight: CGFloat = contentNaturalHeight) -> CGFloat? {
        let slack = chromeSlack + (contentNaturalHeight - naturalHeight)
        let overflow = extraChromeHeight - slack
        guard overflow > 0 else { return nil }
        return max(minContentHeight, naturalHeight - overflow)
    }
}

/// 개인 기록 본문의 두 묶음(「지난주」 = 회고 + 근무 리듬 / 「최근 12주」 = 근무 잔디 + 토큰 잔디) 사이 경계를
/// 얼마나 벌릴지. 묶음 **안**의 구분선은 여백 0 이고, 묶음 **사이**의 구분선만 위아래로 이만큼 더 받는다.
///
/// 왜 여백인가(292pt 폭의 제약): 폰은 묶음마다 카드를 두르지만, 맥 팝오버 본문은 292pt 고정이고 회고 카드가
/// 이미 자기 테두리를 갖고 있어 묶음 카드를 한 겹 더 두르면 **이중 테두리 + 좌우 패딩 두 번**이 된다.
/// 굵은 선·색 대비도 재 봤지만(패널 배경과 대비가 약해) 여백이 같은 값을 가장 싸게 낸다.
/// 값(6pt)은 본문 섹션 간격(12pt)의 절반 — 묶음 사이 총 간격이 12+6+6+12 = 24pt 로 섹션 간격의 정확히 두 배가 된다.
enum InsightsSectionGroupGap {
    static let extraSpacing: CGFloat = 6
    /// 이 여백이 본문 자연 높이에 더하는 양(위+아래). 예산 상수를 다시 잴 때 이 값이 근거다.
    static var totalAdded: CGFloat { extraSpacing * 2 }
}

/// 개인 기록 본문이 예산에 깎여 스크롤로 넘어갔을 때 그 바닥에 까는 "아래에 더 있다" 단서 — 패널색으로 잦아드는
/// 그라데이션. 기본 상태에서도 본문이 62pt 깎이면서 12주 잔디가 7행 중 서너 행만 접힘선 위에 보이는데, 스크롤
/// 인디케이터는 마우스를 올리기 전엔 숨는 것이 macOS 기본이라 이것 말고는 잔디가 잘렸음을 알 길이 없다(잘린
/// 행이 그냥 '3행짜리 잔디'로 읽힌다). 스크롤 내용 바닥에 같은 높이의 여백을 함께 두어, 끝까지 내리면 잔디의
/// 일요일 행이 아니라 그 여백이 그라데이션 아래 놓인다.
struct InsightsOverflowFade: View {
    /// 그라데이션 높이(pt). 잔디 한 행(16pt) 남짓 — 잘린 행이 '흐려지며 이어진다'로 읽히는 최소 높이.
    static let height: CGFloat = 22

    var body: some View {
        LinearGradient(
            colors: [CheckTheme.panel.opacity(0), CheckTheme.panel],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: Self.height)
        .allowsHitTesting(false)
    }
}

/// 개인 기록 패널 본문 자리 문구 선택(순수 로직, 결정적 검증 지점).
/// 세 상태를 명확히 가른다: (1) 아직 응답 전 → "불러오는 중…", (2) 조회 실패 → 실패 문구(+[다시 시도] 버튼),
/// (3) 로드 완료인데 지난주 누적 0 → "지난주 근무 기록이 없어요". 토큰 보드(TokenBoardEmptyMessage)와 같은 대칭이다 —
/// 실패에 상태를 세우지 않던 시절엔 실패해도 "불러오는 중…"이 팝오버를 닫을 때까지 남아, 기다림과 실패를
/// 구분할 수 없고 패널 안에서 재시도할 방법도 없었다(회귀 지점).
enum InsightsEmptyMessage {
    static let loading = "불러오는 중…"
    /// 회고 카드가 비었을 때의 한 줄.
    static let noRetro = "지난주 근무 기록이 없어요"
    /// 본문 전체를 대체하는 자리 문구. 패널 본문(회고 카드 + 히트맵)이 이제 **둘 다 지난주 기준**이라,
    /// 지난주가 비면 그릴 것이 하나도 없다 — 그래서 회고 카드의 빈 줄과 같은 문장을 쓴다(자리 문구는 본문을
    /// 통째로 대체하므로 두 문장이 함께 뜨는 일은 없다). 8주 합산 시절의 "아직 기록이 쌓이지 않았어요"는
    /// 이번 주에만 근무한 사용자(=가입 첫 주)에게 거짓이 된다 — 헤더는 이번 주 누적을 시간 단위로 세고 있다.
    static let noData = noRetro
    static let loadFailed = "기록을 불러오지 못했어요"

    /// 본문 대신 보여 줄 자리 문구. nil 이면 실제 내용(회고 카드 + 잔디 둘 + 히트맵)을 그린다.
    /// hasTokenGrass: 근무 총량이 0 이어도 토큰 잔디에 그릴 값이 있으면 본문을 그린다(v0.2.41 — 근무 타이머를 안 쓰고
    /// AI 만 쓰는 사용자에게 본문 전체를 자리 문구로 덮으면 토큰 잔디가 통째로 사라진다).
    static func text(hasLoaded: Bool, hasFailed: Bool = false, totalSeconds: Int, hasTokenGrass: Bool = false) -> String? {
        if !hasLoaded { return hasFailed ? loadFailed : loading }
        // 한 번이라도 성공한 뒤 마지막 조회가 실패했고 보여 줄 기록이 하나도 없으면 "기록이 없다"고 단정하지 않는다 —
        // insightsLoaded 는 성공 후 false 로 되돌아가지 않으므로(로드 완료 + 실패 + 누적 0) 조합이 성립하는데,
        // 이건 대개 '가입 첫날 0건으로 로드해 둔 스냅샷 + 이후 조회 실패'다(서버엔 한 주치 기록이 있는데 못 읽은 상태).
        // 예전엔 이 조합에서 "기록이 없다"는 단정 옆에 [다시 시도]가 함께 떠 서로 모순된 화면이 됐다(회귀 지점).
        if totalSeconds == 0, !hasTokenGrass { return hasFailed ? loadFailed : noData }
        return nil
    }
}

/// 팀 카드 자리를 대체하는 개인 기록 페이지. 리그/토큰/찌르기와 4자 상호 배타이며 본인 데이터만 쓴다.
/// 위에서부터 **「지난주」 묶음**((a) 지난주 회고 카드 → (b) 지난주 근무 리듬 히트맵), 그다음
/// **「최근 12주」 묶음**((c) 일별 근무 잔디 → (d) 일별 AI 토큰 잔디). 값만 받아 그리므로(스토어 미참조)
/// 렌더 테스트가 픽스처만으로 모든 상태를 재현할 수 있다.
///
/// **순서가 이 모양인 이유**(2026-09-22, 사용자 지시로 v0.2.41 순서를 뒤집었다):
/// 사용자 원문 — "지난주 회고 밑에는 최근 12주 잔디가 뜨고 그 밑에 지난주 근무 리듬이 뜨잖아. 이상해."
/// 회고와 히트맵은 **같은 주 창**(WorkInsightsWeekWindow.lastWeek)에서 나오고 총합이 같은 숫자인데, 그 사이를
/// 12주짜리 격자 둘이 갈라놓고 있었다. 그래서 묶음 경계를 **시간 범위**로 긋는다 — 폰(나 탭)이 같은 날 같은
/// 기준으로 재정렬했고 두 플랫폼이 같은 모양이어야 한다.
///
/// **뒤집으면서 잃는 것(알고 택했다)**: v0.2.41 의 근거는 "본문이 창 상한을 넘겨 아래가 접힘선 밑으로 밀리니
/// **새 기능 둘(잔디)을 위로** 올린다"였다. 이제 접힘선(본문 425pt) 위에는 회고 + 히트맵(307pt)이 온전히 서고
/// 근무 잔디는 첫 행들만 걸친다 — **토큰 잔디는 통째로 접힘선 아래로 내려간다**(예전엔 히트맵이 그 자리였다).
/// 받아들이는 근거: ① 잔디는 v0.2.41 당시의 '새 기능'이 아니라 자리 잡은 화면이다 ② 접힘선 아래를 알리는
/// 장치(InsightsOverflowFade)가 그때는 없었지만 지금은 있다 ③ 같은 주를 말하는 두 칸이 갈라져 있는 쪽이
/// 사용자가 실제로 신고한 결함이다. 되돌리려는 사람은 이 세 줄을 먼저 반박해라.
/// `internal` 인 이유(2026-09-22): 재정렬로 토큰 잔디가 접힘선 아래로 내려가, 팝오버 전체를 클립으로 그리는
/// 렌더 테스트로는 "토큰 값이 픽셀을 바꾸는가"를 더는 못 잰다(어떤 조합을 넣어도 그 격자가 접힘선 위로 안 온다).
/// 그래서 값→픽셀 배선은 이 패널을 **자연 높이로 직접 그려** 잰다(extraChromeHeight 를 음수로 주면 안 깎인다).
struct InsightsPanel: View {
    let heatmap: WorkRhythmHeatmap
    let retro: WeeklyRetro?
    // 최근 12주 일별 잔디. heatmap/retro 와 같은 조회에서 함께 계산된다.
    let dailyGrid: WorkDailyGrid
    // 최근 12주 일별 AI 토큰 잔디(이슈 #3 의 토큰 절반). 같은 조회에서 서버 일별 표 + 로컬 일별 맵 + 계정 버킷을 합쳐 나온다.
    var tokenDailyGrid: TokenDailyGrid = .empty
    /// 처음부터 펼쳐 둘 잔디 칸(그림 시험용 · 평소 nil). 칸은 눌러야 펼쳐진다(B47).
    var initialPinnedGrassCell: ContributionGridView.Cell? = nil
    // 주별 근무 리듬(2026-11-06 대표 결정 #d_V0mJ363LONEW — "근무 리듬이 매주 실시간 쌓이고 있는게 보이게끔 … 지난 기록들 누적 주차별로").
    // 비어 있으면(옛 픽스처 · 아직 계산 전) 옛 '지난주 근무 리듬'(heatmap) 그대로 그린다.
    var rhythmWeeks: WorkRhythmWeeks = .empty
    // 보고 있는 주(0 = 이번 주). 범위 밖이면 끝에 붙인다.
    var rhythmOffset: Int = 0
    // 지금 진행 중인 내 근무의 시작(없으면 nil). 이번 주 칸에만 1분마다 '지금까지'를 얹는다.
    var liveStart: Date? = nil
    // ◀ ▶ 눌림. nil 이면 넘기기 단추를 그리지 않는다(값+클로저 규약).
    var onRhythmOffset: ((Int) -> Void)? = nil
    // 시험 전용: 실시간 시계 대신 이 시각으로 그린다(nil 이면 TimelineView 가 1분마다 다시 그린다).
    var rhythmNow: Date? = nil
    // 토큰 잔디 섹션을 그릴지(= 서버 수집 허용). 수집 거부자는 서버에 일별 행이 없고 앞으로도 안 쌓이므로 빈 잔디를
    // 보여 주면 "내가 안 썼다"는 거짓말이 된다 — 섹션 자체를 뺀다. 본문 높이 예산도 이 값으로 갈린다.
    var showsTokenGrid: Bool = false
    // 첫 성공 로드 여부. false 면 "불러오는 중…"(syncMessage 재사용 금지).
    let hasLoaded: Bool
    // 마지막 조회가 실패로 끝났는지. true 면 로딩 문구 대신 실패 문구 + [다시 시도] 를 그린다.
    var hasFailed: Bool = false
    // [다시 시도] 액션. nil 이면 버튼을 그리지 않는다(값+클로저 규약 — 렌더 테스트가 스토어 없이 재현 가능).
    var onRetry: (() -> Void)? = nil
    // 목록 위쪽에서 배너/목표 편집 행이 먹은 높이(pt). 다른 네 패널은 이 값으로 무스크롤 행수를 줄이지만
    // 이 패널은 행 기반이 아니므로(회고 카드 + 7×24 히트맵 고정 높이) 본문 표시 높이를 잘라 스크롤로 넘긴다.
    var extraChromeHeight: CGFloat = 0
    // 스냅샷 전용: 넘치는 본문을 ScrollView 대신 클립으로 그린다(ImageRenderer 육안 확인용). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    // 최근 12주 잔디를 처음 무엇으로 보일지(맥 셋째 판 decl-05 3 — 한 자리에 하나, 머리 오른쪽 [근무|AI 토큰]). 앱은 늘 근무.
    var initialGrass: InsightsGrassKind = .work
    // 사용자가 고른 잔디(nil = initialGrass). 패널을 다시 열면 근무부터.
    @State var pickedGrass: InsightsGrassKind? = nil
    let onBack: () -> Void

    // 0=월 … 6=일. buckets 행 순서/회고 busiestDayIndex 와 같은 규약.
    private static let dayNames = ["월", "화", "수", "목", "금", "토", "일"]

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                Text("내 기록")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
            }
            PanelDivider()
            // 자리 문구의 '보여 줄 기록' 총량에 잔디 누적도 더한다 — 지난주가 비었어도(휴가) 최근 12주에 기록이
            // 있으면 본문을 그려야 잔디가 보인다(회고 카드는 자기 빈 줄로 "지난주 근무 기록이 없어요"를 말한다).
            if let placeholder = InsightsEmptyMessage.text(
                hasLoaded: hasLoaded,
                hasFailed: hasFailed,
                totalSeconds: heatmap.totalSeconds + dailyGrid.totalSeconds,
                // 근무 기록이 하나도 없어도 토큰 잔디에 값이 있으면 본문을 그린다 — 근무 타이머는 안 쓰고 AI 만 쓰는
                // 사용자에게 "지난주 근무 기록이 없어요" 한 줄만 띄우면 방금 만든 토큰 잔디가 통째로 안 보인다
                // (잔디에도 같은 이유로 dailyGrid 누적을 위 총량에 더한다).
                hasTokenGrass: showsTokenGrid && tokenDailyGrid.totalTokens > 0
            ) {
                HStack(spacing: 8) {
                    Text(placeholder)
                        .font(.caption)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    // 실패했을 때만 재시도를 준다 — 팝오버를 닫았다 다시 여는 것 말고는 재시도 경로가 없었다.
                    if hasFailed, let onRetry {
                        PanelRetryButton(action: onRetry)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            } else {
                insightsBody
            }
        }
        .padding(12)
        .pagePanelStyle()
    }

    /// 「지난주」 묶음(회고 카드 + 히트맵) + 「최근 12주」 묶음(잔디 둘) 본문. 자연 높이만으로 창 상한을 넘기므로 크롬이 없어도 예산이 정한 높이로
    /// 낮춰 스크롤로 넘긴다(InsightsPanelChromeBudget) — 팝오버는 위가 고정되고 아래로만 자라므로(CheckWindowAnchor)
    /// 상한을 넘긴 만큼 푸터가 화면 밖으로 잘린다. 배너/목표 편집 행이 얹히면 그만큼 더 낮춘다.
    @ViewBuilder
    private var insightsBody: some View {
        // 순서는 「지난주」(회고 + 근무 리듬) → 「최근 12주」(근무 잔디 + 토큰 잔디). 구조체 머리 주석의 근거 참고.
        // 묶음 **안**은 보통 구분선, 묶음 **사이**는 같은 구분선에 위아래 여백을 더 준다(InsightsSectionGroupGap) —
        // 292pt 폭에서 카드 테두리를 한 겹 더 두르면 회고 카드(자체 테두리)와 이중 테두리가 되고 좌우 패딩을
        // 두 번 먹는다. 묶음 제목도 두지 않는다: 네 섹션이 이미 "지난주 …"·"최근 12주 …" 캡션을 달고 있어
        // 묶음 제목을 붙이면 한 화면에 "지난주"가 세 번 나온다.
        // 맥 셋째 판 decl-05 3: 12주 잔디는 한 자리에 하나 — 근무 · AI 토큰은 머리 오른쪽 [근무|AI 토큰]으로 바꿔 본다.
        let content = VStack(spacing: 12) {
            retroCard
            PanelDivider()
            heatmapSection
            PanelDivider()
                .padding(.vertical, InsightsSectionGroupGap.extraSpacing)
            grassSection
        }
        // 지난주가 비면(회고 nil ⇔ 히트맵 0 — 같은 세션에서 나오므로 늘 함께 간다) 본문이 짧고, 토큰 섹션이 빠져도 짧다.
        let naturalHeight = InsightsPanelChromeBudget.naturalHeight(hasRetro: retro != nil, showsTokenGrid: showsTokenGrid)
        if let cap = InsightsPanelChromeBudget.capHeight(extraChromeHeight: extraChromeHeight, naturalHeight: naturalHeight) {
            // 깎인 본문의 바닥엔 "아래에 더 있다" 그라데이션을 얹고, 스크롤 내용 끝에 같은 높이의 여백을 둔다
            // (InsightsOverflowFade 참고). 두 경로(스크롤/클립)가 같은 모양이어야 스냅샷이 실제 화면을 말한다.
            if clipsOverflowInsteadOfScroll {
                // 스냅샷 전용: 자연 높이로 그린 뒤 위에서부터 cap 만큼만 남기고 잘라 낸다(ScrollView 는 렌더 불가).
                content
                    .padding(.bottom, InsightsOverflowFade.height)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, maxHeight: cap, alignment: .top)
                    .clipped()
                    .overlay(alignment: .bottom) { InsightsOverflowFade() }
            } else {
                // 높이를 명시로 못 박는다(리그/토큰/찌르기 목록과 같은 관례) — ScrollView 의 ideal 높이 추론에
                // 창 크기를 맡기지 않아야 팝오버 총높이가 상한 안에 결정적으로 들어온다.
                ScrollView(.vertical, showsIndicators: true) {
                    content
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, InsightsOverflowFade.height)
                }
                .frame(height: cap)
                .overlay(alignment: .bottom) { InsightsOverflowFade() }
            }
        } else {
            content
        }
    }

    // (a) 지난주 회고 카드 — 총 근무시간(크게) + 목표 대비 진행 + 전주 대비 증감 + 세션 수/가장 많이 일한 요일.
    @ViewBuilder
    private var retroCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
                Text("지난주 회고")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                Spacer(minLength: 4)
                if let retro, retro.metGoal {
                    Label("목표 달성", systemImage: "checkmark.seal.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(CheckTheme.working)
                        .fixedSize()
                }
            }
            if let retro {
                // 큰 글자는 시간만(카드 제목 '지난주 회고'가 '지난주'를 말한다 — decl-05 1).
                Text(MenuBarStatusFormatter.hoursMinutes(retro.totalSeconds))
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                // 목표 대비 진행 바 — 달성이면 working, 미달이면 accent(헤더 목표 바와 같은 관례).
                // 목표가 없으면(그룹 개편 개인 — `insightsGoalSeconds` 0) 바 · 목표 줄을 그리지 않는다. legacy 는 늘 목표가 있다.
                if retro.goalSeconds > 0 {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(CheckTheme.trackFill)
                            Capsule()
                                .fill(retro.metGoal ? CheckTheme.working : CheckTheme.accent)
                                .frame(width: max(0, proxy.size.width * Self.progress(retro)))
                        }
                    }
                    .frame(height: 5)
                    // 목표 대비 문장 줄은 뺐다(오른쪽 위 목표 달성 표시가 말한다). 목표 시간은 카드 말풍선(decl-05 1 · 4).
                }
                if let deltaLine = Self.deltaLine(retro) {
                    Text(deltaLine)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                // '세션 N회 · 가장 많이 일한 날' 줄도 카드 말풍선으로(decl-05 4).
            } else {
                Text(InsightsEmptyMessage.noRetro)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.fieldFill)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
        )
        .contentShape(Rectangle())
        .checkTooltip(retro.map(Self.retroHelp) ?? "")
    }

    // (d) 근무 리듬 히트맵 — 주별(2026-11-06): 기본 이번 주(진행 중 근무까지 1분마다 참) + ◀▶ 로 첫 주까지 넘겨보기.
    //     주별 자료가 아직 없으면(옛 픽스처 · 계산 전) 옛 '지난주 근무 리듬'(heatmap) 그대로.
    @ViewBuilder
    private var heatmapSection: some View {
        if rhythmWeeks.weekStarts.isEmpty {
            lastWeekHeatmapSection
        } else if let rhythmNow {
            weeklyRhythmSection(now: rhythmNow)
        } else {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                weeklyRhythmSection(now: context.date)
            }
        }
    }

    private func weeklyRhythmSection(now: Date) -> some View {
        let offset = min(max(0, rhythmOffset), rhythmWeeks.maxOffset)
        let weekStart = rhythmWeeks.weekStart(offset: offset)
        var map = rhythmWeeks.heatmap(offset: offset) ?? .empty
        if offset == 0, let weekStart {
            map = map.addingLive(from: liveStart, now: now, weekStart: weekStart)
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
                // 기간이 제목 안에 들어간다(이번 주 · 지난주 · 10월 26일 주) — 옛 규약 그대로(아래 lastWeekHeatmapSection 주석).
                Text(WorkRhythmWeekText.title(offset: offset, weekStart: weekStart))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let onRhythmOffset {
                    RhythmWeekStepper(offset: offset, maxOffset: rhythmWeeks.maxOffset, onChange: onRhythmOffset)
                }
            }
            WorkRhythmHeatmapGrid(heatmap: map, futureFrom: WorkRhythmWeekText.futureFrom(offset: offset, now: now))
            // 가장 활발한 시간만(그 주 총 시간은 회고 카드 · 머리 '이번 주'가 말한다 — decl-05 2).
            Text(InsightsRhythmCaption.text(map, offset: offset))
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
        }
    }

    // 옛 '지난주 근무 리듬' — 주별 자료가 없을 때만.
    @ViewBuilder
    private var lastWeekHeatmapSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
                // 회고 카드와 **같은 주**를 그린다는 사실이 캡션 안에 들어가야 한다(예전엔 "최근 8주" 합산이라
                // 두 칸이 서로 다른 기간을 말하면서도 나란히 놓여 있었다). v0.2.41 부터 위에 "최근 12주 …" 캡션이
                // 둘이나 있어, 기간을 오른쪽 꼬리표로 미뤄 두면 아래로 훑는 눈에 "12주짜리 셋째 격자"로 읽힌다.
                Text("지난주 근무 리듬")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                Spacer(minLength: 4)
            }
            WorkRhythmHeatmapGrid(heatmap: heatmap)
            if let peakText {
                Text("가장 활발한 시간: \(peakText)")
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
            }
        }
    }

    // (c) 최근 12주 잔디 — 한 자리에 하나(맥 셋째 판 decl-05 3). 머리 오른쪽 [근무|AI 토큰]으로 바꿔 보고,
    // '적게 ■■■■ 많이' 범례는 말풍선으로 옮겼다(잔디 칸마다 날짜 · 값 말풍선이 있어 제목 줄에 단다).
    // [AI 토큰]은 수집을 허용한 사람에게만(거부자는 서버에 일별 행이 없어 빈 잔디가 거짓말이 된다 — 고르기도 없다).
    @ViewBuilder
    private var grassSection: some View {
        let kind: InsightsGrassKind = showsTokenGrid ? (pickedGrass ?? initialGrass) : .work
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                    Text("최근 12주")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                }
                .contentShape(Rectangle())
                .checkTooltip(InsightsGrassKind.legendHelp(kind))
                Spacer(minLength: 4)
                if showsTokenGrid {
                    InsightsGrassPicker(selection: kind) { pickedGrass = $0 }
                }
            }
            switch kind {
            case .work:
                ContributionGridView(
                    weeks: dailyGrid.weeks,
                    values: dailyGrid.seconds,
                    weekStart: dailyGrid.weekStart,
                    isFuture: dailyGrid.isFuture(week:weekday:),
                    // 분모는 하루 8시간 고정 — 히트맵의 3600초 고정과 같은 철학(자기 최대값 기준이면 기준이 흔들린다).
                    denominator: WorkDailyGrid.fullDaySeconds,
                    levels: Self.dailyGridLevels,
                    color: Self.workGrassColor,
                    // 툴팁 값 문구는 모델 쪽 순수 함수(테스트 대상) — 여기 리터럴을 두면 픽셀 테스트가 못 보는 사각지대다.
                    valueText: WorkDailyGrid.tooltipValueText,
                    // 칸을 누르면 그날 근무 구간(B47). 근무 잔디에만 — 토큰 잔디는 누를 것이 없다.
                    details: { week, weekday in Self.workDayDetailLines(dailyGrid, week: week, weekday: weekday) },
                    initialPinned: initialPinnedGrassCell
                )
            case .token:
                ContributionGridView(
                    weeks: tokenDailyGrid.weeks,
                    values: tokenDailyGrid.tokens,
                    weekStart: tokenDailyGrid.weekStart,
                    isFuture: tokenDailyGrid.isFuture(week:weekday:),
                    // 분모는 하루 5천만 토큰 고정 — 근무 잔디의 8시간과 같은 철학(근거는 TokenDailyGrid.fullDayTokens 주석).
                    denominator: TokenDailyGrid.fullDayTokens,
                    levels: Self.dailyGridLevels,
                    color: Self.tokenGrassColor,
                    valueText: TokenDailyGrid.tooltipValueText
                )
            }
        }
    }

    /// 잔디 농도 단계 수(옅음→진함 4단계 + 빈 칸). 두 잔디가 같은 값을 쓴다 — 단계 수가 갈리면 같은 진하기가
    /// 서로 다른 뜻이 되어 나란히 놓인 두 격자를 비교할 수 없다.
    private static let dailyGridLevels = 4

    /// 날짜 칸을 눌렀을 때 보일 줄(B47 · 12-18 대표 #d_Iw2EJUy9QWzH "시각과 '저절로 끝남'까지만"). 글은 코어(WorkDaySegmentText)가
    /// 만들어 아이폰과 같다. 넘치면 마지막 줄을 '외 N개'로 접는다.
    static func workDayDetailLines(_ grid: WorkDailyGrid, week: Int, weekday: Int) -> [ContributionDetailLine] {
        let segments = grid.segments(week: week, weekday: weekday)
        guard !segments.isEmpty,
              let dayStart = TeamWeeklyGoal.kstCalendar.date(byAdding: .day, value: week * WorkRhythmHeatmap.dayCount + weekday,
                                                              to: grid.weekStart)
        else { return [] }
        let limit = WorkDaySegmentText.maxLines
        let shown = segments.count > limit ? Array(segments.prefix(limit - 1)) : segments
        var lines = shown.map {
            ContributionDetailLine(text: WorkDaySegmentText.range($0, dayStart: dayStart),
                                   note: $0.reason.map(WorkDaySegmentText.reason))
        }
        if segments.count > limit {
            lines.append(ContributionDetailLine(text: WorkDaySegmentText.overflow(segments.count - shown.count)))
        }
        return lines
    }

    // ── 잔디 두 개의 색 (2026-09-04 사장님 지시) ──────────────────────────────────────────────
    // 둘 다 accent(파랑)이던 시절엔 "근무 잔디랑 토큰 잔디가 똑같은 파란색이라 헷갈린다"는 지적이 나왔다.
    // 규약은 두 줄이다: **초록 = 근무, 보라 = AI 토큰.**
    //
    // ★ 지난주 근무 리듬 히트맵(WorkRhythmHeatmapGrid)은 **파랑 그대로 둔다** — 사장님 확정 사항이다.
    //   "근무 데이터니까 초록으로 통일하자"는 일관성 논리로 그것까지 바꾸지 마라. 히트맵은 격자 모양 자체가
    //   다르고(7×24 밀집 블록 vs 13×7 달력형) 캡션도 "지난주 근무 리듬"이라 애초에 혼동의 원인이 아니었다.
    //
    // 격자와 범례가 **같은 상수**를 봐야 한다 — 예전엔 두 자리에 색을 따로 적어, 한쪽만 고치면 범례와 칸이
    // 어긋난 채로 테스트가 초록이었다. 소스 계약 테스트가 이 상수 참조를 못 박는다.
    private static let workGrassColor = CheckTheme.working
    private static let tokenGrassColor = CheckTheme.aiToken

    // "화요일 15시" — peakSlot(가장 진한 칸)의 표시 문구. 데이터가 없으면 nil(줄 자체를 생략).
    private var peakText: String? {
        guard let peak = heatmap.peakSlot, peak.day >= 0, peak.day < Self.dayNames.count else { return nil }
        return "\(Self.dayNames[peak.day])요일 \(peak.hour)시"
    }

    // 목표 대비 진행 비율(0~1 클램프). 게이지 폭 계산 전용 — 표시 퍼센트는 GoalPercentFormatter 를 쓴다.
    private static func progress(_ retro: WeeklyRetro) -> Double {
        let goal = max(1, retro.goalSeconds)
        return min(1, max(0, Double(retro.totalSeconds) / Double(goal)))
    }

    /// 회고 카드 말풍선(decl-05 4) — 카드에서 뺀 목표 시간 · 세션 수 · 가장 많이 일한 날.
    /// "목표 40시간 · 세션 13회\n가장 많이 일한 날 목요일 9시간 37분". 목표가 없으면(개인) 목표 조각을 뺀다.
    static func retroHelp(_ retro: WeeklyRetro) -> String {
        var first: [String] = []
        if retro.goalSeconds > 0 { first.append("목표 \(HomeHoursText.hours(retro.goalSeconds))") }
        first.append("세션 \(retro.sessionCount)회")
        var lines = [first.joined(separator: " · ")]
        if let day = retro.busiestDayIndex, day >= 0, day < dayNames.count, retro.busiestDaySeconds > 0 {
            lines.append("가장 많이 일한 날 \(dayNames[day])요일 \(MenuBarStatusFormatter.hoursMinutes(retro.busiestDaySeconds))")
        }
        return lines.joined(separator: "\n")
    }

    // 전주 대비 증감. 전주 기록이 아예 없으면(0) 비교가 의미 없어 줄을 생략한다.
    private static func deltaLine(_ retro: WeeklyRetro) -> String? {
        guard retro.previousWeekSeconds > 0 else { return nil }
        let delta = retro.deltaSeconds
        if delta == 0 {
            return "전주와 같아요"
        }
        let sign = delta > 0 ? "+" : "-"
        return "전주 대비 \(sign)\(MenuBarStatusFormatter.hoursMinutes(abs(delta)))"
    }

}

// MARK: - Footer utility bar

// MARK: - 울트라 화면 (보유 수량) · 미션 화면 (v0.3.56 에 둘로 갈랐다)

/// 미션 줄의 문구·아이콘 규약(순수 — 값으로 검증한다).
///
/// **v0.2.34 에 이 줄들이 "미션 목록"이 아니라 "울트라" 화면에 산 이유**: 그때 실제 미션은 1개(오늘 3시간)뿐이었고,
/// 1행짜리 목록은 목록으로 안 읽히고 미완성으로 읽혔다. 화면이 답하는 질문은 **"울트라가 몇 개고 어떻게 채우나"**였다.
/// **v0.3.56 에 그 전제가 뒤집혔다**: 3시간 랩도 이번 주 근무도 이제 **루비**를 주고(울트라를 채우지 않는다), 주간 줄이
/// 울트라 화면 안에 묻혀 사장님조차 못 찾았다. 그래서 울트라 화면은 보유 수량만, 줄들은 레일 [미션] 화면으로 갔다
/// (사장님 지시 2026-10-16). "매일 첫 근무" · "연속 출근" 줄은 그 화면에서도 안 그린다(`MissionPanel.hiddenKinds`) —
/// 아래 문구들은 코어가 그 줄을 계속 만들고 기존 계약 테스트가 읽으므로 남겨 둔다.
enum MissionCopy {
    /// 미션 줄의 제목. **3시간 줄이 "마다"인 이유**: 그건 하루 한 번 끝나는 퀘스트가 아니라
    /// 그날 누적 3시간마다 다시 열리는 랩이다. "오늘 3시간"으로 적으면 한 번 채운 사람은 그날
    /// 남은 근무에서 더 받을 게 없다고 읽고, 실제로 두 번째·세 번째로 들어오는 울트라를
    /// 설명할 말이 화면에서 사라진다.
    static func title(_ kind: MissionProgress.Kind) -> String {
        switch kind {
        case .todayThreeHours: return "근무 3시간마다"
        case .dailyFloor:      return "매일 첫 근무"
        case .arrivalStreak:   return "연속 출근"
        }
    }

    static func icon(_ kind: MissionProgress.Kind) -> String {
        switch kind {
        case .todayThreeHours: return "clock.badge.checkmark"   // macOS 13+ (배포 타깃 14 ✓)
        case .dailyFloor:      return "sunrise.fill"
        case .arrivalStreak:   return "flame.fill"
        }
    }

    /// 보상 칩 문구. **nil = 이 줄에는 보상이 없다** → 칩을 아예 그리지 않는다.
    ///
    /// ★ 연속 출근이 nil 인 것이 사장님 확정 3이다: **스트릭은 표시만 하고 보상이 없다.**
    ///   서버 ultra_wallet_sync 는 스트릭으로 장부를 단 한 줄도 쓰지 않으며(그쪽 사후 단언이
    ///   'insert into ultra_ledger 개수 == 1' 로 못 박았다), 여기에 "5일마다 ⚡︎ +1" 같은 칩을 그리면
    ///   **없는 걸 약속하는 거짓말**이 된다. 5일째 되는 날 아무 일도 안 일어나고, 그때 사용자가
    ///   잃는 것은 울트라 하나가 아니라 이 화면 전체에 대한 신뢰다.
    ///
    /// ★ 밑바닥 보정을 "+1"로 쓰지 않는 이유: 그건 수입이 아니라 **바닥을 메워 주는 규칙**이다.
    ///   "+1"로 적으면 열흘 잠수 후 10개를 기대하게 되는데 실제로는 1개다(도장이 하루 하나뿐이라
    ///   보정도 한 번이다).
    static func reward(_ kind: MissionProgress.Kind) -> String? {
        if let ruby = rubyReward(kind) { return "+\(ruby)" }
        switch kind {
        case .todayThreeHours: return nil
        case .dailyFloor:      return "0개면 1개로"
        case .arrivalStreak:   return nil
        }
    }

    /// 루비로 주는 줄의 루비 수(v0.3.64 — 칩은 분홍 `RubyIcon` + "+3" 으로 그린다, 파란 💎 글자는 버렸다). 루비가 아니면 nil.
    /// 3 은 서버 `ruby_mission_grant()` 와 짝인 상수다(V0351 시험이 마이그레이션의 가장 나중 정의와 대조한다).
    static func rubyReward(_ kind: MissionProgress.Kind) -> Int? {
        switch kind {
        case .todayThreeHours: return 3
        case .dailyFloor, .arrivalStreak: return nil
        }
    }

    /// "받음" 칩. **이 칩이 남는 자리는 밑바닥 보정(`dailyFloor`) 한 줄뿐이다** — 3시간 줄이
    /// 반복 지급으로 바뀌면서 서버가 그 줄의 `claimed` 를 **언제나 false 로 보낸다**(랩이 또
    /// 열려 있으니 "오늘 치는 받았다"로 닫을 수가 없다). 죽은 문구처럼 보여도 지우면 안 된다.
    static let claimedChip = "받음"
    /// 잔량이 상한이라 **지금은 더 못 받는** 날의 칩.
    static let cappedChip = "가득 참"
    /// 3시간을 **이미 채워 두고 기다리는 중**일 때의 칩(v0.2.41 대기 규칙).
    static let pendingChip = "대기 중"
    /// 상한에 닿아 있다는 사실을 말하는 문장. 이 줄이 없으면 화면은 진행 바만 그린 채
    /// "아직 못 받았다"처럼 보이고, 사용자는 자기가 뭘 잘못했는지 영영 알 수 없다.
    ///
    /// ★ `capped` 는 "랩을 놓쳤다"가 아니라 **"지금 잔량이 상한 이상이다"** 를 뜻한다
    ///   (서버 20260901140000). 그래서 문장이 **현재형**이다 — 아직 아무것도 안 채운 사람에게도
    ///   참이 되므로 과거형("놓쳤어요")은 거짓말이 된다.
    ///
    /// ★ v0.2.41 에서 **뒷말이 바뀌었다**: 가득 찬 상태의 달성은 이제 소멸하지 않고 **대기**한다
    ///   (서버 20260903190000, 사장님 지시). 그래서 "쓰지 않으면 놓쳐요"는 이제 거짓말이다 —
    ///   안 써도 하나는 남아 기다린다. 다만 **대기는 하나뿐이고 그동안 카운터가 멈추므로**
    ///   여전히 쓰는 편이 이득이고, 그 사실을 그대로 말한다.
    /// ⚠️ **2026-09-13 에 울트라 보유 상한이 폐지돼 이 상태는 더 이상 생기지 않는다**(서버가 `capped` 를
    ///    항상 거짓으로 보낸다). 문구는 구버전 서버에 붙은 경우를 위해 남기되, "가득 찼다"는 이제 거짓이라
    ///    지금 규칙으로 고쳐 둔다 — 사문화된 가지라도 뜨는 순간 거짓말이면 안 된다.
    static let cappedNotice = "3시간을 채우면 루비를 받아요"
    /// 대기 중인 줄의 문장. 여기서 말해야 할 것은 경고가 아니라 **받는 방법**이다 —
    /// 이 사람은 이미 다 채웠고, 한 발만 쓰면 그 자리에서 들어온다(서버가 발사 직후 sync 로 지급한다).
    /// ⚠️ 같은 이유로 사문화됐다. 옛 규칙에서는 "울트라를 하나 써야 받는다"였지만 지금은 상한이 없어
    ///    다음 동기화에서 그냥 들어온다. 깃발이 남아 있는 사용자에게 옛 문구가 뜨면 거짓 약속이 된다.
    static let pendingNotice = "3시간 채웠어요 — 곧 들어와요"

    /// 그 줄 아래 보조 문장. 대기/상한인 날은 진행 시간 대신 **그 사실**을 말한다
    /// (그날의 진행률은 이미 100%라 시간을 말해 봐야 새로 알려 주는 것이 없다).
    ///
    /// ★ 대기가 상한보다 **먼저**다. 대기 중이면 잔량은 반드시 가득 차 있어 둘 다 참인데,
    ///   그 사람에게 "가득 찼어요"만 말하면 **이미 받아 둔 하나가 있다는 사실이 화면에서 사라진다.**
    static func detail(_ mission: MissionProgress) -> String {
        if mission.isPending { return pendingNotice }
        return mission.cappedToday ? cappedNotice : mission.detail
    }

    /// 그 줄 오른쪽에 무엇을 그리는가. **순수 값이라 뮤테이션이 여기서 죽는다.**
    ///
    /// ★ `.capped` → `.claimed` → `.reward` 순서를 건드리지 마라. `.claimed` 가 죽은 가지처럼
    ///   보이는 것은 3시간 줄 때문인데(반복 지급이라 서버가 `claimed` 를 언제나 false 로 보내
    ///   그 줄에는 "받음" 칩이 더 이상 뜨지 않는다), 밑바닥 보정 줄은 여전히 `claimedToday` 로
    ///   이 가지를 탄다. 지우면 그쪽이 보상 칩("0개면 1개로")을 이미 받은 뒤에도 계속 그린다.
    ///
    /// ★ `.pending` 은 그 셋 **앞에** 얹는다(순서를 바꾼 것이 아니라 앞에 하나를 더한 것이다).
    ///   대기 중이면 `cappedToday` 도 참이라, 뒤에 두면 영영 안 그려진다.
    static func chip(_ mission: MissionProgress) -> MissionChip {
        guard let reward = reward(mission.kind) else { return .none }
        if mission.isPending { return .pending }
        if mission.cappedToday { return .capped }
        if mission.claimedToday { return .claimed }
        // 루비 줄은 그림 칩(v0.3.64) — 글자 칩은 루비가 아닌 줄(밑바닥 보정 "0개면 1개로")뿐이다.
        if let ruby = rubyReward(mission.kind) { return .ruby(ruby) }
        return .reward(reward)
    }
}

/// 미션 줄 오른쪽 칩의 종류. `.none` 은 "칩이 없다"이지 "빈 칩"이 아니다.
enum MissionChip: Equatable {
    case none
    case reward(String)
    /// 루비 보상(v0.3.64) — `RubyIcon` + "+N". 3시간 줄이 이것이다.
    case ruby(Int)
    case claimed
    case capped
    /// 3시간을 채워 두고 기다리는 중. `.capped` 와 **다른 색**으로 그린다 —
    /// 하나는 "지금은 못 받아요"이고 하나는 "이미 받아 뒀어요"라, 같은 그림이면 뜻이 뭉개진다.
    case pending
}

/// 주간 누적 근무 보상 줄(v0.3.55)의 문구 규약(순수 — 값으로 검증한다).
///
/// **숫자는 전부 응답의 단계 표에서 온다**(20/40/60 · 20/50/200 을 여기 적지 않는다) — 서버 상수를 바꾸는 날 이 줄만
/// 옛 숫자를 약속하면 안 된다. 줄은 **지금 퀘스트 하나**를 말한다(코어 `WeeklyWorkGauge` — 사장님 늦은 변경 2026-10-16).
enum WeeklyWorkCopy {
    static let title = "이번 주 근무"
    static let icon = "calendar.badge.clock"   // macOS 13+ (배포 타깃 14 ✓)

    /// 줄 제목 — 진행 중 "이번 주 근무 · 40시간 달성하기", 마지막 단계를 넘으면 "이번 주 근무 완료".
    static func title(_ gauge: WeeklyWorkGauge) -> String {
        gauge.isComplete ? "\(title) 완료" : "\(title) · \(gauge.questHours)시간 달성하기"
    }

    /// 오른쪽 칩의 글자 — 진행 중 "+50"(지금 퀘스트의 보상), 완료 "+270 받았어요". 앞의 루비는 **그림**(`RubyIcon` — v0.3.64).
    /// 완료 칩의 숫자는 **장부에 들어간 합**(`claimedTotal`)만이다 — cron 이 아직이면 70 이고, 하나도 안 들어왔으면 칩이 없다.
    static func chip(_ gauge: WeeklyWorkGauge) -> String? {
        if gauge.isComplete { return gauge.claimedTotal > 0 ? "+\(gauge.claimedTotal) 받았어요" : nil }
        return "+\(gauge.reward)"
    }

    /// 게이지 아래 보조 문장 — 진행 중 "23시간 12분 / 40시간", 완료면 누적만("61시간 3분" — 다음 목표는 없다).
    static func detail(_ status: WeeklyWorkStatus, gauge: WeeklyWorkGauge) -> String {
        let worked = MissionProgress.hoursText(status.displayWorkedSeconds)
        return gauge.isComplete ? worked : "\(worked) / \(gauge.questHours)시간"
    }

    /// 줄의 말풍선 툴팁 — 규칙 한 줄. "월요일 0시에 새로 세요 · 20시간 20 · 40시간 50 · 60시간 200".
    static func rule(_ status: WeeklyWorkStatus) -> String {
        (["월요일 0시에 새로 세요"] + status.tiers.map { "\($0.hours)시간 \($0.ruby)" }).joined(separator: " · ")
    }

    /// 단계 표시(작은 칩) 글자 — 시간만("20").
    static func tierMark(_ tier: WeeklyWorkStatus.Tier) -> String { "\(tier.hours)" }

    /// 새로 받은 단계의 안내줄(`missionNotice`). 3시간 줄의 "3시간 채웠어요 — 루비 +3" 과 같은 모양이다.
    /// 여러 단계가 한꺼번에 들어오면(앱을 오래 꺼 뒀다 켠 날) **가장 높은 단계 + 합계**로 한 줄에 말한다.
    /// 이번 주 몫이 하나라도 있으면 "이번 주", 지난주 소급분뿐이면 "지난주". 빈 목록이면 nil(줄을 안 띄운다).
    static func grantNotice(_ grants: [WeeklyWorkStatus.Grant]) -> String? {
        guard !grants.isEmpty else { return nil }
        let total = grants.reduce(0) { $0 + $1.ruby }
        let thisWeek = grants.filter { $0.weekStart == nil }
        let shown = thisWeek.isEmpty ? grants : thisWeek
        let hours = shown.map(\.hours).max() ?? 0
        return "\(thisWeek.isEmpty ? "지난주" : "이번 주") \(hours)시간 채웠어요 — 루비 +\(total)"
    }
}

enum UltraPanelCopy {
    static let title = "울트라"
    /// 잔량을 모를 때 그리는 글자. **0 으로 접지 않는다** — 0 이라고 말하면 그건 만들어 낸 사실이다.
    static let unknownBalance = "—"
    static let loadingCaption = "불러오는 중…"
    static let failedCaption = "최신 잔량을 못 읽었어요"
    // 미션 목록 문구(빈 목록 · 실패)는 v0.3.56 에 `MissionPanelCopy` 로 옮겼다 — 이 화면에는 이제 목록이 없다.

    /// 무제한(관리자)일 때 큰 글자 자리에 들어가는 말. **여기서는 기호를 쓰지 않는다** —
    /// 이 화면은 폭이 넉넉하고(히어로 카드 한 줄을 통째로 쓴다), 뜻을 곧이곧대로 말할 수 있는
    /// 유일한 자리다. 배지의 ∞ 가 무엇이었는지도 여기서 답을 얻는다.
    static let unlimitedBalance = "무제한"
    /// 무제한일 때의 보조 문장. 획득 경로("미션을 채우면")를 말하지 않는 것이 요점이다 —
    /// 채울 필요가 없는 사람에게 할 일을 만들어 주지 않는다.
    static var unlimitedCaption: String {
        "\(UltraChargeStyle.holdSecondsText)초 꾹 누르면 발사 — 잔량을 쓰지 않아요"
    }

    static func heroCaption(balance: Int?, hasFailed: Bool, unlimited: Bool = false) -> String {
        // ★ 무제한이 실패보다 **앞이다**. failedCaption 은 "최신 **잔량**을 못 읽었어요"인데,
        //   잔량이 뜻을 갖지 않는 사람에게 그 문장은 아무 정보도 아니고 불안만 만든다.
        //   sync 실패 사실 자체는 사라지지 않는다 — 히어로 카드의 [다시 시도] 버튼이 hasFailed 로 따로 그려지고,
        //   미션 화면(v0.3.56)의 실패 문구와 [다시 시도]도 같은 깃발을 읽는다(그쪽은 관리자에게도 그대로 뜻이 있다).
        if unlimited { return unlimitedCaption }
        // 실패가 먼저다: 잔량은 남아 있어도(스토어가 알던 값을 버리지 않는다) 최신이라는 보장이 없다.
        if hasFailed { return failedCaption }
        guard let balance else { return loadingCaption }
        // ⚠️ 잔량 0 일 때의 안내는 **얻는 법**을 말해야 한다. 2026-09-13 부터 근무 3시간은
        //    울트라가 아니라 **루비**를 주므로 "근무 3시간마다 하나씩 생겨요"는 거짓이 됐다.
        //    지금 얻는 길은 둘이다 — 자정 밑바닥 1개, 그리고 상점에서 루비로 구매.
        return balance > 0
            ? "\(UltraChargeStyle.holdSecondsText)초 꾹 누르면 한 장 써요"
            : "상점에서 루비로 사요"
    }

    static func balanceText(_ balance: Int?, unlimited: Bool = false) -> String {
        if unlimited { return unlimitedBalance }
        return balance.map { String(max(0, $0)) } ?? unknownBalance
    }
}

/// 울트라 화면. 리그/토큰/찌르기/내 기록과 **같은 뼈대**다(뒤로 + 제목 + PanelDivider + 본문,
/// store 값을 값 + 클로저로만 받아 렌더 테스트 친화적으로 유지).
///
/// **v0.3.56 — 보유 수량만 말한다.** 사장님 지시(2026-10-16): "울트라 게이지에서는 울트라 보유수량만 표현하고. 나머지는
/// 전부 미션 페이지로 빼내자." 그래서 본문은 히어로 카드(잔량 · 보조 문장 · 실패 시 [다시 시도]) 하나뿐이다.
/// 미션 줄 · 이번 주 근무 줄 · 방금 받은 안내는 `MissionPanel`(레일 [미션])이 그린다. 목록이 없어 높이가 고정이므로
/// 창 높이 예산(`extraChromeHeight`)도 스크롤/클립 분기도 없다 — 배너·목표 편집이 얹혀도 이 카드는 줄일 것이 없다.
private struct UltraPanel: View {
    let balance: Int?
    /// 서버가 말해 준 무제한(관리자). 기본값 false — 안 넘기면 지금과 완전히 같다.
    var isUnlimited: Bool = false
    var hasFailed: Bool = false
    var onRetry: (() -> Void)? = nil
    let onBack: () -> Void

    static let heroHeight: CGFloat = 72

    /// 히어로 아이콘을 accent 로 그릴 조건. **무제한은 잔량이 0 이어도 켜진 상태다** —
    /// 관리자는 재화를 안 쓰므로 잔량이 0 에 머무는 것이 정상이고, 그 화면이 회색으로 죽으면
    /// "울트라를 못 쏜다"는 거짓말이 된다(서버는 그래도 발사한다).
    private var isCharged: Bool { isUnlimited || (balance ?? 0) > 0 }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                Text(UltraPanelCopy.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
            }
            PanelDivider()
            heroCard
        }
        .padding(12)
        .pagePanelStyle()
    }

    @ViewBuilder
    private var heroCard: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(CheckTheme.accent.opacity(isCharged ? 0.18 : 0.08))
                Image(systemName: "bolt.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(isCharged ? CheckTheme.accent : CheckTheme.secondaryText)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(UltraPanelCopy.balanceText(balance, unlimited: isUnlimited))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CheckTheme.primaryText)
                    // 단위는 **셀 수 있을 때만** 붙인다. "무제한 개"는 말이 아니다.
                    if !isUnlimited {
                        Text("개")
                            .font(.caption)
                            .foregroundStyle(CheckTheme.secondaryText)
                    }
                }
                Text(UltraPanelCopy.heroCaption(balance: balance, hasFailed: hasFailed, unlimited: isUnlimited))
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            // 실패했을 때만 재시도를 준다(리그/토큰/내 기록과 같은 3분기 규약).
            if hasFailed, let onRetry { PanelRetryButton(action: onRetry) }
        }
        .frame(height: Self.heroHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(CheckTheme.accent.opacity(0.28), lineWidth: 1)
        )
    }
}

/// 미션 화면 문구(v0.3.56). 빈 목록 · 불러오는 중 · 실패 문장은 예전 울트라 화면의 미션 목록 문구를 그대로 옮겼다
/// (빈 목록만 "충전 경로"에서 바꿨다 — 2026-09-13 부터 미션 보상은 울트라가 아니라 루비라 "충전"이 맞지 않는다).
enum MissionPanelCopy {
    static let title = "미션"
    static let loadingCaption = UltraPanelCopy.loadingCaption
    static let failedCaption = "미션을 불러오지 못했어요"
    static let emptyCaption = "받을 수 있는 미션이 아직 없어요"
}

/// 미션 화면(v0.3.56 — 레일 [미션]). 울트라 화면과 **같은 뼈대**(뒤로 + 제목 + PanelDivider + 본문)이고, 본문은
/// **근무 3시간마다**(`MissionRowView`) → **이번 주 근무**(`WeeklyWorkRowView`, 게이지를 만들 만큼 알 때만) → 방금 받은 안내 줄
/// → **도전 미션**(v0.3.58 — `AchievementSectionView`, 계열마다 한 줄 · 사장님 확정 2026-10-19).
///
/// v0.3.58: 도전 미션 9줄이 붙으며 본문이 늘 상한을 넘는다 — **본문 전체(안내줄 포함)가 한 스크롤 안**이다. 안내줄은 예전처럼
/// 줄들 바로 아래(위 여백 12pt 그대로)에 서서 화면을 열면 처음부터 보인다. 스크롤 창의 높이 = 예전 줄 상한(`visibleRows` — 배너 ·
/// 목표 편집 · 안내줄이 먹은 만큼 줄어든다) + 안내줄 몫이라, **창 높이는 v0.3.56 의 최악값을 넘지 않는다**(700pt 예산이 그대로다).
/// 같은 판에 **받기**가 붙었다(사장님 2026-10-19): 채운 줄 · 이번 주 근무 줄에 [받기 💎+N] — 동작은 환경값(`missionClaim`)으로
/// 줄에 내려간다(주간 줄 호출부 글자를 바꾸지 않으려고 — `MissionClaimContext` 주석). 제목 행 오른쪽엔 루비 잔량(`MissionRubyBalance`)
/// 이 서서 받는 순간 숫자가 올라간다 — 뒤로 버튼(27pt)보다 낮아 제목 행 높이는 그대로다.
/// 받기 **실패는 안내줄로 띄우지 않는다**(검토 지적 2026-10-19): 안내줄은 절 위에 끼어 절의 줄을 26pt 밀고 창을 38pt 줄였고, 넷째
/// 줄부터는 누른 사람의 스크롤 밖이었다. 실패는 그 줄의 보조 문장 자리가 말한다(`MissionClaimContext.failedKeys` · `weeklyFailed`).
/// 절이 줄을 아직 모르는 동안(불러오는 중 · 실패)은 받은 뒤의 높이를 미리 잡는다(`reservesViewport` — 첫 열기의 100pt 자람).
///
/// ★ **"매일 첫 근무"(밑바닥 보정) · "연속 출근" 줄은 안 그린다**(사장님 지시 2026-10-16: "매일 첫 근무 설명은 빼버리고,
///   연속 근무일수는 [헤더 카드] 여기에 뜨게끔 밖으로 빼줘"). **화면에서만 뺐다** — 서버의 밑바닥 보정 규칙(잔량 0이면 1개로)은
///   그대로 돌고, 연속 일수는 헤더 카드의 칩(`HeaderStreakChip`)이 말한다. 코어 `MissionProgress.rows(from:)` 는 그 두 줄을
///   계속 만든다(폰 · 기존 테스트가 순서와 내용에 기댄다) — 거르는 자리는 이 뷰 하나다(`hiddenKinds`).
///
/// ★ **v0.3.64 — 세 묶음**(사용자 결정 2026-10-22: "일일미션, 주간미션, 누적미션 이렇게 3개로 나눠서"). 순서는 **일일 → 주간 → 누적**
///   이고 머리는 셋 다 예전 "도전 미션" 소제목 모양(`MissionGroupHeader`)이다:
///   · 일일 미션 — 머리 옆 "자정에 초기화 · 안 받으면 사라져요" · 맨 위 "근무 3시간마다"(자동 지급 · 버튼 없음 그대로) · 안내줄 ·
///     서버 `daily` 6줄(미니게임 3종 · 1:1 3종, sort 순 — `dailyMissions`, nil 이면 6줄만 감춘다).
///   · 주간 미션 — "이번 주 근무" 줄 그대로(줄을 그릴 만큼 모르면 머리째 안 그린다).
///   · 누적 미션 — 예전 도전 미션 13개(계열 한 줄) 그대로(`AchievementSectionView`).
///   스크롤 창 높이(`capHeight`)는 그대로다 — 묶음 머리는 **스크롤 내용**의 높이에만 더해진다(`contentHeight`). 창이 안 자란다.
private struct MissionPanel: View {
    let missions: [MissionProgress]
    /// 크리스마스 이벤트 줄(서버 `event_missions` — 기간 12-14 ~ 받기 마감 01-01 KST 동안만). 비면 묶음째 안 그린다(간격도 없다).
    var eventMissions: [EventMission] = []
    /// 일일 미션 줄(v0.3.64 — 서버 `daily`, 하루가 끝난 응답이면 새 날의 모양). **nil = 감춘다**(옛 서버 · 404 · 해석 실패 · 아직 모름).
    var dailyMissions: [DailyMissionStatus.Mission]? = nil
    /// 〔GGL §7 · 대표 #d_LzkrZT0yEu8U〕 막힌 일일 줄의 까닭. 막히지 않은 줄이면 nil.
    /// 이번 주 누적 근무 보상(v0.3.55). nil 이거나 줄을 그릴 만큼 모르면(`gauge == nil`) 줄을 **안 그린다** — 함수가 없는
    /// 옛 서버 · 첫 조회 전. 3시간 줄 **바로 아래**에 선다(둘 다 근무로 받는 루비다).
    var weeklyWork: WeeklyWorkStatus? = nil
    /// 미션을 한 번이라도 성공적으로 받았는가(빈 목록과 로드 전을 가른다 — 토큰 보드와 같은 규약).
    let hasLoaded: Bool
    var hasFailed: Bool = false
    /// 방금 미션을 달성했다는 지속 안내(연출은 2초면 사라진다). 줄들 **아래**에 선다.
    var notice: String? = nil
    /// 도전 미션 절(v0.3.58). 기본값 `.hidden` — 안 넘기면 v0.3.56 과 같은 화면이다(서버에 기능이 없을 때도 이 값이다).
    var achievementSection: AchievementSectionState = .hidden
    /// 제목 행의 루비 잔량(v0.3.58). nil = 모름("—").
    var rubyBalance: Int? = nil
    /// 받기 맥락(v0.3.58) — 줄들에 환경값으로 내려간다. 기본값은 "아무것도 안 함".
    var claim = MissionClaimContext()
    var onRetry: (() -> Void)? = nil
    var extraChromeHeight: CGFloat = 0
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 스냅샷 전용(v0.3.64 — `CheckMenuView.previewFullMissionList`): 스크롤 창에 자르지 않고 내용을 통째로 그린다. 앱은 언제나 false.
    var showsFullContentForPreview: Bool = false
    let onBack: () -> Void

    /// 화면에서 빼는 줄(위 ★). 코어가 줄을 더 만들게 돼도(새 미션) 여기 없는 것은 그대로 선다.
    static let hiddenKinds: Set<MissionProgress.Kind> = [.dailyFloor, .arrivalStreak]
    static let rowHeight: CGFloat = 56
    static let rowSpacing: CGFloat = 8
    /// 예전 울트라 화면의 상한(4줄)은 히어로 카드(72pt + 간격 12)를 이미 뺀 값이었다. 이 화면엔 히어로가 없으니
    /// 그 84pt 를 한 줄(56 + 8)로 돌려받아 5줄이다 — 창 높이는 예전 울트라 화면의 최악값을 넘지 않는다.
    static let maxVisibleRows = 5
    /// 안내줄 한 줄이 먹는 높이(바깥 VStack spacing 12 포함).
    static let noticeStripHeight: CGFloat = 14 + 12

    private var noticeHeight: CGFloat {
        (notice?.isEmpty == false) ? Self.noticeStripHeight : 0
    }

    /// 그릴 미션 줄(빼는 줄을 거른 뒤 — 줄 수 셈과 그리기가 같은 값을 쓴다).
    private var shownMissions: [MissionProgress] {
        missions.filter { !Self.hiddenKinds.contains($0.kind) }
    }

    /// 그릴 주간 줄(게이지를 만들 만큼 알 때만 — 줄 수 셈과 그리기가 같은 판정을 쓴다).
    private var weeklyRow: WeeklyWorkStatus? {
        weeklyWork.flatMap { $0.gauge == nil ? nil : $0 }
    }

    private var visibleRows: Int {
        ListRowBudget.visibleRows(
            maxVisibleRows: Self.maxVisibleRows,
            rowHeight: Self.rowHeight,
            rowSpacing: Self.rowSpacing,
            extraChromeHeight: extraChromeHeight + noticeHeight
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                IconButton(icon: "chevron.left", help: "뒤로", action: onBack)
                Text(MissionPanelCopy.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 6)
                // 실패했을 때만 재시도를 준다(리그/토큰/내 기록과 같은 3분기 규약). 제목 행에 두는 이유: 줄을 이미 받아 둔
                // 사람의 sync 가 실패해도(줄은 알던 값 그대로) 다시 밀 자리가 있어야 한다 — 예전엔 울트라 히어로 카드가 그 자리였다.
                // 도전 미션을 한 번도 못 받았는데 실패해도 같은 버튼이다(v0.3.58) — 같은 [다시 시도]가 지갑과 도전 미션을 함께 다시 묻는다.
                if hasFailed || achievementSection == .failed, let onRetry { PanelRetryButton(action: onRetry) }
                MissionRubyBalance(balance: rubyBalance, reduceMotion: claim.reduceMotion)
            }
            PanelDivider()
            missionList
                .environment(\.missionClaim, claim)
        }
        .padding(12)
        .pagePanelStyle()
    }

    /// 일일 묶음 머리 오른쪽 "받을 보상 N개"(그리는 줄에서 센다 — 하루가 끝난 줄은 이미 [받기]가 없다).
    private var dailyClaimableCount: Int {
        (dailyMissions ?? []).filter(\.isClaimable).count   // 〔GGL〕 막힌 줄은 받을 것이 아니다
    }

    /// 스크롤 **내용**의 높이(v0.3.64 — 세 묶음). 그리기와 같은 셈이다: 일일 머리 + 일일 줄(3시간 · 그 밖의 미션 줄 · 서버 일일 줄) +
    /// 안내줄 + 주간 묶음(머리 + 줄) + 누적 절. 창 높이를 정하는 것은 이 값이 아니라 `capHeight`(예전 줄 상한)다 — 넘치면 스크롤이다.
    /// 크리스마스 이벤트 묶음(맨 위)도 센다 — 묶음 + 뒤 간격(`EventMissionSectionLayout`). 줄이 없으면 0.
    static func contentHeight(missionRowCount: Int, dailyRowCount: Int, hasNotice: Bool, hasWeekly: Bool,
                              achievementSection: AchievementSectionState, eventRowCount: Int = 0,
                              dailyCompactRowCount: Int = 0) -> CGFloat {
        let groupHeader = MissionGroupLayout.headerHeight + rowSpacing
        let dailyRows = max(1, missionRowCount) + dailyRowCount
        let weekly = hasWeekly ? rowSpacing + groupHeader + rowHeight : 0
        // 셋째 판 4-4-5 5번: 한 번이면 끝나는 일일 줄은 낮은 한 줄(`AchievementSectionLayout.compactRowHeight`).
        let compactSaving = CGFloat(min(dailyCompactRowCount, dailyRowCount))
            * (rowHeight - AchievementSectionLayout.compactRowHeight)
        return EventMissionSectionLayout.height(rowCount: eventRowCount)
            + groupHeader + listContentHeight(rowCount: dailyRows) - compactSaving + (hasNotice ? noticeStripHeight : 0)
            + weekly + AchievementSectionLayout.height(achievementSection)
    }

    @ViewBuilder
    private var missionList: some View {
        let missions = shownMissions
        let daily = dailyMissions ?? []
        // 스크롤 창 = 예전 줄 상한 + 안내줄 몫(안내줄이 스크롤 안으로 들어왔다 — 창 높이 합은 v0.3.56 과 같다).
        let capHeight = Self.listContentHeight(rowCount: visibleRows) + noticeHeight
        // 묶음 머리 · 일일 줄 · 주간 줄 · 누적 절도 같은 셈에 든다 — 빼고 세면 스크롤로 넘어가야 할 높이를 펼쳐 창이 자란다.
        let contentHeight = Self.contentHeight(missionRowCount: missions.count, dailyRowCount: daily.count,
                                               hasNotice: noticeHeight > 0, hasWeekly: weeklyRow != nil,
                                               achievementSection: achievementSection,
                                               eventRowCount: eventMissions.count + (claim.santaBoss != nil ? 1 : 0),
                                               dailyCompactRowCount: daily.filter { AchievementSectionLayout.isCompact($0.row) }.count)
        let rows = VStack(spacing: Self.rowSpacing) {
            // ── 크리스마스 이벤트(맨 위) — 서버가 항목을 줄 때만(기간 밖 · 옛 서버면 묶음째 없다 · 간격도 없다) ──
            if !eventMissions.isEmpty || claim.santaBoss != nil {
                EventMissionSectionView(rows: eventMissions, santaBoss: claim.santaBoss)
            }
            // ── 일일 미션(v0.3.64) — 머리 · 3시간 줄 · 안내줄 · 서버 일일 줄 ──
            // 셋째 판 4-4-5 3번: "자정에 초기화 …"는 제목 옆에 늘 붙이지 않고 제목 말풍선으로.
            MissionGroupHeader(title: DailyMissionCopy.sectionTitle,
                               pendingCount: dailyClaimableCount,
                               claimAll: MissionClaimAllOffer.daily(dailyMissions),
                               help: DailyMissionCopy.resetNote)
            if missions.isEmpty {
                Text(hasLoaded ? MissionPanelCopy.emptyCaption
                               : (hasFailed ? MissionPanelCopy.failedCaption : MissionPanelCopy.loadingCaption))
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            } else {
                ForEach(missions.prefix(1)) { MissionRowView(mission: $0) }
                ForEach(missions.dropFirst()) { MissionRowView(mission: $0) }
            }
            // 안내줄 — 3시간 줄 바로 아래(그 줄이 낸 "3시간 채웠어요 — 루비 +3"이다), 위 여백은 예전과 같은 12pt(간격 8 + 4).
            // 높이를 박아 두는 이유: 스크롤 판정이 이 몫을 `noticeStripHeight` 로 센다(글자 크기가 달라져도 셈과 그림이 안 갈린다).
            if let notice, !notice.isEmpty {
                Text(notice)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.accent)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: Self.noticeStripHeight - 12,
                           maxHeight: Self.noticeStripHeight - 12, alignment: .leading)
                    .padding(.top, 12 - Self.rowSpacing)
            }
            ForEach(daily) { AchievementRowView(mission: $0.row, group: .daily(game: $0.game)) }
            // ── 주간 미션 — 줄을 그릴 만큼 모르면 머리째 안 그린다(빈 묶음을 세우지 않는다) ──
            if let weeklyRow {
                MissionGroupHeader(title: WeeklyMissionCopy.sectionTitle)
                WeeklyWorkRowView(status: weeklyRow)
            }
            // ── 누적 미션(v0.3.58 의 도전 미션) — 절이 없으면(`.hidden`) 아무것도 안 그린다(간격도 없다) ──
            if achievementSection != .hidden {
                AchievementSectionView(state: achievementSection)
            }
        }
        if showsFullContentForPreview {
            rows.frame(maxWidth: .infinity, alignment: .top)
        } else if contentHeight <= capHeight {
            // 도전 미션 절이 줄을 아직 모르면(불러오는 중 · 실패) 받은 뒤의 높이(스크롤 상한)를 미리 잡는다 — 문구 한 줄로 세면
            // 첫 열기마다 팝오버가 답이 올 때 100pt 자랐다(검토 지적 2026-10-19 · `AchievementSectionState.reservesViewport`).
            rows.frame(maxWidth: .infinity, alignment: .top)
                .frame(height: achievementSection.reservesViewport ? capHeight : nil, alignment: .top)
        } else if clipsOverflowInsteadOfScroll {
            // 스냅샷 전용: ImageRenderer 는 ScrollView 안쪽을 못 그린다(목록 패널이 모두 같은 우회를 쓴다).
            rows.frame(maxWidth: .infinity, alignment: .top)
                .frame(height: capHeight, alignment: .top)
                .clipped()
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                rows.frame(maxWidth: .infinity)
            }
            .frame(height: capHeight)
        }
    }

    static func listContentHeight(rowCount: Int) -> CGFloat {
        guard rowCount > 0 else { return 0 }
        return CGFloat(rowCount) * rowHeight + CGFloat(rowCount - 1) * rowSpacing
    }
}

private struct MissionRowView: View {
    let mission: MissionProgress

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: MissionCopy.icon(mission.kind))
                .font(.system(size: 13, weight: .semibold))
                // 랩 수도 함께 본다: 3시간 줄은 `claimed` 가 언제나 false라, 오늘 세 개를 받고도
                // 아이콘이 영영 안 물들면 화면이 "아직 아무것도 안 줬다"고 거짓말한다.
                .foregroundStyle(mission.claimedToday || mission.lapsGrantedToday > 0
                                 ? CheckTheme.working : CheckTheme.accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(MissionCopy.title(mission.kind))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    chip
                }
                if let progress = mission.progress {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(CheckTheme.trackFill)
                            Capsule()
                                .fill(progress >= 1 ? CheckTheme.working : CheckTheme.accent)
                                .frame(width: max(0, proxy.size.width * min(1, max(0, progress))))
                        }
                    }
                    .frame(height: 4)      // HeaderCard 진행 바와 같은 관용구 — 렌더 검증된 패턴이다
                }
                Text(MissionCopy.detail(mission))
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: MissionPanel.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }

    @ViewBuilder
    private var chip: some View {
        switch MissionCopy.chip(mission) {
        case .none:
            // 보상이 없는 줄(연속 출근)에는 칩을 그리지 않는다 — 사장님 확정 3.
            EmptyView()
        case .claimed:
            HStack(spacing: 3) {
                Image(systemName: "checkmark").font(.system(size: 9, weight: .bold))
                Text(MissionCopy.claimedChip).font(.caption2.weight(.bold))
            }
            .foregroundStyle(CheckTheme.working)
        case .capped:
            Text(MissionCopy.cappedChip)
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.pending)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(CheckTheme.pending.opacity(0.16)))
        case .pending:
            // 근무색(초록)으로 그린다 — 이건 경고가 아니라 **이미 벌어 둔 것**이다.
            // 주황(가득 참)과 색까지 갈라야 한 눈에 두 상태가 구별된다.
            Text(MissionCopy.pendingChip)
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.working)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(CheckTheme.working.opacity(0.16)))
        case .reward(let text):
            Text(text)
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(CheckTheme.accent.opacity(0.16)))
        case .ruby(let amount):
            // 분홍 루비 그림 + "+3"(v0.3.64 — 상단 잔량 칩과 같은 그림). 칩 모양 · 색은 글자 칩 그대로다.
            RubyRewardLabel(text: "+\(amount)")
                .foregroundStyle(CheckTheme.accent)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(CheckTheme.accent.opacity(0.16)))
        }
    }
}

/// 주간 누적 근무 보상 줄(v0.3.55). 3시간 줄(`MissionRowView`)과 **같은 뼈대**(아이콘 · 제목 + 오른쪽 칩 · 진행 바 · 보조 문장 ·
/// 같은 높이)다. 게이지는 **지금 퀘스트 하나**(코어 `WeeklyWorkGauge` — 사장님 늦은 변경): 제목 "이번 주 근무 · 40시간 달성하기",
/// 칩 "💎 +50", 바는 이번 주 누적 ÷ 퀘스트 시간, 아래 "23시간 12분 / 40시간". 마지막 단계를 넘으면 "이번 주 근무 완료" ·
/// 근무색 가득 찬 바 · "💎 +N 받았어요"(장부 합)로 바뀌고 다음 목표는 없다. 이미 넘긴 단계는 보조 문장 오른쪽에 작은 표시로만
/// 남는다(받았으면 체크 + 근무색, 장부가 아직이면 흐리게). 규칙 한 줄은 말풍선 툴팁(줄 높이를 늘리지 않는다 — 팝오버 높이 예산).
/// private 가 아닌 이유: 렌더 테스트가 이 줄 하나만 그려 색(완료 막대 · 넘긴 단계 표시 · 아이콘)을 픽셀로 잰다 — 팝오버 전체
/// 그림에서는 다른 줄의 같은 색에 섞여 하나를 걷어내도 초록이었다(검토 지적 2026-10-16).
///
/// v0.3.58 받기(사장님 2026-10-19 "기존의 주간 목표시간 달성하는것도 받는 버튼으로 받게 바꿔주고"): 받기 서버가 받을 것이 있다고
/// 말하면(`hasClaimable` — 어느 주든) 오른쪽 세로 가운데에 [받기 💎+N] — **한 번에 전부** 받는다. 그동안 오른쪽 위 칩(지금 퀘스트의
/// 보상)은 감춘다 — 칩 "💎 +50" 옆 버튼 "💎+20" 은 어느 것이 지금 받는 루비인지 헷갈린다. 옛 서버(새 칸 없음)는 예전 그대로다.
/// 동작은 환경값(`missionClaim`)으로 받는다 — 호출부 글자 `WeeklyWorkRowView(status: weeklyRow)` 는 소스 계약 테스트가 읽는다.
struct WeeklyWorkRowView: View {
    let status: WeeklyWorkStatus

    @Environment(\.missionClaim) private var claim
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        if let gauge = status.gauge {
            row(gauge)
        }
    }

    private func row(_ gauge: WeeklyWorkGauge) -> some View {
        // 완료는 근무색 — 진행 중(강조색)과 색으로 갈린다.
        let barTint = gauge.isComplete ? CheckTheme.working : CheckTheme.accent
        let passed = status.tiers.filter { gauge.hasPassed($0) }
        let claimable = status.hasClaimable
        // 받기가 실패했으면 보조 문장 자리에 실패 문장(도전 미션 줄과 같은 규약 — 검토 지적 2026-10-19). 넘긴 단계 표시는 그동안
        // 비킨다(버튼 옆 글자 열이 140pt 남짓이라 둘이 같이 서면 문장이 잘린다).
        let failed = claimable && claim.weeklyFailed
        let reduces = claim.reduceMotion ?? systemReduceMotion
        // 버튼이 서면 글자 열이 좁아진다 — 제목("이번 주 근무 · 40시간 달성하기")이 말줄임 대신 살짝 줄어들게(없을 땐 1 = 예전 그대로).
        let squeeze: CGFloat = claimable ? 0.8 : 1
        return HStack(spacing: 10) {
            Image(systemName: WeeklyWorkCopy.icon)
                .font(.system(size: 13, weight: .semibold))
                // 완료했거나 한 단계라도 받았으면 근무색 — 3시간 줄이 랩 수로 아이콘을 물들이는 것과 같은 규약.
                .foregroundStyle(gauge.isComplete || status.tiers.contains(where: \.claimed) ? CheckTheme.working : CheckTheme.accent)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(WeeklyWorkCopy.title(gauge))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(squeeze)
                    Spacer(minLength: 4)
                    if !claimable { chip(gauge) }
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(CheckTheme.trackFill)
                        Capsule()
                            .fill(barTint)
                            .frame(width: max(0, proxy.size.width * min(1, max(0, gauge.fill))))
                    }
                }
                .frame(height: 4)      // MissionRowView 와 같은 관용구
                HStack(spacing: 6) {
                    Text(failed ? AchievementCopy.claimFailedCaption : WeeklyWorkCopy.detail(status, gauge: gauge))
                        .font(failed ? .caption2.weight(.semibold) : .caption2)
                        .foregroundStyle(failed ? CheckTheme.pending : CheckTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(squeeze)
                    Spacer(minLength: 4)
                    if !failed {
                        HStack(spacing: 3) {
                            ForEach(passed, id: \.hours) { tierMark($0) }
                        }
                    }
                }
            }
            if claimable {
                MissionClaimButton(amount: status.pendingRuby, inFlight: claim.weeklyInFlight) {
                    claim.claimWeekly()
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: MissionPanel.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(claimable ? CheckTheme.accent.opacity(0.55) : CheckTheme.border, lineWidth: 1))
        // 받기 연출(v0.3.58) — 도전 미션 줄과 같은 "+N" 알약이 버튼 자리에서 떠오른다.
        .overlay(alignment: .trailing) {
            if let burst = claim.bursts[MissionClaimBurst.weeklyTarget] {
                MissionClaimBurstView(amount: burst.amount, reduceMotion: reduces)
                    .id(burst.serial)
                    .padding(.trailing, 12)
            }
        }
        .animation(MissionClaimMotion.rowSettle(reduceMotion: reduces), value: claimable)
        .checkTooltip(WeeklyWorkCopy.rule(status))
    }

    @ViewBuilder
    private func chip(_ gauge: WeeklyWorkGauge) -> some View {
        if let text = WeeklyWorkCopy.chip(gauge) {
            let tint = gauge.isComplete ? CheckTheme.working : CheckTheme.accent
            // 분홍 루비 그림 + 글자(v0.3.64). 완료면 앞에 체크.
            RubyRewardLabel(text: text, leadingSymbol: gauge.isComplete ? "checkmark" : nil)
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.16)))
        }
    }

    /// 넘긴 단계의 작은 표시("✓20"). 받았으면 근무색 + 체크, 장부가 아직이면(cron ≤ 1분) 흐리게 — 받았다고 그리지 않는다.
    private func tierMark(_ tier: WeeklyWorkStatus.Tier) -> some View {
        let tint: Color = tier.claimed ? CheckTheme.working : CheckTheme.secondaryText
        return HStack(spacing: 2) {
            if tier.claimed {
                Image(systemName: "checkmark").font(.system(size: 7, weight: .bold))
            }
            Text(WeeklyWorkCopy.tierMark(tier))
                .font(.caption2.weight(.bold))
                .monospacedDigit()
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 5)
        .background(Capsule().fill(tier.claimed ? tint.opacity(0.16) : CheckTheme.trackFill))
    }
}

/// 푸터 동기화 문구(SyncStatusView)에 남는 텍스트 폭 예산(순수 계산 — 결정적 검증 지점).
///
/// 푸터는 `[동기화 문구][Spacer][아이콘 버튼…]` 한 줄이고 팝오버 폭은 340 고정이다. 문구만 유연 요소라
/// 버튼을 하나 더할 때마다 문구가 27+8pt 씩 먼저 잘린다. v0.2.11 초안이 여기에 다섯 번째 버튼을 세워
/// "자리 비움으로 자동 근무종료됨"(121pt)이 "자리 비움으로 자동…"으로 잘렸던(핵심어 '근무종료됨' 소실)
/// 회귀를 상수로 못 박아 둔다. 4버튼이 상한이고, 그래도 넘치는 긴 문구는 minimumScaleFactor 로 줄여 담는다.
enum FooterWidthBudget {
    /// 본문 열 316 - 푸터 padding 12*2 = 292. (창이 414 로 넓어져도 본문 열은 316 그대로다 —
    /// 푸터는 레일 아래로 내려가지 않고 본문 열 안에 남는다. CheckMenuView.contentColumnWidth 주석 참고.)
    static let contentWidth: CGFloat = 316 - 12 * 2
    static let iconButtonWidth: CGFloat = 27
    static let spacing: CGFloat = 8
    static let spacerMinWidth: CGFloat = 6
    /// 상태 원형 표시(7pt)와 그 옆 간격(6pt) — 문구가 쓸 수 없는 폭.
    static let statusDotWidth: CGFloat = 7
    static let statusDotSpacing: CGFloat = 6
    /// 말줄임 전에 이 배율까지 줄여 본다(caption2 10pt → 7pt). 문구가 통째로 잘리는 것보다 낫다.
    static let minimumScaleFactor: CGFloat = 0.7
    /// 이 폭 안에 들어와야 하는, 실제로 쓰는 가장 긴 문구(무소속 안내 175.9pt · 장시간 미확인 마감 138.3pt).
    static let longestMessageWidth: CGFloat = 176

    /// 아이콘 버튼 N개일 때 문구에 남는 폭(pt).
    static func messageWidth(iconButtonCount: Int) -> CGFloat {
        let buttons = CGFloat(iconButtonCount) * iconButtonWidth
        // 간격 개수 = [상태뷰][Spacer][버튼…] 사이의 틈 = 버튼 수 + 1.
        let gaps = CGFloat(iconButtonCount + 1) * spacing
        return contentWidth - buttons - gaps - spacerMinWidth - statusDotWidth - statusDotSpacing
    }

    /// 축소(minimumScaleFactor)까지 감안해 말줄임 없이 담을 수 있는 문구 폭 상한(pt).
    static func fittingMessageWidth(iconButtonCount: Int) -> CGFloat {
        max(0, messageWidth(iconButtonCount: iconButtonCount) / minimumScaleFactor)
    }
}

/// 오른쪽 세로 레일의 찌르기 진입 버튼. **높이 0pt 로 리얼타임 고장을 표면화하는 유일한 자리다.**
/// (2026-09-10 자리 이동: 팀 카드 헤더 → 레일. 팀 헤더는 팀 맥락 줄이고 찌르기는 화면 이동이라,
///  화면 이동을 한곳에 모으는 개편에서 이 버튼도 함께 옮겨 왔다. **역할은 그대로다** — 아래 세 문단이
///  왜 하필 이 버튼이 그 역할을 지는지를 말한다. 옮긴 자리도 조건이 같다: 메인 화면이면 늘 그려지고,
///  아무 것도 안 눌러도 보이며, 팝오버 높이를 1pt 도 늘리지 않는다.)
///
/// 왜 잎 뷰인가: 판정이 `store.displayNow` 를 읽으므로, 이 계산을 레일 본체(또는 예전의 팀 카드 본체)에
/// 두면 그 서브트리가 매초 무효화된다(TeamWorkingCountChip 이 같은 이유로 잎 뷰다). 레일은 팝오버
/// **루트 바로 아래**라 여기서 새면 팝오버 전체가 매초 다시 그려진다 — v0.2.38 이 실제로 겪은 회귀이고
/// V0238MenuTests 가 그 불변식을 못 박는다. 잎으로 가두면 매초 다시 그리는 것은 이 버튼 한 칸뿐이다.
///
/// 왜 메뉴바가 아닌가: 메뉴바 타이틀은 MM:SS(근무 경과)를 담는 자리이고 이 앱에서 가장 많이 읽히는
/// 숫자다. 고장 하나를 알리려고 정상 기능을 가릴 수 없고, 아이콘으로 대신할 수도 없다 —
/// `exclamationmark.icloud.fill` 은 pendingSync 가 이미 쓰고 있어서 겹치면 **다른 두 고장이 같은
/// 얼굴**이 된다(구버전에 미지 열거값을 접어 오배달을 만든 것과 같은 종류의 사고다).
///
/// 왜 PokePanel 안이 아닌가: 그 패널은 팝오버를 열고 이 손가락 아이콘을 눌러야 나오는 하위 화면이라,
/// 거기에만 두면 topicDenied(REST 는 멀쩡하고 소켓만 죽은 상태)가 완전한 침묵이 된다.
private struct PokeEntryIconButton: View {
    @Bindable var store: WorkTimerStore

    var body: some View {
        let warns = PokeConnectionNotice.shouldWarn(state: store.realtimeState, now: store.displayNow)
        // 안 읽은 메시지(v0.3.30). 메시지를 여는 문이 이 칸 → 목록 행 말풍선이라, 점이 목록 행에만 있으면 팝오버를 열어도
        // 이 칸을 누르기 전에는 아무 말이 없다. 시계를 읽는 값이 아니지만 **여기(잎)에서 읽는다** — 레일 본체가 읽으면
        // 메시지가 올 때마다 레일 여섯 칸이 통째로 다시 그려진다(값이 바뀌는 칸은 이 하나뿐이다).
        // 12-01: 알림을 켠 그룹 대화방의 안 읽은 글도 센다 — 대화방 입구가 이 칸(콕 찌르기 목록 맨 위 묶음)으로 왔다.
        let unread = store.hasUnreadMessages || store.hasUnreadGroupChatRooms
        // 셋째 판 4-4-6 ④ — 집중 모드를 켜 둔 동안 왼쪽 위 작은 달 · 말풍선 '집중 모드 1단 · 15:40까지'(켜 두고 잊지 않게).
        let focus = store.focusRailMark(now: store.displayNow)
        CheckMenuRailButton(
            icon: "hand.point.right.fill",
            // 2026-09-17 사용자: "콕찌르기 버튼 이름을 콕 / 메시지로 — 메시지 기능 있다는 게 하나도 안 드러난다".
            // 이 칸이 대화로 들어가는 유일한 문이라 이름에 메시지를 싣는다(9pt 실측 39.3pt, 레일 폭 64 안).
            label: "콕 / 메시지",
            help: MessageUnreadRailHelp.text(warns: warns, hasUnreadMessages: unread, focus: focus),
            isActive: store.isPokePanelVisible,
            // 착색만 바꾼다 — 아이콘을 바꾸면 사용자가 이 버튼을 찾던 모양이 사라진다.
            // 열려 있으면서 끊긴 상태에서는 카드가 accent(열림), 글리프가 pending(끊김)으로 갈라 말한다.
            glyphTint: warns ? CheckTheme.pending : nil,
            showsDot: unread,
            topLeadingSymbol: focus?.symbol
        ) {
            store.togglePokePanel()
        }
    }
}

/// 레일 [콕 / 메시지] 칸의 툴팁 = 보이스오버 문구(v0.3.30 — 순수). 점은 색으로만 말하므로 **글자로도** 말한다
/// (이 저장소의 규약: 색·그림만으로 정보를 주지 않는다). 연결 경고가 이긴다 — 이 칸이 리얼타임 고장을 표면화하는 유일한 자리다.
enum MessageUnreadRailHelp {
    static let plain = "콕 찌르기 · 메시지"
    static let unreadMessages = "콕 찌르기 · 메시지 — 안 읽은 메시지가 있어요"

    /// 집중 모드를 켜 두었으면 말풍선은 '집중 모드 1단 · 15:40까지'만(셋째 판 4-4-6 ④). 연결 경고는 그래도 이긴다.
    static func text(warns: Bool, hasUnreadMessages: Bool, focus: FocusRailMark? = nil) -> String {
        if warns { return PokeConnectionNotice.iconHelp }
        if let focus { return FocusRailText.tooltip(focus) }
        return hasUnreadMessages ? unreadMessages : plain
    }
}

/// 푸터 동기화 상태. `PokeEntryIconButton` 과 같은 이유로 잎 뷰다(displayNow 를 읽는다).
private struct FooterSyncStatus: View {
    @Bindable var store: WorkTimerStore

    var body: some View {
        SyncStatusView(
            message: store.syncMessage,
            pokeDisconnected: PokeConnectionNotice.shouldWarn(state: store.realtimeState, now: store.displayNow),
            // 맥 셋째 판(인계 §4-3-1 9): 시간 위에 있던 '동기화 대기'가 이 줄로 왔다.
            pendingSync: store.snapshot.pendingSync
        )
    }
}

private struct FooterBar: View {
    @Bindable var store: WorkTimerStore
    /// 로그아웃 · 앱 끄기를 그 줄에서 한 번 묻는 상태(맥 셋째 판 §3 h4 — `CheckFooterConfirm.swift`).
    @State private var confirm: FooterConfirmState = .idle

    var body: some View {
        HStack(spacing: 8) {
            if confirm != .idle {
                FooterConfirmRow(
                    state: confirm,
                    isWorking: store.hasOwnRunningWork,
                    onCancel: { confirm = .idle },
                    onConfirm: confirmTapped,
                    // 다 못 보냈을 때만 서는 빨간 단추 — 예전 로그아웃(큐를 버림)을 그대로 탄다.
                    onDiscard: { confirm = .idle; store.signOutLeavingRummy() }
                )
            } else {
                footerIcons
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .panelStyle()
        // 묻는 줄은 5초 뒤 아이콘으로 되돌아간다(보내는 중 · 못 보냄은 사람이 고를 때까지).
        .task(id: confirm) {
            guard case .ask = confirm else { return }
            try? await Task.sleep(for: .seconds(5))
            if case .ask = confirm { confirm = .idle }
        }
    }

    private func confirmTapped() {
        guard case .ask(let kind) = confirm else { return }
        switch kind {
        case .quit:
            confirm = .idle
            NSApplication.shared.terminate(nil)
        case .signOut:
            confirm = .sending
            Task { @MainActor in
                let done = await store.signOutGracefully()
                confirm = done ? .idle : .failed
            }
        }
    }

    @ViewBuilder
    private var footerIcons: some View {
            FooterSyncStatus(store: store)
            Spacer(minLength: 6)
            // 버튼은 4개까지다(FooterWidthBudget). 하나 더 세우면 동기화 문구가 곧바로 말줄임된다 —
            // 새 버튼이 필요하면 푸터가 아니라 관련 카드(예: 내 근무 박스 캡션 행)로 보낸다.
            // 캐릭터 표시 on/off. **메뉴가 아니라 그냥 버튼**이다 — 여기에 Menu 를 씌워 '할 일' 스위치를
            // 숨겨 봤지만, 전원 버튼 메뉴와 똑같이 아무도 못 여는 자리였다(보조 화살표는 hover 전엔 보이지도
            // 않는다). 할 일 스위치는 설정 창(CheckSettingsView)이 가져갔고, 이 버튼은 아이콘 하나가
            // 현재 상태를 그대로 말하는 원래의 단순한 토글로 되돌린다.
            // 덤: Menu 는 ImageRenderer 가 그리지 못해(자리에 노란 경고 상자가 박힌다) 렌더 회귀 테스트의
            // 사각지대였다 — 푸터에 Menu 가 하나도 남지 않은 지금, 푸터 전체가 픽셀로 검증된다.
            IconButton(
                icon: store.isOverlayEnabled ? "person.fill" : "person.fill.xmark",
                help: store.isOverlayEnabled ? "캐릭터 표시 중 — 누르면 숨김" : "캐릭터 숨김 — 누르면 표시"
            ) {
                store.toggleOverlayEnabled()
            }
            IconButton(icon: "arrow.clockwise", help: "새로고침") {
                // `refreshTeamStatus()` 가 아니다 — 찌르기 끊김 안내가 가리키는 버튼이므로 실시간 링도 깨운다.
                store.refreshFromFooterButton()
            }
            IconButton(icon: "rectangle.portrait.and.arrow.right", help: "로그아웃") {
                // 맥 셋째 판(§3 h4): 늘 그 줄에서 한 번 묻고, 근무를 마치고 못 보낸 기록을 보낸 뒤 나간다(`signOutGracefully` —
                // 큐브 판 기권도 그 안에서 먼저).
                confirm = .ask(.signOut)
            }
            // 전원 버튼: **그냥 버튼이다.** v0.2.17 이 '로그인 시 자동 실행' 토글을 숨길 자리를 찾다가 이 자리를
            // Menu 로 바꿨는데, 딸려온 대가가 셋이었다:
            //  · 색 — Menu 의 label 에는 AppKit 이 자기 틴트를 입혀 `.foregroundStyle(CheckTheme.danger)` 가
            //    무시된다. 위험을 알리는 빨강이 화면에서 흰색으로 그려졌다("왜 하얀색이 됐냐" 실사용 신고).
            //  · 오작동 — primaryAction 이 종료라, 설정을 보려고 눌러 본 클릭이 확인 없이 앱을 껐다.
            //  · 발견 불가 — 토글은 꾹 누르거나 hover 때만 보이는 화살표를 열어야 나왔다(아무도 못 찾았다).
            // 자동 실행 토글은 설정 창(CheckSettingsView)으로 옮겼으므로 여기 남을 이유가 없다.
            // 시각 언어도 이 한 줄로 다시 IconButton(12pt semibold · 27pt 원형)에 수렴한다.
            IconButton(icon: "power", help: "앱 종료", tint: CheckTheme.danger) {
                // 맥 셋째 판(§3 h4): 근무 중이거나 판 중일 때만 그 줄에서 한 번 묻는다(전원 단추를 설정인 줄 알고 눌러 꺼진 신고).
                if store.quitNeedsConfirm {
                    confirm = .ask(.quit)
                } else {
                    NSApplication.shared.terminate(nil)
                }
            }
    }
}

// MARK: - Login panel

/// 로그인/가입을 오가는 뷰 로컬 UI 상태. store가 아니라 뷰에서만 관리한다.
enum AuthMode {
    case signIn
    case signUp
}

/// 로그인/가입 패널의 Enter-키 포커스 체이닝 대상 필드.
enum AuthFocusField: Hashable {
    case displayName
    case email
    case password
    // 비밀번호 재설정 화면 전용 필드. CredentialField.focus 의 타입이 이 열거형으로 고정돼 있어서
    // (FocusState<AuthFocusField?>.Binding) 재설정 화면도 같은 컴포넌트를 쓰려면 케이스를 여기 둬야 한다.
    case resetEmail
    case resetCode
    case resetNewPassword

    /// 이 필드에서 Enter를 눌렀을 때 옮겨 갈 다음 포커스 필드. nil이면 마지막 필드이므로 제출한다.
    /// 로그인 모드엔 별명 필드가 없으므로 로그인 모드의 displayName은 제출로 취급한다.
    func nextField(mode: AuthMode) -> AuthFocusField? {
        switch (mode, self) {
        case (.signUp, .displayName):
            return .email
        case (_, .email):
            return .password
        case (.signIn, .displayName), (_, .password):
            return nil
        // 재설정 화면은 로그인 폼과 다른 체인(코드 → 새 비밀번호 → 제출)을 쓰므로 여기 체인에 끼지 않는다.
        case (_, .resetEmail), (_, .resetCode), (_, .resetNewPassword):
            return nil
        }
    }
}

/// syncMessage 배너의 성격 분류. AuthStatusLine 색/아이콘과 모드 전환 시 오류 리셋 판정에 공유한다.
enum AuthMessageKind {
    case progress, info, success, error

    init(_ message: String) {
        switch message {
        case "로그인 중", "계정 생성 중":
            self = .progress
        case "확인 메일 필요", "이메일 확인 필요":
            self = .info
        // 비밀번호 재설정을 마치면 재설정 화면이 통째로 사라지므로, "바꿨다 · 이제 로그인하라"는 안내는
        // 로그인 화면의 상태줄로 넘어온다. 이 표에 없으면 default 로 떨어져 **성공을 빨간 경고로** 그린다 —
        // 스토어 상수를 그대로 참조해 문구가 바뀌어도 분류가 어긋나지 않게 못 박는다.
        case WorkTimerStore.passwordResetChangedSignInMessage:
            self = .success
        // 계정 삭제(v0.3.51)를 마치면 설정 화면이 사라지고 로그인 화면이 선다 — 그 결과도 상태줄로 넘어온다(같은 이유).
        case WorkTimerStore.accountDeletedMessage:
            self = .success
        default:
            self = .error
        }
    }
}

private struct LoginPanel: View {
    @Bindable var store: WorkTimerStore
    @State private var mode: AuthMode
    // 렌더 스냅샷 전용: 비밀번호 필드의 안내 캡션을 켠 채로 그린다. 앱에서는 항상 false.
    private let previewWarning: Bool
    @FocusState private var focus: AuthFocusField?
    // 렌더 스냅샷 전용(그룹 화면과 같은 스위치): 그룹 가입의 별명 칸을 글자 그림으로 그린다 — 미리 확인 줄과 칸의 별명을 함께 보이게.
    // 앱은 언제나 false. legacy 가입 화면은 이 값을 읽지 않는다.
    @Environment(\.groupPlainFieldPreview) private var groupPlainFieldPreview

    init(store: WorkTimerStore, initialMode: AuthMode = .signIn, previewWarning: Bool = false) {
        self.store = store
        _mode = State(initialValue: initialMode)
        self.previewWarning = previewWarning
    }

    // 가입(create 모드)에 성공하면 참여코드 공유 카드로 화면을 대체한다.
    private var showsCreatedCode: Bool {
        mode == .signUp && store.createdTeamCode != nil
    }

    var body: some View {
        // 재설정 화면은 로그인 폼을 **대체**한다(같이 띄우지 않는다) — 팝오버는 폭 340·높이 상한 700pt 예산이라
        // 두 폼을 동시에 세우면 푸터까지 밀려 잘린다. 되돌아오는 길은 재설정 패널 안의 "로그인으로 돌아가기"다.
        if store.passwordResetPhase != .idle {
            PasswordResetPanel(
                phase: store.passwordResetPhase,
                message: store.passwordResetMessage,
                sentToEmail: store.passwordResetEmail,
                resendSeconds: store.passwordResetResendSeconds,
                previewASCIIWarning: previewWarning,
                perform: dispatchReset
            )
        } else if store.signUpConfirmPhase != .idle {
            // 가입 확인 코드 화면 — 재설정의 코드 화면을 purpose 만 바꿔 빌린다(같은 부품·같은 배선·같은 문구 표).
            // 로그인 카드를 **대체**하는 이유도 재설정과 같다(팝오버 높이 예산). 지금 서버(가입 즉시 세션)에서는 이 분기가
            // 한 번도 참이 되지 않는다 — signUpConfirmPhase 는 signUp 이 nil 세션을 받았을 때만 idle 을 떠난다.
            PasswordResetPanel(
                purpose: .signUpConfirmation,
                phase: store.signUpConfirmPhase.otpPanelPhase,
                message: store.signUpConfirmMessage,
                sentToEmail: store.signUpConfirmEmail,
                resendSeconds: store.signUpConfirmResendSeconds,
                previewASCIIWarning: previewWarning,
                perform: dispatchSignUpConfirm
            )
        } else {
            loginCard
        }
    }

    // 가입 확인 화면의 버튼이 낸 동작을 스토어 호출로 옮기는 자리(dispatchReset 과 같은 이유로 여기 한 곳). 같은
    // PasswordResetAction 을 받지만 가는 곳이 다르다 — 화면은 어느 흐름인지 모른 채 값만 내보낸다.
    private func dispatchSignUpConfirm(_ action: PasswordResetAction) {
        switch action {
        case .requestCode:
            // 재전송 대상은 스토어가 기억하는 주소다(화면이 넘긴 값은 sentToEmail 과 같다 — 가입 확인엔 주소 칸이 없다).
            Task { await store.resendSignUpCode() }
        case .verifyCode(let code):
            Task { await store.verifySignUpCode(code: code) }
        case .submitNewPassword:
            // 가입 확인엔 비밀번호 화면이 없다(purpose 가 step 을 코드로 고정한다) — 올 수 없는 값이라 아무것도 하지 않는다.
            break
        case .cancel:
            // 계정은 이미 있다(미확인). 돌아갈 곳은 로그인이다 — 링크 글자("로그인으로 돌아가기")와 같은 뜻이고, 거기서 로그인을
            // 시도하면 "이메일 확인 필요" 출구가 다시 코드 화면으로 데려온다. 가입 폼으로 돌려보내면 [가입]을 또 눌러 메일을
            // 한 통 더 보내게 된다.
            store.cancelSignUpConfirmation()
            mode = .signIn
        }
    }

    // 재설정 화면 버튼이 낸 동작을 스토어 호출로 옮기는 유일한 자리. 화면은 어떤 스토어 API 를 부를지 모른 채
    // 값(PasswordResetAction)만 내보내므로, "무엇을 누르면 무엇이 나가는가"는 순수 값으로 단언할 수 있다.
    private func dispatchReset(_ action: PasswordResetAction) {
        switch action {
        case .requestCode(let email):
            Task { await store.requestPasswordResetCode(email: email) }
        case .verifyCode(let code):
            Task { await store.verifyPasswordResetCode(code: code) }
        case .submitNewPassword(let newPassword):
            Task { await store.submitNewPassword(newPassword) }
        case .cancel:
            store.cancelPasswordReset()
        }
    }

    /// 로그인 카드 + (처음 켜서 저절로 연 팝오버면) 맨 위 한 줄(맥 셋째 판 4-4-4 1번).
    @ViewBuilder
    private var loginCard: some View {
        VStack(spacing: 8) {
            if store.showsFirstRunMenuBarHint { FirstRunMenuBarHint() }
            loginCardBody
        }
    }

    @ViewBuilder
    private var loginCardBody: some View {
        VStack(spacing: 12) {
            if showsCreatedCode, let code = store.createdTeamCode {
                BrandHeader(subtitle: "팀 생성 완료")
                PanelDivider()
                CreatedTeamCodeCard(code: code) { store.dismissCreatedTeamCode() }
            } else if store.loginUsesSocialOnly {
                // 그룹 개편(§13-5 · AU-01 · AU-02): 서버가 소셜 가입을 연 판 — 새 가입은 구글 · 애플 단추만, 이메일은 기존 계정 로그인만.
                BrandHeader(subtitle: mode == .signUp ? GroupAccountCopy.socialSignUpLead : "근무 타이머")
                PanelDivider()
                if mode == .signUp {
                    GroupSignUpChecks(state: store.groupAccount)
                    SocialLoginButtons(store: store, signUp: true)
                    Text(GroupAccountCopy.emailOnlyForExisting)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                } else {
                    SocialLoginButtons(store: store, signUp: false)
                    Text(GroupAccountCopy.emailSignInDivider)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .frame(maxWidth: .infinity)
                    credentialFields
                    primaryButton
                        .disabled(!canSubmitPrimary)
                }
                AuthStatusLine(message: store.syncMessage)
                    .opacity(store.syncMessage == "로그인 필요" ? 0 : 1)
                    .accessibilityHidden(store.syncMessage == "로그인 필요")
                switchLink
                LoginSettingsQuitRow()
            } else {
                BrandHeader(subtitle: subtitle)
                PanelDivider()
                credentialFields
                primaryButton
                    // 가입 모드에서는 **소속 센터를 고르기 전까지** 막는다(store.canSubmitSignUp).
                    // 로그인 모드는 종전 그대로 키 유무(canSync)만 본다.
                    .disabled(!canSubmitPrimary)
                // 약관 동의 한 줄(v0.3.51 — 심사 지침 1.2 · 5.1.1(i)). **계정이 실제로 만들어지는 가입 폼에만** 선다(폰과 같은 자리 —
                // 가입 버튼 바로 아래). 두 낱말이 곧 링크다(`SignUpTermsNotice`).
                // 그룹 모드 이메일 가입은 이 한 줄 대신 약관 동의 체크 칸을 든다(`GroupSignUpChecks`).
                if mode == .signUp, !store.loginUsesGroupSignup {
                    SignUpTermsNotice()
                }
                // 상태 배너 슬롯은 항상 확보하고 메시지 유무는 opacity로만 토글한다 — 오류 배너 등장 시 창 튐 제거.
                AuthStatusLine(message: store.syncMessage)
                    .opacity(store.syncMessage == "로그인 필요" ? 0 : 1)
                    .accessibilityHidden(store.syncMessage == "로그인 필요")
                // 미확인 계정의 **출구**. "이미 가입된 이메일"(가입 재시도) · "이메일 확인 필요"(로그인 시도) · "확인 메일 필요"
                // (코드 화면을 닫고 온 사람)에만 단다 — 가입 도중 앱을 닫은 사람이 이 링크 없이는 그 계정을 영영 못 쓴다.
                // 판정은 스토어의 순수 함수다(문구가 곧 계약이라 뷰가 글자를 따로 들지 않는다).
                if WorkTimerStore.offersSignUpConfirmationExit(for: store.syncMessage) {
                    SignUpConfirmEntryLink(email: store.email) { email in
                        Task { await store.beginSignUpConfirmation(email: email) }
                    }
                }
                links
                // 옛 서버(소셜 로그인 없음) 화면은 d190aabe 그림 그대로 둔다(LegacyBaselineTests) — 설정 · 앱 끄기 줄은 새 화면에만.
            }
        }
        .padding(14)
        .panelStyle()
        .animation(.easeInOut(duration: 0.22), value: mode)
        .animation(.easeInOut(duration: 0.22), value: store.isCreateTeamMode)
        // 로그인 전 판 정보(소셜 · 그룹 가입 문)는 이 화면이 묻지 않는다 — `client_release('macos')` 는 막기 갈래의 5분 박자 한 곳이
        // 내고(합칠 때 `adoptPreLoginRelease` 로 넘긴다), 이 화면은 그 값만 읽는다. 같은 요청을 두 벌로 내지 않는다(검토 ui#2).
    }

    private var subtitle: String {
        switch mode {
        case .signIn:
            return "팀 근무 타이머"
        case .signUp:
            if store.loginUsesGroupSignup { return "계정을 만들어요" }
            return store.isCreateTeamMode ? "새 팀을 만들어요" : "팀 코드로 합류해요"
        }
    }

    // 별명(가입만) / 이메일 / 비밀번호 + 가입 모드의 팀 코드 또는 팀 만들기 폼.
    @ViewBuilder
    private var credentialFields: some View {
        VStack(spacing: 8) {
            if mode == .signUp {
                // 그룹 모드 이메일 가입은 별명 칸 바로 아래에 미리 확인 한 줄을 둔다(`check_display_name` — 쉬었다가 한 번).
                // legacy 가입 화면은 칸 하나 그대로다(줄 자리 없음 · 요청 없음 — 문은 스토어 `appliesDisplayNameCheck`).
                // ★ 줄만 넣고 뺀다 — 칸을 감싼 틀은 그대로 둬야 '함수 없음' 답이 온 순간 치던 칸의 포커스 · 조합이 끊기지 않는다.
                if store.loginUsesGroupSignup {
                    VStack(alignment: .leading, spacing: 4) {
                        if groupPlainFieldPreview {
                            GroupTextField(title: "별명", icon: "person.text.rectangle.fill", text: $store.displayName)
                        } else {
                            signUpNameField
                        }
                        if store.showsDisplayNameCheckSlot(.signUp) {
                            DisplayNameCheckLineView(line: store.groupAccount.signupNameCheck)
                        }
                    }
                } else {
                    signUpNameField
                }
            }
            CredentialField(
                title: "이메일",
                icon: "envelope.fill",
                text: $store.email,
                enforcesASCII: true,
                allowsSpace: false,
                focus: $focus,
                fieldIdentifier: .email,
                submitLabel: .next,
                onSubmit: { advance(from: .email) }
            )
            CredentialField(
                title: "비밀번호",
                icon: "lock.fill",
                text: $store.password,
                isSecure: true,
                enforcesASCII: true,
                warnsInitially: previewWarning,
                focus: $focus,
                fieldIdentifier: .password,
                submitLabel: .go,
                onSubmit: { advance(from: .password) }
            )
            // 비밀번호를 잊었을 때의 **유일한 출구**. 가입 폼엔 둘 이유가 없으므로 로그인 모드에만 붙인다.
            // 지금 입력해 둔 이메일을 그대로 들고 넘어간다 — 재설정 화면에서 다시 타이핑시키지 않는다.
            if mode == .signIn {
                PasswordResetEntryLink(email: store.email) { store.beginPasswordReset(email: $0) }
            }
            if mode == .signUp, store.loginUsesGroupSignup {
                // 그룹 개편(MV-03 · SF-09): 팀 코드 · 새 팀 · 센터 칸이 없다 — 초대 코드(선택) + 만 14세 · 약관 동의.
                GroupSignUpInviteField(state: store.groupAccount)
                GroupSignUpChecks(state: store.groupAccount)
            } else if mode == .signUp {
                // 자리는 **비밀번호 다음 · 팀 블록 바로 위**다(별명→이메일→비밀번호→센터→팀코드).
                // 별명 바로 뒤에 두면 Enter 로 별명→이메일→비밀번호를 훑는 키보드 체인 한가운데에
                // 키보드로 못 닿는 칸이 끼어든다(AuthFocusField 체인엔 센터가 없다) — 사용자는 타이핑을
                // 마친 뒤에야 위로 되돌아가야 한다. 여기면 마지막 필드에서 자연스럽게 눈이 내려온다.
                // docs/team-install.md 의 가입 순서도 이 순서로 적혀 있다.
                centerChoice
                if store.isCreateTeamMode {
                    // 팀 이름은 한글 허용(ASCII 강제 없음). 주간 목표는 스테퍼(1~168시간).
                    CredentialField(
                        title: "팀 이름",
                        icon: "person.3.fill",
                        text: $store.createTeamName
                    )
                    WeeklyGoalStepper(hours: $store.createTeamGoalHours)
                } else {
                    TeamCodeField(
                        code: $store.signupTeamCode,
                        preview: store.joinPreview,
                        message: store.joinPreviewMessage,
                        onDebouncedChange: { store.previewTeamCode() }
                    )
                }
            }
        }
    }

    /// 가입 별명 칸. 그룹 모드 이메일 가입이면 바뀔 때마다 스토어가 쉬었다가 별명을 미리 확인한다(legacy 는 문이 닫혀 아무것도 안 낸다).
    private var signUpNameField: some View {
        CredentialField(
            title: "별명",
            icon: "person.text.rectangle.fill",
            text: $store.displayName,
            focus: $focus,
            fieldIdentifier: .displayName,
            submitLabel: .next,
            onSubmit: { advance(from: .displayName) }
        )
        .onChange(of: store.displayName) { _, _ in
            guard mode == .signUp, store.loginUsesGroupSignup else { return }
            store.displayNameFieldDidChange(.signUp)
        }
    }

    /// 소속 센터 2칸(가입 모드 전용). **기본은 미선택이다** — 고르기 전에는 가입 버튼이 비활성이다.
    /// 여기에 기본값을 주면 부산센터 연수생이 아무것도 안 하고 서울로 잡히고, 본인은 자기가 고르지
    /// 않았다는 사실조차 모른 채 남의 센터 배지를 달게 된다(SPEC '가입 화면' 절).
    @ViewBuilder
    private var centerChoice: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                Image(systemName: "building.2.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(width: 16)
                Text("소속 센터")
                    .font(.subheadline)
                    .foregroundStyle(CheckTheme.secondaryText)
                Spacer(minLength: 8)
            }
            CenterChoiceCells(selection: store.signupCenter) { store.signupCenter = $0 }
        }
    }

    // 필드에서 Enter를 눌렀을 때: 다음 필드가 있으면 포커스를 옮기고, 없으면(마지막 필드) 제출한다.
    private func advance(from field: AuthFocusField) {
        if let next = field.nextField(mode: mode) {
            focus = next
        } else {
            submitPrimary()
        }
    }

    /// 지금 화면의 주 버튼을 **켜 둘** 수 있는가(활성/비활성 전용). 판정 자체는 **스토어에 있다**
    /// (canSubmitSignUp) — 버튼과 스토어 진입 가드가 서로 다른 규칙을 갖게 되는 순간 한 경로로 샌다.
    /// Enter 제출은 이 값을 보지 않는다(submitPrimary 주석 참고): 막는 일은 어차피 스토어 가드가 하고,
    /// 여기서 먼저 끊으면 **이유를 말할 기회**가 사라진다.
    private var canSubmitPrimary: Bool {
        switch mode {
        case .signIn: return store.canSync
        case .signUp: return store.loginUsesGroupSignup ? store.canSubmitGroupSignUp : store.canSubmitSignUp
        }
    }

    // Enter(제출) 시 로그인/가입 버튼과 동일하게 동작한다. 가입이 실제로 시작되는 조건은 그대로다 —
    // 막는 것은 **스토어의 가드**이고(signUp() 은 미달이면 Task 를 안 만들고 nil 을 돌려준다), 여기서
    // 미리 return 하지 않는다.
    //
    // ★ 예전엔 여기 `guard canSubmitPrimary else { return }` 가 있었다. 그러면 센터를 안 고른 사람이
    //   비밀번호 칸에서 Enter 를 칠 때 **아무 일도 안 일어난다** — 버튼은 회색이고 상태줄은 비어 있어서,
    //   왜 못 넘어가는지 알 방법이 화면에 하나도 없다(v0.3.13 검토 지적). 스토어 가드를 통과시키면
    //   같은 자리에 "소속 센터를 골라 주세요"가 뜬다(AuthStatusLine — 이 앱의 오류 표시 자리 그대로다).
    //   `canSubmitPrimary` 는 계속 **버튼 비활성**에 쓴다. 두 경로가 다른 건 '말해 주는가'뿐이다.
    private func submitPrimary() {
        // 키가 없으면 두 모드 모두 서버에 닿을 수 없고, 그건 사용자가 고칠 수 있는 문제가 아니다
        // (빌드에 anon key 가 안 들어간 상태 — 상태줄엔 이미 "로그인 필요"가 떠 있다).
        guard store.canSync else { return }
        switch mode {
        case .signIn:
            store.signIn()
        case .signUp:
            if store.loginUsesGroupSignup {
                FeedbackReplySend.commitThenSend(slot: .authForm) { store.signUpGroupMode() }
            } else {
                FeedbackReplySend.commitThenSend(slot: .authForm) { store.signUp() }
            }
        }
    }

    // 하나의 prominent 전체폭 버튼만 노출한다. 모드/서브모드에 따라 로그인/가입/팀 만들기로 바뀐다.
    //
    // ★ 가입 갈래는 **조합을 먼저 확정**하고 부른다(`FeedbackReplySend.commitThenSend` — 제보 답장 칸과 같은 문).
    //   팀 이름은 폼의 마지막 칸이라 이름을 치자마자 버튼을 누르는데, 그 순간 조합 중인 마지막 음절은 아직
    //   `store.createTeamName` 에 없다(사용자 신고 2026-09-14: "팀명 입력할때 마지막 글자 입력 반영 안되는 버그").
    //   로그인 갈래는 이메일·비밀번호가 ASCII 강제라 조합이 생기지 않는다.
    @ViewBuilder
    private var primaryButton: some View {
        switch mode {
        case .signIn:
            AuthButton(title: "로그인", icon: "person.crop.circle.badge.checkmark", prominent: true) {
                store.signIn()
            }
        case .signUp:
            if store.loginUsesGroupSignup {
                AuthButton(title: "가입", icon: "person.badge.plus", prominent: true) {
                    FeedbackReplySend.commitThenSend(slot: .authForm) { store.signUpGroupMode() }
                }
            } else if store.isCreateTeamMode {
                AuthButton(title: "팀 만들고 시작하기", icon: "flag.fill", prominent: true) {
                    FeedbackReplySend.commitThenSend(slot: .authForm) { store.signUp() }
                }
            } else {
                AuthButton(title: "가입", icon: "person.badge.plus", prominent: true) {
                    FeedbackReplySend.commitThenSend(slot: .authForm) { store.signUp() }
                }
            }
        }
    }

    // 가입 모드엔 두 개의 링크: (1) 코드↔팀 만들기 전환, (2) 로그인 복귀. 로그인 모드엔 가입 전환 하나.
    @ViewBuilder
    private var links: some View {
        VStack(spacing: 8) {
            if mode == .signUp, !store.loginUsesGroupSignup {
                AuthLinkButton(
                    prompt: store.isCreateTeamMode ? "" : "팀 코드가 없나요?",
                    action: store.isCreateTeamMode ? "코드로 참여하기" : "새 팀 만들기"
                ) {
                    toggleCreateTeamMode()
                }
            }
            switchLink
        }
    }

    @ViewBuilder
    private var switchLink: some View {
        switch mode {
        case .signIn:
            AuthLinkButton(prompt: "계정이 없나요?", action: "가입하기") {
                switchMode(to: .signUp)
            }
        case .signUp:
            AuthLinkButton(prompt: "이미 계정이 있나요?", action: "로그인") {
                switchMode(to: .signIn)
            }
        }
    }

    // 코드 입력 ↔ 팀 만들기 폼 전환. 이전 코드 미리보기 잔상을 지워 혼동을 막는다.
    private func toggleCreateTeamMode() {
        store.isCreateTeamMode.toggle()
        store.joinPreview = nil
        store.joinPreviewMessage = ""
    }

    // 입력값은 유지하되, 이전 모드의 오류 배너가 새 모드에서 혼동을 주지 않도록 리셋한다.
    private func switchMode(to newMode: AuthMode) {
        if AuthMessageKind(store.syncMessage) == .error {
            store.syncMessage = "로그인 필요"
        }
        mode = newMode
        // 가입은 항상 코드 입력으로 시작한다(팀 만들기는 하단 링크로 전환).
        if newMode == .signUp {
            store.isCreateTeamMode = false
        }
    }
}

// MARK: - 가입 약관 동의 한 줄 (v0.3.51)

/// "가입하면 이용약관과 개인정보 처리방침에 동의하게 돼요" — **두 낱말이 곧 링크다**(누르면 기본 브라우저가 GitHub Pages 문서를 연다).
/// 체크박스가 아니라 버튼 아래 한 줄인 이유는 폰과 같다(`MobileSignUpText.termsAgreement` — 가입 버튼을 누르는 것이 곧 동의라고
/// 적는 방식). 약관에는 괴롭힘·혐오·음란물 무관용과 계정 정지가 적혀 있다(심사 지침 1.2 의 사용자 생성 콘텐츠 요건).
enum SignUpTermsText {
    static let agreement = "가입하면 이용약관과 개인정보 처리방침에 동의하게 돼요"
    static let termsLink = "이용약관"
    static let privacyLink = "개인정보 처리방침"

    /// 위 한 줄에 두 링크를 심은 것(화면이 그대로 그린다 — 순수 값이라 테스트가 링크 둘을 값으로 잰다).
    static var attributed: AttributedString {
        var text = AttributedString(agreement)
        if let range = text.range(of: termsLink) {
            text[range].link = CheckAppLinks.termsOfService
            text[range].underlineStyle = .single
        }
        if let range = text.range(of: privacyLink) {
            text[range].link = CheckAppLinks.privacyPolicy
            text[range].underlineStyle = .single
        }
        return text
    }
}

struct SignUpTermsNotice: View {
    var body: some View {
        Text(SignUpTermsText.attributed)
            .font(.caption2)
            .foregroundStyle(CheckTheme.secondaryText)
            .tint(CheckTheme.accent)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Password reset (OTP) panel

/// 재설정 화면의 버튼이 "눌리면 무슨 일이 나는가". 오프스크린 렌더에서는 버튼을 실제로 누를 수 없으므로
/// (합성 NSEvent·accessibilityPerformPress 둘 다 이 코드베이스에서 안 먹는 게 실측됐다) 배선을 값으로 뺐다.
/// 화면은 이 값을 만들어 내보내기만 하고, 스토어 호출은 LoginPanel.dispatchReset 한 곳에서만 한다.
enum PasswordResetAction: Equatable {
    case requestCode(email: String)
    /// 코드만 보내 **검증까지만** 한다. 비밀번호를 같이 싣지 않는 게 핵심이다 — 코드가 틀렸을 때
    /// 애써 정한 비밀번호까지 함께 튕겨 나오면 사용자는 무엇이 틀렸는지 알 수 없다.
    case verifyCode(code: String)
    /// 검증이 끝난 뒤 새 비밀번호만 보낸다(코드는 이미 소모됐다).
    case submitNewPassword(newPassword: String)
    case cancel
}

/// PasswordResetPanel 이 어느 흐름을 그리는가. 가입 확인은 재설정의 **코드 화면 하나**만 빌린다 — 이메일은 가입 폼이 이미
/// 받았고 새 비밀번호는 없다. 부품·배선·문구 표를 한 벌로 두려고 화면을 새로 만들지 않고 purpose 로 가른다.
enum OTPPanelPurpose: Equatable {
    case passwordReset
    case signUpConfirmation
}

extension SignUpConfirmPhase {
    /// 가입 확인 단계 → 빌려 쓰는 재설정 화면의 단계. 재전송은 sending 으로 접는다(진행 문구 "코드 보내는 중"·버튼 잠금이 같다).
    /// 화면이 이메일 단계로 물러나지 않는 것은 모델이 purpose 로 보장한다(PasswordResetFormModel.step).
    var otpPanelPhase: PasswordResetPhase {
        switch self {
        case .idle: return .idle
        case .enterCode: return .enterCode
        case .verifying: return .verifying
        case .resending: return .sending
        }
    }
}

/// 재설정 화면이 지금 어느 칸에 서 있는가. 단계(phase)는 7가지지만 **화면은 3개**다 —
/// 왕복 중(sending/verifying/submitting)은 직전 입력 화면을 그대로 유지해야 하기 때문에
/// phase 를 그대로 분기 조건으로 쓰면 화면이 깜빡이며 사라진다.
enum PasswordResetStep: Equatable {
    case email
    case code
    case newPassword

    /// 이 화면에 들어왔을 때 커서가 놓일 자리. 화면이 바뀌었는데 포커스가 그대로면 사용자는
    /// 클릭부터 해야 한다 — 그래서 "어디로 옮기는가"를 순수 값으로 못 박아 두고 테스트가 단언한다.
    var focusField: AuthFocusField {
        switch self {
        case .email: return .resetEmail
        case .code: return .resetCode
        case .newPassword: return .resetNewPassword
        }
    }
}

/// 재설정 안내 문구의 성격. 로그인 폼의 AuthMessageKind 와 판정 근거가 다르다 — 저쪽은 문구 전체
/// 일치표를 쓰고, 이쪽은 단계(진행 중인가)를 먼저 보고 그다음에 **안내 상수 목록**으로 info 를 가린다.
enum PasswordResetNoticeKind: Equatable {
    case progress, info, error
}

/// 재설정 화면의 "지금 무엇을 보여 주고 무엇을 누를 수 있는가"를 뷰 밖에서 계산하는 순수 값.
/// 쿨다운·검증·문구 결정이 전부 여기 있으므로 단위 테스트가 화면을 그리지 않고도 직접 단언한다.
struct PasswordResetFormModel: Equatable {
    let phase: PasswordResetPhase
    let email: String
    let code: String
    let newPassword: String
    let resendSeconds: Int
    let message: String?
    /// 어느 흐름의 화면인가. 기본은 재설정이라 기존 호출부·테스트가 그대로다(마지막 자리 — 멤버와이즈 init 인자 순서를 지킨다).
    var purpose: OTPPanelPurpose = .passwordReset

    /// 메일로 오는 OTP 자릿수. Supabase 기본값이 6자리다.
    static let codeLength = 6
    /// Supabase 계정 비밀번호 최소 길이(그보다 짧으면 서버가 422 로 거절한다 — 왕복 전에 여기서 막는다).
    static let minimumPasswordLength = 6

    /// 지금 서 있는 화면. 왕복 중인 단계는 **직전 입력 화면에 머무른다**(sending→이메일, verifying→코드,
    /// submitting→새 비밀번호). 그래야 진행 문구가 뜨는 동안 방금 친 값이 눈앞에 남는다.
    var step: PasswordResetStep {
        // 가입 확인은 화면이 코드 하나뿐이다. 재전송 왕복(sending)도 코드 화면에 머문다 — 재설정처럼 이메일 화면으로
        // 물러나면 가입 확인엔 그 화면이 없어 방금 친 코드가 사라진다.
        if purpose == .signUpConfirmation { return .code }
        switch phase {
        case .enterCode, .verifying:
            return .code
        case .enterNewPassword, .submitting:
            return .newPassword
        case .idle, .enterEmail, .sending:
            return .email
        }
    }

    /// 네트워크 왕복 중인가. 이때는 모든 버튼을 잠그고 진행 문구를 띄운다.
    var isBusy: Bool { phase == .sending || phase == .verifying || phase == .submitting }

    var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    var primaryTitle: String {
        switch step {
        case .email: return "코드 받기"
        case .code: return "코드 확인"
        case .newPassword: return "비밀번호 바꾸기"
        }
    }

    var primaryIcon: String {
        switch step {
        case .email: return "envelope.badge.fill"
        case .code: return "checkmark.shield.fill"
        case .newPassword: return "lock.rotation"
        }
    }

    /// 기본 버튼을 눌렀을 때 나갈 동작. 화면마다 정확히 **그 화면에서 친 값 하나만** 실어 보낸다.
    var primaryAction: PasswordResetAction {
        switch step {
        case .email: return .requestCode(email: trimmedEmail)
        case .code: return .verifyCode(code: code)
        case .newPassword: return .submitNewPassword(newPassword: newPassword)
        }
    }

    /// 왕복 중이면 잠그고, 그 밖에는 서버에 보낼 값이 갖춰졌을 때만 연다(빈 요청으로 레이트리밋을 태우지 않는다).
    var isPrimaryEnabled: Bool {
        guard !isBusy else { return false }
        switch step {
        case .email: return Self.looksLikeEmail(trimmedEmail)
        case .code: return code.count == Self.codeLength
        case .newPassword: return newPassword.count >= Self.minimumPasswordLength
        }
    }

    /// 코드 화면에 **늘 붙는 고정 안내 줄**(가입 확인 전용). 안내 슬롯(noticeText)과 달리 문구가 바뀌어도 사라지지 않는다 —
    /// "이미 인증을 마친 계정이면 메일이 오지 않는다"는 사실은 재전송 결과와 상관없이 늘 참이고, 그걸 재전송 안내에만
    /// 실어 두면 [다시 받기]를 누른 사람만 보게 된다(정작 알아야 할 사람은 오지 않는 메일을 기다리는 사람이다).
    /// 재설정에는 이 개념이 없으므로 nil 이다.
    /// (@MainActor 인 이유: 문구가 @MainActor 타입(WorkTimerStore)의 상수라 nonisolated 문맥에서는 못 읽는다.
    /// 읽는 쪽은 전부 MainActor 다 — SwiftUI 뷰 본문과 테스트.)
    @MainActor
    var codeScreenHelpText: String? {
        guard purpose == .signUpConfirmation, step == .code else { return nil }
        return WorkTimerStore.signUpConfirmHelpMessage
    }

    /// 재발송은 **코드 화면에만** 있다. 3단계에서는 코드가 이미 소모돼 다시 받아 봐야 쓸 곳이 없고,
    /// 새로 받은 코드로 검증 상태를 갈아엎으면 지금 화면이 근거를 잃는다.
    var showsResend: Bool { step == .code }
    /// 재발송은 쿨다운이 끝나야 열린다 — 남은 초를 버튼 글자에 그대로 적어 "왜 안 눌리는지"를 보이게 한다.
    var isResendEnabled: Bool { !isBusy && resendSeconds <= 0 }
    var resendTitle: String { resendSeconds > 0 ? "다시 받기 (\(resendSeconds)초)" : "다시 받기" }

    /// 헤더 부제. 3단계는 "재설정" 이 아니라 **이미 통과했다**는 사실을 먼저 알린다 —
    /// 코드 화면과 같은 부제를 달아 두면 "왜 또 입력하지?"로 읽힌다.
    var headerSubtitle: String {
        // 가입 확인은 "재설정"이 아니다 — 같은 부제를 달면 방금 가입한 사람이 비밀번호를 잃은 줄 안다.
        if purpose == .signUpConfirmation { return "이메일 인증" }
        switch step {
        case .email, .code: return "비밀번호 재설정"
        case .newPassword: return "코드 확인 완료"
        }
    }

    /// 안내/오류 슬롯에 쓸 문구. 스토어 문구가 우선이고, 없을 때만 진행 상태를 대신 적는다
    /// (sending/submitting 인데 문구가 비면 화면이 멈춘 것처럼 보인다).
    var noticeText: String? {
        if let message, !message.isEmpty { return message }
        switch phase {
        case .sending: return "코드 보내는 중"
        case .verifying: return "코드 확인 중"
        case .submitting: return "비밀번호 바꾸는 중"
        default: return nil
        }
    }

    var noticeKind: PasswordResetNoticeKind {
        if isBusy { return .progress }
        guard let text = noticeText else { return .info }
        return Self.isInformational(text) ? .info : .error
    }

    /// 스토어는 안내와 오류를 문자열 하나로만 준다(구분 플래그가 계약에 없다). 낱말로 실패를 **추정**하지
    /// 않고, 실패가 **아닌** 문구를 스토어 상수로 열거해 그 밖을 전부 오류로 본다.
    ///
    /// 방향이 중요하다: 낱말 추정("실패", "만료"…)은 새 거절 문구가 생길 때마다 조용히 회색 안내로 새 나갔다
    /// — 실제로 "비밀번호 조건 확인 · 6자 이상…" 이 봉투 아이콘 달린 안내로 그려졌다. 반대로 짜 두면
    /// 빠뜨렸을 때 안내가 빨갛게 나올 뿐이라, 사용자가 다음 행동을 놓치는 쪽으로는 틀리지 않는다.
    /// (저장 프로퍼티가 아니라 함수인 이유: 스토어 상수는 @MainActor 타입의 멤버라 nonisolated 한
    /// static 기본값 식에서 못 읽는다 — 함수 본문에서 읽는 건 된다.)
    static func isInformational(_ text: String) -> Bool {
        switch text {
        case WorkTimerStore.passwordResetSentMessage,
             WorkTimerStore.passwordResetAlreadySentMessage,
             WorkTimerStore.passwordResetCooldownMessage,
             // 가입 확인의 발송 안내 둘도 안내다 — 빠지면 "코드를 보냈어요"가 빨간 경고로 그려진다.
             WorkTimerStore.signUpConfirmSentMessage,
             WorkTimerStore.signUpConfirmResentMessage:
            return true
        default:
            return false
        }
    }

    /// 서버에 던지기 전 최소 형태 검사. 엄밀한 RFC 검증이 아니라 "@ 앞뒤가 비지 않았는가"만 본다 —
    /// 진짜 판정은 서버가 하고, 여기선 확실한 오타로 레이트리밋을 태우는 것만 막는다.
    static func looksLikeEmail(_ text: String) -> Bool {
        let parts = text.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".")
    }
}

/// 처음 켜서 저절로 연 팝오버 맨 위 한 줄(맥 셋째 판 4-4-4 1번) — 메뉴 막대를 가리키는 ↑ 와 글 한 줄.
struct FirstRunMenuBarHint: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.up")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(CheckTheme.accent)
            Text(FirstRunPopover.menuBarHint)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}

/// 로그인 카드 바닥 오른쪽 작은 글자 단추 '설정 · 앱 끄기'(맥 셋째 판 4-4-4 2번) — 로그인 전엔 팝오버 바닥 줄이 없어 끌 곳 · 설정을 열 곳이
/// 없었다. 모양은 확인 덮개 · 막기 화면의 [앱 끄기]와 같다(오른쪽 아래 caption2 · 회색).
struct LoginSettingsQuitRow: View {
    static let settings = "설정"
    var onSettings: () -> Void = { CheckSettingsWindowController.shared.show() }
    var onQuit: () -> Void = { AppTerminationRequest.terminate() }

    var body: some View {
        HStack(spacing: 6) {
            Spacer(minLength: 0)
            Button(Self.settings, action: onSettings)
                .buttonStyle(.plain)
            Text("·")
            Button(UpdateRequiredText.quit, action: onQuit)
                .buttonStyle(.plain)
        }
        .font(.caption2)
        .foregroundStyle(CheckTheme.secondaryText)
    }
}

/// 로그인 폼의 "비밀번호를 잊으셨나요?" 진입점. 이 컨트롤의 존재 이유는 **지금 입력돼 있는 이메일을
/// 그대로 넘기는 것**이다(재설정 화면에서 다시 타이핑시키지 않는다). 그 전달을 press() 순수 함수로 빼
/// 버튼을 누르지 않고도 단언할 수 있게 했다 — 오프스크린에서 버튼 action 은 증명 불가다.
struct PasswordResetEntryLink: View {
    static let title = "비밀번호를 잊으셨나요?"

    let email: String
    let begin: (String) -> Void

    @State private var hovering = false

    /// 앞뒤 공백은 떼고 넘긴다 — 메일 앱에서 주소를 복사하면 공백이 붙어 오는 일이 흔하다.
    static func emailToCarry(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 눌린 그 순간의 동작. 버튼 action 은 오프스크린 렌더에서 증명할 수 없으므로, 누르면 벌어지는 일을
    /// 이렇게 순수 함수 하나로 빼 두는 것이 이 저장소의 관례다(예전 선례 `TodoToggleControl.press` 는
    /// 그 컨트롤이 설정 창으로 이사하며 사라졌고, 관례만 남았다).
    func press() {
        begin(Self.emailToCarry(email))
    }

    var body: some View {
        Button(action: press) {
            // AuthLinkButton 과 같은 글자 톤(caption·accent·hover 밑줄)을 쓰되, 필드 바로 아래 달리는
            // 보조 링크라 오른쪽 정렬로 둔다 — 가운데 정렬은 아래쪽 "가입하기" 링크와 한 덩어리로 보인다.
            Text(Self.title)
                .font(.caption.weight(.medium))
                .foregroundStyle(CheckTheme.accent)
                .underline(hovering)
                .brightness(hovering ? 0.12 : 0)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// 로그인 카드의 "가입을 마치지 못했나요? 인증 코드 다시 받기" 출구. 미확인 계정이 코드 화면으로 돌아오는 **유일한 길**이다
/// (가입 도중 앱을 닫은 사람 · 가입을 다시 눌러 "이미 가입된 이메일"을 본 사람 · 로그인해서 "이메일 확인 필요"를 본 사람).
/// PasswordResetEntryLink 와 같은 골격 — 지금 입력돼 있는 이메일을 그대로 넘기고, press() 를 순수 함수로 빼 값으로 단언한다.
struct SignUpConfirmEntryLink: View {
    static let prompt = "가입을 마치지 못했나요?"
    static let title = "인증 코드 다시 받기"

    let email: String
    let begin: (String) -> Void

    /// 눌린 그 순간의 동작(오프스크린에서 버튼 action 은 증명 불가 — PasswordResetEntryLink.press 와 같은 관례).
    func press() {
        begin(PasswordResetEntryLink.emailToCarry(email))
    }

    var body: some View {
        // 상태줄 바로 아래 한 줄 링크. 아래 "가입하기/로그인" 전환 링크와 같은 부품이라 톤이 같다.
        AuthLinkButton(prompt: Self.prompt, action: Self.title, perform: press)
    }
}

/// 재설정 화면의 안내/오류 한 줄. AuthStatusLine 과 같은 형태(아이콘 + 문구 + 톤 배경)지만 성격을
/// 문구 매칭이 아니라 바깥에서 받은 kind 로 정한다 — 재설정 문구는 AuthMessageKind 표에 없어 전부 빨강이 된다.
private struct PasswordResetNoticeLine: View {
    let text: String
    let kind: PasswordResetNoticeKind

    private var tint: Color {
        switch kind {
        case .progress: return CheckTheme.accent
        case .info: return CheckTheme.pending
        case .error: return CheckTheme.danger
        }
    }

    private var icon: String {
        switch kind {
        case .progress: return "arrow.triangle.2.circlepath"
        case .info: return "envelope.badge.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.caption.weight(.medium))
                // 서버 오류 문구는 한 줄을 넘길 수 있다. 로그인 배너와 달리 2줄까지 풀어 준다 —
                // "코드가 만료됐어요. 다시 받아 주세요" 를 …으로 잘라 버리면 다음 행동을 알 수 없다.
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(tint.opacity(0.12))
        )
    }
}

/// 비밀번호 재설정(OTP) 화면. 브라우저를 열지 않고 앱 안에서 끝낸다 —
/// 1단계: 이메일 → [코드 받기], 2단계: 6자리 코드 → [코드 확인], 3단계: 새 비밀번호 → [비밀번호 바꾸기].
///
/// 코드와 새 비밀번호를 **한 화면에 같이 두지 않는다**: 한 번에 제출하면 서버가 둘 중 무엇을 거절했는지
/// 화면이 구분할 수 없어(코드 만료? 비밀번호 규칙?) 사용자가 애먼 값을 고치게 된다. 검증을 먼저 끝내면
/// 3단계에서 나오는 실패는 반드시 비밀번호 문제다.
///
/// 스토어를 통째로 받지 않고 **값 + 클로저**로만 받는다(PokePanel/LeaderboardPanel 선례) —
/// 렌더 테스트가 어떤 단계든 스토어 없이 그대로 그릴 수 있어야 하기 때문이다.
struct PasswordResetPanel: View {
    /// 재설정인가 가입 확인인가(기본 재설정). 가입 확인은 코드 화면 하나만 쓰고 부제가 다르다 — 그 차이는 전부 모델 안이다.
    let purpose: OTPPanelPurpose
    let phase: PasswordResetPhase
    let message: String?
    /// 스토어가 기억하는 "코드를 보낸 주소". 2단계 안내와 재발송 대상에 쓴다.
    let sentToEmail: String
    /// >0 이면 재발송 잠금 + 남은 초 표시.
    let resendSeconds: Int
    /// 렌더 스냅샷 전용: ASCII 안내 캡션이 떠 있는 상태를 재현한다. 앱에서는 항상 false.
    var previewASCIIWarning: Bool = false
    let perform: (PasswordResetAction) -> Void

    // 코드·새 비밀번호는 스토어에 남기지 않는다(계약도 인자로만 받는다) — 화면을 벗어나면 사라지는 게 맞다.
    @State private var email: String
    @State private var code = ""
    @State private var newPassword = ""
    @FocusState private var focus: AuthFocusField?

    init(
        purpose: OTPPanelPurpose = .passwordReset,
        phase: PasswordResetPhase,
        message: String?,
        sentToEmail: String,
        resendSeconds: Int,
        previewASCIIWarning: Bool = false,
        perform: @escaping (PasswordResetAction) -> Void
    ) {
        self.purpose = purpose
        self.phase = phase
        self.message = message
        self.sentToEmail = sentToEmail
        self.resendSeconds = resendSeconds
        self.previewASCIIWarning = previewASCIIWarning
        self.perform = perform
        // 로그인 폼에서 들고 온 이메일을 그대로 채워 둔다 — 진입점이 beginPasswordReset(email:) 로 넘긴 값이다.
        _email = State(initialValue: sentToEmail)
    }

    private var model: PasswordResetFormModel {
        PasswordResetFormModel(
            phase: phase,
            email: email,
            code: code,
            newPassword: newPassword,
            resendSeconds: resendSeconds,
            message: message,
            purpose: purpose
        )
    }

    var body: some View {
        VStack(spacing: 12) {
            BrandHeader(subtitle: model.headerSubtitle)
            PanelDivider()
            fields
            AuthButton(title: model.primaryTitle, icon: model.primaryIcon, prominent: true) {
                perform(model.primaryAction)
            }
            .disabled(!model.isPrimaryEnabled)
            .opacity(model.isPrimaryEnabled ? 1 : 0.5)
            // 안내 슬롯은 항상 자리를 잡고 문구 유무는 opacity 로만 토글한다(로그인 폼과 같은 관용구) — 창 튐 제거.
            PasswordResetNoticeLine(text: model.noticeText ?? " ", kind: model.noticeKind)
                .opacity(model.noticeText == nil ? 0 : 1)
                .accessibilityHidden(model.noticeText == nil)
            links
        }
        .padding(14)
        .panelStyle()
        .animation(.easeInOut(duration: 0.22), value: model.step)
        // 화면에 처음 들어올 때와 단계가 넘어갈 때, 커서를 그 화면의 입력칸으로 옮긴다.
        // 이게 없으면 코드 확인 직후 3단계가 떠도 커서가 사라진 코드 필드에 남아, 사용자가 클릭부터 해야 한다.
        .onAppear { focus = model.step.focusField }
        .onChange(of: model.step) { _, step in
            focus = step.focusField
        }
    }

    @ViewBuilder
    private var fields: some View {
        VStack(spacing: 8) {
            switch model.step {
            case .email:
                Text("가입할 때 쓴 이메일로 6자리 코드를 보내 드려요.")
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CredentialField(
                    title: "이메일",
                    icon: "envelope.fill",
                    text: $email,
                    enforcesASCII: true,
                    allowsSpace: false,
                    warnsInitially: previewASCIIWarning,
                    focus: $focus,
                    fieldIdentifier: .resetEmail,
                    submitLabel: .go,
                    onSubmit: { submitIfReady() }
                )
            case .code:
                // 어디로 보냈는지 먼저 알린다 — 주소를 잘못 적었을 때 사용자가 스스로 알아챌 유일한 단서다.
                //
                // 주소를 문장 **안에** 끼워 넣지 않는다("…com 로/으로"). 조사는 앞 글자의 종성으로 갈리는데
                // 이메일 도메인 끝은 매번 다르고(com·net → 으로, co·io·me → 로) 영문 철자의 한국어 발음
                // 종성까지 판정하는 코드는 이 화면에 과하다. 안내 문장과 주소를 줄로 갈라 조사를 없앤다.
                VStack(alignment: .leading, spacing: 3) {
                    Text("이 주소로 코드를 보냈어요")
                        .font(.caption)
                        .foregroundStyle(CheckTheme.secondaryText)
                    // 긴 주소는 가운데를 줄인다 — 뒤를 자르면 도메인이 사라져 "어느 주소인지" 확인이 안 된다.
                    Text(sentToEmail)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // 코드는 숫자 6자리다. 한글 입력원에서 치면 조합 문자가 섞여 들어가므로 ASCII 강제가 필수다
                // (enforcesASCII 는 포커스 시 영문 입력원 전환 + 비-ASCII 필터를 함께 건다).
                CredentialField(
                    title: "인증 코드 6자리",
                    icon: "number",
                    text: $code,
                    enforcesASCII: true,
                    allowsSpace: false,
                    warnsInitially: previewASCIIWarning,
                    focus: $focus,
                    fieldIdentifier: .resetCode,
                    submitLabel: .go,
                    onSubmit: { submitIfReady() }
                )
                // 고정 안내 줄(가입 확인 전용). 안내 슬롯과 달리 늘 떠 있다 — 근거는 모델의 codeScreenHelpText 주석.
                if let help = model.codeScreenHelpText {
                    Text(help)
                        .font(.caption)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .newPassword:
                verifiedBanner
                // 새 비밀번호만 남는다. 코드 필드는 여기 없다 — 이미 소모된 코드를 다시 보여 주면
                // "또 쳐야 하나?"로 읽히고, 실제로 다시 보내 봐야 서버가 무조건 거절한다.
                CredentialField(
                    title: "새 비밀번호",
                    icon: "lock.rotation",
                    text: $newPassword,
                    isSecure: true,
                    enforcesASCII: true,
                    allowsSpace: true,
                    warnsInitially: previewASCIIWarning,
                    focus: $focus,
                    fieldIdentifier: .resetNewPassword,
                    submitLabel: .go,
                    onSubmit: { submitIfReady() }
                )
            }
        }
    }

    /// 3단계 머리글. 화면이 또 바뀐 이유를 **먼저** 설명한다 — 초록 체크 + "코드 확인됐어요" 로
    /// 방금 한 일이 성공했음을 못 박고, 그다음에 남은 할 일 하나를 알린다.
    private var verifiedBanner: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CheckTheme.working)
                Text("코드 확인됐어요")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.working)
                Spacer(minLength: 0)
            }
            Text("새 비밀번호를 정해주세요 · 영문/숫자 6자 이상")
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var links: some View {
        VStack(spacing: 8) {
            if model.showsResend {
                // 재발송 대상은 사용자가 지금 보는 필드가 아니라 **실제로 보낸 주소**다 — 2단계에서 주소를
                // 바꾸고 싶으면 취소하고 1단계로 돌아가야 한다(엉뚱한 주소로 조용히 재발송되는 걸 막는다).
                AuthLinkButton(prompt: "코드가 안 왔나요?", action: model.resendTitle) {
                    perform(.requestCode(email: sentToEmail))
                }
                .disabled(!model.isResendEnabled)
                .opacity(model.isResendEnabled ? 1 : 0.45)
            }
            // 어느 단계에서든 로그인으로 돌아가는 길은 항상 보여야 한다(재설정 화면이 로그인 폼을 대체하므로
            // 이 링크가 없으면 앱을 껐다 켜는 것 말고는 빠져나갈 방법이 없다).
            AuthLinkButton(prompt: "", action: "로그인으로 돌아가기") {
                perform(.cancel)
            }
        }
    }

    // Enter 제출은 버튼과 같은 게이트를 통과해야 한다 — 비활성 조건을 우회하는 뒷문을 만들지 않는다.
    private func submitIfReady() {
        guard model.isPrimaryEnabled else { return }
        perform(model.primaryAction)
    }
}

// MARK: - Teamless panel (signed in, no team)

/// 로그인은 됐지만 소속 팀이 없을 때(무소속) 메인 대신 보여 주는 간단 패널.
/// 코드로 참여(참여하기) ↔ 새 팀 만들기 폼을 오간다. 코드 미리보기 UX는 가입 화면과 동일하다.
private struct TeamlessPanel: View {
    @Bindable var store: WorkTimerStore

    var body: some View {
        VStack(spacing: 12) {
            if let code = store.createdTeamCode {
                // 팀을 막 만든 직후 — 참여코드 공유 카드로 대체한다.
                BrandHeader(subtitle: "팀 생성 완료")
                PanelDivider()
                CreatedTeamCodeCard(code: code) { store.dismissCreatedTeamCode() }
            } else {
                BrandHeader(subtitle: store.isCreateTeamMode ? "새 팀을 만들어요" : "합류할 팀을 찾아요")
                PanelDivider()
                if store.isCreateTeamMode {
                    createForm
                } else {
                    joinForm
                }
                AuthStatusLine(message: store.syncMessage)
                    .opacity(store.syncMessage == "동기화됨" || store.syncMessage == "로그인 필요" ? 0 : 1)
                    .accessibilityHidden(store.syncMessage == "동기화됨" || store.syncMessage == "로그인 필요")
                modeLink
            }
        }
        .padding(14)
        .panelStyle()
        .animation(.easeInOut(duration: 0.22), value: store.isCreateTeamMode)
    }

    // 코드로 참여: 안내 문구 + 팀 코드 필드(미리보기) + [참여하기].
    @ViewBuilder
    private var joinForm: some View {
        VStack(spacing: 10) {
            Text("소속된 팀이 없어요. 팀 코드를 입력해 합류하세요.")
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            TeamCodeField(
                code: $store.signupTeamCode,
                preview: store.joinPreview,
                message: store.joinPreviewMessage,
                onDebouncedChange: { store.previewTeamCode() }
            )
            AuthButton(title: "참여하기", icon: "person.badge.plus", prominent: true) {
                store.joinTeamWithCode()
            }
            .disabled(!store.canSync)
        }
    }

    // 새 팀 만들기: 팀 이름 + 주간 목표 스테퍼 + [팀 만들고 시작하기]. 가입 화면 폼과 같은 컨트롤을 재사용한다.
    @ViewBuilder
    private var createForm: some View {
        VStack(spacing: 8) {
            CredentialField(
                title: "팀 이름",
                icon: "person.3.fill",
                text: $store.createTeamName
            )
            WeeklyGoalStepper(hours: $store.createTeamGoalHours)
            AuthButton(title: "팀 만들고 시작하기", icon: "flag.fill", prominent: true) {
                // 팀 생성은 가입 화면과 동일한 진입점(signUp)을 쓴다 — create 모드면 create_team 을 실행한다.
                // 팀 이름을 치자마자 누르는 버튼이라 **조합을 먼저 확정**한다(가입 화면 primaryButton 주석과 같은 이유).
                FeedbackReplySend.commitThenSend(slot: .authForm) { store.signUp() }
            }
            .disabled(!store.canSync)
        }
    }

    // 코드 참여 ↔ 새 팀 만들기 전환 링크. 전환 시 이전 코드 미리보기 잔상을 지운다.
    @ViewBuilder
    private var modeLink: some View {
        AuthLinkButton(
            prompt: store.isCreateTeamMode ? "" : "팀 코드가 없나요?",
            action: store.isCreateTeamMode ? "코드로 참여하기" : "새 팀 만들기"
        ) {
            store.isCreateTeamMode.toggle()
            store.joinPreview = nil
            store.joinPreviewMessage = ""
        }
    }
}

private struct AuthStatusLine: View {
    let message: String

    private var kind: AuthMessageKind { AuthMessageKind(message) }

    private var tint: Color {
        switch kind {
        case .progress: return CheckTheme.accent
        case .info: return CheckTheme.pending
        case .success: return CheckTheme.working
        case .error: return CheckTheme.danger
        }
    }

    private var icon: String {
        switch kind {
        case .progress: return "arrow.triangle.2.circlepath"
        case .info: return "envelope.badge.fill"
        case .success: return "checkmark.seal.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(message)
                .font(.caption.weight(.medium))
                // 재설정 성공 안내("비밀번호를 바꿨어요 · 새 비밀번호로 로그인해주세요")는 340pt 폭에서 한 줄을
                // 넘긴다. 로그인/가입 오류는 전부 짧아 그대로 한 줄이고, 넘치는 문구만 둘째 줄로 풀린다.
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(tint.opacity(0.12))
        )
    }
}
