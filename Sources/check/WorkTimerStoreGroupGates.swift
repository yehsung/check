import CheckCore
import Foundation

// 그룹 개편 — 맥 화면 · 근무 쓰기가 읽는 문 한 벌(계약 판 1 §0-2 · §13-2 ◇41·◇42). 판정은 CheckCore `GroupGates` 한 곳이다.
extension WorkTimerStore {
    /// 지금 문. 서버 답(`appBootstrap`)이 먼저고, 실행 직후 첫 답이 오기 전에는 이 사람이 지난번 받은 문(디스크 — 모드 · 화면 문만,
    /// WorkTimerStoreBootstrap 머리말 '첫 답 전')을 읽는다. 둘 다 없으면(옛 서버 · 로그인 전 · 개발 빌드 · 처음 실행) 지금 화면 그대로
    /// (그룹 화면 숨김 · 팀 키 근무 쓰기).
    var groupGates: GroupGates { GroupGates(bootstrap: appBootstrap ?? savedGroupGatesBootstrap) }

    /// 그룹 대화방 말풍선의 꾸밈 폭(0.4.5 — 서버 스위치 `features.chat_group_format`). 켜짐 = 제목 · 굵게 · 링크(1:1 과 같음),
    /// 꺼짐 · 칸 없음 · boolean 아님 = **링크만**(`# ` · `**` 는 친 글자 그대로). ★ **이번 실행이 받은 부트(`appBootstrap`)만** 본다 —
    /// 저장해 둔 부트(`savedGroupGatesBootstrap`)로는 켜지 않는다(계약 §2-2 · 아이폰 1.0.24 · 안드로이드 판 13 과 같은 규칙). 1:1 은 늘 `.full`.
    var groupChatFormat: ChatMarkdownFormat { GroupGates(bootstrap: appBootstrap).groupChatFormat }
}
