// Peanut & Mochi: "send-photo" Edge Function.
// The app posts a photo here and this function passes it on to the other
// person's ntfy topic. ntfy.sh blocks uploads from web pages, but it accepts
// uploads from a server. Nothing is stored in Supabase; ntfy.sh keeps the
// photo for a few hours, just like before.
//
// Setup (once): Supabase dashboard > Edge Functions > Deploy a new function >
// Via Editor, name it send-photo, paste this file, Deploy. Then open the
// function's Details and turn JWT verification off (the app uses a
// publishable key, which that older check doesn't understand).

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info, x-room, x-recipient, x-message",
};
const MAX_BYTES = 10 * 1024 * 1024;

function reply(status: number, text: string) {
  return new Response(text, { status, headers: CORS });
}

async function topicFor(room: string, who: string) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode("pm|" + room));
  const h = [...new Uint8Array(buf)].slice(0, 8).map((b) => b.toString(16).padStart(2, "0")).join("");
  return "pm-" + h + "-" + who.toLowerCase();
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return reply(200, "ok");
  if (req.method !== "POST") return reply(405, "Use POST");

  const room = req.headers.get("x-room") || "";
  const to = req.headers.get("x-recipient") || "";
  let message = "";
  try { message = decodeURIComponent(req.headers.get("x-message") || ""); } catch { /* keep empty */ }
  const type = req.headers.get("content-type") || "";

  if (!room || room.length > 200) return reply(400, "Missing room");
  if (to !== "Peanut" && to !== "Mochi") return reply(400, "Unknown recipient");
  if (!type.startsWith("image/")) return reply(415, "Not an image");

  const body = await req.arrayBuffer();
  if (!body.byteLength) return reply(400, "Empty photo");
  if (body.byteLength > MAX_BYTES) return reply(413, "Photo too large");

  const ext = type.includes("png") ? "png" : type.includes("gif") ? "gif" : type.includes("webp") ? "webp" : "jpg";
  const params = new URLSearchParams({
    title: "Peanut & Mochi",
    message: (message || "You got a photo 📷").slice(0, 300),
    tags: "camera",
    priority: "4",
    filename: "photo." + ext,
  });
  const topic = await topicFor(room, to);
  const r = await fetch("https://ntfy.sh/" + topic + "?" + params.toString(), { method: "PUT", body });
  if (!r.ok) return reply(502, "ntfy said " + r.status);
  return reply(200, "sent");
});
