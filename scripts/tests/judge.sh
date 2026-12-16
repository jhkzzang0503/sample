# 시험 묶음 judge — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh judge 로
# shellcheck shell=bash
# 묶음순서: 10
# 설명: qa 검사 「바뀐 쪽 판단」 — 문서만 · BE 만 · FE 만 · 둘 다
# ============================================================ judge
t_judge() {
  echo "[judge] qa 검사 — 바뀐 쪽 판단"
  local j="$HERE/check-build.sh"
  check "문서만 → none"      0 "none"  "" -- bash -c "printf 'docs/a.md\nscripts/pr.sh\nREADME.md\n' | bash '$j' --judge"
  check "BE 만 → be"         0 "be"    "fe" -- bash -c "printf 'backend/src/main/java/A.java\ndocs/a.md\n' | bash '$j' --judge"
  check "FE 만 → fe"         0 "fe"    "be" -- bash -c "printf 'frontend/src/main.ts\n' | bash '$j' --judge"
  check "둘 다 → be fe"      0 "be fe" "" -- bash -c "printf 'backend/build.gradle\nfrontend/package.json\n' | bash '$j' --judge"
}

bundle_judge() { t_judge; }
