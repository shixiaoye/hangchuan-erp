.PHONY: build-all build-auth build-upms build-production build-material
.PHONY: build-warehouse build-purchase build-business build-admin
.PHONY: build-notification build-integration build-gateway build-supplier build-deploy
.PHONY: docker-all docker-auth docker-upms docker-production docker-material
.PHONY: docker-warehouse docker-purchase docker-business docker-admin
.PHONY: docker-notification docker-integration docker-gateway docker-supplier
.PHONY: run-all run-auth run-upms run-production run-material
.PHONY: run-warehouse run-purchase run-business run-admin
.PHONY: run-notification run-integration run-gateway run-supplier
.PHONY: clean proto test help

GO      = go
CGO     = CGO_ENABLED=0
GOOS    = linux
GOARCH  = amd64
LDFLAGS = -ldflags="-s -w"
GOPROXY = https://goproxy.cn,direct
BINDIR  = bin
CMDDIR  = cmd
# 部署镜像里的二进制不在 bin/，而在下面这个目录（deploy/docker/Dockerfile.* 就是 COPY 它）。
DEPLOYDIR = deploy/docker/bin
# 12 个可执行入口（supplier 以前漏在 Makefile 外，但部署包里有它，必须保持同清单）
SERVICES = auth upms production material warehouse purchase business admin notification integration gateway supplier

# ======================== 构建所有服务 ========================
# 注：build-all 产出的是本机平台二进制（给 run-* 用）。
# GOOS/GOARCH 以前只是定义了、没有任何 recipe 引用它，所以它从来不是交叉编译。
# Docker 部署用的二进制请用 build-deploy。

build-all: build-auth build-upms build-production build-material \
           build-warehouse build-purchase build-business build-admin \
           build-notification build-integration build-gateway build-supplier

define build-service
$(GO) build -o $(BINDIR)/$(1) $(CMDDIR)/$(1)/main.go
endef

build-auth:
	cd $(CMDDIR)/auth && $(GO) build -o ../../$(BINDIR)/auth .

build-upms:
	cd $(CMDDIR)/upms && $(GO) build -o ../../$(BINDIR)/upms .

build-production:
	cd $(CMDDIR)/production && $(GO) build -o ../../$(BINDIR)/production .

build-material:
	cd $(CMDDIR)/material && $(GO) build -o ../../$(BINDIR)/material .

build-warehouse:
	cd $(CMDDIR)/warehouse && $(GO) build -o ../../$(BINDIR)/warehouse .

build-purchase:
	cd $(CMDDIR)/purchase && $(GO) build -o ../../$(BINDIR)/purchase .

build-business:
	cd $(CMDDIR)/business && $(GO) build -o ../../$(BINDIR)/business .

build-admin:
	cd $(CMDDIR)/admin && $(GO) build -o ../../$(BINDIR)/admin .

build-notification:
	cd $(CMDDIR)/notification && $(GO) build -o ../../$(BINDIR)/notification .

build-integration:
	cd $(CMDDIR)/integration && $(GO) build -o ../../$(BINDIR)/integration .

build-gateway:
	cd $(CMDDIR)/gateway && $(GO) build -o ../../$(BINDIR)/gateway .

build-supplier:
	cd $(CMDDIR)/supplier && $(GO) build -o ../../$(BINDIR)/supplier .

# 交叉编译部署用二进制：这才是 docker build 依赖的那一步。
# 逐行显式带环境变量，不用 export，免得把 GOOS=linux 泄给 make test / run-*。
build-deploy:
	@for s in $(SERVICES); do \
		mkdir -p $(DEPLOYDIR); \
		CGO_ENABLED=0 GOOS=$(GOOS) GOARCH=$(GOARCH) $(GO) build $(LDFLAGS) -o $(DEPLOYDIR)/$$s ./cmd/$$s \
			|| { echo "构建 $$s 失败"; exit 1; }; \
		echo "  -> $(DEPLOYDIR)/$$s"; \
	done
	@echo "共 $(words $(SERVICES)) 个，打包前记得校验：tar -tzf ../*.tar.gz | grep -cE 'deploy/docker/bin/[a-z]+'"

# ======================== 构建 Docker 镜像 ========================

docker-all: docker-auth docker-upms docker-production docker-material \
            docker-warehouse docker-purchase docker-business docker-admin \
            docker-notification docker-integration docker-gateway docker-supplier

docker-auth:
	docker build -t snowflake/auth:latest -f deploy/docker/Dockerfile.auth .

docker-upms:
	docker build -t snowflake/upms:latest -f deploy/docker/Dockerfile.upms .

docker-production:
	docker build -t snowflake/production:latest -f deploy/docker/Dockerfile.production .

docker-material:
	docker build -t snowflake/material:latest -f deploy/docker/Dockerfile.material .

docker-warehouse:
	docker build -t snowflake/warehouse:latest -f deploy/docker/Dockerfile.warehouse .

docker-purchase:
	docker build -t snowflake/purchase:latest -f deploy/docker/Dockerfile.purchase .

docker-business:
	docker build -t snowflake/business:latest -f deploy/docker/Dockerfile.business .

docker-admin:
	docker build -t snowflake/admin:latest -f deploy/docker/Dockerfile.admin .

docker-notification:
	docker build -t snowflake/notification:latest -f deploy/docker/Dockerfile.notification .

docker-integration:
	docker build -t snowflake/integration:latest -f deploy/docker/Dockerfile.integration .

docker-gateway:
	docker build -t snowflake/gateway:latest -f deploy/docker/Dockerfile.gateway .

docker-supplier:
	docker build -t snowflake/supplier:latest -f deploy/docker/Dockerfile.supplier .

# ======================== 本地运行 ========================

run-all:
	@echo "启动所有服务..."
	@$(MAKE) -j run-auth run-upms run-production run-material run-warehouse \
	           run-purchase run-business run-admin run-notification run-integration run-gateway run-supplier

run-auth:
	APP_NAME=snowflake-auth APP_ENV=development SERVER_PORT=8082 \
	$(BINDIR)/auth

run-upms:
	APP_NAME=snowflake-upms APP_ENV=development SERVER_PORT=8083 \
	$(BINDIR)/upms

run-production:
	APP_NAME=snowflake-production APP_ENV=development SERVER_PORT=8084 \
	$(BINDIR)/production

run-material:
	APP_NAME=snowflake-material APP_ENV=development SERVER_PORT=8085 \
	$(BINDIR)/material

run-warehouse:
	APP_NAME=snowflake-warehouse APP_ENV=development SERVER_PORT=8086 \
	$(BINDIR)/warehouse

run-purchase:
	APP_NAME=snowflake-purchase APP_ENV=development SERVER_PORT=8087 \
	$(BINDIR)/purchase

run-business:
	APP_NAME=snowflake-business APP_ENV=development SERVER_PORT=8088 \
	$(BINDIR)/business

run-admin:
	APP_NAME=snowflake-admin APP_ENV=development SERVER_PORT=8089 \
	$(BINDIR)/admin

run-notification:
	APP_NAME=snowflake-notification APP_ENV=development SERVER_PORT=8090 \
	$(BINDIR)/notification

run-integration:
	APP_NAME=snowflake-integration APP_ENV=development SERVER_PORT=8091 \
	$(BINDIR)/integration

run-gateway:
	APP_NAME=snowflake-gateway APP_ENV=development SERVER_PORT=8080 \
	$(BINDIR)/gateway

run-supplier:
	APP_NAME=snowflake-supplier APP_ENV=development SERVER_PORT=8092 \
	$(BINDIR)/supplier

# ======================== 工具 ========================

proto:
	@echo "生成 Proto Go 代码..."
	@mkdir -p proto/go
	@protoc --go_out=proto/go --go-grpc_out=proto/go \
		--go_opt=paths=source_relative \
		proto/auth.proto proto/upms.proto proto/production.proto

test:
	$(GO) test ./...

clean:
	rm -rf $(BINDIR)/*

help:
	@echo "可用的命令:"
	@echo "  make build-all     - 构建所有服务（本机平台，给本地 run-* 用）"
	@echo "  make build-deploy  - 交叉编译 linux/amd64 到 deploy/docker/bin（Docker 部署用）"
	@echo "  make build-auth    - 构建 Auth 服务"
	@echo "  make docker-all    - 构建所有 Docker 镜像"
	@echo "  make run-all       - 本地运行所有服务"
	@echo "  make proto         - 生成 Proto Go 代码"
	@echo "  make test          - 运行测试"
	@echo "  make clean         - 清理构建产物"

# 默认目标
.DEFAULT_GOAL := help
