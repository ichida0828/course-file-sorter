// manaba からのダウンロードだけ、保存先を
//   ダウンロード\_授業資料_仕分け待ち\[manaba_<コース番号>_<授業名>] <ファイル名>
// に変える。PC 側の振り分け役（sorter/course-file-sorter.ps1）がこのフォルダ名で科目を見分ける。
// manaba 以外のダウンロードと、コース番号が分からないダウンロードには触らない。
//
// 資料ファイルの URL にはコース番号が入らないので、manaba のページを開くたびに content.js が
// 「このページはどのコースか」を知らせてくる。それを chrome.storage.session に覚えておいて使う。

const MANABA = /^https:\/\/manaba\.tsukuba\.ac\.jp\//;
const COURSE = /course_(\d+)/;
const STAGING = '_授業資料_仕分け待ち';
const RECENT_MS = 60 * 60 * 1000; // 直近に見たコースを使うのは1時間以内まで

function courseFrom(url) {
  if (!url || !MANABA.test(url)) return null;
  const m = url.match(COURSE);
  return m ? m[1] : null;
}

// Windows のファイル名に使えない文字を除き、長すぎる授業名を切る
function cleanLabel(title) {
  return (title || '')
    .replace(/\s*[-|｜]\s*manaba.*$/i, '')
    .replace(/[\\/:*?"<>|\[\]\u0000-\u001f]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 40)
    .replace(/[. ]+$/, '');
}

function baseName(path) {
  const parts = (path || '').split(/[\\/]/);
  return parts[parts.length - 1];
}

async function loadState() {
  const s = await chrome.storage.session.get(['byTab', 'byUrl', 'titles', 'last']);
  return { byTab: s.byTab || {}, byUrl: s.byUrl || {}, titles: s.titles || {}, last: s.last || null };
}

// content.js からの知らせを覚える
chrome.runtime.onMessage.addListener((msg, sender) => {
  if (!msg || msg.type !== 'manaba-course' || !msg.course) return;
  (async () => {
    const st = await loadState();
    const rec = { course: msg.course, time: Date.now() };
    if (sender.tab && sender.tab.id !== undefined) st.byTab[sender.tab.id] = rec;
    st.byUrl[msg.url] = rec;
    const keys = Object.keys(st.byUrl);
    if (keys.length > 300) for (const k of keys.slice(0, keys.length - 300)) delete st.byUrl[k];
    if (msg.title) st.titles[msg.course] = cleanLabel(msg.title);
    st.last = rec;
    await chrome.storage.session.set(st);
  })();
});

chrome.tabs.onRemoved.addListener(async tabId => {
  const st = await loadState();
  if (st.byTab[tabId]) { delete st.byTab[tabId]; await chrome.storage.session.set({ byTab: st.byTab }); }
});

// ダウンロードの元になったコースを探す
//   1. ファイルや参照元の URL そのものにコース番号がある
//   2. 参照元のページを覚えている
//   3. 今見ているタブのページを覚えている
//   4. 1時間以内に最後に見た manaba のコース
async function findCourse(item) {
  const fromManaba = [item.url, item.finalUrl, item.referrer].some(u => u && MANABA.test(u));
  if (!fromManaba) return null;
  const st = await loadState();
  for (const u of [item.referrer, item.url, item.finalUrl]) {
    const c = courseFrom(u);
    if (c) return c;
  }
  if (item.referrer && st.byUrl[item.referrer]) return st.byUrl[item.referrer].course;
  const [active] = await chrome.tabs.query({ active: true, lastFocusedWindow: true });
  if (active) {
    const c = courseFrom(active.url);
    if (c) return c;
    if (st.byTab[active.id]) return st.byTab[active.id].course;
  }
  if (st.last && Date.now() - st.last.time < RECENT_MS) return st.last.course;
  return null;
}

chrome.downloads.onDeterminingFilename.addListener((item, suggest) => {
  (async () => {
    const course = await findCourse(item);
    if (!course) return suggest();
    const title = (await loadState()).titles[course] || '';
    // 保存場所を聞く設定でも開けるよう、フォルダは振り分け役が常に用意している仕分け待ちの1つだけにし、
    // コース番号と授業名はファイル名の頭に付ける（振り分け役が移すときに外す）
    const mark = title ? `manaba_${course}_${title}` : `manaba_${course}`;
    suggest({ filename: `${STAGING}/[${mark}] ${baseName(item.filename)}`, conflictAction: 'uniquify' });
  })().catch(() => suggest());
  return true; // suggest を非同期で呼ぶ
});
