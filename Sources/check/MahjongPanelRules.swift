import SwiftUI
import CheckCore

// MARK: - 아잉 마작 규칙 · 역 · 점수표 창 (SPEC §5.7)
//
// 줄 목록 + 예시 손 그림(툴팁만으로 설명하지 않는다). 다른 마작 서비스 이름은 쓰지 않는다 — "가장 널리 쓰이는 온라인 리치 마작
// 규칙과 같아요" 같은 설명만. 넣지 않는 것: 추천 버림패 · 위험 표시 · 샹텐 수 숫자 · 효율 계산기(UX:446-452).
// 점수표 숫자는 규칙 Swift(`MahjongScoring.scoreOf`)에서 — 화면이 숫자를 손으로 적지 않는다.

enum MahjongRulesText {
    /// (제목, 설명, 예시 손 — `MahjongTiles.parse` 표기).
    static let rules: [(title: String, detail: String, example: String)] = [
        ("목표", "4몸통(같은 패 셋 또는 이어진 셋) + 1머리(같은 패 둘)를 먼저 만들면 화료예요.", "123m456p789s11122z"),
        ("역이 하나는 있어야 화료", "리치 · 멘젠쯔모 · 탕야오(2~8만 쓴 손) · 역패(백·발·중 셋)가 가장 흔해요.", "234m345p456s678s55p"),
        ("버리기 · 울기", "내 차례에 한 장 가져와 한 장 버려요. 남이 버린 패로 퐁(같은 패 셋)·깡(넷)·론을 할 수 있고, "
            + "치(이어진 셋)는 왼쪽 사람이 버린 패로만 돼요.", ""),
        ("리치", "울지 않은 손이 텐파이(한 장만 더 오면 화료)일 때 1000점을 걸고 선언해요. 그 뒤로는 손을 바꿀 수 없어요.", ""),
        ("후리텐", "기다리는 패를 내가 이미 버렸다면 론으로 날 수 없어요. 쯔모로는 날 수 있어요.", ""),
        ("유국", "패산이 다 떨어지면 텐파이한 사람이 노텐인 사람에게서 점수를 받아요.", ""),
        ("판 길이", "동풍전(동장 4국, 기본) · 반장전(동·남장 8국). 마지막에 1위가 30000점 미만이면 연장해요.", ""),
        ("생각 시간", "한 번에 5초 + 국마다 예비 20초 · 넘기면 저절로 버리거나 넘겨요. 날 수 있으면 저절로 화료해요.", ""),
        ("자리 비움", "창을 닫거나 [나가기]를 눌러도 판은 끝까지 가요. 차례가 오면 저절로 버리고, 손패를 한 번 누르면 돌아와요.", ""),
        ("판돈", "시작할 때 넷 모두에게서 판돈을 걷고 1위 +2N · 2위 본전 · 3·4위 −N 으로 나눠요. 새로 생기는 루비는 없어요.", ""),
    ]

    static let footer = "가장 널리 쓰이는 온라인 리치 마작 규칙과 같아요 · 적도라 3장 · 쿠이탕 있음 · 후리텐·쿠이카에 있음"

    /// 역 표(멘젠 판 · 울음 판 — nil 은 멘젠만). 역만은 판 대신 "역만".
    static let yakuTable: [(yaku: MahjongYaku, closed: Int, open: Int?)] = [
        (.riichi, 1, nil), (.doubleRiichi, 2, nil), (.ippatsu, 1, nil), (.menzenTsumo, 1, nil), (.pinfu, 1, nil),
        (.iipeikou, 1, nil), (.tanyao, 1, 1), (.yakuhaiHaku, 1, 1), (.yakuhaiHatsu, 1, 1), (.yakuhaiChun, 1, 1),
        (.bakaze, 1, 1), (.jikaze, 1, 1), (.chankan, 1, 1), (.rinshan, 1, 1), (.haitei, 1, 1), (.houtei, 1, 1),
        (.chiitoitsu, 2, nil), (.sanshoku, 2, 1), (.ittsu, 2, 1), (.chanta, 2, 1), (.toitoi, 2, 2), (.sanankou, 2, 2),
        (.sanshokuDoukou, 2, 2), (.sankantsu, 2, 2), (.honroutou, 2, 2), (.shousangen, 2, 2), (.honitsu, 3, 2),
        (.junchan, 3, 2), (.ryanpeikou, 3, nil), (.chinitsu, 6, 5),
    ]

    static let yakumanList: [MahjongYaku] = [
        .heavenly, .earthly, .kokushi, .kokushi13, .suuankou, .suuankouTanki, .daisangen, .shousuushii, .daisuushii,
        .tsuuiisou, .ryuuiisou, .chinroutou, .suukantsu, .chuuren, .junseiChuuren,
    ]

    /// 점수표 칸(부 × 판).
    static let fuRows = [30, 40, 50, 60, 70]
    static let hanColumns = [1, 2, 3, 4]
}

/// 역 목록의 '지금 손으로 될 수 있는 역' 점(§5.7 · UX:436 보조 #9) — **내 손 + 공개 정보만**, R 표면(`MahjongScoring.evaluate`)으로.
///
/// 싸고 틀리지 않는 경우만 센다: ① 쯔모한 패를 쥐고 있으면(14장) 그 패로 쯔모 화료가 되는가 ② 13장이면 텐파이일 때
/// 기다리는 패마다 론·쯔모로 화료해 본다(대기 = 서버 `my_waits`, 없으면 R `MahjongHand.waits`). 둘 다 화료 꼴일 때 붙는 역만이고,
/// 텐파이 전 손의 '나중에 될지도 모르는 역'은 점을 찍지 않는다(추측이라 틀릴 위험이 크고, 효율 계산기 금지와 같은 선 — UX:446-452).
/// 일발·영상개화·창깡·해저·하저·천화 같은 '그 순간'의 역은 넣지 않는다(공개 정보로 미리 알 수 없다). 많아야 13대기 × 2 = 26번 계산.
enum MahjongPossibleYaku {
    static func of(_ payload: MahjongStatePayload) -> Set<MahjongYaku> {
        guard let hand = payload.myHand, !hand.isEmpty, let row = payload.mySeatRow else { return [] }
        let wireMelds = row.melds ?? []
        let melds = wireMelds.compactMap(\.meld)
        guard melds.count == wireMelds.count, let seatWind = row.wind.flatMap(MahjongWind.init(rawValue:)) else { return [] }
        let round = payload.match?.round ?? 0
        let roundWind = MahjongWind.allCases[max(0, min(3, round))]
        let riichi = row.riichi == true
        func yaku(closed: [MahjongTile], win: MahjongTile, tsumo: Bool) -> [MahjongYaku] {
            let context = MahjongWinContext(closed: closed, melds: melds, win: win, tsumo: tsumo, seatWind: seatWind,
                                            roundWind: roundWind, riichi: riichi)
            guard case .success(let score) = MahjongScoring.evaluate(context), score.agari else { return [] }
            return score.yaku.map(\.yaku)
        }
        if let drawn = payload.myDrawn {
            return Set(yaku(closed: hand, win: drawn, tsumo: true))
        }
        let waits = payload.myWaits.flatMap { $0.isEmpty ? nil : $0 }
            ?? MahjongHand.waits(MahjongTiles.counts34(hand), melds: melds.count)
        let used = Set(hand.map(\.id) + melds.flatMap { $0.tiles.map(\.id) })
        var out = Set<MahjongYaku>()
        for kind in waits where (0..<34).contains(kind) {
            // 그 종류의 내 손에 없는 패 한 장(적5 는 피한다 — 적도라는 역이 아니다).
            guard let tile = [3, 2, 1, 0].lazy.compactMap({ MahjongTile(id: kind * 4 + $0) })
                .first(where: { !used.contains($0.id) && !$0.isRed }) else { continue }
            out.formUnion(yaku(closed: hand, win: tile, tsumo: false))
            out.formUnion(yaku(closed: hand, win: tile, tsumo: true))
        }
        return out
    }
}

extension MahjongText {
    static let possibleYakuLegend = "● 지금 손으로 될 수 있는 역(내 손과 공개된 정보로만)"
    static var rulesTitle: String { "\(title) 규칙" }
}

/// 규칙 세 탭의 색 · 짜임 — 판 화면 덮개(980×600 · 0.4.6 그대로)와 대기창 시트(0.4.7 공용 토큰 · 인계 §12 M7 '주황 소제목 → 라벤더 ·
/// 글 2')가 같은 내용을 같은 길로 그린다.
struct MahjongRulesStyle {
    let title: Color
    let text: Color
    let secondary: Color
    let cellFill: Color
    /// 점수표 두 칸(자 · 친)을 위아래로(좁은 대기창 시트 — 칸 글이 잘리지 않게).
    let stacksScoreGrids: Bool

    static let board = MahjongRulesStyle(title: CheckTheme.pending, text: CheckTheme.primaryText, secondary: CheckTheme.secondaryText,
                                         cellFill: CheckTheme.fieldFill, stacksScoreGrids: false)
    static var lobby: MahjongRulesStyle {
        MahjongRulesStyle(title: DuelLobbyTheme.accent, text: DuelLobbyTheme.label2, secondary: DuelLobbyTheme.label3Text,
                          cellFill: DuelLobbyTheme.fill, stacksScoreGrids: true)
    }
}

/// 판 화면 [규칙] · [역] · [점수표] 덮개(980×600 — 0.4.6 그대로. 판 화면은 색만 — 고른 탭 글이 라벤더 위 잉크).
struct MahjongRulesSheet: View {
    let store: MahjongStore
    let tab: MahjongRulesTab
    let onSelect: (MahjongRulesTab) -> Void
    let onClose: () -> Void
    /// [처음이에요 다시 보기](§5.7 — 연습판은 열지 않는다).
    var onReopenGuide: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(MahjongText.rulesTitle).font(.title3.weight(.heavy))
                MahjongChoiceRow(options: [(MahjongRulesTab.rules, MahjongText.rules), (.yaku, MahjongText.yaku),
                                           (.scores, MahjongText.scoreTable)],
                                 selected: tab, onSelect: onSelect)
                    .frame(width: 300)
                Spacer()
                MahjongCapsuleButton(title: MahjongText.close, tint: CheckTheme.secondaryText, filled: false, height: 30,
                                     action: onClose)
                    .frame(width: 80)
            }
            MahjongRulesBody(store: store, tab: tab, style: .board)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Text(MahjongRulesText.footer).font(.caption2).foregroundStyle(CheckTheme.secondaryText)
                Spacer(minLength: 8)
                if tab == .rules {
                    MahjongCapsuleButton(title: MahjongText.guideReopen, tint: CheckTheme.working, filled: false, height: 28,
                                         action: onReopenGuide)
                        .frame(width: 170)
                }
            }
        }
        .padding(20)
        .frame(width: MahjongWindowLayout.rulesSize.width, height: MahjongWindowLayout.rulesSize.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18).fill(CheckTheme.panelElevated))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(CheckTheme.border, lineWidth: 1))
    }
}

/// 대기창 규칙 시트 — 머리 책 단추에서(인계 §5.2). 머리 아래로 내려오는 시트(대기창 폭 − 좌우 18 · 메뉴 면 · 아래 모서리 20)에
/// 지금 세 탭 [규칙 │ 역 │ 점수표] 그대로. 규칙 탭 맨 위에 로비에서 뺀 머리 부제 · 안내 글을 모은다. 본문은 넘치면 스크롤.
/// 공용 `DuelRulesSheet` 는 탭 · 아래 글 자리가 없어 같은 토큰으로 이 안에서 짓는다(시트 모양은 `DuelLobbySheet` 와 같은 값).
struct MahjongLobbyRulesSheet: View {
    static let width = DuelLobbyLayout.contentSize.width - DuelLobbyLayout.sidePadding * 2
    /// 본문 높이 — 머리 아래 548 에서 시트 머리 36 · 아래 글 34 · [닫기] 44 · 사이 14+12+12 · 위아래 18 을 뺀 자리(시트 540).
    static let bodyHeight: CGFloat = 352

    let store: MahjongStore
    let tab: MahjongRulesTab
    var scrolls = true
    let onSelect: (MahjongRulesTab) -> Void
    let onClose: () -> Void
    var onReopenGuide: () -> Void = {}

    private static let tabs: [(MahjongRulesTab, String)] = [(.rules, MahjongText.rules), (.yaku, MahjongText.yaku),
                                                           (.scores, MahjongText.scoreTable)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(MahjongText.rulesTitle)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DuelLobbyTheme.label)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                DuelLobbySmallPicker(choices: Self.tabs.map { DuelLobbyChoice(title: $0.1) },
                                     selection: Binding(get: { Self.tabs.firstIndex { $0.0 == tab } ?? 0 },
                                                        set: { onSelect(Self.tabs[$0].0) }))
                    .frame(width: 252)
            }
            // 본문 높이는 탭마다 같다(탭을 바꿔도 시트가 출렁이지 않게) — 넘치면 스크롤(렌더 시험은 잘라 그린다).
            Group {
                if scrolls {
                    ScrollView(.vertical) { content }.scrollIndicators(.automatic)
                } else {
                    content
                }
            }
            .frame(height: Self.bodyHeight, alignment: .top)
            .clipped()
            .padding(.top, 14)
            HStack(alignment: .center, spacing: 10) {
                Text(MahjongRulesText.footer)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label3Text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                if tab == .rules {
                    DuelLobbyButton(title: MahjongText.guideReopen, kind: .secondary, action: onReopenGuide)
                }
            }
            .frame(height: DuelLobbyLayout.smallButtonHeight)
            .padding(.top, 12)
            DuelLobbyButton(title: DuelLobbyText.close, kind: .secondary, height: DuelLobbyLayout.largeButtonHeight,
                            fillsWidth: true, action: onClose)
                .keyboardShortcut(.cancelAction)
                .padding(.top, 12)
        }
        .padding(18)
        .frame(width: Self.width, alignment: .leading)
        .background(
            UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous)
                .fill(DuelLobbyTheme.menu)
                .shadow(color: .black.opacity(0.5), radius: 17, y: 12)
        )
        .overlay(
            UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            if tab == .rules {
                // 로비에서 뺀 머리 부제 · 안내 글(인계 §5.2).
                VStack(alignment: .leading, spacing: 4) {
                    Text(MahjongText.subtitle)
                    Text(MahjongText.noRoomHint)
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
            }
            MahjongRulesBody(store: store, tab: tab, style: .lobby)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// 세 탭 본문(규칙 두 칸 · 역 세 칸 + 역만 · 점수표 자 / 친) — 글 · 숫자는 한 곳(`MahjongRulesText` · `MahjongScoring`).
struct MahjongRulesBody: View {
    let store: MahjongStore
    let tab: MahjongRulesTab
    let style: MahjongRulesStyle

    var body: some View {
        switch tab {
        case .rules: rulesBody
        case .yaku: yakuBody
        case .scores: scoresBody
        }
    }

    // MARK: 규칙

    private var rulesBody: some View {
        let rows = MahjongRulesText.rules
        let half = (rows.count + 1) / 2
        return HStack(alignment: .top, spacing: 16) {
            column(Array(rows[0..<half]))
            column(Array(rows[half...]))
        }
    }

    private func column(_ rows: [(title: String, detail: String, example: String)]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.title).font(.callout.weight(.bold)).foregroundStyle(style.title)
                    Text(row.detail).font(.caption).foregroundStyle(style.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if let tiles = MahjongTiles.parse(row.example), !tiles.isEmpty {
                        MahjongTileStrip(tiles: tiles.enumerated().map { MahjongStripTile(face: MahjongTileFace($1), size: .smallMeld,
                                                                                          origin: CGPoint(x: CGFloat($0) * 25, y: 0)) },
                                         size: CGSize(width: CGFloat(tiles.count) * 25, height: 32), cornerLabels: false,
                                         accessibilityText: "\(row.title) 예시 손")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: 역

    private var yakuBody: some View {
        let table = MahjongRulesText.yakuTable
        let third = (table.count + 2) / 3
        // 판을 보고 있을 때만(로비의 규칙 창엔 손이 없다).
        let possible = store.table.map(MahjongPossibleYaku.of) ?? []
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(0..<3, id: \.self) { column in
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(table.dropFirst(column * third).prefix(third).enumerated()), id: \.offset) { _, row in
                            HStack(spacing: 6) {
                                if possible.contains(row.yaku) {
                                    Circle().fill(CheckTheme.accent).frame(width: 7, height: 7)
                                        .accessibilityLabel("지금 될 수 있는 역")
                                }
                                Text(row.yaku.koreanName).font(.caption.weight(.semibold))
                                Spacer()
                                Text(row.open.map { "\(row.closed)판 · 울면 \($0)판" } ?? "\(row.closed)판 · 멘젠만")
                                    .font(.caption.monospacedDigit()).foregroundStyle(style.secondary)
                            }
                            .padding(.horizontal, 8)
                            .frame(height: 22)
                            .background(RoundedRectangle(cornerRadius: 6).fill(style.cellFill))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            if !possible.isEmpty {
                Text(MahjongText.possibleYakuLegend).font(.caption.weight(.semibold)).foregroundStyle(CheckTheme.accent)
            }
            Text("역만").font(.callout.weight(.bold)).foregroundStyle(style.title)
            Text(MahjongRulesText.yakumanList.map(\.koreanName).joined(separator: " · "))
                .font(.caption).foregroundStyle(style.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 점수표

    @ViewBuilder
    private var scoresBody: some View {
        if style.stacksScoreGrids {
            VStack(alignment: .leading, spacing: 14) {
                scoreGrid(dealer: false, title: "자(친이 아닐 때)")
                scoreGrid(dealer: true, title: "친")
            }
        } else {
            HStack(alignment: .top, spacing: 16) {
                scoreGrid(dealer: false, title: "자(친이 아닐 때)")
                scoreGrid(dealer: true, title: "친")
            }
        }
    }

    private func scoreGrid(dealer: Bool, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout.weight(.bold)).foregroundStyle(style.title)
            HStack(spacing: 0) {
                Text("부 \\ 판").frame(width: 56, alignment: .leading)
                ForEach(MahjongRulesText.hanColumns, id: \.self) { han in Text("\(han)판").frame(maxWidth: .infinity) }
            }
            .font(.caption.weight(.semibold)).foregroundStyle(style.secondary)
            ForEach(MahjongRulesText.fuRows, id: \.self) { fu in
                HStack(spacing: 0) {
                    Text("\(fu)부").frame(width: 56, alignment: .leading)
                    ForEach(MahjongRulesText.hanColumns, id: \.self) { han in
                        Text(cell(han: han, fu: fu, dealer: dealer)).frame(maxWidth: .infinity)
                    }
                }
                .font(.caption.monospacedDigit())
                .frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 6).fill(style.cellFill))
            }
            ForEach([(5, "만관"), (6, "하네만"), (8, "배만"), (11, "삼배만")], id: \.0) { han, name in
                limitRow(name: name, han: han, dealer: dealer)
            }
            limitRow(name: "역만", han: 13, dealer: dealer, yakuman: 1)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func limitRow(name: String, han: Int, dealer: Bool, yakuman: Int = 0) -> some View {
        let ron = MahjongScoring.scoreOf(han: han, fu: 30, dealer: dealer, tsumo: false, yakuman: yakuman)
        let tsumo = MahjongScoring.scoreOf(han: han, fu: 30, dealer: dealer, tsumo: true, yakuman: yakuman)
        return HStack {
            Text(name).font(.caption.weight(.semibold))
            Spacer()
            Text("론 \(ron.total.formatted()) · 쯔모 \(tsumoText(tsumo.points, dealer: dealer))")
                .font(.caption.monospacedDigit())
        }
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(RoundedRectangle(cornerRadius: 6).fill(style.cellFill))
    }

    /// 칸: "론 N / 쯔모 a·b"(자) · "론 N / 쯔모 a 모두"(친).
    private func cell(han: Int, fu: Int, dealer: Bool) -> String {
        let ron = MahjongScoring.scoreOf(han: han, fu: fu, dealer: dealer, tsumo: false)
        let tsumo = MahjongScoring.scoreOf(han: han, fu: fu, dealer: dealer, tsumo: true)
        return "\(ron.total) / \(tsumoText(tsumo.points, dealer: dealer))"
    }

    private func tsumoText(_ points: MahjongPoints, dealer: Bool) -> String {
        if dealer { return "\(points.fromEach ?? 0)∀" }
        return "\(points.fromChild ?? 0)·\(points.fromDealer ?? 0)"
    }
}
