# vim_g3-paste-gdoc

Neovim plugin pro vlozeni a vycisteni HTML z Google Docs clipboardu.

## Omezeni

- Windows only
- vyzaduje `node`
- pouziva pribaleny `winclip.exe` pro cteni HTML clipboard formatu

## Struktura

```text
vim_g3-paste-gdoc/
├─ README.md
├─ assets/
│  ├─ clean_gdoc_html.js
│  └─ winclip.exe
└─ lua/
   └─ g3_vim_paste_gdoc/
      └─ init.lua
```

## LazyVim

Do sveho LazyVim configu pridej plugin spec:

```lua
return {
  {
    "G3rz/vim_g3-paste-gdoc",
    config = function()
      require("g3_vim_paste_gdoc").setup()
    end,
  },
}
```

## Pouziti

- `<M-V>` v normal, visual nebo insert mode
- `:G3PasteGDocHtml`

## Konfigurace

```lua
require("g3_vim_paste_gdoc").setup({
  keymap = "<M-V>",
  command = "G3PasteGDocHtml",
})
```

Mapovani nebo command lze vypnout:

```lua
require("g3_vim_paste_gdoc").setup({
  keymap = false,
  command = false,
})
```
