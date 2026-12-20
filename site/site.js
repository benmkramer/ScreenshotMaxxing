const root = document.documentElement;
const byId = id => document.getElementById(id);
const systemDark = matchMedia('(prefers-color-scheme: dark)');
const toggle = document.querySelector('.theme');
const gallery = document.querySelector('.editor img');
const tools = document.querySelectorAll('[data-tool]');
const viewer = byId('viewer');
const shots = {
  copy: {
    alt: 'An unedited screenshot in the compact editor with Copy & Trash in the title bar.',
    tip: 'Press ⌘ Return to copy the image, then send its files to Trash and remove it from History.',
  },
  markup: {
    alt: gallery?.alt,
    tip: byId('tip')?.textContent,
  },
  blur: {
    alt: 'A pixelated email address with an adjustable blur control.',
    tip: 'Press B to pixelate details. Blur can leave clues, so keep sensitive information out of the shot.',
  },
  text: {
    alt: 'A selected Launch day label with handles and Auto width turned on.',
    tip: 'Press T and start typing. The box grows with your words. Drag a corner to scale or a side to wrap.',
  },
};

function showImage(image) {
  const src = `assets/${image.dataset.view}-${root.dataset.mode}.webp`;
  if (image.getAttribute('src') !== src) image.src = src;
}

function setAppearance(dark) {
  root.dataset.mode = dark ? 'dark' : 'light';
  toggle?.setAttribute('aria-pressed', String(dark));
  document.querySelectorAll('img[data-view]').forEach(showImage);
}

setAppearance(systemDark.matches);
toggle?.addEventListener('click', () => setAppearance(root.dataset.mode !== 'dark'));
systemDark.addEventListener('change', event => setAppearance(event.matches));

for (const button of tools) {
  button.addEventListener('click', () => {
    const name = button.dataset.tool;
    for (const option of tools) option.setAttribute('aria-pressed', String(option === button));
    gallery.dataset.view = name;
    gallery.alt = shots[name].alt;
    showImage(gallery);
    byId('tip').textContent = shots[name].tip;
  });
}

function enlarge(original) {
  const panel = viewer.querySelector('.enlarged');
  const image = new Image();
  image.alt = original.alt;
  image.dataset.view = original.dataset.view;
  showImage(image);
  panel.replaceChildren(image);
  viewer.showModal();
  panel.scrollTo(0, 0);
}

for (const button of document.querySelectorAll('[data-zoom]')) {
  button.disabled = false;
  button.addEventListener('click', () => enlarge(button.querySelector('img')));
}
document.querySelector('.expand')?.addEventListener('click', () => enlarge(gallery));
viewer?.addEventListener('click', event => {
  if (event.target === viewer) viewer.close();
});

const brew = byId('homebrew');
byId('brew')?.addEventListener('click', () => {
  brew.open = true;
  brew.querySelector('summary').focus({ preventScroll: true });
});
byId('copy-command')?.addEventListener('click', async () => {
  const command = brew.querySelector('code');
  try {
    await navigator.clipboard.writeText(command.textContent);
    byId('status').textContent = 'Command copied.';
  } catch {
    const range = new Range();
    range.selectNodeContents(command);
    window.getSelection().removeAllRanges();
    window.getSelection().addRange(range);
    byId('status').textContent = 'Command selected. Press Command-C to copy it.';
  }
});
root.classList.add('active');

function updatePreviewLabels(tag) {
  // The compact editor is on main after 2.0.10. Keep the preview wording
  // until Pages reports a newer stable release with a downloadable DMG.
  const version = /^v?(\d+(?:\.\d+){0,2})$/.exec(tag)?.[1];
  if (!version || version.localeCompare('2.0.10', 'en', { numeric: true }) <= 0) return;
  byId('preview-label').textContent = 'Editor preview';
  byId('settings-caption').textContent = 'Settings and Capture Options';
  byId('preview-note').hidden = true;
}

async function loadRelease() {
  if (!byId('download-link') || location.protocol === 'file:') return;
  try {
    const response = await fetch('release.json', {
      cache: 'no-store',
      headers: { Accept: 'application/json' },
    });
    if (!response.ok) return;
    const release = await response.json();
    if (!release || typeof release !== 'object') return;
    if (release.url) byId('release-page-link').href = release.url;
    // Pages may supply a different asset while the DMG is unavailable.
    const isDmg = /\.dmg$/i.test(release.assetName || release.downloadUrl);
    const url = (isDmg && release.downloadUrl) || release.url;
    if (url) {
      byId('download-link').href = url;
      byId('download-link-secondary').href = url;
    }
    const version = release.tagName || release.name || 'Latest release';
    byId('release-version').textContent = version;
    byId('release-tag').textContent = version;
    const date = new Date(release.publishedAt);
    const published = release.publishedAt && !Number.isNaN(date.getTime())
      ? date.toLocaleDateString('en', { month: 'short', day: 'numeric', year: 'numeric' }) : '';
    const details = { date: published };
    if (isDmg) {
      details.asset = release.assetName;
      details.digest = release.digest;
      if (release.downloadUrl) updatePreviewLabels(release.tagName);
    }
    for (const [id, value] of Object.entries(details)) {
      if (!value) continue;
      const field = byId('release-' + id);
      field.textContent = value;
      field.parentElement.hidden = false;
    }
  } catch {
    // The original links open the latest release on GitHub.
  }
}

loadRelease();
