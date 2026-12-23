import { createClient } from "npm:@supabase/supabase-js@2";
import { encodeBase64 } from "jsr:@std/encoding/base64";

Deno.serve(async (req) => {
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { id } = await req.json();
  const { data: reel } = await db.from("reels").select("url,status").eq("id", id).single();
  if (reel?.status !== "pending") return Response.json({ done: false });

  const video = await (await fetch(reel.url)).arrayBuffer();
  const res = await fetch(
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash:generateContent",
    {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-goog-api-key": Deno.env.get("GEMINI_API_KEY")! },
      body: JSON.stringify({
        contents: [{ parts: [
          { inline_data: { mime_type: "video/mp4", data: encodeBase64(video) } },
          { text: "You are a strict content moderator. Check frames and audio. Answer with one word only. " +
            "REJECT for nudity, sexual content, anything sexualizing minors, graphic violence or gore, " +
            "self-harm, hate speech, harassment or drug promotion. Otherwise answer OK." },
        ] }],
      }),
    },
  );
  const out = await res.json();
  const answer = out.candidates?.[0]?.content?.parts?.map((p: { text?: string }) => p.text ?? "").join("").trim();
  // عند أي خطأ يبقى المقطع "قيد المراجعة" ولا يُنشر
  let status = "pending";
  if (answer === "OK") status = "ok";
  if (answer === "REJECT" || out.promptFeedback?.blockReason) status = "rejected";
  await db.from("reels").update({ status }).eq("id", id);
  return Response.json({ status });
});
