// /g/<코드> — 그룹 초대 링크 페이지(구조 개편 DV-14 · 서버 계약 판 1 §9 랜딩 칸).
// 서버 렌더: 요청마다 `team_preview`(anon·읽기만) 를 불러 그룹 이름·인원을 보여 주고, 기기별 행동은 섬(InviteActions)이 정한다.
//   아이폰: 앱이 있으면 링크가 앱으로 바로 열린다(연결 도메인). 이 페이지가 보이면 Safari 스마트 배너('열기')·App Store·코드.
//   안드로이드: '앱에서 열기'(intent — 앱이 없으면 Play 스토어로) · Play 스토어 · 코드.
//   맥·그 밖: 코드 크게 + 복사 · 'Mac용 다운로드' · 폰 앱 두 스토어(짝 노출 원칙 — memo feedback-ios-android-parity-on-landing).
// 사생활: 그룹 이름은 본문에만. 제목·미리보기(OG)·검색에는 싣지 않는다(noindex). 캐시하지 않는다(코드는 바뀌고 만료된다).
// 글꼴: 그룹 이름은 사람이 지은 글자라 웹 글꼴 서브셋에 없을 수 있다 → 시스템 글꼴로 그린다.
// 그룹 사진: 있으면 이름 위 96px 표지(InvitePhoto — 본문에만, 제목·OG 에는 넣지 않는다). Supabase 공개 주소라 CSP 를 더하면 img-src 에 그 출처.
// 이름을 가린 그룹: 서버가 name:null + name_hidden 을 준다 → '이름을 가린 그룹'으로 그린다(실패 화면 아님).

import type { Metadata } from "next";
import { headers } from "next/headers";
import { LINKS } from "@/data/fixtures";
import { APP_LINK_HOST, SITE_NAME } from "@/lib/site";
import { readConfig } from "@/lib/delete-account";
import {
  INVITE_COPY,
  NO_APP_PARAM,
  NO_APP_VALUE,
  fetchGroupPreview,
  iosOpenUrl,
  normalizeInviteCode,
  playStoreInviteUrl,
  showsCode,
  smartBannerAppId,
  type PreviewFetch,
} from "@/lib/group-invite";
import { LicensesNav } from "@/components/site/LicensesNav";
import { SiteFooter } from "@/components/site/SiteFooter";
import { InviteActions } from "./InviteActions";
import { InvitePhoto } from "./InvitePhoto";

export const dynamic = "force-dynamic";

type Params = { params: Promise<{ code: string }>; searchParams: Promise<Record<string, string | string[] | undefined>> };

export async function generateMetadata({ params }: Params): Promise<Metadata> {
  const code = normalizeInviteCode((await params).code);
  const pageUrl = `https://${APP_LINK_HOST}/g/${encodeURIComponent(code)}`; // 앱이 받아 주는 주소(lib/site APP_LINK_HOST)
  const appId = smartBannerAppId(LINKS.appStore);
  return {
    title: INVITE_COPY.title,
    description: INVITE_COPY.description,
    robots: { index: false, follow: false },
    // 초대 코드가 든 이 주소를 사진 서버·스토어 등 바깥에 보내지 않는다(그룹 사진은 배경 그림이라 문서 정책을 따른다).
    referrer: "no-referrer",
    openGraph: { title: INVITE_COPY.title, description: INVITE_COPY.description, siteName: SITE_NAME, type: "website", locale: "ko_KR" },
    // 루트 레이아웃의 스마트 배너(app-id 만)를 덮어써 이 주소를 앱에 넘긴다(앱이 있으면 배너가 '열기').
    ...(appId ? { itunes: { appId, appArgument: pageUrl } } : {}),
  };
}

const CONFIG = readConfig(process.env.NEXT_PUBLIC_SUPABASE_URL, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY);
const serverFetch: PreviewFetch = (url, init) => fetch(url, init);

export default async function GroupInvitePage({ params, searchParams }: Params) {
  const code = normalizeInviteCode((await params).code);
  const result = await fetchGroupPreview(serverFetch, CONFIG, code);
  const siteHost = APP_LINK_HOST; // 안드로이드 intent 도 앱이 받아 주는 주소로
  const showCode = showsCode(result.status);
  // 아이폰: 지금 화면과 다른 도메인으로 열어야 Safari 가 앱에 넘긴다. 앱이 없어 넘어온 화면이면 App Store 가 먼저.
  const iosUrl = iosOpenUrl((await headers()).get("host"), code);
  const noApp = (await searchParams)[NO_APP_PARAM] === NO_APP_VALUE;
  // 쓸 수 있는 코드면 위 메뉴바의 안드로이드 'Play 스토어' 버튼도 초대를 실은 주소로(아래 InviteActions 와 같은 주소).
  const playUrl = showCode ? playStoreInviteUrl(LINKS.androidStore, code) : undefined;

  return (
    <>
      <LicensesNav androidStoreHref={playUrl} />
      <main id="main">
        <div className="px-[var(--gutter)] phone:py-18 tab:py-24 desk:py-30">
          <p className="t-small text-ink-3">{INVITE_COPY.eyebrow}</p>

          {result.status === "ok" ? (
            <>
              {result.group.photoUrl ? <InvitePhoto url={result.group.photoUrl} name={result.group.name} /> : null}
              <h1
                className={`t-h2 mt-3 break-words [font-family:var(--font-sans)] ${result.group.nameHidden ? "text-ink-3" : "text-ink-1"}`}
                data-group-name=""
                {...(result.group.nameHidden ? { "data-name-hidden": "" } : {})}
              >
                {result.group.name ?? INVITE_COPY.hiddenName}
              </h1>
              <p className="t-body mt-4">
                {INVITE_COPY.members(result.group.memberCount)}
                {result.group.weeklyGoalHours ? ` · ${INVITE_COPY.goal(result.group.weeklyGoalHours)}` : ""}
              </p>
              {result.group.needsApproval ? <p className="t-small mt-2 text-ink-2">{INVITE_COPY.approval}</p> : null}
            </>
          ) : (
            <>
              <h1 className="t-h2 mt-3 text-ink-1">{INVITE_COPY.status[result.status].title}</h1>
              <p className="t-body mt-4">{INVITE_COPY.status[result.status].body}</p>
            </>
          )}

          <InviteActions code={code} showCode={showCode} siteHost={siteHost} iosUrl={iosUrl} noApp={noApp} />
        </div>
      </main>
      <SiteFooter />
    </>
  );
}
