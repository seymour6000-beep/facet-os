const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('bbox', {
  saveText: (o) => ipcRenderer.invoke('save-text', o),
  saveBinary: (o) => ipcRenderer.invoke('save-binary', o),
  openText: (o) => ipcRenderer.invoke('open-text', o),
  showInFolder: (f) => ipcRenderer.invoke('show-in-folder', f),
  onOpenFile: (cb) => ipcRenderer.on('open-file', (_e, d) => cb(d)),
});
