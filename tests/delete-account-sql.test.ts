// @vitest-environment node
import { readFile } from "node:fs/promises";
import { PGlite } from "@electric-sql/pglite";
import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";

const A = "10000000-0000-4000-8000-000000000001";
const B = "10000000-0000-4000-8000-000000000002";
const JA = "20000000-0000-4000-8000-000000000001";
const JB = "20000000-0000-4000-8000-000000000002";
let db: PGlite;

describe("delete_own_account migration on PostgreSQL", () => {
  beforeAll(async () => {
    db = new PGlite();
    await db.exec(`
      create role authenticated; create role anon;
      alter default privileges grant execute on functions to anon, authenticated;
      create schema auth; create schema storage;
      create table auth.users(id uuid primary key);
      create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
      create function storage.foldername(name text) returns text[] language sql immutable as $$ select string_to_array(name, '/') $$;
      create table public.user_key_bundles (user_id uuid primary key references auth.users(id) on delete cascade);
      create table public.journals (id uuid primary key, owner_id uuid not null references auth.users(id) on delete cascade);
      create table public.pages (id uuid primary key, journal_id uuid references public.journals on delete cascade, owner_id uuid not null references auth.users(id) on delete cascade);
      create table public.pending_journal_asset_deletions (id uuid primary key default gen_random_uuid(), owner_id uuid not null references auth.users(id) on delete cascade, journal_id uuid, storage_paths text[] not null);
      create table storage.objects (name text primary key, bucket_id text);
      grant usage on schema public, auth, storage to authenticated, anon;
    `);
    await db.exec(await readFile(new URL("../supabase/migrations/010_delete_own_account.sql", import.meta.url), "utf8"));
  }, 30000);
  afterAll(async () => { await db?.close(); });
  beforeEach(async () => {
    await db.exec("reset role; truncate public.journals cascade; truncate public.pending_journal_asset_deletions; truncate storage.objects; truncate auth.users cascade;");
    await db.query("insert into auth.users(id) values ($1),($2)", [A, B]);
    await db.query("insert into public.user_key_bundles(user_id) values ($1),($2)", [A, B]);
    await db.query("insert into public.journals(id, owner_id) values ($1,$2),($3,$4)", [JA, A, JB, B]);
    await db.query("insert into public.pages(id, journal_id, owner_id) values (gen_random_uuid(),$1,$2),(gen_random_uuid(),$3,$4)", [JA, A, JB, B]);
    await db.query("select set_config('request.jwt.claim.sub', $1, false)", [A]);
    await db.exec("set role authenticated");
  });
  const count = async (table: string, owner: string, column = "owner_id") =>
    Number((await db.query<{ n: string }>(`select count(*) as n from ${table} where ${column} = $1`, [owner])).rows[0].n);

  it("removes the account and everything that references it, and nobody else's data", async () => {
    await db.query("select public.delete_own_account()");
    await db.exec("reset role");
    expect((await db.query("select id from auth.users")).rows).toEqual([{ id: B }]);
    expect(await count("public.journals", A)).toBe(0);
    expect(await count("public.pages", A)).toBe(0);
    expect(await count("public.user_key_bundles", A, "user_id")).toBe(0);
    expect(await count("public.journals", B)).toBe(1);
    expect(await count("public.pages", B)).toBe(1);
    expect(await count("public.user_key_bundles", B, "user_id")).toBe(1);
  });

  it("refuses while encrypted files are still in Storage, so no bytes are orphaned", async () => {
    await db.exec("reset role");
    await db.query("insert into storage.objects(name, bucket_id) values ($1, 'encrypted-journal-assets')", [`${A}/${JA}/a.bin`]);
    await db.exec("set role authenticated");
    await expect(db.query("select public.delete_own_account()")).rejects.toThrow("account_media_remaining");
    await db.exec("reset role");
    expect(await count("public.journals", A)).toBe(1);
  });

  it("refuses while a journal's file cleanup job is pending", async () => {
    await db.exec("reset role");
    await db.query("insert into public.pending_journal_asset_deletions(owner_id, journal_id, storage_paths) values ($1,$2,array['x'])", [A, JA]);
    await db.exec("set role authenticated");
    await expect(db.query("select public.delete_own_account()")).rejects.toThrow("account_cleanup_pending");
  });

  it("ignores other people's files and is not callable anonymously", async () => {
    await db.exec("reset role");
    await db.query("insert into storage.objects(name, bucket_id) values ($1, 'encrypted-journal-assets')", [`${B}/${JB}/b.bin`]);
    await db.exec("set role authenticated");
    await db.query("select public.delete_own_account()");
    await db.exec("reset role; set role anon");
    await expect(db.query("select public.delete_own_account()")).rejects.toThrow("permission denied");
  });

  it("needs a signed-in user", async () => {
    await db.query("select set_config('request.jwt.claim.sub', '', false)");
    await expect(db.query("select public.delete_own_account()")).rejects.toThrow("account_not_accessible");
  });
});
