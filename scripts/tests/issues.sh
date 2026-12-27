# 시험 묶음 issues — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh issues 로
# shellcheck shell=bash
# 묶음순서: 60
# 설명: issues.sh — 구역 나눈 목록 · 진행 단계 · 기간 조회 · 범위 밖 · 담당자 변경 · can-work · 배포 마일스톤 · 완료 처리 · 완료 처리 뒤 정리(작업 폴더 · 브랜치 · 작업지시서 · 미커밋 · 잠김 · prod 미머지 건너뜀 · #243) · 페이지 처리 · overlap · scope 범위 변경(#381) · status 상황판(#290) · 운영 · 검수 릴리스 준비 구역(#852) · prod 머지 완료 조건 미체크 구역(#618) · 완료 처리 재실행 · 도구 변경 완료 표시 · 되돌린 이슈 정리(#620) (가짜 gh)
# ============================================================ issues
# 가짜 epic.sh (#726) — milestone close · tool-done 이 부르는 「epic.sh done」 인자를 log 에 남기고 STUB_EPIC_RC 로 끝난다(작업 폴더의 scripts/ 에 둠)
mkfake_epic() {   # mkfake_epic <스텁 폴더>
  printf '#!/usr/bin/env bash\necho "EPICDONE $*" >> "%s/log"\n[ "${STUB_EPIC_RC:-0}" = 0 ] || { echo "가짜 epic.sh 실패" >&2; exit "$STUB_EPIC_RC"; }\nexit 0\n' "$1" > scripts/epic.sh
}
# 가짜 gh — 이슈 · 마일스톤 · 댓글을 파일로 흉내 낸다 (PATCH · POST 는 파일을 바꾸고 log 에 남김)
mkissues_stub() {   # mkissues_stub <폴더>
  local stub="$1"; mkdir -p "$stub"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
echo "$*" >> "$D/calls"
unset COUNT_LOG   # 프로그램 수 세기(#1288)에 가짜 gh 안에서 띄우는 것은 넣지 않는다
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
# 겹침용 본문 목록(#474) — 이슈 목록과 URL 이 같아 jq(줄바꿈 → u001f)로 구분. open.tsv = jq 를 거친 결과(번호 \t 본문 · 줄바꿈 \037)
case "$m $p $*" in "GET repos/test/sample/issues?state=open"*u001f*)
  [ "${STUB_OPEN_FAIL:-0}" != 1 ] || exit 1; echo OPEN >> "$D/openq"; [ ! -f "$D/open.tsv" ] || page "$D/open.tsv" "$p"; exit 0 ;;
esac
case "$m $p" in
  "GET user") [ -n "${STUB_ME:-}" ] || exit 1; echo "$STUB_ME" ;;
  "GET repos/test/sample") echo "${STUB_PERM:-write}" ;;
  "GET repos/test/sample/issues?state=all&milestone="*)
    mnum="${p#*milestone=}"; mnum="${mnum%%&*}"; mt="$(awk -F'\t' -v m="$mnum" '$1 == m { print $2 }' "$D/ms.tsv")"
    awk -F'\t' -v m="$mt" '$11 == m' "$D/issues.tsv" > "$D/.sel"; page "$D/.sel" "$p" ;;
  "GET repos/test/sample/issues?state=open"*) [ "${STUB_ISSUES_FAIL:-0}" != 1 ] || exit 1; awk -F'\t' '$2 == "open"' "$D/issues.tsv" > "$D/.sel"; page "$D/.sel" "$p" ;;
  "GET repos/test/sample/issues?state=all"*) [ "${STUB_ISSUES_FAIL:-0}" != 1 ] || exit 1; [[ "$p" != *"&page=${STUB_PAGE_FAIL:-none}" ]] || exit 1; echo "PAGE $p" >> "$D/pages"; page "$D/issues.tsv" "$p"
    # 본문도 함께 받는 상황판(#1288) — jq 를 거친 결과 「B<TAB>번호<TAB>본문(줄바꿈 \037)」 · 본문 파일이 없는 번호는 줄을 내지 않음(하나씩 읽는 길)
    case "$*" in *u001f*) page "$D/issues.tsv" "$p" | while IFS=$'\t' read -r n _; do [ ! -f "$D/body-$n.md" ] || printf 'B\t%s\t%s\n' "$n" "$(tr -d '\r' < "$D/body-$n.md" | awk '{ printf "%s%s", (NR > 1 ? "\037" : ""), $0 }')"; done ;; esac ;;
  "GET repos/test/sample/milestones?"*) page "$D/ms.tsv" "$p" ;;
  "POST graphql")
    case "$*" in *"fld=종료일"*) echo "$*" >> "$D/boardend" ;; esac   # 보드 종료일 조회 호출 기록(#913 · finish 재실행이 날짜를 밀지 않는지)
    case "$*" in *"issue(number"*)   # 새 사람 댓글 한 번 조회(#868) — cw.tsv 가 jq 를 거친 결과(키 · STATE · 상태 / 키 · 댓글 id · 날짜 · 작성자 · 첫 줄) · STUB_CW_FAIL=1 이면 실패
      echo CW >> "$D/cwq"; [ "${STUB_CW_FAIL:-0}" != 1 ] || exit 1; cat "$D/cw.tsv" 2>/dev/null; exit 0 ;; esac
    # 열린 PR 한 번 조회(status · #290) — prs.tsv 가 jq 를 거친 결과(번호 · 대상 · 브랜치 · 초안 · mergeable · 보류) · STUB_PRS_FAIL=1 이면 실패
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
  old="$(date -d 2026-01-05 +%s)"; now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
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
    git checkout -q -b issue/8-done prod && echo 8 > docs/p8.md && git add docs/p8.md && git commit -q -m '#8 prod 에 없는 커밋' && git checkout -q prod || exit 1   # 순 변경 있음(#620 — 순 변경 0 이면 되돌림으로 정리됨)
    echo wip > "$AX/10/wip.txt"
    for f in handoff-9.md first-9.txt prompt-9.txt launch-9.sh handoff-9-t1.md handoff-9-t2.md handoff-10.md handoff-1.md first-1.txt handoff-99.md handoff-99-t1.md handoff-90-t1.md; do echo x > "$AX/$f"; done
    mkdir -p "$AX/thread-9/snap" "$AX/thread-99" "$AX/thread-90" && echo x > "$AX/thread-9/snap/a.txt"
    mkdir -p "$AX/out-9/tmp" "$AX/out-99" "$AX/out-90" "$AX/out-10" && echo x > "$AX/out-9/tmp/a.txt"   # 이슈 세션 결과물 폴더 (#974) — out-1 은 일부러 없음
    for b in issue/9-prod issue/10-auto issue/8-done issue/1-run; do printf '%s\t%s\n' "$b" "$(git rev-parse "$b")"; done > "$stub/refs.tsv"
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    # 운영 · 검수 릴리스 준비 구역(#852)용 가짜 release.sh — FAKE_REL 로 판정을 고름(ok · none · blocked · fail · slow). 기본은 ok · 실제 release.sh 는 시험하지 않음(release 묶음)
    cat > "$stub/release-fake.sh" <<'FAKE'
#!/usr/bin/env bash
case "$1:${FAKE_REL:-ok}" in
  PROD:ok) echo "[PROD] 기준 origin/prod @ abcd1234 · 직전 운영 PROD-20261215-01 · 포함: #5 #6 #7 "; exit 0 ;;
  QAS:ok) printf '[QAS] 기준 origin/qa @ abcd1234 · 직전 검수 QAS-20261215-01\n  이번 신규: #8 #9 \n  qa 에만 있음(이전부터): #2 \n'; exit 0 ;;
  *:none) echo "ERROR: prod 가 직전 운영 PROD-20261215-01 이후 바뀌지 않았습니다 — 새 $1 를 만들 필요 없음" >&2; exit 1 ;;
  *:blocked) echo "ERROR: #53 prod PR 이 없습니다 — pr.sh <이슈 브랜치> 53 prod 로 올리고 브리핑 · 승인 · 머지 먼저" >&2; exit 1 ;;
  *:fail) echo "ERROR: git fetch 실패 (GitHub 연결 확인)" >&2; exit 2 ;;
  *:slow) sleep 10; exit 0 ;;
esac
FAKE
    export RELEASE_SH="$stub/release-fake.sh"
    I="bash scripts/issues.sh"; R="env STUB_PERM=maintain STUB_ME=rel"
    mkfake_epic "$stub"
    # ---- status (#290) — 상황판 · 읽기 전용 · 시험 레포: #9 · #1 prod+PROD · #2 qa · #3 dev · #20 · #21 브랜치만 · #4 착수 전 ----
    printf '31\tqa\tissue/3-x\tfalse\tCONFLICTING\tfalse\t%s\n32\tdev\tissue/4-y\ttrue\tMERGEABLE\tfalse\t%s\n33\tprod\tissue/2-b\tfalse\tMERGEABLE\ttrue\n35\tqa\tissue/1-run\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n' "$(TZ=KST-9 date -d '5 days ago' +%Y-%m-%dT03:00:00Z)" "$(TZ=KST-9 date -d '9 days ago' +%Y-%m-%dT03:00:00Z)" "$today" > "$stub/prs.tsv"
    : > "$stub/log"; cp "$stub/issues.tsv" "$stub/issues.bak"; cp "$stub/ms.tsv" "$stub/ms.bak"
    # ---- 「마일스톤 없음」 목록 (#472) — 나와야 할 번호와 나오면 안 되는 번호 (닫힌 #10 · 마일스톤 있는 #1 · dev 만 #3) ----
    awk -F'\t' -v OFS='\t' '$1 == 2 || $1 == 9 || $1 == 10 { $11 = "" } { print }' "$stub/issues.bak" > "$stub/issues.tsv"
    check "milestone list — 마일스톤 없는 qa 반영 이슈는 #2 만" 0 "qa 반영됐지만 마일스톤 없는 이슈 1건 #2 " "" -- $R $I milestone list 배포-20261215
    grep -qxF "prod 반영됐지만 마일스톤 없는 열린 이슈 1건 #9 " <<< "$OUT" && ok "milestone list — 마일스톤 없는 prod 반영 열린 이슈는 #9 만" || bad "prod 반영 · 마일스톤 없음 목록 이상" "$OUT"
    cp "$stub/issues.bak" "$stub/issues.tsv"
    # ---- 필요한 조회만 (#472) ----
    called() { grep -q "$1" "$stub/calls"; }
    PQ='^api repos/test/sample --jq'
    : > "$stub/calls"
    check "list — 기본 목록은 열린 이슈만 읽음" 0 "#3 개발 반영된 일" "#5 " -- env STUB_ME=dev2 $I list
    called 'issues?state=open' && ! called 'issues?state=all' && ! called '/comments' && ok "list — 전체 이슈 · 완료 댓글 조회 없음" || bad "list 조회 이상" "$(cat "$stub/calls")"
    : > "$stub/calls"
    check "list --done — 완료 · 닫힘까지" 0 "#8 완료 처리된 일 · 완료(배포-20261208)" "" -- env STUB_ME=dev2 $I list --done
    : > "$stub/calls"
    check "can-work — 담당자는 권한 조회 없이" 0 "작업 가능" "" -- env STUB_ME=dev2 $I can-work 1
    ! called "$PQ" && ok "can-work(담당자) — 권한 조회 없음" || bad "담당자인데 권한 조회" "$(cat "$stub/calls")"
    : > "$stub/calls"
    check "show — 담당자 아님 + 개발자 권한은 거절 (지침 3.11)" 3 "조회 범위 밖" "본문-1" -- env STUB_ME=dev3 $I show 1
    called "$PQ" && ok "show(담당 · 생성 아님) — 권한을 보고 판정" || bad "권한을 안 봄" "$(cat "$stub/calls")"
    check "show — 담당 · 생성이 아니어도 릴리스 담당은 조회" 0 "본문-6" "" -- $R $I show 6
    check "can-work — 담당 · 생성 아님 + 릴리스 담당은 확인 요청" 4 "담당자를 @rel 로 바꾸고 진행할까요?" "" -- $R $I can-work 1
    : > "$stub/calls"
    check "members — 목록" 0 "dev1" "" -- env STUB_ME=dev1 $I members
    ! called "$PQ" && called '^api user' && ok "members — 요청자만 확인 · 권한 조회 없음" || bad "members 조회 이상" "$(cat "$stub/calls")"
    : > "$stub/calls"
    check "overlap — 요청자 · 권한 조회 없음" 0 "#21 (origin/issue/21-b" "" -- env STUB_ME= $I overlap 20
    ! called '^api user' && ! called "$PQ" && called '^auth status' && ok "overlap — 로그인 확인만" || bad "overlap 조회 이상" "$(cat "$stub/calls")"
    check "status — 남의 #6 은 조회 범위 밖 · 없는 #999 는 확인 못 함 (종료 0)" 0 "#6 — 조회 범위 밖" "" -- env STUB_ME=dev1 $I status 6 999
    # ---- 선행 관계 경고 (#637) — #2 는 qa 까지 · 다음 대상 prod · #3 은 dev 만 · #1 은 prod 에 있음 ----
    printf '## 목적\n가\n선행: #3, #1\n' > "$stub/body-2.md"
    check "status — (정상) 선행 #3 이 prod 에 없으면 경고 · prod 에 있는 #1 은 안 나옴" 0 "⚠ 선행 #3 이 prod 에 아직 없음" "선행 #1" -- env STUB_ME=dev1 $I status 2
    printf '## 목적\n가\n선행: #1\n' > "$stub/body-2.md"
    check "status — (경계) 선행 이슈가 이미 prod 에 있으면 경고 없음" 0 "#2 검수 중인 일" "⚠ 선행" -- env STUB_ME=dev1 $I status 2
    printf '## 목적\n선행 줄 없음\n' > "$stub/body-2.md"
    check "status — (경계) 「선행:」 줄이 없으면 경고 없음" 0 "#2 검수 중인 일" "⚠ 선행" -- env STUB_ME=dev1 $I status 2
    rm -f "$stub/body-2.md"
    : > "$stub/gql"
    check "status — 번호 없으면 열린 배포 마일스톤 전체 · 열린 이슈 없는 마일스톤은 안내 · 완료 처리 안내" 0 "[배포-20261208 (배포일 2026-12-08)]" "" -- $R $I status
    [ "$(wc -l < "$stub/gql")" = 1 ] && cmp -s "$stub/issues.tsv" "$stub/issues.bak" && [ ! -s "$stub/log" ] && ok "status — 열린 PR 은 한 번만 조회 · 쓰기(PATCH · 댓글) 없음" || bad "status — PR 조회 횟수 또는 쓰기 이상" "$(cat "$stub/gql" "$stub/log")"
    # ---- now (#890) — 지금 사람이 할 일만 최대 세 줄 · 읽기 전용 ----
    check "now — (정상) 승인 대기 qa PR 이 맨 앞 · 세 줄까지 · 넘치면 「그 밖 n건」" 0 "· 승인 대기 — #35 (이슈 #1) qa 선택 창" "" -- $R $I now
    [ "$(grep -c '^· ' <<< "$OUT")" -le 3 ] && ! grep -qE '^\[|릴리스 준비|릴리스 대기' <<< "$OUT" && ok "now — 최대 세 줄 · 상황판 구역 · 릴리스 대기 없음" || bad "now 출력 모양 이상" "$OUT"
    check "now — (정상) 내 몫이 없으면 「지금 할 일 없음」" 0 "지금 할 일 없음" "· 승인 대기" -- env STUB_PERM=write STUB_ME=dev3 $I now
    check "now — (예외) 이슈 조회 실패는 「확인 못 함」 한 줄 · 종료 0" 0 "확인 못 함 — GitHub 에서 이슈" "지금 할 일 없음" -- env STUB_PERM=maintain STUB_ME=rel STUB_ISSUES_FAIL=1 $I now
    [ "$(grep -c '^확인 못 함' <<< "$OUT")" = 1 ] && ! grep -q '^  ' <<< "$OUT" && ok "now — 조회 실패는 「확인 못 함」 한 줄" || bad "now 조회 실패 줄 수 이상" "$OUT"
    check "now — (예외) 열린 PR 조회 실패도 「확인 못 함」 한 줄 · 종료 0" 0 "확인 못 함 — 열린 PR" "지금 할 일 없음" -- env STUB_PERM=maintain STUB_ME=rel STUB_PRS_FAIL=1 $I now
    check "now — 인자는 받지 않음" 1 "now 는 인자가 없습니다" "" -- $R $I now 3
    cp "$stub/prs.tsv" "$stub/prs.bak"; printf '36\tprod\tissue/777-tool\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n37\tqa\tissue/778-held\tfalse\tMERGEABLE\ttrue\t%sT01:00:00Z\n' "$today" "$today" >> "$stub/prs.tsv"
    check "now — (정상) 배포 마일스톤 밖 · 이슈 목록에 없는 이슈의 열린 prod PR(#36)도 승인 대기로 나옴" 0 "승인 대기 — #36 (이슈 #777) prod 선택 창" "" -- $R $I now
    ! grep -q '#37' <<< "$OUT" && grep -qx 1 <<< "$(grep -c '#35 (이슈 #1) qa 선택 창' <<< "$OUT")" && ok "now — 보류 PR(#37)은 안 나오고 마일스톤 안 #35 는 한 번만" || bad "now PR 줄 이상" "$OUT"
    # 카드 대기 수 (#1291) — 세 줄에 잘려도 장수는 맞게 · 조회 실패는 0 이라고 하지 않음
    printf '38\tqa\tissue/779-a\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n39\tprod\tissue/780-b\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n' "$today" "$today" >> "$stub/prs.tsv"
    check "now — (경계 #1291) 승인 대기 카드 4장이면 「카드 대기 4장」 · 줄은 여전히 세 줄까지" 0 "카드 대기 4장 (승인 대기 PR 4건)" "" -- $R $I now
    [ "$(grep -c '^· ' <<< "$OUT")" -le 3 ] && ok "now — (#1291) 카드가 넷이어도 할 일 줄은 세 줄까지" || bad "now 줄 수 이상" "$OUT"
    sed -i '/^39\t/d' "$stub/prs.tsv"
    check "now — (경계 #1291) 3장이면 「카드 대기 3장」" 0 "카드 대기 3장 (승인 대기 PR 3건)" "" -- $R $I now
    check "now — (예외 #1291) 열린 PR 조회 실패면 장수를 내지 않음(0 이라고 하지 않음)" 0 "확인 못 함 — 열린 PR" "카드 대기" -- env STUB_PERM=maintain STUB_ME=rel STUB_PRS_FAIL=1 $I now
    # 헛도는 프로그램 보이기 (#1291) — 가짜 목록(BUSY_PROCS_FILE): 8일째 코어 하나를 쓰는 bash 만 나오고, 쉬는 개발 서버 · 셸 도구가 아닌 것(백신) · 한 시간 안 된 것은 안 나옴
    printf '111\t700000\t690000\t12-19 10:00\tbash.exe\tbash -c while :; do :; done\n222\t18000\t360\t12-27 09:00\tjava.exe\tjava -jar dev.jar\n333\t900000\t800000\t12-16 19:00\tMsMpEng.exe\tMsMpEng\n444\t1800\t1790\t12-27 13:00\tnode.exe\tnode build.js\n555\t9000\t8000\t12-27 11:00\tnode.exe\tnode run.js --token=abcdef123456 x\n666\t9000\t8000\t12-27 11:00\tgit.exe\tgit fetch https://ghx_SECRETURL@host/r.git\n777\t9000\t8000\t12-27 11:00\tpython.exe\tpython - SECRETSTDIN\n888\t9000\t8000\t12-27 11:00\tbash.exe\t"C:\\Program Files\\Git\\bin\\bash.exe" -pSECRETP -u name:SECRETU /c/work/loop.sh\n999\t9000\t8000\t12-27 11:00\tbash.exe\tbash /c/work/run-loop.sh --password hunter2\n' > "$W/issues/busy.tsv"
    check "status — (정상 #1291) 한 시간 넘게 CPU 를 쓰는 셸 도구가 있으면 한 줄씩(번호 · 시작 · CPU 시간 · 프로그램 이름) · bash -c 는 「(글 생략)」" 0 "  번호 111 · 시작 12-19 10:00 · CPU 191.7시간 · bash.exe (글 생략)" "번호 222" -- env BUSY_PROCS_FILE="$W/issues/busy.tsv" $R $I status
    grep -qF "⚠ 한 시간 넘게 CPU 를 쓰는 프로그램 6개" <<< "$OUT" && ! grep -qE '번호 (333|444)' <<< "$OUT" && ok "status — (#1291) 셸 도구가 아닌 것 · 한 시간 안 된 것은 빠짐" || bad "헛도는 프로그램 줄 이상" "$(grep -A7 '한 시간 넘게' <<< "$OUT")"
    # 명령 글은 보이지 않음 — 프로그램 이름과 스크립트 파일 이름만(주소 안의 토큰 · -p값 · -u 이름:값 · --token= · --password 값 · bash -c 의 글 · python - 뒤 글이 하나도 안 나옴)
    ! grep -qE 'abcdef123456|ghx_SECRETURL|SECRETSTDIN|SECRETP|SECRETU|hunter2|while|host/r|--token|--password|name:' <<< "$OUT" && ok "status — (예외 #1291) 헛도는 프로그램 줄에 명령 글 · 비밀값 모양이 하나도 나오지 않음" || bad "헛도는 프로그램 줄에 명령 글이 나옴" "$(grep -A7 '한 시간 넘게' <<< "$OUT")"
    grep -qxF "  번호 555 · 시작 12-27 11:00 · CPU 2.2시간 · node.exe run.js" <<< "$OUT" && grep -qxF "  번호 999 · 시작 12-27 11:00 · CPU 2.2시간 · bash.exe run-loop.sh" <<< "$OUT" && grep -qxF "  번호 666 · 시작 12-27 11:00 · CPU 2.2시간 · git.exe (글 생략)" <<< "$OUT" && grep -qxF "  번호 777 · 시작 12-27 11:00 · CPU 2.2시간 · python.exe (글 생략)" <<< "$OUT" && grep -qxF "  번호 888 · 시작 12-27 11:00 · CPU 2.2시간 · bash.exe (글 생략)" <<< "$OUT" && ok "status — (정상 #1291) 스크립트 파일 이름만 보이고(경로 · 인자 없음) 스크립트가 없으면 「(글 생략)」" || bad "헛도는 프로그램 줄 모양 이상" "$(grep -A7 '한 시간 넘게' <<< "$OUT")"
    check "status — (정상 #1291) 쉬는 개발 서버뿐이면 아무 줄도 없음" 0 "[열린 PR]" "한 시간 넘게" -- $R $I status
    check "status — (예외 #1291) 프로그램 목록을 읽지 못하면 「확인 못 함」 한 줄 · 상황판은 그대로 끝남(종료 0)" 0 "한 시간 넘게 CPU 를 쓰는 프로그램: 확인 못 함" "" -- env BUSY_PROCS_FILE="$W/issues/no-such-file" $R $I status
    grep -qF "[열린 PR]" <<< "$OUT" && ok "status — (#1291) 목록을 못 읽어도 상황판 구역은 그대로 나옴" || bad "목록 실패 때 상황판이 끊김" "$OUT"
    cp "$stub/prs.bak" "$stub/prs.tsv"
    check "now — (경계 #1291) 내 몫 카드가 없으면 「카드 대기 0장」" 0 "카드 대기 0장" "" -- env STUB_PERM=write STUB_ME=dev3 $I now
    # 재작업(#1291): GitHub 가 충돌 여부를 아직 계산 중(UNKNOWN)인 PR 은 장수 옆에 따로 · 한 장으로 세는 것은 AI 도구 변경의 qa · prod 뿐 · 「확인 필요」 · 「오래 멈춤」이 있어도 승인 대기 줄이 남음
    printf '44\tqa\tissue/783-u\tfalse\tUNKNOWN\tfalse\t%sT01:00:00Z\n' "$today" >> "$stub/prs.tsv"
    check "now — (예외 #1291) 충돌 확인 중인 PR 은 「+ 충돌 확인 중 1건」으로 보임(없는 것처럼 세지 않음)" 0 "카드 대기 1장 (승인 대기 PR 1건) + 충돌 확인 중 1건" "" -- $R $I now
    mkbr() {   # mkbr <브랜치> <파일> — origin/prod 위에 그 파일 하나를 더한 커밋을 origin 에 올림(작업 폴더 · 브랜치는 건드리지 않음)
      local t c
      t="$(export GIT_INDEX_FILE="$W/issues/idx-$$"; git read-tree origin/prod && git update-index --add --cacheinfo "100644,$(printf x | git hash-object -w --stdin),$2" && git write-tree)" && c="$(git commit-tree "$t" -p origin/prod -m "#781 x")" && git update-ref "refs/remotes/origin/$1" "$c"
    }
    mkbr issue/781-tool scripts/x-1291.sh && mkbr issue/782-app backend/X1291.java || bad "준비 실패 — 가짜 브랜치"
    cp "$stub/prs.bak" "$stub/prs.tsv"; printf '40\tqa\tissue/781-tool\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n41\tprod\tissue/781-tool\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n42\tqa\tissue/782-app\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n43\tprod\tissue/782-app\tfalse\tMERGEABLE\tfalse\t%sT01:00:00Z\n' "$today" "$today" "$today" "$today" >> "$stub/prs.tsv"
    check "now — (경계 #1291) qa · prod PR 을 한 장으로 세는 것은 AI 도구 변경뿐 — 도구 이슈 1장 + 앱 이슈 2장 + 기존 1장" 0 "카드 대기 4장 (승인 대기 PR 5건)" "" -- $R $I now
    sed -i 's#^40\tqa\tissue/781-tool#40\tqa\tconflict/781-qa#; s#^42\tqa\tissue/782-app#42\tqa\tconflict/782-qa#' "$stub/prs.tsv"
    check "now — (경계 #1291) qa 를 충돌 임시 PR(conflict/<번호>-qa)로 올린 도구 이슈도 한 장 · 앱 이슈는 그대로 두 장" 0 "카드 대기 4장 (승인 대기 PR 5건)" "" -- $R $I now
    sed -i 's#^40\tqa\tconflict/781-qa#40\tqa\tconflict/999-qa#' "$stub/prs.tsv"
    check "now — (예외 #1291) 다른 이슈의 임시 브랜치가 낀 쌍은 한 장으로 세지 않음" 0 "승인 대기 PR 5건" "카드 대기 4장" -- $R $I now
    git update-ref -d refs/remotes/origin/issue/781-tool; git update-ref -d refs/remotes/origin/issue/782-app
    cp "$stub/prs.bak" "$stub/prs.tsv"
    check "now — (회귀 #1291) 내 몫 「오래 멈춤」이 있어도 「승인 대기」 줄이 지워지지 않음" 0 "· 승인 대기 — #35 (이슈 #1) qa 선택 창" "" -- env STUB_PERM=maintain STUB_ME=dev2 $I now
    grep -qF "· 오래 멈춤 — PR #31" <<< "$OUT" && ok "now — (#1291) 그 출력에 「오래 멈춤」 줄도 함께 있음" || bad "now 오래 멈춤 줄 없음(시험 전제)" "$OUT"
    cp "$stub/prs.bak" "$stub/prs.tsv"
    : > "$stub/log"
    $R $I now >/dev/null 2>&1; [ ! -s "$stub/log" ] && cmp -s "$stub/issues.tsv" "$stub/issues.bak" && ok "now — 쓰기(PATCH · 댓글) 없음" || bad "now 가 뭔가 씀" "$(cat "$stub/log")"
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
    git update-ref refs/remotes/origin/dev "$dev0"; git update-ref refs/remotes/origin/qa "$qa0"; cp "$stub/issues.bak" "$stub/issues.tsv"
    # (#559) 커밋이 없는 이슈 브랜치(끝 = prod)는 반영 ✅ 가 아니다 · PROD 릴리스 대기에도 안 올림
    git update-ref refs/remotes/origin/issue/4-empty origin/prod   # 시험 레포의 origin 은 가짜 주소라 원격 추적 참조를 직접 만든다
    check "status — (#559 회귀) 커밋 0 인 브랜치는 「커밋 없음」 · 반영 ✅ 아님 · 릴리스 대기 아님" 0 "dev ❌ | qa ❌ | QAS - | prod ❌ | PROD - | 다음: 커밋 없음" "릴리스 대기" -- $R $I status 4
    git update-ref -d refs/remotes/origin/issue/4-empty
    check "status — 개발자 dev1 은 조회 범위 안만 (#6 · #2 담당 아님 → #1 · #2 만 생성자)" 0 "요청자 dev1(개발자)" "#6 " -- env STUB_ME=dev1 $I status
    # ---- (#618) prod 머지 · 완료 조건 미체크 구역 — 마지막 PROD- 태그 뒤 origin/prod 의 앱 이슈 · 마일스톤과 무관 · 시험 뒤 원래 ref 로 되돌림 ----
    prod0="$(git rev-parse refs/remotes/origin/prod)"; tp="$(git rev-parse "$prod0^{tree}")"
    ct() { git commit-tree "$tp" -p "$1" -m "$2"; }   # 파일 변화 없는 커밋 = 앱 변경으로 판정
    u1="$(ct "$prod0" "#70 앱 · 미체크 2")"; u2="$(ct "$u1" "#71 앱 · 모두 체크")"; u3="$(ct "$u2" "#73 앱 · 닫힘 · 미체크")"
    u4="$(ct "$u3" "#74 앱 · 본문 못 읽음")"; u5="$(ct "$u4" "#75 앱 · 완료 조건 절 없음")"
    ix="$work/.git/idx-t618"; rm -f "$ix"; GIT_INDEX_FILE="$ix" git read-tree "$prod0" && GIT_INDEX_FILE="$ix" git update-index --add --cacheinfo "100644,$(echo t | git hash-object -w --stdin),docs/t618.md"
    u6="$(git commit-tree "$(GIT_INDEX_FILE="$ix" git write-tree)" -p "$u5" -m "#72 AI 도구 변경 · 미체크")"; rm -f "$ix"
    u7="$(git commit-tree "$u6^{tree}" -p "$u6" -m "#76 앱 · 마일스톤 없이 닫힘 · 미체크")"   # 파일 변화 없는 커밋(u6 과 같은 트리)
    git update-ref refs/remotes/origin/prod "$u7"
    row 76 closed dev1 dev1 "$now" "$today" "" "마일스톤 없이 닫힌 앱 이슈" >> "$stub/issues.tsv"; printf '## 완료 조건\n- [ ] 정상\n' > "$stub/body-76.md"
    row 70 open dev1 dev1 "$now" "$today" "" "미체크 앱 이슈(마일스톤 없음)" >> "$stub/issues.tsv"; row 71 open dev1 dev1 "$now" "$today" 배포-20261215 "모두 체크한 앱 이슈" >> "$stub/issues.tsv"
    row 72 open dev1 dev1 "$now" "$today" "" "AI 도구 변경" >> "$stub/issues.tsv"; row 73 closed dev1 dev1 "$now" "$today" 배포-20261215 "닫힌 앱 이슈" >> "$stub/issues.tsv"
    row 74 open dev1 dev1 "$now" "$today" "" "본문 없는 이슈" >> "$stub/issues.tsv"; row 75 open dev1 dev1 "$now" "$today" "" "완료 조건 절 없는 이슈" >> "$stub/issues.tsv"
    printf '## 목적\n- [ ] 이건 완료 조건이 아님\n\n## 완료 조건\n\n- [ ] 정상\n- [x] 예외\n- [ ] 경계\n\n## 확인 방법\n- [ ] 이것도 아님\n' > "$stub/body-70.md"
    printf '## 완료 조건\r\n- [x] 정상\r\n- [x] 경계\r\n' > "$stub/body-71.md"; printf '## 완료 조건\n- [ ] 정상\n' > "$stub/body-72.md"
    printf '## 완료 조건\n- [ ] 정상\n' > "$stub/body-73.md"; printf '## 목적\n본문만\n' > "$stub/body-75.md"; printf '## 완료 조건\n- [ ] 정상\n' > "$stub/body-1.md"; rm -f "$stub/body-74.md"
    check "status — (#618) prod 머지 · 마일스톤 없는 앱 이슈 #70 은 미체크 2개(완료 조건 절 안만 셈)로 나옴" 0 "#70 미체크 앱 이슈(마일스톤 없음) — 미체크 2개" "" -- $R $I status
    check "status — (#618) 마일스톤 있는 닫힌 앱 이슈 #73 도 미체크면 「닫힘」으로 나옴" 0 "#73 닫힌 앱 이슈 — 미체크 1개 · 닫힘" "" -- $R $I status
    check "status — (#913) 마일스톤 없이 완료 처리 밖에서 닫힌 앱 이슈 #76 도 미체크면 「닫힘」으로 나옴(3.14-9 마일스톤과 상관없이)" 0 "#76 마일스톤 없이 닫힌 앱 이슈 — 미체크 1개 · 닫힘" "" -- $R $I status
    check "status — (#618) 본문을 읽지 못한 #74 는 「확인 못 함」 (종료 0)" 0 "#74 본문 없는 이슈 — 확인 못 함" "" -- $R $I status
    check "status — (#618) 모두 체크한 #71 · AI 도구 변경 #72 · 완료 조건 절 없는 #75 · PROD 태그에 이미 들어간 #1 은 구역에 안 나옴" 0 "[prod 머지 · 완료 조건 미체크" "#71 미체크" -- $R $I status
    ! grep -qE '^  #(72|75|1) ' <<< "$(awk '/^\[prod 머지 · 완료 조건 미체크/{s=1;next} /^\[/{s=0} s' <<< "$OUT")" && ok "status — (#618) #72 · #75 · #1 은 미체크 구역에 없음" || bad "미체크 구역에 안 나와야 할 이슈가 나옴" "$OUT"
    check "status — (#618) 번호를 지정하면 미체크 구역은 생략" 0 "#70 " "[prod 머지 · 완료 조건 미체크" -- $R $I status 70
    # (#726) prod 에 들어갔는데 배포 마일스톤이 없는 열린 이슈 — 다음 할 일 「배포 마일스톤에 넣기」 · AI 도구 변경(#72)은 뺌 · 마일스톤이 있는 이슈에는 안 붙음
    check "status — (#726) 마일스톤 없이 prod 에 들어간 #70 은 「배포 마일스톤에 넣기」" 0 "다음: 배포 마일스톤에 넣기 → " "" -- $R $I status
    grep -qF "[배포 마일스톤 없음 · prod 에 들어간 열린 이슈" <<< "$OUT" && ! grep -qE '^#72 ' <<< "$OUT" && ok "status — (#726) 구역이 따로 나오고 AI 도구 변경 #72 는 없음" || bad "구역 · AI 도구 변경 제외 이상" "$OUT"
    check "status — (#726) 번호를 지정해도 #70 에 「배포 마일스톤에 넣기」" 0 "#70 미체크 앱 이슈(마일스톤 없음)" "" -- $R $I status 70
    grep -qF "다음: 배포 마일스톤에 넣기 → " <<< "$OUT" && ok "status <번호> — (#726) 다음 할 일에 마일스톤 넣기" || bad "지정 조회에 안 나옴" "$OUT"
    check "status — (#726) 마일스톤이 있는 이슈 #9 에는 붙지 않음" 0 "#9 " "배포 마일스톤에 넣기" -- $R $I status 9
    # ---- (#852) 운영 · 검수 릴리스 준비 구역 — release.sh --dry-run 판정을 그대로 한 줄 · 실패는 「확인 못 함」 · 상황판은 안 멈춤 ----
    check "status — (#852) 정상: 운영 준비됨 · 직전 PROD 태그 · 지난 날 수 · 나갈 이슈 3건" 0 "[운영 릴리스 준비]" "" -- $R $I status
    grep -qE '^  직전 PROD-20261215-01 \([0-9]+일 전\) · 준비됨 · 지금 나갈 이슈 3건$' <<< "$OUT" && ok "status — (#852) 운영 한 줄 모양" || bad "운영 한 줄 이상" "$OUT"
    grep -qE '^  직전 QAS-.* 준비됨 · 신규 이슈 2건 \(이전부터 qa 에만 있음 1건\)$|^  직전 QAS 태그 없음 · 준비됨 · 신규 이슈 2건 \(이전부터 qa 에만 있음 1건\)$' <<< "$OUT" && ok "status — (#852) 검수 한 줄(신규 2건 · 이전부터 1건)" || bad "검수 한 줄 이상" "$OUT"
    check "status — (#852) 경계: 직전 태그 뒤 나갈 것이 없으면 「나갈 것 없음」" 0 "  직전 PROD-20261215-01" "" -- $R env FAKE_REL=none $I status
    grep -qE '^  직전 PROD-.* · 나갈 것 없음$' <<< "$OUT" && ok "status — (#852) 운영 나갈 것 없음" || bad "나갈 것 없음 표시 이상" "$OUT"
    check "status — (#852) 막히면 첫 막힘 이유와 이슈 번호(#53)" 0 "· 막힘 — #53 prod PR 이 없습니다" "준비됨" -- $R env FAKE_REL=blocked $I status
    check "status — (#852) 예외: 판정이 실패(종료 2)해도 「확인 못 함」 · 상황판은 계속(종료 0 · 이슈 줄 나옴)" 0 "· 확인 못 함 — 판정 실패(종료 2)" "" -- $R env FAKE_REL=fail $I status
    grep -qF "[배포-20261215 (배포일 2026-12-15)]" <<< "$OUT" && ok "status — (#852) 판정 실패여도 이슈 구역은 그대로" || bad "판정 실패 때 이슈 구역 없음" "$OUT"
    check "status — (#852) 예외: 시간 초과면 「확인 못 함」 · 시간 초과" 0 "· 확인 못 함 — 시간 초과(1초)" "" -- $R env FAKE_REL=slow RELEASE_TIMEOUT=1 $I status
    check "status — (#852) 번호를 지정하면 릴리스 준비 구역은 생략" 0 "#9 " "릴리스 준비" -- $R $I status 9
    # ---- (#869) 오래 멈춘 것 — 기준 일수(STALE_DAYS) 이상 그대로인 것을 담당자별로 · 미만은 안 보임 · 날짜를 못 읽으면 그 줄만 「확인 못 함」 ----
    check "status — (#869) 정상: qa PR #31 은 5일째 그대로(담당 dev2 · 이슈 #3)" 0 "[오래 멈춘 것 — 3일 이상 그대로" "" -- $R $I status
    grep -qE '^    PR #31 → qa \(이슈 #3\) \[충돌\] — 마지막 변경 뒤 5일째 그대로$' <<< "$OUT" && ok "status — (#869) PR 줄 모양(5일 · 충돌 표시)" || bad "PR 줄 이상" "$OUT"
    grep -qE '^  dev2$' <<< "$(awk '/^\[오래 멈춘 것/{s=1;next} /^\[/{s=0} s' <<< "$OUT")" && ok "status — (#869) 담당자(dev2)별로 묶음" || bad "담당자 묶음 이상" "$OUT"
    ! grep -qE 'PR #35|PR #32' <<< "$(awk '/^\[오래 멈춘 것/{s=1;next} /^\[/{s=0} s' <<< "$OUT")" && ok "status — (#869) 경계: 오늘 바뀐 PR #35 · dev 대상 PR #32 는 안 보임" || bad "기준 미만 · dev PR 이 보임" "$OUT"
    grep -qE '^    PR #33 → prod \(이슈 #2\) \[보류\] — 확인 못 함' <<< "$(awk '/^\[오래 멈춘 것/{s=1;next} /^\[/{s=0} s' <<< "$OUT")" && ok "status — (#869) 예외: 날짜가 없는 PR #33 만 「확인 못 함」" || bad "확인 못 함 줄 이상" "$OUT"
    check "status — (#869) 이슈: 검수에만 있는 #2 는 기준 0일이면 보임(qa 에 직접 커밋한 날 = 오늘)" 0 "#2 검수 중인 일 — QAS 릴리스 대기 · 0일째 그대로" "" -- $R env STALE_DAYS=0 $I status
    check "status — (#869) 경계: 기준 3일이면 오늘 들어간 이슈는 안 보임" 0 "[오래 멈춘 것" "QAS 릴리스 대기 · 0일째" -- $R $I status
    check "status — (#869) 기준 일수가 숫자가 아니면 거부" 1 "STALE_DAYS" "" -- $R env STALE_DAYS=abc $I status
    : > "$stub/prs.tsv"
    check "status — (#869) 경계: 멈춘 것이 하나도 없으면 구역 생략" 0 "[열린 PR]" "[오래 멈춘 것" -- $R $I status
    check "status — (#869) 번호를 지정하면 구역 생략" 0 "#9 " "[오래 멈춘 것" -- $R env STALE_DAYS=0 $I status 9
    : > "$stub/log"; $R $I status > /dev/null 2>&1; cmp -s "$stub/issues.tsv" "$stub/issues.bak" && ok "status — (#618) 쓰기 없음" || true
    ptags="$(git for-each-ref --format='%(refname) %(objectname)' 'refs/tags/PROD-*')"
    while read -r r _; do git update-ref -d "$r"; done <<< "$ptags"
    check "status — (#618) PROD 태그가 없으면 「PROD 태그 없음 — 확인 못 함」 한 줄 · 종료 0" 0 "PROD 태그 없음 — 확인 못 함" "#70 미체크 앱 이슈(마일스톤 없음) — 미체크" -- $R $I status
    while read -r r h; do git update-ref "$r" "$h"; done <<< "$ptags"
    git update-ref refs/remotes/origin/prod "$prod0"; cp "$stub/issues.bak" "$stub/issues.tsv"; rm -f "$stub"/body-7[0-5].md "$stub/body-1.md"
    # ---- (#726) 에픽 구역 · list 의 에픽 표시 · --stage · milestone add 에픽 거부 ----
    row 90 open dev1 dev1 "$now" "$today" "" "시험 에픽" >> "$stub/issues.tsv"
    awk -F'\t' -v OFS='\t' '$1 == 90 { $5 = "에픽" } $1 == 3 { $13 = "90" } { print }' "$stub/issues.tsv" > "$stub/.t" && mv "$stub/.t" "$stub/issues.tsv"
    printf '종류: 끝이 있는 기능\n\n## 남은 일\n\n| 할 일 | 왜 | 지금 | 이슈 |\n|---|---|---|---|\n| 일 하나 | 왜 | 지금 | #9 |\n| 일 둘 | 왜 | 지금 | #2 · #3 |\n| 일 셋 | 왜 | 지금 | #20 |\n| 일 넷 | 왜 | 사람 확인 대기 | — |\n| 일 다섯 | 왜 | 지금 | #4 |\n| 일 여섯 | 왜 | 지금 | #8 |\n\n## 끝난 일\n\n아직 없다.\n' > "$stub/body-90.md"
    check "status — (#726) 에픽 구역: 에픽마다 남은 일 줄과 지금 단계" 0 "#90 시험 에픽 · [끝이 있는 기능] · 남은 일 6줄 · 끝난 일 0줄" "" -- $R $I status
    for k in "  1. 일 하나 — 운영 반영 대기 (#9)" "  2. 일 둘 — 개발 확인 (#2 #3)" "  3. 일 셋 — 확인 못 함 (#20)" "  4. 일 넷 — 사람 확인 대기" "  5. 일 다섯 — 시작 전 (#4)" "  6. 일 여섯 — 운영 반영 (#8)"; do
      grep -qxF -- "$k" <<< "$OUT" && ok "status 에픽 구역 — 「$k」" || bad "에픽 구역에 「$k」 없음" "$OUT"
    done
    grep -qE '^에픽 없음: [0-9]+건$' <<< "$OUT" && ok "status — (#726) 끝에 「에픽 없음: n건」" || bad "에픽 없음 줄 없음" "$OUT"
    check "status — (#726) 번호를 지정하면 에픽 구역은 생략" 0 "#9 " "[에픽]" -- $R $I status 9
    check "status --stage — (#726) 이슈의 단계 이름 하나만" 0 "개발 확인" "#3" -- $R $I status --stage 3
    check "status --stage — 운영 반영 대기(prod · 열림)" 0 "운영 반영 대기" "" -- $R $I status --stage 9
    check "status --stage — 운영 반영(닫힘)" 0 "운영 반영" "대기" -- $R $I status --stage 8
    check "status --stage — 시작 전(브랜치 없음)" 0 "시작 전" "" -- $R $I status --stage 4
    check "status --stage — 이슈 번호가 하나여야 함" 1 "status --stage <번호>" "" -- $R $I status --stage
    check "--stage 는 status 에만" 1 "--stage 는 status 에만" "" -- $R $I list --stage
    # ---- (#868) 새 사람 댓글 — 작업 폴더 · 작업지시서가 있는 이슈(#9 · #10 · #1)만 · 기준(issue-seen) 뒤 · 내 댓글(rel) · 도구 댓글 · 「댓글 확인」 앞 제외 · 읽기만 ----
    local SB CW="$stub/cw.tsv" cwl; SB="$(git rev-parse --path-format=absolute --git-common-dir)/issue-seen"; mkdir -p "$SB"
    printf 'c1 2026-12-01T00:00:00Z\n' > "$SB/9"; printf 'c1 2026-12-01T00:00:00Z\n' > "$SB/10"; rm -f "$SB/1"
    cwl() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5"; }   # 키 id 날짜 작성자 첫 줄
    { printf 'i9\tSTATE\tOPEN\n'; cwl i9 c0 2026-11-30T00:00:00Z pm '옛 댓글'; cwl i9 c1 2026-12-01T00:00:00Z pm '기준 댓글'; cwl i9 c2 2026-12-02T00:00:00Z pm '하지 말아 주세요'
      cwl i9 c3 2026-12-02T01:00:00Z rel '내가 단 댓글'; cwl i9 c4 2026-12-02T02:00:00Z rel '작업 시작 — 브랜치 issue/9-prod'; cwl i9 c5 2026-12-02T03:00:00Z pm '두 번째 새 댓글'
      printf 'i10\tSTATE\tCLOSED\n'; cwl i10 c8 2026-12-02T00:00:00Z pm '닫힌 이슈 댓글'
      printf 'i1\tSTATE\tOPEN\n'; cwl i1 c7 2026-12-02T00:00:00Z pm '기준 없는 이슈 댓글'; } > "$CW"
    cp -r "$SB" "$stub/seen.bak"; rm -f "$stub/cwq"
    check "comments — (정상 #868) 작업 폴더가 있는 이슈의 새 사람 댓글을 이슈별로 · 3건 조회가 아니라 한 번" 0 "🟡 새 댓글 2건 — 이슈 #9" "" -- $R $I comments
    [ "$(wc -l < "$stub/cwq")" = 1 ] && ok "comments — (#868) 조회는 한 번(이슈마다 부르지 않음)" || bad "(#868) 조회 횟수" "$(cat "$stub/cwq")"
    OUT="$($R $I comments 2>&1)"
    grep -qF "  - 2026-12-02 pm: 하지 말아 주세요" <<< "$OUT" && grep -qF "두 번째 새 댓글" <<< "$OUT" && ! grep -qE '옛 댓글|기준 댓글|내가 단 댓글|작업 시작|닫힌 이슈 댓글|기준 없는 이슈' <<< "$OUT" && ok "comments — (정상 #868) 작성자 · 날짜 · 첫 줄 · 기준 앞 · 내 댓글 · 도구 댓글 · 닫힌 이슈 · 기준 없는 이슈는 뺌" || bad "(#868) 새 댓글 내용" "$OUT"
    check "comments — (#868) 번호를 주면 그 이슈만" 0 "내 진행 중 이슈 1건" "#1 " -- $R $I comments 9
    [ "$(diff -r "$SB" "$stub/seen.bak" && echo same)" = same ] && ok "comments — (#868) 기준(issue-seen)을 옮기지 않음 · 몇 번 돌려도 같음" || bad "(#868) 기준이 바뀜" "$(diff -r "$SB" "$stub/seen.bak")"
    cwl i9 c6 2026-12-03T00:00:00Z rel '2026-12-03 댓글 확인 — 반영함' >> "$CW"; cwl i9 c9 2026-12-04T00:00:00Z pm '확인 뒤 새 댓글' >> "$CW"
    OUT="$($R $I comments 2>&1)"
    grep -qF "🟡 새 댓글 1건 — 이슈 #9" <<< "$OUT" && grep -qF "확인 뒤 새 댓글" <<< "$OUT" && ! grep -qE '하지 말아 주세요|두 번째 새 댓글' <<< "$OUT" && ok "comments — (정상 #868) 「댓글 확인」 댓글 앞은 새 댓글에서 뺌" || bad "(#868) 댓글 확인 기준" "$OUT"
    check "status — (정상 #868) [새 댓글] 구역: 이슈 번호 · 건수 · 첫 줄" 0 "  #9 1건 — 확인 뒤 새 댓글" "" -- $R $I status
    check "status <번호> — (#868) 번호를 지정하면 [새 댓글] 구역은 생략" 0 "#9 " "[새 댓글" -- $R $I status 9
    grep -v 'i9.*확인 뒤 새 댓글' "$CW" > "$stub/.t" && mv "$stub/.t" "$CW"
    check "comments — (경계 #868) 새 댓글이 없으면 「새 댓글 없음」" 0 "새 댓글 없음" "🟡" -- $R $I comments
    check "status — (경계 #868) 새 댓글이 없으면 구역 생략" 0 "[열린 PR]" "[새 댓글" -- $R $I status
    check "comments — (예외 #868) 조회 실패는 「확인 못 함」 한 줄 · 멈추지 않음(종료 0)" 0 "#9 — 확인 못 함 (이슈 조회 실패)" "" -- env STUB_CW_FAIL=1 STUB_PERM=maintain STUB_ME=rel $I comments
    check "status — (예외 #868) 조회 실패여도 상황판은 계속 · [새 댓글] 에 「확인 못 함」" 0 "  #9 — 확인 못 함 (이슈 조회 실패)" "" -- env STUB_CW_FAIL=1 STUB_PERM=maintain STUB_ME=rel $I status
    check "comments — (예외 #868) 번호가 아니면 사용법 오류" 1 "comments 인자는 이슈 번호" "" -- $R $I comments abc
    check "list — (#726) 본문 「에픽: #n」 이 있는 이슈 줄에 「에픽 #90」" 0 "#3 개발 반영된 일 · dev 반영" "" -- env STUB_ME=dev2 $I list
    grep -qE '^#3 .* · 에픽 #90$' <<< "$OUT" && ok "list — (#726) 줄 끝에 에픽 표시" || bad "에픽 표시 없음" "$OUT"
    ! grep -q '에픽 #' <<< "$(grep -E '^#[0-9]+ ' <<< "$OUT" | grep -v '^#3 ')" && ok "list — (#726) 에픽 줄이 없는 이슈는 그대로(표시 없음)" || bad "에픽 없는 이슈에 표시가 붙음" "$OUT"
    check "milestone add — (#726) 에픽은 거부(종료 3) · 아무것도 바꾸지 않음" 3 "#90 제외 — 에픽은 배포 마일스톤에 넣지 않음" "" -- $R $I milestone add 배포-20261215 90 --yes
    cp "$stub/issues.bak" "$stub/issues.tsv"; rm -f "$stub/body-90.md"
    # ---- 담당자 · 조회 범위 (요청서 시험 1 ~ 18) ----
    check "B 「이슈 목록」 — 담당 #3 (dev 반영) · 운영 반영만 된 #1 도 열려 있으니 보임 · 남의 #6 은 안 보임" 0 "#3 개발 반영된 일 · dev 반영" "#6 " -- env STUB_ME=dev2 $I list
    check "C 「#1 보여줘」 — 조회 범위 밖 (종료 3)" 3 "조회 범위 밖" "본문-1" -- env STUB_ME=dev3 $I show 1
    check "C 「전체 이슈」 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 조회할 수 있음" "" -- env STUB_ME=dev3 $I list all
    check "C 「미지정 이슈」 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 조회할 수 있음" "" -- env STUB_ME=dev3 $I list unassigned
    check "요청자 판별 실패 — 멈춤 (종료 2)" 2 "요청자를 판별하지 못했습니다" "" -- env STUB_ME= $I list
    # ---- 담당자 변경 ----
    check "C 가 #3 담당자 변경 — 거부 (종료 3)" 3 "담당자 · 생성자 · 릴리스 담당만 변경할 수 있음" "" -- env STUB_ME=dev3 $I assign 3 dev3 --yes
    check "B 가 #3 담당자 → C — 확인 전에는 바꾸지 않음 (종료 4)" 4 "[확인 필요] #3 담당자 변경: @dev2 → @dev3" "" -- env STUB_ME=dev2 $I assign 3 dev3
    [ ! -s "$stub/log" ] && ok "확인 전 — 변경 · 댓글 없음" || bad "확인 전에 바뀜" "$(cat "$stub/log")"
    check "B 가 #3 담당자 → C (--yes) — 변경 · 댓글" 0 "#3 담당자 변경: @dev2 → @dev3" "요청:" -- env STUB_ME=dev2 $I assign 3 dev3 --yes
    grep -qF 'PATCH 3 {"assignees":["dev3"]}' "$stub/log" && grep -qF "COMMENT 3 담당자 변경: @dev2 → @dev3" "$stub/log" && ok "변경 요청 · 댓글 내용이 맞음(요청자 이름 없음)" || bad "변경 기록 이상" "$(cat "$stub/log" 2>/dev/null)"
    check "A 가 멤버 아닌 사람으로 — 거부 · 후보 제시 (종료 1)" 1 "멤버(담당 가능자)가 아닙니다" "" -- env STUB_ME=dev1 $I assign 3 outsider --yes
    : > "$stub/log"
    # ---- can-work (담당자만 작업) ----
    check "담당자 B 는 작업 가능 (#1)" 0 "작업 가능" "" -- env STUB_ME=dev2 $I can-work 1
    check "C(관계없음)는 멈춤 · 담당자 변경 안내 (종료 3)" 3 "#1 담당자는 @dev2 — 담당자 · 생성자 · 릴리스 담당이" "" -- env STUB_ME=dev3 $I can-work 1
    check "생성자 A 는 「담당자를 바꾸고 진행할까요?」 (종료 4)" 4 "담당자를 @dev1 로 바꾸고 진행할까요?" "" -- env STUB_ME=dev1 $I can-work 1
    # ---- 배포 마일스톤 ----
    check "C 가 마일스톤 만들기 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 할 수 있음" "" -- env STUB_ME=dev3 $I milestone create 12/29
    : > "$stub/log"
    check "R 이 12/29 배포 만들어 (--yes)" 0 "만듦: 배포-20261229 (배포일 2026-12-29)" "" -- $R $I milestone create 12/29 --yes
    grep -qF "MILESTONE-CREATE 배포-20261229" "$stub/log" && ok "마일스톤 생성 호출" || bad "생성 호출 이상" "$(cat "$stub/log")"
    check "B 가 #3 을 12/22 배포에 — 미리보기" 4 "#3 개발 반영된 일: 없음 → 배포-20261222" "" -- env STUB_ME=dev2 $I milestone add 12/22 3
    : > "$stub/log"
    check "확인 뒤 (--yes) — #3 만 묶고 댓글" 0 "#3 마일스톤 변경: 없음 → 배포-20261222" "" -- env STUB_ME=dev2 $I milestone add 12/22 3 6 --yes
    grep -qF 'PATCH 3 {"milestone":3}' "$stub/log" && grep -qF "COMMENT 3 마일스톤 변경: 없음 → 배포-20261222" "$stub/log" && ! grep -q "PATCH 6" "$stub/log" && ok "묶기 호출 · 댓글 · 제외 이슈는 안 건드림" || bad "묶기 기록 이상" "$(cat "$stub/log")"
    check "C 가 #1 을 다른 마일스톤으로 — 거부" 3 "처리할 이슈가 없음" "" -- env STUB_ME=dev3 $I milestone add 12/22 1 --yes
    check "B 「#3 배포에서 빼」 (--yes)" 0 "#3 마일스톤 변경: 배포-20261222 → 없음" "" -- env STUB_ME=dev2 $I milestone remove 3 --yes
    # ---- 배포 완료 처리 ----
    check "C 가 완료 처리 — 릴리스 담당만 (종료 3)" 3 "릴리스 담당만 할 수 있음" "" -- env STUB_ME=dev3 $I milestone close 배포-20261215 --tag PROD-20261215-01
    check "태그 없이 — 후보를 보여 주고 멈춤 (종료 4)" 4 "후보: PROD-20261208-01" "" -- $R $I milestone close 배포-20261208
    : > "$stub/log"
    check "12/15 완료 처리 — 태그에 없는 #2 가 있어 아무것도 안 닫음 (종료 4)" 4 "#2 검수 중인 일" "" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    grep -qE "PATCH|COMMENT 2" "$stub/log" && bad "중단인데 변경이 일어남" "$(cat "$stub/log")" || ok "중단 — 변경 · 댓글 없음 (옮기기 전에는 아무것도 닫히지 않음)"
    : > "$stub/log"
    check "12/08 완료 처리 (--yes)" 0 "배포 완료 처리: 배포-20261208 · PROD-20261208-01 · 이슈 2건 처리 · 마일스톤 닫음" "" -- $R $I milestone close 배포-20261208 --tag PROD-20261208-01 --yes
    grep -qF "COMMENT 9 운영 반영 완료 · 배포-20261208 · PROD-20261208-01" "$stub/log" && grep -qF 'PATCH 9 {"state":"closed","state_reason":"completed"}' "$stub/log" && grep -qF "COMMENT 10 운영 반영 완료" "$stub/log" && ! grep -q "PATCH 10 " "$stub/log" && grep -qF "PATCH-MS 1 " "$stub/log" && ok "코멘트 · 닫기 · 마일스톤 닫기 (이미 닫힌 #10 은 다시 닫지 않음)" || bad "완료 처리 기록 이상" "$(cat "$stub/log")"
    grep -qF "EPICDONE done 9 --on 2026-12-08 --yes" "$stub/log" && grep -qF "EPICDONE done 10 --on 2026-12-08 --yes" "$stub/log" && ok "milestone close — (#726) 닫은 이슈마다 epic.sh done · 「운영 반영」 칸 = 배포일" || bad "epic.sh done 호출이 다름" "$(cat "$stub/log")"
    # ---- 완료 처리 뒤 정리 (#243) ----
    CL="$OUT"
    grep -qF "#9 정리: 작업 폴더" <<< "$CL" && [ ! -d "$AX/9" ] && ! git rev-parse --verify --quiet refs/heads/issue/9-prod >/dev/null && ! grep -q 'ax-wt/9$' <<< "$(git worktree list)" \
      && ok "정리 성공 — #9 작업 폴더 · 로컬 브랜치 · worktree 등록 지움" || bad "#9 정리 이상" "$CL"
    grep -qx "DELETE-REF issue/9-prod" "$stub/log" && ! grep -q "DELETE-REF issue/10-\|DELETE-REF issue/8-" "$stub/log" && ok "정리 성공 — #9 원격 브랜치만 지움" || bad "원격 브랜치 삭제 이상" "$(cat "$stub/log")"
    [ ! -e "$AX/handoff-9.md" ] && [ ! -e "$AX/first-9.txt" ] && [ ! -e "$AX/prompt-9.txt" ] && [ ! -e "$AX/launch-9.sh" ] && [ -e "$AX/handoff-99.md" ] \
      && ok "작업지시서 · 첫 지시 파일 삭제 — #9 의 4개만 (handoff-99.md 는 그대로)" || bad "작업지시서 파일 삭제 이상" "$(ls "$AX")"
    [ ! -e "$AX/handoff-9-t1.md" ] && [ ! -e "$AX/handoff-9-t2.md" ] && [ ! -e "$AX/thread-9" ] && grep -qF "thread-9/" <<< "$CL" \
      && ok "스레드 파일 삭제 — #9 의 handoff-9-t1 · t2 · thread-9/ (안의 파일 포함)" || bad "스레드 파일 삭제 이상" "$(ls "$AX")"
    [ -e "$AX/handoff-99-t1.md" ] && [ -e "$AX/handoff-90-t1.md" ] && [ -d "$AX/thread-99" ] && [ -d "$AX/thread-90" ] \
      && ok "스레드 파일 — 다른 번호(#99 · 앞자리가 같은 #90)는 그대로" || bad "다른 번호 스레드 파일이 지워짐" "$(ls "$AX")"
    [ ! -e "$AX/out-9" ] && grep -qF "out-9/" <<< "$CL" && [ -d "$AX/out-99" ] && [ -d "$AX/out-90" ] && [ -d "$AX/out-10" ] \
      && ok "결과물 폴더 삭제 — #9 의 out-9/ 만 (다른 번호 · 건너뛴 #10 것은 그대로)" || bad "결과물 폴더 삭제 이상" "$(ls "$AX")"
    grep -qF "#10 정리 건너뜀 — 작업 폴더에 미커밋 변경이 있음. 이 폴더는 직접 지우세요:" <<< "$CL" && grep -qF "ax-wt/10" <<< "$CL" \
      && [ -f "$AX/10/wip.txt" ] && git rev-parse --verify --quiet refs/heads/issue/10-auto >/dev/null && [ -e "$AX/handoff-10.md" ] \
      && ok "미커밋 — #10 은 건너뛰고 경로 보고 · 폴더 · 브랜치 · 작업지시서 그대로" || bad "#10 미커밋 건너뜀 이상" "$CL"
    grep -qF "#8 정리 건너뜀 — issue/8-done 에 prod 에 머지되지 않은 커밋이 있음" <<< "$CL" && git rev-parse --verify --quiet refs/heads/issue/8-done >/dev/null \
      && ok "prod 미머지 — #8 은 정리하지 않음" || bad "#8 미머지 판단 이상" "$CL"
    grep -qF "정리 건너뜀 2건 — 완료 처리는 끝남" <<< "$CL" && ok "건너뜀 요약 · 종료 0 (완료 처리는 막지 않음)" || bad "건너뜀 요약 없음" "$CL"
    check "다시 실행 — 완료 코멘트가 있는 이슈는 건너뜀" 0 "이슈 0건 처리" "" -- $R $I milestone close 배포-20261208 --tag PROD-20261208-01 --yes
    [ "$(grep -c '^COMMENT' "$stub/log")" = 2 ] && ok "두 번째 실행 — 코멘트가 더 늘지 않음" || bad "중복 코멘트" "$(cat "$stub/log")"
    : > "$stub/log"
    check "#2 를 다음 배포로 (--yes)" 0 "#2 마일스톤 변경: 배포-20261215 → 배포-20261222" "" -- $R $I milestone move 2 --yes
    check "옮긴 뒤 12/15 완료 처리 — 이제 통과(미리보기)" 4 "처리할 이슈 1건" "" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01
    grep -qF "닫은 뒤 이슈마다 정리" <<< "$OUT" && [ -d "$AX/1" ] && ok "미리보기 — 정리 예정 안내 · 아무것도 지우지 않음" || bad "미리보기 정리 안내 이상" "$OUT"
    # 잠긴 작업 폴더(열린 창 흉내) — 그 이슈만 건너뛰고 완료 처리 · 마일스톤 닫기는 진행
    git worktree lock "$AX/1" || exit 1
    check "12/15 완료 처리 (--yes) — (회귀 #243) 잠긴 #1 폴더는 건너뜀 · 완료 처리는 끝남" 0 "#1 정리 건너뜀 — 작업 폴더를 지우지 못함(잠김 · 열린 창). 그 폴더를 연 창(이슈 세션 · 셸)을 닫고 같은 명령을 다시 실행하세요 — 그래도 안 되면 이 폴더는 직접 지우세요:" "" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    grep -qF "배포 완료 처리: 배포-20261215" <<< "$OUT" && grep -qF "PATCH-MS 2 " "$stub/log" && [ -d "$AX/1" ] && git rev-parse --verify --quiet refs/heads/issue/1-run >/dev/null \
      && ! grep -q "DELETE-REF issue/1-" "$stub/log" && [ -e "$AX/handoff-1.md" ] && ok "잠김 — 이슈 · 마일스톤은 닫힘 · #1 폴더 · 브랜치 · 원격 · 작업지시서 그대로" || bad "잠김 처리 이상" "$OUT"
    # ---- cleanup (#398) — 건너뛴 이슈 기록 · 한 번에 다시 정리 ----
    PF="$work/.git/cleanup-pending"
    grep -qx 1 "$PF" && ! grep -qx 9 "$PF" && ok "건너뛴 이슈만 기록" || bad "정리 기록 이상" "$(cat "$PF" 2>/dev/null)"
    check "cleanup — --yes 없으면 미리보기만 (종료 4)" 4 "[다시 정리 미리보기]" "" -- $R $I cleanup
    check "cleanup — (#816 고침) 담당 · 생성자가 아닌 개발자는 남의 이슈를 정리하지 않음" 0 "내가 담당 · 생성한 이슈가 아님" "정리: 작업 폴더" -- env STUB_ME=dev3 $I cleanup --yes
    check "cleanup --yes — 잠긴 #1 은 다시 건너뜀" 0 "#1 정리 건너뜀 — 작업 폴더를 지우지 못함" "" -- $R $I cleanup --yes
    [ -d "$AX/1" ] && grep -qx 1 "$PF" && grep -qx 8 "$PF" && git rev-parse --verify --quiet refs/heads/issue/8-done >/dev/null && ok "cleanup — 잠긴 #1 · 미머지 #8 은 남고 기록 유지" || bad "cleanup 건너뜀 이상" "$OUT"
    git worktree unlock "$AX/1" || exit 1
    cp "$stub/issues.tsv" "$stub/issues.bak"; awk -F'\t' -v OFS='\t' '$1 == 1 { $2 = "open" } { print }' "$stub/issues.bak" > "$stub/issues.tsv"
    check "cleanup --yes — 다시 열린 이슈는 정리하지 않음" 0 "#1 정리 건너뜀 — 이슈가 닫혀 있지 않음" "" -- $R $I cleanup --yes
    [ -d "$AX/1" ] && ok "다시 열린 #1 폴더 그대로" || bad "다시 열린 이슈를 지움" "$OUT"
    cp "$stub/issues.bak" "$stub/issues.tsv"
    check "cleanup --yes — 잠금 푼 #1 정리 · (#1291) 끝에 헛도는 프로그램 한 줄" 0 "#1 정리: 작업 폴더" "" -- env BUSY_PROCS_FILE="$W/issues/busy.tsv" $R $I cleanup --yes
    grep -qF "번호 111 · 시작 12-19 10:00" <<< "$OUT" && ok "cleanup — (#1291) 정리 명령 끝에 헛도는 프로그램이 보임" || bad "cleanup 끝에 헛도는 프로그램 줄 없음" "$OUT"
    [ ! -d "$AX/1" ] && ! git rev-parse --verify --quiet refs/heads/issue/1-run >/dev/null && grep -qx "DELETE-REF issue/1-run" "$stub/log" && [ ! -e "$AX/handoff-1.md" ] && [ ! -e "$AX/first-1.txt" ] \
      && ok "cleanup — #1 작업 폴더 · 브랜치 · 원격 · 작업지시서 지움" || bad "cleanup 정리 이상" "$OUT"
    ! grep -qF "out-1/" <<< "$OUT" && [ ! -e "$AX/out-1" ] && ok "결과물 폴더가 없는 번호(#1)를 실제로 정리 — 출력에 out-1/ 없음 · 만들지도 않음" || bad "없는 결과물 폴더가 출력됨" "$OUT"
    ! grep -qx 1 "$PF" && grep -qx 8 "$PF" && ok "정리된 번호만 기록에서 빠짐" || bad "cleanup 기록 이상" "$(cat "$PF" 2>/dev/null)"
    check "원격 브랜치를 읽지 못하면 — 정리하지 않고 건너뜀 (종료 0)" 0 "원격 브랜치를 읽지 못함" "" -- env STUB_REFS_FAIL=1 $R $I milestone close 배포-20261208 --tag PROD-20261208-01 --yes
    [ -d "$AX/10" ] && ok "원격 조회 실패 — 아무것도 지우지 않음" || bad "조회 실패인데 지움"
    # ---- 범위 변경 한 번에 (#381) ----
    printf '## 목적\n가\n\n## 범위\n- 옛 범위\n' > "$stub/body-2.md"
    printf '## 목적\n가\n\n## 범위\n- 새 범위\n\n## 하지 않는 것\n- 다\n' > "$W/issues/new.md"
    : > "$stub/log"
    check "scope — 미리보기(종료 4) · 바뀐 절" 4 "바뀐 절: 범위 (수정) · 하지 않는 것 (추가)" "" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/new.md" --reason "범위 정정"
    [ ! -s "$stub/log" ] && ok "scope 미리보기 — GitHub 을 바꾸지 않음" || bad "scope 미리보기인데 기록" "$(cat "$stub/log")"
    check "scope — 조회 범위 밖 계정은 거부" 3 "담당자 · 생성자 · 릴리스 담당만" "" -- env STUB_ME=dev3 $I scope 2 --body-file "$W/issues/new.md" --yes
    check "scope --yes — 본문 수정 · 댓글 · 보낼 메시지" 0 "이슈 세션에 보낼 메시지 (#2" "미리보기" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/new.md" --reason "범위 정정" --yes
    cmp -s "$W/issues/new.md" "$stub/body-2.md" && grep -q '^COMMENT 2 .* 범위 변경' "$stub/log" && grep -qF -- "- 사유: 범위 정정" "$stub/log" && grep -qF -- "- 옛 범위" "$stub/log" && ok "본문 교체 · 「범위 변경」 댓글(사유 · 이전 내용)" || bad "본문 · 댓글 이상" "$(cat "$stub/log")"
    check "scope — 같은 본문이면 변경 없음" 0 "변경 없음" "" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/new.md" --yes
    # (#726) 이전 내용은 접힌 칸으로 · --full 은 절 비교 · 40줄 자르기 없이 전문 · 울타리는 본문 안의 ~~~~ 보다 길게
    grep -qF "<summary>이전 내용</summary>" "$stub/log" && grep -qF "</details>" "$stub/log" && ok "scope — (#726) 이전 내용이 접힌 칸(details)으로 남음" || bad "접힌 칸이 아님" "$(cat "$stub/log")"
    { echo "## 목적"; echo "~~~~"; echo "코드 칸"; echo "~~~~"; echo "## 범위"; for i in $(seq 1 50); do echo "- 범위 줄 $i"; done; } > "$stub/body-2.md"
    printf '## 목적\n전부 새로\n' > "$W/issues/full.md"; : > "$stub/log"
    check "scope --full — 미리보기(종료 4) · 절 비교 없이 본문 전체" 4 "바뀐 절: 본문 전체(--full)" "" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/full.md" --reason "에픽으로 바꿈" --full
    check "scope --full --yes — 본문 교체 · 댓글" 0 "#2 본문 수정" "" -- env STUB_ME=dev1 $I scope 2 --body-file "$W/issues/full.md" --reason "에픽으로 바꿈" --full --yes
    grep -qF "<summary>이전 내용 (본문 전문)</summary>" "$stub/log" && grep -qF -- "- 범위 줄 50" "$stub/log" && ! grep -qF "(…이하 생략)" "$stub/log" && grep -q '^~~~~~$' "$stub/log" && ok "scope --full — (#726) 전문 · 50줄 모두 · 본문의 ~~~~ 보다 긴 울타리" || bad "--full 댓글이 다름" "$(cat "$stub/log")"
    check "--full 은 scope 에만" 1 "--full 은 scope 에만" "" -- env STUB_ME=dev1 $I list --full
    : > "$stub/log"
    : > "$stub/log"
    # ---- 페이지 처리 (per_page 를 작게) ----
    : > "$stub/pages"
    check "per_page=2 — (회귀 #204) 이슈가 여러 페이지여도 모두 읽음 (전체 이슈)" 0 "[전체 이슈]" "" -- env ISSUES_PER_PAGE=2 STUB_PERM=maintain STUB_ME=rel $I list all --done
    [ "$(grep -c '^#' <<< "$OUT")" = 9 ] && ok "per_page=2 — 9건 모두 나옴" || bad "페이지 처리로 건수가 틀림" "$OUT"
    # ---- 겹침 ----
    # ---- 「시험」 라벨 (#398) ----
    awk -F'\t' -v OFS='\t' '$1 == 6 { $5 = "기능,시험" } { print }' "$stub/issues.tsv" > "$stub/.t" && mv "$stub/.t" "$stub/issues.tsv"
    check "list — 「시험」 라벨 이슈는 기본에서 뺌" 0 "[전체 이슈]" "#6 " -- $R $I list all
    check "list --with-test — 포함" 0 "#6 남의 일" "" -- $R $I list all --with-test
    check "overlap — #20 과 같은 파일(docs/a.md)을 고친 #21" 0 "#21 (origin/issue/21-b" "" -- env STUB_ME=dev1 $I overlap 20
    # 이어 쌓은 이슈(#1141) — #20 위에 쌓은 #25 는 파일 목록에 #20 의 파일이 들어 있음을 알림 (시험 뒤 지움)
    git checkout -q -b tmp25 origin/issue/20-a && echo "// s" >> docs/a.md && git commit -qam "#25 s" && git update-ref refs/remotes/origin/issue/25-s HEAD; git checkout -q prod; git branch -qD tmp25
    check "overlap — (#1141) 앞 이슈 위에 쌓은 이슈는 「앞 이슈 파일 포함」 표시" 0 "(이어 쌓은 이슈 — 앞 이슈 파일 포함)" "" -- env STUB_ME=dev1 $I overlap 20
    check "overlap — (#1141) 쌓지 않은 #21 에는 그 표시가 없음" 0 "#21 (origin/issue/21-b" "#21 (origin/issue/21-b · 작업 중) — 겹치는 파일 1개: docs/a.md (이어" -- env STUB_ME=dev1 $I overlap 20
    git update-ref -d refs/remotes/origin/issue/25-s
    mkdir -p "$W/issues/nogh"; printf '#!/bin/sh\nexit 1\n' > "$W/issues/nogh/gh"; chmod +x "$W/issues/nogh/gh"
    check "overlap — (정상 #431) start.sh 가 부르면(START_OVERLAP=1) gh 없이 같은 결과" 0 "#21 (origin/issue/21-b" "" -- env START_OVERLAP=1 PATH="$W/issues/nogh:$PATH" $I overlap 20
    check "overlap — (예외 #431) 직접 실행은 로그인 확인 그대로" 2 "gh auth login" "" -- env PATH="$W/issues/nogh:$PATH" $I overlap 20
    # ---- 본문 「영향 범위」 (#474) — #22 · #23 은 막 착수(커밋 없음) ----
    git update-ref refs/remotes/origin/issue/22-c origin/prod; git update-ref refs/remotes/origin/issue/23-d origin/prod
    printf '22\t## 영향 범위\037AI — docs/new.md\n23\t## 배경\037docs/a.md\037## 영향 범위\037docs/new.md\n' > "$stub/open.tsv"
    : > "$stub/openq"
    check "overlap — (회귀 #474) 동시에 착수한 두 이슈의 같은 파일이 본문으로 겹침 · 막지 않음(종료 0)" 0 "#23 (origin/issue/23-d · 작업 중) — 겹치는 파일 1개: docs/new.md" "" -- env STUB_ME=dev1 $I overlap 22
    grep -qF "머지 순서 권장 (안내 · 막지 않음): #22 → #23" <<< "$OUT" && ok "머지 순서 — 같은 단계면 번호 작은 쪽 먼저" || bad "머지 순서 안내 이상" "$OUT"
    ! grep -qF "#20" <<< "$OUT" && ok "「영향 범위」 밖(배경)에 적은 파일은 비교하지 않음" || bad "배경의 파일이 비교됨" "$OUT"
    # 같은 파일을 적은 열린 이슈 셋 이상 (#1284) — #24 는 브랜치도 없는(등록만 한) 이슈
    printf '22\t## 영향 범위\037docs/new.md\n23\t## 영향 범위\037docs/new.md\n24\t## 영향 범위\037docs/new.md · docs/b.md\n' > "$stub/open.tsv"; : > "$stub/openq"
    check "overlap — (정상 #1284) 열린 이슈 셋이 같은 파일을 영향 범위에 적으면 파일 · 번호 한 줄 · 멈추지 않음(종료 0)" 0 "같은 파일을 적은 열린 이슈 셋 이상: docs/new.md — #22 #23 #24" "docs/b.md —" -- env STUB_ME=dev1 $I overlap 22
    printf '22\t## 영향 범위\037docs/new.md\n23\t## 영향 범위\037docs/new.md\n24\t## 영향 범위\037docs/b.md\n' > "$stub/open.tsv"; : > "$stub/openq"
    check "overlap — (경계 #1284) 같은 파일을 적은 이슈가 둘뿐이면 알리지 않음" 0 "#23 (origin/issue/23-d" "셋 이상" -- env STUB_ME=dev1 $I overlap 22
    printf '23\t## 영향 범위\037docs/a.md\n' > "$stub/open.tsv"
    check "overlap — 커밋한 쪽과 본문만 있는 쪽" 0 "머지 순서 권장 (안내 · 막지 않음): #20 → #21 → #23" "" -- env STUB_ME=dev1 $I overlap 20
    : > "$stub/openq"
    check "overlap — OVERLAP_LIST_ONLY 는 목록만 파일로" 0 "" "겹치는" -- env START_OVERLAP=1 OVERLAP_LIST_ONLY=1 OVERLAP_ISSUES="$W/issues/list.tsv" $I overlap 0
    check "overlap — 받은 목록 파일이 있으면 다시 조회하지 않음" 0 "#23 (origin/issue/23-d" "" -- env START_OVERLAP=1 OVERLAP_ISSUES="$W/issues/list.tsv" $I overlap 20
    [ "$(wc -l < "$stub/openq")" = 1 ] && ok "열린 이슈 목록 조회는 1번" || bad "목록 조회 횟수 이상" "$(cat "$stub/openq")"
    check "overlap — (예외) 목록 조회 실패 — 경고 후 커밋한 파일만 비교" 0 "#21 (origin/issue/21-b" "#23" -- env STUB_OPEN_FAIL=1 STUB_ME=dev1 $I overlap 20
    grep -qF "열린 이슈 본문을 읽지 못함" <<< "$OUT" && ok "목록 조회 실패 경고" || bad "경고 없음" "$OUT"
    rm -f "$stub/open.tsv"; git update-ref -d refs/remotes/origin/issue/22-c; git update-ref -d refs/remotes/origin/issue/23-d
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
  now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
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
    mkfake_epic "$stub"
    check "tool-done — 릴리스 담당이 아니면 거부(종료 3)" 3 "릴리스 담당만" "" -- env STUB_PERM=write STUB_ME=dev1 $I tool-done 90 --yes
    check "tool-done — 앱 파일이 들어간 이슈는 거부 · 이유" 1 "AI 도구 변경이 아님" "" -- $R $I tool-done 91 --yes
    check "tool-done — 배포 마일스톤에 든 이슈는 거부" 1 "배포 마일스톤(배포-20261215)에 들어 있음" "" -- $R $I tool-done 92 --yes
    check "tool-done — --yes 없으면 미리보기만(종료 4) · 코멘트 문구 · 릴리스 없음" 4 "코멘트 「운영 반영 완료 · AI 도구 변경 · 릴리스 없음 · prod " "" -- $R $I tool-done 90
    [ ! -s "$stub/log" ] && ok "미리보기 — GitHub 을 바꾸지 않음" || bad "미리보기인데 기록이 있음" "$(cat "$stub/log")"
    check "tool-done --yes — 코멘트 · 닫기 · 정리" 0 "#90 완료 처리 (AI 도구 변경 · 릴리스 없음 · prod " "" -- $R $I tool-done 90 --yes
    grep -q '^COMMENT 90 운영 반영 완료 · AI 도구 변경 · 릴리스 없음 · prod ' "$stub/log" && grep -q '^PATCH 90 .*"state":"closed".*completed' "$stub/log" && ok "완료 코멘트 · 닫기(completed)" || bad "코멘트 · 닫기 기록이 다름" "$(cat "$stub/log")"
    grep -qF "EPICDONE done 90 --on $today --yes" "$stub/log" && ok "tool-done --yes — (#726) 완료 처리 뒤 epic.sh done(운영 반영 칸 = 오늘)" || bad "epic.sh done 호출이 없음" "$(cat "$stub/log")"
    check "tool-done — (#726) 에픽 고치기가 실패해도 완료 처리는 계속 · 끝에 알림(종료 0 · 재실행은 --on 없이 불러 옮기기만 재시도 · #913)" 0 "에픽 줄 옮기기 실패 1건(#90)" "" -- env STUB_EPIC_RC=1 $R $I tool-done 90 --yes
    grep -qx "EPICDONE done 90 --yes" "$stub/log" && ok "tool-done 재실행 — (#913) epic.sh done 이 --on 없이 불림(날짜는 그대로 · 옮기기만 재시도)" || bad "재실행의 epic.sh done 호출이 다름" "$(cat "$stub/log")"
    grep -qF "bash scripts/epic.sh done 90 --yes" <<< "$OUT" && ok "tool-done — (#726) 실패하면 다시 할 명령을 알림(재실행이면 --on 없이)" || bad "다시 할 명령 없음" "$OUT"
    ! grep -q 'MILESTONE\|PATCH-MS' "$stub/log" && ok "마일스톤은 건드리지 않음" || bad "마일스톤을 건드림"
    [ ! -d "$AX/90" ] && ! git rev-parse --verify --quiet refs/heads/issue/90-doc >/dev/null && [ ! -e "$AX/handoff-90.md" ] && grep -qx "DELETE-REF issue/90-doc" "$stub/log" && ok "작업 폴더 · 브랜치 · 원격 · 작업지시서 정리" || bad "정리가 안 됨" "$OUT"
    : > "$stub/log"
    check "다시 실행 — 이미 완료 코멘트가 있으면 코멘트 없이 정리만" 0 "이미 완료 코멘트가 있음" "" -- $R $I tool-done 90 --yes
    ! grep -q '^COMMENT' "$stub/log" && ok "두 번째 실행 — 코멘트를 다시 남기지 않음" || bad "코멘트를 또 남김" "$(cat "$stub/log")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/td/pass"
  ) || { bad "tool-done 시험"; return; }
  PASS="$(cat "$W/td/pass")"
}

# 완료 처리 재실행 · 완료 표시 · 되돌린 이슈 정리 (#620) — 실제 git · 가짜 gh
t_rerun() {
  echo "[issues] 재실행 때 닫기 · 도구 변경 완료 표시 · 되돌린 이슈 정리 (#620)"
  mkrepo rr || { bad "#620 시험 레포 준비 실패"; return; }
  local work="$W/rr/work" stub="$W/rr/stub" now today AX="$W/rr/ax-wt" PF
  mkissues_stub "$stub"
  sed -i 's/case "\$body" in "운영 반영 완료 · 배포-"\*) echo Y/case "$body" in "운영 반영 완료 · 배포-"*|"운영 반영 완료 · AI 도구 변경"*) echo Y/' "$stub/gh"
  now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
  row() { printf '%s\t%s\t%s\t%s\t\t\t%s\t%s\t\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$5" "$6" "$7" "$8"; }
  { row 90 open dev1 dev2 "$now" "$today" "" "코멘트만 남은 도구 문서"; row 91 closed dev1 dev2 "$now" "$today" "" "닫힌 도구 문서"
    row 92 closed dev1 dev2 "$now" "$today" "" "되돌린 일"; row 93 closed dev1 dev2 "$now" "$today" "" "머지 안 된 일"; row 94 open dev1 dev2 "$now" "$today" "" "다시 열린 되돌린 일"
    row 95 open dev1 dev2 "$now" "$today" 배포-20261215 "코멘트만 남은 배포 이슈"; } > "$stub/issues.tsv"
  printf '1\t배포-20261215\topen\t2026-12-15\n' > "$stub/ms.tsv"
  echo Y > "$stub/comments-90"; echo Y > "$stub/comments-91"; echo Y > "$stub/comments-95"
  (
    cd "$work" || exit 1
    git checkout -q prod
    echo d90 >> docs/a.md; git commit -qam "#90 도구 문서"; echo d91 >> docs/a.md; git commit -qam "#91 닫힌 도구 문서"
    echo d95 >> docs/a.md; git commit -qam "#95 배포 이슈"; git tag -a PROD-20261215-01 -m p
    git push -q origin prod PROD-20261215-01 2>/dev/null || exit 1
    # #92 되돌림 — 커밋 + 되돌림 커밋(순 변경 0) · #93 순 변경 있는 미머지 · #94 되돌림이지만 이슈가 다시 열림
    for n in 92 93 94; do
      git checkout -q -b "issue/$n-x" prod && echo "x$n" > "docs/r$n.md" && git add . && git commit -qm "#$n 추가"
      if [ "$n" != 93 ]; then git rm -q "docs/r$n.md" && git commit -qm "#$n 되돌림: 추가"; fi
      git checkout -q prod
    done
    git worktree add -q "$AX/92" issue/92-x && git worktree add -q "$AX/93" issue/93-x || exit 1
    echo x > "$AX/handoff-92.md"
    for b in issue/92-x issue/93-x issue/94-x; do printf '%s\t%s\n' "$b" "$(git rev-parse "$b")"; done > "$stub/refs.tsv"
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"; R="env STUB_PERM=maintain STUB_ME=rel"
    git rev-parse --verify --quiet origin/prod >/dev/null || git update-ref refs/remotes/origin/prod prod
    # ---- 1. 코멘트는 있는데 열려 있는 이슈 — 닫기만 다시 ----
    git worktree add -q -b issue/90-x "$AX/90" prod 2>/dev/null; printf 'issue/90-x\t%s\n' "$(git rev-parse prod)" >> "$stub/refs.tsv"
    : > "$stub/log"
    check "tool-done 재실행 — 코멘트는 있고 열려 있으면 닫기만 다시" 0 "닫기만 다시 실행" "" -- $R $I tool-done 90 --yes
    grep -q '^PATCH 90 .*"state":"closed".*completed' "$stub/log" && ! grep -q '^COMMENT' "$stub/log" && ok "tool-done 재실행 — 닫기만 하고 코멘트는 다시 남기지 않음" || bad "tool-done 재실행 기록이 다름" "$(cat "$stub/log")"
    : > "$stub/log"
    check "milestone close 재실행 — 코멘트만 있고 열린 이슈는 닫기만 다시" 0 "#95 완료 처리" "" -- $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    grep -q '^PATCH 95 .*"state":"closed"' "$stub/log" && ! grep -q '^COMMENT 95' "$stub/log" && ok "milestone close 재실행 — #95 닫기만 · 코멘트 없음" || bad "milestone close 재실행 기록이 다름" "$(cat "$stub/log")"
    # ---- 2. 도구 변경으로 닫은 이슈의 완료 표시 ----
    check "list --done — 마일스톤 없이 닫은 도구 변경은 「완료(릴리스 없음)」" 0 "완료(릴리스 없음)" "" -- $R $I list all --done
    grep -q '완료(릴리스 없음)' <<< "$(grep -E '#91 ' <<< "$OUT")" && grep -q '닫힘' <<< "$(grep -E '#92 ' <<< "$OUT")" && ok "list --done — #91 완료 · 완료 코멘트 없는 #92 는 닫힘" || bad "완료 표시 이상" "$OUT"
    # ---- 3. 되돌린 이슈 정리 ----
    PF="$(git rev-parse --path-format=absolute --git-common-dir)/cleanup-pending"; rm -f "$PF"
    check "cleanup <번호> — 기록 없이 번호만 줘도 순 변경 0 인 되돌린 #92 는 정리" 0 "#92 정리: 작업 폴더" "" -- $R $I cleanup 92 93 94 --yes
    [ ! -d "$AX/92" ] && ! git rev-parse --verify --quiet refs/heads/issue/92-x >/dev/null && grep -qx "DELETE-REF issue/92-x" "$stub/log" && ok "되돌린 #92 — 작업 폴더 · 로컬 · 원격 브랜치 지움" || bad "#92 정리 이상" "$OUT"
    grep -qF "#93 정리 건너뜀 — issue/93-x 에 prod 에 머지되지 않은 커밋이 있음" <<< "$OUT" && [ -d "$AX/93" ] && ok "순 변경 있는 미머지 #93 은 계속 건너뜀" || bad "#93 판단 이상" "$OUT"
    grep -qF "#94 정리 건너뜀 — 이슈가 닫혀 있지 않음" <<< "$OUT" && git rev-parse --verify --quiet refs/heads/issue/94-x >/dev/null && ok "다시 열린 #94 는 되돌린 이슈여도 정리하지 않음" || bad "#94 판단 이상" "$OUT"
    # ---- 4. 개발자 PC 정리 · 상황판 (#816) ----
    git worktree add -q "$AX/94" issue/94-x 2>/dev/null
    for n in 97 98; do
      git checkout -q -b "issue/$n-x" prod && echo "m$n" > "docs/m$n.md" && git add . && git commit -qm "#$n 추가" && git checkout -q prod && git merge -q --no-ff -m "Merge #$n" "issue/$n-x" || exit 1
      git worktree add -q "$AX/$n" "issue/$n-x" || exit 1
      printf 'issue/%s-x\t%s\n' "$n" "$(git rev-parse "issue/$n-x")" >> "$stub/refs.tsv"; echo y > "$AX/handoff-$n.md"
    done
    git update-ref refs/remotes/origin/prod prod
    row 97 closed dev1 dev2 "$now" "$today" "" "완료 처리된 일" >> "$stub/issues.tsv"; row 98 open dev1 dev2 "$now" "$today" "" "머지돼 열려 있는 일" >> "$stub/issues.tsv"
    check "status — (#816) 담당 개발자는 머지돼 이어서 할 이슈를 봄 · 닫힌 #97 은 cleanup 안내 · 열린 #98 은 마무리 지시 안내" 0 "[내 이슈 중 머지돼 내가 이어서 할 것" "" -- env STUB_ME=dev2 $I status
    grep -qF "#97 완료 처리된 일 — 닫힘(완료 처리됨) · 세션을 닫은 뒤: bash scripts/issues.sh cleanup 97" <<< "$OUT" && grep -qF "#98 머지돼 열려 있는 일 — prod 머지 · 열림 → 마무리 지시(start.sh next 98 close)" <<< "$OUT" && ok "status — #97 · #98 안내가 보임" || bad "status 안내가 다름" "$OUT"
    ! grep -qE '#9[78] ' <<< "$(grep -F "내 이슈 중 머지돼" -A6 <<< "$(env STUB_ME=dev3 $I status 2>&1)")" && ok "status — 담당 · 생성자가 아닌 개발자 dev3 에게는 안 보임" || bad "dev3 에게 보임" ""
    : > "$stub/log"
    check "cleanup — (#816) 닫힌 이슈 중 내가 담당인 #97 은 개발자도 내 PC 것만 정리" 0 "#97 정리: 작업 폴더" "" -- env STUB_ME=dev2 $I cleanup 97 --yes
    [ ! -d "$AX/97" ] && ! git rev-parse --verify --quiet refs/heads/issue/97-x >/dev/null && [ ! -e "$AX/handoff-97.md" ] && ! grep -q "DELETE-REF" "$stub/log" && grep -q '^issue/97-x' "$stub/refs.tsv" \
      && ok "개발자 정리 — 작업 폴더 · 로컬 브랜치 · 작업지시서 지움 · 원격 브랜치는 그대로(DELETE 호출 없음)" || bad "개발자 정리가 다름" "$(cat "$stub/log")"
    check "cleanup — (#816 예외) 닫히지 않은 #98 은 개발자 정리도 건너뜀" 0 "#98 정리 건너뜀 — 이슈가 닫혀 있지 않음" "" -- env STUB_ME=dev2 $I cleanup 98 --yes
    [ -d "$AX/98" ] && ok "열린 #98 폴더 그대로" || bad "열린 이슈를 지움" "$OUT"
    check "cleanup — (#816 예외) prod 에 머지 안 된 커밋이 있는 #93 은 개발자 정리도 건너뜀" 0 "#93 정리 건너뜀 — issue/93-x 에 prod 에 머지되지 않은 커밋이 있음" "" -- env STUB_ME=dev2 $I cleanup 93 --yes
    [ -d "$AX/93" ] && ok "미머지 #93 폴더 그대로" || bad "미머지 이슈를 지움" "$OUT"
    check "cleanup — (#816 예외) 담당 · 생성자가 아닌 개발자 dev3 는 #98 · #93 을 정리하지 않음" 0 "내가 담당 · 생성한 이슈가 아님" "정리:" -- env STUB_ME=dev3 $I cleanup 93 --yes
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rr/pass"
  ) || { bad "#620 시험"; return; }
  PASS="$(cat "$W/rr/pass")"
}

# 완료 조건 체크 (#668 · 지침 9장) — issues.sh check (가짜 gh)
t_check() {
  echo "[issues] 완료 조건 체크 check (#668) — 고른 조건만 · 근거 댓글 · 잘못된 번호는 바꾸지 않음"
  mkrepo ck || { bad "check 시험 레포 준비 실패"; return; }
  local work="$W/ck/work" stub="$W/ck/stub" now today
  mkissues_stub "$stub"
  now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
  row() { printf '%s\t%s\t%s\t%s\t\t\t%s\t%s\t\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$5" "$6" "$7" "$8"; }
  { row 80 open dev1 dev2 "$now" "$today" "" "체크 시험"; } > "$stub/issues.tsv"
  printf '## 목적\n\n- [ ] 목적 안의 체크박스는 세지 않음\n\n## 완료 조건\n- [ ] 정상 : 가\n- [x] 예외 : 나\n- [ ] 경계 : 다\n- [ ] 정상 : 라\n\n## 확인 방법\n- [ ] 절 밖 체크박스도 세지 않음\n' > "$stub/body-80.md"
  cp "$stub/body-80.md" "$W/ck/body0.md"
  (
    cd "$work" || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"; R="env STUB_PERM=write STUB_ME=dev2"
    check "check — 근거 없으면 거부" 1 "--evidence 는 필수" "" -- $R $I check 80 1
    check "check — (예외) 없는 조건 번호는 바꾸지 않고 알림" 1 "없는 조건 번호: 9" "" -- $R $I check 80 1 9 --evidence "PR" --yes
    check "check — (예외) 이미 체크된 조건은 바꾸지 않고 알림" 1 "이미 체크된 조건: 2" "" -- $R $I check 80 2 --evidence "PR" --yes
    [ ! -s "$stub/log" ] && cmp -s "$W/ck/body0.md" "$stub/body-80.md" && ok "잘못된 번호 — 본문 · 댓글 그대로" || bad "잘못된 번호인데 바뀜" "$(cat "$stub/log")"
    check "check — 미리보기(종료 4) · 바뀌지 않음" 4 "체크 1. 정상 : 가" "" -- $R $I check 80 1 3 --evidence "PR #1" --unchecked "4: 아직 시험 못 함"
    [ ! -s "$stub/log" ] && cmp -s "$W/ck/body0.md" "$stub/body-80.md" && ok "미리보기 — GitHub 을 바꾸지 않음" || bad "미리보기인데 바뀜" "$(cat "$stub/log")"
    check "check --yes — 고른 조건만 체크 · 근거 · 미체크 이유 댓글" 0 "완료 조건 2개 체크" "" -- $R $I check 80 1 3 --evidence "PR #1 · 시험 통과" --unchecked "4: 아직 시험 못 함" --yes
    grep -qxF -- '- [x] 정상 : 가' "$stub/body-80.md" && grep -qxF -- '- [x] 경계 : 다' "$stub/body-80.md" && grep -qxF -- '- [ ] 정상 : 라' "$stub/body-80.md" && grep -qxF -- '- [ ] 목적 안의 체크박스는 세지 않음' "$stub/body-80.md" && grep -qxF -- '- [ ] 절 밖 체크박스도 세지 않음' "$stub/body-80.md" && ok "본문 — 1 · 3 만 체크 · 4 와 절 밖은 그대로" || bad "본문이 다름" "$(cat "$stub/body-80.md")"
    [ "$(grep -c '^COMMENT 80 ' "$stub/log")" = 1 ] && grep -qF "$today 완료 조건 체크" "$stub/log" && grep -qF "근거: PR #1 · 시험 통과" "$stub/log" && grep -qF "아직 시험 못 함" "$stub/log" && ok "댓글 한 건 — 날짜 · 근거 · 미체크 이유" || bad "댓글이 다름" "$(cat "$stub/log")"
    : > "$stub/log"
    check "check all — 남은 것 전부 체크" 0 "완료 조건 1개 체크" "" -- $R $I check 80 all --evidence "후속 PR" --yes
    grep -qxF -- '- [x] 정상 : 라' "$stub/body-80.md" && ok "all — 아직 안 한 4 만 체크" || bad "all 결과" "$(cat "$stub/body-80.md")"
    check "check all — 더 체크할 것이 없으면 알리고 0" 0 "체크할 조건 없음" "" -- $R $I check 80 all --evidence "x" --yes
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/ck/pass"
  ) || { bad "check 시험"; return; }
  PASS="$(cat "$W/ck/pass")"
}

# AI 도구 변경 마무리 한 번에 (#668) — issues.sh finish (실제 git · 가짜 gh)
t_finish() {
  echo "[issues] finish (#668) — 완료 처리 · 정리 · 빈 작업 폴더 지움 · 세션이 폴더를 잡으면 정리만 건너뜀"
  mkrepo fn || { bad "finish 시험 레포 준비 실패"; return; }
  local work="$W/fn/work" stub="$W/fn/stub" now today AX="$W/fn/ax-wt"
  mkissues_stub "$stub"
  sed -i 's/case "\$body" in "운영 반영 완료 · 배포-"\*) echo Y/case "$body" in "운영 반영 완료 · 배포-"*|"운영 반영 완료 · AI 도구 변경"*) echo Y/' "$stub/gh"
  now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
  row() { printf '%s\t%s\t%s\t%s\t\t\t%s\t%s\t\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$5" "$6" "$7" "$8"; }
  { row 90 open dev1 dev2 "$now" "$today" "" "도구 문서"; row 91 open dev1 dev2 "$now" "$today" "" "세션이 잡은 도구 문서"; row 92 open dev1 dev2 "$now" "$today" "" "남은 파일이 있는 도구 문서"; } > "$stub/issues.tsv"
  (
    cd "$work" || exit 1
    git checkout -q prod
    for n in 90 91 92; do echo "d$n" >> docs/a.md; git commit -qam "#$n 도구 문서"; done
    git push -q origin prod 2>/dev/null || exit 1
    git worktree add -q -b issue/90-doc "$AX/90" prod || exit 1
    git worktree add -q -b issue/91-doc "$AX/91" prod || exit 1
    echo x > "$AX/handoff-90.md"
    echo dirty > "$AX/91/dirty.txt"   # 세션이 폴더를 잡고 있는 것과 같은 효과 — 미커밋 변경이 있어 정리를 건너뜀
    mkdir -p "$AX/92"; echo keep > "$AX/92/note.txt"
    printf 'issue/90-doc\t%s\nissue/91-doc\t%s\n' "$(git rev-parse prod)" "$(git rev-parse prod)" > "$stub/refs.tsv"
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"; R="env STUB_PERM=maintain STUB_ME=rel"
    mkfake_epic "$stub"
    check "finish — 릴리스 담당이 아니면 거부(종료 3)" 3 "릴리스 담당만" "" -- env STUB_PERM=write STUB_ME=dev1 $I finish 90 --yes
    check "finish — --yes 없으면 미리보기(종료 4) · 빈 폴더 지움 안내" 4 "비어 있는 작업 폴더" "" -- $R $I finish 90
    [ ! -s "$stub/log" ] && [ -d "$AX/90" ] && ok "미리보기 — 아무것도 바꾸지 않음" || bad "미리보기인데 바뀜" "$(cat "$stub/log")"
    check "finish --yes — 완료 처리 · 정리" 0 "#90 완료 처리 (AI 도구 변경 · 릴리스 없음 · prod " "" -- $R $I finish 90 --yes
    grep -q "^EPICDONE done 90 --on " "$stub/log" && ok "finish 처음 — 에픽 줄 옮기기(epic.sh done)를 부름(#913 대조)" || bad "finish 처음인데 epic.sh done 호출이 없음" "$(cat "$stub/log")"
    [ -s "$stub/boardend" ] && ok "finish 처음 — 보드 종료일 칸을 건드림(#913 대조)" || bad "finish 처음인데 보드 종료일 호출이 없음"
    grep -q '^COMMENT 90 운영 반영 완료 · AI 도구 변경' "$stub/log" && grep -q '^PATCH 90 .*"state":"closed"' "$stub/log" && [ ! -e "$AX/90" ] && [ ! -e "$AX/handoff-90.md" ] && ok "코멘트 · 닫기 · 작업 폴더 · 작업지시서 정리 · 폴더 없음" || bad "finish 결과가 다름" "$OUT"
    check "finish — 세션이 폴더를 잡고 있어(미커밋 변경) 정리가 건너뛰어져도 완료 처리는 끝나고 알림" 0 "정리 건너뜀" "" -- $R $I finish 91 --yes
    grep -qF "작업 폴더가 비어 있지 않아 지우지 않음" <<< "$OUT" && grep -qF "finish 91 --yes" <<< "$OUT" && [ -d "$AX/91" ] && grep -qx 91 "$(git rev-parse --path-format=absolute --git-common-dir)/cleanup-pending" && ok "건너뜀 — 폴더 그대로 · 다시 실행 안내 · 기록 남김" || bad "건너뜀 처리가 다름" "$OUT"
    check "finish — 비어 있지 않은 작업 폴더는 지우지 않고 알림만" 0 "비어 있지 않아 지우지 않음" "" -- $R $I finish 92 --yes
    [ -f "$AX/92/note.txt" ] && ok "남은 파일 그대로" || bad "파일이 지워짐"
    rm -f "$AX/92/note.txt"
    : > "$stub/log"
    rm -f "$stub/boardend"
    check "finish 다시 — 완료 코멘트가 있으면 코멘트 없이 정리 + 빈 폴더 지움" 0 "빈 작업 폴더 지움" "" -- $R $I finish 92 --yes
    grep -q '^EPICDONE done 92 --yes$' "$stub/log" && ! grep -q '^EPICDONE done 92 --on' "$stub/log" && ok "finish 다시(이미 완료 처리됨) — epic.sh done 을 --on 없이 불러 에픽 날짜는 그대로 · 옮기기만 재시도(#913)" || bad "finish 다시의 epic.sh done 호출이 다름" "$(cat "$stub/log")"
    [ ! -s "$stub/boardend" ] && ok "finish 다시(이미 완료 처리됨) — 보드 종료일을 다시 쓰지 않음(#913)" || bad "finish 다시인데 보드 종료일을 건드림" "$(cat "$stub/boardend")"
    [ ! -e "$AX/92" ] && ! grep -q '^COMMENT' "$stub/log" && ok "빈 폴더만 지움 · 코멘트를 또 남기지 않음" || bad "다시 실행 결과" "$OUT"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/fn/pass"
  ) || { bad "finish 시험"; return; }
  PASS="$(cat "$W/fn/pass")"
}

# 끝난 이슈 폴더에 남은 프로그램 · 완료 조건 체크 뒤 다음 할 일 (#1390) — 가짜 프로그램 목록(BUSY_PROCS_FILE) · 실제 git · 가짜 gh
t_left() {
  echo "[issues] 끝난 이슈 폴더에 남은 프로그램 · check 뒤 다음 할 일 (#1390)"
  mkrepo lf || { bad "#1390 시험 레포 준비 실패"; return; }
  local work="$W/lf/work" stub="$W/lf/stub" now today AX="$W/lf/ax-wt"
  mkissues_stub "$stub"
  sed -i 's/case "\$body" in "운영 반영 완료 · 배포-"\*) echo Y/case "$body" in "운영 반영 완료 · 배포-"*|"운영 반영 완료 · AI 도구 변경"*) echo Y/' "$stub/gh"
  now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
  row() { printf '%s\t%s\t%s\t%s\t\t\t%s\t%s\t\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$5" "$6" "$7" "$8"; }
  { row 90 open dev1 dev2 "$now" "$today" "" "도구 문서"; row 91 open dev1 dev2 "$now" "$today" "" "열린 일"; row 92 open dev1 dev2 "$now" "$today" "" "앱 변경"
    row 93 open dev1 dev2 "$now" "$today" 배포-20261215 "배포할 앱 일"; row 94 open dev1 dev2 "$now" "$today" "" "prod 에 없는 일"
    for n in 89 95 96 97 98 101 102 103 104; do row "$n" open dev1 dev2 "$now" "$today" "" "check 시험 $n"; done; row 99 closed dev1 dev2 "$now" "$today" "" "닫힌 일"; } > "$stub/issues.tsv"
  printf '1\t배포-20261215\topen\t2026-12-15\n' > "$stub/ms.tsv"
  for n in 89 90 92 94 95 96 98 99 101 102 103 104; do printf '## 완료 조건\n- [ ] 정상 : 가\n' > "$stub/body-$n.md"; done
  (
    cd "$work" || exit 1
    git checkout -q prod
    echo d90 >> docs/a.md; git commit -qam "#90 도구 문서"
    echo a92 >> backend/src/main/java/A.java; git commit -qam "#92 앱 변경"
    echo a93 >> backend/src/main/java/A.java; git commit -qam "#93 배포할 앱 일"; git tag -a PROD-20261215-01 -m p
    git push -q origin prod PROD-20261215-01 2>/dev/null || exit 1
    git worktree add -q -b issue/90-doc "$AX/90" prod || exit 1
    git update-ref refs/remotes/origin/prod prod
    printf 'issue/90-doc\t%s\n' "$(git rev-parse prod)" > "$stub/refs.tsv"
    # check 용 브랜치 — 92 prod 에 다 듦 · 94 prod 에 없음 · 95 일부만 · 96 도구만 먼저 들고 앱이 남음 · 97 도구만 먼저 들고 도구가 남음
    addc() { echo "$2" >> "$1"; git add "$1"; git commit -qm "$3"; }
    for n in 95 96 97; do
      f=docs/a.md; [ "$n" != 95 ] || f=backend/src/main/java/A.java
      addc "$f" "p$n" "#$n 먼저" || exit 1
      git checkout -q -b "issue/$n-x" || exit 1
      f=docs/a.md; [ "$n" = 97 ] || f=backend/src/main/java/A.java
      addc "$f" "q$n" "#$n 남음" || exit 1
      git checkout -q prod
    done
    git branch issue/92-x prod
    git checkout -q -b issue/94-x && addc backend/src/main/java/A.java q94 "#94 남음" && git checkout -q prod || exit 1
    # 101 앱 이슈(94) 위에 쌓은 앱 · 102 앱 이슈(94) 위에 쌓은 도구 · 103 커밋 없는 브랜치 · 104 커밋 수에 따른 git 수
    git checkout -q -b issue/101-x issue/94-x && addc backend/src/main/java/A.java r101 "#101 하나" && addc backend/src/main/java/A.java s101 "#101 둘" || exit 1
    git checkout -q -b issue/102-x issue/94-x && addc docs/a.md r102 "#102 도구" || exit 1
    git checkout -q prod; git branch issue/103-x prod
    addc docs/a.md p104 "#104 하나" && git branch issue/104-x || exit 1
    git push -q origin prod 2>/dev/null || exit 1
    bare="$(git remote get-url origin)"; before89="$(git rev-parse prod)"
    # 89 — prod 에는 들었는데 이 PC 의 origin/prod 는 옛것(방금 받은 것처럼 보임)
    addc docs/a.md p89 "#89 도구" && git branch issue/89-x && git push -q origin prod 2>/dev/null || exit 1
    git reset -q --hard "$before89"; git update-ref refs/remotes/origin/prod "$before89"
    # 네트워크 없이 — origin 은 GitHub 모양(ssh)이고 ssh 자리에 시험 bare 를 읽는 가짜를 둠
    printf '#!/bin/sh\nexec git upload-pack "%s"\n' "$bare" > "$W/lf/ssh"; chmod +x "$W/lf/ssh"
    export GIT_SSH_COMMAND="$W/lf/ssh" GIT_SSH_VARIANT=simple GIT_ALLOW_PROTOCOL=file:ssh
    git remote set-url origin git@github.com:test/sample.git || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"; R="env STUB_PERM=maintain STUB_ME=rel"
    mkfake_epic "$stub"
    # 줄 모양: 번호 · 지난 초 · CPU 초 · 시작 · 이름 · 명령 글 · 부모 번호
    pr() { printf '%s\t%s\t1\t12-20 10:00\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "${5:-5}"; }
    { pr 900001 90000 node.exe "node ${AX//\//\\}\\90\\frontend\\vite.js"
      pr 900003 80000 esbuild.exe "esbuild --service" 900001
      pr 900005 99999 node.exe "node older-than-parent.js" 900001
      pr 900007 90000 node.exe "node $AX/91/vite.js"
      pr 900009 90000 Code.exe "Code.exe $AX/90"
      pr 900011 80000 bash.exe "bash -i" 900009
      pr 900013 90000 node.exe "node /elsewhere/ax-wt/90/vite.js"
      pr 900015 90000 bash.exe "bash"
      pr 900017 60 bash.exe "bash $AX/90/just-now.sh"
      pr 900019 90000 bash.exe "bash $AX/out-90/loop.sh --token=SECRET123"
      pr 900021 90000 python.exe "python -c SECRETCODE $AX/90/a"
      pr 900023 90000 bash.exe "bash $AX/900/x.sh"
      pr 900025 90000 bash.exe "bash x.sh $AX/90/a $AX/91/b"
    } > "$W/lf/procs.tsv"
    pr 900007 90000 node.exe "node $AX/91/vite.js" > "$W/lf/none.tsv"
    P="env BUSY_PROCS_FILE=$W/lf/procs.tsv STUB_PERM=maintain STUB_ME=rel"
    # ---- check 뒤 다음 할 일 ----
    fetched() { printf "0000\t\tbranch 'prod' of x\n0000\t\tbranch 'issue/%s-x' of x\n" "$1" > "$(git rev-parse --git-path FETCH_HEAD)"; }
    ck() { check "$1" 0 "$2" "$3" -- $R $I check "$4" 1 --evidence PR --yes; }
    fetched 90; ck "check — (#1390) AI 도구 변경이 prod 에 다 있으면 finish 를 다음 할 일로" "다음(묻지 않고): 이슈 세션 닫기 → bash scripts/issues.sh finish 90" "남은 커밋" 90
    ck "check — (#1390) 앱 이슈가 prod 에 다 있으면 세션 닫기만 · finish 를 권하지 않음" "다음(묻지 않고): 이슈 세션 닫기 — 작업 폴더" "finish" 92
    ck "check — (#1390) prod 에 없으면 창을 닫으라고 하지 않음 · 남은 커밋 수" "다음: 남은 커밋 1개 — 창 닫기는 마지막 PR 이 운영에 들어간 뒤" "묻지 않고" 94
    ck "check — (#1390) PR 을 나눠 올려 일부만 prod 면 닫기를 권하지 않음" "다음: 남은 커밋 1개 — 창 닫기는" "묻지 않고" 95
    ck "check — (#1390) 도구 파일만 먼저 들고 앱 커밋이 남으면 finish 를 권하지 않음" "다음: 남은 커밋 1개 — 창 닫기는" "finish" 96
    printf '## 완료 조건\n- [ ] 정상 : 가\n- [ ] 정상 : 나\n' > "$stub/body-97.md"
    ck "check — (#1390) 도구 이슈에 남은 커밋 — 「운영에 아직 없음」만(qa 이야기 없음) · 미체크 수" "다음: 운영에 아직 없음 — 남은 커밋 1개 · 마지막 PR 이 운영에 들어간 뒤 · 미체크 1개" "qa 에" 97
    ck "check — (#1390 예외) 이슈 브랜치가 안 보이면 「확인 못 함」" "다음: 확인 못 함 (#98 이슈 브랜치가 안 보임)" "묻지 않고" 98
    ck "check — (#1390) 닫힌 이슈에는 다음 할 일을 권하지 않음" "완료 조건 1개 체크" "다음" 99
    ck "check — (#1390) 앞 이슈 위에 쌓은 이슈의 수는 이 이슈 것만" "다음: 남은 커밋 2개 — 창 닫기는" "남은 커밋 3개" 101
    ck "check — (#1390) 앱 이슈 위에 쌓은 도구 이슈는 도구로 가름" "다음: 운영에 아직 없음 — 남은 커밋 1개" "qa 에" 102
    ck "check — (#1390) 커밋 없는 브랜치는 「이 이슈의 커밋이 없음」" "다음: 이 이슈의 커밋이 없음" "남은 커밋" 103
    mkdir -p "$W/lf/count"; printf '#!/bin/sh\necho x >> "%s"\nexec %s "$@"\n' "$W/lf/gitn" "$(command -v git)" > "$W/lf/count/git"; chmod +x "$W/lf/count/git"
    gitn() {   # check 104 한 번에 띄우는 git 수
      printf '## 완료 조건\n- [ ] 정상 : 가\n' > "$stub/body-104.md"; fetched 104; : > "$W/lf/gitn"
      env PATH="$W/lf/count:$PATH" STUB_PERM=maintain STUB_ME=rel $I check 104 1 --evidence PR --yes > "$W/lf/gitn.out" 2>&1; wc -l < "$W/lf/gitn"
    }
    g1="$(gitn)"; o1="$(cat "$W/lf/gitn.out")"
    for i in 1 2 3 4 5 6; do addc docs/a.md "m$i" "#104 더 $i"; done; git push -q origin prod 2>/dev/null; git update-ref refs/remotes/origin/prod prod
    g7="$(gitn)"
    grep -qF "finish 104" <<< "$o1" && grep -qF "finish 104" "$W/lf/gitn.out" && [ "$g1" = "$g7" ] && ok "check — (#1390 경계) 커밋이 1개든 7개든 띄우는 git 수가 같음" || bad "git 수가 커밋을 따라 늚" "$g1 → $g7 $o1"
    fetched 89; ck "check — (#1390) 방금 받은 것처럼 보여도 prod 에 커밋이 없으면 한 번 더 받고 봄" "bash scripts/issues.sh finish 89" "확인 못 함" 89
    rm -f "$(git rev-parse --git-path FETCH_HEAD)"; printf '## 완료 조건\n- [ ] 정상 : 가\n' > "$stub/body-90.md"
    GIT_SSH_COMMAND=false ck "check — (#1390 예외) prod 를 받지 못하면 「확인 못 함」 · 체크는 끝남" "다음: 확인 못 함 (prod 를 받지 못함)" "finish 90" 90
    grep -qF "완료 조건 1개 체크" <<< "$OUT" && grep -qxF -- '- [x] 정상 : 가' "$stub/body-90.md" && ok "check — (#1390) 받지 못해도 본문은 체크됨" || bad "체크가 안 됨" "$OUT"
    # ---- finish ----
    check "finish — (#1390) 정리한 이슈 폴더의 쉬는 프로그램 · 자식을 번호 · 시작 · 이름으로" 0 "  #90 · 번호 900001 · 시작 12-20 10:00 · node.exe vite.js" "" -- $P $I finish 90 --yes
    grep -qF "  #90 · 번호 900003 · " <<< "$OUT" && grep -qF "  #90 · 번호 900019 · 시작 12-20 10:00 · bash.exe loop.sh" <<< "$OUT" && grep -qF "  모름(여러 이슈 폴더) · 번호 900025 " <<< "$OUT" && grep -qF "⚠ 닫힌 이슈의 폴더를 쓰는 프로그램 5개 — 끄지 않음 · 누가 띄웠는지는 모름" <<< "$OUT" && ok "finish — (#1390) 자식 · out- 폴더 · 여러 이슈는 「모름」" || bad "남은 프로그램 줄이 다름" "$OUT"
    ! grep -qE '번호 9000(05|07|09|11|13|15|17|23)( |$)' <<< "$OUT" && ! grep -qE 'SECRET|--token' <<< "$OUT" && ok "finish — (#1390 예외) 열린 이슈 · 다른 자리 · 편집기 · 경로 없는 것 · 방금 시작 · 재사용 번호는 빠지고 명령 글은 안 보임" || bad "빠져야 할 것이 보임" "$OUT"
    check "finish — (#1390 경계) 남은 것이 없으면 아무 줄도 없음" 0 "다음: 닫은 이슈" "프로그램" -- env BUSY_PROCS_FILE="$W/lf/none.tsv" $R $I finish 90 --yes
    check "finish — (#1390 예외) 목록을 못 읽어도 정리는 이어짐" 0 "프로그램: 확인 못 함" "" -- env BUSY_PROCS_FILE="$W/lf/no-such" $R $I finish 90 --yes
    check "cleanup — (#1390) 정리 명령 끝에 남은 프로그램" 0 "  #90 · 번호 900001 " "" -- $P $I cleanup 90 --yes
    # ---- status · milestone close ----
    check "status — (#1390) 닫힌 이슈의 것만 한 줄 · 열린 #91 은 없음" 0 "⚠ 닫힌 이슈의 폴더를 쓰는 프로그램 5개 — " "번호 900007" -- $P $I status
    [ "$(grep -c '닫힌 이슈의 폴더' <<< "$OUT")" = 1 ] && grep -qE '#90\(번호 900001 900003 ' <<< "$OUT" && ok "status — (#1390) 한 줄 · 번호" || bad "status 줄이 다름" "$OUT"
    { pr 900031 90000 bash.exe 'bash C:\t\ax\90\a.sh'; pr 900033 90000 bash.exe 'bash /c/t/ax/90/b.sh'; pr 900035 90000 wsl.exe 'wsl.exe -e bash /mnt/c/t/ax/90/c.sh'; } > "$W/lf/win.tsv"
    check "status — (#1390) Windows · Git Bash · WSL 표기의 경로를 모두 앎" 0 "프로그램 3개 — #90(번호 900031 900033 900035)" "" -- env BUSY_PROCS_FILE="$W/lf/win.tsv" WORKTREE_DIR=C:/t/ax $R $I status
    pr 900041 90000 bash.exe "bash $AX/93/x.sh" > "$W/lf/ms.tsv"
    check "milestone close — (#1390) 닫은 이슈 폴더의 프로그램" 0 "  #93 · 번호 900041 " "" -- env BUSY_PROCS_FILE="$W/lf/ms.tsv" $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    check "milestone close — (#1390 예외) 목록을 못 읽으면 한 줄 · 완료 처리는 이어짐" 0 "폴더에 남은 프로그램: 확인 못 함" "" -- env BUSY_PROCS_FILE="$W/lf/no-such" $R $I milestone close 배포-20261215 --tag PROD-20261215-01 --yes
    # 작업 폴더 자리를 다른 레포와 같이 씀 (시험 마지막)
    git init -q "$W/lf/other" && git -C "$W/lf/other" commit -q --allow-empty -m x && git -C "$W/lf/other" remote add origin https://github.com/test/other.git && git -C "$W/lf/other" worktree add -q -b issue/77-o "$AX/77" || exit 1
    check "status — (#1390 예외) 자리를 다른 레포와 같이 쓰면 「모름」" 0 "어느 레포 것인지 모름(작업 폴더 자리를 다른 레포와 같이 씀)" "" -- $P $I status
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/lf/pass"
  ) || { bad "#1390 시험"; return; }
  PASS="$(cat "$W/lf/pass")"
}

# 보드 Status 칸 옮기기 (#642) — gh_board_move (가짜 gh: 권한 없음 · 보드에 없음 · 칸 없음 · 정상 · 막지 않음)
t_board() {
  echo "[issues] 보드 Status 칸 옮기기 gh_board_move (#642) — 막지 않고 한 줄"
  mkrepo bd || { bad "보드 시험 레포 준비 실패"; return; }
  local d="$W/bd" work="$W/bd/work"
  mkdir -p "$d/stub"
  # 가짜 gh: api graphql — 조회(query)는 $d/mode 따라 응답 · 변경(mutation)은 log 에 남김
  cat > "$d/stub/gh" <<STUB
#!/bin/sh
case "\$*" in
  *updateProjectV2ItemFieldValue*) echo "mutation \$*" >> "$d/log"; exit 0 ;;
  *fieldValueByName*)
    case "\$(cat "$d/mode")" in
      noscope) echo "error: your token has not been granted the required scopes (read:project)" >&2; exit 1 ;;
      none) exit 0 ;;
      nofield) printf 'ITEM1\tPROJ1\t\t\n'; exit 0 ;;
      filled) printf 'ITEM1\tPROJ1\tDATE1\t2026-01-02\n'; exit 0 ;;
      ok) printf 'ITEM1\tPROJ1\tDATE1\t\n'; exit 0 ;;
    esac ;;
  *projectItems*)
    case "\$(cat "$d/mode")" in
      noscope) echo "error: your token has not been granted the required scopes (read:project)" >&2; exit 1 ;;
      none) exit 0 ;;
      nofield) printf 'ITEM1\tPROJ1\t\t\n'; exit 0 ;;
      noopt) printf 'ITEM1\tPROJ1\tFIELD1\t\n'; exit 0 ;;
      ok) printf 'ITEM1\tPROJ1\tFIELD1\tOPT1\n'; exit 0 ;;
    esac ;;
esac
exit 0
STUB
  chmod +x "$d/stub/gh"
  (
    cd "$work" || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$d/stub:$PATH"
    mv_() { bash -c '. scripts/gh-lib.sh; gh_board_move 7 Done'; }
    echo noscope > "$d/mode"; check "보드 — 권한(project 범위) 없으면 막지 않고 「건너뜀(권한 없음)」 한 줄(종료 0)" 0 "보드 갱신 건너뜀(권한 없음)" "" -- mv_
    echo none > "$d/mode";    check "보드 — 이슈가 보드에 없으면 넣지 않고 「보드에 없음」(종료 0)" 0 "보드에 없음 — 건너뜀" "" -- mv_
    echo noopt > "$d/mode";   check "보드 — 그 칸이 없으면(예: 검수) 건너뜀(종료 0)" 0 "칸 없음 — 건너뜀" "" -- mv_
    [ ! -s "$d/log" ] && ok "보드 — 건너뛴 경우 보드를 바꾸지 않음" || bad "보드 — 건너뛰었는데 변경 호출이 있음" "$(cat "$d/log" 2>/dev/null)"
    echo ok > "$d/mode";      check "보드 — 정상이면 Status 칸을 옮김" 0 "보드: #7 → Done" "" -- mv_
    grep -q 'opt=OPT1' "$d/log" && ok "보드 — 고른 칸(OPT1)으로 변경 호출" || bad "보드 — 변경 호출에 칸 id 가 없음" "$(cat "$d/log" 2>/dev/null)"
    # 날짜 칸 (#809) — gh_board_date: 막지 않음 · 시작일은 값이 있으면 그대로 · 종료일은 늘 오늘
    dt_() { bash -c ". scripts/gh-lib.sh; gh_board_date 7 $1 ${2:-}"; }
    : > "$d/log"
    echo noscope > "$d/mode"; check "보드 날짜 — 권한 없으면 막지 않고 「건너뜀(권한 없음)」(종료 0)" 0 "보드 날짜 건너뜀(권한 없음)" "" -- dt_ 시작일
    echo none > "$d/mode";    check "보드 날짜 — 보드에 없으면 「보드에 없음」(종료 0)" 0 "보드에 없음 — 건너뜀" "" -- dt_ 시작일
    echo nofield > "$d/mode"; check "보드 날짜 — 날짜 칸이 없으면 건너뜀(종료 0)" 0 "「시작일」 칸 없음 — 건너뜀" "" -- dt_ 시작일
    echo filled > "$d/mode";  check "보드 날짜 — 시작일에 값이 있으면 그대로 둠" 0 "이미 2026-01-02 — 그대로" "" -- dt_ 시작일
    [ ! -s "$d/log" ] && ok "보드 날짜 — 건너뛴 경우 · 값이 있는 시작일은 바꾸지 않음" || bad "보드 날짜 — 건너뛰었는데 변경 호출이 있음" "$(cat "$d/log" 2>/dev/null)"
    echo ok > "$d/mode";      check "보드 날짜 — 시작일이 비었으면 오늘로 씀" 0 "보드: #7 시작일 → $(TZ=KST-9 date +%F)" "" -- dt_ 시작일
    grep -q "field=DATE1" "$d/log" && grep -q "d=$(TZ=KST-9 date +%F)" "$d/log" && ok "보드 날짜 — 날짜 칸(DATE1)에 오늘 날짜로 변경 호출" || bad "보드 날짜 — 변경 호출이 다름" "$(cat "$d/log" 2>/dev/null)"
    echo filled > "$d/mode";  check "보드 날짜 — 종료일은 값이 있어도 오늘로 덮어씀" 0 "보드: #7 종료일 → $(TZ=KST-9 date +%F)" "" -- dt_ 종료일 덮어씀
    # 한국 날짜 (#828) — 시간대 자료 없이 UTC 15:00 이후가 한국 다음날로 나온다 · 주 시작 · 월 첫날 경계
    k_() { bash -c '. scripts/gh-lib.sh; kst_date "$@"' _ "$@"; }
    check "한국 날짜 — UTC 14:59 는 같은 날(한국 23:59)" 0 "2026-12-19" "" -- k_ -d "2026-12-19 14:59:59 UTC" +%F
    check "한국 날짜 — UTC 15:00 은 한국 다음날 00:00" 0 "2026-12-20" "" -- k_ -d "2026-12-19 15:00:00 UTC" +%F
    check "한국 날짜 — UTC 23:59 는 한국 다음날 08:59" 0 "2026-12-20 08:59" "" -- k_ -d "2026-12-19 23:59:00 UTC" "+%F %H:%M"
    check "한국 날짜 — 일요일 UTC 15:00 은 한국 월요일(요일 1 · 주 시작 경계)" 0 "1" "" -- k_ -d "2026-12-20 15:00:00 UTC" +%u
    check "한국 날짜 — 월말 UTC 15:00 은 한국 다음달 1일(월 첫날 경계)" 0 "2027-01-01" "" -- k_ -d "2026-12-31 15:00:00 UTC" +%F
    if [ "$(TZ=Asia/Seoul date -d '2026-12-19 15:00:00 UTC' +%F)" = 2026-12-20 ]; then
      [ "$(k_ -d '2026-12-19 15:00:00 UTC' '+%F %T')" = "$(TZ=Asia/Seoul date -d '2026-12-19 15:00:00 UTC' '+%F %T')" ] && ok "한국 날짜 — 시간대 자료가 있는 환경(Asia/Seoul)과 결과가 같음" || bad "한국 날짜 — Asia/Seoul 과 다름"
    else skip 1; fi
  )
}
# 운영 안내문 · 검수 요청서 재료 (#866) — issues.sh notice (읽기만 · 실제 git · 가짜 gh)
t_notice() {
  echo "[issues] notice (#866) — 태그 사이 포함 이슈 재료 · 안내 대상 표시 · 본문 못 읽음 · 미체크는 멈추지 않음 · 읽기만"
  mkrepo nt || { bad "notice 시험 레포 준비 실패"; return; }
  local work="$W/nt/work" stub="$W/nt/stub" now today
  mkissues_stub "$stub"
  now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
  nrow() { printf '%s\topen\tdev1\tdev2\t%s\t\t%s\t%s\t\t%s\t\t%s\n' "$1" "$2" "$now" "$now" "$today" "$3"; }
  { nrow 10 기능 "글 제목 100자 제한"; nrow 11 "" "서버 설정 정리"; nrow 12 문서 "지침 정리"; nrow 13 결함 "본문 없는 이슈"; nrow 14 "" "도구 고침"; } > "$stub/issues.tsv"
  printf '## 목적\n제목이 너무 길면 목록이 깨진다.\n\n## 확인 방법\n화면에서 긴 제목을 넣는다.\n\n## 영향 범위\nBE · FE\n\n## 완료 조건\n- [x] 정상 : 가\n- [ ] 예외 : 나\n- [ ] 경계 : 다\n' > "$stub/body-10.md"
  printf '## 목적\n설정만 바꾼다.\n\n## 영향 범위\nBE · DB\n\n## 완료 조건\n- [x] 정상 : 가\n' > "$stub/body-11.md"
  printf '## 목적\n문서.\n\n## 영향 범위\n설정(지침)\n\n## 완료 조건\n- [x] 가\n' > "$stub/body-12.md"
  printf '## 목적\n도구.\n\n## 영향 범위\n설정(스크립트)\n\n## 완료 조건\n- [x] 가\n' > "$stub/body-14.md"
  (
    cd "$work" || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    git checkout -q prod && echo a > frontend/src/a.ts && git add -A && git commit -qm "#9 앞 태그 쪽" && git tag -a PROD-20261201-01 -m p || exit 1
    echo b >> frontend/src/a.ts && git commit -qam "#10 제목 제한" && echo c >> backend/src/main/java/A.java && git commit -qam "#11 설정" \
      && echo d >> docs/a.md && git commit -qam "#12 지침" && echo e >> backend/src/main/java/A.java && git commit -qam "#13 본문 없음" \
      && echo f >> scripts/x.sh && git add -A && git commit -qm "#14 도구" && git tag -a PROD-20261202-01 -m p || exit 1
    export PATH="$stub:$PATH"
    I="bash scripts/issues.sh"; R="env STUB_PERM=write STUB_ME=dev2"
    git log --format=%H > "$W/nt/head0"; git for-each-ref > "$W/nt/refs0"
    out="$($R $I notice PROD-20261202-01 2>&1)"; rc=$?
    [ "$rc" = 0 ] && ok "notice — 태그 하나 = 같은 종류 앞 태그와 비교 · 종료 0" || bad "notice 종료 코드 $rc" "$out"
    grep -qF "비교 PROD-20261201-01 · 포함 이슈 5건" <<< "$out" && ! grep -qF "=== #9 ===" <<< "$out" && ok "앞 태그 쪽 이슈(#9)는 빼고 5건" || bad "포함 이슈 범위" "$out"
    blk() { awk -v h="=== #$1 ===" '$0 == h { on = 1; next } /^=== / { on = 0 } on' <<< "$out"; }
    grep -qF "안내: 대상 — 라벨 기능" <<< "$(blk 10)" && grep -qF "체크 1 · 미체크 2" <<< "$(blk 10)" && grep -qF "제목이 너무 길면" <<< "$(blk 10)" && ok "#10 — 안내 대상 · 체크 1 · 미체크 2 · 목적" || bad "#10 블록" "$(blk 10)"
    grep -qF "안내: 판단 필요" <<< "$(blk 11)" && ok "#11 — BE · DB 만 = 판단 필요(단정하지 않음)" || bad "#11 블록" "$(blk 11)"
    grep -qF "안내: 대상 아님 — AI 도구 변경" <<< "$(blk 12)" && grep -qF "안내: 대상 아님 — AI 도구 변경" <<< "$(blk 14)" && ok "#12 · #14 — 지침 · 스크립트만 = 안내 대상 아님" || bad "#12 · #14 블록" "$(blk 12)$(blk 14)"
    grep -qF "완료 조건: 확인 못 함" <<< "$(blk 13)" && grep -qF "=== #14 ===" <<< "$out" && ok "#13 — 본문 못 읽음은 「확인 못 함」으로 표시하고 뒤 이슈도 계속" || bad "#13 블록" "$(blk 13)"
    check "notice — (예외) 다른 종류 태그 둘은 거부" 1 "같은 종류" "" -- $R $I notice PROD-20261202-01 QAS-20261201-01
    check "notice — (예외) 없는 태그는 멈춤" 1 "없습니다" "" -- $R $I notice PROD-20269999-01
    [ ! -s "$stub/log" ] && [ "$(git log --format=%H | cmp - "$W/nt/head0" && echo same)" = same ] && [ "$(git for-each-ref | cmp - "$W/nt/refs0" && echo same)" = same ] && ok "읽기만 — GitHub 쓰기 0 · 커밋 · 참조 그대로" || bad "notice 가 무언가를 바꿈" "$(cat "$stub/log" 2>/dev/null)"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/nt/pass"
  ) || { bad "notice 시험"; return; }
  PASS="$(cat "$W/nt/pass")"
}
# 상황판이 띄우는 프로그램 수는 prod 에 든 이슈 수를 따라 늘지 않는다 · 본문은 목록 응답에서 받는다 · 쪽 하나가 실패하면 「없음」이 아니다 (#1288)
t_scale() {
  echo "[issues] 상황판 (#1288) — prod 에 든 이슈가 두 배여도 띄우는 프로그램 수가 따라 늘지 않음 · 쪽 하나 실패는 「확인 못 함」"
  mkrepo sc || { bad "scale 시험 레포 준비 실패"; return; }
  local work="$W/sc/work" stub="$W/sc/stub" now today
  mkissues_stub "$stub"
  now="$(date +%s)"; today="$(TZ=KST-9 date +%Y-%m-%d)"
  : > "$stub/issues.tsv"; : > "$stub/ms.tsv"; : > "$stub/prs.tsv"; : > "$stub/busy"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$stub/rel.sh"
  mkdir -p "$stub/count"
  local c real
  for c in awk grep sed tr cat head cut sort date; do
    real="$(command -v "$c")"; printf '#!/bin/bash\necho %s >> "${COUNT_LOG:-/dev/null}"\nexec "%s" "$@"\n' "$c" "$real" > "$stub/count/$c"; chmod +x "$stub/count/$c"
  done
  (
    cd "$work" || exit 1
    git checkout -q prod && git commit -q --allow-empty -m "#1 시작" && git tag -a PROD-20261215-01 -m p && git push -q origin prod PROD-20261215-01 2>/dev/null || exit 1
    add() {   # add <처음> <끝> — prod 에 든 이슈(홀수 = 열림 · 짝수 = 닫힘 · 미체크 1개)
      local n st
      for ((n=$1; n<=$2; n++)); do
        git commit -q --allow-empty -m "#$n 앱 일" || return 1
        st=open; [ $((n % 2)) = 1 ] || st=closed
        printf '%s\t%s\tdev1\tdev1\t\t\t%s\t%s\t\t%s\t\t일 %s\t\n' "$n" "$st" "$now" "$now" "$today" "$n" >> "$stub/issues.tsv"
        printf '## 완료 조건\n- [ ] 정상\n' > "$stub/body-$n.md"
      done
    }
    add 101 106 && git push -q origin prod 2>/dev/null || exit 1
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    run() { : > "$stub/n"; : > "$stub/calls"; env STUB_PERM=maintain STUB_ME=rel RELEASE_SH="$stub/rel.sh" BUSY_PROCS_FILE="$stub/busy" COUNT_LOG="$stub/n" PATH="$stub/count:$PATH" bash scripts/issues.sh status > "$stub/out" 2>&1; }
    run; local a; a="$(wc -l < "$stub/n")"
    grep -qF '#106 일 106 — 미체크 1개 · 닫힘' "$stub/out" && ! grep -q '^issue view' "$stub/calls" && ok "status — (#1288) 본문은 목록 응답에서 받음(이슈 하나씩 다시 묻지 않음)" || bad "본문을 하나씩 읽거나 미체크가 다름" "$(cat "$stub/out"; grep '^issue view' "$stub/calls")"
    # 원격 주소를 바꾼 뒤라 push 하지 않고 원격 추적 브랜치만 옮긴다
    add 107 112 || exit 1; git update-ref refs/remotes/origin/prod prod
    run; local b; b="$(wc -l < "$stub/n")"
    grep -qF '#112 일 112 — 미체크 1개 · 닫힘' "$stub/out" && [ $((b - a)) -le 3 ] && ok "status — (#1288) prod 에 든 이슈 6 → 12 : 띄우는 프로그램 $a → $b (따라 늘지 않음)" || bad "프로그램 수가 이슈를 따라 늘었음: $a → $b" "$(sort "$stub/n" | uniq -c)"
    env STUB_PERM=maintain STUB_ME=rel RELEASE_SH="$stub/rel.sh" BUSY_PROCS_FILE="$stub/busy" ISSUES_PER_PAGE=5 STUB_PAGE_FAIL=2 bash scripts/issues.sh status > "$stub/out" 2>&1
    grep -qF '확인 못 함' "$stub/out" && ! grep -qF '[prod 머지 · 완료 조건 미체크' "$stub/out" && ok "status — (#1288) 목록 쪽 하나가 실패하면 일부만 보이지 않고 「확인 못 함」" || bad "일부만 온 목록으로 상황판을 냄" "$(cat "$stub/out")"
    # overlap — 끝난 브랜치(prod 에 다 듦 · 닫힘)가 늘어도 git 호출 수는 그대로(start.sh 방식 OVERLAP_SKIP_STACKED=1)
    real="$(command -v git)"; printf '#!/bin/bash\necho git >> "${COUNT_LOG:-/dev/null}"\nexec "%s" "$@"\n' "$real" > "$stub/count/git"; chmod +x "$stub/count/git"
    git update-ref refs/remotes/origin/issue/101-mine "$(git commit-tree "prod^{tree}" -p prod -m "#101 내 것")"
    printf '101\t## 영향 범위\037docs/a.md\n' > "$stub/open.tsv"
    ov() { : > "$stub/n"; env STUB_PERM=maintain STUB_ME=rel OVERLAP_SKIP_STACKED=1 COUNT_LOG="$stub/n" PATH="$stub/count:$PATH" bash scripts/issues.sh overlap 101 docs/a.md > "$stub/out" 2>&1; }
    ov; a="$(grep -c '^git$' "$stub/n")"
    local n; for n in 102 104 106 108 110 112; do git update-ref "refs/remotes/origin/issue/$n-done" prod; done
    ov; b="$(grep -c '^git$' "$stub/n")"
    [ "$a" = "$b" ] && grep -qF '겹치는 이슈: 없음' "$stub/out" && ok "overlap — (#1288) 끝난 브랜치 6개가 늘어도 git 호출 $a → $b" || bad "끝난 브랜치를 따라 git 호출이 늘었음: $a → $b" "$(cat "$stub/out")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/sc/pass"
  ) || { bad "scale 시험"; return; }
  PASS="$(cat "$W/sc/pass")"
}

t_turn() {
  echo "[issues] 누구 차례 (#1294) — status --turn"
  mkrepo tn || { bad "turn 시험 레포 준비 실패"; return; }
  local work="$W/tn/work" stub="$W/tn/stub"
  mkissues_stub "$stub"
  : > "$stub/issues.tsv"; : > "$stub/ms.tsv"; : > "$stub/prs.tsv"; : > "$stub/calls"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$stub/rel.sh"
  (
    cd "$work" || exit 1
    base="$W/tn/ax"; mkdir -p "$base"
    T=1800000000   # 지시 시각 = 2027-01-15T08:00:00Z
    row() { printf '%s\t%s\tdev1\tdev1\t\t\t1\t1\t\t2027-01-15\t\t일 %s\t\n' "$1" "$2" "$1" >> "$stub/issues.tsv"; }
    cm() { GIT_COMMITTER_DATE="@$2 +0900" git -C "$1" commit -q --allow-empty -m "$3"; }
    wt() { git worktree add -q -b "issue/$1-x" "$base/$1" "${2:-prod}" || exit 1; row "$1" "${3:-open}"; }
    pf() { printf '#%s 이슈 세션 지시 — %s\n' "$1" "$2" > "$base/prompt-$1.txt"; touch -d "@$T" "$base/prompt-$1.txt"; }
    is() { wt "$1"; cm "$base/$1" $((T-60)) "#$1 일"; pf "$1" "$2"; }   # 지시 앞에 커밋 하나
    pr() { printf '%s\t%s\tissue/%s-x\tfalse\tMERGEABLE\t%s\t2027-01-15T09:00:00Z\t2027-01-15T%s:00:00Z\n' "$1" "${3:-qa}" "$1" "${4:-false}" "$2" >> "$stub/prs.tsv"; }
    wt 11; cm "$base/11" $((T+60)) "#11 뒤"; pf 11 "계획 승인 — 수정"
    is 12 "계획 승인 — 수정"
    wt 13; cm "$base/13" "$T" "#13 같은 때"; pf 13 "계획 승인 — 수정"
    wt 14
    is 15 "dev 반영 — dev PR"; pr 15 09
    wt 16; cm "$base/16" $((T-60)) "#16 앞"; printf '원래 세션 확인: x\r\n#16 이슈 세션 지시 — 재작업\r\n' > "$base/prompt-16.txt"; touch -d "@$T" "$base/prompt-16.txt"; pr 16 09
    wt 17 issue/11-x; pf 17 "계획 승인 — 수정"                         # 이어 쌓음 — 끝 커밋이 선행(#11)의 것
    wt 18; git -C "$base/18" checkout -q --detach                      # 브랜치 없음
    wt 19; : > "$base/prompt-19.txt"                                   # 빈 지시 파일
    wt 20; echo "엉뚱한 글" > "$base/prompt-20.txt"
    wt 21; rm -f "$base/21/.git"
    wt 22 prod closed; pf 22 "재작업"
    is 23 "마무리 — prod 머지 뒤"
    is 24 "dev 반영 — dev PR"
    is 25 "재작업"                                                     # 운영에 든 뒤 재작업
    wt 26; echo "첫 지시" > "$base/first-26.txt"; touch -d "@$T" "$base/first-26.txt"
    wt 27; git update-ref -d refs/heads/issue/27-x                     # HEAD 가 0
    is 28 "dev 반영 — dev PR"                                          # 운영에 듦 · 마무리 전
    is 29 "dev 반영 — dev PR"; pr 29 07                                # PR 이 지시보다 먼저 것
    is 30 "계획 승인 — 수정"                                           # qa 에 든 뒤에 새 지시
    is 31 "dev 반영 — dev PR"                                          # 임시 브랜치로 qa 에 듦(브랜치에 새 커밋 없음)
    is 32 "dev 반영 — dev PR"; pr 32 09 qa true                        # 보류
    is 33 "dev 반영 — dev PR"; pr 33 09 dev                            # dev PR 만
    is 34 "재작업"                                                     # 재작업 뒤 옛 PR 이 머지됨
    is 35 "dev 반영 — dev PR"; old35="$(git rev-parse issue/35-x)"; cm "$base/35" $((T-50)) "#35 아직 qa 에 없음"   # 일부만 · qa 뒤 새 커밋
    q=prod p=prod
    mg() { GIT_COMMITTER_DATE="@$4 +0900" git commit-tree 'prod^{tree}' -p "$1" -p "issue/$3-x" -m "Merge PR #1 → $2" -m "연결 이슈: #$3"; }
    p="$(mg "$p" prod 23 $((T-30)))"; p="$(mg "$p" prod 28 $((T+30)))"; p="$(mg "$p" prod 25 $((T-30)))"
    q="$(mg "$q" qa 24 $((T+30)))"; q="$(mg "$q" qa 30 $((T-30)))"; q="$(mg "$q" qa 31 $((T+30)))"; q="$(mg "$q" qa 34 $((T+30)))"
    q="$(GIT_COMMITTER_DATE="@$((T+30)) +0900" git commit-tree 'prod^{tree}' -p "$q" -p "$old35" -m "Merge PR #1 → qa" -m "연결 이슈: #35")"
    git update-ref refs/remotes/origin/prod "$p"; git update-ref refs/remotes/origin/qa "$q"
    git config ax.worktreeDir "$base"
    git remote set-url origin https://github.com/test/sample.git || exit 1
    export PATH="$stub:$PATH"
    run() { env STUB_PERM=maintain STUB_ME=rel bash scripts/issues.sh status --turn > "$stub/out" 2>&1; }
    has() { grep -qE "$1" "$stub/out"; }
    : > "$stub/calls"; run
    has '^  #11 .*지시 계획 승인 .*지시 뒤 커밋 [0-9-]+ [0-9:]+ · PR 없음' && has '^  #12 .*지시 뒤 커밋 없음 · PR 없음' && has '^  #13 .*지시 뒤 커밋 없음' && has '^  #14 .*지시 없음 · 커밋 없음' && has '^  #26 .*지시 첫 지시' \
      && ok "status --turn — 커밋 있음 · 없음 · 같은 시각 · 지시 없음이 다르게" || bad "네 상태가 다름" "$(cat "$stub/out")"
    has '^  PR 올라옴: #15\(qa\)$' && has '^  #16 .*지시 재작업 .*PR 열림\(qa\)' && has '^  #29 .*PR 열림\(qa\)' \
      && ok "status --turn — PR 묶음은 dev · 운영 PR 지시 뒤에 바뀐 PR 만" || bad "PR 묶음이 다름" "$(cat "$stub/out")"
    has '^  #32 .*PR 열림\(qa\)' && has '^  #33 .*PR 열림\(dev\)' && has '^  #34 .*지시 재작업 .*커밋 없음 · PR 없음 · 지시 뒤 qa 에 듦 [0-9-]+ [0-9:]+$' \
      && ok "status --turn — 보류 PR · dev PR · 재작업 뒤 머지된 옛 PR 은 한 줄" || bad "2회차 셋이 다름" "$(cat "$stub/out")"
    has '^  #35 .*지시 dev 반영 .*PR 없음' && ok "status --turn — qa 에 일부만 · qa 뒤 새 커밋은 한 줄" || bad "일부만 든 것을 묶음" "$(cat "$stub/out")"
    has '^  qa 에 들어감 · PR 없음: #24 #31$' && has '^  #30 .*지시 계획 승인' && ! has '#22' \
      && ok "status --turn — qa 묶음은 지시 뒤에 든 것만(임시 브랜치 머지 시각) · 닫힌 이슈 뺌" || bad "qa 묶음이 다름" "$(cat "$stub/out")"
    has '^  운영에 들어감 · 마무리 지시 전: #28$' && has '^  운영에 들어감 · 마무리 지시함.*: #23$' && has '^  #25 .*지시 재작업' \
      && [ "$(grep -n '마무리 지시 전' "$stub/out" | cut -d: -f1)" -lt "$(grep -n '마무리 지시함' "$stub/out" | cut -d: -f1)" ] \
      && ok "status --turn — 운영은 마무리 전이 먼저 · 든 뒤의 재작업은 한 줄" || bad "운영 묶음이 다름" "$(cat "$stub/out")"
    has '^  #17 .*지시 뒤 커밋 없음' && ok "status --turn — 이어 쌓은 이슈는 선행 커밋을 세지 않음" || bad "선행 커밋을 셈" "$(cat "$stub/out")"
    has '^  #18 .*확인 못 함' && has '^  #19 .*확인 못 함' && has '^  #20 .*확인 못 함' && has '^  #21 .*확인 못 함' && has '^  #27 .*확인 못 함' && ! has '보고 없음' \
      && ok "status --turn — 브랜치 없음 · HEAD 0 · 빈/엉뚱한 지시 · 깨진 폴더는 그 줄만 「확인 못 함」" || bad "깨진 것 처리가 다름" "$(cat "$stub/out")"
    [ "$(grep -cE '^(api|auth) ' "$stub/calls")" = 2 ] && ok "status --turn — GitHub 조회 2번" || bad "조회 수가 다름" "$(cat "$stub/calls")"
    local a; a="$(sed -n '/^\[누구 차례/,$p' "$stub/out")"
    env STUB_PERM=maintain STUB_ME=rel RELEASE_SH="$stub/rel.sh" BUSY_PROCS_FILE=/dev/null bash scripts/issues.sh status > "$stub/full" 2>&1
    [ -n "$a" ] && [ "$a" = "$(sed -n '/^\[누구 차례/,/^\[열린 PR\]/p' "$stub/full" | sed '/^\[열린 PR\]/,$d' | sed -e :x -e '/^\n*$/{$d;N;bx' -e '}')" ] && ok "status — 같은 구역" || bad "status 의 구역이 다름" "$(cat "$stub/full")"
    env STUB_PRS_FAIL=1 STUB_ME=rel bash scripts/issues.sh status --turn > "$stub/out" 2>&1
    has '^  #11 .*PR 확인 못 함' && has '^  #15 .*PR 확인 못 함' && has '^  qa 에 들어감 · PR 확인 못 함:' && ! has 'PR 없음' \
      && ok "status --turn — PR 조회 실패면 어디에도 「PR 없음」이 없음" || bad "PR 조회 실패 처리" "$(cat "$stub/out")"
    env STUB_ISSUES_FAIL=1 STUB_ME=rel bash scripts/issues.sh status --turn > "$stub/out" 2>&1
    has '^  이슈 목록 확인 못 함' && has '^  #12 · 지시 계획 승인' && has '^  #22 ' \
      && ok "status --turn — 이슈 목록 조회 실패면 알리고 폴더 줄은 나옴" || bad "이슈 목록 실패 처리" "$(cat "$stub/out")"
    mkdir -p "$stub/g"; local real; real="$(command -v git)"
    printf '#!/bin/bash\ncase "$*" in *"--not origin/prod"*) exit 1 ;; esac\nexec "%s" "$@"\n' "$real" > "$stub/g/git"; chmod +x "$stub/g/git"
    env PATH="$stub/g:$PATH" STUB_ME=rel bash scripts/issues.sh status --turn > "$stub/out" 2>&1
    has '^  #12 .*지시 계획 승인 .*커밋 확인 못 함' && has '^  #19 .*확인 못 함' && has '^  PR 올라옴: #15' && ! has '들어감' \
      && ok "status --turn — git log 하나가 실패해도 줄은 나옴 · 묶지 않음" || bad "git log 실패 처리" "$(cat "$stub/out")"
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/tn/pass"
  ) || { bad "turn 시험"; return; }
  PASS="$(cat "$W/tn/pass")"
}

bundle_issues() { before=$FAIL; t_scale; before=$FAIL; t_issues; before=$FAIL; t_board; before=$FAIL; t_tooldone; before=$FAIL; t_rerun; before=$FAIL; t_check; before=$FAIL; t_finish; before=$FAIL; t_left; before=$FAIL; t_notice; before=$FAIL; t_turn; }
