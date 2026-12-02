-- شغّل هذا الملف في Supabase: SQL Editor -> New query -> Run  (آمن للتشغيل أكثر من مرة)

-- 1) سعر الشراء لحساب صافي الربح
alter table items add column if not exists cost_price numeric(12,2) check (cost_price >= 0);

-- 2) الأشخاص المستوردون من Excel (قبل إنشاء حسابات لهم)
create table if not exists imported_people (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text,
  total_amount numeric(12,2) not null default 0 check (total_amount >= 0),
  customer_id uuid references profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists imported_payments (
  id uuid primary key default gen_random_uuid(),
  person_id uuid not null references imported_people(id) on delete cascade,
  amount numeric(12,2) not null check (amount > 0),
  label text,
  paid_at date
);

alter table imported_people   enable row level security;
alter table imported_payments enable row level security;

drop policy if exists imp_people_owner on imported_people;
create policy imp_people_owner on imported_people for all using (is_owner()) with check (is_owner());
drop policy if exists imp_pays_owner on imported_payments;
create policy imp_pays_owner on imported_payments for all using (is_owner()) with check (is_owner());

-- 3) تجميع الأشخاص حسب الملف المرفوع (لزر «حذف الملف»)
alter table imported_people add column if not exists batch_id uuid;
alter table imported_people add column if not exists batch_name text;

notify pgrst, 'reload schema';
