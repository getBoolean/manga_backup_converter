"use strict";
(function () {
  const DOMAIN = "https://mangahub.io";
  const HOST = "mangahub.io";
  const API_URL = `${DOMAIN}/graphql`;
  const LIST_FIELDS = "id,rank,title,slug,status,image,latestChapter,genres,author,isSafe,isLicensed,updatedDate";
  class Mangahub {
    constructor(cheerio) {
      this.cheerio = cheerio;
      this.session = {};
      this.token = "0123456789abcdef0123456789abcdef";
      this.requestManager = App.createRequestManager({
        requestsPerSecond: 3,
        requestTimeout: 15000,
        interceptor: {
          interceptRequest: async (request) => {
            const access = this.session.mhub_access || this.token;
            request.headers = { ...(request.headers || {}), "content-type": "application/json", "x-mhub-access": access, origin: DOMAIN, referer: `${DOMAIN}/`, "user-agent": await this.requestManager.getDefaultUserAgent() };
            const cookies = [App.createCookie({ name: "mhub_access", value: access, domain: HOST, path: "/" })];
            for (const [name, value] of Object.entries(this.session)) {
              if (name !== "mhub_access") cookies.push(App.createCookie({ name, value, domain: HOST, path: "/" }));
            }
            request.cookies = cookies;
            return request;
          },
          interceptResponse: async (response) => {
            const headers = response.headers || {};
            const scKey = Object.keys(headers).find((k) => k.toLowerCase() === "set-cookie");
            const raw = scKey ? headers[scKey] : undefined;
            const lines = Array.isArray(raw) ? raw.map(String) : typeof raw === "string" ? raw.split(/,(?=\s*[^;,=\s]+=)/) : [];
            for (const line of lines) {
              const m = /^\s*([^=;\s]+)=([^;]*)/.exec(line);
              if (m && m[1] && m[2].trim()) this.session[m[1]] = m[2].trim();
            }
            const mitigated = String(headers["cf-mitigated"] || headers["Cf-Mitigated"] || "");
            const challenged = mitigated.toLowerCase() === "challenge" || ((response.status === 403 || response.status === 503) && /just a moment|challenge-platform|attention required|cf-chl/i.test(response.data || ""));
            if (challenged) throw new Error(`CLOUDFLARE BYPASS ERROR:\nPlease go to the homepage of <${DOMAIN}> and press the cloud icon.`);
            return response;
          },
        },
      });
    }
    async _query(q) {
      const res = await this.requestManager.schedule(App.createRequest({ url: API_URL, method: "POST", data: JSON.stringify({ query: q }) }), 1);
      return (JSON.parse(res.data || "{}").data) || {};
    }
    async getCloudflareBypassRequestAsync() {
      return App.createRequest({ url: DOMAIN, method: "GET", headers: { referer: `${DOMAIN}/`, "user-agent": await this.requestManager.getDefaultUserAgent() } });
    }
    async getSearchResults(query) {
      const q = JSON.stringify((query.title || "").trim());
      const data = await this._query(`{search(x:m01,q:${q},genre:"all",mod:POPULAR,limit:30,offset:0,count:true){rows{${LIST_FIELDS}},count}}`);
      const results = (data.search?.rows || []).map((row) => App.createPartialSourceManga({ mangaId: row.slug, title: (row.title || row.slug).trim(), image: "" }));
      return App.createPagedResults({ results });
    }
    async getMangaDetails(mangaId) {
      const slug = JSON.stringify(mangaId);
      const m = (await this._query(`{manga(x:m01,slug:${slug}){id,rank,title,alternativeTitle,slug,mainSlug,status,image,latestChapter,genres,author,artist,isWebtoon,isYaoi,isPorn,isSoftPorn,isSafe,isLicensed,description,createdDate,updatedDate,chapters{id,number,title,slug,date}}}`)).manga;
      if (!m) throw new Error(`No title found for ${mangaId}`);
      return App.createSourceManga({ id: mangaId, mangaInfo: App.createMangaInfo({ titles: [m.title], image: "", status: m.status || "ongoing", author: m.author || "", desc: m.description || "", tags: [] }) });
    }
    async getChapters(mangaId) {
      const slug = JSON.stringify(mangaId);
      const rows = (await this._query(`{manga(x:m01,slug:${slug}){id,chapters{id,number,title,slug,date}}}`)).manga?.chapters || [];
      return [...rows].sort((a, b) => b.number - a.number).map((c, idx) => App.createChapter({ id: String(c.number), name: c.title || `Chapter ${c.number}`, chapNum: Number(c.number), langCode: "en", sortingIndex: rows.length - idx, time: c.date ? new Date(c.date) : new Date() }));
    }
  }
  const Sources = { Mangahub, MangahubInfo: { name: "Mangahub", version: "4.0.0", intents: 16 } };
  this.Sources = Sources;
  if (typeof exports === "object" && typeof module !== "undefined") module.exports.Sources = Sources;
}).call(this);
