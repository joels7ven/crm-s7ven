/// <reference types="node" />
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { describe, expect, it, vi } from 'vitest';

type Evento = { data?: { json: () => unknown }; waitUntil: (p: Promise<unknown>) => void;
  notification?: { close: () => void; data: { url: string } } };
function worker(foco = false, armazenamento = new Map<string, unknown>([['ativo',true],['usuario','usuario-a']])) {
  const eventos: Record<string, (e: Evento) => void> = {};
  const mostrar = vi.fn().mockResolvedValue(undefined);
  const abrir = vi.fn().mockResolvedValue(undefined);
  const navegar = vi.fn().mockResolvedValue(undefined);
  const focar = vi.fn().mockResolvedValue(undefined);
  const janela = { focused: foco, visibilityState: 'visible', navigate: navegar, focus: focar };
  const db = {
    close() {},
    transaction() {
      const tx: { oncomplete?: () => void; objectStore: () => unknown } = {
        objectStore: () => ({
          get: (key: string) => { queueMicrotask(() => tx.oncomplete?.()); return { result: armazenamento.get(key) }; },
          put: (value: unknown, key: string) => { armazenamento.set(key, value); queueMicrotask(() => tx.oncomplete?.()); return { result: key }; },
        }),
      };
      return tx;
    },
  };
  runInNewContext(readFileSync('public/sw.js', 'utf8'), {
    URL, Date, Promise,
    indexedDB: { open() { const req = { result: db, onsuccess: () => {} }; queueMicrotask(() => req.onsuccess()); return req; } },
    self: { addEventListener: (nome: string, fn: (e: Evento) => void) => { eventos[nome] = fn; },
      location: { origin: 'https://app.teste' }, registration: { showNotification: mostrar },
      clients: { matchAll: async () => [janela], openWindow: abrir } },
  });
  async function disparar(nome: string, dados: Partial<Evento>) {
    let espera: Promise<unknown> = Promise.resolve();
    eventos[nome]?.({ ...dados, waitUntil: (p) => { espera = p; } });
    await espera;
  }
  return { mostrar, navegar, focar, disparar, armazenamento };
}
const payload = { id: '10000000-0000-0000-0000-000000000001', usuario: 'usuario-a', titulo: 'Nova mensagem', texto: 'Abra a caixa.',
  url: '/empresa/20000000-0000-0000-0000-000000000001/caixa?conversa=30000000-0000-0000-0000-000000000001' };
describe('Service worker de avisos', () => {
  it('suprime push quando uma janela está em foco', async () => {
    const w = worker(true);
    await w.disparar('push', { data: { json: () => payload } });
    expect(w.mostrar).not.toHaveBeenCalled();
  });
  it('deduplica inclusive depois de reiniciar o worker', async () => {
    const w = worker();
    await w.disparar('push', { data: { json: () => payload } });
    await w.disparar('push', { data: { json: () => payload } });
    expect(w.mostrar).toHaveBeenCalledTimes(1);
    const novo = worker(false, w.armazenamento);
    await novo.disparar('push', { data: { json: () => payload } });
    expect(novo.mostrar).not.toHaveBeenCalled();
  });
  it('não consome evento se showNotification falhar', async () => {
    const w = worker();
    w.mostrar.mockRejectedValueOnce(new Error('indisponível'));
    await expect(w.disparar('push', { data: { json: () => payload } })).rejects.toThrow();
    await w.disparar('push', { data: { json: () => payload } });
    expect(w.mostrar).toHaveBeenCalledTimes(2);
  });
  it('recusa links externos e avisos desativados', async () => {
    const w = worker();
    await w.disparar('push', { data: { json: () => ({ ...payload, url: 'https://outro.teste' }) } });
    w.armazenamento.set('ativo', false);
    await w.disparar('push', { data: { json: () => payload } });
    expect(w.mostrar).not.toHaveBeenCalled();
  });
  it('descarta mensagens pendentes da conta anterior', async () => {
    const w = worker();
    await w.disparar('push', { data: { json: () => ({ ...payload, usuario: 'usuario-anterior' }) } });
    expect(w.mostrar).not.toHaveBeenCalled();
  });
  it('clique abre a conversa certa e traz a janela à frente', async () => {
    const w = worker();
    await w.disparar('notificationclick', { notification: { close: vi.fn(), data: { url: payload.url } } });
    expect(w.navegar).toHaveBeenCalledWith(`https://app.teste${payload.url}`);
    expect(w.focar).toHaveBeenCalledTimes(1);
  });
});
