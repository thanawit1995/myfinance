// Supabase Edge Function: slip-scanner-proxy
// Secure server-side proxy for MyFinance (Android, Windows, Web PWA) to parse
// Thai bank transfer slips via Gemini API without exposing GEMINI_API_KEY in client builds.
//
// Deploy on Supabase Dashboard -> Edge Functions -> slip-scanner-proxy -> Code
// Add Secret: Edge Functions -> Secrets -> GEMINI_API_KEY = <your Gemini API key>
// Recommended setting: Details -> Verify JWT with legacy secret = OFF
// (This function validates the Supabase Auth JWT directly via /auth/v1/user.)

const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const INTERACTIONS_ENDPOINT = 'https://generativelanguage.googleapis.com/v1beta/interactions';
const DEFAULT_MODEL = 'gemini-3.5-flash-lite';
const FALLBACK_MODELS = ['gemini-3.1-flash-lite', 'gemini-3.6-flash'];
const PER_ATTEMPT_TIMEOUT_MS = 12_000;
const MAX_BASE64_LENGTH = 14_000_000;
const ALLOWED_MIME_TYPES = new Set([
  'image/jpeg',
  'image/jpg',
  'image/png',
  'image/webp',
  'image/heic',
  'image/heif',
]);

interface CategoryInput {
  id?: unknown;
  name_th?: unknown;
  name_en?: unknown;
  type?: unknown;
}

function jsonResponse(payload: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

function sanitizeText(value: unknown, maxLen = 80): string {
  if (typeof value !== 'string') return '';
  return value.replace(/[\r\n[\]]/g, ' ').trim().slice(0, maxLen);
}

function normalizeMimeType(raw: unknown): string {
  if (typeof raw !== 'string') return 'image/jpeg';
  const clean = raw.trim().toLowerCase();
  if (!ALLOWED_MIME_TYPES.has(clean)) return 'image/jpeg';
  return clean === 'image/jpg' ? 'image/jpeg' : clean;
}

function stripCodeFences(raw: string): string {
  let s = raw.trim();
  if (s.startsWith('```')) {
    s = s.replace(/^```[a-zA-Z]*\s*/, '');
    s = s.replace(/\s*```$/, '');
  }
  return s.trim();
}

function extractOutputText(decoded: Record<string, unknown>): string | null {
  // 1. Modern Interactions API (Api-Revision: 2026-05-20) returns `steps`.
  const steps = decoded.steps;
  if (Array.isArray(steps) && steps.length > 0) {
    for (let i = steps.length - 1; i >= 0; i--) {
      const step = steps[i] as Record<string, unknown> | null;
      if (!step || step.type === 'user_input') continue;

      const content = step.content;
      if (Array.isArray(content)) {
        for (let j = content.length - 1; j >= 0; j--) {
          const part = content[j] as Record<string, unknown> | null;
          if (!part || part.type === 'thought') continue;
          if (typeof part.text === 'string' && part.text.trim().length > 0) {
            return stripCodeFences(part.text);
          }
        }
      }

      if (step.type !== 'thought' && typeof step.text === 'string' && step.text.trim().length > 0) {
        return stripCodeFences(step.text);
      }
    }
  }

  // 2. SDK sugar / direct property.
  const direct = decoded.output_text;
  if (typeof direct === 'string' && direct.trim().length > 0) {
    return stripCodeFences(direct);
  }

  // 3. Legacy Interactions `outputs` array.
  const outputs = decoded.outputs;
  if (Array.isArray(outputs) && outputs.length > 0) {
    for (let i = outputs.length - 1; i >= 0; i--) {
      const item = outputs[i] as Record<string, unknown> | null;
      if (!item || item.type === 'thought') continue;
      if (typeof item.text === 'string' && item.text.trim().length > 0) {
        return stripCodeFences(item.text);
      }
    }
  }

  // 4. Classic generateContent `candidates` fallback.
  const candidates = decoded.candidates;
  if (Array.isArray(candidates) && candidates.length > 0) {
    const first = candidates[0] as Record<string, unknown> | null;
    const content = first?.content as Record<string, unknown> | null;
    const parts = content?.parts;
    if (Array.isArray(parts) && parts.length > 0) {
      for (let j = parts.length - 1; j >= 0; j--) {
        const part = parts[j] as Record<string, unknown> | null;
        if (part && part.thought !== true && typeof part.text === 'string' && part.text.trim().length > 0) {
          return stripCodeFences(part.text);
        }
      }
    }
  }

  return null;
}

function buildSlipPrompt(rawCategories: unknown): string {
  const activeCats: string[] = [];
  if (Array.isArray(rawCategories)) {
    for (const item of rawCategories.slice(0, 150)) {
      const cat = (item ?? {}) as CategoryInput;
      const id = sanitizeText(cat.id, 64);
      const nameTh = sanitizeText(cat.name_th, 60);
      const nameEn = sanitizeText(cat.name_en, 60);
      const type = sanitizeText(cat.type, 24);
      if (id) {
        activeCats.push(`${id}:${nameTh}(${nameEn})[${type}]`);
      }
    }
  }

  return `You are a precise Thai bank transfer slip parser (K PLUS, SCB EASY, Krungthai NEXT, Bualuang, KMA/Kept, ttb touch, MyMo, TrueMoney, PromptPay).
Read the attached image and extract exact details into JSON:
- is_bank_slip: true if this is a Thai bank/wallet transfer or payment slip, false otherwise.
- amount_thb: numeric transfer amount in THB (e.g., 450.50). Never include currency symbols.
- fee_thb: numeric fee in THB (0 if free/0.00).
- date_ce: date in Christian Era YYYY-MM-DD (if slip shows Thai Buddhist Era like 2569 or 69, convert to CE like 2026).
- time_24h: 24-hour time HH:mm.
- sender_bank: sender/source bank name or short code (e.g., KBANK, SCB, KTB, BBL, BAY, ttb, GSB, TrueMoney).
- recipient_name: recipient merchant, PromptPay name, or receiver name in Thai/English.
- memo: user note / description written on the slip if any, otherwise empty string.
- trans_ref: transaction reference number printed on the slip if visible, otherwise empty string.
- transaction_type: "expense" (default for payment/transfer out), "income" (if clearly money received), or "transfer" (if transferring to own savings).
- suggested_category_id: pick the single best matching category ID from this list: [${activeCats.join(', ')}], or empty string if unsure.
- confidence: number between 0 and 1.`;
}

function slipResponseFormat(): Record<string, unknown> {
  return {
    type: 'text',
    mime_type: 'application/json',
    schema: {
      type: 'object',
      properties: {
        is_bank_slip: { type: 'boolean' },
        amount_thb: { type: 'number' },
        fee_thb: { type: 'number' },
        date_ce: { type: 'string' },
        time_24h: { type: 'string' },
        sender_bank: { type: 'string' },
        recipient_name: { type: 'string' },
        memo: { type: 'string' },
        trans_ref: { type: 'string' },
        transaction_type: { type: 'string' },
        suggested_category_id: { type: 'string' },
        confidence: { type: 'number' },
      },
      required: ['is_bank_slip', 'amount_thb'],
    },
  };
}

function extractSafeErrorMessage(rawText: string, apiKey: string): string {
  let msg = rawText;
  try {
    const parsed = JSON.parse(rawText);
    const errObj = Array.isArray(parsed) ? parsed[0]?.error : (parsed?.error ?? parsed);
    if (errObj && typeof errObj.message === 'string') {
      msg = errObj.message;
    }
  } catch {
    // keep raw text snippet
  }
  const clean = apiKey ? msg.split(apiKey).join('[redacted]') : msg;
  return clean.replace(/\s+/g, ' ').trim().slice(0, 200);
}

async function verifyCallerSession(req: Request): Promise<boolean> {
  const allowAnon = (Deno.env.get('ALLOW_ANON_SCAN')?.trim().toLowerCase() ?? '') === 'true';
  if (allowAnon) return true;

  const authHeader = req.headers.get('authorization') ?? '';
  const match = authHeader.match(/^Bearer\s+(.+)$/i);
  const accessToken = match?.[1]?.trim() ?? '';
  if (!accessToken) return false;

  const supabaseUrl = (Deno.env.get('SUPABASE_URL')?.trim() ?? '').replace(/\/+$/, '');
  const apiKey = Deno.env.get('SUPABASE_ANON_KEY')?.trim() || req.headers.get('apikey')?.trim() || '';
  if (!supabaseUrl || !apiKey) return false;

  try {
    const resp = await fetch(`${supabaseUrl}/auth/v1/user`, {
      method: 'GET',
      headers: {
        apikey: apiKey,
        Authorization: `Bearer ${accessToken}`,
      },
    });
    if (!resp.ok) return false;
    const userJson = (await resp.json()) as Record<string, unknown>;
    return typeof userJson?.id === 'string' && userJson.id.trim().length > 0;
  } catch {
    return false;
  }
}

function defaultThinkingLevelForModel(model: string): 'minimal' | 'low' {
  const m = model.toLowerCase();
  if (m.startsWith('gemini-4') || m.includes('3.8-flash')) {
    return 'low';
  }
  return 'minimal';
}

function isApiKeyError(status: number, rawBody: string, safeMsg: string): boolean {
  return (
    status === 401 ||
    status === 403 ||
    (status === 400 && (rawBody.includes('API_KEY') || safeMsg.includes('API key')))
  );
}

function isRetryableModelStatus(status: number, safeMsg: string): boolean {
  return (
    status === 404 ||
    status === 429 ||
    status === 500 ||
    status === 502 ||
    status === 503 ||
    status === 504 ||
    (status === 400 &&
      (safeMsg.toLowerCase().includes('thinking_level') ||
        safeMsg.toLowerCase().includes('model')))
  );
}

async function callGeminiInteractions(params: {
  apiKey: string;
  model: string;
  prompt: string;
  imageBase64: string;
  mimeType: string;
  thinkingLevel?: 'minimal' | 'low' | null;
}): Promise<Response> {
  const payload: Record<string, unknown> = {
    model: params.model,
    input: [
      { type: 'text', text: params.prompt },
      { type: 'image', data: params.imageBase64, mime_type: params.mimeType },
    ],
    response_format: slipResponseFormat(),
  };

  if (params.thinkingLevel) {
    payload.generation_config = { thinking_level: params.thinkingLevel };
  }

  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), PER_ATTEMPT_TIMEOUT_MS);
  try {
    return await fetch(INTERACTIONS_ENDPOINT, {
      method: 'POST',
      headers: {
        'x-goog-api-key': params.apiKey,
        'Content-Type': 'application/json',
        'Api-Revision': '2026-05-20',
      },
      body: JSON.stringify(payload),
      signal: controller.signal,
    });
  } finally {
    clearTimeout(timeoutId);
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { status: 200, headers: corsHeaders });
  }

  if (req.method !== 'POST') {
    return jsonResponse({ error_code: 'method_not_allowed', error: 'Method not allowed' }, 405);
  }

  const geminiApiKey = Deno.env.get('GEMINI_API_KEY')?.trim() ?? '';
  if (!geminiApiKey) {
    return jsonResponse(
      {
        error_code: 'server_not_configured',
        error: 'GEMINI_API_KEY secret is not configured in Supabase',
      },
      503,
    );
  }

  const isAuthenticated = await verifyCallerSession(req);
  if (!isAuthenticated) {
    return jsonResponse(
      { error_code: 'auth_required', error: 'Sign in required' },
      401,
    );
  }

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return jsonResponse({ error_code: 'invalid_request', error: 'Body must be a JSON object' }, 400);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return jsonResponse({ error_code: 'invalid_request', error: 'Invalid JSON payload' }, 400);
  }

  const rawBase64 = typeof body.image_base64 === 'string' ? body.image_base64.trim() : '';
  if (!rawBase64) {
    return jsonResponse({ error_code: 'invalid_request', error: 'image_base64 is required' }, 400);
  }
  if (rawBase64.length > MAX_BASE64_LENGTH) {
    return jsonResponse(
      { error_code: 'image_too_large', error: 'Slip image exceeds 10 MB limit' },
      413,
    );
  }

  const safeMime = normalizeMimeType(body.mime_type);
  const prompt = buildSlipPrompt(body.categories);
  const envPrimary = Deno.env.get('GEMINI_SLIP_MODEL')?.trim();
  const modelChain = Array.from(
    new Set([envPrimary || DEFAULT_MODEL, DEFAULT_MODEL, ...FALLBACK_MODELS]),
  );

  let lastStatus = 502;
  let lastRawBody = '';
  let lastSafeMsg = 'All Gemini models failed';

  for (const model of modelChain) {
    let thinkingLevel: 'minimal' | 'low' | null = defaultThinkingLevelForModel(model);

    // Allow one retry on the same model without thinking_level if rejected with 400.
    for (let attempt = 0; attempt < 2; attempt++) {
      try {
        const geminiResp = await callGeminiInteractions({
          apiKey: geminiApiKey,
          model,
          prompt,
          imageBase64: rawBase64,
          mimeType: safeMime,
          thinkingLevel,
        });

        if (!geminiResp.ok) {
          const errBody = await geminiResp.text();
          const errMsg = extractSafeErrorMessage(errBody, geminiApiKey);
          lastStatus = geminiResp.status;
          lastRawBody = errBody;
          lastSafeMsg = errMsg;

          if (isApiKeyError(geminiResp.status, errBody, errMsg)) {
            return mapGeminiErrorResponse(geminiResp.status, errBody, errMsg);
          }

          if (
            attempt === 0 &&
            thinkingLevel !== null &&
            geminiResp.status === 400 &&
            errMsg.toLowerCase().includes('thinking_level')
          ) {
            thinkingLevel = null;
            continue;
          }

          if (isRetryableModelStatus(geminiResp.status, errMsg)) {
            break; // try next model in chain
          }

          return mapGeminiErrorResponse(geminiResp.status, errBody, errMsg);
        }

        const decoded = (await geminiResp.json()) as Record<string, unknown>;
        const outputText = extractOutputText(decoded);
        if (!outputText) {
          const keys = Object.keys(decoded).join(',');
          lastStatus = 502;
          lastRawBody = '';
          lastSafeMsg = `Gemini (${model}) returned no output text (keys: ${keys})`;
          break; // try next model in chain
        }

        return jsonResponse({ output_text: outputText, model }, 200);
      } catch (err) {
        lastStatus = 502;
        lastRawBody = '';
        lastSafeMsg =
          err instanceof Error
            ? (err.name === 'AbortError'
                ? `Gemini (${model}) timed out after ${PER_ATTEMPT_TIMEOUT_MS}ms`
                : err.message)
            : `Failed to call Gemini (${model})`;
        break; // try next model in chain
      }
    }
  }

  return mapGeminiErrorResponse(lastStatus, lastRawBody, lastSafeMsg);
});

function mapGeminiErrorResponse(status: number, rawBody: string, safeMsg: string): Response {
  if (isApiKeyError(status, rawBody, safeMsg)) {
    return jsonResponse(
      { error_code: 'invalid_api_key', error: `Upstream Gemini API key error: ${safeMsg}` },
      503,
    );
  }
  if (status === 429) {
    return jsonResponse(
      { error_code: 'quota_exceeded', error: 'Gemini API quota exceeded' },
      429,
    );
  }
  return jsonResponse(
    { error_code: 'upstream_error', error: `Gemini HTTP ${status}: ${safeMsg}` },
    502,
  );
}
