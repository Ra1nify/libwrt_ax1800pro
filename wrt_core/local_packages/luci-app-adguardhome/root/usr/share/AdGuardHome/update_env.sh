#!/bin/sh
# Shared normalization for the update proxy and GitHub mirror settings.
# Sourced by update_core.sh; tests/test_update_env.sh exercises it.

# Print the proxy URL when it is usable, otherwise return 1 with no output.
normalize_update_proxy() {
	local proxy="$1"
	case "$proxy" in
		http://?*|https://?*|socks5://?*|socks5h://?*) ;;
		*) return 1 ;;
	esac
	case "$proxy" in
		*[[:space:]]*|*\'*|*\"*) return 1 ;;
	esac
	printf '%s\n' "$proxy"
}

# Print the effective mirror host.  Empty output means "connect to GitHub
# directly".
normalize_update_mirror() {
	local mirror="$1"
	case "$mirror" in
		''|*[!A-Za-z0-9.-]*) mirror="" ;;
	esac
	printf '%s\n' "$mirror"
}

github_base_url() {
	if [ -n "$1" ]; then
		printf 'https://%s/https://github.com\n' "$1"
	else
		printf 'https://github.com\n'
	fi
}

github_api_base_url() {
	if [ -n "$1" ]; then
		printf 'https://%s/https://api.github.com\n' "$1"
	else
		printf 'https://api.github.com\n'
	fi
}
