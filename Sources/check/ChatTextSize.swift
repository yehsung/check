import AppKit
import CheckCore
import SwiftUI

// MARK: - 대화 글자 크기(0.4.5 — 소마 요청 8 · 인계 HANDOFF-대화방-손보기 §8 맥)
//
// 맥 대화창(1:1 · 그룹 대화방)에서 ⌘+(⌘= 도) 키우기 · ⌘− 줄이기 · ⌘0 기본. ⌃ 도 같이 받는다(사용자가 "ctrl"이라 했다 —
// 앱 안에 그 조합을 쓰는 곳이 없다). ⌥ 가 섞인 조합(시스템 화면 확대 ⌥⌘= · ⌥⌘−)은 건드리지 않는다.
//  · 범위 9~15pt(90%~150%) · 1pt 씩 · 기본 10pt(말풍선이 원래 쓰던 `.caption` 크기 — `ChatMarkdownText.baseSize`).
//  · 바뀌는 것은 **말풍선 본문(사진 설명 포함)뿐** — 이름 · 시각 · 입력칸 · 이모티콘 그림은 그대로(입력칸 높이는 팝오버 예산에 묶였다).
//  · 이 맥에 저장(UserDefaults 값 하나 — 1:1 · 그룹이 같이 쓴다). 서버 · 다른 기기와 나누지 않는다(두 폰은 시스템 글자 크기를 따른다).
//  · 바꿀 때 목록 위에 "글자 120%" 를 1초 남짓, 끝에 닿으면 "가장 커요" · "가장 작아요". 보이스오버에도 같은 말을 읽어 준다.
//  · 뷰는 SwiftUI 환경값 `chatTextSize`(pt)로 받는다 — 전역 값으로 숨기면 SwiftUI 가 바뀐 줄 모른다(인계 ⑤).

/// 대화 말풍선 본문 글자 크기(pt). 값 하나(정수)만 저장한다 — 구조체를 말아 넣으면 나중에 칸이 늘 때 통째로 잃는다.
struct ChatTextSize: Equatable, Sendable {
    static let minPoints = 9
    static let maxPoints = 15
    static let defaultPoints = 10
    static let defaultsKey = "check.chatTextSize"
    static let standard = ChatTextSize(points: defaultPoints)

    let points: Int

    /// 범위 밖은 끝에 붙인다(사용자 조작 쪽). 저장값 읽기는 이것이 아니라 `restored` — 범위 밖이면 기본으로 돌아간다.
    init(points: Int) {
        self.points = min(Self.maxPoints, max(Self.minPoints, points))
    }

    /// 기본 10pt = 100%.
    var percent: Int { points * 100 / Self.defaultPoints }
    var pointSize: CGFloat { CGFloat(points) }

    /// 저장값 → 크기. **읽기는 검증이다**(할 일 보드 투명도와 같은 규칙): 범위 밖 · 정수 아님 · 다른 타입이면 기본값.
    /// 그 값을 쓴 쪽이 다른 단위(예: 퍼센트 120)를 썼다는 뜻이라 끝값으로 접어 넣으면 고른 적 없는 극단에서 시작한다.
    /// `defaults write … check.chatTextSize 12` 는 타입을 안 주면 **문자열**로 쓴다 — 숫자로 읽히는 문자열은 받아 준다.
    static func restored(from defaults: UserDefaults) -> ChatTextSize {
        let stored: Double?
        switch defaults.object(forKey: defaultsKey) {
        case let number as NSNumber: stored = number.doubleValue
        case let text as String: stored = Double(text.trimmingCharacters(in: .whitespaces))
        default: stored = nil
        }
        guard let stored, stored.isFinite, stored == stored.rounded(),
              stored >= Double(minPoints), stored <= Double(maxPoints) else { return .standard }
        return ChatTextSize(points: Int(stored))
    }

    func save(to defaults: UserDefaults) {
        defaults.set(points, forKey: Self.defaultsKey)
    }

    /// 키 하나 → 다음 크기. 끝에 닿아 더 못 가면 nil(안내만 "가장 커요" · "가장 작아요").
    func applying(_ key: ChatTextSizeKey) -> ChatTextSize? {
        switch key {
        case .bigger: return points < Self.maxPoints ? ChatTextSize(points: points + 1) : nil
        case .smaller: return points > Self.minPoints ? ChatTextSize(points: points - 1) : nil
        case .reset: return .standard
        }
    }
}

/// 글자 크기 키. ⌘ 또는 ⌃ 하나(⇧ 는 허용 — ⌘+ 는 자판에 따라 ⇧ 가 붙는다) · ⌥ 없음.
enum ChatTextSizeKey: Equatable, Sendable {
    case bigger, smaller, reset

    /// 순수 판정(시험이 부른다 — 합성 NSEvent 로는 앱 창 경로를 못 잰다).
    /// 키 번호(24 '=' · 27 '-' · 29 '0' · 숫자패드 69 '+' · 78 '-' · 82 '0')와 수식키를 뺀 글자('=' '+' '-' '0') **어느 쪽이 맞아도** 받는다 —
    /// 한글 입력 중에도 기호 키 번호는 같고, 배열이 다른 자판(독일식 '+' 키 등)은 글자로 맞는다.
    nonisolated static func key(keyCode: UInt16, characters: String?, flags: NSEvent.ModifierFlags) -> ChatTextSizeKey? {
        let mods = flags.intersection([.command, .control, .option, .shift])
        let base = mods.subtracting(.shift)
        guard base == .command || base == .control else { return nil }
        switch keyCode {
        case 24, 69: return .bigger
        case 27, 78: return .smaller
        case 29, 82: return .reset
        default: break
        }
        switch characters {
        case "=", "+": return .bigger
        case "-": return .smaller
        case "0": return .reset
        default: return nil
        }
    }
}

/// 바꿀 때 잠깐 뜨는 한 줄. `serial` 은 같은 글이 연달아 와도(끝에서 거듭 누름) 다시 1초를 세게 한다.
struct ChatTextSizeNotice: Equatable, Sendable {
    let text: String
    let serial: Int
}

enum ChatTextSizeCopy {
    static func percent(_ size: ChatTextSize) -> String { "글자 \(size.percent)%" }
    static let largest = "가장 커요"
    static let smallest = "가장 작아요"

    /// 키 · 지금 크기 → 안내 글. 끝에 닿아 못 바꿨으면 끝 안내.
    static func notice(for key: ChatTextSizeKey, before: ChatTextSize, after: ChatTextSize?) -> String {
        guard let after else { return key == .bigger ? largest : smallest }
        return percent(after)
    }
}

// MARK: - 뷰 환경값

private struct ChatTextSizeEnvironmentKey: EnvironmentKey {
    static let defaultValue: CGFloat = ChatMarkdownText.baseSize
}

extension EnvironmentValues {
    /// 대화 말풍선 본문 글자 크기(pt). 1:1 패널 · 그룹 대화방 뿌리에서 스토어 값을 넣는다. 기본 10 — 스냅샷 · 옛 호출부는 예전 크기 그대로다.
    var chatTextSize: CGFloat {
        get { self[ChatTextSizeEnvironmentKey.self] }
        set { self[ChatTextSizeEnvironmentKey.self] = newValue }
    }
}

// MARK: - 스토어

extension WorkTimerStore {
    /// 글자 크기 키를 받을 화면인가 — 1:1 대화 · 그룹 대화방이 보이고, 그 위에 프로필 카드 · 사진 크게 보기 · 이모티콘 칸이 안 떠 있다.
    var acceptsChatTextSizeKeys: Bool {
        guard isMessagePanelVisible || isGroupChatOpen else { return false }
        guard visiblePersonProfile == nil else { return false }
        if isMessagePanelVisible, messagePhotoOverlayShown { return false }
        if isGroupChatOpen, groupChatPhotoOverlayShown || groupChatStickerGridShown { return false }
        return true
    }

    /// 키 하나를 적용한다 — 바꾸고 저장하고 1초 남짓 안내(끝이면 끝 안내만). 받을 화면이 아니면 false(키를 흘린다).
    @discardableResult
    func handleChatTextSizeKey(_ key: ChatTextSizeKey) -> Bool {
        guard acceptsChatTextSizeKeys else { return false }
        let before = chatTextSize
        let after = before.applying(key)
        if let after, after != before {
            chatTextSize = after
            after.save(to: defaults)
        }
        showChatTextSizeNotice(ChatTextSizeCopy.notice(for: key, before: before, after: after))
        return true
    }

    private func showChatTextSizeNotice(_ text: String) {
        let serial = (chatTextSizeNotice?.serial ?? 0) + 1
        chatTextSizeNotice = ChatTextSizeNotice(text: text, serial: serial)
        ChatTextSizeAnnouncer.announce(text)
        chatTextSizeNoticeTask?.cancel()
        let hold = chatTextSizeNoticeSeconds
        chatTextSizeNoticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(hold))
            guard !Task.isCancelled, let self, self.chatTextSizeNotice?.serial == serial else { return }
            self.chatTextSizeNotice = nil
        }
    }
}

/// 보이스오버에 바뀐 크기를 읽어 준다(화면 글과 같은 말). 보이스오버가 꺼져 있으면 시스템이 버린다.
@MainActor
enum ChatTextSizeAnnouncer {
    static func announce(_ text: String) {
        guard !CheckPanelVisibility.isRunningTests else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }
}

// MARK: - 키 받기

/// ⌘ / ⌃ + = − 0 을 받는 로컬 키 모니터(앱 수명 · 한 번만 건다 — ⌘, 모니터 `CheckSettingsShortcut` 과 같은 꼴).
///
/// · 게이트는 `isKeyWindow` 가 아니다: **이벤트 창이 팝오버 창**(`WindowTopAnchor.current?.window`)이고 팝오버가 떠 있으며
///   1:1 대화 · 그룹 대화방이 보일 때만(`acceptsChatTextSizeKeys`). 사진 보기 창 · 게임 창 · 설정 창의 키는 건드리지 않는다.
/// · 모니터가 입력칸 · 말풍선보다 먼저 받으므로 포커스가 어디 있든 된다. 삼키는 것은 정확히 위 조합뿐 — 나머지는 그대로 흘린다
///   (잘못 삼키면 팝오버 입력칸 타자가 통째로 죽는다).
/// · 스토어는 약하게 쥐고 판정 때마다 읽는다 — 화면에 묶어 "이미 걸려 있으면 그대로"로 두면 죽은 클로저 함정에 빠진다.
@MainActor
enum ChatTextSizeShortcut {
    private static var token: Any?
    private static weak var store: WorkTimerStore?

    static var isInstalled: Bool { token != nil }

    static func install(store next: WorkTimerStore) {
        store = next
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let key = ChatTextSizeKey.key(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
                                                flags: event.modifierFlags) else { return event }
            let window = event.window
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let store, store.isMenuPresented,
                      let window, window === WindowTopAnchor.current?.window else { return false }
                return store.handleChatTextSizeKey(key)
            }
            return consumed ? nil : event
        }
    }

    static func remove() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
    }
}

// MARK: - 안내 한 줄

/// 목록 위에 잠깐 뜨는 "글자 120%". 누름을 받지 않는다(밑의 말풍선 고르기 · 링크를 가리지 않게).
struct ChatTextSizeNoticeView: View {
    let notice: ChatTextSizeNotice?

    var body: some View {
        ZStack {
            if let notice {
                Text(notice.text)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(CheckTheme.panelElevated))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 1)
                    .id(notice.serial)
                    .transition(.opacity)
                    .accessibilityHidden(true)   // 보이스오버는 `ChatTextSizeAnnouncer` 가 한 번 읽는다
            }
        }
        .animation(.easeOut(duration: 0.15), value: notice)
        .padding(.top, 6)
        .allowsHitTesting(false)
    }
}
