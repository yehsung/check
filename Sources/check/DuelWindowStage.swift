// 맥 1:1 게임 창 — 대기창 단계 / 판 단계(0.4.7, 인계 §2).
//
// 대기창 콘텐츠는 820×600 고정(열두 창 같다). **판이 시작되면 창이 그 게임 판 크기로 바뀌고**(판 크기 = 지금 `*WindowLayout.contentSize`
// 그대로), 로비로 돌아오면 다시 820×600 이다. 바뀔 때 창 **위 가운데 점을 그대로** 두고(왼쪽 위가 아니라) 화면 `visibleFrame` 안으로
// 밀어 넣는다. 부드럽게(`setFrame(_:display:animate:)`).
//
// 창 머리도 단계마다 다르다:
//   · 대기창 — 머리 52 를 SwiftUI 가 그린다(가운데 게임 이름 · 오른쪽 책 단추). 창은 콘텐츠를 제목 줄 밑까지 깔고(`.fullSizeContentView`)
//     제목 줄을 투명하게 두며, 빈 `NSToolbar`(.unified)로 제목 줄을 52 로 키워 신호등을 머리 가운데(위에서 26)에 세운다.
//     머리 자리의 클릭은 SwiftUI 로 간다(12-11 헤드리스 탐침: 제목 줄 자리 hitTest → NSHostingView).
//   · 판 — 지금 그대로(시스템 제목 줄 + 판 화면).
//
// 단계를 아는 것은 화면(게임 패널)이다 — 패널이 `.duelWindowStage(_:)` 로 알리면 이 파일이 창을 바꾼다. 컨트롤러의 `show()` 는
// 마지막 단계를 다시 입힌다(`DuelWindowChrome.reapply`).
import AppKit
import CheckCore
import SwiftUI

/// 창 단계.
enum DuelWindowStage: Equatable {
    /// 대기창 820×600.
    case lobby
    /// 판 화면(대국 · 결과 · 관전) — 그 게임 판 크기.
    case board(CGSize)

    var contentSize: CGSize {
        switch self {
        case .lobby: DuelLobbyLayout.contentSize
        case .board(let size): size
        }
    }

    var isLobby: Bool { self == .lobby }
}

@MainActor
enum DuelWindowChrome {
    /// 창마다 지금 단계(창을 만들 때 대기창으로 시작한다).
    private static var stages: [ObjectIdentifier: DuelWindowStage] = [:]
    /// 대기창 제목 줄을 52 로 키우는 빈 도구 막대의 이름.
    static let toolbarIdentifier = "check.duel.lobby.toolbar"

    /// 이 창의 지금 단계(모르면 nil).
    static func stage(of window: NSWindow) -> DuelWindowStage? { stages[ObjectIdentifier(window)] }

    /// 지금 단계의 콘텐츠 크기(모르면 대기창).
    static func contentSize(of window: NSWindow) -> CGSize { (stage(of: window) ?? .lobby).contentSize }

    /// 창을 만든 직후 — 호스팅 뷰가 창 크기를 붙들지 않게 하고(크기는 이 파일이 정한다) 대기창 단계로 둔다.
    static func prepare(_ window: NSWindow, hosting: NSView? = nil) {
        if let hosting = hosting as? NSHostingView<AnyView> { hosting.sizingOptions = [] }
        apply(.lobby, to: window, animate: false, force: true)
    }

    /// 단계를 입힌다. 같은 단계면 아무것도 안 한다(`force` 가 아니면).
    static func apply(_ stage: DuelWindowStage, to window: NSWindow, animate: Bool = true, force: Bool = false) {
        let key = ObjectIdentifier(window)
        if !force, stages[key] == stage { return }
        stages[key] = stage
        let oldFrame = window.frame
        applyChrome(stage.isLobby, to: window)
        let size = stage.contentSize
        let target = frame(
            for: window.frameRect(forContentRect: NSRect(origin: .zero, size: size)).size,
            keepingTopCenterOf: oldFrame,
            in: (window.screen ?? NSScreen.main)?.visibleFrame
        )
        window.contentMinSize = size
        window.contentMaxSize = size
        if window.frame != target {
            let animates = animate && window.isVisible && !CheckPanelVisibility.isRunningTests
            window.setFrame(target, display: window.isVisible, animate: animates)
        }
    }

    /// 마지막 단계를 다시 입힌다(`show()` · 화면 배율이 바뀐 뒤). 모르면 대기창.
    static func reapply(_ window: NSWindow) {
        apply(stage(of: window) ?? .lobby, to: window, animate: false, force: true)
    }

    /// 창을 잊는다(창을 버릴 때 — 재생성 상한에 걸린 고착 창).
    static func forget(_ window: NSWindow) { stages[ObjectIdentifier(window)] = nil }

    /// 새 창 틀 — 옛 틀의 **위 가운데 점**을 그대로 두고, 화면 안으로 밀어 넣는다(순수 — 시험이 직접 잰다).
    nonisolated static func frame(for size: CGSize, keepingTopCenterOf old: NSRect, in visible: NSRect?) -> NSRect {
        var rect = NSRect(x: old.midX - size.width / 2, y: old.maxY - size.height, width: size.width, height: size.height)
        guard let visible, visible.width > 0, visible.height > 0 else { return rect.integral }
        if rect.maxX > visible.maxX { rect.origin.x = visible.maxX - rect.width }
        if rect.minX < visible.minX { rect.origin.x = visible.minX }
        if rect.maxY > visible.maxY { rect.origin.y = visible.maxY - rect.height }
        if rect.minY < visible.minY { rect.origin.y = min(visible.minY, visible.maxY - rect.height) }
        return NSRect(x: rect.origin.x.rounded(), y: rect.origin.y.rounded(), width: rect.width, height: rect.height)
    }

    /// 대기창 머리(투명 제목 줄 52 · 콘텐츠를 제목 줄 밑까지) ↔ 판 머리(시스템 제목 줄).
    private static func applyChrome(_ lobby: Bool, to window: NSWindow) {
        if lobby {
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            if window.toolbar?.identifier != toolbarIdentifier {
                window.toolbar = NSToolbar(identifier: toolbarIdentifier)
            }
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .none
        } else {
            window.toolbar = nil
            window.toolbarStyle = .automatic
            window.styleMask.remove(.fullSizeContentView)
            window.titlebarAppearsTransparent = false
            window.titleVisibility = .visible
            window.titlebarSeparatorStyle = .automatic
        }
    }
}

// MARK: - 화면 → 창

extension View {
    /// 이 화면이 어느 단계인지 창에 알린다(창이 그 크기 · 머리로 바뀐다).
    /// 렌더 시험 그림에서는 `isActive: false` 를 준다 — `ImageRenderer` 는 AppKit 뷰를 못 그려 노란 '못 그림' 판을 찍는다
    /// (패널의 스냅숏 문 `clipsOverflowInsteadOfScroll` 같은 값을 뒤집어 넘긴다).
    @ViewBuilder
    func duelWindowStage(_ stage: DuelWindowStage, isActive: Bool = true) -> some View {
        if isActive {
            background(DuelWindowStageReader(stage: stage))
                // 대기창은 콘텐츠를 제목 줄 밑까지 깐다(`.fullSizeContentView` + 빈 도구 막대). 호스팅 뷰가 주는 위 안전 여백(66)을
                // 따르면 600 높이가 아래 534 에 가운데로 놓여 머리 · 그림 띠가 33pt 내려가고 아래 33pt 가 잘린다(렌더 시험은 창이 없어
                // 못 본다 — V0407LobbyWindowSafeAreaTests 가 실제 창으로 잰다). 판 단계는 제목 줄 아래 콘텐츠라 여백이 0 — 그대로다.
                .ignoresSafeArea()
        } else {
            self
        }
    }
}

/// 창을 찾아 단계를 입히는 보이지 않는 뷰.
struct DuelWindowStageReader: NSViewRepresentable {
    let stage: DuelWindowStage

    func makeNSView(context: Context) -> StageView {
        let view = StageView()
        view.stage = stage
        return view
    }

    func updateNSView(_ view: StageView, context: Context) {
        view.stage = stage
        view.applyIfPossible()
    }

    final class StageView: NSView {
        var stage: DuelWindowStage = .lobby

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            applyIfPossible()
        }

        func applyIfPossible() {
            guard let window else { return }
            let stage = stage
            // 레이아웃 도중에 창 틀을 바꾸지 않는다 — 한 박자 뒤에.
            DispatchQueue.main.async { [weak window] in
                guard let window else { return }
                MainActor.assumeIsolated { DuelWindowChrome.apply(stage, to: window) }
            }
        }
    }
}

/// 대기창 머리를 잡고 창을 끄는 자리(제목 줄을 투명하게 깔아 SwiftUI 가 클릭을 받으므로, 빈 머리는 직접 창을 끌게 한다).
struct DuelWindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
