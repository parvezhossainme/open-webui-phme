#!/usr/bin/env bash
#
# run.sh — build (if needed) and run Open WebUI locally with Docker Compose.
#
# Usage:
#   ./run.sh              Build the image if missing, start the stack, wait for health
#   ./run.sh build        Force a rebuild of the image, then start the stack
#   ./run.sh stop         Stop the containers (keeps data)
#   ./run.sh down         Stop and remove containers (keeps data volumes)
#   ./run.sh restart      Restart the stack
#   ./run.sh logs         Follow open-webui logs
#   ./run.sh status       Show container status
#
# Environment overrides:
#   OPEN_WEBUI_PORT   Host port for the web UI (default: 3000, from docker-compose.yaml)
#   HEALTH_TIMEOUT    Seconds to wait for /health (default: 300)

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

IMAGE_REPO="ghcr.io/open-webui/open-webui"
IMAGE_TAG="main"
IMAGE="${IMAGE_REPO}:${IMAGE_TAG}"
PORT="${OPEN_WEBUI_PORT:-3000}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-300}"

die() { echo "error: $*" >&2; exit 1; }
info() { echo "==> $*"; }

usage() {
	cat <<EOF
Usage: ./run.sh [command]

Commands:
  (default)   Build the fork's image if it does not exist, start the stack,
              and wait until http://localhost:${PORT}/health responds
  build       Force a rebuild of the image, then start the stack
  stop        Stop the running containers (data is kept)
  down        Stop and remove containers (data volumes are kept)
  restart     Restart the stack
  logs        Follow open-webui logs
  status      Show container status
EOF
}

# --- preflight checks -------------------------------------------------------

command -v docker >/dev/null 2>&1 || die "docker is not installed"
docker info >/dev/null 2>&1 || die "Docker daemon is not running (try: sudo systemctl start docker)"

if docker compose version >/dev/null 2>&1; then
	DC=(docker compose)
elif command -v docker-compose >/dev/null 2>&1; then
	DC=(docker-compose)
else
	die "Docker Compose not found (need 'docker compose' or 'docker-compose')"
fi

# --- helpers ----------------------------------------------------------------

ensure_image() {
	local force_rebuild="$1"

	if [[ "$force_rebuild" == "1" ]] || ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
		if [[ "$force_rebuild" == "1" ]]; then
			info "Rebuilding image from fork source (this takes several minutes)..."
		else
			info "Image $IMAGE not found — building from fork source (this takes several minutes)..."
		fi
		"${DC[@]}" build
	else
		info "Using existing image $IMAGE (run './run.sh build' to rebuild)"
	fi
}

start_stack() {
	ensure_image "$1"

	info "Starting Open WebUI + Ollama containers..."
	"${DC[@]}" up -d

	info "Waiting for Open WebUI at http://localhost:${PORT} ..."
	local i
	for ((i = 1; i <= HEALTH_TIMEOUT; i++)); do
		if curl -sf "http://localhost:${PORT}/health" >/dev/null 2>&1; then
			echo
			echo "Open WebUI is running: http://localhost:${PORT}"
			echo
			echo "Next steps:"
			echo "  1. Open http://localhost:${PORT} and create the admin account"
			echo "  2. To use DeepSeek: Admin Panel -> Settings -> Connections -> OpenAI API"
			echo "     Add URL https://api.deepseek.com/v1 and your DeepSeek API key,"
			echo "     then pick deepseek-chat or deepseek-reasoner in the model selector."
			echo "  3. To use a local model instead:  docker exec -it ollama ollama pull llama3.2"
			echo
			echo "Useful commands:  ./run.sh logs | ./run.sh stop | ./run.sh down"
			exit 0
		fi
		sleep 1
	done

	echo >&2
	echo "error: Open WebUI did not become healthy within ${HEALTH_TIMEOUT}s" >&2
	"${DC[@]}" ps >&2 || true
	"${DC[@]}" logs --tail 50 open-webui >&2 || true
	exit 1
}

# --- command dispatch -------------------------------------------------------

case "${1:-up}" in
	up | start)
		start_stack 0
		;;
	build | rebuild)
		start_stack 1
		;;
	stop)
		info "Stopping containers..."
		"${DC[@]}" stop
		;;
	down)
		info "Removing containers (volumes are kept)..."
		"${DC[@]}" down
		;;
	restart)
		info "Restarting containers..."
		"${DC[@]}" restart
		;;
	logs)
		"${DC[@]}" logs -f open-webui
		;;
	status | ps)
		"${DC[@]}" ps
		;;
	-h | --help | help)
		usage
		;;
	*)
		usage >&2
		exit 1
		;;
esac
