import AppKit
import CheckCore
import ImageIO
import SwiftUI

// 그룹 만들 때 사진 필수 — 맥 0.4.5 화면(결재 #d_m5z8s2VhxRtW · #d_rHCheXp7xG1x).
// 인계 `.claude/group-photo-required-1211/HANDOFF-mac-045.md` · 공통 §1 · §3 · §7. 시안 `mock/png/mac-*.png` · `mock/cover-png/`.
//  · `GroupCreatePhotoRow` — 만들기 칸 이름 위 사진 줄(56 둥근 네모 · 두 줄 글). 빈 칸 = 점선 + 카메라, 고른 뒤 = 미리보기.
//  · `GroupPhotoBandView` — 홈 팀 카드 맨 위 띠(그룹장 · 부그룹장 · 사진 없을 때만).
//  · `GroupAingCover` · `GroupLoadingCover` — 사진 없는 그룹 표지(`GroupPhotoBadge` 가 부른다 — 표지는 그 한 부품에서만 바뀐다).
// 맥은 맥 지금 디자인(CheckTheme · 본문 열 316)을 따른다 — 폰 밤 유리 토큰을 가져오지 않는다. 맥 팝오버는 어두운 판 하나다.
// ImageRenderer 가 못 그리는 메뉴 · 고르기 · 글자 칸을 새로 쓰지 않는다(메모 imagerenderer-blindfolds-menu).

// MARK: - 만들기 사진 줄

enum GroupCreatePhotoLayout {
    /// 사진 칸 한 변(맥 인계 ① — `GroupPhotoBadge` 와 같은 꼴, 변 × 0.28).
    static let side: CGFloat = 56
    /// 흔들림 — 좌우 6pt · 0.35초(공통 §1).
    static let shakeTravel: CGFloat = 6
    static let shakeDuration: Double = 0.35
}

/// 만들기 칸 사진 줄. 줄 전체가 단추 → 파일 고르기 → 자르기 덮개(그룹 패널을 덮는다 · 새 창 없음).
struct GroupCreatePhotoRow: View {
    let store: WorkTimerStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shake: CGFloat = 0

    var body: some View {
        let photo = store.groupPhoto.createPhoto
        let nudging = store.groupPhoto.createNudging && photo == nil
        VStack(alignment: .leading, spacing: 4) {
            Button {
                store.pickCreateGroupPhoto()
            } label: {
                HStack(spacing: 12) {
                    GroupCreatePhotoSlot(preview: photo?.preview.image, nudging: nudging)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(Self.title(picked: photo != nil, nudging: nudging))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(nudging ? CheckTheme.danger : CheckTheme.accent)
                            .lineLimit(1)
                        Text(store.groupPhoto.preparing ? MessagePhotoText.preparing
                             : (photo == nil ? GroupPhotoCopy.createPickDetail : GroupPhotoCopy.createPickedDetail))
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!store.canPickCreateGroupPhoto)
            .modifier(GroupShakeEffect(phase: shake))
            .accessibilityLabel(Self.spoken(picked: photo != nil, nudging: nudging))
            if let notice = store.groupPhoto.createNotice {
                Text(notice)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // 사진 없이 [그룹 만들기]를 누를 때마다 한 번 흔들린다. 동작 줄이기면 흔들림 없이 색만(공통 §1).
        .onChange(of: store.groupPhoto.createNudgeCount) { _, _ in
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: GroupCreatePhotoLayout.shakeDuration)) { shake += 1 }
        }
    }

    static func title(picked: Bool, nudging: Bool) -> String {
        if picked { return GroupPhotoCopy.createPicked }
        return nudging ? GroupPhotoCopy.createNeedPhoto : GroupPhotoCopy.createPick
    }

    /// 읽는 말(공통 §6) — 빈 칸 '그룹 사진 고르기' · 고른 뒤 '그룹 사진, 눌러서 바꾸기' · 꺼진 단추 누름 '그룹 사진을 올려 주세요'.
    static func spoken(picked: Bool, nudging: Bool) -> String {
        if picked { return GroupPhotoCopy.createPickedSpoken }
        return nudging ? GroupPhotoCopy.createNeedPhoto : GroupPhotoCopy.createPick
    }
}

/// 사진 칸 56 — 빈 칸은 점선 테 + 카메라(빨간 표시면 빨강), 고른 뒤는 미리보기를 꽉 채운다.
struct GroupCreatePhotoSlot: View {
    let preview: CGImage?
    let nudging: Bool

    var body: some View {
        let side = GroupCreatePhotoLayout.side
        let shape = RoundedRectangle(cornerRadius: side * 0.28, style: .continuous)
        ZStack {
            if let preview {
                Image(decorative: preview, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.black.opacity(0.10), lineWidth: 1))
            } else {
                shape.fill(nudging ? CheckTheme.danger.opacity(0.10) : CheckTheme.fieldFill)
                shape.strokeBorder(nudging ? CheckTheme.danger : CheckTheme.secondaryText.opacity(0.55),
                                   style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                Image(systemName: "camera")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(nudging ? CheckTheme.danger : CheckTheme.secondaryText)
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

/// 좌우로 두 번 오가는 흔들림. `phase` 가 1 늘 때마다 한 번(끝은 늘 제자리 — sin(2πn) = 0).
struct GroupShakeEffect: GeometryEffect {
    var phase: CGFloat
    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: GroupCreatePhotoLayout.shakeTravel * sin(phase * .pi * 4), y: 0))
    }
}

/// 만들기 → 사진 올리기가 도는 동안 [그룹 만들기] 자리(같은 높이 34).
struct GroupCreateProgressRow: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(GroupPhotoCopy.creating)
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 그룹 화면 띠

enum GroupPhotoBandLayout {
    /// 띠 높이(두 줄 글 + 위아래 여백) — 한 줄 띠(④ 잠금)도 같은 높이(줄이 흔들리지 않게).
    static let height: CGFloat = 44
    /// 띠 + 팀 카드 VStack 간격(12) — 홈 팀원 목록 예산에서 뺀다(창 700pt 상한).
    static let reserve: CGFloat = height + 12
}

/// 홈 팀 카드 맨 위 띠(공통 §3). 닫기 단추 없음 — 사진이 생기면 저절로 사라진다.
struct GroupPhotoBandView: View {
    let store: WorkTimerStore
    let band: GroupPhotoBand

    var body: some View {
        let detail = store.groupPhotoBandDetail
        let tint = band.isError ? CheckTheme.danger : CheckTheme.accent
        HStack(spacing: 9) {
            Image(systemName: "camera")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(band.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let detail {
                    Text(detail.text)
                        .font(.caption2)
                        .foregroundStyle(detail.isError ? CheckTheme.danger : CheckTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 6)
            if let button = band.button {
                GroupSmallButton(title: button, prominent: true, enabled: store.canChangeSelectedGroupPhoto) {
                    store.tapGroupPhotoBandButton()
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: GroupPhotoBandLayout.height, maxHeight: GroupPhotoBandLayout.height)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(tint.opacity(band.isError ? 0.12 : 0.08))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(tint.opacity(band.isError ? 0.45 : 0.35), lineWidth: 1))
        )
        .accessibilityElement(children: .contain)
    }
}

// MARK: - 사진 없는 그룹 표지(기본 아잉이 그림)

/// 표지 꼴 숫자 · 그림(공통 §7). 그림은 사람 기본 얼굴과 같은 원본 — 번들 `aing-neutral.png`(착용 캐릭터를 따르지 않는다).
/// **새로 그리거나 구운 그림이 없다** — 그릴 때 겹쳐 그린다.
enum GroupCoverArt {
    /// 그림 한 변 = 표지 변 × 1.18.
    static let artScale: CGFloat = 1.18
    /// 아래로 변 × 0.14 내린다(몸 아래가 테에 걸려 잘리는 꼴 — 시안 그대로).
    static let artDrop: CGFloat = 0.14
    /// 바탕(맥 지금 틴트) · 안쪽 테.
    static let tint = CheckTheme.accent.opacity(0.18)
    static let line = CheckTheme.accent.opacity(0.40)

    nonisolated(unsafe) static let aing: CGImage? = {
        guard let url = CheckMascotAssets.url(for: .neutral),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }()
}

/// 사진 없음 · 가림(서버가 null) · 경로 꼴 틀림 · 받기 실패 → 기본 아잉이 얼굴.
struct GroupAingCover: View {
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        ZStack {
            shape.fill(GroupCoverArt.tint)
            if let art = GroupCoverArt.aing {
                Image(decorative: art, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size * GroupCoverArt.artScale, height: size * GroupCoverArt.artScale)
                    .offset(y: size * GroupCoverArt.artDrop)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(GroupCoverArt.line, lineWidth: 1))
    }
}

/// 경로는 있고 받는 중 — 그림 없는 빈 네모(바탕 + 테만). 아잉이를 잠깐 보였다가 사진으로 바꾸지 않게(공통 §7).
struct GroupLoadingCover: View {
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        shape.fill(GroupCoverArt.tint)
            .frame(width: size, height: size)
            .overlay(shape.strokeBorder(GroupCoverArt.line, lineWidth: 1))
    }
}
