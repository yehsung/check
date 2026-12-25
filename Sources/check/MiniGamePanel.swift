import AppKit
import SwiftUI
import CheckCore

// MARK: - 미니게임 창 콘텐츠 (v0.2.46 → v0.2.48 개편)
//
// 처음엔 팀 카드 자리를 대체하는 팝오버 하위 패널이었다. 실사용에서 "바깥을 클릭하면 판이 날아간다 · 폭 292 가 좁다"가
// 걸려 **별도 창**으로 옮겼다(`CheckMiniGameWindow.swift` 머리 주석). 이 파일은 그 창이 담는 화면이다:
// 게임 열(헤더 · 캔버스 · 하단 스트립) + 순위 열. 게임 규칙과 60Hz 상태는 게임 잎 뷰(TimingBarGameView /
// FlappyGameView)의 @State 에 갇혀 있고, 이 화면은 입력(클릭·스페이스)을 MiniGameInput 카운터로 접어 넘기고
// 결과(onFinished)를 스토어로 올릴 뿐이다.
//
// v0.2.48 에서 두 가지가 더 붙었다(사용자 지적 2026-09-10).
//   · **일시정지**: "게임 도중에 그냥 포기하고 다른 게임 하고 싶을 때 멈추는 게 안 되네." 정지 상태는 **허브가**
//     소유하고(`CheckMiniGameWindowView.PauseState`) 게임에는 `MiniGameHost.isPaused` 한 줄로만 건넨다.
//     정지 화면(스크림·카드·카운트다운)도 허브가 캔버스 **위에** 그린다 — 게임마다 따로 그리면 두 벌이 되어 언젠가 갈린다.
//   · **크롬 개편**: "미니게임 창 자체도 좀 꾸며줘. 순위 쪽도 그렇고 전체적인 디자인이 너무 마음에 안 들어."
//     창을 620×420 → 700×470 으로 넓혔지만 **캔버스는 344×356 그대로**다(아래 상수 주석).
//
// v0.3.69 에 **게임 고르기가 위쪽 칩 줄에서 왼쪽 사이드바로** 옮겨 갔다(사용자 요구 2026-10-30: "미니게임이 너무 많아져서
// 미니게임 창을 살짝 개편해야될거 같아. 아예 위가 아니라 게임창 왼쪽편에 미니게임들이 좀 더 크게 뜨면 좋을듯").
// 혼자 게임 넷 + 대결 문 넷이 344pt 머리글 한 줄을 다투느라 고른 칩만 이름을 달고 나머지는 12pt 아이콘이었다.
// 사이드바(`MiniGameSidebar`)는 줄 전부(아잉 뒤집기가 더해져 아홉)에 큰 아이콘과 이름을 단다. 게임 열·순위 열(700×470 구역)은 **한 픽셀도 안 바뀐다** —
// 창이 사이드바 폭만큼 왼쪽으로 늘었을 뿐이다.

/// 미니게임 창의 **고정** 레이아웃(캔버스 · 순위 열 · 무스크롤 행수). 순수 상수 — 결정적 검증 지점.
///
/// **창 크기는 고정이다**(700×470, 리사이즈 불가 — 사용자 결정 2026-09-08: "확대해서 하면 더 쉬워지잖아").
/// 순위표가 걸린 게임이라 캔버스가 사람마다 다르면 겨루는 것이 실력이 아니라 창 크기가 된다.
///
/// ★ v0.2.48 에 창을 620×420 → 700×470 으로 넓혔지만 **캔버스는 344×356 그대로 상수**다. 넓힌 것은 크롬(여백 ·
/// 헤더 · 하단 스트립 · 순위 열)뿐이다. 캔버스가 커지면 플래피는 같은 시간에 화면이 더 넓게 보여 반응할 여유가 늘고,
/// 타이밍 바는 목표 구간이 픽셀로 넓어져 **모두가 같은 조건에서 겨룬다는 전제가 깨진다**. 그래서 계산 방향을 뒤집었다:
/// 예전에는 `canvasSize` 가 창 크기에서 계산되고 순위 열이 상수였는데, 지금은 **캔버스가 상수이고 순위 열이 나머지**다.
/// 창을 또 넓히면 늘어나는 것은 순위 열뿐이다.
///
/// 가로 2단이다(게임 | 오늘 순위). 처음엔 캔버스 아래에 순위를 세웠는데 "게임 창 밑에 뜨니까 보기 힘들다"는
/// 실사용 지적이 나왔다 — 눈이 세로로 멀어지고, 창을 낮추면 순위부터 잘렸다.
/// v0.3.69 부터 그 2단(= **게임 구역** 700×470) 왼쪽에 게임 고르기 사이드바(188)가 붙는다. 창 = 888×470.
///
/// 산식(전부 아래 상수로 굳어 있다):
///   · 창 = 사이드바 188 + 게임 구역 700 = **888** × 470
///   · 안쪽(게임 구역) = 700−28 × 470−28 = 672 × 442
///   · 게임 열 = 344(= 캔버스 폭, 상수) × [헤더 32 + 10 + 캔버스 356 + 10 + 하단 스트립 32 = 440] ≤ 442
///   · 순위 열 = 672 − 14(단 사이) − 344 = **314** × 442
///   · 무스크롤 행수 = 어제 챔피언 카드가 있으면 9, 없으면 10. 넘치면 ScrollView.
enum MiniGameWindowLayout {
    /// 게임 고르기 사이드바 폭(v0.3.69). 줄 폭 = 188 − 10×2 = 168 — 가장 긴 이름("길건너 아잉이" · "1:1 테트리스")이
    /// 30pt 아이콘·'새 창' 표시와 한 줄에 줄지 않고 선다(V0338 · V0367 시험이 실측한다).
    static let sidebarWidth: CGFloat = 188
    /// 게임 구역(게임 열 + 순위 열) — v0.3.68 까지 창 전체였던 700×470 그대로다. 사이드바가 붙어도 이 구역의 모든 좌표는
    /// 왼쪽으로 `sidebarWidth` 만큼 밀릴 뿐 안에서는 한 픽셀도 안 바뀐다(캔버스·순위 열 폭이 그대로라는 뜻이다).
    static let gameAreaSize = CGSize(width: 700, height: 470)
    /// 창 콘텐츠 크기(고정) = 사이드바 + 게임 구역. 컨트롤러의 min/max 도 이 값 하나를 쓴다 — 두 곳에 적으면 언젠가 갈린다.
    static let contentSize = CGSize(width: sidebarWidth + gameAreaSize.width, height: gameAreaSize.height)
    /// 창 안쪽 여백(게임 구역의 사방 · 사이드바의 위아래).
    static let contentPadding: CGFloat = 14

    /// 게임 열 왼쪽 위(창 콘텐츠 좌표). 렌더 시험이 픽셀을 찾는 기준점이다 — 사이드바가 붙으며 x 가 `contentPadding` 에서 밀렸다.
    static var gameColumnOrigin: CGPoint { CGPoint(x: sidebarWidth + contentPadding, y: contentPadding) }

    /// 사이드바 안쪽 가로 여백.
    static let sidebarPadding: CGFloat = 10
    /// 묶음 머리("혼자 하기" · "같이 하기")와 그 아래 간격.
    static let sidebarGroupTitleHeight: CGFloat = 16
    static let sidebarGroupTitleSpacing: CGFloat = 6
    /// 두 묶음 사이.
    static let sidebarGroupSpacing: CGFloat = 16
    /// 사이드바 한 줄 높이·줄 사이(옛 칩은 26pt 캡슐이었다). v0.3.69 값 그대로다 — 같이 하기 다섯째 줄(아잉 뒤집기)부터 안쪽 442 를
    /// 넘는 것은 줄을 누르거나 창을 키우지 않고 **같이 하기 칸만 스크롤**해 담는다(대표 결정 2026-11-03 #d_zw7CXHEtevVS
    /// "C 스크롤로" — 줄·창 그대로, 같이 하기 칸만 스크롤). 게임이 더 늘어도(마작) 줄·창은 그대로고 스크롤 내용만 길어진다.
    static let sidebarRowHeight: CGFloat = 42
    static let sidebarRowSpacing: CGFloat = 4
    /// 줄 왼쪽 아이콘 타일 한 변(옛 칩 아이콘은 caption2 ≈ 12pt 였다).
    static let sidebarIconSize: CGFloat = 30
    /// 사이드바의 같이 하기 문 수 — 문 목록(`MiniGameDuelDoor`) 하나에서 온다.
    /// 서버 문이 열려야 서는 문(언덕 드라이브 1:1)은 세지 않는다 — 닫힌 동안 그림이 옛 판과 한 점도 다르지 않게. 열리면 한 줄이 스크롤
    /// 내용에만 더해진다(문 여덟이면 이미 칸을 넘쳐 칸 높이는 그대로다). 내린 문(`hiddenFromSidebar` — 0.4.9 에서 비움)은 세지 않는다.
    static var sidebarDuelRows: Int { MiniGameDuelDoor.sidebarDoors.filter { !$0.needsServerDoor }.count }

    // ── 혼자 하기 두 칸 격자(2026-12-06 — 언덕 드라이브, 대표 #d_BUsrA9tavC4Q "시안과 추천대로") ──────────────
    // 혼자 하기가 다섯째부터 한 줄씩이면 같이 하기 칸이 문 세 줄 남짓으로 줄어든다(설계서 §5.1 D8). 그래서 **두 칸 격자**다:
    // 칸 82×42 · 가로 간격 4(2×82 + 4 = 168 = 줄 폭) · 칸 안은 아이콘 타일 20 위 + 짧은 이름 10.5pt 한 줄.
    // 격자는 **네 줄(여덟 칸)을 늘 비워 둔다** — 묶음 = 16 + 6 + 4×42 + 3×4 = 202 로, 넷이 한 줄씩이던 때와 같다.
    // 그래서 같이 하기 칸도 202 그대로고(시안), 박치기 축구·아잉 탱크가 들어와도(일곱) 사이드바가 한 픽셀도 안 움직인다.
    // 아홉째부터는 줄이 늘고 같이 하기 칸이 줄어든다 — 그때 다시 재고 대표 결정을 받는다(시험이 8 을 못 박는다).

    /// 혼자 하기 격자 열 수.
    static let sidebarSoloColumns = 2
    /// 혼자 하기 칸 폭(82) — 두 칸 + 간격이 줄 폭(168)과 같다.
    static var sidebarSoloCellWidth: CGFloat {
        (sidebarRowWidth - CGFloat(sidebarSoloColumns - 1) * sidebarRowSpacing) / CGFloat(sidebarSoloColumns)
    }
    /// 혼자 하기 칸 안 아이콘 타일 한 변(대결 문 줄의 30 보다 작다 — 칸 높이 42 에 이름까지 세로로 선다).
    static let sidebarSoloTileSize: CGFloat = 20
    /// 혼자 하기 칸 안 짧은 이름 글자 크기.
    static let sidebarSoloTitleSize: CGFloat = 10.5
    /// 늘 비워 두는 격자 줄 수(= 여덟 칸).
    static let sidebarSoloReservedRows = 4
    /// 혼자 하기 격자 줄 수 — 비워 두는 넷과 실제로 필요한 줄 수 중 큰 쪽.
    static var sidebarSoloGridRows: Int {
        let needed = (MiniGameKind.macCases.count + sidebarSoloColumns - 1) / sidebarSoloColumns
        return max(sidebarSoloReservedRows, needed)
    }
    /// 혼자 하기 묶음 세로(머리 + 격자). 지금 202.
    static var sidebarSoloGroupHeight: CGFloat { sidebarGroupHeight(rows: sidebarSoloGridRows) }

    /// 줄들만의 세로(머리 빼고).
    static func sidebarRowsHeight(rows: Int) -> CGFloat {
        CGFloat(rows) * sidebarRowHeight + CGFloat(max(rows - 1, 0)) * sidebarRowSpacing
    }

    /// 한 묶음 세로(머리 + 줄들).
    static func sidebarGroupHeight(rows: Int) -> CGFloat {
        sidebarGroupTitleHeight + sidebarGroupTitleSpacing + sidebarRowsHeight(rows: rows)
    }

    /// 사이드바 한 줄 폭(168).
    static var sidebarRowWidth: CGFloat { sidebarWidth - sidebarPadding * 2 }

    /// 사이드바 안쪽 높이(창 높이 − 위아래 여백 = 442). 두 묶음이 이 안에 선다.
    static var sidebarInnerHeight: CGFloat { contentSize.height - contentPadding * 2 }

    /// 같이 하기 줄 전체 세로(스크롤 내용 — 꼬리 빼고). 다섯 줄이면 226.
    static var sidebarDuelRowsHeight: CGFloat { sidebarRowsHeight(rows: sidebarDuelRows) }

    /// 같이 하기 칸(스크롤 창) 세로 — 안쪽 높이에서 혼자 하기 묶음 · 묶음 사이 · 같이 하기 머리를 뺀 나머지(202).
    /// 줄이 다 들어가면 줄 높이만큼이다(스크롤 없음).
    static var sidebarDuelViewportHeight: CGFloat {
        let room = sidebarInnerHeight - sidebarSoloGroupHeight - sidebarGroupSpacing
            - sidebarGroupTitleHeight - sidebarGroupTitleSpacing
        return min(sidebarDuelRowsHeight, room)
    }

    /// 같이 하기 줄이 칸을 넘쳐 스크롤되는가(다섯 줄부터 참).
    static var sidebarDuelScrolls: Bool { sidebarDuelRowsHeight > sidebarDuelViewportHeight }

    /// 넘칠 때 같이 하기 칸 바닥을 흐리는 높이 = 스크롤 내용 끝에 붙는 빈 꼬리. 같은 높이라 끝까지 내리면 마지막 문이 흐림 위에 온전히 선다.
    static let sidebarDuelFadeHeight: CGFloat = 16
    /// 흐림의 바닥 불투명도. 끝까지 지우지 않는다 — 접힘 아래 문의 신청 점이 흐림 속에서도 보여야 한다.
    static let sidebarDuelFadeFloor: Double = 0.3

    /// 같이 하기(대결 문) 묶음이 서는 자리(창 콘텐츠 좌표 — 렌더 시험이 초록 잉크를 찾는 곳). 머리 + 보이는 칸.
    static var sidebarDuelGroupRect: CGRect {
        CGRect(x: 0, y: contentPadding + sidebarSoloGroupHeight + sidebarGroupSpacing,
               width: sidebarWidth, height: sidebarGroupTitleHeight + sidebarGroupTitleSpacing + sidebarDuelViewportHeight)
    }

    /// 사이드바 내용 세로 합(혼자 하기 묶음 + 같이 하기 머리·보이는 칸). 안쪽 높이(442)를 넘으면 아래가 창 밖으로 잘린다.
    /// 같이 하기 칸은 남은 자리만큼만 서고 넘치는 문은 그 안에서 스크롤되므로, 대결 문이 늘어도 이 값은 442 를 넘지 않는다 —
    /// 혼자 하기 게임이 늘면 여기서 먼저 걸린다(같이 하기 칸이 문 한 줄도 못 담게 줄어든다).
    static var sidebarContentHeight: CGFloat {
        sidebarSoloGroupHeight + sidebarGroupSpacing
            + sidebarGroupTitleHeight + sidebarGroupTitleSpacing + sidebarDuelViewportHeight
    }
    /// 게임 열 ↔ 순위 열 사이.
    static let columnSpacing: CGFloat = 14

    /// 두 단의 머리글 높이. **같은 값이어야** 두 단의 본문(캔버스 / 어제 챔피언·순위 목록)이 같은 y 에서 시작한다 —
    /// 예전에 오른쪽만 18 로 두었더니 "시작 위치가 안 맞는다"는 지적을 받았다(2026-09-08). 아래 `headerSpacing` 도
    /// 두 단이 공유한다. 둘 중 하나만 바꾸면 그 지적이 그대로 재발한다.
    static let headerHeight: CGFloat = 32
    static let headerSpacing: CGFloat = 10

    /// 캔버스 ↔ 하단 스트립 사이, 그리고 하단 스트립 높이(게임 열).
    static let canvasFooterSpacing: CGFloat = 10
    static let footerStripHeight: CGFloat = 32

    /// 어제 챔피언 카드(있을 때만)와 그 아래 간격.
    static let championHeight: CGFloat = 48
    static let championSpacing: CGFloat = 8

    /// 순위 행 높이·간격.
    static let rowHeight: CGFloat = 30
    static let rowSpacing: CGFloat = 5

    /// 순위 열 바닥 안내(2줄)와 그 위 간격.
    /// **28 이 상한이다**: 여기를 키우면 rankChrome 이 커져 무스크롤 행수가 9 → 8 로 떨어진다.
    static let prizeSpacing: CGFloat = 6
    static let prizeHeight: CGFloat = 28

    /// 두 단의 **바닥을 같은 줄에 세우기 위한** 꼬리 여백. 게임 열은 header+캔버스+스트립이 440 에서 끝나고
    /// 안쪽 높이는 442 다 — 순위 열도 이만큼 남겨야 두 바닥이 한 띠로 읽힌다.
    static var footerBaselineGap: CGFloat { max(0, innerSize.height - gameColumnHeight) }

    /// 상한 10(순위표는 열 명이면 충분하다). 넘치면 ScrollView 다.
    static let maxVisibleRows = 10
    /// 하한 2(그 아래는 순위표가 아니다). 창이 고정이라 실제로 걸릴 일은 없지만 계산의 바닥은 남겨 둔다.
    static let minVisibleRows = 2

    /// 게임 구역에서 여백을 뺀 영역(672×442). 사이드바는 여기 안 든다.
    static var innerSize: CGSize {
        CGSize(width: gameAreaSize.width - contentPadding * 2, height: gameAreaSize.height - contentPadding * 2)
    }

    /// 캔버스 **344×356 — 상수다.** 창 크기에서 계산하지 마라.
    ///
    /// 논리 판 292×302 와 **같은 비율**이다: 344/356 = 0.9663 vs 292/302 = 0.9669 — 레터박스는 0.11pt 뿐이다.
    /// 배율은 짧은 축이 정하고(`MiniGameCanvas.transform(in:logicalSize:)`), 그래서 **캔버스를 흔들면 두 게임의
    /// 난이도가 함께 흔들린다** — 플래피는 반응할 여유가 늘고 타이밍 바는 목표 구간이 픽셀로 넓어진다.
    /// 이 값이 흔들리면 순위표에 남은 모든 기록의 의미가 갈린다(사용자 결정 2026-09-08).
    /// (예전 주석은 "논리 캔버스 292×200 과 비율이 다르다 · 위아래로 바닥이 더 그려질 뿐"이라고 적혀 있었다.
    ///  그 60pt 레터박스가 v0.2.48 개편이 없앤 결함이고, 200 을 쓰는 게임은 이제 없다.)
    static let canvasSize = CGSize(width: 344, height: 356)

    /// 순위 열 폭 = 안쪽 폭에서 캔버스와 단 사이를 뺀 **나머지**(314). 창을 넓히면 여기만 자란다.
    static var rankWidth: CGFloat { innerSize.width - columnSpacing - canvasSize.width }

    /// 순위 열(314×442).
    static var rankSize: CGSize { CGSize(width: rankWidth, height: innerSize.height) }

    /// 게임 열 세로 합(헤더 + 캔버스 + 하단 스트립). 안쪽 높이를 넘으면 창 밖으로 잘린다.
    static var gameColumnHeight: CGFloat {
        headerHeight + headerSpacing + canvasSize.height + canvasFooterSpacing + footerStripHeight
    }

    /// 순위 열에서 목록을 뺀 고정분.
    static func rankChrome(hasChampionRow: Bool) -> CGFloat {
        headerHeight + headerSpacing
            + (hasChampionRow ? championHeight + championSpacing : 0)
            + prizeSpacing + prizeHeight
    }

    static func listHeight(rows: Int) -> CGFloat {
        guard rows > 0 else { return 0 }
        return CGFloat(rows) * rowHeight + CGFloat(rows - 1) * rowSpacing
    }

    static func visibleRows(hasChampionRow: Bool) -> Int {
        let usable = rankSize.height - rankChrome(hasChampionRow: hasChampionRow)
        let raw = Int(((usable + rowSpacing) / (rowHeight + rowSpacing)).rounded(.down))
        return min(max(raw, minVisibleRows), maxVisibleRows)
    }

    /// 고정 레이아웃. 창 크기 인자가 없다 — 창이 안 바뀌기 때문이다.
    static func layout(hasChampionRow: Bool) -> (canvasSize: CGSize, rankSize: CGSize, visibleRows: Int) {
        (canvasSize, rankSize, visibleRows(hasChampionRow: hasChampionRow))
    }
}

/// 스페이스(점프·시작)·ESC(일시정지)·**테트리스 조작키**를 게임 입력으로 가로채는 로컬 키 모니터.
///
/// 없으면 스페이스가 다른 것을 누른다(팝오버가 열려 있으면 근무 시작/종료 알약이 첫 포커스를 받는다).
/// 모니터가 먼저 받아 nil 을 돌려주면 그 이벤트는 SwiftUI 에 닿지 않는다. **전역 모니터가 아니다** —
/// 전역 모니터는 우리 앱이 활성일 때 눈이 먼다.
///
/// v0.2.48 에 ESC 를 **같은 모니터**에 얹었다. 두 벌을 걸면 설치·제거 규약이 두 곳이 되어 아래 두 실사용 버그가
/// 한쪽에서만 고쳐진 채 남는다. 다만 스페이스와 달리 ESC 는 **처리했을 때만 삼킨다**(onEscape 의 반환값) —
/// 시작 전·결과 화면처럼 정지할 판이 없을 때까지 ESC 를 먹으면 다른 화면의 취소 키를 훔친다.
///
/// v0.3.38 에 방향·회전·홀드가 **같은 모니터**에 얹혔고, `.keyUp` 도 받기 시작했다(뗌이 있어야 눌림이 안 굳는다).
/// 스페이스와 **게이트가 반대 방향**인 것이 이 확장의 핵심이다 — 아래 `strokeBelongsToGame` 주석.
///
/// v0.3.62 에 ESC 가 **스페이스 쪽에서 방향키 쪽으로 넘어갔다.** 키 상실이 판을 끝내는 대신 멈추게 되면서
/// 남의 창에서 누른 ESC 가 정지해 둔 판을 자동 재개했기 때문이다 — 그래서 모니터는 ESC 처리기에 **키가 향한
/// 창을 넘기고**, 화면이 `strokeBelongsToGame` 으로 가린다. 스페이스의 관대한 게이트는 **그대로 둔다**
/// (창을 막 연 순간 스페이스가 죽는 2026-09-09 사고가 그 관대함의 이유다).
enum MiniGameSpaceKey {
    nonisolated(unsafe) private static var token: Any?
    /// 스페이스 keyCode.
    static let spaceKeyCode: UInt16 = 49
    /// ESC keyCode(일시정지 토글).
    static let escapeKeyCode: UInt16 = 53

    /// 판이 도는 동안만 쓰는 조작 키. **물리 키 자리(ANSI keyCode)로만 들어온다** — 글자로 받으면
    /// 한글 입력 상태에서 Z·X·C 가 'ㅋ'·'ㅌ'·'ㅊ' 로 와서 통째로 빗나간다. 이 저장소는 그 사실 위에
    /// `EnglishInputSource`(영문 전용 필드가 포커스를 얻으면 입력기를 ABC 로 바꾼다)를 이미 두고 있다 —
    /// 게임 창에서는 입력기를 건드릴 수 없으니(사용자가 치던 글을 뺏는다) 자리로 받는 쪽이 유일한 길이다.
    enum GameKey: Equatable, Sendable, CaseIterable {
        /// 누름/뗌 짝으로 오는 키(DAS·ARR 은 게임 시계가 만든다).
        case moveLeft, moveRight, softDrop
        /// 누름만 뜻이 있는 키(뗌은 멱등하게 무시된다).
        case rotateCW, rotateCCW, hold

        var isLevel: Bool {
            switch self {
            case .moveLeft, .moveRight, .softDrop: return true
            case .rotateCW, .rotateCCW, .hold: return false
            }
        }
    }

    /// 한 번의 키 사건. `isDown == false` 는 **뗌**이고, 게이트와 무관하게 언제나 화면에 전달된다.
    struct Stroke: Equatable, Sendable {
        let key: GameKey
        let isDown: Bool

        /// ANSI keyCode(Carbon `Events.h`) → 조작 키. `charactersIgnoringModifiers` 를 쓰지 마라(위 주석).
        /// ← 123 · → 124 · ↓ 125 · ↑ 126 · Z 6 · X 7 · C 8.
        static func key(forKeyCode code: UInt16) -> GameKey? {
            switch code {
            case 123: return .moveLeft
            case 124: return .moveRight
            case 125: return .softDrop
            case 126, 7: return .rotateCW      // ↑ · X
            case 6: return .rotateCCW          // Z
            case 8: return .hold               // C
            default: return nil
            }
        }
    }

    /// 길건너 아잉이(v0.3.67)의 **뛰기 키** — ↑↓←→ 와 W·A·S·D. 테트리스 표(`Stroke.key`)와 **따로** 둔다:
    /// 같은 ↑ 가 저쪽에서는 회전이고 이쪽에서는 앞으로 한 칸이며, W·A·S·D(13·0·1·2)는 저 표에서 **반드시 nil**
    /// 이어야 한다(아무 글자나 삼키면 다른 창의 타이핑을 훔친다 — V0338 이 그 자리를 잰다). 이 표의 글자 키는
    /// 길건너 판이 **게임 창으로 간 키**만 받는 엄격한 게이트(`strokeBelongsToGame`) 뒤에서만 쓰인다.
    /// 물리 키 자리(ANSI keyCode)로만 받는다 — 한글 입력 상태에서 W·A·S·D 는 'ㅈ'·'ㅁ'·'ㄴ'·'ㅇ' 으로 온다.
    /// ↑ 126 · ↓ 125 · ← 123 · → 124 · W 13 · S 1 · A 0 · D 2.
    static func hopDirection(forKeyCode code: UInt16) -> CrossyGame.Direction? {
        switch code {
        case 126, 13: return .forward
        case 125, 1: return .back
        case 123, 0: return .left
        case 124, 2: return .right
        default: return nil
        }
    }

    /// 언덕 드라이브(2026-12-06)의 **페달** — 누르고 있는 동안만 밟는다.
    enum Pedal: Equatable, Sendable, CaseIterable {
        /// 가속(→ · D).
        case gas
        /// 브레이크 · 멈춘 뒤엔 뒤로(← · A).
        case brake
    }

    /// 페달 한 번의 사건. `isDown == false` 는 **뗌**이고, 게이트와 무관하게 언제나 화면에 전달된다(테트리스 뗌과 같은 규약).
    struct PedalStroke: Equatable, Sendable {
        let pedal: Pedal
        let isDown: Bool
    }

    /// 언덕 드라이브의 **페달 키** — → · D 가속, ← · A 브레이크. 테트리스 표(`Stroke.key`)·뛰기 표(`hopDirection`)와 **따로** 둔다:
    /// 같은 → 가 테트리스에선 이동, 길건너에선 오른쪽 한 칸이고 여기선 누르고 있는 가속이다. 테트리스 표는 W·A·S·D 에 계속 nil 이다
    /// (V0338 · V0367 이 잰다). 이 표의 글자 키(A·D)는 언덕 판이 **게임 창으로 간 키**만 받는 엄격한 게이트 뒤에서만 쓰인다.
    /// 물리 키 자리(ANSI keyCode)로만 받는다 — 한글 입력 상태에서 A·D 는 'ㅁ'·'ㅇ' 으로 온다.
    /// → 124 · D 2 · ← 123 · A 0.
    static func pedal(forKeyCode code: UInt16) -> Pedal? {
        switch code {
        case 124, 2: return .gas
        case 123, 0: return .brake
        default: return nil
        }
    }

    /// 수식키 변화(`.flagsChanged`)가 **페달 둘을 놓게 하는가**(2026-12-06 검토 — 순수 판정).
    ///
    /// ⌘(· ⌃ · ⌥)가 눌린 동안 뗀 키의 keyUp 은 사라질 수 있다(테트리스가 8초 그물 `TetrisKeyWatchdog` 을 둔 그 출구).
    /// 언덕은 그 그물을 못 쓴다 — 가속을 1분 넘게 밟는 것이 정상 플레이라 "오래 눌렸다"로는 굳음을 못 가린다. 그래서
    /// 수식키가 **눌리는 순간** 페달을 놓는다: → 를 밟은 채 ⌘ 를 누르고 → 를 뗀 뒤 ⌘ 를 떼면, 그 사이 뗌이 사라져도
    /// 가속이 밟힌 채 남지 않는다(손 뗀 차가 혼자 달리는 굳음). 대가는 "⌘ 를 눌렀다 떼면 다시 밟아야 한다" 하나다 —
    /// 수식키가 붙은 페달 키는 애초에 게임 키가 아니다(`hasModifier`, ⌘W 보호). ⇧ · fn · Caps Lock 은 놓지 않는다.
    static func modifierCancelsPedals(_ flags: NSEvent.ModifierFlags) -> Bool {
        !flags.intersection([.command, .control, .option]).isEmpty
    }

    /// 아잉 탱크(2026-12-07)의 **이동 키 한 번**(누름/뗌). `bit` 은 엔진 `TankInput` 의 이동 비트(1 위 · 2 아래 · 4 왼 · 8 오른) —
    /// 뗌의 `bit` 이 15 면 넷 다 놓기다(수식키 놓기 · `modifierCancelsHeldMoves`).
    struct TankStroke: Equatable, Sendable {
        let bit: Int
        let isDown: Bool

        /// 넷 다 놓기.
        static let releaseAll = TankStroke(bit: TankInput.up | TankInput.down | TankInput.left | TankInput.right, isDown: false)
    }

    /// 아잉 탱크의 **이동 키** — ↑↓←→ 와 W·A·S·D(설계서 §7.1 — 누르고 있는 동안 이동, 둘 겹치면 대각선). 테트리스 표(`Stroke.key`) ·
    /// 뛰기 표(`hopDirection`)와 **따로** 둔다: 같은 ↑ 가 저쪽에선 회전 · 한 칸이고 여기선 누르고 있는 이동이다. 테트리스 표는 W·A·S·D 에
    /// 계속 nil 이다(V0338 이 잰다). 이 표의 글자 키는 탱크 판이 **게임 창으로 간 키**만 받는 엄격한 게이트 뒤에서만 쓰인다.
    /// 물리 키 자리(ANSI keyCode)로만 받는다 — 한글 입력 상태에서 W·A·S·D 는 'ㅈ'·'ㅁ'·'ㄴ'·'ㅇ' 으로 온다.
    /// ↑ 126 · W 13 → 위 · ↓ 125 · S 1 → 아래 · ← 123 · A 0 → 왼 · → 124 · D 2 → 오른.
    static func tankMoveBit(forKeyCode code: UInt16) -> Int? {
        switch code {
        case 126, 13: return TankInput.up
        case 125, 1: return TankInput.down
        case 123, 0: return TankInput.left
        case 124, 2: return TankInput.right
        default: return nil
        }
    }

    /// 수식키 변화(`.flagsChanged`)가 **누르고 있던 탱크 이동을 놓게 하는가**(순수 판정).
    ///
    /// ⌘(· ⌃ · ⌥)가 눌린 동안 뗀 키의 keyUp 은 사라질 수 있다(테트리스가 8초 그물 `TetrisKeyWatchdog` 을 둔 그 출구). 탱크는 그 그물을
    /// 못 쓴다 — 한 방향을 몇 초씩 누르고 있는 것이 정상 플레이다. 그래서 수식키가 **눌리는 순간** 이동을 놓는다: W 를 누른 채 ⌘ 를 누르고
    /// W 를 뗀 뒤 ⌘ 를 떼면, 그 사이 뗌이 사라져도 탱크가 혼자 굴러가지 않는다. 대가는 "⌘ 를 눌렀다 떼면 다시 눌러야 한다" 하나다.
    /// ⇧ · fn · Caps Lock 은 놓지 않는다. (언덕 페달의 `modifierCancelsPedals` 와 한 벌 — 판정은 그쪽 하나다.)
    static func modifierCancelsHeldMoves(_ flags: NSEvent.ModifierFlags) -> Bool {
        modifierCancelsPedals(flags)
    }

    /// 방향·회전·홀드를 **게임이 받는가**. 스페이스(`yieldsToOtherWindow`)와 정확히 반대 방향의 게이트다.
    ///
    /// v0.3.62 에 **ESC 도 이 판정을 쓴다**(`installSpaceKey` 의 onEscape). 키 상실이 판을 끝내는 대신
    /// 멈추게 되면서 "키 없는 창에 살아 있는 정지된 판" 이 생겼고, 남의 창에서 누른 ESC 가 그 판을 자동
    /// 재개했기 때문이다. 즉 이 함수는 이제 **엄격한 게이트가 필요한 키 전부**의 판정이다.
    ///
    /// 스페이스는 "양보할 근거가 분명할 때만" 양보한다 — 창을 막 연 순간을 살리기 위해서다(v0.3.30).
    /// 방향키는 그 관대함을 쓸 수 없다: `yieldsToOtherWindow` 가 아는 독립 창은 오목·설정 둘뿐이고
    /// 팝오버·할 일 보드는 identifier 가 없어 "모르는 창"으로 떨어진다. 그 창들에서 누른 ←/→/↑/↓ 를
    /// 삼키면 리스트 선택과 커서가 통째로 죽는다 — 2026-09-17 오목 채팅 사고(스페이스를 삼켜 띄어쓰기가
    /// 안 됐다)의 화살표판이다.
    ///
    /// 엄격하게 해도 플레이 손실이 0 인 이유: 판이 **실제로 도는 동안** 게임 창은 언제나 키 창이다(포커스를
    /// 잃는 순간 `windowDidResignKey` 가 판을 **멈춘다** — CheckMiniGameWindow.swift · 0.3.62 전에는 끝냈다).
    /// 그래서 "키가 향한 창이 게임 창인가"를 요구해도 정상 플레이에서는 한 번도 안 걸린다.
    ///
    /// 끝내기에서 멈추기로 바뀌어도 **조작키가 새지 않는다** — 게이트가 둘이기 때문이다. 이 판정과 별개로
    /// `wantsStrokes` 가 `!pauseState.isFrozen` 을 요구하므로(`installSpaceKey`), 키를 잃어 얼어붙은 동안은
    /// 방향·회전·홀드를 **아예 안 받는다**. 창이 키를 되찾아도 사용자가 [이어하기] 를 눌러 카운트다운이
    /// 끝나기 전까지 그대로다(`.resuming` 도 `isFrozen` 이다). 그 사이의 키는 남의 창 몫으로 흘러간다.
    /// `isKeyWindow` 로 묻지 않는다(창을 막 연 순간이 죽는 그 금지는 여기서도 유효하다) — 키가 실제로
    /// 향한 창이 게임 창과 **같은 객체인지**로만 잰다.
    @MainActor
    static func strokeBelongsToGame(_ eventWindow: NSWindow?, gameWindow: NSWindow?) -> Bool {
        guard let eventWindow, let gameWindow, eventWindow === gameWindow else { return false }
        return gameWindow.isVisible
    }

    /// 모니터가 걸려 있는가(헤드리스 검증 지점).
    static var isInstalled: Bool { token != nil }

    /// 마지막 스페이스가 **눌린 때**(켜진 뒤 흐른 초). 모니터 안에서는 `NSApp.currentEvent` 가 이 사건이라는 보장이 없어 따로 적는다.
    @MainActor private(set) static var pressedAt: TimeInterval = 0

    /// 건다(멱등). shouldConsume 이 거짓이면 이벤트를 그대로 흘린다.
    /// 모니터를 건다. **이미 걸려 있으면 갈아 끼운다** — 예전에는 `guard token == nil` 로 첫 설치만 살렸는데,
    /// 창을 닫을 때 `onDisappear` 가 오지 않는 경우(AppKit 창은 orderOut 뒤에도 뷰가 살아 있다 — 할 일 보드에서
    /// 실측한 사실이다)가 있어 **죽은 화면의 `action` 을 쥔 모니터가 남았다.** 그 상태로 창을 다시 열면 클릭은
    /// 새 화면으로, 스페이스는 옛 화면으로 가서 "어떤 사람은 스페이스가 되고 어떤 사람은 안 되는" 증상이 된다
    /// (2026-09-09 실사용 제보). 항상 최신 화면의 클로저를 쥐게 갈아 끼운다.
    ///
    /// - Parameter onEscape: ESC 처리기. **참을 돌려준 경우에만** 이벤트를 삼킨다(기본값은 "안 씀").
    ///   **키가 향한 창을 함께 넘긴다**(v0.3.62) — ESC 는 그 창이 게임 창일 때만 받아야 하기 때문이다
    ///   (`strokeBelongsToGame` 짝 게이트 · 아래 `installSpaceKey` 의 onEscape 주석).
    /// - Parameter gameWindow: 게임 창. 다른 창으로 향한 키를 양보할지 가를 때 "게임 창이 아닌가"를 이것으로 잰다.
    /// - Parameter wantsStrokes: 지금 방향·회전·홀드를 받는가(테트리스이고 판이 도는 중이며 얼어 있지 않을 때).
    /// - Parameter onStroke: 조작 키 한 번. **뗌은 게이트와 무관하게 언제나 온다** — 아래 ★★ 참고.
    /// - Parameter wantsHops: 지금 뛰기 키(↑↓←→ · WASD)를 받는가(길건너 아잉이이고 얼어 있지 않을 때 — v0.3.67).
    /// - Parameter onHop: 뛰기 한 번(누름만 — 뛰기는 누름 한 번이 한 칸이라 뗌이 뜻이 없다).
    /// - Parameter wantsPedals: 지금 페달 키(→·D · ←·A)를 받는가(언덕 드라이브이고 얼어 있지 않을 때 — 2026-12-06).
    /// - Parameter onPedal: 페달 누름/뗌. **뗌은 게이트와 무관하게 언제나 온다**(테트리스 ★★ 와 같은 이유).
    /// - Parameter tankSelected: 아잉 탱크를 고른 동안 참(2026-12-07). 참이면 탱크 이동 키가 이 가지로 온다(누름은 아래 게이트까지 봐서).
    /// - Parameter wantsTankKeys: 지금 탱크 이동 **누름**을 받는가(판이 돌고 얼어 있지 않을 때).
    /// - Parameter onTankKey: 탱크 이동 누름/뗌. **뗌은 게이트와 무관하게 언제나 온다**(테트리스 ★★ 와 같은 이유).
    static func install(shouldConsume: @escaping @MainActor () -> Bool,
                        action: @escaping @MainActor () -> Void,
                        onEscape: @escaping @MainActor (NSWindow?) -> Bool = { _ in false },
                        gameWindow: @escaping @MainActor () -> NSWindow? = { nil },
                        wantsStrokes: @escaping @MainActor () -> Bool = { false },
                        onStroke: @escaping @MainActor (Stroke) -> Void = { _ in },
                        wantsHops: @escaping @MainActor () -> Bool = { false },
                        onHop: @escaping @MainActor (CrossyGame.Direction) -> Void = { _ in },
                        wantsPedals: @escaping @MainActor () -> Bool = { false },
                        onPedal: @escaping @MainActor (PedalStroke) -> Void = { _ in },
                        tankSelected: @escaping @MainActor () -> Bool = { false },
                        wantsTankKeys: @escaping @MainActor () -> Bool = { false },
                        onTankKey: @escaping @MainActor (TankStroke) -> Void = { _ in }) {
        remove()
        armed = action
        armedEscape = onEscape
        armedStroke = onStroke
        armedHop = onHop
        armedPedal = onPedal
        armedTankKey = onTankKey
        // `.keyUp` 이 있어야 눌림이 안 굳는다. 스페이스·ESC 는 여전히 keyDown 만 본다(아래 `!isUp` 가드).
        // `.flagsChanged` 는 언덕 페달 · 탱크 이동 놓기만 쓴다(2026-12-06 `modifierCancelsPedals` · 2026-12-07 `modifierCancelsHeldMoves`). 삼키지 않고 늘 그대로 흘린다.
        token = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
            // ── 수식키(언덕 페달 · 탱크 이동 놓기) ─────────────────────────────────────────────────────────
            // ★ 맨 앞이어야 한다 — 아래 `event.isARepeat` 은 키 사건(keyDown · keyUp)에서만 뜻이 있고 수식키 사건에서
            //   읽으면 예외로 앱이 죽는다. 놓기는 멱등이라 언덕 · 탱크가 아닌 판에서도 아무 일이 없다(화면의 `guard next != input`).
            if event.type == .flagsChanged {
                if modifierCancelsPedals(event.modifierFlags) {
                    MainActor.assumeIsolated {
                        onPedal(PedalStroke(pedal: .gas, isDown: false))
                        onPedal(PedalStroke(pedal: .brake, isDown: false))
                    }
                }
                if modifierCancelsHeldMoves(event.modifierFlags) {
                    MainActor.assumeIsolated { onTankKey(.releaseAll) }
                }
                return event
            }
            let isUp = event.type == .keyUp
            let keyCode = event.keyCode
            let isEscape = keyCode == escapeKeyCode
            let hasModifier = !event.modifierFlags.intersection([.command, .control, .option]).isEmpty
            let stroke = Stroke.key(forKeyCode: keyCode)
            // 키 반복(누르고 있기)은 삼키기만 한다 — 점프 연타가 되면 게임이 아니고, 테트리스에서는
            // OS 키 반복에 ARR 을 맡기는 순간 시스템 키보드 설정이 순위를 가른다(반복은 게임 시계가 만든다).
            // `isARepeat` 은 keyDown 에서만 뜻이 있다.
            let isRepeat = isUp ? false : event.isARepeat
            // 창은 번호로 넘긴다 — NSEvent 를 메인 액터 클로저로 보내면 Swift 6 가 데이터 경쟁으로 막는다.
            let windowNumber = event.windowNumber
            let pressTime = event.timestamp
            let hop = hopDirection(forKeyCode: keyCode)
            let pedal = pedal(forKeyCode: keyCode)
            let tankBit = tankMoveBit(forKeyCode: keyCode)
            let consumed = MainActor.assumeIsolated { () -> Bool in
                // ── 뛰기(길건너 아잉이 · v0.3.67) ───────────────────────────────────────────────
                // 테트리스 가지보다 **앞**이다 — ↑↓←→ 가 두 표에 다 있어서, 길건너 판이 받는 동안에는 이쪽이 먹어야 한다
                // (`wantsHops` 는 길건너일 때만 참이라 테트리스 판에서는 이 가지가 통째로 지나간다).
                // 게이트는 방향 가지와 **같은 엄격한 쪽**(키가 게임 창으로 갔는가)이고, 스페이스 쪽 게이트는 안 쓴다.
                if let hop, wantsHops() {
                    let belongs = strokeBelongsToGame(NSApp.window(withWindowNumber: windowNumber),
                                                      gameWindow: gameWindow())
                    guard belongs else { return false }
                    // 뗌은 뜻이 없다 — 게임 창으로 간 뗌만 삼킨다(누름을 삼키고 뗌을 흘리면 짝 잃은 뗌이 남의 손에 간다).
                    if isUp { return true }
                    guard !hasModifier else { return false }
                    // 누르고 있기는 뛰기가 아니다(한 번 누름 = 한 칸) — OS 키 반복은 삼키기만 한다.
                    guard !isRepeat else { return true }
                    onHop(hop)
                    return true
                }
                // ── 페달(언덕 드라이브 · 2026-12-06) ─────────────────────────────────────────────
                // 테트리스 가지보다 **앞**이다 — ←·→ 가 두 표에 다 있어서, 언덕 판이 받는 동안에는 이쪽이 먹어야 한다
                // (`wantsPedals` 는 언덕일 때만 참이라 다른 판에서는 누름이 통째로 지나간다). 게이트는 엄격한 쪽이고
                // 스페이스 쪽 게이트는 안 쓴다. 뛰기 가지 뒤인 것은 상관없다 — `wantsHops` 와 `wantsPedals` 는 동시에 참일 수 없다.
                if let pedal {
                    let belongs = strokeBelongsToGame(NSApp.window(withWindowNumber: windowNumber),
                                                      gameWindow: gameWindow())
                    // ★★ 뗌은 **게이트보다 먼저, 무조건** 화면에 알린다(테트리스 가지와 같은 이유) — 게이트 뒤에 두면
                    //    "→ 를 밟은 채 ESC → → 를 뗌(얼어서 게이트 닫힘) → 이어하기" 에서 가속이 밟힌 채 굳는다.
                    //    수식키 가드도 뗌에는 안 건다. 화면의 해제는 멱등이라 남의 창에서 온 뗌도 안전하다.
                    if isUp {
                        onPedal(PedalStroke(pedal: pedal, isDown: false))
                        if belongs && wantsPedals() { return true }
                        // 안 삼켰으면 아래로 흘린다 — ←·→ 의 뗌은 테트리스 가지도 받아야 한다(그쪽 해제도 멱등이다).
                    } else if wantsPedals() {
                        guard belongs else { return false }
                        guard !hasModifier else { return false }
                        // 누르고 있기는 OS 반복이 아니라 **눌림 상태**다 — 반복은 삼키기만 한다(이미 밟혀 있다).
                        guard !isRepeat else { return true }
                        onPedal(PedalStroke(pedal: pedal, isDown: true))
                        return true
                    }
                }
                // ── 탱크 이동(아잉 탱크 · 2026-12-07) ────────────────────────────────────────────
                // 테트리스 가지보다 **앞**이다 — ↑↓←→ 가 두 표에 다 있어서, 탱크를 고른 동안에는 이쪽이 먹어야 한다
                // (`tankSelected` 는 탱크일 때만 참이라 다른 판에서는 이 가지가 통째로 지나간다). 게이트는 엄격한 쪽이고
                // 스페이스 쪽 게이트는 안 쓴다. 뛰기 가지 뒤인 것은 상관없다 — `wantsHops` 와 `tankSelected` 는 동시에 참일 수 없다.
                if let tankBit, tankSelected() {
                    let belongs = strokeBelongsToGame(NSApp.window(withWindowNumber: windowNumber),
                                                      gameWindow: gameWindow())
                    // ★★ 뗌은 **게이트보다 먼저, 무조건** 화면에 알린다(테트리스 가지와 같은 이유) — 게이트 뒤에 두면
                    //    "W 를 누른 채 ESC → W 를 뗌(얼어서 누름 게이트 닫힘) → 이어하기" 에서 이동이 눌린 채 굳는다.
                    //    수식키 가드도 뗌에는 안 건다. 화면의 해제는 멱등이라 남의 창에서 온 뗌도 안전하다.
                    if isUp {
                        onTankKey(TankStroke(bit: tankBit, isDown: false))
                        return belongs
                    }
                    guard belongs else { return false }
                    guard !hasModifier else { return false }
                    // 게임 창으로 간 이동 키는 시작 카드 · 정지 중에도 **삼킨다**(받지 않아도) — 흘리면 창이 '삑' 소리를 낸다.
                    // 누르고 있기는 OS 반복이 아니라 **눌림 상태**다 — 반복은 삼키기만 한다(이미 눌려 있다).
                    guard !isRepeat, wantsTankKeys() else { return true }
                    onTankKey(TankStroke(bit: tankBit, isDown: true))
                    return true
                }
                // ── 방향·회전·홀드(테트리스) ────────────────────────────────────────────────────
                // 스페이스 가지보다 **앞**이지만, 이 가지 안에는 `shouldConsume` 도 양보 판정도 넣지 않는다 —
                // 게이트가 서로 반대 방향이라 섞으면 둘 중 하나가 무너진다(소스 계약이 순서를 못 박는다).
                if let key = stroke {
                    let belongs = strokeBelongsToGame(NSApp.window(withWindowNumber: windowNumber),
                                                      gameWindow: gameWindow())
                    // ★★ 뗌은 **게이트보다 먼저, 무조건** 화면에 알린다. 게이트 뒤에 두면
                    //    "←를 누른 채 ESC → ←를 뗌(무시됨) → 재개" 에서 키가 눌린 채로 굳는다.
                    //    수식키 가드도 뗌에는 안 건다 — ←를 잡은 채 ⌘ 를 누르면 그 keyUp 이 수식키를 달고 온다.
                    //    화면의 해제는 멱등이라 남의 창에서 온 뗌을 받아도 안전하다.
                    if isUp {
                        onStroke(Stroke(key: key, isDown: false))
                        return belongs && wantsStrokes()
                    }
                    guard belongs, wantsStrokes() else { return false }
                    guard !hasModifier else { return false }
                    guard !isRepeat else { return true }
                    onStroke(Stroke(key: key, isDown: true))
                    return true
                }
                // ── 스페이스 · ESC (v0.3.30 의 관대한 게이트 그대로) ────────────────────────────
                guard !isUp, keyCode == spaceKeyCode || isEscape, !hasModifier else { return false }
                // ★ 키 창 여부로 거르지 않는다. 로컬 모니터는 **우리 앱이 활성일 때만** 이벤트를 받으므로,
                //   여기 도달했다는 것 자체가 "우리 앱이 앞에 있다"는 뜻이다. 그 위에 `isKeyWindow` 를 더 요구했더니
                //   게임 창을 처음 연 직후 — 메뉴바 팝오버가 닫히며 키가 넘어가는 그 짧은 순간 — 스페이스가 통째로
                //   빠졌다("업데이트하고 처음 열어 플레이할 때 스페이스가 안 됐다", 2026-09-09 제보).
                //   창이 실제로 떠 있는지는 아래 shouldConsume(컨트롤러의 창 가시성 + 이 화면의 생존)이 판정한다.
                // 다른 창에서 글을 쓰는 중이거나 다른 독립 창으로 간 키는 그 창 몫이다(v0.3.30 — `yieldsToOtherWindow`).
                let target = NSApp.window(withWindowNumber: windowNumber)
                guard !yieldsToOtherWindow(target, gameWindow: gameWindow()) else { return false }
                guard shouldConsume() else { return false }
                guard !isRepeat else { return true }
                // ESC 는 화면이 실제로 정지/재개를 했을 때만 삼킨다 — 아니면 그대로 흘려 보낸다.
                // **키가 향한 창을 함께 넘긴다**(v0.3.62) — 여기까지 온 ESC 는 스페이스의 관대한 게이트만
                // 지난 것이라 "남의 창으로 간 ESC" 가 섞여 있다. 그것을 가리는 것은 화면 몫이다(소유권 게이트).
                if isEscape { return onEscape(target) }
                pressedAt = pressTime
                action()
                return true
            }
            return consumed ? nil : event
        }
    }

    static func remove() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
        armed = nil
        armedEscape = nil
        armedStroke = nil
        armedHop = nil
        armedPedal = nil
        armedTankKey = nil
    }

    /// 이 키를 **다른 창에 양보하는가**(v0.3.30). 순수 판정이라 실제 창으로 잰다.
    ///
    /// 게이트가 "게임 창이 화면에 떠 있는가" 하나뿐이어서, 게임 창을 띄워 둔 채 **다른 창에서** 누른 스페이스까지
    /// 점프로 삼켰다 — 미니게임 창에서 [1:1 오목]으로 넘어가 대국 채팅을 치면 띄어쓰기가 통째로 안 됐다
    /// (2026-09-17 실사용 제보). 그렇다고 키 창을 요구하면 창을 막 연 순간이 죽는다(install 의 ★). 그래서
    /// **양보할 근거가 분명할 때만** 양보한다 — 키가 향한 창이 게임 창이 아니고 화면에 떠 있으면서:
    ///  · 그 창에서 글을 쓰는 중이다(첫 응답자가 텍스트 — 팝오버의 메시지 입력칸도 여기에 든다), 또는
    ///  · 스페이스를 게임에 넘길 이유가 없는 우리 독립 창(오목·설정)이다.
    /// 키가 향한 창이 없거나(키가 아직 안 넘어온 그 순간) 게임 창이면 예전 그대로 `shouldConsume` 이 판정한다.
    @MainActor
    static func yieldsToOtherWindow(_ eventWindow: NSWindow?, gameWindow: NSWindow?) -> Bool {
        guard let eventWindow, eventWindow !== gameWindow, eventWindow.isVisible else { return false }
        if eventWindow.firstResponder is NSText { return true }
        guard let id = eventWindow.identifier?.rawValue else { return false }
        return standaloneWindowIDs.contains(id)
    }

    /// 스페이스를 게임에 넘기지 않는 우리 독립 창들(창 식별자 = 각 컨트롤러의 자리 저장 키).
    ///
    /// ★ **독립 창을 새로 만들면 여기에 더해야 한다.** 이 목록이 아는 창이 "오목·설정 둘뿐"이던 동안,
    ///   미니게임 창을 띄워 둔 채 오목 대국 채팅을 치면 스페이스가 통째로 삼켜져 띄어쓰기가 안 됐다
    ///   (2026-09-17 실사용 제보). 체스 창(v0.3.44)의 입력도 같은 로컬 모니터를 지나므로 빠지면 같은 사고가
    ///   그대로 재현된다 — 빼면 빨개지는 테스트가 `V0344ChessWindowTests` 에 있다.
    @MainActor
    /// v0.3.46: **AI 리밋 창이 빠져 셋이다.** 그 창은 사라졌다(카드가 팝오버 안으로 들어왔다 —
    /// `CheckAILimitsRow.swift` 머리말). 없는 창의 식별자를 목록에 남겨 두면, 다음 사람이 그 이름으로
    /// 컨트롤러를 찾다 못 찾고 "등록이 빠졌다"로 읽는다.
    /// v0.3.54: 캐릭터 뽑기 창이 더해져 **넷**이다. 그 창은 글을 받지 않지만 [한 번 더]·[닫기]·"확률 보기" 가 키보드로도 눌린다
    /// (전체 키보드 접근 — 스페이스가 초점 단추를 누른다). 등록이 빠지면 미니게임 창을 띄워 둔 채 그 단추를 스페이스로 누를 때 게임이 삼킨다.
    /// v0.3.60: 1:1 테트리스 창이 더해져 **다섯**이다. 그 창의 스페이스는 **하드드롭**이라, 등록이 빠지면 미니게임 창을 띄워 둔 채
    /// 대결 창에서 누른 스페이스를 미니게임 모니터가 먼저 삼킨다 — 루비가 걸린 판에서 조각이 안 떨어진다.
    /// v0.3.69: 아잉 큐브 창이 더해져 **일곱**이다. 판은 끌기라 키가 적지만 [완료]·[뽑기]·[되돌리기]·확인 대화상자가
    /// 키보드로도 눌린다(전체 키보드 접근 — 스페이스가 초점 단추를 누른다). 등록이 빠지면 미니게임 창을 띄워 둔 채 [완료]를
    /// 스페이스로 누를 때 게임이 삼킨다 — 60초 차례에서 그 한 번이 시간 초과 벌칙이 된다.
    /// v0.3.66: 생일 축하 창이 더해져 **여섯**이다. 글을 받지 않지만 두 초상 · [이걸로 받을게요] · [지금 입기] 가 키보드로도 눌린다(뽑기 창과 같은 이유).
    /// 아잉 뒤집기 창이 더해져 **여덟**이다. 판은 클릭이지만 [기권]·[로비로]·판돈 창·규칙 창 단추가 키보드로도 눌린다(전체 키보드 접근).
    /// 등록이 빠지면 미니게임 창을 띄워 둔 채 그 단추를 스페이스로 누를 때 게임이 삼킨다.
    static var standaloneWindowIDs: Set<String> {
        [CheckGomokuWindowController.frameAutosaveName,
         CheckChessWindowController.frameAutosaveName,
         CheckSettingsWindowController.frameAutosaveName,
         CheckGachaWindowController.frameAutosaveName,
         CheckTetrisDuelWindowController.frameAutosaveName,
         CheckCakeGiftWindowController.frameAutosaveName,
         CheckRummyWindowController.frameAutosaveName,
         CheckReversiWindowController.frameAutosaveName,
         CheckMahjongWindowController.frameAutosaveName,
         // 1:1 길건너 창: 판이 방향키·WASD·스페이스로 뛰는 창이다. 빠지면 미니게임 창을 띄워 둔 채 이 창에서 뛸 때 미니게임 모니터가
         // 키를 먼저 삼킨다(CD/SPEC.md §9.5 #17).
         CheckCrossyDuelWindowController.frameAutosaveName,
         CheckAlkkagiWindowController.frameAutosaveName,
         CheckYutWindowController.frameAutosaveName,
         CheckTugWindowController.frameAutosaveName,
         // 언덕 드라이브 1:1 창: → · D · ← · A 페달 창이다. 빠지면 미니게임 창을 띄워 둔 채 이 창에서 밟을 때 미니게임 모니터가 먼저 삼킨다.
         CheckHillDuelWindowController.frameAutosaveName,
         // 아잉 박치기 축구 창: 판이 방향키 · 스페이스로 도는 창이다. 빠지면 미니게임 창을 띄워 둔 채 이 창에서 찰 때 미니게임 모니터가 키를 먼저 삼킨다.
         CheckBumpSoccerWindowController.frameAutosaveName,
         // 산타 보스전 창(0.4.11): 웹뷰 판이 스페이스(시작 · 던지기 · 다시 도전) · Esc(닫기)를 쓴다. 빠지면 미니게임 창을 띄워 둔 채
         // 이 창에서 누른 스페이스를 미니게임 모니터가 삼키고 숨은 미니게임 새 판까지 시작한다(입력 연결 검토 F1 · 12-22).
         SantaBossWindowController.windowIdentifier]
    }

    /// 지금 걸려 있는 모니터가 부를 동작. 창 게이트(창 가시성)를 통과했을 때 실행되는 바로 그 클로저다 —
    /// 헤드리스 검증이 합성 NSEvent 없이 "어느 화면에 묶여 있는가"를 확인하는 지점이다(합성 이벤트로는
    /// 팝오버·창이 열리지 않는다는 것을 이 저장소가 이미 겪었다).
    nonisolated(unsafe) private static var armed: (@MainActor () -> Void)?
    /// 같은 모니터가 쥔 ESC 처리기(인자 = 키가 향한 창 · 반환값 = 삼켰는가).
    nonisolated(unsafe) private static var armedEscape: (@MainActor (NSWindow?) -> Bool)?
    /// 같은 모니터가 쥔 조작 키 처리기(v0.3.38).
    nonisolated(unsafe) private static var armedStroke: (@MainActor (Stroke) -> Void)?
    /// 같은 모니터가 쥔 뛰기 처리기(v0.3.67).
    nonisolated(unsafe) private static var armedHop: (@MainActor (CrossyGame.Direction) -> Void)?
    /// 같은 모니터가 쥔 페달 처리기(2026-12-06).
    nonisolated(unsafe) private static var armedPedal: (@MainActor (PedalStroke) -> Void)?
    /// 같은 모니터가 쥔 탱크 이동 처리기(2026-12-07).
    nonisolated(unsafe) private static var armedTankKey: (@MainActor (TankStroke) -> Void)?

    #if DEBUG
    @MainActor
    static func fireForTesting() { armed?() }

    /// ESC 발화(인자 = 키가 향한 창 · 반환값 = 화면이 처리했는가 = 삼켰는가).
    /// 창을 안 주면 "키가 아직 어느 창에도 안 간 순간"과 같다 — 소유권 게이트가 있으면 거짓이 돌아온다.
    @MainActor
    @discardableResult
    static func fireEscapeForTesting(_ eventWindow: NSWindow? = nil) -> Bool { armedEscape?(eventWindow) ?? false }

    /// 조작 키 발화. 합성 NSEvent 로는 창·팝오버가 열리지 않으므로, 모니터가 **어느 화면의 클로저를 쥐고
    /// 있는가**를 이 지점으로 확인한다(`fireForTesting` 과 같은 규약).
    @MainActor
    static func fireStrokeForTesting(_ stroke: Stroke) { armedStroke?(stroke) }

    /// 뛰기 발화(v0.3.67) — `fireStrokeForTesting` 과 같은 규약.
    @MainActor
    static func fireHopForTesting(_ direction: CrossyGame.Direction) { armedHop?(direction) }

    /// 페달 발화(2026-12-06) — `fireStrokeForTesting` 과 같은 규약.
    @MainActor
    static func firePedalForTesting(_ stroke: PedalStroke) { armedPedal?(stroke) }

    /// 탱크 이동 발화(2026-12-07) — `fireStrokeForTesting` 과 같은 규약.
    @MainActor
    static func fireTankKeyForTesting(_ stroke: TankStroke) { armedTankKey?(stroke) }
    #endif
}

// MARK: - 조작 키 → 입력 (순수)

/// 조작 키 한 번을 `MiniGameInput` 에 반영하는 **순수 규칙**. 화면(@State)에서 떼어 둔 이유는 하나다 —
/// "눌린 채 판이 끝나는" 출구가 여섯이라 각 출구를 테스트가 따로 재야 하는데, SwiftUI 뷰 안의 @State 는
/// 헤드리스에서 못 두드린다.
///
/// 규칙 넷(스펙 §4):
///  ① 뗌은 게이트와 무관하게 언제나 반영한다(모니터가 이미 그렇게 부른다).
///  ② 누름은 얼어 있으면 안 센다(정지 중 스크림 뒤에서 판이 움직이면 정지가 아니다).
///  ③ 정지에 들어가면 눌림을 비운다 — 재개 뒤 계속 누르고 있어도 안 움직인다(3초 카운트다운의 취지와 맞다).
///  ④ ⌘ 를 누르는 순간 사라지는 keyUp 은 여기서 못 막는다 — 잎 뷰의 8초 그물(`TetrisKeyWatchdog`)이 맡는다.
///     언덕 페달은 그 그물을 못 쓴다(가속을 오래 밟는 것이 정상이다) — 모니터가 수식키가 눌리는 순간 페달을 놓는다
///     (`MiniGameSpaceKey.modifierCancelsPedals`).
enum MiniGameKeyLatch {
    /// 한 번의 사건을 반영한다.
    static func apply(_ stroke: MiniGameSpaceKey.Stroke, to input: inout MiniGameInput, isFrozen: Bool) {
        guard stroke.isDown else { return release(stroke.key, from: &input) }
        guard !isFrozen else { return }
        switch stroke.key {
        case .moveLeft: input.moveLeftHeld = true
        case .moveRight: input.moveRightHeld = true
        case .softDrop: input.softDropHeld = true
        case .rotateCW: input.rotateClockwiseCount &+= 1
        case .rotateCCW: input.rotateCounterClockwiseCount &+= 1
        case .hold: input.holdCount &+= 1
        }
    }

    /// 뗌. **엣지 키(회전·홀드)의 뗌은 아무 일도 하지 않는다**(멱등) — 게이트 밖에서 온 뗌도 안전해야 한다.
    static func release(_ key: MiniGameSpaceKey.GameKey, from input: inout MiniGameInput) {
        switch key {
        case .moveLeft: input.moveLeftHeld = false
        case .moveRight: input.moveRightHeld = false
        case .softDrop: input.softDropHeld = false
        case .rotateCW, .rotateCCW, .hold: break
        }
    }

    /// 페달 한 번(언덕 드라이브 · 2026-12-06). 규칙은 테트리스 눌림 키와 같다 — 뗌은 언제나, 누름은 얼어 있지 않을 때만.
    static func apply(_ stroke: MiniGameSpaceKey.PedalStroke, to input: inout MiniGameInput, isFrozen: Bool) {
        guard stroke.isDown else { return release(stroke.pedal, from: &input) }
        guard !isFrozen else { return }
        switch stroke.pedal {
        case .gas: input.gasHeld = true
        case .brake: input.brakeHeld = true
        }
    }

    /// 페달 뗌(멱등).
    static func release(_ pedal: MiniGameSpaceKey.Pedal, from input: inout MiniGameInput) {
        switch pedal {
        case .gas: input.gasHeld = false
        case .brake: input.brakeHeld = false
        }
    }

    /// 탱크 이동 한 번(2026-12-07). 규칙은 테트리스 눌림 키와 같다 — 뗌은 언제나(그 비트만 끈다), 누름은 얼어 있지 않을 때만.
    static func apply(_ stroke: MiniGameSpaceKey.TankStroke, to input: inout MiniGameInput, isFrozen: Bool) {
        guard stroke.isDown else {
            input.tankMoveBits &= ~stroke.bit
            return
        }
        guard !isFrozen else { return }
        input.tankMoveBits |= stroke.bit & 15
    }

    /// 눌린 채 판이 끝나는 **모든 출구**가 부르는 한 줄. 카운터는 건드리지 않는다(이미 지나간 사건이다).
    /// 언덕 페달 둘도 여기서 놓는다(2026-12-06) — 출구 ①~⑩ 이 전부 이 한 줄을 부르므로, 페달을 따로 놓는 자리를
    /// 출구마다 더하지 않는다(한 자리를 빠뜨리면 다음 판이 혼자 달린다).
    /// 탱크 이동도 여기서 놓는다(2026-12-07) — 출구 ①~⑩ 이 전부 이 한 줄을 부르므로 출구마다 따로 더하지 않는다
    /// (한 자리를 빠뜨리면 다음 판이 혼자 굴러간다).
    static func releaseAll(_ input: inout MiniGameInput) {
        input.moveLeftHeld = false
        input.moveRightHeld = false
        input.softDropHeld = false
        input.gasHeld = false
        input.brakeHeld = false
        input.tankMoveBits = 0
    }
}

/// 일시정지의 **맥 몫**. 순수한 전이는 코어 `MiniGamePauseState` 에 있다.
extension MiniGamePauseState {
    /// **ESC 한 번**의 전이(0.3.62). 게이트에 걸리면 `nil` 이다 — 수신처는 그때 이벤트를 **안 삼키고**
    /// 남의 창으로 흘려보낸다(그래야 그 창의 ESC, 예컨대 팝오버 닫기가 산다).
    ///
    /// 왜 뷰 클로저에서 떼어내 여기 두는가: 판정이 클로저 안에 있던 동안은 헤드리스에서 부를 수가 없어
    /// 이 게이트를 지키는 단언이 전부 **소스의 모양**(substring·순서)뿐이었다. 그래서 게이트 극성을
    /// 뒤집어도(`guard !strokeBelongsToGame`) `gameWindow` 에 nil 을 넘겨도 시험이 통째로 초록이었다 —
    /// 그 구멍으로 되살아나는 것이 바로 이 게이트가 막는 사고다(팝오버를 닫으려고 누른 ESC 가 게임 창으로
    /// 가 정지해 둔 판을 3-2-1 뒤 재개한다. 조작키는 `strokeBelongsToGame` 가 전부 막으므로 한 수도 못 두고
    /// 탑아웃 → 그 점수로 확정되고, 그 ESC 는 삼켜져 팝오버도 안 닫힌다).
    ///
    /// `nil` 인 자리 둘:
    ///   · **키가 게임 창으로 간 것이 아니다** — 남의 창·팝오버·'아직 어느 창에도 안 간 순간'. 판정은
    ///     방향키와 같은 `strokeBelongsToGame`(이벤트 창이 게임 창과 같은 객체인가 + 보이는가)이다.
    ///   · **판이 도는 중이 아니다** — 시작 전·결과 화면의 ESC 까지 먹으면 다른 화면의 취소 키를 훔친다.
    ///
    /// 셋째 가드(`next != self`)는 **오늘은 도달할 수 없다** — `isPlaying` 이 참이면 `toggled` 가 세 상태
    /// 모두에서 제자리를 안 돌려준다. 지우지 않고 두는 이유는 `toggled` 에 제자리 전이가 생기는 날
    /// "바뀌지도 않았는데 ESC 를 삼키는" 상태를 여기서 막기 위해서다. 재현 가능한 분기로 읽지 마라
    /// (그래서 위 목록에서 뺐다 — 뮤테이션을 넣어도 빨개지는 시험이 없는 것이 정상이다).
    ///
    /// 규칙은 `toggled(isPlaying:)` **한 벌**이다. 여기서 베껴 적으면 두 벌이 되어 언젠가 갈린다.
    @MainActor
    func escaped(eventWindow: NSWindow?, gameWindow: NSWindow?, isPlaying: Bool) -> MiniGamePauseState? {
        guard MiniGameSpaceKey.strokeBelongsToGame(eventWindow, gameWindow: gameWindow) else { return nil }
        guard isPlaying else { return nil }
        let next = toggled(isPlaying: isPlaying)
        guard next != self else { return nil }
        return next
    }

    /// **정지 상한을 이 게임에 거는가.** 기준은 게임 이름이 아니라 **"접었을 때 기록이 남는가"** 다 —
    /// 상한이 하는 일은 `quitRound()` 로 판을 접는 것 하나이고, 접는 결과가 게임마다 다르기 때문이다.
    /// 기록이 남는 게임에서 상한은 **점수를 건진다**(멈춰 뒀다는 이유로 토큰이 늙어 판을 통째로 잃는 것을
    /// 막는다). 기록이 안 남는 게임에서는 같은 동작이 **판을 없앤다** — 거기 걸면 돕는 게 아니라 뺏는다.
    ///
    /// 코드에서 확인한 사실(2026-10-21):
    ///   · 테트리스·플래피 — `interrupt()` 가 `phase = .result` 로 **결과를 확정**하고(TetrisGame·FlappyGame),
    ///     잎 뷰의 `onChange(of: game.phase)` 가 그 전이에서 `host.onFinished(점수)` 를 부른다 → 기록이 남는다.
    ///   · 타이밍 바 — `interrupt()` 가 `game.invalidate()` 만 한다(MiniGameTimingBar). phase 가 `.ready` 로
    ///     되돌아가고 `onFinished` 는 **안 불린다** → 남는 것이 없다(10라운드를 못 채워 애초에 점수가 없다).
    ///
    /// 그래서 타이밍 바의 정지는 상한 없이 얼어 있어도 **해롭지 않다**: 프레임 루프가 멈춰 있어 유휴 0% 는
    /// 그대로고(`TimelineView(.animation(paused:))`), 접어 봐야 건질 점수가 없으며, 라운드 토큰이 30분에
    /// 만료되면 어차피 기록되지 않는다 — 상한이 있든 없든 그 판의 결과는 '없음'으로 같고, 상한을 걸면
    /// 돌아와 이어서 끝낼 기회만 사라진다.
    ///
    /// **게임이 늘면 여기서 멈춰 서서 그 게임의 `interrupt()` 를 읽어라.** 기본 가지를 두지 않는 이유다.
    static func quittingKeepsTheScore(_ kind: MiniGameKind) -> Bool {
        switch kind {
        // 길건너 아잉이(v0.3.67)도 `interrupt()` 가 그 점수로 결과를 확정한다(CrossyGame) — 접어도 기록이 남는다.
        case .tetris, .flappy, .crossy: return true
        // 언덕 드라이브(2026-12-06)도 `HillGame.interrupt()` 가 그때까지 간 거리로 결과를 확정한다(끝 사유 .quit) — 기록이 남는다.
        case .hill: return true
        // 아잉 탱크(2026-12-07)도 `TankGame.interrupt()` 가 그때까지 깬 판으로 결과를 확정한다(엔진 `interrupt` → `.result`) — 기록이 남는다.
        case .tank: return true
        case .timingBar: return false
        }
    }
}

/// 미니게임 창의 콘텐츠. store 를 통째로 받지만 초 단위 시계(displayNow)는 읽지 않는다 — 60Hz 는 게임 잎 뷰의 TimelineView 안이다.
struct CheckMiniGameWindowView: View {
    /// 허브가 소유하는 **일시정지** 상태(v0.2.48). 순수한 전이는 코어 `MiniGamePauseState` 한 벌이다(폰 1.0.16 이 같은 것을 쓴다).
    ///
    /// 왜 허브인가: 정지 중에는 판을 못 들여다보게 캔버스를 통째로 가려야 하는데(순위표가 걸린 게임에서 멈춰 놓고
    /// 다음 기둥을 외우는 것이 이득이면 안 된다), 그 스크림을 게임마다 그리면 두 벌이 된다. 게임은 `isPaused`
    /// 한 값만 읽는다.
    ///
    /// 여기 남은 맥 몫은 아래 확장 둘이다 — ESC 판정(`NSWindow` 를 읽는다)과 상한 범위(플랫폼마다 값이 다르다).
    typealias PauseState = MiniGamePauseState

    let store: WorkTimerStore
    /// 스냅샷 전용: 초과 리스트를 ScrollView 대신 클립으로 그린다(ImageRenderer 육안 확인용). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 스냅샷 전용: 사이드바 대결 문의 '받은 신청' 점을 강제로 그린다(v0.3.69). 앱에서는 언제나 nil — 스토어의 네 사실로만 정한다.
    var previewInvites: MiniGameDuelInvites? = nil
    /// 스냅샷 전용(셋째 판): 같이 하기 줄 둘째 줄을 이것으로 그린다. 앱에서는 언제나 nil — 스토어의 받은 신청 · 판으로 만든다.
    var previewDoorLines: MiniGameDoorLines? = nil
    /// 스냅샷 전용: 아잉 탱크 판을 이 상태로 연다(2026-12-07 — 렌더가 판 소개 · 놀이 중 · 지뢰 터짐 · 판 깸 · 결과를 찍는다). 앱은 언제나 nil.
    var previewTankScreen: TankScreen? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 클릭·스페이스를 접은 입력 카운터. 게임 잎 뷰는 "늘었다"만 본다.
    @State private var input = MiniGameInput()
    /// 마우스 다운 래치 — DragGesture(minimumDistance: 0) 의 onChanged 는 누르고 있는 동안 계속 오므로 첫 호출만 입력으로 센다.
    @State private var pressLatched = false
    /// 게임 진행 중(잎 뷰가 알려 준다). 진행 중엔 [일시정지]가 보이고, **정지 중이 아닐 때만** 사이드바의 다른 게임 줄과 대결 문이 잠긴다.
    @State private var isPlaying: Bool
    @State private var pauseState: PauseState
    /// 재개 카운트다운 Task. 창이 닫히거나 interruptToken 이 오르면 반드시 cancel 한다 — 안 그러면 죽은 화면의
    /// @State 를 1초마다 두드리는 Task 가 남는다.
    @State private var resumeTask: Task<Void, Never>?
    /// 이 판에서 **누적으로** 얼어 있던 시간(`MiniGamePauseMeter`). 정지를 풀어도 0 으로 안 돌아간다 — 상한이 회당이면
    /// "4분 59초 멈춤 → 재개 → 다시 멈춤"을 반복해 벽시계를 무한히 늘릴 수 있고, 그러면 상한이
    /// 막으려던 바로 그 일(토큰이 늙어 판을 통째로 잃는 것)이 그대로 일어난다. 새 판에서만 비운다.
    /// `pauseState` 를 바꾸는 자리마다 바로 뒤에서 `notePauseClock()` 으로 알린다.
    @State private var pauseMeter = MiniGamePauseMeter()
    /// 정지 감시(v0.3.38). 너무 오래 멈춰 있으면 그 점수로 확정하고 판을 끝낸다 — 아래 `pauseLimitSeconds` 참조.
    @State private var pauseWatchdog: Task<Void, Never>?
    /// 판 도중 토큰 감시(v0.3.67 — 끝이 정해지지 않은 판만). `tokenKeeperInterval` 마다 스토어에 "토큰이 늙었으면 갈아 끼워라" 를 묻는다.
    @State private var tokenKeeper: Task<Void, Never>?
    /// 〔GGL §4-3〕 이 창에서 판이 한 번 시작됐다(진행 · 정지 · 그 판의 결과 카드) — 그동안은 그룹이 막아도 캔버스를 잠그지 않는다.
    /// 판을 접는 공통 수신처(`miniGameInterruptToken` — 창 닫힘 · 종류 전환 · [그만두기] · 로그아웃)가 내린다.
    @State private var soloRoundOpen = false
    /// 아잉 탱크의 순위 덮개(2026-12-07 — 큰 판이라 순위 칸을 접고 [순위 보기 ›] 로 연다). 판이 돌고 있으면 열기 전에 멈춘다.
    @State private var showsTankRanks: Bool

    /// 토큰 감시 간격(초). 갈아 끼우는 나이(20분)와 TTL(30분) 사이 10분 안에 스무 번 묻는다.
    static let tokenKeeperInterval: Double = 30

    /// - Parameter initialPause: **스냅샷·프리뷰 전용** 초기 정지 상태. 앱은 언제나 `.none` 으로 연다.
    ///   `.none` 이 아니면 `isPlaying` 도 참으로 시작한다 — 정지는 진행 중일 때만 가능한 상태이기 때문이다.
    init(store: WorkTimerStore, clipsOverflowInsteadOfScroll: Bool = false, initialPause: PauseState = .none,
         previewInvites: MiniGameDuelInvites? = nil, previewTankScreen: TankScreen? = nil, previewTankRanks: Bool = false,
         previewDoorLines: MiniGameDoorLines? = nil) {
        self.store = store
        self.clipsOverflowInsteadOfScroll = clipsOverflowInsteadOfScroll
        self.previewInvites = previewInvites
        self.previewDoorLines = previewDoorLines
        self.previewTankScreen = previewTankScreen
        _pauseState = State(initialValue: initialPause)
        _isPlaying = State(initialValue: initialPause.isFrozen || (previewTankScreen?.isRunning ?? false))
        _showsTankRanks = State(initialValue: previewTankRanks)
    }

    static let title = "미니게임"
    static let rankTitle = MiniGameBoardScope.today.boardTitle
    /// [역대] 판의 머리 제목(v0.3.67). 글자의 정본은 코어 `MiniGameBoardScope` 다(폰이 같은 글자를 쓴다).
    static let allTimeRankTitle = MiniGameBoardScope.allTime.boardTitle
    static let allTimeFailedCaption = "역대 순위를 불러오지 못했어요"
    /// 서버에 함수가 아직 없을 때(앱이 db push 보다 먼저 나간 창). 실패가 아니라서 [다시 시도] 를 달지 않는다.
    static let allTimeUnavailableCaption = "역대 순위는 준비 중이에요 — 곧 열려요"
    /// 바닥 상금 한 줄(셋째 판 decl-01 #4 — 액수 · 인원은 트로피 줄 말풍선 `prizeHelp`).
    static let prizeCaption = "자정에 1·2·3등 루비"
    /// 그룹 모드 바닥 한 줄(§4-4-1 #3) — 상금은 그룹 1등이 아니라 전체 순위 1·2·3등이다.
    static let globalPrizeCaption = "자정에 전체 순위 1·2·3등 루비"
    /// 5명이 안 되면 상금 줄 대신(decl-01 #4).
    static func quorumCaption(players: Int) -> String {
        players == 0 ? "\(prizeQuorum)명부터 상금" : "\(prizeQuorum)명부터 상금 · 지금 \(players)명"
    }
    /// 트로피 줄 말풍선 — 액수 · 오늘 참여 인원(인원을 모르는 판이면 nil).
    static func prizeHelp(players: Int?) -> String {
        let head = "1·2·3등 루비 \(rubyPrizes[0])·\(rubyPrizes[1])·\(rubyPrizes[2])"
        guard let players, players > 0 else { return head }
        return head + " · 오늘 \(players)명 참여"
    }
    /// 공개를 안 켠 사람에게만 서는 둘째 줄(§4-4-1 #3).
    static let optInCaption = "전체 순위 공개를 켜야 받아요"
    /// 그룹 순위 제목 — '아잉 스터디 · 오늘'(§4-4-1 #3). 범위는 [그룹|전체] 가 말하니 '그룹'은 다시 적지 않는다.
    static func groupBoardTitle(_ name: String, scope: MiniGameBoardScope) -> String {
        "\(name) · \(scope == .allTime ? "역대" : "오늘")"
    }
    /// 역대 줄 말풍선 — '10월 11일에 처음 낸 점수예요'(decl-01 #6 · 날짜 칸을 뺀 자리). 'YYYY-MM-DD' 가 아니면 nil. 시계를 읽지 않는다.
    static func firstDayHelp(_ day: String?) -> String? {
        guard let day else { return nil }
        let parts = day.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let date = Int(parts[2]), (1...12).contains(month), (1...31).contains(date)
        else { return nil }
        return "\(month)월 \(date)일에 처음 낸 점수예요"
    }
    static let emptyBoard = "아직 기록이 없어요 — 첫 기록의 주인공이 되세요"
    /// 아잉 탱크 순위 바닥(상금 없음 — 설계서 §1).
    static let tankNoPrizeCaption = "아잉 탱크는 상금 없이 순위만 겨뤄요"
    static let tankRankRuleCaption = "깬 판이 같으면 마지막 묶음 시간이 짧은 쪽이 위예요"
    static let loadingCaption = "불러오는 중…"
    static let failedCaption = "순위를 불러오지 못했어요"
    static let pauseTitle = "일시정지"
    static let resumeAction = "이어하기"
    static let quitAction = "그만두기"
    static let noRankToday = "오늘 기록 없음"
    /// 탱크 순위 덮개 닫기.
    static let tankRanksClose = "순위 닫기"

    /// 자정 상품(루비). 서버 `public.ruby_prize_amounts()` 와 **짝인 상수**다(둘 다 {20,10,5}). 숫자의 정본은 코어
    /// `MiniGamePrizePolicy` 한 벌이다(U02 · 12-18 — 폰 `GamesMiniGameText`·`RankingsText` 도 같은 값을 읽는다). 역사·바꾸는 법은 그 타입 주석.
    static let rubyPrizes = MiniGamePrizePolicy.amounts

    /// 자정 상품 정족수. 서버 `public.minigame_prize_quorum()` 과 **짝인 상수**다(둘 다 5). 정본은 `MiniGamePrizePolicy.quorum`.
    /// 서버는 지급을 막고 화면은 그 조건을 미리 알린다 — 서버 함수를 바꾸면 그 정본을 같이 바꿔야 "5명부터 지급"이 거짓말이 되지 않는다.
    static let prizeQuorum = MiniGamePrizePolicy.quorum

    var body: some View {
        // 어제 1등 카드는 [오늘] 판에만 선다 — [역대] 에서는 그 48pt 를 순위 행이 쓴다(무스크롤 9 → 10행).
        let layout = MiniGameWindowLayout.layout(hasChampionRow: showsChampionCard)
        // 맨 왼쪽이 게임 고르기 사이드바(v0.3.69), 그 오른쪽이 게임 구역(700×470 — v0.3.68 까지 창 전체였던 그대로).
        // 게임 구역은 가로 2단: 왼쪽이 게임(헤더 + 캔버스 + 하단 스트립), 오른쪽이 오늘 순위. 순위를 캔버스 **아래**에 두면 눈이
        // 세로로 멀어지고 창을 낮출 때 순위부터 잘린다("게임 창 밑에 뜨니까 보기 힘들다" — 실사용 지적).
        HStack(alignment: .top, spacing: 0) {
            gameSidebar
                .frame(width: MiniGameWindowLayout.sidebarWidth, height: MiniGameWindowLayout.contentSize.height, alignment: .top)
            Group {
                if store.miniGameKind == .tank {
                    // 아잉 탱크(2026-12-07) — 놀 때 순위 칸을 접는 **큰 판**(설계서 v0.2 §0 · 시안 mac-boxy). 순위는 덮개로 연다.
                    tankGameArea(visibleRows: layout.visibleRows)
                } else {
                    HStack(alignment: .top, spacing: MiniGameWindowLayout.columnSpacing) {
                        gameColumn(canvas: layout.canvasSize)
                            .frame(width: layout.canvasSize.width, alignment: .top)
                        rankColumn(visibleRows: layout.visibleRows)
                            .frame(width: layout.rankSize.width, alignment: .top)
                    }
                }
            }
            .padding(MiniGameWindowLayout.contentPadding)
        }
        .frame(width: MiniGameWindowLayout.contentSize.width, height: MiniGameWindowLayout.contentSize.height, alignment: .topLeading)
        // 툴팁 말풍선 레이어(v0.3.25) — 미니게임 창 루트. 캔버스·순위 열의 클리핑 바깥이다.
        .checkTooltipLayer()
        // 사람 아바타의 캐릭터 한 표(2026-09-20) — 미니게임 창 루트(오늘 순위 · 어제 1등의 아바타가 이 아래다).
        .appUserAvatarCharacters(from: store)
        .onAppear { installSpaceKey() }
        .onDisappear {
            MiniGameSpaceKey.remove()
            cancelResume()
            cancelTokenKeeper()
            // 출구 ⑧ 뷰 사라짐. ⚠️ AppKit 창은 orderOut 뒤에도 뷰가 살아 있어 이 콜백이 **안 올 수 있다**
            // (install 의 ★ 주석 — 2026-09-09 실측). 그래서 이것만 믿지 않고 아래 출구들에도 같이 건다.
            MiniGameKeyLatch.releaseAll(&input)
        }
        .onChange(of: store.miniGameInterruptToken) { _, _ in
            // 판이 끝났다(창 닫힘·로그아웃·종류 전환·[그만두기]·패널 닫기). 눌린 채 끝났어도 래치를 풀어
            // 다음 판의 첫 클릭이 먹히게 한다. 출구 ②~⑥의 **공통 수신처**다 — 토큰을 올리는 다섯 자리가
            // 전부 여기로 모인다(WorkTimerStoreMiniGame · CheckMiniGameWindow · WorkTimerStore.signOut).
            // ★ **포커스 상실은 여기로 안 온다**(0.3.62) — 그 신호는 판을 끝내지 않고 멈추므로 아래
            //   `miniGamePauseRequestToken` 수신처(출구 ⑩)가 따로 받는다. 거기를 이 자리로 합치면
            //   고치려던 제보("다른 창을 클릭하면 아예 끝나버려요")가 그대로 돌아온다.
            pressLatched = false
            isPlaying = false
            cancelResume()
            pauseState = .none
            notePauseClock()
            MiniGameKeyLatch.releaseAll(&input)
            cancelTokenKeeper()
            // 게임을 바꾸거나 판을 접으면 탱크 순위 덮개도 내린다(다음 게임 화면 위에 남지 않게).
            showsTankRanks = false
            // 〔GGL §4-3〕 판이 접혔다 — 이제 막힌 게임이면 캔버스가 자물쇠를 세운다(V0246 이 이 블록 앞 240자를 재므로 맨 끝에 둔다).
            soloRoundOpen = false
        }
        .onChange(of: store.miniGamePauseRequestToken) { _, _ in
            // 출구 ⑩ 키 상실(0.3.62). 판을 **끝내지 않고 멈춘다** — 실사용 제보 "테트리스 일시정지하고
            // 다른 창을 클릭하면 아예 끝나버려요"(0.3.61 · build 114). 자동 재개는 하지 않는다: 창이 키를
            // 되찾은 순간에 사람이 화면을 보고 있다는 보장이 없다. [이어하기] 로 3-2-1 뒤 이어서 한다.
            //
            // ★ 눌림은 판이 안 도는 화면(시작 카드 · 결과)에서도 **먼저** 비운다(2026-12-06 언덕 드라이브 검토). 키를 잃은
            //   동안의 뗌은 남의 앱으로 가서 이 로컬 모니터가 못 본다. 언덕 페달은 시작 카드에서 밟아 출발해야 해서 판이 안
            //   도는 결과 화면에서도 누름을 받는다(`wantsPedals`) — 그래서 "결과 화면에서 → 를 누른 채 마우스로 남의 창을 누름
            //   → 거기서 뗌 → 돌아와 [다시] → ← 를 눌렀다 뗌" 이면 허브에 남은 가속이 엔진에 들어가 손 뗀 차가 혼자 달렸다
            //   (⌘Tab 은 ⌘ 를 누르는 순간 `modifierCancelsPedals` 가 먼저 놓는다 — 마우스 · 다른 앱이 키를 가져가는 길이 남는다). 해제는 멱등이라
            //   도는 판이 아래에서 한 번 더 놓아도 같다. 이 줄은 정지 상태 · 정지 감시를 건드리지 않는다(아래 가드의 뜻 그대로).
            //   눌린 것이 없으면 @State 를 건드리지 않는다(`handleStroke` 와 같은 이유 — 창이 통째로 다시 그려지지 않게).
            var released = input
            MiniGameKeyLatch.releaseAll(&released)
            if released != input { input = released }
            // 할지 말지와 어디로 갈지는 순수 값이 정한다(`PauseState.resigningKey`) — 판이 안 도는 중이거나
            // 이미 `.paused` 면 nil 이고, 여기서 **더 하는 일이 없다**(특히 정지 감시를 다시 걸지 않는다).
            guard let next = pauseState.resigningKey(isPlaying: isPlaying) else { return }
            // 순서는 `togglePause` 와 **정확히 같다**: 카운트다운 Task 를 거두고 → 눌린 키를 놓고 → 상태를
            // 옮기고 → 정지 감시를 건다. 해제가 빠지면 "← 를 누른 채 다른 창을 클릭 → 손을 뗌 → 이어하기" 에서
            // 엔진이 아직 ← 를 눌린 것으로 알고 판이 왼쪽으로 붙는다(출구 ⑦ 과 같은 함정이다).
            // 이 자리는 interruptToken 을 **안 올린다** — 올리면 고치려던 바로 그 '판이 끝남'이 돌아온다.
            cancelResume()
            MiniGameKeyLatch.releaseAll(&input)
            pauseState = next
            notePauseClock()
            // `next` 는 언제나 `.paused` 다(위 순수 값의 유일한 비-nil 결과). 감시는 카드가 떠 있는 동안만 돈다.
            // 여기서는 게임 종류를 **묻지 않는다** — 범위 판정은 `armPauseWatchdog` 한 자리에 있다(수동 정지와
            // 같은 문으로 들어가야 두 길이 갈리지 않는다).
            armPauseWatchdog()
        }
    }

    // MARK: 게임 열

    @ViewBuilder
    private func gameColumn(canvas size: CGSize) -> some View {
        VStack(spacing: 0) {
            gameHeader
                .frame(height: MiniGameWindowLayout.headerHeight)
            Color.clear.frame(height: MiniGameWindowLayout.headerSpacing)
            canvasStack(size: size)
            Color.clear.frame(height: MiniGameWindowLayout.canvasFooterSpacing)
            gameFooter
                .frame(height: MiniGameWindowLayout.footerStripHeight)
            Spacer(minLength: 0)
        }
    }

    /// 헤더(32pt): 지금 고른 게임 이름 | Spacer | [일시정지](진행 중일 때만).
    private var gameHeader: some View {
        MiniGameGameHeader(
            selected: store.miniGameKind,
            isPlaying: isPlaying,
            isFrozen: pauseState.isFrozen,
            onPause: { togglePause() }
        )
    }

    /// 게임 고르기 사이드바(v0.3.69): 혼자 게임 넷(이 창에서 바뀐다) + 대결 문 다섯(각자 넓은 창을 연다 — 다섯째는 아잉 뒤집기,
    /// 넘치는 문은 같이 하기 칸 안에서 스크롤된다).
    private var gameSidebar: some View {
        MiniGameSidebar(
            selected: store.miniGameKind,
            isPlaying: isPlaying,
            isFrozen: pauseState.isFrozen,
            invites: previewInvites ?? MiniGameDuelInvites(store: store),
            onSelect: { store.selectMiniGame($0) },
            onGomoku: { store.openGomokuFromMiniGame() },
            onChess: { store.openChessFromMiniGame() },
            onTetrisDuel: { store.openTetrisDuelFromMiniGame() },
            onRummy: { store.openRummyFromMiniGame() },
            onReversi: { store.openReversiFromMiniGame() },
            onMahjong: { store.openMahjongFromMiniGame() },
            onCrossyDuel: { store.openCrossyDuelFromMiniGame() },
            onAlkkagi: { store.openAlkkagiFromMiniGame() },
            onYut: { store.openYutFromMiniGame() },
            onTug: { store.openTugFromMiniGame() },
            showsHillDuel: store.hillDuel.doorOpen,
            onHillDuel: { store.openHillDuelFromMiniGame() },
            onBumpSoccer: { store.openBumpSoccerFromMiniGame() },
            showsTankDuel: store.tankDuel.doorOpen,
            onTankDuel: { store.openTankDuelFromMiniGame() },
            clipsOverflowInsteadOfScroll: clipsOverflowInsteadOfScroll,
            soloKinds: store.visibleMiniGameKinds(isPlaying: isPlaying),
            switchHiddenDoors: store.switchHiddenDuelDoors,
            // 셋째 판 §4-4-1 #1 · #2 — 받은 신청 '민수 · 48초' · 창을 닫은 판 '대결 중'(받은 신청 점과 같은 술어에서 만든다).
            doorLines: previewDoorLines ?? MiniGameDoorLines(store: store, invites: previewInvites ?? MiniGameDuelInvites(store: store))
        )
    }

    /// 하단 스트립(32pt): 최고 기록(셋째 판 decl-01 #5 — '오늘 N위' · 조작 안내는 뺐다) | 점수를 못 올렸다는 안내(있을 때만).
    private var gameFooter: some View {
        HStack(spacing: 8) {
            Label {
                // String(...) — `Text("\(bestScore)점")` 은 LocalizedStringKey 보간이라 로캘 자리수 구분을
                // 붙여 만점에서 "최고 1,000점"이 된다. 게임 쪽 표기는 구분 없는 "1000"(총점 헤더·결과 카드)이라
                // 같은 창에서 표기가 갈린다. 통합에서 셋(여기·챔피언 카드·순위 행)을 한 표기로 맞췄다.
                // 단위는 게임마다다(2026-12-06 — 언덕은 "최고 1,985 m"). 앞 넷은 `scoreText` 가 지금 글자 그대로("최고 1000점")를 낸다.
                Text("최고 " + store.miniGameKind.scoreText(bestScore)).monospacedDigit()
            } icon: {
                Image(systemName: "trophy.fill").foregroundStyle(CheckTheme.pending)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(CheckTheme.primaryText)
            .lineLimit(1)
            // 344pt 한 줄에 "최고 99999999점"(≈96) + "오늘 N위"(≈45) + 조작 안내(테트리스 ≈200)가 같이 선다.
            // 셋 다 `minimumScaleFactor` 가 있어야 어느 하나가 통째로 잘리지 않는다 — 안내만 줄어들면
            // 조작법이 먼저 사라진다(그건 첫 판에 가장 필요한 글자다).
            .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            // 셋째 판 decl-01 #5 — '오늘 2위'(오른쪽 파란 '나' 줄) · 조작 안내(시작 카드 단추)는 뺐다. 점수를 못 올렸다는 안내만 이 자리에 선다.
            // ★ 점수를 못 올렸다는 안내는 **새 줄을 만들지 않고** 이 띠 오른쪽에 선다(v0.3.17 — 그때는 조작 안내 자리를 빌렸다).
            //   이 스트립은 32pt 고정이고 창 레이아웃이 순수 상수로 못 박혀 있다 — 줄을 더하면
            //   `MiniGameLayout` 전부를 다시 재야 한다. 셋 중 조작 안내가 제일 덜 급하고,
            //   안내가 뜨는 순간은 이미 판이 끝난 뒤라 조작법을 볼 이유도 없다.
            //   조용히 삼키지 않는 이유: 삼키면 "잘 놀았는데 순위표에 없다"가 되고 재현도 신고도 안 된다.
            if let notice = store.miniGameSubmitNotice {
                Text(notice)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.danger)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else if let brag = store.miniGameBrag, brag.kind == store.miniGameKind {
                // [자랑하기](0.4.9 · 16번 #d_T8pL8z38PPG8) — 같은 띠 오른쪽(새 줄을 만들지 않는다 — 위 주석). 실패면 까닭 + [다시 보내기].
                MiniGameBragStrip(brag: brag) { store.sendMiniGameBrag() }
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }

    // MARK: 캔버스

    private var host: MiniGameHost {
        let kind = store.miniGameKind
        return MiniGameHost(
            bestScore: store.miniGameBest(kind),
            reduceMotion: reduceMotion,
            interruptToken: store.miniGameInterruptToken,
            isPaused: pauseState.isFrozen,
            // 프레임 상한의 재료(v0.2.50). 창 컨트롤러가 창이 선 화면에서 읽어 두고, 화면을 옮기면 갱신한다.
            // `@Observable` 이라 **여기서 읽는 것만으로** 값이 바뀔 때 이 뷰가 다시 그려진다.
            refreshHz: MiniGameFrameRateMonitor.shared.refreshHz,
            // 끝난 판은 **장부를 거쳐** 올린다(v0.3.67) — 판을 접는 문(칩 전환 · 창 닫기)이 먼저 올렸으면 두 번 안 올린다.
            onFinished: { score in store.finishMiniGameLiveRound(kind: kind, score: score) },
            onPlayingChanged: { playing in
                isPlaying = playing
                // ★ 판이 **시작되는** 이 순간이 서버 토큰을 받는 자리다(v0.3.17 위조 차단).
                //   두 게임이 전부 이 한 호스트를 지나므로 배선 지점이 하나다 — 게임마다 따로 붙이면
                //   한쪽을 빠뜨렸을 때 그 게임 점수만 통째로 안 올라간다(겉으론 안 보인다).
                //   `beginMiniGameRound` 는 Task 로 띄우고 기다리지 않는다(60Hz 판을 막지 않는다).
                if playing {
                    soloRoundOpen = true
                    store.beginMiniGameRound(kind: kind)
                    // 진행 중인 판의 장부를 연다(v0.3.67 — 판을 접는 문이 잎 뷰 없이도 이 점수를 올린다).
                    store.beginMiniGameLiveRound(kind: kind)
                    // 끝이 정해지지 않은 판(길건너)은 판 도중 토큰을 갈아 끼운다 — 감시는 그 게임에서만 돈다.
                    armTokenKeeper(kind: kind)
                    // 정지 예산은 **판마다** 새로 준다(위 `pauseMeter` 주석).
                    pauseMeter = MiniGamePauseMeter()
                }
                // 판이 스스로 끝났으면(게임오버·10라운드 완주) 정지 상태도 같이 푼다 — 안 그러면 결과 화면 위에
                // 스크림이 남아 아무것도 못 누르는 창이 된다.
                if !playing {
                    cancelResume()
                    cancelPauseWatchdog()
                    cancelTokenKeeper()
                    pauseState = .none
                    notePauseClock()
                    // 출구 ① 탑아웃(자연 종료). 토큰이 **안 오르는** 자리라 공통 수신처가 못 잡는다 —
                    // 결과 카드를 보는 동안 ← 를 놓았는데 그 뗌이 반영되지 않으면 다음 판이 왼쪽으로 출발한다.
                    MiniGameKeyLatch.releaseAll(&input)
                }
            },
            onScoreChanged: { score in store.noteMiniGameLiveScore(kind: kind, score: score) }
        )
    }

    /// 캔버스 + 정지 스크림/카드. 스크림은 캔버스와 **정확히 같은 사각형**을 덮는다.
    @ViewBuilder
    private func canvasStack(size: CGSize) -> some View {
        ZStack {
            // 〔GGL v2 · 12-11〕 혼자 게임은 그룹이 막지 않는다(대표 #d_HrSigZXx2cNw) — v1 의 캔버스 잠금은 없앴다.
            switch store.miniGameKind {
            case .timingBar:
                TimingBarGameView(host: host, input: input)
            case .flappy:
                FlappyGameView(host: host, input: input)
            case .tetris:
                TetrisGameView(host: host, input: input)
            case .crossy:
                // 창이 닫혀 있으면 3D 판을 **통째로 내린다**(v0.3.67) — 창은 재사용되므로(CheckMiniGameWindow) 그대로 두면 SCNView ·
                // 2048² 그림자 맵 · 4× MSAA 버퍼 · 노드 풀이 닫힌 창 안에서 계속 산다. 다시 열면 새로 만든다(판은 닫을 때 이미 접혔다 —
                // 점수는 장부가 올렸다: `settleMiniGameLiveRound`).
                if store.isMiniGamePanelVisible {
                    CrossyGameView(host: host, input: input)
                } else {
                    CheckTheme.fieldFill
                }
            case .hill:
                // 2D Canvas 한 장이라 3D 처럼 내릴 것이 없다(타이밍 바 · 플래피 · 테트리스와 같은 줄). 잠금은 위 한 곳.
                HillGameView(host: host, input: input)
            case .tank:
                // 탱크는 이 캔버스(344×356)를 안 쓴다 — 큰 판 배치(`tankGameArea`)가 body 에서 먼저 갈린다. 이 가지는
                // switch 를 다 채우려고만 있다(닿으면 빈 바닥 — 판을 두 번 세우지 않는다).
                CheckTheme.fieldFill
            }
            if pauseState.isFrozen {
                pauseOverlay
            }
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CheckTheme.fieldFill))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
        // 캔버스가 판 위에 떠 있는 것처럼 — 창 크롬(헤더·스트립)과 층이 갈려야 "게임 화면"으로 읽힌다.
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
        .contentShape(Rectangle())
        // 마우스 **다운**에 반응한다(Button/onTapGesture 는 마우스 업 발화 — 점프 게임엔 그 지연이 곧 낙차다).
        // 커서가 밖으로 나가도 onChanged 가 계속 오므로 래치로 1회만 센다. 정지 중에는 세지 않는다 —
        // 스크림을 클릭해 점프가 되면 정지가 아니다.
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressLatched else { return }
                    pressLatched = true
                    guard !pauseState.isFrozen else { return }
                    // 누른 사건이 아니면(보조 기능이 누름을 흉내 낸 것) 0 — 그린 자리로 판정한다.
                    input.actionAt = NSApp.currentEvent.flatMap { $0.type == .leftMouseDown ? $0.timestamp : nil } ?? 0
                    input.actionCount += 1
                }
                .onEnded { _ in pressLatched = false }
        )
        // 조작 안내는 **게임별**이다 — 하드코딩하면 테트리스에서 VoiceOver 가 틀린 조작을 읽는다
        // (`MiniGameKind.controlHint` 정적 멤버는 두 잎 뷰 전용이고, 그 밖에서 쓰면 소스 계약이 빨개진다).
        .accessibilityLabel("\(store.miniGameKind.title) 캔버스 — \(store.miniGameKind.controlHint)로 조작")
    }

    /// 정지 화면: 캔버스를 **완전히 가리는** 스크림 + 카드(또는 카운트다운 숫자).
    ///
    /// 스크림이 있는 이유는 미관이 아니다 — 순위표가 걸린 게임이라 멈춰 놓고 다음 기둥을 외우는 것이 이득이 되면
    /// 안 된다. 불투명도를 낮추면(판이 비쳐 보이면) 그 이득이 되살아난다.
    private var pauseOverlay: some View {
        ZStack {
            // 바닥은 **불투명**이다. 스크림 하나(0.93)만 얹었더니 밑그림이 7% 만큼 비쳐 시작 카드의 흰 글자가
            // 그대로 읽혔다(재개 카운트다운 스냅샷에서 실측, 2026-09-10). 색조는 아래 0.93 층이 그대로 만들고,
            // 이 층은 "판을 실제로 지우는" 일만 한다 — 둘 중 하나만 있으면 가림이 반쪽이 된다.
            CheckTheme.panel
            CheckTheme.panelElevated.opacity(0.93)
            if pauseState.showsCard {
                MiniGamePauseCard(
                    subtitle: Self.pauseSubtitle(store.miniGameKind),
                    onResume: { beginResume() },
                    onQuit: { quitRound() }
                )
            } else if let remaining = pauseState.countdown {
                VStack(spacing: 4) {
                    Text("\(remaining)")
                        .font(.system(size: 68, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CheckTheme.accent)
                    Text("곧 다시 시작해요")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
        }
        .transaction { if reduceMotion { $0.animation = nil } }
    }

    /// 정지 카드 부제 — **게임마다 interrupt 의미론이 다르다.** 플래피는 그 순간 점수로 결과가 확정되고,
    /// 타이밍 바는 10라운드를 못 채웠으므로 판이 무효다. 같은 문구를 쓰면 한쪽이 거짓말이 된다.
    ///
    /// 플래피 쪽에 **숫자를 못 적는 이유**: 진행 중 점수는 잎 뷰의 @State 안이고 `MiniGameHost` 에 그것을
    /// 내보내는 문이 없다(허브는 `onFinished` 로 끝난 판만 받는다). 없는 숫자를 지어내느니 "지금까지 지나온
    /// 기둥 수"라고 적는다 — 숫자를 넣으려면 MiniGame.swift 의 호스트 계약부터 넓혀야 한다.
    static func pauseSubtitle(_ kind: MiniGameKind) -> String {
        switch kind {
        case .timingBar: return "지금 그만두면 이번 판 점수는 기록되지 않아요"
        case .flappy: return "지금 그만두면 지금까지 지나온 기둥 수가 점수로 기록돼요"
        // 테트리스는 플래피와 같은 의미론이다 — `interrupt()` 가 **그 점수로 결과를 확정**한다(무효가 아니다).
        // 그래서 "기록되지 않아요"라고 쓰면 거짓말이 된다. 숫자를 못 적는 이유는 위 주석과 같다(진행 중 점수가
        // 잎 뷰의 @State 안이고 `MiniGameHost` 에 내보내는 문이 없다).
        case .tetris: return "지금 그만두면 지금까지 쌓은 점수가 기록돼요"
        // 길건너도 같은 의미론이다(`CrossyGame.interrupt` 가 그 점수로 확정) — 점수 = 간 가장 앞 줄.
        case .crossy: return "지금 그만두면 지금까지 간 줄 수가 점수로 기록돼요"
        // 언덕도 같은 의미론이다(`HillGame.interrupt` 가 그때까지 간 거리로 확정) — 점수 = 간 거리(m).
        case .hill: return "지금 그만두면 지금까지 간 거리가 점수로 기록돼요"
        // 탱크도 같은 의미론이다(`TankGame.interrupt` 가 그때까지 깬 판으로 확정) — 점수 = 깬 판 + 묶음 시간.
        // 글은 아이폰 · 안드로이드 정지 카드(`GamesMiniGameText.pauseSubtitle(.tank)`)와 같다 — 12-08 세 기기 맞춤('지금' 없음).
        case .tank: return "그만두면 여기까지 깬 판이 기록돼요"
        }
    }

    private func installSpaceKey() {
        // 출구 ⑨ 모니터 재설치. 갈아 끼우는 사이에 도착한 뗌은 **아무도 못 받는다** —
        // 옛 모니터는 이미 떨어져 나갔고 새 모니터는 아직 안 걸렸다. 그 창을 여기서 닫는다.
        MiniGameKeyLatch.releaseAll(&input)
        MiniGameSpaceKey.install(
            // 이 화면이 살아 있고 **게임 창이 실제로 화면에 떠 있을 때만** 스페이스를 삼킨다.
            // (키 창 판정은 모니터에서 뺐다 — 창을 막 연 순간 키가 아직 안 넘어와 스페이스가 죽었다.)
            shouldConsume: { CheckMiniGameWindowController.shared.isWindowOnScreen },
            action: {
                // 정지 중 스페이스는 점프가 아니다(스크림 뒤에서 판이 움직이면 정지가 아니다).
                guard !pauseState.isFrozen else { return }
                // 탱크의 스페이스는 **지뢰**다(시작 · 결과 카드에서는 시작 — 잎 뷰가 가른다). 클릭(발사)과 다른 칸이라
                // 카운터를 나눈다(설계서 §7.1 ③).
                if store.miniGameKind == .tank {
                    // 순위 덮개가 떠 있으면 판에 안 간다(덮개 뒤로 새 판이 켜지면 안 보이는 채 맞는다 — `TankRankSheetGate` ③).
                    guard TankRankSheetGate.spaceReachesBoard(showsSheet: showsTankRanks) else { return }
                    input.tankMineCount &+= 1
                } else {
                    input.actionAt = MiniGameSpaceKey.pressedAt
                    input.actionCount += 1
                }
            },
            // ESC 는 **그 키가 실제로 게임 창으로 간 것일 때만** 받는다 — 스페이스와 달리 짝 게이트를 단다.
            // 게이트도 전이도 순수 값 하나(`PauseState.escaped`)가 정하고 여기는 배선뿐이다 — 판정이 이
            // 클로저 안에 있던 동안은 헤드리스에서 못 불러 그물이 소스의 모양밖에 못 쟀다(그 함수 머리말).
            //
            // 왜 필요한가(v0.3.62): 키를 잃으면 판을 **끝내지 않고 멈추므로** "키 없는 창에 살아 있는 정지된 판"
            // 이라는 상태가 생겼다. 위의 관대한 게이트(창 가시성 + `yieldsToOtherWindow`)는 그 상태를 못 가린다 —
            // 팝오버·할 일 보드는 identifier 가 없어 "모르는 창"으로 놓아 주므로, 거기서 **팝오버를 닫으려고**
            // 누른 ESC 가 게임 창으로 가서 정지해 둔 판을 자동 재개했다(3-2-1 뒤 60Hz 재개 → 조작키는
            // `strokeBelongsToGame` 가 전부 막아 한 수도 못 두고 탑아웃 → 그 점수로 확정). 이 수리가 못 박은
            // "자동 재개는 없다"가 ESC 한 번에 깨지고, 고치려던 제보가 다른 길로 돌아오는 자리다.
            // 게다가 그 ESC 는 삼켜져 **팝오버가 안 닫혔다**(두 번째 ESC 는 `.resuming → .paused` 로 또 삼켜진다).
            //
            // 왜 ESC 는 엄격해도 손실이 0 인가: 정지·재개는 **판이 도는 중에만** 뜻이 있고(시작 전·결과 화면의
            // ESC 는 `togglePause` 가 이미 거짓을 돌려준다), 그때 게임 창은 사용자가 보고 **클릭해 둔** 창이다.
            // 스페이스를 살린 그 관대함의 이유(창을 막 연 순간 키가 아직 안 넘어와 스페이스가 죽었다 —
            // 2026-09-09 제보)는 ESC 에 없다: 창을 막 연 그 순간에는 정지할 판이 아직 없다.
            onEscape: { eventWindow in
                // 탱크 순위 덮개가 떠 있으면 게임 창으로 간 ESC 는 **덮개를 닫는다** — 정지를 풀면 3-2-1 뒤 덮개 뒤에서 판이 돈다
                // (`TankRankSheetGate` ②). 남의 창으로 간 ESC 는 아래 게이트와 같이 흘린다.
                if TankRankSheetGate.escapeClosesSheet(
                    showsSheet: showsTankRanks,
                    belongsToGame: MiniGameSpaceKey.strokeBelongsToGame(eventWindow,
                                                                        gameWindow: CheckMiniGameWindowController.shared.currentWindow)) {
                    showsTankRanks = false
                    return true
                }
                guard let next = pauseState.escaped(eventWindow: eventWindow,
                                                    gameWindow: CheckMiniGameWindowController.shared.currentWindow,
                                                    isPlaying: isPlaying)
                else { return false }
                applyPause(next)
                return true
            },
            gameWindow: { CheckMiniGameWindowController.shared.currentWindow },
            // 방향·회전·홀드는 **테트리스가 도는 동안에만** 받는다. 다른 게임에서 받으면 쓰지도 않을 키를
            // 삼켜 다른 창의 커서를 훔친다(얻는 것이 0 인 위험이다).
            wantsStrokes: { store.miniGameKind == .tetris && isPlaying && !pauseState.isFrozen },
            onStroke: { handleStroke($0) },
            // 뛰기 키는 **길건너 아잉이가 고른 동안만** 받는다(다른 게임에서 받으면 쓰지도 않을 키를 삼킨다).
            // 판이 도는 중이 아니어도 받는다 — 시작 카드에서 방향키로 바로 시작한다(결과 화면의 방향키는 엔진이 무시한다).
            // 얼어 있으면 안 받는다 — 스크림 뒤에서 판이 뛰면 정지가 아니다(그 키는 남의 창 몫으로 흘러간다).
            wantsHops: { store.miniGameKind == .crossy && !pauseState.isFrozen },
            onHop: { handleHop($0) },
            // 페달은 **언덕 드라이브를 고른 동안만** 받는다. 판이 도는 중이 아니어도 받는다 — 시작 카드에서 → 를 밟으면
            // 바로 출발한다(결과 화면의 페달은 엔진이 무시한다 — [다시] 는 스페이스·클릭). 얼어 있으면 안 받는다.
            wantsPedals: { store.miniGameKind == .hill && !pauseState.isFrozen },
            onPedal: { handlePedal($0) },
            // 탱크 이동은 **탱크를 고른 동안만** 이 가지로 온다. 누름은 판이 돌고 얼어 있지 않을 때만 받는다(시작 카드의 W 는
            // 판을 켜지 않는다 — 켜는 길은 클릭 · 스페이스). 뗌은 언제나 온다(모니터 ★★).
            tankSelected: { store.miniGameKind == .tank },
            wantsTankKeys: { store.miniGameKind == .tank && isPlaying && !pauseState.isFrozen },
            onTankKey: { handleTankKey($0) }
        )
    }

    /// 모니터가 준 탱크 이동 누름/뗌. 규칙은 `MiniGameKeyLatch`(순수)에 있고 여기는 배선뿐이다 — 바뀐 게 없으면 `input` 에
    /// 손대지 않는다(`handleStroke` 와 같은 이유: 남의 창에서 온 뗌 · 수식키 놓기가 이 창을 통째로 다시 그리지 않게).
    private func handleTankKey(_ stroke: MiniGameSpaceKey.TankStroke) {
        var next = input
        MiniGameKeyLatch.apply(stroke, to: &next, isFrozen: pauseState.isFrozen)
        guard next != input else { return }
        input = next
    }

    // MARK: 아잉 탱크 구역(2026-12-07)

    /// 큰 판 구역(672 × 442): 머리글 + [판 상자 | 상태 칸]. 순위는 덮개(`tankRankSheet`)로 연다.
    private func tankGameArea(visibleRows: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                gameHeader
                    .frame(height: MiniGameWindowLayout.headerHeight)
                Color.clear.frame(height: MiniGameWindowLayout.headerSpacing)
                tankStack
            }
            .frame(width: MiniGameWindowLayout.innerSize.width, height: MiniGameWindowLayout.innerSize.height, alignment: .top)
            if showsTankRanks {
                tankRankSheet(visibleRows: visibleRows)
            }
        }
        .frame(width: MiniGameWindowLayout.innerSize.width, height: MiniGameWindowLayout.innerSize.height, alignment: .topLeading)
    }

    /// 탱크 판 + 상태 칸. 정지 스크림은 **판 상자와 같은 사각형**을 덮는다(상태 칸은 판을 보여 주지 않으니 그대로 둔다).
    private var tankStack: some View {
        TankGameView(
            host: host,
            input: input,
            checkpoint: store.tankCheckpoint,
            // 〔GGL v2 · 12-11〕 혼자 게임은 그룹이 막지 않는다 — 시작 카드 잠금 자리(TankScreen `blocked`)는 늘 비운다.
            blockReason: nil,
            side: tankSideInfo,
            onCheckpoint: { store.noteTankCheckpoint($0) },
            onShowRanks: { openTankRanks() },
            initialScreen: previewTankScreen
        )
        .overlay(alignment: .topLeading) {
            if pauseState.isFrozen {
                pauseOverlay
                    .frame(width: TankMacLayout.boardBoxSize.width, height: TankMacLayout.boardBoxSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .frame(width: TankMacLayout.areaSize.width, height: TankMacLayout.areaSize.height, alignment: .topLeading)
    }

    /// 상태 칸 아래쪽 글(오늘 순위 · 최고 · 제출 안내).
    private var tankSideInfo: TankSideInfo {
        // 최고는 허브의 `bestScore`(로컬 · 오늘 내 행 · 역대 내 행 중 큰 쪽) — 순위 칸과 같은 숫자를 쓴다.
        let best = bestScore
        return TankSideInfo(
            rankLine: myRank.map { "오늘 \($0)위" } ?? Self.noRankToday,
            hasRank: myRank != nil,
            bestLine: TankSideInfo.bestLine(best),
            notice: store.miniGameSubmitNotice
        )
    }

    /// [순위 보기 ›] — 판이 돌고 있으면 **먼저 멈춘다**(덮개 뒤에서 판이 돌면 안 된다). 닫아도 저절로 재개하지 않는다(이어하기는 사람 몫).
    /// 3-2-1(`.resuming`) 중이어도 멈춘다(`TankRankSheetGate` ① — 전에는 `isFrozen` 이라 그냥 열려 카운트다운이 덮개 뒤에서 끝났다).
    /// 버튼 · ESC 와 같은 적용 함수(`applyPause`)를 밟는다.
    private func openTankRanks() {
        if let next = TankRankSheetGate.pauseOnOpen(isPlaying: isPlaying, pause: pauseState) { applyPause(next) }
        showsTankRanks = true
    }

    /// 순위 덮개 — 게임 구역 오른쪽에 순위 열(314)을 그대로 세운다. 바깥(흐린 판)을 누르거나 [닫기] 로 내린다.
    private func tankRankSheet(visibleRows: Int) -> some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(0.40)
                .contentShape(Rectangle())
                .onTapGesture { showsTankRanks = false }
            rankColumn(visibleRows: visibleRows)
                .frame(width: MiniGameWindowLayout.rankWidth, height: MiniGameWindowLayout.innerSize.height, alignment: .top)
                .padding(.horizontal, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CheckTheme.panel))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
                .overlay(alignment: .topLeading) {
                    Button { showsTankRanks = false } label: {
                        Label(Self.tankRanksClose, systemImage: "xmark")
                            .labelStyle(.iconOnly)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(CheckTheme.primaryText)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(CheckTheme.panelElevated))
                            .overlay(Circle().stroke(CheckTheme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .offset(x: -11, y: -6)
                    .accessibilityLabel(Self.tankRanksClose)
                }
                .shadow(color: .black.opacity(0.4), radius: 14, y: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// 모니터가 준 페달 누름/뗌. 규칙은 `MiniGameKeyLatch`(순수)에 있고 여기는 배선뿐이다 — 바뀐 게 없으면 `input` 에
    /// 손대지 않는다(`handleStroke` 와 같은 이유: 남의 창에서 온 뗌이 이 창을 통째로 다시 그리지 않게).
    private func handlePedal(_ stroke: MiniGameSpaceKey.PedalStroke) {
        var next = input
        MiniGameKeyLatch.apply(stroke, to: &next, isFrozen: pauseState.isFrozen)
        guard next != input else { return }
        input = next
    }

    /// 모니터가 준 뛰기 한 번. **누른 순서 그대로** 적는다(`MiniGameInput.recordHop`) — 잎 뷰는 `hops(since:)` 로
    /// 그 사이 누른 것을 순서대로 받는다(한 프레임에 둘이 와도 접히지 않는다).
    private func handleHop(_ direction: CrossyGame.Direction) {
        guard !pauseState.isFrozen else { return }
        input.recordHop(direction)
    }

    /// 모니터가 준 조작 키 한 번. 규칙은 `MiniGameKeyLatch`(순수)에 있고 여기는 배선뿐이다.
    ///
    /// **바뀐 게 없으면 `input` 에 손대지 않는다.** `&input` 로 넘기는 것만으로 `@State` 의 setter 가 불려
    /// 이 창이 통째로 다시 그려진다(같은 값 대입도 관찰자를 깨우는 그 성질 — `MiniGameFrameRateMonitor.update`
    /// 에 같은 근거가 있다). 뗌은 **게이트 밖에서도** 오므로(다른 창에서 화살표를 뗄 때) 그대로 두면
    /// 남의 창 키 조작이 이 창의 렌더를 부른다. 그래서 사본에 적용해 보고 달라졌을 때만 대입한다.
    private func handleStroke(_ stroke: MiniGameSpaceKey.Stroke) {
        var next = input
        MiniGameKeyLatch.apply(stroke, to: &next, isFrozen: pauseState.isFrozen)
        guard next != input else { return }
        input = next
    }

    // MARK: 일시정지 전이

    /// [일시정지] 버튼 · [이어하기] 가 여기로 온다. 반환값은 "화면이 실제로 처리했는가"다.
    /// ESC 는 **여기로 오지 않는다** — 소유권 게이트가 더 붙어야 해서 `PauseState.escaped` 를 거쳐
    /// 곧장 `applyPause` 로 간다(규칙은 같은 `toggled` 한 벌을 쓴다).
    @discardableResult
    private func togglePause() -> Bool {
        let next = pauseState.toggled(isPlaying: isPlaying)
        guard next != pauseState else { return false }
        applyPause(next)
        return true
    }

    /// 정해진 다음 상태를 화면에 **옮긴다.** 어디로 갈지는 순수 값이 정하고(`toggled` · `escaped`),
    /// 여기는 @State 와 Task 를 그 결과에 맞추는 일만 한다 — [일시정지] 버튼과 ESC 가 **같은 순서**를
    /// 밟게 하는 한 자리다(순서를 두 벌로 적으면 한쪽만 고쳐진 채 남는다).
    private func applyPause(_ next: PauseState) {
        cancelResume()
        // 출구 ⑦ 일시정지 — **토큰을 안 올리는 자리라 공통 수신처가 못 잡는다**(직접 확인: 이 함수 전문에
        // `store.miniGameInterruptToken` 이 한 번도 없다). 여기를 빠뜨리면 "← 를 누른 채 ESC → 손을 뗌 →
        // 재개" 에서 엔진이 아직 ← 를 눌린 것으로 알고 판이 왼쪽으로 붙는다. 재개 뒤 계속 누르고 있어도
        // 안 움직이는 것은 의도다(3초 카운트다운으로 리듬 이득을 없애는 그 결정과 같은 결).
        MiniGameKeyLatch.releaseAll(&input)
        if case .resuming = next {
            beginResume()
        } else {
            pauseState = next
            notePauseClock()
        }
        // 정지 감시는 **카드가 떠 있는 동안만** 돈다. 카운트다운(`resuming`) 동안은 끊지 않지만 그 3초도 시계에는
        // 쌓인다(`MiniGamePauseMeter`). 재개 취소로 다시 `.paused` 가 되면 여기서 새로 걸리고, 이미 넘었으면 바로 접는다.
        if case .paused = pauseState { armPauseWatchdog() } else { cancelPauseWatchdog() }
    }

    /// 재개: 스크림은 그대로 두고 숫자만 3 → 2 → 1 로 내린다.
    private func beginResume() {
        cancelResume()
        cancelPauseWatchdog()
        // [이어하기] 를 눌렀어도 이미 넘었으면 풀어 주지 않고 그 점수로 접는다(폰 `applyPause` 와 같다).
        // 감시는 1초마다 보므로 그 사이에 넘은 판이 여기로 올 수 있다.
        if isPlaying, PauseState.quittingKeepsTheScore(store.miniGameKind), pauseMeter.isOver() {
            quitRound()
            return
        }
        pauseState = .resuming(PauseState.countdownStart)
        notePauseClock()
        resumeTask = Task { @MainActor in
            while true {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                guard case .resuming = pauseState else { return }
                pauseState = pauseState.steppedDown()
                notePauseClock()
                if pauseState == .none { return }
            }
        }
    }

    private func cancelResume() {
        resumeTask?.cancel()
        resumeTask = nil
    }

    /// 정지 감시를 건다(멱등 — 이미 걸려 있으면 갈아 끼운다). 거는 범위는 **접었을 때 기록이 남는 게임**
    /// 이다(`PauseState.quittingKeepsTheScore` — 왜 그 기준인지는 거기 적어 뒀다).
    ///
    /// 0.3.61 까지는 `guard store.miniGameKind == .tetris` 였다. 그 전제("두 기존 게임은 한 판이 짧아 이 여유를
    /// 쓸 일이 없다")는 **v0.3.62 의 자동 정지가 무너뜨렸다** — 이제 플래피도 다른 창을 클릭하는 것만으로
    /// 정지에 들어가므로, 테트리스에만 남기면 플래피의 판이 **무기한 정지**로 남고 30분 뒤 돌아와 이어해도
    /// 라운드 토큰이 서버 TTL 을 넘겨 `token_expired` 로 거절된다(= 0.3.61 이 포커스 상실 때 해 주던
    /// '그 점수로 확정'이 플래피에서 사라진다). 그렇다고 가드를 **통째로 걷으면** 범위가 한 칸 넓어져
    /// 타이밍 바의 **수동 정지**까지 5분에 잘리는데, 거기서는 접어도 남는 것이 없어 상한이 '점수를 건진다'가
    /// 아니라 '판을 없앤다'로 뒤집힌다 — 0.3.61 에는 없던 손해다. 그래서 이름이 아니라 **기록이 남는가**로 가른다.
    ///
    /// 상한에서 `quitRound()` 로 접는 길은 [그만두기]와 같고, 그 결과(그 점수로 확정)는 0.3.61 이 포커스
    /// 상실 때 하던 것과 정확히 같다 — 되돌리는 것이지 새로 만드는 것이 아니다.
    ///
    /// **상한이 사는 경우는 "앱이 켜진 채 5분이 지난" 경우뿐이다.** 1초씩 자는 Task 라 프로세스가 죽으면
    /// 같이 죽는다 — 자동 정지 뒤 5분 안에 ⌘Q 하면 그 판 점수는 어디에도 안 남는다(0.3.61 은 포커스를 잃는
    /// 그 클릭 자체로 즉시 확정했으니 거기서는 남았다). 종료 시 저장은 이 수리의 범위 밖이다.
    private func armPauseWatchdog() {
        cancelPauseWatchdog()
        // 접어도 기록이 안 남는 게임에는 안 건다 — 거는 순간 상한이 점수를 건지는 장치가 아니라 판을
        // 없애는 장치가 된다(위 머리말 · `PauseState.quittingKeepsTheScore`).
        guard PauseState.quittingKeepsTheScore(store.miniGameKind) else { return }
        // 1초마다 판 누적(`pauseMeter`)을 본다. **남은 시간이 아니라 쓴 시간을 누적**하므로, 정지를 풀었다 다시
        // 걸어도 시계가 처음부터 가지 않는다(시계는 판 단위로 산다).
        pauseWatchdog = Task { @MainActor in
            while !pauseMeter.isOver() {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                // 그 사이 이어하기·그만두기·판 종료가 있었으면 아무것도 하지 않는다(누적은 남긴다).
                guard case .paused = pauseState, isPlaying else { return }
            }
            quitRound()
        }
    }

    /// 방금 바뀐 `pauseState` 를 정지 시계에 알린다. 상태를 바꾸는 자리마다 바로 뒤에서 부른다.
    private func notePauseClock() {
        pauseMeter.observe(pauseState)
    }

    private func cancelPauseWatchdog() {
        pauseWatchdog?.cancel()
        pauseWatchdog = nil
    }

    /// 판 도중 토큰 감시를 건다(멱등). 갈아 끼우지 않는 게임(`roundTokenMidRunRefreshSeconds == nil`)에는 안 건다.
    /// 판이 끝나면(`!playing`) · 판이 접히면(interruptToken) · 화면이 사라지면 거둔다. 정지 중에도 돈다 — 멈춰 둔 동안에도 TTL 은 흐른다.
    private func armTokenKeeper(kind: MiniGameKind) {
        cancelTokenKeeper()
        guard kind.roundTokenMidRunRefreshSeconds != nil else { return }
        tokenKeeper = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.tokenKeeperInterval))
                guard !Task.isCancelled, isPlaying else { return }
                store.keepMiniGameRoundTokenFresh(kind: kind)
            }
        }
    }

    private func cancelTokenKeeper() {
        tokenKeeper?.cancel()
        tokenKeeper = nil
    }

    /// [그만두기]. 스토어의 `abortMiniGameRound()` 가 토큰을 올려 잎 뷰의 판을 끝낸다(플래피는 그 점수로 확정,
    /// 타이밍 바는 무효). 사이드바 잠금도 함께 풀린다.
    private func quitRound() {
        cancelResume()
        cancelPauseWatchdog()
        pauseState = .none
        notePauseClock()
        isPlaying = false
        // 출구 ⑥ [그만두기]. 아래 `abortMiniGameRound()` 가 토큰을 올려 공통 수신처도 지나가지만,
        // **여기서도 푼다** — 토큰을 올리는 쪽이 스토어라 그 구현이 바뀌면(예: 이미 끝난 판이면 안 올림)
        // 이 출구만 조용히 뚫린다. 해제는 멱등이라 두 번 불러도 값이 같다.
        MiniGameKeyLatch.releaseAll(&input)
        store.abortMiniGameRound()
    }

    // MARK: 순위 열 — [오늘 | 역대] (v0.3.67 에 역대가 붙었다)

    private var myUserID: String? { store.session?.userID }

    /// 순위 열이 [역대] 를 보고 있는가. 어제 1등 카드·상금 안내는 [오늘] 판에만 있다.
    private var showsAllTime: Bool { store.miniGameBoardScope == .allTime }

    /// 어제 1등 카드를 세우는가 — [오늘] 판이고 어제 1등이 있을 때만. 레이아웃(무스크롤 행수)도 이 값 하나를 읽는다.
    private var showsChampionCard: Bool { !showsAllTime && store.miniGameYesterdayWinner != nil }

    /// 내 오늘 순위(1부터). 순위 밖/없음이면 nil.
    private var myRank: Int? {
        guard let me = myUserID, let index = store.miniGameBoard.firstIndex(where: { $0.userID == me }) else { return nil }
        return index + 1
    }

    /// 내 최고 점수. 로컬 캐시 · 오늘 내 행 · 역대 내 행 중 가장 큰 쪽이다 — 순위 응답이 로컬을 올리기 전 첫 프레임에도
    /// "최고 0점 · 오늘 953점" 같은 모순을 그리지 않는다.
    private var bestScore: Int {
        let today = myUserID.flatMap { me in store.miniGameBoard.first { $0.userID == me } }
        let allTime = myUserID.flatMap { me in store.miniGameAllTimeBoard.first { $0.userID == me } }
        return max(store.miniGameBest(store.miniGameKind), today?.bestScore ?? 0, allTime?.bestScore ?? 0)
    }

    /// 오늘 참여 인원(= 순위 행 수). 정족수 안내의 분자다.
    private var players: Int { store.miniGameBoard.count }

    /// 지금 보는 판이 상금을 겨루는 판인가 — 옛 판(범위 단추 없음) · [전체] 판. [그룹] 판의 인원은 상금 정족수와 다른 수라 말하지 않는다.
    private var boardIsPrizeBoard: Bool { !store.showsRankScopePicker || store.rankScope == .global }

    /// 바닥 한 줄(셋째 판 decl-01 #4 · §4-4-1 #3). 5는 서버 `minigame_prize_quorum()` 과 짝인 상수다(위 `prizeQuorum`).
    /// 스위치를 안 켜 [전체] 판이 빈 사람에게는 정족수를 말하지 않는다(빈 판은 서버가 비운 것이라 인원이 아니다).
    private var prizeLine: String {
        let base = store.showsRankScopePicker ? Self.globalPrizeCaption : Self.prizeCaption
        guard boardIsPrizeBoard, !store.rankScopeNeedsOptIn(.minigame), store.miniGameBoardLoaded, players < Self.prizeQuorum else { return base }
        return Self.quorumCaption(players: players)
    }

    /// '전체 순위 공개를 켜야 받아요 [켜기]' — 그룹 모드이고 내 전체 스위치가 꺼졌다고 서버가 말했을 때만. [전체] 판이 이미 빈 줄에서
    /// [켜기]를 세운 때는 두 번 세우지 않는다.
    private var showsOptInLine: Bool {
        store.showsRankScopePicker && store.rankGlobalSwitch(.minigame) == false && !store.rankScopeNeedsOptIn(.minigame)
    }

    /// 순위 머리 제목 — 그룹 판이면 '아잉 스터디 · 오늘', 아니면 '오늘 순위' · '역대 순위'.
    private var rankTitle: String {
        if store.showsRankScopePicker, store.rankScope == .group, store.currentTeamID != nil, let name = store.selectedGroup?.name,
           !name.isEmpty {
            return Self.groupBoardTitle(name, scope: store.miniGameBoardScope)
        }
        return store.miniGameBoardScope.boardTitle
    }

    @ViewBuilder
    private func rankColumn(visibleRows: Int) -> some View {
        // 머리글 높이·그 아래 간격은 게임 열과 **같은 상수**를 쓴다 — 두 단의 본문 윗변이 정확히 같은 줄에서 시작한다.
        VStack(spacing: 0) {
            rankHeader
                .frame(height: MiniGameWindowLayout.headerHeight)
            Color.clear.frame(height: MiniGameWindowLayout.headerSpacing)
            if showsChampionCard, let winner = store.miniGameYesterdayWinner {
                MiniGameChampionCard(winner: winner, kind: store.miniGameKind)
                    .frame(height: MiniGameWindowLayout.championHeight)
                Color.clear.frame(height: MiniGameWindowLayout.championSpacing)
            }
            rankList(visibleRows: visibleRows)
            Spacer(minLength: MiniGameWindowLayout.prizeSpacing)
            // 바닥 띠는 두 판 모두 **같은 크기의 카드**다 — 하나만 비우면 게임 열 하단 스트립과 한 띠로 안 읽힌다.
            Group {
                if showsAllTime {
                    allTimeFooter
                } else if store.miniGameKind == .tank {
                    // 아잉 탱크는 상금이 없다(설계서 §1 '상금 없음') — 루비 안내를 그대로 두면 거짓말이 된다.
                    tankNoPrizeFooter
                } else {
                    prizeFooter
                }
            }
            .frame(height: MiniGameWindowLayout.prizeHeight)
            // 게임 열의 하단 스트립과 **같은 줄**에서 끝난다.
            Color.clear.frame(height: MiniGameWindowLayout.footerBaselineGap)
        }
    }

    /// 머리글(32pt): 제목("오늘 순위" / 그룹이면 "아잉 스터디 · 오늘") + [그룹 | 전체](그룹 모드) + [오늘 | 역대] 전환.
    /// 셋째 판 decl-01 #1 — 인원 칩은 뺐다(인원은 바닥 트로피 줄 말풍선).
    private var rankHeader: some View {
        HStack(spacing: 6) {
            Text(rankTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            if store.showsRankScopePicker {
                // 그룹 개편(RK-01): [그룹 | 전체] 범위(머리글 폭을 늘리지 않는다). legacy 엔 없다.
                RankScopePicker(selected: store.rankScope) { store.selectRankScope($0) }
            }
            MiniGameBoardScopePicker(selected: store.miniGameBoardScope) { scope in
                store.selectMiniGameBoardScope(scope)
            }
        }
    }

    /// 바닥 안내 한 줄(셋째 판 decl-01 #4 · §4-4-1 #3): '자정에 1·2·3등 루비'(그룹 모드는 '자정에 전체 순위 1·2·3등 루비').
    /// 액수 · 인원은 트로피 줄에 마우스를 올리면. 공개를 안 켠 사람에게만 둘째 줄 '전체 순위 공개를 켜야 받아요 [켜기]'.
    /// 게임 열의 하단 스트립과 **같은 카드 처리**다(테두리 있는 fieldFill) — 한쪽만 맨 텍스트면
    /// 두 단의 바닥이 하나의 띠로 읽히지 않는다(2026-09-10 지적).
    private var prizeFooter: some View {
        footerCard {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Label {
                        Text(prizeLine).monospacedDigit()
                    } icon: {
                        Image(systemName: "trophy.fill").foregroundStyle(CheckTheme.pending)
                    }
                    .modifier(MiniGameSidebarHelp(text: Self.prizeHelp(players: boardIsPrizeBoard ? players : nil)))
                    if showsOptInLine {
                        Label {
                            Text(Self.optInCaption)
                        } icon: {
                            Image(systemName: "person.2.fill").foregroundStyle(CheckTheme.secondaryText)
                        }
                    }
                }
                Spacer(minLength: 4)
                if showsOptInLine {
                    let turningOn = store.groupRank.switchInFlight.contains(RankBoardKind.minigame.rawValue)
                    GroupSmallButton(title: turningOn ? "…" : GroupRankCopy.turnOn, prominent: true, enabled: !turningOn) {
                        Task { @MainActor in await store.setGlobalRankVisibility(.minigame, on: true) }
                    }
                }
            }
        }
    }

    /// 아잉 탱크 [오늘] 판의 바닥 안내(2줄 — 같은 카드 크기). 상금이 없는 게임이라 루비 · 정족수 대신 순위가 무엇으로 갈리는지를 쓴다.
    private var tankNoPrizeFooter: some View {
        footerCard {
            Label {
                Text(Self.tankNoPrizeCaption)
            } icon: {
                Image(systemName: "flag.checkered").foregroundStyle(CheckTheme.accent)
            }
            Label {
                Text(Self.tankRankRuleCaption)
            } icon: {
                Image(systemName: "timer").foregroundStyle(CheckTheme.secondaryText)
            }
        }
    }

    /// [역대] 판의 바닥 — 셋째 판 decl-01 #7 에서 풀이 두 줄('사람마다 가장 높은 점수 하나만 …' · '날짜는 …')을 뺐다(날짜 칸이 없어져
    /// 풀이도 필요 없다). 자리는 비워 둔다 — 목록 높이 · 게임 열 바닥 줄이 판을 바꿔도 안 움직이게.
    private var allTimeFooter: some View {
        Color.clear
    }

    /// 바닥 카드 껍데기 — 두 판의 안내가 **같은 글꼴·여백·테두리**를 쓰게 한 벌로 둔다.
    private func footerCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            content()
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }

    /// 지금 보는 판의 행 수.
    private var boardCount: Int {
        return showsAllTime ? store.miniGameAllTimeBoard.count : store.miniGameBoard.count
    }

    private var rowCount: Int { max(1, boardCount) }

    @ViewBuilder
    private func rankList(visibleRows: Int) -> some View {
        let capHeight = MiniGameWindowLayout.listHeight(rows: visibleRows)
        if rowCount <= visibleRows {
            // 셋째 판 decl-01 #3 — 번호만 있는 빈 자리 줄을 그리지 않고 아래를 비워 둔다(오늘 · 역대 같음).
            rows(placeholders: 0).frame(maxWidth: .infinity, alignment: .top)
        } else if clipsOverflowInsteadOfScroll {
            // 스냅샷 전용: ImageRenderer 는 ScrollView 안쪽을 못 그린다(다른 패널과 같은 우회).
            rows(placeholders: 0).frame(maxWidth: .infinity, alignment: .top)
                .frame(height: capHeight, alignment: .top)
                .clipped()
                .mask(overflowFade)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                rows(placeholders: 0).frame(maxWidth: .infinity)
            }
            .frame(height: capHeight)
            // 아래가 더 있다는 유일한 단서가 macOS 오버레이 스크롤바면 정지 화면에서는 아무 단서도 없다.
            // 마지막 행을 페이드로 지워 "이어진다"를 그림으로 말한다.
            .mask(overflowFade)
        }
    }

    /// 목록이 넘칠 때 아래쪽을 흐리는 마스크. 잘린 행이 페이드로 사라지면 스크롤바 없이도 계속됨이 보인다.
    private var overflowFade: LinearGradient {
        LinearGradient(
            stops: [.init(color: .black, location: 0),
                    .init(color: .black, location: 0.88),
                    .init(color: .black.opacity(0.05), location: 1)],
            startPoint: .top, endPoint: .bottom
        )
    }

    @ViewBuilder
    private func rows(placeholders visibleRows: Int) -> some View {
        VStack(spacing: MiniGameWindowLayout.rowSpacing) {
            if boardCount == 0, store.showsRankScopePicker,
               let note = RankScopeHeader(store: store, board: .minigame).emptyNote {
                // 그룹 개편(RK-01 · §13-6 H): 개인의 [그룹] 판 · 스위치를 안 켠 [전체] 판은 '왜 비었는가'를 먼저 말한다.
                RankScopeEmptyRow(header: RankScopeHeader(store: store, board: .minigame), note: note)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: MiniGameWindowLayout.rowHeight * 1.5, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
            } else if boardCount == 0 {
                HStack(spacing: 8) {
                    Text(showsAllTime ? allTimeEmptyText : emptyText)
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if showsAllTime {
                        if store.miniGameAllTimeFailed, !store.miniGameAllTimeLoaded {
                            MiniGameRetryButton { store.loadMiniGameAllTimeBoard() }
                        }
                    } else if store.miniGameBoardFailed, !store.miniGameBoardLoaded {
                        MiniGameRetryButton { store.loadMiniGameBoard() }
                    }
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: MiniGameWindowLayout.rowHeight * 1.5, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
            } else if showsAllTime {
                ForEach(Array(store.miniGameAllTimeBoard.enumerated()), id: \.element.id) { index, entry in
                    // 오늘 행과 **같은 행 뷰**다(배지·아바타·이름·"나" 칩·우측 점수). 다른 것은 점수 앞의 작은 날짜("9/13") 하나.
                    MiniGameRankRow(
                        rank: index + 1,
                        entry: entry.rankRowEntry,
                        center: entry.center,
                        isMe: myUserID != nil && entry.userID == myUserID,
                        // 셋째 판 decl-01 #6 — 날짜 칸을 뺐다. 그 줄에 마우스를 올리면 '10월 11일에 처음 낸 점수예요'.
                        help: Self.firstDayHelp(entry.day),
                        kind: store.miniGameKind
                    )
                        .frame(height: MiniGameWindowLayout.rowHeight)
                }
            } else {
                ForEach(Array(store.miniGameBoard.enumerated()), id: \.element.id) { index, entry in
                    // 내 행에도 단다(토큰 순위판·리그와 같은 규약).
                    MiniGameRankRow(
                        rank: index + 1,
                        entry: entry,
                        center: entry.center,
                        isMe: myUserID != nil && entry.userID == myUserID,
                        kind: store.miniGameKind
                    )
                        .frame(height: MiniGameWindowLayout.rowHeight)
                }
            }
        }
    }

    /// 빈 목록 문구: 실패 → 실패 문구, 로드 전 진행중 → 불러오는 중, 로드 성공 → 아직 없음.
    private var emptyText: String {
        if store.miniGameBoardFailed, !store.miniGameBoardLoaded { return Self.failedCaption }
        if !store.miniGameBoardLoaded { return Self.loadingCaption }
        return Self.emptyBoard
    }

    /// [역대] 빈 목록 문구: 실패 → 실패 문구, 서버 준비 전 → 준비 중, 로드 전 → 불러오는 중, 로드 성공 → 아직 없음.
    private var allTimeEmptyText: String {
        if store.miniGameAllTimeFailed, !store.miniGameAllTimeLoaded { return Self.allTimeFailedCaption }
        if store.miniGameAllTimeUnavailable { return Self.allTimeUnavailableCaption }
        if !store.miniGameAllTimeLoaded { return Self.loadingCaption }
        return Self.emptyBoard
    }
}

// MARK: - 메달 색

/// 1·2·3위 배지 색. 색만으로 정보를 주지 않게 배지 안에는 **언제나 숫자**가 있다(색은 보조 신호다).
private enum MiniGameMedal {
    static let gold = Color(red: 1.00, green: 0.824, blue: 0.290)     // #FFD24A
    static let silver = Color(red: 0.839, green: 0.863, blue: 0.902)  // #D6DCE6
    static let bronze = Color(red: 0.878, green: 0.584, blue: 0.353)  // #E0955A

    static func color(rank: Int) -> Color? {
        switch rank {
        case 1: return gold
        case 2: return silver
        case 3: return bronze
        default: return nil
        }
    }
}

// MARK: - 크롬 조각

/// 게임 열 머리글(32pt): 지금 고른 게임의 이름 | [일시정지](판이 도는 중일 때만). **렌더 테스트가 단독으로 자연 폭을 잰다**
/// (internal) — 머리글이 344pt 를 넘는지는 창 안에서 그려서는 알 수 없다(넘치면 SwiftUI 가 조용히 눌러 담는다).
///
/// v0.3.69 전까지 이 줄은 종류 칩 넷 + 대결 문 넷이 344pt 를 다투는 자리였다(칩끼리 간격 4 · 고른 칩만 이름 · 문은 짧은 이름 묶음 —
/// 예산을 맞추려고 깎아 온 흔적이다). 고르기가 왼쪽 사이드바(`MiniGameSidebar`)로 옮겨 가며 이 줄에는 **지금 하는 게임**만 남았다.
/// 이름을 굳이 다시 말하는 이유: 오른쪽 순위 열 머리("오늘 순위")와 짝을 이뤄 두 단의 윗변이 같은 줄로 읽히고,
/// 사이드바를 보지 않고도 캔버스 위에서 무엇을 하는지 안다.
struct MiniGameGameHeader: View {
    let selected: MiniGameKind
    let isPlaying: Bool
    let isFrozen: Bool
    let onPause: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: selected.icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                Text(selected.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if isPlaying, !isFrozen {
                MiniGameChromeButton(title: CheckMiniGameWindowView.pauseTitle, icon: "pause.fill", tint: CheckTheme.pending) {
                    onPause()
                }
            }
        }
    }
}

/// 대결 문의 '받은 신청' 점(v0.3.69 — 넷, 아잉 뒤집기가 더해져 다섯). 값은 **메뉴바 점과 같은 사실**이다(`CheckApp` 의 hasGomokuInvite · hasChessInvite ·
/// hasTetrisInvite · hasRummyInvite 와 같은 식) — 새 조회를 하지 않고, 스토어가 이미 들고 있는 것을 읽기만 한다.
///
/// 이 창에서 점이 필요한 이유: 대결 창을 여는 길이 이 사이드바다. 신청이 와 있는데 문이 아무 말도 안 하면 메뉴바 점을 보고
/// 들어온 사람이 어느 문을 눌러야 하는지 모른다.
struct MiniGameDuelInvites: Equatable {
    var gomoku = false
    var chess = false
    var tetris = false
    var rummy = false
    var reversi = false
    var mahjong = false
    var crossyDuel = false
    var alkkagi = false
    var yut = false
    var tug = false
    var hillDuel = false
    /// 박치기 축구 1:1 받은 신청(서버 문이 열렸을 때만 — `BumpSoccerDuelStore.visibleInvites`).
    var bumpSoccer = false
    /// 탱크 1:1 받은 신청(서버 문이 열렸을 때만).
    var tankDuel = false

    /// 새 문의 칸은 **맨 뒤**에 기본값과 함께 붙인다 — 기존 호출(`MiniGameDuelInvites(tetris: true)` 등)이 한 글자도 안 바뀐다.
    init(gomoku: Bool = false, chess: Bool = false, tetris: Bool = false, rummy: Bool = false, reversi: Bool = false,
         mahjong: Bool = false, crossyDuel: Bool = false, alkkagi: Bool = false, yut: Bool = false, tug: Bool = false, hillDuel: Bool = false, bumpSoccer: Bool = false,
         tankDuel: Bool = false) {
        self.gomoku = gomoku
        self.chess = chess
        self.tetris = tetris
        self.rummy = rummy
        self.reversi = reversi
        self.mahjong = mahjong
        self.crossyDuel = crossyDuel
        self.alkkagi = alkkagi
        self.yut = yut
        self.tug = tug
        self.hillDuel = hillDuel
        self.bumpSoccer = bumpSoccer
        self.tankDuel = tankDuel
    }

    @MainActor
    init(store: WorkTimerStore) {
        self.init(
            gomoku: !store.gomoku.pendingIncomingInvites.isEmpty,
            chess: store.chess.visibleIncoming != nil,
            tetris: store.tetris.visibleIncoming != nil,
            rummy: store.rummy.hasIncomingInvite,
            reversi: store.reversi.visibleIncoming != nil,
            mahjong: store.mahjong.hasIncomingInvite,
            crossyDuel: store.crossyDuel.visibleIncoming != nil,
            alkkagi: store.alkkagi.visibleIncoming != nil,
            yut: store.yut.hasIncomingInvite,
            tug: store.tug.hasIncomingInvite,
            // 언덕 드라이브 1:1 — 서버 문이 닫혀 있으면 문 줄이 없으니 점도 없다(신청이 와 있을 수 없지만 한 번 더 막는다).
            hillDuel: store.hillDuel.doorOpen && store.hillDuel.hasIncomingInvite,
            // 박치기 축구 1:1 — 서버 문이 닫혀 있으면 받은 신청이 비어 있다(스토어 `visibleInvites` · 한 번 더 막는다).
            bumpSoccer: store.bumpSoccerDuel.doorOpen && store.bumpSoccerDuel.hasIncomingInvite,
            tankDuel: store.tankDuel.doorOpen && store.tankDuel.hasIncomingInvite
        )
    }
}

extension MiniGameDuelInvites {
    subscript(door: MiniGameDuelDoor) -> Bool {
        switch door {
        case .gomoku: gomoku
        case .chess: chess
        case .tetris: tetris
        case .rummy: rummy
        case .reversi: reversi
        case .mahjong: mahjong
        case .crossyDuel: crossyDuel
        case .alkkagi: alkkagi
        case .yut: yut
        case .tug: tug
        case .hillDuel: hillDuel
        case .bumpSoccer: bumpSoccer
        case .tankDuel: tankDuel
        }
    }

    /// 같이 하기 칸이 저절로 굴러가 보여 줄 문 — **새로 선** 신청 점 가운데 가장 아래 문(창을 처음 열 때(`old == nil`)는 서 있는 점
    /// 가운데 가장 아래 문). 없으면 nil(굴리지 않는다). 가장 아래인 이유: 위쪽 문은 맨 위 화면에 이미 보이고, 접힘 아래로 숨는 것은
    /// 아래쪽 문이다(대표 결정 C 의 약점 "아래 줄 · 그 신청 점을 놓치기 쉬움"을 메우는 자리).
    static func scrollTarget(from old: MiniGameDuelInvites?, to new: MiniGameDuelInvites,
                             hidden: Set<MiniGameDuelDoor> = []) -> MiniGameDuelDoor? {
        MiniGameDuelDoor.sidebarDoors.last { !hidden.contains($0) && new[$0] && !(old?[$0] ?? false) }
    }
}

/// 같이 하기 칸(2026-11-03 대표 결정 #d_zw7CXHEtevVS "C 스크롤로"): 줄·창은 그대로 두고 **이 칸만** 스크롤한다.
///
/// macOS 는 스크롤 막대를 평소 숨겨서 접힘 아래 문(아잉 뒤집기 · 다음 마작)과 그 신청 점을 놓치기 쉽다(카드에 적어 드린 약점).
/// 그래서 둘을 더한다:
///   · **바닥 흐림** — 순위 목록의 `overflowFade` 와 같은 말("이어진다"). 다만 끝까지 지우지 않는다(`sidebarDuelFadeFloor`) —
///     접힌 문의 신청 점이 흐림 속에서도 보여야 한다. 스크롤 내용 끝에 흐림 높이만큼 빈 꼬리를 두어 끝까지 내리면 마지막 문이 온전히 선다.
///   · **신청이 오면 그 문까지 굴린다** — `MiniGameDuelInvites.scrollTarget`. 애니메이션 없이 한 번에(메시지 창의 검증된 갈래와 같다).
///
/// 줄 자체에는 id 를 달지 않는다 — 남의 시험들이 문 다섯 줄의 글자를 그대로 잰다(V0360 · V0369 · 리버시 배선). 대신 줄과 같은 높이·간격의
/// 투명 자리표를 줄 뒤에 겹쳐 세우고 거기에 id 를 단다(줄 높이는 `sidebarRowHeight` 로 굳어 있어 두 열이 어긋나지 않는다).
struct MiniGameSidebarDuelViewport<Rows: View>: View {
    /// 스크롤 내용 끝 꼬리의 id — 마지막 문을 흐림 위로 올릴 때 겨눈다.
    static var tailID: String { "minigame-duel-tail" }

    let invites: MiniGameDuelInvites
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 줄을 세우지 않은 문(서버 문이 닫힌 언덕 드라이브 1:1). 자리표 · 굴리기 대상에서 뺀다 — '마지막 문'은 **보이는** 마지막 문이다.
    var hiddenDoors: Set<MiniGameDuelDoor> = []
    /// 〔게임 스위치 12-12〕 서버가 꺼서 줄이 빠진 문 — 자리표 · 굴리기 대상에서도 뺀다(`hiddenDoors` 와 같은 뜻).
    var switchHiddenDoors: Set<MiniGameDuelDoor> = []
    @ViewBuilder let rows: () -> Rows

    private var allHiddenDoors: Set<MiniGameDuelDoor> { hiddenDoors.union(switchHiddenDoors) }
    private var shownDoors: [MiniGameDuelDoor] { MiniGameDuelDoor.sidebarDoors.filter { !allHiddenDoors.contains($0) } }

    private typealias L = MiniGameWindowLayout

    var body: some View {
        if !L.sidebarDuelScrolls {
            rowStack
        } else if clipsOverflowInsteadOfScroll {
            // 스냅샷 전용: 앱이 처음 보여 주는 그림(맨 위)과 같게 위를 남기고 아래를 자른다.
            rowStack
                .frame(height: L.sidebarDuelViewportHeight, alignment: .top)
                .clipped()
                .mask(fade)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 0) {
                        rowStack.background(alignment: .top) { anchors }
                        Color.clear.frame(height: L.sidebarDuelFadeHeight).id(Self.tailID)
                    }
                }
                .frame(height: L.sidebarDuelViewportHeight)
                .mask(fade)
                .onAppear { reveal(MiniGameDuelInvites.scrollTarget(from: nil, to: invites, hidden: allHiddenDoors), proxy) }
                .onChange(of: invites) { old, new in
                    reveal(MiniGameDuelInvites.scrollTarget(from: old, to: new, hidden: allHiddenDoors), proxy)
                }
            }
        }
    }

    private var rowStack: some View {
        VStack(spacing: L.sidebarRowSpacing) { rows() }
    }

    /// 줄과 같은 자리의 투명 자리표(id = 문).
    private var anchors: some View {
        VStack(spacing: L.sidebarRowSpacing) {
            ForEach(shownDoors, id: \.self) { door in
                Color.clear.frame(height: L.sidebarRowHeight).id(door)
            }
        }
        .accessibilityHidden(true)
    }

    /// 마지막 문은 꼬리까지 내려 흐림 위에 온전히 세운다. 다른 문은 최소한만 굴려 문 전체가 보이게 한다(이미 보이면 안 움직인다).
    private func reveal(_ door: MiniGameDuelDoor?, _ proxy: ScrollViewProxy) {
        guard let door else { return }
        if door == shownDoors.last {
            proxy.scrollTo(Self.tailID, anchor: .bottom)
        } else {
            proxy.scrollTo(door, anchor: nil)
        }
    }

    private var fade: LinearGradient {
        let start = (L.sidebarDuelViewportHeight - L.sidebarDuelFadeHeight) / L.sidebarDuelViewportHeight
        return LinearGradient(
            stops: [.init(color: .black, location: 0),
                    .init(color: .black, location: start),
                    .init(color: .black.opacity(L.sidebarDuelFadeFloor), location: 1)],
            startPoint: .top, endPoint: .bottom
        )
    }
}

/// 게임 고르기 사이드바(v0.3.69). 사용자 요구(2026-10-30): "미니게임이 너무 많아져서 미니게임 창을 살짝 개편해야될거 같아.
/// 아예 위가 아니라 게임창 왼쪽편에 미니게임들이 좀 더 크게 뜨면 좋을듯". 렌더 테스트가 단독으로 그린다(internal).
///
/// 두 묶음이다 — 색과 뜻은 옛 머리글 그대로 옮겼다:
///   · **혼자 하기**(파랑 · `CheckTheme.accent`): 이 창의 캔버스에서 바뀌는 게임. 고른 줄이 칠해진다.
///   · **같이 하기**(초록 · `CheckTheme.working`): 다른 넓은 창을 여는 문(1:1 오목 · 체스 · 테트리스 · 2~4인 아잉 큐브).
///     고른 상태가 없고, 오른쪽 끝의 '새 창' 표시가 "누르면 다른 창이 열린다"를 말한다. 누르면 이 창은 내려간다
///     (0.3.50 — `WorkTimerStore.openGomokuFromMiniGame` 등. 대결 창과 둘이 떠 있지 않게).
///
/// 잠금 규칙도 옛 머리글 그대로다:
///   · 혼자 게임 줄 — 판이 도는 중(정지 아님)에는 **고른 줄만** 누를 수 있다. 정지 중에는 다른 줄을 **푼다** — 사용자가 원한 것이
///     정확히 "포기하고 다른 게임 하기"다(2026-09-10). 누르면 `selectMiniGame` 이 토큰을 올려 판을 무효화하고 넘어간다.
///   · 대결 문 — 판이 도는 중(정지 아님)에는 잠긴다. 옛 머리글에서는 그동안 [일시정지]가 문 자리를 대신 썼다(0.3.62 — 정지 중에는
///     문이 열린다. 누르면 그 문의 `closeMiniGamePanel()` 이 판을 끝낸다 — 대결 창으로 가는 것은 분명한 의사표시다).
struct MiniGameSidebar: View {
    static let soloTitle = "혼자 하기"
    static let duelTitle = "같이 하기"

    let selected: MiniGameKind
    let isPlaying: Bool
    let isFrozen: Bool
    let invites: MiniGameDuelInvites
    let onSelect: (MiniGameKind) -> Void
    let onGomoku: () -> Void
    let onChess: () -> Void
    let onTetrisDuel: () -> Void
    let onRummy: () -> Void
    let onReversi: () -> Void
    let onMahjong: () -> Void
    /// 1:1 길건너 문(일곱째 — 기본값 없음: 호출부가 빠뜨리면 컴파일이 막는다).
    let onCrossyDuel: () -> Void
    /// 1:1 알까기 문(여덟째).
    let onAlkkagi: () -> Void
    /// 아잉 윷놀이 문(아홉째). 시험의 옛 호출(여덟 문)이 그대로 서게 기본값을 둔다 — 앱은 늘 넘긴다.
    var onYut: () -> Void = {}
    /// 아잉 줄다리기 문(열째). 시험의 옛 호출(여덟 문)이 그대로 서게 기본값을 둔다 — 앱은 늘 넘긴다.
    var onTug: () -> Void = {}
    /// 언덕 드라이브 1:1 문(아홉째) — **서버 문(`hill_duel_min_build`)이 열렸을 때만** 선다(대표 지시 "문이 닫혀 있으면 입구가 안 보이게").
    /// 시험의 옛 호출(여덟 문)이 그대로 서게 기본값을 둔다 — 앱은 늘 넘긴다.
    var showsHillDuel: Bool = false
    var onHillDuel: () -> Void = {}
    /// 아잉 박치기 축구 문(언덕 1:1 다음 — 연습은 오프라인에서도 돌아 늘 보인다). 시험의 옛 호출(여덟 문)이 그대로 서게 기본값을 둔다 — 앱은 늘 넘긴다.
    var onBumpSoccer: () -> Void = {}
    /// 아잉 탱크 1:1 문(축구 다음) — 서버 문이 열렸을 때만 선다(언덕 1:1 과 같은 꼴). 시험의 옛 호출이 그대로 서게 기본값.
    var showsTankDuel: Bool = false
    var onTankDuel: () -> Void = {}
    /// 스냅샷 전용: 같이 하기 칸을 ScrollView 대신 클립으로 그린다(ImageRenderer 는 ScrollView 안쪽을 못 그린다). 앱은 언제나 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 〔게임 스위치 12-12〕 보이는 혼자 하기 칸(서버가 끈 게임은 빠진다 — 판이 도는 그 게임은 남는다). 시험의 옛 호출이 그대로 서게
    /// 기본값은 전부다 — 앱은 `store.visibleMiniGameKinds(isPlaying:)` 를 넘긴다.
    var soloKinds: [MiniGameKind] = MiniGameKind.macCases
    /// 〔게임 스위치 12-12〕 서버가 꺼서 숨길 같이 하기 문(꺼짐 ∧ 내 판이 흐르지 않음 — `store.switchHiddenDuelDoors`).
    /// 회색 · 자물쇠 없이 줄째 빠진다(상시 규칙 #r_eoxzJhKTCAvx).
    var switchHiddenDoors: Set<MiniGameDuelDoor> = []
    /// 셋째 판 — 같이 하기 줄 둘째 줄('민수 · 48초' · '대결 중'). 시험의 옛 호출이 그대로 서게 기본값(빈 것)을 둔다 — 앱은 늘 넘긴다.
    var doorLines: MiniGameDoorLines = MiniGameDoorLines()
    // 〔GGL v2 · 12-11〕 사이드바 칸 · 문에는 자물쇠를 달지 않는다 — 그룹이 막는 것은 같은 그룹 사람끼리의 신청 · 수락뿐이라 서버가 거절하고
    //   로비가 '이 게임 못 함'으로 보인다(대표 #d_HrSigZXx2cNw).

    /// 대결 문이 열려 있는가(위 잠금 규칙).
    private var doorsOpen: Bool { !isPlaying || isFrozen }

    var body: some View {
        VStack(alignment: .leading, spacing: MiniGameWindowLayout.sidebarGroupSpacing) {
            soloGroup
            group(Self.duelTitle) {
                // 줄 순서 = `MiniGameDuelDoor.sidebarDoors` 순서(칸이 저절로 굴러갈 때 겨누는 자리가 이 순서로 선다 — 둘이 갈리면 엉뚱한 문으로 간다).
                // 〔게임 스위치 12-12〕 서버가 끈 문(`switchHiddenDoors`)은 줄 안에서 빠진다(`MiniGameSidebarRow` 가 환경값을 보고
                //   아무것도 그리지 않는다 — 회색 · 자물쇠 없음). 줄 순서 · 글자는 옛 판 그대로다(소스 계약 시험들이 잰다).
                MiniGameSidebarDuelViewport(invites: invites, clipsOverflowInsteadOfScroll: clipsOverflowInsteadOfScroll,
                                            hiddenDoors: showsHillDuel ? [] : [.hillDuel], switchHiddenDoors: switchHiddenDoors) {
                    MiniGameGomokuEntryButton(hasInvite: invites.gomoku) { onGomoku() }
                    MiniGameChessEntryButton(hasInvite: invites.chess) { onChess() }
                    MiniGameTetrisDuelEntryButton(hasInvite: invites.tetris) { onTetrisDuel() }
                    MiniGameRummyEntryButton(hasInvite: invites.rummy) { onRummy() }
                    MiniGameReversiEntryButton(hasInvite: invites.reversi) { onReversi() }
                    MiniGameMahjongEntryButton(hasInvite: invites.mahjong) { onMahjong() }
                    MiniGameCrossyDuelEntryButton(hasInvite: invites.crossyDuel) { onCrossyDuel() }
                    MiniGameAlkkagiEntryButton(hasInvite: invites.alkkagi) { onAlkkagi() }
                    // 아잉 윷놀이 · 아잉 줄다리기 — 0.4.4.1 에서 내렸다가 0.4.9 에서 되살림(#d_uplcKyndgOiX). 스위치가 끄면 줄째 빠진다.
                    MiniGameYutEntryButton(hasInvite: invites.yut) { onYut() }
                    MiniGameTugEntryButton(hasInvite: invites.tug) { onTug() }
                    // 언덕 1:1 은 서버 문(`hill_duel_min_build`)과 스위치가 **둘 다** 열려야 선다(계약 §6 — 스위치는 줄 안에서 본다).
                    if showsHillDuel {
                        MiniGameHillDuelEntryButton(hasInvite: invites.hillDuel) { onHillDuel() }
                    }
                    // 박치기 축구는 '연습은 늘 보임'이지만 스위치가 이긴다 — `bump_soccer` 가 꺼지면 연습까지 숨긴다(계약 §2).
                    MiniGameBumpSoccerEntryButton(hasInvite: invites.bumpSoccer) { onBumpSoccer() }
                    if showsTankDuel {
                        MiniGameTankDuelEntryButton(hasInvite: invites.tankDuel) { onTankDuel() }
                    }
                }
                .environment(\.miniGameSwitchHiddenRows, Set(switchHiddenDoors.map(\.sidebarRowTitle)))
            }
            // 셋째 판 §4-4-1 #4 — 판 중에도 통째로 막지 않는다. 신청이 온 줄만 밝게 남고(줄이 환경을 읽는다) 까닭은 제목 옆 자물쇠 말풍선.
            .environment(\.miniGameDoorsLocked, !doorsOpen)
            .environment(\.miniGameDoorLines, doorLines)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MiniGameWindowLayout.sidebarPadding)
        .padding(.vertical, MiniGameWindowLayout.contentPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(CheckTheme.fieldFill)
        .overlay(alignment: .trailing) {
            Rectangle().fill(CheckTheme.border).frame(width: 1)
        }
    }

    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: MiniGameWindowLayout.sidebarGroupTitleSpacing) {
            HStack(spacing: 1) {
                groupTitle(title)
                if !doorsOpen { MiniGameDoorsLockMark() }
            }
            VStack(spacing: MiniGameWindowLayout.sidebarRowSpacing) {
                rows()
            }
        }
    }

    private func groupTitle(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.bold))
            .foregroundStyle(CheckTheme.secondaryText)
            .padding(.leading, 4)
            .frame(height: MiniGameWindowLayout.sidebarGroupTitleHeight)
            .accessibilityAddTraits(.isHeader)
    }

    /// 혼자 하기 — **두 칸 격자**(2026-12-06, `MiniGameWindowLayout` 의 격자 주석). 줄 순서 = `macCases` 순서(왼쪽 → 오른쪽,
    /// 위 → 아래). 비워 둔 칸 자리까지 묶음 높이를 잡아 같이 하기 칸이 늘 같은 y 에서 시작한다(`sidebarSoloGroupHeight`).
    /// `LazyVGrid` 를 안 쓰는 이유: 칸이 여덟이 상한이라 게으를 것이 없고, 렌더 시험(ImageRenderer)이 그대로 찍는 쪽이 낫다.
    private var soloGroup: some View {
        // 〔게임 스위치 12-12〕 서버가 끈 게임은 칸째 빠진다(빈자리는 뒤로 밀려 격자 끝에 남는다 — 묶음 높이는 늘 네 줄이다).
        let kinds = soloKinds
        let columns = MiniGameWindowLayout.sidebarSoloColumns
        let rows = stride(from: 0, to: kinds.count, by: columns).map { Array(kinds[$0..<min($0 + columns, kinds.count)]) }
        return VStack(alignment: .leading, spacing: MiniGameWindowLayout.sidebarGroupTitleSpacing) {
            groupTitle(Self.soloTitle)
            VStack(alignment: .leading, spacing: MiniGameWindowLayout.sidebarRowSpacing) {
                ForEach(rows, id: \.first) { row in
                    HStack(spacing: MiniGameWindowLayout.sidebarRowSpacing) {
                        ForEach(row) { kind in
                            MiniGameSidebarCell(
                                kind: kind,
                                isSelected: kind == selected,
                                isEnabled: !isPlaying || isFrozen || kind == selected
                            ) {
                                onSelect(kind)
                            }
                        }
                    }
                }
            }
        }
        .frame(height: MiniGameWindowLayout.sidebarSoloGroupHeight, alignment: .top)
    }
}

/// 사이드바 혼자 하기 **한 칸**(2026-12-06) — 아이콘 타일 20 위 + 짧은 이름(`MiniGameKind.shortTitle`) 10.5pt 한 줄, 82×42.
///
/// 색 규칙은 줄(`MiniGameSidebarRow`)과 **같은 숫자**다 — 고른 칸 18% 바탕 + 55% 테두리, 타일 14%(고르면 30%), 마우스 올림 흰 7%.
/// 갈리면 한 사이드바 안에서 고른 표시가 두 가지로 읽힌다. 보이스오버 이름은 짧은 이름이 아니라 **전체 이름**(`title`)이다.
/// 시안의 "새" 딱지는 **달지 않는다**(대표 지시 — 언덕 갈래 과제 원문 "'새' 딱지는 넣지 않는다").
struct MiniGameSidebarCell: View {
    let kind: MiniGameKind
    var tint: Color = CheckTheme.accent
    var isSelected: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    @Environment(\.isEnabled) private var environmentEnabled
    @State private var hovering = false

    private var enabled: Bool { isEnabled && environmentEnabled }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    /// 칸 안 좌우 여백 — 이름이 쓸 수 있는 폭은 칸 폭 − 2 × 이것이다(시험이 이름의 자연 폭을 이 폭과 잰다).
    static let horizontalPadding: CGFloat = 4

    /// 짧은 이름 글자(글꼴 · 자간만 — 색은 부르는 쪽). 시험이 같은 글자의 자연 폭을 재려고 따로 둔다 —
    /// `minimumScaleFactor` 가 넘치는 이름을 **조용히** 줄여 그림으로는 안 보이기 때문이다.
    static func titleText(_ kind: MiniGameKind) -> Text {
        Text(kind.shortTitle)
            .font(.system(size: MiniGameWindowLayout.sidebarSoloTitleSize, weight: .semibold))
            .tracking(-0.2)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(tint.opacity(isSelected ? 0.30 : 0.14))
                    .frame(width: MiniGameWindowLayout.sidebarSoloTileSize, height: MiniGameWindowLayout.sidebarSoloTileSize)
                    .overlay(
                        Image(systemName: kind.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(tint)
                    )
                Self.titleText(kind)
                    .foregroundStyle(isSelected ? CheckTheme.primaryText : CheckTheme.primaryText.opacity(0.82))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, Self.horizontalPadding)
            .frame(width: MiniGameWindowLayout.sidebarSoloCellWidth, height: MiniGameWindowLayout.sidebarRowHeight)
            .background(shape.fill(fill))
            .overlay(shape.stroke(isSelected ? tint.opacity(0.55) : Color.clear, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .accessibilityLabel(kind.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var fill: Color {
        if isSelected { return tint.opacity(0.18) }
        return hovering && enabled ? Color.white.opacity(0.07) : Color.clear
    }
}

/// 사이드바 한 줄 — 아이콘 타일 + 이름(+ 대결 문이면 '새 창' 표시 · 받은 신청 점). 혼자 게임 줄과 대결 문 줄이 **한 부품**이다
/// (같은 사실은 한 부품 — 각자 만들면 수치가 갈린다: 오목 입구에서 모서리 16 vs 14 · 아이콘 32 vs 34 로 갈려 있던 사고가 그 자리다).
///
/// 이름이 늘 보이므로 말풍선은 **설명이 따로 있는 줄**(대결 문의 규칙 안내)에만 단다. 보이스오버 이름은 모든 줄에 있다 —
/// 아이콘 타일은 아무 말도 안 하고, 받은 신청 점은 색뿐이라 말로도 붙인다.
struct MiniGameSidebarRow: View {
    /// 받은 신청 점의 보이스오버 꼬리.
    static let inviteAccessibility = "받은 신청이 있어요"

    let title: String
    let icon: String
    let tint: Color
    var isSelected: Bool = false
    var isEnabled: Bool = true
    /// 누르면 다른 창이 열리는 줄(대결 문)인가 — 오른쪽 끝에 '새 창' 표시를 단다.
    var opensWindow: Bool = false
    var hasInvite: Bool = false
    var help: String? = nil
    /// 이름이 글자 칸(약 80pt)보다 길 때 줄여도 되는 하한(1 = 줄이지 않음 · 말줄임). 기본은 1 — 박치기 축구 문('아잉 박치기 축구' 85.5pt)만 낮춘다.
    var titleMinimumScale: CGFloat = 1
    /// 셋째 판 — 이 줄의 같이 하기 문(둘째 줄 · 판 중 잠금을 사이드바 환경에서 꺼낸다). nil = 둘째 줄 없음(혼자 게임 줄 · 다른 자리).
    var door: MiniGameDuelDoor? = nil
    let action: () -> Void

    @Environment(\.isEnabled) private var environmentEnabled
    @Environment(\.miniGameDoorLines) private var doorLines
    @Environment(\.miniGameDoorsLocked) private var doorsLocked
    /// 〔게임 스위치 12-12〕 서버가 꺼서 숨길 줄 이름 — 들어 있으면 이 줄은 아무것도 그리지 않는다(빈자리 · 간격 없음).
    @Environment(\.miniGameSwitchHiddenRows) private var switchHiddenRows
    @State private var hovering = false

    /// 둘째 줄(셋째 판 §4-4-1 #1 · #2) — 받은 신청 '민수 · 48초' · 창을 닫은 판 '대결 중'.
    private var line: MiniGameDoorLine? { door.flatMap { doorLines[$0] } }
    /// 판 중 잠금(§4-4-1 #4) — 신청이 온 줄만 밝게 남아 누를 수 있다.
    private var lockedOut: Bool { doorsLocked && !(line?.isInvite ?? false) }
    private var enabled: Bool { isEnabled && environmentEnabled && !lockedOut }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    @ViewBuilder
    var body: some View {
        if !switchHiddenRows.contains(title) {
            row
        }
    }

    private var row: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                iconTile
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? CheckTheme.primaryText : CheckTheme.primaryText.opacity(0.86))
                        .lineLimit(1)
                        .minimumScaleFactor(titleMinimumScale)
                    if let line {
                        MiniGameDoorLineText(line: line, fixedNow: doorLines.fixedNow)
                    }
                }
                Spacer(minLength: 0)
                if opensWindow {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
            .padding(.leading, 6)
            .padding(.trailing, 9)
            .frame(maxWidth: .infinity, minHeight: MiniGameWindowLayout.sidebarRowHeight,
                   maxHeight: MiniGameWindowLayout.sidebarRowHeight)
            .background(shape.fill(fill))
            .overlay(shape.stroke(isSelected ? tint.opacity(0.55) : Color.clear, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || lockedOut)
        .opacity(enabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .accessibilityLabel(hasInvite ? "\(title) — \(Self.inviteAccessibility)" : title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .modifier(MiniGameSidebarHelp(text: help))
    }

    private var fill: Color {
        if isSelected { return tint.opacity(0.18) }
        return hovering && enabled ? Color.white.opacity(0.07) : Color.clear
    }

    private var iconTile: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(tint.opacity(isSelected ? 0.30 : 0.14))
            .frame(width: MiniGameWindowLayout.sidebarIconSize, height: MiniGameWindowLayout.sidebarIconSize)
            .overlay(
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            )
            .overlay(alignment: .topTrailing) {
                if hasInvite {
                    Circle()
                        .fill(CheckTheme.danger)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(CheckTheme.panel, lineWidth: 2))
                        .offset(x: 3, y: -3)
                }
            }
    }
}

/// 말풍선을 설명이 있는 줄에만 단다(`MiniGameSidebarRow` 주석).
private struct MiniGameSidebarHelp: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text {
            content.checkTooltip(text)
        } else {
            content
        }
    }
}

/// 머리글 오른쪽 소형 버튼([일시정지]). 정지 카드 안 버튼과 수치가 다르다 — 여기는 32pt 헤더에 들어가야 한다.
private struct MiniGameChromeButton: View {
    let title: String
    let icon: String
    var tint: Color = CheckTheme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(tint)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(tint.opacity(0.16)))
                .overlay(Capsule().stroke(tint.opacity(0.40), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .checkTooltip(title)
    }
}

/// 사이드바의 [1:1 오목] 문(v0.3.27 — 처음엔 머리글 캡슐, v0.3.69 부터 사이드바 줄). 초록 줄이다 — 파랑(이 창의 게임 고르기)과
/// 같은 색이면 "다섯 번째 게임"으로 읽히는데, 이 문은 다른 창을 연다. 렌더 테스트가 단독으로 그린다(internal).
struct MiniGameGomokuEntryButton: View {
    static let title = "1:1 오목"
    static let icon = "circle.grid.3x3.fill"
    static let help = "렌주룰 1:1 오목 대결 창을 열어요"

    var hasInvite: Bool = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: Self.icon, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .gomoku, action: action)
    }
}

/// 사이드바의 [1:1 체스] 문(v0.3.44). 오목 문과 **같은 초록 줄**이다 — 색의 뜻이 "다른 창으로 가는 대결 문"이고,
/// 문끼리 가르는 것은 **아이콘과 이름**이다. 렌더 테스트가 단독으로 그린다(internal).
struct MiniGameChessEntryButton: View {
    static let title = "1:1 체스"
    static let icon = ChessEntryIcon.symbol
    static let help = "FIDE 규칙 1:1 체스 대결 창을 열어요"

    var hasInvite: Bool = false
    let action: () -> Void

    var body: some View {
        // 아이콘 이름은 이 맥에서 실제로 풀리는 것만 쓴다(없으면 아무것도 안 그려 자리만 빈다 — ChessEntryIcon).
        MiniGameSidebarRow(title: Self.title, icon: ChessEntryIcon.resolved, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .chess, action: action)
    }
}

/// 사이드바의 [1:1 테트리스] 문(v0.3.60). 아이콘은 두 판이 나란히 선 그림(`TetrisDuelEntryIcon`) — 바로 위 묶음의
/// 솔로 테트리스 줄(`square.grid.2x2.fill`)과 갈린다. 렌더 테스트가 단독으로 그린다(internal).
struct MiniGameTetrisDuelEntryButton: View {
    static let title = "1:1 테트리스"
    static let help = "공격형 1:1 테트리스 대결 창을 열어요"

    var hasInvite: Bool = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: TetrisDuelEntryIcon.resolved, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .tetris, action: action)
    }
}

/// 사이드바의 [아잉 큐브] 문(v0.3.69). 2~4인 게임이라 이름에 "1:1" 이 없다 — 그래서 묶음 머리가 "대결"이 아니라 "같이 하기"다.
/// 렌더 테스트가 단독으로 그린다(internal).
struct MiniGameRummyEntryButton: View {
    static let title = RummyInviteText.gameName
    static let help = "2~4인 아잉 큐브 창을 열어요"

    var hasInvite: Bool = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: RummyEntryIcon.resolved, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .rummy, action: action)
    }
}

/// 사이드바의 [아잉 뒤집기] 문(1:1 리버시). 이름·도움말 글자는 맥 문구 집 `ReversiText` 한 곳에서 온다(큐브 문이
/// `RummyInviteText.gameName` 을 쓰는 것과 같은 방식). 렌더 테스트가 단독으로 그린다(internal).
struct MiniGameReversiEntryButton: View {
    static let title = ReversiText.gameName
    static let help = ReversiText.sidebarHelp

    var hasInvite: Bool = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: ReversiEntryIcon.resolved, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .reversi, action: action)
    }
}

/// 사이드바의 [1:1 알까기] 문(여덟째). 이름·도움말 글자는 맥 문구 집 `AlkkagiText` 한 곳에서, 아이콘은 `AlkkagiEntryIcon` 한 출처에서
/// 온다(뒤집기 문이 `ReversiText` · `ReversiEntryIcon` 을 쓰는 것과 같은 방식 — SPEC §6 #4). 렌더 테스트가 단독으로 그린다(internal).
struct MiniGameAlkkagiEntryButton: View {
    static let title = AlkkagiText.gameName
    static let help = AlkkagiText.sidebarHelp

    var hasInvite = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: AlkkagiEntryIcon.resolved, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .alkkagi, action: action)
    }
}

/// 사이드바의 [아잉 박치기 축구] 문(아홉째 — RULES §4.1). 기호는 `soccerball`(앞 문 여덟과 안 겹침), 이름 · 도움말은 박치기 축구 문구 한 곳에서.
struct MiniGameBumpSoccerEntryButton: View {
    /// 짧은 이름 '박치기 축구'(S1 — 언덕의 `shortTitle` 꼴: "아잉 " 을 뗀다). 창 머리글 · 순위 · 카드는 여전히 '아잉 박치기 축구'.
    static let title = BumpSoccerDuelText.shortName
    static let help = BumpSoccerPracticeText.sidebarHelp
    static let icon = "soccerball"
    /// 짧은 이름(13pt 반굵게 약 66pt)은 줄 글자 칸(168 − 여백 15 − 아이콘 30 − 사이 30 − 새 창 표시 13 = 80pt)에 그대로 들어간다 — 줄이지 않는다.
    static let titleMinimumScale: CGFloat = 1

    var hasInvite = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: Self.icon, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, titleMinimumScale: Self.titleMinimumScale, door: .bumpSoccer,
                           action: action)
    }
}

/// 사이드바 같이 하기 줄 — 아잉 탱크 1:1(12-18). 짧은 이름 '1:1 탱크'.
struct MiniGameTankDuelEntryButton: View {
    static let title = TankDuelText.title
    static let help = TankDuelText.sidebarHelp
    static let icon = "scope"
    static let titleMinimumScale: CGFloat = 1

    var hasInvite = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: Self.icon, tint: CheckTheme.working, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, titleMinimumScale: Self.titleMinimumScale,
                           action: action)
    }
}

/// 정지 카드. 크롬(배경·테두리·그림자)은 시작·결과 카드와 **같은 한 벌**(`MiniGameCardChrome`)이다 —
/// 같은 캔버스 위에 번갈아 뜨는 두 카드가 각자 만들면 수치가 갈린다(실제로 모서리 16 vs 14 · 아이콘 32 vs 34 ·
/// 폭 250 vs 240 · 그림자 14/5 vs 12/4 로 갈려 있었다, 2026-09-10 지적).
/// 바닥만 **불투명**이다 — 스크림(panelElevated 0.93)과 같은 색 반투명으로 두면 카드가 스크림에 녹는다.
private struct MiniGamePauseCard: View {
    let subtitle: String
    let onResume: () -> Void
    let onQuit: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "pause.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(CheckTheme.pending)
                .frame(width: MiniGameCardChrome.iconDiameter, height: MiniGameCardChrome.iconDiameter)
                .background(Circle().fill(CheckTheme.pending.opacity(0.16)))
                .overlay(Circle().stroke(CheckTheme.pending.opacity(0.40), lineWidth: 1))
            Text(CheckMiniGameWindowView.pauseTitle)
                .font(.headline)
                .foregroundStyle(CheckTheme.primaryText)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                MiniGamePauseAction(title: CheckMiniGameWindowView.resumeAction, icon: "play.fill",
                                    tint: CheckTheme.accent, action: onResume)
                MiniGamePauseAction(title: CheckMiniGameWindowView.quitAction, icon: "xmark",
                                    tint: CheckTheme.danger, action: onQuit)
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, MiniGameCardChrome.verticalPadding)
        .frame(width: MiniGameCardChrome.width)
        .modifier(MiniGameCardChrome(tint: CheckTheme.accent, fillOpacity: 1, sheen: true))
    }
}

/// 정지 카드 안의 알약 버튼(이어하기 = accent, 그만두기 = danger).
private struct MiniGamePauseAction: View {
    let title: String
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(tint.opacity(0.18)))
                .overlay(Capsule().stroke(tint.opacity(0.45), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .checkTooltip(title)
    }
}

/// 어제 챔피언 카드(48pt). 왕관 · 아바타 · '어제 1등' · 이름 · 점수. 금색 채움 + 금색 테두리로 순위 행과 층을 가른다.
/// 셋째 판 decl-01 #2 — '루비 +20 받음' 칩은 뺐다(상금 규칙과 늘 같은 값).
private struct MiniGameChampionCard: View {
    let winner: MiniGameWinner
    /// 점수 단위를 정하는 게임(2026-12-06 — 언덕은 "3,402 m"). nil 이면 옛 글자("N점")다.
    var kind: MiniGameKind? = nil

    var body: some View {
        // ★ 열 규격은 `MiniGameRankRow` 와 **같은 숫자**다(배지/왕관 22 · 간격 7 · 앞 5 · 뒤 9 ·
        //   점수 칸은 `MiniGameRankRow.scoreWidth` — v0.3.38 에 46 → 66, 근거는 그 상수 주석).
        //   갈리면 어제 1등의 이름과 점수가 아래 순위 행들과 어긋나 목록이 두 개로 읽힌다
        //   (2026-09-10 실측: 이름 7pt · 점수 56.5pt 어긋남).
        HStack(spacing: MiniGameRankRow.columnSpacing) {
            Image(systemName: "crown.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MiniGameMedal.gold)
                .frame(width: MiniGameRankRow.badgeSize, height: MiniGameRankRow.badgeSize)
            // 어제 1등도 이 화면의 아바타다 — 바로 아래 순위 행들이 전부 배지를 다는데 여기만 비면
            // 같은 목록의 첫 줄만 센터를 숨긴 꼴이 된다. overlay 라 열 규격(위 주석)은 1pt 도 안 움직인다.
            CheckAvatarView(
                name: winner.name,
                userID: winner.userID,
                avatarURL: winner.avatarURL,
                size: MiniGameRankRow.avatarSize,
                center: winner.center
            )
            VStack(alignment: .leading, spacing: 0) {
                Text("어제 1등")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(MiniGameMedal.gold)
                Text(winner.name)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            // 자리수 구분을 붙이지 않는다(gameFooter 주석 참고) — 어제 1등이 만점이면 "1,000점"이 된다.
            // 단 언덕은 거리라 "3,402 m"(쉼표 · m)다 — 글자는 `MiniGameKind.scoreText` 한 벌이다.
            Text(MiniGameRankRow.scoreLabel(winner.score, kind: kind))
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: MiniGameRankRow.scoreWidth(for: kind), alignment: .trailing)
        }
        .padding(.leading, MiniGameRankRow.leadingPadding)
        .padding(.trailing, MiniGameRankRow.trailingPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MiniGameMedal.gold.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MiniGameMedal.gold.opacity(0.35), lineWidth: 1))
    }
}

/// 순위 행(30pt): 순위 배지 22 · 아바타 22 · 이름(+"나" 칩) · 우측 "N점". [역대] 판은 같은 행에 점수 앞 작은 날짜("9/13")가 붙는다(v0.3.67).
/// 1·2·3위는 금·은·동 배지, 4위부터는 투명 배지에 흐린 숫자. 내 행은 accent 채움 + 테두리다.
struct MiniGameRankRow: View {
    /// 열 규격. **어제 챔피언 카드가 같은 값을 읽는다** — 두 벌로 적으면 두 카드의 이름·점수가 어긋난다.
    static let badgeSize: CGFloat = 22
    static let avatarSize: CGFloat = 22
    static let columnSpacing: CGFloat = 7
    static let leadingPadding: CGFloat = 5
    static let trailingPadding: CGFloat = 9
    /// 점수 칸은 **고정폭**이다 — 자릿수가 달라도 오른쪽 끝이 한 줄로 서야 순위표로 읽힌다.
    ///
    /// v0.3.38 에 46 → **66** 으로 넓혔다. 46 은 "타이밍 바 상한 1000 이라 '1000점'이 들어갈 폭"이었는데,
    /// 테트리스 상한이 1억이라 "12345678점"(9자리+점)이 들어와야 한다. `.minimumScaleFactor(0.8)` 덕에
    /// 잘리지는 않았지만 **행마다 글자 크기가 달라져** 순위표가 한 줄로 안 선다(6자리부터 눈에 띈다).
    /// 66 의 대가는 이름 칸이다: 행 고정분 = 5+22+7+22+7+4+66+9 = 142 → 이름 172pt(314 − 142).
    /// 이름은 이미 `lineLimit(1) + minimumScaleFactor(0.75)` 라 긴 별명도 줄어들 뿐 잘리지 않는다.
    /// **어제 챔피언 카드가 같은 상수를 읽는다** — 두 벌로 적으면 두 카드의 점수가 어긋난다.
    static let scoreWidth: CGFloat = 66
    /// [역대] 행의 날짜 칸(v0.3.67) — "12/31" 이 9pt 로 들어가는 **고정폭**이라 행마다 점수 칸 왼쪽 끝이 한 줄로 선다.
    /// 대가는 이름 칸이다: 30 + 간격 7 = 37pt → 이름 135pt(172 − 37). 오늘 행은 이 칸이 없어 172pt 그대로다.
    static let dateWidth: CGFloat = 30

    let rank: Int
    let entry: MiniGameBoardEntry
    /// 소속 센터. 아바타 모서리에 겹쳐 그린다.
    var center: String? = nil
    var isMe: Bool = false
    /// [역대] 행의 작은 날짜("9/13" — 그 점수를 처음 낸 KST 날). nil 이면 칸 자체가 없다(오늘 행 · 셋째 판부터 미니게임 창 역대 행도).
    var dateCaption: String? = nil
    /// 줄 말풍선(셋째 판 decl-01 #6 — 역대 줄 '10월 11일에 처음 낸 점수예요'). nil 이면 없음.
    var help: String? = nil
    /// 점수 단위를 정하는 게임(2026-12-06 — 언덕은 "2,871 m"). nil 이면 옛 글자("N점")다.
    var kind: MiniGameKind? = nil

    /// 순위 행 · 어제 1등의 점수 글자 한 벌. 게임을 알면 `MiniGameKind.scoreText`(언덕은 "1,985 m"), 모르면 옛 "N점".
    static func scoreLabel(_ score: Int, kind: MiniGameKind?) -> String {
        kind?.scoreText(score) ?? String(score) + "점"
    }

    /// 탱크 점수 칸 폭. "20번째 판 · 12:34.5"(가장 긴 꼴)가 caption bold 로 ≈104pt — 66 에 넣으면 0.8 배로도 모자라
    /// 행마다 글자 크기가 갈린다(`scoreWidth` 주석의 그 사고). 대가는 이름 칸이다: 172 − (112 − 66) = 126pt.
    static let tankScoreWidth: CGFloat = 112

    /// 이 게임의 점수 칸 폭(어제 1등 카드가 같은 함수를 읽는다 — 두 카드의 점수 오른쪽 끝이 한 줄로 선다).
    static func scoreWidth(for kind: MiniGameKind?) -> CGFloat {
        kind == .tank ? tankScoreWidth : scoreWidth
    }

    private var medal: Color? { MiniGameMedal.color(rank: rank) }

    var body: some View {
        HStack(spacing: Self.columnSpacing) {
            badge
            CheckAvatarView(name: entry.name, userID: entry.userID, avatarURL: entry.avatarURL, size: Self.avatarSize, center: center)
            Text(entry.name)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if isMe {
                Text("나")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                    .padding(.horizontal, 6)
                    .frame(height: 16)
                    .background(Capsule().fill(CheckTheme.accent.opacity(0.22)))
                    .fixedSize()
            }
            Spacer(minLength: 4)
            if let dateCaption {
                Text(dateCaption)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: Self.dateWidth, alignment: .trailing)
                    .accessibilityLabel(dateCaption + " 달성")
            }
            // String(...) 인 이유: 보간(`"\(entry.bestScore)점"`)은 로캘 자리수 구분을 붙여 만점에서
            // "1,000점"이 된다 — 이 46pt 예산이 재던 글자보다 넓고, 게임 쪽 "1000" 표기와도 갈린다.
            Text(Self.scoreLabel(entry.bestScore, kind: kind))
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: Self.scoreWidth(for: kind), alignment: .trailing)
        }
        .padding(.leading, Self.leadingPadding)
        .padding(.trailing, Self.trailingPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(stroke, lineWidth: 1))
        .modifier(MiniGameSidebarHelp(text: help))
    }

    /// 순위 배지(원형 22). 메달 색 안의 글자는 **검정**이다 — 금·은색 위 흰 글자는 대비가 무너진다.
    private var badge: some View {
        Text("\(rank)")
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(medal == nil ? CheckTheme.secondaryText : Color.black.opacity(0.78))
            .frame(width: Self.badgeSize, height: Self.badgeSize)
            .background(Circle().fill(medal ?? Color.white.opacity(0.05)))
            .overlay(Circle().stroke(medal == nil ? CheckTheme.border : Color.clear, lineWidth: 1))
    }

    private var fill: Color {
        if isMe { return CheckTheme.accent.opacity(0.10) }
        return CheckTheme.fieldFill
    }

    private var stroke: Color {
        if isMe { return CheckTheme.accent.opacity(0.45) }
        // 1위만 살짝 더 강조 — 목록 맨 위가 "오늘의 1등"으로 읽혀야 한다.
        if rank == 1 { return MiniGameMedal.gold.opacity(0.35) }
        return CheckTheme.border
    }
}

/// 순위 열 머리의 [오늘 | 역대] 전환(v0.3.67). **한 캡슐 안의 두 칸**이다 — 떨어진 칩 둘이면 v0.3.68 까지 게임 열 머리에
/// 있던 종류 칩 줄(게임 고르기 — v0.3.69 부터 왼쪽 사이드바)과 같은 물건으로 읽혔다. 고른 칸의 말씨는 accent 채움 + 테두리다.
/// 렌더 테스트가 단독으로 폭을 잰다(internal) — 머리글 314pt 에 제목·인원 칩과 함께 서야 한다.
struct MiniGameBoardScopePicker: View {
    let selected: MiniGameBoardScope
    let onSelect: (MiniGameBoardScope) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(MiniGameBoardScope.allCases) { scope in
                let isSelected = scope == selected
                Button { onSelect(scope) } label: {
                    Text(scope.label)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(isSelected ? CheckTheme.accent : CheckTheme.secondaryText)
                        .padding(.horizontal, 9)
                        .frame(height: 20)
                        .background(Capsule().fill(isSelected ? CheckTheme.accent.opacity(0.20) : Color.clear))
                        .overlay(Capsule().stroke(isSelected ? CheckTheme.accent.opacity(0.55) : Color.clear, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                // 단추 글자 두 자("오늘")만으로는 무엇을 고르는지 안 들린다 — 보이스오버에는 판 이름을 준다.
                .accessibilityLabel(scope.boardTitle)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.white.opacity(0.04)))
        .overlay(Capsule().stroke(CheckTheme.border, lineWidth: 1))
        .fixedSize()
    }
}

/// [다시 시도] — CheckMenuView 의 PanelRetryButton 과 같은 수치(그쪽은 private).
private struct MiniGameRetryButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("다시 시도", systemImage: "arrow.clockwise")
                .font(.caption2.weight(.bold))
                .foregroundStyle(CheckTheme.accent)
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(CheckTheme.accent.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(CheckTheme.accent.opacity(0.35), lineWidth: 1))
                )
                .fixedSize()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 〔게임 스위치 12-12〕 사이드바 줄 숨기기

/// 사이드바에서 서버가 꺼서 숨길 같이 하기 줄의 이름(`MiniGameSidebarRow.title`). 사이드바가 같이 하기 칸에 넣는다.
private struct MiniGameSwitchHiddenRowsKey: EnvironmentKey {
    static let defaultValue: Set<String> = []
}

extension EnvironmentValues {
    var miniGameSwitchHiddenRows: Set<String> {
        get { self[MiniGameSwitchHiddenRowsKey.self] }
        set { self[MiniGameSwitchHiddenRowsKey.self] = newValue }
    }
}

extension MiniGameDuelDoor {
    /// 이 문의 사이드바 줄 이름(문 단추마다의 `title` — 줄 숨기기가 이 글자로 가린다).
    var sidebarRowTitle: String {
        switch self {
        case .gomoku: MiniGameGomokuEntryButton.title
        case .chess: MiniGameChessEntryButton.title
        case .tetris: MiniGameTetrisDuelEntryButton.title
        case .rummy: MiniGameRummyEntryButton.title
        case .reversi: MiniGameReversiEntryButton.title
        case .mahjong: MiniGameMahjongEntryButton.title
        case .crossyDuel: MiniGameCrossyDuelEntryButton.title
        case .alkkagi: MiniGameAlkkagiEntryButton.title
        case .yut: MiniGameYutEntryButton.title
        case .tug: MiniGameTugEntryButton.title
        case .hillDuel: MiniGameHillDuelEntryButton.title
        case .bumpSoccer: MiniGameBumpSoccerEntryButton.title
        case .tankDuel: MiniGameTankDuelEntryButton.title
        }
    }
}

/// 게임 창 아래 띠 오른쪽의 [자랑하기] 한 줄(0.4.9 · 12-18 기능 조사 16번 — 두 폰과 같은 글).
/// 준비 · 보내는 중 · 보냄: '오늘 순위에서 ○○님을 앞질렀어요' + [자랑하기] / […] / [보냈어요](눌리지 않음). 실패: 까닭(빨강) + [다시 보내기].
struct MiniGameBragStrip: View {
    let brag: MiniGameBrag
    let onSend: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(brag.state == .failed ? (brag.failure ?? MiniGameBragText.line(brag.peerName)) : MiniGameBragText.line(brag.peerName))
                .font(.caption2)
                .foregroundStyle(brag.state == .failed ? CheckTheme.danger : CheckTheme.secondaryText)
                .lineLimit(1)
                .truncationMode(.middle)
                .minimumScaleFactor(0.8)
            GroupSmallButton(title: Self.buttonTitle(brag.state), prominent: brag.state != .sent,
                             enabled: brag.state == .ready || brag.state == .failed, action: onSend)
        }
        .accessibilityElement(children: .contain)
    }

    nonisolated static func buttonTitle(_ state: MiniGameBrag.State) -> String {
        switch state {
        case .ready: MiniGameBragText.button
        case .sending: "…"
        case .sent: MiniGameBragText.sent
        case .failed: MiniGameBragText.retry
        }
    }
}
