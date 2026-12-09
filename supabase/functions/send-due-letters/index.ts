// Chạy hàng ngày (qua pg_cron) để gửi email thư ký ức đến đúng ngày mở hộp.
// Biến môi trường SUPABASE_URL và SUPABASE_SERVICE_ROLE_KEY được Supabase tự cấp sẵn.
// Cần khai báo thêm 3 secret: EMAILJS_SERVICE_ID, EMAILJS_TEMPLATE_ID, EMAILJS_PRIVATE_KEY, PUBLIC_SITE_URL

import { createClient } from "jsr:@supabase/supabase-js@2";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const EMAILJS_SERVICE_ID = Deno.env.get("EMAILJS_SERVICE_ID")!;
const EMAILJS_TEMPLATE_ID = Deno.env.get("EMAILJS_TEMPLATE_ID")!;
const EMAILJS_PRIVATE_KEY = Deno.env.get("EMAILJS_PRIVATE_KEY")!;
const EMAILJS_PUBLIC_KEY = Deno.env.get("EMAILJS_PUBLIC_KEY")!;
const PUBLIC_SITE_URL = Deno.env.get("PUBLIC_SITE_URL") ?? "";

const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY);

async function sendEmail(toEmail: string, subject: string, message: string) {
  const res = await fetch("https://api.emailjs.com/api/v1.0/email/send", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      service_id: EMAILJS_SERVICE_ID,
      template_id: EMAILJS_TEMPLATE_ID,
      user_id: EMAILJS_PUBLIC_KEY,
      accessToken: EMAILJS_PRIVATE_KEY,
      template_params: { to_email: toEmail, subject, message },
    }),
  });
  if (!res.ok) {
    throw new Error(`EmailJS lỗi ${res.status}: ${await res.text()}`);
  }
}

Deno.serve(async () => {
  const today = new Date().toISOString().slice(0, 10);

  const { data: rows, error } = await supabase
    .from("memory_capsules")
    .select(
      "id, sender_name, sender_email, recipient_name, recipient_email, is_self_recipient, unlock_date, share_token, message, payment_status, email_sent_at",
    )
    .lte("unlock_date", today)
    .neq("payment_status", "awaiting_transfer")
    .is("email_sent_at", null);

  if (error) {
    return new Response(JSON.stringify({ error: error.message }), { status: 500 });
  }

  const results: { id: string; ok: boolean; error?: string }[] = [];

  for (const r of rows ?? []) {
    const toEmail = r.is_self_recipient ? r.sender_email : r.recipient_email;
    const toName = r.is_self_recipient ? r.sender_name : (r.recipient_name || r.sender_name);
    if (!toEmail) {
      results.push({ id: r.id, ok: false, error: "no recipient email" });
      continue;
    }
    const link = r.share_token ? `${PUBLIC_SITE_URL}#thu=${r.share_token}` : PUBLIC_SITE_URL;
    const subject = `Hộp ký ức của bạn đã đến ngày mở, ${toName}!`;
    const body =
      `Xin chào ${toName},\n\n` +
      `${r.sender_name} đã gửi cho bạn một hộp ký ức, và hôm nay là ngày để mở nó.\n\n` +
      `Mở thư tại đây: ${link}\n\n` +
      (r.message ? `Trích đoạn lời nhắn: "${r.message.slice(0, 200)}"\n\n` : "") +
      `— U-Capsule`;

    try {
      await sendEmail(toEmail, subject, body);
      await supabase.from("memory_capsules").update({ email_sent_at: new Date().toISOString() }).eq("id", r.id);
      results.push({ id: r.id, ok: true });
    } catch (e) {
      results.push({ id: r.id, ok: false, error: String(e) });
    }
  }

  return new Response(JSON.stringify({ checked: rows?.length ?? 0, results }), {
    headers: { "Content-Type": "application/json" },
  });
});
