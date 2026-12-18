-- Optional integration tests for a TEST Supabase project, after supabase.sql.
-- Execute as postgres (SQL Editor). All test users/data are rolled back.
-- These tests have NOT been executed against a Supabase project in this delivery.
BEGIN;
DO $$
DECLARE
 a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
 code_b text; request_id uuid; message_id uuid; duplicate_id uuid;
 device_id uuid; secret text := repeat('a', 64); result jsonb;
 client_id uuid := gen_random_uuid(); blocked_message uuid;
BEGIN
 IF has_table_privilege('authenticated','public.nuno_messages','SELECT') THEN RAISE EXCEPTION 'Direct table privilege leaked'; END IF;
 IF has_function_privilege('anon','public.nuno_dashboard()','EXECUTE') THEN RAISE EXCEPTION 'Anon dashboard leaked'; END IF;
 IF has_function_privilege('authenticated','public._nuno_user()','EXECUTE') THEN RAISE EXCEPTION 'Private helper exposed'; END IF;
 IF NOT has_function_privilege('anon','public.nuno_device_poll(uuid,text,uuid,boolean)','EXECUTE') THEN RAISE EXCEPTION 'Device RPC missing'; END IF;
 IF EXISTS (SELECT 1 FROM pg_class WHERE relname LIKE 'nuno\_%' ESCAPE '\' AND relkind='r' AND NOT relrowsecurity) THEN RAISE EXCEPTION 'RLS missing'; END IF;
 INSERT INTO auth.users(id, email, raw_user_meta_data) VALUES
  (a, a::text || '@example.invalid', '{"display_name":"Test A"}'),
  (b, b::text || '@example.invalid', '{"display_name":"Test B"}'),
  (c, c::text || '@example.invalid', '{"display_name":"Test C"}');
 SELECT friend_code INTO code_b FROM public.nuno_profiles WHERE id=b;
 PERFORM set_config('request.jwt.claim.sub', a::text, true);
 PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',a,'role','authenticated')::text, true);
 result := public.nuno_send_message(b,'hello','heart',client_id);
 IF result->>'error' <> 'NOT_FRIENDS' THEN RAISE EXCEPTION 'Unapproved sender allowed'; END IF;
 result := public.nuno_request_friend(code_b); request_id := (result->>'id')::uuid;
 result := public.nuno_respond_friend(request_id,true);
 IF result->>'error' <> 'NOT_ALLOWED' THEN RAISE EXCEPTION 'Requester could approve own invitation'; END IF;
 PERFORM set_config('request.jwt.claim.sub', b::text, true);
 PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',b,'role','authenticated')::text, true);
 result := public.nuno_respond_friend(request_id,true);
 IF result->>'ok' <> 'true' THEN RAISE EXCEPTION 'Recipient cannot accept'; END IF;
 result := public.nuno_register_robot('Test robot', secret); device_id := (result->>'device_id')::uuid;
 IF (public.nuno_dashboard()::text LIKE '%secret_hash%') THEN RAISE EXCEPTION 'Robot secret leaked'; END IF;
 PERFORM set_config('request.jwt.claim.sub', a::text, true);
 PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',a,'role','authenticated')::text, true);
 result := public.nuno_send_message(b,'hello','heart',client_id); message_id := (result->>'id')::uuid;
 result := public.nuno_send_message(b,'hello','heart',client_id); duplicate_id := (result->>'id')::uuid;
 IF message_id IS NULL OR message_id <> duplicate_id THEN RAISE EXCEPTION 'Idempotency failed'; END IF;
 result := public.nuno_send_message(b,'different','heart',client_id);
 IF result->>'error' <> 'INVALID_INPUT' THEN RAISE EXCEPTION 'Reused ID with different payload allowed'; END IF;
 result := public.nuno_mark_read(message_id);
 IF result->>'error' <> 'NOT_ALLOWED' THEN RAISE EXCEPTION 'Sender may not mark recipient read'; END IF;
 PERFORM set_config('request.jwt.claim.sub', c::text, true);
 PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',c,'role','authenticated')::text, true);
 IF jsonb_array_length(public.nuno_dashboard()->'messages') <> 0 THEN RAISE EXCEPTION 'Third-party inbox leak'; END IF;
 BEGIN
  PERFORM public.nuno_device_poll(device_id,repeat('b',64),NULL,true);
  RAISE EXCEPTION 'Invalid device secret accepted';
 EXCEPTION WHEN SQLSTATE '28000' THEN NULL;
 END;
 result := public.nuno_device_poll(device_id,secret,NULL,true);
 IF result#>>'{message,id}' <> message_id::text THEN RAISE EXCEPTION 'Wrong queued icon'; END IF;
 IF (result->'message') ? 'body' OR (result->'message') ? 'sender_id' THEN RAISE EXCEPTION 'Device payload leaks text or identity'; END IF;
 UPDATE public.nuno_robots SET last_poll=NULL WHERE id=device_id;
 PERFORM public.nuno_device_poll(device_id,secret,gen_random_uuid(),false);
 IF EXISTS(SELECT 1 FROM public.nuno_messages WHERE id=message_id AND robot_delivered_at IS NOT NULL) THEN RAISE EXCEPTION 'Unissued ACK accepted'; END IF;
 UPDATE public.nuno_robots SET last_poll=NULL WHERE id=device_id;
 PERFORM public.nuno_device_poll(device_id,secret,message_id,false);
 IF NOT EXISTS(SELECT 1 FROM public.nuno_messages WHERE id=message_id AND robot_delivered_at IS NOT NULL) THEN RAISE EXCEPTION 'Valid ACK missing'; END IF;
 PERFORM set_config('request.jwt.claim.sub', b::text, true);
 PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',b,'role','authenticated')::text, true);
 result := public.nuno_mark_read(message_id);
 IF result->>'ok' <> 'true' THEN RAISE EXCEPTION 'Recipient read failed'; END IF;
 PERFORM public.nuno_block_friend(a);
 PERFORM set_config('request.jwt.claim.sub', a::text, true);
 PERFORM set_config('request.jwt.claims', jsonb_build_object('sub',a,'role','authenticated')::text, true);
 result := public.nuno_send_message(b,'blocked','heart',gen_random_uuid());
 IF result->>'error' <> 'NOT_FRIENDS' THEN RAISE EXCEPTION 'Blocked sender allowed'; END IF;
 RAISE NOTICE 'PASS: grants/RLS, friendship approval, message isolation, idempotency, device secret, icon-only payload, ACK ownership, read ownership and blocking.';
END $$;
ROLLBACK;
