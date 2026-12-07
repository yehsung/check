import AppKit
import CheckCore
import SwiftUI

// 그룹 사진 바꾸기 화면(맥 0.4.4 — 인계 `.claude/group-photo-1206/HANDOFF-mac.md` 6절).
//  · 설정 맨 위 '그룹 사진' 칸(`GroupPhotoSection`) — 72 표지 · [사진 바꾸기] · [지우기] · 안내 줄 · 상태 줄 · 지우기 확인 줄.
//  · 자르기 덮개(`GroupPhotoCropOverlay`) — 그룹 패널을 통째로 덮는다(overlay — 창 높이 그대로). 새 창을 띄우지 않는다.
// 판정 · 흐름은 스토어(`WorkTimerStoreGroupPhoto`) 한 곳. 자르기 셈은 공용 `GroupPhotoCrop`, 맥만의 덧셈(밀대 눈금 · 휠 판정)은 이 파일.
// ImageRenderer 가 못 그리는 메뉴 · 고르기 · 글자 칸을 쓰지 않는다(메모 imagerenderer-blindfolds-menu).

/// 설정 맨 위 '그룹 사진' 칸.
struct GroupPhotoSection: View {
    let store: WorkTimerStore

    var body: some View {
        let group = store.selectedGroup
        let url = GroupPhoto.url(path: group?.photoPath)
        let canChange = store.canChangeSelectedGroupPhoto
        VStack(alignment: .leading, spacing: 8) {
            GroupSectionLabel(title: GroupPhotoCopy.sectionTitle)
            HStack(spacing: 12) {
                // 이 자리만 표지가 홀로 선다(옆에 이름 글자가 없다) — 사진이면 "<이름> 그룹 사진"으로 읽힌다.
                GroupPhotoBadge(name: group?.name ?? "그룹", url: url, size: 72)
                VStack(alignment: .leading, spacing: 6) {
                    GroupSmallButton(title: GroupPhotoCopy.changeButton, prominent: true, enabled: canChange) {
                        store.pickGroupPhoto()
                    }
                    // 가린 사진은 경로가 null 로 와서 [지우기]가 없다(§8-3 ⑫).
                    if url != nil {
                        GroupSmallButton(title: GroupPhotoCopy.removeButton, danger: true, enabled: canChange) {
                            store.groupPhoto.notice = nil
                            store.groupPhoto.confirmingRemove = true
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            if let guide = store.groupPhotoGuideLine {
                Text(guide)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let progress = store.groupPhotoProgressLine {
                Text(progress)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
            } else if let notice = store.groupPhoto.notice {
                Text(notice.text)
                    .font(.caption)
                    .foregroundStyle(notice.isError ? CheckTheme.danger : CheckTheme.working)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if store.groupPhoto.confirmingRemove, url != nil {
                removeConfirm
            }
        }
    }

    /// 지우기 확인 줄 — 맥 확인 줄(`GroupConfirmRow`)과 같은 모양 · 같은 자리 순서([취소] 왼쪽 · [지우기] 오른쪽).
    private var removeConfirm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(GroupPhotoCopy.removeConfirm)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                GroupSmallButton(title: "취소", enabled: true) { store.groupPhoto.confirmingRemove = false }
                GroupSmallButton(title: GroupPhotoCopy.removeButton, danger: true, enabled: store.canRemoveSelectedGroupPhoto) {
                    Task { @MainActor in await store.removeSelectedGroupPhoto() }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9)
                .fill(CheckTheme.danger.opacity(0.08))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(CheckTheme.danger.opacity(0.45), lineWidth: 1))
        )
    }
}

// MARK: - 자르기 덮개

/// 덮개 안 배치 숫자(인계 6-4 표). 머리 16 · 간격 8 · 그림판 · 간격 10 · 밀대 22 · 간격 10 · 단추 26.
enum GroupPhotoCropLayout {
    static let headerHeight: CGFloat = 16
    static let sliderHeight: CGFloat = 22
    static let buttonsHeight: CGFloat = 26
    /// 그림판을 뺀 높이(16 + 8 + 10 + 22 + 10 + 26).
    static let chrome: CGFloat = 92
    static let maxSide: CGFloat = 240
    static let minSide: CGFloat = 48

    /// 가운데 정사각 창 한 변 — 덮개가 처음 설 때 한 번 정해 고정한다(그 뒤 패널이 흔들려도 그대로).
    static func side(height: CGFloat) -> CGFloat { max(minSide, min(maxSide, height - chrome - 16)) }
    static func boardHeight(height: CGFloat) -> CGFloat { max(0, height - chrome) }
}

/// 밀대 눈금(맥 덧셈) — `t ∈ [0, 1]` ↔ `scale = fit × (max / fit)^t`(곱셈 눈금: 같은 거리를 밀면 같은 비율로 커진다).
enum GroupPhotoScaleSlider {
    static func scale(t: Double, fit: CGFloat, upper: CGFloat) -> CGFloat {
        guard fit > 0, upper > fit else { return fit }
        let clamped = CGFloat(min(max(t, 0), 1))
        return fit * pow(upper / fit, clamped)
    }

    static func t(scale: CGFloat, fit: CGFloat, upper: CGFloat) -> Double {
        guard fit > 0, upper > fit, scale > 0 else { return 0 }
        let value = Double(log(scale / fit) / log(upper / fit))
        return min(max(value, 0), 1)
    }
}

/// 휠 한 번을 어떻게 쓸지(순수 — `.scrollWheel` NSEvent 는 시험에서 만들 수 없다).
enum GroupPhotoWheelAction: Equatable {
    /// 창 가운데 기준 확대 · 축소(곱할 값).
    case zoom(CGFloat)
    /// 옮기기(pt).
    case pan(CGSize)
    /// 쓰지 않는다 — 이벤트를 그대로 흘려보낸다.
    case pass

    static let wheelStep: CGFloat = 1.1

    /// 마우스 휠(정밀 아님) = 한 눈금마다 1.1배 — 손가락을 위로 굴리면 커진다('자연스러운 스크롤'이 켜져 있으면 값이 뒤집혀 온다).
    /// 트랙패드 두 손가락(정밀) = 옮기기(키우기는 핀치가 맡는다).
    static func decide(precise: Bool, deltaX: CGFloat, deltaY: CGFloat, invertedFromDevice: Bool) -> GroupPhotoWheelAction {
        if precise {
            guard deltaX != 0 || deltaY != 0 else { return .pass }
            return .pan(CGSize(width: deltaX, height: deltaY))
        }
        guard deltaY != 0 else { return .pass }
        let physicalUp = invertedFromDevice ? deltaY < 0 : deltaY > 0
        return .zoom(physicalUp ? wheelStep : 1 / wheelStep)
    }
}

/// `NSEvent` 모니터 토큰 상자(deinit 에서 꺼내 메인에서 뗀다 — 할 일 보드와 같은 꼴).
private final class GroupPhotoWheelToken: @unchecked Sendable {
    let raw: Any
    init(_ raw: Any) { self.raw = raw }
}

/// 덮개가 떠 있는 동안만 거는 로컬 휠 모니터. **덮개가 있는 창의 휠만** 쓰고 나머지(할 일 보드 · 게임 창)는 흘려보낸다.
@MainActor
final class GroupPhotoWheelMonitor {
    private var token: GroupPhotoWheelToken?
    weak var window: NSWindow?
    private var onAction: ((GroupPhotoWheelAction) -> Void)?

    var isInstalled: Bool { token != nil }

    /// 설치는 멱등이 아니라 **교체**(먼저 지우고 건다 — 메모 local-event-monitor-gates 함정 1).
    func install(onAction: @escaping (GroupPhotoWheelAction) -> Void) {
        remove()
        self.onAction = onAction
        // `[weak self]` 는 바깥 클로저에. 주인이 없으면 **이벤트를 그대로 돌려준다** — 삼키면 앱의 모든 스크롤이 죽는다.
        let raw = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self else { return event }
            let consumed = MainActor.assumeIsolated { self.handle(event) }
            return consumed ? nil : event
        }
        token = raw.map(GroupPhotoWheelToken.init)
    }

    func remove() {
        if let token { NSEvent.removeMonitor(token.raw) }
        token = nil
        onAction = nil
    }

    deinit {
        guard let token else { return }
        Task { @MainActor in NSEvent.removeMonitor(token.raw) }
    }

    /// 삼킬지(true) 흘려보낼지. 창은 `isKeyWindow` 가 아니라 **같은 창인가**로만 거른다(함정 2).
    private func handle(_ event: NSEvent) -> Bool {
        guard let window, event.window === window, let onAction else { return false }
        let action = GroupPhotoWheelAction.decide(precise: event.hasPreciseScrollingDeltas, deltaX: event.scrollingDeltaX,
                                                  deltaY: event.scrollingDeltaY,
                                                  invertedFromDevice: event.isDirectionInvertedFromDevice)
        guard action != .pass else { return false }
        onAction(action)
        return true
    }
}

/// 덮개가 놓인 창을 알려 주는 0×0 뷰.
private struct GroupPhotoWindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: ReaderView, context: Context) { nsView.onWindow = onWindow }

    final class ReaderView: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }
    }
}

/// 자르기 덮개(팝업 안 — 그룹 패널을 덮는다).
struct GroupPhotoCropOverlay: View {
    let store: WorkTimerStore
    let draft: GroupPhotoDraft

    /// 맞춤 상태는 뷰의 것(60Hz 로 스토어를 흔들지 않는다). nil = 아직 처음 값(창 변이 정해지기 전).
    @State private var crop: GroupPhotoCrop?
    @State private var dragStart: CGSize?
    @State private var pinchStart: CGFloat?
    @State private var wheel = GroupPhotoWheelMonitor()

    private var imageSize: CGSize { CGSize(width: draft.pixelWidth, height: draft.pixelHeight) }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height
            let current = crop ?? GroupPhotoCrop(imageSize: imageSize, window: GroupPhotoCropLayout.side(height: height))
            VStack(alignment: .leading, spacing: 0) {
                header
                    .frame(height: GroupPhotoCropLayout.headerHeight)
                Spacer().frame(height: 8)
                board(current, width: proxy.size.width, height: GroupPhotoCropLayout.boardHeight(height: height))
                Spacer().frame(height: 10)
                slider(current)
                    .frame(height: GroupPhotoCropLayout.sliderHeight)
                Spacer().frame(height: 10)
                buttons(current)
                    .frame(height: GroupPhotoCropLayout.buttonsHeight)
            }
            .onAppear {
                if crop == nil { crop = current }
                let binding = $crop
                wheel.install { action in
                    guard var next = binding.wrappedValue else { return }
                    switch action {
                    case .zoom(let factor): next.zoom(to: next.scale * factor)
                    case .pan(let delta): next.set(scale: next.scale, offset: CGSize(width: next.offset.width + delta.width,
                                                                                     height: next.offset.height + delta.height))
                    case .pass: return
                    }
                    binding.wrappedValue = next
                }
            }
        }
        .background(GroupPhotoWindowReader { wheel.window = $0 }.frame(width: 0, height: 0))
        .onDisappear { wheel.remove() }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(GroupPhotoCopy.cropTitle)
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
            Spacer(minLength: 4)
            Text(GroupPhotoCopy.cropGuide)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private func board(_ current: GroupPhotoCrop, width: CGFloat, height: CGFloat) -> some View {
        let side = current.window
        let radius = side * 0.28
        let windowRect = CGRect(x: (width - side) / 2, y: (height - side) / 2, width: side, height: side)
        // 모든 층을 판 크기(width×height)에 묶는다 — 판보다 큰 그림이 ZStack 크기를 키우면 절대 좌표로 그리는 어둡게 층이
        // 그림 쪽으로 밀린다(12-07 렌더에서 잡음: 창 밖 어둡게가 왼쪽으로 94pt 밀려 창 오른쪽 밖이 밝게 남았다).
        return ZStack {
            Rectangle().fill(CheckTheme.background)
            // 창 자리는 흰색 — 전체 보이기의 흰 여백 · 투명 픽셀이 실제 올라갈 색과 같게(작업 그림은 투명을 펴지 않는다).
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Color.white)
                .frame(width: side, height: side)
            Image(decorative: draft.image.image, scale: 1)
                .resizable()
                .interpolation(.high)
                .frame(width: imageSize.width * current.scale, height: imageSize.height * current.scale)
                .offset(current.offset)
                .frame(width: width, height: height)
            // 창 밖 어둡게(검정 45%) — 창 자리(둥근 네모 28%)만 뚫는다.
            Path { path in
                path.addRect(CGRect(x: 0, y: 0, width: width, height: height))
                path.addRoundedRect(in: windowRect, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
            }
            .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
            .frame(width: width, height: height)
            // 안내선 — 흰 90% · 1.5pt(세 기기 같은 값, CONTRACT §8-3 ⑧).
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(Color.white.opacity(0.9), lineWidth: 1.5)
                .frame(width: side, height: side)
        }
        .frame(width: width, height: height)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    guard var next = crop ?? Optional(current) else { return }
                    let start = dragStart ?? next.offset
                    if dragStart == nil { dragStart = start }
                    next.set(scale: next.scale, offset: CGSize(width: start.width + value.translation.width,
                                                               height: start.height + value.translation.height))
                    crop = next
                }
                .onEnded { _ in dragStart = nil }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    guard var next = crop ?? Optional(current) else { return }
                    let start = pinchStart ?? next.scale
                    if pinchStart == nil { pinchStart = start }
                    next.zoom(to: start * value.magnification)
                    crop = next
                }
                .onEnded { _ in pinchStart = nil }
        )
        .onTapGesture(count: 2) {
            var next = crop ?? current
            next.toggleFillFit()
            crop = next
        }
        .accessibilityElement()
        .accessibilityLabel(GroupPhotoCopy.cropTitle)
        .accessibilityHint(GroupPhotoCopy.cropGuide)
        // 아이폰 1.0.24 와 같은 이름의 동작 둘(12-07 맞춤). 크기 조절은 밀대('크기')가 맡는다.
        .accessibilityAction(named: GroupPhotoCopy.fillAction) {
            var next = crop ?? current
            next.set(scale: next.fillScale, offset: .zero)
            crop = next
        }
        .accessibilityAction(named: GroupPhotoCopy.fitAction) {
            var next = crop ?? current
            next.set(scale: next.fitScale, offset: .zero)
            crop = next
        }
    }

    private func slider(_ current: GroupPhotoCrop) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "photo")
                .font(.system(size: 11))
                .foregroundStyle(CheckTheme.secondaryText)
                .accessibilityHidden(true)
            Slider(value: Binding(
                get: { GroupPhotoScaleSlider.t(scale: current.scale, fit: current.fitScale, upper: current.maxScale) },
                set: { t in
                    var next = crop ?? current
                    next.zoom(to: GroupPhotoScaleSlider.scale(t: t, fit: next.fitScale, upper: next.maxScale))
                    crop = next
                }
            ), in: 0...1)
            .controlSize(.small)
            .accessibilityLabel(GroupPhotoCopy.sliderLabel)
            Image(systemName: "photo")
                .font(.system(size: 15))
                .foregroundStyle(CheckTheme.secondaryText)
                .accessibilityHidden(true)
        }
    }

    private func buttons(_ current: GroupPhotoCrop) -> some View {
        let uploading = store.groupPhoto.uploading
        return HStack(spacing: 8) {
            if let error = store.groupPhoto.cropError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.danger)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
            GroupSmallButton(title: "취소", enabled: !uploading) { store.cancelGroupPhotoCrop() }
            if uploading {
                Text(GroupPhotoCopy.uploading)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
            } else {
                GroupSmallButton(title: "완료", prominent: true, enabled: true) {
                    let rect = (crop ?? current).cropRect
                    Task { @MainActor in await store.commitGroupPhotoCrop(rect) }
                }
            }
        }
    }
}
