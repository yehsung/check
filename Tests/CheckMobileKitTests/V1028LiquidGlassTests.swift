import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.28 · 맑은 유리 A — 대표 #d_aKcKvPmYnvLb · #d_RpQeZ6JCynLY〕 떠 있는 것만 시스템 유리(iOS 26), iOS 18 은 지금 모양 그대로.
/// 폰 화면은 맥 스위트가 그리지 못한다(`#if os(iOS)`) — 소스를 주석 걷고 대조한다. 실제 모습은 두 모드 캡처로 모바일 디자인 · 대표가 본다.
/// 인계: .claude/mobile-design-1207/glass-1220/handoff/HANDOFF-glass-a-1220.md
@Suite("1.0.28 맑은 유리 A — 화면 소스 대조")
@MainActor
struct V1028LiquidGlassTests {
    private static func code(_ path: String) throws -> String {
        MegaphoneBannerPhoneViewTests.squashed(try IntegrationContractTests.code(path))
    }

    private static func ordered(_ needles: [String], in code: String) throws -> Bool {
        var last = code.startIndex
        for needle in needles {
            let range = try #require(code.range(of: needle, range: last..<code.endIndex), "없다(또는 차례가 틀렸다): \(needle)")
            last = range.upperBound
        }
        return true
    }

    @Test("공용 유리: iOS 26 만 glassEffect(.regular.interactive()) · 투명도 줄이기면 불투명 surface + 결 테 · 그 전은 지금 바탕 · 바닥 막대는 safeAreaBar/Inset")
    func shared() throws {
        let glass = try Self.code("Sources/CheckMobileKit/Components/LiquidGlass.swift")
        #expect(glass.contains("if#available(iOS26.0,*),enabled{ifreduceTransparency{content.background(shape.fill(MobileTheme.surface).aingEdge(shape))}else{content.glassEffect(.regular.interactive(),in:shape)}}else{content.background(legacy)}"))
        #expect(glass.contains("ifLiquidGlass.isAvailable,!reduceTransparency{content}else{content.background(MobileTheme.background.ignoresSafeArea())}"))
        #expect(glass.contains("if#available(iOS26.0,*){safeAreaBar(edge:.bottom,spacing:0,content:bar)}else{safeAreaInset(edge:.bottom,spacing:0,content:bar)}"))
        // 공용 불투명 바탕(`GlassBackground`)은 그대로 — 게임 판 화면이 같이 쓴다.
        let buttons = try Self.code("Sources/CheckMobileKit/Components/AingButtons.swift")
        #expect(buttons.contains("packagevarbody:someView{shape.fill(MobileTheme.surface).aingEdge(shape)}"))
        #expect(buttons.contains(".liquidGlass(in:Circle(),enabled:style==.liquid&&placement==.content){ifdrawsBackground{GlassBackground(shape:Circle())}}"))
    }

    @Test("게임 판 화면은 이번에 바꾸지 않는다(상시 규칙 r_GE21) — Games 아래에 유리 선택값 · 유리 바탕이 없다")
    func gamesUntouched() throws {
        let hits = try IntegrationContractTests.files(containing: [".liquid", "liquidGlass", "glassEffect"], under: "Sources/CheckMobileKit/Games")
        #expect(hits.isEmpty, "게임 화면이 유리로 바뀌었다: \(hits)")
    }

    @Test("유리 시트는 아잉이 이모티콘 고르기 둘(1:1 · 그룹)뿐 — 확인 · 신고 · 차단 · 삭제 · 반응 시트는 불투명 그대로")
    func sheets() throws {
        let hits = try IntegrationContractTests.files(containing: [".liquidGlassSheetBackground()"], under: "Sources/CheckMobileKit")
        #expect(hits == ["Sources/CheckMobileKit/Groups/GroupChatViews.swift", "Sources/CheckMobileKit/Messages/MessagesComposerView.swift"])
        for path in hits {
            let code = try Self.code(path)
            #expect(code.contains("SheetHeader(AingStickerText.gridTitle,closeStyle:.liquid,onClose:{dismiss()})"), "\(path): ✕ 원이 유리 시트 안 유리가 아니다")
        }
        let chrome = try Self.code("Sources/CheckMobileKit/Components/SheetChrome.swift")
        #expect(chrome.contains("closeStyle:GlassCircleStyle=.opaque"), "다른 시트의 ✕ 가 바뀌었다")
    }

    @Test("1:1 입력 줄: iOS 26 은 바닥 띠 없이 떠 있는 유리 알약 하나 [+ | 입력칸 | 아잉이 | 보내기] · r26 · 안쪽 4/2 · 답장 띠는 알약 안 · iOS 18 은 지금 그대로")
    func directComposer() throws {
        let code = try Self.code("Sources/CheckMobileKit/Messages/MessagesComposerView.swift")
        #expect(code.contains("letglass=LiquidGlass.isAvailable"))
        #expect(code.contains("ifglass{glassRow(draft:draft,overflowing:overflowing,sendMetrics:sendMetrics)}else{"))
        #expect(code.contains(".background{if!glass{MobileTheme.background.ignoresSafeArea(edges:.bottom)}}"))
        #expect(try Self.ordered(["privatefuncglassRow(", "ifletreply=store.replyDraft(for:peerID){ChatReplyStrip(", "ifshowsPhoto{photoButton(sendMetrics,glass:true)}",
                                  "editorField(draft:draft)", "stickerButton(sendMetrics)", "sendButton(sendMetrics)", ".padding(.horizontal,4).padding(.vertical,2).liquidGlass(in:pill)"], in: code))
        #expect(code.contains("staticletglassPillRadius:CGFloat=26"))
        // iOS 18 꼴: 사진 · 아잉이가 칸 왼쪽 바깥, 칸 안 오른쪽 보내기(지금 그대로).
        #expect(try Self.ordered(["ifstore.showsPhotoButton(for:peerID){photoButton(sendMetrics,glass:false)}", "stickerButton(sendMetrics)",
                                  "HStack(alignment:.bottom,spacing:0){editorField(draft:draft)sendButton(sendMetrics)}.background(fieldShape.fill(MobileTheme.surface))"], in: code))
        // '+' 20 medium(유리) · 사진 22 regular(지금) — 접근성 이름은 같다.
        #expect(code.contains("Image(systemName:glass?\"plus\":\"photo\").font(.system(size:glass?20:22,weight:glass?.medium:.regular))"))
        #expect(code.contains(".accessibilityLabel(Text(MessagePhotoText.buttonHelp))"))
        let view = try Self.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift")
        #expect(view.contains(".liquidGlassBottomBar{MessagesComposerView(store:store,peerID:peerID)}"))
        #expect(!view.contains(".safeAreaInset(edge:.bottom,spacing:0){MessagesComposerView"))
    }

    @Test("그룹 입력 줄: 1:1 과 같은 유리 알약 · 단추는 지금 그대로(+ · 칸 · 아잉이 · 보내기) · 부르기 목록은 알약 위 따로 떠 있는 유리 카드 · 바닥 막대")
    func groupComposer() throws {
        let code = try Self.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift")
        #expect(code.contains(".liquidGlassBottomBar{VStack(spacing:0){mentionPickercomposer}"))
        #expect(code.contains("ifglass{glassComposerRow(canSend:canSend,blank:blank,overflowing:overflowing)}else{composerRow("))
        #expect(try Self.ordered(["privatefuncglassComposerRow(", "ifletreply=groups.replyDraft(groupID){ChatReplyStrip(", "photoPicker(glass:true)", "textField(glass:true)",
                                  "stickerButton", "sendButton(canSend:canSend,blank:blank,overflowing:overflowing)",
                                  ".padding(.horizontal,4).padding(.vertical,2).liquidGlass(in:pill)"], in: code))
        #expect(code.contains("RoundedRectangle(cornerRadius:MessagesComposerView.glassPillRadius,style:.continuous)"))
        #expect(code.contains("Image(systemName:glass?\"plus\":\"photo\").font(.system(size:glass?20:22,weight:glass?.medium:.regular))"))
        #expect(code.contains(".background{if!glass{MobileTheme.background.ignoresSafeArea(edges:.bottom)}}"))
    }

    @Test("메시지 목록 머리: iOS 26 은 유리 캡슐 하나 [확성기 | 새 대화 | ⋯ '모두 읽음'] · 안 읽은 게 없으면 흐리게 남김 · '안 읽은 메시지 N' 줄과 칩 줄 뺌")
    func listHeader() throws {
        let raw = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesTab.swift")
        #expect(raw.contains("static let more = \"더 보기\""))
        let code = MegaphoneBannerPhoneViewTests.squashed(raw)
        #expect(try Self.ordered(["ifLiquidGlass.isAvailable{HStack(spacing:0){", "icon(\"megaphone\")", "icon(\"square.and.pencil\")",
                                  "Button(MessagesListText.markAllRead,systemImage:\"checkmark.circle\"){onMarkAllRead?()}.disabled(onMarkAllRead==nil)",
                                  "icon(\"ellipsis\")", ".accessibilityLabel(Text(MessagesListText.more))",
                                  ".padding(.horizontal,4).liquidGlass(in:Capsule()){GlassBackground(shape:Capsule())}"], in: code))
        #expect(code.contains(".font(.system(size:19,weight:.regular)).frame(width:AingButtonMetrics.minimumTarget,height:AingButtonMetrics.minimumTarget)"))
        #expect(code.contains(".cardListPlainRow(top:0,bottom:glass?10:0)"))
        #expect(code.contains("if!glass,letsubtitle=MessagesListRules.subtitle("))
        #expect(code.contains("if!glass,!store.sortUnreadPeerIDs.isEmpty||groups.chatUnreadAll>0{"))
        #expect(code.contains("ifgroupRooms==nil,!glass{"))
        // ⋯ 의 동작은 지금 칩과 같다(묶음이 서면 1:1 + 그룹 대화방).
        #expect(code.contains("guard!store.sortUnreadPeerIDs.isEmpty||groups.chatUnreadAll>0else{returnnil}return{store.markAllConversationsRead()groups.markAllChatsRead()}"))
    }

    @Test("떠 있는 나머지: 확성기 띠 · 새 글 배너 · '새 글 ↓' · 게임 루비(보통 꼴만) · 나 톱니")
    func floating() throws {
        let ruby = try Self.code("Sources/CheckMobileKit/Components/ScreenHeader.swift")
        #expect(ruby.contains(".liquidGlass(in:Capsule(),enabled:!small){Capsule().fill(MobileTheme.surface).aingEdge(Capsule())}"))
        let newButton = try Self.code("Sources/CheckMobileKit/Messages/ChatNewMessagesButton.swift")
        #expect(newButton.contains(".liquidGlass(in:Capsule()){FloatingGlassBackground(shape:Capsule())}"))
        let me = try Self.code("Sources/CheckMobileKit/Me/MeTab.swift")
        #expect(me.contains("accessibilityLabel:MeText.settingsTitle,style:.liquid)"))
    }
}
