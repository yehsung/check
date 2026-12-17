#if os(iOS)
import CheckCore
import SwiftUI

// 순위판 행 문법 — **순위 탭**(팀 리그 · AI 토큰 · 미니게임)과 **게임 탭**(미니게임 '오늘 순위' · 결과 화면)이 한 벌을 쓴다.
//
// 통합 때 승격했다: 두 탭이 어제 1등 행과 순위 한 행을 각자 만들어, 같은 데이터가 화면마다 다른 부품으로 보였다
// (비평 4a "어제 1등: 순위 탭은 왕관·무테 카드·초록 칩, 게임 화면은 크림색 테두리 상자와 주황 칩" · 4b "센터 배지 자리").
// 치수는 시안 B 05·06 을 따른다: 순위 원 24 · 사이 10 · 얼굴 36(리그·토큰)/30(미니게임) · 행 48 · 내 행 파랑 6%.

/// 순위판 행 치수(시안 `.b-lg-row` · `.b-mg-row`). 얼굴은 글자를 따라 커지고(`MobileAvatarScale`), 구분선 시작점도 같은 배율로 옮긴다.
package enum RankRowMetrics {
    /// 순위 숫자 ↔ 얼굴 ↔ 이름 사이(〔새 디자인 C16〕 12).
    package static let gap: CGFloat = 12
    /// 줄 최소 높이(〔새 디자인 C16〕 56).
    package static let minHeight: CGFloat = MobileTheme.rowHeightTwoLine
    /// 얼굴 한 변(〔새 디자인 C16〕 40 — 사진 우선).
    package static let face: CGFloat = 40

    /// 구분선 시작점 = 이름 글자가 시작하는 x. 접근성 글자 크기에서는 행이 두 줄로 쌓여 얼굴 폭이 뜻을 잃으므로 카드 안쪽 여백까지만.
    package static func dividerInset(rankSide: CGFloat, faceBase: CGFloat, textScale: CGFloat, isAccessibilitySize: Bool) -> CGFloat {
        if isAccessibilitySize { return MobileTheme.cardPadding }
        return MobileTheme.cardPadding + rankSide + gap + MobileAvatarScale.side(base: faceBase, textScale: textScale) + gap
    }
}

/// 순위판 행에서 쓰는 치수 읽기(글자 배율 · 순위 원 크기 — 공용 부품과 같은 기준 글자).
package struct RankRowScaledMetrics: DynamicProperty {
    @ScaledMetric(relativeTo: .body) package var textScale: CGFloat = 1
    @ScaledMetric(relativeTo: .subheadline) package var rankSide: CGFloat = 16
    @Environment(\.dynamicTypeSize) package var dynamicTypeSize

    package init() {}

    package func dividerInset(faceBase: CGFloat) -> CGFloat {
        RankRowMetrics.dividerInset(rankSide: rankSide, faceBase: faceBase, textScale: textScale,
                                    isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
    }

    /// 윗줄 맞춤 행에서 순위 원을 얼굴 가운데 높이로 내리는 양(시안 `.b-lg-row .b-rank{margin-top:6px}` = (36 − 24) / 2).
    package func badgeTopOffset(faceBase: CGFloat) -> CGFloat {
        max(0, (MobileAvatarScale.side(base: faceBase, textScale: textScale) - rankSide) / 2)
    }
}

/// 인셋 그룹 **안의 한 행**. 행마다 카드가 아니라 한 그룹 안의 행이다(비평 3 "목록 밀도" — 맥의 절반 이하였다).
/// 내 행(내 팀)은 공용 강조 파랑 6%. 구분선은 이름 글자 시작점부터, 마지막 행은 긋지 않는다.
package struct RankRow<Content: View>: View {
    private let isMine: Bool
    private let isLast: Bool
    private let dividerInset: CGFloat
    private let minHeight: CGFloat
    private let verticalPadding: (top: CGFloat, bottom: CGFloat)
    private let content: Content

    package init(
        isMine: Bool,
        isLast: Bool,
        dividerInset: CGFloat,
        minHeight: CGFloat = RankRowMetrics.minHeight,
        verticalPadding: (top: CGFloat, bottom: CGFloat) = (10, 10),
        @ViewBuilder content: () -> Content
    ) {
        self.isMine = isMine
        self.isLast = isLast
        self.dividerInset = dividerInset
        self.minHeight = minHeight
        self.verticalPadding = verticalPadding
        self.content = content()
    }

    package var body: some View {
        GroupRow(
            divider: isLast ? .none : .inset(dividerInset),
            minHeight: minHeight,
            padding: EdgeInsets(top: verticalPadding.top, leading: MobileTheme.cardPadding,
                                bottom: verticalPadding.bottom, trailing: MobileTheme.cardPadding)
        ) {
            content
        }
        .rankRowSurface(isMine: isMine, standsAlone: false, padding: 0, cornerRadius: 0)
    }
}

/// 행 머리(순위 원 · 얼굴) + 본문. 보통 크기는 가로 한 줄, **접근성 글자 크기**에서는 머리를 위 한 줄로 올려 본문에 폭을 다 준다
/// (큰 글자 실측: 가로 그대로면 이름이 한 글자씩 꺾이고 숫자가 잘렸다).
package struct RankRowBody<Face: View, Content: View>: View {
    private let rank: Int
    private let alignment: VerticalAlignment
    private let badgeTopOffset: CGFloat
    private let face: Face
    private let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// - Parameter badgeTopOffset: 윗줄 맞춤 행(팀 리그)에서 순위 원을 얼굴 가운데 높이로 내리는 양.
    package init(
        rank: Int,
        alignment: VerticalAlignment = .center,
        badgeTopOffset: CGFloat = 0,
        @ViewBuilder face: () -> Face,
        @ViewBuilder content: () -> Content
    ) {
        self.rank = rank
        self.alignment = alignment
        self.badgeTopOffset = badgeTopOffset
        self.face = face()
        self.content = content()
    }

    package var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: RankRowMetrics.gap) {
                    RankBadge(rank: rank)
                    face
                }
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: alignment, spacing: RankRowMetrics.gap) {
                RankBadge(rank: rank)
                    .padding(.top, alignment == .top ? badgeTopOffset : 0)
                face
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// 순위판 행의 얼굴: 내 행도 남과 같은 `PersonAvatar`(사진 → 착용 캐릭터 → 이니셜) — 12-06 대표 결정 #d_ZyQZSTg31DEm
/// "목록·대화는 누구든 사진, 크게 보이는 무대는 캐릭터". 내 행은 '나' 칩 · 파랑 칠로 가린다(얼굴로 가르지 않는다).
/// 점은 기본으로 그리지 않는다 — 순위판은 근무 상태판이 아니다. 예외는 그룹을 고른 근무 판의 사람 줄(〔1.0.25 출시 전 R03 · 시안 §1-6〕
/// '얼굴 40(사진 우선 · 근무 점)')뿐이고, 그 줄만 `status` 를 넘긴다.
package struct RankRowFace: View {
    private let name: String
    private let colorSeed: String
    private let url: URL?
    private let userID: String?
    private let base: CGFloat
    private let characterHint: String?
    private let status: PresenceStatus?

    /// - Parameters:
    ///   - userID: 그 행 사람의 사용자 id(착용 캐릭터를 찾는 열쇠). 사람이 아닌 행(팀 리그)은 nil — 이니셜로 남는다.
    ///   - characterHint: 줄이 이미 실어 온 착용값(표가 그 사람을 모를 때만 쓴다 — `PersonAvatar`).
    ///   - status: 얼굴 오른쪽 아래 근무 점(nil = 점 없음 — 기본).
    package init(name: String, colorSeed: String, url: URL?, userID: String?, base: CGFloat, characterHint: String? = nil,
                 status: PresenceStatus? = nil) {
        self.name = name
        self.colorSeed = colorSeed
        self.url = url
        self.userID = userID
        self.base = base
        self.characterHint = characterHint
        self.status = status
    }

    package var body: some View {
        PersonAvatar(name: name, colorSeed: colorSeed, status: status, url: url, userID: userID, size: base, characterHint: characterHint)
    }
}

/// 순위 값('968점') — 숫자 17/500 `label` + 꼬리 단위 13/500 `label2`(〔1.0.25 출시 전 R04 · 시안 §1-8〕). 단위가 없으면 숫자만.
package struct RankScoreValue: View {
    private let text: String

    package init(_ text: String) {
        self.text = text
    }

    package var body: some View {
        let parts = RankScoreParts.split(text)
        (Text(parts.number).font(MobileTheme.type17Num).foregroundStyle(MobileTheme.label)
            + Text(parts.unit).font(MobileTheme.type13).foregroundStyle(MobileTheme.label2))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel(Text(text))
    }
}

/// 어제 1등 한 줄(시안 B 06 `.b-champ`): 왕관 원 32 · "어제 1등" / 이름 + 센터 배지 + 점수 · 오른쪽 초록 획득 칩 [보석]+20 받음(1등 몫 — `rubyPrizes[0]`).
///
/// 〔1.0.25 출시 전 R04 · 12-11 시안 §1-8 ChampionRow 68〕 `face` 를 넘기면(순위 탭) 새 꼴이다: 얼굴 40(사진 우선) + 얼굴 오른쪽 위에 걸친
/// 왕관 원 22(`accentFill` · 기호 `onAccentFill`) · '어제 1등' 12/500 `label2` / 이름 15/600 + 지역 · 오른쪽 점수('972' + 작은 '점') ·
/// '[루비] 20 받음' 칩 26(`accentTint` · `accent` 12/600). 노란 왕관 · 초록 칩 없음. `face` 가 없으면(게임 탭) 예전 꼴 그대로다.
///
/// **'오늘 순위' 그룹과 다른 그룹**으로 떼어 첫 행처럼 읽히지 않게 한다(시안은 `b-group` 두 장) — 그래서 이 부품이 자기 인셋 그룹을
/// 두른다. 게임 탭 미니게임 화면과 순위 탭 미니게임 판이 **같은 이 부품**을 쓴다(비평 4a).
package struct ChampionRow: View {
    private let caption: String
    private let name: String
    private let center: String?
    private let score: String
    private let awarded: Int?
    private let awardedSuffix: String
    private let face: Face?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 새 꼴(순위 탭)의 얼굴 재료 — `PersonAvatar` 와 같은 열쇠(사진 → 착용 캐릭터 → 이니셜).
    package struct Face: Equatable, Sendable {
        package let userID: String?
        package let url: URL?

        package init(userID: String?, url: URL?) {
            self.userID = userID
            self.url = url
        }
    }

    /// - Parameters:
    ///   - caption: 위 줄("어제 1등").
    ///   - center: 센터 **서버 값**(`CenterLabel` 규약).
    ///   - score: 이미 꾸민 점수 글자("972점").
    ///   - awarded: 받은 루비(nil = 못 받았거나 모른다 → 칩 없음).
    ///   - face: 넘기면 시안 §1-8 새 꼴(얼굴 + 작은 왕관 원 · 보라 '20 받음' 칩). nil 이면 예전 꼴.
    package init(caption: String, name: String, center: String?, score: String, awarded: Int?, awardedSuffix: String = "받음", face: Face? = nil) {
        self.caption = caption
        self.name = name
        self.center = center
        self.score = score
        self.awarded = awarded
        self.awardedSuffix = awardedSuffix
        self.face = face
    }

    package var body: some View {
        if let face {
            faceStyle(face)
        } else {
            classic
        }
    }

    // MARK: 새 꼴(시안 §1-8)

    private func faceStyle(_ face: Face) -> some View {
        InsetGroup {
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        crownedFace(face)
                        faceTexts
                        HStack(spacing: 8) {
                            RankScoreValue(score)
                            tintGain
                        }
                    }
                } else {
                    HStack(alignment: .center, spacing: 12) {
                        crownedFace(face)
                        faceTexts
                        Spacer(minLength: 4)
                        RankScoreValue(score)
                        tintGain
                    }
                }
            }
            .padding(.horizontal, MobileTheme.cardPadding)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: Self.faceStyleMinHeight, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    /// 줄 높이(시안 `.champ` 68).
    static let faceStyleMinHeight: CGFloat = 68

    /// 얼굴 40 + 얼굴 오른쪽 위에 6 걸친 왕관 원 22(시안 `.champ .crown` left 40 · top 8 = 얼굴 왼쪽에서 24 · 얼굴 위로 6).
    private func crownedFace(_ face: Face) -> some View {
        PersonAvatar(name: name, url: face.url, userID: face.userID, size: RankRowMetrics.face)
            .overlay(alignment: .topTrailing) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(MobileTheme.onAccentFill)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(MobileTheme.accentFill))
                    .offset(x: 6, y: -6)
                    .accessibilityHidden(true)
            }
            .padding(.trailing, 6)
    }

    private var faceTexts: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(caption)
                .font(MobileTheme.type12Regular)
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
            PersonName(name, center: center, font: MobileTheme.type15Strong)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// '[루비] 20 받음' 칩 26 — `accentTint` 바탕 · `accent` 12/600(시안 `.champ .won`).
    @ViewBuilder
    private var tintGain: some View {
        if let awarded {
            HStack(spacing: 3) {
                RubyIcon(size: 14)
                Text("\(awarded) \(awardedSuffix)")
                    .font(MobileTheme.type12)
                    .monospacedDigit()
                    .foregroundStyle(MobileTheme.accent)
                    .lineLimit(1)
            }
            .padding(.leading, 7)
            .padding(.trailing, 9)
            .frame(minHeight: 26)
            .background(Capsule().fill(MobileTheme.accentTint))
            .fixedSize()
        }
    }

    // MARK: 예전 꼴(게임 탭)

    private var classic: some View {
        InsetGroup {
            GroupRow(divider: .none,
                     padding: EdgeInsets(top: 12, leading: MobileTheme.cardPadding, bottom: 12, trailing: MobileTheme.cardPadding)) {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 8) {
                        CrownBadge()
                        texts
                        gain
                    }
                } else {
                    CrownBadge()
                    texts
                    Spacer(minLength: 8)
                    gain
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private var accessibilityText: String {
        var parts = [caption, name]
        if let display = CenterLabel.display(center) { parts.append(display) }
        parts.append(score)
        if awarded != nil { parts.append("루비 \(awarded ?? 0)개 \(awardedSuffix)") }
        return parts.joined(separator: ", ")
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(caption)
                .font(MobileTheme.rowSubtitle)
                .foregroundStyle(MobileTheme.label2)
            if dynamicTypeSize.isAccessibilitySize {
                // 접근성 글자에서는 이름 줄이 늘 두 줄(이름 / 배지)이라 점수를 옆에 두면 가운데에 떠 보였다(실측) — 아래 줄로.
                VStack(alignment: .leading, spacing: 2) {
                    nameLine
                    scoreText
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 6) {
                        nameLine
                        scoreText
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        nameLine
                        scoreText
                    }
                }
            }
        }
    }

    private var nameLine: some View {
        PersonName(name, center: center)
    }

    private var scoreText: some View {
        Text(score)
            .font(MobileTheme.number(.callout, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label)
            .fixedSize()
    }

    @ViewBuilder
    private var gain: some View {
        if let awarded {
            RubyGain(awarded, suffix: awardedSuffix, style: .chip)
        }
    }
}
#endif
