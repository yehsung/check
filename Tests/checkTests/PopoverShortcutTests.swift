import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 맥 0.4.9 A14 — '팝업 열기' 전역 단축키(대표 #d_VM4YJpeQ0ITm "처음엔 꺼 두고, 설정에서 키를 정하면 켜지기" · 누르면 첫 화면).
// 진짜 Carbon 등록기는 쓰지 않는다(가짜만 — 테스트가 개발자 맥의 전역 키를 잡지 않게).
@MainActor
private final class PSFakeRegistrar: WorkShortcutRegistrar {
    var onPressed: (@MainActor () -> Void)?
    var nextStatus: OSStatus = 0
    private(set) var live: WorkShortcut?
    private(set) var registerCalls: [WorkShortcut] = []
    func register(_ shortcut: WorkShortcut) -> OSStatus {
        registerCalls.append(shortcut)
        live = nextStatus == 0 ? shortcut : nil
        return nextStatus
    }
    func unregister() { live = nil }
    func press() { onPressed?() }
}

@MainActor
@Suite("맥 0.4.9 — 팝업 여는 단축키(A14)", .serialized)
struct PopoverShortcutTests {
    static func store(_ label: String, function: String = #function) -> WorkTimerStore {
        WorkTimerStore(
            service: SupabaseWorkService(projectURL: URL(string: "http://popover-shortcut-\(label)")!, anonKey: "anon-test-key",
                                         session: URLSession(configuration: .stubbed)),
            environment: ["CHECK_SUPABASE_ANON_KEY": "anon-test-key"],
            defaults: CheckTestScratch.defaults("popover-shortcut-" + label, function: function),
            workspaceNotifications: nil
        )
    }

    /// ⌃⌥⌘P — 근무 기본값(⌃⌥⌘Space)과 다른 허용 조합.
    static let comboP = WorkShortcut(keyCode: UInt32(kVK_ANSI_P), carbonModifiers: UInt32(controlKey | optionKey | cmdKey))

    @Test("처음엔 꺼져 있다(조합 없음 · 등록 안 함) — 키를 정하면 켜지고 누르면 한 번 토글 · [끄기] 면 내려간다 · 저장돼 다음 실행에 살아난다")
    func offUntilKeyIsSet() {
        let store = Self.store("lifecycle")
        let registrar = PSFakeRegistrar()
        var toggles = 0
        let coordinator = PopoverShortcutCoordinator(store: store, registrar: registrar, systemHotKeys: { [] }, onToggle: { toggles += 1 })
        coordinator.apply()
        #expect(store.popoverShortcut == nil && store.popoverShortcutStatus == .off && registrar.live == nil)
        registrar.press()
        #expect(toggles == 0, "꺼져 있는데 눌렀다")

        #expect(store.setPopoverShortcut(Self.comboP))
        #expect(store.popoverShortcutStatus == .active && registrar.live == Self.comboP, "키를 정했는데 켜지지 않았다")
        registrar.press()
        #expect(toggles == 1)
        // 다음 실행(같은 defaults)에 살아난다.
        #expect(WorkTimerStore.restoredPopoverShortcut(from: store.defaults) == Self.comboP)

        store.clearPopoverShortcut()
        #expect(store.popoverShortcut == nil && store.popoverShortcutStatus == .off && registrar.live == nil)
        #expect(WorkTimerStore.restoredPopoverShortcut(from: store.defaults) == nil)
        _ = coordinator
    }

    @Test("겹침 — 켜진 근무 단축키와 같은 조합은 정하지 못하고(서로) · macOS 단축키와 같으면 걸지 않는다 · 근무 단축키를 끄면 그 조합도 된다")
    func conflicts() {
        let store = Self.store("conflict")
        let registrar = PSFakeRegistrar()
        var system: [WorkShortcut] = []
        let coordinator = PopoverShortcutCoordinator(store: store, registrar: registrar, systemHotKeys: { system }, onToggle: {})
        #expect(!store.setPopoverShortcut(store.workShortcut), "근무 단축키와 같은 조합을 받았다")
        #expect(store.popoverShortcut == nil)
        #expect(store.setPopoverShortcut(Self.comboP))
        #expect(!store.setWorkShortcut(Self.comboP), "근무 단축키가 팝업 조합을 가져갔다")
        // 기록기도 서로의 조합을 거절한다(안내 '다른 단축키와 겹쳐요').
        #expect(store.shortcutsTaken(besides: .work) == [Self.comboP] && store.shortcutsTaken(besides: .popover) == [store.workShortcut])
        #expect(WorkShortcutRecorder.evaluate(keyCode: UInt16(kVK_ANSI_P), flags: [.control, .option, .command], systemHotKeys: [],
                                              taken: [Self.comboP]) == .rejectedTaken)
        #expect(WorkShortcutRecorderNotice.of(isRecording: true, lastRejection: .taken, isEnabled: true, status: .paused) == .rejectedTaken)
        #expect(WorkShortcutRecorderNotice.rejectedTaken.text == "다른 단축키와 겹쳐요. 다른 조합을 눌러 주세요")

        system = [Self.comboP]
        coordinator.apply()
        #expect(store.popoverShortcutStatus == .conflict && registrar.live == nil, "macOS 단축키와 같은데 걸었다")
        system = []
        coordinator.apply()
        #expect(store.popoverShortcutStatus == .active)

        // 근무 단축키를 끄면 그 조합도 팝업에 쓸 수 있다.
        store.setWorkShortcutEnabled(false)
        #expect(store.setPopoverShortcut(store.workShortcut))
        #expect(store.popoverShortcutStatus == .active)
    }

    @Test("기록 — 팝업 자리 세션은 꺼진 채로도 시작하고, 받은 조합이 팝업 단축키가 된다 · 기록 중엔 두 단축키 모두 내린다 · esc 는 그대로")
    func recordingSession() {
        let store = Self.store("record")
        let registrar = PSFakeRegistrar()
        let coordinator = PopoverShortcutCoordinator(store: store, registrar: registrar, systemHotKeys: { [] }, onToggle: {})
        let session = WorkShortcutRecordingSession(slot: .popover, timeoutSeconds: 60, systemHotKeys: { [] }, notificationCenter: NotificationCenter())
        session.begin(store: store)
        #expect(store.isRecordingPopoverShortcut && !store.isRecordingWorkShortcut)
        // 근무 조합을 눌러 보면 거절(기록은 이어진다).
        #expect(session.handleKeyDown(keyCode: UInt16(kVK_Space), flags: [.control, .option, .command]))
        #expect(session.lastRejection == .taken && store.isRecordingPopoverShortcut)
        #expect(session.handleKeyDown(keyCode: UInt16(kVK_ANSI_P), flags: [.control, .option, .command]))
        #expect(!store.isRecordingPopoverShortcut && store.popoverShortcut == Self.comboP && store.popoverShortcutStatus == .active)
        #expect(store.workShortcut == .default, "팝업을 기록했는데 근무 조합이 바뀌었다")

        // 기록 중엔 팝업 등록이 내려간다(.paused) — 근무 쪽 기록이어도.
        store.setRecordingWorkShortcut(true)
        #expect(store.popoverShortcutStatus == .paused && registrar.live == nil)
        store.setRecordingWorkShortcut(false)
        #expect(store.popoverShortcutStatus == .active)
        session.end()
        _ = coordinator
    }

    @Test("근무 단축키 조정자도 팝업 기록 중엔 내린다 — 근무 조합을 눌러 보는 순간 근무가 토글되면 안 된다")
    func workCoordinatorPausesWhilePopoverRecords() {
        let store = Self.store("work-pause")
        let registrar = PSFakeRegistrar()
        let work = WorkShortcutCoordinator(store: store, registrar: registrar, systemHotKeys: { [] }, onRejected: {})
        work.apply()
        #expect(store.workShortcutStatus == .active)
        store.setRecordingPopoverShortcut(true)
        #expect(store.workShortcutStatus == .paused && registrar.live == nil)
        store.setRecordingPopoverShortcut(false)
        #expect(store.workShortcutStatus == .active)
    }

    @Test("설정 줄 — 키캡 글(정하기 전 '키 정하기' · 기록 중 · 조합) · 그림: 꺼짐 · 켜짐, 어두운 · 밝은 구성 같음")
    func settingsRow() throws {
        #expect(PopoverShortcutRecorderRow.keycapTitle(isRecording: false, shortcut: nil) == "키 정하기")
        #expect(PopoverShortcutRecorderRow.keycapTitle(isRecording: true, shortcut: Self.comboP) == "새 조합을 누르세요")
        #expect(PopoverShortcutRecorderRow.keycapTitle(isRecording: false, shortcut: Self.comboP) == Self.comboP.displayString)
        let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"]
        let store = Self.store("row-render")
        for (name, combo) in [("off", nil as WorkShortcut?), ("on", Self.comboP)] {
            if let combo { store.setPopoverShortcut(combo) } else { store.clearPopoverShortcut() }
            var sizes: [CGSize] = []
            for dark in [true, false] {
                let view = VStack(spacing: 0) {
                    WorkShortcutRecorderRow(store: store, session: WorkShortcutRecordingSession(timeoutSeconds: 60, systemHotKeys: { [] },
                                                                                               notificationCenter: NotificationCenter()))
                    PopoverShortcutRecorderRow(store: store, session: WorkShortcutRecordingSession(slot: .popover, timeoutSeconds: 60,
                                                                                                  systemHotKeys: { [] },
                                                                                                  notificationCenter: NotificationCenter()))
                }
                .frame(width: 460)
                .background(SettingsLook.background)
                let rep = try #require(PopoverGiftScreensTests.bitmap(view, dark: dark))
                sizes.append(rep.size)
                if let dir {
                    try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
                    try #require(rep.representation(using: .png, properties: [:]))
                        .write(to: URL(fileURLWithPath: dir).appendingPathComponent("popover-shortcut-row-\(name)-\(dark ? "dark" : "light").png"))
                }
            }
            #expect(sizes[0] == sizes[1], "\(name): 어두운 · 밝은 구성이 갈렸다")
        }
    }
}
