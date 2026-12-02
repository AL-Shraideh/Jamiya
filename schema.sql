-- شغّل هذا الملف كاملاً في Supabase: SQL Editor -> New query -> Run

create table if not exists profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '',
  phone text,
  role text not null default 'customer' check (role in ('owner','customer')),
  created_at timestamptz not null default now()
);

create table if not exists items (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references profiles(id) on delete cascade,
  title text not null,
  total_price numeric(12,2) not null check (total_price >= 0),
  created_at timestamptz not null default now()
);

-- جدول الأقساط: كل قسط له تاريخ ومبلغ (المبلغ متغيّر)
create table if not exists installments (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references items(id) on delete cascade,
  due_date date not null,
  amount numeric(12,2) not null check (amount > 0)
);

create table if not exists payments (
  id uuid primary key default gen_random_uuid(),
  item_id uuid not null references items(id) on delete cascade,
  customer_id uuid not null references profiles(id) on delete cascade,
  amount numeric(12,2) not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending','confirmed')),
  note text,
  paid_at timestamptz not null default now()
);

create table if not exists settings (
  id int primary key default 1 check (id = 1),
  bank_name text,
  account_number text,
  account_holder text,
  notes text
);
insert into settings (id) values (1) on conflict do nothing;

-- هل المستخدم الحالي هو المالك؟
create or replace function is_owner() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'owner');
$$;

-- إنشاء ملف تعريفي تلقائياً عند إنشاء أي حساب
create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, name, phone)
  values (new.id, coalesce(new.raw_user_meta_data->>'name',''), new.raw_user_meta_data->>'phone');
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function handle_new_user();

-- الأمان: كل زبون يرى بياناته فقط، والمالك يرى الجميع
alter table profiles     enable row level security;
alter table items        enable row level security;
alter table installments enable row level security;
alter table payments     enable row level security;
alter table settings     enable row level security;

create policy profiles_select on profiles for select using (id = auth.uid() or is_owner());
create policy profiles_owner_write on profiles for update using (is_owner());
create policy profiles_owner_delete on profiles for delete using (is_owner());

create policy items_select on items for select using (customer_id = auth.uid() or is_owner());
create policy items_owner_ins on items for insert with check (is_owner());
create policy items_owner_upd on items for update using (is_owner());
create policy items_owner_del on items for delete using (is_owner());

create policy inst_select on installments for select using (
  is_owner() or exists (select 1 from items i where i.id = item_id and i.customer_id = auth.uid())
);
create policy inst_owner_ins on installments for insert with check (is_owner());
create policy inst_owner_upd on installments for update using (is_owner());
create policy inst_owner_del on installments for delete using (is_owner());

create policy pay_select on payments for select using (customer_id = auth.uid() or is_owner());
create policy pay_insert on payments for insert with check (
  is_owner() or (
    customer_id = auth.uid() and status = 'pending'
    and exists (select 1 from items i where i.id = item_id and i.customer_id = auth.uid())
  )
);
create policy pay_owner_upd on payments for update using (is_owner());
create policy pay_owner_del on payments for delete using (is_owner());

create policy settings_select on settings for select using (auth.role() = 'authenticated');
create policy settings_owner_upd on settings for update using (is_owner());

-- بعد إنشاء حسابك أنت (انظر README) شغّل هذا السطر وغيّر البريد:
-- update profiles set role = 'owner' where id = (select id from auth.users where email = 'YOUR_EMAIL_HERE');
