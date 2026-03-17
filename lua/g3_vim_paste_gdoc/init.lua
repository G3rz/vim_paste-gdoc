local M = {}

local function plugin_root()
  local src = debug.getinfo(1, "S").source
  if src:sub(1, 1) == "@" then
    src = src:sub(2)
  end
  return vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(src)))
end

local function resolve_asset(filename)
  local path = vim.fs.joinpath(plugin_root(), "assets", filename)
  if vim.uv.fs_stat(path) then
    return path, nil
  end
  return nil, { path }
end

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "g3_vim_paste-gdoc" })
end

local function system_with_timeout(cmd, timeout_ms)
  local proc = vim.system(cmd, { text = true })
  local out = proc:wait(timeout_ms or 2500)
  if not out then
    pcall(function()
      proc:kill(9)
    end)
    return nil, "Prikaz schranky vyprsel (timeout)."
  end
  if out.code ~= 0 then
    return nil, (out.stderr and out.stderr ~= "" and out.stderr) or "Prikaz schranky selhal."
  end
  return out.stdout or "", nil
end

local function get_clipboard_html_via_winclip(exe_path)
  if not vim.uv.fs_stat(exe_path) then
    return nil, "winclip.exe nenalezen: " .. exe_path
  end

  local list_raw, list_err = system_with_timeout({ exe_path }, 2500)
  if not list_raw then
    return nil, list_err
  end

  local ok_list, formats = pcall(vim.json.decode, list_raw)
  if not ok_list or type(formats) ~= "table" then
    return nil, "winclip vratil neplatny JSON se seznamem formatu."
  end

  local html_format
  for _, format in ipairs(formats) do
    local name = tostring(format.name or ""):lower()
    local fmt = tostring(format.format or ""):lower()
    if name:find("html", 1, true) or fmt:find("html", 1, true) then
      html_format = format.format
      break
    end
  end

  if not html_format then
    return nil, "winclip: HTML format ve schrance nenalezen."
  end

  local data_raw, data_err = system_with_timeout({ exe_path, tostring(html_format) }, 2500)
  if not data_raw then
    return nil, data_err
  end

  local ok_data, obj = pcall(vim.json.decode, data_raw)
  if not ok_data or type(obj) ~= "table" or type(obj.data) ~= "string" then
    return nil, "winclip vratil neplatna HTML data."
  end

  if obj.data:match("^%s*$") then
    return nil, "Ve schrance neni HTML obsah."
  end

  return obj.data, nil
end

local function get_clipboard_html()
  if vim.fn.has("win32") == 0 and vim.fn.has("win64") == 0 then
    return nil, "Tento plugin zatim podporuje jen Windows (clipboard HTML)."
  end

  local winclip_path, winclip_candidates = resolve_asset("winclip.exe")
  if not winclip_path then
    return nil, "winclip.exe nenalezen. Zkouseno: " .. table.concat(winclip_candidates, " | ")
  end

  local html_winclip, winclip_err = get_clipboard_html_via_winclip(winclip_path)
  if html_winclip then
    return html_winclip, nil
  end

  local shell
  if vim.fn.executable("pwsh") == 1 then
    shell = "pwsh"
  elseif vim.fn.executable("powershell") == 1 then
    shell = "powershell"
  end

  if not shell then
    return nil, "Nenasel jsem pwsh ani powershell."
  end

  local ps_cmd = [[
$ErrorActionPreference = 'Stop'
try {
  $cmd = Get-Command Get-Clipboard -ErrorAction Stop
  if ($cmd.Parameters.ContainsKey('Format')) {
    $html = Get-Clipboard -Format Html -Raw
  } else {
    Add-Type -AssemblyName System.Windows.Forms
    $html = [System.Windows.Forms.Clipboard]::GetData('HTML Format')
  }
} catch {
  Add-Type -AssemblyName System.Windows.Forms
  $html = [System.Windows.Forms.Clipboard]::GetData('HTML Format')
}

if ($null -eq $html) { '' } else { [string]$html }
]]

  local out, ps_err = system_with_timeout({ shell, "-NoProfile", "-NonInteractive", "-Command", ps_cmd }, 2500)
  if not out then
    if winclip_err and winclip_err ~= "" then
      return nil, "Clipboard fallback selhal. winclip: " .. winclip_err .. " | powershell: " .. ps_err
    end
    return nil, ps_err
  end

  if out:match("^%s*$") then
    return nil, "Ve schrance neni HTML obsah."
  end

  return out, nil
end

local function clean_html(raw_html)
  if vim.fn.executable("node") ~= 1 then
    return nil, "Pro cisteni HTML je potreba nainstalovany Node.js (prikaz node)."
  end

  local script, script_candidates = resolve_asset("clean_gdoc_html.js")
  if not script then
    return nil, "clean_gdoc_html.js nenalezen. Zkouseno: " .. table.concat(script_candidates, " | ")
  end

  local out = vim.system({ "node", script }, { stdin = raw_html, text = true }):wait()
  if out.code ~= 0 then
    return nil, (out.stderr and out.stderr ~= "" and out.stderr) or "Cisteni HTML selhalo."
  end

  return out.stdout, nil
end

local function insert_text(text)
  if vim.api.nvim_paste(text, false, -1) then
    return true
  end

  local mode = vim.fn.mode()
  if mode:match("^[vV]") or mode:match("^\22") then
    vim.cmd('normal! "_d')
  end

  local lines = vim.split(text, "\n", { plain = true })
  if #lines > 0 and lines[#lines] == "" then
    table.remove(lines, #lines)
  end
  vim.api.nvim_put(lines, "c", true, true)
  return true
end

function M.paste_clean_html()
  local raw_html, err = get_clipboard_html()
  if not raw_html then
    notify(err, vim.log.levels.WARN)
    return
  end

  local cleaned, clean_err = clean_html(raw_html)
  if not cleaned then
    notify(clean_err, vim.log.levels.ERROR)
    return
  end

  if cleaned == "" or cleaned:match("^%s*$") then
    notify("Po vycisteni nezbyl zadny obsah k vlozeni.", vim.log.levels.WARN)
    return
  end

  insert_text(cleaned)
  notify("HTML obsah byl vlozen a vycisten.", vim.log.levels.INFO)
end

function M.setup(opts)
  opts = opts or {}
  local keymap = opts.keymap
  local command = opts.command

  if keymap ~= false then
    vim.keymap.set({ "n", "x", "i" }, keymap or "<M-V>", function()
      M.paste_clean_html()
    end, { desc = "Vlozit HTML z GDoc" })
  end

  if command ~= false then
    vim.api.nvim_create_user_command(command or "G3PasteGDocHtml", function()
      M.paste_clean_html()
    end, { desc = "Paste cleaned HTML from clipboard" })
  end
end

return M
