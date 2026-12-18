const { app, BrowserWindow, ipcMain, dialog, protocol, net, Menu, shell } = require('electron');
const path = require('path');
const fs = require('fs');
const { pathToFileURL } = require('url');

protocol.registerSchemesAsPrivileged([
  { scheme: 'app', privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } },
]);

const APP_DIR = path.join(__dirname, 'app');
// Vertex OS: match the system's colours and (2.0) cut-corner look.
const VERTEX = fs.existsSync('/usr/share/facet/version');
const ROUND = process.env.VERTEX_ROUND_CORNERS === '1';
let win = null;
let pendingFile = null;

function fileFromArgs(argv) {
  const f = argv.slice(1).find((a) => /\.bbox$/i.test(a));
  return f && fs.existsSync(f) ? f : null;
}

function sendFile(file) {
  if (!file || !win) return;
  try {
    const text = fs.readFileSync(file, 'utf8');
    win.webContents.send('open-file', { name: path.basename(file), path: file, text });
  } catch (e) { /* ignore unreadable file */ }
}

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', (_e, argv) => {
    if (win) { if (win.isMinimized()) win.restore(); win.focus(); sendFile(fileFromArgs(argv)); }
  });

  app.whenReady().then(() => {
    protocol.handle('app', (req) => {
      const u = new URL(req.url);
      const rel = decodeURIComponent(u.pathname).replace(/^\/+/, '');
      const file = path.normalize(path.join(APP_DIR, rel));
      if (!file.startsWith(APP_DIR)) return new Response('Forbidden', { status: 403 });
      return net.fetch(pathToFileURL(file).toString());
    });

    Menu.setApplicationMenu(null);
    win = new BrowserWindow({
      width: 1440, height: 900, minWidth: 1100, minHeight: 680,
      backgroundColor: VERTEX ? '#0b1020' : '#111318', title: 'BandBox', show: false,
      icon: path.join(APP_DIR, 'icon.png'),
      webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false },
    });
    win.once('ready-to-show', () => win.show());
    win.loadURL('app://bandbox/index.html' + (VERTEX ? '?os=vertex' + (ROUND ? '&round=1' : '') : ''));
    win.webContents.on('did-finish-load', () => {
      const f = pendingFile || fileFromArgs(process.argv);
      pendingFile = null;
      if (f) sendFile(f);
    });
    win.webContents.setWindowOpenHandler(({ url }) => { shell.openExternal(url); return { action: 'deny' }; });
    win.webContents.on('before-input-event', (_e, input) => {
      if (input.type === 'keyDown' && input.key === 'F12') win.webContents.toggleDevTools();
    });
  });

  app.on('window-all-closed', () => app.quit());
}

ipcMain.handle('save-text', async (_e, { text, defaultPath, filters, path: existing }) => {
  let file = existing;
  if (!file) {
    const r = await dialog.showSaveDialog(win, { defaultPath, filters });
    if (r.canceled || !r.filePath) return null;
    file = r.filePath;
  }
  fs.writeFileSync(file, text, 'utf8');
  return file;
});

ipcMain.handle('save-binary', async (_e, { data, defaultPath, filters }) => {
  const r = await dialog.showSaveDialog(win, { defaultPath, filters });
  if (r.canceled || !r.filePath) return null;
  fs.writeFileSync(r.filePath, Buffer.from(data));
  return r.filePath;
});

ipcMain.handle('open-text', async (_e, { filters }) => {
  const r = await dialog.showOpenDialog(win, { properties: ['openFile'], filters });
  if (r.canceled || !r.filePaths.length) return null;
  const f = r.filePaths[0];
  return { name: path.basename(f), path: f, text: fs.readFileSync(f, 'utf8') };
});

ipcMain.handle('show-in-folder', (_e, file) => { if (file) shell.showItemInFolder(file); });
