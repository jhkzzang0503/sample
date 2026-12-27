// 첫 그림 전에 테마를 정한다 (#1129) — 고른 값(localStorage 'theme')이 없거나 모르는 글이면 기기 설정
/* global localStorage, matchMedia, document */
(function () {
  var t;
  try {
    t = localStorage.getItem('theme');
  } catch {
    /* 저장이 막힌 브라우저 */
  }
  if (t !== 'light' && t !== 'dark') t = matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
  document.documentElement.dataset.theme = t;
})();
