/**
 * Testes de banco (npm run test:db).
 * Sobe um PostgreSQL embutido, aplica o shim do Supabase, todas as migrations em ordem
 * e roda cada arquivo de supabase/tests/*.sql dentro de uma transação desfeita no fim.
 * Observação: o PostgreSQL embutido não roda como root (use um usuário comum).
 */
import { mkdtempSync, readdirSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import EmbeddedPostgres from 'embedded-postgres';
import pg from 'pg';

const raiz = process.cwd();
const pastaMigrations = join(raiz, 'supabase', 'migrations');
const pastaTestes = join(raiz, 'supabase', 'tests');
const pastaShim = join(pastaTestes, 'shim');

const sqlDe = (pasta: string) =>
  readdirSync(pasta)
    .filter((f) => f.endsWith('.sql'))
    .sort()
    .map((f) => ({ nome: f, sql: readFileSync(join(pasta, f), 'utf8') }));

async function main() {
  const dados = mkdtempSync(join(tmpdir(), 'crm-pg-'));
  const porta = 54000 + Math.floor(Math.random() * 1000);
  const banco = new EmbeddedPostgres({
    databaseDir: dados,
    user: 'postgres',
    password: 'postgres',
    port: porta,
    persistent: false,
    initdbFlags: ['--encoding=UTF8', '--locale=C'],
    onLog: () => undefined,
    onError: () => undefined,
  });

  let falhas = 0;
  let total = 0;
  await banco.initialise();
  await banco.start();
  try {
    await banco.createDatabase('crm_teste');
    const cliente = new pg.Client({
      host: 'localhost', port: porta, user: 'postgres', password: 'postgres', database: 'crm_teste',
    });
    await cliente.connect();
    cliente.on('notice', (aviso) => {
      if (aviso.message?.startsWith('R-73 ')) console.log(aviso.message);
    });
    try {
      for (const { nome, sql } of sqlDe(pastaShim)) {
        await cliente.query(sql);
        console.log(`shim       ${nome}`);
      }
      for (const { nome, sql } of sqlDe(pastaMigrations)) {
        try {
          await cliente.query(sql);
        } catch (erro) {
          console.error(`FALHOU migration ${nome}: ${(erro as Error).message}`);
          throw erro;
        }
        console.log(`migration  ${nome}`);
      }
      // Rodar as migrations de novo não pode ser pré-requisito, mas a ordem e a sintaxe ficam validadas aqui.
      for (const { nome, sql } of sqlDe(pastaTestes)) {
        total += 1;
        try {
          await cliente.query('begin');
          await cliente.query(sql);
          console.log(`ok         ${nome}`);
        } catch (erro) {
          falhas += 1;
          console.error(`FALHOU     ${nome}\n           ${(erro as Error).message}`);
        } finally {
          await cliente.query('rollback').catch(() => undefined);
        }
      }
    } finally {
      await cliente.end();
    }
  } finally {
    await banco.stop();
    rmSync(dados, { recursive: true, force: true });
  }

  console.log(`\n${total - falhas}/${total} arquivos de teste passaram.`);
  if (falhas > 0 || total === 0) process.exitCode = 1;
}

main().catch((erro: unknown) => {
  console.error(erro);
  process.exitCode = 1;
});
