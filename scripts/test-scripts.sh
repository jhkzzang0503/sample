#!/usr/bin/env bash
# 스크립트 시험 — 스크립트(scripts/*.sh)를 고칠 때마다 같은 사례를 다시 돌려 본다 (#165 · 지침 3.18 「스크립트 시험」).
# 레포 밖 임시 폴더에 작은 레포(원격 · 작업 폴더)를 만들어 돌리고, 끝나면 그 임시 폴더만 지운다. GitHub · 실제 빌드 도구는 쓰지 않는다
# (gh 는 가짜, 컴파일 · 타입 검사는 CHECK_BE_CMD · CHECK_FE_CMD 로 대신).
#
#   bash scripts/test-scripts.sh                 전체 기본 시험 (묶음을 동시에 실행 · 묶음별 시간 표)
#   bash scripts/test-scripts.sh <이름>           해당 묶음만 기본 시험 — judge · check · release · brief · wiki · issues · conflict · handoff · thread
#   bash scripts/test-scripts.sh [<이름>] --full  기본에서 뺀 사례까지 전부 (사례를 지우지 않고 --full 에 남김 · #266)
# 기본 = 명령(하위 명령)마다 정상 한 번 · 닫기 · 지우기 · 머지 · 승인을 막는 거부 · 실제 겪은 버그의 회귀. 필터 · 문구 · 계획표 모양별 변형은 --full 에만 — 기준 한 줄은 지침 3.18.
#   기본에서 뺀 사례는 코드에서 fcheck · 「if F; then … else skip N; fi」 로 표시 — 기본 통과 + 기본 제외 = --full 통과 (맞는지 직접 확인)
#
# 묶음:
#   judge    qa 검사 「바뀐 쪽 판단」 — 문서만 · BE 만 · FE 만 · 둘 다
#   check    qa 검사 실행 — 건너뜀 · 바뀐 쪽만 실행 · 컴파일 실패 · 타입 오류 · 검사 폴더 깨짐(종료 코드 1) · 폴더 재사용
#            혼입 검사 ⑥ 서명 줄 — 공동 작성자 트레일러 · 생성 도구 표시 줄 · 🤖 줄이면 실패 · 기준에 있던 커밋 · 본문 중간 언급은 통과 · 임시 브랜치 머지 커밋도 봄
#            작업 폴더 commit-msg 훅(서명 줄 거부 · 없는 커밋은 통과 · 원래 레포 폴더는 그대로) · start.sh 요약 끝 닫는 키워드 거부 (#343)
#   release  release.sh — 빌드 실패면 태그 없음 + 오류 파일을 바꾼 이슈 번호 · 성공이면 빌드 → 태그 → Release
#   brief    review 브리핑 참고 줄 — prod 머지 · PROD 태그 없음 (해당 있을 때만) · 카드의 prod 충돌 표시 · 배경 다듬기
#            브리핑의 PR · HEAD에 승인과 머지가 연결되는지 확인
#            approve --merge 뒤 「다음:」 안내 — qa: QAS 릴리스(요청 시) · next prod-pr / prod: PROD 릴리스(요청 시) · 배포 완료 처리 · next close (#292)
#            prod 머지(#243) — 이슈 작업 폴더 · 브랜치를 남김 · --dry-run 에 정리 예정 없음 · 미커밋 변경은 경고만 · conflict/ 점검 · 삭제는 그대로 (실제 worktree · 가짜 gh)
#   wiki     gh_wiki_url — origin(https · ssh · .git 없음)에서 <주소>.wiki.git 만들기 · origin 없으면 실패
#   issues   issues.sh — 구역 나눈 목록 · 진행 단계 · 기간 조회 · 범위 밖 · 담당자 변경 · can-work · 배포 마일스톤 · 완료 처리 · 완료 처리 뒤 정리(작업 폴더 · 브랜치 · 작업지시서 · 미커밋 · 잠김 · prod 미머지 건너뜀 · #243) · 페이지 처리 · overlap · scope 범위 변경(#381) · status 상황판(#290) (가짜 gh)
#   conflict conflict-merge.sh · pr.sh 사전 충돌 확인 · rerere (실제 git)
#   handoff  이슈 본문 해시 · pr.sh 본문 바뀜 멈춤 · start.sh ack (#381) · start.sh 인계 블록 — 첫 지시 · 작업지시서에 목적 · 상태 · 범위 · 겹침 · 승인 지점 + 이슈 본문 원문, 조회 실패 · issues.sh 없음에도 멈추지 않음 (#208) · 작업지시서 원문 · 인계 블록 하나만 (#229) · 메시지용 재전송 지시문 · 첫 응답 확인 · 창 잠금 · 이미 있음 → open --new 안내 · 묶음 시험 안내 (#254) · start.sh next 단계별 지시 — 3 · 4장 갱신 · 메시지 · 같은 단계 두 번 · 모르는 단계 · 작업지시서 없음 · 제목 못 찾음 (#292)
#   thread   thread.sh — plan-check(겹침 · 공유 파일 · 3개 초과 · 모듈 빌드 · 머지 순서표 · 마이그레이션 번호 · --others) · start · verify · commit · status · clean · 충돌 모드 (실제 git · 임시 레포) (#218)
# 종료 코드: 0 모두 통과 · 1 실패 있음 · 2 준비 오류
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WHAT=all FULL=0
for a in "$@"; do case "$a" in --full) FULL=1 ;; *) WHAT="$a" ;; esac; done
case "$WHAT" in all|judge|check|release|brief|wiki|issues|conflict|handoff|thread) ;; -h|--help) sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; *) echo "ERROR: 알 수 없는 묶음: $WHAT" >&2; exit 2 ;; esac

W="$(mktemp -d)" || exit 2
trap 'rm -rf "$W"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
PASS=0 FAIL=0
SKIPF="$W/skip"   # 기본에서 뺀 사례 하나당 한 줄 (하위 셸 · thread 의 W 재지정에도 안전하게 절대 경로를 따로 둠)
F() { [ "$FULL" = 1 ]; }
skip() { local i; for ((i=0;i<${1:-1};i++)); do echo x >> "$SKIPF"; done; }
ok()  { PASS=$((PASS+1)); echo "  ✅ $1"; }
bad() { FAIL=$((FAIL+1)); echo "  ❌ $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | sed 's/^/       /' | head -12; }
# check <이름> <기대 종료 코드> <출력에 있어야 할 글자(없으면 "")> <출력에 없어야 할 글자(없으면 "")> -- 명령…  (명령 출력은 $OUT)
check() {
  local name="$1" want="$2" has="$3" not="$4"; shift 5
  OUT="$("$@" 2>&1)"; local rc=$?
  if [ "$rc" != "$want" ]; then bad "$name — 종료 코드 $rc (기대 $want)" "$OUT"; return; fi
  if [ -n "$has" ] && ! printf '%s' "$OUT" | grep -qF -- "$has"; then bad "$name — 출력에 「$has」 없음" "$OUT"; return; fi
  if [ -n "$not" ] && printf '%s' "$OUT" | grep -qF -- "$not"; then bad "$name — 출력에 「$not」 있음" "$OUT"; return; fi
  ok "$name"
}
fcheck() { if F; then check "$@"; else skip 1; fi; }   # 기본에서 뺀 사례 — --full 에서만 실행 (#266)

# ---- 시험용 레포: origin(bare) + 작업 레포 · 스크립트 사본 · 가짜 backend · frontend ----
mkrepo() {   # mkrepo <폴더이름>  → $W/<이름>/origin.git · $W/<이름>/work (prod · qa 브랜치 push 됨)
  local d="$W/$1"; mkdir -p "$d"; git init -q --bare "$d/origin.git"; git clone -q "$d/origin.git" "$d/work" 2>/dev/null
  ( cd "$d/work" || exit 1
    git config core.autocrlf false
    git checkout -q -b prod
    mkdir -p scripts backend/src/main/java frontend/src docs
    cp "$HERE"/*.sh scripts/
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

# ============================================================ judge
t_judge() {
  echo "[judge] qa 검사 — 바뀐 쪽 판단"
  local j="$HERE/check-build.sh"
  check "문서만 → none"      0 "none"  "" -- bash -c "printf 'docs/a.md\nscripts/pr.sh\nREADME.md\n' | bash '$j' --judge"
  check "BE 만 → be"         0 "be"    "fe" -- bash -c "printf 'backend/src/main/java/A.java\ndocs/a.md\n' | bash '$j' --judge"
  check "FE 만 → fe"         0 "fe"    "be" -- bash -c "printf 'frontend/src/main.ts\n' | bash '$j' --judge"
  check "둘 다 → be fe"      0 "be fe" "" -- bash -c "printf 'backend/build.gradle\nfrontend/package.json\n' | bash '$j' --judge"
  check "빈 목록 → none"     0 "none"  "" -- bash -c "printf '' | bash '$j' --judge"
  check "폴더 이름만 비슷하면 아님 → none" 0 "none" "" -- bash -c "printf 'backend-notes.md\nfrontend.txt\n' | bash '$j' --judge"
}

# ============================================================ check
t_check() {
  echo "[check] qa 검사 실행 (가짜 컴파일 · 타입 검사)"
  mkrepo ck || { bad "시험 레포 준비 실패"; return; }
  local R="$W/ck/work" CKD="$W/ck/.checkdir"
  branch "$R" docs prod docs/a.md "#1 문서" && branch "$R" be prod backend/src/main/java/A.java "#2 BE" \
    && branch "$R" fe prod frontend/src/main.ts "#3 FE" && branch "$R" both be frontend/src/main.ts "#4 둘 다" || { bad "시험 브랜치 준비 실패"; return; }
  export CHECK_DIR="$CKD" CHECK_BE_CMD='echo BE-RAN > "'"$W"'/be.ran"' CHECK_FE_CMD='echo FE-RAN > "'"$W"'/fe.ran"'
  cd "$R" || return
  rm -f "$W"/*.ran
  if F; then
  check "문서만 → 건너뜀(폴더 만들지 않음)" 0 "건너뜀" "" -- bash scripts/check-build.sh origin/docs origin/qa
  [ ! -e "$CKD" ] && [ ! -e "$W/be.ran" ] && [ ! -e "$W/fe.ran" ] && ok "문서만 → 아무것도 실행하지 않음" || bad "문서만 → 검사가 실행됨"
  else skip 2; fi
  rm -f "$W"/*.ran
  check "BE 만 → BE 만 실행" 0 "바뀐 쪽(be)" "" -- bash scripts/check-build.sh origin/be origin/qa
  [ -e "$W/be.ran" ] && [ ! -e "$W/fe.ran" ] && ok "BE 만 → FE 는 실행하지 않음" || bad "BE 만 → 실행 범위가 다름"
  [ -d "$CKD" ] && ok "고정 검사 폴더 생김" || bad "고정 검사 폴더 없음"
  rm -f "$W"/*.ran
  if F; then
  check "FE 만 → FE 만 실행(폴더 재사용)" 0 "바뀐 쪽(fe)" "새로 만듦" -- bash scripts/check-build.sh origin/fe origin/qa
  [ -e "$W/fe.ran" ] && [ ! -e "$W/be.ran" ] && ok "FE 만 → BE 는 실행하지 않음" || bad "FE 만 → 실행 범위가 다름"
  else skip 2; fi
  rm -f "$W"/*.ran
  if F; then
  check "둘 다 → 둘 다 실행" 0 "바뀐 쪽(be fe)" "" -- bash scripts/check-build.sh origin/both origin/qa
  [ -e "$W/be.ran" ] && [ -e "$W/fe.ran" ] && ok "둘 다 → BE · FE 모두 실행" || bad "둘 다 → 한쪽이 실행되지 않음"
  else skip 2; fi
  CHECK_BE_CMD='echo "A.java:1: error: 컴파일 오류"; exit 1' fcheck "BE 컴파일 실패 → 종료 코드 1" 1 "BE compileJava: 실패" "" -- bash scripts/check-build.sh origin/be origin/qa
  CHECK_FE_CMD='echo "src/main.ts(1,1): error TS2322"; exit 1' fcheck "FE 타입 오류 → 종료 코드 1" 1 "FE tsc: 실패" "" -- bash scripts/check-build.sh origin/fe origin/qa
  CHECK_BE_CMD='exit 1' fcheck "둘 다 + BE 실패 → FE 도 끝까지 기다림 · 종료 코드 1" 1 "FE tsc: 통과" "" -- bash scripts/check-build.sh origin/both origin/qa
  if F; then
  mv "$CKD/.git" "$CKD/.git.bak"
  check "검사 폴더 깨짐 → 멈춤(종료 코드 1)" 1 "검사 폴더가 깨졌습니다" "" -- bash scripts/check-build.sh origin/be origin/qa
  mv "$CKD/.git.bak" "$CKD/.git"
  else skip 1; fi
  fcheck "검사 폴더 복구 뒤 다시 통과" 0 "검사 결과: 통과" "" -- bash scripts/check-build.sh origin/be origin/qa
  fcheck "없는 ref → 오류" 2 "" "" -- bash scripts/check-build.sh origin/없음 origin/qa
  unset CHECK_DIR CHECK_BE_CMD CHECK_FE_CMD
  cd "$HERE" || true
}

# ============================================================ check — 혼입 검사 ⑥ 서명 줄
t_mix() {
  echo "[check] 혼입 검사 ⑥ 서명 줄 (실제 git)"
  mkrepo mx || { bad "시험 레포 준비 실패"; return; }
  local R="$W/mx/work"
  cd "$R" || return
  export NO_FETCH=1
  # mk <브랜치> <기준> <커밋 메시지 파일 내용> — 파일 한 줄 추가 → 커밋 → push
  mk() { git checkout -q -b "$1" "$2" && echo "// $1" >> docs/a.md && git add -A && printf '%b' "$3" | git commit -q -F - && git push -q origin "$1" 2>/dev/null; }
  mk issue/5-clean prod '#5 정상 커밋\n\n본문 설명' || { bad "시험 브랜치 준비 실패"; cd "$HERE"; return; }
  check "서명 줄 없음 → 통과" 0 "⑥ 서명 줄 0건" "" -- bash scripts/check-mix.sh issue/5-clean 5
  mk issue/6-co prod '#6 수정\n\nCo-Authored-By: 도구 <noreply@example.com>'
  check "공동 작성자 트레일러 → 실패(종료 코드 1)" 1 "⑥ 서명 줄" "혼입 검사: 통과" -- bash scripts/check-mix.sh issue/6-co 6
  if F; then
  mk issue/7-gen prod '#7 수정\n\nGenerated with [도구](https://example.com)'
  check "생성 도구 표시 줄 → 실패" 1 "서명 1건" "" -- bash scripts/check-mix.sh issue/7-gen 7
  else skip 1; fi
  if F; then
  mk issue/8-bot prod '#8 수정\n\n🤖 도구로 만듦'
  check "🤖 줄 → 실패" 1 "서명 1건" "" -- bash scripts/check-mix.sh issue/8-bot 8
  else skip 1; fi
  if F; then
  mk issue/9-mid prod '#9 서명 줄 검사 설명 — 본문 중간의 co-authored-by: 언급은 줄 머리가 아님'
  check "줄 머리가 아닌 언급 → 통과" 0 "서명 0건" "" -- bash scripts/check-mix.sh issue/9-mid 9
  else skip 1; fi
  # 기준(prod)에 이미 있는 서명 커밋은 보지 않는다
  if F; then
  git checkout -q prod && echo "// old" >> docs/a.md && git add -A && printf '옛 커밋\n\nCo-authored-by: x <x@x>\n' | git commit -q -F - && git push -q origin prod 2>/dev/null
  mk issue/10-after prod '#10 정상'
  check "기준에 이미 있는 서명 커밋 → 보지 않음(통과)" 0 "서명 0건" "" -- bash scripts/check-mix.sh issue/10-after 10
  # 임시 브랜치 — 머지 커밋 메시지에 서명 줄
  git checkout -q qa && echo "// qa" > docs/q.md && git add -A && git commit -qm "qa 쪽" && git push -q origin qa 2>/dev/null
  git checkout -q -b conflict/10-qa origin/issue/10-after && git merge -q --no-ff origin/qa -m "#10 qa 머지

Co-authored-by: x <x@x>" && git push -q origin conflict/10-qa 2>/dev/null
  check "임시 브랜치 머지 커밋의 서명 줄 → 실패" 1 "서명 1건" "" -- bash scripts/check-mix.sh issue/10-after 10 --temp conflict/10-qa --target qa
  else skip 2; fi
  if F; then
  git checkout -q -b conflict/10-qa2 origin/issue/10-after && git merge -q --no-ff origin/qa -m "#10 qa 머지" && git push -q origin conflict/10-qa2 2>/dev/null
  check "임시 브랜치 머지 커밋 정상 → 통과" 0 "서명 0건" "" -- bash scripts/check-mix.sh issue/10-after 10 --temp conflict/10-qa2 --target qa
  else skip 1; fi
  unset NO_FETCH
  # 커밋 전 막기 (#343) — 작업 폴더 전용 commit-msg 훅 · start.sh 요약 끝 닫는 키워드 거부
  git checkout -q prod; git worktree add -q --no-track -b issue/11-hook "$W/mx/wt11" prod && ( . "$R/scripts/gh-lib.sh" && gh_install_commit_hook "$W/mx/wt11" ) \
    || { bad "훅 시험 준비 실패"; cd "$HERE"; return; }
  echo x >> "$W/mx/wt11/docs/a.md"; git -C "$W/mx/wt11" add -A
  check "훅 — 공동 작성자 줄이 든 커밋은 거부(사유 출력)" 1 "서명 줄" "" -- git -C "$W/mx/wt11" commit -q -m "$(printf '#11 수정\n\nCo-Authored-By: x <x@x>')"
  check "훅 — 서명 줄 없는 커밋은 그대로" 0 "" "서명 줄" -- git -C "$W/mx/wt11" commit -q -m "#11 정상 커밋"
  echo y >> "$R/docs/a.md"; git -C "$R" add -A
  check "훅 — 원래 레포 폴더는 건드리지 않음(서명 줄도 통과)" 0 "" "서명 줄" -- git -C "$R" commit -q -m "$(printf '#0 시험\n\nCo-Authored-By: x <x@x>')"
  git -C "$R" reset -q --hard HEAD~1
  check "start.sh — 요약이 …-fix 로 끝나면 거부" 1 "닫는 키워드(fix)" "" -- bash scripts/start.sh 12 test-judge-fix
  check "start.sh — 요약이 …-fixes 로 끝나도 거부" 1 "닫는 키워드(fixes)" "" -- bash scripts/start.sh 12 bug-fixes
  cd "$HERE" || true
}

# ============================================================ release
mkgh() {   # 가짜 gh — 로그인 · 권한 · Release 모두 성공으로 답한다
  mkdir -p "$W/stub"
  cat > "$W/stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-$3" ;;
  "release view") n="$(printf '%s ' "$@" | grep -oE 'board-demo-[a-z.-]+\.(jar|tar\.gz)' | head -1)"; wc -c < "$STUB_OUT/$n" | tr -d ' ' ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$W/stub/gh"
}
t_release() {
  echo "[release] 빌드 → 태그 → Release (가짜 gh)"
  mkgh; mkrepo rl || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rl/work" PATHBAK="$PATH"
  export PATH="$(cd "$W/stub" && pwd):$PATH" STUB_OUT="$W/rl/work/build/qas"
  cd "$R" || return
  # qa: #7 정상 → 빌드 실패 커밋(#8 이 A.java 를 깨뜨림)
  git checkout -q qa; echo '// ok' >> frontend/src/main.ts; git commit -qam "#7 좋은 변경"
  printf '#!/bin/sh\necho "backend/src/main/java/A.java:1: error: broken"\nexit 1\n' > backend/gradlew
  echo 'broken' >> backend/src/main/java/A.java; git commit -qam "#8 깨뜨림"; git push -q origin qa
  local before; before="$(git ls-remote --tags origin | wc -l | tr -d ' ')"
  check "빌드 실패 → 종료 코드 1 · 태그 안 만듦 · 이슈 번호 표시" 1 "A.java ← #8" "태그 생성" -- bash scripts/release.sh QAS 20261204
  [ "$(git ls-remote --tags origin | wc -l | tr -d ' ')" = "$before" ] && ok "원격 태그 수 그대로" || bad "빌드 실패인데 태그가 생김"
  [ -z "$(git tag -l 'QAS-20261204-*')" ] && ok "로컬 태그도 없음" || bad "로컬 태그가 생김"
  # 고침 → 성공
  printf '#!/bin/sh\nmkdir -p build/libs; echo jar > build/libs/b.jar; exit 0\n' > backend/gradlew
  git commit -qam "#9 고침"; git push -q origin qa
  check "빌드 성공 → 태그 → Release" 0 "완료: QAS-20261204-01" "" -- bash scripts/release.sh QAS 20261204
  git ls-remote --tags origin | grep -q 'refs/tags/QAS-20261204-01$' && ok "태그 QAS-20261204-01 이 원격에 있음" || bad "태그가 없음"
  grep -q "commit=$(git rev-parse origin/qa)" build/qas/build-info.txt && ok "빌드한 커밋 = 태그 커밋(qa 최신)" || bad "빌드 커밋이 다름"
  grep -q 'ref=QAS-20261204-01' build/qas/build-info.txt && ok "build-info 의 ref = 태그 이름" || bad "build-info ref 가 태그와 다름"
  # next-tag --commit: 빌드 뒤 qa 가 움직이면 태그하지 않음
  local old; old="$(git rev-parse origin/qa)"; git commit -q --allow-empty -m "#10 더"; git push -q origin qa
  check "빌드 뒤 qa 가 움직이면 태그하지 않음" 1 "움직였습니다" "" -- bash scripts/next-tag.sh QAS 20261205 --create --commit "$old" -m x
  export PATH="$PATHBAK"; unset STUB_OUT
  cd "$HERE" || true
}

# release.sh PROD — AI 도구 변경은 범위 밖으로 보지 않음 (#327 · 지침 3.4-7) — 실제 git · 가짜 gh
t_releasetool() {
  echo "[release] PROD 범위 확인 — AI 도구 변경은 범위 밖으로 보지 않음 (#327)"
  mkrepo rt || { bad "시험 레포 준비 실패"; return; }
  local R="$W/rt/work" stub="$W/rt/stub" s71 s73 PATHBAK="$PATH"
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr list") cat "$STUB_PRS" ;;
  "issue view") echo "제목-$3" ;;
  *) exit 0 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$R" || exit 1
    git checkout -q prod
    echo a71 >> backend/src/main/java/A.java; git commit -qam "#71 앱 변경"; s71="$(git rev-parse HEAD)"
    git tag -a QAS-20261215-01 -m q; git push -q origin prod QAS-20261215-01 || exit 1
    echo d70 >> docs/a.md; git commit -qam "#70 도구 문서"
    echo d73 >> docs/a.md; git commit -qam "#73 도구 문서 둘"; s73="$(git rev-parse HEAD)"
    git push -q origin prod || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/rt/prs.tsv"
    printf '5\tissue/71-app\t%s\tMERGED\n' "$s71" > "$STUB_PRS"
    check "PROD — #70 · #73(AI 도구 변경)이 prod 에 있어도 범위 밖 오류 없음 · 따로 표시" 0 "AI 도구 변경 · 릴리스 없이 반영: #70 #73" "범위 밖 이슈" -- bash scripts/release.sh PROD 71 20261215 --dry-run
    printf '5\tissue/71-app\t%s\tMERGED\n6\tissue/73-doc\t%s\tMERGED\n' "$s71" "$s73" > "$STUB_PRS"
    check "PROD — 범위에 넣은 AI 도구 변경은 최신 검수 포함 확인 생략" 0 "#73: AI 도구 변경 — 최신 검수 포함 확인 생략" "들어 있지 않았습니다" -- bash scripts/release.sh PROD 71 73 20261215 --dry-run
    echo a72 >> backend/src/main/java/A.java; git commit -qam "#72 앱 변경(범위 밖)"; git push -q origin prod
    printf '5\tissue/71-app\t%s\tMERGED\n' "$s71" > "$STUB_PRS"
    check "PROD — 앱 변경 이슈(#72)가 범위 밖이면 지금처럼 멈춤" 1 "범위 밖 이슈 #72" "" -- bash scripts/release.sh PROD 71 20261215 --dry-run
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rt/pass"
  ) || { bad "release PROD AI 도구 변경 시험"; return; }
  PASS="$(cat "$W/rt/pass")"
}

# ============================================================ brief
t_brief() {
  echo "[brief] 브리핑 참고 줄 — prod 머지 · PROD 태그 없음"
  mkrepo br || { bad "시험 레포 준비 실패"; return; }
  local R="$W/br/work"; cd "$R" || return
  # shellcheck disable=SC1091
  . scripts/gh-lib.sh 2>/dev/null || { bad "gh-lib.sh 를 불러오지 못함"; return; }
  check "PROD 태그가 아직 없으면 아무것도 안 나옴" 0 "" "#" -- gh_prod_untagged
  git checkout -q prod; git tag -a PROD-20261201-01 -m p; git push -q origin PROD-20261201-01
  check "태그 이후 prod 머지 없음 → 안 나옴" 0 "" "#" -- gh_prod_untagged
  git commit -q --allow-empty -m "#12 다른 변경"; git commit -q --allow-empty -m "#5 변경"; git commit -q --allow-empty -m "#12 추가"; git commit -q --allow-empty -m "머지 아님 제목"
  git push -q origin prod
  check "태그 없는 이슈 → #5 #12 (번호순 · 중복 한 번)" 0 "#5 #12" "" -- gh_prod_untagged
  [ "$OUT" = "#5 #12" ] && ok "출력이 정확히 「#5 #12」" || bad "출력이 다름: $OUT"
  git tag -a PROD-20261202-01 -m p; git push -q origin PROD-20261202-01
  check "새 PROD 태그가 만들어지면 다시 안 나옴" 0 "" "#" -- gh_prod_untagged
  cd "$HERE" || true
}

t_approval() {
  echo "[brief] 브리핑 대상과 승인 · 머지 연결"
  mkrepo approval || { bad "승인 시험 레포 준비 실패"; return; }
  local work="$W/approval/work" stub="$W/approval/stub" sha other
  sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  other=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/test/sample") echo maintain ;;
  "api repos/test/sample/pulls/43/reviews")
    [[ " $* " == *" event=APPROVE "* && " $* " == *" commit_id=$STUB_HEAD "* ]] || exit 1
    echo "리뷰 SHA 확인" >&2 ;;
  "pr view")
    [ "$3" = 43 ] || exit 1
    case "$*" in
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_HEAD" ;;
      *) printf '%s\t%s\tauthor\tissue/41-demo\t%s\tfalse\t제목\n' "${STUB_STATE:-OPEN}" "${STUB_BASE:-qa}" "$STUB_HEAD" ;;
    esac ;;
  "pr merge")
    [[ " $* " == *" --match-head-commit $STUB_HEAD "* ]] || exit 1 ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH" STUB_HEAD="$sha"
    check "동일 PR · HEAD → 승인 · 머지" 0 "머지 완료" "" -- bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    printf '%s' "$OUT" | grep -qF "다음: QAS 릴리스는 「검수 릴리스 만들어줘」 요청 시" && printf '%s' "$OUT" | grep -qF "bash scripts/start.sh next 41 prod-pr" && ok "qa 머지 뒤 「다음:」 — QAS 릴리스(요청 시) · next 41 prod-pr (#292)" || bad "qa 머지 뒤 「다음:」 안내 없음" "$OUT"
    check "다른 HEAD → 승인 전 중단" 1 "다시 브리핑" "리뷰 SHA 확인" -- bash scripts/review.sh approve qa pr:43 --head "$other" --merge
    fcheck "브리핑 PR 대신 다른 PR 탐색 금지" 1 "다시 브리핑" "리뷰 SHA 확인" -- env STUB_STATE=CLOSED bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    fcheck "대상 브랜치 변경 → 승인 전 중단" 1 "다시 브리핑" "리뷰 SHA 확인" -- env STUB_BASE=prod bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    fcheck "브리핑 없이 이슈 번호 승인 금지" 2 "브리핑의 승인 대상" "" -- bash scripts/review.sh approve qa 41 --merge
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/approval/pass"
  ) || { bad "브리핑 대상과 승인 · 머지 연결"; return; }
  PASS="$(cat "$W/approval/pass")"
}

# prod 머지가 이슈 작업 폴더 · 브랜치를 건드리지 않는지 (#243) — 실제 worktree · 가짜 gh (머지 인자를 log 에 남김)
t_prodmerge() {
  echo "[brief] prod 머지 — 이슈 작업 폴더 · 브랜치를 남김 (#243)"
  mkrepo pm || { bad "prod 머지 시험 레포 준비 실패"; return; }
  local work="$W/pm/work" stub="$W/pm/stub" sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  mkdir -p "$stub"
  cat > "$stub/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/test/sample") echo maintain ;;
  "api repos/test/sample/pulls/43/reviews") exit 0 ;;
  "pr view")
    case "$*" in
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_HEAD" ;;
      *) printf 'OPEN\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "${STUB_BASE:-prod}" "${STUB_HR:-issue/41-demo}" "$STUB_HEAD" ;;
    esac ;;
  "pr merge") echo "MERGE $*" >> "$STUB_LOG" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
EOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git worktree add -q -b issue/41-demo "$W/pm/ax-wt/41" prod || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH" STUB_HEAD="$sha" STUB_LOG="$W/pm/log"
    : > "$STUB_LOG"
    fcheck "prod 머지 --dry-run — 「작업 폴더 정리 예정」 없음" 0 "[--dry-run] #41 → prod (PR #43)" "작업 폴더 정리 예정" -- bash scripts/review.sh approve prod pr:43 --head "$sha" --merge --dry-run
    check "prod 머지 — 작업 폴더가 열려 있어도 머지 · 남김 안내" 0 "이슈 브랜치 · 작업 폴더는 남김" "소스 브랜치" -- bash scripts/review.sh approve prod pr:43 --head "$sha" --merge
    printf '%s' "$OUT" | grep -qF "다음: PROD 릴리스는 「운영 릴리스 만들어줘」 요청 시" && printf '%s' "$OUT" | grep -qF "배포 완료 처리" && printf '%s' "$OUT" | grep -qF "bash scripts/start.sh next 41 close" && ok "prod 머지 뒤 「다음:」 — PROD 릴리스(요청 시) · 배포 완료 처리 · next 41 close (#292)" || bad "prod 머지 뒤 「다음:」 안내 없음" "$OUT"
    grep -q '^MERGE ' "$STUB_LOG" && ! grep -q -- '--delete-branch' "$STUB_LOG" && ok "머지 호출에 --delete-branch 없음" || bad "머지 인자 이상" "$(cat "$STUB_LOG")"
    grep '^MERGE ' "$STUB_LOG" | grep -q -- '--subject Merge PR #43 → prod' && ! grep '^MERGE ' "$STUB_LOG" | grep -q 'issue/41' \
      && ok "머지 메시지 — 브랜치 이름 없이 「Merge PR #43 → prod」 (#343)" || bad "머지 메시지에 브랜치 이름이 있거나 --subject 없음" "$(cat "$STUB_LOG")"
    [ -d "$W/pm/ax-wt/41" ] && git rev-parse --verify --quiet refs/heads/issue/41-demo >/dev/null && git worktree list | grep -q 'ax-wt/41' \
      && ok "머지 뒤 작업 폴더 · 로컬 브랜치 · worktree 등록이 그대로" || bad "작업 폴더 · 브랜치가 사라짐" "$(git worktree list)"
    if F; then
    echo wip > "$W/pm/ax-wt/41/wip.txt"; : > "$STUB_LOG"
    check "미커밋 변경 — 경고만 하고 머지 (종료 0)" 0 "주의: issue/41-demo 의 작업 폴더에 미커밋 변경이 있음" "" -- bash scripts/review.sh approve prod pr:43 --head "$sha" --merge
    printf '%s' "$OUT" | grep -qF "머지 완료 → prod" && grep -q '^MERGE ' "$STUB_LOG" && [ -f "$W/pm/ax-wt/41/wip.txt" ] \
      && ok "미커밋 변경 — 머지됨 · 파일 그대로" || bad "미커밋 경고 뒤 머지 안 됨" "$OUT"
    else skip 2; fi
    fcheck "qa 머지에는 미커밋 경고 없음 (prod 만)" 0 "머지 완료 → qa" "주의: issue/41-demo" -- env STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    # conflict/ 는 #100 그대로 — 체크아웃돼 있으면 멈춤 · 없으면 브랜치 삭제 켬
    git worktree add -q -b conflict/41-qa "$W/pm/ax-wt/c41" prod || exit 1
    : > "$STUB_LOG"
    check "conflict/ 가 작업 폴더에 체크아웃 — 머지하지 않고 멈춤 (회귀 #100)" 1 "conflict/41-qa 가 작업 폴더에 체크아웃돼 있음" "" -- env STUB_HR=conflict/41-qa STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    [ ! -s "$STUB_LOG" ] && ok "conflict/ 체크아웃 — 머지 호출 없음" || bad "멈춰야 하는데 머지됨" "$(cat "$STUB_LOG")"
    fcheck "conflict/ --dry-run 도 같은 판단으로 멈춤" 1 "체크아웃돼 있음" "" -- env STUB_HR=conflict/41-qa STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$sha" --merge --dry-run
    if F; then
    git worktree remove "$W/pm/ax-wt/c41" || exit 1
    check "conflict/ 체크아웃 없음 — 브랜치 삭제 켜고 머지" 0 "소스 브랜치 conflict/41-qa 삭제" "" -- env STUB_HR=conflict/41-qa STUB_BASE=qa bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    grep -q -- '--delete-branch' "$STUB_LOG" && ok "conflict/ 머지 — --delete-branch 켬" || bad "conflict/ 머지에 브랜치 삭제 없음" "$(cat "$STUB_LOG")"
    else skip 2; fi
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/pm/pass"
  ) || { bad "prod 머지 — 작업 폴더 · 브랜치 남김"; return; }
  PASS="$(cat "$W/pm/pass")"
}


# prod 충돌 표시 (#282) — 실제 레포에서 prod 를 앞서 나가게 만든 뒤 카드 확인 · 가짜 gh
t_prodconf() {
  echo "[brief] 카드의 prod 충돌 표시 (#282)"
  mkrepo pc || { bad "prod 충돌 시험 레포 준비 실패"; return; }
  local d="$W/pc" work="$W/pc/work" stub="$W/pc/stub" sc sd sq
  mkdir -p "$stub"
  branch "$work" issue/50-x prod docs/a.md "#50 문서 변경" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/51-y prod frontend/src/main.ts "#51 화면 변경" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/53-q prod docs/a.md "#53 문서 변경" || { bad "시험 브랜치 준비 실패"; return; }
  sc="$(git -C "$work" rev-parse origin/issue/50-x)"; sd="$(git -C "$work" rev-parse origin/issue/51-y)"; sq="$(git -C "$work" rev-parse origin/issue/53-q)"
  # prod 가 먼저 앞서 나감 — 50 · 53 과 같은 파일의 같은 자리를 다르게 고침
  ( cd "$work" && git checkout -q prod && echo "// prod 먼저" >> docs/a.md && git add -A && git commit -qm "#49 prod 먼저" && git push -q origin prod ) || { bad "prod 앞서가기 실패"; return; }
  cat > "$stub/gh" <<STUBEOF
#!/usr/bin/env bash
pr() { # pr <대상> <번호> <머리> <SHA> <mergeable>
  printf '@@@@PR %s %s\ntitle=#%s 제목\nauthor=dev1\ndate=12/14\nhead=%s\nsha=%s\nmg=%s\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/%s\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=빌드 확인: 성공\nhold=\ncommits=변경\nfile=docs/a.md\n' "\$1" "\$2" "\$2" "\$3" "\$4" "\$5" "\$2"
}
case "\$1 \$2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "\$*" in
      *pullRequests*)
        pr prod 50 issue/50-x $sc MERGEABLE
        pr prod 51 issue/51-y $sd MERGEABLE
        pr prod 52 issue/52-z cccccccccccccccccccccccccccccccccccccccc MERGEABLE
        pr qa 53 issue/53-q $sq MERGEABLE ;;
    esac ;;
  "pr diff") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git config url."$d/origin.git".insteadOf https://github.com/test/sample.git
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    check "정상 — 충돌 없는 prod PR 은 prod 충돌 줄이 없고 승인 권장" 0 "🟢 승인 권장" "prod 충돌" -- bash scripts/review.sh brief prod pr:51 --dialog questions
    check "예외 — 충돌하는 prod PR: ⚠ prod 충돌 · 승인 권장 아님" 0 "⚠ prod 충돌" "승인 권장" -- bash scripts/review.sh brief prod pr:50 --dialog questions
    printf '%s' "$OUT" | grep -qF "3.15-5" && printf '%s' "$OUT" | grep -qF "🔴 보류" && ok "충돌 카드에 다음 할 일(3.15-5) · 🔴 보류" || bad "충돌 카드 내용이 다름" "$OUT"
    check "경계 — 확인 못 함(커밋 없음) → 「확인 못 함」 · 승인 권장 아님" 0 "prod 충돌 확인 못 함" "승인 권장" -- bash scripts/review.sh brief prod pr:52 --dialog questions
    check "qa PR — 충돌 예고만(🟡) · 보류 아님" 0 "⚠ prod 충돌 예상" "🔴" -- bash scripts/review.sh brief qa pr:53 --dialog questions
    check "예외 — 없어진 mobile 형식은 인자 오류(종료 2)" 2 "알 수 없는 인자" "" -- bash scripts/review.sh brief --dialog mob"ile"
    check "경계 — --dialog 만 주면 기본 questions 형식" 0 "\"questions\"" "requestedSchema" -- bash scripts/review.sh brief qa pr:53 --dialog
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$d/pass"
  ) || { bad "prod 충돌 표시"; return; }
  PASS="$(cat "$d/pass")"
}

# AI 도구 변경 (#327 · 지침 3.4-7) — 판정 · pr.sh qa+prod · 한 카드 승인 · 카드 · prod 머지 조건 (실제 git · 가짜 gh)
t_toolchg() {
  echo "[brief] AI 도구 변경 (#327) — 판정 · qa+prod · 한 카드 승인 · 카드 · 일반 이슈는 그대로"
  mkrepo tc || { bad "AI 도구 변경 시험 레포 준비 실패"; return; }
  local work="$W/tc/work" stub="$W/tc/stub" lib j st sg sa
  lib="$work/scripts/gh-lib.sh"; mkdir -p "$stub"
  # 판정 함수
  check "판정 — AGENTS · README · docs · scripts 만이면 AI 도구 변경" 0 "" "" -- bash -c ". '$lib'; printf 'AGENTS.md\nREADME.md\ndocs/a.md\nscripts/pr.sh\n' | tool_only_files"
  check "판정 — scripts/build.sh 는 일반 이슈 (이유 출력)" 1 "scripts/build.sh 는 산출물을 만든다" "" -- bash -c ". '$lib'; tool_only_files < <(printf 'docs/a.md\nscripts/build.sh\n'); rc=\$?; echo \"\$TOOL_WHY\"; exit \$rc"
  check "판정 — 앱 파일이 섞이면 일반 이슈 (이유에 파일 이름)" 1 "backend/src/main/java/A.java" "" -- bash -c ". '$lib'; tool_only_files < <(printf 'docs/a.md\nbackend/src/main/java/A.java\n'); rc=\$?; echo \"\$TOOL_WHY\"; exit \$rc"
  fcheck "판정 — 바뀐 파일이 없으면 일반 이슈" 1 "" "" -- bash -c ". '$lib'; tool_only_files < /dev/null"
  # 시험용 브랜치 — 도구(문서만 · 문서 + 스크립트) · 일반(앱 파일)
  branch "$work" issue/60-doc prod docs/a.md "#60 문서" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/61-scr prod scripts/x.sh "#61 스크립트" || { bad "시험 브랜치 준비 실패"; return; }
  branch "$work" issue/62-app prod backend/src/main/java/A.java "#62 앱" || { bad "시험 브랜치 준비 실패"; return; }
  # pr.sh — qa+prod
  (
    cd "$work" || exit 1
    check "pr.sh qa+prod — 일반 이슈(앱 파일)는 이유를 출력하고 거부" 1 "qa+prod 를 쓸 수 없음" "PR #" -- bash scripts/pr.sh issue/62-app 62 qa+prod --dry-run
    printf '%s' "$OUT" | grep -qF "backend/src/main/java/A.java" && ok "거부 이유에 앱 파일 이름" || bad "거부 이유에 파일 이름 없음" "$OUT"
    check "pr.sh qa+prod — AI 도구 변경이면 qa · prod 를 차례로(--dry-run) · prod ① 생략 문구" 0 "prod 사전 확인: AI 도구 변경 — 최신 QAS 포함 확인 생략" "최신 검수 QAS" -- bash scripts/pr.sh issue/60-doc 60 qa+prod --dry-run
    printf '%s' "$OUT" | grep -qF "→ qa" && printf '%s' "$OUT" | grep -qF "→ prod" && ok "qa PR · prod PR 둘 다 계획에 나옴" || bad "qa · prod 계획이 안 나옴" "$OUT"
    check "pr.sh prod — 일반 이슈는 지금처럼 QAS 태그 확인(원격에 QAS- 없음 → 멈춤)" 1 "QAS- 태그가 없습니다" "AI 도구 변경" -- bash scripts/pr.sh issue/62-app 62 prod --dry-run
    check "pr.sh prod — AI 도구 변경은 QAS 없이 통과(--dry-run)" 0 "AI 도구 변경 — 최신 QAS 포함 확인 생략" "QAS- 태그가 없습니다" -- bash scripts/pr.sh issue/60-doc 60 prod --dry-run
    check "pr.sh --tests — (예외 #334) 손으로 쓰는 --tests 는 없어짐" 2 "--tests 는 없어졌습니다" "" -- bash scripts/pr.sh issue/61-scr 61 prod --dry-run --tests "통과 3 · 실패 0"
    check "scripts/ 를 바꾼 AI 도구 변경 — (정상 #334) --dry-run 은 시험을 돌리지 않고 그 사실을 표시" 0 "스크립트 시험을 돌리지 않음" "" -- bash scripts/pr.sh issue/61-scr 61 prod --dry-run
    check "scripts/ 를 바꾼 AI 도구 변경 — (정상 #334) 도구가 만든 줄이 본문에 들어감" 0 "- 스크립트 시험: brief 통과 3 · 실패 0 · 새 실패 0 (기준 prod abcdef1)" "" -- env TOOL_TEST_LINES="스크립트 시험: brief 통과 3 · 실패 0 · 새 실패 0 (기준 prod abcdef1)" bash scripts/pr.sh issue/61-scr 61 prod --dry-run
    check "문서만 바꾼 AI 도구 변경 — (회귀 #334) 시험 줄 없음" 0 "AI 도구 변경 — 최신 QAS 포함 확인 생략" "스크립트 시험" -- bash scripts/pr.sh issue/60-doc 60 prod --dry-run
    check "tool-tests.sh — (정상 #334) 이슈 브랜치와 기준에서 돌려 형식대로 한 줄 · 새 실패 0" 0 " 새 실패 0 (기준 prod " "" -- bash scripts/tool-tests.sh issue/61-scr --bundles wiki
    printf '%s' "$OUT" | grep -qE '^스크립트 시험: wiki 통과 [1-9][0-9]* · 실패 0 · 새 실패 0 \(기준 prod [0-9a-f]{7,40}\)$' && ok "tool-tests.sh 출력이 tool_tests_ok 형식과 같음" || bad "tool-tests.sh 출력 형식 이상" "$OUT"
    check "tool-tests.sh — (예외 #334) 알 수 없는 묶음은 거절" 2 "알 수 없는 묶음" "" -- bash scripts/tool-tests.sh issue/61-scr --bundles zzz
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tc/pass1"
  ) || { bad "pr.sh qa+prod 시험"; return; }
  PASS="$(cat "$W/tc/pass1")"
  # 한 카드 승인 — 가짜 gh: PR 43(qa) · 44(prod) 가 같은 이슈 브랜치
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api repos/"*"/pulls/"*"/reviews") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "pr view")
    n="$3"; case "$n" in 43) base=qa; st="${STUB_QST:-OPEN}" ;; 44) base=prod; st="${STUB_PST:-OPEN}" ;; *) exit 1 ;; esac
    case "$*" in
      *"--json body"*) printf '%s\n' "${STUB_BODY:-}" ;;
      *mergeable,headRefOid*) printf 'MERGEABLE\t%s\n' "$STUB_SHA" ;;
      *author*) printf '%s\t%s\tauthor\t%s\t%s\tfalse\t제목\n' "$st" "$base" "$STUB_HR" "$STUB_SHA" ;;
      *) printf '%s\t%s\t%s\t%s\tfalse\n' "$st" "$base" "$STUB_HR" "$STUB_SHA" ;;
    esac ;;
  "pr merge") [ "$3" = 44 ] && [ "${STUB_FAIL_PROD:-0}" = 1 ] && exit 1; echo "MERGE $3" >> "$STUB_LOG" ;;
  "issue comment") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_LOG="$W/tc/log"
    shaD="$(git rev-parse origin/issue/60-doc)"; shaS="$(git rev-parse origin/issue/61-scr)"; shaA="$(git rev-parse origin/issue/62-app)"
    : > "$STUB_LOG"
    check "qa+prod 승인 — 일반 이슈(앱 파일)는 아무것도 머지하지 않음" 1 "AI 도구 변경이 아님" "" -- env STUB_HR=issue/62-app STUB_SHA="$shaA" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaA" --head "$shaA" --merge
    [ ! -s "$STUB_LOG" ] && ok "일반 이슈 — 머지 호출 없음" || bad "일반 이슈인데 머지됨" "$(cat "$STUB_LOG")"
    check "qa+prod 승인 — --head 가 하나면 인자 오류" 2 "카드의 값 둘" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --merge
    check "qa+prod 승인 — 문서만: qa → prod 차례로 머지 · 릴리스 없음" 0 "qa + prod 머지 완료 — 릴리스 없음" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --head "$shaD" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 43 MERGE 44 " ] && ok "머지 순서 qa(43) → prod(44)" || bad "머지 순서가 다름" "$(cat "$STUB_LOG")"
    printf '%s' "$OUT" | grep -qF "issues.sh tool-done 60" && printf '%s' "$OUT" | grep -qF "AI 도구 변경 — PROD 릴리스 없음" && ok "prod 머지 뒤 「다음:」 — tool-done · PROD 릴리스 없음" || bad "다음 안내가 다름" "$OUT"
    : > "$STUB_LOG"
    check "qa+prod 승인 — scripts/ 를 바꿨는데 시험 줄 없음 → 머지하지 않음 (prod 머지 조건)" 1 "스크립트 시험 통과 결과가 없거나 실패" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 혼입 검사: 통과" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    check "qa+prod 승인 — (예외 #334) 손으로 쓴 문장(#321 PR 줄 같은 것)은 통과로 보지 않음 → 머지하지 않음" 1 "형식이 아닌 줄" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 스크립트 시험: …같은 1건만 실패 · 이번 변경으로 새 실패 없음(… 2건 통과)" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    check "qa+prod 승인 — (예외 #334) 새 실패 1 이면 머지하지 않음" 1 "새 실패 1" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 스크립트 시험: brief 통과 10 · 실패 2 · 새 실패 1 (기준 prod ea9a0c2)" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    [ ! -s "$STUB_LOG" ] && ok "시험 없음 · 실패 — 머지 호출 없음" || bad "시험 결과가 없는데 머지됨" "$(cat "$STUB_LOG")"
    check "단독 prod 승인도 같은 조건 — scripts/ 변경 + 시험 줄 없음 → 거부" 1 "스크립트 시험 통과 결과가 없거나 실패" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="" bash scripts/review.sh approve prod pr:44 --head "$shaS" --merge
    check "qa+prod 승인 — 시험 통과 줄이 있으면 머지" 0 "qa + prod 머지 완료" "" -- env STUB_HR=issue/61-scr STUB_SHA="$shaS" STUB_BODY="- 스크립트 시험: brief 통과 10 · 실패 2 · 새 실패 0 (기준 prod ea9a0c2)" bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaS" --head "$shaS" --merge
    : > "$STUB_LOG"
    check "qa 머지 뒤 prod 실패 → 멈추고 「qa 만 들어간 상태」 보고" 1 "qa 만 들어간 상태" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" STUB_FAIL_PROD=1 bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --head "$shaD" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 43 " ] && ok "qa 만 머지됨(prod 호출은 실패)" || bad "머지 기록이 다름" "$(cat "$STUB_LOG")"
    : > "$STUB_LOG"
    check "다시 실행 — qa 가 이미 머지됐으면 prod 만 진행" 0 "qa PR #43 은 이미 머지됨 — prod 만 진행" "" -- env STUB_HR=issue/60-doc STUB_SHA="$shaD" STUB_QST=MERGED bash scripts/review.sh approve qa+prod pr:43 pr:44 --head "$shaD" --head "$shaD" --merge
    [ "$(tr '\n' ' ' < "$STUB_LOG")" = "MERGE 44 " ] && ok "다시 실행 — prod(44) 만 머지" || bad "다시 실행 기록이 다름" "$(cat "$STUB_LOG")"
    : > "$STUB_LOG"
    check "일반 이슈 단독 qa 승인 — 지금 문구 그대로(QAS 릴리스 · next prod-pr)" 0 "bash scripts/start.sh next 62 prod-pr" "AI 도구 변경" -- env STUB_HR=issue/62-app STUB_SHA="$shaA" bash scripts/review.sh approve qa pr:43 --head "$shaA" --merge
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tc/pass2"
  ) || { bad "qa+prod 승인 시험"; return; }
  PASS="$(cat "$W/tc/pass2")"
  # 브리핑 카드 — qa PR · prod PR 이 같은 이슈 브랜치이고 파일이 모두 AI 도구 파일이면 카드 한 장 (가짜 graphql)
  cat > "$stub/gh" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "$*" in
      *pullRequests*) cat "$STUB_PRS" ;;
      *issueOrPullRequest*) if [ -n "${STUB_ISS:-}" ]; then cat "$STUB_ISS"; else printf '@@@@ISS 60\nititle=문서 정리\n@@\n## 배경\n문서를 정리한다. 둘째.\n@@@@ISS 62\nititle=앱 변경\n@@\n## 배경\n앱을 바꾼다.\n'
      fi ;;
    esac ;;
  "pr diff") exit 0 ;;
  *) exit 1 ;;
esac
STUBEOF
  chmod +x "$stub/gh"
  pr_kv() {   # pr_kv <대상> <PR> <브랜치> <SHA> <시험 줄> <파일…>
    local t="$1" n="$2" hr="$3" s="$4" tl="$5"; shift 5
    printf '@@@@PR %s %s\ntitle=#60 제목\nauthor=dev\ndate=12/15\nhead=%s\nsha=%s\nmg=MERGEABLE\ndraft=false\nadd=1\ndel=0\nurl=https://github.com/test/sample/pull/%s\ndemo=false\nmix=혼입 검사: 통과\nsec=보안 검사: 통과 · 실패 0건 · 확인 0건\nbuild=\ntests=%s\nhold=\ncommits=변경\n' "$t" "$n" "$hr" "$s" "$n" "$tl"
    local f; for f in "$@"; do printf 'file=%s\n' "$f"; done
  }
  (
    cd "$work" || exit 1
    export PATH="$stub:$PATH" STUB_PRS="$W/tc/prs.txt"
    sd="$(git rev-parse origin/issue/60-doc)"; sa="$(git rev-parse origin/issue/62-app)"
    { pr_kv qa 43 issue/60-doc "$sd" "" docs/a.md; pr_kv prod 44 issue/60-doc "$sd" "" docs/a.md; } > "$STUB_PRS"
    check "카드 — qa PR + prod PR(AI 도구 변경)이 카드 한 장 · 승인 대상에 PR · SHA 둘" 0 "승인 대상 qa+prod · qa PR #43 · HEAD $sd · prod PR #44 · HEAD $sd" "" -- bash scripts/review.sh brief --dialog questions
    [ "$(printf '%s\n' "$OUT" | grep -c '^{"questions"')" = 1 ] && ok "카드 — 선택 창 하나(prod 카드는 합쳐짐)" || bad "카드 수가 다름" "$OUT"
    check "카드 — 표에도 qa + prod 안내 · prod 카드 없음" 0 "qa + prod 한 카드" "prod · 운영 범위 지정 (1건" -- bash scripts/review.sh brief
    { pr_kv qa 43 issue/62-app "$sa" "" backend/src/main/java/A.java; pr_kv prod 44 issue/62-app "$sa" "" backend/src/main/java/A.java; } > "$STUB_PRS"
    check "카드 — 일반 이슈는 qa 카드 · prod 카드 따로(지금과 같음)" 0 "승인 대상 prod · PR #44 · HEAD $sa" "qa+prod" -- bash scripts/review.sh brief --dialog questions
    [ "$(printf '%s\n' "$OUT" | grep -o '"question":' | wc -l | tr -d " ")" = 2 ] && ok "일반 이슈 — 선택 창 둘" || bad "일반 이슈 카드 수가 다름" "$OUT"
    { pr_kv qa 43 issue/61-scr "$sd" "" scripts/x.sh; pr_kv prod 44 issue/61-scr "$sd" "" scripts/x.sh; } > "$STUB_PRS"
    check "카드 — scripts/ 변경 + 시험 줄 없음 → 🔴 보류 · 이유" 0 "🔴 보류" "" -- bash scripts/review.sh brief
    printf '%s' "$OUT" | grep -qF "새 실패 0 이 아님" && ok "카드 — 시험 결과 없음을 확인 칸에 표시" || bad "시험 결과 경고가 없음" "$OUT"
    { pr_kv qa 43 issue/61-scr "$sd" "" scripts/x.sh; pr_kv prod 44 issue/61-scr "$sd" "스크립트 시험: brief 통과 10 · 실패 2 · 새 실패 0 (기준 prod ea9a0c2)" scripts/x.sh; } > "$STUB_PRS"
    check "카드 — 시험 통과 줄이 prod PR 본문에 있으면 🟢" 0 "✅ 스크립트 시험: brief 통과 10 · 실패 2 · 새 실패 0 (기준 prod ea9a0c2)" "새 실패 0 이 아님" -- bash scripts/review.sh brief
    # 카드 배경 (#376) — 표 기호 · 번호 · 글머리를 떼고 글만 (표의 배경 줄 · 선택 창 카드)
    export STUB_ISS="$W/tc/iss-bg.txt"
    { pr_kv qa 43 issue/60-doc "$sd" "" docs/a.md; pr_kv prod 44 issue/60-doc "$sd" "" docs/a.md; } > "$STUB_PRS"
    bgiss() { { printf '@@@@ISS 60\nititle=배경 시험\n@@\n'; printf '%s\n' "$@"; } > "$STUB_ISS"; }
    bgiss '## 배경' '' '| # | 내용 |' '|---|---|' '| 1 | 가 · `나` 다\|라 |' '| 2 | - 마 |' '' '## 범위' '- 아님'
    check "카드 배경 — (정상 #376) 표: 머리 · 구분 줄 · 번호 칸 없이 내용 칸만 · 「 · 」 · 코드 표기 · 칸 안 | 는 그대로" 0 '| ↳ 배경 | 가 · `나` 다\|라 마 | | |' "" -- bash scripts/review.sh brief
    check "카드 배경 — (정상 #376) 선택 창 카드도 표 기호 없음" 0 "↳ 배경   가 · 나 다|라 마" "| 내용 |" -- bash scripts/review.sh brief --dialog questions
    bgiss '## 배경' '' '문장 배경이다. 둘째 문장 2.0 - 그대로.' '' '## 범위'
    check "카드 배경 — (정상 #376) 문장은 지금과 같음" 0 '| ↳ 배경 | 문장 배경이다. 둘째 문장 2.0 - 그대로. | | |' "" -- bash scripts/review.sh brief
    bgiss '1. 첫 항목 글' '2) 둘째 항목' '3. 셋째 항목'
    check "카드 배경 — (회귀 #376) 「## 배경」 없는 번호 목록 → 「1.」 이 아니라 첫 항목 글(앞 2줄)" 0 '| ↳ 배경 | 첫 항목 글 둘째 항목 | | |' "" -- bash scripts/review.sh brief
    check "카드 배경 — (회귀 #376) 선택 창의 첫 문장이 「1.」 만이 아님" 0 "↳ 배경   첫 항목 글 둘째 항목" "" -- bash scripts/review.sh brief --dialog questions
    bgiss '| # | 내용 |' '|---|---|' '| 1 | 표로 시작 |' '* 글머리'
    check "카드 배경 — (경계 #376) 「## 배경」 없이 표로 시작 → 머리 줄을 세지 않고 앞 2줄" 0 '| ↳ 배경 | 표로 시작 글머리 | | |' "" -- bash scripts/review.sh brief
    unset STUB_ISS
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tc/pass3"
  ) || { bad "브리핑 카드 시험"; return; }
  PASS="$(cat "$W/tc/pass3")"
}

# tool-tests.sh 결과 재사용 (#385) — 실제 git · 가장 빠른 wiki 묶음으로
t_toolcache() {
  echo "[brief] tool-tests.sh 결과 재사용 (#385) — 같은 scripts 트리 · 같은 기준만"
  mkrepo cache || { bad "결과 재사용 시험 레포 준비 실패"; return; }
  local work="$W/cache/work"
  branch "$work" issue/70-c prod scripts/x.sh "#70 스크립트" || { bad "시험 브랜치 준비 실패"; return; }
  (
    cd "$work" || exit 1
    TT="bash scripts/tool-tests.sh issue/70-c --bundles wiki"; C="$work/.git/tool-tests-cache"
    check "재사용 — 첫 실행은 돌림" 0 "스크립트 시험을 돌립니다" "(재사용)" -- $TT
    line1="$(printf '%s\n' "$OUT" | grep '^스크립트 시험:')"
    check "재사용 — (정상) 다시 실행하면 두 쪽 모두 재사용 · 돌리지 않음" 0 "(재사용) 이슈 브랜치 · wiki" "돌립니다" -- $TT
    [ "$(printf '%s\n' "$OUT" | grep '^스크립트 시험:')" = "$line1" ] && printf '%s' "$OUT" | grep -qF "(재사용) 기준 · wiki" \
      && ( . scripts/gh-lib.sh && tool_tests_ok "- $line1" ) && ok "재사용 — 기준도 재사용 · 결과 줄은 첫 실행과 같고 prod 머지 조건 형식" || bad "재사용 결과가 다름" "$OUT"
    for f in "$C"/branch-*; do sed '$d' "$f" > "$f.cut" && mv "$f.cut" "$f"; done
    check "재사용 — (예외) 저장 파일이 깨지면 다시 돌림" 0 "스크립트 시험을 돌립니다" "(재사용) 이슈 브랜치" -- $TT
    for f in "$C"/branch-*; do printf 'tool-tests-cache 1\npass 3\nfail 1\n저장된 실패\nend\n' > "$f"; done
    check "재사용 — 저장된 실패 이름으로 새 실패를 판정" 0 "새 실패 1" "돌립니다" -- $TT
    check "재사용 — TOOL_TESTS_NO_CACHE=1 이면 다시 돌림" 0 "새 실패 0" "(재사용)" -- env TOOL_TESTS_NO_CACHE=1 $TT
    git checkout -q issue/70-c && printf 'x' >> scripts/x.sh && git commit -qam "#70 한 글자" && git push -q origin issue/70-c 2>/dev/null
    check "재사용 — (예외) scripts/ 가 한 글자라도 다르면 브랜치 쪽은 다시 돌림" 0 "스크립트 시험을 돌립니다" "(재사용) 이슈 브랜치" -- $TT
    printf '%s' "$OUT" | grep -qF "(재사용) 기준 · wiki" && ok "재사용 — 기준 prod 커밋이 같으면 기준 쪽은 재사용" || bad "기준 쪽을 다시 돌림" "$OUT"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/cache/pass"
  ) || { bad "tool-tests.sh 결과 재사용 시험"; return; }
  PASS="$(cat "$W/cache/pass")"
}

# ============================================================ wiki
t_wiki() {
  echo "[wiki] 위키 주소 — origin 에서 읽기 (폴더 이름과 무관)"
  local R="$W/wiki-folder-other-name"; mkdir -p "$R" && git -C "$R" init -q || { bad "시험 레포 준비 실패"; return; }
  cd "$R" || return
  # shellcheck disable=SC1091
  . "$HERE/gh-lib.sh" 2>/dev/null || { bad "gh-lib.sh 를 불러오지 못함"; cd "$HERE" || true; return; }
  check "origin 없으면 실패(종료 코드 2)" 2 "" "" -- gh_wiki_url
  git remote add origin https://github.com/own/proj.git
  check "https · .git → .wiki.git" 0 "https://github.com/own/proj.wiki.git" "" -- gh_wiki_url
  [ "$OUT" = "https://github.com/own/proj.wiki.git" ] && ok "https 출력이 정확함" || bad "https 출력이 다름: $OUT"
  git remote set-url origin git@github.com:own/proj.git
  [ "$(gh_wiki_url)" = "git@github.com:own/proj.wiki.git" ] && ok "ssh 출력이 정확함" || bad "ssh 출력이 다름: $(gh_wiki_url)"
  git remote set-url origin https://github.com/own/proj
  [ "$(gh_wiki_url)" = "https://github.com/own/proj.wiki.git" ] && ok ".git 없는 origin 도 정확함" || bad ".git 없는 출력이 다름: $(gh_wiki_url)"
  [ "$(gh_repo)" = "own/proj" ] && ok "gh_repo 는 폴더 이름이 아니라 origin 의 owner/repo" || bad "gh_repo 이상: $(gh_repo)"
  cd "$HERE" || true
}

# ============================================================ issues
# 가짜 gh — 이슈 · 마일스톤 · 댓글을 파일로 흉내 낸다 (PATCH · POST 는 파일을 바꾸고 log 에 남김)
mkissues_stub() {   # mkissues_stub <폴더>
  local stub="$1"; mkdir -p "$stub"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
page() {   # page <파일> <경로> — per_page · page 로 잘라 줌
  local pp="" pg=""; [[ "$2" =~ per_page=([0-9]+) ]] && pp="${BASH_REMATCH[1]}"; [[ "$2" =~ [?\&]page=([0-9]+) ]] && pg="${BASH_REMATCH[1]}"
  [ -n "$pp" ] && [ -n "$pg" ] || { cat "$1"; return; }
  sed -n "$(( (pg-1)*pp+1 )),$(( pg*pp ))p" "$1"
}
case "$1 $2" in
  "issue view") cat "$D/body-$3.md"; exit ;;
  "issue edit") cp "$5" "$D/body-$3.md"; echo "EDIT $3" >> "$D/log"; exit 0 ;;
esac
p="$2"; [ "$1" = api ] || { case "$*" in "auth status") exit 0 ;; esac; echo "가짜 gh: 모르는 호출 $*" >&2; exit 1; }
case "$2" in -X) m="$3"; p="$4" ;; *) m=GET; for a in "$@"; do [ "$a" = -f ] && m=POST; done ;; esac
case "$m $p" in
  "GET user") [ -n "${STUB_ME:-}" ] || exit 1; echo "$STUB_ME" ;;
  "GET repos/test/sample") echo "${STUB_PERM:-write}" ;;
  "GET repos/test/sample/issues?state=all&milestone="*)
    mnum="${p#*milestone=}"; mnum="${mnum%%&*}"; mt="$(awk -F'\t' -v m="$mnum" '$1 == m { print $2 }' "$D/ms.tsv")"
    awk -F'\t' -v m="$mt" '$11 == m' "$D/issues.tsv" > "$D/.sel"; page "$D/.sel" "$p" ;;
  "GET repos/test/sample/issues?state=all"*) [ "${STUB_ISSUES_FAIL:-0}" != 1 ] || exit 1; echo "PAGE $p" >> "$D/pages"; page "$D/issues.tsv" "$p" ;;
  "GET repos/test/sample/milestones?"*) page "$D/ms.tsv" "$p" ;;
  "POST graphql")   # 열린 PR 한 번 조회(status · #290) — prs.tsv 가 jq 를 거친 결과(번호 · 대상 · 브랜치 · 초안 · mergeable · 보류) · STUB_PRS_FAIL=1 이면 실패
    [ "${STUB_PRS_FAIL:-0}" != 1 ] || exit 1; echo GRAPHQL >> "$D/gql"; cat "$D/prs.tsv" ;;
  "GET repos/test/sample/git/matching-refs/heads/"*)   # 원격 브랜치 = refs.tsv (브랜치 \t SHA) · STUB_REFS_FAIL=1 이면 실패
    [ "${STUB_REFS_FAIL:-0}" != 1 ] || exit 1
    pre="${p#repos/test/sample/git/matching-refs/heads/}"; [ ! -f "$D/refs.tsv" ] || awk -F'\t' -v p="$pre" 'index($1, p) == 1' "$D/refs.tsv" ;;
  "DELETE repos/test/sample/git/refs/heads/"*)
    br="${p#repos/test/sample/git/refs/heads/}"; echo "DELETE-REF $br" >> "$D/log"
    awk -F'\t' -v b="$br" '$1 != b' "$D/refs.tsv" > "$D/.t" && mv "$D/.t" "$D/refs.tsv" ;;
  "GET repos/test/sample/assignees?"*) printf 'dev1\ndev2\ndev3\nrel\n' ;;
  "GET repos/test/sample/assignees/"*) case " dev1 dev2 dev3 rel " in *" ${p##*/} "*) exit 0 ;; *) exit 1 ;; esac ;;
  "GET users/"*) exit 1 ;;
  "GET repos/test/sample/issues/"*"/comments?"*)
    case "$p" in *page=*) n="${p#repos/test/sample/issues/}"; n="${n%%/*}"; [ -f "$D/comments-$n" ] && page "$D/comments-$n" "$p" ;; esac ;;
  "GET repos/test/sample/issues/"*)
    n="${p##*/}"; case "$*" in *html_url*) echo "본문-$n" ;; *) awk -F'\t' -v n="$n" '$1 == n' "$D/issues.tsv" | grep . || exit 1 ;; esac ;;
  "POST repos/test/sample/issues/"*"/comments")
    n="${p#repos/test/sample/issues/}"; n="${n%%/*}"; body=""; for a in "$@"; do case "$a" in body=*) body="${a#body=}" ;; esac; done
    echo "COMMENT $n $body" >> "$D/log"; case "$body" in "운영 반영 완료 · 배포-"*) echo Y >> "$D/comments-$n" ;; *) echo N >> "$D/comments-$n" ;; esac ;;
  "POST repos/test/sample/milestones")
    t=""; for a in "$@"; do case "$a" in title=*) t="${a#title=}" ;; esac; done; echo "MILESTONE-CREATE $t" >> "$D/log"
    echo -e "$(( $(wc -l < "$D/ms.tsv") + 1 ))\t$t\topen\t2026-12-29" >> "$D/ms.tsv" ;;
  "PATCH repos/test/sample/issues/"*)
    n="${p##*/}"; j="$(cat)"; echo "PATCH $n $j" >> "$D/log"
    case "$j" in
      *'"state":"closed"'*) awk -F'\t' -v OFS='\t' -v n="$n" '$1 == n { $2 = "closed" } { print }' "$D/issues.tsv" > "$D/.t" && mv "$D/.t" "$D/issues.tsv" ;;
      *'"milestone":null'*) awk -F'\t' -v OFS='\t' -v n="$n" '$1 == n { $11 = "" } { print }' "$D/issues.tsv" > "$D/.t" && mv "$D/.t" "$D/issues.tsv" ;;
      *'"milestone":'*) mn="${j#*\"milestone\":}"; mn="${mn%%[!0-9]*}"; mt="$(awk -F'\t' -v m="$mn" '$1 == m { print $2 }' "$D/ms.tsv")"
        awk -F'\t' -v OFS='\t' -v n="$n" -v t="$mt" '$1 == n { $11 = t } { print }' "$D/issues.tsv" > "$D/.t" && mv "$D/.t" "$D/issues.tsv" ;;
    esac ;;
  "PATCH repos/test/sample/milestones/"*)
    n="${p##*/}"; echo "PATCH-MS $n $(cat)" >> "$D/log"; awk -F'\t' -v OFS='\t' -v n="$n" '$1 == n { $3 = "closed" } { print }' "$D/ms.tsv" > "$D/.t" && mv "$D/.t" "$D/ms.tsv" ;;
  *) echo "가짜 gh: 모르는 호출 $*" >&2; exit 1 ;;
esac
STUB
  chmod +x "$stub/gh"
}

t_issues() {
  echo "[issues] 이슈 조회 범위 · 담당자 · 배포 마일스톤 · 완료 처리 (issues.sh · #204) — 가짜 gh · 개발자 dev1 · dev2 · dev3 · 릴리스 담당 rel"
  mkrepo issues || { bad "시험 레포 준비 실패"; return; }
  local work="$W/issues/work" stub="$W/issues/stub" old now today
  mkissues_stub "$stub"
  old="$(date -d 2026-01-05 +%s)"; now="$(date +%s)"; today="$(TZ=Asia/Seoul date +%Y-%m-%d)"
  # 번호 · 상태 · 생성자 · 담당자 · 라벨 · 마감 · 수정 · 생성 · 닫힘 · 수정일 · 마일스톤 · 제목 (issues.sh 의 ROW 와 같은 모양)
  row() { printf '%s\t%s\t%s\t%s\t\t\t%s\t%s\t\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$5" "$6" "$7" "$8"; }
  {
    row 1 open dev1 dev2 "$old" 2026-01-05 배포-20261215 "운영 반영된 일"
    row 2 open dev1 dev1 "$old" 2026-01-05 배포-20261215 "검수 중인 일"
    row 3 open dev1 dev2 "$old" 2026-01-05 "" "개발 반영된 일"
    row 4 open dev2 "" "$old" 2026-01-05 "" "담당 없는 일"
    row 5 closed dev2 dev2 "$old" 2026-01-05 "" "닫힌 일"
    row 6 open dev3 dev3 "$old" 2026-01-05 "" "남의 일"
    row 8 closed dev1 dev2 "$old" 2026-01-05 배포-20261208 "완료 처리된 일"
    row 9 open dev1 dev2 "$now" "$today" 배포-20261208 "prod 에 간 일"
    row 10 closed dev1 dev2 "$old" 2026-01-05 배포-20261208 "자동으로 닫힌 일"
  } > "$stub/issues.tsv"
  printf '1\t배포-20261208\topen\t2026-12-08\n2\t배포-20261215\topen\t2026-12-15\n3\t배포-20261222\topen\t2026-12-22\n' > "$stub/ms.tsv"
  echo Y > "$stub/comments-8"
  (
    cd "$work" || exit 1
    # prod: #10 · #9 → PROD-20261208-01 → #1 → PROD-20261215-01 · qa: #2 · dev: #3 · 겹침용 브랜치 #20 · #21
    git checkout -q prod && git commit -q --allow-empty -m "#10 자동으로 닫힌 일" && git commit -q --allow-empty -m "#9 prod 에 간 일" \
      && git tag -a PROD-20261208-01 -m p && git commit -q --allow-empty -m "#1 운영 반영된 일" && git tag -a PROD-20261215-01 -m p \
      && git push -q origin prod PROD-20261208-01 PROD-20261215-01 2>/dev/null || exit 1
    git checkout -q qa && git merge -q --no-ff -m "Merge prod" prod && git commit -q --allow-empty -m "#2 검수 중인 일" && git push -q origin qa 2>/dev/null || exit 1
    git checkout -q -b dev qa && git commit -q --allow-empty -m "#3 개발 반영된 일" && git push -q origin dev 2>/dev/null || exit 1
    branch "$work" issue/20-a prod docs/a.md "#20 a" 2>/dev/null; branch "$work" issue/21-b prod docs/a.md "#21 b" 2>/dev/null; git fetch -q origin 2>/dev/null
    # 완료 처리 뒤 정리용 (#243) — ax-wt/9 깨끗 · ax-wt/10 미커밋 · issue/8 은 prod 에 없는 커밋 · ax-wt/1 은 잠금(열린 창 흉내)
    AX="$W/issues/ax-wt"; git checkout -q prod
    git worktree add -q -b issue/9-prod "$AX/9" PROD-20261208-01 && git worktree add -q -b issue/10-auto "$AX/10" PROD-20261208-01 \
      && git worktree add -q -b issue/1-run "$AX/1" PROD-20261215-01 || exit 1
    git branch -q issue/8-done "$(git commit-tree 'prod^{tree}' -p prod -m '#8 prod 에 없는 커밋')" || exit 1
    echo wip > "$AX/10/wip.txt"
    for f in handoff-9.md first-9.txt prompt-9.txt launch-9.sh handoff-9-t1.md handoff-9-t2.md handoff-10.md handoff-1.md first-1.txt handoff-99.md handoff-99-t1.md handoff-90-t1.md; do echo x > "$AX/$f"; done
    mkdir -p "$AX/thread-9/snap" "$AX/thread-99" "$AX/thread-90" && echo x > "$AX/thread-9/snap/a.txt"
    for b in issue/9-prod issue/10-auto issue/8-done issue/1-run; do printf '%s\t%s\n' "$b" "$(git rev-parse "$b")"; done > "$stub/refs.tsv"
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"; R="env STUB_PERM=maintain STUB_ME=rel"
    # ---- status (#290) — 상황판 · 읽기 전용 · 시험 레포: #9 · #1 prod+PROD · #2 qa · #3 dev · #20 · #21 브랜치만 · #4 착수 전 ----
    printf '31	qa	issue/3-x	false	CONFLICTING	false
32	dev	issue/4-y	true	MERGEABLE	false
33	prod	issue/2-b	false	MERGEABLE	true
35	qa	issue/1-run	false	MERGEABLE	false
' > "$stub/prs.tsv"
    : > "$stub/log"; cp "$stub/issues.tsv" "$stub/issues.bak"; cp "$stub/ms.tsv" "$stub/ms.bak"
    check "status — 번호 지정: #3 은 dev ✅ · qa ❌ → qa 선택 창 · 충돌 표시" 0 "#3 개발 반영된 일 · 담당 dev2 · 열림 | dev ✅ | qa ❌ | QAS - | prod ❌ | PROD - | 다음: qa 선택 창 (PR #31) ⚠ 충돌" "" -- $R $I status 3
    check "status — #2 qa ✅ · QAS 태그 없음 → QAS 릴리스 · 결정 대기에 표시" 0 "다음: QAS 릴리스" "" -- $R $I status 2
    printf '%s' "$OUT" | grep -qF "QAS 릴리스 대기: #2" && ok "status — 사람 결정 대기에 「QAS 릴리스 대기: #2」" || bad "status — QAS 대기 줄 이상" "$OUT"
    printf '%s' "$OUT" | grep -qF "#33 prod ← issue/2-b (이슈 #2) — 보류" && ! printf '%s' "$OUT" | grep -qF "#33 (이슈 #2) prod 선택 창" && ok "status — 보류 PR 은 열린 PR 에 「보류」 · 선택 창 대기에는 안 넣음" || bad "status — 보류 PR 표시 이상" "$OUT"
    check "status — #1 은 PROD 까지 → 배포 완료 처리 · prod 머지됐고 작업 폴더가 남음 → 세션 닫기 대상" 0 "PROD PROD-20261215-01 | 다음: 배포 완료 처리" "" -- $R $I status 1 9
    printf '%s' "$OUT" | grep -qF "#9 —" && printf '%s' "$OUT" | grep -qF "#1 —" && ok "status — 세션 닫기 대상에 #1 · #9 (ax-wt 폴더)" || bad "status — 세션 닫기 대상 이상" "$OUT"
    check "status — 브랜치도 커밋도 없는 #4 는 착수 전 · 초안 PR 은 열린 PR 에 「초안」" 0 "다음: 착수 전" "" -- $R $I status 4
    printf '%s' "$OUT" | grep -qF "#32 dev ← issue/4-y (이슈 #4) — 초안" && ok "status — 초안 PR 표시" || bad "status — 초안 PR 표시 이상" "$OUT"
    row 20 open dev1 dev1 "$now" "$today" "" "브랜치만 있는 일" >> "$stub/issues.tsv"
    check "status — 이슈 브랜치만 있고 dev 에 없는 #20 → dev ❌ · 수정 중 → dev PR" 0 "#20 브랜치만 있는 일 · 담당 dev1 · 열림 | dev ❌ | qa ❌ | QAS - | prod ❌ | PROD - | 다음: 수정 중 → dev PR" "" -- $R $I status 20
    cp "$stub/issues.bak" "$stub/issues.tsv"
    check "status — 남의 #6 은 조회 범위 밖 · 없는 #999 는 확인 못 함 (종료 0)" 0 "#6 — 조회 범위 밖" "" -- env STUB_ME=dev1 $I status 6 999
    printf '%s' "$OUT" | grep -qF "#999 — 확인 못 함" && ok "status — 없는 번호는 「확인 못 함」" || bad "status — 없는 번호 안내 이상" "$OUT"
    : > "$stub/gql"
    check "status — 번호 없으면 열린 배포 마일스톤 전체 · 열린 이슈 없는 마일스톤은 안내 · 완료 처리 안내" 0 "[배포-20261208 (배포일 2026-12-08)]" "" -- $R $I status
    printf '%s' "$OUT" | grep -qF "[배포-20261222 (배포일 2026-12-22)]" && printf '%s' "$OUT" | grep -qF "이슈 없음" && printf '%s' "$OUT" | grep -qF "배포-20261208 완료 처리 (이슈 3건 모두 PROD 또는 작업 없이 닫힘)"       && ok "status — 전체: 마일스톤 3개 · 빈 마일스톤 · 배포-20261208 은 완료 처리 대기" || bad "status — 전체 출력 이상" "$OUT"
    printf '%s' "$OUT" | grep -qF "#10 자동으로 닫힌 일 · 담당 dev2 · 닫힘 | dev ✅ | qa ✅ | QAS - | prod ✅ | PROD PROD-20261208-01 | 다음: 배포 완료 처리(이미 닫힘)"       && printf '%s' "$OUT" | grep -qF "#8 완료 처리된 일 · 담당 dev2 · 닫힘 | dev ❌ | qa ❌ | QAS - | prod ❌ | PROD - | 다음: 닫힘(작업 없음)"       && ok "status — (#290 보완) 마일스톤의 닫힌 이슈도 포함 · 열림/닫힘 표시 · 닫힌 #10 은 PROD 완료 · 닫힌 #8 은 작업 없음" || bad "status — 닫힌 이슈 표시 이상" "$OUT"
    [ "$(wc -l < "$stub/gql")" = 1 ] && cmp -s "$stub/issues.tsv" "$stub/issues.bak" && [ ! -s "$stub/log" ] && ok "status — 열린 PR 은 한 번만 조회 · 쓰기(PATCH · 댓글) 없음" || bad "status — PR 조회 횟수 또는 쓰기 이상" "$(cat "$stub/gql" "$stub/log")"
    # 커밋 기준으로 판정 못 하는 경우(#290 보완) — dev 에만 커밋 · qa 에는 다른 이슈 커밋이 같은 파일 내용(#30) 또는 번호 언급(#32). 시험 뒤 원래 ref 로 되돌림
    dev0="$(git rev-parse refs/remotes/origin/dev)"; qa0="$(git rev-parse refs/remotes/origin/qa)"
    blob="$(echo c | git hash-object -w --stdin)"
    for b in dev qa; do rm -f "$work/.git/idx-$b"; GIT_INDEX_FILE="$work/.git/idx-$b" git read-tree "origin/$b" && GIT_INDEX_FILE="$work/.git/idx-$b" git update-index --add --cacheinfo "100644,$blob,docs/c.md"; done
    t_dev="$(GIT_INDEX_FILE="$work/.git/idx-dev" git write-tree)"; t_qa="$(GIT_INDEX_FILE="$work/.git/idx-qa" git write-tree)"; rm -f "$work/.git/idx-dev" "$work/.git/idx-qa"
    blob2="$(printf 'c
d
' | git hash-object -w --stdin)"; rm -f "$work/.git/idx-dev"; GIT_INDEX_FILE="$work/.git/idx-dev" git read-tree "origin/dev" && GIT_INDEX_FILE="$work/.git/idx-dev" git update-index --add --cacheinfo "100644,$blob2,docs/c.md"
    t_dev2="$(GIT_INDEX_FILE="$work/.git/idx-dev" git write-tree)"; rm -f "$work/.git/idx-dev"
    c1="$(git commit-tree "$t_dev" -p "$dev0" -m "#30 c 파일")"; c1b="$(git commit-tree "$t_dev" -p "$c1" -m "#32 d")"; c2="$(git commit-tree "$t_dev2" -p "$c1b" -m "#50 같은 파일에 d 추가")"
    q1="$(git commit-tree "$t_qa" -p "$qa0" -m "#40 이관 — c 파일")"; q2="$(git commit-tree "$t_qa" -p "$q1" -m "#41 메모 (#32 포함)")"
    # #31 — 실제 레포(#215)와 같은 모양: 이슈 커밋 a 는 qa 에 들어 있고(s1) b 는 dev 에만 있는데, qa 에는 다른 이슈(#42)가 같은 파일을 더 고침 → b 는 거꾸로 적용도 안 됨
    mktree() { local ix="$work/.git/idx-t" bb; bb="$(printf '%s' "$3" | git hash-object -w --stdin)"; rm -f "$ix"; GIT_INDEX_FILE="$ix" git read-tree "$1" && GIT_INDEX_FILE="$ix" git update-index --add --cacheinfo "100644,$bb,$2" && GIT_INDEX_FILE="$ix" git write-tree; rm -f "$ix"; }
    s1="$(git commit-tree "$(mktree "$q2" docs/d.md $'x
')" -p "$q2" -m "#31 a")"
    q3="$(git commit-tree "$(mktree "$s1" docs/d.md $'w
x
')" -p "$s1" -m "#42 같은 파일을 더 고침")"
    dm="$(git commit-tree "$(mktree "$c2" docs/d.md $'x
')" -p "$c2" -p "$s1" -m "Merge s1")"
    cm="$(git commit-tree "$(mktree "$dm" docs/d.md $'x
y
')" -p "$dm" -m "#31 b")"
    git update-ref refs/remotes/origin/dev "$cm"; git update-ref refs/remotes/origin/qa "$q3"
    row 30 open dev1 dev1 "$now" "$today" "" "내용만 옮겨진 일" >> "$stub/issues.tsv"; row 32 open dev1 dev1 "$now" "$today" "" "언급된 일" >> "$stub/issues.tsv"; row 31 open dev1 dev1 "$now" "$today" "" "일부만 옮겨진 일" >> "$stub/issues.tsv"
    check "status — (#290 보완) #30: 커밋은 qa 에 없지만 변경 내용이 qa 에 이미 있음(그 뒤 dev 에서 다른 이슈 #50 이 같은 파일을 더 고쳐 파일 전체는 다름 — 실제 레포 모양) → 확인 필요 · 「qa PR 만들기」 지시 없음" 0 "다음: 확인 필요(커밋 기준 판정 불가 — 커밋은 qa 에 없지만 그 이슈 커밋 1개의 변경 내용이 qa 에 이미 들어 있음" "qa PR 만들기" -- $R $I status 30
    check "status — (#290 보완) #32: 다른 이슈(#41) 커밋이 번호를 언급 → 확인 필요 · 행동 지시 없음" 0 "다음: 확인 필요(커밋 기준 판정 불가 — #41 커밋이 #32 을 언급)" "qa PR 만들기" -- $R $I status 32
    check "status — (#290 재작업 · 실제 #215 모양) #31: 일부 커밋은 qa 에 있고 나머지는 없는데 qa 에 같은 파일을 고친 다른 이슈(#42) 커밋이 있음 → 확인 필요 · 행동 지시 없음" 0 "다음: 확인 필요(커밋 기준 판정 불가 — 이 이슈 커밋 일부는 qa 에 있고 나머지 1개는 없는데, qa 에는 같은 파일을 고친 다른 이슈 커밋(#42)이 있어" "qa PR 만들기" -- $R $I status 31
    check "status — (#290 보완) 영향 없는 이슈 #3(dev 만 · 파일 없음)은 그대로 qa 선택 창" 0 "다음: qa 선택 창 (PR #31)" "확인 필요" -- $R $I status 3
    git update-ref refs/remotes/origin/dev "$dev0"; git update-ref refs/remotes/origin/qa "$qa0"; cp "$stub/issues.bak" "$stub/issues.tsv"
    check "status — 개발자 dev1 은 조회 범위 안만 (#6 · #2 담당 아님 → #1 · #2 만 생성자)" 0 "요청자 dev1(개발자)" "#6 " -- env STUB_ME=dev1 $I status
    check "status — 열린 PR 을 못 읽어도 끝남(종료 0) · 「확인 못 함」 표시" 0 "열린 PR 을 읽지 못함(확인 못 함)" "" -- env STUB_PRS_FAIL=1 $R $I status 3
    check "status — 이슈 목록을 못 읽으면 「확인 못 함」으로 끝남(종료 0)" 0 "확인 못 함 — GitHub 에서 이슈 · 마일스톤을 읽지 못했습니다" "다음:" -- env STUB_ISSUES_FAIL=1 $R $I status
    : > "$stub/ms.tsv"
    check "status — 배포 마일스톤이 하나도 없으면 안내만 (종료 0)" 0 "열린 배포 마일스톤 없음" "" -- $R $I status
    cp "$stub/ms.bak" "$stub/ms.tsv"
    check "status — 번호가 아니면 사용법 오류(종료 1)" 1 "status 인자는 이슈 번호" "" -- $R $I status abc
    # ---- 담당자 · 조회 범위 (요청서 시험 1 ~ 18) ----
    check "B 「이슈 목록」 — 담당 #3 (dev 반영) · 운영 반영만 된 #1 도 열려 있으니 보임 · 남의 #6 은 안 보임" 0 "#3 개발 반영된 일 · dev 반영" "#6 " -- env STUB_ME=dev2 $I list
    printf '%s' "$OUT" | grep -qF "#1 운영 반영된 일 · prod 반영" && ok "B 목록 — #1 은 「prod 반영」 (완료 처리 전이라 완료 아님)" || bad "B 목록의 #1 상태 이상" "$OUT"
    printf '%s' "$OUT" | grep -qE '^#(5|8|10) ' && bad "B 목록에 닫힌 이슈가 보임" "$OUT" || ok "B 목록 — 닫힌 #5 · #8 · #10 은 기본으로 안 보임"
    fcheck "B 「완료 포함」 — #8 은 완료(배포-20261208)" 0 "#8 완료 처리된 일 · 완료(배포-20261208)" "" -- env STUB_ME=dev2 $I list --done
    fcheck "B 「완료 포함」 — 완료 처리 외 닫힘 #10 은 「닫힘」" 0 "#10 자동으로 닫힌 일 · 닫힘" "" -- env STUB_ME=dev2 $I list --done
    if F; then
    check "A 「이슈 목록」 — 담당이자 생성 #2 는 담당 구역에 (내가 만듦) · qa 반영" 0 "#2 검수 중인 일 (내가 만듦) · qa 반영" "" -- env STUB_ME=dev1 $I list
    [ "$(printf '%s' "$OUT" | grep -c '^#2 ')" = 1 ] && ok "A 목록 — #2 중복 없음" || bad "A 목록 — #2 중복" "$OUT"
    else skip 2; fi
    fcheck "A 「내 담당 이슈」 — B 담당 #3 은 안 보임" 0 "[내 담당 이슈] 1건" "#3 " -- env STUB_ME=dev1 $I list mine
    fcheck "A 「내가 만든 이슈」 — 담당 무관 · #3" 0 "#3 개발 반영된 일" "(내가 만듦)" -- env STUB_ME=dev1 $I list created
    fcheck "C 「#1 보여줘」 — 조회 범위 밖 (종료 3)" 3 "조회 범위 밖" "본문-1" -- env STUB_ME=dev3 $I show 1
    check "B 「#3 보여줘」 — 담당이라 보임" 0 "본문-3" "" -- env STUB_ME=dev2 $I show 3
    fcheck "C 「전체 이슈」 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 조회할 수 있음" "" -- env STUB_ME=dev3 $I list all
    fcheck "C 「미지정 이슈」 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 조회할 수 있음" "" -- env STUB_ME=dev3 $I list unassigned
    fcheck "R 「이슈 목록」 — [담당자 미지정] 구역에 #4" 0 "[담당자 미지정] 1건" "" -- $R $I list
    fcheck "R 「전체 이슈」 — 열린 이슈 모두 (#1 · #2 · #3 · #4 · #6 · #9)" 0 "[전체 이슈] 6건" "" -- $R $I list all
    fcheck "R 「#6 보여줘」 — 릴리스 담당은 범위 제한 없음" 0 "본문-6" "" -- $R $I show 6
    if F; then
    check "기간 조회 — 오늘 수정된 #9 는 완료 포함 없이 보임" 0 "#9 prod 에 간 일 · prod 반영" "" -- env STUB_ME=dev2 $I list --period "$today~$today"
    printf '%s' "$OUT" | grep -qE '^#(3|5|8) ' && bad "기간 밖 이슈가 보임" "$OUT" || ok "기간 조회 — 변동 없는 #3 · 닫힌 #5 · #8 은 안 보임"
    else skip 2; fi
    fcheck "요청자 판별 실패 — 멈춤 (종료 2)" 2 "요청자를 판별하지 못했습니다" "" -- env STUB_ME= $I list
    fcheck "기간 형식 오류 (종료 1)" 1 "기간은" "" -- env STUB_ME=dev2 $I list --period yesterday
    # ---- 담당자 변경 ----
    fcheck "C 가 #3 담당자 변경 — 거부 (종료 3)" 3 "담당자 · 생성자 · 릴리스 담당만 변경할 수 있음" "" -- env STUB_ME=dev3 $I assign 3 dev3 --yes
    if F; then
    check "B 가 #3 담당자 → C — 확인 전에는 바꾸지 않음 (종료 4)" 4 "[확인 필요] #3 담당자 변경: @dev2 → @dev3" "" -- env STUB_ME=dev2 $I assign 3 dev3
    [ ! -s "$stub/log" ] && ok "확인 전 — 변경 · 댓글 없음" || bad "확인 전에 바뀜" "$(cat "$stub/log")"
    else skip 2; fi
    check "B 가 #3 담당자 → C (--yes) — 변경 · 댓글" 0 "#3 담당자 변경: @dev2 → @dev3" "요청:" -- env STUB_ME=dev2 $I assign 3 dev3 --yes
    grep -qF 'PATCH 3 {"assignees":["dev3"]}' "$stub/log" && grep -qF "COMMENT 3 담당자 변경: @dev2 → @dev3" "$stub/log" && ok "변경 요청 · 댓글 내용이 맞음(요청자 이름 없음)" || bad "변경 기록 이상" "$(cat "$stub/log" 2>/dev/null)"
    fcheck "A(생성자)가 #3 담당자 변경 — 가능 (미리보기)" 4 "[확인 필요] #3 담당자 변경: @dev2 → @dev1" "" -- env STUB_ME=dev1 $I assign 3 dev1
    fcheck "A 가 멤버 아닌 사람으로 — 거부 · 후보 제시 (종료 1)" 1 "멤버(담당 가능자)가 아닙니다" "" -- env STUB_ME=dev1 $I assign 3 outsider --yes
    fcheck "이름이 여럿과 맞으면 — 후보 제시 (종료 1)" 1 "여럿" "" -- env STUB_ME=dev1 $I assign 3 dev --yes
    : > "$stub/log"
    if F; then
    check "R 이 #6 담당자 해제 (--yes)" 0 "#6 담당자 변경: @dev3 → 미지정" "" -- $R $I assign 6 none --yes
    grep -qF 'PATCH 6 {"assignees":[]}' "$stub/log" && ok "해제는 빈 담당자" || bad "해제 요청 이상" "$(cat "$stub/log" 2>/dev/null)"
    else skip 2; fi
    # ---- can-work (담당자만 작업) ----
    check "담당자 B 는 작업 가능 (#1)" 0 "작업 가능" "" -- env STUB_ME=dev2 $I can-work 1
    fcheck "C(관계없음)는 멈춤 · 담당자 변경 안내 (종료 3)" 3 "#1 담당자는 @dev2 — 담당자 · 생성자 · 릴리스 담당이" "" -- env STUB_ME=dev3 $I can-work 1
    fcheck "생성자 A 는 「담당자를 바꾸고 진행할까요?」 (종료 4)" 4 "담당자를 @dev1 로 바꾸고 진행할까요?" "" -- env STUB_ME=dev1 $I can-work 1
    fcheck "릴리스 담당 R 도 같은 질문 (종료 4)" 4 "바꾸고 진행할까요?" "" -- $R $I can-work 1
    fcheck "담당자 미지정이어도 C 는 멈춤 (#4 · 생성 dev2)" 3 "#4 담당자는 미지정" "" -- env STUB_ME=dev3 $I can-work 4
    # ---- 배포 마일스톤 ----
    fcheck "C 가 마일스톤 만들기 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 할 수 있음" "" -- env STUB_ME=dev3 $I milestone create 12/29
    fcheck "R 이 「다음주 배포 만들어」 · 요일 미정 — 요일을 물음 (종료 1)" 1 "배포 요일이 필요합니다" "" -- $R $I milestone create next-week
    nw="$(TZ=Asia/Seoul date -d "+$((10 - $(TZ=Asia/Seoul date +%u))) days" +%Y-%m-%d)"   # 다음 주 수요일 = 오늘 요일에 따라 달라지므로 계산(날짜를 박지 않음)
    fcheck "R 이 다음 주 수요일 — 미리보기 (종료 4)" 4 "배포-${nw//-/} (배포일 $nw)" "" -- $R $I milestone create next-week --weekday 수
    : > "$stub/log"
    check "R 이 12/29 배포 만들어 (--yes)" 0 "만듦: 배포-20261229 (배포일 2026-12-29)" "" -- $R $I milestone create 12/29 --yes
    grep -qF "MILESTONE-CREATE 배포-20261229" "$stub/log" && ok "마일스톤 생성 호출" || bad "생성 호출 이상" "$(cat "$stub/log")"
    fcheck "같은 날짜 다시 — 이미 있음" 0 "이미 있음" "" -- $R $I milestone create 2026-12-22
    fcheck "B 가 #3 을 12/22 배포에 — 미리보기" 4 "#3 개발 반영된 일: 없음 → 배포-20261222" "" -- env STUB_ME=dev2 $I milestone add 12/22 3
    fcheck "B 가 #3 #6 — 6번은 권한 없어 제외 · 사유 표시 · 1건만 묶음" 4 "#6 제외 — 담당자 · 생성자 · 릴리스 담당만" "" -- env STUB_ME=dev2 $I milestone add 12/22 3 6
    : > "$stub/log"
    check "확인 뒤 (--yes) — #3 만 묶고 댓글" 0 "#3 마일스톤 변경: 없음 → 배포-20261222" "" -- env STUB_ME=dev2 $I milestone add 12/22 3 6 --yes
    grep -qF 'PATCH 3 {"milestone":3}' "$stub/log" && grep -qF "COMMENT 3 마일스톤 변경: 없음 → 배포-20261222" "$stub/log" && ! grep -q "PATCH 6" "$stub/log" && ok "묶기 호출 · 댓글 · 제외 이슈는 안 건드림" || bad "묶기 기록 이상" "$(cat "$stub/log")"
    fcheck "C 가 #1 을 다른 마일스톤으로 — 거부" 3 "처리할 이슈가 없음" "" -- env STUB_ME=dev3 $I milestone add 12/22 1 --yes
    fcheck "배포 마일스톤이 없는 날짜 — 개발자는 릴리스 담당에게 요청 (종료 3)" 3 "배포 마일스톤 없음 — 릴리스 담당에게 요청 필요" "" -- env STUB_ME=dev2 $I milestone add 2027-01-05 1
    fcheck "릴리스 담당은 「만들까요?」 (종료 4)" 4 "만들까요?" "" -- $R $I milestone add 2027-01-05 1
    check "B 「#3 배포에서 빼」 (--yes)" 0 "#3 마일스톤 변경: 배포-20261222 → 없음" "" -- env STUB_ME=dev2 $I milestone remove 3 --yes
    fcheck "R 「#2 다음 배포로 미뤄」 — 12/15 → 12/22 (미리보기)" 4 "#2 검수 중인 일: 배포-20261215 → 배포-20261222" "" -- $R $I milestone move 2
    fcheck "배포 이슈 목록 — 없는 주 (이번주 배포 마일스톤 없음)" 0 "배포 마일스톤 없음" "" -- env STUB_ME=dev2 $I milestone list 2027-02-01
    fcheck "B 「12/15 배포 이슈 목록」 — 본인 관련만 · 진척 줄" 0 "배포-20261215 (배포일 2026-12-15) · 완료 0 / 전체 1 · prod 1 · qa 0 · dev 0 · 미착수 0" "#2 " -- env STUB_ME=dev2 $I milestone list 12/15
    check "R 「12/15 배포 이슈 목록」 — 전체(#1 · #2) · 진척은 마일스톤 전체 기준 · 마일스톤 없는 이슈 줄" 0 "완료 0 / 전체 2 · prod 1 · qa 1 · dev 0 · 미착수 0" "" -- $R $I milestone list 12/15
    printf '%s' "$OUT" | grep -qF "마일스톤 미지정 열린 이슈" && printf '%s' "$OUT" | grep -qF "prod 반영됐지만 마일스톤 없는 열린 이슈" && ok "릴리스 담당 목록 맨 아래 — 마일스톤 없는 이슈 줄" || bad "맨 아래 줄 없음" "$OUT"
    fcheck "12/08 배포 — 완료 1(#8) · 전체 3 · 정렬 진행 중 → 완료" 0 "배포-20261208 (배포일 2026-12-08) · 완료 1 / 전체 3 · prod 1" "" -- $R $I milestone list 12/08
    # ---- 배포 완료 처리 ----
    fcheck "C 가 완료 처리 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 할 수 있음" "" -- env STUB_ME=dev3 $I milestone close 배포-20261215 --tag PROD-20261215-01
    fcheck "태그 없이 — 후보를 보여 주고 멈춤 (종료 4)" 4 "후보: PROD-20261208-01" "" -- $R $I milestone close 배포-20261208
    : > "$stub/log"
    check "12/15 완료 처리 — 태그에 없는 #2 가 있어 아무것도 안 닫음 (종료 4)" 4 "#2 검수 중인 일" "" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    grep -qE "PATCH|COMMENT 2" "$stub/log" && bad "중단인데 변경이 일어남" "$(cat "$stub/log")" || ok "중단 — 변경 · 댓글 없음 (옮기기 전에는 아무것도 닫히지 않음)"
    : > "$stub/log"
    if F; then
    check "12/08 완료 처리 미리보기 — #9 처리 · #10 완료 처리 외 닫힘 · #8 건너뜀" 4 "완료 처리 외 닫힘" "" -- $R $I milestone close 배포-20261208 --tag PROD-20261208-01
    printf '%s' "$OUT" | grep -qF "#8 " && ok "미리보기 — 이미 완료 코멘트가 있는 #8 은 건너뜀 표시" || bad "건너뜀 표시 없음" "$OUT"
    else skip 2; fi
    check "12/08 완료 처리 (--yes)" 0 "배포 완료 처리: 배포-20261208 · PROD-20261208-01 · 이슈 2건 처리 · 마일스톤 닫음" "" -- $R $I milestone close 배포-20261208 --tag PROD-20261208-01 --yes
    grep -qF "COMMENT 9 운영 반영 완료 · 배포-20261208 · PROD-20261208-01" "$stub/log" && grep -qF 'PATCH 9 {"state":"closed","state_reason":"completed"}' "$stub/log" && grep -qF "COMMENT 10 운영 반영 완료" "$stub/log" && ! grep -q "PATCH 10 " "$stub/log" && grep -qF "PATCH-MS 1 " "$stub/log" && ok "코멘트 · 닫기 · 마일스톤 닫기 (이미 닫힌 #10 은 다시 닫지 않음)" || bad "완료 처리 기록 이상" "$(cat "$stub/log")"
    # ---- 완료 처리 뒤 정리 (#243) ----
    CL="$OUT"
    printf '%s' "$CL" | grep -qF "#9 정리: 작업 폴더" && [ ! -d "$AX/9" ] && ! git rev-parse --verify --quiet refs/heads/issue/9-prod >/dev/null && ! git worktree list | grep -q 'ax-wt/9$' \
      && ok "정리 성공 — #9 작업 폴더 · 로컬 브랜치 · worktree 등록 지움" || bad "#9 정리 이상" "$CL"
    grep -qx "DELETE-REF issue/9-prod" "$stub/log" && ! grep -q "DELETE-REF issue/10-\|DELETE-REF issue/8-" "$stub/log" && ok "정리 성공 — #9 원격 브랜치만 지움" || bad "원격 브랜치 삭제 이상" "$(cat "$stub/log")"
    [ ! -e "$AX/handoff-9.md" ] && [ ! -e "$AX/first-9.txt" ] && [ ! -e "$AX/prompt-9.txt" ] && [ ! -e "$AX/launch-9.sh" ] && [ -e "$AX/handoff-99.md" ] \
      && ok "작업지시서 · 첫 지시 파일 삭제 — #9 의 4개만 (handoff-99.md 는 그대로)" || bad "작업지시서 파일 삭제 이상" "$(ls "$AX")"
    [ ! -e "$AX/handoff-9-t1.md" ] && [ ! -e "$AX/handoff-9-t2.md" ] && [ ! -e "$AX/thread-9" ] && printf '%s' "$CL" | grep -qF "thread-9/" \
      && ok "스레드 파일 삭제 — #9 의 handoff-9-t1 · t2 · thread-9/ (안의 파일 포함)" || bad "스레드 파일 삭제 이상" "$(ls "$AX")"
    [ -e "$AX/handoff-99-t1.md" ] && [ -e "$AX/handoff-90-t1.md" ] && [ -d "$AX/thread-99" ] && [ -d "$AX/thread-90" ] \
      && ok "스레드 파일 — 다른 번호(#99 · 앞자리가 같은 #90)는 그대로" || bad "다른 번호 스레드 파일이 지워짐" "$(ls "$AX")"
    printf '%s' "$CL" | grep -qF "#10 정리 건너뜀 — 작업 폴더에 미커밋 변경이 있음. 이 폴더는 직접 지우세요:" && printf '%s' "$CL" | grep -qF "ax-wt/10" \
      && [ -f "$AX/10/wip.txt" ] && git rev-parse --verify --quiet refs/heads/issue/10-auto >/dev/null && [ -e "$AX/handoff-10.md" ] \
      && ok "미커밋 — #10 은 건너뛰고 경로 보고 · 폴더 · 브랜치 · 작업지시서 그대로" || bad "#10 미커밋 건너뜀 이상" "$CL"
    printf '%s' "$CL" | grep -qF "#8 정리 건너뜀 — issue/8-done 에 prod 에 머지되지 않은 커밋이 있음" && git rev-parse --verify --quiet refs/heads/issue/8-done >/dev/null \
      && ok "prod 미머지 — #8 은 정리하지 않음" || bad "#8 미머지 판단 이상" "$CL"
    printf '%s' "$CL" | grep -qF "정리 건너뜀 2건 — 완료 처리는 끝남" && ok "건너뜀 요약 · 종료 0 (완료 처리는 막지 않음)" || bad "건너뜀 요약 없음" "$CL"
    if F; then
    check "다시 실행 — 완료 코멘트가 있는 이슈는 건너뜀" 0 "이슈 0건 처리" "" -- $R $I milestone close 배포-20261208 --tag PROD-20261208-01 --yes
    [ "$(grep -c '^COMMENT' "$stub/log")" = 2 ] && ok "두 번째 실행 — 코멘트가 더 늘지 않음" || bad "중복 코멘트" "$(cat "$stub/log")"
    else skip 2; fi
    fcheck "완료 처리 뒤 B 의 목록 — #9 도 완료 · 기본 목록에서 빠짐" 0 "" "#9 " -- env STUB_ME=dev2 $I list
    fcheck "완료 처리 뒤 완료 포함 — #9 는 완료(배포-20261208)" 0 "#9 prod 에 간 일 · 완료(배포-20261208)" "" -- env STUB_ME=dev2 $I list --done
    : > "$stub/log"
    check "#2 를 다음 배포로 (--yes)" 0 "#2 마일스톤 변경: 배포-20261215 → 배포-20261222" "" -- $R $I milestone move 2 --yes
    if F; then
    check "옮긴 뒤 12/15 완료 처리 — 이제 통과(미리보기)" 4 "처리할 이슈 1건" "" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01
    printf '%s' "$OUT" | grep -qF "닫은 뒤 이슈마다 정리" && [ -d "$AX/1" ] && ok "미리보기 — 정리 예정 안내 · 아무것도 지우지 않음" || bad "미리보기 정리 안내 이상" "$OUT"
    else skip 2; fi
    # 잠긴 작업 폴더(열린 창 흉내) — 그 이슈만 건너뛰고 완료 처리 · 마일스톤 닫기는 진행
    git worktree lock "$AX/1" || exit 1
    check "12/15 완료 처리 (--yes) — (회귀 #243) 잠긴 #1 폴더는 건너뜀 · 완료 처리는 끝남" 0 "#1 정리 건너뜀 — 작업 폴더를 지우지 못함(잠김 · 열린 창). 그 폴더를 연 창(이슈 세션 · 셸)을 닫고 같은 명령을 다시 실행하세요 — 그래도 안 되면 이 폴더는 직접 지우세요:" "" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    printf '%s' "$OUT" | grep -qF "배포 완료 처리: 배포-20261215" && grep -qF "PATCH-MS 2 " "$stub/log" && [ -d "$AX/1" ] && git rev-parse --verify --quiet refs/heads/issue/1-run >/dev/null \
      && ! grep -q "DELETE-REF issue/1-" "$stub/log" && [ -e "$AX/handoff-1.md" ] && ok "잠김 — 이슈 · 마일스톤은 닫힘 · #1 폴더 · 브랜치 · 원격 · 작업지시서 그대로" || bad "잠김 처리 이상" "$OUT"
    if F; then
    git worktree unlock "$AX/1" || exit 1
    check "잠금 푼 뒤 다시 실행 — 남은 #1 만 정리" 0 "#1 정리: 작업 폴더" "정리 건너뜀" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    [ ! -d "$AX/1" ] && ! git rev-parse --verify --quiet refs/heads/issue/1-run >/dev/null && grep -qx "DELETE-REF issue/1-run" "$stub/log" && [ ! -e "$AX/handoff-1.md" ] && [ ! -e "$AX/first-1.txt" ] \
      && ok "다시 실행 — #1 작업 폴더 · 브랜치 · 원격 · 작업지시서 지움" || bad "다시 실행 정리 이상" "$OUT"
    check "원격 브랜치를 읽지 못하면 — 정리하지 않고 건너뜀 (종료 0)" 0 "원격 브랜치를 읽지 못함" "" -- env STUB_REFS_FAIL=1 $R $I milestone close 배포-20261208 --tag PROD-20261208-01 --yes
    [ -d "$AX/10" ] && ok "원격 조회 실패 — 아무것도 지우지 않음" || bad "조회 실패인데 지움"
    else skip 4; fi
    # ---- 범위 변경 한 번에 (#381) ----
    printf '## 목적\n가\n\n## 범위\n- 옛 범위\n' > "$stub/body-2.md"
    printf '## 목적\n가\n\n## 범위\n- 새 범위\n\n## 하지 않는 것\n- 다\n' > "$W/issues/new.md"
    : > "$stub/log"
    check "scope — 미리보기(종료 4) · 바뀐 절" 4 "바뀐 절: 범위 (수정) · 하지 않는 것 (추가)" "" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/new.md" --reason "범위 정정"
    [ ! -s "$stub/log" ] && ok "scope 미리보기 — GitHub 을 바꾸지 않음" || bad "scope 미리보기인데 기록" "$(cat "$stub/log")"
    check "scope — 조회 범위 밖 계정은 거부" 3 "담당자 · 생성자 · 릴리스 담당만" "" -- env STUB_ME=dev3 $I scope 2 --body-file "$W/issues/new.md" --yes
    check "scope --yes — 본문 수정 · 댓글 · 보낼 메시지" 0 "이슈 세션에 보낼 메시지 (#2" "" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/new.md" --reason "범위 정정" --yes
    printf '%s' "$OUT" | grep -qF "bash scripts/start.sh ack 2" && ok "scope 메시지에 ack 안내" || bad "ack 안내 없음" "$OUT"
    cmp -s "$W/issues/new.md" "$stub/body-2.md" && grep -q '^COMMENT 2 .* 범위 변경' "$stub/log" && grep -qF -- "- 사유: 범위 정정" "$stub/log" && grep -qF -- "- 옛 범위" "$stub/log" && ok "본문 교체 · 「범위 변경」 댓글(사유 · 이전 내용)" || bad "본문 · 댓글 이상" "$(cat "$stub/log")"
    check "scope — 같은 본문이면 변경 없음" 0 "변경 없음" "" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/new.md" --yes
    : > "$stub/log"
    # ---- 페이지 처리 (per_page 를 작게) ----
    : > "$stub/pages"
    check "per_page=2 — (회귀 #204) 이슈가 여러 페이지여도 모두 읽음 (전체 이슈)" 0 "[전체 이슈]" "" -- env ISSUES_PER_PAGE=2 STUB_PERM=maintain STUB_ME=rel $I list all --done
    [ "$(grep -c PAGE "$stub/pages")" -ge 5 ] && ok "여러 페이지를 읽음 ($(grep -c PAGE "$stub/pages")번)" || bad "페이지를 덜 읽음" "$(cat "$stub/pages")"
    [ "$(printf '%s' "$OUT" | grep -c '^#')" = 9 ] && ok "per_page=2 — 9건 모두 나옴" || bad "페이지 처리로 건수가 틀림" "$OUT"
    # ---- 겹침 ----
    check "overlap — #20 과 같은 파일(docs/a.md)을 고친 #21" 0 "#21 (origin/issue/21-b" "" -- env STUB_ME=dev1 $I overlap 20
    fcheck "overlap — 파일을 직접 줘도 됨" 0 "#20 " "" -- env STUB_ME=dev1 $I overlap 99 docs/a.md
    fcheck "overlap — 겹침 없는 파일" 0 "겹치는 이슈: 없음" "" -- env STUB_ME=dev1 $I overlap 99 nothing.txt
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/issues/pass"
  ) || { bad "이슈 조회 · 담당자 · 마일스톤"; return; }
  PASS="$(cat "$W/issues/pass")"
}

# AI 도구 변경 완료 처리 (#327 · 지침 3.14-7) — issues.sh tool-done (실제 git · 가짜 gh)
t_tooldone() {
  echo "[issues] AI 도구 변경 완료 처리 tool-done (#327) — prod 머지 기준 · 릴리스 · 마일스톤 없이"
  mkrepo td || { bad "tool-done 시험 레포 준비 실패"; return; }
  local work="$W/td/work" stub="$W/td/stub" now today AX="$W/td/ax-wt"
  mkissues_stub "$stub"
  # 가짜 gh 의 완료 코멘트 표시 — AI 도구 변경 머리말도 「완료 있음」으로 센다
  sed -i 's/case "\$body" in "운영 반영 완료 · 배포-"\*) echo Y/case "$body" in "운영 반영 완료 · 배포-"*|"운영 반영 완료 · AI 도구 변경"*) echo Y/' "$stub/gh"
  now="$(date +%s)"; today="$(TZ=Asia/Seoul date +%Y-%m-%d)"
  row() { printf '%s\t%s\t%s\t%s\t\t\t%s\t%s\t\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$5" "$6" "$7" "$8"; }
  { row 90 open dev1 dev2 "$now" "$today" "" "도구 문서"; row 91 open dev1 dev2 "$now" "$today" "" "앱 변경"; row 92 open dev1 dev2 "$now" "$today" 배포-20261215 "마일스톤에 든 도구 문서"; } > "$stub/issues.tsv"
  printf '1\t배포-20261215\topen\t2026-12-15\n' > "$stub/ms.tsv"
  (
    cd "$work" || exit 1
    git checkout -q prod
    echo d90 >> docs/a.md; git commit -qam "#90 도구 문서"
    echo d92 >> docs/a.md; git commit -qam "#92 도구 문서(마일스톤)"
    echo a91 >> backend/src/main/java/A.java; git commit -qam "#91 앱 변경"
    git push -q origin prod 2>/dev/null || exit 1
    git worktree add -q -b issue/90-doc "$AX/90" prod || exit 1
    echo x > "$AX/handoff-90.md"
    printf 'issue/90-doc\t%s\n' "$(git rev-parse prod)" > "$stub/refs.tsv"
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"; R="env STUB_PERM=maintain STUB_ME=rel"
    check "tool-done — 릴리스 담당이 아니면 거부(종료 3)" 3 "릴리스 담당만" "" -- env STUB_PERM=write STUB_ME=dev1 $I tool-done 90 --yes
    check "tool-done — 앱 파일이 들어간 이슈는 거부 · 이유" 1 "AI 도구 변경이 아님" "" -- $R $I tool-done 91 --yes
    check "tool-done — 배포 마일스톤에 든 이슈는 거부" 1 "배포 마일스톤(배포-20261215)에 들어 있음" "" -- $R $I tool-done 92 --yes
    check "tool-done — --yes 없으면 미리보기만(종료 4) · 코멘트 문구 · 릴리스 없음" 4 "코멘트 「운영 반영 완료 · AI 도구 변경 · 릴리스 없음 · prod " "" -- $R $I tool-done 90
    [ ! -s "$stub/log" ] && ok "미리보기 — GitHub 을 바꾸지 않음" || bad "미리보기인데 기록이 있음" "$(cat "$stub/log")"
    check "tool-done --yes — 코멘트 · 닫기 · 정리" 0 "#90 완료 처리 (AI 도구 변경 · 릴리스 없음 · prod " "" -- $R $I tool-done 90 --yes
    grep -q '^COMMENT 90 운영 반영 완료 · AI 도구 변경 · 릴리스 없음 · prod ' "$stub/log" && grep -q '^PATCH 90 .*"state":"closed".*completed' "$stub/log" && ok "완료 코멘트 · 닫기(completed)" || bad "코멘트 · 닫기 기록이 다름" "$(cat "$stub/log")"
    ! grep -q 'MILESTONE\|PATCH-MS' "$stub/log" && ok "마일스톤은 건드리지 않음" || bad "마일스톤을 건드림"
    [ ! -d "$AX/90" ] && ! git rev-parse --verify --quiet refs/heads/issue/90-doc >/dev/null && [ ! -e "$AX/handoff-90.md" ] && grep -qx "DELETE-REF issue/90-doc" "$stub/log" && ok "작업 폴더 · 브랜치 · 원격 · 작업지시서 정리" || bad "정리가 안 됨" "$OUT"
    : > "$stub/log"
    check "다시 실행 — 이미 완료 코멘트가 있으면 코멘트 없이 정리만" 0 "이미 완료 코멘트가 있음" "" -- $R $I tool-done 90 --yes
    ! grep -q '^COMMENT' "$stub/log" && ok "두 번째 실행 — 코멘트를 다시 남기지 않음" || bad "코멘트를 또 남김" "$(cat "$stub/log")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/td/pass"
  ) || { bad "tool-done 시험"; return; }
  PASS="$(cat "$W/td/pass")"
}

# ============================================================ conflict
t_conflict() {
  echo "[conflict] conflict-merge.sh · pr.sh 사전 충돌 확인 — 레포 밖 임시 레포 (실제 git)"
  mkrepo conflict || { bad "시험 레포 준비 실패"; return; }
  local work="$W/conflict/work" ok_before
  (
    cd "$work" || exit 1
    export CONFLICT_DIR="$W/conflict/cw"
    git remote get-url origin >/dev/null || exit 1
    git checkout -q prod && echo "line=base" > docs/c.md && git add -A && git commit -qm "base" && git push -q origin prod 2>/dev/null || exit 1
    git checkout -q qa && git merge -q prod && git push -q origin qa 2>/dev/null; git checkout -q -b dev qa && git push -q origin dev 2>/dev/null
    # #2 는 c.md 를 mine 으로, dev · qa 에 들어간 #1 은 같은 줄을 theirs 로
    git checkout -q -b issue/2-a prod && echo "line=mine" > docs/c.md && git commit -qam "#2 mine" && git push -q origin issue/2-a 2>/dev/null
    git checkout -q dev && echo "line=theirs" > docs/c.md && git commit -qam "#1 theirs" && git push -q origin dev 2>/dev/null
    git checkout -q qa && echo "line=theirs" > docs/c.md && git commit -qam "#1 theirs" && git push -q origin qa 2>/dev/null
    git checkout -q issue/2-a && git fetch -q origin
    CM="bash scripts/conflict-merge.sh"
    check "pr.sh 사전 확인 — dev 와 충돌이면 이슈 브랜치 PR 을 만들지 않음 · 충돌 파일 · conflict-merge 안내" 1 "충돌 파일: docs/c.md" "충돌 사전 확인: 없음" -- bash scripts/pr.sh issue/2-a 2 dev --dry-run
    printf '%s' "$OUT" | grep -qF "conflict-merge.sh 2 dev" && ok "pr.sh — origin/prod 와는 충돌 없음 → 임시 브랜치 안내" || bad "임시 브랜치 안내 없음" "$OUT"
    check "conflict-merge dev — 충돌에서 멈춤 (종료 3) · 직접 풀 파일" 3 "직접 풀 파일:" "" -- $CM 2 dev
    printf '%s' "$OUT" | grep -qF "docs/c.md" && ok "충돌 파일 목록에 docs/c.md" || bad "충돌 파일 없음" "$OUT"
    [ -d "$CONFLICT_DIR/2-dev" ] && ok "작업 폴더가 레포 밖에 만들어짐" || bad "작업 폴더 없음"
    check "같은 임시 브랜치가 이미 있으면 멈춤 · 지우지 않음 (종료 1)" 1 "이미 있습니다" "" -- $CM 2 dev
    [ -d "$CONFLICT_DIR/2-dev" ] && ok "기존 작업 폴더가 그대로 남음" || bad "기존 작업 폴더가 지워짐"
    check "충돌 표시가 남은 채 --finish — 거부 (종료 3)" 3 "충돌 표시" "" -- $CM 2 dev --finish --no-pr
    echo "line=resolved" > "$CONFLICT_DIR/2-dev/docs/c.md"
    check "해결 후 --finish — 머지 커밋 · push · 작업 폴더 정리" 0 "push: conflict/2-dev" "" -- $CM 2 dev --finish --no-pr
    [ ! -d "$CONFLICT_DIR/2-dev" ] && ok "작업 폴더 정리됨" || bad "작업 폴더가 남음"
    [ -n "$(git ls-remote --heads origin conflict/2-dev)" ] && ok "임시 브랜치가 push 됨" || bad "push 안 됨"
    [ "$(git log --merges --format=%s origin/conflict/2-dev -1 2>/dev/null | grep -c .)" = 1 ] && ok "머지 커밋이 하나" || bad "머지 커밋 이상"
    git show origin/conflict/2-dev:docs/c.md | grep -qx "line=resolved" && ok "해결 내용이 머지 커밋에 있음" || bad "해결 내용 없음"
    # rerere — qa 의 같은 충돌은 기억한 대로 풀림(확인만)
    check "conflict-merge qa — rerere 로 풀린 파일로 나옴 (종료 3)" 3 "rerere 로 풀린 파일" "" -- $CM 2 qa
    printf '%s' "$OUT" | grep -A3 "직접 풀 파일" | grep -qF "(없음)" && ok "직접 풀 파일 없음 — 확인만" || bad "rerere 재사용 안 됨" "$OUT"
    grep -qx "line=resolved" "$CONFLICT_DIR/2-qa/docs/c.md" && ok "rerere 가 기억한 해결로 파일이 풀려 있음" || bad "rerere 해결 아님" "$(cat "$CONFLICT_DIR/2-qa/docs/c.md")"
    d="$(git -C "$CONFLICT_DIR/2-qa" diff -- docs/c.md)"; [ -n "$d" ] && printf '%s' "$d" | grep -qF "line=resolved" && ok "rerere 재사용 직후 안내 명령(git -C <작업 폴더> diff -- <파일>) 출력이 해결 내용을 담음" || bad "안내 명령 출력이 비었거나 해결 내용 없음" "$d"
    check "--abort — 머지만 취소 · 브랜치는 지우지 않음" 0 "머지 취소" "" -- $CM 2 qa --abort
    [ ! -d "$CONFLICT_DIR/2-qa" ] && git rev-parse --verify --quiet refs/heads/conflict/2-qa >/dev/null && ok "작업 폴더만 정리 · 브랜치는 남음" || bad "abort 결과 이상"
    check "충돌 없는 이슈 — 사전 확인 없음 · conflict-merge 도 바로 마무리" 0 "충돌 없음" "" -- bash -c "git checkout -q -b issue/3-b prod && echo x > docs/d.md && git add -A && git commit -qm '#3 d' && git push -q origin issue/3-b 2>/dev/null; $CM 3 dev --no-pr"
    # #259 — 충돌이 아닌 머지 실패(git 사용자 정보 없음)는 「충돌」이 아니라 종료 2 · git 오류 원문
    # #342 — 시스템 · 전역 git 설정(PC 마다 다른 사용자 정보)을 막아 PC 설정과 무관하게 사용자 정보가 없게 한다
    : > "$W/no-gitconfig"
    git checkout -q -b issue/5-e prod && echo x > docs/e.md && git add -A && git commit -qm '#5 e' && git push -q origin issue/5-e 2>/dev/null
    check "충돌 아닌 머지 실패(사용자 정보 없음) — 충돌 아님 · 종료 2 · 직접 풀 파일 목록 없음" 2 "충돌 아님" "직접 풀 파일" -- env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="$W/no-gitconfig" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true $CM 5 dev --no-pr
    printf '%s' "$OUT" | grep -qiE 'identity|ident|user\.|email|name' && ok "git 오류 원문이 출력에 있음" || bad "git 오류 원문 없음" "$OUT"
    check "머지 실패 뒤 --abort 로 정리" 0 "머지 취소" "" -- $CM 5 dev --abort
    check "pr.sh 사전 확인 — 충돌 없으면 한 줄만 · 멈추지 않음" 0 "충돌 사전 확인: 없음" "" -- bash scripts/pr.sh issue/3-b 3 dev --dry-run
    printf '%s' "$OUT" | grep -qiE 'closes|fixes|resolves' && bad "PR 본문에 닫는 키워드" "$OUT" || ok "PR 본문에 닫는 키워드 없음 (#<번호>만)"
    # #260 A안 — 기본 해결 폴더 = 이슈 작업 폴더 안 .conflict/<대상> (CONFLICT_DIR 없이)
    unset CONFLICT_DIR
    IW6="$W/conflict/iw6"
    git worktree add -q "$IW6" -b issue/6-f prod || exit 1
    ( cd "$IW6" && echo "line=mine6" > docs/c.md && git commit -qam "#6 mine" && git push -q origin issue/6-f 2>/dev/null ) || exit 1
    check "A안 — 이슈 작업 폴더가 없으면 멈춤 · 아무것도 만들지 않음" 2 "작업 폴더" "" -- $CM 3 dev
    check "A안 — dev 충돌 시작: 해결 폴더가 이슈 작업 폴더 안 .conflict/dev (종료 3)" 3 "iw6/.conflict/dev" "" -- $CM 6 dev
    [ -e "$IW6/.conflict/dev/.git" ] && ok ".conflict/dev 가 worktree 로 만들어짐" || bad ".conflict/dev 없음" "$OUT"
    git -C "$IW6" add -A >/dev/null 2>&1
    git -C "$IW6" diff --cached --name-only | grep -q '^\.conflict' && bad ".conflict/ 가 바깥 git add -A 에 스테이징됨" || ok "바깥 git add -A 에 .conflict/ 가 섞이지 않음 (info/exclude)"
    [ "$(git -C "$IW6" branch --show-current)" = issue/6-f ] && ok "이슈 브랜치 폴더는 그대로 issue/6-f" || bad "이슈 브랜치 폴더 변함"
    # 3.14 정리: 해결 폴더가 남은 작업 폴더는 지우지 않음 (gh_issue_cleanup 의 판단 부분)
    sub="$(git worktree list --porcelain | sed -n 's/^worktree //p' | grep -F -- "$(git -C "$IW6" rev-parse --show-toplevel)/" | head -1)"
    [ -n "$sub" ] && ok "작업 폴더 안 해결 worktree 가 목록에 잡힘 (정리가 건너뛸 근거)" || bad "해결 worktree 안 잡힘"
    echo "line=resolved6" > "$IW6/.conflict/dev/docs/c.md"
    check "A안 — --finish: 머지 커밋 · push · 해결 폴더 정리" 0 "작업 폴더 정리" "" -- $CM 6 dev --finish --no-pr
    [ ! -e "$IW6/.conflict/dev" ] && ok "해결 폴더 정리됨" || bad "해결 폴더 남음"
    git worktree remove -f "$IW6" 2>/dev/null
    # 3.14 정리 — 해결 폴더(.conflict/)가 남은 작업 폴더는 지우지 않고 건너뜀 (#260 · 5절 6번)
    IW8="$W/conflict/iw8"; git worktree add -q "$IW8" -b issue/8-g prod && git worktree add -q --no-track -b conflict/8-dev "$IW8/.conflict/dev" prod || exit 1
    out="$(bash -c ". scripts/gh-lib.sh; gh_repo() { echo t/s; }; gh_() { return 0; }; gh_issue_cleanup 8" 2>&1)"; rc=$?
    [ "$rc" = 1 ] && printf '%s' "$out" | grep -qF "해결 폴더(worktree)가 남아 있음" && [ -d "$IW8/.conflict/dev" ] && [ -d "$IW8" ] && ok "정리 — 해결 폴더가 남은 작업 폴더는 건너뜀 · 아무것도 지우지 않음" || bad "정리가 해결 폴더를 건너뛰지 않음 (종료 $rc)" "$out"
    git worktree remove -f "$IW8/.conflict/dev" && git branch -q -D conflict/8-dev
    out="$(bash -c ". scripts/gh-lib.sh; gh_repo() { echo t/s; }; gh_() { return 0; }; gh_issue_cleanup 8" 2>&1)"; rc=$?
    [ "$rc" = 0 ] && [ ! -d "$IW8" ] && ok "해결 폴더를 치운 뒤에는 정리가 작업 폴더를 지움" || bad "해결 폴더 없는 정리 이상 (종료 $rc)" "$out"
    check "대상이 prod 면 거부 (이슈 브랜치에서 prod 머지)" 1 "대상은 dev · qa" "" -- $CM 3 prod
    check "이슈 브랜치가 없으면 멈춤" 1 "이슈 브랜치가 없습니다" "" -- $CM 99 dev
    # #286 — PR 뒤 GitHub 판정 확인 (가짜 gh · 사전 확인은 깨끗한 브랜치)
    git checkout -q -b issue/12-z prod && echo "z" > docs/z.md && git add -A && git commit -qm "#12 z" && git push -q origin issue/12-z 2>/dev/null
    mkdir -p "$W/conflict/stub"; cat > "$W/conflict/stub/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api repos/"*) echo maintain ;;
  "issue view") echo "제목-12" ;;
  "pr list") exit 0 ;;
  "pr create") echo "https://github.com/t/s/pull/77" ;;
  "pr view") case "$*" in *mergeable*) printf '%s
' "${STUB_MG:-MERGEABLE}" ;; *) echo "https://github.com/t/s/pull/77" ;; esac ;;
  *) exit 0 ;;
esac
GHEOF
    chmod +x "$W/conflict/stub/gh"
    PRX=(env "PATH=$W/conflict/stub:$PATH" PR_JUDGE_TRIES=2 PR_JUDGE_SLEEP=0)
    check "GitHub 판정 충돌 없음 — 출력은 지금과 같음(판정 문구 없음 · 종료 0)" 0 "충돌 사전 확인: 없음" "GitHub 판정" -- "${PRX[@]}" bash scripts/pr.sh issue/12-z 12 dev
    check "사전 확인은 깨끗한데 GitHub 가 CONFLICTING — 알리고 멈춤 · 다음 할 일" 1 "GitHub 판정: PR #77 이 dev 와 충돌(CONFLICTING)" "" -- "${PRX[@]}" STUB_MG=CONFLICTING bash scripts/pr.sh issue/12-z 12 dev
    printf '%s' "$OUT" | grep -qF "conflict-merge.sh 12 dev" && ok "충돌 판정 — 다음 할 일 안내" || bad "다음 할 일 없음" "$OUT"
    check "GitHub 판정을 못 받으면 「판정 못 함」 · 사전 확인 결과로 계속(종료 0)" 0 "GitHub 판정: 못 함(UNKNOWN)" "" -- "${PRX[@]}" STUB_MG=UNKNOWN bash scripts/pr.sh issue/12-z 12 dev
    # --finish 에서 폴더 삭제 실패 — 안내 문구 (git 을 가짜로 바꿔 worktree remove 만 실패시킴)
    mkdir -p "$W/conflict/gitstub"; cat > "$W/conflict/gitstub/git" <<GEOF
#!/usr/bin/env bash
case "\$*" in *"worktree remove"*) exit 1 ;; esac
exec "$(command -v git)" "\$@"
GEOF
    chmod +x "$W/conflict/gitstub/git"
    git checkout -q -b issue/13-y prod && echo "line=mine13" > docs/c.md && git commit -qam "#13 mine" && git push -q origin issue/13-y 2>/dev/null && git fetch -q origin
    $CM 13 dev >/dev/null 2>&1
    out="$(env PATH="$W/conflict/gitstub:$PATH" bash scripts/conflict-merge.sh 13 dev --abort 2>&1)"; rc=$?
    [ "$rc" != 0 ] && printf '%s' "$out" | grep -qF "작업 위치가 그 폴더 안이면 나와서" && ok "--abort 폴더 삭제 실패 — 나와서 다시 안내" || bad "삭제 실패 안내 없음 (종료 $rc)" "$out"
    $CM 13 dev --abort >/dev/null 2>&1
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/conflict/pass"
  ) || { bad "충돌 해결 임시 브랜치"; return; }
  PASS="$(cat "$W/conflict/pass")"
}

# ============================================================ handoff
t_handoff() {
  echo "[handoff] start.sh 인계 블록 (#208) — 가짜 gh · 실제 git (origin 은 같은 폴더의 bare)"
  mkrepo handoff || { bad "시험 레포 준비 실패"; return; }
  local work="$W/handoff/work" stub="$W/handoff/stub" bare="$W/handoff/origin.git"
  mkdir -p "$stub"; : "$bare"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
case "$*" in
  "auth status") exit 0 ;;
  "api repos/"*" --jq"*) echo write ;;
  "api user "*) echo dev1 ;;
  "issue view "*"--json state,title"*) echo -e "OPEN\t인계 시험 이슈" ;;
  "issue view "*"--json title"*) echo "인계 시험 이슈" ;;
  "issue view "*"--json assignees"*) [ -e "$D/noassignee" ] && echo "" || echo "dev2,dev3" ;;
  "issue view "*"--json milestone"*) [ -e "$D/nomilestone" ] && echo "" || echo "배포-20261215" ;;
  "issue view "*"--json body"*) [ -e "$D/failbody" ] && exit 1; cat "$D/body.md" ;;
  "issue comment "*) echo "$*" >> "$D/comments.log"; [ -e "$D/failcomment" ] && exit 1; exit 0 ;;
  *) echo "가짜 gh: 모르는 호출 $*" >&2; exit 1 ;;
esac
STUB
  chmod +x "$stub/gh"
  printf '## 목적\nA.java 의 검증을 고친다.\n\n## 영향 범위\nBE `backend/src/main/java/A.java` · 문서 docs/a.md\n' > "$stub/body.md"
  (
    cd "$work" || exit 1
    git checkout -q prod && git fetch -q origin 2>/dev/null
    # 다른 열린 이슈 브랜치 #7 이 A.java 를 고침
    git checkout -q -b issue/7-other origin/prod && echo "// other" >> backend/src/main/java/A.java && git commit -qam "#7 other" && git push -q origin issue/7-other 2>/dev/null
    git checkout -q prod
    # issues.sh 대역 — 실제 overlap 처럼 git 으로 파일이 겹치는 다른 이슈 브랜치를 찾아 같은 모양으로 출력
    cat > scripts/issues.sh <<'FAKE'
#!/usr/bin/env bash
[ "$1" = overlap ] || exit 1
n="$2"; shift 2; files=("$@")
if [ "${#files[@]}" = 0 ]; then mapfile -t files < <(git diff --name-only "origin/prod...origin/issue/$n-validate"); fi
for b in $(git for-each-ref --format='%(refname:short)' refs/remotes/origin/issue/); do
  on="$(printf '%s' "$b" | sed -E 's#^origin/issue/([0-9]+)-.*#\1#')"; [ "$on" != "$n" ] || continue
  c="$(comm -12 <(printf '%s\n' "${files[@]}" | sort -u) <(git diff --name-only "origin/prod...$b" | sort -u))"
  [ -n "$c" ] && echo "#$on ($b · 작업 중) — 겹치는 파일 $(printf '%s\n' "$c" | grep -c .)개: $(printf '%s\n' "$c" | tr '\n' ' ')"
done
exit 0
FAKE
    export PATH="$stub:$PATH" WORKTREE_DIR="$W/handoff/wt"
    check "시작 — 첫 지시에 인계 블록 · 이슈 본문 원문" 0 "## 인계 블록 (자동 생성" "" -- bash scripts/start.sh 5 validate --from abc12345
    for k in "- 목적: #5 인계 시험 이슈 — A.java 의 검증을 고친다." "- 현재 상태: 담당자 @dev2 @dev3 · 마일스톤 배포-20261215 · 진행 단계 작업 중" "이 이슈 브랜치(issue/5-validate)만" "지시된 단계: 수정 · 로컬 커밋 · push · dev PR · dev 머지 · qa PR · prod PR" "다른 이슈의 파일 · 브랜치를 건드리지 않음" "컴파일 + 고친 부분 관련 테스트" "## 이슈 본문 (원문 · 이슈 #5)" "BE \`backend/src/main/java/A.java\`" "qa · prod 머지" "원래 세션 ID: abc12345"; do
      printf '%s' "$OUT" | grep -qF -- "$k" && ok "첫 지시에 「$k」" || bad "첫 지시에 「$k」 없음" "$OUT"
    done
    # 메시지용 재전송 지시문 (#254) — 첫 지시와 같은 내용(작업지시서 원문까지)을 한 번 더
    for k in "메시지용 재전송 지시문 (#5" "#5 이슈 세션 첫 지시 — 실행 인자로 넘긴 첫 지시가 이미 들어와 진행 중이면" "「#5 첫 지시 받음」" "줄이지 않고 그대로" "5분 안에 첫 응답이 없으면 사람에게 알린다" "현재 폴더로 잡고 남지 않게" "스크립트는 지침 3.18 — **바꾼 스크립트를 부르는 묶음만**" "릴리스 때 다시 돌리지 않음" "전체 실행은 사람이 지시할 때만" "사람이 직접 열기"; do
      printf '%s' "$OUT" | grep -qF -- "$k" && ok "시작 출력에 「$k」" || bad "시작 출력에 「$k」 없음" "$OUT"
    done
    printf '%s' "$OUT" | grep -qE "dev PR 전에 한 번|대응표" && bad "옛 문구 「dev PR 전에 한 번」 · 「대응표」가 남음" "$OUT" || ok "옛 문구 「dev PR 전에 한 번」 · 「대응표」 없음"
    # 지침 기준 한 줄 (#254) — prod 짧은 커밋 + 읽을 파일 · 첫 지시 · 재전송 지시문 각 1
    # 읽을 파일 — 원래 레포 폴더(MAIN) 기준 절대 경로 · start.sh 와 같은 winpath(cygpath -w) 로 만든다(글자 고정 금지)
    local mn mw g; mn="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"; mw() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }; g="$mn/docs/guide"
    RF="AGENTS · $(mw "$mn/docs/ai-work-guide.md")(공통) · $(mw "$g/issue-work.md") · $(mw "$g/issue-session.md") · 필요할 때만: $(mw "$g/conflict.md")(충돌 안내를 받았을 때) · $(mw "$g/script-test.md")(스크립트를 고칠 때) · $(mw "$g/thread.md")(쪼갤 때) · $(mw "$mn/docs/secure-coding.md")(코드를 고칠 때 · AGENTS 4)"
    GL="- 지침 기준: prod $(git rev-parse --short=7 origin/prod) · 읽을 파일: $RF"
    [ "$(printf '%s\n' "$OUT" | grep -cxF -- "$GL")" = 2 ] && ok "시작 — 「지침 기준」 줄(prod 커밋 · 읽을 파일 절대 경로)이 첫 지시 · 재전송 지시문에 각 1" || bad "시작 — 「지침 기준」 줄 이상 (기대: $GL)" "$(printf '%s\n' "$OUT" | grep -F '지침 기준')"
    [ "$(printf '%s\n' "$OUT" | grep -cxF -- "- 지침: 원래 레포 폴더의 읽을 파일 — $RF (형상관리 작업 전 읽음).")" -ge 1 ] && ok "시작 — 작업지시서 1장 「지침:」 줄이 같은 읽을 파일 목록" || bad "시작 — 작업지시서 「지침:」 줄 이상 (기대: $RF)" "$(printf '%s\n' "$OUT" | grep -F -- '- 지침:')"
    [ "$(printf '%s' "$OUT" | grep -cF -- "------ 작업지시서 원문")" = 2 ] && [ "$(printf '%s' "$OUT" | grep -cF "## 이슈 본문 (원문 · 이슈 #5)")" = 2 ] \
      && ok "재전송 지시문에도 이슈 본문 · 작업지시서 원문 (첫 지시와 같은 내용 · 2벌)" || bad "재전송 지시문에 원문 빠짐" "$OUT"
    printf '%s' "$OUT" | sed -n '/^메시지용 재전송 지시문/,$p' | grep -qF "원래 세션 ID: abc12345" && ok "재전송 지시문에 원래 세션 ID" || bad "재전송 지시문에 원래 세션 ID 없음" "$OUT"
    printf '%s' "$OUT" | grep -qF "#7 (origin/issue/7-other" && ok "겹치는 열린 이슈 — 본문에 적힌 A.java 를 고친 #7" || bad "겹침 없음" "$OUT"
    grep -qF "## 인계 블록 (자동 생성" "$W/handoff/wt/handoff-5.md" && ok "작업지시서에도 같은 인계 블록" || bad "작업지시서에 인계 블록 없음"
    grep -qF "## 이슈 본문 (원문" "$W/handoff/wt/handoff-5.md" && bad "작업지시서에 본문 원문이 중복됨" || ok "작업지시서에는 본문 원문을 넣지 않음(정본은 이슈)"
    grep -qF "## 6. 병렬 후보 · 이슈 머지 순서" "$W/handoff/wt/handoff-5.md" && grep -qF "<!-- thread-state:begin -->" "$W/handoff/wt/handoff-5.md" && ok "작업지시서에 6장(병렬 후보 · 머지 순서표) · 7장(스레드 상태) 틀 (#218)" || bad "작업지시서에 6 · 7장 틀 없음"
    # 본문 해시 (#381) — 첫 지시에 넣은 본문을 기록 · pr.sh 가 PR 전에 비교 · ack 로 갱신
    local BH PR381="bash scripts/pr.sh issue/5-validate 5 qa"
    BH="$(git rev-parse --path-format=absolute --git-common-dir)/issue-body/5"
    cp "$stub/body.md" "$W/handoff/body.orig"
    [ -s "$BH" ] && ok "(정상 #381) start — 본문 해시를 git 공용 폴더에 기록" || bad "(#381) 해시 기록 없음"
    echo "// five" >> "$W/handoff/wt/5/backend/src/main/java/A.java"; git -C "$W/handoff/wt/5" commit -qam "#5 five" && git -C "$W/handoff/wt/5" push -q origin issue/5-validate 2>/dev/null
    git fetch -q origin 2>/dev/null
    check "(정상 #381) 본문 그대로 — pr.sh 는 지금과 같음" 0 "[--dry-run] PR:" "이슈 본문" -- $PR381 --dry-run
    printf -- '- [ ] 완료 조건\n' >> "$stub/body.md"; bash scripts/start.sh ack 5 >/dev/null 2>&1
    sed -i 's/^- \[ \] 완료 조건/- [x] 완료 조건/' "$stub/body.md"
    check "(정상 #381) 완료 조건 체크만 바뀜 — 멈추지 않음" 0 "[--dry-run] PR:" "이슈 본문" -- $PR381 --dry-run
    echo "- 범위 추가" >> "$stub/body.md"
    check "(정상 #381) 본문이 바뀜 — PR 을 만들기 전에 멈춤" 1 "이슈 본문이 바뀜" "가짜 gh: 모르는 호출" -- $PR381
    check "(정상 #381) next — 바뀐 본문의 기준은 덮지 않고 메시지에 안내" 0 "start.sh ack 5" "" -- bash scripts/start.sh next 5 dev
    check "(#381) next 뒤에도 pr.sh 는 멈춤" 1 "이슈 본문이 바뀜" "" -- $PR381 --dry-run
    check "(정상 #381) ack — 지금 본문을 보여 주고 기준 갱신" 0 "- 범위 추가" "" -- bash scripts/start.sh ack 5
    check "(정상 #381) 기준 갱신 뒤 pr.sh 진행" 0 "[--dry-run] PR:" "이슈 본문" -- $PR381 --dry-run
    touch "$stub/failbody"
    check "(예외 #381) 본문 조회 실패 — 확인하지 못함 경고 후 진행" 0 "본문을 확인하지 못함" "" -- $PR381 --dry-run
    check "(예외 #381) ack — 조회 실패면 기준을 바꾸지 않음" 2 "기준을 바꾸지 않음" "" -- bash scripts/start.sh ack 5
    rm -f "$stub/failbody" "$BH"
    check "(예외 #381) 해시 기록이 없는 작업 폴더 — 경고만 하고 진행" 0 "본문 기록이 없어" "" -- $PR381 --dry-run
    cp "$W/handoff/body.orig" "$stub/body.md"
    # next — 단계별 지시 (#292) · 작업지시서 3 · 4장 고정 문구 + 이슈 세션에 보낼 메시지
    local HF5="$W/handoff/wt/handoff-5.md" NA
    check "next dev — (정상 #292) 3 · 4장이 바뀌고 메시지가 나옴" 0 "#5 이슈 세션 지시 — dev 반영" "" -- bash scripts/start.sh next 5 dev
    for k in "pr.sh issue/5-validate 5 dev --merge" "pr.sh issue/5-validate 5 qa\` 로 qa PR 을 올리기만" "질문 · 보고는 원래 세션(abc12345)으로" "서명 줄(공동 작성자" "원래 세션의 지시 대기" "이 스크립트는 보내지 않음"; do
      printf '%s' "$OUT" | grep -qF -- "$k" && ok "next dev 메시지에 「$k」" || bad "next dev 메시지에 「$k」 없음" "$OUT"
    done
    sed -n '/^## 3\. 현재 상태/,/^## 5\./p' "$HF5" | grep -qF "수정 · 로컬 커밋 끝" && sed -n '/^## 4\. 다음 할 일/,/^## 5\./p' "$HF5" | grep -qF "한 번에 원래 세션에 보고" && sed -n '/^## 4\. 다음 할 일/,/^## 5\./p' "$HF5" | grep -qF "can-work 5"       && ok "next dev — 작업지시서 3장 · 4장이 단계 문구로 바뀜" || bad "작업지시서 3 · 4장이 안 바뀜" "$(cat "$HF5")"
    grep -qF "## 인계 블록 (자동 생성" "$HF5" && grep -qF "## 5. 이 문서 갱신" "$HF5" && grep -qF "## 6. 병렬 후보" "$HF5" && ok "next — 3 · 4장 밖(인계 블록 · 5 · 6장)은 그대로" || bad "3 · 4장 밖이 바뀜" "$(cat "$HF5")"
    # 경계 — 같은 단계 두 번이면 같은 결과 · --note 없이도 동작 · --note 는 3장에 한 줄
    NA="$(cat "$HF5")"; bash scripts/start.sh next 5 dev >/dev/null 2>&1
    [ "$NA" = "$(cat "$HF5")" ] && ok "(경계 #292) 같은 단계 두 번 — 작업지시서 같은 결과" || bad "(경계 #292) 같은 단계인데 결과가 달라짐" "$(diff <(printf '%s
' "$NA") "$HF5")"
    check "next rework --note — (경계 #292) 결정이 3장 · 메시지에" 0 "재작업 지시(원래 세션): 제목 검증 다시" "" -- bash scripts/start.sh next 5 rework --note "제목 검증 다시"
    grep -qF "재작업 지시(원래 세션): 제목 검증 다시" "$HF5" && ok "next rework — 3장에 결정" || bad "next rework — 3장에 결정 없음" "$(cat "$HF5")"
    for st in plan-ok prod-pr close; do
      check "next $st — 정상 (--note 없이)" 0 "#5 이슈 세션 지시 —" "" -- bash scripts/start.sh next 5 $st
    done
    printf '%s' "$OUT" | grep -qF "start.sh open 5 --new" && ok "next close — 세션 닫기 · 다시 열기 안내" || bad "next close 안내 없음" "$OUT"
    # 결정 댓글 (#306) — --note 가 있으면 이슈 댓글 · 없으면 없음 · 실패는 경고만 · 같은 note 두 번이면 댓글 두 번
    check "next — 꼬리말에 가짜 저장소 시험만으로 완료 보고 금지 (#306)" 0 "가짜 저장소 시험만 돌리고 「완료」라고 보고하지 않는다" "" -- bash scripts/start.sh next 5 dev
    rm -f "$stub/comments.log"
    check "next --note — (정상 #306) 이슈 댓글을 남김" 0 "이슈 #5 댓글 남김" "" -- bash scripts/start.sh next 5 dev --note "제목은 100자"
    grep -qF "issue comment 5 --body 원래 세션 결정 ($(date +%F) · dev): 제목은 100자" "$stub/comments.log" && ok "댓글 내용 — 원래 세션 결정 (날짜 · 단계): note" || bad "댓글 내용 이상" "$(cat "$stub/comments.log" 2>&1)"
    grep -qF "결정(원래 세션): 제목은 100자" "$HF5" && ok "--note — 3장 갱신도 함께" || bad "3장에 결정 없음" "$(cat "$HF5")"
    NA="$(cat "$HF5")"; bash scripts/start.sh next 5 dev --note "제목은 100자" >/dev/null 2>&1
    [ "$(grep -c . "$stub/comments.log")" = 2 ] && [ "$NA" = "$(cat "$HF5")" ] && ok "(경계 #306) 같은 단계 · 같은 note 두 번 — 댓글 2건 · 3 · 4장 같은 결과" || bad "(경계 #306) 두 번 실행 결과 이상" "$(cat "$stub/comments.log")"
    rm -f "$stub/comments.log"
    check "next — (예외 #306) --note 없으면 댓글 없음" 0 "#5 이슈 세션 지시 — dev 반영" "" -- bash scripts/start.sh next 5 dev
    [ ! -e "$stub/comments.log" ] && ok "--note 없음 — 댓글 호출 없음" || bad "--note 없는데 댓글이 남음" "$(cat "$stub/comments.log")"
    touch "$stub/failcomment"
    check "next --note — (예외 #306) 댓글 실패는 경고 후 나머지 계속 (종료 0)" 0 "#5 이슈 세션 지시 — dev 반영" "" -- bash scripts/start.sh next 5 dev --note "실패 시험"
    printf '%s' "$OUT" | grep -qF "댓글을 남기지 못했습니다" && grep -qF "결정(원래 세션): 실패 시험" "$HF5" && ok "댓글 실패 — 경고 · 3장 갱신 · 메시지 출력은 그대로" || bad "댓글 실패 처리 이상" "$OUT"
    rm -f "$stub/failcomment" "$stub/comments.log"
    bash scripts/start.sh next 5 close >/dev/null 2>&1   # 아래 #292 시험은 close 문구가 들어 있는 상태에서 시작
    # 예외 — 모르는 단계 · 작업지시서 없음 · 제목 못 찾음은 바꾸지 않고 멈춤
    check "next — (예외 #292) 모르는 단계는 거절" 2 "모르는 단계: zzz" "" -- bash scripts/start.sh next 5 zzz
    check "next — (예외 #292) 작업지시서가 없으면 멈춤" 2 "작업지시서가 없습니다" "" -- bash scripts/start.sh next 99 dev
    sed -i 's/^## 4\. 다음 할 일/## 4 다음 할 일/' "$HF5"; NA="$(cat "$HF5")"   # 거절 실행 전 내용 (#334 — 전후 비교)
    check "next — (예외 #292) 4장 제목을 못 찾으면 멈춤" 2 "제목을 하나씩 찾지 못했습니다" "" -- bash scripts/start.sh next 5 dev
    [ "$NA" = "$(cat "$HF5")" ] && ok "(예외 #292) 제목을 못 찾으면 작업지시서를 바꾸지 않음 (거절 실행 전후 내용이 같음 · #334)" || bad "(예외 #292) 제목을 못 찾았는데 파일이 바뀜" "$(diff <(printf '%s' "$NA") "$HF5" | head -5)"
    sed -i 's/^## 4 다음 할 일/## 4. 다음 할 일/' "$HF5"
    # AI 도구 변경 (#327 · 지침 3.4-7) — dev · close 단계 문구가 qa+prod · tool-done 으로 바뀜 (일반 이슈 #5 는 위에서 그대로)
    git checkout -q -b issue/56-tools origin/prod && echo "// d" >> docs/a.md && git commit -qam "#56 문서" && git push -q origin issue/56-tools 2>/dev/null; git checkout -q prod
    sed 's#issue/5-validate#issue/56-tools#g' "$HF5" > "$W/handoff/wt/handoff-56.md"
    check "next dev — (정상 #327) AI 도구 변경이면 qa+prod 로 올리기 · --tests 안 씀 (#334)" 0 "pr.sh issue/56-tools 56 qa+prod" "--tests" -- bash scripts/start.sh next 56 dev
    printf '%s' "$OUT" | grep -qF "QAS · PROD 릴리스 없음" && ok "next dev — AI 도구 변경 문구에 「QAS · PROD 릴리스 없음」" || bad "AI 도구 변경 문구 없음" "$OUT"
    check "next close — (정상 #327) AI 도구 변경이면 issues.sh tool-done 안내" 0 "issues.sh tool-done 56" "" -- bash scripts/start.sh next 56 close
    check "next dev — (회귀 #327) 일반 이슈는 qa 만(qa+prod · tool-done 문구 없음)" 0 "pr.sh issue/5-validate 5 qa\` 로 qa PR 을 올리기만" "qa+prod" -- bash scripts/start.sh next 5 dev
    # 이미 시작한 이슈 (#254) — 종료 1 그대로 · open --new 안내
    check "이미 있음(원격 브랜치) — (회귀 #254) 멈추고 open 5 --new 안내" 1 "bash scripts/start.sh open 5 --new" "" -- bash scripts/start.sh 5 validate --from abc12345
    printf '%s' "$OUT" | grep -qF "원격에 #5 이슈 브랜치가 이미 있습니다" && ok "이미 있음 — 원인(원격 브랜치)도 출력" || bad "이미 있음 원인 없음" "$OUT"
    if F; then
    mkdir -p "$W/handoff/wt/6"
    check "이미 있음(작업 폴더) — 멈추고 open 6 --new 안내" 1 "bash scripts/start.sh open 6 --new" "" -- bash scripts/start.sh 6 other --from abc12345
    printf '%s' "$OUT" | grep -qF "작업 폴더가 이미 있습니다" && ok "이미 있음 — 원인(작업 폴더)도 출력" || bad "작업 폴더 이미 있음 원인 없음" "$OUT"
    rmdir "$W/handoff/wt/6"
    else skip 2; fi
    fcheck "새 작업지시서를 thread.sh plan-check 가 읽음 — 병렬 후보 없음 → 순차 (#218)" 0 "병렬 후보 없음" "" -- bash scripts/thread.sh plan-check "$W/handoff/wt/handoff-5.md"
    # 작업지시서 원문을 첫 지시에 넣음 (#229) — 이슈 세션은 레포 밖 파일을 열지 않음 · 갱신은 원래 세션
    check "시작 — 첫 지시에 작업지시서 원문 (#229)" 0 "------ 작업지시서 원문" "handoff-5.md 작업지시서를 읽고" -- bash scripts/start.sh open 5 --new
    for k in "아래 작업지시서 원문(3장 · 4장 갱신분 포함)의 4장" "## 4. 다음 할 일" "## 5. 이 문서 갱신 (원래 세션)" "원래 세션이** 3장(현재 상태)과 4장" "이슈 세션은 prod PR 머지까지 연다" "이슈 본문 = 지금 유효한 내용" "------ 작업지시서 끝 ------" "추가 접근 경로는 원래 레포 폴더("; do
      printf '%s' "$OUT" | grep -qF -- "$k" && ok "첫 지시에 「$k」" || bad "첫 지시에 「$k」 없음" "$OUT"
    done
    [ "$(printf '%s' "$OUT" | grep -cF "## 인계 블록 (자동 생성")" = 2 ] && [ "$(printf '%s' "$OUT" | grep -cF "## 인계 블록 — 위의 최신 블록 참고")" = 2 ] \
      && ok "인계 블록은 지시마다 최신 것 하나만(작업지시서 원문 쪽은 뺌 · 첫 지시 · 재전송 지시문 각 1)" || bad "인계 블록이 중복됨" "$OUT"
    printf '%s' "$OUT" | grep -qF "메시지용 재전송 지시문 (#5" && ok "open --new 에도 메시지용 재전송 지시문" || bad "open --new 에 재전송 지시문 없음" "$OUT"
    [ "$(printf '%s\n' "$OUT" | grep -cxF -- "$GL")" = 2 ] && ok "open --new — 「지침 기준」 줄이 첫 지시 · 재전송 지시문에 각 1" || bad "open --new — 「지침 기준」 줄 이상" "$(printf '%s\n' "$OUT" | grep -F '지침 기준')"
    # prod 커밋을 못 읽으면 「확인하지 못함」 · 멈추지 않음 — origin/prod 를 잠시 지우고 fetch 도 실패하게
    local psha ourl; psha="$(git rev-parse origin/prod)"; ourl="$(git remote get-url origin)"
    git update-ref -d refs/remotes/origin/prod; git remote set-url origin "$W/handoff/없는-origin.git"
    check "open --new — (회귀 #254) prod 커밋을 못 읽으면 「지침 기준: prod 확인하지 못함」 · 멈추지 않음" 0 "- 지침 기준: prod 확인하지 못함 · 읽을 파일: AGENTS" "" -- bash scripts/start.sh open 5 --new
    git remote set-url origin "$ourl"; git update-ref refs/remotes/origin/prod "$psha"
    printf '%s' "$OUT" | grep -qF "접근 허용" && bad "옛 문구 「접근 허용」이 남음" "$OUT" || ok "옛 문구 「원래 레포 폴더 접근 허용」 없음"
    if F; then
    echo "- 원래 세션 갱신 표지 229" >> "$W/handoff/wt/handoff-5.md"
    check "open(이어서) — 이어서 할 지시에도 갱신된 작업지시서 원문" 0 "원래 세션 갱신 표지 229" "작업지시서를 다시 읽고" -- bash scripts/start.sh open 5
    mv "$W/handoff/wt/handoff-5.md" "$W/handoff/handoff-5.bak"
    check "작업지시서가 없으면 — 다시 만들고 그 원문을 넣음 · 멈추지 않음" 0 "작업지시서가 없어 다시 만듦" "" -- bash scripts/start.sh open 5 --new
    printf '%s' "$OUT" | grep -qF -- "------ 작업지시서 원문" && ok "다시 만든 작업지시서 원문이 첫 지시에" || bad "다시 만든 작업지시서 원문 없음" "$OUT"
    mv -f "$W/handoff/handoff-5.bak" "$W/handoff/wt/handoff-5.md"
    else skip 3; fi
    if F; then
    rm -f "$stub/.x"; touch "$stub/noassignee" "$stub/nomilestone"
    check "담당자 · 마일스톤이 없으면 「미지정」 · 「없음」" 0 "담당자 미지정 · 마일스톤 없음" "" -- bash scripts/start.sh open 5 --new
    rm -f "$stub/noassignee" "$stub/nomilestone"
    else skip 1; fi
    if F; then
    check "open --new — 진행 단계는 브랜치 변경이 있으면 변경 파일 기준 겹침" 0 "인계 블록" "" -- bash -c "cd '$W/handoff/wt/5' && echo '// mine' >> backend/src/main/java/A.java && git commit -qam '#5 mine' && git push -q origin issue/5-validate 2>/dev/null; cd '$work' && bash scripts/start.sh open 5 --new"
    printf '%s' "$OUT" | grep -qF "겹치는 파일 1개: backend/src/main/java/A.java" && ok "open --new — 변경 파일 기준으로 #7 과 겹침" || bad "변경 파일 기준 겹침 아님" "$OUT"
    else skip 2; fi
    touch "$stub/failbody"
    check "GitHub 조회 실패 — (회귀 #208) 멈추지 않고 「확인하지 못함」" 0 "## 이슈 본문 (원문) — 확인하지 못함" "" -- bash scripts/start.sh open 5 --new
    rm -f "$stub/failbody"
    # PC 별 로컬 설정 local.env (#291) — 임시 폴더(WORKTREE_DIR)에만 만든다 · 실제 ax-wt/local.env 는 건드리지 않음
    local LE="$W/handoff/wt/local.env" o1 o2 o3 o4 baseline
    baseline="$(bash scripts/start.sh open 5 --new 2>&1)"
    printf '%s' "$baseline" | grep -qF "이 PC 에서 여는 방법" && bad "(경계 #291) local.env 가 없는데 「여는 방법」 줄이 나옴" "$baseline" || ok "(경계 #291) local.env 가 없으면 「여는 방법」 줄 없음"
    printf '%s' "$baseline" | grep -qF "원래 세션 ID: <원래 세션 ID — 이 지시를 주는 세션이 채움>" && ok "(경계 #291) local.env 가 없으면 --from 없을 때 자리표시 그대로" || bad "(경계 #291) 자리표시가 아님" "$baseline"
    printf 'ORIGIN_SESSION=sess-local1
ISSUE_SESSION_OPEN=app
ISSUE_SESSION_MODEL=model-x
' > "$LE"
    o1="$(bash scripts/start.sh open 5 --new 2>&1)"
    printf '%s' "$o1" | grep -qF "원래 세션 ID: sess-local1" && ok "(정상 #291) --from 없이 local.env 의 ORIGIN_SESSION 이 첫 지시에" || bad "(정상 #291) ORIGIN_SESSION 채움 실패" "$o1"
    [ "$(printf '%s
' "$o1" | tail -1)" = "이 PC 에서 여는 방법: 앱의 세션 만들기 기능으로 연다 (터미널 창 열기는 쓰지 않음) · 이슈 세션 모델 model-x" ] && ok "(정상 #291) 출력 끝에 「이 PC 에서 여는 방법」 한 줄(app · 모델)" || bad "(정상 #291) 여는 방법 줄 이상" "$(printf '%s
' "$o1" | tail -3)"
    printf '%s' "$o1" | grep -qE '^세션을 옮길 작업 폴더 \(이 표기 그대로\): .*\\' && ! printf '%s' "$o1" | grep -E '^세션을 옮길 작업 폴더' | grep -q '/' && printf '%s' "$o1" | grep -qE '^세션 열 폴더: ' && ok "(정상 #310 · #367) app 이면 「세션 열 폴더」 · 역슬래시 「세션을 옮길 작업 폴더」 줄(open --new)" || bad "(정상 #310 · #367) app 폴더 줄 없음 · 슬래시 섞임" "$(printf '%s\n' "$o1" | grep '폴더')"
    o2="$(bash scripts/start.sh open 5 --new --from arg-sess9 2>&1)"
    printf '%s' "$o2" | grep -qF "원래 세션 ID: arg-sess9" && ! printf '%s' "$o2" | grep -qF "sess-local1" && ok "(예외 #291) --from 인자가 local.env 보다 우선" || bad "(예외 #291) --from 우선 아님" "$o2"
    printf 'ORIGIN_SESSION=a b!
ISSUE_SESSION_OPEN=bogus
FOO=1
ISSUE_SESSION_MODEL=m1
' > "$LE"
    o3="$(bash scripts/start.sh open 5 --new 2>&1)"; local rc3=$?
    for k in "ORIGIN_SESSION 값이 원래 세션 ID 형식" "ISSUE_SESSION_OPEN 은 app · wt · manual" "모르는 키 「FOO」"; do
      printf '%s' "$o3" | grep -qF -- "$k" && ok "(예외 #291) 잘못된 값 · 모르는 키 무시 안내 「$k」" || bad "(예외 #291) 안내 없음 「$k」" "$o3"
    done
    printf '%s' "$o3" | grep -qF "원래 세션 ID: <원래 세션 ID" && [ "$rc3" = 0 ] && [ "$(printf '%s
' "$o3" | tail -1)" = "이 PC 에서 여는 방법: (ISSUE_SESSION_OPEN 없음 — 지침 3.16-1 순서대로) · 이슈 세션 모델 m1" ] && ok "(예외 #291) 잘못된 값은 쓰지 않고 멈추지도 않음 · 유효한 모델만 반영" || bad "(예외 #291) 잘못된 값 처리 이상" "$o3"
    printf 'ISSUE_SESSION_OPEN=wt
' > "$LE"
    o4="$(bash scripts/start.sh open 5 2>&1)"
    [ "$(printf '%s
' "$o4" | tail -1)" = "이 PC 에서 여는 방법: 새 터미널 창에서 자동 진행으로 연다" ] && ok "(정상 #291) open(이어서) 끝에도 여는 방법 한 줄(wt · 모델 없음)" || bad "(정상 #291) open 끝 줄 이상" "$(printf '%s
' "$o4" | tail -3)"
    printf '%s' "$o4" | grep -qF "세션을 옮길 작업 폴더" && bad "(예외 #310) wt 인데 작업 폴더 줄이 나옴" "$o4" || ok "(예외 #310) wt 이면 작업 폴더 줄 없음 · 없음(baseline)도 같음"
    printf '%s' "$baseline" | grep -qF "세션을 옮길 작업 폴더" && bad "(예외 #310) local.env 없는데 작업 폴더 줄" "$baseline" || true
    printf '%s' "$o1" | grep -qF "[첫 단계 — 작업 폴더로 이동 (지침 3.16-1)]" && printf '%s' "$baseline" | grep -qF "[첫 단계 — 작업 폴더로 이동 (지침 3.16-1)]" && ok "(정상 #367) 첫 지시 맨 앞에 이동 단계 — app · local.env 없음 둘 다(open --new)" || bad "(정상 #367) 첫 지시에 이동 단계 없음" "$o1"
    [ "$(printf '%s\n' "$o1" | grep -n -e '첫 단계 — 작업 폴더로 이동' -e '^작업 폴더: ' | head -1 | grep -c '첫 단계')" = 1 ] && ok "(경계 #367) 이동 단계가 「작업 폴더:」 줄보다 앞" || bad "(경계 #367) 이동 단계가 맨 앞이 아님" "$(printf '%s\n' "$o1" | head -4)"
    printf '%s' "$o1" | grep -qF "AI 도구의 기억(메모)은 읽지 않는다" && ok "(정상 #367) 첫 지시에 기억(메모) 안 읽음 한 줄" || bad "(정상 #367) 메모 안내 없음" "$o1"
    printf '%s' "$o4" | grep -qF "첫 단계 — 작업 폴더로 이동" && bad "(경계 #367) 이어서 할 지시(open)에 이동 단계가 들어감" "$o4" || ok "(경계 #367) 이어서 할 지시(open)에는 이동 단계 없음"
    rm -f "$LE"
    mv scripts/issues.sh "$W/handoff/issues.sh.bak"
    check "issues.sh 가 없으면 — (회귀 #208) 겹침만 「확인하지 못함」 · 멈추지 않음" 0 "scripts/issues.sh 가 이 브랜치에 없음" "" -- bash scripts/start.sh open 5 --new
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/handoff/pass"
  ) || { bad "시작 인계 블록"; return; }
  PASS="$(cat "$W/handoff/pass")"
}

t_thread() {
  local tw="$W/thread"; mkdir -p "$tw"
  (
  W="$tw"; REAL="$HERE"
  export WORKTREE_DIR="$W/ax-wt" NO_FETCH=1
  yes() { if eval "$1"; then ok "$2"; else bad "$2"; fi; }
T="$REAL/thread.sh"
A=backend/src/main/java/x/A.java; B=backend/src/main/java/x/B.java; AT=backend/src/test/java/x/ATest.java; TD=backend/src/test/java/x/
D2=backend/src/main/java/x/Dto.java; FE=frontend/src/App.tsx; API=frontend/src/api.ts; E1=e2e/a.spec; E2=e2e/b.spec

git init -q --bare "$W/origin.git"; git init -q -b prod "$W/repo"; cd "$W/repo" || exit 2
git remote add origin "$W/origin.git"; mkdir -p scripts backend/src/main/java/x backend/src/test/java/x frontend/src e2e
cp "$REAL/check-mix.sh" scripts/ 2>/dev/null
for f in $A $B backend/src/main/java/x/Dto.java $AT $FE $API backend/build.gradle frontend/package.json $E1 $E2 README.md; do printf 'line1\nbase\nline3\n' > "$f"; done
MG=backend/src/main/resources/db/migration; mkdir -p $MG; echo "create1;" > $MG/V1__init.sql; echo "create2;" > $MG/V2__more.sql
git add -A 2>/dev/null; git commit -qm "초기"; git push -q origin prod
# 열린 원격 브랜치들 (--others 시험 · 충돌 시험용)
git switch -q -c issue/8-other prod; sed -i 's/base/other8/' $A; git commit -qam "#8 A"; git push -q origin issue/8-other
git switch -q -c issue/6-done prod; sed -i 's/base/done6/' $B; git commit -qam "#6 B"; git push -q origin issue/6-done; git switch -q prod; git merge -q --ff-only issue/6-done; git push -q origin prod
git switch -q -c qa prod; for f in $A $D2 $FE $API frontend/package.json; do sed -i 's/base/qa-side/' $f; done; git commit -qam "qa 쪽 변경"; git push -q origin qa; git switch -q prod
git switch -q -c issue/9-conf prod; for f in $A $D2 $FE $API frontend/package.json; do sed -i 's/base/issue9-side/' $f; done; git commit -qam "#9 충돌 시험"; git push -q origin issue/9-conf; git switch -q prod
git switch -q -c issue/10-mig prod; echo "create3;" > $MG/V3__other.sql; git add -A; git commit -qm "#10 마이그레이션"; git push -q origin issue/10-mig; git switch -q prod
git fetch -q origin
git worktree add -q --no-track -b issue/7-feature "$W/ax-wt/7" origin/prod; git -C "$W/ax-wt/7" push -q -u origin issue/7-feature
IW="$W/ax-wt/7"; CF="원래 세션 확인(2026-12-10): 로컬 커밋까지"

plan() { printf '%s\n' '| 스레드 | 담당 파일 | 읽기만 | 빌드 | 완료 조건 |' '|---|---|---|---|---|' "$@" > "$W/$PN"; }

echo "== plan-check (일반 모드)"
PN=ok.md; plan "| t1 | $A, $TD | backend/src/main/java/x/Dto.java | backend | ATest 통과 |" "| t2 | $FE, $API | - | frontend | 타입 검사 |" "| t3 | $E1, $E2 | - | - | 스펙 작성 |"
check "통과: 모듈별 빌드 · 겹침 없음" 0 "스레드 계획 검사: 통과" "" -- bash "$T" plan-check "$W/ok.md"
printf '%s' "$OUT" | grep -q "이슈 댓글용 한 줄.*병렬 진행" && ok "통과 시 이슈 댓글용 한 줄(병렬 진행)" || bad "댓글 한 줄 없음" "$OUT"
PN=ov.md; plan "| t1 | $A, $TD | - | - | a |" "| t2 | backend/src/main/java/x/, $FE | - | - | b |"
if F; then
check "담당 겹침 → 순차" 1 "담당 겹침" "" -- bash "$T" plan-check "$W/ov.md"
printf '%s' "$OUT" | grep -q "이슈 댓글용 한 줄.*병렬 안 함 — 담당 겹침" && ok "실패 시 이슈 댓글용 한 줄(병렬 안 함 + 사유)" || bad "병렬 안 함 한 줄 없음" "$OUT"
else skip 2; fi
PN=sh.md; plan "| t1 | $A, backend/build.gradle | - | - | a |" "| t2 | $B, $FE | - | - | b |"
fcheck "공유 파일 담당 → 순차" 1 "공유 파일" "" -- bash "$T" plan-check "$W/sh.md"
PN=mb.md; plan "| t1 | $A | - | backend | a |" "| t2 | $B, $FE, $API | - | backend | b |"
fcheck "같은 모듈 빌드 겹침 → 순차" 1 "같은 모듈 빌드 겹침" "" -- bash "$T" plan-check "$W/mb.md"
PN=mo.md; plan "| t1 | $A | - | backend | a |" "| t2 | $B, $FE, $API | - | - | b |"
fcheck "빌드하는 모듈에 다른 스레드가 담당 경로 → 순차" 1 "컴파일에 섞임" "" -- bash "$T" plan-check "$W/mo.md"
PN=bv.md; plan "| t1 | $A, $AT | - | gradle | a |" "| t2 | $FE, $API | - | - | b |"
fcheck "빌드 칸에 모르는 모듈" 1 "빌드 칸은" "" -- bash "$T" plan-check "$W/bv.md"
PN=rd.md; plan "| t1 | $A, $AT | $B | - | a |" "| t2 | $B, $FE | - | - | b |"
fcheck "다른 스레드 담당 파일을 읽음 → 순차" 1 "서로 기다리는" "" -- bash "$T" plan-check "$W/rd.md"
PN=f4.md; plan "| t1 | $A | - | - | a |" "| t2 | $B | - | - | b |" "| t3 | $FE | - | - | c |" "| t4 | $API | - | - | d |"
fcheck "스레드 4개 → 순차" 1 "최대 3개" "" -- bash "$T" plan-check "$W/f4.md"
PN=sm.md; plan "| t1 | $A | - | - | a |" "| t2 | $FE | - | - | b |"
fcheck "담당 파일 합계 2개 → 병렬 불필요" 1 "병렬 불필요" "" -- bash "$T" plan-check "$W/sm.md"
PN=wc.md; plan "| t1 | backend/**, $AT | - | - | a |" "| t2 | $FE, $API | - | - | b |"
fcheck "와일드카드 불가" 1 "와일드카드" "" -- bash "$T" plan-check "$W/wc.md"
PN=nd.md; plan "| t1 | $A, $AT | - | - |  |" "| t2 | $B, $FE | - | - | b |"
fcheck "완료 조건 없음" 1 "완료 조건" "" -- bash "$T" plan-check "$W/nd.md"
{ echo "# 작업지시서"; echo "## 5. 이 문서 갱신"; echo "## 6. 병렬 후보 (원래 세션 초안 · 이슈 세션 확인)"; echo "- 병렬 후보: 있음"; cat "$W/ok.md"; } > "$W/handoff-fake.md"
fcheck "작업지시서 6장 표를 그대로 읽음" 0 "스레드 계획 검사: 통과" "" -- bash "$T" plan-check "$W/handoff-fake.md"
printf '# 작업지시서\n## 6. 병렬 후보\n- 병렬 후보: 없음 — 파일 3개\n' > "$W/handoff-none.md"
fcheck "병렬 후보 없음 → 순차 안내 · 이슈 댓글 한 줄" 0 "병렬 안 함" "" -- bash "$T" plan-check "$W/handoff-none.md"

echo "== plan-check --others (열린 원격 브랜치와 겹침 경고)"
PN=po.md; plan "| t1 | $A, $B | - | - | a |" "| t2 | $FE, $E1 | - | - | b |"
if F; then
check "다른 이슈 브랜치(issue/8)가 바꾼 파일 경고" 0 "origin/issue/8-other" "" -- bash "$T" plan-check "$W/po.md" --others --issue 7
printf '%s' "$OUT" | grep -q "origin/qa 가 frontend/src/App.tsx" && ok "qa 가 바꾼 파일 경고" || bad "qa 경고 없음" "$OUT"
printf '%s' "$OUT" | grep -q "issue/6-done" && bad "이미 prod 에 들어간 브랜치(issue/6)는 건너뛰어야 함" "$OUT" || ok "prod 에 이미 들어간 브랜치는 경고 안 함"
else skip 3; fi
fcheck "경고만 — 종료 코드는 그대로(통과)" 0 "스레드 계획 검사: 통과" "" -- bash "$T" plan-check "$W/po.md" --others --issue 7
fcheck "--issue 로 자기 이슈 브랜치는 제외" 0 "" "origin/issue/7-feature" -- bash "$T" plan-check "$W/po.md" --others --issue 7
PN=pq.md; plan "| t1 | $E1, $E2 | - | - | a |" "| t2 | backend/src/main/java/x/Other.java, $TD | - | - | b |" "| t3 | backend/src/other.txt | - | - | c |"
fcheck "겹치는 경로가 없으면 「없음」" 0 "겹치는 담당 경로 없음" "" -- bash "$T" plan-check "$W/pq.md" --others --issue 7

echo "== 머지 순서표 · 마이그레이션 번호 (prod V1 · V2 · 열린 이슈 #10 이 V3)"
ordr() { printf '%s\n' '| 순서 | 이슈 | 이유 | 마이그레이션 |' '|---|---|---|---|' "$@" > "$W/$PN"; }
PN=o-ok.md; ordr "| 1 | #11 | 스키마(기반) 먼저 | V4__post_updated_at.sql |" "| 2 | #12 | 공지 테이블 | V5__notice.sql |"
if F; then
check "순서표 통과 · 다음 빈 번호 안내" 0 "다음 번호 V4" "" -- bash "$T" plan-check "$W/o-ok.md"
printf '%s' "$OUT" | grep -q "머지 순서표만 검사" && ok "스레드 표 없이 순서표만 있어도 검사" || bad "순서표만 검사 안내 없음" "$OUT"
else skip 2; fi
PN=o-open.md; ordr "| 1 | #11 | 먼저 | V3__post_updated_at.sql |"
fcheck "열린 이슈 브랜치와 같은 번호 → 중복 (종료 1)" 1 "마이그레이션 번호 중복: V3" "" -- bash "$T" plan-check "$W/o-open.md"
PN=o-prod.md; ordr "| 1 | #11 | 먼저 | V2__x.sql |"
fcheck "prod 에 이미 있는 번호 → 중복 (종료 1)" 1 "origin/prod" "" -- bash "$T" plan-check "$W/o-prod.md"
PN=o-own.md; ordr "| 1 | #10 | 자기 브랜치 | V3__other.sql |"
fcheck "자기 이슈 브랜치의 같은 마이그레이션은 중복 아님" 0 "겹치지 않음" "" -- bash "$T" plan-check "$W/o-own.md"
PN=o-tdup.md; ordr "| 1 | #11 | 먼저 | V4__a.sql |" "| 2 | #12 | 다음 | V4__b.sql |"
fcheck "표 안에서 번호 중복 → 실패" 1 "표 안 번호 중복: V4" "" -- bash "$T" plan-check "$W/o-tdup.md"
PN=o-ord.md; ordr "| 1 | #11 | 먼저 | V5__a.sql |" "| 2 | #12 | 다음 | V4__b.sql |"
fcheck "순서와 번호가 어긋나면 경고 (종료 0)" 0 "순서와 번호가 어긋남" "" -- bash "$T" plan-check "$W/o-ord.md"
PN=o-low.md; ordr "| 1 | #11 | 먼저 | V0__a.sql |"
fcheck "prod 최대 번호보다 낮으면 경고" 0 "prod 의 최대 번호 V2" "" -- bash "$T" plan-check "$W/o-low.md"
PN=o-why.md; ordr "| 1 | #11 |  | V4__a.sql |"
fcheck "순서의 이유가 비면 실패" 1 "이유가 비어" "" -- bash "$T" plan-check "$W/o-why.md"
PN=o-nm.md; ordr "| 1 | #11 | 마이그레이션 없음 | - |" "| 2 | #12 | 화면만 | - |"
fcheck "마이그레이션 없는 순서표 통과" 0 "마이그레이션 없음" "" -- bash "$T" plan-check "$W/o-nm.md"
{ cat "$W/ok.md"; echo; cat "$W/o-ok.md"; } > "$W/o-both.md"
fcheck "스레드 표 + 순서표를 한 파일에서 함께 검사" 0 "[머지 순서표 검사]" "" -- bash "$T" plan-check "$W/o-both.md"
{ cat "$W/ov.md"; echo; cat "$W/o-ok.md"; } > "$W/o-badthr.md"
fcheck "순서표가 통과여도 스레드 표 실패면 종료 1" 1 "담당 겹침" "" -- bash "$T" plan-check "$W/o-badthr.md"
{ echo "- 병렬 후보: 없음 — 겹침"; printf '%s\n' '| 스레드 | 담당 파일 | 읽기만 | 빌드 | 완료 조건 |' '|---|---|---|---|---|' '| 순서 | 이슈 | 이유 | 마이그레이션 |' '|---|---|---|---|'; } > "$W/o-tpl.md"
fcheck "6장 틀(행 없음 · 병렬 후보 없음)은 통과" 0 "병렬 후보 없음" "" -- bash "$T" plan-check "$W/o-tpl.md"
PN=o-bs.md; plan "| t1 | $A, $TD | - | backend | ATest 통과 |" "| t2 | $FE, $API | - | frontend | 타입 검사 |" "| t3 | $E1, $E2 | - | - | 스펙 작성 |"
{ cat "$W/o-bs.md"; echo; cat "$W/o-open.md"; } > "$W/o-bs2.md"
if F; then
check "순서표 실패면 start 도 거부 (스냅샷 안 만듦)" 1 "머지 순서표 검사 실패" "" -- bash "$T" start 7 "$W/o-bs2.md" --from sess-abcd --confirmed "$CF" --dry-run
yes "[ ! -e \"\$W/ax-wt/thread-7\" ]" "거부된 start 는 스냅샷을 만들지 않음"
else skip 2; fi

echo "== start (일반 모드)"
PN=run.md; plan "| t1 | $A, $TD | backend/src/main/java/x/Dto.java | backend | ATest 통과 |" "| t2 | $FE, $API | - | frontend | 타입 검사 |" "| t3 | $E1, $E2 | - | - | 스펙 작성 |"
printf '# 작업지시서 — 이슈 #7\n\n## 1. 기준\n## 2. 경로\n## 3. 현재 상태\n## 4. 다음 할 일\n## 5. 이 문서 갱신\n\n## 6. 병렬 후보\n' > "$W/ax-wt/handoff-7.md"
BR0="$(git branch -a | md5sum)"; WT0="$(git worktree list | wc -l | tr -d ' ')"
fcheck "--confirmed 없으면 거부" 2 "--confirmed" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd
fcheck "검사 실패 계획표면 만들지 않음" 1 "순차" "" -- bash "$T" start 7 "$W/ov.md" --from sess-abcd --confirmed "$CF"
if F; then
echo dirty >> "$IW/$A"
check "이슈 작업 폴더에 미커밋 변경 → 거부" 1 "깨끗하지 않습니다" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF"
git -C "$IW" checkout -q -- .
else skip 1; fi
if F; then
check "--dry-run 은 아무것도 만들지 않음" 0 "아무것도 만들지 않음" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF" --dry-run
yes "[ ! -e '$W/ax-wt/thread-7' ]" "dry-run 스냅샷 없음"
else skip 2; fi
check "정상 시작 · 지시서 3개 · 첫 지시 3개" 0 "스레드 t3 에 줄 첫 지시" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF"
START_OUT="$OUT"
yes "[ -f '$W/ax-wt/handoff-7-t1.md' ] && [ -f '$W/ax-wt/handoff-7-t2.md' ] && [ -f '$W/ax-wt/handoff-7-t3.md' ]" "스레드 지시서 handoff-7-t<k>.md 3개 생성(레포 밖)"
yes "grep -q 'git: 읽기 전용' '$W/ax-wt/handoff-7-t1.md' && grep -q '재귀 금지' '$W/ax-wt/handoff-7-t1.md'" "지시서에 git 읽기 전용 · 재귀 금지"
yes "printf '%s' \"\$START_OUT\" | grep -q '하위 에이전트'" "스레드 만들기: 하위 에이전트 우선 · 없을 때만 별도 세션 안내"
yes "[ \"\$(git branch -a | md5sum)\" = '$BR0' ] && [ \"\$(git worktree list | wc -l | tr -d ' ')\" = '$WT0' ]" "브랜치 · worktree 를 만들지 않음"
fcheck "이미 스냅샷이 있으면 다시 시작 거부" 1 "이미 스레드 스냅샷" "" -- bash "$T" start 7 "$W/run.md" --from sess-abcd --confirmed "$CF"

echo "== verify · 상태 기록 (일반 모드)"
if F; then
check "시작 직후(변경 없음) 통과 · 경고" 0 "스레드 검사: 통과" "" -- bash "$T" verify 7
printf '%s' "$OUT" | grep -q "변경 없음" && ok "변경 없음 경고 표시" || bad "경고 없음"
else skip 2; fi
echo a1 >> "$IW/$A"; echo n > "$IW/${TD}NewTest.java"; echo f1 >> "$IW/$FE"; echo e1 >> "$IW/$E1"
check "담당 안 변경(새 파일 포함) 통과 · 스레드별 개수" 0 "스레드 검사: 통과" "" -- bash "$T" verify 7
yes "grep -q 'NewTest.java' '$W/ax-wt/handoff-7-t1.md' && grep -q '검증: 통과' '$W/ax-wt/handoff-7-t1.md'" "스레드 지시서에 변경 파일 · 검증 결과가 도구로 기록됨"
yes "[ \"\$(grep -c 'thread-state:begin' '$W/ax-wt/handoff-7.md')\" = 1 ] && grep -q '## 7. 스레드 상태' '$W/ax-wt/handoff-7.md' && grep -q '## 5. 이 문서 갱신' '$W/ax-wt/handoff-7.md'" "작업지시서 7장 상태 블록 기록 · 1~6장 그대로"
if F; then
bash "$T" verify 7 >/dev/null 2>&1; yes "[ \"\$(grep -c 'thread-state:begin' '$W/ax-wt/handoff-7.md')\" = 1 ]" "다시 verify 해도 블록이 중복되지 않음"
else skip 1; fi
if F; then
echo x >> "$IW/$B"
check "담당 밖 파일 → 실패 + 목록" 1 "담당 밖" "" -- bash "$T" verify 7
yes "grep -q '전체 실패' '$W/ax-wt/handoff-7-t2.md'" "실패도 스레드 지시서에 기록"
git -C "$IW" checkout -q -- $B
else skip 2; fi
if F; then
echo x >> "$IW/backend/build.gradle"
check "공유 파일 변경 → 실패" 1 "backend/build.gradle" "" -- bash "$T" verify 7
git -C "$IW" checkout -q -- backend/build.gradle
else skip 1; fi
if F; then
git -C "$IW" add $E1
check "스테이징(git add) → 실패" 1 "스테이징됨" "" -- bash "$T" verify 7
git -C "$IW" reset -q
else skip 1; fi
if F; then
rm "${IW:?}/${E2:?}"
check "삭제 → 실패" 1 "삭제" "" -- bash "$T" verify 7
git -C "$IW" checkout -q -- $E2
else skip 1; fi
if F; then
echo u > "$IW/loose.txt"
check "담당 밖 새 파일 → 실패" 1 "loose.txt" "" -- bash "$T" verify 7
rm "${IW:?}/loose.txt"
else skip 1; fi
if F; then
git -C "$IW" stash -q -u
check "stash 로 변경을 치움 → 실패(stash 증가)" 1 "stash 개수가 바뀜" "" -- bash "$T" verify 7
git -C "$IW" stash pop -q
else skip 1; fi
if F; then
git -C "$IW" switch -q -c oops; check "브랜치 전환 → 실패" 1 "브랜치가 바뀜" "" -- bash "$T" verify 7; git -C "$IW" switch -q issue/7-feature; git -C "$IW" branch -q -D oops
else skip 1; fi
fcheck "원상 복구 뒤 다시 통과" 0 "스레드 검사: 통과" "" -- bash "$T" verify 7

echo "== commit (일반 모드 · 이슈 세션만)"
echo y >> "$IW/$B"
check "verify 실패 중에는 커밋 거부" 1 "커밋하지 않습니다" "" -- bash "$T" commit 7 t1 -m "A 구현"
git -C "$IW" checkout -q -- $B
fcheck "-m 없으면 거부" 2 "-m" "" -- bash "$T" commit 7 t1
check "t1 커밋 — 담당 파일만" 0 "커밋:" "" -- bash "$T" commit 7 t1 -m "A 구현"
yes "[ \"\$(git -C '$IW' log -1 --format=%s)\" = '#7 A 구현' ] && git -C '$IW' show --name-only --format= HEAD | grep -q 'NewTest' && ! git -C '$IW' show --name-only --format= HEAD | grep -q 'App.tsx'" "메시지 「#7 …」 · t1 파일만(t2 파일 안 들어감)"
yes "grep -q '커밋:' '$W/ax-wt/handoff-7-t1.md'" "커밋 해시가 스레드 지시서에 기록됨"
yes "git -C '$IW' status --porcelain | grep -q 'App.tsx'" "t2 변경은 그대로 남음"
fcheck "커밋 뒤에도 verify 통과(HEAD 갱신 반영)" 0 "스레드 검사: 통과" "" -- bash "$T" verify 7
check "clean 은 --yes 없이 거부" 1 "--yes" "" -- bash "$T" clean 7
fcheck "커밋 안 된 변경이 있으면 clean 거부" 1 "커밋하지 않은 변경" "" -- bash "$T" clean 7 --yes
bash "$T" commit 7 t2 -m "화면" >/dev/null 2>&1; bash "$T" commit 7 t3 -m "스펙" >/dev/null 2>&1
yes "[ \"\$(git -C '$IW' log --format=%s origin/prod..HEAD | grep -c '^#7 ')\" = 3 ]" "스레드별 커밋 3개 · 모두 #7"
git -C "$IW" push -q origin issue/7-feature
fcheck "혼입 검사(check-mix.sh) 통과 — 머지 커밋 없는 선형 이력" 0 "혼입 검사: 통과" "" -- bash scripts/check-mix.sh issue/7-feature 7
check "clean --yes 성공 · 스냅샷 · 스레드 지시서 정리" 0 "정리 완료" "" -- bash "$T" clean 7 --yes
yes "[ ! -e '$W/ax-wt/thread-7' ] && [ ! -e '$W/ax-wt/handoff-7-t1.md' ] && grep -q '## 7. 스레드 상태' '$W/ax-wt/handoff-7.md'" "정리 뒤 스냅샷 없음 · 작업지시서 7장 기록은 남음"

echo "== 충돌 모드"
CD="$W/ax-wt/9/.conflict/qa"; git worktree add -q --no-track -b conflict/9-qa "$CD" origin/issue/9-conf
git -C "$CD" merge -q origin/qa >/dev/null 2>&1
check "시험 준비: 충돌 파일(UU) 5개" 0 "frontend/package.json" "" -- git -C "$CD" diff --name-only --diff-filter=U
PN=cf.md; plan "| t1 | $A, $D2 | - | - | 양쪽 변경을 모두 살림 |" "| t2 | $FE, $API | - | - | 응답 필드는 qa 쪽 이름으로 확정 |"
fcheck "충돌 plan-check 통과 (공유 파일 충돌은 스레드에 안 줌)" 0 "공유 파일 충돌은 스레드에 주지 않음" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/cf.md"
PN=c1.md; plan "| t1 | $A | - | - | a |" "| t2 | $FE, $API | - | - | b |"
fcheck "빠진 충돌 파일 → 실패" 1 "배정되지 않음" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c1.md"
PN=c2.md; plan "| t1 | $A, $D2 | - | - | a |" "| t2 | $D2, $FE, $API | - | - | b |"
fcheck "한 파일이 두 스레드에 → 실패" 1 "담당 겹침" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c2.md"
PN=c3.md; plan "| t1 | $A, $D2, frontend/package.json | - | - | a |" "| t2 | $FE, $API | - | - | b |"
fcheck "공유 파일 충돌을 스레드에 배정 → 실패" 1 "공유 파일은 스레드 금지" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c3.md"
PN=c4.md; plan "| t1 | $A, $D2 | - | backend | a |" "| t2 | $FE, $API | - | - | b |"
fcheck "충돌 모드에서 스레드 빌드 → 실패" 1 "충돌 모드는 빌드" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c4.md"
PN=c5.md; plan "| t1 | $A, $D2 | - | - | a |" "| t2 | $FE, $API, $E1 | - | - | b |"
fcheck "충돌 파일이 아닌 경로 담당 → 실패" 1 "충돌 파일이 아닌 경로" "" -- bash "$T" plan-check --conflict --dir "$CD" "$W/c5.md"
check "이슈 작업 폴더 · 원래 레포 폴더 자체에서 충돌 모드 시작 → 거부 (회귀 #100 · #260)" 1 "해결 worktree" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$W/repo"
if F; then
git worktree add -q --no-track -b other/9-x "$W/ax-wt/9/.conflict/x" origin/prod
check "해결 폴더 브랜치가 conflict/<번호>-<dev|qa> 아님 → 거부 (#260)" 1 "conflict/9-<dev|qa> 가 아닙니다" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$W/ax-wt/9/.conflict/x"
git worktree remove -f "$W/ax-wt/9/.conflict/x"; git branch -q -D other/9-x
else skip 1; fi
fcheck "머지 중이 아닌 폴더 → 거부" 1 "" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$W/ax-wt/7"
check "충돌 모드 시작" 0 "모드 conflict" "" -- bash "$T" start 9 "$W/cf.md" --from sess-abcd --confirmed "$CF" --conflict --dir "$CD"
yes "grep -q '충돌 해결 폴더' '$W/ax-wt/handoff-9-t1.md' && grep -q '확정된 결정' '$W/ax-wt/handoff-9-t2.md'" "스레드 지시서에 충돌 폴더 · 확정 결정"
fcheck "해결 전 verify → 충돌 표시 남음으로 실패" 1 "충돌 표시" "" -- bash "$T" verify 9
res() { printf 'resolved %s\n' "$2" > "$CD/$1"; }
res $A a; res $D2 b; res $FE c
fcheck "일부만 해결 → 남은 파일 표시" 1 "api.ts" "" -- bash "$T" verify 9
res $API d
check "모두 해결 → 통과 (package.json 은 그 세션 몫으로 UU 유지)" 0 "스레드 검사: 통과" "" -- bash "$T" verify 9
yes "grep -q '검증: 통과' '$W/ax-wt/handoff-9-t1.md'" "충돌 모드 상태도 스레드 지시서에 기록"
if F; then
echo note > "$CD/README.md"
check "충돌 파일이 아닌 곳을 고침 → 실패" 1 "README.md" "" -- bash "$T" verify 9
git -C "$CD" checkout -q -- README.md
else skip 1; fi
fcheck "충돌 모드에서 commit 거부" 1 "스레드별 커밋이 없습니다" "" -- bash "$T" commit 9 t1 -m x
if F; then
git -C "$CD" add $A
check "스레드가 git add → 실패(상태 바뀜 감지)" 1 "" "" -- bash "$T" verify 9
else skip 1; fi
git -C "$CD" add -A; git -C "$CD" commit -q --no-edit
check "머지 커밋 뒤 clean" 0 "정리 완료" "" -- bash "$T" clean 9 --yes
yes "[ \"\$(git -C '$CD' log -1 --format=%P | wc -w | tr -d ' ')\" = 2 ]" "충돌은 머지 커밋 하나 안에서 풀림(부모 2개)"

  echo "$PASS $FAIL" > "$tw/count"
  ) || { bad "thread 묶음 실행 중단"; return; }
  read -r PASS FAIL < "$tw/count"
}

# 전체(all)는 묶음을 동시에 돌린다(#266) — 묶음마다 자기 임시 폴더 · 가짜 gh · 가짜 레포를 쓰고 git 전역 설정 · 고정 경로를 공유하지 않는다. 오래 걸리는 묶음부터 시작.
# 한 묶음이라도 실패(종료 코드 ≠ 0 · 결과 줄 없음)하면 전체 실패. 묶음 하나만 지정하면 지금처럼 그 묶음만 차례로 실행.
if [ "$WHAT" = all ]; then
  ORDER="thread issues handoff brief conflict check release judge wiki"
  mkdir -p "$W/par"; T0=$SECONDS
  for b in $ORDER; do
    ( s=$SECONDS; bash "$0" "$b" $([ "$FULL" = 1 ] && echo --full) > "$W/par/$b.log" 2>&1; echo "$? $((SECONDS-s))" > "$W/par/$b.rc" ) &
  done
  wait
  TP=0 TF=0 TS=0; ROWS=()
  for b in judge check release brief wiki issues conflict handoff thread; do
    cat "$W/par/$b.log"
    read -r rc sec < "$W/par/$b.rc" 2>/dev/null || { rc=2; sec=0; }
    res="$(grep -E '^결과: 통과 [0-9]+ · 실패 [0-9]+' "$W/par/$b.log" | tail -1)"
    if [[ "$res" =~ 통과\ ([0-9]+)\ ·\ 실패\ ([0-9]+) ]]; then p="${BASH_REMATCH[1]}"; f="${BASH_REMATCH[2]}"; else p=0; f=1; fi
    [ "$rc" = 0 ] || [ "$f" -gt 0 ] || f=1     # 결과 줄은 통과인데 종료 코드가 실패면 실패로 센다
    sk=0; [[ "$res" =~ 기본\ 제외\ ([0-9]+) ]] && sk="${BASH_REMATCH[1]}"
    TP=$((TP+p)); TF=$((TF+f)); TS=$((TS+sk))
    ROWS+=("$(printf '  %-9s 통과 %-4s 실패 %-3s 기본 제외 %-3s %5ss' "$b" "$p" "$f" "$sk" "$sec")")
  done
  echo; echo "묶음별 결과 ($([ "$FULL" = 1 ] && echo --full || echo 기본) · 동시 실행 · 전체 $((SECONDS-T0))초):"; printf '%s\n' "${ROWS[@]}"
  echo; echo "결과: 통과 $TP · 실패 $TF$([ "$TS" -gt 0 ] && echo " · 기본 제외 $TS (--full 에서 실행)")"
  [ "$TF" = 0 ]; exit $?
fi

case "$WHAT" in all|judge) t_judge ;; esac
case "$WHAT" in all|check) t_check; t_mix ;; esac
case "$WHAT" in all|release) t_release; before=$FAIL; t_releasetool ;; esac
case "$WHAT" in all|brief) t_brief; before=$FAIL; t_approval; before=$FAIL; t_prodmerge; before=$FAIL; t_prodconf; before=$FAIL; t_toolchg; before=$FAIL; t_toolcache ;; esac
case "$WHAT" in all|wiki) t_wiki ;; esac
case "$WHAT" in all|issues) before=$FAIL; t_issues; before=$FAIL; t_tooldone ;; esac
case "$WHAT" in all|conflict) before=$FAIL; t_conflict ;; esac
case "$WHAT" in all|handoff) before=$FAIL; t_handoff ;; esac
case "$WHAT" in all|thread) t_thread ;; esac
SK=0; [ ! -f "$SKIPF" ] || SK="$(wc -l < "$SKIPF" | tr -d ' ')"
echo; echo "결과: 통과 $PASS · 실패 $FAIL$([ "$SK" -gt 0 ] && echo " · 기본 제외 $SK (--full 에서 실행)")"
[ "$FAIL" = 0 ]
