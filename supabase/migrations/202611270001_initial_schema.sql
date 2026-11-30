create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  mfa_required boolean not null default false,
  created_at timestamptz not null default now()
);
create unique index if not exists admin_users_single_admin_idx on public.admin_users ((true));
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(), name text not null, slug text not null unique,
  description text not null default '', image_url text, image_storage_path text, is_active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(), category_id uuid references public.categories(id) on delete set null,
  name text not null, slug text not null unique, description text not null default '', keywords text[] not null default '{}',
  price numeric(12,2) check (price is null or price >= 0), discount_price numeric(12,2) check (discount_price is null or (price is not null and discount_price >= 0 and discount_price <= price)),
  stock_quantity integer not null default 0 check (stock_quantity >= 0), is_featured boolean not null default false,
  is_published boolean not null default false, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists products_public_idx on public.products(is_published, created_at desc);
create index if not exists products_category_idx on public.products(category_id);
create index if not exists products_keywords_idx on public.products using gin(keywords);
create table if not exists public.product_images (
  id uuid primary key default gen_random_uuid(), product_id uuid not null references public.products(id) on delete cascade,
  image_url text not null, storage_path text, display_order integer not null default 0 check (display_order >= 0), created_at timestamptz not null default now()
);
create index if not exists product_images_order_idx on public.product_images(product_id, display_order);
create table if not exists public.reservations (
  id uuid primary key default gen_random_uuid(), reservation_number text not null unique,
  customer_name text not null check (length(trim(customer_name)) between 2 and 160),
  customer_phone text not null check (length(trim(customer_phone)) between 8 and 30), notes text check (notes is null or length(notes) <= 2000),
  status text not null default 'confirmed' check (status in ('confirmed','cancelled','completed')),
  total_quantity integer not null check (total_quantity > 0), created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index if not exists reservations_created_idx on public.reservations(created_at desc);
create index if not exists reservations_status_idx on public.reservations(status);
create table if not exists public.reservation_items (
  id uuid primary key default gen_random_uuid(), reservation_id uuid not null references public.reservations(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null, product_name_snapshot text not null,
  quantity integer not null check (quantity > 0), unit_price_snapshot numeric(12,2), created_at timestamptz not null default now()
);
create index if not exists reservation_items_reservation_idx on public.reservation_items(reservation_id);
create table if not exists public.site_settings (
  key text primary key, value text not null default '', updated_at timestamptz not null default now()
);
create or replace function public.set_updated_at() returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at=now(); return new; end; $$;
create trigger categories_updated_at before update on public.categories for each row execute function public.set_updated_at();
create trigger products_updated_at before update on public.products for each row execute function public.set_updated_at();
create trigger reservations_updated_at before update on public.reservations for each row execute function public.set_updated_at();
create trigger site_settings_updated_at before update on public.site_settings for each row execute function public.set_updated_at();
insert into public.site_settings(key,value) values
 ('phone',''),('whatsapp',''),('address',''),('instagram',''),('maps_url',''),('about',''),('low_stock_threshold','5') on conflict(key) do nothing;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.admin_users where user_id = (select auth.uid()));
$$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated;
create or replace function public.is_admin_assured() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.admin_users where user_id=(select auth.uid()) and (not mfa_required or coalesce((select auth.jwt()->>'aal'),'aal1')='aal2'));
$$;
revoke all on function public.is_admin_assured() from public;
grant execute on function public.is_admin_assured() to anon, authenticated;
create or replace function public.set_admin_mfa_required(p_required boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not (select public.is_admin()) or coalesce((select auth.jwt()->>'aal'),'aal1')<>'aal2' then raise exception 'not_authorized'; end if;
  update public.admin_users set mfa_required=p_required where user_id=(select auth.uid());
end; $$;
revoke all on function public.set_admin_mfa_required(boolean) from public, anon;
grant execute on function public.set_admin_mfa_required(boolean) to authenticated;

alter table public.admin_users enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.product_images enable row level security;
alter table public.reservations enable row level security;
alter table public.reservation_items enable row level security;
alter table public.site_settings enable row level security;

create policy "admins read own admin row" on public.admin_users for select to authenticated using (user_id = (select auth.uid()));
create policy "public reads active categories" on public.categories for select to anon, authenticated using (is_active or (select public.is_admin_assured()));
create policy "admins manage categories" on public.categories for all to authenticated using ((select public.is_admin_assured())) with check ((select public.is_admin_assured()));
create policy "public reads published products" on public.products for select to anon, authenticated using (is_published or (select public.is_admin_assured()));
create policy "admins manage products" on public.products for all to authenticated using ((select public.is_admin_assured())) with check ((select public.is_admin_assured()));
create policy "public reads images of published products" on public.product_images for select to anon, authenticated using (exists(select 1 from public.products p where p.id=product_id and (p.is_published or (select public.is_admin_assured()))));
create policy "admins manage product images" on public.product_images for all to authenticated using ((select public.is_admin_assured())) with check ((select public.is_admin_assured()));
create policy "admins read reservations" on public.reservations for select to authenticated using ((select public.is_admin_assured()));
create policy "admins read reservation items" on public.reservation_items for select to authenticated using ((select public.is_admin_assured()));
create policy "public reads settings" on public.site_settings for select to anon, authenticated using (true);
create policy "admins manage settings" on public.site_settings for all to authenticated using ((select public.is_admin_assured())) with check ((select public.is_admin_assured()));

grant select on public.categories, public.products, public.product_images, public.site_settings to anon, authenticated;
grant select on public.admin_users, public.reservations, public.reservation_items to authenticated;
grant insert, update, delete on public.categories, public.products, public.product_images, public.site_settings to authenticated;

create sequence if not exists public.reservation_number_seq;
create or replace function public.create_reservation(p_product_id uuid, p_customer_name text, p_customer_phone text, p_quantity integer, p_notes text default null)
returns table(reservation_id uuid, reservation_number text, status text)
language plpgsql security definer set search_path = '' as $$
declare v_product public.products%rowtype; v_id uuid; v_number text;
begin
  if p_product_id is null or p_quantity is null or p_quantity < 1 then raise exception 'invalid_quantity'; end if;
  if length(trim(coalesce(p_customer_name,''))) not between 2 and 160 then raise exception 'invalid_name'; end if;
  if length(trim(coalesce(p_customer_phone,''))) not between 8 and 30 or trim(p_customer_phone) !~ '^[+0-9() -]+$' then raise exception 'invalid_phone'; end if;
  select * into v_product from public.products where id=p_product_id and is_published for update;
  if not found then raise exception 'product_unavailable'; end if;
  if v_product.stock_quantity < p_quantity then raise exception 'insufficient_stock'; end if;
  update public.products set stock_quantity=stock_quantity-p_quantity, updated_at=now() where id=p_product_id;
  v_id:=gen_random_uuid();
  v_number:='FLZ-'||lpad(nextval('public.reservation_number_seq')::text,6,'0');
  insert into public.reservations(id,reservation_number,customer_name,customer_phone,notes,total_quantity)
    values(v_id,v_number,trim(p_customer_name),trim(p_customer_phone),nullif(trim(coalesce(p_notes,'')),''),p_quantity);
  insert into public.reservation_items(reservation_id,product_id,product_name_snapshot,quantity,unit_price_snapshot)
    values(v_id,v_product.id,v_product.name,p_quantity,coalesce(v_product.discount_price,v_product.price));
  return query select v_id,v_number,'confirmed'::text;
end; $$;
revoke all on function public.create_reservation(uuid,text,text,integer,text) from public, authenticated;
grant execute on function public.create_reservation(uuid,text,text,integer,text) to anon, authenticated;

create or replace function public.update_reservation_status(p_reservation_id uuid,p_status text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_res public.reservations%rowtype;
begin
  if not (select public.is_admin_assured()) then raise exception 'not_authorized'; end if;
  if p_status not in ('cancelled','completed') then raise exception 'invalid_status'; end if;
  select * into v_res from public.reservations where id=p_reservation_id for update;
  if not found then raise exception 'reservation_not_found'; end if;
  if v_res.status='confirmed' and p_status='cancelled' then
    update public.products p set stock_quantity=p.stock_quantity+ri.quantity,updated_at=now()
      from public.reservation_items ri where ri.reservation_id=v_res.id and ri.product_id=p.id;
  elsif v_res.status<>'confirmed' then raise exception 'invalid_transition'; end if;
  update public.reservations set status=p_status,updated_at=now() where id=v_res.id;
end; $$;
revoke all on function public.update_reservation_status(uuid,text) from public, anon;
grant execute on function public.update_reservation_status(uuid,text) to authenticated;

insert into public.categories(name,slug,description) values
 ('أدوات السفرة والضيافة','tableware','اختيارات أنيقة للسفرة والضيافة.'),
 ('أدوات التقديم','serving','تفاصيل جميلة لتقديم الضيافة.'),
 ('مستلزمات الحمام','bath','قطع عملية بلمسات رقيقة.'),
 ('زجاجات ومستلزمات الشرب','bottles','زجاجات ومستلزمات للاستخدام اليومي.')
on conflict(slug) do nothing;
insert into public.products(category_id,name,slug,description,stock_quantity,is_published)
select c.id,v.name,v.slug,v.description,0,false from (values
 ('tableware','طقم كاسات ساق فضي','طقم-كاسات-ساق-فضي','طقم من 6 كاسات أنيق بتصميم ساق فضي، مناسب لتقديم المشروبات وإضافة لمسة راقية للسفرة.'),
 ('tableware','طقم كاسات ساق ذهبي','طقم-كاسات-ساق-ذهبي','طقم من 6 كاسات بتصميم ساق ذهبي أنيق، مناسب للضيافة والمناسبات.'),
 ('serving','طقم صواني بنقشة النجمة الإسلامية','طقم-صواني-النجمة-الإسلامية','طقم من قطعتين صوانٍ مميز بنقشة النجمة الإسلامية، مصنوع من الخشب الطبيعي.'),
 ('bath','طقم فوط حمام صغير بالكريز','طقم-فوط-حمام-كريز','طقم فوط حمام صغير بتصميم الكريز، يجمع بين الشكل الجميل والاستخدام العملي.'),
 ('bottles','زجاجة مياه برسمة قطة وفيونكة','زجاجة-قطة-وفيونكة','زجاجة مياه بتصميم لطيف يجمع بين رسمة القطة والفيونكة.'),
 ('bottles','زجاجة مياه Stitch – Stay Positive','زجاجة-stitch-stay-positive','زجاجة مياه بتصميم Stitch وعبارة Stay Positive.'),
 ('bottles','زجاجة مياه برسمة زرافة','زجاجة-مياه-زرافة','زجاجة مياه بتصميم زرافة لطيف ومميز.')
) as v(category_slug,name,slug,description) join public.categories c on c.slug=v.category_slug
on conflict(slug) do nothing;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('product-images','product-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
create policy "public reads product images bucket" on storage.objects for select to anon,authenticated using (bucket_id='product-images');
create policy "admins upload product images" on storage.objects for insert to authenticated with check (bucket_id='product-images' and (select public.is_admin_assured()));
create policy "admins update product images" on storage.objects for update to authenticated using (bucket_id='product-images' and (select public.is_admin_assured())) with check (bucket_id='product-images' and (select public.is_admin_assured()));
create policy "admins delete product images" on storage.objects for delete to authenticated using (bucket_id='product-images' and (select public.is_admin_assured()));
