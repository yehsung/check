#!/usr/bin/env python3
"""Storage 사진 본체 확인 · 체크섬 — backup-db.sh --download-storage 가 부른다.

  python3 storage-verify.py check <백업 작업 폴더>
      prod-counts.json 의 버킷별 객체 수 · 바이트(덤프 직전 SQL 집계), storage-download.json(내려받기 요약),
      디스크의 storage/<버킷>/ 실물을 대조한다. 모두 같으면 요약 JSON(verified=true)을 stdout 에 찍고 0,
      하나라도 어긋나면 이유를 stderr 에 찍고 1(내려받기 실패 · 개수/바이트 차이 · 남은 .part · 모르는 버킷 폴더).
      어긋날 때도 stdout 에 요약 JSON(verified=false · problems · 디스크 버킷별 숫자)을 찍는다 — backup-db.sh 가 DB 완료본의
      manifest 에 사진 부분 실패로 남긴다.
  python3 storage-verify.py sums <백업 작업 폴더>
      storage/ 아래 파일마다 'sha256  ./storage/<버킷>/<경로>' 한 줄(shasum -a 256 -c 꼴, 경로 정렬)을 stdout 에 찍는다.

출력에는 버킷 이름과 숫자만 나온다. 객체 경로(사용자 id 가 든다)는 sums 출력에만 있고, 그 출력은 백업 폴더의 SHA256SUMS 로만 간다.
"""
import hashlib
import json
import os
import sys


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def disk_totals(storage):
    """{버킷: [개수, 바이트]}, .part 개수. storage/ 가 없으면 빈 값."""
    totals, parts = {}, 0
    if not os.path.isdir(storage):
        return totals, parts
    for bucket in sorted(os.listdir(storage)):
        top = os.path.join(storage, bucket)
        if not os.path.isdir(top):
            totals.setdefault("<파일:%s>" % bucket, [0, 0])[0] += 1
            continue
        t = totals.setdefault(bucket, [0, 0])
        for dirpath, _dirs, files in os.walk(top):
            for name in files:
                if name.endswith(".part"):
                    parts += 1
                    continue
                t[0] += 1
                t[1] += os.path.getsize(os.path.join(dirpath, name))
    return totals, parts


def check(work):
    problems = []
    prod = {b["bucket"]: (int(b.get("objects") or 0), int(b.get("bytes") or 0))
            for b in load(os.path.join(work, "prod-counts.json"))["buckets"]}
    dl_path = os.path.join(work, "storage-download.json")
    if not os.path.exists(dl_path):
        problems.append("storage-download.json 이 없다(내려받기 요약)")
        dl = {"buckets": [], "downloaded": False, "failed": None}
    else:
        dl = load(dl_path)
    if dl.get("downloaded") is not True:
        problems.append("내려받기 요약이 downloaded=true 가 아니다(목록만 셌다)")
    if dl.get("failed") != 0:
        problems.append("내려받기 실패 %s건" % dl.get("failed"))
    listed = {b["bucket"]: (int(b.get("objects") or 0), int(b.get("bytes") or 0)) for b in dl.get("buckets", [])}
    disk, parts = disk_totals(os.path.join(work, "storage"))
    if parts:
        problems.append("다 받지 못한 .part 파일 %d개" % parts)

    for name in sorted(set(prod) | set(listed)):
        p, l = prod.get(name), listed.get(name)
        if p is None:
            problems.append("버킷 %s: 운영 집계(prod-counts.json)에 없는데 내려받기 목록에 있다" % name)
            continue
        if l is None:
            problems.append("버킷 %s: 운영 집계에 있는데 내려받기 목록에 없다(%d개 %d바이트)" % (name, p[0], p[1]))
            continue
        if l != p:
            problems.append("버킷 %s: 내려받기 목록 %d개 %d바이트 ≠ 운영 집계 %d개 %d바이트" % (name, l[0], l[1], p[0], p[1]))
    for name in sorted(set(disk) | set(prod)):
        d = tuple(disk.get(name, (0, 0)))
        if name not in prod:
            problems.append("storage/ 에 운영 집계에 없는 항목 %s(%d개)" % (name, d[0]))
            continue
        if d != prod[name]:
            problems.append("버킷 %s: 디스크 %d개 %d바이트 ≠ 운영 집계 %d개 %d바이트" % (name, d[0], d[1], prod[name][0], prod[name][1]))

    if problems:
        for p in problems:
            print("storage-verify: " + p, file=sys.stderr)
        print(json.dumps({
            "verified": False,
            "problems": problems,
            "disk_buckets": [{"bucket": n, "objects": disk[n][0], "bytes": disk[n][1]} for n in sorted(disk)],
            "disk_parts": parts,
        }, ensure_ascii=False, sort_keys=True))
        return 1
    summary = {
        "verified": True,
        "buckets": [{"bucket": n, "objects": prod[n][0], "bytes": prod[n][1]} for n in sorted(prod)],
        "objects": sum(v[0] for v in prod.values()),
        "bytes": sum(v[1] for v in prod.values()),
    }
    print(json.dumps(summary, ensure_ascii=False, sort_keys=True))
    return 0


def sums(work):
    storage = os.path.join(work, "storage")
    rels = []
    for dirpath, _dirs, files in os.walk(storage):
        for name in files:
            rels.append(os.path.relpath(os.path.join(dirpath, name), work))
    bad = 0
    out = []
    for rel in sorted(rels):
        if "\n" in rel or "\\" in rel:
            bad += 1          # shasum -c 가 그대로 읽지 못하는 이름 — 경로는 찍지 않는다
            continue
        h = hashlib.sha256()
        with open(os.path.join(work, rel), "rb") as f:
            for chunk in iter(lambda: f.read(1 << 16), b""):
                h.update(chunk)
        out.append("%s  ./%s\n" % (h.hexdigest(), rel))
    if bad:
        print("storage-verify: 체크섬 줄로 쓸 수 없는 이름(줄바꿈·역슬래시) %d개" % bad, file=sys.stderr)
        return 1
    sys.stdout.write("".join(out))
    return 0


def main(argv):
    if len(argv) != 3 or argv[1] not in ("check", "sums"):
        print(__doc__, file=sys.stderr)
        return 2
    work = argv[2]
    try:
        return check(work) if argv[1] == "check" else sums(work)
    except (OSError, ValueError, KeyError, TypeError) as e:
        print("storage-verify: 읽지 못했다(%s)" % type(e).__name__, file=sys.stderr)
        if argv[1] == "check":
            print(json.dumps({"verified": False, "problems": ["읽지 못했다(%s)" % type(e).__name__]}, ensure_ascii=False))
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
