#!/bin/bash
# 后台启动全部 Go 微服务
# 用法: bash go-services/start-all.sh [stop|restart]
# 依赖: Nacos(8848) MySQL(3306) Redis(6379) 已就绪

cd "$(dirname "$0")/.."
PROJECT_ROOT="$(pwd)"
GO_DIR="${PROJECT_ROOT}/go-services"
BIN_DIR="${GO_DIR}/bin"
LOG_DIR="${PROJECT_ROOT}/logs/go-services"
PID_DIR="${LOG_DIR}/pid"
mkdir -p "${LOG_DIR}" "${PID_DIR}"

# 服务列表: 名称:端口
SERVICES=(
  "auth:8082"
  "upms:8083"
  "production:8084"
  "material:8085"
  "warehouse:8086"
  "purchase:8087"
  "business:8088"
  "admin:8089"
  "notification:8090"
  "integration:8091"
  "supplier:8092"
  "gateway:8080"
)

# 公共环境变量（本地开发环境）
# 本地环境变量：优先读取同目录 .env.dev（从 .env.dev.example 复制）
if [ -f "${GO_DIR}/.env.dev" ]; then
  set -a
  # shellcheck disable=SC1091
  . "${GO_DIR}/.env.dev"
  set +a
fi
COMMON_ENV="APP_ENV=${APP_ENV:-development} DB_HOST=${DB_HOST:-127.0.0.1} DB_PORT=${DB_PORT:-3306} DB_USERNAME=${DB_USERNAME:-root} DB_PASSWORD=${DB_PASSWORD:-} DB_NAME=${DB_NAME:-snowflake_erp} REDIS_HOST=${REDIS_HOST:-127.0.0.1} REDIS_PORT=${REDIS_PORT:-6379} REDIS_PASSWORD=${REDIS_PASSWORD:-} NACOS_HOST=${NACOS_HOST:-127.0.0.1} NACOS_PORT=${NACOS_PORT:-8848} NACOS_NAMESPACE=${NACOS_NAMESPACE:-} JWT_SECRET=${JWT_SECRET:-change-me-in-production} OSS_ENDPOINT=${OSS_ENDPOINT:-} OSS_BUCKET=${OSS_BUCKET:-} OSS_BUCKET_URL=${OSS_BUCKET_URL:-} OSS_ACCESS_KEY=${OSS_ACCESS_KEY:-} OSS_ACCESS_SECRET=${OSS_ACCESS_SECRET:-} OSS_REGION=${OSS_REGION:-cn-beijing}"

stop_all() {
  echo ">>> 停止所有 Go 服务..."
  for entry in "${SERVICES[@]}"; do
    name="${entry%%:*}"
    pid_file="${PID_DIR}/${name}.pid"
    if [ -f "${pid_file}" ]; then
      pid=$(cat "${pid_file}")
      if kill -0 "${pid}" 2>/dev/null; then
        kill "${pid}" 2>/dev/null
        echo "  已停止: ${name} (PID=${pid})"
      fi
      rm -f "${pid_file}"
    fi
  done
  sleep 1
  echo ">>> 全部 Go 服务已停止"
}

start_one() {
  local name="$1"
  local port="$2"
  local bin="${BIN_DIR}/${name}"
  local log_file="${LOG_DIR}/${name}.log"
  local pid_file="${PID_DIR}/${name}.pid"

  if [ ! -f "${bin}" ]; then
    echo "  [${name}] 错误: 二进制不存在 -> ${bin}"
    return 1
  fi

  if [ -f "${pid_file}" ]; then
    local old_pid
    old_pid=$(cat "${pid_file}")
    if kill -0 "${old_pid}" 2>/dev/null; then
      echo "  [${name}] 已在运行 (PID=${old_pid})，跳过"
      return 0
    fi
    rm -f "${pid_file}"
  fi

  echo "  [${name}] 启动中 (port=${port})..."
  # shellcheck disable=SC2086
  env APP_NAME="snowflake-${name}" SERVER_PORT="${port}" ${COMMON_ENV} \
    nohup "${bin}" >> "${log_file}" 2>&1 &
  echo $! > "${pid_file}"
}

start_all() {
  echo "=========================================="
  echo "  Go 微服务集群启动 (${#SERVICES[@]} 个服务)"
  echo "=========================================="
  for entry in "${SERVICES[@]}"; do
    start_one "${entry%%:*}" "${entry##*:}"
  done
  echo ""
  echo ">>> 全部启动指令已下发，日志目录: ${LOG_DIR}"
}

case "$1" in
  stop)
    stop_all
    ;;
  restart)
    stop_all
    sleep 1
    start_all
    ;;
  *)
    start_all
    ;;
esac
