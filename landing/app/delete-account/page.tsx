// 원본: Sources/CheckMobileKit/Me/MeText.swift @ 1b8260d (계정 삭제 문구 — 885–925)
// 원본: docs/privacy.md (계정 삭제 절 — 지워지는 것 · 같이 처리되는 것, 2026-11-03 대국·집중 개정 #d_x57oDD1VwQ1y)
//
// /delete-account — Play Data safety 가 요구하는 **웹 계정 삭제 경로**(G §2-3 W2-i · E§9.6). 서버 컴포넌트: 정적 안내 + 흐름 섬(client).
// Play 요구(answer/13327111): 앱·개발자 이름을 등록정보 그대로 · 삭제 경로가 눈에 띄게 · 앱으로 되돌려 보내지 않고 이 페이지에서 끝 ·
// 추가 단계가 있으면 밝히고 지원 경로를 둔다 · 남는 데이터와 보관 기간을 밝힌다(기간은 처리방침에).
// 글꼴: 제목(t-h2·t-h4)만 Pretendard 600, 나머지는 시스템 글꼴(t-body·t-small) — /licenses 와 같은 결(docs/v3/brief.md §3).
// 문구 규칙: 랜딩 금지어(판돈·센터·이메일 인증 …)를 쓰지 않는다 — lib/delete-account-page.test.ts 가 이 파일을 읽어 잰다.

import type { Metadata } from "next";
import { LINKS } from "@/data/fixtures";
import { OG_IMAGE, SITE_NAME } from "@/lib/site";
import { STORE_LISTING } from "@/lib/delete-account";
import { Headline } from "@/components/ui/Headline";
import { LicensesNav } from "@/components/site/LicensesNav";
import { SiteFooter } from "@/components/site/SiteFooter";
import { DeleteAccountFlow } from "./DeleteAccountFlow";

const TITLE = "아잉체크: 계정 삭제";
const DESCRIPTION = "아잉체크 계정과 그 계정의 기록을 웹에서 영구히 지워요. 앱이 없어도 본인 확인만 하면 바로 끝나요.";

export const metadata: Metadata = {
  title: TITLE,
  description: DESCRIPTION,
  alternates: { canonical: "/delete-account" },
  // openGraph·twitter 는 얕게 덮어써지므로(Next 메타 병합 규칙) 그림·사이트 이름까지 함께 준다(/licenses 와 같다)
  openGraph: { title: TITLE, description: DESCRIPTION, url: "/delete-account", siteName: SITE_NAME, type: "website", locale: "ko_KR", images: [OG_IMAGE] },
  twitter: { card: "summary_large_image", title: TITLE, description: DESCRIPTION, images: [OG_IMAGE] },
};

/** 지워지는 것 — 서버 delete_my_account 가 지우는 범위(계정 행 + FK cascade). 순서는 사람이 아까워할 것부터(MeText.deleteAccountItems). */
const DELETED = [
  "계정(로그인 자체, 구글·애플 연결 포함)과 프로필(별명·사진·상태메시지)",
  "그룹 소속과 그룹별 설정, 내 주간 목표",
  "근무 기록",
  "메시지와 읽음 위치, 콕 찌르기 기록",
  "할 일",
  "캐릭터와 루비, 상점·뽑기 기록",
  "순위 기록",
  "미니게임 기록과 대국 기록(오목·체스·테트리스·아잉 뒤집기·1:1 길건너·1:1 알까기·1:1 언덕 드라이브·아잉 윷놀이·아잉 줄다리기·아잉 박치기 축구·아잉 큐브·아잉 마작)",
  "미션 진행 기록",
  "AI 토큰 기록과 사용량 리밋 기록",
  "기기 등록(로그인한 기기 목록의 기기 이름·모델·운영체제 판 포함)과 알림 설정",
] as const;

/** 같이 처리되는 것(docs/privacy.md 계정 삭제 절 + delete_my_account 의 대국 정리). */
const ALSO = [
  "진행 중이던 오목·체스·테트리스·아잉 뒤집기·1:1 길건너·1:1 알까기·1:1 언덕 드라이브·아잉 줄다리기·아잉 박치기 축구 대국은 지우기 전에 내가 진 것으로 끝내요. 상대가 걸었던 루비가 사라지지 않게 하려는 거예요.",
  "진행 중이던 아잉 윷놀이 판은 루비를 걸지 않는 게임이라, 내 자리를 비우고 남은 판은 서버가 대신 둬요.",
  "진행 중이던 아잉 마작 판은 내 자리를 자리 비움으로 돌려 남은 세 사람이 끝까지 두고, 내 몫은 1위에게 가요. 시작 전 방에 있었다면 그 방에서 나가고, 내가 만든 방이면 방이 닫혀요.",
  "진행 중이던 아잉 큐브 판은 내가 기권한 것으로 끝내고, 남은 사람끼리 이어 가요. 시작 전 방에 있었다면 그 방에서 나가고, 내가 만든 방이면 방이 닫혀요.",
  "끝난 1:1 대국 기록(아잉 윷놀이 빼고)은 상대와 함께 쓰는 기록이라 같이 지워지고, 상대 전적에서도 그 판이 빠져요.",
  "내가 그룹장인 그룹은 부그룹장이나 다른 사람에게 그룹장이 넘어가요. 나 혼자뿐인 그룹은 함께 지워져요.",
  "차단 기록은 내가 한 것도, 남이 나를 차단한 것도 함께 지워져요.",
] as const;

/**
 * 남는 것 — 숨기지 않고 밝힌다(그룹 개편 12-01 판: 탈퇴한 사람의 메시지는 받은 사람 쪽에 한 달 — 처리방침 계정 삭제 절). 서버 백업은 처리방침과 같이 다루지 않는다(사용자 결정 2026-10-28, 무료 요금제) —
 * lib/delete-account-page.test.ts ②-2 가 두 파일 어디에도 백업 문장이 없는지 잰다.
 */
const KEPT = [
  "다른 사람이 받은 내 메시지와 그룹 대화방 글·사진은 보낸 사람이 '탈퇴한 사용자'로 바뀌어 한 달 동안 남았다가 지워져요. 보낸 지 30일이 지난 것은 그 전에 지워져요.",
  "보낸 제보와 신고는 작성자 없이 내용만 남아요(제보에 이어 쓴 글도 같아요). 버그를 고치고 신고를 처리한 기록이라서예요.",
  "내가 올린 그룹 사진은 그룹 것이라 그룹에 남아요. 올린 사람 표시만 지워지고, 그룹장·부그룹장이 지울 수 있어요.",
  "아잉 큐브는 같은 판 다른 사람의 기록이 남아요. 그 판의 진행 기록도 최대 30일 남지만 내 별명이나 이메일은 없어요.",
  "아잉 마작은 끝난 판의 자리 기록(점수·등수)이 같은 판 다른 사람의 전적과 순위에 쓰여 남지만, 누구였는지는 남지 않아요.",
  "아잉 윷놀이는 끝난 판이 상대의 전적과 순위에 남지만, 내 자리는 비워져 누구였는지는 남지 않아요.",
] as const;

const H2 = "t-h4 text-ink-1";
const LIST = "t-small mt-4 max-w-[44em] list-disc space-y-2 pl-5 text-ink-2 marker:text-ink-3";
const LINK = "underline decoration-white/30 underline-offset-4 hover:text-ink-1 hover:decoration-white/60";

export default function DeleteAccountPage() {
  return (
    <>
      <LicensesNav />
      <main id="main">
        <div className="px-[var(--gutter)] phone:py-18 tab:py-24 desk:py-30">
          <p className="t-small text-ink-3">
            {STORE_LISTING.appName} · 개발자 {STORE_LISTING.developerName}
          </p>
          <Headline level={1} size="h2" lines={[`${STORE_LISTING.appName} 계정 삭제`]} className="mt-3" />
          <p className="t-body mt-5">
            {STORE_LISTING.appName} 계정과 그 계정에 쌓인 기록을 서버에서 영구히 지워요. 앱이 없어도 이 페이지에서 본인 확인만 하면 바로 끝나요.
            지운 계정은 되돌릴 수 없고, 맥·아이폰·안드로이드 앱도 곧 로그아웃돼요.
          </p>

          <section aria-labelledby="deleted-title" className="mt-14">
            <h2 id="deleted-title" className={H2}>
              지워지는 것
            </h2>
            <ul role="list" className={LIST}>
              {DELETED.map((t) => (
                <li key={t}>{t}</li>
              ))}
            </ul>
          </section>

          <section aria-labelledby="also-title" className="mt-12">
            <h2 id="also-title" className={H2}>
              같이 처리되는 것
            </h2>
            <ul role="list" className={LIST}>
              {ALSO.map((t) => (
                <li key={t}>{t}</li>
              ))}
            </ul>
          </section>

          <section aria-labelledby="kept-title" className="mt-12">
            <h2 id="kept-title" className={H2}>
              남는 것
            </h2>
            <ul role="list" className={LIST}>
              {KEPT.map((t) => (
                <li key={t}>{t}</li>
              ))}
            </ul>
            <p className="t-small mt-4 text-ink-2">
              자세한 내용은{" "}
              <a href={LINKS.privacy} target="_blank" rel="noopener noreferrer" className={LINK}>
                개인정보 처리방침
              </a>
              에 있어요.
            </p>
          </section>

          <DeleteAccountFlow />

          <section aria-labelledby="app-title" className="mt-14">
            <h2 id="app-title" className={H2}>
              앱에서 지우기
            </h2>
            <ul role="list" className={LIST}>
              <li>아이폰·안드로이드: 나 → 설정 → 계정 삭제</li>
              <li>맥: 설정 → 차단 · 계정 → 계정 삭제(0.4.4 이하는 설정 → 내 정보)</li>
            </ul>
          </section>

          <section aria-labelledby="help-title" className="mt-12">
            <h2 id="help-title" className={H2}>
              메일함도 쓸 수 없다면
            </h2>
            <p className="t-small mt-4 max-w-[44em] text-ink-2">
              비밀번호도, 가입한 메일함도 쓸 수 없으면 본인인지 확인할 방법이 없어 계정을 지울 수 없어요. 남의 계정이 지워지는 일을 막으려고
              운영자가 대신 지워 주지도 않아요.{" "}
              <a href={LINKS.issues} target="_blank" rel="noopener noreferrer" className={LINK}>
                GitHub Issues
              </a>
              로 문의해 주세요. 공개 게시판이라 이메일 주소는 적지 마세요.
            </p>
          </section>
        </div>
      </main>
      <SiteFooter />
    </>
  );
}
