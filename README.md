# end4-conf

Fork de [devinty/end4-nixos](https://github.com/devinty/end4-nixos) adaptado para usar apenas o shell **end4-pC** (`pctrade/end4-pC`) em **NixOS unstable** com **Niri**, sem sobrescrever dotfiles do Hyprland ou do Ambxst.

## Uso

Adicione como input no seu `flake.nix`:

```nix
end4-conf = {
  url = "github:joaoferraz4986-dot/end4-conf";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

No módulo NixOS:

```nix
imports = [ inputs.end4-conf.nixosModules.default ];

programs.end4 = {
  enable = true;
  users = [ "livara" ];
};
```

No Home Manager (`homeModules.default` ou `homeManagerModules.default`):

```nix
imports = [ inputs.end4-conf.homeModules.default ];

programs.end4 = {
  enable = true;
  installDotfiles = true;
  updateCommand = "cd ~/.config/nix-conf && ./install.sh";
};
```

## O que este fork instala

- Apenas `~/.config/quickshell/end4-pC` (quando ausente; use `end4-install --force` para atualizar).
- Cria `~/.config/illogical-impulse` e `~/.local/state/quickshell/user/generated`.
- Não copia arquivos de Hyprland, fish, kitty, foot, fuzzel, mpv, zsh ou portais.
- Expõe os helpers `end4-run`, `livara-start-end4`, `end4-ctl`, `end4-install`, `end4-update` e `end4-setup-python`.
- `GSETTINGS_SCHEMA_DIR` fica isolado dentro do wrapper `end4-run`, sem poluir a sessão global.

## Atalhos / IPC

Use `end4-ctl <target> <method>` para chamar handlers do `end4-pC`:

- `end4-ctl search toggle` — launcher / overview
- `end4-ctl search clipboardToggle` — histórico de clipboard
- `end4-ctl region screenshot` — captura de região
- `end4-ctl region search` — busca visual (Lens)
- `end4-ctl wallpaperSelector toggle` — seletor de wallpaper
- `end4-ctl settings toggle` — configurações do shell
- `end4-ctl session toggle` — menu de sessão
- `end4-ctl screenTranslator translate` — tradutor de tela

## Ambiente Python (opcional)

Alguns recursos do `end4-pC` (ex. `kde-material-you-colors`) usam o venv gerenciado em `~/.local/state/quickshell/.venv`:

```bash
end4-setup-python
```

## Validação

```bash
nix flake check --no-update-lock-file
```

## Créditos e licença

Baseado em [devinty/end4-nixos](https://github.com/devinty/end4-nixos) e [pctrade/end4-pC](https://github.com/pctrade/end4-pC). Licença GPL-3.0.
