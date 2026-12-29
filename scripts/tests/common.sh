# 시험 공통 — 임시 폴더 · check 함수 · 시험용 레포 (test-scripts.sh 가 source 한다 · HERE = scripts/ · FULL 은 실행기가 정함)
# shellcheck shell=bash
# 실행기 없이 직접 읽으면 WSL 대신 Git Bash 로 돌고 장부에도 안 남는다 — 멈춘다 (#1364)
[ "${_AX_FROM_RUNNER:-}" = 1 ] || { echo "멈춤: 시험 공용 파일을 직접 읽었습니다(WSL 대신 Git Bash 로 돌고 장부에 안 남음) — bash scripts/test-scripts.sh <묶음>" >&2; exit 2; }
W="$(mktemp -d)" || exit 2
trap 'rm -rf "$W"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
# 실제 네트워크 접속 막기 (#448) — 시험 레포는 모두 로컬. git 은 file 전송만 · 아이디를 묻지 않음 (origin 주소 글자는 그대로라 gh_repo 는 그대로 읽음)
export GIT_TERMINAL_PROMPT=0 GIT_ALLOW_PROTOCOL=file
# 시험 모드 — gh-lib.sh 가 진짜 gh 설치를 확인하지 않음(시험은 PATH 의 가짜 gh · WSL 에 gh 불필요)
export GH_LIB_TEST=1
# 같은 명령 안 나눠 쓰기 저장 폴더(STACK_MEMO_DIR · pr.sh · review.sh 가 정함)를 물려받지 않음 — 서로 다른 가짜 레포가 본문 · 커밋 관계 저장을 함께 쓰면 안 됨 (#1246)
unset STACK_MEMO_DIR
# 잡은 것 기록 (#891) — 시험이 이 PC 의 실제 기록 파일에 쓰지 않게 임시 폴더로
export GATE_LOG_FILE="$W/gate-log.tsv"
export TEST_LEDGER_FILE="$W/test-ledger.tsv"   # 시험 장부 (#1012) — 시험이 이 PC 의 실제 장부에 쓰지 않게
# 헛도는 프로그램 보이기(#1291) — 시험이 이 PC 의 실제 프로그램 목록을 읽지 않게(느려지고 결과가 PC 마다 달라짐) 쉬는 개발 서버 한 줄짜리 목록을 쓴다
export BUSY_PROCS_FILE="$W/busy-none.tsv"; printf '1000\t7200\t10\t01-01 00:00\tjava.exe\tjava -jar dev-server.jar\n' > "$BUSY_PROCS_FILE" 2>/dev/null || true
PASS=0 FAIL=0
# 결과 줄의 수는 파일로 센다 — 하위 셸에서 센 PASS · FAIL 은 사라진다(#1364). 셸마다 다른 파일이라 나란히 써도 줄이 섞이지 않음 · W 를 다시 정해도 남게 절대 경로를 따로 둠
CNTD="$W/count"; CNTOK="$W/count.ok"; mkdir -p "$CNTD" && : > "$CNTOK" || exit 2   # 한 번이라도 못 쓰면 CNTOK 를 지움 → 실행기가 실패로 끝냄
SKIPF="$W/skip"   # 기본에서 뺀 사례 하나당 한 줄 (하위 셸 · thread 의 W 재지정에도 안전하게 절대 경로를 따로 둠)
F() { [ "$FULL" = 1 ]; }
skip() { local i; for ((i=0;i<${1:-1};i++)); do echo x >> "$SKIPF"; done; }
ok()  { PASS=$((PASS+1)); echo x >> "$CNTD/pass.$BASHPID" || rm -f "$CNTOK"; echo "  ✅ $1"; }
bad() { FAIL=$((FAIL+1)); echo x >> "$CNTD/fail.$BASHPID" || rm -f "$CNTOK"; echo "  ❌ $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/       /' | head -12; }
# check <이름> <기대 종료 코드> <출력에 있어야 할 글자(없으면 "")> <출력에 없어야 할 글자(없으면 "")> -- 명령…  (명령 출력은 $OUT)
check() {
  local name="$1" want="$2" has="$3" not="$4"; shift 5
  # 출력 비교는 here-string 으로 — 「printf | grep -q」 는 grep 이 먼저 끝나면 printf 가 SIGPIPE 로 실패해 pipefail 아래 우연히 실패함 (#448)
  OUT="$("$@" 2>&1)"; local rc=$?
  if [ "$rc" != "$want" ]; then bad "$name — 종료 코드 $rc (기대 $want)" "$OUT"; return; fi
  if [ -n "$has" ] && ! grep -qF -- "$has" <<< "$OUT"; then bad "$name — 출력에 「$has」 없음" "$OUT"; return; fi
  if [ -n "$not" ] && grep -qF -- "$not" <<< "$OUT"; then bad "$name — 출력에 「$not」 있음" "$OUT"; return; fi
  ok "$name"
}
counted() { cat "$CNTD/$1".* 2>/dev/null | wc -l | tr -d ' '; }   # counted <pass|fail> — 모든 셸에서 센 수
fcheck() { if F; then check "$@"; else skip 1; fi; }   # 기본에서 뺀 사례 — --full 에서만 실행 (#266)

# ---- 시험용 레포: origin(bare) + 작업 레포 · 스크립트 사본 · 가짜 backend · frontend ----
mkrepo() {   # mkrepo <폴더이름>  → $W/<이름>/origin.git · $W/<이름>/work (prod · qa 브랜치 push 됨)
  local d="$W/$1"; mkdir -p "$d"; git init -q --bare "$d/origin.git"; git clone -q "$d/origin.git" "$d/work" 2>/dev/null
  ( cd "$d/work" || exit 1
    git config core.autocrlf false
    git checkout -q -b prod
    mkdir -p scripts backend/src/main/java frontend/src docs
    cp "$HERE"/*.sh scripts/; cp -r "$HERE/tests" scripts/
    printf '#!/bin/sh\necho gradle "$@"\nexit 0\n' > backend/gradlew; chmod +x backend/gradlew
    echo 'class A {}' > backend/src/main/java/A.java
    echo '{"name":"x","version":"1","scripts":{"build":"node -e \"require(`fs`).mkdirSync(`dist`,{recursive:true});require(`fs`).writeFileSync(`dist/index.html`,`x`)\""}}' > frontend/package.json
    echo '{"name":"x","version":"1","lockfileVersion":3,"requires":true,"packages":{"":{"name":"x","version":"1"}}}' > frontend/package-lock.json
    echo 'export {}' > frontend/src/main.ts
    echo '# doc' > docs/a.md
    printf 'dist\nnode_modules\nbackend/build\n' > .gitignore
    git add -A; git commit -qm "초기"; git push -q origin prod
    git checkout -q -b qa; git push -q origin qa ) || return 1
}
branch() {   # branch <작업 레포> <새 브랜치> <기준> <파일> <커밋 제목>  (파일 끝에 한 줄 추가 → 커밋 → origin push)
  ( cd "$1" && git checkout -q -b "$2" "$3" && echo "// $2" >> "$4" && git add -A && git commit -qm "$5" && git push -q origin "$2" 2>/dev/null ) || return 1
}
