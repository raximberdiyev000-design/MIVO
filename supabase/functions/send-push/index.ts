// Yangi xabar (messages INSERT) bo'lganda FCM orqali push yuboradi.
//
// Sozlash:
//   1) supabase secrets set FCM_SERVICE_ACCOUNT='<Firebase service account JSON>'
//      supabase secrets set PUSH_WEBHOOK_SECRET='<uzun tasodifiy qator>'
//   2) supabase functions deploy send-push --no-verify-jwt
//   3) Dashboard > Database > Webhooks: messages jadvali, INSERT hodisasi,
//      shu funksiya URL'iga, "x-webhook-secret: <PUSH_WEBHOOK_SECRET>" sarlavhasi bilan.
//
// Service-role kaliti faqat shu serverda ishlatiladi, ilovada emas.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "https://esm.sh/jose@5";

const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), {
    status,
    headers: { "Content-Type": "application/json" },
  });

async function fcmAccessToken(sa: { client_email: string; private_key: string }) {
  const key = await importPKCS8(sa.private_key, "RS256");
  const jwt = await new SignJWT({ scope: "https://www.googleapis.com/auth/firebase.messaging" })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(sa.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt()
    .setExpirationTime("55m")
    .sign(key);
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!res.ok) throw new Error("oauth failed: " + (await res.text()));
  return (await res.json()).access_token as string;
}

const kindLabel: Record<string, string> = {
  image: "Photo",
  video: "Video",
  file: "File",
  voice: "Voice message",
};

Deno.serve(async (req) => {
  // Faqat Database Webhook chaqira oladi.
  const secret = Deno.env.get("PUSH_WEBHOOK_SECRET");
  if (!secret || req.headers.get("x-webhook-secret") !== secret) {
    return json({ error: "forbidden" }, 403);
  }

  const payload = await req.json();
  if (payload.type !== "INSERT" || payload.table !== "messages") return json({ skipped: true });
  const msg = payload.record;
  if (msg.kind === "system") return json({ skipped: true });

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  const { data: sender } = await admin.from("profiles")
    .select("display_name, username").eq("id", msg.sender_id).maybeSingle();
  const { data: conv } = await admin.from("conversations")
    .select("type, title").eq("id", msg.conversation_id).maybeSingle();
  const senderName = sender?.display_name || (sender?.username ? "@" + sender.username : "New message");

  // Qabul qiluvchilar: a'zolar, jo'natuvchidan tashqari, ovozi o'chirilmagan.
  const { data: members } = await admin.from("conversation_members")
    .select("user_id").eq("conversation_id", msg.conversation_id)
    .eq("is_muted", false).neq("user_id", msg.sender_id);
  const ids = (members ?? []).map((m) => m.user_id as string);
  if (ids.length === 0) return json({ sent: 0 });

  const { data: settings } = await admin.from("user_settings")
    .select("user_id, notifications_enabled, push_preview").in("user_id", ids);
  const cfg = new Map((settings ?? []).map((s) => [s.user_id as string, s]));

  // Bloklangan juftliklarga yubormaymiz.
  const { data: blocks } = await admin.from("blocked_users")
    .select("blocker_id, blocked_id")
    .or(`and(blocker_id.eq.${msg.sender_id},blocked_id.in.(${ids.join(",")})),and(blocked_id.eq.${msg.sender_id},blocker_id.in.(${ids.join(",")}))`);
  const blocked = new Set<string>();
  for (const b of blocks ?? []) {
    blocked.add(b.blocker_id === msg.sender_id ? b.blocked_id : b.blocker_id);
  }

  const targets = ids.filter((id) => !blocked.has(id) && (cfg.get(id)?.notifications_enabled ?? true));
  if (targets.length === 0) return json({ sent: 0 });

  const { data: tokens } = await admin.from("device_tokens")
    .select("token, user_id").in("user_id", targets);
  if (!tokens || tokens.length === 0) return json({ sent: 0 });

  const sa = JSON.parse(Deno.env.get("FCM_SERVICE_ACCOUNT")!);
  const accessToken = await fcmAccessToken(sa);
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

  let sent = 0;
  const dead: string[] = [];
  await Promise.all(tokens.map(async (t) => {
    const preview = cfg.get(t.user_id)?.push_preview ?? true;
    const text = !preview
      ? "New message"
      : (msg.deleted_at ? "Message deleted" : (msg.body || kindLabel[msg.kind] || "New message"));
    const title = conv?.type === "group" ? `${conv.title ?? "Group"}` : senderName;
    const body = conv?.type === "group" && preview ? `${senderName}: ${text}` : text;

    const res = await fetch(url, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: t.token,
          notification: { title, body },
          data: { conversation_id: String(msg.conversation_id) },
          android: { priority: "HIGH", notification: { channel_id: "messages" } },
        },
      }),
    });
    if (res.ok) sent++;
    else if (res.status === 404) dead.push(t.token); // UNREGISTERED
  }));

  if (dead.length) await admin.from("device_tokens").delete().in("token", dead);
  return json({ sent });
});
