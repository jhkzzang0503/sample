# 시험 묶음 release — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh release 로
# shellcheck shell=bash
# 묶음순서: 30
# 설명: release.sh — 빌드 실패면 태그 없음 + 오류 파일을 바꾼 이슈 번호 · 성공이면 빌드 → 태그 → Release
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
  grep -q 'refs/tags/QAS-20261204-01$' <<< "$(git ls-remote --tags origin)" && ok "태그 QAS-20261204-01 이 원격에 있음" || bad "태그가 없음"
  grep -q "commit=$(git rev-parse origin/qa)" build/qas/build-info.txt && ok "빌드한 커밋 = 태그 커밋(qa 최신)" || bad "빌드 커밋이 다름"
  grep -q 'ref=QAS-20261204-01' build/qas/build-info.txt && ok "build-info 의 ref = 태그 이름" || bad "build-info ref 가 태그와 다름"
  # 둘째 QAS — 직전 검수 뒤 새 커밋이 있는 이슈만 「이번 신규」 (#476)
  echo '// more' >> frontend/src/main.ts; git commit -qam "#11 새 변경"; git push -q origin qa
  check "QAS 포함 — 이번 신규 · qa 에만 있음(이전부터) 두 갈래" 0 "qa 에만 있음(이전부터): #7 #8 #9" "" -- bash scripts/release.sh QAS 20261205 --dry-run
  check "QAS 포함 — 직전 검수 뒤 이슈만 신규" 0 "이번 신규: #11 " "이번 신규: #7" -- bash scripts/release.sh QAS 20261205 --dry-run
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
    echo a74 >> backend/src/main/java/A.java; git commit -qam "#74 앱 변경(범위 밖)"; git push -q origin prod
    check "PROD — 범위 밖을 모두 모아 다시 실행 명령 (#476)" 1 "다시 실행: bash scripts/release.sh PROD 71 72 74 20261215 --dry-run" "" -- bash scripts/release.sh PROD 71 20261215 --dry-run
    [ "$FAIL" = "$before" ] && echo "$PASS" > "$W/rt/pass"
  ) || { bad "release PROD AI 도구 변경 시험"; return; }
  PASS="$(cat "$W/rt/pass")"
}

bundle_release() { t_release; before=$FAIL; t_releasetool; }
