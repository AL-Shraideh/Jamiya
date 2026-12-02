// Supabase Edge Function: create-customer
// ينشئ حساب زبون. لا يعمل إلا إذا كان المستدعي هو المالك (role = 'owner').
import { createClient } from 'npm:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });

  try {
    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? Deno.env.get('SB_SECRET')!,
    );

    // 1) من المستدعي؟
    const token = (req.headers.get('Authorization') ?? '').replace('Bearer ', '');
    const { data: caller, error: callerErr } = await admin.auth.getUser(token);
    if (callerErr || !caller?.user) return json({ error: 'غير مسجّل الدخول' }, 401);

    // 2) هل هو المالك؟
    const { data: profile } = await admin
      .from('profiles').select('role').eq('id', caller.user.id).single();
    if (profile?.role !== 'owner') return json({ error: 'هذه العملية للمالك فقط' }, 403);

    const body = await req.json();

    // 3-أ) حذف حساب زبون (يحذف معه ملفه وأغراضه وأقساطه ودفعاته بالتتابع)
    if (body.action === 'delete') {
      const id = String(body.id ?? '');
      if (!id || id === caller.user.id) return json({ error: 'معرّف غير صالح' }, 400);
      const { data: target } = await admin.from('profiles').select('role').eq('id', id).single();
      if (!target || target.role !== 'customer') return json({ error: 'ليس حساب زبون' }, 400);
      const { error: delErr } = await admin.auth.admin.deleteUser(id);
      if (delErr) return json({ error: delErr.message }, 400);
      return json({ ok: true });
    }

    // 3-ب) إنشاء الحساب
    const { email, password, name, phone } = body;
    if (!email || !password || String(password).length < 6) {
      return json({ error: 'البيانات ناقصة أو كلمة المرور أقل من 6 أحرف' }, 400);
    }
    const { data: created, error } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      user_metadata: { name, phone },
    });
    if (error) return json({ error: error.message }, 400);

    return json({ ok: true, id: created.user.id });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
