MKSHELL=sh

updaters=\
	./pkgs/blood/update.rc \
	./pkgs/blood-tools/update.rc \
	./pkgs/celld/update.rc \
	./pkgs/deslop-please/update.rc \
	./pkgs/dir2opds/update.rc \
	./pkgs/fx/update.rc \
	./pkgs/goose/update.rc \
	./pkgs/goose-lsp/update.rc \
	./pkgs/janet-lsp/update.rc \
	./pkgs/mcp-victorialogs/update.rc \
	./pkgs/mcp-victoriatraces/update.rc \
	./pkgs/mr-boxington/update.rc \
	./pkgs/noalloc/update.rc \
	./pkgs/rcsh-language-server/update.rc \
	./pkgs/rea/update.rc \
	./pkgs/rust-glancer/update.rc \
	./pkgs/tree-sitter-mk/update.rc \
	./pkgs/tree-sitter-rcsh/update.rc \
	./pkgs/opencode-v2/update.rc \
	./pkgs/provenance/update.rc \
	./pkgs/rc2/update.rc \
	./pkgs/tranquil-pds/update.rc \
	./pkgs/gufo/update.rc

update:V:
	# Wait for each job so an updater failure also fails mk.
	pids=
	for updater in $updaters; do
		"$updater" &
		pids="$pids $!"
	done
	failed=0
	for pid in $pids; do
		wait "$pid" || failed=1
	done
	exit "$failed"
