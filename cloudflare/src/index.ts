export interface Env {
  GEMINI_API_KEY: string;
  AI_RATE_LIMIT: RateLimit;
}

interface RateLimit {
  limit(options: { key: string }): Promise<{ success: boolean }>;
}

const MODEL = "gemini-3.8-flash";
const MAX_REQUEST_BYTES = 96 * 1024;
const MAX_RESPONSE_BYTES = 512 * 1024;
const UPSTREAM_TIMEOUT_MS = 50_000;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
    },
  });
}

function error(status: number, message: string): Response {
  return json({ error: { message, status } }, status);
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);

    if (request.method === "GET" && url.pathname === "/health") {
      return json({ ok: true, service: "simorgh-ai-proxy" });
    }

    if (request.method !== "POST") {
      return error(405, "Method not allowed.");
    }

    if (url.pathname !== `/v1beta/models/${MODEL}:generateContent`) {
      return error(404, "Endpoint not found.");
    }

    if (!env.GEMINI_API_KEY || !env.AI_RATE_LIMIT) {
      return error(503, "AI service is not configured.");
    }

    const contentType = request.headers.get("content-type") ?? "";
    if (!contentType.toLowerCase().startsWith("application/json")) {
      return error(415, "JSON content is required.");
    }

    const declaredLength = Number(request.headers.get("content-length") ?? "0");
    if (declaredLength > MAX_REQUEST_BYTES) {
      return error(413, "Request is too large.");
    }

    // Rate limiting is deliberately keyed by the network source. The mobile
    // app contains no shared bearer token or provider credential.
    const ip = request.headers.get("cf-connecting-ip") ?? "unknown";
    const rate = await env.AI_RATE_LIMIT.limit({ key: ip });
    if (!rate.success) {
      return error(429, "Too many requests. Please try again later.");
    }

    let payload: Record<string, unknown>;
    try {
      const raw = await request.text();
      if (new TextEncoder().encode(raw).byteLength > MAX_REQUEST_BYTES) {
        return error(413, "Request is too large.");
      }
      const parsed: unknown = JSON.parse(raw);
      if (
        parsed === null ||
        typeof parsed !== "object" ||
        Array.isArray(parsed)
      ) {
        return error(400, "Invalid request.");
      }
      payload = parsed as Record<string, unknown>;
    } catch {
      return error(400, "Invalid JSON request.");
    }

    if (!Array.isArray(payload.contents) || payload.contents.length === 0) {
      return error(400, "A non-empty contents array is required.");
    }

    // Keep cost and abuse exposure bounded even if a modified client sends
    // a larger generation limit.
    const suppliedConfig =
      payload.generationConfig !== null &&
      typeof payload.generationConfig === "object" &&
      !Array.isArray(payload.generationConfig)
        ? (payload.generationConfig as Record<string, unknown>)
        : {};
    const requestedTokens = Number(suppliedConfig.maxOutputTokens ?? 800);
    const maxOutputTokens = Number.isFinite(requestedTokens)
      ? Math.max(1, Math.min(Math.floor(requestedTokens), 1024))
      : 800;
    payload.generationConfig = {
      ...suppliedConfig,
      maxOutputTokens,
    };

    let upstream: Response;
    try {
      upstream = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent`,
        {
          method: "POST",
          headers: {
            "content-type": "application/json",
            "x-goog-api-key": env.GEMINI_API_KEY,
          },
          body: JSON.stringify(payload),
          signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
        },
      );
    } catch {
      return error(502, "The AI provider could not be reached.");
    }

    if (!upstream.ok) {
      if (upstream.status === 429) {
        return error(429, "The AI service is temporarily rate limited.");
      }
      if (upstream.status >= 500) {
        return error(502, "The AI provider is temporarily unavailable.");
      }
      if (upstream.status === 401 || upstream.status === 403) {
        return error(503, "The AI service configuration needs attention.");
      }
      return error(400, "The AI provider rejected this request.");
    }

    const responseBody = await upstream.arrayBuffer();
    if (responseBody.byteLength > MAX_RESPONSE_BYTES) {
      return error(502, "The AI provider response was too large.");
    }

    return new Response(responseBody, {
      status: 200,
      headers: {
        "content-type": "application/json; charset=utf-8",
        "cache-control": "no-store",
        "x-content-type-options": "nosniff",
      },
    });
  },
} satisfies ExportedHandler<Env>;
