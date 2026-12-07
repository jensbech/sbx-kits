begin := \# >>> sbx-kits >>>
end := \# <<< sbx-kits <<<
rc = $${RC:-$$(case "$${SHELL:-}" in *zsh) echo $$HOME/.zshrc ;; *) echo $$HOME/.bashrc ;; esac)}

.PHONY: alias unalias check smoke

alias: unalias
	@rc="$(rc)"; printf '%s\n' '$(begin)' 'export SBX_KITS="$(CURDIR)"' '. "$$SBX_KITS/sbxk.sh"' '$(end)' >>"$$rc" && echo "Added sbxk to $$rc; open a new shell or run: . $$rc"

unalias:
	@rc="$(rc)"; [ ! -f "$$rc" ] || { sed -i.bak '/^# >>> sbx-kits >>>$$/,/^# <<< sbx-kits <<<$$/d' "$$rc" && rm -f "$$rc.bak"; }

check:
	tests/kits.sh

smoke:
	tests/smoke.sh
