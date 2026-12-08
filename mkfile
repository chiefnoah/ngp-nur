MKSHELL=rc

update:V:
	./pkgs/blood/update.rc &
	./pkgs/blood-tools/update.rc &
	./pkgs/celld/update.rc &
	./pkgs/dir2opds/update.rc &
	./pkgs/fx/update.rc &
	./pkgs/goose/update.rc &
	./pkgs/goose-lsp/update.rc &
	./pkgs/janet-lsp/update.rc &
	./pkgs/mcp-victorialogs/update.rc &
	./pkgs/mcp-victoriatraces/update.rc &
	./pkgs/rcsh-language-server/update.rc &
	./pkgs/rea/update.rc &
	./pkgs/rust-glancer/update.rc &
	./pkgs/tree-sitter-mk/update.rc &
	./pkgs/tree-sitter-rcsh/update.rc &
	./pkgs/opencode-v2/update.rc &
	./pkgs/provenance/update.rc &
	./pkgs/rc2/update.rc &
	./pkgs/tranquil-pds/update.rc &
	wait
	./pkgs/gufo/update.rc
