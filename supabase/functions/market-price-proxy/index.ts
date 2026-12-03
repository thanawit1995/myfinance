// Supabase Edge Function: market-price-proxy
// Free CORS proxy for MyFinance Web App (PWA) to query Yahoo Finance v8 Chart API.
// Deploy on Supabase Dashboard -> Edge Functions -> Create Function (name: market-price-proxy)
// Recommended setting: Disable "Verify JWT with legacy secret" / Enforce JWT verification = OFF

const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const BROWSER_USER_AGENT =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

const SYMBOL_REGEX = /^[A-Za-z0-9.\-=^]+$/;

interface QuotePayload {
  price: number;
  currency: string;
  marketTime: number | null;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { status: 200, headers: corsHeaders });
  }

  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }

  try {
    const body = await req.json();
    const rawSymbols = Array.isArray(body?.symbols) ? body.symbols : [];
    const symbols: string[] = [];

    for (const item of rawSymbols) {
      if (typeof item === 'string') {
        const clean = item.trim().toUpperCase();
        if (clean && SYMBOL_REGEX.test(clean) && !symbols.includes(clean)) {
          symbols.push(clean);
        }
      }
      if (symbols.length >= 30) break;
    }

    if (symbols.length === 0) {
      return new Response(JSON.stringify({ error: 'No valid symbols provided' }), {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      });
    }

    const quotes: Record<string, QuotePayload> = {};
    const errors: Record<string, string> = {};

    for (const sym of symbols) {
      try {
        const url = `https://query1.finance.yahoo.com/v8/finance/chart/${encodeURIComponent(sym)}?range=1d&interval=1d`;
        const resp = await fetch(url, {
          headers: { 'User-Agent': BROWSER_USER_AGENT },
        });

        if (!resp.ok) {
          errors[sym] = `Yahoo HTTP ${resp.status}`;
          continue;
        }

        const data = await resp.json();
        const meta = data?.chart?.result?.[0]?.meta;
        const price = meta?.regularMarketPrice ?? meta?.chartPreviousClose;
        if (typeof price !== 'number' || !Number.isFinite(price) || price <= 0) {
          errors[sym] = 'Missing price in Yahoo response';
          continue;
        }

        const currency =
          typeof meta?.currency === 'string' && meta.currency.trim().length > 0
            ? meta.currency.trim().toUpperCase()
            : sym.endsWith('.BK')
              ? 'THB'
              : 'USD';

        quotes[sym] = {
          price,
          currency,
          marketTime: typeof meta?.regularMarketTime === 'number' ? meta.regularMarketTime : null,
        };
      } catch (err) {
        errors[sym] = err instanceof Error ? err.message : String(err);
      }
    }

    return new Response(JSON.stringify({ quotes, errors }), {
      status: 200,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({
        error: err instanceof Error ? err.message : 'Invalid request payload',
      }),
      {
        status: 400,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      },
    );
  }
});
