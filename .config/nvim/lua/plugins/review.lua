-- Branch review mode, split across two local plugins (dev = ~/dev, see
-- config/lazy.lua). The coupling lives here -- it's config, not baked into
-- either plugin:
--   * triage.nvim  owns the per-file review status, the gitsigns base, and the
--     explorer status glyph.
--   * nitpick.nvim owns inline GitHub PR comments + drafts.
-- The one review-mode toggle drives both (triage's on_toggle -> nitpick.set_shown),
-- and nitpick borrows triage's verdict as its submit event.
--
-- neo-tree renders their glyphs (triage_status / nitpick_marker components) --
-- registered in plugins/explorer.lua, which requires the adapters directly and
-- so pulls both plugins in at startup alongside the tree.
return {
  {
    "RossRKK/triage.nvim",
    dev = true,
    config = function()
      require("triage").setup({
        -- Review mode is per repo, so the toggle carries the root it applies
        -- to: with one project per tab, both plugins must follow the SAME repo
        -- rather than each resolving the cwd's on its own.
        on_toggle = function(on, root)
          require("nitpick").set_shown(on, root)
          -- The greeter shows the PR under review while review mode is on.
          require("config.greeter").on_review_toggle(on, root)
        end,
        -- A stacked PR is reviewed against its parent: the PR's own base
        -- when the branch has one, before triage falls back to inferring it.
        resolve_base = function(root, branch)
          return require("config.greeter").pr_base(root, branch)
        end,
      })
    end,
  },
  {
    "RossRKK/nitpick.nvim",
    dev = true,
    config = function()
      require("nitpick").setup({
        verdict = require("triage").verdict,
        -- <CR> on another PR in a PR buffer's stack: its workspace tab, else a checkout of it here.
        on_stack_select = function(_, row)
          require("config.greeter").go_to_pr(vim.fs.normalize(require("config.workspace").cwd()), row)
        end,
        -- A checked-out PR's header shows the branch's diff size by review tier (triage.size).
        pr_header = function(pr)
          return require("config.greeter").pr_header(pr)
        end,
      })
      -- The inbox refreshes in the background, so <leader>rq opens at once and the greeter
      -- can show what's waiting; with pr-resolver installed, the outbox's issues go to it.
      local resolver = require("config.pr_resolver")
      local watching = vim.fn.executable("pr-resolver") == 1
      require("util.reviewqueue").setup({
        resolver = watching and resolver.resolve or nil,
        -- A PR open in a tab is being worked on: nothing is pushed under it.
        hold = resolver.held,
        hand_off = resolver.hand_off,
      })
    end,
  },
}
