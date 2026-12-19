-- Club Herbalife Orizaba · esquema inicial para Supabase (PostgreSQL)
-- Ejecuta este archivo en Supabase > SQL Editor después de crear tu proyecto.
-- IMPORTANTE: activa autenticación para administradores. No publiques la service_role key.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  role text not null default 'seller' check (role in ('owner','seller'))
);

create table if not exists public.inventory_items (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  item_type text not null check (item_type in ('ingredient','finished')),
  unit text not null check (unit in ('g','ml','piece')),
  stock numeric(12,3) not null default 0 check (stock >= 0),
  min_stock numeric(12,3) not null default 0 check (min_stock >= 0),
  pack_content numeric(12,3) not null default 0,
  closed_packs integer not null default 0 check (closed_packs >= 0),
  cost_per_pack numeric(12,2) not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.recipes (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null default 'Malteadas',
  sale_price numeric(12,2) not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.recipe_ingredients (
  id uuid primary key default gen_random_uuid(),
  recipe_id uuid not null references public.recipes(id) on delete cascade,
  inventory_item_id uuid not null references public.inventory_items(id),
  quantity numeric(12,3) not null check (quantity > 0),
  unique(recipe_id, inventory_item_id)
);

create table if not exists public.catalog_products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  description text,
  category text not null,
  sale_price numeric(12,2) not null default 0,
  recipe_id uuid references public.recipes(id),
  inventory_item_id uuid references public.inventory_items(id),
  image_url text,
  visible boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.sales (
  id uuid primary key default gen_random_uuid(),
  source text not null check (source in ('physical','online')),
  payment_method text,
  status text not null default 'completed' check (status in ('completed','cancelled')),
  total numeric(12,2) not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id)
);

create table if not exists public.sale_lines (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  catalog_product_id uuid references public.catalog_products(id),
  product_name text not null,
  quantity numeric(12,3) not null check (quantity > 0),
  unit_price numeric(12,2) not null default 0,
  line_total numeric(12,2) not null default 0
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  customer_name text not null,
  customer_phone text,
  pickup_at timestamptz,
  notes text,
  status text not null default 'new' check (status in ('new','preparing','ready','delivered','cancelled')),
  total numeric(12,2) not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.order_lines (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  catalog_product_id uuid references public.catalog_products(id),
  product_name text not null,
  quantity numeric(12,3) not null check (quantity > 0),
  unit_price numeric(12,2) not null default 0,
  line_total numeric(12,2) not null default 0
);

create table if not exists public.inventory_movements (
  id uuid primary key default gen_random_uuid(),
  inventory_item_id uuid not null references public.inventory_items(id),
  movement_type text not null check (movement_type in ('purchase','sale','recipe_use','adjustment','opening')),
  quantity_delta numeric(12,3) not null,
  note text,
  related_sale_id uuid references public.sales(id),
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id)
);

create table if not exists public.purchase_receipts (
  id uuid primary key default gen_random_uuid(),
  supplier text,
  total_cost numeric(12,2) not null default 0,
  received_at timestamptz not null default now(),
  notes text
);

create table if not exists public.purchase_lines (
  id uuid primary key default gen_random_uuid(),
  purchase_id uuid not null references public.purchase_receipts(id) on delete cascade,
  inventory_item_id uuid not null references public.inventory_items(id),
  quantity numeric(12,3) not null check (quantity > 0),
  unit_cost numeric(12,2) not null default 0
);

create table if not exists public.sales_goals (
  id uuid primary key default gen_random_uuid(),
  period_type text not null check (period_type in ('daily','monthly')),
  period_start date not null,
  target_amount numeric(12,2) not null check (target_amount >= 0),
  unique(period_type, period_start)
);

-- Seguridad base: habilita RLS. Ajustaremos políticas de lectura pública del menú
-- y escritura de pedidos con una función segura antes de publicar el sitio.
alter table public.profiles enable row level security;
alter table public.inventory_items enable row level security;
alter table public.recipes enable row level security;
alter table public.recipe_ingredients enable row level security;
alter table public.catalog_products enable row level security;
alter table public.sales enable row level security;
alter table public.sale_lines enable row level security;
alter table public.orders enable row level security;
alter table public.order_lines enable row level security;
alter table public.inventory_movements enable row level security;
alter table public.purchase_receipts enable row level security;
alter table public.purchase_lines enable row level security;
alter table public.sales_goals enable row level security;

-- No se agregan políticas permisivas por defecto: el acceso queda cerrado.
-- El siguiente paso será crear políticas y funciones transaccionales según
-- el usuario administrador y el flujo de pedidos del sitio.
