import AppKit
import CheckCore
import SwiftUI

// 그룹 사진 보기(맥 0.4.3 — 결재 #d_Wdx0CTVbxgkL "지금 나가는 아이폰 1.0.23 · 맥 0.4.3에 보기만 끼우기").
// 인계 `.claude/group-photo-1206/HANDOFF-mac.md` 2-2 · 계약 CONTRACT §1 · §8.
// 그룹 표지는 둥근 네모(변 × 0.28, continuous). 사진이 있으면 꽉 채워 그리고 안쪽 1px 검정 10% 선,
// 없거나 · 받는 중 · 받기 실패 · 경로 꼴이 틀리면 지금의 첫 글자 네모(`GroupRoomBadge`) 그대로 — 크기와 자리는 같다(줄이 흔들리지 않게).
// 캐시는 사람 사진과 같은 `AvatarImageCache.shared`(주소가 열쇠 — 사진을 바꾸면 경로가 새것이라 저절로 새로 받는다). 새 URLSession 을 만들지 않는다.

/// 그룹 표지 — 사진이 있으면 사진 둥근 네모, 없거나 받는 중·실패면 첫 글자 네모(GroupRoomBadge). CONTRACT §1.
struct GroupPhotoBadge: View {
    let name: String
    /// `GroupPhoto.url(path:)` 가 만든 주소(꼴이 틀리면 이미 nil). 렌더 시험은 file URL 을 넣는다.
    let url: URL?
    var size: CGFloat = 28
    /// 표지 옆에 그룹 이름 글자가 화면에 보이면 참 — 줄이 합쳐 읽든 아니든 사진이어도 표지를 늘 숨긴다(CONTRACT §8-3 ⑤ · §8-5 ④ · §8-7-4).
    var decorative: Bool = false

    /// 받은 그림은 **주소와 짝으로** 든다 — 경로가 바뀐 직후 옛 사진이 한 박자 남지 않게.
    @State private var loaded: (url: URL, image: NSImage)?

    private var image: NSImage? {
        guard let url else { return nil }
        if let loaded, loaded.url == url { return loaded.image }
        return AvatarImageCache.shared.synchronousImage(for: url)
    }

    var body: some View {
        let image = self.image
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable().interpolation(.high).scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.10), lineWidth: 1))
            } else {
                GroupRoomBadge(name: name, size: size)
            }
        }
        .frame(width: size, height: size)
        // 표지 읽는 말 — 이름 글자 없이 홀로 선 사진이면 "<이름> 그룹 사진"(0.4.4 설정 칸).
        // 옆에 이름 글자가 보이는 자리(decorative) · 첫 글자 네모(받기 실패 포함)면 숨김(옆 이름 글자 · 줄 말이 읽힌다).
        .accessibilityHidden(decorative || image == nil)
        .accessibilityLabel(GroupPhotoCopy.spokenLabel(name))
        // `.task` 안에서 `.id(...)` 를 바꾸지 않는다(메모 swiftui-task-id-identity-loop — 0.3.69 CPU).
        .task(id: url) {
            guard let url, let image = await AvatarImageCache.shared.image(for: url), !Task.isCancelled else { return }
            loaded = (url, image)
        }
    }
}

/// 그룹 사진 문구(CONTRACT §8-2 ③ 표 — 세 기기 같은 글자). 0.4.3 은 읽는 말 하나, 0.4.4 가 나머지를 더한다.
enum GroupPhotoCopy {
    /// 이름이 빈 줄(이름 가린 남의 리그 줄 — `TeamLeaderboardEntry.name` 이 "" 로 온다)은 "그룹 사진"만.
    static func spokenLabel(_ name: String) -> String { name.isEmpty ? "그룹 사진" : "\(name) 그룹 사진" }
}
