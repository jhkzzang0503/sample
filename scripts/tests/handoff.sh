# 시험 묶음 handoff — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh handoff 로
# shellcheck shell=bash
# 묶음순서: 80
# 설명: 이슈 본문 해시 · pr.sh 본문 바뀜 멈춤 · start.sh ack (#381) · start.sh 인계 블록 — 첫 지시 · 작업지시서에 목적 · 상태 · 범위 · 겹침 · 승인 지점 + 이슈 본문 원문, 조회 실패 · issues.sh 없음에도 멈추지 않음 (#208) · 작업지시서 원문 · 인계 블록 하나만 (#229) · 메시지용 재전송 지시문 · 첫 응답 확인 · 창 잠금 · 이미 있음 → open --new 안내 · 묶음 시험 안내 (#254) · start.sh next 단계별 지시 — 4장 갱신 · 메시지 · 같은 단계 두 번 · 모르는 단계 · 작업지시서 없음 · 제목 못 찾음 (#292)
# ============================================================ handoff
t_handoff() {
  echo "[handoff] start.sh 인계 블록 (#208) — 가짜 gh · 실제 git (origin 은 같은 폴더의 bare)"
  mkrepo handoff || { bad "시험 레포 준비 실패"; return; }
  local work="$W/handoff/work" stub="$W/handoff/stub" bare="$W/handoff/origin.git"
  mkdir -p "$stub"; : "$bare"
  # WSL(리눅스)에는 cygpath 가 없다 — Git Bash 처럼 「cygpath -w」 가 역슬래시 경로를 주도록 가짜를 둔다 (#448 · start.sh winpath 사례가 두 곳에서 같게)
  command -v cygpath >/dev/null 2>&1 || printf '#!/bin/sh\n[ "$1" = -w ] && shift\nprintf "%%s\\n" "$1" | tr / "\\\\\\\\"\n' > "$stub/cygpath" && chmod +x "$stub/cygpath" 2>/dev/null
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
case "$*" in
  "auth status") exit 0 ;;
  "api repos/"*"/issues?state=open"*) echo LIST >> "$D/list.log" ;;
  "api repos/"*" --jq"*) echo write ;;
  "api user "*) echo dev1 ;;
  "issue view "*"--json state,title,assignees,milestone,body"*) [ -e "$D/failbody" ] && exit 1; echo "$3" >> "$D/views.log"
    echo OPEN; if [ -e "$D/title" ]; then cat "$D/title"; else echo "인계 시험 이슈"; fi
    [ -e "$D/noassignee" ] && echo "" || echo "dev2,dev3"
    [ -e "$D/nomilestone" ] && echo "" || echo "배포-20261215"
    cat "$D/body.md"; [ -e "$D/comments-$3.tsv" ] && { echo "@@COMMENTS@@"; cat "$D/comments-$3.tsv"; }; echo . ;;
  "issue view "*"--json body"*) [ -e "$D/failbody" ] && exit 1; echo "$3" >> "$D/rawviews.log"
    if [ -e "$D/body-$3.md" ]; then cat "$D/body-$3.md"; else cat "$D/body.md"; fi
    [ -e "$D/comments-$3.tsv" ] && { echo "@@COMMENTS@@"; cat "$D/comments-$3.tsv"; }; true ;;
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
[ "${OVERLAP_LIST_ONLY:-0}" != 1 ] || exit 0
if [ "${#files[@]}" = 0 ]; then mapfile -t files < <(git diff --name-only "origin/prod...origin/issue/$n-validate"); fi
if [ "${#files[@]}" = 0 ]; then mapfile -t files < <(grep -oE '[A-Za-z0-9_./-]+[.](java|md)' "$(dirname "$0")/../../stub/body.md" | sort -u); fi
for b in $(git for-each-ref --format='%(refname:short)' refs/remotes/origin/issue/); do
  on="$(printf '%s' "$b" | sed -E 's#^origin/issue/([0-9]+)-.*#\1#')"; [ "$on" != "$n" ] || continue
  c="$(comm -12 <(printf '%s\n' "${files[@]}" | sort -u) <(git diff --name-only "origin/prod...$b" | sort -u))"
  [ -n "$c" ] && echo "#$on ($b · 작업 중) — 겹치는 파일 $(printf '%s\n' "$c" | grep -c .)개: $(printf '%s\n' "$c" | tr '\n' ' ')"
done
[ -z "${FAKE_TRI:-}" ] || echo "같은 파일을 적은 열린 이슈 셋 이상: docs/x.md — #7 #8 #16 (안내 · 막지 않음 · 지침 3.1-3)"
exit 0
FAKE
    export PATH="$stub:$PATH" WORKTREE_DIR="$W/handoff/wt"
    local F5="$W/handoff/wt/first-5.txt"
    # first — 지시 파일 내용까지 $OUT 으로 (파일이 정본 · #382)
    first() { bash scripts/start.sh "$@" || return $?; cat "$F5"; }
    nextf() { bash scripts/start.sh next "$@" || return $?; cat "$W/handoff/wt/prompt-$1.txt"; }
    check "시작 — 첫 지시 파일 저장 · 짧은 지시 출력" 0 "이 파일을 읽고 그대로 따를 것: " "## 인계 블록" -- env FAKE_TRI=1 bash scripts/start.sh 5 validate --from abc12345
    grep -qF "알림: 같은 파일을 적은 열린 이슈 셋 이상: docs/x.md — #7 #8 #16" <<< "$OUT" && ok "(정상 #1284) 겹침 검사가 「같은 파일을 적은 열린 이슈 셋 이상」을 내면 시작 화면에도 한 줄 · 멈추지 않음(종료 0)" || bad "(#1284) 셋 이상 알림이 화면에 없음" "$OUT"
    [ "$(grep -c . "$stub/views.log" 2>/dev/null)" = 1 ] && ok "(정상 #431) 시작 한 건에 이슈 조회(gh issue view) 1번" || bad "(#431) 이슈 조회가 1번이 아님" "$(cat "$stub/views.log" 2>&1)"
    OUT="$(cat "$F5" 2>&1)"
    grep -qF "## 인계 블록 (자동 생성" <<< "$OUT" && ok "첫 지시 파일에 인계 블록 (#208)" || bad "첫 지시 파일에 인계 블록 없음" "$OUT"
    for k in "이 이슈 브랜치(issue/5-validate)만" "지시된 단계: 수정 · 로컬 커밋 · push · dev PR · dev 머지 · qa PR · prod PR" "다른 이슈의 파일 · 브랜치를 건드리지 않음" "qa · prod 머지" "쓰는 도구 · 앱의 안내와 달라도 질문 · 확인 요청 · 결과 보고는 세션 간 메시지로 원래 세션에 보낸다(자동 전달이 있어도)"; do
      grep -qF -- "$k" <<< "$OUT" && ok "첫 지시에 「$k」" || bad "첫 지시에 「$k」 없음" "$OUT"
    done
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
    # 새 댓글 알림 (#727) — 시작 · next · pr.sh · 에픽 · 스크립트 댓글 · 조회 실패 · 기준 없음 · 줄이기
    local SEEN5 CM="$stub/comments-5.tsv"
    SEEN5="$(git rev-parse --path-format=absolute --git-common-dir)/issue-seen/5"
    cmt() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$(printf '%s' "$4" | base64 | tr -d '\n')"; }   # id 날짜 작성자 본문
    [ -s "$SEEN5" ] && grep -q '^- ' "$SEEN5" && ok "(정상 #727) start — 댓글이 없으면 「- 시각」 으로 기준 기록(git 공용 폴더)" || bad "(#727) start 의 댓글 기준 기록" "$(cat "$SEEN5" 2>&1)"
    cmt c1 2099-01-01T00:00:00Z pm $'하지 말아 주세요\n둘째 줄' > "$CM"
    cmt c2 2099-01-01T01:00:00Z dev1 '작업 시작 — 브랜치 issue/5-validate' >> "$CM"
    cmt c3 2099-01-01T02:00:00Z dev1 $'2099-01-01 범위 변경\n- 사유: x' >> "$CM"
    cmt c4 2099-01-01T03:00:00Z dev1 $'원래 세션 결정 (2099-01-01 · dev): x' >> "$CM"
    cmt c5 2099-01-01T04:00:00Z dev1 $'2099-01-01 댓글 확인 — 반영함' >> "$CM"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    [ "$(head -1 <<< "$OUT")" = "🟡 새 댓글 1건 — 이슈 #5" ] && grep -qF "  - 2099-01-01 pm: 하지 말아 주세요" <<< "$OUT" && ! grep -qF "둘째 줄" <<< "$OUT" && ok "(정상 #727) next — 출력 맨 위에 「새 댓글 1건」 · 작성자 · 날짜 · 첫 줄 · 스크립트 댓글(시작 · 범위 변경 · 결정 · 댓글 확인)은 뺌" || bad "(#727) next 새 댓글" "$OUT"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    ! grep -q "새 댓글" <<< "$OUT" && ok "(정상 #727) next 를 다시 돌리면 보이지 않음(기준을 옮김)" || bad "(#727) 다시 돌렸는데 또 보임" "$OUT"
    cmt c6 2099-01-02T00:00:00Z dev1 $'PR #9 → dev\nx' >> "$CM"; cmt c7 2099-01-02T01:00:00Z dev1 $'#5 → dev 머지 (PR #9)' >> "$CM"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    ! grep -q "새 댓글" <<< "$OUT" && ok "(정상 #727) 스크립트가 남긴 댓글(PR · 머지)만 새로 달리면 알리지 않음" || bad "(#727) 스크립트 댓글을 알림" "$OUT"
    cmt c8 2099-01-03T00:00:00Z pm '다시: 이건 빼 주세요' >> "$CM"
    check "(정상 #727) pr.sh — 🟡 새 댓글 알림 · 멈추지 않음(종료 0)" 0 "🟡 새 댓글 1건 — 고치지 말고 원래 세션에 알릴 것" "" -- $PR381 --dry-run
    check "(정상 #727) pr.sh 는 기준을 옮기지 않음 — 다시 돌려도 보임" 0 "다시: 이건 빼 주세요" "" -- $PR381 --dry-run
    check "(예외 #727) 조회 실패 — 「댓글 확인 못 함」 한 줄 · 하던 일 계속" 0 "댓글 확인 못 함" "" -- bash -c "touch '$stub/failbody'; bash scripts/start.sh next 5 dev; rc=\$?; rm -f '$stub/failbody'; exit \$rc"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    grep -qF "다시: 이건 빼 주세요" <<< "$OUT" && ok "(예외 #727) 조회 실패 때 기준을 옮기지 않아 다음에 그대로 보임" || bad "(#727) 실패 뒤 기준이 옮겨짐" "$OUT"
    rm -f "$SEEN5"; cmt c9 2099-01-04T00:00:00Z pm '기준 없는 때 댓글' >> "$CM"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    grep -qF "댓글 기준 없음 — 지금부터 봄" <<< "$OUT" && ! grep -q "기준 없는 때 댓글" <<< "$OUT" && [ -s "$SEEN5" ] && ok "(예외 #727) 기준 기록이 없으면 「지금부터 봄」 으로 기록만 · 지나간 댓글을 쏟아 내지 않음" || bad "(#727) 기준 없는 이슈" "$OUT"
    for i in 1 2 3 4 5 6 7; do cmt "d$i" "2099-02-0${i}T00:00:00Z" pm "많은 댓글 $i" >> "$CM"; done
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    grep -qF "🟡 새 댓글 7건" <<< "$OUT" && grep -qF "외 2건" <<< "$OUT" && [ "$(grep -c '^  - ' <<< "$OUT")" = 5 ] && ok "(경계 #727) 많으면 5건만 보이고 「외 n건」" || bad "(#727) 많은 댓글 줄이기" "$OUT"
    # 에픽 — 에픽 줄이 있으면 에픽의 새 댓글도(에픽 기준이 없으면 이슈 기준의 날짜 뒤 것만) · 에픽이 없는 이슈는 위에서 그대로 됨
    printf '에픽: #9\n\n## 목적\nA.java 의 검증을 고친다.\n' > "$stub/body-5.md"; : > "$stub/body-9.md"; printf '## 개요\n에픽\n' > "$stub/body-9.md"
    cp "$stub/body-5.md" "$stub/body.md"
    cmt e1 2000-01-01T00:00:00Z pm '옛 에픽 댓글' > "$stub/comments-9.tsv"; cmt e2 2099-03-01T00:00:00Z pm '에픽에 단 새 댓글' >> "$stub/comments-9.tsv"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    grep -qF "🟡 새 댓글 1건 — 에픽 #9" <<< "$OUT" && grep -qF "에픽에 단 새 댓글" <<< "$OUT" && ! grep -qF "옛 에픽 댓글" <<< "$OUT" && ok "(정상 #727) 에픽에 달린 새 댓글도 next 에 보임" || bad "(#727) 에픽 새 댓글" "$OUT"
    [ "$(sed -n 2p "$SEEN5" | cut -d' ' -f1,2)" = "9 e2" ] && ok "(정상 #727) 에픽 기준은 같은 파일의 둘째 줄" || bad "(#727) 에픽 기준 줄" "$(cat "$SEEN5")"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    ! grep -q "새 댓글" <<< "$OUT" && ok "(정상 #727) 에픽 기준도 옮겨 다시 돌리면 안 보임" || bad "(#727) 에픽 기준이 안 옮겨짐" "$OUT"
    # 세션을 다시 열 때(open --new) 댓글 기준을 덮어쓰지 않는다 (#868 · 사후 검토 — 덮으면 그 사이 사람 댓글을 놓침) · 에픽 기준(둘째 줄)도 그대로
    cmt c10 2099-04-01T00:00:00Z pm '다시 열기 전에 달린 댓글' >> "$CM"; cmt e3 2099-04-01T00:00:00Z pm '다시 열기 전 에픽 댓글' >> "$stub/comments-9.tsv"
    cp "$SEEN5" "$W/handoff/seen5.bak"
    first open 5 --new >/dev/null 2>&1
    cmp -s "$SEEN5" "$W/handoff/seen5.bak" && ok "(정상 #868) open --new — 댓글 기준(이슈 · 에픽 줄)을 덮어쓰지 않음" || bad "(#868) open --new 가 기준을 덮어씀" "$(cat "$SEEN5")"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    grep -qF "다시 열기 전에 달린 댓글" <<< "$OUT" && grep -qF "다시 열기 전 에픽 댓글" <<< "$OUT" && ok "(정상 #868) open --new 뒤 next 에 그 사이 댓글이 뜸(이슈 · 에픽)" || bad "(#868) open --new 사이 댓글을 놓침" "$OUT"
    rm -f "$stub"/comments-*.tsv "$stub"/body-*.md; cp "$W/handoff/body.orig" "$stub/body.md"; bash scripts/start.sh ack 5 >/dev/null 2>&1

    # next — 단계별 지시 (#292) · 작업지시서 4장 고정 문구 + 이슈 세션에 보낼 메시지
    local HF5="$W/handoff/wt/handoff-5.md" NA
    ! grep -q "^## 3\." "$HF5" && ok "작업지시서에 3장(현재 상태)이 없음 (#441)" || bad "작업지시서에 3장이 남음 (#441)" "$(grep "^## " "$HF5")"
    sed -i "s/^## 4\. 다음 할 일/## 3. 현재 상태\n- 옛 상태 줄\n\n&/" "$HF5"   # 옛 작업지시서 모양
    check "next dev — (정상 #292) 4장이 바뀌고 메시지가 나옴" 0 "#5 이슈 세션 지시 — dev 반영" "" -- nextf 5 dev
    for k in "pr.sh issue/5-validate 5 qa\` 로 qa PR 을 올리기만" "쓰는 도구 · 앱의 안내와 달라도 질문 · 확인 요청 · 결과 보고는 세션 간 메시지로 원래 세션에 보낸다(자동 전달이 있어도)"; do
      grep -qF -- "$k" <<< "$OUT" && ok "next dev 메시지에 「$k」" || bad "next dev 메시지에 「$k」 없음" "$OUT"
    done
    # (#1356) scripts/ 를 고치지 않은 이슈의 지시는 pr.sh · conflict-merge.sh 를 원래 레포 폴더의 것으로 적는다 — 고친 이슈는 작업 폴더의 것 그대로
    local M1356; M1356="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" && pwd)"; M1356="$(cygpath -m "$M1356" 2>/dev/null || printf '%s' "$M1356")"
    grep -qF "\`bash \"$M1356/scripts\"/pr.sh issue/5-validate 5 dev --merge\`" <<< "$OUT" && grep -qF "\`bash \"$M1356/scripts\"/pr.sh issue/5-validate 5 qa\`" <<< "$OUT" && grep -qF "\`bash \"$M1356/scripts\"/conflict-merge.sh\`" <<< "$OUT" && grep -qF "작업 폴더의 scripts/ 는 갈라진 때의 옛 판일 수 있다" <<< "$OUT" \
      && ok "(경계 #1356) next dev — scripts/ 를 고치지 않은 이슈는 원래 레포 폴더의 pr.sh · conflict-merge.sh 로 적음" || bad "(#1356) next dev 의 명령이 원래 레포 폴더 경로가 아님" "$OUT"
    git branch -q issue/55-tool origin/issue/5-validate && git checkout -q issue/55-tool && echo '# x' > scripts/zz1356.sh && git add scripts/zz1356.sh && git commit -qm "#5 tool" && git push -q origin issue/55-tool 2>/dev/null; git checkout -q prod
    sed -i 's#^- 브랜치: issue/5-validate #- 브랜치: issue/55-tool #' "$HF5"
    OUT="$(nextf 5 dev 2>&1)"
    grep -qF "\`bash scripts/pr.sh issue/55-tool 5 dev --merge\`" <<< "$OUT" && ! grep -qF "$M1356/scripts\"/pr.sh" <<< "$OUT" && ok "(예외 #1356) next dev — scripts/ 를 고친 이슈는 작업 폴더의 것(bash scripts/pr.sh) 그대로" || bad "(#1356) scripts/ 를 고친 이슈의 명령 경로 이상" "$OUT"
    sed -i 's#^- 브랜치: issue/55-tool #- 브랜치: issue/5-validate #' "$HF5"; git push -q origin --delete issue/55-tool 2>/dev/null; git branch -q -D issue/55-tool; git fetch -q --prune origin 2>/dev/null
    OUT="$(nextf 5 dev 2>&1)"
    grep -qF "물은 것에 걸린 부분은 답을 받을 때까지 고치지 않는다" <<< "$OUT" && ! grep -qF "중간 보고 없음" <<< "$OUT" && grep -qF "질문은 작업 중에도 원래 세션에 보낸다" <<< "$OUT" && ok "(#558) next dev 메시지 — 작업 중 질문 · 「중간 보고 없음」 없음" || bad "(#558) next dev 의 작업 중 질문 문장" "$OUT"
    grep -qF "작업 중에도 원래 세션에 자기 의견을 붙여 묻는다. 물은 것에 걸린 부분은 답을 받을 때까지 고치지 않는다" "$F5" && grep -qF "「지우거나 합친 것(전 · 후 문장)」" "$F5" && ok "(#558) 첫 지시 — 작업 중 질문 · 보고 두 칸" || bad "(#558) 첫 지시의 문장 없음" "$(cat "$F5")"
    OUT="$(bash scripts/start.sh next 5 dev 2>&1)"
    grep -qxF "### 🟧 [#5 이슈에게 보냄]" <<< "$OUT" && grep -qxF "dev 반영 — dev PR · dev 머지 · qa PR 지시" <<< "$OUT" && ok "(#558) next 출력에 🟧 제목줄 · 요지" || bad "(#558) next 출력에 🟧 제목줄 없음" "$OUT"
    OUT="$(nextf 5 dev 2>&1)"
    grep -qF "## 인계 블록 (자동 생성" "$HF5" && grep -qF "## 5. 이 문서 갱신" "$HF5" && grep -qF "## 6. 병렬 후보" "$HF5" && ok "next — 4장 밖(인계 블록 · 5 · 6장)은 그대로" || bad "4장 밖이 바뀜" "$(cat "$HF5")"
    ! grep -qE "^## 3\.|옛 상태 줄" "$HF5" && ok "next — 옛 작업지시서의 3장만 걷어 냄 (#441)" || bad "next — 옛 3장이 남음 (#441)" "$(cat "$HF5")"
    # 결정 댓글 (#306) — --note 가 있으면 이슈 댓글 · 없으면 없음 · 실패는 경고만 · 같은 note 두 번이면 댓글 두 번
    rm -f "$stub/comments.log"
    check "next --note — (정상 #306) 이슈 댓글을 남김" 0 "이슈 #5 댓글 남김" "" -- bash scripts/start.sh next 5 dev --note "제목은 100자"
    rm -f "$stub/comments.log"
    check "next — (예외 #306) --note 없으면 댓글 없음" 0 "#5 이슈 세션 지시 — dev 반영" "" -- nextf 5 dev
    [ ! -e "$stub/comments.log" ] && ok "--note 없음 — 댓글 호출 없음" || bad "--note 없는데 댓글이 남음" "$(cat "$stub/comments.log")"
    # 「원래 세션 확인」 첫 줄 (#382)
    local today line; today="$(date +%F)"
    msg1() { bash scripts/start.sh next 5 dev "$@" 2>/dev/null | awk 'f { print; exit } /^-{20,}$/ { f = 1 }'; }
    line="$(msg1 --note "X" --by human)"
    [ "$line" = "원래 세션 확인($today · 사람 확인): X" ] && grep -qxF "$line" "$HF5" && ok "next --by human — 메시지 첫 줄 · 4장에 사람 확인 줄 (#382)" || bad "next --by human 첫 줄" "$line"
    line="$(msg1 --note "X")"
    [ "$line" = "원래 세션 확인($today): X" ] && grep -qxF "$line" "$HF5" && ok "next --note — --by 없으면 원래 세션 확인 줄 (#382)" || bad "next --note 첫 줄" "$line"
    line="$(msg1)"
    [[ "$line" == "#5 이슈 세션 지시 — dev 반영 — dev PR · dev 머지 · qa PR · 이 파일을 읽고 그대로 따를 것: "* ]] && ! grep -qF "원래 세션 확인(" <(sed -n '/^## 4\./,/^## 5\./p' "$HF5") && ok "next — --note 없으면 확인 줄 없음 (#382)" || bad "--note 없는데 첫 줄이 다름" "$line"
    # --msg-only · --note-file (#668)
    local nf="$W/handoff/note.txt" mo
    mo="$(bash scripts/start.sh next 5 dev --note "Y" --msg-only 2>/dev/null)"
    [ "$(head -1 <<< "$mo")" = "원래 세션 확인($today): Y" ] && [ "$(printf '%s\n' "$mo" | wc -l)" = 2 ] && grep -qxF "원래 세션 확인($today): Y" "$HF5" && ok "next --msg-only — 보낼 메시지(확인 줄 + 지시 줄)만 · 4장은 그대로 갱신 (#668)" || bad "--msg-only 출력이 다름" "$mo"
    mo="$(bash scripts/start.sh next 5 dev --msg-only 2>/dev/null)"
    [ "$(printf '%s\n' "$mo" | wc -l)" = 1 ] && [[ "$mo" == "#5 이슈 세션 지시 — dev 반영 — dev PR · dev 머지 · qa PR · 이 파일을 읽고 그대로 따를 것: "* ]] && ! grep -qF -- "-----" <<< "$mo" && ok "next --msg-only — note 없으면 지시 한 줄만" || bad "--msg-only(note 없음)" "$mo"
    check "next --msg-only — next 밖에서는 거절" 2 "next 에만" "" -- bash scripts/start.sh 5 x --msg-only
    printf '짧은 결정\n두 번째 줄\n' > "$nf"; rm -f "$stub/comments.log"
    mo="$(bash scripts/start.sh next 5 dev --note-file "$nf" --msg-only 2>/dev/null)"
    [ "$(head -1 <<< "$mo")" = "원래 세션 확인($today): 짧은 결정 두 번째 줄" ] && ok "next --note-file — 400자 이하면 --note 와 같음 (#668)" || bad "--note-file 짧은 경우" "$mo"
    grep -qF "짧은 결정 두 번째 줄" "$stub/comments.log" && ok "next --note-file — 짧으면 댓글도 --note 와 같음" || bad "짧은 --note-file 댓글" "$(cat "$stub/comments.log")"
    { echo "요약 한 줄"; for i in $(seq 1 60); do echo "자세한 결정 내용 줄 $i 입니다 입니다"; done; } > "$nf"; rm -f "$stub/comments.log"
    mo="$(bash scripts/start.sh next 5 dev --note-file "$nf" --msg-only 2>/dev/null)"
    [ "$(head -1 <<< "$mo")" = "원래 세션 확인($today): 요약 한 줄 (전문은 지시 파일 4장)" ] && ! grep -qF "줄 30" <<< "$mo" && ok "next --note-file — 400자 초과면 첫 줄 요약만 메시지에 (#668)" || bad "--note-file 긴 경우 메시지" "$mo"
    grep -qF "자세한 결정 내용 줄 60" "$stub/comments.log" && grep -qF "요약 한 줄" "$stub/comments.log" && ok "next --note-file — 전문은 이슈 댓글에" || bad "긴 --note-file 댓글에 전문 없음" "$(cat "$stub/comments.log")"
    # 긴 결정은 지시 파일에 전문 그대로 (#1491)
    { echo "요약 두 문단"; echo; echo "## 둘째 문단 제목"; for i in $(seq 1 20); do echo "  결정 $i — 시험 결과를 본 뒤 qa PR 을 올린다"; done; } > "$nf"
    mo="$(bash scripts/start.sh next 5 dev --note-file "$nf" --msg-only 2>/dev/null)"
    local PF5="${HF5%/*}/prompt-5.txt"
    [ "$(grep -xFf <(grep . "$nf") "$PF5" | wc -l)" = "$(grep -c . "$nf")" ] && ok "(정상 #1491) 400자 초과 --note-file — 지시 파일에 전문이 줄 그대로" || bad "(#1491) 지시 파일에 전문 없음" "$(cat "$PF5")"
    [ "$(grep -A1 -xF "$(tail -1 "$nf")" "$PF5" | tail -1)" = "--- 전문 끝 · 아래는 이 단계의 고정 지시 ---" ] && ok "(#1491) 지시 파일 — 전문 바로 뒤에 구분 한 줄" || bad "(#1491) 전문 끝 구분 없음" "$(cat "$PF5")"
    grep -qxF "> ## 둘째 문단 제목" "$HF5" && grep -qxF ">   결정 20 — 시험 결과를 본 뒤 qa PR 을 올린다" "$HF5" && ok "(#1491) 작업지시서 4장에는 줄마다 「> 」" || bad "(#1491) 4장에 전문 없음" "$(cat "$HF5")"
    bash scripts/start.sh next 5 dev >/dev/null 2>&1
    ! grep -qF "둘째 문단" "$HF5" && ! grep -qF "둘째 문단" "$PF5" && [ "$(grep -c '^## 5\. ' "$HF5")" = 1 ] && ok "(#1491) 「## 」 줄이 든 전문 뒤의 next 도 4장이 통째로 바뀜" || bad "(#1491) 앞 전문이 남음" "$(cat "$HF5")"
    printf '%0500d\n' 0 > "$nf"
    check "next --note-file — 첫 줄 요약도 400자를 넘으면 거절" 2 "첫 줄 요약도 400자를 넘습니다" "" -- bash scripts/start.sh next 5 dev --note-file "$nf"
    check "next — --note 와 --note-file 은 같이 못 씀" 2 "같이 쓰지 않습니다" "" -- bash scripts/start.sh next 5 dev --note a --note-file "$nf"
    check "next --note — 400자 초과 안내에 --note-file 언급" 2 "--note-file" "" -- bash scripts/start.sh next 5 dev --note "$(printf '%0500d' 0)"
    bash scripts/start.sh next 5 close >/dev/null 2>&1   # 아래 #292 시험은 close 문구가 들어 있는 상태에서 시작
    grep -qF -- "- 첫 보고 전에 볼 것(앱 이슈" "$F5" && ok "(정상 #1291) 앱 파일을 적은 이슈의 첫 지시에 「첫 보고 전에 볼 것」 한 줄" || bad "(#1291) 앱 이슈 첫 지시에 볼 것 줄 없음" "$(head -8 "$F5" 2>&1)"
    # 예외 — 모르는 단계 · 작업지시서 없음 · 제목 못 찾음은 바꾸지 않고 멈춤
    check "next — (예외 #292) 모르는 단계는 거절" 2 "모르는 단계: zzz" "" -- bash scripts/start.sh next 5 zzz
    check "next — (예외 #292) 작업지시서가 없으면 멈춤" 2 "작업지시서가 없습니다" "" -- bash scripts/start.sh next 99 dev
    sed -i 's/^## 4\. 다음 할 일/## 4 다음 할 일/' "$HF5"; NA="$(cat "$HF5")"   # 거절 실행 전 내용 (#334 — 전후 비교)
    check "next — (예외 #292) 4장 제목을 못 찾으면 멈춤" 2 "제목을 하나만 찾지 못했습니다" "" -- bash scripts/start.sh next 5 dev
    [ "$NA" = "$(cat "$HF5")" ] && ok "(예외 #292) 제목을 못 찾으면 작업지시서를 바꾸지 않음 (거절 실행 전후 내용이 같음 · #334)" || bad "(예외 #292) 제목을 못 찾았는데 파일이 바뀜" "$(diff <(printf '%s' "$NA") "$HF5" | head -5)"
    sed -i 's/^## 4 다음 할 일/## 4. 다음 할 일/' "$HF5"
    # AI 도구 변경 (#327 · 지침 3.4-7) — dev · close 단계 문구가 qa+prod · tool-done 으로 바뀜 (일반 이슈 #5 는 위에서 그대로)
    git checkout -q -b issue/56-tools origin/prod && echo "// d" >> docs/a.md && git commit -qam "#56 문서" && git push -q origin issue/56-tools 2>/dev/null; git checkout -q prod
    sed 's#issue/5-validate#issue/56-tools#g' "$HF5" > "$W/handoff/wt/handoff-56.md"
    check "next dev — (정상 #327) AI 도구 변경이면 qa+prod 로 올리기 · --tests 안 씀 (#334)" 0 "pr.sh issue/56-tools 56 qa+prod" "--tests" -- nextf 56 dev
    check "next dev — (회귀 #327) 일반 이슈는 qa 만(qa+prod · tool-done 문구 없음)" 0 "pr.sh issue/5-validate 5 qa\` 로 qa PR 을 올리기만" "qa+prod" -- nextf 5 dev
    # 마치는 순서 (#1291 · 지침 3.14-9) — AI 도구 변경도 「이슈 세션 닫기 → issues.sh finish」 · 일반 이슈 문구에는 finish 없음
    check "next close — (정상 #1291) AI 도구 변경은 세션을 닫은 뒤 issues.sh finish" 0 "이 세션을 닫은 뒤 \`issues.sh finish 56\`" "tool-done" -- nextf 56 close
    check "next close — (회귀 #1291) 일반 이슈는 세션 닫기만(finish 없음)" 0 "완료 조건을 체크하고 이 세션을 닫는다" "issues.sh finish" -- nextf 5 close
    # 앱 이슈 첫 지시 한 줄 (#1291) — 본문 「영향 범위」에 AI 도구 파일만 적혔으면 없음 · 경로를 안 적었으면 넣음
    cp "$stub/body.md" "$stub/body.keep"
    printf '## 목적\n도구를 고친다.\n\n## 영향 범위\n도구 — `scripts/start.sh` · `docs/guide/a.md`. 앱 변경 없음\n' > "$stub/body.md"
    OUT="$(bash scripts/start.sh open 56 --new 2>&1; cat "$W/handoff/wt/first-56.txt" 2>&1)"
    grep -qF "## 인계 블록" <<< "$OUT" && ! grep -qF "첫 보고 전에 볼 것" <<< "$OUT" && ok "(정상 #1291) AI 도구 파일만 적은 이슈의 첫 지시에는 볼 것 줄 없음" || bad "(#1291) 도구 이슈 첫 지시에 볼 것 줄이 있거나 첫 지시가 없음" "$OUT"
    printf '## 목적\n무엇인가 고친다.\n\n## 영향 범위\n아직 모름\n' > "$stub/body.md"
    OUT="$(bash scripts/start.sh open 56 --new 2>&1; cat "$W/handoff/wt/first-56.txt" 2>&1)"
    grep -qF -- "- 첫 보고 전에 볼 것(앱 이슈" <<< "$OUT" && ok "(경계 #1291) 영향 범위에 경로가 없으면 볼 것 줄을 넣음(앱 이슈에서 빠지지 않게)" || bad "(#1291) 경로 없는 이슈 첫 지시에 볼 것 줄 없음" "$OUT"
    mv "$stub/body.keep" "$stub/body.md"
    # open --new — 작업 폴더 · 작업지시서가 이미 있어도 진행 단계 · 기준 커밋을 채움 (#382 회귀)
    check "open --new — (회귀 #382) 진행 단계 「작업 중」 · 실제 기준 커밋" 0 "진행 단계 작업 중 (브랜치 있음) · 브랜치 issue/5-validate (origin/prod @ $(git merge-base issue/5-validate origin/prod | cut -c1-9))" "" -- first open 5 --new
    # 이미 시작한 이슈 (#254) — 종료 1 그대로 · open --new 안내
    check "이미 있음(원격 브랜치) — (회귀 #254) 멈추고 open 5 --new 안내" 1 "bash scripts/start.sh open 5 --new" "" -- bash scripts/start.sh 5 validate --from abc12345
    mkdir -p "$W/handoff/wt/6"
    check "이미 있음(작업 폴더) — 멈추고 open 6 --new 안내" 1 "bash scripts/start.sh open 6 --new" "" -- bash scripts/start.sh 6 other --from abc12345
    rmdir "$W/handoff/wt/6"
    # 이어 쌓기 (#1141) — --on 은 본문 「선행:」 에 적힌 이슈의 브랜치에서 시작 · 켜지 않으면 지금처럼 origin/prod
    printf '## 목적\n선행 있음\n\n선행: #7\n' > "$stub/body-15.md"; printf '## 목적\n선행 없음\n' > "$stub/body-16.md"; printf '## 목적\n선행 둘\n\n선행: #7 #28\n' > "$stub/body-17.md"
    ( cd "$work" && git checkout -q -b issue/28-two origin/prod && echo "// two" >> docs/a.md && git commit -qam "#28 two" && git push -q origin issue/28-two 2>/dev/null; git checkout -q prod )
    check "--on — 본문 「선행:」 에 없는 이슈는 거부" 2 "「선행:」 줄에 없습니다" "" -- bash scripts/start.sh 16 nopre --on 7 --from abc12345
    check "--on — 선행 브랜치 위에서 시작(dry-run)" 0 "← origin/issue/7-other" "origin/prod @" -- bash scripts/start.sh 15 stackon --on 7 --dry-run --from abc12345
    check "--on 없이 시작하면 지금처럼 origin/prod" 0 "← origin/prod @" "이어 쌓기" -- bash scripts/start.sh 16 nopre --dry-run --from abc12345
    check "--on — new 에는 쓰지 않음" 2 "번호로 시작할 때만" "" -- bash scripts/start.sh new x --on 7 --title t --body-file "$stub/body.md" --assignee none --epic none
    check "--on — 실제 시작: 선행 브랜치 위 · 이슈 번호 커밋은 아직 없음" 0 "이어 쌓기: 선행 #7" "" -- bash scripts/start.sh 15 stackon --on 7 --from abc12345
    ! grep -qF "알림: 같은 파일을 적은" <<< "$OUT" && ok "(경계 #1284) 겹침 검사에 그 줄이 없으면 시작 화면 알림도 없음" || bad "(#1284) 없는데 알림이 뜸" "$OUT"
    [ "$(git -C "$W/handoff/wt/15" rev-parse HEAD)" = "$(git rev-parse origin/issue/7-other)" ] && ok "--on — 새 브랜치가 선행 브랜치 끝에서 시작" || bad "--on — 시작점이 선행 브랜치 끝이 아님"
    check "--on — 선행이 둘이면 나머지는 「#17 선행 #28 받음」 머지" 0 "이어 쌓기: 선행 #7 #28" "" -- bash scripts/start.sh 17 stacktwo --on 7,28 --from abc12345
    [ "$(git -C "$W/handoff/wt/17" log -1 --format=%s)" = "#17 선행 #28 받음" ] && ok "--on — 둘째 선행을 머지로 받음" || bad "--on — 머지 커밋이 없음" "$(git -C "$W/handoff/wt/17" log -2 --format=%s)"
    # 둘째 선행을 받다 충돌 — 만든 작업 폴더 · 로컬 브랜치를 정리하고 멈춤 · 선행 브랜치가 여럿이면 목록과 함께 멈춤
    printf '## 목적\n충돌\n\n선행: #7 #29\n' > "$stub/body-18.md"; printf '## 목적\n여럿\n\n선행: #30\n' > "$stub/body-19.md"
    ( cd "$work" && git checkout -q -b issue/29-conf origin/prod && echo "// conflict" >> backend/src/main/java/A.java && git commit -qam "#29 conf" && git push -q origin issue/29-conf 2>/dev/null
      git checkout -q -b issue/30-a origin/prod && echo "// a" >> docs/a.md && git commit -qam "#30 a" && git push -q origin issue/30-a 2>/dev/null
      git checkout -q -b issue/30-b origin/prod && echo "// b" >> docs/a.md && git commit -qam "#30 b" && git push -q origin issue/30-b 2>/dev/null; git checkout -q prod )
    check "--on — 둘째 선행 머지가 충돌 → 멈춤 · 이유 안내" 1 "충돌" "" -- bash scripts/start.sh 18 stackconf --on 7,29 --from abc12345
    [ ! -e "$W/handoff/wt/18" ] && ok "--on 충돌 — 만든 작업 폴더를 지움" || bad "--on 충돌 — 작업 폴더가 남음"
    [ -z "$(git branch --list 'issue/18-*')" ] && ok "--on 충돌 — 로컬 브랜치도 지움" || bad "--on 충돌 — 로컬 브랜치가 남음" "$(git branch --list 'issue/18-*')"
    check "--on — 선행 브랜치가 여럿이면 멈춤 · 목록" 2 "issue/30-a" "" -- bash scripts/start.sh 19 stackmany --on 30 --from abc12345
    [ ! -e "$W/handoff/wt/19" ] && ok "--on 여러 브랜치 — 작업 폴더를 만들지 않음" || bad "--on 여러 브랜치 — 작업 폴더가 생김"
    # prod 커밋을 못 읽으면 「확인하지 못함」 · 멈추지 않음 — origin/prod 를 잠시 지우고 fetch 도 실패하게
    local psha ourl; psha="$(git rev-parse origin/prod)"; ourl="$(git remote get-url origin)"
    git update-ref -d refs/remotes/origin/prod; git remote set-url origin "$W/handoff/없는-origin.git"
    check "open --new — (회귀 #254) prod 커밋을 못 읽으면 「지침 기준: prod 확인하지 못함」 · 멈추지 않음" 0 "- 지침 기준: prod 확인하지 못함 · 읽을 파일: AGENTS" "" -- first open 5 --new
    git remote set-url origin "$ourl"; git update-ref refs/remotes/origin/prod "$psha"
    # 원래 레포 폴더가 prod 가 아니면 첫 지시 「지침 기준」에 실제 브랜치 · 경고 (#442 · #277) — prod 면 경고 없음
    check "open --new — (#442) 원래 레포 폴더가 prod 면 「지침 기준」에 경고 없음" 0 "- 지침 기준: prod $(git rev-parse --short=7 origin/prod) · 읽을 파일" "⚠ 원래 레포 폴더는" -- first open 5 --new
    git checkout -q issue/7-other
    check "open --new — (#442) 원래 레포 폴더가 prod 가 아니면 「지침 기준」에 실제 브랜치 · 경고" 0 "⚠ 원래 레포 폴더는 issue/7-other @ $(git rev-parse --short=7 HEAD) — prod 최신이 아니라" "" -- first open 5 --new
    git checkout -q prod
    touch "$stub/failbody"
    check "GitHub 조회 실패 — (회귀 #208) 멈추지 않고 「확인하지 못함」" 0 "## 이슈 본문 (원문) — 확인하지 못함" "" -- first open 5 --new
    rm -f "$stub/failbody"
    # PC 별 로컬 설정 local.env (#291) — 임시 폴더(WORKTREE_DIR)에만 만든다 · 실제 ax-wt/local.env 는 건드리지 않음
    local LE="$W/handoff/wt/local.env" o1 o2 o3 o4 baseline
    baseline="$(first open 5 --new 2>&1)"
    printf 'ORIGIN_SESSION=sess-local1
ISSUE_SESSION_OPEN=app
ISSUE_SESSION_MODEL=model-x
' > "$LE"
    o1="$(first open 5 --new 2>&1)"
    grep -qE '^세션을 옮길 작업 폴더 \(이 표기 그대로\): .*\\' <<< "$o1" && ! grep -q '/' <<< "$(grep -E '^세션을 옮길 작업 폴더' <<< "$o1")" && grep -qE '^세션 열 폴더: ' <<< "$o1" && ok "(정상 #310 · #367) app 이면 「세션 열 폴더」 · 역슬래시 「세션을 옮길 작업 폴더」 줄(open --new)" || bad "(정상 #310 · #367) app 폴더 줄 없음 · 슬래시 섞임" "$(grep '폴더' <<< "$o1")"
    grep -qF "[첫 단계 — 작업 폴더로 이동 (지침 3.16-2)]" <<< "$o1" && grep -qF "[첫 단계 — 작업 폴더로 이동 (지침 3.16-2)]" <<< "$baseline" && ok "(정상 #367) 첫 지시 맨 앞에 이동 단계 — app · local.env 없음 둘 다(open --new)" || bad "(정상 #367) 첫 지시에 이동 단계 없음" "$o1"
    [ "$(cat "$F5" | grep -n -e '첫 단계 — 작업 폴더로 이동' -e '^작업 폴더: ' | head -1 | grep -c '첫 단계')" = 1 ] && ok "(경계 #367) 이동 단계가 「작업 폴더:」 줄보다 앞" || bad "(경계 #367) 이동 단계가 맨 앞이 아님" "$(printf '%s\n' "$o1" | head -4)"
    grep -qF "「#5 이동 대기 — 계속 다시」" <<< "$o1" && ok "(회귀 #550) 첫 지시에 pwd 가 작업 폴더가 아니면 이동 대기 보고" || bad "(회귀 #550) 이동 대기 안내 없음" "$o1"
    grep -qE 'cd "[^"\\]+" 를 한 뒤 \*\*다음 명령에서\*\* pwd' <<< "$o1" && grep -qF "「#5 이동 대기 — 계속 다시」" <<< "$o1" && ok "(회귀 #943) pwd 가 작업 폴더가 아니면 먼저 cd(슬래시 · 따옴표 경로) → 다음 명령에서 pwd 확인 → 그래도 아니면 이동 대기" || bad "(회귀 #943) cd 후 재확인 문구 · 슬래시 경로 없음" "$(grep -F '첫 단계' <<< "$o1")"
    grep -qF "AI 도구의 기억(메모)은 읽지 않는다" <<< "$o1" &&ok "(정상 #367) 첫 지시에 기억(메모) 안 읽음 한 줄" || bad "(정상 #367) 메모 안내 없음" "$o1"
    grep -qF "원래 세션용 기억이 자동으로 보여도 따르지 않는다" <<< "$o1" && ok "(정상 #973) 첫 지시에 보여도 따르지 않음 한 줄" || bad "(정상 #973) 보여도 따르지 않음 안내 없음" "$o1"
    rm -f "$LE"
    # 원래 세션 ID 우선순위 · 작업지시서 갱신 (#434) — --from > 작업지시서 2장 > local.env
    local H5="$W/handoff/wt/handoff-5.md" o
    printf 'ORIGIN_SESSION=sess-local1\n' > "$LE"
    o="$(first open 5 --new 2>&1)"
    grep -qx -- '- 원래 세션 ID: abc12345' "$H5" && grep -qx '원래 세션 ID: abc12345' <<< "$o" && ok "(정상 #434) --from 없으면 작업지시서 ID 가 local.env 보다 먼저" || bad "(#434) 작업지시서 ID 우선 아님" "$o"
    o="$(nextf 5 dev 2>&1)"
    grep -qF "원래 세션(abc12345)" <<< "$o" && ok "(정상 #434) next 도 작업지시서 ID 가 먼저" || bad "(#434) next 의 ID" "$o"
    o="$(first open 5 --new --from sess-new99 2>&1)"
    grep -qx -- '- 원래 세션 ID: sess-new99' "$H5" && ! grep -q '원래 세션 ID: abc12345' <<< "$o" && ok "(회귀 #434) --from 이 다르면 작업지시서 2장 · 첫 지시가 같은 새 ID" || bad "(#434) --from 이 작업지시서에 반영 안 됨" "$o"
    rm -f "$LE"
    # open --new — 작업지시서의 옛 제목 · 목적 줄을 이슈에서 다시 읽어 바꿈 (#434)
    sed -i 's/^# 작업지시서 — .*/# 작업지시서 — 이슈 #5 옛 제목/; s/^- 목적: .*/- 목적: #5 옛 제목/' "$H5"
    bash scripts/start.sh open 5 --new >/dev/null 2>&1
    grep -qx '# 작업지시서 — 이슈 #5 인계 시험 이슈' "$H5" && grep -qx -- '- 목적: #5 인계 시험 이슈 — A.java 의 검증을 고친다.' "$H5" && ok "(회귀 #434) open --new — 작업지시서 제목 · 목적 줄 갱신" || bad "(#434) 옛 제목이 남음" "$(head -20 "$H5")"
    # 제목을 「 」 · & · \\ 가 든 긴 제목으로 바꾼 뒤 open --new — 작업지시서 제목 · 목적이 새 제목 · 세션 이름에 닫히지 않은 「 없음 (#621 · 재현 안 됨 확인용 회귀)
    echo '숫자 자리에 다른 값이 오면 400 「요청 값이 & 숫자가 아님」 \1 으로' > "$stub/title"
    o="$(bash scripts/start.sh open 5 --new 2>&1)"
    grep -qxF '# 작업지시서 — 이슈 #5 숫자 자리에 다른 값이 오면 400 「요청 값이 & 숫자가 아님」 \1 으로' "$H5" && grep -qF -- '- 목적: #5 숫자 자리에 다른 값이 오면 400 「요청 값이 & 숫자가 아님」 \1 으로 — ' "$H5" && ok "(회귀 #621) 특수문자 든 새 제목 — open --new 가 작업지시서 제목 · 목적에 그대로" || bad "(#621) 새 제목이 작업지시서에 그대로 안 들어감" "$(head -3 "$H5"; grep -n '^- 목적' "$H5")"
    grep -qF '세션 이름 「issue-5 숫자 자리에 다른 값이 오면 400」' <<< "$o" && ok "(정상 #621) 30자 넘는 제목 — 닫히지 않은 「 앞에서 잘라 세션 이름에 「 가 안 남음" || bad "(#621) 세션 이름에 닫히지 않은 「 가 남음" "$(grep '세션 이름' <<< "$o")"
    rm -f "$stub/title"
    bash scripts/start.sh open 5 --new >/dev/null 2>&1
    # 작업 폴더 위치에 다른 레포의 작업 폴더 (#434)
    git init -q "$W/handoff/wt/99" && git -C "$W/handoff/wt/99" remote add origin https://github.com/test/other.git
    check "다른 레포의 작업 폴더가 있으면 멈춤 (#434)" 1 "다른 레포의 작업 폴더" "" -- bash scripts/start.sh open 5
    rm -rf "$W/handoff/wt/99"
    check "다른 레포 폴더를 치우면 진행 (#434)" 0 "이어서 할 지시" "다른 레포" -- bash scripts/start.sh open 5
    # 작업 폴더 자리 자동 인식 (#471) — WORKTREE_DIR > git config ax.worktreeDir > 기존 이슈 작업 폴더 > ../ax-wt · 원래 레포 폴더에서
    local M471 B471 n471; M471="$(pwd)"; B471="$(cd "$W/handoff/wt" && pwd)"
    base471() { ( . scripts/gh-lib.sh >/dev/null 2>&1; env_u="$1"; [ -z "$env_u" ] || export WORKTREE_DIR="$env_u"; [ -n "$env_u" ] || unset WORKTREE_DIR; gh_wt_base "$M471" ); }
    [ "$(git config --get ax.worktreeDir | xargs -I{} sh -c 'cd "{}" && pwd')" = "$B471" ] && ok "(정상 #471) start — 작업 폴더를 만들며 ax.worktreeDir 저장" || bad "(#471) 설정 저장 안 됨" "$(git config --get ax.worktreeDir)"
    git config --unset ax.worktreeDir
    [ "$(base471 "")" = "$B471" ] && ok "(정상 #471) WORKTREE_DIR · 설정 없이 기존 작업 폴더에서 역추적" || bad "(#471) 역추적 실패" "$(base471 "" 2>&1)"
    check "(정상 #471) WORKTREE_DIR 없이 open — 이 레포의 작업 폴더를 씀" 0 "이어서 할 지시" "작업 폴더를 다시 만들었습니다" -- env -u WORKTREE_DIR bash scripts/start.sh open 5
    git worktree add -q -b issue/77-other "$W/handoff/wt2/77" prod
    check "(예외 #471) 역추적 자리가 둘이면 고르지 않고 멈춤" 1 "둘 이상" "" -- env -u WORKTREE_DIR bash scripts/start.sh open 5
    git config ax.worktreeDir "$B471"
    [ "$(base471 "")" = "$B471" ] && [ "$(base471 /x/y)" = /x/y ] && ok "(경계 #471) 설정이 역추적보다 · WORKTREE_DIR 가 설정보다 먼저" || bad "(#471) 우선순위 이상" "$(base471 "" 2>&1)"
    git worktree remove "$W/handoff/wt2/77"; git branch -q -D issue/77-other
    # prod 맞춤 실패 원인 (#471)
    n471="$(git commit-tree -m "#471 up" -p origin/prod "$( { git ls-tree origin/prod; printf '100644 blob %s\tblocker-471.txt\n' "$(echo up | git hash-object -w --stdin)"; } | git mktree)")"
    git push -q origin "$n471:refs/heads/prod" 2>/dev/null; echo mine > blocker-471.txt
    check "(예외 #471) prod 맞춤 실패 — 막는 파일 · git 오류 출력" 0 "blocker-471.txt" "" -- bash scripts/start.sh open 5
    grep -qF "맞추지 못했습니다" <<< "$OUT" && grep -qiF "untracked working tree files" <<< "$OUT" && ok "(예외 #471) git 오류 원문이 보임" || bad "(#471) git 오류 없음" "$OUT"
    rm -f blocker-471.txt
    # 여러 건 동시 시작 (#382) — 하나(이미 있는 #5)가 실패해도 나머지는 결과 · 파일
    : > "$stub/list.log"
    check "여러 건 — 하나가 실패해도 나머지 진행 · 결과 표시 (종료 1)" 1 "#5 실패" "" -- bash scripts/start.sh 5 validate 8 eight 9 nine --from abc12345
    grep -qF "#8 성공 · 첫 지시 파일" <<< "$OUT" && grep -qF "#9 성공 · 첫 지시 파일" <<< "$OUT" && [ -s "$W/handoff/wt/first-8.txt" ] && [ -s "$W/handoff/wt/first-9.txt" ] \
      && [ "$(git -C "$W/handoff/wt/8" rev-parse --abbrev-ref '@{u}' 2>/dev/null)" = origin/issue/8-eight ] && [ "$(git -C "$W/handoff/wt/9" branch --show-current)" = issue/9-nine ] \
      && ok "여러 건 — 성공한 건은 작업 폴더 · 업스트림 · 첫 지시 파일" || bad "여러 건 결과 이상" "$OUT"
    [ "$(grep -c . "$stub/list.log")" = 1 ] && ok "(정상 #474) 여러 건 — 겹침용 열린 이슈 목록은 한 번만 받음" || bad "(#474) 목록 조회 횟수 이상" "$(cat "$stub/list.log")"
    # (#977) worktree 만들기 · git 설정 · push 는 여러 건이어도 차례로 — 그 명령이 실행되는 순간 잠금이 잡혀 있는지를 git 대역이 기록한다(push 가 잠금 밖이면 「잠금없음」이 남음)
    local LK977 GS977 REAL977; LK977="$(git rev-parse --path-format=absolute --git-common-dir)/start-batch.lock"; GS977="$W/handoff/gitshim"; REAL977="$(command -v git)"
    mkdir -p "$GS977"; : > "$W/handoff/shim.log"
    cat > "$GS977/git" <<SHIM
#!/bin/sh
st() { if [ -d "$LK977" ]; then echo "\$1 잠금" >> "$W/handoff/shim.log"; else echo "\$1 잠금없음" >> "$W/handoff/shim.log"; fi; }
case " \$* " in
  *" worktree add "*) st worktree ;;
  *" push "*) st push ;;
  *" --set-upstream-to"*) st upstream ;;
esac
exec "$REAL977" "\$@"
SHIM
    chmod +x "$GS977/git"
    PATH="$GS977:$PATH" START_BATCH=1 START_GH_OK=1 NO_FETCH=1 bash scripts/start.sh 10 ten --from abc12345 > "$W/handoff/lock10.out" 2>&1
    [ "$(sort -u "$W/handoff/shim.log" | tr '\n' ' ')" = "push 잠금 upstream 잠금 worktree 잠금 " ] && [ ! -d "$LK977" ] && ok "(정상 #977) worktree add · push · 업스트림 설정이 모두 잠금 안에서 실행되고 끝나면 잠금이 풀림" || bad "(#977) 잠금 밖에서 실행된 명령이 있음" "$(cat "$W/handoff/shim.log"; tail -3 "$W/handoff/lock10.out")"
    mv scripts/issues.sh "$W/handoff/issues.sh.bak"
    check "issues.sh 가 없으면 — (회귀 #208) 겹침만 「확인하지 못함」 · 멈추지 않음" 0 "scripts/issues.sh 가 이 브랜치에 없음" "" -- first open 5 --new
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/handoff/pass"
  ) || { bad "시작 인계 블록"; return; }
  PASS="$(cat "$W/handoff/pass")"
}

bundle_handoff() { before=$FAIL; t_handoff; }
