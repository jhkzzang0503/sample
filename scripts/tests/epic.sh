# 시험 묶음 epic — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh epic 으로
# shellcheck shell=bash
# 묶음순서: 95
# 설명: epic.sh — list · show · gather(진행 댓글 빼기 · 읽지 못함) · new(틀 확인) · link(닫힌 이슈 · 이미 다른 에픽 · 에픽끼리 · 서비스 연결 실패 · 끝난 일에 있는 열린 이슈 · 채우기) · add(--by human) · done · move(--by human · 중간 실패) · check(다섯 어긋남) · close(릴리스 담당만 · 열린 하위) · gh-lib 의 body_hash 가 「에픽:」 줄을 무시 (#724 · #725)
# ============================================================ epic
# 가짜 gh — 이슈 · 본문 · 댓글을 파일로 흉내 낸다 (쓰기는 파일을 바꾸고 log 에 남김)
mkepic_stub() {   # mkepic_stub <폴더>
  local stub="$1"; mkdir -p "$stub"
  cat > "$stub/gh" <<'STUB'
#!/usr/bin/env bash
D="$(dirname "$0")"
echo "$*" >> "$D/calls"
case "$1 $2" in
  "auth status") exit 0 ;;
  "issue edit") [ "$3" != "${STUB_FAIL_EDIT:-}" ] || { echo "가짜 gh: 고치기 실패" >&2; exit 1; }; cp "$5" "$D/body-$3.md"; echo "EDIT $3" >> "$D/log"; exit 0 ;;
  "issue create") t=""; l=""; f=""; a=("$@"); for ((i=0;i<${#a[@]};i++)); do case "${a[$i]}" in --title) t="${a[$((i+1))]}" ;; --label) l="${a[$((i+1))]}" ;; --body-file) f="${a[$((i+1))]}" ;; esac; done
    num=99; if [ "${STUB_SEQ:-0}" = 1 ]; then num=100; while ! mkdir "$D/seq.$num" 2>/dev/null; do num=$((num+1)); done; fi
    cp -f "$f" "$D/created.md"; echo "CREATE title=$t label=$l $*" >> "$D/log"
    if [ "${STUB_CREATE_ROW:-0}" = 1 ]; then cp -f "$f" "$D/body-$num.md"; printf '%s\topen\t-\t%s\t기능\t%s\n' "$num" "$(sed -n 's/^에픽: #\([0-9]*\).*/\1/p' "$f" | head -1 | grep . || echo -)" "$t" >> "$D/all.tsv"; fi
    echo "https://github.com/test/sample/issues/$num"; exit 0 ;;
  "issue view") n="$3"; case "$*" in *"--json body"*) cat "$D/body-$n.md" ;; *) printf 'OPEN\n%s\n\n\n' "$(awk -F'\t' -v n="$n" '$1==n {print $6}' "$D/all.tsv")"; cat "$D/body-$n.md"; echo . ;; esac; exit 0 ;;
  "issue comment") echo "ICOMMENT $*" >> "$D/log"; exit 0 ;;
esac
[ "$1" = api ] || { echo "가짜 gh: 모르는 호출 $*" >&2; exit 1; }
shift; m=GET; [ "$1" = -X ] && { m="$2"; shift 2; }
p="$1"; shift; case "$*" in *"-f body="*) [ "$m" != GET ] || m=POST ;; esac
case "$m $p" in
  "GET repos/test/sample/issues?state=all"*) [[ "$p" != *"per_page=100&page=${STUB_PAGE_FAIL:-none}" ]] || { echo "gh: 가짜 쪽 읽기 실패" >&2; exit 1; }; cat "$D/all.tsv"
    # 본문도 함께 받는 읽기(#1288) — STUB_BODY=1 일 때만 「B<TAB>번호<TAB>본문(줄바꿈 \037)」 · 아니면 하나씩 읽는 길
    case "$*" in *u001f*) [ "${STUB_BODY:-0}" != 1 ] || while IFS=$'\t' read -r n _; do [ ! -f "$D/body-$n.md" ] || printf 'B\t%s\t%s\n' "$n" "$(awk '{ printf "%s%s", (NR > 1 ? "\037" : ""), $0 }' "$D/body-$n.md")"; done < "$D/all.tsv" ;; esac ;;
  "GET repos/test/sample/issues?state=open"*) cat "$D/hasline.tsv" ;;
  "GET repos/test/sample") echo "${STUB_PERM:-maintain}" ;;
  "GET repos/test/sample/issues/"*"/sub_issues"*) n="${p#repos/test/sample/issues/}"; n="${n%%/*}"; [ ! -f "$D/subs-$n.txt" ] || cat "$D/subs-$n.txt" ;;
  "DELETE repos/test/sample/issues/"*"/sub_issue") echo "UNSUB $p $*" >> "$D/log" ;;
  "POST repos/test/sample/issues/"*"/comments") echo "COMMENT $p $*" >> "$D/log" ;;
  "PATCH repos/test/sample/issues/"*) cat >> "$D/log"; echo " PATCH $p" >> "$D/log" ;;
  "GET repos/test/sample/issues/"*"/comments"*) n="${p#repos/test/sample/issues/}"; n="${n%%/*}"; [ ! -f "$D/comments-$n.tsv" ] || cat "$D/comments-$n.tsv" ;;
  "POST repos/test/sample/issues/"*"/sub_issues") [ "${STUB_SUB_FAIL:-0}" != 1 ] || { echo "sub-issues 실패" >&2; exit 1; }; echo "SUB $p $*" >> "$D/log" ;;
  "GET repos/test/sample/issues/"*)
    n="${p##*/}"; [ "${STUB_CONN_FAIL:-0}" != 1 ] || { echo "gh: connection refused" >&2; exit 1; }; [ -f "$D/body-$n.md" ] || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; }
    case "$*" in *@tsv*) { awk -F"\t" -v n="$n" "\$1==n" "$D/direct.tsv" 2>/dev/null; awk -F"\t" -v n="$n" "\$1==n" "$D/all.tsv"; } | head -1 ;; *.id*) echo "$((1000 + n))" ;; *) cat "$D/body-$n.md" ;; esac ;;
  *) echo "가짜 gh: 모르는 api $m $p" >&2; exit 1 ;;
esac
STUB
  chmod +x "$stub/gh"
  # 에픽 10 — 열림 · 표 둘 · 후보 없음 / 11 열린 이슈 / 12 닫힌 이슈 / 13 다른 에픽 / 14 그 하위 / 16 에픽 10 의 하위 / 20 옛 모양 에픽(끝난 일 표에 「운영 반영」 없음 · 경과 표 · 후보 있음)
  printf '10\topen\t-\t-\t에픽\t에픽 열림\n11\topen\t-\t-\t기능\t열린 이슈\n12\tclosed\t2026-12-10\t-\t기능\t닫힌 이슈\n13\topen\t-\t-\t에픽\t다른 에픽\n14\topen\t-\t13\t기능\t13 의 하위\n15\topen\t-\t-\t기능\t또 다른 이슈\n16\topen\t-\t10\t기능\t10 의 하위\n20\topen\t-\t-\t에픽\t옛 모양 에픽\n' > "$stub/all.tsv"
  cat > "$stub/body-10.md" <<'B'
종류: 끝이 있는 기능

## 개요

열림 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 첫째 일 | 이유 하나 | 시작 전 | — |
| 둘째 일 | 이유 둘 | 계획 전 | — |

**아직 정하지 않은 것**
- 정할 것 하나

## 끝난 일

아직 없다.

## 주요 결정

| 날짜 | 결정 | 이유 |
|---|---|---|

## 경과

- 2026-12-01 만듦(#10)

## 완료 조건

- [ ] 하나
B
  printf '목적 줄\n\n## 목적\n\n열린 이슈 목적 첫 문단.\n\n## 하지 않는 것\n\n- 하지 않는 것 하나\n' > "$stub/body-11.md"
  printf '## 목적\n\n닫힌 이슈 목적.\n' > "$stub/body-12.md"
  printf '종류: 계속 가는 묶음\n\n## 개요\n\n다른 에픽.\n\n## 남은 일\n\n지금 없음.\n\n## 끝난 일\n\n아직 없다.\n\n## 경과\n\n- 2026-12-01 만듦\n' > "$stub/body-13.md"
  printf '에픽: #13\n\n## 목적\n\n13 의 하위.\n' > "$stub/body-14.md"
  printf '## 목적\n\n또 다른 이슈.\n' > "$stub/body-15.md"
  printf '에픽: #10\n\n## 목적\n\n10 의 하위.\n' > "$stub/body-16.md"
  cat > "$stub/body-20.md" <<'B'
종류: 끝이 있는 기능

## 개요

옛 모양.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 일 | 이유 | 시작 전 | — |

## 후보 — 아직 정하지 않음

- 후보 하나

## 끝난 일

| 기능 | 어디서 보이나 | 이슈 |
|---|---|---|

## 경과

| 날짜 | 한 일 |
|---|---|
| 2026-12-01 | 옛 표 |

## 완료 조건

- [ ] 하나
B
  : > "$stub/log"
  # 이슈 12 · 11 의 댓글 — 진행 댓글은 요점에서 빠지고 결정 · 사람 댓글은 남는다
  {
    printf '2026-12-08\t%s\n' "$(printf '작업 시작 — 브랜치 `issue/12-x` (origin/prod @ abc)' | base64 | tr -d '\n')"
    printf '2026-12-09\t%s\n' "$(printf '원래 세션 결정 (2026-12-09 · dev): 방식 A 로 한다' | base64 | tr -d '\n')"
    printf '2026-12-09\t%s\n' "$(printf 'PR #5 (issue/12-x → dev) 머지 완료 · 머지 커밋 abc' | base64 | tr -d '\n')"
    printf '2026-12-10\t%s\n' "$(printf '#12 → prod 머지 (PR #7 · 승인) — 릴리스 담당' | base64 | tr -d '\n')"
    printf '2026-12-10\t%s\n' "$(printf '사람이 남긴 첫 줄\n둘째 줄' | base64 | tr -d '\n')"
  } > "$stub/comments-12.tsv"
}
t_epic() {
  echo "[epic] 에픽 도구 — 읽기 · 만들기 · 묶기 · 줄 더하기"
  local E="$HERE/epic.sh" S="$W/epic-stub" R="$W/epic-repo" out
  mkepic_stub "$S"
  mkdir -p "$R" && git -C "$R" init -q && git -C "$R" remote add origin https://github.com/test/sample.git
  epic_run() { ( cd "$R" && PATH="$S:$PATH" GH_LIB_TEST=1 bash "$E" "$@" ); }
  local TPL="$W/epic-tpl.md"; awk 'BEGIN { c = 0 } /^---$/ && c < 2 { c++; next } c >= 2' "$HERE/../.github/ISSUE_TEMPLATE/epic.md" > "$TPL"

  # ---- 읽기 ----
  # (#1288) 본문은 목록 응답에서 받음 · 쪽 하나가 실패하면 일부로 답하지 않음
  local one bulk
  one="$(epic_run show 10 2>&1; epic_run list 2>&1)"; : > "$S/calls"
  bulk="$(STUB_BODY=1 epic_run show 10 2>&1; STUB_BODY=1 epic_run list 2>&1)"
  [ "$one" = "$bulk" ] && ! grep -qE '^api repos/test/sample/issues/[0-9]+ ' "$S/calls" && ok "show · list — (#1288) 본문을 목록 응답에서 받아도 출력이 같고 이슈 하나씩 다시 묻지 않음" || bad "출력이 다르거나 본문을 하나씩 읽음" "$(diff <(echo "$one") <(echo "$bulk"); grep '^api' "$S/calls")"
  check "list — (#1288) 목록 쪽 하나가 실패하면 「없음」이 아니라 읽지 못함(종료 2)" 2 "이슈 목록을 읽지 못했습니다" "열린 에픽이 없습니다" -- env STUB_PAGE_FAIL=1 PATH="$S:$PATH" bash -c 'cd "$1" && GH_LIB_TEST=1 bash "$2" list' _ "$R" "$E"
  check "list — 열린 에픽과 남은 일 줄 수 · 종류"        0 "#10 [끝이 있는 기능] 남은 일 2줄 · 하위 1건" "" -- epic_run list
  check "show — 순번 · 정해야 할 것 · 하위"            0 "2. 둘째 일 | 이유 둘" "" -- epic_run show 10
  check "show — 정해야 할 것 목록"                      0 "정할 것 하나" "" -- epic_run show 10
  check "show — 하위 이슈(본문 「에픽:」 줄)"            0 "#16 열림" "" -- epic_run show 10
  check "show — 에픽 라벨이 아니면 멈춤"                1 "에픽(라벨 「에픽」)이 아닙니다" "" -- epic_run show 11
  check "gather — 제목 · 목적 · 하지 않는 것"           0 "열린 이슈 목적 첫 문단." "" -- epic_run gather 11
  check "gather — 하지 않는 것"                        0 "하지 않는 것 하나" "" -- epic_run gather 11
  out="$(epic_run gather 12 2>&1)"
  if grep -qF "방식 A 로 한다" <<< "$out" && grep -qF "사람이 남긴 첫 줄" <<< "$out" && ! grep -qF "둘째 줄" <<< "$out" && ! grep -qF "작업 시작" <<< "$out" && ! grep -qF "머지 완료" <<< "$out" && grep -qF "운영에 들어간 날: 2026-12-10" <<< "$out"; then ok "gather — 결정 · 사람 댓글 첫 줄은 남고 진행 댓글(작업 시작 · PR · prod 머지)은 빠짐 · 운영 날"; else bad "gather 요점 이상" "$out"; fi
  check "gather — 한 이슈를 못 읽어도 나머지는 나오고 끝에 「읽지 못함」" 0 "읽지 못함: #999" "" -- epic_run gather 11 999
  check "gather --epic — 하위 모음"                     0 "## #16" "" -- epic_run gather --epic 10

  # ---- new ----
  check "new — 틀 그대로면 미리보기(종료 4)"            4 "라벨 에픽 · 마일스톤 없음" "" -- epic_run new --title "시험 에픽" --body-file "$TPL"
  [ ! -s "$S/log" ] && ok "new — 미리보기는 이슈를 만들지 않음" || bad "new 미리보기가 이슈를 만듦" "$(cat "$S/log")"
  check "new --yes — 만들고 라벨 에픽"                  0 "에픽 만듦" "" -- epic_run new --title "시험 에픽" --body-file "$TPL" --yes
  grep -q "CREATE title=시험 에픽 label=에픽" "$S/log" && ! grep -q -- "--milestone\|--assignee" "$S/log" && ok "new — 라벨 에픽 · 마일스톤 · 담당 없음" || bad "new 호출이 다름" "$(cat "$S/log")"
  : > "$S/log"
  awk '/^## 배경/ { skip = 1 } /^## 동작 방식/ { skip = 0 } !skip' "$TPL" > "$W/epic-nobg.md"
  check "new — 절이 빠지면 만들지 않음"                 1 "빠진 절: 배경" "" -- epic_run new --title "x" --body-file "$W/epic-nobg.md" --yes
  awk '/^## 개요/ { h = 1 } /^## 배경/ { h = 0 } { print }' "$TPL" | sed 's/^## 경과/## 주요 결정X/' > "$W/epic-bad.md"
  check "new — 모르는 절 제목이면 만들지 않음"           1 "틀에 없는 절 제목" "" -- epic_run new --title "x" --body-file "$W/epic-bad.md" --yes
  awk '/^## 경과/ { f = 1; buf = $0; next } f && /^## 어떻게 만들었나/ { print; print "## 경과"; f = 0; next } !f { print }' "$TPL" > "$W/epic-order.md"
  check "new — 절 차례가 틀리면 만들지 않음"             1 "절 차례가 틀과 다름" "" -- epic_run new --title "x" --body-file "$W/epic-order.md" --yes
  sed 's/^종류: .*/종류: 모르는 종류/' "$TPL" > "$W/epic-kind.md"
  check "new — 종류 줄이 틀리면 만들지 않음"            1 "첫 줄이" "" -- epic_run new --title "x" --body-file "$W/epic-kind.md" --yes
  { cat "$TPL"; echo "에픽: #10"; } > "$W/epic-nest.md"
  check "new — 에픽 아래 에픽(「에픽:」 줄)이면 만들지 않음" 1 "층은 하나" "" -- epic_run new --title "x" --body-file "$W/epic-nest.md" --yes
  [ ! -s "$S/log" ] && ok "new — 틀린 본문은 이슈를 만들지 않음" || bad "틀린 본문으로 이슈가 만들어짐" "$(cat "$S/log")"

  # ---- link ----
  check "link — 에픽 아닌 번호를 에픽 자리에 주면 멈춤"  1 "에픽(라벨 「에픽」)이 아닙니다" "" -- epic_run link 11 15 --yes
  check "link — 에픽을 다른 에픽에 묶으려 하면 멈춤"    1 "에픽을 다른 에픽에 묶을 수 없습니다" "" -- epic_run link 10 13 --yes
  check "link — 이미 다른 에픽에 묶인 이슈는 멈추고 알림" 1 "#14 는 에픽 #13 에 있음" "" -- epic_run link 10 14 --yes
  check "link — 미리보기(종료 4)"                       4 "「에픽: #10」 줄을 더함" "" -- epic_run link 10 11 --row 1
  [ ! -s "$S/log" ] && ok "link — 미리보기는 아무것도 바꾸지 않음" || bad "link 미리보기가 바꿈" "$(cat "$S/log")"
  check "link --row — 줄 번호가 없으면 멈춤"            1 "5번 줄" "" -- epic_run link 10 11 --row 5 --yes
  [ ! -s "$S/log" ] && ok "link — 줄 번호 오류는 아무것도 바꾸지 않음" || bad "link 오류인데 바뀜" "$(cat "$S/log")"
  local old11; old11="$(cat "$S/body-11.md")"
  check "link --yes — 열린 이슈(--row 1)"               0 "서비스의 하위 이슈로 연결함" "" -- epic_run link 10 11 --row 1 --yes
  [ "$(head -1 "$S/body-11.md")" = "에픽: #10" ] && [ "$(sed -n 2p "$S/body-11.md")" = "" ] && ok "link — 하위 본문 맨 위에 「에픽: #10」" || bad "하위 본문 맨 위가 다름" "$(head -3 "$S/body-11.md")"
  grep -q '^| 첫째 일 | 이유 하나 | 시작 전 | #11 |$' "$S/body-10.md" && ok "link --row — 표 1번 줄의 이슈 칸에 #11" || bad "표 줄이 다름" "$(grep -n '첫째' "$S/body-10.md")"
  grep -qE '^- [0-9]{4}-[0-9]{2}-[0-9]{2} 이슈를 묶음\(#11\)$' "$S/body-10.md" && grep -q '^- 2026-12-01 만듦(#10)$' "$S/body-10.md" && ok "link — 경과에 한 줄(앞 줄은 그대로)" || bad "경과가 다름" "$(sed -n '/^## 경과/,$p' "$S/body-10.md")"
  grep -q "SUB repos/test/sample/issues/10/sub_issues .*sub_issue_id=1011" "$S/log" && ok "link — 서비스 하위 이슈 연결을 부름" || bad "sub_issues 호출 없음" "$(cat "$S/log")"
  # 본문 해시 — 「에픽:」 줄이 생겨도 같다 (pr.sh 의 「이슈 본문이 바뀜」 확인이 쓰는 body_hash)
  ( cd "$R" && . "$HERE/gh-lib.sh" 2>/dev/null
    h1="$(body_hash "$old11")"; [ -n "$h1" ] && [ "$h1" = "$(body_hash "$(cat "$S/body-11.md")")" ] && echo SAME || echo DIFF ) > "$W/epic-hash.out"
  [ "$(cat "$W/epic-hash.out")" = SAME ] && ok "body_hash — 「에픽:」 줄이 생겨도 해시가 같음" || bad "body_hash 가 에픽 줄에 흔들림" "$(cat "$W/epic-hash.out")"
  ( cd "$R" && . "$HERE/gh-lib.sh" 2>/dev/null
    a="$(body_hash $'목적\n\n- [ ] 하나')"; b="$(body_hash $'에픽: #7\n\n목적\n\n- [x] 하나')"; c="$(body_hash $'목적\n\n- [ ] 둘')"
    [ -n "$a" ] && [ "$a" = "$b" ] && [ "$a" != "$c" ] && echo OK || echo BAD ) > "$W/epic-hash.out"
  [ "$(cat "$W/epic-hash.out")" = OK ] && ok "body_hash — 체크 표시 무시는 그대로 · 진짜 바뀐 본문은 다른 해시" || bad "body_hash 규칙이 깨짐" "$(cat "$W/epic-hash.out")"
  # 이미 기록된(에픽 줄 포함 · 옛 방식) 해시도 맞음 — body_check
  ( cd "$R" && . "$HERE/gh-lib.sh" 2>/dev/null; PATH="$S:$PATH"
    body_hash_legacy "$(cat "$S/body-16.md")" > "$(body_hash_file 16)" 2>/dev/null || { mkdir -p "$(dirname "$(body_hash_file 16)")"; body_hash_legacy "$(cat "$S/body-16.md")" > "$(body_hash_file 16)"; }
    body_fetch() { cat "$S/body-16.md"; }
    body_check 16 && echo OK || echo BAD ) > "$W/epic-hash.out" 2>&1
  [ "$(tail -1 "$W/epic-hash.out")" = OK ] && ok "body_check — 에픽 줄을 넣어 기록한 옛 해시도 통과" || bad "옛 해시가 막힘" "$(cat "$W/epic-hash.out")"
  : > "$S/log"
  check "link — 이미 묶인 이슈(같은 에픽)는 본문을 다시 쓰지 않음" 0 "이미 「에픽: #10」 있음" "" -- epic_run link 10 16 --yes
  ! grep -q "^EDIT 16$" "$S/log" && ok "link — 같은 에픽 이슈는 본문 고치지 않음" || bad "본문을 다시 씀" "$(cat "$S/log")"
  : > "$S/log"
  # 닫힌 이슈 — 끝난 일에 바로 · 다시 열지 않음
  check "link --yes — 닫힌 이슈"                        0 "「끝난 일」에 줄을 더함" "" -- epic_run link 10 12 --yes
  grep -q '^| 닫힌 이슈 | — | #12 |' "$S/body-10.md" && ok "link — 닫힌 이슈가 「끝난 일」 표에 들어감" || bad "끝난 일에 없음" "$(sed -n '/^## 끝난 일/,/^## 주요/p' "$S/body-10.md")"
  grep -qE '^\| 기능 \| 어디서 보이나 \| 이슈 \| 운영 반영 \|$' "$S/body-10.md" && grep -q '| #12 | 2026-12-10 |$' "$S/body-10.md" && ok "link — 표가 없던 「끝난 일」에 틀의 표를 만들고 「운영 반영」 = 닫힌 날" || bad "운영 반영 칸이 다름" "$(sed -n '/^## 끝난 일/,/^## 주요/p' "$S/body-10.md")"
  ! grep -qE "reopen|state=open|\"state\"" "$S/calls" && ok "link — 닫힌 이슈를 다시 열지 않음" || bad "다시 열려 함" "$(grep -E 'reopen|state' "$S/calls")"
  grep -q '^아직 없다' "$S/body-10.md" && bad "「아직 없다」 안내가 남음" "$(sed -n '/^## 끝난 일/,/^## 주요/p' "$S/body-10.md")" || ok "link — 「끝난 일」의 「아직 없다」 안내 줄은 표로 바뀜"
  # 서비스 연결 실패 — 글은 남고 안내 · 종료 0
  : > "$S/log"
  out="$(STUB_SUB_FAIL=1 epic_run link 10 15 --yes 2>&1)"; rc=$?
  if [ "$rc" = 0 ] && grep -qF "연결 못 함 · 다시 할 명령" <<< "$out" && [ "$(head -1 "$S/body-15.md")" = "에픽: #10" ]; then ok "link — 서비스 연결이 실패해도 글(본문 줄)은 남고 「연결 못 함 · 다시 할 명령」 알림"; else bad "연결 실패 처리가 다름 (종료 $rc)" "$out"; fi
  # 경계 — 옛 모양 에픽: 「운영 반영」 칸 없음 · 경과가 표 → 그 부분은 건드리지 않고 지나감
  cp "$S/body-20.md" "$W/epic-20.before"
  check "link — 옛 모양 에픽(운영 반영 칸 없음 · 경과 표)에 닫힌 이슈"  0 "경과」가 표이거나 없어" "" -- epic_run link 20 12 --yes
  grep -q '^| 닫힌 이슈 | — | #12 |$' "$S/body-20.md" && ok "link — 「운영 반영」 칸이 없는 표에는 칸을 더하지 않고 줄만" || bad "옛 표 줄이 다름" "$(sed -n '/^## 끝난 일/,/^## 경과/p' "$S/body-20.md")"
  [ "$(sed -n '/^## 경과/,/^## 완료 조건/p' "$S/body-20.md")" = "$(sed -n '/^## 경과/,/^## 완료 조건/p' "$W/epic-20.before")" ] && ok "link — 표로 된 옛 「경과」는 그대로" || bad "옛 경과 표가 바뀜"

  # ---- add ----
  : > "$S/log"
  check "add — --by human 이 없으면 멈춤"                1 "사람이 말했을 때만" "" -- epic_run add 10 --row "새 일 | 이유"
  check "add — --by 가 human 이 아니면 멈춤"             1 "사람이 말했을 때만" "" -- epic_run add 10 --row "새 일 | 이유" --by ai
  check "add — 미리보기(종료 4)"                         4 "「남은 일」 끝에" "" -- epic_run add 10 --row "새 일 | 이유" --by human
  [ ! -s "$S/log" ] && ok "add — 미리보기는 바꾸지 않음" || bad "add 미리보기가 바꿈" "$(cat "$S/log")"
  check "add --yes — 「남은 일」 끝 + 「경과」 한 줄"       0 "에픽 #10 에 줄을 더함" "" -- epic_run add 10 --row "새 일 | 이유" --by human --yes
  grep -q '^| 새 일 | 이유 | 시작 전 | — |$' "$S/body-10.md" && grep -qE '^- [0-9-]{10} 「남은 일」에 한 줄 더함\(사람이 말함\): 새 일$' "$S/body-10.md" && ok "add — 표 끝 줄 · 경과 줄" || bad "add 결과가 다름" "$(sed -n '/^## 남은 일/,/^## 끝난/p;/^## 경과/,/^## 완료/p' "$S/body-10.md")"
  check "add --candidate — 후보 절이 없으면 멈춤"         1 "「후보」 절이 없습니다" "" -- epic_run add 10 --row "후보 일 | 이유" --by human --candidate --yes
  check "add --candidate --yes — 「후보」에 한 줄"        0 "에픽 #20 에 줄을 더함" "" -- epic_run add 20 --row "후보 일 | 이유" --by human --candidate --yes
  grep -q '^- 후보 일 — 이유$' "$S/body-20.md" && grep -q '^- 후보 하나$' "$S/body-20.md" && ok "add --candidate — 후보 목록 끝에 · 앞 후보는 그대로" || bad "후보가 다름" "$(sed -n '/^## 후보/,/^## 끝난/p' "$S/body-20.md")"
  check "add — 「남은 일」이 비어 있던 에픽(안내 줄만)은 표를 만들어 넣음" 0 "에픽 #13 에 줄을 더함" "" -- epic_run add 13 --row "처음 일 | 처음 이유" --by human --yes
  grep -q '^| 처음 일 | 처음 이유 | 시작 전 | — |$' "$S/body-13.md" && ! grep -q '^지금 없음' "$S/body-13.md" && ok "add — 안내 줄(지금 없음)이 표로 바뀜" || bad "빈 에픽 처리가 다름" "$(sed -n '/^## 남은 일/,/^## 끝난/p' "$S/body-13.md")"
  check "사용법 — 모르는 명령"                           1 "알 수 없는 명령" "" -- epic_run nope
  check "사용법 — --yes 는 쓰는 명령에만"                1 "--yes 는 new" "" -- epic_run list --yes
}

# ---- #725 done · move · check · close · link 고침 ----
# mkepic2 <폴더> — 에픽 30(끝이 있는 기능) · 40(계속 가는 묶음) · 50(옛 모양) · 52(빈 에픽) · 60(다 끝나 가는 에픽) · 70(남은 것이 있는 에픽)과 하위들 — 모두 글 · 서비스 연결이 맞는 상태
mkepic2() {
  local S="$1"; mkepic_stub "$S"
  printf '30\topen\t-\t-\t에픽\t에픽 서른\n31\topen\t-\t30\t기능\t이슈 31\n32\topen\t-\t30\t기능\t이슈 32\n33\topen\t-\t30\t기능\t이슈 33\n34\topen\t-\t-\t기능\t에픽 없는 이슈\n40\topen\t-\t-\t에픽\t계속 에픽\n41\tclosed\t2026-12-10\t40\t기능\t닫힌 41\n42\topen\t-\t40\t기능\t이슈 42\n50\topen\t-\t-\t에픽\t옛 모양 에픽\n51\topen\t-\t50\t기능\t옛 하위\n52\topen\t-\t-\t에픽\t빈 에픽\n60\topen\t-\t-\t에픽\t거의 끝난 에픽\n61\topen\t-\t60\t기능\t이슈 61\n70\topen\t-\t-\t에픽\t남은 것이 있는 에픽\n71\tclosed\t2026-12-11\t70\t기능\t닫힌 71\n' > "$S/all.tsv"
  printf '31\ttrue\n32\ttrue\n33\ttrue\n34\ttrue\n42\ttrue\n51\ttrue\n61\ttrue\n' > "$S/hasline.tsv"
  printf '31\n32\n33\n' > "$S/subs-30.txt"; printf '41\n42\n' > "$S/subs-40.txt"; printf '51\n' > "$S/subs-50.txt"; printf '61\n' > "$S/subs-60.txt"; printf '71\n' > "$S/subs-70.txt"
  cat > "$S/body-30.md" <<'B'
종류: 끝이 있는 기능

## 개요

서른 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 일 A | 왜 A | 개발 | #31 |
| 일 B | 왜 B | 시작 전 | #32, #33 |
| 일 C | 왜 C | 시작 전 | — |

## 끝난 일

| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |
|---|---|---|---|

## 경과

- 2026-12-01 만듦(#30)

## 완료 조건

- [ ] 하나
- [x] 둘
B
  cat > "$S/body-40.md" <<'B'
종류: 계속 가는 묶음

## 개요

계속 에픽. 닫는 때: 사람이 더 할 일이 없다고 정할 때.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 일 D | 왜 D | 개발 | #42 |

## 끝난 일

| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |
|---|---|---|---|
| 닫힌 일 | — | #41 | 2026-12-10 |

## 경과

- 2026-12-01 만듦(#40)

## 완료 조건

- [x] 하나
B
  cat > "$S/body-50.md" <<'B'
종류: 끝이 있는 기능

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 옛 일 | 이유 | 개발 | #51 |

## 끝난 일

| 기능 | 어디서 보이나 | 이슈 |
|---|---|---|

## 경과

| 날짜 | 한 일 |
|---|---|
| 2026-12-01 | 옛 표 |

## 완료 조건

- [ ] 하나
B
  printf '종류: 끝이 있는 기능\n\n## 남은 일\n\n지금 없음.\n\n## 끝난 일\n\n아직 없다.\n\n## 경과\n\n- 2026-12-01 만듦(#52)\n\n## 완료 조건\n\n- [ ] 하나\n' > "$S/body-52.md"
  printf '종류: 끝이 있는 기능\n\n## 남은 일\n\n| 할 일 | 왜 | 지금 | 이슈 |\n|---|---|---|---|\n| 마지막 일 | 이유 | 개발 | #61 |\n\n## 끝난 일\n\n아직 없다.\n\n## 경과\n\n- 2026-12-01 만듦(#60)\n\n## 완료 조건\n\n- [x] 끝\n' > "$S/body-60.md"
  printf '에픽: #60\n\n## 목적\n\n61.\n' > "$S/body-61.md"
  printf '종류: 끝이 있는 기능\n\n## 남은 일\n\n| 할 일 | 왜 | 지금 | 이슈 |\n|---|---|---|---|\n| 아직 일 | 이유 | 시작 전 | — |\n\n## 끝난 일\n\n| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |\n|---|---|---|---|\n| 닫힌 일 | — | #71 | 2026-12-11 |\n\n## 경과\n\n- 2026-12-01 만듦(#70)\n\n## 완료 조건\n\n- [ ] 하나\n' > "$S/body-70.md"
  printf '에픽: #30\n\n## 목적\n\n31.\n' > "$S/body-31.md"; printf '에픽: #30\n\n## 목적\n\n32.\n' > "$S/body-32.md"; printf '에픽: #30\n\n## 목적\n\n33.\n' > "$S/body-33.md"
  printf '에픽: 없음\n\n## 목적\n\n34.\n' > "$S/body-34.md"; printf '에픽: #40\n\n## 목적\n\n42.\n' > "$S/body-42.md"; printf '에픽: #50\n\n## 목적\n\n51.\n' > "$S/body-51.md"
  : > "$S/log"; : > "$S/calls"
}
t_epic_ops() {
  echo "[epic] #725 — done · move · check · close · link 고침"
  local E="$HERE/epic.sh" S="$W/epic2-stub" R="$W/epic2-repo" out rc d; d="$(TZ=KST-9 date +%F)"
  mkepic2 "$S"
  mkdir -p "$R" && git -C "$R" init -q && git -C "$R" remote add origin https://github.com/test/sample.git
  op_run() { ( cd "$R" && PATH="$S:$PATH" GH_LIB_TEST=1 bash "$E" "$@" ); }

  # ---- check ----
  check "check — 어긋남이 없으면 「이상 없음」"                      0 "이상 없음" "" -- op_run check
  # 글(하위 본문)과 표가 다름 · 「에픽:」 줄이 아예 없음
  printf '33\topen\t-\t-\t기능\t이슈 33\n' > "$S/x"; sed -i '/^33\t/d' "$S/all.tsv"; cat "$S/x" >> "$S/all.tsv"; sed -i 's/^33\ttrue/33\tfalse/' "$S/hasline.tsv"
  check "check — 하위 본문 「에픽:」 과 표가 다름"                    0 "#33 — 에픽 #30 「남은 일」 표에 있는데" "" -- op_run check
  check "check — 열린 이슈에 「에픽:」 줄이 아예 없음"                0 "「에픽:」 줄이 아예 없음(「에픽: 없음」이라도 적어야 함): #33" "" -- op_run check
  check "check — 글과 서비스 연결이 다름"                            0 "글과 서비스 연결이 다름: #33" "" -- op_run check
  out="$(op_run check 2>&1)"; ! grep -q "#34" <<< "$out" && ok "check — 「에픽: 없음」 이슈(#34)는 통과" || bad "에픽: 없음 이슈를 알림" "$out"
  check "check <에픽> — 다른 에픽은 따로 보면 이상 없음"               0 "이상 없음" "" -- op_run check 40
  mkepic2 "$S"
  sed -i 's/^31\topen/31\tclosed/' "$S/all.tsv"
  check "check — 닫힌 이슈가 「남은 일」에 있음"                      0 "닫힌 이슈가 「남은 일」에 있음: #31" "" -- op_run check
  mkepic2 "$S"
  sed -i 's/^| 일 C | 왜 C | 시작 전 | — |$/| 일 C | 왜 C | 시작 전 | #42 |/' "$S/body-30.md"
  check "check — 같은 이슈가 두 에픽 표에 있음"                      0 "같은 이슈가 두 에픽 표에 있음: #42" "" -- op_run check
  mkepic2 "$S"
  sed -i '/^33$/d' "$S/subs-30.txt"
  check "check — 서비스 연결에만 빠짐"                               0 "서비스의 하위 이슈 연결에는 없음" "" -- op_run check
  [ ! -s "$S/log" ] && ok "check — 읽기만(아무것도 바꾸지 않음)" || bad "check 가 바꿈" "$(cat "$S/log")"
  mkepic2 "$S"

  # ---- done ----
  check "done — 미리보기(종료 4)"                                   4 "「남은 일」의 #31 줄을 「끝난 일」로 옮김: 일 A" "" -- op_run done 31
  [ ! -s "$S/log" ] && ok "done — 미리보기는 바꾸지 않음" || bad "done 미리보기가 바꿈" "$(cat "$S/log")"
  out="$(op_run done 31 --yes 2>&1)"; rc=$?
  if [ "$rc" = 0 ] && grep -q "^ *+| 일 A | — | #31 | $d |" <<< "$out" && grep -q "^ *-| 일 A | 왜 A | 개발 | #31 |" <<< "$out"; then ok "done --yes — 고친 줄의 전 · 후를 보여 줌"; else bad "done 출력이 다름 (종료 $rc)" "$out"; fi
  grep -q "^| 일 A | — | #31 | $d |$" "$S/body-30.md" && ! grep -q "^| 일 A | 왜 A" "$S/body-30.md" && grep -q "^- $d 끝남(#31): 일 A$" "$S/body-30.md" && grep -q '^- 2026-12-01 만듦(#30)$' "$S/body-30.md" && ok "done — 「끝난 일」로 옮기고 「경과」 끝에 한 줄(앞 줄은 그대로)" || bad "done 결과가 다름" "$(sed -n '/^## 남은/,/^## 주요\|^## 완료/p' "$S/body-30.md")"
  grep -qF "체크 안 된 것:" <<< "$out" && grep -qF -e "- [ ] 하나" <<< "$out" && ! grep -qF -e "- [x] 둘" <<< "$out" && ! grep -qF "닫을 수 있음" <<< "$out" && ok "done — 체크 안 된 완료 조건을 글 그대로 보이고 「닫을 수 있음」은 없음" || bad "알림이 다름" "$out"
  check "done — 같은 이슈에 다시 돌려도 그대로(종료 0)"              0 "「끝난 일」에 이미 있음" "" -- op_run done 31 --yes
  [ "$(grep -c '^EDIT 30$' "$S/log")" = 1 ] && [ "$(grep -c '끝남(#31)' "$S/body-30.md")" = 1 ] && ok "done — 두 번 돌려도 줄 · 경과가 한 번만" || bad "두 번 생김" "$(cat "$S/log")"
  # (#913) 「끝난 일」 판정은 이슈 칸으로만 — 다른 칸 글의 #번호는 세지 않음 · 먼저 넣은 날짜는 --on 을 줄 때만 고침
  out="$(op_run done 31 --on 2026-11-02 --yes 2>&1)"
  grep -q "^| 일 A | — | #31 | 2026-11-02 |$" "$S/body-30.md" && grep -qF "운영 반영 날짜를 2026-11-02 로 고침" <<< "$out" && ok "done --on — (#913) 이미 있는 줄의 운영 반영 날짜를 배포일로 고침" || bad "날짜가 안 고쳐짐" "$out"
  [ "$(grep -c '^| 일 A | — | #31 |' "$S/body-30.md")" = 1 ] && ok "done --on — 줄이 하나 그대로(두 번 생기지 않음)" || bad "줄이 둘" "$(grep '#31' "$S/body-30.md")"
  sed -i 's/^| 일 A | — | #31 | 2026-11-02 |$/| 일 X | (#31 뒤) | #99 | 2026-01-01 |/; s/^| 일 C | 왜 C | 시작 전 | — |$/| 일 A | 왜 A | 개발 | #31 |\n&/' "$S/body-30.md"
  check "done — (#913) 「끝난 일」 다른 칸 글에 「#31」이 있어도 이슈 칸에 없으면 「남은 일」 줄을 옮김" 0 "「남은 일」의 #31 줄을 「끝난 일」로 옮김: 일 A" "" -- op_run done 31 --yes
  cp "$S/body-30.md" "$W/epic2-30.before"
  check "done — 줄에 다른 열린 이슈가 있으면 옮기지 않음"            0 "다른 이슈(#33)도 있음" "" -- op_run done 32 --yes
  cmp -s "$S/body-30.md" "$W/epic2-30.before" && ok "done — 다른 이슈가 남은 줄은 그대로" || bad "줄이 바뀜"
  check "done — 에픽이 없는 이슈는 「에픽 없음 — 할 일 없음」(종료 0)" 0 "에픽 없음 — 할 일 없음" "" -- op_run done 34 --yes
  check "done — 계속 가는 묶음은 「닫는 때」 글을 그대로 보임"        0 "닫는 때: 사람이 더 할 일이 없다고 정할 때" "" -- op_run done 42 --yes
  out="$(op_run done 42 2>&1)"; ! grep -qF "닫을 수 있음" <<< "$out" && ok "done — 계속 가는 묶음은 「닫을 수 있음」을 내지 않음" || bad "계속 묶음에 닫을 수 있음" "$out"
  check "done — 남은 일이 비고 조건이 다 체크되면 「닫을 수 있음 — 사람에게 물을 것」" 0 "닫을 수 있음 — 사람에게 물을 것" "" -- op_run done 61 --yes
  grep -q "^| 마지막 일 | — | #61 | $d |$" "$S/body-60.md" && ! grep -q '^아직 없다' "$S/body-60.md" && ok "done — 표가 없던 「끝난 일」에 표를 만들어 넣음" || bad "표 만들기가 다름" "$(sed -n '/^## 끝난/,/^## 경과/p' "$S/body-60.md")"
  cp "$S/body-50.md" "$W/epic2-50.before"
  out="$(op_run done 51 --yes 2>&1)"
  if grep -qF "「운영 반영」 칸이 없음" <<< "$out" && grep -qF "경과가 표 — 줄을 못 붙임" <<< "$out" && grep -q '^| 옛 일 | — | #51 |$' "$S/body-50.md" && [ "$(sed -n '/^## 경과/,/^## 완료/p' "$S/body-50.md")" = "$(sed -n '/^## 경과/,/^## 완료/p' "$W/epic2-50.before")" ]; then ok "done — 옛 모양 에픽(운영 반영 칸 없음 · 경과 표)은 알리고 줄만 넣음 · 경과 표는 그대로"; else bad "옛 모양 처리가 다름" "$out"; fi
  # 에픽 고치기 실패는 종료 2
  mkepic2 "$S"
  out="$(STUB_FAIL_EDIT=30 op_run done 31 --yes 2>&1)"; rc=$?
  [ "$rc" = 2 ] && grep -qF "에픽 #30 본문을 바꾸지 못했습니다" <<< "$out" && ok "done — 에픽 고치기가 실패하면 알리고 종료 2" || bad "실패 처리가 다름 (종료 $rc)" "$out"

  # ---- move ----
  mkepic2 "$S"
  check "move — --by human 이 없으면 멈춤"                           1 "사람이 말했을 때만" "" -- op_run move 31 --to 52
  check "move — --to 가 없으면 멈춤"                                 1 "--to <에픽>" "" -- op_run move 31 --by human
  check "move — 미리보기(종료 4) · 다섯 차례"                        4 "⑤ 옛 에픽 「경과」에 한 줄" "" -- op_run move 31 --to 52 --by human
  [ ! -s "$S/log" ] && ok "move — 미리보기는 바꾸지 않음" || bad "move 미리보기가 바꿈" "$(cat "$S/log")"
  check "move --yes"                                                0 "에픽 #30 에서 #52 로 옮겼습니다" "" -- op_run move 31 --to 52 --by human --yes
  grep -q '^| 일 A | 왜 A | 개발 | #31 |$' "$S/body-52.md" && ! grep -q '^| 일 A ' "$S/body-30.md" && ok "move — 새 에픽에 옛 줄 그대로 · 옛 에픽에서 빠짐(빈 에픽은 표를 만듦)" || bad "표가 다름" "$(sed -n '/^## 남은/,/^## 끝난/p' "$S/body-52.md")"
  [ "$(head -1 "$S/body-31.md")" = "에픽: #52" ] && ok "move — 하위 본문의 「에픽:」 줄이 바뀜" || bad "본문 줄이 다름" "$(head -2 "$S/body-31.md")"
  grep -q "옮겨 옴(#31 · 에픽 #30 에서" "$S/body-52.md" && grep -q "옮김(#31 · 에픽 #52 로" "$S/body-30.md" && ok "move — 양쪽 「경과」에 한 줄씩" || bad "경과가 다름"
  grep -q "^UNSUB .*issues/30/sub_issue" "$S/log" && grep -q "^SUB .*issues/52/sub_issues .*sub_issue_id=1031" "$S/log" && ok "move — 서비스 연결을 옛 에픽에서 빼고 새 에픽에 붙임" || bad "서비스 연결 호출이 다름" "$(cat "$S/log")"
  [ "$(grep '^EDIT' "$S/log" | head -3 | tr '\n' ' ')" = "EDIT 52 EDIT 31 EDIT 30 " ] && ok "move — 차례: 새 에픽 → 하위 본문 → 옛 에픽" || bad "고친 차례가 다름" "$(cat "$S/log")"
  # 중간 실패 — 줄이 사라지지 않고 이어서 할 명령 · check 가 알림
  mkepic2 "$S"
  out="$(STUB_FAIL_EDIT=30 op_run move 31 --to 52 --by human --yes 2>&1)"; rc=$?
  if [ "$rc" = 2 ] && grep -qF "이어서 할 명령: bash scripts/epic.sh move 31 --to 52 --from 30 --by human --yes" <<< "$out" && grep -qF "③ 옛 에픽 #30 에서 줄 빼기" <<< "$out"; then ok "move — 옛 에픽 고치기가 실패하면 멈추고 「어디까지 됐나 · 이어서 할 명령」"; else bad "실패 안내가 다름 (종료 $rc)" "$out"; fi
  grep -q '^| 일 A | 왜 A | 개발 | #31 |$' "$S/body-30.md" && grep -q '^| 일 A | 왜 A | 개발 | #31 |$' "$S/body-52.md" && ok "move — 실패해도 줄이 사라지지 않고 두 곳에 남음" || bad "줄이 사라짐"
  sed -i 's/^31\topen\t-\t30/31\topen\t-\t52/' "$S/all.tsv"
  check "move — 그 상태를 check 가 알림(두 에픽 표)"                  0 "같은 이슈가 두 에픽 표에 있음: #31" "" -- op_run check
  check "move — 이어서 하려면 --from 이 있어야 함"                    1 "--from <옛 에픽>" "" -- op_run move 31 --to 52 --by human --yes
  check "move --from — 이어서 하면 끝남"                             0 "에픽 #30 에서 #52 로 옮겼습니다" "" -- op_run move 31 --to 52 --from 30 --by human --yes
  ! grep -q '^| 일 A ' "$S/body-30.md" && [ "$(grep -c '옮겨 옴(#31' "$S/body-52.md")" = 1 ] && [ "$(grep -c '^| 일 A ' "$S/body-52.md")" = 1 ] && ok "move — 이어서 한 뒤: 줄은 새 에픽에만 · 경과는 한 번씩" || bad "이어서 한 결과가 다름" "$(cat "$S/body-52.md")"

  # ---- close ----
  mkepic2 "$S"; sed -i 's/^61\topen/61\tclosed/' "$S/all.tsv"; : > "$S/log"
  out="$(STUB_PERM=write op_run close 60 --yes 2>&1)"; rc=$?
  [ "$rc" = 3 ] && grep -qF "릴리스 담당만 할 수 있음" <<< "$out" && [ ! -s "$S/log" ] && ok "close — 릴리스 담당이 아니면 멈춤(종료 3)" || bad "권한 처리가 다름 (종료 $rc)" "$out"
  check "close — 「남은 일」에 줄이 있으면 멈춤"                      1 "「남은 일」에 줄이 있음" "" -- op_run close 60
  check "close — 멈출 때 --as-is 안내"                               1 "--as-is" "" -- op_run close 60
  op_run done 61 --yes >/dev/null 2>&1; : > "$S/log"
  check "close — 미리보기(종료 4)"                                   4 "하위 1건 모두 닫힘" "" -- op_run close 60
  [ ! -s "$S/log" ] && ok "close — 미리보기는 바꾸지 않음" || bad "close 미리보기가 바꿈" "$(cat "$S/log")"
  check "close --yes"                                               0 "에픽 #60 를 닫았습니다" "" -- op_run close 60 --yes
  grep -q "^- $d 닫음$" "$S/body-60.md" && grep -q "COMMENT .*issues/60/comments .*$d 에픽 닫음 — 사람 결정 · 남은 일 0 · 하위 1건 모두 닫힘" "$S/log" && grep -q '"state":"closed","state_reason":"completed"' "$S/log" && ok "close — 「경과」 한 줄 + 댓글 + 완료로 닫음" || bad "닫기 결과가 다름" "$(cat "$S/log")"
  # 열린 하위 · 체크 안 된 조건
  mkepic2 "$S"
  check "close — 열린 하위 이슈가 있으면 닫지 않음"                   1 "열린 하위 이슈가 있어" "" -- op_run close 60
  check "close — 열린 하위가 있으면 --as-is 로도 닫지 않음"           1 "--as-is 로도 닫지 않음" "" -- op_run close 60 --as-is --yes
  [ ! -s "$S/log" ] && ok "close — 열린 하위가 있으면 아무것도 바꾸지 않음" || bad "바뀜" "$(cat "$S/log")"
  check "close — 체크 안 된 조건 · 남은 일이 있으면 멈춤"             1 "체크 안 된 완료 조건:" "" -- op_run close 70
  check "close --as-is --yes — 남은 것을 안고 닫음(댓글에 남은 일 수)" 0 "에픽 #70 를 닫았습니다" "" -- op_run close 70 --as-is --yes
  grep -q "에픽 닫음 — 사람 결정 · 남은 일 1 · 하위 1건 모두 닫힘" "$S/log" && ok "close --as-is — 댓글에 실제 남은 일 수" || bad "댓글이 다름" "$(cat "$S/log")"

  # ---- link 고침 (#725) ----
  mkepic2 "$S"
  printf '80\topen\t-\t-\t에픽\t링크 에픽\n81\topen\t-\t-\t기능\t끝난 일에 있는 열린 이슈\n82\topen\t-\t-\t기능\t남은 일에 있는 열린 이슈\n' >> "$S/all.tsv"
  printf '종류: 끝이 있는 기능\n\n## 남은 일\n\n| 할 일 | 왜 | 지금 | 이슈 |\n|---|---|---|---|\n| 일 E | 왜 | 개발 | #82 |\n\n## 끝난 일\n\n| 기능 | 어디서 보이나 | 이슈 | 운영 반영 |\n|---|---|---|---|\n| 일 F | — | #81 | — |\n\n## 경과\n\n- 2026-12-01 만듦(#80)\n\n## 완료 조건\n\n- [ ] 하나\n' > "$S/body-80.md"
  printf '## 목적\n\n81.\n' > "$S/body-81.md"; printf '## 목적\n\n82.\n' > "$S/body-82.md"
  out="$(op_run link 80 81 2>&1)"
  grep -qF "「끝난 일」 표에 이미 있음" <<< "$out" && ! grep -qF "⚠" <<< "$out" && ok "link — 「끝난 일」에 이미 있는 열린 이슈는 경고하지 않음" || bad "경고가 나옴" "$out"
  out="$(op_run link 80 81 82 --yes 2>&1)"
  [ "$(head -1 "$S/body-81.md")" = "에픽: #80" ] && [ "$(head -1 "$S/body-82.md")" = "에픽: #80" ] && ok "link — 「에픽:」 줄은 채움" || bad "줄을 못 채움" "$out"
  [ "$(sed -n '/^## 경과/,/^## 완료/p' "$S/body-80.md")" = "$(printf '## 경과\n\n- 2026-12-01 만듦(#80)\n\n## 완료 조건\n')" ] && ok "link — 이미 표에 있던 이슈에 줄만 채울 때는 「경과」가 늘지 않음" || bad "경과가 늘었음" "$(sed -n '/^## 경과/,/^## 완료/p' "$S/body-80.md")"
}

# ---- #726 start · link --add-row · done --on ----
t_epic_start() {
  echo "[epic] #726 — start(줄에서 이슈 만들기) · link --add-row · done --on"
  local S="$W/epic3-stub" R="$W/epic3-repo" SC="$W/epic3-scripts" DR="$W/epic3-drafts" out draft F
  mkepic_stub "$S"
  mkdir -p "$SC" "$R" && cp "$HERE/epic.sh" "$HERE/gh-lib.sh" "$SC/" && git -C "$R" init -q && git -C "$R" remote add origin https://github.com/test/sample.git
  # 가짜 start.sh — 받은 인자만 파일에 남긴다(진짜 start.sh 는 handoff 묶음에서)
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" > "%s/start-args"\nexit 0\n' "$S" > "$SC/start.sh"
  printf '30\topen\t-\t-\t에픽\t시작 에픽\n' >> "$S/all.tsv"
  cat > "$S/body-30.md" <<'B'
종류: 끝이 있는 기능

## 개요

시작 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 이미 일 | 이유 | 개발 | #41 |
| 걸린 일 | 이유 둘 | 시작 전 | — |
| 정상 일 | 이유 셋 | 시작 전 | — |

**아직 정하지 않은 것**
- 걸린 일은 어느 화면에 둘지

## 끝난 일

아직 없다.

## 경과

- 2026-12-01 만듦(#30)

## 완료 조건

- [ ] 하나
B
  F="$W/epic3-body.md"; printf '## 목적\n\n본문.\n' > "$F"
  st_run() { ( cd "$R" && PATH="$S:$PATH" GH_LIB_TEST=1 EPIC_DRAFT_DIR="$DR" bash "$SC/epic.sh" "$@" ); }

  check "start — 본문 파일이 없으면 초안만 만들고 멈춤(종료 4)"          4 "초안만 만들고 멈춤" "" -- st_run start 30 3 normal-slug --assignee dev1
  draft="$(ls "$DR"/epic-start-30-3-*.md 2>/dev/null | head -1)"
  grep -qF "정상 일 — 이유 셋" "$draft" && [ ! -f "$S/start-args" ] && ok "start — 초안은 줄의 두 칸으로 「목적」만 · 이슈는 만들지 않음" || bad "초안이 다름" "$(cat "$draft" 2>/dev/null)"
  check "start — 이미 번호가 있는 줄이면 멈춤"                          1 "이미 이슈가 있음(#41)" "" -- st_run start 30 1 x-slug --assignee dev1 --body-file "$F"
  check "start — 걸린 「정해야 할 것」이 있으면 이슈를 만들기 전에 멈춤"    4 "걸린 일은 어느 화면에 둘지" "" -- st_run start 30 2 x-slug --assignee dev1 --body-file "$F"
  [ ! -f "$S/start-args" ] && ok "start — 멈췄을 때 start.sh 를 부르지 않음" || bad "start.sh 를 불렀음"
  check "start — 정해졌으면 --decided 로 진행"                          0 "" "" -- st_run start 30 2 x-slug --assignee dev1 --body-file "$F" --decided
  grep -qF -- "--epic 30 --epic-row 2" "$S/start-args" && ok "start --decided — start.sh new 에 --epic · --epic-row 를 넘김" || bad "인자가 다름" "$(cat "$S/start-args" 2>/dev/null)"
  rm -f "$S/start-args"
  check "start — 정상(줄 3)"                                           0 "" "" -- st_run start 30 3 normal-slug --assignee dev1 --body-file "$F"
  [ "$(cat "$S/start-args")" = "new normal-slug --title 정상 일 --body-file $F --assignee dev1 --epic 30 --epic-row 3" ] && ok "start — 이슈 제목은 줄의 「할 일」 글 · 담당 · 에픽 · 줄 순번을 넘김" || bad "인자가 다름" "$(cat "$S/start-args")"
  check "start — --assignee 가 없으면 멈춤"                             1 "--assignee 가 필요" "" -- st_run start 30 3 normal-slug
  check "start — 줄 순번이 없으면 멈춤"                                 1 "5번 줄이 없습니다" "" -- st_run start 30 5 normal-slug --assignee dev1 --body-file "$F"
  # 초안을 만든 뒤 줄이 바뀌면 멈춤
  rm -f "$S/start-args"; draft="$(ls "$DR"/epic-start-30-3-*.md | head -1)"; cp "$draft" "$W/epic3-draft.md"; cp "$draft.row" "$W/epic3-draft.md.row"
  sed -i 's/| 정상 일 | 이유 셋 |/| 정상 일 | 바뀐 이유 |/' "$S/body-30.md"
  check "start — 초안을 만든 뒤 줄이 바뀌었으면 멈춤"                    1 "줄이 바뀌었습니다" "" -- st_run start 30 3 normal-slug --assignee dev1 --body-file "$W/epic3-draft.md"
  [ ! -f "$S/start-args" ] && ok "start — 바뀐 줄로는 이슈를 만들지 않음" || bad "만들었음"

  # ---- link --add-row ----
  check "link --add-row — 이슈 둘이면 멈춤"                             1 "이슈가 하나일 때" "" -- st_run link 10 11 16 --add-row "새 일 | 새 이유" --yes
  check "link --add-row --yes — 「남은 일」 끝에 새 줄 · 이슈 칸"          0 "서비스의 하위 이슈로 연결함" "" -- st_run link 10 11 --add-row "새 일 | 새 이유" --yes
  grep -q '^| 새 일 | 새 이유 | 시작 전 | #11 |$' "$S/body-10.md" && [ "$(head -1 "$S/body-11.md")" = "에픽: #10" ] && ok "link --add-row — 에픽 표의 줄 · 하위 본문 「에픽:」 · 같은 줄이 한 번만" || bad "줄이 다름" "$(cat "$S/body-10.md")"

  # ---- done --on ----
  check "done --on — 날짜 모양이 아니면 멈춤"                           1 "YYYY-MM-DD" "" -- st_run done 11 --on 12/18 --yes
  check "done --on --yes — 「운영 반영」 칸에 그 날짜"                    0 "「끝난 일」로 옮김: 새 일" "" -- st_run done 11 --on 2026-12-18 --yes
  grep -q '^| 새 일 | — | #11 | 2026-12-18 |$' "$S/body-10.md" && ok "done --on — 「끝난 일」 줄의 「운영 반영」 칸이 그 날짜" || bad "날짜가 다름" "$(sed -n '/## 끝난 일/,/## 주요/p' "$S/body-10.md")"
}

# ---- #726 start.sh new — 에픽을 아는 길 · 본문 맨 위 「에픽:」 · 에픽 줄 채우기(실제 git · 가짜 gh) ----
t_start_new() {
  echo "[epic] #726 — start.sh new 의 에픽 길 · 이슈 본문 「에픽:」 줄 · 줄 채우기 실패 알림"
  local S="$W/epic4-stub" X="$W/ep4" F="$W/epic4-body.md" out rc
  mkepic_stub "$S"
  mkrepo ep4 || { bad "시험 레포 준비 실패"; return; }
  mkdir -p "$X/github.com/test" && mv "$X/origin.git" "$X/github.com/test/sample.git" && git -C "$X/work" remote set-url origin "$X/github.com/test/sample.git"
  printf '#!/usr/bin/env bash\n[ "${1:-}" = overlap ] && exit 0\nexit 1\n' > "$X/work/scripts/issues.sh"
  cat > "$S/body-10.md" <<'B'
종류: 끝이 있는 기능

## 개요

열림 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 첫째 일 | 이유 하나 | 시작 전 | — |
| 둘째 일 | 이유 둘 | 시작 전 | — |

## 끝난 일

아직 없다.

## 경과

- 2026-12-01 만듦(#10)

## 완료 조건

- [ ] 하나
B
  printf '## 목적\n\n본문.\n' > "$F"
  sn() { ( cd "$X/work" && PATH="$S:$PATH" GH_LIB_TEST=1 WORKTREE_DIR="$X/wt" STUB_CREATE_ROW=1 bash scripts/start.sh new "$@" ); }
  check "new — 에픽을 아는 길이 없으면 열린 에픽 목록을 보이고 멈춤(종료 4)" 4 "#10 [끝이 있는 기능]" "" -- sn t1 --title "일" --body-file "$F" --assignee none --from abc12345
  [ ! -s "$S/created.md" ] 2>/dev/null && ok "new — 길이 없으면 이슈를 만들지 않음" || { [ ! -f "$S/created.md" ] && ok "new — 길이 없으면 이슈를 만들지 않음" || bad "이슈를 만들었음"; }
  check "new --epic — 에픽이 아닌 번호면 만들지 않음(종료 1)" 1 "에픽으로 읽지 못했습니다" "" -- sn t1 --title "일" --body-file "$F" --assignee none --epic 11 --from abc12345
  check "new --epic-row — --epic 없이는 거절" 2 "--epic <에픽 번호> 와 함께" "" -- sn t1 --title "일" --body-file "$F" --assignee none --epic-row 1 --from abc12345
  printf '에픽: #13\n\n## 목적\n\n다른 에픽.\n' > "$W/epic4-other.md"
  check "new — 본문 파일의 「에픽:」 줄이 --epic 과 다르면 거절" 2 "--epic #10 와 다릅니다" "" -- sn t1 --title "일" --body-file "$W/epic4-other.md" --assignee none --epic 10 --from abc12345
  [ ! -f "$S/created.md" ] && ok "new — 거절했을 때 이슈를 만들지 않음" || bad "이슈를 만들었음"
  # 정상 — 에픽의 줄에 붙이기
  check "new --epic --epic-row — 이슈 생성 · 에픽 묶기" 0 "에픽 #10 에 이슈 #99 을 묶음" "" -- sn t1 --title "첫째 일" --body-file "$F" --assignee none --epic 10 --epic-row 1 --from abc12345
  [ "$(head -1 "$S/created.md")" = "에픽: #10" ] && grep -q '^| 첫째 일 | 이유 하나 | 시작 전 | #99 |$' "$S/body-10.md" && ok "new — 본문 맨 위 「에픽: #10」 · 에픽 「남은 일」 그 줄에 번호" || bad "본문 · 줄이 다름" "$(head -3 "$S/created.md"; grep '첫째 일' "$S/body-10.md")"
  grep -q 'SUB repos/test/sample/issues/10/sub_issues' "$S/log" && ok "new — 서비스의 하위 이슈 연결까지 한 번에" || bad "서비스 연결 호출이 없음" "$(cat "$S/log")"
  # 에픽 없음
  rm -f "$S/created.md"; git -C "$X/work" worktree remove --force "$X/wt/99" 2>/dev/null; git -C "$X/work" branch -q -D issue/99-t1 2>/dev/null; git -C "$X/work" push -q origin --delete issue/99-t1 2>/dev/null
  check "new --epic none — 「에픽: 없음」으로 만듦" 0 "이슈 #99 생성" "" -- sn t2 --title "에픽 없는 일" --body-file "$F" --assignee none --epic none --from abc12345
  [ "$(head -1 "$S/created.md")" = "에픽: 없음" ] && ok "new --epic none — 본문 맨 위 「에픽: 없음」" || bad "첫 줄이 다름" "$(head -2 "$S/created.md")"
  # 줄 채우기 실패 — 이슈 · 브랜치는 남고 다시 할 명령 · 종료 2
  rm -f "$S/created.md"; git -C "$X/work" worktree remove --force "$X/wt/99" 2>/dev/null; git -C "$X/work" branch -q -D issue/99-t2 2>/dev/null; git -C "$X/work" push -q origin --delete issue/99-t2 2>/dev/null
  git -C "$X/work" fetch -q --prune origin 2>/dev/null
  out="$(STUB_FAIL_EDIT=10 sn t3 --title "둘째 일" --body-file "$F" --assignee none --epic 10 --epic-row 2 --from abc12345 2>&1)"; rc=$?
  if [ "$rc" = 2 ] && grep -qF "다시 할 명령" <<< "$out" && grep -qF "bash scripts/epic.sh link 10 99 --row 2 --yes" <<< "$out" && [ -d "$X/wt/99" ] && git -C "$X/work" rev-parse --verify -q origin/issue/99-t3 >/dev/null 2>&1 || git -C "$X/work" ls-remote --exit-code origin issue/99-t3 >/dev/null 2>&1; then ok "new — 에픽 줄 채우기가 실패해도 이슈 · 브랜치는 남고 다시 할 명령 · 종료 2"; else bad "실패 처리가 다름 (종료 $rc)" "$out"; fi
  # --from-issue — 그 이슈의 에픽을 물려받고 「남은 일」에 줄을 더함
  printf '에픽: #10\n\n## 목적\n\n원래 일.\n' > "$S/body-12.md"; printf '## 목적\n\n옛 이슈.\n' > "$S/body-13.md"; printf '에픽: 없음\n\n## 목적\n\n에픽 없는 일.\n' > "$S/body-14.md"
  sed -i 's/^\(| 첫째 일 | 이유 하나 | 시작 전 | \)#99 |$/\1— |/' "$S/body-10.md"
  rm -f "$S/created.md"; git -C "$X/work" worktree remove --force "$X/wt/99" 2>/dev/null; git -C "$X/work" branch -q -D issue/99-t3 2>/dev/null; git -C "$X/work" push -q origin --delete issue/99-t3 2>/dev/null
  check "new --from-issue — 그 이슈의 에픽을 물려받고 줄을 더함" 0 "에픽 #10 에 이슈 #99 을 묶음" "" -- sn t4 --title "딸린 일" --body-file "$F" --assignee none --from-issue 12 --from abc12345
  [ "$(head -1 "$S/created.md")" = "에픽: #10" ] && grep -q '^| 딸린 일 | #12 에서 나온 일 | 시작 전 | #99 |$' "$S/body-10.md" && ok "new --from-issue — 본문 맨 위 「에픽: #10」 · 「남은 일」 끝에 새 줄" || bad "본문 · 줄이 다름" "$(head -2 "$S/created.md"; sed -n '/## 남은 일/,/## 끝난/p' "$S/body-10.md")"
  rm -f "$S/created.md"; git -C "$X/work" worktree remove --force "$X/wt/99" 2>/dev/null; git -C "$X/work" branch -q -D issue/99-t4 2>/dev/null; git -C "$X/work" push -q origin --delete issue/99-t4 2>/dev/null
  sed -i '/| #99 |$/d' "$S/body-10.md"   # 앞 시험이 묶은 #99 줄을 빼 다시 묶을 줄이 있게
  out="$(STUB_FAIL_EDIT=10 sn t7 --title "딸린 일 셋" --body-file "$F" --assignee none --from-issue 12 --from abc12345 2>&1)"; rc=$?
  if [ "$rc" = 2 ] && grep -qF 'epic.sh link 10 99 --add-row 딸린\ 일\ 셋\ \|\ #12\ 에서\ 나온\ 일 --yes' <<< "$out"; then ok "new — (#913) 다시 할 명령의 공백 · 파이프가 따옴표(백슬래시)로 살아 그대로 붙여 넣어 돔"; else bad "다시 할 명령의 따옴표가 풀림" "$out"; fi
  rm -f "$S/created.md"; git -C "$X/work" worktree remove --force "$X/wt/99" 2>/dev/null; git -C "$X/work" branch -q -D issue/99-t7 2>/dev/null; git -C "$X/work" push -q origin --delete issue/99-t7 2>/dev/null
  check "new --from-issue — 그 이슈가 「에픽: 없음」이면 에픽 없이 만듦" 0 "에픽 없음" "" -- sn t5 --title "딸린 일 둘" --body-file "$F" --assignee none --from-issue 14 --from abc12345
  [ "$(head -1 "$S/created.md")" = "에픽: 없음" ] && ok "new --from-issue — 「에픽: 없음」을 물려받음" || bad "첫 줄이 다름" "$(head -2 "$S/created.md")"
  rm -f "$S/created.md"; git -C "$X/work" worktree remove --force "$X/wt/99" 2>/dev/null; git -C "$X/work" branch -q -D issue/99-t5 2>/dev/null; git -C "$X/work" push -q origin --delete issue/99-t5 2>/dev/null
  check "new --from-issue — 「에픽:」 줄이 없는 이슈면 목록을 보이고 멈춤(종료 4)" 4 "물려받을 에픽을 알 수 없습니다" "" -- sn t6 --title "일" --body-file "$F" --assignee none --from-issue 13 --from abc12345
  [ ! -f "$S/created.md" ] && ok "new --from-issue — 멈췄을 때 이슈를 만들지 않음" || bad "이슈를 만들었음"
  check "new --from-issue — --epic 과 함께 쓰면 거절(종료 2)" 2 "함께 쓰지 않습니다" "" -- sn t6 --title "일" --body-file "$F" --assignee none --from-issue 12 --epic 10 --from abc12345
  check "open — --from-issue 는 new 에만(종료 2)" 2 "new 에만" "" -- bash -c 'cd "$1" && PATH="$2:$PATH" GH_LIB_TEST=1 bash scripts/start.sh 5 x --from-issue 12' _ "$X/work" "$S"
  # gh_sub_link — 이미 하위로 연결됨(422 중복)도 연결된 것으로 본다
  local G="$W/sublink-stub"; mkdir -p "$G"
  cat > "$G/gh" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  *"--jq .id"*) echo 555; exit 0 ;;
  *"-X POST"*) case "${STUB_SUB:-}" in
      dup) echo 'gh: Issue may not contain duplicate sub-issues and Sub issue may not have duplicate parents (HTTP 422)' >&2; exit 1 ;;
      other) echo 'gh: Validation Failed (HTTP 422)' >&2; exit 1 ;;
      *) echo '{}'; exit 0 ;; esac ;;
esac
exit 0
STUB
  chmod +x "$G/gh"
  check "gh_sub_link — 422 중복 하위 응답은 이미 연결(성공)" 0 "" "" -- bash -c 'PATH="$1:$PATH" GH_LIB_TEST=1 STUB_SUB=dup; export STUB_SUB; . "$2/gh-lib.sh" >/dev/null 2>&1; gh_sub_link t/s 10 99' _ "$G" "$HERE"
  check "gh_sub_link — 다른 422 는 연결 못 함(1)" 1 "" "" -- bash -c 'PATH="$1:$PATH" GH_LIB_TEST=1 STUB_SUB=other; export STUB_SUB; . "$2/gh-lib.sh" >/dev/null 2>&1; gh_sub_link t/s 10 99' _ "$G" "$HERE"
  check "gh_sub_link — 새로 연결하면 성공" 0 "" "" -- bash -c 'PATH="$1:$PATH" GH_LIB_TEST=1 STUB_SUB=ok; export STUB_SUB; . "$2/gh-lib.sh" >/dev/null 2>&1; gh_sub_link t/s 10 99' _ "$G" "$HERE"
}


# ---- #780 link — 목록에 아직 없는 새 이슈 · 닫힌 이슈 + --row ----
t_epic_780() {
  echo "[epic] #780 — link: 만든 직후(목록에 없는) 이슈 · 닫힌 이슈 + --row"
  local E="$HERE/epic.sh" S="$W/epic780-stub" R="$W/epic780-repo" out
  mkepic_stub "$S"
  mkdir -p "$R" && git -C "$R" init -q && git -C "$R" remote add origin https://github.com/test/sample.git
  epic_run() { ( cd "$R" && PATH="$S:$PATH" GH_LIB_TEST=1 bash "$E" "$@" ); }
  # 90 — 방금 만든 열린 이슈: 목록(all.tsv)에는 없고 단건 조회(direct.tsv)에만 있다
  printf '# 새 일\n' > "$S/body-90.md"; printf '90\topen\t-\t-\t기능\t새 일\n' > "$S/direct.tsv"
  check "link --row — 목록에 아직 없는 새 이슈도 단건 조회로 줄 칸에 채움" 0 "「남은 일」 1번 줄의 이슈 칸에 넣음" "" -- epic_run link 10 90 --row 1 --yes
  grep -q '^| 첫째 일 | 이유 하나 | 시작 전 | #90 |$' "$S/body-10.md" && [ "$(head -1 "$S/body-90.md")" = "에픽: #10" ] && ok "link — 새 이슈 번호가 에픽 표 1번 줄 이슈 칸에 들어감" || bad "칸이 안 채워짐" "$(sed -n '/## 남은 일/,/## 끝난/p' "$S/body-10.md")"
  check "link — 단건 조회로도 못 읽는 번호는 지금처럼 멈춤" 1 "#91 이슈가 없습니다" "" -- epic_run link 10 91 --row 2 --yes
  # 닫힌 이슈 + --row — 「남은 일」 줄을 「끝난 일」로 옮김(글 그대로 · 한 줄만)
  : > "$S/log"
  check "link --row — 닫힌 이슈 미리보기(종료 4)" 4 "「남은 일」 2번 줄을 「끝난 일」로 옮김: 둘째 일" "" -- epic_run link 10 12 --row 2
  [ ! -s "$S/log" ] && ok "link --row — 미리보기는 아무것도 바꾸지 않음" || bad "미리보기가 바꿈" "$(cat "$S/log")"
  check "link --row --yes — 닫힌 이슈" 0 "에픽 #10" "" -- epic_run link 10 12 --row 2 --yes
  ! grep -q '^| 둘째 일 | 이유 둘 |' "$S/body-10.md" && [ "$(grep -c '#12' "$S/body-10.md")" = 2 ] && grep -q '^| 둘째 일 | — | #12 | 2026-12-10 |$' "$S/body-10.md" && ok "link --row — 「남은 일」 줄이 없어지고 「끝난 일」에 그 줄 글로 한 줄만(경과 줄 포함 #12 두 번)" || bad "줄 옮기기가 다름" "$(sed -n '/## 남은 일/,/## 주요/p;/## 경과/,/## 완료/p' "$S/body-10.md")"
  # 이미 「끝난 일」에 있는 닫힌 이슈 — 줄을 더하지 않고 남은 줄만 뺌(중복 없음)
  sed -i '/^12\t/d' "$S/all.tsv"; printf '12\tclosed\t2026-12-10\t10\t기능\t닫힌 이슈\n' >> "$S/all.tsv"
  sed -i 's/^| 첫째 일 | 이유 하나 | 시작 전 | #90 |$/&\n| 셋째 일 | 이유 셋 | 시작 전 | — |/' "$S/body-10.md"
  out="$(epic_run link 10 12 --row 2 --yes 2>&1)"
  [ "$(grep -c '| #12 |' "$S/body-10.md")" = 1 ] && ! grep -q '^| 셋째 일' "$S/body-10.md" && ok "link --row — 「끝난 일」에 이미 있으면 줄을 더하지 않고 남은 줄만 뺌" || bad "중복이 생김" "$out"
}

# ---- #977 시작 시간 줄이기 — 이슈 전체 목록 안 받기 · 여러 줄 한 번에 · 에픽 본문 한 번 ----
t_epic_many() {
  echo "[epic] #977 — start 는 이슈 전체 목록을 받지 않음 · 여러 줄 한 번에(이슈 만들기 동시 · 에픽 본문 한 번 · 하나 실패해도 나머지) · link --rows · verify"
  local S="$W/epic977-stub" R="$W/epic977-repo" SC="$W/epic977-scripts" DR="$W/epic977-drafts" out rc F2 F3 F4
  mkepic_stub "$S"
  mkdir -p "$SC" "$R" && cp "$HERE/epic.sh" "$HERE/gh-lib.sh" "$SC/" && git -C "$R" init -q && git -C "$R" remote add origin https://github.com/test/sample.git
  # 가짜 start.sh — prep · new 를 기록하고, 이슈 번호를 요약 이름으로 정해 「이슈 #n 생성」 한 줄을 낸다. 동시에 돌았는지 봄(running 파일). bad-* 는 이슈를 만들지 못하고 실패
  cat > "$SC/start.sh" <<STUBSH
#!/usr/bin/env bash
S="$S"
if [ "\$1" = prep ]; then echo prep >> "\$S/start-log"; exit 0; fi
echo "\$*" >> "\$S/start-log"
echo "EPIC_VERIFIED=\${EPIC_VERIFIED:-} START_BATCH=\${START_BATCH:-}" >> "\$S/start-env"
case "\$2" in
  one-a) k=71 ;; two-b) k=72 ;; three-c) k=73 ;; bad-d) echo "ERROR: push 실패" >&2; exit 2 ;; *) k=79 ;;
esac
touch "\$S/running.\$2"; sleep 1; [ "\$(ls "\$S"/running.* | wc -l)" -le 1 ] || echo yes > "\$S/overlapped"; rm -f "\$S/running.\$2"
echo "이슈 #\$k 생성: \$4 · 담당 dev1 · 에픽 #\${10}"
exit 0
STUBSH
  chmod +x "$SC/start.sh"
  cat > "$S/body-30.md" <<'B'
종류: 끝이 있는 기능

## 개요

시작 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 이미 일 | 이유 | 개발 | #41 |
| 일 하나 | 이유 하나 | 시작 전 | — |
| 일 둘 | 이유 둘 | 시작 전 | — |
| 일 셋 | 이유 셋 | 시작 전 | — |
| 일 넷 | 이유 넷 | 시작 전 | — |

## 끝난 일

아직 없다.

## 경과

- 2026-12-01 만듦(#30)

## 완료 조건

- [ ] 하나
B
  printf '30\topen\t-\t-\t에픽\t시작 에픽\n71\topen\t-\t30\t기능\t일 하나\n72\topen\t-\t30\t기능\t일 둘\n73\topen\t-\t30\t기능\t일 셋\n' >> "$S/all.tsv"
  for k in 71 72 73; do printf '에픽: #30\n\n## 목적\n\n본문.\n' > "$S/body-$k.md"; done
  F2="$W/e977-2.md"; F3="$W/e977-3.md"; F4="$W/e977-4.md"; printf '## 목적\n\n본문.\n' > "$F2"; cp "$F2" "$F3"; cp "$F2" "$F4"
  mr() { ( cd "$R" && PATH="$S:$PATH" GH_LIB_TEST=1 EPIC_DRAFT_DIR="$DR" bash "$SC/epic.sh" "$@" ); }
  # 한 줄 시작도 이슈 전체 목록을 받지 않는다
  : > "$S/calls"
  : > "$S/calls"; rm -f "$S/start-log" "$S/start-env" "$S/overlapped"
  out="$(mr start 30 2 one-a --assignee dev1 --body-file "$F2" 2>&1)"; rc=$?
  [ "$rc" = 0 ] && ! grep -q 'issues?state=all' "$S/calls" && ok "start 한 줄 — 이슈 전체 목록을 받지 않음(단건 조회만)" || bad "목록을 받았거나 실패 (종료 $rc)" "$(cat "$S/calls")"
  grep -q 'EPIC_VERIFIED=1' "$S/start-env" && ok "start 한 줄 — start.sh 에 「에픽 확인 끝」을 알려 start.sh 가 다시 읽지 않게 함" || bad "EPIC_VERIFIED 없음" "$(cat "$S/start-env" 2>/dev/null)"
  # 여러 줄 — 1번 줄은 이미 이슈가 있어 시작 안 함 · 2 · 3번 줄은 시작
  : > "$S/calls"; : > "$S/log"; rm -f "$S/start-log" "$S/start-env" "$S/overlapped"
  out="$(mr start 30 1 skip-x "$F2" 2 one-a "$F2" 3 two-b "$F3" --assignee dev1 2>&1)"; rc=$?
  [ "$rc" = 1 ] && grep -qF "줄 1 시작 안 함" <<< "$out" && grep -qF "이미 이슈가 있음(#41)" <<< "$out" && ok "start 여러 줄 — 걸린 줄(이미 이슈)은 시작 안 함·알림 · 종료 1" || bad "걸린 줄 처리가 다름 (종료 $rc)" "$out"
  [ "$(grep -c '^new ' "$S/start-log")" = 2 ] && [ "$(grep -c '^prep' "$S/start-log")" = 1 ] && ok "start 여러 줄 — 통과한 두 줄만 start.sh new · 준비(prep)는 한 번" || bad "start.sh 호출이 다름" "$(cat "$S/start-log")"
  grep -qF -- "--epic 30 --epic-row 2 --no-epic-link" "$S/start-log" && grep -qF -- "--epic 30 --epic-row 3 --no-epic-link" "$S/start-log" && ok "start 여러 줄 — 줄마다 에픽 · 줄 순번을 넘기고 에픽 묶기는 맡기지 않음(--no-epic-link)" || bad "인자가 다름" "$(cat "$S/start-log")"
  [ -f "$S/overlapped" ] && ok "start 여러 줄 — 이슈 만들기는 동시에 돎" || bad "동시에 돌지 않음(차례로 돌았음)"
  grep -q 'START_BATCH=1' "$S/start-env" && ok "start 여러 줄 — START_BATCH=1(worktree · git 설정 · push 는 start.sh 가 차례로)" || bad "START_BATCH 없음"
  ! grep -q 'issues?state=all' "$S/calls" && ok "start 여러 줄 — 이슈 전체 목록을 받지 않음" || bad "목록을 받았음" "$(grep 'state=all' "$S/calls")"
  [ "$(grep -c '^EDIT 30$' "$S/log")" = 1 ] && grep -q '^| 일 하나 | 이유 하나 | 시작 전 | #71 |$' "$S/body-30.md" && grep -q '^| 일 둘 | 이유 둘 | 시작 전 | #72 |$' "$S/body-30.md" && ok "start 여러 줄 — 에픽 본문은 한 번만 고치고 두 줄에 번호가 모두 들어감(덮어쓰지 않음)" || bad "에픽 본문 고치기가 다름" "$(cat "$S/log"; sed -n '/## 남은 일/,/## 끝난/p' "$S/body-30.md")"
  [ "$(grep -c '^SUB ' "$S/log")" = 2 ] && ok "start 여러 줄 — 서비스 하위 이슈 연결도 두 건" || bad "하위 이슈 연결 수가 다름" "$(cat "$S/log")"
  # 하나가 실패해도(이슈를 못 만든 줄) 나머지는 진행 · 실패는 알림
  sed -i 's/^| 일 하나 | 이유 하나 | 시작 전 | #71 |$/| 일 하나 | 이유 하나 | 시작 전 | — |/; s/^| 일 둘 | 이유 둘 | 시작 전 | #72 |$/| 일 둘 | 이유 둘 | 시작 전 | — |/' "$S/body-30.md"
  : > "$S/log"; rm -f "$S/start-log" "$S/overlapped"
  out="$(mr start 30 2 bad-d "$F2" 3 two-b "$F3" 4 three-c "$F4" --assignee dev1 2>&1)"; rc=$?
  [ "$rc" = 1 ] && grep -qF "줄 2 실패 (종료 코드 2)" <<< "$out" && grep -qF "이슈가 만들어지지 않음" <<< "$out" && ok "start 여러 줄 — 한 줄이 실패하면 알리고 종료 1" || bad "실패 알림이 다름 (종료 $rc)" "$out"
  grep -q '^| 일 둘 | 이유 둘 | 시작 전 | #72 |$' "$S/body-30.md" && grep -q '^| 일 셋 | 이유 셋 | 시작 전 | #73 |$' "$S/body-30.md" && ! grep -q '^| 일 하나 | 이유 하나 | 시작 전 | #' "$S/body-30.md" && [ "$(grep -c '^EDIT 30$' "$S/log")" = 1 ] && ok "start 여러 줄 — 실패한 줄 말고 나머지는 에픽에 한 번에 묶임" || bad "나머지 처리가 다름" "$(sed -n '/## 남은 일/,/## 끝난/p' "$S/body-30.md")"
  # 묶기가 실패하면(에픽 고치기 실패) 이슈 · 브랜치는 남고 다시 할 명령 · 종료 2
  sed -i 's/^| 일 둘 | 이유 둘 | 시작 전 | #72 |$/| 일 둘 | 이유 둘 | 시작 전 | — |/; s/^| 일 셋 | 이유 셋 | 시작 전 | #73 |$/| 일 셋 | 이유 셋 | 시작 전 | — |/' "$S/body-30.md"
  out="$(STUB_FAIL_EDIT=30 mr start 30 3 two-b "$F3" 4 three-c "$F4" --assignee dev1 2>&1)"; rc=$?
  [ "$rc" = 2 ] && grep -qF "bash scripts/epic.sh link 30 72 73 --rows 3,4 --yes" <<< "$out" && ok "start 여러 줄 — 에픽 묶기가 실패하면 다시 할 명령(link --rows)을 알리고 종료 2" || bad "묶기 실패 처리가 다름 (종료 $rc)" "$out"
  # 인자 검사
  check "start 여러 줄 — 같은 줄 순번을 두 번 쓰면 거절" 1 "같은 줄 순번" "" -- mr start 30 2 one-a "$F2" 2 two-b "$F3" --assignee dev1
  check "start 여러 줄 — --body-file 과 함께 쓰면 거절" 1 "--body-file 을 쓰지 않습니다" "" -- mr start 30 2 one-a "$F2" 3 two-b "$F3" --assignee dev1 --body-file "$F2"
  check "start 여러 줄 — 본문 파일이 없으면 거절" 1 "본문 파일이 없거나 비어 있습니다" "" -- mr start 30 2 one-a "$W/no-such.md" 3 two-b "$F3" --assignee dev1
  check "start 여러 줄 — 모든 줄이 걸리면 시작하는 줄 없음(종료 1)" 1 "시작한 줄 없음" "" -- mr start 30 1 one-a "$F2" 99 two-b "$F3" --assignee dev1
  # link --rows — 이슈마다 줄을 주고 에픽 본문은 한 번만 고침
  : > "$S/log"
  out="$(mr link 10 11 15 --rows 1,2 --yes 2>&1)"; rc=$?
  [ "$rc" = 0 ] && grep -q '^| 첫째 일 | 이유 하나 | 시작 전 | #11 |$' "$S/body-10.md" && grep -q '^| 둘째 일 | 이유 둘 | 계획 전 | #15 |$' "$S/body-10.md" && [ "$(grep -c '^EDIT 10$' "$S/log")" = 1 ] && ok "link --rows — 이슈마다 그 줄에 번호 · 에픽 본문은 한 번만 고침" || bad "--rows 결과가 다름 (종료 $rc)" "$out"
  check "link --rows — 순번 수가 이슈 수와 다르면 거절" 1 "순번 수가 이슈 수와 다릅니다" "" -- mr link 10 11 15 --rows 1 --yes
  check "link --rows — 닫힌 이슈는 거절" 1 "열린 이슈에만" "" -- mr link 10 12 11 --rows 1,2 --yes
  # verify — 이슈 전체 목록 없이 에픽만 확인
  : > "$S/calls"
  check "verify — 에픽이면 통과" 0 "" "" -- mr verify 10
  ! grep -q 'issues?state=all' "$S/calls" && ok "verify — 이슈 전체 목록을 받지 않음" || bad "목록을 받았음"
  check "verify — 에픽이 아니면 거절" 1 "에픽(라벨 「에픽」)이 아닙니다" "" -- mr verify 11
  # 단건 조회 실패 — 없는 이슈(404)와 읽지 못함(연결 · 권한)을 나눈다: 읽지 못함을 「없습니다」라고 하지 않고 종료 2
  check "verify — 없는 이슈는 「이슈가 없습니다」(종료 1)" 1 "#91 이슈가 없습니다" "" -- mr verify 91
  check "verify — 연결 오류는 읽지 못함(종료 2) · 「없습니다」라고 하지 않음" 2 "#10 을 읽지 못했습니다" "이슈가 없습니다" -- env STUB_CONN_FAIL=1 PATH="$S:$PATH" bash -c 'cd "$1" && GH_LIB_TEST=1 bash "$2/epic.sh" verify 10' _ "$R" "$SC"
  check "start 한 줄 — 연결 오류는 읽지 못함(종료 2)" 2 "읽지 못했습니다" "이슈가 없습니다" -- env STUB_CONN_FAIL=1 PATH="$S:$PATH" bash -c 'cd "$1" && GH_LIB_TEST=1 bash "$2/epic.sh" start 30 2 one-a --assignee dev1 --body-file "$3"' _ "$R" "$SC" "$F2"
  check "link — 연결 오류는 읽지 못함(종료 2)" 2 "읽지 못했습니다" "이슈가 없습니다" -- env STUB_CONN_FAIL=1 PATH="$S:$PATH" bash -c 'cd "$1" && GH_LIB_TEST=1 bash "$2/epic.sh" link 10 11 --yes' _ "$R" "$SC"
}

# 한 건 시작의 결과물이 고치기 전(origin/prod 판 스크립트)과 같다 — 같은 가짜 gh · 같은 입력으로 두 판을 돌려 이슈 본문 · 에픽 본문 · GitHub 변경 호출 · 작업지시서 · 첫 지시를 비교 (#977)
t_start_same() {
  echo "[epic] #977 — 한 건 시작(epic.sh start → start.sh new)의 결과물이 origin/prod 판과 같음"
  local MB; MB="$(git -C "$HERE" merge-base origin/prod HEAD 2>/dev/null)"   # 고치기 전 판 = 이 브랜치가 prod 에서 갈라진 지점(그 뒤 prod 에 들어온 다른 이슈의 변경은 비교에 섞지 않음)
  if [ -z "$MB" ] || [ "$(git -C "$HERE" show "$MB:scripts/epic.sh" 2>/dev/null | grep -c EPIC_VERIFIED)" != 0 ]; then
    skip 1; echo "  (origin/prod 가 없거나 이미 이 변경이 들어 있어 비교 건너뜀)"; return
  fi
  local v S X F out
  F="$W/e977s-body.md"; printf '## 목적\n\n본문.\n' > "$F"
  for v in old new; do
    S="$W/e977s-$v-stub"; X="$W/e977s-$v"
    mkepic_stub "$S"
    mkrepo "e977s-$v" || { bad "시험 레포 준비 실패"; return; }
    mkdir -p "$X/github.com/test" && mv "$X/origin.git" "$X/github.com/test/sample.git" && git -C "$X/work" remote set-url origin "$X/github.com/test/sample.git"
    printf '#!/usr/bin/env bash\n[ "${1:-}" = overlap ] && exit 0\nexit 1\n' > "$X/work/scripts/issues.sh"
    if [ "$v" = old ]; then for f in start.sh epic.sh gh-lib.sh; do git -C "$HERE" show "$MB:scripts/$f" > "$X/work/scripts/$f"; done; fi
    cat > "$S/body-10.md" <<'B'
종류: 끝이 있는 기능

## 개요

열림 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 첫째 일 | 이유 하나 | 시작 전 | — |
| 둘째 일 | 이유 둘 | 시작 전 | — |

## 끝난 일

아직 없다.

## 경과

- 2026-12-01 만듦(#10)

## 완료 조건

- [ ] 하나
B
    out="$( cd "$X/work" && PATH="$S:$PATH" GH_LIB_TEST=1 WORKTREE_DIR="$X/wt" STUB_CREATE_ROW=1 EPIC_DRAFT_DIR="$X/dr" bash scripts/epic.sh start 10 1 same-slug --assignee none --body-file "$F" --session abc12345 2>&1 )"; local rc=$?
    [ "$rc" = 0 ] || { bad "$v 판 한 건 시작 실패 (종료 $rc)" "$out"; return; }
    # 비교용 모음 — 변하는 글(경로 · 커밋 · 날짜 조각)은 바꿔 쓴다
    norm() { tr '\\' '/' | sed -e "s#e977s-$v#e977s-V#g" -e 's#tmp\.[A-Za-z0-9]\{10\}#tmp.T#g' -e 's/[0-9a-f]\{9\}/<sha>/g' -e 's/[0-9a-f]\{7\}/<sha>/g'; }
    { echo "# 출력"; printf '%s\n' "$out"
      echo "# 만든 이슈 본문"; cat "$S/created.md"
      echo "# 에픽 본문"; cat "$S/body-10.md"
      echo "# GitHub 변경 호출(순서 무관)"; grep -E '^(CREATE|EDIT|SUB|ICOMMENT|PATCH|COMMENT)' "$S/log" | sort
      echo "# 작업지시서"; cat "$X/wt/handoff-99.md"
      echo "# 첫 지시"; cat "$X/wt/first-99.txt"
      echo "# 브랜치 · 폴더"; git -C "$X/work" for-each-ref --format='%(refname:short)' refs/heads/issue/ | sort; [ -d "$X/wt/99" ] && echo "작업 폴더 있음"; git -C "$X/work" ls-remote --heads origin 'issue/99-*' | sed 's/^[0-9a-f]*\t//'
    } 2>&1 | norm > "$W/e977s-$v.txt"
  done
  if diff <(sed -e '/^# 출력$/,/^# 만든 이슈 본문$/d' "$W/e977s-old.txt") <(sed -e '/^# 출력$/,/^# 만든 이슈 본문$/d' "$W/e977s-new.txt") >"$W/e977s.diff" 2>&1; then ok "한 건 시작 — 만든 이슈 본문 · 에픽 본문 · GitHub 변경 호출 · 작업지시서 · 첫 지시 · 브랜치 · 작업 폴더가 고치기 전과 같음"
  else bad "결과물이 고치기 전과 다름" "$(head -40 "$W/e977s.diff")"; fi
}

# 여러 줄 start — 같이 만드는 형제 이슈끼리도 「겹치는 열린 이슈」 목록에 보임(전 판처럼 차례로 돌렸을 때와 같게: 앞 순번 형제만) (#977)
t_start_siblings() {
  echo "[epic] #977 — 여러 줄 start: 형제 이슈가 서로의 겹침 검사 목록에 보임(앞 순번만) · 실제 start.sh · 가짜 gh · 가짜 issues.sh"
  local S="$W/e977sib-stub" X="$W/e977sib" F1="$W/e977sib-1.md" F2="$W/e977sib-2.md" out rc n0 n1
  mkepic_stub "$S"
  mkrepo e977sib || { bad "시험 레포 준비 실패"; return; }
  mkdir -p "$X/github.com/test" && mv "$X/origin.git" "$X/github.com/test/sample.git" && git -C "$X/work" remote set-url origin "$X/github.com/test/sample.git"
  # 가짜 issues.sh — 목록 받기(LIST_ONLY)는 열린 이슈 하나(#50)만 파일에 쓰고, overlap 은 그 파일에 든 번호를 그대로 보임
  cat > "$X/work/scripts/issues.sh" <<'FAKE'
#!/usr/bin/env bash
[ "$1" = overlap ] || exit 1
if [ "${OVERLAP_LIST_ONLY:-0}" = 1 ]; then printf '50\t## 영향 범위\\u001f없음\n' > "$OVERLAP_ISSUES"; exit 0; fi
echo "목록에 든 이슈: $(cut -f1 "$OVERLAP_ISSUES" | tr '\n' ' ')"
FAKE
  printf '## 목적\n\n본문.\n' > "$F1"; cp "$F1" "$F2"
  out="$( cd "$X/work" && PATH="$S:$PATH" GH_LIB_TEST=1 WORKTREE_DIR="$X/wt" STUB_CREATE_ROW=1 STUB_SEQ=1 EPIC_DRAFT_DIR="$X/dr" bash scripts/epic.sh start 10 1 sib-a "$F1" 2 sib-b "$F2" --assignee none --session abc12345 2>&1 )"; rc=$?
  n0="$(awk -F'\t' '$6=="첫째 일" {print $1}' "$S/all.tsv" | tail -1)"; n1="$(awk -F'\t' '$6=="둘째 일" {print $1}' "$S/all.tsv" | tail -1)"
  [ "$rc" = 0 ] && [ -n "$n0" ] && [ -n "$n1" ] && [ -s "$X/wt/first-$n0.txt" ] && [ -s "$X/wt/first-$n1.txt" ] || { bad "여러 줄 시작이 끝나지 않음 (종료 $rc)" "$out"; return; }
  grep -qE "목록에 든 이슈: 50 $n0 *\$" "$X/wt/first-$n0.txt" && ok "형제(앞 순번) — 자기 줄 · 부모가 받은 목록만 보임(뒤 순번 형제는 안 보임 · 차례로 돌린 전 판과 같음)" || bad "앞 순번 이슈의 겹침 목록이 다름" "$(grep -n '목록에 든' "$X/wt/first-$n0.txt")"
  grep -qE "목록에 든 이슈: 50 $n0 $n1 *\$" "$X/wt/first-$n1.txt" && ok "형제(뒤 순번) — 앞 순번 형제 이슈(#$n0)가 겹침 검사 목록에 보임" || bad "형제 이슈가 목록에 없음" "$(grep -n '목록에 든' "$X/wt/first-$n1.txt")"
  # 형제가 인자 검사에서 일찍 죽어도 <순번>.end 가 남는다 — 안 남으면 뒤 형제가 최대 2분 헛기다림
  local SD="$W/e977sib-end"; rm -rf "$SD"; mkdir -p "$SD"
  ( cd "$X/work" && PATH="$S:$PATH" GH_LIB_TEST=1 START_SIB_DIR="$SD" START_SIB_IDX=0 bash scripts/start.sh --no-such-option >/dev/null 2>&1 )
  [ -e "$SD/0.end" ] && ok "형제가 인자 검사에서 일찍 죽어도 .end 가 남음(뒤 형제가 헛기다리지 않음)" || bad "일찍 죽은 형제의 .end 가 없음 — 뒤 형제가 최대 2분 기다림" "$(ls "$SD")"
}
# 여러 줄 start — 앱 이슈를 모르고 나란히 열기 전에 한 번 멈춤 (#1201) — 실제 issues.sh · 실제 git · 가짜 start.sh · 가짜 gh
t_epic_parastop() {
  echo "[epic] #1201 — 여러 줄 start: 진행 중 앱 이슈가 있으면 이슈를 만들기 전에 멈춤 · --parallel 이면 지나가고 앱 줄에만 「나란히」 를 넘김"
  local S="$W/e1201-stub" X="$W/e1201" SC out rc FA FT US=$'\037' DR="$W/e1201-drafts"
  mkepic_stub "$S"
  mkrepo e1201 || { bad "시험 레포 준비 실패"; return; }
  SC="$X/work/scripts"
  ( cd "$X/work" && git checkout -q -b issue/10-app prod && echo "// a" >> backend/src/main/java/A.java && git add -A && git commit -qm "#10 앱 커밋" && git push -q origin issue/10-app 2>/dev/null && git checkout -q prod \
    && git remote set-url origin https://github.com/test/sample.git ) || { bad "시험 브랜치 준비 실패"; return; }
  cat > "$SC/start.sh" <<STUBSH
#!/usr/bin/env bash
S="$S"
[ "\$1" != prep ] || exit 0
echo "\$2 CHECKED=\${START_PARALLEL_CHECKED:-} NOTE=\${START_PARALLEL_NOTE:-}" >> "\$S/start-env"
echo "\$*" >> "\$S/start-log"
case "\$2" in one-a) k=71 ;; two-b) k=72 ;; *) k=79 ;; esac
echo "이슈 #\$k 생성: \$4 · 담당 dev1 · 에픽 #\${10}"
STUBSH
  chmod +x "$SC/start.sh"
  cp "$S/body-30.md" /dev/null 2>/dev/null
  # 에픽 30 — 「남은 일」 둘(2 · 3번 줄)을 만든다
  cat > "$S/body-30.md" <<'B'
종류: 끝이 있는 기능

## 개요

시작 에픽.

## 남은 일

| 할 일 | 왜 | 지금 | 이슈 |
|---|---|---|---|
| 이미 일 | 이유 | 개발 | #41 |
| 일 하나 | 이유 하나 | 시작 전 | — |
| 일 둘 | 이유 둘 | 시작 전 | — |

## 끝난 일

아직 없다.

## 경과

- 2026-12-01 만듦(#30)

## 완료 조건

- [ ] 하나
B
  printf '30\topen\t-\t-\t에픽\t시작 에픽\n71\topen\t-\t30\t기능\t일 하나\n72\topen\t-\t30\t기능\t일 둘\n' >> "$S/all.tsv"
  for k in 71 72; do printf '에픽: #30\n\n## 목적\n\n본문.\n' > "$S/body-$k.md"; done
  printf '10\t## 목적%sx%s## 영향 범위%sbackend/src/main/java/A.java\t앱 이슈 열\t%s\n' "$US" "$US" "$US" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$S/hasline.tsv"
  FA="$W/e1201-app.md"; FT="$W/e1201-tool.md"
  printf '## 목적\n\n본문.\n\n## 영향 범위\nbackend/src/main/java/B.java\n' > "$FA"; printf '## 목적\n\n본문.\n\n## 영향 범위\nAI 도구 — scripts/start.sh\n' > "$FT"
  mr() { ( cd "$X/work" && PATH="$S:$PATH" GH_LIB_TEST=1 EPIC_DRAFT_DIR="$DR" NO_FETCH=1 bash "$SC/epic.sh" "$@" ); }
  rm -f "$S/start-log" "$S/start-env"
  out="$(mr start 30 2 one-a "$FA" 3 two-b "$FA" --assignee dev1 2>&1)"; rc=$?
  [ "$rc" = 4 ] && grep -qF "#10 앱 이슈 열" <<< "$out" && [ ! -e "$S/start-log" ] && ok "start 여러 줄 — 진행 중 앱 이슈가 있으면 종료 4 · 번호 · 제목을 보이고 start.sh new 를 한 번도 부르지 않음(이슈 0건)" || bad "멈추지 않았거나 이슈를 만듦 (종료 $rc)" "$out $(cat "$S/start-log" 2>/dev/null)"
  rm -f "$S/start-log" "$S/start-env"; rows30() { sed -i 's/^| 일 하나 | 이유 하나 | 시작 전 | #71 |$/| 일 하나 | 이유 하나 | 시작 전 | — |/; s/^| 일 둘 | 이유 둘 | 시작 전 | #72 |$/| 일 둘 | 이유 둘 | 시작 전 | — |/' "$S/body-30.md"; }
  out="$(mr start 30 2 one-a "$FA" 3 two-b "$FA" --assignee dev1 --parallel 2>&1)"; rc=$?
  [ "$rc" = 0 ] && [ "$(grep -c '^new ' "$S/start-log")" = 2 ] && ok "start 여러 줄 --parallel — 지나가 두 줄을 시작" || bad "--parallel 로 지나가지 못함 (종료 $rc)" "$out"
  grep -q '^one-a CHECKED=1 NOTE=#10 · 같이 연 앱 이슈 2건$' "$S/start-env" && grep -q '^two-b CHECKED=1 NOTE=#10 · 같이 연 앱 이슈 2건$' "$S/start-env" && ok "start 여러 줄 --parallel — 같이 여는 앱 줄끼리도 「같이 연 앱 이슈 2건」 이 남고 줄마다 다시 검사하지 않음(CHECKED=1)" || bad "나란히 값이 다름" "$(cat "$S/start-env")"
  rm -f "$S/start-log" "$S/start-env"; rows30
  out="$(mr start 30 2 one-a "$FA" 3 two-b "$FT" --assignee dev1 --parallel 2>&1)"; rc=$?
  grep -q '^one-a CHECKED=1 NOTE=#10$' "$S/start-env" && grep -q '^two-b CHECKED=1 NOTE=$' "$S/start-env" && ok "start 여러 줄 --parallel — AI 도구 줄에는 「나란히」 를 남기지 않음 · 앱 줄은 진행 중 #10 만" || bad "AI 도구 줄에 나란히가 있거나 앱 줄 값이 다름" "$(cat "$S/start-env")"
  rm -f "$S/start-log" "$S/start-env"; rows30
  out="$(mr start 30 2 one-a "$FT" 3 two-b "$FT" --assignee dev1 2>&1)"; rc=$?
  [ "$rc" = 0 ] && [ "$(grep -c '^new ' "$S/start-log")" = 2 ] && ok "start 여러 줄 — AI 도구 변경 줄만이면 멈추지 않음" || bad "AI 도구 줄이 멈춤 (종료 $rc)" "$out"
}

bundle_epic() { t_epic; t_epic_ops; t_epic_start; t_start_new; t_epic_780; t_epic_many; t_start_same; t_start_siblings; t_epic_parastop; }
