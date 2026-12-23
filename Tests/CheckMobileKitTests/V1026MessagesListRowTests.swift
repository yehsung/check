import CoreGraphics
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.26 · 메시지 탭 목록 새 줄〕 대표 결재 #d_O5VZQj1ukw0m "사람 한명마다 칸을 여유롭게… 뭐가 닉네임이고 뭐가 마지막 대화내역인지도 모르겠고"
// 인계 `.claude/mobile-design-1207/msglist-1217/HANDOFF-msglist-row.md` · 시안 `mock/gen.py`(값은 CSS 그대로).
// 1:1 대화 줄(`MessagesThreadRow`)과 그룹 대화방 줄(`GroupChatRow`)은 iOS 층이라 macOS 스위트가 컴파일하지 못한다 —
// ① 값은 공용 `MessagesListRowLayout` 을 값으로 재고 ② 뷰가 그 값 · 글꼴 · 색을 쓰는지는 주석을 걷은 소스로 잰다(C09 줄 계약).

@Suite("1.0.26 메시지 탭 목록 줄 — 값")
struct V1026MessagesListRowValueTests {
    typealias L = MessagesListRowLayout

    @Test("줄 76 = 얼굴 52 + 위아래 12 · 좌우 16 · 얼굴 ↔ 글 14 · 구분선 82 · 이름 ↔ 글 3 · 시각 ↔ 배지 6 · 이름 옆 6 · 배지 20/6")
    func layoutValues() {
        #expect(L.face == 52)
        #expect(L.verticalPadding == 12)
        #expect(L.minRowHeight == 76)
        #expect(L.sidePadding == 16)
        #expect(L.faceTextGap == 14)
        #expect(L.dividerLeading(faceSide: L.face) == 82)
        #expect(L.namePreviewGap == 3)
        #expect(L.timeBadgeGap == 6)
        #expect(L.nameAccessoryGap == 6)
        #expect(L.badgeHeight == 20)
        #expect(L.badgeHorizontalPadding == 6)
        // 기준선: 1.0.25 값(얼굴 40 · 위아래 8 · 사이 12)이면 줄 56 · 구분선 68 — 새 값과 갈린다.
        #expect(40 + 8 * 2 != L.minRowHeight && 16 + 40 + 12 != L.dividerLeading(faceSide: L.face))
        // 1:1 얼굴은 글자를 따라 커진다 — 구분선은 잰 얼굴 지름을 따라간다(글 시작 = 16 + 얼굴 + 14).
        #expect(L.dividerLeading(faceSide: 78) == 108)
    }

    @Test("근무 점 = 얼굴 × 0.3 — 1.0.25 얼굴 40 · 점 12 비율 그대로(52 → 15.6 · 옛 상한 13 에 묶이지 않는다)")
    func statusDotKeepsRatio() {
        #expect(abs(L.statusDotSide(faceSide: 40) - 12) < 0.0001)
        #expect(abs(L.statusDotSide(faceSide: L.face) - 15.6) < 0.0001)
        #expect(L.statusDotSide(faceSide: L.face) > 13, "옛 상한 13 에 묶였다 — 얼굴만 커지고 점은 그대로면 비율이 깨진다")
    }

    @Test("마지막 대화는 한 줄 · 손쉬운 사용 글자 크기(AX)는 두 줄")
    func previewLines() {
        #expect(L.previewLines(accessibilitySize: false) == 1)
        #expect(L.previewLines(accessibilitySize: true) == 2)
    }

    @Test("그룹 줄 읽는 말: 화면에서 'n명'을 뺐어도 1.0.25 순서 그대로 — 이름 · 인원 · (알림 끔) · (시각) · 마지막 글 · (안 읽은 수)")
    func groupRowSpokenTextUnchanged() {
        let weekend = GroupChatRowState(id: "g-weekend", name: "주말 스터디", memberCount: 6, lastLine: "민준: 사진", unread: 3)
        #expect(GroupsRules.chatRowAccessibilityText(weekend, timeText: "13:56") == "주말 스터디, 6명, 13:56, 민준: 사진, 3")
        let soma = GroupChatRowState(id: "g-soma", name: "호두 연구소", memberCount: 79, lastLine: "다나: 금요일 리허설은 3시예요!", unread: 12, muted: true)
        #expect(GroupsRules.chatRowAccessibilityText(soma, timeText: "14:02") == "호두 연구소, 79명, 알림 끔, 14:02, 다나: 금요일 리허설은 3시예요!, 12")
        // 글이 없는 방 — 시각 · 배지 없이 빈 방 글.
        let empty = GroupChatRowState(id: "g-new", name: "새 방", memberCount: 2)
        #expect(GroupsRules.chatRowAccessibilityText(empty, timeText: nil) == "새 방, 2명, \(GroupsText.roomEmpty)")
        // 배지 글과 같은 '99+'.
        let busy = GroupChatRowState(id: "g-busy", name: "붐빔", memberCount: 40, lastLine: "가: 나", unread: 140)
        #expect(GroupsRules.chatRowAccessibilityText(busy, timeText: "어제").hasSuffix(", 99+"))
        // '@'(나를 부른 글)는 줄 말에 넣지 않는다 — 꼬리 값 `chatRowMentionValue` 가 따로 읽는다(두 번 읽지 않게).
        let called = GroupChatRowState(id: "g-at", name: "가", memberCount: 3, lastLine: "다: 회의 3시", unread: 1, mentionsUnread: true)
        #expect(GroupsRules.chatRowAccessibilityText(called, timeText: "13:00") == "가, 3명, 13:00, 다: 회의 3시, 1")
        #expect(GroupsRules.chatRowMentionValue(called) != nil)
    }
}

@MainActor
@Suite("1.0.26 메시지 탭 목록 줄 — 자리 계약(C09 · 주석 걷고)")
struct V1026MessagesListRowContractTests {
    static let tab = "Sources/CheckMobileKit/Messages/MessagesTab.swift"
    static let groupViews = "Sources/CheckMobileKit/Groups/GroupChatViews.swift"

    static func code(_ relative: String) throws -> String {
        try IntegrationContractTests.code(relative)
    }

    /// 빈칸 · 줄바꿈을 걷은 글 — 여러 줄에 걸친 호출을 줄 맞춤과 무관하게 잰다.
    static func flat(_ source: some StringProtocol) -> String {
        String(source.filter { !$0.isWhitespace })
    }

    /// 선언 머리부터 중괄호가 닫히는 곳까지.
    static func block(of marker: String, in source: String) throws -> String {
        let hit = try #require(source.range(of: marker), "'\(marker)' 를 못 찾았다(이름이 바뀌었나)")
        var depth = 0
        var started = false
        var out = ""
        for character in source[hit.upperBound...] {
            if character == "{" { depth += 1; started = true }
            if started { out.append(character) }
            if character == "}" {
                depth -= 1
                if started && depth == 0 { break }
            }
        }
        return out
    }

    @Test("1:1 줄: 얼굴 52 · 사이 14 · 이름 17/600 한 줄(지역 칩 없음 · 집중 칩만) · 글 15/400 label3Text(안 읽음 label2) · 시각 13/400 label3Text 늘 · 배지는 시각 아래 6")
    func threadRow() throws {
        let tab = try Self.code(Self.tab)
        let row = try Self.block(of: "struct MessagesThreadRow: View", in: tab)
        #expect(row.contains("static let avatarBase: CGFloat = MessagesListRowLayout.face"))
        #expect(row.contains("static let verticalPadding: CGFloat = MessagesListRowLayout.verticalPadding"))
        #expect(row.contains("MessagesListRowLayout.dividerLeading(faceSide: avatarSide)"))
        let body = try Self.block(of: "var body: some View", in: row)
        #expect(body.contains("HStack(alignment: .center, spacing: MessagesListRowLayout.faceTextGap)"))
        #expect(body.contains("statusDotRatio: MessagesListRowLayout.statusDotRatio"), "근무 점이 얼굴 비율을 안 따른다(옛 상한 13)")
        #expect(body.contains("VStack(alignment: .leading, spacing: MessagesListRowLayout.namePreviewGap)"))
        // 이름: 17/600 늘 · 한 줄 말줄임 · 집중 칩만 — 지역 칩(`center:`)과 안 읽음 굵기 갈래가 없다.
        #expect(Self.flat(body).contains(Self.flat("PersonName(row.peerName, chips: PersonName.focusChips(isFocused: isFocused), font: MobileTheme.type17, singleLine: true)")))
        #expect(!body.contains("center:"), "목록 줄에 지역 칩(서울 · 부산)이 되살아났다")
        #expect(!body.contains("type16"), "이름이 옛 16 단을 쓴다")
        // 마지막 대화: 15/400 · label3Text(안 읽은 줄만 label2).
        #expect(body.contains(".font(MobileTheme.type15Plain)"))
        #expect(body.contains(".foregroundStyle(row.isUnread ? MobileTheme.label2 : MobileTheme.label3Text)"))
        #expect(body.contains(".lineLimit(previewLines)"))
        #expect(row.contains("MessagesListRowLayout.previewLines(accessibilitySize: dynamicTypeSize.isAccessibilitySize)"))
        // 시각: 13/400 · label3Text 늘(강조색 · 굵게 없음) · 오른쪽 열 위 — 배지는 그 아래 6.
        #expect(body.contains("VStack(alignment: .trailing, spacing: MessagesListRowLayout.timeBadgeGap)"))
        #expect(Self.flat(body).contains(Self.flat("Text(row.timeText) .font(MobileTheme.type13Plain) .monospacedDigit() .foregroundStyle(MobileTheme.label3Text)")))
        #expect(!body.contains("MobileTheme.accent"), "시각 · 글에 강조색이 남았다(안 읽어도 파랑 · 굵게 안 씀)")
        #expect(!body.contains("type12"), "시각이 옛 12 단을 쓴다")
        let meta = try #require(body.range(of: "VStack(alignment: .trailing, spacing: MessagesListRowLayout.timeBadgeGap)"))
        #expect(body[meta.upperBound...].contains("MessagesCountBadge(text: countBadge)"), "배지가 시각 아래 열에 없다")
        // 두 모드 같은 배치 — 줄이 모드를 묻지 않는다(대표 고정 규칙: 색만 토큰).
        #expect(!row.contains("colorScheme"))
        // 목록: 위아래 12 · 좌우 16 · 구분선 = 글 시작.
        let list = try Self.block(of: "struct MessagesListView: View", in: tab)
        #expect(list.contains("padding: EdgeInsets(top: MessagesThreadRow.verticalPadding, leading: MessagesListRowLayout.sidePadding,"))
        #expect(list.contains("MessagesThreadRow.dividerLeading(avatarSide: MobileAvatarScale.side(base: MessagesThreadRow.avatarBase, textScale: textScale))"))
    }

    @Test("배지: 높이 20 · 좌우 6 · 12/700 · accentFill + onAccentFill(알림 끈 방 fill + label2)")
    func countBadge() throws {
        let badge = try Self.block(of: "struct MessagesCountBadge: View", in: try Self.code(Self.tab))
        #expect(badge.contains(".font(MobileTheme.type12Bold.monospacedDigit())"))
        #expect(badge.contains(".padding(.horizontal, MessagesListRowLayout.badgeHorizontalPadding)"))
        #expect(badge.contains(".frame(minWidth: MessagesListRowLayout.badgeHeight, minHeight: MessagesListRowLayout.badgeHeight)"))
        #expect(badge.contains(".foregroundStyle(muted ? MobileTheme.label2 : MobileTheme.onAccentFill)"))
        #expect(badge.contains(".background(Capsule().fill(muted ? MobileTheme.fill : MobileTheme.accentFill))"))
        // 알림 끈 방의 조용한 회색은 1.0.25 줄이 쓰던 C07 `CountBadge(muted:)` 와 같은 색 짝이다(파랑은 알림 켠 방만).
        let c07 = try Self.block(of: "package struct CountBadge: View", in: try Self.code("Sources/CheckMobileKit/Components/MobileComponents.swift"))
        #expect(c07.contains(".foregroundStyle(muted ? MobileTheme.label2 : MobileTheme.onAccentFill)"))
        #expect(c07.contains(".background(Capsule().fill(muted ? MobileTheme.fill : MobileTheme.accentFill))"))
        // 1:1 대화에는 알림 끔이 없다(줄 값 `MessagesThreadItem` 에 칸이 없다) — 늘 파랑 배지.
        let row = try Self.block(of: "struct MessagesThreadRow: View", in: try Self.code(Self.tab))
        #expect(row.contains("MessagesCountBadge(text: countBadge)") && !row.contains("muted"))
    }

    @Test("그룹 줄: 표지 52(모서리 = 공용 표지 규칙) · 'n명' 없음 · 이름 17/600 + 빗금 종(사이 6) · 글 15/400 · 시각 13/400 label3Text 늘 · '@' + 배지 시각 아래(알림 끈 방 회색) · 위아래 12 · 구분선 글 시작")
    func groupRow() throws {
        let views = try Self.code(Self.groupViews)
        let row = try Self.block(of: "private struct GroupChatRow: View", in: views)
        #expect(row.contains("static let coverSide: CGFloat = MessagesListRowLayout.face"))
        #expect(row.contains("GroupBadgeIcon(name: row.name, url: row.photoURL, size: Self.coverSide).accessibilityHidden(true)"))
        #expect(row.contains("HStack(alignment: .center, spacing: MessagesListRowLayout.faceTextGap)"))
        #expect(!row.contains("GroupsText.memberCount("), "목록 줄 화면에 'n명'이 되살아났다(대화방 머리 · 읽는 말에만)")
        #expect(row.contains("HStack(alignment: .center, spacing: MessagesListRowLayout.nameAccessoryGap)"))
        #expect(row.contains("Text(row.name).font(MobileTheme.type17).foregroundStyle(MobileTheme.label).lineLimit(1)"))
        #expect(row.contains("Image(systemName: \"bell.slash\")"))
        #expect(Self.flat(row).contains(Self.flat(".font(MobileTheme.type15Plain) .foregroundStyle(unread ? MobileTheme.label2 : MobileTheme.label3Text)")))
        #expect(row.contains(".lineLimit(MessagesListRowLayout.previewLines(accessibilitySize: dynamicTypeSize.isAccessibilitySize))"))
        #expect(Self.flat(row).contains(Self.flat("Text(timeText) .font(MobileTheme.type13Plain).monospacedDigit() .foregroundStyle(MobileTheme.label3Text)")))
        #expect(!row.contains("type16") && !row.contains("type12"), "옛 16 · 12 단이 남았다")
        // 강조색은 '@' 하나뿐(시각은 안 읽어도 파랑 안 씀).
        #expect(row.components(separatedBy: "MobileTheme.accent)").count - 1 == 1)
        let meta = try #require(row.range(of: "VStack(alignment: .trailing, spacing: MessagesListRowLayout.timeBadgeGap)"))
        // 알림 끈 방 배지는 1.0.25 처럼 조용한 회색(모바일 디자인 12-17 바로잡음 — 시안의 파랑은 실수 · 안드로이드 9dff74514 와 같다).
        #expect(row[meta.upperBound...].contains("MessagesCountBadge(text: CountBadgeRule.text(row.unread), muted: row.muted)"), "배지가 시각 아래 열에 없거나 알림 끔을 안 넘긴다")
        #expect(!row.contains("CountBadge(row.unread"), "옛 18 배지(C07)가 남았다")
        #expect(row.contains(".accessibilityElement(children: .ignore)"))
        #expect(row.contains(".accessibilityLabel(Text(verbatim: GroupsRules.chatRowAccessibilityText(row, timeText: timeText)))"))
        #expect(!row.contains("colorScheme"))
        let section = try Self.block(of: "struct GroupChatListSection: View", in: views)
        #expect(section.contains("padding: EdgeInsets(top: MessagesListRowLayout.verticalPadding, leading: MessagesListRowLayout.sidePadding,"))
        #expect(section.contains("dividerLeading: MessagesListRowLayout.dividerLeading(faceSide: GroupChatRow.coverSide)"))
    }

    @Test("그룹 표지 모서리 = 공용 표지 규칙 결과(52 → 아잉이 네모 radiusSmall 14 · 사진 변 × 0.28) — 줄이 따로 박지 않는다(시안 16 아님)")
    func groupCoverUsesSharedRule() throws {
        let views = try Self.code(Self.groupViews)
        let row = try Self.block(of: "private struct GroupChatRow: View", in: views)
        #expect(!row.contains("cornerRadius") && !row.contains("RoundedRectangle"), "목록 줄이 표지 모서리를 따로 정한다")
        let layout = try Self.code("Sources/CheckMobileKit/Messages/MessagesListRowLayout.swift")
        #expect(!layout.contains("Radius"), "줄 값에 표지 모서리가 되살아났다(공용 규칙을 52 에 그대로 쓴다)")
        // 공용 규칙(크기로 정한다) 그대로 — 52 는 `size >= 44` 갈래라 아잉이 네모 14, 사진 52 × 0.28 = 14.56.
        let cover = try Self.code("Sources/CheckMobileKit/Groups/GroupNowViews.swift")
        let icon = try Self.block(of: "struct GroupBadgeIcon: View", in: cover)
        #expect(icon.contains("let radius = size >= 44 ? MobileTheme.radiusSmall : size * 0.28"))
        #expect(icon.contains("let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)"))
        #expect(cover.contains("RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)"), "사진 갈래 모서리가 공용 규칙을 벗어났다")
        let theme = try Self.code("Sources/CheckMobileKit/Theme/MobileTheme.swift")
        #expect(theme.contains("static let radiusSmall: CGFloat = 14"))
        #expect(MessagesListRowLayout.face >= 44, "표지 52 가 공용 규칙의 큰 갈래(radiusSmall)에 들지 않는다")
    }

    @Test("글꼴 단: type17 = headline 600 · type15Plain = subheadline 400 · type13Plain = footnote 400 · type12Bold = caption 700")
    func typeTokens() throws {
        let theme = try Self.code("Sources/CheckMobileKit/Theme/MobileTheme.swift")
        #expect(theme.contains("static let type17 = Font.system(.headline, design: .default, weight: .semibold)"))
        #expect(theme.contains("static let type15Plain = Font.system(.subheadline, design: .default, weight: .regular)"))
        #expect(theme.contains("static let type13Plain = Font.system(.footnote, design: .default, weight: .regular)"))
        #expect(theme.contains("static let type12Bold = Font.system(.caption, design: .default, weight: .bold)"))
        #expect(theme.contains("static let cardPadding: CGFloat = 16"), "줄 좌우 16(`MessagesListRowLayout.sidePadding`)과 카드 안쪽이 갈렸다")
    }

    @Test("이름 한 줄 꼴(singleLine): 이름 말줄임 + 칩 늘 옆 · 근무 점 비율 갈래 — 기본값은 옛 모양 그대로")
    func sharedComponents() throws {
        let person = try Self.code("Sources/CheckMobileKit/Components/PersonComponents.swift")
        let name = try Self.block(of: "package struct PersonName: View", in: person)
        let body = try Self.block(of: "package var body: some View", in: name)
        #expect(Self.flat(body).contains(Self.flat("if singleLine { HStack(alignment: .center, spacing: 6) { nameText.lineLimit(1)")))
        #expect(name.contains("singleLine: Bool = false"))
        let avatar = try Self.block(of: "package struct PersonAvatar: View", in: person)
        #expect(avatar.contains("let dot = statusDotRatio.map { size * $0 } ?? min(13, max(9, size * 0.3))"))
        #expect(avatar.contains("statusDotRatio: CGFloat? = nil"))
    }
}
