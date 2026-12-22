import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4'
const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, apikey, content-type' }
const reply = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } })

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!,
    { global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } } })
  const { error } = await db.rpc('use_agent')
  if (error) return reply({ error: error.message }, 403)
  const { contents } = await req.json()
  if (!Array.isArray(contents) || JSON.stringify(contents).length > 20000) return reply({ error: 'Bad request' }, 400)
  const r = await fetch('https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', 'x-goog-api-key': Deno.env.get('GEMINI_API_KEY')! },
    body: JSON.stringify({ contents, systemInstruction: { parts: [{ text: 'তুমি SHAKIBUL AI। তোমাকে তৈরি করেছেন শাকিবুল। বাংলায় সংক্ষেপে উত্তর দাও। তুমি এখনো ফোন নিয়ন্ত্রণ করতে পারো না।' }] } }),
  })
  const d = await r.json()
  if (!r.ok) return reply({ error: d.error?.message }, 502)
  return reply({ text: d.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? '').join('') ?? '' })
})
