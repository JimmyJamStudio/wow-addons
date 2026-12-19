// EZGG data collection Worker.
//
//   GET  /v1/ping                     -> { name, role }        (checks an upload code)
//   POST /v1/upload?kind=&source=     -> { stored | duplicate }
//
// Every request carries "Authorization: Bearer <upload code>". The body of an
// upload is the gzip-compressed file; X-EZGG-Sha256 and X-EZGG-Bytes describe
// the uncompressed content so repeats are skipped without unpacking anything.

const TESTER_KINDS = new Set(["world", "market", "account", "gear", "combatlog"]);
const OWNER_KINDS = new Set([...TESTER_KINDS, "full-account", "full-char"]);

const MAX_BODY = 95 * 1024 * 1024; // Workers accept 100 MB request bodies
const MAX_UPLOADS_PER_DAY = 300;

function json(status, body) {
    return new Response(JSON.stringify(body), {
        status,
        headers: { "content-type": "application/json" },
    });
}

async function sha256Hex(text) {
    const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
    return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function findTester(request, env) {
    const auth = request.headers.get("authorization") || "";
    const code = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";
    if (code.length < 16) return null;
    const hash = await sha256Hex(code);
    return env.DB.prepare("SELECT id, name, role FROM testers WHERE code_hash = ? AND active = 1")
        .bind(hash)
        .first();
}

function cleanLabel(value, max) {
    return String(value || "").replace(/[^A-Za-z0-9._-]/g, "_").slice(0, max);
}

async function handleUpload(request, env, tester, url) {
    const kind = url.searchParams.get("kind") || "";
    const allowed = tester.role === "owner" ? OWNER_KINDS : TESTER_KINDS;
    if (!allowed.has(kind)) return json(403, { error: `kind '${kind}' is not allowed` });

    const source = cleanLabel(url.searchParams.get("source"), 120);
    const sha = (request.headers.get("x-ezgg-sha256") || "").toLowerCase();
    if (!/^[0-9a-f]{64}$/.test(sha)) return json(400, { error: "missing X-EZGG-Sha256" });
    const bytes = Number(request.headers.get("x-ezgg-bytes") || 0) || 0;

    const length = Number(request.headers.get("content-length") || 0);
    if (!length) return json(411, { error: "Content-Length required" });
    if (length > MAX_BODY) return json(413, { error: "file too large" });

    const seen = await env.DB.prepare(
        "SELECT id FROM uploads WHERE tester_id = ? AND kind = ? AND source = ? AND sha256 = ?"
    ).bind(tester.id, kind, source, sha).first();
    if (seen) {
        await request.body?.cancel();
        return json(200, { duplicate: true, id: seen.id });
    }

    const today = await env.DB.prepare(
        "SELECT COUNT(*) AS n FROM uploads WHERE tester_id = ? AND received_at >= datetime('now', '-1 day')"
    ).bind(tester.id).first();
    if (today && today.n >= MAX_UPLOADS_PER_DAY) return json(429, { error: "daily upload limit reached" });

    const stamp = new Date().toISOString().replace(/[:.]/g, "-");
    const key = `${cleanLabel(tester.name, 40)}/${kind}/${stamp.slice(0, 10)}/${stamp}-${sha.slice(0, 12)}.gz`;
    await env.FILES.put(key, request.body, {
        httpMetadata: { contentType: "application/gzip" },
        customMetadata: { kind, source, sha256: sha },
    });

    const addonVersion = cleanLabel(request.headers.get("x-ezgg-addon"), 32) || null;
    const gameBuild = cleanLabel(request.headers.get("x-ezgg-build"), 32) || null;
    const row = await env.DB.prepare(
        `INSERT INTO uploads (tester_id, kind, source, sha256, bytes, gz_bytes, r2_key, addon_version, game_build)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`
    ).bind(tester.id, kind, source, sha, bytes, length, key, addonVersion, gameBuild).first();

    return json(201, { stored: true, id: row.id });
}

export default {
    async fetch(request, env) {
        const url = new URL(request.url);
        try {
            const tester = await findTester(request, env);
            if (!tester) return json(401, { error: "unknown or disabled upload code" });

            if (request.method === "GET" && url.pathname === "/v1/ping") {
                return json(200, { name: tester.name, role: tester.role });
            }
            if (request.method === "POST" && url.pathname === "/v1/upload") {
                return await handleUpload(request, env, tester, url);
            }
            return json(404, { error: "not found" });
        } catch (err) {
            console.error(err);
            return json(500, { error: "server error" });
        }
    },
};
