# Design skills

Two anti-slop skills are installed at project scope. `DESIGN.md` (repo root) is the single source of truth: each skill's `SKILL.md` opens with a "Project override" note that sends the agent to `DESIGN.md` first and says `DESIGN.md` wins on any conflict. Tokens and bans live only in `DESIGN.md`.

| Skill | Role | Source | Installed to |
| --- | --- | --- | --- |
| `anti-ui-slop` (Uizze) | Primary, all UI work | `https://uizze.com` well-known endpoint, SKILL.md `version: "1.4.0"`, manifest `uizze-design-v14`; byte-identical to `github.com/uizze/uizze` `63e3b0903250dcbefbd13dbcd212afadafc52850` at install. Apache-2.0 | `.claude/skills/anti-ui-slop` (Claude Code), `.agents/skills/anti-ui-slop` (Cursor) |
| `design-taste-frontend` (Taste) | Secondary, web pages only | `github.com/Leonxlnx/taste-skill` `952435f63acece7d2fcb4b4d3c1786c1c43603e0` (tasteskill 2.5.1). MIT | `.claude/skills/design-taste-frontend` (Claude Code only, ~39 MB) |

`skills-lock.json` records both. Auto-loading is by each skill's description plus the pointer line in `CLAUDE.md`; no `AGENTS.md` or `.cursor/rules` is needed.

## Reinstall or update

```bash
npx skills add https://uizze.com --skill anti-ui-slop -a claude-code -a cursor --copy -y
npx skills add https://github.com/Leonxlnx/taste-skill --skill design-taste-frontend -a claude-code --copy -y
# or restore both from skills-lock.json:
npx skills install
```

Reinstalling or `npx skills update` overwrites the "Project override" note; add it back after the frontmatter of each `SKILL.md` (and the line at the end of Uizze's `MODIFICATIONS.md`). Because of that note, the lock hashes and Uizze's `CHECKSUMS.sha256` entry for `SKILL.md` no longer match the installed files.

## Notes

- Taste targets marketing websites (static HTML or React/Vue/Svelte, Node 22+ and Chrome for its checker). Its kit, deals and checker do not apply to Flutter screens.
- Taste declares a `Stop` hook in its frontmatter that runs `scripts/gate.mjs` while the skill is active. It allows every stop unless a Taste build is armed (`.taste-skill/build.json`, written by `scripts/start.mjs deal`); once armed it can block stopping until its checks pass (capped by its own block counter).
- Uizze's scripts (`count-finish.mjs`, `verify-visual-evidence.mjs`) only read local files.

## Uizze MCP (optional, manual)

The skill is free; the MCP (`find_ui_references`, `find_ui_materials`) needs a paid Uizze plan and an account token. It is not installed here. To add it, per uizze.com/docs:

1. Sign in at uizze.com, buy a plan, and copy the token from your agent connector.
2. Claude Code (user scope, outside the repo):
   `claude mcp add --scope user --transport http --header "Authorization: Bearer <token>" uizze https://uizze.com/mcp`
3. Cursor: add a `uizze` server with `"url": "https://uizze.com/mcp"` and an `Authorization: Bearer <token>` header to your user-level Cursor MCP config.
4. Check that the client lists `find_ui_references` and `find_ui_materials`.

Never commit the token or a project `.mcp.json` / `.cursor/mcp.json` containing it.

## Greenfield template

1. Copy `DESIGN.md` and `skills-lock.json` into the new repo; rewrite DESIGN.md's stack-specific lines (token mapping, constants paths, typefaces, screenshot method) and keep the bans, motion and process sections.
2. Run `npx skills install`, then add the "Project override" note to each `SKILL.md`.
3. Add the one `DESIGN.md` pointer line to the repo's `CLAUDE.md` / `AGENTS.md`.
