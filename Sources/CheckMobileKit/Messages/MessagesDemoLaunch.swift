#if DEBUG
import CheckCore
import Foundation

/// 메시지 탭 데모 장면 고리(**DEBUG 전용** — Release 에서 컴파일되지 않는다). 데모 라우트(`-AingCheckDemoRoute`)로는 닿지 않는
/// 화면을 스크린샷으로 확인하려고 둔다. 데모 모드(`context.isDemo`)가 아니면 아무것도 안 한다.
///
///     -AingCheckDemoMessages new        메시지 목록 위에 사람 찾기 시트를 띄운다(라우트 messages 와 함께).
///     -AingCheckDemoMessages composer   그 대화 입력칸에 185자를 넣고 한 번 보낸다 — 장면 픽스처가 target_focused 로 답해
///                                       카운터 · 되돌아온 글 · 실패 문구가 한 화면에 선다(라우트 messages/<peer> 와 함께).
///     -AingCheckDemoMessages megaphone  메시지 목록 위에 확성기(📢) 작성 시트를 띄운다(라우트 messages 와 함께 — 1.0.7).
///                                       〔1.0.26〕 시트의 '지난 확성기 ›' 문을 빼며 `megaphonefeed` 장면도 뺐다 — 지난 확성기 페이지는
///                                       그룹 설정 길(`-AingCheckDemoGroups two -AingCheckDemoGroupMegaphone YES -AingCheckDemoGroupPush megaphones`,
///                                       라우트 team/g-weekend)로 찍는다.
///     -AingCheckDemoMessages banner     앱이 서면 확성기 배너 하나를 띄운다(푸시로 받은 것처럼 — 새 디자인 캡처용 · 아무 라우트와 함께).
///     -AingCheckDemoMessages bannerlong 같은데 본문이 4줄을 넘는다([더 보기]가 선다).
///     〔1.0.26 · 받은 배너 ···(신고 · 차단)〕 캡처는 `QUIET=0`(배너 미룸 깃발 없이) —
///     -AingCheckDemoMessages bannermenu   배너가 선 뒤 ··· 메뉴를 스스로 연다(신고하기 · 차단하기).
///     -AingCheckDemoMessages bannerreport 배너가 선 뒤 [신고하기]를 고른 것으로 — 배너가 닫히고 신고 시트(메시지 인용)가 선다.
///     -AingCheckDemoMessages bannerblock  같은데 [차단하기] — 차단 확인이 선다.
///     -AingCheckDemoMessages bannerresult 결과 한 줄('신고를 접수했어요 · 24시간 안에 확인할게요')을 찍을 때까지 둔다.
///     -AingCheckDemoMessages bannerown    내가 보낸 확성기 배너(보낸 직후 모양 — ··· 가 안 선다).
///     -AingCheckDemoMessages newbutton  대화 화면에 "새 메시지 ↓" 버튼을 늘 세운다 — 위로 올려 읽는 중에 새 말이 온 순간은 손으로만
///                                       만들 수 있어서(라우트 messages/<peer> 와 함께). 터치 영역·말풍선과의 구분을 스크린샷으로 잰다.
///     -AingCheckDemoMessages sticker    〔1.0.28 맑은 유리 A〕 1:1 쓰기 줄의 아잉이 이모티콘 시트를 스스로 연다(유리 시트 캡처 · 라우트 messages/<peer> 와 함께).
///     -AingCheckDemoMessages allread    〔1.0.28 맑은 유리 A〕 목록 머리 ⋯ 안 '모두 읽음'을 안 읽은 게 없는 것으로 친다(흐린 모습 캡처 — 데모 줄은 늘 안 읽음이 있다).
///     -AingCheckDemoMessages msgbanner  〔1.0.28 맑은 유리 A〕 새 글 배너 하나를 띄우고 저절로 닫지 않는다(유리 띠 캡처 — 합성 푸시가 없어서).
///
/// 이력을 받지 못한 대화(이름 모름)는 장면 폴더 `_messages-d0000000-0000-4000-8000-0000000000c1` 이 재현한다(이력 500 · 사람 찾기 없음).
package enum MessagesDemoLaunch {
    package static let argument = "-AingCheckDemoMessages"

    static func value(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// 〔1.0.28〕 `allread` — ⋯ 안 '모두 읽음'을 꺼진 모습으로.
    static func forcesNothingUnread(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "allread"
    }

    /// 〔1.0.28〕 `sticker` — 이모티콘 시트를 스스로 연다.
    static func opensStickerSheet(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "sticker"
    }

    /// 〔1.0.28〕 `msgbanner` — 새 글 배너 하나(보낸 사람 · 본문은 데모 사람 소라).
    static func messageBannerDemo(isDemo: Bool, now: Date, arguments: [String] = ProcessInfo.processInfo.arguments) -> MessageBanner? {
        guard isDemo, value(arguments: arguments) == "msgbanner" else { return nil }
        return MessageBanner(payload: PushPayload(content: .message(peerID: "d0000000-0000-4000-8000-0000000000b2")),
                             title: "소라", body: "회의실은 제가 잡을게요. 3시에 7층에서 봬요!", receivedAt: now)
    }

    static func opensNewConversation(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "new"
    }

    static func opensMegaphone(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "megaphone"
    }

    /// 데모 확성기 배너 본문(nil = 띄우지 않음).
    static func megaphoneBannerBody(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard isDemo else { return nil }
        switch value(arguments: arguments) {
        case "banner", "bannermenu", "bannerreport", "bannerblock": return "오늘 저녁 8시에 그룹 대항 오목 한 판 해요! 지는 팀이 다음 주 커피 삽니다 ☕"
        case "bannerlong":
            return "이번 주 금요일은 회사 창립 기념일이라 모두 쉬어요. 다음 주 월요일 아침 회의는 10시로 미뤘고, 회의 자료는 공유 폴더에 올려 두었어요. "
                + "읽어 보시고 궁금한 건 그룹 대화방에 남겨 주세요. 다음 달 워크숍 장소 투표도 같이 열어 두었으니 꼭 한 표씩 부탁드려요. 주말 잘 보내세요!"
        default: return nil
        }
    }

    /// 〔1.0.26〕 데모 배너의 받은 줄 id — 신고 시트가 '이 메시지를 신고해요' + 본문 인용으로 선다(푸시로 막 뜬 배너는 없을 수 있다).
    static let bannerMessageID = "d0000000-0000-4000-8000-00000000ee09"

    /// 〔1.0.26〕 `bannermenu` — 배너 ··· 메뉴를 스스로 연다.
    static func opensBannerMenu(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "bannermenu"
    }

    /// 〔1.0.26〕 `bannerreport` · `bannerblock` — 배너가 선 뒤 그 항목을 고른 것으로 친다.
    static func bannerDemoAction(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> MegaphoneBannerAction? {
        guard isDemo else { return nil }
        switch value(arguments: arguments) {
        case "bannerreport": return .report
        case "bannerblock": return .block
        default: return nil
        }
    }

    /// 〔1.0.26〕 `bannerown` — 내가 보낸 확성기 배너의 본문(nil = 띄우지 않음).
    static func ownBannerBody(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        isDemo && value(arguments: arguments) == "bannerown" ? "오늘 저녁 8시에 그룹 대항 오목 한 판 해요! 지는 팀이 다음 주 커피 삽니다 ☕" : nil
    }

    /// 〔1.0.26〕 `bannerresult` — 신고를 보낸 뒤의 결과 한 줄.
    static func bannerResultDemo(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        isDemo && value(arguments: arguments) == "bannerresult" ? BlockReportText.reportSentNotice : nil
    }

    /// 데모 장면이 배너가 선 뒤(1.5초) 할 일 — 합성 탭이 없어 메뉴 열기 · 항목 고르기를 대신한다. 데모 전용이라 배너 카드의 시간과 무관하다.
    @MainActor
    static func afterBannerSettles(_ run: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            run()
        }
    }

    /// 결과 한 줄을 찍을 때까지 둔다(저절로 걷지 않는다).
    static func holdsBannerResult(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "bannerresult"
    }

    static func forcesNewMessageButton(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "newbutton"
    }

    /// 데모 입력칸 글(185자 — 카운터가 선다).
    static let composerDraft: String = {
        let sentence = "내일 오전 회의 자료는 공유 폴더에 올려 두었어요. 확인하고 의견 남겨 주세요. "
        var text = ""
        while text.unicodeScalars.count < 185 { text += sentence }
        return String(String.UnicodeScalarView(text.unicodeScalars.prefix(185))).trimmingCharacters(in: .whitespaces)
    }()

    @MainActor
    static func seedComposerIfRequested(store: MessagesStore, peerID: String, arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard store.context.isDemo, value(arguments: arguments) == "composer", store.draft(for: peerID).isEmpty,
              store.sendNotices[peerID] == nil, !store.isSending
        else { return }
        store.setDraft(composerDraft, for: peerID)
        store.sendDraft(to: peerID, isComposing: false)
    }
}
#endif
