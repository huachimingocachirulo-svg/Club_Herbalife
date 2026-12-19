-- Pedidos públicos seguros para Club Herbalife Orizaba
-- Ejecuta este archivo UNA sola vez en Supabase > SQL Editor.
-- Usa las columnas reales de tu proyecto: catalog_products.price,
-- orders.customer_name/customer_phone/status/total/notes y
-- order_lines.product_id/quantity/unit_price.

create or replace function public.create_public_order(
  p_customer_name text,
  p_pickup text,
  p_notes text,
  p_items jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order_id uuid;
  v_total numeric(12,2) := 0;
  v_item record;
  v_price numeric(12,2);
  v_count integer := 0;
  v_notes text;
begin
  if p_customer_name is null or length(trim(p_customer_name)) < 2 or length(trim(p_customer_name)) > 100 then
    raise exception 'Escribe un nombre válido.';
  end if;

  if p_pickup is null or trim(p_pickup) = '' or length(p_pickup) > 100 then
    raise exception 'Selecciona un horario de recogida.';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' then
    raise exception 'El pedido no contiene productos válidos.';
  end if;

  select count(*) into v_count from jsonb_array_elements(p_items);
  if v_count < 1 or v_count > 20 then
    raise exception 'El pedido debe contener entre 1 y 20 productos distintos.';
  end if;

  -- El precio siempre se consulta en la base de datos; nunca se acepta del navegador.
  for v_item in
    select
      (item->>'product_id')::uuid as product_id,
      (item->>'quantity')::integer as quantity
    from jsonb_array_elements(p_items) as elem(item)
  loop
    if v_item.quantity is null or v_item.quantity < 1 or v_item.quantity > 20 then
      raise exception 'La cantidad de un producto no es válida.';
    end if;

    select cp.price into v_price
    from public.catalog_products cp
    where cp.id = v_item.product_id
      and cp.visible = true;

    if not found then
      raise exception 'Uno de los productos ya no está disponible.';
    end if;

    if v_price is null or v_price <= 0 then
      raise exception 'El club todavía no ha configurado el precio de uno de los productos.';
    end if;

    v_total := v_total + (v_price * v_item.quantity);
  end loop;

  v_notes := 'Recogida: ' || trim(p_pickup);
  if coalesce(trim(p_notes), '') <> '' then
    v_notes := v_notes || E'\nDetalles: ' || trim(p_notes);
  end if;

  insert into public.orders (customer_name, status, total, notes)
  values (trim(p_customer_name), 'new', v_total, v_notes)
  returning id into v_order_id;

  for v_item in
    select
      (item->>'product_id')::uuid as product_id,
      (item->>'quantity')::integer as quantity
    from jsonb_array_elements(p_items) as elem(item)
  loop
    select cp.price into v_price
    from public.catalog_products cp
    where cp.id = v_item.product_id
      and cp.visible = true;

    insert into public.order_lines (order_id, product_id, quantity, unit_price)
    values (v_order_id, v_item.product_id, v_item.quantity, v_price);
  end loop;

  return v_order_id;
end;
$$;

revoke all on function public.create_public_order(text, text, text, jsonb) from public;
grant execute on function public.create_public_order(text, text, text, jsonb) to anon, authenticated;
