// Cloudflare Pages Function: the console's replacement for the Vite dev server's proxy.
// It forwards /api/* to the agent API on Azure and adds the bearer token, so the page never
// sees it. Only the API's own routes are forwarded; anything else is a 404.
interface Env {
  API_UPSTREAM: string;
  SRA_API_TOKEN: string;
  ALLOWED_HOST?: string;
}

const ALLOWED: [method: string, path: RegExp][] = [
  ["GET", /^\/healthz$/],
  ["GET", /^\/documents\/search$/],
  ["GET", /^\/diagnoses$/],
  ["POST", /^\/diagnoses$/],
  ["GET", /^\/diagnoses\/[\w-]+$/],
  ["POST", /^\/diagnoses\/[\w-]+\/feedback$/],
];

export const onRequest: PagesFunction<Env> = async ({ request, env }) => {
  const url = new URL(request.url);
  if (env.ALLOWED_HOST && url.hostname !== env.ALLOWED_HOST) {
    return new Response("Not found", { status: 404 });
  }
  const path = url.pathname.replace(/^\/api/, "");
  if (!ALLOWED.some(([method, re]) => method === request.method && re.test(path))) {
    return new Response("Not found", { status: 404 });
  }
  if (!env.API_UPSTREAM || !env.SRA_API_TOKEN) {
    return new Response("The console is not connected to an API yet", { status: 503 });
  }

  const headers = new Headers(request.headers);
  headers.set("Authorization", `Bearer ${env.SRA_API_TOKEN}`);
  headers.delete("cookie");
  headers.delete("host");

  // fetch returns a streaming body, so the diagnosis's server-sent events pass straight through.
  return fetch(new URL(path + url.search, env.API_UPSTREAM), {
    method: request.method,
    headers,
    body: request.method === "GET" ? undefined : request.body,
    redirect: "manual",
  });
};
