# 시험 묶음 stack — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh stack 으로
# shellcheck shell=bash
# 묶음순서: 92
# 설명: 앞 이슈 위에 이어 쌓기 (#1141) — 혼입 검사 · 선행 이슈 브랜치만 허용(선행의 선행 · 선행 둘 · 선행이 더해진 뒤 다시 받기 · 허용 수 보임) · 선언 없는 이슈는 지금과 같음 · 선언하지 않은 커밋 · dev 가 섞인 선행 · 고리 · 본문 못 읽음은 실패 · 끝난 선행은 막지 않음 · 선행이 대상에 없으면 멈춤 · start.sh --on
# ============================================================ stack — 이어 쌓기 (#1141)
t_stack() {
  echo "[stack] 앞 이슈 위에 이어 쌓기 — 혼입 검사 · 대상 브랜치 확인 (실제 git · 가짜 gh)"
  mkrepo sk || { bad "시험 레포 준비 실패"; return; }
  local R="$W/sk/work" BIN="$W/sk/bin" BD="$W/sk/bodies" OLDPATH="$PATH"
  mkdir -p "$BIN" "$BD"
  printf '#!/usr/bin/env bash\n# 가짜 gh — gh issue view <번호> … 는 $FAKE_BODY_DIR/<번호> 파일을 그대로 출력(없으면 실패)\nf="$FAKE_BODY_DIR/$3"; [ -f "$f" ] && cat "$f" || exit 1\n' > "$BIN/gh"; chmod +x "$BIN/gh"
  export FAKE_BODY_DIR="$BD" PATH="$BIN:$PATH" NO_FETCH=1
  cd "$R" || return
  # mk <브랜치> <기준> <커밋 제목> [파일] — 파일 한 줄 추가 → 커밋 → push
  mk() { git checkout -q -b "$1" "$2" && echo "// $1 $3" >> "${4:-docs/a.md}" && git add -A && git commit -q -m "$3" && git push -q origin "$1" 2>/dev/null; }
  more() { git checkout -q "$1" && echo "// $2" >> "${3:-docs/a.md}" && git add -A && git commit -q -m "$2" && git push -q origin "$1" 2>/dev/null; }
  body() { printf '%s\n' "$2" > "$BD/$1"; }
  body 20 "목적"; body 21 "선행: #20"; body 22 "선행: #21 (이어 쌓기)"
  mk issue/20-a prod "#20 a" docs/a.md && mk issue/21-b origin/issue/20-a "#21 b" docs/b.md && mk issue/22-c origin/issue/21-b "#22 c" docs/c.md \
    || { bad "시험 브랜치 준비 실패"; PATH="$OLDPATH"; cd "$HERE"; return; }
  check "선행 하나 — 선행 브랜치 위의 이슈는 통과 · 허용한 선행과 커밋 수를 보임" 0 "이어 쌓기 허용 #20(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/21-b 21
  check "이어 쌓은 이슈의 변경 파일은 이 이슈 것만" 0 "docs/b.md" "docs/a.md" -- bash scripts/check-mix.sh issue/21-b 21
  check "선행의 선행 — #22 → #21 → #20 모두 허용" 0 "이어 쌓기 허용 #20(커밋 1) #21(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/22-c 22
  # 선행 브랜치에 커밋이 더해져 다시 받기 — 머지 커밋 「#21 선행 #20 받음」
  more issue/20-a "#20 더함" docs/a.md
  git checkout -q issue/21-b && git merge -q --no-ff origin/issue/20-a -m "#21 선행 #20 받음" && git push -q origin issue/21-b 2>/dev/null
  check "선행에 커밋이 더해져 다시 받아도 통과" 0 "이어 쌓기 허용 #20(커밋 2)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/21-b 21
  # 선행 둘
  body 30 "목적"; body 31 "선행: #20 #30"
  mk issue/30-x prod "#30 x" docs/x.md && mk issue/31-y origin/issue/20-a "#31 y" docs/y.md \
    && git merge -q --no-ff origin/issue/30-x -m "#31 선행 #30 받음" && git push -q origin issue/31-y 2>/dev/null
  check "선행이 둘 — 둘 다 허용" 0 "이어 쌓기 허용 #20(커밋 2) #30(커밋 1)" "혼입 검사: 실패" -- bash scripts/check-mix.sh issue/31-y 31
  # 선행이 없는 이슈는 지금과 같음 — 이어 쌓기 줄 없음 · 본문을 읽지 않음(가짜 gh 가 없어도)
  body 40 "목적"; mk issue/40-plain prod "#40 plain" docs/p.md
  check "선행 없는 이슈 — 결과가 지금과 같음(이어 쌓기 줄 없음)" 0 "혼입 검사: 통과" "이어 쌓기" -- bash scripts/check-mix.sh issue/40-plain 40
  # 선언하지 않은 이슈의 커밋 · dev · qa 머지는 지금처럼 실패
  body 41 "목적 — 선행 없음"
  mk issue/41-undeclared origin/issue/20-a "#41 z" docs/z.md
  check "선언하지 않은 이슈의 커밋 → 실패" 1 "① 다른 이슈 커밋" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/41-undeclared 41
  body 42 "선행: #20"
  mk issue/42-dev origin/issue/20-a "#42 w" docs/w.md
  git checkout -q prod && git checkout -q -b dev-tmp && echo "// dev" >> docs/d.md && git add -A && git commit -q -m "#99 dev 쪽" && git push -q origin dev-tmp:dev 2>/dev/null
  git checkout -q issue/42-dev && git merge -q --no-ff origin/dev -m "dev 머지" && git push -q origin issue/42-dev 2>/dev/null
  check "선행은 선언했어도 dev 머지가 들어 있으면 실패" 1 "② 기준이 아닌 머지" "" -- bash scripts/check-mix.sh issue/42-dev 42
  # 선행 브랜치에 dev 가 섞임 → 뒤 이슈 실패
  body 50 "목적"; body 51 "선행: #50"
  mk issue/50-d prod "#50 d" docs/d2.md && git merge -q --no-ff origin/dev -m "dev 머지" && git push -q origin issue/50-d 2>/dev/null
  mk issue/51-e origin/issue/50-d "#51 e" docs/e.md
  check "선행 브랜치에 dev 가 섞임 → 뒤 이슈 실패(선행 검사 통과 못 함)" 1 "이어 쌓기 확인 실패" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/51-e 51
  body 52 "목적"; body 53 "선행: #52"
  mk issue/52-f prod "#52 f" docs/f.md && echo "// 다른 이슈" >> docs/f.md && git add -A && git commit -q -m "#77 끼어든 커밋" && git push -q origin issue/52-f 2>/dev/null
  mk issue/53-g origin/issue/52-f "#53 g" docs/g.md
  check "선행 브랜치에 다른 이슈 커밋이 섞임 → 실패" 1 "#52 가 아닌 커밋" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/53-g 53
  # 고리 · 본문 못 읽음 · 브랜치 없음
  body 70 "선행: #71"; body 71 "선행: #70"
  mk issue/70-r prod "#70 r" docs/r.md && mk issue/71-s origin/issue/70-r "#71 s" docs/s.md
  check "선행이 서로를 가리키는 고리 → 실패" 1 "고리" "이어 쌓기 허용" -- bash scripts/check-mix.sh issue/71-s 71
  mk issue/60-n origin/issue/20-a "#60 n" docs/n.md
  check "이슈 본문을 읽지 못함 → 통과시키지 않음" 1 "읽지 못함" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/60-n 60
  body 61 "선행: #62"
  mk issue/61-m origin/issue/20-a "#61 m" docs/m.md
  body 62 "목적"
  check "선행 브랜치가 없고 prod 에도 없음 → 실패" 1 "브랜치(origin/issue/62-…)가 없고" "" -- bash scripts/check-mix.sh issue/61-m 61
  # 끝난 선행 — 선행 이슈가 prod 에 다 들어가 브랜치가 없어도 막지 않음(허용할 것이 없을 뿐)
  git checkout -q prod && echo "// 80" >> docs/p80.md && git add -A && git commit -q -m "#80 끝난 선행" && git push -q origin prod 2>/dev/null
  body 81 "선행: #80"
  mk issue/81-late prod "#81 late" docs/late.md
  check "끝난 선행(prod 에 있음) — 막지 않음" 0 "혼입 검사: 통과" "" -- bash scripts/check-mix.sh issue/81-late 81
  # 대상 브랜치 확인 — 선행 커밋이 dev · qa · prod 에 있는지 (stack_pending)
  git fetch -q origin
  pend() { ( . scripts/gh-lib.sh && stack_pending "$@" ); }
  check "선행이 dev 에 없으면 멈춤 — 어느 이슈가 먼저인지 알림" 1 "20" "" -- pend issue/21-b 21 dev
  git checkout -q -f dev-tmp && git merge -q --no-ff origin/issue/20-a -m "PR 머지" && git push -q origin dev-tmp:dev 2>/dev/null && git fetch -q origin
  check "선행이 dev 에 들어가면 통과" 0 "" "20" -- pend issue/21-b 21 dev
  check "선행이 qa 에 없으면 qa PR 멈춤" 1 "20" "" -- pend issue/21-b 21 qa
  check "선행이 prod 에 없으면 prod PR 멈춤" 1 "20" "" -- pend issue/21-b 21 prod
  check "이어 쌓지 않은 이슈는 대상 확인 없음" 0 "" "" -- pend issue/40-plain 40 prod
  check "선행을 읽지 못하면 대상 확인도 통과시키지 않음" 2 "읽지 못함" "" -- pend issue/60-n 60 dev
  # pr.sh — 이어 쌓은 이슈는 선행이 대상에 있어야 PR 이 진행된다 (dev 는 머지할 때 · qa · prod 는 올릴 때) · 변경 목록은 이 이슈의 커밋만
  check "pr.sh dev --merge — 선행이 dev 에 있으면 진행" 0 "선행 이슈 커밋이 origin/dev 에 있음" "" -- bash scripts/pr.sh issue/21-b 21 dev --merge --dry-run
  check "pr.sh — 본문 변경 목록은 이 이슈의 커밋만(앞 이슈 커밋 · 이어 쌓기 안내)" 0 "- #21 b" "- #20 a" -- bash scripts/pr.sh issue/21-b 21 dev --dry-run
  check "pr.sh qa — 선행이 qa 에 없으면 PR 을 만들지 않고 멈춤(어느 이슈가 먼저인지)" 1 "선행 #20" "[--dry-run] PR:" -- bash scripts/pr.sh issue/21-b 21 qa --dry-run
  check "pr.sh prod — 선행이 prod 에 없으면 멈춤" 1 "선행 #20" "[--dry-run] PR:" -- bash scripts/pr.sh issue/21-b 21 prod --dry-run
  PATH="$OLDPATH"; unset FAKE_BODY_DIR NO_FETCH
  cd "$HERE" || true
}
bundle_stack() { t_stack; }
