-- VIMO shop: authenticated purchase requests, without payments or prices.
-- Run once in the owner's Supabase SQL editor; safe to rerun without resetting
-- product names/availability or deleting requests. This file does not alter
-- the existing VIMO robot/cloud tables, functions or authentication schema.
BEGIN;

CREATE TABLE IF NOT EXISTS public.vimo_shop_products (
  id text COLLATE "C" PRIMARY KEY,
  name text NOT NULL CHECK (pg_catalog.char_length(name) BETWEEN 1 AND 120),
  accepting_orders boolean NOT NULL DEFAULT true,
  sort_order smallint NOT NULL,
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);

INSERT INTO public.vimo_shop_products (id, name, sort_order) VALUES
  ('vimo_robot', 'فيمو', 0),
  ('headset', 'سماعات', 1),
  ('camping_backpack', 'حقيبة تخييم', 2),
  ('backpack', 'حقيبة ظهر', 3),
  ('phone_holder', 'حامل هاتف', 4),
  ('head_bow', 'فيونكة', 5),
  ('necktie', 'ربطة عنق', 6),
  ('boots_pink', 'حذاء وردي', 7),
  ('boots_black', 'حذاء أسود', 8)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.vimo_shop_orders (
  id uuid PRIMARY KEY DEFAULT pg_catalog.gen_random_uuid(),
  order_number bigint GENERATED ALWAYS AS IDENTITY UNIQUE,
  reference text GENERATED ALWAYS AS ('VIMO-'::text || order_number::text) STORED UNIQUE,
  buyer_id uuid NOT NULL,
  request_id uuid NOT NULL,
  product_ids text[] NOT NULL CHECK (pg_catalog.cardinality(product_ids) BETWEEN 1 AND 9),
  items jsonb NOT NULL CHECK (pg_catalog.jsonb_typeof(items) = 'array'),
  customer jsonb NOT NULL CHECK (pg_catalog.jsonb_typeof(customer) = 'object'),
  canonical_request jsonb NOT NULL,
  status text NOT NULL DEFAULT 'requested' CHECK (status = 'requested'),
  created_at timestamptz NOT NULL DEFAULT pg_catalog.now(),
  CONSTRAINT vimo_shop_orders_buyer_request_key UNIQUE (buyer_id, request_id)
);

CREATE INDEX IF NOT EXISTS vimo_shop_orders_buyer_created_idx
  ON public.vimo_shop_orders (buyer_id, created_at DESC);

ALTER TABLE public.vimo_shop_products ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vimo_shop_orders ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS vimo_shop_products_authenticated_read ON public.vimo_shop_products;
CREATE POLICY vimo_shop_products_authenticated_read ON public.vimo_shop_products
  FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS vimo_shop_orders_owner_read ON public.vimo_shop_orders;
CREATE POLICY vimo_shop_orders_owner_read ON public.vimo_shop_orders
  FOR SELECT TO authenticated USING (buyer_id = (SELECT auth.uid()));

REVOKE ALL ON public.vimo_shop_products FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.vimo_shop_orders FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.vimo_shop_orders_order_number_seq FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.vimo_shop_products TO authenticated;
GRANT SELECT ON public.vimo_shop_orders TO authenticated;

CREATE OR REPLACE FUNCTION public.create_shop_order_request(
  p_request_id uuid,
  p_product_ids text[],
  p_customer jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user uuid := auth.uid();
  v_products text[];
  v_name text;
  v_phone text;
  v_city text;
  v_note text;
  v_customer jsonb;
  v_canonical jsonb;
  v_existing public.vimo_shop_orders%ROWTYPE;
  v_product_count bigint;
  v_accepting boolean;
  v_items jsonb;
  v_hour_count bigint;
  v_day_count bigint;
  v_now timestamptz;
  -- Unicode whitespace accepted by the Flutter form. Control characters other
  -- than tab/newline/CR are rejected before whitespace normalization.
  v_space text := U&'[\0009-\000D\0020\0085\00A0\1680\2000-\200A\2028\2029\202F\205F\3000\FEFF]';
  v_controls text := '[' || pg_catalog.chr(1) || '-' || pg_catalog.chr(8)
    || pg_catalog.chr(11) || pg_catalog.chr(12) || pg_catalog.chr(14)
    || '-' || pg_catalog.chr(31) || pg_catalog.chr(127) || ']';
BEGIN
  IF v_user IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'AUTH_REQUIRED');
  END IF;
  IF p_request_id IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'INVALID_REQUEST');
  END IF;
  IF p_product_ids IS NULL
    OR pg_catalog.array_ndims(p_product_ids) IS DISTINCT FROM 1
    OR pg_catalog.cardinality(p_product_ids) NOT BETWEEN 1 AND 9
    OR EXISTS (SELECT 1 FROM pg_catalog.unnest(p_product_ids) AS input(id) WHERE id IS NULL)
    OR (SELECT pg_catalog.count(DISTINCT id) FROM pg_catalog.unnest(p_product_ids) AS input(id))
      <> pg_catalog.cardinality(p_product_ids)
    OR NOT ('vimo_robot' = ANY(p_product_ids)) THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'INVALID_PRODUCTS');
  END IF;
  SELECT pg_catalog.array_agg(id ORDER BY id COLLATE "C")
    INTO v_products FROM pg_catalog.unnest(p_product_ids) AS input(id);

  IF p_customer IS NULL OR pg_catalog.jsonb_typeof(p_customer) <> 'object' THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'INVALID_CUSTOMER');
  END IF;
  IF pg_catalog.jsonb_typeof(p_customer->'name') IS DISTINCT FROM 'string'
    OR pg_catalog.jsonb_typeof(p_customer->'phone') IS DISTINCT FROM 'string'
    OR pg_catalog.jsonb_typeof(p_customer->'city') IS DISTINCT FROM 'string'
    OR (p_customer ? 'note' AND pg_catalog.jsonb_typeof(p_customer->'note') IS DISTINCT FROM 'string')
    OR EXISTS (SELECT 1 FROM pg_catalog.jsonb_object_keys(p_customer) AS input(key)
      WHERE key NOT IN ('name', 'phone', 'city', 'note')) THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'INVALID_CUSTOMER');
  END IF;
  IF (p_customer->>'name') ~ v_controls OR (p_customer->>'city') ~ v_controls
    OR COALESCE(p_customer->>'note', '') ~ v_controls THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'INVALID_CUSTOMER');
  END IF;
  v_name := pg_catalog.btrim(pg_catalog.regexp_replace(p_customer->>'name', v_space || '+', ' ', 'g'));
  v_city := pg_catalog.btrim(pg_catalog.regexp_replace(p_customer->>'city', v_space || '+', ' ', 'g'));
  v_phone := pg_catalog.translate(p_customer->>'phone', '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789');
  v_phone := pg_catalog.regexp_replace(v_phone, v_space, '', 'g');
  v_phone := pg_catalog.regexp_replace(v_phone, '[().-]', '', 'g');
  v_note := pg_catalog.regexp_replace(COALESCE(p_customer->>'note', ''),
    '^' || v_space || '+|' || v_space || '+$', '', 'g');
  IF pg_catalog.char_length(v_name) NOT BETWEEN 2 AND 80
    OR pg_catalog.char_length(v_city) NOT BETWEEN 2 AND 80
    OR v_phone !~ '^\+?[0-9]{7,15}$'
    OR pg_catalog.char_length(v_note) > 500 THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'INVALID_CUSTOMER');
  END IF;
  v_customer := pg_catalog.jsonb_build_object('name', v_name, 'phone', v_phone, 'city', v_city, 'note', v_note);
  v_canonical := pg_catalog.jsonb_build_object('product_ids', v_products, 'customer', v_customer);

  -- The transaction-scoped per-user lock serializes retries and the quota
  -- check. A hash collision only serializes unrelated users; it grants no data
  -- access. The unique constraint is a second line of duplicate protection.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('vimo_shop:' || v_user::text, 0));
  SELECT * INTO v_existing FROM public.vimo_shop_orders
    WHERE buyer_id = v_user AND request_id = p_request_id;
  IF FOUND THEN
    IF v_existing.canonical_request <> v_canonical THEN
      RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'ID_CONFLICT');
    END IF;
    -- A valid replay remains valid after a product is disabled or a quota is
    -- reached. It is the same persisted request, not a new sale or payment.
    RETURN pg_catalog.jsonb_build_object('ok', true, 'order_id', v_existing.id,
      'reference', v_existing.reference, 'status', v_existing.status,
      'request_id', v_existing.request_id, 'product_ids', v_existing.product_ids);
  END IF;

  WITH selected AS (
    SELECT id, name, accepting_orders FROM public.vimo_shop_products
    WHERE id = ANY(v_products) ORDER BY id FOR SHARE
  )
  SELECT pg_catalog.count(*), pg_catalog.bool_and(accepting_orders),
    pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', id, 'name', name) ORDER BY id)
    INTO v_product_count, v_accepting, v_items FROM selected;
  IF v_product_count <> pg_catalog.cardinality(v_products) THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'INVALID_PRODUCTS');
  END IF;
  IF NOT COALESCE(v_accepting, false) THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'PRODUCT_UNAVAILABLE');
  END IF;

  v_now := pg_catalog.clock_timestamp();
  SELECT pg_catalog.count(*) FILTER (WHERE created_at >= v_now - INTERVAL '1 hour'), pg_catalog.count(*)
    INTO v_hour_count, v_day_count FROM public.vimo_shop_orders
    WHERE buyer_id = v_user AND created_at >= v_now - INTERVAL '24 hours';
  IF v_hour_count >= 3 OR v_day_count >= 10 THEN
    RETURN pg_catalog.jsonb_build_object('ok', false, 'error', 'RATE_LIMITED');
  END IF;

  INSERT INTO public.vimo_shop_orders
    (buyer_id, request_id, product_ids, items, customer, canonical_request, created_at)
  VALUES (v_user, p_request_id, v_products, v_items, v_customer, v_canonical, v_now)
  RETURNING * INTO v_existing;
  RETURN pg_catalog.jsonb_build_object('ok', true, 'order_id', v_existing.id,
    'reference', v_existing.reference, 'status', v_existing.status,
    'request_id', v_existing.request_id, 'product_ids', v_existing.product_ids);
END;
$function$;

REVOKE ALL ON FUNCTION public.create_shop_order_request(uuid, text[], jsonb) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.create_shop_order_request(uuid, text[], jsonb) TO authenticated;

COMMENT ON TABLE public.vimo_shop_orders IS
  'Authenticated purchase requests. No payment, price, stock reservation, shipment or purchase confirmation is implied.';
COMMENT ON FUNCTION public.create_shop_order_request(uuid, text[], jsonb) IS
  'One base robot plus unique accessories; owner-bound idempotency; three requests per rolling hour and ten per rolling 24 hours.';

COMMIT;
