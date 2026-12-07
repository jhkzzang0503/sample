#!/usr/bin/env bash
# 스크립트 시험 — 스크립트(scripts/*.sh)를 고칠 때마다 같은 사례를 다시 돌려 본다 (#165 · 지침 3.x 「스크립트 시험」).
# 레포 밖 임시 폴더에 작은 레포(원격 · 작업 폴더)를 만들어 돌리고, 끝나면 그 임시 폴더만 지운다. GitHub · 실제 빌드 도구는 쓰지 않는다
# (gh 는 가짜, 컴파일 · 타입 검사는 CHECK_BE_CMD · CHECK_FE_CMD 로 대신).
#
#   bash scripts/test-scripts.sh            전체
#   bash scripts/test-scripts.sh <이름>      해당 묶음만 — judge · check · release · brief · wiki · issues
#
# 묶음:
#   judge    qa 검사 「바뀐 쪽 판단」 — 문서만 · BE 만 · FE 만 · 둘 다
#   check    qa 검사 실행 — 건너뜀 · 바뀐 쪽만 실행 · 컴파일 실패 · 타입 오류 · 검사 폴더 깨짐(종료 코드 1) · 폴더 재사용
#   release  release.sh — 빌드 실패면 태그 없음 + 오류 파일을 바꾼 이슈 번호 · 성공이면 빌드 → 태그 → Release
#   brief    review 브리핑 참고 줄 — prod 머지 · PROD 태그 없음 (해당 있을 때만)
#            브리핑의 PR · HEAD에 승인과 머지가 연결되는지 확인
#            모바일 선택 창(--dialog mobile) — 카드를 질문 본문에 · 선택지 4개 · 약 40자 줄바꿈 · 기존 형식 그대로
#   wiki     gh_wiki_url — origin(https · ssh · .git 없음)에서 <주소>.wiki.git 만들기 · origin 없으면 실패
#   issues   issues.sh — 구역 나눈 목록 · 완료 판정(prod 커밋) · 기간 조회 · 범위 밖 · 릴리스 담당 전용 조회 · 담당자 변경 권한 · 확인 · 댓글
# 종료 코드: 0 모두 통과 · 1 실패 있음 · 2 준비 오류
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WHAT="${1:-all}"
case "$WHAT" in all|judge|check|release|brief|wiki|issues) ;; -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;; *) echo "ERROR: 알 수 없는 묶음: $WHAT" >&2; exit 2 ;; esac

W="$(mktemp -d)" || exit 2
trap 'rm -rf "$W"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
PASS=0 FAIL=0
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
  ( cd "$1" && git checkout -q -b "$2" "$3" && echo "// $2" >> "$4" && git add -A && git commit -qm "$5" && git push -q origin "$2" ) || return 1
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
  check "문서만 → 건너뜀(폴더 만들지 않음)" 0 "건너뜀" "" -- bash scripts/check-build.sh origin/docs origin/qa
  [ ! -e "$CKD" ] && [ ! -e "$W/be.ran" ] && [ ! -e "$W/fe.ran" ] && ok "문서만 → 아무것도 실행하지 않음" || bad "문서만 → 검사가 실행됨"
  rm -f "$W"/*.ran
  check "BE 만 → BE 만 실행" 0 "바뀐 쪽(be)" "" -- bash scripts/check-build.sh origin/be origin/qa
  [ -e "$W/be.ran" ] && [ ! -e "$W/fe.ran" ] && ok "BE 만 → FE 는 실행하지 않음" || bad "BE 만 → 실행 범위가 다름"
  [ -d "$CKD" ] && ok "고정 검사 폴더 생김" || bad "고정 검사 폴더 없음"
  rm -f "$W"/*.ran
  check "FE 만 → FE 만 실행(폴더 재사용)" 0 "바뀐 쪽(fe)" "새로 만듦" -- bash scripts/check-build.sh origin/fe origin/qa
  [ -e "$W/fe.ran" ] && [ ! -e "$W/be.ran" ] && ok "FE 만 → BE 는 실행하지 않음" || bad "FE 만 → 실행 범위가 다름"
  rm -f "$W"/*.ran
  check "둘 다 → 둘 다 실행" 0 "바뀐 쪽(be fe)" "" -- bash scripts/check-build.sh origin/both origin/qa
  [ -e "$W/be.ran" ] && [ -e "$W/fe.ran" ] && ok "둘 다 → BE · FE 모두 실행" || bad "둘 다 → 한쪽이 실행되지 않음"
  CHECK_BE_CMD='echo "A.java:1: error: 컴파일 오류"; exit 1' check "BE 컴파일 실패 → 종료 코드 1" 1 "BE compileJava: 실패" "" -- bash scripts/check-build.sh origin/be origin/qa
  CHECK_FE_CMD='echo "src/main.ts(1,1): error TS2322"; exit 1' check "FE 타입 오류 → 종료 코드 1" 1 "FE tsc: 실패" "" -- bash scripts/check-build.sh origin/fe origin/qa
  CHECK_BE_CMD='exit 1' check "둘 다 + BE 실패 → FE 도 끝까지 기다림 · 종료 코드 1" 1 "FE tsc: 통과" "" -- bash scripts/check-build.sh origin/both origin/qa
  mv "$CKD/.git" "$CKD/.git.bak"
  check "검사 폴더 깨짐 → 멈춤(종료 코드 1)" 1 "검사 폴더가 깨졌습니다" "" -- bash scripts/check-build.sh origin/be origin/qa
  mv "$CKD/.git.bak" "$CKD/.git"
  check "검사 폴더 복구 뒤 다시 통과" 0 "검사 결과: 통과" "" -- bash scripts/check-build.sh origin/be origin/qa
  check "없는 ref → 오류" 2 "" "" -- bash scripts/check-build.sh origin/없음 origin/qa
  unset CHECK_DIR CHECK_BE_CMD CHECK_FE_CMD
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
    check "다른 HEAD → 승인 전 중단" 1 "다시 브리핑" "리뷰 SHA 확인" -- bash scripts/review.sh approve qa pr:43 --head "$other" --merge
    check "브리핑 PR 대신 다른 PR 탐색 금지" 1 "다시 브리핑" "리뷰 SHA 확인" -- env STUB_STATE=CLOSED bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    check "대상 브랜치 변경 → 승인 전 중단" 1 "다시 브리핑" "리뷰 SHA 확인" -- env STUB_BASE=prod bash scripts/review.sh approve qa pr:43 --head "$sha" --merge
    check "브리핑 없이 이슈 번호 승인 금지" 2 "브리핑의 승인 대상" "" -- bash scripts/review.sh approve qa 41 --merge
    [ "$FAIL" = "$before" ]
  ) || { bad "브리핑 대상과 승인 · 머지 연결"; return; }
  PASS=$((PASS+5))
}

t_mobile() {
  echo "[brief] 모바일 선택 창 (--dialog mobile) — 카드를 질문 본문에 · 기존 형식은 그대로"
  mkrepo mobile || { bad "모바일 시험 레포 준비 실패"; return; }
  local work="$W/mobile/work" stub="$W/mobile/stub" sha
  sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  mkdir -p "$stub"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user") echo reviewer ;;
  "api graphql")
    case "$*" in
      *pullRequests*)
        [ "${STUB_EMPTY:-0}" = 1 ] && exit 0
        cat <<'K'
@@@@PR qa 43
title=#41 모바일 브리핑 선택 창 형식 추가와 아주 긴 제목이 줄바꿈되는지 보기 위한 문장
author=dev1
date=12/07
head=issue/41-mobile-brief
sha=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
mg=MERGEABLE
draft=false
add=120
del=8
url=https://github.com/test/sample/pull/43
demo=false
mix=혼입 검사: 통과
sec=보안 검사: 통과 · 실패 0건 · 확인 0건
build=빌드 확인: 성공
hold=
commits=review.sh brief 에 --dialog mobile 형식 추가 (카드를 질문 본문에) ¦ 시험 사례 추가 ¦ 문서 갱신 ¦ 다섯째 ¦ 여섯째
file=scripts/review.sh
file=docs/ai-work-guide.md
@@@@PR qa 44
title=#42 시연용 변경
author=dev2
date=12/06
head=issue/42-demo
sha=cccccccccccccccccccccccccccccccccccccccc
mg=MERGEABLE
draft=false
add=1
del=0
url=https://github.com/test/sample/pull/44
demo=true
mix=혼입 검사: 통과
sec=보안 검사: 통과 · 실패 0건 · 확인 0건
build=
hold=
commits=시연 문구 `코드` 바꿈
file=frontend/src/main.ts
K
        ;;
      *issueOrPullRequest*)
        printf '@@@@ISS 41\nititle=PR 브리핑 모바일용 선택 창 형식 추가\n@@\n## 배경\n모바일(원격 화면)에서는 브리핑 선택 창의 미리보기 칸이 보이지 않아, 카드를 보고 승인할 수 없다. 둘째 문장.\n## 할 일\n- x\n@@@@ISS 42\nititle=시연용 변경\n@@\n시연 "따옴표" 준비.\n' ;;
    esac ;;
  "pr diff") exit 0 ;;
  *) exit 1 ;;
esac
STUB
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    check "mobile — 승인 대상 줄에 대상 · PR · 전체 SHA" 0 "승인 대상 qa · PR #43 · HEAD $sha" "" -- bash scripts/review.sh brief qa --dialog mobile
    m="$OUT"
    [ "$(printf '%s\n' "$m" | grep -c '^{"questions":\[{"question":')" = 2 ] && ok "mobile — PR 하나 = 질문 하나 (창 2개)" || bad "mobile 창 수가 다름" "$m"
    printf '%s' "$m" | grep -q '"preview"' && bad "mobile 에 preview 칸이 있음" || ok "mobile — preview 칸 없음"
    printf '%s' "$m" | grep -qF '"label":"✅ 승인 · 머지"' && printf '%s' "$m" | grep -qF '"label":"⏸ 보류"' \
      && printf '%s' "$m" | grep -qF '"label":"❌ 취소"' && printf '%s' "$m" | grep -qF '"label":"⏭ 건너뜀"' \
      && ok "mobile — 선택지 승인 · 보류 · 취소 · 건너뜀" || bad "mobile 선택지가 다름" "$m"
    long="$(printf '%s\n' "$m" | sed 's/","header".*//; s/^{"questions":\[{"question":"//; s/\\n/\n/g' | grep -vE '승인 대상|https://' \
      | LC_ALL=C.UTF-8 bash -c 'while IFS= read -r l; do [ "${#l}" -le 42 ] || printf "%s (%s자)\n" "$l" "${#l}"; done')"
    [ -z "$long" ] && ok "mobile — 카드 줄은 약 40자에서 줄바꿈 (승인 대상 · 링크 줄 제외)" || bad "mobile 카드에 긴 줄" "$long"
    check "mobile — 시연용 PR 은 보류 의견" 0 "🔴 보류 (시연용)" "" -- bash scripts/review.sh brief qa 42 --dialog mobile
    check "mobile — 번호를 적으면 그 PR 만" 0 "qa · #42" "qa · #41" -- bash scripts/review.sh brief qa 42 --dialog mobile
    check "mobile — 열린 PR 없음 → 출력 없음" 0 "" "questions" -- env STUB_EMPTY=1 bash scripts/review.sh brief --dialog mobile
    check "mobile — 잘못된 형식 이름은 인자 오류" 2 "알 수 없는 인자" "" -- bash scripts/review.sh brief --dialog mobil
    check "questions — 기존대로 preview 칸 · 선택지 3개" 0 '"preview":' "건너뜀" -- bash scripts/review.sh brief qa --dialog questions
    check "schema — 기존대로 requestedSchema" 0 '"requestedSchema"' '"questions"' -- bash scripts/review.sh brief qa --dialog schema
    [ "$FAIL" = "$before" ]
  ) || { bad "모바일 선택 창"; return; }
  PASS=$((PASS+11))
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
t_issues() {
  echo "[issues] 이슈 조회 범위 · 담당자 변경 (issues.sh · #204) — 가짜 gh · 개발자 dev1 · dev2 · dev3 · 릴리스 담당 rel"
  mkrepo issues || { bad "시험 레포 준비 실패"; return; }
  local work="$W/issues/work" stub="$W/issues/stub" old
  mkdir -p "$stub"
  old="$(date -d 2026-01-05 +%s)"
  # 번호 · 상태 · 생성자 · 담당자 · 라벨 · 마감 · 수정 · 생성 · 닫힘 · 수정일 · 제목 (issues.sh 의 ROW 와 같은 모양)
  {
    printf '1\topen\tdev1\tdev2\t기능\t2026-12-10\t%s\t%s\t\t2026-01-05\t운영 반영된 일\n' "$old" "$old"
    printf '2\topen\tdev1\tdev1\t\t\t%s\t%s\t\t2026-01-05\t검수 중인 일\n' "$old" "$old"
    printf '3\topen\tdev1\tdev2\t\t\t%s\t%s\t\t2026-01-05\t개발 반영된 일\n' "$old" "$old"
    printf '4\topen\tdev2\t\t\t\t%s\t%s\t\t2026-01-05\t담당 없는 일\n' "$old" "$old"
    printf '5\tclosed\tdev2\tdev2\t\t\t%s\t%s\t%s\t2026-01-05\t닫힌 일\n' "$old" "$old" "$old"
    printf '6\topen\tdev3\tdev3\t\t\t%s\t%s\t\t2026-01-05\t남의 일\n' "$old" "$old"
  } > "$stub/issues.tsv"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
case "$*" in
  "auth status") exit 0 ;;
  "api user "*) [ -n "${STUB_ME:-}" ] || exit 1; echo "$STUB_ME" ;;
  "api repos/test/sample --jq"*) echo "${STUB_PERM:-write}" ;;
  "api repos/test/sample/issues?state=all&per_page=100&page=1 "*) cat "$D/issues.tsv" ;;
  "api repos/test/sample/issues?"*) exit 0 ;;
  "api -X PATCH repos/test/sample/issues/"*) echo "PATCH ${4##*/} $(cat)" >> "$D/log" ;;
  "api repos/test/sample/issues/"*"/comments -f "*) echo "COMMENT $*" >> "$D/log" ;;
  "api repos/test/sample/issues/"*"/comments?"*) exit 0 ;;
  "api repos/test/sample/issues/"*)
    n="${2##*/}"
    case "$*" in *pull_request*) awk -F'\t' -v n="$n" '$1 == n' "$D/issues.tsv" | grep . || exit 1 ;; *) echo "본문-$n" ;; esac ;;
  "api repos/test/sample/assignees/"*) case " dev1 dev2 dev3 rel " in *" ${2##*/} "*) exit 0 ;; *) exit 1 ;; esac ;;
  "api repos/test/sample/assignees?per_page=100&page=1 "*) printf 'dev1\ndev2\ndev3\nrel\n' ;;
  "api repos/test/sample/assignees?"*) exit 0 ;;
  "api users/"*) exit 1 ;;
  *) echo "가짜 gh: 모르는 호출 $*" >&2; exit 1 ;;
esac
STUB
  chmod +x "$stub/gh"
  (
    cd "$work" || exit 1
    # prod: #1 (이슈 브랜치 → 머지 커밋) · qa: #2 · dev: #3
    git checkout -q prod && git checkout -q -b issue/1-a && git commit -q --allow-empty -m "#1 운영 반영된 일" \
      && git checkout -q prod && git merge -q --no-ff -m "Merge issue/1-a" issue/1-a && git push -q origin prod issue/1-a 2>/dev/null || exit 1
    git checkout -q qa && git merge -q --no-ff -m "Merge prod" prod && git commit -q --allow-empty -m "#2 검수 중인 일" && git push -q origin qa || exit 1
    git checkout -q -b dev qa && git commit -q --allow-empty -m "#3 개발 반영된 일" && git push -q origin dev || exit 1
    git fetch -q origin || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"
    today="$(TZ=Asia/Seoul date +%Y-%m-%d)"
    check "B 「이슈 목록」 — 담당 #3 (dev 반영) · 운영 반영 #1 · 남의 #6 은 안 보임" 0 "#3 개발 반영된 일 · dev 반영" "#1 " -- env STUB_ME=dev2 $I list
    printf '%s' "$OUT" | grep -qF "#6" && bad "B 목록에 남의 이슈 #6" "$OUT" || ok "B 목록에 남의 이슈 #6 없음"
    check "B 「완료 포함」 — #1 이 완료(운영 반영)" 0 "#1 운영 반영된 일 · 완료(운영 반영)" "" -- env STUB_ME=dev2 $I list --done
    check "B 「완료 포함」 — 닫힌 #5 는 「닫힘」" 0 "#5 닫힌 일 (내가 만듦) · 닫힘" "" -- env STUB_ME=dev2 $I list --done
    check "A 「이슈 목록」 — 담당이자 생성 #2 는 담당 구역에 (내가 만듦) · qa 반영" 0 "#2 검수 중인 일 (내가 만듦) · qa 반영" "" -- env STUB_ME=dev1 $I list
    printf '%s' "$OUT" | grep -qF "[내가 만든 이슈] 1건" && [ "$(printf '%s' "$OUT" | grep -c '^#2 ')" = 1 ] && ok "A 목록 — #2 중복 없음 · 생성 구역 1건(#3)" || bad "A 목록 구역 · 중복 이상" "$OUT"
    check "A 「내 담당 이슈」 — B 담당 #3 은 안 보임" 0 "[내 담당 이슈] 1건" "#3 " -- env STUB_ME=dev1 $I list mine
    check "A 「내가 만든 이슈」 — 담당 무관 · #2 · #3" 0 "#3 개발 반영된 일" "(내가 만듦)" -- env STUB_ME=dev1 $I list created
    check "C 「#1 보여줘」 — 조회 범위 밖" 1 "조회 범위 밖" "본문-1" -- env STUB_ME=dev3 $I show 1
    check "B 「#3 보여줘」 — 담당이라 보임" 0 "본문-3" "" -- env STUB_ME=dev2 $I show 3
    check "C 「전체 이슈」 — 릴리스 담당만" 1 "릴리스 담당만 조회할 수 있음" "" -- env STUB_ME=dev3 $I list all
    check "C 「미지정 이슈」 — 릴리스 담당만" 1 "릴리스 담당만 조회할 수 있음" "" -- env STUB_ME=dev3 $I list unassigned
    check "R 「이슈 목록」 — [담당자 미지정] 구역에 #4" 0 "[담당자 미지정] 1건" "" -- env STUB_ME=rel STUB_PERM=maintain $I list
    check "R 「전체 이슈」 — 모두 (완료 빼고 4건)" 0 "[전체 이슈] 4건" "" -- env STUB_ME=rel STUB_PERM=admin $I list all
    check "R 「#6 보여줘」 — 릴리스 담당은 범위 제한 없음" 0 "본문-6" "" -- env STUB_ME=rel STUB_PERM=maintain $I show 6
    check "C 가 #3 담당자 변경 — 거부" 1 "담당자 · 생성자 · 릴리스 담당만 변경할 수 있음" "" -- env STUB_ME=dev3 $I assign 3 dev3 --yes
    check "B 가 #3 담당자 → C — 확인 전에는 바꾸지 않음" 0 "[확인 필요] #3 담당자 변경: dev2 → dev3 (요청: dev2)" "" -- env STUB_ME=dev2 $I assign 3 dev3
    [ ! -s "$stub/log" ] && ok "확인 전 — 변경 · 댓글 없음" || bad "확인 전에 바뀜" "$(cat "$stub/log")"
    check "B 가 #3 담당자 → C (--yes) — 변경 · 댓글" 0 "#3 담당자 변경: dev2 → dev3 (요청: dev2)" "" -- env STUB_ME=dev2 $I assign 3 dev3 --yes
    grep -qF 'PATCH 3 {"assignees":["dev3"]}' "$stub/log" && grep -qF "body=담당자 변경: dev2 → dev3 (요청: dev2)" "$stub/log" && ok "변경 요청 · 댓글 내용이 맞음" || bad "변경 기록 이상" "$(cat "$stub/log" 2>/dev/null)"
    check "A(생성자)가 #3 담당자 변경 — 가능" 0 "[확인 필요] #3 담당자 변경: dev2 → dev1" "" -- env STUB_ME=dev1 $I assign 3 dev1
    check "A 가 멤버 아닌 사람으로 — 거부 · 후보 제시" 1 "멤버(담당 가능자)가 아닙니다" "" -- env STUB_ME=dev1 $I assign 3 outsider --yes
    check "이름이 여럿과 맞으면 — 후보 제시" 1 "여럿" "" -- env STUB_ME=dev1 $I assign 3 dev --yes
    : > "$stub/log"
    check "R 이 #6 담당자 해제 (--yes)" 0 "#6 담당자 변경: dev3 → 미지정 (요청: rel)" "" -- env STUB_ME=rel STUB_PERM=maintain $I assign 6 none --yes
    grep -qF 'PATCH 6 {"assignees":[]}' "$stub/log" && ok "해제는 빈 담당자" || bad "해제 요청 이상" "$(cat "$stub/log" 2>/dev/null)"
    check "기간 조회 — 오늘 운영 반영된 #1 은 완료 포함 없이 보임" 0 "#1 운영 반영된 일 · 완료(운영 반영)" "" -- env STUB_ME=dev2 $I list --period "$today~$today"
    printf '%s' "$OUT" | grep -qE '^#(3|5) ' && bad "기간 밖 이슈가 보임" "$OUT" || ok "기간 조회 — 변동 없는 #3 · 닫힌 #5 는 안 보임"
    check "요청자 판별 실패 — 멈춤" 2 "요청자를 판별하지 못했습니다" "" -- env STUB_ME= $I list
    check "기간 형식 오류" 2 "기간은" "" -- env STUB_ME=dev2 $I list --period yesterday
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/issues/pass"
  ) || { bad "이슈 조회 범위 · 담당자 변경"; return; }
  PASS="$(cat "$W/issues/pass")"
}

case "$WHAT" in all|judge) t_judge ;; esac
case "$WHAT" in all|check) t_check ;; esac
case "$WHAT" in all|release) t_release ;; esac
case "$WHAT" in all|brief) t_brief; before=$FAIL; t_approval; before=$FAIL; t_mobile ;; esac
case "$WHAT" in all|wiki) t_wiki ;; esac
case "$WHAT" in all|issues) before=$FAIL; t_issues ;; esac
echo; echo "결과: 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
