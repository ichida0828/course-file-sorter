// manaba からのダウンロードだけ、保存先を
//   ダウンロード\_授業資料_仕分け待ち\manaba_<コース番号>_<授業名>\<ファイル名>
// に変える。PC 側の振り分け役（sorter/course-file-sorter.ps1）がこのフォルダ名で科目を見分ける。
// manaba 以外のダウンロードと、コース番号が分からないダウンロードには触らない。

const MANABA = /^https:\/\/manaba\.tsukuba\.ac\.jp\//;
const COURSE = /course_(\d+)/;
const STAGING = '_授業資料_仕分け待ち';

function courseFrom(url) {
  if (!url || !MANABA.test(url)) return null;
  const m = url.match(COURSE);
  return m ? m[1] : null;
}

// Windows のファイル名に使えない文字を除き、長すぎる授業名を切る
function cleanLabel(title) {
  return (title || '')
    .replace(/\s*[-|｜]\s*manaba.*$/i, '')
    .replace(/[\\/:*?"<>|\u0000-\u001f]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 40)
    .replace(/[. ]+$/, '');
}

function baseName(path) {
  const parts = (path || '').split(/[\\/]/);
  return parts[parts.length - 1];
}

// ダウンロードの元になった manaba のページを探す（参照元 → 今見ているタブ → 開いている manaba のタブ）
async function findCourse(item) {
  for (const u of [item.referrer, item.url, item.finalUrl]) {
    const c = courseFrom(u);
    if (c) return { course: c, title: await titleFor(c) };
  }
  const [active] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
  const c = active && courseFrom(active.url);
  if (c) return { course: c, title: await titleFor(c, active) };
  return null;
}

// 授業名は、そのコースのトップページ（course_<番号> だけの URL）のタブの題名を優先する
async function titleFor(course, fallbackTab) {
  const tabs = await chrome.tabs.query({ url: 'https://manaba.tsukuba.ac.jp/*' });
  const top = tabs.find(t => new RegExp(`/course_${course}(?:[?#]|$)`).test(t.url || ''));
  const any = tabs.find(t => courseFrom(t.url) === course);
  const tab = top || fallbackTab || any;
  return tab ? cleanLabel(tab.title) : '';
}

chrome.downloads.onDeterminingFilename.addListener((item, suggest) => {
  findCourse(item)
    .then(found => {
      if (!found) { suggest(); return; }
      const folder = found.title ? `manaba_${found.course}_${found.title}` : `manaba_${found.course}`;
      suggest({ filename: `${STAGING}/${folder}/${baseName(item.filename)}`, conflictAction: 'uniquify' });
    })
    .catch(() => suggest());
  return true; // suggest を非同期で呼ぶ
});
