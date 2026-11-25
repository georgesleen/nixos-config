# Language servers, formatters, and linters used by Helix and VSCode.

{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    # nix
    nil
    nixfmt

    # c/c++
    clang-tools
    cmake-language-server

    # python
    ruff
    black
    pyright
    # pylsp is in the dev.nix interpreter, so it can resolve those packages.

    # javascript/typescript
    typescript
    typescript-language-server

    # web (css/html/json)
    vscode-langservers-extracted

    # lua
    lua-language-server

    # yaml
    yaml-language-server

    # verilog
    svls
    verible

    # typst
    tinymist
    typstyle

    # bash
    bash-language-server

    # tex/latex
    texlab

    # docker
    dockerfile-language-server
    docker-compose-language-service

    # markdown
    marksman
    mpls
    prettier

    # openscad
    openscad-lsp

    # perl
    perlnavigator

    # php
    intelephense

    # vhdl
    vhdl-ls

    # zig
    zls

    # toml
    taplo

    # spell checking
    harper
  ];
  imports = [ ./rust.nix ];
}
