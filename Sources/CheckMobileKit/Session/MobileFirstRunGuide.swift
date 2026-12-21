import Foundation
import Observation

// 〔1.0.25 · A04 · 대표 #d_L1GVZpIsbMRG "넘기는 네 장으로 넣기"〕 처음 쓰는 사람 첫 안내 — **이 기기에서 새로 가입한 계정에게 한 번만**.
// 두 폰 가운데 안드로이드 판 14가 먼저 만들었다(7cd237b6 — 인계 `.claude/feature-survey-1206/android/android-v14-a04-done.md`).
// 규칙 · 글자는 그쪽 `FirstRunGuideStore.kt` · `FirstRunGuide.kt` 와 같다. 서버 고침 없음.
//
// - 적는 곳 둘: 이메일 가입이 세션을 넘기기 직전(`MobileSignUpStore.adopt` — 바로 세션이 온 가입 · 코드 확인 가입 둘 다 이 한 곳) ·
//   구글 · 애플 첫 로그인의 별명 단계를 마친 때(`MobileProfileCompletionStore.submit` — ok, 함수 없는 옛 서버의 nil 도). 별명 단계는 새 계정에만 선다.
// - 지우는 곳 하나: 안내를 끝냈을 때([알림 켜기] · [나중에] · [건너뛰기]). 그 계정의 표만 지운다.
// - 로그아웃해도 남긴다(끝내지 않고 나갔다가 같은 계정으로 돌아오면 그때 본다). 다른 계정으로 들어오면 id 가 달라 안 뜬다(대소문자 무시).
// - 이미 있던 계정(다른 기기에서 가입 · 예전 가입)은 적히지 않으니 보지 않는다.

/// 첫 안내를 띄울지(순수 — 시험이 잰다).
package enum MobileFirstRunGuideRules {
    /// 기기 값 이름(값 = 방금 이 기기에서 가입한 계정 id — 한 칸이라 마지막 가입만 남는다). 안드로이드와 같은 이름.
    package static let storeKey = "aingcheck.onboarding.firstRunGuidePending"

    /// 지금 계정이 이 기기에서 가입하고 아직 안내를 끝내지 않았다. 계정 id 는 대소문자를 가리지 않는다(서버 uuid 표기).
    package static func pending(stored: String?, accountID: String?) -> Bool {
        guard let accountID, let stored, !stored.isEmpty else { return false }
        return stored.lowercased() == accountID.lowercased()
    }
}

@MainActor
@Observable
package final class MobileFirstRunGuideStore {
    /// 안내를 기다리는 계정 id(없으면 nil). 루트 화면의 문 차례가 읽는다(관찰).
    package private(set) var pendingUserID: String?
    @ObservationIgnored private let defaults: UserDefaults

    package init(defaults: UserDefaults) {
        self.defaults = defaults
        let stored = defaults.string(forKey: MobileFirstRunGuideRules.storeKey)
        pendingUserID = (stored?.isEmpty ?? true) ? nil : stored
    }

    package func isPending(_ accountID: String?) -> Bool {
        #if DEBUG
        // 〔1.0.27 · 11번〕 캡처 전용(`-AingCheckDemo1027 firstrun-3`) — 데모 계정에게 첫 안내를 세운다.
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-AingCheckDemo1027"), arguments.indices.contains(index + 1),
           arguments[index + 1].hasPrefix("firstrun") { return true }
        #endif
        return MobileFirstRunGuideRules.pending(stored: pendingUserID, accountID: accountID)
    }

    /// 이 기기에서 방금 새 계정이 생겼다(이메일 가입 · 소셜 첫 로그인의 별명 마침).
    package func markNewAccount(_ userID: String) {
        guard !userID.isEmpty else { return }
        defaults.set(userID, forKey: MobileFirstRunGuideRules.storeKey)
        pendingUserID = userID
    }

    /// 안내를 끝냈다 — 그 계정의 표만 지운다(다른 계정 표는 둔다 — 끝낸 사람이 아니다).
    package func finish(_ accountID: String?) {
        guard isPending(accountID) else { return }
        defaults.removeObject(forKey: MobileFirstRunGuideRules.storeKey)
        pendingUserID = nil
    }
}

/// 두 폰 공통 글자(정본 = 안드로이드 `FirstRunGuideText`). 바꾸면 두 폰을 함께 바꾼다.
package enum MobileFirstRunGuideText {
    package struct Page: Equatable, Sendable {
        package let key: String
        /// 초상 오른쪽 아래 기호(안드로이드 ScheduleFill · GroupsFill · ChatBubbleFill · NotificationsFill 자리).
        package let symbol: String
        /// 초상 얼굴 — 첫 장만 '근무 중'.
        package let working: Bool
        package let title: String
        package let body: String
    }

    package static let pages: [Page] = [
        Page(key: "work", symbol: "clock.fill", working: true, title: "근무를 시작해요",
             body: "지금 탭에서 [근무 시작]을 누르면 그룹 사람들에게 '근무 중'으로 보여요. 맥 앱에서 시작해도 같아요."),
        Page(key: "group", symbol: "person.2.fill", working: false, title: "그룹에 들어가요",
             body: "초대 코드를 넣거나 공개 그룹을 찾아 들어가면 함께 일하는 사람들이 지금 탭에 보여요."),
        Page(key: "message", symbol: "bubble.left.fill", working: false, title: "메시지를 주고받아요",
             // 〔1.0.27 · 11번 · 대표 #d_mlRZdHuPcjhq〕 폰에는 콕을 보내는 곳이 없다 — '맥 앱에서'로(F12 '맥에서 할 수 있어요'와 같은 뜻 · 안드로이드와 같은 글).
             body: "1:1 대화와 그룹 대화방에서 이야기하고, 맥 앱에서는 콕 찔러 가볍게 인사할 수 있어요."),
        Page(key: "notify", symbol: "bell.fill", working: false, title: "알림을 켜 두세요",
             body: "새 메시지와 대결 신청, 근무 확인 알림을 놓치지 않아요."),
    ]

    package static let skip = "건너뛰기"
    package static let next = "다음"
    package static let allow = "알림 켜기"
    package static let later = "나중에"

    /// 보이스오버: "4장 가운데 1장".
    package static func pageLabel(index: Int, count: Int) -> String { "\(count)장 가운데 \(index + 1)장" }

    /// [다음] — 넘어가는 중에 또 누르면 그다음 장(가려는 장 기준), 마지막 장에서 멈춘다.
    package static func nextPage(after target: Int) -> Int { min(target + 1, pages.count - 1) }

    /// 지금 장이 마지막인가(마지막 장은 [건너뛰기] 글자만 숨기고 [알림 켜기] · [나중에]).
    package static func isLast(_ page: Int) -> Bool { page >= pages.count - 1 }
}
