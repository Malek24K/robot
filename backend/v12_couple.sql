-- Apply AFTER supabase.sql. Additive migration for an existing VIMO database.
BEGIN;
CREATE TABLE IF NOT EXISTS public.nuno_couples(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 a uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
 b uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
 requested_by uuid NOT NULL REFERENCES public.nuno_profiles(id) ON DELETE CASCADE,
 accepted boolean NOT NULL DEFAULT false,created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(a<b),CHECK(requested_by IN(a,b)),UNIQUE(a,b)
);
ALTER TABLE public.nuno_couples ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.nuno_couples FROM PUBLIC,anon,authenticated;
ALTER TABLE public.nuno_messages ADD COLUMN IF NOT EXISTS oled_frames jsonb;
ALTER TABLE public.nuno_messages ADD COLUMN IF NOT EXISTS couple_id uuid;
-- The RPC owns all mutations; a transaction-wide lock serializes pair changes
-- and enforces ONE pending/accepted pairing per person, in either column.
CREATE OR REPLACE FUNCTION public._nuno_pair(p_user uuid)
RETURNS public.nuno_couples LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT c FROM public.nuno_couples c WHERE (c.a=p_user OR c.b=p_user)
 AND public._nuno_friends(c.a,c.b) LIMIT 1;
$$;
CREATE OR REPLACE FUNCTION public.nuno_couple_request(p_other uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE u uuid:=public._nuno_user();c public.nuno_couples%ROWTYPE;
BEGIN
 PERFORM pg_advisory_xact_lock(81773312);
 IF p_other IS NULL OR p_other=u OR NOT public._nuno_friends(u,p_other) THEN RETURN jsonb_build_object('ok',false,'error','NOT_FRIENDS'); END IF;
 DELETE FROM public.nuno_couples WHERE NOT public._nuno_friends(a,b);
 SELECT * INTO c FROM public.nuno_couples WHERE a IN(u,p_other) OR b IN(u,p_other) LIMIT 1;
 IF FOUND THEN
  IF c.a=least(u,p_other) AND c.b=greatest(u,p_other) THEN RETURN jsonb_build_object('ok',true,'id',c.id); END IF;
  RETURN jsonb_build_object('ok',false,'error','ALREADY_PAIRED');
 END IF;
 IF NOT public._nuno_rate(u,'couple_request',10) THEN RETURN jsonb_build_object('ok',false,'error','RATE_LIMITED'); END IF;
 INSERT INTO public.nuno_couples(a,b,requested_by) VALUES(least(u,p_other),greatest(u,p_other),u) RETURNING * INTO c;
 RETURN jsonb_build_object('ok',true,'id',c.id);
END;$$;
CREATE OR REPLACE FUNCTION public.nuno_couple_respond(p_id uuid,p_accept boolean)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE u uuid:=public._nuno_user();c public.nuno_couples%ROWTYPE;
BEGIN
 PERFORM pg_advisory_xact_lock(81773312);
 SELECT * INTO c FROM public.nuno_couples WHERE id=p_id AND u IN(a,b) FOR UPDATE;
 IF NOT FOUND OR c.requested_by=u OR p_accept IS NULL OR NOT public._nuno_friends(c.a,c.b) THEN RETURN jsonb_build_object('ok',false,'error','NOT_ALLOWED'); END IF;
 IF p_accept THEN UPDATE public.nuno_couples SET accepted=true WHERE id=p_id;
 ELSE DELETE FROM public.nuno_couples WHERE id=p_id; END IF;
 RETURN jsonb_build_object('ok',true);
END;$$;
CREATE OR REPLACE FUNCTION public.nuno_couple_remove()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE u uuid:=public._nuno_user();
BEGIN
 PERFORM pg_advisory_xact_lock(81773312);
 DELETE FROM public.nuno_couples WHERE a=u OR b=u;
 RETURN jsonb_build_object('ok',true);
END;$$;
CREATE OR REPLACE FUNCTION public.nuno_dashboard_v2()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE u uuid:=public._nuno_user();d jsonb:=public.nuno_dashboard();c public.nuno_couples%ROWTYPE;p uuid;v jsonb;
BEGIN
 c:=public._nuno_pair(u);
 IF c.id IS NOT NULL THEN
  p:=CASE WHEN c.a=u THEN c.b ELSE c.a END;
  SELECT jsonb_build_object('id',c.id,'user_id',p,'name',n.display_name,'accepted',c.accepted,
   'incoming',c.requested_by<>u,'robot_registered',r.id IS NOT NULL,
   'robot_last_seen',r.last_seen,'robot_online',coalesce(r.last_seen>now()-interval '90 seconds',false)) INTO v
   FROM public.nuno_profiles n LEFT JOIN public.nuno_robots r ON r.owner_id=n.id WHERE n.id=p;
 END IF;
 RETURN d||jsonb_build_object('couple',v);
END;$$;
CREATE OR REPLACE FUNCTION public._nuno_valid_frames(p jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE f jsonb;s text;
BEGIN
 IF p IS NULL OR jsonb_typeof(p)<>'array' THEN RETURN false; END IF;
 IF jsonb_array_length(p) NOT BETWEEN 1 AND 8 THEN RETURN false; END IF;
 FOR f IN SELECT value FROM jsonb_array_elements(p) LOOP
  IF jsonb_typeof(f)<>'string' THEN RETURN false; END IF;
  s:=f#>>'{}';IF length(s)<>896 OR s!~'^[A-Za-z0-9+/]+$' OR octet_length(decode(s,'base64'))<>672 THEN RETURN false; END IF;
 END LOOP;RETURN true;
EXCEPTION WHEN OTHERS THEN RETURN false;
END;$$;
CREATE OR REPLACE FUNCTION public.nuno_send_message_v2(p_recipient uuid,p_body text,p_style text,p_client_id uuid,p_frames jsonb,p_couple boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE u uuid:=public._nuno_user();c public.nuno_couples%ROWTYPE;pair_id uuid;prior public.nuno_messages%ROWTYPE;new_id uuid;
BEGIN
 IF p_recipient IS NULL OR p_client_id IS NULL OR p_couple IS NULL OR p_body IS NULL OR char_length(btrim(p_body)) NOT BETWEEN 1 AND 280
 OR p_style IS NULL OR p_style NOT IN('heart','cheer','letter','smile') OR NOT public._nuno_valid_frames(p_frames) THEN RETURN jsonb_build_object('ok',false,'error','INVALID_INPUT'); END IF;
 IF NOT public._nuno_friends(u,p_recipient) THEN RETURN jsonb_build_object('ok',false,'error','NOT_FRIENDS'); END IF;
 IF p_couple THEN
  c:=public._nuno_pair(u);
  IF c.id IS NULL OR NOT c.accepted OR p_recipient NOT IN(c.a,c.b) THEN RETURN jsonb_build_object('ok',false,'error','NOT_PAIRED'); END IF;pair_id:=c.id;
 END IF;
 SELECT * INTO prior FROM public.nuno_messages WHERE sender_id=u AND client_id=p_client_id;
 IF FOUND THEN
  IF prior.recipient_id<>p_recipient OR prior.body<>btrim(p_body) OR prior.style<>p_style OR prior.oled_frames IS DISTINCT FROM p_frames OR prior.couple_id IS DISTINCT FROM pair_id THEN RETURN jsonb_build_object('ok',false,'error','ID_CONFLICT'); END IF;
  RETURN jsonb_build_object('ok',true,'id',prior.id,'duplicate',true);
 END IF;
 IF NOT public._nuno_rate(u,'send_message',30) THEN RETURN jsonb_build_object('ok',false,'error','RATE_LIMITED'); END IF;
 BEGIN
  INSERT INTO public.nuno_messages(sender_id,recipient_id,body,style,client_id,oled_frames,couple_id)
  VALUES(u,p_recipient,btrim(p_body),p_style,p_client_id,p_frames,pair_id) RETURNING id INTO new_id;
 EXCEPTION WHEN unique_violation THEN
  SELECT * INTO prior FROM public.nuno_messages WHERE sender_id=u AND client_id=p_client_id;
  IF prior.recipient_id<>p_recipient OR prior.body<>btrim(p_body) OR prior.style<>p_style OR prior.oled_frames IS DISTINCT FROM p_frames OR prior.couple_id IS DISTINCT FROM pair_id THEN RETURN jsonb_build_object('ok',false,'error','ID_CONFLICT'); END IF;new_id:=prior.id;
 END;
 RETURN jsonb_build_object('ok',true,'id',new_id);
END;$$;
-- _nuno_symbol_frames is generated below, using the same 128x42 MSB-first layout.

CREATE OR REPLACE FUNCTION public._nuno_symbol_frames(p_style text) RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT jsonb_build_array(CASE p_style
 WHEN 'heart' THEN 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHwB8AAAAAAAAAAAAAAAAAH/B/wAAAAAAAAAAAAAAAAH/9//AAAAAAAAAAAAAAAAD////4AAAAAAAAAAAAAAAA////+AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAH////8AAAAAAAAAAAAAAAB/////AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAH////8AAAAAAAAAAAAAAAB/////AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAH////8AAAAAAAAAAAAAAAB/////AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAD////4AAAAAAAAAAAAAAAA////+AAAAAAAAAAAAAAAAP////gAAAAAAAAAAAAAAAB////wAAAAAAAAAAAAAAAAP///4AAAAAAAAAAAAAAAAD///+AAAAAAAAAAAAAAAAAf///AAAAAAAAAAAAAAAAAD///gAAAAAAAAAAAAAAAAAf//wAAAAAAAAAAAAAAAAAD//4AAAAAAAAAAAAAAAAAAf/8AAAAAAAAAAAAAAAAAAD/+AAAAAAAAAAAAAAAAAAAf/AAAAAAAAAAAAAAAAAAAB/AAAAAAAAAAAAAAAAAAAAPgAAAAAAAAAAAAAAAAAAAAgAAAAAAAAAAAAAAAAAAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
 WHEN 'cheer' THEN 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAcAAAAAAAAAAAAAAAAAAAAHAAAAAAAAAAAAAAAAAAAABwAAAAAAAAAAAAAAAAAAAAcAAAAAAAAAAAAAAAAAAAAHAAAAAAAAAAAAAAAAAAAABwAAAAAAAAAAAAAAAAAAAAcAAAAAAAAAAAAAAAAAAAQHAQAAAAAAAAAAAAAAAAACBwIAAAAAAAAAAAAAAAAAAQcEAAAAAAAAAAAAAAAAAACHCAAAAAAAAAAAAAAAAAAARxAAAAAAAAAAAAAAAAAAACcgAAAAAAAAAAAAAAAAAAAXQAAAAAAAAAAAAAAAAAAAD4AAAAAAAAAAAAAAAAAH/////wAAAAAAAAAAAAAAB/////8AAAAAAAAAAAAAAAf/////AAAAAAAAAAAAAAAAAA+AAAAAAAAAAAAAAAAAAAAXQAAAAAAAAAAAAAAAAAAAJyAAAAAAAAAAAAAAAAAAAEcQAAAAAAAAAAAAAAAAAACHCAAAAAAAAAAAAAAAAAABBwQAAAAAAAAAAAAAAAAAAgcCAAAAAAAAAAAAAAAAAAQHAQAAAAAAAAAAAAAAAAAABwAAAAAAAAAAAAAAAAAAAAcAAAAAAAAAAAAAAAAAAAAHAAAAAAAAAAAAAAAAAAAABwAAAAAAAAAAAAAAAAAAAAcAAAAAAAAAAAAAAAAAAAAHAAAAAAAAAAAAAAAAAAAABwAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
 WHEN 'letter' THEN 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAH///////gAAAAAAAAAAAABwAAAAAA4AAAAAAAAAAAAAWAAAAAAaAAAAAAAAAAAAAEwAAAAAMgAAAAAAAAAAAABDAAAAAMIAAAAAAAAAAAAAQYAAAAGCAAAAAAAAAAAAAEDAAAADAgAAAAAAAAAAAABAMAAADAIAAAAAAAAAAAAAQBgAABgCAAAAAAAAAAAAAEAMAAAwAgAAAAAAAAAAAABAAgAAQAIAAAAAAAAAAAAAQAGAAYACAAAAAAAAAAAAAEAAwAMAAgAAAAAAAAAAAABAAGAGAAIAAAAAAAAAAAAAQAAYGAACAAAAAAAAAAAAAEAADDAAAgAAAAAAAAAAAABAAAZgAAIAAAAAAAAAAAAAQAABgAACAAAAAAAAAAAAAEAAAAAAAgAAAAAAAAAAAABAAAAAAAIAAAAAAAAAAAAAQAAAAAACAAAAAAAAAAAAAEAAAAAAAgAAAAAAAAAAAABAAAAAAAIAAAAAAAAAAAAAQAAAAAACAAAAAAAAAAAAAEAAAAAAAgAAAAAAAAAAAABAAAAAAAIAAAAAAAAAAAAAf//////+AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
 WHEN 'smile' THEN 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAH/4AA//AAAAAAAAAAAAAAB/+AAP/wAAAAAAAAAAAAAAf/gAD/8AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'
 ELSE 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAHwB8AAAAAAAAAAAAAAAAAH/B/wAAAAAAAAAAAAAAAAH/9//AAAAAAAAAAAAAAAAD////4AAAAAAAAAAAAAAAA////+AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAH////8AAAAAAAAAAAAAAAB/////AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAH////8AAAAAAAAAAAAAAAB/////AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAH////8AAAAAAAAAAAAAAAB/////AAAAAAAAAAAAAAAAf////wAAAAAAAAAAAAAAAD////4AAAAAAAAAAAAAAAA////+AAAAAAAAAAAAAAAAP////gAAAAAAAAAAAAAAAB////wAAAAAAAAAAAAAAAAP///4AAAAAAAAAAAAAAAAD///+AAAAAAAAAAAAAAAAAf///AAAAAAAAAAAAAAAAAD///gAAAAAAAAAAAAAAAAAf//wAAAAAAAAAAAAAAAAAD//4AAAAAAAAAAAAAAAAAAf/8AAAAAAAAAAAAAAAAAAD/+AAAAAAAAAAAAAAAAAAAf/AAAAAAAAAAAAAAAAAAAB/AAAAAAAAAAAAAAAAAAAAPgAAAAAAAAAAAAAAAAAAAAgAAAAAAAAAAAAAAAAAAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA' END);
$$;
CREATE OR REPLACE FUNCTION public.nuno_device_poll_v2(p_device_id uuid,p_secret text,p_ack uuid DEFAULT NULL,p_accept boolean DEFAULT true)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE r public.nuno_robots%ROWTYPE;m public.nuno_messages%ROWTYPE;c public.nuno_couples%ROWTYPE;v jsonb:=NULL;
BEGIN
 IF p_device_id IS NULL OR p_secret IS NULL OR p_secret!~'^[a-f0-9]{64}$' THEN RAISE EXCEPTION 'INVALID_DEVICE' USING ERRCODE='28000'; END IF;
 SELECT * INTO r FROM public.nuno_robots WHERE id=p_device_id AND secret_hash=sha256(convert_to(p_secret,'UTF8')) FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_DEVICE' USING ERRCODE='28000'; END IF;
 IF r.last_poll>now()-interval '5 seconds' THEN RETURN jsonb_build_object('ok',false,'error','RATE_LIMITED'); END IF;
 c:=public._nuno_pair(r.owner_id);
 IF p_ack IS NOT NULL AND p_ack=r.offered_message_id THEN
  UPDATE public.nuno_messages SET robot_delivered_at=coalesce(robot_delivered_at,now()) WHERE id=p_ack AND recipient_id=r.owner_id;
 END IF;
 IF p_accept IS TRUE THEN
  SELECT * INTO m FROM public.nuno_messages q WHERE q.recipient_id=r.owner_id AND q.robot_delivered_at IS NULL
   AND public._nuno_friends(q.sender_id,q.recipient_id)
   AND (q.couple_id IS NULL OR (q.couple_id=c.id AND c.accepted))
   ORDER BY q.created_at,q.id LIMIT 1;
  IF FOUND THEN v:=jsonb_build_object('id',m.id,'frames',coalesce(m.oled_frames,public._nuno_symbol_frames(m.style))); END IF;
 END IF;
 UPDATE public.nuno_robots SET last_seen=now(),last_poll=now(),offered_message_id=CASE WHEN m.id IS NOT NULL THEN m.id WHEN p_ack=r.offered_message_id THEN NULL ELSE r.offered_message_id END WHERE id=r.id;
 RETURN jsonb_build_object('ok',true,'server_time',now(),'couple_paired',coalesce(c.accepted,false),'message',v);
END;$$;
CREATE OR REPLACE FUNCTION public.nuno_device_nudge(p_device_id uuid,p_secret text,p_client_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE r public.nuno_robots%ROWTYPE;c public.nuno_couples%ROWTYPE;peer uuid;mid uuid;prior public.nuno_messages%ROWTYPE;
BEGIN
 IF p_device_id IS NULL OR p_secret IS NULL OR p_secret!~'^[a-f0-9]{64}$' OR p_client_id IS NULL THEN RAISE EXCEPTION 'INVALID_DEVICE' USING ERRCODE='28000'; END IF;
 SELECT * INTO r FROM public.nuno_robots WHERE id=p_device_id AND secret_hash=sha256(convert_to(p_secret,'UTF8')) FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'INVALID_DEVICE' USING ERRCODE='28000'; END IF;
 c:=public._nuno_pair(r.owner_id);
 IF c.id IS NULL OR NOT c.accepted THEN RETURN jsonb_build_object('ok',false,'error','NOT_PAIRED'); END IF;
 peer:=CASE WHEN c.a=r.owner_id THEN c.b ELSE c.a END;
 SELECT * INTO prior FROM public.nuno_messages WHERE sender_id=r.owner_id AND client_id=p_client_id;
 IF FOUND THEN
  IF prior.couple_id IS DISTINCT FROM c.id OR prior.recipient_id<>peer OR prior.body<>'أنا معك 💙' OR prior.style<>'heart' THEN RETURN jsonb_build_object('ok',false,'error','ID_CONFLICT'); END IF;
  RETURN jsonb_build_object('ok',true,'id',prior.id,'duplicate',true,'couple_paired',true);
 END IF;
 IF NOT public._nuno_rate(r.owner_id,'send_message',30) THEN RETURN jsonb_build_object('ok',false,'error','RATE_LIMITED'); END IF;
 INSERT INTO public.nuno_messages(sender_id,recipient_id,body,style,client_id,oled_frames,couple_id)
 VALUES(r.owner_id,peer,'أنا معك 💙','heart',p_client_id,public._nuno_symbol_frames('heart'),c.id) RETURNING id INTO mid;
 RETURN jsonb_build_object('ok',true,'id',mid,'couple_paired',true);
END;$$;
-- Revoke explicit new functions; preserve all prior unrelated grants.
REVOKE ALL ON FUNCTION public._nuno_pair(uuid),public._nuno_valid_frames(jsonb),public._nuno_symbol_frames(text),
 public.nuno_couple_request(uuid),public.nuno_couple_respond(uuid,boolean),public.nuno_couple_remove(),public.nuno_dashboard_v2(),
 public.nuno_send_message_v2(uuid,text,text,uuid,jsonb,boolean),public.nuno_device_poll_v2(uuid,text,uuid,boolean),public.nuno_device_nudge(uuid,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_couple_request(uuid),public.nuno_couple_respond(uuid,boolean),public.nuno_couple_remove(),public.nuno_dashboard_v2(),public.nuno_send_message_v2(uuid,text,text,uuid,jsonb,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nuno_device_poll_v2(uuid,text,uuid,boolean),public.nuno_device_nudge(uuid,text,uuid) TO anon,authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
