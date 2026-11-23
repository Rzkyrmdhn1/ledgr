-- =====================================================================
-- Ledgr - skema database Supabase (PostgreSQL)
-- Jalankan sekali di Supabase Dashboard -> SQL Editor -> New query -> Run.
-- Aman dijalankan ulang (IF NOT EXISTS / OR REPLACE / DROP ... IF EXISTS).
--
-- Prinsip:
-- * Setiap baris milik satu akun (kolom user_id = auth.users.id).
-- * Row Level Security (RLS) aktif di SEMUA tabel: pengguna hanya bisa
--   membaca dan menulis barisnya sendiri. Karena itu publishable/anon key
--   aman ada di aplikasi dan repo publik.
-- * Struktur sama dengan database lokal (drift): id dibuat aplikasi (teks)
--   dan setiap data milik satu buku. Primary key = (user_id, book_id, id),
--   karena id seperti 'w_1' bisa sama di buku Pribadi dan Usaha.
-- * Nominal Rupiah disimpan sebagai bigint (tanpa desimal).
-- * created_at / updated_at / deleted_at disiapkan untuk sinkronisasi
--   minggu 3 ("perubahan terakhir menang") dan hapus lunak.
-- =====================================================================

-- ---------- Fungsi bantu: updated_at otomatis ----------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------- profiles: satu baris per akun ----------
create table if not exists public.profiles (
  id          uuid primary key references auth.users (id) on delete cascade,
  nickname    text check (char_length(nickname) <= 30),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- Profil dibuat otomatis saat pengguna mendaftar (nickname dari metadata daftar).
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, nickname)
  values (new.id, left(new.raw_user_meta_data ->> 'nickname', 30))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- books: buku Pribadi / Usaha ----------
create table if not exists public.books (
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id          text not null,
  name        text not null check (char_length(name) between 1 and 30),
  mode        text not null check (mode in ('personal', 'business')),
  owner_name  text not null default '' check (char_length(owner_name) <= 30),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  primary key (user_id, id)
);

-- ---------- wallets: kantong ----------
create table if not exists public.wallets (
  user_id          uuid not null default auth.uid() references auth.users (id) on delete cascade,
  book_id          text not null,
  id               text not null,
  name             text not null check (char_length(name) between 1 and 30),
  type             text not null check (type in ('cash', 'bank', 'ewallet', 'other')),
  icon_key         text not null,
  color            bigint not null,
  initial_balance  bigint not null default 0,
  sort_order       integer not null default 0,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  deleted_at       timestamptz,
  primary key (user_id, book_id, id),
  foreign key (user_id, book_id) references public.books (user_id, id) on delete cascade
);

-- ---------- categories ----------
create table if not exists public.categories (
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  book_id     text not null,
  id          text not null,
  name        text not null check (char_length(name) between 1 and 30),
  type        text not null check (type in ('income', 'expense')),
  icon_key    text not null,
  color       bigint not null,
  cost_group  text check (cost_group in ('cogs', 'operating')),  -- khusus mode Usaha (laba rugi)
  sort_order  integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  primary key (user_id, book_id, id),
  foreign key (user_id, book_id) references public.books (user_id, id) on delete cascade
);

-- ---------- transactions ----------
create table if not exists public.transactions (
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  book_id       text not null,
  id            text not null,
  type          text not null check (type in ('income', 'expense', 'transfer')),
  amount        bigint not null check (amount > 0 and amount <= 9999999999),
  wallet_id     text not null,
  to_wallet_id  text,
  category_id   text,
  date          timestamptz not null,
  note          text not null default '' check (char_length(note) <= 80),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz,
  primary key (user_id, book_id, id),
  foreign key (user_id, book_id) references public.books (user_id, id) on delete cascade,
  foreign key (user_id, book_id, wallet_id) references public.wallets (user_id, book_id, id),
  foreign key (user_id, book_id, to_wallet_id) references public.wallets (user_id, book_id, id),
  foreign key (user_id, book_id, category_id) references public.categories (user_id, book_id, id),
  -- transfer wajib punya kantong tujuan yang berbeda; selain transfer wajib kategori
  check (
    (type = 'transfer' and to_wallet_id is not null and to_wallet_id <> wallet_id and category_id is null)
    or (type <> 'transfer' and to_wallet_id is null and category_id is not null)
  )
);

-- ---------- budgets: anggaran bulanan per kategori ----------
create table if not exists public.budgets (
  user_id       uuid not null default auth.uid() references auth.users (id) on delete cascade,
  book_id       text not null,
  id            text not null,
  category_id   text not null,
  limit_amount  bigint not null check (limit_amount > 0),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  deleted_at    timestamptz,
  primary key (user_id, book_id, id),
  unique (user_id, book_id, category_id),
  foreign key (user_id, book_id) references public.books (user_id, id) on delete cascade,
  foreign key (user_id, book_id, category_id) references public.categories (user_id, book_id, id) on delete cascade
);

-- ---------- saving_goals: target tabungan ----------
create table if not exists public.saving_goals (
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  book_id     text not null,
  id          text not null,
  name        text not null check (char_length(name) between 1 and 30),
  icon_key    text not null,
  target      bigint not null check (target > 0),
  saved       bigint not null default 0 check (saved >= 0),
  deadline    date,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  primary key (user_id, book_id, id),
  foreign key (user_id, book_id) references public.books (user_id, id) on delete cascade
);

-- ---------- debts: utang / piutang ----------
create table if not exists public.debts (
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  book_id     text not null,
  id          text not null,
  person      text not null check (char_length(person) between 1 and 30),
  amount      bigint not null check (amount > 0),
  owed_to_me  boolean not null,          -- true = piutang (orang lain berutang ke kita)
  due_date    date,
  paid        boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  deleted_at  timestamptz,
  primary key (user_id, book_id, id),
  foreign key (user_id, book_id) references public.books (user_id, id) on delete cascade
);

-- ---------- Indeks untuk sinkronisasi dan laporan ----------
create index if not exists transactions_user_updated_idx on public.transactions (user_id, updated_at);
create index if not exists transactions_user_book_date_idx on public.transactions (user_id, book_id, date);

-- ---------- Trigger updated_at + RLS untuk semua tabel data ----------
do $$
declare
  t text;
begin
  foreach t in array array['books', 'wallets', 'categories', 'transactions', 'budgets', 'saving_goals', 'debts']
  loop
    execute format('drop trigger if exists set_updated_at on public.%I', t);
    execute format('create trigger set_updated_at before update on public.%I
                    for each row execute function public.set_updated_at()', t);

    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "pemilik_select" on public.%I', t);
    execute format('drop policy if exists "pemilik_insert" on public.%I', t);
    execute format('drop policy if exists "pemilik_update" on public.%I', t);
    execute format('drop policy if exists "pemilik_delete" on public.%I', t);
    execute format('create policy "pemilik_select" on public.%I for select to authenticated
                    using ((select auth.uid()) = user_id)', t);
    execute format('create policy "pemilik_insert" on public.%I for insert to authenticated
                    with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "pemilik_update" on public.%I for update to authenticated
                    using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', t);
    execute format('create policy "pemilik_delete" on public.%I for delete to authenticated
                    using ((select auth.uid()) = user_id)', t);
  end loop;
end;
$$;

-- profiles: pengguna hanya melihat dan mengubah profilnya sendiri.
drop trigger if exists set_updated_at on public.profiles;
create trigger set_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();
alter table public.profiles enable row level security;
drop policy if exists "pemilik_select" on public.profiles;
drop policy if exists "pemilik_update" on public.profiles;
create policy "pemilik_select" on public.profiles for select to authenticated
  using ((select auth.uid()) = id);
create policy "pemilik_update" on public.profiles for update to authenticated
  using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

-- ---------- Pengamanan: batas ukuran dan rentang nilai ----------
-- Publishable key bersifat publik, jadi server tidak boleh hanya mengandalkan
-- validasi di aplikasi. Batas ini mencegah kuota database dihabiskan oleh baris
-- berukuran besar dan menolak nominal di luar rentang aplikasi (kMaxAmount).
do $$
declare
  r record;
begin
  for r in
    select * from (values
      ('books', 'ledgr_id_len', 'char_length(id) between 1 and 64'),
      ('wallets', 'ledgr_id_len', 'char_length(id) between 1 and 64 and char_length(book_id) between 1 and 64'),
      ('wallets', 'ledgr_icon_len', 'char_length(icon_key) between 1 and 40'),
      ('wallets', 'ledgr_color_range', 'color between 0 and 4294967295'),
      ('wallets', 'ledgr_balance_range', 'initial_balance between -9999999999 and 9999999999'),
      ('categories', 'ledgr_id_len', 'char_length(id) between 1 and 64 and char_length(book_id) between 1 and 64'),
      ('categories', 'ledgr_icon_len', 'char_length(icon_key) between 1 and 40'),
      ('categories', 'ledgr_color_range', 'color between 0 and 4294967295'),
      ('transactions', 'ledgr_id_len', 'char_length(id) between 1 and 64 and char_length(book_id) between 1 and 64'),
      ('transactions', 'ledgr_ref_len', 'char_length(wallet_id) <= 64 and char_length(to_wallet_id) <= 64 and char_length(category_id) <= 64'),
      ('budgets', 'ledgr_id_len', 'char_length(id) between 1 and 64 and char_length(book_id) between 1 and 64'),
      ('budgets', 'ledgr_ref_len', 'char_length(category_id) <= 64'),
      ('budgets', 'ledgr_limit_range', 'limit_amount <= 9999999999'),
      ('saving_goals', 'ledgr_id_len', 'char_length(id) between 1 and 64 and char_length(book_id) between 1 and 64'),
      ('saving_goals', 'ledgr_icon_len', 'char_length(icon_key) between 1 and 40'),
      ('saving_goals', 'ledgr_amount_range', 'target <= 9999999999 and saved <= 999999999999'),
      ('debts', 'ledgr_id_len', 'char_length(id) between 1 and 64 and char_length(book_id) between 1 and 64'),
      ('debts', 'ledgr_amount_range', 'amount <= 9999999999')
    ) as v(tbl, con, expr)
  loop
    execute format('alter table public.%I drop constraint if exists %I', r.tbl, r.con);
    execute format('alter table public.%I add constraint %I check (%s)', r.tbl, r.con, r.expr);
  end loop;
end;
$$;

-- ---------- Pengamanan: batas jumlah baris per akun ----------
-- Batas diberikan lewat argumen trigger. Baris yang sudah ada tetap boleh
-- di-upsert walaupun kuota penuh, supaya data lama tetap bisa diperbarui.
create or replace function public.enforce_row_quota()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  max_rows integer := TG_ARGV[0]::integer;
  total    bigint;
  found_row boolean;
begin
  -- Kunci per akun + tabel agar insert bersamaan tidak bisa melewati batas.
  perform pg_advisory_xact_lock(hashtextextended(TG_TABLE_NAME || ':' || new.user_id::text, 0));
  execute format('select count(*) from public.%I where user_id = $1', TG_TABLE_NAME)
    into total using new.user_id;
  if total < max_rows then
    return new;
  end if;

  if TG_TABLE_NAME = 'books' then
    select exists (select 1 from public.books b where b.user_id = new.user_id and b.id = new.id) into found_row;
  else
    execute format('select exists (select 1 from public.%I where user_id = $1 and book_id = $2 and id = $3)', TG_TABLE_NAME)
      into found_row using new.user_id, to_jsonb(new) ->> 'book_id', new.id;
  end if;
  if found_row then
    return new;
  end if;

  raise exception 'Batas data akun tercapai untuk %', TG_TABLE_NAME using errcode = 'P0001';
end;
$$;

do $$
declare
  r record;
begin
  for r in
    select * from (values
      ('books', 10), ('wallets', 200), ('categories', 500), ('transactions', 50000),
      ('budgets', 500), ('saving_goals', 200), ('debts', 1000)
    ) as v(tbl, max_rows)
  loop
    execute format('drop trigger if exists enforce_row_quota on public.%I', r.tbl);
    execute format('create trigger enforce_row_quota before insert on public.%I
                    for each row execute function public.enforce_row_quota(%L)', r.tbl, r.max_rows);
  end loop;
end;
$$;

-- Selesai. Cek: Table Editor harus menampilkan 8 tabel dengan label "RLS enabled".
