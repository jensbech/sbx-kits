begin := \# >>> sbx-kits >>>
end := \# <<< sbx-kits <<<
find_rc = rc="$(RC)"; if [ -z "$$rc" ]; then case "$${SHELL:-}" in *zsh) rc="$$HOME/.zshrc" ;; *) rc="$$HOME/.bashrc" ;; esac; fi

.DEFAULT_GOAL := help
.PHONY: help alias unalias check smoke

help:
	@printf '%s\n' \
	  'make alias     add sbxk to ~/.zshrc or ~/.bashrc (RC=<file> for another), pointing at this checkout' \
	  'make unalias   remove it' \
	  'make check     tests/kits.sh' \
	  'make smoke     tests/smoke.sh (creates and removes a real sandbox)'

alias: unalias
	@$(find_rc); printf '%s\n' '$(begin)' 'export SBX_KITS="$(CURDIR)"' 'sbxk() { . "$$SBX_KITS/sbxk.sh" && _sbxk "$$@"; }' '$(end)' >>"$$rc" && echo "Added sbxk to $$rc; open a new shell or run: . $$rc"

unalias:
	@$(find_rc); [ ! -f "$$rc" ] || { tmp="$$(mktemp)" && sed '/^# >>> sbx-kits >>>$$/,/^# <<< sbx-kits <<<$$/d' "$$rc" >"$$tmp" && cat "$$tmp" >"$$rc"; rm -f "$$tmp"; }

check:
	tests/kits.sh

smoke:
	tests/smoke.sh
