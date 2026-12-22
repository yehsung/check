#if os(iOS)
import CheckCore
import PhotosUI
import SwiftUI

// 〔1.0.24 · 그룹 사진 바꾸기 — 인계 group-photo-1206/HANDOFF-ios.md B1-2 · B1-3 · 계약 §4 · §8-2-1 · §8-3-8〕
// 사진 고르기(시스템 PhotosPicker — 권한을 묻지 않는다) → 작업 그림(긴 변 2048 · EXIF 방향) → 자르기 화면 → 384 JPEG → begin · 올리기 · set.
// 그룹 설정 '그룹 사진' 칸과 그룹 화면 큰 표지가 같은 흐름(`groupPhotoFlow`)을 쓴다.

/// 자르기 화면에 넘기는 고른 사진(`CGImage` 는 Identifiable 이 아니라 싸개를 둔다 — 메인 밖과 오갈 때는 `MessagePhotoImageBox`).
struct GroupPhotoDraft: Identifiable {
    let id = UUID()
    let groupID: String
    let image: MessagePhotoImageBox
}

/// 고른 사진 → 작업 그림 → 자르기 덮개. 고른 뒤 `picked` 를 바로 nil 로 되돌린다(같은 사진을 다시 골라도 `onChange` 가 불리게).
private struct GroupPhotoFlow: ViewModifier {
    let groups: GroupsStore
    let groupID: String
    @Binding var picked: PhotosPickerItem?
    /// 〔1.0.25 · 만들 때 사진 필수 §1〕 있으면 [완료]가 올리지 않고 384 JPEG 을 여기로 넘긴다(그룹 id 가 아직 없다).
    var onRendered: ((Data) -> Void)? = nil
    @State private var draft: GroupPhotoDraft?

    func body(content: Content) -> some View {
        content
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                Task { @MainActor in
                    let data = try? await item.loadTransferable(type: Data.self)
                    let box: MessagePhotoImageBox? = await Task.detached(priority: .userInitiated) {
                        guard let data, let image = GroupPhotoRenderer.workingImage(from: data) else { return nil }
                        return MessagePhotoImageBox(image)
                    }.value
                    guard let box else {
                        groups.showToast(GroupsText.photoUnreadable)
                        return
                    }
                    await Self.waitUntilPickerIsGone()
                    draft = GroupPhotoDraft(groupID: groupID, image: box)
                }
            }
            .fullScreenCover(item: $draft) { draft in
                GroupPhotoEditor(groups: groups, draft: draft, onRendered: onRendered)
            }
    }

    /// 사진 고르개가 다 내려간 뒤에 자르기 덮개를 띄운다 — 내려가는 도중에 띄우면 덮개가 안전 여백 0 을 받는다(아래 `missingInsets` 주석).
    /// 내려가는 화면이 없을 때까지 기다리되, 2초를 넘기지 않는다(못 알아봐도 덮개는 뜬다 — 그때는 `missingInsets` 가 막는다).
    private static func waitUntilPickerIsGone() async {
        for _ in 0..<40 {
            guard isAnythingLeaving else { return }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// 지금 내려가는 중인 화면이 있는가(고르개는 사진을 고른 순간 스스로 내려가기 시작한다 — 실측: 자료를 다 읽은 때에도 아직 내려가는 중).
    private static var isAnythingLeaving: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for window in scenes.flatMap(\.windows) {
            var top = window.rootViewController
            while let next = top?.presentedViewController {
                if next.isBeingDismissed { return true }
                top = next
            }
        }
        return false
    }
}

extension View {
    /// 그룹 사진 고르기 → 자르기 → 올리기(설정 칸 · 큰 표지 두 자리가 같은 흐름).
    func groupPhotoFlow(groups: GroupsStore, groupID: String, picked: Binding<PhotosPickerItem?>) -> some View {
        modifier(GroupPhotoFlow(groups: groups, groupID: groupID, picked: picked))
    }

    /// 〔1.0.25 · 만들 때 사진 필수 §1〕 만들기 사진 칸 — 고르기 → 자르기(설정과 같은 화면) → [완료]에서 384 JPEG 을 돌려줄 뿐 올리지 않는다.
    /// 자르기에서 [취소]면 아무것도 넘기지 않는다(칸은 앞 상태 그대로).
    func groupPhotoPickFlow(groups: GroupsStore, picked: Binding<PhotosPickerItem?>, onRendered: @escaping (Data) -> Void) -> some View {
        modifier(GroupPhotoFlow(groups: groups, groupID: "", picked: picked, onRendered: onRendered))
    }
}

/// 자르기 화면 — 가운데 정사각 창 · 창 밖 검정 45% · 둥근 네모(28%) 안내선 흰 90% 1.5pt · 끌기 + 두 손가락 + 두 번 누르기.
/// 셈은 CheckCore `GroupPhotoCrop`(맥 · 안드로이드와 같은 규칙 — 확대 기준점 창 가운데, 고무줄 되돌림 없음).
struct GroupPhotoEditor: View {
    let groups: GroupsStore
    let draft: GroupPhotoDraft
    /// 있으면 만들기 칸 모드 — [완료]가 올리지 않고 JPEG 을 넘긴 뒤 닫는다.
    var onRendered: ((Data) -> Void)? = nil

    @State private var crop: GroupPhotoCrop?
    /// 끌기 · 두 손가락은 지난 값과의 차이만 더한다(둘이 함께 움직여도 한쪽이 끝날 때 다른 쪽이 두 번 먹지 않게).
    @State private var lastTranslation: CGSize = .zero
    @State private var lastMagnification: CGFloat = 1
    @State private var rendering = false
    @Environment(\.dismiss) private var dismiss

    /// 창 둘레 여백(좌우 합 48 — 값은 추측, 시안 없음).
    private static let sideInset: CGFloat = 48
    private static let corner: CGFloat = 0.28
    private static let dim: Double = 0.45
    private static let stepZoom: CGFloat = 1.25

    private var sending: Bool { rendering || (onRendered == nil && groups.photoUploadingIDs.contains(draft.groupID)) }

    var body: some View {
        GeometryReader { screen in
            let missing = Self.missingInsets(window: Self.windowInsets, given: screen.safeAreaInsets)
            VStack(spacing: 0) {
                topBar
                GeometryReader { proxy in
                    let side = Self.window(for: proxy.size)
                    stage(area: proxy.size, side: side)
                        .onAppear { prepare(side) }
                        .onChange(of: side) { _, newSide in
                            // 화면 돌림 · 창 크기 바뀜 — 자른 자리를 그대로 두고 새 창으로 묶는다(규칙 6).
                            crop = crop?.resized(window: newSide)
                        }
                }
                footer
            }
            .groupToast(groups)
            .padding(.top, missing.top)
            .padding(.bottom, missing.bottom)
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(sending)
    }

    // MARK: 안전 여백 — 12-23 대표님 아이폰에서 [취소] · [완료]가 상태 표시줄과 겹쳐 안 눌리던 고장
    //
    // 시스템 사진 고르개가 **내려가는 도중에** 이 덮개가 뜨면 iOS 가 덮개에 안전 여백 0 을 준다(위 · 아래 다, 닫을 때까지 그대로 —
    // iOS 26.5 · 27.2 실측. 고르개를 처음 여는 때만 가끔 제대로 온다). 그래서 받은 값을 그대로 믿지 않고, 창의 진짜 여백에서 모자란
    // 만큼만 채운다. 제대로 받았으면 더하는 값이 0 이다. 손가락 시험: `AingCheckGroupPhotoCropTouchTests`.

    static func missingInsets(window: EdgeInsets, given: EdgeInsets) -> (top: CGFloat, bottom: CGFloat) {
        (max(0, window.top - given.top), max(0, window.bottom - given.bottom))
    }

    private static var windowInsets: EdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = (scenes.first { $0.activationState == .foregroundActive } ?? scenes.first)?.windows ?? []
        return EdgeInsets(top: windows.map(\.safeAreaInsets.top).max() ?? 0, leading: 0,
                          bottom: windows.map(\.safeAreaInsets.bottom).max() ?? 0, trailing: 0)
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: { Self.barLabel(GroupsText.cancel, alignment: .leading) }
                .disabled(sending)
            Spacer(minLength: 0)
            Button { Task { await finish() } } label: { Self.barLabel(GroupsText.photoDone, alignment: .trailing) }
                .fontWeight(.semibold)
                .disabled(sending || crop == nil)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, MobileTheme.sideMargin)
        .frame(minHeight: 52)
    }

    /// 글자는 화면 여백에 맞추고, 누르는 자리만 44pt 이상.
    private static func barLabel(_ title: String, alignment: Alignment) -> some View {
        Text(title).lineLimit(1).frame(minWidth: 60, minHeight: 44, alignment: alignment).contentShape(Rectangle())
    }

    private var footer: some View {
        VStack(spacing: 10) {
            if sending {
                HStack(spacing: 8) {
                    ProgressView().tint(.white)
                    Text(GroupsText.photoUploading).font(.footnote).foregroundStyle(Color.white.opacity(0.85))
                }
            } else {
                Text(GroupsText.photoCropHint).font(.footnote).foregroundStyle(Color.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .padding(.horizontal, MobileTheme.sideMargin)
        .padding(.bottom, 8)
    }

    /// 창 한 변 S = min(폭 − 48, 높이 − 24).
    static func window(for area: CGSize) -> CGFloat {
        max(1, min(area.width - sideInset, area.height - 24))
    }

    private func prepare(_ side: CGFloat) {
        guard crop == nil else { return }
        let image = draft.image.image
        crop = GroupPhotoCrop(imageSize: CGSize(width: image.width, height: image.height), window: side)
    }

    @ViewBuilder
    private func stage(area: CGSize, side: CGFloat) -> some View {
        let image = draft.image.image
        let crop = crop ?? GroupPhotoCrop(imageSize: CGSize(width: image.width, height: image.height), window: side)
        let k = crop.scale
        let windowRect = CGRect(x: (area.width - side) / 2, y: (area.height - side) / 2, width: side, height: side)
        // 층마다 판 크기에 묶는다(판보다 큰 그림이 ZStack 을 키우면 덮개가 밀린다 — 맥 렌더에서 잡은 것).
        ZStack {
            // 창 안은 흰색 — 전체 보이기로 줄였을 때 남는 곳이 실제 올라갈 384 결과처럼 희게.
            Rectangle().fill(Color.white)
                .frame(width: side, height: side)
                .frame(width: area.width, height: area.height)
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
                .frame(width: CGFloat(image.width) * k, height: CGFloat(image.height) * k)
                .offset(crop.offset)
                .frame(width: area.width, height: area.height)
            // 창 밖만 검정 45% — 구멍은 둥근 네모 하나(짝수-홀수 채우기). 정사각 창 귀퉁이도 덮는다.
            Path { path in
                path.addRect(CGRect(origin: .zero, size: area))
                path.addRoundedRect(in: windowRect, cornerSize: CGSize(width: side * Self.corner, height: side * Self.corner), style: .continuous)
            }
            .fill(Color.black.opacity(Self.dim), style: FillStyle(eoFill: true))
            .frame(width: area.width, height: area.height)
            RoundedRectangle(cornerRadius: side * Self.corner, style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                .frame(width: side, height: side)
                .frame(width: area.width, height: area.height)
        }
        .frame(width: area.width, height: area.height)
        .clipped()
        .contentShape(Rectangle())
        .gesture(SimultaneousGesture(dragGesture, magnifyGesture))
        .onTapGesture(count: 2) { withAnimation(.easeOut(duration: 0.2)) { self.crop?.toggleFillFit() } }
        .accessibilityElement()
        .accessibilityLabel(GroupsText.photoCropTitle)
        .accessibilityHint(GroupsText.photoCropHint)
        .accessibilityAddTraits(.allowsDirectInteraction)
        .accessibilityAdjustableAction { direction in
            guard let current = self.crop else { return }
            switch direction {
            case .increment: self.crop?.zoom(to: current.scale * Self.stepZoom)
            case .decrement: self.crop?.zoom(to: current.scale / Self.stepZoom)
            @unknown default: break
            }
        }
        .accessibilityAction(named: Text(GroupsText.photoFill)) {
            guard let current = self.crop else { return }
            self.crop?.set(scale: current.fillScale, offset: .zero)
        }
        .accessibilityAction(named: Text(GroupsText.photoFit)) {
            guard let current = self.crop else { return }
            self.crop?.set(scale: current.fitScale, offset: .zero)
        }
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                let delta = CGSize(width: value.translation.width - lastTranslation.width,
                                   height: value.translation.height - lastTranslation.height)
                lastTranslation = value.translation
                crop?.drag(by: delta)
            }
            .onEnded { _ in lastTranslation = .zero }
    }

    private var magnifyGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                guard let current = crop, lastMagnification > 0 else { return }
                let ratio = value.magnification / lastMagnification
                lastMagnification = value.magnification
                // 창 가운데 기준(계약 §8-2-1 — 손가락 가운데가 아니다).
                crop?.zoom(to: current.scale * ratio)
            }
            .onEnded { _ in lastMagnification = 1 }
    }

    /// [완료] — 메인 밖에서 384 JPEG 를 굽고 보낸다. 실패하면 화면을 그대로 두고 한 줄(다시 [완료] 가능).
    /// 입구가 닫혔거나(문 · 역할) 잠겼으면 더 할 수 있는 것이 없어 닫는다.
    private func finish() async {
        guard let crop, !sending else { return }
        rendering = true
        let box = draft.image
        let rect = crop.cropRect
        let jpeg = await Task.detached(priority: .userInitiated) { GroupPhotoRenderer.render(box.image, crop: rect) }.value
        rendering = false
        guard let jpeg else {
            groups.showToast(GroupsText.photoFailed)
            return
        }
        if let onRendered {
            onRendered(jpeg)
            dismiss()
            return
        }
        if await groups.setGroupPhoto(draft.groupID, jpeg: jpeg) {
            dismiss()
        } else if !groups.canChangeGroupPhoto(draft.groupID) {
            dismiss()
        }
    }
}
#endif
