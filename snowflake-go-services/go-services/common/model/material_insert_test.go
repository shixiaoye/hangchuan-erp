package model

import (
	"sync"
	"testing"

	"gorm.io/gorm/schema"
)

// 这张表有 4 个写入方（material 增/改、supplier 送货自动建料、production BOM 导入与
// warehouse 生产入库的两条裸表 map 写入）。合并成一份权威定义之后，“哪些列会进 INSERT”
// 就成了跨服务口径，所以在不连库的情况下钉住。下面三条都是实测结论，不是推测：
//
//  1. TenantID 必须带字面量 `default:1`。GORM 对能转成字段类型的字面量默认值会走
//     `DefaultValueInterface`（见 callbacks/create.go 的列筛选）：零值时把 tag 里的 1
//     写进 SQL。实测 DryRun 与真实 INSERT 回滚都是 `tenant_id` 显式写 1，与 DB 列默认值
//     （information_schema 查到 DEFAULT '1'）一致。若谁摘掉 tag，零值就变成显式写
//     tenant_id=0 —— 物料掉进任何租户查询都看不到的黑洞，且不报错。
//     但这条只是“别掉进黑洞”的下限，不是归属口径：默认值 1 与开发库现有数据（物料 77 行、
//     供应商 11 家全在 tenant_id=4）不匹配，所以两个结构化写入方都显式赋租户（管理端
//     tenant.BodyTenantID，供应商自动建料 supplier.TenantID），不得靠这个 tag 定归属。
//     DB 唯一键 `uk_material_unique` 已按租户隔离加入 tenant_id 前缀（拍板 D6），
//     故 find-or-create 的查找侧也必须按租户限定（否则跨租户串料），与写入侧口径对齐。
//  2. create_by/update_by 必须**没有** default：它们靠 handler 显式赋值留痕，
//     带上 default 反而会在“没取到用户名”时被 GORM 填成 tag 值（静默假操作人）。
//  3. create_time/update_time 既无 default 也不是 AutoCreateTime/AutoUpdateTime：
//     GORM 永远原样写这一列，而零值 time.Time 会被驱动写成 '0000-00-00 00:00:00'，
//     本库 sql_mode 含 NO_ZERO_DATE → Error 1292，整笔事务回滚（supplier 自动建料踩过，
//     实测记录见 docs §3.12）。所以每个写入方都必须显式赋值两个时间。
func TestMaterialInsertColumnRules(t *testing.T) {
	s, err := schema.Parse(&Material{}, &sync.Map{}, schema.NamingStrategy{})
	if err != nil {
		t.Fatalf("解析 Material 失败: %v", err)
	}

	field := func(name string) *schema.Field {
		t.Helper()
		for _, f := range s.Fields {
			if f.Name == name {
				return f
			}
		}
		t.Fatalf("Material 没有字段 %s", name)
		return nil
	}

	tid := field("TenantID")
	if !tid.HasDefaultValue || tid.DefaultValueInterface == nil || tid.DefaultValue != "1" {
		t.Errorf("TenantID 必须带字面量 default:1（当前 HasDefaultValue=%v DefaultValue=%q DefaultValueInterface=%v）：否则零值会显式写 tenant_id=0",
			tid.HasDefaultValue, tid.DefaultValue, tid.DefaultValueInterface)
	}
	for _, name := range []string{"CreateBy", "UpdateBy"} {
		f := field(name)
		if f.HasDefaultValue {
			t.Errorf("%s 不该带 default tag：没取到用户名时 GORM 会用 tag 值充成操作人（假留痕）", name)
		}
		if f.DBName == "" {
			t.Errorf("%s 没有映射到真实列", name)
		}
	}
	for _, name := range []string{"CreateTime", "UpdateTime"} {
		f := field(name)
		if f.HasDefaultValue || f.AutoCreateTime > 0 || f.AutoUpdateTime > 0 {
			t.Errorf("%s 不该带 default / autoCreateTime / autoUpdateTime（当前 default=%v auto=%d/%d）：这三者都会让零值逃过 NO_ZERO_DATE 报错，把“必须显式赋值”的约束掩盖掉",
				name, f.HasDefaultValue, f.AutoCreateTime, f.AutoUpdateTime)
		}
	}

	// 聚合别名不许出现在任何写路径的列集合里（§3.8 的写入侧防线）
	for _, db := range s.DBNames {
		if db == "stock" {
			t.Error("Material 的 INSERT 列集合里出现了 stock，它会写一个不存在的列")
		}
	}
	// 读投影 = 权威全部列 + 一个 stock 别名（GORM 会把内嵌结构体平铺进 Fields）。
	// 两者列数差一多一、投影不多不少，防止投影自行漂移出真实库里根本不存在的列。
	vs, err := schema.Parse(&MaterialWithStock{}, &sync.Map{}, schema.NamingStrategy{})
	if err != nil {
		t.Fatalf("解析 MaterialWithStock 失败: %v", err)
	}
	if len(vs.Fields) != len(s.Fields)+1 {
		t.Errorf("MaterialWithStock 字段数应为权威的 +1（只多一个 stock 别名），实际 %d vs %d", len(vs.Fields), len(s.Fields))
	}
	for _, f := range vs.Fields {
		if f.DBName == "stock" && f.DataType != "" {
			t.Logf("投影里的 stock 字段： DataType=%s（它只是 `AS stock` 别名，不是表列）", f.DataType)
		}
	}
	if len(s.DBNames) != 20 {
		t.Errorf("Material 列数应为 20（t_material 实际列数），当前 %d", len(s.DBNames))
	}
}
