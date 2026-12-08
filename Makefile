begin := \# >>> sbx-kits >>>
end := \# <<< sbx-kits <<<
find_rc = rc="$(RC)"; if [ -z "$$rc" ]; then case "$${SHELL:-}" in *zsh) rc="$$HOME/.zshrc" ;; *) if [ "$$(uname)" = Darwin ]; then rc="$$HOME/.bash_profile"; else rc="$$HOME/.bashrc"; fi ;; esac; fi

.DEFAULT_GOAL := help
.PHONY: help alias unalias network check smoke

help:
	@printf '%s\n' \
	  'make alias     add sbxk to ~/.zshrc or ~/.bashrc (RC=<file> for another), pointing at this checkout' \
	  'make unalias   remove it' \
	  'make network   sbx rules for every sandbox: allow the internet, deny your tailnet, local network and the host' \
	  'make check     tests/kits.sh' \
	  'make smoke     tests/smoke.sh (creates and removes a real sandbox)'

alias: unalias
	@$(find_rc); printf '%s\n' '$(begin)' 'export SBX_KITS="$(CURDIR)"' 'sbxk() { . "$$SBX_KITS/sbxk.sh" && _sbxk "$$@"; }' '$(end)' >>"$$rc" && echo "Added sbxk to $$rc; open a new shell or run: . $$rc"

unalias:
	@$(find_rc); [ ! -f "$$rc" ] || { tmp="$$(mktemp)" && sed '/^# >>> sbx-kits >>>$$/,/^# <<< sbx-kits <<<$$/d' "$$rc" >"$$tmp" && cat "$$tmp" >"$$rc"; rm -f "$$tmp"; }

network:
	sbx policy allow network '**'
	sbx policy deny network '100.64.0.0/10,fd7a:115c:a1e0::/48,**.ts.net'
	sbx policy deny network '10.0.0.0/8,172.16.0.0/12,192.168.0.0/16'
	sbx policy deny network 'localhost,127.0.0.0/8,::1/128'

check:
	tests/kits.sh

smoke:
	tests/smoke.sh
