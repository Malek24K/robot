-- VIMO v1. Run in a NEW Supabase project's SQL Editor.
-- Tables are RPC-only: RLS is enabled, but no client receives direct table access.
-- Every SECURITY DEFINER function has a fixed empty search_path and checks identity.
-- No service-role key is needed by the app or by the ESP32.
BEGIN;

CREATE TABLE IF NOT EXISTS public.nuno_profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 32),
  friend_code text NOT NULL UNIQUE CHECK (friend_code ~ '^[A-F0-9]{8}$'),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.nuno_friendships (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  requester uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  recipient uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted')),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (requester <> recipient)
);
CREATE UNIQUE INDEX IF NOT EXISTS nuno_friendship_pair ON public.nuno_friendships
  (least(requester, recipient), greatest(requester, recipient));
CREATE TABLE IF NOT EXISTS public.nuno_blocks (
  owner_id uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  other_id uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  PRIMARY KEY (owner_id, other_id), CHECK (owner_id <> other_id)
);
CREATE TABLE IF NOT EXISTS public.nuno_messages (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_id uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  body text NOT NULL CHECK (char_length(body) BETWEEN 1 AND 280),
  style text NOT NULL CHECK (style IN ('heart', 'cheer', 'letter', 'smile')),
  client_id uuid NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  read_at timestamptz,
  robot_delivered_at timestamptz,
  UNIQUE (sender_id, client_id), CHECK (sender_id <> recipient_id)
);
CREATE INDEX IF NOT EXISTS nuno_messages_inbox ON public.nuno_messages(recipient_id, created_at DESC);
CREATE INDEX IF NOT EXISTS nuno_messages_outbox ON public.nuno_messages(sender_id, created_at DESC);
CREATE INDEX IF NOT EXISTS nuno_messages_waiting ON public.nuno_messages(recipient_id, created_at)
  WHERE robot_delivered_at IS NULL;
CREATE TABLE IF NOT EXISTS public.nuno_robots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id uuid NOT NULL UNIQUE REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 32),
  secret_hash bytea NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  last_seen timestamptz,
  last_poll timestamptz,
  offered_message_id uuid REFERENCES public.nuno_messages(id) ON DELETE SET NULL
);
CREATE TABLE IF NOT EXISTS public.nuno_rate_limits (
  actor_id uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
  action text NOT NULL,
  window_start bigint NOT NULL,
  attempts integer NOT NULL,
  PRIMARY KEY (actor_id, action, window_start)
);

ALTER TABLE public.nuno_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.nuno_friendships ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.nuno_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.nuno_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.nuno_robots ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.nuno_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.nuno_profiles, public.nuno_friendships, public.nuno_blocks,
  public.nuno_messages, public.nuno_robots, public.nuno_rate_limits FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public._nuno_create_profile(p_user uuid, p_name text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE candidate text;
BEGIN
  IF EXISTS (SELECT 1 FROM public.nuno_profiles WHERE id = p_user) THEN RETURN; END IF;
  LOOP
    candidate := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    BEGIN
      INSERT INTO public.nuno_profiles(id, display_name, friend_code)
      VALUES (p_user, left(coalesce(nullif(btrim(p_name), ''), 'صديق فيمو'), 32), candidate);
      RETURN;
    EXCEPTION WHEN unique_violation THEN
      IF EXISTS (SELECT 1 FROM public.nuno_profiles WHERE id = p_user) THEN RETURN; END IF;
    END;
  END LOOP;
END; $$;

CREATE OR REPLACE FUNCTION public._nuno_auth_created()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM public._nuno_create_profile(NEW.id, NEW.raw_user_meta_data ->> 'display_name');
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS nuno_auth_created ON auth.users;
CREATE TRIGGER nuno_auth_created AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public._nuno_auth_created();

CREATE OR REPLACE FUNCTION public._nuno_user()
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := auth.uid(); n text;
BEGIN
  IF u IS NULL THEN RAISE EXCEPTION 'AUTH_REQUIRED' USING ERRCODE = '28000'; END IF;
  SELECT raw_user_meta_data ->> 'display_name' INTO n FROM auth.users WHERE id = u;
  IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_NOT_FOUND' USING ERRCODE = '28000'; END IF;
  PERFORM public._nuno_create_profile(u, n);
  RETURN u;
END; $$;

CREATE OR REPLACE FUNCTION public._nuno_rate(p_actor uuid, p_action text, p_max integer)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE w bigint := floor(extract(epoch FROM now()) / 3600); n integer;
BEGIN
  DELETE FROM public.nuno_rate_limits WHERE actor_id = p_actor AND window_start < w - 48;
  INSERT INTO public.nuno_rate_limits(actor_id, action, window_start, attempts)
    VALUES(p_actor, p_action, w, 1)
    ON CONFLICT (actor_id, action, window_start) DO UPDATE
      SET attempts = public.nuno_rate_limits.attempts + 1
    RETURNING attempts INTO n;
  RETURN n <= p_max;
END; $$;

CREATE OR REPLACE FUNCTION public._nuno_friends(p_a uuid, p_b uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (SELECT 1 FROM public.nuno_friendships f
    WHERE f.status = 'accepted' AND
      ((f.requester = p_a AND f.recipient = p_b) OR (f.requester = p_b AND f.recipient = p_a)))
  AND NOT EXISTS (SELECT 1 FROM public.nuno_blocks b
    WHERE (b.owner_id = p_a AND b.other_id = p_b) OR (b.owner_id = p_b AND b.other_id = p_a));
$$;

CREATE OR REPLACE FUNCTION public.nuno_dashboard()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user(); profile jsonb; friends jsonb; messages jsonb; robot jsonb; blocks jsonb;
BEGIN
  SELECT jsonb_build_object('id', id, 'name', display_name, 'friend_code', friend_code)
    INTO profile FROM public.nuno_profiles WHERE id = u;
  SELECT coalesce(jsonb_agg(t.val ORDER BY t.created_at DESC), '[]'::jsonb) INTO friends FROM (
    SELECT f.created_at, jsonb_build_object('id', f.id, 'user_id', p.id, 'name', p.display_name,
      'status', f.status, 'incoming', f.recipient = u) AS val
    FROM public.nuno_friendships f JOIN public.nuno_profiles p
      ON p.id = CASE WHEN f.requester = u THEN f.recipient ELSE f.requester END
    WHERE f.requester = u OR f.recipient = u
  ) t;
  SELECT coalesce(jsonb_agg(t.val ORDER BY t.created_at DESC), '[]'::jsonb) INTO messages FROM (
    SELECT m.created_at, jsonb_build_object('id', m.id, 'sender_id', m.sender_id,
      'recipient_id', m.recipient_id, 'sender_name', a.display_name, 'recipient_name', b.display_name,
      'body', m.body, 'style', m.style, 'created_at', m.created_at,
      'read_at', m.read_at, 'robot_delivered_at', m.robot_delivered_at) AS val
    FROM public.nuno_messages m JOIN public.nuno_profiles a ON a.id = m.sender_id
      JOIN public.nuno_profiles b ON b.id = m.recipient_id
    WHERE m.sender_id = u OR m.recipient_id = u
    ORDER BY m.created_at DESC LIMIT 100
  ) t;
  SELECT jsonb_build_object('id', id, 'name', name, 'last_seen', last_seen)
    INTO robot FROM public.nuno_robots WHERE owner_id = u;
  SELECT coalesce(jsonb_agg(jsonb_build_object('user_id', p.id, 'name', p.display_name)), '[]'::jsonb)
    INTO blocks FROM public.nuno_blocks b JOIN public.nuno_profiles p ON p.id = b.other_id WHERE b.owner_id = u;
  RETURN jsonb_build_object('ok', true, 'profile', profile, 'friends', friends,
    'messages', messages, 'robot', robot, 'blocks', blocks);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_request_friend(p_code text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user(); other_user uuid; existing public.nuno_friendships%ROWTYPE; new_id uuid;
BEGIN
  -- Return errors as data AFTER the rate counter changes so invalid attempts also count.
  IF NOT public._nuno_rate(u, 'friend_request', 20) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'RATE_LIMITED'); END IF;
  SELECT id INTO other_user FROM public.nuno_profiles WHERE friend_code = upper(btrim(p_code));
  IF other_user IS NULL THEN RETURN jsonb_build_object('ok', false, 'error', 'CODE_NOT_FOUND'); END IF;
  IF other_user = u THEN RETURN jsonb_build_object('ok', false, 'error', 'SELF_REQUEST'); END IF;
  IF EXISTS (SELECT 1 FROM public.nuno_blocks WHERE
      (owner_id = u AND other_id = other_user) OR (owner_id = other_user AND other_id = u)) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'BLOCKED'); END IF;
  SELECT * INTO existing FROM public.nuno_friendships
    WHERE (requester = u AND recipient = other_user) OR (requester = other_user AND recipient = u);
  IF FOUND THEN RETURN jsonb_build_object('ok', true, 'id', existing.id, 'status', existing.status); END IF;
  BEGIN
    INSERT INTO public.nuno_friendships(requester, recipient) VALUES(u, other_user) RETURNING id INTO new_id;
  EXCEPTION WHEN unique_violation THEN
    SELECT id INTO new_id FROM public.nuno_friendships
      WHERE (requester = u AND recipient = other_user) OR (requester = other_user AND recipient = u);
  END;
  RETURN jsonb_build_object('ok', true, 'id', new_id);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_respond_friend(p_id uuid, p_accept boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user(); f public.nuno_friendships%ROWTYPE;
BEGIN
  SELECT * INTO f FROM public.nuno_friendships WHERE id = p_id AND recipient = u AND status = 'pending' FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'NOT_ALLOWED'); END IF;
  IF p_accept IS TRUE THEN
    UPDATE public.nuno_friendships SET status = 'accepted' WHERE id = p_id;
  ELSE
    DELETE FROM public.nuno_friendships WHERE id = p_id;
  END IF;
  RETURN jsonb_build_object('ok', true);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_block_friend(p_other uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user();
BEGIN
  IF p_other IS NULL OR p_other = u OR NOT EXISTS(SELECT 1 FROM public.nuno_profiles WHERE id = p_other) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_FOUND'); END IF;
  INSERT INTO public.nuno_blocks(owner_id, other_id) VALUES (u, p_other) ON CONFLICT DO NOTHING;
  DELETE FROM public.nuno_friendships WHERE
    (requester = u AND recipient = p_other) OR (requester = p_other AND recipient = u);
  RETURN jsonb_build_object('ok', true);
END; $$;
CREATE OR REPLACE FUNCTION public.nuno_unblock_friend(p_other uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user();
BEGIN
  DELETE FROM public.nuno_blocks WHERE owner_id = u AND other_id = p_other;
  RETURN jsonb_build_object('ok', true);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_send_message(p_recipient uuid, p_body text, p_style text, p_client_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user(); prior public.nuno_messages%ROWTYPE; new_id uuid;
BEGIN
  IF p_client_id IS NULL OR p_recipient IS NULL OR p_body IS NULL OR char_length(btrim(p_body)) NOT BETWEEN 1 AND 280
    OR p_style IS NULL OR p_style NOT IN ('heart', 'cheer', 'letter', 'smile') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_INPUT'); END IF;
  SELECT * INTO prior FROM public.nuno_messages WHERE sender_id = u AND client_id = p_client_id;
  IF FOUND THEN
    IF prior.recipient_id <> p_recipient OR prior.body <> btrim(p_body) OR prior.style <> p_style THEN
      RETURN jsonb_build_object('ok', false, 'error', 'INVALID_INPUT'); END IF;
    RETURN jsonb_build_object('ok', true, 'id', prior.id, 'duplicate', true);
  END IF;
  IF NOT public._nuno_rate(u, 'send_message', 30) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'RATE_LIMITED'); END IF;
  IF NOT public._nuno_friends(u, p_recipient) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_FRIENDS'); END IF;
  BEGIN
    INSERT INTO public.nuno_messages(sender_id, recipient_id, body, style, client_id)
      VALUES(u, p_recipient, btrim(p_body), p_style, p_client_id) RETURNING id INTO new_id;
  EXCEPTION WHEN unique_violation THEN
    SELECT * INTO prior FROM public.nuno_messages WHERE sender_id = u AND client_id = p_client_id;
    IF prior.recipient_id <> p_recipient OR prior.body <> btrim(p_body) OR prior.style <> p_style THEN
      RETURN jsonb_build_object('ok', false, 'error', 'INVALID_INPUT'); END IF;
    new_id := prior.id;
  END;
  RETURN jsonb_build_object('ok', true, 'id', new_id);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_mark_read(p_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user();
BEGIN
  UPDATE public.nuno_messages SET read_at = coalesce(read_at, now()) WHERE id = p_id AND recipient_id = u;
  IF NOT FOUND THEN RETURN jsonb_build_object('ok', false, 'error', 'NOT_ALLOWED'); END IF;
  RETURN jsonb_build_object('ok', true);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_register_robot(p_name text, p_secret text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user(); robot_id uuid;
BEGIN
  IF p_name IS NULL OR char_length(btrim(p_name)) NOT BETWEEN 1 AND 32
    OR p_secret IS NULL OR p_secret !~ '^[a-f0-9]{64}$' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_INPUT'); END IF;
  IF NOT public._nuno_rate(u, 'bind_robot', 10) THEN RETURN jsonb_build_object('ok', false, 'error', 'RATE_LIMITED'); END IF;
  INSERT INTO public.nuno_robots(owner_id, name, secret_hash)
    VALUES (u, btrim(p_name), sha256(convert_to(p_secret, 'UTF8')))
    ON CONFLICT (owner_id) DO UPDATE SET name = EXCLUDED.name, secret_hash = EXCLUDED.secret_hash,
      last_seen = NULL, last_poll = NULL, offered_message_id = NULL
    RETURNING id INTO robot_id;
  RETURN jsonb_build_object('ok', true, 'device_id', robot_id);
END; $$;
CREATE OR REPLACE FUNCTION public.nuno_remove_robot()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user();
BEGIN
  DELETE FROM public.nuno_robots WHERE owner_id = u;
  RETURN jsonb_build_object('ok', true);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_device_poll(p_device_id uuid, p_secret text,
  p_ack uuid DEFAULT NULL, p_accept boolean DEFAULT true)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE r public.nuno_robots%ROWTYPE; candidate public.nuno_messages%ROWTYPE; result jsonb := NULL;
BEGIN
  IF p_device_id IS NULL OR p_secret IS NULL OR p_secret !~ '^[a-f0-9]{64}$' THEN
    RAISE EXCEPTION 'INVALID_DEVICE' USING ERRCODE = '28000'; END IF;
  SELECT * INTO r FROM public.nuno_robots WHERE id = p_device_id
    AND secret_hash = sha256(convert_to(p_secret, 'UTF8')) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_DEVICE' USING ERRCODE = '28000'; END IF;
  IF r.last_poll > now() - interval '5 seconds' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'RATE_LIMITED'); END IF;
  -- A device may acknowledge ONLY the message previously offered to that device.
  IF p_ack IS NOT NULL AND p_ack = r.offered_message_id THEN
    UPDATE public.nuno_messages SET robot_delivered_at = coalesce(robot_delivered_at, now())
      WHERE id = p_ack AND recipient_id = r.owner_id;
  END IF;
  IF p_accept IS TRUE THEN
    SELECT * INTO candidate FROM public.nuno_messages m
      WHERE m.recipient_id = r.owner_id AND m.robot_delivered_at IS NULL
        AND public._nuno_friends(m.sender_id, m.recipient_id)
      ORDER BY m.created_at, m.id LIMIT 1;
    IF FOUND THEN
      -- Intentionally omit message text and sender identifiers from the device response.
      result := jsonb_build_object('id', candidate.id, 'style', candidate.style);
    END IF;
  END IF;
  UPDATE public.nuno_robots SET last_seen = now(), last_poll = now(),
    offered_message_id = CASE WHEN candidate.id IS NOT NULL THEN candidate.id
      WHEN p_ack = r.offered_message_id THEN NULL ELSE r.offered_message_id END
    WHERE id = r.id;
  RETURN jsonb_build_object('ok', true, 'server_time', now(), 'message', result);
END; $$;

CREATE OR REPLACE FUNCTION public.nuno_delete_account()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE u uuid := public._nuno_user();
BEGIN
  DELETE FROM auth.users WHERE id = u;
  RETURN jsonb_build_object('ok', true);
END; $$;

-- Restrict ONLY this application's functions; never change unrelated project functions.
DO $$ DECLARE f record; BEGIN
  FOR f IN SELECT p.oid::regprocedure AS signature FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND (p.proname LIKE 'nuno\_%' ESCAPE '\' OR p.proname LIKE '\_nuno\_%' ESCAPE '\')
  LOOP EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', f.signature); END LOOP;
END $$;
GRANT EXECUTE ON FUNCTION public.nuno_dashboard() TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_request_friend(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_respond_friend(uuid, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_block_friend(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_unblock_friend(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_send_message(uuid, text, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_mark_read(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_register_robot(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_remove_robot() TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_delete_account() TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_device_poll(uuid, text, uuid, boolean) TO anon, authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
