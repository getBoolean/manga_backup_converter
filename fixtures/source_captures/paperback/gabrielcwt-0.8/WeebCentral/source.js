"use strict";
(function () {
  class WeebCentral {
    constructor(cheerio) {
      this.cheerio = cheerio;
      this.requestManager = App.createRequestManager({ requestsPerSecond: 4, requestTimeout: 15000 });
    }
    async getSearchResults(query) {
      const text = encodeURIComponent(query.title || "").replace(/%20/g, "+");
      const url = `https://weebcentral.com/search/data?adult=Any&anime=Any&author=&display_mode=Full+Display&limit=32&official=Any&offset=0&order=Descending&sort=Best+Match&text=${text}`;
      const res = await this.requestManager.schedule(App.createRequest({ url, method: "GET" }), 1);
      const $ = this.cheerio.load(res.data || "");
      const results = [];
      $("article").each((_, el) => {
        const href = $("a", el).first().attr("href") || "";
        const m = /\/series\/([^/]+)/.exec(href);
        const title = ($("a.link-hover", el).first().text() || $("img", el).attr("alt") || "").trim();
        if (m && title) results.push(App.createPartialSourceManga({ mangaId: m[1], title, image: $("img", el).attr("src") || "" }));
      });
      return App.createPagedResults({ results });
    }
    async getMangaDetails(mangaId) {
      const res = await this.requestManager.schedule(App.createRequest({ url: `https://weebcentral.com/series/${mangaId}`, method: "GET" }), 1);
      const $ = this.cheerio.load(res.data || "");
      const title = $("h1").first().text().trim() || mangaId;
      const genres = [];
      $('a[href*="included_tag="]').each((_, el) => {
        const t = $(el).text().trim();
        if (t && !genres.includes(t)) genres.push(t);
      });
      const tags = genres.map((label) => App.createTag({ id: encodeURIComponent(label), label }));
      return App.createSourceManga({
        id: mangaId,
        mangaInfo: App.createMangaInfo({
          titles: [title],
          image: $("picture img").first().attr("src") || "",
          status: "Ongoing",
          author: $('a[href*="author="]').first().text().trim() || "",
          desc: $("p.whitespace-pre-line").first().text().trim() || "",
          tags: [App.createTagSection({ id: "0", label: "genres", tags })],
        }),
      });
    }
    async getChapters(mangaId) {
      const res = await this.requestManager.schedule(App.createRequest({ url: `https://weebcentral.com/series/${mangaId}/full-chapter-list`, method: "GET" }), 1);
      const $ = this.cheerio.load(res.data || "");
      const rows = $('a[href*="/chapters/"]').toArray();
      return rows.map((el, idx) => {
        const href = $(el).attr("href") || "";
        const id = href.split("/chapters/")[1] || String(idx);
        const name = $("span.grow span", el).first().text().trim() || id;
        const numMatch = /(\d+(?:\.\d+)?)/.exec(name);
        const time = $("time", el).attr("datetime");
        return App.createChapter({
          id,
          name,
          chapNum: numMatch ? Number(numMatch[1]) : rows.length - idx,
          volume: 1,
          langCode: "en",
          sortingIndex: rows.length - 1 - idx,
          time: time ? new Date(time) : new Date(),
        });
      });
    }
  }
  const Sources = { WeebCentral, WeebCentralInfo: { name: "WeebCentral", version: "1.1.1" } };
  this.Sources = Sources;
  if (typeof exports === "object" && typeof module !== "undefined") module.exports.Sources = Sources;
}).call(this);
