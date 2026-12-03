// Supabase Edge Function: market-price-proxy
// Free CORS proxy for MyFinance Web App (PWA) to query:
//   1. Yahoo Finance v8 Chart API (US stocks, ETFs, Thai .BK stocks, Commodities)
//   2. Thai Mutual Fund NAV (Finnomena primary + optional SEC Thailand Open API fallback)
//
// Deploy on Supabase Dashboard -> Edge Functions -> market-price-proxy -> Code
// Recommended setting: Details -> Verify JWT with legacy secret = OFF

const corsHeaders: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const BROWSER_USER_AGENT =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';

const SYMBOL_REGEX = /^[A-Za-z0-9.\-=^]+$/;
const DIRECTORY_CACHE_TTL_MS = 60 * 60 * 1000; // 1 hour

interface QuotePayload {
  price: number;
  previousClose: number | null;
  currency: string;
  marketTime: number | null;
}

interface MutualFundPayload {
  price: number;
  previousClose: number | null;
  currency: string;
  navDate: string | null;
  sourceName: string;
}

interface FinnomenaDirectory {
  fetchedAt: number;
  byNormalized: Map<string, string>;
  byCompact: Map<string, string>;
}

interface SecDirectory {
  fetchedAt: number;
  byNormalized: Map<string, string>;
  byCompact: Map<string, string>;
}

let cachedFinnomenaDirectory: FinnomenaDirectory | null = null;
let cachedSecDirectory: SecDirectory | null = null;

function normalizeFundCode(raw: string): string {
  return raw.trim().replace(/\s+/g, ' ').toUpperCase();
}

function compactFundCode(raw: string): string {
  return normalizeFundCode(raw).replace(/[\s\-]+/g, '');
}

async function getFinnomenaDirectory(): Promise<FinnomenaDirectory> {
  const now = Date.now();
  if (cachedFinnomenaDirectory && now - cachedFinnomenaDirectory.fetchedAt < DIRECTORY_CACHE_TTL_MS) {
    return cachedFinnomenaDirectory;
  }

  const resp = await fetch('https://www.finnomena.com/fn3/api/fund/public/list', {
    headers: { 'User-Agent': BROWSER_USER_AGENT },
  });
  if (!resp.ok) {
    throw new Error(`Finnomena directory HTTP ${resp.status}`);
  }

  const list = await resp.json();
  const byNormalized = new Map<string, string>();
  const byCompact = new Map<string, string>();

  if (Array.isArray(list)) {
    for (const item of list) {
      const id = typeof item?.id === 'string' ? item.id.trim() : '';
      const shortCode = typeof item?.short_code === 'string' ? item.short_code : '';
      if (id && shortCode.trim()) {
        const norm = normalizeFundCode(shortCode);
        if (!byNormalized.has(norm)) byNormalized.set(norm, id);
        const compact = compactFundCode(shortCode);
        if (!byCompact.has(compact)) byCompact.set(compact, id);
      }
    }
  }

  cachedFinnomenaDirectory = { fetchedAt: now, byNormalized, byCompact };
  return cachedFinnomenaDirectory;
}

async function fetchFinnomenaNav(fundCode: string): Promise<MutualFundPayload | null> {
  const dir = await getFinnomenaDirectory();
  const norm = normalizeFundCode(fundCode);
  const fundId = dir.byNormalized.get(norm) ?? dir.byCompact.get(compactFundCode(norm));
  if (!fundId) return null;

  const resp = await fetch(
    `https://www.finnomena.com/fn3/api/fund/v2/public/funds/${encodeURIComponent(fundId)}/latest`,
    { headers: { 'User-Agent': BROWSER_USER_AGENT } },
  );
  if (!resp.ok) {
    throw new Error(`Finnomena NAV HTTP ${resp.status}`);
  }

  const json = await resp.json();
  const value = json?.data?.value;
  if (typeof value !== 'number' || !Number.isFinite(value) || value <= 0) {
    return null;
  }

  const change = json?.data?.change ?? json?.data?.nav_change;
  const previousClose =
    typeof change === 'number' && Number.isFinite(change) && value - change > 0
      ? value - change
      : null;

  return {
    price: value,
    previousClose,
    currency: 'THB',
    navDate: typeof json?.data?.date === 'string' ? json.data.date : null,
    sourceName: 'Finnomena (NAV)',
  };
}

async function getSecDirectory(factsheetKey: string): Promise<SecDirectory> {
  const now = Date.now();
  if (cachedSecDirectory && now - cachedSecDirectory.fetchedAt < DIRECTORY_CACHE_TTL_MS) {
    return cachedSecDirectory;
  }

  const amcResp = await fetch('https://api.sec.or.th/FundFactsheet/fund/amc', {
    headers: { 'Ocp-Apim-Subscription-Key': factsheetKey },
  });
  if (!amcResp.ok) {
    throw new Error(`SEC AMC HTTP ${amcResp.status}`);
  }

  const amcs = await amcResp.json();
  const byNormalized = new Map<string, string>();
  const byCompact = new Map<string, string>();

  if (Array.isArray(amcs)) {
    for (const amc of amcs) {
      const uniqueId = typeof amc?.unique_id === 'string' ? amc.unique_id.trim() : '';
      if (!uniqueId) continue;

      const fundsResp = await fetch(
        `https://api.sec.or.th/FundFactsheet/fund/amc/${encodeURIComponent(uniqueId)}`,
        { headers: { 'Ocp-Apim-Subscription-Key': factsheetKey } },
      );
      if (!fundsResp.ok) continue;

      const funds = await fundsResp.json();
      if (Array.isArray(funds)) {
        for (const f of funds) {
          const projId = typeof f?.proj_id === 'string' ? f.proj_id.trim() : '';
          const abbr = typeof f?.proj_abbr_name === 'string' ? f.proj_abbr_name : '';
          if (projId && abbr.trim()) {
            const norm = normalizeFundCode(abbr);
            if (!byNormalized.has(norm)) byNormalized.set(norm, projId);
            const compact = compactFundCode(abbr);
            if (!byCompact.has(compact)) byCompact.set(compact, projId);
          }
        }
      }
    }
  }

  cachedSecDirectory = { fetchedAt: now, byNormalized, byCompact };
  return cachedSecDirectory;
}

async function fetchSecNav(
  fundCode: string,
  factsheetKey: string,
  dailyInfoKey: string,
): Promise<MutualFundPayload | null> {
  const dir = await getSecDirectory(factsheetKey);
  const norm = normalizeFundCode(fundCode);
  const projId = dir.byNormalized.get(norm) ?? dir.byCompact.get(compactFundCode(norm));
  if (!projId) return null;

  for (let offset = 0; offset < 7; offset++) {
    const dt = new Date(Date.now() - offset * 24 * 60 * 60 * 1000);
    const navDateStr = dt.toISOString().slice(0, 10);
    const resp = await fetch(
      `https://api.sec.or.th/FundDailyInfo/${encodeURIComponent(projId)}/dailynav/${navDateStr}`,
      { headers: { 'Ocp-Apim-Subscription-Key': dailyInfoKey } },
    );
    if (resp.status === 204 || !resp.ok) continue;

    const data = await resp.json();
    const record = Array.isArray(data) ? data[0] : data;
    const rawVal = record?.last_val;
    const numericVal = typeof rawVal === 'number' ? rawVal : Number(rawVal);
    if (Number.isFinite(numericVal) && numericVal > 0) {
      return {
        price: numericVal,
        previousClose: null,
        currency: 'THB',
        navDate: typeof record?.nav_date === 'string' ? record.nav_date : navDateStr,
        sourceName: 'SEC Thailand (NAV)',
      };
    }
  }
  return null;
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
    const rawMutualFunds = Array.isArray(body?.mutualFunds) ? body.mutualFunds : [];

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

    const mutualFunds: string[] = [];
    for (const item of rawMutualFunds) {
      if (typeof item === 'string') {
        const clean = normalizeFundCode(item);
        if (clean && clean.length <= 60 && !mutualFunds.includes(clean)) {
          mutualFunds.push(clean);
        }
      }
      if (mutualFunds.length >= 40) break;
    }

    if (symbols.length === 0 && mutualFunds.length === 0) {
      return new Response(JSON.stringify({ error: 'No valid symbols or mutualFunds provided' }), {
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

        const rawPrev = meta?.chartPreviousClose ?? meta?.previousClose;
        const previousClose =
          typeof rawPrev === 'number' && Number.isFinite(rawPrev) && rawPrev > 0 ? rawPrev : null;

        quotes[sym] = {
          price,
          previousClose,
          currency,
          marketTime: typeof meta?.regularMarketTime === 'number' ? meta.regularMarketTime : null,
        };
      } catch (err) {
        errors[sym] = err instanceof Error ? err.message : String(err);
      }
    }

    const mutualFundQuotes: Record<string, MutualFundPayload> = {};
    const mutualFundErrors: Record<string, string> = {};
    const secFactsheetKey = Deno.env.get('SEC_FACTSHEET_KEY')?.trim() ?? '';
    const secDailyInfoKey = Deno.env.get('SEC_DAILYINFO_KEY')?.trim() ?? '';

    for (const fundCode of mutualFunds) {
      try {
        let payload = await fetchFinnomenaNav(fundCode);
        if (!payload && secFactsheetKey && secDailyInfoKey) {
          payload = await fetchSecNav(fundCode, secFactsheetKey, secDailyInfoKey);
        }
        if (payload) {
          mutualFundQuotes[fundCode] = payload;
        } else {
          mutualFundErrors[fundCode] = 'NOT_FOUND';
        }
      } catch (err) {
        mutualFundErrors[fundCode] = err instanceof Error ? err.message : String(err);
      }
    }

    return new Response(
      JSON.stringify({ quotes, errors, mutualFundQuotes, mutualFundErrors }),
      {
        status: 200,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      },
    );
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
