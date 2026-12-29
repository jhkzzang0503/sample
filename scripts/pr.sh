#!/usr/bin/env bash
# PR 한 번에 — 혼입 검사 → 보안 검사 → (prod 면) 최신 QAS 포함 · 충돌 모의 머지 확인 → PR 생성 → (qa 면) 머지 결과 빌드 확인 → (dev 에 --merge 면) 머지 → 이슈 댓글.
# qa · prod PR 은 올리기만 한다 — 머지는 릴리스 담당이 「PR 브리핑해」 → review.sh approve --merge 로 (지침 3.10).
# 보안 검사(check-security.sh) 실패면 PR 을 만들지 않는다. 「확인」 항목은 AI 가 판단을 PR 본문에 덧붙인다.
# AI 작업 지침(docs/ai-work-guide.md) 3.3 · 3.4 · 3.7 · 3.8 의 PR 단계를 그대로 실행한다. dev · qa PR 앞에서 git merge-tree 로 충돌을 미리 본다(3.15 · Git 2.38 이상 · 충돌이면 PR 을 만들지 않음). 본문에는 닫는 키워드를 쓰지 않는다.
#
#   bash scripts/pr.sh <이슈 브랜치> <이슈 번호> <dev|qa|prod> [옵션]
#   --merge          PR 을 만든 뒤 머지까지 — dev 만 (qa · prod 는 거부: 릴리스 담당 승인 · 머지)
#   --temp <브랜치>  충돌 해결 임시 브랜치(conflict/…)를 소스로 PR (대상은 dev · qa 만)
#   --base <기준>    혼입 검사 기준 (기본 origin/prod · 핫픽스는 분기한 PROD- 태그) — origin/prod 의 조상만 · 그 밖(이슈 브랜치 중간 커밋 · qa · dev)은 거부 (#503)
#   --title <요약>   PR 제목 요약 (기본: 이슈 제목) → 「#<번호> <요약> → <대상>」
#   --dry-run        GitHub 을 바꾸지 않음 — 혼입 검사 · 빌드 판정 · PR 내용만 출력 (빌드도 안 함)
#   --bundle         (prod · 앱 이슈 브랜치만 · 사람이 묶으라고 했을 때만 — 지침 3.7-1 · #1456) 앞 이슈 위에 쌓은 이슈를 맨 위 PR 한 장으로: 선행이 prod 에 아직 없어도 멈추지 않고
#                    본문 「함께 들어가는 이슈」 절에 품은 이슈의 번호 · 제목을 모두 적는다. 최신 QAS 포함 · 혼입 · 보안 · prod 충돌 확인은 그대로 멈춤 · 승인은 review.sh 가 그 목록을 다시 세어 같을 때만
#   --decided <글> · --removed <글>   이슈 세션 보고의 「스스로 정한 것」 · 「지우거나 합친 것」(없으면 「없음」) — PR 본문의 「이슈 세션 보고」 절에 쓰고 승인 카드에 보임 (#559 · 지침 3.4-2)
#   --decided-file <파일> · --removed-file <파일>   긴 글은 파일로 · 다시 실행할 때 안 주면 앞의 내용을 남김 · 「<!--」 · 닫는 키워드 + #번호는 거부
#   (본문 확인 #381) 이슈 세션을 연 뒤 이슈 본문(댓글 제외)이 바뀌었으면 PR 을 만들지 않고 멈춤 → 다시 읽고 bash scripts/start.sh ack <번호> 후 다시. 기록이 없거나 조회 실패면 경고만 하고 진행
#   (스크립트 시험) scripts/ 를 바꾼 AI 도구 변경의 prod · qa+prod 는 tool-tests.sh 를 직접 돌려 PR 본문에 「스크립트 시험: <묶음> 통과 N · 실패 M · 새 실패 K (기준 prod <커밋>)」 줄을 쓴다 — 손으로 쓴 결과는 받지 않음(--tests 없음) · 새 실패 0 이 prod 머지 조건 (#334 · 지침 3.18)
#   (지침 점검) AI 도구 변경의 prod · qa+prod 는 guide-check.sh --diff 의 네 줄 「지침 크기: 전 → 후」 · 「지침 점검: … N건」 · 「핵심 규칙: N개 중 없음 · 읽는 파일 밖 · 목록 변경」 · 「지침 변경: 지운 줄 · 더한 줄 · 파일」 을 PR 본문에 쓴다 — pr.sh 는 경고만 하고 막지 않음(핵심 규칙은 승인 카드가 PR head 로 다시 돌려 🔴 · #678) · 점검이 안 되면 빼고 진행 (#379)
#   대상 qa+prod     AI 도구 변경(지침 3.4-7 · 파일이 모두 AGENTS.md · README.md · docs · scripts — build.sh 제외)만: qa PR · prod PR 을 차례로 올린다.
#                    일반 이슈에 주면 이유를 출력하고 거부. 승인은 브리핑 카드 한 장 → review.sh approve qa+prod (지침 3.10)
#   예) bash scripts/pr.sh issue/3-title-limit 3 dev --merge
#       bash scripts/pr.sh issue/3-title-limit 3 qa                         (qa PR 만 · 머지는 릴리스 담당)
#       bash scripts/pr.sh issue/3-title-limit 3 qa --temp conflict/3-qa
#
# qa 빌드 확인 (#56 · #165): PR 을 초안으로 올리고 GitHub 가 계산한 머지 결과(refs/pull/N/merge)를 「깨지는지」만 빠르게 검사 → 통과하면 초안 해제:
#   바뀐 쪽만 — BE 바뀜 compileJava · FE 바뀜 tsc --incremental · 문서 · 스크립트만이면 건너뜀 (scripts/check-build.sh · 레포 밖 고정 검사 폴더 재사용)
#   실패 · 충돌이면 초안으로 두고 멈춤 (브리핑에 ❌ draft). 배포용 전체 빌드는 release.sh 에서만 · build/ 는 건드리지 않음
#   앞 이슈 위에 쌓은 이슈(#1205)의 qa PR 이 앞 장이 qa 에 들기 전이면: PR 은 초안 없이 미리 올리고 충돌 사전 확인 · 빌드 확인은 건너뜀(앞 장이 빠진 qa 로는 헛결과) — 본문에 「빌드 확인: 승인 때 확인」 · review.sh approve 가 머지 직전에 그때의 qa 와 합친 결과로 돌림
# prod PR 사전 확인 (PR 을 만들기 전): ① 이슈 브랜치(issue/…)가 최신 QAS- 태그에 들어 있어야 함 (핫픽스는 해당 없음)
#   ② origin/prod 와 모의 머지(git merge-tree)해 충돌이 나면 PR 을 만들지 않고 멈춤
#   → 충돌이면 지침 3.15-5 순서: 이슈 브랜치에 origin/prod 머지 → qa 재반영 → QAS → prod
# qa · prod PR 을 올린 뒤 마지막 줄 「다음: …」 — 계정이 릴리스 담당(maintain)이면 PR 을 쌓아 두고 「검수 카드 올려」 요청 때 확인사항 → PR 브리핑 선택 창, 개발자(write)면 PR 요청까지.
#   릴리스(QAS · PROD)는 「검수 · 운영 릴리스 만들어줘」 요청이 있을 때만 (지침 0장 · 3.10).
# 열린 PR 이 이미 있으면(재실행 #403) 본문의 검사 · 시험 줄(혼입 · 보안 · 빌드 확인 · 스크립트 시험)만 이번 결과로 바꿔 쓴다 — 그 밖의 본문은 그대로
# 「머지 후 브랜치 삭제」: conflict 임시 브랜치는 켬, 그 밖은 끔 (qa · prod 머지의 삭제 규칙은 review.sh 가 적용).
#   --temp 는 시작 전에 그 conflict 브랜치가 어느 작업 폴더에 체크아웃돼 있는지 보고, 있으면 멈춰 되돌리는 명령을 안내 (#100)
# 보고 틀 (#382): 끝나면(성공 · 도중 멈춤 모두 · --dry-run 제외) 원래 세션에 보낼 보고 틀을 출력 — HEAD 전체 SHA · PR · 검사 결과는 채워져 있고 「한 일」 · 「확인한 것」 · 「못 한 것」 · 「스스로 정한 것」 · 「지우거나 합친 것」만 채워 보냄
#   (검사 출처 #503) 혼입 · 보안 검사 · 스크립트 시험 실행기 · AI 도구 변경 판정은 origin/prod 의 scripts/ 판으로 실행 — 이슈 브랜치가 고친 검사의 새 판정은 시험 묶음으로만 확인
#   (도구 판 #1356) 이슈가 scripts/ 를 고치지 않았는데 실행한 판이 origin/prod 와 다르면 origin/prod 판으로 한 번 다시 실행(「도구 판: …」 한 줄) · 고친 이슈는 실행한 판 그대로
#   (GitHub 예상 충돌 #1356) dev · qa 사전 확인이 깨끗해도 공통 조상이 여럿이고 그 하나만 기준으로 합치면 충돌이면 PR 을 만들지 않고 conflict-merge.sh 로 안내(종료 1 · 표본으로 맞춘 추정 · PR_PREDICT_MAX_BASES 기본 10)
# 종료 코드: 0 성공 · 1 혼입 검사 · 보안 검사 · 빌드 · 머지 실패 (보고하고 멈춤) · 2 인자 · git · GitHub 오류
# 종류: 일하는 명령
set -uo pipefail
# WSL 에서 실행하면 git 로그인 · 경로가 달라 엉뚱한 결과가 난다 → 멈춤 (Git Bash 로 실행)
if [ "$(uname -s)" = Linux ] && grep -qi microsoft /proc/version 2>/dev/null && [ "${ALLOW_WSL:-0}" != 1 ]; then
  printf 'ERROR: %s\n' "WSL 에서 실행됐습니다. Git Bash 의 bash 로 실행하세요 — Git Bash 창에서 실행하거나, PowerShell · cmd 는 PATH 맨 앞에 C:\\Program Files\\Git\\bin 추가(README 「Windows 에서 실행」) 또는 scripts\\sh 사용" >&2; exit 2
fi

die()  { R_WHY="$1"; printf 'ERROR: %s\n' "$1" >&2; exit "${2:-2}"; }
glog() { [ "$DRY" = 0 ] && [ -f "$HERE/gate-log.sh" ] && bash "$HERE/gate-log.sh" add pr.sh "$1" "${N:-}" 막음 "$2" || true; }   # 잡은 것 기록 (#891) — 검사로 멈출 때 한 줄 · 실패해도 멈추지 않음
usage() { sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; }

B="" N="" TGT="" T="" BASE="" TITLE="" MERGE=0 DRY=0 DECIDED="" REMOVED="" BUNDLE=0
ARGS=("$@")   # 도구 판 맞춤(#1356)이 같은 인자로 다시 실행할 때 쓴다
report_text() {   # report_text <옵션> <글> → 글 (PR 본문에 넣으면 안 되는 것이 있으면 멈춤)
  local low="${2,,}"
  [ -n "${2//[[:space:]]/}" ] || die "$1 의 글이 비었습니다 — 없으면 「없음」"
  [[ "$2" != *'<!--'* ]] || die "$1 의 글에 「<!--」 는 쓸 수 없습니다"
  [[ ! "$low" =~ (close|closes|closed|fix|fixes|fixed|resolve|resolves|resolved)[[:space:]:]*([a-z0-9_.-]+/[a-z0-9_.-]+)?#[0-9] ]] || die "$1 의 글에 닫는 키워드 + #번호가 있습니다 — 머지 때 이슈가 닫힙니다 (지침 2장). 고쳐서 다시"
  printf '%s' "$2"
}
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --merge) MERGE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    --bundle) BUNDLE=1; shift ;;
    --temp) [ $# -ge 2 ] || die "--temp 뒤에 임시 브랜치를 적으세요"; T="${2#origin/}"; shift 2 ;;
    --base) [ $# -ge 2 ] || die "--base 뒤에 기준을 적으세요"; BASE="$2"; shift 2 ;;
    --title) [ $# -ge 2 ] || die "--title 뒤에 요약을 적으세요"; TITLE="$2"; shift 2 ;;
    --decided) [ $# -ge 2 ] || die "--decided 뒤에 글을 적으세요"; DECIDED="$(report_text "$1" "$2")" || exit 2; shift 2 ;;
    --removed) [ $# -ge 2 ] || die "--removed 뒤에 글을 적으세요"; REMOVED="$(report_text "$1" "$2")" || exit 2; shift 2 ;;
    --decided-file) [ $# -ge 2 ] && [ -f "$2" ] || die "--decided-file 뒤에 있는 파일을 적으세요"; DECIDED="$(report_text "$1" "$(cat "$2")")" || exit 2; shift 2 ;;
    --removed-file) [ $# -ge 2 ] && [ -f "$2" ] || die "--removed-file 뒤에 있는 파일을 적으세요"; REMOVED="$(report_text "$1" "$(cat "$2")")" || exit 2; shift 2 ;;
    --tests) die "--tests 는 없어졌습니다 — scripts/ 를 바꾼 AI 도구 변경의 스크립트 시험 줄은 도구가 직접 돌려 씁니다 (tool-tests.sh · 지침 3.18)" ;;
    -*) die "알 수 없는 옵션: $1 (-h 로 사용법)" ;;
    *) if [ -z "$B" ]; then B="${1#origin/}"; elif [ -z "$N" ]; then N="$1"; elif [ -z "$TGT" ]; then TGT="${1#origin/}"
       else die "인자가 너무 많습니다: $1"; fi; shift ;;
  esac
done
[ -n "$B" ] && [ -n "$N" ] && [ -n "$TGT" ] || { usage; die "이슈 브랜치 · 이슈 번호 · 대상(dev|qa|prod)이 필요합니다"; }
[[ "$N" =~ ^[0-9]+$ ]] || die "이슈 번호는 숫자만: $N"
case "$TGT" in dev|qa|prod|qa+prod) ;; *) die "대상은 dev · qa · prod · qa+prod: $TGT" ;; esac
[ -z "$T" ] || [ "$TGT" != prod ] || die "--temp 는 dev · qa 대상에만 씁니다"
if [ "$BUNDLE" = 1 ]; then   # 묶음(#1456) — prod · 이슈 브랜치 · 기준 prod 일 때만
  [ "$TGT" = prod ] || die "--bundle 은 prod 대상에만 씁니다 (qa · dev · qa+prod 는 묶지 않음 — 지침 3.7-1)"
  case "$B" in issue/*) ;; *) die "--bundle 은 이슈 브랜치(issue/…)에만 씁니다 — $B" ;; esac
  [ -z "$BASE" ] || die "--bundle 에는 --base 를 쓰지 않습니다"
fi
if [ "$MERGE" = 1 ] && [ "$TGT" != dev ]; then
  die "$TGT 머지는 릴리스 담당이 합니다 — PR 만 올리고(--merge 빼고) 「PR 브리핑해」 → review.sh approve --merge (지침 3.10)"
fi

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "git 레포 안에서 실행하세요"
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"
# 이어 쌓기 확인(선행 본문 · 브랜치 · 커밋 관계 · 결과)을 이 명령의 하위 셸끼리 나눠 쓰는 폴더 — 명령이 끝나면 지워진다. 키에 커밋 · 브랜치 목록이 들어 있어 fetch 로 바뀌면 앞 결과를 쓰지 않는다(#1246)
export STACK_MEMO_DIR="$TMP/stack-memo"; mkdir -p "$STACK_MEMO_DIR" 2>/dev/null || unset STACK_MEMO_DIR

# ---- 보고 틀 (#382) — 끝날 때(EXIT) 출력. qa+prod 가 부른 하위 실행은 PR_REPORT_OUT 파일에 자기 줄만 쓰고, 부른 쪽이 모아 한 번 출력 ----
R_STAGE="본문 확인" R_WHY="" R_PR="" R_STATE="" R_CONF="" SHA="" MIXLINE="" SECLINE="" BUILDLINE="" TESTLINES="" DEVVERLINE=""
report_rows() {   # report_rows <종료 코드>
  local t="[$TGT]" l
  if [ -n "$R_PR" ]; then echo "- $t PR: #$R_PR · $R_STATE"; else echo "- $t PR: 없음"; fi
  echo "- $t ${MIXLINE:-혼입 검사: 실행 전}"
  echo "- $t ${SECLINE:-보안 검사: 실행 전}"
  echo "- $t 충돌: ${R_CONF:-확인 전}"
  [ -z "$BUILDLINE" ] || echo "- $t $BUILDLINE"
  if [ -n "$TESTLINES" ]; then while IFS= read -r l; do echo "- $t $l"; done <<< "$TESTLINES"
  else echo "- $t 스크립트 시험: 이 실행에서 돌리지 않음"; fi
  [ -z "$DEVVERLINE" ] || echo "- $t $DEVVERLINE"
  [ "$1" = 0 ] || echo "- $t 멈춘 단계: $R_STAGE — ${R_WHY:-위 오류 출력 참고} (종료 코드 $1)"
}
report() {   # report <종료 코드>
  [ "$DRY" = 0 ] || return 0
  [ "${REEXEC:-0}" = 0 ] || return 0   # origin/prod 판으로 다시 실행했으면 보고 틀은 그 실행이 이미 냈다 (#1356)
  if [ -n "${PR_REPORT_OUT:-}" ]; then report_rows "$1" > "$PR_REPORT_OUT"; return 0; fi
  local head="${SHA:-$(git rev-parse --verify --quiet "origin/${T:-$B}")}"
  echo
  echo "걸린 시간: $((SECONDS / 60))분 $((SECONDS % 60))초"   # (#1291) 보고 틀 앞 한 줄 — 틀 · 마지막 줄 · 종료 코드는 그대로 (qa+prod 의 하위 실행 · --dry-run 은 내지 않음)
  echo "---- 원래 세션에 보낼 보고 (「한 일」 · 「확인한 것」 · 「못 한 것」 · 「스스로 정한 것」 · 「지우거나 합친 것」만 채워 그대로 보냄 · 지침 3.16) ----"
  echo "#$N 보고 — 대상 $TGT · $([ "$1" = 0 ] && echo 완료 || echo 멈춤)"
  echo "- HEAD: ${head:-확인 못 함} (origin/${T:-$B})"
  if [ "$TGT" = qa+prod ]; then
    cat "$TMP/rep.qa" "$TMP/rep.prod" 2>/dev/null
    [ "$1" = 0 ] || echo "- 멈춘 단계: $R_STAGE — ${R_WHY:-위 오류 출력 참고} (종료 코드 $1)"
  else report_rows "$1"; fi
  echo "한 일:"
  echo "확인한 것 (실행한 명령과 결과 · 확인하지 않은 원인은 「추정」):"
  echo "못 한 것:"
  echo "스스로 정한 것 (없으면 「없음」):"
  echo "지우거나 합친 것 — 전 · 후 문장 (없으면 「없음」):"
  echo "사람이 할 일: 원래 세션의 지시 대기"
  echo "----"
}
trap 'rc=$?; report "$rc"; rm -rf "$TMP"' EXIT

# 검사 · 판정은 origin/prod 판으로 (#503) — 이슈 브랜치(작업 폴더)가 고친 검사로 자기를 검사하지 않는다.
[ "${NO_FETCH:-}" = 1 ] || { git fetch --quiet origin prod && { git fetch --quiet --tags origin 2>/dev/null || true; }; } || die "origin/prod 를 받지 못했습니다 (GitHub 연결 확인)"
git rev-parse --verify --quiet "origin/prod^{commit}" >/dev/null || die "origin/prod 를 찾을 수 없습니다"
# --base (#503) — prod 의 조상(PROD- 태그 포함)만. 중간 커밋 · qa · dev 를 주면 검사 범위가 줄고 최신 QAS 확인이 빠진다. 뒤 단계는 커밋 SHA 로 고정.
if [ -n "$BASE" ]; then
  bsha="$(git rev-parse --verify --quiet "$BASE^{commit}")" || die "기준을 찾을 수 없습니다: $BASE"
  git merge-base --is-ancestor "$bsha" origin/prod || die "--base 는 PROD- 태그(또는 prod 의 조상 커밋)만 — $BASE 는 origin/prod 에 없는 커밋"
  BASE="$bsha"
fi
if [ -n "$(git ls-tree --name-only origin/prod scripts/)" ]; then
  mkdir -p "$TMP/prod" && git archive origin/prod scripts > "$TMP/prod.tar" && tar -xf "$TMP/prod.tar" -C "$TMP/prod" || die "origin/prod 의 scripts/ 를 내려받지 못했습니다"
fi
SCR="scripts"   # 안내에 적는 pr.sh · conflict-merge.sh 의 자리 — 판 맞춤이 정한다(고치지 않은 이슈는 원래 레포 폴더)
scr() { if [ "$SCR" = scripts ]; then printf 'scripts/%s' "$1"; else printf '"%s"/%s' "$SCR" "$1"; fi; }   # 안내에 적는 명령의 스크립트 자리 — 원래 레포 폴더 경로는 빈칸이 있어도 되게 따옴표로
# ---- 도구 판 맞춤 (#1356) — scripts/ 를 고치지 않은 이슈는 origin/prod 판 pr.sh 로 돈다 ----
# 앞 이슈 위에 쌓은 이슈의 작업 폴더는 갈라진 때의 scripts/ 를 그대로 들고 있어 이미 고친 문제로 멈춘다(#1254). 검사는 전부터 prod 판이고(#503) 여기서는 pr.sh 자신을 맞춘다.
#   이 이슈가 scripts/ 를 고쳤으면(이 이슈 번호의 커밋이 scripts/ 를 건드림 — 머지 커밋 · 앞 이슈의 커밋은 세지 않음 · 실행한 폴더의 scripts/ 에 커밋 안 한 변경) 실행한 판 그대로 돌고 한 줄로 알린다.
#   아니고 실행한 판이 origin/prod 와 다르면 위에서 푼 prod 판을 같은 인자로 한 번 다시 실행한다(표준 입력 · 종료 코드 · 보고 틀은 그 실행 것 그대로 · 임시 폴더는 이 실행이 끝나며 지움).
#   다시 실행된 쪽은 그 폴더에 적힌 커밋(.prod-version)과 표시(AX_TOOL_PROD)가 둘 다 지금의 origin/prod 일 때만 그대로 간다 — 표시만 밖에서 들어와 있으면 믿지 않는다.
#   prod 판을 읽지 못하면 위의 fetch · 내려받기에서 멈춘다(옛 판으로 넘어가지 않음).
tool_align() {
  local psha ptree st chg="" pre cur="" ref c main
  psha="$(git rev-parse --verify --quiet "origin/prod^{commit}")" || die "origin/prod 를 찾을 수 없습니다"
  ptree="$(git rev-parse --verify --quiet "origin/prod:scripts")" || return 0   # origin/prod 에 scripts/ 가 없으면 맞출 판이 없다
  [ -f "$TMP/prod/scripts/pr.sh" ] || return 0
  # 이 이슈가 scripts/ 를 고쳤나 — 이 이슈 번호의 커밋(「#<번호> 」 로 시작 · 머지 빼고)이 scripts/ 를 건드렸을 때만. prod 를 받은 머지 커밋 · 앞 이슈의 커밋은 세지 않는다
  #   (앞 이슈의 도구 변경은 아직 승인 전이라 그 위에 쌓은 이슈가 그것으로 돌 까닭이 없다). push 전 커밋도 보려고 로컬 이슈 브랜치도 함께 본다.
  for ref in "origin/$B" "refs/heads/$B"; do
    git rev-parse --verify --quiet "$ref^{commit}" >/dev/null || continue
    c="$(git log --no-merges -E --grep="^#$N( |\$)" --format=%h -1 "origin/prod..$ref" -- :/scripts 2>/dev/null)" || die "도구 판을 확인하지 못했습니다 — 이슈 브랜치의 커밋을 읽지 못함 (옛 판으로 진행하지 않음)" 2
    [ -z "$c" ] || chg="이 이슈(#$N)의 커밋이 scripts/ 를 고침"
  done
  if [ -z "$chg" ]; then   # 고치지 않은 이슈의 안내는 start.sh 의 단계 지시와 같은 자리(원래 레포 폴더)의 것으로 적는다 — 작업 폴더의 옛 판 · 임시 폴더 경로가 안내에 나오지 않게
    main="$(cd "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")" 2>/dev/null && pwd)" && [ -f "$main/scripts/pr.sh" ] && SCR="$(cygpath -m "$main" 2>/dev/null || printf '%s' "$main")/scripts"
  fi
  if [ -f "$HERE/.prod-version" ]; then
    st="$(head -1 "$HERE/.prod-version" 2>/dev/null)"
    if [ "$st" = "$psha" ] && [ "${AX_TOOL_PROD:-}" = "$psha" ] && [ -z "$chg" ]; then return 0; fi
    die "도구 판을 확인하지 못했습니다 — 다시 실행된 판(${st:0:9})이 지금의 origin/prod(${psha:0:9})와 다르거나 표시가 없음 · 옛 판으로 진행하지 않음 · 같은 명령을 다시 실행" 2
  fi
  pre="$(git -C "$HERE" rev-parse --show-prefix 2>/dev/null)" || pre=""
  if [ "$pre" = scripts/ ]; then
    [ -n "$chg" ] || [ -z "$(git -C "$HERE" status --porcelain --untracked-files=no -- . 2>/dev/null)" ] || chg="실행한 폴더의 scripts/ 에 커밋 안 한 변경이 있음"
    cur="$(git -C "$HERE" rev-parse --verify --quiet HEAD:scripts)" || cur=""
  fi
  if [ -n "$chg" ]; then
    SCR="scripts"
    [ -n "${PR_REPORT_OUT:-}" ] || echo "도구 판: 실행한 폴더의 것 그대로 ($HERE) — $chg"
    return 0
  fi
  [ -z "$cur" ] || [ "$cur" != "$ptree" ] || return 0
  printf '%s\n' "$psha" > "$TMP/prod/scripts/.prod-version" || die "도구 판 표시를 쓰지 못했습니다 — 옛 판으로 진행하지 않음"
  echo "도구 판: origin/prod ${psha:0:9} 판으로 다시 실행 — 실행한 판($HERE)이 origin/prod 와 다르고 이 이슈는 scripts/ 를 고치지 않음"
  REEXEC=1
  trap 'exit 130' INT TERM HUP
  AX_TOOL_PROD="$psha" bash "$TMP/prod/scripts/pr.sh" "${ARGS[@]+"${ARGS[@]}"}"
  exit $?
}
tool_align
# ---- /도구 판 맞춤 ----
# temp_next <dev|qa> — 임시 브랜치로 갈 때 이슈 세션이 할 일을 끝까지 적는다 (#1356 · 명령은 판 맞춤이 정한 자리 SCR 의 것으로)
temp_next() {
  echo "  다음(이슈 세션): ① bash $(scr conflict-merge.sh) $N $1 — 자동 머지가 깨끗하면 풀 것 없이 바로 임시 브랜치 PR 까지 감(conflict/$N-$1 · 지침 3.15)$([ "$1" = dev ] || echo ' → 임시 PR 번호를 보고')" >&2
  if [ "$1" = dev ]; then echo "    ② 이어서 머지: bash $(scr pr.sh) $B $N dev --temp conflict/$N-dev --merge" >&2
  else
    echo "    ② 보고 두 칸을 임시 PR 에도 붙임(안 붙이면 카드에 「⚠ 비어 있음」): bash $(scr pr.sh) $B $N qa --temp conflict/$N-qa --decided \"없음\" --removed \"없음\" (「없음」 자리에 보고 두 칸의 글)" >&2
    [ -z "${PR_REPORT_OUT:-}" ] || echo "    ③ qa+prod 로 올리던 것이면 prod PR 은 따로 올림: bash $(scr pr.sh) $B $N prod --decided \"없음\" --removed \"없음\" (「없음」 자리에 보고 두 칸의 글)" >&2
  fi
}
# origin/prod 에 그 파일이 아예 없을 때만 실행 폴더 것
prod_script() { if [ -f "$TMP/prod/scripts/$1" ]; then echo "$TMP/prod/scripts/$1"; else echo "$HERE/$1"; fi; }
# 판정 함수(gh-lib.sh)만 prod 판을 하위 셸에서 부른다 — 그 밖의 함수는 실행 폴더 것 그대로. 읽지 못하면 「아님」(엄격한 쪽). 이유는 TOOL_WHY
prod_judge() {   # prod_judge <gh-lib 함수> [인자…]
  local out rc
  out="$( . "$(prod_script gh-lib.sh)" >/dev/null 2>&1 || exit 2; "$@"; rc=$?; printf '%s' "${TOOL_WHY:-}"; exit "$rc" )"; rc=$?
  TOOL_WHY="$out"; return "$rc"
}

# 스크립트 시험 줄 (#334) — scripts/ 를 바꾼 AI 도구 변경이면 tool-tests.sh 가 이슈 브랜치와 기준(prod)에서 직접 돌려 만든다. 결과는 TESTLINES.
#   TOOL_TEST_LINES 가 있으면(qa+prod 가 하위 실행에 넘김 · 시험용) 그대로 쓴다 — 어차피 gh-lib.sh tool_tests_ok 의 형식 · 새 실패 0 판정을 받는다.
tool_test_lines() {   # tool_test_lines <이슈 브랜치>
  TESTLINES="${TOOL_TEST_LINES:-}"; [ -z "$TESTLINES" ] || return 0
  prod_judge is_tool_only "$1" "${BASE:-origin/prod}" && prod_judge tool_scripts_changed "$1" "${BASE:-origin/prod}" || return 0
  if [ "$DRY" = 1 ]; then TESTLINES="(--dry-run 이라 스크립트 시험을 돌리지 않음 — 실제 실행에서는 tool-tests.sh 가 「스크립트 시험:」 줄을 만듦)"; return 0; fi
  TESTLINES="$(TEST_CALLER=pr.sh env -u STACK_MEMO_DIR bash "$(prod_script tool-tests.sh)" "$1" ${BASE:+--base "$BASE"})" || { [ $? != 1 ] || glog "시험 새 실패" "$TGT PR · 새 실패 묶음이 또 새 실패"; die "스크립트 시험을 돌리지 못했습니다 — PR 을 만들지 않음 (위 출력 참고)"; }
  [ -n "$TESTLINES" ] || die "스크립트 시험 결과가 비었습니다 — PR 을 만들지 않음"
  printf '%s\n' "$TESTLINES" | sed 's/^/  /'
}

# dev 판 시험 줄 (#920) — AI 도구 변경이 scripts/ 를 바꿨으면 dev 판(앞서 머지된 다른 도구 변경이 합쳐진 상태)으로 바뀐 묶음을 한 번 더 돌린다. 결과는 DEVVERLINE · 막지 않음.
#   dev 머지 직후에는 출력 · 캐시만 하고(아래 머지 끝), 본문 줄은 qa · prod PR 을 만들 때 적는다. DEVVER_LINE 이 있으면(qa+prod 가 하위 실행에 넘김) 그대로 쓴다.
#   못 읽거나 못 돌면 「dev 판 시험 확인 못 함 (이유)」 한 줄 — 시험 실행기는 origin/prod 판이라 이 기능이 prod 에 들어가기 전에는 옵션이 없어 이 줄이 된다.
devver_line() {   # devver_line <이슈 브랜치>
  DEVVERLINE="${DEVVER_LINE:-}"; [ -z "$DEVVERLINE" ] || return 0
  prod_judge is_tool_only "$1" "${BASE:-origin/prod}" && prod_judge tool_scripts_changed "$1" "${BASE:-origin/prod}" || return 0
  if [ "$DRY" = 1 ]; then DEVVERLINE="(--dry-run 이라 dev 판 시험을 돌리지 않음 — 실제 실행에서는 tool-tests.sh --dev-version 이 「dev 판 시험(dev …):」 줄을 만듦)"; return 0; fi
  [ "${NO_FETCH:-}" = 1 ] || git fetch --quiet origin dev 2>/dev/null || true
  DEVVERLINE="$(TEST_CALLER=pr.sh env -u STACK_MEMO_DIR bash "$(prod_script tool-tests.sh)" "$1" ${BASE:+--base "$BASE"} --dev-version | head -1)" || DEVVERLINE=""
  case "$DEVVERLINE" in "dev 판 시험(dev "*|"dev 판 시험 확인 못 함 ("*) ;; *) DEVVERLINE="dev 판 시험 확인 못 함 (시험 도구가 dev 판 시험 줄을 만들지 못함)" ;; esac
  printf '  %s\n' "$DEVVERLINE"
}

# 기존 시험 지움 · 고침 줄 (#698) — scripts/tests 를 건드린 AI 도구 변경이면 test-change.sh 가 글만 비교해 한 줄을 만든다(막지 않음 · 시험을 돌리지 않음). 결과는 TESTCHG · 바뀐 것이 없으면 비움.
#   TEST_CHANGE_LINES 가 있으면(qa+prod 가 하위 실행에 넘김) 그대로 쓴다.
test_change_lines() {   # test_change_lines <이슈 브랜치>
  TESTCHG="${TEST_CHANGE_LINES:-}"; [ -z "$TESTCHG" ] || return 0
  TESTCHG="$(bash "$HERE/test-change.sh" "origin/$1" --base "${BASE:-origin/prod}" 2>/dev/null)" || { TESTCHG=""; echo "주의: 기존 시험 지움 · 고침 점검을 하지 못함 — PR 본문에서 빼고 진행 (test-change.sh)" >&2; return 0; }
  [ -z "$TESTCHG" ] || echo "주의: $TESTCHG (막지 않음 · 승인 카드 🟡 에서 확인)" >&2
}

# 지침 점검 줄 (#379) — AI 도구 변경이면 기준(prod)과 이슈 브랜치의 지침 크기 · 오류 후보 수. 결과는 GUIDELINES · 못 만들면 비우고 진행(막지 않음).
#   GUIDE_CHECK_LINES 가 있으면(qa+prod 가 하위 실행에 넘김) 그대로 쓴다.
guide_lines() {   # guide_lines <이슈 브랜치>
  GUIDELINES="${GUIDE_CHECK_LINES:-}"; [ -z "$GUIDELINES" ] || return 0
  prod_judge is_tool_only "$1" "${BASE:-origin/prod}" || return 0
  GUIDELINES="$(bash "$HERE/guide-check.sh" --diff "${BASE:-origin/prod}" --ref "origin/$1")" || { GUIDELINES=""; echo "주의: 지침 점검을 하지 못함 — PR 본문에서 빼고 진행 (guide-check.sh)" >&2; return 0; }
  printf '%s\n' "$GUIDELINES" | sed 's/^/  /'
  case "$GUIDELINES" in *"후보 0건 · 깨진 가리키기 0건"*) ;; *) echo "주의: 지침 점검 후보가 있음 — bash scripts/guide-check.sh cmd · refs 로 확인 (막지 않음)" >&2 ;; esac
  # 핵심 규칙 (#678) — PR 본문에는 표시만 · 없음 · 읽는 파일 밖은 승인 카드가 PR head 로 다시 돌려 🔴 보류로 막는다
  case "$GUIDELINES" in *"핵심 규칙: "*"없음 0 · 읽는 파일 밖 0 ·"*) ;; *) echo "주의: 핵심 규칙 점검에 걸림 — bash scripts/guide-check.sh core --ref origin/$1 (승인 카드에서 🔴 보류)" >&2 ;; esac
}

# ---- 이슈 본문 확인 (#381) — 이슈 세션이 읽은 뒤 본문이 바뀌었으면 PR 을 만들지 않는다 (dev · qa · prod · qa+prod · --dry-run 에서도) ----
# gh 가 없거나 로그인 전이면 body_check 가 「확인하지 못함」 경고 후 진행 (PR 생성 단계가 어차피 막는다)
( . "$HERE/gh-lib.sh" >/dev/null 2>&1; type body_check >/dev/null 2>&1 || exit 0; body_check "$N" ) || {
  R_WHY="이슈 본문이 바뀜 — 다시 읽고 start.sh ack $N"
  echo "이슈 본문이 바뀜 — PR 을 만들지 않고 멈춤. 다시 읽고(gh issue view $N) 맞춘 뒤 기준 갱신(bash scripts/start.sh ack $N) 후 다시 실행 (지침 3.16)" >&2; exit 1; }

# ---- qa+prod (#327) — AI 도구 변경만: qa PR · prod PR 을 차례로 올린다 (각각 이 스크립트를 qa · prod 대상으로 다시 실행) ----
if [ "$TGT" = qa+prod ]; then
  R_STAGE="qa+prod 확인"
  [ -z "$T" ] || die "qa+prod 에는 --temp 를 쓰지 않습니다 (충돌 임시 브랜치는 qa 대상으로 따로 — 지침 3.15)"
  # shellcheck disable=SC1091
  . "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
  case "$B" in issue/*) ;; *) die "qa+prod 는 이슈 브랜치(issue/…)만 — $B" ;; esac
  git rev-parse --verify --quiet "origin/$B" >/dev/null || die "origin/$B 를 찾을 수 없습니다 (push 먼저)"
  if ! prod_judge is_tool_only "$B" "${BASE:-origin/prod}"; then
    R_WHY="qa+prod 를 쓸 수 없음 — $TOOL_WHY"
    echo "qa+prod 를 쓸 수 없음 — $TOOL_WHY (일반 이슈는 qa → QAS → prod 순서: 지침 3.4 · 3.7)" >&2; exit 1
  fi
  # 앞 이슈 위에 쌓은 도구 변경은 선행이 prod 에 없으면 시작할 때 멈추고 어떤 PR 도 만들지 않는다 (#1205 — 쌓은 이슈의 qa PR 은 선행이 qa 에 없어도 올라가게 됐으므로 qa PR 만 남는 일이 없게 · 고치기 전과 같은 결과)
  subj="$(git log --no-merges --format=%s "origin/$B" "^${BASE:-origin/prod}" 2>/dev/null)" || { R_WHY="커밋 목록을 읽지 못함"; echo "qa+prod: 이슈 브랜치의 커밋을 읽지 못해 쌓은 이슈인지 알 수 없음 — PR 을 만들지 않고 멈춤" >&2; exit 1; }
  if [ -n "$subj" ] && grep -qvE "^#$N([^0-9]|$)" <<< "$subj"; then
    pend="$( . "$(prod_script gh-lib.sh)" >/dev/null 2>&1 || exit 2; type stack_pending >/dev/null 2>&1 || exit 2; stack_pending "$B" "$N" prod )"; rc=$?
    case "$rc" in
      0|4) ;;
      1) R_WHY="선행 이슈가 prod 에 아직 없음"; echo "qa+prod: 쌓은 이슈 — 선행 #$(printf '%s' "$pend" | tr '\n' ' ')의 커밋이 origin/prod 에 아직 없음 — qa · prod PR 을 만들지 않고 멈춤(그 이슈를 prod 에 먼저 반영한 뒤 다시 · 지침 3.2-3)" >&2; exit 1 ;;
      *) R_WHY="이어 쌓기 선행 확인 못 함"; echo "qa+prod: 선행 이슈를 읽지 못해 통과시키지 않음 — PR 을 만들지 않고 멈춤" >&2; exit 1 ;;
    esac
  fi
  echo "AI 도구 변경 — qa · prod PR 을 함께 올림 (QAS · PROD 릴리스 없음 · 승인은 카드 한 장 · 지침 3.4-7)"
  R_STAGE="스크립트 시험"; tool_test_lines "$B"; export TOOL_TEST_LINES="$TESTLINES"
  devver_line "$B"; export DEVVER_LINE="$DEVVERLINE"
  guide_lines "$B"; export GUIDE_CHECK_LINES="$GUIDELINES"
  test_change_lines "$B"; export TEST_CHANGE_LINES="$TESTCHG"
  SUBA=(); [ "$DRY" = 0 ] || SUBA+=(--dry-run); [ -z "$BASE" ] || SUBA+=(--base "$BASE"); [ -z "$TITLE" ] || SUBA+=(--title "$TITLE")
  [ -z "$DECIDED" ] || SUBA+=(--decided "$DECIDED"); [ -z "$REMOVED" ] || SUBA+=(--removed "$REMOVED")
  R_STAGE="qa PR"
  PR_REPORT_OUT="$TMP/rep.qa" PR_NO_NEXT=1 bash "$0" "$B" "$N" qa "${SUBA[@]+"${SUBA[@]}"}" || { R_WHY="qa PR 단계 실패 — prod PR 은 올리지 않음"; echo "qa PR 단계 실패 — prod PR 은 올리지 않음" >&2; exit 1; }
  R_STAGE="prod PR"
  PR_REPORT_OUT="$TMP/rep.prod" PR_NO_NEXT=1 bash "$0" "$B" "$N" prod "${SUBA[@]+"${SUBA[@]}"}" || { R_WHY="prod PR 단계 실패 — qa PR 은 이미 올라감"; echo "prod PR 단계 실패 — qa PR 은 이미 올라감 (원인 해결 뒤 같은 명령을 다시 실행하면 열린 PR 은 그대로 씀)" >&2; exit 1; }
  [ "$DRY" = 1 ] && exit 0
  echo "다음: qa PR · prod PR 을 올림 — 릴리스 담당(maintain)이면 쌓아 두었다가 「검수 카드 올려」 때 확인사항 → 「PR 브리핑」 카드 한 장(qa + prod)에서 사람이 고른 것만 review.sh approve qa+prod (AI 가 고르지 않음 · 지침 3.10) · 개발자면 PR 요청까지"
  echo "QAS · PROD 릴리스는 만들지 않음 — 완료는 prod 머지 뒤 issues.sh tool-done $N (지침 3.14-7)"
  exit 0
fi

# ---- 0. 충돌 임시 브랜치가 작업 폴더에 체크아웃돼 있으면 멈춤 (#100 — 머지의 브랜치 삭제가 그 폴더를 지움 · --dry-run 에서도) ----
if [ -n "$T" ]; then
  R_STAGE="작업 폴더 확인"
  # shellcheck disable=SC1091
  . "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
  gh_wt_guard check "$T" "$B" || { R_WHY="$T 가 작업 폴더에 체크아웃돼 있음"; exit 1; }
fi

# ---- 1. 혼입 검사 ----
CM=("$B" "$N"); [ -z "$BASE" ] || CM+=(--base "$BASE"); [ -z "$T" ] || CM+=(--temp "$T" --target "$TGT")
R_STAGE="혼입 검사"
# 이 레포의 origin/… (이슈 브랜치 · dev · qa)을 여기서 스스로 받는다 (#1404) — 아래의 선행 확인 · 충돌 사전 확인 · 커밋 목록이 이어 읽는다.
# 전에는 혼입 검사가 받아 주는 것에 기대고 있었다. 검사가 WSL 복사본에서 돌아도 · 어느 판의 검사가 돌아도 여기서 받은 것을 본다.
[ "${NO_FETCH:-}" = 1 ] || git fetch --quiet --prune origin || die "git fetch 실패 (GitHub 연결 확인) — origin 의 지금 것을 받지 못해 검사 · 충돌 확인을 하지 않음"
bash "$(prod_script check-mix.sh)" "${CM[@]}" | tee "$TMP/mix.txt"; rc="${PIPESTATUS[0]}"
case "$rc" in 0) ;; 1) MIXLINE="$(tail -1 "$TMP/mix.txt")"; R_WHY="혼입 검사 실패"; glog 혼입 "$TGT PR · 혼입 검사 실패"; exit 1 ;; *) die "혼입 검사를 실행하지 못했습니다 (종료 코드 $rc)" ;; esac
MIXLINE="$(tail -1 "$TMP/mix.txt")"
SRC="${T:-$B}"
SHA="$(git rev-parse "origin/$SRC")" || die "origin/$SRC 를 찾을 수 없습니다"

# ---- 1-1. 이어 쌓기 (#1141) — 혼입 검사가 「이어 쌓기 허용」을 보였으면 선행 이슈 커밋이 대상 브랜치에 먼저 있어야 한다 (dev 는 머지할 때 · qa · prod 는 PR 을 올릴 때) ----
# 선행이 대상에 없거나 읽지 못하면 멈춘다 — dev 머지(--merge) · prod PR 은 PR 을 만들지 않고, qa PR 은 예외로 미리 올린다(#1205 · 본문에 「승인 때 확인」 · 승인 · 머지는 review.sh 가 앞 장이 qa 에 든 뒤에만). 읽지 못하면 qa 도 멈춘다. 이어 쌓지 않은 이슈는 이 단계가 아무것도 하지 않는다.
STACKED=""; STACKTIPS=""; STACKWAIT=""; BUNDLEWITH=""
case "$MIXLINE" in *"이어 쌓기 허용"*) STACKED=1 ;; esac
if [ -n "$STACKED" ]; then
  R_STAGE="이어 쌓기 선행 확인"
  if [ "$TGT" != dev ] || [ "$MERGE" = 1 ]; then
    # 판정은 origin/prod 판 gh-lib.sh 로 (이슈 브랜치가 고친 판정으로 자기를 통과시키지 않음 · #503) — 그 판에 이어 쌓기 함수가 없으면 쌓은 이슈는 통과시키지 않는다
    pend="$( . "$(prod_script gh-lib.sh)" >/dev/null 2>&1 || exit 2; type stack_pending >/dev/null 2>&1 || exit 2; stack_pending "$B" "$N" "$TGT" )"; rc=$?
    case "$rc" in
      0|4) [ "$rc" = 4 ] || echo "이어 쌓기: 선행 이슈 커밋이 origin/$TGT 에 있음" ;;
      1) if [ "$TGT" = qa ] && [ -z "$T" ]; then
           # 앞 이슈 위에 쌓은 이슈의 qa PR 은 앞 장이 qa 에 들기 전에도 미리 올린다(#1205) — 승인 · 머지는 review.sh 가 앞 장이 든 뒤에만 한다
           STACKWAIT="$(printf '%s' "$pend" | tr '\n' ' ')"; STACKWAIT="${STACKWAIT% }"
           echo "이어 쌓기: 선행 #${STACKWAIT// / #}의 커밋이 origin/qa 에 아직 없음 — qa PR 은 미리 올림(승인 · 머지는 앞 장이 qa 에 든 뒤 · 충돌 확인 · 빌드 확인은 승인 때 · 지침 3.2-3)"
         elif [ "$BUNDLE" = 1 ]; then
           # 묶음(#1456) — 사람이 지정했을 때만: 선행이 prod 에 없어도 멈추지 않고 이 한 장에 함께 넣는다. 아래 최신 QAS 포함 · prod 모의 머지는 그대로 멈춘다(브랜치 끝이 최신 QAS 안이면 품은 커밋도 모두 안)
           if prod_judge is_tool_only "$B" origin/prod; then R_WHY="AI 도구 변경은 묶지 않음"; echo "묶음: AI 도구 변경은 묶지 않습니다 (최신 QAS 확인이 없는 이슈 — 지침 3.4-7 · 3.7-1)" >&2; exit 1; fi
           # 품은 이슈는 커밋으로 센다(gh-lib.sh bundle_now) — 승인 재확인 · 카드가 같은 함수로 다시 센다. 본문 「선행:」 글로 세지 않아 자기 커밋이 없는 이슈는 들어가지 않는다
           # shellcheck disable=SC1091
           . "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
           BUNDLEWITH="$(bundle_now "origin/$B" "$N")" || { R_WHY="묶음 목록을 읽지 못함"; echo "묶음: 품은 이슈를 커밋으로 세지 못해 통과시키지 않음 (위 커밋 — 제목이 「#번호 」로 시작해야 어느 이슈인지 안다)" >&2; exit 1; }
           BUNDLEWITH="$(tr '\n' ' ' <<< "$BUNDLEWITH")"; BUNDLEWITH="${BUNDLEWITH% }"
           [ -n "$BUNDLEWITH" ] || { R_WHY="묶음 목록을 읽지 못함"; echo "묶음: 품은 이슈 번호를 읽지 못해 통과시키지 않음" >&2; exit 1; }
           echo "묶음: 이 한 장에 앞 이슈 $(wc -w <<< "$BUNDLEWITH" | tr -d ' ')건이 함께 들어감 — #${BUNDLEWITH// / #} (선행이 origin/prod 에 아직 없음 · 사람이 묶으라고 지정했을 때만 · 지침 3.7-1)"
         else
         R_WHY="선행 이슈가 $TGT 에 아직 없음"; glog 이어쌓기 "$TGT PR · 선행 #$(printf '%s' "$pend" | tr '\n' ' ')미반영"
         echo "이어 쌓기: 선행 #$(printf '%s' "$pend" | tr '\n' ' ')의 커밋이 origin/$TGT 에 아직 없음 — 그 이슈를 $TGT 에 먼저 반영한 뒤 다시 ($TGT PR 올리기 · 머지 전 · 지침 3.2)" >&2; exit 1
         fi ;;
      *) R_WHY="이어 쌓기 선행 확인 못 함"; echo "이어 쌓기: 선행 이슈를 읽지 못해 통과시키지 않음" >&2; exit 1 ;;
    esac
  else echo "이어 쌓기: dev PR 은 올리지만 머지(--merge)는 선행 이슈가 dev 에 있어야 함"; fi
  STACKTIPS="$( . "$(prod_script gh-lib.sh)" >/dev/null 2>&1 || exit 2; type stack_tips >/dev/null 2>&1 || exit 2; stack_tips "origin/$B" "$N" "${BASE:-origin/prod}" | tr '\n' ' ' )" || die "이어 쌓기 선행을 다시 읽지 못했습니다"
fi
[ "$BUNDLE" = 0 ] || [ -n "$BUNDLEWITH" ] || echo "묶음: 함께 넣을 앞 이슈가 없음(쌓지 않았거나 선행이 이미 prod 에 있음) — 보통의 prod PR 로 진행"

# ---- 1-2. 보안 검사 (이슈 브랜치의 추가된 줄만 · 임시 브랜치는 dev · qa 내용이 섞여 이슈 브랜치로 본다) ----
R_STAGE="보안 검사"
CS="$(prod_script check-security.sh)"
if [ -f "$CS" ]; then
  # 이어 쌓은 이슈(#1284) — 앞 이슈 끝 커밋을 넘겨 「확인」 가운데 앞 이슈에서 본 것을 따로 세게 한다(「실패」 · 검사 범위는 그대로 prod 기준 전체). 그 판 검사에 옵션이 없으면 넘기지 않는다(지금과 같은 결과)
  PRI=(); if [ -n "${STACKTIPS// /}" ] && grep -qF -- '--prior)' "$CS"; then PRI=(--prior "$STACKTIPS"); fi
  NO_FETCH=1 bash "$CS" "$B" --base "${BASE:-origin/prod}" "${PRI[@]+"${PRI[@]}"}" | tee "$TMP/sec.txt"; rc="${PIPESTATUS[0]}"
  case "$rc" in 0) ;; 1) SECLINE="$(tail -1 "$TMP/sec.txt")"; R_WHY="보안 검사 실패"; glog 보안 "$TGT PR · 보안 검사 실패"; echo "보안 검사 실패 — PR 을 만들지 않고 보고 (docs/secure-coding.md)" >&2; exit 1 ;;
    *) die "보안 검사를 실행하지 못했습니다 (종료 코드 $rc)" ;; esac
  SECLINE="$(tail -1 "$TMP/sec.txt")"
else
  SECLINE="보안 검사: 생략 (check-security.sh 없음)"; echo "$SECLINE"
fi

# ---- 1-3. 핵심 규칙 먼저 멈춤 (#696 · #678) — 지침 · 목록을 건드린 이슈 브랜치만 · 없음 · 읽는 파일 밖이 있으면 PR 을 만들지 않고 종료 1 (카드 · 승인의 재검사는 마지막 확인으로 그대로) ----
# 분기점 이후 AGENTS.md · README.md · docs · scripts/core-rules.list 를 안 건드렸으면 prod 와 같은 결과라 돌리지 않는다. prod 판 guide-check.sh 로 돌린다(이슈 브랜치가 고친 검사로 피하지 못하게).
case "$B" in
  issue/*)
    R_STAGE="핵심 규칙 검사"
    CG="$(prod_script guide-check.sh)"; CBASE="${BASE:-origin/prod}"; cmb="$(git merge-base "$CBASE" "origin/$B" 2>/dev/null)" || cmb=""
    if [ -f "$CG" ] && { [ -z "$cmb" ] || ! git diff --quiet "$cmb" "origin/$B" -- AGENTS.md README.md docs scripts/core-rules.list 2>/dev/null; }; then
      bash "$CG" core --ref "origin/$B" --against "$CBASE" > "$TMP/core.txt" 2>&1; rc=$?
      csum="$(grep -m1 '^핵심 규칙: ' "$TMP/core.txt")"
      if [ "$rc" = 1 ] && [[ "$csum" == "핵심 규칙: 목록 파일 없음"* ]] && [[ "$csum" != *"기준에는 있음"* ]]; then echo "핵심 규칙 검사: 이 레포는 목록(scripts/core-rules.list)이 없어 건너뜀"
      elif [ "$rc" = 1 ]; then
        grep -E '^    [A-Za-z0-9]+  |^핵심 규칙: ' "$TMP/core.txt" | grep -v '^    [-+] ' >&2
        R_WHY="핵심 규칙 검사 실패 — 없음 · 읽는 파일 밖 (위 규칙 번호)"; glog "핵심 규칙" "$TGT PR · 없음 · 읽는 파일 밖"
        echo "핵심 규칙 검사 실패 — PR 을 만들지 않고 멈춤. 걸린 규칙 번호의 문구를 되살리거나 읽는 파일로 옮기고 다시 (bash scripts/guide-check.sh core --ref origin/$B · 지침 3.10-4)" >&2; exit 1
      elif [ "$rc" != 0 ]; then sed 's/^/  /' "$TMP/core.txt" >&2; die "핵심 규칙 검사를 실행하지 못했습니다 (종료 코드 $rc)"
      else echo "핵심 규칙 검사: ${csum:-통과}"; fi
    fi ;;
esac

# ---- 2. qa 빌드 확인 — PR 을 초안으로 올린 뒤 GitHub 가 계산한 머지 결과(refs/pull/N/merge)를 빌드 (#56) ----
# 이슈 브랜치만 빌드하거나 로컬에서 머지해 빌드하면, 서버가 실제로 만드는 머지 결과의 깨짐을 못 본다
# (#53: 같은 변경이 prod 를 거쳐 다시 들어와 GitHub 머지에서 테스트가 두 번 들어감 — 로컬 git 머지는 멀쩡했음).
BUILDLINE=""
if [ "$TGT" = qa ] && [ -n "$STACKWAIT" ]; then BUILDLINE="빌드 확인: 승인 때 확인 (앞 장 #${STACKWAIT// / #} 이 qa 에 든 뒤 · review.sh approve 가 그때의 qa 와 합친 결과로 돌림)"; echo "$BUILDLINE"
elif [ "$TGT" = qa ] && [ "$DRY" = 1 ]; then BUILDLINE="빌드 확인: qa 머지 결과 · 바뀐 쪽만 (--dry-run 이라 검사하지 않음)"; echo "$BUILDLINE"; fi

# ---- 3. PR 내용 ----
# 「이슈 세션 보고」 절 (#559) — 본문 끝 · 시작 · 끝 표시 사이. 글은 줄마다 「> 」 를 붙여 검사 · 시험 줄로 읽히지 않게 한다(review.sh 는 이 절을 빼고 검사 줄을 읽는다)
RB='<!-- 이슈 세션 보고 -->' RE='<!-- /이슈 세션 보고 -->'
rep_quote() { [ -z "$1" ] || printf '%s\n' "$1" | sed 's/\r$//; s/^/> /'; }
rep_section() {   # rep_section <정한 것(인용)> <지운 것(인용)> — 둘 다 비면 아무것도 안 냄
  [ -n "$1$2" ] || return 0
  printf '%s\n## 이슈 세션 보고\n### 스스로 정한 것\n%s\n### 지우거나 합친 것\n%s\n%s' "$RB" "$1" "$2" "$RE"
}
rep_old() {   # rep_old <소제목> <본문 파일> → 앞 본문의 그 칸(인용 줄)
  awk -v b="$RB" -v e="$RE" -v want="### $1" '{ sub(/\r$/, "") } $0 == b { s = 1; next } $0 == e { s = 0; c = 0; next } s && /^##/ { c = ($0 == want); next } s && c && /^>/' "$2"
}
rep_strip() {   # rep_strip <본문 파일> → 그 절을 뺀 본문 (끝 표시가 없으면 그대로)
  awk -v b="$RB" -v e="$RE" '{ l = $0; sub(/\r$/, "", l); raw[++m] = $0; t[m] = l; if (l == e) closed = 1 }
    END { for (i = 1; i <= m; i++) { if (closed && t[i] == b) s = 1; if (!s) buf[++n] = raw[i]; if (t[i] == e) s = 0 }
          while (n && buf[n] ~ /^\r?$/) n--; for (i = 1; i <= n; i++) print buf[i] }' "$1"
}
REMOVE=0
if [ -n "$T" ]; then REMOVE=1; fi   # 지우는 것은 충돌 임시 브랜치뿐 — 이슈 브랜치는 완료 처리(지침 3.14) 때 정리 (#441)
COMMITS="$(git log --no-merges --format='- %s' "${BASE:-origin/prod}..origin/$B")"
if [ -n "$STACKED" ]; then   # 이어 쌓기 — 이 이슈의 커밋만 (앞 이슈 커밋은 뺌 · 섞여 보이는 자리는 아래에 적음)
  EXT=(); for t in $STACKTIPS; do EXT+=("^$t"); done
  COMMITS="$(git log --no-merges --format='- %s' "origin/$B" "^${BASE:-origin/prod}" "${EXT[@]}")"
  COMMITS="$COMMITS"$'\n\n'"(앞 이슈 위에 이어 쌓음 — 위는 이 이슈의 커밋만. GitHub 의 「Files changed」 · 보안 검사는 기준(prod) 전체를 보므로 앞 이슈의 변경 · 항목이 함께 보일 수 있음 — 보안 「확인」 가운데 앞 이슈 것은 「앞 이슈에서 본 것」으로 따로 셈)"
fi
# 본문에는 「연결 이슈: #번호」 만 쓴다 — 닫는 키워드(Closes · Fixes · Resolves + #번호)는 쓰지 않는다: 머지만으로 이슈가 닫히면 배포 완료 처리(지침 3.14)가 깨진다

# ---- 3-1. dev · qa PR 사전 충돌 확인 (PR 을 만들기 전 · 실제로 머지하지 않음 · 충돌이 없으면 멈추지 않음 — 지침 3.15) ----
# 이슈 브랜치로 직접 PR 하는 경우만(--temp 는 이미 대상을 머지한 브랜치). git 2.38 이상(merge-tree --write-tree).
[ -z "$T" ] || R_CONF="사전 확인 생략 (충돌 해결 임시 브랜치)"
if [ -n "$STACKWAIT" ]; then
  # 앞 장이 빠진 qa 와 견주면 헛결과(앞 장의 파일이 qa 에 없어 생기는 충돌 · 없는 충돌) — 승인 때 앞 장이 든 qa 로 다시 본다
  R_CONF="승인 때 확인 (앞 장 #${STACKWAIT// / #} 이 qa 에 든 뒤)"; echo "충돌 사전 확인: 건너뜀 — $R_CONF"
elif [ "$TGT" != prod ] && [ -z "$T" ]; then
  R_STAGE="충돌 사전 확인"
  gv="$(git --version | sed -E 's/^git version ([0-9]+)\.([0-9]+).*/\1 \2/')"; read -r gmaj gmin <<< "$gv"
  if [ "${gmaj:-0}" -lt 2 ] || { [ "${gmaj:-0}" = 2 ] && [ "${gmin:-0}" -lt 38 ]; }; then
    echo "Git 2.38 이상으로 올려야 함 (지금 $(git --version)) — 충돌 사전 확인을 못 해 PR 을 만들지 않고 멈춤" >&2; exit 2
  fi
  if mt="$(git merge-tree --write-tree --name-only "origin/$TGT" "origin/$SRC" 2>&1)"; then
    # GitHub 예상 충돌 (#1356) — 자동 머지는 깨끗한데 GitHub 만 충돌로 보는 경우를 PR 을 만들기 전에 가려, 초안으로 남는 처음 PR 없이 임시 브랜치 PR 하나로 간다.
    #   규칙: 공통 조상이 둘 이상이고 그 가운데 하나만 기준으로 합치면 충돌. 근거는 표본뿐이다(2026-12-27 · 실제 충돌 없이 임시 PR 로 간 7건 모두 해당 · 바로 머지된 공통 조상 둘 이상 39건은 해당 없음) —
    #   GitHub 의 안쪽 동작은 확인하지 못한 추정. 틀려서 필요 없이 임시 브랜치로 가도 검사(4.2)는 그대로 받고, 놓치면 아래 PR 뒤 GitHub 판정 · 빌드 확인이 지금처럼 잡는다.
    #   공통 조상이 PR_PREDICT_MAX_BASES(기본 10)개를 넘으면 예상을 건너뛴다(지금 흐름 그대로). PR_PREDICT_MAX_SECS(기본 20)초는 공통 조상 하나를 계산하기 전에만 본다 — 한 번의 계산은 끊지 않음. git 이 --merge-base 를 모르면(2.40 미만)도 건너뛴다.
    pb="$(git merge-base --all "origin/$TGT" "origin/$SRC" 2>/dev/null)" || pb=""
    pn="$(grep -c . <<< "$pb")"; pred=0; pskip=""
    case "$B" in issue/*) ;; *) pn=0 ;; esac   # 핫픽스 등 issue/ 가 아닌 브랜치에는 적용하지 않는다 — conflict-merge.sh 는 issue/ 브랜치만 찾는다 · 지금 흐름 그대로
    if [ "$pn" -ge 2 ]; then
      if [ "$pn" -gt "${PR_PREDICT_MAX_BASES:-10}" ]; then pskip="공통 조상 ${pn}개 — 상한 ${PR_PREDICT_MAX_BASES:-10}개를 넘음"
      else
        pt0=$SECONDS
        for b1 in $pb; do
          if [ $((SECONDS - pt0)) -gt "${PR_PREDICT_MAX_SECS:-20}" ]; then pskip="${PR_PREDICT_MAX_SECS:-20}초를 넘김"; break; fi
          git merge-tree --write-tree --merge-base="$b1" "origin/$TGT" "origin/$SRC" >/dev/null 2>&1; prc=$?
          case "$prc" in 0) ;; 1) pred=1; break ;; *) pskip="git merge-tree --merge-base 를 실행하지 못함(종료 코드 $prc)"; break ;; esac
        done
      fi
    fi
    if [ "$pred" = 1 ]; then
      R_CONF="GitHub 예상 충돌 (자동 머지는 깨끗 · 공통 조상 ${pn}개)"; R_WHY="origin/$TGT 와 GitHub 예상 충돌 — 임시 브랜치 PR 로"
      echo "충돌 사전 확인: GitHub 가 충돌로 볼 것으로 예상 — 공통 조상이 여럿(${pn}개)이고 그 하나만 기준으로 합치면 충돌. 자동 머지 결과는 깨끗해 풀 것은 없음 · 이슈 브랜치 PR 을 만들지 않음" >&2
      temp_next "$TGT"
      echo "  이미 올린 이슈 브랜치 PR 이 있으면 닫지 않고 그대로 둠 — 임시 PR 이 머지되면 함께 머지됨(임시 브랜치가 이슈 브랜치를 품음)" >&2
      exit 1
    fi
    [ -z "$pskip" ] || echo "GitHub 예상 충돌 확인: 건너뜀 — $pskip (PR 뒤 GitHub 판정으로 확인)"
    R_CONF="없음 (origin/$TGT)"; echo "충돌 사전 확인: 없음 (origin/$TGT)"
  else
    mrc=$?
    if [ "$mrc" = 1 ]; then
      R_CONF="origin/$TGT 와 충돌"; R_WHY="origin/$TGT 와 충돌 — 충돌 파일: $(printf '%s\n' "$mt" | sed -n '2,$p' | sed '/^$/,$d' | tr '\n' ' ')"
      echo "충돌 사전 확인: origin/$TGT 와 충돌 — 이슈 브랜치 PR 을 만들지 않음" >&2
      printf '%s\n' "$mt" | sed -n '2,$p' | sed '/^$/,$d' | sed 's/^/  충돌 파일: /' >&2
      if git merge-tree --write-tree origin/prod "origin/$SRC" >/dev/null 2>&1; then
        echo "  origin/prod 와는 충돌 없음 → 상대는 dev · qa 에만 있음 — 임시 브랜치로 (지침 3.15)" >&2; temp_next "$TGT"
      else
        echo "  origin/prod 와도 충돌 → 이슈 브랜치에 origin/prod 를 머지해 이슈 브랜치에서 풀고 다시 (지침 3.2의 5번 · 3.15)" >&2
      fi
      echo "  상대 이슈: bash scripts/issues.sh overlap $N" >&2
      exit 1
    fi
    printf '%s\n' "$mt" | head -5 >&2; die "충돌 사전 확인을 실행하지 못했습니다 (git merge-tree · 종료 코드 $mrc)"
  fi
fi

# ---- 3-2. prod PR 사전 확인 (PR 을 만들기 전 · --dry-run 에서도) ----
# ① 이슈 브랜치가 최신 QAS- 태그에 들어 있어야 한다(검수 없이 prod 로 가는 것 막기 · 핫픽스는 해당 없음)
# ② origin/prod 와 모의 머지(git merge-tree)해 충돌이 나면 PR 을 만들지 않는다 → 지침 3.15-5 「prod 충돌 처리 순서」
# ③ (GitHub 연결 뒤) 함께 열린 다른 prod PR 이 먼저 머지되면 충돌하는지 — 경고만 (#92)
if [ "$TGT" = prod ]; then
  R_STAGE="prod 사전 확인"
  case "$B" in
    issue/*)
      # AI 도구 변경(#327 · 지침 3.4-7)은 릴리스 없이 반영 — 최신 QAS 포함 확인만 건너뛴다 (혼입 · 보안 검사 · 충돌 모의 머지는 그대로)
      if prod_judge is_tool_only "$B" "${BASE:-origin/prod}"; then
        echo "prod 사전 확인: AI 도구 변경 — 최신 QAS 포함 확인 생략 (파일이 모두 AGENTS.md · README.md · docs · scripts · 지침 3.4-7)"
      else
      LASTQ="$(git ls-remote --tags --refs origin 'refs/tags/QAS-*' | sed 's#.*refs/tags/##' | grep -E '^QAS-[0-9]{8}-[0-9]{2}$' | sort | tail -1)"
      [ -n "$LASTQ" ] || { R_WHY="원격에 QAS- 태그가 없음"; echo "원격에 QAS- 태그가 없습니다 — 검수 릴리스 먼저" >&2; exit 1; }
      git fetch --quiet origin "refs/tags/$LASTQ:refs/tags/$LASTQ" 2>/dev/null || git rev-parse --verify --quiet "refs/tags/$LASTQ" >/dev/null \
        || die "태그 $LASTQ 를 가져오지 못했습니다"
      git merge-base --is-ancestor "origin/$B" "$LASTQ" \
        || { R_WHY="origin/$B 가 최신 검수 $LASTQ 에 없음"; echo "origin/$B 가 최신 검수 $LASTQ 에 들어 있지 않습니다 — qa 반영 · QAS 릴리스 먼저" >&2; exit 1; }
      echo "prod 사전 확인: 최신 검수 $LASTQ 에 포함"
      fi ;;
    *) echo "prod 사전 확인: 최신 QAS 포함 확인 생략 ($B — 이슈 브랜치 아님)" ;;
  esac
  if mt="$(git merge-tree --write-tree --name-only origin/prod "origin/$SRC" 2>&1)"; then
    R_CONF="없음 (origin/prod 모의 머지)"; echo "prod 사전 확인: origin/prod 와 충돌 없음 (모의 머지)"
  else
    mrc=$?
    if [ "$mrc" = 1 ]; then
      printf '%s\n' "$mt" | sed -n '2,$p' | sed '/^$/,$d' | sed 's/^/  충돌 파일: /' >&2
      R_CONF="origin/prod 와 충돌"; R_WHY="origin/prod 와 충돌"
      echo "origin/prod 와 충돌 — PR 을 만들지 않고 멈춤. 이슈 브랜치에 origin/prod 머지 → qa 재반영 → QAS → prod PR (지침 3.15-5)" >&2; exit 1
    fi
    printf '%s\n' "$mt" | head -5 >&2; die "충돌 모의 머지를 실행하지 못했습니다 (git merge-tree · 종료 코드 $mrc)"
  fi
fi

# 스크립트 시험 줄 (#334) — 사전 확인(충돌 · 최신 QAS)을 다 통과한 뒤에 돌린다 (qa+prod 는 위에서 한 번 돌려 TOOL_TEST_LINES 로 넘김)
R_STAGE="스크립트 시험"
TESTLINES=""; { [ "$TGT" = prod ] || [ -n "${TOOL_TEST_LINES:-}" ]; } && case "$B" in issue/*) tool_test_lines "$B" ;; esac
DEVVERLINE=""; { [ "$TGT" = qa ] || [ "$TGT" = prod ] || [ -n "${DEVVER_LINE:-}" ]; } && case "$B" in issue/*) devver_line "$B" ;; esac
GUIDELINES=""; { [ "$TGT" = prod ] || [ -n "${GUIDE_CHECK_LINES:-}" ]; } && case "$B" in issue/*) guide_lines "$B" ;; esac
TESTCHG=""; { [ "$TGT" = prod ] || [ -n "${GUIDE_CHECK_LINES:-}" ]; } && case "$B" in issue/*) test_change_lines "$B" ;; esac
# 본문에는 「연결 이슈: #번호」 만 쓴다 — 닫는 키워드(Closes · Fixes · Resolves + #번호)는 쓰지 않는다: 머지만으로 이슈가 닫히면 배포 완료 처리(지침 3.14)가 깨진다
DESC="연결 이슈: #$N"$'\n\n'"## 변경"$'\n'"$COMMITS"$'\n\n'"## 검사 결과"$'\n'"- $MIXLINE"$'\n'"- $SECLINE${BUILDLINE:+$'\n'- $BUILDLINE}${TESTLINES:+$'\n'$(printf '%s\n' "$TESTLINES" | sed 's/^/- /')}${DEVVERLINE:+$'\n'- $DEVVERLINE}${GUIDELINES:+$'\n'$(printf '%s\n' "$GUIDELINES" | sed 's/^/- /')}${TESTCHG:+$'\n'- $TESTCHG}${PR_EXTRA:+$'\n\n'$PR_EXTRA}"
# 「함께 들어가는 이슈」 절 (#1456 · --bundle) — 시작 · 끝 표시 사이의 「- #번호 제목」 줄이 이 PR 이 품은 이슈다. review.sh(카드 · 승인 재확인) · release.sh PROD 가 이 줄의 번호를 읽는다
BB='<!-- 묶음 -->' BE='<!-- /묶음 -->'
BUNDLESEC=""
if [ -n "$BUNDLEWITH" ]; then
  R_STAGE="묶음 목록"
  bl=""; bn=0
  for x in $BUNDLEWITH; do
    tt="$(gh issue view "$x" --json title --jq .title 2>/dev/null | head -1)"; tt="${tt//#/}"; tt="${tt//<!--/}"; tt="${tt%$'\r'}"
    [ -n "$tt" ] || die "묶음: #$x 의 제목을 읽지 못했습니다 (GitHub 연결 확인) — 목록을 다 적지 못해 PR 을 만들지 않음"
    bl="$bl- #$x $tt"$'\n'; bn=$((bn+1))
  done
  BUNDLESEC="$BB"$'\n'"## 함께 들어가는 이슈 (${bn}건)"$'\n'"이 PR 한 장에 아래 앞 이슈가 함께 들어간다 — 사람이 묶으라고 지정함(pr.sh --bundle). 승인 직전에 다시 세어 이 목록과 다르면 머지하지 않는다."$'\n'"$bl$BE"
  DESC="$DESC"$'\n\n'"$BUNDLESEC"
fi
REPSEC="$(rep_section "$(rep_quote "$DECIDED")" "$(rep_quote "$REMOVED")")"
[ -z "$REPSEC" ] || DESC="$DESC"$'\n\n'"$REPSEC"

if [ "$DRY" = 1 ]; then
  echo; echo "[--dry-run] PR: $SRC → $TGT · 머지 후 브랜치 삭제 $([ "$REMOVE" = 1 ] && echo 켬 || echo 끔) · 머지 $([ "$MERGE" = 1 ] && echo 함 || echo 안 함)"
  echo "제목: #$N ${TITLE:-(이슈 제목)} → $TGT"; echo "본문:"; printf '%s\n' "$DESC" | sed 's/^/  /'
  exit 0
fi

# shellcheck disable=SC1091
. "$HERE/gh-lib.sh" || die "GitHub 준비 실패"
R_STAGE="PR 생성"
gh_auth_check || exit 2
gh_need_perm write "PR 생성" || exit 2
[ -n "$TITLE" ] || TITLE="$(gh_ issue view "$N" --json title --jq .title)" || die "이슈 #$N 제목을 읽지 못했습니다"
note() { gh_ issue comment "$N" --body "$1" >/dev/null || echo "주의: 이슈 댓글 실패" >&2; }

# ③ 함께 열린 다른 prod PR 이 먼저 머지되면 충돌하는지 (#92 · 경고만 · PR 은 만든다 — 머지 순서는 릴리스 담당이 정함)
if [ "$TGT" = prod ]; then
  while IFS=$'	' read -r on ohr osha; do
    [ -n "$on" ] && [ "$ohr" != "$SRC" ] || continue
    git cat-file -e "$osha^{commit}" 2>/dev/null || git fetch --quiet origin "refs/pull/$on/head" 2>/dev/null
    git_after_conflict origin/prod "$osha" "origin/$SRC"
    case $? in
      0) echo "⚠ prod 사전 확인: 열린 prod PR #$on ($ohr) 이 먼저 머지되면 이 PR 은 충돌 — 머지 순서는 릴리스 담당이 정하고, 나중 것은 지침 3.15-5 순서로 다시" ;;
      2) echo "prod 사전 확인: 열린 prod PR #$on ($ohr) 과의 차례 머지는 판단 못 함 (그 PR 이 prod 와 충돌 · 커밋 없음)" ;;
    esac
  done < <(gh_ pr list --base prod --state open --limit 100 --json number,headRefName,headRefOid,labels              --jq '.[] | select([.labels[].name] | index("시연용") | not) | [(.number|tostring), .headRefName, .headRefOid] | @tsv' 2>/dev/null)
fi

# 본문의 검사 · 시험 줄 갱신 (#403) — 새 줄 파일에 있는 종류만 바꾼다. 혼입 · 보안 · 빌드 · 지침 크기 · 지침 점검은 「## 검사 결과」 절의 「- <이름>:」 줄,
# 스크립트 시험은 본문 어디든(tool_tests_ok 가 읽는 줄 전부). 없는 종류는 마지막 검사 줄 뒤에 넣고, 그 밖의 줄은 그대로 둔다.
body_merge() {   # body_merge <새 줄 파일> <옛 본문 파일>
  awk '
    function kind(l) {
      if (index(l, "- 혼입 검사:") == 1) return "m"
      if (index(l, "- 보안 검사:") == 1) return "s"
      if (index(l, "- 빌드 확인:") == 1) return "b"
      if (index(l, "- 스크립트 시험:") == 1 || index(l, "스크립트 시험:") == 1) return "t"
      if (index(l, "- 지침 크기:") == 1) return "z"
      if (index(l, "- 지침 점검:") == 1) return "g"
      if (index(l, "- 핵심 규칙:") == 1) return "c"
      if (index(l, "- 지침 변경:") == 1) return "w"
      if (index(l, "- 기존 시험:") == 1) return "x"
      if (index(l, "- dev 판 시험") == 1) return "i"
      return ""
    }
    function missing(   i, k) { for (i = 1; i <= 10; i++) { k = substr("msbtzgcwxi", i, 1); if ((k in new) && !(k in seen)) print new[k] } }
    NR == FNR { k = kind($0); new[k] = (k in new) ? new[k] "\n" $0 : $0; next }
    { line[++n] = $0; l = $0; sub(/\r$/, "", l)
      if (index(l, "## ") == 1) { sec = (l == "## 검사 결과"); if (sec) anchor = n }
      k = kind(l); if (k == "") next
      if (sec) anchor = n
      if ((k in new) && (sec || k == "t")) { hit[n] = k; seen[k] = 1 }
    }
    END {
      for (i = 1; i <= n; i++) {
        if (i in hit) { k = hit[i]; if (!(k in done)) { print new[k]; done[k] = 1 } } else print line[i]
        if (i == anchor) missing()
      }
      if (!anchor) { print ""; print "## 검사 결과"; missing() }
    }' "$1" "$2"
}
body_refresh() {   # body_refresh <새 줄들> — PR #$PRN 본문을 읽어 검사 · 시험 줄만 바꿔 씀 (읽기 · 쓰기 실패면 1 · 본문은 그대로)
  local old
  old="$(gh_ pr view "$PRN" --json body --jq '.body // ""')" || return 1
  printf '%s\n' "$old" > "$TMP/old.md"; printf '%s\n' "$1" > "$TMP/new.txt"
  body_merge "$TMP/new.txt" "$TMP/old.md" > "$TMP/body.md" || return 1
  if cmp -s "$TMP/old.md" "$TMP/body.md"; then echo "PR #$PRN 본문의 검사 · 시험 줄: 바뀐 것 없음"; return 0; fi
  gh_ pr edit "$PRN" --body-file "$TMP/body.md" >/dev/null || return 1
  echo "PR #$PRN 본문의 검사 · 시험 줄을 이번 결과로 바꿔 씀"
}

report_refresh() {   # 「이슈 세션 보고」 절 — 옵션으로 준 칸만 바꾸고 안 준 칸은 앞 내용 유지 (#559)
  [ -n "$DECIDED$REMOVED" ] || return 0
  local d r
  gh_ pr view "$PRN" --json body --jq '.body // ""' > "$TMP/old.md" || return 1
  d="$(rep_quote "$DECIDED")"; [ -n "$d" ] || d="$(rep_old "스스로 정한 것" "$TMP/old.md")"
  r="$(rep_quote "$REMOVED")"; [ -n "$r" ] || r="$(rep_old "지우거나 합친 것" "$TMP/old.md")"
  { rep_strip "$TMP/old.md"; printf '\n'; rep_section "$d" "$r"; printf '\n'; } > "$TMP/body.md" || return 1
  gh_ pr edit "$PRN" --body-file "$TMP/body.md" >/dev/null || return 1
  echo "PR #$PRN 본문의 「이슈 세션 보고」 절을 바꿔 씀"
}

bundle_refresh() {   # 「함께 들어가는 이슈」 절 (#1456) — --bundle 일 때만 이번 목록으로 바꿔 쓴다(품을 것이 없어졌으면 절을 뺌) · 그 밖의 본문은 그대로
  [ "$BUNDLE" = 1 ] || return 0
  gh_ pr view "$PRN" --json body --jq '.body // ""' > "$TMP/old.md" || return 1
  printf '%s' "$BUNDLESEC" > "$TMP/bsec.md"
  awk -v b="$BB" -v e="$BE" -v rb="$RB" '
    function put(x) { print x; last = x }
    function sec(   i) { for (i = 1; i <= k; i++) put(S[i]) }
    FILENAME == ARGV[1] { S[++k] = $0; next }
    { l = $0; sub(/\r$/, "", l) }
    l == b { s = 1; next }
    l == e { s = 0; skip = 1; next }
    s { next }
    skip && l == "" { next }
    { skip = 0 }
    l == rb && k && !done { sec(); put(""); done = 1 }
    { put($0) }
    END { if (k && !done) { if (last != "") put(""); sec() } }' "$TMP/bsec.md" "$TMP/old.md" > "$TMP/body.md" || return 1
  if cmp -s "$TMP/old.md" "$TMP/body.md"; then return 0; fi
  gh_ pr edit "$PRN" --body-file "$TMP/body.md" >/dev/null || return 1
  echo "PR #$PRN 본문의 「함께 들어가는 이슈」 절을 이번 목록으로 바꿔 씀"
}

# 같은 소스 → 대상의 열린 PR 이 있으면 그것을 쓴다
PRN="$(gh_ pr list --head "$SRC" --base "$TGT" --state open --json number --jq '.[0].number // empty')"
if [ -n "$PRN" ]; then
  echo "열린 PR 이 이미 있음: #$PRN (새로 만들지 않음)"
  R_STATE="열림(이미 있던 PR) · 머지 전"
  R_STAGE="PR 본문 갱신"
  LINES_NOW="- $MIXLINE"$'\n'"- $SECLINE"
  [ "$TGT" != qa ] || LINES_NOW="$LINES_NOW"$'\n'"- ${BUILDLINE:-빌드 확인: qa 머지 결과 · 확인 전}"   # 옛 커밋의 빌드 결과를 남기지 않음 — 아래 빌드 확인이 다시 씀
  [ -z "$TESTLINES" ] || LINES_NOW="$LINES_NOW"$'\n'"$(printf '%s\n' "$TESTLINES" | sed 's/^/- /')"
  [ -z "$DEVVERLINE" ] || LINES_NOW="$LINES_NOW"$'\n'"- $DEVVERLINE"
  [ -z "$GUIDELINES" ] || LINES_NOW="$LINES_NOW"$'\n'"$(printf '%s\n' "$GUIDELINES" | sed 's/^/- /')"
  [ -z "$TESTCHG" ] || LINES_NOW="$LINES_NOW"$'\n'"- $TESTCHG"
  body_refresh "$LINES_NOW" || die "PR #$PRN 본문의 검사 · 시험 줄을 바꾸지 못했습니다 — 같은 명령을 다시 실행"
  report_refresh || die "PR #$PRN 본문의 「이슈 세션 보고」 절을 바꾸지 못했습니다 — 같은 명령을 다시 실행"
  bundle_refresh || die "PR #$PRN 본문의 「함께 들어가는 이슈」 절을 바꾸지 못했습니다 — 같은 명령을 다시 실행"
else
  printf '%s\n' "$DESC" > "$TMP/body.md"
  DRAFT=(); [ "$TGT" = qa ] && [ -z "$STACKWAIT" ] && DRAFT=(--draft)   # qa 는 머지 결과 빌드가 통과할 때까지 초안 — 앞 장을 기다리는 쌓은 이슈는 초안으로 두지 않음(#1205)
  URL="$(gh_ pr create "${DRAFT[@]}" --head "$SRC" --base "$TGT" --title "#$N $TITLE → $TGT" --body-file "$TMP/body.md")" || die "PR 을 만들지 못했습니다"
  PRN="${URL##*/}"; echo "PR #$PRN 생성: $SRC → $TGT"
  if [ "$TGT" != dev ] && { [ -z "$DECIDED" ] || [ -z "$REMOVED" ]; }; then echo "주의: --decided · --removed 를 다 주지 않음 — 승인 카드에 「⚠ 비어 있음」으로 보임. 같은 명령에 붙여 다시 실행하면 채움 (없으면 「없음」)" >&2; fi
  R_STATE="열림 · 머지 전"; [ "$TGT" != qa ] || [ -n "$STACKWAIT" ] || R_STATE="초안 · 머지 전"
fi
R_PR="$PRN"
echo "$(gh_ pr view "$PRN" --json url --jq .url)"

# GitHub 판정 확인 (#286) — 사전 확인(merge-tree)은 깨끗한데 GitHub 가 CONFLICTING 이면 바로 알린다(qa · prod 사이 공통 조상이 여럿일 때 어긋남)
# qa 는 아래 빌드 확인 단계가 같은 판정을 보므로 건너뜀. 맞으면(MERGEABLE) 출력 없음 · 늦으면 잠깐 기다려 다시 묻고 · 끝내 모르면 「판정 못 함」.
if [ "$TGT" != qa ]; then
  R_STAGE="GitHub 판정"
  mg=""
  for _ in $(seq 1 "${PR_JUDGE_TRIES:-10}"); do
    mg="$(gh_ pr view "$PRN" --json mergeable --jq .mergeable 2>/dev/null)"
    [ "$mg" = UNKNOWN ] || [ -z "$mg" ] || break; sleep "${PR_JUDGE_SLEEP:-2}"
  done
  case "$mg" in
    MERGEABLE) ;;
    CONFLICTING)
      R_CONF="GitHub 판정 충돌 (사전 확인은 없음)"; R_WHY="PR #$PRN GitHub 판정 충돌"
      note "PR #$PRN ($SRC → $TGT) GitHub 판정: 충돌 — 사전 확인과 다름 · PR 은 그대로 둠"
      echo "GitHub 판정: PR #$PRN 이 $TGT 와 충돌(CONFLICTING) — 사전 확인(git merge-tree)은 충돌 없음이었으나 GitHub 는 충돌로 봄(공통 조상이 여럿일 때 어긋날 수 있음). PR 은 그대로 두고 멈춤" >&2
      if [ "$TGT" = prod ]; then
        echo "  다음: 이슈 브랜치에 origin/prod 머지 → qa 재반영 → QAS → prod PR 다시 (지침 3.15-5)" >&2
      else
        temp_next "$TGT"; echo "  상대 이슈: bash scripts/issues.sh overlap $N" >&2
        echo "  처음 PR #$PRN 은 닫지 않고 그대로 둠 — 임시 PR 이 머지되면 함께 머지됨(임시 브랜치가 이슈 브랜치를 품음)" >&2
      fi
      exit 1 ;;
    *) echo "GitHub 판정: 못 함(${mg:-응답 없음}) — 사전 확인 결과만 믿음 · PR 화면의 충돌 표시를 직접 확인" >&2 ;;
  esac
fi

if [ "$TGT" = qa ] && [ -n "$STACKWAIT" ]; then
  R_STAGE="빌드 확인"
  gh_ pr ready "$PRN" >/dev/null 2>&1 || true   # 이미 초안으로 올라간 PR 이면 풀어 둠(이미 열려 있으면 변화 없음)
  R_STATE="열림 · 머지 전 · 앞 장 #${STACKWAIT// / #} 이 qa 에 든 뒤에만 승인 · 머지"
  echo "빌드 확인: 건너뜀 — 앞 장이 빠진 qa 로는 헛결과라 승인 때 확인 (review.sh approve · 지침 3.2-3)"
elif [ "$TGT" = qa ]; then
  R_STAGE="빌드 확인"
  mg=""
  for _ in $(seq 1 30); do mg="$(gh_ pr view "$PRN" --json mergeable --jq .mergeable)"; [ "$mg" = UNKNOWN ] || [ -z "$mg" ] || break; sleep 2; done
  if [ "$mg" = CONFLICTING ]; then
    R_CONF="origin/qa 와 충돌"; R_WHY="qa 와 충돌"
    note "PR #$PRN ($SRC → qa) 초안 · qa 와 충돌 — conflict/$N-qa 임시 브랜치로 (지침 3.15)"
    echo "빌드 확인: qa 와 충돌 — PR 은 초안으로 둠 · conflict/$N-qa 임시 브랜치로" >&2
    temp_next qa
    echo "  처음 PR #$PRN(초안)은 닫지 않고 그대로 둠 — 임시 PR 이 머지되면 함께 머지됨(임시 브랜치가 이슈 브랜치를 품음)" >&2
    exit 1
  fi
  echo "[빌드 확인] PR #$PRN 의 qa 머지 결과(GitHub 계산 · refs/pull/$PRN/merge) · 바뀐 쪽만 → 고정 검사 폴더"
  if bash "$HERE/check-build.sh" "refs/pull/$PRN/merge" origin/qa > "$TMP/build.log" 2>&1; then
    cat "$TMP/build.log"
    BUILDLINE="빌드 확인: qa 머지 결과 · $(tail -1 "$TMP/build.log" | sed 's/^검사 결과: //')"; echo "$BUILDLINE"
    body_refresh "- $BUILDLINE" || echo "주의: PR 본문 갱신 실패" >&2
    if gh_ pr ready "$PRN" >/dev/null; then R_STATE="열림 · 머지 전"; else echo "주의: 초안 해제 실패" >&2; fi
  else
    tail -30 "$TMP/build.log" >&2
    BUILDLINE="빌드 확인: qa 머지 결과 실패"; R_WHY="qa 머지 결과 빌드 실패"; glog 빌드 "qa 머지 결과 빌드 실패"
    body_refresh "- $BUILDLINE" || echo "주의: PR 본문 갱신 실패" >&2
    note "PR #$PRN ($SRC → qa) 초안 · qa 머지 결과 빌드 실패 — 보고하고 멈춤"
    echo "빌드 확인: qa 머지 결과 실패 — PR 은 초안으로 두고 보고" >&2; exit 1
  fi
fi

if [ "$MERGE" != 1 ]; then
  WAIT=""; [ "$TGT" = dev ] || WAIT=" · 릴리스 담당 브리핑 · 승인 대기"
  note "PR #$PRN ($SRC → $TGT) 생성 · 머지 전$WAIT"$'\n'"$MIXLINE · $SECLINE${BUILDLINE:+ · $BUILDLINE}"
  if [ "$TGT" = dev ]; then echo "머지하지 않음 (--merge 없음)"; exit 0; fi
  [ "${PR_NO_NEXT:-0}" != 1 ] || exit 0   # qa+prod 가 부른 것 — 안내는 부른 쪽이 한 번만
  # AI 도구 변경이면 qa+prod 로 올릴 수 있다는 안내 한 줄만 (qa 동작은 그대로 · #327)
  if [ "$TGT" = qa ] && [ -z "$T" ]; then
    if prod_judge is_tool_only "$B" "${BASE:-origin/prod}"; then
      echo "안내: AI 도구 변경 — bash $(scr pr.sh) $B $N qa+prod 로 qa · prod PR 을 함께 올릴 수 있음 (QAS · PROD 릴리스 없이 카드 한 장 승인 · 지침 3.4-7)"
    fi
  fi
  # 다음 할 일은 지시한 계정의 권한으로 정한다 — AI 가 승인하지 않는다 (지침 0장 · 3.10)
  ROLE="$(gh_ api "repos/$(gh_repo)" --jq '.permissions | if (.admin or .maintain) then "maintain" else "write" end' 2>/dev/null)"
  if [ "$ROLE" = maintain ]; then
    echo "다음: 이 계정은 릴리스 담당(maintain) — PR 은 쌓아 두고 「검수 카드 올려」 요청 때 확인사항 → 「PR 브리핑」 선택 창에서 사람이 고른 것만 승인 · 머지 (review.sh brief --dialog · AI 가 고르지 않음 · 지침 3.10)"
  else
    echo "다음: PR 요청까지 — 릴리스 담당의 브리핑 · 승인을 기다림 (이 계정은 qa · prod 승인 권한 없음 · 지침 3.10)"
  fi
  echo "릴리스(QAS · PROD)는 머지 뒤에도 만들지 않음 — 「검수 · 운영 릴리스 만들어줘」 요청이 있을 때만"
  exit 0
fi

# ---- 4. 머지 ----
R_STAGE="머지"
st=""
for _ in $(seq 1 15); do
  st="$(gh_ pr view "$PRN" --json mergeable --jq .mergeable)"
  case "$st" in MERGEABLE) break ;; UNKNOWN|"") sleep 2 ;; *) break ;; esac
done
if [ "$st" != MERGEABLE ]; then
  note "PR #$PRN ($SRC → $TGT) 생성 · 머지 못 함 (상태 $st)"
  R_WHY="머지할 수 없는 상태: $st"
  echo "머지할 수 없는 상태: $st — 보고하고 멈춤 (충돌이면 conflict/ 임시 브랜치로)" >&2; exit 1
fi
DEL=(); [ "$REMOVE" = 1 ] && DEL=(--delete-branch)
# sha 고정 — 확인 뒤 들어온 커밋은 머지하지 않는다
gh_merge_msg "$PRN" "$TGT" "$N"
gh_ pr merge "$PRN" --merge --match-head-commit "$SHA" "${GH_MERGE_MSG[@]}" "${DEL[@]}" >/dev/null 2>"$TMP/merge.err" || { R_WHY="머지 실패: $(head -1 "$TMP/merge.err")"; cat "$TMP/merge.err" >&2; echo "머지 실패 — 보고하고 멈춤" >&2; exit 1; }
MC="$(gh_ pr view "$PRN" --json mergeCommit --jq '.mergeCommit.oid // empty')"
R_STATE="머지 완료 (머지 커밋 ${MC:-확인 못 함})"
note "PR #$PRN ($SRC → $TGT) 머지 완료 · 머지 커밋 ${MC:0:9}"$'\n'"$MIXLINE · $SECLINE${BUILDLINE:+ · $BUILDLINE}"
echo "머지 완료: PR #$PRN → $TGT · 머지 커밋 ${MC:0:9}$([ "$REMOVE" = 1 ] && echo " · 소스 브랜치 $SRC 삭제")"
# ---- dev 판 시험 (#920) — dev 머지 직후 한 번: 앞서 머지된 도구 변경이 합쳐진 dev 판으로 바뀐 묶음을 돌려 결과를 출력하고 캐시한다(막지 않음 · 본문 줄은 qa · prod PR 을 만들 때) ----
if [ "$TGT" = dev ]; then
  R_STAGE="dev 판 시험"
  case "$B" in issue/*) devver_line "$B" ;; esac
fi
