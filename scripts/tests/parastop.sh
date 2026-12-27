# 시험 묶음 parastop — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh parastop 으로
# shellcheck shell=bash
# 묶음순서: 93
# 설명: 앱 이슈를 모르고 나란히 열기 전에 한 번 멈춤 (#1201) — issues.sh parallel 판정(막 연 이슈 · 쌓은 뒤 재작업 · 오래 멈춤 · prod 반영 · AI 도구 변경 · 판정 못 함) · --on · --parallel · 여러 건 · start.sh 멈춤 · 댓글 「나란히:」 · overlap 의 이미 품은 이슈 빼기
# ============================================================ parastop — 나란히 열기 전 멈춤 (#1201)
t_parastop() {
  echo "[parastop] 앱 이슈를 나란히 열기 전에 멈춤 — issues.sh parallel · start.sh (실제 git · 가짜 gh)"
  mkrepo ps || { bad "시험 레포 준비 실패"; return; }
  local R="$W/ps/work" BIN="$W/ps/bin" L="$W/ps/lists" OLDPATH="$PATH" US=$'\037' T=$'\t'
  mkdir -p "$BIN" "$L"
  command -v cygpath >/dev/null 2>&1 || { printf '#!/bin/sh\n[ "$1" = -w ] && shift\nprintf "%%s\\n" "$1" | tr / "\\\\\\\\"\n' > "$BIN/cygpath"; chmod +x "$BIN/cygpath"; }
  cat > "$BIN/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
case "$*" in
  "auth status") exit 0 ;;
  "api repos/"*"/issues?state=open"*) [ -f "$D/list" ] && cat "$D/list" ;;
  "api repos/"*" --jq"*) echo write ;;
  "api user "*) echo dev1 ;;
  "issue view "*"--json state,title,assignees,milestone,body"*) echo OPEN; echo "나란히 시험 이슈"; echo "dev1"; echo ""; if [ -f "$D/body-$3.md" ]; then cat "$D/body-$3.md"; else printf '## 목적\n시험\n\n## 영향 범위\nBE `backend/src/main/java/A.java`\n'; fi; echo . ;;
  "issue view "*"--json body"*) if [ -f "$D/body-$3.md" ]; then cat "$D/body-$3.md"; else printf '## 목적\n시험\n\n## 영향 범위\nBE `backend/src/main/java/A.java`\n'; fi ;;
  "issue create "*) echo "$*" >> "$D/create.log"; echo "https://github.com/o/r/issues/40" ;;
  "issue comment "*) echo "$*" >> "$D/comments.log"; exit 0 ;;
  *) echo "가짜 gh: 모르는 호출 $*" >&2; exit 1 ;;
esac
STUB
  chmod +x "$BIN/gh"
  export PATH="$BIN:$PATH" NO_FETCH=1 WORKTREE_DIR="$W/ps/wt"
  cd "$R" || return
  # mk <브랜치> <기준> <커밋 제목> <파일> [커밋 날짜] — 파일 한 줄 추가 → 커밋 → push
  mk() { git checkout -q -b "$1" "$2" && echo "// $1 $3" >> "$4" && git add -A && GIT_COMMITTER_DATE="${5:-}" git commit -q -m "$3" ${5:+--date "$5"} && git push -q origin "$1" 2>/dev/null; }
  more() { git checkout -q "$1" && echo "// $2" >> "$3" && git add -A && git commit -q -m "$2" && git push -q origin "$1" 2>/dev/null; }
  local A=backend/src/main/java/A.java
  # 열린 이슈 목록 한 줄 = 번호 TAB 본문(줄바꿈 \037) TAB 제목 TAB 갱신 시각
  ln() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "${4:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"; }
  local BEAPP="## 목적${US}x${US}## 영향 범위${US}BE backend/src/main/java/A.java"
  local TOOLB="## 목적${US}x${US}## 영향 범위${US}AI 도구 — scripts/start.sh · docs/guide/origin-session.md"
  local NOSEC="## 목적${US}x"
  # 이슈 브랜치들
  mk issue/10-app prod "#10 앱 커밋" "$A" || { bad "시험 브랜치 준비 실패"; PATH="$OLDPATH"; cd "$HERE" || true; return; }
  mk issue/11-tool prod "#11 문서" docs/a.md
  git checkout -q prod && git checkout -q -b issue/12-fresh && git push -q origin issue/12-fresh 2>/dev/null   # 막 연 이슈 — 자기 커밋 없음 · 끝이 prod 와 같음
  mk issue/13-stack origin/issue/10-app "#13 쌓음" backend/src/main/java/B.java
  more issue/10-app "#10 재작업" "$A"   # 쌓은 뒤 앞 이슈에 커밋이 붙음 — #13 브랜치에 없는 커밋
  mk issue/15-old prod "#15 오래전" backend/src/main/java/C.java "2020-01-01T00:00:00"
  git checkout -q prod && git checkout -q -b issue/16-oldfresh && git push -q origin issue/16-oldfresh 2>/dev/null
  mk issue/17-inprod prod "#17 이미 prod" backend/src/main/java/D.java
  git checkout -q prod && git merge -q --ff-only issue/17-inprod && git push -q origin prod 2>/dev/null
  git checkout -q prod && git checkout -q -b issue/19-unk && git push -q origin issue/19-unk 2>/dev/null
  # 선행이 둘일 때 — #30(prod 에서) · #31(#10 브랜치 위에서 · #10 의 커밋을 품음)
  mk issue/30-p prod "#30 p" backend/src/main/java/E.java
  mk issue/31-q origin/issue/10-app "#31 q" backend/src/main/java/F.java
  mk issue/32-wordy prod "#32 문서" docs/w.md                       # 자기 커밋이 문서뿐 — 본문에 backend 라는 낱말만 있음
  git checkout -q prod && git checkout -q -b issue/33-nocommit && git push -q origin issue/33-nocommit 2>/dev/null   # 커밋 없는 AI 도구 이슈
  mk issue/34-appcommit prod "#34 앱" backend/src/main/java/G.java   # 본문은 AI 도구처럼 적었지만 커밋이 앱
  git checkout -q prod && git checkout -q -b issue/35-fe && git push -q origin issue/35-fe 2>/dev/null   # 「BE · FE」만 적은 막 연 이슈
  mk issue/37-docfirst prod "#37 문서 먼저" docs/x.md                    # 첫 커밋이 문서뿐인 앱 이슈(본문은 backend 경로)
  mk issue/38-kr prod "#38 한글 문서" "docs/한글 문서.md"                 # 한글 이름 파일 — 따옴표로 감싸이면 앱으로 잘못 읽힘
  git checkout -q prod && git fetch -q origin 2>/dev/null
  local P="bash scripts/issues.sh parallel"
  pl() { START_OVERLAP=1 NO_FETCH=1 OVERLAP_ISSUES="$1" bash scripts/issues.sh parallel "${@:2}"; }
  : > "$L/none"
  { ln 10 "$BEAPP" "앱 이슈 열" ; } > "$L/a10"
  { ln 11 "$TOOLB" "도구 이슈"; } > "$L/a11"
  { ln 12 "$BEAPP" "막 연 앱 이슈"; } > "$L/a12"
  { ln 10 "$BEAPP" "앱 이슈 열"; ln 13 "$BEAPP" "쌓은 이슈"; } > "$L/a1013"
  { ln 15 "$BEAPP" "오래전 이슈"; ln 16 "$BEAPP" "오래 갱신 없는 막 연 이슈" "2020-01-01T00:00:00Z"; } > "$L/astale"
  { ln 17 "$BEAPP" "이미 prod 이슈"; } > "$L/a17"
  { ln 19 "$NOSEC" "본문에 영향 범위 없음"; } > "$L/a19"
  echo FAILED > "$L/fail"
  { ln 10 "$BEAPP" "앱 이슈 열"; ln 30 "$BEAPP" "선행 가"; ln 31 "$BEAPP" "선행 나(#10 을 품음)"; } > "$L/a3031"
  { ln 32 "## 목적${US}x${US}## 영향 범위${US}docs/a.md · backend 와 frontend 는 바꾸지 않음" "낱말만 backend"; } > "$L/a32"
  { ln 33 "## 목적${US}x${US}## 영향 범위${US}AI 도구 — scripts/start.sh (backend · frontend 는 바꾸지 않음)" "커밋 없는 도구 이슈"; } > "$L/a33"
  { ln 34 "## 목적${US}x${US}## 영향 범위${US}AI 도구 — docs/x.md" "도구로 적었지만 커밋은 앱"; } > "$L/a34"
  { ln 35 "## 목적${US}x${US}## 영향 범위${US}BE · FE 화면" "BE FE 만 적음"; } > "$L/a35"
  { ln 36 "## 목적${US}x${US}## 영향 범위${US}scripts/start.sh · docs/a.md (backend · frontend 는 바꾸지 않음)" "시작 도구 36"; cat "$L/a10"; } > "$L/s36"
  # 자기 이슈 본문은 같은 목록에 있다 — 시작하는 이슈 20 · 21 은 앱 · 22 는 AI 도구 · 23 은 판정 못 함
  for f in a10 a11 a12 a1013 astale a17 a19 none; do { ln 20 "$BEAPP" "시작 앱 20"; ln 21 "$BEAPP" "시작 앱 21"; ln 22 "$TOOLB" "시작 도구 22"; ln 23 "$NOSEC" "시작 판정불가 23"; cat "$L/$f"; } > "$L/s-$f"; done
  # 정상 — 진행 중 앱 이슈가 있으면 멈추고 번호 · 제목 · 지나가는 길 둘
  check "(정상) 진행 중 앱 이슈 #10 이 있으면 멈춤 — 번호 · 제목" 4 "#10 앱 이슈 열" "" -- pl "$L/s-a10" 20
  check "(정상) 멈춤 출력에 지나가는 길 둘(--on · --parallel)" 4 "--parallel" "" -- pl "$L/s-a10" 20
  check "(정상) 멈춤 출력에 --on" 4 "--on <번호>" "" -- pl "$L/s-a10" 20
  check "(정상) 막 연 이슈(자기 커밋 없음 · 끝이 prod 와 같음)도 진행 중으로 봐 멈춤 — #1115 · #1114 사고 모양" 4 "#12 막 연 앱 이슈" "" -- pl "$L/s-a12" 20
  check "(정상) --on 처럼 시작점이 앞 이슈를 품으면 멈추지 않음 (--covered)" 0 "" "[멈춤]" -- pl "$L/s-a10" --covered "10" 20
  check "(정상) 나란히 옵션 — 멈추지 않고 「나란히: #10」 한 줄 · 항목 판정" 0 "항목: 1 app" "[멈춤]" -- pl "$L/s-a10" --parallel 20
  check "(정상) 쌓은 뒤 앞 이슈에 재작업 커밋이 붙어도 통과 — 품었다는 끝이 아니라 자기 커밋 기준" 0 "" "[멈춤]" -- pl "$L/s-a1013" --start-ref origin/issue/13-stack 20
  check "(정상) 같은 시험 — 끝으로만 보면(#10 의 끝은 #13 브랜치에 없음) 막히는 모양 · 시작점이 #10 브랜치뿐이면 #13 은 품지 않아 멈춤" 4 "#13 쌓은 이슈" "" -- pl "$L/s-a1013" --start-ref origin/issue/10-app 20
  check "(정상) 같은 목록에서 시작점이 prod 면 #10 · #13 모두 진행 중이라 멈춤" 4 "#13 쌓은 이슈" "" -- pl "$L/s-a1013" 20
  # 선행이 둘 이상 — 시작점이 적은 선행 전부(첫째만 보면 둘째가 품은 #10 이 안 품은 것으로 읽힘)
  { ln 20 "$BEAPP" "시작 앱 20"; cat "$L/a3031"; } > "$L/s-a3031"
  check "(정상) 선행이 둘이면 둘 다 시작점 — 둘째 선행(#31)이 품은 #10 도 품은 것으로 봄" 0 "" "[멈춤]" -- pl "$L/s-a3031" --start-ref origin/issue/30-p --start-ref origin/issue/31-q 20
  check "(정상) 첫째 선행만 시작점으로 보면(옛 판정) #10 · #31 이 안 품은 것이라 멈춤" 4 "#31 선행 나" "" -- pl "$L/s-a3031" --start-ref origin/issue/30-p 20
  # 예외
  check "(예외) AI 도구 변경만 하는 이슈는 멈추지 않음" 0 "" "[멈춤]" -- pl "$L/s-a10" 22
  check "(예외) 앱 이슈 둘 이상을 같이 열면 진행 중 이슈가 없어도 멈춤" 4 "같이 여는 앱 이슈 2건" "" -- pl "$L/s-none" 20 21
  check "(예외) 같이 여는 것 하나가 AI 도구 변경이면 멈추지 않음" 0 "" "[멈춤]" -- pl "$L/s-none" 20 22
  check "(예외) 같이 여는 앱 이슈 둘도 나란히 옵션이면 통과 — 앞 이슈가 없어 「나란히:」 는 비고 항목 · 앱 이슈 수를 알림" 0 "앱 이슈: 2" "[멈춤]" -- pl "$L/s-none" --parallel 20 21
  check "(정상) 나란히 옵션 — 「나란히:」 에 시작하는 자기 번호가 들어가지 않음" 0 "나란히: #10" "나란히: #10 · #20" -- pl "$L/s-a10" --parallel 20
  printf '## 목적\nx\n\n## 영향 범위\nAI 도구 — scripts/start.sh\n' > "$W/ps/tool.md"; printf '## 목적\nx\n\n## 영향 범위\nbackend/src/main/java/A.java\n' > "$W/ps/app.md"
  check "(예외) 새 이슈 본문 파일이 AI 도구 변경이면 멈추지 않음(파일을 만든 뒤)" 0 "" "[멈춤]" -- pl "$L/a10" "body:$W/ps/tool.md"
  check "(예외) 새 이슈 본문 파일이 앱 이슈면 진행 중 #10 때문에 멈춤" 4 "#10" "" -- pl "$L/a10" "body:$W/ps/app.md"
  # 경계
  check "(경계) AI 도구 변경인 진행 중 이슈(#11)는 멈추게 하지 않음" 0 "" "[멈춤]" -- pl "$L/s-a11" 20
  check "(경계) prod 에 이미 들어간 이슈(#17)는 멈추게 하지 않음" 0 "" "[멈춤]" -- pl "$L/s-a17" 20
  check "(경계) 오래 멈춘 이슈는 빼고 — 조용히 빼지 않고 「오래 멈춰 뺀 것」 한 줄 (자기 커밋 날짜 · 없으면 이슈 갱신일)" 0 "오래 멈춰 뺀 것: #15 · #16" "[멈춤]" -- pl "$L/s-astale" 20
  check "(경계) 열린 목록에 없는(닫힌) 이슈는 브랜치가 있어도 멈추게 하지 않음" 0 "" "[멈춤]" -- pl "$L/s-none" 20
  check "(경계) 진행 중 이슈가 앱인지 판정하지 못하면 막지 않고 한 줄로 알림" 0 "#19 는 앱 이슈인지 판정하지 못해 뺌" "[멈춤]" -- pl "$L/s-a19" 20
  check "(경계) 시작하는 이슈가 앱인지 판정하지 못하면 막지 않고 한 줄로 알림" 0 "#23 가 앱 이슈인지 판정하지 못해" "[멈춤]" -- pl "$L/s-a10" 23
  check "(경계) 열린 이슈 조회가 실패하면 막지 않고 한 줄로 알림" 0 "읽지 못해 나란히 검사를 하지 못함" "[멈춤]" -- pl "$L/fail" 20
  check "(경계) 시작점을 읽지 못하면 막지 않고 한 줄로 알림" 0 "시작점 origin/nope 를 읽지 못해" "[멈춤]" -- pl "$L/s-a10" --start-ref origin/nope 20
  check "(경계) 시작 번호가 숫자가 아니면 거절" 1 "이슈 번호 또는 body:" "" -- pl "$L/a10" abc
  check "(경계) parallel 밖에서 --parallel 은 거절" 1 "parallel 에만" "" -- bash scripts/issues.sh list --parallel
  # 2회차 — 폴더로만 적은 앱 경로 · 첫 커밋이 문서뿐인 앱 이슈 · git 실패 · 한글 이름 파일
  local BEDIR="## 목적${US}x${US}## 영향 범위${US}BE · FE — \`backend/src/main/java/demo/board/\` · \`frontend/src/\` · 문서 \`docs/a.md\`"
  local MIXED="## 목적${US}x${US}## 영향 범위${US}백엔드 검증 문구 · README.md"
  { ln 20 "$BEAPP" "시작 앱 20"; ln 37 "$BEAPP" "문서 먼저 앱 이슈"; } > "$L/s-a37"
  { ln 20 "$BEAPP" "시작 앱 20"; ln 38 "$NOSEC" "한글 문서 이슈"; } > "$L/s-a38"
  { ln 41 "$BEDIR" "폴더만 적은 시작 앱 41"; cat "$L/a10"; } > "$L/s41"
  { ln 42 "$MIXED" "섞여 가르지 못하는 시작 42"; cat "$L/a10"; } > "$L/s42"
  check "(2회차) 폴더로만 적은 앱 경로(backend/ · frontend/)는 문서 파일이 섞여도 앱 — 진행 중 #10 때문에 멈춤" 4 "#10" "" -- pl "$L/s41" 41
  check "(2회차) 도구 경로와 앱 낱말이 섞여 가르지 못하면 도구가 아니라 판정 못 함 — 막지 않고 한 줄 알림" 0 "#42 가 앱 이슈인지 판정하지 못해" "[멈춤]" -- pl "$L/s42" 42
  check "(2회차) 첫 커밋이 문서뿐이어도 본문이 앱이면 앱 — #37 이 진행 중 앱으로 멈춤" 4 "#37 문서 먼저 앱 이슈" "" -- pl "$L/s-a37" 20
  mkdir -p "$W/ps/shim"; printf '#!/usr/bin/env bash\ncase "$*" in *--name-only*) exit 128 ;; esac\nexec %s "$@"\n' "$(command -v git)" > "$W/ps/shim/git"; chmod +x "$W/ps/shim/git"
  check "(2회차) git 이 실패하면 「없음」으로 읽지 않고 한 줄로 알림 — 막지 않음(조용한 통과 · 잘못된 멈춤 없음)" 0 "확인하지 못해 막지 않음" "[멈춤]" -- env PATH="$W/ps/shim:$PATH" START_OVERLAP=1 NO_FETCH=1 OVERLAP_ISSUES="$L/s-a10" bash scripts/issues.sh parallel 20
  check "(2회차) 한글 이름 파일(docs/한글 문서.md)이 따옴표로 감싸여 앱으로 읽히지 않음 — AI 도구 이슈로 멈추지 않음" 0 "" "[멈춤]" -- pl "$L/s-a38" 20
  # 앱인지 보는 법 — 자기 커밋이 있으면 커밋한 파일로만 · 본문은 커밋이 없을 때만 · 적힌 경로가 모두 AI 도구 파일이면 도구가 먼저
  { ln 20 "$BEAPP" "시작 앱 20"; cat "$L/a32"; } > "$L/s-a32"; { ln 20 "$BEAPP" "시작 앱 20"; cat "$L/a33"; } > "$L/s-a33"
  { ln 20 "$BEAPP" "시작 앱 20"; cat "$L/a34"; } > "$L/s-a34"; { ln 20 "$BEAPP" "시작 앱 20"; cat "$L/a35"; } > "$L/s-a35"
  check "(경계) 자기 커밋이 문서뿐인 이슈는 본문에 backend · frontend 낱말이 있어도 AI 도구 — 멈추지 않음" 0 "" "[멈춤]" -- pl "$L/s-a32" 20
  check "(경계) 커밋 없는 이슈는 본문 경로가 모두 AI 도구 파일이면 「backend · frontend 는 바꾸지 않음」 이어도 도구 — 멈추지 않음" 0 "" "[멈춤]" -- pl "$L/s-a33" 20
  check "(경계) 본문은 AI 도구라고 적었어도 자기 커밋이 앱 파일이면 앱 — 멈춤" 4 "#34" "" -- pl "$L/s-a34" 20
  check "(경계) 「BE · FE」 만 적은 막 연 이슈도 앱으로 읽음 — 멈춤" 4 "#35" "" -- pl "$L/s-a35" 20
  check "(경계) 시작하는 이슈가 「backend · frontend 는 바꾸지 않음」 이라 적은 AI 도구 변경이면 멈추지 않음" 0 "" "[멈춤]" -- pl "$L/s36" 36
  # overlap — 기본 출력은 그대로 · 이미 품은 앞 이슈만 뺌
  ov() { START_OVERLAP=1 NO_FETCH=1 OVERLAP_ISSUES="$L/a1013" "$@" bash scripts/issues.sh overlap 13; }
  check "(overlap) 기본 출력 — 이어 쌓은 앞 이슈 #10 이 겹침으로 그대로 나옴" 0 "#10 (origin/issue/10-app" "" -- ov env
  check "(overlap) 이미 품은 앞 이슈를 뺌 — 쌓은 뒤 재작업이 붙어 끝이 달라도(자기 커밋 기준) · 품지 않은 #31 은 그대로" 0 "#31 (origin/issue/31-q" "#10 (origin/issue/10-app" -- ov env OVERLAP_SKIP_STACKED=1
  check "(overlap) 번호로 지정해 빼기 (OVERLAP_SKIP_NUMS)" 0 "#31 (origin/issue/31-q" "#10 (origin/issue/10-app" -- ov env OVERLAP_SKIP_NUMS="10"
  # start.sh — --dry-run (읽기만) · 실제 시작
  export OVERLAP_ISSUES="$L/s-a10"
  check "(정상) start.sh --dry-run — 멈춤 · 종료 4 · 번호와 지나가는 길" 4 "#10 앱 이슈 열" "브랜치: issue/20-x" -- bash scripts/start.sh 20 x --dry-run
  check "(정상) start.sh --dry-run --parallel — 통과 · 댓글에 남길 「나란히: #10」" 0 "[--dry-run] 나란히: #10" "[멈춤]" -- bash scripts/start.sh 20 x --dry-run --parallel
  check "(예외) start.sh --dry-run — AI 도구 변경 이슈는 멈추지 않고 만들 이름을 보임" 0 "브랜치: issue/22-x" "[멈춤]" -- bash scripts/start.sh 22 x --dry-run
  check "(예외) start.sh 여러 건 --dry-run — 앱 이슈 둘 이상이면 멈춤" 4 "같이 여는 앱 이슈 2건" "" -- bash scripts/start.sh 20 a 21 b --dry-run
  export OVERLAP_ISSUES="$L/s-none"
  check "(예외) start.sh 여러 건 --dry-run — 앱 이슈 둘 + 나란히 옵션이면 통과" 0 "" "[멈춤]" -- bash scripts/start.sh 20 a 21 b --dry-run --parallel
  check "(예외) start.sh 여러 건 --dry-run — 앱 하나 + AI 도구 하나면 통과" 0 "" "[멈춤]" -- bash scripts/start.sh 20 a 22 b --dry-run
  check "(경계) start.sh next · open 에는 --parallel 을 쓰지 않음" 2 "시작할 때만" "" -- bash scripts/start.sh next 20 dev --parallel
  check "(경계) epic.sh list 에는 --parallel 을 쓰지 않음" 1 "start 에만" "" -- bash scripts/epic.sh list --parallel
  export OVERLAP_ISSUES="$L/s-a10"
  rm -f "$BIN/comments.log"
  check "(정상) start.sh 실제 — 멈추면 종료 4 · 번호를 보임" 4 "#10 앱 이슈 열" "작업 시작 — 브랜치" -- bash scripts/start.sh 20 x --from abc12345
  [ -z "$(git ls-remote --heads origin 'refs/heads/issue/20-*')" ] && [ ! -e "$W/ps/wt/20" ] && [ ! -e "$BIN/comments.log" ] && ok "(정상) 멈췄을 때 브랜치 · 작업 폴더 · 댓글이 없음" || bad "멈췄는데 무언가 만들어짐" "$(git ls-remote --heads origin 'refs/heads/issue/20-*') $(ls "$W/ps/wt" 2>&1)"
  check "(정상) start.sh 실제 — 나란히 옵션이면 지나가고 시작함" 0 "브랜치 issue/20-x" "[멈춤]" -- bash scripts/start.sh 20 x --from abc12345 --parallel
  grep -qF "나란히: #10" "$BIN/comments.log" 2>/dev/null && ok "(정상) 「작업 시작」 댓글에 「나란히: #10」 이 남음" || bad "댓글에 「나란히: #10」 없음" "$(cat "$BIN/comments.log" 2>&1)"
  rm -f "$BIN/comments.log"
  check "(정상) start.sh 실제 — 앞 이슈가 없으면 옵션 없이 지나가고 댓글에 「나란히」 없음" 0 "브랜치 issue/22-x" "[멈춤]" -- bash scripts/start.sh 22 x --from abc12345
  grep -qF "나란히" "$BIN/comments.log" 2>/dev/null && bad "나란히가 없어야 하는 댓글에 있음" "$(cat "$BIN/comments.log")" || ok "(경계) 멈춤을 지나지 않았으면 댓글에 「나란히」 없음"
  # 실제 경로 — --on 하나 · 둘 / new 가 멈춤 / 여러 건에서 AI 도구 이슈에는 「나란히」 없음
  printf '## 목적\nx\n\n선행: #10\n\n## 영향 범위\nbackend/src/main/java/A.java\n' > "$BIN/body-24.md"
  printf '## 목적\nx\n\n선행: #30 #31\n\n## 영향 범위\nbackend/src/main/java/A.java\n' > "$BIN/body-25.md"
  printf '## 목적\nx\n\n선행: #10\n\n## 영향 범위\nbackend/src/main/java/F.java\n' > "$BIN/body-31.md"
  { ln 24 "$BEAPP" "시작 앱 24"; ln 25 "$BEAPP" "시작 앱 25"; ln 26 "$BEAPP" "시작 앱 26"; ln 27 "$TOOLB" "시작 도구 27"; cat "$L/a10"; } > "$L/r1"
  { ln 25 "$BEAPP" "시작 앱 25"; cat "$L/a3031"; } > "$L/r2"
  export OVERLAP_ISSUES="$L/r1"
  check "(정상) start.sh 실제 — 옵션 없이 멈춤(#24)" 4 "#10 앱 이슈 열" "" -- bash scripts/start.sh 24 x --from abc12345
  check "(정상) start.sh 실제 --on 하나 — 시작점이 #10 을 품어 멈추지 않고 그 브랜치 위에서 시작" 0 "브랜치 issue/24-x ← origin/issue/10-app" "[멈춤]" -- bash scripts/start.sh 24 x --from abc12345 --on 10
  export OVERLAP_ISSUES="$L/r2"
  check "(정상) start.sh 실제 --on 둘(#30 #31) — 둘째가 품은 #10 도 품은 것으로 봐 멈추지 않음" 0 "브랜치 issue/25-x" "[멈춤]" -- bash scripts/start.sh 25 x --from abc12345 --on 30,31
  export OVERLAP_ISSUES="$L/r1"
  rm -f "$BIN/comments.log" "$BIN/create.log"
  check "(정상) start.sh new — 멈추고 이슈를 만들지 않음" 4 "#10 앱 이슈 열" "" -- bash scripts/start.sh new nx --title "새 앱 이슈" --body-file "$W/ps/app.md" --assignee none --epic none --from abc12345
  [ ! -e "$BIN/create.log" ] && ok "(정상) start.sh new 가 멈췄을 때 gh issue create 를 부르지 않음" || bad "멈췄는데 이슈를 만듦" "$(cat "$BIN/create.log")"
  check "(정상) start.sh new --parallel — 지나가 이슈를 만들고 댓글에 「나란히: #10」" 0 "이슈 #40 생성" "[멈춤]" -- bash scripts/start.sh new nx --title "새 앱 이슈" --body-file "$W/ps/app.md" --assignee none --epic none --from abc12345 --parallel
  grep -qF "나란히: #10" "$BIN/comments.log" 2>/dev/null && ok "(정상) new 의 「작업 시작」 댓글에 「나란히: #10」" || bad "new 의 댓글에 「나란히: #10」 없음" "$(cat "$BIN/comments.log" 2>&1)"
  rm -f "$BIN/comments.log"; cp "$L/r1" "$BIN/list"; unset OVERLAP_ISSUES   # 여러 건은 부모가 열린 이슈 목록을 직접 받는다 — 가짜 gh 가 목록을 줌
  check "(예외) start.sh 여러 건 --parallel 실제 — 앱 이슈(#26)와 AI 도구 이슈(#27)" 0 "#26 성공" "[멈춤]" -- bash scripts/start.sh 26 a 27 b --from abc12345 --parallel
  grep -qF "나란히: #10" <<< "$(grep -E '^issue comment 26 ' "$BIN/comments.log" 2>/dev/null)" && ok "(정상) 앱 이슈 #26 의 댓글에 「나란히: #10 …」(앞서 시작한 #24 · #25 도 진행 중이라 같이 나옴)" || bad "#26 댓글에 나란히 없음" "$(cat "$BIN/comments.log" 2>&1)"
  grep -qF "나란히" <<< "$(grep -E '^issue comment 27 ' "$BIN/comments.log" 2>/dev/null)" && bad "AI 도구 이슈 #27 의 댓글에 나란히가 있음" "$(grep -E '^issue comment 27 ' "$BIN/comments.log")" || ok "(예외) AI 도구 이슈 #27 의 댓글에는 「나란히」 없음"
  grep -qE "나란히:.*#(26|27)" <<< "$(grep -E '^issue comment 26 ' "$BIN/comments.log" 2>/dev/null)" && bad "#26 댓글에 자기 번호가 들어감" "$(grep -E '^issue comment 26 ' "$BIN/comments.log")" || ok "(정상) 「나란히:」 에 자기 번호는 들어가지 않음"
  rm -f "$BIN/list"
  PATH="$OLDPATH"; cd "$HERE" || true
}

bundle_parastop() { t_parastop; }
