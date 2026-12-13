#!/usr/bin/env bash
# MinIO 桶初始化 + 读写路径验证（测试机/生产机各执行一次，幂等可重跑）
#
# 做四件事：
#   1. 建桶（默认 erppublic）
#   2. 放开匿名只读 —— 只给 GetObject，不用 `mc anonymous set download`，
#      那条会连 ListBucket 一起开放，等于把全部附件名（含合同附件）交给公网一次性拖走。
#      本形态下上传返回的地址就是最终展示地址，所以这一步不做，图片就是 403。
#   3. 塞一个探针对象，把 READ_BASES 里每个「客户端实际用的读前缀」都真读一遍：
#      端口/DNS → nginx location → proxy_pass 保不保留路径前缀 → MinIO 桶策略。
#      这一串里任何一环写错，表现都是「上传成功但图片打不开」，事后极难归因，所以部署时就验掉。
#   4. 回显该写进 file_storage_config 的字段值
#
# 读前缀有两种形态，按环境选（可同时验多个）：
#   开发 / 测试：IP 形式   http://127.0.0.1:9000   —— 直连 S3 端口，不经 nginx，要放行 9000
#   线上       ：域名形式  https://www.example.com    —— 经 swag 的 location /<bucket>/，只放行 80/443
#
# 前置：
#   - docker compose -p erp up -d minio swag 已起来，本目录 .env 已配 root 凭证
#   - 域名形态时 swag 证书已签出（首次可能几十秒，没签好会连不上 443），
#     且 site-confs/www.example.com.subdomain.conf 里有 location /<bucket>/
#
# 用法：cd deploy/docker && bash setup-minio.sh
#   临时改验证目标：READ_BASES="http://127.0.0.1:9000 https://www.example.com" bash setup-minio.sh
#   配置优先级：命令行环境变量 > 本目录 .env > 脚本内默认值
set -euo pipefail
cd "$(dirname "$0")"

if [[ ! -f .env ]]; then
  echo "✗ 缺 $PWD/.env —— 先 cp .env.example .env 并填 MINIO_ROOT_USER / MINIO_ROOT_PASSWORD"
  exit 1
fi
# shellcheck source=.env
source ./.env

# 先取 .env，再补默认值，所以命令行传入的值优先级最高
BUCKET="${BUCKET:-erppublic}"
# 写路径：Go 服务到 MinIO 的地址，host 网络下就是回环，不需要对外
S3_ENDPOINT="${S3_ENDPOINT:-http://127.0.0.1:9000}"
# 读路径：客户端（浏览器 / APP）实际访问的前缀，逐个验证。
# 必须与打算写进 file_storage_config.bucket_url 的值完全一致 —— 这里验的就是那个地址能不能读通。
READ_BASES="${READ_BASES:-http://127.0.0.1:9000 https://www.example.com}"
# mc 与 server 版本不必严格对齐（走的是 S3 API）；Docker Hub 拉不动时
# 换 MC_IMAGE=quay.io/minio/mc:latest
MC_IMAGE="${MC_IMAGE:-minio/mc:latest}"

if [[ -z "${MINIO_ROOT_USER:-}" || -z "${MINIO_ROOT_PASSWORD:-}" ]]; then
  echo "✗ .env 里 MINIO_ROOT_USER / MINIO_ROOT_PASSWORD 有空值"
  exit 1
fi

# 凭证通过 MC_HOST_<alias> 环境变量传给容器，不出现在 ps 和 shell 历史里
export MC_HOST_erp="${S3_ENDPOINT%%://*}://${MINIO_ROOT_USER}:${MINIO_ROOT_PASSWORD}@${S3_ENDPOINT#*://}"

POLICY_FILE="$PWD/.minio-anon-policy.json"
PROBE_FILE="$PWD/.minio-probe.txt"
trap 'rm -f "$POLICY_FILE" "$PROBE_FILE"' EXIT

# 匿名只读策略：只给 GetObject，不给 ListBucket
cat > "$POLICY_FILE" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "AWS": ["*"] },
      "Action": ["s3:GetObject"],
      "Resource": ["arn:aws:s3:::${BUCKET}/*"]
    }
  ]
}
EOF

echo "→ 建桶并设匿名只读策略（bucket=${BUCKET}）"
# --entrypoint /bin/sh 是必需的：mc 镜像的默认入口点就是 mc 本身，
# 直接 docker run ... mc sh -c "..." 会报 "sh is not a recognized command"
docker run --rm --network host \
  -e MC_HOST_erp \
  -v "$POLICY_FILE:/tmp/policy.json:ro" \
  --entrypoint /bin/sh \
  "$MC_IMAGE" -c "
    mc mb --ignore-existing erp/${BUCKET} &&
    mc anonymous set-json /tmp/policy.json erp/${BUCKET} &&
    echo '  当前匿名策略:' && mc anonymous get erp/${BUCKET}
  "

PROBE_KEY="probe/$(date +%s)-$RANDOM.txt"
printf 'minio-probe-ok\n' > "$PROBE_FILE"
docker run --rm --network host \
  -e MC_HOST_erp \
  -v "$PROBE_FILE:/tmp/probe.txt:ro" \
  --entrypoint /bin/sh \
  "$MC_IMAGE" -c "mc cp /tmp/probe.txt erp/${BUCKET}/${PROBE_KEY} >/dev/null && echo '  已放入探针对象 ${PROBE_KEY}'"

FAILED=0
echo "→ 逐个验证读前缀（这些值就是要填进 bucket_url 的）"
for base in $READ_BASES; do
  base="${base%/}"
  read_url="${base}/${BUCKET}/${PROBE_KEY}"
  printf '  %-40s ' "$base"
  body=$(curl -fsS --max-time 30 "$read_url" 2>/dev/null) && got="${body}" || got=""
  if [[ "$got" == "minio-probe-ok" ]]; then
    echo "✓ 可读"
  else
    # 把状态码打出来才好归因：000 = 端口不通/DNS 不解析，403 = 桶策略没放开，404 = 指错了服务或路径前缀被吃掉
    code=$(curl -s -o /dev/null --max-time 30 -w '%{http_code}' "$read_url" 2>/dev/null || echo 000)
    echo "✗ 读不通（HTTP $code）"
    case "$code" in
      403) echo "      → 桶匿名策略没放开，重跑本脚本；或 nginx 那层先拒了（查 location 是否命中）" ;;
      404) echo "      → 确认这个前缀指向 MinIO 的 S3 端口（9000）而不是控制台（9001）；域名形态确认 location /${BUCKET}/ 已生效" ;;
      000) echo "      → 端口不通：安全组/防火墙没放行，或证书/域名解析问题" ;;
      *)   echo "      → 非预期，核对前缀指向的是不是 MinIO S3 API" ;;
    esac
    FAILED=$((FAILED + 1))
  fi

  # 匿名列举必须被拒：对象名读得到、但列不出清单，才是这里要的「可读」范围
  list_code=$(curl -s -o /dev/null --max-time 20 -w '%{http_code}' "${base}/${BUCKET}/?list-type=2" 2>/dev/null || echo 000)
  if [[ "$list_code" == "403" ]]; then
    printf '  %-40s ✓ 匿名列举被拒（403）\n' ""
  else
    printf '  %-40s ✗ 匿名列举返回 %s（期望 403）—— 附件清单可能被公网拖走\n' "" "$list_code"
    FAILED=$((FAILED + 1))
  fi
done

docker run --rm --network host \
  -e MC_HOST_erp \
  --entrypoint /bin/sh \
  "$MC_IMAGE" -c "mc rm erp/${BUCKET}/${PROBE_KEY} >/dev/null && echo '  探针对象已清理'"

cat <<EOF

→ file_storage_config 建议填值（现在也可以直接在 PC「系统管理 / 文件存储」页面填，改完约 60 秒生效）：
    provider       = minio
    endpoint       = ${S3_ENDPOINT}     ← 写路径，服务端到 MinIO，host 网络下用回环即可
    bucket         = ${BUCKET}
    bucket_url     = <按环境从上面验证通过的读前缀里选一个>
                      开发/测试用 IP 形式（如 http://127.0.0.1:9000）
                      线上用域名形式（如 https://www.example.com）
                    两个都不要带桶名；协议必须写全（IP 写 http，域名写 https）
    access_key     = <服务账号或 root 的 AK>
    access_secret  = <对应的 SK>
    region         = 可留空；填 us-east-1 能省掉 minio-go 的一次 GetBucketLocation 查询
    enabled        = '1'（同时把 aliyun-oss 那行置 '0'）

  gateway 每 60 秒重读一次配置，改完不用重启；日志出现
  "[Uploader] 文件上传使用: minio" 即表示已切过去。
  最后用 PC 上传一张合同附件（或 curl 走 /api/upload/image）验写路径，
  再把返回的地址贴到浏览器里打开一次。
EOF

if [[ "$FAILED" -gt 0 ]]; then
  echo "✗ 有 ${FAILED} 项验证没通过，先别启用该配置（页面「启用」会探桶，探不通也会拒）"
  exit 1
fi
echo "✓ 全部读前缀验证通过"
