
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const cors = {
      "Access-Control-Allow-Origin": "*",
      "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type, X-Admin-Token"
    };

    const json = (data, status = 200) =>
      new Response(JSON.stringify(data), {
        status,
        headers: { ...cors, "Content-Type": "application/json" }
      });

    if (request.method === "OPTIONS") {
      return new Response(null, { headers: cors });
    }

    if (url.pathname === "/health") {
      return json({ status: "online", api: "MAKKA HUB" });
    }

    if (!env.DB) return json({ error: "Database binding DB missing" }, 500);

    if (url.pathname === "/check" && request.method === "GET") {
      const userId = url.searchParams.get("userId");
      if (!userId) return json({ error: "Missing userId" }, 400);

      const ban = await env.DB.prepare(
        "SELECT user_id, username, reason, banned_at FROM bans WHERE user_id = ?"
      ).bind(String(userId)).first();

      return json({ banned: !!ban, ban: ban || null });
    }

    if (!request.headers.get("X-Admin-Token") ||
        request.headers.get("X-Admin-Token") !== env.ADMIN_TOKEN) {
      return json({ error: "Unauthorized" }, 401);
    }

    if (url.pathname === "/admin/bans" && request.method === "GET") {
      const result = await env.DB.prepare(
        "SELECT user_id, username, reason, banned_at, banned_by FROM bans ORDER BY banned_at DESC"
      ).all();
      return json({ bans: result.results });
    }

    if (url.pathname === "/admin/ban" && request.method === "POST") {
      const body = await request.json();
      if (!body.userId || !body.username || !body.reason) {
        return json({ error: "Missing userId, username or reason" }, 400);
      }

      await env.DB.prepare(
        `INSERT OR REPLACE INTO bans
        (user_id, username, reason, banned_at, banned_by)
        VALUES (?, ?, ?, ?, ?)`
      ).bind(
        String(body.userId),
        String(body.username),
        String(body.reason),
        new Date().toISOString(),
        String(body.bannedBy || "ADMIN")
      ).run();

      return json({ success: true });
    }

    if (url.pathname === "/admin/unban" && request.method === "POST") {
      const body = await request.json();
      if (!body.userId) return json({ error: "Missing userId" }, 400);

      await env.DB.prepare(
        "DELETE FROM bans WHERE user_id = ?"
      ).bind(String(body.userId)).run();

      return json({ success: true });
    }

    return json({ error: "Not found" }, 404);
  }
};
