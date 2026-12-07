import AppKit
@testable import CheckCore
import Foundation
import SwiftUI
import Testing
@testable import check

// F16 맥 화면(12-08 대표 #d_xmRAvukTIJBd "오늘 시각은 13:58, 탈퇴한 사람은 '탈' 글자" · 안드로이드 판 14 af53418b 가 먼저).
//   · 그룹 대화방 목록 줄 시각 = CheckCore `ChatListTime`(정답표는 `ChatListTimeCasesTests`).
//   · 탈퇴한 사람 얼굴 = '탈' 이니셜 원 — 1:1 머리 · 받은 말풍선 곁 · 그룹 대화방 보낸 사람. 캐릭터 표에 옛 착용값이 남아 있어도.
// 맥에는 1:1 대화 목록이 따로 없다(v0.2.50 에 왼쪽 목록이 사라졌다) — 1:1 자리는 머리와 말풍선 곁 얼굴이다.

private enum F16 {
    static let gone = "00000000-0000-4000-8000-0000000f1611"
    static let table = AppUserCharacterDirectory(
        knownIDs: AppUserAvatarArt.knownIDs,
        rows: [AppUserCharacterRow(userId: gone, character: "fox")]
    )

    static func stripped(_ file: String) throws -> String {
        try #require(try V0325TooltipTests.strippedSources()[file], "\(file) 를 못 읽었다")
    }
}

@Suite("F16 맥 — 대화 목록 시각 · 탈퇴한 사람 얼굴 자리(소스 계약)")
struct F16ChatListMacSourceTests {
    @Test("그룹 대화방 목록 줄은 공용 대화 목록 시각을 부른다('방금' · 'N분 전' 눈금이 아니다)")
    func roomRowUsesTheSharedListTime() throws {
        let rooms = try F16.stripped("CheckGroupChatRooms.swift")
        #expect(rooms.contains("Text(GroupChatRoomsLayout.timeText(at, now: now))"), "대화방 줄이 공용 시각 함수를 안 부른다")
        #expect(rooms.contains("ChatListTime.text(date: date, now: now)"))
        #expect(!rooms.contains("PokeMessageReceiptStrip.ageText"), "대화방 줄에 콕 찌르기 눈금('방금' · 'N분 전')이 남았다")
    }

    @Test("1:1 머리 · 받은 말풍선 곁 · 그룹 대화방 보낸 사람 — 탈퇴면 얼굴 표 열쇠 · 사진을 비운다")
    func deletedFaceSitesGoThroughTheRule() throws {
        let faces = try V0335AvatarCharacterSourceTests.calls(of: "CheckAvatarView")
        let message = faces.filter { $0.file == "CheckMessageView.swift" }
        #expect(message.count == 2, "\(message.map(\.text))")
        #expect(message.contains {
            $0.text.contains("userID: DeletedPersonFace.lookupUserID(store.selectedMessagePeerID, deleted: deleted)")
                && $0.text.contains("avatarURL: DeletedPersonFace.photoURL(store.selectedMessagePeerAvatarURL, deleted: deleted)")
        }, "1:1 머리 얼굴이 탈퇴 규칙을 안 지난다")
        #expect(message.contains {
            $0.text.contains("userID: DeletedPersonFace.lookupUserID(entry.peerUserID, deleted: entry.peerDeleted == true)")
                && $0.text.contains("avatarURL: DeletedPersonFace.photoURL(entry.peerAvatarURL, deleted: entry.peerDeleted == true)")
        }, "받은 말풍선 곁 얼굴이 탈퇴 규칙을 안 지난다")
        let view = try F16.stripped("CheckMessageView.swift")
        #expect(view.contains("store.messagePeerReadOnlyBlock($0) == .peerDeleted"), "1:1 머리가 상대 탈퇴를 판정하지 않는다")

        let group = faces.filter { $0.file == "CheckGroupChatView.swift" }
        #expect(group.count == 1)
        #expect(group.first.map {
            $0.text.contains("userID: DeletedPersonFace.lookupUserID(message.from?.userId, deleted: deleted)")
                && $0.text.contains("DeletedPersonFace.photoURL(")
                && $0.text.contains("characterHint: deleted ? nil : message.from?.character")
        } == true, "그룹 대화방 보낸 사람 얼굴이 탈퇴 규칙을 안 지난다")
        #expect(try F16.stripped("CheckGroupChatView.swift").contains("let deleted = message.fromDeleted == true"))
    }
}

@MainActor
@Suite("F16 맥 — 탈퇴한 사람 얼굴 그림(표가 옛 착용값을 알아도 '탈' 이니셜 원)")
struct F16DeletedFaceMacRenderTests {
    private typealias R = V0335AvatarCharacterRenderTests

    @Test("탈퇴면 이니셜 원 '탈'(이름 '탈퇴한 사용자' 색) — 기준선: 같은 사람이 탈퇴 전이면 표의 캐릭터(여우)")
    func deletedPeerDrawsTheInitialEvenWhenTheTableRemembers() throws {
        let name = DeletedPersonFace.name
        let deleted = try R.bitmap(
            CheckAvatarView(name: name, userID: DeletedPersonFace.lookupUserID(F16.gone, deleted: true),
                            avatarURL: DeletedPersonFace.photoURL(nil, deleted: true), size: 22)
                .environment(\.appUserCharacters, F16.table)
        )
        let initial = try R.bitmap(InitialAvatar(name: name, size: 22))
        let living = try R.bitmap(
            CheckAvatarView(name: name, userID: DeletedPersonFace.lookupUserID(F16.gone, deleted: false), size: 22)
                .environment(\.appUserCharacters, F16.table)
        )
        #expect(R.meanDifference(deleted, initial) < 3, "탈퇴한 사람이 '탈' 이니셜 원이 아니다")
        #expect(R.meanDifference(deleted, living) > 20, "기준선과 같다 — 시험이 헛돈다")
        #expect(R.share(living, where: R.isOrange) > 0.2, "기준선: 탈퇴 전이면 표의 캐릭터(여우)가 서야 한다")
        #expect(R.share(deleted, where: R.isOrange) < 0.02, "탈퇴한 사람에게 표의 옛 캐릭터가 섰다")
    }
    // 색 씨앗: 맥 이니셜 원은 늘 이름으로 색을 고른다(`CheckTheme.avatarColor(for: name)`) — 이름이 `DeletedPersonFace.name` 이라 세 기기 같은 씨앗이다.
}
