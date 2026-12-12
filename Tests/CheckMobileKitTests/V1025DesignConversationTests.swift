import Testing
@testable import CheckMobileKit

/// 새 디자인 3단계 — 대화 화면(SCREENS §3 1:1 머리 · 그룹 대화방 머리 · 입력줄 C22 · 방 안내 · 사진 · 새 글 단추).
/// 아이폰 뷰는 `#if os(iOS)` 라 맥 시험이 못 본다 — 소스를 읽어 꼴의 자리를 잰다(주석을 걷고 본다).
@Suite("새 디자인 3단계 — 대화 화면")
@MainActor
struct V1025DesignConversationTests {
    @Test("쓰기 줄 C22: 1:1 · 그룹이 한 꼴(칸 surface + 1pt stroke · 모서리 18 · 칸 안 보내기 원 32 · 띠 = 화면 바탕) · 자리글 하나")
    func composersShareOneShape() throws {
        #expect(GroupsText.composerPlaceholder == MessagesComposerRules.placeholder, "그룹 자리글이 1:1 과 다르다")
        let one = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesComposerView.swift")
        #expect(one.contains("RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)"), "1:1 칸 모서리가 18 이 아니다")
        #expect(one.contains("fieldShape.strokeBorder(overflowing ? MobileTheme.danger : MobileTheme.stroke, lineWidth: 1)"))
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift")
        #expect(group.contains("let fieldShape = RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)"), "그룹 칸 모서리가 18 이 아니다")
        #expect(group.contains(".overlay(fieldShape.strokeBorder(overflowing ? MobileTheme.danger : MobileTheme.stroke, lineWidth: 1))"))
        #expect(group.contains(".background(Circle().fill(canSend ? MobileTheme.chatAccentFill : MobileTheme.fill))"), "그룹 보내기가 칸 안 원이 아니다")
        #expect(!group.contains("arrow.up.circle.fill"), "그룹 옛 칸 밖 보내기가 남았다")
        // 보내기 · 되돌리기 · 글자 수 판정은 그대로(디자인 커밋은 판정을 바꾸지 않는다).
        #expect(group.contains(".disabled(blank || overflowing)") && group.contains("draft.count > GroupsText.messageLimit"))
        #expect(group.contains("if !(await groups.send(groupID, text: text, mentions: picked, now: now())), draft.isEmpty {"))
    }

    @Test("머리: 1:1 얼굴 32 + 이름표(type15 600 · 상태 type12) · 그룹 표지 32 + 이름 · 'n명' · 종 · ⋯ 는 label 기호")
    func headersMatchSpec() throws {
        let one = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift")
        #expect(one.contains("static let avatarSize: CGFloat = 32"), "1:1 머리 얼굴이 32 가 아니다")
        #expect(one.contains(".font(MobileTheme.type15Strong)") && one.contains(".font(MobileTheme.type12Regular)"))
        #expect(one.contains("working ? MobileTheme.working : MobileTheme.label2"), "근무 중 상태가 working 색이 아니다")
        #expect(!one.contains(".safeAreaInset(edge: .top"), "옛 아래 유리 이름표 띠가 남았다")
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift")
        #expect(group.contains("GroupBadgeIcon(name: row?.name ?? \"\", url: row?.photoURL, size: 32)"), "그룹 머리 표지가 32 가 아니다")
        #expect(!group.contains("\"ellipsis.circle\""), "그룹 ⋯ 가 1:1 과 다른 기호다")
        #expect(group.contains("Image(systemName: \"ellipsis\")") && group.contains(".tint(MobileTheme.label)"), "그룹 머리 기호가 label 이 아니다")
    }

    @Test("방 안내 = 가운데 한 줄(알약 없음) · 사진 못 보임 자리 = surface + 기호 + 한 줄 · 반대 여백 64 · 새 글 단추 36 유리")
    func roomPartsMatchSpec() throws {
        let group = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift")
        let notice = try #require(group.range(of: "Text(GroupsText.noReadReceipts)"))
        let after = String(group[notice.upperBound...].prefix(400))
        #expect(!after.contains("Capsule()") && after.contains("MobileTheme.type12Regular"), "방 안내가 알약이다")
        #expect(group.contains(".overlay(MessagesPhotoUnavailableLabel())") && group.contains(".frame(width: 180, height: 130)"))
        #expect(group.contains("dynamicTypeSize.isAccessibilitySize ? 24 : 64") && !group.contains("Spacer(minLength: 48)"), "그룹 말풍선 반대 여백이 1:1 과 다르다")
        let one = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift")
        #expect(one.contains("MessagesPhotoUnavailableLabel(systemImage: \"arrow.clockwise\")"), "1:1 사진 실패 자리가 공용 꼴이 아니다")
        #expect(one.contains("strokeBorder(MobileTheme.stroke, lineWidth: 1)"), "사진 테가 없다")
        let button = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/ChatNewMessagesButton.swift")
        #expect(button.contains("static let visibleHeight: CGFloat = 36") && button.contains("FloatingGlassBackground(shape: Capsule())"))
        #expect(button.contains(".frame(minHeight: CGFloat(MessagesScrollFollow.newMessageButtonMinHeight))"), "누르는 자리 44 가 빠졌다")
    }

    @Test("쌓인 화면 막대가 앱 모드를 따른다(실행 중 모드 바꿈 — 흰 시계 · 흰 제목) · 게임 판에는 걸지 않는다")
    func pushedBarsFollowAppScheme() throws {
        let sites: [(String, String)] = [
            ("Sources/CheckMobileKit/Messages/MessagesTab.swift", ".hidesTabBar(for: .conversation)\n                        .pushedBarFollowsAppScheme()"),
            ("Sources/CheckMobileKit/Now/NowTab.swift", "NowTeamRosterScreen(store: store).pushedBarFollowsAppScheme()"),
            ("Sources/CheckMobileKit/Groups/GroupChatViews.swift", "content.pushedBarFollowsAppScheme()"),
            ("Sources/CheckMobileKit/Me/MeTab.swift", "                    }\n                    .pushedBarFollowsAppScheme()"),
            ("Sources/CheckMobileKit/Session/MobileSessionViews.swift", "destination(route)\n                        .pushedBarFollowsAppScheme()"),
        ]
        for (path, needle) in sites {
            #expect(try IntegrationContractTests.code(path).contains(needle), "쌓인 화면 막대가 모드를 안 따른다: \(path)")
        }
        let scheme = try IntegrationContractTests.code("Sources/CheckMobileKit/Theme/MobileBarScheme.swift")
        #expect(scheme.contains("content.toolbarColorScheme(colorScheme, for: .navigationBar)"))
        #expect(!(try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesTab.swift")).contains("pushedBarFollowsAppScheme"),
                "게임 판에 걸었다 — 어두운 판을 고정한 화면이 밝은 막대를 받는다")
    }
}
