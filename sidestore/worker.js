export default {
  async fetch(request, env) {
    const u = new URL(request.url);
    const missing = () => new Response(null, {status:404,headers:{'Cache-Control':'no-store'}});
    const match = /^\/([A-Za-z0-9_-]{43})\/(apps\.json|icon\.png|LedgerLab-\d+\.\d+\.\d+\.ipa)$/.exec(u.pathname);
    if (!match || !['GET','HEAD'].includes(request.method)) return missing();
    const [,token,file] = match;
    const hash = await crypto.subtle.digest('SHA-256',new TextEncoder().encode(token));
    if (Array.from(new Uint8Array(hash),b=>b.toString(16).padStart(2,'0')).join('') !== env.LINK_HASH) return missing();
    const headers = new Headers();
    if (file.endsWith('.ipa') && request.headers.has('range')) headers.set('Range',request.headers.get('range'));
    const res = await env.ASSETS.fetch(new Request(u.origin+'/'+file,{headers}));
    if (!res.ok) return missing();
    const h = new Headers(res.headers);
    h.set('Cache-Control','private, no-store');h.set('X-Robots-Tag','noindex, nofollow');h.set('Referrer-Policy','no-referrer');
    let body=res.body;
    if (file==='apps.json') {
      body=(await res.text()).replaceAll('BASE/',u.origin+'/'+token+'/');
      for(const n of ['ETag','Content-Length','Content-Encoding']) h.delete(n);
      h.set('Content-Type','application/json; charset=utf-8');
    } else if(file.endsWith('.ipa')) {
      h.set('Content-Type','application/octet-stream');h.set('Content-Disposition',`attachment; filename="${file}"`);
    }
    return new Response(request.method==='HEAD'?null:body,{status:res.status,headers:h});
  }
};
