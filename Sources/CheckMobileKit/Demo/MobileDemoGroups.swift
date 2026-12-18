#if DEBUG
import CheckCore
import Foundation

/// 그룹 화면 데모(DEBUG 전용 — Release 에서 컴파일되지 않는다). CheckCore 넘김(11-28) 전이라 서버 픽스처 대신 화면 상태를 바로 넣는다.
///
///     simctl launch <기기> com.yehsung.aingcheck -AingCheckDemo YES -AingCheckDemoRoute now -AingCheckDemoGroups two|five|solo
///
/// - two: 소마 15기(운영자 관리, 79명) · 주말 스터디(그룹장, 6명) — 주말 스터디를 고른 모습(그림 ①)
/// - five: 그룹 다섯(칩 대신 펼침 메뉴 — 보완 (6))
/// - solo: 그룹 0개(‘혼자서도 돼요’ 카드 — 보완 (2))
/// two 에서 `-AingCheckDemoRankScope all` 이면 순위 탭이 [전체]로 열린다(그룹 리그 · 전체 순위 카드).
/// 깃발이 없으면 아무것도 하지 않는다(= 숨김, 지금 앱 그대로).
@MainActor
enum MobileDemoGroups {
    static let argument = "-AingCheckDemoGroups"

    static func scene(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// 〔그룹 사진 1.0.23〕 `-AingCheckDemoGroupPhotos YES` 일 때만 그룹 사진 주소(앱 번들 그림의 file 주소 — 데모는 받기가 없다).
    /// 깃발이 없으면 빈 표 = 모든 표지가 첫 글자 네모(지금 앱 그대로 — 옛 캡처 · UI 시험 보호). 독서실 메이트 · 아침 달리기 반은 일부러 사진 없음.
    static func groupPhotos(arguments: [String] = ProcessInfo.processInfo.arguments) -> [String: URL] {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoGroupPhotos"), arguments.indices.contains(index + 1),
              arguments[index + 1].uppercased() == "YES" else { return [:] }
        let art = ["g-soma": "ruby-96", "g-weekend": "rummy-table", "g-dawn": "stage-fox-neutral", "g-algo": "stage-robot-neutral"]
        return art.compactMapValues { MobileArtNames.url($0) }
    }

    /// 〔새 디자인 2단계 · 그룹 화면〕 `-AingCheckDemoGroupCharacters YES` 일 때만 주말 스터디 이번 주 줄에 착용 캐릭터(무대 셋 · 얼굴 그림 캡처용).
    /// 깃발이 없으면 빈 표 = 지금 데모 그대로(얼굴 = 이니셜 · 무대 = 나 하나).
    static func groupCharacters(arguments: [String] = ProcessInfo.processInfo.arguments) -> [String: String] {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoGroupCharacters"), arguments.indices.contains(index + 1),
              arguments[index + 1].uppercased() == "YES" else { return [:] }
        return ["d-dana": "squirrel", "d-minjun": "shiba", "d-harin": "jellyfish", "d-seoyeon": "ghost", "d-doyun": "robot"]
    }

    /// 〔1.0.25 · 그룹 만들 때 사진 필수〕 `-AingCheckDemoPhotoBand prompt|failed|hidden|locked` — 사진 문을 열고(만들기 사진 칸 · 띠가 보인다)
    /// 주말 스터디(내가 그룹장)를 사진 없는 그룹으로 둔 채 띠 갈래를 고른다. 깃발이 없으면 문이 닫힌 지금 데모 그대로(옛 캡처 · UI 시험 보호).
    static func photoBand(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoPhotoBand"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// `-AingCheckDemoCreatePhoto picked|nudge` — 만들기 시트 사진 칸을 고른 뒤 / 사진 없이 [만들기] 누른 꼴로 연다(캡처용 · 이름 '새벽 커피단').
    static func createPhoto(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoCreatePhoto"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    static func apply(to store: GroupsStore, arguments: [String] = ProcessInfo.processInfo.arguments) {
        guard let scene = scene(arguments: arguments) else { return }
        let photos = groupPhotos(arguments: arguments)
        let characters = groupCharacters(arguments: arguments)
        let blocksDemo = gameBlocksDemo(arguments: arguments)
        let publicGroups = Self.publicGroups.map { row in
            var row = row
            row.photoURL = photos[row.id]
            // 〔GGL v2 · 캡처용〕 들기 전 한 줄(새벽 커피단 = 오목 · 체스 · 알고리즘 모각코 = 모두).
            if blocksDemo {
                row.gameBlocksLine = GamesTakedown.preJoinLine(["g-dawn": ["gomoku", "chess"], "g-algo": ["all"]][row.id])
            }
            return row
        }
        store.setVisible(true)
        store.teamChatOpen = true
        // 대화방 사진: 보낸 내 사진은 캐시에서 그린다(데모는 받기가 없어 받은 사진은 자리표).
        store.photoOwner = MobileDemo.userID
        // 공개 그룹 찾기 · 초대 링크 미리보기(명세 7 · 10) — 읽기는 고정 목록, 신고는 받기만 한다.
        store.canReport = true
        // 〔1.0.27 · A15〕 캡처 전용(`-AingCheckDemo1027 appeal`) — 정지된 계정(만들기 막힘 → 제보 화면 맨 위 한 줄 · [이의 신청]).
        if scene1027(arguments: arguments) == "appeal" { store.applyLimits(createAbility: .suspended) }
        // 〔1.0.26〕 그룹 확성기(group 모드) — 깃발이 있을 때만(작성 시트 그룹 칩 · 그룹 설정 '지난 확성기 내리기 ›').
        if groupMegaphoneDemo(arguments: arguments) { store.megaphoneByGroup = true }
        store.readCall = { read in
            switch read {
            case .publicList(let query, _):
                let rows = query.isEmpty ? publicGroups : publicGroups.filter { $0.name.contains(query) }
                return .publicPage(GroupPublicPage(rows: rows))
            case .preview(let code):
                switch code {
                case "DAWN2026": return .preview(.found(publicGroups[0]))
                case "ALGO2026": return .preview(.found(publicGroups[1]))
                case "K7Q2M9XA": return .preview(.found(publicGroups[3]))
                case "OLDCODE1": return .preview(.expired)
                // 사진 깃발일 때만: 소마 깃발이 꺼진 뒤의 초대 미리보기(계약 §8-4 — 비공개 · 사진).
                case "SOMA2026" where !photos.isEmpty:
                    return .preview(.found(GroupPublicRowState(id: "code:SOMA2026", name: "소마 15기", memberCount: 79, weeklyGoalHours: 30,
                                                               isPublic: false, photoURL: photos["g-soma"])))
                default: return .preview(.notFound)
                }
            case .reactionPeople where reactionsScene(arguments: arguments) != nil:
                // 〔1.0.25 · 이모지 반응〕 캡처 전용 — 누른 사람 두 묶음.
                return .reactionPeople([
                    GroupChatReactionPeopleGroup(key: "heart", count: 3, people: [
                        PersonCard(userId: "d-me", displayName: "나", character: "fox"),
                        PersonCard(userId: "d-dana", displayName: "다나", character: "aing_rainbow"),
                        PersonCard(userId: "d-minjun", displayName: "민준", character: "shiba"),
                    ]),
                    GroupChatReactionPeopleGroup(key: "thumbs_up", count: 2, people: [
                        PersonCard(userId: "d-harin", displayName: "하린", character: "aing_cake_strawberry"),
                    ]),
                    GroupChatReactionPeopleGroup(key: "laugh", count: 1, people: [
                        PersonCard(userId: "d-seoyeon", displayName: "서연"),
                    ]),
                ])
            case .chatPage, .chatItems, .reactionPeople:
                return .failed  // 데모 대화방 글은 위 픽스처 그대로 둔다
            }
        }
        switch scene {
        case "solo":
            store.apply(items: [], cards: [])
            // 〔1.0.27 · 20번〕 캡처 전용(`-AingCheckDemo1027 pending1|pending3`) — 든 그룹 없이 가입 승인을 기다린다(하나 · 여럿).
            if let s1027 = scene1027(arguments: arguments), s1027.hasPrefix("pending") {
                let names = ["주말 스터디", "새벽 커피단", "알고리즘 모각코"]
                let count = s1027 == "pending3" ? 3 : 1
                store.applyOutgoing((0..<count).map {
                    GroupOutgoingRequestState(id: "o\($0)", groupID: "g-o\($0)", name: names[$0],
                                              createdAt: MobileClock.demoInstant.addingTimeInterval(Double(-600 * ($0 + 1))))
                })
            }
        case "five":
            let names = ["소마 15기", "주말 스터디", "새벽 커피단", "알고리즘 모각코", "독서실 메이트"]
            let items = names.enumerated().map { GroupChipItem(id: "g\($0.offset)", name: $0.element, memberCount: [79, 6, 12, 31, 8][$0.offset]) }
            store.apply(items: items, cards: items.map { GroupCardState(groupID: $0.id, name: $0.name, memberCount: $0.memberCount ?? 0) })
            store.applyHomes(items.map { GroupHomeState(groupID: $0.id) })
            store.select("g1")
        default:
            let items = [
                GroupChipItem(id: "g-soma", name: "소마 15기", memberCount: 79, chatUnread: 12, chatMuted: true, photoURL: photos["g-soma"]),
                GroupChipItem(id: "g-weekend", name: "주말 스터디", memberCount: 6, chatUnread: 3, pendingRequests: 2, photoURL: photos["g-weekend"]),
            ]
            let cards = [
                GroupCardState(groupID: "g-soma", name: "소마 15기", isPublic: false, adminManaged: true, memberCount: 79,
                               workingNames: ["다나", "하린", "민준"], averageSeconds: 22 * 3600 + 10 * 60, chatUnread: 12,
                               photoURL: photos["g-soma"]),
                {
                    var card = GroupCardState(groupID: "g-weekend", name: "주말 스터디", role: .owner, isPublic: true, memberCount: 6,
                                              workingNames: ["다나", "민준", "나"], averageSeconds: 15 * 3600 + 40 * 60, chatUnread: 3, pendingRequests: 2,
                                              photoURL: photos["g-weekend"])
                    // 〔B3〕 머리 얼굴(위 이름과 같은 사람 — 나는 끝).
                    card.workingFaces = [GroupFaceState(id: "d-dana", name: "다나", character: characters["d-dana"]),
                                         GroupFaceState(id: "d-minjun", name: "민준", character: characters["d-minjun"]),
                                         GroupFaceState(id: MobileDemo.userID, name: "나")]
                    return card
                }(),
            ]
            let band = photoBand(arguments: arguments)
            store.apply(items: items, cards: cards.map { card in
                guard band != nil, card.groupID == "g-weekend" else { return card }
                var card = card
                card.photoURL = nil
                card.photoHidden = band == "hidden" || band == "locked"
                card.photoLocked = band == "locked"
                return card
            })
            if let band {
                store.teamPhotoOpen = true
                if band == "failed" { store.demoHoldCreatePhoto("g-weekend", jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9])) }
            }
            store.select("g-weekend")
            // 대화방(B안 ④⑤) — 데모 시계(2026-09-17 14:05 KST) 기준 시각.
            let base = MobileClock.demoInstant
            func at(_ minutesAgo: Double) -> Date { base.addingTimeInterval(-minutesAgo * 60) }
            store.applyChat(rows: [
                GroupChatRowState(id: "g-soma", name: "소마 15기", memberCount: 79, lastLine: "다나: 금요일 리허설은 3시예요!",
                                  lastAt: at(3), unread: 12, muted: true, photoURL: photos["g-soma"]),
                GroupChatRowState(id: "g-weekend", name: "주말 스터디", memberCount: 6, lastLine: "민준: 사진", lastAt: at(9), unread: 3,
                                  photoURL: photos["g-weekend"]),
            ], messages: [
                // 〔1.0.22〕 보내는 사람 사진(카톡 단체방 모양) · 묶음(같은 사람 이어 말하기 · 같은 분이면 시각은 마지막에만) · 아잉이 이모티콘.
                // 데모는 사진 주소를 싣지 않는다(받기가 없다) — 얼굴은 착용 캐릭터 · 탈퇴한 사람은 이니셜(다른 화면과 같은 기본 그림).
                "g-soma": [
                    GroupChatMessageState(id: 1, isMine: false, senderName: "다나", kind: .text("금요일 리허설은 3시예요!"), sentAt: at(25),
                                          senderID: "d-dana", senderCharacter: "aing_rainbow"),
                    GroupChatMessageState(id: 2, isMine: false, senderName: "다나", kind: .text("3층 큰 방이에요"), sentAt: at(25),
                                          senderID: "d-dana", senderCharacter: "aing_rainbow"),
                    GroupChatMessageState(id: 3, isMine: false, senderName: "민준", kind: .text("넵 확인했어요 🙌"), sentAt: at(24),
                                          senderID: "d-minjun", senderCharacter: "shiba"),
                    GroupChatMessageState(id: 4, isMine: false, senderName: "민준", kind: .text(AingSticker.joy.token), sentAt: at(24),
                                          senderID: "d-minjun", senderCharacter: "shiba"),
                    GroupChatMessageState(id: 5, isMine: false, senderName: "하린", kind: .photo(nil, caption: nil), sentAt: at(20),
                                          senderID: "d-harin", senderCharacter: "aing_cake_strawberry"),
                    GroupChatMessageState(id: 6, isMine: true, senderName: nil, kind: .text("저도 갈게요. 발표 자료는 미리 올려 둘게요"), sentAt: at(13)),
                    GroupChatMessageState(id: 7, isMine: true, senderName: nil, kind: .text("끝나고 같이 저녁 먹어요"), sentAt: at(13)),
                    GroupChatMessageState(id: 8, isMine: false, senderName: nil, kind: .text("안녕하세요! 잘 부탁드려요"), sentAt: at(4)),
                    GroupChatMessageState(id: 9, isMine: false, senderName: "서연", kind: .hiddenByOperator, sentAt: at(3),
                                          senderID: "d-seoyeon"),
                ],
            ])
            // 〔1.0.25 · 이모지 반응〕 캡처 전용(`-AingCheckDemoReactions chips|picker|people`) — 문을 열고 칩을 싣는다.
            if reactionsScene(arguments: arguments) != nil {
                store.chatReactionsOpen = true
                let chips: [Int64: [ChatReactionChip]] = [
                    1: [ChatReactionChip(kind: .thumbsUp, count: 2, mine: false), ChatReactionChip(kind: .heart, count: 3, mine: true),
                        ChatReactionChip(kind: .laugh, count: 1, mine: false)],
                    4: [ChatReactionChip(kind: .laugh, count: 4, mine: false)],
                    7: [ChatReactionChip(kind: .thumbsUp, count: 1, mine: false), ChatReactionChip(kind: .check, count: 2, mine: false)],
                ]
                for (id, value) in chips {
                    if let index = store.roomMessages["g-soma"]?.firstIndex(where: { $0.id == id }) {
                        store.roomMessages["g-soma"]?[index].reactions = value
                    }
                }
            }
            // 〔1.0.27 · 출시 전 실제 화면〕 캡처 전용(`-AingCheckDemo1027 menu-mine|menu-theirs|reply-strip|replies|unsend-confirm|unsend-done`)
            // — 답장 · 지우기 · 반응 문을 열고(운영 스위치와 무관 · 데모 안에서만) 답장 두 줄을 더한다. 11번은 2분 전 내 글(지우기 창 10분 안).
            if let scene = scene1027(arguments: arguments), scene1027Chat.contains(scene) {
                store.chatReplyOpen = true
                store.chatUnsendOpen = true
                store.chatReactionsOpen = true
                let unsent = scene == "unsend-done"
                store.roomMessages["g-soma"]?.append(contentsOf: [
                    GroupChatMessageState(id: 10, isMine: false, senderName: "민준", kind: .text("자료 고마워요! 미리 볼게요"), sentAt: at(2.5),
                                          senderID: "d-minjun", senderCharacter: "shiba",
                                          reply: ChatReplyTo(messageID: "6", userID: MobileDemo.userID, name: "지우", mine: true, kind: .text,
                                                             preview: "저도 갈게요. 발표 자료는 미리 올려 둘게요")),
                    GroupChatMessageState(id: 11, isMine: true, senderName: nil,
                                          kind: .text(unsent ? ChatUnsendRules.placeholder : "네, 3시 전에 도착할게요"), sentAt: at(2),
                                          reply: unsent ? nil : ChatReplyTo(messageID: "1", userID: "d-dana", name: "다나", mine: false, kind: .text,
                                                                            preview: "금요일 리허설은 3시예요!")),
                ])
            }
            // 그룹 화면 · 설정 · 초대 시트(그림 ③⑥) — 주말 스터디는 내가 그룹장(요청 둘), 소마는 운영자 관리(초대 없음).
            store.applyHomes([
                GroupHomeState(groupID: "g-weekend", weeklyGoalHours: 20, joinNeedsApproval: true,
                               invite: GroupInviteState(code: "K7Q2M9XA", link: "https://aing-check.vercel.app/g/K7Q2M9XA",
                                                        expiresAt: base.addingTimeInterval(7 * 86_400), maxUses: 20, usedCount: 3),
                               requests: [
                                   GroupJoinRequestState(id: "r-yuna", userID: "d-yuna", name: "유나", requestedAt: at(5)),
                                   GroupJoinRequestState(id: "r-taeo", userID: "d-taeo", name: "태오", requestedAt: at(42)),
                               ],
                               members: [
                                   GroupMemberState(id: MobileDemo.userID, name: "지우", role: .owner, isMe: true),
                                   GroupMemberState(id: "d-minjun", name: "민준", role: .deputy),
                                   GroupMemberState(id: "d-dana", name: "다나"),
                                   GroupMemberState(id: "d-harin", name: "하린"),
                                   GroupMemberState(id: "d-seoyeon", name: "서연"),
                                   GroupMemberState(id: "d-doyun", name: "도윤"),
                               ]),
                GroupHomeState(groupID: "g-soma", memberLimit: nil, weeklyGoalHours: 30,
                               prefs: GroupMyPrefs(showWork: true, notifyMuted: true),
                               members: [
                                   GroupMemberState(id: "d-dana", name: "다나", center: "서울"),
                                   GroupMemberState(id: "d-harin", name: "하린", center: "부산"),
                                   GroupMemberState(id: MobileDemo.userID, name: "지우", isMe: true, center: "서울"),
                                   // 〔1.0.23 프로필〕 정지된 사람 — 프로필이 '이용 정지' 모양(메시지 단추 없음)으로 선다.
                                   GroupMemberState(id: "d-suspended", name: "보람", isSuspended: true),
                               ]),
            ])
            store.applyOutgoing([GroupOutgoingRequestState(id: "r-out-algo", groupID: "g-algo", name: "알고리즘 모각코", createdAt: at(60 * 20),
                                                           photoURL: photos["g-algo"])])
            // 순위 탭(B안 ⑦) — 그룹 리그 · 주말 스터디/소마 사람별 근무 · AI 토큰 '전체 순위 공개'는 아직 안 켬(카드), 미니게임은 켬.
            func hm(_ h: Int, _ m: Int) -> Int { h * 3600 + m * 60 }
            store.applyRankings(
                league: [0: [
                    GroupLeagueRowState(id: "g-dawn", name: "새벽 커피단", visibleMembers: 12, workingCount: 4, averageSeconds: hm(25, 7),
                                        photoURL: photos["g-dawn"], weeklyGoalHours: 25),
                    GroupLeagueRowState(id: "g-algo", name: "알고리즘 모각코", visibleMembers: 31, workingCount: 9, averageSeconds: hm(18, 25),
                                        photoURL: photos["g-algo"], weeklyGoalHours: 30),
                    GroupLeagueRowState(id: "g-weekend", name: "주말 스터디", visibleMembers: 6, workingCount: 3, averageSeconds: hm(15, 40), isMine: true,
                                        photoURL: photos["g-weekend"], weeklyGoalHours: 20),
                    GroupLeagueRowState(id: "g-library", name: "독서실 메이트", visibleMembers: 8, averageSeconds: hm(11, 30), weeklyGoalHours: 20),
                    GroupLeagueRowState(id: "g-soma", name: "소마 15기", visibleMembers: 64, workingCount: 3, averageSeconds: hm(21, 10),
                                        isMine: true, lock: .privateGroup, photoURL: photos["g-soma"], weeklyGoalHours: 30),
                ]],
                people: [
                    (groupID: "g-weekend", weeksAgo: 0, rows: [
                        GroupPersonRankRowState(id: "d-dana", name: "다나", seconds: hm(26, 5), status: .working(seconds: hm(1, 20)), character: characters["d-dana"]),
                        GroupPersonRankRowState(id: "d-minjun", name: "민준", seconds: hm(22, 40), role: .deputy, status: .working(seconds: hm(0, 35)), character: characters["d-minjun"]),
                        GroupPersonRankRowState(id: MobileDemo.userID, name: "지우", seconds: hm(15, 40), role: .owner, isMe: true,
                                                status: .working(seconds: hm(0, 45))),
                        GroupPersonRankRowState(id: "d-harin", name: "하린", seconds: hm(12, 10), status: .resting, character: characters["d-harin"]),
                        GroupPersonRankRowState(id: "d-seoyeon", name: "서연", seconds: hm(8, 30), status: .focus, character: characters["d-seoyeon"]),
                        GroupPersonRankRowState(id: "d-doyun", name: "도윤", seconds: hm(4, 20), status: .disconnected, character: characters["d-doyun"]),
                    ]),
                    (groupID: "g-soma", weeksAgo: 0, rows: [
                        GroupPersonRankRowState(id: "d-dana", name: "다나", seconds: hm(31, 2), status: .working(seconds: hm(2, 5))),
                        GroupPersonRankRowState(id: "d-harin", name: "하린", seconds: hm(27, 48), status: .working(seconds: hm(0, 50))),
                        GroupPersonRankRowState(id: MobileDemo.userID, name: "지우", seconds: hm(15, 40), isMe: true),
                    ]),
                ]
            )
            // 〔1.0.23 · 사람 프로필〕 두 그룹 현황(team_status_board 꼴 JSON → 디코드 — `GroupBoard` 는 CheckCore 밖에서 만들 수 없다).
            // 프로필만 읽는다(그룹 화면 멤버 목록 · 순위는 위 상태 그대로). 다나 · 하린은 두 보드에 다 들어 '같이 있는 그룹' 칩이 둘이다.
            for (groupID, json) in [("g-weekend", Self.weekendBoard), ("g-soma", Self.somaBoard)] {
                if let board = Self.decodeBoard(json) { store.applyBoard(groupID, board, at: MobileClock.demoInstant) }
            }
            // 〔GGL v2 · 캡처용〕 '막은 게임' 칸 — 주말 스터디(내가 그룹장 = 고르기 카드 · 오목 · 체스) · 소마(운영자 관리 = 읽기만 · 모두 막기).
            if blocksDemo {
                store.gameBlocksOpen = true
                store.demoSetGameBlocks("g-weekend", keys: ["gomoku", "chess"])
                store.demoSetGameBlocks("g-soma", keys: [GameBlockKey.all])
            }
            // 순위 공개 스위치: 미니게임만 '전체 순위 공개'를 켜 둔 사람(순위 탭 [전체] × 토큰은 '켜면 보여요' 카드).
            store.globalRankOpen = true
            store.applyRankSwitches(RankVisibility(token: RankSwitchPair(group: true, global: false),
                                                   minigame: RankSwitchPair(group: true, global: true),
                                                   duel: RankSwitchPair(group: true, global: false)))
            // `-AingCheckDemoConsent ask|under14` — 나이 · 약관 한 번 확인 화면(캡처용). [확인]은 데모라 늘 성공.
            if let index = arguments.firstIndex(of: "-AingCheckDemoConsent"), arguments.indices.contains(index + 1) {
                store.consentConfirmCall = { _ in true }
                store.applyConsent(mode: .group, ageConfirmed: false, myTerms: nil, currentTerms: "2026-12-01")
                if arguments[index + 1].lowercased() == "under14" { store.chooseUnder14() }
            }
            // `-AingCheckDemoRankScope all` — 순위 탭을 [전체]로 연다(캡처용). 없으면 고른 그룹(처음 값).
            if let index = arguments.firstIndex(of: "-AingCheckDemoRankScope"), arguments.indices.contains(index + 1),
               arguments[index + 1].lowercased() == "all" {
                store.selectRankingAll()
            } else {
                store.selectRankingGroup("g-weekend")
            }
        }
    }

    private static func decodeBoard(_ json: String) -> GroupBoard? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(GroupBoard.self, from: Data(json.utf8))
    }

    /// 주말 스터디 현황(데모 시계 2026-09-17 14:05 KST = 05:05Z). 순위 데모 줄과 상태를 맞췄다 — 다나 근무 중(상태 메시지) · 민준 부그룹장 근무 중 ·
    /// 하린 쉬는 중 · 서연 집중 · 도윤 끊김. 지금 탭 명단(now 픽스처 UUID — 민트 · 라임 · 보리 · 자두)도 함께 싣는다(지금 탭 입구의 프로필이
    /// '같은 그룹 아님'으로 떨어지지 않게). 자두는 근무 숨김(`visible: false`).
    static let weekendBoard = """
    {"status":"ok","team":{"team_id":"g-weekend","name":"주말 스터디","weekly_goal_hours":20,"member_count":6,"my_role":"owner"},
     "now":"2026-09-17T05:05:00Z",
     "members":[
      {"user_id":"\(MobileDemo.userID)","display_name":"지우","role":"owner","status_message":"이번 주는 20시간 채우기",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:20:00Z","today_seconds":9900,"week_seconds":56400}},
      {"user_id":"d-dana","display_name":"다나","role":"member","character":"aing_rainbow","status_message":"오늘은 디자인 마감 🔥",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20400,"week_seconds":93900}},
      {"user_id":"d-minjun","display_name":"민준","role":"deputy","character":"shiba",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:30:00Z","today_seconds":12600,"week_seconds":81600}},
      {"user_id":"d-harin","display_name":"하린","role":"member","character":"aing_cake_strawberry","status_message":"점심 먹고 올게요",
       "work":{"visible":true,"is_working":false,"today_seconds":7200,"week_seconds":43800}},
      {"user_id":"d-seoyeon","display_name":"서연","role":"member","focus_mode":true,
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:50:00Z","today_seconds":5400,"week_seconds":30600}},
      {"user_id":"d-doyun","display_name":"도윤","role":"member",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:00:00Z","stale":true,"today_seconds":7200,"week_seconds":15600}},
      {"user_id":"d0000000-0000-4000-8000-000000000102","display_name":"민트","role":"member",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T00:55:00Z","today_seconds":15000,"week_seconds":61200}},
      {"user_id":"d0000000-0000-4000-8000-000000000103","display_name":"라임","role":"member",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:30:00Z","today_seconds":5700,"week_seconds":37800}},
      {"user_id":"d0000000-0000-4000-8000-000000000104","display_name":"보리","role":"member",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T02:00:00Z","stale":true,"today_seconds":10320,"week_seconds":40200}},
      {"user_id":"d0000000-0000-4000-8000-000000000105","display_name":"자두","role":"member","work":{"visible":false}}]}
    """

    /// 소마 15기 현황 — 다나(서울 센터) · 하린(부산)은 주말 스터디와 같은 근무 칸(근무는 사람마다 하나다) · 정지된 보람.
    static let somaBoard = """
    {"status":"ok","team":{"team_id":"g-soma","name":"소마 15기","weekly_goal_hours":30,"member_count":79,"my_role":"member"},
     "now":"2026-09-17T05:05:00Z",
     "members":[
      {"user_id":"d-dana","display_name":"다나","role":"member","center":"seoul","character":"aing_rainbow","status_message":"오늘은 디자인 마감 🔥",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T03:45:00Z","today_seconds":20400,"week_seconds":93900}},
      {"user_id":"d-harin","display_name":"하린","role":"member","center":"busan","character":"aing_cake_strawberry","status_message":"점심 먹고 올게요",
       "work":{"visible":true,"is_working":false,"today_seconds":7200,"week_seconds":43800}},
      {"user_id":"\(MobileDemo.userID)","display_name":"지우","role":"member","center":"seoul",
       "work":{"visible":true,"is_working":true,"working_since":"2026-09-17T04:20:00Z","today_seconds":9900,"week_seconds":56400}},
      {"user_id":"d-suspended","display_name":"보람","role":"member","suspended":true,"work":{"visible":false}}]}
    """

    /// 공개 그룹 목록(데모). 주말 스터디는 내가 든 그룹이라 '내 그룹' 칩, 모각코는 보낸 요청이 있어 '승인 기다리는 중'.
    static let publicGroups = [
        GroupPublicRowState(id: "g-dawn", name: "새벽 커피단", memberCount: 12, weeklyGoalHours: 25),
        GroupPublicRowState(id: "g-algo", name: "알고리즘 모각코", memberCount: 31, weeklyGoalHours: 30, needsApproval: true),
        GroupPublicRowState(id: "g-library", name: "독서실 메이트", memberCount: 8, weeklyGoalHours: 20),
        GroupPublicRowState(id: "g-weekend", name: "주말 스터디", memberCount: 6, weeklyGoalHours: 20, needsApproval: true),
        GroupPublicRowState(id: "g-run", name: "아침 달리기 반", memberCount: 15, weeklyGoalHours: 10),
    ]

    /// `-AingCheckDemoGroupSheet create|mygroups` — 지금 탭이 뜨자마자 그 시트를 연다(캡처용).
    static func openSheet(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard isDemo, let index = arguments.firstIndex(of: "-AingCheckDemoGroupSheet"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// `-AingCheckDemoGroupPerson <사용자 id>` — 그룹 화면이 서면 그 사람의 프로필을 연다(캡처용 · 순위 줄에 없으면 멤버 줄로).
    static func openPerson(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoGroupPerson"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// `-AingCheckDemoProfileStep report|reportandblock|block` — 데모 프로필이 뜬 뒤 그 걸음(신고 · 신고하고 차단 · 차단 확인)을 바로 연다
    /// (캡처용 · 작은 화면에서 단추가 화면 안에 서는지 시뮬레이터로 보려고 — 12-06 화면 시험 러너가 디버거 권한에 막혔을 때 쓰는 길).
    static func profileStep(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard arguments.contains("-AingCheckDemo"), let index = arguments.firstIndex(of: "-AingCheckDemoProfileStep"),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// `-AingCheckDemoReportReason other` — 데모 신고 시트가 뜨면 그 사유를 골라 둔다(캡처용 · '기타' 입력칸까지 보려고).
    static func reportReason(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard arguments.contains("-AingCheckDemo"), let index = arguments.firstIndex(of: "-AingCheckDemoReportReason"),
              arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// `-AingCheckDemoQuietBanner YES` — 데모 확성기 배너를 미룬다(캡처용 — 배너는 저절로 닫히지 않는다).
    static func quietBanner(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoQuietBanner"), arguments.indices.contains(index + 1) else { return false }
        return arguments[index + 1].uppercased() == "YES"
    }

    /// `-AingCheckDemoGroupPush settings|members|transferleave|find|megaphones` — 그룹 라우트(`team/<그룹>`)로 연 그룹 화면 위에 설정 · 멤버 화면을 더 쌓는다(캡처용).
    static func extraDestinations(isDemo: Bool, groupID: String, arguments: [String] = ProcessInfo.processInfo.arguments) -> [GroupDestination] {
        guard isDemo, let index = arguments.firstIndex(of: "-AingCheckDemoGroupPush"), arguments.indices.contains(index + 1) else { return [] }
        switch arguments[index + 1].lowercased() {
        case "settings": return [.settings(groupID: groupID)]
        case "members": return [.settings(groupID: groupID), .members(groupID: groupID)]
        // 〔1.0.25〕 나가기 확인의 [그룹장 넘기기]로 온 고르기 화면(넘기고 나가기).
        case "transferleave": return [.settings(groupID: groupID), .members(groupID: groupID, picksNewOwner: true, leavesAfter: true)]
        case "find": return [.find]
        // 〔1.0.26〕 그룹 설정 '지난 확성기 내리기 ›'로 연 페이지(작성 시트의 문을 빼며 지난 확성기 페이지에 닿는 길은 이것 하나 — 그룹장 · 부그룹장).
        case "megaphones": return [.settings(groupID: groupID), .megaphoneFeed(groupID: groupID)]
        default: return []
        }
    }

    /// `-AingCheckDemoGroupChat <그룹 id>` — 메시지 탭이 뜨자마자 그 대화방을 연다(캡처용).
    static func openRoom(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard isDemo, let index = arguments.firstIndex(of: "-AingCheckDemoGroupChat"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// `-AingCheckDemoGroupMegaphone YES` — 〔1.0.26 캡처용〕 확성기를 group 모드로 켠다(작성 시트 그룹 칩 · 그룹 설정 '지난 확성기 내리기 ›' 줄 ·
    /// `-AingCheckDemoGroupPush megaphones` 로 연 지난 확성기 페이지의 [그룹에서 내리기]). 깃발이 없으면 지금 데모 그대로(옛 캡처 · UI 시험 보호).
    static func groupMegaphoneDemo(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoGroupMegaphone"), arguments.indices.contains(index + 1) else { return false }
        return arguments[index + 1].uppercased() == "YES"
    }

    /// `-AingCheckDemoGameBlocks YES` — 〔1.0.25 · GGL v2 캡처용〕 그룹 '막은 게임' 칸과 공개 그룹 들기 전 한 줄을 켠다(스위치 켜짐 모습).
    /// 깃발이 없으면 지금 데모 그대로(스위치 꺼짐 = 칸 · 줄 없음 — 옛 캡처 · UI 시험 보호).
    static func gameBlocksDemo(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoGameBlocks"), arguments.indices.contains(index + 1) else { return false }
        return arguments[index + 1].uppercased() == "YES"
    }

    /// `-AingCheckDemoReactions chips|picker|people` — 〔1.0.25 · 이모지 반응〕 대화방(그룹 g-soma · 1:1 한결)에 칩을 싣고 문을 연다.
    /// picker = 내 마지막 말에 고르개를 띄운다 · people = 그룹 첫 글 하트 칩의 누른 사람 시트(캡처용).
    static func reactionsScene(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: "-AingCheckDemoReactions"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// `-AingCheckDemo1027 <장면>` — 〔1.0.27〕 출시 전 두 모드 실제 화면 캡처(장면 목록 .claude/mobile-dev-1217/SCENES-1027-1218.md).
    static func scene1027(arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard let index = arguments.firstIndex(of: "-AingCheckDemo1027"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1].lowercased()
    }

    /// 대화방(g-soma)을 쓰는 1.0.27 장면.
    static let scene1027Chat: Set<String> = ["menu-mine", "menu-theirs", "reply-strip", "replies", "unsend-confirm", "unsend-done"]

    /// `-AingCheckDemoGroupChatDraft <글>` — 연 대화방 입력칸에 그 글을 넣고 커서를 끝에 둔다('@' 면 고르기 상자가 선다 — 캡처용).
    static func roomDraft(isDemo: Bool, arguments: [String] = ProcessInfo.processInfo.arguments) -> String? {
        guard isDemo, let index = arguments.firstIndex(of: "-AingCheckDemoGroupChatDraft"), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
}
#endif
