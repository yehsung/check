#if DEBUG
import Foundation

/// 메시지 탭 데모 장면 고리(**DEBUG 전용** — Release 에서 컴파일되지 않는다). 데모 라우트(`-AingCheckDemoRoute`)로는 닿지 않는
/// 화면을 스크린샷으로 확인하려고 둔다. 데모 모드(`context.isDemo`)가 아니면 아무것도 안 한다.
///
///     -AingCheckDemoMessages new        메시지 목록 위에 사람 찾기 시트를 띄운다(라우트 messages 와 함께).
///     -AingCheckDemoMessages composer   그 대화 입력칸에 185자를 넣고 한 번 보낸다 — 장면 픽스처가 target_focused 로 답해
///                                       카운터 · 되돌아온 글 · 실패 문구가 한 화면에 선다(라우트 messages/<peer> 와 함께).
///     -AingCheckDemoMessages megaphone  메시지 목록 위에 확성기(📢) 작성 시트를 띄운다(라우트 messages 와 함께 — 1.0.7).
///     -AingCheckDemoMessages megaphonefeed  같은 시트에서 '지난 확성기' 쪽까지 들어간다.
///     -AingCheckDemoMessages banner     앱이 서면 확성기 배너 하나를 띄운다(푸시로 받은 것처럼 — 새 디자인 캡처용 · 아무 라우트와 함께).
///     -AingCheckDemoMessages bannerlong 같은데 본문이 4줄을 넘는다([더 보기]가 선다).
///     -AingCheckDemoMessages newbutton  대화 화면에 "새 메시지 ↓" 버튼을 늘 세운다 — 위로 올려 읽는 중에 새 말이 온 순간은 손으로만
///                                       만들 수 있어서(라우트 messages/<peer> 와 함께). 터치 영역·말풍선과의 구분을 스크린샷으로 잰다.
///
/// 이력을 받지 못한 대화(이름 모름)는 장면 폴더 `_messages-d0000000-0000-4000-8000-0000000000c1` 이 재현한다(이력 500 · 사람 찾기 없음).
package enum MessagesDemoLaunch {
    package static let argument = "-AingCheckDemoMessages"

    static func value(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    static func opensNewConversation(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "new"
    }

    static func opensMegaphone(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && ["megaphone", "megaphonefeed"].contains(value(arguments: arguments))
    }

    /// `-AingCheckDemoMessages megaphonefeed` — 확성기 작성 시트를 띄우고 '지난 확성기' 쪽까지 들어간다.
    static func opensMegaphoneFeed(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        isDemo && value(arguments: arguments) == "megaphonefeed"
    }

    /// 데모 확성기 배너 본문(nil = 띄우지 않음).
    static func megaphoneBannerBody(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard isDemo else { return nil }
        switch value(arguments: arguments) {
        case "banner": return "오늘 저녁 8시에 그룹 대항 오목 한 판 해요! 지는 팀이 다음 주 커피 삽니다 ☕"
        case "bannerlong":
            return "이번 주 금요일은 회사 창립 기념일이라 모두 쉬어요. 다음 주 월요일 아침 회의는 10시로 미뤘고, 회의 자료는 공유 폴더에 올려 두었어요. "
                + "읽어 보시고 궁금한 건 그룹 대화방에 남겨 주세요. 다음 달 워크숍 장소 투표도 같이 열어 두었으니 꼭 한 표씩 부탁드려요. 주말 잘 보내세요!"
        default: return nil
        }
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
