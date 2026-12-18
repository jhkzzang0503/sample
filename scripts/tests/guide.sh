# 시험 묶음 guide — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh guide 로
# shellcheck shell=bash
# 묶음순서: 110
# 설명: guide-check.sh — 지침 · 안내문에 적힌 없는 명령 · 옵션 · 깨진 가리키기 · 지침에 언급 없음 · 크기 전 → 후 (임시 레포의 가짜 지침 · 스크립트 · #379)
# ============================================================ guide — guide-check.sh (#379)
t_guide() {
  echo "[guide] 지침 점검 — 오류 후보 · 깨진 가리키기 · 언급 없음 · 크기 전 → 후"
  local r="$W/guide" g="$HERE/guide-check.sh"
  mkdir -p "$r/docs/guide" "$r/scripts"; git init -q "$r"; git -C "$r" config core.autocrlf false
  cat > "$r/scripts/lib.sh" <<'X'
while [ $# -gt 0 ]; do case "$1" in --shared) shift ;; esac; done
X
  cat > "$r/scripts/a.sh" <<'X'
#!/usr/bin/env bash
CMD="$1"
case "$CMD" in go|stop|lost) ;; *) exit 2 ;; esac
. "$HERE/lib.sh"
while [ $# -gt 0 ]; do
  case "$1" in
    --good) shift ;;
    --need) NEED="$2"; shift 2 ;;
    --idle) shift ;;
    --gone) die "--gone 은 없앤 옵션" ;;
  esac
done
[ -n "$NEED" ] || die "--need 가 필요합니다"
echo "다음: bash scripts/a.sh stop $N --msgbad"
X
  printf '# 규칙\n\n지침 3.1 을 따른다.\n' > "$r/AGENTS.md"
  cat > "$r/docs/guide/x.md" <<'X'
### 3.1 시작

1. `bash scripts/a.sh go <번호> --good <…> [--shared]`
2. 자세한 것은 3.1-1 · `docs/guide/x.md`
X
  git -C "$r" add -A; git -C "$r" commit -qm "기준"; git -C "$r" tag base
  cat >> "$r/docs/guide/x.md" <<'X'
3. `a.sh go --nope` · `a.sh fly 3` · `a.sh go --gone` · `nofile.sh` · 낱개 `--alone` · 3.1-9 · 3.77 · `docs/none.md`
4. `a.sh --gone` 은 없다 · 버전 3.12.1 · 3.5KB
X
  run() { ( cd "$r" && bash "$g" "$@" ); }
  # 지침에 적혔지만 스크립트에 없는 것 → 오류 후보
  check "없는 옵션 → 오류 후보"                0 "docs/guide/x.md:5  a.sh 에 없는 옵션 --nope" "" -- run cmd
  local o="$OUT" w
  for w in "없는 하위 명령 fly" "없앤 옵션 --gone" "없는 스크립트 nofile.sh" "어느 스크립트에도 없는 옵션 --alone" "a.sh 에 없는 옵션 --msgbad"; do
    if grep -qF -- "$w" <<< "$o"; then ok "오류 후보 — $w"; else bad "오류 후보 — $w 없음" "$o"; fi; done
  if grep -qE -- '옵션 --(good|shared)|명령 (go|stop)|x\.md:6 ' <<< "$o"; then bad "있는 명령 · source 한 파일의 옵션 · 「없다」고 적은 것은 안 나옴" "$o"; else ok "있는 명령 · source 한 파일의 옵션 · 「없다」고 적은 것은 안 나옴"; fi
  # 가리키기
  check "없는 절 · 번호 · 파일 → 깨진 가리키기"  0 "x.md:5  3.1-9" "x.md:4 " -- run refs
  o="$OUT"
  if grep -qF "x.md:5  3.77" <<< "$o" && grep -qF "x.md:5  docs/none.md" <<< "$o" && ! grep -qE 'x\.md:6|AGENTS.md:' <<< "$o"; then ok "없는 절 · 파일만 나오고 버전 · 크기 숫자는 안 나옴"; else bad "없는 절 · 파일만 나오고 버전 · 크기 숫자는 안 나옴" "$o"; fi
  # 언급 없음
  check "아무도 안 쓰는 옵션 → 언급 없음"        0 "a.sh:9  --idle" "--good" -- run unused
  o="$OUT"
  if grep -qF "  lost" <<< "$o" && ! grep -qE -- '--need|  go$' <<< "$o"; then ok "안 쓰는 하위 명령은 나오고 쓰는 명령 · 스크립트가 요구하는 옵션은 안 나옴"; else bad "안 쓰는 하위 명령은 나오고 쓰는 명령 · 스크립트가 요구하는 옵션은 안 나옴" "$o"; fi
  # 시험 묶음 이름은 scripts/tests/ 의 파일에서 (#470)
  mkdir -p "$r/scripts/tests"; : > "$r/scripts/tests/common.sh"; : > "$r/scripts/tests/newone.sh"; echo 'true' > "$r/scripts/test-scripts.sh"
  printf '`test-scripts.sh newone` · `test-scripts.sh wrongone`\n' > "$r/docs/guide/y.md"
  check "없는 묶음 이름 → 오류 후보 · 있는 묶음은 안 나옴"  0 "test-scripts.sh 에 없는 하위 명령 wrongone" "명령 newone" -- run cmd
  rm -rf "$r/scripts/tests" "$r/scripts/test-scripts.sh" "$r/docs/guide/y.md"
  # 크기 전 → 후 — 글자 기준 400자(한글 300자 = 900바이트는 넘지 않음)
  { printf '가%.0s' $(seq 300); echo; printf '가%.0s' $(seq 401); echo; } >> "$r/AGENTS.md"
  git -C "$r" add -A; git -C "$r" commit -qm "뒤"
  check "--diff — 400자는 글자로 셈"             0 "400자 초과 0 → 1줄" "" -- run --diff base --ref HEAD
  check "--diff — 후보가 있어도 종료 0 · 건수"    0 "오류 후보 6건 · 깨진 가리키기 3건" "" -- run --diff base
  check "없는 커밋 → 종료 2"                    2 "커밋을 찾을 수 없습니다" "" -- run --diff nope
}

# 핵심 규칙 (#678) — guide-check.sh core · --diff 의 핵심 규칙 · 지침 변경 줄 (임시 레포의 가짜 지침 · 목록)
t_core() {
  echo "[guide] 핵심 규칙 목록 — 문구 · 읽는 파일 · 목록 변경 · PR 본문 줄"
  local r="$W/core" g="$HERE/guide-check.sh" o
  mkdir -p "$r/docs/guide" "$r/scripts"; git init -q "$r"; git -C "$r" config core.autocrlf false
  printf '# 규칙\n\n**이슈 세션은 묻는다** 가 핵심이다.\n둘째 줄\n' > "$r/AGENTS.md"
  printf '# 공통\n\n지시받은 단계까지만 한다.\n' > "$r/docs/ai-work-guide.md"
  printf '# 이슈\n\n보고를 쓴다.\n' > "$r/docs/guide/issue-session.md"
  printf '# 참고\n\n(비어 있음)\n' > "$r/docs/pm-guide.md"
  cat > "$r/scripts/core-rules.list" <<'X'
# 목록
C01 :: 이슈 세션은 묻는다 :: AGENTS.md :: 이슈 세션은 묻는다 :: issue
C02 :: 단계까지만 :: docs/ai-work-guide.md :: 지시받은 단계까지만 :: all
C03 :: 원래 세션 보고 :: docs/guide/issue-session.md :: 보고를 쓴다 :: issue
X
  git -C "$r" add -A; git -C "$r" commit -qm "기준"; git -C "$r" tag base
  run() { ( cd "$r" && bash "$g" "$@" ); }
  check "core — (정상) 문구가 모두 있고 읽는 파일이면 종료 0 · 숫자" 0 "핵심 규칙: 3개 중 없음 0 · 읽는 파일 밖 0 · 목록 변경 0 (기준 prod " "" -- run core --against base
  # 규칙 문구 하나를 지운 브랜치
  git -C "$r" checkout -q -b del base; printf '# 규칙\n\n둘째 줄\n' > "$r/AGENTS.md"; git -C "$r" commit -qam "지움"
  check "core — 규칙 문구를 지우면 종료 1 · 그 번호 출력" 1 "C01  이슈 세션은 묻는다 — AGENTS.md 에 문구 「이슈 세션은 묻는다」 없음" "" -- run core --against base
  check "core — 요약 줄이 없음 1 로" 1 "핵심 규칙: 3개 중 없음 1 · 읽는 파일 밖 0 · 목록 변경 0" "" -- run core --against base
  check "core — 같은 브랜치에서도 다른 점검은 종료 0 (막지 않음)" 0 "" "" -- run
  o="$(run --diff base --ref del)"
  grep -qF "핵심 규칙: 3개 중 없음 1 · 읽는 파일 밖 0 · 목록 변경 0" <<< "$o" && ok "--diff — 본문 줄에 기계가 센 없음 1" || bad "--diff 의 핵심 규칙 줄 이상" "$o"
  grep -qF "지침 변경: 지운 줄 1 · 더한 줄 0 · 파일 1 (AGENTS.md 1)" <<< "$o" && ok "--diff — 지침 변경 줄은 git 이 센 지운 줄 1 · 파일 1" || bad "--diff 의 지침 변경 줄 이상" "$o"
  # 규칙을 그 세션이 항상 읽지 않는 파일로 옮기고 목록도 맞춤 (목록을 안 맞추면 「없음」)
  git -C "$r" checkout -q -b move base
  printf '# 공통\n' > "$r/docs/ai-work-guide.md"; printf '# 참고\n\n지시받은 단계까지만 한다.\n' > "$r/docs/pm-guide.md"
  git -C "$r" commit -qam "옮김"
  check "core — 목록을 안 맞추고 옮기면 없음으로 실패" 1 "C02  단계까지만 — docs/ai-work-guide.md 에 문구 「지시받은 단계까지만」 없음" "" -- run core --against base
  sed -i 's#docs/ai-work-guide.md :: 지시받은#docs/pm-guide.md :: 지시받은#' "$r/scripts/core-rules.list"; git -C "$r" commit -qam "목록도"
  check "core — 항상 읽지 않는 파일로 옮기면 종료 1 · 읽는 파일 밖 · 두 세션" 1 "C02  단계까지만 — docs/pm-guide.md 은 이슈 세션 · 원래 세션 가 항상 읽는 파일이 아님" "" -- run core --against base
  check "core — 그때 목록 변경 2 (바뀐 줄이 보임)" 1 "목록 변경 2" "" -- run core --against base
  # 세션이 다르면 읽는 파일도 다르다 — issue 규칙이 origin 전용 파일에 있으면 실패
  git -C "$r" checkout -q -b sess base
  sed -i 's#^C03 :: 원래 세션 보고 :: docs/guide/issue-session.md#C03 :: 원래 세션 보고 :: docs/guide/origin-session.md#' "$r/scripts/core-rules.list"
  printf '# 원래\n\n보고를 쓴다.\n' > "$r/docs/guide/origin-session.md"; git -C "$r" add -A; git -C "$r" commit -qm "원래 세션 파일"
  check "core — 이슈 세션 규칙이 원래 세션 파일에 있으면 읽는 파일 밖" 1 "C03  원래 세션 보고 — docs/guide/origin-session.md 은 이슈 세션 가 항상 읽는 파일이 아님" "" -- run core --against base
  # 목록과 지침을 함께 고침 — 통과 · 바뀐 목록 줄
  git -C "$r" checkout -q -b both base
  printf '# 규칙\n\n**이슈 세션은 반드시 묻는다** 가 핵심이다.\n둘째 줄\n' > "$r/AGENTS.md"
  sed -i 's/이슈 세션은 묻는다 :: issue/이슈 세션은 반드시 묻는다 :: issue/; s/:: AGENTS.md :: 이슈 세션은 묻는다/:: AGENTS.md :: 이슈 세션은 반드시 묻는다/' "$r/scripts/core-rules.list"; git -C "$r" commit -qam "함께"
  check "core — 목록과 지침을 함께 고치면 종료 0 · 목록 변경 2 · 바뀐 줄 출력" 0 "목록 변경 2" "없음 1" -- run core --against base
  grep -qF "+ C01 :: 이슈 세션은 묻는다 :: AGENTS.md :: 이슈 세션은 반드시 묻는다 :: issue" <<< "$OUT" && grep -qF -- "- C01 :: 이슈 세션은 묻는다 :: AGENTS.md :: 이슈 세션은 묻는다 :: issue" <<< "$OUT" && ok "바뀐 목록 줄이 지운 것 · 더한 것으로 보임" || bad "바뀐 목록 줄 출력 이상" "$OUT"
  # 목록 파일을 지움 — 분기점에 있던 것이 없어짐 · 옛 브랜치(분기점에 목록 없음)는 기준의 목록으로
  git -C "$r" checkout -q -b gone base; git -C "$r" rm -q scripts/core-rules.list; git -C "$r" commit -qm "목록 지움"
  check "core — 목록 파일을 지우면 종료 1 (기준에는 있음)" 1 "핵심 규칙: 목록 파일 없음 (scripts/core-rules.list) · 기준에는 있음" "" -- run core --against base
  git -C "$r" checkout -q -b pre base; git -C "$r" rm -q scripts/core-rules.list; git -C "$r" commit -qm "목록이 아직 없던 때"
  git -C "$r" checkout -q -b newb pre; git -C "$r" checkout base -- scripts/core-rules.list; git -C "$r" commit -qm "목록을 들임"
  git -C "$r" checkout -q -b old pre; echo y >> "$r/docs/pm-guide.md"; git -C "$r" commit -qam "옛 브랜치 — 분기점에 목록 없음"
  check "core — (경계) 분기점에도 목록이 없던 옛 브랜치는 기준의 목록으로 점검" 0 "핵심 규칙: 3개 중 없음 0 · 읽는 파일 밖 0 · 목록 변경 0" "" -- run core --ref old --against newb
  # 기준에 목록이 없던 때(이 점검을 처음 넣는 PR) — 전부 더한 줄
  git -C "$r" checkout -q -b nolist base; git -C "$r" rm -q scripts/core-rules.list; git -C "$r" commit -qm "목록 없는 기준"
  git -C "$r" checkout -q -b addlist nolist; git -C "$r" checkout base -- scripts/core-rules.list; git -C "$r" commit -qm "목록을 처음 넣음"
  check "core — (경계) 기준에 목록이 없고 이 PR 이 처음 넣으면 목록 변경은 전부 더한 줄 · 종료 0" 0 "목록 변경 3" "" -- run core --ref addlist --against nolist
  check "core — (경계) 기준에도 이 PR 에도 목록이 없으면 목록 파일 없음 · 종료 1 (기준에는 없음)" 1 "핵심 규칙: 목록 파일 없음 (scripts/core-rules.list)" "기준에는 있음" -- run core --ref nolist --against nolist
  # H1 — 지침을 안 건드린 옛 브랜치는 분기 뒤 prod 에 생긴 규칙 · 문구로 걸리지 않는다 · 규칙 문구를 지우면 걸린다
  git -C "$r" checkout -q -b prodnew base
  printf '# 규칙\n\n**이슈 세션은 묻는다** 가 핵심이다.\n둘째 줄\n새 규칙 문구가 생겼다.\n' > "$r/AGENTS.md"
  printf 'C04 :: 새 규칙 :: AGENTS.md :: 새 규칙 문구 :: all\n' >> "$r/scripts/core-rules.list"; git -C "$r" commit -qam "분기 뒤 prod 에 새 규칙"
  git -C "$r" checkout -q -b oldbr base; echo z >> "$r/docs/pm-guide.md"; git -C "$r" commit -qam "옛 브랜치 — 지침 안 건드림"
  check "core — (H1) 지침을 안 건드린 옛 브랜치는 prod 의 새 규칙(4개)으로 통과 · 목록 변경 0" 0 "핵심 규칙: 4개 중 없음 0 · 읽는 파일 밖 0 · 목록 변경 0" "- C0" -- run core --ref oldbr --against prodnew
  git -C "$r" checkout -q -b oldbr2 base; printf '# 규칙\n\n둘째 줄\n' > "$r/AGENTS.md"; git -C "$r" commit -qam "옛 브랜치 — 규칙 문구를 지움"
  check "core — (H1) 옛 브랜치가 규칙 문구를 지우면 여전히 실패" 1 "C01  이슈 세션은 묻는다" "" -- run core --ref oldbr2 --against prodnew
  check "core — (H1) 옛 브랜치의 지침 변경 줄은 그 PR 이 바꾼 것만" 0 "지침 변경: 지운 줄 1 · 더한 줄 0 · 파일 1 (AGENTS.md 1)" "" -- bash -c "cd '$r' && bash '$g' --diff prodnew --ref oldbr2 | tail -1"
  git -C "$r" checkout -q -b oldlist base; printf '# 목록\nC01 :: 이슈 세션은 묻는다 :: AGENTS.md :: 이슈 세션은 묻는다 :: issue\n' > "$r/scripts/core-rules.list"; git -C "$r" commit -qam "옛 브랜치 — 목록에서 규칙을 지움"
  check "core — (H1) 옛 브랜치가 목록을 고치면 분기점 판과 비교(지운 두 줄)" 0 "목록 변경 2" "" -- run core --ref oldlist --against prodnew
  # M3 — 기준을 못 찾으면 주의 · 파일은 그 커밋 전체
  check "core — (M3) 기준을 못 찾으면 「기준 … 를 찾지 못함」 주의" 0 "주의: 기준 nope 를 찾지 못함" "" -- run core --ref base --against nope
  # M4 — 목록을 주석만 남기고 비움
  git -C "$r" checkout -q -b empty base; printf '# 목록\n' > "$r/scripts/core-rules.list"; git -C "$r" commit -qam "목록을 비움"
  check "core — (M4) 규칙 0개이고 기준에 규칙이 있으면 없음 1 · 종료 1" 1 "목록에 규칙이 하나도 없음 (기준에는 3개)" "" -- run core --ref empty --against base
  git -C "$r" checkout -q base
  check "core — 잘못된 인자(없는 커밋)는 종료 2" 2 "커밋을 찾을 수 없습니다" "" -- run core --ref nope
  # 줄 모양 · 세션 낱말 오류는 「없음」으로
  git -C "$r" checkout -q -b badline base
  printf 'C09 :: 이름만\nC10 :: 이름 :: AGENTS.md :: 둘째 줄 :: robot\nC03 :: 번호 겹침 :: AGENTS.md :: 둘째 줄 :: all\n' >> "$r/scripts/core-rules.list"; git -C "$r" commit -qam "나쁜 줄"
  check "core — 줄 모양 · 세션 낱말 · 번호 겹침 오류는 없음으로 센다" 1 "없음 3" "" -- run core --against base
  git -C "$r" checkout -q base
}


# 변경 크기 (#696) — guide-check.sh change · --diff 의 「변경 크기:」 줄 (임시 레포의 가짜 지침 · 목록 · start.sh 마커)
t_size() {
  echo "[guide] 변경 크기 — 지운 줄 40 · 파일 5 · 목록 변경 · 지시문 구역 · 못 셈"
  local r="$W/size" g="$HERE/guide-check.sh" i
  mkdir -p "$r/docs/guide" "$r/scripts"; git init -q "$r"; git -C "$r" config core.autocrlf false
  printf '# 규칙\n' > "$r/AGENTS.md"
  for i in 1 2 3 4 5; do seq 1 60 | sed "s/^/f$i 줄 /" > "$r/docs/guide/f$i.md"; done
  printf 'C01 :: 규칙 :: AGENTS.md :: 규칙 :: all\n' > "$r/scripts/core-rules.list"
  printf '#!/bin/bash\nfirst() {\n  # 지시문:begin\n  echo "첫 지시"\n  # 지시문:end\n  echo "구역 밖"\n}\nsecond() {\n  # 지시문:begin\n  echo "단계 지시"\n  # 지시문:end\n}\n' > "$r/scripts/start.sh"
  git -C "$r" add -A; git -C "$r" commit -qm "기준"; git -C "$r" tag base
  run() { ( cd "$r" && bash "$g" "$@" ); }
  br() { git -C "$r" checkout -q -b "$1" base; }
  br d39; sed -i '1,39d' "$r/docs/guide/f1.md"; git -C "$r" commit -qam "39줄 지움"
  check "change — (경계) 지운 줄 39 는 작음 · 줄 없음 아님(detail)" 0 "변경 크기: 작음 (지운 줄 39 · 지침 파일 1개)" "큼" -- run change --ref d39 --against base
  br d40; sed -i '1,40d' "$r/docs/guide/f1.md"; git -C "$r" commit -qam "40줄 지움"
  check "change — (경계) 지운 줄 40 은 큼 · 맞은 기준이 보임" 0 "변경 크기: 큼 (지운 줄 40)" "" -- run change --ref d40 --against base
  br f4; for i in 1 2 3 4; do echo x >> "$r/docs/guide/f$i.md"; done; git -C "$r" commit -qam "파일 4"
  check "change — (경계) 파일 4 는 작음" 0 "변경 크기: 작음 (지운 줄 0 · 지침 파일 4개)" "" -- run change --ref f4 --against base
  br f5; for i in 1 2 3 4 5; do echo x >> "$r/docs/guide/f$i.md"; done; git -C "$r" commit -qam "파일 5"
  check "change — (경계) 파일 5 는 큼" 0 "변경 크기: 큼 (지침 파일 5개)" "" -- run change --ref f5 --against base
  br lst; printf 'C02 :: 둘 :: AGENTS.md :: 규칙 :: all\n' >> "$r/scripts/core-rules.list"; git -C "$r" commit -qam "목록"
  check "change — 핵심 규칙 목록 변경은 큼" 0 "변경 크기: 큼 (핵심 규칙 목록)" "" -- run change --ref lst --against base
  br ins; sed -i 's/첫 지시/첫 지시 고침/' "$r/scripts/start.sh"; git -C "$r" commit -qam "지시문"
  check "change — 지시문 구역 안을 바꾸면 큼" 0 "변경 크기: 큼 (start.sh 지시문)" "" -- run change --ref ins --against base
  br out; sed -i 's/구역 밖/구역 밖 고침/' "$r/scripts/start.sh"; git -C "$r" commit -qam "구역 밖"
  check "change — 지시문 구역 밖만 바꾸면 작음" 0 "변경 크기: 작음" "큼" -- run change --ref out --against base
  br nom; sed -i '/지시문:/d' "$r/scripts/start.sh"; git -C "$r" commit -qam "마커 지움"
  check "change — 마커를 지우면(구역 글이 비면) 큼" 0 "변경 크기: 큼 (start.sh 지시문)" "" -- run change --ref nom --against base
  br brk; sed -i '0,/# 지시문:end/{/# 지시문:end/d}' "$r/scripts/start.sh"; git -C "$r" commit -qam "쌍 깨짐"
  check "change — 쌍이 깨지면 큼" 0 "변경 크기: 큼 (start.sh 지시문)" "" -- run change --ref brk --against base
  br two; sed -i 's/단계 지시/단계 지시 고침/' "$r/scripts/start.sh"; git -C "$r" commit -qam "둘째 구역"
  check "change — 구역이 여러 쌍이어도 어느 쪽이든 바뀌면 큼" 0 "변경 크기: 큼 (start.sh 지시문)" "" -- run change --ref two --against base
  # 기준 판에 마커가 없으면(이 점검을 처음 넣는 PR) 이 기준만 건너뜀
  git -C "$r" checkout -q -b nomark base; sed -i '/지시문:/d' "$r/scripts/start.sh"; git -C "$r" commit -qam "마커 없는 기준"
  git -C "$r" checkout -q -b first nomark; sed -i 's/첫 지시/첫 지시 고침/' "$r/scripts/start.sh"; git -C "$r" commit -qam "마커 없이 고침"
  check "change — (경계) 기준에 마커가 없으면 지시문 기준은 건너뜀" 0 "변경 크기: 작음" "큼" -- run change --ref first --against nomark
  # 두 기준이 함께 맞으면 둘 다 보임
  br both; sed -i '1,40d' "$r/docs/guide/f1.md"; sed -i 's/첫 지시/첫 지시 고침/' "$r/scripts/start.sh"; git -C "$r" commit -qam "둘 다"
  check "change — 둘 이상 맞으면 모두 나열" 0 "변경 크기: 큼 (지운 줄 40 · start.sh 지시문)" "" -- run change --ref both --against base
  # PR 본문용 --diff — 큰 변경만 줄이 있고 작으면 없음
  o="$(run --diff base --ref d40)"; grep -qF "변경 크기: 큼 (지운 줄 40)" <<< "$o" && ok "--diff — 큰 변경이면 본문 줄이 나옴" || bad "--diff 에 변경 크기 줄 없음" "$o"
  o="$(run --diff base --ref d39)"; grep -qF "변경 크기:" <<< "$o" && bad "--diff — 작은 변경에 변경 크기 줄이 나옴" "$o" || ok "--diff — 작은 변경이면 변경 크기 줄 없음"
  # 못 셈 — 기준을 못 찾으면 막지 않고 확인 못 함 (종료 0)
  check "change — 기준을 못 찾으면 「확인 못 함」 · 종료 0 (막지 않음)" 0 "변경 크기: 확인 못 함 (" "큼" -- run change --ref d40 --against nope
  git -C "$r" checkout -q base
}

bundle_guide() { t_guide; t_core; t_size; }
