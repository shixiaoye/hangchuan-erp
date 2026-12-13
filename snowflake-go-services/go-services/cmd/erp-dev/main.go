// erp-dev：开发机专用的聚合进程，一个端口挂全部 11 个业务领域（网关除外）。
//
// 用法（本机只起两个进程就能跑通 PC + 5 个 APP 的联调）：
//
//	go run ./cmd/erp-dev        # 监听 8099（名义端口即实际监听端口，无需另设 SERVER_PORT）
//	# 网关侧需要一份把这些前缀都指向 8099 的路由表，见 AGENTS.md「聚合模式」
//
// 为什么网关不进来：网关的价值就是「独立于后端的流量入口」——摘流、灰度、
// 加权都发生在那一层；把它跟后端塞进同一进程，重启后端就又变成全量断流。
//
// 不要拿它做部署目标：见 common/erpdev 包注释里的 D3 说明。
package main

import (
	"log"

	"github.com/snowflake/erp/common/bootstrap"
	"github.com/snowflake/erp/common/erpdev"
)

func main() {
	cfg := bootstrap.Init(&bootstrap.ServiceConfig{
		Name: "snowflake-erp-dev",
		Port: erpdev.DefaultPort,
		// 极光的 app_key/master_secret/apps 只存在于 notification 自己的 DataID 里，
		// 聚合进程不叠它就等于推送静默降级（cfg.JPush 全空 → pushClients 为空 map）。
		ExtraConfigServices: []string{"snowflake-notification"},
		// 不把自己注册成一个“snowflake-erp-dev 服务”：它不在 compose 里、不是部署单元，
		// 挂到共享命名空间只会被当作一个永远调不到的假服务（网关走声明地址）。
		SkipNacosRegister: true,
	})

	if err := bootstrap.Run(erpdev.Build(cfg), cfg); err != nil {
		log.Fatalf("erp-dev 启动失败: %v", err)
	}
}
