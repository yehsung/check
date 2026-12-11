#if os(iOS)
import SwiftUI

/// 그룹 칩 한 개 — 지금 탭과 순위 탭이 같은 모양을 쓴다(명세 12-1 '지금 탭과 같은 칩 모양').
struct GroupChip: View {
    let title: String
    let count: Int?
    let isSelected: Bool
    var isAccent = false
    /// 순위 탭 [전체]의 지구 아이콘.
    var systemImage: String? = nil
    /// 〔1.0.24 · 그룹 사진 B1-5〕 그룹 칩의 16pt 표지(사진 · 첫 글자 네모). 이름 글자가 옆에 보여 표지는 읽지 않는다(계약 §8-3-5 · §8-5-4).
    var badgeName: String? = nil
    var badgeURL: URL? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let badgeName {
                    GroupBadgeIcon(name: badgeName, url: badgeURL, size: 16, outlined: true).accessibilityHidden(true)
                } else if let systemImage {
                    Image(systemName: systemImage).font(.footnote.weight(.semibold))
                }
                Text(title).font(.subheadline.weight(isSelected ? .semibold : .regular)).lineLimit(1)
                if let count {
                    Text("\(count)")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(isSelected ? MobileTheme.onAccentFill.opacity(0.25) : MobileTheme.fill2))
                }
            }
            .foregroundStyle(isSelected ? MobileTheme.onAccentFill : (isAccent ? MobileTheme.accent : MobileTheme.label))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(isSelected ? MobileTheme.accentFill : (isAccent ? MobileTheme.accentTint : MobileTheme.surface)))
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : MobileTheme.separator, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 고른 그룹 카드(그림 ①): 그룹 그림 · 이름(▾ 팝업) · 역할 · 둘째 줄 · 근무 중 줄 · [대화방][초대][순위].
/// 〔1.0.22 · 대표 #d_IfKcSmb5GTMo〕 맨 위 칩 줄을 없애고 **그룹 이름을 누르면 내 그룹 팝업**(맥과 같은 모양 — "밑에 소마 라고 나와있는 부분이
/// 그냥 그룹 선택창이 되게끔"). 팝업: 내 그룹(체크 = 지금) → 구분선 → '+ 그룹'. 그림 · 둘째 줄 · › 는 그대로 그룹 화면으로 간다.
struct GroupNowCard: View {
    let card: GroupCardState
    /// 팝업 줄(`GroupsRules.pickerEntries`).
    var picker: [GroupsRules.GroupPickerEntry] = []
    /// [초대] 단추 — 서버가 초대 코드를 준 사람만(`GroupsRules.showsInvite`).
    var showsInvite = true
    var onSelect: (String) -> Void = { _ in }
    var onAddGroup: () -> Void = {}
    var onOpen: () -> Void = {}
    var onChat: () -> Void = {}
    var onInvite: () -> Void = {}
    var onRanking: () -> Void = {}

    // 〔새 디자인 2단계 · SCREENS §2 그룹 카드〕 면 카드(안쪽 14 — 시안 a.css:136 `.grp`): 머리 44(표지 44 · 이름▾ `type16` 600 · 요약 `type13` `label2` · ›)
    // → (10) 근무 줄(`type13` 500 — 근무 중만 민트) → (14) 3열 보조 단추 md 44(사이 8 · 안쪽 10). 안드로이드 stage2a 와 같은 값.
    // 〔B3 · 동작 바뀜〕 역할 칩 · 홀로 선 › 대신 오른쪽 = 근무 중 얼굴 32 겹침(최대 3 · 나는 끝) + › — 이름(▾) 밖 머리는 모두 그룹 화면.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 이름 줄만 팝업이다(단추 안에 메뉴를 넣지 않는다 — 누르는 자리가 겹친다). 나머지 머리는 그룹 화면으로.
            HStack(spacing: 12) {
                Button(action: onOpen) { GroupBadgeIcon(name: card.name, url: card.photoURL).accessibilityHidden(true) }
                    .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 3) {
                    // 역할(그룹장 · 부그룹장)은 그룹 화면 정보 판에만 — '운영자 관리'는 아래 요약 줄이 말한다.
                    namePicker
                    Button(action: onOpen) {
                        Text(GroupsRules.cardSubtitle(card)).font(MobileTheme.type13).foregroundStyle(MobileTheme.label2).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                }
                // 이름 · 요약이 먼저 자리를 잡고 얼굴 + › 가 남은 폭을 덮는다(요약이 얼굴에 밀려 잘리지 않게).
                .layoutPriority(1)
                // 남은 머리 폭 전부가 그룹 화면 입구(얼굴은 따로 읽지 않는다 — 단추 한 문장 '그룹 화면').
                Button(action: onOpen) {
                    HStack(spacing: 4) {
                        GroupHeadFaces(faces: card.workingFaces)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(MobileTheme.label3)
                            .frame(width: 14)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(GroupsText.groupScreen))
            }
            .frame(minHeight: 44)

            HStack(spacing: 6) {
                Circle().fill(card.workingNames.isEmpty ? MobileTheme.offWorkDot : MobileTheme.workingDot).frame(width: 8, height: 8)
                Text(GroupsRules.workingLine(card)).font(MobileTheme.type13)
                    .foregroundStyle(card.workingNames.isEmpty ? MobileTheme.label2 : MobileTheme.working).lineLimit(1)
            }
            .padding(.top, 10)

            // 칸이 좁으면(작은 폰 — 칸 약 95) 기호를 빼고 글만 — '대화방' + 배지가 잘리지 않게(기호는 꾸밈 · 안드로이드 칸 110 기준과 같은 뜻).
            ViewThatFits(in: .horizontal) {
                buttons(showsIcons: true)
                buttons(showsIcons: false)
            }
            .padding(.top, 14)
        }
        .cardSegmentRow(.single, padding: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14))
    }

    private func buttons(showsIcons: Bool) -> some View {
        HStack(spacing: 8) {
            GroupCardButton(title: GroupsText.chatButton, systemImage: showsIcons ? "bubble.left" : nil, count: card.chatUnread, action: onChat)
            if card.canInvite && showsInvite {
                GroupCardButton(title: GroupsText.inviteButton, systemImage: showsIcons ? "person.badge.plus" : nil, count: card.pendingRequests, action: onInvite)
            }
            GroupCardButton(title: GroupsText.rankingButton, systemImage: showsIcons ? "trophy" : nil, count: 0, action: onRanking)
        }
    }

    /// 그룹 이름 + ▾ — 누르면 내 그룹 팝업(메뉴처럼 아래로). 팝업이 비면(그룹 0개 · 시험 견본) 이름만.
    @ViewBuilder private var namePicker: some View {
        let label = HStack(spacing: 4) {
            Text(card.name).font(MobileTheme.type16Strong).foregroundStyle(MobileTheme.label).lineLimit(1)
            if !picker.isEmpty {
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(MobileTheme.label2)
            }
        }
        if picker.isEmpty {
            label
        } else {
            Menu {
                ForEach(Array(picker.enumerated()), id: \.offset) { _, entry in
                    switch entry {
                    case .group(let id, let name, let isSelected):
                        Button { onSelect(id) } label: {
                            if isSelected { Label(name, systemImage: "checkmark") } else { Text(name) }
                        }
                    case .addGroup:
                        Divider()
                        Button(GroupsText.addGroupChip, systemImage: "plus", action: onAddGroup)
                    }
                }
            } label: {
                label.contentShape(Rectangle())
            }
            .accessibilityLabel(Text(card.name))
            .accessibilityHint(Text(GroupsText.pickerHint))
        }
    }
}

/// 〔B3〕 그룹 카드 머리 오른쪽 근무 중 얼굴 32(사진 우선 — 없으면 착용 캐릭터 · 이니셜) 22 걸음 겹침(시안 a-now `.grp .faces`).
struct GroupHeadFaces: View {
    let faces: [GroupFaceState]
    static let face: CGFloat = 32
    static let step: CGFloat = 22

    var body: some View {
        if !faces.isEmpty {
            ZStack(alignment: .leading) {
                ForEach(Array(faces.enumerated()), id: \.element.id) { index, face in
                    PersonAvatar(name: face.name, colorSeed: face.id, url: face.avatarURL, userID: face.id,
                                 size: Self.face - 4, scalesWithText: false, characterHint: face.character)
                        .padding(2)
                        .background(Circle().fill(MobileTheme.surface))
                        .offset(x: Self.step * CGFloat(index))
                }
            }
            .frame(width: Self.face + Self.step * CGFloat(faces.count - 1), height: Self.face, alignment: .leading)
            .accessibilityHidden(true)
        }
    }
}

/// 그룹 카드 보조 단추(새 디자인 C04 보조 md 44 — `surface` + 결 테 캡슐 · 글 `type15` `label` · 안쪽 10) + 개수 배지(C07 라벤더).
/// 지금 탭 그룹 카드와 그룹 화면 3열 단추가 같이 쓴다.
struct GroupCardButton: View {
    let title: String
    /// nil = 기호 없이 글만(좁은 칸).
    let systemImage: String?
    let count: Int
    /// 읽는 말(nil = 보이는 글 그대로). 그룹 화면 [초대] · [알림] 이 뜻을 덧붙인다(B7).
    var spoken: String? = nil
    let action: () -> Void

    var body: some View {
        let button = Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 15, weight: .medium))
                }
                Text(title).font(MobileTheme.type15).lineLimit(1)
                if count > 0 {
                    Text("\(count)").font(MobileTheme.type11.monospacedDigit()).foregroundStyle(MobileTheme.onBadge)
                        .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Capsule().fill(MobileTheme.badge))
                }
            }
            .foregroundStyle(MobileTheme.label)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background { Capsule().fill(MobileTheme.surface).aingEdge(Capsule()) }
            .contentShape(Capsule())
        }
        .buttonStyle(PressedOpacityStyle())
        if let spoken {
            button.accessibilityElement(children: .ignore).accessibilityLabel(Text(spoken)).accessibilityAddTraits(.isButton)
        } else {
            button
        }
    }
}

/// 그룹은 둥근 네모(사람은 동그라미 — B안 그림 규칙). 이름 첫 글자.
/// 그룹 표지 — 그룹 사진이 있으면 사진(둥근 네모 · 1px 안쪽 선), 없거나 받는 중 · 못 받으면 첫 글자 네모(계약 group-photo-1206 §1).
/// 크기와 모양이 같아 사진이 도착해도 줄이 흔들리지 않는다. ★ 여기에 `@State` 칸을 두지 않는다 — private 저장 칸이 있으면
/// 합성 init 이 private 이 되어 다른 파일에서 못 부른다(받은 그림 상태는 `GroupBadgePhoto` 에 둔다).
/// 읽는 말: 첫 글자 갈래는 숨김. 사진 갈래만 "<이름> 그룹 사진" — 그러나 이름 글자가 곁에 보이는 자리(1.0.23 열한 자리 모두)는
/// **부르는 자리에서** `.accessibilityHidden(true)` 를 붙여 이름이 두 번 읽히지 않게 한다(계약 §8-3-5 · §8-5-4).
struct GroupBadgeIcon: View {
    let name: String
    var url: URL? = nil
    var size: CGFloat = 44
    /// 〔1.0.24 · 계약 §8-3-7〕 첫 글자 네모에도 1px 안쪽 선 — 고른 칩 바탕(같은 accentFill)에 묻히지 않게. 사진 갈래는 늘 긋는다.
    var outlined: Bool = false

    var body: some View {
        if let url {
            GroupBadgePhoto(name: name, url: url, size: size) { letterSquare }
        } else {
            letterSquare
        }
    }

    /// 〔새 디자인 C17 GroupCover〕 라벤더 틴트 + 안쪽 테 `accentLine` + 첫 글자 `accent` 굵게(변의 43%) · 44 이상은 모서리 14(채운 파랑 + 흰 글 버림).
    private var letterSquare: some View {
        let radius = size >= 44 ? MobileTheme.radiusSmall : size * 0.28
        return RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(MobileTheme.accentTint)
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(MobileTheme.accentLine, lineWidth: MobileTheme.hairline))
            .frame(width: size, height: size)
            .overlay(Text(String(name.prefix(1))).font(.system(size: size * 0.43, weight: .bold)).foregroundStyle(MobileTheme.accent))
            .overlay {
                if outlined {
                    RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(Color.black.opacity(0.10), lineWidth: 1)
                }
            }
            .accessibilityHidden(true)
    }
}

/// 그룹 사진 갈래 — `MobileCachedAvatarPhoto` 와 같은 꼴이되 캐시는 `groupPhotos`(216px), 선은 사진에만.
private struct GroupBadgePhoto<Fallback: View>: View {
    let name: String
    let url: URL
    let size: CGFloat
    @ViewBuilder let fallback: () -> Fallback
    /// 받은 그림(주소와 함께 — 같은 줄이 다른 그룹으로 다시 쓰일 때 앞 그림이 남지 않게).
    @State private var loaded: (url: URL, image: CGImage)?

    var body: some View {
        Group {
            if let image = (loaded?.url == url ? loaded?.image : nil) ?? MobileAvatarPhotoCache.groupPhotos.cached(url) {
                let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.black.opacity(0.10), lineWidth: 1))
                    .accessibilityElement()
                    .accessibilityLabel(GroupsText.photoBadgeLabel(name))
                    .accessibilityAddTraits(.isImage)
            } else {
                fallback()
            }
        }
        .task(id: url) {
            guard MobileAvatarPhotoCache.groupPhotos.cached(url) == nil else { return }
            if let image = await MobileAvatarPhotoCache.groupPhotos.load(url) { loaded = (url, image) }
        }
    }
}

/// 그룹이 0개일 때 그룹 카드 자리(보완 (2)): '혼자서도 돼요' · 코드 넣기 · 공개 그룹 찾기 · 새 그룹 만들기 · '근태 관리용이 아니에요'.
struct GroupSoloCard: View {
    var onEnterCode: () -> Void = {}
    /// nil 이면 '공개 그룹 찾기' 단추를 두지 않는다(목록 함수가 없음 — 명세 7-1).
    var onFind: (() -> Void)?
    var onCreate: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(GroupsText.soloTitle).font(.headline).foregroundStyle(MobileTheme.label)
            ForEach(GroupsText.soloLines, id: \.self) { line in
                Label(line, systemImage: "checkmark").font(.footnote).foregroundStyle(MobileTheme.label2)
            }
            VStack(spacing: 8) {
                soloButton(GroupsText.enterCode, systemImage: "number", action: onEnterCode)
                if let onFind { soloButton(GroupsText.findGroup, systemImage: "magnifyingglass", action: onFind) }
                soloButton(GroupsText.createGroup, systemImage: "plus", action: onCreate)
            }
            .padding(.top, 2)
            Text(GroupsText.notAttendance).font(.caption).foregroundStyle(MobileTheme.label3Text)
        }
        .cardSegmentRow(.single, padding: EdgeInsets(top: 14, leading: MobileTheme.cardPadding, bottom: 14, trailing: MobileTheme.cardPadding))
    }

    private func soloButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MobileTheme.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MobileTheme.accentTint))
        }
        .buttonStyle(.plain)
    }
}
#endif
