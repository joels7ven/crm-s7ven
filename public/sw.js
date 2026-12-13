/* Sem cache de conversas, sessão ou respostas da API. */
const CACHE = 'cc-offline-v1';
self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.add('/offline.html')).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (event) => { event.waitUntil(self.clients.claim()); });
self.addEventListener('fetch', (event) => {
  if (event.request.mode === 'navigate' && new URL(event.request.url).origin === self.location.origin) {
    event.respondWith(fetch(event.request).catch(() => caches.match('/offline.html')));
  }
});
function banco() {
  return new Promise((resolve, reject) => {
    const pedido = indexedDB.open('cc-push', 1);
    pedido.onupgradeneeded = () => pedido.result.createObjectStore('avisos');
    pedido.onsuccess = () => resolve(pedido.result);
    pedido.onerror = () => reject(pedido.error);
  });
}
async function registro(chave, valor) {
  const db = await banco();
  try {
    return await new Promise((resolve, reject) => {
      const tx = db.transaction('avisos', valor === undefined ? 'readonly' : 'readwrite');
      const store = tx.objectStore('avisos');
      const req = valor === undefined ? store.get(chave) : store.put(valor, chave);
      tx.oncomplete = () => resolve(req.result);
      tx.onerror = () => reject(tx.error);
    });
  } finally { db.close(); }
}
self.addEventListener('message', (event) => {
  if (event.data?.tipo === 'push-ativo') event.waitUntil((async () => {
    await registro('ativo', event.data.ativo === true);
    await registro('usuario', event.data.usuario || '');
  })());
});
let fila = Promise.resolve();
self.addEventListener('push', (event) => {
  fila = fila.catch(() => undefined).then(async () => {
    const aviso = event.data?.json();
    if (!aviso || typeof aviso.id !== 'string' || !/^[0-9a-f-]{36}$/.test(aviso.id)) return;
    if (await registro('ativo') !== true || await registro('usuario') !== aviso.usuario || await registro(aviso.id)) return;
    const janelas = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    if (janelas.some((janela) => janela.focused && janela.visibilityState === 'visible')) {
      await registro(aviso.id, Date.now());
      return;
    }
    const url = new URL(aviso.url, self.location.origin);
    if (url.origin !== self.location.origin || !/^\/empresa\/[0-9a-f-]{36}\/caixa$/.test(url.pathname)) return;
    await self.registration.showNotification(aviso.titulo || 'Chat Closer', {
      body: aviso.texto, tag: `cc-push-${aviso.id}`, icon: '/icons/icon-192.png',
      data: { url: url.href }, renotify: false,
    });
    await registro(aviso.id, Date.now());
  });
  event.waitUntil(fila);
});
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil((async () => {
    const url = new URL(event.notification.data?.url || '/', self.location.origin);
    if (url.origin !== self.location.origin) return;
    const janelas = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    const janela = janelas[0];
    if (janela) { await janela.navigate(url.href); await janela.focus(); }
    else await self.clients.openWindow(url.href);
  })());
});
