# 시험 묶음 wiki — 설명은 test-scripts.sh -h · 직접 실행하지 않고 test-scripts.sh wiki 로
# shellcheck shell=bash
# 묶음순서: 50
# 설명: gh_wiki_url — origin(https · ssh · .git 없음)에서 <주소>.wiki.git 만들기 · origin 없으면 실패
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
  git remote set-url origin git@github.com:own/proj.git
  [ "$(gh_wiki_url)" = "git@github.com:own/proj.wiki.git" ] && ok "ssh 출력이 정확함" || bad "ssh 출력이 다름: $(gh_wiki_url)"
  git remote set-url origin https://github.com/own/proj
  [ "$(gh_repo)" = "own/proj" ] && ok "gh_repo 는 폴더 이름이 아니라 origin 의 owner/repo" || bad "gh_repo 이상: $(gh_repo)"
  cd "$HERE" || true
}

bundle_wiki() { t_wiki; }
