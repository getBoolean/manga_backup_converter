"use strict";
(function () {
  class MangaDex {
    constructor(cheerio) {
      this.cheerio = cheerio;
      this.requestManager = App.createRequestManager({
        requestsPerSecond: 4,
        requestTimeout: 15000,
        interceptor: {
          interceptRequest: async (request) => {
            request.headers = { ...(request.headers || {}), referer: "https://mangadex.org/" };
            return request;
          },
          interceptResponse: async (response) => response,
        },
      });
    }
    async getSearchResults(query, metadata) {
      const offset = metadata && typeof metadata.offset === "number" ? metadata.offset : 0;
      const offsetParam = offset > 0 ? `&offset=${offset}` : "";
      const url = `https://api.mangadex.org/manga?availableTranslatedLanguage%5B%5D=en&contentRating%5B%5D=safe&hasAvailableChapters=true&includes%5B%5D=cover_art&limit=100${offsetParam}&title=${encodeURIComponent(query.title || "")}`;
      const res = await this.requestManager.schedule(App.createRequest({ url, method: "GET" }), 1);
      const json = JSON.parse(res.data || "{}");
      const items = json.data || [];
      const results = items.map((m) => {
        const titles = (m.attributes && m.attributes.title) || {};
        const title = titles.en || Object.values(titles)[0] || m.id;
        return App.createPartialSourceManga({ mangaId: m.id, title, image: "" });
      });
      return App.createPagedResults({
        results,
        metadata: items.length > 0 ? { offset: offset + 100 } : undefined,
      });
    }
    async getMangaDetails(mangaId) {
      const url = `https://api.mangadex.org/manga/${mangaId}?includes%5B%5D=artist&includes%5B%5D=author&includes%5B%5D=cover_art`;
      const res = await this.requestManager.schedule(App.createRequest({ url, method: "GET" }), 1);
      const data = JSON.parse(res.data || "{}").data || {};
      const attr = data.attributes || {};
      const titles = attr.title || {};
      const author = ((data.relationships || []).find((r) => r.type === "author") || {}).attributes?.name || "";
      return App.createSourceManga({
        id: mangaId,
        mangaInfo: App.createMangaInfo({
          titles: [titles.en || Object.values(titles)[0] || mangaId],
          image: "",
          status: attr.status || "ongoing",
          author,
          desc: (attr.description && attr.description.en) || "",
          tags: [],
        }),
      });
    }
    async getChapters(mangaId) {
      const url = `https://api.mangadex.org/manga/${mangaId}/feed?contentRating%5B%5D=safe&includeFutureUpdates=0&includes%5B%5D=scanlation_group&limit=500&order%5Bchapter%5D=desc&order%5BpublishAt%5D=desc&order%5Bvolume%5D=desc&translatedLanguage%5B%5D=en`;
      const res = await this.requestManager.schedule(App.createRequest({ url, method: "GET" }), 1);
      const rows = (JSON.parse(res.data || "{}").data || []).filter((c) => !c.attributes?.externalUrl);
      return rows.map((c, idx) => {
        const a = c.attributes || {};
        const group = ((c.relationships || []).find((r) => r.type === "scanlation_group") || {}).attributes?.name || "";
        return App.createChapter({
          id: c.id,
          name: a.title || "",
          chapNum: Number(a.chapter) || 0,
          volume: Number(a.volume) || 0,
          group,
          langCode: "🇬🇧",
          sortingIndex: rows.length - idx,
          time: a.publishAt ? new Date(a.publishAt) : new Date(),
        });
      });
    }
  }
  const Sources = { MangaDex, MangaDexInfo: { name: "MangaDex", version: "3.0.6" } };
  this.Sources = Sources;
  if (typeof exports === "object" && typeof module !== "undefined") module.exports.Sources = Sources;
}).call(this);
