// 그룹 사진 96px 둥근 네모(그룹 사진 CONTRACT §1·§5). 서버 컴포넌트 — JS 없음.
// 첫 글자 네모를 밑에 깔고 사진을 위에 얹는다 — 받는 중 · 받기 실패에는 첫 글자가 보인다(§1).
// 사진은 <img> 가 아니라 배경 그림으로 얹는다 — WebKit(아이폰 Safari)은 깨진 <img> 에 alt="" 여도 '?' 깨진 그림 표시를
//   첫 글자 위에 그린다(12-06 헤드리스 대조). 배경 그림은 받기에 실패하면 아무것도 그리지 않아 첫 글자만 남는다.
// 리퍼러: 배경 그림 요청은 문서의 리퍼러 정책을 따른다 → 이 페이지는 메타데이터 referrer: "no-referrer"(page.tsx) — 초대 코드가 든 주소를 사진 서버에 보내지 않는다.
// 읽는 말은 세 앱과 같은 "<그룹 이름> 그룹 사진"(§8-2-3)을 표지 상자 하나(role="img")에 단다. 받기 실패 때도 읽는 말은 그대로(§8-5-6).
// 그룹 사진은 Supabase 공개 주소다 — 이 사이트에 CSP 를 더하면 img-src 에 그 출처를 넣어야 한다.
import { firstGrapheme, INVITE_COPY } from "@/lib/group-invite";

export function InvitePhoto({ url, name }: { url: string; name: string | null }) {
  return (
    <div
      className="relative mt-4 size-24 overflow-hidden rounded-[28%] bg-light-violet"
      data-group-photo=""
      role="img"
      aria-label={INVITE_COPY.photoLabel(name)}
    >
      <span
        aria-hidden="true"
        className="absolute inset-0 grid place-items-center text-[40px] font-bold leading-none text-white [font-family:var(--font-sans)]"
      >
        {firstGrapheme(name)}
      </span>
      {/* url 은 groupPhotoUrl 이 꼴(uuid v4 .jpg)과 서버 주소로만 만든다 — 따옴표·괄호가 들어갈 수 없다. */}
      <span
        aria-hidden="true"
        className="absolute inset-0 bg-cover bg-center bg-no-repeat"
        style={{ backgroundImage: `url("${url}")` }}
      />
      <span className="pointer-events-none absolute inset-0 rounded-[inherit] shadow-[inset_0_0_0_1px_rgb(0_0_0/0.1)]" />
    </div>
  );
}
