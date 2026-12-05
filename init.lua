-- Neovim Configuration

-- Basic Options
vim.opt.compatible = false -- No vi compatibility (default in Neovim)
vim.opt.hidden = true -- Allow hidden buffers
vim.opt.autoindent = true -- Copy indent from previous line
vim.opt.expandtab = true -- Use spaces instead of tabs
vim.opt.tabstop = 4 -- 4 spaces per tab
vim.opt.shiftwidth = 4 -- 4 spaces for indentation
vim.opt.hlsearch = false -- No search highlighting
vim.opt.textwidth = 80 -- 80 characters per line
vim.opt.formatoptions = 'cq' -- Only auto-wrap comments and use 'gq'
if vim.fn.executable('rg') == 1 then
  vim.opt.grepprg = 'rg --vimgrep --smart-case'
end

-- Disable syntax and filetype features
vim.cmd('syntax off')
vim.cmd('filetype off')
vim.cmd('filetype indent off')

-- Note: fzf-lua automatically uses ripgrep for live_grep if available

-- Python host configuration
-- Use dedicated virtual environment for Neovim
local venv_python = vim.fn.stdpath('config') .. '/venv/bin/python'
if vim.fn.executable(venv_python) == 1 then
  vim.g.python3_host_prog = venv_python
end

-- Package Manager Setup (lazy.nvim)
local lazypath = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    'git',
    'clone',
    '--filter=blob:none',
    'https://github.com/folke/lazy.nvim.git',
    '--branch=stable',
    lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

-- Plugin Configuration
require('lazy').setup({
  {
    'ibhagwan/fzf-lua',
    config = function()
      require('fzf-lua').setup({
        defaults = {
          keymap = {
            fzf = {
              -- Ctrl+Q to select all items and accept (works in all pickers)
              ['ctrl-q'] = 'select-all+accept',
            },
          },
        },
        files = {
          -- Use fd to find files, including in submodules
          cmd = 'fd --type f --hidden --follow --exclude .git',
        },
        git = {
          files = {
            -- Include submodules in git files search
            cmd = 'git ls-files --recurse-submodules',
          },
        },
        grep = {
          -- Use rg with submodule support
          rg_opts = '--column --line-number --no-heading --color=always --smart-case --max-columns=4096 --hidden --follow',
          actions = {
            -- Ctrl+Q in live_grep sends all results to quickfix window
            ['ctrl-q'] = {
              fn = require('fzf-lua').actions.file_sel_to_qf,
              prefix = 'select-all',
            },
          },
        },
      })
    end,
  },
  {
    'folke/flash.nvim',
    event = 'VeryLazy',
    opts = {
      modes = {
        search = {
          enabled = true,
        },
        char = {
          enabled = false,
        },
      },
    },
  },
  {
    'manugoyal/githubify',
    config = function()
      require('githubify').setup()
    end,
  },
  'neovim/nvim-lspconfig',
  'nvim-lua/plenary.nvim',
  {
    'sindrets/diffview.nvim',
    dependencies = { 'nvim-lua/plenary.nvim' },
    opts = { use_icons = false },
  },
  {
    dir = vim.fn.stdpath('config') .. '/plugins/gh-pr',
    config = function()
      require('gh-pr').setup()
    end,
  },
})

-- Commands

vim.api.nvim_create_user_command('ProjectProfiles', function()
  vim.cmd.edit(require('project_profiles').path)
end, { desc = 'Edit machine-local project tag assignments' })

-- Open Diffview for the current PR (from merge-base to HEAD)
vim.api.nvim_create_user_command('DiffviewPR', function()
  local base_branch = vim.fn.system('gh pr view --json baseRefName -q .baseRefName')
  if vim.v.shell_error ~= 0 then
    vim.notify('Failed to get PR base branch: ' .. base_branch, vim.log.levels.ERROR)
    return
  end
  base_branch = vim.trim(base_branch)

  local merge_base = vim.fn.system('git merge-base origin/' .. base_branch .. ' HEAD')
  if vim.v.shell_error ~= 0 then
    vim.notify('Failed to get merge-base: ' .. merge_base, vim.log.levels.ERROR)
    return
  end
  merge_base = vim.trim(merge_base)

  vim.cmd('DiffviewOpen ' .. merge_base)
end, { desc = 'Open Diffview for current PR changes' })

-- Key Mappings

-- GitHub PR mappings
vim.keymap.set('n', '<leader>ghc', '<cmd>GHPRComments<cr>', { desc = 'Load GitHub PR comments' })
vim.keymap.set('n', '<leader>gha', '<cmd>GHPRCommentAdd<cr>', { desc = 'Add PR comment at cursor' })
vim.keymap.set('n', '<leader>ghr', '<cmd>GHPRReview<cr>', { desc = 'Start PR diff review' })
vim.keymap.set('n', '<leader>ghn', '<cmd>GHPRNextFile<cr>', { desc = 'Next file in PR review' })
vim.keymap.set('n', '<leader>ghp', '<cmd>GHPRPrevFile<cr>', { desc = 'Previous file in PR review' })
vim.keymap.set('n', '<leader>gh.', '<cmd>GHPRReloadFile<cr>', { desc = 'Reload current file diff' })
vim.keymap.set('n', '<leader>gh]', '<cmd>GHPRNextComment<cr>', { desc = 'Next PR comment' })
vim.keymap.set('n', '<leader>gh[', '<cmd>GHPRPrevComment<cr>', { desc = 'Previous PR comment' })

-- Diffview mappings
vim.keymap.set('n', '<leader>do', '<cmd>DiffviewOpen HEAD<cr>', { desc = 'Open Diffview against HEAD' })
vim.keymap.set('n', '<leader>dc', '<cmd>DiffviewClose<cr>', { desc = 'Close Diffview' })
vim.keymap.set('n', '<leader>df', '<cmd>DiffviewFocusFiles<cr>', { desc = 'Focus Diffview files' })
vim.keymap.set('n', '<leader>d.', function()
  local view = require('diffview.lib').get_current_view()
  if not view then
    vim.notify('No Diffview open in this tab', vim.log.levels.INFO)
    return
  end

  local pivot = require('diffview.utils').tabpage_list_normal_wins(view.tabpage)[1]
  vim.api.nvim_set_current_win(pivot)
  vim.cmd('silent hide only')

  if view.files then
    local default_layout = view.get_default_layout()
    local merge_layout = view.get_default_merge_layout()
    for _, file in view.files:iter() do
      local layout = file.kind == 'conflicting' and merge_layout or default_layout
      if file.layout.class ~= layout then
        file:convert_layout(layout)
      end
    end

    local file = view.panel.cur_file
    if file and file.layout.class ~= view.cur_layout.class then
      view:use_layout(file.layout)
    end
  end

  view.cur_layout:recover(pivot)
  view.panel:open()
  vim.cmd.DiffviewRefresh()
end, { desc = 'Refresh Diffview and restore layout' })
vim.keymap.set('n', '<leader>dn', function()
  require('diffview.actions').select_next_entry()
end, { desc = 'Next file in Diffview' })
vim.keymap.set('n', '<leader>dp', function()
  require('diffview.actions').select_prev_entry()
end, { desc = 'Previous file in Diffview' })

local function navigate_review_file(direction)
  if require('diffview.lib').get_current_view() then
    require('diffview.actions')['select_' .. direction .. '_entry']()
    return
  end

  local gh_pr = require('gh-pr')
  local file_list_win = gh_pr.state.file_list_win
  if
    file_list_win
    and vim.api.nvim_win_is_valid(file_list_win)
    and vim.api.nvim_win_get_tabpage(file_list_win) == vim.api.nvim_get_current_tabpage()
  then
    gh_pr[direction .. '_file']()
    return
  end

  vim.notify('No review open in this tab', vim.log.levels.INFO)
end

vim.keymap.set('n', '<Space>j', function()
  navigate_review_file('next')
end, { desc = 'Next file in current review' })
vim.keymap.set('n', '<Space>k', function()
  navigate_review_file('prev')
end, { desc = 'Previous file in current review' })

-- fzf-lua mappings
vim.keymap.set('n', '<leader>ff', '<cmd>FzfLua files<cr>', { desc = 'Find files' })
vim.keymap.set('n', '<leader>fg', '<cmd>FzfLua git_files<cr>', { desc = 'Find git files' })
vim.keymap.set('n', '<leader>fb', '<cmd>FzfLua buffers<cr>', { desc = 'Find buffers' })
vim.keymap.set('n', '<leader>fl', '<cmd>FzfLua live_grep<cr>', { desc = 'Live grep' })
vim.keymap.set('n', '<leader>fw', '<cmd>FzfLua grep_cword<cr>', { desc = 'Grep word under cursor' })

-- File explorer
vim.keymap.set('n', '-', '<cmd>Explore<cr>', { desc = 'Open netrw' })

-- Copy filepath to register (use with "x<leader>cp to copy to register x)
vim.keymap.set('n', '<leader>cp', function()
  local filepath = vim.fn.expand('%')
  local reg = vim.v.register
  vim.fn.setreg(reg, filepath)
  print('Copied to register ' .. reg .. ': ' .. filepath)
end, { desc = 'Copy filepath to register' })

-- Copy filepath:line to register (use with "x<leader>cl to copy to register x)
vim.keymap.set('n', '<leader>cl', function()
  local filepath = vim.fn.expand('%')
  local line = vim.fn.line('.')
  local location = filepath .. ':' .. line
  local reg = vim.v.register
  vim.fn.setreg(reg, location)
  print('Copied to register ' .. reg .. ': ' .. location)
end, { desc = 'Copy filepath:line to register' })

-- Netrw Configuration
vim.g.netrw_sort_sequence = '*' -- Lexicographic sorting

-- Disable LSP semantic highlights
for _, group in ipairs(vim.fn.getcompletion('@lsp', 'highlight')) do
  vim.api.nvim_set_hl(0, group, {})
end

-- LSP Configuration

local function tsc_source_definition()
  local client = vim.lsp.get_clients({ bufnr = 0, name = 'tsc' })[1]
  if not client then
    vim.notify('tsc is not attached to this buffer', vim.log.levels.WARN)
    return
  end

  local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
  client:request('custom/textDocument/sourceDefinition', params, function(err, result)
    if err then
      vim.notify(
        'tsc source definition failed: ' .. (err.message or vim.inspect(err)),
        vim.log.levels.ERROR
      )
      return
    end

    local locations = result and (vim.islist(result) and result or { result }) or {}
    if #locations == 0 then
      vim.notify('No source definition found', vim.log.levels.INFO)
      return
    end

    if #locations == 1 then
      vim.lsp.util.show_document(
        locations[1],
        client.offset_encoding,
        { focus = true, reuse_win = true }
      )
      return
    end

    local items = vim.lsp.util.locations_to_items(locations, client.offset_encoding)
    vim.fn.setqflist({}, ' ', { title = 'Source Definitions', items = items })
    vim.cmd('botright copen')
  end, 0)
end

-- LSP attach configuration
vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('UserLspConfig', {}),
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)

    -- Enable completion triggered by <c-x><c-o>
    vim.bo[ev.buf].omnifunc = 'v:lua.vim.lsp.omnifunc'

    -- Disable LSP formatting for gq
    vim.bo[ev.buf].formatexpr = nil

    -- Buffer local mappings
    local opts = { buffer = ev.buf }
    vim.keymap.set('n', 'gd', vim.lsp.buf.definition, opts)
    vim.keymap.set('n', 'gt', vim.lsp.buf.type_definition, opts)
    vim.keymap.set('n', 'gi', vim.lsp.buf.implementation, opts)
    vim.keymap.set('n', 'gD', vim.lsp.buf.declaration, opts)
    vim.keymap.set({ 'n', 'v' }, '<leader>ca', vim.lsp.buf.code_action, opts)
    vim.keymap.set('n', 'gr', vim.lsp.buf.references, opts)

    if client and client.name == 'tsc' then
      vim.keymap.set('n', 'gs', tsc_source_definition, {
        buffer = ev.buf,
        desc = 'Go to Source Definition',
      })
    end
  end,
})

-- Language server configurations

-- Python
vim.lsp.enable('ty')
vim.lsp.config.ty = {}

-- Rust
local rust_analyzer_before_init = vim.lsp.config.rust_analyzer.before_init
vim.lsp.enable('rust_analyzer')
vim.lsp.config.rust_analyzer = {
  before_init = function(params, config)
    -- Reset preset settings when restarting after a registry edit.
    config.settings['rust-analyzer'] =
      vim.deepcopy(vim.lsp.config.rust_analyzer.settings['rust-analyzer'])
    require('project_profiles').apply(config)
    if rust_analyzer_before_init then
      rust_analyzer_before_init(params, config)
    end
  end,
  settings = {
    ['rust-analyzer'] = {
      check = {
        command = 'clippy',
      },
      cargo = {
        allFeatures = false,
        allTargets = false,
      },
    },
  },
}

-- TypeScript/JavaScript
vim.lsp.config('tsc', {
  cmd = { 'tsc', '--lsp', '--stdio' },
})
vim.lsp.enable('tsc')
