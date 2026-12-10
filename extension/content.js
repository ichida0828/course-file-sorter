// manaba のページを開いたとき、そのページがどのコースのものかを読み取って、拡張機能の本体に知らせる。
// 資料ファイルの URL（ct/page_…/file.pdf）にはコース番号が入らないため、ページの中から探す。

(() => {
  const COURSE = /course_(\d+)/;
  let course = null;
  let title = '';

  const fromUrl = location.href.match(COURSE);
  if (fromUrl) course = fromUrl[1];

  // ページ上部の授業名のリンク（manaba では id="coursename"）。無ければ授業名らしい見出しのリンク
  const nameLink = document.querySelector('#coursename, .coursename a, a.coursename, #coursename a');
  if (nameLink) {
    const m = (nameLink.getAttribute('href') || '').match(COURSE);
    if (m && !course) course = m[1];
    title = (nameLink.textContent || '').trim();
  }

  // まだ分からなければ、ページ内の course_<番号> へのリンクが1種類だけのときに限って使う
  // （マイページのように複数のコースが並ぶページでは決めない）
  if (!course) {
    const ids = new Set();
    for (const a of document.querySelectorAll('a[href*="course_"]')) {
      const m = (a.getAttribute('href') || '').match(COURSE);
      if (m) ids.add(m[1]);
    }
    if (ids.size === 1) course = [...ids][0];
  }
  if (!course) return;

  chrome.runtime.sendMessage({ type: 'manaba-course', course, title, url: location.href });
})();
