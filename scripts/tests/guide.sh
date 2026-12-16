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

bundle_guide() { t_guide; }
