import AppKit
import Carbon.HIToolbox
import Foundation

// 맥 0.4.9 A14 — '팝업 열기' 전역 단축키(대표 #d_VM4YJpeQ0ITm "처음엔 꺼 두고, 설정에서 키를 정하면 켜지기" · 누르면 첫 화면 ·
// 전체 화면 앱 위 한계는 그대로). 근무 단축키(`WorkShortcut.swift`)와 같은 틀 — 조합 · 등록기 · 기록기를 함께 쓰고, 자리(`ShortcutSlot`)로 갈린다.

@MainActor
extension WorkTimerStore {
    /// 팝업 단축키 조합(WorkShortcut 의 JSON Data). 없으면 꺼짐.
    static let popoverShortcutKey = "check.popoverShortcut.combo"

    /// 저장된 팝업 조합. 깨졌거나 허용 안 되는 조합이면 nil(꺼짐)로 접는다 — 근무 쪽과 같은 까닭(`restoredWorkShortcut`).
    static func restoredPopoverShortcut(from defaults: UserDefaults) -> WorkShortcut? {
        guard let data = defaults.data(forKey: popoverShortcutKey),
              let decoded = try? JSONDecoder().decode(WorkShortcut.self, from: data),
              decoded.isAllowed
        else { return nil }
        return decoded
    }

    /// 팝업 조합을 정한다(= 켠다). 허용 안 되는 조합 · 켜진 근무 단축키와 같은 조합이면 아무것도 바꾸지 않고 false.
    @discardableResult
    func setPopoverShortcut(_ shortcut: WorkShortcut) -> Bool {
        guard shortcut.isAllowed, !(workShortcutEnabled && shortcut == workShortcut) else { return false }
        guard popoverShortcut != shortcut else { return true }
        popoverShortcut = shortcut
        if let data = try? JSONEncoder().encode(shortcut) { defaults.set(data, forKey: Self.popoverShortcutKey) }
        notifyShortcutSettingsChanged()
        return true
    }

    /// [끄기] — 조합을 지우고 끈다(처음 상태로).
    func clearPopoverShortcut() {
        guard popoverShortcut != nil else { return }
        popoverShortcut = nil
        defaults.removeObject(forKey: Self.popoverShortcutKey)
        notifyShortcutSettingsChanged()
    }

    func setRecordingPopoverShortcut(_ recording: Bool) {
        guard isRecordingPopoverShortcut != recording else { return }
        isRecordingPopoverShortcut = recording
        notifyShortcutSettingsChanged()
    }

    /// 두 조정자에게 다시 판정하라고 알린다(겹침 · 기록 중 내림이 서로 걸린다).
    func notifyShortcutSettingsChanged() {
        onWorkShortcutSettingsChanged?()
        onPopoverShortcutSettingsChanged?()
    }

    // MARK: 자리로 가르는 문(기록 세션이 쓴다)

    func isRecordingShortcut(_ slot: ShortcutSlot) -> Bool {
        switch slot {
        case .work: isRecordingWorkShortcut
        case .popover: isRecordingPopoverShortcut
        }
    }

    func setRecordingShortcut(_ slot: ShortcutSlot, _ recording: Bool) {
        switch slot {
        case .work: setRecordingWorkShortcut(recording)
        case .popover: setRecordingPopoverShortcut(recording)
        }
    }

    func acceptRecordedShortcut(_ shortcut: WorkShortcut, for slot: ShortcutSlot) {
        switch slot {
        case .work: setWorkShortcut(shortcut)
        case .popover: setPopoverShortcut(shortcut)
        }
    }

    /// 이 자리를 기록할 때 이미 다른 자리가 쥔 조합(같은 조합을 거절한다).
    func shortcutsTaken(besides slot: ShortcutSlot) -> [WorkShortcut] {
        switch slot {
        case .work: [popoverShortcut].compactMap { $0 }
        case .popover: workShortcutEnabled ? [workShortcut] : []
        }
    }
}

/// 팝업 단축키 설정 ↔ 전역 등록 ↔ 누름을 잇는 지점(근무 쪽 `WorkShortcutCoordinator` 와 같은 꼴).
@MainActor
final class PopoverShortcutCoordinator {
    private let store: WorkTimerStore
    private let registrar: WorkShortcutRegistrar
    private let systemHotKeys: () -> [WorkShortcut]
    /// 누름의 동작. 앱은 `PopoverShortcutAction.toggle`, 시험은 센다.
    private let onToggle: @MainActor () -> Void

    init(
        store: WorkTimerStore,
        registrar: WorkShortcutRegistrar,
        systemHotKeys: @escaping () -> [WorkShortcut] = WorkShortcutSystemHotKeys.enabled,
        onToggle: @escaping @MainActor () -> Void
    ) {
        self.store = store
        self.registrar = registrar
        self.systemHotKeys = systemHotKeys
        self.onToggle = onToggle
        registrar.onPressed = { [weak self] in self?.handlePress() }
        store.onPopoverShortcutSettingsChanged = { [weak self] in self?.apply() }
    }

    func apply() {
        let next: WorkShortcutStatus
        if let shortcut = store.popoverShortcut {
            if store.isRecordingPopoverShortcut || store.isRecordingWorkShortcut {
                // 기록 중에는 내린다(근무 쪽과 같은 까닭 — 누른 조합이 기록기에 닿아야 한다).
                registrar.unregister()
                next = .paused
            } else if (store.workShortcutEnabled && shortcut == store.workShortcut) || systemHotKeys().contains(shortcut) {
                // 켜진 근무 단축키 · macOS 단축키와 같으면 걸지 않는다(한 번 누를 때 두 동작이 일어난다).
                registrar.unregister()
                next = .conflict
            } else {
                let status = registrar.register(shortcut)
                next = status == OSStatus(noErr) ? .active : .failed(status)
            }
        } else {
            registrar.unregister()
            next = .off
        }
        if store.popoverShortcutStatus != next { store.popoverShortcutStatus = next }
    }

    func handlePress() {
        guard store.popoverShortcut != nil else { return }
        onToggle()
    }
}

/// 누름의 동작 — 팝업이 떠 있으면 닫고, 아니면 **첫 화면**으로 연다(#d_VM4YJpeQ0ITm "누르면 첫 화면").
/// 다른 앱이 전체 화면이면 메뉴 막대가 숨어 열 길이 없다(11-03 실측 — 메모리 gacha-close-popover-fullscreen) — 그때는 아무 일도 없다.
enum PopoverShortcutAction {
    @MainActor static func toggle(store: WorkTimerStore) {
        if WindowTopAnchor.isMenuPopoverPresented() {
            WindowTopAnchor.dismissMenuPopover()
            return
        }
        store.closeSubPanelsForHomeReturn()
        WindowTopAnchor.presentMenuPopover(honoringDebounce: false)
    }
}
