import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const enc = new TextEncoder();
function b64(bytes: Uint8Array) {
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}
function unb64(value: string) {
  const s = value.replaceAll("-", "+").replaceAll("_", "/");
  const raw = atob(s + "=".repeat((4 - s.length % 4) % 4));
  return Uint8Array.from(raw, c => c.charCodeAt(0));
}
async function pinHash(pin: string, salt = crypto.getRandomValues(new Uint8Array(16))) {
  const key = await crypto.subtle.importKey("raw", enc.encode(pin), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({ name: "PBKDF2", salt, iterations: 310000, hash: "SHA-256" }, key, 256);
  return `pbkdf2$310000$${b64(salt)}$${b64(new Uint8Array(bits))}`;
}
async function verifyPin(pin: string, stored: string) {
  try {
    const [kind, rounds, salt, expected] = stored.split("$");
    if (kind !== "pbkdf2" || Number(rounds) !== 310000) return false;
    const actual = await pinHash(pin, unb64(salt));
    const a = unb64(actual.split("$")[3]), b = unb64(expected);
    if (a.length !== b.length) return false;
    let diff = 0; for (let i=0;i<a.length;i++) diff |= a[i] ^ b[i];
    return diff === 0;
  } catch { return false; }
}
function normalizeUsername(value: unknown) {
  return String(value ?? "").trim().normalize("NFKC").toLowerCase();
}
function validInput(username: string, pin: string) {
  return /^[a-z0-9_]{3,18}$/.test(username) && /^\d{4}$/.test(pin);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Método no permitido." }, 405);
  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(url, serviceKey, { auth: { autoRefreshToken: false, persistSession: false } });

  try {
    const body = await req.json();
    const action = String(body.action || "");
    const username = normalizeUsername(body.username);
    const pin = String(body.pin || "");
    if (!validInput(username, pin)) return json({ error: "Usuario o clave con formato inválido." }, 400);

    if (action === "register") {
      const { data: existing } = await admin.from("account_credentials").select("user_id").eq("username_norm", username).maybeSingle();
      if (existing) return json({ error: "Ese usuario ya existe." }, 409);

      // La contraseña real de Supabase es aleatoria y no se muestra al jugador.
      const randomPassword = b64(crypto.getRandomValues(new Uint8Array(48))) + "aA9!";
      const email = `${username}@accounts.pokeforager.invalid`;
      const { data: created, error: createError } = await admin.auth.admin.createUser({
        email, password: randomPassword, email_confirm: true, user_metadata: { username },
      });
      if (createError || !created.user) return json({ error: createError?.message || "No se pudo crear la cuenta." }, 400);

      const hashed = await pinHash(pin);
      const { error: profileError } = await admin.from("player_profiles").insert({
        user_id: created.user.id, username: String(body.username).trim(), username_norm: username,
      });
      if (!profileError) {
        const { error: credentialError } = await admin.from("account_credentials").insert({ user_id: created.user.id, username_norm: username, pin_hash: hashed });
        if (credentialError) { await admin.from("player_profiles").delete().eq("user_id", created.user.id); await admin.auth.admin.deleteUser(created.user.id); return json({ error: "No se pudo crear la credencial segura." }, 500); }
      }
      if (profileError) {
        await admin.auth.admin.deleteUser(created.user.id);
        return json({ error: "No se pudo guardar el perfil: " + profileError.message }, 500);
      }
      const { data: link, error: linkError } = await admin.auth.admin.generateLink({ type: "magiclink", email });
      if (linkError || !link?.properties?.hashed_token) return json({ error: "Cuenta creada; iniciá sesión para continuar." }, 201);
      return json({ token_hash: link.properties.hashed_token, username });
    }

    if (action === "login") {
      const now = Date.now();
      const { data: limit } = await admin.from("account_login_limits").select("*").eq("username_norm", username).maybeSingle();
      if (limit?.blocked_until && new Date(limit.blocked_until).getTime() > now)
        return json({ error: "Demasiados intentos. Esperá unos minutos y probá de nuevo." }, 429);

      const { data: profile } = await admin.from("player_profiles").select("user_id,username").eq("username_norm", username).maybeSingle();
      const { data: credential } = profile
        ? await admin.from("account_credentials").select("pin_hash").eq("user_id", profile.user_id).maybeSingle()
        : { data: null };
      const ok = !!profile && !!credential && await verifyPin(pin, credential.pin_hash);
      if (!ok) {
        const sameWindow = limit && now - new Date(limit.window_started_at).getTime() < 10 * 60 * 1000;
        const attempts = sameWindow ? Number(limit.attempts) + 1 : 1;
        await admin.from("account_login_limits").upsert({
          username_norm: username,
          window_started_at: sameWindow ? limit.window_started_at : new Date(now).toISOString(),
          attempts,
          blocked_until: attempts >= 5 ? new Date(now + 15 * 60 * 1000).toISOString() : null,
        }, { onConflict: "username_norm" });
        return json({ error: "Usuario o clave incorrectos." }, 401);
      }
      await admin.from("account_login_limits").delete().eq("username_norm", username);
      const email = `${username}@accounts.pokeforager.invalid`;
      const { data: link, error: linkError } = await admin.auth.admin.generateLink({ type: "magiclink", email });
      if (linkError || !link?.properties?.hashed_token) return json({ error: "No se pudo iniciar sesión." }, 500);
      return json({ token_hash: link.properties.hashed_token, username: profile.username });
    }
    return json({ error: "Acción desconocida." }, 400);
  } catch (e) {
    console.error(e);
    return json({ error: "Error interno del servidor." }, 500);
  }
});
